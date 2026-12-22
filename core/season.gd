extends RefCounted
# What the time of year does to a region's look: how green the verge and the fields are, how thick the grass stands, the
# dust or haze in the air, snow in the high mountains and mist on winter mornings. The months follow the usual Indian
# seasons (winter, summer, southwest monsoon, post-monsoon; the northeast monsoon on the Tamil coast); the colours are
# artistic choices, not measurements. February is the look the regions in data/regions.json were made in, so it changes
# nothing. Pure functions. Callers: core/look.gd (region()), road.gd (names, mist).

const CLIMATE := {
	"deccan_red": "monsoon", "deccan_black": "monsoon", "vindhya": "monsoon", "aravali": "monsoon", "eastern_ghats": "monsoon",
	"thar": "arid", "gangetic": "plains", "himalaya": "mountain", "ladakh": "cold",
	"western_ghats": "evergreen", "northeast": "evergreen", "west_coast": "evergreen", "islands": "evergreen", "east_coast": "northeast_monsoon"}

# cover/crop/soil/haze: [colour, how far towards it]; amount: added to the share of ground under grass; dense: factor on
# standing grass; green: share of the dry grass that turns green; far: factor on how far one can see
const LOOKS := {
	"dry": {},
	"summer": {"cover": ["b8965a", 0.55], "crops": [["a8754a", "b48a5e", "9a6a45", "b99c6c"], 0.55], "amount": -0.14, "dense": 0.7, "green": 0.0, "haze": ["dccdaa", 0.55], "far": 0.82},
	"monsoon": {"cover": ["6d8c3c", 0.8], "crops": [["5e8c3a", "6f9c44", "4c7c36", "86a24c"], 0.8], "amount": 0.40, "dense": 1.8, "green": 1.0, "soil": ["66703a", 0.34], "haze": ["ccd6d8", 0.5], "far": 0.95},
	"after_rain": {"cover": ["8c9648", 0.6], "crops": [["cda94a", "8b9b46", "b98f3c", "6e8c3c"], 0.65], "amount": 0.18, "dense": 1.35, "green": 0.6, "haze": ["d6dad2", 0.3], "far": 1.05},
	"arid_rain": {"cover": ["93965a", 0.5], "crops": [["8c9a52", "b09a62", "7f8f4a", "c0a86e"], 0.5], "amount": 0.12, "dense": 1.4, "green": 0.4},
	"arid_summer": {"soil": ["d8b27a", 0.25], "amount": -0.06, "dense": 0.6, "haze": ["e2cfa2", 0.7], "far": 0.7},
	"wheat": {"cover": ["8d9a50", 0.4], "crops": [["6f9a40", "7ca648", "c8b63e", "5f8c3a"], 0.8], "green": 0.4, "dense": 1.1, "haze": ["dcdcd6", 0.5], "far": 0.8},
	"harvest": {"cover": ["b8a05e", 0.4], "crops": [["d8b252", "cfa648", "c49a42", "b98f4a"], 0.85], "dense": 0.8, "haze": ["dccfae", 0.4], "far": 0.85},
	"snow": {"cover": ["e9eef2", 0.9], "crops": [["e6ebef", "dfe6ea", "eef1f3", "d8dfe4"], 0.9], "soil": ["dfe5ea", 0.72], "amount": 0.30, "dense": 0.25, "green": 0.0, "haze": ["dfe6ec", 0.6], "far": 0.9},
	"blossom": {"cover": ["86a04e", 0.5], "crops": [["7f9f4a", "9cb055", "6c8f42", "a9b860"], 0.5], "dense": 1.2, "green": 0.6, "far": 1.1}}

const YEAR := {                                 # month 1 to 12: [name of the season, look]
	"monsoon": [["Winter", "dry"], ["Winter", "dry"], ["Summer", "summer"], ["Summer", "summer"], ["Summer", "summer"], ["Southwest monsoon", "monsoon"], ["Southwest monsoon", "monsoon"], ["Southwest monsoon", "monsoon"], ["Southwest monsoon", "monsoon"], ["Post-monsoon", "after_rain"], ["Post-monsoon", "after_rain"], ["Winter", "dry"]],
	"arid": [["Winter", "dry"], ["Winter", "dry"], ["Summer", "arid_summer"], ["Summer", "arid_summer"], ["Summer", "arid_summer"], ["Summer", "arid_summer"], ["Southwest monsoon", "arid_rain"], ["Southwest monsoon", "arid_rain"], ["Southwest monsoon", "arid_rain"], ["Post-monsoon", "dry"], ["Post-monsoon", "dry"], ["Winter", "dry"]],
	"plains": [["Winter", "wheat"], ["Winter", "dry"], ["Summer", "harvest"], ["Summer", "harvest"], ["Summer", "summer"], ["Summer", "summer"], ["Southwest monsoon", "monsoon"], ["Southwest monsoon", "monsoon"], ["Southwest monsoon", "monsoon"], ["Post-monsoon", "after_rain"], ["Post-monsoon", "after_rain"], ["Winter", "wheat"]],
	"mountain": [["Winter", "snow"], ["Winter", "dry"], ["Spring", "blossom"], ["Spring", "blossom"], ["Summer", "blossom"], ["Summer", "blossom"], ["Southwest monsoon", "monsoon"], ["Southwest monsoon", "monsoon"], ["Southwest monsoon", "monsoon"], ["Autumn", "after_rain"], ["Autumn", "dry"], ["Winter", "snow"]],
	"cold": [["Winter", "snow"], ["Winter", "dry"], ["Winter", "snow"], ["Spring", "dry"], ["Summer", "dry"], ["Summer", "arid_rain"], ["Summer", "arid_rain"], ["Summer", "arid_rain"], ["Autumn", "dry"], ["Autumn", "dry"], ["Winter", "snow"], ["Winter", "snow"]],
	"evergreen": [["Winter", "dry"], ["Winter", "dry"], ["Summer", "blossom"], ["Summer", "blossom"], ["Summer", "blossom"], ["Southwest monsoon", "monsoon"], ["Southwest monsoon", "monsoon"], ["Southwest monsoon", "monsoon"], ["Southwest monsoon", "monsoon"], ["Post-monsoon", "monsoon"], ["Post-monsoon", "blossom"], ["Winter", "dry"]],
	"northeast_monsoon": [["Winter", "after_rain"], ["Winter", "dry"], ["Summer", "summer"], ["Summer", "summer"], ["Summer", "summer"], ["Summer", "summer"], ["Southwest monsoon", "dry"], ["Southwest monsoon", "dry"], ["Southwest monsoon", "dry"], ["Northeast monsoon", "monsoon"], ["Northeast monsoon", "monsoon"], ["Northeast monsoon", "after_rain"]]}

const MIST := {"monsoon": 0.55, "arid": 0.25, "plains": 1.0, "mountain": 0.6, "cold": 0.0, "evergreen": 0.45, "northeast_monsoon": 0.35}

static func climate(region_id: String) -> String:
	return String(CLIMATE.get(region_id, "monsoon"))

static func name_of(region_id: String, month: int) -> String:
	return String(YEAR[climate(region_id)][month - 1][0])

static func look_of(region_id: String, month: int) -> String:
	return String(YEAR[climate(region_id)][month - 1][1])

# How thick the morning mist of this region gets, 0 to 1; core/weather.gd decides on which mornings and in which months.
static func mist(region_id: String) -> float:
	return float(MIST[climate(region_id)])

static func _mix(from: String, to: Array) -> String:
	return Color(from).lerp(Color(String(to[0])), float(to[1])).to_html(false)

# The region as it looks in `month`: a changed copy, or the same dictionary when the season changes nothing.
static func dress(region: Dictionary, region_id: String, month: int) -> Dictionary:
	var l: Dictionary = LOOKS[look_of(region_id, month)]
	if l.is_empty():
		return region
	var r := region.duplicate(true)
	if l.has("cover"):
		r["cover"][1] = _mix(String(r["cover"][1]), l["cover"])
	if l.has("soil"):
		r["soil"][1] = _mix(String(r["soil"][1]), l["soil"])
	if l.has("haze"):
		r["haze"] = _mix(String(r["haze"]), l["haze"])
	r["cover"][2] = clampf(float(r["cover"][2]) + float(l.get("amount", 0.0)), 0.04, 0.96)
	r["haze_m"] = float(r["haze_m"]) * float(l.get("far", 1.0))
	r["ground_density"] = float(r.get("ground_density", 1.0)) * float(l.get("dense", 1.0))
	if l.has("crops"):
		for i in 4:
			r["crops"][i] = _mix(String(r["crops"][i]), [l["crops"][0][i], l["crops"][1]])
	var g: Dictionary = r["ground"]
	var turn := float(g.get("grass_dry", 0.0)) * float(l.get("green", 0.0))
	if turn > 0.0:
		g["grass_green"] = float(g.get("grass_green", 0.0)) + turn
		g["grass_dry"] = float(g["grass_dry"]) - turn
		if float(g["grass_dry"]) <= 0.0:
			g.erase("grass_dry")
	return r
