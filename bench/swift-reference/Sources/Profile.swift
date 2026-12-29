import QuartzCore

/// The same fixed workload as `--profile` in the Blood demo: 600 serialized frames after 60 to warm up.
func profile() throws -> Int32 {
    let warmup = 60, count = 600
    let demo = try Demo(size: Demo.windowSize, seed: 7)
    let renderer = demo.renderer
    try renderer.resize(width: 2200, height: 1440, scale: 2)
    renderer.offscreen = try renderer.makeScreen(width: 2200, height: 1440)
    var stats = Stats(now: 0)
    let step = 1 / Renderer.targetFPS
    var start = CACurrentMediaTime()
    for i in 0 ..< warmup + count {
        if i == warmup {
            renderer.resetTimings()
            start = CACurrentMediaTime()
        }
        try autoreleasepool {
            let now = CACurrentMediaTime()
            let waited = renderer.waited
            let frame = Frame(
                size: SIMD2(1100, 720), cursor: SIMD2(550, 360), time: Float(i) * Float(step), scale: 2)
            guard demo.render(frame, stats: stats, mouse: .over, elapsed: Float(step)) else {
                throw DemoError("no offscreen target")
            }
            // Serialize submissions so command buffer intervals cannot overlap.
            renderer.finishAll()
            stats.tick(
                now: Double(i + 1) * step, interval: step,
                cpu: CACurrentMediaTime() - now - (renderer.waited - waited))
        }
    }
    let elapsed = CACurrentMediaTime() - start
    let milliseconds = { (seconds: TimeInterval) in String(format: "%.3f", seconds * 1000 / Double(count)) }
    printError("\(count) offscreen frames, \(Demo.particles) particles, 2200x1440, \(milliseconds(elapsed)) ms/frame serialized")
    printError("\(milliseconds(elapsed - renderer.waited)) ms CPU/frame")
    if renderer.samples == count {
        printError("\(milliseconds(renderer.gpuSeconds)) ms GPU/frame")
    } else {
        printError("GPU timing unavailable (\(renderer.samples)/\(count) samples)")
    }
    printError("\(renderer.errors) GPU errors")
    return renderer.errors == 0 ? 0 : 1
}
