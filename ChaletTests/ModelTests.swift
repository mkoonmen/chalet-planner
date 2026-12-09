import XCTest
@testable import Chalet

/// Rearrange, checked on thousands of layouts instead of the one tidy starting layout.
///
/// The generator makes the kinds of layouts a real person ends up with: furniture dragged anywhere, chairs shoved
/// into tables, pieces moved between floors, pieces added from the catalog, pieces deleted, custom sizes. Every
/// press of Rearrange on every one of them has to come back with a sensible room (see `check`).
/// Runs on the Mac build with a small count, and on Linux (ci/model.sh) with CHALET_FUZZ layouts.
final class ModelTests: XCTestCase {
    // MARK: random layouts

    struct Rng {
        var s: UInt64
        mutating func next() -> Double {
            s &+= 0x9E37_79B9_7F4A_7C15
            var z = s
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
        }
        mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
        mutating func int(_ n: Int) -> Int { min(n - 1, Int(next() * Double(n))) }
        mutating func pick<T>(_ a: [T]) -> T { a[int(a.count)] }
        mutating func chance(_ p: Double) -> Bool { next() < p }
    }

    /// `own` = only the move-in pieces, each on its own floor (so everything certainly fits).
    struct Start { let name: String; let layout: Layout; var own: Bool = true }

    static let addable = ["sofa3", "love", "arm", "coffee", "side", "tvstand", "book", "bookS", "dresser", "night", "bedQ", "desk", "chair",
                          "dining", "stool", "rug", "lamp", "monstera", "fiddle", "palm", "tent2", "minifridge", "shelf", "tote", "purifier",
                          "lsec", "ottoman", "recliner", "beanbag", "bench", "console", "cabinet", "wardrobe", "mirror", "officechair",
                          "standdesk", "barcart", "plantstand", "tuftChair", "extTableL", "boxP", "wallshelf", "tvwall"]

    func base(_ c: Catalog) -> Layout { Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets()) }

    /// Same as the app's "Move to the other floor".
    func moveFloor(_ l: inout Layout, _ id: String, rules: Rules) {
        guard let i = l.pieces.firstIndex(where: { $0.id == id }) else { return }
        l.pieces[i].floor = l.pieces[i].floor.other
        l.pieces[i].x = Plan.bound(l.pieces[i].floor).cx
        l.pieces[i].z = l.pieces[i].floor == .loft ? 105 : 165
        rules.clamp(&l.pieces[i])
    }

    func add(_ l: inout Layout, _ key: String, floor: Floor, rules: Rules, n: Int, at: (Double, Double)? = nil) {
        guard let inf = rules.catalog.catalogInfo(key) else { return }
        var p = Piece(id: "add\(n)", model: inf.key, name: inf.name, floor: floor, x: at?.0 ?? 105, z: at?.1 ?? (floor == .main ? 165 : 105),
                      watts: inf.watts, kind: inf.kind, status: .own)
        rules.clamp(&p)
        l.pieces.append(p)
    }

    /// Michael's layout from the screenshot (Dec 7): the desk brought down to the living room, with dining chairs pushed through it.
    func screenshotLayout(_ c: Catalog, rules: Rules, sofaInDining: Bool) -> Layout {
        var l = base(c)
        moveFloor(&l, "desk", rules: rules)
        func set(_ id: String, _ x: Double, _ z: Double, _ rot: Double) {
            guard let i = l.pieces.firstIndex(where: { $0.id == id }) else { return }
            l.pieces[i].x = x; l.pieces[i].z = z; l.pieces[i].rot = rot
        }
        set("desk", 120, 196, 0)
        set("chairN0", 108, 196, 0); set("chairN1", 126, 193, 180); set("chairS0", 112, 184, 0)
        set("palm", 96, 216, 0)
        if sofaInDining { set("sofa", 60, 92, 90) }
        return l
    }

    func randomLayout(_ c: Catalog, rules: Rules, seed: UInt64) -> Start {
        var rng = Rng(s: seed &* 7_919 &+ 13)
        var l = base(c)
        var tags: [String] = []
        var n = 0
        // start from one of the ready-made ideas sometimes
        if rng.chance(0.2) { l = LayoutIdea.both.applied(to: l); tags.append("ideas") }
        // pieces moved between floors
        if rng.chance(0.35) {
            for _ in 0..<(1 + rng.int(3)) {
                let movable = l.pieces.filter { $0.kind != "wall" }
                moveFloor(&l, rng.pick(movable).id, rules: rules)
            }
            tags.append("floors")
        }
        // pieces added from the catalog, dropped where the app drops them or dragged somewhere
        if rng.chance(0.5) {
            for _ in 0..<(1 + rng.int(5)) {
                n += 1
                let f: Floor = rng.chance(0.7) ? .main : .loft, B = Plan.bound(f)
                add(&l, rng.pick(Self.addable), floor: f, rules: rules, n: n, at: rng.chance(0.4) ? nil : (rng.range(B.x0, B.x1), rng.range(B.z0, B.z1)))
            }
            tags.append("added")
        }
        // pieces deleted
        if rng.chance(0.3) {
            for _ in 0..<(1 + rng.int(4)) where !l.pieces.isEmpty { l.pieces.remove(at: rng.int(l.pieces.count)) }
            tags.append("removed")
        }
        // custom sizes
        if rng.chance(0.15) {
            for _ in 0..<2 { let i = rng.int(l.pieces.count); l.pieces[i].sx = rng.range(0.7, 1.4); l.pieces[i].sz = rng.range(0.7, 1.4) }
            tags.append("sized")
        }
        // how messy: tidy, nudged, or dragged anywhere (what the first versions of Rearrange left behind)
        let mess = rng.next()
        if mess < 0.3 {
            tags.append("tidy")
        } else if mess < 0.55 {
            for i in l.pieces.indices where l.pieces[i].kind != "wall" && rng.chance(0.5) {
                l.pieces[i].x += rng.range(-14, 14); l.pieces[i].z += rng.range(-14, 14)
                rules.clamp(&l.pieces[i])
            }
            tags.append("nudged")
        } else {
            let share = mess < 0.8 ? 0.5 : 1.0
            for i in l.pieces.indices where l.pieces[i].kind != "wall" && rng.chance(share) {
                let B = Plan.bound(l.pieces[i].floor)
                l.pieces[i].x = rng.range(B.x0, B.x1); l.pieces[i].z = rng.range(B.z0, B.z1)
                l.pieces[i].rot = Double(rng.int(4)) * 90
                rules.clamp(&l.pieces[i])
            }
            tags.append(share < 1 ? "half-scrambled" : "scrambled")
        }
        let own = !tags.contains("floors") && !tags.contains("added") && !tags.contains("sized")
        return Start(name: "r\(seed) " + tags.joined(separator: "+"), layout: l, own: own)
    }

    // MARK: what a good result looks like

    struct Verdict { var fails: [String] = []; var notes: [String] = [] }

    /// Everything a press of Rearrange has to get right. `before` is what was on screen, `r` is what came back.
    func check(_ before: Layout, _ r: Rearranger.Result?, floor: Floor, rules: Rules, secs: Double, own: Bool, onlyOne: Bool, press: Int) -> Verdict {
        var v = Verdict()
        let movable = before.pieces.filter { $0.floor == floor && $0.kind != "wall" && $0.kind != "scale" }
        guard let r else {
            // nothing back is right only when the arrangement that fits is already on screen. With the move-in pieces that means
            // the last press said it was the only one (or the floor is nearly empty and already in order); with extra furniture
            // piled on, it means a press already happened, or the floor is in order as it stands.
            let inOrder = Rearranger.overlapping(before, floor: floor, rules: rules).isEmpty && Rearranger.designFaults(before, floor: floor, rules: rules).isEmpty
            let fine = own ? (onlyOne || (inOrder && movable.count <= 5)) : (press > 1 || inOrder)
            if movable.count >= 2 && !fine { v.fails.append("no-result") } else if movable.count >= 2 { v.notes.append("nothing-else-fits") }
            return v
        }
        let after = r.layout
        if secs > 8 { v.fails.append("slow") }
        // the same pieces, on the same floors; other floor and wall-hung pieces untouched
        if after.pieces.map(\.id) != before.pieces.map(\.id) { v.fails.append("piece-list-changed") }
        for (a, b) in zip(before.pieces, after.pieces) {
            if a.floor != b.floor { v.fails.append("changed-floor") }
            // the other floor, wall-hung pieces and the scale figure stay put (a wall piece may be raised to clear a desk, nothing else)
            var a2 = a
            if a.floor == floor && a.kind == "wall" { a2.lift = b.lift }
            if (a.floor != floor || a.kind == "wall" || a.kind == "scale") && a2 != b { v.fails.append("moved-untouchable") }
            if a.sx != b.sx || a.sz != b.sz || a.model != b.model || a.name != b.name { v.fails.append("changed-piece") }
        }
        // something actually changed
        // (the one exception: "there's no room for X" about a floor that's otherwise as good as it gets)
        if Rearranger.displacement(before, after, floor: floor) < 1 && r.unplaced.isEmpty { v.fails.append("no-change") }
        // nothing overlapping, nothing through a wall or a built-in
        let bad = Rearranger.overlapping(after, floor: floor, rules: rules)
        let was = Rearranger.overlapping(before, floor: floor, rules: rules)
        if bad.count > was.count { v.fails.append("more-overlaps") }
        if !r.unplaced.isEmpty {
            // "no room for X" is only an answer when there really is too much furniture on the floor
            if own { v.fails.append("no-room-for-own-piece") } else { v.notes.append("no-room") }
        } else {
            if bad.contains(where: { id in before.piece(id) != after.piece(id) }) { v.fails.append("moved-into-overlap") }
            if !bad.isEmpty { v.notes.append("overlaps-left") }
            // the room reads as a room
            for f in Rearranger.designFaults(after, floor: floor, rules: rules) { if own { v.fails.append(f) } else { v.notes.append(f) } }
        }
        return v
    }

    // MARK: the run

    struct Case: Encodable { let name: String; let floor: String; let press: Int; let design: String; let fails: [String]; let secs: Double; let before: [Piece]; let after: [Piece] }

    /// The layouts that matter most, one by one: the move-in plan, Michael's screenshot, the ready-made ideas.
    func testRearrangeNamedLayouts() throws {
        let c = try Catalog.load(), rules = Rules(catalog: c)
        let starts = [
            Start(name: "move-in", layout: base(c)),
            Start(name: "screenshot", layout: screenshotLayout(c, rules: rules, sofaInDining: false), own: false),
            Start(name: "screenshot-sofa-in-dining", layout: screenshotLayout(c, rules: rules, sofaInDining: true), own: false),
            Start(name: "ideas", layout: LayoutIdea.both.applied(to: base(c))),
            Start(name: "fixed", layout: Fixer.fixAll(base(c), rules: rules).layout)
        ]
        try run(starts, label: "named", presses: 6, rules: rules, keepAll: true)

        // and how good the answers are, not just that they're valid. From the move-in plan the only issues left on the main
        // floor are the three that come from pieces Rearrange leaves alone (the bar cabinet by the closet, the corner cabinet
        // by the dining chair, the green wall over the heater); the loft comes out with none.
        let moveIn = base(c)
        let main = try XCTUnwrap(Rearranger.rearrange(moveIn, floor: .main, rules: rules))
        let leftOver = Set(main.report.issues.filter { $0.level == .problem }.map(\.id))
        XCTAssertTrue(leftOver.isSubset(of: ["closet-main", "route-door-closet", "heat-greenwall"]), "\(leftOver)")
        XCTAssertEqual(main.layout.piece("table")?.rot, moveIn.piece("table")?.rot, "the first arrangement keeps the dining table the way it's turned")
        XCTAssertEqual(main.layout.piece("bar"), moveIn.piece("bar"))
        XCTAssertEqual(main.layout.piece("corner"), moveIn.piece("corner"))
        let loft = try XCTUnwrap(Rearranger.rearrange(moveIn, floor: .loft, rules: rules))
        XCTAssertEqual(loft.report.problems, 0, "\(loft.report.issues.map(\.id))")
        // the screenshot layout: every chair back at the table, the desk on a wall with clear floor in front, nothing overlapping
        let shot = screenshotLayout(c, rules: rules, sofaInDining: true)
        let fixed = try XCTUnwrap(Rearranger.rearrange(shot, floor: .main, rules: rules))
        XCTAssertEqual(Rearranger.overlapping(fixed.layout, floor: .main, rules: rules), [])
        XCTAssertEqual(Rearranger.designFaults(fixed.layout, floor: .main, rules: rules), [])
        XCTAssertEqual(fixed.unplaced, [])
        XCTAssertLessThanOrEqual(fixed.report.problems, 3, "\(fixed.report.issues.filter { $0.level == .problem }.map(\.id))")
        XCTAssertEqual(rules.room(try XCTUnwrap(fixed.layout.piece("sofa"))), "living")
        // a chair shoved through the table is a bump now, and "Fix it" slides just the chair back out to the edge
        var shoved = moveIn
        let ci = try XCTUnwrap(shoved.pieces.firstIndex { $0.id == "chairN1" }), table = try XCTUnwrap(shoved.piece("table"))
        shoved.pieces[ci].z = table.z
        XCTAssertNotNil(FitCheck.run(shoved, rules: rules, floors: [.main]).issue("bump-chairN1"))
        let unshoved = try XCTUnwrap(Fixer.fix("bump-chairN1", in: shoved, rules: rules)).layout
        XCTAssertEqual(unshoved.piece("table"), shoved.piece("table"))
        XCTAssertTrue(rules.clashes(try XCTUnwrap(unshoved.piece("chairN1")), in: unshoved).isEmpty)
        // adding a piece or bringing one down a floor never lands it on top of something
        var crowded = moveIn
        moveFloor(&crowded, "desk", rules: rules)
        let dropped = rules.freeSpot(try XCTUnwrap(crowded.piece("desk")), in: crowded)
        crowded.pieces[try XCTUnwrap(crowded.pieces.firstIndex { $0.id == "desk" })] = dropped
        XCTAssertTrue(rules.clashes(dropped, in: crowded).isEmpty, "\(rules.clashes(dropped, in: crowded))")
    }

    func testRearrangeFuzz0() throws { try fuzz(0) }
    func testRearrangeFuzz1() throws { try fuzz(1) }
    func testRearrangeFuzz2() throws { try fuzz(2) }
    func testRearrangeFuzz3() throws { try fuzz(3) }

    /// Dragging: a piece's middle lines up with the middle of what it's next to, and only then.
    func testDraggingLinesUpMiddles() throws {
        let c = try Catalog.load(), rules = Rules(catalog: c)
        var home = base(c)
        home.pieces.removeAll { $0.kind == "rug" }      // (the rug's middle is half an inch from the sofa's: either would do)
        let sofa = rules.hull(try XCTUnwrap(home.piece("sofa")))
        // the coffee table 1.5 inches off the sofa's middle, front to back: pulled onto it, with a line across the room
        var coffee = try XCTUnwrap(home.piece("coffee"))
        coffee.z += sofa.cz - rules.hull(coffee).cz + 1.5
        var lines = rules.align(&coffee, in: home, freeX: true, freeZ: true)
        XCTAssertEqual(rules.hull(coffee).cz, sofa.cz, accuracy: 0.01)
        XCTAssertTrue(lines.contains { !$0.alongZ }, "\(lines)")
        XCTAssertTrue(lines.allSatisfy { rules.holds($0, for: coffee) })
        // five inches off is not lined up, and is left alone
        coffee.z += 5
        let z = coffee.z
        lines = rules.align(&coffee, in: home, freeX: false, freeZ: true)
        XCTAssertEqual(coffee.z, z)
        XCTAssertTrue(lines.isEmpty)
        // a direction that just snapped to an edge is not touched
        coffee.z = z - 5 + 1
        let z2 = coffee.z
        XCTAssertTrue(rules.align(&coffee, in: home, freeX: false, freeZ: false).isEmpty)
        XCTAssertEqual(coffee.z, z2)
        // nothing lines up with something across the room, and plants and wall pieces never do
        var palm = try XCTUnwrap(home.piece("palm"))
        XCTAssertTrue(rules.align(&palm, in: home, freeX: true, freeZ: true).isEmpty)
    }

    /// Move-in day: every piece gets tape-measure readings off the walls, and they put it back where the plan has it.
    func testMoveInTapeReadings() throws {
        let c = try Catalog.load(), rules = Rules(catalog: c)
        let home = base(c)
        let steps = MoveIn.order(home, rules: rules, report: FitCheck.run(home, rules: rules))
        XCTAssertEqual(steps.count, home.pieces.filter { $0.kind != "scale" }.count)
        var lines: [String] = []
        for s in steps {
            let p = s.piece, h = rules.hull(p), B = Plan.bound(p.floor)
            XCTAssertGreaterThanOrEqual(s.tape.count, 2, p.name)
            for t in s.tape.prefix(2) {
                XCTAssertGreaterThanOrEqual(t.dist, 0)
                XCTAssertFalse(t.from.contains("heater"), p.name)
                // each reading is no longer than the distance to the outer wall on that side
                XCTAssertLessThanOrEqual(t.dist, max(B.w, B.d))
            }
            // the two readings are one across and one along: together they can't both be longer than to the nearer outer walls
            let across = min(h.x0 - B.x0, B.x1 - h.x1), along = min(h.z0 - B.z0, B.z1 - h.z1)
            let got = s.tape.prefix(2).map(\.dist).sorted(), want = [max(0, across), max(0, along)].sorted()
            XCTAssertLessThanOrEqual(got[0], want[0] + 0.5, p.name)
            XCTAssertLessThanOrEqual(got[1], want[1] + 0.5, p.name)
            if p.kind == "wall" {
                XCTAssertEqual(s.tape.count, 3, p.name)
                XCTAssertTrue(MoveIn.tapeText(s.tape).hasSuffix(" up"), MoveIn.tapeText(s.tape))
            }
            XCTAssertLessThan(MoveIn.tapeText(s.tape).count, 80, "too long for one line of the printed sheet")
            lines.append("tape: \(p.name): \(MoveIn.tapeText(s.tape))")
        }
        let out = ProcessInfo.processInfo.environment["CHALET_OUT"] ?? NSTemporaryDirectory()
        try? lines.joined(separator: "\n").write(toFile: out + "/tape.txt", atomically: true, encoding: .utf8)
        // the sectional stands on the end wall in the plan he approved
        let sofa = try XCTUnwrap(steps.first { $0.piece.id == "sofa" })
        XCTAssertTrue(MoveIn.tapeText(sofa.tape).contains("the sofa wall"), MoveIn.tapeText(sofa.tape))
    }

    /// Dragging: a piece stops at what it's pushed into, slides along it, and hops over once the finger is past the middle.
    func testDraggingKeepsPiecesOutOfThings() throws {
        let c = try Catalog.load(), rules = Rules(catalog: c)
        let home = base(c)
        // the coffee table pushed 8 inches into the end wall's sofa stops against the sofa instead of going in
        var coffee = try XCTUnwrap(home.piece("coffee"))
        let was = rules.hull(coffee)
        coffee.x -= was.x0 - 30          // (its near edge 30 inches from the end wall: well into the middle of the sectional)
        XCTAssertFalse(rules.clashes(coffee, in: home).isEmpty)
        XCTAssertTrue(rules.keepClear(&coffee, in: home))
        XCTAssertTrue(rules.clashes(coffee, in: home).isEmpty, "\(rules.clashes(coffee, in: home))")
        // a dining chair shoved right through the table comes back out to where a chair tucks, not all the way out
        var chair = try XCTUnwrap(home.piece("chairN1")), table = try XCTUnwrap(home.piece("table"))
        chair.z = table.z
        XCTAssertTrue(rules.keepClear(&chair, in: home))
        XCTAssertTrue(rules.clashes(chair, in: home).isEmpty)
        let ch = rules.hull(chair), th = rules.hull(table)
        XCTAssertGreaterThan(min(ch.z1, th.z1) - max(ch.z0, th.z0), 10, "still tucked under the table")
        // a piece that's clear of everything is left exactly where the finger put it
        var palm = try XCTUnwrap(home.piece("palm"))
        if rules.clashes(palm, in: home).isEmpty {
            let before = (palm.x, palm.z)
            XCTAssertFalse(rules.keepClear(&palm, in: home))
            XCTAssertEqual(palm.x, before.0); XCTAssertEqual(palm.z, before.1)
        }
        // a rug goes under anything
        var rug = try XCTUnwrap(home.pieces.first { $0.kind == "rug" })
        rug.x = table.x; rug.z = table.z
        XCTAssertFalse(rules.keepClear(&rug, in: home))
        // any piece dropped anywhere on its floor: afterwards it's either clear of everything, or (boxed in) exactly where
        // it was dropped
        var rng = Rng(s: 7), held = 0, boxed = 0, free = 0
        for i in 0..<1500 {
            var p = home.pieces[i % home.pieces.count]
            if p.ignoresBumps { continue }
            let B = Plan.bound(p.floor)
            p.x = B.x0 + rng.next() * B.w; p.z = B.z0 + rng.next() * B.d
            if rng.next() < 0.3 { p.rot = Double(Int(rng.next() * 4)) * 90 }
            rules.clamp(&p)
            let drop = (p.x, p.z), wasClear = rules.clashes(p, in: home).isEmpty
            let moved = rules.keepClear(&p, in: home)
            if moved {
                held += 1
                XCTAssertTrue(rules.clashes(p, in: home).isEmpty, "\(p.id) at \(drop) moved to \(p.x), \(p.z) still on \(rules.clashes(p, in: home))")
                XCTAssertLessThan(hypot(p.x - drop.0, p.z - drop.1), 150)
            } else {
                XCTAssertEqual(p.x, drop.0); XCTAssertEqual(p.z, drop.1)
                if wasClear { free += 1 } else { boxed += 1 }
            }
        }
        print("drag: held \(held), free \(free), boxed in \(boxed)")
        XCTAssertGreaterThan(held, 300)
        XCTAssertLessThan(boxed, held / 4, "most drops onto something find a clear spot beside it")
    }

    /// Particular random layouts again, with everything written out (CHALET_SEEDS=277,520): the ones a big run tripped on.
    func testRearrangeSeeds() throws {
        let seeds = (ProcessInfo.processInfo.environment["CHALET_SEEDS"] ?? "").split(separator: ",").compactMap { UInt64($0.trimmingCharacters(in: .whitespaces)) }
        guard !seeds.isEmpty else { return }
        let c = try Catalog.load(), rules = Rules(catalog: c)
        try run(seeds.map { randomLayout(c, rules: rules, seed: $0) }, label: "seeds", presses: 4, rules: rules, keepAll: true, traceAll: true)
    }

    /// Random layouts, split four ways so the Linux run can do them side by side.
    func fuzz(_ shard: Int) throws {
        let c = try Catalog.load(), rules = Rules(catalog: c)
        let count = Int(ProcessInfo.processInfo.environment["CHALET_FUZZ"] ?? "") ?? 12
        let starts = (0..<count).filter { $0 % 4 == shard }.map { randomLayout(c, rules: rules, seed: UInt64($0 + 1)) }
        try run(starts, label: "fuzz\(shard)", presses: 3, rules: rules, keepAll: false)
    }

    func run(_ starts: [Start], label: String, presses: Int, rules: Rules, keepAll: Bool, traceAll: Bool = false) throws {
        var cases: [Case] = [], tally: [String: Int] = [:], pressed = 0, worst = 0.0, total = 0.0, clean = 0
        var failedNames: [String] = [], designs: [String] = []
        for (si, s) in starts.enumerated() {
            for floor in [Floor.main, .loft] {
                var cur = s.layout
                var seen: [Layout] = []
                var onlyOne = false
                for press in 1...presses {
                    var traced: [String] = []
                    Rearranger.trace = keepAll && (press == 1 || traceAll) ? { traced.append("        " + $0) } : nil
                    let t0 = Date()
                    let r = Rearranger.rearrange(cur, floor: floor, rules: rules)
                    let secs = Date().timeIntervalSince(t0)
                    var v = check(cur, r, floor: floor, rules: rules, secs: secs, own: s.own, onlyOne: onlyOne, press: press)
                    // pressing Again walks through the arrangements: nothing comes back around until they've all been shown
                    if let r, let n = r.choices, seen.suffix(n - 1).contains(where: { Rearranger.displacement($0, r.layout, floor: floor) < 1 }) {
                        if s.own { v.fails.append("repeat") } else { v.notes.append("repeat") }
                    }
                    pressed += 1; total += secs; worst = max(worst, secs)
                    if v.fails.isEmpty { clean += 1 }
                    for f in Set(v.fails) { tally[f, default: 0] += 1 }
                    for n in Set(v.notes) { tally["note:" + n, default: 0] += 1 }
                    if !v.fails.isEmpty { failedNames.append("\(s.name) \(floor.rawValue) #\(press): \(Set(v.fails).sorted().joined(separator: ","))") }
                    if keepAll { designs.append("\(s.name) \(floor.rawValue) #\(press): \(r.map { "\($0.design) [\($0.index)/\($0.choices ?? 0)] problems \($0.before)→\($0.report.problems) \($0.report.issues.filter { $0.level == .problem }.map(\.id).joined(separator: " "))\($0.unplaced.isEmpty ? "" : " NO ROOM FOR \($0.unplaced)")" } ?? "(nothing else fits)") \(String(format: "%.2fs", secs))") }
                    if keepAll, press == 1 || traceAll { designs.append(contentsOf: traced) }
                    if keepAll, press == 1, let r {
                        for i in r.report.issues where i.level == .problem { designs.append("      \(i.id): \(i.title) | \(i.detail.prefix(70))") }
                    }
                    if keepAll || !v.fails.isEmpty || (si % 10 == 0 && press == 1) {
                        cases.append(Case(name: s.name, floor: floor.rawValue, press: press, design: r?.design ?? "(none)", fails: Array(Set(v.fails + v.notes)).sorted(),
                                          secs: secs, before: cur.pieces.filter { $0.floor == floor }, after: (r?.layout ?? cur).pieces.filter { $0.floor == floor }))
                    }
                    guard let r else { break }
                    onlyOne = (r.choices ?? 2) == 1
                    seen.append(r.layout)
                    cur = r.layout
                }
            }
        }
        var lines = ["\(label): layouts \(starts.count), presses \(pressed), clean \(clean), failed \(pressed - clean)",
                     String(format: "time: average %.2fs, worst %.2fs", total / Double(max(1, pressed)), worst)]
        for (k, n) in tally.sorted(by: { $0.value > $1.value }) { lines.append("  \(k): \(n)") }
        lines.append(contentsOf: failedNames.prefix(40))
        lines.append(contentsOf: designs)
        let summary = lines.joined(separator: "\n") + "\n"
        print(summary)
        let out = ProcessInfo.processInfo.environment["CHALET_OUT"] ?? NSTemporaryDirectory()
        try? summary.write(toFile: out + "/\(label).txt", atomically: true, encoding: .utf8)
        if label == "named" { try? summary.write(toFile: "/tmp/chalet-rearrange.txt", atomically: true, encoding: .utf8) }
        if let data = try? JSONEncoder().encode(Array(cases.prefix(160))) { try? data.write(to: URL(fileURLWithPath: out + "/cases-\(label).json")) }
        XCTAssertEqual(pressed - clean, 0, "\n" + summary)
    }
}
