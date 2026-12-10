"""Fail-closed sandbox checks shared by the macOS Hermes integration fixtures."""

import errno
import os
from pathlib import Path
import re
import stat
import sys


_SANDBOX_VARIABLES = (
    "CI", "GITHUB_ACTIONS", "RUNNER_ENVIRONMENT", "RUNNER_OS",
    "AITM_MACOS_TEST_SANDBOX", "AITM_MACOS_TEST_ROOT", "AITM_CI_DENIED_FILE",
)


def disposable_test_root():
    if sys.platform != "darwin":
        return None
    env = os.environ
    if (env.get("CI") != "true" or env.get("GITHUB_ACTIONS") != "true"
            or env.get("RUNNER_ENVIRONMENT") != "github-hosted" or env.get("RUNNER_OS") != "macOS"
            or env.get("AITM_MACOS_TEST_SANDBOX") != "1" or "HOME" in env or "CODEX_HOME" in env):
        raise RuntimeError("A disposable macOS profile sandbox is required.")
    root_text = env.get("AITM_MACOS_TEST_ROOT", "")
    marker_text = env.get("AITM_CI_DENIED_FILE", "")
    if not root_text.startswith("/Users/") or not marker_text.startswith("/Users/"):
        raise RuntimeError("Synthetic Hermes test paths are required.")
    root, marker = Path(root_text), Path(marker_text)
    task_root = root.parent
    if (str(root) != root_text or os.path.normpath(root_text) != root_text or root.name != "temp"
            or re.fullmatch(r"aitm-macos-tests\.[A-Za-z0-9]{8}", task_root.name) is None
            or re.fullmatch(r"aitm-profile-deny\.[A-Za-z0-9]{8}", marker.name) is None
            or marker.parent != task_root.parent or root.resolve(strict=True) != root):
        raise RuntimeError("Synthetic Hermes test paths are invalid.")
    current = Path("/")
    for part in root.parts[1:]:
        current = current / part
        if not stat.S_ISDIR(current.lstat().st_mode):
            raise RuntimeError("Synthetic Hermes test root contains a redirected component.")
    marker_info = marker.lstat()
    if (not stat.S_ISREG(marker_info.st_mode) or marker_info.st_uid != os.getuid()
            or stat.S_IMODE(marker_info.st_mode) != 0o600):
        raise RuntimeError("The profile sandbox marker is invalid.")
    # Test both operations without reading or modifying the marker itself.
    for access in (os.O_RDONLY, os.O_WRONLY):
        try:
            descriptor = os.open(marker, access | os.O_NOFOLLOW)
        except OSError as error:
            if error.errno not in (errno.EACCES, errno.EPERM):
                raise RuntimeError("The profile sandbox marker could not be verified.") from error
        else:
            os.close(descriptor)
            raise RuntimeError("The profile sandbox did not block the marker.")
    return root


def child_environment(environment, test_root):
    if test_root is None:
        return environment
    result = dict(environment)
    result.pop("HOME", None)
    result.pop("CODEX_HOME", None)
    for name in _SANDBOX_VARIABLES:
        result[name] = os.environ[name]
    return result


def require_fixture_root(path, test_root):
    if test_root is None:
        return
    if path.parent != test_root or path.resolve(strict=True) != path:
        raise RuntimeError("The synthetic Hermes fixture was redirected.")
