#!/bin/bash
# This program is executed only on disposable GitHub-hosted macOS runners.
set -euo pipefail
test "$GITHUB_ACTIONS" = true
test "$RUNNER_ENVIRONMENT" = github-hosted
test "$RUNNER_OS" = macOS

task_root="$AITM_TEST_TASK_ROOT"
task_control="$AITM_TEST_CONTROL_ROOT"
task_policy="$task_control/profile-offline.sb"
task_run="$task_control/run-isolated"
task_guard="$task_root/source/.github/macos-xctest-load-guard/preflight.m"
task_object="$task_root/temp/xctest-preflight.o"
task_sdk="$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
task_clang="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang"
task_swift="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift"
task_xctest="$DEVELOPER_DIR/usr/bin/xctest"

cd "$task_root/source"
git diff --quiet HEAD -- .github/macos-xctest-load-guard macos
test -z "$(git ls-files --others --exclude-standard -- .github/macos-xctest-load-guard macos)"
test "$(git rev-parse HEAD)" = "$GITHUB_SHA"
test "$(git rev-parse HEAD:macos/Package.swift)" = 144202dfc5f413e896867b219af2e0c3dc621897
test "$(git hash-object macos/Package.swift)" = 144202dfc5f413e896867b219af2e0c3dc621897
test -f "$task_guard" && test ! -L "$task_guard"
task_marker_stat="$(AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/stat -f '%u:%Lp:%l' "$AITM_TEST_DENIED_FILE")"
test "$task_marker_stat" = "$(/usr/bin/id -u):600:1"
task_native="$(AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" "$task_swift" -e 'import Foundation; print(FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL.path)')"
case "$task_native" in /*) ;; *) echo 'Foundation temp is not absolute.' >&2; exit 1;; esac
test "$task_native" != / && test -d "$task_native" && test ! -L "$task_native"
task_suffix="aitm-ci-$(/usr/bin/uuidgen)"
test ! -e "$task_native/$task_suffix" && test ! -L "$task_native/$task_suffix"

# Build a test-only manifest variant derived from the pinned manifest.  The
# linker object belongs to the test target only; Package.swift is unchanged.
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" "$task_clang" \
  -fobjc-arc -mmacosx-version-min=13.0 -isysroot "$task_sdk" -c "$task_guard" -o "$task_object"
test -s "$task_object" && test ! -L "$task_object"
cd "$task_root/source/macos"
task_manifest="$task_root/source/macos/Package@swift-6.swift"
test ! -e "$task_manifest" && test ! -L "$task_manifest"
case "$task_object" in /Users/runner/work/_temp/aitm-card-tests.*/temp/xctest-preflight.o) ;; *) exit 1;; esac
/usr/bin/awk -v object="$task_object" '
  $0 == "            path: \"Tests/AITaskMonitorTests\"" {
    print "            path: \"Tests/AITaskMonitorTests\","
    print "            linkerSettings: [.unsafeFlags([\"-Xlinker\", \"" object "\"]) ]"
    changed += 1; next
  }
  { print }
  END { if (changed != 1) exit 1 }
' Package.swift > "$task_manifest"
task_manifest_digest="$(/usr/bin/shasum -a 256 "$task_manifest")"
task_manifest_digest="${task_manifest_digest%% *}"
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/env "DIRHELPER_USER_DIR_SUFFIX=$task_suffix" \
  "$task_swift" package --disable-sandbox dump-package > "$task_root/temp/selected-manifest.json"
AITM_GUARD_EXPECT="$task_object" "$AITM_TEST_NODE_BIN" - "$task_root/temp/selected-manifest.json" <<'NODE'
const fs = require('node:fs');
const manifest = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const find = value => value === process.env.AITM_GUARD_EXPECT ||
  (value && typeof value === 'object' && Object.values(value).some(find));
const testTargets = manifest.targets.filter(target => target.name === 'AITaskMonitorTests');
const appTargets = manifest.targets.filter(target => target.name === 'AITaskMonitor');
if (testTargets.length !== 1 || appTargets.length !== 1 || !find(testTargets[0]) || find(appTargets[0])) {
  throw new Error('SwiftPM did not select the test-only scoped manifest');
}
NODE
echo 'SwiftPM selected the generated scoped manifest.'
task_swift_flags=(--cache-path "$task_root/swift-cache" --config-path "$task_root/swift-config" --security-path "$task_root/swift-security")
# macOS refuses SwiftPM's nested sandbox; the already-verified outer offline
# sandbox remains in force for this build and all of its subprocesses.
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/env "DIRHELPER_USER_DIR_SUFFIX=$task_suffix" \
  "$task_swift" build --disable-sandbox --build-tests \
  "${task_swift_flags[@]}"
task_bin="$(AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/env "DIRHELPER_USER_DIR_SUFFIX=$task_suffix" \
  "$task_swift" build --disable-sandbox --show-bin-path "${task_swift_flags[@]}")"
task_built_bundle="$task_bin/AITaskMonitorPackageTests.xctest"
test -d "$task_built_bundle" && test ! -L "$task_built_bundle"
PS4='+ guard-probe:${LINENO}: '
set -x

# Freeze the test bundle on a verified read-only image.  The backing inode is
# unlinked while open, so code running inside the sandbox cannot rewrite it.
task_stage="$task_root/xctest-stage"
task_mount="$task_root/xctest-readonly"
task_image="$task_root/temp/xctest-readonly.dmg"
/bin/mkdir "$task_stage" "$task_mount"
/usr/bin/ditto "$task_built_bundle" "$task_stage/AITaskMonitorPackageTests.xctest"
/usr/bin/hdiutil makehybrid -hfs -hfs-volume-name 'AITM XCTest' -o "$task_image" "$task_stage"
test -f "$task_image" && test ! -L "$task_image"
test "$(/usr/bin/stat -f %l "$task_image")" = 1
task_image_identity="$(/usr/bin/stat -f '%d:%i:%l' "$task_image")"
task_attached=''
detach_image() {
  if test "$task_attached" = yes; then /usr/bin/hdiutil detach "$task_mount" >/dev/null 2>&1 || true; fi
}
trap detach_image EXIT
task_attached=yes
/usr/bin/hdiutil attach -plist -readonly -nobrowse -noautoopen -mountpoint "$task_mount" "$task_image" > "$task_root/temp/xctest-attach.plist"
task_mount_found=0
for task_index in {0..15}; do
  task_value="$(/usr/libexec/PlistBuddy -c "Print :system-entities:$task_index:mount-point" "$task_root/temp/xctest-attach.plist" 2>/dev/null || true)"
  if test "$task_value" = "$task_mount"; then
    test "$(/usr/libexec/PlistBuddy -c "Print :system-entities:$task_index:volume-kind" "$task_root/temp/xctest-attach.plist")" = hfs
    task_mount_found=$((task_mount_found + 1))
  fi
done
test "$task_mount_found" = 1
test "$(/usr/bin/stat -f %d "$task_mount")" != "$(/usr/bin/stat -f %d "$task_root")"
if /usr/bin/touch "$task_mount/.read-only-check" >"$task_root/temp/xctest-readonly.log" 2>&1; then
  echo 'The XCTest image was not mounted read-only.' >&2; exit 1
fi
/usr/bin/grep -Eiq 'read-only file system' "$task_root/temp/xctest-readonly.log"
if AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/touch "$task_mount/.sandbox-read-only-check" >"$task_root/temp/xctest-sandbox-readonly.log" 2>&1; then
  echo 'The sandbox unexpectedly modified the XCTest image.' >&2; exit 1
fi
test "$(/usr/bin/stat -f '%d:%i:%l' "$task_image")" = "$task_image_identity"
/usr/bin/perl -e '
  use strict; use warnings; use Fcntl qw(O_RDONLY O_NOFOLLOW :mode);
  my $path = shift;
  sysopen(my $fh, $path, O_RDONLY | O_NOFOLLOW) or die "open failed: $!";
  my @fd = stat($fh); my @entry = lstat($path);
  die "unexpected image identity" unless @fd && @entry && S_ISREG($fd[2])
    && $fd[0] == $entry[0] && $fd[1] == $entry[1] && $fd[3] == 1 && $entry[3] == 1;
  unlink($path) == 1 or die "unlink failed: $!";
  my @after = stat($fh);
  die "backing inode changed or remains linked" unless @after && $after[0] == $fd[0]
    && $after[1] == $fd[1] && $after[3] == 0;
  close($fh) or die "close failed: $!";
' "$task_image"
test ! -e "$task_image" && test ! -L "$task_image"
task_bundle="$task_mount/AITaskMonitorPackageTests.xctest"
task_test_exec="$task_bundle/Contents/MacOS/AITaskMonitorPackageTests"
test -d "$task_bundle" && test ! -L "$task_bundle"
test -f "$task_test_exec" && test ! -L "$task_test_exec"
task_binary_digest="$(/usr/bin/shasum -a 256 "$task_test_exec")"
task_binary_digest="${task_binary_digest%% *}"
has_preflight_symbol() {
  /usr/bin/nm -g "$1" 2>/dev/null | /usr/bin/grep -E '[[:space:]]_aitm_xctest_preflight$' >/dev/null
}
verify_test_executable() {
  local actual
  local expected="${2:-$task_binary_digest}"
  test -f "$1" && test ! -L "$1" || return 1
  actual="$(/usr/bin/shasum -a 256 "$1")"
  test "${actual%% *}" = "$expected" || return 1
  has_preflight_symbol "$1"
}
if ! verify_test_executable "$task_test_exec"; then
  echo 'The immutable XCTest executable lacks the expected guard or has changed.' >&2
  /usr/bin/nm -g "$task_test_exec" 2>/dev/null | /usr/bin/grep -E 'aitm_xctest_preflight' || true
  exit 1
fi
test -f "$task_bin/AITaskMonitor" && test ! -L "$task_bin/AITaskMonitor"
/usr/bin/nm -g "$task_bin/AITaskMonitor" > "$task_root/temp/app-symbols.txt"
if /usr/bin/grep -Eq '[[:space:]]_aitm_xctest_preflight$' "$task_root/temp/app-symbols.txt"; then
  echo 'The test-only constructor leaked into the app binary.' >&2; exit 1
fi
echo 'Verified the app binary has no test-only constructor symbol.'
task_no_guard_digest="$(/usr/bin/shasum -a 256 "$task_bin/AITaskMonitor")"
task_no_guard_digest="${task_no_guard_digest%% *}"
if verify_test_executable "$task_bin/AITaskMonitor" "$task_no_guard_digest"; then
  echo 'Missing-constructor check failed.' >&2; exit 1
fi
/bin/cp "$task_test_exec" "$task_root/temp/tampered-test-exec"
printf x >> "$task_root/temp/tampered-test-exec"
if verify_test_executable "$task_root/temp/tampered-test-exec"; then echo 'Modified-bundle check failed.' >&2; exit 1; fi
set +x
echo 'Verified the constructor in an immutable test bundle; missing or modified binaries are rejected.'

task_selector='AITaskMonitorTests.DeepSeekIntegrationTests/testScopeValidation'

assert_boundary() {
  (cd "$task_control" && /usr/bin/shasum -a 256 -c controls.sha256 >/dev/null)
  test "$(git -C "$task_root/source" hash-object macos/Package.swift)" = 144202dfc5f413e896867b219af2e0c3dc621897
  local current_manifest_digest
  current_manifest_digest="$(/usr/bin/shasum -a 256 "$task_manifest")"
  test "${current_manifest_digest%% *}" = "$task_manifest_digest"
  AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" "$AITM_TEST_PYTHON_BIN" -I -S -B -c '
import errno, os
assert "HOME" not in os.environ and "CODEX_HOME" not in os.environ
for access in (os.O_RDONLY, os.O_WRONLY):
    try:
        descriptor = os.open(os.environ["AITM_CI_DENIED_FILE"], access | os.O_NOFOLLOW)
    except OSError as error:
        assert error.errno in (errno.EACCES, errno.EPERM), error.errno
    else:
        os.close(descriptor)
        raise SystemExit("Sandbox failed to deny profile marker access")
'
}

# SwiftPM's Darwin discovery helper loads the bundle without running test
# methods. Probe that distinct process against the same read-only image.
task_helper="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-xctest-helper"
task_frameworks="$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/Library/Frameworks:$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/Library/PrivateFrameworks"
test -f "$task_helper" && test -x "$task_helper"
assert_boundary
verify_test_executable "$task_test_exec"
task_discovery_exit=0
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/env "DYLD_FRAMEWORK_PATH=$task_frameworks" \
  "$task_helper" "$task_bundle" "$task_root/temp/discovery-refused.json" \
  > "$task_root/temp/discovery-refused.log" 2>&1 || task_discovery_exit=$?
test "$task_discovery_exit" = 73
/usr/bin/grep -q '^AITM_XCTEST_PREFLIGHT_REFUSED$' "$task_root/temp/discovery-refused.log"
test ! -s "$task_root/temp/discovery-refused.json"
if /usr/bin/grep -Eq 'Test Case .* started|AITM_XCTEST_PREFLIGHT_OK' "$task_root/temp/discovery-refused.log"; then
  echo 'Rejected discovery reached a test or claimed an accepted preflight.' >&2; exit 1
fi
assert_boundary
verify_test_executable "$task_test_exec"
AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/env \
  "DIRHELPER_USER_DIR_SUFFIX=$task_suffix" "DYLD_FRAMEWORK_PATH=$task_frameworks" \
  "$task_helper" "$task_bundle" "$task_root/temp/discovery.json" > "$task_root/temp/discovery.log" 2>&1
test "$(/usr/bin/grep -c '^AITM_XCTEST_PREFLIGHT_OK$' "$task_root/temp/discovery.log")" = 1
if /usr/bin/grep -Eq 'Test Case .* started|AITM_XCTEST_PREFLIGHT_REFUSED' "$task_root/temp/discovery.log"; then
  echo 'Discovery unexpectedly ran a test or rejected its own preflight.' >&2; exit 1
fi
"$AITM_TEST_NODE_BIN" - "$task_root/temp/discovery.json" <<'NODE'
const fs = require('node:fs');
const raw = fs.readFileSync(process.argv[2], 'utf8');
const parsed = JSON.parse(raw);
if (!raw.includes('testScopeValidation') || !raw.includes('testHighPrecisionForeignNumberSurvivesConnectAndDisconnect')) {
  throw new Error('The discovery result omitted known synthetic selectors');
}
const shape = (value, depth) => depth === 0 ? typeof value : Array.isArray(value)
  ? [value.length, value.length ? shape(value[0], depth - 1) : null]
  : value && typeof value === 'object'
    ? Object.fromEntries(Object.entries(value).map(([key, item]) => [key, shape(item, depth - 1)]))
    : typeof value;
console.log(`Discovery JSON structure: ${JSON.stringify(shape(parsed, 6))}`);
NODE
verify_test_executable "$task_test_exec"
echo 'Discovery refused invalid environment and listed known tests in a separate guarded process.'
if test "${AITM_FULL_SUITE_RETAIN:-0}" = 1; then
  task_control_parent="$(dirname "$task_control")"
  task_host_catalog="$task_control_parent/swift-test-catalog.json"
  test ! -e "$task_host_catalog" && test ! -L "$task_host_catalog"
  /usr/bin/install -m 0400 "$task_root/temp/discovery.json" "$task_host_catalog"
fi

expect_refusal() {
  local task_log="$1"; shift
  local task_exit=0
  assert_boundary
  verify_test_executable "$task_test_exec"
  AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/env "$@" "$task_xctest" \
    -XCTest "$task_selector" "$task_bundle" > "$task_log" 2>&1 || task_exit=$?
  test "$task_exit" = 73
  /usr/bin/grep -q '^AITM_XCTEST_PREFLIGHT_REFUSED$' "$task_log"
  if /usr/bin/grep -Eq 'Test Case .* started|AITM_XCTEST_PREFLIGHT_OK' "$task_log"; then
    echo 'The negative case reached a test or claimed an accepted preflight.' >&2; exit 1
  fi
  verify_test_executable "$task_test_exec"
}

expect_refusal "$task_root/temp/no-suffix.log"
/usr/bin/touch "$task_root/temp/allowed-marker"
expect_refusal "$task_root/temp/accessible-marker.log" \
  "DIRHELPER_USER_DIR_SUFFIX=$task_suffix" "AITM_CI_DENIED_FILE=$task_root/temp/allowed-marker"
expect_refusal "$task_root/temp/mismatched-temp.log" \
  "DIRHELPER_USER_DIR_SUFFIX=$task_suffix" "TMPDIR=$task_root/temp/wrong-temp"
echo 'Three invalid environments refused before XCTest started a test.'

selectors=(
  'AITaskMonitorTests.DeepSeekIntegrationTests/testScopeValidation'
  'AITaskMonitorTests.ClaudeIntegrationPreservationIndependentTests/testHighPrecisionForeignNumberSurvivesConnectAndDisconnect'
)
test "${#selectors[@]}" = 2
for task_selector in "${selectors[@]}"; do
  task_hash="$(printf '%s' "$task_selector" | /usr/bin/shasum | cut -c 1-12)"
  task_log="$task_root/temp/preflight-$task_hash.log"
  assert_boundary
  verify_test_executable "$task_test_exec"
  AITM_TEST_SANDBOX_POLICY="$task_policy" "$task_run" /usr/bin/env \
    "DIRHELPER_USER_DIR_SUFFIX=$task_suffix" "$task_xctest" \
    -XCTest "$task_selector" "$task_bundle" 2>&1 | tee "$task_log"
  if /usr/bin/grep -Eiq 'Test Case .* skipped|[1-9][0-9]* tests? skipped|AITM_XCTEST_PREFLIGHT_REFUSED' "$task_log"; then
    echo "A selected test or its preflight failed: $task_selector" >&2; exit 1
  fi
  /usr/bin/grep -Eq 'Executed 1 tests?, with 0 failures' "$task_log"
  /usr/bin/awk '
    /^AITM_XCTEST_PREFLIGHT_OK$/ { preflight += 1 }
    /Test Case .* started/ { if (preflight != 1) exit 1; started += 1 }
    END { if (preflight != 1 || started != 1) exit 1 }
  ' "$task_log"
  verify_test_executable "$task_test_exec"
done
echo 'Verified an accepted image-load preflight in each of two independent XCTest processes.'
if test "${AITM_FULL_SUITE_RETAIN:-0}" = 1; then
  test -f "$task_manifest" && test ! -L "$task_manifest"
  task_final_manifest_digest="$(/usr/bin/shasum -a 256 "$task_manifest")"
  test "${task_final_manifest_digest%% *}" = "$task_manifest_digest"
  /bin/rm "$task_manifest"
  case "${GITHUB_ENV:-}" in "$RUNNER_TEMP"/_runner_file_commands/*) ;; *) exit 1;; esac
  test -f "$GITHUB_ENV" && test ! -L "$GITHUB_ENV"
  {
    printf 'AITM_TEST_BIN=%s\n' "$task_mount"
    printf 'AITM_TEST_APP_BIN=%s\n' "$task_bin/AITaskMonitor"
    printf 'AITM_FOUNDATION_SUFFIX=%s\n' "$task_suffix"
    printf 'AITM_TEST_DISCOVERY_JSON=%s\n' "$task_host_catalog"
  } >> "$GITHUB_ENV"
  task_attached=''
  trap - EXIT
else
  /usr/bin/hdiutil detach "$task_mount"
  task_attached=''
  trap - EXIT
fi
