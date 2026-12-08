import Foundation
#if canImport(simd)
import simd
#endif

/// "Rearrange": a new, designed arrangement of one floor at the press of a button.
///
/// It works from what each piece IS, not from where it happens to be standing, so it also straightens out a floor
/// that's been dragged into a mess:
/// - the dining table goes in the dining area and every dining chair is seated around it;
/// - the sofa goes against a wall (or backs onto the dining area as a divider) with the TV straight across from it,
///   the coffee table in front of the seat and the rug centered under it;
/// - a desk goes against a wall with its chair tucked in and room to pull it out; a bed gets its headboard on a wall
///   with nightstands beside it;
/// - cabinets, shelves and the like that are already against a wall stay exactly where they are; floating ones go
///   back to a wall; lamps, side tables and plants go beside the sofa, the TV, or in corners.
/// Every spot is checked while it's being built (no overlaps, a chair only under its own table, 6″ off the heaters,
/// clear of the door swing, the stair landing and the wall AC). The finished designs go through the fit check and
/// the one-tap fixer, and are ranked. Each press shows the next one; pressing Again walks through them in order.
/// Wall-hung pieces and the other floor are never touched. ChaletTests/ModelTests.swift runs this on thousands of
/// random layouts.
enum Rearranger {
    struct Result {
        let layout: Layout
        let moved: Int
        let report: FitReport
        var design: String = ""
        /// Problems on this floor before the press (so the note can say what got better).
        var before: Int = 0
        /// How many arrangements there are to step through, and which one this is (1-based).
        var choices: Int? = nil
        var index: Int = 1
        /// Names of pieces there was no room for anywhere on the floor (they're left where they were).
        var unplaced: [String] = []
    }

    typealias V = SIMD2<Double>

    /// 0 = toward x = 0 (the sofa wall / loft end wall), 1 = toward +x (stairs / closet side), 2 = toward the back, 3 = toward the front.
    static let dirs: [V] = [V(-1, 0), V(1, 0), V(0, -1), V(0, 1)]

    /// World direction of a local vector for a piece turned `rot` degrees (same turn as `Rules.rects`).
    static func world(_ v: V, rot: Double) -> V {
        let a = rot * .pi / 180, c = cos(a), s = sin(a)
        return V(v.x * c - v.y * s, v.x * s + v.y * c)
    }

    static func dirIndex(_ v: V) -> Int { abs(v.x) > abs(v.y) ? (v.x > 0 ? 1 : 0) : (v.y > 0 ? 3 : 2) }

    // MARK: - what each piece is

    enum Role { case sofa, accent, tv, coffee, rug, entry, plant, lamp, sideTable, diningTable, diningChair, desk, deskChair, bed, nightstand, storage, other }

    static func role(_ p: Piece) -> Role {
        if p.kind == "rug" { return .rug }
        if p.kind == "plant" { return .plant }
        let n = p.name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { n.contains($0) } }
        if has("nightstand", "night stand", "bedside") { return .nightstand }
        if FitCheck.isTV(p) { return .tv }
        if has("coffee") { return .coffee }
        if has("side table", "end table") { return .sideTable }
        if has("desk chair", "office chair", "gaming chair") { return .deskChair }
        if has("desk") { return .desk }
        if has("armchair", "recliner", "bean bag", "beanbag", "ottoman", "bench", "pouf") { return .accent }
        if has("sofa", "sectional", "couch", "loveseat") { return .sofa }
        if has("console", "sideboard", "credenza", "buffet") { return .storage }
        if has("bar cart", "plant stand") { return .other }
        if has("table") { return .diningTable }
        if has("chair", "stool") { return .diningChair }
        if has("lamp") { return .lamp }
        if has("shoe", "boot", "coat", "entry") { return .entry }
        if has("bed") { return .bed }
        if has("cabinet", "shelv", "shelf", "bookcase", "dresser", "wardrobe", "mirror", "fridge", "tent", "pantry", "green wall", "tote",
               "rack", "hutch", "chest", "armoire") { return .storage }
        return .other
    }

    /// Which side of each of Michael's own pieces is its back, as modeled (it doesn't change when the piece is moved).
    static let ownBacks: [String: V] = [
        "p_bar": V(0, -1), "p_corner": V(1, 0), "p_tent": V(-1, 0), "p_pantry": V(-1, 0), "p_greenwall": V(-1, 0),
        "p_tv": V(1, 0), "p_shoe": V(1, 0), "p_sofa": V(-1, 0), "p_bed": V(0, -1), "p_desk": V(0, 1), "p_swivel": V(-1, 0),
        "p_chairN0": V(0, -1), "p_chairN1": V(0, -1), "p_chairN2": V(0, -1),
        "p_chairS0": V(0, 1), "p_chairS1": V(0, 1), "p_chairS2": V(0, 1), "p_deskchair": V(0, -1)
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

    /// The way a piece faces right now (world).
    static func facing(_ p: Piece, rules: Rules) -> V { -world(backSide(p, rules: rules), rot: p.rot) }

    /// The turn that makes a piece face `dir` (world).
    static func turn(_ p: Piece, toFace dir: V, rules: Rules) -> Double {
        let f = -backSide(p, rules: rules)
        for r in [0.0, 90, 180, 270] where simd_length(world(f, rot: r) - dir) < 0.1 { return r }
        return p.rot
    }

    /// Clear distance behind a piece to the nearest wall, built-in or piece.
    static func backGap(_ p: Piece, in l: Layout, rules: Rules) -> Double {
        rules.clearances(p, in: l)[dirIndex(-facing(p, rules: rules))].dist
    }

    /// Clear distance behind a piece to the wall or built-in it backs onto (other furniture doesn't count).
    static func wallGap(_ p: Piece, rules: Rules) -> Double {
        rules.clearances(p, in: Layout(id: "", name: "", pieces: [p], outlets: []))[dirIndex(-facing(p, rules: rules))].dist
    }

    /// Whether any side of a piece is up against a wall or a built-in.
    static func nearWall(_ p: Piece, rules: Rules) -> Bool {
        (rules.clearances(p, in: Layout(id: "", name: "", pieces: [p], outlets: [])).map(\.dist).min() ?? 99) <= 6
    }

    static func area(_ p: Piece, _ rules: Rules) -> Double { let h = rules.hull(p); return h.w * h.d }

    static func movable(_ l: Layout, floor: Floor) -> [Piece] { l.pieces.filter { $0.floor == floor && $0.kind != "wall" && $0.kind != "scale" } }

    /// Whether a chair is properly seated at a table or desk: tucked a little way under an edge and facing it.
    static func isSeated(_ chair: Piece, at top: Piece, rules: Rules) -> Bool {
        let c = rules.hull(chair), t = rules.hull(top)
        let ow = min(c.x1, t.x1) - max(c.x0, t.x0), od = min(c.z1, t.z1) - max(c.z0, t.z0)
        guard ow > 0.5, od > 0.5, min(ow, od) <= Rules.tuckDepth else { return false }
        let f = facing(chair, rules: rules)
        let to = V(t.cx - c.cx, t.cz - c.cz)
        // faces the table across the edge it's tucked under
        return abs(f.x) > 0.5 ? (to.x * f.x > 0 && od >= min(c.d, t.d) * 0.6) : (to.y * f.y > 0 && ow >= min(c.w, t.w) * 0.6)
    }

    // MARK: - judging a layout (also used by the tests)

    /// Pieces on this floor that overlap a wall, a built-in or another piece (a chair shoved through a table counts).
    static func overlapping(_ l: Layout, floor: Floor, rules: Rules) -> [String] {
        l.pieces.filter { p in p.floor == floor && rules.clashes(p, in: l).contains { $0 != Places.heater } }.map(\.id)
    }

    /// What's wrong with a floor as an arrangement (empty = it reads as a proper room).
    static func designFaults(_ l: Layout, floor: Floor, rules: Rules) -> [String] {
        var out: [String] = []
        let ps = movable(l, floor: floor)
        func biggest(_ r: Role) -> Piece? { ps.filter { role($0) == r }.max { area($0, rules) < area($1, rules) } }
        let sofa = biggest(.sofa), tv = biggest(.tv), table = biggest(.diningTable), bed = biggest(.bed)
        if let sofa, let tv, floor == .main {
            let sh = rules.hull(sofa), th = rules.hull(tv)
            let to = V(sh.cx - th.cx, sh.cz - th.cz), d = max(1, simd_length(to))
            if simd_dot(facing(tv, rules: rules), to / d) < 0.8 { out.append("tv-not-facing-sofa") }
            if simd_dot(facing(sofa, rules: rules), -to / d) < 0.8 { out.append("sofa-not-facing-tv") }
            if rectGap(sh, th) < 36 { out.append("tv-too-close") }
            if let c = biggest(.coffee) {
                let ch = rules.hull(c)
                let a = simd_length(V(ch.cx - sh.cx, ch.cz - sh.cz)), b = simd_length(V(ch.cx - th.cx, ch.cz - th.cz))
                if a + b > d * 1.35 { out.append("coffee-not-between") }
            }
        }
        if let sofa, floor == .main {
            let sh = rules.hull(sofa), back = -facing(sofa, rules: rules)
            let divider = back.y < -0.5 && abs(sh.z0 - Zone.livingZ0) <= 24
            if wallGap(sofa, rules: rules) > 14 && !divider { out.append("sofa-floating") }
        }
        if let table, floor == .main {
            if rules.room(table) != "dining" { out.append("table-not-in-dining") }
            let chairs = ps.filter { role($0) == .diningChair }
            let seated = chairs.filter { isSeated($0, at: table, rules: rules) }.count
            if seated < min(chairs.count, seatCount(table, chairs: chairs, rules: rules)) { out.append("chairs-not-at-table") }
        }
        let desks = ps.filter { role($0) == .desk }, deskChairs = ps.filter { role($0) == .deskChair }
        for d in desks where wallGap(d, rules: rules) > 14 { out.append("desk-floating"); break }
        if !desks.isEmpty {
            let seated = deskChairs.filter { c in desks.contains { isSeated(c, at: $0, rules: rules) } }.count
            if seated < min(desks.count, deskChairs.count) { out.append("desk-chair-not-at-desk") }
        }
        if let bed, wallGap(bed, rules: rules) > 14 { out.append("bed-floating") }
        // the floor in front of a desk is for its chair
        for d in desks {
            let front = deskFront(d, rules: rules)
            let apron = deskFront(d, rules: rules, apron: true)
            if ps.contains(where: { q in q.id != d.id && q.blocksFloor && !(role(q) == .deskChair && isSeated(q, at: d, rules: rules))
                && rules.rects(q).contains { $0.overlaps(front) || (isSmall(q) && $0.overlaps(apron)) } }) {
                out.append("desk-blocked")
                break
            }
        }
        return out
    }

    /// The floor someone needs to sit down at a desk: a chair-wide strip, 26″ out from the middle of its front edge.
    /// `apron`: the whole front of the desk, 20″ out. Plants, lamps and side tables stay out of that too.
    static func deskFront(_ d: Piece, rules: Rules, apron: Bool = false) -> Rect {
        let f = facing(d, rules: rules), h = rules.hull(d), room = apron ? 20.0 : 26.0
        let half = apron ? max(10, (abs(f.x) > 0.5 ? h.d : h.w) / 2 - 1) : 10.0
        if abs(f.x) > 0.5 { return Rect(x0: f.x > 0 ? h.x1 : h.x0 - room, z0: h.cz - half, x1: f.x > 0 ? h.x1 + room : h.x0, z1: h.cz + half) }
        return Rect(x0: h.cx - half, z0: f.y > 0 ? h.z1 : h.z0 - room, x1: h.cx + half, z1: f.y > 0 ? h.z1 + room : h.z0)
    }

    /// Plants, lamps and side tables: the small things that get tucked beside the big ones.
    static func isSmall(_ p: Piece) -> Bool {
        if p.kind == "plant" { return true }
        switch role(p) { case .plant, .lamp, .sideTable: return true; default: return false }
    }

    /// Average distance the floor's pieces moved, in inches.
    static func displacement(_ a: Layout, _ b: Layout, floor: Floor) -> Double {
        var total = 0.0, n = 0
        for p in a.pieces where p.floor == floor && p.kind != "wall" && p.kind != "scale" {
            guard let q = b.piece(p.id) else { continue }
            total += hypot(p.x - q.x, p.z - q.z) + (abs(p.rot - q.rot).truncatingRemainder(dividingBy: 360) > 1 ? 18 : 0)
            n += 1
        }
        return n == 0 ? 0 : total / Double(n)
    }

    // MARK: - choosing

    /// The next arrangement for this floor: the best one if the floor isn't one of them yet, otherwise the one after
    /// the arrangement on screen (so pressing Again walks through them and comes back around).
    /// Nil only when there's nothing to arrange (fewer than two movable pieces) or no other arrangement fits.
    /// Set by the tests to see every design that was considered and how it scored.
    nonisolated(unsafe) static var trace: ((String) -> Void)?

    static func rearrange(_ l: Layout, floor: Floor, rules: Rules, seed: UInt64 = 0, budget: TimeInterval = 2.5) -> Result? {
        guard movable(l, floor: floor).count >= 2 else { return nil }
        let start = Date()
        let deadline = start.addingTimeInterval(budget * 0.7)
        let designs = floor == .main ? mainDesigns(l, rules: rules, deadline: deadline) : loftDesigns(l, rules: rules, deadline: deadline)
        struct Scored { var layout: Layout; var report: FitReport; let name: String; var clean: Bool; var faults: Int; var key: Double; let unplaced: [String]; let turned: Bool }
        let wasBad = Set(overlapping(l, floor: floor, rules: rules))
        let homes = rules.catalog.defaultPieces()
        func atHome(_ p: Piece?) -> Bool { p.map { q in homes.contains { $0.id == q.id && $0.floor == q.floor && abs($0.x - q.x) < 0.5 && abs($0.z - q.z) < 0.5 && $0.rot == q.rot } } ?? false }
        func score(_ d: Design, _ cand: Layout) -> Scored {
            let rep = FitCheck.run(cand, rules: rules, floors: [floor])
            // overlaps that this design made or left on a piece it moved (one that was there before and wasn't touched doesn't count)
            let bad = overlapping(cand, floor: floor, rules: rules).filter { id in !wasBad.contains(id) || l.piece(id) != cand.piece(id) }
            // unsafe spots it put something in (a piece back in its own move-in spot is as you approved it)
            let unsafe = rep.issues.filter { i in
                let q = cand.piece(i.pieceID ?? "")
                return ["heat", "door", "landing", "head"].contains(Fixer.kind(i.id)) && i.level == .problem && l.piece(i.pieceID ?? "") != q && !atHome(q)
            }.count
            let faults = designFaults(cand, floor: floor, rules: rules).count
            // a blocked way through the apartment is the worst kind of problem, so walkway problems count double
            let routes = rep.issues.filter { $0.level == .problem && Fixer.kind($0.id) == "route" }.count
            return Scored(layout: cand, report: rep, name: d.name, clean: bad.isEmpty && unsafe == 0, faults: faults,
                          key: Double(bad.count) * 5000 + Double(unsafe) * 1000 + Double(faults) * 400 + Double(d.unplaced.count) * 300
                              + Double(routes) * 150 + Double(rep.problems) * 100 + rep.cost,
                          unplaced: d.unplaced, turned: d.turned)
        }
        var all: [Scored] = []
        for d in designs {
            if all.contains(where: { displacement($0.layout, d.layout, floor: floor) < 1.5 }) { continue }   // two designs can land the same
            all.append(score(d, d.layout))
            if Date().timeIntervalSince(start) > budget && all.count >= 3 { break }
        }
        all.sort { $0.key < $1.key }
        // tidy the best few with the one-tap fixer: only what the design itself moved, only this floor, and never what you've accepted
        let skip = Set(l.accepted ?? [])
        // (not on a floor with more furniture than fits: there the fixer has nothing to work with, and it's slow finding that out)
        for i in all.indices.prefix(3) where all[i].clean && all[i].report.problems > 0 && all[i].unplaced.isEmpty && all[i].report.problems <= 8
            && Date().timeIntervalSince(start) < budget * 0.8 {
            let movedIDs = Set(all[i].layout.pieces.filter { p in p.floor == floor && p.kind != "wall" && l.piece(p.id) != p }.map(\.id))
            let fixed = Fixer.fixAll(all[i].layout, rules: rules, limit: 4, skip: skip, floors: [floor], only: movedIDs).layout
            let s = score(Design(name: all[i].name, layout: fixed, unplaced: all[i].unplaced, turned: all[i].turned), fixed)
            if s.clean && s.faults <= all[i].faults && s.key < all[i].key { all[i] = s }
        }
        all.sort { $0.key < $1.key }
        // what's worth showing: clean designs that come close to the best one (six at most, two at least when there are two)
        var pool = all.filter(\.clean)
        if pool.isEmpty { pool = Array(all.prefix(1)) }
        // (an arrangement that's far worse than the best one, say with the way to the kitchen blocked, isn't offered at all)
        // (500: the same room with the dining table turned comes within about 400 of the other way round whichever of the two
        // is on screen, so both stay on offer from either one; a sofa set across the walkways is 600 or more behind)
        if let best = pool.first?.key { pool = pool.filter { $0.key <= best + 500 } }
        // one of each: two with the same name are the same idea a few inches apart, and the better one is the one to show
        var named = Set<String>()
        pool = pool.filter { named.insert($0.name).inserted }
        pool = Array(pool.prefix(6))
        if let trace = Rearranger.trace {
            for s in all { trace("\(pool.contains { $0.name == s.name } ? "*" : " ") \(Int(s.key)) \(s.name) clean=\(s.clean) faults=\(designFaults(s.layout, floor: floor, rules: rules)) unplaced=\(s.unplaced) problems=\(s.report.issues.filter { $0.level == .problem }.map(\.id))") }
        }
        // two that ended up the same after tidying count once
        var distinct: [Scored] = []
        for s in pool where !distinct.contains(where: { displacement($0.layout, s.layout, floor: floor) < 3 }) { distinct.append(s) }
        guard !distinct.isEmpty else { return nil }
        // the order to step through them, the same whichever one is on screen (so "1 of 2" is always the same room):
        // the dining table the long way before turned, and within that the better arrangement first
        func scheme(_ s: Scored) -> String { s.name.components(separatedBy: " · table ").first ?? s.name }
        func tableTurned(_ s: Scored) -> Bool {
            guard let t = s.layout.pieces.filter({ $0.floor == floor && role($0) == .diningTable }).max(by: { area($0, rules) < area($1, rules) }) else { return false }
            let h = rules.hull(t)
            return h.d > h.w
        }
        var bestOf: [String: Double] = [:]
        for s in distinct { bestOf[scheme(s)] = min(bestOf[scheme(s)] ?? .infinity, s.key) }
        let order = distinct.sorted { a, b in
            let ta = tableTurned(a), tb = tableTurned(b)
            if ta != tb { return !ta }
            let ka = bestOf[scheme(a)] ?? a.key, kb = bestOf[scheme(b)] ?? b.key
            if abs(ka - kb) > 1 { return ka < kb }
            return a.name < b.name
        }
        // the one after what's on screen; starting out, the best one that keeps your dining table the way it's turned
        var pick = order.firstIndex { !$0.turned } ?? 0
        let gaps = order.map { displacement($0.layout, l, floor: floor) }
        if let cur = gaps.indices.min(by: { gaps[$0] < gaps[$1] }), gaps[cur] < 3 {
            // nothing else to show. (Unless something has no room at all: then that's the answer, not "this is the one that fits".)
            if order.count == 1 && order[0].unplaced.isEmpty { return nil }
            pick = (cur + 1) % order.count
        }
        let p = order[pick]
        let moved = zip(l.pieces, p.layout.pieces).filter { $0.0.floor == floor && $0.0 != $0.1 }.count
        return Result(layout: p.layout, moved: moved, report: p.report, design: p.name,
                      before: FitCheck.run(l, rules: rules, floors: [floor]).problems, choices: order.count, index: pick + 1,
                      unplaced: p.unplaced.compactMap { l.piece($0)?.name })
    }

    /// One finished arrangement of a floor.
    private struct Design { let name: String; let layout: Layout; let unplaced: [String]; var turned = false }

    // MARK: - building

    /// The open floor of each room, and the walls furniture can stand against (side, where the wall is, the stretch of it).
    enum Zone {
        static let livingZ0 = 104.5
        static let living = Rect(x0: 0, z0: 104.5, x1: 178, z1: 234)
        static let dining = Rect(x0: 27.5, z0: 0, x1: 124, z1: 104.5)
        static let bedroom = Rect(x0: 0, z0: 0, x1: 151, z1: 132.5)
        struct Wall { let side: Int; let edge: Double; let lo: Double; let hi: Double; let room: String }
        static let main: [Wall] = [
            Wall(side: 0, edge: 0, lo: 104.5, hi: 234, room: "living"), Wall(side: 3, edge: 234, lo: 0, hi: 172, room: "living"),
            Wall(side: 1, edge: 178, lo: 104.5, hi: 205.5, room: "living"), Wall(side: 2, edge: 104.5, lo: 124, hi: 178, room: "living"),
            // (the back wall starts 30″ clear of the closet's sliding doors)
            Wall(side: 2, edge: 0, lo: 58, hi: 124, room: "dining"), Wall(side: 0, edge: 0, lo: 71.5, hi: 104.5, room: "dining"),
            Wall(side: 1, edge: 124, lo: 0, hi: 25, room: "dining"),
            Wall(side: 0, edge: 0, lo: 0, hi: 68, room: "closet"), Wall(side: 2, edge: 0, lo: 0, hi: 26, room: "closet")
        ]
        static let loft: [Wall] = [
            Wall(side: 2, edge: 0, lo: 0, hi: 126.5, room: "bedroom"), Wall(side: 0, edge: 0, lo: 0, hi: 132.5, room: "bedroom"),
            Wall(side: 3, edge: 132.5, lo: 0, hi: 137, room: "bedroom"), Wall(side: 1, edge: 126.5, lo: 38, hi: 70, room: "bedroom"),
            Wall(side: 1, edge: 151, lo: 70, hi: 104, room: "bedroom")
        ]
    }

    /// How many chairs a table seats along its two long sides and its ends.
    static func seatCount(_ table: Piece, chairs: [Piece], rules: Rules) -> Int {
        guard let c = chairs.first, let inf = rules.info(c) else { return 0 }
        let h = rules.hull(table), cw = inf.w * c.sx + 2
        let perSide = max(1, Int((max(h.w, h.d) - 3) / cw))
        return perSide * 2 + (min(h.w, h.d) >= cw + 2 ? 2 : 0)
    }

    /// Places pieces one group at a time against what's already there.
    private final class Builder {
        let rules: Rules
        let floor: Floor
        let start: Layout
        var cur: Layout
        /// chair → the table or desk it's seated at
        var seatOf: [String: String] = [:]
        var zones: [FitCheck.ViewZone] = []
        /// Pieces there was no room for (left where they were).
        var unplaced: [String] = []
        /// Wall-hung pieces on this floor, and how much this design raises each (so a desk's monitor clears a wall TV).
        let hung: [Piece]
        var raised: [String: Double] = [:]
        /// Floor kept clear for sitting down at each desk placed so far (only that desk's own chair may stand in it).
        var kept: [(rect: Rect, desk: String)] = []
        /// The whole front of each desk placed so far: no plants, lamps or side tables there.
        var aprons: [(rect: Rect, desk: String)] = []
        private var fineSearches = 0
        static let offs: [Double] = [0, 1, 2, 3.5, 5, 6.5, 8.8, 9.5, 12]

        init(_ l: Layout, floor: Floor, rules: Rules, movers: Set<String>) {
            self.rules = rules
            self.floor = floor
            start = l
            var c = l
            c.pieces.removeAll { movers.contains($0.id) }
            cur = c
            hung = l.pieces.filter { $0.floor == floor && $0.kind == "wall" }
        }

        /// What has to be raised (and by how much) for `q` to stand where it is: nil when it can't stand under what hangs there.
        func raises(for q: Piece, given pending: [String: Double]? = nil) -> [String: Double]? {
            guard q.blocksFloor else { return [:] }
            let raised = pending ?? self.raised
            var out: [String: Double] = [:]
            let rs = rules.rects(q), top = rules.size(q).h
            for w in hung {
                guard let inf = rules.info(w) else { continue }
                let wh = rules.hull(w)
                guard rs.contains(where: { $0.overlaps(wh) }) else { continue }
                let lift = (w.lift ?? 0) + (raised[w.id] ?? 0)
                let bottom = inf.minY * w.sy + lift
                if top + 1.5 <= bottom { continue }
                // only a desk gets the thing above it raised, and only a little
                let need = ((top + 2 - bottom) / 2).rounded(.up) * 2
                if Rearranger.role(q) != .desk || need + (raised[w.id] ?? 0) > 18 { return nil }
                if inf.maxY * w.sy + lift + need > Places.ceiling(floor, z: wh.z1) - 1 { return nil }
                out[w.id] = need
            }
            return out
        }

        func has(_ id: String) -> Bool { cur.piece(id) != nil }

        /// `p` turned to `rot` with the middle of its footprint at (x, z).
        func at(_ p: Piece, rot: Double? = nil, x: Double, z: Double) -> Piece {
            var q = p
            if let rot { q.rot = rot }
            let h = rules.hull(q)
            q.x += x - h.cx
            q.z += z - h.cz
            return q
        }

        /// Whether these pieces can stand where they are, given everything placed so far.
        /// One piece's own spot: no bumps, 6″ off the heaters, clear of the door swing, the stair landing, the view of the TV
        /// and (but for `acSlack` inches) the floor in front of the wall AC, and under the ceiling.
        func spotOK(_ q: Piece, in l: Layout, view: Bool, heaters: Bool, acSlack: Double) -> Bool {
            if rules.clashes(q, in: l).contains(where: { heaters || $0 != Places.heater }) { return false }
            if view, FitCheck.blockedView(q, rules: rules, zones: zones) != nil { return false }
            let rs = rules.rects(q), size = rules.size(q)
            if q.blocksFloor {
                if heaters {
                    let g = Places.heaterGap
                    for hr in FitCheck.heaterRects(floor) where rs.contains(where: { $0.overlaps(Rect(x0: hr.x0 - g, z0: hr.z0 - g, x1: hr.x1 + g, z1: hr.z1 + g), tol: 0.2) }) { return false }
                }
                if floor == .main && size.h > 10 {
                    let ac = Places.acZone
                    for r in rs where r.overlaps(ac, tol: 0.2) && min(r.x1, ac.x1) - max(r.x0, ac.x0) > acSlack { return false }
                }
            }
            if floor == .main && q.kind != "wall" {
                if rs.contains(where: { FitCheck.touchesDoorSwing($0) }) { return false }
                if q.kind != "rug" && rs.contains(where: { $0.overlaps(Places.stairLanding, tol: 0.2) }) { return false }
            }
            return size.h + (q.lift ?? 0) <= Places.ceiling(floor, z: rules.hull(q).z1) - 1
        }

        func valid(_ group: [Piece], seats: [String: String] = [:], view: Bool = false, heaters: Bool = true, acSlack: Double = 0) -> Bool {
            let ids = Set(group.map(\.id))
            var l = cur
            l.pieces.removeAll { ids.contains($0.id) }
            l.pieces.append(contentsOf: group)
            var seat = seatOf
            for (k, v) in seats { seat[k] = v }
            let B = Plan.bound(floor)
            var pending = raised
            for q in group {
                let h = rules.hull(q)
                if h.x0 < B.x0 - 0.5 || h.z0 < B.z0 - 0.5 || h.x1 > B.x1 + 0.5 || h.z1 > B.z1 + 0.5 { return false }
                if q.ignoresBumps { continue }
                // nothing tall under a wall-hung piece (a desk gets it raised; its chair then counts on that)
                guard let up = raises(for: q, given: pending) else { return false }
                for (id, by) in up { pending[id, default: 0] += by }
                if !spotOK(q, in: l, view: view, heaters: heaters, acSlack: acSlack) { return false }
                // room to sit at a desk stays clear
                if q.blocksFloor {
                    for k in kept where k.desk != q.id && seat[q.id] != k.desk && rules.rects(q).contains(where: { $0.overlaps(k.rect) }) { return false }
                    if Rearranger.isSmall(q) { for k in aprons where rules.rects(q).contains(where: { $0.overlaps(k.rect) }) { return false } }
                }
                // a chair only goes under the table or desk it's seated at
                if Rules.isSeat(q) {
                    for t in l.pieces where t.id != q.id && t.floor == floor && Rules.isTop(t) && seat[q.id] != t.id && rules.hull(t).overlaps(h) { return false }
                } else if Rules.isTop(q) {
                    for s in l.pieces where s.id != q.id && s.floor == floor && Rules.isSeat(s) && seat[s.id] != q.id && rules.hull(s).overlaps(h) { return false }
                }
            }
            return true
        }

        func commit(_ group: [Piece], seats: [String: String] = [:]) {
            let ids = Set(group.map(\.id))
            cur.pieces.removeAll { ids.contains($0.id) }
            cur.pieces.append(contentsOf: group)
            for (k, v) in seats { seatOf[k] = v }
            for q in group { for (id, by) in raises(for: q) ?? [:] { raised[id, default: 0] += by } }   // (desk first, so its chair sees the raise)
            for q in group where Rearranger.role(q) == .desk {
                kept.removeAll { $0.desk == q.id }
                kept.append((Rearranger.deskFront(q, rules: rules), q.id))
                aprons.removeAll { $0.desk == q.id }
                aprons.append((Rearranger.deskFront(q, rules: rules, apron: true), q.id))
            }
        }

        typealias Extra = (Piece) -> (pieces: [Piece], seats: [String: String])?

        /// Back against side `d`: the back edge on `edge` (eased off it when the heater or something else is there), the
        /// middle at `along`, slid up to `slide` either way, staying between `lo` and `hi`. `extra` adds what comes with it.
        @discardableResult
        func against(_ p: Piece, side d: Int, edge: Double, along: Double, slide: Double = 24, lo: Double = -.infinity, hi: Double = .infinity,
                     view: Bool = false, acSlack: Double = 0, extra: Extra? = nil) -> Piece? {
            var q = p
            q.rot = Rearranger.turn(p, toFace: -Rearranger.dirs[d], rules: rules)
            let h = rules.hull(q), half = (d < 2 ? h.d : h.w) / 2
            var steps = [0.0]
            var s = 2.0
            while s <= slide { steps += [s, -s]; s += 2 }
            let target = min(max(along, lo + half), max(lo + half, hi - half))
            for off in Builder.offs {
                for st in steps {
                    let a = target + st
                    if a - half < lo - 0.01 || a + half > hi + 0.01 { continue }
                    var t = q
                    if d < 2 { t.z += a - h.cz; t.x += d == 0 ? edge - h.x0 + off : edge - h.x1 - off }
                    else { t.x += a - h.cx; t.z += d == 2 ? edge - h.z0 + off : edge - h.z1 - off }
                    var group = [t], seats: [String: String] = [:]
                    if let extra { guard let e = extra(t) else { continue }; group += e.pieces; seats = e.seats }
                    if valid(group, seats: seats, view: view, acSlack: acSlack) { commit(group, seats: seats); return t }
                }
            }
            return nil
        }

        /// Free-standing: as close to (x, z) as it fits, within `reach`, staying inside `zone` when one is given.
        @discardableResult
        func near(_ p: Piece, x: Double, z: Double, rot: Double? = nil, reach: Double = 30, step: Double = 3, zone: Rect? = nil,
                  view: Bool = false, from: Double = 0, extra: Extra? = nil) -> Piece? {
            var r = from
            while r <= reach {
                let n = r == 0 ? 1 : max(8, Int(r * (step > 4 ? 0.45 : 0.9)))
                for k in 0..<n {
                    let a = Double(k) / Double(n) * 2 * .pi
                    let t = at(p, rot: rot, x: x + cos(a) * r, z: z + sin(a) * r)
                    if let zone {
                        let h = rules.hull(t)
                        if h.x0 < zone.x0 - 0.5 || h.x1 > zone.x1 + 0.5 || h.z0 < zone.z0 - 0.5 || h.z1 > zone.z1 + 0.5 { continue }
                    }
                    var group = [t], seats: [String: String] = [:]
                    if let extra { guard let e = extra(t) else { continue }; group += e.pieces; seats = e.seats }
                    if valid(group, seats: seats, view: view) { commit(group, seats: seats); return t }
                }
                r += step
            }
            return nil
        }

        /// Against whichever wall is nearest to where it stands now (or to `from`), in the given rooms.
        @discardableResult
        func toWall(_ p: Piece, rooms: Set<String>, from: V? = nil, extra: Extra? = nil) -> Piece? {
            let h = rules.hull(p), c = from ?? V(h.cx, h.cz)
            let walls = (floor == .main ? Zone.main : Zone.loft).filter { rooms.contains($0.room) }
            let ranked = walls.map { w -> (Zone.Wall, Double) in
                let a = min(max(w.side < 2 ? c.y : c.x, w.lo), w.hi)
                let d = w.side < 2 ? hypot(c.x - w.edge, c.y - a) : hypot(c.x - a, c.y - w.edge)
                return (w, d)
            }.sorted { $0.1 < $1.1 }
            for (w, _) in ranked {
                if let t = against(p, side: w.side, edge: w.edge, along: w.side < 2 ? c.y : c.x, slide: 90, lo: w.lo, hi: w.hi, extra: extra) { return t }
            }
            return nil
        }

        /// Stays where it is if that works; otherwise the nearest spot that does (against a wall for pieces that belong on one).
        func settle(_ p: Piece, wall: Bool = false) {
            guard !has(p.id) else { return }
            if valid([p]) { commit([p]); return }
            let h = rules.hull(p)
            if wall, toWall(p, rooms: [rules.room(p), "living", "dining", "bedroom"]) != nil { return }
            if near(p, x: h.cx, z: h.cz, reach: 24, step: 3) != nil || near(p, x: h.cx, z: h.cz, reach: 96, step: 8, from: 32) != nil { return }
            if !wall, toWall(p, rooms: ["living", "dining", "bedroom"]) != nil { return }
            commit([p])   // nowhere at all: it stays put, and the result says so
            unplaced.append(p.id)
        }

        /// Storage pieces from the move-in plan go back to their own spot when it's free (even the green wall over the heater: that's where it was approved).
        func goHome(_ pieces: [Piece]) {
            let defaults = rules.catalog.defaultPieces()
            for p in pieces where !has(p.id) {
                guard let home = defaults.first(where: { $0.id == p.id && $0.floor == floor && $0.model == p.model }) else { continue }
                var q = p
                q.x = home.x; q.z = home.z; q.rot = home.rot
                if valid([q], heaters: false) { commit([q]) }
            }
        }

        func design(_ name: String, like l: Layout, turned: Bool = false) -> Design {
            var out = cur.inOrder(of: l), name = name
            for (id, by) in raised.sorted(by: { $0.key < $1.key }) where by > 0 {
                guard let i = out.pieces.firstIndex(where: { $0.id == id }) else { continue }
                out.pieces[i].lift = (out.pieces[i].lift ?? 0) + by
                name += " (\(FitCheck.isTV(out.pieces[i]) ? "wall TV" : Rules.niceName(out.pieces[i].name).dropFirst(4)) raised \(Int(by))″)"
            }
            return Design(name: name, layout: out, unplaced: unplaced, turned: turned)
        }

        /// Spots along the walls of the given rooms (every 5″), nearest first to `from`, each with the direction into the room.
        func wallSpots(rooms: Set<String>, from: V) -> [(at: V, into: V)] {
            var out: [(at: V, into: V)] = []
            for w in (floor == .main ? Zone.main : Zone.loft) where rooms.contains(w.room) {
                var a = w.lo + 9
                while a <= w.hi - 9 {
                    switch w.side {
                    case 0: out.append((V(w.edge, a), V(1, 0)))
                    case 1: out.append((V(w.edge, a), V(-1, 0)))
                    case 2: out.append((V(a, w.edge), V(0, 1)))
                    default: out.append((V(a, w.edge), V(0, -1)))
                    }
                    a += 5
                }
            }
            return out.sorted { simd_length($0.at - from) < simd_length($1.at - from) }
        }

        /// The way in from the front door, past the foot of the stairs: nothing small gets parked there.
        static func inDoorway(_ v: V, floor: Floor) -> Bool { floor == .main && v.x > 128 && v.y > 178 }

        /// Small standing things (plants, lamps, side tables): the given spots first, then along the walls of the room, then
        /// the walls of `spill`. Never out in the middle of the floor, never in the way in from the front door.
        func placeSmall(_ pieces: [Piece], preferred: [V], rooms: Set<String>, zone: Rect, spill: Set<String> = []) {
            var taken: [V] = cur.pieces.filter { $0.floor == floor && ($0.kind == "plant" || Rearranger.role($0) == .lamp) }.map { let h = rules.hull($0); return V(h.cx, h.cz) }
            for p in pieces where !has(p.id) {
                let h = rules.hull(p), here = V(h.cx, h.cz)
                func open(_ sp: V) -> Bool { !taken.contains { simd_length($0 - sp) < 15 } && !Builder.inDoorway(sp, floor: floor) }
                func take(_ q: Piece?) -> Bool {
                    guard let q else { return false }
                    let qh = rules.hull(q), c = V(qh.cx, qh.cz)
                    if Builder.inDoorway(c, floor: floor) || taken.contains(where: { simd_length($0 - c) < 13 }) { cur.pieces.removeAll { $0.id == q.id }; return false }
                    taken.append(c)
                    return true
                }
                // the picked spots, with a little searching around each
                if preferred.contains(where: { sp in open(sp) && take(near(p, x: sp.x, z: sp.y, reach: 9, step: 3, zone: zone, view: true)) }) { continue }
                // then right against a wall: its own half-width in, or just clear of a heater
                let half = max(h.w, h.d) / 2 + 0.5
                func alongWalls(_ rooms: Set<String>) -> Bool {
                    for w in wallSpots(rooms: rooms, from: here) {
                        for inset in [half, half + 3, half + Places.heaterGap + 3] {
                            let sp = w.at + w.into * inset
                            if !open(sp) { continue }
                            let q = at(p, x: sp.x, z: sp.y)
                            if valid([q], view: true) { commit([q]); if take(q) { return true } }
                        }
                    }
                    return false
                }
                if alongWalls(rooms) || (!spill.isEmpty && alongWalls(spill)) { continue }
                // no wall spot anywhere: it stays where it is unless that's in the doorway or on top of something
                if !Builder.inDoorway(here, floor: floor), valid([p]) { commit([p]); continue }
                // every wall is taken: the closest clear spot to where it was, still out of the way in from the door
                // (a short search, and for two pieces at most: in a room this full it won't find much, and it mustn't hold the button up)
                var placed = false, r = 3.0
                fineSearches += 1
                search: while r <= 45 && fineSearches <= 2 {
                    let n = max(10, Int(r * 0.7))
                    for k in 0..<n {
                        let a = Double(k) / Double(n) * 2 * .pi
                        let sp = here + V(cos(a), sin(a)) * r
                        if !open(sp) { continue }
                        let q = at(p, x: sp.x, z: sp.y)
                        if valid([q], view: true) { commit([q]); if take(q) { placed = true; break search } }
                    }
                    r += 3
                }
                if placed { continue }
                settle(p)
            }
        }

        // MARK: chairs

        /// Chairs set around a table: split between its two long sides, facing in and tucked under the edge; then the ends.
        func seats(around t: Piece, chairs: [Piece], ends: Bool = true) -> (pieces: [Piece], seats: [String: String], left: [Piece]) {
            guard let first = chairs.first, let inf = rules.info(first) else { return ([], [:], chairs) }
            let h = rules.hull(t), longX = h.w >= h.d
            let cw = inf.w * first.sx, len = longX ? h.w : h.d, short = longX ? h.d : h.w
            let perSide = max(1, Int((len - 3) / (cw + 2)))
            let onSides = min(chairs.count, perSide * 2)
            let nA = (onSides + 1) / 2, nB = onSides / 2
            var out: [Piece] = [], map: [String: String] = [:]
            var ia = 0, ib = 0
            func seat(_ c: Piece, dir: V, along: Double, edge: Double, tuck: Double) -> Piece {
                var q = c
                q.rot = Rearranger.turn(c, toFace: dir, rules: rules)
                let ch = rules.hull(q), depth = abs(dir.x) > 0.5 ? ch.w : ch.d
                // the chair's front edge reaches `tuck` past the table edge
                let centre = edge + (dir.x + dir.y) * (tuck - depth / 2)
                return abs(dir.x) > 0.5 ? at(q, x: centre, z: along) : at(q, x: along, z: centre)
            }
            let tuck = min(13.6, short / 2 - 2)
            for (k, c) in chairs.prefix(onSides).enumerated() {
                let sideA = k % 2 == 0
                let i = sideA ? ia : ib, m = sideA ? nA : nB
                if sideA { ia += 1 } else { ib += 1 }
                let along = (longX ? h.x0 : h.z0) + 1.5 + (Double(i) + 0.5) * (len - 3) / Double(max(1, m))
                let dir = longX ? V(0, sideA ? 1 : -1) : V(sideA ? 1 : -1, 0)
                let edge = longX ? (sideA ? h.z0 : h.z1) : (sideA ? h.x0 : h.x1)
                out.append(seat(c, dir: dir, along: along, edge: edge, tuck: tuck))
                map[c.id] = t.id
            }
            var left = Array(chairs.dropFirst(onSides))
            // one more at each end when the table is wide enough
            if ends && short >= cw + 2 {
                for end in 0..<2 where !left.isEmpty {
                    let c = left.removeFirst()
                    let dir = longX ? V(end == 0 ? 1 : -1, 0) : V(0, end == 0 ? 1 : -1)
                    let edge = longX ? (end == 0 ? h.x0 : h.x1) : (end == 0 ? h.z0 : h.z1)
                    out.append(seat(c, dir: dir, along: longX ? h.cz : h.cx, edge: edge, tuck: 1.5))
                    map[c.id] = t.id
                }
            }
            return (out, map, left)
        }

        /// A chair at the front of a desk, tucked in. `pulled` is the same chair slid back out, to check there's room to sit down.
        func deskSeat(_ desk: Piece, chair: Piece) -> (seated: Piece, pulled: Piece) {
            let f = Rearranger.facing(desk, rules: rules), h = rules.hull(desk)
            var q = chair
            q.rot = Rearranger.turn(chair, toFace: -f, rules: rules)
            let ch = rules.hull(q), depth = abs(f.x) > 0.5 ? ch.w : ch.d
            let tuck = min(14, (abs(f.x) > 0.5 ? h.w : h.d) / 2 - 1)
            let front = abs(f.x) > 0.5 ? (f.x > 0 ? h.x1 : h.x0) : (f.y > 0 ? h.z1 : h.z0)
            let centre = front + (f.x + f.y) * (depth / 2 - tuck)
            let seated = abs(f.x) > 0.5 ? at(q, x: centre, z: h.cz) : at(q, x: h.cx, z: centre)
            var pulled = seated
            pulled.x += f.x * (tuck + 6)
            pulled.z += f.y * (tuck + 6)
            return (seated, pulled)
        }

        /// What goes with a desk at a candidate spot: its chair, as long as it can also be pulled out.
        func deskExtra(_ chair: Piece?) -> Extra {
            { [unowned self] desk in
                // clear floor to sit down at it, whether or not its chair is on this floor
                let front = Rearranger.deskFront(desk, rules: self.rules)
                let apron = Rearranger.deskFront(desk, rules: self.rules, apron: true)
                if self.cur.pieces.contains(where: { q in q.floor == self.floor && q.blocksFloor && q.id != chair?.id
                    && self.rules.rects(q).contains { $0.overlaps(front) || (Rearranger.isSmall(q) && $0.overlaps(apron)) } }) { return nil }
                guard let chair else { return ([], [:]) }
                let s = self.deskSeat(desk, chair: chair)
                guard self.valid([desk, s.pulled]) else { return nil }
                return ([s.seated], [chair.id: desk.id])
            }
        }
    }

    // MARK: - main floor

    /// One way of setting up the living room. `passage`: a divider sofa leaves a 30″ way through to the dining area on that side
    /// (0 = the end-wall side, 1 = the kitchen-wall side) instead of sitting at a fixed spot.
    private struct LivingScheme {
        let name: String; let sofaSide: Int; let sofaAlong: Double; let tvFirst: Bool; let tvAlong: Double
        var edge: Double? = nil
        var passage: Int? = nil
    }

    private static func wallEdge(_ side: Int) -> Double { [Zone.living.x0, Zone.living.x1, Zone.living.z0, Zone.living.z1][side] }
    private static func opposite(_ side: Int) -> Int { [1, 0, 3, 2][side] }

    private static let livingSchemes: [LivingScheme] = [
        // (169 keeps a long sectional 6″ off the front heater and 30″ clear of the dining chairs)
        LivingScheme(name: "Sofa on the end wall, TV by the stairs", sofaSide: 0, sofaAlong: 169, tvFirst: false, tvAlong: 0),
        LivingScheme(name: "Sofa as a divider facing the window, TV under the window", sofaSide: 2, sofaAlong: 89, tvFirst: false, tvAlong: 0, edge: 114, passage: 0),
        LivingScheme(name: "Sofa against the stairs, TV on the end wall", sofaSide: 1, sofaAlong: 155, tvFirst: false, tvAlong: 0),
        LivingScheme(name: "Sofa under the window, TV on the kitchen wall", sofaSide: 3, sofaAlong: 120, tvFirst: true, tvAlong: 151),
        LivingScheme(name: "Sofa as a divider by the end wall, TV under the window", sofaSide: 2, sofaAlong: 64, tvFirst: false, tvAlong: 0, edge: 114, passage: 1)
    ]

    private struct Cast {
        var sofa: Piece?, tv: Piece?, table: Piece?
        var coffee: [Piece] = [], rug: Piece?, entry: [Piece] = [], lamps: [Piece] = [], sideTables: [Piece] = [], accents: [Piece] = []
        var plants: [Piece] = [], diningChairs: [Piece] = [], desks: [Piece] = [], deskChairs: [Piece] = [], beds: [Piece] = []
        var nightstands: [Piece] = [], walls: [Piece] = [], others: [Piece] = []
        var movers: Set<String> = []
    }

    /// Sorts the floor's pieces into what gets arranged (by what they are) and what stays exactly where it is.
    /// Only a piece that stands clear and against a wall or built-in stays: anything loose in the middle of a room is arranged.
    private static func cast(_ l: Layout, floor: Floor, rules: Rules) -> Cast {
        var c = Cast()
        let ps = movable(l, floor: floor)
        func take(_ p: Piece) { c.movers.insert(p.id) }
        func biggest(_ r: Role) -> Piece? { ps.filter { role($0) == r }.max { area($0, rules) < area($1, rules) } }
        c.sofa = biggest(.sofa)
        c.tv = biggest(.tv)
        c.table = floor == .main ? biggest(.diningTable) : nil
        let rugs = ps.filter { $0.kind == "rug" }
        let inMainRoom: (Piece) -> Bool = { p in floor == .loft ? rules.room(p) == "bedroom" : rules.hull(p).cz >= 102 }
        c.rug = rugs.filter(inMainRoom).max { area($0, rules) < area($1, rules) } ?? (rugs.count == 1 ? rugs.first : nil)
        // what's standing in a bad spot now (through a wall, a built-in or another piece; heater closeness is the fit check's business)
        var solid = l
        solid.pieces.removeAll { $0.floor != floor }
        func bad(_ p: Piece) -> Bool { rules.clashes(p, in: solid).contains { $0 != Places.heater } }
        let homes = rules.catalog.defaultPieces()
        func awayFromHome(_ p: Piece) -> Bool {
            guard let h = homes.first(where: { $0.id == p.id && $0.floor == floor && $0.model == p.model }) else { return false }
            return hypot(h.x - p.x, h.z - p.z) > 14 || h.rot != p.rot
        }
        for p in ps {
            if p.id == c.sofa?.id || p.id == c.tv?.id || p.id == c.table?.id || p.id == c.rug?.id { take(p); continue }
            switch role(p) {
            case .rug: break                                    // other rugs stay where they are
            case .sofa, .accent: c.accents.append(p); take(p)   // a second sofa counts as extra seating
            case .tv: c.walls.append(p); take(p)
            case .coffee: c.coffee.append(p); take(p)
            case .entry:
                if floor == .main { c.entry.append(p) } else { c.walls.append(p) }
                take(p)
            case .lamp: c.lamps.append(p); take(p)
            case .sideTable: c.sideTables.append(p); take(p)
            case .diningTable: c.others.append(p); take(p)      // a second table
            case .diningChair: c.diningChairs.append(p); take(p)
            case .desk: c.desks.append(p); take(p)
            case .deskChair: c.deskChairs.append(p); take(p)
            case .bed: c.beds.append(p); take(p)
            case .nightstand: c.nightstands.append(p); take(p)
            case .plant:
                c.plants.append(p); take(p)
            case .storage:
                if bad(p) || wallGap(p, rules: rules) > 12.5 || (floor == .main && inMainRoom(p)) || awayFromHome(p) { c.walls.append(p); take(p) }
            case .other:
                if bad(p) || !nearWall(p, rules: rules) || (floor == .main && inMainRoom(p)) { c.others.append(p); take(p) }
            }
        }
        c.coffee.sort { area($0, rules) > area($1, rules) }
        c.beds.sort { area($0, rules) > area($1, rules) }
        c.walls.sort { area($0, rules) > area($1, rules) }
        return c
    }

    typealias DiningWay = (name: String, turned: Bool, group: [Piece], seats: [String: String], left: [Piece])

    /// The dining set in the dining area, chairs seated around the table: the way the table is turned now first
    /// (the long way if it isn't in the dining area at the moment), then the other way round.
    private static func diningWays(_ b: Builder, cast c: Cast) -> [DiningWay] {
        guard let t = c.table else { return [] }
        let rules = b.rules, h = rules.hull(t)
        let inDining = rules.room(t) == "dining"
        let keepLong = inDining ? h.w >= h.d : true
        var out: [DiningWay] = []
        for long in [keepLong, !keepLong] {
            let rot = (h.w >= h.d) == long ? t.rot : (t.rot + 90).truncatingRemainder(dividingBy: 360)
            var spots: [V] = long ? [V(75, 65.76), V(76, 62), V(72, 60), V(78, 56)] : [V(74, 58), V(77, 58), V(71, 60), V(80, 56)]
            if inDining && long == keepLong { spots.insert(V(h.cx, h.cz), at: 0) }
            search: for ends in [true, false] {
                for s in spots {
                    var r = 0.0
                    while r <= 18 {
                        let n = r == 0 ? 1 : 12
                        for k in 0..<n {
                            let a = Double(k) / Double(n) * 2 * .pi
                            let cand = b.at(t, rot: rot, x: s.x + cos(a) * r, z: s.y + sin(a) * r)
                            let ch = rules.hull(cand)
                            if ch.x0 < Zone.dining.x0 || ch.x1 > Zone.dining.x1 + 30 || ch.z1 > Zone.dining.z1 - 2 { continue }
                            let seated = b.seats(around: cand, chairs: c.diningChairs, ends: ends)
                            if b.valid([cand] + seated.pieces, seats: seated.seats) {
                                let turned = long != keepLong
                                out.append((turned ? (long ? "table the long way" : "table turned") : "", turned, [cand] + seated.pieces, seated.seats, seated.left))
                                break search
                            }
                        }
                        r += 3
                    }
                }
            }
        }
        return out
    }

    private static func mainDesigns(_ l: Layout, rules: Rules, deadline: Date) -> [Design] {
        let c = cast(l, floor: .main, rules: rules)
        var out: [Design] = []
        // cabinets and shelves from the move-in plan go back to their own spots first, then the dining set
        func begin(_ way: DiningWay?) -> (Builder, [Piece]) {
            let b = Builder(l, floor: .main, rules: rules, movers: c.movers)
            b.goHome(c.walls)
            var left = c.diningChairs
            if let way {
                b.commit(way.group, seats: way.seats)
                left = way.left
            } else if let t = c.table {
                // no proper spot in the dining area: the table goes to the nearest free spot and the chairs go around it
                let h = rules.hull(t)
                var seated: [String] = []
                let extra: Builder.Extra = { cand in let s = b.seats(around: cand, chairs: c.diningChairs, ends: false); seated = s.pieces.map(\.id); return (s.pieces, s.seats) }
                if b.near(t, x: h.cx, z: h.cz, reach: 70, step: 4, extra: extra) != nil { left = c.diningChairs.filter { !seated.contains($0.id) } } else { b.settle(t) }
            }
            return (b, left)
        }
        let probe = Builder(l, floor: .main, rules: rules, movers: c.movers)
        probe.goHome(c.walls)
        let found = diningWays(probe, cast: c)
        let ways: [DiningWay?] = found.isEmpty ? [nil] : found.map { $0 }
        let hasLiving = c.sofa != nil || c.tv != nil
        // every living room with your table the way it is, then the same again with the table turned
        for s in livingSchemes {
            for way in ways {
                if out.count >= 2 && Date() > deadline { break }
                let (b, left) = begin(way)
                guard livingRoom(b, scheme: s, cast: c), finishMain(b, cast: c, leftChairs: left) else { continue }
                var name = hasLiving ? s.name : ""
                if let w = way, !w.name.isEmpty { name = name.isEmpty ? w.name.prefix(1).uppercased() + w.name.dropFirst() : "\(name) · \(w.name)" }
                out.append(b.design(name.isEmpty ? "Tidied up" : name, like: l, turned: way?.turned ?? false))
            }
            if !hasLiving && !out.isEmpty { break }      // without a sofa or TV the living room only has the one arrangement
        }
        if out.isEmpty {
            // nothing worked as a designed room (say, a sofa too big for every wall): seat the chairs, clear the overlaps, everything to the nearest spot that works
            let (b, left) = begin(ways[0])
            _ = finishMain(b, cast: c, leftChairs: left, loose: true)
            out.append(b.design("Tidied up", like: l))
        }
        return out
    }

    /// Lays out the living room around the sofa and TV. False when this scheme doesn't work with these pieces.
    private static func livingRoom(_ b: Builder, scheme s: LivingScheme, cast c: Cast) -> Bool {
        let rules = b.rules
        let tvSide = opposite(s.sofaSide)
        let range: (Int) -> (Double, Double) = { side in side < 2 ? (Zone.living.z0, side == 1 ? 205.5 : Zone.living.z1) : (Zone.living.x0, Zone.living.x1) }
        var placedSofa: Piece?, placedTV: Piece?
        let sofaEdge = s.edge ?? wallEdge(s.sofaSide)
        // the shoe cabinet goes first, on the stairs side just inside the door (on the front wall it squeezes the way in);
        // when the sofa takes the stairs side it waits for whatever wall is left
        if s.sofaSide != 1 {
            for e in c.entry {
                let eh = rules.hull(e), len = max(eh.w, eh.d)
                b.against(e, side: 1, edge: 178, along: 197 - len / 2, slide: 10, lo: 104.5, hi: 205.5)
            }
        }
        if s.tvFirst, let tv = c.tv {
            let r = range(tvSide)
            placedTV = b.against(tv, side: tvSide, edge: wallEdge(tvSide), along: s.tvAlong, slide: 24, lo: r.0, hi: r.1)
            guard let t = placedTV else { return false }
            if let sofa = c.sofa {
                let th = rules.hull(t), r2 = range(s.sofaSide)
                placedSofa = b.against(sofa, side: s.sofaSide, edge: sofaEdge, along: s.sofaSide < 2 ? th.cz : th.cx, slide: 40, lo: r2.0, hi: r2.1)
                if placedSofa == nil { return false }
            }
        } else {
            if let sofa = c.sofa {
                var r = range(s.sofaSide), along = s.sofaAlong, slide = 30.0
                if let passage = s.passage {
                    // a divider leaves a 30″ way through between the living room and the dining area
                    let w = max(rules.hull(sofa).w, rules.hull(sofa).d)
                    if passage == 0 { r.0 = 33; along = 33 + w / 2 } else { r.1 = 94; along = 94 - w / 2 }
                    slide = 12
                    if r.1 - r.0 < w { return false }
                }
                placedSofa = b.against(sofa, side: s.sofaSide, edge: sofaEdge, along: along, slide: slide, lo: r.0, hi: r.1)
                if placedSofa == nil { return false }
            }
            if let tv = c.tv {
                let r = range(tvSide)
                let along = placedSofa.map { s.sofaSide < 2 ? rules.hull($0).cz : rules.hull($0).cx } ?? (r.0 + r.1) / 2
                placedTV = b.against(tv, side: tvSide, edge: wallEdge(tvSide), along: along, slide: c.sofa == nil ? 50 : 40, lo: r.0, hi: r.1)
                if placedTV == nil { return false }
            }
        }
        // a sensible viewing distance, and the TV really is across from the seat
        if let ps = placedSofa, let pt = placedTV {
            let sh = rules.hull(ps), th = rules.hull(pt)
            let gap = s.sofaSide < 2 ? max(th.x0 - sh.x1, sh.x0 - th.x1) : max(th.z0 - sh.z1, sh.z0 - th.z1)
            if gap < 44 { return false }
            let offCentre = abs(s.sofaSide < 2 ? sh.cz - th.cz : sh.cx - th.cx)
            if offCentre > (s.sofaSide < 2 ? sh.d : sh.w) * 0.35 { return false }
        }
        b.zones = FitCheck.viewZones(b.cur, rules: rules, floor: .main)
        // a desk takes its wall now, so the coffee table and everything after it leave room to sit there
        _ = placeDesks(b, cast: c, loose: false, last: false)
        guard let ps = placedSofa else { return true }
        let sh = rules.hull(ps), facing = -dirs[s.sofaSide], sign = facing.x + facing.y
        let alongX = s.sofaSide >= 2            // the sofa runs along x
        let mid = alongX ? sh.cx : sh.cz
        // where the seat ends (a sectional's arms stick out past it)
        let seatParts = rules.rects(ps).filter { r in alongX ? (r.x0 <= mid && r.x1 >= mid) : (r.z0 <= mid && r.z1 >= mid) }
        let parts = seatParts.isEmpty ? [sh] : seatParts
        let front: Double = {
            if facing.x > 0.5 { return parts.map(\.x1).max()! }
            if facing.x < -0.5 { return parts.map(\.x0).min()! }
            if facing.y > 0.5 { return parts.map(\.z1).max()! }
            return parts.map(\.z0).min()!
        }()
        // coffee table in front of the seat, rug centered under it
        var centre = alongX ? V(mid, front + sign * 32) : V(front + sign * 32, mid)
        if let coffee = c.coffee.first {
            let ch = rules.hull(coffee), depth = alongX ? ch.d : ch.w
            for gap in [16.0, 14, 18, 12, 20] {
                let a = front + sign * (gap + depth / 2)
                if let pc = b.near(coffee, x: alongX ? mid : a, z: alongX ? a : mid, reach: 12, step: 3, zone: Zone.living) {
                    let h = rules.hull(pc)
                    centre = V(h.cx, h.cz)
                    break
                }
            }
        }
        if let rug = c.rug {
            var q = rug
            for rot in [0.0, 90] {
                q.rot = rot
                let h = rules.hull(q)
                if (h.w >= h.d) == alongX { break }
            }
            var placed = b.at(q, x: centre.x, z: centre.y)
            rules.clamp(&placed)
            // keep it on the living room floor, off the dining edge and the heaters
            var h = rules.hull(placed)
            if h.z0 < Zone.living.z0 + 1 { placed.z += Zone.living.z0 + 1 - h.z0 }
            if h.x1 > Zone.living.x1 - 1 { placed.x -= h.x1 - (Zone.living.x1 - 1) }
            if h.x0 < 4 { placed.x += 4 - h.x0 }
            h = rules.hull(placed)
            if h.z1 > 230 { placed.z -= h.z1 - 230 }
            b.commit([placed])
        }
        // more seating: either side of the coffee table, turned to face it
        let across = alongX ? V(1, 0) : V(0, 1)
        for (i, a) in c.accents.enumerated() {
            let sgn = i % 2 == 0 ? 1.0 : -1.0
            let ah = rules.hull(a), reachOut = 30 + max(ah.w, ah.d) / 2
            let spot = centre + across * sgn * reachOut
            let rot = turn(a, toFace: -across * sgn, rules: rules)
            if b.near(a, x: spot.x, z: spot.y, rot: rot, reach: 14, step: 3.5, zone: Zone.living, view: true) == nil {
                // no room beside the table: a free wall of the living room
                if b.toWall(a, rooms: ["living"], from: centre + across * sgn * 70) == nil { b.settle(a) }
            }
        }
        return true
    }

    /// Desks on the main floor: against a living room wall, the chair tucked in with room to pull it out and clear floor in front.
    /// `last`: nothing else is coming, so a desk with no wall is settled as near as it can be and reported.
    private static func placeDesks(_ b: Builder, cast c: Cast, loose: Bool, last: Bool) -> Bool {
        var chairs = c.deskChairs.filter { !b.has($0.id) }
        for d in c.desks where !b.has(d.id) {
            let chair = chairs.isEmpty ? nil : chairs.removeFirst()
            let extra = b.deskExtra(chair)
            let spots: [(Int, Double, Double, Double, Double)] = [(3, 234, 60, 0, 172), (0, 0, 205, 104.5, 234), (0, 0, 130, 104.5, 234), (2, 104.5, 151, 124, 178),
                                                                 (1, 178, 150, 104.5, 205.5), (3, 234, 120, 0, 172)]
            if spots.contains(where: { b.against(d, side: $0.0, edge: $0.1, along: $0.2, slide: 30, lo: $0.3, hi: $0.4, view: true, extra: extra) != nil }) { continue }
            // under the window with its end up to 10″ in front of the wall AC (the fit check notes it), before giving up on a wall
            if b.against(d, side: 3, edge: 234, along: 75, slide: 40, lo: 0, hi: 172, view: true, acSlack: 10, extra: extra) != nil { continue }
            if b.toWall(d, rooms: ["living", "dining"], extra: extra) != nil { continue }
            if !last { continue }
            // no free wall for it in this arrangement: it stays as near as it can to where it was, and the result says so
            b.settle(d)
            if !b.unplaced.contains(d.id) { b.unplaced.append(d.id) }
            if let chair { b.settle(chair) }
        }
        for ch in chairs where !b.has(ch.id) && last { b.settle(ch) }
        _ = loose
        return true
    }

    /// Everything after the sofa and TV: entry pieces, desks, cabinets, side tables, lamps, plants, whatever's left.
    /// False when a desk or bed can't get a wall in this arrangement (unless `loose`, which takes the nearest spot instead).
    private static func finishMain(_ b: Builder, cast c: Cast, leftChairs: [Piece], loose: Bool = false) -> Bool {
        let rules = b.rules
        if loose {
            for p in [c.sofa, c.tv].compactMap({ $0 }) { b.settle(p, wall: true) }
            for p in c.coffee + c.accents { b.settle(p) }
            if let r = c.rug { b.commit([r]) }
        }
        // shoe cabinet and the like by the door: the front wall beside it, then the stairs side, then anywhere on a wall
        for e in c.entry where !b.has(e.id) {
            let tries: [(Int, Double, Double, Double, Double, Double)] = [(1, 178, 181, 40, 104.5, 205.5), (0, 0, 205, 30, 104.5, 234), (3, 234, 40, 40, 0, 172), (3, 234, 150, 16, 0, 172)]
            if !tries.contains(where: { b.against(e, side: $0.0, edge: $0.1, along: $0.2, slide: $0.3, lo: $0.4, hi: $0.5) != nil }) { b.settle(e, wall: true) }
        }
        if !placeDesks(b, cast: c, loose: loose, last: true) { return false }
        // beds and second TVs down here, and cabinets that were floating: against a wall
        for p in c.beds + c.walls where !b.has(p.id) {
            if role(p) != .bed && b.valid([p]) && wallGap(p, rules: rules) <= 6 { b.commit([p]); continue }   // already on a wall, still clear
            let living = rules.hull(p).cz >= 102
            if b.toWall(p, rooms: living ? ["living"] : [rules.room(p), "dining"]) == nil, b.toWall(p, rooms: ["living", "dining"]) == nil {
                if !loose && role(p) == .bed { return false }
                b.settle(p, wall: true)
            }
        }
        // beside the sofa's ends, beside the TV, then the room's corners: side tables first, then lamps, then plants
        var spots: [V] = []
        // (not beside a divider sofa: that's the way through to the dining area)
        if let sofa = c.sofa.flatMap({ b.cur.piece($0.id) }), wallGap(sofa, rules: rules) <= 14 {
            let sh = rules.hull(sofa), back = -facing(sofa, rules: rules), alongX = abs(back.y) > 0.5
            let backLine = alongX ? (back.y < 0 ? sh.z0 + 9 : sh.z1 - 9) : (back.x < 0 ? sh.x0 + 9 : sh.x1 - 9)
            for sgn in [-1.0, 1.0] {
                let a = (alongX ? sh.cx : sh.cz) + sgn * ((alongX ? sh.w : sh.d) / 2 + 10)
                spots.append(alongX ? V(a, backLine) : V(backLine, a))
            }
        }
        if let tv = c.tv.flatMap({ b.cur.piece($0.id) }) {
            let th = rules.hull(tv), alongX = th.w >= th.d
            for sgn in [-1.0, 1.0] {
                let a = (alongX ? th.cx : th.cz) + sgn * ((alongX ? th.w : th.d) / 2 + 10)
                spots.append(alongX ? V(a, th.cz) : V(th.cx, a))
            }
        }
        spots += [V(18, 216), V(96, 216), V(18, 114), V(168, 114), V(16, 106.5)]
        // (a plant that's against a wall outside the living room keeps its spot)
        for p in c.plants where !b.has(p.id) && rules.hull(p).cz < 102 && nearWall(p, rules: rules) && b.valid([p]) { b.commit([p]) }
        b.placeSmall(c.sideTables + c.lamps + c.plants, preferred: spots, rooms: ["living"],
                     zone: Rect(x0: Zone.living.x0, z0: 98, x1: Zone.living.x1, z1: Zone.living.z1), spill: ["dining"])
        // chairs with no seat at the table: where they are if that's free, else along a wall, out of the way
        for ch in leftChairs + c.deskChairs where !b.has(ch.id) {
            if b.valid([ch]) { b.commit([ch]) } else if b.toWall(ch, rooms: ["dining", "living"]) == nil { b.settle(ch) }
        }
        for p in c.nightstands where !b.has(p.id) { b.settle(p, wall: true) }
        for p in c.coffee.dropFirst() + c.others where !b.has(p.id) { b.settle(p, wall: role(p) == .diningTable) }
        // anything not placed yet
        for id in c.movers.sorted() where !b.has(id) { if let p = b.start.piece(id) { b.settle(p) } }
        return true
    }

    // MARK: - loft

    private struct WallSpot { let name: String; let side: Int; let edge: Double; let along: Double; let lo: Double; let hi: Double }
    // (not against the closet wall's doors: z 3–38 on that wall slides open)
    private static let bedSpots: [WallSpot] = [
        WallSpot(name: "Bed against the back wall", side: 2, edge: 0, along: 63, lo: 0, hi: 126.5),
        WallSpot(name: "Bed against the back wall", side: 2, edge: 0, along: 47, lo: 0, hi: 126.5),
        WallSpot(name: "Bed on the end wall", side: 0, edge: 0, along: 62, lo: 0, hi: 132.5),
        WallSpot(name: "Bed against the back wall", side: 2, edge: 0, along: 82, lo: 0, hi: 126.5),
        WallSpot(name: "Bed on the end wall", side: 0, edge: 0, along: 84, lo: 0, hi: 132.5)
    ]
    private static let deskSpots: [WallSpot] = [
        WallSpot(name: "desk on the end wall", side: 0, edge: 0, along: 100, lo: 0, hi: 132.5),
        WallSpot(name: "desk at the rail", side: 3, edge: 132.5, along: 60, lo: 0, hi: 137),
        WallSpot(name: "desk at the rail by the stairs", side: 3, edge: 132.5, along: 104, lo: 0, hi: 137),
        WallSpot(name: "desk on the back wall", side: 2, edge: 0, along: 100, lo: 0, hi: 126.5),
        WallSpot(name: "desk at the rail, left", side: 3, edge: 132.5, along: 34, lo: 0, hi: 137),
        WallSpot(name: "desk by the closet", side: 1, edge: 126.5, along: 54, lo: 38, hi: 70)
    ]

    private static func loftDesigns(_ l: Layout, rules: Rules, deadline: Date) -> [Design] {
        var c = cast(l, floor: .loft, rules: rules)
        // up here every free-standing piece is part of the one room
        for p in movable(l, floor: .loft) where !c.movers.contains(p.id) && rules.room(p) == "bedroom" && p.kind != "rug" {
            c.movers.insert(p.id)
            if role(p) == .storage { c.walls.append(p) } else { c.others.append(p) }
        }
        let wallTVs = l.pieces.filter { $0.floor == .loft && $0.kind == "wall" && FitCheck.isTV($0) }
        let bed = c.beds.first, desk = c.desks.first
        var out: [Design] = []
        let beds: [WallSpot?] = bed == nil ? [nil] : bedSpots.map { $0 }
        let desks: [WallSpot?] = desk == nil ? [nil] : deskSpots.map { $0 }
        for bs in beds {
            for ds in desks {
                if let bs, let ds, bs.side == ds.side, abs(bs.along - ds.along) < 50 { continue }
                if out.count >= 2 && Date() > deadline { break }
                let b = Builder(l, floor: .loft, rules: rules, movers: c.movers)
                var name = ""
                if let bed, let bs {
                    guard let pb = b.against(bed, side: bs.side, edge: bs.edge, along: bs.along, slide: 10, lo: bs.lo, hi: bs.hi) else { continue }
                    let bh = rules.hull(pb)
                    // not with a wall-mounted TV hanging over the bed
                    if wallTVs.contains(where: { rules.hull($0).overlaps(Rect(x0: bh.x0 - 2, z0: bh.z0 - 2, x1: bh.x1 + 2, z1: bh.z1 + 2), tol: 0) }) { continue }
                    name = bs.name
                    // nightstands either side of the headboard
                    let along = bs.side < 2 ? bh.cz : bh.cx, len = bs.side < 2 ? bh.d : bh.w
                    for (i, n) in c.nightstands.enumerated() {
                        let sgn = i % 2 == 0 ? -1.0 : 1.0, nh = rules.hull(n), nl = bs.side < 2 ? nh.d : nh.w
                        if b.against(n, side: bs.side, edge: bs.edge, along: along + sgn * (len / 2 + nl / 2 + 1), slide: 4, lo: bs.lo, hi: bs.hi) == nil,
                           b.against(n, side: bs.side, edge: bs.edge, along: along - sgn * (len / 2 + nl / 2 + 1), slide: 4, lo: bs.lo, hi: bs.hi) == nil {
                            b.settle(n, wall: true)
                        }
                    }
                }
                var chairs = c.deskChairs
                if let desk, let ds {
                    let chair = chairs.isEmpty ? nil : chairs.removeFirst()
                    guard b.against(desk, side: ds.side, edge: ds.edge, along: ds.along, slide: 24, lo: ds.lo, hi: ds.hi, extra: b.deskExtra(chair)) != nil else { continue }
                    name += name.isEmpty ? ds.name.prefix(1).uppercased() + ds.name.dropFirst() : ", \(ds.name)"
                }
                finishLoft(b, cast: c, extraDesks: Array(c.desks.dropFirst()), chairs: chairs)
                out.append(b.design(name.isEmpty ? "Tidied up" : name, like: l))
            }
        }
        if out.isEmpty {
            let b = Builder(l, floor: .loft, rules: rules, movers: c.movers)
            for p in c.beds { b.settle(p, wall: true) }
            finishLoft(b, cast: c, extraDesks: c.desks, chairs: c.deskChairs)
            out.append(b.design("Tidied up", like: l))
        }
        return out
    }

    private static func finishLoft(_ b: Builder, cast c: Cast, extraDesks: [Piece], chairs: [Piece]) {
        let rules = b.rules
        var chairs = chairs
        for d in extraDesks where !b.has(d.id) {
            let chair = chairs.isEmpty ? nil : chairs.removeFirst()
            if b.toWall(d, rooms: ["bedroom"], extra: b.deskExtra(chair)) == nil {
                b.settle(d, wall: true)
                if let chair { b.settle(chair) }
            }
        }
        // sofas, TV stands, dressers, shelves, extra beds: against a wall, nearest to where they stand
        let wallPieces: [Piece] = Array(c.beds.dropFirst()) + [c.sofa, c.tv].compactMap { $0 } + c.walls + c.entry
        for p in wallPieces where !b.has(p.id) {
            if b.valid([p]) && wallGap(p, rules: rules) <= 6 { b.commit([p]); continue }
            if b.toWall(p, rooms: ["bedroom"]) == nil { b.settle(p, wall: true) }
        }
        for p in c.nightstands where !b.has(p.id) { b.settle(p, wall: true) }
        // lamps, side tables and plants in the corners
        let corners: [V] = [V(14, 12), V(116, 12), V(14, 122), V(124, 122), V(14, 66), V(140, 92)]
        b.placeSmall(c.sideTables + c.lamps + c.plants, preferred: corners, rooms: ["bedroom"], zone: Zone.bedroom)
        let rest: [Piece] = c.accents + c.coffee + chairs + c.diningChairs + c.others
        for p in rest where !b.has(p.id) { b.settle(p) }
        if let r = c.rug, !b.has(r.id) { b.commit([r]) }
        for id in c.movers.sorted() where !b.has(id) { if let p = b.start.piece(id) { b.settle(p) } }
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
