import Foundation

/// Fourteen desktop jobs from `docs/product/07_топ_программ_mac.md`, plus `other` for everything else.
public enum AppCategory: String, Codable, CaseIterable, Equatable {
    case messengers
    case browsers
    case files
    case office
    case ai
    case video
    case music
    case code
    case notes
    case calls
    case photo
    case mail
    case games
    case utilities
    case other

    public var titleRU: String {
        switch self {
        case .messengers: return "Мессенджеры"
        case .browsers: return "Браузеры"
        case .files: return "Файлы"
        case .office: return "Офис"
        case .ai: return "ИИ-ассистенты"
        case .video: return "Видео"
        case .music: return "Музыка"
        case .code: return "Код"
        case .notes: return "Заметки"
        case .calls: return "Звонки"
        case .photo: return "Фото и дизайн"
        case .mail: return "Почта"
        case .games: return "Игры"
        case .utilities: return "Утилиты"
        case .other: return "Другое"
        }
    }
}

public enum CategoryTable {
    /// Bundle ids from the product table. Keys are lowercased.
    public static let bundles: [String: AppCategory] = {
        var table: [String: AppCategory] = [:]
        func add(_ id: String, _ category: AppCategory) { table[id.lowercased()] = category }
        add("ru.keepcoder.Telegram", .messengers)
        add("com.tdesktop.Telegram", .messengers)
        add("net.whatsapp.WhatsApp", .messengers)
        add("com.tinyspeck.slackmacgap", .messengers)
        add("com.apple.MobileSMS", .messengers)
        add("com.apple.finder", .files)
        add("com.google.drivefs", .files)
        add("com.microsoft.OneDrive-mac", .files)
        add("com.apple.Safari", .browsers)
        add("com.google.Chrome", .browsers)
        add("ru.yandex.desktop.yandex-browser", .browsers)
        add("org.mozilla.firefox", .browsers)
        add("com.microsoft.edgemac", .browsers)
        add("com.microsoft.Word", .office)
        add("com.microsoft.Excel", .office)
        add("com.microsoft.Powerpoint", .office)
        add("ru.ncloudtech.MyOffice.HomeEdition", .office)
        add("org.libreoffice.script", .office)
        add("org.libreoffice.LibreOffice", .office)
        add("com.lemon.lvoverseas", .video)
        add("com.apple.FinalCut", .video)
        add("com.blackmagic-design.DaVinciResolveLite", .video)
        add("com.blackmagic-design.DaVinciResolve", .video)
        add("org.videolan.vlc", .video)
        add("com.colliderli.iina", .video)
        add("com.microsoft.VSCode", .code)
        add("com.apple.Terminal", .code)
        add("com.googlecode.iterm2", .code)
        add("com.mitchellh.ghostty", .code)
        add("com.apple.dt.Xcode", .code)
        add("com.anthropic.claudefordesktop", .ai)
        add("com.anysphere.sand", .ai)
        add("com.apple.mail", .mail)
        add("com.microsoft.Outlook", .mail)
        add("com.apple.Music", .music)
        add("com.spotify.client", .music)
        add("us.zoom.xos", .calls)
        add("com.hnc.Discord", .calls)
        add("com.apple.FaceTime", .calls)
        add("com.apple.Notes", .notes)
        add("md.obsidian", .notes)
        add("notion.id", .notes)
        add("com.apple.Photos", .photo)
        add("com.figma.Desktop", .photo)
        add("org.blenderfoundation.blender", .photo)
        add("com.valvesoftware.steam", .games)
        add("com.aone.keka", .utilities)
        add("cx.c3.theunarchiver", .utilities)
        return table
    }()

    /// Names used when a build has no bundle id: Telegram, MAX, VK, Яндекс, МойОфис, 1С, Cursor, ChatGPT, Claude.
    public static func category(bundleIdentifier: String?, displayName: String?) -> AppCategory {
        if let bundleIdentifier {
            let key = bundleIdentifier.lowercased()
            if let known = bundles[key] { return known }
        }
        return category(name: displayName) ?? .other
    }

    public static func category(name: String?) -> AppCategory? {
        guard let name else { return nil }
        let folded = fold(name)
        if folded.isEmpty { return nil }
        if let exact = exactNames[folded] { return exact }
        for (needle, category) in containedNames where folded.contains(needle) {
            return category
        }
        return nil
    }

    public static func preferredCharacters(for category: AppCategory) -> [String] {
        switch category {
        case .messengers: return ["kiko", "mochi", "nori"]
        case .browsers: return ["boxy", "mochi"]
        case .files: return ["boxy", "sprout"]
        case .office: return ["mochi", "sprout"]
        case .ai: return ["pip", "boxy", "fuzz"]
        case .video: return ["fuzz", "boxy"]
        case .music: return ["fuzz", "kiko"]
        case .code: return ["boxy", "pip"]
        case .notes: return ["sprout", "mochi"]
        case .calls: return ["kiko", "mochi"]
        case .photo: return ["sprout", "ink", "fuzz"]
        case .mail: return ["mochi", "kiko"]
        case .games: return ["fuzz", "boxy"]
        case .utilities: return ["boxy", "sprout"]
        case .other: return ["mochi", "boxy"]
        }
    }

    public static func suggest(category: AppCategory, available: [String]) -> String? {
        let lookup = Dictionary(uniqueKeysWithValues: available.map { ($0.lowercased(), $0) })
        for candidate in preferredCharacters(for: category) {
            if let found = lookup[candidate] { return found }
        }
        return available.first
    }

    private static let exactNames: [String: AppCategory] = [
        "max": .messengers,
        "vk": .messengers,
        "вк": .messengers,
        "cursor": .code,
        "chatgpt": .ai,
        "claude": .ai,
        "1с": .office,
        "1c": .office,
        "telegram": .messengers,
        "корзина": .files,
        "trash": .files,
    ]

    private static let containedNames: [(String, AppCategory)] = [
        ("telegram", .messengers),
        ("whatsapp", .messengers),
        ("slack", .messengers),
        ("яндекс браузер", .browsers),
        ("yandex browser", .browsers),
        ("яндекс.браузер", .browsers),
        ("safari", .browsers),
        ("chrome", .browsers),
        ("firefox", .browsers),
        ("яндекс музыка", .music),
        ("yandex music", .music),
        ("яндекс.музыка", .music),
        ("spotify", .music),
        ("мойофис", .office),
        ("мой офис", .office),
        ("libreoffice", .office),
        ("powerpoint", .office),
        ("excel", .office),
        ("word", .office),
        ("1с:", .office),
        ("1c:", .office),
        ("capcut", .video),
        ("final cut", .video),
        ("davinci", .video),
        ("visual studio code", .code),
        ("vscode", .code),
        ("iterm", .code),
        ("ghostty", .code),
        ("xcode", .code),
        ("терминал", .code),
        ("terminal", .code),
        ("chatgpt", .ai),
        ("chat gpt", .ai),
        ("claude", .ai),
        ("perplexity", .ai),
        ("gemini", .ai),
        ("grok", .ai),
        ("outlook", .mail),
        ("почта", .mail),
        ("obsidian", .notes),
        ("notion", .notes),
        ("заметки", .notes),
        ("notes", .notes),
        ("figma", .photo),
        ("photoshop", .photo),
        ("lightroom", .photo),
        ("blender", .photo),
        ("фото", .photo),
        ("zoom", .calls),
        ("discord", .calls),
        ("facetime", .calls),
        ("steam", .games),
        ("finder", .files),
        ("яндекс диск", .files),
        ("google drive", .files),
        ("onedrive", .files),
        ("keka", .utilities),
        ("unarchiver", .utilities),
        ("the unarchiver", .utilities),
    ]

    private static func fold(_ name: String) -> String {
        var text = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.hasSuffix(".app") { text.removeLast(4) }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
