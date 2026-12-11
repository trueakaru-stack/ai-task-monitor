import assert from 'node:assert/strict';
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { pathToFileURL } from 'node:url';

const env = process.env;
assert.equal(process.platform, 'darwin');
assert.equal(env.GITHUB_ACTIONS, 'true');
assert.equal(env.RUNNER_ENVIRONMENT, 'github-hosted');
assert.equal(env.RUNNER_OS, 'macOS');
assert.equal(env.AITM_MACOS_TEST_SANDBOX, '1');
assert.ok(!('HOME' in env) && !('CODEX_HOME' in env));
const root = `/private/tmp/aitm-provider-${process.getuid()}`;
assert.equal(env.AITM_PROBE_PROVIDER_ROOT, root);
assert.equal(env.AITM_PROBE_SOURCE, path.join(path.dirname(env.AITM_MACOS_TEST_ROOT), 'source'));
assert.equal(fs.realpathSync(env.AITM_PROBE_SOURCE), env.AITM_PROBE_SOURCE);
const marker = path.join(root, '.aitm-synthetic-owner');
const target = path.join(root, 'events.sock');
const directoryFD = fs.openSync(root, fs.constants.O_RDONLY | fs.constants.O_DIRECTORY | fs.constants.O_NOFOLLOW);
const markerFD = fs.openSync(marker, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW);
const identity = fs.fstatSync(directoryFD), markerIdentity = fs.fstatSync(markerFD);
const same = (a, b) => a.dev === b.dev && a.ino === b.ino;
function verifyIdentity() {
  const current = fs.lstatSync(root), opened = fs.fstatSync(directoryFD);
  assert.ok(current.isDirectory() && !current.isSymbolicLink() && same(identity, current) && same(identity, opened));
  assert.ok(current.uid === process.getuid() && (current.mode & 0o777) === 0o700);
  assert.equal(fs.realpathSync(root), root);
  const currentMarker = fs.lstatSync(marker), openedMarker = fs.fstatSync(markerFD);
  assert.ok(currentMarker.isFile() && !currentMarker.isSymbolicLink() && same(markerIdentity, currentMarker) && same(markerIdentity, openedMarker));
  assert.ok(currentMarker.uid === process.getuid() && currentMarker.nlink === 1 && (currentMarker.mode & 0o777) === 0o600 && currentMarker.size === 64);
  const content = Buffer.alloc(64);
  assert.equal(fs.readSync(markerFD, content, 0, content.length, 0), content.length);
  assert.equal(content.toString('utf8'), env.AITM_PROBE_TOKEN);
}
function denied(flag) {
  try { const fd = fs.openSync(env.AITM_PROBE_DENIED_MARKER, flag | fs.constants.O_NOFOLLOW); fs.closeSync(fd); }
  catch (error) { if (error.code === 'EACCES' || error.code === 'EPERM') return; throw error; }
  throw Error('Runner profile marker is accessible.');
}
verifyIdentity();
denied(fs.constants.O_RDONLY);
denied(fs.constants.O_WRONLY);
assert.throws(() => fs.lstatSync(target), { code: 'ENOENT' });

const assets = path.join(env.AITM_PROBE_SOURCE, 'macos/integrations/kimi-plugin');
assert.equal(fs.realpathSync(assets), assets);
const hook = path.join(assets, 'kimi-hook.mjs');
const { fromKimi } = await import(pathToFileURL(path.join(assets, 'kimi-observer.mjs')).href);
const { publish } = await import(pathToFileURL(path.join(assets, 'provider-transport.mjs')).href);
const fixture = fs.mkdtempSync(path.join(env.AITM_MACOS_TEST_ROOT, 'kimi-real-'));
assert.equal(fs.realpathSync(fixture), fixture);
const kimiHome = path.join(fixture, 'kimi-home');
fs.mkdirSync(kimiHome, { mode: 0o700 });
const input = { hook_event_name: 'TurnStarted', session_id: 'same:session/private', turn_id: 1,
  prompt: 'SECRET_PROMPT', tool_input: { command: 'SECRET_COMMAND' }, cwd: 'SECRET_PATH' };
const event = fromKimi(input, kimiHome);
assert.ok(event && event.kind === 'started');
assert.match(event.session, /^[a-f0-9]{32}_[a-f0-9]{64}$/);
assert.ok(!JSON.stringify(event).includes('SECRET') && !JSON.stringify(event).includes('same:session'));
assert.equal(await publish(event), false, 'Missing socket must fail closed.');

const childEnv = Object.fromEntries(['PATH', 'TMPDIR', 'CI', 'GITHUB_ACTIONS', 'RUNNER_ENVIRONMENT',
  'RUNNER_OS', 'AITM_MACOS_TEST_SANDBOX', 'AITM_PROBE_DENIED_MARKER']
  .filter(key => typeof env[key] === 'string').map(key => [key, env[key]]));
childEnv.USERPROFILE = fixture;
childEnv.KIMI_CODE_HOME = kimiHome;
function runChild(args, body = '') {
  return new Promise((resolve, reject) => {
    const child = spawn(process.execPath, args, { env: childEnv, stdio: ['pipe', 'pipe', 'pipe'] });
    const out = [], err = [];
    child.stdout.on('data', data => out.push(data));
    child.stderr.on('data', data => err.push(data));
    child.stdin.on('error', () => {});
    child.stdin.end(body);
    const timer = setTimeout(() => { child.kill(); reject(Error('Child timed out.')); }, 5000);
    child.once('error', error => { clearTimeout(timer); reject(error); });
    child.once('close', code => { clearTimeout(timer); resolve({ code, out: Buffer.concat(out), err: Buffer.concat(err) }); });
  });
}
const childCheck = `const fs=require('node:fs'),e=process.env;
if ('HOME' in e || 'CODEX_HOME' in e) process.exit(2);
for (const f of [fs.constants.O_RDONLY,fs.constants.O_WRONLY]) {
  try { const fd=fs.openSync(e.AITM_PROBE_DENIED_MARKER,f|fs.constants.O_NOFOLLOW);fs.closeSync(fd);process.exit(3); }
  catch (x) { if (!['EACCES','EPERM'].includes(x.code)) process.exit(4); }
}
process.stdout.write('child protected');`;
const childProof = await runChild(['-e', childCheck]);
assert.equal(childProof.code, 0);
assert.equal(childProof.out.toString(), 'child protected');
assert.equal(childProof.err.length, 0);

let pending = null, unexpected = null;
const server = net.createServer(socket => {
  if (!pending) { unexpected = Error('Unexpected socket connection.'); socket.destroy(); return; }
  const entry = pending;
  pending = null;
  const chunks = [];
  let size = 0;
  socket.on('data', chunk => {
    chunks.push(chunk); size += chunk.length;
    const frame = Buffer.concat(chunks, size);
    if (size < 4) return;
    const length = frame.readUInt32LE(0);
    if (length > 65536 || size > 4 + length) { entry.reject(Error('Invalid frame.')); socket.destroy(); return; }
    if (size !== 4 + length) return;
    try { entry.resolve(JSON.parse(frame.subarray(4).toString('utf8'))); }
    catch (error) { entry.reject(error); }
    socket.end(Buffer.from([entry.ack]));
  });
  socket.once('error', error => entry.reject(error));
});
server.listen(target);
await once(server, 'listening');
const targetInfo = fs.lstatSync(target);
assert.ok(targetInfo.isSocket() && !targetInfo.isSymbolicLink() && targetInfo.uid === process.getuid());
async function exchange(action, ack, expectedResult) {
  let timer;
  const received = new Promise((resolve, reject) => {
    pending = { resolve, reject, ack };
    timer = setTimeout(() => reject(Error('No event received on the production socket.')), 3000);
  });
  try {
    const [result, observed] = await Promise.all([action(), received]);
    assert.deepEqual(observed, event);
    if (expectedResult !== undefined) assert.equal(result, expectedResult);
    assert.equal(unexpected, null);
  } finally { clearTimeout(timer); pending = null; }
}
try {
  await exchange(async () => {
    const result = await runChild([hook], JSON.stringify(input));
    assert.equal(result.code, 0);
    assert.equal(result.out.length + result.err.length, 0);
  }, 0x06);
  await exchange(() => publish(event), 0x06, true);
  await exchange(() => publish(event), 0x15, false);
  try {
    fs.chmodSync(root, 0o701);
    assert.equal(await publish(event), false, 'A permissive directory must be rejected.');
  } finally { fs.chmodSync(root, 0o700); }
  const invalid = await runChild([hook], '{invalid');
  assert.equal(invalid.code, 0);
  assert.equal(invalid.out.length + invalid.err.length, 0);
  assert.equal(unexpected, null);
  verifyIdentity();
  console.log('Kimi real production socket, event and acknowledgement verified.');
} finally {
  await new Promise(resolve => server.close(resolve));
  fs.closeSync(markerFD);
  fs.closeSync(directoryFD);
}
