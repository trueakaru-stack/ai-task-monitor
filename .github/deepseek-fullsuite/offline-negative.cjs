'use strict';

const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const net = require('node:net');
const path = require('node:path');

assert.equal(process.env.GITHUB_ACTIONS, 'true');
assert.equal(process.env.RUNNER_ENVIRONMENT, 'github-hosted');
assert.equal(process.env.RUNNER_OS, 'macOS');
assert.equal(process.env.AITM_MACOS_TEST_SANDBOX, '1');
assert.ok(!('HOME' in process.env) && !('CODEX_HOME' in process.env));
const root = process.env.AITM_MACOS_TEST_ROOT;
assert.match(root, /^\/Users\/runner\/work\/_temp\/aitm-card-tests\.[A-Za-z0-9]{8}\/temp$/);
const tcpPort = Number(process.env.AITM_PROBE_TCP_PORT);
const tcp6Port = Number(process.env.AITM_PROBE_TCP6_PORT);
const hostSocket = process.env.AITM_PROBE_HOST_SOCKET;
assert.ok(Number.isInteger(tcpPort) && tcpPort > 0 && tcpPort < 65536);
assert.ok(Number.isInteger(tcp6Port) && tcp6Port > 0 && tcp6Port < 65536);
assert.equal(hostSocket, path.join(root, 'aitm-deepseek-host.sock'));
assert.ok(fs.statSync(hostSocket).isSocket(), 'The host Unix socket must be visible inside the sandbox');

function deniedBind(options, label) {
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    const timer = setTimeout(() => { server.close(); reject(new Error(label + ' timed out')); }, 5000);
    server.once('error', error => {
      clearTimeout(timer);
      if (error.code === 'EACCES' || error.code === 'EPERM') resolve();
      else reject(new Error(label + ': unexpected ' + error.code));
    });
    server.listen(options, () => {
      clearTimeout(timer);
      server.close();
      reject(new Error(label + ' unexpectedly succeeded'));
    });
  });
}

function deniedConnect(options, label) {
  return new Promise((resolve, reject) => {
    const connection = net.createConnection(options);
    const timer = setTimeout(() => { connection.destroy(); reject(new Error(label + ' timed out')); }, 5000);
    connection.once('connect', () => {
      clearTimeout(timer);
      connection.destroy();
      reject(new Error(label + ' unexpectedly connected'));
    });
    connection.once('error', error => {
      clearTimeout(timer);
      if (error.code === 'EACCES' || error.code === 'EPERM') resolve();
      else reject(new Error(label + ': unexpected ' + error.code));
    });
  });
}

(async () => {
  if (process.argv[2] !== '--child') {
    const child = spawnSync(process.execPath, [__filename, '--child'], {
      env: process.env, encoding: 'utf8', timeout: 20000
    });
    assert.equal(child.status, 0, 'The child offline check failed: ' + child.stderr);
    assert.match(child.stdout, /Offline network binds and connections denied/);
  }
  const socket = path.join(root, 'aitm-deepseek-offline-' + process.pid + '.sock');
  assert.equal(fs.existsSync(socket), false);
  await deniedBind({ path: socket }, 'Unix socket bind');
  await deniedBind({ port: 0, host: '127.0.0.1' }, 'IPv4 bind');
  await deniedBind({ port: 0, host: '::1' }, 'IPv6 bind');
  await deniedConnect({ path: hostSocket }, 'Unix socket connect');
  await deniedConnect({ port: tcpPort, host: '127.0.0.1' }, 'IPv4 connect');
  await deniedConnect({ port: tcp6Port, host: '::1' }, 'IPv6 connect');
  assert.equal(fs.existsSync(socket), false);
  console.log('Offline network binds and connections denied');
})().catch(error => { console.error(error.message); process.exitCode = 1; });
