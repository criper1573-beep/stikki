import Foundation

public struct SVGBox: Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public func contains(_ other: SVGBox) -> Bool {
        other.x >= x - 0.01 && other.y >= y - 0.01
            && other.x + other.width <= x + width + 0.01
            && other.y + other.height <= y + height + 0.01
    }
}

/// Fits an SVG into the sticker frame. A fixed `width`/`height` of 512 makes the
/// document taller than the window, and AppKit then shows the bottom of it.
public enum SVGFrame {
    public static let paddingFraction = 0.08

    public static func fitted(_ source: String, paddingFraction: Double = SVGFrame.paddingFraction) -> String {
        guard let tagRange = openingTagRange(in: source) else { return source }
        let tag = String(source[tagRange])
        let box = viewBox(in: tag) ?? pixelBox(in: tag) ?? SVGBox(x: 0, y: 0, width: 512, height: 512)
        let pad = max(0, paddingFraction)
        let expanded = SVGBox(
            x: box.x - box.width * pad,
            y: box.y - box.height * pad,
            width: box.width * (1 + pad * 2),
            height: box.height * (1 + pad * 2)
        )
        var next = tag
        next = setAttribute(next, name: "viewBox", value: format(expanded))
        next = setAttribute(next, name: "preserveAspectRatio", value: "xMidYMid meet")
        next = removeAttribute(next, name: "width")
        next = removeAttribute(next, name: "height")
        next = applyCrisp(next, original: tag)
        var result = source
        result.replaceSubrange(tagRange, with: next)
        return result
    }

    /// Pixel packs mark the root with `shape-rendering="crispEdges"`. Keep that and
    /// tell WebKit not to smooth the scaled drawing.
    private static func applyCrisp(_ tag: String, original: String) -> String {
        let wants = original.range(of: "crispEdges", options: .caseInsensitive) != nil
            || original.range(of: "pixelated", options: .caseInsensitive) != nil
        guard wants else { return tag }
        var next = setAttribute(tag, name: "shape-rendering", value: "crispEdges")
        var style = attribute(next, name: "style") ?? ""
        if !style.contains("pixelated") {
            if !style.isEmpty, !style.hasSuffix(";") { style += ";" }
            style += "image-rendering:pixelated;image-rendering:crisp-edges;"
        }
        next = setAttribute(next, name: "style", value: style)
        return next
    }

    public static func viewBox(of source: String) -> SVGBox? {
        guard let tagRange = openingTagRange(in: source) else { return nil }
        return viewBox(in: String(source[tagRange]))
    }

    private static func openingTagRange(in source: String) -> Range<String.Index>? {
        guard let start = source.range(of: "<svg", options: [.caseInsensitive])?.lowerBound else { return nil }
        var index = start
        var quote: Character?
        while index < source.endIndex {
            let character = source[index]
            if let open = quote {
                if character == open { quote = nil }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if character == ">" {
                return start..<source.index(after: index)
            }
            index = source.index(after: index)
        }
        return nil
    }

    private static func viewBox(in tag: String) -> SVGBox? {
        guard let raw = attribute(tag, name: "viewBox") else { return nil }
        let parts = raw.split { $0 == " " || $0 == "," || $0 == "\n" || $0 == "\t" }.compactMap(Double.init)
        guard parts.count == 4, parts[2] > 0, parts[3] > 0 else { return nil }
        return SVGBox(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
    }

    private static func pixelBox(in tag: String) -> SVGBox? {
        guard let width = attribute(tag, name: "width").flatMap(Double.init),
              let height = attribute(tag, name: "height").flatMap(Double.init),
              width > 0, height > 0 else { return nil }
        return SVGBox(x: 0, y: 0, width: width, height: height)
    }

    private static func attribute(_ tag: String, name: String) -> String? {
        let pattern = "(?i)\\b\(NSRegularExpression.escapedPattern(for: name))\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)) else { return nil }
        for index in 1...3 {
            let range = match.range(at: index)
            if range.location != NSNotFound, let swift = Range(range, in: tag) {
                return String(tag[swift])
            }
        }
        return nil
    }

    private static func setAttribute(_ tag: String, name: String, value: String) -> String {
        let pattern = "(?i)\\b\(NSRegularExpression.escapedPattern(for: name))\\s*=\\s*(?:\"[^\"]*\"|'[^']*'|[^\\s>]+)"
        let replacement = "\(name)=\"\(value)\""
        if let regex = try? NSRegularExpression(pattern: pattern),
           regex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)) != nil {
            return regex.stringByReplacingMatches(
                in: tag,
                range: NSRange(tag.startIndex..., in: tag),
                withTemplate: replacement
            )
        }
        if tag.hasSuffix("/>") {
            return String(tag.dropLast(2)) + " \(replacement)/>"
        }
        if tag.hasSuffix(">") {
            return String(tag.dropLast()) + " \(replacement)>"
        }
        return tag
    }

    private static func removeAttribute(_ tag: String, name: String) -> String {
        let pattern = "(?i)\\s+\\b\(NSRegularExpression.escapedPattern(for: name))\\s*=\\s*(?:\"[^\"]*\"|'[^']*'|[^\\s>]+)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return tag }
        return regex.stringByReplacingMatches(in: tag, range: NSRange(tag.startIndex..., in: tag), withTemplate: "")
    }

    private static func format(_ box: SVGBox) -> String {
        [box.x, box.y, box.width, box.height].map { value in
            var text = String(format: "%.4f", value)
            while text.contains("."), text.hasSuffix("0") || text.hasSuffix(".") {
                text.removeLast()
            }
            return text
        }.joined(separator: " ")
    }
}
