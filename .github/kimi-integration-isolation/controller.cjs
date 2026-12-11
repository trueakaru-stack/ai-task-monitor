'use strict';

// This host-side controller only allocates synthetic resources on a disposable
// GitHub-hosted runner. All code under test runs through the read-only policy.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const net = require('node:net');
const path = require('node:path');
const { spawn, spawnSync } = require('node:child_process');
const { once } = require('node:events');

const env = process.env;
const accounted = env.AITM_KIMI_ACCOUNTED === '1';
for (const name of ['AITM_TEST_TASK_ROOT', 'AITM_TEST_CONTROL_ROOT', 'AITM_TEST_DENIED_FILE',
  'AITM_TEST_NODE_BIN', 'AITM_TEST_NODE_ROOT', 'AITM_TEST_PYTHON_BIN', 'AITM_TEST_BIN', 'DEVELOPER_DIR']) assert.ok(env[name], `Missing ${name}`);
assert.equal(env.GITHUB_ACTIONS, 'true');
assert.equal(env.RUNNER_ENVIRONMENT, 'github-hosted');
assert.equal(env.RUNNER_OS, 'macOS');
assert.equal(process.platform, 'darwin');
assert.match(env.AITM_TEST_TASK_ROOT, /^\/Users\/runner\/work\/_temp\/aitm-card-tests\.[A-Za-z0-9]{8}$/);
assert.equal(fs.realpathSync(env.AITM_TEST_TASK_ROOT), env.AITM_TEST_TASK_ROOT);
const temp = path.join(env.AITM_TEST_TASK_ROOT, 'temp');
assert.equal(fs.realpathSync(temp), temp);
const parent = fs.lstatSync('/private/tmp');
assert.ok(parent.isDirectory() && !parent.isSymbolicLink() && parent.uid === 0 && (parent.mode & 0o1000));
assert.equal(fs.realpathSync('/private/tmp'), '/private/tmp');
for (const flag of ['O_DIRECTORY', 'O_NOFOLLOW', 'O_EXCL']) assert.ok(fs.constants[flag], `Missing ${flag}`);

const run = path.join(env.AITM_TEST_CONTROL_ROOT, 'run-isolated');
const policy = path.join(env.AITM_TEST_CONTROL_ROOT, 'profile-external-socket.sb');
const offline = path.join(env.AITM_TEST_CONTROL_ROOT, 'profile-offline.sb');
const source = path.join(env.AITM_TEST_TASK_ROOT, 'source');
const negative = path.join(source, '.github/kimi-integration-isolation/negative.cjs');
const allocator = path.join(source, '.github/kimi-integration-isolation/allocate.py');
const testSource = path.join(source, 'macos/Tests/AITaskMonitorTests/KimiIntegrationTests.swift');
const bundle = path.join(env.AITM_TEST_BIN, 'AITaskMonitorPackageTests.xctest');
const xctest = path.join(env.DEVELOPER_DIR, 'usr/bin/xctest');
assert.match(env.AITM_TEST_CONTROL_ROOT, /^\/Users\/runner\/work\/_temp\/aitm-card-control\.[A-Za-z0-9]{8}\/mount$/);
assert.equal(fs.realpathSync(env.AITM_TEST_CONTROL_ROOT), env.AITM_TEST_CONTROL_ROOT);
for (const file of [run, policy, offline, negative, allocator, testSource]) {
  const info = fs.lstatSync(file);
  assert.ok(info.isFile() && !info.isSymbolicLink(), `Unsafe probe input: ${file}`);
}
if (accounted) {
  assert.equal(env.AITM_TEST_BIN, path.join(env.AITM_TEST_TASK_ROOT, 'xctest-readonly'));
  assert.equal(fs.realpathSync(bundle), bundle);
  assert.match(env.AITM_KIMI_FOUNDATION_SUFFIX || '', /^aitm-ci-[A-Fa-f0-9-]{36}$/);
  assert.match(env.AITM_KIMI_RESULT_PROBE || '', /^\/Users\/runner\/work\/_temp\/aitm-card-control\.[A-Za-z0-9]{8}\/swift-test-isolation-write-probe$/);
} else {
  assert.ok(fs.realpathSync(bundle).startsWith(source + '/macos/.build/'));
}
const sameIdentity = (a, b) => a.dev === b.dev && a.ino === b.ino;
const developer = fs.realpathSync(env.DEVELOPER_DIR);
const realXCTest = fs.realpathSync(xctest);
const expectedLink = '../../Platforms/MacOSX.platform/Developer/Library/Xcode/Agents/xctest';
const expectedTarget = path.join(developer, 'Platforms/MacOSX.platform/Developer/Library/Xcode/Agents/xctest');
const linkInfo = fs.lstatSync(xctest);
assert.ok(linkInfo.isSymbolicLink() && fs.readlinkSync(xctest) === expectedLink && realXCTest === expectedTarget);
function sealFile(file) {
  const fd = fs.openSync(file, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW);
  const info = fs.fstatSync(fd), named = fs.lstatSync(file);
  assert.ok(info.isFile() && named.isFile() && !named.isSymbolicLink() && sameIdentity(info, named) &&
    (info.uid === 0 || info.uid === process.getuid()) && (info.mode & 0o022) === 0 &&
    (info.mode & 0o111) !== 0 && info.size > 0 && info.size <= 512 * 1024 * 1024);
  function digest() {
    const hash = crypto.createHash('sha256'), buffer = Buffer.alloc(65536);
    let offset = 0;
    for (;;) {
      const count = fs.readSync(fd, buffer, 0, buffer.length, offset);
      if (!count) break;
      hash.update(buffer.subarray(0, count)); offset += count;
      assert.ok(offset <= info.size, 'Executable grew while hashing');
    }
    assert.equal(offset, info.size);
    return hash.digest('hex');
  }
  const initial = digest();
  return { fd, verify() {
    const current = fs.lstatSync(file), opened = fs.fstatSync(fd);
    assert.ok(current.isFile() && !current.isSymbolicLink() && sameIdentity(info, current) && sameIdentity(info, opened) &&
      current.uid === info.uid && current.gid === info.gid && (current.mode & 0o777) === (info.mode & 0o777) &&
      current.size === info.size && digest() === initial, 'Executable changed during the probe');
  } };
}
const sealedXCTest = sealFile(realXCTest);
const testBinary = path.join(bundle, 'Contents/MacOS/AITaskMonitorPackageTests');
const sealedBundle = sealFile(testBinary);
if (accounted) {
  try { const fd = fs.openSync(testBinary, fs.constants.O_WRONLY | fs.constants.O_NOFOLLOW); fs.closeSync(fd); assert.fail('XCTest bundle is writable.'); }
  catch (error) { if (error.code !== 'EROFS') throw error; }
  const symbols = spawnSync('/usr/bin/nm', ['-g', testBinary], { encoding: 'utf8', timeout: 10000, maxBuffer: 32 * 1024 * 1024 });
  assert.equal(symbols.status, 0);
  assert.match(symbols.stdout, /\s_aitm_xctest_preflight$/m);
}
const realNode = fs.realpathSync(env.AITM_TEST_NODE_BIN);
const nodeRoot = fs.realpathSync(env.AITM_TEST_NODE_ROOT);
assert.ok(nodeRoot.startsWith('/Users/runner/hostedtoolcache/node/') && realNode === path.join(nodeRoot, 'bin/node'));
const sealedNode = sealFile(realNode);
function verifyExecutables() {
  const link = fs.lstatSync(xctest);
  assert.ok(link.isSymbolicLink() && sameIdentity(linkInfo, link) && fs.readlinkSync(xctest) === expectedLink &&
    fs.realpathSync(xctest) === expectedTarget);
  sealedXCTest.verify(); sealedBundle.verify(); sealedNode.verify();
}
for (const file of [run, policy, offline]) {
  try { const fd = fs.openSync(file, fs.constants.O_WRONLY | fs.constants.O_NOFOLLOW); fs.closeSync(fd); assert.fail('Sandbox control is writable.'); }
  catch (error) { if (error.code !== 'EROFS') throw error; }
}
assert.match(env.AITM_TEST_DENIED_FILE, /^\/Users\/runner\/work\/_temp\/aitm-profile-deny\.[A-Za-z0-9]{8}$/);
const deniedInfo = fs.lstatSync(env.AITM_TEST_DENIED_FILE);
assert.ok(deniedInfo.isFile() && !deniedInfo.isSymbolicLink() && deniedInfo.uid === process.getuid() && deniedInfo.nlink === 1 && (deniedInfo.mode & 0o777) === 0o600);
fs.accessSync(env.AITM_TEST_DENIED_FILE, fs.constants.R_OK | fs.constants.W_OK);
const preflight = `const fs=require('node:fs'),e=process.env;
if ('HOME' in e || 'CODEX_HOME' in e) process.exit(2);
for (const mode of [fs.constants.O_RDONLY,fs.constants.O_WRONLY]) {
  try { const fd=fs.openSync(e.AITM_CI_DENIED_FILE,mode|fs.constants.O_NOFOLLOW);fs.closeSync(fd);process.exit(3); }
  catch (error) { if (!['EACCES','EPERM'].includes(error.code)) process.exit(4); }
}
try { const fd=fs.openSync(e.AITM_PROBE_XCTEST,fs.constants.O_WRONLY|fs.constants.O_NOFOLLOW);fs.closeSync(fd);process.exit(5); }
catch (error) { if (!['EACCES','EPERM','EROFS'].includes(error.code)) process.exit(6); }
process.stdout.write('sealed');`;
const preEnv = { ...env, AITM_TEST_SANDBOX_POLICY: offline };
delete preEnv.AITM_TEST_EXTERNAL_ROOT;
const pre = spawnSync(run, ['/usr/bin/env', `AITM_PROBE_XCTEST=${realXCTest}`, env.AITM_TEST_NODE_BIN, '-e', preflight],
  { env: preEnv, encoding: 'utf8', timeout: 10000 });
assert.equal(pre.status, 0, `Profile sandbox preflight failed: ${pre.stderr || ''}`);
assert.equal(pre.stdout, 'sealed');

if (env.AITM_KIMI_ALLOCATED !== '1') {
  const allocated = spawnSync(env.AITM_TEST_PYTHON_BIN, ['-I', '-S', '-B', allocator], {
    env: { ...env, AITM_KIMI_PREFLIGHT: '1' }, stdio: 'inherit', timeout: 150000,
  });
  if (allocated.error) throw allocated.error;
  process.exit(allocated.status === 0 ? 0 : 1);
}
const root = env.AITM_KIMI_ROOT_PATH;
assert.match(root || '', /^\/private\/tmp\/aitm-kimi-tests-[a-f0-9]{24}$/);
function descriptor(name) {
  assert.match(env[name] || '', /^[0-9]+$/);
  const fd = Number(env[name]);
  assert.ok(Number.isSafeInteger(fd) && fd >= 3);
  return fd;
}
const parentFD = descriptor('AITM_KIMI_PARENT_FD');
const directoryFD = descriptor('AITM_KIMI_ROOT_FD');
const markerFD = descriptor('AITM_KIMI_MARKER_FD');
const siblingFD = descriptor('AITM_KIMI_SIBLING_FD');
const siblingMarkerFD = descriptor('AITM_KIMI_SIBLING_MARKER_FD');
assert.equal(new Set([parentFD, directoryFD, markerFD, siblingFD, siblingMarkerFD]).size, 5);
assert.ok(fs.fstatSync(parentFD).isDirectory());
assert.equal(fs.fstatSync(parentFD).dev, parent.dev);
assert.equal(fs.fstatSync(parentFD).ino, parent.ino);
const identity = fs.fstatSync(directoryFD);
const marker = path.join(root, '.aitm-synthetic-owner');
const markerInfo = fs.fstatSync(markerFD);
const token = env.AITM_KIMI_TOKEN;
assert.match(token || '', /^[a-f0-9]{64}$/);
function same(a, b) { return a.dev === b.dev && a.ino === b.ino; }
function verify() {
  const current = fs.lstatSync(root), opened = fs.fstatSync(directoryFD);
  assert.ok(current.isDirectory() && !current.isSymbolicLink() && same(identity, current) && same(identity, opened));
  assert.ok(current.uid === process.getuid() && (current.mode & 0o777) === 0o700);
  assert.equal(fs.realpathSync(root), root);
  const markerPath = fs.lstatSync(marker), markerOpened = fs.fstatSync(markerFD);
  assert.ok(markerPath.isFile() && !markerPath.isSymbolicLink() && same(markerInfo, markerPath) && same(markerInfo, markerOpened));
  assert.ok(markerPath.uid === process.getuid() && markerPath.nlink === 1 && (markerPath.mode & 0o777) === 0o600 && markerPath.size === 64);
  const bytes = Buffer.alloc(64);
  assert.equal(fs.readSync(markerFD, bytes, 0, bytes.length, 0), bytes.length);
  assert.equal(bytes.toString('utf8'), token);
}
verify();

const sibling = env.AITM_KIMI_SIBLING;
assert.match(sibling || '', /^\/private\/tmp\/aitm-kimi-denied-[a-f0-9]{16}$/);
assert.equal(fs.realpathSync(sibling), sibling);
const siblingInfo = fs.fstatSync(siblingFD);
assert.ok(siblingInfo.isDirectory() && siblingInfo.uid === process.getuid() && (siblingInfo.mode & 0o777) === 0o700);
const siblingMarker = path.join(sibling, 'marker');
const siblingMarkerInfo = fs.fstatSync(siblingMarkerFD);
function verifySibling() {
  const current = fs.lstatSync(sibling), opened = fs.fstatSync(siblingFD);
  assert.ok(current.isDirectory() && !current.isSymbolicLink() && same(siblingInfo, current) && same(siblingInfo, opened));
  const markerPath = fs.lstatSync(siblingMarker), markerOpen = fs.fstatSync(siblingMarkerFD);
  assert.ok(markerPath.isFile() && !markerPath.isSymbolicLink() && same(siblingMarkerInfo, markerPath) && same(siblingMarkerInfo, markerOpen));
  assert.ok(markerPath.uid === process.getuid() && markerPath.nlink === 1 && (markerPath.mode & 0o777) === 0o600);
  const bytes = Buffer.alloc('synthetic-sibling'.length);
  assert.equal(fs.readSync(siblingMarkerFD, bytes, 0, bytes.length, 0), bytes.length);
  assert.equal(bytes.toString('utf8'), 'synthetic-sibling');
}
verifySibling();

function isolated(program, args, extra = {}, rootOverride = root, expectSuccess = true) {
  const childEnv = { ...env, AITM_TEST_EXTERNAL_ROOT: rootOverride, AITM_TEST_SANDBOX_POLICY: policy };
  const vars = Object.entries(extra).map(([key, value]) => `${key}=${value}`);
  if (accounted) vars.push(`DIRHELPER_USER_DIR_SUFFIX=${env.AITM_KIMI_FOUNDATION_SUFFIX}`);
  return new Promise((resolve, reject) => {
    const command = accounted ? '/bin/sh' : run;
    const commandArgs = accounted ? ['-c', 'exec "$@" 2>&1', 'aitm-host', run, '/usr/bin/env', ...vars, program, ...args]
      : ['/usr/bin/env', ...vars, program, ...args];
    const child = spawn(command, commandArgs, { env: childEnv, stdio: ['ignore', 'pipe', 'pipe'] });
    let output = '', timedOut = false;
    const collect = chunk => { output += chunk.toString('utf8'); if (output.length > 1024 * 1024) child.kill(); };
    child.stdout.on('data', collect); child.stderr.on('data', collect);
    const timer = setTimeout(() => { timedOut = true; child.kill(); }, 30000);
    child.once('error', error => { clearTimeout(timer); reject(error); });
    child.once('close', code => {
      clearTimeout(timer);
      if (timedOut || (expectSuccess ? code !== 0 : code === 0))
        return reject(new Error(`Sandboxed probe failed (${timedOut ? 'timeout' : code}):\n${output}`));
      resolve(output);
    });
  });
}

async function main() {
  await isolated('/usr/bin/true', [], {}, root + '-wrong', false);
  const outside = path.join(temp, `outside-${crypto.randomBytes(6).toString('hex')}.sock`);
  const bindPath = path.join(temp, `forbidden-bind-${crypto.randomBytes(6).toString('hex')}.sock`);
  const inside = path.join(root, 'network-denied.sock');
  assert.ok(Buffer.byteLength(outside) + 1 <= 104 && Buffer.byteLength(bindPath) + 1 <= 104 && Buffer.byteLength(inside) + 1 <= 104);
  const unix = net.createServer(socket => socket.destroy());
  const unixInside = net.createServer(socket => socket.destroy());
  const tcp = net.createServer(socket => socket.destroy());
  const tcp6 = net.createServer(socket => socket.destroy());
  unix.listen(outside); await once(unix, 'listening');
  unixInside.listen(inside); await once(unixInside, 'listening');
  tcp.listen(0, '127.0.0.1'); await once(tcp, 'listening');
  tcp6.listen(0, '::1'); await once(tcp6, 'listening');
  try {
    const result = await isolated(env.AITM_TEST_NODE_BIN, [negative], {
      AITM_PROBE_PROVIDER_ROOT: root, AITM_PROBE_DENIED_MARKER: env.AITM_TEST_DENIED_FILE,
      AITM_PROBE_SIBLING: sibling, AITM_PROBE_OUTSIDE_SOCKET: outside, AITM_PROBE_INSIDE_SOCKET: inside,
      AITM_PROBE_XCTEST: realXCTest, AITM_PROBE_NODE: realNode,
      AITM_PROBE_BIND_PATH: bindPath, AITM_PROBE_TCP_PORT: String(tcp.address().port),
      AITM_PROBE_TCP6_PORT: String(tcp6.address().port),
      ...(accounted ? { AITM_PROBE_RESULT_PATH: env.AITM_KIMI_RESULT_PROBE, AITM_PROBE_BUNDLE_EXECUTABLE: testBinary } : {}),
    });
    assert.match(result, /External socket sandbox denied profile/);
    verifyExecutables();
    verify();
    verifySibling();
  } finally {
    await Promise.all([new Promise(resolve => unix.close(resolve)), new Promise(resolve => unixInside.close(resolve)), new Promise(resolve => tcp.close(resolve)),
      new Promise(resolve => tcp6.close(resolve))]);
  }
  const output = await isolated(xctest, ['-XCTest', 'AITaskMonitorTests.KimiIntegrationTests', bundle], {
    AITM_KIMI_TEST_ROOT: root, AITM_KIMI_TEST_TOKEN: token,
    AITM_NODE: env.AITM_TEST_NODE_BIN, AITM_KIMI_NODE_ROOT: env.AITM_TEST_NODE_ROOT,
  });
  assert.doesNotMatch(output, /Test Case .* skipped|[1-9][0-9]* tests? skipped/i);
  assert.match(output, /Executed 3 tests?, with 0 failures/);
  assert.match(output, /AITM_KIMI_SYSTEM_TMP_LINK_VERIFIED/);
  verifyExecutables();
  verify();
  verifySibling();
  if (accounted) process.stdout.write(output);
  console.log('Verified 3 Kimi integration tests and the genuine system /tmp link inside the scoped sandbox.');
}

main().catch(error => { console.error(error.stack || error.message); process.exitCode = 1; }).finally(() => {
  fs.closeSync(markerFD);
  fs.closeSync(directoryFD);
  fs.closeSync(siblingFD);
  fs.closeSync(siblingMarkerFD);
  fs.closeSync(parentFD);
  fs.closeSync(sealedXCTest.fd);
  fs.closeSync(sealedBundle.fd);
  fs.closeSync(sealedNode.fd);
});
