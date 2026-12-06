import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { releaseNames } from './release-names.mjs';

const repository = 'trueakaru-stack/ai-task-monitor';
const versionPattern = /^v(0|[1-9][0-9]{0,4})\.(0|[1-9][0-9]{0,4})\.(0|[1-9][0-9]{0,4})$/;
const digestPattern = /^[a-f0-9]{64}$/;

function version(tag) {
  if (typeof tag !== 'string') throw new Error('Invalid release tag');
  const match = versionPattern.exec(tag);
  if (!match) throw new Error('Invalid release tag');
  return match.slice(1).map(Number);
}

function compare(left, right) {
  const a = version(left), b = version(right);
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return a[i] < b[i] ? -1 : 1;
  return 0;
}

function expectedAsset(platform, tag) {
  return releaseNames(platform, tag).asset;
}

function releaseURL(tag, asset) {
  return `https://github.com/${repository}/releases/download/${tag}/${asset}`;
}

function checkedPointer(value, platform) {
  if (!value || typeof value !== 'object' || Array.isArray(value) || value.draft !== false ||
      value.prerelease !== false || !Array.isArray(value.assets) || value.assets.length !== 1) {
    throw new Error('Invalid current update pointer');
  }
  const tag = value.tag_name;
  const asset = value.assets[0];
  const currentName = expectedAsset(platform, tag);
  const legacyWindows = platform === 'windows' && compare(tag, 'v0.2.18') <= 0 &&
    asset && asset.name === 'AITaskMonitorSetup.exe';
  const expected = legacyWindows ? 'AITaskMonitorSetup.exe' : currentName;
  if (!asset || asset.name !== expected || asset.browser_download_url !== releaseURL(tag, expected) ||
      typeof asset.digest !== 'string' || !/^sha256:[a-f0-9]{64}$/.test(asset.digest)) {
    throw new Error('Invalid current update asset');
  }
  return value;
}

export function makePointer(config, published, expectedDigest, previous) {
  if (!config || typeof config !== 'object' || !published || typeof published !== 'object' ||
      !digestPattern.test(expectedDigest)) throw new Error('Invalid publication input');
  const platform = config.platform_branch, tag = config.tag;
  const name = expectedAsset(platform, tag);
  const url = releaseURL(tag, name);
  if (config.asset !== name || published.tag_name !== tag || published.draft !== false ||
      published.prerelease !== false || !Array.isArray(published.assets)) {
    throw new Error('Release does not match verified publication');
  }
  const assets = published.assets.filter(asset => asset && asset.name === name);
  if (assets.length !== 1 || assets[0].state !== 'uploaded' ||
      assets[0].browser_download_url !== url || assets[0].digest !== `sha256:${expectedDigest}` ||
      !Number.isSafeInteger(assets[0].size) || assets[0].size <= 0) {
    throw new Error('Published installer does not match verified artifact');
  }
  if (!Array.isArray(previous) || previous.length > 1) throw new Error('Invalid current pointer list');
  const next = [{tag_name: tag, draft: false, prerelease: false,
    assets: [{name, browser_download_url: url, digest: `sha256:${expectedDigest}`}]}];
  if (previous.length) {
    const current = checkedPointer(previous[0], platform);
    const order = compare(current.tag_name, tag);
    if (order > 0) return {action: 'newer'};
    if (order === 0) {
      if (current.assets[0].digest !== `sha256:${expectedDigest}`) throw new Error('Published version changed its digest');
      return {action: 'unchanged'};
    }
  }
  return {action: 'write', content: JSON.stringify(next, null, 2) + '\n'};
}

function main(args) {
  if (args.length !== 5) throw new Error('Expected config, release, previous, digest and output paths');
  const [configPath, releasePath, previousPath, digest, outputPath] = args;
  const read = path => JSON.parse(readFileSync(path, 'utf8'));
  const result = makePointer(read(configPath), read(releasePath), digest, read(previousPath));
  if (result.action === 'write') writeFileSync(outputPath, result.content, {encoding: 'utf8', flag: 'w'});
  process.stdout.write(result.action + '\n');
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  try { main(process.argv.slice(2)); } catch (error) { console.error(error.message); process.exitCode = 1; }
}
