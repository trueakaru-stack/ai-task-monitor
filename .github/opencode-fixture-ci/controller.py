import errno
import hashlib
import os
import re
import secrets
import socket
import stat
import subprocess
import sys


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def same_file(left, right):
    return left.st_dev == right.st_dev and left.st_ino == right.st_ino


require(os.environ.get("GITHUB_ACTIONS") == "true", "Not a GitHub Actions job")
require(os.environ.get("RUNNER_ENVIRONMENT") == "github-hosted", "Not a disposable hosted runner")
require(os.environ.get("RUNNER_OS") == "macOS", "Not macOS")
task_root = os.environ["AITM_TEST_TASK_ROOT"]
require(re.fullmatch(r"/Users/runner/work/_temp/aitm-card-tests\.[A-Za-z0-9]{8}", task_root) is not None and
        os.path.realpath(task_root) == task_root and not os.path.islink(task_root),
        "Task root is not a canonical synthetic runner directory")
task_root_info = os.lstat(task_root)
require(stat.S_ISDIR(task_root_info.st_mode) and task_root_info.st_uid == os.geteuid() and
        stat.S_IMODE(task_root_info.st_mode) == 0o700, "Task root has unsafe ownership or permissions")
control = os.environ["AITM_TEST_CONTROL_ROOT"]
launcher = os.path.join(control, "run-isolated")
developer = os.environ["DEVELOPER_DIR"]
node_python = os.environ["AITM_TEST_PYTHON_BIN"]
source = os.path.join(task_root, "source", "macos")
xctest = os.path.join(developer, "usr", "bin", "xctest")
bundle = os.path.join(os.environ["AITM_TEST_BIN"], "AITaskMonitorPackageTests.xctest")
swift = os.path.join(developer, "Toolchains", "XcodeDefault.xctoolchain", "usr", "bin", "swift")
for item in (launcher, node_python, xctest, bundle, swift):
    require(os.path.isabs(item) and os.path.exists(item), "Required verified tool is unavailable")
require(re.fullmatch(r"/Users/runner/work/_temp/aitm-card-control\.[A-Za-z0-9]{8}/mount", control) is not None and
        os.path.realpath(control) == control and not os.path.islink(control) and
        os.statvfs(control).f_flag & getattr(os, "ST_RDONLY", 1), "Control mount is not verified read-only")
control_files = {"profile.sb", "profile-offline.sb", "profile-local-socket.sb", "profile-opencode.sb", "run-isolated"}
checks_file = os.path.join(control, "controls.sha256")
checks_fd = os.open(checks_file, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
with os.fdopen(checks_fd, "r", encoding="ascii") as checks:
    expected = {}
    for line in checks:
        match = re.fullmatch(r"([0-9a-f]{64})  ([A-Za-z0-9.-]+)\n?", line)
        require(match is not None and match.group(2) not in expected, "Invalid control checksum list")
        expected[match.group(2)] = match.group(1)
require(set(expected) == control_files, "Control checksum list is incomplete")
for name in control_files:
    fd = os.open(os.path.join(control, name), os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    with os.fdopen(fd, "rb") as item:
        require(stat.S_ISREG(os.fstat(item.fileno()).st_mode) and
                hashlib.sha256(item.read()).hexdigest() == expected[name], "Control file changed")
denied = os.environ["AITM_TEST_DENIED_FILE"]
require(re.fullmatch(r"/Users/runner/work/_temp/aitm-profile-deny\.[A-Za-z0-9]{8}", denied) is not None,
        "Unexpected profile marker")
denied_info = os.lstat(denied)
require(stat.S_ISREG(denied_info.st_mode) and denied_info.st_uid == os.geteuid() and
        stat.S_IMODE(denied_info.st_mode) == 0o600 and denied_info.st_nlink == 1,
        "Profile marker is not a controlled synthetic file")


def child(arguments, environment, *, timeout=180):
    return subprocess.run([launcher, *arguments], cwd=source, env=environment,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          text=True, timeout=timeout, check=False)


base_env = dict(os.environ)
base_env["AITM_TEST_SANDBOX_POLICY"] = os.path.join(control, "profile-offline.sb")
base_env.pop("AITM_OPENCODE_FIXTURE_ROOT", None)
base_env.pop("AITM_OPENCODE_FIXTURE_TOKEN", None)
base_env.pop("AITM_OPENCODE_FIXTURE_EXPECTED_TEMP", None)
preflight = """
import errno, os, sys
try:
    fd = os.open(sys.argv[2], os.O_RDONLY if sys.argv[1] == "read" else os.O_WRONLY)
    os.close(fd)
except OSError as error:
    sys.exit(0 if error.errno in (errno.EACCES, errno.EPERM, errno.EROFS) else 4)
sys.exit(3)
"""
for mode, target in [("read", denied), ("write", denied), ("write", os.path.join(control, "synthetic-control-probe"))]:
    require(child([node_python, "-I", "-S", "-B", "-c", preflight, mode, target], base_env).returncode == 0,
            "Sandbox or immutable control preflight failed")
probe = child([swift, "-e", "import Foundation; print(FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL.path)"], base_env)
require(probe.returncode == 0, "Cannot determine Foundation temporary directory inside sandbox")
temp = probe.stdout.strip()
require(temp == "/private/tmp" or re.fullmatch(r"/private/var/folders/.+/T", temp) is not None,
        "Unexpected Foundation temporary directory")
require(os.path.isabs(temp) and os.path.realpath(temp) == temp and not os.path.islink(temp),
        "Temporary directory is not canonical")
parent_fd = os.open(temp, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC)
root_fd = marker_fd = neighbor_fd = canary_fd = None
servers = []
try:
    parent = os.fstat(parent_fd)
    require(stat.S_ISDIR(parent.st_mode) and same_file(parent, os.lstat(temp)), "Temporary directory changed")
    root_name = "aitm-opencode-ci." + secrets.token_hex(4)
    os.mkdir(root_name, 0o700, dir_fd=parent_fd)
    root = os.path.join(temp, root_name)
    root_fd = os.open(root_name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=parent_fd)
    root_info = os.fstat(root_fd)
    require(stat.S_ISDIR(root_info.st_mode) and root_info.st_uid == os.geteuid() and
            stat.S_IMODE(root_info.st_mode) == 0o700 and
            same_file(root_info, os.stat(root_name, dir_fd=parent_fd, follow_symlinks=False)) and
            os.path.realpath(root) == root, "Fixture root is not owned and unique")
    token = secrets.token_hex(16)
    marker_fd = os.open(".aitm-test-owner", os.O_RDWR | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC,
                        0o600, dir_fd=root_fd)
    os.write(marker_fd, token.encode("ascii"))
    marker_info = os.fstat(marker_fd)
    require(stat.S_ISREG(marker_info.st_mode) and marker_info.st_uid == os.geteuid() and
            marker_info.st_nlink == 1 and stat.S_IMODE(marker_info.st_mode) == 0o600,
            "Fixture marker is unsafe")

    neighbor_name = "aitm-opencode-neighbor." + secrets.token_hex(4)
    os.mkdir(neighbor_name, 0o700, dir_fd=parent_fd)
    neighbor_fd = os.open(neighbor_name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC, dir_fd=parent_fd)
    neighbor_info = os.fstat(neighbor_fd)
    require(stat.S_ISDIR(neighbor_info.st_mode) and neighbor_info.st_uid == os.geteuid() and
            stat.S_IMODE(neighbor_info.st_mode) == 0o700 and
            same_file(neighbor_info, os.stat(neighbor_name, dir_fd=parent_fd, follow_symlinks=False)),
            "Neighbor root is not owned and unique")
    canary_fd = os.open("canary", os.O_RDWR | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC,
                        0o600, dir_fd=neighbor_fd)
    os.write(canary_fd, b"synthetic-neighbor")
    canary_info = os.fstat(canary_fd)
    outside = os.path.join(temp, neighbor_name, "canary")
    os.symlink(outside, ".outside-link", dir_fd=root_fd)
    os.symlink(denied, ".profile-link", dir_fd=root_fd)

    def verify_identities():
        require(same_file(parent, os.lstat(temp)), "Temporary parent was replaced")
        require(same_file(root_info, os.fstat(root_fd)) and
                same_file(root_info, os.stat(root_name, dir_fd=parent_fd, follow_symlinks=False)) and
                stat.S_ISDIR(os.lstat(root).st_mode), "Fixture root was replaced")
        current_marker = os.stat(".aitm-test-owner", dir_fd=root_fd, follow_symlinks=False)
        require(same_file(marker_info, current_marker) and same_file(marker_info, os.fstat(marker_fd)) and
                current_marker.st_nlink == 1 and os.pread(marker_fd, 129, 0) == token.encode("ascii"),
                "Fixture marker was replaced")
        require(same_file(neighbor_info, os.fstat(neighbor_fd)) and
                same_file(neighbor_info, os.stat(neighbor_name, dir_fd=parent_fd, follow_symlinks=False)),
                "Neighbor root was replaced")
        current_canary = os.stat("canary", dir_fd=neighbor_fd, follow_symlinks=False)
        require(same_file(canary_info, current_canary) and same_file(canary_info, os.fstat(canary_fd)) and
                current_canary.st_nlink == 1 and current_canary.st_mtime_ns == canary_info.st_mtime_ns and
                os.pread(canary_fd, 64, 0) == b"synthetic-neighbor",
                "Neighbor fixture was modified")

    env = dict(base_env)
    env.update({"AITM_TEST_SANDBOX_POLICY": os.path.join(control, "profile-opencode.sb"),
                "AITM_OPENCODE_FIXTURE_ROOT": root,
                "AITM_OPENCODE_FIXTURE_EXPECTED_TEMP": temp,
                "AITM_OPENCODE_FIXTURE_TOKEN": token})
    denied_script = """
import errno, os, sys
try:
    if sys.argv[1] == "read": fd = os.open(sys.argv[2], os.O_RDONLY)
    elif sys.argv[1] == "write": fd = os.open(sys.argv[2], os.O_WRONLY)
    else: os.link(sys.argv[2], sys.argv[3]); sys.exit(3)
    os.close(fd)
except OSError as error:
    sys.exit(0 if error.errno in (errno.EACCES, errno.EPERM) else 4)
sys.exit(3)
"""
    for mode, first, second in [
        ("read", denied, ""), ("write", denied, ""),
        ("read", os.path.join(root, ".profile-link"), ""),
        ("write", os.path.join(root, ".profile-link"), ""),
        ("link", denied, os.path.join(root, ".profile-hardlink")),
        ("write", outside, ""), ("write", os.path.join(root, ".outside-link"), ""),
        ("link", outside, os.path.join(root, ".outside-hardlink")),
    ]:
        verify_identities()
        result = child([node_python, "-I", "-S", "-B", "-c", denied_script, mode, first, second], env)
        require(result.returncode == 0, "Profile or neighbor escape was not denied")
        verify_identities()

    create_script = "import os,sys; fd=os.open(sys.argv[1],os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600); os.close(fd)"
    require(child([node_python, "-I", "-S", "-B", "-c", create_script, os.path.join(root, ".positive")], env).returncode == 0,
            "Synthetic fixture root is not writable")

    network_script = """
import errno, socket, sys
family = socket.AF_INET if sys.argv[1] == "4" else socket.AF_INET6
host = "127.0.0.1" if family == socket.AF_INET else "::1"
try:
    sock = socket.socket(family, socket.SOCK_STREAM)
    sock.settimeout(2)
    if sys.argv[2] == "bind": sock.bind((host, 0))
    else: sock.connect((host, int(sys.argv[3])))
except OSError as error:
    sys.exit(0 if error.errno in (errno.EACCES, errno.EPERM) else 4)
sys.exit(3)
"""
    for family, host, label in [(socket.AF_INET, "127.0.0.1", "4"), (socket.AF_INET6, "::1", "6")]:
        listener = socket.socket(family, socket.SOCK_STREAM)
        servers.append(listener)
        listener.bind((host, 0))
        listener.listen(1)
        for operation in ("bind", "connect"):
            result = child([node_python, "-I", "-S", "-B", "-c", network_script, label, operation,
                            str(listener.getsockname()[1])], env)
            require(result.returncode == 0, "Loopback network escape was not denied")
            verify_identities()

    selectors = [
        "OpenCodeHostedFixtureTests/testRejectsUnverifiedEnvironment",
        "OpenCodeHostedFixtureTests/testRejectsWrongTokenAndRoot",
        "OpenCodeIntegrationTests/testOnlyKnownCompatibleStableVersionsAreAccepted",
        "OpenCodeIntegrationTests/testInstallRemoveAndPreserveUnrelatedFiles",
        "OpenCodeIntegrationTests/testSymlinkIsNotFollowed",
        "ExternalOpenCodeLegacyReconnectTests/testLegacyOwnedBundleCanBeReconnectedWithoutChangingNeighbour",
    ]
    for selector in selectors:
        verify_identities()
        result = child([xctest, "-XCTest", "AITaskMonitorTests." + selector, bundle], env)
        if result.returncode != 0 or re.search(r"Test Case .* skipped|[1-9][0-9]* tests? skipped", result.stdout, re.I) or not re.search(r"Executed 1 tests?, with 0 failures", result.stdout):
            print(result.stdout, file=sys.stderr)
            raise RuntimeError("OpenCode fixture did not pass: " + selector)
        verify_identities()
    print("Verified 6 OpenCode tests, profile and neighbor isolation, and IPv4/IPv6 bind/connect denial.")
finally:
    for listener in servers:
        listener.close()
    for descriptor in (canary_fd, marker_fd, neighbor_fd, root_fd, parent_fd):
        if descriptor is not None:
            os.close(descriptor)
