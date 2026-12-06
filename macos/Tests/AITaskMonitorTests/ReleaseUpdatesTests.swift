import XCTest
@testable import AITaskMonitor

final class ReleaseUpdatesTests: XCTestCase {
    func testReleaseVersionMatchesBundleAndDoesNotOfferItself() throws {
        let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let plistData = try Data(contentsOf: packageRoot.appendingPathComponent("Info.plist"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any])
        let version = try XCTUnwrap(plist["AITaskMonitorReleaseVersion"] as? String)
        XCTAssertEqual(version, AppVersion.sourceVersion)
        XCTAssertEqual(plist["CFBundleShortVersionString"] as? String, version.components(separatedBy: "-").first)
        let data = """
        [{"tag_name":"v\(version)","draft":false,"assets":[{"name":"app.dmg","browser_download_url":"https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v\(version)/app.dmg"}]}]
        """.data(using: .utf8)!
        XCTAssertNil(ReleaseSelector.select(data: data, currentVersion: version))
    }
    @MainActor func testUpdateIsDeferredInCompactModeAndDismissedForSession() {
        let store = TaskStore.preview()
        store.isCompact = true
        store.setPreviewUpdate()
        XCTAssertNil(store.visibleUpdate)
        store.isCompact = false
        XCTAssertEqual(store.visibleUpdate?.version, "0.4.0-alpha")
        store.dismissUpdate()
        XCTAssertNil(store.visibleUpdate)
        store.isCompact = true
        store.isCompact = false
        XCTAssertNil(store.visibleUpdate)
    }

    @MainActor func testExistingUpdateSurvivesEmptyAndMalformedResponses() {
        let store = TaskStore.preview()
        store.setPreviewUpdate()
        let existing = store.availableUpdate
        XCTAssertTrue(store.acceptReleaseData(Data("[]".utf8)))
        XCTAssertEqual(store.availableUpdate, existing)
        XCTAssertFalse(store.acceptReleaseData(Data("[{}]".utf8)))
        XCTAssertEqual(store.availableUpdate, existing)
    }
    func testSemanticOrderingAndRejections() throws {
        XCTAssertLessThan(try XCTUnwrap(ReleaseVersion("v0.3.0-alpha.2")), try XCTUnwrap(ReleaseVersion("0.3.0-alpha.10")))
        XCTAssertLessThan(try XCTUnwrap(ReleaseVersion("0.3.0-alpha")), try XCTUnwrap(ReleaseVersion("0.3.0")))
        XCTAssertNil(ReleaseVersion("0.3.0-alpha.01"))
        XCTAssertNil(ReleaseVersion("1.0"))
    }

    func testPlatformDraftAndTrustedUrl() throws {
        let json = """
        [{"tag_name":"v0.4.0-alpha","draft":false,"assets":[{"name":"app.dmg","browser_download_url":"https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.4.0-alpha/app.dmg"}]},
         {"tag_name":"v0.3.0-alpha","draft":false,"assets":[{"name":"app.exe","browser_download_url":"https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.3.0-alpha/app.exe"}]},
         {"tag_name":"v0.9.0","draft":true,"assets":[{"name":"app.dmg","browser_download_url":"https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.9.0/app.dmg"}]},
         {"tag_name":"v0.8.0","draft":false,"assets":[{"name":"app.dmg","browser_download_url":"https://evil.example/app.dmg"}]}]
        """.data(using: .utf8)!
        XCTAssertEqual(ReleaseSelector.select(data: json, currentVersion: "0.2.0-alpha")?.version, "0.4.0-alpha")
        XCTAssertEqual(ReleaseSelector.select(data: json, currentVersion: "0.2.0-alpha", platform: "windows")?.version, "0.3.0-alpha")
        XCTAssertNil(ReleaseSelector.select(data: json, currentVersion: "0.4.0-alpha"))
        XCTAssertNil(ReleaseSelector.select(data: Data(repeating: 0, count: ReleaseSelector.maximumBytes + 1), currentVersion: "0.1.0"))
        XCTAssertNil(ReleaseSelector.trustedURL("https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v1.0.0/app.dmg?x=1", tag: "v1.0.0", asset: "app.dmg", platform: "macos"))

        let releaseURL = "https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.3.18/AITaskMonitor-macOS-0.3.18.dmg"
        let publishedPointer = """
        [{"tag_name":"v0.3.18","draft":false,"prerelease":false,"assets":[{"name":"AITaskMonitor-macOS-0.3.18.dmg","browser_download_url":"\(releaseURL)","digest":"sha256:0000000000000000000000000000000000000000000000000000000000000000"}]}]
        """.data(using: .utf8)!
        XCTAssertEqual(
            ReleaseSelector.select(data: publishedPointer, currentVersion: "0.3.17"),
            AvailableUpdate(version: "0.3.18", url: try XCTUnwrap(URL(string: releaseURL)))
        )
        XCTAssertNil(ReleaseSelector.select(data: publishedPointer, currentVersion: "0.3.18"))

        let releaseURL019 = "https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v0.3.19/AITaskMonitor-macOS-0.3.19.dmg"
        let publishedPointer019 = """
        [{"tag_name":"v0.3.19","draft":false,"prerelease":false,"assets":[{"name":"AITaskMonitor-macOS-0.3.19.dmg","browser_download_url":"\(releaseURL019)","digest":"sha256:0000000000000000000000000000000000000000000000000000000000000000"}]}]
        """.data(using: .utf8)!
        XCTAssertEqual(
            ReleaseSelector.select(data: publishedPointer019, currentVersion: "0.3.18"),
            AvailableUpdate(version: "0.3.19", url: try XCTUnwrap(URL(string: releaseURL019)))
        )
        XCTAssertNil(ReleaseSelector.select(data: publishedPointer019, currentVersion: "0.3.19"))
    }

    func testTrustedURLRejectsAlteredDownloadAddresses() {
        let base = "https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v1.0.0/app.dmg"
        XCTAssertNotNil(ReleaseSelector.trustedURL(base, tag: "v1.0.0", asset: "app.dmg", platform: "macos"))
        for untrusted in [
            base.replacingOccurrences(of: "https://", with: "http://"),
            base.replacingOccurrences(of: "github.com", with: "github.com.evil.example"),
            base.replacingOccurrences(of: "github.com", with: "user@github.com"),
            base.replacingOccurrences(of: "github.com", with: "github.com:443"),
            base.replacingOccurrences(of: "ai-task-monitor", with: "other-repo"),
            base.replacingOccurrences(of: "v1.0.0", with: "v2.0.0"),
            base + "?download=1", base + "#fragment"
        ] {
            XCTAssertNil(ReleaseSelector.trustedURL(untrusted, tag: "v1.0.0", asset: "app.dmg", platform: "macos"), untrusted)
        }
        XCTAssertNil(ReleaseSelector.trustedURL(base, tag: "v1.0.0", asset: "app.dmg", platform: "windows"))
    }
}
