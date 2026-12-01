import SwiftUI
import RealityKit

struct SceneHost: UIViewRepresentable {
    let controller: SceneController
    func makeUIView(context: Context) -> ARView { controller.arView }
    func updateUIView(_ uiView: ARView, context: Context) {}
}

enum SheetKind: String, Identifiable {
    case add, outlets, shop, layouts, ar
    var id: String { rawValue }
}

struct PlannerView: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    var startupError: String?
    @State private var sheet: SheetKind?
    @State private var showSun = false
    @State private var cardExpanded = false

    private var cardHeight: CGFloat {
        if scene.arMode != .off || store.selection == nil { return 0 }
        return cardExpanded ? 470 : 300
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                SceneHost(controller: scene)
                OverlayLayer(scene: scene, store: store)
            }
            .coordinateSpace(name: "scene")
            .padding(.bottom, cardHeight * 0.55)
            .ignoresSafeArea()
            .animation(.snappy(duration: 0.3), value: cardHeight)

            if scene.arMode == .off {
                VStack(spacing: 8) {
                    TopBar(store: store, scene: scene, sheet: $sheet)
                    ViewStrip(scene: scene)
                    Spacer()
                    if scene.measuring { MeasureBanner(scene: scene) }
                    if scene.dragging { DragBanner(scene: scene) }
                    bottom
                }
            } else {
                ARControls(scene: scene, store: store)
            }

            if !scene.loaded {
                LoadingView(error: startupError ?? scene.loadError).transition(.opacity)
            }
        }
        .sheet(item: $sheet) { kind in
            switch kind {
            case .add: AddSheet(store: store, scene: scene)
            case .outlets: OutletsSheet(store: store, scene: scene)
            case .shop: ShopSheet(store: store, scene: scene)
            case .layouts: LayoutsSheet(store: store)
            case .ar: ARSheet(store: store, scene: scene)
            }
        }
        .onChange(of: store.current) { scene.sync() }
        .onChange(of: store.selection) {
            scene.sync()
            if store.selection == nil { cardExpanded = false }
        }
        .onChange(of: store.currentID) { scene.updateSun() }
        .onChange(of: scene.loaded) {
            // used for the automatic screenshots: -sheet add|outlets|shop|layouts|ar, -sunpanel
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-sheet"), i + 1 < args.count { sheet = SheetKind(rawValue: args[i + 1]) }
            if args.contains("-sunpanel") { showSun = true }
        }
    }

    @ViewBuilder private var bottom: some View {
        if let id = store.selection?.pieceID, store.current.piece(id) != nil {
            PieceCard(store: store, scene: scene, id: id, expanded: $cardExpanded, sheet: $sheet)
                .frame(maxHeight: cardHeight)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let id = store.selection?.outletID, store.current.outlet(id) != nil {
            OutletCard(store: store, scene: scene, id: id)
                .frame(maxHeight: 300)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            VStack(spacing: 10) {
                if showSun { SunPanel(store: store, scene: scene).transition(.move(edge: .bottom).combined(with: .opacity)) }
                Toolbar(scene: scene, sheet: $sheet, showSun: $showSun)
            }
        }
    }
}

// MARK: top

struct TopBar: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    @Binding var sheet: SheetKind?

    var body: some View {
        HStack(spacing: 8) {
            Button { sheet = .layouts } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.stack.3d.up.fill")
                    Text(store.current.name).lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                RoundIcon(symbol: "arrow.uturn.backward", label: "Undo", enabled: store.canUndo) { store.undo() }
                RoundIcon(symbol: "arrow.uturn.forward", label: "Redo", enabled: store.canRedo) { store.redo() }
                RoundIcon(symbol: scene.loftVisible ? "square.2.layers.3d.top.filled" : "square.2.layers.3d.bottom.filled",
                          label: scene.loftVisible ? "Hide loft" : "Show loft", enabled: true) { scene.setLoft(!scene.loftVisible) }
            }
            .padding(4)
            .glassEffect(.regular, in: .capsule)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }
}

struct RoundIcon: View {
    let symbol: String
    let label: String
    let enabled: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 38, height: 38)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}

struct ViewStrip: View {
    @ObservedObject var scene: SceneController
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Views.all) { v in
                    Button { scene.applyView(v.id) } label: {
                        Label(v.label, systemImage: v.symbol)
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(scene.viewID == v.id ? Color.white : Color.primary)
                            .background(scene.viewID == v.id ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.clear), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
            }
            .padding(.horizontal, 12)
        }
    }
}

// MARK: bottom

struct Toolbar: View {
    @ObservedObject var scene: SceneController
    @Binding var sheet: SheetKind?
    @Binding var showSun: Bool

    var body: some View {
        HStack(spacing: 0) {
            tool("plus", "Add") { sheet = .add }
            tool("bolt.fill", "Outlets") { sheet = .outlets }
            tool("cart.fill", "Shop") { sheet = .shop }
            tool("ruler.fill", "Measure", on: scene.measuring) { scene.setMeasuring(!scene.measuring) }
            tool("sun.max.fill", "Sun", on: showSun) { withAnimation(.snappy) { showSun.toggle() } }
            tool("arkit", "AR") { sheet = .ar }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private func tool(_ symbol: String, _ label: String, on: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 19, weight: .semibold))
                Text(label).font(.caption2.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(on ? Color.accentColor : Color.primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct MeasureBanner: View {
    @ObservedObject var scene: SceneController
    var body: some View {
        HStack {
            Image(systemName: "ruler")
            Text(scene.measureText).font(.subheadline.weight(.semibold))
            Spacer()
            Button("Done") { scene.setMeasuring(false) }.font(.subheadline.weight(.bold))
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 12)
    }
}

struct DragBanner: View {
    @ObservedObject var scene: SceneController
    var body: some View {
        Label(scene.snapped ? "Snapped flush" : "Drag to move · twist with two fingers to turn", systemImage: scene.snapped ? "magnet" : "hand.draw")
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 14).padding(.vertical, 9)
            .glassEffect(.regular, in: .capsule)
    }
}

struct SunPanel: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    @State private var season = 0

    private let seasons: [(String, Int, Int)] = [("Today", 0, 0), ("Winter", 12, 21), ("Spring", 3, 20), ("Summer", 6, 21), ("Fall", 9, 22)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "sun.horizon.fill").foregroundStyle(.orange)
                Text(scene.sunSummary).font(.subheadline.weight(.semibold))
            }
            Slider(value: Binding(get: { scene.sunMinutes }, set: { scene.sunMinutes = $0; scene.updateSun() }), in: 300...1290, step: 5)
            Picker("Time of year", selection: $season) {
                ForEach(seasons.indices, id: \.self) { Text(seasons[$0].0).tag($0) }
            }
            .pickerStyle(.segmented)
            .onChange(of: season) {
                let s = seasons[season]
                if s.1 == 0 { scene.sunDate = Date() } else {
                    var c = DateComponents()
                    c.year = Calendar.current.component(.year, from: Date())
                    c.month = s.1
                    c.day = s.2
                    scene.sunDate = Calendar.current.date(from: c) ?? Date()
                }
                scene.updateSun()
            }
            HStack {
                Text("Front window faces").font(.footnote)
                Spacer()
                Picker("Front window faces", selection: Binding(get: { store.current.frontFaces }, set: { v in store.update { $0.frontFaces = v }; scene.updateSun() })) {
                    Text("North").tag(0.0)
                    Text("East").tag(90.0)
                    Text("South").tag(180.0)
                    Text("West").tag(270.0)
                }
                .pickerStyle(.menu)
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .padding(.horizontal, 12)
    }
}

// MARK: labels drawn over the 3D view

struct OverlayLayer: View {
    @ObservedObject var scene: SceneController
    @ObservedObject var store: PlannerStore
    @State private var dragStarted = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.allowsHitTesting(false)
            ForEach(scene.overlay) { item in
                marker(item).position(item.point)
            }
        }
    }

    @ViewBuilder private func marker(_ item: OverlayItem) -> some View {
        switch item.kind {
        case .outlet:
            let id = String(item.id.dropFirst(2))
            OutletDot(item: item)
                .onTapGesture { store.selection = .outlet(id) }
                .gesture(DragGesture(minimumDistance: 6, coordinateSpace: CoordinateSpace.named("scene"))
                    .onChanged { v in
                        guard store.selection == .outlet(id) else { return }
                        scene.dragOutlet(id, to: v.location, began: !dragStarted)
                        dragStarted = true
                    }
                    .onEnded { _ in dragStarted = false })
        case .gap:
            Text(item.text)
                .font(.caption.weight(.bold)).monospacedDigit()
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(item.warn ? Color.orange : Color(red: 0.16, green: 0.45, blue: 0.75), in: .capsule)
                .foregroundStyle(.white)
                .allowsHitTesting(false)
        case .measure:
            Text(item.text)
                .font(.callout.weight(.heavy)).monospacedDigit()
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.yellow, in: .capsule)
                .foregroundStyle(.black)
                .allowsHitTesting(false)
        }
    }
}

struct OutletDot: View {
    let item: OverlayItem
    var color: Color {
        if item.warn { return .red }
        switch item.outletKind {
        case .outlet, .gfci: return Color(red: 0.84, green: 0.53, blue: 0.11)
        case .data, .cable: return Color(red: 0.17, green: 0.47, blue: 0.72)
        case .sw: return Color(red: 0.42, green: 0.46, blue: 0.51)
        }
    }
    var body: some View {
        ZStack {
            Circle().fill(.white).frame(width: item.selected ? 36 : 28, height: item.selected ? 36 : 28)
            Circle().fill(color).frame(width: item.selected ? 30 : 23, height: item.selected ? 30 : 23)
            Image(systemName: item.outletKind.symbol).font(.system(size: item.selected ? 14 : 11, weight: .bold)).foregroundStyle(.white)
            if item.guess {
                Text("?").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 14, height: 14).background(Color.purple, in: Circle()).offset(x: 11, y: -11)
            }
        }
        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
}
