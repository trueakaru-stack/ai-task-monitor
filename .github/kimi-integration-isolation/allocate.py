"""Create only this hosted runner's UID fixture, using directory-relative calls."""

import errno
import os
from pathlib import Path
import re
import secrets
import stat
import subprocess
import sys


env = os.environ
if (sys.platform != "darwin" or env.get("CI") != "true" or env.get("GITHUB_ACTIONS") != "true"
        or env.get("RUNNER_ENVIRONMENT") != "github-hosted" or env.get("RUNNER_OS") != "macOS"
        or env.get("AITM_KIMI_PREFLIGHT") != "1"):
    raise SystemExit("Disposable GitHub-hosted macOS preflight is required.")
task_root = Path(env["AITM_TEST_TASK_ROOT"])
control = Path(env["AITM_TEST_CONTROL_ROOT"])
denied = Path(env["AITM_TEST_DENIED_FILE"])
if (re.fullmatch(r"/Users/runner/work/_temp/aitm-card-tests\.[A-Za-z0-9]{8}", str(task_root)) is None
        or re.fullmatch(r"/Users/runner/work/_temp/aitm-card-control\.[A-Za-z0-9]{8}/mount", str(control)) is None
        or re.fullmatch(r"/Users/runner/work/_temp/aitm-profile-deny\.[A-Za-z0-9]{8}", str(denied)) is None
        or task_root.resolve(strict=True) != task_root or control.resolve(strict=True) != control):
    raise SystemExit("Invalid synthetic runner paths.")
denied_info = denied.lstat()
if (not stat.S_ISREG(denied_info.st_mode) or denied_info.st_uid != os.getuid()
        or denied_info.st_nlink != 1 or stat.S_IMODE(denied_info.st_mode) != 0o600):
    raise SystemExit("Invalid synthetic denied marker.")
os.access(denied, os.R_OK | os.W_OK) or sys.exit("The host must be able to read and write its marker.")
run = control / "run-isolated"
offline = control / "profile-offline.sb"
controller = task_root / "source/.github/kimi-integration-isolation/controller.cjs"
if Path(__file__).resolve(strict=True) != task_root / "source/.github/kimi-integration-isolation/allocate.py":
    raise SystemExit("Allocator must come from the disposable checkout.")
for file in (run, offline, controller):
    if not stat.S_ISREG(file.lstat().st_mode):
        raise SystemExit("Invalid probe input.")
for file in (run, offline, control / "profile-external-socket.sb"):
    try:
        descriptor = os.open(file, os.O_WRONLY | os.O_NOFOLLOW)
    except OSError as error:
        if error.errno != errno.EROFS:
            raise
    else:
        os.close(descriptor)
        raise SystemExit("Sandbox control is writable.")
node = Path(env["AITM_TEST_NODE_BIN"])
node_root = Path(env["AITM_TEST_NODE_ROOT"])
if not node.is_absolute() or not node_root.is_absolute() or node.resolve(strict=True).parent.parent != node_root:
    raise SystemExit("Invalid Node toolchain.")
preflight = r'''const fs=require('node:fs'),e=process.env;
if ('HOME' in e || 'CODEX_HOME' in e) process.exit(2);
for (const mode of [fs.constants.O_RDONLY,fs.constants.O_WRONLY]) {
  try { const fd=fs.openSync(e.AITM_CI_DENIED_FILE,mode|fs.constants.O_NOFOLLOW);fs.closeSync(fd);process.exit(3); }
  catch (error) { if (!['EACCES','EPERM'].includes(error.code)) process.exit(4); }
}
process.stdout.write('sealed');'''
pre_env = dict(env, AITM_TEST_SANDBOX_POLICY=str(offline))
pre_env.pop("AITM_TEST_EXTERNAL_ROOT", None)
check = subprocess.run([str(run), str(node), "-e", preflight], env=pre_env, capture_output=True, timeout=10)
if check.returncode != 0 or check.stdout != b"sealed":
    raise SystemExit("Profile sandbox preflight failed.")

flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC
parent_fd = os.open("/private/tmp", flags)
parent_info = os.fstat(parent_fd)
parent_path = os.lstat("/private/tmp")
if (not stat.S_ISDIR(parent_info.st_mode) or parent_info.st_uid != 0 or not parent_info.st_mode & stat.S_ISVTX
        or (parent_info.st_dev, parent_info.st_ino) != (parent_path.st_dev, parent_path.st_ino)
        or os.path.realpath("/private/tmp") != "/private/tmp"):
    raise SystemExit("Unexpected temporary parent.")

def open_created_directory(name):
    try:
        os.mkdir(name, 0o700, dir_fd=parent_fd)
    except FileExistsError:
        raise SystemExit("EEXIST: fixture directory already exists.")
    descriptor = os.open(name, flags, dir_fd=parent_fd)
    info = os.fstat(descriptor)
    by_name = os.stat(name, dir_fd=parent_fd, follow_symlinks=False)
    if (not stat.S_ISDIR(info.st_mode) or not stat.S_ISDIR(by_name.st_mode) or info.st_uid != os.getuid()
            or stat.S_IMODE(info.st_mode) != 0o700 or (info.st_dev, info.st_ino) != (by_name.st_dev, by_name.st_ino)):
        raise SystemExit("Created fixture identity is invalid.")
    return descriptor, info

def create_marker(directory_fd, name, content):
    marker_flags = os.O_RDWR | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC
    descriptor = os.open(name, marker_flags, 0o600, dir_fd=directory_fd)
    os.write(descriptor, content)
    info, by_name = os.fstat(descriptor), os.stat(name, dir_fd=directory_fd, follow_symlinks=False)
    if (not stat.S_ISREG(info.st_mode) or not stat.S_ISREG(by_name.st_mode) or info.st_uid != os.getuid()
            or info.st_nlink != 1 or stat.S_IMODE(info.st_mode) != 0o600 or info.st_size != len(content)
            or (info.st_dev, info.st_ino) != (by_name.st_dev, by_name.st_ino)):
        raise SystemExit("Created fixture marker is invalid.")
    return descriptor, info

root_name = "aitm-kimi-tests-" + secrets.token_hex(12)
root_fd, root_info = open_created_directory(root_name)
# A collision must be an error, not an instruction to reuse the directory.
try:
    os.mkdir(root_name, 0o700, dir_fd=parent_fd)
except FileExistsError:
    pass
else:
    raise SystemExit("The fixed-path collision unexpectedly succeeded.")
token = secrets.token_hex(32)
marker_fd, _ = create_marker(root_fd, ".aitm-synthetic-owner", token.encode("ascii"))
sibling_name = "aitm-kimi-denied-" + secrets.token_hex(8)
sibling_fd, sibling_info = open_created_directory(sibling_name)
sibling_marker_fd, _ = create_marker(sibling_fd, "marker", b"synthetic-sibling")
for name, info in ((root_name, root_info), (sibling_name, sibling_info)):
    by_name = os.stat(name, dir_fd=parent_fd, follow_symlinks=False)
    if not stat.S_ISDIR(by_name.st_mode) or (info.st_dev, info.st_ino) != (by_name.st_dev, by_name.st_ino):
        raise SystemExit("Fixture directory changed before launch.")
child_env = dict(env, AITM_KIMI_ALLOCATED="1", AITM_KIMI_PARENT_FD=str(parent_fd),
                 AITM_KIMI_ROOT_FD=str(root_fd), AITM_KIMI_MARKER_FD=str(marker_fd),
                 AITM_KIMI_SIBLING_FD=str(sibling_fd), AITM_KIMI_SIBLING_MARKER_FD=str(sibling_marker_fd),
                 AITM_KIMI_TOKEN=token, AITM_KIMI_ROOT_PATH="/private/tmp/" + root_name, AITM_KIMI_SIBLING="/private/tmp/" + sibling_name)
child = subprocess.run([str(node), str(controller)], env=child_env,
                       pass_fds=(parent_fd, root_fd, marker_fd, sibling_fd, sibling_marker_fd), timeout=120)
sys.exit(child.returncode)
