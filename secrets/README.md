# Secrets on nixosbtw

[secrets.nix](secrets.nix) selects the operator and workstation recipients for
each file. All three still use `ssh`. The Pi's public key remains unassigned.
The [NixOS module](../nix/modules/secrets.nix)
keeps agenix's SSH host identities and also tries `/var/lib/agenix/key.txt`.
Before provisioning, agenix warns about the missing file and skips it.

## First boot and recovery

Check the rules in the revision you plan to boot. Restore the matching host
keys **before** `just setup nixosbtw` or the first activation. From an installer,
prefix the target paths with the mounted system root (usually `/mnt`).

- For any `ssh` file, restore the original `/etc/ssh/ssh_host_ed25519_key`
  and its matching `.pub`. A freshly generated SSH key cannot open it.
- For any `pq` file, restore the workstation identity to `/var/lib/agenix/key.txt`
  (root:root, mode 0600, parent directory root:root, mode 0700).
- During migration you need both. Keep the operator identity at
  `~/.config/age/key.txt` on the operator's machine, outside the host configuration.

Keep console access and a working generation until login and networking work.
If a host key is lost, use the matching operator backup to encrypt affected
files to a replacement host and the operator before booting that revision.
Never put private keys or plaintext in Git or the Nix store.

## Provision the identities

Run from the repository root with age 1.4 and agenix 0.18. On either machine,
open a shell with both tools from this repository's locked inputs.

```sh
nix shell --impure --expr '
  let i = (builtins.getFlake (toString ./.)).inputs; system = builtins.currentSystem;
  in [ i.nixpkgs.legacyPackages.${system}.age i.agenix.packages.${system}.default ]
'
```

Reuse the operator identity from `sourceorigin-dev/infra` if already provisioned.
Generate each missing identity once, on its own machine. For existing keys,
run only the corresponding `-y` command to export the public recipient.

```sh
install -d -m 0700 ~/.config/age
age-keygen -pq -o ~/.config/age/key.txt
age-keygen -y ~/.config/age/key.txt > secrets/recipients/piquel-pq.pub

sudo install -d -o root -g root -m 0700 /var/lib/agenix
sudo "$(command -v age-keygen)" -pq -o /var/lib/agenix/key.txt
sudo "$(command -v age-keygen)" -y /var/lib/agenix/key.txt > secrets/recipients/nixosbtw-pq.pub
```

Check ownership and mode 0600 on both keys. Exchange only the two public
files. Verify each contains one distinct `age1pq1…` recipient against the
original on its machine. Share the workstation recipient with infra if it
remains a reader of `tailscale_auth`. Stage both `.pub` files in Git.

Back up both identities securely offline. Restore each backup into a private
temporary directory on its own machine. Encrypt a dummy file once and test
each restored identity separately against it.

```sh
printf 'recovery drill\n' | AGE_PQC_REQUIRED=YES age \
  -R secrets/recipients/piquel-pq.pub -R secrets/recipients/nixosbtw-pq.pub -o drill.age
age -d -i /path/to/restored/key.txt drill.age
```

Both must print `recovery drill`. Remove the test copies and dummy file.
Run `just switch nixosbtw` at the console with the existing ciphertexts.
Confirm agenix sees the native key and still installs all three secrets.

## Rotate one file at a time

[Earlier ciphertexts can survive in public history](https://age-encryption.org/pq-warning).
Re-encryption cannot revoke the old values. Coordinate each change with its owner.

| File | Owner action |
| --- | --- |
| `psswd.age` | Change the actual login password with `passwd` and store a fresh hash of that password from `mkpasswd -m yescrypt`. With mutable users, the hash initializes new accounts only. |
| `wifi-env.age` | Arrange wired or console access. Change the passphrase on the access point and update `PSK`, keeping `SSID`. Reconnect and verify the profile. |
| `piqueld-discord-webhook.age` | Replace the Discord webhook. Update and test every active consumer, including ovh-1 if shared, then delete the old webhook. This workstation still decrypts the URL but has no local consumer. |

Change just that file's `publicKeys = ssh;` to `publicKeys = pq;`. The two
recipients change as a set. Never mix SSH and PQ recipients in one file.
For every edit, disable Vim's history, swap and user configuration so
deleted or copied credentials stay out of editor history. Run this example
interactively from the repository root, adjusting the old SSH key path if needed.

```sh
file=psswd.age
export EDITOR='vim -n -i NONE -u NONE'
(cd secrets && AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT agenix -e "$file" \
  -i ~/.ssh/id_ed25519 -i ~/.config/age/key.txt)
age-inspect "secrets/$file"
```

The SSH identity opens the previous file. Save the **new** value in the editor.
An unchanged value skips encryption. Require exactly two `mlkem768x25519`
recipients and a post-quantum result. Check decryption independently on each
machine without printing the secret.

```sh
age -d -i ~/.config/age/key.txt "secrets/$file" >/dev/null
sudo "$(command -v age)" -d -i /var/lib/agenix/key.txt "secrets/$file" >/dev/null
```

Commit the rule and ciphertext together. Run `just switch nixosbtw` and
verify the affected service before moving on. For later edits keep the same
`EDITOR` and use only `-i ~/.config/age/key.txt` with `AGE_PQC_REQUIRED=YES`.

At Cloudflare, confirm revocation of the DNS token and tunnel credentials
formerly stored in `piqueld-cloudflare-dns-token.age` and
`piqueld-cloudflared-tunnel.age`. For any still active, check with infra
whether ovh-1 or another service uses them. Install and test replacements
on all consumers before revoking the old credentials. Record confirmations
and dates in PQD-218 without values.

Run `age-inspect` on every file. Once any file uses `pq`, `agenix -c` exits
with status 1 because it can only check SSH recipients.
Verify a reboot, login, Wi-Fi and backup recovery, then check infra and
rollback generations for remaining dependencies. Coordinate hardware recovery
with PQD-98. Only then remove the `ssh` rules and set `age.identityPaths` to
just `[ "/var/lib/agenix/key.txt" ]`. Keep SSH host keys needed by sshd.
