import Foundation

/// Clock for sticker motion. A desktop-level panel is often reported occluded while it is
/// still on screen, so occlusion must not stop the pump or the per-sticker advance.
public struct FramePump: Equatable {
    public var framesPerSecond: Double
    public private(set) var ticks: Int
    private var last: Double

    public init(framesPerSecond: Double) {
        self.framesPerSecond = max(1, framesPerSecond)
        self.ticks = 0
        self.last = -.greatestFiniteMagnitude
    }

    /// True when this timestamp should apply a new pose. `occluded` is ignored on purpose.
    public mutating func tick(at time: Double, occluded: Bool) -> Bool {
        _ = occluded
        guard time.isFinite else { return false }
        let interval = 1 / max(framesPerSecond, 1)
        if time - last < interval * 0.85 { return false }
        last = time
        ticks += 1
        return true
    }
}

public enum StickerMotion {
    /// Advance every on-screen sticker, including one AppKit calls occluded.
    public static func shouldAdvance(onScreen: Bool, occluded: Bool) -> Bool {
        _ = occluded
        return onScreen
    }

    /// Idle motion, including sleepy: breathing scale is not constant across a 1.2 s gap.
    public static func breathChanges(from start: Double, to end: Double) -> Bool {
        abs(DollMotion.breathScale(time: start) - DollMotion.breathScale(time: end)) > 0.002
    }
}
