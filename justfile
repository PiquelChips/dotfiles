set positional-arguments

mod cli

default:
    @just --list

list: (_system "list")
status: (_system "status")
setup host: (_system "setup" host)
check host="": (_system "check" host)
build host="": (_system "build" host)
switch host="": (_system "switch" host)
sync host="": (_system "sync" host)
rollback:
    @piquel system rollback
update: (_system "update")

_system action host="":
    @nix --extra-experimental-features 'nix-command flakes' run --no-update-lock-file .#piquel -- system --repo . "$1" ${2:+"$2"}
