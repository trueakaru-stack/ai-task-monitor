import Foundation
import XCTest

final class HostedProductionSocketFixtureTests: XCTestCase {
    func testChangedMarkerAndSymlinkRootAreRejected() throws {
        let environment = ProcessInfo.processInfo.environment
        let original = try HostedProductionSocketFixture.verifiedDirectory(environment: environment)
        let token = try XCTUnwrap(environment["AITM_TEST_PROVIDER_TOKEN"])
        let alias = try XCTUnwrap(environment["AITM_TEST_PROVIDER_ALIAS"])
        var badToken = environment
        badToken["AITM_TEST_PROVIDER_TOKEN"] = (token.first == "0" ? "1" : "0") + String(token.dropFirst())
        XCTAssertThrowsError(try HostedProductionSocketFixture.verifiedDirectory(environment: badToken))
        var symlinkRoot = environment
        symlinkRoot["AITM_TEST_PROVIDER_ROOT"] = alias
        XCTAssertThrowsError(try HostedProductionSocketFixture.verifiedDirectory(environment: symlinkRoot))
        var displayAlias = environment
        displayAlias["AITM_TEST_PROVIDER_ROOT"] = original.replacingOccurrences(of: "/private/tmp/", with: "/tmp/")
        XCTAssertThrowsError(try HostedProductionSocketFixture.verifiedDirectory(environment: displayAlias))
        var traversal = environment
        traversal["AITM_TEST_PROVIDER_ROOT"] = original.replacingOccurrences(of: "/private/tmp/", with: "/private/tmp/../tmp/")
        XCTAssertThrowsError(try HostedProductionSocketFixture.verifiedDirectory(environment: traversal))
        XCTAssertEqual(try HostedProductionSocketFixture.verifiedDirectory(environment: environment), original)
    }
}
