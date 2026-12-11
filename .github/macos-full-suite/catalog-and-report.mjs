import { closeSync, constants, fstatSync, lstatSync, openSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

// These tests need a separately verified sandbox or fixture. Never silently
// leave them out when selecting the ordinary suite.
export const specialBatches = Object.freeze({
  sender1: 'AITaskMonitorTests.ClaudeProviderCombinedIsolationTests/testClaudeLossAndProviderReconnectRemainIsolatedWithV2Enabled',
  sender2: 'AITaskMonitorTests.ExternalProviderV2ChannelTests/testJavaScriptSenderUsesRealSocketWithoutProfileOrNetwork',
  sender3: 'AITaskMonitorTests.ExternalProviderV2SyntheticIPCTests/testTwoSyntheticProfilesUseRealLocalChannel',
  sender4: 'AITaskMonitorTests.HostedProductionSocketFixtureTests/testChangedMarkerAndSymlinkRootAreRejected',
  deepseek: 'AITaskMonitorTests.DeepSeekIntegrationTests/testIsolatedUpstreamConnectionBridge',
  kimi1: 'AITaskMonitorTests.KimiIntegrationTests/testHostedFixtureRejectsInvalidIdentityAndExistingDirectory',
  kimi2: 'AITaskMonitorTests.KimiIntegrationTests/testNvmDiscoveryWithoutCurrentSymlinkUsesOnlyUnambiguousInstallation',
  kimi3: 'AITaskMonitorTests.KimiIntegrationTests/testReadOnlyConnectionDetectionAndBoundedBridge',
});
export const specialSelectors = Object.values(specialBatches);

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

export function summarizeBatches(selectors, batches, controllerExit) {
  const names = ['common', ...Object.keys(specialBatches)];
  const expected = new Map(partition(selectors).ordinary.map((selector) => [selector, 'common']));
  for (const [name, selector] of Object.entries(specialBatches)) expected.set(selector, name);
  const missingBatches = [], failedBatches = [], misplaced = [], preflightFailures = [];
  const extraBatches = Object.keys(batches).filter((name) => !names.includes(name));
  const logs = [];
  for (const name of names) {
    const batch = batches[name];
    if (!batch || typeof batch.log !== 'string' || typeof batch.exit !== 'string') {
      missingBatches.push(name);
      if (batch && typeof batch.log === 'string') logs.push(batch.log);
      continue;
    }
    logs.push(batch.log);
    if (batch.exit.trim() !== '0') failedBatches.push(name);
    const markers = [...batch.log.matchAll(/^AITM_XCTEST_PREFLIGHT_OK\r?$/gm)];
    const firstTest = batch.log.search(/Test Case .* started\b/);
    if (markers.length !== 1 || firstTest < 0 || markers[0].index > firstTest) preflightFailures.push(name);
    for (const match of batch.log.matchAll(resultPattern)) {
      const selector = `${match[1]}/${match[2]}`;
      if (expected.has(selector) && expected.get(selector) !== name) {
        misplaced.push({ selector, expected: expected.get(selector), actual: name });
      }
    }
  }
  const result = summarize(selectors, logs);
  const controllerFailed = typeof controllerExit !== 'string' || controllerExit.trim() !== '0';
  return { ...result, missingBatches, failedBatches, misplaced, extraBatches, preflightFailures, controllerFailed,
    complete: result.complete && missingBatches.length === 0 && failedBatches.length === 0 &&
      misplaced.length === 0 && extraBatches.length === 0 && preflightFailures.length === 0 && !controllerFailed };
}

function readHostResult(path) {
  let named;
  try { named = lstatSync(path); }
  catch (error) { if (error.code === 'ENOENT') return null; throw error; }
  if (!named.isFile() || named.isSymbolicLink() || named.nlink !== 1 ||
      named.uid !== process.getuid() || (named.mode & 0o077) !== 0) {
    throw new Error('A result file is not a private host-owned regular file.');
  }
  const fd = openSync(path, constants.O_RDONLY | constants.O_NOFOLLOW);
  try {
    const opened = fstatSync(fd);
    if (opened.dev !== named.dev || opened.ino !== named.ino) throw new Error('A result file was replaced.');
    const content = readFileSync(fd, 'utf8');
    const after = fstatSync(fd), current = lstatSync(path);
    if (after.dev !== opened.dev || after.ino !== opened.ino || after.size !== opened.size ||
        after.mtimeMs !== opened.mtimeMs || current.dev !== opened.dev || current.ino !== opened.ino ||
        !current.isFile() || current.isSymbolicLink() || current.nlink !== 1) {
      throw new Error('A result file changed during reading.');
    }
    return content;
  } finally { closeSync(fd); }
}

function main(args) {
  const [mode, catalogPath, ...logPaths] = args;
  if (!catalogPath || !['ordinary', 'report'].includes(mode)) {
    throw new Error('Usage: node catalog-and-report.mjs ordinary CATALOG | report CATALOG RESULTS_DIR');
  }
  const catalog = parseCatalog(readFileSync(catalogPath, 'utf8'));
  if (mode === 'ordinary') {
    if (logPaths.length !== 0) throw new Error('Unexpected ordinary-selection arguments.');
    process.stdout.write(`${partition(catalog).ordinary.join(',')}\n`);
    return;
  }
  if (logPaths.length !== 1) throw new Error('Report requires the host-owned results directory.');
  const resultDir = logPaths[0];
  const batches = {};
  for (const name of ['common', ...Object.keys(specialBatches)]) {
    batches[name] = {
      log: readHostResult(join(resultDir, `swift-test-${name}.log`)),
      exit: readHostResult(join(resultDir, `swift-test-${name}.exit`)),
    };
  }
  const controllerExit = readHostResult(join(resultDir, 'swift-test-v2-controller.exit'));
  const result = summarizeBatches(catalog, batches, controllerExit);
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  if (!result.complete) process.exitCode = 1;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try { main(process.argv.slice(2)); }
  catch (error) { process.stderr.write(`${error.message}\n`); process.exitCode = 1; }
}
