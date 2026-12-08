import Foundation
import Metal
import RealityKit
import simd

/// Finishing for the 3D view, done on the GPU after RealityKit draws each frame:
///   1. ambient occlusion: the soft darkening a real room has where walls meet, under furniture and in corners
///      (worked out from the frame's depth at half size, smoothed, then laid over the picture);
///   2. a light photographic grade: a touch of contrast, warmth and a faint vignette.
/// The shader is compiled from the source below when the app starts, so a problem with it can never stop the app from
/// building or running: if it doesn't compile, the view is simply shown as RealityKit drew it (`error` says why).
final class PostFX: @unchecked Sendable {
    struct Settings {
        /// 0 = no occlusion, 1 = full.
        var occlusion: Float = 1
        /// How far occlusion reaches, in metres.
        var radius: Float = 1.3
        /// 0 = no grade, 1 = full.
        var grade: Float = 1
        /// How much the middle tones are lifted (the way a camera exposes for a room): 0 = not at all.
        var lift: Float = 0.04
        /// 0 = the picture, 1 = occlusion only, 2 = depth bands (for checking the shader).
        var debug: Int32 = 0
    }

    private let lock = NSLock()
    private var _settings = Settings()
    var settings: Settings {
        get { lock.lock(); defer { lock.unlock() }; return _settings }
        set { lock.lock(); _settings = newValue; lock.unlock() }
    }

    private var aoPipe: MTLComputePipelineState?
    private var blurPipe: MTLComputePipelineState?
    private var finalPipe: MTLComputePipelineState?
    private var aoA: MTLTexture?
    private var aoB: MTLTexture?
    private(set) var ready = false
    private(set) var error: String?
    private var _frames = 0
    /// Frames finished so far (how the app knows the pass really runs on this device).
    var frames: Int { lock.lock(); defer { lock.unlock() }; return _frames }

    /// Compiles the shader. Safe to call off the main thread; call once.
    func prepare(device: MTLDevice) {
        do {
            let lib = try device.makeLibrary(source: PostFX.source, options: nil)
            func pipe(_ name: String) throws -> MTLComputePipelineState {
                guard let f = lib.makeFunction(name: name) else { throw NSError(domain: "PostFX", code: 1, userInfo: [NSLocalizedDescriptionKey: "no function \(name)"]) }
                return try device.makeComputePipelineState(function: f)
            }
            aoPipe = try pipe("fxAO")
            blurPipe = try pipe("fxBlur")
            finalPipe = try pipe("fxFinal")
            ready = true
        } catch {
            self.error = String(describing: error)
            ready = false
        }
    }

    /// RealityKit's postprocess callback.
    func process(_ c: ARView.PostProcessContext) {
        // (older GPUs want a plain BGRA view of the output; see Apple's "Checking the pixel format of a postprocess effect's output texture")
        var target = c.targetColorTexture
        if !c.device.supportsFamily(.apple2), let v = c.targetColorTexture.makeTextureView(pixelFormat: .bgra8Unorm) { target = v }
        encode(commandBuffer: c.commandBuffer, color: c.sourceColorTexture, depth: c.sourceDepthTexture, target: target, projection: c.projection)
    }

    private struct Args {
        var a: SIMD4<Float>   // B (near, for RealityKit's projection), x scale, y scale, radius
        var b: SIMD4<Float>   // occlusion, lift, source is linear, target is linear
        var c: SIMD4<Float>   // grade, vignette, debug, A (0 for RealityKit's projection)
    }

    private static func linear(_ f: MTLPixelFormat) -> Bool {
        switch f {
        case .bgra8Unorm, .rgba8Unorm, .bgr10a2Unorm, .rgb10a2Unorm, .bgr10_xr, .bgra10_xr: return false   // holds display (gamma) values
        default: return true                                                         // sRGB and float formats read and write linear light
        }
    }

    /// The three passes. `depth` is RealityKit's depth buffer (reverse-Z, infinite far plane: depth = near / distance).
    func encode(commandBuffer: MTLCommandBuffer, color: MTLTexture, depth: MTLTexture, target: MTLTexture, projection p: simd_float4x4) {
        guard ready, let aoPipe, let blurPipe, let finalPipe else {
            if let blit = commandBuffer.makeBlitCommandEncoder() {
                blit.copy(from: color, to: target)
                blit.endEncoding()
            }
            return
        }
        let s = settings
        let w = color.width, h = color.height, hw = max(1, (w + 1) / 2), hh = max(1, (h + 1) / 2)
        if aoA == nil || aoA?.width != hw || aoA?.height != hh {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: hw, height: hh, mipmapped: false)
            d.usage = [.shaderRead, .shaderWrite]
            d.storageMode = .private
            aoA = commandBuffer.device.makeTexture(descriptor: d)
            aoB = commandBuffer.device.makeTexture(descriptor: d)
        }
        guard let aoA, let aoB else { return }
        // Distance from a stored depth d: clip z = A*z + B and clip w = -z, so distance = B / (d + A). RealityKit draws with
        // a reversed projection (far away is d = 0): A = 0 and B = near when the camera has no far plane, a small positive A
        // when it has one (the app's does). Any other kind of projection gets the grade alone, without the occlusion.
        let A = p.columns.2.z, B = p.columns.3.z, sx = p.columns.0.x, sy = p.columns.1.y
        let usable = B.isFinite && B > 0 && A.isFinite && A >= 0 && A < 0.05 && abs(p.columns.2.w + 1) < 1e-3
            && sx.isFinite && sy.isFinite && abs(sx) > 1e-4 && abs(sy) > 1e-4
        var args = Args(a: SIMD4(usable ? B : 0.05, usable ? sx : 1, usable ? sy : 1, s.radius),
                        b: SIMD4(usable ? s.occlusion : 0, s.lift, PostFX.linear(color.pixelFormat) ? 1 : 0, PostFX.linear(target.pixelFormat) ? 1 : 0),
                        c: SIMD4(s.grade, 0.14, Float(s.debug), usable ? A : 0))
        func run(_ pipe: MTLComputePipelineState, _ textures: [MTLTexture], width: Int, height: Int) {
            guard let e = commandBuffer.makeComputeCommandEncoder() else { return }
            e.setComputePipelineState(pipe)
            for (i, t) in textures.enumerated() { e.setTexture(t, index: i) }
            e.setBytes(&args, length: MemoryLayout<Args>.stride, index: 0)
            let tw = pipe.threadExecutionWidth, th = max(1, pipe.maxTotalThreadsPerThreadgroup / tw)
            e.dispatchThreadgroups(MTLSize(width: (width + tw - 1) / tw, height: (height + th - 1) / th, depth: 1),
                                   threadsPerThreadgroup: MTLSize(width: tw, height: th, depth: 1))
            e.endEncoding()
        }
        run(aoPipe, [depth, aoA], width: hw, height: hh)
        run(blurPipe, [aoA, aoB], width: hw, height: hh)
        run(finalPipe, [color, target, depth, aoB], width: w, height: h)
        lock.lock(); _frames += 1; lock.unlock()
    }

    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Args { float4 a; float4 b; float4 c; };

    static inline float3 viewPos(float2 px, float2 inv, float dist, float sx, float sy) {
        float2 uv = (px + 0.5f) * inv;
        float2 ndc = float2(uv.x * 2.0f - 1.0f, 1.0f - uv.y * 2.0f);
        return float3(ndc.x * dist / sx, ndc.y * dist / sy, dist);
    }

    static inline float3 posAt(texture2d<float, access::read> depthTex, int2 p, int2 size, float2 inv, float near, float A, float sx, float sy) {
        int2 q = clamp(p, int2(0), size - 1);
        float d = depthTex.read(uint2(q)).r;
        return viewPos(float2(q), inv, near / max(d + A, 1e-6f), sx, sy);
    }

    // Pass 1, half size: how much of the hemisphere above each point is blocked by nearby surfaces
    // (the "scalable ambient obscurance" estimator), written with the point's distance beside it.
    kernel void fxAO(texture2d<float, access::read> depthTex [[texture(0)]],
                     texture2d<float, access::write> outAO [[texture(1)]],
                     constant Args &u [[buffer(0)]],
                     uint2 gid [[thread_position_in_grid]])
    {
        if (gid.x >= outAO.get_width() || gid.y >= outAO.get_height()) { return; }
        int2 fs = int2(depthTex.get_width(), depthTex.get_height());
        float near = u.a.x, sx = u.a.y, sy = u.a.z, R = u.a.w, A = u.c.w;
        int2 fp = min(int2(gid) * 2 + 1, fs - 1);
        float d0 = depthTex.read(uint2(fp)).r;
        if (d0 < 1e-6f || u.b.x <= 0.0f) { outAO.write(float4(1.0f, 1e6f, 0.0f, 0.0f), gid); return; }
        float2 inv = 1.0f / float2(fs);
        float dist = near / (d0 + A);
        float3 C = viewPos(float2(fp), inv, dist, sx, sy);
        // the surface's facing, from its neighbours (whichever side is on the same surface)
        float3 Pr = posAt(depthTex, fp + int2(1, 0), fs, inv, near, A, sx, sy), Pl = posAt(depthTex, fp - int2(1, 0), fs, inv, near, A, sx, sy);
        float3 Pd = posAt(depthTex, fp + int2(0, 1), fs, inv, near, A, sx, sy), Pu = posAt(depthTex, fp - int2(0, 1), fs, inv, near, A, sx, sy);
        float3 dx = (fabs(Pr.z - C.z) < fabs(C.z - Pl.z)) ? (Pr - C) : (C - Pl);
        float3 dy = (fabs(Pd.z - C.z) < fabs(C.z - Pu.z)) ? (Pd - C) : (C - Pu);
        float3 n = normalize(cross(dy, dx));
        if (dot(n, C) > 0.0f) { n = -n; }
        float projPx = fabs(sy) * float(fs.y) * 0.5f;
        float rPx = min(R * projPx / dist, 0.22f * float(fs.y));
        if (rPx < 2.5f) { outAO.write(float4(1.0f, dist, 0.0f, 0.0f), gid); return; }
        uint ix = (gid.x & 3u) + ((gid.y & 3u) << 2);
        float rot = float((ix * 7u) & 15u) * (6.2831853f / 16.0f);
        const int N = 14;
        float R2 = R * R, sum = 0.0f, bias = 0.012f * (1.0f + dist * 0.15f);
        for (int i = 0; i < N; ++i) {
            float a = (float(i) + 0.5f) / float(N);
            float ang = a * (6.2831853f * 3.0f) + rot;
            float2 sp = float2(fp) + float2(cos(ang), sin(ang)) * (a * rPx);
            if (sp.x < 0.0f || sp.y < 0.0f || sp.x >= float(fs.x) || sp.y >= float(fs.y)) { continue; }
            int2 q = int2(sp);
            float dq = depthTex.read(uint2(q)).r;
            if (dq < 1e-6f) { continue; }
            float3 v = viewPos(float2(q), inv, near / (dq + A), sx, sy) - C;
            float vv = dot(v, v), vn = dot(v, n);
            // falls away gently with distance (to the power 1.5), so a corner fades out over a couple of feet instead of
            // drawing a dark line along the crease
            float f = max(R2 - vv, 0.0f) / R2;
            sum += f * sqrt(f) * max((vn - bias) / (vv + 0.0006f), 0.0f);
        }
        // (times R: the estimator's units are 1/metre, so this keeps a corner equally dark whatever the reach)
        float lit = max(0.0f, 1.0f - sum * 1.5f * R / float(N));
        outAO.write(float4(lit, dist, 0.0f, 0.0f), gid);
    }

    // Pass 2, half size: average each 4 x 4 block (one full turn of the sampling pattern), keeping to the same surface.
    kernel void fxBlur(texture2d<float, access::read> inAO [[texture(0)]],
                       texture2d<float, access::write> outAO [[texture(1)]],
                       constant Args &u [[buffer(0)]],
                       uint2 gid [[thread_position_in_grid]])
    {
        if (gid.x >= outAO.get_width() || gid.y >= outAO.get_height()) { return; }
        int2 hs = int2(inAO.get_width(), inAO.get_height());
        float4 c = inAO.read(gid);
        if (c.g > 9e5f) { outAO.write(c, gid); return; }
        float sum = 0.0f, wsum = 0.0f;
        for (int y = -2; y <= 1; ++y) {
            for (int x = -2; x <= 1; ++x) {
                float4 s = inAO.read(uint2(clamp(int2(gid) + int2(x, y), int2(0), hs - 1)));
                float w = max(0.0f, 1.0f - fabs(s.g - c.g) / (0.05f * c.g + 0.02f));
                sum += s.r * w; wsum += w;
            }
        }
        outAO.write(float4(wsum > 1e-4f ? sum / wsum : c.r, c.g, 0.0f, 0.0f), gid);
    }

    // Pass 3, full size: lay the occlusion over the picture (following edges in depth), then the grade.
    kernel void fxFinal(texture2d<half, access::read> inColor [[texture(0)]],
                        texture2d<half, access::write> outColor [[texture(1)]],
                        texture2d<float, access::read> depthTex [[texture(2)]],
                        texture2d<float, access::read> aoTex [[texture(3)]],
                        constant Args &u [[buffer(0)]],
                        uint2 gid [[thread_position_in_grid]])
    {
        if (gid.x >= inColor.get_width() || gid.y >= inColor.get_height()) { return; }
        half4 src = inColor.read(gid);
        float3 col = max(float3(src.rgb), 0.0f);
        if (u.b.z < 0.5f) { col = pow(col, float3(2.2f)); }
        int2 ds = int2(depthTex.get_width(), depthTex.get_height());
        float d = depthTex.read(uint2(min(int2(gid), ds - 1))).r;
        float ao = 1.0f, dist = 0.0f;
        if (d >= 1e-6f && u.b.x > 0.0f) {
            dist = u.a.x / (d + u.c.w);
            int2 hs = int2(aoTex.get_width(), aoTex.get_height());
            float2 hp = (float2(gid) - 1.0f) * 0.5f;
            float2 base = floor(hp), fr = hp - base;
            float sum = 0.0f, wsum = 0.0f, nearest = 1.0f, best = 1e9f;
            for (int j = 0; j < 2; ++j) {
                for (int i = 0; i < 2; ++i) {
                    float4 s = aoTex.read(uint2(clamp(int2(base) + int2(i, j), int2(0), hs - 1)));
                    float dd = fabs(s.g - dist);
                    float w = (i == 0 ? 1.0f - fr.x : fr.x) * (j == 0 ? 1.0f - fr.y : fr.y) * max(0.0f, 1.0f - dd / (0.05f * dist + 0.02f));
                    sum += s.r * w; wsum += w;
                    if (dd < best) { best = dd; nearest = s.r; }
                }
            }
            ao = wsum > 1e-4f ? sum / wsum : nearest;
            // a fully hidden crease keeps 40% of its light: rooms bounce light into their corners
            ao = 1.0f - 0.6f * saturate(u.b.x) * (1.0f - ao);
        }
        int debug = int(u.c.z + 0.5f);
        if (debug == 1) { col = float3(ao); }
        else if (debug == 2) { col = d < 1e-6f ? float3(0.0f, 0.0f, 0.3f) : float3(fract(dist), fract(dist * 0.1f), ao); }
        else {
            col *= ao;
            float k = saturate(u.c.x);
            if (k > 0.0f) {
                float3 g = pow(col, float3(1.0f / 2.2f));
                g = pow(g, float3(1.0f - saturate(u.b.y) * k));                        // middle tones up, the way a camera exposes for a room
                float3 c01 = saturate(g);
                g += (c01 * c01 * (3.0f - 2.0f * c01) - c01) * (0.20f * k);            // a little contrast
                float luma = dot(g, float3(0.299f, 0.587f, 0.114f));
                g = mix(float3(luma), g, 1.0f + 0.05f * k);                           // a little colour
                g *= mix(float3(1.0f), float3(1.006f, 1.0f, 0.990f), k);              // a breath of warmth
                float2 uv = (float2(gid) + 0.5f) / float2(inColor.get_width(), inColor.get_height()) - 0.5f;
                g *= 1.0f - u.c.y * k * pow(saturate(length(uv) * 1.35f), 2.4f);      // faint vignette
                col = pow(max(g, 0.0f), float3(2.2f));
            }
        }
        if (u.b.w < 0.5f) { col = pow(max(col, 0.0f), float3(1.0f / 2.2f)); }
        outColor.write(half4(half3(col), src.a), gid);
    }
    """
}
