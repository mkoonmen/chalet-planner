import Foundation

/// The order to carry things in on move-in day, so nothing already placed blocks the way for the next piece:
/// the loft first (everything going up the stairs before the bottom of the stairs fills up), then the main floor
/// from the farthest corner back toward the front door. Within each, the biggest pieces go first.
enum MoveIn {
    struct Step: Identifiable, Equatable {
        var id: String { piece.id }
        let piece: Piece
        /// Walking distance in a straight line from the front door (or the top of the stairs), in inches.
        let distance: Double
        let entry: FitIssue?
    }

    static func order(_ l: Layout, rules: Rules, report: FitReport) -> [Step] {
        var steps: [Step] = []
        for p in l.pieces where p.kind != "scale" {
            let h = rules.hull(p)
            let from = p.floor == .loft ? Places.topOfStairs : Places.insideDoor
            let d = hypot(h.cx - from.x, h.cz - from.y) + (p.floor == .loft ? 1000 : 0)
            steps.append(Step(piece: p, distance: d, entry: report.issue("entry-\(p.id)")))
        }
        func area(_ p: Piece) -> Double { rules.rects(p).reduce(0) { $0 + $1.w * $1.d } }
        // wall art and plants last on each floor: they're easy to carry around everything else
        func late(_ p: Piece) -> Bool { p.kind == "wall" || p.kind == "plant" }
        return steps.sorted { a, b in
            if (a.piece.floor == .loft) != (b.piece.floor == .loft) { return a.piece.floor == .loft }
            if late(a.piece) != late(b.piece) { return !late(a.piece) }
            if abs(a.distance - b.distance) > 30 { return a.distance > b.distance }
            return area(a.piece) > area(b.piece)
        }
    }
}
