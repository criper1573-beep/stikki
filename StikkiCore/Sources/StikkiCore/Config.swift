import Foundation

public enum LaunchTargetKind: String, Codable, Equatable {
    case application
    case folder
    case file
    case link
}

public enum StickerSize: String, Codable, CaseIterable, Equatable {
    case desktop
    case s
    case m
    case l

    public var side: Double {
        switch self {
        case .desktop: return 0
        case .s: return 120
        case .m: return 180
        case .l: return 240
        }
    }

    public var titleRU: String {
        switch self {
        case .desktop: return "Как на рабочем столе"
        case .s: return "S 120"
        case .m: return "M 180"
        case .l: return "L 240"
        }
    }

    public static func nearest(_ side: Double) -> StickerSize {
        let options: [(StickerSize, Double)] = [(.s, 120), (.m, 180), (.l, 240)]
        return options.min { abs($0.1 - side) < abs($1.1 - side) }?.0 ?? .m
    }
}

public enum StickerLimits {
    /// Product cap of the free build.
    public static let maxFreeStickers = 3
    /// Technical cap of `devUnlimited`. Pro does not use this ceiling.
    public static let maxStickers = 8
    /// Safety rail so a bug cannot create millions of windows. Not a product limit.
    public static let proCeiling = 10_000

    public static func maximum(isPro: Bool, devUnlimited: Bool = false) -> Int {
        if isPro { return proCeiling }
        if devUnlimited { return maxStickers }
        return maxFreeStickers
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
        /// Folder name under a pack or Application Support/Stikki/Characters.
        case vectorDoll
    }

    public var kind: Kind
    /// Path of an imported `.riv` or GIF, or the vector-doll folder name. Unused for `builtinRive`.
    public var path: String?
    public var hoverPath: String?
    public var clickPath: String?
    /// Pack id when `kind` is `vectorDoll` and the folder lives in a pack. Nil for the legacy Characters folder.
    public var packID: String?

    public init(kind: Kind, path: String? = nil, hoverPath: String? = nil, clickPath: String? = nil, packID: String? = nil) {
        self.kind = kind
        self.path = path
        self.hoverPath = hoverPath
        self.clickPath = clickPath
        self.packID = packID
    }

    public static let builtin = CharacterSource(kind: .builtinRive)

    public static func vectorDoll(named name: String, pack: String? = nil) -> CharacterSource {
        CharacterSource(kind: .vectorDoll, path: name, packID: pack)
    }

    private enum CodingKeys: String, CodingKey {
        case kind, path, hoverPath, clickPath, packID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(Kind.self, forKey: .kind)
        path = try container.decodeIfPresent(String.self, forKey: .path)
        hoverPath = try container.decodeIfPresent(String.self, forKey: .hoverPath)
        clickPath = try container.decodeIfPresent(String.self, forKey: .clickPath)
        packID = try container.decodeIfPresent(String.self, forKey: .packID)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encodeIfPresent(path, forKey: .path)
        try container.encodeIfPresent(hoverPath, forKey: .hoverPath)
        try container.encodeIfPresent(clickPath, forKey: .clickPath)
        try container.encodeIfPresent(packID, forKey: .packID)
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
    public var targetKind: LaunchTargetKind
    public var linkURL: String?
    public var pinned: Bool
    /// Nil means “pick from the category”. `none` skips the flight.
    public var openingAnimation: String?
    public var lastWindowX: Double?
    public var lastWindowY: Double?
    /// Kept on disk when a free account has more than three stickers. Not shown and not deleted.
    public var suspendedByLimit: Bool
    /// Follow Finder's desktop icon size. A fixed S/M/L choice sets this to false.
    public var matchDesktop: Bool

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
        lastOpenedAt: Date? = nil,
        targetKind: LaunchTargetKind = .application,
        linkURL: String? = nil,
        pinned: Bool = false,
        openingAnimation: String? = nil,
        lastWindowX: Double? = nil,
        lastWindowY: Double? = nil,
        suspendedByLimit: Bool = false,
        matchDesktop: Bool = true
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
        self.targetKind = targetKind
        self.linkURL = linkURL
        self.pinned = pinned
        self.openingAnimation = openingAnimation
        self.lastWindowX = lastWindowX
        self.lastWindowY = lastWindowY
        self.suspendedByLimit = suspendedByLimit
        self.matchDesktop = matchDesktop
    }

    private enum CodingKeys: String, CodingKey {
        case id, bundleIdentifier, bookmarkBase64, appPath, displayName, character, placement, side, stayOnTop
        case hiddenUntil, lastOpenedAt, targetKind, linkURL, pinned, openingAnimation, lastWindowX, lastWindowY
        case suspendedByLimit, matchDesktop
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        bundleIdentifier = try container.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        bookmarkBase64 = try container.decodeIfPresent(String.self, forKey: .bookmarkBase64)
        appPath = try container.decodeIfPresent(String.self, forKey: .appPath)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        character = try container.decodeIfPresent(CharacterSource.self, forKey: .character) ?? .builtin
        placement = try container.decodeIfPresent(SavedPlacement.self, forKey: .placement)
        side = try container.decodeIfPresent(Double.self, forKey: .side) ?? 180
        stayOnTop = try container.decodeIfPresent(Bool.self, forKey: .stayOnTop) ?? false
        hiddenUntil = try container.decodeIfPresent(Date.self, forKey: .hiddenUntil)
        lastOpenedAt = try container.decodeIfPresent(Date.self, forKey: .lastOpenedAt)
        targetKind = try container.decodeIfPresent(LaunchTargetKind.self, forKey: .targetKind) ?? .application
        linkURL = try container.decodeIfPresent(String.self, forKey: .linkURL)
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        openingAnimation = try container.decodeIfPresent(String.self, forKey: .openingAnimation)
        lastWindowX = try container.decodeIfPresent(Double.self, forKey: .lastWindowX)
        lastWindowY = try container.decodeIfPresent(Double.self, forKey: .lastWindowY)
        suspendedByLimit = try container.decodeIfPresent(Bool.self, forKey: .suspendedByLimit) ?? false
        matchDesktop = try container.decodeIfPresent(Bool.self, forKey: .matchDesktop) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(bundleIdentifier, forKey: .bundleIdentifier)
        try container.encodeIfPresent(bookmarkBase64, forKey: .bookmarkBase64)
        try container.encodeIfPresent(appPath, forKey: .appPath)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(character, forKey: .character)
        try container.encodeIfPresent(placement, forKey: .placement)
        try container.encode(side, forKey: .side)
        try container.encode(stayOnTop, forKey: .stayOnTop)
        try container.encodeIfPresent(hiddenUntil, forKey: .hiddenUntil)
        try container.encodeIfPresent(lastOpenedAt, forKey: .lastOpenedAt)
        try container.encode(targetKind, forKey: .targetKind)
        try container.encodeIfPresent(linkURL, forKey: .linkURL)
        try container.encode(pinned, forKey: .pinned)
        try container.encodeIfPresent(openingAnimation, forKey: .openingAnimation)
        try container.encodeIfPresent(lastWindowX, forKey: .lastWindowX)
        try container.encodeIfPresent(lastWindowY, forKey: .lastWindowY)
        try container.encode(suspendedByLimit, forKey: .suspendedByLimit)
        try container.encode(matchDesktop, forKey: .matchDesktop)
    }
}

public struct StikkiConfig: Codable, Equatable {
    public static let currentVersion = 2

    public var version: Int
    public var launchAtLogin: Bool
    public var pauseOnBattery: Bool
    public var pauseInFullScreen: Bool
    public var boredAfterSeconds: Double
    public var sleepyAfterSeconds: Double
    public var neglectedAfterSeconds: Double
    public var happyAfterLaunchSeconds: Double
    public var stickers: [StickerRecord]
    public var visibleStickers: [StickerRecord] { stickers.filter { !$0.suspendedByLimit } }
    public var openingAnimationsEnabled: Bool
    public var characterChatEnabled: Bool
    public var hotkeyKeyCode: Int
    public var hotkeyModifiers: Int
    public var pauseOnLowPower: Bool
    public var pauseOnCall: Bool
    public var badgesEnabled: Bool
    public var didCompleteOnboarding: Bool
    public var animationsPaused: Bool
    public var defaultSide: Double
    public var defaultStayOnTop: Bool
    /// Every sticker draws above normal windows. Desktop level is the default.
    public var stickersAboveWindows: Bool
    /// New stickers follow the Finder desktop icon size.
    public var defaultMatchDesktop: Bool
    /// Set after the one-time move of side 180 onto match-desktop. A later choice of 180 is kept.
    public var didMigrateDesktopIconSize: Bool

    public init(
        version: Int = StikkiConfig.currentVersion,
        launchAtLogin: Bool = false,
        pauseOnBattery: Bool = false,
        pauseInFullScreen: Bool = true,
        boredAfterSeconds: Double = 120,
        sleepyAfterSeconds: Double = 600,
        neglectedAfterSeconds: Double = 7_200,
        happyAfterLaunchSeconds: Double = 8,
        stickers: [StickerRecord] = [],
        openingAnimationsEnabled: Bool = true,
        characterChatEnabled: Bool = true,
        hotkeyKeyCode: Int = 1,
        hotkeyModifiers: Int = 2304,
        pauseOnLowPower: Bool = true,
        pauseOnCall: Bool = true,
        badgesEnabled: Bool = false,
        didCompleteOnboarding: Bool = false,
        animationsPaused: Bool = false,
        defaultSide: Double = 180,
        defaultStayOnTop: Bool = false,
        stickersAboveWindows: Bool = false,
        defaultMatchDesktop: Bool = true,
        didMigrateDesktopIconSize: Bool = true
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
        self.openingAnimationsEnabled = openingAnimationsEnabled
        self.characterChatEnabled = characterChatEnabled
        self.hotkeyKeyCode = hotkeyKeyCode
        self.hotkeyModifiers = hotkeyModifiers
        self.pauseOnLowPower = pauseOnLowPower
        self.pauseOnCall = pauseOnCall
        self.badgesEnabled = badgesEnabled
        self.didCompleteOnboarding = didCompleteOnboarding
        self.animationsPaused = animationsPaused
        self.defaultSide = defaultSide
        self.defaultStayOnTop = defaultStayOnTop
        self.stickersAboveWindows = stickersAboveWindows
        self.defaultMatchDesktop = defaultMatchDesktop
        self.didMigrateDesktopIconSize = didMigrateDesktopIconSize
    }

    private enum CodingKeys: String, CodingKey {
        case version, launchAtLogin, pauseOnBattery, pauseInFullScreen
        case boredAfterSeconds, sleepyAfterSeconds, neglectedAfterSeconds, happyAfterLaunchSeconds, stickers
        case openingAnimationsEnabled, characterChatEnabled, hotkeyKeyCode, hotkeyModifiers
        case pauseOnLowPower, pauseOnCall, badgesEnabled, didCompleteOnboarding, animationsPaused, defaultSide, defaultStayOnTop, stickersAboveWindows
        case defaultMatchDesktop, didMigrateDesktopIconSize
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fresh = StikkiConfig()
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? fresh.version
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? fresh.launchAtLogin
        pauseOnBattery = try container.decodeIfPresent(Bool.self, forKey: .pauseOnBattery) ?? fresh.pauseOnBattery
        pauseInFullScreen = try container.decodeIfPresent(Bool.self, forKey: .pauseInFullScreen) ?? false
        boredAfterSeconds = try container.decodeIfPresent(Double.self, forKey: .boredAfterSeconds) ?? fresh.boredAfterSeconds
        sleepyAfterSeconds = try container.decodeIfPresent(Double.self, forKey: .sleepyAfterSeconds) ?? fresh.sleepyAfterSeconds
        neglectedAfterSeconds = try container.decodeIfPresent(Double.self, forKey: .neglectedAfterSeconds) ?? fresh.neglectedAfterSeconds
        happyAfterLaunchSeconds = try container.decodeIfPresent(Double.self, forKey: .happyAfterLaunchSeconds) ?? fresh.happyAfterLaunchSeconds
        stickers = try container.decodeIfPresent([StickerRecord].self, forKey: .stickers) ?? []
        openingAnimationsEnabled = try container.decodeIfPresent(Bool.self, forKey: .openingAnimationsEnabled) ?? fresh.openingAnimationsEnabled
        characterChatEnabled = try container.decodeIfPresent(Bool.self, forKey: .characterChatEnabled) ?? fresh.characterChatEnabled
        hotkeyKeyCode = try container.decodeIfPresent(Int.self, forKey: .hotkeyKeyCode) ?? fresh.hotkeyKeyCode
        hotkeyModifiers = try container.decodeIfPresent(Int.self, forKey: .hotkeyModifiers) ?? fresh.hotkeyModifiers
        pauseOnLowPower = try container.decodeIfPresent(Bool.self, forKey: .pauseOnLowPower) ?? fresh.pauseOnLowPower
        pauseOnCall = try container.decodeIfPresent(Bool.self, forKey: .pauseOnCall) ?? fresh.pauseOnCall
        badgesEnabled = try container.decodeIfPresent(Bool.self, forKey: .badgesEnabled) ?? fresh.badgesEnabled
        didCompleteOnboarding = try container.decodeIfPresent(Bool.self, forKey: .didCompleteOnboarding) ?? !stickers.isEmpty
        animationsPaused = try container.decodeIfPresent(Bool.self, forKey: .animationsPaused) ?? fresh.animationsPaused
        defaultSide = try container.decodeIfPresent(Double.self, forKey: .defaultSide) ?? fresh.defaultSide
        defaultStayOnTop = try container.decodeIfPresent(Bool.self, forKey: .defaultStayOnTop) ?? fresh.defaultStayOnTop
        stickersAboveWindows = try container.decodeIfPresent(Bool.self, forKey: .stickersAboveWindows) ?? fresh.stickersAboveWindows
        defaultMatchDesktop = try container.decodeIfPresent(Bool.self, forKey: .defaultMatchDesktop) ?? false
        didMigrateDesktopIconSize = try container.decodeIfPresent(Bool.self, forKey: .didMigrateDesktopIconSize) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(launchAtLogin, forKey: .launchAtLogin)
        try container.encode(pauseOnBattery, forKey: .pauseOnBattery)
        try container.encode(pauseInFullScreen, forKey: .pauseInFullScreen)
        try container.encode(boredAfterSeconds, forKey: .boredAfterSeconds)
        try container.encode(sleepyAfterSeconds, forKey: .sleepyAfterSeconds)
        try container.encode(neglectedAfterSeconds, forKey: .neglectedAfterSeconds)
        try container.encode(happyAfterLaunchSeconds, forKey: .happyAfterLaunchSeconds)
        try container.encode(stickers, forKey: .stickers)
        try container.encode(openingAnimationsEnabled, forKey: .openingAnimationsEnabled)
        try container.encode(characterChatEnabled, forKey: .characterChatEnabled)
        try container.encode(hotkeyKeyCode, forKey: .hotkeyKeyCode)
        try container.encode(hotkeyModifiers, forKey: .hotkeyModifiers)
        try container.encode(pauseOnLowPower, forKey: .pauseOnLowPower)
        try container.encode(pauseOnCall, forKey: .pauseOnCall)
        try container.encode(badgesEnabled, forKey: .badgesEnabled)
        try container.encode(didCompleteOnboarding, forKey: .didCompleteOnboarding)
        try container.encode(animationsPaused, forKey: .animationsPaused)
        try container.encode(defaultSide, forKey: .defaultSide)
        try container.encode(defaultStayOnTop, forKey: .defaultStayOnTop)
        try container.encode(stickersAboveWindows, forKey: .stickersAboveWindows)
        try container.encode(defaultMatchDesktop, forKey: .defaultMatchDesktop)
        try container.encode(didMigrateDesktopIconSize, forKey: .didMigrateDesktopIconSize)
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
            DesktopSizeMigration.apply(&config)
            applyFreeCeiling()
            try? write()
        } else {
            config = StikkiConfig()
            try write()
        }
    }

    public func add(_ sticker: StickerRecord) throws {
        let cap = StickerLimits.maximum(isPro: isPro, devUnlimited: devUnlimited)
        if config.stickers.count >= cap {
            if !isPro && !devUnlimited {
                throw ConfigError.freeLimitReached(StickerLimits.maxFreeStickers)
            }
            throw ConfigError.technicalLimitReached(cap)
        }
        config.stickers.append(sticker)
        applyFreeCeiling()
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
        applyFreeCeiling()
        try write()
    }

    public func replaceConfig(_ config: StikkiConfig) throws {
        self.config = config
        applyFreeCeiling()
        try write()
    }

    /// Call after `isPro` changes so stickers past the free cap show or hide without being removed.
    public func reapplyCeiling() {
        applyFreeCeiling()
        try? write()
    }

    private func applyFreeCeiling() {
        let cap = StickerLimits.maximum(isPro: isPro, devUnlimited: devUnlimited)
        for index in config.stickers.indices {
            config.stickers[index].suspendedByLimit = !isPro && index >= cap
        }
    }

    private func write() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(config)
        try data.write(to: fileURL, options: .atomic)
    }
}

public struct LayoutDocument: Codable, Equatable {
    public var version: Int
    public var stickers: [StickerRecord]

    public init(version: Int = StikkiConfig.currentVersion, stickers: [StickerRecord]) {
        self.version = version
        self.stickers = stickers
    }
}

public enum LayoutTransfer {
    public static func exportData(_ config: StikkiConfig) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(LayoutDocument(stickers: config.stickers))
    }

    public static func decodedStickers(_ data: Data) throws -> [StickerRecord] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LayoutDocument.self, from: data).stickers
    }

    /// Replaces the layout. A free account cannot import more stickers than the free cap.
    public static func `import`(_ data: Data, into store: ConfigStore) throws -> Int {
        let stickers = try decodedStickers(data)
        let cap = StickerLimits.maximum(isPro: store.isPro, devUnlimited: store.devUnlimited)
        if stickers.count > cap {
            if !store.isPro && !store.devUnlimited {
                throw ConfigError.freeLimitReached(StickerLimits.maxFreeStickers)
            }
            throw ConfigError.technicalLimitReached(cap)
        }
        var config = store.config
        config.stickers = stickers
        try store.replaceConfig(config)
        return stickers.count
    }
}
