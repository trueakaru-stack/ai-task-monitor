import Foundation
enum FileHelpers {
    static var calls = 0
    static func isoDate(_ value: Any?) -> Date? {
        calls += 1
        guard let string = value as? String else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }
    static func jsonObject(_ line: Substring) -> [String: Any]? {
        guard let data = String(line).data(using: .utf8),
              let value = try? JSONSerialization.jsonObject(with: data),
              let object = value as? [String: Any] else { return nil }
        return object
    }
}
extension Dictionary where Key == String, Value == Any {
    func string(_ key: String) -> String { self[key] as? String ?? "" }
    func object(_ key: String) -> [String: Any]? { self[key] as? [String: Any] }
}
