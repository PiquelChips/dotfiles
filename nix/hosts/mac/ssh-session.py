"""Issue, inspect or discard a YubiKey-signed operator certificate."""

import fcntl
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

ssh = Path.home() / ".ssh"
directory = ssh / "piquel"
socket = directory / "agent"
public = directory / "session.pub"
certificate = directory / "session-cert.pub"


def run(*args, **kwargs):
    subprocess.run(args, check=True, **kwargs)


def has_key():
    return public.exists() and subprocess.run(
        ["ssh-add", "-T", public], stderr=subprocess.DEVNULL
    ).returncode == 0


def lock():
    if has_key():
        run("ssh-add", "-q", "-d", public)
    certificate.unlink(missing_ok=True)
    public.unlink(missing_ok=True)


def ensure_agent():
    probe = subprocess.run(
        ["ssh-add", "-l"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
    )
    if probe.returncode == 2:
        socket.unlink(missing_ok=True)
        run("ssh-agent", "-a", socket, stdout=subprocess.DEVNULL)


def unlock():
    key = Ed25519PrivateKey.generate()
    start = int(time.time())
    expires = start + 8 * 3600
    with tempfile.TemporaryDirectory(dir=directory) as tmp:
        pending = Path(tmp) / public.name
        blob = key.public_key().public_bytes(
            serialization.Encoding.OpenSSH, serialization.PublicFormat.OpenSSH
        )
        pending.write_bytes(blob + f" {expires}\n".encode())
        run(
            "ssh-keygen", "-q", "-s", ssh / "id_ed25519_sk",
            "-I", f"piquel-darwin-{expires}", "-n", "piquel",
            "-V", f"{start:#x}:{expires:#x}", "-O", "no-agent-forwarding", pending,
        )
        ensure_agent()
        remaining = expires - int(time.time())
        if remaining <= 0:
            sys.exit("Certificate expired during signing. Run ssh-unlock again.")
        lock()
        run(
            "ssh-add", "-q", "-t", str(remaining), "-",
            input=key.private_bytes(
                serialization.Encoding.PEM, serialization.PrivateFormat.OpenSSH,
                serialization.NoEncryption(),
            ),
        )
        pending.replace(public)
        (Path(tmp) / certificate.name).replace(certificate)


def status():
    if certificate.exists() and has_key():
        remaining = int(public.read_text().split()[-1]) - int(time.time())
        if remaining > 0:
            hours, seconds = divmod(remaining, 3600)
            print(f"SSH certificate active for {hours}h {seconds // 60}m {seconds % 60}s")
            return
    print("SSH locked. Direct YubiKey login is still available.")


os.umask(0o077)
directory.mkdir(parents=True, exist_ok=True)
os.environ["SSH_AUTH_SOCK"] = str(socket)
with (directory / "lock").open("a") as guard:
    fcntl.flock(guard, fcntl.LOCK_EX)
    try:
        if sys.argv[1] == "unlock":
            unlock()
        elif sys.argv[1] == "lock":
            lock()
        status()
    except (OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
