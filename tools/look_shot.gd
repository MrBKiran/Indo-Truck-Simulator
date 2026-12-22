extends SceneTree
# Picture check for the look of the road scene (not part of the game). It needs a display; --position keeps it off screen:
#   Godot --path . --position -3000,50 --script res://tools/look_shot.gd -- <output folder> [part of a label ...]
# Without labels it takes every picture. The save files it uses are scratch ones, never the player's.

const Look = preload("res://core/look.gd")

# label: [view (0 chase, 1 cab, 2 overhead), minutes, metres along the northbound carriageway, traffic, rain, region]
const SHOTS := {
	"road_chase": [0, 540.0, 650.0, "medium", false, ""],
	"road_cab": [1, 540.0, 650.0, "medium", false, ""],
	"road_noon": [0, 760.0, 1500.0, "off", false, ""],
	"road_top": [2, 600.0, 650.0, "medium", false, ""],
	"dhaba": [0, 600.0, 1830.0, "off", false, ""],
	"dusk": [0, 1085.0, 900.0, "low", false, ""],
	"night": [1, 1230.0, 650.0, "medium", false, ""],
	"rain": [0, 780.0, 650.0, "low", true, ""],
	"region_black": [0, 560.0, 650.0, "off", false, "deccan_black"],
	"region_thar": [0, 560.0, 650.0, "off", false, "thar"],
	"region_aravali": [0, 560.0, 650.0, "off", false, "aravali"],
	"region_vindhya": [0, 560.0, 650.0, "off", false, "vindhya"],
	"region_gangetic": [0, 560.0, 650.0, "off", false, "gangetic"],
	"region_himalaya": [0, 560.0, 650.0, "off", false, "himalaya"],
	"region_ladakh": [0, 560.0, 650.0, "off", false, "ladakh"],
	"region_ghats": [0, 560.0, 650.0, "off", false, "western_ghats"],
	"region_northeast": [0, 560.0, 650.0, "off", false, "northeast"],
	"region_eastghats": [0, 560.0, 650.0, "off", false, "eastern_ghats"],
	"region_westcoast": [0, 560.0, 650.0, "off", false, "west_coast"],
	"region_eastcoast": [0, 560.0, 650.0, "off", false, "east_coast"],
	"region_islands": [0, 560.0, 650.0, "off", false, "islands"],
}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "."
	var r = load("res://road.tscn").instantiate()
	r.map_dir = "res://map/nh48_sira/"          # the 3.65 km pilot: these checks and views know its places
	r.save_path = "user://shot_save.json"
	r.auto_path = "user://shot_auto.json"
	root.add_child(r)
	for i in 5:
		await process_frame
	for label: String in SHOTS:
		var wanted := args.size() < 2
		for i in range(1, args.size()):
			wanted = wanted or label.contains(args[i])
		if not wanted:
			continue
		var s: Array = SHOTS[label]
		var region := String(s[5]) if String(s[5]) != "" else Look.region_for_map("nh48_sira")
		if Look.region_id != region:
			r.show_region(region)
		r.traffic.set_density(String(s[3]))
		r.job.clock.minutes = float(s[1])
		if bool(s[4]):
			r.weather.force_shower(float(s[1]) - 20.0, 90.0, 0.8)
		else:
			r.weather.clear_forced()
		r.wx_minutes = -1.0e9
		r.view = int(s[0])
		r.place_on(["nb_in", "nb_out"], float(s[2]), 14.0)
		r.stream.load_now(r.veh.pos, 2)
		r.ttl = 0.0
		for i in 90 if String(s[3]) != "off" else 12:
			await process_frame
		r.ttl = 0.0
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out + "/" + label + ".png")
		print("%s: %d draws, %dk triangles" % [label, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)])
	quit(0)
