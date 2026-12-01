import Foundation
import RealityKit
import UIKit
import Metal
import os

let appLog = Logger(subsystem: "com.michaelkoonmen.chalet", category: "app")

/// Turns the exported mesh data (Model/models.bin + manifest.json + texN.png) into RealityKit entities.
/// Each part is built once and cloned after that, so meshes and materials are shared.
@MainActor
final class MeshLibrary {
    let manifest: Manifest
    private let bin: Data
    private let folder: URL
    private var templates: [String: Entity] = [:]
    private var materials: [Int: RealityKit.Material] = [:]
    private var textures: [Int: TextureResource] = [:]

    init(manifest: Manifest) throws {
        self.manifest = manifest
        guard let folder = Bundle.main.url(forResource: "Model", withExtension: nil),
              let data = try? Data(contentsOf: folder.appendingPathComponent("models.bin")) else {
            throw NSError(domain: "Chalet", code: 2, userInfo: [NSLocalizedDescriptionKey: "Model/models.bin is missing from the app."])
        }
        self.folder = folder
        self.bin = data
    }

    private func floats(_ offset: Int, _ count: Int) -> [Float] {
        guard offset >= 0, count > 0, offset + count * 4 <= bin.count else { return [] }
        var out = [Float](repeating: 0, count: count)
        out.withUnsafeMutableBytes { dst in
            _ = bin.copyBytes(to: dst.bindMemory(to: UInt8.self), from: offset..<(offset + count * 4))
        }
        return out
    }

    private func uints(_ offset: Int, _ count: Int) -> [UInt32] {
        guard offset >= 0, count > 0, offset + count * 4 <= bin.count else { return [] }
        var out = [UInt32](repeating: 0, count: count)
        out.withUnsafeMutableBytes { dst in
            _ = bin.copyBytes(to: dst.bindMemory(to: UInt8.self), from: offset..<(offset + count * 4))
        }
        return out
    }

    /// A fresh copy of a part (shares meshes and materials with the original).
    func entity(_ unit: String) -> Entity {
        if let t = templates[unit] { return t.clone(recursive: true) }
        let t = build(unit)
        templates[unit] = t
        return t.clone(recursive: true)
    }

    private func build(_ name: String) -> Entity {
        let root = Entity()
        root.name = name
        guard let unit = manifest.units[name] else {
            appLog.error("Missing part \(name, privacy: .public)")
            return root
        }
        for (k, sub) in unit.subs.enumerated() {
            let p = floats(sub.p, sub.vc * 3), n = floats(sub.n, sub.vc * 3), idx = uints(sub.i, sub.ic)
            guard p.count == sub.vc * 3, !idx.isEmpty else { continue }
            var positions = [SIMD3<Float>](), normals = [SIMD3<Float>]()
            positions.reserveCapacity(sub.vc)
            normals.reserveCapacity(sub.vc)
            for v in 0..<sub.vc {
                positions.append(SIMD3(p[v * 3], p[v * 3 + 1], p[v * 3 + 2]))
                if n.count == p.count { normals.append(SIMD3(n[v * 3], n[v * 3 + 1], n[v * 3 + 2])) }
            }
            var d = MeshDescriptor(name: "\(name)_\(k)")
            d.positions = MeshBuffers.Positions(positions)
            if normals.count == positions.count { d.normals = MeshBuffers.Normals(normals) }
            if sub.u >= 0 {
                let u = floats(sub.u, sub.vc * 2)
                if u.count == sub.vc * 2 {
                    // three.js puts v = 0 at the bottom of an image; RealityKit puts it at the top.
                    d.textureCoordinates = MeshBuffers.TextureCoordinates((0..<sub.vc).map { SIMD2(u[$0 * 2], 1 - u[$0 * 2 + 1]) })
                }
            }
            d.primitives = .triangles(idx)
            do {
                let mesh = try MeshResource.generate(from: [d])
                let e = ModelEntity(mesh: mesh, materials: [material(sub.m)])
                if !sub.s { e.components.set(DynamicLightShadowComponent(castsShadow: false)) }
                root.addChild(e)
            } catch {
                appLog.error("Mesh \(name, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        return root
    }

    /// three.js colors here are linear values; RealityKit takes them as linear sRGB.
    static func linear(_ c: [Double], alpha: Double = 1) -> UIColor {
        let r = c.count > 0 ? c[0] : 1, g = c.count > 1 ? c[1] : 1, b = c.count > 2 ? c[2] : 1
        if let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
           let cg = CGColor(colorSpace: space, components: [CGFloat(r), CGFloat(g), CGFloat(b), CGFloat(alpha)]) {
            return UIColor(cgColor: cg)
        }
        func enc(_ x: Double) -> CGFloat { CGFloat(x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055) }
        return UIColor(red: enc(r), green: enc(g), blue: enc(b), alpha: CGFloat(alpha))
    }

    private func texture(_ i: Int) -> TextureResource? {
        if let t = textures[i] { return t }
        let url = folder.appendingPathComponent("tex\(i).png")
        guard let img = UIImage(contentsOfFile: url.path)?.cgImage else { return nil }
        var opts = TextureResource.CreateOptions(semantic: .color)
        opts.mipmapsMode = .allocateAndGenerateAll
        guard let t = try? TextureResource.generate(from: img, options: opts) else { return nil }
        textures[i] = t
        return t
    }

    static func tex(_ r: TextureResource) -> MaterialParameters.Texture {
        var t = MaterialParameters.Texture(r)
        t.sampler = repeatSampler
        return t
    }

    static let repeatSampler: MaterialParameters.Texture.Sampler = {
        let s = MTLSamplerDescriptor()
        s.sAddressMode = .repeat
        s.tAddressMode = .repeat
        s.minFilter = .linear
        s.magFilter = .linear
        s.mipFilter = .linear
        s.maxAnisotropy = 8
        return MaterialParameters.Texture.Sampler(s)
    }()

    func material(_ i: Int) -> RealityKit.Material {
        if let m = materials[i] { return m }
        guard i >= 0, i < manifest.mats.count else { return SimpleMaterial() }
        let m = manifest.mats[i]
        let color = MeshLibrary.linear(m.c)
        let tex = m.tx >= 0 ? texture(m.tx) : nil
        let made: RealityKit.Material
        if m.k == "unlit" {
            var u = UnlitMaterial()
            if let tex {
                u.color = .init(tint: color, texture: MeshLibrary.tex(tex))
            } else {
                u.color = .init(tint: color)
            }
            if m.t { u.blending = .transparent(opacity: .init(floatLiteral: Float(m.o))) }
            made = u
        } else {
            var pb = PhysicallyBasedMaterial()
            if let tex {
                pb.baseColor = .init(tint: color, texture: MeshLibrary.tex(tex))
            } else {
                pb.baseColor = .init(tint: color)
            }
            let gray = m.c.count == 3 && abs(m.c[0] - m.c[1]) < 0.06 && abs(m.c[1] - m.c[2]) < 0.06
            let avg = m.c.reduce(0, +) / Double(max(1, m.c.count))
            if m.k == "phong" {
                let gloss = sqrt(2 / (m.sh + 2))
                pb.roughness = .init(floatLiteral: Float(0.3 + 0.5 * gloss))
                if gray && m.sh >= 50 && avg > 0.55 && avg < 0.86 { pb.metallic = .init(floatLiteral: 0.85); pb.roughness = .init(floatLiteral: 0.3) }
                if gray && m.sh >= 85 && avg >= 0.86 { pb.metallic = .init(floatLiteral: 1); pb.roughness = .init(floatLiteral: 0.04) } // mirror
            } else {
                pb.roughness = .init(floatLiteral: 0.82)
                pb.metallic = .init(floatLiteral: 0)
            }
            if let mt = m.mt, mt > 0 {
                pb.metallic = .init(floatLiteral: Float(mt))
                pb.roughness = .init(floatLiteral: 0.34)
            }
            if m.t {
                pb.blending = .transparent(opacity: .init(floatLiteral: Float(m.o)))
                pb.roughness = .init(floatLiteral: 0.08)
            }
            if m.d { pb.faceCulling = .none }
            made = pb
        }
        materials[i] = made
        return made
    }
}
