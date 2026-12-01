import Foundation

// Shapes of Model/manifest.json, written by tools/export_native.js from the approved 3D model.
struct Manifest: Decodable {
    struct Sub: Decodable { let m: Int; let s: Bool; let vc: Int; let ic: Int; let p: Int; let n: Int; let u: Int; let i: Int }
    struct Unit: Decodable { let subs: [Sub]; let bb: [Double] }
    struct Mat: Decodable { let k: String; let c: [Double]; let o: Double; let t: Bool; let d: Bool; let sh: Double; let tx: Int }
    struct PieceInfo: Decodable { let id: String; let name: String; let floor: String; let watts: Double; let kind: String; let x: Double; let z: Double; let fp: [[Double]]; let bb: [Double] }
    struct CatInfo: Decodable { let key: String; let name: String; let watts: Double; let kind: String; let fp: [[Double]]; let bb: [Double] }
    let units: [String: Unit]
    let pieces: [PieceInfo]
    let catalog: [CatInfo]
    let mats: [Mat]
    let texCount: Int
}

struct Rect: Equatable {
    var x0, z0, x1, z1: Double
    var w: Double { x1 - x0 }
    var d: Double { z1 - z0 }
    var cx: Double { (x0 + x1) / 2 }
    var cz: Double { (z0 + z1) / 2 }
    func overlaps(_ b: Rect, tol: Double = 0.5) -> Bool {
        x0 < b.x1 - tol && x1 > b.x0 + tol && z0 < b.z1 - tol && z1 > b.z0 + tol
    }
    func union(_ b: Rect) -> Rect { Rect(x0: min(x0, b.x0), z0: min(z0, b.z0), x1: max(x1, b.x1), z1: max(z1, b.z1)) }
}

/// Size and footprint of one 3D part, centred on itself.
struct ModelInfo {
    let key: String
    let name: String
    let watts: Double
    let kind: String
    /// Footprint rectangles relative to the piece's centre.
    let fp: [Rect]
    let minX, maxX, minY, maxY, minZ, maxZ: Double
    var w: Double { maxX - minX }
    var d: Double { maxZ - minZ }
    var h: Double { maxY }
}

struct CatalogGroup: Identifiable {
    let id: String
    let symbol: String
    let keys: [String]
}

final class Catalog {
    let manifest: Manifest
    private(set) var info: [String: ModelInfo] = [:]

    static let groups: [CatalogGroup] = [
        CatalogGroup(id: "Seating", symbol: "sofa.fill", keys: ["sofa3", "lsec", "love", "arm", "recliner", "ottoman", "beanbag", "chair", "officechair", "stool", "bench"]),
        CatalogGroup(id: "Tables & desks", symbol: "table.furniture.fill", keys: ["coffee", "side", "dining", "console", "desk", "standdesk", "barcart"]),
        CatalogGroup(id: "TV & tech", symbol: "tv.fill", keys: ["tvstand", "tvwall", "pc"]),
        CatalogGroup(id: "Beds", symbol: "bed.double.fill", keys: ["bedQ", "bedK", "bedCK", "night"]),
        CatalogGroup(id: "Storage", symbol: "cabinet.fill", keys: ["book", "bookS", "dresser", "wardrobe", "cabinet", "shelf", "wallshelf", "tote"]),
        CatalogGroup(id: "Plants", symbol: "leaf.fill", keys: ["monstera", "fiddle", "palm", "bird", "snake", "fern", "pothosP", "plantstand"]),
        CatalogGroup(id: "Grow, air & heat", symbol: "fan.fill", keys: ["tent2", "tent4", "purifier", "dehum", "heater"]),
        CatalogGroup(id: "Kitchen & bar", symbol: "refrigerator.fill", keys: ["minifridge", "wine", "barcart"]),
        CatalogGroup(id: "Decor & fun", symbol: "sparkles", keys: ["rug", "lamp", "mirror", "dartboard"]),
        CatalogGroup(id: "Custom", symbol: "cube.fill", keys: ["boxP"])
    ]

    init(manifest: Manifest) {
        self.manifest = manifest
        for p in manifest.pieces {
            info["p_" + p.id] = Catalog.make(key: "p_" + p.id, name: p.name, watts: p.watts, kind: p.kind, fp: p.fp, bb: p.bb)
        }
        for c in manifest.catalog {
            info["c_" + c.key] = Catalog.make(key: "c_" + c.key, name: c.name, watts: c.watts, kind: c.kind, fp: c.fp, bb: c.bb)
        }
    }

    static func load() throws -> Catalog {
        guard let url = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "Model") else {
            throw NSError(domain: "Chalet", code: 1, userInfo: [NSLocalizedDescriptionKey: "Model/manifest.json is missing from the app."])
        }
        let data = try Data(contentsOf: url)
        return Catalog(manifest: try JSONDecoder().decode(Manifest.self, from: data))
    }

    private static func make(key: String, name: String, watts: Double, kind: String, fp: [[Double]], bb: [Double]) -> ModelInfo {
        let rects = fp.compactMap { r -> Rect? in r.count == 4 ? Rect(x0: r[0], z0: r[1], x1: r[2], z1: r[3]) : nil }
        let b = bb.count == 6 ? bb : [-12, 0, -12, 12, 24, 12]
        return ModelInfo(key: key, name: name, watts: watts, kind: kind,
                         fp: rects.isEmpty ? [Rect(x0: b[0], z0: b[2], x1: b[3], z1: b[5])] : rects,
                         minX: b[0], maxX: b[3], minY: b[1], maxY: b[4], minZ: b[2], maxZ: b[5])
    }

    func catalogInfo(_ key: String) -> ModelInfo? { info["c_" + key] }

    /// The furnished layout Michael approved, as the starting point.
    func defaultPieces() -> [Piece] {
        manifest.pieces.map { p in
            Piece(id: p.id, model: "p_" + p.id, name: p.name, floor: Floor(rawValue: p.floor) ?? .main,
                  x: p.x, z: p.z, watts: p.watts, kind: p.kind, status: .own)
        }
    }
}
