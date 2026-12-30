use std::{fs, path::PathBuf};

use anyhow::{Context, Result, ensure};
use clap::Args;
use serde::Deserialize;

use super::{System, Target};
use crate::cli::ssh::Session;

/// Diagnose a local or remote machine without changing its configuration.
#[derive(Debug, Args)]
pub struct Doctor {
    #[command(flatten)]
    target: Target,
    /// Local dotfiles checkout (defaults to ~/dotfiles).
    #[arg(long)]
    repo: Option<PathBuf>,
    /// Evaluate the host's flake and compare its output with the running system.
    #[arg(long)]
    deep: bool,
}

enum Finding {
    Pass(String),
    Warning(String, &'static str),
}

#[derive(Default)]
struct Report {
    warnings: usize,
    failures: usize,
}

impl Report {
    fn check(&mut self, label: &str, result: Result<Finding>, on_error: &str) {
        match result {
            Ok(Finding::Pass(message)) => println!("  OK    {label}  {message}"),
            Ok(Finding::Warning(message, hint)) => {
                self.warnings += 1;
                println!("  WARN  {label}  {message}\n        {hint}");
            }
            Err(error) => {
                self.failures += 1;
                println!("  FAIL  {label}  {error:#}\n        {on_error}");
            }
        }
    }

    fn finish(self) -> Result<()> {
        println!("Warnings  {}    Failures  {}", self.warnings, self.failures);
        ensure!(self.failures == 0, "Some checks failed");
        Ok(())
    }
}

impl Doctor {
    pub(in crate::cli) fn run(self) -> Result<()> {
        let local = System::hostname()?;
        let name = self.target.host.as_deref().unwrap_or(&local);
        let checkout = System::open_checkout(self.repo);
        if self.target.remote {
            checkout?;
            let mut args = vec!["doctor", name];
            if self.deep {
                args.push("--deep");
            }
            return Target::run_remote(&local, name, "-T", &args);
        }
        ensure!(
            name == local,
            "This computer is {local}. Use `piquel doctor {name} --remote`."
        );
        println!("{name}  {}", System::platform());
        let mut report = Report::default();
        let available = checkout.is_ok();
        match checkout {
            Ok(()) => {
                report.check(
                    "Git",
                    Self::git(),
                    "Check `git status` in the dotfiles checkout.",
                );
                report.check(
                    "Updates",
                    Self::updates(),
                    "Check `git remote -v` and run `git fetch origin main`.",
                );
            }
            Err(error) => report.check(
                "Checkout",
                Err(error),
                "Pass the dotfiles path with --repo.",
            ),
        }
        report.check(
            "Nix store",
            Self::store(),
            "Check the Nix installation and daemon.",
        );
        report.check(
            "Generation",
            Self::generation(),
            "Check the system profile and /run/current-system.",
        );
        report.check(
            "Outgoing SSH",
            Self::ssh(),
            "Run `piquel ssh status` on this machine.",
        );
        if self.deep && available {
            report.check(
                "Flake",
                Self::drift(name),
                "Check the host registry and run `piquel system check`.",
            );
        }
        report.finish()
    }

    fn git() -> Result<Finding> {
        let branch = System::branch()?;
        let branch = if branch.is_empty() {
            "detached HEAD"
        } else {
            &branch
        };
        if !System::clean()? {
            return Ok(Finding::Warning(
                format!("{branch} has local changes"),
                "Review `git status` before updating.",
            ));
        }
        if branch != "main" {
            return Ok(Finding::Warning(
                branch.into(),
                "Use `git switch main` before updating.",
            ));
        }
        Ok(Finding::Pass("clean main".into()))
    }

    fn updates() -> Result<Finding> {
        let counts = System::read(
            "git",
            &[
                "rev-list",
                "--left-right",
                "--count",
                "HEAD...refs/remotes/origin/main",
            ],
        )?;
        let (ahead, behind) = counts
            .split_once('\t')
            .context("Reading Git ahead/behind counts")?;
        let detail = format!("{ahead} ahead, {behind} behind cached origin/main");
        if ahead != "0" {
            Ok(Finding::Warning(
                detail,
                "Review `git log origin/main..HEAD` before syncing.",
            ))
        } else if behind != "0" {
            Ok(Finding::Warning(
                detail,
                "Review `git log HEAD..origin/main` before syncing.",
            ))
        } else {
            Ok(Finding::Pass(detail))
        }
    }

    fn store() -> Result<Finding> {
        #[derive(Deserialize)]
        struct Store {
            url: String,
            version: Option<String>,
        }
        let info = System::read("nix", &["store", "info", "--json"])?;
        let store: Store = serde_json::from_str(&info).context("Reading Nix store information")?;
        Ok(Finding::Pass(match store.version {
            Some(version) => format!("{} {version}", store.url),
            None => store.url,
        }))
    }

    fn generation() -> Result<Finding> {
        let generation = System::generation()?.display().to_string();
        if fs::canonicalize(System::PROFILE)? != fs::canonicalize("/run/current-system")? {
            return Ok(Finding::Warning(
                format!("{generation} differs from the running system"),
                "Review the selected generation before rebooting.",
            ));
        }
        Ok(Finding::Pass(format!("{generation} is running")))
    }

    fn ssh() -> Result<Finding> {
        Ok(match Session::inspect()? {
            Some(left) => Finding::Pass(format!("certificate active for {left}")),
            None => Finding::Warning(
                "certificate locked or expired".into(),
                "Run `piquel ssh unlock` here when you need outgoing SSH.",
            ),
        })
    }

    fn drift(name: &str) -> Result<Finding> {
        let expected = System::host(&System::hosts()?, name)?.evaluate(name, "outPath")?;
        if fs::canonicalize("/run/current-system")? != expected {
            return Ok(Finding::Warning(
                "checkout differs from the running system".into(),
                "Review the checkout before running `piquel system switch`.",
            ));
        }
        Ok(Finding::Pass("checkout matches the running system".into()))
    }
}
