import Foundation
import RealityKit
import Metal
import ARKit
import UIKit
import Combine
import simd

enum ARMode: String, Equatable {
    case off, fullSize, piece, dollhouse
}

/// A label or button the SwiftUI layer draws on top of the 3D view.
struct OverlayItem: Identifiable, Equatable {
    enum Kind: Equatable { case outlet, gap, measure, route, room }
    let id: String
    var kind: Kind
    var point: CGPoint
    var text: String = ""
    var sub: String = ""
    /// For room labels: the camera view to fly to when it's tapped.
    var action: String = ""
    var outletKind: OutletKind = .outlet
    var warn = false
    var selected = false
    var guess = false
}

@MainActor
private final class PieceNode {
    let wrap = Entity()
    let model: Entity
    let modelKey: String
    var outline: Entity?
    var outlineKey = ""
    var shadow: Entity?
    var shadowKey = ""
    /// Where the plan has it. The entity glides there over a few frames instead of jumping (see `glide`).
    var goal = SIMD3<Float>()
    var goalTurn = simd_quatf(angle: 0, axis: SIMD3(0, 1, 0))
    var settled = false
    /// How far it's picked up off the floor while it's being dragged (inches).
    var raised: Float = 0
    init(model: Entity, key: String) {
        self.model = model
        self.modelKey = key
        wrap.addChild(model)
    }
}

/// Owns the RealityKit view: the Chalet, the furniture, the camera, touches, the sun and AR.
@MainActor
/// The 3D view. It also takes the keyboard (on a Mac, or an iPad with a keyboard): see `SceneController.key`.
final class ChaletARView: ARView {
    var onKey: ((UIKey, Bool) -> Bool)?
    override var canBecomeFirstResponder: Bool { true }
    private func route(_ presses: Set<UIPress>, down: Bool) -> Set<UIPress> {
        presses.filter { p in
            guard let k = p.key, let f = onKey else { return true }
            return !f(k, down)
        }
    }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = route(presses, down: true)
        if !rest.isEmpty { super.pressesBegan(rest, with: event) }
    }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = route(presses, down: false)
        if !rest.isEmpty { super.pressesEnded(rest, with: event) }
    }
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = route(presses, down: false)
        if !rest.isEmpty { super.pressesCancelled(rest, with: event) }
    }
}

/// True when running as the Mac app (Mac Catalyst).
let onMac: Bool = {
    #if targetEnvironment(macCatalyst)
    return true
    #else
    return false
    #endif
}()

final class SceneController: NSObject, ObservableObject, UIGestureRecognizerDelegate, UIContextMenuInteractionDelegate {
    let arView: ChaletARView
    let store: PlannerStore
    private(set) var lib: MeshLibrary?

    // what SwiftUI shows
    @Published var loaded = false
    @Published var loadError: String?
    @Published var overlay: [OverlayItem] = []
    @Published var viewID = "outside"
    @Published var loftVisible = true
    /// Outlets and cords are hidden until asked for (the Outlets sheet, the More menu, or selecting something that
    /// plugs in, which shows just its own cord and outlet), so they don't cover the furniture.
    @Published var outletsVisible = UserDefaults.standard.bool(forKey: "outletsVisible")
    /// False while taking test screenshots, so pieces are where the plan has them the moment it changes.
    private var glides = true
    /// A finger is moving or turning a piece right now (it should keep up with the finger, not ease).
    private var handsOn = false
    /// The outlet the selected piece plugs into, shown even when outlets are hidden.
    private var focusOutlet: String? {
        guard let id = store.selection?.pieceID, let p = layout.piece(id), p.watts > 0 else { return store.selection?.outletID }
        return store.rules.cord(p, in: layout)?.outlet.id
    }
    @Published var measuring = false
    @Published var measureText = ""
    @Published var arMode: ARMode = .off
    @Published var arHint = ""
    @Published var arPlaced = false
    @Published var arWalls = false
    @Published var sunMinutes: Double = 14 * 60
    @Published var sunDate = Date()
    @Published var sunSummary = ""
    @Published var dragging = false
    @Published var snapped = false
    @Published var walking = false
    @Published var walkFloor: Floor = .main
    @Published var fitVisible = false
    @Published var fit = FitReport()
    /// Everything the check found, including what's been accepted (`fit` leaves those out).
    @Published var fitAll = FitReport()
    /// True while a one-tap fix is being worked out.
    @Published var fixing = false
    /// "Rearrange": working on a new layout, and what the last one did.
    @Published var rearranging = false
    @Published var rearrangeNote = ""
    /// Whether the last press changed the layout (so the banner offers Undo), and whether there's another arrangement to show.
    @Published var rearrangeApplied = false
    @Published var rearrangeMore = false

    /// Shows the next arrangement for the floor being looked at (one undo step). See Rearranger for how it's worked out.
    func rearrange(_ floor: Floor? = nil) {
        guard !rearranging else { return }
        let f = floor ?? activeFloor
        rearranging = true
        rearrangeNote = ""
        let before = layout, rules = store.rules
        let start = Date()
        let where_ = f == .loft ? "the loft" : "this floor"
        appLog.info("rearrange: start \(f.rawValue, privacy: .public) pieces \(before.pieces.count, privacy: .public)")
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = Rearranger.rearrange(before, floor: f, rules: rules)
            await MainActor.run {
                guard let self else { return }
                self.rearranging = false
                let secs = Date().timeIntervalSince(start)
                guard let result else {
                    appLog.info("rearrange: nothing else after \(secs, privacy: .public)s")
                    self.rearrangeApplied = false
                    self.rearrangeMore = false
                    self.rearrangeNote = Rearranger.movable(before, floor: f).count < 2
                        ? "There's nothing to rearrange on \(where_) yet."
                        : "This is the arrangement that fits \(where_). With these pieces there isn't another one that works."
                    return
                }
                // keep anything moved by hand while it was working; take the new spots for the rest
                var pieces = self.layout.pieces
                for i in pieces.indices {
                    guard let old = before.piece(pieces[i].id), old == pieces[i], let new = result.layout.piece(pieces[i].id) else { continue }
                    pieces[i] = new
                }
                // (a "no room for X" answer can leave everything where it was: then there's nothing to apply or undo)
                let changed = pieces != self.layout.pieces
                if changed { self.store.applyPieces(pieces) }
                self.rearrangeApplied = changed
                self.rearrangeMore = (result.choices ?? 1) > 1
                self.rearrangeNote = SceneController.rearrangeText(result)
                appLog.info("rearrange: \(result.design, privacy: .public), moved \(result.moved, privacy: .public), problems \(result.before, privacy: .public) to \(result.report.problems, privacy: .public), \(secs, privacy: .public)s")
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                self.sync()
                self.refreshFit()
            }
        }
    }

    /// "Sofa on the end wall, TV by the stairs · 3 fewer issues · 1 of 2"
    /// The banner after a rearrange: the arrangement's name on the first line, what it did on the second.
    static func rearrangeText(_ r: Rearranger.Result) -> String {
        var title = r.design.isEmpty ? "New layout" : r.design
        var parts: [String] = []
        // "(wall TV raised 14″)" on the end of the name reads better as a note
        if title.hasSuffix(")"), let open = title.range(of: " (", options: .backwards) {
            let note = String(title[open.upperBound...].dropLast())
            parts.append(note.prefix(1).uppercased() + note.dropFirst())
            title = String(title[..<open.lowerBound])
        }
        if !r.unplaced.isEmpty { parts.append("no room for \(r.unplaced.map { Rules.niceName($0) }.joined(separator: " or ")), so that's left where it was") }
        let p = r.report.problems, d = abs(p - r.before)
        if p == 0 { parts.append("no issues") }
        else if p < r.before { parts.append("\(d) fewer issue\(d == 1 ? "" : "s")") }
        else if p > r.before { parts.append("\(d) more issue\(d == 1 ? "" : "s") than before") }
        else { parts.append("same \(p) issue\(p == 1 ? "" : "s") as before") }
        if let n = r.choices { parts.append(n > 1 ? "\(r.index) of \(n)" : "the only arrangement that fits") }
        return title + "\n" + parts.joined(separator: " · ")
    }

    /// A sheet one sheet asks to open after it closes (the planner view picks it up).
    @Published var requestSheet: SheetKind?
    /// A file for the screen to offer to share or save (the Mac menu's export commands use this).
    @Published var requestShare: URL?
    /// What the last fix did (or why it couldn't), shown in the fit check.
    @Published var fixNote = ""
    @Published var fixMoved = false
    private var fixAfter: [Piece] = []
    /// Real scanned plants and trees (Model/real).
    private let real = RealModels()
    /// Issues a fix was already tried for and found no room, for the furniture as it stood then.
    @Published private var fixTried: Set<String> = []
    private var fixTriedFor: [Piece] = []

    /// Whether to offer "Fix it": the issue is a kind that can be fixed and hasn't just been tried without luck.
    func canFix(_ i: FitIssue) -> Bool {
        Fixer.canTry(i) && !(fixTried.contains(i.id) && layout.pieces == fixTriedFor)
    }
    /// Joystick input while walking: x = right, y = forward, each -1...1.
    var walkInput = SIMD2<Double>(0, 0)

    // scene graph (apartment inches inside `home`)
    private let world = AnchorEntity(world: .zero)
    private let home = Entity()
    private let shellMain = Entity(), shellLoft = Entity(), roof = Entity(), ext = Entity()
    private let mainLevel = Entity(), loftLevel = Entity()
    private let guides = Entity()
    private let siteBuild = Entity(), sitePivot = Entity()
    private var sky: EnvironmentResource?
    /// What the furniture is lit by indoors (Model/room-light.png): the sky image tints everything blue.
    private var roomLight: EnvironmentResource?
    private var outdoorView: Bool { viewID == "setting" || viewID == "patio" }
    private var lampLights: [String: PointLight] = [:]
    private var routeNodes: [ModelEntity] = []
    private var fitWork: DispatchWorkItem?
    private var viewBeforeWalk = "living"
    private let outletsRoot = Entity(), cordsRoot = Entity()
    private var ground: ModelEntity?
    private var arFloor: ModelEntity?
    private let sun = DirectionalLight()
    private let fill = DirectionalLight()
    private var lamps: [PointLight] = []
    private let camera = PerspectiveCamera()
    private let cameraAnchor = AnchorEntity(world: .zero)
    private var nodes: [String: PieceNode] = [:]
    private var outletNodes: [String: Entity] = [:]
    private var lastOutlets: [Outlet] = []
    private var cordNodes: [String: (ModelEntity, ModelEntity)] = [:]
    private var gapNodes: [ModelEntity] = []
    private var lineNodes: [ModelEntity] = []
    private var dragLines: [Rules.Guide] = []
    private var measureNodes: [ModelEntity] = []
    private var measurePoints: [SIMD3<Double>] = []
    private var measureFloor: Floor = .main
    private var updateSub: Cancellable?
    private var coaching: ARCoachingOverlayView?

    // camera
    private(set) var cam: CamState = Views.preset("outside").cam
    private var camFrom: CamState?
    private var camTo: CamState?
    private var camT: Double = 1
    private var roofOn = false

    // touches
    private enum DragKind { case none, piece, outlet, camera, model }
    private var dragKind: DragKind = .none
    private var dragOffset = SIMD2<Double>(0, 0)
    /// Chairs tucked under the table being dragged, with their offsets from it.
    private var dragFollowers: [(id: String, ox: Double, oz: Double)] = []
    private var dragFloorY: Double = 0
    private var lastPan = CGPoint.zero
    private var rotateStart: Double = 0
    private var pinchStart: Double = 0
    private var arRotateStart: Float = 0
    private var arScaleStart: Float = 1
    private var alignTaps: [SIMD3<Float>] = []
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    /// The dragged piece is up against something and being held out of it.
    private var dragHeld = false
    private let tick = UISelectionFeedbackGenerator()

    private static let unit: Float = 0.0254 // metres per inch

    init(store: PlannerStore) {
        self.store = store
        arView = ChaletARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        super.init()
        arView.environment.background = .color(MeshLibrary.linear([0.70, 0.79, 0.84]))
        arView.renderOptions.insert(.disableMotionBlur)
        arView.renderOptions.insert(.disableDepthOfField)
        arView.environment.lighting.intensityExponent = -0.25
        home.scale = SIMD3(repeating: SceneController.unit)
        world.addChild(home)
        [shellMain, roof, ext, shellLoft, mainLevel, loftLevel, guides, outletsRoot, cordsRoot, siteBuild, sitePivot].forEach { home.addChild($0) }
        loftLevel.position.y = Float(Plan.loftFloor)
        arView.scene.addAnchor(world)
        camera.camera.near = 0.05
        camera.camera.far = 400
        cameraAnchor.addChild(camera)
        arView.scene.addAnchor(cameraAnchor)
        world.addChild(sun)
        world.addChild(fill)
        fill.light.intensity = 420
        fill.light.color = UIColor(red: 0.85, green: 0.9, blue: 1, alpha: 1)
        fill.look(at: .zero, from: SIMD3(-3, 6, -4), relativeTo: nil)
        installGestures()
        // (No finishing pass here. The soft-shading pass in PostFX.swift runs through RealityKit's post-process callback,
        // and switching that callback on stops the app on a real iPhone: TestFlight crash report of Dec 8 2026,
        // iPhone18,1 on iOS 27.2, EXC_BREAKPOINT inside RealityKit under the setter, half a second after launch. It also
        // stops the app in the Simulator. Nothing in this app touches ARView.renderCallbacks any more. See README.)
        updateSub = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in
            let dt = e.deltaTime
            MainActor.assumeIsolated { self?.frame(dt) }
        }
    }

    // MARK: loading

    func load() async {
        do {
            let lib = try MeshLibrary(manifest: store.catalog.manifest)
            self.lib = lib
            let parts: [(String, Entity)] = [("shell_main", shellMain), ("roof", roof), ("ext", ext), ("shell_loft", shellLoft),
                                            ("decor_main", mainLevel), ("decor_loft", loftLevel)]
            for (name, parent) in parts {
                let e = lib.entity(name)
                e.name = name
                parent.addChild(e)
                addPlants(unit: name, to: e)
                await Task.yield()
            }
            // the real setting: neighbours, golf course, trees, parking lot, road
            siteBuild.addChild(lib.entity("site_build"))
            await Task.yield()
            let env = lib.entity("site_env")
            sitePivot.addChild(env)
            if let real, let trees = lib.manifest.trees { env.addChild(real.trees(trees)) }
            await Task.yield()
            if let url = Bundle.main.url(forResource: "sky", withExtension: "jpg", subdirectory: "Model"),
               let cg = UIImage(contentsOfFile: url.path)?.cgImage {
                sky = try? await EnvironmentResource(equirectangular: cg, withName: "sky")
            }
            if let url = Bundle.main.url(forResource: "room-light", withExtension: "jpg", subdirectory: "Model"),
               let cg = UIImage(contentsOfFile: url.path)?.cgImage {
                roomLight = try? await EnvironmentResource(equirectangular: cg, withName: "room-light")
            }
            applyEnvironment()
            applySiteOrientation()
            let af = ModelEntity(mesh: .generatePlane(width: 1600, depth: 1600), materials: [OcclusionMaterial(receivesDynamicLighting: true)])
            af.position = SIMD3(105, 0.2, 117)
            af.isEnabled = false
            mainLevel.addChild(af)
            arFloor = af
            for spot in [SIMD3<Float>(70, 80, 170), SIMD3<Float>(150, 80, 50), SIMD3<Float>(70, 80, 60)] {
                let p = PointLight()
                p.light.color = UIColor(red: 1, green: 0.82, blue: 0.6, alpha: 1)
                p.light.intensity = 0
                p.light.attenuationRadius = 4.5
                p.position = spot * SceneController.unit
                world.addChild(p)
                lamps.append(p)
            }
            sync(force: true)
            await Task.yield()
            applyView(viewID, animated: false)
            updateSun()
            refreshFit()
            loaded = true
        } catch {
            loadError = error.localizedDescription
        }
    }

    // MARK: keeping the 3D scene in step with the layout

    private var layout: Layout { store.current }

    /// Real scanned plants wherever a part has a small pot standing on it (the model only marks where, and how big).
    private func addPlants(unit: String, to parent: Entity) {
        guard let real, let marks = lib?.manifest.units[unit]?.pl, !marks.isEmpty else { return }
        Task { @MainActor in
            for (i, m) in marks.enumerated() where m.count >= 5 {
                guard let e = await real.plant(named: RealModels.small, height: Float(m[3]) * 1.5) else { continue }
                e.position = SIMD3(Float(m[0]), Float(m[1]), Float(m[2]))
                e.orientation = simd_quatf(angle: Float(i) * 2.1 + Float(m[0]) * 0.37, axis: SIMD3(0, 1, 0))
                parent.addChild(e)
            }
        }
    }

    func sync(force: Bool = false) {
        refreshVisibility()
        guard let lib else { return }
        let l = layout
        var seen = Set<String>()
        for p in l.pieces {
            seen.insert(p.id)
            var node = nodes[p.id]
            if node == nil || node!.modelKey != p.model {
                node?.wrap.removeFromParent()
                let n = PieceNode(model: lib.entity(p.model), key: p.model)
                n.wrap.name = "piece:" + p.id
                addPlants(unit: p.model, to: n.model)
                nodes[p.id] = n
                node = n
                // a real scanned plant in place of the built-in one, once it has loaded
                if let real, RealModels.plantFor[p.model] != nil {
                    let h = Float(store.rules.size(p).h), key = p.model
                    Task { @MainActor in
                        guard let e = await real.plant(for: key, height: h), n.modelKey == key else { return }
                        n.model.components.set(OpacityComponent(opacity: 0))
                        n.wrap.addChild(e)
                    }
                }
            }
            guard let n = node else { continue }
            let parent = p.floor == .loft ? loftLevel : mainLevel
            // (a piece that's new, or has just changed floors, appears in place; anything else glides to its new spot)
            if n.wrap.parent !== parent { parent.addChild(n.wrap); n.settled = false }
            n.goal = SIMD3(Float(p.x), Float(p.lift ?? 0), Float(p.z))
            n.goalTurn = simd_quatf(angle: Float(-p.rot * .pi / 180), axis: SIMD3(0, 1, 0))
            if !n.settled || !glides {
                n.wrap.position = n.goal + SIMD3(0, n.raised, 0)
                n.wrap.orientation = n.goalTurn
                n.settled = true
            }
            n.model.scale = SIMD3(Float(p.sx), Float(p.sy), Float(p.sz))
            n.wrap.isEnabled = arMode != .piece || store.selection == .piece(p.id)
            // a soft shadow on the floor under it, so it sits in the room instead of floating
            let wantsShadow = p.kind != "rug" && p.kind != "wall"
            let shadowKey = wantsShadow ? "\(p.sx),\(p.sz)" : "-"
            if n.shadowKey != shadowKey {
                n.shadow?.removeFromParent()
                n.shadow = nil
                n.shadowKey = shadowKey
                if wantsShadow, let inf = store.rules.info(p) {
                    let holder = Entity()
                    // a plant's footprint is its pot; the leaves shade a bit more floor than that
                    let k = p.kind == "plant" ? 1.6 : 1.0
                    for f in inf.fp {
                        guard let e = lib.shadowEntity(width: Float(f.w * p.sx * k), depth: Float(f.d * p.sz * k)) else { continue }
                        e.position = SIMD3(Float(f.cx * p.sx), 0.22, Float(f.cz * p.sz))
                        holder.addChild(e)
                    }
                    n.wrap.addChild(holder)
                    n.shadow = holder
                }
            }
        }
        for (id, n) in nodes where !seen.contains(id) {
            n.wrap.removeFromParent()
            nodes[id] = nil
        }
        updateLamps(l)
        if force || l.outlets != lastOutlets { rebuildOutlets(l) }
        updateCords(l)
        updateSelection(l)
    }

    private func level(_ f: Floor) -> Entity { f == .loft ? loftLevel : mainLevel }
    private func floorY(_ f: Floor) -> Double { f == .loft ? Plan.loftFloor : 0 }

    private func unlit(_ c: UIColor) -> UnlitMaterial { UnlitMaterial(color: c) }

    private func bar(_ c: UIColor) -> ModelEntity {
        ModelEntity(mesh: .generateBox(size: 1), materials: [unlit(c)])
    }

    /// Stretches a unit box between two points (apartment inches, level space).
    private func place(_ e: Entity, from a: SIMD3<Double>, to b: SIMD3<Double>, thick: Float) {
        let d = b - a, len = Float(max(0.01, simd_length(d)))
        e.position = SIMD3(Float((a.x + b.x) / 2), Float((a.y + b.y) / 2), Float((a.z + b.z) / 2))
        let dir = simd_normalize(SIMD3(Float(d.x), Float(d.y), Float(d.z)))
        e.orientation = simd_quatf(from: SIMD3(1, 0, 0), to: dir)
        e.scale = SIMD3(len, thick, thick)
    }

    private func rebuildOutlets(_ l: Layout) {
        lastOutlets = l.outlets
        outletNodes.values.forEach { $0.removeFromParent() }
        outletNodes = [:]
        let plateColor = MeshLibrary.linear([0.9, 0.9, 0.88]), slot = MeshLibrary.linear([0.03, 0.03, 0.035])
        let plateMat = SimpleMaterial(color: plateColor, roughness: 0.4, isMetallic: false)
        let slotMat = SimpleMaterial(color: slot, roughness: 0.6, isMetallic: false)
        let redMat = SimpleMaterial(color: .systemRed, roughness: 0.6, isMetallic: false)
        for o in l.outlets {
            let g = Entity()
            g.position = SIMD3(Float(o.x + o.nx * 0.25), Float(o.h), Float(o.z + o.nz * 0.25))
            g.orientation = simd_quatf(angle: Float(atan2(o.nx, o.nz)), axis: SIMD3(0, 1, 0))
            let plate = ModelEntity(mesh: .generateBox(width: 2.9, height: 4.6, depth: 0.35), materials: [plateMat])
            g.addChild(plate)
            if o.kind.powered {
                for y in [1.15, -1.15] {
                    for x in [-0.28, 0.28] {
                        let s = ModelEntity(mesh: .generateBox(width: 0.18, height: 0.55, depth: 0.1), materials: [slotMat])
                        s.position = SIMD3(Float(x), Float(y + 0.15), 0.2)
                        g.addChild(s)
                    }
                }
                if o.kind == .gfci {
                    let b = ModelEntity(mesh: .generateBox(width: 0.5, height: 0.35, depth: 0.12), materials: [redMat])
                    b.position = SIMD3(-0.4, 0, 0.22)
                    g.addChild(b)
                }
            } else if o.kind == .sw {
                let t = ModelEntity(mesh: .generateBox(width: 0.35, height: 0.9, depth: 0.5), materials: [plateMat])
                t.position = SIMD3(0, 0.2, 0.3)
                g.addChild(t)
            } else {
                let j = ModelEntity(mesh: .generateBox(width: 0.8, height: 0.6, depth: 0.12), materials: [slotMat])
                j.position = SIMD3(0, 0, 0.22)
                g.addChild(j)
            }
            g.isEnabled = outletsVisible && arMode == .off
            level(o.floor).addChild(g)
            outletNodes[o.id] = g
        }
    }

    private func updateCords(_ l: Layout) {
        var seen = Set<String>()
        for p in l.pieces where p.watts > 0 {
            guard let c = store.rules.cord(p, in: l) else { continue }
            seen.insert(p.id)
            let long = c.length > Plan.cordLength
            let color: UIColor = long ? .systemRed : UIColor(red: 0.17, green: 0.47, blue: 0.72, alpha: 1)
            var pair = cordNodes[p.id]
            if pair == nil {
                pair = (bar(color), bar(color))
                cordsRoot.addChild(pair!.0)
                cordsRoot.addChild(pair!.1)
                cordNodes[p.id] = pair
            }
            guard let made = pair else { continue }
            let (flat, rise) = made
            let y = floorY(p.floor) + 0.6, o = c.outlet
            let ex = o.x + o.nx * 1.2, ez = o.z + o.nz * 1.2
            place(flat, from: SIMD3(c.from.0, y, c.from.1), to: SIMD3(ex, y, ez), thick: 0.5)
            place(rise, from: SIMD3(ex, y, ez), to: SIMD3(ex, floorY(p.floor) + o.h - 1.5, ez), thick: 0.5)
            flat.model?.materials = [unlit(color)]
            rise.model?.materials = [unlit(color)]
            let show = (outletsVisible || store.selection == .piece(p.id)) && (p.floor == .main || loftVisible) && arMode == .off
            flat.isEnabled = show
            rise.isEnabled = show
        }
        for (id, pair) in cordNodes where !seen.contains(id) {
            pair.0.removeFromParent()
            pair.1.removeFromParent()
            cordNodes[id] = nil
        }
    }

    /// Orange outline under the selected piece (red when it bumps something) and clear-space lines.
    private func updateSelection(_ l: Layout) {
        for (id, n) in nodes where store.selection != .piece(id) {
            n.outline?.isEnabled = false
        }
        guard let id = store.selection?.pieceID, let p = l.piece(id), let n = nodes[id], let inf = store.rules.info(p) else {
            gapNodes.forEach { $0.isEnabled = false }
            return
        }
        let bad = !store.rules.clashes(p, in: l).isEmpty
        let color: UIColor = bad ? .systemRed : UIColor(red: 0.95, green: 0.45, blue: 0.1, alpha: 1)
        let key = "\(p.sx),\(p.sz),\(bad)"
        if n.outline == nil || n.outlineKey != key {
            n.outline?.removeFromParent()
            let o = Entity()
            // a wire box around the piece, like a selection frame
            let top = max(2, inf.maxY * p.sy) + 0.6
            for f in inf.fp {
                let r = Rect(x0: f.x0 * p.sx, z0: f.z0 * p.sz, x1: f.x1 * p.sx, z1: f.z1 * p.sz)
                let c = [SIMD2(r.x0, r.z0), SIMD2(r.x1, r.z0), SIMD2(r.x1, r.z1), SIMD2(r.x0, r.z1)]
                for k in 0..<4 {
                    let a = c[k], b = c[(k + 1) % 4]
                    for y in [0.4, top] {
                        let e = bar(color)
                        place(e, from: SIMD3(a.x, y, a.y), to: SIMD3(b.x, y, b.y), thick: y < 1 ? 1.1 : 0.7)
                        o.addChild(e)
                    }
                    let v = bar(color)
                    place(v, from: SIMD3(a.x, 0.4, a.y), to: SIMD3(a.x, top, a.y), thick: 0.6)
                    o.addChild(v)
                }
            }
            n.wrap.addChild(o)
            n.outline = o
            n.outlineKey = key
        }
        n.outline?.isEnabled = true
        // clear-space lines
        while gapNodes.count < 4 {
            let e = bar(UIColor(red: 0.2, green: 0.55, blue: 0.85, alpha: 1))
            guides.addChild(e)
            gapNodes.append(e)
        }
        let gaps = store.rules.clearances(p, in: l), y = floorY(p.floor) + 0.5
        for (i, g) in gaps.enumerated() {
            let e = gapNodes[i]
            let show = g.dist > 0.6 && g.dist < 160 && p.kind != "wall" && arMode == .off
            e.isEnabled = show
            if show {
                place(e, from: SIMD3(g.from.0, y, g.from.1), to: SIMD3(g.to.0, y, g.to.1), thick: 0.5)
                let tight = g.dist < 18
                e.model?.materials = [unlit(tight ? UIColor(red: 0.85, green: 0.5, blue: 0.1, alpha: 1) : UIColor(red: 0.2, green: 0.55, blue: 0.85, alpha: 1))]
            }
        }
    }

    // MARK: views, floors, roof

    func applyView(_ id: String, animated: Bool = true) {
        if walking { walking = false; walkInput = .zero }
        let v = Views.preset(id)
        let wasOutdoor = outdoorView
        viewID = id
        if outdoorView != wasOutdoor, arMode == .off, let sky {
            arView.environment.lighting.resource = outdoorView ? sky : (roomLight ?? sky)
            updateSun()   // (the level for the room light and the sky differ)
        }
        if let lv = v.loft { setLoft(lv) } else if !loftVisible { setLoft(true) }
        roofOn = v.roof
        refreshVisibility()
        go(v.cam, animated: animated)
    }

    func setLoft(_ on: Bool) {
        loftVisible = on
        refreshVisibility()
        sync()
    }

    func setOutletsVisible(_ on: Bool) {
        outletsVisible = on
        UserDefaults.standard.set(on, forKey: "outletsVisible")
        refreshVisibility()
        sync()
    }

    private func refreshVisibility() {
        let inAR = arMode != .off
        shellLoft.isEnabled = loftVisible && (!inAR || arMode == .dollhouse || arWalls)
        loftLevel.isEnabled = loftVisible
        shellMain.isEnabled = !inAR || arMode == .dollhouse || arWalls
        roof.isEnabled = roofOn && !inAR
        ext.isEnabled = viewID == "patio" && !inAR
        ground?.isEnabled = !inAR
        siteBuild.isEnabled = !inAR
        sitePivot.isEnabled = !inAR
        arFloor?.isEnabled = inAR && arMode != .dollhouse
        outletsRoot.isEnabled = true
        let focus = focusOutlet
        for (id, e) in outletNodes { e.isEnabled = (outletsVisible || id == focus) && !inAR }
        if let decor = mainLevel.children.first(where: { $0.name == "decor_main" }) { decor.isEnabled = arMode != .piece }
        if let decor = loftLevel.children.first(where: { $0.name == "decor_loft" }) { decor.isEnabled = arMode != .piece }
        if inAR && arWalls && arMode == .fullSize {
            shellMain.components.set(OpacityComponent(opacity: 0.3))
            shellLoft.components.set(OpacityComponent(opacity: 0.3))
        } else {
            shellMain.components.remove(OpacityComponent.self)
            shellLoft.components.remove(OpacityComponent.self)
        }
    }

    func go(_ c: CamState, animated: Bool) {
        if animated {
            camFrom = cam
            camTo = c
            camT = 0
        } else {
            cam = c
            camTo = nil
            applyCamera()
        }
    }

    private func applyCamera() {
        guard arMode == .off else { return }
        let eye = cam.eyePoint, look = cam.lookPoint, u = Double(SceneController.unit)
        let e = SIMD3(Float(eye.x * u), Float(eye.y * u), Float(eye.z * u))
        let t = SIMD3(Float(look.x * u), Float(look.y * u), Float(look.z * u))
        camera.look(at: t, from: e, relativeTo: nil)
        camera.camera.fieldOfViewInDegrees = Float(SceneController.verticalFOV(cam.fov, size: arView.bounds.size))
        let far = Float(cam.lookAround ? 12 : cam.dist * u + 12)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: max(14, far), depthBias: 1.2)
    }

    /// The views were framed for a phone held upright. In a wide window (the Mac) the same vertical angle would take in a
    /// very wide slice of the room and stretch the edges, so the angle narrows with the window's width.
    nonisolated static func verticalFOV(_ fov: Double, size: CGSize) -> Double {
        guard size.height > 1, size.width > size.height else { return fov }
        let aspect = Double(size.width / size.height)
        return 2 * atan(tan(fov * .pi / 360) / aspect.squareRoot()) * 180 / .pi
    }

    /// For the Mac screenshot run: what the camera is doing, every two seconds, on standard error.
    private func logCamera() {
        let t = camera.transformMatrix(relativeTo: nil).columns.3
        FileHandle.standardError.write(Data("camera at \(t.x) \(t.y) \(t.z) fov \(camera.camera.fieldOfViewInDegrees) view \(arView.bounds.size) plan \(cam.plan) pitch \(cam.pitch) dist \(cam.dist) moving \(camTo != nil)\n".utf8))
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.logCamera() }
    }

    // MARK: per-frame work

    /// Moves every piece a step toward where the plan has it, so a snap, an undo, Rearrange or a fix reads as the
    /// furniture sliding there. The piece under the finger keeps up almost instantly; everything else takes about a
    /// quarter of a second. A piece being dragged is also picked up a little, with its shadow left on the floor.
    private func glide(_ dt: TimeInterval) {
        let held: Set<String> = dragging && dragKind == .piece ? Set([store.selection?.pieceID].compactMap { $0 } + dragFollowers.map(\.id)) : []
        let step = Float(min(dt, 0.05))
        let quick = 1 - exp(-step / 0.035), easy = 1 - exp(-step / 0.11)
        for (id, n) in nodes {
            let up: Float = held.contains(id) ? 1.8 : 0
            if abs(n.raised - up) > 0.01 { n.raised += (up - n.raised) * (1 - exp(-step / 0.07)) } else { n.raised = up }
            let k = handsOn ? quick : easy
            let want = n.goal + SIMD3(0, n.raised, 0)
            let off = want - n.wrap.position
            if simd_length_squared(off) > 0.0004 { n.wrap.position += off * k } else if off != .zero { n.wrap.position = want }
            let d = abs(simd_dot(n.wrap.orientation.vector, n.goalTurn.vector))
            if d < 0.999999 { n.wrap.orientation = simd_slerp(n.wrap.orientation, n.goalTurn, k) } else { n.wrap.orientation = n.goalTurn }
            // the shadow stays down on the floor and spreads a touch as the piece comes up
            if let sh = n.shadow, sh.position.y != -n.raised {
                sh.position.y = -n.raised
                sh.scale = SIMD3(repeating: 1 + n.raised * 0.02)
            }
        }
    }

    private func frame(_ dt: TimeInterval) {
        glide(dt)
        if walking && simd_length(walkInput) > 0.05 && arMode == .off {
            camTo = nil
            let speed = 50.0 * min(dt, 0.05)
            let f = SIMD2(-sin(cam.yaw), -cos(cam.yaw)), r = SIMD2(cos(cam.yaw), -sin(cam.yaw))
            let mv = (f * walkInput.y + r * walkInput.x) * speed
            var e = cam.eye
            if walkable(e.x + mv.x, e.z, walkFloor) { e.x += mv.x }
            if walkable(e.x, e.z + mv.y, walkFloor) { e.z += mv.y }
            cam.eye = e
            applyCamera()
        }
        if let from = camFrom, let to = camTo {
            camT = min(1, camT + dt / 0.55)
            cam = from.mix(to, camT)
            applyCamera()
            if camT >= 1 { cam = to; camFrom = nil; camTo = nil; applyCamera() }
        }
        refreshOverlay()
    }

    private func refreshOverlay() {
        guard loaded else { return }
        var items: [OverlayItem] = []
        let l = layout
        let focus = focusOutlet
        if (outletsVisible || focus != nil) && arMode == .off && (cam.plan || cam.lookAround || store.selection?.outletID != nil) {
            let loads = store.rules.loads(l)
            for o in l.outlets where (o.floor == .main || loftVisible) && (outletsVisible || o.id == focus) {
                let p = SIMD3(o.x + o.nx * 4, floorY(o.floor) + o.h + 7, o.z + o.nz * 4)
                guard let s = screen(p) else { continue }
                items.append(OverlayItem(id: "o:" + o.id, kind: .outlet, point: s, outletKind: o.kind,
                                         warn: (loads[o.id]?.watts ?? 0) > Plan.circuitLimit,
                                         selected: store.selection == .outlet(o.id), guess: o.guess))
            }
        }
        if let id = store.selection?.pieceID, let p = l.piece(id), p.kind != "wall" {
            let y = floorY(p.floor) + 1
            for g in store.rules.clearances(p, in: l) where g.dist > 0.6 && g.dist < 160 {
                let mid = SIMD3((g.from.0 + g.to.0) / 2, y, (g.from.1 + g.to.1) / 2)
                if let s = screen(mid) { items.append(OverlayItem(id: "g:\(g.dir)", kind: .gap, point: s, text: feetInches(g.dist), warn: g.dist < 18)) }
            }
        }
        if fitVisible && arMode == .off {
            for r in fit.routes where r.route.floor == .main || loftVisible {
                guard let pin = r.pinch else { continue }
                let y = floorY(r.route.floor) + 3
                if let s = screen(SIMD3(pin.x, y, pin.y)) {
                    items.append(OverlayItem(id: "r:" + r.id, kind: .route, point: s, text: r.width >= 59 ? "5′+" : feetInches(r.width),
                                             warn: r.width < Places.tight, selected: r.width < Places.blocked))
                }
            }
        }
        if cam.plan && arMode == .off && store.selection == nil && !fitVisible && !measuring && !dragging {
            let f: Floor = loftVisible ? .loft : .main
            for (i, room) in Plan.rooms(f).enumerated() {
                if let s = screen(SIMD3(room.x, floorY(f) + 1, room.z)) {
                    var sub = room.size
                    if let open = fit.openFloor[room.key], room.key != "closet", room.key != "loft closet" {
                        sub += " · \(Int((open * 100).rounded()))% clear"
                    }
                    items.append(OverlayItem(id: "room:\(f.rawValue):\(i)", kind: .room, point: s, text: room.name, sub: sub, action: room.view ?? ""))
                }
            }
        }
        if measurePoints.count == 2 {
            let a = measurePoints[0], b = measurePoints[1]
            if let s = screen((a + b) / 2 + SIMD3(0, 2, 0)) {
                items.append(OverlayItem(id: "m", kind: .measure, point: s, text: feetInches(simd_length(b - a))))
            }
        }
        if items.count != overlay.count || zip(items, overlay).contains(where: { pair in
            let (a, b) = pair
            return a.id != b.id || a.text != b.text || a.warn != b.warn || a.selected != b.selected || abs(a.point.x - b.point.x) > 0.5 || abs(a.point.y - b.point.y) > 0.5
        }) {
            overlay = items
        }
    }

    // MARK: projection and rays (apartment inches)

    private func screen(_ p: SIMD3<Double>) -> CGPoint? {
        let w = home.convert(position: SIMD3(Float(p.x), Float(p.y), Float(p.z)), to: nil)
        let size = arView.bounds.size
        guard size.width > 0, size.height > 0 else { return nil }
        if arMode != .off {
            let c = arView.cameraTransform.matrix.inverse * SIMD4(w, 1)
            guard c.z < -0.02 else { return nil }
            return arView.project(w)
        }
        let c = camera.transformMatrix(relativeTo: nil).inverse * SIMD4(w, 1)
        guard c.z < -0.01 else { return nil }
        let tanH = tan(Float(cam.fov) * .pi / 360), aspect = Float(size.width / size.height)
        let nx = (c.x / -c.z) / (tanH * aspect), ny = (c.y / -c.z) / tanH
        guard abs(nx) < 1.3, abs(ny) < 1.3 else { return nil }
        return CGPoint(x: CGFloat((nx + 1) / 2) * size.width, y: CGFloat((1 - ny) / 2) * size.height)
    }

    private func worldRay(_ pt: CGPoint) -> (SIMD3<Float>, SIMD3<Float>)? {
        if arMode != .off {
            guard let r = arView.ray(through: pt) else { return nil }
            return (r.origin, r.direction)
        }
        let size = arView.bounds.size
        guard size.width > 0, size.height > 0 else { return nil }
        let tanH = tan(Float(cam.fov) * .pi / 360), aspect = Float(size.width / size.height)
        let nx = Float(pt.x / size.width) * 2 - 1, ny = 1 - Float(pt.y / size.height) * 2
        let m = camera.transformMatrix(relativeTo: nil)
        let d4 = m * SIMD4(nx * tanH * aspect, ny * tanH, -1, 0)
        return (SIMD3(m.columns.3.x, m.columns.3.y, m.columns.3.z), simd_normalize(SIMD3(d4.x, d4.y, d4.z)))
    }

    private func homeRay(_ pt: CGPoint) -> (SIMD3<Double>, SIMD3<Double>)? {
        guard let (o, d) = worldRay(pt) else { return nil }
        let ho = home.convert(position: o, from: nil), hd = home.convert(direction: d, from: nil)
        return (SIMD3(Double(ho.x), Double(ho.y), Double(ho.z)), SIMD3(Double(hd.x), Double(hd.y), Double(hd.z)))
    }

    private func floorHit(_ pt: CGPoint, y: Double) -> SIMD2<Double>? {
        guard let (o, d) = homeRay(pt), abs(d.y) > 1e-7 else { return nil }
        let t = (y - o.y) / d.y
        guard t > 0 else { return nil }
        let p = o + d * t
        return SIMD2(p.x, p.z)
    }

    /// The piece under a screen point, using each piece's box.
    private func pickPiece(_ pt: CGPoint) -> String? {
        guard let (o, d) = homeRay(pt) else { return nil }
        var best: (Double, String)?
        for p in layout.pieces {
            if p.floor == .loft && !loftVisible { continue }
            if arMode == .piece && store.selection != .piece(p.id) { continue }
            guard let inf = store.rules.info(p) else { continue }
            let a = p.rot * .pi / 180, c = cos(a), s = sin(a)
            let base = SIMD3(p.x, floorY(p.floor), p.z)
            func local(_ v: SIMD3<Double>) -> SIMD3<Double> { SIMD3(v.x * c + v.z * s, v.y, -v.x * s + v.z * c) }
            let lo = local(o - base), ld = local(d)
            let so = SIMD3(lo.x / p.sx, lo.y / p.sy, lo.z / p.sz), sd = SIMD3(ld.x / p.sx, ld.y / p.sy, ld.z / p.sz)
            let mn = SIMD3(inf.minX, max(0, inf.minY), inf.minZ), mx = SIMD3(inf.maxX, max(inf.maxY, 2), inf.maxZ)
            var t0 = -Double.infinity, t1 = Double.infinity, ok = true
            for k in 0..<3 {
                if abs(sd[k]) < 1e-9 {
                    if so[k] < mn[k] || so[k] > mx[k] { ok = false }
                } else {
                    var ta = (mn[k] - so[k]) / sd[k], tb = (mx[k] - so[k]) / sd[k]
                    if ta > tb { swap(&ta, &tb) }
                    t0 = max(t0, ta)
                    t1 = min(t1, tb)
                }
            }
            if ok && t1 >= max(t0, 0) {
                let t = max(t0, 0)
                // a rug sits under everything else
                let score = p.kind == "rug" ? t + 10_000 : t
                if best == nil || score < best!.0 { best = (score, p.id) }
            }
        }
        return best?.1
    }

    // MARK: touches

    private func installGestures() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(onTap(_:)))
        let pan1 = UIPanGestureRecognizer(target: self, action: #selector(onPan(_:)))
        pan1.maximumNumberOfTouches = 1
        let pan2 = UIPanGestureRecognizer(target: self, action: #selector(onPan2(_:)))
        pan2.minimumNumberOfTouches = 2
        pan2.maximumNumberOfTouches = 2
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(onPinch(_:)))
        let rot = UIRotationGestureRecognizer(target: self, action: #selector(onRotate(_:)))
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(onHold(_:)))
        hold.minimumPressDuration = 0.32
        var all: [UIGestureRecognizer] = [tap, pan1, pan2, pinch, rot, hold]
        // Mouse and trackpad: a scroll wheel zooms; two fingers on a trackpad look around (with Shift, slide the view).
        let wheel = UIPanGestureRecognizer(target: self, action: #selector(onWheel(_:)))
        wheel.allowedScrollTypesMask = .discrete
        wheel.maximumNumberOfTouches = 0
        let swipe = UIPanGestureRecognizer(target: self, action: #selector(onSwipe(_:)))
        swipe.allowedScrollTypesMask = .continuous
        swipe.maximumNumberOfTouches = 0
        all += [wheel, swipe]
        for g in all {
            g.delegate = self
            arView.addGestureRecognizer(g)
        }
        #if targetEnvironment(macCatalyst)
        // right-click on a piece: its menu
        arView.addInteraction(UIContextMenuInteraction(delegate: self))
        #endif
        arView.onKey = { [weak self] k, down in self?.key(k, down: down) ?? false }
    }

    private func isScroll(_ g: UIGestureRecognizer) -> Bool {
        (g as? UIPanGestureRecognizer).map { $0.maximumNumberOfTouches == 0 } ?? false
    }

    @objc private func onWheel(_ g: UIPanGestureRecognizer) {
        guard arMode == .off else { return }
        let t = g.translation(in: arView)
        g.setTranslation(.zero, in: arView)
        camTo = nil
        let k = exp(-Double(t.y) * 0.006)
        if cam.lookAround { cam.fov = max(35, min(110, cam.fov * k)) } else { cam.dist = max(40, min(2200, cam.dist * k)) }
        applyCamera()
    }

    @objc private func onSwipe(_ g: UIPanGestureRecognizer) {
        guard arMode == .off else { return }
        let t = g.translation(in: arView)
        g.setTranslation(.zero, in: arView)
        if g.state == .began { camTo = nil }
        let dx = Double(t.x), dy = Double(t.y)
        if g.modifierFlags.contains(.shift) && !cam.lookAround { panTarget(dx: dx, dy: dy); applyCamera() } else { cameraDrag(dx: dx, dy: dy) }
    }

    // MARK: right-click menu (Mac)

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        guard arMode == .off, !walking, !measuring, let id = pickPiece(location), let p = layout.piece(id) else { return nil }
        store.selection = .piece(id)
        sync()
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            let other = p.floor == .main ? "Move to the loft" : "Move to the main floor"
            return UIMenu(title: p.name, children: [
                UIAction(title: "Turn 90°", image: UIImage(systemName: "rotate.right")) { _ in self.turnSelected(90) },
                UIAction(title: "Turn the other way", image: UIImage(systemName: "rotate.left")) { _ in self.turnSelected(-90) },
                UIAction(title: "Duplicate", image: UIImage(systemName: "plus.square.on.square")) { _ in self.store.duplicate(id); self.sync() },
                UIAction(title: other, image: UIImage(systemName: "arrow.up.arrow.down")) { _ in self.store.moveToOtherFloor(id); self.sync() },
                UIMenu(options: .displayInline, children: [
                    UIAction(title: "Remove", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in self.store.remove(id); self.sync() }
                ])
            ])
        }
    }

    // MARK: keyboard

    private var keysDown = Set<UIKeyboardHIDUsage>()

    /// Turns the selected piece (and the chairs tucked under it, for a table).
    func turnSelected(_ deg: Double) {
        guard let id = store.selection?.pieceID else { return }
        store.rotateGroup(id, by: deg)
        sync()
    }

    /// Moves the selected piece one step in the direction an arrow key points on screen (snapped to the room's walls).
    func nudgeSelected(right: Double, up: Double, step: Double) {
        guard let id = store.selection?.pieceID else { return }
        let r = SIMD2(cos(cam.yaw), -sin(cam.yaw)), u = SIMD2(-sin(cam.yaw), -cos(cam.yaw))
        var d = r * right + u * up
        if abs(d.x) >= abs(d.y) { d = SIMD2(d.x > 0 ? 1 : -1, 0) } else { d = SIMD2(0, d.y > 0 ? 1 : -1) }
        store.moveGroup(id, dx: d.x * step, dz: d.y * step)
        sync()
    }

    /// Keys in the 3D view. Returns true when the key was used. (Command-key shortcuts are the menu bar's.)
    func key(_ k: UIKey, down: Bool) -> Bool {
        let c = k.keyCode
        let move: Set<UIKeyboardHIDUsage> = [.keyboardW, .keyboardA, .keyboardS, .keyboardD, .keyboardUpArrow, .keyboardDownArrow, .keyboardLeftArrow, .keyboardRightArrow]
        if down { keysDown.insert(c) } else { keysDown.remove(c) }
        if walking {
            func on(_ a: UIKeyboardHIDUsage, _ b: UIKeyboardHIDUsage) -> Double { keysDown.contains(a) || keysDown.contains(b) ? 1 : 0 }
            let run = k.modifierFlags.contains(.shift) ? 1.0 : 0.6
            walkInput = SIMD2(on(.keyboardD, .keyboardRightArrow) - on(.keyboardA, .keyboardLeftArrow),
                              on(.keyboardW, .keyboardUpArrow) - on(.keyboardS, .keyboardDownArrow)) * run
            if down && c == .keyboardEscape { stopWalk(); return true }
            return move.contains(c)
        }
        guard down, arMode == .off, !k.modifierFlags.contains(.command) else { return false }
        let shift = k.modifierFlags.contains(.shift), sel = store.selection?.pieceID
        switch c {
        case .keyboardEscape:
            if measuring { setMeasuring(false) } else if store.selection != nil { store.selection = nil; sync() } else { return false }
            return true
        case .keyboardDeleteOrBackspace, .keyboardDeleteForward:
            guard let sel else { return false }
            store.remove(sel); sync(); return true
        case .keyboardR:
            guard sel != nil else { return false }
            turnSelected(k.modifierFlags.contains(.alternate) ? (shift ? -15 : 15) : (shift ? -90 : 90)); return true
        case .keyboardLeftArrow, .keyboardRightArrow, .keyboardUpArrow, .keyboardDownArrow:
            let x: Double = c == .keyboardLeftArrow ? -1 : (c == .keyboardRightArrow ? 1 : 0)
            let y: Double = c == .keyboardUpArrow ? 1 : (c == .keyboardDownArrow ? -1 : 0)
            if sel != nil { nudgeSelected(right: x, up: y, step: shift ? 6 : 1) } else { camTo = nil; cameraDrag(dx: -x * 45, dy: y * 45) }
            return true
        case .keyboardEqualSign, .keyboardHyphen, .keypadPlus, .keypadHyphen:
            camTo = nil
            let f: Double = (c == .keyboardEqualSign || c == .keypadPlus) ? 0.85 : 1 / 0.85
            if cam.lookAround { cam.fov = max(35, min(110, cam.fov * f)) } else { cam.dist = max(40, min(2200, cam.dist * f)) }
            applyCamera(); return true
        default:
            return false
        }
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        if isScroll(g) || isScroll(other) { return true }
        let a = g is UIPinchGestureRecognizer || g is UIRotationGestureRecognizer || (g as? UIPanGestureRecognizer)?.minimumNumberOfTouches == 2
        let b = other is UIPinchGestureRecognizer || other is UIRotationGestureRecognizer || (other as? UIPanGestureRecognizer)?.minimumNumberOfTouches == 2
        return a && b
    }

    @objc private func onTap(_ g: UITapGestureRecognizer) {
        arView.becomeFirstResponder()
        let pt = g.location(in: arView)
        if arMode != .off && !arPlaced { arPlace(at: pt); return }
        if measuring { addMeasurePoint(pt); return }
        if let id = pickPiece(pt) {
            store.selection = .piece(id)
            tick.selectionChanged()
        } else if store.selection != nil {
            store.selection = nil
        }
        sync()
    }

    @objc private func onHold(_ g: UILongPressGestureRecognizer) {
        let pt = g.location(in: arView)
        switch g.state {
        case .began:
            guard !measuring, arPlaced || arMode == .off, let id = pickPiece(pt) else { return }
            store.selection = .piece(id)
            light.impactOccurred()
            beginPieceDrag(id, at: pt)
        case .changed:
            if dragKind == .piece { continuePieceDrag(pt) }
        default:
            if dragKind == .piece { endDrag() }
        }
    }

    @objc private func onPan(_ g: UIPanGestureRecognizer) {
        let pt = g.location(in: arView)
        switch g.state {
        case .began:
            arView.becomeFirstResponder()
            lastPan = g.translation(in: arView)
            // with a mouse, any piece can be dragged straight away (no need to click it first)
            if onMac, !measuring, !walking, arMode == .off, let id = pickPiece(pt) {
                if store.selection?.pieceID != id { store.selection = .piece(id); tick.selectionChanged() }
                beginPieceDrag(id, at: pt)
            } else if let sel = store.selection?.pieceID, !measuring, pickPiece(pt) == sel {
                beginPieceDrag(sel, at: pt)
            } else if arMode != .off {
                dragKind = arPlaced && (arMode == .piece || arMode == .dollhouse) ? .model : .none
            } else {
                dragKind = .camera
            }
        case .changed:
            let t = g.translation(in: arView)
            let dx = Double(t.x - lastPan.x), dy = Double(t.y - lastPan.y)
            lastPan = t
            switch dragKind {
            case .piece: continuePieceDrag(pt)
            case .camera: cameraDrag(dx: dx, dy: dy)
            case .model: arMoveModel(to: pt)
            default: break
            }
        default:
            if dragKind == .piece { endDrag() } else { dragKind = .none }
        }
    }

    @objc private func onPan2(_ g: UIPanGestureRecognizer) {
        guard arMode == .off, !walking else { return }
        let t = g.translation(in: arView)
        if g.state == .began { lastPan = t; camTo = nil; return }
        let dx = Double(t.x - lastPan.x), dy = Double(t.y - lastPan.y)
        lastPan = t
        if cam.lookAround {
            let f = SIMD3(-sin(cam.yaw), 0, -cos(cam.yaw)), r = SIMD3(cos(cam.yaw), 0, -sin(cam.yaw))
            cam.eye += f * (dy * 0.25) - r * (dx * 0.25)
        } else {
            panTarget(dx: dx, dy: dy)
        }
        applyCamera()
    }

    @objc private func onPinch(_ g: UIPinchGestureRecognizer) {
        if arMode == .dollhouse && arPlaced {
            if g.state == .began { arScaleStart = home.scale.x }
            let s = max(SceneController.unit / 80, min(SceneController.unit / 4, arScaleStart * Float(g.scale)))
            home.scale = SIMD3(repeating: s)
            return
        }
        guard arMode == .off else { return }
        if g.state == .began { camTo = nil; pinchStart = cam.lookAround ? cam.fov : cam.dist }
        if cam.lookAround {
            cam.fov = max(35, min(110, pinchStart / Double(g.scale)))
        } else {
            cam.dist = max(40, min(2200, pinchStart / Double(g.scale)))
        }
        applyCamera()
    }

    @objc private func onRotate(_ g: UIRotationGestureRecognizer) {
        let deg = Double(g.rotation) * 180 / .pi
        if let id = store.selection?.pieceID, !measuring, arMode == .off || arPlaced {
            if g.state == .began { store.checkpoint(); rotateStart = layout.piece(id)?.rot ?? 0 }
            handsOn = g.state == .began || g.state == .changed
            var r = rotateStart + deg
            let near15 = (r / 15).rounded() * 15
            if abs(r - near15) < 4 { r = near15 }
            r = (r.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
            let before = layout.piece(id)?.rot ?? 0
            // a table turns with the chairs tucked under it
            var delta = r - before
            if delta > 180 { delta -= 360 } else if delta < -180 { delta += 360 }
            if abs(delta) > 0.01 { store.rotateGroup(id, by: delta, undoable: false) }
            if Int(before.rounded()) % 90 != 0 && Int(r.rounded()) % 90 == 0 { light.impactOccurred() }
            sync()
            return
        }
        if (arMode == .dollhouse || arMode == .piece) && arPlaced {
            if g.state == .began { arRotateStart = yawOfHome() }
            setHomeYaw(arRotateStart - Float(g.rotation))
            return
        }
        guard arMode == .off else { return }
        if g.state == .began { camTo = nil; rotateStart = cam.yaw }
        cam.yaw = rotateStart + Double(g.rotation)
        applyCamera()
    }

    private func cameraDrag(dx: Double, dy: Double) {
        camTo = nil
        if cam.plan {
            panTarget(dx: dx, dy: dy)
        } else if cam.lookAround {
            cam.yaw += dx * 0.005
            cam.pitch = max(-1.2, min(1.2, cam.pitch - dy * 0.005))
        } else {
            cam.yaw -= dx * 0.007
            cam.pitch = max(0.04, min(1.55, cam.pitch + dy * 0.007))
        }
        applyCamera()
    }

    private func panTarget(dx: Double, dy: Double) {
        let h = max(1, Double(arView.bounds.height))
        let k = 2 * cam.dist * tan(cam.fov * .pi / 360) / h
        let right = SIMD3(cos(cam.yaw), 0, -sin(cam.yaw)), up = SIMD3(-sin(cam.yaw), 0, -cos(cam.yaw))
        cam.target += -right * (dx * k) + up * (dy * k)
        cam.target.x = max(-150, min(360, cam.target.x))
        cam.target.z = max(-150, min(420, cam.target.z))
    }

    private func beginPieceDrag(_ id: String, at pt: CGPoint) {
        guard let p = layout.piece(id) else { return }
        dragFloorY = floorY(p.floor)
        guard let hit = floorHit(pt, y: dragFloorY) else { return }
        store.checkpoint()
        dragOffset = SIMD2(p.x - hit.x, p.z - hit.y)
        dragFollowers = []
        for fid in store.groupIDs(id).dropFirst() {
            if let q = layout.piece(fid) { dragFollowers.append((id: fid, ox: q.x - p.x, oz: q.z - p.z)) }
        }
        dragKind = .piece
        dragging = true
        handsOn = true
        camTo = nil
    }

    private func continuePieceDrag(_ pt: CGPoint) {
        guard let id = store.selection?.pieceID, let hit = floorHit(pt, y: dragFloorY) else { return }
        var didSnap = false, held = false, lined: [Rules.Guide] = []
        let l = layout
        if dragFollowers.isEmpty {
            store.updatePiece(id, undoable: false) { p in
                p.x = ((hit.x + dragOffset.x) * 2).rounded() / 2
                p.z = ((hit.y + dragOffset.y) * 2).rounded() / 2
                let x0 = p.x, z0 = p.z
                didSnap = store.rules.snap(&p, in: l)
                // where it didn't pull flush to an edge, its middle lines up with the middle of what it's next to
                lined = store.rules.align(&p, in: l, freeX: p.x == x0, freeZ: p.z == z0)
                store.rules.clamp(&p)
                held = store.rules.keepClear(&p, in: l)
                lined = lined.filter { store.rules.holds($0, for: p) }
            }
        } else if var p = l.piece(id) {
            // the table snaps as if its own chairs weren't there, then the chairs come along
            let riding = Set(dragFollowers.map(\.id))
            var alone = l
            alone.pieces.removeAll { riding.contains($0.id) }
            p.x = ((hit.x + dragOffset.x) * 2).rounded() / 2
            p.z = ((hit.y + dragOffset.y) * 2).rounded() / 2
            let x0 = p.x, z0 = p.z
            didSnap = store.rules.snap(&p, in: alone)
            lined = store.rules.align(&p, in: alone, freeX: p.x == x0, freeZ: p.z == z0)
            store.rules.clamp(&p)
            held = store.rules.keepClear(&p, in: alone)
            lined = lined.filter { store.rules.holds($0, for: p) }
            store.placeGroup(id, x: p.x, z: p.z, followers: dragFollowers)
        }
        // a tick as each centre line appears
        if lined.count > dragLines.count { tick.selectionChanged() }
        dragLines = lined
        showDragLines()
        if didSnap && !snapped { light.impactOccurred(intensity: 0.6) }
        // (a firmer tap the moment the piece comes up against something and stops)
        if held && !dragHeld { light.impactOccurred(intensity: 1) }
        dragHeld = held
        snapped = didSnap || held
        sync()
    }

    /// The pink centre lines shown while a dragged piece is lined up with another.
    private func showDragLines() {
        while lineNodes.count < 2 {
            let e = bar(UIColor(red: 0.93, green: 0.22, blue: 0.55, alpha: 1))
            guides.addChild(e)
            lineNodes.append(e)
        }
        let y = dragFloorY + 0.7
        for (i, e) in lineNodes.enumerated() {
            guard i < dragLines.count, arMode == .off else { e.isEnabled = false; continue }
            let g = dragLines[i]
            e.isEnabled = true
            place(e, from: SIMD3(g.ax, y, g.az), to: SIMD3(g.bx, y, g.bz), thick: 0.45)
        }
    }

    private func endDrag() {
        if dragging { soft.impactOccurred(intensity: 0.7) }   // set down
        dragLines = []
        showDragLines()
        handsOn = false
        dragHeld = false
        dragKind = .none
        dragFollowers = []
        dragging = false
        snapped = false
        sync()
    }

    // MARK: outlets dragged from the overlay

    func dragOutlet(_ id: String, to pt: CGPoint, began: Bool) {
        guard let o = layout.outlet(id), let hit = floorHit(pt, y: floorY(o.floor) + o.h) else { return }
        if began { store.checkpoint() }
        store.updateOutlet(id, undoable: false) { item in
            Plan.snap(&item, x: hit.x, z: hit.y)
            item.guess = false
        }
        sync()
    }

    /// Point at the middle of the screen on a floor, for dropping new things.
    func centerPoint(on f: Floor) -> (Double, Double)? {
        let c = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        guard let h = floorHit(c, y: floorY(f)) else { return nil }
        let B = Plan.bound(f)
        return (max(B.x0 + 12, min(B.x1 - 12, h.x)), max(B.z0 + 12, min(B.z1 - 12, h.y)))
    }

    var activeFloor: Floor {
        if viewID == "planLoft" || viewID == "loft" || viewID == "loft2" { return .loft }
        return .main
    }

    // MARK: tape measure

    func setMeasuring(_ on: Bool) {
        measuring = on
        measurePoints = []
        measureText = on ? "Tap two spots on the floor" : ""
        measureNodes.forEach { $0.removeFromParent() }
        measureNodes = []
        if on { store.selection = nil; sync() }
    }

    private func addMeasurePoint(_ pt: CGPoint) {
        if measurePoints.count >= 2 { measurePoints = []; measureNodes.forEach { $0.removeFromParent() }; measureNodes = [] }
        let f: Floor = loftVisible && (viewID == "planLoft" || cam.eyePoint.y > Plan.loftFloor + 20) ? .loft : .main
        if measurePoints.isEmpty { measureFloor = f }
        let y = floorY(measureFloor)
        guard let h = floorHit(pt, y: y) else { return }
        let p = SIMD3(h.x, y + 0.6, h.y)
        measurePoints.append(p)
        let dot = ModelEntity(mesh: .generateSphere(radius: 1.4), materials: [unlit(.systemYellow)])
        dot.position = SIMD3(Float(p.x), Float(p.y), Float(p.z))
        home.addChild(dot)
        measureNodes.append(dot)
        tick.selectionChanged()
        if measurePoints.count == 2 {
            let line = bar(.systemYellow)
            place(line, from: measurePoints[0], to: measurePoints[1], thick: 0.7)
            home.addChild(line)
            measureNodes.append(line)
            let d = simd_length(measurePoints[1] - measurePoints[0])
            measureText = "\(feetInches(d)) · tap again to measure something else"
        } else {
            measureText = "Now tap the second spot"
        }
    }

    // MARK: sun

    /// How strongly the surroundings light the model, from night (k = 0) to full daylight (k = 1). The photographed room
    /// and sky are exposed darker than a flat backdrop would be (their windows and clouds need the headroom), so they are
    /// turned up to match: indoors a little more than outdoors.
    private func envExponent(_ k: Double) -> Float {
        // (tuned on real RealityKit with ci/fxmac: the Simulator draws the same settings about a third darker)
        let top: Double = sky == nil ? -0.25 : ((outdoorView || roomLight == nil) ? 0.7 : 3.2)
        return Float(-2.6 + (top + 2.6) * k)
    }

    func updateSun() {
        let pos = SunPath.position(on: sunDate, minutes: sunMinutes)
        let toward = SunPath.toward(elevation: pos.elevation, azimuth: pos.azimuth, frontFaces: layout.frontFaces)
        let center = SIMD3<Float>(105, 60, 117) * SceneController.unit
        let dir = SIMD3(Float(toward.x), Float(toward.y), Float(toward.z))
        let up = max(0, pos.elevation)
        if arMode == .off {
            sun.look(at: center, from: center + simd_normalize(dir.y < 0.05 ? SIMD3(dir.x, 0.05, dir.z) : dir) * 40, relativeTo: nil)
        } else {
            sun.look(at: .zero, from: SIMD3(1.5, 6, 2.5), relativeTo: nil)
        }
        if arMode == .off {
            // daylight fades through dusk; at night the sky goes dark and the lamps carry the room
            let k = max(0, min(1, (pos.elevation + 6) / 12))
            arView.environment.lighting.intensityExponent = envExponent(k)
            if let sky, k > 0.45 {
                arView.environment.background = .skybox(sky)
            } else {
                arView.environment.background = .color(UIColor(red: CGFloat(0.04 + 0.5 * k), green: CGFloat(0.06 + 0.55 * k), blue: CGFloat(0.13 + 0.55 * k), alpha: 1))
            }
        }
        let warm = max(0, min(1, (20 - up) / 20))
        sun.light.color = UIColor(red: 1, green: CGFloat(0.95 - 0.2 * warm), blue: CGFloat(0.88 - 0.38 * warm), alpha: 1)
        sun.light.intensity = arMode != .off ? 2500 : (pos.elevation <= 0 ? 0 : Float(2340 + 8450 * min(1, up / 35)))
        fill.light.intensity = arMode != .off ? 700 : (pos.elevation <= 0 ? 250 : 420)
        let night = pos.elevation < -2 && arMode == .off
        for l in lamps { l.light.intensity = night ? 9000 : 0 }
        for (_, l) in lampLights { l.light.intensity = night ? 7000 : 0 }
        let h = Int(sunMinutes) / 60, m = Int(sunMinutes) % 60
        let clock = String(format: "%d:%02d %@", h % 12 == 0 ? 12 : h % 12, m, h < 12 ? "AM" : "PM")
        let compass = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"][Int(((pos.azimuth + 22.5).truncatingRemainder(dividingBy: 360)) / 45)]
        sunSummary = pos.elevation <= 0 ? "\(clock) · sun is down, lamps on" : "\(clock) · sun in the \(compass), \(Int(pos.elevation.rounded()))° up"
    }

    // MARK: sky, setting, lamps

    private func applyEnvironment() {
        if arMode == .off {
            if let sky {
                arView.environment.lighting.resource = outdoorView ? sky : (roomLight ?? sky)
                arView.environment.background = .skybox(sky)
                arView.environment.lighting.intensityExponent = envExponent(1)
            } else {
                arView.environment.background = .color(MeshLibrary.linear([0.70, 0.79, 0.84]))
                arView.environment.lighting.intensityExponent = -0.25
            }
        } else {
            arView.environment.lighting.resource = nil
            arView.environment.lighting.intensityExponent = 0
            arView.environment.background = .cameraFeed()
        }
    }

    /// The surroundings are built for a front window facing south (golf course); turn them for north.
    func applySiteOrientation() {
        let f = layout.frontFaces
        let north = f < 90 || f > 270
        // turn about the middle of the building (its ridge runs along z = -151), so the building's footprint stays put
        sitePivot.position = north ? SIMD3(210, 0, -302) : .zero
        sitePivot.orientation = simd_quatf(angle: north ? .pi : 0, axis: SIMD3(0, 1, 0))
    }

    /// Floor lamps (and anything named "lamp") glow after sunset.
    private func updateLamps(_ l: Layout) {
        var seen = Set<String>()
        for p in l.pieces where p.name.lowercased().contains("lamp") {
            seen.insert(p.id)
            let light: PointLight
            if let existing = lampLights[p.id] {
                light = existing
            } else {
                light = PointLight()
                light.light.color = UIColor(red: 1, green: 0.8, blue: 0.55, alpha: 1)
                light.light.attenuationRadius = 3.2
                light.light.intensity = 0
                world.addChild(light)
                lampLights[p.id] = light
            }
            let h = store.rules.size(p).h
            let local = SIMD3(Float(p.x), Float(floorY(p.floor) + max(10, h - 6)), Float(p.z))
            light.position = home.convert(position: local, to: nil)
            light.isEnabled = p.floor == .main || loftVisible
        }
        for (id, pl) in lampLights where !seen.contains(id) {
            pl.removeFromParent()
            lampLights[id] = nil
        }
    }

    // MARK: walking through at eye height

    func startWalk(_ f: Floor = .main) {
        if !walking { viewBeforeWalk = viewID }
        store.selection = nil
        setMeasuring(false)
        walkFloor = f
        roofOn = true
        if !loftVisible { loftVisible = true }
        refreshVisibility()
        let LF = Plan.loftFloor
        let c: CamState = f == .main
            ? .standing(at: SIMD3(186, 64, 214), looking: SIMD3(90, 58, 120), fov: 70)
            : .standing(at: SIMD3(128, LF + 64, 118), looking: SIMD3(40, LF + 56, 110), fov: 70)
        walking = true
        viewID = "walk"
        go(c, animated: true)
        sync()
    }

    func toggleWalkFloor() { startWalk(walkFloor == .main ? .loft : .main) }

    func stopWalk() {
        walking = false
        walkInput = .zero
        applyView(viewBeforeWalk == "walk" ? "living" : viewBeforeWalk)
    }

    /// Room for a person (about 16″ across) at this spot.
    private func walkable(_ x: Double, _ z: Double, _ f: Floor) -> Bool {
        let r = 8.0, B = Plan.bound(f)
        if x < B.x0 + r || x > B.x1 - r || z < B.z0 + r || z > B.z1 - r { return false }
        for fx in Plan.fixed(f) where fx.name != "the baseboard heater" {
            let q = fx.rect
            if x > q.x0 - r && x < q.x1 + r && z > q.z0 - r && z < q.z1 + r { return false }
        }
        for p in layout.pieces where p.floor == f && p.kind != "rug" && p.kind != "wall" && store.rules.size(p).h > 4 {
            for q in store.rules.rects(p) where x > q.x0 - 6 && x < q.x1 + 6 && z > q.z0 - 6 && z < q.z1 + 6 { return false }
        }
        return true
    }

    // MARK: fit check

    func setFitVisible(_ on: Bool) {
        fitVisible = on
        refreshFit()
    }

    /// Recomputes the fit check a moment after the layout stops changing.
    func scheduleFit() {
        fitWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.refreshFit() }
        }
        fitWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: w)
    }

    func refreshFit() {
        fitAll = FitCheck.run(layout, rules: store.rules)
        fit = fitAll.without(Set(layout.accepted ?? []))
        routeNodes.forEach { $0.removeFromParent() }
        routeNodes = []
        guard fitVisible else { return }
        // each stretch is coloured by how wide it is right there, so red only shows where it's actually tight
        func tint(_ w: Double) -> UIColor {
            w < Places.blocked ? .systemRed : (w < Places.tight ? .systemOrange : (w < Places.comfortable ? .systemYellow : .systemGreen))
        }
        for r in fit.routes where r.path.count > 1 {
            let y = floorY(r.route.floor) + 0.7
            for i in 1..<r.path.count {
                let a = r.path[i - 1], b = r.path[i]
                let e = bar(tint(i < r.widths.count ? r.widths[i] : r.width))
                place(e, from: SIMD3(a.x, y, a.y), to: SIMD3(b.x, y, b.y), thick: 1.6)
                e.isEnabled = r.route.floor == .main || loftVisible
                guides.addChild(e)
                routeNodes.append(e)
            }
        }
    }

    /// Works out a fix off the main thread, then applies it as one undoable step. `nil` fixes everything it can.
    func runFix(_ issueID: String?) {
        guard !fixing else { return }
        fixing = true
        fixNote = ""
        fixMoved = false
        let before = layout, rules = store.rules
        Task.detached(priority: .userInitiated) { [weak self] in
            var after = before
            var notes: [String] = []
            var left: [String] = []
            if let issueID {
                if let r = Fixer.fix(issueID, in: before, rules: rules) {
                    after = r.layout
                    notes = [r.move.note]
                } else {
                    left = [issueID]
                }
            } else {
                let r = Fixer.fixAll(before, rules: rules, skip: Set(before.accepted ?? []))
                after = r.layout
                notes = r.moves.map(\.note)
                left = r.left
            }
            let result = after, said = notes, remaining = left
            await MainActor.run {
                self?.finishFix(issueID: issueID, before: before, after: result, notes: said, left: remaining)
            }
        }
    }

    private func finishFix(issueID: String?, before: Layout, after: Layout, notes: [String], left leftIDs: [String]) {
        fixing = false
        guard layout.pieces == before.pieces else {
            fixNote = "The layout changed while that was being worked out. Try again."
            return
        }
        let left = leftIDs.count
        // remember what had no fix, so the button isn't offered again until something moves
        let known = layout.pieces == fixTriedFor ? fixTried : []
        defer {
            fixTriedFor = layout.pieces
            fixTried = notes.isEmpty ? known.union(leftIDs) : Set(issueID == nil ? leftIDs : [])
        }
        if notes.isEmpty {
            fixNote = issueID == nil
                ? "Nothing here can be fixed by sliding things a little. What's left needs a bigger change, like turning a piece, swapping it for a smaller one, or moving it to another spot."
                : "No small move fixes this without making something else worse. It needs a bigger change, like turning a piece, swapping it for a smaller one, or moving it to another spot."
        } else {
            store.applyPieces(after.pieces)
            fixAfter = layout.pieces
            fixMoved = true
            var text = notes.joined(separator: "\n")
            if issueID == nil && left > 0 { text += "\n\(left) thing\(left == 1 ? "" : "s") left need\(left == 1 ? "s" : "") a bigger change than sliding furniture." }
            fixNote = text
            appLog.info("fix: \(notes.joined(separator: " | "), privacy: .public)")
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        sync()
        refreshFit()
    }

    func undoFix() {
        fixMoved = false
        if layout.pieces == fixAfter {
            store.undo()
            fixNote = "Put back the way it was."
        } else {
            fixNote = "You've moved things since, so use the undo arrow at the top instead."
        }
        sync()
        refreshFit()
    }

    // MARK: sharing

    func snapshot(_ done: @escaping (URL?) -> Void) {
        arView.snapshot(saveToHDR: false) { image in
            guard let data = image?.pngData() else { done(nil); return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Chalet view.png")
            try? data.write(to: url)
            done(url)
        }
    }

    // MARK: AR

    func startAR(_ mode: ARMode) {
        guard ARWorldTrackingConfiguration.isSupported else {
            arHint = "AR needs a real iPhone camera."
            return
        }
        if mode == .piece && store.selection?.pieceID == nil { return }
        arMode = mode
        arPlaced = false
        alignTaps = []
        setMeasuring(false)
        cameraAnchor.removeFromParent()
        if walking { walking = false; walkInput = .zero }
        arView.cameraMode = .ar
        applyEnvironment()
        let cfg = ARWorldTrackingConfiguration()
        cfg.planeDetection = [.horizontal]
        cfg.environmentTexturing = .automatic
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            cfg.sceneReconstruction = .mesh
            arView.environment.sceneUnderstanding.options.insert(.occlusion)
            arView.environment.sceneUnderstanding.options.insert(.receivesLighting)
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            cfg.frameSemantics.insert(.personSegmentationWithDepth)
        }
        arView.session.run(cfg, options: [.resetTracking, .removeExistingAnchors])
        let co = ARCoachingOverlayView()
        co.session = arView.session
        co.goal = .horizontalPlane
        co.activatesAutomatically = true
        co.frame = arView.bounds
        co.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        arView.addSubview(co)
        coaching = co
        home.isEnabled = false
        switch mode {
        case .fullSize: arHint = "Stand in the living room. Tap the floor in the corner where the front wall meets the sofa wall."
        case .piece: arHint = "Tap the floor where you want it."
        case .dollhouse: arHint = "Tap a table or the floor to set the Chalet down."
        case .off: break
        }
        refreshVisibility()
        updateSun()
        sync()
    }

    func stopAR() {
        guard arMode != .off else { return }
        arView.session.pause()
        coaching?.removeFromSuperview()
        coaching = nil
        arView.environment.sceneUnderstanding.options = []
        arView.cameraMode = .nonAR
        arView.scene.addAnchor(cameraAnchor)
        arMode = .off
        applyEnvironment()
        arPlaced = false
        arHint = ""
        home.transform = Transform(scale: SIMD3(repeating: SceneController.unit), rotation: simd_quatf(angle: 0, axis: SIMD3(0, 1, 0)), translation: .zero)
        home.isEnabled = true
        refreshVisibility()
        updateSun()
        sync()
        applyCamera()
    }

    func setARWalls(_ on: Bool) {
        arWalls = on
        refreshVisibility()
    }

    /// Lets you skip the two corner taps: drops the apartment where you tap, front wall toward you.
    func arQuickPlace() {
        alignTaps = []
        arHint = "Tap the floor where the middle of the living room should be."
        quickMode = true
    }
    private var quickMode = false

    private func floorPoint(_ pt: CGPoint) -> SIMD3<Float>? {
        if let r = arView.raycast(from: pt, allowing: .estimatedPlane, alignment: .horizontal).first {
            let c = r.worldTransform.columns.3
            return SIMD3(c.x, c.y, c.z)
        }
        return nil
    }

    private func arPlace(at pt: CGPoint) {
        guard let p = floorPoint(pt) else { arHint = "Point at the floor and wait for the grid, then tap again."; return }
        let camPos = arView.cameraTransform.translation
        switch arMode {
        case .fullSize:
            if quickMode {
                let yaw = atan2(camPos.x - p.x, camPos.z - p.z)  // front wall (+z) toward the camera
                placeHome(scale: SceneController.unit, yaw: yaw, homePoint: SIMD3(105, 0, 170), at: p)
                quickMode = false
                arDone("Placed. Walk around; tap a piece to move it.")
                return
            }
            alignTaps.append(p)
            tick.selectionChanged()
            if alignTaps.count == 1 {
                arHint = "Now tap the floor in the other front corner, by the stairs."
            } else {
                let a = alignTaps[0], b = alignTaps[1]
                let v = SIMD3(b.x - a.x, 0, b.z - a.z)
                let yaw = atan2(-v.z, v.x)
                placeHome(scale: SceneController.unit, yaw: yaw, homePoint: SIMD3(0, 0, 234), at: a)
                let measured = Double(simd_length(v)) / Double(SceneController.unit)
                arDone("Lined up. You tapped \(feetInches(measured)) apart; the plan says 17′ 6″. Tap a piece to move it.")
            }
        case .piece:
            guard let id = store.selection?.pieceID, let piece = layout.piece(id) else { return }
            let yaw = atan2(camPos.x - p.x, camPos.z - p.z)
            placeHome(scale: SceneController.unit, yaw: yaw, homePoint: SIMD3(Float(piece.x), Float(floorY(piece.floor)), Float(piece.z)), at: p)
            arDone("Drag to slide it, twist with two fingers to turn it.")
        case .dollhouse:
            let yaw = atan2(camPos.x - p.x, camPos.z - p.z)
            placeHome(scale: SceneController.unit / 24, yaw: yaw, homePoint: SIMD3(105, 0, 117), at: p)
            arDone("Pinch to resize, twist to turn. Tap a piece to move it.")
        case .off: break
        }
    }

    private func arDone(_ hint: String) {
        arPlaced = true
        arHint = hint
        home.isEnabled = true
        light.impactOccurred()
        refreshVisibility()
        sync()
    }

    private var arAnchorPoint = SIMD3<Float>(0, 0, 0)
    private var arHomePoint = SIMD3<Float>(0, 0, 0)

    private func placeHome(scale s: Float, yaw: Float, homePoint hp: SIMD3<Float>, at p: SIMD3<Float>) {
        arAnchorPoint = p
        arHomePoint = hp
        let q = simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0))
        let t = p - q.act(hp * s)
        home.transform = Transform(scale: SIMD3(repeating: s), rotation: q, translation: t)
    }

    private func yawOfHome() -> Float {
        let q = home.orientation
        let v = q.act(SIMD3<Float>(1, 0, 0))
        return atan2(-v.z, v.x)
    }

    private func setHomeYaw(_ yaw: Float) {
        placeHome(scale: home.scale.x, yaw: yaw, homePoint: arHomePoint, at: arAnchorPoint)
    }

    private func arMoveModel(to pt: CGPoint) {
        guard let p = floorPoint(pt) else { return }
        placeHome(scale: home.scale.x, yaw: yawOfHome(), homePoint: arHomePoint, at: p)
    }

    // MARK: launch options used for screenshots

    func applyLaunchOptions(_ args: [String]) {
        func value(_ key: String) -> String? {
            guard let i = args.firstIndex(of: key), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        if args.contains("-noglide") { glides = false }
        if args.contains("-reset") {
            let fresh = store.catalog.defaultPieces()
            store.update(undoable: false) { $0.pieces = fresh; $0.frontFaces = 0 }
            applySiteOrientation()
            sync()
        }
        if args.contains("-fixall") { runFix(nil) }
        if let start = value("-start") {
            if start == "both" { store.applyPieces(LayoutIdea.both.applied(to: layout).pieces) }
            if start == "fixed" { store.applyPieces(Fixer.fixAll(layout, rules: store.rules).layout.pieces) }
            if start == "screenshot" {
                // the layout from Michael's Dec 7 screenshot: the desk brought down to the living room, dining chairs pushed through it
                if let d = layout.piece("desk"), d.floor == .loft { store.moveToOtherFloor("desk") }
                var ps = layout.pieces
                func set(_ id: String, _ x: Double, _ z: Double, _ rot: Double) {
                    if let i = ps.firstIndex(where: { $0.id == id }) { ps[i].x = x; ps[i].z = z; ps[i].rot = rot }
                }
                set("desk", 120, 196, 0); set("chairN0", 108, 196, 0); set("chairN1", 126, 193, 180); set("chairS0", 112, 184, 0); set("palm", 96, 216, 0)
                store.applyPieces(ps)
            }
            if start == "messy" {
                // everything pushed toward the middle of the floor, like a half-finished drag session
                var ps = layout.pieces
                for i in ps.indices where ps[i].floor == .main && ps[i].kind != "wall" { ps[i].x = ps[i].x * 0.85 + 15; ps[i].z = ps[i].z * 0.85 + 18 }
                store.applyPieces(ps)
            }
            sync()
        }
        if let f = value("-press") {
            // the real Rearrange button path, for the screenshot run
            rearrange(f == "loft" ? .loft : .main)
        }
        if let f = value("-rearrange") {
            if let r = Rearranger.rearrange(layout, floor: f == "loft" ? .loft : .main, rules: store.rules) {
                store.applyPieces(r.layout.pieces)
                rearrangeApplied = true
                rearrangeMore = (r.choices ?? 1) > 1
                rearrangeNote = SceneController.rearrangeText(r)
                sync()
            }
        }
        if let id = value("-idea"), let idea = LayoutIdea.all.first(where: { $0.id == id }) {
            store.applyPieces(idea.applied(to: layout).pieces)
            sync()
        }
        if let v = value("-view") { applyView(v, animated: false) }
        // -cam "eyeX,eyeY,eyeZ,lookX,lookY,lookZ" in apartment inches: a close-up for checking surfaces
        if let c = value("-cam") {
            let n = c.split(separator: ",").compactMap { Double($0) }
            if n.count == 6 { go(CamState.standing(at: SIMD3(n[0], n[1], n[2]), looking: SIMD3(n[3], n[4], n[5]), fov: 55), animated: false) }
        }
        if let t = value("-sun"), let h = Double(t.split(separator: ":").first ?? ""), let m = Double(t.split(separator: ":").last ?? "") {
            sunMinutes = h * 60 + m
            updateSun()
        }
        if let s = value("-select"), layout.piece(s) != nil { store.selection = .piece(s); sync() }
        if value("-measure") != nil { setMeasuring(true) }
        if value("-front") == "south" { store.update(undoable: false) { $0.frontFaces = 180 }; applySiteOrientation(); updateSun() }
        if value("-front") == "north" { store.update(undoable: false) { $0.frontFaces = 0 }; applySiteOrientation(); updateSun() }
        if value("-fit") != nil { setFitVisible(true) }
        if let w = value("-walk") { startWalk(w == "loft" ? .loft : .main) }
        if args.contains("-camlog") { logCamera() }
    }
}
