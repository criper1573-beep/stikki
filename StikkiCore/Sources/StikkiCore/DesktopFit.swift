import Foundation

/// Finder's desktop icon size lives in `DesktopViewSettings` → `IconViewSettings`.
public enum FinderDesktop {
    public static let fallbackIconSize = 64.0
    public static let fallbackTextSize = 12.0

    public static func metrics(from settings: [String: Any]?) -> (iconSize: Double, textSize: Double) {
        let icon = settings?["IconViewSettings"] as? [String: Any]
        return (
            positive(icon?["iconSize"]) ?? fallbackIconSize,
            positive(icon?["textSize"]) ?? fallbackTextSize
        )
    }

    private static func positive(_ value: Any?) -> Double? {
        let number: Double?
        switch value {
        case let value as Double:
            number = value
        case let value as Int:
            number = Double(value)
        case let value as NSNumber:
            number = value.doubleValue
        default:
            number = nil
        }
        guard let number, number.isFinite, number > 0 else { return nil }
        return number
    }
}

/// Visible character equals the Finder icon. The SVG viewBox and the drawing's own margins are larger than the ink.
public enum DesktopFit {
    /// Measured share of a 512 viewBox that the dolls actually paint.
    public static let assumedContentFraction = 0.64

    public static func viewportSide(
        iconSize: Double,
        contentFraction: Double = assumedContentFraction,
        paddingFraction: Double = SVGFrame.paddingFraction
    ) -> Double {
        let fraction = contentFraction > 0.05 ? contentFraction : assumedContentFraction
        let pad = max(0, paddingFraction)
        let side = iconSize * (1 + pad * 2) / fraction
        guard side.isFinite, side > 0 else { return iconSize }
        return side
    }
}

/// AppKit coordinates: the label sits at the bottom, the character square above it.
public struct StickerChrome: Equatable {
    public var characterSide: Double
    public var gap: Double
    public var labelHeight: Double
    public var character: UnitRect
    public var label: UnitRect

    public var windowWidth: Double { characterSide }
    public var windowHeight: Double { characterSide + gap + labelHeight }

    public static func layout(characterSide: Double, textSize: Double, gap: Double = 2) -> StickerChrome {
        let labelHeight = max(14, textSize + 4)
        let label = UnitRect(x: 0, y: 0, width: characterSide, height: labelHeight)
        let character = UnitRect(x: 0, y: labelHeight + gap, width: characterSide, height: characterSide)
        return StickerChrome(
            characterSide: characterSide,
            gap: gap,
            labelHeight: labelHeight,
            character: character,
            label: label
        )
    }

    /// Resize around the current center so a sticker does not jump when the desktop icon size changes.
    public static func keepingCenter(_ frame: UnitRect, width: Double, height: Double) -> UnitRect {
        UnitRect(x: frame.midX - width / 2, y: frame.midY - height / 2, width: width, height: height)
    }
}

/// One-shot move of the old 180 default onto «Как на рабочем столе».
/// A later choice of 180 stays, because the flag is already set.
public enum DesktopSizeMigration {
    public static let legacySide = 180.0

    @discardableResult
    public static func apply(_ config: inout StikkiConfig) -> Bool {
        guard !config.didMigrateDesktopIconSize else { return false }
        config.defaultMatchDesktop = abs(config.defaultSide - legacySide) < 0.5
        for index in config.stickers.indices where abs(config.stickers[index].side - legacySide) < 0.5 {
            config.stickers[index].matchDesktop = true
        }
        config.didMigrateDesktopIconSize = true
        return true
    }
}

/// Bookmark, then the stored path, then the bundle-id lookup. A missing bookmark does not fail the launch.
public enum AppTarget {
    public static func resolve(bookmarkURL: URL?, path: String?, bundleURL: URL?, fileExists: (String) -> Bool) -> URL? {
        if let bookmarkURL, fileExists(bookmarkURL.path) { return bookmarkURL }
        if let path, !path.isEmpty {
            let url = URL(fileURLWithPath: path)
            if fileExists(url.path) { return url }
        }
        if let bundleURL, fileExists(bundleURL.path) { return bundleURL }
        return nil
    }
}

/// In-sticker bounce. The click path does not build a full-screen flight.
public enum OpenBounce {
    public static let duration = 0.25

    public static func plays(animationsEnabled: Bool, reduceMotion: Bool) -> Bool {
        animationsEnabled && !reduceMotion
    }
}

public enum ClickFeedback: Equatable {
    case bounce
    case still

    public static func choose(animationsEnabled: Bool, reduceMotion: Bool) -> ClickFeedback {
        OpenBounce.plays(animationsEnabled: animationsEnabled, reduceMotion: reduceMotion) ? .bounce : .still
    }
}
