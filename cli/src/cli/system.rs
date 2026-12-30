use std::{
    collections::BTreeMap,
    env, fs,
    path::PathBuf,
    process::{Command, Stdio},
};

use anyhow::{Context, Result, ensure};
use clap::{Args, Subcommand};
use serde::Deserialize;

use crate::command;

pub(super) mod doctor;

/// Manage the machines declared by a dotfiles flake.
#[derive(Debug, Args)]
pub struct System {
    /// Dotfiles checkout (defaults to ~/dotfiles).
    #[arg(long, global = true)]
    repo: Option<PathBuf>,
    #[command(subcommand)]
    action: Action,
}

#[derive(Debug, Subcommand)]
enum Action {
    /// List registered hosts and their platforms.
    List,
    /// Show the system generation and checkout state.
    Status(Target),
    /// Assign a host configuration on first install.
    Setup { host: String },
    /// Evaluate a system without building it.
    Check(Target),
    /// Build a system without activating it.
    Build(Target),
    /// Activate the current checkout on the named machine.
    Switch(Target),
    /// Fast-forward clean main to origin/main and activate the published configuration.
    Sync(Target),
    /// Restore the previous system generation.
    Rollback(Target),
    /// Fast-forward main, refresh all inputs, check every host and push flake.lock.
    Update,
}

#[derive(Debug, Args)]
struct Target {
    /// Registered hostname (defaults to this computer).
    host: Option<String>,
    /// Run on the named machine over SSH using its own ~/dotfiles.
    #[arg(long, requires = "host")]
    remote: bool,
}

#[derive(Deserialize)]
struct Host {
    system: String,
    username: String,
}

type Hosts = BTreeMap<String, Host>;

#[derive(Clone, Copy)]
enum Activation<'a> {
    Setup,
    Switch,
    Sync(&'a str),
}

impl Host {
    fn output(&self, name: &str) -> Result<String> {
        if self.system.ends_with("-darwin") {
            Ok(format!(".#darwinConfigurations.{name}.system"))
        } else {
            ensure!(
                self.system.ends_with("-linux"),
                "Unsupported platform {}",
                self.system
            );
            Ok(format!(
                ".#nixosConfigurations.{name}.config.system.build.toplevel"
            ))
        }
    }

    fn check(&self, name: &str) -> Result<()> {
        eprintln!("Checking {name} ({})", self.system);
        self.evaluate(name, "drvPath").map(drop)
    }

    fn evaluate(&self, name: &str, attribute: &str) -> Result<String> {
        System::read(
            "nix",
            &[
                "eval",
                "--raw",
                "--no-update-lock-file",
                &format!("{}.{attribute}", self.output(name)?),
            ],
        )
    }

    fn activate(&self, name: &str, action: Activation<'_>) -> Result<()> {
        let setup = matches!(action, Activation::Setup);
        ensure!(
            self.system == System::platform(),
            "{name} requires {}",
            self.system
        );
        ensure!(
            System::read("id", &["-un"])? == self.username,
            "Run as {} on {name}",
            self.username
        );
        if setup && cfg!(target_os = "linux") {
            ensure!(
                std::path::Path::new("/sys/firmware/efi").is_dir(),
                "Setup requires UEFI"
            );
            System::read("findmnt", &["-rn", "-M", "/boot", "-t", "vfat"])
                .context("Mount the EFI partition at /boot before setup")?;
        }
        let tool = if setup && cfg!(target_os = "macos") {
            let path = System::read(
                "nix",
                &[
                    "build",
                    "--no-link",
                    "--print-out-paths",
                    ".#darwin-rebuild",
                ],
            )?;
            format!("{path}/bin/darwin-rebuild")
        } else {
            System::REBUILD.to_owned()
        };
        let flake = match action {
            Activation::Sync(revision) => format!("git+file:.?rev={revision}#{name}"),
            Activation::Setup | Activation::Switch => format!(".#{name}"),
        };
        System::run_cmd("sudo", &[&tool, "switch", "--flake", &flake])
    }
}

impl System {
    const REBUILD: &'static str = if cfg!(target_os = "macos") {
        "darwin-rebuild"
    } else {
        "nixos-rebuild"
    };

    const PROFILE: &'static str = "/nix/var/nix/profiles/system";

    fn platform() -> String {
        let os = if cfg!(target_os = "macos") {
            "darwin"
        } else {
            env::consts::OS
        };
        format!("{}-{os}", env::consts::ARCH)
    }

    fn open_checkout(repo: Option<PathBuf>) -> Result<()> {
        let repo = match repo {
            Some(path) => path,
            None => command::home_dir()?.join("dotfiles"),
        };
        env::set_current_dir(&repo).with_context(|| format!("Opening {}", repo.display()))
    }

    pub(super) fn run(self) -> Result<()> {
        if !matches!(self.action, Action::Rollback(Target { remote: false, .. })) {
            Self::open_checkout(self.repo)?;
        }
        match self.action {
            Action::List => {
                for (name, host) in Self::hosts()? {
                    println!("{name}\t{}\t{}", host.system, host.username);
                }
                Ok(())
            }
            Action::Update => Self::update(),
            Action::Setup { host } => {
                let hosts = Self::hosts()?;
                let local = Self::hostname()?;
                ensure!(
                    local == host || !hosts.contains_key(&local),
                    "This machine is registered as {local}"
                );
                Self::host(&hosts, &host)?.activate(&host, Activation::Setup)
            }
            Action::Status(target) => target.run("status", |name| {
                println!(
                    "{name}  {}  {}",
                    Self::generation()?.display(),
                    env::current_dir()?.display()
                );
                Self::run_cmd("git", &["status", "--short", "--branch"])
            }),
            Action::Rollback(target) => target.run("rollback", |_| {
                Self::run_cmd("sudo", &[Self::REBUILD, "switch", "--rollback"])
            }),
            Action::Switch(target) => target.run("switch", |name| {
                Self::host(&Self::hosts()?, name)?.activate(name, Activation::Switch)
            }),
            Action::Sync(target) => target.run("sync", |name| {
                let revision = Self::fast_forward()?;
                let hosts = Self::hosts()?;
                let host = Self::host(&hosts, name)?;
                Self::require_clean_main()?;
                ensure!(
                    Self::read("git", &["rev-parse", "HEAD"])? == revision,
                    "Checkout changed during sync"
                );
                host.activate(name, Activation::Sync(&revision))?;
                println!("{name}  {}  {revision}", Self::generation()?.display());
                Ok(())
            }),
            Action::Check(target) => target.run("check", |name| {
                Self::host(&Self::hosts()?, name)?.check(name)
            }),
            Action::Build(target) => target.run("build", |name| {
                let output = Self::host(&Self::hosts()?, name)?.output(name)?;
                Self::run_cmd("nix", &["build", "--no-link", "--print-out-paths", &output])
            }),
        }
    }

    pub(super) fn hostname() -> Result<String> {
        Self::read("hostname", &["-s"])
    }

    fn generation() -> Result<PathBuf> {
        fs::read_link(Self::PROFILE).context("Reading system generation")
    }

    fn hosts() -> Result<Hosts> {
        let json = Self::read(
            "nix",
            &["eval", "--json", "--no-update-lock-file", ".#hosts"],
        )?;
        let hosts: Hosts = serde_json::from_str(&json).context("Reading .#hosts")?;
        ensure!(!hosts.is_empty(), "No hosts configured");
        Ok(hosts)
    }

    fn host<'a>(hosts: &'a Hosts, name: &str) -> Result<&'a Host> {
        ensure!(
            name.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'-') && !name.starts_with('-'),
            "Invalid hostname {name}"
        );
        hosts
            .get(name)
            .with_context(|| format!("Unknown host {name}. Run piquel system list."))
    }

    fn branch() -> Result<String> {
        Self::read("git", &["branch", "--show-current"])
    }

    fn clean() -> Result<bool> {
        Ok(Self::read(
            "git",
            &[
                "--no-optional-locks",
                "status",
                "--porcelain",
                "--untracked-files=normal",
            ],
        )?
        .is_empty())
    }

    fn require_clean_main() -> Result<()> {
        ensure!(
            Self::branch()? == "main",
            "Switch to the main branch before syncing or updating"
        );
        ensure!(
            Self::clean()?,
            "Commit or stash local changes before syncing or updating"
        );
        Self::read(
            "git",
            &["ls-files", "--error-unmatch", "flake.nix", "flake.lock"],
        )?;
        Ok(())
    }

    fn fast_forward() -> Result<String> {
        Self::require_clean_main()?;
        Self::run_cmd(
            "git",
            &[
                "fetch",
                "origin",
                "+refs/heads/main:refs/remotes/origin/main",
            ],
        )?;
        let revision = Self::read("git", &["rev-parse", "refs/remotes/origin/main"])?;
        ensure!(
            Self::read(
                "git",
                &["rev-list", "--count", &format!("{revision}..HEAD")]
            )? == "0",
            "Some commits on main are missing from origin/main. Review `git log origin/main..HEAD` before syncing or updating."
        );
        Self::require_clean_main()?;
        Self::run_cmd(
            "git",
            &["merge", "--ff-only", "--no-overwrite-ignore", &revision],
        )?;
        Ok(revision)
    }

    fn update() -> Result<()> {
        let base = Self::fast_forward()?;
        Self::run_cmd("nix", &["flake", "update"])?;
        let lock = Self::read("git", &["hash-object", "flake.lock"])?;
        for (name, host) in Self::hosts()? {
            host.check(&name)?;
        }
        ensure!(
            Self::branch()? == "main"
                && Self::read("git", &["rev-parse", "HEAD"])? == base
                && Self::read("git", &["hash-object", "flake.lock"])? == lock,
            "Checkout changed during update. Review flake.lock before continuing."
        );
        let changes = Self::read("git", &["diff", "--name-only", "HEAD"])?;
        if changes.is_empty() {
            println!("Flake inputs are up to date.");
            return Ok(());
        }
        ensure!(changes == "flake.lock", "Other files changed during update");
        Self::run_cmd(
            "git",
            &[
                "commit",
                "--only",
                "-m",
                "chore(nix): update flake inputs",
                "--",
                "flake.lock",
            ],
        )?;
        let commit = Self::read("git", &["rev-parse", "HEAD"])?;
        ensure!(
            Self::read("git", &["show", "-s", "--format=%P", &commit])? == base
                && Self::read("git", &["diff", "--name-only", &base, &commit])? == "flake.lock"
                && Self::read("git", &["rev-parse", &format!("{commit}:flake.lock")])? == lock,
            "Commit differs from the verified update. Review {commit} locally before pushing."
        );
        Self::run_cmd(
            "git",
            &["push", "origin", &format!("{commit}:refs/heads/main")],
        )
        .context("Update committed locally. Resolve the push failure before retrying.")
    }

    fn read(program: &str, args: &[&str]) -> Result<String> {
        Self::execute(program, args, Stdio::piped())
    }

    fn run_cmd(program: &str, args: &[&str]) -> Result<()> {
        Self::execute(program, args, Stdio::inherit()).map(drop)
    }

    fn execute(program: &str, args: &[&str], stdout: Stdio) -> Result<String> {
        let mut cmd = Command::new(program);
        if program == "nix" {
            cmd.args(["--extra-experimental-features", "nix-command flakes"]);
        }
        let output = cmd
            .args(args)
            .stdin(Stdio::inherit())
            .stdout(stdout)
            .stderr(Stdio::inherit())
            .output()
            .with_context(|| format!("Running {program}"))?;
        ensure!(
            output.status.success(),
            "{program} {} failed with {}",
            args.join(" "),
            output.status
        );
        Ok(String::from_utf8(output.stdout)?.trim().to_owned())
    }
}

impl Target {
    fn run_remote(local: &str, name: &str, tty: &str, args: &[&str]) -> Result<()> {
        let hosts = System::hosts()?;
        let host = System::host(&hosts, name)?;
        ensure!(name != local, "{name} is this computer");
        let mut ssh = vec![tty, "-l", &host.username, "--", name, "piquel"];
        ssh.extend_from_slice(args);
        System::run_cmd("ssh", &ssh)
    }

    fn run(&self, verb: &str, local_action: impl FnOnce(&str) -> Result<()>) -> Result<()> {
        let local = System::hostname()?;
        let name = self.host.as_deref().unwrap_or(&local);
        if self.remote {
            let tty = match verb {
                "switch" | "sync" | "rollback" => "-t",
                _ => "-T",
            };
            return Self::run_remote(&local, name, tty, &["system", verb, name]);
        }
        ensure!(
            name == local || matches!(verb, "check" | "build"),
            "This computer is {local}. To run on {name}, use `piquel system {verb} {name} --remote`."
        );
        local_action(name)
    }
}
