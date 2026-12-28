# Dotfiles

## Set up a new Mac

Use an **Apple Silicon Mac** with an administrator account named **`ronan`**.
You can start with an empty home folder. The repositories are public and the
Mac configuration doesn't use the encrypted NixOS secrets.

> [!WARNING]
> Skip `setup.sh` on macOS. It's a NixOS script that deletes files in `~/.config`.
> The [Mac configuration](nix/hosts/mac/default.nix) replaces managed files
> such as `~/.gitconfig`. Homebrew's `cleanup = "zap"` can remove unlisted
> packages and their associated data. Each rebuild clears pinned Dock apps.
> Back up anything you want to keep.

### 1. Check your account and install Apple's tools

Open Terminal with **⌘ Space**, type **Terminal**, then press **Return**.

```sh
uname -m
whoami
echo "$HOME"
```

Expect `arm64`, `ronan` and `/Users/ronan`. If your account name differs,
follow the note in step 3 before applying the configuration.

```sh
xcode-select --install
```

Finish the installer before continuing. If the tools are already installed,
continue to step 2.

### 2. Install Homebrew and Nix

Run the [Homebrew installer](https://brew.sh/) for GUI apps, then the
[Nix installer](https://nixos.org/download/) for the system
configuration. Run each command separately and follow the prompts.

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

```sh
curl --proto '=https' --tlsv1.2 -L https://nixos.org/nix/install | sh
```

**Quit Terminal with ⌘ Q and reopen it** so the shell can find Nix.

### 3. Clone the dotfiles

```sh
git clone https://github.com/PiquelChips/dotfiles.git ~/dotfiles
```

Keep the checkout at `~/dotfiles`. Ghostty, AeroSpace and Ardia read settings
directly from it.

<details>
<summary>My account name is different</summary>

If your home folder is `/Users/<account name>`, run this once on the fresh
checkout to use your short name in all three Mac modules. Review the diff
before continuing. Keep these local edits for future rebuilds.

```sh
cd ~/dotfiles
sed -i '' "s/ronan/$(whoami)/g" nix/hosts/mac/default.nix \
  nix/modules/agent-tools.nix nix/modules/cargo.nix
git diff
```

</details>

### 4. Apply the Mac configuration

Quit Raycast if it's running. Create the config folders as your own user
so you can edit them later.

```sh
mkdir -p ~/.config/ghostty ~/.config/aerospace
sudo nix --extra-experimental-features "nix-command flakes" \
  run github:nix-darwin/nix-darwin/master#darwin-rebuild -- switch --flake "$HOME/dotfiles#mac"
```

The first build downloads the development tools and installs the apps listed
in the [Mac configuration](nix/hosts/mac/default.nix). If nix-darwin reports
conflicting files in `/etc`, follow its backup instructions for the named
files and rerun step 4. You don't need to clone again.

After a successful switch, restart the Mac and open **Ghostty**.

### 5. Finish signing in

Git now uses SSH for GitHub, including HTTPS remotes. Run
[GitHub CLI](https://cli.github.com/manual/gh_auth_login) and accept the
prompt to generate and upload a new SSH key if you need one.

```sh
gh auth login --hostname github.com --git-protocol ssh --web
git -C ~/dotfiles fetch origin
```

A successful fetch confirms Git can reach GitHub. Set up Rust and sign in
to piqueld as your regular user.

```sh
rustup default stable
rustup component add rust-analyzer clippy rustfmt
piquelctl --profile prod login
piquelctl --profile prod status
```

- Open AeroSpace and grant Accessibility access. It starts Raycast, Ardia
  and Shottr in the background at login. Finish onboarding in each app.
- Set Ardia as the default browser under **System Settings → Desktop & Dock**.
- Open Tailscale, approve the network extension and sign in.
- Enrol a fingerprint under **System Settings → Touch ID & Password** to use
  Touch ID for `sudo`, including inside tmux.
- Sign in to your apps and restore personal files from sync or backups.

### Try the launchers

- **⌘ Space** opens Raycast. Only Spotlight's search shortcut is disabled.
  If Raycast still uses ⌥ Space after onboarding, set the
  [Raycast hotkey](https://manual.raycast.com/settings) to ⌘ Space and restart Ardia.
- **⌥ Space** opens [Search with Little Ardia](https://ardia.dev/docs/split-view).
  Type a URL or search and press Return. Press ⌘ O to move the result into
  your main browser window. Ardia must be running. If you already have
  `~/.config/ardia/config.json`, merge the [shortcut](dotfiles/ardia/config.json)
  into it. The rebuild preserves existing files.

### Take screenshots with Shottr

Grant [Shottr](https://shottr.cc/kb/startguide) screen recording access.
Press **⇧⌘S** and drag to select an area. On the first save, choose
`~/Pictures/Screenshots`. The rebuild creates this folder. For scrolling
captures, grant Shottr Accessibility access when prompted. To omit window
shadows, select the option to trim shadows in Shottr settings.

| Shortcut | Action |
| --- | --- |
| ⇧⌘S | Capture a selected area |
| ⌃⇧S | Choose full screen, window or scrolling capture. Press Esc to cancel. |
| ⇧⌘O | Select text in an image and copy it to the clipboard using OCR |

[AeroSpace](dotfiles/aerospace/aerospace.toml) handles these shortcuts.
Leave them unassigned in Shottr. The [capture script](dotfiles/aerospace/shottr)
copies and saves each screenshot. The rebuild disables macOS screenshot
shortcuts on ⇧⌘3–6 so ⇧⌘0–9 can move windows between workspaces.
Use app menus for commands that share these shortcuts, such as Save As.

### Update this Mac

```sh
git -C ~/dotfiles pull --ff-only
sudo darwin-rebuild switch --flake "$HOME/dotfiles#mac"
```

For local configuration changes, skip the pull and run the rebuild.

### Customise macOS

To rename the Mac, change `networking.hostName` in the
[Mac configuration](nix/hosts/mac/default.nix) and rebuild. The display
name, Terminal hostname, Bonjour name (`piquel-darwin.local`) and Windows
file sharing name all follow this setting.

For desktop preferences, edit `system.defaults` and rebuild. Restart after
changing the Globe key action.

- **Menu bar** stays visible on the desktop with tighter icon spacing,
  battery percentage, Bluetooth, sound and Now Playing. The 24-hour clock
  shows the weekday and date without seconds. Set `ShowDate` to `0` for
  “when space allows”, `1` for “always” or `2` for “never”.
- **Keyboard** uses Caps Lock as Control. In a dialog, Tab and Shift-Tab
  move focus between buttons and Space presses the focused button.
  Brightness and volume work directly. Hold Fn for F1–F12.
  Pressing Fn/Globe alone does nothing.
- **Typing** keeps double-space to insert a period. Automatic capitalisation,
  autocorrect, smart quotes, smart dashes and inline predictions are off.
- **Trackpad** supports tap to click, two-finger right-click and three-finger drag.
- **Desktop** uses dark mode and hides widgets. Edge and Option dragging
  leave tiling to [AeroSpace](dotfiles/aerospace/aerospace.toml).
  Clicking the wallpaper reveals the desktop only in Stage Manager.
- **Dock** hides automatically with no delay and omits pinned and recent apps.
  Spaces stay in order. Window resizing and Mission Control use shorter animations.
- **Finder** shows hidden files, the status bar and full paths in window
  titles. It skips creating `.DS_Store` files on network and USB drives.

See the
[nix-darwin options](https://nix-darwin.github.io/nix-darwin/manual/index.html)
for more settings. To list the Control Centre options in this checkout's pinned
version, run this from `~/dotfiles`. Replace `controlcenter` with another
group such as `trackpad` or `menuExtraClock` as needed.

```sh
nix eval --json .#darwinConfigurations.mac.options.system.defaults.controlcenter --apply builtins.attrNames
```

## Set up NixOS

**Back up `~/.config` first.** [The setup script](setup.sh) removes its
non-hidden contents before linking the dotfiles.

```sh
nix-shell -p git --run 'git clone https://github.com/PiquelChips/dotfiles ~/dotfiles'
sh ~/dotfiles/setup.sh
```

To update NixOS, run `sudo nixos-rebuild switch --flake ~/dotfiles#piquel --upgrade`.

## piqueld

NixOS runs one `piqueld` service. It joins the tailnet as its own node and
serves the dashboard and API over HTTPS at `https://piqueld.tailfcb6ab.ts.net`
(the passkey origin, `auth.public_url`). The upstream module owns socket
permissions and runtime/state directories; the `piquel` user can reach the
socket through the `piqueld` group. macOS installs only the CLI and makes
`prod` its default profile.

| Profile | NixOS socket | macOS URL |
| --- | --- | --- |
| `prod` | `/run/piqueld/piqueld.sock` | `https://dash.piqueld.dev` |

Upstream installs profiles in `/etc/piqueld/profiles.toml`. Both packaged and
development CLIs discover them natively, with user overrides in
`$XDG_CONFIG_HOME/piqueld/profiles.toml` (otherwise `~/.config/piqueld/profiles.toml`).
Every API call needs an account, including over the socket. Log in once per
machine:

```sh
piquelctl --profile prod login
piquelctl --profile prod status
```

Development instances (`just dev` in `~/Projects/piqueld`) serve on the shared
`piqueld-dev` tailnet node; use `just ctl` in the worktree to reach them.

Automation uses tokens from the dashboard's Accounts page via `PIQUELD_TOKEN`;
never put them in Nix. New tokens expire within 365 days.

### Ingress, DNS and notifications

Managed ingress runs without open ports:

- Public routes go through a locally managed Cloudflare Tunnel.
- Private routes go through a second tailnet node, `piqueld-apps`.
- A Cloudflare DNS provider issues private routes' certificates (DNS-01) and
  manages every route's records, including `hooks.piqueld.dev` for GitHub push
  webhooks.
- Notifications go to a Discord webhook.

The credentials are agenix secrets, read by systemd and handed to piqueld:

| Secret | Contents |
| --- | --- |
| `piqueld-cloudflared-tunnel.age` | The JSON from `cloudflared tunnel create piqueld` |
| `piqueld-cloudflare-dns-token.age` | Cloudflare API token, Zone:Read and DNS:Edit on the piqueld zones |
| `piqueld-discord-webhook.age` | Discord channel webhook URL |

Edit one with `agenix -e <name>` from `secrets/`. Restart piqueld after
changing a secret.

### First deployment

Upgrading an existing daemon migrates its database irreversibly. Back up
`/var/lib/piqueld` first (`sudo systemctl stop piqueld`, then copy the whole
directory). After switching, open the link in `/var/lib/piqueld/setup-link`
(root-readable) and register the first account's passkey. Log out and back in on
NixOS to pick up the group membership.

On the first start with private ingress, approve the `piqueld-apps` node with
the login URL from `journalctl -u piqueld`.

Back up `/var/lib/piqueld` as a unit: it holds `piqueld.db`, `secrets.key`
(the master key for application secrets, which cannot be recovered without
it), both tailnet nodes' identities and the ingress certificates.

### Validation

Evaluate and build the pinned integration:

```sh
# On NixOS:
nixos-rebuild build --flake .#piquel
# On macOS:
darwin-rebuild build --flake .#mac
```

After applying on each machine, run the profile commands above. Confirm that
production login works without sudo and that the dashboard loads over HTTPS from
macOS. Tailnet access rules should limit these endpoints to the intended
operators.

## Left on Windows

- Microsoft 365
- Printing & Scanning

## Cargo worktree cleanup on NixOS

The global agent instructions set `CARGO_INCREMENTAL=0` for disposable
review builds. Implementation worktrees keep their usual settings.

The T3 settle action for piqueld, SourceOrigin, Origin and DirkEngine runs
`python3 -I "$HOME/dotfiles/dotfiles/cargo/worktree-builds.py" --settle --apply`.
The action checks the linked worktree against T3 before removing local Cargo
output. A live, unarchived thread sharing the checkout blocks cleanup.
For piqueld the action stops the development instance first.

The NixOS Cargo module installs a daily user timer for piquel. It retries
missed cleanups and covers registered review worktrees under
`/tmp/claude-$UID`. The timer requires 48 hours without file changes.
It never runs commands from a checkout. Both paths skip busy worktrees
and clean only Cargo-tagged `target` directories, plus `target-ui` and
`target-probe` in piqueld. Keep personal files outside those directories.
Branches, worktrees and edits elsewhere stay in place.

Run `python3 -I ~/dotfiles/dotfiles/cargo/worktree-builds.py` for a dry run.
The helper reads T3's local SQLite projection, so recheck its query when
upgrading T3. After switching NixOS, inspect the timer with
`systemctl --user status worktree-builds.timer` and recent runs with
`journalctl --user -u worktree-builds.service`. To pause the daily pass
until the timer starts again, run `systemctl --user stop worktree-builds.timer`.
Manage settle actions separately in each project's T3 settings.
