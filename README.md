# Dotfiles

The [piquel CLI](cli/) lives here alongside its Nix configuration.
Build it with `nix build .#piquel` and run `just cli check-changed` to check your changes.

## Set up a new Mac

Use Apple Silicon and an admin account named `ronan`.

> [!WARNING]
> Rebuilds replace `~/.gitconfig`, clear Dock pins and can remove unlisted
> Homebrew apps and data.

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
cd ~/dotfiles
nix --extra-experimental-features "nix-command flakes" shell nixpkgs#just -c just setup piquel-darwin
```

If files in `/etc` conflict, follow the backup instructions and repeat step 4.

On [piquel-darwin](nix/hosts/piquel-darwin/default.nix), setup and subsequent
switches use [xcodes](https://github.com/XcodesOrg/xcodes) to install and
select the latest stable Xcode. Run setup in Terminal as `ronan` and be ready
for Apple Account, two-factor and administrator prompts. The first download
includes the iOS and watchOS simulator runtimes and can take a while.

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
  captures and ⇧⌘O for text. Let AeroSpace start Shottr at login so
  ⇧⌘1 and ⇧⌘2 stay free for moving windows. Leave Shottr’s own launch
  at login off. If you opened Shottr directly, quit it and run
  `~/dotfiles/config/aerospace/shottr start`.
  Use the floating thumbnail to copy or save,
  or click the pencil to edit.
- Open Passwords once. If its icon is missing, enable **Show Passwords in
  Menu Bar** in Passwords settings. In **System Settings → Menu Bar → Allow
  in the Menu Bar**, turn off **Shottr**.

### iOS development

The [Xcode module](nix/hosts/darwin/xcode.nix) skips available runtimes that
match the selected SDK's major and minor version. Set `programs.xcode.version`
to a release number to pin Xcode. Older installations are left in place.

The Mac configuration also supplies CocoaPods, Watchman, Node.js, pnpm,
just and the EAS CLI. Use the Expo CLI pinned by each project. The EAS CLI
is also available on Linux for cloud builds.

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

To connect **from your Mac**, run `piquel ssh unlock` without a hostname.
Touch the key once, then unplug it. Tailscale must stay connected.

```sh
piquel ssh unlock         # sign a fresh eight-hour certificate
piquel ssh status         # show the source machine, lifetime and configured destinations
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
The second unlock lets you connect **from nixosbtw** to other servers.

```sh
piquel ssh unlock           # skip if the Mac is already unlocked
piquel ssh unlock nixosbtw  # sign the builder's key for outgoing SSH
piquel ssh status nixosbtw
ssh -t nixosbtw 'tmux new -As deploy'
```

In tmux on nixosbtw, run `cd ~/Projects/infra && deploy .#ovh-1` or `ssh ovh-1`.
Detach with **Ctrl-S**, then **D**. You can now close the laptop.

The builder holds its own eight-hour key, valid from its Tailscale addresses.
Run `piquel ssh lock nixosbtw` from the Mac or `piquel ssh lock` on the builder to discard it.
Locking the Mac's certificate only affects the Mac.

## Add a machine

Add its hostname, platform, account and module to [the host registry](nix/hosts/default.nix).
The name selects the flake output and sets the hostname. Each machine inherits
the [Linux](nix/hosts/linux) or [Mac](nix/hosts/darwin) defaults. Keep hardware,
secrets and machine-specific services in the host module. Stage new files
with `git add nix/hosts` before running `just check <hostname>` so the flake
can read them.

Set `ssh.enable = true;` in a host entry to use its name and account with
`piquel ssh connect` and OpenSSH. This only configures clients. The machine
must already accept SSH connections. For remote unlock, also set
`ssh.remoteUnlock` and `ssh.sourceAddresses` as shown on `nixosbtw`.

Add SSH destinations managed elsewhere, such as `pi` and `ovh-1`, to
[nix/machines.nix](nix/machines.nix). They stay out of the system build list.

## Configure piquel projects

Define shared session templates at the top of [nix/projects.nix](nix/projects.nix)
and add repositories to the `projects` list below. Set `default_session` to a
template name or define windows inline for a single project. For example,
`piqueld` and `origin` share the `just` template. After switching, run
`piquel project list` or `piquel pick`.

## Set up NixOS

Start on an installed x86_64 NixOS system with systemd-boot, EFI at `/boot`
and a local administrator matching the registry. Run from the local console.
The example below is **only for the original nixosbtw machine**. It requires
its disk IDs and agenix identity. For a new machine, add its own host entry
and import its generated hardware configuration before setup.

```sh
nix-shell -p git just
git clone https://github.com/PiquelChips/dotfiles.git ~/dotfiles
cd ~/dotfiles
just setup nixosbtw
```

Setup replaces the active system configuration, including the French keyboard
layout. It does not erase `~/.config`. On switch or login, the old Stow links
from `~/.config/{hypr,ghostty}` into `~/dotfiles/dotfiles/` are replaced by
directories of individual links. Files in the old checkout stay untouched.
Wallpaper rotation continues to pick new images at startup. To keep the
last selection instead, copy the old generated `~/dotfiles/dotfiles/hypr/hyprpaper.conf`
to `~/.config/hypr/hyprpaper.conf` after migration.

Log out, log back in and run `start-hyprland`. Finish setup in Ghostty.

```sh
gh auth login --hostname github.com --git-protocol ssh --web
rustup default stable
sudo tailscale up --netfilter-mode=nodivert
piquelctl --profile prod login
```

Existing Hyprland, Ghostty, Cargo and agent files take precedence. To use
a repository version, move the conflicting file or old Stow link aside and
log back in.

## Manage a machine

After setup, `piquel system` works from any directory. It uses `~/dotfiles`
and defaults to the current hostname. To try another checkout, pass
`--repo /path/to/checkout` or run the corresponding `just` recipe there.

```sh
piquel system list
piquel system status
piquel system check piquel-darwin
piquel system build nixosbtw
piquel system switch
piquel system sync
piquel system rollback
```

Check evaluates a system. Build prints the store path without activating it
and needs a builder for the target platform. Switch applies the checkout,
including local edits. Rollback restores the previous system generation and
leaves Git alone. Local rollback uses the installed CLI and works even when
the checkout is missing. If the flake breaks, you can also run `just rollback`.

### Update all machines' shared inputs

**`piquel system update` pushes directly to `origin/main`.** Start on a
clean main branch with no unpublished commits. It fast-forwards the checkout,
runs `nix flake update`, evaluates every registered system, then commits and
pushes only `flake.lock` if it changed. Failed checks leave the lockfile
for inspection. If a Git hook changes the verified commit or the push fails,
the commit stays local for review.

No machine switches automatically. Use `piquel system sync` on each machine
to apply the published change.
For a manual update on a feature branch, use `nix flake update` directly.

### Sync a machine

If the installed CLI doesn't recognize `sync`, run `git pull --ff-only`
and then `just sync` from a clean `main` in `~/dotfiles` on that machine.
Do this once on each machine before using remote sync.

`piquel system sync` (or `just sync`) fast-forwards a clean `main` to
`origin/main`, builds and activates that revision, then prints the system
generation and commit. It never refreshes inputs or pushes. It stops on
local changes or unpublished commits. If the rebuild fails, the checkout
stays at the fetched revision. Running sync again retries activation even
when Git is already up to date.

### Run on another machine

A host argument selects a configuration. Only `--remote` runs the command
over SSH. Both machines need the CLI installed. The remote uses its own
`~/dotfiles`. Switch applies that checkout including local edits. Sync pulls
from the remote machine's own Git origin before switching.

```sh
piquel ssh unlock
piquel system status nixosbtw --remote
piquel system switch nixosbtw --remote
piquel system sync nixosbtw --remote
```

Remote actions use the registry's username and hostname with OpenSSH.
The target must be reachable and allow SSH login. Setup and update are local.
SSH-only destinations such as `pi` and `ovh-1` stay outside this registry.

## piqueld

Both systems use `piquelctl` with the `prod` profile at
`https://dash.piqueld.dev`. Check the connection with `piquelctl --profile prod status`.
For local development in `~/Projects/piqueld`, use `just dev` and `just ctl`.

## Secrets

`secrets/*.age` are agenix secrets. `secrets/secrets.nix` lists who can decrypt
each one, with one recipient per file in `secrets/recipients/`. Edit a secret
with `agenix -e <name>.age` from `secrets/`.

`nixosbtw` decrypts them with its SSH host key
(`/etc/ssh/ssh_host_ed25519_key`) and with the native age identity
`/var/lib/agenix/key.txt` (owner `root:root`, mode `0600`, in a `0700`
directory), once that exists.

### Moving to post-quantum recipients

The secrets are encrypted to `ssh-ed25519` recipients, which is X25519 only.
This repository is public, so anyone can keep the ciphertexts and open them if
X25519 falls. age 1.3 has hybrid ML-KEM-768 + X25519 keys, with `age1pq1…`
recipients. It refuses to encrypt one file to both kinds, so every recipient of
a secret must be a post-quantum one.

The old ciphertexts are public, in this repository's history too, and must be
assumed copied. Re-encrypting the same value protects nothing: each secret gets
a new value.

From the repository root, in this order:

1. Make your personal key, and keep a copy somewhere safe. It is the same key
   `sourceorigin-dev/infra` uses: if you made it there, skip this step.

   ```sh
   install -d -m 700 ~/.config/age
   nix shell nixpkgs#age -c age-keygen -pq -o ~/.config/age/key.txt
   ```

   From now on, point `agenix` at it: `-i ~/.config/age/key.txt`.

2. Make the workstation's key in place, as root. `age-keygen` gives it mode
   `0600`.

   ```sh
   sudo install -d -m 0700 /var/lib/agenix
   sudo nix shell nixpkgs#age -c age-keygen -pq -o /var/lib/agenix/key.txt
   ```

3. Put both recipients in the repository.

   ```sh
   nix shell nixpkgs#age -c age-keygen -y ~/.config/age/key.txt > secrets/recipients/piquel-pq.pub
   sudo nix shell nixpkgs#age -c age-keygen -y /var/lib/agenix/key.txt > secrets/recipients/nixosbtw-pq.pub
   ```

   Name them in `secrets/secrets.nix`, next to the others:

   ```nix
   piquel-pq = recipient "piquel-pq";
   nixosbtw-pq = recipient "nixosbtw-pq";
   ```

4. Activate before re-encrypting anything, so the running system has the new
   identity in `age.identityPaths`. It cannot decrypt a post-quantum secret
   without it.

   ```sh
   sudo nixos-rebuild switch --flake .#piquel
   ```

   It must not print `[agenix] WARNING: config.age.identityPaths entry
   /var/lib/agenix/key.txt not present!`.

5. For each secret, rotate its value at the source:

   | Secret | Rotating it |
   | --- | --- |
   | `psswd.age` | A new login password, set with `passwd`: the hash only sets the password of a new account. The new value is its hash, from `mkpasswd -m yescrypt`. |
   | `wifi-env.age` | A new Wi-Fi passphrase, set on the access point. The new value is the same file with the new `PSK`. |
   | `piqueld-discord-webhook.age` | A new webhook in the Discord channel's settings. The new value is its URL. Delete the old webhook after step 6. |

   Change the secret's `publicKeys` in `secrets/secrets.nix` to the
   post-quantum recipients:

   ```nix
   "psswd.age".publicKeys = [
     piquel-pq
     nixosbtw-pq
   ];
   ```

   Then write the new value. The SSH key opens the old file, this one time.
   `agenix` leaves the file alone if the value did not change.

   ```sh
   (cd secrets && agenix -e psswd.age -i ~/.ssh/id_ed25519 -i ~/.config/age/key.txt)
   ```

6. Activate again.

   ```sh
   sudo nixos-rebuild switch --flake .#piquel
   ```

7. Verify each file. It must list only `mlkem768x25519` recipient types and say
   `This file uses post-quantum encryption.` (`agenix -c` cannot check
   post-quantum recipients.)

   ```sh
   for f in secrets/*.age; do nix shell nixpkgs#age -c age-inspect "$f"; done
   ```

8. Drop the classical recipients: delete `secrets/recipients/piquel.pub` and
   `secrets/recipients/nixosbtw.pub`, and their names in `secrets/secrets.nix`.
   `piquel-pi` opens no secret and can go too. No secret lists them any more,
   so `agenix -r` is not needed.

## Left on Windows

- Microsoft 365
- Printing & Scanning

## Shared Cargo builds on nixosbtw

`cargo` is [our fork](https://github.com/sourceorigin-dev/cargo/blob/perf/safe-shared-build-cache/experiments/coordinator/README.md).
It queues the builds of all checkouts and lets them share outputs, mostly in
memory (up to 24 GiB, plus 64 GiB on disk). rustup still provides the compilers.

```sh
CARGO_COORDINATOR= cargo build                            # opt out once
CARGO_RESOLVER_FEATURE_UNIFICATION=selected cargo build   # only the features these packages ask for
journalctl --user -u cargo-coordinator -f                 # watch the queue
```

## Cargo worktree cleanup on NixOS

The global agent instructions set `CARGO_INCREMENTAL=0` for disposable
review builds. Implementation worktrees keep their usual settings.

The T3 settle action for piqueld, SourceOrigin, Origin and DirkEngine runs
`python3 -I "$HOME/dotfiles/config/cargo/worktree-builds.py" --settle --apply`.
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

Run `python3 -I ~/dotfiles/config/cargo/worktree-builds.py` for a dry run.
The helper reads T3's local SQLite projection, so recheck its query when
upgrading T3. After switching NixOS, inspect the timer with
`systemctl --user status worktree-builds.timer` and recent runs with
`journalctl --user -u worktree-builds.service`. To pause the daily pass
until the timer starts again, run `systemctl --user stop worktree-builds.timer`.
Manage settle actions separately in each project's T3 settings.
