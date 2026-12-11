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
for (const name of ['AITM_TEST_TASK_ROOT', 'AITM_TEST_CONTROL_ROOT', 'AITM_TEST_DENIED_FILE',
  'AITM_TEST_NODE_BIN', 'AITM_TEST_PYTHON_BIN', 'DEVELOPER_DIR']) assert.ok(env[name], `Missing ${name}`);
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
const negative = path.join(source, '.github/kimi-production-probe/negative.cjs');
const probe = path.join(source, '.github/kimi-production-probe/probe.mjs');
const allocator = path.join(source, '.github/kimi-production-probe/allocate.py');
const officialObserver = path.join(source, 'macos/integration-tests/Test-KimiObserver.mjs');
const observerGuard = path.join(source, 'macos/integration-tests/KimiObserverSandbox.mjs');
const hook = path.join(source, 'macos/integrations/kimi-plugin/kimi-hook.mjs');
assert.match(env.AITM_TEST_CONTROL_ROOT, /^\/Users\/runner\/work\/_temp\/aitm-card-control\.[A-Za-z0-9]{8}\/mount$/);
assert.equal(fs.realpathSync(env.AITM_TEST_CONTROL_ROOT), env.AITM_TEST_CONTROL_ROOT);
for (const file of [run, policy, offline, negative, probe, allocator, officialObserver, observerGuard, hook]) {
  const info = fs.lstatSync(file);
  assert.ok(info.isFile() && !info.isSymbolicLink(), `Unsafe probe input: ${file}`);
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
process.stdout.write('sealed');`;
const preEnv = { ...env, AITM_TEST_SANDBOX_POLICY: offline };
delete preEnv.AITM_TEST_EXTERNAL_ROOT;
const pre = spawnSync(run, [env.AITM_TEST_NODE_BIN, '-e', preflight], { env: preEnv, encoding: 'utf8', timeout: 10000 });
assert.equal(pre.status, 0, `Profile sandbox preflight failed: ${pre.stderr || ''}`);
assert.equal(pre.stdout, 'sealed');

const root = `/private/tmp/aitm-provider-${process.getuid()}`;
assert.ok(Buffer.byteLength(root + '/events.sock') + 1 <= 104);
if (env.AITM_KIMI_ALLOCATED !== '1') {
  const allocated = spawnSync(env.AITM_TEST_PYTHON_BIN, ['-I', '-S', '-B', allocator], {
    env: { ...env, AITM_KIMI_PREFLIGHT: '1' }, stdio: 'inherit', timeout: 150000,
  });
  if (allocated.error) throw allocated.error;
  process.exit(allocated.status === 0 ? 0 : 1);
}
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
  return new Promise((resolve, reject) => {
    const child = spawn(run, ['/usr/bin/env', ...vars, program, ...args], { env: childEnv, stdio: ['ignore', 'pipe', 'pipe'] });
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

function collisionFile(mode) {
  const code = `import json,os,stat,sys
directory=os.fstat(3)
root=os.lstat(sys.argv[1])
assert stat.S_ISDIR(directory.st_mode) and directory.st_uid==os.getuid()
assert (directory.st_dev,directory.st_ino)==(root.st_dev,root.st_ino)
name='events.sock'
flags=os.O_NOFOLLOW | (os.O_WRONLY|os.O_CREAT|os.O_EXCL if sys.argv[2]=='create' else os.O_RDONLY)
fd=os.open(name,flags,0o600,dir_fd=3)
if sys.argv[2]=='create': assert os.write(fd,b'synthetic-collision')==19
else: assert os.read(fd,19)==b'synthetic-collision'
actual=os.fstat(fd); named=os.stat(name,dir_fd=3,follow_symlinks=False)
assert stat.S_ISREG(actual.st_mode) and actual.st_uid==os.getuid() and actual.st_nlink==1
assert (actual.st_dev,actual.st_ino)==(named.st_dev,named.st_ino)
print(json.dumps([actual.st_dev,actual.st_ino,actual.st_size]))
os.close(fd)`;
  const result = spawnSync(env.AITM_TEST_PYTHON_BIN, ['-I', '-S', '-B', '-c', code, root, mode], {
    env, stdio: ['ignore', 'pipe', 'pipe', directoryFD], encoding: 'utf8', timeout: 10000,
  });
  if (result.error) throw result.error;
  assert.equal(result.status, 0, `Synthetic collision fixture failed: ${result.stderr || ''}`);
  return JSON.parse(result.stdout);
}

async function main() {
  await isolated('/usr/bin/true', [], {}, root + '-wrong', false);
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
    const result = await isolated(env.AITM_TEST_NODE_BIN, [negative], {
      AITM_PROBE_PROVIDER_ROOT: root, AITM_PROBE_DENIED_MARKER: env.AITM_TEST_DENIED_FILE,
      AITM_PROBE_SIBLING: sibling, AITM_PROBE_OUTSIDE_SOCKET: outside,
      AITM_PROBE_BIND_PATH: bindPath, AITM_PROBE_TCP_PORT: String(tcp.address().port),
      AITM_PROBE_TCP6_PORT: String(tcp6.address().port),
    });
    assert.match(result, /External socket sandbox denied profile/);
    verify();
    verifySibling();
  } finally {
    await Promise.all([new Promise(resolve => unix.close(resolve)), new Promise(resolve => tcp.close(resolve)),
      new Promise(resolve => tcp6.close(resolve))]);
  }
  const output = await isolated(env.AITM_TEST_NODE_BIN, [probe], {
    AITM_PROBE_PROVIDER_ROOT: root, AITM_PROBE_TOKEN: token,
    AITM_PROBE_DENIED_MARKER: env.AITM_TEST_DENIED_FILE, AITM_PROBE_SOURCE: source,
  });
  assert.match(output, /Kimi real production socket, event and acknowledgement verified/);
  verify();
  verifySibling();
  const missingToken = await isolated(env.AITM_TEST_NODE_BIN, [officialObserver], {
    AITM_KIMI_OBSERVER_ROOT: root,
  }, root, false);
  assert.match(missingToken, /Synthetic Kimi observer token is missing or invalid/);
  assert.doesNotMatch(missingToken, /isolated channel passed/);
  verify();
  const official = await isolated(env.AITM_TEST_NODE_BIN, [officialObserver], {
    AITM_KIMI_OBSERVER_ROOT: root, AITM_KIMI_OBSERVER_TOKEN: token,
  });
  assert.match(official, /Kimi observer: passive events, privacy, silent failure and isolated channel passed/);
  verify();
  const collisionBefore = collisionFile('create');
  const collision = await isolated(env.AITM_TEST_NODE_BIN, [officialObserver], {
    AITM_KIMI_OBSERVER_ROOT: root, AITM_KIMI_OBSERVER_TOKEN: token,
  }, root, false);
  assert.match(collision, /EEXIST: the synthetic socket path is already occupied/);
  assert.doesNotMatch(collision, /isolated channel passed/);
  verify();
  assert.deepEqual(collisionFile('verify'), collisionBefore);
  console.log('Verified the official Kimi observer test and fail-closed missing token and EEXIST cases.');
  console.log('Verified the fixed UID path, real Kimi hook, event framing and ACK inside the scoped sandbox.');
}

main().catch(error => { console.error(error.stack || error.message); process.exitCode = 1; }).finally(() => {
  fs.closeSync(markerFD);
  fs.closeSync(directoryFD);
  fs.closeSync(siblingFD);
  fs.closeSync(siblingMarkerFD);
  fs.closeSync(parentFD);
});
