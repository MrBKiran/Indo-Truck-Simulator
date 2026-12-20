extends RefCounted
# A small mesh builder for vehicles and props: flat-shaded, vertex-coloured, one surface, all original geometry.
# Callers: core/truck_model.gd (the truck, its wheels and load) and core/prop_models.gd (toll plaza, trees, signs).
# It makes plain arrays, so a model is one draw call. Colours are written as sRGB and drawn through material(),
# which marks the vertex colours as sRGB.
#
# Winding: Godot draws a triangle (a, b, c) front-facing when it looks clockwise; its front normal is (c-a) x (b-a).
# quad() and tri() work that out from the `out` direction you give them, so shapes cannot come out inside-out.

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
	c.append(col)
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

# Bakes simple lighting into the vertex colours, for parts drawn unshaded so they look the same whichever way the
# sun is. light_dir is the direction the light travels (from the light towards the scene).
func bake_light(light_dir: Vector3, ambient := 0.55) -> void:
	var toward := -light_dir.normalized()
	for j in c.size():
		var f := ambient + (1.0 - ambient) * maxf(0.0, n[j].dot(toward))
		var col := c[j]
		c[j] = Color(col.r * f, col.g * f, col.b * f, col.a)

func to_mesh(mat: Material) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mat)
	return m
