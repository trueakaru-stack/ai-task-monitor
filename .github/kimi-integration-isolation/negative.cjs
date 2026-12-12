'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const net = require('node:net');
const path = require('node:path');

const root = process.env.AITM_PROBE_PROVIDER_ROOT;
const marker = process.env.AITM_PROBE_DENIED_MARKER;
const sibling = process.env.AITM_PROBE_SIBLING;
const outsideSocket = process.env.AITM_PROBE_OUTSIDE_SOCKET;
const insideSocket = process.env.AITM_PROBE_INSIDE_SOCKET;
const xctest = process.env.AITM_PROBE_XCTEST;
const node = process.env.AITM_PROBE_NODE;
const resultProbe = process.env.AITM_PROBE_RESULT_PATH;
const bundleExecutable = process.env.AITM_PROBE_BUNDLE_EXECUTABLE;
const tcpPort = Number(process.env.AITM_PROBE_TCP_PORT);
const tcp6Port = Number(process.env.AITM_PROBE_TCP6_PORT);
const bindPath = process.env.AITM_PROBE_BIND_PATH;

assert.equal(process.env.GITHUB_ACTIONS, 'true');
assert.equal(process.env.RUNNER_ENVIRONMENT, 'github-hosted');
assert.equal(process.env.RUNNER_OS, 'macOS');
assert.equal(process.env.AITM_MACOS_TEST_SANDBOX, '1');
assert.ok(!('HOME' in process.env) && !('CODEX_HOME' in process.env));
assert.match(root, /^\/private\/tmp\/aitm-kimi-tests-[a-f0-9]{24}$/);
assert.ok(path.isAbsolute(marker) && path.isAbsolute(sibling) && path.isAbsolute(outsideSocket));
assert.equal(insideSocket, path.join(root, 'network-denied.sock'));
assert.ok(path.isAbsolute(xctest) && path.isAbsolute(node));
assert.ok(Number.isInteger(tcpPort) && tcpPort > 0 && tcpPort < 65536);
assert.ok(Number.isInteger(tcp6Port) && tcp6Port > 0 && tcp6Port < 65536);

function denied(operation, label) {
  try { operation(); } catch (error) {
    if (error && (error.code === 'EACCES' || error.code === 'EPERM')) return;
    throw new Error(`${label}: unexpected error ${error && error.code}`);
  }
  throw new Error(`${label}: sandbox unexpectedly permitted the operation`);
}

fs.writeFileSync(path.join(root, 'inside-positive'), 'synthetic', { flag: 'wx', mode: 0o600 });
denied(() => fs.readFileSync(marker), 'profile read');
denied(() => fs.writeFileSync(marker, 'changed'), 'profile write');
denied(() => { const fd = fs.openSync(xctest, fs.constants.O_WRONLY | fs.constants.O_NOFOLLOW); fs.closeSync(fd); }, 'XCTest write');
if (resultProbe) {
  assert.match(resultProbe, /^\/Users\/runner\/work\/_temp\/aitm-card-control\.[A-Za-z0-9]{8}\/swift-test-isolation-write-probe$/);
  denied(() => fs.readFileSync(resultProbe), 'host result read');
  denied(() => { const fd = fs.openSync(resultProbe, fs.constants.O_WRONLY | fs.constants.O_NOFOLLOW); fs.closeSync(fd); }, 'host result write');
}
if (bundleExecutable) {
  assert.match(bundleExecutable, /^\/Users\/runner\/work\/_temp\/aitm-card-tests\.[A-Za-z0-9]{8}\/xctest-readonly\/AITaskMonitorPackageTests\.xctest\/Contents\/MacOS\/AITaskMonitorPackageTests$/);
  try {
    const fd = fs.openSync(bundleExecutable, fs.constants.O_WRONLY | fs.constants.O_NOFOLLOW);
    fs.closeSync(fd);
    throw new Error('Guarded XCTest bundle executable was writable');
  } catch (error) {
    if (!['EACCES', 'EPERM', 'EROFS'].includes(error.code)) throw error;
  }
}
const xctestLink = path.join(root, 'xctest-symlink');
fs.symlinkSync(xctest, xctestLink);
denied(() => { const fd = fs.openSync(xctestLink, fs.constants.O_WRONLY); fs.closeSync(fd); }, 'XCTest symlink write');
denied(() => fs.linkSync(xctest, path.join(root, 'xctest-hardlink')), 'XCTest hardlink');
denied(() => { const fd = fs.openSync(node, fs.constants.O_WRONLY | fs.constants.O_NOFOLLOW); fs.closeSync(fd); }, 'Node write');
const profileLink = path.join(root, 'profile-symlink');
fs.symlinkSync(marker, profileLink);
denied(() => fs.readFileSync(profileLink), 'profile symlink read');
denied(() => fs.writeFileSync(profileLink, 'changed'), 'profile symlink write');
denied(() => fs.linkSync(marker, path.join(root, 'profile-hardlink')), 'profile hardlink');
denied(() => fs.writeFileSync(path.join(sibling, 'marker'), 'changed'), 'sibling write');
denied(() => fs.writeFileSync(path.join(sibling, 'new'), 'changed', { flag: 'wx' }), 'sibling create');
const siblingLink = path.join(root, 'sibling-symlink');
fs.symlinkSync(path.join(sibling, 'marker'), siblingLink);
denied(() => fs.writeFileSync(siblingLink, 'changed'), 'sibling symlink write');
denied(() => fs.renameSync(root, root + '-moved'), 'provider root rename');

function deniedConnection(options, label) {
  return new Promise((resolve, reject) => {
    const connection = net.createConnection(options);
    const timer = setTimeout(() => { connection.destroy(); reject(new Error(`${label}: timed out`)); }, 5000);
    connection.once('connect', () => { clearTimeout(timer); connection.destroy(); reject(new Error(`${label}: connected`)); });
    connection.once('error', error => {
      clearTimeout(timer);
      if (error.code === 'EACCES' || error.code === 'EPERM') resolve();
      else reject(new Error(`${label}: unexpected ${error.code}`));
    });
  });
}

function deniedBind() {
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    const timer = setTimeout(() => { server.close(); reject(new Error('outside socket bind timed out')); }, 5000);
    server.once('error', error => {
      clearTimeout(timer);
      if (error.code === 'EACCES' || error.code === 'EPERM') resolve();
      else reject(new Error(`outside socket bind: unexpected ${error.code}`));
    });
    server.listen(bindPath, () => { clearTimeout(timer); server.close(); reject(new Error('outside socket bind succeeded')); });
  });
}

function deniedTCPBind(host) {
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    const timer = setTimeout(() => { server.close(); reject(new Error(`${host} TCP bind timed out`)); }, 5000);
    server.once('error', error => {
      clearTimeout(timer);
      if (error.code === 'EACCES' || error.code === 'EPERM') resolve();
      else reject(new Error(`${host} TCP bind: unexpected ${error.code}`));
    });
    server.listen(0, host, () => { clearTimeout(timer); server.close(); reject(new Error(`${host} TCP bind succeeded`)); });
  });
}

(async () => {
  await deniedBind();
  await deniedConnection({ path: insideSocket }, 'inside socket connect');
  await deniedConnection({ path: outsideSocket }, 'outside socket connect');
  await deniedTCPBind('127.0.0.1');
  await deniedTCPBind('::1');
  await deniedConnection({ host: '127.0.0.1', port: tcpPort }, 'TCP connect');
  await deniedConnection({ host: '::1', port: tcp6Port }, 'IPv6 TCP connect');
  console.log('External socket sandbox denied profile, links, sibling writes, outside UNIX and TCP.');
})().catch(error => { console.error(error.message); process.exitCode = 1; });
