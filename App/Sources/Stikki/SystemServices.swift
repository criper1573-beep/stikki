import AppKit
import CoreGraphics
import Foundation
import IOKit.ps
import ServiceManagement
import StikkiCore

enum SystemIdle {
    /// One idle query for `kCGAnyInputEventType` (~0). Not a keyboard subscription.
    /// Newer SDKs make `CGEventType(rawValue:)` failable and reject the wildcard, so the bits are restored.
    static func seconds() -> Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInputEventType())
    }

    static func anyInputEventType() -> CGEventType {
        if let typed = CGEventType(rawValue: UInt32.max) {
            return typed
        }
        return unsafeBitCast(UInt32.max, to: CGEventType.self)
    }
}

enum PowerSource {
    static func isOnBattery() -> Bool {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return false }
        guard let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as NSDictionary? else {
                continue
            }
            let state = description[kIOPSPowerSourceStateKey] as? String
            if state == (kIOPSBatteryPowerValue as String) {
                return true
            }
        }
        return false
    }
}

enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Called only from the settings checkbox. Launch does not register.
    static func setEnabled(_ enabled: Bool) throws -> SMAppService.Status {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
        return SMAppService.mainApp.status
    }
}

enum AppLaunch {
    /// Starts the target immediately. The opening flight, if any, is drawn beside this call and never waits on it.
    /// A failure is logged and reported so the sticker can play the alert mood.
    static func open(_ sticker: StickerRecord, completion: @escaping (Bool) -> Void) {
        let finish: (Bool, String?) -> Void = { ok, message in
            if let message { NSLog("%@", message) }
            if Thread.isMainThread {
                completion(ok)
            } else {
                DispatchQueue.main.async { completion(ok) }
            }
        }
        switch sticker.targetKind {
        case .link:
            guard let raw = sticker.linkURL, let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" || scheme == "mailto" else {
                finish(false, "Stikki: ссылка не открывается \(sticker.displayName)")
                return
            }
            let opened = NSWorkspace.shared.open(url)
            finish(opened, opened ? nil : "Stikki: ссылка не открылась \(raw)")
        case .folder, .file:
            if sticker.bookmarkBase64 == nil, let path = sticker.appPath, sticker.targetKind == .folder {
                let url = URL(fileURLWithPath: path)
                let opened = NSWorkspace.shared.open(url)
                finish(opened, opened ? nil : "Stikki: не удалось открыть \(url.path)")
                return
            }
            guard let url = resolve(sticker) else {
                finish(false, "Stikki: нет файла «\(sticker.displayName)»")
                return
            }
            let opened = NSWorkspace.shared.open(url)
            finish(opened, opened ? nil : "Stikki: не удалось открыть \(url.path)")
        case .application:
            let bookmarkURL = bookmarkURLIfExists(sticker)
            let bundleURL = sticker.bundleIdentifier.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            guard let url = AppTarget.resolve(
                bookmarkURL: bookmarkURL,
                path: sticker.appPath,
                bundleURL: bundleURL,
                fileExists: { FileManager.default.fileExists(atPath: $0) }
            ) else {
                finish(false, "Stikki: нет приложения «\(sticker.displayName)»")
                return
            }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { application, error in
                if let error {
                    finish(false, "Stikki: не удалось открыть \(url.path): \(error.localizedDescription)")
                } else if application == nil {
                    finish(false, "Stikki: не удалось открыть \(url.path)")
                } else {
                    finish(true, nil)
                }
            }
        }
    }

    /// A bookmark that points at a moved or deleted app is ignored so the path and bundle id can still launch it.
    static func bookmarkURLIfExists(_ sticker: StickerRecord) -> URL? {
        guard let base64 = sticker.bookmarkBase64, let data = Data(base64Encoded: base64) else { return nil }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ), FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        _ = url.startAccessingSecurityScopedResource()
        return url
    }

    static func resolve(_ sticker: StickerRecord) -> URL? {
        if let base64 = sticker.bookmarkBase64, let data = Data(base64Encoded: base64) {
            var stale = false
            if let url = try? URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            ) {
                _ = url.startAccessingSecurityScopedResource()
                return url
            }
        }
        if let path = sticker.appPath {
            let url = URL(fileURLWithPath: path)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    static func bookmark(for url: URL) -> String? {
        let data = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
        return data?.base64EncodedString()
    }
}

enum AppResources {
    static func dotRiv() -> URL? {
        if let url = Bundle.main.url(forResource: "Dot", withExtension: "riv") { return url }
        if let url = Bundle.main.url(forResource: "Dot", withExtension: "riv", subdirectory: "Resources") { return url }
        if let url = Bundle.module.url(forResource: "Dot", withExtension: "riv", subdirectory: "Resources") { return url }
        return Bundle.module.url(forResource: "Dot", withExtension: "riv")
    }

    /// Imported `.riv` and GIF files. Separate from `Characters` so a case-insensitive disk does not mix them.
    static func importsDirectory() -> URL {
        let directory = supportDirectory().appendingPathComponent("Imports", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// `~/Library/Application Support/Stikki/Characters/<name>/<name>_idle.svg`
    static func dollsDirectory() -> URL {
        let directory = supportDirectory().appendingPathComponent("Characters", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static var devUnlimited: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "devUnlimited")
        #else
        false
        #endif
    }

    static func userPacksDirectory() -> URL {
        let directory = supportDirectory().appendingPathComponent("Packs", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func bundledPacksDirectory() -> URL? {
        if let url = Bundle.main.url(forResource: "Packs", withExtension: nil) { return url }
        let resources = Bundle.main.resourceURL?.appendingPathComponent("Packs", isDirectory: true)
        if let resources, FileManager.default.fileExists(atPath: resources.path) { return resources }
        return nil
    }

    static func packRoots() -> (user: [URL], bundled: [URL]) {
        let bundled = bundledPacksDirectory().map { [$0] } ?? []
        return ([userPacksDirectory()], bundled)
    }

    static func supportDirectory() -> URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Stikki", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
}

enum ApplicationCatalog {
    struct Row: Equatable {
        var name: String
        var bundleIdentifier: String?
        var url: URL
    }

    static func installed() -> [Row] {
        let fileManager = FileManager.default
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
        ]
        var rows: [Row] = []
        for root in roots {
            let items = (try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
            for url in items where url.pathExtension == "app" {
                rows.append(describe(url))
            }
        }
        return rows.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func running() -> [Row] {
        NSWorkspace.shared.runningApplications.compactMap { application in
            guard application.activationPolicy == .regular, let url = application.bundleURL else { return nil }
            return Row(name: application.localizedName ?? url.deletingPathExtension().lastPathComponent, bundleIdentifier: application.bundleIdentifier, url: url)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func describe(_ url: URL) -> Row {
        let plistURL = url.appendingPathComponent("Contents/Info.plist")
        let plist = NSDictionary(contentsOf: plistURL)
        let bundleID = plist?["CFBundleIdentifier"] as? String
        let display = (plist?["CFBundleDisplayName"] as? String) ?? (plist?["CFBundleName"] as? String)
        let name = display ?? url.deletingPathExtension().lastPathComponent
        return Row(name: name, bundleIdentifier: bundleID, url: url)
    }
}

enum FinderDesktopReader {
    static func current() -> (iconSize: Double, textSize: Double) {
        let value = CFPreferencesCopyAppValue("DesktopViewSettings" as CFString, "com.apple.finder" as CFString)
        let settings = value as? [String: Any]
        return FinderDesktop.metrics(from: settings)
    }
}
