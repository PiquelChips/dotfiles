"""Issue, inspect or discard a YubiKey-signed operator certificate."""

import fcntl
import os
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey, Ed25519PublicKey

ssh = Path.home() / ".ssh"
directory = ssh / "piquel"
socket = directory / "agent"
public = directory / "session.pub"
certificate = directory / "session-cert.pub"
lifetime = 8 * 3600


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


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


def public_bytes(key):
    return key.public_bytes(serialization.Encoding.OpenSSH, serialization.PublicFormat.OpenSSH)


def sign(blob, builder=False):
    start = int(time.time())
    expires = start + lifetime
    name = "nixosbtw" if builder else os.uname().nodename
    options = ["-O", "source-address=@builderAddresses@"] if builder else []
    with tempfile.TemporaryDirectory(dir=directory) as tmp:
        pending = Path(tmp) / public.name
        pending.write_bytes(blob + f" {expires}\n".encode())
        run(
            "ssh-keygen", "-q", "-s", ssh / "id_ed25519_sk",
            "-I", f"{name}-{expires}", "-n", "piquel",
            "-V", f"{start:#x}:{expires:#x}", "-O", "no-agent-forwarding",
            *options, pending,
        )
        return (Path(tmp) / certificate.name).read_bytes()


def remote(action):
    command = [
        "ssh", "-aT", "-o", "StrictHostKeyChecking=yes", "-o", "ClearAllForwardings=yes",
        "-o", "ControlPath=none", "piquel@nixosbtw", f"/run/current-system/sw/bin/ssh-{action}",
    ]
    if action != "unlock":
        run(*command)
        return

    # Keep one authenticated channel open while the builder waits for its certificate.
    with subprocess.Popen(
        [*command, "--receive"], stdin=subprocess.PIPE, stdout=subprocess.PIPE
    ) as connection:
        request = connection.stdout.readline(256)
        if not request.startswith(b"ssh-ed25519 ") or not request.endswith(b"\n"):
            sys.exit("Expected an Ed25519 public key from nixosbtw. Is it up to date?")
        key = serialization.load_ssh_public_key(request)
        if not isinstance(key, Ed25519PublicKey) or public_bytes(key) + b"\n" != request:
            sys.exit("Invalid public key from nixosbtw.")
        output, _ = connection.communicate(sign(public_bytes(key), builder=True))
        sys.stdout.buffer.write(output)
        sys.exit(connection.returncode)


def fingerprint(path):
    return run("ssh-keygen", "-lf", path, stdout=subprocess.PIPE).stdout.split()[1]


def unlock(receive):
    key = Ed25519PrivateKey.generate()
    blob = public_bytes(key.public_key())
    if receive:
        sys.stdout.buffer.write(blob + b"\n")
        sys.stdout.buffer.flush()
        # A dropped signing connection must not keep the session lock indefinitely.
        signal.alarm(120)
        signed = sys.stdin.buffer.readline(4096)
        signal.alarm(0)
    else:
        signed = sign(blob)

    fields = signed.split()
    if len(fields) != 3 or fields[0] != b"ssh-ed25519-cert-v01@openssh.com" or not signed.endswith(b"\n"):
        sys.exit("No SSH certificate received. Previous session unchanged.")
    # ssh-keygen preserves the public key's expiry comment in the certificate.
    expires = int(fields[2])
    with tempfile.TemporaryDirectory(dir=directory) as tmp:
        pending = Path(tmp) / public.name
        cert = Path(tmp) / certificate.name
        pending.write_bytes(blob + f" {expires}\n".encode())
        cert.write_bytes(signed)
        if fingerprint(cert) != fingerprint(pending):
            sys.exit("The SSH certificate is for a different key.")
        ensure_agent()
        remaining = min(lifetime, expires - int(time.time()))
        if remaining <= 0:
            sys.exit("Certificate expired during signing. Run ssh-unlock again.")
        run(
            "ssh-add", "-q", "-t", str(remaining), "-",
            input=key.private_bytes(
                serialization.Encoding.PEM, serialization.PrivateFormat.OpenSSH,
                serialization.NoEncryption(),
            ),
        )
        lock()
        pending.replace(public)
        cert.replace(certificate)


def status():
    if certificate.exists() and has_key():
        remaining = int(public.read_text().split()[-1]) - int(time.time())
        if remaining > 0:
            hours, seconds = divmod(remaining, 3600)
            print(f"SSH certificate active for {hours}h {seconds // 60}m {seconds % 60}s")
            return
    print("SSH certificate locked.")


def main(action, *args):
    os.umask(0o077)
    directory.mkdir(parents=True, exist_ok=True)
    if args == ("nixosbtw",):
        return remote(action)
    receive = action == "unlock" and args == ("--receive",)
    if args and not receive:
        sys.exit(f"Usage: ssh-{action} [nixosbtw]")

    os.environ["SSH_AUTH_SOCK"] = str(socket)
    with (directory / "lock").open("a") as guard:
        fcntl.flock(guard, fcntl.LOCK_EX)
        if action == "unlock":
            unlock(receive)
        elif action == "lock":
            lock()
        status()


try:
    main(*sys.argv[1:])
except (OSError, ValueError, subprocess.CalledProcessError) as error:
    sys.exit(str(error))
