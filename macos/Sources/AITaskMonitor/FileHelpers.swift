import Foundation

enum FileHelpers {
    private static let activitySecretPattern: NSRegularExpression? = try? NSRegularExpression(pattern:
        #"(?i)(?<![a-z0-9])(?:api[\s_-]*key|(?:(?:access|refresh|auth|session)[\s_-]*)?token|client[\s_-]*secret|secret(?:[\s_-]*key)?|password|passwd|authorization|credentials?|private[\s_-]*key|webhook[\s_-]*(?:url|secret))[\s]*["']?[\s]*(?::|=|\bis\b)|\b(?:bearer|basic)\s+[a-z0-9._~+/=-]{8,}|\b(?:sk-(?:proj-)?[a-z0-9_-]{12,}|gh[pousr]_[a-z0-9_]{12,}|github_pat_[a-z0-9_]{12,}|xox[baprs]-[a-z0-9-]{10,}|AIza[a-z0-9_-]{20,}|(?:AKIA|ASIA)[a-z0-9]{16})\b|-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----|\beyJ[a-z0-9_-]{8,}\.[a-z0-9_-]{8,}\.[a-z0-9_-]{8,}\b"#)

    static func tail(of url: URL, maximumBytes: Int) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let length = try handle.seekToEnd()
        let count = min(UInt64(maximumBytes), length)
        try handle.seek(toOffset: length - count)
        let data = try handle.read(upToCount: Int(count)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    static func jsonObject(_ line: Substring) -> [String: Any]? {
        guard let data = String(line).data(using: .utf8),
              let value = try? JSONSerialization.jsonObject(with: data),
              let object = value as? [String: Any] else { return nil }
        return object
    }

    static func normalized(_ value: String, limit: Int = 1_024) -> String {
        let compact = value.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard compact.count > limit else { return compact }
        return String(compact.prefix(max(1, limit - 1))) + "…"
    }

    // Activity labels can be shown on top of other applications. Reject
    // recognizable credentials instead of copying them into a card or cache.
    static func safeActivityLabel(_ value: String, limit: Int = 600) -> String? {
        guard value.utf16.count <= 4_096, let activitySecretPattern else { return nil }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        guard activitySecretPattern.firstMatch(in: value, range: range) == nil else { return nil }
        let clean = normalized(value, limit: limit)
        return clean.isEmpty ? nil : clean
    }

    // agent_reasoning can contain private reasoning after its bold heading.
    // Only an explicitly delimited heading is safe to use from that field.
    static func reasoningActivity(_ value: String, requiresHeading: Bool) -> String? {
        guard let first = value.split(whereSeparator: \.isNewline)
            .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }).first(where: { !$0.isEmpty }) else { return nil }
        let label: String
        if first.hasPrefix("**") {
            let remainder = first.dropFirst(2)
            guard let end = remainder.range(of: "**") else { return nil }
            label = String(remainder[..<end.lowerBound])
        } else {
            guard !requiresHeading else { return nil }
            label = first
        }
        return safeActivityLabel(label)
    }

    static func isoDate(_ value: Any?) -> Date? {
        guard let string = value as? String else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }
}

extension Dictionary where Key == String, Value == Any {
    func string(_ key: String) -> String { self[key] as? String ?? "" }
    func object(_ key: String) -> [String: Any]? { self[key] as? [String: Any] }
    func array(_ key: String) -> [[String: Any]] { self[key] as? [[String: Any]] ?? [] }
}
