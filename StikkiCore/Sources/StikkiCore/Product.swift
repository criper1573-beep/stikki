import Foundation

public enum Product {
    public static let version = "1.1.3"
    public static let buyURL = "https://stikki.ru/buy"
    public static let proPrice = "990 ₽"
    public static let extendedPrice = "1 490 ₽"
    public static let repository = "criper1573-beep/stikki"
}

public enum VersionNumber {
    public static func isNewer(_ remote: String, than local: String) -> Bool {
        let left = parts(remote)
        let right = parts(local)
        let count = max(left.count, right.count)
        for index in 0..<count {
            let newer = index < left.count ? left[index] : 0
            let current = index < right.count ? right[index] : 0
            if newer != current { return newer > current }
        }
        return false
    }

    private static func parts(_ raw: String) -> [Int] {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.first == "v" || text.first == "V" { text.removeFirst() }
        let head = text.split(separator: "-", maxSplits: 1).first.map(String.init) ?? text
        return head.split(separator: ".").map { Int($0) ?? 0 }
    }
}
