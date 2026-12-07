import Foundation

public enum StickerLimits {
    /// Product cap of the free build.
    public static let maxFreeStickers = 3
    /// Technical cap of this prototype, including a future paid build.
    public static let maxStickers = 8

    public static func maximum(isPro: Bool, devUnlimited: Bool = false) -> Int {
        (isPro || devUnlimited) ? maxStickers : maxFreeStickers
    }

    public static func canAdd(current: Int, isPro: Bool, devUnlimited: Bool = false) -> Bool {
        current < maximum(isPro: isPro, devUnlimited: devUnlimited)
    }
}

public struct CharacterSource: Codable, Equatable {
    public enum Kind: String, Codable {
        case builtinRive
        case riveFile
        case gif
        /// Folder name under Application Support/Stikki/Characters, not an absolute path.
        case vectorDoll
    }

    public var kind: Kind
    /// Path of an imported `.riv` or GIF, or the vector-doll folder name. Unused for `builtinRive`.
    public var path: String?
    public var hoverPath: String?
    public var clickPath: String?

    public init(kind: Kind, path: String? = nil, hoverPath: String? = nil, clickPath: String? = nil) {
        self.kind = kind
        self.path = path
        self.hoverPath = hoverPath
        self.clickPath = clickPath
    }

    public static let builtin = CharacterSource(kind: .builtinRive)

    public static func vectorDoll(named name: String) -> CharacterSource {
        CharacterSource(kind: .vectorDoll, path: name)
    }
}

public struct StickerRecord: Codable, Equatable, Identifiable {
    public var id: String
    public var bundleIdentifier: String?
    public var bookmarkBase64: String?
    public var appPath: String?
    public var displayName: String
    public var character: CharacterSource
    public var placement: SavedPlacement?
    public var side: Double
    public var stayOnTop: Bool
    public var hiddenUntil: Date?
    public var lastOpenedAt: Date?

    public init(
        id: String,
        bundleIdentifier: String?,
        bookmarkBase64: String?,
        appPath: String?,
        displayName: String,
        character: CharacterSource = .builtin,
        placement: SavedPlacement? = nil,
        side: Double = 180,
        stayOnTop: Bool = false,
        hiddenUntil: Date? = nil,
        lastOpenedAt: Date? = nil
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.bookmarkBase64 = bookmarkBase64
        self.appPath = appPath
        self.displayName = displayName
        self.character = character
        self.placement = placement
        self.side = side
        self.stayOnTop = stayOnTop
        self.hiddenUntil = hiddenUntil
        self.lastOpenedAt = lastOpenedAt
    }
}

public struct StikkiConfig: Codable, Equatable {
    public static let currentVersion = 1

    public var version: Int
    public var launchAtLogin: Bool
    public var pauseOnBattery: Bool
    public var pauseInFullScreen: Bool
    public var boredAfterSeconds: Double
    public var sleepyAfterSeconds: Double
    public var neglectedAfterSeconds: Double
    public var happyAfterLaunchSeconds: Double
    public var stickers: [StickerRecord]

    public init(
        version: Int = StikkiConfig.currentVersion,
        launchAtLogin: Bool = false,
        pauseOnBattery: Bool = false,
        pauseInFullScreen: Bool = false,
        boredAfterSeconds: Double = 120,
        sleepyAfterSeconds: Double = 600,
        neglectedAfterSeconds: Double = 7_200,
        happyAfterLaunchSeconds: Double = 8,
        stickers: [StickerRecord] = []
    ) {
        self.version = version
        self.launchAtLogin = launchAtLogin
        self.pauseOnBattery = pauseOnBattery
        self.pauseInFullScreen = pauseInFullScreen
        self.boredAfterSeconds = boredAfterSeconds
        self.sleepyAfterSeconds = sleepyAfterSeconds
        self.neglectedAfterSeconds = neglectedAfterSeconds
        self.happyAfterLaunchSeconds = happyAfterLaunchSeconds
        self.stickers = stickers
    }
}

public enum ConfigError: Error, Equatable {
    case freeLimitReached(Int)
    case technicalLimitReached(Int)
    case stickerNotFound
    case unreadable
}

public final class ConfigStore {
    public let fileURL: URL
    public var isPro: Bool
    /// `defaults write app.stikki.mac devUnlimited -bool true` lifts the free cap of 3 up to the technical cap.
    public var devUnlimited: Bool
    public private(set) var config: StikkiConfig

    public init(directory: URL, isPro: Bool = false, devUnlimited: Bool = false) throws {
        self.isPro = isPro
        self.devUnlimited = devUnlimited
        self.fileURL = directory.appendingPathComponent("config.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            do {
                config = try decoder.decode(StikkiConfig.self, from: data)
            } catch {
                throw ConfigError.unreadable
            }
        } else {
            config = StikkiConfig()
            try write()
        }
    }

    public func add(_ sticker: StickerRecord) throws {
        if config.stickers.count >= StickerLimits.maxStickers {
            throw ConfigError.technicalLimitReached(StickerLimits.maxStickers)
        }
        if !StickerLimits.canAdd(current: config.stickers.count, isPro: isPro, devUnlimited: devUnlimited) {
            throw ConfigError.freeLimitReached(StickerLimits.maxFreeStickers)
        }
        config.stickers.append(sticker)
        try write()
    }

    public func update(_ sticker: StickerRecord) throws {
        guard let index = config.stickers.firstIndex(where: { $0.id == sticker.id }) else {
            throw ConfigError.stickerNotFound
        }
        config.stickers[index] = sticker
        try write()
    }

    public func remove(id: String) throws {
        guard let index = config.stickers.firstIndex(where: { $0.id == id }) else {
            throw ConfigError.stickerNotFound
        }
        config.stickers.remove(at: index)
        try write()
    }

    public func replaceConfig(_ config: StikkiConfig) throws {
        self.config = config
        try write()
    }

    private func write() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(config)
        try data.write(to: fileURL, options: .atomic)
    }
}
