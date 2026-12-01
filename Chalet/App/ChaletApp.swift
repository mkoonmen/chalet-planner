import SwiftUI

@main
struct ChaletApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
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
