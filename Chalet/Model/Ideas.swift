import Foundation

/// Ready-made alternatives for the spots the fit check can't fix by sliding things a little.
/// Each one sets a few pieces to new spots; trying one makes a new layout, so the current one stays as it is.
struct LayoutIdea: Identifiable, Equatable {
    struct Spot: Equatable {
        let id: String; let x: Double; let z: Double; let rot: Double
        var lift: Double? = nil
    }
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let spots: [Spot]

    /// The layout with this idea applied. Pieces that were removed from the layout are skipped.
    func applied(to l: Layout) -> Layout {
        var out = l
        for s in spots {
            guard let i = out.pieces.firstIndex(where: { $0.id == s.id }) else { continue }
            out.pieces[i].x = s.x
            out.pieces[i].z = s.z
            out.pieces[i].rot = s.rot
            if let lift = s.lift { out.pieces[i].lift = lift }
        }
        return out
    }

    /// Whether the layout already looks like this.
    func matches(_ l: Layout) -> Bool {
        spots.allSatisfy { s in
            l.piece(s.id).map { abs($0.x - s.x) < 1 && abs($0.z - s.z) < 1 && abs($0.rot - s.rot) < 1 && (s.lift == nil || $0.lift == s.lift) } ?? true
        }
    }

    static let turnTable = LayoutIdea(
        id: "turn-table", title: "Turn the dining table",
        detail: "Runs the table front to back with three chairs on each side, so nobody's chair backs into the closet or the kitchen.",
        symbol: "rotate.right",
        spots: [
            Spot(id: "table", x: 74, z: 58, rot: 90),
            Spot(id: "chairN0", x: 86.92, z: 38, rot: 90), Spot(id: "chairN1", x: 86.92, z: 58, rot: 90), Spot(id: "chairN2", x: 86.92, z: 78, rot: 90),
            Spot(id: "chairS0", x: 60.6, z: 38, rot: 90), Spot(id: "chairS1", x: 60.6, z: 58, rot: 90), Spot(id: "chairS2", x: 60.6, z: 78, rot: 90)
        ])

    static let deskEndWall = LayoutIdea(
        id: "desk-end-wall", title: "Desk on the loft end wall",
        detail: "Moves the desk to the end wall beside the bed so the chair pulls out into open floor. The wall TV stays on its arm, raised 16″ to clear the monitor, and the plant goes in the corner by the bed.",
        symbol: "desktopcomputer",
        spots: [
            Spot(id: "desk", x: 12.5, z: 100, rot: 90), Spot(id: "deskchair", x: 27.3, z: 100, rot: 90),
            Spot(id: "swivel", x: 13.98, z: 115.5, rot: 0, lift: 16), Spot(id: "loftplant", x: 16, z: 8, rot: 0)
        ])

    static let both = LayoutIdea(
        id: "both", title: "Both: turned table and desk on the end wall",
        detail: "The two ideas together.", symbol: "sparkles",
        spots: turnTable.spots + deskEndWall.spots)

    static let all = [turnTable, deskEndWall, both]
}
