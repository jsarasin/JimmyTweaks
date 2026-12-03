import AppKit
import MetalKit
import ImageIO

private struct MischiefVertex {
    var position: SIMD2<Float>
    var uv: SIMD2<Float>
    var opacity: SIMD4<Float>
}
private struct MischiefUniforms {
    var viewport: SIMD4<Float>
    var counts: SIMD4<UInt32>
}

final class MischiefMetalView: MTKView {
    var worldFrame = CGRect.zero
    var menus: [MischiefMenu] = []
    var target: UInt32 = 0
    var front = false
    var sprites: [MischiefSprite] = []
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Shared texture/pipeline, independent drawables. Both passes consume the same sampled pose.
final class MenuMischiefMetal: NSObject, MTKViewDelegate {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let texture: MTLTexture
    private let inFlight = DispatchSemaphore(value: 6)

    static var artURL: URL? {
        if let url = Bundle.main.url(forResource: "creature-parts", withExtension: "png", subdirectory: "MenuMischief") { return url }
        #if TESTING
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources/MenuMischief/creature-parts.png")
        #else
        return nil
        #endif
    }

    init?(artURL: URL? = MenuMischiefMetal.artURL) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let url = artURL, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        self.device = device; self.queue = queue
        do {
            let library = try device.makeLibrary(source: Self.shader, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "mischiefVertex")
            descriptor.fragmentFunction = library.makeFunction(name: "mischiefFragment")
            let color = descriptor.colorAttachments[0]!
            color.pixelFormat = .bgra8Unorm; color.isBlendingEnabled = true
            color.sourceRGBBlendFactor = .one; color.destinationRGBBlendFactor = .oneMinusSourceAlpha
            color.sourceAlphaBlendFactor = .one; color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch { NSLog("Menu Mischief Metal pipeline: %@", String(describing: error)); return nil }
        // Explicit premultiplication keeps transparent edges clean with the renderer's blend mode.
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let bytes = context.data else { return nil }
        context.translateBy(x: 0, y: CGFloat(image.height)); context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: image.width, height: image.height, mipmapped: false)
        descriptor.usage = .shaderRead; descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0,
                        withBytes: bytes, bytesPerRow: image.width * 4)
        self.texture = texture
        super.init()
    }

    func makeView(front: Bool) -> MischiefMetalView {
        let view = MischiefMetalView(frame: .zero, device: device)
        view.front = front; view.delegate = self; view.isPaused = true; view.enableSetNeedsDisplay = false
        view.colorPixelFormat = .bgra8Unorm; view.framebufferOnly = true
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.wantsLayer = true; view.layer?.isOpaque = false
        view.setAccessibilityHidden(true)
        return view
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        guard let view = view as? MischiefMetalView, !view.worldFrame.isEmpty,
              inFlight.wait(timeout: .now()) == .success else { return }
        guard let drawable = view.currentDrawable, let pass = view.currentRenderPassDescriptor,
              let command = queue.makeCommandBuffer() else { inFlight.signal(); return }
        encode(pass: pass, command: command, world: view.worldFrame, menus: view.menus,
               target: view.target, front: view.front, sprites: view.sprites)
        command.addCompletedHandler { [inFlight] _ in inFlight.signal() }
        command.present(drawable); command.commit()
    }

    private func encode(pass: MTLRenderPassDescriptor, command: MTLCommandBuffer, world: CGRect,
                        menus: [MischiefMenu], target: UInt32, front: Bool, sprites: [MischiefSprite]) {
        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
        defer { encoder.endEncoding() }
        let menus = Array(menus.prefix(16))
        let own = menus.firstIndex { $0.id == target } ?? 0
        var uniforms = MischiefUniforms(viewport: SIMD4(Float(world.minX), Float(world.minY), Float(world.width), Float(world.height)),
            counts: SIMD4(UInt32(menus.count), front ? 1 : 0, UInt32(own), 0))
        func vector(_ r: CGRect) -> SIMD4<Float> { SIMD4(Float(r.minX), Float(r.minY), Float(r.width), Float(r.height)) }
        var rects = menus.map { vector($0.frame) }
        var protectedRects = menus.map { vector($0.protectedRect) }
        if rects.isEmpty { rects = [.zero]; protectedRects = [.zero] }
        var vertices: [MischiefVertex] = []
        let corners: [(Float, Float)] = [(-0.5, -0.5), (0.5, -0.5), (-0.5, 0.5), (-0.5, 0.5), (0.5, -0.5), (0.5, 0.5)]
        for sprite in sprites where sprite.front == front {
            let uv = sprite.part.uv, cosine = Float(cos(sprite.angle)), sine = Float(sin(sprite.angle))
            for (x, y) in corners {
                let px = x * Float(sprite.size.width), py = y * Float(sprite.size.height)
                let u = sprite.mirrored ? 0.5 - x : x + 0.5
                vertices.append(MischiefVertex(position: SIMD2(Float(sprite.center.x) + px * cosine - py * sine,
                    Float(sprite.center.y) + px * sine + py * cosine),
                    uv: SIMD2(Float(uv.minX) + u * Float(uv.width), Float(uv.minY) + (0.5 - y) * Float(uv.height)),
                    opacity: SIMD4(Float(sprite.opacity), 0, 0, 0)))
            }
        }
        guard !vertices.isEmpty, let buffer = device.makeBuffer(bytes: vertices, length: vertices.count * MemoryLayout<MischiefVertex>.stride) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<MischiefUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<MischiefUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&rects, length: rects.count * MemoryLayout<SIMD4<Float>>.stride, index: 1)
        encoder.setFragmentBytes(&protectedRects, length: protectedRects.count * MemoryLayout<SIMD4<Float>>.stride, index: 2)
        encoder.setFragmentTexture(texture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertices.count)
    }

    #if TESTING
    func snapshot(world: CGRect, menus: [MischiefMenu], target: UInt32, front: Bool,
                  sprites: [MischiefSprite], scale: Int = 2) -> CGImage? {
        let w = Int(world.width) * scale, h = Int(world.height) * scale
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]; descriptor.storageMode = .shared
        guard let output = device.makeTexture(descriptor: descriptor), let command = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = output; pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store; pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        encode(pass: pass, command: command, world: world, menus: menus, target: target, front: front, sprites: sprites)
        command.commit(); command.waitUntilCompleted()
        guard command.status == .completed else { return nil }
        var data = [UInt8](repeating: 0, count: w * h * 4)
        output.getBytes(&data, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        guard let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
    #endif

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Vertex { float2 position; float2 uv; float4 opacity; };
    struct Uniforms { float4 viewport; uint4 counts; };
    struct Out { float4 position [[position]]; float2 uv; float2 world; float opacity; };
    vertex Out mischiefVertex(uint id [[vertex_id]], constant Vertex *vertices [[buffer(0)]],
                              constant Uniforms &u [[buffer(1)]]) {
        Vertex v = vertices[id]; Out o;
        o.world = v.position; o.uv = v.uv; o.opacity = v.opacity.x;
        o.position = float4((v.position-u.viewport.xy)/u.viewport.zw*2-1, 0, 1);
        return o;
    }
    float roundedMenu(float2 p, float4 rect, float radius) {
        radius = min(radius, min(rect.z, rect.w)*0.25);
        float2 q = abs(p-rect.xy-rect.zw*0.5)-rect.zw*0.5+radius;
        return length(max(q,0.0))+min(max(q.x,q.y),0.0)-radius;
    }
    fragment float4 mischiefFragment(Out in [[stage_in]], constant Uniforms &u [[buffer(0)]],
        constant float4 *menus [[buffer(1)]], constant float4 *protectedRects [[buffer(2)]],
        texture2d<float> art [[texture(0)]]) {
        constexpr sampler s(filter::linear, address::clamp_to_edge);
        float visibility = 1;
        for (uint i=0; i<u.counts.x; ++i) {
            float d = roundedMenu(in.world, menus[i], 8);
            if (u.counts.y == 0 || i != u.counts.z) {
                visibility *= smoothstep(-0.4, 0.5, d);
            } else {
                // Only a narrow edge band permits incursions; never paint deep into menu text.
                visibility *= smoothstep(-13.0, -11.0, d);
                float4 r = protectedRects[i];
                if (d < 0 && r.z > 0 && all(in.world >= r.xy) && all(in.world <= r.xy+r.zw)) visibility = 0;
            }
        }
        return art.sample(s, in.uv) * (visibility * in.opacity);
    }
    """
}
