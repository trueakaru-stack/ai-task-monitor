'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { Writable } = require('node:stream');
const { runShard } = require('./run-shard.cjs');

function capture() {
  let text = '';
  return { sink: new Writable({ write(chunk, encoding, callback) { text += chunk.toString(); callback(); } }), text: () => text };
}

test('preserves output and the exit status of an ordinary child', async () => {
  const out = capture();
  const result = await runShard(process.execPath, ['-e', "process.stdout.write('synthetic output'); process.exitCode=7"], 2000, { sink: out.sink });
  assert.equal(result, 7);
  assert.match(out.text(), /synthetic output/);
});

test('stops a stalled child and reports a timeout', async () => {
  const out = capture();
  const before = Date.now();
  const result = await runShard(process.execPath, ['-e', 'setInterval(() => {}, 1000)'], 150, { sink: out.sink });
  assert.equal(result, 124);
  assert.match(out.text(), /AITM_SHARD_TIMEOUT/);
  assert.ok(Date.now() - before < 5000);
});

test('stops excessive output and reports a failure', async () => {
  const out = capture();
  const result = await runShard(process.execPath, ['-e', "process.stdout.write('x'.repeat(8192))"], 2000, { sink: out.sink, maxBytes: 1024 });
  assert.equal(result, 125);
  assert.match(out.text(), /AITM_SHARD_OUTPUT_LIMIT/);
});
