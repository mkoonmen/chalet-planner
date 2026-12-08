import Foundation
#if canImport(simd)
import simd
#endif

/// "Rearrange": a new, designed arrangement of one floor at the press of a button.
///
/// It doesn't try random spots. It builds whole layouts the way you'd set up each room, then fit-checks them:
/// - Living room: the sofa against a wall (or backing onto the dining area as a divider), the TV straight across
///   from it at a sensible viewing distance, the coffee table in front of the sofa with the rug centered under it,
///   the shoe cabinet by the door, plants in free corners and beside the sofa.
/// - Dining: the table with its chairs, the long way or turned (three chairs a side).
/// - Loft: the bed's headboard against a wall, the TV-free walls for the desk (its chair comes with it),
///   nightstands beside the bed, plants in corners.
/// Designs with overlaps or anything unsafe (heater, door swing, stairs, low ceiling) are dropped; the rest are
/// ranked by the fit check and each press shows a different one, never the arrangement you're looking at.
/// Wall-hung pieces, the kitchen and the closets stay as they are.
enum Rearranger {
    struct Result {
        let layout: Layout; let moved: Int; let report: FitReport; var design: String = ""
        /// Problems on this floor before the press (so the note can say what got better).
        var before: Int = 0
        var choices: Int? = nil
    }
    static func overlapping(_ l: Layout, floor: Floor, rules: Rules) -> [String] {
        l.pieces.filter { $0.floor == floor && !rules.clashes($0, in: l).isEmpty }.map(\.id)
    }
    static func designFaults(_ l: Layout, floor: Floor, rules: Rules) -> [String] { [] }

    typealias V = SIMD2<Double>

    /// A small seeded random generator (kept for callers that want repeatable variety).
    struct Rand {
        var s: UInt64
        mutating func next() -> Double {
            s &+= 0x9E37_79B9_7F4A_7C15
            var z = s
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
        }
        mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
    }

    /// 0 = toward x = 0 (the sofa wall / loft end wall), 1 = toward +x (stairs / closet side), 2 = toward the back, 3 = toward the front.
    static let dirs: [V] = [V(-1, 0), V(1, 0), V(0, -1), V(0, 1)]

    /// World direction of a local vector for a piece turned `rot` degrees (same turn as `Rules.rects`).
    static func world(_ v: V, rot: Double) -> V {
        let a = rot * .pi / 180, c = cos(a), s = sin(a)
        return V(v.x * c - v.y * s, v.x * s + v.y * c)
    }

    /// Which side of a piece is its back (local vector), judged from where it stands: the side right up against a wall or a built-in.
    static func back(of p: Piece, in l: Layout, rules: Rules) -> V? {
        let walls = Set(Plan.sideNames(p.floor) + Plan.fixed(p.floor).map(\.name))
        let gaps = rules.clearances(p, in: l)
        guard let g = gaps.filter({ $0.dist < 3 && walls.contains($0.name) }).min(by: { $0.dist < $1.dist }) else { return nil }
        let local = world(dirs[g.dir], rot: -p.rot)
        return V(local.x.rounded(), local.y.rounded())
    }

    /// Which side of each of Michael's own pieces is its back, as modeled (it doesn't change when the piece is moved).
    static let ownBacks: [String: V] = [
        "p_bar": V(0, -1), "p_corner": V(1, 0), "p_tent": V(-1, 0), "p_pantry": V(-1, 0), "p_greenwall": V(-1, 0),
        "p_tv": V(1, 0), "p_shoe": V(1, 0), "p_sofa": V(-1, 0), "p_bed": V(0, -1), "p_desk": V(0, 1), "p_swivel": V(-1, 0)
    ]

    /// A piece's back side (local): known for the move-in pieces; for a sectional, the side all its parts line up on;
    /// for catalog pieces, −z (they're all built facing +z).
    static func backSide(_ p: Piece, rules: Rules) -> V {
        if let b = ownBacks[p.model] { return b }
        if let inf = rules.info(p), inf.fp.count > 1 {
            let x0 = inf.fp.map(\.x0).min()!, x1 = inf.fp.map(\.x1).max()!, z0 = inf.fp.map(\.z0).min()!, z1 = inf.fp.map(\.z1).max()!
            if inf.fp.allSatisfy({ abs($0.x0 - x0) < 0.5 }) { return V(-1, 0) }
            if inf.fp.allSatisfy({ abs($0.x1 - x1) < 0.5 }) { return V(1, 0) }
            if inf.fp.allSatisfy({ abs($0.z1 - z1) < 0.5 }) { return V(0, 1) }
            if inf.fp.allSatisfy({ abs($0.z0 - z0) < 0.5 }) { return V(0, -1) }
        }
        return V(0, -1)
    }

    // MARK: - choosing

    /// Builds every design for the floor, drops the ones that don't fit, and returns one that differs from `l`.
    static func rearrange(_ l: Layout, floor: Floor, rules: Rules, seed: UInt64, attempts: Int = 10, budget: TimeInterval = 2.5) -> Result? {
        let designs = floor == .main ? mainDesigns(l, rules: rules) : loftDesigns(l, rules: rules)
        struct Scored { let score: Double; let layout: Layout; let report: FitReport; let name: String; let clean: Bool }
        var all: [Scored] = []
        let start = Date()
        for (name, cand) in designs {
            if Date().timeIntervalSince(start) > budget * 2 && !all.isEmpty { break }
            if displacement(l, cand, floor: floor) < 3 { continue }      // that's the layout you already have
            let rep = FitCheck.run(cand, rules: rules, floors: [floor])
            // overlaps among the pieces this design moved (one that was already there and wasn't touched doesn't count)
            let clashes = cand.pieces.filter { q in q.floor == floor && l.piece(q.id) != q && !rules.clashes(q, in: cand).isEmpty }.count
            let unsafe = rep.issues.filter { ["heat", "door", "landing", "head"].contains(Fixer.kind($0.id)) && $0.level == .problem }.count
            all.append(Scored(score: rep.cost + Double(clashes) * 2000 + Double(unsafe) * 400, layout: cand, report: rep, name: name,
                              clean: clashes == 0 && unsafe == 0))
        }
        // one entry per distinct result (two designs can land the same)
        var seen: [Layout] = []
        let ranked = all.sorted { $0.score < $1.score }.filter { s in
            if seen.contains(where: { displacement($0, s.layout, floor: floor) < 3 }) { return false }
            seen.append(s.layout)
            return true
        }
        // tidy the best designs with the one-tap fixer (only this floor moves; issues you've accepted are left alone)
        let skip = Set(l.accepted ?? [])
        var polished: [Scored] = []
        var tidied = 0
        let polishStart = Date()
        for s in ranked {
            guard s.clean, tidied < 3, Date().timeIntervalSince(polishStart) < 2.5 else { polished.append(s); continue }
            tidied += 1
            var fixed = Fixer.fixAll(s.layout, rules: rules, limit: 4, skip: skip).layout
            for i in fixed.pieces.indices where fixed.pieces[i].floor != floor { fixed.pieces[i] = s.layout.pieces[i] }
            let rep = FitCheck.run(fixed, rules: rules, floors: [floor])
            let newClash = fixed.pieces.contains { q in q.floor == floor && l.piece(q.id) != q && !rules.clashes(q, in: fixed).isEmpty }
            if !newClash && rep.problems <= s.report.problems && rep.cost <= s.report.cost && displacement(l, fixed, floor: floor) >= 3 {
                polished.append(Scored(score: rep.cost, layout: fixed, report: rep, name: s.name, clean: true))
            } else {
                polished.append(s)
            }
        }
        // never worse than what you have: designs with no more issues than now (or the fewest any design manages), fewest first
        let nowProblems = FitCheck.run(l, rules: rules, floors: [floor]).problems
        let candidates = polished.filter(\.clean).sorted { ($0.report.problems, $0.score) < ($1.report.problems, $1.score) }
        // the designs with the fewest issues; one with more issues than you have now only when there's nothing as good
        let fewest = candidates.first?.report.problems ?? 0
        let clean = candidates.filter { $0.report.problems == fewest || $0.report.problems <= min(fewest, nowProblems) }
        _ = nowProblems
        // a real change each press: the big pieces move (not just the table turning), when there's a design like that
        let big = clean.filter { displacement(l, $0.layout, floor: floor) >= 12 }
        let fallback = candidates.isEmpty ? Array(polished.sorted { ($0.report.problems, $0.score) < ($1.report.problems, $1.score) }.prefix(1)) : Array(candidates.prefix(1))
        let pool = clean.isEmpty ? fallback : Array((big.isEmpty ? clean : big).prefix(6))
        guard !pool.isEmpty else { return nil }
        let pick = pool[Int((seed / 7) % UInt64(pool.count))]
        let moved = zip(l.pieces, pick.layout.pieces).filter { $0.0.floor == floor && ($0.0.x != $0.1.x || $0.0.z != $0.1.z || $0.0.rot != $0.1.rot) }.count
        return Result(layout: pick.layout, moved: moved, report: pick.report, design: pick.name,
                      before: FitCheck.run(l, rules: rules, floors: [floor]).problems)
    }

    /// How many pieces on this floor overlap something.
    static func clashCount(_ l: Layout, floor: Floor, rules: Rules) -> Int {
        l.pieces.filter { $0.floor == floor && !rules.clashes($0, in: l).isEmpty }.count
    }

    /// Average distance the floor's pieces moved, in inches.
    static func displacement(_ a: Layout, _ b: Layout, floor: Floor) -> Double {
        var total = 0.0, n = 0
        for p in a.pieces where p.floor == floor && p.blocksFloor {
            guard let q = b.piece(p.id) else { continue }
            total += hypot(p.x - q.x, p.z - q.z) + (abs(p.rot - q.rot).truncatingRemainder(dividingBy: 360) > 1 ? 18 : 0)
            n += 1
        }
        return n == 0 ? 0 : total / Double(n)
    }

    // MARK: - building

    /// Places pieces one group at a time against what's already there.
    private struct Builder {
        let rules: Rules
        let start: Layout
        var cur: Layout
        let backs: [String: V]
        let followerOf: [String: String]
        let rooms: [String: String]
        /// Floor kept clear by every design: the landing inside the front door, at the foot of the stairs.
        let keepOut: [Rect]

        init(_ l: Layout, floor: Floor, rules: Rules, movers: Set<String>) {
            self.rules = rules
            start = l
            var fo: [String: String] = [:]
            for p in l.pieces where p.floor == floor && Rules.isTop(p) { for f in rules.followers(of: p, in: l) { fo[f] = p.id } }
            followerOf = fo
            var bk: [String: V] = [:], rm: [String: String] = [:]
            for p in l.pieces where p.floor == floor {
                rm[p.id] = rules.room(p)
                bk[p.id] = Rearranger.backSide(p, rules: rules)
            }
            backs = bk
            rooms = rm
            keepOut = floor == .main ? [Rect(x0: 160, z0: 205.5, x1: 210, z1: 234)] : []
            var c = l
            let all = movers.union(fo.filter { movers.contains($0.value) }.map(\.key))
            c.pieces.removeAll { all.contains($0.id) }
            cur = c
        }

        func piece(_ id: String) -> Piece? { start.piece(id) }
        func riders(_ lead: Piece) -> [Piece] { start.pieces.filter { followerOf[$0.id] == lead.id } }
        func hasBack(_ p: Piece) -> Bool { p.kind != "plant" && !Rules.isSeat(p) && !Rules.isTop(p) && !p.name.lowercased().contains("coffee") }

        /// The turn that puts the piece's back toward side `d`.
        func turned(_ p: Piece, backToward d: Int) -> Double {
            let b = backs[p.id] ?? V(0, -1)
            for r in [0.0, 90, 180, 270] where simd_length(Rearranger.world(b, rot: r) - dirs[d]) < 0.1 { return r }
            return p.rot
        }

        /// The piece and its tucked-in chairs, moved together so the piece ends up as `to`.
        func carry(_ lead: Piece, to: Piece) -> [Piece] {
            let dRot = to.rot - lead.rot
            return [to] + riders(lead).map { f in
                var q = f
                let off = Rearranger.world(V(f.x - lead.x, f.z - lead.z), rot: dRot)
                q.x = to.x + off.x
                q.z = to.z + off.y
                q.rot = (f.rot + dRot + 720).truncatingRemainder(dividingBy: 360)
                return q
            }
        }

        func fits(_ group: [Piece]) -> Bool {
            let ids = Set(group.map(\.id))
            var l = cur
            l.pieces.removeAll { ids.contains($0.id) }
            return group.allSatisfy { q in
                rules.clashes(q, in: l).isEmpty && rules.room(q) == rooms[q.id]
                    && (start.piece(q.id).map { $0 == q } ?? false || !keepOut.contains { k in rules.rects(q).contains { $0.overlaps(k) } })
            }
        }

        mutating func commit(_ group: [Piece]) {
            let ids = Set(group.map(\.id))
            cur.pieces.removeAll { ids.contains($0.id) }
            cur.pieces.append(contentsOf: group)
        }

        /// Back against side `d` with the back edge on `edge` and the middle at `along`; eased off the wall (up to `off`)
        /// and along it (up to `slide`) until it fits. Commits and returns the piece where it landed.
        @discardableResult
        mutating func wall(_ p: Piece, side d: Int, edge: Double, along: Double, slide: Double = 24, off: Double = 8) -> Piece? {
            var q = p
            q.rot = turned(p, backToward: d)
            let h = rules.hull(q)
            var steps: [Double] = [0]
            var s = 2.0
            while s <= slide { steps += [s, -s]; s += 2 }
            for o in stride(from: 0.0, through: off, by: 1) {
                for st in steps {
                    var t = q
                    if d < 2 {
                        t.z += along + st - h.cz
                        t.x += (d == 0 ? edge - h.x0 + o : edge - h.x1 - o)
                    } else {
                        t.x += along + st - h.cx
                        t.z += (d == 2 ? edge - h.z0 + o : edge - h.z1 - o)
                    }
                    let g = carry(p, to: t)
                    if fits(g) { commit(g); return t }
                }
            }
            return nil
        }

        /// Free-standing: as close to (x, z) as it fits, within `reach`. Commits and returns it.
        @discardableResult
        mutating func near(_ p: Piece, x: Double, z: Double, rot: Double? = nil, reach: Double = 30) -> Piece? {
            var q = p
            if let rot { q.rot = rot }
            let h = rules.hull(q)
            for r in stride(from: 0.0, through: reach, by: 3) {
                let n = r == 0 ? 1 : 16
                for k in 0..<n {
                    let a = Double(k) / Double(n) * 2 * .pi
                    var t = q
                    t.x += x - h.cx + cos(a) * r
                    t.z += z - h.cz + sin(a) * r
                    let g = carry(p, to: t)
                    if fits(g) { commit(g); return t }
                }
            }
            return nil
        }

        /// Puts back anything the design didn't place: where it was if that's still free, else the nearest free spot.
        /// Then anything else on the floor that bumps into something (say, a cabinet pushed against the heater) is eased
        /// to the nearest free spot in its room.
        mutating func settleRest(_ ids: [String], floor: Floor) {
            for id in ids where cur.piece(id) == nil {
                guard let p = piece(id) else { continue }
                let h = rules.hull(p)
                if near(p, x: h.cx, z: h.cz, reach: 60) == nil { commit(carry(p, to: p)) }
            }
            for p in cur.pieces where p.floor == floor && p.blocksFloor && followerOf[p.id] == nil && !rules.clashes(p, in: cur).isEmpty {
                guard let orig = piece(p.id), orig == p else { continue }
                let h = rules.hull(p)
                near(orig, x: h.cx, z: h.cz, reach: 30)
            }
        }

        /// Where a piece's footprint ends along a direction, measured across the parts that sit on its middle line.
        func seatFront(_ p: Piece, facing f: V) -> Double {
            let h = rules.hull(p)
            let parts = rules.rects(p).filter { r in abs(f.x) > 0.5 ? (r.z0 <= h.cz && r.z1 >= h.cz) : (r.x0 <= h.cx && r.x1 >= h.cx) }
            let rs = parts.isEmpty ? [h] : parts
            if f.x > 0.5 { return rs.map(\.x1).max()! }
            if f.x < -0.5 { return rs.map(\.x0).min()! }
            if f.y > 0.5 { return rs.map(\.z1).max()! }
            return rs.map(\.z0).min()!
        }
    }

    // MARK: - main floor

    private struct LivingScheme { let name: String; let sofaSide: Int; let sofaAlong: Double; let tvFirst: Bool; let tvAlong: Double }

    /// The living room is the open floor from the dining edge (z 104.5) to the front wall, between the end wall and the stairs (x 178).
    /// The end wall and the front wall have baseboard heaters, so furniture lines up 6″ off them (FitCheck.Places.heaterGap).
    private static let LX0 = 8.8, LX1 = 178.0, LZ0 = 104.5, LZ1 = 225.0

    private static func edge(_ side: Int) -> Double { [LX0, LX1, LZ0, LZ1][side] }
    private static func opposite(_ side: Int) -> Int { [1, 0, 3, 2][side] }

    private static let livingSchemes: [LivingScheme] = [
        LivingScheme(name: "Sofa on the end wall, TV on the stairs side", sofaSide: 0, sofaAlong: 158, tvFirst: false, tvAlong: 0),
        LivingScheme(name: "Sofa on the end wall toward the window, TV on the stairs side", sofaSide: 0, sofaAlong: 182, tvFirst: false, tvAlong: 0),
        LivingScheme(name: "Sofa against the stairs, TV on the end wall", sofaSide: 1, sofaAlong: 155, tvFirst: false, tvAlong: 0),
        LivingScheme(name: "Sofa as a divider facing the window, TV under the window", sofaSide: 2, sofaAlong: 62, tvFirst: false, tvAlong: 0),
        LivingScheme(name: "Sofa as a divider in the middle, TV under the window", sofaSide: 2, sofaAlong: 85, tvFirst: false, tvAlong: 0),
        LivingScheme(name: "Sofa under the window, TV on the kitchen wall", sofaSide: 3, sofaAlong: 120, tvFirst: true, tvAlong: 150)
    ]

    private static func mainDesigns(_ l: Layout, rules: Rules) -> [(String, Layout)] {
        let living = l.pieces.filter { $0.floor == .main && $0.kind != "wall" && $0.kind != "scale" && rules.room($0) == "living" }
        let table = l.pieces.first { $0.floor == .main && Rules.isTop($0) && rules.room($0) == "dining" && !rules.followers(of: $0, in: l).isEmpty }
        let movers = Set(living.map(\.id) + (table.map { [$0.id] } ?? []))
        var out: [(String, Layout)] = []
        let tableWays = diningWays(l, rules: rules, table: table)
        for s in livingSchemes {
            for (tName, tSpots) in tableWays {
                var b = Builder(l, floor: .main, rules: rules, movers: movers)
                // the dining set first (its spots are worked out ahead of time)
                if let t = table {
                    if let spots = tSpots, let lead = spots.first(where: { $0.id == t.id }) {
                        if b.fits(spots) { b.commit(spots) } else { b.near(t, x: b.rules.hull(lead).cx, z: b.rules.hull(lead).cz, rot: lead.rot, reach: 18) }
                    } else {
                        b.commit(b.carry(t, to: t))
                    }
                }
                guard livingRoom(&b, scheme: s, pieces: living) else { continue }
                b.settleRest(Array(movers), floor: .main)
                out.append(("\(s.name)\(tName.isEmpty ? "" : " · \(tName)")", b.cur.inOrder(of: l)))
            }
        }
        return out
    }

    /// The table both ways: as it is, and turned (three chairs a side) or back the long way.
    private static func diningWays(_ l: Layout, rules: Rules, table: Piece?) -> [(String, [Piece]?)] {
        guard let t = table else { return [("", nil)] }
        let ids = [t.id] + rules.followers(of: t, in: l)
        let turned = LayoutIdea.turnTable
        let isTurned = turned.matches(l)
        var ways: [(String, [Piece]?)] = [("", nil)]
        if isTurned {
            // back to the long way, as in the move-in plan
            let defaults = rules.catalog.defaultPieces()
            let spots = ids.compactMap { id -> Piece? in
                guard var p = l.piece(id), let d = defaults.first(where: { $0.id == id }) else { return nil }
                p.x = d.x; p.z = d.z; p.rot = d.rot
                return p
            }
            if spots.count == ids.count { ways.append(("table the long way", spots)) }
        } else if ids.allSatisfy({ id in turned.spots.contains { $0.id == id } }) {
            let a = turned.applied(to: l)
            ways.append(("table turned", ids.compactMap { a.piece($0) }))
        }
        return ways
    }

    /// Lays out the living room around the sofa and TV. False when this scheme doesn't work with these pieces.
    private static func livingRoom(_ b: inout Builder, scheme s: LivingScheme, pieces: [Piece]) -> Bool {
        let rules = b.rules
        let sofas = pieces.filter { FitCheck.isViewSeat($0) && !Rules.isSeat($0) && !$0.name.lowercased().contains("arm") }
        let sofa = sofas.max { rules.hull($0).w * rules.hull($0).d < rules.hull($1).w * rules.hull($1).d }
        let tv = pieces.first { FitCheck.isTV($0) }
        let coffee = pieces.first { $0.name.lowercased().contains("coffee") }
        let rug = pieces.first { $0.kind == "rug" }
        let entry = pieces.filter { p in ["shoe", "boot", "coat", "entry"].contains { p.name.lowercased().contains($0) } }
        let plants = pieces.filter { $0.kind == "plant" }
        let used = Set([sofa?.id, tv?.id, coffee?.id, rug?.id].compactMap { $0 } + entry.map(\.id) + plants.map(\.id))
        guard let sofa else { return false }
        let tvSide = opposite(s.sofaSide)
        let facing = -dirs[s.sofaSide]

        // sofa and TV straight across from each other
        var placedSofa: Piece?, placedTV: Piece?
        if s.tvFirst, let tv {
            placedTV = b.wall(tv, side: tvSide, edge: edge(tvSide), along: s.tvAlong, slide: 20)
            guard let t = placedTV else { return false }
            let c = s.sofaSide < 2 ? rules.hull(t).cz : rules.hull(t).cx
            placedSofa = b.wall(sofa, side: s.sofaSide, edge: edge(s.sofaSide), along: c, slide: 40, off: 10)
        } else {
            placedSofa = b.wall(sofa, side: s.sofaSide, edge: edge(s.sofaSide), along: s.sofaAlong, slide: 30, off: 10)
            if let tv, let ps = placedSofa {
                let c = s.sofaSide < 2 ? rules.hull(ps).cz : rules.hull(ps).cx
                placedTV = b.wall(tv, side: tvSide, edge: edge(tvSide), along: c, slide: 30, off: 6)
                if placedTV == nil { return false }
            }
        }
        guard let ps = placedSofa else { return false }
        let sh = rules.hull(ps)
        // a sensible viewing distance: at least 4 ft from the front of the sofa to the TV
        if let t = placedTV {
            let th = rules.hull(t)
            let gap = s.sofaSide < 2 ? max(th.x0 - sh.x1, sh.x0 - th.x1) : max(th.z0 - sh.z1, sh.z0 - th.z1)
            if gap < 40 { return false }
        }
        // coffee table in front of the seat, rug centered under it
        let front = b.seatFront(ps, facing: facing)
        let mid = s.sofaSide < 2 ? sh.cz : sh.cx
        var centre = V(0, 0)
        if let c = coffee {
            let d = s.sofaSide < 2 ? rules.hull(c).w : rules.hull(c).d
            let along = front + (s.sofaSide == 0 || s.sofaSide == 2 ? 1 : -1) * (16 + d / 2)
            centre = s.sofaSide < 2 ? V(along, mid) : V(mid, along)
            guard let pc = b.near(c, x: centre.x, z: centre.y, rot: nil, reach: 10) else { return false }
            let h = rules.hull(pc)
            centre = V(h.cx, h.cz)
        } else {
            let along = front + (s.sofaSide == 0 || s.sofaSide == 2 ? 1 : -1) * 30
            centre = s.sofaSide < 2 ? V(along, mid) : V(mid, along)
        }
        if let r = rug {
            // long side along the sofa
            var q = r
            let lengthAlongX = s.sofaSide >= 2
            for rot in [0.0, 90] {
                q.rot = rot
                let h = rules.hull(q)
                if (h.w >= h.d) == lengthAlongX { break }
            }
            let h = rules.hull(q)
            q.x += centre.x - h.cx
            q.z += centre.y - h.cz
            b.commit([q])
        }
        // shoe cabinet and the like by the door (stairs side, nearest the door, else the front wall by the door)
        for e in entry {
            // by the door: the stairs side, then the front wall beside the door, then the end of the dining edge, then anywhere along a wall
            // (front wall beside the door first: on the stairs side it narrows the way in)
            let tries: [(Int, Double, Double, Double)] = [(3, LZ1, 150, 14), (1, LX1, 125, 20), (3, LZ1, 30, 30), (0, LX0, 200, 40)]
            if !tries.contains(where: { b.wall(e, side: $0.0, edge: $0.1, along: $0.2, slide: $0.3, off: 2) != nil }) {
                let h = rules.hull(e)
                b.near(e, x: h.cx, z: h.cz, reach: 48)
            }
        }
        // plants: beside the sofa's ends and the TV's ends, then the room's corners
        let sl = s.sofaSide < 2 ? sh.d : sh.w
        var spots: [V] = []
        let backLine = s.sofaSide < 2 ? sh.cx : sh.cz
        for sgn in [-1.0, 1.0] {
            let a = mid + sgn * (sl / 2 + 10)
            spots.append(s.sofaSide < 2 ? V(backLine, a) : V(a, backLine))
        }
        if let t = placedTV {
            let th = rules.hull(t)
            let tl = s.sofaSide < 2 ? th.d : th.w, tm = s.sofaSide < 2 ? th.cz : th.cx, tb = s.sofaSide < 2 ? th.cx : th.cz
            for sgn in [-1.0, 1.0] { let a = tm + sgn * (tl / 2 + 10); spots.append(s.sofaSide < 2 ? V(tb, a) : V(a, tb)) }
        }
        spots += [V(LX0 + 10, LZ1 - 10), V(100, LZ1 - 10), V(LX0 + 10, LZ0 + 10), V(LX1 - 10, LZ0 + 10)]
        var taken: [V] = []
        for p in plants {
            var done = false
            // never in the way in from the front door
            for sp in spots where !taken.contains(where: { simd_length($0 - sp) < 14 }) && !(sp.x > 125 && sp.y > 175) {
                if b.near(p, x: sp.x, z: sp.y, reach: 6) != nil { taken.append(sp); done = true; break }
            }
            if !done { let h = rules.hull(p); b.near(p, x: h.cx, z: h.cz, reach: 60) }
        }
        // everything else in the living room: against the nearest free wall if it stands against one, else near where it was
        for p in pieces where !used.contains(p.id) && b.cur.piece(p.id) == nil {
            let h = rules.hull(p)
            if b.hasBack(p) {
                let options = (0..<4).map { side -> (Int, Double) in
                    let dist = [h.x0 - LX0, LX1 - h.x1, h.z0 - LZ0, LZ1 - h.z1][side]
                    return (side, dist)
                }.sorted { $0.1 < $1.1 }
                var ok = false
                for (side, _) in options {
                    if b.wall(p, side: side, edge: edge(side), along: side < 2 ? h.cz : h.cx, slide: 60, off: 4) != nil { ok = true; break }
                }
                if !ok { b.near(p, x: h.cx, z: h.cz, reach: 60) }
            } else {
                b.near(p, x: h.cx, z: h.cz, reach: 60)
            }
        }
        return true
    }

    // MARK: - loft

    private struct BedScheme { let name: String; let side: Int; let edge: Double; let along: Double }
    // (not against the closet wall: the loft closet's sliding doors are on it)
    private static let bedSchemes: [BedScheme] = [
        BedScheme(name: "Bed against the back wall", side: 2, edge: 0, along: 63),
        BedScheme(name: "Bed against the back wall, off the heater", side: 2, edge: 0, along: 46),
        BedScheme(name: "Bed against the back wall, desk room by the end wall", side: 2, edge: 0, along: 66),
        BedScheme(name: "Bed on the end wall", side: 0, edge: 8.8, along: 60),
        BedScheme(name: "Bed on the end wall, toward the back", side: 0, edge: 8.8, along: 52)
    ]
    private struct DeskSpot { let name: String; let side: Int; let edge: Double; let along: Double }
    private static let deskSpots: [DeskSpot] = [
        DeskSpot(name: "desk at the rail", side: 3, edge: 132.5, along: 60),
        DeskSpot(name: "desk at the rail, left", side: 3, edge: 132.5, along: 36),
        DeskSpot(name: "desk at the rail by the stairs", side: 3, edge: 132.5, along: 108),
        DeskSpot(name: "desk on the end wall", side: 0, edge: 0, along: 100),
        DeskSpot(name: "desk on the back wall", side: 2, edge: 0, along: 100)
    ]

    private static func loftDesigns(_ l: Layout, rules: Rules) -> [(String, Layout)] {
        let room = l.pieces.filter { $0.floor == .loft && $0.kind != "wall" && $0.kind != "scale" && rules.room($0) == "bedroom" }
        let bed = room.filter { $0.name.lowercased().contains("bed") && !$0.name.lowercased().contains("side") }
            .max { rules.hull($0).w * rules.hull($0).d < rules.hull($1).w * rules.hull($1).d }
        let desk = room.first { Rules.isTop($0) && $0.name.lowercased().contains("desk") }
        let nights = room.filter { p in ["nightstand", "night stand", "bedside"].contains { p.name.lowercased().contains($0) } }
        let plants = room.filter { $0.kind == "plant" }
        let wallTVs = l.pieces.filter { $0.floor == .loft && $0.kind == "wall" && FitCheck.isTV($0) }
        guard let bed else { return [] }
        let movers = Set(room.map(\.id))
        var out: [(String, Layout)] = []
        for s in bedSchemes {
            for d in deskSpots where d.side != s.side {
                var b = Builder(l, floor: .loft, rules: rules, movers: movers)
                guard let pb = b.wall(bed, side: s.side, edge: s.edge, along: s.along, slide: 16, off: 3) else { continue }
                let bh = rules.hull(pb)
                // not with a wall-mounted TV hanging over the headboard
                if wallTVs.contains(where: { tv in
                    let th = rules.hull(tv)
                    return th.overlaps(Rect(x0: bh.x0 - 2, z0: bh.z0 - 2, x1: bh.x1 + 2, z1: bh.z1 + 2), tol: 0)
                }) { continue }
                // nightstands either side of the headboard
                let along = s.side < 2 ? bh.cz : bh.cx, len = s.side < 2 ? bh.d : bh.w
                for (i, n) in nights.enumerated() {
                    let sgn = i % 2 == 0 ? -1.0 : 1.0
                    let nl = s.side < 2 ? rules.hull(n).d : rules.hull(n).w
                    if b.wall(n, side: s.side, edge: s.edge, along: along + sgn * (len / 2 + nl / 2 + 1), slide: 4, off: 3) == nil {
                        let h = rules.hull(n)
                        b.near(n, x: h.cx, z: h.cz, reach: 40)
                    }
                }
                var name = s.name
                if let desk {
                    guard b.wall(desk, side: d.side, edge: d.edge, along: d.along, slide: 30, off: 3) != nil else { continue }
                    name += ", \(d.name)"
                }
                // plants in the corners
                let corners = [V(12, 10), V(115, 10), V(12, 122), V(120, 122), V(12, 66)]
                for p in plants {
                    var done = false
                    for c in corners where b.near(p, x: c.x, z: c.y, reach: 8) != nil { done = true; break }
                    if !done { let h = rules.hull(p); b.near(p, x: h.cx, z: h.cz, reach: 60) }
                }
                b.settleRest(Array(movers), floor: .loft)
                out.append((name, b.cur.inOrder(of: l)))
            }
        }
        return out
    }
}

private extension Layout {
    /// These pieces in the same order as `l` (so saved files and undo stay tidy); pieces missing here keep `l`'s copy.
    func inOrder(of l: Layout) -> Layout {
        var out = l
        for i in out.pieces.indices { if let q = piece(out.pieces[i].id) { out.pieces[i] = q } }
        return out
    }
}
