import Foundation

/// Fixed facts about the Chalet (inches) and the layout checks: bumps, clear space, snapping, cords and outlet loads.
enum Plan {
    static let loftFloor: Double = 96
    static let cordLength: Double = 72      // a normal 6 ft cord
    static let circuitLimit: Double = 1440  // safe continuous load on a 15 amp circuit

    static func bound(_ f: Floor) -> Rect {
        f == .main ? Rect(x0: 0, z0: 0, x1: 210, z1: 234) : Rect(x0: 0, z0: 0, x1: 210, z1: 132.5)
    }

    struct Fixed { let rect: Rect; let name: String }

    static let fixedMain: [Fixed] = [
        Fixed(rect: Rect(x0: 0, z0: 68, x1: 26, z1: 71.5), name: "the closet wall"),
        Fixed(rect: Rect(x0: 26, z0: 0, x1: 27.5, z1: 68), name: "the closet doors"),
        Fixed(rect: Rect(x0: 124, z0: 0, x1: 210, z1: 25), name: "the kitchen counter"),
        Fixed(rect: Rect(x0: 185, z0: 25, x1: 210, z1: 74), name: "the sink counter"),
        Fixed(rect: Rect(x0: 180, z0: 74.5, x1: 210, z1: 101.5), name: "the fridge"),
        Fixed(rect: Rect(x0: 124, z0: 100, x1: 210, z1: 104.5), name: "the kitchen wall"),
        Fixed(rect: Rect(x0: 178, z0: 104.5, x1: 210, z1: 205.5), name: "the stairs"),
        Fixed(rect: Rect(x0: 105, z0: 226.5, x1: 131, z1: 234), name: "the wall AC"),
        Fixed(rect: Rect(x0: 0, z0: 76, x1: 2.8, z1: 232), name: "the baseboard heater"),
        Fixed(rect: Rect(x0: 4, z0: 231, x1: 104, z1: 234), name: "the baseboard heater")
    ]
    static let fixedLoft: [Fixed] = [
        Fixed(rect: Rect(x0: 151, z0: 0, x1: 210, z1: 104), name: "the bathroom"),
        Fixed(rect: Rect(x0: 126.5, z0: 0, x1: 151, z1: 70), name: "the closet"),
        Fixed(rect: Rect(x0: 137, z0: 104.5, x1: 210, z1: 136.5), name: "the stair opening"),
        Fixed(rect: Rect(x0: 0, z0: 132.5, x1: 137, z1: 136.5), name: "the half wall"),
        Fixed(rect: Rect(x0: 0, z0: 2, x1: 2.8, z1: 57), name: "the baseboard heater")
    ]
    static func fixed(_ f: Floor) -> [Fixed] { f == .main ? fixedMain : fixedLoft }

    /// Names for the four outer sides: −x, +x, −z, +z.
    static func sideNames(_ f: Floor) -> [String] {
        f == .main ? ["the sofa wall", "the stairs side", "the back wall", "the front wall"]
                   : ["the end wall", "the closet side", "the back wall", "the half wall"]
    }

    /// Room names and inside sizes shown on the plan views, each at a spot that's usually clear floor.
    /// `key` matches `room(_:x:z:)`; `view` is the camera view that looks into it (tap the label to go there).
    struct Room { let key: String; let name: String; let size: String; let x: Double; let z: Double; var view: String? = nil }
    static let roomsMain: [Room] = [
        Room(key: "living", name: "Living room", size: "14′ 10″ × 10′ 9½″", x: 104, z: 117, view: "living"),
        Room(key: "dining", name: "Dining", size: "8′ 0½″ × 8′ 4″", x: 75, z: 31, view: "dining"),
        Room(key: "kitchen", name: "Kitchen", size: "5′ 1″ × 6′ 3″", x: 154, z: 62, view: "kitchen"),
        Room(key: "closet", name: "Closet", size: "2′ 2″ × 5′ 8″", x: 13, z: 60)
    ]
    static let roomsLoft: [Room] = [
        Room(key: "bedroom", name: "Bedroom", size: "10′ 6½″ × 11′ 0½″", x: 66, z: 99, view: "bed"),
        Room(key: "bath", name: "Bath", size: "4′ 11″ × 8′ 8″", x: 181, z: 52),
        Room(key: "loft closet", name: "Closet", size: "2′ 0½″ × 5′ 10″", x: 139, z: 22)
    ]
    static func rooms(_ f: Floor) -> [Room] { f == .main ? roomsMain : roomsLoft }

    /// Which room a spot is in (the kitchen wall and the closet walls are the dividing lines).
    static func room(_ f: Floor, x: Double, z: Double) -> String {
        if f == .loft { return x > 151 && z < 104 ? "bath" : (x > 126.5 && z < 70 ? "loft closet" : "bedroom") }
        if z >= 102 { return "living" }
        if x < 27.5 && z < 70 { return "closet" }
        return x >= 124 ? "kitchen" : "dining"
    }

    struct Wall { let x1, z1, x2, z2, nx, nz: Double }
    static let wallsMain: [Wall] = [
        Wall(x1: 0, z1: 0, x2: 210, z2: 0, nx: 0, nz: 1), Wall(x1: 0, z1: 234, x2: 210, z2: 234, nx: 0, nz: -1),
        Wall(x1: 0, z1: 0, x2: 0, z2: 234, nx: 1, nz: 0), Wall(x1: 210, z1: 0, x2: 210, z2: 234, nx: -1, nz: 0),
        Wall(x1: 0, z1: 71.5, x2: 26, z2: 71.5, nx: 0, nz: 1), Wall(x1: 27.5, z1: 0, x2: 27.5, z2: 68, nx: 1, nz: 0),
        Wall(x1: 124, z1: 104.5, x2: 178, z2: 104.5, nx: 0, nz: 1)
    ]
    static let wallsLoft: [Wall] = [
        Wall(x1: 0, z1: 0, x2: 126.5, z2: 0, nx: 0, nz: 1), Wall(x1: 0, z1: 0, x2: 0, z2: 132.5, nx: 1, nz: 0),
        Wall(x1: 126.5, z1: 0, x2: 126.5, z2: 70, nx: -1, nz: 0), Wall(x1: 126.5, z1: 70, x2: 151, z2: 70, nx: 0, nz: 1),
        Wall(x1: 151, z1: 70, x2: 151, z2: 104, nx: -1, nz: 0), Wall(x1: 151, z1: 104, x2: 210, z2: 104, nx: 0, nz: 1),
        Wall(x1: 151.5, z1: 0, x2: 151.5, z2: 104, nx: 1, nz: 0), Wall(x1: 0, z1: 132.5, x2: 137, z2: 132.5, nx: 0, nz: -1)
    ]
    static func walls(_ f: Floor) -> [Wall] { f == .main ? wallsMain : wallsLoft }

    struct FixedLoad { let name: String; let floor: Floor; let x: Double; let z: Double; let watts: Double }
    static let fixedLoads: [FixedLoad] = [
        FixedLoad(name: "Living room wall AC", floor: .main, x: 118, z: 234, watts: 900),
        FixedLoad(name: "Loft wall AC", floor: .loft, x: 0, z: 20, watts: 700),
        FixedLoad(name: "Fridge", floor: .main, x: 195, z: 88, watts: 150)
    ]

    /// Outlets, jacks and switches read off the move-in photos. `guess` marks the two seen only partly.
    static func defaultOutlets() -> [Outlet] {
        func o(_ f: Floor, _ x: Double, _ z: Double, _ h: Double, _ k: OutletKind, _ l: String, _ g: Bool = false) -> Outlet {
            var out = Outlet(id: newID("o"), floor: f, x: x, z: z, h: h, kind: k, label: l, guess: g)
            snap(&out, x: x, z: z)
            return out
        }
        return [
            o(.main, 92, 0, 14, .gfci, "Dining wall, by the kitchen"), o(.main, 7, 71.5, 14, .outlet, "Closet side wall"),
            o(.main, 172, 25, 44, .outlet, "Kitchen counter, back"), o(.main, 210, 32, 44, .gfci, "Kitchen counter, by the sink"),
            o(.main, 210, 88, 40, .outlet, "Behind the fridge", true),
            o(.main, 160, 104.5, 14, .outlet, "Stair wall, TV corner"), o(.main, 160, 104.5, 48, .sw, "Light switch, stair wall"),
            o(.main, 150, 234, 14, .outlet, "Front wall, left of the AC"), o(.main, 166, 234, 48, .sw, "Switches by the front door"),
            o(.main, 30, 234, 14, .outlet, "Front wall, sofa corner"), o(.main, 6, 234, 14, .outlet, "Front wall, in the corner"),
            o(.loft, 0, 71, 12, .outlet, "End wall, under the window"), o(.loft, 0, 91, 12, .outlet, "End wall, desk side"),
            o(.loft, 58, 0, 14, .outlet, "Back wall, behind the bed"), o(.loft, 135, 70, 12, .data, "Phone / data jack"),
            o(.loft, 151.5, 62, 44, .outlet, "Bathroom, beside the door", true)
        ]
    }

    /// Puts an outlet on the nearest wall face.
    static func snap(_ o: inout Outlet, x: Double, z: Double) {
        var best: (Double, Double, Double, Wall)?
        for w in walls(o.floor) {
            let dx = w.x2 - w.x1, dz = w.z2 - w.z1, len = dx * dx + dz * dz
            let t = max(0, min(1, ((x - w.x1) * dx + (z - w.z1) * dz) / len))
            let px = w.x1 + t * dx, pz = w.z1 + t * dz, d = hypot(px - x, pz - z)
            if best == nil || d < best!.0 { best = (d, px, pz, w) }
        }
        guard let b = best else { return }
        o.x = (b.1 * 2).rounded() / 2
        o.z = (b.2 * 2).rounded() / 2
        o.nx = b.3.nx
        o.nz = b.3.nz
    }
}

/// Layout checks for one piece, given the part sizes from the catalog.
struct Rules {
    let catalog: Catalog

    func info(_ p: Piece) -> ModelInfo? { catalog.info[p.model] }

    /// Footprint rectangles on the floor (axis-aligned boxes around each rotated part).
    func rects(_ p: Piece) -> [Rect] {
        guard let inf = info(p) else { return [Rect(x0: p.x - 12, z0: p.z - 12, x1: p.x + 12, z1: p.z + 12)] }
        let a = p.rot * .pi / 180, c = cos(a), s = sin(a)
        return inf.fp.map { f in
            let corners = [(f.x0, f.z0), (f.x1, f.z0), (f.x0, f.z1), (f.x1, f.z1)].map { q -> (Double, Double) in
                let x = q.0 * p.sx, z = q.1 * p.sz
                return (p.x + x * c - z * s, p.z + x * s + z * c)
            }
            return Rect(x0: corners.map(\.0).min()!, z0: corners.map(\.1).min()!, x1: corners.map(\.0).max()!, z1: corners.map(\.1).max()!)
        }
    }

    func hull(_ p: Piece) -> Rect { rects(p).dropFirst().reduce(rects(p)[0]) { $0.union($1) } }

    func size(_ p: Piece) -> (w: Double, d: Double, h: Double) {
        guard let i = info(p) else { return (24, 24, 24) }
        return (i.w * p.sx, i.d * p.sz, i.h * p.sy)
    }

    private func blocks(_ p: Piece) -> Bool { p.blocksFloor }

    /// The room a piece stands in, by the middle of its footprint.
    func room(_ p: Piece) -> String {
        let h = hull(p)
        return Plan.room(p.floor, x: h.cx, z: h.cz)
    }

    static func isSeat(_ p: Piece) -> Bool {
        let n = p.name.lowercased()
        return n.contains("chair") || n.contains("stool")
    }

    /// A table or desk (something chairs tuck under).
    static func isTop(_ p: Piece) -> Bool {
        let n = p.name.lowercased()
        return (n.contains("table") || n.contains("desk")) && !isSeat(p)
    }

    /// How far a chair may reach under a table or desk and still count as tucked in.
    static let tuckDepth: Double = 16.5

    /// A chair tucked a little way under a table or desk doesn't count as bumping it. One shoved right through it does.
    private func tucks(_ a: Piece, _ b: Piece) -> Bool {
        guard (Rules.isSeat(a) && Rules.isTop(b)) || (Rules.isSeat(b) && Rules.isTop(a)) else { return false }
        let ha = hull(a), hb = hull(b)
        let ow = min(ha.x1, hb.x1) - max(ha.x0, hb.x0), od = min(ha.z1, hb.z1) - max(ha.z0, hb.z0)
        return min(ow, od) <= Rules.tuckDepth
    }

    /// Chairs and stools tucked against this table or desk: they move with it.
    func followers(of p: Piece, in layout: Layout) -> [String] {
        guard Rules.isTop(p) else { return [] }
        let h = hull(p), grown = Rect(x0: h.x0 - 8, z0: h.z0 - 8, x1: h.x1 + 8, z1: h.z1 + 8)
        return layout.pieces.filter { $0.id != p.id && $0.floor == p.floor && Rules.isSeat($0) && hull($0).overlaps(grown, tol: 0) }.map(\.id)
    }

    /// The table or desk a seat is tucked to, if any.
    func leader(of p: Piece, in layout: Layout) -> Piece? {
        guard Rules.isSeat(p) else { return nil }
        return layout.pieces.first { $0.floor == p.floor && Rules.isTop($0) && followers(of: $0, in: layout).contains(p.id) }
    }

    static func niceName(_ n: String) -> String {
        let chars = Array(n)
        if chars.count > 1, chars[1].isLowercase { return "the " + n.prefix(1).lowercased() + n.dropFirst() }
        return "the " + n
    }

    /// What this piece bumps into, by name.
    func clashes(_ p: Piece, in layout: Layout) -> [String] {
        var out: [String] = []
        if p.ignoresBumps { return out }
        let R = rects(p)
        for f in Plan.fixed(p.floor) where R.contains(where: { $0.overlaps(f.rect) }) && !out.contains(f.name) { out.append(f.name) }
        if p.kind != "wall" {
            for q in layout.pieces where q.id != p.id && q.floor == p.floor && blocks(q) && !tucks(p, q) {
                let R2 = rects(q)
                if R.contains(where: { a in R2.contains(where: { a.overlaps($0) }) }) { out.append(Rules.niceName(q.name)) }
            }
        }
        let h = hull(p), B = Plan.bound(p.floor)
        if h.x0 < B.x0 - 0.5 || h.z0 < B.z0 - 0.5 || h.x1 > B.x1 + 0.5 || h.z1 > B.z1 + 0.5 { out.append("the wall") }
        return out
    }

    /// The nearest spot to where `p` is that doesn't bump into anything (tried in rings 4″ apart, out to 10 ft).
    /// Used when a piece is added or brought to another floor, so it never lands on top of what's already there.
    func freeSpot(_ p: Piece, in layout: Layout) -> Piece {
        if p.ignoresBumps || p.kind == "wall" { return p }
        var others = layout
        others.pieces.removeAll { $0.id == p.id }
        func free(_ q: Piece) -> Bool {
            guard clashes(q, in: others).isEmpty else { return false }
            // not half under a table either, or with a chair half under it
            let h = hull(q)
            return !others.pieces.contains { o in
                o.floor == q.floor && o.blocksFloor && ((Rules.isSeat(q) && Rules.isTop(o)) || (Rules.isTop(q) && Rules.isSeat(o))) && hull(o).overlaps(h)
            }
        }
        if free(p) { return p }
        var r = 4.0
        while r <= 120 {
            let n = max(8, Int(r * 0.6))
            for k in 0..<n {
                let a = Double(k) / Double(n) * 2 * .pi
                var q = p
                q.x += cos(a) * r
                q.z += sin(a) * r
                clamp(&q)
                if free(q) { return q }
            }
            r += 4
        }
        return p
    }

    /// Keeps the piece inside the floor.
    func clamp(_ p: inout Piece) {
        let h = hull(p), B = Plan.bound(p.floor)
        if h.w < B.w { if h.x0 < B.x0 { p.x += B.x0 - h.x0 } else if h.x1 > B.x1 { p.x -= h.x1 - B.x1 } }
        if h.d < B.d { if h.z0 < B.z0 { p.z += B.z0 - h.z0 } else if h.z1 > B.z1 { p.z -= h.z1 - B.z1 } }
    }

    struct Gap { let dir: Int; let dist: Double; let name: String; let from: (Double, Double); let to: (Double, Double) }

    private func obstacles(_ p: Piece, in layout: Layout) -> [(Rect, String)] {
        var obs = Plan.fixed(p.floor).map { ($0.rect, $0.name) }
        for q in layout.pieces where q.id != p.id && q.floor == p.floor && blocks(q) {
            for r in rects(q) { obs.append((r, Rules.niceName(q.name))) }
        }
        return obs
    }

    /// Clear space on each side: 0 = toward x=0, 1 = toward +x, 2 = toward the back, 3 = toward the front.
    func clearances(_ p: Piece, in layout: Layout) -> [Gap] {
        let A = hull(p), B = Plan.bound(p.floor), names = Plan.sideNames(p.floor)
        var g: [(Double, String)] = [(A.x0 - B.x0, names[0]), (B.x1 - A.x1, names[1]), (A.z0 - B.z0, names[2]), (B.z1 - A.z1, names[3])]
        for (o, name) in obstacles(p, in: layout) {
            let zo = o.z0 < A.z1 - 0.5 && o.z1 > A.z0 + 0.5, xo = o.x0 < A.x1 - 0.5 && o.x1 > A.x0 + 0.5
            if zo && o.x1 <= A.x0 + 0.5 && A.x0 - o.x1 < g[0].0 { g[0] = (A.x0 - o.x1, name) }
            if zo && o.x0 >= A.x1 - 0.5 && o.x0 - A.x1 < g[1].0 { g[1] = (o.x0 - A.x1, name) }
            if xo && o.z1 <= A.z0 + 0.5 && A.z0 - o.z1 < g[2].0 { g[2] = (A.z0 - o.z1, name) }
            if xo && o.z0 >= A.z1 - 0.5 && o.z0 - A.z1 < g[3].0 { g[3] = (o.z0 - A.z1, name) }
        }
        let cx = A.cx, cz = A.cz
        return [
            Gap(dir: 0, dist: max(0, g[0].0), name: g[0].1, from: (A.x0, cz), to: (A.x0 - max(0, g[0].0), cz)),
            Gap(dir: 1, dist: max(0, g[1].0), name: g[1].1, from: (A.x1, cz), to: (A.x1 + max(0, g[1].0), cz)),
            Gap(dir: 2, dist: max(0, g[2].0), name: g[2].1, from: (cx, A.z0), to: (cx, A.z0 - max(0, g[2].0))),
            Gap(dir: 3, dist: max(0, g[3].0), name: g[3].1, from: (cx, A.z1), to: (cx, A.z1 + max(0, g[3].0)))
        ]
    }

    /// Pulls a piece flush against a nearby wall or piece (within `reach` inches). Returns true when it snapped.
    @discardableResult
    func snap(_ p: inout Piece, in layout: Layout, reach: Double = 4) -> Bool {
        if p.ignoresBumps { return false }
        let A = hull(p), B = Plan.bound(p.floor)
        var bestX: Double?, bestZ: Double?
        func tryX(_ d: Double) { if abs(d) < reach, bestX == nil || abs(d) < abs(bestX!) { bestX = d } }
        func tryZ(_ d: Double) { if abs(d) < reach, bestZ == nil || abs(d) < abs(bestZ!) { bestZ = d } }
        tryX(B.x0 - A.x0); tryX(B.x1 - A.x1); tryZ(B.z0 - A.z0); tryZ(B.z1 - A.z1)
        for (o, _) in obstacles(p, in: layout) {
            let zo = o.z0 < A.z1 - 0.5 && o.z1 > A.z0 + 0.5, xo = o.x0 < A.x1 - 0.5 && o.x1 > A.x0 + 0.5
            if zo { tryX(o.x1 - A.x0); tryX(o.x0 - A.x1) }
            if xo { tryZ(o.z1 - A.z0); tryZ(o.z0 - A.z1) }
        }
        if let dx = bestX { p.x += dx }
        if let dz = bestZ { p.z += dz }
        return bestX != nil || bestZ != nil
    }

    /// A line through the middles of two pieces that have been lined up. `alongZ`: the line runs front to back (they share
    /// an x); otherwise it runs across the room (they share a z). `a` to `b` spans both pieces.
    struct Guide: Equatable {
        let alongZ: Bool
        let ax, az, bx, bz: Double
    }

    /// Dragging: lines the middle of a piece up with the middle of something it's on or next to (the coffee table with the
    /// sofa, a rug with the bed, a chair with the one beside it) once it's within `reach` inches of lined up. Only in a
    /// direction that didn't just snap flush to an edge (`freeX`, `freeZ`).
    func align(_ p: inout Piece, in layout: Layout, freeX: Bool, freeZ: Bool, reach: Double = 2.5) -> [Guide] {
        if p.kind == "scale" || p.kind == "wall" || p.kind == "plant" || !(freeX || freeZ) { return [] }
        let A = hull(p)
        var bestX: (d: Double, h: Rect)?, bestZ: (d: Double, h: Rect)?
        for q in layout.pieces where q.id != p.id && q.floor == p.floor && q.kind != "scale" && q.kind != "wall" && q.kind != "plant" {
            let h = hull(q)
            // only what it's on or beside: nothing more than four feet off
            let gx = max(0, max(h.x0 - A.x1, A.x0 - h.x1)), gz = max(0, max(h.z0 - A.z1, A.z0 - h.z1))
            if hypot(gx, gz) > 48 { continue }
            let dx = h.cx - A.cx, dz = h.cz - A.cz
            if freeX, abs(dx) < reach, bestX == nil || abs(dx) < abs(bestX!.d) { bestX = (dx, h) }
            if freeZ, abs(dz) < reach, bestZ == nil || abs(dz) < abs(bestZ!.d) { bestZ = (dz, h) }
        }
        if let b = bestX { p.x += b.d }
        if let b = bestZ { p.z += b.d }
        let N = hull(p)
        var out: [Guide] = []
        if let b = bestX { out.append(Guide(alongZ: true, ax: N.cx, az: min(N.z0, b.h.z0), bx: N.cx, bz: max(N.z1, b.h.z1))) }
        if let b = bestZ { out.append(Guide(alongZ: false, ax: min(N.x0, b.h.x0), az: N.cz, bx: max(N.x1, b.h.x1), bz: N.cz)) }
        return out
    }

    /// True while a piece is still where a guide lined it up (the keep-clear step can move it off again).
    func holds(_ g: Guide, for p: Piece) -> Bool {
        let h = hull(p)
        return g.alongZ ? abs(h.cx - g.ax) < 0.05 : abs(h.cz - g.az) < 0.05
    }

    /// Dragging: keeps a piece out of whatever the finger would push it into. If where the finger has it overlaps a wall,
    /// a counter or another piece, it goes to the nearest spot that doesn't: first by sliding one way (so it stops against
    /// the thing and runs along it, and hops to the far side once the finger is past the middle), then both ways (into a
    /// corner). What a piece may sit in stays allowed: a chair goes under its table as far as a chair goes (`tuckDepth`),
    /// a rug lies under anything, a wall-hung piece hangs over furniture. Returns true if the piece was moved. If there's
    /// no clear spot within `reach` inches (boxed in), it's left where the finger put it and the fit check says what it's
    /// on top of, as before.
    @discardableResult
    func keepClear(_ p: inout Piece, in layout: Layout, reach: Double = 72) -> Bool {
        if p.ignoresBumps || clashes(p, in: layout).isEmpty { return false }
        let R = rects(p), B = Plan.bound(p.floor)
        // everything the piece can't be inside
        var obs: [Rect] = Plan.fixed(p.floor).map(\.rect)
        if p.kind != "wall" {
            for q in layout.pieces where q.id != p.id && q.floor == p.floor && blocks(q) {
                if Rules.isSeat(p) && Rules.isTop(q) {
                    // a chair may go under a table's edge: only the middle of the top, past a chair's reach, is out of bounds
                    let h = hull(q), ix = min(Rules.tuckDepth - 0.5, h.w / 2 - 0.5), iz = min(Rules.tuckDepth - 0.5, h.d / 2 - 0.5)
                    obs.append(Rect(x0: h.x0 + ix, z0: h.z0 + iz, x1: h.x1 - ix, z1: h.z1 - iz))
                } else {
                    obs.append(contentsOf: rects(q))
                }
            }
        }
        func free(_ dx: Double, _ dz: Double) -> Bool {
            for a in R {
                let m = Rect(x0: a.x0 + dx, z0: a.z0 + dz, x1: a.x1 + dx, z1: a.z1 + dz)
                if m.x0 < B.x0 - 0.5 || m.z0 < B.z0 - 0.5 || m.x1 > B.x1 + 0.5 || m.z1 > B.z1 + 0.5 { return false }
                for o in obs where m.overlaps(o) { return false }
            }
            return true
        }
        // the only moves worth trying: those that bring an edge of the piece flush with a wall or with something in the way
        var xs: [Double] = [], zs: [Double] = []
        for a in R {
            xs += [B.x0 - a.x0, B.x1 - a.x1]; zs += [B.z0 - a.z0, B.z1 - a.z1]
            for o in obs {
                xs += [o.x0 - a.x1 - 0.02, o.x1 - a.x0 + 0.02]
                zs += [o.z0 - a.z1 - 0.02, o.z1 - a.z0 + 0.02]
            }
        }
        xs = xs.filter { abs($0) <= reach }.sorted { abs($0) < abs($1) }
        zs = zs.filter { abs($0) <= reach }.sorted { abs($0) < abs($1) }
        func settle(_ dx: Double, _ dz: Double) -> Bool {
            guard free(dx, dz) else { return false }
            var q = p
            q.x += dx; q.z += dz
            guard clashes(q, in: layout).isEmpty else { return false }
            p = q
            return true
        }
        // one way: whichever of the two directions is the shorter move comes first
        var one = xs.map { ($0, 0.0) } + zs.map { (0.0, $0) }
        one.sort { abs($0.0) + abs($0.1) < abs($1.0) + abs($1.1) }
        for c in one where settle(c.0, c.1) { return true }
        // both ways, nearest first
        var two: [(Double, Double)] = []
        for dx in xs.prefix(16) { for dz in zs.prefix(16) { two.append((dx, dz)) } }
        two.sort { hypot($0.0, $0.1) < hypot($1.0, $1.1) }
        for c in two where settle(c.0, c.1) { return true }
        return false
    }

    struct Cord { let outlet: Outlet; let length: Double; let from: (Double, Double) }

    /// The nearest powered outlet on the same floor and how much cord it takes.
    func cord(_ p: Piece, in layout: Layout) -> Cord? {
        guard p.watts > 0 else { return nil }
        let A = hull(p)
        var best: Cord?
        for o in layout.outlets where o.floor == p.floor && o.kind.powered {
            let cx = max(A.x0, min(A.x1, o.x)), cz = max(A.z0, min(A.z1, o.z))
            let d = hypot(o.x - cx, o.z - cz) + max(0, o.h - 6)
            if best == nil || d < best!.length { best = Cord(outlet: o, length: d, from: (cx, cz)) }
        }
        return best
    }

    struct Load { var watts: Double = 0; var names: [String] = [] }

    func loads(_ layout: Layout) -> [String: Load] {
        var L: [String: Load] = [:]
        for p in layout.pieces where p.watts > 0 {
            if let c = cord(p, in: layout) { L[c.outlet.id, default: Load()].watts += p.watts; L[c.outlet.id, default: Load()].names.append(p.name) }
        }
        for f in Plan.fixedLoads {
            var best: (Double, Outlet)?
            for o in layout.outlets where o.floor == f.floor && o.kind.powered {
                let d = hypot(o.x - f.x, o.z - f.z)
                if best == nil || d < best!.0 { best = (d, o) }
            }
            if let o = best?.1 { L[o.id, default: Load()].watts += f.watts; L[o.id, default: Load()].names.append(f.name) }
        }
        return L
    }
}
