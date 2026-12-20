extends RefCounted
# All geometry is original. Fixed objects are grouped by mesh, material and size.
# The collision world is built here from the same numbers as the scenery, so what you see is what you hit.
const Collision = preload("res://core/collision.gd")
var mats := {}
var batches := {}
var root: Node3D
var wheels: Array[Node3D] = []
var freight: Node3D
var body: Node3D                    # chassis, cab and load; pitches, rolls and settles. Wheels stay level.
var world := Collision.new()
var cones: Array = []               # {"id", "x", "z"}: soft obstacles drawn as one MultiMesh
var cone_mm: MultiMesh
var cone_down: Array[bool] = []     # true for cones drawn lying down (also readable without a renderer)

func paint(h: String) -> StandardMaterial3D:
	if not mats.has(h):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(h)
		m.roughness = 0.88
		mats[h] = m
	return mats[h]

func cube(parent: Node3D, p: Vector3, size: Vector3, col: String) -> void:
	var key := str(size) + col
	if parent == root:
		if not batches.has(key):
			batches[key] = [size, col, []]
		batches[key][2].append(p)
		return
	var a := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = paint(col)
	a.mesh = mesh
	parent.add_child(a)
	a.position = p

func bake() -> void:
	for k in batches:
		var group: Array = batches[k]
		var mesh := BoxMesh.new()
		mesh.size = group[0]
		mesh.material = paint(group[1])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = group[2].size()
		for j in mm.instance_count:
			mm.set_instance_transform(j, Transform3D(Basis.IDENTITY, group[2][j]))
		var holder := MultiMeshInstance3D.new()
		holder.multimesh = mm
		root.add_child(holder)
	batches.clear()

func signboard(parent: Node3D, p: Vector3, words: String, unit: float, back := false) -> void:
	var l := Label3D.new()
	l.font_size = 48
	l.pixel_size = unit
	l.text = words
	l.outline_size = 0
	l.modulate = Color("fff5ce")
	l.shaded = false
	l.double_sided = false
	parent.add_child(l)
	l.position = p
	if back:
		l.rotation.y = PI

func build(parent: Node3D) -> Node3D:
	root = parent
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.05
	sun.light_color = Color("fff1d8")
	sun.shadow_enabled = false
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("96d5e5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff4e4")
	env.ambient_light_energy = 0.63
	env.fog_enabled = true
	env.fog_light_color = Color("ecd7af")
	env.fog_density = 0.0024
	world.environment = env
	root.add_child(world)
	cube(root, Vector3(0,-0.43,0),Vector3(900,0.6,900),"c7975f")
	cube(root,Vector3(0,-0.10,0),Vector3(30,0.2,249),"495560")
	for j in range(-24,25):
		cube(root,Vector3(0,0.012,j*5),Vector3(0.12,0.02,2.8),"fff4c8")
		for side in [-1,1]:
			cube(root,Vector3(side*14.8,0.25,j*5),Vector3(0.45,0.52,4.98),"ffb62a" if j%2 else "203143")
	for side in [-1,1]:
		cube(root,Vector3(side*7.6,0.01,0),Vector3(0.14,0.02,248),"f9ddaf")
		cube(root,Vector3(side*14.8,0.8,0),Vector3(0.16,0.15,248),"ccd3cc")
		cube(root,Vector3(0,1.1,side*125),Vector3(32,2.5,0.48),"947263")
		for i in range(-5,6):
			var z := i*22
			cube(root,Vector3(side*22,5,z),Vector3(0.48,10.3,0.48),"53423a")
			cube(root,Vector3(side*22,9.2,z),Vector3(4.0,0.2,0.24),"3f4146")
			cube(root,Vector3(side*28,1.5,z+5),Vector3(0.65,3.3,0.69),"805341")
			cube(root,Vector3(side*28,4.0,z+5),Vector3(4.7,3,4.7),"637d45" if i%2 else "476d50")
			cube(root,Vector3(side*28,5.6,z+5),Vector3(3.1,1.2,3.1),"849649")
			if i%3==0:
				cube(root,Vector3(side*21,2.55,z-7),Vector3(9.5,5.3,12),"e2c49f")
				cube(root,Vector3(side*21,5.5,z-7),Vector3(10.7,0.7,13.5),"c35734" if side<0 else "166e6d")
				for door in [-1,1]:
					cube(root,Vector3(side*16.2,2.08,z-7+door*2.8),Vector3(0.2,4.16,4.4),"466075")
			else:
				cube(root,Vector3(side*19,1.1,z),Vector3(4.4,2.4,10),"bc6140" if i%2 else "257f87")
				for r in range(-4,5):
					cube(root,Vector3(side*16.78,1.1,z+r),Vector3(0.1,2.38,0.11),"3d4c56")
		for i in range(-4,5):
			var hill := MeshInstance3D.new()
			var mound := CylinderMesh.new()
			mound.radial_segments = 7
			mound.top_radius = 9
			mound.bottom_radius = 71
			mound.height = 30 + 10*abs(i%3)
			mound.material = paint("9d8963" if i%2 else "838966")
			hill.mesh = mound
			root.add_child(hill)
			hill.position = Vector3(i*72,0,side*(191+abs(i%2)*33))
		var target: int = side * 104
		var col := "f6b64a" if side==1 else "56ecb2"
		for offset in [-1,1]:
			cube(root,Vector3(-3.5+offset*3.5,0.031,target),Vector3(0.19,0.025,18),col)
			cube(root,Vector3(-3.5,0.031,target+offset*9),Vector3(7.18,0.025,0.18),col)
			cube(root,Vector3(-10+offset*2.9,3.4,target-10),Vector3(0.25,6.8,0.25),"f7edd9")
		var board_z: int = target-10
		cube(root,Vector3(-10.0,6.55,board_z),Vector3(6.5,1.5,0.35),"124f50")
		signboard(root,Vector3(-10.0,6.55,board_z+0.2),"A    LOADING" if side==1 else "B    RECEIVING",0.014)
	for z in [48,-28,-76]:
		cube(root,Vector3(-10,2.6,z),Vector3(0.16,5.2,0.16),"f2e2c4")
		cube(root,Vector3(-10,4.9,z),Vector3(5.0,1.5,0.22),"196a68")
		signboard(root,Vector3(-10,4.9,z+0.13),"YARD   B" if z>0 else ("SLOW" if z < -50 else "KEEP LEFT"),0.014)
	build_props()
	bake()
	return make_truck()

func solid(id: String, x: float, z: float, hx: float, hz: float) -> void:
	world.add_box(id, x, z, hx, hz)

# Everything the truck can touch: kerbs, end walls, toll islands, barrels, a parked van, a pallet stack and
# a set of knock-down cones. All of it sits in the right half of the road or beside the lanes, so the left
# lane that the 35 s benchmark follows (x = -3.5) stays clear.
func build_props() -> void:
	for side in [-1, 1]:
		solid("kerb_%d" % side, side * 14.8, 0.0, 0.225, 125.0)
		solid("end_wall_%d" % side, 0.0, side * 125.0, 16.0, 0.24)
	# Toll plaza Y1 at z = 0 (fictional). The booth islands sit either side of the truck lane.
	for x in [0.0, -8.2]:
		cube(root, Vector3(x, 0.14, 0.0), Vector3(1.8, 0.28, 7.0), "9ea49e")
		cube(root, Vector3(x, 1.5, 0.0), Vector3(1.5, 2.4, 2.6), "e8dcc0")
		cube(root, Vector3(x, 2.0, 0.0), Vector3(1.56, 0.7, 2.0), "27414f")
		cube(root, Vector3(x, 0.36, 3.0), Vector3(1.8, 0.16, 0.5), "ffb62a")
		cube(root, Vector3(x, 0.36, -3.0), Vector3(1.8, 0.16, 0.5), "ffb62a")
		for z in [-2.6, 2.6]:
			cube(root, Vector3(x, 3.7, z), Vector3(0.45, 7.0, 0.45), "53423a")
	solid("toll_island_c", 0.0, 0.0, 0.9, 3.5)
	solid("toll_island_l", -8.2, 0.0, 0.9, 3.5)
	for z in [-2.6, 2.6]:
		cube(root, Vector3(-4.1, 7.45, z), Vector3(10.9, 0.6, 0.7), "3f4146")
	cube(root, Vector3(-4.1, 6.4, 2.45), Vector3(5.2, 1.0, 0.16), "124f50")
	signboard(root, Vector3(-4.1, 6.4, 2.55), "TOLL    Y1", 0.014)
	cube(root, Vector3(-4.1, 6.4, -2.45), Vector3(5.2, 1.0, 0.16), "124f50")
	signboard(root, Vector3(-4.1, 6.4, -2.55), "TOLL    Y1", 0.014, true)
	# Barrels, a parked van and a pallet stack: hard obstacles.
	for b in [[10.5, -55.0], [11.4, -55.0], [10.9, -56.1]]:
		cube(root, Vector3(b[0], 0.5, b[1]), Vector3(0.62, 1.0, 0.62), "2b5fa8")
		cube(root, Vector3(b[0], 0.62, b[1]), Vector3(0.66, 0.14, 0.66), "e9edf0")
		solid("barrel_%d_%d" % [int(b[0] * 10), int(b[1] * 10)], b[0], b[1], 0.32, 0.32)
	cube(root, Vector3(9.5, 1.3, 20.0), Vector3(2.1, 2.2, 4.8), "d9d4c8")
	cube(root, Vector3(9.5, 1.9, 17.9), Vector3(1.9, 0.8, 0.12), "27414f")
	cube(root, Vector3(9.5, 0.3, 20.0), Vector3(2.2, 0.5, 5.0), "2a3138")
	solid("parked_van", 9.5, 20.0, 1.1, 2.5)
	cube(root, Vector3(10.0, 0.8, -95.0), Vector3(2.4, 1.6, 2.4), "b08a52")
	cube(root, Vector3(10.0, 1.65, -95.0), Vector3(2.5, 0.1, 2.5), "8a6a3a")
	solid("pallet_stack", 10.0, -95.0, 1.2, 1.2)
	# Cones: a lane-closure taper at z = 50..70 and a gateway at z = -20.
	var spots: Array = []
	for i in 6:
		spots.append([7.0 - i * 1.1, 70.0 - i * 4.0])
	spots.append([4.5, -20.0])
	spots.append([8.5, -20.0])
	for i in spots.size():
		cones.append({"id": "cone_%02d" % i, "x": spots[i][0], "z": spots[i][1]})
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = 0.22
	mesh.height = 0.7
	mesh.radial_segments = 8
	mesh.material = paint("ff6a1a")
	cone_mm = MultiMesh.new()
	cone_mm.transform_format = MultiMesh.TRANSFORM_3D
	cone_mm.mesh = mesh
	cone_mm.instance_count = cones.size()
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = cone_mm
	root.add_child(holder)
	reset_props()
	sync_cones([])

# Puts every knocked-over cone back in the collision world. Call before attaching a new or restored run.
func reset_props() -> void:
	for c in cones:
		if not world.has_box(c["id"]):
			world.add_box(c["id"], c["x"], c["z"], 0.22, 0.22, true)

# Draws cones upright, or lying down once they are in the knocked list. cone_down mirrors what is drawn.
func sync_cones(knocked: Array) -> void:
	cone_down.resize(cones.size())
	for i in cones.size():
		var c: Dictionary = cones[i]
		var p := Vector3(c["x"], 0.35, c["z"])
		var b := Basis.IDENTITY
		cone_down[i] = knocked.has(c["id"])
		if cone_down[i]:
			b = Basis(Vector3.UP, 0.7 * i) * Basis(Vector3.RIGHT, deg_to_rad(82.0))
			p.y = 0.2
		cone_mm.set_instance_transform(i, Transform3D(b, p))

# Cosmetic body motion from the vehicle model. Wheels stay on the road.
func set_pose(pitch: float, roll: float, sag: float) -> void:
	body.rotation.x = pitch
	body.rotation.z = roll
	body.position.y = -sag

func make_truck() -> Node3D:
	var t := Node3D.new()
	root.add_child(t)
	body = Node3D.new()
	t.add_child(body)
	cube(body,Vector3(0,0.76,0),Vector3(1.8,0.5,8.95),"25333e")
	cube(body,Vector3(0,1.2,1.2),Vector3(2.5,0.32,6.5),"8d3924")
	cube(body,Vector3(0,1.8,-3.3),Vector3(2.48,1.8,2.35),"d85229")
	cube(body,Vector3(0,2.95,-3.3),Vector3(2.38,0.85,2.25),"1c4756")
	cube(body,Vector3(0,3.45,-3.3),Vector3(2.55,0.21,2.5),"fff0be")
	cube(body,Vector3(0,1.65,-4.495),Vector3(1.79,0.56,0.05),"142d39")
	cube(body,Vector3(0,0.62,-4.56),Vector3(2.4,0.3,0.2),"2b3640")
	cube(body,Vector3(1.18,0.62,0.0),Vector3(0.5,0.62,1.5),"6c7378")
	for s in [-1,1]:
		cube(body,Vector3(s*1.41,2.8,-4.0),Vector3(0.4,0.11,0.11),"182c36")
		cube(body,Vector3(s*1.59,2.79,-4.0),Vector3(0.17,0.61,0.1),"274758")
		cube(body,Vector3(s*1.23,2.29,-3.3),Vector3(0.05,0.14,2.4),"ffbf45")
		cube(body,Vector3(s*0.98,1.26,-4.51),Vector3(0.36,0.3,0.08),"fff0b4")
		cube(body,Vector3(s*0.87,0.98,4.47),Vector3(0.48,0.19,0.07),"fc4930")
		for z in [-2.6,2.4]:
			var hub := Node3D.new()
			t.add_child(hub)
			hub.position = Vector3(s*1.01,0.51,z)
			wheels.append(hub)
			for r in [0.51,0.29]:
				var tire := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = r
				cm.bottom_radius = r
				cm.height = 0.42 if r>0.4 else 0.44
				cm.radial_segments = 14
				cm.material = paint("162430" if r>0.4 else "dec59c")
				tire.mesh = cm
				tire.rotation.z = PI/2
				hub.add_child(tire)
			cube(hub,Vector3(s*0.226,0,0),Vector3(0.02,0.48,0.05),"79564b")
	freight = Node3D.new()
	body.add_child(freight)
	cube(freight,Vector3(0,2.48,1.2),Vector3(2.45,2.27,6.44),"14787a")
	for z in range(-1,5):
		cube(freight,Vector3(0,2.49,z),Vector3(2.49,2.30,0.06),"184356")
	for s in [-1,1]:
		cube(freight,Vector3(s*1.01,2.48,4.433),Vector3(0.052,2.2,0.06),"fff1c1")
	cube(freight,Vector3(0,2.46,4.465),Vector3(1.95,0.81,0.04),"183845")
	signboard(freight,Vector3(0,2.47,4.51),"HORN  OK",0.007)
	cube(body,Vector3(0,0.88,4.492),Vector3(0.8,0.24,0.04),"f6b53a")
	signboard(body,Vector3(0,0.89,4.521),"KA  01",0.0036)
	return t

