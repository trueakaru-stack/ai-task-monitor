import Darwin
import Foundation

private enum FixtureError: Error { case badArguments, unexpectedState, timeout, childFailure }

private func verifiedFixtureBase() throws -> URL {
    let environment = ProcessInfo.processInfo.environment
    let base: URL
    if let configured = environment["AITM_SYNTHETIC_TEST_ROOT"] {
        guard environment["CI"] == "true", environment["GITHUB_ACTIONS"] == "true",
              environment["RUNNER_ENVIRONMENT"] == "github-hosted", environment["RUNNER_OS"] == "macOS",
              environment["HOME"] == nil, environment["CODEX_HOME"] == nil,
              let temporary = environment["TMPDIR"] else { throw CocoaError(.fileWriteNoPermission) }
        let supplied = URL(fileURLWithPath: configured, isDirectory: true).standardizedFileURL
        let tempURL = URL(fileURLWithPath: temporary, isDirectory: true).standardizedFileURL
        let runnerTemp = URL(fileURLWithPath: "/Users/runner/work/_temp", isDirectory: true)
            .resolvingSymlinksInPath().standardizedFileURL
        let taskRoot = supplied.deletingLastPathComponent()
        let permittedName = taskRoot.lastPathComponent.range(
            of: #"^aitm-(?:card-tests|updater-audit)\.[A-Za-z0-9]{8}$"#, options: .regularExpression
        ) != nil
        guard configured == supplied.path, tempURL == supplied,
              supplied.lastPathComponent == "temp", permittedName,
              taskRoot.deletingLastPathComponent() == runnerTemp else { throw CocoaError(.fileWriteNoPermission) }
        let resolved = supplied.resolvingSymlinksInPath().standardizedFileURL
        let values = try resolved.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        var information = stat()
        guard supplied == resolved, values.isDirectory == true, values.isSymbolicLink == false,
              resolved.path.withCString({ lstat($0, &information) }) == 0,
              information.st_uid == geteuid() else { throw CocoaError(.fileWriteNoPermission) }
        base = resolved
    } else {
        guard environment["CI"] != "true", environment["GITHUB_ACTIONS"] != "true", environment["AITM_SYNTHETIC_REQUIRED"] != "1",
              environment["AITM_MACOS_TEST_SANDBOX"] != "1" else { throw CocoaError(.fileWriteNoPermission) }
        base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
    }
    return base
}

private func makeLeaseFixtureRoot() throws -> URL {
    let base = try verifiedFixtureBase()
    let root = base.appendingPathComponent("aitm-release-lease-" + UUID().uuidString, isDirectory: true)
    guard root.deletingLastPathComponent().standardizedFileURL == base.standardizedFileURL else {
        throw CocoaError(.fileWriteNoPermission)
    }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                            attributes: [.posixPermissions: 0o700])
    return root
}

private struct FixtureAuthorization {
    let root: URL
    let token: String
}

private func createExclusiveFile(_ url: URL, content: String) throws {
    let descriptor = url.path.withCString { open($0, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC | O_NOFOLLOW, mode_t(0o600)) }
    guard descriptor >= 0 else { throw FixtureError.unexpectedState }
    let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    defer { try? handle.close() }
    try handle.write(contentsOf: Data(content.utf8))
}

private func authorizedChildRoot() throws -> URL {
    let environment = ProcessInfo.processInfo.environment
    guard let configured = environment["AITM_LEASE_FIXTURE_ROOT"],
          let token = environment["AITM_LEASE_FIXTURE_TOKEN"], UUID(uuidString: token) != nil else {
        throw FixtureError.badArguments
    }
    let root = URL(fileURLWithPath: configured, isDirectory: true).standardizedFileURL
    let base = try verifiedFixtureBase()
    let namePattern = #"^aitm-release-lease-[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$"#
    guard root.path == configured, root.deletingLastPathComponent() == base,
          root.lastPathComponent.range(of: namePattern, options: .regularExpression) != nil,
          root.resolvingSymlinksInPath().standardizedFileURL == root else { throw FixtureError.badArguments }
    var rootInfo = stat()
    guard root.path.withCString({ lstat($0, &rootInfo) }) == 0,
          (rootInfo.st_mode & S_IFMT) == S_IFDIR, rootInfo.st_uid == geteuid(),
          (rootInfo.st_mode & mode_t(0o077)) == 0 else { throw FixtureError.badArguments }
    let marker = root.appendingPathComponent(".lease-fixture-owner")
    let descriptor = marker.path.withCString { open($0, O_RDONLY | O_CLOEXEC | O_NOFOLLOW) }
    guard descriptor >= 0 else { throw FixtureError.badArguments }
    var markerInfo = stat()
    guard fstat(descriptor, &markerInfo) == 0, (markerInfo.st_mode & S_IFMT) == S_IFREG,
          markerInfo.st_uid == geteuid(), markerInfo.st_nlink == 1, markerInfo.st_size == 36 else {
        Darwin.close(descriptor); throw FixtureError.badArguments
    }
    let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    defer { try? handle.close() }
    guard let data = try handle.read(upToCount: 37), data == Data(token.utf8) else { throw FixtureError.badArguments }
    return root
}

private func validatedStateDirectory(_ path: String, root: URL) throws -> URL {
    let state = root.appendingPathComponent("state", isDirectory: true)
    guard path == state.path else { throw FixtureError.badArguments }
    var information = stat()
    if state.path.withCString({ lstat($0, &information) }) == 0 {
        guard (information.st_mode & S_IFMT) == S_IFDIR, information.st_uid == geteuid() else {
            throw FixtureError.badArguments
        }
    } else if errno != ENOENT { throw FixtureError.badArguments }
    return state
}

private func validatedHoldMarkers(_ ready: String, _ release: String, root: URL) throws -> (URL, URL) {
    for suffix in ["false", "true"] {
        let expectedReady = root.appendingPathComponent("ready-" + suffix)
        let expectedRelease = root.appendingPathComponent("release-" + suffix)
        if ready == expectedReady.path && release == expectedRelease.path {
            var information = stat()
            for path in [expectedReady.path, expectedRelease.path] {
                guard path.withCString({ lstat($0, &information) }) != 0, errno == ENOENT else { throw FixtureError.badArguments }
            }
            return (expectedReady, expectedRelease)
        }
    }
    throw FixtureError.badArguments
}

private func hold(_ directory: URL, ready: URL, release: URL) throws {
    guard let lease = try ReleaseScheduleFileStore(directory: directory).acquire() else { throw FixtureError.unexpectedState }
    try createExclusiveFile(ready, content: "ready")
    let until = Date(timeIntervalSinceNow: 10)
    while true {
        var information = stat()
        if release.path.withCString({ lstat($0, &information) }) == 0 {
            guard (information.st_mode & S_IFMT) == S_IFREG, information.st_uid == geteuid(),
                  information.st_nlink == 1 else { throw FixtureError.badArguments }
            break
        }
        guard errno == ENOENT else { throw FixtureError.badArguments }
        guard Date() < until else { throw FixtureError.timeout }
        usleep(10_000)
    }
    withExtendedLifetime(lease) { }
}

private func attempt(_ directory: URL, expected: String) throws {
    let lease = try ReleaseScheduleFileStore(directory: directory).acquire()
    guard (expected == "busy" && lease == nil) || (expected == "free" && lease != nil) else {
        throw FixtureError.unexpectedState
    }
    withExtendedLifetime(lease) { }
}

private func child(_ arguments: [String], authorization: FixtureAuthorization?) throws -> Process {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
    process.arguments = arguments
    var environment = ProcessInfo.processInfo.environment
    environment.removeValue(forKey: "AITM_LEASE_FIXTURE_ROOT")
    environment.removeValue(forKey: "AITM_LEASE_FIXTURE_TOKEN")
    if let authorization {
        environment["AITM_LEASE_FIXTURE_ROOT"] = authorization.root.path
        environment["AITM_LEASE_FIXTURE_TOKEN"] = authorization.token
    }
    process.environment = environment
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    return process
}

private func waitUntilReady(_ process: Process, marker: URL) throws {
    let until = Date(timeIntervalSinceNow: 5)
    while !FileManager.default.fileExists(atPath: marker.path) {
        guard process.isRunning else { throw FixtureError.childFailure }
        guard Date() < until else { throw FixtureError.timeout }
        usleep(10_000)
    }
}

private func verify(_ directory: URL, expected: String, authorization: FixtureAuthorization) throws {
    let process = try child(["try", directory.path, expected], authorization: authorization)
    process.waitUntilExit()
    guard process.terminationReason == .exit, process.terminationStatus == 0 else { throw FixtureError.childFailure }
}

private func verifyRejected(_ arguments: [String], authorization: FixtureAuthorization?) throws {
    let process = try child(arguments, authorization: authorization)
    process.waitUntilExit()
    guard process.terminationReason == .exit, process.terminationStatus != 0 else { throw FixtureError.childFailure }
}

private func runSyntheticProcesses() throws {
    let root = try makeLeaseFixtureRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let directory = root.appendingPathComponent("state")
    let authorization = FixtureAuthorization(root: root, token: UUID().uuidString)
    try createExclusiveFile(root.appendingPathComponent(".lease-fixture-owner"), content: authorization.token)
    let foreignRoot = try makeLeaseFixtureRoot()
    defer { try? FileManager.default.removeItem(at: foreignRoot) }
    let foreignState = foreignRoot.appendingPathComponent("state")
    let readyProbe = root.appendingPathComponent("ready-false")
    let releaseProbe = root.appendingPathComponent("release-false")
    try verifyRejected(["hold", directory.path, readyProbe.path, releaseProbe.path], authorization: nil)
    try verifyRejected(["try", directory.path, "free"],
                       authorization: FixtureAuthorization(root: root, token: UUID().uuidString))
    try verifyRejected(["try", foreignState.path, "free"],
                       authorization: FixtureAuthorization(root: foreignRoot, token: UUID().uuidString))
    try verifyRejected(["try", foreignState.path, "free"], authorization: authorization)
    try verifyRejected(["try", root.path + "/../" + foreignRoot.lastPathComponent + "/state", "free"], authorization: authorization)
    try verifyRejected(["hold", foreignState.path, readyProbe.path, releaseProbe.path], authorization: authorization)
    try verifyRejected(["hold", directory.path, foreignRoot.appendingPathComponent("ready-false").path, releaseProbe.path], authorization: authorization)
    guard !FileManager.default.fileExists(atPath: directory.path),
          !FileManager.default.fileExists(atPath: foreignState.path),
          !FileManager.default.fileExists(atPath: foreignRoot.appendingPathComponent("ready-false").path),
          !FileManager.default.fileExists(atPath: readyProbe.path),
          !FileManager.default.fileExists(atPath: releaseProbe.path) else { throw FixtureError.unexpectedState }
    let linked = foreignRoot.path.withCString { target in directory.path.withCString { link in symlink(target, link) } }
    guard linked == 0 else { throw FixtureError.unexpectedState }
    try verifyRejected(["try", directory.path, "free"], authorization: authorization)
    guard directory.path.withCString({ unlink($0) }) == 0,
          !FileManager.default.fileExists(atPath: foreignState.path) else { throw FixtureError.unexpectedState }

    for forceStop in [false, true] {
        let ready = root.appendingPathComponent("ready-\(forceStop)")
        let release = root.appendingPathComponent("release-\(forceStop)")
        let holder = try child(["hold", directory.path, ready.path, release.path], authorization: authorization)
        defer { if holder.isRunning { holder.terminate(); holder.waitUntilExit() } }
        try waitUntilReady(holder, marker: ready)
        try verify(directory, expected: "busy", authorization: authorization)
        if forceStop { holder.terminate() }
        else { try createExclusiveFile(release, content: "release") }
        holder.waitUntilExit()
        if !forceStop && holder.terminationStatus != 0 { throw FixtureError.childFailure }
        try verify(directory, expected: "free", authorization: authorization)
    }
    print("synthetic cross-process lease, process-exit release, and child path guards: passed")
}

do {
    let args = CommandLine.arguments
    if args.count == 1 { try runSyntheticProcesses() }
    else if args.count == 5 && args[1] == "hold" {
        let root = try authorizedChildRoot()
        let directory = try validatedStateDirectory(args[2], root: root)
        let (ready, release) = try validatedHoldMarkers(args[3], args[4], root: root)
        try hold(directory, ready: ready, release: release)
    } else if args.count == 4 && args[1] == "try" {
        let root = try authorizedChildRoot()
        let directory = try validatedStateDirectory(args[2], root: root)
        guard args[3] == "busy" || args[3] == "free" else { throw FixtureError.badArguments }
        try attempt(directory, expected: args[3])
    } else { throw FixtureError.badArguments }
} catch {
    fputs("synthetic release lease fixture failed: \(error)\n", stderr)
    exit(1)
}
