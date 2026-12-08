import XCTest
#if canImport(simd)
import simd
#endif
@testable import Chalet

@MainActor
final class RulesTests: XCTestCase {
    private func catalog() throws -> Catalog { try Catalog.load() }

    func testModelLoads() throws {
        let c = try catalog()
        XCTAssertEqual(c.manifest.pieces.count, 25)
        XCTAssertGreaterThan(c.manifest.catalog.count, 40)
        for p in c.defaultPieces() { XCTAssertNotNil(c.info[p.model], p.model) }
    }

    /// The approved layout should only flag the one real problem: the green wall's planter over the heater.
    func testApprovedLayoutBumps() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        var flagged: [String: [String]] = [:]
        for p in layout.pieces {
            let hits = rules.clashes(p, in: layout)
            if !hits.isEmpty { flagged[p.id] = hits }
        }
        XCTAssertEqual(Array(flagged.keys), ["greenwall"], "\(flagged)")
        XCTAssertEqual(flagged["greenwall"], ["the baseboard heater"])
    }

    func testCordsAndLoads() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        let tv = try XCTUnwrap(layout.piece("tv"))
        let cord = try XCTUnwrap(rules.cord(tv, in: layout))
        XCTAssertEqual(cord.outlet.label, "Stair wall, TV corner")
        XCTAssertLessThan(cord.length, Plan.cordLength)
        let loads = rules.loads(layout)
        XCTAssertFalse(loads.values.contains { $0.watts > Plan.circuitLimit })
    }

    func testSnapPullsPieceToWall() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        var layout = Layout(id: "t", name: "t", pieces: [], outlets: [])
        var p = Piece(id: "x", model: "c_dresser", name: "Dresser", floor: .main, x: 105, z: 0)
        let half = rules.hull(p).d / 2
        p.z = half + 2.5 + 40   // away from everything
        layout.pieces = [p]
        XCTAssertFalse(rules.snap(&p, in: layout))
        p.z = half + 2.5         // 2.5" off the back wall
        XCTAssertTrue(rules.snap(&p, in: layout))
        XCTAssertEqual(rules.hull(p).z0, 0, accuracy: 0.01)
    }

    func testRotationFootprint() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        var p = Piece(id: "x", model: "c_bench", name: "Bench", floor: .main, x: 100, z: 150)
        let a = rules.hull(p)
        p.rot = 90
        let b = rules.hull(p)
        XCTAssertEqual(a.w, b.d, accuracy: 0.01)
        XCTAssertEqual(a.d, b.w, accuracy: 0.01)
    }

    func testSunIsSouthAtNoonInWinter() {
        var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 21
        let date = Calendar(identifier: .gregorian).date(from: c)!
        let noon = SunPath.position(on: date, minutes: 12 * 60)
        XCTAssertEqual(noon.azimuth, 180, accuracy: 8)
        XCTAssertEqual(noon.elevation, 25.7, accuracy: 3)
        let night = SunPath.position(on: date, minutes: 21 * 60)
        XCTAssertLessThan(night.elevation, 0)
    }

    /// A layout saved by version 1 gets the LIKIMIO bed moved flush to the wall and the picked products marked "To buy".
    func testUpgradeFromFirstVersion() throws {
        let c = try catalog()
        var old = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: [])
        for i in old.pieces.indices {
            old.pieces[i].status = .own
            old.pieces[i].store = nil
            old.pieces[i].link = nil
            if old.pieces[i].id == "bed" { old.pieces[i].name = "Cal king bed"; old.pieces[i].x = 63.3; old.pieces[i].z = 45.11; old.pieces[i].watts = 0 }
        }
        c.upgrade(&old)
        let bed = try XCTUnwrap(old.piece("bed"))
        XCTAssertEqual(bed.name, "LIKIMIO Cal king bed (green)")
        XCTAssertEqual(bed.status, .toBuy)
        XCTAssertEqual(bed.link, "https://a.co/d/04An0U7m")
        XCTAssertEqual(bed.z, 45.25, accuracy: 0.01)
        XCTAssertEqual(bed.watts, 30)
        XCTAssertEqual(old.piece("chairS1")?.status, .toBuy)
        XCTAssertEqual(old.piece("sofa")?.status, .own)
        XCTAssertEqual(old.rev, 4)
        let size = Rules(catalog: c).size(bed)
        XCTAssertEqual(size.d, 90.5, accuracy: 0.1)
    }

    func testFitCheckOnTheApprovedLayout() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        let report = FitCheck.run(layout, rules: rules)
        // the green wall's planter sits over the heater in the approved layout
        XCTAssertTrue(report.issues.contains { $0.id == "heat-greenwall" && $0.level == .problem }, "\(report.issues.map(\.title))")
        XCTAssertFalse(report.issues.contains { $0.id.hasPrefix("door-") || $0.id.hasPrefix("landing-") })
        XCTAssertEqual(report.routes.count, 9)
        for r in report.routes { XCTAssertGreaterThan(r.width, 0, r.route.name) }
        // the palm by the front door narrows the way in, and the shoe cabinet is the other side of that pinch
        let entry = try XCTUnwrap(report.issue("route-door-sofa"), "\(report.issues.map(\.id))")
        XCTAssertTrue(entry.movers.contains("palm"), "\(entry.movers)")
        // the Cal king leaves about 18″ between the bed and the desk
        XCTAssertEqual(try XCTUnwrap(report.issue("seat-desk-2")).deficit, 12, accuracy: 1.5)
        // the bar cabinet stands about 16″ in front of the closet doors
        XCTAssertEqual(try XCTUnwrap(report.issue("closet-main")).deficit, 14.1, accuracy: 1.5)
        XCTAssertEqual(report.issue("closet-main")?.movers, ["bar"])
        // a 65″ TV seen from the sectional is a note, never a fault
        XCTAssertEqual(report.issue("tv-tv")?.level, .note)
        dump("BEFORE", report, layout)
    }

    private func dump(_ title: String, _ report: FitReport, _ layout: Layout, moves: [Fixer.Move] = []) {
        var lines = ["== \(title): \(report.problems) problems, \(report.warnings) warnings, cost \(Int(report.cost))"]
        for i in report.issues { lines.append("  \(i.level) \(i.id) | \(i.title) | \(i.detail) | deficit \(String(format: "%.1f", i.deficit)) movers \(i.movers)") }
        for r in report.routes { lines.append("  route \(r.route.id) \(String(format: "%.1f", r.width))") }
        for m in moves { lines.append("  move \(m.issueID) \(m.lead) \(m.dx) \(m.dz) | \(m.note)") }
        let url = URL(fileURLWithPath: "/tmp/chalet-fit.txt")
        let old = title == "BEFORE" ? "" : ((try? String(contentsOf: url, encoding: .utf8)) ?? "")
        try? (old + lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    func testTableBringsItsChairs() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: [])
        let table = try XCTUnwrap(layout.piece("table")), desk = try XCTUnwrap(layout.piece("desk"))
        XCTAssertEqual(Set(rules.followers(of: table, in: layout)), ["chairN0", "chairN1", "chairN2", "chairS0", "chairS1", "chairS2"])
        XCTAssertEqual(rules.followers(of: desk, in: layout), ["deskchair"])
        XCTAssertEqual(rules.leader(of: try XCTUnwrap(layout.piece("chairS1")), in: layout)?.id, "table")
        // a chair pulled well away from the table is on its own again
        var apart = layout
        let i = try XCTUnwrap(apart.pieces.firstIndex { $0.id == "chairS1" })
        apart.pieces[i].z += 30
        XCTAssertNil(rules.leader(of: apart.pieces[i], in: apart))
        XCTAssertEqual(rules.followers(of: table, in: apart).count, 5)
        // tucked chairs don't count as bumping into their table
        XCTAssertTrue(rules.clashes(table, in: layout).isEmpty)
    }

    func testRoomBehindChairs() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        var layout = Layout(id: "t", name: "t", pieces: c.defaultPieces().filter { $0.floor == .main && ($0.id == "table" || $0.id.hasPrefix("chair")) }, outlets: [])
        // alone in the room: plenty of space on both sides
        for i in layout.pieces.indices { layout.pieces[i].z += 90 }
        XCTAssertFalse(FitCheck.run(layout, rules: rules, floors: [.main]).issues.contains { $0.id.hasPrefix("seat-") })
        // slide the set until the table edge is 20″ from the front wall (17″ from the heater there): those chairs can't pull out
        let table = try XCTUnwrap(layout.piece("table"))
        let shift = (234 - 20) - rules.hull(table).z1
        for i in layout.pieces.indices { layout.pieces[i].z += shift }
        let report = FitCheck.run(layout, rules: rules, floors: [.main])
        let seat = try XCTUnwrap(report.issue("seat-table-3"), "\(report.issues.map(\.id))")
        XCTAssertEqual(seat.level, .problem)
        XCTAssertEqual(seat.deficit, 13, accuracy: 0.6)
    }

    func testGettingThingsIn() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        var p = Piece(id: "x", model: "c_wardrobe", name: "Armoire", floor: .loft, x: 60, z: 70)
        let s = rules.size(p)
        p.sx = 40 / s.w; p.sz = 38 / s.d; p.sy = 70 / s.h   // 40 × 38 × 70 in one piece
        var layout = Layout(id: "t", name: "t", pieces: [p], outlets: [])
        XCTAssertEqual(FitCheck.run(layout, rules: rules).issue("entry-x")?.level, .problem)
        // wide enough openings, or a piece that comes apart, clear it
        layout.doorWidth = 44; layout.stairWidth = 44
        XCTAssertNil(FitCheck.run(layout, rules: rules).issue("entry-x"))
        layout.doorWidth = nil; layout.stairWidth = nil
        layout.pieces[0].flat = true
        XCTAssertNil(FitCheck.run(layout, rules: rules).issue("entry-x"))
        layout.pieces[0].flat = nil
        layout.pieces[0].name = "Bookshelves"
        XCTAssertTrue(layout.pieces[0].comesApart)
        // fits the door but not the 30″ stairs
        layout.pieces[0].name = "Armoire"
        layout.pieces[0].sx = 31.5 / s.w
        XCTAssertTrue(FitCheck.run(layout, rules: rules).issue("entry-x")?.title.contains("stairs") ?? false)
        // on the main floor the same piece only has to clear the door, with half an inch to spare each side
        layout.pieces[0].floor = .main
        layout.pieces[0].z = 160
        XCTAssertEqual(FitCheck.run(layout, rules: rules).issue("entry-x")?.level, .warning)
    }

    func testOneFixMovesOneThing() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        let r = try XCTUnwrap(Fixer.fix("heat-greenwall", in: layout, rules: rules))
        XCTAssertEqual(r.move.lead, "greenwall")
        let changed = zip(layout.pieces, r.layout.pieces).filter { pair in pair.0 != pair.1 }.map { pair in pair.0.id }
        XCTAssertEqual(changed, ["greenwall"])
        XCTAssertNil(FitCheck.run(r.layout, rules: rules).issue("heat-greenwall"))
        XCTAssertEqual(r.move.note, "Moved the green wall 10″ away from the sofa wall.")
        // the desk has nowhere to go (bed on one side, half wall on the other), so there's no fix to offer
        XCTAssertNil(Fixer.fix("seat-desk-2", in: layout, rules: rules))
    }

    func testFixWhatICan() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        let before = FitCheck.run(layout, rules: rules)
        let r = Fixer.fixAll(layout, rules: rules)
        let after = FitCheck.run(r.layout, rules: rules)
        dump("AFTER FIX", after, r.layout, moves: r.moves)
        XCTAssertFalse(r.moves.isEmpty)
        XCTAssertLessThan(after.cost, before.cost)
        XCTAssertLessThan(after.problems, before.problems)
        // heaters are clear, nothing bumps, nothing new turned up
        XCTAssertFalse(after.issues.contains { $0.id.hasPrefix("heat-") || $0.id.hasPrefix("bump-") }, "\(after.issues.map(\.id))")
        for i in after.issues where i.level != .note { XCTAssertNotNil(before.issue(i.id), "new issue \(i.id)") }
        for p in r.layout.pieces {
            XCTAssertTrue(rules.clashes(p, in: r.layout).isEmpty, "\(p.id) \(rules.clashes(p, in: r.layout))")
            XCTAssertEqual(p.rot, layout.piece(p.id)?.rot)   // fixes never turn anything
        }
        // furniture standing against a wall stays put
        for id in ["shoe", "corner", "bar", "pantry", "tent", "tv", "desk"] {
            XCTAssertEqual(r.layout.piece(id)?.x, layout.piece(id)?.x, id)
            XCTAssertEqual(r.layout.piece(id)?.z, layout.piece(id)?.z, id)
        }
        // the way in from the front door is no longer squeezed by the palm
        XCTAssertNotEqual(after.issue("route-door-sofa")?.level, .problem)
        XCTAssertNotEqual(r.layout.piece("palm")?.z, layout.piece("palm")?.z)
        // ...and the palm went somewhere sensible: still in the living room, against something, not in front of the TV
        let palm = try XCTUnwrap(r.layout.piece("palm"))
        XCTAssertEqual(rules.room(palm), "living")
        XCTAssertTrue(Fixer.against(palm, in: r.layout, rules: rules, wallsOnly: false))
        XCTAssertNil(FitCheck.blockedView(palm, rules: rules, zones: FitCheck.viewZones(r.layout, rules: rules, floor: .main)))
        XCTAssertNotNil(r.moves.first { $0.lead == "palm" && $0.note.contains("to beside") }, "\(r.moves.map(\.note))")
    }

    func testKeepsTheTVInView() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        var layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        XCTAssertFalse(FitCheck.run(layout, rules: rules).issues.contains { $0.id.hasPrefix("view-") })
        let zones = FitCheck.viewZones(layout, rules: rules, floor: .main)
        XCTAssertEqual(zones.map(\.tv), ["tv"])
        XCTAssertEqual(zones.first?.seat, "sofa")
        // the palm stood between the sectional and the TV hides part of the screen
        let i = try XCTUnwrap(layout.pieces.firstIndex { $0.id == "palm" })
        layout.pieces[i].x = 110
        layout.pieces[i].z = 135
        let report = FitCheck.run(layout, rules: rules, floors: [.main])
        XCTAssertEqual(report.issue("view-palm")?.level, .warning)
        // and the one-tap fix takes it out of the way without leaving the living room
        let fixed = try XCTUnwrap(Fixer.fix("view-palm", in: layout, rules: rules))
        let palm = try XCTUnwrap(fixed.layout.piece("palm"))
        XCTAssertNil(FitCheck.run(fixed.layout, rules: rules, floors: [.main]).issue("view-palm"))
        XCTAssertEqual(rules.room(palm), "living")
        // low things (the coffee table) don't count
        XCTAssertNil(report.issue("view-coffee"))
    }

    func testRoomsAndPathWidths() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: [])
        XCTAssertEqual(rules.room(try XCTUnwrap(layout.piece("sofa"))), "living")
        XCTAssertEqual(rules.room(try XCTUnwrap(layout.piece("table"))), "dining")
        XCTAssertEqual(rules.room(try XCTUnwrap(layout.piece("bed"))), "bedroom")
        XCTAssertEqual(Plan.room(.main, x: 150, z: 60), "kitchen")
        // every stretch of a path is at least as wide as the path's narrowest point
        for r in FitCheck.run(layout, rules: rules).routes {
            XCTAssertEqual(r.widths.count, r.path.count, r.route.id)
            XCTAssertEqual(r.widths.min() ?? 0, r.width, accuracy: 0.01, r.route.id)
        }
    }

    /// A layout saved before chairs tucked in gets its untouched dining chairs pushed in.
    func testUpgradeTucksChairs() throws {
        let c = try catalog()
        var old = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: [], rev: 2)
        for i in old.pieces.indices {
            if old.pieces[i].id.hasPrefix("chairN") { old.pieces[i].z = 43.84 }
            if old.pieces[i].id.hasPrefix("chairS") { old.pieces[i].z = 88.16 }
            if old.pieces[i].id == "chairS2" { old.pieces[i].x += 12 }   // this one was moved by hand
        }
        c.upgrade(&old)
        XCTAssertEqual(try XCTUnwrap(old.piece("chairN0")).z, 52.84, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(old.piece("chairS0")).z, 79.16, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(old.piece("chairS2")).z, 88.16, accuracy: 0.01)
        XCTAssertEqual(old.rev, 4)
    }

    func testDoorSwingAndLandingAreCaught() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let shoe = Piece(id: "x", model: "c_cabinet", name: "Cabinet", floor: .main, x: 190, z: 222)
        let layout = Layout(id: "t", name: "t", pieces: [shoe], outlets: Plan.defaultOutlets())
        let ids = FitCheck.run(layout, rules: rules).issues.map(\.id)
        XCTAssertTrue(ids.contains("door-x"))
        XCTAssertTrue(ids.contains("landing-x"))
        XCTAssertTrue(FitCheck.touchesDoorSwing(Rect(x0: 180, z0: 210, x1: 200, z1: 230)))
        XCTAssertFalse(FitCheck.touchesDoorSwing(Rect(x0: 100, z0: 150, x1: 140, z1: 180)))
    }

    func testBlockedPathIsMeasured() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        // a wall of wardrobes across the living room cuts the front door off from the kitchen side
        let wall = (0..<5).map { i in Piece(id: "w\(i)", model: "c_wardrobe", name: "Wardrobe", floor: .main, x: 20 + Double(i) * 40, z: 140) }
        let layout = Layout(id: "t", name: "t", pieces: wall, outlets: [])
        let grid = ClearanceGrid(layout: layout, rules: rules, floor: .main)
        let r = grid.widestPath(WalkRoute(id: "a", name: "a", floor: .main, from: SIMD2(186, 220), to: SIMD2(150, 55)))
        XCTAssertLessThan(r.width, Places.blocked)
    }

    func testLoftHeadroomSlopes() {
        XCTAssertEqual(Places.ceiling(.loft, z: 50), 90, accuracy: 0.1)
        XCTAssertLessThan(Places.ceiling(.loft, z: 132), 80)
    }

    func testFloorPlanPDF() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "Move-in layout", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        let url = try XCTUnwrap(PlanPDF.make(layout, rules: rules, fit: FitCheck.run(layout, rules: rules)))
        let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        XCTAssertGreaterThan(size, 8000)
        // keep a copy for the cloud build's screenshots
        try? FileManager.default.removeItem(atPath: "/tmp/chalet-plan.pdf")
        try? FileManager.default.copyItem(at: url, to: URL(fileURLWithPath: "/tmp/chalet-plan.pdf"))
    }

    func testSavedFileRoundTrip() throws {
        let c = try catalog()
        let l = Layout(id: "t", name: "Test", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets(), budget: 2500)
        let data = try LayoutFile.encoder().encode(l)
        let back = try LayoutFile.decoder().decode(Layout.self, from: data)
        XCTAssertEqual(back.pieces.count, l.pieces.count)
        XCTAssertEqual(back.budget, 2500)
    }

    func testLayoutIdeas() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        let before = FitCheck.run(layout, rules: rules)
        XCTAssertNotNil(before.issue("seat-desk-2"))
        for idea in LayoutIdea.all {
            let l = idea.applied(to: layout)
            XCTAssertTrue(idea.matches(l), idea.id)
            XCTAssertFalse(idea.matches(layout), idea.id)
            let r = FitCheck.run(l, rules: rules)
            for p in l.pieces { XCTAssertTrue(rules.clashes(p, in: l).filter { $0 != Places.heater }.isEmpty, "\(idea.id): \(p.id) \(rules.clashes(p, in: l))") }
            for i in r.issues where i.level != .note { XCTAssertNotNil(before.issue(i.id), "\(idea.id) adds \(i.id): \(i.title)") }
            XCTAssertLessThan(r.cost, before.cost, idea.id)
        }
        let desk = FitCheck.run(LayoutIdea.deskEndWall.applied(to: layout), rules: rules)
        XCTAssertFalse(desk.issues.contains { $0.id.hasPrefix("seat-desk") }, "\(desk.issues.map(\.id))")
        XCTAssertEqual(rules.followers(of: try XCTUnwrap(LayoutIdea.deskEndWall.applied(to: layout).piece("desk")), in: LayoutIdea.deskEndWall.applied(to: layout)), ["deskchair"])
        let table = FitCheck.run(LayoutIdea.turnTable.applied(to: layout), rules: rules)
        XCTAssertFalse(table.issues.contains { $0.id.hasPrefix("seat-table") }, "\(table.issues.map(\.id))")
        XCTAssertEqual(rules.followers(of: try XCTUnwrap(LayoutIdea.turnTable.applied(to: layout).piece("table")), in: LayoutIdea.turnTable.applied(to: layout)).count, 6)
    }

    func testMoveInOrder() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        let steps = MoveIn.order(layout, rules: rules, report: FitCheck.run(layout, rules: rules))
        XCTAssertEqual(steps.count, layout.pieces.filter { $0.kind != "scale" }.count)
        // everything for the loft goes up before anything is set down on the main floor
        let firstMain = try XCTUnwrap(steps.firstIndex { $0.piece.floor == .main })
        XCTAssertTrue(steps[..<firstMain].allSatisfy { $0.piece.floor == .loft })
        XCTAssertTrue(steps[firstMain...].allSatisfy { $0.piece.floor == .main })
        // the bed goes before the loft plant; the dining table (far corner) before the shoe cabinet by the door
        let ids = steps.map(\.piece.id)
        XCTAssertLessThan(try XCTUnwrap(ids.firstIndex(of: "bed")), try XCTUnwrap(ids.firstIndex(of: "loftplant")))
        XCTAssertLessThan(try XCTUnwrap(ids.firstIndex(of: "table")), try XCTUnwrap(ids.firstIndex(of: "shoe")))
        // a saved layout from before move-in tracking still loads, with nothing ticked
        XCTAssertTrue(steps.allSatisfy { $0.piece.placed == nil })
    }

    func testOpenFloorPerRoom() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let full = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: [])
        let empty = Layout(id: "e", name: "e", pieces: [], outlets: [])
        let a = FitCheck.run(full, rules: rules), b = FitCheck.run(empty, rules: rules)
        for key in ["living", "dining", "kitchen", "bedroom"] { XCTAssertEqual(b.openFloor[key] ?? 0, 1, accuracy: 0.001, key) }
        for key in ["living", "dining", "bedroom"] {
            XCTAssertLessThan(a.openFloor[key] ?? 1, 0.95, key)
            XCTAssertGreaterThan(a.openFloor[key] ?? 0, 0.1, key)
        }
        // the Cal king takes up a big share of the loft bedroom
        XCTAssertLessThan(a.openFloor["bedroom"] ?? 1, 0.75)
        try? (a.openFloor.map { "\($0.key) \(Int($0.value * 100))%" }.sorted().joined(separator: "\n") + "\n").write(toFile: "/tmp/chalet-open.txt", atomically: true, encoding: .utf8)
    }

    func testAcceptedIssues() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        var layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        let all = FitCheck.run(layout, rules: rules)
        let id = try XCTUnwrap(all.issue("closet-main")?.id)
        layout.accepted = [id]
        let shown = all.without(Set(layout.accepted ?? []))
        XCTAssertNil(shown.issue(id))
        XCTAssertEqual(shown.problems, all.problems - 1)
        // "Fix what I can" leaves an accepted issue alone and doesn't report it as left over
        let r = Fixer.fixAll(layout, rules: rules, skip: [id])
        XCTAssertFalse(r.left.contains(id))
        XCTAssertEqual(r.layout.piece("bar"), layout.piece("bar"))
        // saved layouts without the field still load
        let data = try JSONEncoder().encode(Layout(id: "x", name: "x", pieces: [], outlets: []))
        XCTAssertNil(try JSONDecoder().decode(Layout.self, from: data).accepted)
    }

    func testRearrange() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let layout = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        var log: [String] = []
        for floor in [Floor.main, Floor.loft] {
            var made = 0
            for seed in UInt64(1)...4 {
                guard let r = Rearranger.rearrange(layout, floor: floor, rules: rules, seed: seed) else { log.append("\(floor) seed \(seed): none"); continue }
                made += 1
                let l = r.layout
                log.append("\(floor) seed \(seed): moved \(r.moved), problems \(r.report.problems), warnings \(r.report.warnings): \(r.report.issues.filter { $0.level == .problem }.map(\.id))")
                XCTAssertGreaterThan(r.moved, 2)
                for p in l.pieces {
                    let o = try XCTUnwrap(layout.piece(p.id))
                    XCTAssertEqual(p.floor, o.floor)
                    if p.floor != floor || p.kind == "wall" { XCTAssertEqual(p, o, "\(p.id) shouldn't move") ; continue }
                    XCTAssertTrue(rules.clashes(p, in: l).isEmpty, "\(floor) \(seed) \(p.id) \(rules.clashes(p, in: l))")
                    XCTAssertEqual(rules.room(p), rules.room(o), "\(p.id) left its room")
                }
                XCTAssertFalse(r.report.issues.contains { ["heat", "door", "landing", "head", "bump"].contains(Fixer.kind($0.id)) && $0.level == .problem }, "\(r.report.issues.map(\.id))")
                if floor == .main {
                    // the dining chairs still go with the table
                    XCTAssertEqual(rules.followers(of: try XCTUnwrap(l.piece("table")), in: l).count, 6)
                }
            }
            XCTAssertGreaterThanOrEqual(made, 2, "\(floor): \(log)")
        }
        try? (log.joined(separator: "\n") + "\n").write(toFile: "/tmp/chalet-rearrange.txt", atomically: true, encoding: .utf8)
    }

    /// Rearrange always comes back with a different layout, from several starting points, quickly.
    func testRearrangeAlwaysAnswers() throws {
        let c = try catalog(), rules = Rules(catalog: c)
        let base = Layout(id: "t", name: "t", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets())
        var messy = base
        for i in messy.pieces.indices where messy.pieces[i].floor == .main && messy.pieces[i].kind != "wall" {
            messy.pieces[i].x = messy.pieces[i].x * 0.85 + 15; messy.pieces[i].z = messy.pieces[i].z * 0.85 + 18
        }
        let starts: [(String, Layout)] = [("default", base), ("both", LayoutIdea.both.applied(to: base)),
                                          ("fixed", Fixer.fixAll(base, rules: rules).layout), ("messy", messy)]
        var log: [String] = []
        for (name, start) in starts {
            var cur = start
            for floor in [Floor.main, .loft] {
                for press in 1...3 {
                    let t0 = Date()
                    let r = Rearranger.rearrange(cur, floor: floor, rules: rules, seed: UInt64(press * 31 + name.count))
                    let secs = Date().timeIntervalSince(t0)
                    let got = try XCTUnwrap(r, "\(name) \(floor) press \(press): no result")
                    log.append("\(name) \(floor) #\(press): \(got.design) — moved \(got.moved), problems \(got.report.problems) \(got.report.issues.filter { $0.level == .problem }.map(\.id)), \(String(format: "%.1f", secs))s")
                    XCTAssertFalse(got.design.isEmpty)
                    if floor == .main, name != "messy",
                       let tv = got.layout.pieces.first(where: { $0.floor == .main && FitCheck.isTV($0) && $0.kind != "wall" }),
                       let sofa = got.layout.piece("sofa") {
                        let bk = Rearranger.backSide(tv, rules: rules)
                        // the TV faces the sofa, straight across
                        let front = -Rearranger.world(bk, rot: tv.rot), th = rules.hull(tv), sh = rules.hull(sofa)
                        let to = SIMD2(sh.cx - th.cx, sh.cz - th.cz)
                        XCTAssertGreaterThan(simd_dot(front, to / simd_length(to)), 0.85, "\(name) #\(press): TV doesn't face the sofa in \(got.design)")
                        // the coffee table sits between them
                        if let c = got.layout.piece("coffee") {
                            let ch = rules.hull(c)
                            XCTAssertLessThan(simd_length(SIMD2(ch.cx, ch.cz) - SIMD2(sh.cx, sh.cz)) + simd_length(SIMD2(ch.cx, ch.cz) - SIMD2(th.cx, th.cz)), simd_length(to) * 1.25, "\(name) #\(press): coffee table not between sofa and TV")
                        }
                    }
                    XCTAssertGreaterThan(got.moved, 0, "\(name) \(floor) #\(press)")
                    XCTAssertLessThan(secs, 8, "\(name) \(floor) #\(press) too slow")
                    let was = Rearranger.clashCount(cur, floor: floor, rules: rules), now = Rearranger.clashCount(got.layout, floor: floor, rules: rules)
                    log[log.count - 1] += ", overlaps \(was)→\(now)"
                    XCTAssertLessThanOrEqual(now, was, "\(name) \(floor) #\(press) made overlaps")
                    if name != "messy" { XCTAssertEqual(now, 0, "\(name) \(floor) #\(press) overlaps") }
                    if name != "messy" {
                        // everything stays in the room it was in (the dining set stays in the dining area, etc.)
                        for p in got.layout.pieces where p.floor == floor {
                            if let q = cur.piece(p.id) { XCTAssertEqual(rules.room(p), rules.room(q), "\(name) \(floor) #\(press) \(p.name) changed rooms") }
                        }
                    }
                    cur = got.layout
                }
            }
        }
        try? (log.joined(separator: "\n") + "\n").write(toFile: "/tmp/chalet-rearrange2.txt", atomically: true, encoding: .utf8)
    }
}
