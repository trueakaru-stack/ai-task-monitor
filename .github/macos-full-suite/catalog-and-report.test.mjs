import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parseCatalog, partition, specialSelectors, summarize } from './catalog-and-report.mjs';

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
