'use strict';
// Branch-only diagnostic. The blocked draft and the official release guard remain untouched.
const fs = require('node:fs');
let text = fs.readFileSync('.github/workflows/macos-full-suite-sandbox-draft-20261211.yml', 'utf8').replace(/\r\n/g, '\n');
function one(before, after) {
  if (text.split(before).length !== 2) throw new Error('Expected exactly one workflow fragment');
  text = text.replace(before, after);
}
one('name: Draft complete isolated macOS suite\non:\n  workflow_dispatch:\n',
  "name: Diagnostic complete isolated macOS suite\non:\n  push:\n    branches: ['codex/macos-full-sandbox-diagnostic-20261211']\n");
one(`      - name: Stop until fixture isolation is verified
        run: |
          echo '### macOS XCTest accounting: all tests not run; this draft is deliberately blocked.' >> "$GITHUB_STEP_SUMMARY"
          echo '::error::Draft only. Verify all fixtures, special sandbox controls and result accounting before enabling this workflow.'
          exit 1
`, `      - name: Verify diagnostic-only branch
        run: |
          test "$GITHUB_EVENT_NAME" = push
          test "$GITHUB_REF" = refs/heads/codex/macos-full-sandbox-diagnostic-20261211
          test "$GITHUB_REPOSITORY" = trueakaru-stack/ai-task-monitor
          echo 'Full-catalog diagnostic; missing, skipped or failed tests remain failures. No release is produced.' >> "$GITHUB_STEP_SUMMARY"
`);
fs.writeFileSync('.github/workflows/macos-full-sandbox-diagnostic-20261211.yml', text);
