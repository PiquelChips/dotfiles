"""Reclaim local Cargo output from idle, registered worktrees on NixOS."""
import argparse
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import time

HOME = Path.home()
T3 = HOME / ".t3"
TEMP = Path("/tmp") / f"claude-{os.getuid()}"
PROJECTS = ("piqueld", "origin", "sourceorigin", "DirkEngine")
TAG = b"Signature: 8a477f597d28d172789f06886806bc55"


def worktrees():
    for name in PROJECTS:
        root = HOME / "Projects" / name
        if not (root / ".git").is_dir():
            continue
        records = subprocess.check_output(
            ["git", "-C", root, "worktree", "list", "--porcelain", "-z"]
        ).split(b"\0\0")
        for record in records[1:]:
            if not record or b"\0locked" in record:
                continue
            path = Path(os.fsdecode(record.split(b"\0")[0].removeprefix(b"worktree ")))
            if path.parent != T3 / "worktrees" / name and TEMP not in path.parents:
                continue
            if path.resolve() == path and (path / ".git").is_file():
                yield root, path


def settled(db, path):
    known = False
    for location, inactive in db.execute("""
        SELECT json_extract(payload_json, '$.worktreePath'),
               archived_at IS NOT NULL OR json_extract(payload_json, '$.settledAt') IS NOT NULL
        FROM orchestration_v2_projection_threads
        WHERE deleted_at IS NULL
          AND json_extract(payload_json, '$.worktreePath') IS NOT NULL
    """):
        other = Path(location)
        if path == other or path in other.parents:
            known = True
            if not inactive:
                return False
        if TEMP in path.parents and not inactive:
            parent = location.replace("/", "-").replace(".", "-")
            if path.is_relative_to(TEMP / parent):
                return False
    return known or TEMP in path.parents


def busy(path, current):
    for proc in Path("/proc").glob("[0-9]*"):
        try:
            if proc.stat().st_uid != os.getuid() or int(proc.name) == os.getpid():
                continue
            if current and int(proc.name) == os.getppid():
                continue
            links = [proc / "cwd", proc / "exe", *(proc / "fd").iterdir()]
            for link in links:
                try:
                    location = link.readlink()
                except FileNotFoundError:
                    continue
                if location.is_relative_to(path):
                    return True
        except (FileNotFoundError, ProcessLookupError, PermissionError):
            continue
    return False


def outputs(root, path):
    names = ("target", "target-ui", "target-probe") if root.name == "piqueld" else ("target",)
    for name in names:
        out = path / name
        tag = out / "CACHEDIR.TAG"
        if out.is_symlink() or tag.is_symlink() or not tag.is_file():
            continue
        with tag.open("rb") as f:
            if f.read(len(TAG)) != TAG:
                continue
        if subprocess.check_output(["git", "-C", path, "-c", "core.fsmonitor=false", "ls-files", "--", name]):
            continue
        yield out


def stale(path, cutoff):
    def fail(error):
        raise error

    for directory, dirs, files in path.walk(on_error=fail):
        if ".git" in dirs or directory.stat().st_mtime > cutoff:
            return False
        for name in files:
            if name == ".git" and directory != path:
                return False
            if (directory / name).lstat().st_mtime > cutoff:
                return False
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--settle", action="store_true", help="Limit to T3's current worktree")
    args = parser.parse_args()
    if args.settle and not os.getenv("T3CODE_WORKTREE_PATH"):
        return
    current = Path(os.environ["T3CODE_WORKTREE_PATH"]) if args.settle else None
    cutoff = time.time() - 48 * 3600
    db = sqlite3.connect(f"file:{T3}/userdata/statev2.sqlite?mode=ro", uri=True)
    for root, path in worktrees():
        if current and (current != path or path != Path.cwd() or T3 not in path.parents):
            continue
        if not current and path.stat().st_mtime > cutoff:
            continue
        if (path / ".git").is_symlink() or path.stat().st_uid != os.getuid():
            continue
        if not any(outputs(root, path)) or not settled(db, path):
            continue
        if not current and not stale(path, cutoff):
            continue
        if current and args.apply and root.name == "piqueld" and (path / "justfile").is_file():
            subprocess.run(["just", "dev", "stop"], cwd=path, check=True)
        if not settled(db, path) or busy(path, current):
            continue
        for target in outputs(root, path):
            if target.is_symlink() or path.resolve() != path or os.path.ismount(target):
                break
            print("Removing" if args.apply else "Would remove", target, flush=True)
            if args.apply:
                shutil.rmtree(target)


if __name__ == "__main__":
    main()
