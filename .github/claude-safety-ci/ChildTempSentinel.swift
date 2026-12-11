import Darwin
import Foundation

let env = ProcessInfo.processInfo.environment
guard env["AITM_MACOS_TEST_SANDBOX"] == "1", env["GITHUB_ACTIONS"] == "true",
      env["RUNNER_ENVIRONMENT"] == "github-hosted", env["RUNNER_OS"] == "macOS",
      env["HOME"] == nil, env["CODEX_HOME"] == nil,
      let root = env["AITM_SYNTHETIC_TEST_ROOT"], let denied = env["AITM_CI_DENIED_FILE"],
      let home = env["CFFIXED_USER_HOME"], env["TMPDIR"] == root,
      env["AITM_CLAUDE_SOCKET_TEST_ROOT"] == root else { exit(1) }
let expected = URL(fileURLWithPath: root, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
let actual = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
let temporary = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    .resolvingSymlinksInPath().standardizedFileURL
let childHome = URL(fileURLWithPath: home, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
guard expected.path == root, actual == expected, temporary == expected,
      childHome.deletingLastPathComponent() == expected else { exit(2) }
let deniedURL = URL(fileURLWithPath: denied).standardizedFileURL
let runnerTemp = URL(fileURLWithPath: "/Users/runner/work/_temp", isDirectory: true)
    .resolvingSymlinksInPath().standardizedFileURL
var deniedInfo = stat()
guard deniedURL.path == denied, deniedURL.deletingLastPathComponent() == runnerTemp,
      deniedURL.lastPathComponent.range(of: #"^aitm-profile-deny\.[A-Za-z0-9]{8}$"#,
                                        options: .regularExpression) != nil,
      denied.withCString({ lstat($0, &deniedInfo) }) == 0,
      (deniedInfo.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
      deniedInfo.st_uid == geteuid(), deniedInfo.st_nlink == 1,
      (deniedInfo.st_mode & mode_t(0o777)) == mode_t(0o600) else { exit(5) }
for mode in [O_RDONLY, O_WRONLY] {
    let fd = denied.withCString { open($0, mode | O_NOFOLLOW | O_CLOEXEC) }
    if fd >= 0 { close(fd); exit(3) }
    guard errno == EACCES || errno == EPERM else { exit(4) }
}
exit(0)
