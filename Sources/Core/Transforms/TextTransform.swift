import Foundation

/// Quick fixes for a text clip, offered in its menu. Each one is pure: text in, text out.
enum TextTransform: String, CaseIterable, Identifiable {
    case trimWhitespace, joinLines, uppercase, lowercase, titleCase, formatJSON, removeTracking

    var id: String { rawValue }

    var title: String {
        switch self {
        case .trimWhitespace: "Trim Whitespace"
        case .joinLines: "Join Lines"
        case .uppercase: "UPPERCASE"
        case .lowercase: "lowercase"
        case .titleCase: "Title Case"
        case .formatJSON: "Format JSON"
        case .removeTracking: "Remove Link Tracking"
        }
    }

    /// The transformed text, or nil when this transform doesn't apply or changes nothing.
    func apply(_ text: String) -> String? {
        let result: String?
        switch self {
        case .trimWhitespace:
            result = text.split(separator: "\n", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        case .joinLines:
            result = text.split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        case .uppercase: result = text.uppercased()
        case .lowercase: result = text.lowercased()
        case .titleCase: result = text.capitalized
        case .formatJSON: result = Self.prettyJSON(text)
        case .removeTracking: result = Self.removingTracking(from: text)
        }
        guard let result, result != text, !result.isEmpty else { return nil }
        return result
    }

    private static func prettyJSON(_ text: String) -> String? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              object is [Any] || object is [String: Any],
              let pretty = try? JSONSerialization.data(withJSONObject: object,
                                                       options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        else { return nil }
        return String(decoding: pretty, as: UTF8.self)
    }

    /// Query parameters that only identify where a click came from.
    static let trackingParameters: Set<String> = [
        "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "mc_cid", "mc_eid", "igshid",
        "yclid", "twclid", "_hsenc", "_hsmi", "mkt_tok", "oly_anon_id", "oly_enc_id", "si", "ref_src",
    ]

    /// Removes tracking parameters from every http(s) link in the text.
    private static func removingTracking(from text: String) -> String? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        var result = text
        let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
        for match in matches.reversed() {
            guard let range = Range(match.range, in: text),
                  var parts = URLComponents(string: String(text[range])),
                  ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
                  let items = parts.queryItems else { continue }
            let kept = items.filter { item in
                let name = item.name.lowercased()
                return !name.hasPrefix("utm_") && !trackingParameters.contains(name)
            }
            guard kept.count != items.count else { continue }
            parts.queryItems = kept.isEmpty ? nil : kept
            if let cleaned = parts.string { result.replaceSubrange(range, with: cleaned) }
        }
        return result
    }
}
