extends SceneTree
# Turns the downloaded CC0 photos (tools/assets/fetch_assets.py) into the small textures the game uses, in res://textures/.
# Runs without a window:
#   Godot --headless --path . --script res://tools/assets/build_textures.gd -- "D:/openworld car/assets_raw"
# Then import them once:   Godot --headless --path . --import
# Each output also gets a .import file that asks for GPU compression and mipmaps, so memory use stays small.

const OUT := "res://textures/"
# output name -> [asset, map, size, neutral]. "neutral" removes the photo's own colour (kept as light and dark around
# a mid grey), so one photo of plaster or metal sheet can be tinted to any paint colour in the game.
const SURFACES := {
	"soil_red": ["red_laterite_soil_stones", "diff", 512, false],
	"soil_red_n": ["red_laterite_soil_stones", "nor_gl", 512, false],
	"soil_sandy": ["sandy_gravel_02", "diff", 512, false],
	"soil_cracked": ["dry_ground_01", "diff", 512, false],
	"soil_mud": ["mud_cracked_dry_03", "diff", 512, false],
	"soil_farm": ["farm_soil", "diff", 512, false],
	"sand": ["sand_01", "diff", 512, false],
	"forest_floor": ["forest_ground_04", "diff", 512, false],
	"rock_moss": ["aerial_grass_rock", "diff", 512, false],
	"rock_terrain": ["rocky_terrain_02", "diff", 512, false],
	"grass_dry": ["withered_grass", "diff", 512, false],
	"grass_green": ["sparse_grass", "diff", 512, false],
	"grass_leafy": ["leafy_grass", "diff", 512, false],
	"asphalt": ["asphalt_02", "diff", 1024, false],
	"asphalt_n": ["asphalt_02", "nor_gl", 512, false],
	"asphalt_far": ["aerial_asphalt_01", "diff", 512, true],
	"concrete": ["concrete_wall_008", "diff", 512, true],
	"plaster": ["worn_plaster_wall", "diff", 512, true],
	"metal_sheet": ["box_profile_metal_sheet", "diff", 512, true],
	"corrugated": ["corrugated_iron_02", "diff", 512, true],
	"shutter": ["painted_metal_shutter", "diff", 512, true],
	"roof_tiles": ["clay_roof_tiles_02", "diff", 512, false],
	"planks": ["brown_planks_03", "diff", 512, true],
	"leather": ["fabric_leather_01", "diff", 512, true],
	"hessian": ["hessian_230", "diff", 256, false],
	"bark": ["bark_brown_02", "diff", 256, true],
	"bark_palm": ["palm_tree_bark", "diff", 256, true],
}
# output name -> [asset, exposure]. Only the part of the sky from 8 degrees below the horizon up is kept.
const SKIES := {
	"sky_clear": ["kloofendal_48d_partly_cloudy_puresky", 0.85],
	"sky_overcast": ["kloofendal_overcast_puresky", 0.62],
	"sky_dusk": ["qwantani_sunset_puresky", 0.75],
	"sky_night": ["qwantani_night_puresky", 0.05],
}
const SKY_W := 2048
const SKY_H := 560

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("give the folder of downloaded photos")
		quit(2)
		return
	var raw := String(args[0]).trim_suffix("/") + "/polyhaven/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var bad := 0
	for name: String in SURFACES:
		var d: Array = SURFACES[name]
		var im := _load(raw + String(d[0]), "_%s_" % d[1], ".jpg")
		if im == null:
			bad += 1
			continue
		im.convert(Image.FORMAT_RGB8)
		im.resize(int(d[2]), int(d[2]), Image.INTERPOLATE_LANCZOS)
		if bool(d[3]):
			_neutral(im)
		im.save_jpg(OUT + name + ".jpg", 0.92)
		_import_file(name + ".jpg", 2)
	for name: String in SKIES:
		var d: Array = SKIES[name]
		var im := _load(raw + String(d[0]), "", ".hdr")
		if im == null:
			bad += 1
			continue
		_sky(im, float(d[1])).save_webp(OUT + name + ".webp", true, 0.95)
		_import_file(name + ".webp", 0)
	_noise().save_png(OUT + "noise.png")
	_import_file("noise.png", 0)
	print("textures written, missing sources: ", bad)
	quit(1 if bad > 0 else 0)

func _load(dir: String, key: String, ext: String) -> Image:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext) and (key == "" or f.contains(key)):
			return Image.load_from_file(dir + "/" + f)
	push_error("no %s%s in %s" % [key, ext, dir])
	return null

static func _neutral(im: Image) -> void:
	var one := im.duplicate() as Image
	one.resize(1, 1, Image.INTERPOLATE_LANCZOS)
	var mean := maxf(one.get_pixel(0, 0).get_luminance(), 0.02)
	for y in im.get_height():
		for x in im.get_width():
			var l := clampf(im.get_pixel(x, y).get_luminance() / mean * 0.72, 0.0, 1.0)
			im.set_pixel(x, y, Color(l, l, l))

# HDR panorama -> ordinary picture with a soft shoulder, so clouds keep their shape and the sun does not tear.
static func _sky(im: Image, k: float) -> Image:
	im.resize(SKY_W, SKY_W / 2, Image.INTERPOLATE_BILINEAR)
	var out := Image.create(SKY_W, SKY_H, false, Image.FORMAT_RGB8)
	for y in SKY_H:
		var el := 90.0 - 98.0 * (float(y) + 0.5) / SKY_H
		var sy := clampi(int((90.0 - el) / 180.0 * (SKY_W / 2)), 0, SKY_W / 2 - 1)
		for x in SKY_W:
			var c := im.get_pixel(x, sy)
			out.set_pixel(x, y, Color(1.0 - exp(-c.r * k * 1.4), 1.0 - exp(-c.g * k * 1.4), 1.0 - exp(-c.b * k * 1.4)).linear_to_srgb())
	return out

# Four different seamless noises in one picture: broad patches, medium, fine, and streaks.
static func _noise() -> Image:
	var ch: Array = []
	for i in 4:
		var n := FastNoiseLite.new()
		n.seed = 11 + i * 7
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_octaves = 4
		n.frequency = [0.012, 0.03, 0.09, 0.02][i]
		ch.append(n.get_seamless_image(256, 256))
	var out := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			out.set_pixel(x, y, Color(ch[0].get_pixel(x, y).r, ch[1].get_pixel(x, y).r, ch[2].get_pixel(x, y).r, ch[3].get_pixel(x, y).r))
	return out

# mode 2: GPU block compression. mode 0: kept lossless (smooth skies, noise).
static func _import_file(file: String, mode: int) -> void:
	var path := OUT + file + ".import"
	if FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("""[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="%s"

[params]

compress/mode=%d
compress/high_quality=false
compress/normal_map=2
mipmaps/generate=true
mipmaps/limit=-1
process/fix_alpha_border=true
detect_3d/compress_to=0
""" % [OUT + file, mode])
	f.close()
