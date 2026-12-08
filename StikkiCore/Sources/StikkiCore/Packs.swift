import Foundation

/// Mood file paths from `characterInfo`. Unknown keys in the JSON object are ignored.
public struct PackCharacterFiles: Codable, Equatable {
    public var idle: String?
    public var happy: String?
    public var bored: String?
    public var sleepy: String?
    public var alert: String?

    public init(idle: String? = nil, happy: String? = nil, bored: String? = nil, sleepy: String? = nil, alert: String? = nil) {
        self.idle = idle
        self.happy = happy
        self.bored = bored
        self.sleepy = sleepy
        self.alert = alert
    }
}

/// Optional gallery metadata. A missing `name` falls back to `id`. Extra keys are ignored.
public struct PackCharacterInfo: Codable, Equatable {
    public var id: String
    public var name: String
    public var idea: String?
    public var colors: [String]?
    public var files: PackCharacterFiles?
    public var preview: String?
    public var emotionsSheet: String?

    public init(
        id: String,
        name: String,
        idea: String? = nil,
        colors: [String]? = nil,
        files: PackCharacterFiles? = nil,
        preview: String? = nil,
        emotionsSheet: String? = nil
    ) {
        self.id = id
        self.name = name
        self.idea = idea
        self.colors = colors
        self.files = files
        self.preview = preview
        self.emotionsSheet = emotionsSheet
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        let rawName = try container.decodeIfPresent(String.self, forKey: .name) ?? id
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        name = trimmed.isEmpty ? id : trimmed
        idea = try container.decodeIfPresent(String.self, forKey: .idea)
        colors = try container.decodeIfPresent([String].self, forKey: .colors)
        files = try container.decodeIfPresent(PackCharacterFiles.self, forKey: .files)
        preview = try container.decodeIfPresent(String.self, forKey: .preview)
        emotionsSheet = try container.decodeIfPresent(String.self, forKey: .emotionsSheet)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, idea, colors, files, preview, emotionsSheet
    }
}

public struct PackManifest: Codable, Equatable {
    public var id: String
    public var name: String
    public var version: Int
    public var author: String
    public var free: Bool
    public var characters: [String]
    public var tags: [String]
    public var characterInfo: [PackCharacterInfo]

    public init(
        id: String,
        name: String,
        version: Int,
        author: String,
        free: Bool,
        characters: [String],
        tags: [String] = [],
        characterInfo: [PackCharacterInfo] = []
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.author = author
        self.free = free
        self.characters = characters
        self.tags = tags
        self.characterInfo = characterInfo
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        author = try container.decodeIfPresent(String.self, forKey: .author) ?? ""
        free = try container.decodeIfPresent(Bool.self, forKey: .free) ?? false
        characters = try container.decodeIfPresent([String].self, forKey: .characters) ?? []
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        characterInfo = try container.decodeIfPresent([PackCharacterInfo].self, forKey: .characterInfo) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, version, author, free, characters, tags, characterInfo
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(version, forKey: .version)
        try container.encode(author, forKey: .author)
        try container.encode(free, forKey: .free)
        try container.encode(characters, forKey: .characters)
        try container.encode(tags, forKey: .tags)
        try container.encode(characterInfo, forKey: .characterInfo)
    }

    /// Russian gallery label when `characterInfo` has one. Otherwise the folder id.
    public func displayName(for characterID: String) -> String {
        guard let info = characterInfo.first(where: { $0.id == characterID }) else { return characterID }
        let trimmed = info.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? characterID : trimmed
    }
}

public struct PackCharacter: Equatable {
    public var id: String
    public var directory: URL
    public var opening: OpeningAnimation?
    public var displayName: String

    public init(id: String, directory: URL, opening: OpeningAnimation?, displayName: String? = nil) {
        self.id = id
        self.directory = directory
        self.opening = opening
        let trimmed = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.displayName = trimmed.isEmpty ? id : trimmed
    }
}

public enum PackOrigin: String, Equatable {
    case bundled
    case user
}

public struct LoadedPack: Equatable {
    public var manifest: PackManifest
    public var root: URL
    public var characters: [PackCharacter]
    public var origin: PackOrigin

    public init(manifest: PackManifest, root: URL, characters: [PackCharacter], origin: PackOrigin = .bundled) {
        self.manifest = manifest
        self.root = root
        self.characters = characters
        self.origin = origin
    }
}

public enum PackLibrary {
    public static func allows(_ pack: PackManifest, isPro: Bool) -> Bool {
        pack.free || isPro
    }

    /// A user pack is free only when no bundled pack uses its id and its own `free` flag is set.
    /// A user copy of a bundled id never counts as free. Pro unlocks every loaded pack.
    public static func allows(_ pack: LoadedPack, isPro: Bool, bundledIDs: Set<String>) -> Bool {
        if isPro { return true }
        if pack.origin == .user {
            if bundledIDs.contains(pack.manifest.id) { return false }
            return pack.manifest.free
        }
        return pack.manifest.free
    }

    /// Paid and unknown packs do not resolve. A locked `packID` does not fall through to another folder.
    public static func characterDirectory(
        in packs: [LoadedPack],
        source: CharacterSource,
        isPro: Bool,
        bundledIDs: Set<String>
    ) -> URL? {
        guard source.kind == .vectorDoll, let name = source.path else { return nil }
        func allowed(_ pack: LoadedPack) -> Bool {
            allows(pack, isPro: isPro, bundledIDs: bundledIDs)
        }
        if let packID = source.packID {
            guard let pack = packs.first(where: { $0.manifest.id == packID }),
                  allowed(pack),
                  let character = pack.characters.first(where: { $0.id == name })
            else { return nil }
            return character.directory
        }
        for pack in packs where allowed(pack) {
            if let character = pack.characters.first(where: { $0.id == name }) {
                return character.directory
            }
        }
        return nil
    }

    /// A broken `pack.json` or a folder with no idle file becomes `nil`. Callers skip it.
    public static func load(directory: URL, fileManager: FileManager = .default) -> LoadedPack? {
        let manifestURL = directory.appendingPathComponent("pack.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(PackManifest.self, from: data),
              !manifest.id.isEmpty, !manifest.name.isEmpty
        else { return nil }
        var characters: [PackCharacter] = []
        for name in manifest.characters where !name.isEmpty && !name.contains("/") && !name.contains("..") {
            let folder = directory.appendingPathComponent(name, isDirectory: true)
            guard DollFiles.resolve(directory: folder, character: name, mood: .idle, fileExists: { fileManager.fileExists(atPath: $0.path) }) != nil else {
                continue
            }
            characters.append(PackCharacter(
                id: name,
                directory: folder,
                opening: readOpening(folder.appendingPathComponent("opening.json")),
                displayName: manifest.displayName(for: name)
            ))
        }
        guard !characters.isEmpty else { return nil }
        return LoadedPack(manifest: manifest, root: directory, characters: characters)
    }

    /// Bundled roots win an id conflict. A user pack is kept only when its id is not already bundled.
    public static func loadAll(userRoots: [URL], bundledRoots: [URL], fileManager: FileManager = .default) -> [LoadedPack] {
        var seen = Set<String>()
        var packs: [LoadedPack] = []
        func take(_ roots: [URL], origin: PackOrigin) {
            for var pack in loadAll(roots: roots, fileManager: fileManager) {
                guard seen.insert(pack.manifest.id).inserted else { continue }
                pack.origin = origin
                packs.append(pack)
            }
        }
        take(bundledRoots, origin: .bundled)
        take(userRoots, origin: .user)
        return packs
    }

    /// Earlier roots win when two packs share an id.
    public static func loadAll(roots: [URL], fileManager: FileManager = .default) -> [LoadedPack] {
        var packs: [LoadedPack] = []
        var seen = Set<String>()
        for root in roots {
            guard let items = try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                continue
            }
            for url in items.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                var isDirectory: ObjCBool = false
                guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
                guard let pack = load(directory: url, fileManager: fileManager), !seen.contains(pack.manifest.id) else { continue }
                seen.insert(pack.manifest.id)
                packs.append(pack)
            }
        }
        return packs
    }

    private static func readOpening(_ url: URL) -> OpeningAnimation? {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["animation"] as? String
        else { return nil }
        return OpeningAnimation.parse(raw)
    }
}

public struct GalleryEntry: Equatable {
    public var packID: String
    public var packName: String
    public var characterID: String
    public var title: String
    public var locked: Bool

    public init(packID: String, packName: String, characterID: String, title: String, locked: Bool) {
        self.packID = packID
        self.packName = packName
        self.characterID = characterID
        self.title = title
        self.locked = locked
    }
}

public enum GalleryCatalog {
    /// Every loaded pack, in order. Paid packs stay in the list and are marked locked.
    public static func entries(packs: [LoadedPack], isPro: Bool, bundledIDs: Set<String>) -> [GalleryEntry] {
        packs.flatMap { pack in
            let locked = !PackLibrary.allows(pack, isPro: isPro, bundledIDs: bundledIDs)
            return pack.characters.map { character in
                GalleryEntry(
                    packID: pack.manifest.id,
                    packName: pack.manifest.name,
                    characterID: character.id,
                    title: character.displayName,
                    locked: locked
                )
            }
        }
    }
}
