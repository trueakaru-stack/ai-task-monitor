import Foundation
import XCTest
@testable import AITaskMonitor

final class OpenCodeSyntheticTempProofTests: XCTestCase {
    func testOpenCodeGuardRejectsHomeOutsideFoundationTemp() throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              environment["AITM_SYNTHETIC_REQUIRED"] == "1",
              environment["HOME"] == nil, environment["CODEX_HOME"] == nil,
              environment["DIRHELPER_USER_DIR_SUFFIX"] == nil else {
            XCTFail("The isolated baseline is not configured.")
            return
        }
        let home = URL(fileURLWithPath: try SyntheticSocketFixture.makeDirectory(), isDirectory: true)
        let base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        guard !home.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(base + "/") else {
            XCTFail("The baseline unexpectedly resolved inside Foundation temporary storage.")
            return
        }
        let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("integrations", isDirectory: true)
        XCTAssertThrowsError(try OpenCodeIntegration.setConnected(true, home: home, assets: assets)) { error in
            guard let openCodeError = error as? OpenCodeIntegrationError,
                  case .unverifiedVersion = openCodeError else {
                XCTFail("OpenCode must reject the fixture through its version guard: \(error)")
                return
            }
        }
    }
}
