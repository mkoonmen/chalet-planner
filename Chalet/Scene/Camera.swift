import Foundation
import simd

/// The camera in apartment inches. Orbit views circle a target; look-around views stand at an eye point.
struct CamState: Equatable {
    var target: SIMD3<Double>
    var dist: Double
    var yaw: Double      // radians; 0 = camera on the front (+z) side
    var pitch: Double    // radians; up from level
    var fov: Double      // vertical, degrees
    var lookAround: Bool
    var eye: SIMD3<Double>
    var plan: Bool

    static func dir(_ yaw: Double, _ pitch: Double) -> SIMD3<Double> {
        SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
    }

    var eyePoint: SIMD3<Double> { lookAround ? eye : target + CamState.dir(yaw, pitch) * dist }
    var lookPoint: SIMD3<Double> { lookAround ? eye - CamState.dir(yaw, pitch) * 6 : target }

    static func orbit(from pos: SIMD3<Double>, at look: SIMD3<Double>, fov: Double) -> CamState {
        let v = pos - look, d = simd_length(v), n = v / d
        return CamState(target: look, dist: d, yaw: atan2(n.x, n.z), pitch: asin(max(-1, min(1, n.y))), fov: fov, lookAround: false, eye: pos, plan: false)
    }

    static func standing(at pos: SIMD3<Double>, looking look: SIMD3<Double>, fov: Double) -> CamState {
        let v = pos - look, n = v / simd_length(v)
        return CamState(target: look, dist: 6, yaw: atan2(n.x, n.z), pitch: asin(max(-1, min(1, n.y))), fov: fov, lookAround: true, eye: pos, plan: false)
    }

    static func plan(_ floor: Floor) -> CamState {
        let y = floor == .loft ? Plan.loftFloor : 0
        return CamState(target: SIMD3(105, y, floor == .loft ? 66 : 118), dist: floor == .loft ? 640 : 760, yaw: 0,
                        pitch: 89.5 * .pi / 180, fov: 40, lookAround: false, eye: .zero, plan: true)
    }

    func mix(_ b: CamState, _ t: Double) -> CamState {
        let s = t * t * (3 - 2 * t)
        func ang(_ a: Double, _ c: Double) -> Double {
            var d = (c - a).truncatingRemainder(dividingBy: 2 * .pi)
            if d > .pi { d -= 2 * .pi }
            if d < -.pi { d += 2 * .pi }
            return a + d * s
        }
        var out = b
        out.target = target + (b.target - target) * s
        out.dist = dist + (b.dist - dist) * s
        out.yaw = ang(yaw, b.yaw)
        out.pitch = pitch + (b.pitch - pitch) * s
        out.fov = fov + (b.fov - fov) * s
        out.eye = eyePoint + (b.eyePoint - eyePoint) * s
        return out
    }
}

struct ViewPreset: Identifiable {
    let id: String
    let label: String
    let symbol: String
    let roof: Bool
    let loft: Bool?
    let cam: CamState
}

enum Views {
    static let LF = Plan.loftFloor
    static let all: [ViewPreset] = [
        ViewPreset(id: "planMain", label: "Plan: main", symbol: "square.grid.3x3", roof: false, loft: false, cam: .plan(.main)),
        ViewPreset(id: "planLoft", label: "Plan: loft", symbol: "square.grid.3x3.topleft.filled", roof: false, loft: true, cam: .plan(.loft)),
        ViewPreset(id: "outside", label: "Whole unit", symbol: "house", roof: false, loft: nil,
                   cam: .orbit(from: SIMD3(-307, 540, 874), at: SIMD3(116, 20, 185), fov: 40)),
        ViewPreset(id: "living", label: "Living room", symbol: "sofa", roof: true, loft: true,
                   cam: .standing(at: SIMD3(92, 60, 96), looking: SIMD3(150, 42, 236), fov: 80)),
        ViewPreset(id: "kitchen", label: "Kitchen", symbol: "refrigerator", roof: true, loft: true,
                   cam: .standing(at: SIMD3(52, 60, 74), looking: SIMD3(190, 42, 44), fov: 78)),
        ViewPreset(id: "dining", label: "Dining", symbol: "fork.knife", roof: true, loft: true,
                   cam: .standing(at: SIMD3(84, 60, 178), looking: SIMD3(58, 42, 0), fov: 78)),
        ViewPreset(id: "stairs", label: "Stairs", symbol: "stairs", roof: true, loft: true,
                   cam: .standing(at: SIMD3(58, 56, 208), looking: SIMD3(168, 66, 112), fov: 84)),
        ViewPreset(id: "loft", label: "Loft", symbol: "bed.double", roof: true, loft: true,
                   cam: .standing(at: SIMD3(166, LF + 46, 121), looking: SIMD3(40, LF + 66, 138), fov: 86)),
        ViewPreset(id: "bed", label: "Bed", symbol: "bed.double.fill", roof: true, loft: true,
                   cam: .standing(at: SIMD3(126, LF + 58, 104), looking: SIMD3(50, LF + 20, 26), fov: 80)),
        ViewPreset(id: "loft2", label: "Loft, other way", symbol: "desktopcomputer", roof: true, loft: true,
                   cam: .standing(at: SIMD3(10, LF + 60, 112), looking: SIMD3(160, LF + 38, 52), fov: 78)),
        ViewPreset(id: "setting", label: "Neighborhood", symbol: "map", roof: false, loft: nil,
                   cam: .orbit(from: SIMD3(-1500, 2100, 3100), at: SIMD3(105, 0, 250), fov: 40)),
        ViewPreset(id: "patio", label: "Patio and shed", symbol: "tree", roof: false, loft: nil,
                   cam: .orbit(from: SIMD3(400, 250, 640), at: SIMD3(118, 30, 262), fov: 40))
    ]
    static func preset(_ id: String) -> ViewPreset { all.first { $0.id == id } ?? all[2] }
}

/// Where the sun is for a date and clock time on eastern Long Island.
enum SunPath {
    static let latitude = 40.83, longitude = -72.70

    /// Returns elevation and compass azimuth (0 = north, 90 = east), both in degrees.
    static func position(on date: Date, minutes: Double) -> (elevation: Double, azimuth: Double) {
        let cal = Calendar(identifier: .gregorian)
        let n = Double(cal.ordinality(of: .day, in: .year, for: date) ?? 172)
        let b = 2 * Double.pi / 365 * (n - 81)
        let decl = 23.44 * sin(b) * .pi / 180
        let eot = 9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b)
        let tz = Double(TimeZone(identifier: "America/New_York")?.secondsFromGMT(for: date) ?? -18000) / 3600
        let solar = minutes + 4 * (longitude - 15 * tz) + eot
        let h = (solar / 4 - 180) * .pi / 180
        let phi = latitude * .pi / 180
        let el = asin(sin(phi) * sin(decl) + cos(phi) * cos(decl) * cos(h))
        let azSouth = atan2(sin(h), cos(h) * sin(phi) - tan(decl) * cos(phi))
        var az = azSouth * 180 / .pi + 180
        if az >= 360 { az -= 360 }
        return (el * 180 / .pi, az)
    }

    /// Unit vector toward the sun in apartment space, given which way the front window faces.
    static func toward(elevation: Double, azimuth: Double, frontFaces: Double) -> SIMD3<Double> {
        let rel = (azimuth - frontFaces) * .pi / 180, el = elevation * .pi / 180
        return SIMD3(-sin(rel) * cos(el), sin(el), cos(rel) * cos(el))
    }
}
