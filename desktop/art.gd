extends Node3D
# Landscape geometry is instanced by primitive per district.
var groups = {}
var shapes = {}
var mills = []
var wheat = []
var boats = []
var dams = []
var mill_walls = []
var currents = []
var sun
var rng = RandomNumberGenerator.new()
const TEAL = "287a74"
const WOOD = "794632"
const PALE = "ffe6b1"
const THEMES = ["bb5137", "427291", "536e61", "ba5731", "357878"]
const COATS = ["e65830", "277fb3", "a4588a", "d18c22", "2c9980", "405485", "b64649"]
const SKINS = ["c47242", "f7ba83", "8e4c34", "eeaa68", "bd704b"]


func shape(kind):
	if shapes.has(kind):
		return shapes[kind]
	var m
	if kind == 0:
		m = BoxMesh.new()
	elif kind == 1:
		m = SphereMesh.new()
		m.radial_segments = 8
		m.rings = 4
	else:
		m = CylinderMesh.new()
		m.height = 1
		m.radial_segments = 9
		if kind == 3:
			m.top_radius = 0.0
		if kind == 4:
			m.top_radius = 0.32
	shapes[kind] = m
	return m


func draw_part(pos, size, color, kind = 0, rot = Vector3.ZERO):
	if not groups.has(kind):
		groups[kind] = []
	groups[kind].append(
		[Transform3D(Basis.from_euler(rot) * Basis.from_scale(size), pos), Color(color)]
	)


func bake():
	for k in groups:
		var inst = MultiMeshInstance3D.new()
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = shape(k)
		mm.instance_count = groups[k].size()
		for j in mm.instance_count:
			mm.set_instance_transform(j, groups[k][j][0])
			mm.set_instance_color(j, groups[k][j][1])
		inst.multimesh = mm
		var mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		inst.material_override = mat
		add_child(inst)
	groups.clear()


func piece(parent, pos, size, color, kind = 0):
	var obj = MeshInstance3D.new()
	obj.mesh = shape(kind)
	parent.add_child(obj)
	obj.position = pos
	obj.scale = size
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	obj.material_override = mat
	return obj


func tree(x, z, s):
	var base = Vector3(x, 0, z)
	draw_part(base + Vector3.UP * s, Vector3(.29, 2, .29) * s, WOOD, 4)
	var col = ["547835", "729439", "7a9e43", "cc7832", "c89d33", "41744a"][rng.randi_range(0, 5)]
	if rng.randf() < .34:
		for i in 3:
			draw_part(
				base + Vector3.UP * s * (1.45 + i * .65),
				Vector3(2.25 - i * .42, 2, 2.25 - i * .42) * s,
				["235c49", "33755a", "579151"][i],
				3
			)
	else:
		for i in 5:
			var offset = Vector3(cos(i * 2) * .6, 1.94 + i * .22, sin(i * 2) * .62)
			draw_part(
				base + offset * s, Vector3(1.9, 1.88, 1.9) * s, Color(col).lightened(i * .045), 1
			)


func house(x, z, roof, h):
	var p = Vector3(x, 0, z)
	draw_part(p + Vector3.UP * h * .5, Vector3(3.7, h, 3), PALE)
	for i in [-1, 1]:
		var r = Vector3(0, 0, -i * .59)
		draw_part(p + Vector3(i * 1.1, h + .55, 0), Vector3(2.72, .24, 3.68), roof, 0, r)
		for j in 5:
			draw_part(
				p + Vector3(i * (.21 + j * .455), h + 1.17 - j * .305, 0),
				Vector3(.12, .13, 3.77),
				Color(roof).darkened(.13),
				0,
				r
			)
		draw_part(p + Vector3(i * 1.77, h * .5, 1.52), Vector3(.16, h, .15), WOOD)
		draw_part(p + Vector3(i * 1.12, 1.32, 1.54), Vector3(.77, .99, .09), "294144")
		for dir in [-1, 1]:
			draw_part(p + Vector3(i * 1.12 + .46 * dir, 1.32, 1.59), Vector3(.18, .98, .12), TEAL)
		draw_part(p + Vector3(i * 1.12, 1.32, 1.61), Vector3(.06, .96, .05), PALE)
		draw_part(p + Vector3(i * 1.12, .8, 1.65), Vector3(1.05, .16, .28), WOOD)
		for j in 6:
			draw_part(
				p + Vector3(i * 1.12 - .4 + .16 * j, .98, 1.69),
				Vector3(.21, .25, .22),
				["dd4732", "fcb539", "658333"][j % 3],
				1
			)
	for j in 13:
		draw_part(p + Vector3(0, h + j * .1, 0), Vector3(max(.05, 3.7 - j * .28), .11, 3), PALE)
	draw_part(p + Vector3(0, h - .2, 1.56), Vector3(3.88, .18, .16), WOOD)
	draw_part(p + Vector3(0, .98, 1.57), Vector3(.97, 1.96, .14), WOOD)
	draw_part(p + Vector3(0, .92, 1.66), Vector3(.76, 1.82, .09), TEAL)
	draw_part(p + Vector3(0, h + .45, 1.57), Vector3(.54, .54, .1), WOOD, 2, Vector3(PI / 2, 0, 0))
	draw_part(p + Vector3(1.3, h + .85, -.75), Vector3(.58, 1.92, .55), "a06b52")
	draw_part(p + Vector3(1.3, h + 1.82, -.75), Vector3(.73, .22, .7), WOOD)


func stall(x, z, color):
	for i in [-1, 1]:
		draw_part(Vector3(x + i * 1.31, 1, z), Vector3(.11, 2, .11), WOOD)
	draw_part(Vector3(x, .42, z), Vector3(2.8, .84, 1.2), WOOD)
	for i in 9:
		var a = x + (i - 4) * .34
		var c = PALE if i % 2 else color
		draw_part(Vector3(a, 2, z), Vector3(.345, .12, 1.8), c, 0, Vector3(.21, 0, 0))
		draw_part(Vector3(a, 1.69, z + .84), Vector3(.345, .32, .12), c)
		for j in 3:
			draw_part(
				Vector3(a, .96, z + .25 * j),
				Vector3(.31, .32, .31),
				["a1ba46", "e54827", "efae28"][i / 3],
				1
			)


func village(t):
	var z = t * 24
	draw_part(Vector3(4, -.24, z), Vector3(21, .48, 24), "94b65d")
	draw_part(Vector3(4, .01, z), Vector3(21, .04, 3.6), "e4bd7d")
	draw_part(Vector3(-4, .012, z), Vector3(2.1, .04, 24), "d9b378")
	draw_part(Vector3(-10, -.4, z), Vector3(7, .35, 24), "339dae")
	for i in 110:
		var rz = z + rng.randf_range(-12, 12)
		draw_part(
			Vector3(rng.randf_range(-12.9, -7), -.2, rz),
			Vector3(.08, .03, rng.randf_range(.2, 1.5)),
			["7dd8d6", "50c3c4"][i % 2]
		)
		if i % 2 == 0:
			draw_part(
				Vector3(-6.48, rng.randf_range(-.26, .06), rz), Vector3(.95, .77, 1.2), "879784", 1
			)
	for i in 20:
		draw_part(Vector3(-6 - i * .4, .04, z), Vector3(.38, .18, 2.4), ["b4784e", "c98958"][i % 2])
	for i in [-1, 1]:
		draw_part(Vector3(-10, .58, z + 1.12 * i), Vector3(7.6, .11, .12), WOOD)
		for j in 5:
			draw_part(Vector3(-6.4 - j * 1.8, .25, z + i * 1.12), Vector3(.19, 1, .19), WOOD)
	var boat = Node3D.new()
	add_child(boat)
	boats.append(boat)
	boat.position = Vector3(-10, 0, z - 6)
	piece(boat, Vector3.ZERO, Vector3(1.25, .58, 3.3), WOOD, 1)
	piece(boat, Vector3.UP, Vector3(.07, 2, .07), WOOD)
	piece(boat, Vector3(.35, 1.22, 0), Vector3(.79, 1.25, .06), PALE)
	for i in 4:
		house(.35 + i * 4.7, z - 5.85, THEMES[(t + i) % 5], 2.45 + .24 * (i % 3))
	stall(.2, z - 2.62, THEMES[t])
	stall(4.2, z - 2.62, TEAL)
	var gate = Node3D.new()
	add_child(gate)
	gate.position = Vector3(-10, 0, z - 3)
	dams.append(gate)
	for j in 4:
		piece(gate, Vector3(0, .18 + j * .32, 0), Vector3(7.3, .31, .44), WOOD)
	for j in 5:
		piece(gate, Vector3(-3 + j * 1.5, .77, .22), Vector3(.24, 1.55, .25), "a86c43")
	for j in 8:
		currents.append(
			piece(self, Vector3(-12.7 + j * .79, -.188, z), Vector3(.06, .015, .96), "daf5e9")
		)
	var base = Node3D.new()
	add_child(base)
	mill_walls.append(base)
	var p = Vector3(12, 0, z + 6)
	piece(base, p + Vector3.UP * 2.65, Vector3(3.5, 5.3, 3.5), PALE, 4)
	piece(base, p + Vector3.UP * 6, Vector3(3.6, 2, 3.6), THEMES[t], 3)
	var hub = Node3D.new()
	add_child(hub)
	hub.position = p + Vector3(0, 4, 1.65)
	mills.append(hub)
	for i in 4:
		var blade = Node3D.new()
		hub.add_child(blade)
		blade.rotation.z = i * PI / 2
		piece(blade, Vector3(0, 1.53, 0), Vector3(.12, 3.06, .13), WOOD)
		piece(blade, Vector3(.24, 1.93, 0), Vector3(.5, 2.03, .07), "f9d999")
	piece(hub, Vector3.ZERO, Vector3(.54, .54, .54), WOOD, 1)
	for i in 12:
		draw_part(Vector3(.45 + i * .66, .08, z + 6), Vector3(.62, .16, 5.5), "aa6b39")
	bake()
	for i in 12:
		for j in 14:
			draw_part(
				Vector3(.45 + i * .66, .4, z + 3.5 + .38 * j),
				Vector3(.49, rng.randf_range(.64, 1.02), .42),
				["e4a433", "ffc944", "f7d05d"][rng.randi_range(0, 2)],
				4
			)
	bake()
	wheat.append(get_child(-1))
	for j in 11:
		if j == 5:
			continue
		draw_part(Vector3(-.2 + j * .86, .38, z + 2.65), Vector3(.13, .77, .15), WOOD)
	for j in 2:
		for x in [1.42, 6.76]:
			draw_part(Vector3(x, .26 + j * .33, z + 2.65), Vector3(3.65, .08, .11), "ac693b")
	# Grain bins outside the storehouse
	for x in [11.45, 12.5, 13.55]:
		draw_part(Vector3(x, .45, z - 2.85), Vector3(.91, .9, .91), WOOD, 2)
		draw_part(Vector3(x, .87, z - 2.85), Vector3(.82, .28, .82), "fac462", 1)
		for y in [.23, .72]:
			draw_part(Vector3(x, y, z - 2.85), Vector3(.95, .09, .95), "44423a", 2)
	for i in 130:
		draw_part(
			Vector3(rng.randf_range(-5, 14), .04, z + rng.randf_range(-1.63, 1.63)),
			Vector3(.15, .02, .1) * rng.randf_range(.6, 2.3),
			["ce9f65", "f6d598"][i % 2],
			2
		)
	for i in 95:
		var x = rng.randf_range(-28, 30)
		var dz = rng.randf_range(-12, 12)
		if x < -14 or x > 16 or (x > -2 and abs(dz) > 9):
			tree(x, z + dz, rng.randf_range(.6, 1.7))
	for i in 190:
		var x = rng.randf_range(-3, 16)
		var dz = 2 + rng.randf() * 7
		if x < 0 or x > 8:
			draw_part(
				Vector3(x, .15, z + dz),
				Vector3(.16, .28, .16),
				["ffeb94", "fff3df", "e67a35", "78963c"][i % 4],
				1
			)
	for x in [-2.25, 9.35, 15]:
		tree(x, z - 2.8, 1.13)
	for i in 14:
		draw_part(
			Vector3(-1 + i * .66, 3.55 - .52 * sin(i * .24), z - 1.92),
			Vector3(.44, .69, .14),
			[TEAL, PALE, "da5134"][i % 3],
			3,
			Vector3(PI, 0, 0)
		)
	draw_part(Vector3(3.3, 3.56, z - 1.92), Vector3(9.7, .042, .045), WOOD)
	for i in 2:
		draw_part(Vector3(-1.47 + i * 9.56, 1.85, z - 1.92), Vector3(.09, 3.7, .09), WOOD)
	bake()


func build():
	rng.seed = 443
	draw_part(Vector3(0, -.68, 48), Vector3(350, .4, 350), "75a65d")
	for t in 5:
		village(t)
	# Continue the river past both navigable edges.
	for end in [-30, 126]:
		draw_part(Vector3(-10, -.4, end), Vector3(7, .35, 36), "339dae")
		for i in 155:
			var x = rng.randf_range(-26, 32)
			if x > -6 or x < -14:
				tree(x, end + rng.randf_range(-17.8, 17.8), rng.randf_range(.8, 1.65))
	bake()
	sun = DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-48, -36, 0)
	sun.light_color = Color("fff1dd")
	sun.light_energy = .72
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 94
	var sky = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("c4ebef")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e6ecff")
	env.ambient_light_energy = .43
	sky.environment = env
	add_child(sky)


func actor(i):
	var a = Node3D.new()
	add_child(a)
	var coat = "139988" if i == 99 else COATS[i % COATS.size()]
	var skin = SKINS[i % 5]
	var hair = ["402825", "392625", "623527", "a64721", "222333"][i % 5]
	for side in [-1, 1]:
		var leg = Node3D.new()
		a.add_child(leg)
		leg.position = Vector3(.14 * side, .51, 0)
		piece(leg, Vector3(0, -.21, 0), Vector3(.22, .42, .24), "293641", 2)
		piece(leg, Vector3(0, -.39, .055), Vector3(.245, .2, .35), WOOD, 1)
	for side in [-1, 1]:
		var arm = Node3D.new()
		a.add_child(arm)
		arm.position = Vector3(.32 * side, .95, 0)
		piece(arm, Vector3(0, -.16, 0), Vector3(.22, .4, .22), coat, 2)
		piece(arm, Vector3(0, -.39, .03), Vector3(.22, .23, .22), skin, 1)
	piece(a, Vector3(0, .74, 0), Vector3(.67, .65, .53), coat, 4)
	piece(a, Vector3(0, .59, 0), Vector3(.65, .085, .53), WOOD, 2)
	piece(a, Vector3(0, 1.03, 0), Vector3(.62, .15, .55), PALE, 2)
	piece(a, Vector3(0, 1.36, 0), Vector3(.78, .81, .75), skin, 1)
	piece(a, Vector3(0, 1.62, -.055), Vector3(.85, .49, .82), hair, 1)
	piece(a, Vector3(0, 1.38, -.21), Vector3(.82, .59, .46), hair, 1)
	for s in [-1, 1]:
		piece(a, Vector3(s * .144, 1.38, .335), Vector3(.071, .107, .064), "211f2d", 1)
		piece(a, Vector3(s * .37, 1.33, 0), Vector3(.125, .17, .14), skin, 1)
	if i == 99:
		piece(a, Vector3(0, 1.72, 0), Vector3(1.12, .1, 1.12), "103e4b", 2)
		piece(a, Vector3(0, 1.91, 0), Vector3(.74, .42, .74), "15c3a4", 4)
		piece(a, Vector3(0, 1.82, 0), Vector3(.74, .11, .74), "ffda64", 2)
		piece(a, Vector3(-.26, 2.15, .04), Vector3(.16, .64, .14), "fff5df", 1).rotation.z = .5
	elif i % 3 == 0:
		piece(a, Vector3(0, 1.73, 0), Vector3(1.08, .09, 1.08), "efb759", 2)
		piece(a, Vector3(0, 1.84, 0), Vector3(.68, .28, .68), "d69735", 4)
	elif i % 3 == 1:
		piece(a, Vector3(0, 1.82, -.17), Vector3(.45, .44, .45), hair, 1)
	else:
		piece(a, Vector3(0, 1.61, 0), Vector3(.84, .13, .84), coat, 2)
	return a
