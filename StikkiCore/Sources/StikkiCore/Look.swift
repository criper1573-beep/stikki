import Foundation

/// A point in AppKit screen space: x grows right, y grows up.
public struct LookPoint: Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// `lookX` / `lookY` written into the Rive state machine, each clamped to −1...1.
public struct LookVector: Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public enum LookMath {
    /// Vector from the sticker center toward the cursor.
    /// `radius` is the distance, in screen points, at which the look saturates.
    /// Axes are clamped independently, so a far corner is (1, 1) rather than a unit vector.
    public static func vector(from center: LookPoint, to cursor: LookPoint, radius: Double) -> LookVector {
        guard radius > 0, radius.isFinite else {
            return LookVector(x: 0, y: 0)
        }
        let dx = (cursor.x - center.x) / radius
        let dy = (cursor.y - center.y) / radius
        return LookVector(x: clamp(dx), y: clamp(dy))
    }

    public static func clamp(_ value: Double) -> Double {
        if value.isNaN { return 0 }
        return min(1, max(-1, value))
    }
}

public enum HitTest {
    /// Pixels at or below this alpha belong to the desktop, not the character.
    public static let alphaThreshold: UInt8 = 16

    /// Circular mask used when the renderer has no per-pixel alpha to sample.
    public static func circle(point: LookPoint, center: LookPoint, radius: Double) -> Bool {
        guard radius > 0 else { return false }
        let dx = point.x - center.x
        let dy = point.y - center.y
        return dx * dx + dy * dy <= radius * radius
    }

    public static func opaque(alpha: UInt8, threshold: UInt8 = alphaThreshold) -> Bool {
        alpha > threshold
    }
}

public enum AlphaMask {
    public static let side = 64

    /// Fixed 64×64 mask. Callers replace the buffer; they do not append frames.
    public static func contains(_ alpha: [UInt8], nx: Double, ny: Double, side: Int = AlphaMask.side) -> Bool {
        guard side > 0, alpha.count >= side * side else { return false }
        guard nx >= 0, ny >= 0, nx <= 1, ny <= 1 else { return false }
        let x = min(side - 1, max(0, Int(nx * Double(side))))
        let y = min(side - 1, max(0, Int(ny * Double(side))))
        return HitTest.opaque(alpha: alpha[y * side + x])
    }
}
