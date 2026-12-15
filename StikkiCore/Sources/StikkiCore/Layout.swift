import Foundation

public struct UnitRect: Equatable {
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

    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }

    public func contains(_ rect: UnitRect, epsilon: Double = 0.5) -> Bool {
        rect.x >= x - epsilon
            && rect.y >= y - epsilon
            && rect.maxX <= maxX + epsilon
            && rect.maxY <= maxY + epsilon
    }

    public func contains(pointX: Double, pointY: Double, epsilon: Double = 0.5) -> Bool {
        pointX >= x - epsilon && pointX <= maxX + epsilon && pointY >= y - epsilon && pointY <= maxY + epsilon
    }
}

public struct ScreenSnapshot: Equatable {
    public var displayID: UInt32
    public var visibleFrame: UnitRect
    public var fullFrame: UnitRect
    public var isPrimary: Bool

    public init(displayID: UInt32, visibleFrame: UnitRect, fullFrame: UnitRect, isPrimary: Bool) {
        self.displayID = displayID
        self.visibleFrame = visibleFrame
        self.fullFrame = fullFrame
        self.isPrimary = isPrimary
    }
}

/// Center of a sticker as fractions of one display's `visibleFrame`, plus the window size.
/// The absolute origin is not stored: after sleep, macOS may move that display.
public struct SavedPlacement: Equatable, Codable {
    public var displayID: UInt32
    public var centerXFraction: Double
    public var centerYFraction: Double
    public var width: Double
    public var height: Double

    public init(displayID: UInt32, centerXFraction: Double, centerYFraction: Double, width: Double, height: Double) {
        self.displayID = displayID
        self.centerXFraction = centerXFraction
        self.centerYFraction = centerYFraction
        self.width = width
        self.height = height
    }
}

public enum LayoutMath {
    /// Pick the display under the sticker's center and remember the center as fractions of its visible frame.
    public static func capture(frame: UnitRect, screens: [ScreenSnapshot]) -> SavedPlacement {
        let width = sanitizedSize(frame.width)
        let height = sanitizedSize(frame.height)
        let centerX = frame.x + frame.width / 2
        let centerY = frame.y + frame.height / 2
        let screen = screenContaining(x: centerX, y: centerY, screens: screens) ?? screens.first { $0.isPrimary } ?? screens.first
        guard let screen, screen.visibleFrame.width > 1, screen.visibleFrame.height > 1 else {
            return SavedPlacement(displayID: screen?.displayID ?? 0, centerXFraction: 0.5, centerYFraction: 0.5, width: width, height: height)
        }
        let fx = (centerX - screen.visibleFrame.x) / screen.visibleFrame.width
        let fy = (centerY - screen.visibleFrame.y) / screen.visibleFrame.height
        return SavedPlacement(
            displayID: screen.displayID,
            centerXFraction: fx,
            centerYFraction: fy,
            width: width,
            height: height
        )
    }

    /// Place a saved sticker on the display with the same id.
    /// If that display is gone, the sticker goes to the primary display (or the first one left).
    /// The result is always inside that display's current `visibleFrame` when any screen exists.
    public static func restore(_ saved: SavedPlacement, screens: [ScreenSnapshot]) -> UnitRect {
        let width = sanitizedSize(saved.width)
        let height = sanitizedSize(saved.height)
        guard let screen = screens.first(where: { $0.displayID == saved.displayID })
            ?? screens.first(where: \.isPrimary)
            ?? screens.first
        else {
            return UnitRect(x: 0, y: 0, width: width, height: height)
        }
        let fx = min(1, max(0, saved.centerXFraction))
        let fy = min(1, max(0, saved.centerYFraction))
        let centerX = screen.visibleFrame.x + fx * screen.visibleFrame.width
        let centerY = screen.visibleFrame.y + fy * screen.visibleFrame.height
        let proposed = UnitRect(x: centerX - width / 2, y: centerY - height / 2, width: width, height: height)
        return fit(proposed, into: screen.visibleFrame)
    }

    public static func isInsideUnion(_ rect: UnitRect, screens: [ScreenSnapshot]) -> Bool {
        screens.contains { $0.visibleFrame.contains(rect) }
    }

    private static func sanitizedSize(_ value: Double) -> Double {
        guard value.isFinite else { return 160 }
        return min(800, max(48, value))
    }

    private static func screenContaining(x: Double, y: Double, screens: [ScreenSnapshot]) -> ScreenSnapshot? {
        screens.first { $0.visibleFrame.contains(pointX: x, pointY: y, epsilon: 0) }
    }

    private static func fit(_ rect: UnitRect, into bounds: UnitRect) -> UnitRect {
        let width = min(max(1, rect.width), max(1, bounds.width))
        let height = min(max(1, rect.height), max(1, bounds.height))
        var x = rect.x
        var y = rect.y
        if x < bounds.x { x = bounds.x }
        if y < bounds.y { y = bounds.y }
        if x + width > bounds.maxX { x = bounds.maxX - width }
        if y + height > bounds.maxY { y = bounds.maxY - height }
        return UnitRect(x: x, y: y, width: width, height: height)
    }
}

/// Desktop stickers sit in a grid from the top-right, like icons, and never collapse to 0×0.
public enum DesktopGrid {
    public static let standardSide: Double = 180
    public static let gap: Double = 16
    public static let margin: Double = 20
    /// Bottom corners stay clear for a desk-bot sized window.
    public static let cornerReserve: Double = 280

    public static func resolvedSide(_ side: Double) -> Double {
        guard side.isFinite, side >= 48, side <= 800 else { return standardSide }
        return side
    }

    public static func frame(side: Double, screen: UnitRect, occupied: [UnitRect], cornerReserve: Double = DesktopGrid.cornerReserve) -> UnitRect {
        let side = resolvedSide(side)
        let corners = reservedCorners(screen, reserve: cornerReserve)
        var column = 0
        var row = 0
        for _ in 0..<400 {
            let x = screen.maxX - margin - side - Double(column) * (side + gap)
            let y = screen.maxY - margin - side - Double(row) * (side + gap)
            if y < screen.y - 0.5 { break }
            if x < screen.x - 0.5 {
                column = 0
                row += 1
                continue
            }
            let candidate = UnitRect(x: x, y: y, width: side, height: side)
            let blocked = occupied.contains { intersects($0, candidate) } || corners.contains { intersects($0, candidate) }
            if !blocked, screen.contains(candidate, epsilon: 1) {
                return candidate
            }
            column += 1
        }
        return UnitRect(x: screen.maxX - margin - side, y: screen.maxY - margin - side, width: side, height: side)
    }

    private static func reservedCorners(_ screen: UnitRect, reserve: Double) -> [UnitRect] {
        let width = min(reserve, max(0, screen.width / 2))
        let height = min(reserve, max(0, screen.height / 2))
        guard width > 1, height > 1 else { return [] }
        return [
            UnitRect(x: screen.x, y: screen.y, width: width, height: height),
            UnitRect(x: screen.maxX - width, y: screen.y, width: width, height: height),
        ]
    }

    private static func intersects(_ a: UnitRect, _ b: UnitRect) -> Bool {
        a.x < b.maxX - 0.5 && b.x < a.maxX - 0.5 && a.y < b.maxY - 0.5 && b.y < a.maxY - 0.5
    }
}

/// Shared by the panel and the page so a sticker window cannot turn opaque by accident.
public enum StickerWindowStyle {
    public static let isOpaque = false
    public static let hasShadow = false
    public static let htmlBackground = "transparent"
    /// `!important` wins over a user-agent background on `html` and `body`.
    public static let pageBackgroundCSS = "background: transparent !important; background-color: transparent !important;"
    /// Pixel-art packs. `crisp-edges` is the fallback, `pixelated` wins where WebKit supports it.
    public static let crispImageCSS = "image-rendering: -webkit-optimize-contrast; image-rendering: crisp-edges; image-rendering: pixelated; shape-rendering: crispEdges;"
}

/// Where a sticker window sits. Peek raises it, then the window goes back to this choice.
/// The default is behind other windows, not `NSWindow.Level.normal` (0).
public enum StickerLayer: Equatable {
    case behindWindows
    case aboveWindows

    public static func resolve(stickersAboveWindows: Bool, stayOnTop: Bool, peekActive: Bool) -> StickerLayer {
        if peekActive || stickersAboveWindows || stayOnTop {
            return .aboveWindows
        }
        return .behindWindows
    }
}

/// Window level for a chat phrase. The phrase stays on the desktop: one step above
/// desktop icons, so it paints over its sticker and over the wallpaper, and strictly
/// below normal application windows. Peek, stay-on-top, and stickers-above-windows
/// raise the sticker only; the unused parameters keep that choice out of this level.
public enum SpeechBubbleLevel {
    public static func resolve(
        desktopIconLevel: Int,
        normalWindowLevel: Int = 0,
        stickersAboveWindows _: Bool = false,
        stayOnTop _: Bool = false,
        peekActive _: Bool = false
    ) -> Int {
        let aboveIcons = desktopIconLevel + 1
        if aboveIcons < normalWindowLevel {
            return aboveIcons
        }
        return normalWindowLevel - 1
    }
}

public enum FullScreenHeuristic {
    /// Menu bar and Dock both gone on a screen our app does not own.
    /// Also true when the user has hidden both bars, so the setting stays off unless they opt in.
    public static func isLikelyFullScreen(screen: ScreenSnapshot, ourAppIsFrontmost: Bool) -> Bool {
        if ourAppIsFrontmost { return false }
        guard screen.fullFrame.width > 400, screen.fullFrame.height > 400 else { return false }
        let widthGap = abs(screen.visibleFrame.width - screen.fullFrame.width)
        let heightGap = abs(screen.visibleFrame.height - screen.fullFrame.height)
        return widthGap < 2 && heightGap < 2
    }
}
