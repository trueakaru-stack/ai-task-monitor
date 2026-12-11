// Test-only guard for the real UID socket on a disposable hosted macOS runner.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { tmpdir } from 'node:os';

export function requireKimiObserverSandbox() {
  const env = process.env;
  assert.equal(process.platform, 'darwin');
  assert.equal(env.CI, 'true');
  assert.equal(env.GITHUB_ACTIONS, 'true');
  assert.equal(env.RUNNER_ENVIRONMENT, 'github-hosted');
  assert.equal(env.RUNNER_OS, 'macOS');
  assert.equal(env.AITM_MACOS_TEST_SANDBOX, '1');
  assert.ok(!('HOME' in env) && !('CODEX_HOME' in env));
  const temp = env.AITM_MACOS_TEST_ROOT;
  const denied = env.AITM_CI_DENIED_FILE;
  assert.match(temp || '', /^\/Users\/runner\/work\/_temp\/aitm-card-tests\.[A-Za-z0-9]{8}\/temp$/);
  assert.match(denied || '', /^\/Users\/runner\/work\/_temp\/aitm-profile-deny\.[A-Za-z0-9]{8}$/);
  assert.equal(fs.realpathSync(temp), temp);
  assert.equal(fs.realpathSync(tmpdir()), temp);
  const deniedInfo = fs.lstatSync(denied);
  assert.ok(deniedInfo.isFile() && !deniedInfo.isSymbolicLink() && deniedInfo.uid === process.getuid() &&
    deniedInfo.nlink === 1 && (deniedInfo.mode & 0o777) === 0o600);
  for (const mode of [fs.constants.O_RDONLY, fs.constants.O_WRONLY]) {
    try { const fd = fs.openSync(denied, mode | fs.constants.O_NOFOLLOW); fs.closeSync(fd); }
    catch (error) { if (error.code === 'EACCES' || error.code === 'EPERM') continue; throw error; }
    throw Error('The profile sandbox is not enforced.');
  }
  const directory = `/private/tmp/aitm-provider-${process.getuid()}`;
  assert.equal(env.AITM_KIMI_OBSERVER_ROOT, directory);
  if (!/^[a-f0-9]{64}$/.test(env.AITM_KIMI_OBSERVER_TOKEN || '')) {
    throw Error('Synthetic Kimi observer token is missing or invalid.');
  }
  const directoryFD = fs.openSync(directory, fs.constants.O_RDONLY | fs.constants.O_DIRECTORY | fs.constants.O_NOFOLLOW);
  let markerFD;
  try {
    const identity = fs.fstatSync(directoryFD);
    const before = fs.lstatSync(directory);
    assert.ok(before.isDirectory() && !before.isSymbolicLink() && before.uid === process.getuid() &&
      (before.mode & 0o777) === 0o700 && before.dev === identity.dev && before.ino === identity.ino);
    assert.equal(fs.realpathSync(directory), directory);
    const marker = path.join(directory, '.aitm-synthetic-owner');
    markerFD = fs.openSync(marker, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW);
    const markerIdentity = fs.fstatSync(markerFD);
    const verify = () => {
      const current = fs.lstatSync(directory), opened = fs.fstatSync(directoryFD);
      assert.ok(current.isDirectory() && !current.isSymbolicLink() && current.uid === process.getuid() &&
        (current.mode & 0o777) === 0o700 && current.dev === identity.dev && current.ino === identity.ino &&
        opened.dev === identity.dev && opened.ino === identity.ino);
      const markerPath = fs.lstatSync(marker), markerOpen = fs.fstatSync(markerFD);
      assert.ok(markerPath.isFile() && !markerPath.isSymbolicLink() && markerPath.uid === process.getuid() &&
        markerPath.nlink === 1 && (markerPath.mode & 0o777) === 0o600 && markerPath.size === 64 &&
        markerPath.dev === markerIdentity.dev && markerPath.ino === markerIdentity.ino &&
        markerOpen.dev === markerIdentity.dev && markerOpen.ino === markerIdentity.ino);
      const bytes = Buffer.alloc(64);
      assert.equal(fs.readSync(markerFD, bytes, 0, bytes.length, 0), bytes.length);
      assert.equal(bytes.toString('utf8'), env.AITM_KIMI_OBSERVER_TOKEN);
    };
    verify();
    return { directory, verify, close() { fs.closeSync(markerFD); fs.closeSync(directoryFD); } };
  } catch (error) {
    if (markerFD !== undefined) fs.closeSync(markerFD);
    fs.closeSync(directoryFD);
    throw error;
  }
}
