import { createHash } from 'node:crypto';
import { constants, createReadStream } from 'node:fs';
import { copyFile, lstat, mkdir, readFile, writeFile } from 'node:fs/promises';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { releaseNames } from './release-names.mjs';

async function regularFile(path, expectedName) {
  if (typeof path !== 'string' || basename(path) !== expectedName) throw new Error('Unexpected verified artifact name');
  const info = await lstat(path);
  if (!info.isFile() || info.isSymbolicLink()) throw new Error('Verified artifact must be a regular file');
  return info;
}

async function sha256(path) {
  const digest = createHash('sha256');
  for await (const chunk of createReadStream(path)) digest.update(chunk);
  return digest.digest('hex');
}

export async function stageVersionedAssets(platform, tag, installer, checksums, output, bundle) {
  const names = releaseNames(platform, tag);
  if (typeof output !== 'string' || !output) throw new Error('Missing output directory');
  await regularFile(installer, names.sourceAsset);
  const checksumInfo = await regularFile(checksums, names.sourceChecksum);
  if (checksumInfo.size > 4096) throw new Error('Verified checksum file is too large');
  if (dirname(resolve(installer)) !== dirname(resolve(checksums))) throw new Error('Verified artifacts have different directories');
  if (platform === 'macos') {
    await regularFile(bundle, names.sourceBundle);
    if (dirname(resolve(installer)) !== dirname(resolve(bundle))) throw new Error('Verified artifacts have different directories');
  } else if (bundle !== undefined) {
    throw new Error('Unexpected Windows bundle');
  }

  const sources = [{path: installer, sourceName: names.sourceAsset, targetName: names.asset}];
  if (platform === 'macos') sources.push({path: bundle, sourceName: names.sourceBundle, targetName: names.bundle});
  const lines = (await readFile(checksums, 'utf8')).split(/\r?\n/).filter(Boolean);
  if (lines.length !== sources.length) throw new Error('Unexpected verified checksum count');
  const expected = new Map();
  for (const line of lines) {
    const match = /^([a-f0-9]{64})  (.+)$/.exec(line);
    if (!match || expected.has(match[2])) throw new Error('Invalid verified checksum');
    expected.set(match[2], match[1]);
  }
  for (const source of sources) {
    const expectedHash = expected.get(source.sourceName);
    if (!expectedHash || await sha256(source.path) !== expectedHash) throw new Error('Verified artifact checksum mismatch');
    source.digest = expectedHash;
  }

  await mkdir(output);
  for (const source of sources) {
    const target = join(output, source.targetName);
    await copyFile(source.path, target, constants.COPYFILE_EXCL);
    if (await sha256(target) !== source.digest) throw new Error('Published artifact differs from the verified artifact');
  }
  const checksumText = sources.map(source => `${source.digest}  ${source.targetName}\n`).join('');
  await writeFile(join(output, names.checksum), checksumText, { encoding: 'utf8', flag: 'wx' });
  return names;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
  try {
    const [platform, tag, installer, checksums, output, bundle] = process.argv.slice(2);
    if (process.argv.length < 7 || process.argv.length > 8) throw new Error('Expected platform, tag, installer, checksums, output and optional bundle');
    await stageVersionedAssets(platform, tag, installer, checksums, output, bundle);
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
