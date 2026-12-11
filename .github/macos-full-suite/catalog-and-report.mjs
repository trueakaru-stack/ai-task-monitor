import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

// These tests need a separately verified sandbox or fixture. Never silently
// leave them out when selecting the ordinary suite.
export const specialSelectors = [
  'AITaskMonitorTests.ClaudeProviderCombinedIsolationTests/testClaudeLossAndProviderReconnectRemainIsolatedWithV2Enabled',
  'AITaskMonitorTests.DeepSeekIntegrationTests/testIsolatedUpstreamConnectionBridge',
  'AITaskMonitorTests.ExternalProviderV2ChannelTests/testJavaScriptSenderUsesRealSocketWithoutProfileOrNetwork',
  'AITaskMonitorTests.ExternalProviderV2SyntheticIPCTests/testTwoSyntheticProfilesUseRealLocalChannel',
];

const selectorPattern = /^AITaskMonitorTests\.[A-Za-z_][A-Za-z0-9_]*\/test[A-Za-z0-9_]+$/;
const resultPattern = /Test Case '-\[(AITaskMonitorTests\.[A-Za-z_][A-Za-z0-9_]*) (test[A-Za-z0-9_]+)\]' (passed|failed|skipped)\b/g;

export function parseCatalog(text) {
  const selectors = [];
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line.startsWith('AITaskMonitorTests.')) {
      if (/\/test[A-Za-z0-9_]+/.test(line)) throw new Error(`Unrecognized test module: ${line}`);
      continue;
    }
    if (!selectorPattern.test(line)) throw new Error(`Unrecognized test selector: ${line}`);
    selectors.push(line);
  }
  if (selectors.length === 0 || new Set(selectors).size !== selectors.length) {
    throw new Error('The discovered catalog is empty or contains duplicate selectors.');
  }
  const catalog = new Set(selectors);
  for (const selector of specialSelectors) {
    if (!catalog.has(selector)) throw new Error(`Required separate selector is absent: ${selector}`);
  }
  return selectors;
}

export function partition(selectors) {
  const separate = new Set(specialSelectors);
  const ordinary = selectors.filter((name) => !separate.has(name));
  if (ordinary.length === 0) throw new Error('The ordinary test selection is empty.');
  const argument = ordinary.join(',');
  if (Buffer.byteLength(argument, 'utf8') > 120_000) {
    throw new Error('The XCTest selector argument is too large; introduce verified sharding.');
  }
  return { ordinary, separate: [...specialSelectors] };
}

export function summarize(selectors, logs) {
  const expected = new Set(selectors);
  const observations = new Map();
  const unexpected = [];
  const duplicates = [];
  for (const content of logs) {
    for (const match of content.matchAll(resultPattern)) {
      const selector = `${match[1]}/${match[2]}`;
      if (!expected.has(selector)) {
        unexpected.push(selector);
      } else if (observations.has(selector)) {
        duplicates.push(selector);
      } else {
        observations.set(selector, match[3]);
      }
    }
  }
  const missing = selectors.filter((name) => !observations.has(name));
  const failed = selectors.filter((name) => observations.get(name) === 'failed');
  const skipped = selectors.filter((name) => observations.get(name) === 'skipped');
  return {
    discovered: selectors.length,
    passed: selectors.filter((name) => observations.get(name) === 'passed').length,
    failed, skipped, missing, unexpected, duplicates,
    complete: failed.length === 0 && skipped.length === 0 && missing.length === 0 &&
      unexpected.length === 0 && duplicates.length === 0,
  };
}

function main(args) {
  const [mode, catalogPath, ...logPaths] = args;
  if (!catalogPath || !['ordinary', 'report'].includes(mode)) {
    throw new Error('Usage: node catalog-and-report.mjs ordinary CATALOG | report CATALOG LOG...');
  }
  const catalog = parseCatalog(readFileSync(catalogPath, 'utf8'));
  if (mode === 'ordinary') {
    if (logPaths.length !== 0) throw new Error('Unexpected ordinary-selection arguments.');
    process.stdout.write(`${partition(catalog).ordinary.join(',')}\n`);
    return;
  }
  const result = summarize(catalog, logPaths.map((path) => readFileSync(path, 'utf8')));
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  if (!result.complete) process.exitCode = 1;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try { main(process.argv.slice(2)); }
  catch (error) { process.stderr.write(`${error.message}\n`); process.exitCode = 1; }
}
