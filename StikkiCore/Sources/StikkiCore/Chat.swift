import Foundation

public enum NeighborChat {
    public static let distance: Double = 220
    public static let minimumGap: Double = 180
    public static let maximumGap: Double = 480

    public static let phrases: [(String, String)] = [
        ("Ты сегодня рано.", "А ты всё на месте."),
        ("Опять работа?", "Самую малость."),
        ("Подвинься, я моргаю.", "Сам подвинься."),
        ("Тихий стол.", "Мне нравится."),
        ("Кто-нибудь кликнет.", "Я подожду."),
        ("Не засыпай.", "Я только дышу."),
        ("Смотри, курсор.", "Вижу, вижу."),
        ("Хороший день.", "И стол хороший."),
    ]

    public static func gap(unit: Double) -> Double {
        let clamped = min(1, max(0, unit.isFinite ? unit : 0))
        return minimumGap + (maximumGap - minimumGap) * clamped
    }

    /// Pairs closer than 220 pt. Exactly 220 does not count.
    public static func pairs(centers: [(id: String, point: LookPoint)]) -> [(String, String)] {
        var result: [(String, String)] = []
        guard centers.count >= 2 else { return result }
        let limit = distance * distance
        for left in 0..<(centers.count - 1) {
            for right in (left + 1)..<centers.count {
                let dx = centers[left].point.x - centers[right].point.x
                let dy = centers[left].point.y - centers[right].point.y
                if dx * dx + dy * dy < limit {
                    result.append((centers[left].id, centers[right].id))
                }
            }
        }
        return result
    }

    public static func look(from: LookPoint, to: LookPoint) -> LookVector {
        LookMath.vector(from: from, to: to, radius: distance)
    }
}

public struct ChatTurn: Equatable {
    public var leftID: String
    public var rightID: String
    public var leftLine: String
    public var rightLine: String

    public init(leftID: String, rightID: String, leftLine: String, rightLine: String) {
        self.leftID = leftID
        self.rightID = rightID
        self.leftLine = leftLine
        self.rightLine = rightLine
    }
}

public struct ChatClock: Equatable {
    public private(set) var nextAt: Double

    public init(now: Double, unit: Double) {
        nextAt = now + NeighborChat.gap(unit: unit)
    }

    /// Returns at most one exchange, then waits another 3–8 minutes even if nobody was close enough.
    public mutating func take(
        now: Double,
        enabled: Bool,
        centers: [(id: String, point: LookPoint)],
        unit: Double,
        phraseIndex: Int
    ) -> ChatTurn? {
        guard enabled, now >= nextAt else { return nil }
        let found = NeighborChat.pairs(centers: centers)
        nextAt = now + NeighborChat.gap(unit: unit)
        guard let pair = found.first, !NeighborChat.phrases.isEmpty else { return nil }
        let line = NeighborChat.phrases[abs(phraseIndex) % NeighborChat.phrases.count]
        return ChatTurn(leftID: pair.0, rightID: pair.1, leftLine: line.0, rightLine: line.1)
    }
}
