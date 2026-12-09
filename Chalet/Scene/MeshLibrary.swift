import Foundation
import RealityKit
import ImageIO
import Metal
import simd
import os
#if canImport(UIKit)
import UIKit
#else
// (the Mac shading check, ci/fxmac, builds the real rooms with this same file)
import AppKit
typealias UIColor = NSColor
#endif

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
    private var surfaces: [String: TextureResource] = [:]
    private var shadowMat: RealityKit.Material?
    /// Surface classes that carry a normal map (their meshes need tangents).
    private static let bumpy: Set<String> = ["fabric", "velvet", "rug", "leather", "wood", "carpet", "tile",
                                             "siding", "shingle", "grass", "asphalt", "concrete", "leaf", "bark", "paint"]

    /// `folder`: where Model/ is, when it isn't inside the app (the Mac shading check).
    init(manifest: Manifest, folder given: URL? = nil) throws {
        self.manifest = manifest
        guard let folder = given ?? Bundle.main.url(forResource: "Model", withExtension: nil),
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
            if sub.u >= 0, d.textureCoordinates != nil, normals.count == positions.count,
               sub.m >= 0, sub.m < manifest.mats.count, let cl = manifest.mats[sub.m].cl, MeshLibrary.bumpy.contains(cl) {
                // tangents follow the box mapping the exporter used: along x on tops, up the height on sides
                d.tangents = MeshBuffers.Tangents(normals.map { nrm -> SIMD3<Float> in
                    let axis: SIMD3<Float> = abs(nrm.y) > 0.7 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)
                    let t = axis - nrm * simd_dot(nrm, axis)
                    let len = simd_length(t)
                    return len > 1e-4 ? t / len : SIMD3(1, 0, 0)
                })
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

    /// A picture file as stored (PNG or JPEG), or nil if it isn't there.
    static func image(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    /// three.js colors here are linear values; RealityKit takes them as linear sRGB.
    static func linear(_ c: [Double], alpha: Double = 1) -> UIColor {
        let r = c.count > 0 ? c[0] : 1, g = c.count > 1 ? c[1] : 1, b = c.count > 2 ? c[2] : 1
        if let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
           let cg = CGColor(colorSpace: space, components: [CGFloat(r), CGFloat(g), CGFloat(b), CGFloat(alpha)]) {
            #if canImport(UIKit)
            return UIColor(cgColor: cg)
            #else
            if let c = NSColor(cgColor: cg) { return c }
            #endif
        }
        func enc(_ x: Double) -> CGFloat { CGFloat(x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055) }
        return UIColor(red: enc(r), green: enc(g), blue: enc(b), alpha: CGFloat(alpha))
    }

    private func texture(_ i: Int) -> TextureResource? {
        if let t = textures[i] { return t }
        guard let img = MeshLibrary.image(folder.appendingPathComponent("tex\(i).png")) else { return nil }
        var opts = TextureResource.CreateOptions(semantic: .color)
        opts.mipmapsMode = .allocateAndGenerateAll
        guard let t = try? TextureResource.generate(from: img, options: opts) else { return nil }
        textures[i] = t
        return t
    }

    /// A generated surface texture from Model/ (normal maps, wood grain, the contact shadow).
    private func surface(_ name: String, _ semantic: TextureResource.Semantic) -> TextureResource? {
        if let t = surfaces[name] { return t }
        // (scanned materials are JPEGs, the few made by hand are PNGs)
        let jpg = folder.appendingPathComponent(name + ".jpg"), png = folder.appendingPathComponent(name + ".png")
        guard let img = MeshLibrary.image(jpg) ?? MeshLibrary.image(png) else { return nil }
        var opts = TextureResource.CreateOptions(semantic: semantic)
        opts.mipmapsMode = .allocateAndGenerateAll
        guard let t = try? TextureResource.generate(from: img, options: opts) else { return nil }
        surfaces[name] = t
        return t
    }

    /// A soft shadow that sits on the floor under a piece: the blur stays the same width whatever the piece's size.
    func shadowEntity(width w: Float, depth d: Float) -> ModelEntity? {
        if shadowMat == nil, let t = surface("shadow", .color) {
            var u = UnlitMaterial()
            u.color = .init(tint: UIColor(white: 0, alpha: 0.36), texture: MaterialParameters.Texture(t))
            u.blending = .transparent(opacity: .init(floatLiteral: 1))
            // shadows only tint what's under them: they must not hide each other or the sun patches on the floor
            u.writesDepth = false
            shadowMat = u
        }
        guard let mat = shadowMat, w > 1, d > 1 else { return nil }
        let band = min(11, 0.8 * min(w, d))                 // world width of the blurred edge
        let out = band * 0.5075, inn = band * 0.4925        // the texture is half-dark at u = 0.203 of a 0.4 edge band
        let xs: [Float] = [-w / 2 - out, -w / 2 + inn, w / 2 - inn, w / 2 + out]
        let zs: [Float] = [-d / 2 - out, -d / 2 + inn, d / 2 - inn, d / 2 + out]
        let uv: [Float] = [0, 0.4, 0.6, 1]
        var pos: [SIMD3<Float>] = [], tc: [SIMD2<Float>] = [], idx: [UInt32] = []
        for j in 0..<4 { for i in 0..<4 { pos.append(SIMD3(xs[i], 0, zs[j])); tc.append(SIMD2(uv[i], uv[j])) } }
        for j in 0..<3 {
            for i in 0..<3 {
                let a = UInt32(j * 4 + i), b = a + 1, c = a + 4, e = a + 5
                idx += [a, c, b, b, c, e]
            }
        }
        var desc = MeshDescriptor(name: "shadow")
        desc.positions = MeshBuffers.Positions(pos)
        desc.normals = MeshBuffers.Normals([SIMD3<Float>](repeating: SIMD3(0, 1, 0), count: pos.count))
        desc.textureCoordinates = MeshBuffers.TextureCoordinates(tc)
        desc.primitives = .triangles(idx)
        guard let mesh = try? MeshResource.generate(from: [desc]) else { return nil }
        let e = ModelEntity(mesh: mesh, materials: [mat])
        e.components.set(DynamicLightShadowComponent(castsShadow: false))
        return e
    }

    private func layered(_ pb: inout PhysicallyBasedMaterial, _ color: UIColor, _ albedo: String, _ normal: String?, rough: Float) {
        pb.roughness = .init(floatLiteral: rough)
        if let a = surface(albedo, .color) { pb.baseColor = .init(tint: color, texture: MeshLibrary.tex(a)) }
        if let normal, let n = surface(normal, .normal) { pb.normal = .init(texture: MeshLibrary.tex(n)) }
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

    /// The scanned colour layers average 0.8 (so their light parts have room): the tint makes up for it.
    private static let gain = 1.25

    /// A scanned (or made) surface: its colour detail tinted with `c`, and its relief.
    private func scanned(_ pb: inout PhysicallyBasedMaterial, _ c: [Double], albedo: String?, normal: String?, rough: Float, gain: Double = MeshLibrary.gain) {
        pb.roughness = .init(floatLiteral: rough)
        if let albedo, let a = surface(albedo, .color) {
            pb.baseColor = .init(tint: MeshLibrary.linear(c.map { $0 * gain }), texture: MeshLibrary.tex(a))
        } else {
            pb.baseColor = .init(tint: MeshLibrary.linear(c))
        }
        if let normal, let n = surface(normal, .normal) { pb.normal = .init(texture: MeshLibrary.tex(n)) }
    }

    func material(_ i: Int) -> RealityKit.Material {
        if let m = materials[i] { return m }
        guard i >= 0, i < manifest.mats.count else { return SimpleMaterial() }
        let m = manifest.mats[i]
        let color = MeshLibrary.linear(m.c)
        let cl = m.cl ?? ""
        let tex = m.tx >= 0 ? texture(m.tx) : nil
        // the colour a drawn texture averaged to, times the material's own colour: what a scanned stand-in is tinted with
        var drawn = m.c
        if m.tx >= 0, let avg = manifest.texAvg, m.tx < avg.count, avg[m.tx].count == 3, m.c.count == 3 { drawn = zip(m.c, avg[m.tx]).map { $0 * $1 } }
        let made: RealityKit.Material
        if cl == "screen" {
            // a TV that's off: black glass that mirrors the room
            var pb = PhysicallyBasedMaterial()
            pb.baseColor = .init(tint: MeshLibrary.linear([0.012, 0.013, 0.016]))
            pb.roughness = .init(floatLiteral: 0.07)
            pb.clearcoat = .init(floatLiteral: 1)
            pb.clearcoatRoughness = .init(floatLiteral: 0.03)
            made = pb
        } else if m.k == "unlit" {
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
                // paint, laminate, plastic, powder-coated steel: a satin finish that takes a soft highlight (chalk-flat reads as a toy)
                pb.roughness = .init(floatLiteral: 0.58)
                pb.metallic = .init(floatLiteral: 0)
            }
            // real surfaces: weave, grain and pile catch the light
            switch cl {
            case "fabric":
                scanned(&pb, m.c, albedo: "a_fabric", normal: "n_fabric", rough: 0.93)
                pb.sheen = .init(tint: UIColor(white: 0.3, alpha: 1))
            case "velvet":
                scanned(&pb, m.c, albedo: "a_velvet", normal: "n_velvet", rough: 0.85)
                pb.sheen = .init(tint: UIColor(white: 0.55, alpha: 1))
            case "rug":
                // the area rug is a woven picture of its own (when it came with a drawn one); a plain rug is fabric
                if tex != nil, let a = surface("a_rug", .color) {
                    pb.baseColor = .init(tint: .white, texture: MeshLibrary.tex(a))
                    pb.roughness = .init(floatLiteral: 0.96)
                } else {
                    scanned(&pb, m.c, albedo: "a_fabric", normal: "n_fabric", rough: 0.95)
                }
                pb.sheen = .init(tint: UIColor(white: 0.25, alpha: 1))
            case "leather":
                scanned(&pb, m.c, albedo: "a_leather", normal: "n_leather", rough: 0.44)
            case "wood":
                scanned(&pb, m.c, albedo: "a_wood", normal: "n_wood", rough: 0.44)
                pb.clearcoat = .init(floatLiteral: 0.25)
                pb.clearcoatRoughness = .init(floatLiteral: 0.35)
            case "carpet":
                scanned(&pb, drawn, albedo: "a_carpet", normal: "n_carpet", rough: 1)
                pb.sheen = .init(tint: UIColor(white: 0.16, alpha: 1))
            case "tile":
                scanned(&pb, drawn, albedo: "a_tile", normal: "n_tile", rough: 0.3)
            case "marble":
                // a honed white slab: the picture is the stone itself; glossy enough to mirror the window
                if let a = surface("a_marble", .color) { pb.baseColor = .init(tint: .white, texture: MeshLibrary.tex(a)) }
                pb.roughness = .init(floatLiteral: 0.16)
                pb.clearcoat = .init(floatLiteral: 0.6)
                pb.clearcoatRoughness = .init(floatLiteral: 0.08)
                pb.metallic = .init(floatLiteral: 0)
            // outside surfaces and painted walls
            case "siding": layered(&pb, color, "a_siding", "n_siding", rough: 0.55)
            case "shingle": scanned(&pb, m.c, albedo: "a_shingle", normal: "n_shingle", rough: 0.9)
            case "grass": scanned(&pb, m.c, albedo: "a_grass", normal: "n_grass", rough: 1, gain: 1.0)   // (a lawn at full gain glows)
            case "asphalt": scanned(&pb, m.c, albedo: "a_asphalt", normal: "n_asphalt", rough: 0.92)
            case "concrete": scanned(&pb, m.c, albedo: "a_concrete", normal: "n_concrete", rough: 0.88)
            case "leaf":
                layered(&pb, color, "a_leaf", "n_leaf", rough: 0.75)
                pb.sheen = .init(tint: UIColor(white: 0.12, alpha: 1))
            case "bark": layered(&pb, color, "a_bark", "n_bark", rough: 0.95)
            case "paint":
                scanned(&pb, m.c, albedo: "a_paint", normal: "n_paint", rough: 0.74)
            case "glass":
                // bottle glass: deep colour and one smooth, sharp reflection (a second glossy coat on top of it washes the
                // colour out to pastel under the room light), so the body stays dark and the edges and window side catch
                pb.roughness = .init(floatLiteral: 0.09)
                pb.metallic = .init(floatLiteral: 0)
                pb.specular = .init(floatLiteral: 0.45)
            default:
                break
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
