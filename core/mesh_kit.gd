extends RefCounted
# A small mesh builder for vehicles, buildings and props: one surface, all original geometry. Each part has a paint colour and
# a surface type (kind, one of the M_* numbers), which shaders/solid.gdshader turns into concrete, sheet metal, glass, car
# paint and so on. UVs are in metres, laid on by the direction a face looks.
# Callers: core/truck_model.gd (the truck, its wheels and load) and core/prop_models.gd (toll plaza, trees, signs).
# It makes plain arrays, so a model is one draw call. Colours are written as sRGB and drawn through material(),
# which marks the vertex colours as sRGB.
#
# Winding: Godot draws a triangle (a, b, c) front-facing when it looks clockwise; its front normal is (c-a) x (b-a).
# quad() and tri() work that out from the `out` direction you give them, so shapes cannot come out inside-out.

const M_CONCRETE := 1
const M_PLASTER := 2
const M_SHEET := 3
const M_TILES := 4
const M_SHUTTER := 5
const M_PLANKS := 6
const M_WINDOW := 7
const M_PAINT := 8
const M_LAMP := 9
const M_SIGN := 10
const M_CHROME := 11
const M_RUBBER := 12
const M_GLASS := 13
const M_STEEL := 14
const M_PLAIN := 15
const M_PLASTIC_TANK := 12          # the same soft black surface as rubber

var kind := M_PLAIN               # the surface type given to everything added from now on
var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var i := PackedInt32Array()

static func material(roughness := 0.78) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = roughness
	return m

@warning_ignore("integer_division")
func triangles() -> int:
	return i.size() / 3

func _vert(p: Vector3, nrm: Vector3, col: Color) -> int:
	v.append(p)
	n.append(nrm)
	c.append(Color(col.r, col.g, col.b, float(kind) / 15.0))
	return v.size() - 1

# Quad whose corners a, b, cc, d run around its edge; wound so the front faces `out`.
func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
	var nrm := out.normalized()
	var front := (cc - a).cross(b - a)
	var ia := _vert(a, nrm, col)
	var ic := _vert(cc, nrm, col)
	var ib: int
	var id: int
	if front.dot(out) >= 0.0:
		ib = _vert(b, nrm, col)
		id = _vert(d, nrm, col)
	else:
		ib = _vert(d, nrm, col)
		id = _vert(b, nrm, col)
	i.append_array([ia, ib, ic, ia, ic, id])

func tri(a: Vector3, b: Vector3, cc: Vector3, out: Vector3, col: Color) -> void:
	var nrm := out.normalized()
	var ia := _vert(a, nrm, col)
	var ib := _vert(b, nrm, col)
	var ic := _vert(cc, nrm, col)
	if (cc - a).cross(b - a).dot(out) >= 0.0:
		i.append_array([ia, ib, ic])
	else:
		i.append_array([ia, ic, ib])

# Axis-aligned box centred on p with size s.
func box(p: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var x0 := p.x - h.x
	var x1 := p.x + h.x
	var y0 := p.y - h.y
	var y1 := p.y + h.y
	var z0 := p.z - h.z
	var z1 := p.z + h.z
	quad(Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3.RIGHT, col)
	quad(Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3.LEFT, col)
	quad(Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col)
	quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.DOWN, col)
	quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.BACK, col)
	quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3.FORWARD, col)

# A convex side profile (points are (z, y), in order around the shape) extruded across x0..x1. Cab shells, wedges.
func prism_zy(profile: PackedVector2Array, x0: float, x1: float, col: Color) -> void:
	var cen := Vector2.ZERO
	for p in profile:
		cen += p
	cen /= float(profile.size())
	for k in range(1, profile.size() - 1):
		tri(Vector3(x1, profile[0].y, profile[0].x), Vector3(x1, profile[k].y, profile[k].x), Vector3(x1, profile[k + 1].y, profile[k + 1].x), Vector3.RIGHT, col)
		tri(Vector3(x0, profile[0].y, profile[0].x), Vector3(x0, profile[k].y, profile[k].x), Vector3(x0, profile[k + 1].y, profile[k + 1].x), Vector3.LEFT, col)
	for k in profile.size():
		var a := profile[k]
		var b := profile[(k + 1) % profile.size()]
		var perp := Vector2(b.y - a.y, -(b.x - a.x))              # (z, y) perpendicular to the edge
		if perp.dot((a + b) * 0.5 - cen) < 0.0:
			perp = -perp
		quad(Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, b.y, b.x), Vector3(0, perp.y, perp.x), col)

# A convex front profile (points are (x, y), in order) extruded along z0..z1. Tarpaulin loads, canopies.
func prism_xy(profile: PackedVector2Array, z0: float, z1: float, col: Color) -> void:
	var cen := Vector2.ZERO
	for p in profile:
		cen += p
	cen /= float(profile.size())
	for k in range(1, profile.size() - 1):
		tri(Vector3(profile[0].x, profile[0].y, z1), Vector3(profile[k].x, profile[k].y, z1), Vector3(profile[k + 1].x, profile[k + 1].y, z1), Vector3.BACK, col)
		tri(Vector3(profile[0].x, profile[0].y, z0), Vector3(profile[k].x, profile[k].y, z0), Vector3(profile[k + 1].x, profile[k + 1].y, z0), Vector3.FORWARD, col)
	for k in profile.size():
		var a := profile[k]
		var b := profile[(k + 1) % profile.size()]
		var perp := Vector2(b.y - a.y, -(b.x - a.x))              # (x, y) perpendicular to the edge
		if perp.dot((a + b) * 0.5 - cen) < 0.0:
			perp = -perp
		quad(Vector3(a.x, a.y, z0), Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(b.x, b.y, z0), Vector3(perp.x, perp.y, 0), col)

# A flat convex polygon (corners in order) facing `out`. Windows, plates, panels.
func panel(points: PackedVector3Array, out: Vector3, col: Color) -> void:
	for k in range(1, points.size() - 1):
		tri(points[0], points[k], points[k + 1], out, col)

# Cylinder along axis 0 (x), 1 (y) or 2 (z), centred on p.
func cylinder(p: Vector3, radius: float, length: float, sides: int, col: Color, axis := 0, caps := true) -> void:
	var u := Vector3.RIGHT
	var a := Vector3.UP
	var b := Vector3.BACK
	if axis == 1:
		u = Vector3.UP
		a = Vector3.BACK
		b = Vector3.RIGHT
	elif axis == 2:
		u = Vector3.BACK
		a = Vector3.RIGHT
		b = Vector3.UP
	var h := u * (length * 0.5)
	for k in sides:
		var t0 := TAU * k / sides
		var t1 := TAU * (k + 1) / sides
		var r0 := a * cos(t0) + b * sin(t0)
		var r1 := a * cos(t1) + b * sin(t1)
		quad(p - h + r0 * radius, p + h + r0 * radius, p + h + r1 * radius, p - h + r1 * radius, r0 + r1, col)
		if caps:
			tri(p + h, p + h + r0 * radius, p + h + r1 * radius, u, col)
			tri(p - h, p - h + r0 * radius, p - h + r1 * radius, -u, col)

# A band that follows an arc in the (z, y) plane, seen from the side: wheel arches and mudguards.
# Angles are measured from +z towards +y.
func arc_band(cz: float, cy: float, r_in: float, r_out: float, x0: float, x1: float, deg0: float, deg1: float, steps: int, col: Color) -> void:
	for k in steps:
		var t0 := deg_to_rad(lerpf(deg0, deg1, float(k) / steps))
		var t1 := deg_to_rad(lerpf(deg0, deg1, float(k + 1) / steps))
		var d0 := Vector2(cos(t0), sin(t0))
		var d1 := Vector2(cos(t1), sin(t1))
		var mid := Vector3(0, d0.y + d1.y, d0.x + d1.x)
		quad(Vector3(x0, cy + d0.y * r_out, cz + d0.x * r_out), Vector3(x1, cy + d0.y * r_out, cz + d0.x * r_out), Vector3(x1, cy + d1.y * r_out, cz + d1.x * r_out), Vector3(x0, cy + d1.y * r_out, cz + d1.x * r_out), mid, col)
		quad(Vector3(x0, cy + d0.y * r_in, cz + d0.x * r_in), Vector3(x1, cy + d0.y * r_in, cz + d0.x * r_in), Vector3(x1, cy + d1.y * r_in, cz + d1.x * r_in), Vector3(x0, cy + d1.y * r_in, cz + d1.x * r_in), -mid, col)
		quad(Vector3(x1, cy + d0.y * r_in, cz + d0.x * r_in), Vector3(x1, cy + d0.y * r_out, cz + d0.x * r_out), Vector3(x1, cy + d1.y * r_out, cz + d1.x * r_out), Vector3(x1, cy + d1.y * r_in, cz + d1.x * r_in), Vector3.RIGHT, col)
		quad(Vector3(x0, cy + d0.y * r_in, cz + d0.x * r_in), Vector3(x0, cy + d0.y * r_out, cz + d0.x * r_out), Vector3(x0, cy + d1.y * r_out, cz + d1.x * r_out), Vector3(x0, cy + d1.y * r_in, cz + d1.x * r_in), Vector3.LEFT, col)

# A low-polygon blob (squashed sphere) with a little deterministic lumpiness: tree canopies, bushes.
func blob(p: Vector3, radii: Vector3, sides: int, rings: int, col: Color, seed_value := 0, lump := 0.12) -> void:
	var rows: Array = []
	for r in rings + 1:
		var phi := PI * r / rings
		var row: Array = []
		for k in sides:
			var th := TAU * k / sides
			var wob := 1.0 + lump * sin(float(seed_value) * 1.7 + float(k) * 2.3 + float(r) * 1.3)
			if r == 0 or r == rings:
				wob = 1.0
			row.append(p + Vector3(sin(phi) * cos(th) * radii.x * wob, cos(phi) * radii.y, sin(phi) * sin(th) * radii.z * wob))
		rows.append(row)
	for r in rings:
		for k in sides:
			var k2 := (k + 1) % sides
			var a: Vector3 = rows[r][k]
			var b: Vector3 = rows[r][k2]
			var d: Vector3 = rows[r + 1][k]
			var e: Vector3 = rows[r + 1][k2]
			var mid := (a + b + d + e) * 0.25 - p
			if r == 0:
				tri(a, e, d, mid, col)                      # the top pole: a and b are the same point
			elif r == rings - 1:
				tri(a, b, d, mid, col)                      # the bottom pole: d and e are the same point
			else:
				quad(a, b, e, d, mid, col)

# ---------------------------------------------------------------- smooth and rounded shapes
# A triangle with its own normal at each corner; wound so that the front faces the average of them.
func smooth_tri(a: Vector3, b: Vector3, cc: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color) -> void:
	var front := (cc - a).cross(b - a)
	if front.length_squared() < 1e-14:
		return
	var ia := _vert(a, na.normalized(), col)
	var ib := _vert(b, nb.normalized(), col)
	var ic := _vert(cc, nc.normalized(), col)
	if front.dot(na + nb + nc) >= 0.0:
		i.append_array([ia, ib, ic])
	else:
		i.append_array([ia, ic, ib])

func smooth_quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, col: Color) -> void:
	smooth_tri(a, b, cc, na, nb, nc, col)
	smooth_tri(a, cc, d, na, nc, nd, col)

# A box whose edges are cut by a small chamfer `r` with blended normals, so they catch the light like pressed metal.
func bevel_box(p: Vector3, s: Vector3, r: float, col: Color) -> void:
	var h := s * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.98)
	var q := h - Vector3.ONE * r
	for ax in 3:
		var u := (ax + 1) % 3
		var w := (ax + 2) % 3
		for sg: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[ax] = sg
			var pts: Array = []
			for k: Array in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				var t := Vector3.ZERO
				t[ax] = sg * h[ax]
				t[u] = float(k[0]) * q[u]
				t[w] = float(k[1]) * q[w]
				pts.append(p + t)
			quad(pts[0], pts[1], pts[2], pts[3], out, col)
	for ax in 3:                                               # the twelve edges
		var u := (ax + 1) % 3
		var w := (ax + 2) % 3
		for su: float in [-1.0, 1.0]:
			for sw: float in [-1.0, 1.0]:
				var nu := Vector3.ZERO
				nu[u] = su
				var nw := Vector3.ZERO
				nw[w] = sw
				var a := Vector3.ZERO
				a[u] = su * h[u]
				a[w] = sw * q[w]
				var b := Vector3.ZERO
				b[u] = su * q[u]
				b[w] = sw * h[w]
				var e := Vector3.ZERO
				e[ax] = q[ax]
				smooth_quad(p + a - e, p + a + e, p + b + e, p + b - e, nu, nu, nw, nw, col)
	for sx: float in [-1.0, 1.0]:                              # the eight corners
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				smooth_tri(p + Vector3(sx * h.x, sy * q.y, sz * q.z), p + Vector3(sx * q.x, sy * h.y, sz * q.z), p + Vector3(sx * q.x, sy * q.y, sz * h.z),
					Vector3(sx, 0, 0), Vector3(0, sy, 0), Vector3(0, 0, sz), col)

# A smooth round shape turned on a lathe. profile: (radius, distance along the axis); axis 0 x, 1 y, 2 z.
func lathe(p: Vector3, profile: PackedVector2Array, sides: int, col: Color, axis := 0) -> void:
	var u: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][axis]
	var a: Vector3 = [Vector3.UP, Vector3.BACK, Vector3.RIGHT][axis]
	var b: Vector3 = [Vector3.BACK, Vector3.RIGHT, Vector3.UP][axis]
	var turn := 1.0
	var area := 0.0                                            # which side of the profile is outside
	for k in profile.size() - 1:
		area += (profile[k + 1].y - profile[k].y) * (profile[k].x + profile[k + 1].x)
	if area < 0.0:
		turn = -1.0
	for k in profile.size() - 1:
		var p0 := profile[k]
		var p1 := profile[k + 1]
		var d := p1 - p0
		var nr := Vector2(d.y, -d.x).normalized() * turn         # (radial, axial)
		for j in sides:
			var t0 := TAU * j / sides
			var t1 := TAU * (j + 1) / sides
			var r0 := a * cos(t0) + b * sin(t0)
			var r1 := a * cos(t1) + b * sin(t1)
			smooth_quad(p + r0 * p0.x + u * p0.y, p + r0 * p1.x + u * p1.y, p + r1 * p1.x + u * p1.y, p + r1 * p0.x + u * p0.y,
				r0 * nr.x + u * nr.y, r0 * nr.x + u * nr.y, r1 * nr.x + u * nr.y, r1 * nr.x + u * nr.y, col)

# A round bar through a list of points: mirror arms, grab rails, ladders, cables.
func tube(points: PackedVector3Array, radius: float, sides: int, col: Color) -> void:
	for k in points.size() - 1:
		var d := (points[k + 1] - points[k]).normalized()
		var a := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var b := d.cross(a)
		for j in sides:
			var t0 := TAU * j / sides
			var t1 := TAU * (j + 1) / sides
			var r0 := a * cos(t0) + b * sin(t0)
			var r1 := a * cos(t1) + b * sin(t1)
			smooth_quad(points[k] + r0 * radius, points[k + 1] + r0 * radius, points[k + 1] + r1 * radius, points[k] + r1 * radius, r0, r0, r1, r1, col)

# Skins a row of rings (each an Array of Vector3 with the same number of points, going round) with smooth normals that point
# away from each ring's middle. Car bodies, cab shells, tanks. `open` leaves the ring unclosed.
func loft(rings: Array, col: Color, open := false) -> void:
	var m: int = (rings[0] as Array).size()
	var last := m - 1 if open else m
	var normals: Array = []
	for k in rings.size():
		var row: Array = []
		var prev: Array = rings[maxi(k - 1, 0)]
		var next: Array = rings[mini(k + 1, rings.size() - 1)]
		var ring: Array = rings[k]
		var mid := Vector3.ZERO
		for q: Vector3 in ring:
			mid += q / float(m)
		for j in m:
			var along: Vector3 = next[j] - prev[j]
			var round_: Vector3 = ring[mini(j + 1, m - 1) if open else (j + 1) % m] - ring[maxi(j - 1, 0) if open else (j + m - 1) % m]
			var nn := along.cross(round_).normalized()
			row.append(nn if nn.dot(ring[j] - mid) >= 0.0 else -nn)
		normals.append(row)
	for k in rings.size() - 1:
		for j in last:
			var j2 := (j + 1) % m
			smooth_quad(rings[k][j], rings[k + 1][j], rings[k + 1][j2], rings[k][j2], normals[k][j], normals[k + 1][j], normals[k + 1][j2], normals[k][j2], col)

# Darkens everything near the ground and under overhangs a little: cheap baked shade that follows the shape.
func shade_below(y0: float, y1: float, dark: float) -> void:
	for j in v.size():
		var f := lerpf(dark, 1.0, smoothstep(y0, y1, v[j].y))
		if n[j].y < -0.5:
			f *= 0.7
		c[j] = Color(c[j].r * f, c[j].g * f, c[j].b * f, c[j].a)
# Bakes simple lighting into the vertex colours, for parts drawn unshaded so they look the same whichever way the
# sun is. light_dir is the direction the light travels (from the light towards the scene).
func bake_light(light_dir: Vector3, ambient := 0.55) -> void:
	var toward := -light_dir.normalized()
	for j in c.size():
		var f := ambient + (1.0 - ambient) * maxf(0.0, n[j].dot(toward))
		var col := c[j]
		c[j] = Color(col.r * f, col.g * f, col.b * f, col.a)

# Metres across the face, whichever way it looks.
func _uvs() -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(v.size())
	for j in v.size():
		var a := n[j].abs()
		var p := v[j]
		if a.y >= a.x and a.y >= a.z:
			out[j] = Vector2(p.x, p.z)
		elif a.x >= a.z:
			out[j] = Vector2(p.z, -p.y)
		else:
			out[j] = Vector2(p.x, -p.y)
	return out

func to_mesh(mat: Material) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = _uvs()
	arr[Mesh.ARRAY_INDEX] = i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mat)
	return m
