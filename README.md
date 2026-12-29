# Dotfiles

## Set up a new Mac

Use Apple Silicon and an admin account named `ronan`.

> [!WARNING]
> Skip `setup.sh` on macOS. It deletes files in `~/.config`. Rebuilds replace
> `~/.gitconfig`, clear Dock pins and can remove unlisted Homebrew apps and data.

### 1. Install Apple's command line tools

```sh
xcode-select --install
```

### 2. Install Homebrew and Nix

Wait for each installer to finish.

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

```sh
curl --proto '=https' --tlsv1.2 -L https://nixos.org/nix/install | sh
```

### 3. Sign in to GitHub and clone the dotfiles

Quit and reopen Terminal. Let GitHub CLI create and upload an SSH key
if prompted. Homebrew also uses SSH during setup.

```sh
nix --extra-experimental-features "nix-command flakes" shell nixpkgs#gh \
  -c gh auth login --hostname github.com --git-protocol ssh --web
git clone git@github.com:PiquelChips/dotfiles.git ~/dotfiles
```

### 4. Apply the configuration

```sh
sudo nix --extra-experimental-features "nix-command flakes" \
  run github:nix-darwin/nix-darwin/master#darwin-rebuild -- switch --flake "$HOME/dotfiles#mac"
```

If files in `/etc` conflict, follow the backup instructions and repeat step 4.

### 5. Restart the Mac and open Ghostty

```sh
rustup default stable
rustup component add rust-analyzer clippy rustfmt
piquelctl --profile prod login
```

- Grant AeroSpace Accessibility access and sign in to Tailscale.
- Open Ardia and set it as the default browser. Use **⌘ Space** for Spotlight
  and **⌥ Space** for Little Ardia search.
- Give Shottr Screen Recording access and, for scrolling, Accessibility.
  Allow deep links on first capture. Use ⇧⌘S for an area, ⌃⇧S for other
  captures and ⇧⌘O for text. Use the floating thumbnail to copy or save,
  or click the pencil to edit.
- Open Passwords once. If its icon is missing, enable **Show Passwords in
  Menu Bar** in Passwords settings. In **System Settings → Menu Bar → Allow
  in the Menu Bar**, turn off **Shottr**.

### SSH with the YubiKey

Sign in to Tailscale and plug in the enrolled YubiKey. On a new Mac, restore
its SSH handle once using Nix's OpenSSH. The signing key stays on the YubiKey.

```sh
mkdir -p -m 700 ~/.ssh
cd ~/.ssh
/run/current-system/sw/bin/ssh-keygen -K
mv -n id_ed25519_sk_rk_piquel id_ed25519_sk
mv -n id_ed25519_sk_rk_piquel.pub id_ed25519_sk.pub
```

With the server configuration deployed, touch the key once at `piquel ssh unlock`.
Unplug it after signing. Tailscale must stay connected.

```sh
piquel ssh unlock         # sign a fresh eight-hour certificate
piquel ssh status         # show time remaining
piquel ssh connect ovh-1  # or ssh ovh-1, ssh nixosbtw, ssh pi
piquel ssh lock           # discard temporary access early
```

The temporary private key lives in a separate SSH agent. Anyone with access
to that agent and certificate can use them until lock or expiry. Existing
connections stay open. For direct login, plug the YubiKey back in and touch
it when SSH prompts.

### Deploy from nixosbtw with the laptop closed

Rebuild the Mac and nixosbtw, then deploy the [infra SSH changes](https://github.com/sourceorigin-dev/infra/pull/23).
On the Mac, verify the host key on your first `ssh nixosbtw` login. Then run these commands.

```sh
piquel ssh unlock           # skip if the Mac is already unlocked
piquel ssh unlock nixosbtw  # touch again to sign the builder's key
piquel ssh status nixosbtw
ssh -t nixosbtw 'tmux new -As deploy'
```

In tmux on nixosbtw, run `cd ~/Projects/infra && deploy .#ovh-1` or `ssh ovh-1`.
Detach with **Ctrl-S**, then **D**. You can now close the laptop.

The builder holds its own eight-hour key, valid from its Tailscale addresses.
Run `piquel ssh lock nixosbtw` from the Mac or `piquel ssh lock` on the builder to discard it.
Locking the Mac's certificate only affects the Mac.

### Update this Mac

```sh
git -C ~/dotfiles pull --ff-only
sudo darwin-rebuild switch --flake "$HOME/dotfiles#mac"
```

For local edits, run only the second command. Set `networking.hostName` and
`system.defaults` in the [Mac configuration](nix/hosts/mac/default.nix).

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
