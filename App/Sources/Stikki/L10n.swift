import Foundation

enum L10n {
    /// Russian is the fallback and the development language. English comes from en.lproj.
    static func text(_ key: String, _ russian: String) -> String {
        let value = Bundle.main.localizedString(forKey: key, value: russian, table: nil)
        if value == key { return russian }
        return value
    }
}
