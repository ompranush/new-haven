extends Node3D
# One runner in the private world. Only cargo and field dates need to be saved.
const POINTS = {
	"reap": Vector2(4.12, 3.05),
	"mill": Vector2(9.2, 2.18),
	"sell": Vector2(.3, -1.04),
	"store": Vector2(12.5, -1.36),
	"ship": Vector2(-6.9, 0)
}
const SIGNS = {
	"reap": Vector3(4, .8, 6.6),
	"mill": Vector3(12, 4, 7.6),
	"sell": Vector3(.2, 2, -2.6),
	"store": Vector3(12.5, 1.5, -2.8),
	"ship": Vector3(-6.6, 1.3, 0)
}
var game
var body
var wheat
var sack
var halo
var dots = []
var buttons = {}
var badge
var objective
var town = -1
var point = Vector2(-3, 1.32)
var goal = point
var job = ""
var elapsed = 0.0
var distance = 0.0
var walking = false
var working = false
var cargo = ""
var recipient = -1


func setup(root):
	game = root
	var art = game.art
	body = art.actor(99)
	body.reparent(self)
	halo = game.ring.duplicate()
	halo.mesh = halo.mesh.duplicate()
	halo.material_override = halo.material_override.duplicate()
	halo.material_override.albedo_color = Color("2bffcc")
	add_child(halo)
	for i in 15:
		var bead = art.piece(self, Vector3.ZERO, Vector3(.18, .09, .18), "fff9c4", 1)
		bead.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dots.append(bead)
	wheat = Node3D.new()
	body.add_child(wheat)
	for i in 5:
		var stalk = art.piece(
			wheat, Vector3((i - 2) * .11, 1, .55), Vector3(.15, 1.02, .16), "ffc02f", 4
		)
		stalk.rotation.z = (2 - i) * .18
	art.piece(wheat, Vector3(0, .88, .55), Vector3(.62, .12, .28), "8e472a")
	sack = Node3D.new()
	body.add_child(sack)
	art.piece(sack, Vector3(0, .88, .56), Vector3(.74, .76, .6), "fff1bf", 1)
	art.piece(sack, Vector3(0, 1.22, .56), Vector3(.31, .18, .24), "ab6134", 4)
	art.piece(sack, Vector3(0, .87, .56), Vector3(.75, .13, .62), "15947a", 2)
	badge = game.tag("0e403e", game.SEA, 13)
	badge.text = "YOU"
	badge.reset_size()
	objective = game.press(game.ui, "", 600, 89, 293, 47, focus)
	for id in POINTS:
		var b = game.press(game.ui, "", 0, 0, 140, 36, order.bind(id), true)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		buttons[id] = b
	cancel()


func cancel():
	goal = point
	job = ""
	working = false
	walking = false
	elapsed = 0.0


func focus():
	game.home()
	if cargo == "" and ripe():
		order("reap")
	elif cargo == "wheat":
		order("mill")


func ripe():
	return game.rules.data.cut[town] < game.rules.data.day


func update():
	var d = game.rules.data
	visible = game.mode == "private"
	if not visible:
		town = -1
		cancel()
		return
	if not d.has("cut"):
		d.cut = [-1, -1, -1, -1, -1]
		d.cargo = ""
	if town != game.town_id():
		town = game.town_id()
		position.z = town * 24
		point = Vector2(-3, 1.32)
		cancel()
	cargo = d.cargo
	wheat.visible = cargo == "wheat"
	sack.visible = cargo == "flour"
	for i in 5:
		game.art.wheat[i].scale.y = .19 if d.cut[i] == d.day else 1.
	if game.follow:
		cancel()
		return
	if cargo == "flour":
		game.stage_help.text = "Choose a delivery   ·   Bridge for relief, stalls for gold or bins for local food"
	elif cargo == "wheat":
		game.stage_help.text = "Wheat in hand   ·   Take it to a working mill in any village"
	elif ripe():
		game.stage_help.text = "Click to walk or use WASD   ·   R to interact   ·   Click a villager to follow"
	else:
		game.stage_help.text = "Harvest complete   ·   Visit another village or advance time to dawn"


func options():
	var d = game.rules.data
	if cargo == "wheat":
		return {"mill": "Mill broken →" if d.broken[town] else "Mill wheat"}
	if cargo == "flour":
		var r = recipient if job == "ship" else d.stock.find(d.stock.min())
		var local_amount = mini(8, 60 - d.stock[town])
		var relief_amount = mini(6, 60 - d.stock[r])
		return {
			"sell": "Sell · +9 gold",
			"store": "Store · +%d food" % local_amount if local_amount else "Granary full",
			"ship":
			game.w.towns[r].name + " · +%d food" % relief_amount if relief_amount else "Stores full"
		}
	return {"reap": "Harvest wheat"} if ripe() else {}


func order(id):
	if not visible or game.follow or is_instance_valid(game.popup) or not options().has(id):
		return
	if id == "mill" and game.rules.data.broken[town]:
		game.switch_tab(2)
		game.notice("Repair the mill in Economy or carry your wheat to another village.")
		return
	cancel()
	job = id
	goal = POINTS[id]
	# Lock in the destination the player saw when they clicked.
	if id == "ship":
		var stocks = game.rules.data.stock
		recipient = stocks.find(stocks.min())
	walking = true


func complete():
	var d = game.rules.data
	var id = job
	cancel()
	if not options().has(id):
		return
	var msg = ""
	var place = town
	match id:
		"reap":
			d.cut[town] = d.day
			d.cargo = "wheat"
			msg = "Harvested wheat in " + game.w.towns[town].name
		"mill":
			if d.broken[town]:
				game.notice("The mill broke down. You still have the wheat.")
				return
			d.cargo = "flour"
			msg = "Milled a sack of flour. Choose where to deliver it."
		"sell":
			d.gold += 9
			d.cargo = ""
			msg = "Sold flour at market   ·   +9 treasury gold"
		"store", "ship":
			if id == "ship":
				place = recipient
			var amount = mini(8 if id == "store" else 6, 60 - d.stock[place])
			if amount <= 0:
				game.notice("This granary is full. Choose a different delivery.")
				return
			d.stock[place] += amount
			d.cargo = ""
			msg = "Delivered flour to %s   ·   +%d food" % [game.w.towns[place].name, amount]
	game.rules.record("Courier", msg, place)
	game.refresh()
	game.notice(msg)
	game.save_game()


func floor_point(p):
	return Vector3(p.x, .16 if p.x < -6 else .07, p.y)


func constrain(p):
	p.x = clampf(p.x, -8.3, 14)
	var far_edge = 2.2
	if p.x > 10.7:
		far_edge = 3.4
	elif abs(p.x - 4.12) < .61:
		far_edge = 3.05
	if p.x < -5.95:
		p.y = clampf(p.y, -.7, .7)
	else:
		p.y = clampf(p.y, -1.4, far_edge)
	return p


func walk_to(loc):
	var p = Vector2(loc.x, loc.z - town * 24)
	for id in options():
		if (
			(id == "reap" and p.y > 2.5 and p.x > 0 and p.x < 8.5)
			or (id == "mill" and p.x > 9 and p.y > 1.8)
			or (id == "sell" and p.y < -1.45 and p.x > -1.5 and p.x < 6)
			or (id == "store" and p.x > 10 and p.y < -1.45)
			or (id == "ship" and p.x < -5.9 and abs(p.y) < 2)
		):
			order(id)
			return true
	if abs(p.y) > 2.25 or p.x < -8.5 or p.x > 14:
		return false
	cancel()
	goal = constrain(p)
	walking = true
	return true


func interact():
	if not visible or game.follow:
		return
	for id in options():
		if point.distance_to(POINTS[id]) < 2.1:
			order(id)
			return
	for i in game.actors.size():
		if body.global_position.distance_to(game.actors[i].global_position) < 1.9:
			game.choose(i)
			game.talk()
			return
	game.notice("Step closer to a gold marker or a resident.")


func tick(delta):
	if not visible or game.follow or is_instance_valid(game.popup):
		return
	var direction = Vector2(
		int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W))
	)
	var last = point
	if direction:
		cancel()
		point = constrain(point + direction.normalized().rotated(-game.yaw) * delta * 5.25)
	elif walking:
		var target = goal
		if abs(goal.x - point.x) > .01 and (goal.y > 2.2 or goal.x < -5.95):
			target = Vector2(goal.x, clampf(goal.y, -.65, 2.12))
		point = constrain(point.move_toward(target, delta * 5.25))
		if point.is_equal_approx(goal):
			walking = false
			working = job != ""
	if working:
		elapsed += delta
		if elapsed >= (1.0 if job in ["reap", "mill"] else .55):
			complete()
	var step = point - last
	var swing = 0.
	if step.length() > .001:
		distance += step.length()
		body.rotation.y = lerp_angle(body.rotation.y, atan2(step.x, step.y), minf(delta * 19, 1.))
		swing = sin(distance * 2.9) * .71
	elif working:
		body.rotation.y = PI if job in ["store", "sell"] else (-PI / 2 if job == "ship" else 0.)
	body.position = floor_point(point) + Vector3.UP * absf(swing) * .12
	halo.position = floor_point(point) + Vector3.UP * .035
	body.get_child(0).rotation.x = swing
	body.get_child(1).rotation.x = -swing
	for k in 2:
		body.get_child(2 + k).rotation.x = (-swing if k == 0 else swing) if cargo == "" else -1.22
		if working:
			body.get_child(2 + k).rotation.x = -1.2 + .61 * sin(elapsed * 12)
	body.rotation.x = .36 * absf(sin(elapsed * 6)) if working else 0.
	for i in dots.size():
		var bead = dots[i]
		bead.visible = walking and (i + 1) * .51 < point.distance_to(goal)
		if bead.visible:
			bead.position = floor_point(point.move_toward(goal, (i + 1) * .51)) + Vector3.UP * .05
	var screen = game.cam.unproject_position(body.global_position)
	if (direction or walking) and not Rect2(350, 228, 685, 296).has_point(screen):
		game.center = game.center.lerp(body.global_position, 1 - exp(-delta * 6))


func overlay():
	var show = visible and not game.follow and not is_instance_valid(game.popup)
	objective.visible = show
	badge.visible = show
	var choices = options() if show else {}
	for key in buttons:
		if not choices.has(key):
			buttons[key].visible = false
	if not show:
		return
	var screen = game.cam.unproject_position(body.global_position + Vector3.UP * 2.46)
	badge.position = screen - Vector2(badge.size.x * .5, badge.size.y)
	badge.visible = Rect2(265, 139, 859, 440).encloses(badge.get_rect())
	if working:
		objective.text = (
			"Working   ·   %d%%"
			% mini(100, int(100 * elapsed / (1.0 if job in ["reap", "mill"] else .55)))
		)
	elif walking and job != "":
		objective.text = "On the way   /   " + choices.get(job, "Delivery")
	else:
		objective.text = (
			"3   /   Deliver flour"
			if cargo == "flour"
			else (
				"2   /   Mill your wheat"
				if cargo == "wheat"
				else (
					"1   /   Harvest wheat"
					if ripe()
					else "Regrows at dawn   ·   Day %d" % (game.rules.data.day + 2)
				)
			)
		)
	for id in choices:
		var b = buttons[id]
		b.text = choices[id]
		var pos = game.cam.unproject_position(global_position + SIGNS[id])
		b.position = pos - b.size * .5
		b.visible = Rect2(260, 137, 870, 448).encloses(b.get_rect()) and not working and job != id
		if b.visible and b.get_rect().intersects(badge.get_rect()):
			badge.visible = false
