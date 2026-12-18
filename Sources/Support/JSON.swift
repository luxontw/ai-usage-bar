// JSON helpers.

import Foundation

func number(_ value: Any?) -> Double? {
    if let value = value as? NSNumber { return value.doubleValue }
    if let value = value as? String { return Double(value) }
    return nil
}

func jsonRPCID(_ value: Any?) -> Int? {
    if let value = value as? NSNumber { return value.intValue }
    if let value = value as? String { return Int(value) }
    return nil
}

func parseISODate(_ text: String) -> Date? {
    // Drop fractional seconds (Claude sends microseconds, which ISO8601DateFormatter rejects).
    let cleaned = text.replacingOccurrences(of: "\\.[0-9]+", with: "", options: .regularExpression)
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.date(from: cleaned)
}

func findValue(forKey key: String, in object: Any) -> Any? {
    if let dictionary = object as? [String: Any] {
        if let value = dictionary[key], !(value is NSNull) { return value }
        for (_, value) in dictionary {
            if let found = findValue(forKey: key, in: value) { return found }
        }
    } else if let array = object as? [Any] {
        for value in array {
            if let found = findValue(forKey: key, in: value) { return found }
        }
    }
    return nil
}
