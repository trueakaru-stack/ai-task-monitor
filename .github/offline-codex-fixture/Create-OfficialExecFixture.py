#!/usr/bin/env python3
"""Create a fixture from a pinned official CLI on a disposable offline runner."""

import errno
import hashlib
import json
import os
import shutil
import signal
import socket
import stat
import subprocess
import sys
import tarfile
import uuid


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def digest(path):
    with open(path, "rb") as file:
        result = hashlib.sha256()
        for block in iter(lambda: file.read(1024 * 1024), b""):
            result.update(block)
    return result.hexdigest()


def unpack(archive, output, arch):
    member_name = "codex-" + arch + "-apple-darwin"
    with tarfile.open(archive, "r:gz") as package:
        members = [member for member in package.getmembers()
                   if member.name in (member_name, "./" + member_name)]
        require(len(members) == 1, "The pinned archive has no unique executable.")
        member = members[0]
        require(member.isfile() and 1 <= member.size <= 800 * 1024 * 1024,
                "The archive executable has an unexpected type or size.")
        source = package.extractfile(member)
        require(source is not None, "The executable could not be read.")
        descriptor = os.open(output, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o700)
        with source, os.fdopen(descriptor, "wb") as destination:
            shutil.copyfileobj(source, destination, 1024 * 1024)
    require(stat.S_ISREG(os.lstat(output).st_mode), "Extracted CLI is not a regular file.")
    print("Extracted exactly one executable from the SHA-256 pinned release.")


def verify_sandbox():
    denied = os.environ["AITM_CI_DENIED_FILE"]
    try:
        descriptor = os.open(denied, os.O_RDONLY | os.O_NOFOLLOW)
    except OSError as error:
        require(error.errno in (errno.EACCES, errno.EPERM), "Profile read failed unexpectedly.")
    else:
        os.close(descriptor)
        raise RuntimeError("Profile read was not denied.")
    for family, address in ((socket.AF_INET, ("127.0.0.1", 9)),
                            (socket.AF_INET6, ("::1", 9))):
        for operation in ("bind", "connect"):
            try:
                with socket.socket(family, socket.SOCK_STREAM) as channel:
                    channel.settimeout(1)
                    if operation == "bind":
                        channel.bind(address)
                    else:
                        channel.connect(address)
            except OSError as error:
                require(error.errno in (errno.EACCES, errno.EPERM),
                        "Network operation did not fail with a sandbox denial.")
            else:
                raise RuntimeError("A network operation was not denied.")
    print("Verified profile read and IPv4/IPv6 bind/connect are denied.")

def create(binary, root):
    for name in ("GITHUB_ACTIONS", "CI"):
        require(os.environ.get(name) == "true", "Hosted CI is required.")
    require(os.environ.get("RUNNER_ENVIRONMENT") == "github-hosted" and
            os.environ.get("RUNNER_OS") == "macOS" and
            os.environ.get("AITM_MACOS_TEST_SANDBOX") == "1",
            "The isolated hosted macOS environment is required.")
    allowed = os.path.realpath(os.environ["AITM_SYNTHETIC_TEST_ROOT"])
    fixture = os.path.realpath(root)
    require(os.path.dirname(fixture) == allowed and
            os.path.basename(fixture).startswith("aitm-codex-offline-"),
            "Fixture must be a direct child of the synthetic temporary root.")
    require(os.path.realpath(os.environ["HOME"]) == os.path.join(fixture, "home") and
            os.path.realpath(os.environ["CODEX_HOME"]) == os.path.join(fixture, "codex-home"),
            "Only the synthetic HOME and CODEX_HOME are allowed.")
    require(os.environ.get("CODEX_API_KEY") == "sk-synthetic-offline-fixture",
            "Only the disposable synthetic key is allowed.")
    verify_sandbox()
    codex_home = os.environ["CODEX_HOME"]
    require(os.path.isdir(codex_home) and not os.listdir(codex_home),
            "CODEX_HOME must start empty.")
    identity = os.stat(binary, follow_symlinks=False)
    require(stat.S_ISREG(identity.st_mode), "CLI must be a regular file.")
    expected_hash = digest(binary)
    version = subprocess.run([binary, "--version"], check=True, capture_output=True,
                             text=True, timeout=15)
    require(version.stdout.strip() == "codex-cli 0.177.0", "Unexpected CLI version.")
    out_path = os.path.join(fixture, "cli-stdout.txt")
    err_path = os.path.join(fixture, "cli-stderr.txt")
    with open(out_path, "xb") as stdout, open(err_path, "xb") as stderr:
        process = subprocess.Popen(
            [binary, "exec", "--skip-git-repo-check", "--sandbox", "read-only",
             "Reply with the word OK."],
            cwd=os.path.join(fixture, "workspace"),
            stdin=subprocess.DEVNULL, stdout=stdout, stderr=stderr, start_new_session=True)
        try:
            status = process.wait(timeout=20)
        except subprocess.TimeoutExpired:
            # The CLI may retry indefinitely while the test sandbox denies
            # network access. Interrupt only this disposable process group,
            # then examine its unchanged rollout after it has closed.
            os.killpg(process.pid, signal.SIGINT)
            try:
                status = process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                status = process.wait(timeout=10)
            print("Interrupted the disposable CLI after an offline wait.")
    require(status != 0, "The offline CLI did not report the expected request failure.")
    current = os.stat(binary, follow_symlinks=False)
    require((identity.st_dev, identity.st_ino, identity.st_size) ==
            (current.st_dev, current.st_ino, current.st_size) and
            digest(binary) == expected_hash, "CLI executable changed during the run.")
    sessions = os.path.join(codex_home, "sessions")
    if not os.path.isdir(sessions):
        with open(err_path, "rb") as stderr:
            stderr.seek(max(0, os.fstat(stderr.fileno()).st_size - 2048))
            tail = stderr.read().decode("utf-8", errors="replace")
        print("Offline CLI diagnostic:", tail.replace(fixture, "<synthetic-root>")
              .replace("sk-synthetic-offline-fixture", "<synthetic-key>"))
    require(os.path.isdir(sessions) and not os.path.islink(sessions),
            "The CLI did not create a sessions directory.")
    candidates = []
    for directory, directories, files in os.walk(sessions, followlinks=False):
        directories[:] = [name for name in directories
                          if not os.path.islink(os.path.join(directory, name))]
        for name in files:
            if not (name.startswith("rollout-") and name.endswith(".jsonl")):
                continue
            path = os.path.join(directory, name)
            require(not os.path.islink(path) and os.path.commonpath((sessions, path)) == sessions,
                    "A rollout is outside the synthetic sessions directory.")
            descriptor = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
            with os.fdopen(descriptor, "rb") as stream:
                info = os.fstat(stream.fileno())
                require(stat.S_ISREG(info.st_mode) and info.st_size <= 32 * 1024 * 1024,
                        "A rollout has an unexpected type or size.")
                line = stream.readline(1024 * 1024)
            require(line.endswith(b"\n"), "Rollout metadata is missing or incomplete.")
            meta = json.loads(line)
            payload = meta.get("payload", {})
            if meta.get("type") == "session_meta" and payload.get("source") == "exec":
                uuid.UUID(payload["id"])
                require(payload.get("cli_version") == "0.177.0" and
                        isinstance(meta.get("timestamp"), str),
                        "The rollout metadata does not identify the pinned CLI.")
                candidates.append(path)
    require(len(candidates) == 1, "The CLI did not create exactly one exec rollout.")
    with open(os.path.join(fixture, "fixture-path.txt"), "x", encoding="utf-8") as output:
        output.write(candidates[0] + "\n")
    print("Pinned official CLI exited offline and created one exec rollout; its contents were not modified.")
    print("CLI exit status:", status)


if __name__ == "__main__":
    if len(sys.argv) == 5 and sys.argv[1] == "unpack":
        unpack(*sys.argv[2:])
    elif len(sys.argv) == 4 and sys.argv[1] == "create":
        create(*sys.argv[2:])
    else:
        raise SystemExit("Invalid offline fixture invocation.")
