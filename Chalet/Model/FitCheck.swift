import Foundation
#if canImport(simd)
import simd
#endif

/// Real-life checks for a layout: the front door swing, the bottom of the stairs, heater and AC clearance,
/// loft headroom, cords and outlet loads, room to sit at tables, standing room at the closets, whether each
/// piece gets through the door and up the stairs, and how wide the walking paths are between the places you go.
struct PinchSide: Equatable {
    /// The piece on this side of a tight spot (nil when it's a wall or a built-in).
    let pieceID: String?
    let rect: Rect
    let name: String
}

struct FitIssue: Identifiable, Equatable {
    enum Level: Int { case problem = 0, warning = 1, note = 2 }
    let id: String
    let level: Level
    let title: String
    let detail: String
    var pieceID: String?
    var outletID: String?
    /// How far it is from fine, in inches: ranks issues and tells whether a fix helped.
    var deficit: Double = 10
    /// Pieces that could move to fix it.
    var movers: [String] = []
    /// The two things on either side of a tight walkway.
    var pinch: [PinchSide] = []
}

struct WalkRoute: Identifiable, Equatable {
    let id: String
    let name: String
    let floor: Floor
    let from: SIMD2<Double>
    let to: SIMD2<Double>
    /// How far from `to` the path may end (so a target inside furniture lands beside it).
    var reach: Int = 14
}

struct RouteResult: Identifiable, Equatable {
    var id: String { route.id }
    let route: WalkRoute
    /// Narrowest clear width along the widest way through, in inches (0 = no way through).
    let width: Double
    /// The path in apartment inches, simplified.
    let path: [SIMD2<Double>]
    /// Clear width along each stretch of the path (one per point: the narrowest spot since the point before).
    var widths: [Double] = []
    /// Where the path is narrowest.
    let pinch: SIMD2<Double>?
}

enum Places {
    /// Entry door: hinges on the stair side at the front wall and swings into the room, about 33″ wide.
    static let doorHinge = SIMD2<Double>(206, 234)
    static let doorLeaf: Double = 33
    /// Floor at the bottom of the stairs that has to stay clear.
    static let stairLanding = Rect(x0: 178, z0: 205.5, x1: 210, z1: 234)
    /// Floor in front of the wall AC that should stay clear of anything taller than a footstool.
    static let acZone = Rect(x0: 103, z0: 208, x1: 133, z1: 226.5)
    /// One step inside the front door (the landing itself is a fixed 28½″ deep).
    static let insideDoor = SIMD2<Double>(166, 216)
    static let topOfStairs = SIMD2<Double>(128, 120)
    static let heaterGap: Double = 6
    static let comfortable: Double = 36
    static let tight: Double = 30
    static let blocked: Double = 22
    static let tol: Double = 0.25
    static let defaultDoor: Double = 33
    static let defaultStairs: Double = 30
    static let heater = "the baseboard heater"

    struct Closet { let id: String; let floor: Floor; let name: String; let face: Double; let z0: Double; let z1: Double; let sign: Double }
    /// Sliding closet doors: the x of the door face, the z span of the doors, and which way the room is.
    static let closets = [
        Closet(id: "closet-main", floor: .main, name: "the closet doors", face: 27.5, z0: 3, z1: 68, sign: 1),
        Closet(id: "closet-loft", floor: .loft, name: "the loft closet doors", face: 126.5, z0: 3, z1: 38, sign: -1)
    ]

    /// Ceiling height above the floor at a point (the roof slopes down toward the front wall).
    static func ceiling(_ f: Floor, z: Double) -> Double {
        let ridge = 186.0, slopeStart = 118.0, front = 90.0
        let roof = z <= slopeStart ? ridge : ridge - (ridge - front) * (z - slopeStart) / (234 - slopeStart)
        if f == .loft { return roof - Plan.loftFloor }
        return z < 132.5 ? Plan.loftFloor - 2 : roof
    }

    static func routes(_ l: Layout, rules: Rules) -> [WalkRoute] {
        func center(_ p: Piece) -> (SIMD2<Double>, Int) {
            let h = rules.hull(p)
            return (SIMD2(h.cx, h.cz), Int(max(h.w, h.d) / 2 + 16))
        }
        var r: [WalkRoute] = [
            WalkRoute(id: "door-kitchen", name: "Front door → kitchen", floor: .main, from: insideDoor, to: SIMD2(150, 55)),
            WalkRoute(id: "door-sofa", name: "Front door → living room", floor: .main, from: insideDoor, to: SIMD2(95, 178), reach: 30)
        ]
        let mainPieces = l.pieces.filter { $0.floor == .main }, loftPieces = l.pieces.filter { $0.floor == .loft }
        if let t = mainPieces.first(where: { $0.name.lowercased().contains("dining table") })
            ?? mainPieces.first(where: { Rules.isTop($0) && !rules.followers(of: $0, in: l).isEmpty }) {
            let c = center(t)
            r.append(WalkRoute(id: "door-dining", name: "Front door → dining table", floor: .main, from: insideDoor, to: c.0, reach: c.1))
        }
        r.append(WalkRoute(id: "door-closet", name: "Front door → closet", floor: .main, from: insideDoor, to: SIMD2(40, 34)))
        if let d = loftPieces.first(where: { Rules.isTop($0) && $0.name.lowercased().contains("desk") }) {
            // to the desk chair itself when there is one: that's where you have to get to
            if let cid = rules.followers(of: d, in: l).first, let chair = l.piece(cid) {
                let h = rules.hull(chair)
                r.append(WalkRoute(id: "stairs-desk", name: "Top of stairs → desk", floor: .loft, from: topOfStairs, to: SIMD2(h.cx, h.cz), reach: 20))
            } else {
                let c = center(d)
                r.append(WalkRoute(id: "stairs-desk", name: "Top of stairs → desk", floor: .loft, from: topOfStairs, to: c.0, reach: c.1))
            }
        }
        r.append(WalkRoute(id: "stairs-closet", name: "Top of stairs → loft closet", floor: .loft, from: topOfStairs, to: SIMD2(112, 36)))
        r.append(WalkRoute(id: "stairs-bath", name: "Top of stairs → bathroom", floor: .loft, from: topOfStairs, to: SIMD2(145, 87)))
        // getting into bed: a spot beside each long side of the bed
        if let bed = loftPieces.first(where: { $0.name.lowercased().contains("bed") }) {
            let h = rules.hull(bed), long = h.d >= h.w
            let a = long ? SIMD2(h.x0 - 9, h.cz) : SIMD2(h.cx, h.z0 - 9)
            let b = long ? SIMD2(h.x1 + 9, h.cz) : SIMD2(h.cx, h.z1 + 9)
            r.append(WalkRoute(id: "bed-a", name: "Top of stairs → bed, \(long ? "left" : "back") side", floor: .loft, from: topOfStairs, to: a))
            r.append(WalkRoute(id: "bed-b", name: "Top of stairs → bed, \(long ? "right" : "front") side", floor: .loft, from: topOfStairs, to: b))
        }
        return r
    }
}

func rectGap(_ a: Rect, _ b: Rect) -> Double {
    hypot(max(0, a.x0 - b.x1, b.x0 - a.x1), max(0, a.z0 - b.z1, b.z0 - a.z1))
}

/// A max-heap for the walkway search. Each entry packs (how open the cell is, cell number) into one integer,
/// so the heap is a single flat array and comparing two entries is one integer compare.
private struct OpenHeap {
    private var items: [UInt64] = []
    var isEmpty: Bool { items.isEmpty }

    init(capacity: Int) { items.reserveCapacity(capacity) }

    static func pack(_ key: Float, _ cell: Int) -> UInt64 {
        let q = UInt64(max(0, min(4_000_000, (key + 8) * 4096)))
        return (q << 32) | UInt64(cell)
    }

    mutating func push(_ v: UInt64) {
        items.append(v)
        items.withUnsafeMutableBufferPointer { a in
            var i = a.count - 1
            while i > 0 {
                let p = (i - 1) >> 1
                if a[p] >= v { break }
                a[i] = a[p]
                i = p
            }
            a[i] = v
        }
    }

    /// Removes the most open entry and returns its cell number.
    mutating func pop() -> Int {
        let top = items[0]
        let last = items.removeLast()
        let n = items.count
        if n > 0 {
            items.withUnsafeMutableBufferPointer { a in
                var i = 0
                while true {
                    var c = 2 * i + 1
                    if c >= n { break }
                    if c + 1 < n && a[c + 1] > a[c] { c += 1 }
                    if a[c] <= last { break }
                    a[i] = a[c]
                    i = c
                }
                a[i] = last
            }
        }
        return Int(top & 0xFFFF_FFFF)
    }
}

/// A 1-inch grid over one floor: how far each spot is from the nearest wall or furniture.
final class ClearanceGrid {
    let floor: Floor
    let w: Int, h: Int
    let bound: Rect
    private(set) var dist: [Float]

    init(layout: Layout, rules: Rules, floor: Floor) {
        let B = Plan.bound(floor)
        let w = Int(B.w.rounded(.up)), h = Int(B.d.rounded(.up))
        var d = [Float](repeating: 1e6, count: w * h)
        func block(_ r: Rect) {
            let x0 = max(0, Int(r.x0.rounded(.down))), x1 = min(w - 1, Int(r.x1.rounded(.up)) - 1)
            let z0 = max(0, Int(r.z0.rounded(.down))), z1 = min(h - 1, Int(r.z1.rounded(.up)) - 1)
            guard x0 <= x1, z0 <= z1 else { return }
            for z in z0...z1 { for x in x0...x1 { d[z * w + x] = 0 } }
        }
        for f in Plan.fixed(floor) { block(f.rect) }
        for p in layout.pieces where p.floor == floor && p.blocksFloor {
            for r in rules.rects(p) { block(r) }
        }
        // chamfer distance transform; the outer walls count as obstacles
        let s: Float = 1, dg: Float = 1.4142
        func at(_ x: Int, _ z: Int) -> Float { (x < 0 || z < 0 || x >= w || z >= h) ? 0 : d[z * w + x] }
        for z in 0..<h {
            for x in 0..<w where d[z * w + x] > 0 {
                var v = min(d[z * w + x], at(x - 1, z) + s, at(x, z - 1) + s, at(x - 1, z - 1) + dg, at(x + 1, z - 1) + dg)
                if x == 0 || z == 0 || x == w - 1 || z == h - 1 { v = min(v, 0.5) }
                d[z * w + x] = v
            }
        }
        for z in stride(from: h - 1, through: 0, by: -1) {
            for x in stride(from: w - 1, through: 0, by: -1) where d[z * w + x] > 0 {
                d[z * w + x] = min(d[z * w + x], at(x + 1, z) + s, at(x, z + 1) + s, at(x + 1, z + 1) + dg, at(x - 1, z + 1) + dg)
            }
        }
        self.floor = floor
        self.bound = B
        self.w = w
        self.h = h
        self.dist = d
    }

    func clearance(_ p: SIMD2<Double>) -> Double {
        let x = Int(p.x - bound.x0), z = Int(p.y - bound.z0)
        guard x >= 0, z >= 0, x < w, z < h else { return 0 }
        return Double(dist[z * w + x])
    }

    /// The most open spot within `reach` inches, so a target inside furniture still lands somewhere reachable.
    private func openSpot(near p: SIMD2<Double>, reach: Int) -> Int? {
        let cx = Int(p.x - bound.x0), cz = Int(p.y - bound.z0)
        let zLo = max(0, cz - reach), zHi = min(h - 1, cz + reach), xLo = max(0, cx - reach), xHi = min(w - 1, cx + reach)
        guard zLo <= zHi, xLo <= xHi else { return nil }
        var best: (Float, Int)?
        for z in zLo...zHi {
            for x in xLo...xHi {
                let v = dist[z * w + x]
                let score = v - Float(hypot(Double(x - cx), Double(z - cz))) * 0.35
                if v > 3, best == nil || score > best!.0 { best = (score, z * w + x) }
            }
        }
        return best?.1
    }

    /// Widest way from one spot to another. It grows outward from the start, always stepping to the most open
    /// spot on its edge, so the path runs down the middle of the free space and its tightest cell is the real bottleneck.
    func widestPath(_ route: WalkRoute) -> RouteResult {
        let none = RouteResult(route: route, width: 0, path: [], pinch: nil)
        guard let a = openSpot(near: route.from, reach: 14), let b = openSpot(near: route.to, reach: route.reach) else { return none }
        let w = self.w, h = self.h
        var prev = [Int32](repeating: -1, count: w * h)
        prev[a] = Int32(a)
        var heap = OpenHeap(capacity: 4096)
        heap.push(OpenHeap.pack(dist[a], a))
        let bx = Float(b % w), bz = Float(b / w)
        var found = false
        dist.withUnsafeBufferPointer { d in
            prev.withUnsafeMutableBufferPointer { pv in
                while !heap.isEmpty {
                    let c = heap.pop()
                    if c == b { found = true; break }
                    let x = c % w, z = c / w
                    // the four neighbours; a slight pull toward the target keeps the path direct across open floor
                    for k in 0..<4 {
                        let nx = k == 0 ? x + 1 : (k == 1 ? x - 1 : x), nz = k == 2 ? z + 1 : (k == 3 ? z - 1 : z)
                        if nx < 0 || nz < 0 || nx >= w || nz >= h { continue }
                        let n = nz * w + nx
                        if pv[n] == -1 && d[n] > 0 {
                            pv[n] = Int32(c)
                            let ex = Float(nx) - bx, ez = Float(nz) - bz
                            heap.push(OpenHeap.pack(d[n] - 0.001 * (ex * ex + ez * ez).squareRoot(), n))
                        }
                    }
                }
            }
        }
        guard found else { return none }
        var cells = [b], c = b
        while c != a { c = Int(prev[c]); cells.append(c) }
        cells.reverse()
        var minCell = cells[0]
        for cell in cells where dist[cell] < dist[minCell] { minCell = cell }
        func pt(_ c: Int) -> SIMD2<Double> { SIMD2(Double(c % w) + 0.5 + bound.x0, Double(c / w) + 0.5 + bound.z0) }
        var simple: [SIMD2<Double>] = [], widths: [Double] = []
        var narrow = Float.greatestFiniteMagnitude
        for (i, cell) in cells.enumerated() {
            narrow = min(narrow, dist[cell])
            if i % 6 == 0 || i == cells.count - 1 {
                simple.append(pt(cell))
                widths.append(min(60, Double(narrow) * 2))
                narrow = dist[cell]
            }
        }
        return RouteResult(route: route, width: min(60, Double(dist[minCell]) * 2), path: simple, widths: widths, pinch: pt(minCell))
    }
}

struct FitReport: Equatable {
    var issues: [FitIssue] = []
    var routes: [RouteResult] = []
    /// Share of each room's floor not covered by furniture (0…1), keyed like `Plan.room`.
    var openFloor: [String: Double] = [:]
    var problems: Int { issues.filter { $0.level == .problem }.count }
    var warnings: Int { issues.filter { $0.level == .warning }.count }
    func issue(_ id: String) -> FitIssue? { issues.first { $0.id == id } }
    /// The same report without the issues the user accepted.
    func without(_ accepted: Set<String>) -> FitReport {
        var r = self
        r.issues.removeAll { accepted.contains($0.id) }
        return r
    }
    /// One number for "how much is wrong": lets a fix be judged on whether it made things better overall.
    var cost: Double {
        var total = 0.0
        for i in issues {
            switch i.level {
            case .problem: total += 100 + i.deficit
            case .warning: total += 20 + i.deficit
            case .note: break
            }
        }
        return total
    }
}

enum FitCheck {
    struct SeatRoom { let room: Double; let name: String }

    /// Room behind the chairs on each side of a table or desk, measured from its edge (0 = toward x 0, 1 = +x, 2 = back, 3 = front).
    static func seatRooms(_ t: Piece, in l: Layout, rules: Rules) -> [Int: SeatRoom] {
        let th = rules.hull(t)
        var out: [Int: SeatRoom] = [:]
        for cid in rules.followers(of: t, in: l) {
            guard let c = l.piece(cid) else { continue }
            let ch = rules.hull(c)
            let dx = ch.cx - th.cx, dz = ch.cz - th.cz
            let alongX: Bool = abs(dx) / max(1, th.w) > abs(dz) / max(1, th.d)
            var d = 0
            if alongX { d = dx > 0 ? 1 : 0 } else { d = dz > 0 ? 3 : 2 }
            let gap = rules.clearances(c, in: l)[d]
            let stick = [th.x0 - ch.x0, ch.x1 - th.x1, th.z0 - ch.z0, ch.z1 - th.z1][d]
            let room = max(0, stick) + gap.dist
            if let old = out[d], old.room <= room { continue }
            out[d] = SeatRoom(room: room, name: gap.name)
        }
        return out
    }

    /// The two things on either side of a tight spot.
    static func pinchSides(at pin: SIMD2<Double>, in l: Layout, rules: Rules, floor f: Floor) -> [PinchSide] {
        let B = Plan.bound(f), n = Plan.sideNames(f)
        var obs: [PinchSide] = [
            PinchSide(pieceID: nil, rect: Rect(x0: B.x0 - 1, z0: B.z0, x1: B.x0, z1: B.z1), name: n[0]),
            PinchSide(pieceID: nil, rect: Rect(x0: B.x1, z0: B.z0, x1: B.x1 + 1, z1: B.z1), name: n[1]),
            PinchSide(pieceID: nil, rect: Rect(x0: B.x0, z0: B.z0 - 1, x1: B.x1, z1: B.z0), name: n[2]),
            PinchSide(pieceID: nil, rect: Rect(x0: B.x0, z0: B.z1, x1: B.x1, z1: B.z1 + 1), name: n[3])
        ]
        obs += Plan.fixed(f).map { PinchSide(pieceID: nil, rect: $0.rect, name: $0.name) }
        for q in l.pieces where q.floor == f && q.blocksFloor {
            for r in rules.rects(q) { obs.append(PinchSide(pieceID: q.id, rect: r, name: Rules.niceName(q.name))) }
        }
        struct Near { let d: Double; let v: SIMD2<Double>; let side: PinchSide }
        let sorted: [Near] = obs.map { side in
            let r = side.rect
            let cx = max(r.x0, min(r.x1, pin.x)), cz = max(r.z0, min(r.z1, pin.y))
            return Near(d: hypot(pin.x - cx, pin.y - cz), v: SIMD2(cx - pin.x, cz - pin.y), side: side)
        }.sorted { $0.d < $1.d }
        guard let first = sorted.first else { return [] }
        var out = [first.side]
        let l1 = max(1e-6, simd_length(first.v))
        for other in sorted.dropFirst() {
            if other.side.pieceID == first.side.pieceID && (other.side.pieceID != nil || other.side.name == first.side.name) { continue }
            let l2 = max(1e-6, simd_length(other.v))
            if simd_dot(first.v, other.v) / (l1 * l2) < -0.2 {
                out.append(other.side)
                break
            }
        }
        return out
    }

    static func touchesDoorSwing(_ r: Rect) -> Bool {
        let hx = Places.doorHinge.x, hz = Places.doorHinge.y, rad = Places.doorLeaf
        // only the part of the rectangle in front of the hinge (toward the room) counts
        let x0 = max(r.x0, hx - rad), x1 = min(r.x1, hx), z0 = max(r.z0, hz - rad), z1 = min(r.z1, hz)
        guard x0 < x1, z0 < z1 else { return false }
        let cx = max(x0, min(hx, x1)), cz = max(z0, min(hz, z1))
        return hypot(cx - hx, cz - hz) < rad - 0.5
    }

    // MARK: keeping the view of the TV clear

    static let viewSeats = ["sofa", "sectional", "loveseat", "armchair", "recliner"]
    /// Anything taller than this between the seats and the TV hides part of the screen.
    static let viewHeight: Double = 42

    static func isTV(_ p: Piece) -> Bool {
        p.name.uppercased().split(whereSeparator: { !$0.isLetter }).contains("TV")
    }

    static func isViewSeat(_ p: Piece) -> Bool {
        let n = p.name.lowercased()
        return viewSeats.contains { n.contains($0) }
    }

    /// The seat people watch a TV from: the nearest sofa or armchair on its floor.
    static func tvSeat(_ tv: Piece, in l: Layout, rules: Rules) -> Piece? {
        let th = rules.hull(tv)
        return l.pieces.filter { $0.floor == tv.floor && $0.id != tv.id && isViewSeat($0) }
            .min { rectGap(rules.hull($0), th) < rectGap(rules.hull($1), th) }
    }

    struct ViewZone: Equatable { let rect: Rect; let tv: String; let seat: String }

    /// The strip of floor between each TV and the seat that faces it, as wide as the TV.
    static func viewZones(_ l: Layout, rules: Rules, floor: Floor) -> [ViewZone] {
        var out: [ViewZone] = []
        for tv in l.pieces where tv.floor == floor && isTV(tv) {
            guard let seat = tvSeat(tv, in: l, rules: rules) else { continue }
            let th = rules.hull(tv), sh = rules.hull(seat)
            var r: Rect?
            if sh.x1 <= th.x0 { r = Rect(x0: sh.x1, z0: th.z0, x1: th.x0, z1: th.z1) }
            else if sh.x0 >= th.x1 { r = Rect(x0: th.x1, z0: th.z0, x1: sh.x0, z1: th.z1) }
            else if sh.z1 <= th.z0 { r = Rect(x0: th.x0, z0: sh.z1, x1: th.x1, z1: th.z0) }
            else if sh.z0 >= th.z1 { r = Rect(x0: th.x0, z0: th.z1, x1: th.x1, z1: sh.z0) }
            if let r { out.append(ViewZone(rect: r, tv: tv.id, seat: seat.id)) }
        }
        return out
    }

    /// The zone a piece stands in, if it's tall enough to hide part of that TV.
    static func blockedView(_ p: Piece, rules: Rules, zones: [ViewZone]) -> ViewZone? {
        guard !zones.isEmpty, p.blocksFloor, rules.size(p).h > viewHeight else { return nil }
        let rs = rules.rects(p)
        return zones.first { z in z.tv != p.id && z.seat != p.id && rs.contains { $0.overlaps(z.rect, tol: 0.2) } }
    }

    static func heaterRects(_ f: Floor) -> [Rect] { Plan.fixed(f).filter { $0.name == Places.heater }.map(\.rect) }

    static func run(_ l: Layout, rules: Rules, floors: Set<Floor> = [.main, .loft]) -> FitReport {
        var out = FitReport()
        func add(_ level: FitIssue.Level, _ id: String, _ title: String, _ detail: String, piece: String? = nil, outlet: String? = nil,
                 deficit: Double = 10, movers: [String] = [], pinch: [PinchSide] = []) {
            out.issues.append(FitIssue(id: id, level: level, title: title, detail: detail, pieceID: piece, outletID: outlet,
                                       deficit: deficit, movers: movers, pinch: pinch))
        }
        let door = l.doorWidth ?? Places.defaultDoor, stairs = l.stairWidth ?? Places.defaultStairs
        var zones: [Floor: [ViewZone]] = [:]
        for f in floors { zones[f] = viewZones(l, rules: rules, floor: f) }
        for p in l.pieces where floors.contains(p.floor) {
            let rs = rules.rects(p), hull = rules.hull(p), size = rules.size(p)
            // bumps (heaters reported on their own)
            let hits = rules.clashes(p, in: l).filter { $0 != Places.heater }
            if !hits.isEmpty {
                add(.problem, "bump-\(p.id)", "\(p.name) bumps into \(hits.prefix(2).joined(separator: " and "))", "Move it until the outline turns orange.", piece: p.id, deficit: 30)
            }
            if p.blocksFloor {
                // heater clearance
                for hr in heaterRects(p.floor) {
                    let g = Places.heaterGap
                    let grown = Rect(x0: hr.x0 - g, z0: hr.z0 - g, x1: hr.x1 + g, z1: hr.z1 + g)
                    if rs.contains(where: { $0.overlaps(hr, tol: 0.2) }) {
                        add(.problem, "heat-\(p.id)", "\(p.name) is on top of the baseboard heater", "That's a fire risk. Keep furniture 6–12″ off the heater.", piece: p.id, deficit: 12)
                        break
                    } else if rs.contains(where: { $0.overlaps(grown, tol: 0.2) }) {
                        add(.warning, "heat-\(p.id)", "\(p.name) is close to the baseboard heater", "Leave at least 6″ so it doesn't scorch or block the heat.", piece: p.id, deficit: 3)
                        break
                    }
                }
                if p.floor == .main && size.h > 10 && rs.contains(where: { $0.overlaps(Places.acZone, tol: 0.2) }) {
                    add(.warning, "ac-\(p.id)", "\(p.name) is in front of the wall AC", "Leave about 2 ft clear so it can blow into the room.", piece: p.id, deficit: 5)
                }
            }
            if p.floor == .main && p.kind != "wall" && p.kind != "scale" {
                // front door swing (quarter circle on the stair side)
                if rs.contains(where: { touchesDoorSwing($0) }) {
                    add(.problem, "door-\(p.id)", "\(p.name) blocks the front door", "The door swings in about 33″ from the stair side. Move it out of the swing.", piece: p.id, deficit: 30)
                }
                if p.kind != "rug" && rs.contains(where: { $0.overlaps(Places.stairLanding, tol: 0.2) }) {
                    add(.problem, "landing-\(p.id)", "\(p.name) is at the bottom of the stairs", "Keep the landing clear so you can step off the stairs.", piece: p.id, deficit: 30)
                }
            }
            if let z = blockedView(p, rules: rules, zones: zones[p.floor] ?? []), let seat = l.piece(z.seat) {
                add(.warning, "view-\(p.id)", "\(p.name) is between \(Rules.niceName(seat.name)) and the TV",
                    "Anything taller than about 3′ 6″ there hides part of the screen.", piece: p.id, deficit: 5)
            }
            // headroom under the sloped roof
            let ceiling = Places.ceiling(p.floor, z: hull.z1), top = size.h + (p.lift ?? 0)
            if p.kind != "scale" && top > ceiling - 1 {
                add(.problem, "head-\(p.id)", "\(p.name) is taller than the ceiling there", "Its top is \(feetInches(top)) up; the ceiling at that spot is \(feetInches(ceiling)).", piece: p.id, deficit: 30)
            }
            // cords
            if p.watts > 0 {
                if let c = rules.cord(p, in: l) {
                    if c.length > Plan.cordLength {
                        add(.warning, "cord-\(p.id)", "\(p.name) needs \(feetInches(c.length)) of cord", "That's past a 6 ft cord to \(c.outlet.label). Move it closer or use one heavy-duty extension cord.", piece: p.id, deficit: 5)
                    }
                } else {
                    add(.problem, "cord-\(p.id)", "\(p.name) has no outlet on its floor", "Add the outlet in Outlets & wiring if there is one.", piece: p.id)
                }
            }
            // getting it in: through the front door, and up the stairs for the loft
            if !p.comesApart, let inf = rules.info(p) {
                var worst: [Double]?   // sorted sides of the bulkiest section
                for f in inf.fp {
                    let dims = [abs(f.w * p.sx), abs(f.d * p.sz), size.h].sorted()
                    if worst == nil || dims[0] > worst![0] { worst = dims }
                }
                if let dims = worst {
                    let a = dims[0], b = dims[1], c = dims[2]
                    let sizeText = "Its smallest side is \(feetInches(a))\(inf.fp.count > 1 ? " per section" : "")"
                    let tip = "If it comes apart, switch on “Comes apart” in its details."
                    if a > door - 1 || b > 79 {
                        add(.problem, "entry-\(p.id)", "\(p.name) may not fit through the front door", "\(sizeText); the door opening is about \(feetInches(door)) wide and 6′ 8″ tall. \(tip)", piece: p.id, deficit: 20)
                    } else if p.floor == .loft && a > stairs - 1 {
                        add(.problem, "entry-\(p.id)", "\(p.name) may not go up the stairs", "\(sizeText); the stairs are about \(feetInches(stairs)) wide. \(tip)", piece: p.id, deficit: 20)
                    } else if a > door - 2 || (p.floor == .loft && (a > stairs - 2 || (c > 100 && b > 40))) {
                        let opening = p.floor == .loft ? min(door, stairs) : door
                        add(.warning, "entry-\(p.id)", "\(p.name) will be a squeeze getting in", "\(sizeText) against a \(feetInches(opening)) opening. \(tip)", piece: p.id, deficit: 4)
                    }
                }
            }
        }
        // room to sit: from the table or desk edge to whatever is behind the chairs
        for t in l.pieces where floors.contains(t.floor) && Rules.isTop(t) {
            let rooms = seatRooms(t, in: l, rules: rules)
            let many = rules.followers(of: t, in: l).count > 1
            for d in rooms.keys.sorted() {
                guard let v = rooms[d], v.room < Places.tight - Places.tol else { continue }
                add(v.room < 24 ? .problem : .warning, "seat-\(t.id)-\(d)",
                    "\(t.name): \(feetInches(v.room)) behind the chair\(many ? "s" : "")",
                    "Measured from its edge to \(v.name). 3 ft lets someone sit while others pass; 2′ 6″ is the least that's comfortable.",
                    piece: t.id, deficit: Places.tight - v.room)
            }
        }
        // standing room in front of the sliding closet doors
        for cl in Places.closets where floors.contains(cl.floor) {
            var bestGap = Double.infinity
            var bestPiece: Piece?
            for q in l.pieces where q.floor == cl.floor && q.blocksFloor {
                for r in rules.rects(q) where r.z0 < cl.z1 - 0.5 && r.z1 > cl.z0 + 0.5 {
                    let g = cl.sign > 0 ? r.x0 - cl.face : cl.face - r.x1
                    if g > -1 && g < bestGap { bestGap = max(0, g); bestPiece = q }
                }
            }
            if let q = bestPiece, bestGap < Places.tight - Places.tol {
                add(bestGap < Places.blocked ? .problem : .warning, cl.id, "Only \(feetInches(bestGap)) in front of \(cl.name)",
                    "\(q.name) is the closest thing. You need about 2′ 6″ to stand there and slide them open.",
                    piece: q.id, deficit: Places.tight - bestGap, movers: [q.id])
            }
        }
        // outlets
        let loads = rules.loads(l)
        for o in l.outlets where floors.contains(o.floor) {
            guard let load = loads[o.id], load.watts > Plan.circuitLimit else { continue }
            add(.problem, "load-\(o.id)", "Too much on \(o.label)", "\(Int(load.watts)) W of \(Int(Plan.circuitLimit)) W safe: \(load.names.joined(separator: ", ")).", outlet: o.id)
        }
        // TV distance (a note, not a fault)
        for tv in l.pieces where floors.contains(tv.floor) {
            guard isTV(tv), let m = tv.name.range(of: #"\d{2}(?=\s*[″"])"#, options: .regularExpression), let diag = Double(tv.name[m]),
                  let seat = tvSeat(tv, in: l, rules: rules) else { continue }
            let th = rules.hull(tv), sh = rules.hull(seat)
            let eye = max(12, hypot(sh.cx - th.cx, sh.cz - th.cz) - 10)
            let best = "\(feetInches((diag * 1.0 / 6).rounded() * 6))–\(feetInches((diag * 1.6 / 6).rounded() * 6))"
            let from = feetInches((eye / 6).rounded() * 6)
            if eye > diag * 1.75 {
                add(.note, "tv-\(tv.id)", "The \(Int(diag))″ TV is about \(from) from \(Rules.niceName(seat.name))",
                    "A \(Int(diag))″ screen fills your view best from \(best). From here it's fine for everyday watching, just less of a movie-theater feel.", piece: tv.id, deficit: 0)
            } else if eye < diag * 0.9 {
                add(.note, "tv-\(tv.id)", "The \(Int(diag))″ TV is only about \(from) from \(Rules.niceName(seat.name))",
                    "That's close for a \(Int(diag))″ screen, which looks its best from \(best).", piece: tv.id, deficit: 0)
            }
        }
        // walking paths
        var grids: [Floor: ClearanceGrid] = [:]
        for f in floors { grids[f] = ClearanceGrid(layout: l, rules: rules, floor: f) }
        // how much floor is left in each room: furniture-free cells over all cells that aren't built-ins
        for f in floors {
            guard let g = grids[f] else { continue }
            let bare = ClearanceGrid(layout: Layout(id: "", name: "", pieces: [], outlets: []), rules: rules, floor: f)
            var total: [String: Int] = [:], free: [String: Int] = [:]
            for z in stride(from: 0, to: g.h, by: 2) {
                for x in stride(from: 0, to: g.w, by: 2) where bare.dist[z * g.w + x] > 0 {
                    let key = Plan.room(f, x: Double(x) + 0.5 + g.bound.x0, z: Double(z) + 0.5 + g.bound.z0)
                    total[key, default: 0] += 1
                    if g.dist[z * g.w + x] > 0 { free[key, default: 0] += 1 }
                }
            }
            for (k, n) in total where n > 0 { out.openFloor[k] = Double(free[k] ?? 0) / Double(n) }
        }
        var routes: [RouteResult] = []
        for r in Places.routes(l, rules: rules) where floors.contains(r.floor) {
            if let g = grids[r.floor] { routes.append(g.widestPath(r)) }
        }
        out.routes = routes
        let bedSides = routes.filter { $0.route.id.hasPrefix("bed-") }
        for r in routes where !r.route.id.hasPrefix("bed-") && r.width < Places.tight - Places.tol {
            var sides: [PinchSide] = []
            if let pin = r.pinch { sides = pinchSides(at: pin, in: l, rules: rules, floor: r.route.floor) }
            var between = ""
            if sides.count == 2 { between = "Tightest between \(sides[0].name) and \(sides[1].name). " } else if let s = sides.first { between = "Tightest at \(s.name). " }
            let problem = r.width < Places.blocked
            let title = r.width <= 0 ? "\(r.route.name): no way through" : "\(r.route.name): \(problem ? "only " : "")\(feetInches(r.width))"
            add(problem ? .problem : .warning, "route-\(r.id)", title,
                "\(between)3 ft is a comfortable walkway, 2′ 6″ is snug, under 22″ means turning sideways.",
                deficit: Places.tight - r.width, movers: sides.compactMap(\.pieceID), pinch: sides)
        }
        if !bedSides.isEmpty, bedSides.allSatisfy({ $0.width < Places.blocked }) {
            add(.problem, "route-bed", "No easy way into bed", "Both sides of the bed have less than \(Int(Places.blocked))″ to walk in.", deficit: 20)
        }
        out.issues.sort { a, b in
            if a.level != b.level { return a.level.rawValue < b.level.rawValue }
            if a.deficit != b.deficit { return a.deficit > b.deficit }
            return a.title < b.title
        }
        return out
    }
}
