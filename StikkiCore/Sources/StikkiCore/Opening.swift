import Foundation

/// One flight per category, plus a rocket for anything else and `none` for an instant open.
public enum OpeningAnimation: String, Codable, CaseIterable, Equatable {
    case airplane
    case globe
    case magnifier
    case sheet
    case spark
    case clapper
    case note
    case code
    case pencil
    case handset
    case brush
    case envelope
    case gamepad
    case wrench
    case rocket
    case none

    public var titleRU: String {
        switch self {
        case .airplane: return "Самолётик"
        case .globe: return "Глобус"
        case .magnifier: return "Лупа"
        case .sheet: return "Лист"
        case .spark: return "Искорка"
        case .clapper: return "Хлопушка"
        case .note: return "Нота"
        case .code: return "Скобки </>"
        case .pencil: return "Карандаш"
        case .handset: return "Трубка"
        case .brush: return "Кисть"
        case .envelope: return "Конверт"
        case .gamepad: return "Геймпад"
        case .wrench: return "Гаечный ключ"
        case .rocket: return "Ракета"
        case .none: return "Без анимации"
        }
    }

    public static func automatic(for category: AppCategory) -> OpeningAnimation {
        switch category {
        case .messengers: return .airplane
        case .browsers: return .globe
        case .files: return .magnifier
        case .office: return .sheet
        case .ai: return .spark
        case .video: return .clapper
        case .music: return .note
        case .code: return .code
        case .notes: return .pencil
        case .calls: return .handset
        case .photo: return .brush
        case .mail: return .envelope
        case .games: return .gamepad
        case .utilities: return .wrench
        case .other: return .rocket
        }
    }

    public static func parse(_ raw: String?) -> OpeningAnimation? {
        guard let raw, let value = OpeningAnimation(rawValue: raw) else { return nil }
        return value
    }
}

public struct CubicBezier: Equatable {
    public var p0: LookPoint
    public var c1: LookPoint
    public var c2: LookPoint
    public var p3: LookPoint

    public init(p0: LookPoint, c1: LookPoint, c2: LookPoint, p3: LookPoint) {
        self.p0 = p0
        self.c1 = c1
        self.c2 = c2
        self.p3 = p3
    }

    public func point(at t: Double) -> LookPoint {
        let u = min(1, max(0, t))
        let inverse = 1 - u
        let a = inverse * inverse * inverse
        let b = 3 * inverse * inverse * u
        let c = 3 * inverse * u * u
        let d = u * u * u
        return LookPoint(
            x: a * p0.x + b * c1.x + c * c2.x + d * p3.x,
            y: a * p0.y + b * c1.y + c * c2.y + d * p3.y
        )
    }

    public static func flight(from: LookPoint, to: LookPoint) -> CubicBezier {
        let dx = to.x - from.x
        let dy = to.y - from.y
        let span = (dx * dx + dy * dy).squareRoot()
        let lift = max(80, span * 0.35)
        return CubicBezier(
            p0: from,
            c1: LookPoint(x: from.x + dx * 0.25, y: from.y + dy * 0.1 + lift),
            c2: LookPoint(x: from.x + dx * 0.7, y: to.y + lift * 0.4),
            p3: to
        )
    }
}

public struct OpeningShot: Equatable {
    public var kind: OpeningAnimation
    public var duration: Double
    public var blocksLaunch: Bool
    public var curve: CubicBezier

    public init(kind: OpeningAnimation, duration: Double, blocksLaunch: Bool, curve: CubicBezier) {
        self.kind = kind
        self.duration = duration
        self.blocksLaunch = blocksLaunch
        self.curve = curve
    }
}

public enum OpeningPlanner {
    /// The program always starts in parallel. `none` and a disabled switch take no time.
    public static func shot(kind: OpeningAnimation, from: LookPoint, to: LookPoint, enabled: Bool) -> OpeningShot {
        let actual: OpeningAnimation = (enabled && kind != .none) ? kind : .none
        let duration: Double
        switch actual {
        case .none:
            duration = 0
        case .airplane, .envelope, .spark, .handset:
            duration = 0.72
        case .note, .clapper, .brush, .globe:
            duration = 0.64
        case .magnifier, .sheet, .code, .pencil, .gamepad, .wrench, .rocket:
            duration = 0.58
        }
        return OpeningShot(
            kind: actual,
            duration: duration,
            blocksLaunch: false,
            curve: .flight(from: from, to: to)
        )
    }

    public static func resolve(manual: String?, characterOpening: OpeningAnimation?, category: AppCategory) -> OpeningAnimation {
        if let manual, let chosen = OpeningAnimation.parse(manual) { return chosen }
        if let characterOpening { return characterOpening }
        return .automatic(for: category)
    }
}
