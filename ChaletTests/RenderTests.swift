import XCTest
import Metal
import simd
@testable import Chalet

/// The finishing shader (PostFX) on the GPU: it compiles, and on a made-up scene it darkens where it should and nowhere else.
final class RenderTests: XCTestCase {
    func testPostFXShadesAStepAndLeavesFlatWallsAlone() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw XCTSkip("no GPU here") }
        let fx = PostFX()
        fx.prepare(device: device)
        XCTAssertNil(fx.error, fx.error ?? "")
        XCTAssertTrue(fx.ready)

        let n = 128, near: Float = 0.05
        func texture(_ format: MTLPixelFormat, _ usage: MTLTextureUsage) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: n, height: n, mipmapped: false)
            d.usage = usage
            d.storageMode = .shared
            return try XCTUnwrap(device.makeTexture(descriptor: d))
        }
        // a wall 3 m away filling the left half, and a cabinet face 2.5 m away filling the right half
        // (depth is stored the way RealityKit stores it: near / distance)
        let depth = try texture(.r32Float, [.shaderRead])
        var dvals = [Float](repeating: 0, count: n * n)
        for y in 0..<n { for x in 0..<n { dvals[y * n + x] = near / (x < n / 2 ? 3.0 : 2.5) } }
        dvals.withUnsafeBytes { depth.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: n * 4) }
        let color = try texture(.rgba32Float, [.shaderRead])
        let grey = [Float](repeating: 0.5, count: n * n * 4)
        grey.withUnsafeBytes { color.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: n * 16) }
        let target = try texture(.rgba32Float, [.shaderRead, .shaderWrite])
        var proj = simd_float4x4(0)
        proj.columns.0.x = 1.5; proj.columns.1.y = 1.5; proj.columns.2.w = -1; proj.columns.3.z = near

        func render(debug: Int32) throws -> [Float] {
            var s = PostFX.Settings()
            s.debug = debug
            fx.settings = s
            let cb = try XCTUnwrap(queue.makeCommandBuffer())
            fx.encode(commandBuffer: cb, color: color, depth: depth, target: target, projection: proj)
            cb.commit()
            cb.waitUntilCompleted()
            XCTAssertNil(cb.error)
            var out = [Float](repeating: -1, count: n * n * 4)
            out.withUnsafeMutableBytes { target.getBytes($0.baseAddress!, bytesPerRow: n * 16, from: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0) }
            return out
        }
        // the occlusion on its own (the picture is occlusion squared)
        let ao = try render(debug: 1)
        func at(_ x: Int, _ y: Int) -> Float { ao[(y * n + x) * 4] }
        let row = n / 2
        XCTAssertGreaterThan(at(12, row), 0.95, "a flat wall away from anything isn't shaded")
        XCTAssertGreaterThan(at(n - 12, row), 0.95, "nor is the flat front of the cabinet")
        let beside = (n / 2 - 7..<n / 2 - 1).map { at($0, row) }.min() ?? 1
        XCTAssertLessThan(beside, 0.9, "the wall is shaded where the cabinet stands in front of it: \(beside)")
        let front = (n / 2 + 3..<n / 2 + 9).map { at($0, row) }.min() ?? 0
        XCTAssertGreaterThan(front, 0.9, "the cabinet's own face stays light right up to its edge: \(front)")
        // the finished picture: every pixel written, nothing blown out or black on a mid-grey scene
        let pic = try render(debug: 0)
        let reds = stride(from: 0, to: pic.count, by: 4).map { pic[$0] }
        XCTAssertGreaterThan(reds.min() ?? 0, 0.15)
        XCTAssertLessThan(reds.max() ?? 1, 0.75)
    }
}
