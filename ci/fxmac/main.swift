import AppKit
import RealityKit
import Metal
import simd

// A small room (floor, two walls, a cabinet against the wall, a table, a ball) drawn by RealityKit on this Mac, saved
// four ways: as RealityKit draws it, with the finishing pass, the occlusion on its own, and the depth bands.
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
var log: [String] = []
func note(_ s: String) { log.append(s); print(s); try? log.joined(separator: "\n").write(toFile: out + "/info.txt", atomically: true, encoding: .utf8) }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let size = NSSize(width: 900, height: 700)
let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
let view = ARView(frame: NSRect(origin: .zero, size: size))
window.contentView = view
window.makeKeyAndOrderFront(nil)

let anchor = AnchorEntity(world: .zero)
func box(_ w: Float, _ h: Float, _ d: Float, _ x: Float, _ y: Float, _ z: Float, _ c: NSColor) {
    let e = ModelEntity(mesh: .generateBox(width: w, height: h, depth: d), materials: [SimpleMaterial(color: c, roughness: 0.8, isMetallic: false)])
    e.position = SIMD3(x, y + h / 2, z)
    anchor.addChild(e)
}
let white = NSColor(white: 0.92, alpha: 1)
box(6, 0.1, 6, 0, -0.1, 0, NSColor(white: 0.62, alpha: 1))      // floor
box(6, 2.6, 0.1, 0, 0, -3, white)                                // back wall
box(0.1, 2.6, 6, -3, 0, 0, white)                                // left wall
box(1.3, 0.9, 0.5, -1.6, 0, -2.7, NSColor(white: 0.86, alpha: 1)) // cabinet against the back wall
box(1.4, 0.05, 0.8, 0.6, 0.72, -1.3, NSColor(red: 0.55, green: 0.38, blue: 0.24, alpha: 1))   // table top
for (x, z) in [(Float(-0.05), Float(-1.65)), (1.25, -1.65), (-0.05, -0.95), (1.25, -0.95)] { box(0.05, 0.72, 0.05, x, 0, z, NSColor(white: 0.15, alpha: 1)) }
let ball = ModelEntity(mesh: .generateSphere(radius: 0.3), materials: [SimpleMaterial(color: NSColor(red: 0.4, green: 0.5, blue: 0.42, alpha: 1), roughness: 0.7, isMetallic: false)])
ball.position = SIMD3(-1.9, 0.3, -1.2)
anchor.addChild(ball)
let sun = DirectionalLight()
sun.light.intensity = 2600
sun.look(at: .zero, from: SIMD3(2.5, 4, 3), relativeTo: nil)
anchor.addChild(sun)
let cam = PerspectiveCamera()
cam.camera.near = 0.05
cam.look(at: SIMD3(-0.8, 0.7, -2), from: SIMD3(2.4, 1.7, 2.6), relativeTo: nil)
anchor.addChild(cam)
view.scene.addAnchor(anchor)
view.environment.background = .color(NSColor(white: 0.78, alpha: 1))

let fx = PostFX()
var described = false
/// The pass, plus a one-off description of what RealityKit hands it (formats, projection): the facts the shader relies on.
func callback(_ fx: PostFX) -> (ARView.PostProcessContext) -> Void {
    { c in
        if !described {
            described = true
            let p = c.projection
            note("color \(c.sourceColorTexture.pixelFormat.rawValue) \(c.sourceColorTexture.width)x\(c.sourceColorTexture.height) usage \(c.sourceColorTexture.usage.rawValue)")
            note("target \(c.targetColorTexture.pixelFormat.rawValue) usage \(c.targetColorTexture.usage.rawValue)")
            note("depth \(c.sourceDepthTexture.pixelFormat.rawValue) \(c.sourceDepthTexture.width)x\(c.sourceDepthTexture.height) usage \(c.sourceDepthTexture.usage.rawValue)")
            note("projection c0 \(p.columns.0) c1 \(p.columns.1) c2 \(p.columns.2) c3 \(p.columns.3)")
            note("apple2 \(c.device.supportsFamily(.apple2)) device \(c.device.name)")
        }
        fx.process(c)
    }
}

func save(_ name: String, then next: @escaping () -> Void) {
    view.snapshot(saveToHDR: false) { image in
        if let image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: out + "/" + name + ".png"))
            note("saved \(name) \(rep.pixelsWide)x\(rep.pixelsHigh)")
        } else {
            note("no picture for \(name)")
        }
        next()
    }
}
func after(_ seconds: Double, _ work: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work) }

after(60) { note("gave up after a minute"); exit(2) }
after(3) {
    save("1-plain") {
        guard let device = MTLCreateSystemDefaultDevice() else { note("no Metal device"); exit(1) }
        fx.prepare(device: device)
        note("shader ready \(fx.ready) \(fx.error ?? "")")
        view.renderCallbacks.postProcess = callback(fx)
        after(2.5) {
            save("2-finished") {
                var s = fx.settings; s.debug = 1; fx.settings = s
                after(1.5) {
                    save("3-occlusion") {
                        var s = fx.settings; s.debug = 2; fx.settings = s
                        after(1.5) {
                            save("4-depth") {
                                note("frames \(fx.frames)")
                                exit(0)
                            }
                        }
                    }
                }
            }
        }
    }
}
app.run()
