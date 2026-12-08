# Chalet Planner (iPhone)

Michael's planner for The Chalet (move-in Dec 15, 2026): the approved 3D model of the unit with his furniture in it.

## What it does
- **3D and plan views** of both floors; tap a piece, drag it, twist with two fingers to turn it. Pieces snap flush to walls and furniture (with a tap of haptic), and an outline turns red when something bumps. Plan views show each room's name, inside size and how much of its floor is still clear (`FitReport.openFloor`); tap a label to fly into that room. Removing a piece shows an Undo banner.
- **Tables bring their chairs**: a table or desk moves and turns together with the chairs tucked under it (`Rules.followers`); drag a chair by itself to pull it out.
- **Nudge**: the arrows beside each clear-space distance on a piece's card move it 1″ at a time.
- **Real surfaces** (`Chalet/Scene/MeshLibrary.swift`, `tools/make_real_textures.py`): fabric, velvet, leather, wood, carpet, wall paint, asphalt, grass, shingles and concrete are real scanned materials from Poly Haven (CC0): the scan's weave, grain and relief (`Model/a_<class>.jpg` with its own colour divided out, `n_<class>.jpg`), tinted with each piece's colour. The dining table top is a honed marble slab, tile floors have recessed grout, the rug is a woven rug, a TV that's off is black glass, and plain painted or laminate surfaces are satin instead of chalk-flat. Every piece sits on a soft contact shadow (`Model/shadow.png`).
- **Realistic shading** (`Chalet/Scene/PostFX.swift`; More > Plain shading switches it off): after RealityKit draws each frame, a GPU pass adds ambient occlusion (the soft darkening where walls meet, under furniture and in corners: worked out from the frame's depth at half size, smoothed, laid over the picture) and a light photographic grade (a little contrast, warmth and a faint vignette). The shader is compiled from source at launch, so a problem with it can't stop the app; `RenderTests` runs it on a made-up scene. Never used in AR, and never in the iPhone Simulator (RealityKit postprocessing doesn't exist there: setting the callback stops the app), so Simulator screenshots show the plain picture. On a phone the first try is guarded: if the app is ever opened after a try that didn't get as far as a second of frames, the pass stays off until More > Realistic shading asks for it again.
- **Checking the look on real RealityKit** (`ci/fxmac/`, `ci/fxmac.sh`, `.github/workflows/fx.yml`): push to the `fx` branch and a Mac runner builds a small Mac program from the app's own `MeshLibrary`, `PostFX`, `Camera` and model code, draws the real rooms in a RealityKit view with the app's light, and saves each view plain and finished to the `fx-results` branch (about five minutes). This is the reference for how the phone looks: the Simulator draws the same settings about a third darker and can't run the pass. `Harness.swift` mirrors the light set up in `SceneController` (`updateSun`, `envExponent`); change both together. `FX_IN` / `FX_OUT` in `ci/fxmac.sh` try other light levels.
- **Finer furniture** (`tools/pieces.js`): cylinders and balls have enough sides to read as round, and every furniture box has a narrow eased edge whose normals blend across it, so edges catch the light. The room itself (the approved model) is built before these apply and is byte-for-byte the same. `tools/export_model.py` keeps each piece's shipped outline and centre when a finer mesh moves them by less than half an inch, so the layout rules and saved layouts don't shift.
- **Clear space**: blue lines with measurements from the selected piece to the nearest wall or furniture on all four sides.
- **Tape measure**: tap two spots on the floor.
- **Outlets & wiring**: every outlet, jack and switch from the move-in photos, drawn on the walls. Each plug-in piece gets a cord to its nearest outlet (red past a 6 ft cord) and every outlet shows its load against a 15 amp circuit.
- **Sun**: time-of-day slider and season, with real sun angles for eastern Long Island and the direction the front window faces. Lamps come on after sunset.
- **Shopping & budget**: add a real product with its exact size, price and link; it appears in 3D at that size. Totals against a budget.
- **Layouts**: save copies to try ideas, undo/redo, export/import as JSON.
- **AR**: full size in the real Chalet (tap the two front corners to line it up), one piece at real size anywhere, or a dollhouse on a table.
- **The real setting** (32 Winding Path, from the satellite view): neighbour units on both rows, golf green and bunkers, trees, parking lot, road. The Sun panel's "Front window and patio face" switch (golf course / parking lot) turns the surroundings and the sun.
- **Walk**: joystick walk-through at eye height (5′ 4″), no walking through walls or furniture, upstairs/downstairs.
- **Fit check** (`Chalet/Model/FitCheck.swift`): front door swing, bottom of the stairs, baseboard heater and wall AC clearance, loft headroom, cords, outlet loads, room behind the chairs at tables and desks (30″ needed), standing room at both closets, whether each piece gets through the front door and up the stairs (widths are set in the fit check; "Comes apart" on a piece skips it), anything tall standing between the sofa and the TV, TV viewing distance, and the widest walking path between rooms with its narrowest point and what's on either side of it (36″ comfortable, 30″ snug, under 22″ too tight). Paths can be drawn in 3D.
- **Neighborhood** traced from the satellite view: a 15-unit building with Apt 3 near the middle, one-story neighbors, the long lot north of the east end, Winding Path on the east, the angled building to the north-west, woods, and the golf green with two sand traps and the cart path to the south. The front is assumed to face the parking lot (Street View shows the skylights on that side); the Sun panel switches it.
- **Rearrange** (toolbar, `Chalet/Model/Rearranger.swift`): sets up the floor in view as a proper room, working from what each piece is rather than where it's standing, so it also straightens out a floor that's been dragged into a mess. Dining table in the dining area with every dining chair seated around it; sofa on a wall (or as a divider that leaves a 30″ way through) with the TV straight across, coffee table in front and rug under it; shoe cabinet by the door on the stairs side; a desk on a wall with its chair tucked in and room to pull it out (a wall TV above it is raised to clear the monitor, and the name says so); bed headboard on a wall; plants, lamps and side tables along the walls, never in the doorway or in front of a desk (when every wall is taken, the closest clear spot to where the piece was). Cabinets from the move-in plan go back to their own spots; anything already against a wall and clear stays exactly there; wall-hung pieces and the other floor aren't touched. Every design is built with hard checks (no overlaps, a chair only under its own table, 6″ off heaters, clear of the door swing, stair landing and AC), then fit-checked, tidied by the fixer (only the pieces the design moved) and ranked; walkway problems count double and designs far behind the best aren't offered. One arrangement per name is offered (the better of two that differ by a few inches). Next steps through them in a fixed order, numbered the same on every press (table the long way first, then turned); the banner shows the arrangement's name on one line and what it did on the next, and with one arrangement, or none left, it says so. With Michael's furniture the main floor has two (sofa on the end wall, with the table either way) and the loft one: the 9′ 4″ sectional only fits the end wall. `Result.unplaced` lists pieces with no room.
- **Drop spots**: adding a piece, or moving one to the other floor, puts it on the nearest clear floor (`Rules.freeSpot`), never on top of something. A chair counts as tucked under a table or desk up to 16½″ (`Rules.tuckDepth`); pushed further through, it's a bump.
- **Room light and sky** (`Model/room-light.jpg`, `Model/sky.jpg`, made by `tools/make_real_textures.py`): indoors the model is lit by, and reflects, a photographed empty white room with one big window (Poly Haven's `lebombo`, colour mostly taken out, turned so its window is where the Chalet's front window is); the sky out of the windows and over the outside views is a photographed partly cloudy sky (`kloofendal_48d_partly_cloudy_puresky`). `SceneController.envExponent` sets how strongly each lights the scene through the day.
- **Realistic surfaces outside and on walls**: lap siding, asphalt shingles, grass, asphalt, concrete, leaves, bark and eggshell paint (`tools/make_site_textures.py`, classes in `export_native.js` SURF).
- **Real scanned plants and trees** (`Model/real`, `Chalet/Scene/RealModels.swift`): CC0 models from Poly Haven (polyhaven.com; Powered by Poly Haven). `.github/workflows/assets.yml` (push to the `assets` branch) downloads them, trims the potted plants to ~45k triangles as USDZ with Blender, and renders the trees to transparent cut-outs; the app shows trees as merged crossed cards at the spots `export_native.js` records (`manifest.trees`).
  Small pots on furniture (table, bar, bed shelf, desk, corner and shoe cabinets, wall shelves) are a scanned succulent (`potted_plant_04`): the model only carries a marker for each (`Manifest.Unit.pl`: where, how big), and the drawn plant is left out of the export as a ghost so the piece keeps its size. Textures and skies come the same way as models: list them in `ci/assets.json`, push to the `assets` branch, and the files land on `assets-results` (`tex/`, `hdri/`, `real/`); `ci/assets_list.py` writes the full catalogue (`models.txt`, `textures.txt`, `hdris.txt`).
- **Layout ideas** (`Chalet/Model/Ideas.swift`): ready-made alternatives for what sliding can't fix (turn the dining table; desk on the loft end wall; both), each shown with its fit-check result. "Try it" makes a new layout so the current one is kept.
- **Raise or lower on the wall**: wall-mounted pieces (like the loft TV) have a height setting (`lift`, inches) in their details; headroom checks include it.
- **Move-in day** (More › Move-in day, `Chalet/Model/MoveIn.swift`): what to measure first (door and stairs), the order to carry things in (loft first, then the main floor from the far corner back to the door, biggest first), fit warnings per piece, and a checkbox for each (`Piece.placed`).
- **Furniture list** (More › Furniture list): every piece by room with its size and any problem; tap to jump to it. Add furniture has search. A short gesture card shows on first use (More › How to move things brings it back).
- **Accept an issue**: swipe left on a fit-check item ("I'm fine with this") to stop it counting (`Layout.accepted`); it moves to an Accepted list with Restore, and Fix what I can skips it.
- **Outlets hidden by default**: shown from the Outlets sheet or More › Show outlets; selecting something that plugs in shows just its cord and outlet.
- **One-tap fixes** (`Chalet/Model/Fixer.swift`): "Fix it" on an issue, or "Fix what I can" for all of them. A fix slides one piece (or a table with its chairs) by the smallest amount that clears the issue and is only kept if nothing else gets worse. It never turns anything, never pulls furniture off its wall, never moves a piece out of its room or in front of the TV, and only plants move far. Each fix is one undo step.
- **Share**: a dimensioned floor plan PDF of both floors with the piece list and fit check (`PlanPDF.swift`), or a picture of the current view.
- **Picked products**: LIKIMIO Cal king bed, extendable marble dining table and tufted chairs, modelled from the listings' dimension drawings (builders in `tools/pieces.js`).


### The building (tools/export_native.js → site_build)
Matches the satellite and Street View: about 275 ft x 80 ft, 15 units per row, two rows back to back under one
long low ridge down the middle (z = -151). Every third bay (CHALET_BAYS) is a two-story chalet like Michael's,
paired front and back so the tall part runs the whole depth; the rest are one-story units with front-gabled entry
bump-outs (mirrored so entries sit in pairs), white vinyl privacy fences, flue pipes, and gable ends with a storage
bump-out and stovepipe. The surroundings (site_env) are traced at true scale; the app turns them about the middle
of the building (210, 0, -302) when the front faces north.

## Files
```
project.yml             XcodeGen spec (the .xcodeproj is generated, not committed)
Model/                  the 3D model: manifest.json + models.bin + texN.png, plus the surface maps
                        (n_fabric, n_leather, n_wood, n_carpet, n_tile, a_wood, shadow)
tools/                  export_native.js + pieces.js + build_web_model.py: how Model/ was made from the web model
                        (export_native.js also builds the surroundings: site_build + site_env; Model/sky.jpg is the sky,
                        Model/room-light.jpg the indoor light, both from make_real_textures.py)
                        make_real_textures.py: the scanned surface maps, marble, tile, rug, sky and room light (needs the assets-results
                        branch checked out somewhere; numpy, Pillow, opencv-python-headless). make_textures.py and make_site_textures.py
                        are the earlier hand-made maps: only siding, leaf, bark and the contact shadow still come from them.
                        empty_approved_local.html + planner_ui.js: the approved web model that build_web_model.py starts from
                        export_model.py: runs export_native.js in headless Chrome and writes Model/
Chalet/Model            Layout.swift (data), Catalog.swift (parts and sizes), Rules.swift (bumps,
                        clearances, snapping, cords, loads, room sizes, which chairs go with which table),
                        FitCheck.swift (the checks), Fixer.swift (one-tap fixes), PlanPDF.swift,
                        PlannerStore.swift (saving, undo, group moves)
Chalet/Scene            MeshLibrary.swift (builds RealityKit meshes), Camera.swift (views, sun),
                        SceneController.swift (3D view, touches, AR)
Chalet/Views            SwiftUI screens
ChaletTests             RulesTests.swift (layout rules, fit check, fixer), ModelTests.swift (Rearrange on the move-in plan,
                        Michael's Dec 7 screenshot layout, and random messy layouts: furniture dragged anywhere, pieces added,
                        deleted, resized and moved between floors; every press has to come back valid and read as a room)
ci/                     cloud build, tests and Simulator screenshots
```
Measurements are inches: x runs from the sofa wall (0) to the stair side (210), z from the back wall (0) to the front wall (234). The loft floor is 96″ up.

Each material in `Model/manifest.json` can carry a surface class `cl` (fabric, leather, wood, carpet, tile, rug); `MeshLibrary.material` turns that into the roughness, sheen and normal map.

Layouts are saved to `Documents/chalet-layouts.json` (Files › On My iPhone › Chalet). A piece's `flat` field records "comes apart"; a layout's `doorWidth` and `stairWidth` hold the measured openings (defaults 33″ and 30″ until measured).

Launch arguments used by the screenshot script (`ci/shots.sh`): `-view <id>`, `-cam ex,ey,ez,lx,ly,lz`, `-sun HH:MM`, `-select <piece id>`, `-sheet <add|outlets|shop|layouts|ar|fit|tips>`, `-fit 1`, `-walk main|loft`, `-reset` (default furniture), `-start both|fixed|messy|screenshot` (a starting layout; `screenshot` is the Dec 7 mess), `-press main|loft` (the real Rearrange button), `-fixall` (run every fix).

## Building
Every push to `main` runs `.github/workflows/build.yml` on GitHub's macOS runner: it compiles for iPhone, runs the tests, takes Simulator screenshots and pushes the results to the `ci-results` branch.

`.github/workflows/model.yml` is the fast check (about four minutes, Linux): `ci/model.sh` builds `Chalet/Model` (minus the two files that need UIKit/SwiftUI) as a Swift package, runs `ChaletTests/ModelTests.swift` with `CHALET_FUZZ` random layouts in four parallel shards, and pushes `named.txt` (every design considered for the named layouts and how it scored), `fuzzN.txt` and `cases-*.json` (before/after pieces) to the `model-results` branch. It runs on pushes to `main` and to the `model` branch (which doesn't start the Mac build). `Chalet/Model/SimdShim.swift` stands in for Apple's simd there, and `CHALET_MODEL_DIR` tells `Catalog.load()` where `Model/` is.

## Shipping to TestFlight
Push `main` to the `testflight` branch (`git push origin main:testflight`). `.github/workflows/testflight.yml` archives, signs with Apple's cloud signing and uploads to App Store Connect, then writes the result to the `testflight-results` branch.
- App Store Connect app: Chalet Planner (bundle ID `com.michaelkoonmen.chalet`, team T3893TN44X)
- Signing: App Store Connect API key F48B8G39GC ("Chalet Planner cloud builds", Admin). Its .p8 text is the repo secret `ASC_KEY_P8`; never commit it.
- TestFlight internal group "Michael" gets every processed build automatically.
