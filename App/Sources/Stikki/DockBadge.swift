import AppKit
import ApplicationServices

/// Dock badges, and only when the user has turned the setting on. A missing permission is an empty map.
enum DockBadgeReader {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func prompt() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func countsByBundleID() -> [String: Int] {
        guard AXIsProcessTrusted() else { return [:] }
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return [:] }
        let element = AXUIElementCreateApplication(dock.processIdentifier)
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &raw) == .success, let list = raw as? NSArray else {
            return [:]
        }
        var counts: [String: Int] = [:]
        for item in list {
            let object = item as AnyObject
            guard CFGetTypeID(object) == AXUIElementGetTypeID() else { continue }
            let child = unsafeBitCast(object, to: AXUIElement.self)
            var urlRaw: CFTypeRef?
            AXUIElementCopyAttributeValue(child, kAXURLAttribute as CFString, &urlRaw)
            guard let url = url(from: urlRaw), url.pathExtension.lowercased() == "app" else { continue }
            guard let bundle = Bundle(url: url)?.bundleIdentifier else { continue }
            var statusRaw: CFTypeRef?
            AXUIElementCopyAttributeValue(child, "AXStatusLabel" as CFString, &statusRaw)
            let label = (statusRaw as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty else { continue }
            let digits = label.filter(\.isNumber)
            if let value = Int(digits), value > 0 {
                counts[bundle] = value
            } else {
                counts[bundle] = 1
            }
        }
        return counts
    }

    private static func url(from value: CFTypeRef?) -> URL? {
        if let url = value as? URL { return url }
        if let url = value as? NSURL { return url as URL }
        return nil
    }
}
