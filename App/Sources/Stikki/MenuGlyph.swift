import AppKit

enum MenuGlyph {
    static func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let body = NSBezierPath(ovalIn: NSRect(x: 3, y: 1.5, width: 12, height: 14))
            body.appendOval(in: NSRect(x: 5.6, y: 8.2, width: 2.4, height: 3.1))
            body.appendOval(in: NSRect(x: 10, y: 8.2, width: 2.4, height: 3.1))
            body.windingRule = .evenOdd
            NSColor.black.setFill()
            body.fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
