import Foundation

/// Real-life checks for a layout: the front door swing, the bottom of the stairs, heater clearance,
/// loft headroom, cords and outlet loads, and how wide the walking paths are between the places you go.
struct FitIssue: Identifiable, Equatable {
    enum Level: Int { case problem = 0, warning = 1 }
    let id: String
    let level: Level
    let title: String
    let detail: String
    var pieceID: String?
    var outletID: String?
}

struct WalkRoute: Identifiable, Equatable {
    let id: String
    let name: String
    let floor: Floor
    let from: SIMD2<Double>
    let to: SIMD2<Double>
}

struct RouteResult: Identifiable, Equatable {
    var id: String { route.id }
    let route: WalkRoute
    /// Narrowest clear width along the best path, in inches (0 = no way through).
    let width: Double
    /// The path in apartment inches, simplified.
    let path: [SIMD2<Double>]
    /// Where the path is narrowest.
    let pinch: SIMD2<Double>?
}

enum Places {
    /// Entry door: hinges on the stair side at the front wall and swings into the room, about 33″ wide.
    static let doorHinge = SIMD2<Double>(206, 234)
    static let doorLeaf: Double = 33
    /// Floor area at the bottom of the stairs that has to stay clear.
    static let stairLanding = Rect(x0: 178, z0: 205.5, x1: 210, z1: 234)
    static let heaterGap: Double = 6
    static let comfortable: Double = 36
    static let tight: Double = 30
    static let blocked: Double = 22

    /// Ceiling height above the floor at a point (the roof slopes down toward the front wall).
    static func ceiling(_ f: Floor, z: Double) -> Double {
        let ridge = 186.0, slopeStart = 118.0, front = 90.0
        let roof = z <= slopeStart ? ridge : ridge - (ridge - front) * (z - slopeStart) / (234 - slopeStart)
        if f == .loft { return roof - Plan.loftFloor }
        return z < 132.5 ? Plan.loftFloor - 2 : roof
    }

    static func routes(_ l: Layout, rules: Rules) -> [WalkRoute] {
        var r: [WalkRoute] = [
            WalkRoute(id: "door-kitchen", name: "Front door → kitchen", floor: .main, from: SIMD2(186, 220), to: SIMD2(150, 55)),
            WalkRoute(id: "door-sofa", name: "Front door → living room", floor: .main, from: SIMD2(186, 220), to: SIMD2(95, 178)),
            WalkRoute(id: "door-dining", name: "Front door → dining table", floor: .main, from: SIMD2(186, 220), to: SIMD2(75, 108)),
            WalkRoute(id: "door-closet", name: "Front door → closet", floor: .main, from: SIMD2(186, 220), to: SIMD2(40, 34)),
            WalkRoute(id: "kitchen-dining", name: "Kitchen → dining table", floor: .main, from: SIMD2(150, 55), to: SIMD2(75, 108)),
            WalkRoute(id: "stairs-desk", name: "Top of stairs → desk", floor: .loft, from: SIMD2(128, 120), to: SIMD2(63, 112)),
            WalkRoute(id: "stairs-closet", name: "Top of stairs → loft closet", floor: .loft, from: SIMD2(128, 120), to: SIMD2(112, 36)),
            WalkRoute(id: "stairs-bath", name: "Top of stairs → bathroom", floor: .loft, from: SIMD2(128, 120), to: SIMD2(145, 87))
        ]
        // getting into bed: a spot beside each long side of the bed
        if let bed = l.pieces.first(where: { $0.floor == .loft && $0.name.lowercased().contains("bed") }) {
            let h = rules.hull(bed)
            let long = h.d >= h.w
            let mid = SIMD2(h.cx, h.cz)
            let a = long ? SIMD2(h.x0 - 9, mid.y) : SIMD2(mid.x, h.z0 - 9)
            let b = long ? SIMD2(h.x1 + 9, mid.y) : SIMD2(mid.x, h.z1 + 9)
            r.append(WalkRoute(id: "bed-a", name: "Top of stairs → bed, \(long ? "left" : "back") side", floor: .loft, from: SIMD2(128, 120), to: a))
            r.append(WalkRoute(id: "bed-b", name: "Top of stairs → bed, \(long ? "right" : "front") side", floor: .loft, from: SIMD2(128, 120), to: b))
        }
        return r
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
        let big: Float = 1e6
        var d = [Float](repeating: big, count: w * h)
        func block(_ r: Rect) {
            let x0 = max(0, Int(floor_(r.x0))), x1 = min(w - 1, Int(ceil_(r.x1)) - 1)
            let z0 = max(0, Int(floor_(r.z0))), z1 = min(h - 1, Int(ceil_(r.z1)) - 1)
            guard x0 <= x1, z0 <= z1 else { return }
            for z in z0...z1 { for x in x0...x1 { d[z * w + x] = 0 } }
        }
        for f in Plan.fixed(floor) { block(f.rect) }
        for p in layout.pieces where p.floor == floor && p.kind != "rug" && p.kind != "wall" {
            for r in rules.rects(p) { block(r) }
        }
        // chamfer distance transform; the outer walls count as obstacles
        let s: Float = 1, dg: Float = 1.4142
        func at(_ x: Int, _ z: Int) -> Float { (x < 0 || z < 0 || x >= w || z >= h) ? 0 : d[z * w + x] }
        for z in 0..<h {
            for x in 0..<w where d[z * w + x] > 0 {
                var v = d[z * w + x]
                v = min(v, at(x - 1, z) + s, at(x, z - 1) + s, at(x - 1, z - 1) + dg, at(x + 1, z - 1) + dg)
                if x == 0 || z == 0 || x == w - 1 || z == h - 1 { v = min(v, 0.5) }
                d[z * w + x] = v
            }
        }
        for z in stride(from: h - 1, through: 0, by: -1) {
            for x in stride(from: w - 1, through: 0, by: -1) where d[z * w + x] > 0 {
                var v = d[z * w + x]
                v = min(v, at(x + 1, z) + s, at(x, z + 1) + s, at(x + 1, z + 1) + dg, at(x - 1, z + 1) + dg)
                d[z * w + x] = v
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
    private func openSpot(near p: SIMD2<Double>, reach: Int = 14) -> Int? {
        let cx = Int(p.x - bound.x0), cz = Int(p.y - bound.z0)
        var best: (Float, Int)?
        for z in max(0, cz - reach)...min(h - 1, cz + reach) {
            for x in max(0, cx - reach)...min(w - 1, cx + reach) {
                let v = dist[z * w + x]
                let dd = Float(hypot(Double(x - cx), Double(z - cz)))
                let score = v - dd * 0.35
                if v > 3, best == nil || score > best!.0 { best = (score, z * w + x) }
            }
        }
        return best?.1
    }

    /// Widest way from one spot to another: the largest clearance you can keep the whole way.
    func widestPath(_ route: WalkRoute) -> RouteResult {
        guard let a = openSpot(near: route.from), let b = openSpot(near: route.to) else {
            return RouteResult(route: route, width: 0, path: [], pinch: nil)
        }
        func reach(_ t: Float) -> [Int]? {
            if dist[a] < t || dist[b] < t { return nil }
            var prev = [Int32](repeating: -1, count: w * h)
            var queue = [a]
            prev[a] = Int32(a)
            var head = 0
            while head < queue.count {
                let c = queue[head]; head += 1
                if c == b { break }
                let x = c % w, z = c / w
                for (dx, dz) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let nx = x + dx, nz = z + dz
                    guard nx >= 0, nz >= 0, nx < w, nz < h else { continue }
                    let n = nz * w + nx
                    if prev[n] == -1 && dist[n] >= t { prev[n] = Int32(c); queue.append(n) }
                }
            }
            guard prev[b] != -1 else { return nil }
            var path = [b], c = b
            while c != a { c = Int(prev[c]); path.append(c) }
            return path.reversed()
        }
        var lo: Float = 0, hi: Float = 30, best: [Int]? = reach(0.5)
        guard best != nil else { return RouteResult(route: route, width: 0, path: [], pinch: nil) }
        for _ in 0..<9 {
            let mid = (lo + hi) / 2
            if let p = reach(mid) { lo = mid; best = p } else { hi = mid }
        }
        let cells = best ?? []
        var minC: (Float, Int)?
        for c in cells where minC == nil || dist[c] < minC!.0 { minC = (dist[c], c) }
        func pt(_ c: Int) -> SIMD2<Double> { SIMD2(Double(c % w) + 0.5 + bound.x0, Double(c / w) + 0.5 + bound.z0) }
        var simple: [SIMD2<Double>] = []
        for (i, c) in cells.enumerated() where i % 6 == 0 || i == cells.count - 1 { simple.append(pt(c)) }
        let width = min(60, Double(minC?.0 ?? 0) * 2)
        return RouteResult(route: route, width: width, path: simple, pinch: minC.map { pt($0.1) })
    }
}

// tiny helpers so the grid code reads cleanly
@inline(__always) private func floor_(_ v: Double) -> Double { Foundation.floor(v) }
@inline(__always) private func ceil_(_ v: Double) -> Double { Foundation.ceil(v) }

struct FitReport: Equatable {
    var issues: [FitIssue] = []
    var routes: [RouteResult] = []
    var problems: Int { issues.filter { $0.level == .problem }.count }
    var warnings: Int { issues.filter { $0.level == .warning }.count }
}

enum FitCheck {
    static func run(_ l: Layout, rules: Rules) -> FitReport {
        var out = FitReport()
        func add(_ level: FitIssue.Level, _ id: String, _ title: String, _ detail: String, piece: String? = nil, outlet: String? = nil) {
            out.issues.append(FitIssue(id: id, level: level, title: title, detail: detail, pieceID: piece, outletID: outlet))
        }
        let heaters = { (f: Floor) in Plan.fixed(f).filter { $0.name == "the baseboard heater" }.map(\.rect) }
        for p in l.pieces {
            let rs = rules.rects(p), hull = rules.hull(p), size = rules.size(p)
            // bumps (heaters reported on their own)
            let hits = rules.clashes(p, in: l).filter { $0 != "the baseboard heater" }
            if !hits.isEmpty { add(.problem, "bump-\(p.id)", "\(p.name) bumps into \(hits.prefix(2).joined(separator: " and "))", "Move it until the outline turns orange.", piece: p.id) }
            // heater clearance
            if p.kind != "rug" && p.kind != "wall" {
                for hr in heaters(p.floor) {
                    let grown = Rect(x0: hr.x0 - Places.heaterGap, z0: hr.z0 - Places.heaterGap, x1: hr.x1 + Places.heaterGap, z1: hr.z1 + Places.heaterGap)
                    if rs.contains(where: { $0.overlaps(hr, tol: 0.2) }) {
                        add(.problem, "heat-\(p.id)", "\(p.name) is on top of the baseboard heater", "That's a fire risk. Keep furniture 6–12″ off the heater.", piece: p.id)
                        break
                    } else if rs.contains(where: { $0.overlaps(grown, tol: 0.2) }) {
                        add(.warning, "heat-\(p.id)", "\(p.name) is close to the baseboard heater", "Leave at least 6″ so it doesn't scorch or block the heat.", piece: p.id)
                        break
                    }
                }
            }
            if p.floor == .main && p.kind != "wall" {
                // front door swing (quarter circle on the stair side)
                if rs.contains(where: { touchesDoorSwing($0) }) {
                    add(.problem, "door-\(p.id)", "\(p.name) blocks the front door", "The door swings in about 33″ from the stair side. Move it out of the swing.", piece: p.id)
                }
                if p.kind != "rug" && rs.contains(where: { $0.overlaps(Places.stairLanding, tol: 0.2) }) {
                    add(.problem, "landing-\(p.id)", "\(p.name) is at the bottom of the stairs", "Keep the landing clear so you can step off the stairs.", piece: p.id)
                }
            }
            // loft headroom under the sloped roof
            let ceiling = Places.ceiling(p.floor, z: hull.z1)
            if size.h > ceiling - 1 {
                add(.problem, "head-\(p.id)", "\(p.name) is taller than the ceiling there", "It's \(feetInches(size.h)) tall; the ceiling at that spot is \(feetInches(ceiling)).", piece: p.id)
            }
            // cords
            if p.watts > 0 {
                if let c = rules.cord(p, in: l) {
                    if c.length > Plan.cordLength {
                        add(.warning, "cord-\(p.id)", "\(p.name) needs \(feetInches(c.length)) of cord", "That's past a 6 ft cord to \(c.outlet.label). Move it closer or use one heavy-duty extension cord.", piece: p.id)
                    }
                } else {
                    add(.problem, "cord-\(p.id)", "\(p.name) has no outlet on its floor", "Add the outlet in Outlets & wiring if there is one.", piece: p.id)
                }
            }
        }
        let loads = rules.loads(l)
        for o in l.outlets where (loads[o.id]?.watts ?? 0) > Plan.circuitLimit {
            add(.problem, "load-\(o.id)", "Too much on \(o.label)", "\(Int(loads[o.id]!.watts)) W of \(Int(Plan.circuitLimit)) W safe: \(loads[o.id]!.names.joined(separator: ", ")).", outlet: o.id)
        }
        // walking paths
        var grids: [Floor: ClearanceGrid] = [:]
        for f in Floor.allCases { grids[f] = ClearanceGrid(layout: l, rules: rules, floor: f) }
        let routes = Places.routes(l, rules: rules).map { grids[$0.floor]!.widestPath($0) }
        out.routes = routes
        let bedSides = routes.filter { $0.route.id.hasPrefix("bed-") }
        for r in routes where !r.route.id.hasPrefix("bed-") {
            if r.width < Places.blocked {
                add(.problem, "route-\(r.id)", "\(r.route.name): only \(feetInches(r.width))", "Too tight to walk through comfortably. 36″ is a normal walkway.")
            } else if r.width < Places.tight {
                add(.warning, "route-\(r.id)", "\(r.route.name): \(feetInches(r.width))", "Tight. 36″ is a comfortable walkway.")
            }
        }
        if !bedSides.isEmpty, bedSides.allSatisfy({ $0.width < Places.blocked }) {
            add(.problem, "route-bed", "No easy way into bed", "Both sides of the bed have less than \(Int(Places.blocked))″ to walk in.")
        }
        out.issues.sort { ($0.level.rawValue, $0.title) < ($1.level.rawValue, $1.title) }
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
}
