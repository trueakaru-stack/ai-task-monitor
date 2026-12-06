import test from 'node:test';
import assert from 'node:assert/strict';
import { makePointer } from './release-pointer.mjs';

const sha = 'a'.repeat(64);
const config = (platform, tag) => ({
  platform_branch: platform, tag,
  asset: platform === 'windows' ? `AITaskMonitorSetup-${tag.slice(1)}.exe` : `AITaskMonitor-macOS-${tag.slice(1)}.dmg`
});
const release = c => ({
  tag_name: c.tag, draft: false, prerelease: false,
  assets: [{name: c.asset, state: 'uploaded', size: 123,
    digest: `sha256:${sha}`,
    browser_download_url: `https://github.com/trueakaru-stack/ai-task-monitor/releases/download/${c.tag}/${c.asset}`}]
});

test('publishes the verified installer for each platform in existing release format', () => {
  for (const c of [config('windows', 'v0.2.19'), config('macos', 'v0.3.18')]) {
    const result = makePointer(c, release(c), sha, []);
    assert.equal(result.action, 'write');
    const [pointer] = JSON.parse(result.content);
    assert.equal(pointer.tag_name, c.tag);
    assert.equal(pointer.assets[0].name, c.asset);
    assert.equal(pointer.assets[0].digest, `sha256:${sha}`);
  }
});

test('never rolls a pointer backwards or changes a released version digest', () => {
  const c = config('windows', 'v0.2.20');
  const current = JSON.parse(makePointer(c, release(c), sha, []).content);
  const older = config('windows', 'v0.2.19');
  assert.equal(makePointer(older, release(older), sha, current).action, 'newer');
  assert.equal(makePointer(c, release(c), sha, current).action, 'unchanged');
  const changed = release(c); changed.assets[0].digest = `sha256:${'b'.repeat(64)}`;
  assert.throws(() => makePointer(c, changed, 'b'.repeat(64), current), /changed its digest/);
});

test('rejects unpublished, mismatched, duplicate or untrusted installer metadata', () => {
  const c = config('windows', 'v0.2.19');
  for (const mutate of [
    r => { r.draft = true; },
    r => { r.prerelease = true; },
    r => { r.assets[0].state = 'new'; },
    r => { r.assets[0].size = 0; },
    r => { r.assets[0].digest = `sha256:${'b'.repeat(64)}`; },
    r => { r.assets[0].browser_download_url += '?redirect=elsewhere'; },
    r => { r.assets[0].browser_download_url = r.assets[0].browser_download_url.replace('github.com', 'example.com'); },
    r => { r.assets.push({...r.assets[0]}); }
  ]) {
    const r = release(c); mutate(r);
    assert.throws(() => makePointer(c, r, sha, []));
  }
  assert.throws(() => makePointer({...c, tag: 'v00.2.16'}, release(c), sha, []));
  assert.throws(() => makePointer(c, release(c), sha, [{tag_name:'v9.0.0'}]), /Invalid current/);
});

test('migrates the existing unversioned Windows pointer without accepting a future unversioned pointer', () => {
  const legacy = {
    tag_name: 'v0.2.18', draft: false, prerelease: false,
    assets: [{name: 'AITaskMonitorSetup.exe', digest: `sha256:${sha}`,
      browser_download_url: 'https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.2.18/AITaskMonitorSetup.exe'}]
  };
  const next = config('windows', 'v0.2.19');
  const result = makePointer(next, release(next), sha, [legacy]);
  assert.equal(result.action, 'write');
  assert.equal(JSON.parse(result.content)[0].assets[0].name, 'AITaskMonitorSetup-0.2.19.exe');
  const futureLegacy = {...legacy, tag_name: 'v0.2.19', assets: [{...legacy.assets[0],
    browser_download_url: legacy.assets[0].browser_download_url.replace('v0.2.18', 'v0.2.19')}]};
  assert.throws(() => makePointer(next, release(next), sha, [futureLegacy]), /Invalid current update asset/);
  const wrongVersion = {...next, asset: 'AITaskMonitorSetup-0.2.18.exe'};
  assert.throws(() => makePointer(wrongVersion, release(wrongVersion), sha, []), /does not match/);
});
