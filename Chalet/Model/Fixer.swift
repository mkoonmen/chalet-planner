import Foundation

/// One-tap fixes for what the fit check finds. A fix slides one piece (or a table with its chairs) to the nearest
/// spot that clears the problem, and is only kept when nothing else gets worse. It never turns anything, never
/// pulls furniture off a wall it was standing against, and only relocates plants over longer distances.
enum Fixer {
    struct Move: Equatable {
        let issueID: String
        let lead: String
        let dx: Double
        let dz: Double
        let note: String
    }

    private static let fixableKinds: Set<String> = ["bump", "heat", "door", "landing", "head", "ac", "view", "closet", "seat", "route"]
    private static let order: [String: Int] = ["heat": 0, "bump": 1, "door": 1, "landing": 1, "ac": 1, "head": 1, "view": 1, "closet": 2, "seat": 2]

    static func kind(_ id: String) -> String { String(id.split(separator: "-").first ?? "") }

    /// Whether a fix is worth trying for this issue (it may still find there's no room).
    static func canTry(_ i: FitIssue) -> Bool {
        i.level != .note && fixableKinds.contains(kind(i.id)) && i.id != "route-bed"
    }

    /// Standing against a wall, a built-in or tall furniture (or as close to a heater as is allowed).
    static func against(_ p: Piece, in l: Layout, rules: Rules, wallsOnly: Bool) -> Bool {
        let h = rules.hull(p), B = Plan.bound(p.floor)
        if h.x0 - B.x0 < 2.5 || B.x1 - h.x1 < 2.5 || h.z0 - B.z0 < 2.5 || B.z1 - h.z1 < 2.5 { return true }
        for f in Plan.fixed(p.floor) where rectGap(h, f.rect) < (f.name == Places.heater ? Places.heaterGap + 2.5 : 2.5) { return true }
        if wallsOnly { return false }
        for q in l.pieces where q.id != p.id && q.floor == p.floor && q.blocksFloor && q.kind != "plant" && !Rules.isTop(q) && !Rules.isSeat(q) {
            if rules.size(q).h >= 30 && rules.rects(q).contains(where: { rectGap(h, $0) < 2.5 }) { return true }
        }
        return false
    }

    /// A spot a piece may be moved to: no bumps, off the heaters, clear of the door swing, the stair landing, the AC
    /// and the view of the TV, and under the ceiling.
    static func baseOK(_ p: Piece, in l: Layout, rules: Rules, zones: [FitCheck.ViewZone]) -> Bool {
        if !rules.clashes(p, in: l).isEmpty { return false }
        if FitCheck.blockedView(p, rules: rules, zones: zones) != nil { return false }
        let rs = rules.rects(p), size = rules.size(p)
        if p.blocksFloor {
            let g = Places.heaterGap
            for hr in FitCheck.heaterRects(p.floor) {
                let grown = Rect(x0: hr.x0 - g, z0: hr.z0 - g, x1: hr.x1 + g, z1: hr.z1 + g)
                if rs.contains(where: { $0.overlaps(grown, tol: 0.2) }) { return false }
            }
            if p.floor == .main && size.h > 10 && rs.contains(where: { $0.overlaps(Places.acZone, tol: 0.2) }) { return false }
        }
        if p.floor == .main && p.kind != "wall" {
            if rs.contains(where: { FitCheck.touchesDoorSwing($0) }) { return false }
            if p.kind != "rug" && rs.contains(where: { $0.overlaps(Places.stairLanding, tol: 0.2) }) { return false }
        }
        if size.h + (p.lift ?? 0) > Places.ceiling(p.floor, z: rules.hull(p).z1) - 1 { return false }
        return true
    }

    private static func fpArea(_ p: Piece, _ rules: Rules) -> Double { rules.rects(p).reduce(0) { $0 + $1.w * $1.d } }

    /// Candidate moves: every 2″ out to 2 ft, then every 4″ out to `radius`.
    private static func offsets(_ radius: Int) -> [(Double, Double)] {
        var out: [(Double, Double)] = []
        for dx in stride(from: -24, through: 24, by: 2) {
            for dz in stride(from: -24, through: 24, by: 2) where max(abs(dx), abs(dz)) <= radius && (dx != 0 || dz != 0) {
                out.append((Double(dx), Double(dz)))
            }
        }
        if radius > 24 {
            for dx in stride(from: -radius, through: radius, by: 4) {
                for dz in stride(from: -radius, through: radius, by: 4) where max(abs(dx), abs(dz)) > 24 && hypot(Double(dx), Double(dz)) <= Double(radius) {
                    out.append((Double(dx), Double(dz)))
                }
            }
        }
        return out
    }

    private static func shifted(_ l: Layout, _ ids: [String], _ dx: Double, _ dz: Double) -> Layout {
        var l2 = l
        for i in l2.pieces.indices where ids.contains(l2.pieces[i].id) {
            l2.pieces[i].x += dx
            l2.pieces[i].z += dz
        }
        return l2
    }

    /// What a piece is standing beside, by name (a wall, a built-in or tall furniture), if anything.
    static func beside(_ p: Piece, in l: Layout, rules: Rules) -> String? {
        let h = rules.hull(p), B = Plan.bound(p.floor), names = Plan.sideNames(p.floor)
        var best: (Double, String)?
        func offer(_ d: Double, _ name: String) { if d < 3.5 && (best == nil || d < best!.0) { best = (d, name) } }
        for f in Plan.fixed(p.floor) where f.name != Places.heater { offer(rectGap(h, f.rect), f.name) }
        for q in l.pieces where q.id != p.id && q.floor == p.floor && q.blocksFloor && q.kind != "plant" && rules.size(q).h >= 30 {
            for r in rules.rects(q) { offer(rectGap(h, r), Rules.niceName(q.name)) }
        }
        offer(h.x0 - B.x0 + 1, names[0]); offer(B.x1 - h.x1 + 1, names[1]); offer(h.z0 - B.z0 + 1, names[2]); offer(B.z1 - h.z1 + 1, names[3])
        return best?.1
    }

    /// "Moved the palm 9′ 4″, to beside the kitchen wall." / "Moved the green wall 10″ away from the sofa wall."
    static func describe(_ lead: Piece, followers: Int, dx: Double, dz: Double, in after: Layout, rules: Rules) -> String {
        let sides = Plan.sideNames(lead.floor), B = Plan.bound(lead.floor), h = rules.hull(lead)
        var what = Rules.niceName(lead.name)
        if followers > 0 { what = lead.name.lowercased().contains("dining") ? "the dining set" : "\(what) and its chair\(followers > 1 ? "s" : "")" }
        let far = feetInches(hypot(dx, dz))
        if hypot(dx, dz) > 24, let moved = after.piece(lead.id), let near = beside(moved, in: after, rules: rules) {
            return "Moved \(what) \(far), to beside \(near)."
        }
        // along each axis: "away from" the wall it started near, otherwise "toward" the wall it's heading for
        func word(_ d: Double, _ lowGap: Double, _ highGap: Double, _ low: String, _ high: String) -> String {
            if d > 0 { return lowGap < 30 ? "away from \(low)" : "toward \(high)" }
            return highGap < 30 ? "away from \(high)" : "toward \(low)"
        }
        let xWord = word(dx, h.x0 - B.x0, B.x1 - h.x1, sides[0], sides[1])
        let zWord = word(dz, h.z0 - B.z0, B.z1 - h.z1, sides[2], sides[3])
        let ax = abs(dx), az = abs(dz)
        if min(ax, az) > 0.4 * max(ax, az) { return "Moved \(what) \(far) \(xWord) and \(zWord)." }
        return "Moved \(what) \(far) \(ax >= az ? xWord : zWord)."
    }

    /// Finds the smallest sensible move that clears one issue. Returns nil when there's no room for one.
    /// `floors` limits the check to those floors; `only` limits which pieces may be moved (nil = any).
    static func fix(_ issueID: String, in l: Layout, rules: Rules, floors: Set<Floor> = [.main, .loft], only: Set<String>? = nil) -> (layout: Layout, move: Move)? {
        guard let info = FitCheck.run(l, rules: rules, floors: floors).issue(issueID), canTry(info) else { return nil }
        let k = kind(issueID)
        var leads: [String] = (k == "route" || k == "closet") ? info.movers : (info.pieceID.map { [$0] } ?? [])
        // a chair tucked under a table moves with the table; one shoved right through it moves on its own, back out to the edge
        leads = leads.compactMap { id in
            guard let p = l.piece(id) else { return nil }
            guard let top = rules.leader(of: p, in: l) else { return id }
            if k == "bump", rules.clashes(p, in: l).contains(Rules.niceName(top.name)) { return id }
            return top.id
        }
        var seen = Set<String>()
        leads = leads.filter { seen.insert($0).inserted }
        if let only { leads = leads.filter { only.contains($0) } }
        // plants first, then the smallest thing
        leads.sort { a, b in
            guard let pa = l.piece(a), let pb = l.piece(b) else { return false }
            if (pa.kind == "plant") != (pb.kind == "plant") { return pa.kind == "plant" }
            return fpArea(pa, rules) < fpArea(pb, rules)
        }
        for lid in leads {
            guard let lead = l.piece(lid) else { continue }
            let floor = lead.floor
            let group = [lid] + rules.followers(of: lead, in: l)
            let rep0 = FitCheck.run(l, rules: rules, floors: [floor])
            guard let t0 = rep0.issue(issueID) else { continue }
            var others: [Rect] = []
            if k == "route" {
                for side in info.pinch {
                    if let pid = side.pieceID, group.contains(pid) { continue }
                    others.append(side.rect)
                }
            }
            let plant = lead.kind == "plant"
            let room0 = rules.room(lead)
            // the TV zones only move if a TV or the seat facing it is part of what's moving
            let zones0 = FitCheck.viewZones(l, rules: rules, floor: floor)
            let zonesMove = zones0.contains { group.contains($0.tv) || group.contains($0.seat) }
            let nudgeOnly = !plant && (k == "route" || k == "seat" || k == "closet")
            let anchored = !plant && against(lead, in: l, rules: rules, wallsOnly: false)

            var cands: [(pre: Double, n: Int, dx: Double, dz: Double)] = []
            for (dx, dz) in offsets(plant ? 140 : (nudgeOnly ? 12 : 48)) {
                // furniture slides straight (small diagonal nudges are fine); plants can go anywhere
                if !plant && dx != 0 && dz != 0 && max(abs(dx), abs(dz)) > 8 { continue }
                let l2 = shifted(l, group, dx, dz)
                let moved = l2.pieces.filter { group.contains($0.id) }
                let zones = zonesMove ? FitCheck.viewZones(l2, rules: rules, floor: floor) : zones0
                guard let lead2 = l2.piece(lid), moved.allSatisfy({ baseOK($0, in: l2, rules: rules, zones: zones) }) else { continue }
                // things stay in the room they're in: a fix never sends the living-room palm to the kitchen
                if rules.room(lead2) != room0 { continue }
                if !others.isEmpty {
                    var gap = Double.infinity
                    for m in moved { for r in rules.rects(m) { for o in others { gap = min(gap, rectGap(r, o)) } } }
                    if gap < Places.tight + 0.5 { continue }
                }
                if k == "seat" && FitCheck.seatRooms(lead2, in: l2, rules: rules).values.contains(where: { $0.room < Places.tight - Places.tol }) { continue }
                let dist = hypot(dx, dz)
                var pre = 0.5 * dist + (dx != 0 && dz != 0 ? 0.15 * min(abs(dx), abs(dz)) : 0)
                if plant && dist > 12 {
                    if !against(lead2, in: l2, rules: rules, wallsOnly: false) { continue }
                    if !against(lead2, in: l2, rules: rules, wallsOnly: true) { pre += 20 }   // a wall or corner beats the side of a sofa
                }
                if anchored && !against(lead2, in: l2, rules: rules, wallsOnly: false) { continue }
                cands.append((pre, cands.count, dx, dz))
            }
            // nearest first; equal moves keep the order they were made in, so the result is always the same
            cands.sort { $0.pre != $1.pre ? $0.pre < $1.pre : $0.n < $1.n }

            var best: (score: Double, layout: Layout, dx: Double, dz: Double)?
            var tried = 0, sinceBest = 0
            for c in cands {
                if tried >= 60 || (best != nil && sinceBest >= 10) { break }
                tried += 1
                sinceBest += 1
                let l2 = shifted(l, group, c.dx, c.dz)
                let rep = FitCheck.run(l2, rules: rules, floors: [floor])
                // the issue itself has to get clearly better
                if let t1 = rep.issue(issueID), t1.level.rawValue < t0.level.rawValue || (t1.level == t0.level && t1.deficit > t0.deficit - 2) { continue }
                // nothing new, and nothing else worse
                var ok = true
                for i in rep.issues where i.level != .note && i.id != issueID {
                    guard let old = rep0.issue(i.id) else { ok = false; break }
                    if i.level.rawValue < old.level.rawValue || i.deficit > old.deficit + 0.5 { ok = false; break }
                }
                if !ok || rep.cost >= rep0.cost { continue }
                let score = rep.cost + c.pre
                if best == nil || score < best!.score {
                    best = (score, l2, c.dx, c.dz)
                    sinceBest = 0
                }
            }
            if let b = best {
                let note = describe(lead, followers: group.count - 1, dx: b.dx, dz: b.dz, in: b.layout, rules: rules)
                return (b.layout, Move(issueID: issueID, lead: lid, dx: b.dx, dz: b.dz, note: note))
            }
        }
        return nil
    }

    /// Fixes everything it sensibly can, small nudges first. Returns the new layout, what moved, and the issues it had to leave.
    static func fixAll(_ l: Layout, rules: Rules, limit: Int = 16, skip: Set<String> = [], floors: Set<Floor> = [.main, .loft],
                       only: Set<String>? = nil) -> (layout: Layout, moves: [Move], left: [String]) {
        var cur = l
        var moves: [Move] = []
        var failed = skip
        for _ in 0..<limit {
            let rep = FitCheck.run(cur, rules: rules, floors: floors)
            // ties go in a fixed order: by where the piece is in the list, then by route
            func place(_ i: FitIssue) -> Int {
                if let n = cur.pieces.firstIndex(where: { $0.id == i.pieceID }) { return n }
                if let n = rep.routes.firstIndex(where: { "route-" + $0.id == i.id }) { return 1000 + n }
                return Int.max
            }
            // with only some pieces allowed to move, an issue none of them is part of can't be fixed: don't spend time on it
            if let only {
                for i in rep.issues where !failed.contains(i.id) {
                    let k = kind(i.id)
                    let leads = (k == "route" || k == "closet") ? i.movers : (i.pieceID.map { [$0] } ?? [])
                    if !leads.contains(where: { id in cur.piece(id).map { only.contains(rules.leader(of: $0, in: cur)?.id ?? id) } ?? false }) { failed.insert(i.id) }
                }
            }
            let todo = rep.issues.filter { canTry($0) && !failed.contains($0.id) }.sorted { a, b in
                let oa = order[kind(a.id)] ?? 3, ob = order[kind(b.id)] ?? 3
                if oa != ob { return oa < ob }
                let ca = (a.level == .problem ? 100 : 20) + a.deficit, cb = (b.level == .problem ? 100 : 20) + b.deficit
                if ca != cb { return ca > cb }
                let pa = place(a), pb = place(b)
                return pa != pb ? pa < pb : a.id < b.id
            }
            guard let next = todo.first else { break }
            if let r = fix(next.id, in: cur, rules: rules, floors: floors, only: only) {
                cur = r.layout
                moves.append(r.move)
            } else {
                failed.insert(next.id)
            }
        }
        let after = FitCheck.run(cur, rules: rules, floors: floors)
        return (cur, moves, after.issues.filter { $0.level != .note && !skip.contains($0.id) }.map(\.id))
    }
}
