set positional-arguments

mod cli

local := `hostname -s`

default:
    @just --list

setup host: (_system "setup" host)
check host=local: (_system "check" host)
build host=local: (_system "build" host)
switch host=local: (_system "switch" host)
rollback:
    sudo {{if os() == "macos" { "darwin-rebuild" } else { "nixos-rebuild" }}} switch --rollback

update:
    nix flake update

_system action host:
    #!/usr/bin/env bash
    set -eu
    action=$1 host=$2
    [[ "$host" =~ ^[a-zA-Z0-9-]+$ ]] || { echo "Invalid host name: $host" >&2; exit 1; }
    export NIX_CONFIG="extra-experimental-features = nix-command flakes"
    system=$(nix eval --raw ".#hosts.$host.system")
    case "$system" in
      *-linux) target="nixosConfigurations.$host.config.system.build.toplevel"; tool=nixos-rebuild ;;
      *-darwin) target="darwinConfigurations.$host.system"; tool=darwin-rebuild ;;
      *) exit 1 ;;
    esac
    case "$action" in
      check) exec nix eval --raw ".#$target.drvPath" ;;
      build) exec nix build ".#$target" ;;
    esac
    if [[ "$action" != setup && "$host" != "$(hostname -s)" ]]; then
      echo "Use setup for a first install on this host." >&2
      exit 1
    fi
    [[ "$system" == "$(uname -m | sed s/arm64/aarch64/)-$(uname -s | tr A-Z a-z)" ]] || { echo "Wrong platform for $host" >&2; exit 1; }
    [[ "$(id -un)" == "$(nix eval --raw ".#hosts.$host.username")" ]] || { echo "Wrong account for $host" >&2; exit 1; }
    if [[ "$tool" == darwin-rebuild ]]; then
      tool=$(nix build --no-link --print-out-paths .#darwin-rebuild)/bin/darwin-rebuild
    fi
    exec sudo "$tool" switch --flake ".#$host"
