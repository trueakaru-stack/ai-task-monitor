import Darwin
import Foundation
import XCTest
@testable import AITaskMonitor

final class SyntheticSocketFixtureTests: XCTestCase {
    func testShortPathIncludesNullAndIsInVerifiedRoot() throws {
        let root = try SyntheticSocketFixture.verifiedRoot()
        let path = try SyntheticSocketFixture.makeDirectory()
        let address = sockaddr_un()
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        XCTAssertTrue(path.hasPrefix(root + "/s-"))
        for filename in ["events.sock", "events-v2.sock"] {
            let socketPath = path + "/" + filename
            XCTAssertLessThanOrEqual(socketPath.utf8CString.count, capacity)
            XCTAssertNoThrow(try ClaudeLoopSocket.address(socketPath))
        }
    }

    func testExistingSymlinkIsNotFollowedOrReplaced() throws {
        let root = try SyntheticSocketFixture.verifiedRoot()
        let target = try SyntheticSocketFixture.makeDirectory()
        let name = SyntheticSocketFixture.uniqueName()
        let link = root + "/" + name
        XCTAssertEqual(target.withCString { targetName in link.withCString { symlink(targetName, $0) } }, 0)
        XCTAssertThrowsError(try SyntheticSocketFixture.makeDirectory(name: name))
        var info = stat()
        XCTAssertEqual(link.withCString { lstat($0, &info) }, 0)
        XCTAssertEqual(info.st_mode & mode_t(S_IFMT), mode_t(S_IFLNK))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: target), [])
    }

    func testUnverifiedRootAndMalformedNameAreRejected() throws {
        var environment = ProcessInfo.processInfo.environment
        environment["AITM_CLAUDE_SOCKET_TEST_ROOT"] = try SyntheticSocketFixture.verifiedRoot() + "/other"
        XCTAssertThrowsError(try SyntheticSocketFixture.verifiedRoot(environment: environment))
        XCTAssertThrowsError(try SyntheticSocketFixture.makeDirectory(name: "../outside"))
    }
}
