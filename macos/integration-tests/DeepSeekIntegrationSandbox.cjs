// Test-only guard for the disposable DeepSeek integration fixture.
// The macOS sandbox, not this shim, denies access to the runner profile.
'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const childProcess = require('node:child_process');
const { syncBuiltinESMExports } = require('node:module');
const { promisify } = require('node:util');

const names = [
  'CI', 'GITHUB_ACTIONS', 'RUNNER_ENVIRONMENT', 'RUNNER_OS',
  'AITM_MACOS_TEST_SANDBOX', 'AITM_MACOS_TEST_ROOT', 'AITM_CI_DENIED_FILE',
];
let activeRoot = '';

function validateSandbox() {
  const env = process.env;
  const testRoot = env.AITM_MACOS_TEST_ROOT;
  const marker = env.AITM_CI_DENIED_FILE;
  if (process.platform !== 'darwin' || env.CI !== 'true' || env.GITHUB_ACTIONS !== 'true' ||
      env.RUNNER_ENVIRONMENT !== 'github-hosted' || env.RUNNER_OS !== 'macOS' ||
      env.AITM_MACOS_TEST_SANDBOX !== '1' || 'HOME' in env || 'CODEX_HOME' in env ||
      typeof testRoot !== 'string' || typeof marker !== 'string' ||
      !testRoot.startsWith('/Users/') || !marker.startsWith('/Users/')) {
    throw new Error('A disposable DeepSeek integration sandbox is required.');
  }
  const taskRoot = path.dirname(testRoot);
  if (path.normalize(testRoot) !== testRoot || path.basename(testRoot) !== 'temp' ||
      !/^aitm-macos-tests\.[A-Za-z0-9]{8}$/.test(path.basename(taskRoot)) ||
      !/^aitm-profile-deny\.[A-Za-z0-9]{8}$/.test(path.basename(marker)) ||
      path.dirname(marker) !== path.dirname(taskRoot) || fs.realpathSync(testRoot) !== testRoot) {
    throw new Error('Synthetic DeepSeek sandbox paths are invalid.');
  }
  let current = '/';
  for (const part of testRoot.split('/').filter(Boolean)) {
    current = path.join(current, part);
    const info = fs.lstatSync(current);
    if (!info.isDirectory() || info.isSymbolicLink()) throw new Error('Synthetic DeepSeek test root is redirected.');
  }
  const info = fs.lstatSync(marker);
  if (!info.isFile() || info.isSymbolicLink() || info.uid !== process.getuid() || (info.mode & 0o777) !== 0o600) {
    throw new Error('The profile sandbox marker is invalid.');
  }
  for (const access of [fs.constants.O_RDONLY, fs.constants.O_WRONLY]) {
    let descriptor;
    try {
      descriptor = fs.openSync(marker, access | fs.constants.O_NOFOLLOW);
    } catch (error) {
      if (error.code === 'EACCES' || error.code === 'EPERM') continue;
      throw new Error('The profile sandbox marker could not be verified.');
    }
    fs.closeSync(descriptor);
    throw new Error('The profile sandbox did not block the marker.');
  }
  return { testRoot, marker };
}

function activate(root) {
  const { testRoot, marker } = validateSandbox();
  if (typeof root !== 'string' || path.dirname(root) !== testRoot ||
      !/^aitm-dsh-controller-[A-Za-z0-9]{6}$/.test(path.basename(root)) ||
      fs.realpathSync(root) !== root || !fs.lstatSync(root).isDirectory()) {
    throw new Error('The DeepSeek integration fixture is outside the synthetic root.');
  }
  if (activeRoot && activeRoot !== root) throw new Error('The DeepSeek fixture root changed.');
  const options = '--require="' + __filename + '"';
  const inherited = Object.fromEntries(names.map(name => [name, process.env[name]]));
  const childContext = { ...inherited, AITM_FIXTURE_ROOT: root, AITM_DSH_GUARD_AUTO: '1', NODE_OPTIONS: options };
  if (activeRoot) return childContext;
  activeRoot = root;

  const trace = path.join(root, '.aitm-dsh-sandbox-trace');
  function record(event) {
    const flags = fs.constants.O_WRONLY | fs.constants.O_CREAT | fs.constants.O_APPEND | fs.constants.O_NOFOLLOW;
    const descriptor = fs.openSync(trace, flags, 0o600);
    try {
      if (!fs.fstatSync(descriptor).isFile()) throw new Error('Invalid DeepSeek sandbox trace.');
      fs.writeSync(descriptor, event + '\n');
    } finally {
      fs.closeSync(descriptor);
    }
  }
  function check(name, args) {
    const optionsArgument = name === 'exec' || name === 'execSync'
      ? args[1] : (Array.isArray(args[1]) ? args[2] : args[1]);
    const env = optionsArgument && typeof optionsArgument === 'object' && optionsArgument.env
      ? optionsArgument.env : process.env;
    if ('HOME' in env || 'CODEX_HOME' in env || env.NODE_OPTIONS !== options ||
        env.AITM_FIXTURE_ROOT !== root || env.AITM_MACOS_TEST_ROOT !== testRoot ||
        env.AITM_CI_DENIED_FILE !== marker || env.AITM_DSH_GUARD_AUTO !== '1' ||
        names.some(name => env[name] !== process.env[name])) {
      throw new Error('A DeepSeek fixture child lost its profile guard.');
    }
    record('launch');
  }

  os.homedir = () => root;
  for (const name of ['spawn', 'spawnSync', 'exec', 'execSync', 'execFile', 'execFileSync', 'fork']) {
    const original = childProcess[name];
    const guarded = function (...args) {
      check(name, args);
      return Reflect.apply(original, this, args);
    };
    const custom = original[promisify.custom];
    if (typeof custom === 'function') {
      guarded[promisify.custom] = function (...args) {
        check(name, args);
        return Reflect.apply(custom, this, args);
      };
    }
    childProcess[name] = guarded;
  }
  syncBuiltinESMExports();
  record('activate');
  return childContext;
}

module.exports = { validateSandbox, activate };
if (process.env.AITM_DSH_GUARD_AUTO === '1') activate(process.env.AITM_FIXTURE_ROOT);
