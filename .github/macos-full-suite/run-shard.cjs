'use strict';

// Host-side wrapper: the sandboxed child receives a pipe, never a host result
// file descriptor. A timed-out class stops the rest of the suite on this VM.
const { spawn } = require('node:child_process');

function runShard(command, args, timeout, options = {}) {
  const sink = options.sink || process.stdout;
  const maxBytes = options.maxBytes || 16 * 1024 * 1024;
  const posix = process.platform !== 'win32';
  const program = posix ? '/bin/sh' : command;
  const childArgs = posix ? ['-c', 'exec "$@" 2>&1', 'aitm-shard', command, ...args] : args;
  return new Promise((resolve) => {
    const child = spawn(program, childArgs, { detached: posix, stdio: ['ignore', 'pipe', 'pipe'], env: options.env || process.env });
    let done = false, leaderExited = false, bytes = 0;
    function finish(status) {
      if (done) return;
      done = true;
      clearTimeout(timer);
      sink.removeListener('error', onSinkError);
      resolve(status);
    }
    function abort(status, message, quiet = false) {
      if (done) return;
      if (!quiet) sink.write(`${message}\n`);
      // A live detached leader proves this process-group ID still belongs to
      // this invocation. Never signal an ID after the leader has exited.
      if (!leaderExited && child.pid) {
        try { if (posix) process.kill(-child.pid, 'SIGKILL'); else child.kill('SIGKILL'); }
        catch { try { child.kill('SIGKILL'); } catch {} }
      }
      child.stdout.destroy();
      child.stderr.destroy();
      child.unref();
      finish(status);
    }
    function onSinkError() { abort(125, 'AITM_SHARD_SINK_ERROR', true); }
    function forward(chunk, stream) {
      bytes += chunk.length;
      if (bytes > maxBytes) return abort(125, 'AITM_SHARD_OUTPUT_LIMIT');
      if (!sink.write(chunk)) {
        stream.pause();
        sink.once('drain', () => { if (!done) stream.resume(); });
      }
    }
    const timer = setTimeout(() => abort(124, 'AITM_SHARD_TIMEOUT'), timeout);
    sink.once('error', onSinkError);
    child.stdout.on('data', (chunk) => forward(chunk, child.stdout));
    child.stderr.on('data', (chunk) => forward(chunk, child.stderr));
    child.once('exit', () => { leaderExited = true; });
    child.once('error', () => abort(125, 'AITM_SHARD_SPAWN_ERROR'));
    child.once('close', (code, signal) => finish(signal || code === null ? 125 : code));
  });
}

module.exports = { runShard };

if (require.main === module) {
  const [timeoutText, command, ...args] = process.argv.slice(2);
  const timeout = Number(timeoutText);
  if (!/^\d+$/.test(timeoutText || '') || timeout < 1000 || timeout > 600000 || !command) {
    process.stderr.write('Invalid shard timeout or command.\n');
    process.exitCode = 125;
  } else {
    runShard(command, args, timeout).then((status) => { process.exitCode = status; }, (error) => {
      process.stderr.write(`Shard wrapper failed: ${error.message}\n`);
      process.exitCode = 125;
    });
  }
}
