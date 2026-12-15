import SwiftUI

@main
struct ChaletApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
        .commands { ChaletCommands(model: model) }
    }
}

/// The Mac menu bar (also the keyboard shortcuts on an iPad with a keyboard).
struct ChaletCommands: Commands {
    @ObservedObject var model: AppModel

    private func act(_ f: (PlannerStore, SceneController) -> Void) {
        guard let st = model.store, let sc = model.scene else { return }
        f(st, sc)
        sc.sync()
    }
    private func show(_ k: SheetKind) { model.scene?.requestSheet = k }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Add Furniture…") { show(.add) }.keyboardShortcut("n")
            Button("Layouts & Ideas…") { show(.layouts) }.keyboardShortcut("o")
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { act { st, _ in st.undo() } }.keyboardShortcut("z")
            Button("Redo") { act { st, _ in st.redo() } }.keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .printItem) {
            Button("Save Floor Plan PDF…") {
                act { st, sc in sc.requestShare = PlanPDF.make(st.current, rules: st.rules, fit: sc.fit) }
            }.keyboardShortcut("p")
            Button("Save Picture of This View…") {
                act { _, sc in sc.snapshot { url in DispatchQueue.main.async { sc.requestShare = url } } }
            }.keyboardShortcut("s", modifiers: [.command, .shift])
        }
        CommandMenu("Furniture") {
            Button("Turn 90°") { act { _, sc in sc.turnSelected(90) } }.keyboardShortcut("]")
            Button("Turn the Other Way") { act { _, sc in sc.turnSelected(-90) } }.keyboardShortcut("[")
            Button("Duplicate") { act { st, _ in if let id = st.selection?.pieceID { st.duplicate(id) } } }.keyboardShortcut("d")
            Button("Move to the Other Floor") { act { st, _ in if let id = st.selection?.pieceID { st.moveToOtherFloor(id) } } }.keyboardShortcut("m", modifiers: [.command, .shift])
            Button("Remove") { act { st, _ in if let id = st.selection?.pieceID { st.remove(id) } } }.keyboardShortcut(.delete)
            Divider()
            Button("Rearrange") { model.scene?.rearrange() }.keyboardShortcut("r", modifiers: [.command, .shift])
            Button("Check the Layout…") { show(.fit) }.keyboardShortcut("k")
            Button("Furniture List…") { show(.pieces) }.keyboardShortcut("l", modifiers: [.command, .shift])
            Button("Shopping List…") { show(.shop) }
            Button("Move-in Day…") { show(.movein) }
            Button("Outlets & Wiring…") { show(.outlets) }
        }
        CommandGroup(before: .toolbar) {
            ForEach(Array(Views.all.prefix(9).enumerated()), id: \.offset) { i, v in
                Button(v.label) { model.scene?.applyView(v.id) }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
            }
            Divider()
            Button("Walk Through") { act { _, sc in sc.startWalk(sc.activeFloor) } }.keyboardShortcut("j")
            Button("Show or Hide the Loft") { act { _, sc in sc.setLoft(!sc.loftVisible) } }.keyboardShortcut("l")
            Button("Tape Measure") { act { _, sc in sc.setMeasuring(!sc.measuring) } }.keyboardShortcut("t", modifiers: [.command, .option])
            Button("Show or Hide Walking Paths") { act { _, sc in sc.setFitVisible(!sc.fitVisible) } }
            Button("Show or Hide Outlets") { act { _, sc in sc.setOutletsVisible(!sc.outletsVisible) } }
            Divider()
        }
        CommandGroup(replacing: .help) {
            Button("What's New in the Chalet") { show(.tips) }
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var store: PlannerStore?
    @Published var scene: SceneController?
    @Published var error: String?

    func start() async {
        guard store == nil else { return }
        do {
            let catalog = try Catalog.load()
            let store = PlannerStore(catalog: catalog)
            let scene = SceneController(store: store)
            self.store = store
            self.scene = scene
            await scene.load()
            if let e = scene.loadError { error = e }
            scene.applyLaunchOptions(ProcessInfo.processInfo.arguments)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct RootView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Group {
            if let store = model.store, let scene = model.scene {
                PlannerView(store: store, scene: scene, startupError: model.error)
            } else {
                LoadingView(error: model.error)
            }
        }
        .task { await model.start() }
        .onAppear { MacWindow.setUp() }
    }
}

/// The Mac window: opens large, can't be made too small for the controls, and has no title bar text.
enum MacWindow {
    static func setUp() {
        #if targetEnvironment(macCatalyst)
        for case let ws as UIWindowScene in UIApplication.shared.connectedScenes {
            ws.titlebar?.titleVisibility = .hidden
            ws.titlebar?.toolbar = nil
            // a large minimum first makes the first window open big (but inside the screen, above the Dock); then it can
            // be made smaller again
            let screen = ws.screen.bounds.size
            ws.sizeRestrictions?.minimumSize = CGSize(width: min(1360, screen.width - 120), height: min(860, screen.height - 190))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                ws.sizeRestrictions?.minimumSize = CGSize(width: 900, height: 620)
                ws.sizeRestrictions?.maximumSize = CGSize(width: 10000, height: 10000)
            }
        }
        #endif
    }
}

struct LoadingView: View {
    let error: String?
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.86, green: 0.91, blue: 0.94), Color(red: 0.96, green: 0.94, blue: 0.9)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "house.lodge.fill")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(Color(red: 0.55, green: 0.33, blue: 0.16))
                Text("The Chalet")
                    .font(.largeTitle.weight(.bold))
                if let error {
                    Text(error).font(.callout).foregroundStyle(.red).multilineTextAlignment(.center).padding(.horizontal, 30)
                } else {
                    ProgressView("Building your place…")
                }
            }
        }
    }
}
