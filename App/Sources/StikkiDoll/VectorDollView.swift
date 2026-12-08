import AppKit
import ObjectiveC
import WebKit
import StikkiCore

/// SVG doll in a transparent web view. Motion numbers come from StikkiCore; WebKit only draws.
public final class VectorDollView: NSView, WKNavigationDelegate {
    private let character: String
    private let directory: URL
    private let webView: WKWebView
    private let bridge = DollBridge()
    private var pageReady = false
    private var animating = true
    private var look = LookVector(x: 0, y: 0)
    private var hovering = false
    private var hoverBegan: CFTimeInterval?
    private var mood: Mood = .idle
    private var clickStarted: CFTimeInterval?
    private var blinkClock: BlinkClock
    private var front = "layerA"
    private var incoming: String?
    private var fadeStarted: CFTimeInterval = 0
    private var shownURL: URL?
    private var eye = EyeBox.zero
    private var maxTravel: Double = 0
    private var mask: [UInt8] = []
    private var measuredSize = CGSize.zero
    private var loadedHTML = false
    private var reportedMissing = false
    public var onMissing: (() -> Void)?

    public override var isOpaque: Bool { false }

    public init(frame: NSRect, character: String, directory: URL) {
        self.character = character
        self.directory = directory
        let controller = WKUserContentController()
        controller.addUserScript(WKUserScript(source: VectorDollPage.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.processPool = WKProcessPool()
        WebKitOcclusion.disable(on: configuration.preferences)
        webView = ClearWebView(frame: frame, configuration: configuration)
        blinkClock = BlinkClock(now: CACurrentMediaTime(), unit: Double.random(in: 0...1))
        super.init(frame: frame)
        bridge.owner = self
        controller.add(bridge, name: "doll")
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
        WebKitBackground.prepare(webView)
        webView.navigationDelegate = self
        webView.allowsMagnification = false
        webView.allowsBackForwardNavigationGestures = false
        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        addSubview(webView)
    }

    public required init?(coder: NSCoder) { return nil }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        WebKitBackground.prepare(webView)
        loadPageIfNeeded()
    }

    private func loadPageIfNeeded() {
        guard !loadedHTML, bounds.width > 1, bounds.height > 1 else { return }
        loadedHTML = true
        WebKitBackground.prepare(webView)
        webView.loadHTMLString(VectorDollPage.html, baseURL: directory)
    }

    public func playOpenBounce() {
        webView.evaluateJavaScript("window.stikki&&window.stikki.bounce()", completionHandler: nil)
    }

    public func apply(look: LookVector, hovering: Bool, mood: Mood, click: Bool) {
        self.look = look
        self.hovering = hovering
        self.mood = mood
        if click { clickStarted = CACurrentMediaTime() }
    }

    public func setAnimating(_ animating: Bool, framesPerSecond: Double) {
        _ = framesPerSecond
        self.animating = animating
    }

    public func isOpaque(at local: NSPoint) -> Bool {
        guard bounds.width > 1, bounds.height > 1 else { return false }
        if mask.count >= AlphaMask.side * AlphaMask.side {
            let nx = local.x / bounds.width
            let ny = 1 - (local.y / bounds.height)
            return AlphaMask.contains(mask, nx: nx, ny: ny)
        }
        let center = LookPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) * 0.42
        return HitTest.circle(point: LookPoint(x: local.x, y: local.y), center: center, radius: radius)
    }

    public func advance(dt: Double) {
        _ = dt
        guard animating, pageReady else { return }
        let now = CACurrentMediaTime()
        syncMood(now: now)
        if hovering {
            if hoverBegan == nil { hoverBegan = now }
        } else {
            hoverBegan = nil
        }
        let clickProgress = progress(from: clickStarted, duration: DollMotion.clickDuration, now: now)
        if let start = clickStarted, now - start >= DollMotion.clickDuration { clickStarted = nil }
        let blink = blinkClock.amount(at: now, unit: { Double.random(in: 0...1) })
        let shift: PupilShift
        if maxTravel > 0 {
            shift = PupilMath.shift(look: look, maxTravel: maxTravel)
        } else {
            shift = PupilMath.shift(
                look: look,
                eyeWidth: eye.eyeWidth,
                eyeHeight: eye.eyeHeight,
                pupilWidth: eye.pupilWidth,
                pupilHeight: eye.pupilHeight
            )
        }
        let scale = DollMotion.characterScale(hovering: hovering, clickProgress: clickProgress)
        let elapsedHop = hoverBegan.map { now - $0 } ?? -1
        let lift = DollMotion.hoverLiftFraction(elapsed: elapsedHop) * bounds.height
        let breath = DollMotion.breathScale(time: now)
        let (visible, opacity) = fade(now: now)
        let script = """
        if (window.stikki) {
          window.stikki.show('\(visible)', \(Self.num(opacity)));
          window.stikki.apply({
            pupilX: \(Self.num(shift.x)),
            pupilY: \(Self.num(-shift.y)),
            sx: \(Self.num(scale.x)),
            sy: \(Self.num(scale.y)),
            lift: \(Self.num(lift)),
            breath: \(Self.num(breath)),
            blink: \(Self.num(blink))
          });
        }
        """
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        WebKitBackground.prepare(webView)
        pageReady = true
        shownURL = nil
        syncMood(now: CACurrentMediaTime())
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        if navigationAction.targetFrame?.isMainFrame == false {
            decisionHandler(.cancel)
            return
        }
        if !pageReady {
            decisionHandler(.allow)
            return
        }
        decisionHandler(.cancel)
    }

    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        nil
    }

    public override func layout() {
        super.layout()
        webView.frame = bounds
        loadPageIfNeeded()
        guard pageReady, bounds.width > 1, bounds.size != measuredSize else { return }
        measuredSize = bounds.size
        webView.evaluateJavaScript("window.stikki&&window.stikki.remeasure()", completionHandler: nil)
    }

    fileprivate func updateMeasures(_ body: Any) {
        guard let dict = body as? [String: Any] else { return }
        let sample = EyeBox(
            eyeWidth: Self.number(dict["eyeW"]),
            eyeHeight: Self.number(dict["eyeH"]),
            pupilWidth: Self.number(dict["pupilW"]),
            pupilHeight: Self.number(dict["pupilH"])
        )
        if sample.eyeWidth > 1, sample.eyeHeight > 1 {
            eye = sample
        }
        let travel = Self.number(dict["maxTravel"])
        if travel > 0 { maxTravel = travel }
        if let values = dict["mask"] as? [Any], values.count >= AlphaMask.side * AlphaMask.side {
            var next = [UInt8](repeating: 0, count: AlphaMask.side * AlphaMask.side)
            for index in 0..<next.count {
                let raw = (values[index] as? NSNumber)?.intValue ?? (values[index] as? Int ?? 0)
                next[index] = UInt8(min(255, max(0, raw)))
            }
            mask = next
        }
    }

    private func syncMood(now: CFTimeInterval) {
        guard let url = DollFiles.resolve(
            directory: directory,
            character: character,
            mood: mood,
            fileExists: { FileManager.default.fileExists(atPath: $0.path) }
        ) else {
            reportMissing("нет файла")
            return
        }
        if url == shownURL { return }
        guard let svg = try? String(contentsOf: url, encoding: .utf8) else {
            reportMissing(url.path)
            return
        }
        if shownURL == nil {
            push(svg, into: "layerA")
            front = "layerA"
            incoming = nil
            shownURL = url
            webView.evaluateJavaScript("window.stikki&&window.stikki.show('layerA', 1)", completionHandler: nil)
            return
        }
        let target = front == "layerA" ? "layerB" : "layerA"
        push(svg, into: target)
        incoming = target
        fadeStarted = now
        shownURL = url
    }

    private func reportMissing(_ detail: String) {
        guard !reportedMissing else { return }
        reportedMissing = true
        NSLog("Stikki: не открылся SVG %@: %@", character, detail)
        onMissing?()
    }

    private func push(_ svg: String, into layer: String) {
        let literal = Self.jsString(SVGSanitizer.sanitize(SVGFrame.fitted(svg)))
        webView.evaluateJavaScript("window.stikki&&window.stikki.setLayer('\(layer)', \(literal))", completionHandler: nil)
    }

    private func fade(now: CFTimeInterval) -> (String, Double) {
        guard let incoming else { return (front, 1) }
        let opacity = DollMotion.incomingOpacity(elapsed: now - fadeStarted)
        if opacity >= 1 {
            front = incoming
            self.incoming = nil
            return (front, 1)
        }
        return (incoming, opacity)
    }

    private func progress(from start: CFTimeInterval?, duration: Double, now: CFTimeInterval) -> Double {
        guard let start, duration > 0 else { return 0 }
        let value = (now - start) / duration
        if value <= 0 { return 0 }
        if value >= 1 { return 1 }
        return value
    }

    private static func num(_ value: Double) -> String {
        let safe = value.isFinite ? value : 0
        return String(format: "%.5f", locale: Locale(identifier: "en_US_POSIX"), safe)
    }

    private static func number(_ value: Any?) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let number = value as? Double { return number }
        return 0
    }

    private static func jsString(_ text: String) -> String {
        guard let data = try? JSONEncoder().encode(text), let literal = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return literal
    }
}

final class ClearWebView: WKWebView {
    override var isOpaque: Bool { false }
}

enum WebKitBackground {
    /// `drawsBackground` is private. The public selector is absent, so the old
    /// `responds(to: setDrawsBackground:)` check never turned the white backing off.
    static func prepare(_ webView: WKWebView) {
        webView.wantsLayer = true
        webView.layer?.isOpaque = false
        webView.layer?.backgroundColor = NSColor.clear.cgColor
        webView.underPageBackgroundColor = .clear
        turnOffDrawsBackground(webView)
        strip(webView)
    }

    private static func turnOffDrawsBackground(_ webView: WKWebView) {
        let names = ["_setDrawsBackground:", "setDrawsBackground:"]
        if names.contains(where: { webView.responds(to: NSSelectorFromString($0)) }) {
            webView.setValue(false, forKey: "drawsBackground")
        }
        for name in names {
            let selector = NSSelectorFromString(name)
            guard webView.responds(to: selector),
                  let method = class_getInstanceMethod(type(of: webView), selector) else { continue }
            typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
            unsafeBitCast(method_getImplementation(method), to: Setter.self)(webView, selector, false)
            return
        }
    }

    private static func strip(_ view: NSView) {
        if let effect = view as? NSVisualEffectView, effect.subviews.isEmpty {
            effect.alphaValue = 0
            effect.isHidden = true
        }
        if let scroll = view as? NSScrollView {
            scroll.drawsBackground = false
            scroll.backgroundColor = .clear
            scroll.contentView.drawsBackground = false
            scroll.contentView.backgroundColor = .clear
            scroll.hasVerticalScroller = false
            scroll.hasHorizontalScroller = false
        }
        view.wantsLayer = true
        view.layer?.isOpaque = false
        view.layer?.backgroundColor = NSColor.clear.cgColor
        for subview in view.subviews {
            strip(subview)
        }
    }
}

enum WebKitOcclusion {
    /// A non-key panel at desktop level is treated as covered, and WebKit then stops painting.
    static func disable(on preferences: WKPreferences) {
        let selector = NSSelectorFromString("_setWebViewOcclusionDetectionEnabled:")
        guard preferences.responds(to: selector),
              let method = class_getInstanceMethod(type(of: preferences), selector)
        else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
        let function = unsafeBitCast(method_getImplementation(method), to: Setter.self)
        function(preferences, selector, false)
    }
}

private struct EyeBox {
    var eyeWidth: Double
    var eyeHeight: Double
    var pupilWidth: Double
    var pupilHeight: Double
    static let zero = EyeBox(eyeWidth: 0, eyeHeight: 0, pupilWidth: 0, pupilHeight: 0)
}

@MainActor
private final class DollBridge: NSObject, WKScriptMessageHandler {
    weak var owner: VectorDollView?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        owner?.updateMeasures(message.body)
    }
}

private enum VectorDollPage {
    static let script = """
    (function () {
      function fitSVG(node) {
        var root = node.querySelector('svg');
        if (!root) return;
        root.removeAttribute('width');
        root.removeAttribute('height');
        root.setAttribute('preserveAspectRatio', 'xMidYMid meet');
        root.style.position = 'absolute';
        root.style.left = '0';
        root.style.top = '0';
        root.style.width = '100%';
        root.style.height = '100%';
        root.style.overflow = 'visible';
        var crisp = (root.getAttribute('shape-rendering') || '').toLowerCase() === 'crispedges';
        if (crisp) {
          root.style.setProperty('image-rendering', 'crisp-edges');
          root.style.setProperty('image-rendering', 'pixelated');
          root.style.setProperty('shape-rendering', 'crispEdges');
        }
        if (document.scrollingElement) {
          document.scrollingElement.scrollTop = 0;
          document.scrollingElement.scrollLeft = 0;
        }
      }
      function layer(id) { return document.getElementById(id); }
      function svgRoot(id) {
        var node = layer(id);
        return node ? node.querySelector('svg') : null;
      }
      function byId(root, id) {
        if (!root) return null;
        return root.querySelector('#' + id);
      }
      function clearMotion(root) {
        if (!root) return;
        ['character','body','eyes','pupilL','pupilR','lidLTop','lidLBottom','lidRTop','lidRBottom'].forEach(function (id) {
          var node = byId(root, id);
          if (node) node.style.transform = 'none';
        });
      }
      function measure(which) {
        var root = svgRoot(which);
        clearMotion(root);
        var eye = byId(root, 'eyeL') || byId(root, 'eyeR');
        var pupil = byId(root, 'pupilL') || byId(root, 'pupilR');
        var payload = { layer: which, eyeW: 0, eyeH: 0, pupilW: 0, pupilH: 0 };
        if (eye && pupil) {
          var e = eye.getBoundingClientRect();
          var p = pupil.getBoundingClientRect();
          payload.eyeW = e.width;
          payload.eyeH = e.height;
          payload.pupilW = p.width;
          payload.pupilH = p.height;
          var travel = parseFloat(pupil.getAttribute('data-max-travel')) || 5;
          var box = root.viewBox && root.viewBox.baseVal && root.viewBox.baseVal.width ? root.viewBox.baseVal.width : 512;
          var scale = root.getBoundingClientRect().width / box;
          payload.maxTravel = travel * scale;
        }
        function deliver(body) {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.doll) {
            window.webkit.messageHandlers.doll.postMessage(body);
          }
        }
        if (which === 'layerA' && root) {
          try {
            var xml = new XMLSerializer().serializeToString(root);
            var img = new Image();
            img.onload = function () {
              var canvas = document.createElement('canvas');
              canvas.width = 64; canvas.height = 64;
              var ctx = canvas.getContext('2d');
              ctx.clearRect(0, 0, 64, 64);
              ctx.drawImage(img, 0, 0, 64, 64);
              var pixels = ctx.getImageData(0, 0, 64, 64).data;
              var alpha = [];
              for (var i = 3; i < pixels.length; i += 4) alpha.push(pixels[i]);
              payload.mask = alpha;
              deliver(payload);
            };
            img.onerror = function () { deliver(payload); };
            img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(xml);
          } catch (error) { deliver(payload); }
        } else {
          deliver(payload);
        }
      }
      function placePupil(root, id, x, y) {
        var pupil = byId(root, id);
        if (!pupil) return;
        pupil.style.transformBox = 'fill-box';
        pupil.style.transformOrigin = 'center';
        pupil.style.transform = 'translate(' + x + 'px,' + y + 'px)';
      }
      function applyTo(root, state) {
        if (!root) return;
        var character = byId(root, 'character');
        if (character && !character.classList.contains('open-bounce')) {
          character.style.transformBox = 'fill-box';
          character.style.transformOrigin = 'center bottom';
          character.style.transform = 'translateY(' + (-state.lift) + 'px) scale(' + state.sx + ',' + state.sy + ')';
        }
        var body = byId(root, 'body');
        if (body) {
          body.style.transformBox = 'fill-box';
          body.style.transformOrigin = 'center bottom';
          body.style.transform = 'scale(' + state.breath + ')';
        }
        var blink = state.blink || 0;
        var hasLids = byId(root, 'lidLTop') || byId(root, 'lidRTop');
        if (hasLids) {
          var eye = byId(root, 'eyeL') || byId(root, 'eyeR');
          var travel = blink * (eye ? eye.getBoundingClientRect().height : 16) * 0.45;
          [['lidLTop', travel], ['lidRTop', travel], ['lidLBottom', -travel], ['lidRBottom', -travel]].forEach(function (pair) {
            var lid = byId(root, pair[0]);
            if (!lid) return;
            lid.style.transformBox = 'fill-box';
            lid.style.transformOrigin = 'center';
            lid.style.transform = 'translateY(' + pair[1] + 'px)';
          });
        } else {
          var eyes = byId(root, 'eyes');
          if (eyes) {
            eyes.style.transformBox = 'fill-box';
            eyes.style.transformOrigin = 'center';
            eyes.style.transform = 'scaleY(' + (1 - blink * 0.92) + ')';
          }
        }
        placePupil(root, 'pupilL', state.pupilX, state.pupilY);
        placePupil(root, 'pupilR', state.pupilX, state.pupilY);
      }
      window.stikki = {
        setLayer: function (which, svg) {
          var node = layer(which);
          if (!node) return;
          node.innerHTML = svg;
          fitSVG(node);
          measure(which);
        },
        remeasure: function () {
          measure('layerA');
          measure('layerB');
        },
        show: function (front, opacity) {
          var a = layer('layerA');
          var b = layer('layerB');
          var incoming = front === 'layerB' ? b : a;
          var other = front === 'layerB' ? a : b;
          if (incoming) incoming.style.opacity = String(opacity);
          if (other) other.style.opacity = String(1 - opacity);
        },
        apply: function (state) {
          applyTo(svgRoot('layerA'), state);
          applyTo(svgRoot('layerB'), state);
        },
        bounce: function () {
          ['layerA', 'layerB'].forEach(function (id) {
            var root = document.getElementById(id);
            if (!root) return;
            var character = root.querySelector('#character');
            if (!character) return;
            character.classList.remove('open-bounce');
            void character.offsetWidth;
            character.classList.add('open-bounce');
            var done = function () {
              character.classList.remove('open-bounce');
              character.removeEventListener('animationend', done);
            };
            character.addEventListener('animationend', done);
          });
        }
      };
    })();
    """

    static let html = """
    <!doctype html>
    <html>
    <head>
    <meta charset="utf-8">
    <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:;">
    <style>
    html, body, #stage, .layer { margin: 0; padding: 0; \(StickerWindowStyle.pageBackgroundCSS) width: 100%; height: 100%; overflow: hidden; }
    #stage, .layer { position: absolute; inset: 0; }
    .layer { opacity: 0; }
    .layer svg { position: absolute; inset: 0; width: 100%; height: 100%; display: block; overflow: visible; }
    svg[shape-rendering="crispEdges"] { \(StickerWindowStyle.crispImageCSS) }
    @keyframes openBounce {
      0% { transform: translateY(0) scale(1, 1); }
      28% { transform: translateY(0) scale(1.08, 0.90); }
      56% { transform: translateY(-6%) scale(0.94, 1.08); }
      78% { transform: translateY(-1%) scale(1.02, 0.98); }
      100% { transform: translateY(0) scale(1, 1); }
    }
    #character.open-bounce {
      transform-box: fill-box;
      transform-origin: center bottom;
      animation: openBounce 0.25s cubic-bezier(0.22, 1, 0.36, 1) both;
    }
    </style>
    </head>
    <body>
    <div id="stage">
      <div id="layerA" class="layer"></div>
      <div id="layerB" class="layer"></div>
    </div>
    </body>
    </html>
    """
}
