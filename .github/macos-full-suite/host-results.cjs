'use strict';

// Host-side result writer for the blocked full-suite draft. The sandboxed
// XCTest process never receives a writable descriptor to this directory.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const batches = Object.freeze({
  'ClaudeProviderCombinedIsolationTests/testClaudeLossAndProviderReconnectRemainIsolatedWithV2Enabled': 'sender1',
  'ExternalProviderV2ChannelTests/testJavaScriptSenderUsesRealSocketWithoutProfileOrNetwork': 'sender2',
  'ExternalProviderV2SyntheticIPCTests/testTwoSyntheticProfilesUseRealLocalChannel': 'sender3',
  'HostedProductionSocketFixtureTests/testChangedMarkerAndSymlinkRootAreRejected': 'sender4',
});

function batchFor(selector) {
  const result = batches[selector];
  if (!result) throw new Error('Unknown isolated selector');
  return result;
}

function processExit(code, timedOut, outputExceeded, signal, error) {
  return code === 0 && !timedOut && !outputExceeded && !signal && !error ? '0\n' : '1\n';
}

function createHostRecorder(directory, controlRoot) {
  assert.equal(process.platform, 'darwin');
  assert.equal(process.env.GITHUB_ACTIONS, 'true');
  assert.equal(process.env.RUNNER_ENVIRONMENT, 'github-hosted');
  assert.equal(process.env.RUNNER_OS, 'macOS');
  assert.match(directory, /^\/Users\/runner\/work\/_temp\/aitm-card-control\.[A-Za-z0-9]{8}$/);
  assert.equal(controlRoot, path.join(directory, 'mount'));
  assert.equal(fs.realpathSync(directory), directory);
  const fd = fs.openSync(directory, fs.constants.O_RDONLY | fs.constants.O_DIRECTORY | fs.constants.O_NOFOLLOW);
  const identity = fs.fstatSync(fd);
  const same = (a, b) => a.dev === b.dev && a.ino === b.ino;
  function verify() {
    const opened = fs.fstatSync(fd), named = fs.lstatSync(directory);
    assert.ok(identity.isDirectory() && opened.isDirectory() && named.isDirectory() && !named.isSymbolicLink());
    assert.ok(same(identity, opened) && same(identity, named) && named.uid === process.getuid());
    assert.equal(named.mode & 0o777, 0o700);
  }
  function writeExclusive(filename, content) {
    verify();
    assert.match(filename, /^swift-test-(sender[1-4]\.(log|exit)|v2-write-probe)$/);
    const target = path.join(directory, filename);
    const file = fs.openSync(target, fs.constants.O_WRONLY | fs.constants.O_CREAT |
      fs.constants.O_EXCL | fs.constants.O_NOFOLLOW, 0o600);
    try {
      const before = fs.fstatSync(file), named = fs.lstatSync(target);
      assert.ok(before.isFile() && named.isFile() && !named.isSymbolicLink() && same(before, named));
      assert.ok(before.uid === process.getuid() && before.nlink === 1 && (before.mode & 0o777) === 0o600);
      fs.writeFileSync(file, content, 'utf8');
      fs.fsyncSync(file);
      const after = fs.fstatSync(file), current = fs.lstatSync(target);
      assert.ok(same(before, after) && same(before, current) && current.nlink === 1);
    } finally { fs.closeSync(file); }
    verify();
    return target;
  }
  verify();
  const probePath = writeExclusive('swift-test-v2-write-probe', 'synthetic-host-only\n');
  return {
    probePath,
    record(selector, output, status) {
      const batch = batchFor(selector);
      assert.equal(typeof output, 'string');
      assert.ok(status === '0\n' || status === '1\n');
      writeExclusive(`swift-test-${batch}.log`, output);
      writeExclusive(`swift-test-${batch}.exit`, status);
    },
    close() { verify(); fs.closeSync(fd); },
  };
}

module.exports = { batchFor, processExit, createHostRecorder };
