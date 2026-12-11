import Foundation
import XCTest
@testable import AITaskMonitor

final class FoundationSyntheticTempProofTests: XCTestCase {
    func testXCTestUsesSyntheticFoundationTempAndAtomicWrites() throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["AITM_MACOS_TEST_SANDBOX"] == "1",
              environment["AITM_SYNTHETIC_REQUIRED"] == "1",
              environment["HOME"] == nil, environment["CODEX_HOME"] == nil,
              let configured = environment["AITM_SYNTHETIC_TEST_ROOT"],
              let suffix = environment["DIRHELPER_USER_DIR_SUFFIX"], !suffix.isEmpty else {
            XCTFail("The isolated temporary-directory proof is not configured.")
            return
        }
        let fixture = try codexSyntheticDirectory(prefix: "aitm-foundation-proof-")
        let base = URL(fileURLWithPath: configured, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
        let foundation = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        let nsTemporary = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .resolvingSymlinksInPath().standardizedFileURL
        XCTAssertEqual(foundation, base, "Foundation must resolve inside the isolated root")
        XCTAssertEqual(nsTemporary, base, "NSTemporaryDirectory must resolve inside the isolated root")
        let destination = fixture.appendingPathComponent("synthetic.json")
        let initial = Data("synthetic initial".utf8), replacement = Data("synthetic replacement".utf8)
        try initial.write(to: destination, options: .atomic)
        XCTAssertEqual(try Data(contentsOf: destination), initial)
        try replacement.write(to: destination, options: .atomic)
        XCTAssertEqual(try Data(contentsOf: destination), replacement)
    }
}
