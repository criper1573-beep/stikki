import AppKit
import StikkiCore

enum ScreenBridge {
    static func snapshots() -> [ScreenSnapshot] {
        let screens = NSScreen.screens
        return screens.map { screen in
            ScreenSnapshot(
                displayID: screen.stikkiDisplayID,
                visibleFrame: screen.visibleFrame.unitRect,
                fullFrame: screen.frame.unitRect,
                isPrimary: screen == screens.first
            )
        }
    }

    static func likelyFullScreen(ourAppIsFrontmost: Bool) -> Bool {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier
        let active = ourAppIsFrontmost || front
        return snapshots().contains { FullScreenHeuristic.isLikelyFullScreen(screen: $0, ourAppIsFrontmost: active) }
    }
}

extension NSScreen {
    var stikkiDisplayID: UInt32 {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return (deviceDescription[key] as? NSNumber)?.uint32Value ?? 0
    }
}

extension NSRect {
    var unitRect: UnitRect {
        UnitRect(x: origin.x, y: origin.y, width: size.width, height: size.height)
    }
}

extension UnitRect {
    var nsRect: NSRect {
        NSRect(x: x, y: y, width: width, height: height)
    }
}
