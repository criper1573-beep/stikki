import Foundation

public struct PackManifest: Codable, Equatable {
    public var id: String
    public var name: String
    public var version: Int
    public var author: String
    public var free: Bool
    public var characters: [String]
    public var tags: [String]

    public init(id: String, name: String, version: Int, author: String, free: Bool, characters: [String], tags: [String] = []) {
        self.id = id
        self.name = name
        self.version = version
        self.author = author
        self.free = free
        self.characters = characters
        self.tags = tags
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
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, version, author, free, characters, tags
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
    }
}

public struct PackCharacter: Equatable {
    public var id: String
    public var directory: URL
    public var opening: OpeningAnimation?

    public init(id: String, directory: URL, opening: OpeningAnimation?) {
        self.id = id
        self.directory = directory
        self.opening = opening
    }
}

public struct LoadedPack: Equatable {
    public var manifest: PackManifest
    public var root: URL
    public var characters: [PackCharacter]

    public init(manifest: PackManifest, root: URL, characters: [PackCharacter]) {
        self.manifest = manifest
        self.root = root
        self.characters = characters
    }
}

public enum PackLibrary {
    public static func allows(_ pack: PackManifest, isPro: Bool) -> Bool {
        pack.free || isPro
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
            characters.append(PackCharacter(id: name, directory: folder, opening: readOpening(folder.appendingPathComponent("opening.json"))))
        }
        guard !characters.isEmpty else { return nil }
        return LoadedPack(manifest: manifest, root: directory, characters: characters)
    }

    /// Earlier roots win when two packs share an id. Pass the user folder first if imports should override the app.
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
