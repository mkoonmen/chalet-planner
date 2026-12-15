import SwiftUI
import RealityKit

struct SceneHost: UIViewRepresentable {
    let controller: SceneController
    func makeUIView(context: Context) -> ARView { controller.arView }
    func updateUIView(_ uiView: ARView, context: Context) {}
}

enum SheetKind: String, Identifiable {
    case add, outlets, shop, layouts, ar, fit, tips, pieces, movein
    var id: String { rawValue }
}

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Offers a file: the share sheet on a phone, a Save dialog on a Mac.
struct ShareFile: ViewModifier {
    @Binding var item: ShareItem?
    func body(content: Content) -> some View {
        #if targetEnvironment(macCatalyst)
        content.onChange(of: item?.id) {
            guard let url = item?.url else { return }
            item = nil
            let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
            topController()?.present(picker, animated: true)
        }
        #else
        content.sheet(item: $item) { i in ShareSheet(url: i.url).presentationDetents([.medium, .large]) }
        #endif
    }
}

/// The view controller showing on top right now (to present a Save dialog from).
func topController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var c = scenes.flatMap(\.windows).first { $0.isKeyWindow }?.rootViewController ?? scenes.first?.windows.first?.rootViewController
    while let next = c?.presentedViewController { c = next }
    return c
}

extension View {
    func shareFile(_ item: Binding<ShareItem?>) -> some View { modifier(ShareFile(item: item)) }
}

struct PlannerView: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var scene: SceneController
    var startupError: String?
    @State private var sheet: SheetKind?
    @State private var showSun = false
    @State private var cardExpanded = false
    @State private var share: ShareItem?
    @AppStorage("tipsSeen7") private var tipsSeen = false
    @AppStorage("gesturesSeen") private var gesturesSeen = false
    private var hideHints: Bool { ProcessInfo.processInfo.arguments.contains("-noHints") }

    /// A wide window (the Mac, an iPad, a phone on its side): the piece card goes to the side instead of the bottom.
    @State private var wide = false

    private var cardHeight: CGFloat {
        if scene.arMode != .off || store.selection == nil || wide { return 0 }
        return cardExpanded ? 470 : 300
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear.onGeometryChange(for: Bool.self) { $0.size.width >= 820 } action: { wide = $0 }
            ZStack {
                SceneHost(controller: scene)
                OverlayLayer(scene: scene, store: store)
            }
            .coordinateSpace(name: "scene")
            .padding(.bottom, cardHeight * 0.55)
            .ignoresSafeArea()
            .animation(.snappy(duration: 0.3), value: cardHeight)

            if scene.arMode == .off && scene.walking {
                WalkControls(scene: scene)
            } else if scene.arMode == .off {
                VStack(spacing: 8) {
                    TopBar(store: store, scene: scene, sheet: $sheet)
                    ViewStrip(scene: scene)
                    Spacer()
                    VStack(spacing: 8) {
                    if scene.measuring { MeasureBanner(scene: scene) }
                    if scene.fitVisible && store.selection == nil { FitBanner(scene: scene, sheet: $sheet) }
                    if scene.dragging { DragBanner(scene: scene) }
                    if scene.rearranging || !scene.rearrangeNote.isEmpty {
                        HStack(spacing: 10) {
                            if scene.rearranging { ProgressView() } else { Image(systemName: "shuffle").foregroundStyle(.secondary) }
                            // the arrangement's name, then what it did
                            let lines = scene.rearranging ? ["Working out the room…"] : scene.rearrangeNote.split(separator: "\n", maxSplits: 1).map(String.init)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lines.first ?? "").font(.subheadline.weight(.semibold))
                                if lines.count > 1 { Text(lines[1]).font(.footnote).foregroundStyle(.secondary) }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            if !scene.rearranging {
                                if scene.rearrangeApplied {
                                    Button("Undo") { store.undo(); scene.rearrangeNote = ""; scene.sync(); scene.refreshFit() }
                                        .font(.subheadline.weight(.bold)).buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
                                }
                                if scene.rearrangeMore {
                                    Button("Next") { scene.rearrange() }
                                        .font(.subheadline.weight(.bold)).buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.small)
                                } else {
                                    Button("OK") { scene.rearrangeNote = "" }
                                        .font(.subheadline.weight(.bold)).buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.small)
                                }
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .glassEffect(.regular, in: .rect(cornerRadius: 24))
                        .padding(.horizontal, 14)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    if let name = store.removedName {
                        HStack(spacing: 10) {
                            Image(systemName: "trash").foregroundStyle(.secondary)
                            Text("Removed \(name)").font(.subheadline.weight(.semibold)).lineLimit(1)
                            Spacer()
                            Button("Undo") { store.undo(); store.removedName = nil; scene.sync() }
                                .font(.subheadline.weight(.bold)).buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.small)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.horizontal, 14)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .task(id: name) { try? await Task.sleep(for: .seconds(5)); withAnimation { store.removedName = nil } }
                    }
                    if !gesturesSeen && scene.loaded && sheet == nil && store.selection == nil && scene.arMode == .off && !hideHints {
                        GestureHints { withAnimation(.snappy) { gesturesSeen = true } }.transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    bottom
                    }
                    .frame(maxWidth: wide ? 720 : .infinity)
                }
                .overlay(alignment: .topTrailing) { sideCard }
            } else {
                ARControls(scene: scene, store: store)
            }

            if !scene.loaded {
                LoadingView(error: startupError ?? scene.loadError).transition(.opacity)
            }
        }
        .sheet(item: $sheet) { kind in
            Group {
                switch kind {
                case .add: AddSheet(store: store, scene: scene)
                case .outlets: OutletsSheet(store: store, scene: scene)
                case .shop: ShopSheet(store: store, scene: scene)
                case .layouts: LayoutsSheet(store: store)
                case .ar: ARSheet(store: store, scene: scene)
                case .fit: FitSheet(store: store, scene: scene)
                case .tips: TipsSheet()
                case .pieces: PiecesSheet(store: store, scene: scene)
                case .movein: MoveInSheet(store: store, scene: scene)
                }
            }
            // a solid backing: at half height the default glass lets the plan and the toolbar show through the text
            .presentationBackground(.thickMaterial)
            // on a Mac a sheet is a panel in the window: give it room for its buttons and lists
            .frame(minWidth: onMac ? 640 : nil, idealWidth: onMac ? 700 : nil, minHeight: onMac ? 720 : nil)
        }
        .shareFile($share)
        .onChange(of: scene.requestShare) { _, next in
            if let next { share = ShareItem(url: next); scene.requestShare = nil }
        }
        .onChange(of: scene.requestSheet) { _, next in
            if let next { sheet = next; scene.requestSheet = nil }
        }
        .onChange(of: store.current) {
            scene.sync()
            scene.scheduleFit()
        }
        .onChange(of: store.selection) {
            scene.sync()
            if !scene.fixing { scene.fixNote = ""; scene.fixMoved = false }
            if store.selection == nil { cardExpanded = false }
        }
        .onChange(of: store.currentID) { scene.updateSun() }
        .onChange(of: scene.loaded) {
            // used for the automatic screenshots: -sheet add|outlets|shop|layouts|ar, -sunpanel
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-sheet"), i + 1 < args.count {
                sheet = SheetKind(rawValue: args[i + 1])
            } else if scene.loaded && !tipsSeen && startupError == nil {
                sheet = .tips
            }
            if scene.loaded { tipsSeen = true }
            if args.contains("-sunpanel") { showSun = true }
            if args.contains("-pdf"), let url = PlanPDF.make(store.current, rules: store.rules, fit: scene.fit) { share = ShareItem(url: url) }
        }
    }

    /// The piece or outlet card at the side of a wide window.
    @ViewBuilder private var sideCard: some View {
        if wide {
            Group {
                if let id = store.selection?.pieceID, store.current.piece(id) != nil {
                    PieceCard(store: store, scene: scene, id: id, expanded: .constant(true), sheet: $sheet)
                } else if let id = store.selection?.outletID, store.current.outlet(id) != nil {
                    OutletCard(store: store, scene: scene, id: id)
                }
            }
            .frame(width: 380)
            .frame(maxHeight: 640, alignment: .top)
            .padding(.top, 104).padding(.trailing, 14)
            .transition(.move(edge: .trailing).combined(with: .opacity))
            .animation(.snappy, value: store.selection)
        }
    }

    @ViewBuilder private var bottom: some View {
        if !wide, let id = store.selection?.pieceID, store.current.piece(id) != nil {
            PieceCard(store: store, scene: scene, id: id, expanded: $cardExpanded, sheet: $sheet)
                .frame(maxHeight: cardHeight)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if !wide, let id = store.selection?.outletID, store.current.outlet(id) != nil {
            OutletCard(store: store, scene: scene, id: id)
                .frame(maxHeight: 300)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            VStack(spacing: 10) {
                if showSun { SunPanel(store: store, scene: scene).transition(.move(edge: .bottom).combined(with: .opacity)) }
                Toolbar(scene: scene, store: store, sheet: $sheet, showSun: $showSun, share: $share)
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
    @AppStorage("gesturesSeen") private var gesturesSeen = false
    @ObservedObject var scene: SceneController
    @ObservedObject var store: PlannerStore
    @Binding var sheet: SheetKind?
    @Binding var showSun: Bool
    @Binding var share: ShareItem?

    var body: some View {
        HStack(spacing: 0) {
            tool("plus", "Add") { sheet = .add }
            tool("checkmark.seal.fill", "Check", badge: scene.fit.problems) { sheet = .fit }
            tool("figure.walk", "Walk") { scene.startWalk(scene.activeFloor) }
            if !onMac { tool("arkit", "AR") { sheet = .ar } }
            tool("shuffle", "Rearrange") { scene.rearrange() }
            Menu {
                Button { sheet = .shop } label: { Label("Shopping list", systemImage: "cart.fill") }
                Button { scene.rearrange(.main) } label: { Label("Rearrange the main floor", systemImage: "shuffle") }
                Button { scene.rearrange(.loft) } label: { Label("Rearrange the loft", systemImage: "shuffle") }
                Divider()
                Button { sheet = .movein } label: { Label("Move-in day", systemImage: "shippingbox.fill") }
                Button { sheet = .pieces } label: { Label("Furniture list", systemImage: "list.bullet") }
                Button { sheet = .layouts } label: { Label("Layouts & ideas", systemImage: "square.stack.3d.up") }
                Button { gesturesSeen = false } label: { Label("How to move things", systemImage: "hand.tap") }
                Divider()
                Button { sheet = .outlets } label: { Label("Outlets & wiring", systemImage: "bolt.fill") }
                Button { scene.setOutletsVisible(!scene.outletsVisible) } label: {
                    Label(scene.outletsVisible ? "Hide outlets on the plan" : "Show outlets on the plan", systemImage: scene.outletsVisible ? "eye.slash" : "eye")
                }
                Button { withAnimation(.snappy) { showSun.toggle() } } label: { Label(showSun ? "Hide sun & time of day" : "Sun & time of day", systemImage: "sun.max.fill") }
                Button { scene.setMeasuring(!scene.measuring) } label: { Label(scene.measuring ? "Stop measuring" : "Tape measure", systemImage: "ruler.fill") }
                Button { scene.setFitVisible(!scene.fitVisible) } label: { Label(scene.fitVisible ? "Hide walking paths" : "Show walking paths", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
                Divider()
                Button {
                    if let url = PlanPDF.make(store.current, rules: store.rules, fit: scene.fit) { share = ShareItem(url: url) }
                } label: { Label("Share floor plan (PDF)", systemImage: "doc.richtext") }
                Button {
                    scene.snapshot { url in DispatchQueue.main.async { if let url { share = ShareItem(url: url) } } }
                } label: { Label("Share a picture of this view", systemImage: "photo") }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "ellipsis.circle.fill").font(.system(size: 19, weight: .semibold))
                    Text("More").font(.caption2.weight(.semibold))
                }
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(Color.primary)
                .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private func tool(_ symbol: String, _ label: String, on: Bool = false, badge: Int = 0, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 19, weight: .semibold))
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text("\(badge)").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                                .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                                .background(Color.red, in: Capsule()).offset(x: 10, y: -8)
                        }
                    }
                Text(label).font(.caption2.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(on ? Color.accentColor : Color.primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct FitBanner: View {
    @ObservedObject var scene: SceneController
    @Binding var sheet: SheetKind?
    var body: some View {
        HStack {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
            Text("Walking paths: green is roomy, yellow is snug, red is too tight").font(.footnote.weight(.semibold))
            Spacer(minLength: 4)
            Button("Hide") { scene.setFitVisible(false) }.font(.footnote.weight(.bold))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 12)
    }
}

struct WalkControls: View {
    @ObservedObject var scene: SceneController
    @State private var knob = CGSize.zero

    var body: some View {
        VStack {
            HStack {
                Label(scene.walkFloor == .main ? "Main floor · eye height 5′ 4″" : "Loft · eye height 5′ 4″", systemImage: "figure.walk")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                Spacer()
                Button { scene.stopWalk() } label: { Text("Done").font(.headline).padding(.horizontal, 20).padding(.vertical, 10) }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            Text(onMac ? "W A S D or the arrow keys to walk (Shift to hurry) · drag to look around · Esc to stop" : "Stick to walk · drag anywhere else to look around")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .glassEffect(.regular, in: .capsule)
            Spacer()
            HStack(alignment: .bottom) {
                if !onMac {
                ZStack {
                    Circle().fill(.black.opacity(0.18)).frame(width: 132, height: 132)
                    Circle().stroke(.white.opacity(0.6), lineWidth: 2).frame(width: 132, height: 132)
                    Circle().fill(.white).frame(width: 56, height: 56).shadow(radius: 3).offset(knob)
                }
                .contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        var d = v.translation
                        let len = sqrt(d.width * d.width + d.height * d.height)
                        if len > 46 { d = CGSize(width: d.width / len * 46, height: d.height / len * 46) }
                        knob = d
                        scene.walkInput = SIMD2(Double(d.width / 46), Double(-d.height / 46))
                    }
                    .onEnded { _ in
                        withAnimation(.snappy) { knob = .zero }
                        scene.walkInput = .zero
                    })
                }
                Spacer()
                Button { scene.toggleWalkFloor() } label: {
                    Label(scene.walkFloor == .main ? "Upstairs" : "Downstairs", systemImage: scene.walkFloor == .main ? "arrow.up.right" : "arrow.down.left")
                        .font(.subheadline.weight(.semibold)).padding(.horizontal, 16).padding(.vertical, 12)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 26)
        }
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
            VStack(alignment: .leading, spacing: 6) {
                Text("Front window and patio face").font(.footnote).foregroundStyle(.secondary)
                Picker("Front faces", selection: Binding(get: { store.current.frontFaces < 90 || store.current.frontFaces > 270 ? 0.0 : 180.0 },
                                                         set: { v in store.update { $0.frontFaces = v }; scene.applySiteOrientation(); scene.updateSun() })) {
                    Text("Golf course (south)").tag(180.0)
                    Text("Parking lot (north)").tag(0.0)
                }
                .pickerStyle(.segmented)
                Text("Best guess from Street View: the skylights on your roof face the parking-lot side. Switch it if your front door turns out to face the golf course.")
                    .font(.caption2).foregroundStyle(.secondary)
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
        case .route:
            Text(item.text)
                .font(.caption.weight(.heavy)).monospacedDigit()
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(item.selected ? Color.red : (item.warn ? Color.orange : Color.green), in: .capsule)
                .foregroundStyle(.white)
                .allowsHitTesting(false)
        case .room:
            Button {
                if !item.action.isEmpty { scene.applyView(item.action) }
            } label: {
                VStack(spacing: 0) {
                    HStack(spacing: 3) {
                        Text(item.text.uppercased()).font(.system(size: 10, weight: .heavy)).kerning(0.8)
                        if !item.action.isEmpty { Image(systemName: "arrow.up.right.circle.fill").font(.system(size: 9)) }
                    }
                    Text(item.sub).font(.system(size: 10, weight: .semibold)).monospacedDigit()
                }
                .padding(.horizontal, 7).padding(.vertical, 3)
                .foregroundStyle(Color.black.opacity(0.72))
                .background(Color.white.opacity(0.7), in: .rect(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .disabled(item.action.isEmpty)
            .accessibilityLabel("\(item.text), \(item.sub)\(item.action.isEmpty ? "" : ". Tap to look inside")")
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
