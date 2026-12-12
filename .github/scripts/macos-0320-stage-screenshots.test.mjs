import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { exactlyOne, inspectPng, manifestFromConfig } from './macos-0320-stage-screenshots.mjs';

const approved = JSON.parse(readFileSync(new URL('../../release-publication.json', import.meta.url), 'utf8'));
const snapshot = readFileSync(new URL('../../screenshots/macos-native-expanded-dark.png', import.meta.url));

test('approved mapping covers the original preview and test-window screenshots only', () => {
  const items = manifestFromConfig(approved);
  assert.equal(items.length, 38);
  assert.equal(items.filter(item => item.kind === 'preview').length, 14);
  assert.equal(items.filter(item => item.kind === 'native').length, 20);
  assert.equal(items.filter(item => item.kind === 'settings').length, 4);
  assert.ok(items.every(item => item.target.startsWith('screenshots/macos-')));
});

test('reject an unexpected baseline, unsafe names, duplicate sources and unrecognized artifacts', () => {
  const incorrectTag = structuredClone(approved);
  incorrectTag.tag = 'v0.3.20';
  assert.throws(() => manifestFromConfig(incorrectTag));

  const unsafeTarget = structuredClone(approved);
  const original = Object.keys(unsafeTarget.screenshots)[0];
  unsafeTarget.screenshots['screenshots/windows-overwrite.png'] = unsafeTarget.screenshots[original];
  delete unsafeTarget.screenshots[original];
  assert.throws(() => manifestFromConfig(unsafeTarget));

  const unsafeSource = structuredClone(approved);
  unsafeSource.screenshots[original].artifact_file = '../escape.png';
  assert.throws(() => manifestFromConfig(unsafeSource));

  const duplicateSource = structuredClone(approved);
  const keys = Object.keys(duplicateSource.screenshots);
  duplicateSource.screenshots[keys[1]].artifact_file = duplicateSource.screenshots[keys[0]].artifact_file;
  assert.throws(() => manifestFromConfig(duplicateSource));

  const unknownArtifact = structuredClone(approved);
  unknownArtifact.native_screenshots[Object.keys(unknownArtifact.native_screenshots)[0]].artifact = 'another-artifact';
  assert.throws(() => manifestFromConfig(unknownArtifact));
});

test('require one uniquely named screenshot in the selected artifact', () => {
  assert.equal(exactlyOne(['verified.png']), 'verified.png');
  assert.throws(() => exactlyOne([]));
  assert.throws(() => exactlyOne(['one.png', 'two.png']));
});

test('check PNG structure, checksums and dimensions using an existing PNG', () => {
  const image = inspectPng(snapshot);
  assert.ok(image.width > 100 && image.height > 100);
  assert.throws(() => inspectPng(Buffer.alloc(100)));
  assert.throws(() => inspectPng(snapshot.subarray(0, snapshot.length - 1)));
  const damaged = Buffer.from(snapshot);
  damaged[24] ^= 1;
  assert.throws(() => inspectPng(damaged));
  assert.throws(() => inspectPng(Buffer.concat([snapshot, Buffer.from([0])])));
});
