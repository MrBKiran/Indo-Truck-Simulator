# Indo Truck Simulator

An original, unbranded Indian truck-driving simulator prototype for Godot 4.8 (GDScript, Compatibility renderer), built for low-end laptops. It was first called "India by Truck", and its design notes still use that name. It is early: one 30 km stretch of highway, eight trucks. The scenery uses photographed surfaces, sun shadows and the soils and plants of 14 regions of India (see **How it looks** below), but it is a small prototype and does not match a big studio game such as Euro Truck Simulator 2.

* **The practice yard (Phase 1).** A fictional yard with a loading bay, a toll and a delivery. It has a driving model, collision, a right-hand-drive cab, axle-load checks, rupee accounting in whole paise and recoverable saves.
* **The NH 48 pilot (Phase 2).** A 3.65 km stretch of the real NH 48 near Sira, Karnataka, built from OpenStreetMap roads and SRTM elevation by an offline pipeline. It has two carriageways with left-hand traffic, bridges with a road passing under one, a median barrier, one junction with a slip road to a roadside service facility (a fictional dhaba), signs, markings, terrain and tree and pole scenery, all streamed in 250 m cells.

* **The first delivery on the road (Phase 3).** The NH 48 pilot is now a playable run: two depots, four orders and an empty-return choice, two fictional toll plazas with FASTag lanes, a fuel station, a meal at the dhaba, light traffic, a day and night cycle, basic weather (including rain), GPS route guidance, and versioned saves. It stands for a 120 km haul on a 3.65 km road (see **How a delivery works**).

* **The regional map (Phase 4).** The game now opens on 30 km of NH 48 around Sira: Sira town and several smaller places, six freight depots, eight trucks to drive, a daily job market with 27 kinds of goods, a company of your own (trucks, loan, service, garage, hired drivers), traffic in town, and seasons that change the land (see **The 30 km road and your company**). The 3.65 km pilot stays in the project as the map most of the older tests run on.

Everything that is not map data (truck numbers, money, speeds, road widths, signs, markings, the dhaba, the depots, the tolls, the traffic and the weather) is a game design value, not a measurement of anything real. No manufacturer data is used.

## What has and has not been verified

* **Measured by the test suites** (see below): the compiled map matches its recorded source files, every road edge connects and joins at consistent heights, carriageways keep left and stay inside the game's 3.5 % gradient limit over 30 m, a truck can be driven end to end in both directions on the autopilot without leaving the road, a missed turn has a legal route back, a bridge deck and the road beneath it stay separate, and streaming never holds more than 49 cells.
* **Not verified by anyone:** that the map matches the road as it is today. The data is a snapshot of OpenStreetMap taken on 2026-12-20, and no person has compared it with the ground. `map/nh48_sira/VERIFY.txt` lists the 23 checks that passed and the 6 items still marked for human review. The dhaba is placed from OpenStreetMap geometry only. Chainage (kilometre stones) cannot be verified from this data. The extract contains no toll plaza.
* **The 30 km map** went through the same kind of checks: 25 passed and 8 items are marked for human review (`map/nh48_sira_30km/VERIFY.txt`). It is as unreviewed as the pilot: no person has compared it with the ground. Buildings, shops, people and all six depots are invented and placed by rules.
* **Measured by the Phase 4 suite** (`tests_phase4.gd`): every depot reaches every other one legally, every order has a truck that may carry it, no payment, toll, instalment or wage is booked twice, forged saves are refused, a run saved on the short map moves over, traffic never overlaps or appears in view, and one whole delivery is driven from yard to yard by the autopilot.
* **Measured by the Phase 3 suite** (`tests_phase3.gd`): the order, loading, toll, fuel, meal and delivery rules and their books (a repeat Enter or a repeat toll passage never pays or charges twice), the business clock and the 120 km scale, a full A to B delivery driven on the real map, the GPS guidance, the sun and weather models, the traffic rules (no vehicle overlaps another, lane changes, braking behind a slower vehicle) and the road scene's keys, save and load, lamps and rain.
* **Not tested:** the controller on real hardware, handling feel (nobody has played it), how the weather and traffic feel to drive in, and anything on a computer other than the development laptop. The weather follows a monthly table written for the game, not a climate record, and the traffic mix is a design choice, not survey data.

**Continuing the work on another computer?** Read [HANDOVER.md](HANDOVER.md).

## Play it

**In a browser:** <https://mrbkiran.github.io/Indo-Truck-Simulator/>. It needs a computer with a keyboard and a recent Chrome, Edge or Firefox, in a normal (not private) window. It downloads about 50 MB. Saved games stay in that browser.

**On Windows:** download [`IndoTruckSimulator_Windows.zip`](https://mrbkiran.github.io/Indo-Truck-Simulator/IndoTruckSimulator_Windows.zip) (about 49 MB), extract all of it, and run `IndoTruckSimulator.exe`. The program is unsigned, so Windows SmartScreen may ask you to confirm. The very first start prepares the graphics: allow about two minutes on an older Intel laptop. Later starts are much quicker.

The browser version starts on low quality (**F2** raises it), draws no cast shadows and shows English only on signs; otherwise it is the same game. See "The two published versions" below.

**From source:**

1. Download the standard [Godot 4.8 editor for Windows](https://godotengine.org/download/windows/) (x86_64) and extract it.
2. In the Project Manager click **Import**, choose this folder's `project.godot`, then open it. The Compatibility renderer is already selected.
3. Press **F5**. Click inside the game window to give it keyboard focus. The first opening takes a little longer, because Godot prepares the pictures in `textures/`. (From a command line: `godot --headless --path . --import`, once.)

No Python, Blender, .NET, map download or internet connection is needed to play. Python 3 (standard library only) is needed only to rebuild the map or run the map tests.

## Controls

The game starts on the NH 48 road, in the driver's seat, just before the Ajjenahalli agro market. Press **N** to go to the practice yard and **N** again to come back.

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
| F2 | | Graphics quality on the road: low, medium (the default), high |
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
| U | Right stick click | The office, while parked in a depot bay: orders, your trucks, truck market, company, accounts. Arrows and Enter work it, U closes it |
| M | | The map: every road, town, depot, fuel station and toll, with your route. See **The map screen** |
| E | | Employed driver or owner-driver (parked in a depot, before loading; owner needs a truck of your own) |
| V | | Rest for an hour of game time (a quiet moment, not a sleep model yet) |
| Y | | Traffic density: off, low, medium, high |
| K / L / F9 | D-pad up / down | Save, load, load the autosave |
| X | X | Autopilot: follows the route and slows behind traffic; any pedal or steering input takes over |
| F4 | | Start or end a rain shower (the road gets wet and grip drops) |
| 1, 2, 3 | | Practice starts: northbound start, southbound start, northbound before the dhaba exit |
| Tab | Back | Back to the start, before the first depot. All four of these jumps refill the tank and clear damage for free, and leave the order and the books alone |
| T | | Practice cargo (empty or 8,000 kg). It does nothing once an order is on board |
| O | | Show the road in the look of the next region of India (scenery only) |
| F1 | | Map credits |

The controller layout is in `core/controls.gd`. It has not been tested on real controller hardware.

## The 30 km road and your company

**The road.** Both carriageways of NH 48 from south of Sira to beyond Tavarakere, with the interchanges, underpasses, service roads and the main road through Sira town, from the same OpenStreetMap snapshot and elevation data as the pilot. Real distances are kept on the map; the game clock runs six times faster, so a 10 km drive counts as a 60 km haul for time, diesel and pay.

**The depots** (all fictional): an agro market at Ajjenahalli, a rice and oil mill at Yaliyuru, a warehouse hub and a factory at Sira, a cement works at Manangi and a cold store at Tavarakere. Each has a yellow bay on the concrete beside the road. The depots stand on side roads, so turn round on the yard's concrete when you leave; the GPS says when.

**The jobs.** Every depot has a board of up to five loads and one empty run, new each game day. Pay follows from the distance, the weight, the goods, the season (onions pay more in winter, pumps before the monsoon) and urgency. Chilled goods, diesel, crushed stone, containers and so on each need the right kind of body, and the game says why when a truck does not fit.

1. **Employed driver.** Choose an order (**J**, or **U** for the full list) and press **Enter** in the bay. The company puts you in a truck that fits, pays every cost, and you earn the driver's fee. Any depot you deliver to becomes your next starting point.
2. **Your own truck.** Save for a deposit (the light truck needs INR 6,800, about seven jobs), press **U**, open **Truck market**. The rest is a simulated loan with a daily instalment; the terms are invented for the game. Press **E** in a depot to drive for yourself: the freight is yours, and so are diesel, tolls and instalments.
3. **Upkeep.** Tyres, brakes and the engine wear with distance and load. Worn parts grip less, stop later and burn more. **Your trucks** in the office shows the wear and the price of a service. A service only brings a truck back to its normal state; nothing you buy makes it better than its specification.
4. **The company.** Garage space lets you own up to four, then seven trucks. A second truck can have a hired driver, who earns on most days and costs a wage every day.
5. **Seasons.** The calendar starts on 12 February. Grass, crops, haze and morning mist follow the month and the region. **Company > Close the business until next month** skips ahead without bills, for driving in another season.

| Truck (fictional) | Body | Axles | Load it may carry |
| --- | --- | --- | --- |
| Chikka 7 | open | 2 | 4.1 t |
| Maala 16 | open | 2 | 9.9 t |
| Maala 16 | closed box | 2 | 9.3 t |
| Maala 16 | refrigerated | 2 | 8.9 t |
| Dodda 28 | open, long-haul | 3 | 18.2 t |
| Dodda 28 | tipper | 3 | 16.8 t |
| Dodda 28 | tanker | 3 | 17.5 t |
| Dodda 28 | container | 3 | 18.0 t |

A run saved on the short map is moved to the 30 km map when you load it: money, receipts, clock and odometer come along, and a load that was on board goes back to its sender.

### The map screen

Press **M** on the road. The game stands still while the map is open.

* **Move:** W A S D, the arrows, or drag with the right mouse button. **Zoom:** + and -, or the mouse wheel. **F** goes back to your truck.
* **Choose a place:** Tab steps through the list, or click a name, a marker or any spot on a road. The map shows the way there in blue with its length by road and a rough driving time.
* **Enter** hands that place to the GPS (orange route). **Backspace** makes the GPS follow your order again. It also does so by itself when you arrive.
* **M** or **Esc** closes the map.

D is a depot, F diesel, R the dhaba, and a yellow square a toll. Your order's depot is gold. Town and village names come from OpenStreetMap; the depots, fuel stations and tolls are invented. Residential streets are drawn, but the GPS does not route a truck through them.

## The NH 48 pilot

The first 3.65 km map (Phase 2). The dhaba, its slip road and the signs described here are on the 30 km map too. Press **3** and drive north. A slip road takes you off the northbound carriageway to the dhaba (the route from the start of the carriageway is about 2 km). The facility has an entry road, an aisle with angled bays and an exit road. In a bay you can stop for a meal. Pressing **2** puts you on the other carriageway. Both carriageways are one-way, so there is no way across the median except by the two turn-around roads at the ends. The HUD shows the compass heading, the road's gradient under the truck and its height in metres.

What you will see: the carriageway names are real (NH 48 toward Chitradurga or toward Tumakuru), the signs and markings are English only and follow a simple original design, and the road beside a bridge is walled by a parapet you cannot drive through. Roads that end inside the pilot area are closed by a barrier and a ROAD CLOSED board. Real brand names from the map data (fuel stations, restaurants) are deliberately not shown.

### How the map is made

```
OpenStreetMap (Overpass API) ─┐
SRTM elevation tile ──────────┼─►  tools/map/compile_corridor.py  ─►  map/nh48_sira/{map.json, manifest.json,
corridor config (JSON) ───────┘    (offline, standard library)          verification.json, VERIFY.txt, credits.txt}
```

The 30 km map uses a second OpenStreetMap download for detail: residential streets, traffic islands, building outlines and high-voltage towers. The centre lines, junction shapes and one-way streets follow this data. Lane markings at junctions, stop lines, zebra crossings, kerbs and retaining walls are not in it: the game adds them by rule, so they are not a record of what is painted or built there. The ground is cut clear of every road, and a road that stands well above the land beside it gets a retaining wall with a barrier.

The compiler refuses to run if either raw file differs from the digests recorded in `provenance.json`, and it produces byte-identical output on every run. The game refuses to load `map.json` if its SHA-256 differs from the one in `manifest.json`. The compiled map is split into 250 m cells at runtime. A worker thread builds the road mesh, terrain and collision for the cells around the truck and frees the ones left behind. The whole map is never in memory at once.

The raw downloads are not in this repository (they are about 11 MB). `tools/map/corridors/nh48_sira_raw_provenance.json` records where they came from, when, and their SHA-256 digests. To rebuild the map yourself, download the same data and run:

```sh
python -I tools/map/compile_corridor.py --config tools/map/corridors/nh48_sira.json --raw <folder with the raw files> --out map/nh48_sira
```

### Licences and attribution

* Map data © OpenStreetMap contributors, available under the [Open Database Licence](https://www.openstreetmap.org/copyright). The game shows this on screen and under **F1**. The compiled map in `map/nh48_sira/` is a derived database and stays under the ODbL.
* Elevation: SRTM 1 arc-second data (NASA/USGS, public domain) as served by the AWS Terrain Tiles dataset.
* Made with the [Godot Engine](https://godotengine.org/license/) (MIT licence).
* Surface, plant, leaf and sky photos: [Poly Haven](https://polyhaven.com) and [ambientCG](https://ambientcg.com), all CC0 (public domain). `tools/assets/sources.json` lists every file, its page and its checksum. The game ships smaller versions in `textures/`.
* The game's own code, truck, vehicles, buildings, yard, signs and the "RAAHI DHABA" are original and fictional.

## How a delivery works

These rules came with Phase 3 and hold on both maps. The depot names, orders and fees in this section are the short map's; on the 30 km map they come from the daily board.

You start in the driver's seat at 08:00 on a February morning, on Depot A's access road, with the yellow bay 104 m ahead. The GPS unit on the dashboard says where to go (in the outside views it is a card at the bottom left). All sites, prices and rules are fictional game content laid on the real map (`data/road_job.json`, `data/economy.json`).

1. **Load.** Drive into the yellow bay, stop, press **Space** (parking brake) and wait a moment, then press **Enter**. The prompt in the middle of the screen tells you what Enter will do. The first order is crated spares, 8,000 kg, due in 5 hours of game time. If the load would overload an axle, Enter refuses. **J** changes to another order while nothing is loaded: cement (9,000 kg), onions (6,000 kg, due in 3.5 hours) or, from Depot B, steel bars back to Depot A, or an empty return.
2. **Drive to Depot B.** The pilot road is 3.65 km, but the haul stands for 120 km: the game clock runs faster than real time while you drive, and the tank empties at the matching rate. The deadline is in game time. A late delivery pays 10 % less.
3. **Tolls.** Two fictional plazas stand across the northbound carriageway (T1, INR 180, and T2, INR 220) and the same two across the southbound one. Drive through any lane; the FASTag fee is charged once per passage, to the employer if you are an employed driver and to you in owner mode (**E**, before loading).
4. **Fuel and food.** The fuel station's cyan bay sells diesel at INR 90 a litre, and the dhaba's angled bays serve a meal for INR 120 and 20 game minutes. Park, wait, press **Enter**. **V** rests for an hour of game time.
5. **Unload.** Park in Depot B's bay and press **Enter**. The delivery is paid once, in whole paise, to your driver account (employed) or the company (owner). Pressing Enter again changes nothing.

**GPS.** The card shows the next instruction (arrow, distance, "make a U-turn", "take the slip road") and, under it, the game clock, the weather and the temperature. After a missed turn it looks for a new legal route. With **H** the info panels also show the order, wallet and mode.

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

Press **C** to cycle the chase (top) view, the driver's seat and the overhead view. The road opens in the driver's seat; the yard opens in the chase view.

The driver's seat is a right-hand-drive cab built in 3D and lit by the same sun as the road: an instrument hood with a speedometer, tachometer, fuel and axle-load gauges and warning lamps, a leather steering wheel that turns with your steering, a GPS unit, a radio, vents and switches, a fringe and hanging charms, and wipers that move in the rain. The mirrors on both doors show a live view behind the truck (at medium and high quality; at low quality they are off). They are refreshed one at a time, a few times a second, to save work.

### How it looks

Rebuilt after feedback that the flat, untextured style looked nothing like a real truck simulator. Shapes are still built in code; the surfaces are photos.

* **Light** (`core/sky_rig.gd`, `shaders/`): photographed skies for clear, overcast, dusk and night, sun shadows near the truck, haze with distance, wet roads, and headlights that light the road.
* **Regions of India** (`data/regions.json`): 14 looks. Red, black, alluvial, laterite, desert and mountain soils; the Deccan, the Thar, the Aravalli and Vindhya hills, the Ganga plain, the Himalaya, Ladakh, the Western Ghats, the north-east, the Eastern Ghats, both coasts and the islands. Each has its own soil, crops, trees, hills on the horizon and haze. The Sira road uses the red Deccan look. **O** shows the same road in the other looks: this is a preview of the scenery, **not** a map of those places, and the choices are art direction, not survey data.
* **Plants** (`core/plants.gd`, `core/plant_field.gd`): 19 kinds, from neem, mango and coconut to deodar, bamboo, grass and scrub. Near ones are 3D; distant ones are pictures.
* **Vehicles** (`core/truck_model.gd`, `core/traffic_models.gd`): the player's truck, about 12,700 triangles, and eight kinds of traffic with curved bodies, glass, wheels and lamps, up to about 5,000 triangles each. All are unbranded.
* **Buildings** (`core/site_models.gd`, `core/prop_models.gd`, `art.gd`): depots, fuel station, toll plazas with a steel canopy, and the yard's sheds, containers and booths.
* **Quality** (`core/look.gd`): **F2** steps through low (no shadows, no mirrors, no grass), medium and high.

* **Towns** (`core/town_models.gd`): houses and shops of one to three floors with Kannada and English signboards, awnings, water tanks, people, cows and parked vehicles.
* **Seasons** (`core/season.gd`): winter, summer, southwest monsoon, post-monsoon and, on the Tamil coast, the northeast monsoon. Snow lies in the Himalayan and Ladakh looks in winter.

Working indicators and sound are still missing.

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

**The browser version, 2026-12-23.** Chrome 159 on the development laptop described below, 8 to 15 s of autopilot per run, other programs open. Loading took 12 to 32 s from a local copy, and 17 s on one first visit to the public page (it depends on your connection: 50 MB).

| Scene | Quality | Resolution | Avg fps | p99 ms | Worst frame ms |
| --- | --- | --- | --- | --- | --- |
| Highway, driver's seat | low (the start setting) | 1280 × 720 | 30.2 | 88.1 | 114.8 |
| Highway, driver's seat | low | 960 × 540 | 41.5 | 51.1 | 67.9 |
| Highway, driver's seat | medium | 1280 × 720 | 20.9 | 83.7 | 133.6 |
| Highway, chase view | medium | 1280 × 720 | 33.1 | 66.9 | 216.7 |
| Local road at the first depot, driver's seat (public page, 6 s) | low | 1280 × 720 | 49.3 | 33.4 | 50.0 |
| Local road at the first depot, driver's seat | medium | 1280 × 720 | 33.6 | 51.4 | 866.7 |

Not measured in a browser: Sira town, night, rain, other browsers and any other computer.

**The 30 km map (Phase 4), 2026-12-22.** Medium quality, medium traffic, on the development laptop described below, 30 s of scripted driving per run. Other programs (two development servers and a browser) were using part of the processor, so an idle laptop may do better. The target is 30 fps, which is 33 ms per frame.

| Scene | Resolution | Avg fps | Median ms | p99 ms | Worst frame ms | Frames over 33 ms |
| --- | --- | --- | --- | --- | --- | --- |
| Highway, driver's seat | 1280 × 720 | 45.2, 44.3 | 18.9, 20.7 | 64.0, 44.7 | 148.1, 64.4 | 151, 142 |
| Sira town, driver's seat | 1280 × 720 | 34.4, 40.4 | 28.2, 23.2 | 58.0, 53.4 | 87.0, 80.4 | 342, 167 |
| Highway, driver's seat, rain (*) | 1280 × 720 | 40.3 | 23.4 | 48.0 | 70.9 | 167 |
| Highway, chase view (*) | 1280 × 720 | 43.5 | 22.1 | 44.1 | 76.0 | 77 |
| Sira town, chase view (*) | 1280 × 720 | 37.6 | 27.2 | 44.3 | 90.8 | 192 |
| Sira town, driver's seat (*) | 960 × 540 | 39.2 | 24.2 | 53.6 | 74.2 | 170 |
| Practice yard (*) | 1280 × 720 | 69.5 | 14.1 | 20.4 | 24.7 | 0 |

(*) Measured before the last speed fix, which builds the distant map squares one at a time. Before it, the driver's seat made 24 to 34 fps in town and 30 to 32 on the highway. **These numbers are not settled:** a later run on the same day, straight after the full test run, averaged only 29.2 fps in town and 29.0 on the highway from the driver's seat, just under the target. The cause is not known. In the runs above the averages meet the target, but single frames still take longer than 33 ms, most of all in town, so short stutters are to be expected there. Not measured on this map: night, low and high quality, high traffic, and any other computer.

**The 3.65 km pilot (Phase 3).** These older numbers are kept for comparison. Traffic then left invisible collision boxes on the road, so a scripted truck may have been stopped by one during a run.

Measured on 2026-12-22 with the new look at medium quality, on the development laptop: Intel Core i7-6500U, Intel HD Graphics 520, 12 GB RAM, Windows 10, Godot 4.8 Compatibility renderer (ANGLE, Direct3D 11), vsync off. Each run is 30 s of scripted driving after 5 s of warm-up, one after another. The target is 30 fps, which is 33 ms per frame.

| Scene | Resolution | Avg fps | Median ms | p99 ms | Worst frame ms | Frames over 33 ms |
| --- | --- | --- | --- | --- | --- | --- |
| Highway, driver's seat, medium traffic | 1280 × 720 | 65.2, 65.2 | 15.0, 15.1 | 23.9, 24.8 | 34.9, 31.1 | 1, 0 |
| Highway, chase view, medium traffic | 1280 × 720 | 72.1 | 13.8 | 20.1 | 29.1 | 0 |
| Highway, driver's seat, medium traffic, rain | 1280 × 720 | 61.7 | 16.0 | 25.2 | 29.2 | 0 |
| Highway, driver's seat, medium traffic | 960 × 540 | 75.3 | 13.0 | 21.4 | 37.9 | 2 |
| Highway, driver's seat, medium traffic, night (*) | 1280 × 720 | 57.4 | 18.2 | 28.6 | 50.2 | 5 |
| Junction, chase view, no traffic (*) | 1280 × 720 | 72.4 | 13.6 | 21.8 | 53.2 | 2 |
| Practice yard (*) | 1280 × 720 | 82.5 | 12.1 | 14.5 | 20.9 | 0 |

(*) Measured before the last speed fixes (vehicle and building models are now made while the road loads, and far traffic decides less often). Before those fixes the highway with traffic ran at 51 to 53 fps with 84 to 136 frames over 33 ms and one frame of 378 ms.

* **The new look costs speed.** The old flat look ran the same scenes at about 100 to 170 fps. That was the price of photo surfaces, shadows, plants and live mirrors.
* This laptop's numbers have varied by up to two times with what else it is doing. If the game is not smooth, press **F2** for low quality or **G** for 960 × 540.
* Not measured: low and high quality, high traffic, the other region looks, the overhead view, or any other computer.

## Run the automated checks

```sh
.\run_tests.ps1
```

Use `-Godot <path>` if the console executable is not on your PATH. It runs:

* `tests.gd`, the starter's 17 checks.
* `tests_phase1.gd`, 131 checks: axle overload, cargo-dependent acceleration, braking distance, steering, collision, ledger idempotence, duplicate delivery payment, duplicate toll deduction, owner and employee accounts, save and load integrity, real-distance against compressed-distance timing, input actions and the yard scene.
* `tests_roads.gd`, 27 checks on the 30 km roads and the map screen: no pole, sign or tower stands on a road, no road is covered by soil, junctions are paved without gaps, no wall stands in a lane, residential streets stay out of the routes, every traffic vehicle is whole, and the map screen finds a legal route to every place and hands it to the GPS.
* `tests_phase4.gd`, 99 checks on the 30 km map: depots and routes, the eight trucks, the job market, employed and owner deliveries, loans, wages and hired drivers over a month, wear, saves (nine kinds of forged ones), the move from the short map, traffic round the player, the seasons, a whole delivery driven from yard to yard, and the office screen's keys.
* `tests_phase3.gd`, 166 checks on the road delivery: bay rules, order and site data, loading, tolls, employee and owner deliveries, fuel and the meal, the business clock and the 120 km scale, save and restore (including tampered saves), GPS guidance, the sun, the weather and its effect on braking, traffic (overlaps, following, lane changes), a whole delivery driven from Depot A to Depot B on the map, and the real road scene stepped by hand through its keys.
* `tests_phase2.gd`, 106 checks on the compiled map: data contract and licences, tampering refusal, ground and left-hand traffic, bridge decks and the road beneath, gradients, routing (including hairpin-aware missed-turn routes), mesh winding and seams, the collision grid against brute force, driving both carriageways end to end, the junction and the dhaba, impacts with the median, a closure and a parapet, streaming and the road scene's keys.
* `tests_look.gd`, 62 checks on the look: the mesh builder, the truck, the cab and its steering wheel, all 19 plants, the 14 regions, every traffic vehicle (length against its collision box, no inside-out triangles), the depot, fuel station and toll canopy, the yard's toll plaza (nothing under 3.6 m that the truck could not collide with), the horizon, the views in both scenes, the H key, and that every lit surface has a one-pass version that only the browser uses.
* `acceptance.py` (7) and `acceptance_phase1.py` (5): independent reference calculations that use no game code.
* `tools/map/` Python tests (34): geodesy, DEM and alignment helpers, and the pipeline itself (the compiler is run twice and must produce identical bytes, the shipped map must equal a fresh compile, and tampered input must be refused). The compile tests are skipped, not passed, when the raw downloads are not present.

Up to three suites run side by side; `tests_phase3.gd` runs alone because it times the traffic code (`-Jobs 1` runs everything one by one).

The tests run without a window, so they check rules and scene state, not how the game looks or how fast it renders.

## The two published versions

Both are free to host: the files of the browser version and the Windows zip are served by GitHub Pages from the `gh-pages` branch, which holds only builds.

* `export_presets.cfg` has the presets "Web" and "Windows Desktop". They expect three files of Godot's official 4.8 export templates in `../../tools/godot_templates/`, outside this repository.
* `web/shell.html` is the browser's loading page. The game builds the road on background threads, which browsers allow only on isolated pages. GitHub Pages cannot send the headers for that, so Godot's service worker adds them, and the page reloads itself once on the first visit.
* **One-pass lighting.** Chrome on Windows took 7 to 16 seconds to prepare each surface that uses the engine's own lights (Intel HD 520) and its graphics process crashed on the way. The browser version therefore draws its surfaces unlit and adds up the sun and the headlights in the game's own shaders (`ONE_PASS` in `shaders/sun.gdshaderinc`, switched on in `core/look.gd`). Start the game with `-- one_pass` to see the same lighting on Windows.
* A returning visitor can see the previous version once after an update, because the browser keeps the game for offline use.

## Project map

| Path | What it is |
| --- | --- |
| `yard.gd`, `art.gd`, `cab_hud.gd`, `drive.gd` | The practice yard: scene, geometry, cab, delivery rules. |
| `road.gd`, `road.tscn` | The NH 48 road scene, HUD and input. |
| `core/vehicle.gd`, `core/vehicle_spec.gd` | Driving model: torque curve, automatic gearbox, traction, braking, steering, body motion. |
| `core/road_map.gd` | Loads and checks a compiled map; surface lookup; one-way routing with hairpin costs; drive plans. |
| `core/road_mesh.gd`, `core/road_mat.gd`, `core/road_stream.gd`, `core/road_ground.gd` | Road and terrain meshes per cell, the road texture, background streaming, the truck's contact with the ground. |
| `core/look.gd`, `data/regions.json`, `shaders/`, `textures/` | Shared photo materials, regions of India, quality levels. |
| `core/plants.gd`, `core/plant_field.gd` | Trees, bushes and grass. |
| `core/mesh_kit.gd`, `core/truck_model.gd`, `core/cab_interior.gd`, `core/mirrors.gd`, `core/prop_models.gd`, `core/horizon.gd` | The mesh builder, the truck, the 3D cab and its live mirrors, the yard's toll plaza, the hills. |
| `web/` | The browser version's loading page, the credits page and the readme that goes into the Windows zip. |
| `tools/assets/` | Downloads the CC0 photos (with checksums) and makes the pictures in `textures/`. Not needed to play. |
| `core/autodrive.gd`, `core/collision.gd` | The autopilot (pure pursuit); box collision with a grid broad phase. |
| `core/axle.gd`, `core/ledger.gd`, `core/money.gd`, `core/contract.gd`, `core/toll.gd`, `core/economy.gd`, `core/business_clock.gd` | Axle loads, paise accounting, the job state machine, game time. |
| `core/road_run.gd`, `core/bay.gd` | Phase 3: the road delivery (orders, sites, tolls, fuel, meal, rest, save and restore) and the parking-bay rule. |
| `core/road_sites.gd`, `core/site_models.gd` | Phase 3: the depots, fuel station and toll gantries, loaded and freed with their road cell. |
| `core/traffic.gd`, `core/traffic_models.gd`, `core/traffic_view.gd` | Phase 3: traffic rules, vehicle models, and the pool that draws the nearby ones. |
| `core/day_night.gd`, `core/weather.gd`, `core/sky_rig.gd` | Phase 3: the sun and sky by time and date, the seeded weather, and what applies them to the scene (fog, rain, headlights). |
| `core/gps.gd`, `core/gps_card.gd` | Phase 3: route guidance and its on-screen card. |
| `core/map_panel.gd` | The map screen (**M**) and its own destinations for the GPS. |
| `core/junctions.gd` | Paves junctions from the outlines of the roads that meet, with edge lines, lane lines, stop lines and crossings. |
| `core/market.gd`, `core/company.gd`, `core/office.gd`, `core/office_panel.gd` | Phase 4: the daily order boards, the player's company and its books, the office screen. |
| `core/town_models.gd`, `core/depot_models.gd`, `core/truck_bodies.gd`, `core/season.gd` | Phase 4: town buildings and people, the six depots, truck bodies, the look of each month. |
| `core/save_store.gd`, `core/controls.gd`, `core/data.gd` | Save files, input actions, JSON loading. |
| `data/*.json` | Truck, job, toll and yard numbers (fictional design targets). |
| `map/nh48_sira_30km/`, `data/road_job_30km.json` | The compiled 30 km map; its depots, cargo, prices and company terms. |
| `map/nh48_sira/` | The compiled pilot map, its manifest, verification report and credits. |
| `tools/map/` | The offline pipeline and its tests. |
| `tools/` | Benchmark and screenshot helpers. |

When you export the game, include `*.json` and `*.txt` or the `data` and `map` folders will be incomplete. `export_presets.cfg` already does this.

## Known limitations

* There is one real road, 30 km of it, in one district. The region looks (**O**) only change the scenery on that road. Weather always follows the table for this part of Karnataka, whichever look is shown.
* The map covers a band along the highway. Side roads end at barriers, and the ground stops where the data stops.
* Traffic runs on the two carriageways and on the main road through Sira. It does not turn off, use the depot roads or stop at junctions. People and animals in the towns stand still and cannot be hit. There are no traffic police or fines.
* Hired drivers are figures in the books: you do not meet their trucks on the road.
* Prices, wages, loan terms, wear and pay are invented and have been balanced only by calculation, not by playing.
* There is no fatigue model: resting only moves the clock. There is no sound.
* The look has been judged only from screenshots and by tests of the geometry. Nobody has played it and said it feels right. The verge plants are sparse, vehicles have no drivers behind the glass, and signs are plain.
* The practice jumps (**1**, **2**, **3**, **Tab**) refill the tank and clear damage without charging for it. Damage is repaired and paid for only on trucks you own.
* The autopilot's route after a missed turn contains a sharp (up to 85°) local turn that is fine for a truck here but has not been judged by a driver.
* Where a side road runs alongside the carriageway at a slightly different height, the truck's height can step by about 0.12 m for a few frames (seen at one southbound side road). The grade it reports can be a few percent off for a few metres at joints.
* The map is an unreviewed snapshot (see above). Signs are English only. Headlights work on the road (they switch themselves on at dusk and in heavy rain; there is no manual switch). Indicators are shapes only and do nothing.
* The driving numbers are plausible design targets, not measurements of any real vehicle.
* Frame times were measured only on the development laptop, on small scenes, with a scripted drive.

## What comes next

First, somebody should play a few jobs and say what feels wrong: no automated test can judge handling, traffic, the look or whether the pay feels fair. Then sound, and more of the corridor (Tumakuru to Chitradurga), which needs more map data to be downloaded. After that Phase 5: neighbouring states.
