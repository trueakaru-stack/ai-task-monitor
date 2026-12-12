import { createHash } from 'node:crypto';
import { closeSync, constants, lstatSync, openSync, readFileSync, readdirSync, realpathSync, writeFileSync } from 'node:fs';
import { basename, isAbsolute, join, relative, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const ARTIFACTS = Object.freeze({
  preview: 'codex-grouping-synthetic-preview-macos-15',
  native: 'macos-native-window-macos-26',
  settings: 'macos-settings-alignment-macos-26'
});
const MAX_PNG_BYTES = 20 * 1024 * 1024;
const PNG_SIGNATURE = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);

// The workflow pins the complete configuration blob before using its mapping.
export function manifestFromConfig(config) {
  if (config?.tag !== 'v0.3.19' || !config.screenshots || !config.native_screenshots) {
    throw new Error('Unexpected approved baseline configuration');
  }
  const previews = Object.entries(config.screenshots);
  const natives = Object.entries(config.native_screenshots);
  if (previews.length !== 14 || natives.length !== 24) throw new Error('Unexpected screenshot count');
  const seenTargets = new Set();
  const seenSources = new Set();
  const result = [];
  function append(target, value, kind) {
    const source = value?.artifact_file;
    if (!/^screenshots\/macos-[a-z0-9.-]+\.png$/.test(target) ||
        typeof source !== 'string' || !/^[a-z0-9.-]+\.png$/.test(source)) {
      throw new Error('Invalid screenshot name');
    }
    const sourceKey = `${kind}/${source}`;
    if (seenTargets.has(target) || seenSources.has(sourceKey)) throw new Error('Duplicate screenshot mapping');
    seenTargets.add(target);
    seenSources.add(sourceKey);
    result.push({ target, source, kind });
  }
  for (const [target, value] of previews) append(target, value, 'preview');
  for (const [target, value] of natives) {
    const kind = Object.keys(ARTIFACTS).find(key => key !== 'preview' && ARTIFACTS[key] === value?.artifact);
    if (!kind) throw new Error('Unexpected native artifact');
    append(target, value, kind);
  }
  if (result.filter(item => item.kind === 'native').length !== 20 ||
      result.filter(item => item.kind === 'settings').length !== 4) {
    throw new Error('Unexpected native screenshot count');
  }
  return result;
}

function crc32(buffer) {
  let crc = 0xffffffff;
  for (const byte of buffer) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit++) crc = (crc >>> 1) ^ (-(crc & 1) & 0xedb88320);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

// Validate container structure and chunk CRCs. This does not render the image.
export function inspectPng(bytes) {
  if (!Buffer.isBuffer(bytes) || bytes.length < 45 || bytes.length > MAX_PNG_BYTES ||
      !bytes.subarray(0, 8).equals(PNG_SIGNATURE)) throw new Error('Invalid PNG signature or length');
  let offset = 8, chunks = 0, width = 0, height = 0, sawData = false, ended = false;
  while (offset + 12 <= bytes.length) {
    const length = bytes.readUInt32BE(offset);
    const end = offset + 12 + length;
    if (end > bytes.length) throw new Error('Truncated PNG chunk');
    const type = bytes.toString('ascii', offset + 4, offset + 8);
    if (!/^[A-Za-z]{4}$/.test(type)) throw new Error('Invalid PNG chunk type');
    if (crc32(bytes.subarray(offset + 4, offset + 8 + length)) !== bytes.readUInt32BE(offset + 8 + length)) {
      throw new Error('Invalid PNG chunk CRC');
    }
    if (chunks === 0) {
      if (type !== 'IHDR' || length !== 13) throw new Error('Missing PNG header');
      width = bytes.readUInt32BE(offset + 8);
      height = bytes.readUInt32BE(offset + 12);
      if (width < 1 || height < 1 || width > 8192 || height > 8192) throw new Error('Invalid PNG dimensions');
    } else if (type === 'IHDR') throw new Error('Duplicate PNG header');
    if (type === 'IDAT') sawData = true;
    if (type === 'IEND') {
      if (length !== 0 || !sawData || end !== bytes.length) throw new Error('Invalid PNG end');
      ended = true;
      break;
    }
    offset = end;
    if (++chunks > 4096) throw new Error('Too many PNG chunks');
  }
  if (!ended) throw new Error('Incomplete PNG');
  return { width, height };
}

export function exactlyOne(matches) {
  if (matches.length !== 1) throw new Error('Screenshot source must match exactly once');
  return matches[0];
}

function filesByBasename(root) {
  const rootPath = realpathSync(root);
  if (!lstatSync(root).isDirectory() || lstatSync(root).isSymbolicLink()) throw new Error('Invalid artifact directory');
  const index = new Map();
  let count = 0;
  function walk(directory, depth) {
    if (depth > 12) throw new Error('Artifact directory too deep');
    for (const entry of readdirSync(directory, { withFileTypes: true })) {
      if (++count > 5000) throw new Error('Too many artifact entries');
      const file = join(directory, entry.name);
      if (entry.isSymbolicLink()) throw new Error('Unexpected artifact symlink');
      if (entry.isDirectory()) walk(file, depth + 1);
      else if (entry.isFile()) {
        const canonical = realpathSync(file);
        if (!canonical.startsWith(rootPath + sep)) throw new Error('Artifact escaped its directory');
        const items = index.get(entry.name) ?? [];
        items.push(canonical);
        index.set(entry.name, items);
      } else throw new Error('Unexpected artifact entry');
    }
  }
  walk(rootPath, 0);
  return index;
}

function main(args) {
  if (args.length !== 5) throw new Error('Expected preview, native, settings, output-list and summary paths');
  const [preview, native, settings, outputList, summaryPath] = args;
  const worktree = realpathSync(process.cwd());
  const screenshots = join(worktree, 'screenshots');
  if (!lstatSync(screenshots).isDirectory() || lstatSync(screenshots).isSymbolicLink() ||
      realpathSync(screenshots) !== screenshots) throw new Error('Invalid screenshot directory');
  const config = JSON.parse(readFileSync(join(worktree, 'release-publication.json'), 'utf8'));
  const manifest = manifestFromConfig(config);
  const indexes = { preview: filesByBasename(preview), native: filesByBasename(native), settings: filesByBasename(settings) };
  const ready = manifest.map(item => {
    const source = exactlyOne(indexes[item.kind].get(item.source) ?? []);
    const sourceInfo = lstatSync(source);
    if (!sourceInfo.isFile() || sourceInfo.isSymbolicLink() || sourceInfo.size > MAX_PNG_BYTES) throw new Error('Invalid source file');
    const bytes = readFileSync(source);
    const dimensions = inspectPng(bytes);
    const destination = resolve(worktree, item.target);
    const rel = relative(worktree, destination);
    if (isAbsolute(rel) || rel.startsWith(`..${sep}`) || basename(destination) !== basename(item.target)) throw new Error('Invalid target path');
    const destInfo = lstatSync(destination);
    if (!destInfo.isFile() || destInfo.isSymbolicLink()) throw new Error('Invalid target file');
    return { ...item, destination, bytes, dimensions, sha256: createHash('sha256').update(bytes).digest('hex') };
  });
  // No output file is changed until every selected input has passed validation.
  for (const item of ready) {
    const fd = openSync(item.destination, constants.O_WRONLY | constants.O_TRUNC | (constants.O_NOFOLLOW ?? 0));
    try { writeFileSync(fd, item.bytes); } finally { closeSync(fd); }
    if (!readFileSync(item.destination).equals(item.bytes)) throw new Error('Screenshot copy mismatch');
  }
  writeFileSync(outputList, ready.map(item => item.target).join('\n') + '\n', { flag: 'wx' });
  const lines = ready.map(item => `| ${item.target} | ${ARTIFACTS[item.kind]} / ${item.source} | ${item.dimensions.width}×${item.dimensions.height} | ${item.sha256} |`);
  writeFileSync(summaryPath, ['### Verified screenshot provenance', '', '| Repository file | Artifact / source | Pixels | SHA-256 |', '| --- | --- | --- | --- |', ...lines, ''].join('\n'), { flag: 'a' });
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { main(process.argv.slice(2)); } catch (error) { console.error(error.message); process.exitCode = 1; }
}
