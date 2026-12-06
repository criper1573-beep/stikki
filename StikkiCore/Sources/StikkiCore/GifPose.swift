import Foundation

public enum GifPose {
    /// Tilt of a GIF/APNG sticker toward the cursor. Inside the 8°...12° range from the spec.
    public static let maxTiltDegrees: Double = 10

    public static func tiltDegrees(lookX: Double) -> Double {
        LookMath.clamp(lookX) * maxTiltDegrees
    }
}
