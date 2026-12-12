import AimCore
import CoreGraphics
import Foundation
import Metal
import simd

/// Draws a room, the targets and the crosshair. Knows no game rules.
final class Renderer {
    struct Frame {
        var yaw = 0.0
        var pitch = 0.0
        var targets: [Target] = []
        var settings = Settings()
        /// Drawable size in pixels and the screen's pixels per point.
        var size = SIMD2<Double>(1280, 720)
        var scale = 1.0
    }

    private struct Uniforms {
        var viewProjection: simd_float4x4
        var model: simd_float4x4
        var color: SIMD4<Float>
        var mode: SIMD4<Float>  // x: 0 lit, 1 grid surface, 2 flat color
    }

    static let colorFormat = MTLPixelFormat.bgra8Unorm
    static let depthFormat = MTLPixelFormat.depth32Float
    static let sampleCount = 4

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let depthOn: MTLDepthStencilState
    private let depthOff: MTLDepthStencilState
    private let sphere: (buffer: MTLBuffer, count: Int)
    private let quad: (buffer: MTLBuffer, count: Int)

    init?(device: MTLDevice) {
        self.device = device
        guard let queue = device.makeCommandQueue() else { return nil }
        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: Self.shaderSource, options: nil)
        } catch {
            FileHandle.standardError.write(Data("Shader did not compile: \(error)\n".utf8))
            return nil
        }
        self.queue = queue

        let vertex = MTLVertexDescriptor()
        vertex.attributes[0].format = .float3
        vertex.attributes[1].format = .float3
        vertex.attributes[1].offset = 12
        vertex.layouts[0].stride = 24

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "vertexMain")
        descriptor.fragmentFunction = library.makeFunction(name: "fragmentMain")
        descriptor.vertexDescriptor = vertex
        descriptor.colorAttachments[0].pixelFormat = Self.colorFormat
        descriptor.depthAttachmentPixelFormat = Self.depthFormat
        descriptor.rasterSampleCount = Self.sampleCount

        let on = MTLDepthStencilDescriptor()
        on.depthCompareFunction = .less
        on.isDepthWriteEnabled = true
        let off = MTLDepthStencilDescriptor()
        off.depthCompareFunction = .always

        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor),
              let depthOn = device.makeDepthStencilState(descriptor: on),
              let depthOff = device.makeDepthStencilState(descriptor: off),
              let sphere = Self.makeBuffer(device, Self.sphereVertices()),
              let quad = Self.makeBuffer(device, Self.quadVertices())
        else { return nil }
        self.pipeline = pipeline
        self.depthOn = depthOn
        self.depthOff = depthOff
        self.sphere = sphere
        self.quad = quad
    }

    func makeCommandBuffer() -> MTLCommandBuffer? { queue.makeCommandBuffer() }

    func encode(_ frame: Frame, into pass: MTLRenderPassDescriptor, using commands: MTLCommandBuffer) {
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0.03, green: 0.035, blue: 0.05, alpha: 1)
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depthOn)

        let aspect = Float(frame.size.x / frame.size.y)
        let viewProjection = Self.perspective(horizontalFOV: Float(frame.settings.fieldOfView), aspect: aspect)
            * Self.rotationX(Float(-frame.pitch * .pi / 180)) * Self.rotationY(Float(frame.yaw * .pi / 180))

        func draw(_ mesh: (buffer: MTLBuffer, count: Int), _ uniforms: Uniforms) {
            var uniforms = uniforms
            encoder.setVertexBuffer(mesh.buffer, offset: 0, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: mesh.count)
        }

        // Room: six grid surfaces around the player. The far wall sits just behind the targets.
        let w = Float(DrillSession.wallHalfWidth) + 3, h = Float(DrillSession.wallHalfHeight) + 1.5
        let far = Float(DrillSession.wallDistance) + 0.8, near: Float = 6
        let mid = (near - far) / 2, halfDepth = (near + far) / 2
        let surface = SIMD4<Float>(0.09, 0.10, 0.13, 1)
        let walls: [simd_float4x4] = [
            Self.translation(0, 0, -far) * Self.scale(w, h, 1),
            Self.translation(0, 0, near) * Self.rotationY(.pi) * Self.scale(w, h, 1),
            Self.translation(0, -h, mid) * Self.rotationX(-.pi / 2) * Self.scale(w, halfDepth, 1),
            Self.translation(0, h, mid) * Self.rotationX(.pi / 2) * Self.scale(w, halfDepth, 1),
            Self.translation(-w, 0, mid) * Self.rotationY(.pi / 2) * Self.scale(halfDepth, h, 1),
            Self.translation(w, 0, mid) * Self.rotationY(-.pi / 2) * Self.scale(halfDepth, h, 1),
        ]
        for model in walls {
            draw(quad, Uniforms(viewProjection: viewProjection, model: model, color: surface, mode: [1, 0, 0, 0]))
        }

        for target in frame.targets {
            let p = target.position, r = Float(target.radius)
            // A target fades from cyan to red as `targetSwitch` drains it.
            let health = Float(max(0, min(1, target.health)))
            let color = simd_mix(SIMD4<Float>(1.0, 0.25, 0.2, 1), SIMD4<Float>(0.15, 0.85, 0.95, 1), SIMD4(repeating: health))
            let model = Self.translation(Float(p.x), Float(p.y), Float(p.z)) * Self.scale(r, r, r)
            draw(sphere, Uniforms(viewProjection: viewProjection, model: model, color: color, mode: [0, 0, 0, 0]))
        }

        // Crosshair: flat rectangles in screen space, on top of everything.
        encoder.setDepthStencilState(depthOff)
        let cross = frame.settings.crosshair
        let color = Self.color(hex: cross.colorHex)
        let pixel = SIMD2<Float>(Float(2 * frame.scale / frame.size.x), Float(2 * frame.scale / frame.size.y))  // one point in clip space
        let size = Float(cross.size)
        func rect(_ halfWidth: Float, _ halfHeight: Float) {
            let model = Self.scale(halfWidth * pixel.x, halfHeight * pixel.y, 1)
            draw(quad, Uniforms(viewProjection: matrix_identity_float4x4, model: model, color: color, mode: [2, 0, 0, 0]))
        }
        let (lines, dot) = switch cross.shape {
        case .dot: (false, true)
        case .cross: (true, false)
        case .both: (true, true)
        }
        if lines {
            rect(size, 1)
            rect(1, size)
        }
        if dot { rect(2, 2) }

        encoder.endEncoding()
    }

    /// Renders one frame off screen and returns BGRA bytes, for `--snapshot`.
    func image(of frame: Frame) -> CGImage? {
        let width = Int(frame.size.x), height = Int(frame.size.y)
        func texture(_ format: MTLPixelFormat, samples: Int) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
            d.usage = [.renderTarget]
            d.storageMode = samples > 1 || format == Self.depthFormat ? .private : .shared
            d.textureType = samples > 1 ? .type2DMultisample : .type2D
            d.sampleCount = samples
            return device.makeTexture(descriptor: d)
        }
        guard let color = texture(Self.colorFormat, samples: Self.sampleCount),
              let resolved = texture(Self.colorFormat, samples: 1),
              let depth = texture(Self.depthFormat, samples: Self.sampleCount),
              let commands = makeCommandBuffer()
        else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].resolveTexture = resolved
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        encode(frame, into: pass, using: commands)
        commands.commit()
        commands.waitUntilCompleted()

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        resolved.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: info),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    // MARK: meshes

    private static func makeBuffer(_ device: MTLDevice, _ vertices: [Float]) -> (buffer: MTLBuffer, count: Int)? {
        guard let buffer = device.makeBuffer(bytes: vertices, length: vertices.count * MemoryLayout<Float>.stride) else { return nil }
        return (buffer, vertices.count / 6)
    }

    /// Unit sphere as triangles; each vertex is position then normal.
    private static func sphereVertices(rings: Int = 24, segments: Int = 48) -> [Float] {
        func point(_ ring: Int, _ segment: Int) -> SIMD3<Float> {
            let v = Float(ring) / Float(rings) * .pi, u = Float(segment) / Float(segments) * 2 * .pi
            return SIMD3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
        }
        var out: [Float] = []
        for ring in 0..<rings {
            for segment in 0..<segments {
                let a = point(ring, segment), b = point(ring + 1, segment)
                let c = point(ring + 1, segment + 1), d = point(ring, segment + 1)
                for p in [a, b, c, a, c, d] { out += [p.x, p.y, p.z, p.x, p.y, p.z] }
            }
        }
        return out
    }

    /// A 2 by 2 square in the XY plane facing +Z.
    private static func quadVertices() -> [Float] {
        let corners: [SIMD2<Float>] = [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]
        return corners.flatMap { [$0.x, $0.y, 0, 0, 0, 1] }
    }

    // MARK: math

    private static func perspective(horizontalFOV degrees: Float, aspect: Float, near: Float = 0.1, far: Float = 100) -> simd_float4x4 {
        let x = 1 / tan(degrees * .pi / 360), y = x * aspect, z = far / (near - far)
        return simd_float4x4(columns: ([x, 0, 0, 0], [0, y, 0, 0], [0, 0, z, -1], [0, 0, z * near, 0]))
    }

    private static func rotationX(_ a: Float) -> simd_float4x4 {
        simd_float4x4(columns: ([1, 0, 0, 0], [0, cos(a), sin(a), 0], [0, -sin(a), cos(a), 0], [0, 0, 0, 1]))
    }

    private static func rotationY(_ a: Float) -> simd_float4x4 {
        simd_float4x4(columns: ([cos(a), 0, -sin(a), 0], [0, 1, 0, 0], [sin(a), 0, cos(a), 0], [0, 0, 0, 1]))
    }

    private static func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        simd_float4x4(columns: ([1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [x, y, z, 1]))
    }

    private static func scale(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        simd_float4x4(diagonal: [x, y, z, 1])
    }

    /// "#RRGGBB" to a color; green when the text is not a hex color.
    static func color(hex: String) -> SIMD4<Float> {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return [0, 1, 0.5, 1] }
        return [Float(value >> 16 & 0xff) / 255, Float(value >> 8 & 0xff) / 255, Float(value & 0xff) / 255, 1]
    }

    private static let shaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct VertexIn { float3 position [[attribute(0)]]; float3 normal [[attribute(1)]]; };
    struct Uniforms { float4x4 viewProjection; float4x4 model; float4 color; float4 mode; };
    struct VertexOut { float4 position [[position]]; float3 world; float3 normal; };

    vertex VertexOut vertexMain(VertexIn in [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
        VertexOut out;
        float4 world = u.model * float4(in.position, 1);
        out.position = u.viewProjection * world;
        out.world = world.xyz;
        out.normal = (u.model * float4(in.normal, 0)).xyz;
        return out;
    }

    fragment float4 fragmentMain(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
        if (u.mode.x > 1.5) { return u.color; }
        float3 n = normalize(in.normal);
        if (u.mode.x > 0.5) {
            // One grid line per meter, picked from the two axes the surface lies in.
            float3 a = abs(n);
            float2 uv = a.z > 0.5 ? in.world.xy : (a.y > 0.5 ? in.world.xz : in.world.zy);
            float2 g = abs(fract(uv - 0.5) - 0.5) / fwidth(uv);
            float line = 1.0 - min(min(g.x, g.y), 1.0);
            return float4(u.color.rgb + 0.10 * line, 1);
        }
        float light = max(dot(n, normalize(float3(0.3, 0.8, 0.6))), 0.0);
        return float4(u.color.rgb * (0.45 + 0.55 * light), 1);
    }
    """
}
