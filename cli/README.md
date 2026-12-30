# piquel-cli

`piquel` is a small Rust CLI for opening project and ad hoc workspaces in
tmux. It reads a JSON config, lists configured projects, opens tmux sessions
from reusable templates, and can route through `fzf` when picking a running
session or project interactively. It also manages temporary SSH certificates
and the [named Nix systems](../README.md#manage-a-machine).

## Requirements

- Rust 1.91 or newer. Rustup uses the version in `rust-toolchain.toml`.
- `tmux` for session commands
- `fzf` for `piquel pick`
- `git` when using project worktree selection
- OpenSSH with security key support for `piquel ssh`

## Install

Build locally from `cli/`:

```sh
cargo build --release
```

Then put `target/release/piquel` somewhere on your `PATH`.

From the repository root with Nix:

```sh
nix build .#piquel
nix develop .#piquel
```

## Usage

By default, the CLI reads `~/.config/piquel/config.json`. Set `PIQUEL_CONFIG`
or use `--config` to point at a different file. The `--config` flag takes
precedence over `PIQUEL_CONFIG`.

```sh
piquel --config examples/test-config.json project list
```

Commands:

```text
piquel doctor [host] [--remote] [--repo <path>] [--deep]
piquel system [--repo <path>] list|update
piquel system [--repo <path>] setup <host>
piquel system [--repo <path>] status|check|build|switch|sync|rollback [host] [--remote]
piquel completions <shell>
piquel ssh connect <machine>
piquel ssh unlock|status|lock [machine]
piquel list
piquel pick [project] [--session <template>]
piquel project list
piquel project load <project> [--session <template>] [--worktree <branch>]
piquel session [path] [--session <template>] [--name <tmux-name>]
```

`piquel completions <shell>` prints shell completions for `bash`, `fish`, or
`zsh`. Nix installs these completions automatically. For manual installs,
write the generated completion to the location your shell reads:

```sh
piquel completions zsh > ~/.zfunc/_piquel
piquel completions bash > ~/.local/share/bash-completion/completions/piquel
piquel completions fish > ~/.config/fish/completions/piquel.fish
```

`piquel list` prints running tmux sessions. `piquel pick` combines running
tmux sessions and configured projects, lets `fzf` select one, then attaches to
the session or opens the project branch workflow. `piquel pick <project>` skips
the first picker and opens that project's branch workflow directly.

Project and tmux commands always run locally.

The branch picker lists local git branches only. It does not fetch and does not
create remote-tracking branches. If the selected branch already has a worktree,
`piquel` opens it. If not, `piquel` creates a managed worktree at
`<worktrees_dir>/<project>/<sanitized-branch>`.

Branch-selected tmux sessions use `project--branch` names, with the branch
sanitized for tmux. This also applies when the selected branch is checked out at
the configured project path. Branch-aware workflows use the plain `project`
session name only when the project has no local branches.

`piquel pick --session <template>` uses the template override only when a
project is opened. Selecting an existing tmux session still attaches to that
session unchanged.

`piquel project load` opens a configured project. When `--worktree` is set,
the CLI opens the requested local branch worktree, creating a managed worktree
if the branch does not already have one. Bare `piquel project load <project>`
opens the configured project path with tmux session name `project`.

`piquel session` opens an arbitrary directory with a configured session
template. If no path is given, it uses the current working directory. If no
name is given, it derives the tmux session name from the directory name.

## System management

System commands read `nix eval --json .#hosts` in the dotfiles checkout
(default `~/dotfiles`) independently of the project and SSH JSON config.
Use `piquel system --help` for operations. Only `--remote` invokes SSH.
Update fast-forwards main and pushes verified lockfile changes to origin.
Sync fast-forwards a clean main and activates the published configuration.
See [the workflow](../README.md#manage-a-machine) before updating.

## Diagnostics

Run [`piquel doctor`](../README.md#diagnose-a-machine) for local checks.
Add `--deep` to evaluate the checkout or `<host> --remote` to run on a
registered machine.

To add a diagnostic, implement a read-only check in
[`doctor.rs`](src/cli/system/doctor.rs) returning `Result<Finding>`.
Use `Pass` for a healthy result, `Warning` with a next step for actionable
drift, and propagate errors with context when a check cannot run. Register
it with `Report::check` alongside checks with the same prerequisites.
The report handles presentation, totals and exit status. Keep expensive
checks behind `--deep`.

## SSH

`piquel ssh connect builder` opens OpenSSH using the address and username in
`machines`. To use temporary certificates, configure the same public authority
and principal on both computers. Servers must already trust that authority
for this principal. The signing computer uses `~/.ssh/id_ed25519_sk`.

```nix
programs.piquelcli.settings = {
  sessions.default.windows = [ { } ];
  ssh = {
    principal = "operator";
    authority = builtins.readFile ./yubikey.pub;
    lifetime = "8h";
  };
  machines = [{
    name = "builder";
    address = "builder.example.org";
    username = "operator";
    ssh = {
      remoteUnlock = true;
      sourceAddresses = [ "192.0.2.10" ];
      lifetime = "1h";
    };
  }];
};
```

Set `IdentityAgent ~/.ssh/piquel/agent` and
`CertificateFile ~/.ssh/piquel/session-cert.pub` in the relevant OpenSSH
host blocks on both computers. With `IdentitiesOnly yes`, also set
`IdentityFile ~/.ssh/piquel/session.pub`. Verify the builder's host key on first login.
The builder must have `piquel` on its SSH command path.

For `unlock`, `status` and `lock`, the optional machine is where connections
**start**. Omit it for this computer. Only `connect` takes a destination.
Status lists configured destinations without testing whether they accept
the certificate.

```sh
piquel ssh unlock          # connect from this computer
piquel ssh unlock builder  # connect from the builder
piquel ssh status builder
piquel ssh lock builder
piquel ssh lock
```

Each computer keeps its own temporary private key in a dedicated agent.
Anyone with access to that agent and certificate can use them until lock
or expiry. Existing connections stay open. Remote management is opt-in.
Use the builder's outgoing IPs for `sourceAddresses`. A machine can shorten
the global lifetime, which defaults to eight hours. Use `s`, `m` or `h`.
The requested lifetime must also fit within the builder's own `ssh.lifetime`.

## Configuration

On a managed machine, the [Nix module](../nix/modules/piquel-cli.nix) sets
`PIQUEL_CONFIG` for the installed CLI. Edit the [host registry](../nix/hosts/default.nix),
[external SSH destinations](../nix/machines.nix) or
[session templates and projects](../nix/projects.nix) and switch to apply changes.

Minimal config:

```json
{
  "default_session": "default",
  "sessions": {
    "default": {
      "windows": [
        {
          "commands": []
        }
      ]
    }
  }
}
```

Fuller project config:

```json
{
  "projects_dir": "~/Projects",
  "worktrees_dir": "~/.piquel/worktrees",
  "default_session": "default",
  "sessions": {
    "default": {
      "windows": [
        {
          "name": "editor",
          "commands": ["vim ."]
        },
        {
          "name": "git",
          "commands": ["git status"]
        }
      ]
    },
    "rust": {
      "windows": [
        {
          "name": "editor",
          "commands": ["vim ."]
        },
        {
          "name": "test",
          "commands": ["cargo test"]
        }
      ]
    }
  },
  "machines": [
    {
      "name": "pi",
      "address": "pi.local",
      "username": "ronan"
    }
  ],
  "projects": [
    {
      "repository": "git@github.com:example/rust-project.git",
      "default_session": "rust"
    },
    {
      "repository": "https://github.com/example/custom-name.git",
      "name": "custom",
      "path": "~/src/custom",
      "default_session": {
        "windows": [
          {
            "name": "editor",
            "commands": ["vim ."]
          }
        ]
      }
    }
  ]
}
```

Fields:

- `projects_dir`: base directory for projects without an explicit `path`.
  Defaults to `~/Projects`.
- `worktrees_dir`: base directory for managed branch worktrees. Defaults to
  `~/.piquel/worktrees`.
- `default_session`: the session template used when a project does not specify
  one. Defaults to `default`.
- `sessions`: named tmux session templates. Each template must have at least
  one window.
- `projects`: configured repositories. The project name is derived from the
  repository basename unless `name` is set.
- `machines`: SSH destinations with a name, address and username.
- `ssh` and `machines[].ssh`: optional [certificate settings](#ssh).
- `projects[].path`: explicit project path. Defaults to
  `<projects_dir>/<project-name>`.
- `projects[].default_session`: either the name of a global session template or
  an inline session template.
- `sessions.*.windows[].name`: optional tmux window name.
- `sessions.*.windows[].commands`: commands sent to the created tmux window,
  each followed by `Enter`.

Project names must be safe path segments: they must not be empty, `.`, `..`, or
contain `/`, `\`, or `:`. Session names must not be empty or contain `:`. tmux
session names derived from worktree branches are sanitized before tmux is
invoked. Window names, when set, must not be blank.

## Command Model

Commands are local process executions. Modules that own an external command
build `CommandRequest` values, usually in `tmux` or `git`, and run them through
the local `command` module. User-facing interactions such as printing output or
running `fzf` stay in the CLI and feedback modules. SSH uses OpenSSH processes
directly for interactive logins and the certificate exchange.

## Testing

From the repository root, run `just cli check-changed` to select checks
since the merge base with `origin/main`. Pass another base for a stacked PR,
or `HEAD` for local edits only. Staged, unstaged and untracked files count.

```sh
just cli check     # Formatting, Clippy and tests
just cli docs      # Build documentation with warnings denied
just cli audit     # Check dependencies with cargo-deny
just cli package   # Build the Nix package and evaluate the host modules
```

The workflows in [CI](../.github/workflows/) use these recipes. Rust checks
share a build directory on each platform. Draft PRs skip macOS. Manifests
and lockfile changes under `cli/` also trigger the audit and packaging jobs.
A change to the root `flake.lock` alone skips all three workflows. The weekly
dependency audit runs independently of file changes.

The suite has two layers:

- Unit tests live next to the modules they cover. They exercise config
  validation, project name/path resolution, git worktree parsing, picker target
  construction, fzf cancellation handling, and tmux session-name sanitization.
- Integration tests live in `tests/cli.rs`. They execute the compiled
  `piquel` binary with temporary config files and fake `tmux`, `fzf`, and
  `git` binaries injected into `PATH`. This verifies real CLI behavior without
  depending on a live tmux server or local git worktree setup.
