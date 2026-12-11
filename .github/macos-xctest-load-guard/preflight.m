// Compiled and linked only into the hosted synthetic-test build.
// A constructor runs during image loading, before XCTest can invoke test methods.
#import <Foundation/Foundation.h>
#import <errno.h>
#import <fcntl.h>
#import <limits.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <sys/stat.h>
#import <unistd.h>

static void refuse(void) {
    static const char message[] = "AITM_XCTEST_PREFLIGHT_REFUSED\n";
    (void)write(STDERR_FILENO, message, sizeof(message) - 1);
    _exit(73);
}

static int has_value(const char *key, const char *value) {
    const char *actual = getenv(key);
    return actual && strcmp(actual, value) == 0;
}

static int random_component(const char *value, const char *prefix) {
    size_t prefix_len = strlen(prefix);
    if (strncmp(value, prefix, prefix_len) || strlen(value + prefix_len) != 8) return 0;
    for (const unsigned char *p = (const unsigned char *)value + prefix_len; *p; ++p) {
        if (!((*p >= '0' && *p <= '9') || (*p >= 'A' && *p <= 'Z') ||
              (*p >= 'a' && *p <= 'z'))) return 0;
    }
    return 1;
}

__attribute__((constructor, used, visibility("default")))
void aitm_xctest_preflight(void) {
    @autoreleasepool {
        if (!has_value("CI", "true") || !has_value("GITHUB_ACTIONS", "true") ||
            !has_value("RUNNER_ENVIRONMENT", "github-hosted") ||
            !has_value("RUNNER_OS", "macOS") ||
            !has_value("AITM_MACOS_TEST_SANDBOX", "1") ||
            !has_value("AITM_SYNTHETIC_REQUIRED", "1") ||
            getenv("HOME") || getenv("CODEX_HOME")) refuse();

        const char *root = getenv("AITM_SYNTHETIC_TEST_ROOT");
        const char *tmp = getenv("TMPDIR");
        const char *denied = getenv("AITM_CI_DENIED_FILE");
        const char *suffix = getenv("DIRHELPER_USER_DIR_SUFFIX");
        if (!root || !tmp || !denied || !suffix || !*suffix || strcmp(root, tmp)) refuse();

        char runner_temp[PATH_MAX], marker_prefix[PATH_MAX];
        if (!realpath("/Users/runner/work/_temp", runner_temp)) refuse();
        int marker_length = snprintf(marker_prefix, sizeof(marker_prefix), "%s/aitm-profile-deny.", runner_temp);
        if (marker_length < 0 || marker_length >= (int)sizeof(marker_prefix) ||
            !random_component(denied, marker_prefix)) refuse();
        struct stat marker;
        if (lstat(denied, &marker) != 0 || !S_ISREG(marker.st_mode) ||
            marker.st_uid != geteuid() || marker.st_nlink != 1 || (marker.st_mode & 0777) != 0600) refuse();
        int probe = open(denied, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
        if (probe >= 0) { close(probe); refuse(); }
        if (errno != EACCES && errno != EPERM) refuse();
        probe = open(denied, O_WRONLY | O_CLOEXEC | O_NOFOLLOW);
        if (probe >= 0) { close(probe); refuse(); }
        if (errno != EACCES && errno != EPERM) refuse();

        struct stat before, descriptor, after;
        if (lstat(root, &before) != 0 || !S_ISDIR(before.st_mode) || before.st_uid != geteuid() ||
            (before.st_mode & 0777) != 0700) refuse();
        int root_fd = open(root, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
        if (root_fd < 0 || fstat(root_fd, &descriptor) != 0 ||
            descriptor.st_dev != before.st_dev || descriptor.st_ino != before.st_ino) refuse();

        char resolved[PATH_MAX];
        if (!realpath(root, resolved) || strcmp(root, resolved)) refuse();
        NSString *path = [NSString stringWithUTF8String:resolved];
        NSString *container = [path stringByDeletingLastPathComponent];
        NSString *runnerTemp = [NSString stringWithUTF8String:runner_temp];
        if (![path.lastPathComponent isEqualToString:@"temp"] ||
            !random_component([container.lastPathComponent UTF8String], "aitm-card-tests.") ||
            ![[container stringByDeletingLastPathComponent] isEqualToString:runnerTemp]) refuse();
        struct stat parent;
        if (lstat([container fileSystemRepresentation], &parent) != 0 || !S_ISDIR(parent.st_mode) ||
            parent.st_uid != geteuid() || (parent.st_mode & 0777) != 0700) refuse();

        NSString *foundation = [[[[[NSFileManager defaultManager] temporaryDirectory] path]
                                    stringByResolvingSymlinksInPath] stringByStandardizingPath];
        NSString *nsTemp = [[NSTemporaryDirectory() stringByResolvingSymlinksInPath] stringByStandardizingPath];
        if (![foundation isEqualToString:path] || ![nsTemp isEqualToString:path]) refuse();
        if (lstat(root, &after) != 0 || after.st_dev != before.st_dev ||
            after.st_ino != before.st_ino || after.st_uid != before.st_uid ||
            !S_ISDIR(after.st_mode)) refuse();
        close(root_fd);

        static const char message[] = "AITM_XCTEST_PREFLIGHT_OK\n";
        (void)write(STDERR_FILENO, message, sizeof(message) - 1);
    }
}
