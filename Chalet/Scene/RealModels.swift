import RealityKit
import UIKit

/// Real scanned models from Poly Haven (CC0, polyhaven.com; fetched and prepared by .github/workflows/assets.yml):
/// potted plants as real 3D models, and trees as photo-real cut-outs rendered from scanned trees, stood up as
/// three crossed cards (the way games draw distant trees). Files live in Model/real/.
@MainActor
final class RealModels {
    private let folder: URL
    private var plants: [String: Entity] = [:]
    private var cards: [String: (mat: PhysicallyBasedMaterial, aspect: Float)] = [:]

    /// Which real plant replaces which built-in plant model.
    static let plantFor: [String: String] = [
        "p_palm": "pachira_aquatica_01",       // tall money tree for the big palm by the door
        "p_monstera": "potted_plant_02",
        "p_snake": "potted_plant_01",
        "p_loftplant": "potted_plant_02"
    ]
    static let pines = ["pine_sapling_small_0", "pine_sapling_small_1", "pine_sapling_small_2", "fir_sapling_0", "fir_sapling_1", "fir_sapling_2"]
    static let broadleaf = ["island_tree_02_0", "tree_small_02_0"]

    init?() {
        guard let f = Bundle.main.url(forResource: "real", withExtension: nil, subdirectory: "Model") else { return nil }
        folder = f
    }

    /// A real plant, scaled so it's `height` inches tall, standing on its base at the origin. Nil if there isn't one.
    func plant(for model: String, height: Float) async -> Entity? {
        guard let name = RealModels.plantFor[model] else { return nil }
        return await plant(named: name, height: height)
    }

    /// The small scanned succulent that stands in for every little pot on a table, shelf or cabinet.
    static let small = "potted_plant_04"

    /// A real plant by file name, scaled so it's `height` inches tall, standing on its base at the origin.
    func plant(named name: String, height: Float) async -> Entity? {
        if plants[name] == nil {
            let url = folder.appendingPathComponent(name + ".usdz")
            guard let e = try? await Entity(contentsOf: url) else { return nil }
            plants[name] = e
        }
        guard let src = plants[name] else { return nil }
        let e = src.clone(recursive: true)
        let holder = Entity()
        holder.addChild(e)
        let b = e.visualBounds(relativeTo: holder)
        guard b.extents.y > 0.0001 else { return nil }
        let s = height / b.extents.y
        e.scale *= s
        e.position = SIMD3(-b.center.x * s, -b.min.y * s, -b.center.z * s)
        holder.name = "real:" + name
        return holder
    }

    private func card(_ name: String) -> (mat: PhysicallyBasedMaterial, aspect: Float)? {
        if let c = cards[name] { return c }
        let url = folder.appendingPathComponent(name + ".png")
        guard let img = UIImage(contentsOfFile: url.path), let cg = img.cgImage,
              let tex = try? TextureResource.generate(from: cg, options: .init(semantic: .color)) else { return nil }
        // the see-through mask is a separate black-and-white image: RealityKit reads opacity from the red channel
        let maskURL = folder.appendingPathComponent(name + "_a.png")
        guard let mimg = UIImage(contentsOfFile: maskURL.path)?.cgImage,
              let mask = try? TextureResource.generate(from: mimg, options: .init(semantic: .raw)) else { return nil }
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: .white, texture: .init(tex))
        m.blending = .transparent(opacity: .init(scale: 1, texture: .init(mask)))
        m.opacityThreshold = 0.5
        m.roughness = .init(floatLiteral: 0.95)
        m.faceCulling = .none
        let c = (m, Float(cg.width) / Float(cg.height))
        cards[name] = c
        return c
    }

    /// Trees as crossed photo cards: `list` holds [x, z, height, kind] in inches (kind 0 = pine, 1 = leafy).
    /// All cards that use the same tree picture are merged into one mesh, so 800 trees are only a handful of draws.
    /// The cards' normals point up, so every card is lit like foliage under the sky whichever way it faces.
    func trees(_ list: [[Double]], groundY: Float = -3.5) -> Entity {
        let root = Entity()
        root.name = "real-trees"
        struct Batch { var pos: [SIMD3<Float>] = []; var uv: [SIMD2<Float>] = []; var idx: [UInt32] = [] }
        var batches: [String: Batch] = [:]
        for (i, t) in list.enumerated() where t.count >= 4 {
            let names = t[3] < 0.5 ? RealModels.pines : RealModels.broadleaf
            let name = names[i % names.count]
            guard let c = card(name) else { continue }
            let h = Float(t[2]), w = h * c.aspect, x = Float(t[0]), z = Float(t[1])
            var b = batches[name] ?? Batch()
            let turn = Float(i % 7) * 0.45
            for k in 0..<3 {
                let a = turn + Float(k) * .pi / 3
                let dx = cos(a) * w / 2, dz = sin(a) * w / 2
                let base = UInt32(b.pos.count)
                b.pos += [SIMD3(x - dx, groundY, z - dz), SIMD3(x + dx, groundY, z + dz),
                          SIMD3(x + dx, groundY + h, z + dz), SIMD3(x - dx, groundY + h, z - dz)]
                b.uv += [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)]
                b.idx += [base, base + 1, base + 2, base, base + 2, base + 3]
            }
            batches[name] = b
        }
        for (name, b) in batches {
            guard let c = card(name), !b.pos.isEmpty else { continue }
            var d = MeshDescriptor(name: name)
            d.positions = MeshBuffers.Positions(b.pos)
            d.normals = MeshBuffers.Normals([SIMD3<Float>](repeating: SIMD3(0, 1, 0), count: b.pos.count))
            d.textureCoordinates = MeshBuffers.TextureCoordinates(b.uv)
            d.primitives = .triangles(b.idx)
            guard let mesh = try? MeshResource.generate(from: [d]) else { continue }
            root.addChild(ModelEntity(mesh: mesh, materials: [c.mat]))
        }
        return root
    }
}
