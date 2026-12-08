import Foundation

public enum StikkiCommand: Equatable {
    case addApplication(target: String, packID: String?, characterID: String?)
    case addFolder(path: String)
    case demo
}

public enum StikkiCommandParser {
    /// `stikki://add?type=app&target=<bundle id or path>&doll=<packId/charId>`
    /// `stikki://add?type=folder&target=<path>`
    /// `stikki://demo`
    public static func parse(_ url: URL) -> StikkiCommand? {
        guard url.scheme?.lowercased() == "stikki" else { return nil }
        let host = (url.host ?? "").lowercased()
        if host == "demo" { return .demo }
        guard host == "add",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return nil }
        func value(_ name: String) -> String? {
            guard let raw = items.first(where: { $0.name == name })?.value else { return nil }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        guard let type = value("type")?.lowercased(), let target = value("target") else { return nil }
        switch type {
        case "app":
            let doll = splitDoll(value("doll"))
            return .addApplication(target: target, packID: doll.pack, characterID: doll.character)
        case "folder":
            return .addFolder(path: target)
        default:
            return nil
        }
    }

    private static func splitDoll(_ raw: String?) -> (pack: String?, character: String?) {
        guard let raw else { return (nil, nil) }
        let parts = raw.split(separator: "/", maxSplits: 1).map(String.init)
        if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty {
            return (parts[0], parts[1])
        }
        return (nil, raw)
    }
}
