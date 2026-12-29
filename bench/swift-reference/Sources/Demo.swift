import Metal

/// Connects the simulation and HUD to the renderer.
final class Demo {
    static let windowSize = CGSize(width: 1100, height: 720)
    static let particles = 20_000

    let renderer: Renderer
    private var swarm: Swarm
    private var well = Well()
    private var hud = HUD()
    private let pipeline: MTLRenderPipelineState
    private let buffers: [MTLBuffer]

    init(size: CGSize, seed: UInt64) throws {
        let renderer = try Renderer(sceneSource: Shaders.aurora)
        self.renderer = renderer
        pipeline = try renderer.makePipeline(
            vertex: "swarm_vertex", fragment: "swarm_fragment", format: .rgba16Float, blend: .add)
        buffers = try (0..<Renderer.framesInFlight).map { _ in
            try renderer.makeBuffer(length: Self.particles * MemoryLayout<Particle>.stride)
        }
        swarm = Swarm(count: Self.particles, size: SIMD2(Float(size.width), Float(size.height)), seed: seed)
    }

    /// Returns false if there was nothing to draw into.
    func render(_ input: Frame, stats: Stats, mouse: Mouse, elapsed: Float) -> Bool {
        well.follow(input.cursor, mouse: mouse, elapsed: elapsed)
        var frame = input
        frame.cursor = well.position
        frame.pull = well.pull
        swarm.step(well: well, size: frame.size, time: frame.time, elapsed: elapsed)
        hud.layout(atlas: renderer.atlas, stats: stats, particles: swarm.particles.count)
        return renderer.draw(frame, quads: hud.quads) { encoder, slot in
            let buffer = buffers[slot]
            swarm.particles.withUnsafeBytes { bytes in
                buffer.contents().copyMemory(from: bytes.baseAddress!, byteCount: bytes.count)
            }
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBytes(&frame, length: MemoryLayout<Frame>.stride, index: 0)
            encoder.setVertexBuffer(buffer, offset: 0, index: 1)
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: swarm.particles.count)
        }
    }
}
