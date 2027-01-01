extends Node3D
const Art = preload("res://art.gd")
const INK = "142d32"
const GOLD = "ffce78"
const MILK = "fff5df"
const SEA = "74e2c4"
const DIM = "bbd3cf"
const SITES = [
	"the ferry", "the cloth market", "the fruit stall", "council square", "the mill road"
]
const MOVES = [
	"Trade",
	"Swindle",
	"Invest",
	"Preach",
	"Collect",
	"Organise",
	"Share",
	"Campaign",
	"Dam",
	"Study",
	"Irrigate",
	"Work"
]
const GOALS = ["Wealth", "Faith", "Equality", "Power", "Discovery"]
const LEGACY_FILE = "user://valley-1.json"
const FILE = "user://valley-2.json"
var art = Art.new()
var courier = preload("res://courier.gd").new()
var equipment = []
var hint
var hovered = -1
var cam = Camera3D.new()
var ui = CanvasLayer.new()
var actors = []
var w = {}
var io
var pid
var selected = 0
var speed = 0
var clock = 0.0
var duration = 5.0
var t = 0.0
var zoom = 27.0
var yaw = .26
var follow = false
var center = Vector3.ZERO
var popup
var body
var caption
var ticker
var person
var status
var phase
var stats
var detail
var follow_btn
var nameplate
var bubble
var reply
var ring
var toast
var expires = 0.0
var pins = [0]
var speeds = []
var ai_on = false
var model = "qwen3:4b"
var request = HTTPRequest.new()
var job = {}
var asked = {}
var shot = false
var demo = false
var smoke = false
var chatbox
var ai_cursor = 0
var restoring = false
var away = 0
var save_enabled = true


# Godot decodes JSON numbers as doubles. All simulation fields use integer units.
func restore_units(value):
	if value is float:
		return int(value)
	if value is Array:
		return value.map(restore_units)
	if value is Dictionary:
		for k in value:
			value[k] = restore_units(value[k])
	return value


func send(cmd, fields = {}):
	if mode == "guest":
		return false
	if cmd == "load":
		fields.world = restore_units(fields.world)
	fields.cmd = cmd
	if not fields.has("id"):
		fields.id = selected
	io.store_line(JSON.stringify(fields))
	io.flush()
	var data = JSON.parse_string(io.get_line())
	if data == null or data.has("error"):
		notice(data.error if data != null else "Engine disconnected")
		return false
	w = data
	return true


func _ready():
	var args = OS.get_cmdline_user_args()
	demo = args.has("--film")
	shot = args.has("--shot") or demo
	smoke = args.has("--smoke")
	var exe = (
		ProjectSettings.globalize_path("res://target/release/haven")
		if OS.has_feature("editor")
		else OS.get_executable_path().get_base_dir().path_join("haven")
	)
	if OS.get_name() == "Windows":
		exe += ".exe"
	add_child(ui)
	var proc = OS.execute_with_pipe(exe, [])
	if proc.is_empty():
		label(
			ui, "Build the Rust engine first with cargo build --release", 28, MILK, Vector2(40, 50)
		)
		return
	io = proc.stdio
	pid = proc.pid
	if not send("read"):
		return
	net_init()
	rules.reset(w)
	var load_path = FILE if FileAccess.file_exists(FILE) else LEGACY_FILE
	if not shot and not smoke and FileAccess.file_exists(load_path):
		var save = JSON.parse_string(FileAccess.get_file_as_string(load_path))
		if save is Dictionary and save.has("world") and send("load", {"world": save.world}):
			selected = clampi(int(save.get("selected", 0)), 0, w.people.size() - 1)
			pins = (
				save
				. get("pins", [0])
				. map(func(x): return int(x))
				. filter(func(i): return i >= 0 and i < w.people.size())
			)
			model = save.get("model", model)
			restoring = true
			rules.reset(w)
			if save.has("commons"):
				rules.data = restore_units(save.commons)
			away = clampi(
				int(
					(
						(
							Time.get_unix_time_from_system()
							- save.get("timestamp", Time.get_unix_time_from_system())
						)
						/ 1200
					)
				),
				0,
				9
			)
		else:
			save_enabled = false
	add_child(art)
	art.build()
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.current = true
	cam.far = 220
	ring = MeshInstance3D.new()
	ring.mesh = TorusMesh.new()
	ring.mesh.inner_radius = .64
	ring.mesh.outer_radius = .72
	ring.mesh.rings = 32
	var m = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(GOLD)
	ring.material_override = m
	add_child(ring)
	make_ui()
	add_child(courier)
	courier.setup(self)
	add_child(request)
	request.timeout = 90
	request.request_completed.connect(received)
	spawn()
	home()
	if not save_enabled:
		notice("Save unreadable. Autosave disabled to protect it.")
	if restoring:
		notice("Welcome back   ·   Choose a speed or take a turn")
	if demo:
		play_demo()
	elif shot or smoke:
		run_checks()


func catch_up():
	close()
	var n = 0
	while n < away and w.crisis == "":
		if not w.meeting:
			advance()
		advance()
		n += 1
	away = 0
	for i in actors.size():
		actors[i].position = destination(i)
	clock = 0
	refresh()
	save_game()
	if w.crisis != "":
		council()
	else:
		history()


func click_check(x, y):
	var motion = InputEventMouseMotion.new()
	motion.position = Vector2(x, y)
	motion.global_position = motion.position
	get_viewport().push_input(motion, true)
	for down in [true, false]:
		var ev = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = Vector2(x, y)
		ev.global_position = ev.position
		ev.pressed = down
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		get_viewport().push_input(ev, true)
		await get_tree().process_frame
	await get_tree().process_frame


func run_checks():
	await get_tree().process_frame
	if OS.get_cmdline_user_args().has("--courier"):
		await check_courier()
		return
	if OS.get_cmdline_user_args().has("--clicks"):
		change_speed(0)
		await get_tree().process_frame
		await click_check(95, 509)
		assert(town_id() == 4)
		await click_check(1211, 360)
		assert(rules.data.gold == 58 and not rules.data.broken[4])
		await click_check(554, 33)
		assert(tab == 2)
		await click_check(1220, 360)
		assert(rules.data.stock[4] == 15)
		await click_check(775, 33)
		assert(tab == 4)
		await click_check(1200, 315)
		assert(rules.data.weather[4] == 2)
		await click_check(120, 321)
		assert(town_id() == 0)
		await get_tree().process_frame
		var pos = cam.unproject_position(actors[0].position + Vector3.UP)
		await click_check(pos.x, pos.y)
		assert(follow and tab == 1)
		print("CLICK TEST PASSED")
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--host-test"):
		host_world()
		close()
		change_speed(0)
		await get_tree().create_timer(15).timeout
		print("HOST RECEIVED ", rules.data.stock[0])
		get_tree().quit(0 if rules.data.stock[0] == 28 else 1)
		return
	if OS.get_cmdline_user_args().has("--join-test"):
		var original = w.seed
		join_world("127.0.0.1")
		await get_tree().create_timer(2).timeout
		assert(guests_ready)
		decree("grain")
		await get_tree().create_timer(2).timeout
		assert(rules.data.stock[0] == 28)
		leave_world()
		assert(w.seed == original and rules.data.stock[0] == 18)
		print("CLIENT RESTORED")
		get_tree().quit()
		return
	if smoke:
		if OS.get_cmdline_user_args().has("--ai"):
			model = "qwen3:0.6b"
			ai_on = true
			speed = 0
			think(0)
			while not job.is_empty():
				await get_tree().process_frame
			print("AI ", w.people[0].ai, " ", w.people[0].reason, " ", w.people[0].queue)
			ai_on = false
		send("create", {"name": "Test", "goal": "Wealth", "bold": true, "vow": "Never stop"})
		spawn()
		choose(20)
		assert(w.people[20].name == "Test")
		for menu in [roster, history, create_person, settings, talk, arrange, profile]:
			menu.call()
			await get_tree().process_frame
			close()
		speed = 0
		for i in 8:
			advance()
		assert(w.crisis != "")
		river("Open")
		for key in ["Levy", "Charter"]:
			for i in 18:
				advance()
			assert(w.crisis != "")
			river(key)
		if not send("load", {"world": JSON.parse_string(JSON.stringify(w))}):
			push_error("Load failed")
			get_tree().quit(1)
			return
		assert(do_action("repair", 4, 16).contains("restored"))
		assert(not rules.data.broken[4])
		var gold = rules.data.gold
		do_action("repair", 4, 16)
		assert(rules.data.gold == gold)
		do_action("dam", 0, 0)
		assert(w.towns[0].dam > 0)
		do_action("open", 0, 0)
		assert(w.towns[0].dam == 0)
		do_action("recruit", 1, 4)
		assert(w.people.size() == 22)
		for j in 5:
			switch_tab(j)
		print("SMOKE PASSED")
		get_tree().quit()
	else:
		change_speed(0)
		clock = 1
		home()
		for i in 7:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/valley.png")
		advance()
		choose(0)
		for i in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/wide.png")
		get_tree().quit()


func save_game():
	if mode == "guest" or smoke or shot or w.is_empty() or not save_enabled:
		return false
	var f = FileAccess.open(world_file() + ".tmp", FileAccess.WRITE)
	if not f:
		return false
	f.store_string(
		JSON.stringify(
			{
				"timestamp": Time.get_unix_time_from_system(),
				"world": w,
				"commons": rules.data,
				"selected": selected,
				"pins": pins,
				"model": model
			}
		)
	)
	f.close()
	if (
		DirAccess.rename_absolute(
			ProjectSettings.globalize_path(world_file() + ".tmp"),
			ProjectSettings.globalize_path(world_file())
		)
		!= OK
	):
		notice("Could not save your valley")
		return false
	return true


func _exit_tree():
	save_game()
	if io:
		io.store_line("quit")


# Partners share the location booked by the simulation. Approach from
# separate lanes, then work, exchange goods or debate face to face.
const STOPS = [
	Vector2(-5.04, -.65),
	Vector2(.18, -.93),
	Vector2(4.38, -.94),
	Vector2(7.6, 1.66),
	Vector2(9.18, 1.43)
]


func destination(i):
	var c = w.people[i]
	var p = STOPS[int(c.site)]
	return Vector3(p.x + c.side * .87, .06, c.town * 24 + p.y + c.side * .23)


func spawn():
	while actors.size() < w.people.size():
		var i = actors.size()
		var a = art.actor(i)
		var c = w.people[i]
		actors.append(a)
		a.position = destination(i)
		if not w.meeting:
			var start = [
				Vector2(-4, 3.4),
				Vector2(.25, -1.25),
				Vector2(6.9, -1.1),
				Vector2(8.6, 1.74),
				Vector2(4, 2.16),
				Vector2(9, .18)
			][i % 6]
			a.position = Vector3(start.x, .06, 24 * c.town + start.y)
		a.rotation.y = -c.side * 1.38 if w.meeting else .3
		var hand = a.get_child(3)
		var tool = Node3D.new()
		hand.add_child(tool)
		art.piece(tool, Vector3(0, -.4, .18), Vector3(.06, .08, 1.07), "874223")
		art.piece(tool, Vector3(0, -.4, .69), Vector3(.41, .1, .32), "728795", 4)
		var book = art.piece(hand, Vector3(0, -.53, .05), Vector3(.4, .32, .12), "fff4cc")
		var coin = art.piece(hand, Vector3(0, -.55, .06), Vector3(.27, .11, .27), GOLD, 2)
		equipment.append([tool, book, coin])


func errand(c):
	var place = Vector2(7.9, -1.29)
	match c.action:
		"Work":
			place = Vector2(2.65, 2.14)
		"Dam", "Irrigate":
			place = Vector2(-4.81, 2.34)
		"Study", "Preach":
			place = Vector2(6.72, -3.55)
		"Trade", "Swindle", "Invest":
			place = Vector2(4.46, -1.16)
		"Share", "Collect":
			place = Vector2(12.7, -1.38)
		"Campaign", "Organise":
			place = Vector2(-3.86, -3.45)
	return Vector3(place.x + .44 * c.side, .06, 24 * c.town + place.y)


func resident_step(i, dt, delta):
	var a = actors[i]
	var c = w.people[i]
	var dest = destination(i)

	var delay = fmod(i * .447 + w.round * .27, .84)
	var stride = 3.81 + fmod(i * .314, .82)
	var swing = 0.
	var preparing = false
	if not w.meeting:
		var stop = errand(c)
		var spare = duration - clock - (stop.distance_to(dest) + .75) / stride
		if spare > .15 and clock < 3.15 and a.position.distance_to(stop) < (spare - .12) * stride:
			dest = stop
			preparing = true
	var diff = dest - a.position
	var walking = diff.length() > .025
	var working = not walking and (w.meeting or preparing)
	var phase = (clock - delay) * stride * 2.67
	var motion = sin(clock * 4.1 + i * 1.86)
	var digging = c.action in ["Work", "Dam", "Irrigate"]
	var preaching = c.action in ["Study", "Preach"]
	var trading = c.action in ["Trade", "Swindle", "Share", "Collect", "Invest"]
	var tools = equipment[i]
	tools[0].visible = digging
	tools[1].visible = preaching
	tools[2].visible = working and trading and clock > 1.25 and clock < 3.55
	if walking and (clock >= delay or w.meeting):
		var target = dest
		if absf(a.position.z - 24 * c.town) > 2.1 and absf(diff.x) > 1.1:
			target = Vector3(
				a.position.x, .06, 24 * c.town + sign(a.position.z - 24 * c.town) * 1.52
			)
		elif absf(diff.x) > 2.1 and absf(a.position.z - 24 * c.town) < 2.1:
			target = Vector3(dest.x, .06, c.town * 24 + c.side * .53 + sin(i + clock) * .21)
		var direction = target - a.position
		a.position = a.position.move_toward(target, dt * stride)
		a.rotation.y = lerp_angle(
			a.rotation.y, atan2(direction.x, direction.z), minf(1., delta * 11)
		)
		swing = sin(phase) * .61
	elif not walking:
		var facing = 0. if digging else (-c.side * 1.31 if c.peer != i else .15)
		if preparing and not digging:
			facing = PI
		elif int(c.site) == 0 and digging:
			facing = -1.55
		a.rotation.y = lerp_angle(a.rotation.y, facing, minf(1., delta * 8))
	a.get_child(0).rotation.x = swing
	a.get_child(1).rotation.x = -swing
	a.get_child(2).rotation.x = -swing
	a.get_child(3).rotation.x = swing
	a.rotation.x = 0
	if working:
		if digging:
			a.rotation.x = .21 + .22 * motion
			a.get_child(3).rotation.x = -.82 + .83 * motion
		elif preaching:
			a.get_child(3).rotation.x = -1.42
			a.get_child(2).rotation.x = -1.61 + .64 * motion
		elif trading:
			a.get_child(3).rotation.x = -.31 - 1.14 * clampf(1.7 - absf(clock - 2.4), 0, 1)
		else:
			a.get_child(2).rotation.x = -.93 + .58 * motion
			a.get_child(3).rotation.x = -1.31 - .57 * motion
	a.scale.y = 1 + sin(t * 3 + i) * .012


func advance():
	if w.crisis != "" and int(w.round) % 9 == 5 and w.meeting:
		if mode == "private":
			change_speed(0)
			council()
			return
		send("river", {"choice": "Pass"})
		rules.record("Council", w.answer, -1)
	var before = w
	var prev = w.round
	var old = w.people[selected]
	if not send("step"):
		speed = 0
		return
	rules.track(w, before, selected)
	if w.meeting or int(w.round) % 3 == 0:
		rules.flow(w)
		send("load", {"world": w})
	sync_world()
	clock = 0
	duration = 4.8 if w.meeting else 6.0
	if w.meeting:
		think_next()
	else:
		if int(w.round) % 3 == 0:
			save_game()
			if w.crisis != "" and mode == "private":
				notice("New petition   ·   Open Council to respond")
		if old.gen != w.people[selected].gen:
			notice(old.name + " has died. Following their heir.")
		if w.round != prev:
			think_next()
	refresh()


func _process(delta):
	if actors.is_empty():
		return
	t += delta
	art.sun.light_color = art.sun.light_color.lerp(
		Color(["fff6e7", "fffdf7", "ffad77"][int(w.round) % 3]), delta * 3
	)
	var dt = min(delta, .1) * speed if not is_instance_valid(popup) or mode != "private" else 0.0
	if dt > 0:
		clock += dt
		if clock >= duration:
			if mode == "guest":
				clock = duration
			else:
				advance()
	for i in actors.size():
		resident_step(i, dt, delta)
	courier.tick(minf(delta, .1))
	for j in 5:
		if not rules.data.broken[j]:
			art.mills[j].rotation.z += .51 * dt
			if courier.working and courier.job == "mill" and courier.town == j:
				art.mills[j].rotation.z += delta * 3.0
	for boat in art.boats:
		boat.rotation.z = .08 * sin(t * 1.7)
	var p = actors[selected].position
	ring.visible = tab == 1
	ring.position = p + Vector3.UP * .052
	var axis = Vector3(sin(yaw), 0, cos(yaw))
	if follow:
		center = center.lerp(p, 1 - exp(-delta * 7))
	var look = center + Vector3.UP * (-.35 if follow else -1.85)
	look -= Vector3(axis.z, 0, -axis.x) * zoom * -.028
	cam.position = look + axis * 40 + Vector3.UP * 29
	cam.look_at(look)
	cam.size = zoom
	for j in art.mills.size():
		var screen_gap = cam.unproject_position(art.mills[j].position).distance_to(
			cam.unproject_position(p)
		)
		var hide = follow and screen_gap < 3650 / zoom and (art.mills[j].position - p).dot(axis) > 0
		art.mills[j].visible = not hide
		art.mill_walls[j].visible = not hide
	for k in art.currents.size():
		art.currents[k].position.z = int(k / 8) * 24 + fmod(t * 1.35 + k * 3.33, 24) - 12
	var screen = cam.unproject_position(p + Vector3.UP * 2.17)
	nameplate.position = screen - Vector2(nameplate.size.x / 2, 41)
	bubble.position = screen - Vector2(bubble.size.x / 2, 104)
	nameplate.visible = follow
	bubble.visible = follow and w.meeting and w.people[selected].line != ""
	var other = int(w.people[selected].peer)
	reply.visible = bubble.visible and other != selected and clock > 2.0
	if reply.visible:
		bubble.visible = false
		reply.position = (
			cam.unproject_position(actors[other].position + Vector3.UP * 2.2)
			- Vector2(reply.size.x / 2, 104)
		)
	courier.overlay()
	var cursor = get_viewport().get_mouse_position()
	hovered = (
		resident_at(cursor)
		if (
			not is_instance_valid(popup)
			and Rect2(262, 140, 862, 440).has_point(cursor)
			and get_viewport().gui_get_hovered_control() == null
		)
		else -1
	)
	hint.visible = hovered >= 0 and not dragging
	if hint.visible:
		var citizen = w.people[hovered]
		hint.text = citizen.name + "   ·   " + citizen.action + "   /   Follow"
		hint.reset_size()
		hint.position = Vector2(
			clampf(cursor.x - hint.size.x * .5, 265, 1126 - hint.size.x), maxf(cursor.y - 84, 139)
		)
	toast.visible = t < expires


func resident_at(pos):
	var best = INF
	var idx = -1
	for i in actors.size():
		var d = pos.distance_to(cam.unproject_position(actors[i].position + Vector3.UP))
		if d < best and d < maxf(23., 910 / zoom):
			idx = i
			best = d
	return idx


func _input(e):
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		map_release = dragging
		dragging = false
	elif e is InputEventMouseButton and e.pressed:
		map_release = false


func _unhandled_input(e):
	if actors.is_empty():
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			close()
			return
		if is_instance_valid(popup):
			return
		match e.keycode:
			KEY_SPACE:
				change_speed(1 if speed == 0 else 0)
			KEY_TAB:
				choose((selected + 1) % actors.size())
			KEY_F:
				toggle_follow()
			KEY_Q:
				yaw -= .3
			KEY_E:
				yaw += .3
			KEY_R:
				courier.interact()
			KEY_T:
				public_talk()
	if is_instance_valid(popup):
		return
	if e is InputEventMagnifyGesture:
		zoom = clamp(zoom / e.factor, 5.0, 32.0)
	if e is InputEventPanGesture:
		zoom = clamp(zoom + e.delta.y * .55, 5.0, 32.0)
	if e is InputEventMouseMotion:
		if e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw -= e.relative.x * .008
		if dragging or e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			moved += e.relative.length()
			if moved < 4:
				return
			if follow:
				follow = false
				refresh()
			center -= cam.global_basis.x * e.relative.x * zoom / 900
			center += Vector3(sin(yaw), 0, cos(yaw)) * -e.relative.y * zoom / 540
			center.x = clamp(center.x, -10, 17)
			center.z = clamp(center.z, -9, 105)
			nameplate.visible = false
	if e is InputEventMouseButton:
		if not Rect2(260, 75, 870, 566).has_point(e.position):
			return
		if e.button_index == MOUSE_BUTTON_LEFT:
			if not e.pressed and not map_release:
				return
			dragging = e.pressed
			if e.pressed:
				moved = 0
				return
			if moved > 4:
				return
		elif not e.pressed:
			return
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				zoom = max(5., zoom - 1.5)
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom = min(32., zoom + 1.5)
			MOUSE_BUTTON_LEFT:
				var idx = resident_at(e.position)
				if idx >= 0:
					choose(idx)
				else:
					location_at(e.position)


func box(color, r = 15):
	var b = StyleBoxFlat.new()
	b.bg_color = Color(color)
	b.set_corner_radius_all(r)
	b.set_content_margin_all(0)
	return b


func panel(parent, pos, size, color = INK):
	var p = Panel.new()
	parent.add_child(p)
	p.position = pos
	p.size = size
	var bg = box(color)
	bg.shadow_color = Color("111b2633")
	bg.shadow_size = 8
	bg.shadow_offset = Vector2(0, 5)
	p.add_theme_stylebox_override("panel", bg)
	return p


func label(parent, txt, font_size, color, pos, width = 0):
	var l = Label.new()
	parent.add_child(l)
	l.text = txt
	l.position = pos
	l.add_theme_color_override("font_color", Color(color))
	l.add_theme_font_size_override("font_size", font_size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0:
		l.size.x = width
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func btn(parent, txt, pos, width, cb, highlight = false):
	var b = Button.new()
	parent.add_child(b)
	b.text = txt
	b.position = pos
	b.custom_minimum_size = Vector2(width, 43)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_stylebox_override("normal", box(GOLD if highlight else "28484a", 10))
	b.add_theme_stylebox_override("hover", box("ffe1a3" if highlight else "396664", 10))
	b.add_theme_stylebox_override("pressed", box(SEA, 10))
	b.add_theme_color_override("font_color", Color(INK if highlight else MILK))
	b.add_theme_color_override("font_hover_color", Color(INK if highlight else MILK))
	b.add_theme_color_override("font_pressed_color", Color(INK))
	b.pressed.connect(
		func():
			get_viewport().set_input_as_handled()
			cb.call()
	)
	return b


func tag(color, fg, sz):
	var l = label(ui, "", sz, fg, Vector2.ZERO)
	var bg = box(color, 13)
	bg.content_margin_left = 16
	bg.content_margin_right = 16
	bg.content_margin_top = 7
	bg.content_margin_bottom = 7
	l.add_theme_stylebox_override("normal", bg)
	return l


const Rules = preload("res://commons.gd")
const NIGHT = "0f2127"
const PANEL = "183139"
const SOFT = "29464a"
const ALERT = "ff9478"
const TABS = ["Valley", "People", "Economy", "Council", "Powers"]
var rules = Rules.new()
var tab = 0
var left
var right
var lower
var tabs = []

var wrapper
var room_btn

var mill_marks = []
var plots = []
var rain_fx = []
var dragging = false
var map_release = false
var moved = 0.0

var stage
var stage_help
var pending_btn
var sub_tabs = 0


func block(parent, x, y, width, height, color = PANEL, r = 0):
	var c = Panel.new()
	parent.add_child(c)
	c.position = Vector2(x, y)
	c.size = Vector2(width, height)
	c.add_theme_stylebox_override("panel", box(color, r))
	return c


func txt(parent, s, x, y, size = 16, colour = MILK, width = 0):
	var l = label(parent, s, size, colour, Vector2(x, y))
	if width:
		l.clip_text = true
		l.size.x = width
	return l


func press(parent, s, x, y, width, height, cb, accent = false):
	var b = btn(parent, s, Vector2(x, y), width, cb, accent)
	b.custom_minimum_size = Vector2(width, height)
	b.size = b.custom_minimum_size
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", box(GOLD if accent else SOFT, 7))
	b.clip_text = true
	return b


func active(b, on):
	b.add_theme_stylebox_override("normal", box(SEA if on else SOFT, 7))
	b.add_theme_color_override("font_color", Color(INK if on else MILK))


func blank(container):
	for a in container.get_children():
		container.remove_child(a)
		a.queue_free()


func make_ui():
	wrapper = block(ui, 0, 0, 1440, 75, NIGHT)
	var logo = TextureRect.new()
	wrapper.add_child(logo)
	logo.texture = load("res://icon.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.position = Vector2(16, 11)
	logo.size = Vector2(52, 52)
	txt(wrapper, "NEW HAVEN", 80, 12, 22, MILK)
	txt(wrapper, "T H E   R I V E R   T O W N S", 81, 43, 11, GOLD)
	for j in TABS.size():
		tabs.append(press(wrapper, TABS[j], 272 + j * 114, 17, 106, 41, switch_tab.bind(j)))
	room_btn = press(wrapper, "Private world   ▾", 862, 17, 160, 41, worlds)
	press(wrapper, "+ Arrival", 1032, 17, 106, 41, arrival, true)
	press(wrapper, "Stories", 1148, 17, 95, 41, history)
	press(wrapper, "Settings  /  Help", 1253, 17, 169, 41, settings)
	left = block(ui, 0, 75, 260, 566)
	right = block(ui, 1130, 75, 310, 566)
	lower = block(ui, 0, 641, 1440, 259, NIGHT)
	var top = block(ui, 274, 89, 314, 47, "112a30f2", 10)
	caption = txt(top, "", 14, 11, 17, MILK)
	var tools = block(ui, 905, 89, 211, 48, "112a30f2", 10)
	press(tools, "−", 6, 6, 39, 36, resize.bind(3))
	press(tools, "+", 50, 6, 39, 36, resize.bind(-3))
	press(tools, "↻", 94, 6, 40, 36, turn)
	press(tools, "Home", 139, 6, 66, 36, home)
	stage = block(ui, 274, 586, 842, 42, "10252bf0", 9)
	stage_help = txt(stage, "", 13, 10, 15, MILK, 640)
	press(stage, "←", 663, 4, 43, 34, move_town.bind(-1))
	press(stage, "→", 712, 4, 43, 34, move_town.bind(1))
	press(stage, "Reset", 761, 4, 75, 34, home)
	var timebar = block(ui, 0, 843, 1440, 57, "203a41")
	for j in 4:
		speeds.append(
			press(
				timebar,
				["Pause", "1×", "3×", "9×"][j],
				17 + j * 78,
				9,
				72,
				39,
				change_speed.bind([0, 1, 3, 9][j])
			)
		)
	press(timebar, "Next turn", 333, 9, 109, 39, next_turn)
	ticker = txt(timebar, "", 474, 17, 16, MILK, 705)
	pending_btn = press(timebar, "Council", 1198, 9, 224, 39, petition, true)
	hint = tag(INK, MILK, 14)
	hint.visible = false
	nameplate = tag(INK, GOLD, 15)
	bubble = tag(MILK, INK, 17)
	reply = tag(MILK, INK, 17)
	toast = tag(INK, MILK, 16)
	for j in 5:
		var marker = art.piece(art, Vector3(12, 3, j * 24 + 1.93), Vector3(1.8, .25, .25), ALERT)
		marker.rotation.z = .65
		mill_marks.append(marker)
		var beds = []
		for k in 2:
			var bed = Node3D.new()
			art.add_child(bed)
			beds.append(bed)
			bed.position = Vector3(9.1 + k * 1.22, 0, j * 24 + 5.4)
			art.piece(bed, Vector3.ZERO, Vector3(1.2, .22, 4.4), "8b5735")
			for row in 8:
				art.piece(
					bed, Vector3(0, .42, -1.85 + row * .53), Vector3(.93, .82, .44), "ffd548", 4
				)
		plots.append(beds)
		var rain = GPUParticles3D.new()
		art.add_child(rain)
		rain.position = Vector3(3, 9, j * 24)
		rain.amount = 460
		rain.lifetime = 1.5
		var pm = ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(13, 1, 9)
		pm.gravity = Vector3(-2, -18, 0)
		rain.process_material = pm
		var drop = BoxMesh.new()
		drop.size = Vector3(.028, .43, .028)
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color("9fdbea")
		drop.material = mat
		rain.draw_pass_1 = drop
		rain.visibility_aabb = AABB(Vector3(-17, -16, -11), Vector3(33, 19, 22))
		rain.emitting = false
		rain_fx.append(rain)
	change_speed(speed)


func move_town(direction):
	select_town((town_id() + 5 + direction) % 5)


func town_id():
	return int(w.people[selected].town)


func home():
	follow = false
	zoom = 27
	yaw = .26
	center = Vector3(4, 0, town_id() * 24)
	refresh()


func turn():
	yaw += PI / 4


func switch_tab(j):
	tab = j
	if tab != 1 and follow:
		home()
	else:
		refresh()


func arrival():
	if mode == "guest":
		notice("Choose Invite settlers in Economy to add a resident")
	else:
		create_person()


func next_turn():
	if mode == "guest":
		return notice("The host controls time")
	change_speed(0)
	advance()
	for i in actors.size():
		actors[i].position = destination(i)
	sync_world()


func petition():
	if w.crisis != "":
		council()
	else:
		switch_tab(3)


func statline(parent, s, value, y, colour = MILK):
	txt(parent, s, 20, y, 16, DIM)
	var l = txt(
		parent,
		str(int(value)) if value is float else str(value),
		126,
		y,
		17,
		colour,
		112 if parent == left else 160
	)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func sidebar():
	blank(left)
	var d = rules.data
	txt(left, "VALLEY OVERVIEW", 19, 16, 14, SEA)
	statline(left, "Population", w.people.size(), 48)
	statline(left, "Treasury", "%d gold" % d.gold, 80, GOLD)
	statline(left, "Grain", "%d sacks" % d.stock.reduce(func(a, b): return a + b), 112)
	statline(left, "Grace", "%d / 6" % w.grace, 144, SEA)
	block(left, 18, 181, 225, 1, SOFT)
	txt(left, "UPSTREAM", 19, 198, 13, DIM)
	txt(left, "GRAIN    WATER", 126, 198, 13, DIM)
	for i in 5:
		var y = 225 + 48 * i
		var b = press(left, "", 12, y, 236, 41, select_town.bind(i))
		b.add_theme_stylebox_override("normal", box("365956" if i == town_id() else "203d44", 7))
		var col = ALERT if d.broken[i] or d.stock[i] < 6 else SEA
		txt(b, "●", 10, 9, 14, col)
		txt(b, w.towns[i].name, 29, 8, 16, MILK)
		txt(b, str(d.stock[i]), 125, 9, 15, GOLD)
		txt(b, "%d/12" % w.towns[i].water, 180, 9, 15, "99d6ed")
		if i == town_id():
			block(b, 0, 5, 3, 31, SEA, 1).mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt(left, "DOWNSTREAM", 19, 468, 13, DIM)
	press(left, "All residents", 15, 505, 230, 42, roster)


func command(parent, key, x, y, width = 270):
	var spec = Rules.ACTIONS[key]
	var reason = rules.blocked(w, town_id(), key)
	var b = press(parent, "", x, y, width, 40, decree.bind(key))
	b.tooltip_text = spec[2] + ("   ·   " + reason if reason != "" else "")
	txt(b, spec[0], 12, 9, 15, MILK if reason == "" else DIM, width - 100)
	var l = txt(b, spec[1], width - 96, 10, 14, GOLD if reason == "" else DIM, 84)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if reason != "":
		b.add_theme_stylebox_override("normal", box("20383e", 7))


func overview():
	blank(right)
	var i = town_id()
	var town = w.towns[i]
	var d = rules.data
	var c = w.people[selected]
	var locals = rules.ids(w, i)
	var net = rules.yield_at(w, i)
	txt(right, TABS[tab].to_upper() + "   /   " + town.name.to_upper(), 20, 16, 14, SEA)
	if tab == 0:
		txt(right, town.name + " village", 18, 41, 27, MILK, 272)
		statline(right, "Residents", locals.size(), 95)
		statline(
			right,
			"Mill",
			"Broken" if d.broken[i] else "Running",
			125,
			ALERT if d.broken[i] else SEA
		)
		statline(right, "Harvest", "%+d / dawn" % net, 155, ALERT if net < 0 else SEA)
		statline(right, "Water", "%d / 12" % town.water, 185)
		block(right, 20, 221, 270, 1, SOFT)
		txt(right, "VILLAGE ACTIONS", 20, 239, 13, GOLD)
		var keys = [
			"repair" if d.broken[i] else "field", "grain", "send" if i < 4 else "canal", "festival"
		]
		for k in keys.size():
			command(right, keys[k], 20, 267 + 46 * k)
		press(right, "View residents", 20, 464, 270, 38, switch_tab.bind(1))
		press(right, "More interventions", 20, 509, 270, 38, switch_tab.bind(4), true)
	elif tab == 1:
		txt(right, c.name, 18, 43, 26, MILK, 271)
		txt(right, "%d yrs   ·   %s   ·   %d coins" % [c.age, c.goal, c.money], 20, 86, 16, GOLD)
		txt(right, c.action + "   /   " + c.source, 20, 125, 17, SEA, 269)
		var l = label(right, c.result if w.meeting else c.reason, 16, DIM, Vector2(20, 155), 266)
		l.max_lines_visible = 4
		press(
			right,
			"Stop following" if follow else "Follow " + c.name,
			19,
			260,
			272,
			39,
			toggle_follow,
			true
		)
		press(right, "Gift 20" if mode == "guest" else "Talk", 19, 306, 132, 38, public_talk)
		press(right, "Profile", 159, 306, 132, 38, profile)
		txt(right, "NEIGHBOURS", 20, 364, 13, GOLD)
		var y = 390
		for j in locals:
			if selected == j:
				continue
			press(
				right,
				w.people[j].name + "   ·   " + w.people[j].action,
				19,
				y,
				272,
				30,
				choose.bind(j)
			)
			y += 33
	elif tab == 2:
		txt(right, "Trade & supplies", 18, 42, 25)
		statline(right, "Grain", "%d / 60" % d.stock[i], 90, GOLD)
		statline(right, "Harvest", "%+d / dawn" % net, 121)
		statline(right, "Stalls", locals.reduce(func(a, j): return a + w.people[j].shops, 0), 152)
		statline(right, "Levy", "%d per citizen" % d.levy, 183)
		var keys = ["tax", "grain", "send", "field", "repair", "relief", "recruit"]
		for k in keys.size():
			command(right, keys[k], 20, 221 + 47 * k)
	elif tab == 3:
		txt(right, "Council chamber", 18, 42, 25)
		statline(right, "Leader", w.people[town.leader].name, 92)
		statline(right, "Dividend", "On" if town.dividend else "Off", 123)
		statline(right, "Dams", town.dam, 154)
		statline(right, "Canals", town.canals, 185)
		var keys = ["elect", "dam", "open", "canal", "festival"]
		for k in keys.size():
			command(right, keys[k], 20, 229 + 46 * k)
		if w.crisis != "":
			press(right, "Read petition", 20, 493, 270, 42, council, true)
		else:
			txt(right, "No petition pending", 20, 500, 16, DIM)
	else:
		txt(right, "Divine powers", 18, 42, 26)
		statline(right, "Grace", "%d / 6" % w.grace, 90, GOLD)
		var l = label(
			right,
			"Rain and drought affect every town downstream. One grace returns at dawn.",
			16,
			DIM,
			Vector2(20, 125),
			268
		)
		l.max_lines_visible = 4
		var keys = ["rain", "drought", "flood", "bless", "strike", "elect"]
		for k in keys.size():
			command(right, keys[k], 20, 222 + 46 * k)
		press(right, "Select a citizen to help", 20, 505, 270, 40, switch_tab.bind(1))


func bottom():
	blank(lower)
	var d = rules.data
	var season = block(lower, 15, 13, 325, 175, PANEL, 12)
	txt(season, "SEASON %d    /    THE GRANARIES" % d.season, 16, 14, 13, GOLD)
	txt(season, "Feed the five towns", 16, 40, 22)
	txt(season, "%d of 6 dawns fed   ·   +36 gold" % d.score, 16, 76, 16, DIM)
	for k in 6:
		block(
			season,
			16 + k * 49,
			108,
			43,
			6,
			SEA if k < d.score else (ALERT if k < d.day - d.base else SOFT),
			3
		)
	var needy = 0
	for i in 5:
		if d.stock[i] < d.stock[needy]:
			needy = i
	press(
		season,
		"Lowest grain   /   " + w.towns[needy].name + "  →",
		15,
		127,
		294,
		36,
		select_town.bind(needy)
	)
	txt(lower, "LIVE EVENTS", 366, 18, 14, SEA)
	for k in 3:
		var b = press(
			lower,
			["All", "Citizens", "Council"][k],
			526 + 99 * k,
			11,
			93,
			30,
			filter_events.bind(k)
		)
		active(b, sub_tabs == k)
	press(lower, "Full chronicle   →", 1235, 11, 185, 30, chronicle)
	var row = 0
	for event in d.feed:
		if sub_tabs == 1 and event.kind != "Citizen":
			continue
		if sub_tabs == 2 and event.kind == "Citizen":
			continue
		var y = 48 + 35 * row
		var b = press(lower, "", 358, y, 1064, 32, visit.bind(event))
		b.add_theme_stylebox_override("normal", box("1b343b" if row % 2 == 0 else "142b32", 5))
		txt(b, "Day %d" % event.day, 10, 5, 15, DIM)
		txt(b, event.kind, 95, 5, 15, ALERT if event.kind == "Crisis" else GOLD)
		txt(b, event.text, 192, 5, 15, MILK, 835)
		txt(b, "›", 1041, 2, 19, SEA)
		row += 1
		if row == 4:
			break
	if row == 0:
		txt(lower, "Citizen reports will appear after the first encounter.", 371, 70, 16, DIM)


func filter_events(k):
	sub_tabs = k
	bottom()


func chronicle():
	window("Valley chronicle", "Most recent events")
	for event in rules.data.feed:
		para("Day %d    /    %s" % [event.day, event.kind], GOLD, 15)
		para(event.text)
		if event.town >= 0:
			option("Go to " + w.towns[event.town].name, visit.bind(event))


func visit(event):
	if event.person >= 0:
		choose(int(event.person))
	elif event.town >= 0:
		select_town(int(event.town))
	else:
		close()
		switch_tab(3)


func refresh():
	if not is_instance_valid(left):
		return
	var c = w.people[selected]
	for j in 5:
		art.dams[j].visible = w.towns[j].dam > 0
		art.dams[j].scale.y = max(.1, w.towns[j].dam * .33)
		mill_marks[j].visible = rules.data.broken[j]
		for k in 2:
			plots[j][k].visible = rules.data.fields[j] > k
		rain_fx[j].emitting = rules.data.weather[j] > 0
	for j in tabs.size():
		active(tabs[j], tab == j)
	caption.text = (
		"%s   /   Day %d   ·   %s"
		% [
			w.towns[c.town].name,
			1 + int(w.round / 3),
			["Morning", "Noon", "Dusk"][int(w.round) % 3]
		]
	)
	ticker.text = (
		"%s    ·    %s    ·    %s"
		% [
			"Paused" if speed == 0 else "Running at %d×" % speed,
			"Local AI" if ai_on else "Instinct",
			(
				rules.data.last
				if rules.data.last
				else (
					"Click an event or select 1× to begin"
					if speed == 0
					else "Click an event to investigate"
				)
			)
		]
	)
	pending_btn.text = "Petition waiting   →" if w.crisis != "" else "Council chamber"
	active(pending_btn, w.crisis != "")
	room_btn.text = (
		"Private world   ▾"
		if mode == "private"
		else ("Hosting" if mode == "host" else "Shared") + "  ·  %d   ▾" % connected
	)
	stage_help.text = (
		"Following " + c.name + "   ·   " + c.action + "   /   " + SITES[c.site]
		if follow
		else "Drag to explore   ·   Select a resident, mill, field, stall or river"
	)
	nameplate.text = "◆  " + c.name
	nameplate.reset_size()
	bubble.text = c.line
	bubble.reset_size()
	reply.text = w.people[c.peer].name + "   ·   " + c.reply
	reply.reset_size()
	courier.update()
	sidebar()
	overview()
	bottom()


const PUBLIC_FILE = "user://shared-valley.json"
const PORT = 23758
var mode = "private"
var connected = 1
var private_state = {}
var last_request = {}
var joining = false
var guests_ready = false


func world_file():
	return PUBLIC_FILE if mode == "host" else FILE


func public_talk():
	if mode != "guest":
		talk()
	else:
		decree("gift")


func decree(key):
	if mode == "guest":
		request_action.rpc_id(1, key, town_id(), selected)
		return
	var feedback = do_action(key, town_id(), selected)
	notice(feedback)


func do_action(key, i, who):
	var problem = rules.blocked(w, i, key)
	if problem != "":
		return problem
	if key == "recruit":
		var pool = [
			"Agatha",
			"Heloise",
			"Oswin",
			"Imbert",
			"Crispin",
			"Edda",
			"Gerard",
			"Ansel",
			"Marcel",
			"Petra",
			"Tobias",
			"Berta",
			"Mathis",
			"Ursula",
			"Eustace",
			"Gilbert",
			"Otis",
			"Ottilie",
			"Amabel",
			"Ida",
			"Alaric",
			"Sabina",
			"Gunther",
			"Ada",
			"Isolde",
			"Gisela",
			"Marceline",
			"Gertrude",
			"Ralf",
			"Flora",
			"Jasper"
		]
		var taken = w.people.map(func(p): return p.name)
		var free = pool.filter(func(n): return not taken.has(n))
		if not send(
			"create",
			{
				"id": 4 * i,
				"name": free[0],
				"goal": GOALS[int(w.round + w.people.size()) % 5],
				"vow": "Make a home in the valley."
			}
		):
			return "No vacant homes"
		spawn()
	var updated = w.duplicate(true)
	var old = rules.data.duplicate(true)
	var msg = rules.apply(updated, i, key, who)
	if not send("load", {"world": updated}):
		rules.data = old
		return "Action cancelled"
	refresh()
	sync_world()
	if mode == "private":
		save_game()
	return msg


func worlds():
	window("Choose your world", "New Haven   /   multiplayer")
	if mode == "private" and not joining:
		para("Private world", GOLD, 21)
		para("This valley is yours. Your private save stays separate when you host or join.", DIM)
		para("Public world   /   player hosted", GOLD, 21)
		para(
			"Host a second valley for up to seven guests on a trusted network. Anyone who can reach this host can join, inspect its residents and spend shared resources. The world runs while the host plays.",
			DIM,
			16
		)
		option("Host public world", host_world, true)
		var addr = field("Host IP address")
		option("Join public world", func(): join_world(addr.text.strip_edges()))
		para(
			"Use a reachable host IP. This build has no central matchmaking service. Shared sessions use UDP port 23758.",
			DIM,
			15
		)
	else:
		para(
			"Connecting…" if joining else "Shared river towns   ·   %d connected" % connected,
			GOLD,
			20
		)
		if mode == "host":
			var ips = Array(IP.get_local_addresses()).filter(
				func(v):
					return (
						v.is_valid_ip_address()
						and not v.contains(":")
						and not v.begins_with("127.")
					)
			)
			para("Host address   " + ", ".join(ips))
			para(
				"Closing the session disconnects your guests and saves this shared valley locally."
			)
		else:
			para(
				"Guests can follow anyone and use the economy, council and powers controls. The host handles time, conversations and petitions."
			)
		option("Return to private world", leave_world, true)


func cache_private():
	if not save_enabled and not smoke:
		return false
	if not smoke and not save_game():
		return false
	private_state = {
		"world": w.duplicate(true),
		"rules": rules.data.duplicate(true),
		"selected": selected,
		"pins": pins.duplicate(),
		"speed": speed,
		"ai": ai_on,
		"clock": clock
	}
	request.cancel_request()
	job = {}
	ai_on = false
	asked = {}
	return true


func rebuild():
	for a in actors:
		a.queue_free()
	actors = []
	equipment.clear()
	courier.town = -1
	spawn()
	clock = 0
	tab = 0
	close()
	home()


func net_init():
	multiplayer.peer_connected.connect(peer_in)
	multiplayer.peer_disconnected.connect(peer_out)
	multiplayer.connection_failed.connect(disconnected)
	multiplayer.server_disconnected.connect(disconnected)


func host_world():
	close()
	var net = ENetMultiplayerPeer.new()
	if net.create_server(PORT, 7) != OK:
		notice("Unable to host. Check UDP port 23758.")
		return
	if not cache_private():
		net.close()
		notice("Private save unavailable. Hosting cancelled.")
		return
	if not smoke and FileAccess.file_exists(PUBLIC_FILE):
		var loaded = JSON.parse_string(FileAccess.get_file_as_string(PUBLIC_FILE))
		if (
			not loaded is Dictionary
			or not loaded.has("commons")
			or not send("load", {"world": loaded.get("world")})
		):
			net.close()
			ai_on = private_state.ai
			notice("Shared save could not be loaded.")
			return
		rules.data = restore_units(loaded.commons)
	else:
		send("new", {"seed": 295})
		rules.reset(w)
	mode = "host"
	connected = 1
	pins = [0]
	selected = 0
	multiplayer.multiplayer_peer = net
	change_speed(1)
	rebuild()
	worlds()


func join_world(address):
	if not address.is_valid_ip_address():
		para("Enter the host's IP address.", ALERT)
		return
	close()
	var net = ENetMultiplayerPeer.new()
	if net.create_client(address, PORT) != OK or not cache_private():
		notice("Could not join this address")
		return
	mode = "guest"
	joining = true
	guests_ready = false
	pins = []
	change_speed(0)
	multiplayer.multiplayer_peer = net
	worlds()


func peer_in(_id):
	if mode == "host":
		connected = 1 + multiplayer.get_peers().size()
		refresh()
		sync_world()


func peer_out(id):
	last_request.erase(id)
	if mode == "host":
		connected = 1 + multiplayer.get_peers().size()
		refresh()
		sync_world()


func disconnected():
	if mode == "guest":
		leave_world()
		notice("Disconnected. Your private world is restored.")


func leave_world():
	if mode == "private":
		return
	if mode == "host":
		save_game()
	mode = "private"
	joining = false
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	connected = 1
	request.cancel_request()
	job = {}
	asked = {}
	send("load", {"world": private_state.world})
	rules.data = private_state.rules
	selected = private_state.selected
	pins = private_state.pins
	ai_on = private_state.ai
	change_speed(private_state.speed)
	rebuild()
	clock = private_state.clock
	private_state = {}


func sync_world():
	if mode == "host" and connected > 1:
		snapshot.rpc(
			JSON.stringify(
				{"w": w, "d": rules.data, "s": speed, "count": connected, "clock": clock}
			)
		)


@rpc("authority", "call_remote", "reliable")
func snapshot(payload: String):
	if mode != "guest" or payload.length() > 400000:
		return
	var packet = JSON.parse_string(payload)
	if not packet is Dictionary:
		return
	var old = w
	w = packet.w
	rules.data = restore_units(packet.d)
	connected = int(packet.count)
	speed = int(packet.s)
	if joining:
		joining = false
		selected = 0
		rebuild()
		guests_ready = true
	elif w.people.size() != old.people.size():
		spawn()
	clock = packet.clock
	duration = 4.8 if w.meeting else 6.0
	if w.round != old.round or w.meeting != old.meeting:
		clock = 0
	for j in speeds.size():
		active(speeds[j], [0, 1, 3, 9][j] == speed)
	refresh()


@rpc("any_peer", "call_remote", "reliable")
func request_action(key: String, town: int, person_id: int):
	if mode != "host":
		return
	var peer = multiplayer.get_remote_sender_id()
	if not Rules.ACTIONS.has(key) or key == "petition":
		return
	if person_id < 0 or person_id >= w.people.size() or town != w.people[person_id].town:
		return
	if t - last_request.get(peer, -1.0) < .45:
		return
	last_request[peer] = t
	var result = do_action(key, town, person_id)
	feedback.rpc_id(peer, result)


@rpc("authority", "call_remote", "reliable")
func feedback(message: String):
	if mode == "guest":
		notice(message)


func location_at(pos):
	var origin = cam.project_ray_origin(pos)
	var ray = cam.project_ray_normal(pos)
	var loc = origin - ray * origin.y / ray.y
	var index = clampi(roundi(loc.z / 24), 0, 4)
	var x = loc.x
	var z = loc.z - index * 24
	if index != town_id():
		select_town(index)
	if mode == "private" and not follow and courier.walk_to(loc):
		return
	if x < -5:
		switch_tab(3)
	elif z > 2 and x > 8:
		switch_tab(2)
		notice(
			"Mill stopped" if rules.data.broken[index] else "Mill running   ·   +4 grain per dawn"
		)
	elif z > 2 or z < -1.3 and x < 7:
		switch_tab(2)
	elif z < -1.3:
		switch_tab(1)
	else:
		switch_tab(0)


func notice(text):
	if not toast:
		return
	toast.text = text
	toast.reset_size()
	toast.position = Vector2(720 - toast.size.x / 2, 146)
	expires = t + 4


func change_speed(s):
	if mode == "guest" and s != 0:
		return notice("The host controls time")
	if mode == "guest" and guests_ready:
		return notice("The host controls time")
	speed = s
	sync_world()
	if ticker and not actors.is_empty():
		refresh()
	for j in speeds.size():
		var on = [0, 1, 3, 9][j] == s
		speeds[j].add_theme_stylebox_override("normal", box(SEA if on else "28484a", 9))
		speeds[j].add_theme_color_override("font_color", Color(INK if on else MILK))


func resize(d):
	zoom = clamp(zoom + d, 5., 32.)


func toggle_follow():
	if follow:
		home()
	else:
		choose(selected)


func choose(i):
	close()
	selected = i
	tab = 1
	follow = true
	zoom = 14
	center = actors[i].position
	refresh()


func meet():
	if w.people[selected].peer == selected:
		notice("Travelling alone this round")
	else:
		choose(int(w.people[selected].peer))


func select_town(i):
	close()
	selected = 4 * i
	if tab == 1:
		tab = 0
	home()


func close():
	if is_instance_valid(popup):
		popup.queue_free()
		popup = null


func window(title, sub):
	close()
	popup = ColorRect.new()
	ui.add_child(popup)
	popup.size = get_viewport().get_visible_rect().size
	popup.color = Color("071e2899")
	var frame = panel(popup, Vector2(365, 78), Vector2(710, 744))
	label(frame, sub.to_upper(), 14, SEA, Vector2(32, 26))
	label(frame, title, 30, MILK, Vector2(31, 52))
	btn(frame, "×", Vector2(629, 25), 50, close)
	var scroll = ScrollContainer.new()
	frame.add_child(scroll)
	scroll.position = Vector2(30, 116)
	scroll.size = Vector2(655, 600)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body = VBoxContainer.new()
	body.custom_minimum_size.x = 632
	body.add_theme_constant_override("separation", 13)
	scroll.add_child(body)


func para(txt, col = MILK, s = 18):
	var l = label(body, txt, s, col, Vector2.ZERO, 622)
	l.custom_minimum_size.x = 622
	return l


func option(txt, cb, on = false):
	return btn(body, txt, Vector2.ZERO, 622, cb, on)


func field(hint, initial = ""):
	var edit = LineEdit.new()
	body.add_child(edit)
	edit.placeholder_text = hint
	edit.text = initial
	edit.custom_minimum_size.y = 48
	edit.max_length = 260
	return edit


func menu(items):
	var b = OptionButton.new()
	body.add_child(b)
	for item in items:
		b.add_item(item)
	b.custom_minimum_size.y = 44
	return b


func roster():
	window("Along the river", "Select a village or follow a resident")
	for i in 5:
		var v = w.towns[i]
		option(
			(
				"%s    /    Water %d   ·   Dams %d   ·   Canals %d"
				% [v.name, v.water, v.dam, v.canals]
			),
			select_town.bind(i),
			true
		)
		para(
			(
				"Council   "
				+ w.people[v.leader].name
				+ "     ·     Dividend "
				+ ("on" if v.dividend else "off")
			),
			SEA,
			16
		)
		for j in w.people.size():
			var c = w.people[j]
			if c.town == i:
				option(
					(
						"%s%s   ·   %s    /    %s"
						% ["◆   " if pins.has(j) else "", c.name, c.goal, c.action]
					),
					choose.bind(j)
				)


func history():
	window("Living stories", "Your watchlist   /   council record")
	if w.crisis != "":
		option("Decide the river petition", council, true)
	for j in pins:
		var c = w.people[j]
		option("%s    /    %s   ·   %d attempts" % [c.name, c.goal, c.tries], choose.bind(j), true)
		para(c.vow)
		para(c.past.back() if c.past else c.reason, DIM)
	if pins.is_empty():
		para("Open a profile to watch a life unfold.")
	para("VALLEY RIVALRIES", GOLD)
	var order = range(w.people.size())
	order.sort_custom(func(a, b): return w.people[a].money > w.people[b].money)
	for j in 3:
		var p = w.people[order[j]]
		option(
			"%d.   %s    ·    %d coins    /    %d stalls" % [j + 1, p.name, p.money, p.shops],
			choose.bind(order[j])
		)
	var beliefs = {}
	for p in w.people:
		if p.faith != "":
			beliefs[p.faith] = beliefs.get(p.faith, 0) + 1
	for belief in beliefs:
		para(belief + "    ·    " + str(beliefs[belief]) + " believers", SEA)
	para("COUNCIL RECORD", GOLD)
	if w.news.is_empty():
		para("The first river petition arrives on day two. Elections follow every three days.")
	for j in w.news.size():
		para(w.news[-1 - j], DIM)


func profile():
	var c = w.people[selected]
	window(
		c.name,
		(
			"%s   /   %s   /   %s"
			% [w.towns[c.town].name, c.goal, "Ruthless" if c.bold else "Measured"]
		)
	)
	para(c.vow, GOLD, 22)
	option("Arrange a meeting", arrange)
	option("Stop watching" if pins.has(selected) else "Watch this life", toggle_pin)
	para(
		"Current plan   ·   " + c.action + " → " + (" → ".join(c.queue) if c.queue else "Reassess"),
		SEA
	)
	para(c.reason)
	para(
		(
			"%d attempts   ·   %d blocked   ·   %d AI plans   ·   %d AI misses"
			% [c.tries, c.failed, c.ai, c.missed]
		),
		DIM,
		16
	)
	para(
		(
			"%d stalls   ·   %d insight   ·   %s   ·   %s"
			% [
				c.shops,
				c.study,
				c.faith if c.faith else "No faith",
				"Organised" if c.party else "Independent"
			]
		),
		DIM,
		16
	)
	para("RELATIONSHIPS", GOLD)
	for i in w.people.size():
		if c.ally[i] != 0:
			option("%s     ·     Trust %+d" % [w.people[i].name, c.ally[i]], choose.bind(i))
	para("RECENT MEMORY", GOLD)
	for i in c.past.size():
		para(c.past[-1 - i], DIM, 16)


func toggle_pin():
	if pins.has(selected):
		pins.erase(selected)
	else:
		pins.append(selected)
	profile()


func create_person():
	window("A new arrival", "Settle in " + w.towns[w.people[selected].town].name)
	var n = field("Name")
	n.max_length = 22
	para("Lifelong ambition", GOLD)
	var g = menu(GOALS)
	var v = field("Personal instructions for the local AI")
	var faith = field("Name a faith (optional)")
	var bold = CheckBox.new()
	bold.text = "Ruthless   ·   willing to exploit others"
	body.add_child(bold)
	para(
		"Instinct uses the ambition and temperament. Enable local AI in Settings for free-text instructions. Two arrivals per village.",
		DIM,
		16
	)
	var err = para("", GOLD, 15)
	option(
		"Bring them to the valley",
		func():
			if not send(
				"create",
				{
					"name": n.text,
					"goal": GOALS[g.selected],
					"vow": v.text,
					"bold": bold.button_pressed,
					"faith": faith.text
				}
			):
				err.text = toast.text
				return
			spawn()
			pins.append(actors.size() - 1)
			rules.record(
				"Arrival",
				w.people.back().name + " joined the village.",
				town_id(),
				actors.size() - 1
			)
			choose(actors.size() - 1)
			sync_world()
			save_game()
			think(selected),
		true
	)


func river(choice):
	if mode == "guest":
		return notice("The host decides on petitions")
	if not send("river", {"choice": choice}):
		return
	rules.record("Council", w.answer, -1)
	rules.flow(w)
	send("load", {"world": w})
	sync_world()
	close()
	notice(w.answer)
	refresh()


func council():
	if mode == "guest":
		window("Petition", "The host casts the deciding vote")
		para(w.crisis)
		return
	if int(w.round / 3) % 9 == 4:
		window("A merchant's fortune", "Petition   /   trade")
		para(w.crisis, GOLD, 23)
		option("Levy half the fortune", river.bind("Levy"), true)
		option("Grant the merchant a new stall", river.bind("Expand"))
		option("Abstain", river.bind("Pass"))
		return
	if int(w.round / 3) % 9 == 7:
		window("A question of faith", "Petition   /   belief")
		para(w.crisis, GOLD, 23)
		option("Give 30 coins and 15 influence", river.bind("Charter"), true)
		option("Offer independent voices 6 influence", river.bind("Oppose"))
		option("Abstain", river.bind("Pass"))
		return
	window("The river petition", "Dawn   /   a decision awaits")
	para(w.crisis, GOLD, 23)
	para(
		"Diverting gives Earth up to three extra water, reducing the downstream supply by the same amount. Changes take effect next dawn."
	)
	option("Open every dam", river.bind("Open"), true)
	option("Divert the river to Earth", river.bind("Divert"))
	option("Let the councils decide", river.bind("Pass"))


func talk():
	var c = w.people[selected]
	window("Speak to " + c.name, "At " + SITES[c.site])
	para("“" + (c.vow if c.vow else "I seek " + c.goal.to_lower() + ".") + "”", GOLD, 22)
	chatbox = para(c.reason, SEA)
	var msg = field("Ask a question or suggest a plan")
	option(
		"Speak via local AI",
		func():
			if not ai_on:
				chatbox.text = "Enable Ollama in Settings for free conversation."
			elif not job.is_empty():
				chatbox.text = "Finishing a decision. Try again shortly."
			elif msg.text.strip_edges() != "":
				think(selected, msg.text),
		true
	)
	para("Or give direct guidance for the next encounter", DIM, 16)
	var move = menu(MOVES)
	option(
		"Recommend this action",
		func():
			if send(
				"suggest",
				{
					"moves": [MOVES[move.selected]],
					"why": "You asked me to try " + MOVES[move.selected] + "."
				}
			):
				chatbox.text = w.answer
				refresh()
	)
	option(
		"Gift 20 coins    /    1 grace",
		func():
			chatbox.text = w.answer if send("gift") else "Wait until dawn for more grace."
			refresh()
	)
	option("Arrange a meeting…", arrange)
	option(
		"Ask about this meeting",
		func():
			chatbox.text = (
				c.result
				if c.result
				else "I'm heading to " + SITES[c.site] + " to try to " + c.action.to_lower() + "."
			)
	)


func arrange():
	var c = w.people[selected]
	window("Arrange a meeting", "Next round   /   " + c.name)
	para(
		(
			"Choose who "
			+ c.name
			+ " will approach. This replaces any other invitation involving either person."
		),
		DIM
	)
	for i in w.people.size():
		var p = w.people[i]
		if i != selected and p.town == c.town:
			option("%s   ·   %s    /    Trust %+d" % [p.name, p.goal, c.ally[i]], invite.bind(i))


func invite(i):
	if mode == "guest":
		return notice("The host arranges meetings")
	if send("invite", {"other": i}):
		close()
		notice(w.answer)
		save_game()


func settings():
	if mode == "guest":
		worlds()
		return
	window("Settings & controls", "New Haven   /   desktop")
	if away > 0 and mode == "private" and w.crisis == "":
		option("Catch up   ·   Up to %d encounters" % away, catch_up)
	para("Local intelligence   ·   Ollama", GOLD, 23)
	var edit = field("Local model", model)
	option(
		"Disable local AI" if ai_on else "Enable local AI",
		func():
			if ai_on:
				request.cancel_request()
				job = {}
			model = edit.text.strip_edges()
			ai_on = !ai_on
			close()
			refresh()
			if ai_on:
				think(selected),
		true
	)
	para(
		"Requires Ollama running on this machine with the named model installed. Sends only to localhost. Watched citizens and arrivals request plans. Failures use Instinct and appear in Profile.",
		DIM,
		16
	)
	para(
		"In private play, click or use WASD to move, even on pause. Gold actions walk you to work. R interacts nearby. Drag to pan, right-drag to orbit, scroll to zoom. Space pauses. Click a resident to follow, T to talk, F to return.",
		MILK,
		17
	)
	para(
		"One day has three encounters. Twelve days age everyone a year. Stalls earn coins daily. Low water costs money. Win the council with influence and trust. Organise a majority to redistribute wealth.",
		DIM,
		16
	)
	option(
		"Save & return",
		func():
			var ok = save_game()
			close()
			notice("Valley saved" if ok else "Could not save this valley")
	)
	option("Start over…", confirm_reset)


func confirm_reset():
	if mode != "private":
		return notice("Return to the private world before resetting")
	window("Replace this valley?", "New world")
	para("This replaces the current save and all its inhabitants.")
	option("Keep playing", close, true)
	option(
		"Replace save with a new world",
		func():
			request.cancel_request()
			job = {}
			asked = {}
			for a in actors:
				a.queue_free()
			actors = []
			equipment.clear()
			courier.town = -1
			pins = [0]
			selected = 0
			away = 0
			save_enabled = true
			send("new", {"seed": randi()})
			spawn()
			rules.reset(w)
			close()
			tab = 0
			home()
			clock = 0
			save_game()
	)


func think_next():
	for offset in w.people.size():
		var i = (ai_cursor + offset) % w.people.size()
		if pins.has(i) or w.people[i].custom:
			if think(i):
				ai_cursor = i + 1
				return


func think(i, message = ""):
	if not ai_on or not job.is_empty():
		return false
	var c = w.people[i]
	if (
		message == ""
		and (asked.get(i, -10) + 3 > w.round or (c.source == "Your advice" and c.queue))
	):
		return false
	asked[i] = w.round
	job = {"id": i, "gen": c.gen, "start": w.round, "message": message}
	var context = {
		"name": c.name,
		"goal": c.goal,
		"instructions": c.vow,
		"ruthless": c.bold,
		"recent": c.past,
		"money": c.money,
		"shops": c.shops,
		"belief": c.faith,
		"water": w.towns[c.town].water,
		"council_leader": w.towns[c.town].leader == i,
		"other": w.people[c.peer].name,
		"trust": c.ally[c.peer],
		"insight": c.study,
		"current": c.action,
		"player": message
	}
	var schema = {
		"type": "object",
		"properties":
		{
			"moves":
			{
				"type": "array",
				"minItems": 1,
				"maxItems": 4,
				"items": {"type": "string", "enum": MOVES}
			},
			"why": {"type": "string"}
		},
		"required": ["moves", "why"]
	}
	var prompt = (
		"Roleplay this resident. Pursue the lifelong goal and personal instructions, adapt to failures. Answer the player in first person in why, max 140 characters. Plan 1-4 actions. Work earns cash, Trade sells plans, Invest costs 42+12 per stall, Swindle risks fines, Preach needs faith, Collect needs co-believers, Organise builds a dividend majority, Campaign wins leadership needed for Dam, Irrigate costs two Study. "
		+ JSON.stringify(context)
	)
	var err = request.request(
		"http://127.0.0.1:11434/api/generate",
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		JSON.stringify(
			{
				"model": model,
				"prompt": prompt,
				"stream": false,
				"think": false,
				"format": schema,
				"options": {"num_predict": 120, "num_thread": 4}
			}
		)
	)
	if err != OK:
		received(-1, 0, [], PackedByteArray())
	elif message != "":
		chatbox.text = "Listening…"
	return true


func received(_result, code, _headers, bytes):
	if job.is_empty():
		return
	var j = job
	job = {}
	var c = w.people[j.id]
	if c.gen != j.gen:
		return
	var data = JSON.parse_string(bytes.get_string_from_utf8()) if code == 200 else null
	var plan = (
		JSON.parse_string(data.response)
		if data is Dictionary and data.get("response") is String
		else null
	)
	var valid = (
		plan is Dictionary
		and plan.get("why") is String
		and w.round - j.start < 4
		and not (c.source == "Your advice" and c.queue)
	)
	var msg = "Local plan unavailable or stale. Keeping the current plan."
	if valid and send("plan", {"id": j.id, "why": plan.why, "moves": plan.get("moves", [])}):
		msg = w.people[j.id].reason
	else:
		send("miss", {"id": j.id})
		if c.missed == 0:
			notice("Local plan missed   ·   Check Ollama and model")
	if j.message != "" and is_instance_valid(chatbox) and selected == j.id:
		chatbox.text = msg
	refresh()


func use_sign(id):
	await get_tree().process_frame
	await get_tree().process_frame
	var b = courier.buttons[id]
	assert(b.visible, "Missing sign " + id)
	var pt = b.get_rect().get_center()
	await click_check(pt.x, pt.y)
	assert(courier.job == id, "Sign click missed " + id)
	while courier.walking or courier.working:
		await get_tree().process_frame


func check_courier():
	change_speed(0)
	await get_tree().process_frame
	var road = cam.unproject_position(Vector3(-1.35, .05, 1.42))
	await click_check(road.x, road.y)
	assert(courier.walking)
	await use_sign("reap")
	assert(courier.cargo == "wheat" and art.wheat[0].scale.y < .2)
	select_town(4)
	courier.order("mill")
	assert(tab == 2 and courier.job == "" and courier.cargo == "wheat")
	select_town(0)
	await use_sign("mill")
	assert(courier.cargo == "flour")
	await use_sign("ship")
	assert(rules.data.stock[4] == 11 and not courier.ripe())
	select_town(1)
	await use_sign("reap")
	await use_sign("mill")
	await use_sign("sell")
	assert(rules.data.gold == 81)
	select_town(2)
	await use_sign("reap")
	await use_sign("mill")
	rules.data.stock[2] = 60
	await use_sign("store")
	assert(courier.cargo == "flour" and rules.data.stock[2] == 60)
	rules.data.stock[2] = 13
	await use_sign("store")
	assert(rules.data.stock[2] == 21 and courier.cargo == "")
	for i in 6:
		advance()
	assert(courier.ripe() and art.wheat[0].scale.y > .99)
	print("COURIER PASSED")
	get_tree().quit()


func play_demo():
	change_speed(1)
	await get_tree().create_timer(.8).timeout
	await use_sign("reap")
	await get_tree().create_timer(.4).timeout
	await use_sign("mill")
	await get_tree().create_timer(1.25).timeout
	await use_sign("ship")
	await get_tree().create_timer(1.6).timeout
	get_tree().quit()
