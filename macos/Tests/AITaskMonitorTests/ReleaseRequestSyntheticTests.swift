import Foundation
import XCTest
@testable import AITaskMonitor

/// Intercepts every request in this session; it never performs network I/O.
private final class SyntheticReleaseURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var recordedPaths: [String] = []
    private static var sensitiveHeadersSeen = false
    private static var startObserver: ((String) -> Void)?

    static func reset() {
        lock.lock(); defer { lock.unlock() }
        recordedPaths = []
        sensitiveHeadersSeen = false
        startObserver = nil
    }
    static func observeStart(_ observer: @escaping (String) -> Void) {
        lock.lock(); defer { lock.unlock() }
        startObserver = observer
    }
    static func snapshot() -> (paths: [String], sensitiveHeaders: Bool) {
        lock.lock(); defer { lock.unlock() }
        return (recordedPaths, sensitiveHeadersSeen)
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url
        Self.lock.lock()
        let path = url?.path ?? ""
        Self.recordedPaths.append(path)
        Self.sensitiveHeadersSeen = Self.sensitiveHeadersSeen ||
            ["Cookie", "Authorization", "Proxy-Authorization"].contains { request.value(forHTTPHeaderField: $0) != nil }
        let observer = Self.startObserver
        Self.lock.unlock()
        observer?(path)
        guard let url, url.scheme == "aitm-update-test", url.host == "fixture" else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        // Leave this request pending until the cancellation test stops it.
        if url.path == "/hold" { return }
        guard ["/ok", "/denied", "/timeout", "/redirect", "/rate-limit", "/rate-429",
               "/missing", "/service", "/retry-later", "/empty-budget", "/large-header",
               "/available", "/bad-body", "/untrusted",
               "/declared-oversized", "/stream-oversized"].contains(url.path) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        if url.path == "/denied" || url.path == "/timeout" {
            let code: URLError.Code = url.path == "/denied" ? .userAuthenticationRequired : .timedOut
            client?.urlProtocol(self, didFailWithError: URLError(code))
            return
        }
        if url.path == "/redirect" {
            let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: "HTTP/1.1",
                                           headerFields: ["Location": "aitm-update-test://fixture/never"])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: URL(string: "aitm-update-test://fixture/never")!),
                                redirectResponse: response)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let status: Int
        switch url.path {
        case "/rate-limit": status = 403
        case "/rate-429": status = 429
        case "/missing": status = 404
        case "/service", "/retry-later", "/empty-budget", "/large-header": status = 503
        default: status = 200
        }
        var headers: [String: String] = [:]
        if status == 403 || status == 429 { headers = ["Retry-After": "7200", "X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "7200"] }
        if url.path == "/retry-later" { headers["Retry-After"] = "7200" }
        if url.path == "/empty-budget" {
            headers["X-RateLimit-Remaining"] = "000"
            headers["X-RateLimit-Reset"] = "259200"
            headers["Date"] = "Thu, 01 Jan 1970 00:00:00 GMT"
        }
        if url.path == "/large-header" { headers["Retry-After"] = String(repeating: "x", count: 129) }
        if url.path == "/declared-oversized" { headers["Content-Length"] = String(ReleaseSelector.maximumBytes + 1) }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if url.path == "/stream-oversized" {
            client?.urlProtocol(self, didLoad: Data(repeating: 0x41, count: ReleaseSelector.maximumBytes + 1))
        } else if status == 200 && url.path != "/declared-oversized" {
            let body: String
            switch url.path {
            case "/bad-body": body = "not json"
            case "/available":
                body = #"[{"tag_name":"v9.0.0","draft":false,"assets":[{"name":"app.dmg","browser_download_url":"https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v9.0.0/app.dmg"}]}]"#
            case "/untrusted":
                body = #"[{"tag_name":"v9.0.0","draft":false,"assets":[{"name":"app.dmg","browser_download_url":"https://evil.example/app.dmg"}]}]"#
            default: body = "[]"
            }
            client?.urlProtocol(self, didLoad: Data(body.utf8))
        }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() { } // This fixture owns no external resources.
}

private final class SyntheticUpdaterClock {
    var wall = Date(timeIntervalSince1970: 1_000)
    var monotonic: TimeInterval = 0
    var clock: ReleaseRetryClock {
        ReleaseRetryClock(wall: { self.wall }, monotonic: { self.monotonic },
                          sharedMonotonic: { UInt64(self.monotonic * 1_000_000_000) })
    }
    func advance(_ seconds: TimeInterval) {
        wall = wall.addingTimeInterval(seconds)
        monotonic += seconds
    }
}

final class ReleaseRequestSyntheticTests: XCTestCase {
    private func run(_ path: String, fallbackPath: String? = nil) throws -> ReleaseRequestOutcome {
        SyntheticReleaseURLProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyntheticReleaseURLProtocol.self]
        let completed = expectation(description: "synthetic request completed")
        var outcome: ReleaseRequestOutcome?
        let fallbackURL = fallbackPath.flatMap { URL(string: "aitm-update-test://fixture\($0)") }
        let request = ReleaseRequest(testURL: URL(string: "aitm-update-test://fixture\(path)")!, fallbackURL: fallbackURL, configuration: config) { result in
            outcome = result
            completed.fulfill()
        }
        try request.start()
        wait(for: [completed], timeout: 5)
        return try XCTUnwrap(outcome)
    }

    func testConfigurationKeepsSystemProxyAndDelegatesProxyChallenges() {
        let configuration = URLSessionConfiguration.ephemeral
        XCTAssertNil(configuration.connectionProxyDictionary)
        let isolated = ReleaseRequest.isolatedConfiguration(configuration)
        XCTAssertNil(isolated.connectionProxyDictionary)
        XCTAssertNil(isolated.urlCredentialStorage)
        XCTAssertNil(isolated.httpCookieStorage)
        XCTAssertNil(isolated.urlCache)
        XCTAssertFalse(isolated.httpShouldSetCookies)
        XCTAssertEqual(isolated.timeoutIntervalForRequest, 12)
        XCTAssertEqual(isolated.timeoutIntervalForResource, 15)
        XCTAssertEqual(ReleaseRequest.challengeDisposition(NSURLAuthenticationMethodServerTrust, isProxy: false), .performDefaultHandling)
        XCTAssertEqual(ReleaseRequest.challengeDisposition(NSURLAuthenticationMethodHTTPBasic, isProxy: false), .cancelAuthenticationChallenge)
        XCTAssertEqual(ReleaseRequest.challengeDisposition(NSURLAuthenticationMethodHTTPBasic, isProxy: true), .performDefaultHandling)
        XCTAssertEqual(ReleaseRequest.challengeDisposition(NSURLAuthenticationMethodNTLM, isProxy: true), .performDefaultHandling)
        let proxySpace = URLProtectionSpace(proxyHost: "fixture", port: 8080, type: NSURLProtectionSpaceHTTPProxy,
                                            realm: nil, authenticationMethod: NSURLAuthenticationMethodHTTPBasic)
        XCTAssertTrue(proxySpace.isProxy())
        XCTAssertEqual(ReleaseRequest.challengeDisposition(proxySpace.authenticationMethod, isProxy: proxySpace.isProxy()), .performDefaultHandling)
    }

    func testSuccessUsesSyntheticTransportWithoutSensitiveHeaders() throws {
        guard case .success(let data) = try run("/ok") else { return XCTFail("Expected a synthetic success.") }
        XCTAssertEqual(data, Data("[]".utf8))
        let snapshot = SyntheticReleaseURLProtocol.snapshot()
        XCTAssertEqual(snapshot.paths, ["/ok"])
        XCTAssertFalse(snapshot.sensitiveHeaders)
    }

    func testRateLimitPreservesHeadersAndAccessDeniedIsFailure() throws {
        guard case .httpFailure(let response) = try run("/rate-limit") else { return XCTFail("Expected a synthetic 403.") }
        XCTAssertEqual(response.status, 403)
        XCTAssertEqual(response.retryAfter, "7200")
        XCTAssertEqual(response.remaining, "0")
        XCTAssertEqual(response.reset, "7200")
        guard case .transportFailure = try run("/denied") else { return XCTFail("Expected synthetic access failure.") }
        guard case .transportFailure = try run("/timeout") else { return XCTFail("Expected synthetic timeout.") }
    }

    func testDeclaredAndStreamedBodiesOverOneMegabyteAreRejected() throws {
        guard case .oversized = try run("/declared-oversized") else { return XCTFail("Expected declared body to be rejected.") }
        guard case .oversized = try run("/stream-oversized") else { return XCTFail("Expected streamed body to be rejected.") }
    }

    func testRedirectIsRejectedBeforeSecondRequest() throws {
        guard case .httpFailure(let response) = try run("/redirect") else { return XCTFail("Expected redirect rejection.") }
        XCTAssertEqual(response.status, 302)
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/redirect"])
    }

    func testCancellationFinishesAnInFlightSyntheticRequest() throws {
        SyntheticReleaseURLProtocol.reset()
        defer { SyntheticReleaseURLProtocol.reset() }
        let started = expectation(description: "synthetic protocol started")
        let completed = expectation(description: "cancel completed")
        SyntheticReleaseURLProtocol.observeStart { if $0 == "/hold" { started.fulfill() } }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SyntheticReleaseURLProtocol.self]
        var outcome: ReleaseRequestOutcome?
        let request = ReleaseRequest(testURL: URL(string: "aitm-update-test://fixture/hold")!, configuration: configuration) {
            outcome = $0
            completed.fulfill()
        }
        try request.start()
        wait(for: [started], timeout: 5)
        request.cancel()
        wait(for: [completed], timeout: 5)
        guard case .cancelled = try XCTUnwrap(outcome) else { return XCTFail("Expected a cancelled request.") }
    }

    func testProductionEndpointsAreFixed() {
        XCTAssertEqual(ReleaseRequest.pointerEndpoint.absoluteString,
                       "https://raw.githubusercontent.com/trueakaru-stack/ai-task-monitor/main/updates/macos.json")
        XCTAssertEqual(ReleaseRequest.apiEndpoint.absoluteString,
                       "https://api.github.com/repos/trueakaru-stack/ai-task-monitor/releases?per_page=100")
    }

    func testFixtureRejectsUnsafeRootsAndPrefixes() {
        let untrusted = ["CI": "true", "GITHUB_ACTIONS": "true", "RUNNER_ENVIRONMENT": "github-hosted",
                         "RUNNER_OS": "macOS", "AITM_SYNTHETIC_TEST_ROOT": "/tmp/untrusted", "TMPDIR": "/tmp/untrusted"]
        XCTAssertThrowsError(try makeReleaseFixtureDirectory(prefix: "release-", environment: untrusted))
        XCTAssertThrowsError(try makeReleaseFixtureDirectory(prefix: "../escape", environment: [:]))
        XCTAssertThrowsError(try makeReleaseFixtureDirectory(prefix: "release-", environment: ["GITHUB_ACTIONS": "true"]))
    }

    func testPointerSuccessDoesNotContactFallback() throws {
        guard case .success(let data) = try run("/available", fallbackPath: "/service") else { return XCTFail("Expected pointer success.") }
        let update = try XCTUnwrap(ReleaseSelector.inspect(data: data, currentVersion: "0.3.16").update)
        XCTAssertEqual(update.version, "9.0.0")
        XCTAssertEqual(update.url.absoluteString, "https://github.com/trueakaru-stack/ai-task-monitor/releases/download/v9.0.0/app.dmg")
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/available"])
        XCTAssertFalse(SyntheticReleaseURLProtocol.snapshot().sensitiveHeaders)
    }

    func testTransportAndOrdinaryHTTPFailuresTryFallbackOnce() throws {
        for primary in ["/denied", "/timeout", "/missing", "/service"] {
            guard case .success(let data) = try run(primary, fallbackPath: "/available") else {
                return XCTFail("Expected fallback success for \(primary).")
            }
            XCTAssertEqual(ReleaseSelector.inspect(data: data, currentVersion: "0.3.16").update?.version, "9.0.0")
            let snapshot = SyntheticReleaseURLProtocol.snapshot()
            XCTAssertEqual(snapshot.paths, [primary, "/available"])
            XCTAssertFalse(snapshot.sensitiveHeaders)
        }
        guard case .httpFailure(let response) = try run("/missing", fallbackPath: "/service") else {
            return XCTFail("Expected the fallback's HTTP failure.")
        }
        XCTAssertEqual(response.status, 503)
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/missing", "/service"])
        guard case .httpFailure(let limited) = try run("/missing", fallbackPath: "/rate-limit") else {
            return XCTFail("Expected the fallback's rate-limit response.")
        }
        XCTAssertEqual(limited.status, 403)
        XCTAssertEqual(limited.retryAfter, "7200")
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/missing", "/rate-limit"])
    }

    func testRateLimitsRetryHintsRedirectsAndOversizedBodiesDoNotBypassProtection() throws {
        for path in ["/rate-limit", "/rate-429", "/retry-later"] {
            guard case .httpFailure(let response) = try run(path, fallbackPath: "/ok") else {
                return XCTFail("Expected the original HTTP failure for \(path).")
            }
            XCTAssertEqual(response.retryAfter, "7200")
            XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, [path])
        }
        guard case .httpFailure(let exhausted) = try run("/empty-budget", fallbackPath: "/ok") else {
            return XCTFail("Expected the exhausted-budget response.")
        }
        XCTAssertEqual(exhausted.remaining, "000")
        XCTAssertEqual(exhausted.reset, "259200")
        XCTAssertEqual(exhausted.serverDate, "Thu, 01 Jan 1970 00:00:00 GMT")
        XCTAssertGreaterThanOrEqual(ReleaseRetryHeaders.minimumDelay(for: exhausted, now: Date(timeIntervalSince1970: 500_000)), 259_200)
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/empty-budget"])
        guard case .httpFailure(let oversizedHeader) = try run("/large-header", fallbackPath: "/ok") else {
            return XCTFail("Expected the oversized-header response.")
        }
        XCTAssertTrue(oversizedHeader.oversizedHeader)
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/large-header"])
        guard case .httpFailure(let redirect) = try run("/redirect", fallbackPath: "/ok") else {
            return XCTFail("Expected redirect rejection.")
        }
        XCTAssertEqual(redirect.status, 302)
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/redirect"])
        for path in ["/declared-oversized", "/stream-oversized"] {
            guard case .oversized = try run(path, fallbackPath: "/ok") else { return XCTFail("Expected oversized rejection.") }
            XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, [path])
        }
        guard case .oversized = try run("/missing", fallbackPath: "/stream-oversized") else { return XCTFail("Expected oversized fallback rejection.") }
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/missing", "/stream-oversized"])
        guard case .httpFailure(let fallbackRedirect) = try run("/missing", fallbackPath: "/redirect") else {
            return XCTFail("Expected fallback redirect rejection.")
        }
        XCTAssertEqual(fallbackRedirect.status, 302)
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/missing", "/redirect"])
    }

    func testInvalidPointerAndUntrustedFallbackCannotOfferAnUpdate() throws {
        guard case .success(let malformed) = try run("/bad-body", fallbackPath: "/ok") else { return XCTFail("Expected pointer response.") }
        XCTAssertFalse(ReleaseSelector.inspect(data: malformed, currentVersion: "0.3.16").valid)
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/bad-body"])
        guard case .success(let untrusted) = try run("/missing", fallbackPath: "/untrusted") else { return XCTFail("Expected fallback response.") }
        XCTAssertNil(ReleaseSelector.inspect(data: untrusted, currentVersion: "0.3.16").update)
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/missing", "/untrusted"])
    }

    @MainActor func testExhaustedHTTPResponsePersistsThroughCoordinatorAndRestart() throws {
        SyntheticReleaseURLProtocol.reset()
        defer { SyntheticReleaseURLProtocol.reset() }
        let suite = "AITaskMonitor.synthetic-http-schedule." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let directory = try makeReleaseFixtureDirectory(prefix: "release-http-retry-")
        defer { try? FileManager.default.removeItem(at: directory) }
        let time = SyntheticUpdaterClock()
        let schedule = ReleaseRetrySchedule(defaults: defaults, clock: time.clock,
                                            fileStore: ReleaseScheduleFileStore(directory: directory))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SyntheticReleaseURLProtocol.self]
        let started = expectation(description: "synthetic exhausted response requested")
        SyntheticReleaseURLProtocol.observeStart { if $0 == "/empty-budget" { started.fulfill() } }
        var delivered: [AvailableUpdate] = []
        let coordinator = ReleaseUpdateCoordinator(schedule: schedule, makeRequest: { completion in
            ReleaseRequest(testURL: URL(string: "aitm-update-test://fixture/empty-budget")!,
                           fallbackURL: URL(string: "aitm-update-test://fixture/available")!,
                           configuration: configuration, completion: completion)
        }, executeStorage: { $0() }, executeParser: { $0() }, currentVersion: "0.3.17") { update in
            if let update { delivered.append(update) }
        }
        defer { coordinator.stop() }
        coordinator.check()
        wait(for: [started], timeout: 5)
        let deadline = Date().addingTimeInterval(5)
        while schedule.delay < 259_200 && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        XCTAssertGreaterThanOrEqual(schedule.delay, 259_200)
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/empty-budget"])
        XCTAssertTrue(delivered.isEmpty)

        time.advance(3_600)
        let restarted = ReleaseRetrySchedule(defaults: defaults, clock: time.clock,
                                             fileStore: ReleaseScheduleFileStore(directory: directory))
        XCTAssertFalse(restarted.beginIfDue())
        XCTAssertGreaterThanOrEqual(restarted.delay, 255_600)
    }

    func testCancellationAlsoStopsAnInFlightFallback() throws {
        SyntheticReleaseURLProtocol.reset()
        defer { SyntheticReleaseURLProtocol.reset() }
        let started = expectation(description: "fallback started")
        let completed = expectation(description: "fallback cancelled")
        SyntheticReleaseURLProtocol.observeStart { if $0 == "/hold" { started.fulfill() } }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SyntheticReleaseURLProtocol.self]
        var outcome: ReleaseRequestOutcome?
        let request = ReleaseRequest(testURL: URL(string: "aitm-update-test://fixture/timeout")!,
                                     fallbackURL: URL(string: "aitm-update-test://fixture/hold")!,
                                     configuration: configuration) {
            outcome = $0
            completed.fulfill()
        }
        try request.start()
        wait(for: [started], timeout: 5)
        request.cancel()
        wait(for: [completed], timeout: 5)
        guard case .cancelled = try XCTUnwrap(outcome) else { return XCTFail("Expected cancellation.") }
        XCTAssertEqual(SyntheticReleaseURLProtocol.snapshot().paths, ["/timeout", "/hold"])
    }
}
