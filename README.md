# dotfiles
My dotfiles

## Setup machine

- ```nix-shell -p git --run "git clone https://github.com/PiquelChips/dotfiles ~"```
- ```sh dotfiles/setup.sh```

## Setup macOS

- Install Nix or Lix.
- Install Homebrew if you want nix-darwin to manage GUI casks.
- Clone this repo.
- Apply the Darwin configuration:

  ```sh
  sudo nix --extra-experimental-features "nix-command flakes" run github:nix-darwin/nix-darwin/master#darwin-rebuild -- switch --flake .#mac
  ```

After the first switch, update with:

```sh
sudo darwin-rebuild switch --flake .#mac
```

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

## Update

- Linux: `sudo nixos-rebuild switch --flake .#piquel --upgrade`
- macOS: `sudo darwin-rebuild switch --flake .#mac`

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
