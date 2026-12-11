'use strict';
// Generate a branch-only proof from the blocked draft; the production guard is untouched.
const fs = require('node:fs');
let text = fs.readFileSync('.github/workflows/macos-full-suite-sandbox-draft-20261211.yml', 'utf8').replace(/\r\n/g, '\n');
function one(before, after) {
  if (text.split(before).length !== 2) throw new Error('Expected a unique workflow fragment: ' + before.slice(0, 80));
  text = text.replace(before, after);
}
function removeStep(name) {
  const marker = `      - name: ${name}\n`;
  const start = text.indexOf(marker);
  if (start < 0 || text.indexOf(marker, start + marker.length) !== -1) throw new Error('Missing or duplicate step ' + name);
  const end = text.indexOf('      - name:', start + marker.length);
  if (end < 0) throw new Error('Missing next step');
  text = text.slice(0, start) + text.slice(end);
}
one('name: Draft complete isolated macOS suite\non:\n  workflow_dispatch:\n',
  "name: Isolated macOS XCTest shard proof\non:\n  push:\n    branches: ['codex/macos-shard-probe-20261211']\n");
one(`      - name: Stop until fixture isolation is verified
        run: |
          echo '### macOS XCTest accounting: all tests not run; this draft is deliberately blocked.' >> "$GITHUB_STEP_SUMMARY"
          echo '::error::Draft only. Verify all fixtures, special sandbox controls and result accounting before enabling this workflow.'
          exit 1
`, `      - name: Verify isolated probe branch
        run: |
          test "$GITHUB_EVENT_NAME" = push
          test "$GITHUB_REF" = refs/heads/codex/macos-shard-probe-20261211
          test "$GITHUB_REPOSITORY" = trueakaru-stack/ai-task-monitor
          echo 'Two XCTest classes and a synthetic timeout only; not a full suite or release.' >> "$GITHUB_STEP_SUMMARY"
`);
for (const step of ['Prepare hash-pinned Hermes files for the synthetic suite',
  'Run Kimi tests in their verified offline fixture',
  'Run V2 sender selectors in separate verified socket roots',
  'Run the DeepSeek bridge selector in its separately verified sandbox']) removeStep(step);
one('          test -d "$AITM_TEST_TASK_ROOT/temp/hermes-source"\n', '');
one('          test -s "$task_shards"\n', String.raw`          test -s "$task_shards"
          /usr/bin/awk -F '\t' '$1 == "AITaskMonitorTests.TaskFocusTests" || $1 == "AITaskMonitorTests.LoopDetectorTests"' "$task_shards" > "$task_shards.selected"
          test "$(/usr/bin/wc -l < "$task_shards.selected" | /usr/bin/tr -d ' ')" = 2
          /bin/mv "$task_shards.selected" "$task_shards"
`);
const reportStart = text.indexOf('      - name: Report every result and omission\n');
const reportEnd = text.indexOf('      - name:', reportStart + 10);
if (reportStart < 0 || reportEnd < 0) throw new Error('Missing report step');
const probe = String.raw`      - name: Verify exact shard accounting and synthetic timeout
        shell: bash
        run: |
          set -euo pipefail
          task_parent="$(dirname "$AITM_TEST_CONTROL_ROOT")"
          "$AITM_TEST_NODE_BIN" --input-type=module - "$AITM_TEST_CONTROL_ROOT/catalog-and-report.mjs" "$task_parent/swift-test-shards.tsv" "$task_parent/swift-test-common.log" "$task_parent/swift-test-common.exit" <<'NODE'
          import assert from 'node:assert/strict';
          import fs from 'node:fs';
          import { pathToFileURL } from 'node:url';
          const [script, shards, log, exit] = process.argv.slice(2);
          const { specialBatches, specialSelectors, summarizeBatches } = await import(pathToFileURL(script));
          const rows = fs.readFileSync(shards, 'utf8').trim().split('\n').map(line => line.split('\t'));
          assert.deepEqual(new Set(rows.map(row => row[0])), new Set(['AITaskMonitorTests.TaskFocusTests', 'AITaskMonitorTests.LoopDetectorTests']));
          const selectors = rows.flatMap(row => row[1].split(','));
          assert.equal(new Set(selectors).size, selectors.length);
          const result = summarizeBatches([...selectors, ...specialSelectors], { common: { log: fs.readFileSync(log, 'utf8'), exit: fs.readFileSync(exit, 'utf8') } }, null);
          assert.deepEqual(result.preflightFailures, []);
          assert.deepEqual(result.sequenceFailures, []);
          assert.deepEqual(result.failedBatches, []);
          assert.deepEqual(result.misplaced, []);
          assert.deepEqual(result.unexpected, []);
          assert.deepEqual(result.unparsed, []);
          assert.deepEqual(result.failed, []);
          assert.deepEqual(result.skipped, []);
          assert.deepEqual(new Set(result.missingBatches), new Set(Object.keys(specialBatches)));
          assert.deepEqual(new Set(result.missing), new Set(specialSelectors));
          assert.equal(result.passed, selectors.length);
          console.log('Verified two guarded XCTest classes: ' + selectors.length + ' passed; special fixtures intentionally not run.');
          NODE
          task_timeout_log="$task_parent/swift-test-timeout-probe.log"
          test ! -e "$task_timeout_log" && test ! -L "$task_timeout_log"
          set +e
          AITM_TEST_SANDBOX_POLICY="$AITM_TEST_CONTROL_ROOT/profile-offline.sb" \
            "$AITM_TEST_NODE_BIN" "$AITM_TEST_CONTROL_ROOT/run-shard.cjs" 1000 "$AITM_TEST_CONTROL_ROOT/run-isolated" \
            "$AITM_TEST_NODE_BIN" -e 'setInterval(() => {}, 1000)' 2>&1 | tee "$task_timeout_log"
          task_status=("@PIPESTATUS@")
          set -e
          test "@STATUS0@" = 124
          test "@STATUS1@" = 0
          /usr/bin/grep -qx AITM_SHARD_TIMEOUT "$task_timeout_log"
`.replace('@PIPESTATUS@', '${PIPESTATUS[@]}').replace('@STATUS0@', '${task_status[0]}').replace('@STATUS1@', '${task_status[1]}');
text = text.slice(0, reportStart) + probe + text.slice(reportEnd);
fs.writeFileSync('.github/workflows/macos-shard-probe-20261211.yml', text);
