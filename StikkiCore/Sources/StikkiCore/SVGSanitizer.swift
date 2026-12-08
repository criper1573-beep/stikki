import Foundation

/// Strips active content from an SVG before it is assigned to `innerHTML`.
public enum SVGSanitizer {
    public static func sanitize(_ source: String) -> String {
        var text = source
        text = stripElements(text, name: "script")
        text = stripElements(text, name: "foreignObject")
        text = stripEventHandlers(text)
        text = stripReferences(text)
        return text
    }

    private static func stripElements(_ source: String, name: String) -> String {
        let pattern = "(?i)<\(name)\\b[^>]*/>|<\\s*\(name)\\b[^>]*>[\\s\\S]*?</\\s*\(name)\\s*>|<\\s*\(name)\\b[^>]*>"
        return replace(source, pattern: pattern, with: "")
    }

    private static func stripEventHandlers(_ source: String) -> String {
        let pattern = "(?i)\\s+on[a-z][a-z0-9]*\\s*=\\s*(?:\"[^\"]*\"|'[^']*'|[^\\s>]+)"
        return replace(source, pattern: pattern, with: "")
    }

    /// `href` and `xlink:href` may point at a local fragment or a `data:image` payload.
    private static func stripReferences(_ source: String) -> String {
        let pattern = "(?i)(\\s)((?:xlink:)?href)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return source }
        let ns = source as NSString
        let matches = regex.matches(in: source, range: NSRange(location: 0, length: ns.length))
        var result = source
        for match in matches.reversed() {
            let valueRange: NSRange
            if match.range(at: 3).location != NSNotFound {
                valueRange = match.range(at: 3)
            } else if match.range(at: 4).location != NSNotFound {
                valueRange = match.range(at: 4)
            } else {
                valueRange = match.range(at: 5)
            }
            let value = ns.substring(with: valueRange)
            if allowedReference(value) { continue }
            guard let range = Range(match.range, in: result) else { continue }
            result.replaceSubrange(range, with: "")
        }
        return result
    }

    private static func allowedReference(_ raw: String) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") {
            let rest = value.dropFirst()
            if rest.isEmpty { return false }
            if rest.contains(":") || rest.contains("/") || rest.contains("\\") || rest.contains(where: \.isWhitespace) {
                return false
            }
            return true
        }
        return value.lowercased().hasPrefix("data:image")
    }

    private static func replace(_ source: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return source }
        let range = NSRange(source.startIndex..., in: source)
        return regex.stringByReplacingMatches(in: source, range: range, withTemplate: template)
    }
}
