# Indo Truck Simulator

An original, unbranded Indian truck-driving simulator prototype for Godot 4.8 (GDScript, Compatibility renderer), built for low-end laptops. It was first called "India by Truck", and its design notes still use that name. It is early and deliberately low-poly. A "look pass" after Phase 2 replaced the box-stack truck, the flat cab overlay, the pine trees and the grey toll booths with modelled versions (see **The look pass** below), but it is still a small prototype, not a finished-looking game.

* **The practice yard (Phase 1).** A fictional yard with a loading bay, a toll and a delivery. It has a driving model, collision, a right-hand-drive cab, axle-load checks, rupee accounting in whole paise and recoverable saves.
* **The NH 48 pilot (Phase 2).** A 3.65 km stretch of the real NH 48 near Sira, Karnataka, built from OpenStreetMap roads and SRTM elevation by an offline pipeline. It has two carriageways with left-hand traffic, bridges with a road passing under one, a median barrier, one junction with a slip road to a roadside service facility (a fictional dhaba), signs, markings, terrain and tree and pole scenery, all streamed in 250 m cells.

* **The first delivery on the road (Phase 3).** The NH 48 pilot is now a playable run: two depots, four orders and an empty-return choice, two fictional toll plazas with FASTag lanes, a fuel station, a meal at the dhaba, light traffic, a day and night cycle, basic weather (including rain), GPS route guidance, and versioned saves. It stands for a 120 km haul on a 3.65 km road (see **The first delivery on the road**).

Everything that is not map data (truck numbers, money, speeds, road widths, signs, markings, the dhaba, the depots, the tolls, the traffic and the weather) is a game design value, not a measurement of anything real. No manufacturer data is used.

## What has and has not been verified

* **Measured by the test suites** (see below): the compiled map matches its recorded source files, every road edge connects and joins at consistent heights, carriageways keep left and stay inside the game's 3.5 % gradient limit over 30 m, a truck can be driven end to end in both directions on the autopilot without leaving the road, a missed turn has a legal route back, a bridge deck and the road beneath it stay separate, and streaming never holds more than 49 cells.
* **Not verified by anyone:** that the map matches the road as it is today. The data is a snapshot of OpenStreetMap taken on 2026-12-20, and no person has compared it with the ground. `map/nh48_sira/VERIFY.txt` lists the 21 checks that passed and the 6 items still marked for human review. The dhaba is placed from OpenStreetMap geometry only. Chainage (kilometre stones) cannot be verified from this data. The extract contains no toll plaza.
* **Measured by the Phase 3 suite** (`tests_phase3.gd`): the order, loading, toll, fuel, meal and delivery rules and their books (a repeat Enter or a repeat toll passage never pays or charges twice), the business clock and the 120 km scale, a full A to B delivery driven on the real map, the GPS guidance, the sun and weather models, the traffic rules (no vehicle overlaps another, lane changes, braking behind a slower vehicle) and the road scene's keys, save and load, lamps and rain.
* **Not tested:** the controller on real hardware, handling feel (nobody has played it), how the weather and traffic feel to drive in, and anything on a computer other than the development laptop. The weather follows a monthly table written for the game, not a climate record, and the traffic mix is a design choice, not survey data.

## Open on Windows

**Option A: the build.** When a build is published it will be on the repository's Releases page as `IndoTruckSimulator-windows-x86_64.zip`: extract it and run `IndoTruckSimulator.exe`. The build is unsigned, so Windows SmartScreen may ask you to confirm. Click inside the window to give it keyboard focus.

**Option B: from source.**

1. Download the standard [Godot 4.8 editor for Windows](https://godotengine.org/download/windows/) (x86_64) and extract it.
2. In the Project Manager click **Import**, choose this folder's `project.godot`, then open it. The Compatibility renderer is already selected.
3. Press **F5**. Click inside the game window to give it keyboard focus.

No Python, Blender, .NET, map download or internet connection is needed to play. Python 3 (standard library only) is needed only to rebuild the map or run the map tests.

## Controls

The game starts in the practice yard. Press **N** to go to the NH 48 road and **N** again to come back.

The screen is clean by default: the title, FPS, speed, wallet and controls panels are hidden, and only a small "H Show the info panels" reminder, short event messages (loading, tolls, damage) and the map credit remain. Press **H** whenever you want the panels; the yard's job instructions and your wallet are in them. **F3** still shows the frame-time panel on its own, and the **B** test turns the panels on while it runs because its countdown is in them. In the driver's seat the speedometer and gauges are on the dashboard anyway.

| Keyboard | Controller (standard pad) | Action |
| --- | --- | --- |
| W / Up | Right trigger | Throttle |
| S / Down | Left trigger | Brake (the air brakes take a quarter of a second to build up) |
| A, D / Left, Right | Left stick | Steer (the lock shrinks as you go faster) |
| R | Y | Reverse, only when stopped |
| Space | B | Parking brake |
| C | Right bumper | Chase, right-hand cab and overhead views |
| Z (hold) | Left bumper | Rear view |
| H | Left stick click | Show or hide the info panels (title, heading, speed, wallet, controls, FPS) |
| N | | Switch between the yard and the NH 48 road |
| F3 | | Frame-time monitor |
| F4 | | Wet or dry road |
| G | | Switch 1280 × 720 and 960 × 540 |
| B | | 35-second graphics test |
| Esc | Start | Cancel a test, close a panel or exit |

**Yard only:** Enter (A) loads, unloads and gets paid; `,` and `.` move the load; K saves, L loads the slot, F9 loads the autosave; Tab starts a new run.

**NH 48 road only:**

| Keyboard | Controller | Action |
| --- | --- | --- |
| Enter | A | In a marked bay, parked and still: load, unload and get paid, fill the tank, or eat at the dhaba |
| J | | Next order on the board (only while nothing is loaded) |
| M | | Employed driver or owner-driver (only before loading) |
| V | | Rest for an hour of game time (a quiet moment, not a sleep model yet) |
| Y | | Traffic density: off, low, medium, high |
| K / L / F9 | D-pad up / down | Save, load, load the autosave |
| X | X | Autopilot: follows the route and slows behind traffic; any pedal or steering input takes over |
| F4 | | Start or end a rain shower (the road gets wet and grip drops) |
| 1, 2, 3 | | Practice starts: northbound start, southbound start, northbound before the dhaba exit |
| Tab | Back | Back to the start at Depot A. All four of these jumps refill the tank and clear damage for free, and leave the order and the books alone |
| T | | Practice cargo (empty or 8,000 kg). It does nothing once an order is on board |
| F1 | | Map credits |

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

## The first delivery on the road

Press **N** to go to the road. You start in the driver's seat at 08:00 on a February morning, on Depot A's access road, with the yellow bay 104 m ahead. The GPS card at the bottom left says where to go. All sites, prices and rules are fictional game content laid on the real map (`data/road_job.json`, `data/economy.json`).

1. **Load.** Drive into the yellow bay, stop, press **Space** (parking brake) and wait a moment, then press **Enter**. The prompt in the middle of the screen tells you what Enter will do. The first order is crated spares, 8,000 kg, due in 5 hours of game time. If the load would overload an axle, Enter refuses. **J** changes to another order while nothing is loaded: cement (9,000 kg), onions (6,000 kg, due in 3.5 hours) or, from Depot B, steel bars back to Depot A, or an empty return.
2. **Drive to Depot B.** The pilot road is 3.65 km, but the haul stands for 120 km: the game clock runs faster than real time while you drive, and the tank empties at the matching rate. The deadline is in game time. A late delivery pays 10 % less.
3. **Tolls.** Two fictional plazas stand across the northbound carriageway (T1, INR 180, and T2, INR 220) and the same two across the southbound one. Drive through any lane; the FASTag fee is charged once per passage, to the employer if you are an employed driver and to you in owner mode (**M**, before loading).
4. **Fuel and food.** The fuel station's cyan bay sells diesel at INR 90 a litre, and the dhaba's angled bays serve a meal for INR 120 and 20 game minutes. Park, wait, press **Enter**. **V** rests for an hour of game time.
5. **Unload.** Park in Depot B's bay and press **Enter**. The delivery is paid once, in whole paise, to your driver account (employed) or the company (owner). Pressing Enter again changes nothing.

**GPS.** The card shows the next instruction (arrow, distance, "make a U-turn", "take the slip road") and, under it, the game clock, the weather and the temperature. It always finds a legal route, including after a missed turn. With **H** the info panels also show the order, wallet and mode.

**Day, night and weather.** The sky, sun and fog follow the game clock and the day of the year; the headlights come on at dusk and in heavy rain. Weather is generated from a seeded monthly table (rain chance and amount, cloud, temperature) and is the same every run; **F4** forces a shower. Rain draws streaks and a wet road, cuts the visibility with fog, and lowers grip (stopping takes longer).

**Traffic.** Cars, SUVs, vans, motorcycles with riders, auto-rickshaws, buses, trucks (open, closed, tanker and sacks) and tractors drive both carriageways, in three lanes, at their own speeds, brake behind slower vehicles and change lanes now and then. They are simulated at a low cost, drawn only nearby (at most 36 at once) and removed behind you. **Y** changes the density; the 35-second graphics test (**B**) always turns traffic off and uses a fixed dry 10:30 sun, so its numbers stay comparable with Phase 2, and puts your setting back afterwards.

**Saves.** **K** writes `road_save.json` (truck, load, fuel, books, clock). It is versioned, checksummed, written through a temporary file with the previous save kept as `.bak`, and checked again when loaded; a damaged or impossible save is refused and the running game is left alone. The game autosaves to `road_auto.json` a few seconds after a loading, payment, toll, fuel stop or meal (**F9** loads it). Both are in the same folder as the yard saves.

## Make your first delivery (yard)

1. You start parked inside the yellow loading bay A. The top bar shows where the load would sit on the deck and what each axle would carry. The default (3.50 m behind the front axle) is legal.
2. Optional: press **.** to slide the load toward the back or **,** toward the front. At 4.50 m the rear axle is over its 11,000 kg limit and **Enter** refuses to load. Move it forward again.
3. Press **Enter** once to load. Press **Space** to release the parking brake. Hold **W** and drive along the left lane. **A** and **D** steer. The truck is automatic.
4. Drive through the toll plaza near the middle. A fictional INR 180 is charged once to your employer, not to you. Cones and barrels are hit-able: cones fall over, barrels and walls stop you and cause damage.
5. Release **W** and hold **S** when the distance shown to bay B drops to about 13 metres (a loaded truck needs about 12 m to stop from the yard's 40 km/h limit). The green rectangle should contain the whole truck. Straighten the truck, stop, press **Space**, then **Enter** to unload. The delivery pays INR 900 to your wallet once. Pressing **Enter** again pays nothing.

### The cab

Press **C** to cycle the chase (top) view, the driver's seat and the overhead view. The NH 48 road opens in the driver's seat; the yard opens in the chase view.

The driver's seat is a right-hand-drive cab built in 3D: a headliner and sun visors, window pillars and trim, an instrument hood, a dashboard with demister slots, a radio, vents, a row of switches (amber and red hazard rockers), a glove box, hanging charms (tassels, a marigold garland, a lemon and chillies on a string) and a steering wheel that turns with your steering. A speedometer, a tachometer, fuel and rear-axle load gauges and the parking, reverse, slip, load, fuel and damage lamps are drawn on the instrument face as a 2D overlay. The mirrors are frames with a fixed painted picture, not live images: live mirrors would need a second camera, which this laptop cannot afford yet, so use **Z** for a rear view.

### The look pass

Added after Phase 2 in response to feedback that the first prototype looked like boxes. Everything is original, low-polygon and built in code (no downloaded art):

* **The truck** (`core/truck_model.gd`, about 4,000 triangles, 8 draw calls): a cab-over-engine rigid truck with a raked windscreen, grille, headlamps and indicators, sun visor with marker lamps, wing mirrors, steps, a chassis with springs, axles, tank, battery box and silencer, an open body with teal side boards, ribs and a headboard, a tarpaulin load with ropes, a "HORN OK PLEASE" tailboard, tail lamps, mud flaps, a striped under-run bar, a fictional number plate, and tyres with tread, rims and (at the back) dual wheels. It is unbranded and not a copy of any real truck.
* **The cab** (`core/cab_interior.gd`): described above.
* **Trees** (`core/prop_models.gd`): a round shade tree, a flat-topped umbrella tree and a coconut palm, about 60 triangles each. On the road, each 250 m cell gets one species, so you pass groves instead of a random mix.
* **Ground, sky and distance** (`core/road_mesh.gd`, `core/horizon.gd`, `road.gd`): straw-coloured dry grass with red-soil patches and some irrigated green, a sky gradient, a ring of hazy hills and a few clouds that follow the camera, so the horizon is never a bare line. This is a generic "Deccan plateau" look, not a survey of what lies beside this road.
* **The toll plaza** (`core/prop_models.gd`, yard only): two booth islands with crash drums and painted kerbs, glassed booths with counters and roofs, a box-girder gantry with a hung "TOLL Y1" panel, a lane signal, a transponder reader and a concrete apron with white bars across the approaches. It is a fictional plaza, one mesh and one draw call.

The look pass itself added no traffic, weather, day and night, GPS or road tolls; Phase 3 has since added those to the NH 48 road. Regions, seasons that change the scenery, live mirrors, working wipers and indicators, and sound are still missing.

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
godot --path . --script res://tools/road_bench.gd -- highway cab   # from the driver's seat
```

### What was measured

Measured on 2026-12-21, after the look pass, on the development laptop: Intel Core i7-6500U, Intel HD Graphics 520, 11.9 GB RAM, Windows 10, Godot 4.8 Compatibility renderer (which on this PC runs through ANGLE and Direct3D 11). Vsync is off, so frame rate is not capped. The runs went one after another with nothing else started by me; I did not record the power plan or what else was open this time. The target is 30 fps; every run below is far above it, but **the scenes are small and this laptop's numbers have swung a lot between sessions**, so read them as a range, not a promise. "Chase" is the top view the benchmark always used; "cab" is the driver's-seat view the road now opens in (`-- cab`). The test always runs with the info panels shown; the game now hides them by default, which should cost a little less, but I have not measured that.

| Scene | Resolution | Runs: avg fps | Median ms | p99 ms | Worst frame ms | Frames over 33 ms |
| --- | --- | --- | --- | --- | --- | --- |
| Practice yard | 1280 × 720 | 158.1, 153.5, 162.8 | 5.9, 6.3, 5.5 | 9.7, 10.1, 10.1 | 42.4, 20.1, 21.8 | 1, 0, 0 |
| Practice yard | 960 × 540 | 233.1, 228.0, 231.6 | 4.2, 4.3, 4.2 | 5.9, 6.4, 6.1 | 8.5, 9.3, 9.5 | 0, 0, 0 |
| NH 48 junction, chase | 1280 × 720 | 163.7, 163.2, 163.5 | 5.9, 6.0, 6.0 | 9.9, 8.9, 9.3 | 23.4, 19.4, 13.3 | 0, 0, 0 |
| NH 48 junction, chase | 960 × 540 | 179.4 | 5.4 | 8.0 | 13.4 | 0 |
| NH 48 long carriageway, chase | 1280 × 720 | 171.9, 172.7, 170.7, 169.2 | 5.6, 5.6, 5.7, 5.8 | 8.1, 7.9, 8.1, 9.6 | 50.9, 46.1, 48.7, 48.6 | 1, 1, 1, 1 |
| NH 48 long carriageway, chase | 960 × 540 | 190.3, 187.4 | 5.1, 5.1 | 7.7, 8.2 | 33.6, 33.7 | 1, 1 |
| NH 48 junction, cab | 1280 × 720 | 128.8, 127.7 | 7.6, 7.7 | 10.7, 10.7 | 15.0, 17.2 | 0, 0 |
| NH 48 long carriageway, cab | 1280 × 720 | 132.5, 132.2 | 7.4, 7.4 | 10.3, 10.4 | 53.1, 52.3 | 1, 1 |
| NH 48 long carriageway, cab | 960 × 540 | 136.6 | 7.2 | 10.8 | 36.8 | 1 |

* **Yard against the Phase 1 baseline** (186.3, 185.4, 182.2 fps at 720p; 197.4, 209.5, 204.0 at 540p): at 720p the yard is now about 12 to 16 % lower, at 540p about 10 to 15 % higher. The two disagree in direction, and the same code gave anything from 129 to 193 fps in the last session, so these runs cannot say whether the new toll plaza and trees cost anything. They only show the yard is still far above 30 fps.
* **NH 48, chase view**, scripted autopilot drive of the whole pilot, 30 s measured after 5 s of warm-up: 75 to 81 draw calls on average (peak 92 to 94), 66,000 to 68,500 triangles on average (peak about 82,000 to 83,800), 65 to 66 MB static memory, 30 road cells loaded at a time. The look pass changed two things here. Draw calls fell from 97 to 104 (the figure before the look pass) because the truck is now 8 draw calls instead of about 35 separate parts. Triangles roughly doubled (from 30,900 to 32,700 before) because each tree went from about 20 to about 60 triangles and the truck, backdrop and clouds are richer. The frame rate in the same view was 163 to 172 fps, against 130 to 167 before, so nothing here shows a slowdown.
* **NH 48, cab view** costs more: 141 to 146 draw calls on average and about 128 to 133 fps at 720p, and 137 fps at 540p, hardly faster than 720p. That points at the CPU rather than the pixels, most likely the 2D dashboard and HUD, which draw about 60 extra items every frame. It is about four times the 30 fps target, so it is not urgent, but it is the first thing to optimise. Before this session the cab view was never benchmarked.
* The physics step averaged 0.65 to 1.23 ms (worst 4.94 ms). A worker-thread cell build took up to 19.9 ms and the main-thread part of a cell swap up to 6.6 ms. Every long-carriageway run has one slow frame of 34 to 53 ms; the junction runs have none. I have not investigated it.
* Not measured: traffic, weather, a busy city, a longer map, a cold start, the overhead view, the rear view, or any other computer.

## Run the automated checks

```sh
.\run_tests.ps1
```

Use `-Godot <path>` if the console executable is not on your PATH. It runs:

* `tests.gd`, the starter's 17 checks.
* `tests_phase1.gd`, 131 checks: axle overload, cargo-dependent acceleration, braking distance, steering, collision, ledger idempotence, duplicate delivery payment, duplicate toll deduction, owner and employee accounts, save and load integrity, real-distance against compressed-distance timing, input actions and the yard scene.
* `tests_phase3.gd`, 166 checks on the road delivery: bay rules, order and site data, loading, tolls, employee and owner deliveries, fuel and the meal, the business clock and the 120 km scale, save and restore (including tampered saves), GPS guidance, the sun, the weather and its effect on braking, traffic (overlaps, following, lane changes), a whole delivery driven from Depot A to Depot B on the map, and the real road scene stepped by hand through its keys.
* `tests_phase2.gd`, 106 checks on the compiled map: data contract and licences, tampering refusal, ground and left-hand traffic, bridge decks and the road beneath, gradients, routing (including hairpin-aware missed-turn routes), mesh winding and seams, the collision grid against brute force, driving both carriageways end to end, the junction and the dhaba, impacts with the median, a closure and a parapet, streaming and the road scene's keys.
* `tests_look.gd`, 52 checks on the look pass: the mesh builder, the truck (triangle budget, size envelope, hub positions, tyre size, a detailed rear, no inside-out triangles), the 3D cab and its steering wheel, the three tree species and their per-cell choice, the toll plaza (nothing under 3.6 m that the truck could not collide with) and the horizon backdrop, the cab views in both scenes, and the H key for the info panels.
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
| `core/mesh_kit.gd`, `core/truck_model.gd`, `core/cab_interior.gd`, `core/prop_models.gd`, `core/horizon.gd` | The look pass: the mesh builder, the truck, the 3D cab, trees and the toll plaza, the hills and clouds. |
| `core/autodrive.gd`, `core/collision.gd` | The autopilot (pure pursuit); box collision with a grid broad phase. |
| `core/axle.gd`, `core/ledger.gd`, `core/money.gd`, `core/contract.gd`, `core/toll.gd`, `core/economy.gd`, `core/business_clock.gd` | Axle loads, paise accounting, the job state machine, game time. |
| `core/road_run.gd`, `core/bay.gd` | Phase 3: the road delivery (orders, sites, tolls, fuel, meal, rest, save and restore) and the parking-bay rule. |
| `core/road_sites.gd`, `core/site_models.gd` | Phase 3: the depots, fuel station and toll gantries, loaded and freed with their road cell. |
| `core/traffic.gd`, `core/traffic_models.gd`, `core/traffic_view.gd` | Phase 3: traffic rules, vehicle models, and the pool that draws the nearby ones. |
| `core/day_night.gd`, `core/weather.gd`, `core/sky_rig.gd` | Phase 3: the sun and sky by time and date, the seeded weather, and what applies them to the scene (fog, rain, headlights). |
| `core/gps.gd`, `core/gps_card.gd` | Phase 3: route guidance and its on-screen card. |
| `core/save_store.gd`, `core/controls.gd`, `core/data.gd` | Save files, input actions, JSON loading. |
| `data/*.json` | Truck, job, toll and yard numbers (fictional design targets). |
| `map/nh48_sira/` | The compiled pilot map, its manifest, verification report and credits. |
| `tools/map/` | The offline pipeline and its tests. |
| `tools/` | Benchmark and screenshot helpers. |

When you export the game, include `*.json` and `*.txt` or the `data` and `map` folders will be incomplete. `export_presets.cfg` already does this.

## Known limitations

* The road is 3.65 km long and nearly flat (the steepest 30 m is about 3.4 %). The haul stands for 120 km, so the clock and the fuel gauge move much faster than the road goes by. There is one region with one generic plateau look: no other regions, and the season changes the weather and the sun but not the scenery.
* Traffic keeps to the two carriageways. It does not use the slip road, the depot roads or the dhaba, and there are no pedestrians, animals, traffic police or fines.
* There is no fatigue model: resting only moves the clock. There is no sound.
* The look pass has been judged only from screenshots and by tests of the geometry. Nobody has played it and said it feels right.
* The practice jumps (**1**, **2**, **3**, **Tab**) refill the tank and clear damage without charging for it. Damage has no repair cost yet.
* The autopilot's route after a missed turn contains a sharp (up to 85°) local turn that is fine for a truck here but has not been judged by a driver.
* Where a side road runs alongside the carriageway at a slightly different height, the truck's height can step by about 0.12 m for a few frames (seen at one southbound side road). The grade it reports can be a few percent off for a few metres at joints.
* The map is an unreviewed snapshot (see above). Signs are English only. Mirrors are frames with a painted picture, not live images, and the gauges are a 2D overlay on the 3D dashboard. Headlights work on the road (they switch themselves on at dusk and in heavy rain; there is no manual switch). Wipers and indicators are shapes only and do nothing.
* The driving numbers are plausible design targets, not measurements of any real vehicle.
* Frame times were measured only on the development laptop, on small scenes, with a scripted drive.

## What comes next

First, somebody should play the first delivery and say what feels wrong: no automated test can judge handling, traffic or the look. Then Phase 4: a longer Karnataka corridor, towns and industrial areas, regional seasons, more trucks and cargo, and truck ownership.
