# macOS 0.3.20 visual review

- Reference: the layouts and spacing approved in the project conversation, including a single scroll area for plan steps and assistants.
- Candidate: commit `84ca97bf7d10e69491502d246ebe0e3b74425570`; DMG SHA-256 `b9e10fedc265bf230a10838b5b7a6ea37d9e633bbfec5f3e18e7cca64e5b7d7e`; [candidate build](https://github.com/trueakaru-stack/ai-task-monitor/actions/runs/48992810928).
- Packaged application: windows captured from the mounted DMG on hosted macOS 15 and 26, as 560 × 700 pixel images, with Russian and English example tasks in light and dark appearances. The source and SHA-256 of each capture are recorded in the two adjacent `provenance.json` files. These captures show two Codex tasks; they do not show an expanded assistant list or compact mode.
- Shared scrolling, assistant rows, compact mode and settings: inspected in native XCTest windows and SwiftUI previews built from the candidate source. The scrolling and layout tests passed on both macOS 15 and 26. These images are identified separately from captures of the packaged application in the README.
- Window corners: the extreme corner pixels in the captured application images are transparent. No opaque triangular corner was found in the inspected images.
- Accessibility: the hosted test window did not expose its accessibility children, so the copy button's accessibility tree was not verified. Its synthetic click test passed on macOS 26 and in three subsequent macOS 15 repetitions; an earlier macOS 15 failure remains unexplained.

Only the appearances and states listed above were inspected. Example task content is synthetic.
