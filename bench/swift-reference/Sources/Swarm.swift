import Foundation

/// The vertex shader reads this layout as it is.
struct Particle {
    var position: SIMD2<Float>
    var velocity = SIMD2<Float>.zero
    var phase: Float
    var size: Float
}

enum Mouse { case away, over, pressed }

/// The cursor as the swarm feels it.
struct Well {
    var position = SIMD2<Float>.zero
    /// 1 draws in, 0 does nothing, below 0 throws out.
    var pull: Float = 0

    /// Eases the pull towards what the mouse is doing. A cursor that leaves lets go where it left.
    mutating func follow(_ cursor: SIMD2<Float>, mouse: Mouse, elapsed: Float) {
        if mouse != .away { position = cursor }
        let wanted: Float = switch mouse {
        case .away: 0
        case .over: 1
        case .pressed: -1.6
        }
        let rate: Float = mouse == .pressed ? 14 : 3.5
        pull += (wanted - pull) * min(rate * elapsed, 1)
    }
}

/// Each particle is on a spring to a place of its own and floats around it. The cursor draws
/// them in, swings them round and keeps them out of its middle.
struct Swarm {
    /// Fixed spring data. `home` is relative to the window size.
    private struct Anchor {
        let home: SIMD2<Float>
        let sin: Float
        let cos: Float
    }

    // Accelerations are in points per second squared, for a particle one point away.
    private static let homeSpring: Float = 1.5
    private static let wellStrength: Float = 210_000
    /// The pull fades past this many points, so that the far field keeps its place.
    private static let reach: Float = 230
    private static let swirl: Float = 0.75
    /// Inside this many points the well pushes back, so the swarm makes a ring.
    private static let core: Float = 62
    private static let drag: Float = 1.7
    private static let float: Float = 16
    /// A stall longer than this is not caught up with. The springs are stable at this step.
    private static let longestStep: Float = 0.034

    private(set) var particles: [Particle] = []
    private var anchors: [Anchor] = []

    init(count: Int, size: SIMD2<Float>, seed: UInt64) {
        var random = SplitMix64(state: seed)
        particles.reserveCapacity(count)
        anchors.reserveCapacity(count)
        for _ in 0..<count {
            let home = SIMD2<Float>.random(in: -0.04 ... 1.04, using: &random)
            let u = Float.random(in: 0 ..< 1, using: &random)
            let phase = Float.random(in: 0 ..< 2 * .pi, using: &random)
            anchors.append(Anchor(home: home, sin: sin(phase), cos: cos(phase)))
            particles.append(Particle(position: home * size, phase: phase, size: 0.55 + 1.5 * u * u * u * u))
        }
    }

    /// Moves every particle on by `elapsed` seconds.
    mutating func step(well: Well, size: SIMD2<Float>, time: Float, elapsed: Float) {
        let h = min(max(elapsed, 0), Self.longestStep)
        let core2 = Self.core * Self.core
        let reach2 = Self.reach * Self.reach
        let keep = 1 / (1 + Self.drag * h)
        // All orbits rotate together. Expand sin/cos(angle + phase) using the cached phases.
        let sinTime = sin(time * 0.35), cosTime = cos(time * 0.35)
        for i in particles.indices {
            var p = particles[i]
            let anchor = anchors[i]
            let orbit = SIMD2(
                cosTime * anchor.cos - sinTime * anchor.sin,
                sinTime * anchor.cos + cosTime * anchor.sin)
            let spring = (anchor.home * size + Self.float * orbit - p.position) * Self.homeSpring
            let d = well.position - p.position
            let r2 = (d * d).sum()
            let g = well.pull * Self.wellStrength / (r2 + core2) * reach2 / (r2 + reach2)
            let pull = g * (r2 - core2) / (r2 + core2)
            let turn = g * Self.swirl
            p.velocity = (p.velocity + (spring + d * pull + SIMD2(-d.y, d.x) * turn) * h) * keep
            p.position += p.velocity * h
            particles[i] = p
        }
    }
}

/// A small seeded generator, so that the profiler repeats the same field.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
