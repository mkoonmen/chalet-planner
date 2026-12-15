import SwiftUI
import UniformTypeIdentifiers

// MARK: Add furniture

struct AddSheet: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    @Environment(\.dismiss) private var dismiss
    @State private var floor: Floor = .main
    @State private var custom = false
    @State private var query = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("Floor", selection: $floor) {
                        ForEach(Floor.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Button { custom = true } label: {
                        Label("Something specific: enter its exact size", systemImage: "ruler")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    ForEach(Catalog.groups) { group in
                        let keys = group.keys.filter { k in
                            query.isEmpty || (store.catalog.catalogInfo(k)?.name.localizedCaseInsensitiveContains(query) ?? false)
                                || group.id.localizedCaseInsensitiveContains(query)
                        }
                        if !keys.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Label(group.id, systemImage: group.symbol).font(.headline)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                                    ForEach(keys, id: \.self) { key in
                                        if let inf = store.catalog.catalogInfo(key) { tile(key, inf) }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search: sofa, lamp, shelf…")
            .navigationTitle("Add furniture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close") } }
            .sheet(isPresented: $custom) { ProductForm(store: store, scene: scene, floor: floor, shopping: false) { dismiss() } }
        }
        .onAppear { floor = scene.activeFloor }
    }

    private func tile(_ key: String, _ inf: ModelInfo) -> some View {
        Button {
            if floor == .loft && !scene.loftVisible { scene.setLoft(true) }
            store.addPiece(catalogKey: key, floor: floor, at: scene.centerPoint(on: floor))
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(inf.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                Text("\(feetInches(inf.w)) × \(feetInches(inf.d))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                if inf.watts > 0 { Text("plugs in · \(Int(inf.watts)) W").font(.caption2).foregroundStyle(.orange) }
            }
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .padding(10)
            .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

/// A real product (or anything with a known size): name, look, exact size, price, link.
struct ProductForm: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    @State var floor: Floor
    let shopping: Bool
    var done: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var look = "sofa3"
    @State private var w = ""
    @State private var d = ""
    @State private var h = ""
    @State private var price = ""
    @State private var link = ""
    @State private var shop = ""
    @State private var watts = ""

    private var allKeys: [String] {
        var seen = Set<String>()
        return Catalog.groups.flatMap { $0.keys }.filter { seen.insert($0).inserted }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What is it? (e.g. West Elm Harmony sofa)", text: $name)
                    Picker("Looks like", selection: $look) {
                        ForEach(allKeys, id: \.self) { k in Text(store.catalog.catalogInfo(k)?.name ?? k).tag(k) }
                    }
                    Picker("Floor", selection: $floor) { ForEach(Floor.allCases) { Text($0.label).tag($0) } }
                }
                Section("Size in inches (from the product page)") {
                    numberRow("Width", $w)
                    numberRow("Depth", $d)
                    numberRow("Height", $h)
                }
                Section("Shopping") {
                    numberRow("Price ($)", $price)
                    TextField("Link to the product", text: $link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Store", text: $shop)
                    numberRow("Plugs in (watts)", $watts)
                }
            }
            .navigationTitle(shopping ? "Something to buy" : "Exact size")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add") { add() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .onChange(of: look) { fillDefaults() }
            .onAppear(perform: fillDefaults)
        }
    }

    private func fillDefaults() {
        guard let inf = store.catalog.catalogInfo(look) else { return }
        w = String(format: "%.0f", inf.w)
        d = String(format: "%.0f", inf.d)
        h = String(format: "%.0f", inf.h)
        if watts.isEmpty || Double(watts) == 0 { watts = inf.watts > 0 ? String(Int(inf.watts)) : "" }
    }

    private func numberRow(_ label: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 120)
        }
    }

    private func add() {
        let inf = store.catalog.catalogInfo(look)
        let size = (Double(w) ?? inf?.w ?? 24, Double(d) ?? inf?.d ?? 24, Double(h) ?? inf?.h ?? 24)
        if floor == .loft && !scene.loftVisible { scene.setLoft(true) }
        if let p = store.addPiece(catalogKey: look, floor: floor, at: scene.centerPoint(on: floor), name: name.trimmingCharacters(in: .whitespaces),
                                  size: size, price: Double(price), link: link.isEmpty ? nil : link,
                                  status: shopping ? .toBuy : .own) {
            store.updatePiece(p.id, undoable: false) { piece in
                piece.store = shop.isEmpty ? nil : shop
                if let wv = Double(watts) { piece.watts = wv }
            }
        }
        dismiss()
        done()
    }
}

// MARK: Outlets and wiring

struct OutletsSheet: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let l = store.current, rules = store.rules, loads = rules.loads(l)
        let plugged = l.pieces.filter { $0.watts > 0 }
        let over = l.outlets.filter { (loads[$0.id]?.watts ?? 0) > Plan.circuitLimit }
        NavigationStack {
            List {
                Section {
                    Toggle("Show outlets and cords", isOn: Binding(get: { scene.outletsVisible }, set: { scene.setOutletsVisible($0) }))
                    Button {
                        let f = scene.activeFloor
                        store.addOutlet(floor: f, near: scene.centerPoint(on: f) ?? (105, f == .main ? 117 : 66))
                        dismiss()
                    } label: { Label("Add an outlet", systemImage: "plus.circle") }
                } footer: {
                    Text("Outlets and switches are placed from your move-in photos. Tap a dot in the 3D view to see what's on it, or drag it along the wall. Blue cords reach; red ones are past a 6 ft cord.")
                }
                Section("What plugs in where") {
                    ForEach(plugged) { p in
                        let c = rules.cord(p, in: l)
                        let long = (c?.length ?? 999) > Plan.cordLength
                        Button {
                            store.selection = .piece(p.id)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name).font(.subheadline.weight(.semibold))
                                    Text("\(Int(p.watts)) W · \(p.floor.label) → \(c?.outlet.label ?? "no outlet on this floor")").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(c.map { feetInches($0.length) } ?? "—").font(.subheadline.weight(.bold)).monospacedDigit()
                                    .foregroundStyle(long ? Color.red : Color.primary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Section("Load on each outlet") {
                    ForEach(l.outlets.filter { $0.kind.powered }) { o in
                        let w = loads[o.id]?.watts ?? 0
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(o.label).font(.subheadline)
                                if o.guess { Text("unconfirmed").font(.caption2).foregroundStyle(.purple) }
                                Spacer()
                                Text("\(Int(w)) W").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(w > Plan.circuitLimit ? Color.red : Color.primary)
                            }
                            ProgressView(value: min(1, w / Plan.circuitLimit)).tint(w > Plan.circuitLimit ? .red : (w > 1000 ? .orange : .green))
                            if let n = loads[o.id]?.names, !n.isEmpty { Text(n.joined(separator: ", ")).font(.caption2).foregroundStyle(.secondary) }
                        }
                    }
                }
                Section {
                    if over.isEmpty {
                        Label("No outlet is over the safe load for a 15 amp circuit.", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    } else {
                        Label("Too much on \(over.map(\.label).joined(separator: ", ")). Move something to an outlet on another wall.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                } header: { Text("Check") }
                Section("Wiring notes for this unit") {
                    Text("The sofa wall has no outlets, so lamps by the sofa need a cord from the front-wall outlets in the corner.")
                    Text("The loft outlet on the back wall sits behind the bed headboard; leave a gap or use a flat plug.")
                    Text("Give the grow tent its own outlet. Keep space heaters off any outlet the grow tent or an AC uses.")
                    Text("Don't run cords under rugs or across the stairs. Ask the landlord which outlets share a breaker before plugging in a heater.")
                }
                .font(.footnote)
            }
            .navigationTitle("Outlets & wiring")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close") } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: Shopping and budget

struct ShopSheet: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false

    var body: some View {
        let l = store.current
        let toBuy = l.pieces.filter { $0.status == .toBuy }, bought = l.pieces.filter { $0.status == .bought }
        let toBuyTotal = toBuy.compactMap(\.price).reduce(0, +), boughtTotal = bought.compactMap(\.price).reduce(0, +)
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("Budget")
                        Spacer()
                        TextField("$0", value: Binding(get: { store.current.budget }, set: { v in store.update(undoable: false) { $0.budget = v } }), format: .currency(code: "USD"))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 140)
                    }
                    total("Still to buy", toBuyTotal, toBuy.filter { $0.price == nil }.count)
                    total("Already bought", boughtTotal, 0)
                    if let b = l.budget, b > 0 {
                        let left = b - toBuyTotal - boughtTotal
                        HStack {
                            Text(left >= 0 ? "Left after everything" : "Over budget by").font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(money(abs(left))).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(left >= 0 ? Color.green : Color.red)
                        }
                        ProgressView(value: min(1, (toBuyTotal + boughtTotal) / b)).tint(left >= 0 ? .green : .red)
                    }
                }
                Section {
                    Button { adding = true } label: { Label("Add something I'm shopping for", systemImage: "plus.circle.fill") }
                } footer: {
                    Text("Put in the size from the product page and it shows up in the 3D at that exact size, so you can see if it fits before you buy.")
                }
                list("To buy", toBuy)
                list("Bought", bought)
                if toBuy.isEmpty && bought.isEmpty {
                    Section { Text("Nothing on the list yet. Add a product, or open any piece and set its status to To buy.").font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Shopping & budget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close") } }
            .sheet(isPresented: $adding) { ProductForm(store: store, scene: scene, floor: scene.activeFloor, shopping: true) { dismiss() } }
        }
    }

    private func total(_ label: String, _ v: Double, _ missing: Int) -> some View {
        HStack {
            Text(label)
            if missing > 0 { Text("(\(missing) without a price)").font(.caption).foregroundStyle(.secondary) }
            Spacer()
            Text(money(v)).monospacedDigit().font(.subheadline.weight(.semibold))
        }
    }

    /// The same product bought several times (six dining chairs) is one line with a count.
    private struct Line: Identifiable { let id: String; var items: [Piece] }
    private func lines(_ items: [Piece]) -> [Line] {
        var out: [Line] = [], at: [String: Int] = [:]
        for p in items {
            let key = "\(p.name)|\(p.model)|\(p.price ?? -1)|\(p.store ?? "")|\(p.link ?? "")|\(p.sx)|\(p.sz)"
            if let i = at[key] { out[i].items.append(p) } else { at[key] = out.count; out.append(Line(id: p.id, items: [p])) }
        }
        return out
    }

    @ViewBuilder private func list(_ title: String, _ items: [Piece]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(lines(items)) { line in
                    let p = line.items[0], n = line.items.count
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(n > 1 ? "\(p.name) × \(n)" : p.name).font(.subheadline.weight(.semibold))
                            let s = store.rules.size(p)
                            Text("\(feetInches(s.w)) × \(feetInches(s.d))\(p.store.map { " · " + $0 } ?? "")\(n > 1 && p.price != nil ? " · \(money(p.price ?? 0)) each" : "")").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let price = p.price { Text(money(price * Double(n))).monospacedDigit().font(.subheadline) }
                        if let s = p.link, let url = URL(string: s), url.scheme != nil {
                            Link(destination: url) { Image(systemName: "safari") }.buttonStyle(.borderless)
                        }
                        Menu {
                            ForEach(PieceStatus.allCases) { st in
                                Button(n > 1 ? "\(st.label) (all \(n))" : st.label) { for q in line.items { store.updatePiece(q.id) { $0.status = st } } }
                            }
                            Button("Show it") { store.selection = .piece(p.id); dismiss() }
                        } label: { Image(systemName: "ellipsis.circle") }
                    }
                }
            }
        }
    }
}

// MARK: Layouts

struct LayoutsSheet: View {
    @ObservedObject var store: PlannerStore
    @Environment(\.dismiss) private var dismiss
    @State private var renaming: Layout?
    @State private var newName = ""
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.layouts) { l in
                        Button { store.switchTo(l.id); dismiss() } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l.name).font(.body.weight(.semibold))
                                    Text("\(l.pieces.count) pieces · changed \(l.updated.formatted(.relative(presentation: .named)))").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if l.id == store.currentID { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                            }
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            if store.layouts.count > 1 { Button("Delete", role: .destructive) { store.deleteLayout(l.id) } }
                            Button("Rename") { newName = l.name; renaming = l }.tint(.blue)
                        }
                    }
                } footer: { Text("Swipe a layout to rename or delete it.") }
                Section {
                    ForEach(LayoutIdea.all) { idea in IdeaRow(store: store, idea: idea) { store.tryIdea(idea); dismiss() } }
                } header: { Text("Ideas to try") } footer: {
                    Text("Trying an idea makes a new layout. Your current one stays here to switch back to.")
                }
                Section {
                    Button { store.duplicateCurrent(named: store.current.name + " (copy)"); dismiss() } label: {
                        Label("Save a copy to try something new", systemImage: "plus.square.on.square")
                    }
                    Button { store.newOriginal(named: "Move-in layout \(store.layouts.count + 1)"); dismiss() } label: {
                        Label("Start over from the move-in layout", systemImage: "arrow.counterclockwise")
                    }
                }
                Section {
                    if let url = store.exportFile() {
                        ShareLink(item: url) { Label("Export all layouts (JSON)", systemImage: "square.and.arrow.up") }
                    }
                    Button { importing = true } label: { Label("Import layouts", systemImage: "square.and.arrow.down") }
                    if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                } footer: {
                    Text("Layouts are plain JSON, also saved in Files › On My iPhone › Chalet, so any AI can read or edit them.")
                }
            }
            .navigationTitle("Layouts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close") } }
            .alert("Rename layout", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Save") { if let r = renaming { store.rename(r.id, to: newName) }; renaming = nil }
                Button("Cancel", role: .cancel) { renaming = nil }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    let ok = url.startAccessingSecurityScopedResource()
                    defer { if ok { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let n = try store.importLayouts(from: Data(contentsOf: url))
                        message = "Imported \(n) layout\(n == 1 ? "" : "s")."
                    } catch {
                        message = "That file isn't a Chalet layout."
                    }
                case .failure:
                    message = "Couldn't open that file."
                }
            }
        }
    }
}

// MARK: AR

struct ARSheet: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                option("Full size, in the Chalet", "house.fill",
                       "On move-in day: stand in the living room, tap the two front corners, and your layout appears in the real rooms at true size. Walk around it and move pieces.") {
                    scene.startAR(.fullSize)
                }
                option("One piece at real size", "sofa.fill",
                       store.selection?.pieceID != nil ? "Puts the selected piece on any floor, life size. Good for checking a sofa before you buy it."
                                                       : "Select a piece first (tap it), then come back here.") {
                    scene.startAR(.piece)
                }
                .disabled(store.selection?.pieceID == nil)
                option("Dollhouse on a table", "cube.fill",
                       "The whole Chalet shrunk down onto a table. Pinch to resize, twist to turn, and move furniture with your finger.") {
                    scene.startAR(.dollhouse)
                }
            }
            .navigationTitle("See it in AR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close") } }
        }
        .presentationDetents([.medium])
    }

    private func option(_ title: String, _ symbol: String, _ text: String, _ go: @escaping () -> Void) -> some View {
        Button {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { go() }
        } label: {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: symbol).font(.title2).frame(width: 34).foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(text).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }
}

struct ARControls: View {
    @ObservedObject var scene: SceneController
    @ObservedObject var store: PlannerStore

    var body: some View {
        VStack {
            Text(scene.arHint)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
                .padding(.horizontal, 16)
                .padding(.top, 8)
            Spacer()
            HStack(spacing: 10) {
                if scene.arMode == .fullSize && !scene.arPlaced {
                    Chip("hand.tap", "Not there yet? Just place it") { scene.arQuickPlace() }
                }
                if scene.arMode == .fullSize && scene.arPlaced {
                    Chip(scene.arWalls ? "square.dashed" : "square", scene.arWalls ? "Hide walls" : "Show walls") { scene.setARWalls(!scene.arWalls) }
                }
                if let id = store.selection?.pieceID, scene.arPlaced, scene.arMode != .piece {
                    Chip("rotate.right", "Turn 90°") { store.rotateGroup(id, by: 90) }
                }
                Spacer()
                Button { scene.stopAR() } label: {
                    Text("Done").font(.headline).padding(.horizontal, 22).padding(.vertical, 12)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }
}

// MARK: Fit check

struct FitSheet: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let f = scene.fit
        let found = f.issues.filter { $0.level != .note }
        let notes = f.issues.filter { $0.level == .note }
        let fixable = found.contains { scene.canFix($0) }
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: f.problems > 0 ? "exclamationmark.triangle.fill" : (f.warnings > 0 ? "checkmark.seal" : "checkmark.seal.fill"))
                            .font(.title).foregroundStyle(f.problems > 0 ? Color.red : Color.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.problems > 0 ? "\(f.problems) thing\(f.problems == 1 ? "" : "s") to fix" : "Everything fits")
                                .font(.headline)
                            Text(f.warnings > 0 ? "\(f.warnings) to keep an eye on" : "No warnings").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    if scene.fixing {
                        HStack(spacing: 10) { ProgressView(); Text("Working out the smallest moves…").font(.subheadline).foregroundStyle(.secondary) }
                    } else if fixable {
                        Button { scene.runFix(nil) } label: {
                            Label("Fix what I can", systemImage: "wand.and.stars").font(.headline).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                    }
                    if !scene.fixing && !scene.fixNote.isEmpty { FixResult(scene: scene) }
                    Toggle("Show walking paths in 3D", isOn: Binding(get: { scene.fitVisible }, set: { scene.setFitVisible($0) }))
                } footer: {
                    Text("Fixes slide one thing at a time by the smallest amount that works. They never turn anything, never pull furniture off its wall, and are only kept when nothing else gets worse.")
                }
                if !found.isEmpty {
                    Section("Found") {
                        Text("Swipe left on anything you've decided is fine as it is.").font(.caption).foregroundStyle(.secondary)
                        ForEach(found) { iss in
                            IssueRow(issue: iss, fixing: scene.fixing, onFix: scene.canFix(iss) ? { scene.runFix(iss.id) } : nil)
                                .contentShape(Rectangle())
                                .onTapGesture { show(iss) }
                                .swipeActions(edge: .trailing) {
                                    Button { store.accept(iss.id, true); scene.refreshFit() } label: { Label("I'm fine with this", systemImage: "hand.thumbsup") }.tint(.gray)
                                }
                                .contextMenu {
                                    Button { store.accept(iss.id, true); scene.refreshFit() } label: { Label("I'm fine with this", systemImage: "hand.thumbsup") }
                                }
                        }
                    }
                }
                let accepted = scene.fitAll.issues.filter { (store.current.accepted ?? []).contains($0.id) }
                if !accepted.isEmpty {
                    Section {
                        ForEach(accepted) { iss in
                            HStack {
                                Text(iss.title).font(.subheadline).foregroundStyle(.secondary)
                                Spacer()
                                Button("Restore") { store.accept(iss.id, false); scene.refreshFit() }.font(.footnote.weight(.semibold))
                            }
                        }
                    } header: { Text("Accepted (\(accepted.count))") } footer: {
                        Text("Things you've said you're fine with. They don't count toward the badge, and Fix what I can leaves them alone.")
                    }
                }
                Section {
                    ForEach(f.routes) { r in
                        HStack {
                            Circle().fill(color(r.width)).frame(width: 10, height: 10)
                            Text(r.route.name).font(.subheadline)
                            Spacer()
                            Text(r.width <= 0 ? "blocked" : (r.width >= 59 ? "5′+" : feetInches(r.width)))
                                .font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(color(r.width))
                        }
                    }
                } header: { Text("Walking paths") } footer: {
                    Text("The narrowest point on the widest way through. 36″ is comfortable, 30″ is snug, under 22″ means turning sideways.")
                }
                Section {
                    Stepper(value: Binding(get: { store.current.doorWidth ?? Places.defaultDoor }, set: { v in store.update(undoable: false) { $0.doorWidth = v } }), in: 24...48, step: 0.5) {
                        measure("Front door opening", store.current.doorWidth ?? Places.defaultDoor)
                    }
                    Stepper(value: Binding(get: { store.current.stairWidth ?? Places.defaultStairs }, set: { v in store.update(undoable: false) { $0.stairWidth = v } }), in: 22...48, step: 0.5) {
                        measure("Stairs, wall to rail", store.current.stairWidth ?? Places.defaultStairs)
                    }
                } header: { Text("Getting things in") } footer: {
                    Text("These two are estimates until you measure them on move-in day. Each piece is checked against them unless it's marked “Comes apart or flat-packs” in its details.")
                }
                Group {
                    Section {
                        ForEach(LayoutIdea.all) { idea in IdeaRow(store: store, idea: idea) { store.tryIdea(idea); scene.refreshFit() } }
                    } header: { Text("Bigger changes to try") } footer: {
                        Text("For what sliding can't fix. Each makes a new layout, so nothing is lost.")
                    }
                }
                if !notes.isEmpty {
                    Section("Good to know") {
                        ForEach(notes) { iss in
                            IssueRow(issue: iss, fixing: false, onFix: nil)
                                .contentShape(Rectangle())
                                .onTapGesture { show(iss) }
                        }
                    }
                }
                Section {
                    EmptyView()
                } footer: {
                    Text("Also checked: the front door swing, the bottom of the stairs, heater and AC clearance, loft headroom, cords, outlet loads, room behind chairs, and standing room at the closets.")
                }
            }
            .navigationTitle("Fit check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close") }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Show paths") { scene.setFitVisible(true); scene.applyView(scene.activeFloor == .loft ? "planLoft" : "planMain"); dismiss() }
                }
            }
            .onAppear { scene.refreshFit() }
        }
        .presentationDetents([.medium, .large])
    }

    private func show(_ iss: FitIssue) {
        if let id = iss.pieceID ?? iss.movers.first, let p = store.current.piece(id) {
            store.selection = .piece(id)
            scene.applyView(p.floor == .loft ? "planLoft" : "planMain")
            dismiss()
        } else if let id = iss.outletID {
            store.selection = .outlet(id)
            dismiss()
        }
    }

    private func measure(_ label: String, _ v: Double) -> some View {
        HStack {
            Text(label).font(.subheadline)
            Spacer()
            Text(feetInches(v)).font(.subheadline.weight(.bold)).monospacedDigit()
        }
    }

    private func color(_ w: Double) -> Color {
        w < Places.blocked ? .red : (w < Places.tight ? .orange : (w < Places.comfortable ? .yellow : .green))
    }
}

// MARK: What's new

struct TipsSheet: View {
    @Environment(\.dismiss) private var dismiss

    private struct Tip: Identifiable {
        let symbol: String
        let title: String
        let text: String
        var id: String { title }
    }

    private let tips: [Tip] = [
        Tip(symbol: "hand.draw.fill", title: "Furniture stops at furniture", text: "Drag a piece into a wall, the stairs or another piece and it stops there with a firm tap, then slides along it. Keep going past the middle and it hops to the other side. It lifts a little while you hold it and settles when you let go, and everything now glides to its spot instead of jumping."),
        Tip(symbol: "ruler.fill", title: "Where each piece goes", text: "More › Move-in day now has a ruler line under every piece: how far it sits from the two nearest walls, for a tape measure on the day. The share button at the top prints the whole list with a box to tick."),
        Tip(symbol: "wineglass.fill", title: "The details", text: "Real bottles on the bar shelves, string lights hung in swags, woven baskets, framed prints over the bed, trailing plants on the loft wall, a green wall planted thick, and throw pillows on the sectional."),
        Tip(symbol: "sun.max.fill", title: "Room light and sky", text: "Indoors the rooms are lit by a photographed room, outdoors by a photographed sky, and the sun comes in through the windows at the right angle for the time of day."),
        Tip(symbol: "square.stack.3d.up.fill", title: "Real materials", text: "Wood, fabric, carpet, paint, the roof and the lawn are scans of the real thing. The table is a marble slab, cushions are soft, edges are eased, and the small pots are real plants."),
        Tip(symbol: "shuffle", title: "Rearrange", text: "Sets up the floor you're looking at as a proper room: sofa on a wall with the TV across from it, chairs back around the table, desk and bed against a wall. It also straightens out a floor that's been dragged into a mess. Next shows the other arrangements that fit, in turn; when there's only one, it says so. Your cabinets, the kitchen and anything on the walls stay put."),
        Tip(symbol: "tree.fill", title: "Real plants and trees", text: "Your potted plants and the trees outside are real 3D scans. Powered by Poly Haven (polyhaven.com), free CC0 assets."),
        Tip(symbol: "shippingbox.fill", title: "The order to carry things in", text: "More › Move-in day: what to measure first, the order to carry things in, and a checkbox for each piece."),
        Tip(symbol: "wand.and.stars", title: "One-tap fixes", text: "Open Check and tap Fix it on anything it finds, or Fix what I can to do them all. Every fix can be undone. A chair pushed through a table now counts, and its fix slides the chair back out."),
        Tip(symbol: "chair.lounge.fill", title: "Room to sit, room to stand", text: "It now measures the space behind each chair, in front of both closets, and in front of the wall AC."),
        Tip(symbol: "door.left.hand.open", title: "Will it get in?", text: "Every piece is checked against the front door and the stairs. Set the real widths in Check once you've measured."),
        Tip(symbol: "arrow.up.and.down.and.arrow.left.and.right", title: "Tables bring their chairs", text: "Drag or turn a table and the chairs tucked under it come along. Drag one chair to pull it out."),
        Tip(symbol: "arrow.left.and.right.square", title: "Nudge by the inch", text: "Select a piece and tap the arrows beside each distance to move it 1″ at a time."),
        Tip(symbol: "cart.fill", title: "Shopping list", text: "The same thing bought several times is one line with a count and a total.")
    ]

    var body: some View {
        NavigationStack {
            List {
                ForEach(tips) { tip in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: tip.symbol).font(.title3).foregroundStyle(Color.accentColor).frame(width: 30)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(tip.title).font(.subheadline.weight(.bold))
                            Text(tip.text).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .navigationTitle("What's new")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Got it") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: Layout ideas

/// One idea with what the fit check says about it next to the current layout.
struct IdeaRow: View {
    @ObservedObject var store: PlannerStore
    let idea: LayoutIdea
    var onTry: () -> Void
    @State private var result: (now: FitReport, idea: FitReport)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(idea.title, systemImage: idea.symbol).font(.subheadline.weight(.bold))
            Text(idea.detail).font(.caption).foregroundStyle(.secondary)
            HStack {
                if let r = result {
                    VStack(alignment: .leading, spacing: 1) {
                        change("Problems", r.now.problems, r.idea.problems)
                        change("To watch", r.now.warnings, r.idea.warnings)
                    }
                } else {
                    ProgressView().controlSize(.mini)
                    Text("Checking…").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if idea.matches(store.current) {
                    Text("This is your layout").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                } else {
                    Button("Try it", action: onTry)
                        .font(.footnote.weight(.bold)).buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.small)
                }
            }
        }
        .padding(.vertical, 2)
        .task(id: store.current.pieces) {
            let l = idea.applied(to: store.current), rules = store.rules
            let now = store.current
            result = await Task.detached(priority: .userInitiated) { (FitCheck.run(now, rules: rules), FitCheck.run(l, rules: rules)) }.value
        }
    }

    /// "Problems 8 → 6", green when it goes down.
    private func change(_ label: String, _ a: Int, _ b: Int) -> some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.secondary)
            Text("\(a) → \(b)").fontWeight(.bold).monospacedDigit()
                .foregroundStyle(b < a ? Color.green : (b > a ? Color.red : Color.secondary))
        }
        .font(.caption)
    }
}

// MARK: Furniture list

/// Every piece by floor and room. Tap one to go to it.
struct PiecesSheet: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private let roomOrder = ["living", "dining", "kitchen", "bedroom", "bath", "loft closet"]
    private let roomNames = ["living": "Living room", "dining": "Dining", "kitchen": "Kitchen", "bedroom": "Loft bedroom", "bath": "Loft bath", "loft closet": "Loft closet"]

    var body: some View {
        let issues = Dictionary(grouping: scene.fit.issues.filter { $0.level != .note }, by: { $0.pieceID ?? "" })
        let shown = store.current.pieces.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        let byRoom = Dictionary(grouping: shown) { store.rules.room($0) }
        NavigationStack {
            List {
                ForEach(roomOrder.filter { byRoom[$0] != nil }, id: \.self) { room in
                    Section(roomNames[room] ?? room.capitalized) {
                        ForEach(byRoom[room]!.sorted { $0.name < $1.name }) { p in
                            Button { go(p) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                                        let s = store.rules.size(p)
                                        Text("\(feetInches(s.w)) × \(feetInches(s.d)) × \(feetInches(s.h)) tall").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                    }
                                    Spacer()
                                    if let found = issues[p.id], let worst = found.min(by: { $0.level.rawValue < $1.level.rawValue }) {
                                        Image(systemName: worst.level == .problem ? "xmark.octagon.fill" : "exclamationmark.circle.fill")
                                            .foregroundStyle(worst.level == .problem ? Color.red : Color.orange)
                                    }
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a piece")
            .navigationTitle("Furniture (\(store.current.pieces.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close") } }
        }
        .presentationDetents([.medium, .large])
    }

    private func go(_ p: Piece) {
        scene.applyView(p.floor == .loft ? "planLoft" : "planMain")
        store.selection = .piece(p.id)
        dismiss()
    }
}

// MARK: First-use hints

/// A short card showing the gestures, shown until it's closed.
struct GestureHints: View {
    var onClose: () -> Void
    private let rows: [(String, String)] = onMac ? [
        ("cursorarrow.click", "Click a piece to select it, drag it to move it"),
        ("rotate.right", "R turns it 90°, Option-R a little; arrow keys nudge it, Delete removes it"),
        ("contextualmenu.and.cursorarrow", "Right-click a piece for its menu"),
        ("arrow.up.left.and.arrow.down.right", "Drag empty space or swipe two fingers to look around; pinch or the scroll wheel to zoom")
    ] : [
        ("hand.tap.fill", "Tap a piece to select it"),
        ("hand.draw.fill", "Press and drag to move it"),
        ("arrow.triangle.2.circlepath", "Twist two fingers to turn it"),
        ("arrow.up.left.and.arrow.down.right", "Pinch to zoom, drag empty space to look around")
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("How to move things").font(.subheadline.weight(.bold))
                Spacer()
                Button("Got it", action: onClose).font(.footnote.weight(.bold)).buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.small)
            }
            ForEach(rows, id: \.1) { r in
                Label(r.1, systemImage: r.0).font(.footnote)
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .padding(.horizontal, 14)
    }
}

// MARK: Move-in day

struct MoveInSheet: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    @Environment(\.dismiss) private var dismiss
    @State private var share: ShareItem?

    var body: some View {
        let steps = MoveIn.order(store.current, rules: store.rules, report: scene.fit)
        let done = steps.filter { $0.piece.placed == true }.count
        let loft = steps.filter { $0.piece.floor == .loft }, main = steps.filter { $0.piece.floor == .main }
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(done == steps.count && !steps.isEmpty ? "Everything's in" : "\(done) of \(steps.count) in place").font(.headline)
                            Spacer()
                            if done > 0 {
                                Button("Reset") { store.update { l in for i in l.pieces.indices { l.pieces[i].placed = nil } } }.font(.footnote)
                            }
                        }
                        ProgressView(value: Double(done), total: Double(max(1, steps.count))).tint(.green)
                    }
                } footer: {
                    Text("Carry things in from the top of this list down: the loft first, then the main floor from the far corner back to the door, so nothing you've placed blocks the way. The ruler line under each piece is where it goes, measured off the walls with a tape. The share button prints the whole list.")
                }
                Section {
                    Stepper(value: Binding(get: { store.current.doorWidth ?? Places.defaultDoor }, set: { v in store.update(undoable: false) { $0.doorWidth = v } }), in: 24...48, step: 0.5) {
                        measureRow("Front door opening", store.current.doorWidth, "door frame to door frame, with the door open")
                    }
                    Stepper(value: Binding(get: { store.current.stairWidth ?? Places.defaultStairs }, set: { v in store.update(undoable: false) { $0.stairWidth = v } }), in: 22...48, step: 0.5) {
                        measureRow("Stairs", store.current.stairWidth, "wall to handrail, at the narrowest point")
                    }
                    Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { scene.requestSheet = .outlets } } label: {
                        Label("Check the outlets match the real ones", systemImage: "bolt.fill")
                    }
                } header: { Text("Measure these first") } footer: {
                    Text("Every “will it fit through the door or up the stairs” check uses these two numbers. They're estimates until you measure.")
                }
                if !loft.isEmpty { Section("Up to the loft (\(loft.count))") { ForEach(Array(loft.enumerated()), id: \.1.id) { i, s in row(i + 1, s) } } }
                if !main.isEmpty { Section("Main floor (\(main.count))") { ForEach(Array(main.enumerated()), id: \.1.id) { i, s in row(loft.count + i + 1, s) } } }
            }
            .navigationTitle("Move-in day")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Close") }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        if let url = PlanPDF.make(store.current, rules: store.rules, fit: scene.fit) { share = ShareItem(url: url) }
                    } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel("Print or share the move-in sheet")
                }
            }
            .onAppear { scene.refreshFit() }
            .shareFile($share)
        }
        .presentationDetents([.large])
    }

    private func measureRow(_ label: String, _ value: Double?, _ how: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.subheadline)
                Text(value == nil ? "Estimate · measure \(how)" : "Measured · \(how)").font(.caption2).foregroundStyle(value == nil ? Color.orange : Color.secondary)
            }
            Spacer()
            Text(feetInches(value ?? (label.hasPrefix("Stairs") ? Places.defaultStairs : Places.defaultDoor))).font(.subheadline.weight(.bold)).monospacedDigit()
        }
    }

    private func row(_ n: Int, _ s: MoveIn.Step) -> some View {
        let p = s.piece, placed = p.placed == true, size = store.rules.size(p)
        return HStack(alignment: .top, spacing: 12) {
            Button { store.updatePiece(p.id) { $0.placed = placed ? nil : true } } label: {
                Image(systemName: placed ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(placed ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(placed ? "Placed" : "Not placed yet")
            VStack(alignment: .leading, spacing: 3) {
                Text("\(n). \(p.name)").font(.subheadline.weight(.semibold)).strikethrough(placed).foregroundStyle(placed ? Color.secondary : Color.primary)
                Text("\(feetInches(size.w)) × \(feetInches(size.d)) × \(feetInches(size.h)) tall · \(store.rules.room(p).capitalized)")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                if !s.tape.isEmpty && !placed {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Image(systemName: "ruler").font(.caption2).foregroundStyle(Color.accentColor)
                        Text(MoveIn.tapeText(s.tape)).font(.caption).foregroundStyle(.primary.opacity(0.85)).monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Where it goes: \(MoveIn.tapeText(s.tape))")
                }
                HStack(spacing: 6) {
                    if p.status == .toBuy { tag("Still to buy", .blue) }
                    if p.comesApart { tag("Comes apart", .secondary) }
                    if let e = s.entry { tag(e.level == .problem ? "May not fit in" : "Tight fit", e.level == .problem ? .red : .orange) }
                }
            }
            Spacer()
            Button { go(p) } label: { Image(systemName: "scope").font(.subheadline) }
                .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                .accessibilityLabel("Show where it goes")
        }
        .padding(.vertical, 2)
    }

    private func tag(_ text: String, _ c: Color) -> some View {
        Text(text).font(.caption2.weight(.bold)).padding(.horizontal, 6).padding(.vertical, 2)
            .foregroundStyle(c).background(c.opacity(0.12), in: .capsule)
    }

    private func go(_ p: Piece) {
        scene.applyView(p.floor == .loft ? "planLoft" : "planMain")
        store.selection = .piece(p.id)
        dismiss()
    }
}
