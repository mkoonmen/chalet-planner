import SwiftUI

struct PieceCard: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    let id: String
    @Binding var expanded: Bool
    @Binding var sheet: SheetKind?

    private var piece: Piece? { store.current.piece(id) }

    var body: some View {
        if let p = piece {
            let rules = store.rules
            let size = rules.size(p)
            let clashes = rules.clashes(p, in: store.current)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(.title3.weight(.bold)).lineLimit(1)
                        Text("\(feetInches(size.w)) wide · \(feetInches(size.d)) deep · \(feetInches(size.h)) tall")
                            .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Spacer()
                    Button { withAnimation(.snappy) { expanded.toggle() } } label: {
                        Image(systemName: expanded ? "chevron.down" : "chevron.up").font(.headline).frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(expanded ? "Show less" : "Show more")
                    Button { store.selection = nil } label: {
                        Image(systemName: "xmark").font(.headline).frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if !clashes.isEmpty {
                            Note(text: "Bumps into \(clashes.prefix(3).joined(separator: ", "))." + (clashes.contains("the baseboard heater") ? " Keep furniture 6–12″ off the heaters." : ""), bad: true)
                        }
                        if p.watts > 0 { cordNote(p) }
                        actions(p)
                        gaps(p)
                        if p.status != .own || p.price != nil || p.link != nil { shopping(p) }
                        PieceEditor(store: store, id: id)
                    }
                    .padding(.bottom, 8)
                }
                .scrollIndicators(.hidden)
            }
            .padding(16)
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
        }
    }

    @ViewBuilder private func cordNote(_ p: Piece) -> some View {
        if let c = store.rules.cord(p, in: store.current) {
            let long = c.length > Plan.cordLength
            Note(text: "Plugs into \(c.outlet.label)\(c.outlet.guess ? " (spot not confirmed)" : ""), about \(feetInches(c.length)) of cord. "
                 + (long ? "That's past a normal 6 ft cord: move it closer, or use one heavy-duty extension cord (not chained power strips)." : "A normal cord reaches."),
                 bad: long)
        } else {
            Note(text: "No outlet on this floor.", bad: true)
        }
    }

    private func actions(_ p: Piece) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip("rotate.right", "Turn 90°") { store.updatePiece(id) { $0.rot = ($0.rot + 90).truncatingRemainder(dividingBy: 360); store.rules.clamp(&$0) } }
                Chip("rotate.right", "15°") { store.updatePiece(id) { $0.rot = ($0.rot + 15).truncatingRemainder(dividingBy: 360); store.rules.clamp(&$0) } }
                Chip("plus.square.on.square", "Duplicate") { store.duplicate(id) }
                Chip(p.floor == .main ? "arrow.up.square" : "arrow.down.square", p.floor == .main ? "To loft" : "To main floor") {
                    let to = p.floor.other
                    store.moveToOtherFloor(id)
                    scene.applyView(to == .loft ? "planLoft" : "planMain")
                }
                Chip("arkit", "Real size") { scene.startAR(.piece) }
                Chip("trash", "Remove", role: .destructive) { store.remove(id) }
            }
        }
    }

    private func gaps(_ p: Piece) -> some View {
        let arrows = ["arrow.left", "arrow.right", "arrow.up", "arrow.down"]
        return VStack(spacing: 6) {
            ForEach(store.rules.clearances(p, in: store.current), id: \.dir) { g in
                HStack {
                    Image(systemName: arrows[g.dir]).frame(width: 18).foregroundStyle(.secondary)
                    Text(g.name).font(.subheadline).lineLimit(1)
                    Spacer()
                    Text(feetInches(g.dist)).font(.subheadline.weight(.bold)).monospacedDigit()
                        .foregroundStyle(g.dist < 18 && p.kind != "wall" ? Color.orange : Color.primary)
                }
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 14))
    }

    private func shopping(_ p: Piece) -> some View {
        HStack {
            Image(systemName: "cart").foregroundStyle(.secondary)
            Text(p.status.label).font(.subheadline.weight(.semibold))
            if let price = p.price { Text(money(price)).font(.subheadline).monospacedDigit() }
            Spacer()
            if let s = p.link, let url = URL(string: s), url.scheme != nil {
                Link(destination: url) { Label("Open", systemImage: "safari").font(.subheadline.weight(.semibold)) }
            }
        }
    }
}

struct Note: View {
    let text: String
    let bad: Bool
    var body: some View {
        Text(text)
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background((bad ? Color.red : Color.green).opacity(0.12), in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke((bad ? Color.red : Color.green).opacity(0.35)))
    }
}

struct Chip: View {
    let symbol: String
    let label: String
    var role: ButtonRole?
    let action: () -> Void
    init(_ symbol: String, _ label: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.role = role
        self.action = action
    }
    var body: some View {
        Button(role: role, action: action) {
            Label(label, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 9)
                .foregroundStyle(role == .destructive ? Color.red : Color.primary)
                .background(Color.primary.opacity(0.07), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

/// Name, size, power, price and link for one piece.
struct PieceEditor: View {
    @ObservedObject var store: PlannerStore
    let id: String
    @State private var w = ""
    @State private var d = ""
    @State private var h = ""

    private var piece: Piece? { store.current.piece(id) }

    private func bind<T>(_ key: WritableKeyPath<Piece, T>, _ fallback: T) -> Binding<T> {
        Binding(get: { piece?[keyPath: key] ?? fallback }, set: { v in store.updatePiece(id, undoable: false) { $0[keyPath: key] = v } })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Details").font(.headline)
            field("Name") { TextField("Name", text: bind(\.name, "")).multilineTextAlignment(.trailing) }
            HStack(spacing: 8) {
                sizeBox("Wide", $w)
                sizeBox("Deep", $d)
                sizeBox("Tall", $h)
                Button("Set size") {
                    store.setSize(id, w: Double(w), d: Double(d), h: Double(h))
                    loadSize()
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
            }
            field("Plugs in (watts, 0 = no)") {
                TextField("0", value: bind(\.watts, 0), format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing)
            }
            field("Status") {
                Picker("Status", selection: bind(\.status, .own)) {
                    ForEach(PieceStatus.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu)
            }
            field("Price") {
                TextField("$", value: Binding(get: { piece?.price }, set: { v in store.updatePiece(id, undoable: false) { $0.price = v } }), format: .currency(code: "USD"))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
            field("Store") {
                TextField("Where from", text: Binding(get: { piece?.store ?? "" }, set: { v in store.updatePiece(id, undoable: false) { $0.store = v.isEmpty ? nil : v } }))
                    .multilineTextAlignment(.trailing)
            }
            field("Link") {
                TextField("https://", text: Binding(get: { piece?.link ?? "" }, set: { v in store.updatePiece(id, undoable: false) { $0.link = v.isEmpty ? nil : v } }))
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().multilineTextAlignment(.trailing)
            }
            field("Note") {
                TextField("Anything to remember", text: Binding(get: { piece?.note ?? "" }, set: { v in store.updatePiece(id, undoable: false) { $0.note = v.isEmpty ? nil : v } }))
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 14))
        .onAppear(perform: loadSize)
        .onChange(of: id) { loadSize() }
    }

    private func loadSize() {
        guard let p = piece else { return }
        let s = store.rules.size(p)
        w = String(format: "%.1f", s.w)
        d = String(format: "%.1f", s.d)
        h = String(format: "%.1f", s.h)
    }

    private func sizeBox(_ label: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            TextField("in", text: text).keyboardType(.decimalPad).font(.subheadline.monospacedDigit())
                .padding(6).background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 8))
        }
    }

    private func field<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            content()
        }
    }
}

struct OutletCard: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    let id: String

    var body: some View {
        if let o = store.current.outlet(id) {
            let load = store.rules.loads(store.current)[id]
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: o.kind.symbol).foregroundStyle(.orange)
                    Text(o.label).font(.title3.weight(.bold)).lineLimit(1)
                    Spacer()
                    Button { store.selection = nil } label: { Image(systemName: "xmark").font(.headline).frame(width: 34, height: 34) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(o.guess ? "Placed from a partial view in your photos. Drag the dot along the wall if it's off, or confirm it." : "From your move-in photos. Drag the dot along the wall to move it.")
                            .font(.footnote).foregroundStyle(.secondary)
                        if o.kind.powered {
                            if let load {
                                Note(text: "Plugged in here: \(load.names.joined(separator: ", ")). About \(Int(load.watts)) W of \(Int(Plan.circuitLimit)) W safe on a 15 amp circuit.", bad: load.watts > Plan.circuitLimit)
                            } else {
                                Note(text: "Nothing plugged in here yet.", bad: false)
                            }
                        }
                        HStack {
                            Text("Type").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            Picker("Type", selection: Binding(get: { o.kind }, set: { v in store.updateOutlet(id) { $0.kind = v } })) {
                                ForEach(OutletKind.allCases) { Text($0.label).tag($0) }
                            }
                            .pickerStyle(.menu)
                        }
                        HStack {
                            Text("Label").font(.subheadline).foregroundStyle(.secondary)
                            TextField("Label", text: Binding(get: { o.label }, set: { v in store.updateOutlet(id, undoable: false) { $0.label = v } }))
                                .multilineTextAlignment(.trailing)
                        }
                        HStack {
                            Text("Height off the floor").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            Stepper("\(Int(o.h))″", value: Binding(get: { o.h }, set: { v in store.updateOutlet(id, undoable: false) { $0.h = v } }), in: 4...90, step: 1)
                                .fixedSize()
                        }
                        HStack(spacing: 8) {
                            if o.guess { Chip("checkmark.circle", "It's right here") { store.updateOutlet(id) { $0.guess = false } } }
                            Chip("trash", "Delete", role: .destructive) { store.removeOutlet(id) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .padding(16)
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
        }
    }
}
