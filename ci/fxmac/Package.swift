// swift-tools-version:5.9
// A tiny Mac program that runs the app's finishing shader (Chalet/Scene/PostFX.swift) inside a real RealityKit view and
// saves what comes out. The iPhone Simulator can't run RealityKit postprocessing at all, so this is how the pass is
// checked on real RealityKit before it ships. Built and run by ci/fxmac.sh.
import PackageDescription
let package = Package(
    name: "fxmac",
    platforms: [.macOS(.v15)],
    targets: [.executableTarget(name: "fxmac", path: "Sources/fxmac")],
    swiftLanguageVersions: [.v5]
)
