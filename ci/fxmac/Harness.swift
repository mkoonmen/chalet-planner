import AppKit
import RealityKit
import Metal
import ImageIO
import simd

// The Chalet's real rooms, drawn by real RealityKit on a Mac with the app's own meshes, materials, light and finishing
// pass, and saved as pictures. The iPhone Simulator can't run RealityKit postprocessing, so this is where the finished
// look is checked before it ships (and where the light levels are tuned). It mirrors what SceneController sets up:
// if the lighting or the views change there, change them here too.
//
//   fxmac <out folder> <Model folder> [light level indoors] [light level outdoors]

@main enum Entry {
    @MainActor static func main() {
        let h = Harness()
        h.start()
        NSApplication.shared.run()
    }
}

/// One picture: which view and time of day, and anything to try differently from the app's settings
/// (level: how strongly the room photo lights the scene; sun, fill: those lights times this; light: 1 = the other room
/// photo, Model/room-light-b.jpg, if there is one; probe: a grey ball and a mirror ball in the living room).
struct Shot { let name: String; let viewID: String; let minutes: Double; var fx = true; var debug: Int32 = 0; var cam: CamState? = nil
              var level: Double? = nil; var sun = 1.0; var fill = 1.0; var light = 0; var probe = false; var lift: Float? = nil }

@MainActor final class Harness {
    let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
    let modelDir = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "Model"
    let levelIn = CommandLine.arguments.count > 3 ? Double(CommandLine.arguments[3]) ?? 3.2 : 3.2
    let levelOut = CommandLine.arguments.count > 4 ? Double(CommandLine.arguments[4]) ?? 0.7 : 0.7
    var log: [String] = []
    let unit: Float = 0.0254
    let size = NSSize(width: 620, height: 1340)      // a phone's shape
    var window: NSWindow!
    var view: ARView!
    var folder: URL { URL(fileURLWithPath: modelDir) }
    var lib: MeshLibrary!
    var manifest: Manifest!
    let world = AnchorEntity(world: .zero)
    let home = Entity()
    var roof = Entity(), shellLoft = Entity()
    let mainLevel = Entity(), loftLevel = Entity()
    let sun = DirectionalLight(), fill = DirectionalLight()
    let camera = PerspectiveCamera()
    var sky: EnvironmentResource?, roomLight: EnvironmentResource?, roomLightB: EnvironmentResource?
    let probes = Entity()
    let fx = PostFX()
    var plantCache: [String: Entity] = [:]
    var shots: [Shot] = []

    func note(_ s: String) { log.append(s); print(s); try? log.joined(separator: "\n").write(toFile: out + "/info.txt", atomically: true, encoding: .utf8) }
    func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { work() } }
    }

    /// A scanned plant scaled to `height` inches, standing on its base (what RealModels.plant does).
    func plant(_ name: String, height: Float) -> Entity? {
        if plantCache[name] == nil { plantCache[name] = try? Entity.load(contentsOf: folder.appendingPathComponent("real/\(name).usdz")) }
        guard let src = plantCache[name] else { return nil }
        let e = src.clone(recursive: true), holder = Entity()
        holder.addChild(e)
        let b = e.visualBounds(relativeTo: holder)
        guard b.extents.y > 0.0001 else { return nil }
        let s = height / b.extents.y
        e.scale *= s
        e.position = SIMD3(-b.center.x * s, -b.min.y * s, -b.center.z * s)
        return holder
    }
    func addPlants(_ unitName: String, to parent: Entity) {
        for (i, m) in (manifest.units[unitName]?.pl ?? []).enumerated() where m.count >= 5 {
            guard let e = plant("potted_plant_04", height: Float(m[3]) * 1.5) else { continue }
            e.position = SIMD3(Float(m[0]), Float(m[1]), Float(m[2]))
            e.orientation = simd_quatf(angle: Float(i) * 2.1 + Float(m[0]) * 0.37, axis: SIMD3(0, 1, 0))
            parent.addChild(e)
        }
    }

    func start() {
        setenv("CHALET_MODEL_DIR", modelDir, 1)
        NSApplication.shared.setActivationPolicy(.accessory)
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        view = ARView(frame: NSRect(origin: .zero, size: size))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        guard let catalog = try? Catalog.load(), let lib = try? MeshLibrary(manifest: catalog.manifest, folder: folder) else { note("no model at \(modelDir)"); exit(1) }
        self.lib = lib
        manifest = catalog.manifest

        // ---- the scene, put together the way SceneController does it ----
        home.scale = SIMD3(repeating: unit)
        world.addChild(home)
        let shellMain = lib.entity("shell_main")
        roof = lib.entity("roof")
        shellLoft = lib.entity("shell_loft")
        loftLevel.position.y = Float(Plan.loftFloor)
        let sitePivot = Entity()   // (the surroundings turned as SceneController.applySiteOrientation turns them for the default front)
        sitePivot.position = SIMD3(210, 0, -302)
        sitePivot.orientation = simd_quatf(angle: .pi, axis: SIMD3(0, 1, 0))
        sitePivot.addChild(lib.entity("site_env"))
        [shellMain, roof, shellLoft, mainLevel, loftLevel, lib.entity("site_build"), sitePivot].forEach { home.addChild($0) }
        let decorMain = lib.entity("decor_main"), decorLoft = lib.entity("decor_loft")
        mainLevel.addChild(decorMain); addPlants("decor_main", to: decorMain)
        loftLevel.addChild(decorLoft); addPlants("decor_loft", to: decorLoft)
        let plantFor = ["p_palm": "pachira_aquatica_01", "p_monstera": "potted_plant_02", "p_snake": "potted_plant_01", "p_loftplant": "potted_plant_02"]
        for p in manifest.pieces {
            let key = "p_" + p.id, e = lib.entity(key), wrap = Entity()
            wrap.addChild(e)
            wrap.position = SIMD3(Float(p.x), 0, Float(p.z))
            (p.floor == "loft" ? loftLevel : mainLevel).addChild(wrap)
            addPlants(key, to: e)
            if let real = plantFor[key], p.bb.count == 6, let r = plant(real, height: Float(p.bb[4])) {
                e.components.set(OpacityComponent(opacity: 0))
                wrap.addChild(r)
            }
            // the soft contact shadow under each piece
            if p.kind != "rug" && p.kind != "wall", let f = p.fp.first, f.count == 4, let s = lib.shadowEntity(width: Float(f[2] - f[0]), depth: Float(f[3] - f[1])) {
                s.position = SIMD3(Float((f[0] + f[2]) / 2), 0.3, Float((f[1] + f[3]) / 2))
                wrap.addChild(s)
            }
        }
        // two balls in the middle of the living room, to read the light by: a grey one and a mirror
        let grey = ModelEntity(mesh: .generateSphere(radius: 9), materials: [SimpleMaterial(color: NSColor(white: 0.6, alpha: 1), roughness: 1, isMetallic: false)])
        grey.position = SIMD3(112, 44, 160)
        let mirror = ModelEntity(mesh: .generateSphere(radius: 9), materials: [SimpleMaterial(color: .white, roughness: 0, isMetallic: true)])
        mirror.position = SIMD3(136, 44, 168)
        probes.addChild(grey); probes.addChild(mirror)
        probes.isEnabled = false
        mainLevel.addChild(probes)
        world.addChild(sun); world.addChild(fill)
        fill.light.intensity = 420
        fill.light.color = NSColor(red: 0.85, green: 0.9, blue: 1, alpha: 1)
        fill.look(at: .zero, from: SIMD3(-3, 6, -4), relativeTo: nil)
        camera.camera.near = 0.05
        camera.camera.far = 400
        let camAnchor = AnchorEntity(world: .zero)
        camAnchor.addChild(camera)
        view.scene.addAnchor(world)
        view.scene.addAnchor(camAnchor)

        let sofa = CamState.standing(at: SIMD3(150, 62, 200), looking: SIMD3(40, 24, 150), fov: 80)
        let table = CamState.standing(at: SIMD3(128, 58, 112), looking: SIMD3(74, 26, 66), fov: 78)
        // close looks at the decor: the bar shelves, the prints over the bed, the planters on the loft half wall, the green wall
        let bar = CamState.standing(at: SIMD3(100, 64, 62), looking: SIMD3(66, 62, 0), fov: 62)
        let prints = CamState.standing(at: SIMD3(63, 96 + 60, 52), looking: SIMD3(63, 96 + 61, 0), fov: 58)
        let vines = CamState.standing(at: SIMD3(92, 56, 226), looking: SIMD3(60, 104, 140), fov: 74)
        let green = CamState.standing(at: SIMD3(84, 50, 128), looking: SIMD3(6, 36, 88), fov: 60)
        // Every shot is the plain picture: that is what the phone and the Mac app show (the soft-shading pass is off in
        // the app; see README). "living-2-finished" is kept only to keep an eye on the pass itself.
        let chair = CamState.standing(at: SIMD3(112, 96 + 46, 96), looking: SIMD3(60, 96 + 16, 122), fov: 64)
        let bedside = CamState.standing(at: SIMD3(120, 96 + 44, 70), looking: SIMD3(52, 96 + 22, 40), fov: 70)
        shots = [
            Shot(name: "living", viewID: "living", minutes: 780, fx: false),
            Shot(name: "sofa", viewID: "living", minutes: 900, fx: false, cam: sofa),
            Shot(name: "dining", viewID: "dining", minutes: 750, fx: false),
            Shot(name: "table", viewID: "dining", minutes: 750, fx: false, cam: table),
            Shot(name: "bar", viewID: "dining", minutes: 750, fx: false, cam: bar),
            Shot(name: "prints", viewID: "bed", minutes: 660, fx: false, cam: prints),
            Shot(name: "vines", viewID: "living", minutes: 780, fx: false, cam: vines),
            Shot(name: "green", viewID: "living", minutes: 780, fx: false, cam: green),
            Shot(name: "kitchen", viewID: "kitchen", minutes: 600, fx: false),
            Shot(name: "loft", viewID: "loft", minutes: 840, fx: false),
            Shot(name: "loft2", viewID: "loft2", minutes: 840, fx: false),
            Shot(name: "bed", viewID: "bed", minutes: 660, fx: false),
            Shot(name: "bedside", viewID: "bed", minutes: 660, fx: false, cam: bedside),
            Shot(name: "chair", viewID: "loft", minutes: 840, fx: false, cam: chair),
            Shot(name: "stairs", viewID: "stairs", minutes: 780, fx: false),
            Shot(name: "outside", viewID: "outside", minutes: 930, fx: false),
            Shot(name: "plan", viewID: "planMain", minutes: 780, fx: false),
            Shot(name: "planloft", viewID: "planLoft", minutes: 780, fx: false),
            Shot(name: "dusk", viewID: "living", minutes: 975, fx: false),
            Shot(name: "living-2-finished", viewID: "living", minutes: 780)
        ]
        after(170) { [self] in note("gave up"); exit(2) }
        Task { @MainActor in
            if let cg = MeshLibrary.image(folder.appendingPathComponent("sky.jpg")) { sky = try? await EnvironmentResource(equirectangular: cg, withName: "sky") }
            if let cg = MeshLibrary.image(folder.appendingPathComponent("room-light.jpg")) { roomLight = try? await EnvironmentResource(equirectangular: cg, withName: "room-light") }
            if let cg = MeshLibrary.image(folder.appendingPathComponent("room-light-b.jpg")) { roomLightB = try? await EnvironmentResource(equirectangular: cg, withName: "room-light-b") }
            note("sky \(sky != nil) room light \(roomLight != nil) levels in \(levelIn) out \(levelOut)")
            if let device = MTLCreateSystemDefaultDevice() { fx.prepare(device: device) }
            note("shader ready \(fx.ready) \(fx.error ?? "")")
            after(2) { [self] in run() }
        }
    }

    func set(_ s: Shot) {
        let preset = Views.preset(s.viewID), cam = s.cam ?? preset.cam
        let outdoor = s.viewID == "setting" || s.viewID == "patio"
        roof.isEnabled = preset.roof
        shellLoft.isEnabled = preset.loft ?? true
        loftLevel.isEnabled = preset.loft ?? true
        let eye = cam.eyePoint, look = cam.lookPoint, u = Double(unit)
        camera.look(at: SIMD3(Float(look.x * u), Float(look.y * u), Float(look.z * u)), from: SIMD3(Float(eye.x * u), Float(eye.y * u), Float(eye.z * u)), relativeTo: nil)
        camera.camera.fieldOfViewInDegrees = Float(cam.fov)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: max(14, Float(cam.lookAround ? 12 : cam.dist * u + 12)), depthBias: 1.2)
        // the sun for the day and time (SceneController.updateSun)
        var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 15
        let date = Calendar(identifier: .gregorian).date(from: c) ?? Date()
        let pos = SunPath.position(on: date, minutes: s.minutes)
        let toward = SunPath.toward(elevation: pos.elevation, azimuth: pos.azimuth, frontFaces: 0)
        let center = SIMD3<Float>(105, 60, 117) * unit
        let dir = SIMD3(Float(toward.x), Float(toward.y), Float(toward.z)), up = max(0, pos.elevation)
        sun.look(at: center, from: center + simd_normalize(dir.y < 0.05 ? SIMD3(dir.x, 0.05, dir.z) : dir) * 40, relativeTo: nil)
        let k = max(0, min(1, (pos.elevation + 6) / 12))
        let top = s.level ?? (outdoor ? levelOut : levelIn)
        view.environment.lighting.resource = outdoor ? sky : ((s.light == 1 ? roomLightB : nil) ?? roomLight ?? sky)
        probes.isEnabled = s.probe
        fill.light.intensity = Float(420 * s.fill)
        view.environment.lighting.intensityExponent = Float(-2.6 + (top + 2.6) * k)
        if let sky { view.environment.background = .skybox(sky) }
        let warm = max(0, min(1, (20 - up) / 20))
        sun.light.color = NSColor(red: 1, green: CGFloat(0.95 - 0.2 * warm), blue: CGFloat(0.88 - 0.38 * warm), alpha: 1)
        sun.light.intensity = pos.elevation <= 0 ? 0 : Float((2340 + 8450 * min(1, up / 35)) * s.sun)
        var st = fx.settings
        st.debug = s.debug
        st.lift = s.lift ?? PostFX.Settings().lift
        fx.settings = st
        view.renderCallbacks.postProcess = s.fx && fx.ready ? Harness.callback(fx) : nil
    }
    nonisolated static func callback(_ fx: PostFX) -> (ARView.PostProcessContext) -> Void { { c in fx.process(c) } }

    func save(_ name: String, then next: @escaping @MainActor () -> Void) {
        let path = out + "/" + name + ".png"
        view.snapshot(saveToHDR: false) { image in
            if let image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: path))
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { next() } }
        }
    }

    func run() {
        guard !shots.isEmpty else { note("frames \(fx.frames)"); note("done"); exit(0) }
        let s = shots.removeFirst()
        set(s)
        after(1.3) { [self] in save(s.name) { [self] in note("saved \(s.name)"); run() } }
    }
}
