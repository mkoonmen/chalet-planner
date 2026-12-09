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
        /// Where it goes, as tape-measure readings off the walls.
        var tape: [Tape] = []
    }

    /// One tape-measure reading: how far the piece's nearest edge sits from a fixed part of the room.
    struct Tape: Equatable {
        let dist: Double
        let from: String
        /// True for the height of something on a wall (`dist` is the floor to its bottom edge).
        var up = false
        var text: String {
            if up { return "bottom edge \(feetInches(dist)) up" }
            return dist < 0.75 ? "against \(from)" : "\(feetInches(dist)) from \(from)"
        }
    }

    /// Where a piece goes on the day, read off the room itself and not off other furniture (which may not be in yet):
    /// one reading across the room and one along it, each taken from whichever wall, counter or stair side is nearer.
    /// Things on the wall also get how high their bottom edge sits.
    static func tape(_ p: Piece, rules: Rules) -> [Tape] {
        let A = rules.hull(p), B = Plan.bound(p.floor), names = Plan.sideNames(p.floor)
        var g: [(Double, String)] = [(A.x0 - B.x0, names[0]), (B.x1 - A.x1, names[1]), (A.z0 - B.z0, names[2]), (B.z1 - A.z1, names[3])]
        // (heaters and the wall AC sit on the walls: you'd hook the tape on the wall behind them)
        for fx in Plan.fixed(p.floor) where !fx.name.contains("heater") && !fx.name.contains("AC") {
            let o = fx.rect
            let zo = o.z0 < A.z1 - 0.5 && o.z1 > A.z0 + 0.5, xo = o.x0 < A.x1 - 0.5 && o.x1 > A.x0 + 0.5
            if zo && o.x1 <= A.x0 + 0.5 && A.x0 - o.x1 < g[0].0 { g[0] = (A.x0 - o.x1, fx.name) }
            if zo && o.x0 >= A.x1 - 0.5 && o.x0 - A.x1 < g[1].0 { g[1] = (o.x0 - A.x1, fx.name) }
            if xo && o.z1 <= A.z0 + 0.5 && A.z0 - o.z1 < g[2].0 { g[2] = (A.z0 - o.z1, fx.name) }
            if xo && o.z0 >= A.z1 - 0.5 && o.z0 - A.z1 < g[3].0 { g[3] = (o.z0 - A.z1, fx.name) }
        }
        let across = g[0].0 <= g[1].0 ? g[0] : g[1], along = g[2].0 <= g[3].0 ? g[2] : g[3]
        // the wall it stands against first, then how far along that wall
        var out = [across, along].sorted { $0.0 < $1.0 }.map { Tape(dist: max(0, ($0.0 * 2).rounded() / 2), from: $0.1) }
        if p.kind == "wall", let inf = rules.info(p) {
            out.append(Tape(dist: max(0, (((p.lift ?? 0) + inf.minY * p.sy) * 2).rounded() / 2), from: "the floor", up: true))
        }
        return out
    }

    static func tapeText(_ t: [Tape]) -> String {
        let s = t.map(\.text).joined(separator: " · ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    static func order(_ l: Layout, rules: Rules, report: FitReport) -> [Step] {
        var steps: [Step] = []
        for p in l.pieces where p.kind != "scale" {
            let h = rules.hull(p)
            let from = p.floor == .loft ? Places.topOfStairs : Places.insideDoor
            let d = hypot(h.cx - from.x, h.cz - from.y) + (p.floor == .loft ? 1000 : 0)
            steps.append(Step(piece: p, distance: d, entry: report.issue("entry-\(p.id)"), tape: tape(p, rules: rules)))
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
