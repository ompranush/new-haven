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
const FILE = "user://valley-1.json"
var art = Art.new()
var cam = Camera3D.new()
var ui = CanvasLayer.new()
var actors = []
var w = {}
var io
var pid
var selected = 0
var speed = 1
var clock = 0.0
var duration = 5.0
var t = 0.0
var zoom = 10.5
var yaw = .36
var follow = true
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
	if not shot and not smoke and FileAccess.file_exists(FILE):
		var save = JSON.parse_string(FileAccess.get_file_as_string(FILE))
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
	add_child(request)
	request.timeout = 90
	request.request_completed.connect(received)
	spawn()
	center = actors[selected].position
	refresh()
	if w.crisis != "":
		council()
	if not save_enabled:
		notice("Save unreadable. Autosave disabled to protect it.")
	if away > 0 and w.crisis == "":
		window("While you were away", "Return to the valley")
		para(
			"Catch up by one round per 20 minutes away, up to three days. Instinct handles new decisions until a petition arrives."
		)
		option("Simulate up to %d encounters" % away, catch_up, true)
		option("Resume where I left off", close)
	elif restoring:
		notice("Welcome back   ·   Your valley has been restored")
	if demo:
		change_speed(1)
	elif shot or smoke:
		run_checks()


func catch_up():
	close()
	var n = 0
	while n < away and w.crisis == "":
		if not w.meeting:
			send("step")
		send("step")
		n += 1
	for i in actors.size():
		actors[i].position = destination(i)
	clock = 0
	refresh()
	save_game()
	if w.crisis != "":
		council()
	else:
		history()


func run_checks():
	await get_tree().process_frame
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
		print("SMOKE PASSED")
		get_tree().quit()
	else:
		speed = 0
		advance()
		clock = 1
		for i in actors.size():
			actors[i].position = destination(i)
		center = actors[selected].position
		for i in 7:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/valley.png")
		zoom = 17.5
		select_town(0)
		for i in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/wide.png")
		get_tree().quit()


func save_game():
	if smoke or shot or w.is_empty() or not save_enabled:
		return false
	var f = FileAccess.open(FILE + ".tmp", FileAccess.WRITE)
	if not f:
		return false
	f.store_string(
		JSON.stringify(
			{
				"timestamp": Time.get_unix_time_from_system(),
				"world": w,
				"selected": selected,
				"pins": pins,
				"model": model
			}
		)
	)
	f.close()
	if (
		DirAccess.rename_absolute(
			ProjectSettings.globalize_path(FILE + ".tmp"), ProjectSettings.globalize_path(FILE)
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


func destination(i):
	var c = w.people[i]
	return Vector3(-4 + c.site * 4 + c.side * .88, .06, c.town * 24 + .36 + c.side * .21)


func spawn():
	while actors.size() < w.people.size():
		var i = actors.size()
		var a = art.actor(i)
		actors.append(a)
		a.position = destination(i)
		if not w.meeting:
			a.position.x = clamp(a.position.x + (-1 if a.position.x > 3 else 1) * 4, -5, 13)
			a.position.z += .6
		a.rotation.y = -w.people[i].side * 1.38


func advance():
	var prev = w.round
	var old = w.people[selected]
	if not send("step"):
		speed = 0
		return
	clock = 0
	duration = 4.8 if w.meeting else 6.0
	if w.meeting:
		think_next()
	else:
		if int(w.round) % 3 == 0:
			save_game()
			if w.crisis != "":
				council()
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
	var dt = min(delta, .1) * speed if not is_instance_valid(popup) else 0.0
	if dt > 0:
		clock += dt
		if clock >= duration:
			advance()
	for i in actors.size():
		var a = actors[i]
		var c = w.people[i]
		var dest = destination(i)
		var diff = dest - a.position
		var walking = diff.length() > .02
		var swing = 0.0
		if walking:
			var waypoint = dest
			if abs(diff.x) > 1.8:
				waypoint = Vector3(dest.x, a.position.y, c.town * 24 + sign(diff.x) * .95)
				a.position.z = move_toward(a.position.z, waypoint.z, dt * 2)
			a.position = a.position.move_toward(waypoint, dt * 3.65)
			a.rotation.y = lerp_angle(a.rotation.y, atan2(diff.x, diff.z), min(1., delta * 12))
			swing = sin(clock * 10) * .58
		else:
			a.rotation.y = lerp_angle(
				a.rotation.y, -c.side * 1.36 if c.peer != i else .1, min(1., delta * 9)
			)
		a.get_child(0).rotation.x = swing
		a.get_child(1).rotation.x = -swing
		a.get_child(2).rotation.x = -swing
		a.get_child(3).rotation.x = (
			swing if walking or not w.meeting else -.68 + .47 * sin(5 * clock + i)
		)
		a.scale.y = 1 + sin(t * 3 + i) * .012
	for hub in art.mills:
		hub.rotation.z += .51 * dt
	for boat in art.boats:
		boat.rotation.z = .08 * sin(t * 1.7)
	var p = actors[selected].position
	ring.position = p + Vector3.UP * .052
	var axis = Vector3(sin(yaw), 0, cos(yaw))
	if follow:
		center = center.lerp(p, 1 - exp(-delta * 7))
	var look = center + Vector3.UP * .92
	look -= Vector3(axis.z, 0, -axis.x) * zoom * .11
	cam.position = look + axis * 40 + Vector3.UP * 29
	cam.look_at(look)
	cam.size = zoom
	for j in art.mills.size():
		var screen_gap = cam.unproject_position(art.mills[j].position).distance_to(
			cam.unproject_position(p)
		)
		var hide = screen_gap < 3650 / zoom and (art.mills[j].position - p).dot(axis) > 0
		art.mills[j].visible = not hide
		art.mill_walls[j].visible = not hide
	for k in art.currents.size():
		art.currents[k].position.z = int(k / 8) * 24 + fmod(t * 1.35 + k * 3.33, 24) - 12
	var screen = cam.unproject_position(p + Vector3.UP * 2.17)
	nameplate.position = screen - Vector2(nameplate.size.x / 2, 41)
	bubble.position = screen - Vector2(bubble.size.x / 2, 104)
	bubble.visible = w.meeting and w.people[selected].line != ""
	var other = int(w.people[selected].peer)
	reply.visible = bubble.visible and other != selected and clock > 2.0
	if reply.visible:
		bubble.visible = false
		reply.position = (
			cam.unproject_position(actors[other].position + Vector3.UP * 2.2)
			- Vector2(reply.size.x / 2, 104)
		)
	toast.visible = t < expires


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
			KEY_T:
				talk()
	if is_instance_valid(popup):
		return
	if e is InputEventMouseMotion:
		if e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw -= e.relative.x * .008
		if e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			follow = false
			center -= cam.global_basis.x * e.relative.x * zoom / 900
			center += Vector3(sin(yaw), 0, cos(yaw)) * -e.relative.y * zoom / 540
			refresh()
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				zoom = max(5., zoom - 1.5)
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom = min(32., zoom + 1.5)
			MOUSE_BUTTON_LEFT:
				var best = INF
				var idx = -1
				for i in actors.size():
					var d = e.position.distance_to(
						cam.unproject_position(actors[i].position + Vector3.UP)
					)
					if d < best and d < max(23., 910 / zoom):
						idx = i
						best = d
				if idx >= 0:
					choose(idx)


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
	b.pressed.connect(cb)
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


func make_ui():
	var top = panel(ui, Vector2(26, 24), Vector2(410, 78))
	var logo = TextureRect.new()
	top.add_child(logo)
	logo.texture = load("res://icon.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.position = Vector2(10, 8)
	logo.size = Vector2(61, 61)
	label(top, "N E W   H A V E N", 15, GOLD, Vector2(82, 12))
	caption = label(top, "", 22, MILK, Vector2(82, 34))
	var nav = panel(ui, Vector2(863, 24), Vector2(551, 65))
	btn(nav, "Villages", Vector2(11, 11), 112, roster)
	btn(nav, "Stories", Vector2(131, 11), 105, history)
	btn(nav, "+  Arrival", Vector2(244, 11), 116, create_person, true)
	btn(nav, "Settings  /  Help", Vector2(368, 11), 172, settings)
	var card = panel(ui, Vector2(26, 502), Vector2(375, 372), "132e32fa")
	phase = label(card, "", 14, SEA, Vector2(22, 18))
	person = label(card, "", 33, MILK, Vector2(20, 42))
	follow_btn = btn(card, "Following", Vector2(242, 44), 112, toggle_follow)
	stats = label(card, "", 16, GOLD, Vector2(22, 94))
	status = label(card, "", 19, MILK, Vector2(22, 135), 333)
	detail = label(card, "", 16, DIM, Vector2(22, 204), 333)
	detail.max_lines_visible = 4
	btn(card, "Talk", Vector2(19, 309), 100, talk, true)
	btn(card, "Profile", Vector2(128, 309), 105, profile)
	btn(card, "Meet them", Vector2(242, 309), 115, meet)
	var strip = panel(ui, Vector2(1041, 810), Vector2(373, 64))
	for k in 4:
		speeds.append(
			btn(
				strip,
				["Ⅱ", "1×", "3×", "9×"][k],
				Vector2(11 + k * 59, 10),
				53,
				change_speed.bind([0, 1, 3, 9][k])
			)
		)
	btn(strip, "−", Vector2(253, 10), 50, resize.bind(2))
	btn(strip, "+", Vector2(311, 10), 50, resize.bind(-2))
	panel(ui, Vector2(1041, 760), Vector2(373, 41), "142d32e6")
	ticker = label(ui, "", 16, MILK, Vector2(1058, 769))
	ticker.add_theme_constant_override("outline_size", 6)
	ticker.add_theme_color_override("font_outline_color", Color("142d32af"))
	nameplate = tag(INK, GOLD, 15)
	bubble = tag(MILK, INK, 19)
	reply = tag(MILK, INK, 19)
	toast = tag(INK, MILK, 18)
	change_speed(speed)


func notice(text):
	if not toast:
		return
	toast.text = text
	toast.reset_size()
	toast.position = Vector2(720 - toast.size.x / 2, 120)
	expires = t + 4


func change_speed(s):
	speed = s
	for j in speeds.size():
		var on = [0, 1, 3, 9][j] == s
		speeds[j].add_theme_stylebox_override("normal", box(SEA if on else "28484a", 9))
		speeds[j].add_theme_color_override("font_color", Color(INK if on else MILK))


func resize(d):
	zoom = clamp(zoom + d, 5., 32.)


func toggle_follow():
	follow = !follow
	refresh()


func refresh():
	for j in art.dams.size():
		art.dams[j].visible = w.towns[j].dam > 0
		art.dams[j].scale.y = max(.1, w.towns[j].dam * .33)
	var c = w.people[selected]
	var town = w.towns[c.town]
	var other = w.people[c.peer]
	caption.text = (
		"%s   /   Day %d   ·   %s"
		% [town.name, 1 + int(w.round / 3), ["Morning", "Noon", "Dusk"][int(w.round) % 3]]
	)
	phase.text = "%s    /    %s" % [c.goal.to_upper(), c.source.to_upper()]
	person.text = c.name.left(12)
	person.add_theme_font_size_override("font_size", 25 if c.name.length() > 9 else 33)
	stats.text = "%d yrs     ·     %d coins     ·     %d influence" % [c.age, c.money, c.voice]
	follow_btn.text = "Following" if follow else "Follow"
	var peer = " with " + other.name if c.peer != selected else ""
	status.text = "%s%s\nAt %s" % [c.action, peer, SITES[c.site]]
	status.max_lines_visible = 2
	detail.text = c.result if w.meeting else c.reason
	ticker.text = (
		"Water %d/12     ·     Grace %d/6     ·     %s"
		% [town.water, w.grace, "Local AI" if ai_on else "Instinct"]
	)
	nameplate.text = "◆  " + c.name
	nameplate.reset_size()
	bubble.text = c.line
	bubble.reset_size()
	reply.text = other.name + "   ·   " + c.reply
	reply.reset_size()


func choose(i):
	close()
	selected = i
	follow = true
	if actors[i].position.distance_to(center) > 18:
		center = actors[i].position
	refresh()


func meet():
	if w.people[selected].peer == selected:
		notice("Travelling alone this round")
	else:
		choose(int(w.people[selected].peer))


func select_town(i):
	choose(4 * i)
	center = Vector3(4, 0, 24 * i)
	follow = false
	zoom = 18
	refresh()


func close():
	if is_instance_valid(popup):
		popup.queue_free()
		popup = null
	if w.get("crisis", "") != "" and not smoke:
		call_deferred("reopen_crisis")


func reopen_crisis():
	if w.crisis != "" and not is_instance_valid(popup):
		council()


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
			choose(actors.size() - 1)
			save_game()
			think(selected),
		true
	)


func river(choice):
	send("river", {"choice": choice})
	close()
	notice(w.answer)
	refresh()


func council():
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
	if send("invite", {"other": i}):
		close()
		notice(w.answer)
		save_game()


func settings():
	window("Settings & controls", "New Haven   /   desktop")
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
		"Select a resident to follow. Scroll to zoom, right-drag to orbit and middle-drag to pan. Space pauses, Tab changes resident, F toggles follow and T opens conversation.",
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
			pins = [0]
			selected = 0
			save_enabled = true
			send("new", {"seed": randi()})
			spawn()
			choose(0)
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
