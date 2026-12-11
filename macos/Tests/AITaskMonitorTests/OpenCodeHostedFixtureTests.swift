import Foundation
import XCTest
@testable import AITaskMonitor

final class OpenCodeHostedFixtureTests: XCTestCase {
    func testRejectsUnverifiedEnvironment() {
        var environment = ProcessInfo.processInfo.environment
        environment["HOME"] = "/synthetic-not-allowed"
        XCTAssertThrowsError(try OpenCodeHostedFixture.makeDirectory(environment: environment))
        environment.removeValue(forKey: "HOME")
        environment.removeValue(forKey: "AITM_CI_DENIED_FILE")
        XCTAssertThrowsError(try OpenCodeHostedFixture.makeDirectory(environment: environment))
    }

    func testRejectsWrongTokenAndRoot() {
        var environment = ProcessInfo.processInfo.environment
        environment["AITM_OPENCODE_FIXTURE_TOKEN"] = "wrong-token"
        XCTAssertThrowsError(try OpenCodeHostedFixture.makeDirectory(environment: environment))
        environment = ProcessInfo.processInfo.environment
        environment["AITM_OPENCODE_FIXTURE_ROOT"] = "/private/tmp"
        XCTAssertThrowsError(try OpenCodeHostedFixture.makeDirectory(environment: environment))
    }
}
