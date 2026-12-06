import test from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdir, mkdtemp, readFile, rmdir, stat, unlink, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { releaseNames } from './release-names.mjs';
import { makePointer } from './release-pointer.mjs';
import { stageVersionedAssets } from './versioned-release-assets.mjs';

const hash = bytes => createHash('sha256').update(bytes).digest('hex');

async function fixture(t, platform, tag) {
  const root = await mkdtemp(join(tmpdir(), 'aitm-versioned-release-'));
  const verified = join(root, 'verified'), published = join(root, 'published');
  await mkdir(verified);
  const names = releaseNames(platform, tag);
  const installer = join(verified, names.sourceAsset);
  const checksums = join(verified, names.sourceChecksum);
  const bundle = names.sourceBundle ? join(verified, names.sourceBundle) : undefined;
  const installerBytes = Buffer.from('verified installer bytes');
  const bundleBytes = Buffer.from('verified application archive bytes');
  await writeFile(installer, installerBytes, {flag: 'wx'});
  if (bundle) await writeFile(bundle, bundleBytes, {flag: 'wx'});
  let sum = `${hash(installerBytes)}  ${names.sourceAsset}\n`;
  if (bundle) sum += `${hash(bundleBytes)}  ${names.sourceBundle}\n`;
  await writeFile(checksums, sum, {flag: 'wx'});
  t.after(async () => {
    for (const path of [installer, checksums, bundle, join(published, names.asset),
      names.bundle && join(published, names.bundle), join(published, names.checksum)]) {
      if (path) await unlink(path).catch(error => { if (error.code !== 'ENOENT') throw error; });
    }
    await rmdir(published).catch(error => { if (error.code !== 'ENOENT') throw error; });
    await rmdir(verified);
    await rmdir(root);
  });
  return {names, installer, checksums, bundle, published, installerBytes, bundleBytes};
}

test('Windows download and checksum contain the release version and retain verified bytes', async t => {
  const f = await fixture(t, 'windows', 'v0.2.19');
  await stageVersionedAssets('windows', 'v0.2.19', f.installer, f.checksums, f.published);
  assert.equal(f.names.asset, 'AITaskMonitorSetup-0.2.19.exe');
  assert.equal(f.names.checksum, 'SHA256SUMS-windows-0.2.19.txt');
  assert.deepEqual(await readFile(join(f.published, f.names.asset)), f.installerBytes);
  assert.equal(await readFile(join(f.published, f.names.checksum), 'utf8'),
    `${hash(f.installerBytes)}  ${f.names.asset}\n`);
});

test('macOS disk image, app archive and checksum all contain the release version', async t => {
  const f = await fixture(t, 'macos', 'v0.3.18');
  await stageVersionedAssets('macos', 'v0.3.18', f.installer, f.checksums, f.published, f.bundle);
  assert.equal(f.names.asset, 'AITaskMonitor-macOS-0.3.18.dmg');
  assert.equal(f.names.bundle, 'AI.Task.Monitor-macOS-0.3.18.app.zip');
  assert.equal(f.names.checksum, 'SHA256SUMS-macOS-0.3.18.txt');
  assert.deepEqual(await readFile(join(f.published, f.names.asset)), f.installerBytes);
  assert.deepEqual(await readFile(join(f.published, f.names.bundle)), f.bundleBytes);
  assert.equal(await readFile(join(f.published, f.names.checksum), 'utf8'),
    `${hash(f.installerBytes)}  ${f.names.asset}\n${hash(f.bundleBytes)}  ${f.names.bundle}\n`);
});

test('rejects mismatched checksums and a version that does not match the macOS artifact', async t => {
  const win = await fixture(t, 'windows', 'v0.2.19');
  await writeFile(win.installer, 'modified bytes');
  await assert.rejects(stageVersionedAssets('windows', 'v0.2.19', win.installer, win.checksums, win.published), /checksum mismatch/);
  await assert.rejects(stat(win.published), error => error.code === 'ENOENT');
  const mac = await fixture(t, 'macos', 'v0.3.18');
  await assert.rejects(stageVersionedAssets('macos', 'v0.3.19', mac.installer, mac.checksums, mac.published, mac.bundle), /artifact name/);
  await assert.rejects(stat(mac.published), error => error.code === 'ENOENT');
  assert.throws(() => releaseNames('windows', 'v0.2.19/../x'), /Invalid release tag/);
});

test('does not overwrite an existing publication directory', async t => {
  const f = await fixture(t, 'windows', 'v0.2.19');
  await mkdir(f.published);
  await assert.rejects(stageVersionedAssets('windows', 'v0.2.19', f.installer, f.checksums, f.published), error => error.code === 'EEXIST');
  assert.deepEqual(await readFile(f.installer), f.installerBytes);
});

test('verified Windows bytes produce a versioned release pointer from the current legacy pointer', async t => {
  const f = await fixture(t, 'windows', 'v0.2.19');
  await stageVersionedAssets('windows', 'v0.2.19', f.installer, f.checksums, f.published);
  const digest = hash(await readFile(join(f.published, f.names.asset)));
  const url = `https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.2.19/${f.names.asset}`;
  const previous = [{tag_name:'v0.2.18',draft:false,prerelease:false,assets:[{
    name:'AITaskMonitorSetup.exe',digest:`sha256:${'c'.repeat(64)}`,
    browser_download_url:'https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.2.18/AITaskMonitorSetup.exe'
  }]}];
  const config = {platform_branch:'windows',tag:'v0.2.19',asset:f.names.asset};
  const release = {tag_name:config.tag,draft:false,prerelease:false,assets:[{
    name:f.names.asset,digest:`sha256:${digest}`,browser_download_url:url,state:'uploaded',size:f.installerBytes.length
  }]};
  const pointer = makePointer(config, release, digest, previous);
  assert.equal(pointer.action, 'write');
  assert.deepEqual(JSON.parse(pointer.content)[0].assets[0], {name:f.names.asset,browser_download_url:url,digest:`sha256:${digest}`});
});

test('publication workflow shell blocks parse with Bash', {skip: process.platform === 'win32'}, async () => {
  const workflow = await readFile(new URL('../workflows/publish-verified-installer.yml', import.meta.url), 'utf8');
  const lines = workflow.split(/\r?\n/);
  const scripts = [];
  for (let i = 0; i < lines.length; i++) {
    const start = /^(\s*)run: \|\s*$/.exec(lines[i]);
    if (!start) continue;
    let step = i - 1;
    while (step >= 0 && !/^\s*-\s+(name|run|uses):/.test(lines[step])) step--;
    const shell = /^\s*shell:\s*([^\s#]+)/m.exec(lines.slice(step, i).join('\n'));
    const indent = start[1].length, script = [];
    while (i + 1 < lines.length) {
      const line = lines[i + 1], spaces = /^ */.exec(line)[0].length;
      if (line.trim() && spaces <= indent) break;
      script.push(line.trim() ? line.slice(indent + 2) : '');
      i++;
    }
    if (!shell || shell[1] === 'bash') scripts.push(script.join('\n'));
  }
  assert.ok(scripts.length >= 2, 'The publication and update-pointer scripts are missing');
  assert.ok(scripts.some(script => script.includes('versioned-release-assets.mjs')), 'The publication script was not found');
  assert.ok(scripts.some(script => script.includes('release-pointer.mjs')), 'The update-pointer script was not found');
  for (const script of scripts) {
    const result = spawnSync('bash', ['-n'], {input: script, encoding: 'utf8'});
    assert.equal(result.status, 0, result.stderr || 'Bash syntax check failed');
  }
});
