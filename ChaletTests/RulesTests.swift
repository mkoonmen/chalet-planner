import XCTest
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
        XCTAssertEqual(old.rev, 2)
        let size = Rules(catalog: c).size(bed)
        XCTAssertEqual(size.d, 90.5, accuracy: 0.1)
    }

    func testSavedFileRoundTrip() throws {
        let c = try catalog()
        let l = Layout(id: "t", name: "Test", pieces: c.defaultPieces(), outlets: Plan.defaultOutlets(), budget: 2500)
        let data = try LayoutFile.encoder().encode(l)
        let back = try LayoutFile.decoder().decode(Layout.self, from: data)
        XCTAssertEqual(back.pieces.count, l.pieces.count)
        XCTAssertEqual(back.budget, 2500)
    }
}
