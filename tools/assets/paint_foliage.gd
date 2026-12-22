extends SceneTree
# Paints res://textures/foliage.png: sixteen 512-pixel pictures of leafy branches, fronds, grass and crops with a clear
# background. Broad leaves are cut from the CC0 leaf photos; palms, bamboo, needles and grass are drawn with tapered
# strokes. The plant meshes in core/plants.gd map their leaf cards onto these cells. Runs without a window:
#   Godot --headless --path . --script res://tools/assets/paint_foliage.gd -- "D:/openworld car/assets_raw"

const BuildTextures = preload("res://tools/assets/build_textures.gd")
const N := 512
const OUT := "res://textures/foliage.png"

var atlas: Image
var cell: Image
var rng := RandomNumberGenerator.new()
var raw := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("give the folder of downloaded photos")
		quit(2)
		return
	raw = String(args[0]).trim_suffix("/") + "/ambientcg/"
	atlas = Image.create(N * 4, N * 4, false, Image.FORMAT_RGBA8)
	var oval := _leaves("LeafSet022", 3, 2, Vector2(0, 1))
	var heart := _leaves("LeafSet023", 2, 3, Vector2(-1, 0))
	var serrate := _leaves("LeafSet005", 4, 1, Vector2(0, 1)).slice(2)
	var jobs := [
		func(): _branch(oval, 150, 74.0, Color(0.62, 0.78, 0.55), 0.25),          # 0 mango, jamun, ficus
		func(): _branch(heart, 95, 84.0, Color(0.66, 0.74, 0.50), 0.3),           # 1 peepal
		func(): _pinnate(serrate, Color(0.75, 0.95, 0.5)),                        # 2 neem
		func(): _acacia(),                                                        # 3 babul, khejri, prosopis
		func(): _frond(),                                                         # 4 coconut or areca frond
		func(): _fan(),                                                           # 5 palmyra
		func(): _bamboo(),                                                        # 6 bamboo
		func(): _needles(),                                                       # 7 pine, deodar
		func(): _twigs(),                                                         # 8 leafless teak or dhok in the dry season
		func(): _flowers(oval),                                                   # 9 bougainvillea of the median
		func(): _grass(130, Color(0.70, 0.58, 0.34), Color(0.50, 0.42, 0.24), 0.55, false),   # 10 dry grass
		func(): _grass(150, Color(0.36, 0.48, 0.16), Color(0.22, 0.32, 0.09), 0.5, false),    # 11 green grass
		func(): _grass(120, Color(0.62, 0.62, 0.28), Color(0.40, 0.46, 0.16), 0.22, true),    # 12 grain crop
		func(): _banana(),                                                        # 13 banana
		func(): _eucalyptus(),                                                    # 14 eucalyptus
		func(): _branch(serrate, 210, 46.0, Color(0.72, 0.74, 0.44), 0.35),       # 15 scrub bush
	]
	for i in jobs.size():
		cell = Image.create(N, N, false, Image.FORMAT_RGBA8)
		rng.seed = 100 + i
		(jobs[i] as Callable).call()
		atlas.blit_rect(cell, Rect2i(0, 0, N, N), Vector2i((i % 4) * N, (i / 4) * N))
	atlas.save_png(OUT)
	BuildTextures._import_file("foliage.png", 2)
	print("foliage painted")
	quit()

# Cuts single leaves out of a photo sheet. `stem` is the direction of the stalk in the photo; leaves are turned so that
# it points down.
func _leaves(set_name: String, cols: int, rows: int, stem: Vector2) -> Array:
	var c := Image.load_from_file(raw + "%s/%s_1K-JPG_Color.jpg" % [set_name, set_name])
	var o := Image.load_from_file(raw + "%s/%s_1K-JPG_Opacity.jpg" % [set_name, set_name])
	c.convert(Image.FORMAT_RGBA8)
	c.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	o.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	for y in 512:
		for x in 512:
			var p := c.get_pixel(x, y)
			p.a = 1.0 if o.get_pixel(x, y).r > 0.5 else 0.0
			c.set_pixel(x, y, p)
	var out: Array = []
	for r in rows:
		for k in cols:
			var im := c.get_region(Rect2i(k * 512 / cols, r * 512 / rows, 512 / cols, 512 / rows))
			var used := im.get_used_rect()
			if used.size.x < 20:
				continue
			im = im.get_region(used)
			if stem.x < 0.0:
				im.rotate_90(COUNTERCLOCKWISE)
			out.append(im)
	return out

func _put(x: int, y: int, c: Color, a := 1.0) -> void:
	if x < 2 or y < 2 or x >= N - 2 or y >= N - 2 or a <= 0.02:
		return
	var o := cell.get_pixel(x, y)
	var na := a + o.a * (1.0 - a)
	cell.set_pixel(x, y, Color((c.r * a + o.r * o.a * (1.0 - a)) / na, (c.g * a + o.g * o.a * (1.0 - a)) / na, (c.b * a + o.b * o.a * (1.0 - a)) / na, na))

# One leaf picture with its stalk at `p`, growing towards angle `ang` (0 is up), `size` pixels long.
func _leaf(im: Image, p: Vector2, ang: float, size: float, tint: Color, squash := 1.0) -> void:
	var w := im.get_width()
	var h := im.get_height()
	var k := size / float(h)
	var half := w * k * 0.5 * squash
	var up := Vector2(sin(ang), -cos(ang))
	var rt := Vector2(cos(ang), sin(ang))
	var r := int(ceilf(size + half)) + 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var d := Vector2(dx, dy)
			var v := d.dot(up)
			var u := d.dot(rt)
			if v < 0.0 or v >= size or absf(u) >= half:
				continue
			var c := im.get_pixel(clampi(int((u / (2.0 * half) + 0.5) * w), 0, w - 1), clampi(int((1.0 - v / size) * h), 0, h - 1))
			if c.a > 0.5:
				_put(int(p.x) + dx, int(p.y) + dy, Color(minf(c.r * tint.r, 1.0), minf(c.g * tint.g, 1.0), minf(c.b * tint.b, 1.0)))

# A tapered curved stroke.
func _stroke(a: Vector2, b: Vector2, bend: Vector2, w0: float, w1: float, c0: Color, c1: Color) -> void:
	var n := int(ceilf(a.distance_to(b) * 1.25)) + 2
	for i in n:
		var t := float(i) / float(n - 1)
		var p := a.lerp(b, t) + bend * (4.0 * t * (1.0 - t))
		var w := lerpf(w0, w1, t)
		var c := c0.lerp(c1, t)
		var r := int(ceilf(w))
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var d := Vector2(dx, dy).length()
				_put(int(p.x) + dx, int(p.y) + dy, c.darkened(0.25 * d / maxf(w, 1.0)), clampf(w + 0.5 - d, 0.0, 1.0))

func _shade(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k)

# A leafy branch end seen from outside: twigs from the bottom centre, back leaves dark, front leaves light.
func _branch(leaves: Array, count: int, size: float, tint: Color, spread: float) -> void:
	var root := Vector2(N * 0.5, N * 0.93)
	var tips: Array = []
	for i in 11:
		var a := lerpf(-1.25, 1.25, float(i) / 10.0) + rng.randf_range(-0.1, 0.1)
		var l := N * rng.randf_range(0.42, 0.72) * (1.0 - 0.22 * absf(a))
		var tip := root + Vector2(sin(a), -cos(a)) * l
		_stroke(root, tip, Vector2(rng.randf_range(-18, 18), 0), 4.0, 1.2, Color(0.22, 0.17, 0.11), Color(0.28, 0.26, 0.14))
		tips.append([root, tip])
	for i in count:
		var f := float(i) / count
		var tw: Array = tips[rng.randi() % tips.size()]
		var p: Vector2 = (tw[0] as Vector2).lerp(tw[1], rng.randf_range(0.25, 1.0))
		p += Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * N * 0.05
		var out := (p - Vector2(N * 0.5, N * 0.62)).angle() + PI * 0.5
		var k := lerpf(0.42, 1.0, f) * rng.randf_range(0.88, 1.1)
		_leaf(leaves[rng.randi() % leaves.size()], p, out + rng.randf_range(-1.2, 1.2) * (0.6 + spread), size * rng.randf_range(0.7, 1.1), _shade(tint, k), rng.randf_range(0.55, 1.0))

func _pinnate(leaves: Array, tint: Color) -> void:
	for i in 26:
		var f := float(i) / 26.0
		var a := rng.randf_range(-1.35, 1.35)
		var p := Vector2(N * 0.5, N * 0.9) + Vector2(sin(a), -cos(a)) * N * rng.randf_range(0.06, 0.42)
		var ang := a + rng.randf_range(-0.5, 0.5)
		var dir := Vector2(sin(ang), -cos(ang))
		var l := N * rng.randf_range(0.26, 0.36)
		var k := lerpf(0.45, 1.0, f)
		_stroke(p, p + dir * l, Vector2.ZERO, 1.6, 0.8, Color(0.3, 0.3, 0.14), Color(0.35, 0.4, 0.15))
		for j in 8:
			for s: float in [-1.0, 1.0]:
				_leaf(leaves[(i + j) % leaves.size()], p + dir * l * (0.15 + 0.105 * j), ang + s * 1.0, 46.0 - 2.4 * j, _shade(tint, k * rng.randf_range(0.85, 1.1)), 0.62)

func _acacia() -> void:
	var root := Vector2(N * 0.5, N * 0.94)
	for i in 95:
		var f := float(i) / 95.0
		var a := rng.randf_range(-1.45, 1.45)
		var p := root + Vector2(sin(a), -cos(a) * 0.85) * N * sqrt(rng.randf()) * 0.78
		if i % 4 == 0:
			_stroke(root, p, Vector2(rng.randf_range(-24, 24), 0), 2.4, 0.9, Color(0.2, 0.16, 0.11), Color(0.28, 0.24, 0.16))
		var ang := a + rng.randf_range(-1.1, 1.1)
		var dir := Vector2(sin(ang), -cos(ang))
		var side := Vector2(-dir.y, dir.x)
		var g := Color(0.42, 0.50, 0.22).lerp(Color(0.30, 0.40, 0.17), rng.randf())
		g = _shade(g, lerpf(0.5, 1.05, f))
		var l := rng.randf_range(34.0, 60.0)
		for j in 13:
			var t := float(j) / 12.0
			var q := p + dir * l * t
			var w := 11.0 * sin(PI * (0.15 + 0.8 * t))
			_stroke(q - side * w, q + side * w, dir * 2.0, 1.2, 1.2, g, g)

func _frond() -> void:
	var a := Vector2(N * 0.5, N * 0.985)
	var b := Vector2(N * 0.5, N * 0.03)
	for j in 62:
		var t := float(j) / 61.0
		var p := a.lerp(b, 0.12 + 0.88 * t)
		var l := N * 0.44 * sin(PI * (0.16 + 0.78 * t)) + 14.0
		for s: float in [-1.0, 1.0]:
			var ang := s * lerpf(1.45, 0.55, t)
			var g := Color(0.34, 0.45, 0.15).lerp(Color(0.52, 0.55, 0.22), rng.randf() * 0.7)
			var tip := p + Vector2(sin(ang), -cos(ang) * 0.75) * l * rng.randf_range(0.88, 1.0)
			_stroke(p, tip, Vector2(0, 10.0), 3.0, 0.9, _shade(g, 0.75), g)
	_stroke(a, b, Vector2.ZERO, 5.0, 1.6, Color(0.50, 0.46, 0.22), Color(0.48, 0.52, 0.22))

func _fan() -> void:
	var c := Vector2(N * 0.5, N * 0.62)
	_stroke(Vector2(N * 0.5, N * 0.98), c, Vector2.ZERO, 5.0, 4.0, Color(0.42, 0.38, 0.2), Color(0.4, 0.42, 0.2))
	for j in 44:
		var ang := lerpf(-2.35, 2.35, float(j) / 43.0)
		var g := Color(0.34, 0.42, 0.18).lerp(Color(0.46, 0.50, 0.26), float(j % 3) * 0.4)
		var d := Vector2(sin(ang), -cos(ang))
		var l := N * rng.randf_range(0.36, 0.44)
		_stroke(c, c + d * l * 0.62, Vector2.ZERO, 3.0, 9.0, _shade(g, 0.7), g)
		_stroke(c + d * l * 0.6, c + d * l, Vector2(0, 5), 8.0, 1.0, g, _shade(g, 1.1))

func _bamboo() -> void:
	var root := Vector2(N * 0.5, N * 0.97)
	for i in 120:
		var f := float(i) / 120.0
		var a := rng.randf_range(-1.2, 1.2)
		var p := root + Vector2(sin(a), -cos(a)) * N * sqrt(rng.randf()) * 0.8
		if i % 8 == 0:
			_stroke(root, p, Vector2(rng.randf_range(-14, 14), 0), 2.6, 1.0, Color(0.46, 0.46, 0.2), Color(0.4, 0.44, 0.2))
		var g := _shade(Color(0.44, 0.54, 0.20).lerp(Color(0.58, 0.58, 0.28), rng.randf()), lerpf(0.5, 1.05, f))
		var ang := a * 0.6 + rng.randf_range(0.7, 2.3) * (1.0 if rng.randf() > 0.5 else -1.0)
		var tip := p + Vector2(sin(ang), -cos(ang)) * rng.randf_range(50.0, 92.0)
		_stroke(p, p.lerp(tip, 0.5), Vector2(0, 3), 1.2, 5.0, g, g)
		_stroke(p.lerp(tip, 0.5), tip, Vector2(0, 3), 5.0, 0.7, g, g)

func _needles() -> void:
	var a := Vector2(N * 0.5, N * 0.98)
	for i in 34:
		var t := float(i) / 33.0
		var s := 1.0 if i % 2 == 0 else -1.0
		var p := a.lerp(Vector2(N * 0.5, N * 0.05), t)
		var tip := p + Vector2(s * N * 0.44 * (1.0 - t * 0.85), -30.0 + 26.0 * (1.0 - t))
		_stroke(p, tip, Vector2(0, 8), 2.6, 1.0, Color(0.2, 0.15, 0.1), Color(0.24, 0.2, 0.12))
		for j in 30:
			var q := p.lerp(tip, float(j + 1) / 30.0) + Vector2(0, 7)
			var g := _shade(Color(0.17, 0.29, 0.16).lerp(Color(0.30, 0.40, 0.24), rng.randf()), rng.randf_range(0.8, 1.15))
			for k: float in [-1.0, 1.0]:
				_stroke(q, q + Vector2(s * rng.randf_range(5, 13), k * rng.randf_range(12, 20)), Vector2.ZERO, 1.3, 0.8, _shade(g, 0.7), g)

func _twigs() -> void:
	for i in 9:
		var a := lerpf(-1.1, 1.1, float(i) / 8.0)
		var p := Vector2(N * 0.5, N * 0.97)
		var ang := a * 0.6
		for j in 6:
			var q := p + Vector2(sin(ang), -cos(ang)) * N * 0.15
			_stroke(p, q, Vector2.ZERO, 4.0 - 0.55 * j, 3.4 - 0.55 * j, Color(0.36, 0.30, 0.24), Color(0.42, 0.36, 0.29))
			for k in 3:
				var b := ang + rng.randf_range(-1.1, 1.1)
				var e := q + Vector2(sin(b), -cos(b)) * N * rng.randf_range(0.06, 0.16)
				_stroke(q, e, Vector2(rng.randf_range(-6, 6), 0), 1.7, 0.8, Color(0.4, 0.34, 0.27), Color(0.46, 0.38, 0.28))
				if rng.randf() > 0.45:
					_stroke(e, e + Vector2(rng.randf_range(-9, 9), 13), Vector2.ZERO, 5.0, 2.0, Color(0.46, 0.32, 0.16), Color(0.55, 0.40, 0.2))
			p = q
			ang += rng.randf_range(-0.35, 0.35)

func _flowers(leaves: Array) -> void:
	_branch(leaves, 170, 40.0, Color(0.6, 0.72, 0.5), 0.5)
	for i in 85:
		var a := rng.randf_range(-1.3, 1.3)
		var p := Vector2(N * 0.5, N * 0.9) + Vector2(sin(a), -cos(a)) * N * rng.randf_range(0.3, 0.76)
		var c := Color(0.80, 0.16, 0.44).lerp(Color(0.92, 0.38, 0.60), rng.randf())
		for k in 3:
			var b := rng.randf() * TAU
			_stroke(p, p + Vector2(cos(b), sin(b)) * 10.0, Vector2.ZERO, 5.0, 2.0, _shade(c, 0.8), c)

func _grass(count: int, light: Color, dark: Color, lean: float, ears: bool) -> void:
	for i in count:
		var f := float(i) / count
		var x := N * (0.5 + rng.randf_range(-0.30, 0.30))
		var h := N * rng.randf_range(0.45, 0.92) * (1.0 - 0.55 * absf(x / N - 0.5) * 2.0)
		var tip := Vector2(x + (x - N * 0.5) * 0.9 + rng.randf_range(-1, 1) * N * 0.24 * lean * 2.0, N * 0.99 - h)
		tip.x = clampf(tip.x, 8.0, N - 8.0)
		var c := _shade(dark.lerp(light, rng.randf()), lerpf(0.6, 1.1, f))
		_stroke(Vector2(x, N * 0.995), tip, Vector2(0, -h * 0.12), 3.0, 0.8, _shade(c, 0.6), c)
		if ears and i % 2 == 0:
			_stroke(tip, tip + Vector2((tip.x - x) * 0.12, -26), Vector2.ZERO, 5.5, 2.0, Color(0.70, 0.58, 0.30), Color(0.78, 0.68, 0.38))

func _banana() -> void:
	var a := Vector2(N * 0.5, N * 0.99)
	var b := Vector2(N * 0.5, N * 0.02)
	for j in 230:
		var t := float(j) / 229.0
		var p := a.lerp(b, 0.12 + 0.88 * t)
		var l := N * 0.23 * pow(sin(PI * clampf(0.04 + 0.94 * t, 0.0, 1.0)), 0.6)
		var g := Color(0.40, 0.54, 0.18).lerp(Color(0.50, 0.62, 0.24), 0.5 + 0.5 * sin(j * 0.9))
		if j % 37 > 1:
			_stroke(p, p + Vector2(-l, -20), Vector2.ZERO, 2.0, 1.8, _shade(g, 1.05), g)
		if j % 29 > 1:
			_stroke(p, p + Vector2(l, -20), Vector2.ZERO, 2.0, 1.8, _shade(g, 0.8), _shade(g, 0.85))
	_stroke(a, b, Vector2.ZERO, 5.0, 1.5, Color(0.62, 0.66, 0.34), Color(0.6, 0.66, 0.32))

func _eucalyptus() -> void:
	var root := Vector2(N * 0.5, N * 0.5)
	for i in 190:
		var f := float(i) / 190.0
		var a := rng.randf() * TAU
		var p := root + Vector2(cos(a), sin(a) * 0.9) * N * sqrt(rng.randf()) * 0.4
		if i % 9 == 0:
			_stroke(Vector2(N * 0.5, N * 0.97), p, Vector2(rng.randf_range(-20, 20), 0), 2.8, 1.0, Color(0.42, 0.36, 0.28), Color(0.4, 0.32, 0.2))
		var g := _shade(Color(0.36, 0.44, 0.27).lerp(Color(0.50, 0.55, 0.36), rng.randf()), lerpf(0.5, 1.05, f))
		var tip := p + Vector2(rng.randf_range(-22, 22), rng.randf_range(44, 74))
		_stroke(p, p.lerp(tip, 0.4), Vector2(4, 0), 1.0, 4.2, g, g)
		_stroke(p.lerp(tip, 0.4), tip, Vector2(4, 0), 4.2, 0.7, g, g)
