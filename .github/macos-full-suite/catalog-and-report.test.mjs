import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parseCatalog, partition, specialBatches, specialSelectors, summarize, summarizeBatches } from './catalog-and-report.mjs';
import hostResults from './host-results.cjs';

const ordinary = 'AITaskMonitorTests.SampleTests/testWorks';
const catalogText = ['Build complete!', ordinary, ...specialSelectors].join('\n');
const line = (selector, result = 'passed') => {
  const [type, method] = selector.split('/');
  return `Test Case '-[${type} ${method}]' ${result} (0.01 seconds).`;
};

test('requires a unique catalog with every separate selector', () => {
  const catalog = parseCatalog(catalogText);
  assert.deepEqual(partition(catalog), { ordinary: [ordinary], separate: specialSelectors });
  assert.throws(() => parseCatalog(catalogText + '\n' + ordinary), /duplicate/);
  assert.throws(() => parseCatalog([ordinary, ...specialSelectors.slice(1)].join('\n')), /absent/);
  assert.throws(() => parseCatalog(catalogText + '\nAITaskMonitorTests.invalid selector'), /Unrecognized/);
  assert.throws(() => parseCatalog(catalogText + '\nOtherModule.ExtraTests/testLost'), /Unrecognized test module/);
});

test('treats an empty log collection as every test unrun', () => {
  const catalog = parseCatalog(catalogText);
  const result = summarize(catalog, []);
  assert.equal(result.complete, false);
  assert.deepEqual(result.missing, catalog);
});

test('accepts a complete set of separate and ordinary results', () => {
  const catalog = parseCatalog(catalogText);
  const result = summarize(catalog, [line(ordinary), ...specialSelectors.map((name) => line(name))]);
  assert.equal(result.complete, true);
  assert.equal(result.passed, catalog.length);
});

test('reports missing, skipped, failed, unexpected and duplicate results', () => {
  const catalog = parseCatalog(catalogText);
  const log = [line(ordinary), line(ordinary), line(specialSelectors[0], 'skipped'),
    line(specialSelectors[1], 'failed'), line('AITaskMonitorTests.OtherTests/testUnlisted')].join('\n');
  const result = summarize(catalog, [log]);
  assert.equal(result.complete, false);
  assert.deepEqual(result.duplicates, [ordinary]);
  assert.deepEqual(result.skipped, [specialSelectors[0]]);
  assert.deepEqual(result.failed, [specialSelectors[1]]);
  assert.deepEqual(result.missing, specialSelectors.slice(2));
  assert.deepEqual(result.unexpected, ['AITaskMonitorTests.OtherTests/testUnlisted']);
});

function completeBatches() {
  const batchLog = (selector) => {
    const [type, method] = selector.split('/');
    return `AITM_XCTEST_PREFLIGHT_OK\nTest Case '-[${type} ${method}]' started.\n${line(selector)}`;
  };
  return Object.fromEntries([
    ['common', { log: batchLog(ordinary), exit: '0\n' }],
    ...Object.entries(specialBatches).map(([name, selector]) => [name, { log: batchLog(selector), exit: '0\n' }]),
  ]);
}

test('requires one successful host-owned result pair per isolated batch', () => {
  const catalog = parseCatalog(catalogText);
  assert.equal(summarizeBatches(catalog, completeBatches(), '0\n').complete, true);
  const batches = completeBatches();
  batches.sender1.exit = null;
  batches.sender2.exit = '1\n';
  delete batches.sender3;
  const result = summarizeBatches(catalog, batches, '0\n');
  assert.equal(result.complete, false);
  assert.deepEqual(result.missingBatches, ['sender1', 'sender3']);
  assert.deepEqual(result.failedBatches, ['sender2']);
  assert.deepEqual(result.missing, [specialBatches.sender3]);
});

test('rejects a selector reported by the wrong isolated process', () => {
  const catalog = parseCatalog(catalogText);
  const batches = completeBatches();
  batches.common.log += `\n${batches.sender4.log}`;
  batches.sender4.log = '';
  const result = summarizeBatches(catalog, batches, '0\n');
  assert.equal(result.complete, false);
  assert.deepEqual(result.misplaced, [{ selector: specialBatches.sender4, expected: 'sender4', actual: 'common' }]);
  assert.deepEqual(result.missing, []);
});

test('rejects duplicate, skipped and unrecognized batch results', () => {
  const catalog = parseCatalog(catalogText);
  const batches = completeBatches();
  batches.sender1.log += `\n${line(specialBatches.sender1)}`;
  batches.sender2.log = line(specialBatches.sender2, 'skipped');
  batches.surprise = { log: '', exit: '0\n' };
  const result = summarizeBatches(catalog, batches, '0\n');
  assert.equal(result.complete, false);
  assert.deepEqual(result.duplicates, [specialBatches.sender1]);
  assert.deepEqual(result.skipped, [specialBatches.sender2]);
  assert.deepEqual(result.extraBatches, ['surprise']);
});

test('rejects missing or failed socket controller status even if every test reports a pass', () => {
  const catalog = parseCatalog(catalogText);
  assert.equal(summarizeBatches(catalog, completeBatches(), null).controllerFailed, true);
  assert.equal(summarizeBatches(catalog, completeBatches(), '1\n').complete, false);
});

test('rejects missing, repeated or late preflight markers in a process log', () => {
  const catalog = parseCatalog(catalogText);
  const batches = completeBatches();
  batches.sender1.log = batches.sender1.log.replace('AITM_XCTEST_PREFLIGHT_OK\n', '');
  batches.sender2.log += '\nAITM_XCTEST_PREFLIGHT_OK';
  batches.sender3.log = batches.sender3.log.replace('AITM_XCTEST_PREFLIGHT_OK\n', '') + '\nAITM_XCTEST_PREFLIGHT_OK';
  const result = summarizeBatches(catalog, batches, '0\n');
  assert.equal(result.complete, false);
  assert.deepEqual(result.preflightFailures, ['sender1', 'sender2', 'sender3']);
});

test('maps the four socket selectors to their exact distinct result batches', () => {
  for (const [name, selector] of Object.entries(specialBatches)) {
    if (!name.startsWith('sender')) continue;
    assert.equal(hostResults.batchFor(selector.replace(/^AITaskMonitorTests\./, '')), name);
  }
  assert.throws(() => hostResults.batchFor('OtherTests/testUnexpected'), /Unknown/);
});

test('records a failure for timeout, output limit, signal or spawn error', () => {
  assert.equal(hostResults.processExit(0, false, false, null, null), '0\n');
  assert.equal(hostResults.processExit(1, false, false, null, null), '1\n');
  assert.equal(hostResults.processExit(0, true, false, null, null), '1\n');
  assert.equal(hostResults.processExit(0, false, true, null, null), '1\n');
  assert.equal(hostResults.processExit(null, false, false, 'SIGKILL', null), '1\n');
  assert.equal(hostResults.processExit(null, false, false, null, new Error('spawn')), '1\n');
});
