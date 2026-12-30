use std::{
    fs::{self, File},
    io::{self, BufRead, BufReader, Read, Seek, Write},
    os::unix::{fs::DirBuilderExt, process::CommandExt},
    path::{Path, PathBuf},
    process::{Command, Output, Stdio},
    sync::mpsc,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use anyhow::{Context, Result, ensure};
use clap::Subcommand;
use ssh_key::{Algorithm, Certificate, LineEnding, PrivateKey, PublicKey, private::Ed25519Keypair};

use crate::{Config, MachineConfig, SshConfig, command, config};

const CLOCK_SKEW: u64 = 60;

/// SSH operations on this computer or a configured machine.
#[derive(Debug, Subcommand)]
pub enum SshCommand {
    /// Unlock outgoing SSH from this computer or a named machine.
    Unlock {
        /// Start connections from this machine. Omit it to connect from here.
        machine: Option<String>,
    },
    /// Discard the certificate used for outgoing SSH.
    Lock {
        /// Machine holding the certificate. Defaults to this computer.
        machine: Option<String>,
    },
    /// Show where SSH connections start, certificate lifetime and configured destinations.
    Status {
        /// Machine holding the certificate. Defaults to this computer.
        machine: Option<String>,
    },
    /// Open an interactive OpenSSH connection.
    Connect {
        /// Configured machine name.
        machine: String,
    },
    /// Request a certificate on the machine that will hold its private key.
    #[command(hide = true)]
    Receive,
}

impl SshCommand {
    pub(super) fn run(&self, path: &Path) -> Result<()> {
        match self {
            Self::Connect { machine: name }
            | Self::Unlock {
                machine: Some(name),
            }
            | Self::Lock {
                machine: Some(name),
            }
            | Self::Status {
                machine: Some(name),
            } => {
                let config = config::load_config(path)?;
                let machine = config
                    .machine(name)
                    .with_context(|| format!("Unknown machine {name}"))?;
                self.remote(&config, machine)
            }
            Self::Lock { machine: None } => {
                let session = Session::open()?;
                session.lock()?;
                session.status(None)
            }
            Self::Status { machine: None } => {
                let config = match config::load_config(path) {
                    Ok(config) => Some(config),
                    Err(config::ConfigError::FileNotFound(_)) => None,
                    Err(error) => {
                        eprintln!("Cannot list SSH destinations: {error}");
                        None
                    }
                };
                Session::open()?.status(config.as_ref())
            }
            Self::Unlock { machine: None } | Self::Receive => {
                let config = config::load_config(path)?;
                let mut session = Session::open()?;
                session.unlock(config.ssh_settings()?, matches!(self, Self::Receive))?;
                session.status(Some(&config))
            }
        }
    }

    fn remote(&self, config: &Config, machine: &MachineConfig) -> Result<()> {
        let mut ssh = Command::new("ssh");
        ssh.args(["-l", machine.username()]);
        ensure!(
            [machine.username(), machine.address()]
                .iter()
                .all(|field| !field.starts_with('-')
                    && !field.contains(char::is_whitespace)
                    && !field.contains('@')),
            "Expected an SSH username and a separate host address"
        );
        if matches!(self, Self::Connect { .. }) {
            return Err(ssh.arg("--").arg(machine.address()).exec()).context("Could not run ssh");
        }
        ensure!(
            machine.ssh.remote_unlock,
            "Remote SSH management is disabled for {}",
            machine.name()
        );
        ssh.args([
            "-aT",
            "-oStrictHostKeyChecking=yes",
            "-oClearAllForwardings=yes",
            "-oControlPath=none",
            "--",
            machine.address(),
            "piquel",
            "ssh",
        ]);
        match self {
            Self::Status { .. } => checked(ssh.arg("status")),
            Self::Lock { .. } => checked(ssh.arg("lock")),
            Self::Unlock { .. } => {
                let settings = config.ssh_settings()?;
                ensure!(
                    !machine.ssh.source_addresses.is_empty(),
                    "Remote unlock requires sourceAddresses"
                );
                let mut child = ssh
                    .arg("receive")
                    .stdin(Stdio::piped())
                    .stdout(Stdio::piped())
                    .spawn()
                    .context("Could not run ssh")?;
                let mut stdout = BufReader::new(child.stdout.take().context("Missing SSH output")?);
                let exchange = (|| -> Result<()> {
                    let request = message(&mut stdout).context("Expected a public key from piquel ssh receive. Check the remote CLI and SSH connection")?;
                    let key = PublicKey::from_openssh(&request)?;
                    ensure!(
                        key.algorithm() == Algorithm::Ed25519
                            && key.comment().as_bytes().is_empty()
                            && key.to_openssh()? == request,
                        "Expected an Ed25519 public key without a comment"
                    );
                    let cert = settings.sign(&key, Some(machine))?;
                    writeln!(child.stdin.take().context("Missing SSH input")?, "{cert}")?;
                    io::copy(&mut stdout, &mut io::stdout())?;
                    Ok(())
                })();
                drop(stdout);
                let status = child.wait().context("Could not wait for ssh")?;
                exchange?;
                ensure!(status.success(), "Remote unlock failed with {status}");
                Ok(())
            }
            _ => unreachable!(),
        }
    }
}

fn message(input: impl BufRead) -> Result<String> {
    let mut line = String::new();
    input.take(8192).read_line(&mut line)?;
    ensure!(line.pop() == Some('\n'), "Missing or oversized SSH message");
    Ok(line)
}

fn checked(command: &mut Command) -> Result<()> {
    let status = command
        .status()
        .with_context(|| format!("Could not run {}", command.get_program().to_string_lossy()))?;
    ensure!(
        status.success(),
        "{} failed with {status}",
        command.get_program().to_string_lossy()
    );
    Ok(())
}

fn now() -> Result<u64> {
    Ok(SystemTime::now().duration_since(UNIX_EPOCH)?.as_secs())
}

impl Config {
    fn ssh_settings(&self) -> Result<&SshConfig> {
        self.ssh
            .as_ref()
            .context("Configure ssh.principal and ssh.authority first")
    }
}

impl SshConfig {
    fn sign(&self, key: &PublicKey, remote: Option<&MachineConfig>) -> Result<String> {
        let duration = remote.and_then(|m| m.ssh.lifetime).unwrap_or(self.lifetime);
        let dir = tempfile::tempdir()?;
        let path = dir.path().join("key.pub");
        key.write_openssh_file(&path)?;
        let mut signer = Command::new("ssh-keygen");
        let name = remote.map_or("local", MachineConfig::name);
        signer
            .args(["-q", "-s"])
            .arg(command::home_dir()?.join(".ssh/id_ed25519_sk"))
            .args([
                "-I",
                &format!("{name}-{}", now()?),
                "-n",
                &self.principal,
                "-V",
                &format!("-{CLOCK_SKEW}s:+{}s", duration.0),
                "-O",
                "no-agent-forwarding",
            ]);
        if let Some(machine) = remote {
            let sources = machine
                .ssh
                .source_addresses
                .iter()
                .map(ToString::to_string)
                .collect::<Vec<_>>()
                .join(",");
            signer.args(["-O", &format!("source-address={sources}")]);
        }
        let origin = remote.map_or("this computer", MachineConfig::name);
        eprintln!("Touch the security key to unlock SSH from {origin}.");
        checked(signer.arg(path))?;
        let certificate = fs::read_to_string(dir.path().join("key-cert.pub"))?;
        Ok(certificate.trim_end().to_owned())
    }
}

pub(super) struct Session {
    guard: File,
    dir: PathBuf,
    public: PathBuf,
    certificate: PathBuf,
    socket: PathBuf,
}

impl Session {
    fn directory() -> Result<PathBuf> {
        Ok(command::home_dir()?.join(".ssh/piquel"))
    }

    fn open() -> Result<Self> {
        let dir = Self::directory()?;
        fs::DirBuilder::new()
            .recursive(true)
            .mode(0o700)
            .create(&dir)?;
        let guard = File::options()
            .create(true)
            .truncate(false)
            .read(true)
            .write(true)
            .open(dir.join("lock"))?;
        guard.lock()?;
        Ok(Self::with_guard(dir, guard))
    }

    fn with_guard(dir: PathBuf, guard: File) -> Self {
        Self {
            guard,
            public: dir.join("session.pub"),
            certificate: dir.join("session-cert.pub"),
            socket: dir.join("agent"),
            dir,
        }
    }

    pub(super) fn inspect() -> Result<Option<String>> {
        let dir = Self::directory()?;
        let guard = match File::open(dir.join("lock")) {
            Ok(file) => file,
            Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(None),
            Err(error) => return Err(error).context("Opening SSH session"),
        };
        guard.try_lock_shared().context("Reading SSH session")?;
        Self::with_guard(dir, guard).remaining()
    }

    fn add(&self) -> Command {
        let mut command = Command::new("ssh-add");
        command.env("SSH_AUTH_SOCK", &self.socket);
        command
    }

    fn agent_output(&self, action: &str, file: Option<&Path>) -> Result<Output> {
        self.add()
            .arg(action)
            .args(file)
            .output()
            .with_context(|| format!("Could not run ssh-add {action}"))
    }

    fn has_key(&self) -> Result<bool> {
        Ok(self.public.try_exists()?
            && self
                .agent_output("-T", Some(&self.public))?
                .status
                .success())
    }

    fn lock(&self) -> Result<()> {
        self.guard.set_len(0)?;
        if self.socket.try_exists()? {
            let result = self.agent_output("-D", None)?;
            ensure!(
                matches!(result.status.code(), Some(0 | 2)),
                "ssh-add -D failed with {}: {}",
                result.status,
                String::from_utf8_lossy(&result.stderr).trim()
            );
        }
        for path in [&self.certificate, &self.public] {
            if path.try_exists()? {
                fs::remove_file(path)?;
            }
        }
        Ok(())
    }

    fn remaining(&self) -> Result<Option<String>> {
        if !self.certificate.try_exists()? || !self.has_key()? {
            return Ok(None);
        }
        let cert = Certificate::read_file(&self.certificate)
            .with_context(|| format!("Reading {}", self.certificate.display()))?;
        let left = cert.valid_before().saturating_sub(now()?);
        Ok((left > 0).then(|| format!("{}h {}m {}s", left / 3600, left / 60 % 60, left % 60)))
    }

    fn status(&self, config: Option<&Config>) -> Result<()> {
        let host = super::System::hostname().unwrap_or_else(|error| {
            eprintln!("Cannot determine hostname: {error:#}");
            "this computer".into()
        });
        if let Some(left) = self.remaining()? {
            println!("SSH from {host} — certificate active for {left}");
            if let Some(config) = config {
                let destinations = config
                    .machines
                    .iter()
                    .filter(|machine| machine.name() != host && machine.address() != host)
                    .map(MachineConfig::name)
                    .collect::<Vec<_>>();
                if !destinations.is_empty() {
                    println!("Configured destinations: {}", destinations.join(", "));
                }
            }
            return Ok(());
        }
        println!("SSH from {host} — certificate locked");
        Ok(())
    }

    fn identities(&self) -> Result<Option<String>> {
        let keys = self.agent_output("-L", None)?;
        match keys.status.code() {
            Some(0) => Ok(Some(String::from_utf8(keys.stdout)?)),
            Some(1) if keys.stderr.is_empty() && !keys.stdout.is_empty() => Ok(Some(String::new())),
            Some(2) => Ok(None),
            _ => anyhow::bail!(
                "ssh-add -L failed with {}: {}",
                keys.status,
                String::from_utf8_lossy(&keys.stderr).trim()
            ),
        }
    }

    fn install(&self, key: &PrivateKey, duration: u64) -> Result<String> {
        let previous = self.identities()?;
        if previous.is_none() {
            if self.socket.try_exists()? {
                fs::remove_file(&self.socket)?;
            }
            checked(
                Command::new("ssh-agent")
                    .arg("-a")
                    .arg(&self.socket)
                    .stdout(Stdio::null()),
            )?;
        }
        let pem = key.to_openssh(LineEnding::LF)?;
        let mut child = self
            .add()
            .args(["-q", "-t", &duration.to_string(), "-"])
            .stdin(Stdio::piped())
            .spawn()
            .context("Could not run ssh-add")?;
        let written = child
            .stdin
            .take()
            .context("Missing ssh-add input")?
            .write_all(pem.as_bytes());
        let status = child.wait().context("Could not wait for ssh-add")?;
        written.context("Could not write to ssh-add")?;
        ensure!(status.success(), "ssh-add failed with {status}");
        Ok(previous.unwrap_or_default())
    }

    fn unlock(&mut self, settings: &SshConfig, receive: bool) -> Result<()> {
        let pair = ed25519_compact::KeyPair::generate();
        let key = PrivateKey::new(Ed25519Keypair::from_bytes(&pair.sk)?.into(), "")?;
        let public = key.public_key();
        let request = public.to_openssh()?;
        self.guard.set_len(0)?;
        self.guard.write_all(request.as_bytes())?;
        self.guard.unlock()?;
        let signed = if receive {
            println!("{request}");
            io::stdout().flush()?;
            let (send, recv) = mpsc::channel();
            std::thread::spawn(move || send.send(message(io::stdin().lock())));
            recv.recv_timeout(Duration::from_secs(120))
                .context("Timed out waiting for the signed certificate")??
        } else {
            settings.sign(public, None)?
        };

        let tmp = tempfile::tempdir_in(&self.dir)?;
        let cert_path = tmp.path().join("session-cert.pub");
        let public_path = tmp.path().join("session.pub");
        public.write_openssh_file(&public_path)?;
        fs::write(&cert_path, format!("{signed}\n"))?;
        checked(
            Command::new("ssh-keygen")
                .arg("-Lf")
                .arg(&cert_path)
                .stdout(Stdio::null()),
        )?;
        let cert = Certificate::from_openssh(&signed)?;
        ensure!(
            cert.public_key() == public.key_data()
                && cert.cert_type().is_user()
                && !cert.extensions().contains_key("permit-agent-forwarding")
                && (!receive || cert.critical_options().contains_key("source-address"))
                && cert.signature_key() == settings.authority.key_data()
                && cert.valid_principals() == std::slice::from_ref(&settings.principal),
            "Unexpected SSH certificate"
        );
        self.guard.lock()?;
        self.guard.rewind()?;
        let mut pending = String::new();
        self.guard.read_to_string(&mut pending)?;
        ensure!(
            pending == request,
            "SSH unlock cancelled by a lock or newer unlock"
        );
        self.guard.set_len(0)?;
        let time = now()?;
        let maximum = u64::from(settings.lifetime.0);
        ensure!(
            cert.valid_after() <= time
                && time < cert.valid_before()
                && cert.valid_before() - cert.valid_after() <= maximum + CLOCK_SKEW,
            "Invalid certificate lifetime"
        );
        let previous = self.install(&key, maximum.min(cert.valid_before() - time))?;
        fs::rename(cert_path, &self.certificate)?;
        fs::rename(public_path, &self.public)?;
        let old_key = tmp.path().join("previous.pub");
        for identity in previous.lines() {
            fs::write(&old_key, format!("{identity}\n"))?;
            let removed = self.agent_output("-d", Some(&old_key))?;
            if !removed.status.success() {
                let current = self
                    .identities()?
                    .context("SSH agent disconnected during renewal")?;
                ensure!(
                    !current.is_empty() && !current.lines().any(|key| key == identity),
                    "New certificate installed but ssh-add -d failed with {}: {}",
                    removed.status,
                    String::from_utf8_lossy(&removed.stderr).trim()
                );
            }
        }
        Ok(())
    }
}
