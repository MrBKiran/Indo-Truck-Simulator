# India by Truck

*Research and game design brief • 20 December 2026*

An original Indian road-freight simulator informed by Euro Truck Simulator 2, Indian freight practice and open geospatial data. This edition targets Godot 4.8 standard with GDScript and the Compatibility renderer on an Intel HD 520, 12 GB RAM and a 1 TB SSD. Begin with the optional training project on page 37.

**For Claude** — Start with section 36 for your task. Use sections 29–33 and 37–40 as the implementation and test plan. Read sections 6–12 before building any real roads. The executable checks follow the bibliography. All page numbers refer to the PDF edition and match the section numbers here.

## Contents

- 02  Start here
- 03  ETS2 research
- 06  NH 48 pilot and expansion
- 10  OpenStreetMap pipeline
- 13  Trucks and driving physics
- 16  Traffic and rules
- 18  Seasons and weather
- 21  Dhabas, tolls and paperwork
- 23  Jobs, accounts and fleet
- 27  Cab and controls
- 29  Engine and data contracts
- 32  Milestones and tests
- 34  Rights and field review
- 36  Prompt for Claude
- 37  Run the Godot yard
- 38  HD 520 performance test
- 39  Road streaming
- 40  All 36 jurisdictions
- 41  Linked sources
- Appendix A  Executable reference checks

## 02  From a practice yard to Indian highways

*Use the supplied Godot yard to test this laptop. The first public-road delivery comes later.*

The long-term design covers India’s 28 states and eight union territories wherever a freight route can be verified. The first corridor links Tumakuru and Chitradurga on NH 48. Keep real turns, stops and landmark order. Compress quiet stretches to keep trips playable. [R01](https://www.dpiit.gov.in/static/uploads/2025/07/b9d568bd11371e45d0e389bddb0dd32f.pdf#page=18) [E16](https://www.india.gov.in/directory/contact-directory/state-uts)

### Start with the small download

Use the free standard Godot 4.8 editor, GDScript and Compatibility rendering. The reference PC has an Intel Core i7 of unknown model, Intel HD Graphics 520, 12 GB of shared system RAM and a 1 TB SSD. Try the single-lane delivery exercise on page 37. No new graphics card is needed to try it.

The separate starter project includes one truck and a fictional yard. Its measurements help decide what to add next. The report describes the larger game. Section 36 gives Claude a specific development task. Give it the Markdown file and the extracted starter project.

### Reading guide

**What has been verified** — The reference calculations and Godot logic were checked without a display. The laptop’s frame rate, Windows graphics, real-world truck handling and the current road alignment remain unverified. Bracketed codes lead to sources. Game prices, limits and budgets are examples.

## 03  Why the first job works

*A borrowed truck lets a new player learn to drive before taking on financial risk.*

The original Euro Truck Simulator 2 (ETS2) manual starts a quick job with a loaded, borrowed vehicle. Ownership shifts responsibility for getting to the pickup, buying fuel and paying for repairs. Later systems add trailer ownership and a market for compatible cargo. Those changes give the same road a different economic meaning. [S03](https://cdn.akamai.steamstatic.com/steam/apps/227300/manuals/ETS2_manual_en.pdf#page=7) [S06](https://blog.scssoft.com/2018/08/update-132-appetizer-trailer-ownership.html) [S07](https://blog.scssoft.com/2025/02/under-hood-cargo-system-redefined.html)

| Feature | What ETS2 models | Indian design response |
| --- | --- | --- |
| First contract | An employer supplies equipment. The player practises the journey. [S03](https://cdn.akamai.steamstatic.com/steam/apps/227300/manuals/ETS2_manual_en.pdf#page=7) | Begin at a dispatch gate with a weighed, sealed box truck. Show the driver’s fee and who pays expenses. |
| Owner-driver | Better-paying work also introduces operating costs. [S03](https://cdn.akamai.steamstatic.com/steam/apps/227300/manuals/ETS2_manual_en.pdf#page=7) | Show take-home estimates after tolls, fuel, empty travel and a service reserve. Let the owner choose when to leave. |
| Equipment | Vehicle and trailer choices affect the cargo available. [S01](https://eurotrucksimulator2.com/about.php) [S06](https://blog.scssoft.com/2018/08/update-132-appetizer-trailer-ownership.html) [S07](https://blog.scssoft.com/2025/02/under-hood-cargo-system-redefined.html) | Start with a fixed body. Changing to a ventilated or chilled body affects empty mass, eligible loads and expenses. |
| Used vehicles | Mileage, component damage and wear inform the purchase. [S08](https://blog.scssoft.com/2023/10/149-update-used-truck-dealers.html) | Provide an inspection card with tyre life, repairs due, downtime and first-month cash needs. |
| Growth | Garages, hired drivers and a fleet create a company to manage. [S02](https://store.steampowered.com/app/227300/Euro_Truck_Simulator_2/) | Let a depot manager dispatch two drivers. Give each truck a real position and an available time. |

SCS also describes showing the current and next skill levels and offering a tow back to the road. Use progress to unlock new work, such as fragile parts after several careful deliveries. Offer roadside recovery with a clear destination, price and time cost. [S14](https://blog.scssoft.com/2026/05/euro-truck-simulator-2-159-update.html)

### The decision that should bring the player back

A backhaul is a paid load carried on the return journey. A low-paying job near the delivery gate can be worth more than a premium job 70 km away. Put the cost of reaching the next yard on the offer card. Let a regular customer reveal tomorrow’s pickup window before the player commits.

**First-session test** — A new player should be able to explain what they earned, why the truck pulled differently after unloading and which expense will become theirs after buying it.

## 04  How a place becomes recognisable

*Keep the decisions and landmarks a driver remembers. Shorten the uneventful distance between them.*

ETS2 uses a designed representation of real Europe. SCS describes deliberately omitting roads, choosing a scale and investing substantial manual work in the map. Its Greece research trip illustrates how field references inform a region. There is no basis here for assuming ETS2 streams an exact road database or uses OpenStreetMap internally. [S04](https://blog.scssoft.com/2012/04/map-is-never-big-enough.html) [S05](https://blog.scssoft.com/2024/04/greece-research-trip.html)

The benchmark fleet includes DAF, Iveco, MAN, Mercedes-Benz, Renault Trucks, Scania and Volvo. SCS also documents recording individual vehicles at multiple microphone positions and taking reference photographs of cab details. For each Indian truck, commission a distinct cabin and sound recording once rights are clear. [S18](https://blog.scssoft.com/2026/06/euro-truck-simulator-2-holland-style.html) [S19](https://blog.scssoft.com/2017/03/sound-recording-scania-s-and-r.html)

| Real-world cue | Documented approach | What our driver should notice |
| --- | --- | --- |
| Vehicles | Licensed manufacturers supervise vehicle representation. Cab, engine, gearbox, mirrors and paint are configurable. [S01](https://eurotrucksimulator2.com/about.php) | A different wheelbase changes a tight turn. A cab change moves the eye point and mirrors. A paint change leaves handling alone. |
| Road feel | SCS discusses suspension, braking, centre of gravity, steering response and wheel contact. [S09](https://blog.scssoft.com/2026/01/158-update-physics-collisions-changes.html) [S10](https://blog.scssoft.com/2018/11/euro-truck-simulator-2-update-133-open.html) | A loaded truck starts slowly, leans under a sudden input and needs more care on descents. Avoid fixed penalties unrelated to tyre grip. |
| Light and rain | Rain on the glass, lighting, night skies and weather effects influence what the driver sees. [S10](https://blog.scssoft.com/2018/11/euro-truck-simulator-2-update-133-open.html) [S11](https://blog.scssoft.com/2023/10/149-update-hdr-skyboxes-moon-and-new.html) | Show spray from a bus before the rain reaches the cab. Wet roads remain reflective as the rain eases. |
| Guidance | The 1.58 release describes separate widgets for driving information. [S16](https://blog.scssoft.com/2026/02/euro-truck-simulator-2-158-update.html) | Let players hide the overlay, enlarge mirrors or move the job clock. Physical signs must still guide a delivery. |
| Freight work | Dynamic loading was introduced for selected cargo and compatible depots. [S15](https://blog.scssoft.com/2025/10/157-update-dynamic-cargo-loading.html) | Choose one convincing dock interaction. Update mass, suspension, inventory and documents in one event. |

### Test recognition without a place-name overlay

Approach a bypass with the navigation display off. Drivers should identify the turn from road geometry, script, destination order and a landmark. Record the first landmark they mention and where they expected a lane change. Fix the approach before adding more roadside props.

## 05  Which systems deserve the budget

*Use the reference game’s public history to decide what needs a prototype and what can wait.*

| System | What the reference establishes | Implementation decision |
| --- | --- | --- |
| Training | Driving Academy gives space to practise manoeuvres and reversing. [S12](https://blog.scssoft.com/2024/10/driving-academy-release.html) | Ship a short yard lesson in the first build. Reset cones immediately. Repeat a difficult bay without redoing the haul. |
| Rest | ETS2 makes simulated fatigue optional. [S03](https://cdn.akamai.steamstatic.com/steam/apps/227300/manuals/ETS2_manual_en.pdf#page=7) | Use visible tiredness and optional reminders. A driver can stop, request assistance or disable the mechanic. |
| Road events | SCS temporarily disabled detours in 1.59 while keeping random road events. [S14](https://blog.scssoft.com/2026/05/euro-truck-simulator-2-159-update.html) | Separate a visual incident from a closure. Require a proven truck-legal exit before blocking the route. |
| Special loads | Oversize content uses designated routes in the Special Transport expansion. [S17](https://blog.scssoft.com/2025/11/nordic-horizons-trondheim-big-in-nordic.html) | Author a surveyed machinery run much later. Check clearance, support vehicles and every turn in advance. |
| Online activity | World of Trucks provides community features. Convoy synchronises traffic, time, weather and jobs. [S02](https://store.steampowered.com/app/227300/Euro_Truck_Simulator_2/) [S13](https://blog.scssoft.com/2021/07/euro-truck-simulator-2-141-release.html) | Design offline first. Later make one host authoritative for traffic, clock, weather, job claims and toll receipts. |
| Map growth | SCS combines fieldwork with selective network expansion. [S04](https://blog.scssoft.com/2012/04/map-is-never-big-enough.html) [S05](https://blog.scssoft.com/2024/04/greece-research-trip.html) | Add corridors that create a useful junction or a return market. Every extension should change an existing dispatch decision. |

A further lesson comes from ETS2’s West Balkans rest areas, which range from small lay-bys to dedicated truck stops. Give facilities a position and a purpose. A driver who needs sleep should care which side of the road a stop serves and whether a bed is available. [S20](https://blog.scssoft.com/2023/08/west-balkans-gas-stations-truck-stops.html)

### Give the Indian game its own identity

Build around the relationship between driver, dispatcher and loading yard. A missed market window, a full parking area or a profitable backhaul should matter as much as a difficult turn. The regional calendar, rest services, job rules and dialogue below are original proposals.

**Production boundary** — The benchmark covers documented behaviour across releases. Dates and versions identify the evidence. They do not establish that every feature is present in every edition. Use original interface designs, vehicle art, audio, maps, company names and missions.

## 06  A first drive, minute by minute

*The player should learn one new skill at each stop, with room to make a mistake.*

The session below is the M3 public-road tutorial. The time bands are real minutes at the controller. Ordinary career runs use the weather generator and job calendar. The player can skip instruction, use automatic gears and request parking help.

| Minutes | Driver’s task | Simulation and feedback |
| --- | --- | --- |
| 0 to 3 | Pick up a ready-loaded truck. Set mirrors, confirm the seal and release the parking brake. | Show 8,000 kg of parts and 15,500 kg gross. Run a slow left turn past a cone so the inside rear wheel is visible. |
| 3 to 7 | Leave the yard and join the correct carriageway. | A bus is visible before the merge. The route prompt names the destination. The learner can wait for a second safe gap. |
| 7 to 15 | Pass the first toll and encounter a shower. | The driver sees a lane sign, queue, tag result and receipt. The passing bus creates spray. Wipers remove water only inside their swept arcs. |
| 15 to 20 | Decide whether to stop near Sira. | Offer a signed, reachable pull-off. Show spaces, services and delivery slack. Stopping is optional. Missing it offers a later stop or onward route. |
| 20 to 32 | Pass Hiriyur and the second toll. | A slow vehicle makes the driver choose between following and passing. Any work zone keeps a usable lane. Rain eases while the pavement stays wet. |
| 32 to 42 | Turn off, present the manifest, reverse and unload. | Choose assistance or a narrow bay. Confirm the receiver, grade the load once, settle the driver’s fee and offer the next job. |

### A second run should feel different

Reverse direction with a light load after sunset. Keep the same landmarks, change the legal approaches, alter the traffic mix and let closing time matter. Run one dry tutorial seed as an alternative for photosensitive players or low-end devices.

**Scope check** — The 42-minute schedule is a playtest target. The worked timing example on page 9 estimates moving time separately. Loading screens, queues and learning to reverse can extend a session.

## 07  A connected India, one road at a time

*Use the national network to plan expansion. Only mark a road as playable after testing it in both directions.*

Use the Golden Quadrilateral as a backbone and the national checklist on page 40 to plan branches. NH 48 connects multiple industrial regions. Karnataka’s freight plan also identifies links such as NH 66 and NH 44. Each row proposes a game region, with any additional connectors subject to route review. [R01](https://www.dpiit.gov.in/static/uploads/2025/07/b9d568bd11371e45d0e389bddb0dd32f.pdf#page=18) [R02](https://egazette.gov.in/WriteReadData/2026/272038.pdf#page=2) [R09](https://nhai.gov.in/nhai/Doc/21sep17/Feasibility_Report.pdf#page=19)

| Order | Proposed geography | New reason to drive there |
| --- | --- | --- |
| 01  Interior Karnataka | Tumakuru to Chitradurga on NH 48. Extend southeast via Nelamangala towards Bengaluru after the pilot. | General goods, components and agricultural backhauls. Establish divided-road traffic, tolls and industrial yards. |
| 02  Two southern branches | Continue NH 48 towards Bengaluru, Krishnagiri, Vellore and Chennai. Expand northwest towards Davanagere, Hubballi and Belagavi. [R01](https://www.dpiit.gov.in/static/uploads/2025/07/b9d568bd11371e45d0e389bddb0dd32f.pdf#page=18) [R02](https://egazette.gov.in/WriteReadData/2026/272038.pdf#page=2) | Introduce a second state and script, a port appointment, longer return runs and different rainy months. |
| 03  Western coast | Connect a reviewed Ghat crossing to Mangaluru and the NH 66 coast. Extend the inland trunk through Kolhapur, Pune and Mumbai. [R01](https://www.dpiit.gov.in/static/uploads/2025/07/b9d568bd11371e45d0e389bddb0dd32f.pdf#page=18) [R02](https://egazette.gov.in/WriteReadData/2026/272038.pdf#page=2) | Teach descent control and trailer tracking. Add port queues, rain gradients and a lawful alternative to a restricted crossing. |
| 04  West and north | Extend through Gujarat and Rajasthan towards Delhi. Branch into the northern plains. [R02](https://egazette.gov.in/WriteReadData/2026/272038.pdf#page=2) | Add longer industrial contracts, hot-season cooling demands and winter visibility risk. Price return work across several hubs. |
| 05  East and northeast | Build NH 16 coastal sections towards Odisha and West Bengal. Investigate a separate verified connection into Assam. [R10](https://apsac.ap.gov.in/wp-content/uploads/2025/09/DSR-Reports/NTR.pdf#page=47) | Port and agricultural freight, storm planning, river crossings and flood-related waiting. Validate local road access independently. |
| 06  Mountain operations | Only after grade and access tests, research a Himalayan route. Zoji La closures illustrate changing availability. [R11](https://newsonair.gov.in/vehicular-traffic-suspended-on-zojila-pass-following-multiple-avalanches/) | Seasonal access windows, controlled departure and safe holding yards. Never turn a real closure into a reward for driving through. |

**Expansion rule** — Each new hub gets at least one inbound and outbound cargo, a usable rest option, recovery coverage and an updated sign set. Show planned regions as unavailable. Never route through scenery-only roads.

## 08  The NH 48 route survey

*Use historical road markers as checks on a new import. Verify each direction independently.*

NHAI engineering material describes the Tumkur to Chitradurga section of NH 48, formerly NH 4, from km 75 to 189. The 114 km difference is a planning reference. Chainage means distance measured along a project alignment from its defined origin. [R03](https://nhai.gov.in/nhai/sites/default/files/2020/Draft-EPC-Agreement-39.pdf#page=167)

Corridor order, by increasing project chainage. Tumakuru end → Karjeevanhally → Sira bypass → Hiriyur → Guilalu → Chitradurga end. This is an itinerary only. See the survey table for the historical markers.

| Reference point | Marker or lead | What to check in the current extract |
| --- | --- | --- |
| Tumakuru end | km 75 vicinity | Choose a legal industrial connector and build an original yard. Confirm a path to the other carriageway for the return. |
| Karjeevanhally | km 104.530, ID 17001 | Look near 13.612918 N, 76.953866 E. Search spelling variants including Karajeevanahalli. [R04](https://nhai.gov.in/nhai/Doc/20dec16/Marshal.pdf#page=4) [R05](https://ihmcl.co.in/wp-content/uploads/2025/08/NH-Toll-2.pdf#page=1) [R06](https://www.netc.org.in/PDF/netc/Plaza-Master-May-2025.pdf#page=48) |
| Sira bypass | km 119.720 to 120.302 | Check the SH 58 crossing and service roads. Find a safe pull-off for a fictional dhaba. [R03](https://nhai.gov.in/nhai/sites/default/files/2020/Draft-EPC-Agreement-39.pdf#page=167) |
| Hiriyur and SH 19 | km 156.610 to 157.210, then 160.200 to 160.800 | Preserve two distinct decision points. Avoid joining the lower road directly to the through lanes. [R03](https://nhai.gov.in/nhai/sites/default/files/2020/Draft-EPC-Agreement-39.pdf#page=167) |
| Guilalu | km 172.767, ID 17002 | Look near 14.053778 N, 76.560573 E. Check lane layout and any new bypass or collection arrangement. [R04](https://nhai.gov.in/nhai/Doc/20dec16/Marshal.pdf#page=4) [R05](https://ihmcl.co.in/wp-content/uploads/2025/08/NH-Toll-2.pdf#page=1) [R06](https://www.netc.org.in/PDF/netc/Plaza-Master-May-2025.pdf#page=48) |
| Chitradurga end | km 189 vicinity | Place a receiving warehouse and separate grain pickup. Confirm turnaround space and the approach from the south. |

**Evidence limits** — These leads combine an engineering schedule, 2016 chainages and 2025 lists. Older records use NH 4. Coordinates are search hints in latitude, longitude order. They establish neither current toll charges nor exact lane positions. The two historical markers are 68.237 km apart along that chainage.

## 09  Two distances and one business clock

*Keep vehicle physics in metres and seconds. Account for the longer journey that the player experiences in compressed form.*

Maintain a monotonic mapping from each drivable segment to its represented length. A 1:6 segment means a kilometre driven represents six kilometres of travel. Preserve stops, blind corners, merging lanes and decision areas close to 1:1. Compress only stretches that have little interaction.

Scale example. Twelve represented local kilometres become 12 playable km at 1:1. The other 108 represented kilometres become 18 playable km at 1:6. Total 120 represented km and 30 playable km.

### A measurable target for the first corridor

For a test route, add two fictional 3 km connectors to the 114 km marker span. Keep 12 km of the resulting 120 km at full size and compress the other 108 km to 18 km. The player drives 30 km. Use this for timing tests until a measured OSM path replaces it. [R03](https://nhai.gov.in/nhai/sites/default/files/2020/Draft-EPC-Agreement-39.pdf#page=167)

At a steady 60 km/h, 30 km takes 30 real minutes while the business clock advances 120 minutes. For a mixed run at 45 km/h through the 12 km of local detail and 60 km/h elsewhere, moving time becomes 16 + 18 = 34 real minutes. The business clock advances 16 + 108 = 124 minutes. Add stops separately.

### Keep the clocks consistent

Track signed route progress for navigation and absolute wheel travel along the road for fuel and wear. Multiply local progress by the segment scale to obtain represented distance. Split steps that cross a scale boundary. Integrate simulation time at normal speed for handling, traffic gaps, stop lines and collision response.

Use the local multiplier for business time in free travel, easing to 1 in queues, yards and low-speed manoeuvres. Freeze both clocks on pause. A rest or loading action advances the business clock exactly once. Recompute dispatch, weather and arrival time after a skip.

SCS has described placing the sun by geographic location and time of day. Use the original latitude and longitude mapped from each road segment, the calendar date and the business clock. Drive east at dawn and west at dusk to test glare. Keep sunrise smooth across compressed sections. [S21](https://blog.scssoft.com/2015/08/set-your-gpss-ets2-update-120-open-beta.html)

**Anti-exploit rule** — Pay for the accepted route and load. Use actual represented travel for expenses. Driving in circles must cost money. A tow, reload or GPS remap contributes zero driven distance. Use physical metres for an imminent turn and clearly label remaining trip kilometres.

## 10  From OpenStreetMap to a road network

*Import a dated extract offline. Give each generated road a traceable source and a review status.*

### 1   Capture a reproducible snapshot

Get Geofabrik’s public Southern Zone .osm.pbf file. PBF is a compact format for OSM objects. Record its URL, OSM timestamp, download date, file digest, extraction polygon and tool versions. Keep the original read-only, outside the Godot project folder. Load only compiled local data into the game. The community index lists 5805462 as a candidate Karnataka NH 48 relation. Check its members and tags before use. [O01](https://download.geofabrik.de/asia/india/southern-zone/) [O02](https://wiki.openstreetmap.org/wiki/Karnataka-NH) [O03](https://wiki.openstreetmap.org/wiki/India/National_Highways_%28statewise%29)

### 2   Clip generously, then check what survived

Search for route relations, highway ways and name variants. Include ramps, median openings, alternate roads, stops and yard approaches. The box below is a preliminary longitude-first crop around the pilot. Refine it after inspecting the graph. A box alone does not identify the route.

```bash
osmium extract -b 76.12,13.25,77.28,14.33 -s smart -S types=restriction,multipolygon southern-zone-latest.osm.pbf -o pilot.osm.pbf
osmium check-refs -r pilot.osm.pbf
```

Use a fresh output path. Inspect the parent file separately for the full highway relation. A regional crop may omit members of long routes or boundaries. Resolve missing in-scope references from the parent, or widen the crop and run again. [O04](https://docs.osmcode.org/osmium/latest/osmium-extract.html) [O19](https://docs.osmcode.org/osmium/latest/osmium-check-refs.html)

### 3   Keep three distinct representations

| Layer | Stored content and owner |
| --- | --- |
| Source geography | Original node, way and relation identifiers, WGS84 coordinates, ordered tags, version and evidence. The importer owns this immutable snapshot. |
| Driving network | Directed carriageways, lane connectors, turn rules, grade, stop gates, lengths and confidence. A reviewer owns exceptions and signs off on truck access. |
| Playable world | Compressed splines, collision, lane markings, props, scenery, audio and streaming cells. Keep an explicit link back to network edges for GPS and testing. |

**Export gate** — Deliver a graph, a report of orphaned ends and conflicting restrictions, a reviewed list of stops and a diff against the last import. A road with unresolved critical access stays out of dispatch.

## 11  Route the truck, including the last turn

*A shortest path can strand a truck under a bridge, across a divider or at the wrong gate.*

| OSM evidence | Interpretation and fallback |
| --- | --- |
| highway, ref, name, old refs | Normalise spaces and split multiple route numbers. Retain local names and historical aliases. Do not select every road with the number 48 or discard an unnumbered ramp. [O03](https://wiki.openstreetmap.org/wiki/India/National_Highways_%28statewise%29) |
| oneway, junction, lanes | Build directed edges. Reverse oneway=-1. Use lanes:forward and lanes:backward relative to way order. Read turn:lanes in travel order. Left-hand traffic does not reverse source geometry. [O05](https://wiki.openstreetmap.org/wiki/Lanes) |
| bridge, tunnel, layer | Connect ways at real shared junctions only. Investigate mismatched levels. Two lines crossing on the map do not establish a turn. |
| access, motor_vehicle, hgv | Apply vehicle-specific access and supported conditions. Treat destination-only access as local access to a qualifying destination. Unknown private approaches require review. [O07](https://wiki.openstreetmap.org/wiki/Key%3Ahgv) |
| maxheight, maxwidth, maxlength, maxweight | Parse units. Compare actual mass separately from rated mass, axle restrictions and body clearance. A missing limit is unknown. For critical structures require a reviewed pass. [O08](https://wiki.openstreetmap.org/wiki/Key%3Amaxweight%3Aconditional) |
| type=restriction | Compile no-turn and only-turn rules using from, via and to members, including chains of via ways, exceptions and conditional times. Hold unsupported cases for review. [O06](https://wiki.openstreetmap.org/wiki/Relation%3Arestriction) |

### Routing algorithm

Search states containing an edge, the relevant turn history and arrival time. First discard infeasible moves. Then rank feasible paths by predicted minutes, tolls converted to minutes and a documented manoeuvre penalty. Begin with Dijkstra. For time windows, track alternative arrival times and allow waiting only at approved holding points.

Attach each facility to a legal inbound and outbound gate. Check the complete path into its bay and back onto the network. If the player misses a turn, recompute from the current directed edge. If no permitted path exists, offer a safe wait, re-dispatch or recovery.

**Counterexample for testing** — A dhaba is 40 metres away across a divided carriageway. The next permitted turning point is 4 km ahead. Show the distance along the legal path or another stop. Never create a connection across the median to shorten the route.

## 12  From road lines to a believable drive

*The importer provides alignment. Junctions, road surfaces and the view from the cab need separate work.*

### Geometry pass

Store WGS84 coordinates in double precision. For this pilot a local projected system such as WGS84 / UTM zone 43N can provide metre-based coordinates. Record origin, axes, vertical datum and units. Convert once at the engine boundary. Maintain a test point north and east of the origin to catch swaps or mirroring. [E06](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html)

Preserve a road’s real bend sequence, junction order and signed destinations. Mark protected intervals around ramps, tolls, bridges, towns and blind crests. Fit curves between them, inspect curvature and recompute the vertical profile. Shortening a 1 km climb with 40 m rise to 200 m at the same rise would turn a 4% grade into 20%. Preserve the driving grade or leave that climb full length.

| Pass | Build | Reject if |
| --- | --- | --- |
| Terrain | Use a licensed elevation model as a broad surface. Copernicus GLO-30 includes vegetation and buildings. Fit the roadway separately. [O09](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM) [O10](https://documentation.dataspace.copernicus.eu/APIs/SentinelHub/Data/DEM/resources/license/License-COPDEM-30.pdf#page=1) | A tree canopy becomes a bump, a bridge dips into water or the road cuts through a support. |
| Road cross-section | Generate left and right lane offsets, median, shoulder, barrier, camber, drains and transition pieces from a reviewed template. | There is a collision lip at a seam, a gap under a tyre or inconsistent lane ownership. |
| Junctions | Author swept paths, turn pockets, stop lines, signal phases and legal gaps. Test both the first rigid and a longer future vehicle. | An allowed turn puts a rear wheel over a barrier or forces a driver to reverse into through traffic. |
| Scenery | Use land cover for background variation. Hand-place signs and distinctive structures where the driver makes a decision. | A tree hides a sign on approach or a decorative track appears drivable on GPS. |

**Quality gate** — Drive every connector at night in rain. Compare the dry and wet collision surfaces. Generate a contact sheet from the cab every few hundred metres and at every decision point. File defects by edge ID and direction.

## 13  Which trucks belong on the road

*Start with a rigid freight truck whose cargo body sits on its chassis, then earn the complexity of multi-axle vehicles and articulated trailers.*

In ICCT’s FY 2020-21 truck sample, Tata, Ashok Leyland and VECV led sales. FADA’s FY 2025-26 commercial-vehicle table covers a broader category. Use these sources to prioritise research. Neither measures the vehicles passing this particular toll today. [V01](https://theicct.org/sites/default/files/publications/hdv-india-market-analysis-sept21.pdf#page=7) [V02](https://fada.in/images/press-release/169d329fc83770FADA%20releases%20FY%202026%20and%20March%202026%20Vehicle%20Retail%20Data.pdf#page=14)

| Manufacturer reference | Evidence from the cited variant | Proposed role |
| --- | --- | --- |
| Tata LPT 1916 | 3.3 L, 118 kW rounded, 475 Nm at 1,600 to 2,000 rpm in the leaflet. [V03](https://trucks.tatamotors.com/assets/trucks/files/brochures/2025-12/LPT%201916%20Leaflet%20English%20AW.pdf?VersionId=ti9TzmnTmaql211fwzyignFnQlOtlFwU#page=1) | Everyday rigid freight. Compare cowl and factory-cab configurations. |
| Ashok Leyland AVTR 1920 and ecomet Star 1915 | 1920 4x2 lists 147 kW, 700 Nm and six speeds. The 1915 launch lists 18.49 t gross. [V04](https://www.ashokleyland.com/backend/wp-content/uploads/2024/02/Long-Haul_1920_AVTR_4x2_Jan-2023.pdf#page=2) [V05](https://www.ashokleyland.com/in/pressrelease/ashok-leyland-launches-ecomet-star-1915-with-18-49t-gvw) | Distribution and line haul. Test body length, visibility and loaded turning. |
| Eicher Pro 3019 diesel | 18,500 kg gross, 134 kW, 600 Nm between 1,200 and 1,800 rpm. [V06](https://www.eichertrucksandbuses.com/heavy-duty-trucks/haulage/pro-3019) | Benchmark a medium-power rigid carrying cartons or packaged food. |
| Mahindra BLAZO X 28 Cargo | 28,000 kg gross, 206 kW, 1,050 Nm and six speeds on the cited sheet. [V07](https://www.mahindratruckandbus.com/pdf/hcv/blazo-brochure.pdf#page=3) | Heavier rigid. Test longer wheelbases, air braking and axle loading. |
| BharatBenz 5532T TORQSHIFT | 6x4 version lists 236 kW, 1,250 Nm and 12 forward gears. [V08](https://www.bharatbenz.com/trucks/hdt-t-specifications-5532t-6x4-79) | Later tractor for containers and highway work. |
| Tata Signa 5530.S | 6x4 leaflet lists 224 kW, 1,100 Nm and a nine-speed transmission. [V09](https://trucks.tatamotors.com/assets/trucks/files/brochures/2023-10/signa-leaflet.pdf#page=1) | Alternative sleeper tractor. Model trailer and kingpin loads separately. |
| Volvo FMX | The Indian range includes mining and quarry work. [V10](https://www.volvotrucks.in/en-in/trucks/models/volvo-fmx.html) | Specialist tipper and private haul roads. Limit ambient spawns to relevant areas. |

**Evidence discipline** — These references establish product examples only. Rights and market mix need separate checks. The LPT webpage and leaflet illustrate variant conflicts. Store source, model year, body and confidence per field. Never combine conflicting rows into a supposed factory specification. [V03](https://trucks.tatamotors.com/assets/trucks/files/brochures/2025-12/LPT%201916%20Leaflet%20English%20AW.pdf?VersionId=ti9TzmnTmaql211fwzyignFnQlOtlFwU#page=1) [V11](https://trucks.tatamotors.com/lpt/tata-lpt-1916)

## 14  Calibrating the first road truck

*Create a fictional 4x2 rigid with a fixed cargo box, a right-hand driving position and one powered rear axle.*

These targets go beyond the simple speed model in the practice yard. They do not describe an individual manufacturer’s model. Use kilograms, metres, seconds, newtons and litres internally. Show tonnes, km/h and km/L to the driver.

| Prototype field | Initial value or behaviour |
| --- | --- |
| Mass budget | 18,500 kg gross vehicle weight (GVW) limit. Ready-to-drive mass 7,500 kg includes the body, driver and starting fuel. Crated cargo adds 8,000 kg. Gross mass is 15,500 kg. Gross headroom is 3,000 kg before other limits. Use fictional axle caps of 7,500 kg front and 11,000 kg rear. |
| Dimensions | Length 9.0 m, width 2.5 m, height 3.6 m, wheelbase 5.0 m. Store front and rear overhang separately. Use the full envelope and a configurable clearance buffer. |
| Powertrain | Six forward gears and reverse. Starting ratio set 7.0, 4.1, 2.5, 1.6, 1.0, 0.78 and reverse −6.5. Final drive 4.5. Loaded tyre radius 0.50 m. Initial efficiency 0.90. |
| Torque curve | Interpolate 330 Nm at 800 rpm, 600 at 1,300, 600 at 1,800, 480 at 2,500 and 0 at the governed cutoff of 2,800. Smooth the limiter. Keep idle and clutch logic separate. |
| Load attachment | Use a deck anchor, cargo centroid and collision bounds. Recompute combined centre of mass, spring sag and axle loads on every confirmed change. |

### An axle check that should fail

Assume an empty front load of 3,400 kg and a rear load of 4,100 kg. For cargo centred 3.5 m behind the front axle, the additional rear share is 8,000 × 3.5 / 5 = 5,600 kg. The remaining 2,400 kg acts on the front. Totals are 5,800 front and 9,700 rear.

Move the cargo centre to 4.5 m. Rear load becomes 11,300 kg, over a fictional 11,000 kg rear test cap. Reject this placement even though gross mass is unchanged. Reposition the cargo before departure. Indian axle rules need a separate, current configuration review. [F03](https://morth.nic.in/sites/default/files/Advisory_regarding_revision_of_safe_axle.pdf#page=5)

**Engineering limit** — This static calculation is for a two-axle rigid on level ground. Suspension load sharing, dynamic transfer and articulated combinations require their own models.

## 15  Make the load felt through the controls

*A heavier vehicle should change the driver’s decisions before the speedometer tells them why.*

### A simple physics check

At 600 Nm in first gear, the ideal wheel force is 600 × 7 × 4.5 × 0.90 / 0.50 = 34,020 N before tyre limits. On a 4% climb, the approximate gravitational resistance of the 15,500 kg truck is 15,500 × 9.81 × 0.04 = 6,082 N. Rolling resistance, drag, rotating inertia, clutch slip and available grip still affect acceleration.

Use this calculation to check the engine model. If the physics solver already applies wheel torque and gravity, do not apply those forces again. Use _physics_process at 60 Hz for the yard. For later wheel physics, record slip and suspension travel. Godot documents limitations in VehicleBody3D. Validate a custom controller against measured handling before promising realism. [E04](https://docs.godotengine.org/en/stable/classes/class_vehiclebody3d.html)

| System | Behaviour to implement | Check in the cab |
| --- | --- | --- |
| Steering | Steer front wheels with inner and outer angles. Reduce keyboard sensitivity with speed. Allow separate wheel calibration. | Inside rear tyre tracks inward on a turn. A long rear overhang swings out. |
| Transmission | Offer automatic, sequential and manual clutch modes. Base shifts on load, grade, engine speed and throttle, with hysteresis. | A hill causes a downshift. Holding the throttle steady must not alternate gears every second. |
| Braking | Provide service, parking and engine brakes. Later add air pressure, low-air warning, heat and fade for applicable equipment. | Show a visible warning before degraded performance. Test repeated descents at equal initial speed. |
| Tyres and contact | Combine braking and lateral grip. Surface wetness changes friction. Preserve suspension contact across seams. | Under the same input, a wet emergency stop should be measurably different. Avoid a fixed extra stopping distance per tonne. |
| Trailer, later | Model fifth wheel, kingpin, landing legs, articulation, brakes, coupling tolerance and a disconnect interlock. | Reject misalignment. Reverse into a bay, uncouple safely and prove the tractor is free to pull away. |

**Acceptance drive** — Repeat a level start, 4% climb, slalom and brake test empty and loaded. Record results under matching inputs. Use measured vehicle data before claiming accurate stopping distances or handling.

## 16  Traffic rules the player can read

*The dashboard, roadside signs, route planner, penalties and AI must consult the same rule record.*

### Establish the baseline, then review local exceptions

A parliamentary reply on the 2017 driving regulations describes keeping left and using the left lane for heavy vehicles on multilane carriageways, with overtaking exceptions. Build left-hand circulation, right-hand driving positions and correct roundabout approaches into every road template. Check local markings. [F01](https://sansad.in/getFile/annex/254/AS70.pdf?source=pqars#page=2)

The 2018 national notification summary gives these goods-vehicle category ceilings. Use them as dated research inputs. Have a reviewer check amendments, posted limits, municipal overlaps and vehicle restrictions before publishing a corridor. [F02](https://www.pib.gov.in/newsite/PrintRelease.aspx?lang=2&reg=48&relid=180766)

| Road category in the 2018 table | N class | Game treatment |
| --- | --- | --- |
| Access-controlled expressway | 80 km/h | Validate vehicle access and any lane-specific rules before offering a route. |
| Divided carriageway, four or more lanes | 80 km/h | Resolve approaches, town limits and work zones individually. |
| Within municipal limits | 60 km/h | Use georeferenced local zones. A change of scenery alone cannot trigger a fine. |
| Other roads | 60 km/h | Set a lower advisory speed for tight geometry separately from an enforceable speed. |

### Make each rule explainable

Store rule ID, direction, edge interval, vehicle class, effective date range, time of day, signed evidence and reviewer. Among applicable constraints use the most restrictive verified limit, accounting for explicitly superseded rules. Suppress disputed penalties until reviewed. Give the player a receipt showing the sign and event.

Build regulatory, caution, direction and reassurance signs from templates. A Kannada and English pilot needs actual local wording and sign-specific Hindi where applicable. MoRTH guidance distinguishes sign contexts. Match the observed language order, arrows, placement and destination names. [F05](https://morth.gov.in/sites/default/files/comprehensive_compendium_circular/602.58%20Amendment%20to%20Guidelines%20for%20provision%20on%20Expressway%20and%20National%20Highways_24.12.2024.pdf#page=27)

**Test at speed** — At 60 km/h a truck travels about 16.7 metres each second. A decision that needs six seconds of reading and lane preparation needs about 100 metres of unobstructed view before the manoeuvre. This gameplay check sets an initial sign-reading target.

## 17  Mixed traffic without random chaos

*Build drivers who can see, yield, hesitate and recover. Give the player time to understand what happened.*

The Indian Highway Capacity Manual distinguishes road types and notes the importance of speed differences in mixed traffic. Use traffic counts by road, direction and hour when available. The following casts are design starting points. [F04](https://crridom.gov.in/sites/default/files/files/Indo-HCM%20Snippets.pdf#page=23)

| Road environment | Likely cast to validate | Behaviour worth simulating |
| --- | --- | --- |
| Highway through lanes | Rigid trucks, tractors, buses, cars and light goods carriers | Slow climbs, longer passing gaps, return to the left, merging traffic and realistic queues behind a slow vehicle. |
| Town edge and service roads | Two-wheelers, auto-rickshaws, delivery vans, buses and pedestrians | Bus dwell, controlled lateral movement, stopping at shops and cautious entry from side roads. |
| Agricultural connector | Farm tractors, small carriers, bikes and occasional livestock where locally plausible | Slow gate turns, passing only with sight distance and advance warning of a crossing. No sudden spawning beside the cab. |
| Access-controlled road | Only vehicle classes cleared for the road | Use verified entrances, lane restrictions and shoulders. Keep unrelated market activity away from the mainline. |

### Behaviour model

Start with two moving vehicles in M2, then try four and six as performance permits. Far traffic uses route travel times and queue counts. Near the cab, simulate a driver’s look-ahead, desired speed, comfortable deceleration, gap acceptance and reaction time. Reserve conflict areas at merges and junctions. Check the swept area of a turning truck, including its trailer. Allow lateral offsets only when there is a free path.

Spawn behind an occluder or beyond sight. Never remove a visible vehicle to fix a queue. Detect a blocked junction, stop new entries, let the vehicle with precedence clear, then reopen. Log unresolved cycles. Weather and darkness lower target speed and increase following distance.

### Incidents with an exit

A stalled vehicle can occupy one verified lane. A full closure requires a truck-compatible diversion or a staffed holding point with a finite reopening time. Suppress an event if it would trap the player. Cancel penalties caused by a forced recovery. Display roadworks on the radio and the next approach sign.

**Regression test** — Block an exit while a bus overtakes the player. The bus should clear the conflict, following vehicles should yield, the GPS should update once and the delivery should remain possible.

## 18  Seasons change by region

*A global monsoon switch would make the wrong road wet at the wrong time.*

Use the India Meteorological Department (IMD) seasonal calendar as a first layer. Winter covers January and February, pre-monsoon March to May, southwest monsoon June to September, and the final quarter October to December. The northeast monsoon is especially important in parts of the southern peninsula. Local records decide the actual weather. [W01](https://mausam.imd.gov.in/chennai/imsimd/pdf/Breeze_Dec24.pdf#page=10) [W03](https://mausam.imd.gov.in/chennai/mcdata/ne_monsoon_2025.pdf#page=5)

### What the station records show

Mean monthly rainfall in millimetres, 1991-2020. These are station observations summarised over a climate period. They describe neither a particular trip nor a prediction for an entire state. Source names in parentheses identify the stations in the IMD tables. [W02](https://imdpune.gov.in/library/public/Climatological%20Tables%201991-2020.pdf#page=217)

| Station | Jul | Oct | Nov | Use in the game |
| --- | --- | --- | --- | --- |
| Mangaluru (Bajpe) | 1,095.8 | 230.5 | 80.7 | Long spells of wet pavement near the west coast. |
| Chitradurga | 82.5 | 151.9 | 53.4 | Keep the interior distinct. Allow an October peak. |
| Chennai (Meenambakkam) | 113.1 | 278.3 | 377.3 | Retain late-year rain on the east coast. |
| Jaipur | 190.5 | 19.4 | 1.9 | Give July and November different wet-day patterns. |
| New Delhi (Ayanagar) | 182.2 | 13.8 | 2.1 | Model winter fog separately from rainfall. |
| Guwahati | 283.4 | 117.9 | 17.6 | Combine regional rain with verified local drainage risk. |

Let seasons change the view and the jobs. Use locally reviewed planting and harvest windows to change field cover, busy market days and available loads. A harvested field should gradually lose its green cover. Wet shoulders darken sooner than dry ground and recover after drainage.

### Add hazards only where the geography supports them

Use the contrast across the Western Ghats when blending coastal and inland climate cells. Use a separate cool-season fog model on the Indo-Gangetic Plain. Keep snow and avalanche-related closures to researched high-altitude routes. Never use rainfall quantity alone to infer a road closure. [W04](https://mausam.imd.gov.in/imd_latest/contents/pdf/pubbrochures/Fog%20Information%20and%20Warning%20Services.pdf#page=2) [W05](https://mausamjournal.imd.gov.in/index.php/MAUSAM/article/download/2380/2189#page=3) [R11](https://newsonair.gov.in/vehicular-traffic-suspended-on-zojila-pass-following-multiple-avalanches/)

**A testable difference** — Bajpe averages 28.1 rainy days in July. Chitradurga averages 8.6. Loading one identical July preset for both stations would erase a key part of the drive. [W02](https://imdpune.gov.in/library/public/Climatological%20Tables%201991-2020.pdf#page=217)

## 19  A year of weather in Chitradurga

*Use IMD station 43233 for the north end of the route. Blend in other stations towards Tumakuru.*

India Meteorological Department (IMD) normals cover 1991-2020. Mean daily maximum and minimum temperatures are in °C. Rainfall is the monthly total in mm. Days are the average count in the rainfall table. The last column estimates daily probability in a non-leap year. [W02](https://imdpune.gov.in/library/public/Climatological%20Tables%201991-2020.pdf#page=217)

| Month | Max °C | Min °C | Rain mm | Rainy days | Daily p |
| --- | --- | --- | --- | --- | --- |
| Jan | 29.9 | 16.7 | 1.5 | 0.2 | 0.6% |
| Feb | 32.4 | 18.8 | 3.7 | 0.4 | 1.4% |
| Mar | 35.3 | 21.4 | 7.3 | 0.6 | 1.9% |
| Apr | 36.2 | 22.7 | 45.1 | 2.9 | 9.7% |
| May | 34.8 | 22.5 | 77.7 | 4.5 | 14.5% |
| Jun | 30.5 | 21.7 | 74.9 | 5.5 | 18.3% |
| Jul | 28.4 | 21.1 | 82.5 | 8.6 | 27.7% |
| Aug | 28.1 | 20.7 | 96.3 | 8.8 | 28.4% |
| Sep | 29.3 | 20.6 | 107.4 | 6.6 | 22.0% |
| Oct | 29.7 | 20.1 | 151.9 | 7.6 | 24.5% |
| Nov | 28.8 | 18.3 | 53.4 | 2.7 | 9.0% |
| Dec | 28.5 | 16.5 | 8.9 | 0.8 | 2.6% |

### Turn the table into a weather sequence

In July, 8.6 / 31 ≈ 27.7% of days meet the table’s rainy-day measure. October has fewer such days but more rain in total. A rough intensity budget is 151.9 / 7.6 ≈ 20.0 mm per counted day in October, versus 82.5 / 8.6 ≈ 9.6 in July. This ratio cannot tell you how many hours a storm lasts.

As a first approximation set p = mean rainy days / calendar days. Choose persistence a = P(wet tomorrow given wet today). To preserve p in a stationary two-state model, set P(wet tomorrow given dry today) = p × (1 − a) / (1 − p). For July with a = 0.55 the second value is about 0.173. Treat 0.55 as a design choice.

**Validation** — Use p = 0 and p = 1 directly. For other values choose a within [max(0, 2 − 1/p), 1). Recheck simulated monthly frequencies across boundaries and leap years. Do not roll a fresh daily probability every frame or every hour.

## 20  What rain changes in the cab

*Use one weather state for the sky, tyres, windscreen, road noise, traffic and estimated arrival time.*

### Generate once, then sample along the road

Seed the weather by career ID, climate cell and date in Indian Standard Time. Select wet days and storm windows, then move a shared front between neighbouring cells. Blend cloud, wind and intensity across boundaries. Use physical time for a wiper stroke and the business clock for the storm’s schedule. Hold a transition long enough for the driver to perceive it.

Begin with sky tint, simple fog and rain streaks near the viewer. Use the monthly normals. For more realistic storm duration and clustering, inspect appropriately licensed hourly data such as ERA5-Land and compare against station statistics. Verify precipitation units, time zones, accumulation conventions and data gaps. Reanalysis is an estimate. [W02](https://imdpune.gov.in/library/public/Climatological%20Tables%201991-2020.pdf#page=217) [W06](https://cds.climate.copernicus.eu/datasets/reanalysis-era5-land-timeseries?tab=download)

| State | Visible or audible change | Mechanical response |
| --- | --- | --- |
| Hot and dry | Heat shimmer, dusty shoulders, sharp light, fan noise | Rising cooling load on a climb. Healthy machinery should still complete routine work. |
| Shower | Drops build on unswept glass, spray behind traffic and darker asphalt | Surface moisture rises over time. Adjust grip and AI speed smoothly. Offer automatic wipers. |
| Heavy rain | Reduced contrast, stronger spray and reflections under lamps | Use sight distance for AI. Update arrival time. Keep water hazards in reviewed low points only. |
| Clearing | Sky opens while standing water and road hiss linger | Drain according to surface and slope. Restore grip gradually. Keep weather state across reloads. |
| Dawn fog | Near objects visible, distant signs fading, headlight scatter | Reduce traffic speed and extend guidance time. Make waiting at a safe stop an available choice. |

### Persist the consequences

Store rain rate, surface water, visibility, temperature, wind, storm seed and next transition. A simple first update adds rainfall × elapsed hours and subtracts modelled evaporation and drainage, clamped to a surface-specific storage capacity. Track standing water separately. Expose a debug panel with units.

**Player control** — Offer calendar career, fixed-date free drive and repeatable weather challenges. A real-weather feed can be a later opt-in feature. The entire offline career must work without an API key.

## 21  A dhaba worth leaving the highway for

*The important interaction starts at the approach sign and ends after the truck safely rejoins traffic.*

India’s Apna Ghar programme documents highway facilities including beds, food, cooking areas and sanitation. NHAI wayside sites offer a second reference. Give individual stops different services, opening hours and vehicle capacity. Avoid assuming that every place serving food has parking for a large truck. [F06](https://www.pib.gov.in/PressReleaseIframePage.aspx?PRID=2150823&lang=2&reg=48) [F07](https://www.pib.gov.in/Pressreleaseshare.aspx?PRID=2117704&lang=2&reg=48)

| Stop type | Facilities | What the driver chooses |
| --- | --- | --- |
| Small tea stall | Tea and a short signed bay, if access allows | A quick pause. No long rest or fuel here. Omit the stop if the truck would obstruct traffic. |
| Independent dhaba | Hot meal, water, toilets and a limited truck parking area | Wait out a shower, check a return offer or take a break. Keep the dining area distinct from vehicle movement. |
| Fuel and rest complex | Diesel, supported fluids, truck bays, bathing and sleeping facilities | Choose fuel quantity and time asleep. Show cost, wake time, expected daylight and revised arrival. |
| Tyre and repair shop | Air, puncture repair, parts and limited service bays | Compare a short repair with a longer workshop visit. A closed shop can display the next reachable service. |

### Find a site near Sira

In OSM, search for amenity=restaurant, amenity=fuel, amenity=parking, highway=services and highway=rest_area. Include unlabelled service-road access in the review. A restaurant point is only a lead. Check bay length, the return path and operating hours.

### Prototype a stop near Sira

Use a fictional site. Start with four angled rigid-truck bays, one straight-through bay, separate entry and exit gates and a marked pedestrian path. Confirm swept turns on the actual approach. Reserve spaces for arriving AI and display “full” upstream. Offer a legal pass-through when all spaces are occupied.

A parked driver sets the brake and chooses a service. Example menu values are ₹120 and 20 game minutes for a meal, or a free stationary pause. A longer sleep advances the clock to a displayed time. Food may improve comfort. Only sufficient rest clears accumulated fatigue. Never force an unsafe roadside stop.

**Scope and dignity** — Use an in-cab menu and ambient scene first. A walkable interior can wait. Survey evidence about fatigue supports rest planning. Avoid blackouts, compulsory hunger chores and time bonuses for skipping rest. [F11](https://savelifefoundation.org/wp-content/uploads/2020/02/design-single-page-27th-feb-2020.pdf#page=54)

## 22  Tolls, manifests and inspections

*Keep routine compliance quick. Let mistakes produce understandable delays and a way to continue.*

### Electronic toll collection

NPCI describes an interoperable electronic toll system using a radio-frequency tag. Build a fictional in-game wallet and tag reader. Give each reviewed plaza a lane arrangement, vehicle-class rules, fee version and collection method. A barrier lane and a free-flow gantry need different interactions. [F08](https://www.npci.org.in/product/netc/about-netc)

| State | Trigger and outcome |
| --- | --- |
| Approach | Choose a compatible lane. Preview the class and simulated price. AI joins the queue without changing lanes through cones. |
| Read | Create a durable crossing ID for this approach. Detect the truck once, independently of the number of axles or trailer overlap events. |
| Authorise | A valid tag reserves the simulated fee. A failed read offers a retry or an assisted lane. Insufficient funds offers a disclosed game-only recovery option. |
| Commit and exit | Commit the fee once and save its receipt with the crossing state. A retry, trailer or reload reuses that receipt. Arm a new passage only after fully exiting and approaching again. |

### A document check that earns its screen time

Use a simulated consignment note with shipper, receiver, cargo, declared mass, seal, gate window and vehicle ID. The GST portal describes transport details in Part B of an e-way bill and exceptions. For applicable fictional jobs, mark a transport record as required and let the dispatcher handle its completion. [F09](https://docs.ewaybillgst.gov.in/html/faq.html)

When a truck breaks down, a replacement can cause a vehicle mismatch. The player parks in a verified holding area, requests an updated record, sees the time cost and resumes. At weigh-in, compare gross and axle loads with the job profile. Repack or reduce the load if the profile fails.

**Boundaries** — Use fictitious identifiers and accounts. Do not submit data to a government portal, debit real money or claim the game calculates current taxes or penalties. No automatic stop at every state border. Use only reviewed checkpoints or clearly fictional scenarios.

## 23  Build jobs from the receiving yard back

*A job is playable only if the truck can carry the load, enter both yards and meet a reasonable delivery window.*

Design each business with an inbound list, outbound list, storage capacity, hours, gate types, bay dimensions and loading time. Tumakuru’s industrial profile and Chitradurga’s crop profile give credible starting materials. These example shipments are fictional scenarios. [R07](https://www.dpiit.gov.in/static/uploads/2025/09/986bd6feb779eea7bd004e9ac1233aef.pdf#page=2) [R08](https://www.icar.gov.in/hi/node/4599)

| Load and stage | Pickup and delivery | Player decision or failure risk |
| --- | --- | --- |
| Crated spares, pilot | Tumakuru components shed to Chitradurga distributor, 8 t box load | Place crates near the correct axle balance point. Choose guided parking on a first attempt. |
| Bagged maize, pilot | Chitradurga dry store to food processor near Tumakuru, 7 t | Wait for release or run empty. A previous load must be compatible with the clean body. |
| Packaging, pilot | Industrial supplier to packing house, 3 t | High volume fills the box before mass runs out. Switch to a suitable large bay. |
| Service parts, pilot | Regional stockist to workshop, 2 t | A nearby return pays less but departs immediately. Check closing time and tyre condition. |
| Onion crates, expansion | Farm aggregation yard to wholesale market | Use a ventilated body and a time window. Check the approach before opening narrow-road jobs. |
| Chilled dairy, expansion | Processing plant to cold store | Monitor temperature and refrigeration fuel. Delayed unloading matters. Offer a powered waiting bay. |
| Container, expansion | Inland terminal to a port appointment | Confirm tractor, trailer, twist locks, gate pass and slot. A missed slot offers rebooking. |
| Machinery, later | Project yard to a construction site | Use a reviewed route, support vehicles and clearance checks. Lock the job if the only approved route closes. |

**Dispatch rule** — Generate demand from an actual receiving bay, find compatible supply, match truck and body, check the loaded path, add the empty approach and rest allowance, then price it. If any step fails, show a clear reason or remove the offer before acceptance.

## 24  A shipment from offer to payment

*Save the contract as a sequence of explicit states. Every transition owns one change that must survive a restart.*

| State | Entry condition and action | Recovery path |
| --- | --- | --- |
| Offered | A valid driver, equipment, loading gate, receiving bay and feasible schedule exist. Quote expiry and payer. | Expired offers make no accounting entry. Refresh availability. |
| Accepted | Reserve the goods and slot. Freeze price, policy version, equipment requirements and destination. | Cancel releases both reservations once. Show any agreed cost first. |
| At pickup | Match vehicle and booking in a holding bay. Apply load time only after confirmation. | Early arrival offers waiting. Wrong body offers reassignment before loading. |
| Loaded | Attach mass and visuals, check axle balance and issue the fictional paperwork. Save immediately. | Move the cargo, reject a bad load or correct the manifest before the gate opens. |
| In transit | Persist physical progress, route, receipts, fatigue, weather, damage and last safe parking position. | Reroute, hold or tow with advance disclosure. Never bill a tow as driven kilometres. |
| At receiver | Check the correct gate, time window and bay. Capture the condition of the goods before releasing them. | A closed gate offers an appointment or safe waiting. Parking assist is always available. |
| Delivered | Unload exactly once, release the bay, return the empty truck mass and record proof of delivery. | If payment is interrupted, retry payment from this proof without unloading twice. |
| Settled | Apply one ledger record keyed by contract and payment type. Update customer trust. Reveal backhauls. | Repeated settlement requests return the same receipt. A cancelled job cannot also settle. |

### What counts as parking

Define an oriented bay polygon and target heading. Require all relevant load-body corners inside the permitted area, heading error within 5°, speed below 0.2 m/s for two seconds and parking brake applied. Allow a wider tutorial bay. Use the trailer body for an articulated delivery. Reward manual precision with feedback. Pay the basic fee for either parking mode.

**Make a load visible** — For the first dock, close the doors, play the loader sound, advance the displayed duration, update mass and let the rear springs settle. Add animated forklifts only after mass, inventory and save states stay consistent.

## 25  What the trip actually earns

*This example uses invented game prices. Use it to check the accounts. Real freight rates vary by carrier and trip.*

In employee mode the player earns a stated ₹900 driver fee for completing the tutorial. The employer pays operating costs. In a separate owner-driver test, run the same 120 represented kilometres with ₹8,000 gross revenue. The following figures belong to the owner. Keep the two modes separate.

| Owner’s outbound ledger | Calculation | Amount |
| --- | --- | --- |
| Freight receipt | Agreed for one delivered load | +₹8,000 |
| Diesel consumed | 120 km / 4 km per litre × ₹90/L | −₹2,700 |
| Two passage fees | ₹180 + ₹220 | −₹400 |
| Routine service reserve | 120 km × ₹3/km | −₹360 |
| Meal at the dhaba | One optional stop | −₹120 |
| Contribution before fixed costs | 8,000 − 2,700 − 400 − 360 − 120 | ₹4,420 |

### Why the return board matters

If the truck returns empty at 5 km/L, diesel costs ₹2,160. Add ₹400 in tolls and ₹360 in reserves. The empty leg costs ₹2,920 and leaves ₹1,500 for the round trip. If a return load instead pays ₹6,500 at 4 km/L with the same tolls and reserve and no second meal, it contributes ₹3,040. The loaded round trip yields ₹7,460 before fixed costs.

Waiting for that load improves the result by ₹5,960 before waiting costs or lost opportunities. If the next pickup will expire, compare earnings per available hour. NITI Aayog identifies dispatch and empty running as real freight productivity issues. [F10](https://niti.gov.in/sites/default/files/2023-02/Freight_report_0.pdf#page=21)

### Keep cash and performance separate

Record cash when buying diesel and move the purchased litres into inventory. Allocate consumed fuel cost to the job once. Treat the reserve as money set aside, and avoid expensing the same repair twice. Display cash available, reserves, inventory and contribution separately. Store money as integer paise and round at defined transaction boundaries.

**Calibration** — Use dated regional prices where permitted. PPAC’s published metro series illustrates price variation. Verify pilot station prices separately. Replace the fixed test mileage with load, grade, idle and powertrain telemetry in career mode. [F12](https://ppac.gov.in/uploads/page-images/1796367329_PP_9_a_DailyPriceMSHSD_Metro_04.12.2026.pdf#page=1)

## 26  From hired driver to fleet owner

*Let each purchase solve a problem the player has already experienced.*

| Progression | Player unlock and choice | Protection against busywork |
| --- | --- | --- |
| Company driver | Take short jobs in supplied trucks. Practise traffic gaps, rain, tolls and parking. Earn references for safe delivery. | No fuel debt. Retry the yard independently. Offer a small selection of nearby contracts. |
| Owner-driver | Acquire a used or new rigid. Compare cash, deposit, instalments, service needs, expected revenue and idle days. | Show a bad-week forecast. Keep paid employee work available if an owned truck is in the shop. |
| Specialist | Choose a ventilated bed, a chilled body or a compatible tractor and trailer. | Show the new loads, lost loads, tare change, downtime and resale effect before purchase. |
| Small fleet | Open a rented yard, hire a second driver and assign a vehicle and lane. Set a minimum margin and return policy. | A daily digest reports missed work, driver availability, cash and vehicle condition. Allow delegation. |
| Regional operator | Manage hub stock, maintenance slots, repeat business and seasonal demand across corridors. | Pause dispatch by hub. Let the player personally drive a difficult or meaningful load at any time. |

### Background simulation

Store every truck’s location, available time, body, service state and active booking. A dispatcher filters feasible offers, ranks expected contribution per hour, then reserves one job atomically. Include empty travel, waiting, wages, fuel, tolls and scheduled service. If no job pays, wait or reposition within a daily budget.

Advance hired drivers through a priority queue of arrival, handover, rest and release events. Only materialise them as traffic near the player. A time skip must process events in order. Save the cursor and last processed event ID to prevent duplicate income.

**Progression targets** — Playtest the first ownership decision after roughly 6 to 10 successful short jobs using a starter lease or sponsor deposit. Tune access through a transparent game economy. Avoid real loan-rate claims. No experience upgrade should change tyre grip, legal mass or engine torque.

## 27  The cab, the road and the sound of work

*A repeat drive should reveal details the player can use.*

### What the driver sees

Put the seat on the right and calibrate an adjustable eye point, field of view and head movement. First provide rear and side camera actions. Test a low-resolution mirror after measuring the cost of a second viewport. Provide separate near-side, far-side and wide blind-spot views as fitted. Let the player glance left without losing steering input. Mark the swept area of each wiper and the limit of its washer spray.

The instrument cluster needs speed, engine speed, gear, diesel, coolant, turn indicators, parking brake and warning lamps. Add separate air pressure and fluid indicators where applicable. At night, dashboard brightness should be adjustable independently of headlamps. Keep a high camera for parking.

| Area | Build local identity | Verify in context |
| --- | --- | --- |
| Industrial edge | Painted compound walls, security sheds, goods gates, stacked pallets, fork traffic and bus stops. | Gate scale, queue storage, opening hours and truck access. |
| Open plateau | Match the horizon, exposed rock, field boundaries, crop cycle, drainage, soil and roadside planting to local references. | Check both directions and more than one season. Avoid a repeated scenery strip. |
| Truck exterior | Commission original lettering, pinstripes, regional bodywork, tarpaulin folds, reflectors and practical storage. | Review with local artists and drivers. Preserve the field of view and lamp visibility. |
| Audio | Blend engine rpm and load separately. Add gear whine, air release, tyre hiss, spray, cab rattle, indicator clicks and toll confirmation. | Record own or cleared samples. Test cabin closed, window open, external view and underpass acoustics. |

### Language and character

Write short dispatcher messages and record locally reviewed voice lines. Use Kannada and English first, with Hindi and other languages added by region and interface settings. Implement script shaping, fallback fonts and line-breaking tests. Keep the local sign even if an optional translated overlay is enabled.

**Production rule** — Represent truckers as skilled professionals. Give each place a work routine and a soundscape. Avoid using repeated horn blasts, hazards, caricature accents or religious decoration as shortcuts for Indian identity.

## 28  Controls and screens Claude can build

*A player using a keyboard must be able to complete the same route as a player with a wheel.*

| Screen | Essential interaction |
| --- | --- |
| Dispatch board | Filter by vehicle, body, departure, pay, return potential and time. Show distance to pickup separately from loaded distance. Explain unavailable jobs. |
| Trip planner | Highlight only playable roads. Compare expected arrival, diesel range, toll total, upcoming rest bays, legal detours and expected rain. Recompute after each stop. |
| Cab | Minimal next turn, distance, current limit where known, job slack, fuel warning and mirror toggles. Allow a fully instrument-only mode. Avoid map popups while reversing. |
| Stop and yard | Only open service menus when stationary and secured. Preview the price and clock change before confirming. Show an exit arrow linked to a valid lane. |
| Results | Explain payment, damage, late arrival, fuel use and the next offer. Provide a downloadable local trip log if desired. Separate costs paid by the employer. |
| Garage | Show equipment fit, inspection, service duration, operating budget and an undo step before a purchase. Let players compare loaded turning envelopes. |

### Proposed road controls after the practice build

Page 37 lists the current controls. For the road version use W and S for throttle and brake, A and D for steering, R to select reverse, Space for parking brake, Q and E for indicators, F for lights, V for wipers, H for horn, C for camera, M for map and Enter to interact. Require a near stop to switch travel direction. Give keyboard steering a ramp and self-centring.

On controller use analogue triggers for pedals and stick steering. For wheels, support calibration of rotation, pedals, dead zones, inversion, shifter and force feedback. Keep input actions separate from device bindings. Save calibration per device and fall back gracefully if it disconnects.

**Accessibility tests** — Include adjustable text, non-colour warnings, subtitles, steering sensitivity, toggle or hold options, low camera motion, reduced flashes and scalable mirrors. Make a full dry or wet job possible without audio. Allow parking help and pause during offline play.

## 29  A Godot project that can grow

*Use standard Godot 4.8, GDScript and the Compatibility renderer. Keep one offline player and one running scene for the first milestones. [E01] [E02] [E03]*

Start in project.godot. Its main scene, yard.tscn, has a Node3D root. The root script creates the vehicle, world and interface. Preserve this as a fast, repeatable performance test when the main game gets larger.

Offline build path. OSM snapshot + terrain + authored edits → map compiler → reviewed graph and streamed cells. Runtime path. Vehicle and traffic read the graph and clock, then emit events to dispatch and the ledger. UI reads state, requests actions and never owns balances.

| Project area | What exists and what Claude should add |
| --- | --- |
| drive.gd | The starter’s RefCounted class owns the simplified speed, heading, brake, direction, cargo, pay and save fields. Keep these rules independent of drawing. Add mass, axle checks and ledger tests here or in separate testable classes. |
| yard.gd | The starter handles keys, camera, driver prompts, a single save slot and a timed run. Move keys to InputMap actions before adding controllers. Use a CanvasLayer with Control nodes for the HUD. |
| art.gd | The yard uses original simple meshes, grouped static objects, painted bays, one directional light and a single camera. Split the cab and yard into reusable scenes with stable anchors before adding other trucks. |
| tests.gd | Run the scene and logic checks in headless mode. Retain the seven Python examples as independent calculations. Add a failing test before changing each rule. [E11](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html) |
| New road scene | Create a separate road scene to hold the graph, cell manager and local actors. Compile OSM offline. Keep decisions and payments outside loaded scenery so unloading a tile cannot erase a job. |

**Physics boundary** — The starter integrates bicycle-style steering, position and speed in a flat rectangle. It has no suspension solver or physical contact with scenery. Add a swept collision shape and measured braking before road traffic. The built-in vehicle node needs independent validation. [E04](https://docs.godotengine.org/en/stable/classes/class_vehiclebody3d.html)

## 30  Data contracts for the first repository

*Keep map facts, tuning parameters and player state separate so a truck update cannot rewrite the world.*

Use versioned schemas with explicit units and stable string IDs. Reject an ambiguous unit, a missing foreign key or an invalid enum during import. Create typed Resources for presets. Validate IDs and integer paise after JSON reads. Store personal saves under user:// and keep the release assets read-only.

| Record | Minimum fields | Invariant |
| --- | --- | --- |
| MapManifest | id, source_time, source_url, digest, licence, CRS, origin, bounds, compiler_version, review_id | A saved route resolves to a known map revision. |
| RoadEdge | id, from, to, source_way_ids, lane_ids, geometry_m, real_m, play_m, rule_ids, grade, review | Positive lengths. Legal travel order and no unintended crossing. |
| TurnRule | in_edge, via_edges, out_edge, kind, vehicle_filter, time_window, evidence, version | No prohibited movement appears in a job. |
| Facility | id, type, entry_edges, exit_edges, bay_polygons, allowed_bodies, hours, services | Every advertised service has at least one complete path. |
| VehicleSpec | id, body, tare_kg, gross_cap_kg, axle_limits_kg, dimensions_m, torque_curve, gears, tank_l | Loaded mass, centre of mass and compatibility resolve together. |
| Contract | id, mode, shipper, receiver, cargo_kg, cargo_m3, conditions, start, due, rate_paise, payer, state | One reservation and at most one final payment. |
| LedgerEntry | id, event_id, account, amount_paise, job_id, clock, reason, policy_version | A repeated durable key returns its original result. |
| WorldSave | version, map_id, clock, pose, last_safe_pose, edge_s, climate, rng_states, vehicle, contract, ledger_cursor | State and committed receipts agree after recovery. |

### One message and its expected result

```json
{"event_id":"J01/K1/01","kind":"toll_pass","job_id":"J01",
 "plaza":"K1","direction":"out","fee_paise":18000,"payer":"owner"}
```

The first event creates one ₹180 expense in owner mode. Replaying it leaves the balance unchanged. Reusing its ID with different content is a conflict to log and reject. An employee-mode crossing debits the employer account. A separate return crossing gets a fresh event ID.

## 31  Protect the journey during streaming

*Losing half an hour of delivery progress would break the game faster than a missing roadside shop.*

### Save only consistent states

The yard saves a single slot. For career play, save after job acceptance, loading, each receipt, a completed service and delivery. Add periodic checkpoints at safe positions. Write a temporary snapshot containing the ledger cursor, flush, verify and replace atomically while retaining the previous valid snapshot. Replay committed journal entries after the saved cursor, ignoring identical event IDs. Keep a pending transaction recoverable.

Persist progress as map revision, directed edge ID, distance along that edge and local pose. After a map update, apply an explicit migration table. If the lane disappeared, recover to a reviewed holding bay with the cargo, wallet and remaining time preserved. Explain the move and allow a rollback.

### Measure before making the map larger

| Budget proposal | Implementation | Measure and reject |
| --- | --- | --- |
| World streaming | Keep collision and near-road detail loaded ahead of the truck. Predict both branches at the next junction. Queue nearby scenes and group repetitive objects by cell. [E05](https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html) [E07](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) | No fall-through, missing toll lane or sudden visible building change on repeat drives. |
| Frame pacing | Try 1280 × 720 first. Compare 960 × 540 on the same drive. Measure actual frame intervals, then use the profiler to isolate a slowdown. [E08](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/the_profiler.html) [E09](https://docs.godotengine.org/en/stable/classes/class_time.html) | Aim for 30 fps and a 95th-percentile frame interval near 33.3 ms. Count frames over 100 ms. This is a goal. |
| Traffic and mirrors | Use a single rear-view action first. Measure a 256 × 96 mirror at 10 updates per second before enabling more views. | Repeat a wet night toll queue, the most demanding mirror case. Compare with a dry empty run. |
| Clock and replay | Start with a fixed 60 Hz vehicle step and substep if contact tests require it. Seed job and weather decisions separately. | Repeat a scripted drive with different render rates. Check business events exactly and physics within tolerance. |

**Streaming example** — At 80 km/h the truck moves about 22.2 m each second. A three-second p99 asset load needs at least 67 m of lead just for travel. Add sight distance, junction branches and a safety margin. Benchmark cold and warm storage.

## 32  Build order and completion gates

*One playable shipment is the first product milestone. A national map is a sequence of later content releases.*

| Milestone | Deliverable | Definition of done |
| --- | --- | --- |
| M0  Rules | Open the supplied Godot project. Run its tests and the Python cases. Port the ledger and axle cases to GDScript. Keep a source register. | A fresh checkout runs tests without internet or paid assets. Invalid mass and duplicate receipts fail safely. |
| M1  Yard | Extend the two-bay starter. Add swept contact, a rear view, load balance and actions for keyboard and controller. Preserve the benchmark. | Load, drive, reverse, unload and restore a save. Show timings on the HD 520 or explicitly mark that test pending. |
| M2  Real road | Import the pilot. Select a reviewed 1 to 2 km stretch, then 5 to 10 km with a merge and a service-road turn. Add road mesh, collision, route guidance and basic traffic. | Both directions work. A missed turn yields a legal route. An overpass stays separate. Inspect the cab view in daylight. |
| M3  First shipment | Connect both yards, two toll events, a fictional dhaba, day/night, dry and wet weather, four orders and one return choice. | A clean profile completes the page 6 run and resumes after either toll. The wallet reconciles in both payer modes. |
| M4  Regional career | Add all pilot months, a second body, maintenance, ownership, a second driver and another connected freight hub. | Weather statistics, business days, map migrations and mixed-traffic performance pass repeated tests. |
| M5  Wider network | Add regional art, inter-state rules, trailer coupling and more routes in reviewed packs. Consider convoy only after offline stability. | Track every state and union territory on page 40. Include evidence, return loads, language checks and save compatibility. |

### Who must review what

A vehicle developer owns handling and instrumentation. A mapping engineer owns imports and restrictions. Environment and audio artists own regional references. A gameplay developer owns jobs and saves. Local drivers, language reviewers and QA validate the experience. One person can cover several roles, but none of the checks disappear.

**Scheduling decision** — Measure engineering hours per working junction, art hours per finished kilometre, test hours per direction and defect rates on M2. Estimate the next corridor from those measurements. A generated road kilometre and a finished road kilometre have very different costs.

## 33  Tests that decide whether a build ships

*These are release targets. The supplied yard checks only a subset. Record the build, map, input seed and results.*

| Test | Setup | Required result |
| --- | --- | --- |
| MAP 01 | Route both ways from every yard through each advertised stop. | All gates are reachable. No median jumps, prohibited turns, dead ends or accidental overpass connections. |
| MAP 02 | Use a 3.6 m truck under a 3.5 m gate and a destination-only shortcut. | Both through paths are rejected. If there is no legal route, the offer cannot be accepted. |
| TRK 01 | Load 8 t first at 3.5 m, then at 4.5 m on the page 14 rigid. | The first rear load is 9.7 t. The second is 11.3 t and fails the fictional 11 t cap. |
| DRV 01 | Repeat the same climb and brake test empty and loaded, dry and wet. | Compare acceleration, stopping distance and tyre slip with calibrated bands. Retain telemetry and flag solver instability. |
| CLK 01 | Drive the page 9 fixture at 60 km/h and take a 20-minute meal. | 30 real driving minutes, 140 business minutes including the meal, 120 represented kilometres and one service charge. |
| PAY 01 | Cross twice with the same event ID, reload, then cross on a new return leg. | Only one debit for the original crossing, a separate return debit and no personal toll expense in employee mode. |
| JOB 01 | Run the page 25 owner fixture and replay settlement. | ₹4,420 outbound, ₹1,500 with empty return or ₹7,460 with loaded return. No second payment. |
| WX 01 | Generate many independent Julys with the station preset, then reload in a shower. | Mean rainy days approach 8.6. Check October separately. Visibility and surface state resume without a reset. |
| AI 01 | Fill the dhaba and hold a toll lane closed. Miss the service turn. | Forward travel remains possible. Offer another stop or safe recovery. No visible vehicle disappears. |
| SAVE 01 | Interrupt loading, payment and a snapshot write. Remove a lane in a test update. | No duplicated goods or money. Restore a consistent state or a disclosed safe position with progress preserved. |

**Human review** — Run the same shipment with a local commercial driver, a simulator player and a first-time keyboard user. Record where each person got lost and which dashboard clue they expected. A green unit test cannot certify a real road.

## 34  Map rights, boundaries and brands

*Prepare the evidence and distribution plan before committing to a public map or a branded vehicle.*

### OpenStreetMap data and attribution

OSM is distributed under the Open Database License. Give a readable credit such as “© OpenStreetMap contributors” and link the OSM copyright page. Put it in the map information screen and credits, with an accessible data and licence section. The Foundation provides game-specific guidance. [O11](https://www.openstreetmap.org/copyright) [O12](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines)

Assess the shipped road graph and any publicly used derivative database separately from rendered scenery. ODbL sections 4.4 to 4.6 cover share-alike and access, including a public work made from a derivative database. Where triggered, offer the required machine-readable database or qualifying alterations and reconstruction method under the applicable terms. Review restrictions on technical measures as well. [O13](https://opendatacommons.org/licenses/odbl/1-0/)

Keep source and transformed OSM tables, terrain, independent art, gameplay code and licensed third-party data traceable. Folder separation alone does not decide the legal classification. Check the specific elevation licence and carry its required notices. [O10](https://documentation.dataspace.copernicus.eu/APIs/SentinelHub/Data/DEM/resources/license/License-COPDEM-30.pdf#page=1) [O13](https://opendatacommons.org/licenses/odbl/1-0/)

### Avoid public-service dependency

Bake data from permitted extracts. Do not bulk-download public raster or vector tiles for offline play. Build a local settlement and facility index instead of relying on public Nominatim for autocomplete or a large geocoding job. Inspect policies again if adding online services. [O01](https://download.geofabrik.de/asia/india/southern-zone/) [O14](https://operations.osmfoundation.org/policies/tiles/) [O15](https://operations.osmfoundation.org/policies/vector/) [O16](https://operations.osmfoundation.org/policies/nominatim/)

### India-specific review

Check current DST requirements, sensitive attributes, entity eligibility, accuracy thresholds and processing location. The 2021 guidelines address terrestrial mobile mapping and street-view surveys specifically. Check collection rights before commissioning any survey. For a political map, follow Survey of India boundary standards. Separate the playable road layer from the reviewed boundary layer. [O17](https://dst.gov.in/sites/default/files/Final%20Approved%20Guidelines%20on%20Geospatial%20Data.pdf#page=5) [O18](https://surveyofindia.gov.in/pages/outline-maps-of-india)

### Trucks, art and people

Request written permissions covering names, badges, recognisable designs, interiors, recorded sounds, damage depiction, customisation, marketing and territories. Maintain original alternatives until approved. Clear audio, fonts, photos and artwork. Remove identifiable faces and plates. Include Godot’s licence credit and third-party notices in distributed builds. [E13](https://docs.godotengine.org/en/stable/tutorials/legal/complying_with_licenses.html)

**Release gate** — These checks identify issues for professional review. Have qualified reviewers examine the actual data flows, applicable Indian requirements, vehicle agreements and public credit screen before distribution.

## 35  What research still needs a real driver

*The documents narrow the work. They cannot tell you how a loaded rigid negotiates one particular entrance today.*

| Question | Collect with permission | Use it to decide |
| --- | --- | --- |
| Is the route current? | Check current extract, project notices, recent lawfully sourced evidence and local driver review by direction. | Which ramps, toll lanes, posted limits and diversions are active on the chosen map date. |
| Does the truck feel right? | Record the exact variant, body, loaded weights, turning path, gear behaviour, mirror sight lines and permitted sound samples. | Steering angle, engine curve, gear spacing, brake tuning, head position and camera shake. |
| How do people stop? | Ask drivers which side they approach from, when bays fill, what services matter and where long vehicles can exit. | Whether the candidate stop appears on GPS, what it costs in game time and which loads are admitted. |
| Are the jobs credible? | Request anonymised ranges for gate waiting, loading, payment timing, idle running and empty returns from carriers and receivers. | Whether a load is profitable, whether the schedule is fair and what risks the dispatcher should mention. |
| Does the region read correctly? | Review local script, landmark sequence, road colour, truck art, vegetation, accent and seasonal light with residents. | Which details require handcrafted assets and which can be reused across corridors. |

### A small validation plan

Start with three working drivers familiar with the route, a dispatcher, a yard worker and a local-language reviewer. This is a suggested discovery group. It is too small for population estimates. Ask what changed recently, where a new driver would make a mistake and what a game usually gets wrong.

For each correction, record location, direction, claim, source, observed date, confidence, licence status, reviewer, issue number and next review date. Keep a brief before-and-after drive. Mark major junction, clearance and toll conflicts as release blockers for the affected content only.

**Forecast from evidence** — After M2, estimate corridor effort as reusable tool work plus junction count × measured hours per junction, finished kilometres × art hours per kilometre, bespoke stops, vehicle work and QA. Present a range with assumptions. Recalculate after the first full delivery.

## 36  Prompt for Claude

*Provide the Markdown edition and access to the extracted project folder. Paste the instructions below.*

### First development request

> Read this report and inspect the IndiaByTruck project. Continue the original India-wide trucking game in Godot 4.8 standard, GDScript and gl_compatibility on Windows. The target PC has an Intel Core i7 of unknown model, Intel HD 520 integrated graphics, 12 GB of RAM and a 1 TB SSD. Aim for 1280 × 720 at 30 fps with 960 × 540 available. Record the actual results.

> Start with M0 and M1 only. Preserve the existing yard, delivery, cameras, controls, benchmark and tests. Verify project.godot, yard.tscn, yard.gd, drive.gd, art.gd and tests.gd. If the files are absent, create an equivalent small fictional yard from pages 29 and 37. Keep the supplied project separate from any unrelated repository.

> Run the headless suite and the Python reference checks in Appendix A. Add failing GDScript tests for axle overload, dual-distance timing and duplicate toll debits. Implement those rules with data-driven presets, integer paise and stable job IDs. Store a recoverable, versioned save in user://. Demonstrate that a second unload cannot pay again.

> Then add truck collision, a rear glance and keyboard and controller actions. Keep the chase, right-hand cab and overhead views. A load should alter acceleration. Preserve the original 35-second measurement as a baseline. Report fresh tests and which features remain unverified on the target hardware.

> Keep a country-wide graph and small local cells in the design. Use the checklist on page 40. Preserve regional seasons, mixed traffic, depots, dhabas, tolls and jobs as later milestones. Keep the first road milestone separate from the fictional yard. Never invent a verified road, an official fee, a branded asset licence or a hardware result.

> Deliver working files, launch steps, a change list, actual test results, known limitations and the next failing case. If Godot or the display is missing, finish all independent tasks and identify exactly which tests remain. Do not mark M1 complete on the strength of headless tests alone.

**Next milestone** — After M1, build a verified short section of NH 48. Demonstrate legal driving in both directions, one junction and one serviced stop before expanding to the full corridor.

## 37  Run your first delivery

*The project is a compact, fictional freight yard. The nationwide road map, public traffic and detailed truck physics come later.*

### 1   Open the project

Extract India_by_Truck_Godot_Starter.zip into a writable folder. Install or unpack the standard Windows x86_64 build of Godot 4.8 if you use 64-bit Windows. Open the Project Manager, choose Import and select IndiaByTruck/project.godot. Open the project and press F5 to play. The project already selects Compatibility. No .NET SDK, Blender or map download is needed for this yard. [E01](https://godotengine.org/download/windows/) [E10](https://docs.godotengine.org/en/stable/tutorials/editor/project_manager.html)

### 2   Take eight tonnes of spares to Bay B

You begin parked in Bay A. Press Enter to load. Press Space to release the parking brake, then hold W. Stay in the left lane. Start holding S around 16 m before the centre of Bay B at top speed. Use short taps of W or reverse to centre the whole vehicle. Stop, set the parking brake with Space, then press Enter to receive INR 900 once.

| Key | Action in the starter |
| --- | --- |
| W / S / A / D | Apply power, brake, steer left or right. Reverse uses the same power key. |
| R / Space | When stopped, toggle forward or reverse with R. Space toggles the parking brake. |
| C / Enter | Cycle chase, simple right-hand cab and overhead views. Enter loads or unloads when parked inside the correct bay. |
| K / L / Tab | K saves while parked. L restores the slot and sets the brake. Tab resets practice and leaves the saved slot alone. |
| B / G / Esc | B starts a timed drive. G switches rendering resolution. Esc cancels a test, dismisses its result or exits. |

### 3   Check the build before editing

In the project folder, with the Godot executable on PATH, run the command below. Otherwise substitute the full path to your Godot console executable. Windows release packages need matching export templates. [E11](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html) [E12](https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html)

```bash
godot --headless --path . --script res://tests.gd
```

**Tested scope** — The project passed 17 checks in Godot 4.8 with a virtual clock for the timing test. There is no measured HD 520 frame rate. Keep the results separate from the seven Python checks in the Markdown appendix.

## 38  Test the Intel HD 520 first

*Use one repeatable drive to choose the first graphics setting. A small yard gives a baseline. Busy towns and wet nights need separate tests.*

Intel lists OpenGL 4.6 support for the HD 520 family. Godot lists OpenGL 3.3 for simple Compatibility projects. Installed drivers matter. The GPU uses system memory, so the editor, browser and game compete for the same 12 GB. Record available SSD space and the exact i7 model before a large import. [E02](https://docs.godotengine.org/en/stable/about/system_requirements.html) [E14](https://www.intel.com/content/www/us/en/support/articles/000005524/graphics.html) [E15](https://www.intel.com/content/www/us/en/support/articles/000020962/graphics.html)

### How to measure

Plug in the laptop, close heavy background tasks and keep the game window focused. Press B. The truck follows a 212 m path for 35 seconds, including a 5-second warm-up. The original delivery state is paused. Write down the result. Repeat three times, press G, then repeat at the lower resolution. Copy each result before the next run. The last result is saved in user://last_run.txt.

| Observation | Interpretation | Next action |
| --- | --- | --- |
| Average near 30 fps or higher, p95 near or below 33.3 ms | At least 95% of measured frames are around the target interval or faster. | Keep that resolution. Repeat on the first imported road before adding traffic. |
| 540p noticeably faster than 720p | Drawing each pixel may be the main cost. | Keep 540p available. Remove extra cameras, transparent effects, shadow maps and distant decoration first. |
| Both settings slow | CPU work, memory, editor overhead or driver issues may dominate. | Compare a standalone debug or release build. Inspect frame and physics time with Godot’s profiler. [E08](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/the_profiler.html) |
| Frames over 100 ms | Averages may hide visible pauses. | Record location and repetition. Check loading, mesh creation and memory pressure. Test a cold start separately. |

Use monotonic ticks for the time between displayed game-loop updates. The printed p95 is the 95th percentile of those intervals. It is a gameplay timing signal, separate from GPU execution time. Keep the median of the three runs per setting plus the worst hitch count. [E09](https://docs.godotengine.org/en/stable/classes/class_time.html)

**If the window stays blank** — Record the first error, Godot build, graphics driver and OS. Confirm the 64-bit build fits the OS and the project uses Compatibility. Continue the rule tests without a display while the graphics issue is investigated.

## 39  Stream roads on a 12 GB PC

*Treat the national network as data. Draw a few nearby kilometres of scenery only when they are needed.*

### Offline map preparation

Process one regional extract and one bounded polygon at a time. Keep raw PBF, terrain and processing files outside res://. Save a small national graph of hubs and corridors. Split each corridor into a fine routing graph and numbered PackedScene cells. Use original IDs for signs, gates and turn rules. Reject a release if a reference crosses a cell boundary without a matching partner.

### Loading sequence for the first real road

| Step | Godot implementation |
| --- | --- |
| 01   Predict | Begin with 250 m road cells. Keep the active cell, one behind and two ahead. Preload branches before a turn. Keep collision under the entire truck and trailer until both have cleared. |
| 02   Request | Call ResourceLoader.load_threaded_request once per needed scene. Poll load_threaded_get_status on later ticks. Retrieve only after THREAD_LOAD_LOADED. Early retrieval can block. [E05](https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html) |
| 03   Activate | Instantiate on the main thread within a measured time budget. Enable collision first. Release the route only once the next safe cell is ready. Provide a holding point and retry on failure. |
| 04   Retire | Remove distant nodes, free unused references and test a U-turn. Keep job, wallet, weather and traffic decisions outside the scene. Group trees and posts by cell with MultiMesh to limit wasted draws. [E07](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) |
| 05   Rebase | Keep projected positions in the offline data. Use local metres with +X east, +Y up and −Z north. Shift nearby actors and camera together at a safe physics boundary. Verify no distance, payment or velocity jump. [E06](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html) |

### How to reduce detail

Start with simple materials, a single sun, no live shadow maps, small textures and two moving vehicles on the road. Test 256 to 512 px prop textures, reserving sharper artwork for signs. Approximate rain with glass streaks, road colour and tyre audio. Use simple fog. Compatibility lacks volumetric fog and screen-space reflections. [E03](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html)

**Memory test** — Drive out, turn around and repeat five times. Log resident memory and active cell count at the same bay. Investigate steady growth before increasing the draw distance. Protect road collision, route signs and save integrity at every quality setting.

## 40  What all-India coverage means

*Track all 28 states and eight union territories separately. Each becomes playable only after its own route, access and local content checks.*

This is a planning register based on the national directory. The examples below are research leads and gameplay concepts. They do not certify a truck route, business, permit, ferry or completed map. The starter contains zero public roads. [E16](https://www.india.gov.in/directory/contact-directory/state-uts)

| Area | Jurisdictions to track | Proposed freight and validation |
| --- | --- | --- |
| South | Karnataka, Tamil Nadu, Kerala, Andhra Pradesh, Telangana and Puducherry | Start with NH 48. Investigate component shipments, food supply, coastal rain and approved Ghat crossings. |
| West | Goa, Maharashtra, Gujarat, Rajasthan, Dadra and Nagar Haveli and Daman and Diu | Research port gates, industrial estates, long dry stretches, rest spacing and seasonal heat. |
| Central | Madhya Pradesh and Chhattisgarh | Investigate grain stores, machinery, cement and bulk freight. Review road types and industrial access. |
| Northern plains | Delhi, Haryana, Punjab, Uttar Pradesh and Chandigarh | Connect wholesale hubs and agricultural loads. Check entry windows and winter visibility. |
| Northern hills | Uttarakhand, Himachal Pradesh, Jammu and Kashmir and Ladakh | Restrict vehicles by turning space, grades, seasonal closures and verified access. Add holding yards. |
| East | Bihar, Jharkhand, Odisha and West Bengal | Plan industrial and port branches. Check bridge approaches, storm plans and alternate routes. |
| Northeast | Assam, Arunachal Pradesh, Manipur, Meghalaya, Mizoram, Nagaland, Sikkim and Tripura | Research legal connections, local scripts, river crossings, terrain and landslide closures by corridor. |
| Islands | Andaman and Nicobar Islands and Lakshadweep | Check local freight suitability and lawful port transfers. Model a separate local operation or logistics destination when appropriate. Never invent a mainland road. |

**Coverage ledger** — Give each jurisdiction a status such as planned, surveyed, imported, drive-tested or released. Include an evidence date, two-way gate tests, job pair, rest or recovery plan, localisation review and performance result. Mark any logistical-only destination clearly.

## 41  Source register

Reviewed for this report on 20 December 2026. Dates and versions in the text qualify the examples. Use the source edition that matches the release you are building.

### Simulator research

- S01  SCS Software, [Licensed trucks and customisation](https://eurotrucksimulator2.com/about.php). About ETS2.
- S02  SCS Software on Steam, [The game, garages, hiring and World of Trucks](https://store.steampowered.com/app/227300/Euro_Truck_Simulator_2/). Store description.
- S03  SCS Software, [Original driver’s manual](https://cdn.akamai.steamstatic.com/steam/apps/227300/manuals/ETS2_manual_en.pdf#page=7). Jobs, controls and gameplay options.
- S04  SCS Software, [The map is never big enough](https://blog.scssoft.com/2012/04/map-is-never-big-enough.html). Design trade-offs, 2012.
- S05  SCS Software, [Greece research trip](https://blog.scssoft.com/2024/04/greece-research-trip.html). Field references, 2024.
- S06  SCS Software, [Trailer ownership](https://blog.scssoft.com/2018/08/update-132-appetizer-trailer-ownership.html). Update 1.32.
- S07  SCS Software, [Cargo system redefined](https://blog.scssoft.com/2025/02/under-hood-cargo-system-redefined.html). Matching loads and trailers.
- S08  SCS Software, [Used truck dealers](https://blog.scssoft.com/2023/10/149-update-used-truck-dealers.html). Condition and wear, 1.49.
- S09  SCS Software, [Physics and collisions](https://blog.scssoft.com/2026/01/158-update-physics-collisions-changes.html). Update 1.58.
- S10  SCS Software, [Rain, suspension and braking](https://blog.scssoft.com/2018/11/euro-truck-simulator-2-update-133-open.html). Open beta 1.33.
- S11  SCS Software, [Sky, moon and weather effects](https://blog.scssoft.com/2023/10/149-update-hdr-skyboxes-moon-and-new.html). Update 1.49.
- S12  SCS Software, [Driving Academy release](https://blog.scssoft.com/2024/10/driving-academy-release.html). Training, 2024.
- S13  SCS Software, [Convoy and shared driving](https://blog.scssoft.com/2021/07/euro-truck-simulator-2-141-release.html). Release 1.41.
- S14  SCS Software, [Detour maintenance and road events](https://blog.scssoft.com/2026/05/euro-truck-simulator-2-159-update.html). Release 1.59.
- S15  SCS Software, [Dynamic cargo loading and unloading](https://blog.scssoft.com/2025/10/157-update-dynamic-cargo-loading.html). Update 1.57.
- S16  SCS Software, [Widget-based driving interface](https://blog.scssoft.com/2026/02/euro-truck-simulator-2-158-update.html). Release 1.58.
- S17  SCS Software, [Special Transport routes](https://blog.scssoft.com/2025/11/nordic-horizons-trondheim-big-in-nordic.html). Nordic Horizons.
- S18  SCS Software, [Holland Style tuning pack](https://blog.scssoft.com/2026/06/euro-truck-simulator-2-holland-style.html). Supported truck families.
- S19  SCS Software, [Recording the Scania S and R](https://blog.scssoft.com/2017/03/sound-recording-scania-s-and-r.html). Location audio and cab detail.
- S20  SCS Software, [West Balkans stops and service areas](https://blog.scssoft.com/2023/08/west-balkans-gas-stations-truck-stops.html). Map design.
- S21  SCS Software, [GPS planning and sun position](https://blog.scssoft.com/2015/08/set-your-gpss-ets2-update-120-open-beta.html). Open beta 1.20.

### Roads, industry and agriculture

- R01  Karnataka freight plan via DPIIT, [Key freight routes, section 2.1.1](https://www.dpiit.gov.in/static/uploads/2025/07/b9d568bd11371e45d0e389bddb0dd32f.pdf#page=18). NH 48, 66 and 44.
- R02  Gazette of India, [National Highway 48 description](https://egazette.gov.in/WriteReadData/2026/272038.pdf#page=2). Entry 157.
- R03  NHAI, [Tumkur to Chitradurga engineering schedules](https://nhai.gov.in/nhai/sites/default/files/2020/Draft-EPC-Agreement-39.pdf#page=167). Sira, Hiriyur and SH 19.
- R04  NHAI, PIU Chitradurga, [Historical toll locations in chainage](https://nhai.gov.in/nhai/Doc/20dec16/Marshal.pdf#page=4). 20 December 2016.
- R05  IHMCL, [National highway fee plaza list](https://ihmcl.co.in/wp-content/uploads/2025/08/NH-Toll-2.pdf#page=1). Codes 17001 and 17002.
- R06  NETC, [Plaza master, May 2025](https://www.netc.org.in/PDF/netc/Plaza-Master-May-2025.pdf#page=48). Coordinate leads, page 48.
- R07  DPIIT, [Tumakuru industrial node](https://www.dpiit.gov.in/static/uploads/2025/09/986bd6feb779eea7bd004e9ac1233aef.pdf#page=2). Traditional and potential sectors.
- R08  ICAR, [Chitradurga crops and onion seed](https://www.icar.gov.in/hi/node/4599). District crop context.
- R09  NHAI, [Golden Quadrilateral and national corridors](https://nhai.gov.in/nhai/Doc/21sep17/Feasibility_Report.pdf#page=19). Project background.
- R10  Andhra Pradesh district survey, [NTR district transport links](https://apsac.ap.gov.in/wp-content/uploads/2025/09/DSR-Reports/NTR.pdf#page=47). NH 16, 2023.
- R11  Akashvani, [Temporary closure at Zoji La](https://newsonair.gov.in/vehicular-traffic-suspended-on-zojila-pass-following-multiple-avalanches/). Example of access changing.

### Geodata, tools and rights

- O01  Geofabrik, [Southern Zone OSM extract](https://download.geofabrik.de/asia/india/southern-zone/). Public PBF and date.
- O02  OSM contributors, [Karnataka NH index](https://wiki.openstreetmap.org/wiki/Karnataka-NH). Candidate relation 5805462.
- O03  OSM contributors, [National highways by state](https://wiki.openstreetmap.org/wiki/India/National_Highways_%28statewise%29). Way refs and state relations.
- O04  Osmium, [Extract command reference](https://docs.osmcode.org/osmium/latest/osmium-extract.html). Strategies and relation types.
- O05  OSM contributors, [Lanes](https://wiki.openstreetmap.org/wiki/Lanes). Direction and left-to-right order.
- O06  OSM contributors, [Turn restrictions](https://wiki.openstreetmap.org/wiki/Relation%3Arestriction). Via nodes, ways and exceptions.
- O07  OSM contributors, [Heavy goods vehicle access](https://wiki.openstreetmap.org/wiki/Key%3Ahgv). Key hgv.
- O08  OSM contributors, [Weight limits](https://wiki.openstreetmap.org/wiki/Key%3Amaxweight%3Aconditional). Actual weight and related keys.
- O09  Copernicus Data Space, [Copernicus DEM](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM). Surface model and coverage.
- O10  Copernicus, [GLO-30 licence](https://documentation.dataspace.copernicus.eu/APIs/SentinelHub/Data/DEM/resources/license/License-COPDEM-30.pdf#page=1). Conditions and notices.
- O11  OpenStreetMap, [Copyright and licence](https://www.openstreetmap.org/copyright). ODbL attribution.
- O12  OpenStreetMap Foundation, [Attribution guidelines](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines). Computer games and simulations.
- O13  Open Data Commons, [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Sections 4.3 to 4.8.
- O14  OSMF Operations, [Standard tile policy](https://operations.osmfoundation.org/policies/tiles/). Offline and bulk use.
- O15  OSMF Operations, [Vector tile policy](https://operations.osmfoundation.org/policies/vector/). Bulk download.
- O16  OSMF Operations, [Nominatim policy](https://operations.osmfoundation.org/policies/nominatim/). Bulk queries and autocomplete.
- O17  Department of Science and Technology, [Indian geospatial guidelines](https://dst.gov.in/sites/default/files/Final%20Approved%20Guidelines%20on%20Geospatial%20Data.pdf#page=5). 15 February 2021, clauses v to xiii.
- O18  Survey of India, [Outline maps of India](https://surveyofindia.gov.in/pages/outline-maps-of-india). Boundary reference.
- O19  Osmium, [Check object references](https://docs.osmcode.org/osmium/latest/osmium-check-refs.html). Ways and optional relation checks.

### Trucks and vehicle market

- V01  ICCT, [India heavy-duty vehicle market](https://theicct.org/sites/default/files/publications/hdv-india-market-analysis-sept21.pdf#page=7). Figure 9, FY 2020-21.
- V02  FADA, [Vehicle retail data, FY 2025-26](https://fada.in/images/press-release/169d329fc83770FADA%20releases%20FY%202026%20and%20March%202026%20Vehicle%20Retail%20Data.pdf#page=14). Commercial vehicles, page 14.
- V03  Tata Motors, [LPT 1916 technical leaflet](https://trucks.tatamotors.com/assets/trucks/files/brochures/2025-12/LPT%201916%20Leaflet%20English%20AW.pdf?VersionId=ti9TzmnTmaql211fwzyignFnQlOtlFwU#page=1). BS6 Phase 2.
- V04  Ashok Leyland, [AVTR 1920 long haul, 4x2](https://www.ashokleyland.com/backend/wp-content/uploads/2024/02/Long-Haul_1920_AVTR_4x2_Jan-2023.pdf#page=2). 2023 specifications.
- V05  Ashok Leyland, [ecomet Star 1915 launch](https://www.ashokleyland.com/in/pressrelease/ashok-leyland-launches-ecomet-star-1915-with-18-49t-gvw). Cargo applications.
- V06  Eicher, [Pro 3019 diesel](https://www.eichertrucksandbuses.com/heavy-duty-trucks/haulage/pro-3019). Rigid truck specifications.
- V07  Mahindra Truck and Bus, [BLAZO X 28 Cargo](https://www.mahindratruckandbus.com/pdf/hcv/blazo-brochure.pdf#page=3). BS6 brochure.
- V08  BharatBenz, [5532T 6x4 TORQSHIFT](https://www.bharatbenz.com/trucks/hdt-t-specifications-5532t-6x4-79). BS VI tractor.
- V09  Tata Motors, [Signa 5530.S 6x4](https://trucks.tatamotors.com/assets/trucks/files/brochures/2023-10/signa-leaflet.pdf#page=1). BS6 Phase 2 leaflet.
- V10  Volvo Trucks India, [FMX](https://www.volvotrucks.in/en-in/trucks/models/volvo-fmx.html). Mining and quarry applications.
- V11  Tata Motors, [LPT 1916 product page](https://trucks.tatamotors.com/lpt/tata-lpt-1916). Compare variant data with V03.

### Weather and climate

- W01  IMD Chennai, [Season classification in Breeze](https://mausam.imd.gov.in/chennai/imsimd/pdf/Breeze_Dec24.pdf#page=10). December 2024, page 10.
- W02  India Meteorological Department, [Climatological Tables 1991-2020](https://imdpune.gov.in/library/public/Climatological%20Tables%201991-2020.pdf#page=217). Chitradurga 43233 and five comparison stations.
- W03  IMD Chennai, [Northeast monsoon report](https://mausam.imd.gov.in/chennai/mcdata/ne_monsoon_2025.pdf#page=5). 2025, background.
- W04  India Meteorological Department, [Fog information and warnings](https://mausam.imd.gov.in/imd_latest/contents/pdf/pubbrochures/Fog%20Information%20and%20Warning%20Services.pdf#page=2). Indo-Gangetic Plain.
- W05  MAUSAM, IMD, [Hydroclimate of the Western Ghats](https://mausamjournal.imd.gov.in/index.php/MAUSAM/article/download/2380/2189#page=3). Windward and leeward contrast.
- W06  Copernicus Climate Data Store, [ERA5-Land hourly time series](https://cds.climate.copernicus.eu/datasets/reanalysis-era5-land-timeseries?tab=download). Reanalysis, fields and terms.

### Freight, drivers and operating rules

- F01  Rajya Sabha, Ministry of Road Transport, [Lanes for heavy vehicles](https://sansad.in/getFile/annex/254/AS70.pdf?source=pqars#page=2). Question 70, 26 July 2021.
- F02  MoRTH via PIB, [Goods vehicle speed categories](https://www.pib.gov.in/newsite/PrintRelease.aspx?lang=2&reg=48&relid=180766). S.O. 1522(E), 2018.
- F03  MoRTH, [Revision of safe axle weights](https://morth.nic.in/sites/default/files/Advisory_regarding_revision_of_safe_axle.pdf#page=5). Notification and advisory.
- F04  CSIR-CRRI, [Indian Highway Capacity Manual](https://crridom.gov.in/sites/default/files/files/Indo-HCM%20Snippets.pdf#page=23). Mixed traffic and road types.
- F05  MoRTH, [Highway signage guidance](https://morth.gov.in/sites/default/files/comprehensive_compendium_circular/602.58%20Amendment%20to%20Guidelines%20for%20provision%20on%20Expressway%20and%20National%20Highways_24.12.2024.pdf#page=27). Amendment dated 24 December 2024.
- F06  Ministry of Petroleum via PIB, [Apna Ghar driver rest facilities](https://www.pib.gov.in/PressReleaseIframePage.aspx?PRID=2150823&lang=2&reg=48). 31 July 2025.
- F07  MoRTH via PIB, [Wayside amenities](https://www.pib.gov.in/Pressreleaseshare.aspx?PRID=2117704&lang=2&reg=48). Facilities on national roads.
- F08  NPCI, [NETC and electronic tolling](https://www.npci.org.in/product/netc/about-netc). FASTag RFID overview.
- F09  GST e-Way Bill System, [Frequently asked questions](https://docs.ewaybillgst.gov.in/html/faq.html). Transport details and exceptions.
- F10  NITI Aayog, [Freight productivity and dispatch](https://niti.gov.in/sites/default/files/2023-02/Freight_report_0.pdf#page=21). Section 2.2.2, empty running.
- F11  SaveLIFE Foundation, [Status of truck drivers in India](https://savelifefoundation.org/wp-content/uploads/2020/02/design-single-page-27th-feb-2020.pdf#page=54). Fatigue, 2020 survey.
- F12  Petroleum Planning and Analysis Cell, [Retail selling price of diesel](https://ppac.gov.in/uploads/page-images/1796367329_PP_9_a_DailyPriceMSHSD_Metro_04.12.2026.pdf#page=1). Dated city reference.

### Godot, Intel and national directory

- E01  Godot Engine, [Download Godot for Windows](https://godotengine.org/download/windows/). Standard x86_64 build.
- E02  Godot Engine, [System requirements](https://docs.godotengine.org/en/stable/about/system_requirements.html). Native editor and simple projects.
- E03  Godot Engine, [Overview of renderers](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html). Compatibility feature table.
- E04  Godot Engine, [VehicleBody3D reference](https://docs.godotengine.org/en/stable/classes/class_vehiclebody3d.html). Limits of the built-in vehicle model.
- E05  Godot Engine, [Background loading](https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html). Threaded request and retrieval.
- E06  Godot Engine, [Large world coordinates](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html). Local origins and precision.
- E07  Godot Engine, [MultiMesh optimisation](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html). Grouping and visibility.
- E08  Godot Engine, [The profiler](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/the_profiler.html). Frame and physics timing.
- E09  Godot Engine, [Time reference](https://docs.godotengine.org/en/stable/classes/class_time.html). Monotonic tick counters.
- E10  Godot Engine, [Using the Project Manager](https://docs.godotengine.org/en/stable/tutorials/editor/project_manager.html). Import an existing project.
- E11  Godot Engine, [Command line tutorial](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html). Running tests without a display.
- E12  Godot Engine, [Exporting projects](https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html). Export templates.
- E13  Godot Engine, [Complying with licences](https://docs.godotengine.org/en/stable/tutorials/legal/complying_with_licenses.html). Credits and third-party notices.
- E14  Intel, [Supported graphics APIs](https://www.intel.com/content/www/us/en/support/articles/000005524/graphics.html). Intel HD 520 and 530.
- E15  Intel, [Memory on Windows for Intel graphics](https://www.intel.com/content/www/us/en/support/articles/000020962/graphics.html). Shared graphics memory.
- E16  National Portal of India, [State and union territory directory](https://www.india.gov.in/directory/contact-directory/state-uts). 36 jurisdictions.

## Appendix A  Executable reference checks

Copy the following block into `acceptance.py` and run `python acceptance.py` with Python 3.10 or newer. It needs only the standard library. The seven checks are deliberately small. They cover arithmetic and state examples. Physical handling, route validity in the actual PBF, persistence under real crashes and graphics still require the project tests on page 33.

```python
"""Synthetic acceptance examples for the report. Python 3.10+, standard library only.
Run with python acceptance.py. No network, engine, real tariffs or OSM data.
"""
from dataclasses import dataclass, asdict
from fractions import Fraction as Q
import calendar
import json
import random
import unittest

# Average rainy-day counts at IMD Chitradurga, reference W02.
RAIN_DAYS = (0.2, 0.4, 0.6, 2.9, 4.5, 5.5, 8.6, 8.8, 6.6, 7.6, 2.7, 0.8)

def month_sample(year, month, seed, a=0.55):
    """Separate, stationary samples for checking one month, not a full forecast."""
    days = calendar.monthrange(year, month)[1]
    p = RAIN_DAYS[month - 1] / days
    if p in (0, 1):
        return [bool(p)] * days
    if not (max(0, 2 - 1 / p) <= a < 1):
        raise ValueError("persistence would produce an invalid probability")
    b = p * (1 - a) / (1 - p)
    rng = random.Random(seed)
    out = [rng.random() < p]
    for day in range(1, days):
        out.append(rng.random() < (a if out[-1] else b))
    return out

def axles(cargo_kg, distance_mm):
    """Only the example two-axle rigid. Distance is behind the front axle."""
    if cargo_kg < 0 or not 0 <= distance_mm <= 5000:
        raise ValueError("outside the test deck")
    extra_rear = Q(cargo_kg * distance_mm, 5000)
    front, rear = 3400 + cargo_kg - extra_rear, 4100 + extra_rear
    return front, rear, front <= 7500 and rear <= 11000 and front + rear <= 18500

def trip_minutes(segments, stopped_min=0):
    """Each segment is (driven km, scale multiplier, constant speed in km/h)."""
    moving = world = represented = 0
    for km, multiplier, speed in segments:
        if km < 0 or multiplier < 1 or speed <= 0:
            raise ValueError("invalid travel input")
        dt = Q(60 * km, speed)
        moving += dt
        world += dt * multiplier
        represented += km * multiplier
    return moving, world + stopped_min, represented

@dataclass(frozen=True)
class Gate:
    to: str
    clearance_mm: int
    through: bool = True

def reachable(graph, start, target, height_mm):
    """Tiny directed reachability fixture only. No claim of general truck routing."""
    stack, seen = [start], set()
    while stack:
        here = stack.pop()
        if here == target:
            return True
        if here in seen:
            continue
        seen.add(here)
        for g in graph.get(here, ()):
            if g.through and g.clearance_mm >= height_mm:
                stack.append(g.to)
    return False

@dataclass
class Job:
    state: str
    entries: dict

    def post(self, key, account, paise):
        new = [account, paise]
        if key in self.entries:
            if self.entries[key] != new:
                raise ValueError("event ID reused with different data")
            return False
        self.entries[key] = new
        return True

    def settle(self, owner=True):
        if self.state not in ("delivered", "settled"):
            raise ValueError("missing delivery proof")
        created = self.post("J01/payment", "owner" if owner else "driver",
                            800000 if owner else 90000)
        self.state = "settled"
        return created

    def net(self, account):
        return sum(amount for who, amount in self.entries.values() if who == account)

def leg_paise(gross_rupees, km_per_l, meal_rupees=0):
    """Example represents operating contribution, not cash flow."""
    fuel = Q(120 * 90, km_per_l)
    return round(100 * (gross_rupees - fuel - 180 - 220 - 120 * 3 - meal_rupees))

class Acceptance(unittest.TestCase):
    def test_axles(self):
        self.assertEqual(axles(8000, 3500), (5800, 9700, True))
        self.assertEqual(axles(8000, 4500), (4200, 11300, False))
        self.assertFalse(axles(12000, 2500)[2])

    def test_clock(self):
        self.assertEqual(trip_minutes([(12,1,60), (18,6,60)], 20), (30,140,120))
        self.assertEqual(trip_minutes([(12,1,45), (18,6,60)]), (34,124,120))

    def test_directed_clearance(self):
        # Two unusable shortcuts. The destination-only road is an intermediate link.
        g = {"A":[Gate("B",3500), Gate("X",4500,False)], "X":[Gate("B",4500)]}
        self.assertFalse(reachable(g, "A", "B", 3600))
        g["A"].append(Gate("D",4400))
        g["D"] = [Gate("B",4000)]
        self.assertTrue(reachable(g, "A", "B", 3600))
        self.assertFalse(reachable(g, "B", "A", 3600))

    def test_receipt_and_restart(self):
        j = Job("in_transit", {})
        self.assertTrue(j.post("J01/K1/01", "owner", -18000))
        j = Job(**json.loads(json.dumps(asdict(j))))
        self.assertFalse(j.post("J01/K1/01", "owner", -18000))
        self.assertEqual(j.net("owner"), -18000)
        with self.assertRaises(ValueError):
            j.post("J01/K1/01", "owner", -19000)
        self.assertTrue(j.post("J02/K1/02", "owner", -18000))
        self.assertEqual(j.net("owner"), -36000)

    def test_payer_and_settlement(self):
        j = Job("loaded", {})
        with self.assertRaises(ValueError):
            j.settle(False)
        j.post("J01/K1/01", "employer", -18000)
        j.state = "delivered"
        self.assertTrue(j.settle(False))
        self.assertFalse(j.settle(False))
        self.assertEqual(j.net("driver"), 90000)
        self.assertEqual(j.net("employer"), -18000)
        with self.assertRaises(ValueError):
            j.settle(True)

    def test_owner(self):
        out = leg_paise(8000, 4, 120)
        self.assertEqual(out, 442000)
        self.assertEqual(out + leg_paise(0, 5), 150000)
        self.assertEqual(out + leg_paise(6500, 4), 746000)

    def test_weather(self):
        self.assertEqual(month_sample(2026,7,123), month_sample(2026,7,123))
        self.assertEqual(len(month_sample(2028,2,42)), 29)
        for month in (7,10):
            mean = sum(sum(month_sample(2026,month,s)) for s in range(5000)) / 5000
            self.assertAlmostEqual(mean, RAIN_DAYS[month - 1], delta=0.20)

if __name__ == "__main__":
    unittest.main(verbosity=2)
```
