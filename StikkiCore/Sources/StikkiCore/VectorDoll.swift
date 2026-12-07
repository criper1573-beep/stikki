import Foundation

/// A folder `Characters/<name>/` with `<name>_idle.svg` and optional mood files.
public struct DollFolder: Equatable {
    public var name: String
    public var directory: URL

    public init(name: String, directory: URL) {
        self.name = name
        self.directory = directory
    }
}

public enum DollMoodName: String, CaseIterable {
    case idle
    case happy
    case bored
    case sleepy
    case alert

    public static func name(for mood: Mood) -> DollMoodName {
        switch mood {
        case .idle: return .idle
        case .happy: return .happy
        case .bored: return .bored
        case .sleepy: return .sleepy
        case .alert: return .alert
        }
    }
}

public enum DollFiles {
    public static func fileName(character: String, mood: Mood) -> String {
        "\(character)_\(DollMoodName.name(for: mood).rawValue).svg"
    }

    public static func idleFileName(character: String) -> String {
        "\(character)_idle.svg"
    }

    /// Preferred mood file, or idle when that mood was not drawn. Nil only when idle itself is missing.
    public static func resolve(directory: URL, character: String, mood: Mood, fileExists: (URL) -> Bool) -> URL? {
        let preferred = directory.appendingPathComponent(fileName(character: character, mood: mood))
        if fileExists(preferred) { return preferred }
        let idle = directory.appendingPathComponent(idleFileName(character: character))
        if preferred != idle, fileExists(idle) { return idle }
        return nil
    }
}

public enum DollDiscovery {
    /// Subfolders of `root` whose name matches `<name>_idle.svg` inside them.
    public static func characters(in root: URL, fileManager: FileManager = .default) -> [DollFolder] {
        guard let items = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var found: [DollFolder] = []
        for url in items {
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            let name = url.lastPathComponent
            let idle = url.appendingPathComponent(DollFiles.idleFileName(character: name))
            guard fileManager.fileExists(atPath: idle.path) else { continue }
            found.append(DollFolder(name: name, directory: url))
        }
        return found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

public struct PupilShift: Equatable {
    /// Points, positive to the right.
    public var x: Double
    /// Points, positive up, same sign as `lookY`.
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public enum PupilMath {
    /// A full look (±1) asks for this fraction of the eye size, then the pupil is kept inside the eye.
    public static let maxFractionOfEye: Double = 0.06

    public static func shift(
        look: LookVector,
        eyeWidth: Double,
        eyeHeight: Double,
        pupilWidth: Double,
        pupilHeight: Double
    ) -> PupilShift {
        let roomX = max(0, (eyeWidth - pupilWidth) / 2)
        let roomY = max(0, (eyeHeight - pupilHeight) / 2)
        let limitX = min(max(0, eyeWidth) * maxFractionOfEye, roomX)
        let limitY = min(max(0, eyeHeight) * maxFractionOfEye, roomY)
        return PupilShift(
            x: LookMath.clamp(look.x) * limitX,
            y: LookMath.clamp(look.y) * limitY
        )
    }

    /// `data-max-travel` on `pupilL` / `pupilR`, in the same units as the attribute (SVG user space or scaled pixels).
    public static func shift(look: LookVector, maxTravel: Double) -> PupilShift {
        let limit = maxTravel.isFinite ? max(0, maxTravel) : 0
        return PupilShift(x: LookMath.clamp(look.x) * limit, y: LookMath.clamp(look.y) * limit)
    }
}

public struct BlinkClock: Equatable {
    public static let minimumGap: Double = 3
    public static let maximumGap: Double = 6
    public static let closedDuration: Double = 0.14

    public private(set) var blinkStart: Double

    public init(now: Double, unit: Double) {
        blinkStart = now + Self.gap(unit)
    }

    public static func gap(_ unit: Double) -> Double {
        let clamped = min(1, max(0, unit))
        return minimumGap + (maximumGap - minimumGap) * clamped
    }

    /// 0 open, 1 fully closed, back to 0 across `closedDuration`.
    public static func closeAmount(at time: Double, blinkStart: Double) -> Double {
        let elapsed = time - blinkStart
        guard elapsed >= 0, elapsed <= closedDuration, closedDuration > 0 else { return 0 }
        let phase = elapsed / closedDuration
        return 1 - abs(2 * phase - 1)
    }

    public mutating func amount(at time: Double, unit: () -> Double) -> Double {
        let visible = Self.closeAmount(at: time, blinkStart: blinkStart)
        var steps = 0
        while time >= blinkStart + Self.closedDuration, steps < 8 {
            blinkStart += Self.closedDuration + Self.gap(unit())
            steps += 1
        }
        return visible
    }
}

public enum DollMotion {
    public static let breathMin: Double = 1
    public static let breathMax: Double = 1.02
    /// Crossfade between mood SVGs. The look vector is applied to both layers, so the pupils do not reset.
    public static let fadeDuration: Double = 0.25
    public static let hoverScale: Double = 1.045
    public static let squashX: Double = 1.12
    public static let squashY: Double = 0.88
    public static let clickDuration: Double = 0.18
    public static let hopDuration: Double = 0.36
    public static let hopFraction: Double = 0.035

    public static func breathScale(time: Double, period: Double = 2.8) -> Double {
        guard period > 0 else { return breathMin }
        let wave = 0.5 + 0.5 * sin(time * 2 * Double.pi / period)
        return breathMin + (breathMax - breathMin) * wave
    }

    /// `clickProgress` is 0 before and after the squash, and 0...1 while it plays.
    public static func characterScale(hovering: Bool, clickProgress: Double) -> (x: Double, y: Double) {
        let base = hovering ? hoverScale : 1.0
        let progress = min(1, max(0, clickProgress))
        let envelope = sin(progress * Double.pi)
        let x = base * (1 + (squashX - 1) * envelope)
        let y = base * (1 - (1 - squashY) * envelope)
        return (x, y)
    }

    /// Fraction of the sticker height, positive up. One hop when the hover begins.
    public static func hoverLiftFraction(elapsed: Double) -> Double {
        guard elapsed >= 0, elapsed <= hopDuration else { return 0 }
        return sin(elapsed / hopDuration * Double.pi) * hopFraction
    }

    public static func incomingOpacity(elapsed: Double) -> Double {
        guard fadeDuration > 0 else { return 1 }
        if elapsed <= 0 { return 0 }
        if elapsed >= fadeDuration { return 1 }
        return elapsed / fadeDuration
    }
}
