use clap::{CommandFactory, Parser, Subcommand};
use clap_complete::{Shell, generate};
use std::path::PathBuf;

use anyhow::{Context, Result};

use crate::{Config, command, config, tmux};

mod projects;
mod sessions;
mod ssh;
mod system;
pub use ssh::SshCommand;
pub use system::System;
pub use system::doctor::Doctor;

const CONFIG_ENV_VAR: &str = "PIQUEL_CONFIG";

/// Command-line parser and dispatch.
#[derive(Parser, Debug)]
#[command(name = "piquel")]
#[command(about = "CLI for system utilities", long_about = None)]
pub struct Cli {
    /// custom path to configuration
    #[arg(long = "config", value_name = "path", global = true)]
    config_path: Option<PathBuf>,

    #[command(subcommand)]
    command: Commands,
}

/// Top-level CLI commands.
#[derive(Subcommand, Debug)]
pub enum Commands {
    /// Generate shell completions
    Completions {
        /// Shell to generate completions for.
        shell: Shell,
    },
    /// Manage the dotfiles checkout and named Nix systems.
    System(System),
    /// Check Git, Nix, the running generation and outgoing SSH without making repairs.
    Doctor(Doctor),
    /// Manage SSH certificates or connect to a configured machine.
    #[command(subcommand)]
    Ssh(SshCommand),
    /// List running tmux sessions
    List,
    /// Interactively pick a running tmux session or configured project
    Pick {
        /// Project name to open directly.
        project: Option<String>,
        /// Session template override used only when opening a project.
        #[arg(short = 's', long = "session")]
        session: Option<String>,
    },
    /// Manage configured projects
    Project {
        /// Project subcommand to run.
        #[command(subcommand)]
        command: ProjectCommands,
    },
    /// Open an arbitrary directory with a session template
    #[command(alias = "s")]
    Session {
        /// Root path for the ad hoc session.
        path: Option<PathBuf>,
        /// Session template to use.
        #[arg(short = 's', long = "session")]
        session: Option<String>,
        /// tmux session name override.
        #[arg(short = 'n', long = "name")]
        name: Option<String>,
    },
}

/// Project management subcommands.
#[derive(Subcommand, Debug)]
pub enum ProjectCommands {
    /// List configured projects
    List,
    /// Load a configured project
    Load {
        /// Project name to load.
        project: String,
        /// Session template override.
        #[arg(short = 's', long = "session")]
        session: Option<String>,
        /// Git worktree branch to open.
        #[arg(short = 't', long = "worktree")]
        worktree: Option<String>,
    },
}

/// Runtime state shared by CLI command handlers.
pub struct State {
    config: Config,
}

impl State {
    /// Creates CLI state from loaded configuration.
    #[must_use]
    pub fn new(config: Config) -> Self {
        Self { config }
    }

    /// Lists running tmux sessions.
    ///
    /// # Errors
    ///
    /// Returns an error if tmux session listing fails.
    pub fn list(&self) -> Result<()> {
        let mut sessions = tmux::list_sessions()?;
        sessions.sort();
        sessions.dedup();

        for session in sessions {
            println!("{session}");
        }

        Ok(())
    }
}

/// Parses CLI arguments, loads configuration, and dispatches the selected command.
///
/// # Errors
///
/// Returns an error if the default config path cannot be determined, the config
/// cannot be loaded, or the selected command fails.
pub fn run() -> Result<()> {
    let cli = Cli::parse();

    if let Commands::Completions { shell } = &cli.command {
        let mut command = Cli::command();
        generate(*shell, &mut command, "piquel", &mut std::io::stdout());
        return Ok(());
    }

    if let Commands::System(system) = cli.command {
        return system.run();
    }
    if let Commands::Doctor(doctor) = cli.command {
        return doctor.run();
    }

    let config_path = cli
        .config_path
        .or_else(|| std::env::var_os(CONFIG_ENV_VAR).map(PathBuf::from))
        .map_or_else(
            || {
                command::home_dir()
                    .context("home directory not found")
                    .map(|home| home.join(".config/piquel/config.json"))
            },
            Ok,
        )?;

    if let Commands::Ssh(command) = &cli.command {
        return command.run(&config_path);
    }
    let config = config::load_config(&config_path)?;

    if matches!(
        cli.command,
        Commands::Project {
            command: ProjectCommands::List
        }
    ) {
        let mut projects = config
            .projects
            .iter()
            .filter_map(|project| project.resolved_name().ok())
            .collect::<Vec<_>>();

        projects.sort();
        projects.dedup();

        for project in projects {
            println!("{project}");
        }
        return Ok(());
    }

    let state = State::new(config);

    match &cli.command {
        Commands::Completions { .. }
        | Commands::Ssh(_)
        | Commands::System(_)
        | Commands::Doctor(_) => Ok(()),
        Commands::List => state.list(),
        Commands::Pick { project, session } => state.pick(project.as_deref(), session.as_deref()),
        Commands::Project { command } => match command {
            ProjectCommands::List => Ok(()), // should have been run before state creation
            ProjectCommands::Load {
                project,
                session,
                worktree,
            } => state.load_project(project, session.as_deref(), worktree.as_deref()),
        },
        Commands::Session {
            path,
            session,
            name,
        } => state.session(path.as_deref(), session.as_deref(), name.as_deref()),
    }
}
