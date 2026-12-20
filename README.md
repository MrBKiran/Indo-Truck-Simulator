# Indo Truck Simulator

An original, unbranded Indian truck-driving simulator prototype for Godot 4.8 (GDScript, Compatibility renderer), built for low-end laptops. It was first called "India by Truck", and its design notes still use that name. It is early, and honestly rough to look at: there are two scenes, both made from simple low-poly shapes.

* **The practice yard (Phase 1).** A fictional yard with a loading bay, a toll and a delivery. It has a driving model, collision, a right-hand-drive cab, axle-load checks, rupee accounting in whole paise and recoverable saves.
* **The NH 48 pilot (Phase 2).** A 3.65 km stretch of the real NH 48 near Sira, Karnataka, built from OpenStreetMap roads and SRTM elevation by an offline pipeline. It has two carriageways with left-hand traffic, bridges with a road passing under one, a median barrier, one junction with a slip road to a roadside service facility (a fictional dhaba), signs, markings, terrain and tree and pole scenery, all streamed in 250 m cells.

Everything that is not map data (truck numbers, money, speeds, road widths, signs, markings, the dhaba) is a game design value, not a measurement of anything real. No manufacturer data is used.

## What has and has not been verified

* **Measured by the test suites** (see below): the compiled map matches its recorded source files, every road edge connects and joins at consistent heights, carriageways keep left and stay inside the game's 3.5 % gradient limit over 30 m, a truck can be driven end to end in both directions on the autopilot without leaving the road, a missed turn has a legal route back, a bridge deck and the road beneath it stay separate, and streaming never holds more than 49 cells.
* **Not verified by anyone:** that the map matches the road as it is today. The data is a snapshot of OpenStreetMap taken on 2026-12-20, and no person has compared it with the ground. `map/nh48_sira/VERIFY.txt` lists the 21 checks that passed and the 6 items still marked for human review. The dhaba is placed from OpenStreetMap geometry only. Chainage (kilometre stones) cannot be verified from this data. The extract contains no toll plaza.
* **Not tested:** the controller on real hardware, handling feel (nobody has played it), and anything on a computer other than the development laptop.

## Open on Windows

**Option A: the build.** When a build is published it will be on the repository's Releases page as `IndoTruckSimulator-windows-x86_64.zip`: extract it and run `IndoTruckSimulator.exe`. The build is unsigned, so Windows SmartScreen may ask you to confirm. Click inside the window to give it keyboard focus.

**Option B: from source.**

1. Download the standard [Godot 4.8 editor for Windows](https://godotengine.org/download/windows/) (x86_64) and extract it.
2. In the Project Manager click **Import**, choose this folder's `project.godot`, then open it. The Compatibility renderer is already selected.
3. Press **F5**. Click inside the game window to give it keyboard focus.

No Python, Blender, .NET, map download or internet connection is needed to play. Python 3 (standard library only) is needed only to rebuild the map or run the map tests.

## Controls

The game starts in the practice yard. Press **N** to go to the NH 48 road and **N** again to come back.

| Keyboard | Controller (standard pad) | Action |
| --- | --- | --- |
| W / Up | Right trigger | Throttle |
| S / Down | Left trigger | Brake (the air brakes take a quarter of a second to build up) |
| A, D / Left, Right | Left stick | Steer (the lock shrinks as you go faster) |
| R | Y | Reverse, only when stopped |
| Space | B | Parking brake |
| C | Right bumper | Chase, right-hand cab and overhead views |
| Z (hold) | Left bumper | Rear view |
| N | | Switch between the yard and the NH 48 road |
| F3 | | Frame-time monitor |
| F4 | | Wet or dry road |
| G | | Switch 1280 × 720 and 960 × 540 |
| B | | 35-second graphics test |
| Esc | Start | Cancel a test, close a panel or exit |

**Yard only:** Enter (A) loads, unloads and gets paid; `,` and `.` move the load; K saves, L loads the slot, F9 loads the autosave; Tab starts a new run.

**NH 48 road only:** 1 puts you at the start of the northbound carriageway facing Chitradurga, 2 at the southbound start facing Tumakuru, 3 on the northbound carriageway before the dhaba exit. **X** (controller X) starts or stops the autopilot, which follows the route to the end of the carriageway and stops; any pedal or steering input takes over. **T** switches the cargo between empty and 8,000 kg. **F1** shows the map credits.

The controller layout is in `core/controls.gd`. It has not been tested on real controller hardware.

## The NH 48 pilot

Press **N**, then **3**, and drive north. A slip road takes you off the northbound carriageway to the dhaba (the route from the start of the carriageway is about 2 km). The facility has an entry road, an aisle with angled bays and an exit road. The bays are park-only: there is nothing to load or buy yet. Pressing **2** puts you on the other carriageway. Both carriageways are one-way, so there is no way across the median except by the two turn-around roads at the ends. The HUD shows the compass heading, the road's gradient under the truck and its height in metres.

What you will see: the carriageway names are real (NH 48 toward Chitradurga or toward Tumakuru), the signs and markings are English only and follow a simple original design, and the road beside a bridge is walled by a parapet you cannot drive through. Roads that end inside the pilot area are closed by a barrier and a ROAD CLOSED board. Real brand names from the map data (fuel stations, restaurants) are deliberately not shown.

### How the map is made

```
OpenStreetMap (Overpass API) ─┐
SRTM elevation tile ──────────┼─►  tools/map/compile_corridor.py  ─►  map/nh48_sira/{map.json, manifest.json,
corridor config (JSON) ───────┘    (offline, standard library)          verification.json, VERIFY.txt, credits.txt}
```

The compiler refuses to run if either raw file differs from the digests recorded in `provenance.json`, and it produces byte-identical output on every run. The game refuses to load `map.json` if its SHA-256 differs from the one in `manifest.json`. The compiled map is split into 250 m cells at runtime. A worker thread builds the road mesh, terrain and collision for the cells around the truck and frees the ones left behind. The whole map is never in memory at once.

The raw downloads are not in this repository (they are about 11 MB). `tools/map/corridors/nh48_sira_raw_provenance.json` records where they came from, when, and their SHA-256 digests. To rebuild the map yourself, download the same data and run:

```sh
python -I tools/map/compile_corridor.py --config tools/map/corridors/nh48_sira.json --raw <folder with the raw files> --out map/nh48_sira
```

### Licences and attribution

* Map data © OpenStreetMap contributors, available under the [Open Database Licence](https://www.openstreetmap.org/copyright). The game shows this on screen and under **F1**. The compiled map in `map/nh48_sira/` is a derived database and stays under the ODbL.
* Elevation: SRTM 1 arc-second data (NASA/USGS, public domain) as served by the AWS Terrain Tiles dataset.
* Made with the [Godot Engine](https://godotengine.org/license/) (MIT licence).
* The game's own code, truck, yard, signs and the "RAAHI DHABA" are original and fictional.

## Make your first delivery (yard)

1. You start parked inside the yellow loading bay A. The top bar shows where the load would sit on the deck and what each axle would carry. The default (3.50 m behind the front axle) is legal.
2. Optional: press **.** to slide the load toward the back or **,** toward the front. At 4.50 m the rear axle is over its 11,000 kg limit and **Enter** refuses to load. Move it forward again.
3. Press **Enter** once to load. Press **Space** to release the parking brake. Hold **W** and drive along the left lane. **A** and **D** steer. The truck is automatic.
4. Drive through the toll plaza near the middle. A fictional INR 180 is charged once to your employer, not to you. Cones and barrels are hit-able: cones fall over, barrels and walls stop you and cause damage.
5. Release **W** and hold **S** when the distance shown to bay B drops to about 13 metres (a loaded truck needs about 12 m to stop from the yard's 40 km/h limit). The green rectangle should contain the whole truck. Straighten the truck, stop, press **Space**, then **Enter** to unload. The delivery pays INR 900 to your wallet once. Pressing **Enter** again pays nothing.

### The cab

The right-hand-drive cab shows pillars, mirror housings, a speedometer, a tachometer, fuel and rear-axle load gauges, parking, reverse, slip, load, fuel and damage lamps, and a steering wheel that turns with your steering. The mirrors are frames only. Live mirror images would need a second camera, which this laptop cannot afford yet, so use **Z** for a rear view.

### Money, jobs and saves

* Money is stored as whole paise. The wallet in the top bar is your driver account. Tolls are posted to the employer, not to the driver. In owner mode (not selectable yet) both go to the owner's account.
* Every job has a stable ID (`J01`). Every payment and toll has an event ID such as `J01/payment` or `J01/Y1/01`. The ledger ignores a repeat of an event it has already recorded, so a delivery pays once and a toll is charged once per passage.
* **K** writes `yard.json`. It is checksummed, versioned and written through a temporary file, and the previous save is kept as `yard.json.bak`. If the main file is damaged the game restores from the backup. A save that has been edited into an impossible state is rejected and the running game is left alone.
* The game autosaves to `autosave.json` after loading, paying and tolls. **F9** loads it.
* Save files are in `%APPDATA%\IndiaByTruckYard` (press **Win + R** and paste that path). The folder keeps its old name so that earlier saves are still found.

## Measure the graphics settings

Plug in your laptop and keep the game in focus. Press **B** for a 35-second automatic drive (in the yard, or along the NH 48 pilot in the road scene). The game warms up for five seconds, then measures the next 30. Press **G** to switch to 960 × 540 and press **B** again. **F3** shows average, p95 and maximum frame time over the last 120 frames, draw calls and memory.

From the command line (the window must be visible, so do not use `--headless`). The road benchmark drives the scripted autopilot; `highway` starts on the long carriageway instead of at the junction:

```sh
godot --path . --script res://tools/bench_runner.gd            # yard, 720p
godot --path . --script res://tools/bench_runner.gd -- low     # yard, 540p
godot --path . --script res://tools/road_bench.gd              # NH 48 junction, 720p
godot --path . --script res://tools/road_bench.gd -- highway   # NH 48 long carriageway
godot --path . --script res://tools/road_bench.gd -- low highway
```

### What was measured

Measured on 2026-12-20 on the development laptop: Intel Core i7-6500U, Intel HD Graphics 520, 11.9 GB RAM, Windows 10, on AC power with the Balanced plan, Godot 4.8 Compatibility renderer (which on this PC runs through ANGLE and Direct3D 11). Vsync is off, so frame rate is not capped. Chrome and other apps were open. The target is 30 fps; every run below is far above it, but **the scenes are small and the numbers swing a lot from run to run on this laptop**, so read them as a range, not a promise.

| Scene | Resolution | Runs: avg fps | Median ms | p99 ms | Worst frame ms | Frames over 33 ms |
| --- | --- | --- | --- | --- | --- | --- |
| Practice yard | 1280 × 720 | 134.7, 114.1, 123.4 | 7.2, 9.2, 8.9 | 13.2, 11.0, 10.9 | 44.7, 28.9, 18.5 | 3, 0, 0 |
| Practice yard, rerun on an idle machine | 1280 × 720 | 192.7, 173.9, 128.7 | 5.1, 5.3, 8.1 | 7.0, 10.1, 11.0 | 10.9, 15.1, 21.3 | 0, 0, 0 |
| Practice yard | 960 × 540 | 185.9, 140.3, 149.8 | 5.0, 7.0, 6.3 | 10.0, 10.3, 10.6 | 15.9, 19.3, 19.3 | 0, 0, 0 |
| NH 48, at the junction | 1280 × 720 | 151.3, 130.3, 141.9 | 6.2, 6.7, 6.4 | 13.6, 16.8, 15.5 | 311.7, 26.5, 26.9 | 1, 0, 0 |
| NH 48, at the junction | 960 × 540 | 168.5 | 5.8 | 8.7 | 13.4 | 0 |
| NH 48, long carriageway | 1280 × 720 | 163.6, 166.9, 162.4, 150.1 | 5.8, 5.8, 5.9, 6.1 | 10.8, 8.7, 10.4, 13.2 | 40.4, 35.5, 32.1, 36.1 | 1, 1, 0, 1 |
| NH 48, long carriageway | 960 × 540 | 117.2, 174.1 | 8.1, 5.5 | 15.1, 9.6 | 45.9, 35.4 | 1, 1 |

* **Yard against the Phase 1 baseline** (186.3, 185.4, 182.2 fps at 720p; 197.4, 209.5, 204.0 at 540p): the first batch of runs after the Phase 2 changes was lower, and the idle rerun with identical code ranged from 128.7 to 192.7 fps. So the spread on this laptop is about as large as the difference, and these runs do not show that Phase 2 made the yard slower, but they cannot prove it made no difference either.
* **NH 48 scenes**, scripted autopilot drive of the whole pilot, 30 s measured after 5 s of warm-up. 97 to 104 draw calls on average (peak 116), 30,900 to 32,700 triangles on average (peak 39,654), 64 to 66 MB static memory, 30 road cells loaded at a time. The physics step averaged 0.76 to 1.68 ms (worst 5.46 ms). A worker-thread cell build took up to 22.4 ms and the main-thread part of a cell swap up to 7.2 ms. One 311.7 ms frame in the first junction run is unexplained (it did not repeat in later runs).
* Over two sessions the long-carriageway run has ranged from 85 to 167 fps. I do not know why; it is probably the laptop's power and heat state.
* Not measured: traffic, weather, a busy city, a longer map, a cold start, anything with real art, or any other computer.

## Run the automated checks

```sh
.\run_tests.ps1
```

Use `-Godot <path>` if the console executable is not on your PATH. It runs:

* `tests.gd`, the starter's 17 checks.
* `tests_phase1.gd`, 131 checks: axle overload, cargo-dependent acceleration, braking distance, steering, collision, ledger idempotence, duplicate delivery payment, duplicate toll deduction, owner and employee accounts, save and load integrity, real-distance against compressed-distance timing, input actions and the yard scene.
* `tests_phase2.gd`, 105 checks on the compiled map: data contract and licences, tampering refusal, ground and left-hand traffic, bridge decks and the road beneath, gradients, routing (including hairpin-aware missed-turn routes), mesh winding and seams, the collision grid against brute force, driving both carriageways end to end, the junction and the dhaba, impacts with the median, a closure and a parapet, streaming and the road scene's keys.
* `acceptance.py` (7) and `acceptance_phase1.py` (5): independent reference calculations that use no game code.
* `tools/map/` Python tests (34): geodesy, DEM and alignment helpers, and the pipeline itself (the compiler is run twice and must produce identical bytes, the shipped map must equal a fresh compile, and tampered input must be refused). The compile tests are skipped, not passed, when the raw downloads are not present.

The tests run without a window, so they check rules and scene state, not how the game looks or how fast it renders.

## Project map

| Path | What it is |
| --- | --- |
| `yard.gd`, `art.gd`, `cab_hud.gd`, `drive.gd` | The practice yard: scene, geometry, cab, delivery rules. |
| `road.gd`, `road.tscn` | The NH 48 road scene, HUD and input. |
| `core/vehicle.gd`, `core/vehicle_spec.gd` | Driving model: torque curve, automatic gearbox, traction, braking, steering, body motion. |
| `core/road_map.gd` | Loads and checks a compiled map; surface lookup; one-way routing with hairpin costs; drive plans. |
| `core/road_mesh.gd`, `core/road_mat.gd`, `core/road_stream.gd`, `core/road_ground.gd` | Road and terrain meshes per cell, the road texture, background streaming, the truck's contact with the ground. |
| `core/autodrive.gd`, `core/collision.gd` | The autopilot (pure pursuit); box collision with a grid broad phase. |
| `core/axle.gd`, `core/ledger.gd`, `core/money.gd`, `core/contract.gd`, `core/toll.gd`, `core/economy.gd`, `core/business_clock.gd` | Axle loads, paise accounting, the job state machine, game time. |
| `core/save_store.gd`, `core/controls.gd`, `core/data.gd` | Save files, input actions, JSON loading. |
| `data/*.json` | Truck, job, toll and yard numbers (fictional design targets). |
| `map/nh48_sira/` | The compiled pilot map, its manifest, verification report and credits. |
| `tools/map/` | The offline pipeline and its tests. |
| `tools/` | Benchmark and screenshot helpers. |

When you export the game, include `*.json` and `*.txt` or the `data` and `map` folders will be incomplete. `export_presets.cfg` already does this.

## Known limitations

* The road is 3.65 km long and nearly flat (the steepest 30 m is about 3.4 %). There is no traffic, weather, day and night, toll plaza, fuel stop, GPS or contract on the road yet.
* The dhaba can be driven through but does nothing. Angled bays are park-only.
* The autopilot's route after a missed turn contains a sharp (up to 85°) local turn that is fine for a truck here but has not been judged by a driver.
* Where a side road runs alongside the carriageway at a slightly different height, the truck's height can step by about 0.12 m for a few frames (seen at one southbound side road). The grade it reports can be a few percent off for a few metres at joints.
* The map is an unreviewed snapshot (see above). Signs are English only. Mirrors are frames, not live images. Wipers, headlights and indicators are not modelled.
* The driving numbers are plausible design targets, not measurements of any real vehicle.
* Frame times were measured only on the development laptop, on small scenes, with a scripted drive.

## What comes next

Phase 3: a first complete delivery on the road (contract, warehouse, dhaba stop, fuel, toll, light traffic, day and night, basic weather, GPS guidance). Use **section 36** of `India_by_Truck_Godot_Claude.md` for the next development request.
