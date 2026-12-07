import Foundation

public struct TickPolicy: Equatable {
    public var paused: Bool
    public var framesPerSecond: Double

    public init(paused: Bool, framesPerSecond: Double) {
        self.paused = paused
        self.framesPerSecond = framesPerSecond
    }
}

public enum EnergyPolicy {
    public static let pluggedInFramesPerSecond: Double = 60
    public static let batteryFramesPerSecond: Double = 20
    /// The desktop clock. One shared timer, not 120 Hz, and not a timer per sticker.
    public static let animationFramesPerSecond: Double = 30

    /// Sleep, lock, an opted-in full-screen pause, an opted-in battery pause, or no visible sticker stops the tick.
    /// Otherwise the battery path runs slower than the plugged-in path. The tick is never pinned to 120 Hz.
    /// Low Power Mode and an active call are extra pauses; both default off so older call sites keep their result.
    /// The app asks for `animationFramesPerSecond` whenever this policy is running.
    public static func tickPolicy(
        onBattery: Bool,
        pauseOnBattery: Bool,
        sleeping: Bool,
        screenLocked: Bool,
        likelyFullScreen: Bool,
        pauseInFullScreen: Bool,
        anyStickerVisible: Bool,
        lowPowerMode: Bool = false,
        pauseOnLowPower: Bool = false,
        callActive: Bool = false,
        pauseOnCall: Bool = false,
        userPaused: Bool = false
    ) -> TickPolicy {
        if userPaused || sleeping || screenLocked || !anyStickerVisible {
            return TickPolicy(paused: true, framesPerSecond: 0)
        }
        if pauseOnCall && callActive {
            return TickPolicy(paused: true, framesPerSecond: 0)
        }
        if pauseOnLowPower && lowPowerMode {
            return TickPolicy(paused: true, framesPerSecond: 0)
        }
        if pauseInFullScreen && likelyFullScreen {
            return TickPolicy(paused: true, framesPerSecond: 0)
        }
        if onBattery && pauseOnBattery {
            return TickPolicy(paused: true, framesPerSecond: 0)
        }
        if onBattery {
            return TickPolicy(paused: false, framesPerSecond: batteryFramesPerSecond)
        }
        return TickPolicy(paused: false, framesPerSecond: pluggedInFramesPerSecond)
    }
}
