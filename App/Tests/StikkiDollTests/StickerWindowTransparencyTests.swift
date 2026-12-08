import AppKit
import XCTest
import StikkiDoll

/// Renders a sticker window and reads the bitmap. A white page backing makes the corners opaque,
/// which is the failure on the code that only called `setDrawsBackground` when the public setter existed.
final class StickerWindowTransparencyTests: XCTestCase {
    func testCornerPixelsOfTheStickerWindowAreClear() {
        let finished = expectation(description: "bitmap")
        let probe = WindowProbe()
        DispatchQueue.main.async {
            probe.start(finished: finished)
        }
        wait(for: [finished], timeout: 20)
        if let failure = probe.failure {
            XCTFail(failure)
        }
    }
}

private final class WindowProbe: NSObject {
    var failure: String?
    private var panel: NSPanel?
    private var timer: Timer?
    private var ticks = 0
    private var lastCorners = ""
    private let side: CGFloat = 180

    func start(finished: XCTestExpectation) {
        NSApplication.shared.setActivationPolicy(.accessory)
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("stikki-clear-\(UUID().uuidString)", isDirectory: true)
        let folder = root.appendingPathComponent("spot", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
              <circle id="body" cx="256" cy="256" r="70" fill="#E23D3D"/>
            </svg>
            """
            try svg.write(to: folder.appendingPathComponent("spot_idle.svg"), atomically: true, encoding: .utf8)
        } catch {
            failure = "не записал SVG: \(error)"
            finished.fulfill()
            return
        }

        let view = VectorDollView(
            frame: NSRect(x: 0, y: 0, width: side, height: side),
            character: "spot",
            directory: folder
        )
        let panel = NSPanel(
            contentRect: NSRect(x: 80, y: 80, width: side, height: side),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.contentView = view
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.isOpaque = false
        panel.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
        let mark = NSView(frame: NSRect(x: 70, y: 70, width: 40, height: 40))
        mark.wantsLayer = true
        mark.layer?.backgroundColor = NSColor(calibratedRed: 0.89, green: 0.12, blue: 0.12, alpha: 1).cgColor
        view.addSubview(mark)
        panel.orderFrontRegardless()
        self.panel = panel

        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] timer in
            guard let self else { return }
            self.ticks += 1
            if let image = self.capture() {
                let corners = self.cornerAlphas(image)
                let center = self.alpha(image, x: image.width / 2, y: image.height / 2)
                self.lastCorners = "углы \(corners), центр \(center), \(image.width)x\(image.height)"
                let clear = corners.allSatisfy { $0 >= 0 && $0 < 0.04 }
                if clear && center > 0.4 {
                    self.finish(timer, panel: panel, root: root, finished: finished, failure: nil)
                    return
                }
            } else {
                self.lastCorners = "кадр пустой"
            }
            if self.ticks >= 32 {
                self.finish(
                    timer,
                    panel: panel,
                    root: root,
                    finished: finished,
                    failure: "альфа углов не 0 или персонаж не нарисовался: \(self.lastCorners)"
                )
            }
        }
    }

    private func finish(_ timer: Timer, panel: NSPanel, root: URL, finished: XCTestExpectation, failure: String?) {
        timer.invalidate()
        self.failure = failure
        panel.close()
        try? FileManager.default.removeItem(at: root)
        finished.fulfill()
    }

    private func capture() -> CGImage? {
        guard let panel else { return nil }
        let windowID = CGWindowID(panel.windowNumber)
        if let image = CGWindowListCreateImage(
            .null,
            .optionIncludingWindow,
            windowID,
            [.boundsIgnoreFraming, .bestResolution]
        ), image.width > 8, image.height > 8 {
            return image
        }
        guard let view = panel.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.cgImage
    }

    private func cornerAlphas(_ image: CGImage) -> [CGFloat] {
        let inset = 4
        let width = image.width
        let height = image.height
        return [
            alpha(image, x: inset, y: inset),
            alpha(image, x: width - 1 - inset, y: inset),
            alpha(image, x: inset, y: height - 1 - inset),
            alpha(image, x: width - 1 - inset, y: height - 1 - inset),
        ]
    }

    private func alpha(_ image: CGImage, x: Int, y: Int) -> CGFloat {
        let rep = NSBitmapImageRep(cgImage: image)
        let px = min(max(0, x), max(0, image.width - 1))
        let py = min(max(0, y), max(0, image.height - 1))
        guard let color = rep.colorAt(x: px, y: py)?.usingColorSpace(.deviceRGB) else { return -1 }
        return color.alphaComponent
    }
}
