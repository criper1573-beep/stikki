import Foundation

public enum StikkiCommand: Equatable {
    case addApplication(target: String, packID: String?, characterID: String?)
    case addFolder(path: String)
    case demo
    case peek(seconds: Double)
    case tap(index: Int)
}

/// The three stickers `stikki://demo` must leave on the desktop.
public struct DemoSticker: Equatable {
    public enum Role: String, Equatable {
        case finder
        case messenger
        case downloads
    }

    public var role: Role
    public var bundleIdentifier: String?
    public var appPath: String
    public var displayName: String
    public var packID: String
    public var characterID: String
    public var fallbackCharacterID: String
    public var targetKind: LaunchTargetKind
    /// Security-scoped bookmarks prompt for Desktop and Downloads. Demo stores the path only.
    public var storesBookmark: Bool

    public init(
        role: Role,
        bundleIdentifier: String?,
        appPath: String,
        displayName: String,
        packID: String,
        characterID: String,
        fallbackCharacterID: String,
        targetKind: LaunchTargetKind,
        storesBookmark: Bool
    ) {
        self.role = role
        self.bundleIdentifier = bundleIdentifier
        self.appPath = appPath
        self.displayName = displayName
        self.packID = packID
        self.characterID = characterID
        self.fallbackCharacterID = fallbackCharacterID
        self.targetKind = targetKind
        self.storesBookmark = storesBookmark
    }
}

public enum DemoScript {
    public static let finderPath = "/System/Library/CoreServices/Finder.app"
    public static let safariPath = "/Applications/Safari.app"

    public static func plan(
        telegramInstalled: Bool,
        telegramPath: String?,
        telegramBundle: String?,
        downloadsPath: String
    ) -> [DemoSticker] {
        let finder = DemoSticker(
            role: .finder,
            bundleIdentifier: "com.apple.finder",
            appPath: finderPath,
            displayName: "Finder",
            packID: "starter",
            characterID: "mochi",
            fallbackCharacterID: "mochi",
            targetKind: .application,
            storesBookmark: true
        )
        let messenger: DemoSticker
        if telegramInstalled, let telegramPath, !telegramPath.isEmpty {
            messenger = DemoSticker(
                role: .messenger,
                bundleIdentifier: telegramBundle,
                appPath: telegramPath,
                displayName: "Telegram",
                packID: "starter",
                characterID: "boxy",
                fallbackCharacterID: "boxy",
                targetKind: .application,
                storesBookmark: true
            )
        } else {
            messenger = DemoSticker(
                role: .messenger,
                bundleIdentifier: "com.apple.Safari",
                appPath: safariPath,
                displayName: "Safari",
                packID: "starter",
                characterID: "boxy",
                fallbackCharacterID: "boxy",
                targetKind: .application,
                storesBookmark: true
            )
        }
        let downloads = DemoSticker(
            role: .downloads,
            bundleIdentifier: nil,
            appPath: downloadsPath,
            displayName: "Downloads",
            packID: "folders",
            characterID: "docs",
            fallbackCharacterID: "sprout",
            targetKind: .folder,
            storesBookmark: false
        )
        return [finder, messenger, downloads]
    }
}

/// Picture in the welcome window.
public enum OnboardingDoll {
    public static let packID = "starter"
    public static let characterID = "mochi"
}

public enum StikkiCommandParser {
    /// `stikki://add?type=app&target=<bundle id or path>&doll=<packId/charId>`
    /// `stikki://add?type=folder&target=<path>`
    /// `stikki://demo`
    public static func parse(_ url: URL) -> StikkiCommand? {
        guard url.scheme?.lowercased() == "stikki" else { return nil }
        let host = (url.host ?? "").lowercased()
        if host == "demo" { return .demo }
        if host == "peek" {
            let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "seconds" }?.value
            return .peek(seconds: peekSeconds(raw))
        }
        if host == "tap" {
            let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "index" }?.value
            guard let raw, let index = Int(raw), index >= 0 else { return nil }
            return .tap(index: index)
        }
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

    public static func peekSeconds(_ raw: String?) -> Double {
        guard let raw, let value = Double(raw), value.isFinite, value > 0 else { return 10 }
        return min(120, value)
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
