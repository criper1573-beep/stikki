import AppKit
import StikkiCore

/// Full-screen flight. The sticker click path does not call `play`; the open animation is the CSS bounce inside the sticker.
enum OpeningOverlay {
    private static var panel: NSPanel?
    private static var timer: Timer?

    static func play(_ shot: OpeningShot) {
        guard shot.duration > 0, shot.kind != .none else { return }
        dismiss()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let window = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        let view = FlightView(frame: screen.frame, shot: shot)
        window.contentView = view
        window.orderFrontRegardless()
        panel = window
        let started = CACurrentMediaTime()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { _ in
            let elapsed = CACurrentMediaTime() - started
            let progress = min(1, elapsed / shot.duration)
            view.progress = progress
            view.needsDisplay = true
            if progress >= 1 { dismiss() }
        }
    }

    static func dismiss() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel = nil
    }
}

private final class FlightView: NSView {
    var progress: Double = 0
    let shot: OpeningShot

    init(frame: NSRect, shot: OpeningShot) {
        self.shot = shot
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { return nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let point = shot.curve.point(at: progress)
        let origin = CGPoint(x: point.x, y: point.y)
        context.saveGState()
        context.translateBy(x: origin.x, y: origin.y)
        context.setFillColor(NSColor(calibratedWhite: 0.12, alpha: 0.92).cgColor)
        context.setStrokeColor(NSColor(calibratedWhite: 0.12, alpha: 0.92).cgColor)
        context.setLineWidth(2.5)
        context.setLineCap(.round)
        drawMark(shot.kind, in: context)
        context.restoreGState()
    }

    private func drawMark(_ kind: OpeningAnimation, in context: CGContext) {
        switch kind {
        case .airplane:
            context.move(to: CGPoint(x: -16, y: -4))
            context.addLine(to: CGPoint(x: 18, y: 0))
            context.addLine(to: CGPoint(x: -16, y: 4))
            context.addLine(to: CGPoint(x: -8, y: 0))
            context.closePath()
            context.fillPath()
        case .globe:
            context.addEllipse(in: CGRect(x: -14, y: -14, width: 28, height: 28))
            context.strokePath()
            context.move(to: CGPoint(x: -14, y: 0))
            context.addLine(to: CGPoint(x: 14, y: 0))
            context.move(to: CGPoint(x: 0, y: -14))
            context.addCurve(to: CGPoint(x: 0, y: 14), control1: CGPoint(x: 8, y: -6), control2: CGPoint(x: 8, y: 6))
            context.strokePath()
        case .magnifier:
            context.addEllipse(in: CGRect(x: -12, y: -4, width: 18, height: 18))
            context.strokePath()
            context.move(to: CGPoint(x: 2, y: -2))
            context.addLine(to: CGPoint(x: 12, y: -14))
            context.strokePath()
        case .sheet:
            context.addRect(CGRect(x: -12, y: -16, width: 24, height: 30))
            context.strokePath()
            for y in stride(from: -6, through: 8, by: 6) {
                context.move(to: CGPoint(x: -7, y: CGFloat(y)))
                context.addLine(to: CGPoint(x: 7, y: CGFloat(y)))
            }
            context.strokePath()
        case .spark:
            for index in 0..<8 {
                let angle = Double(index) / 8 * Double.pi * 2
                context.move(to: .zero)
                context.addLine(to: CGPoint(x: CGFloat(cos(angle) * 16), y: CGFloat(sin(angle) * 16)))
            }
            context.strokePath()
        case .clapper:
            context.addRect(CGRect(x: -16, y: -8, width: 32, height: 18))
            context.fillPath()
            context.setFillColor(NSColor.white.cgColor)
            context.addRect(CGRect(x: -16, y: 6, width: 10, height: 6))
            context.fillPath()
        case .note:
            context.addEllipse(in: CGRect(x: -12, y: -14, width: 10, height: 8))
            context.fillPath()
            context.move(to: CGPoint(x: -3, y: -8))
            context.addLine(to: CGPoint(x: -3, y: 14))
            context.addLine(to: CGPoint(x: 10, y: 10))
            context.strokePath()
        case .code:
            let text = "</>" as NSString
            text.draw(at: CGPoint(x: -16, y: -8), withAttributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 16, weight: .bold),
                .foregroundColor: NSColor(calibratedWhite: 0.12, alpha: 0.92),
            ])
        case .pencil:
            context.move(to: CGPoint(x: -14, y: -14))
            context.addLine(to: CGPoint(x: 12, y: 12))
            context.move(to: CGPoint(x: 8, y: 8))
            context.addLine(to: CGPoint(x: 14, y: 14))
            context.strokePath()
        case .handset:
            context.addRect(CGRect(x: -16, y: -6, width: 32, height: 12))
            context.strokePath()
        case .brush:
            context.addEllipse(in: CGRect(x: -6, y: -6, width: 10, height: 10))
            context.addEllipse(in: CGRect(x: 4, y: 6, width: 7, height: 7))
            context.addEllipse(in: CGRect(x: -14, y: 4, width: 6, height: 6))
            context.fillPath()
        case .envelope:
            context.addRect(CGRect(x: -16, y: -10, width: 32, height: 20))
            context.move(to: CGPoint(x: -16, y: 10))
            context.addLine(to: CGPoint(x: 0, y: -2))
            context.addLine(to: CGPoint(x: 16, y: 10))
            context.strokePath()
        case .gamepad:
            context.addRect(CGRect(x: -18, y: -10, width: 36, height: 18))
            context.strokePath()
            context.addEllipse(in: CGRect(x: 4, y: -3, width: 5, height: 5))
            context.strokePath()
        case .wrench:
            context.addEllipse(in: CGRect(x: -14, y: 2, width: 12, height: 12))
            context.strokePath()
            context.move(to: CGPoint(x: -4, y: 6))
            context.addLine(to: CGPoint(x: 14, y: -12))
            context.strokePath()
        case .rocket:
            context.move(to: CGPoint(x: 0, y: 16))
            context.addLine(to: CGPoint(x: 8, y: -8))
            context.addLine(to: CGPoint(x: 0, y: -2))
            context.addLine(to: CGPoint(x: -8, y: -8))
            context.closePath()
            context.fillPath()
        case .none:
            break
        }
    }
}

enum SpeechBubble {
    static func show(_ text: String, near frame: NSRect) -> NSPanel {
        let width: CGFloat = min(220, max(80, CGFloat(text.count) * 7 + 24))
        let panel = NSPanel(
            contentRect: NSRect(x: frame.midX - width / 2, y: frame.maxY + 8, width: width, height: 36),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        // `isFloatingPanel` overwrites `level` (true → 3, false → 0). Set it first.
        // One above desktop icons: over the sticker and the wallpaper, under every normal window.
        // Peek, stay-on-top, and stickers-above-windows do not raise a phrase.
        panel.isFloatingPanel = false
        panel.level = NSWindow.Level(rawValue: SpeechBubbleLevel.resolve(
            desktopIconLevel: Int(CGWindowLevelForKey(.desktopIconWindow)),
            normalWindowLevel: Int(CGWindowLevelForKey(.normalWindow))
        ))
        // Desktops only. `fullScreenAuxiliary` is what would carry the phrase into a fullscreen space.
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .stationary]
        let label = NSTextField(labelWithString: text)
        label.frame = NSRect(x: 8, y: 8, width: width - 16, height: 20)
        label.alignment = .center
        label.font = .systemFont(ofSize: 12)
        let background = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 36))
        background.wantsLayer = true
        background.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.95).cgColor
        background.layer?.cornerRadius = 10
        background.addSubview(label)
        panel.contentView = background
        panel.orderFrontRegardless()
        return panel
    }
}
