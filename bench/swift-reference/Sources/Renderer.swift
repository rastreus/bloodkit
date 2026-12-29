import Metal
import QuartzCore

/// What every shader is told about the frame. Lengths are in points from the top left.
struct Frame {
    var size: SIMD2<Float>
    var cursor: SIMD2<Float>
    var time: Float
    /// How strongly the cursor pulls, 0 to 1. Below 0 it pushes.
    var pull: Float = 0
    var scale: Float
    var padding: Float = 0
}

/// Which passes there are, in what order, and what each one reads and writes.
final class Renderer {
    static let targetFPS = 60.0
    /// Frames the CPU may be ahead of the GPU.
    static let framesInFlight = 3
    /// Room for the panel, its lines and every letter on it.
    private static let maxQuads = 512
    /// The blur works at one pixel in this many each way.
    private static let blurShrink = 4

    /// How a pipeline lays its colour over what is there.
    enum Blend { case replace, add, over }

    /// What one frame in flight owns. The CPU writes the buffer once `commands` is done.
    private struct Slot {
        var commands: MTLCommandBuffer?
        let quads: MTLBuffer
    }

    private struct Targets {
        let scene, small, blur: MTLTexture
    }

    let layer = CAMetalLayer()
    private(set) var atlas: Atlas
    private(set) var errors = 0
    /// Seconds spent waiting for the GPU or the display.
    private(set) var waited: TimeInterval = 0
    /// Only the profiler redirects presentation and reads GPU timestamps.
    var offscreen: MTLTexture?
    private(set) var gpuSeconds: TimeInterval = 0
    private(set) var samples = 0

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let library: MTLLibrary
    private let scene, shrink, blurX, blurY, finish, panel: MTLRenderPipelineState
    private let letters: MTLTexture
    private var targets: Targets?
    private var slots: [Slot]
    private var turn = 0

    init(sceneSource: String) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw DemoError("no Metal device")
        }
        self.device = device
        self.queue = queue
        layer.device = device
        layer.pixelFormat = .bgra8Unorm_srgb
        let library = try device.makeLibrary(
            source: Shaders.shared + sceneSource + Shaders.effects + Shaders.panel, options: nil)
        self.library = library

        func fullscreen(_ fragment: String, format: MTLPixelFormat = .rgba16Float) throws -> MTLRenderPipelineState {
            try Self.makePipeline(
                device: device, library: library, vertex: "full_vertex", fragment: fragment,
                format: format, blend: .replace)
        }
        scene = try fullscreen("scene_fragment")
        shrink = try fullscreen("shrink_fragment")
        blurX = try fullscreen("blur_x_fragment")
        blurY = try fullscreen("blur_y_fragment")
        finish = try fullscreen("finish_fragment", format: .bgra8Unorm_srgb)
        panel = try Self.makePipeline(
            device: device, library: library, vertex: "panel_vertex", fragment: "panel_fragment",
            format: .bgra8Unorm_srgb, blend: .over)

        slots = try (0..<Self.framesInFlight).map { _ in
            Slot(quads: try Self.makeBuffer(device: device, length: Self.maxQuads * MemoryLayout<Quad>.stride))
        }
        letters = try Self.makeTexture(
            device: device, format: .r8Unorm, width: Atlas.sheetSize, height: Atlas.sheetSize,
            usage: .shaderRead, storage: .shared)
        atlas = try Self.makeAtlas(scale: 2, letters: letters)
    }

    func makePipeline(
        vertex: String, fragment: String, format: MTLPixelFormat, blend: Blend
    ) throws -> MTLRenderPipelineState {
        try Self.makePipeline(
            device: device, library: library, vertex: vertex, fragment: fragment, format: format, blend: blend)
    }

    func makeBuffer(length: Int) throws -> MTLBuffer {
        try Self.makeBuffer(device: device, length: length)
    }

    /// A texture that stands in for the screen.
    func makeScreen(width: Int, height: Int) throws -> MTLTexture {
        try Self.makeTexture(
            device: device, format: .bgra8Unorm_srgb, width: width, height: height,
            usage: [.shaderRead, .renderTarget], storage: .private)
    }

    /// Makes the textures the size of the window, in pixels. Command buffers keep what they still use.
    func resize(width: Int, height: Int, scale: CGFloat) throws {
        if atlas.scale != Float(scale) {
            finishAll()
            atlas = try Self.makeAtlas(scale: scale, letters: letters)
        }
        layer.contentsScale = scale
        let size = CGSize(width: width, height: height)
        if targets != nil && layer.drawableSize == size { return }
        layer.drawableSize = size

        func target(_ width: Int, _ height: Int) throws -> MTLTexture {
            try Self.makeTexture(
                device: device, format: .rgba16Float, width: max(width, 1), height: max(height, 1),
                usage: [.shaderRead, .renderTarget], storage: .private)
        }
        let small = (width / Self.blurShrink, height / Self.blurShrink)
        targets = Targets(
            scene: try target(width, height), small: try target(small.0, small.1), blur: try target(small.0, small.1))
    }

    /// Draws the scene, calls `overlay` with the active encoder and a safe buffer slot, then composites
    /// bloom and the HUD. Returns false if there was nothing to draw into.
    func draw(_ frame: Frame, quads: [Quad], overlay: (MTLRenderCommandEncoder, Int) -> Void) -> Bool {
        guard let targets else { return false }
        var frame = frame
        let slot = turn % Self.framesInFlight
        let asked = CACurrentMediaTime()
        settle(slot)
        let drawable = offscreen == nil ? layer.nextDrawable() : nil
        waited += CACurrentMediaTime() - asked
        guard let output = drawable?.texture ?? offscreen, let commands = queue.makeCommandBuffer() else {
            return false
        }

        pass(commands, onto: targets.scene) { encoder in
            encoder.setFragmentBytes(&frame, length: MemoryLayout<Frame>.stride, index: 0)
            fill(encoder, with: scene)
            overlay(encoder, slot)
        }
        filter(commands, with: shrink, from: targets.scene, onto: targets.blur)
        filter(commands, with: blurX, from: targets.blur, onto: targets.small)
        filter(commands, with: blurY, from: targets.small, onto: targets.blur)
        pass(commands, onto: output) { encoder in
            encoder.setFragmentTexture(targets.scene, index: 0)
            encoder.setFragmentTexture(targets.blur, index: 1)
            fill(encoder, with: finish)

            let buffer = slots[slot].quads
            let count = min(quads.count, Self.maxQuads)
            quads.withUnsafeBytes { bytes in
                buffer.contents().copyMemory(
                    from: bytes.baseAddress!, byteCount: count * MemoryLayout<Quad>.stride)
            }
            encoder.setRenderPipelineState(panel)
            encoder.setVertexBytes(&frame, length: MemoryLayout<Frame>.stride, index: 0)
            encoder.setFragmentBytes(&frame, length: MemoryLayout<Frame>.stride, index: 0)
            encoder.setVertexBuffer(buffer, offset: 0, index: 1)
            encoder.setFragmentBuffer(buffer, offset: 0, index: 1)
            // Both screen pipelines sample the blur at texture 1.
            encoder.setFragmentTexture(letters, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
        }

        if let drawable { commands.present(drawable, afterMinimumDuration: 1 / Self.targetFPS) }
        commands.commit()
        slots[slot].commands = commands
        turn += 1
        return true
    }

    /// Lets the GPU finish everything it was given.
    func finishAll() {
        let asked = CACurrentMediaTime()
        slots.indices.forEach(settle)
        waited += CACurrentMediaTime() - asked
    }

    func resetTimings() {
        waited = 0
        gpuSeconds = 0
        samples = 0
    }

    /// Waits until the GPU is done with a slot, and counts a frame it could not finish.
    private func settle(_ slot: Int) {
        guard let commands = slots[slot].commands else { return }
        commands.waitUntilCompleted()
        if commands.status == .error { errors += 1 }
        if offscreen != nil && commands.gpuEndTime > commands.gpuStartTime {
            gpuSeconds += commands.gpuEndTime - commands.gpuStartTime
            samples += 1
        }
        slots[slot].commands = nil
    }

    /// All passes overwrite every pixel, so nothing is loaded or cleared.
    private func pass(_ commands: MTLCommandBuffer, onto target: MTLTexture, encode: (MTLRenderCommandEncoder) -> Void) {
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].loadAction = .dontCare
        descriptor.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        encode(encoder)
        encoder.endEncoding()
    }

    private func filter(
        _ commands: MTLCommandBuffer, with pipeline: MTLRenderPipelineState,
        from source: MTLTexture, onto target: MTLTexture
    ) {
        pass(commands, onto: target) { encoder in
            encoder.setFragmentTexture(source, index: 0)
            fill(encoder, with: pipeline)
        }
    }

    private func fill(_ encoder: MTLRenderCommandEncoder, with pipeline: MTLRenderPipelineState) {
        encoder.setRenderPipelineState(pipeline)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    private static func makePipeline(
        device: MTLDevice, library: MTLLibrary, vertex: String, fragment: String,
        format: MTLPixelFormat, blend: Blend
    ) throws -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: vertex)
        descriptor.fragmentFunction = library.makeFunction(name: fragment)
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = format
        if blend != .replace {
            let under: MTLBlendFactor = blend == .add ? .one : .oneMinusSourceAlpha
            color.isBlendingEnabled = true
            color.sourceRGBBlendFactor = .one
            color.sourceAlphaBlendFactor = .one
            color.destinationRGBBlendFactor = under
            color.destinationAlphaBlendFactor = under
        }
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func makeBuffer(device: MTLDevice, length: Int) throws -> MTLBuffer {
        guard let buffer = device.makeBuffer(length: length, options: .storageModeShared) else {
            throw DemoError("no room for a buffer")
        }
        return buffer
    }

    private static func makeTexture(
        device: MTLDevice, format: MTLPixelFormat, width: Int, height: Int,
        usage: MTLTextureUsage, storage: MTLStorageMode
    ) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format, width: width, height: height, mipmapped: false)
        descriptor.usage = usage
        descriptor.storageMode = storage
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw DemoError("no room for a \(width) x \(height) texture")
        }
        return texture
    }

    private static func makeAtlas(scale: CGFloat, letters: MTLTexture) throws -> Atlas {
        try Atlas(scale: scale) { pixels in
            letters.replace(
                region: MTLRegionMake2D(0, 0, Atlas.sheetSize, Atlas.sheetSize), mipmapLevel: 0,
                withBytes: pixels, bytesPerRow: Atlas.sheetSize)
        }
    }
}
