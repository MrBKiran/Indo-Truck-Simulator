# Handover: old laptop to RTX laptop

Written 2026-12-24 for whoever continues the work, person or AI. `README.md` explains the game, the keys, the files and the measurements. This page holds what the README does not: where things stand, the rules, the traps and the next task.

## Where things stand

* Phases 0 to 4 are built: 30 km of NH 48 around Sira, eight trucks, jobs, your own company, traffic, weather, day and night, a map screen.
* The game is hosted for free: <https://mrbkiran.github.io/Indo-Truck-Simulator/> (browser version, with the Windows zip beside it).
* Everything is committed. `main` holds the source and `gh-pages` holds only the published builds.
* **Not verified:** nobody has played a delivery by hand and reported back, the controller is untested, and no person has compared the map with the real road.

## What git does not hold

A clone is enough to play, change the game and run most tests. These are only in the copied `openworld car` folder:

| Folder | Needed for |
| --- | --- |
| `map_data/raw` | Rebuilding or extending the map. Without it the map compile tests are skipped, not passed. |
| `assets_raw` | Rebuilding `textures/` from the original photos, for example at a higher resolution. |
| `tools/godot`, `tools/godot_templates` | Godot 4.8 itself, and exporting the browser and Windows versions. |
| `tools/pages` | The publishing folder (a clone of `gh-pages`). |
| `claude_notes` | The assistant's notes from the old laptop. |

Saved games are in `%APPDATA%\IndiaByTruckYard` on each laptop and were not moved.

## First hour on the RTX laptop

1. In the `openworld car` folder run `powershell -ExecutionPolicy Bypass -File .\check_laptop.ps1 -Tests -Speed`. It checks the copy, runs the 12 test groups and two speed drives, and writes `laptop_report.txt`. The report that came with the copy describes the old laptop until then.
2. Check that "Drawn by" names the Nvidia card. If not, follow step 5 of `START_HERE_RTX_LAPTOP.md`.
3. For Claude: read this page, `README.md`, `claude_notes` and `laptop_report.txt`, and save the notes to your own memory, because it did not travel with the folder.
4. Play one delivery and write down what feels wrong. That feedback has been missing since Phase 1.

## Next task: an "Ultra" graphics level

Goal: look clearly better on the RTX 5050 while the old laptop (Intel HD 520) stays at about 30 fps at 1280 x 720. Low and medium must not get heavier.

* The levels are the `QUALITY` table in `core/look.gd`, applied by `apply_quality()` and cycled with **F2**. A fourth row is the start, but these index by level or read its fields too: the anti-aliasing list and shadow splits in `apply_quality()`, `SIZE` and `EVERY` in `core/mirrors.gd`, and `core/plant_field.gd`.
* Candidates: longer and sharper shadows, farther real trees, denser grass, larger mirror pictures, more traffic, a longer view, larger textures, and a window larger than 1280 x 720.
* `tools/road_bench.gd` has no switch for the graphics level (its `low` means 960 x 540), so it needs one before Ultra can be measured.
* Stay in the Compatibility renderer first. Every shader is tuned for it (see `shaders/sun.gdshaderinc`), and the browser version can use nothing else. Decide on Forward+ only from pictures and numbers.
* Done means: before and after pictures from the cab and from outside, measured speed on the RTX laptop, all tests passing, and low and medium unchanged.

After that: whatever the hand-played delivery shows, then sound (there is none), then more of the corridor (Tumakuru to Chitradurga), then Phase 5, neighbouring states.

## Rules the owner has set

* No Claude co-author line or other AI attribution in commits.
* Hosting must stay free.
* Ask before every download, naming the file, source and size.
* Never invent results. Measure speed after each milestone, and do not call something done only because it compiles.
* Realism is the bar. Flat low-poly looks were rejected twice. Euro Truck Simulator 2 is the model for the feel, but nothing may be copied from it: vehicles stay unbranded and assets original or CC0.
* Show India's real variety of soils, plants, hills and coasts.
* The driver's seat is the main view, and the info panels stay hidden until **H**.
* The OpenStreetMap credit stays on screen (licence requirement).
* The owner is new to game development: do the work and explain in plain words.

## Open problems

* **Speed on the old laptop is not settled:** 34 to 45 fps in one session, 29 in a later one, cause unknown.
* Traffic does not turn off or stop at junctions. People in towns stand still. Indicators do nothing.
* The truck's height can step about 0.12 m for a few frames beside one southbound side road.
* The browser version is tested only in Chrome on the old laptop.

## Traps

* **Photograph junctions from above and from the cab** (`tools/survey_shot.gd`) before calling road work finished. Tests passed while the roads looked wrong.
* **Build models while loading, not while driving.** Anything made on first use during a drive freezes the game for 100 ms or more.
* **Every new lit shader needs an `#ifdef ONE_PASS` branch**, or the browser version breaks. A check in `tests_look.gd` catches this.
* Use `Look.solid()` instead of a plain `StandardMaterial3D`, which comes out too bright here.
* Write `var x: float = ...`, not `:=`, when the right side has no fixed type.
* Traffic must remove its collision box when it drives away. It once left invisible walls.
* Speed on one computer can vary a lot between runs. Close other programs and quote ranges.

## Commands

Run from this folder. `<godot>` is `..\..\tools\godot\Godot_v4.8-stable_win64_console.exe`.

| Job | Command |
| --- | --- |
| All tests | `.\run_tests.ps1` |
| Speed on the highway, from the cab | `<godot> --path . --script res://tools/road_bench.gd -- highway cab traffic=medium` |
| Pictures of the road | `<godot> --path . --script res://tools/look_shot.gd -- <output folder>` |
| Browser version | `<godot> --headless --path . --export-release "Web" build/web/index.html` |
| Windows version | `<godot> --headless --path . --export-release "Windows Desktop" build/windows/IndoTruckSimulator.exe` |

**To publish:** make both exports. Copy `build/web/index.*` and `web/credits.html` into `tools/pages`. Zip the exe with `web/README_WINDOWS.txt` (as `README.txt`) inside a folder called `IndoTruckSimulator`, and save it there as `IndoTruckSimulator_Windows.zip`. Commit and push `gh-pages`. The page updates in a minute or two.

**Git:** sign in to GitHub as MrBKiran on the first push. If it picks another account, use `git -c credential.https://github.com.username=MrBKiran push origin main`. The copied folder keeps the commit name and no-reply address. A fresh clone does not, so set them there first:

    git config user.name MrBKiran
    git config user.email MrBKiran@users.noreply.github.com

Work on one laptop at a time: push on one, then pull on the other.
