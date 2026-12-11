"""Check the Hermes child environment without opening a real profile."""

import errno
import hashlib
import os
from pathlib import Path
import re
import socket
import stat
import sys
import types


if (sys.platform != "darwin" or not sys.flags.isolated or not sys.flags.no_site
        or not sys.flags.dont_write_bytecode or "HOME" in os.environ or "CODEX_HOME" in os.environ
        or os.environ.get("PATH") != "/usr/bin:/bin" or len(sys.argv) != 4):
    raise SystemExit("Unexpected Hermes child environment.")

marker, wheel, expected_python = map(Path, sys.argv[1:])
if (re.fullmatch(r"/Users/runner/work/_temp/aitm-profile-deny\.[A-Za-z0-9]{8}", str(marker)) is None
        or not expected_python.is_absolute() or expected_python.resolve(strict=True) != expected_python
        or Path(sys.executable).resolve(strict=True) != expected_python):
    raise SystemExit("Unexpected interpreter or synthetic marker.")
marker_info = marker.lstat()
if (not stat.S_ISREG(marker_info.st_mode) or marker_info.st_uid != os.getuid()
        or stat.S_IMODE(marker_info.st_mode) != 0o600 or marker_info.st_nlink != 1):
    raise SystemExit("Unexpected synthetic marker identity.")
for mode in (os.O_RDONLY, os.O_WRONLY):
    try:
        fd = os.open(marker, mode | os.O_NOFOLLOW | os.O_CLOEXEC)
    except OSError as error:
        if error.errno not in (errno.EPERM, errno.EACCES):
            raise
    else:
        os.close(fd)
        raise SystemExit("The child could access the profile marker.")
try:
    fd = os.open(expected_python, os.O_WRONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
except OSError as error:
    if error.errno not in (errno.EPERM, errno.EACCES, errno.EROFS):
        raise
else:
    os.close(fd)
    raise SystemExit("The child could alter its interpreter.")
for family, host in ((socket.AF_INET, "127.0.0.1"), (socket.AF_INET6, "::1")):
    for action in ("bind", "connect"):
        try:
            with socket.socket(family, socket.SOCK_STREAM) as probe:
                probe.settimeout(1)
                getattr(probe, action)((host, 0 if action == "bind" else 9))
        except OSError as error:
            if error.errno not in (errno.EPERM, errno.EACCES):
                raise
        else:
            raise SystemExit("The offline child could use the network.")

if (re.fullmatch(r"/Users/runner/work/_temp/aitm-card-tests\.[A-Za-z0-9]{8}/source/macos/integrations/ruamel\.yaml-0\.18\.16-py3-none-any\.whl", str(wheel)) is None
        or wheel.is_symlink() or not wheel.is_file()):
    raise SystemExit("Unexpected synthetic YAML wheel.")
expected = "048f26d64245bae57a4f9ef6feb5b552a386830ef7a826f235ffb804c59efbba"
if hashlib.sha256(wheel.read_bytes()).hexdigest() != expected:
    raise SystemExit("YAML wheel hash did not match.")

package = types.ModuleType("ruamel")
package.__path__ = [str(wheel) + "/ruamel"]
package.__package__ = "ruamel"
sys.modules["ruamel"] = package
from ruamel.yaml import YAML
import ruamel.yaml

if not ruamel.yaml.__file__.startswith(str(wheel) + "/ruamel/"):
    raise SystemExit("YAML came from an unexpected location.")
parser = YAML(typ="safe", pure=True)
parser.version = (1, 1)
if parser.load("plugins:\n  enabled: [foreign, ai-task-monitor]\n") != {
    "plugins": {"enabled": ["foreign", "ai-task-monitor"]}
}:
    raise SystemExit("Pinned YAML parser returned an unexpected result.")
print("Verified isolated Hermes Python and pinned YAML wheel.")
