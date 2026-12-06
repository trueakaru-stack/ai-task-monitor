import { fileURLToPath } from 'node:url';

const tagPattern = /^v(0|[1-9][0-9]{0,4})\.(0|[1-9][0-9]{0,4})\.(0|[1-9][0-9]{0,4})$/;

export function releaseNames(platform, tag) {
  if (typeof tag !== 'string' || !tagPattern.test(tag)) throw new Error('Invalid release tag');
  const version = tag.slice(1);
  if (platform === 'windows') {
    return {
      sourceAsset: 'AITaskMonitorSetup.exe',
      sourceChecksum: 'SHA256SUMS-windows.txt',
      asset: `AITaskMonitorSetup-${version}.exe`,
      checksum: `SHA256SUMS-windows-${version}.txt`
    };
  }
  if (platform === 'macos') {
    return {
      sourceAsset: `AITaskMonitor-macOS-${version}.dmg`,
      sourceChecksum: 'SHA256SUMS-macOS.txt',
      sourceBundle: 'AI Task Monitor.app.zip',
      asset: `AITaskMonitor-macOS-${version}.dmg`,
      bundle: `AI.Task.Monitor-macOS-${version}.app.zip`,
      checksum: `SHA256SUMS-macOS-${version}.txt`
    };
  }
  throw new Error('Invalid release platform');
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  try {
    if (process.argv.length !== 4) throw new Error('Expected platform and release tag');
    process.stdout.write(JSON.stringify(releaseNames(process.argv[2], process.argv[3])) + '\n');
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
