# Chalet Planner (iPhone)

Michael's planner for The Chalet (move-in Dec 15, 2026): the approved 3D model of the unit with his furniture in it.

## What it does
- **3D and plan views** of both floors; tap a piece, drag it, twist with two fingers to turn it. Pieces snap flush to walls and furniture (with a tap of haptic), and an outline turns red when something bumps.
- **Clear space**: blue lines with measurements from the selected piece to the nearest wall or furniture on all four sides.
- **Tape measure**: tap two spots on the floor.
- **Outlets & wiring**: every outlet, jack and switch from the move-in photos, drawn on the walls. Each plug-in piece gets a cord to its nearest outlet (red past a 6 ft cord) and every outlet shows its load against a 15 amp circuit.
- **Sun**: time-of-day slider and season, with real sun angles for eastern Long Island and the direction the front window faces. Lamps come on after sunset.
- **Shopping & budget**: add a real product with its exact size, price and link; it appears in 3D at that size. Totals against a budget.
- **Layouts**: save copies to try ideas, undo/redo, export/import as JSON.
- **AR**: full size in the real Chalet (tap the two front corners to line it up), one piece at real size anywhere, or a dollhouse on a table.

## Files
```
project.yml             XcodeGen spec (the .xcodeproj is generated, not committed)
Model/                  the 3D model: manifest.json + models.bin + texN.png
tools/                  export_native.js + pieces.js: how Model/ was made from the web model
Chalet/Model            Layout.swift (data), Catalog.swift (parts and sizes), Rules.swift (bumps,
                        clearances, snapping, cords, loads), PlannerStore.swift (saving, undo)
Chalet/Scene            MeshLibrary.swift (builds RealityKit meshes), Camera.swift (views, sun),
                        SceneController.swift (3D view, touches, AR)
Chalet/Views            SwiftUI screens
ChaletTests             layout rule tests
ci/                     cloud build, tests and Simulator screenshots
```
Measurements are inches: x runs from the sofa wall (0) to the stair side (210), z from the back wall (0) to the front wall (234). The loft floor is 96″ up.

Layouts are saved to `Documents/chalet-layouts.json` (Files › On My iPhone › Chalet).

## Building
Every push to `main` runs `.github/workflows/build.yml` on GitHub's macOS runner: it compiles for iPhone, runs the tests, takes Simulator screenshots and pushes the results to the `ci-results` branch.

## Shipping to TestFlight
Push `main` to the `testflight` branch (`git push origin main:testflight`). `.github/workflows/testflight.yml` archives, signs with Apple's cloud signing and uploads to App Store Connect, then writes the result to the `testflight-results` branch.
- App Store Connect app: Chalet Planner (bundle ID `com.michaelkoonmen.chalet`, team T3893TN44X)
- Signing: App Store Connect API key F48B8G39GC ("Chalet Planner cloud builds", Admin). Its .p8 text is the repo secret `ASC_KEY_P8`; never commit it.
- TestFlight internal group "Michael" gets every processed build automatically.
