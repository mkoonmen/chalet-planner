import Foundation
import simd

/// "Rearrange": lays out one floor in a new way at the press of a button.
///
/// Every piece stays in the room it's in now. Pieces that stand with their back to a wall (the TV stand, the sofa,
/// cabinets, the bed's headboard, the desk) go back against a wall or a built-in. The TV goes first; the sofa then
/// faces it from a comfortable distance, the coffee table goes between them and the rug under it. Tables and desks
/// bring their tucked-in chairs. Plants go last, along walls. Wall art stays where it hangs. Each attempt is checked
/// with the full fit check; the best of several attempts is kept, and the one-tap fixer tidies it.
enum Rearranger {
    struct Result { let layout: Layout; let moved: Int; let report: FitReport }

    /// A small seeded random generator, so a given press is repeatable in tests.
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

    private static let dirs: [SIMD2<Double>] = [SIMD2(-1, 0), SIMD2(1, 0), SIMD2(0, -1), SIMD2(0, 1)]

    /// World direction of a local vector for a piece turned `rot` degrees (same turn as `Rules.rects`).
    static func world(_ v: SIMD2<Double>, rot: Double) -> SIMD2<Double> {
        let a = rot * .pi / 180, c = cos(a), s = sin(a)
        return SIMD2(v.x * c - v.y * s, v.x * s + v.y * c)
    }

    private static func dirIndex(_ v: SIMD2<Double>) -> Int {
        abs(v.x) > abs(v.y) ? (v.x > 0 ? 1 : 0) : (v.y > 0 ? 3 : 2)
    }

    /// Which side of a piece is its back (local vector), judged from where it stands now: the side right up against a wall or a built-in.
    static func back(of p: Piece, in l: Layout, rules: Rules) -> SIMD2<Double>? {
        let walls = Set(Plan.sideNames(p.floor) + Plan.fixed(p.floor).map(\.name))
        let gaps = rules.clearances(p, in: l)
        guard let g = gaps.filter({ $0.dist < 3 && walls.contains($0.name) }).min(by: { $0.dist < $1.dist }) else { return nil }
        let w = dirs[g.dir]
        let local = world(w, rot: -p.rot)
        return SIMD2(local.x.rounded(), local.y.rounded())
    }

    private enum Role: Int { case sofa = 0, tv, coffee, group, wall, free, rug, plant }

    private static func role(_ p: Piece, back: SIMD2<Double>?, rules: Rules, l: Layout) -> Role {
        let n = p.name.lowercased()
        if p.kind == "rug" { return .rug }
        if p.kind == "plant" { return .plant }
        if FitCheck.isTV(p) && p.kind != "wall" { return .tv }
        if FitCheck.isViewSeat(p) && !n.contains("arm") { return .sofa }
        if n.contains("coffee") { return .coffee }
        if Rules.isTop(p) && !rules.followers(of: p, in: l).isEmpty { return .group }
        return back != nil ? .wall : .free
    }

    /// Rearranges one floor. Returns nil when no different arrangement that fits could be found.
    /// Never gives up while there's time: candidates that break a rule are scored down rather than thrown away, and if
    /// nothing comes out of the strict search it relaxes the rules (rooms, facing) until something does. Stops after
    /// `budget` seconds with the best so far, so it can't hang on a phone.
    static func rearrange(_ l: Layout, floor: Floor, rules: Rules, seed: UInt64, attempts: Int = 10, budget: TimeInterval = 2.5) -> Result? {
        var rng = Rand(s: seed)
        let start = Date()
        var best: (score: Double, layout: Layout, report: FitReport)?
        var tried = 0
        for relaxed in [false, true] {
            // the relaxed pass only runs when the strict one found nothing clean
            if relaxed, let b = best, clashCount(b.layout, floor: floor, rules: rules) == 0 { break }
            for _ in 0..<attempts {
                if tried > 0 && Date().timeIntervalSince(start) > budget * (relaxed ? 2 : 1) { break }
                tried += 1
                guard let cand = attempt(l, floor: floor, rules: rules, rng: &rng, relaxed: relaxed) else { continue }
                let rep = FitCheck.run(cand, rules: rules, floors: [floor])
                var score = rep.cost + rng.range(0, 60)
                // overlapping pieces count hardest of all (more than there were to begin with is never picked over a clean one)
                score += Double(clashCount(cand, floor: floor, rules: rules)) * 2000
                // safety issues count heavily, and a "new" layout that barely changed counts against it too
                score += Double(rep.issues.filter { ["heat", "door", "landing", "head"].contains(Fixer.kind($0.id)) && $0.level == .problem }.count) * 400
                if displacement(l, cand, floor: floor) < 10 { score += 300 }
                if best == nil || score < best!.score { best = (score, cand, rep) }
            }
        }
        guard let b = best else { return nil }
        let moved = zip(l.pieces, b.layout.pieces).filter { $0.0.floor == floor && ($0.0.x != $0.1.x || $0.0.z != $0.1.z || $0.0.rot != $0.1.rot) }.count
        return Result(layout: b.layout, moved: moved, report: b.report)
    }

    /// How many pieces on this floor overlap something.
    static func clashCount(_ l: Layout, floor: Floor, rules: Rules) -> Int {
        l.pieces.filter { $0.floor == floor && !rules.clashes($0, in: l).isEmpty }.count
    }

    /// Average distance the floor's pieces moved, in inches.
    static func displacement(_ a: Layout, _ b: Layout, floor: Floor) -> Double {
        var total = 0.0, n = 0
        for p in a.pieces where p.floor == floor && p.kind != "wall" {
            guard let q = b.piece(p.id) else { continue }
            total += hypot(p.x - q.x, p.z - q.z) + (abs(p.rot - q.rot).truncatingRemainder(dividingBy: 360) > 1 ? 18 : 0)
            n += 1
        }
        return n == 0 ? 0 : total / Double(n)
    }

    private static func attempt(_ l: Layout, floor: Floor, rules: Rules, rng: inout Rand, relaxed: Bool = false) -> Layout? {
        // who moves: everything on this floor except wall art, scale figures and tucked chairs (they ride with their table)
        var followerOf: [String: String] = [:]
        for p in l.pieces where p.floor == floor && Rules.isTop(p) {
            for f in rules.followers(of: p, in: l) { followerOf[f] = p.id }
        }
        let leads = l.pieces.filter { $0.floor == floor && $0.kind != "wall" && $0.kind != "scale" && followerOf[$0.id] == nil }
        let moving = Set(leads.map(\.id) + followerOf.keys)
        var backs: [String: SIMD2<Double>] = [:]
        for p in leads { if let b = back(of: p, in: l, rules: rules) { backs[p.id] = b } }
        var rooms: [String: String] = [:]
        for p in l.pieces where moving.contains(p.id) { rooms[p.id] = rules.room(p) }

        // start from the floor with the moving pieces lifted out
        var cur = l
        cur.pieces.removeAll { moving.contains($0.id) }

        let ordered = leads.sorted { a, b in
            let ra = role(a, back: backs[a.id], rules: rules, l: l), rb = role(b, back: backs[b.id], rules: rules, l: l)
            if ra != rb { return ra.rawValue < rb.rawValue }
            return rules.hull(a).w * rules.hull(a).d > rules.hull(b).w * rules.hull(b).d
        }
        var tv: Piece?, sofa: Piece?, coffee: Piece?

        for lead in ordered {
            let r = role(lead, back: backs[lead.id], rules: rules, l: l)
            let group = [lead] + l.pieces.filter { followerOf[$0.id] == lead.id }
            var bestCand: (score: Double, pieces: [Piece])?
            let zones = FitCheck.viewZones(cur, rules: rules, floor: floor)
            let B = Plan.bound(floor)
            var tries = 0
            while tries < 420 {
                tries += 1
                let rotSteps = Double(Int(rng.range(0, 4)))
                let newRot = (lead.rot + rotSteps * 90).truncatingRemainder(dividingBy: 360)
                var p = lead
                p.rot = newRot
                // a random spot inside its own room
                var penalty = 0.0
                var spots = 0
                repeat {
                    p.x = rng.range(B.x0, B.x1)
                    p.z = rng.range(B.z0, B.z1)
                    spots += 1
                } while !relaxed && Plan.room(floor, x: p.x, z: p.z) != rooms[lead.id] && spots < 60
                // the rug and coffee table go where they belong instead of anywhere
                if r == .coffee, let s = sofa, let t = tv ?? cur.pieces.first(where: { FitCheck.isTV($0) && $0.floor == floor }) {
                    let a = rules.hull(s), b = rules.hull(t)
                    p.x = (a.cx + b.cx) / 2 + rng.range(-8, 8)
                    p.z = (a.cz + b.cz) / 2 + rng.range(-8, 8)
                    p.rot = s.rot
                }
                if r == .rug, let c = coffee ?? sofa {
                    let a = rules.hull(c)
                    p.x = a.cx + rng.range(-6, 6)
                    p.z = a.cz + rng.range(-6, 6)
                    p.rot = (sofa?.rot ?? lead.rot)
                }
                rules.clamp(&p)
                // pieces with a back slide until it touches a wall
                if let bk = backs[lead.id] {
                    let w = world(bk, rot: p.rot)
                    let d = dirIndex(w)
                    var probe = p
                    for _ in 0..<2 {
                        let h = rules.hull(probe)
                        var gap = rules.clearances(probe, in: cur)[d].dist
                        if gap > 200 { gap = [h.x0 - B.x0, B.x1 - h.x1, h.z0 - B.z0, B.z1 - h.z1][d] }
                        let step = max(0, gap - 0.25)
                        probe.x += dirs[d].x * step
                        probe.z += dirs[d].y * step
                    }
                    p = probe
                    let g = rules.clearances(p, in: cur)[d]
                    let walls = Set(Plan.sideNames(floor) + Plan.fixed(floor).map(\.name))
                    if g.dist > 1.5 || !walls.contains(g.name) {
                        if !relaxed { continue }
                        penalty += 40
                    }
                } else {
                    _ = rules.snap(&p, in: cur)
                }
                p.x = (p.x * 2).rounded() / 2
                p.z = (p.z * 2).rounded() / 2
                // stays in its room
                if !relaxed && rules.room(p) != rooms[lead.id] { continue }
                // move the riders with it
                let dRot = p.rot - lead.rot
                var placed = [p]
                for f in group.dropFirst() {
                    var q = f
                    let off = world(SIMD2(f.x - lead.x, f.z - lead.z), rot: dRot)
                    q.x = p.x + off.x
                    q.z = p.z + off.y
                    q.rot = (f.rot + dRot + 360).truncatingRemainder(dividingBy: 360)
                    placed.append(q)
                }
                if !relaxed && placed.dropFirst().contains(where: { rules.room($0) != rooms[$0.id] }) { continue }
                var trial = cur
                trial.pieces.append(contentsOf: placed)
                if !placed.allSatisfy({ q in rules.clashes(q, in: trial).isEmpty }) { continue }
                if !placed.allSatisfy({ q in Fixer.baseOK(q, in: trial, rules: rules, zones: zones) }) {
                    if !relaxed { continue }
                    penalty += 150
                }
                // keep the walkway from the door and the chair room clear enough
                var score = rng.range(0, 30) + penalty
                let h = rules.hull(p)
                switch r {
                case .tv:
                    // the TV faces the sofa from a comfortable distance
                    guard let s = sofa else { break }
                    let sh = rules.hull(s)
                    let front = -world(backs[lead.id] ?? SIMD2(0, -1), rot: p.rot)
                    let to = SIMD2(sh.cx - h.cx, sh.cz - h.cz)
                    let facing = simd_dot(front, to / max(1, simd_length(to)))
                    let gap = rectGap(h, sh)
                    if !relaxed && (facing < 0.6 || gap < 54 || gap > 170) { continue }
                    if facing < 0.6 { score += 200 }
                    score += abs(gap - 96) * 0.3 + (1 - facing) * 60
                case .coffee, .rug:
                    break
                case .group:
                    for rm in FitCheck.seatRooms(p, in: trial, rules: rules).values { score += max(0, 30 - rm.room) * 4 }
                case .plant:
                    if !Fixer.against(p, in: trial, rules: rules, wallsOnly: true) { score += 25 }
                default:
                    break
                }
                // fewer tight spots near the front door
                let door = rectGap(h, Rect(x0: Places.insideDoor.x - 18, z0: Places.insideDoor.y - 18, x1: Places.insideDoor.x + 18, z1: Places.insideDoor.y + 18))
                if floor == .main && door < 12 { score += 40 }
                if bestCand == nil || score < bestCand!.score { bestCand = (score, placed) }
                if tries > 160 && bestCand != nil { break }
            }
            // nowhere new works: it keeps its spot if that still fits around what's been placed
            if bestCand == nil {
                // its old spot, or failing that the nearest free spot to it
                search: for radius in stride(from: 0.0, through: 132.0, by: 4.0) {
                    let steps = radius == 0 ? 1 : 16
                    for s in 0..<steps {
                        let a = Double(s) / Double(steps) * 2 * .pi
                        let dx = cos(a) * radius, dz = sin(a) * radius
                        let moved = group.map { q -> Piece in var q = q; q.x += dx; q.z += dz; return q }
                        var trial = cur
                        trial.pieces.append(contentsOf: moved)
                        if moved.allSatisfy({ q in rules.clashes(q, in: trial).isEmpty && (relaxed || (Fixer.baseOK(q, in: trial, rules: rules, zones: zones) && rules.room(q) == rooms[q.id])) }) {
                            bestCand = (0, moved)
                            break search
                        }
                    }
                }
            }
            // still nowhere: it stays where it was (the rest of the floor still gets rearranged around it)
            let chosen = bestCand?.pieces ?? group
            cur.pieces.append(contentsOf: chosen)
            switch r {
            case .tv: tv = chosen[0]
            case .sofa: sofa = chosen[0]
            case .coffee: coffee = chosen[0]
            default: break
            }
        }
        // put the pieces back in their original order so saved files and undo stay tidy
        var out = l
        for i in out.pieces.indices { if let q = cur.piece(out.pieces[i].id) { out.pieces[i] = q } }
        return out
    }
}
