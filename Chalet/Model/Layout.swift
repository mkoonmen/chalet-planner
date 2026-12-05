import Foundation

/// Everything is measured in inches, like the floor plan.
/// x runs from the sofa wall (0) to the stair side (210); z runs from the back wall (0) to the front wall (234).
enum Floor: String, Codable, CaseIterable, Identifiable {
    case main, loft
    var id: String { rawValue }
    var label: String { self == .main ? "Main floor" : "Loft" }
    var other: Floor { self == .main ? .loft : .main }
}

enum PieceStatus: String, Codable, CaseIterable, Identifiable {
    case own, toBuy, bought
    var id: String { rawValue }
    var label: String {
        switch self {
        case .own: return "I own it"
        case .toBuy: return "To buy"
        case .bought: return "Bought"
        }
    }
}

struct Piece: Codable, Identifiable, Equatable {
    var id: String
    /// Name of the 3D part in Model/manifest.json, e.g. "p_sofa" (your own piece) or "c_sofa3" (catalog look).
    var model: String
    var name: String
    var floor: Floor
    var x: Double
    var z: Double
    /// Degrees, clockwise when seen from above.
    var rot: Double = 0
    /// Stretch factors used when a piece is given a custom size.
    var sx: Double = 1
    var sy: Double = 1
    var sz: Double = 1
    /// How far it's raised off the floor, for things on the wall (inches; nil = where the model puts it).
    var lift: Double?
    var watts: Double = 0
    var kind: String = ""
    var price: Double?
    var link: String?
    var store: String?
    var status: PieceStatus = .own
    var note: String?
    /// True when it comes apart, flat-packs or bends (so it gets through doors whatever its size). Nil = guess from what it is.
    var flat: Bool?
    /// Ticked off on move-in day: it's in the apartment, in its spot.
    var placed: Bool?

    /// Rugs, wall-mounted things and the scale figure don't block the floor.
    var blocksFloor: Bool { kind != "rug" && kind != "wall" && kind != "scale" }
    /// Rugs and the scale figure never count as bumping into things.
    var ignoresBumps: Bool { kind == "rug" || kind == "scale" }

    var comesApart: Bool {
        if let flat { return flat }
        if kind == "plant" || kind == "rug" || kind == "wall" || kind == "scale" { return true }
        let n = name.lowercased()
        return ["bed", "table", "desk", "shelv", "tent", "lamp"].contains { n.contains($0) }
    }
}

enum OutletKind: String, Codable, CaseIterable, Identifiable {
    case outlet, gfci, data, cable, sw
    var id: String { rawValue }
    var label: String {
        switch self {
        case .outlet: return "Outlet"
        case .gfci: return "GFCI outlet"
        case .data: return "Phone / data jack"
        case .cable: return "TV / cable jack"
        case .sw: return "Light switch"
        }
    }
    var powered: Bool { self == .outlet || self == .gfci }
    var symbol: String {
        switch self {
        case .outlet, .gfci: return "poweroutlet.type.b.fill"
        case .data, .cable: return "cable.connector"
        case .sw: return "lightswitch.on.fill"
        }
    }
}

struct Outlet: Codable, Identifiable, Equatable {
    var id: String
    var floor: Floor
    var x: Double
    var z: Double
    /// Height of the outlet's center off the floor.
    var h: Double
    var kind: OutletKind
    var label: String
    /// True when the spot was read from a partial view in the photos.
    var guess: Bool = false
    /// Direction the wall faces (into the room).
    var nx: Double = 0
    var nz: Double = 1
}

struct Layout: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var pieces: [Piece]
    var outlets: [Outlet]
    var budget: Double?
    /// Compass direction the front window faces, in degrees (180 = south).
    var frontFaces: Double = 0
    var updated: Date = Date()
    /// Data version, used to upgrade layouts saved by older app versions. Optional so old files still load.
    var rev: Int?
    /// Clear width of the front door opening and of the stairs, once measured (defaults: 33″ and 30″).
    var doorWidth: Double?
    var stairWidth: Double?
    /// Fit-check items the user has said they're fine with (by issue id). They stay listed but don't count.
    var accepted: [String]?

    func piece(_ id: String) -> Piece? { pieces.first { $0.id == id } }
    func outlet(_ id: String) -> Outlet? { outlets.first { $0.id == id } }
}

enum Selection: Equatable {
    case piece(String)
    case outlet(String)

    var pieceID: String? { if case .piece(let id) = self { return id } else { return nil } }
    var outletID: String? { if case .outlet(let id) = self { return id } else { return nil } }
}

func newID(_ prefix: String = "a") -> String {
    prefix + String(UInt64(Date().timeIntervalSince1970 * 1000), radix: 36) + String(Int.random(in: 100...999), radix: 36)
}

/// 74.5 → 6′ 2½″
func feetInches(_ inches: Double) -> String {
    let v = max(0, inches)
    let rounded = (v * 2).rounded() / 2
    let ft = Int(rounded / 12)
    let rest = rounded - Double(ft) * 12
    let whole = Int(rest)
    let half = rest - Double(whole) >= 0.5
    let inch = "\(whole)\(half ? "½" : "")″"
    return ft > 0 ? "\(ft)′ \(inch)" : inch
}

func money(_ v: Double) -> String {
    let f = NumberFormatter()
    f.numberStyle = .currency
    f.currencyCode = "USD"
    f.maximumFractionDigits = v.rounded() == v ? 0 : 2
    return f.string(from: NSNumber(value: v)) ?? "$\(Int(v))"
}
