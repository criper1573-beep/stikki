import AppKit
import CoreGraphics
import Foundation
import ImageIO
import Metal
import MetalKit
import QuartzCore
import RiveRuntime
import StikkiCore
import StikkiDoll

/// Hosts either a Rive view or a GIF/APNG and answers hit tests.
/// Rive files are driven through `RiveControls`: legacy state-machine inputs, or View Model properties
/// on the instance `enableAutoBind` bound to state machine `Life`. The artboard is always `Sticker`.
final class StickerCanvas: NSView {
    var onDrop: (([URL]) -> Void)?
    var onDollFailed: (() -> Void)?
    private var surface: CharacterSurface?
    /// Height reserved under the character for the Finder-style label. Hits in this strip pass through.
    var labelStrip: CGFloat = 0
    private let fallback = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.isOpaque = false
        registerForDraggedTypes([.fileURL])
        fallback.alignment = .center
        fallback.textColor = .secondaryLabelColor
        fallback.isHidden = true
        addSubview(fallback)
    }

    required init?(coder: NSCoder) { return nil }

    override var isOpaque: Bool { false }

    func load(_ source: CharacterSource, dollDirectory: URL? = nil) {
        surface?.removeFromSuperview()
        surface = nil
        fallback.isHidden = true
        switch source.kind {
        case .builtinRive:
            guard let url = AppResources.dotRiv(), let data = try? Data(contentsOf: url) else {
                showFallback("Нет Dot.riv")
                return
            }
            installRive(data)
        case .riveFile:
            guard let path = source.path, let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
                showFallback("Нет файла .riv")
                return
            }
            installRive(data)
        case .gif:
            let view = GifCharacterView(frame: bounds)
            view.idle.load(source.path)
            view.hover.load(source.hoverPath)
            view.click.load(source.clickPath)
            if view.idle.frames.isEmpty {
                showFallback("GIF не открылся")
                return
            }
            install(view)
        case .vectorDoll:
            let name = source.path ?? ""
            let directory = dollDirectory ?? AppResources.dollsDirectory().appendingPathComponent(name, isDirectory: true)
            guard DollFiles.resolve(
                directory: directory,
                character: name,
                mood: .idle,
                fileExists: { FileManager.default.fileExists(atPath: $0.path) }
            ) != nil else {
                NSLog("Stikki: не открылся SVG %@", name)
                showFallback("Нет \(name)_idle.svg")
                onDollFailed?()
                return
            }
            let doll = VectorDollView(frame: bounds, character: name, directory: directory)
            doll.onMissing = { [weak self] in self?.onDollFailed?() }
            install(doll)
        }
    }

    func apply(look: LookVector, hovering: Bool, mood: Mood, click: Bool) {
        surface?.apply(look: look, hovering: hovering, mood: mood, click: click)
    }

    func setAnimating(_ animating: Bool, fps: Double) {
        surface?.setAnimating(animating, framesPerSecond: fps)
    }

    func advance(dt: Double) {
        surface?.advance(dt: dt)
    }

    func accepts(local: NSPoint) -> Bool {
        guard let surface, surface.frame.contains(local) else { return false }
        let point = convert(local, to: surface)
        return surface.isOpaque(at: point)
    }

    func playOpenBounce() {
        (surface as? VectorDollView)?.playOpenBounce()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        accepts(local: point) ? self : nil
    }

    override func layout() {
        super.layout()
        let strip = min(max(0, labelStrip), bounds.height * 0.45)
        let character = NSRect(x: 0, y: strip, width: bounds.width, height: max(1, bounds.height - strip))
        surface?.frame = character
        fallback.frame = character.insetBy(dx: 8, dy: character.height * 0.35)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [NSURL], !urls.isEmpty else {
            return false
        }
        onDrop?(urls.map { $0 as URL })
        return true
    }

    private func installRive(_ data: Data) {
        do {
            let view = try RiveCharacterView(frame: bounds, data: data)
            install(view)
        } catch {
            showFallback("Rive не открылся")
        }
    }

    private func install(_ view: CharacterSurface) {
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        addSubview(view)
        surface = view
    }

    private func showFallback(_ text: String) {
        fallback.stringValue = text
        fallback.isHidden = false
    }
}

protocol CharacterSurface: NSView {
    func apply(look: LookVector, hovering: Bool, mood: Mood, click: Bool)
    func setAnimating(_ animating: Bool, framesPerSecond: Double)
    func isOpaque(at local: NSPoint) -> Bool
    func advance(dt: Double)
}

extension CharacterSurface {
    func advance(dt: Double) {}
}

extension VectorDollView: CharacterSurface {}

private final class RiveCharacterView: NSView, CharacterSurface {
    private let viewModel: RiveViewModel
    private let controls: RiveControls
    private let riveView: RiveView

    init(frame: NSRect, data: Data) throws {
        let file = try RiveFile(data: data, loadCdn: false)
        let model = RiveModel(riveFile: file)
        // Name, not the file default: a free-plan export may list a watermark artboard first.
        viewModel = RiveViewModel(
            model,
            stateMachineName: RiveStandard.stateMachineName,
            fit: .contain,
            alignment: .center,
            autoPlay: true,
            artboardName: RiveStandard.artboardName
        )
        controls = makeRiveControls(for: viewModel)
        riveView = viewModel.createRiveView()
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        if let metal = riveView as? MTKView {
            metal.clearColor = MTLClearColorMake(0, 0, 0, 0)
            metal.layer?.isOpaque = false
            metal.layer?.backgroundColor = NSColor.clear.cgColor
        }
        riveView.frame = bounds
        riveView.autoresizingMask = [.width, .height]
        addSubview(riveView)
    }

    required init?(coder: NSCoder) { return nil }

    func apply(look: LookVector, hovering: Bool, mood: Mood, click: Bool) {
        controls.setLook(look)
        controls.setHover(hovering)
        controls.setMood(mood)
        if click { controls.click() }
    }

    private var playing = false
    private var appliedRate: Float = -1

    func setAnimating(_ animating: Bool, framesPerSecond: Double) {
        if animating {
            let rate = Float(max(1, framesPerSecond))
            if appliedRate != rate {
                appliedRate = rate
                viewModel.setPreferredFrameRateRange(
                    preferredFrameRateRange: CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
                )
            }
            if !playing {
                viewModel.play()
                playing = true
            }
        } else if playing {
            viewModel.pause()
            playing = false
        }
    }

    func isOpaque(at local: NSPoint) -> Bool {
        let center = LookPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) * 0.42
        return HitTest.circle(point: LookPoint(x: local.x, y: local.y), center: center, radius: radius)
    }
}

private final class GifCharacterView: NSView, CharacterSurface {
    let idle = GifSequence()
    let hover = GifSequence()
    let click = GifSequence()
    private var tilt: CGFloat = 0
    private var hovering = false
    private var clickLeft: Double = 0
    private var gridCache: [Int: AlphaGrid] = [:]

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) { return nil }

    func apply(look: LookVector, hovering: Bool, mood: Mood, click: Bool) {
        _ = mood
        tilt = CGFloat(GifPose.tiltDegrees(lookX: look.x))
        self.hovering = hovering
        if click, !self.click.frames.isEmpty {
            clickLeft = self.click.duration
            self.click.reset()
        }
        needsDisplay = true
    }

    func setAnimating(_ animating: Bool, framesPerSecond: Double) {
        _ = framesPerSecond
        if !animating { needsDisplay = false }
    }

    func advance(dt: Double) {
        if clickLeft > 0 {
            click.advance(dt)
            clickLeft = max(0, clickLeft - dt)
        } else if hovering, !hover.frames.isEmpty {
            hover.advance(dt)
        } else {
            idle.advance(dt)
        }
        needsDisplay = true
    }

    func isOpaque(at local: NSPoint) -> Bool {
        guard let image = currentImage(), let grid = grid(for: image) else { return true }
        let dx = local.x - bounds.midX
        let dy = local.y - bounds.midY
        let radians = -tilt * .pi / 180
        let cosR = cos(radians)
        let sinR = sin(radians)
        let x = bounds.midX + dx * cosR - dy * sinR
        let y = bounds.midY + dx * sinR + dy * cosR
        guard bounds.width > 0, bounds.height > 0 else { return true }
        return grid.isOpaque(nx: x / bounds.width, ny: y / bounds.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image = currentImage() else { return }
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.rotate(by: tilt * .pi / 180)
        context.translateBy(x: -bounds.midX, y: -bounds.midY)
        context.draw(image, in: bounds)
        context.restoreGState()
    }

    private func currentImage() -> CGImage? {
        if clickLeft > 0, let image = click.current { return image }
        if hovering, let image = hover.current { return image }
        return idle.current
    }

    private func grid(for image: CGImage) -> AlphaGrid? {
        let key = Int(bitPattern: Unmanaged.passUnretained(image).toOpaque())
        if let cached = gridCache[key] { return cached }
        guard let made = AlphaGrid.make(image) else { return nil }
        gridCache[key] = made
        return made
    }
}

private struct AlphaGrid {
    var width: Int
    var height: Int
    var alpha: [UInt8]

    func isOpaque(nx: CGFloat, ny: CGFloat) -> Bool {
        guard width > 0, height > 0, nx >= 0, ny >= 0, nx <= 1, ny <= 1 else { return false }
        let px = min(width - 1, max(0, Int(nx * CGFloat(width))))
        let py = min(height - 1, max(0, Int(ny * CGFloat(height))))
        guard px >= 0, py >= 0 else { return false }
        return alpha[py * width + px] > 16
    }

    static func make(_ image: CGImage) -> AlphaGrid? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0, width < 8_000, height < 8_000 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drew = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drew else { return nil }
        var alpha = [UInt8](repeating: 0, count: width * height)
        for index in 0..<(width * height) {
            alpha[index] = pixels[index * 4 + 3]
        }
        return AlphaGrid(width: width, height: height, alpha: alpha)
    }
}

final class GifSequence {
    struct Frame {
        var image: CGImage
        var duration: Double
    }

    private(set) var frames: [Frame] = []
    private var index = 0
    private var accumulator = 0.0

    var current: CGImage? { frames.isEmpty ? nil : frames[index].image }
    var duration: Double { frames.reduce(0) { $0 + $1.duration } }

    func load(_ path: String?) {
        frames = []
        index = 0
        accumulator = 0
        guard let path else { return }
        let url = URL(fileURLWithPath: path)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
        let count = CGImageSourceGetCount(source)
        frames = (0..<count).compactMap { item in
            guard let image = CGImageSourceCreateImageAtIndex(source, item, nil) else { return nil }
            return Frame(image: image, duration: GifSequence.delay(source, index: item))
        }
    }

    func reset() {
        index = 0
        accumulator = 0
    }

    func advance(_ dt: Double) {
        guard frames.count > 1, dt > 0 else { return }
        accumulator += dt
        var guardrail = 0
        while accumulator >= frames[index].duration, guardrail < 32 {
            accumulator -= frames[index].duration
            index = (index + 1) % frames.count
            guardrail += 1
        }
    }

    private static func delay(_ source: CGImageSource, index: Int) -> Double {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] else {
            return 0.08
        }
        if let gif = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
            let value = (gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                ?? (gif[kCGImagePropertyGIFDelayTime] as? Double)
                ?? 0.08
            return value < 0.02 ? 0.1 : value
        }
        if let png = properties[kCGImagePropertyPNGDictionary] as? [CFString: Any] {
            let value = (png[kCGImagePropertyAPNGUnclampedDelayTime] as? Double)
                ?? (png[kCGImagePropertyAPNGDelayTime] as? Double)
                ?? 0.08
            return value < 0.02 ? 0.1 : value
        }
        return 0.08
    }
}

/// One clock for every sticker. `NSView.displayLink` does not fire for a non-key panel at
/// desktop level, so the pump is a CVDisplayLink (or a timer if that link cannot start).
/// Occlusion does not stop it: WebKit was freezing the sleepy pose.
final class FrameDriver: NSObject {
    var onFrame: (() -> Void)?
    private(set) var isRunning = false
    private var cvLink: CVDisplayLink?
    private var timer: Timer?
    private var framesPerSecond: Double = 30
    private var pump = FramePump(framesPerSecond: 30)

    func setFramesPerSecond(_ fps: Double) {
        let next = max(1, fps)
        guard next != framesPerSecond else { return }
        framesPerSecond = next
        pump.framesPerSecond = next
        timer?.invalidate()
        if timer != nil {
            timer = makeTimer()
        }
    }

    func start() {
        guard !isRunning else { return }
        pump = FramePump(framesPerSecond: framesPerSecond)
        if startCVLink() {
            isRunning = true
            return
        }
        timer = makeTimer()
        isRunning = true
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let cvLink {
            CVDisplayLinkStop(cvLink)
            self.cvLink = nil
        }
        isRunning = false
    }

    private func makeTimer() -> Timer {
        let timer = Timer(timeInterval: 1 / max(framesPerSecond, 1), repeats: true) { [weak self] _ in
            self?.step(occluded: true)
        }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    private func startCVLink() -> Bool {
        var link: CVDisplayLink?
        guard CVDisplayLinkCreateWithActiveCGDisplays(&link) == kCVReturnSuccess, let link else { return false }
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        CVDisplayLinkSetOutputCallback(link, frameDriverOutput, pointer)
        guard CVDisplayLinkStart(link) == kCVReturnSuccess else { return false }
        cvLink = link
        return true
    }

    /// Visible to the display-link callback in this file. One callback serves every sticker.
    fileprivate func step(occluded: Bool) {
        guard pump.tick(at: CACurrentMediaTime(), occluded: occluded) else { return }
        onFrame?()
    }
}

/// The C callback must not capture `FrameDriver` (it is not `Sendable`). Only the raw pointer
/// crosses to the main queue, and the object is resolved there.
private func frameDriverOutput(
    _ displayLink: CVDisplayLink,
    _ inNow: UnsafePointer<CVTimeStamp>,
    _ inOutputTime: UnsafePointer<CVTimeStamp>,
    _ flagsIn: CVOptionFlags,
    _ flagsOut: UnsafeMutablePointer<CVOptionFlags>,
    _ userInfo: UnsafeMutableRawPointer?
) -> CVReturn {
    let bits = UInt(bitPattern: userInfo)
    DispatchQueue.main.async {
        guard let raw = UnsafeMutableRawPointer(bitPattern: bits) else { return }
        let driver = Unmanaged<FrameDriver>.fromOpaque(raw).takeUnretainedValue()
        driver.step(occluded: true)
    }
    return kCVReturnSuccess
}
