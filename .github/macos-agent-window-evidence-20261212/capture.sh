#!/bin/bash
set -euo pipefail

# Diagnostic only: the caller supplies an already verified DMG under the
# disposable runner root. This script never reads a real Codex profile.
test "$#" = 5
task_dmg="$1"
task_expected_sha="$2"
task_language="$3"
task_theme="$4"
task_version="$5"
test "${GITHUB_ACTIONS:-}" = true
test "${RUNNER_ENVIRONMENT:-}" = github-hosted
test "${RUNNER_OS:-}" = macOS
task_root="${AITM_TEST_TASK_ROOT:?}"
task_control="${AITM_TEST_CONTROL_ROOT:?}"
task_run="$task_control/run-isolated"
task_policy="$task_control/profile-offline.sb"
task_node="${AITM_TEST_NODE_BIN:?}"
case "$task_root" in /Users/runner/work/_temp/aitm-card-tests.*) ;; *) exit 1;; esac
case "$task_control" in /Users/runner/work/_temp/aitm-card-control.*/mount) ;; *) exit 1;; esac
case "$task_dmg" in "$task_root"/*) ;; *) exit 1;; esac
[[ "$task_expected_sha" =~ ^[0-9a-f]{64}$ ]]
[[ "$task_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
case "$task_language" in ru|en) ;; *) exit 1;; esac
case "$task_theme" in light|dark) ;; *) exit 1;; esac
test -d "$task_root" && test ! -L "$task_root"
test "$(cd -P "$task_root" && pwd -P)" = "$task_root"
test -f "$task_dmg" && test ! -L "$task_dmg"
test "$(/usr/bin/stat -f %l "$task_dmg")" = 1
"$task_node" - "$task_root" "$task_dmg" <<'NODE'
const fs = require('node:fs');
const path = require('node:path');
const [root, file] = process.argv.slice(2);
if (!path.isAbsolute(root) || !path.isAbsolute(file) || fs.realpathSync(root) !== root || fs.realpathSync(file) !== file) {
  throw new Error('The image or task root is not a resolved absolute path');
}
const relative = path.relative(root, file);
if (!relative || relative.startsWith('../') || path.isAbsolute(relative)) throw new Error('The image is outside the task root');
let current = root;
for (const [index, part] of relative.split('/').entries()) {
  current = path.join(current, part);
  const item = fs.lstatSync(current);
  if (item.isSymbolicLink()) throw new Error('The image path contains a symbolic link');
  if (index < relative.split('/').length - 1 && !item.isDirectory()) throw new Error('A parent is not a directory');
  if (index === relative.split('/').length - 1 && (!item.isFile() || item.nlink !== 1)) throw new Error('The image is not a unique file');
}
NODE
test "$(/usr/bin/shasum -a 256 "$task_dmg" | /usr/bin/awk '{print $1}')" = "$task_expected_sha"
(cd "$task_control" && /usr/bin/shasum -a 256 -c controls.sha256)
if AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /bin/cat "$AITM_TEST_DENIED_FILE" >/dev/null 2>&1; then
  echo 'The profile read guard is not active.' >&2; exit 1
fi
task_fixture="$(/usr/bin/mktemp -d "$task_root/temp/aitm-live-app.XXXXXXXX")"
case "$task_fixture" in "$task_root"/temp/aitm-live-app.*) ;; *) exit 1;; esac
test -d "$task_fixture" && test ! -L "$task_fixture"
test "$(cd -P "$task_fixture" && pwd -P)" = "$task_fixture"
/bin/mkdir -m 700 "$task_fixture/mount"
task_mount="$task_fixture/mount"
task_pid=''
task_binary=''
task_mounted=''
cleanup() {
  if [[ "$task_pid" =~ ^[0-9]+$ ]] && test -n "$task_binary"; then
    task_current="$(/bin/ps -p "$task_pid" -o comm= 2>/dev/null || true)"
    if test "$task_current" = "$task_binary"; then
      /bin/kill -TERM "$task_pid" 2>/dev/null || true
      wait "$task_pid" 2>/dev/null || true
    fi
  fi
  if test "$task_mounted" = yes; then /usr/bin/hdiutil detach "$task_mount" >/dev/null 2>&1 || true; fi
}
trap cleanup EXIT

AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/hdiutil verify "$task_dmg"
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/hdiutil attach -plist -readonly -nobrowse -noautoopen \
  -mountpoint "$task_mount" "$task_dmg" > "$task_fixture/attach.plist"
task_mounted=yes
task_matches=0
for task_index in {0..15}; do
  task_value="$(/usr/libexec/PlistBuddy -c "Print :system-entities:$task_index:mount-point" "$task_fixture/attach.plist" 2>/dev/null || true)"
  if test "$task_value" = "$task_mount"; then task_matches=$((task_matches + 1)); fi
done
test "$task_matches" = 1
task_app="$task_mount/AI Task Monitor.app"
task_binary="$task_app/Contents/MacOS/AITaskMonitor"
test -d "$task_app" && test ! -L "$task_app" && test -x "$task_binary" && test ! -L "$task_binary"
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/codesign --verify --deep --strict "$task_app"
test "$(/usr/bin/plutil -extract AITaskMonitorReleaseVersion raw -o - "$task_app/Contents/Info.plist")" = "$task_version"
test "$(/usr/bin/plutil -extract CFBundleShortVersionString raw -o - "$task_app/Contents/Info.plist")" = "$task_version"
task_scripts="$task_root/source/.github/macos-agent-window-evidence-20261212"
task_swiftc="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" "$task_node" "$task_scripts/fixtures.mjs" create "$task_fixture" "$task_language"
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" "$task_swiftc" -parse-as-library \
  "$task_scripts/CaptureWindow.swift" -o "$task_fixture/capture-window"
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/env \
  "CODEX_HOME=$task_fixture/codex" "AI_TASK_MONITOR_SUPPORT_DIR=$task_fixture/support" \
  "CFFIXED_USER_HOME=$task_fixture/home" "$task_binary" -languageMode "$task_language" -appearanceMode "$task_theme" >"$task_fixture/application.log" 2>&1 &
task_pid=$!
sleep 2
test "$(/bin/ps -p "$task_pid" -o comm=)" = "$task_binary"
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" "$task_node" "$task_scripts/fixtures.mjs" activate "$task_fixture" "$task_language"
sleep 4
test "$(/bin/ps -p "$task_pid" -o comm=)" = "$task_binary"
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" "$task_fixture/capture-window" "$task_pid" "$task_fixture" "$task_binary" "$task_language" "$task_theme" "$task_version"
for task_capture in "$task_fixture/agents-expanded-$task_version-$task_language-$task_theme.png" "$task_fixture/agents-bottom-$task_version-$task_language-$task_theme.png"; do
  test -s "$task_capture"
  test ! -L "$task_capture"
  printf 'Captured running-app window: %s\n' "$task_capture"
done
printf 'Inspected image SHA-256: %s\n' "$task_expected_sha"
(cd "$task_control" && /usr/bin/shasum -a 256 -c controls.sha256)
