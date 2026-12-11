'use strict';

const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const fs = require('node:fs');
const net = require('node:net');
const path = require('node:path');

assert.equal(process.env.GITHUB_ACTIONS, 'true');
assert.equal(process.env.RUNNER_ENVIRONMENT, 'github-hosted');
assert.equal(process.env.RUNNER_OS, 'macOS');
const taskRoot = process.env.AITM_TEST_TASK_ROOT;
const controlRoot = process.env.AITM_TEST_CONTROL_ROOT;
const node = process.env.AITM_TEST_NODE_BIN;
assert.match(taskRoot, /^\/Users\/runner\/work\/_temp\/aitm-card-tests\.[A-Za-z0-9]{8}$/);
assert.match(controlRoot, /^\/Users\/runner\/work\/_temp\/aitm-card-control\.[A-Za-z0-9]{8}\/mount$/);
assert.ok(path.isAbsolute(node));
const temp = path.join(taskRoot, 'temp');
assert.equal(fs.realpathSync(temp), temp);
const tempBefore = fs.lstatSync(temp);
assert.ok(tempBefore.isDirectory() && !tempBefore.isSymbolicLink());
assert.equal(tempBefore.uid, process.getuid());
const socket = path.join(temp, 'aitm-deepseek-host.sock');
assert.equal(fs.existsSync(socket), false);
const servers = [];

function listen(options) {
  return new Promise((resolve, reject) => {
    const server = net.createServer(connection => connection.end());
    servers.push(server);
    server.once('error', reject);
    server.listen(options, () => resolve(server));
  });
}

function confirmConnection(options) {
  return new Promise((resolve, reject) => {
    const connection = net.createConnection(options);
    const timer = setTimeout(() => { connection.destroy(); reject(new Error('Host listener timed out')); }, 5000);
    connection.once('connect', () => { clearTimeout(timer); connection.destroy(); resolve(); });
    connection.once('error', error => { clearTimeout(timer); reject(error); });
  });
}

(async () => {
  const ipv4 = await listen({ port: 0, host: '127.0.0.1' });
  const ipv6 = await listen({ port: 0, host: '::1', ipv6Only: true });
  await listen({ path: socket });
  const socketBefore = fs.lstatSync(socket);
  assert.ok(socketBefore.isSocket() && !socketBefore.isSymbolicLink());
  assert.equal(socketBefore.uid, process.getuid());
  const port = ipv4.address().port, port6 = ipv6.address().port;
  await confirmConnection({ port, host: '127.0.0.1' });
  await confirmConnection({ port: port6, host: '::1' });
  await confirmConnection({ path: socket });
  const wrapper = path.join(controlRoot, 'run-isolated');
  const fixture = path.join(taskRoot, 'source/.github/deepseek-fullsuite/offline-negative.cjs');
  const args = ['/usr/bin/env', 'AITM_PROBE_TCP_PORT=' + port, 'AITM_PROBE_TCP6_PORT=' + port6,
    'AITM_PROBE_HOST_SOCKET=' + socket, node, fixture];
  const status = await new Promise((resolve, reject) => {
    const child = spawn(wrapper, args, {
      env: { ...process.env, AITM_TEST_SANDBOX_POLICY: path.join(controlRoot, 'profile-offline.sb') },
      stdio: 'inherit'
    });
    const timer = setTimeout(() => child.kill(), 30000);
    child.once('error', error => { clearTimeout(timer); reject(error); });
    child.once('exit', (code, signal) => { clearTimeout(timer); resolve({ code, signal }); });
  });
  assert.equal(status.signal, null);
  assert.equal(status.code, 0);
  const tempAfter = fs.lstatSync(temp);
  const socketAfter = fs.lstatSync(socket);
  assert.ok(tempAfter.isDirectory() && !tempAfter.isSymbolicLink());
  assert.ok(socketAfter.isSocket() && !socketAfter.isSymbolicLink());
  assert.equal(tempAfter.dev, tempBefore.dev);
  assert.equal(tempAfter.ino, tempBefore.ino);
  assert.equal(socketAfter.dev, socketBefore.dev);
  assert.equal(socketAfter.ino, socketBefore.ino);
  await confirmConnection({ port, host: '127.0.0.1' });
  await confirmConnection({ port: port6, host: '::1' });
  await confirmConnection({ path: socket });
  console.log('Host endpoints reachable; offline sandbox and child denied connections.');
})().catch(error => { console.error(error.message); process.exitCode = 1; })
  .finally(async () => {
    await Promise.all(servers.map(server => new Promise(resolve => {
      if (!server.listening) return resolve();
      server.close(resolve);
    })));
  });
