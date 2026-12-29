import AppKit

/// Hosts the Metal layer, paces frames with a display link and reads the mouse.
final class DemoView: NSView {
    private let demo: Demo
    private var stats = Stats(now: CACurrentMediaTime())
    private var link: CADisplayLink?
    private let start = CACurrentMediaTime()
    private var previous = CACurrentMediaTime()
    private var frames = 0

    var isPaused = false {
        didSet {
            link?.isPaused = isPaused
            previous = CACurrentMediaTime()
            stats.rest(now: previous)
        }
    }

    init(demo: Demo) {
        self.demo = demo
        super.init(frame: NSRect(origin: .zero, size: Demo.windowSize))
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var acceptsFirstResponder: Bool { true }

    override func makeBackingLayer() -> CALayer { demo.renderer.layer }

    override func keyDown(with event: NSEvent) {
        // Escape. Other keys are swallowed so that they do not beep.
        if event.keyCode == 53 { NSApp.terminate(nil) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        guard window != nil else { return }
        let link = displayLink(target: self, selector: #selector(tick))
        let rate = Float(Renderer.targetFPS)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func finish() {
        link?.invalidate()
        demo.renderer.finishAll()
    }

    var summary: String {
        let took = CACurrentMediaTime() - start
        return String(
            format: "%d frames in %.1f s, %.1f fps, %d GPU errors, %.2f ms CPU",
            frames, took, Double(frames) / took, demo.renderer.errors, stats.cpuMilliseconds)
    }

    @objc private func tick() {
        guard let window else { return }
        let scale = window.backingScaleFactor
        do {
            try demo.renderer.resize(
                width: Int(bounds.width * scale), height: Int(bounds.height * scale), scale: scale)
        } catch {
            presentError(error)
            NSApp.terminate(nil)
            return
        }

        let now = CACurrentMediaTime()
        let elapsed = now - previous
        previous = now
        let location = window.mouseLocationOutsideOfEventStream
        let cursor = CGPoint(x: location.x, y: bounds.height - location.y)
        let mouse: Mouse = if !bounds.contains(cursor) { .away }
            else if NSEvent.pressedMouseButtons & 1 != 0 { .pressed }
            else { .over }
        let frame = Frame(
            size: SIMD2(Float(bounds.width), Float(bounds.height)),
            cursor: SIMD2(Float(cursor.x), Float(cursor.y)),
            time: Float(now - start), scale: Float(scale))

        let waited = demo.renderer.waited
        if demo.render(frame, stats: stats, mouse: mouse, elapsed: Float(elapsed)) {
            frames += 1
            let done = CACurrentMediaTime()
            stats.tick(now: done, interval: elapsed, cpu: done - now - (demo.renderer.waited - waited))
        }
    }
}
