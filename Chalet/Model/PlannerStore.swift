import Foundation
import SwiftUI

/// Where layouts are saved: Documents/chalet-layouts.json (visible in the Files app).
enum LayoutFile {
    static var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("chalet-layouts.json")
    }
    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }
    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}

/// Holds every saved layout, the one being edited, undo/redo, and saves to a plain JSON file
/// (Documents/chalet-layouts.json) that any person or AI can read and edit.
@MainActor
final class PlannerStore: ObservableObject {
    @Published private(set) var layouts: [Layout] = []
    @Published var currentID: String = ""
    @Published var selection: Selection?
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false

    let catalog: Catalog
    let rules: Rules
    private var undoStack: [Layout] = []
    private var redoStack: [Layout] = []
    private var saveWork: DispatchWorkItem?

    private struct SaveFile: Codable { var currentID: String; var layouts: [Layout] }

    init(catalog: Catalog) {
        self.catalog = catalog
        self.rules = Rules(catalog: catalog)
        if let data = try? Data(contentsOf: LayoutFile.url),
           let file = try? LayoutFile.decoder().decode(SaveFile.self, from: data), !file.layouts.isEmpty {
            let kept = file.layouts.map { l -> Layout in
                var l = l
                l.pieces = l.pieces.filter { catalog.info[$0.model] != nil }
                catalog.upgrade(&l)
                return l
            }
            layouts = kept
            currentID = kept.contains { $0.id == file.currentID } ? file.currentID : kept[0].id
        } else {
            let first = Layout(id: newID("L"), name: "Move-in layout", pieces: catalog.defaultPieces(), outlets: Plan.defaultOutlets(), rev: 4)
            layouts = [first]
            currentID = first.id
        }
    }

    func makeOriginal(name: String) -> Layout {
        Layout(id: newID("L"), name: name, pieces: catalog.defaultPieces(), outlets: Plan.defaultOutlets(), rev: 4)
    }

    /// Drops pieces whose 3D part no longer exists (keeps old files loading after app updates).
    private func cleaned(_ l: Layout) -> Layout {
        var l = l
        l.pieces = l.pieces.filter { catalog.info[$0.model] != nil }
        catalog.upgrade(&l)
        return l
    }

    var current: Layout {
        layouts.first { $0.id == currentID } ?? layouts[0]
    }

    private var currentIndex: Int { layouts.firstIndex { $0.id == currentID } ?? 0 }

    // MARK: editing

    /// Call once at the start of a drag or other multi-step change, so undo goes back to before it.
    func checkpoint() {
        undoStack.append(current)
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
        refreshUndo()
    }

    func update(undoable: Bool = true, _ change: (inout Layout) -> Void) {
        if undoable { checkpoint() }
        var l = layouts[currentIndex]
        change(&l)
        l.updated = Date()
        layouts[currentIndex] = l
        scheduleSave()
    }

    func updatePiece(_ id: String, undoable: Bool = true, _ change: (inout Piece) -> Void) {
        update(undoable: undoable) { l in
            if let i = l.pieces.firstIndex(where: { $0.id == id }) { change(&l.pieces[i]) }
        }
    }

    func updateOutlet(_ id: String, undoable: Bool = true, _ change: (inout Outlet) -> Void) {
        update(undoable: undoable) { l in
            if let i = l.outlets.firstIndex(where: { $0.id == id }) { change(&l.outlets[i]) }
        }
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(current)
        layouts[currentIndex] = prev
        fixSelection()
        refreshUndo()
        scheduleSave()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(current)
        layouts[currentIndex] = next
        fixSelection()
        refreshUndo()
        scheduleSave()
    }

    private func refreshUndo() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    private func fixSelection() {
        if let id = selection?.pieceID, current.piece(id) == nil { selection = nil }
        if let id = selection?.outletID, current.outlet(id) == nil { selection = nil }
    }

    // MARK: groups (a table or desk moves with the chairs tucked under it)

    func groupIDs(_ id: String) -> [String] {
        guard let p = current.piece(id) else { return [id] }
        return [id] + rules.followers(of: p, in: current)
    }

    /// Shifts a whole group back inside the floor if any part pokes out.
    private func clampGroup(_ ids: [String], in l: inout Layout) {
        let members = l.pieces.filter { ids.contains($0.id) }
        guard let first = members.first else { return }
        let hull = members.dropFirst().reduce(rules.hull(first)) { $0.union(rules.hull($1)) }
        let B = Plan.bound(first.floor)
        var dx = 0.0, dz = 0.0
        if hull.w < B.w { if hull.x0 < B.x0 { dx = B.x0 - hull.x0 } else if hull.x1 > B.x1 { dx = B.x1 - hull.x1 } }
        if hull.d < B.d { if hull.z0 < B.z0 { dz = B.z0 - hull.z0 } else if hull.z1 > B.z1 { dz = B.z1 - hull.z1 } }
        if dx != 0 || dz != 0 {
            for i in l.pieces.indices where ids.contains(l.pieces[i].id) { l.pieces[i].x += dx; l.pieces[i].z += dz }
        }
    }

    func moveGroup(_ id: String, dx: Double, dz: Double, undoable: Bool = true) {
        let ids = groupIDs(id)
        update(undoable: undoable) { l in
            for i in l.pieces.indices where ids.contains(l.pieces[i].id) { l.pieces[i].x += dx; l.pieces[i].z += dz }
            clampGroup(ids, in: &l)
        }
    }

    /// Puts the lead piece at a spot and carries its followers along at the given offsets from it.
    func placeGroup(_ id: String, x: Double, z: Double, followers: [(id: String, ox: Double, oz: Double)], undoable: Bool = false) {
        let ids = [id] + followers.map(\.id)
        update(undoable: undoable) { l in
            if let i = l.pieces.firstIndex(where: { $0.id == id }) { l.pieces[i].x = x; l.pieces[i].z = z }
            for f in followers {
                if let i = l.pieces.firstIndex(where: { $0.id == f.id }) { l.pieces[i].x = x + f.ox; l.pieces[i].z = z + f.oz }
            }
            clampGroup(ids, in: &l)
        }
    }

    func rotateGroup(_ id: String, by deg: Double, undoable: Bool = true) {
        let ids = groupIDs(id)
        update(undoable: undoable) { l in
            guard let lead = l.piece(id) else { return }
            let a = deg * .pi / 180, c = cos(a), s = sin(a)
            for i in l.pieces.indices where ids.contains(l.pieces[i].id) {
                let ox = l.pieces[i].x - lead.x, oz = l.pieces[i].z - lead.z
                l.pieces[i].x = lead.x + ox * c - oz * s
                l.pieces[i].z = lead.z + ox * s + oz * c
                l.pieces[i].rot = ((l.pieces[i].rot + deg).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
            }
            clampGroup(ids, in: &l)
        }
    }

    /// Replaces the furniture positions in one undoable step (used by the fit check's fixes).
    func applyPieces(_ pieces: [Piece]) {
        update { $0.pieces = pieces }
    }

    // MARK: pieces

    @discardableResult
    func addPiece(catalogKey key: String, floor: Floor, at point: (Double, Double)? = nil,
                  name: String? = nil, size: (Double, Double, Double)? = nil, price: Double? = nil,
                  link: String? = nil, status: PieceStatus = .own) -> Piece? {
        guard let inf = catalog.catalogInfo(key) else { return nil }
        let B = Plan.bound(floor)
        var p = Piece(id: newID(), model: inf.key, name: name ?? inf.name, floor: floor,
                      x: point?.0 ?? B.cx, z: point?.1 ?? (floor == .main ? 165 : 105),
                      watts: inf.watts, kind: inf.kind, price: price, link: link, status: status)
        if let s = size {
            p.sx = max(0.05, s.0 / max(1, inf.w))
            p.sz = max(0.05, s.1 / max(1, inf.d))
            p.sy = max(0.05, s.2 / max(1, inf.h))
        }
        rules.clamp(&p)
        p = rules.freeSpot(p, in: current)      // on clear floor, not on top of what's already there
        update { $0.pieces.append(p) }
        selection = .piece(p.id)
        return p
    }

    func duplicate(_ id: String) {
        guard var p = current.piece(id) else { return }
        p.id = newID()
        p.x += 14
        p.z += 14
        rules.clamp(&p)
        let copy = p
        update { $0.pieces.append(copy) }
        selection = .piece(copy.id)
    }

    /// The name of the piece just removed, for the "Removed · Undo" banner.
    @Published var removedName: String?

    func accept(_ issueID: String, _ on: Bool) {
        update { l in
            var a = l.accepted ?? []
            a.removeAll { $0 == issueID }
            if on { a.append(issueID) }
            l.accepted = a.isEmpty ? nil : a
        }
    }

    func remove(_ id: String) {
        removedName = current.piece(id)?.name
        update { $0.pieces.removeAll { $0.id == id } }
        if selection == .piece(id) { selection = nil }
    }

    func moveToOtherFloor(_ id: String) {
        update { l in
            guard let i = l.pieces.firstIndex(where: { $0.id == id }) else { return }
            var p = l.pieces[i]
            p.floor = p.floor.other
            let B = Plan.bound(p.floor)
            p.x = B.cx
            p.z = p.floor == .loft ? 105 : 165
            rules.clamp(&p)
            l.pieces[i] = rules.freeSpot(p, in: l)      // on clear floor, not on top of what's already there
        }
    }

    func setSize(_ id: String, w: Double?, d: Double?, h: Double?) {
        updatePiece(id) { p in
            guard let inf = catalog.info[p.model] else { return }
            if let w, w > 0 { p.sx = w / max(1, inf.w) }
            if let d, d > 0 { p.sz = d / max(1, inf.d) }
            if let h, h > 0 { p.sy = h / max(1, inf.h) }
            rules.clamp(&p)
        }
    }

    // MARK: outlets

    func addOutlet(floor: Floor, near point: (Double, Double)) {
        var o = Outlet(id: newID("o"), floor: floor, x: point.0, z: point.1, h: 14, kind: .outlet, label: "New outlet")
        Plan.snap(&o, x: point.0, z: point.1)
        let out = o
        update { $0.outlets.append(out) }
        selection = .outlet(out.id)
    }

    func removeOutlet(_ id: String) {
        update { $0.outlets.removeAll { $0.id == id } }
        if selection == .outlet(id) { selection = nil }
    }

    // MARK: layouts

    func switchTo(_ id: String) {
        guard layouts.contains(where: { $0.id == id }) else { return }
        currentID = id
        selection = nil
        undoStack.removeAll()
        redoStack.removeAll()
        refreshUndo()
        scheduleSave()
    }

    func duplicateCurrent(named name: String) {
        var l = current
        l.id = newID("L")
        l.name = name
        l.updated = Date()
        layouts.append(l)
        switchTo(l.id)
    }

    /// Makes a copy of the current layout with an idea applied and switches to it.
    func tryIdea(_ idea: LayoutIdea) {
        var l = idea.applied(to: current)
        l.id = newID("L")
        l.name = idea.title
        l.updated = Date()
        layouts.append(l)
        switchTo(l.id)
        selection = nil
    }

    func newOriginal(named name: String) {
        var l = makeOriginal(name: name)
        l.budget = current.budget
        l.frontFaces = current.frontFaces
        layouts.append(l)
        switchTo(l.id)
    }

    func rename(_ id: String, to name: String) {
        guard let i = layouts.firstIndex(where: { $0.id == id }) else { return }
        layouts[i].name = name
        scheduleSave()
    }

    func deleteLayout(_ id: String) {
        guard layouts.count > 1 else { return }
        layouts.removeAll { $0.id == id }
        if currentID == id { switchTo(layouts[0].id) } else { scheduleSave() }
    }

    func importLayouts(from data: Data) throws -> Int {
        if let file = try? LayoutFile.decoder().decode(SaveFile.self, from: data) {
            for var l in file.layouts { l.id = newID("L"); layouts.append(cleaned(l)) }
            if let last = layouts.last { switchTo(last.id) }
            return file.layouts.count
        }
        var l = try LayoutFile.decoder().decode(Layout.self, from: data)
        l.id = newID("L")
        layouts.append(cleaned(l))
        switchTo(l.id)
        return 1
    }

    func exportFile() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Chalet layouts.json")
        guard let data = try? LayoutFile.encoder().encode(SaveFile(currentID: currentID, layouts: layouts)) else { return nil }
        try? data.write(to: url)
        return url
    }

    // MARK: saving

    private func scheduleSave() {
        saveWork?.cancel()
        let snapshot = SaveFile(currentID: currentID, layouts: layouts)
        let work = DispatchWorkItem {
            if let data = try? LayoutFile.encoder().encode(snapshot) {
                try? data.write(to: LayoutFile.url, options: .atomic)
            }
        }
        saveWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.6, execute: work)
    }
}
