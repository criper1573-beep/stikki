import AppKit

/// Level of a window the click landed on, including other apps' windows and the desktop.
/// `kCGWindowLayer` is geometry, not a capture: this does not ask for Screen Recording
/// or Accessibility, and it does not call `CGWindowListCreateImage`.
enum ClickWindowLevel {
    static func of(windowID: Int) -> Int? {
        guard windowID > 0, let cgID = UInt32(exactly: windowID) else { return nil }
        let described = CGWindowListCreateDescriptionFromArray([NSNumber(value: cgID)] as CFArray)
        if let level = layer(described, windowID: windowID) { return level }
        return layer(CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID), windowID: windowID)
    }

    private static func layer(_ list: CFArray?, windowID: Int) -> Int? {
        guard let rows = list as? [NSDictionary] else { return nil }
        for row in rows {
            guard number(row[kCGWindowNumber as String]) == windowID else { continue }
            return number(row[kCGWindowLayer as String])
        }
        return nil
    }

    private static func number(_ value: Any?) -> Int? {
        switch value {
        case let number as Int:
            return number
        case let number as NSNumber:
            return Int(number.int64Value)
        default:
            return nil
        }
    }
}
