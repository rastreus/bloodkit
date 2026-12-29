import Foundation

typealias Ink = SIMD4<Float>

extension Ink {
    static let title = Ink(1, 1, 1, 0.95)
    static let soft = Ink(1, 1, 1, 0.62)
    static let line = Ink(1, 1, 1, 0.14)
    static let warm = Ink(1, 0.55, 0.42, 0.9)
}

/// One rectangle in points. The vertex shader reads this layout as it is.
struct Quad {
    /// What the fragment shader draws. A `Float`-backed enum would not store its raw value.
    enum Kind {
        static let glass: Float = 0
        static let solid: Float = 1
        static let letter: Float = 2
    }

    /// Left, top, width and height.
    var box: SIMD4<Float>
    /// The same on the letter sheet, in pixels.
    var sheet = SIMD4<Float>.zero
    var ink: Ink
    var kind: Float
    var radius: Float = 0
    var padding = SIMD2<Float>.zero
}

/// The performance panel, in points from the top left.
struct HUD {
    private static let x: Float = 24, y: Float = 46, width: Float = 268, height: Float = 214
    private static let padding: Float = 20
    private static let left = x + padding, right = x + width - padding
    private static let chartHeight: Float = 34
    /// The chart is this many milliseconds tall: two frames at 60 fps.
    private static let chartMilliseconds: Float = 33.3

    private struct Reading: Equatable {
        let scale: Float
        let fps: Double
        let cpu: Double
        let particles: Int
    }

    private(set) var quads: [Quad] = []
    private var reading: Reading?
    private var labelCount = 0

    /// The text changes at most twice a second. Only the bars change every frame.
    mutating func layout(atlas: Atlas, stats: Stats, particles: Int) {
        let reading = Reading(
            scale: atlas.scale, fps: stats.fps, cpu: stats.cpuMilliseconds, particles: particles)
        if reading != self.reading {
            quads.removeAll(keepingCapacity: true)
            addLabels(reading, atlas: atlas)
            labelCount = quads.count
            self.reading = reading
        }
        quads.removeSubrange(labelCount...)
        addChart(stats)
    }

    private mutating func addLabels(_ reading: Reading, atlas: Atlas) {
        quads.append(Quad(
            box: SIMD4(Self.x, Self.y, Self.width, Self.height), ink: .title, kind: Quad.Kind.glass, radius: 24))
        atlas.set("BloodKit", in: .title, x: Self.left, baseline: Self.y + 38, ink: .title, into: &quads)
        atlas.set(
            "Straight to Metal, all in Swift", in: .body,
            x: Self.left, baseline: Self.y + 57, ink: .soft, into: &quads)
        quads.append(Quad(
            box: SIMD4(Self.left, Self.y + 70, Self.right - Self.left, 1), ink: .line, kind: Quad.Kind.solid))
        addRow("Frames per second", String(format: "%.0f", reading.fps), offset: 93, atlas: atlas)
        addRow("Particles", reading.particles.formatted(), offset: 115, atlas: atlas)
        addRow("CPU per frame", String(format: "%.1f ms", reading.cpu), offset: 137, atlas: atlas)
    }

    private mutating func addRow(_ label: String, _ value: String, offset: Float, atlas: Atlas) {
        let baseline = Self.y + offset
        atlas.set(label, in: .body, x: Self.left, baseline: baseline, ink: .soft, into: &quads)
        atlas.set(
            value, in: .strong, x: Self.right - atlas.width(of: value, in: .strong),
            baseline: baseline, ink: .title, into: &quads)
    }

    private mutating func addChart(_ stats: Stats) {
        let bottom = Self.y + Self.height - Self.padding
        let pitch = (Self.right - Self.left) / Float(Stats.historyLength)
        for (i, milliseconds) in stats.intervals.enumerated() {
            let height = min(max(milliseconds / Self.chartMilliseconds, 0.04), 1) * Self.chartHeight
            quads.append(Quad(
                box: SIMD4(Self.left + Float(i) * pitch, bottom - height, pitch - 1.5, height),
                ink: .warm, kind: Quad.Kind.solid, radius: 1.2))
        }
    }
}
