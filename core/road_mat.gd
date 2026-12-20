extends RefCounted
# Materials for the road meshes. Road surfaces are one textured strip per edge: the texture runs across the strip
# (right edge at u = 0, left edge at u = 1) and repeats every PERIOD metres along it, so lane lines, edge lines
# and dashes need no extra geometry. Everything is drawn here with no image files, small and original.
#
# Marking layout is a game design choice (white lines, 3 m dashes every 9 m); it has not been checked against the
# local road-marking practice and is listed for review in the map's verification report.

const TEX_W := 256
const TEX_H := 64
const PERIOD := 9.0
const DASH := 3.0
const ASPHALT := Color(0.235, 0.24, 0.255)
const SHOULDER := Color(0.46, 0.40, 0.32)
const PAINT := Color(0.92, 0.91, 0.84)

var cache := {}

static func signature(e: Dictionary) -> String:
	return "%s|%.2f|%.2f|%.2f|%.2f" % [e["mark"], float(e["wl"]), float(e["wr"]), float(e["pl"]), float(e["pr"])]

func road(sig: String) -> StandardMaterial3D:
	if cache.has(sig):
		return cache[sig]
	var p := sig.split("|")
	var tex := make_texture(p[0], float(p[1]), float(p[2]), float(p[3]), float(p[4]))
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.texture_repeat = true
	cache[sig] = m
	return m

# Flat vertex-coloured material (terrain, concrete, buildings).
func vertex(per_vertex: bool) -> StandardMaterial3D:
	var key := "vertex_pv" if per_vertex else "vertex"
	if cache.has(key):
		return cache[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if per_vertex:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	cache[key] = m
	return m

func plain(h: String) -> StandardMaterial3D:
	var key := "plain" + h
	if cache.has(key):
		return cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(h)
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	cache[key] = m
	return m

# Colour of one texture pixel. x runs right edge to left edge across wr + wl metres, y runs along the road.
static func pixel(mark: String, wl: float, wr: float, pl: float, pr: float, x: int, y: int) -> Color:
	var lat := -wr + (float(x) + 0.5) / TEX_W * (wl + wr)          # metres left of the centreline
	var along := (float(y) + 0.5) / TEX_H * PERIOD
	if lat > pl or lat < -pr:
		return SHOULDER
	var half_line := 0.09
	var col := ASPHALT
	if mark == "nh":
		if absf(lat - (pl - 0.25)) < half_line or absf(lat + (pr - 0.25)) < half_line:
			col = PAINT
		elif (absf(lat - 1.75) < half_line or absf(lat + 1.75) < half_line) and along < DASH:
			col = PAINT
	elif mark == "two_way":
		if absf(lat - (pl - 0.25)) < half_line or absf(lat + (pr - 0.25)) < half_line:
			col = PAINT
		elif absf(lat) < half_line and along < DASH:
			col = PAINT
	elif mark == "edge":
		if absf(lat - (pl - 0.2)) < half_line or absf(lat + (pr - 0.2)) < half_line:
			col = PAINT
	return col

static func make_texture(mark: String, wl: float, wr: float, pl: float, pr: float) -> ImageTexture:
	var img := Image.create(TEX_W, TEX_H, true, Image.FORMAT_RGB8)
	for y in TEX_H:
		for x in TEX_W:
			img.set_pixel(x, y, pixel(mark, wl, wr, pl, pr, x, y))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
