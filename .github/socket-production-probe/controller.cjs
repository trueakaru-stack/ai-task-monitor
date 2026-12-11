'use strict';

// Host-side coordinator. The real tests and the negative checks execute only
// through the immutable sandbox wrapper on disposable GitHub-hosted macOS.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const net = require('node:net');
const path = require('node:path');
const { spawn, spawnSync } = require('node:child_process');
const { once } = require('node:events');

const env = process.env;
for (const name of ['AITM_TEST_TASK_ROOT', 'AITM_TEST_CONTROL_ROOT', 'AITM_TEST_DENIED_FILE',
  'AITM_TEST_NODE_BIN', 'AITM_TEST_PYTHON_BIN', 'AITM_TEST_BIN', 'DEVELOPER_DIR']) assert.ok(env[name], `Missing ${name}`);
assert.equal(env.GITHUB_ACTIONS, 'true');
assert.equal(env.RUNNER_ENVIRONMENT, 'github-hosted');
assert.equal(env.RUNNER_OS, 'macOS');
assert.equal(process.platform, 'darwin');
let hostResults = null, recorder = null;
assert.match(env.AITM_TEST_TASK_ROOT, /^\/Users\/runner\/work\/_temp\/aitm-card-tests\.[A-Za-z0-9]{8}$/);
assert.equal(fs.realpathSync(env.AITM_TEST_TASK_ROOT), env.AITM_TEST_TASK_ROOT);
const temp = path.join(env.AITM_TEST_TASK_ROOT, 'temp');
assert.equal(fs.realpathSync(temp), temp);
const parent = fs.lstatSync('/private/tmp');
assert.ok(parent.isDirectory() && !parent.isSymbolicLink() && parent.uid === 0 && (parent.mode & 0o1000));
assert.equal(fs.realpathSync('/private/tmp'), '/private/tmp');
for (const flag of ['O_DIRECTORY', 'O_NOFOLLOW', 'O_EXCL']) assert.ok(fs.constants[flag], `Missing ${flag}`);

const run = path.join(env.AITM_TEST_CONTROL_ROOT, 'run-isolated');
const accounted = Boolean(env.AITM_V2_RESULT_DIR);
const policy = path.join(env.AITM_TEST_CONTROL_ROOT, accounted ? 'profile-provider-socket.sb' : 'profile-external-socket.sb');
const offline = path.join(env.AITM_TEST_CONTROL_ROOT, 'profile-offline.sb');
const source = path.join(env.AITM_TEST_TASK_ROOT, 'source');
const negative = accounted ? path.join(env.AITM_TEST_CONTROL_ROOT, 'v2-negative.cjs')
  : path.join(source, '.github/socket-production-probe/negative.cjs');
const hostModule = path.join(env.AITM_TEST_CONTROL_ROOT, 'host-results.cjs');
const fixtures = path.join(env.AITM_TEST_TASK_ROOT, 'socket-js/synthetic');
const xctest = path.join(env.DEVELOPER_DIR, 'usr/bin/xctest');
const bundle = path.join(env.AITM_TEST_BIN, 'AITaskMonitorPackageTests.xctest');
assert.match(env.AITM_TEST_CONTROL_ROOT, /^\/Users\/runner\/work\/_temp\/aitm-card-control\.[A-Za-z0-9]{8}\/mount$/);
assert.equal(fs.realpathSync(env.AITM_TEST_CONTROL_ROOT), env.AITM_TEST_CONTROL_ROOT);
assert.match(env.AITM_TEST_DENIED_FILE, /^\/Users\/runner\/work\/_temp\/aitm-profile-deny\.[A-Za-z0-9]{8}$/);
assert.ok(path.isAbsolute(env.AITM_TEST_NODE_BIN) && path.isAbsolute(env.AITM_TEST_PYTHON_BIN));
for (const [label, file] of [['sandbox wrapper', run], ['sandbox policy', policy], ['offline policy', offline], ['negative probe', negative],
  ['XCTest bundle', bundle], ['OpenCode child', path.join(fixtures, 'mac-v2-sender-child.mjs')],
  ['DeepSeek child', path.join(fixtures, 'mac-v2-deepseek-child.mjs')]]) {
  const info = fs.lstatSync(file);
  assert.ok(!info.isSymbolicLink(), `Unexpected symlink in probe input: ${label}`);
}
// Xcode on hosted runners uses a fixed link to a runner-owned executable. Keep
// its identity and initial digest, and prove both sandboxes cannot write it.
const developer = fs.realpathSync(env.DEVELOPER_DIR);
const realXCTest = fs.realpathSync(xctest);
const expectedLink = '../../Platforms/MacOSX.platform/Developer/Library/Xcode/Agents/xctest';
const expectedTarget = path.join(developer, 'Platforms/MacOSX.platform/Developer/Library/Xcode/Agents/xctest');
const xctestLinkInfo = fs.lstatSync(xctest);
assert.ok(xctestLinkInfo.isSymbolicLink() && fs.readlinkSync(xctest) === expectedLink && realXCTest === expectedTarget,
  'Unexpected Xcode XCTest link');
const xctestFD = fs.openSync(realXCTest, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW);
const xctestInfo = fs.fstatSync(xctestFD), namedXCTest = fs.lstatSync(realXCTest);
assert.ok(xctestInfo.isFile() && !namedXCTest.isSymbolicLink() && sameIdentity(xctestInfo, namedXCTest) &&
  (xctestInfo.uid === 0 || xctestInfo.uid === process.getuid()) && (xctestInfo.mode & 0o022) === 0 &&
  (xctestInfo.mode & 0o111) !== 0 && xctestInfo.size > 0 && xctestInfo.size <= 256 * 1024 * 1024,
  'Unexpected Xcode XCTest executable');
function hashXCTest() {
  const hash = crypto.createHash('sha256'), buffer = Buffer.alloc(65536);
  let offset = 0;
  for (;;) {
    const count = fs.readSync(xctestFD, buffer, 0, buffer.length, offset);
    if (!count) break;
    hash.update(buffer.subarray(0, count));
    offset += count;
    assert.ok(offset <= xctestInfo.size, 'XCTest executable grew while hashing');
  }
  assert.equal(offset, xctestInfo.size, 'XCTest executable changed length');
  return hash.digest('hex');
}
const xctestDigest = hashXCTest();
console.log(`Initial hosted XCTest SHA-256: ${xctestDigest}; signing identity not verified.`);
function verifyXCTest() {
  const link = fs.lstatSync(xctest), named = fs.lstatSync(realXCTest), opened = fs.fstatSync(xctestFD);
  assert.ok(link.isSymbolicLink() && sameIdentity(xctestLinkInfo, link) && fs.readlinkSync(xctest) === expectedLink &&
    fs.realpathSync(xctest) === expectedTarget && named.isFile() && !named.isSymbolicLink() &&
    sameIdentity(xctestInfo, named) && sameIdentity(xctestInfo, opened) && named.uid === xctestInfo.uid &&
    named.gid === xctestInfo.gid && (named.mode & 0o777) === (xctestInfo.mode & 0o777) &&
    named.size === xctestInfo.size && hashXCTest() === xctestDigest,
    'XCTest executable changed during the probe');
}
for (const file of [run, policy, offline, ...(accounted ? [negative, hostModule, __filename] : [])]) {
  try { const fd = fs.openSync(file, fs.constants.O_WRONLY | fs.constants.O_NOFOLLOW); fs.closeSync(fd); assert.fail('Sandbox control is writable.'); }
  catch (error) { if (error.code !== 'EROFS') throw error; }
}
if (accounted) {
  assert.equal(fs.realpathSync(__filename), path.join(env.AITM_TEST_CONTROL_ROOT, 'v2-controller.cjs'));
  assert.match(env.AITM_V2_FOUNDATION_SUFFIX || '', /^aitm-ci-[A-Fa-f0-9-]{36}$/);
  hostResults = require(hostModule);
  recorder = hostResults.createHostRecorder(env.AITM_V2_RESULT_DIR, env.AITM_TEST_CONTROL_ROOT);
}
let bundleFD = null, bundleInfo = null, bundleDigest = null;
const bundleExecutable = path.join(bundle, 'Contents/MacOS/AITaskMonitorPackageTests');
function hashBundle() {
  const hash = crypto.createHash('sha256'), buffer = Buffer.alloc(65536);
  let offset = 0;
  for (;;) {
    const count = fs.readSync(bundleFD, buffer, 0, buffer.length, offset);
    if (!count) break;
    hash.update(buffer.subarray(0, count)); offset += count;
    assert.ok(offset <= bundleInfo.size, 'XCTest bundle executable grew while hashing');
  }
  assert.equal(offset, bundleInfo.size, 'XCTest bundle executable changed length');
  return hash.digest('hex');
}
function verifyBundle() {
  if (!accounted) return;
  const opened = fs.fstatSync(bundleFD), named = fs.lstatSync(bundleExecutable);
  assert.ok(opened.isFile() && named.isFile() && !named.isSymbolicLink() &&
    sameIdentity(bundleInfo, opened) && sameIdentity(bundleInfo, named) &&
    opened.size === bundleInfo.size && hashBundle() === bundleDigest,
  'XCTest bundle executable changed during the probe');
}
if (accounted) {
  assert.equal(env.AITM_TEST_BIN, path.join(env.AITM_TEST_TASK_ROOT, 'xctest-readonly'));
  bundleFD = fs.openSync(bundleExecutable, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW);
  bundleInfo = fs.fstatSync(bundleFD);
  assert.ok(bundleInfo.isFile() && bundleInfo.size > 0 && bundleInfo.size <= 256 * 1024 * 1024);
  bundleDigest = hashBundle();
  verifyBundle();
  try {
    const fd = fs.openSync(bundleExecutable, fs.constants.O_WRONLY | fs.constants.O_NOFOLLOW);
    fs.closeSync(fd); assert.fail('XCTest bundle executable is writable.');
  } catch (error) { if (error.code !== 'EROFS') throw error; }
  const symbols = spawnSync('/usr/bin/nm', ['-g', bundleExecutable], { encoding: 'utf8', timeout: 10000, maxBuffer: 32 * 1024 * 1024 });
  assert.equal(symbols.status, 0, 'Could not inspect the XCTest bundle symbol table');
  assert.match(symbols.stdout, /\s_aitm_xctest_preflight$/m);
}
const deniedInfo = fs.lstatSync(env.AITM_TEST_DENIED_FILE);
assert.ok(deniedInfo.isFile() && !deniedInfo.isSymbolicLink() && deniedInfo.uid === process.getuid() &&
  deniedInfo.nlink === 1 && (deniedInfo.mode & 0o777) === 0o600);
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
verifyXCTest();

const held = [];
function sameIdentity(a, b) { return a.dev === b.dev && a.ino === b.ino; }
function createMarkerAt(directoryFD, name, value) {
  assert.match(name, /^[a-z0-9.-]+$/);
  assert.ok(name !== '.' && name !== '..');
  assert.ok(Buffer.byteLength(value, 'ascii') > 0 && Buffer.byteLength(value, 'ascii') <= 128);
  // This is the verified hosted runner interpreter. The marker is created
  // relative to the held directory fd, so a renamed path cannot redirect it.
  const writer = [
    'import os,stat,sys',
    'p=os.fstat(3)',
    'assert stat.S_ISDIR(p.st_mode) and p.st_uid==os.getuid() and stat.S_IMODE(p.st_mode)==0o700',
    'fd=os.open(sys.argv[1],os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600,dir_fd=3)',
    's=os.fstat(fd)',
    'assert stat.S_ISREG(s.st_mode) and s.st_uid==os.getuid() and s.st_nlink==1 and stat.S_IMODE(s.st_mode)==0o600',
    'data=sys.argv[2].encode("ascii")',
    'assert 0<len(data)<=128 and os.write(fd,data)==len(data)',
    'os.close(fd)',
  ].join(';');
  const created = spawnSync(env.AITM_TEST_PYTHON_BIN, ['-I', '-S', '-B', '-c', writer, name, value],
    { env: {}, stdio: ['ignore', 'pipe', 'pipe', directoryFD], encoding: 'utf8', timeout: 10000 });
  assert.equal(created.status, 0, `Could not create the descriptor-relative marker: ${created.stderr || ''}`);
}

function createDirectory(prefix, withToken) {
  const directory = fs.mkdtempSync('/private/tmp/' + prefix);
  assert.equal(fs.realpathSync(directory), directory);
  const fd = fs.openSync(directory, fs.constants.O_RDONLY | fs.constants.O_DIRECTORY | fs.constants.O_NOFOLLOW);
  const byFD = fs.fstatSync(fd), byName = fs.lstatSync(directory);
  assert.ok(byFD.isDirectory() && byName.isDirectory() && !byName.isSymbolicLink());
  assert.ok(sameIdentity(byFD, byName) && byFD.uid === process.getuid() && (byFD.mode & 0o777) === 0o700);
  const item = { directory, fd, identity: byFD };
  if (withToken) {
    assert.match(directory, /^\/private\/tmp\/aitm-provider-[A-Za-z0-9]{6,32}$/);
    assert.ok(Buffer.byteLength(directory + '/events-v2.sock') + 1 <= 104);
    const marker = path.join(directory, '.aitm-synthetic-owner');
    const token = crypto.randomBytes(32).toString('hex');
    createMarkerAt(fd, '.aitm-synthetic-owner', token);
    const markerFD = fs.openSync(marker, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW);
    const markerInfo = fs.fstatSync(markerFD), namedMarker = fs.lstatSync(marker), checkedRoot = fs.lstatSync(directory);
    assert.ok(markerInfo.isFile() && !namedMarker.isSymbolicLink() && sameIdentity(markerInfo, namedMarker));
    assert.ok(markerInfo.uid === process.getuid() && markerInfo.nlink === 1 && (markerInfo.mode & 0o777) === 0o600);
    assert.ok(checkedRoot.isDirectory() && !checkedRoot.isSymbolicLink() && sameIdentity(byFD, checkedRoot));
    Object.assign(item, { marker, markerFD, markerInfo, token });
  }
  held.push(item);
  return item;
}

function verify(item) {
  const current = fs.lstatSync(item.directory), opened = fs.fstatSync(item.fd);
  assert.ok(current.isDirectory() && !current.isSymbolicLink() && sameIdentity(item.identity, current) && sameIdentity(item.identity, opened));
  assert.ok(current.uid === process.getuid() && (current.mode & 0o777) === 0o700);
  if (item.markerFD !== undefined) {
    const marker = fs.lstatSync(item.marker), openedMarker = fs.fstatSync(item.markerFD);
    assert.ok(marker.isFile() && !marker.isSymbolicLink() && sameIdentity(item.markerInfo, marker) && sameIdentity(item.markerInfo, openedMarker));
    const expectedSize = Buffer.byteLength(item.token, 'ascii');
    assert.ok(marker.uid === process.getuid() && marker.nlink === 1 && (marker.mode & 0o777) === 0o600 && marker.size === expectedSize);
    const bytes = Buffer.alloc(expectedSize);
    assert.equal(fs.readSync(item.markerFD, bytes, 0, bytes.length, 0), expectedSize);
    assert.equal(bytes.toString('utf8'), item.token);
  }
}

function isolated(item, program, args, extra = {}, selector = null) {
  const childEnv = { ...env, AITM_TEST_EXTERNAL_ROOT: item.directory,
    AITM_TEST_SANDBOX_POLICY: policy, AITM_TEST_SOCKET: '1' };
  const vars = [
    `AITM_TEST_PROVIDER_ROOT=${item.directory}`, `AITM_TEST_PROVIDER_TOKEN=${item.token}`,
    ...(recorder ? [`DIRHELPER_USER_DIR_SUFFIX=${env.AITM_V2_FOUNDATION_SUFFIX}`] : []),
    ...Object.entries(extra).map(([key, value]) => `${key}=${value}`),
  ];
  return new Promise((resolve, reject) => {
    // When recording, merge stderr before the sandboxed process starts so the
    // constructor marker and XCTest output share a single ordered pipe.
    const command = recorder ? '/bin/sh' : run;
    const commandArgs = recorder ? ['-c', 'exec "$@" 2>&1', 'aitm-host', run, '/usr/bin/env', ...vars, program, ...args]
      : ['/usr/bin/env', ...vars, program, ...args];
    const child = spawn(command, commandArgs, { env: childEnv, stdio: ['ignore', 'pipe', 'pipe'] });
    let output = '', timedOut = false, outputExceeded = false, settled = false;
    const collect = chunk => {
      if (outputExceeded) return;
      output += chunk.toString('utf8');
      if (Buffer.byteLength(output, 'utf8') > 1024 * 1024) { outputExceeded = true; child.kill(); }
    };
    child.stdout.on('data', collect); child.stderr.on('data', collect);
    const timer = setTimeout(() => { timedOut = true; child.kill(); }, 90000);
    function finish(code, signal, error) {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      try {
        if (selector && recorder) recorder.record(selector, output, hostResults.processExit(code, timedOut, outputExceeded, signal, error));
      } catch (recordError) { return reject(recordError); }
      if (error) return reject(error);
      if (timedOut || outputExceeded || code !== 0 || signal) {
        return reject(new Error(`Sandboxed probe failed (${timedOut ? 'timeout' : outputExceeded ? 'output limit' : signal || code}):\n${output}`));
      }
      resolve(output);
    }
    child.once('error', error => finish(null, null, error));
    child.once('close', (code, signal) => finish(code, signal, null));
  });
}

async function main() {
  const provider = createDirectory('aitm-provider-', true);
  const sibling = createDirectory('aitm-denied-sibling-', false);
  const siblingMarker = path.join(sibling.directory, 'marker');
  const siblingToken = 'synthetic-sibling';
  createMarkerAt(sibling.fd, 'marker', siblingToken);
  const siblingMarkerFD = fs.openSync(siblingMarker, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW);
  const siblingMarkerInfo = fs.fstatSync(siblingMarkerFD), siblingNamed = fs.lstatSync(siblingMarker);
  assert.ok(siblingMarkerInfo.isFile() && !siblingNamed.isSymbolicLink() && sameIdentity(siblingMarkerInfo, siblingNamed));
  Object.assign(sibling, { marker: siblingMarker, markerFD: siblingMarkerFD, markerInfo: siblingMarkerInfo, token: siblingToken });
  verify(sibling);
  assert.ok(!fs.existsSync(provider.directory + '-moved'));
  const outside = path.join(temp, `outside-${crypto.randomBytes(6).toString('hex')}.sock`);
  const bindPath = path.join(temp, `forbidden-bind-${crypto.randomBytes(6).toString('hex')}.sock`);
  assert.ok(Buffer.byteLength(outside) + 1 <= 104 && Buffer.byteLength(bindPath) + 1 <= 104);
  const unix = net.createServer(socket => socket.destroy());
  const tcp = net.createServer(socket => socket.destroy());
  const tcp6 = net.createServer(socket => socket.destroy());
  unix.listen(outside); await once(unix, 'listening');
  tcp.listen(0, '127.0.0.1'); await once(tcp, 'listening');
  tcp6.listen(0, '::1'); await once(tcp6, 'listening');
  try {
    const negativeArgs = recorder ? ['-e', fs.readFileSync(negative, 'utf8')] : [negative];
    const proof = await isolated(provider, env.AITM_TEST_NODE_BIN, negativeArgs, {
      AITM_PROBE_PROVIDER_ROOT: provider.directory, AITM_PROBE_DENIED_MARKER: env.AITM_TEST_DENIED_FILE,
      AITM_PROBE_SIBLING: sibling.directory, AITM_PROBE_OUTSIDE_SOCKET: outside,
      AITM_PROBE_BIND_PATH: bindPath, AITM_PROBE_TCP_PORT: String(tcp.address().port),
      AITM_PROBE_TCP6_PORT: String(tcp6.address().port), AITM_PROBE_XCTEST: realXCTest,
      ...(recorder ? { AITM_PROBE_RESULT_PATH: recorder.probePath } : {}),
      ...(recorder ? { AITM_PROBE_BUNDLE_EXECUTABLE: bundleExecutable } : {}),
    });
    assert.match(proof, /External socket sandbox denied profile/);
    verify(provider); verify(sibling); verifyXCTest(); verifyBundle();
    verify(sibling);
    console.log('External-root negative checks passed.');
  } finally {
    await Promise.all([new Promise(resolve => unix.close(resolve)), new Promise(resolve => tcp.close(resolve)),
      new Promise(resolve => tcp6.close(resolve))]);
  }

  const selectors = [
    'HostedProductionSocketFixtureTests/testChangedMarkerAndSymlinkRootAreRejected',
    'ExternalProviderV2ChannelTests/testJavaScriptSenderUsesRealSocketWithoutProfileOrNetwork',
    'ExternalProviderV2SyntheticIPCTests/testTwoSyntheticProfilesUseRealLocalChannel',
    'ClaudeProviderCombinedIsolationTests/testClaudeLossAndProviderReconnectRemainIsolatedWithV2Enabled',
  ];
  for (const selector of selectors) {
    const item = createDirectory('aitm-provider-', true);
    let alias = '';
    let aliasIdentity;
    if (selector.startsWith('HostedProductionSocketFixtureTests/')) {
      alias = '/private/tmp/aitm-provider-' + crypto.randomBytes(8).toString('hex');
      fs.symlinkSync(item.directory, alias);
      aliasIdentity = fs.lstatSync(alias);
      assert.ok(aliasIdentity.isSymbolicLink());
    }
    try {
      const output = await isolated(item, xctest, ['-XCTest', `AITaskMonitorTests.${selector}`, bundle], {
        AITM_TEST_NODE: env.AITM_TEST_NODE_BIN,
        AITM_V2_SENDER_FIXTURE: path.join(fixtures, 'mac-v2-sender-child.mjs'),
        AITM_V2_DEEPSEEK_FIXTURE: path.join(fixtures, 'mac-v2-deepseek-child.mjs'),
        ...(alias ? { AITM_TEST_PROVIDER_ALIAS: alias } : {}),
      }, selector);
      assert.doesNotMatch(output, /Test Case .* skipped|[1-9][0-9]* tests? skipped/i);
      assert.match(output, /Executed 1 tests?, with 0 failures/);
      verify(item); verifyXCTest(); verifyBundle();
      console.log(`Verified ${selector}`);
    } finally {
      verify(item); verifyXCTest(); verifyBundle();
      if (alias) {
        const current = fs.lstatSync(alias);
        assert.ok(current.isSymbolicLink() && sameIdentity(aliasIdentity, current));
        assert.equal(fs.readlinkSync(alias), item.directory);
      }
    }
  }
  verifyXCTest(); verifyBundle();
  console.log(`Final hosted XCTest SHA-256 matches: ${xctestDigest}.`);
  console.log('Verified the marker/symlink guard and three real sender socket fixtures.');
}

main().catch(error => { console.error(error.stack || error.message); process.exitCode = 1; }).finally(() => {
  for (const item of held) {
    if (item.markerFD !== undefined) fs.closeSync(item.markerFD);
    fs.closeSync(item.fd);
  }
  fs.closeSync(xctestFD);
  if (bundleFD !== null) fs.closeSync(bundleFD);
  if (recorder) recorder.close();
});
