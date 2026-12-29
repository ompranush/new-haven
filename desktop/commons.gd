extends RefCounted
# Shared settlement resources. Rust owns the residents and river.
const ACTIONS = {
	"grain": ["Buy grain", "12 gold", "Add 10 grain to this granary."],
	"send": ["Send by river", "6 grain", "Send six grain to the next town downstream."],
	"field": ["Plant a field", "24 gold", "Grow three extra grain each dawn. Two fields per town."],
	"repair": ["Repair mill", "14 gold", "Restore four grain per day after flood damage."],
	"canal": ["Dig a canal", "22 gold", "Bring one more water to this town and increase yields."],
	"dam": ["Build dam", "16 gold", "Divert one water from every downstream settlement."],
	"open": ["Open gates", "Free", "Remove this town's dams and restore flow downstream."],
	"tax":
	["Change levy", "Policy", "Cycle between zero, one and two coins per resident each dawn."],
	"relief": ["Pay relief", "12 gold", "Divide twelve gold between the local households."],
	"festival": ["Hold a feast", "5 grain", "Build mutual trust and gain two grace."],
	"rain": ["Call rain", "2 grace", "Add 3 water here and downstream for two harvests."],
	"flood": ["Flood", "1 grace", "Destroy grain and stop the mill until it is repaired."],
	"bless": ["Bless harvest", "2 grace", "Grant 14 grain immediately."],
	"drought": ["Drought", "1 grace", "Dry the fields here and downstream for two harvests."],
	"strike":
	["Break dam", "1 grace", "Destroy the local dam and draw protests against the mayor."],
	"elect":
	["Call election", "2 grace", "Elect the most trusted, influential local resident immediately."],
	"recruit":
	["Invite settlers", "18 gold", "Settle a new household here. Requires six stored grain."],
	"gift": ["Patronage", "1 grace", "Give the selected resident twenty coins."],
	"petition": ["Defer vote", "Free", "Leave this petition to the council."]
}
var data = {}


func reset(w):
	data = {
		"gold": 72,
		"stock": [18, 14, 13, 10, 5],
		"fields": [0, 0, 0, 0, 0],
		"broken": [false, false, false, false, true],
		"weather": [0, 0, 0, 0, 0],
		"levy": 1,
		"feed": [],
		"day": int(w.round / 3),
		"base": int(w.round / 3),
		"score": 0,
		"hungry": 0,
		"season": 1,
		"chosen": 0,
		"last": ""
	}
	record("Crisis", "Water's mill has stopped. Repair it or ship grain downstream.", 4)
	record("Council", "Keep all five towns fed for six dawns. The treasury holds 72 gold.", -1)


func record(category, text, town, person = -1):
	data.feed.push_front(
		{"day": data.day + 1, "kind": category, "text": text, "town": town, "person": person}
	)
	if data.feed.size() > 65:
		data.feed.pop_back()


func ids(w, town):
	var out = []
	for i in w.people.size():
		if int(w.people[i].town) == town:
			out.append(i)
	return out


func flow(w):
	var remaining = 6 if int(data.day) % 6 >= 4 else 9
	for i in 5:
		var town = w.towns[i]
		town.water = clampi(
			remaining + int(town.dam + town.canals) + int(sign(data.weather[i])) * 3, 0, 12
		)
		remaining -= int(town.dam)


func yield_at(w, i):
	return (
		int(w.towns[i].water)
		+ 3 * int(data.fields[i])
		- (4 if data.broken[i] else 0)
		- 2 * ids(w, i).size()
	)


func dawn(w):
	data.day = int(w.round / 3)
	flow(w)
	var hungry = []
	for i in 5:
		var town = w.towns[i]
		var net = yield_at(w, i)
		data.stock[i] = min(60, data.stock[i] + net)
		var shortage = data.stock[i] < 0
		if shortage:
			hungry.append(town.name)
			data.stock[i] = 0
			record("Crisis", town.name + " ran short of food. Households lost up to 4 coins.", i)
		for j in ids(w, i):
			var c = w.people[j]
			var levy = min(c.money, data.levy)
			c.money -= levy
			data.gold += levy
			if shortage:
				c.money = max(0, c.money - 4)
				c.party = true
				c.past.append("Food ran out on day %d. I joined the movement." % int(data.day + 1))
				if c.past.size() > 7:
					c.past.pop_front()
		data.weather[i] -= sign(data.weather[i])
	data.hungry = hungry.size()
	if hungry.is_empty():
		data.score += 1
	if data.day - data.base >= 6:
		data.last = "Season %d   ·   %d of 6 dawns fed" % [data.season, data.score]
		if data.score == 6:
			data.gold += 36
			data.last += "   ·   +36 gold"
		record("Season", data.last, -1)
		data.base = data.day
		data.season += 1
		data.score = 0
		var struck = (int(data.day / 6) + 1) % 5
		data.broken[struck] = true
		record("Crisis", w.towns[struck].name + " needs mill repairs after the storm.", struck)
	flow(w)


func track(w, previous, focus):
	if w.meeting:
		var priority = [focus]
		for i in w.people.size():
			var c = w.people[i]
			if (
				i != focus
				and (c.action in ["Swindle", "Dam", "Invest", "Irrigate", "Collect"] or c.custom)
			):
				priority.append(i)
		priority.reverse()
		for i in priority:
			var c = w.people[i]
			record("Citizen", c.name + " · " + c.result, int(c.town), i)
	else:
		if int(w.round) % 3 == 0:
			dawn(w)
		for n in w.news:
			if not previous.news.has(n):
				record("Council", n, -1)
		if w.crisis != "" and previous.crisis == "":
			record("Vote", w.crisis, -1)


func blocked(w, i, key):
	if not ACTIONS.has(key) or i < 0 or i >= 5:
		return "Unknown action"
	var fee = ACTIONS[key][1]
	if fee.ends_with("gold") and data.gold < int(fee.get_slice(" ", 0)):
		return "Treasury needs " + fee
	if fee.ends_with("grain") and data.stock[i] < int(fee.get_slice(" ", 0)):
		return "Store at least " + fee
	if fee.ends_with("grace") and w.grace < int(fee.get_slice(" ", 0)):
		return "Wait for " + fee + " at dawn"
	if key in ["send", "dam"] and i == 4:
		return "Water is the last town downstream"
	if key == "send" and data.stock[i + 1] > 54:
		return "Downstream granary is nearly full"
	if key == "field" and data.fields[i] >= 2:
		return "Both plots are planted"
	if key == "repair" and not data.broken[i]:
		return "Mill already running"
	if key == "dam" and w.towns[i].dam >= 3:
		return "The dam is at capacity"
	if key == "canal" and w.towns[i].canals >= 6:
		return "All six channels are open"
	if key in ["open", "strike"] and w.towns[i].dam == 0:
		return "No dam here"
	if key == "recruit" and ids(w, i).size() >= 6:
		return "All six homes are occupied"
	if key == "recruit" and data.stock[i] < 6:
		return "New settlers need six grain"
	if key in ["grain", "bless"] and data.stock[i] >= 60:
		return "Granary full"
	if key == "festival" and w.grace >= 6:
		return "Grace at capacity"
	return ""


func apply(w, i, key, who):
	var fee = ACTIONS[key][1]
	var cost = int(fee.get_slice(" ", 0))
	if fee.ends_with("gold"):
		data.gold -= cost
	if fee.ends_with("grace"):
		w.grace -= cost
	if fee.ends_with("grain"):
		data.stock[i] -= cost
	var town = w.towns[i]
	var msg = ""
	var locals = ids(w, i)
	match key:
		"grain", "bless":
			var amount = min(60 - data.stock[i], 10 if key == "grain" else 14)
			data.stock[i] += amount
			msg = "+%d grain" % amount
		"repair":
			data.broken[i] = false
			msg = "Mill restored. +4 grain per dawn"
		"field":
			data.fields[i] += 1
			msg = "New field. +3 grain per dawn"
		"canal":
			town.canals += 1
			msg = "Channel opened"
		"dam":
			town.dam += 1
			msg = "Water diverted from downstream"
		"open", "strike":
			town.dam = 0
			if key == "strike":
				w.people[town.leader].voice = max(0, w.people[town.leader].voice - 5)
			msg = "The river runs freely"
		"rain", "drought":
			for j in range(i, 5):
				data.weather[j] = 2 if key == "rain" else -2
			msg = "Weather shifted for two harvests"
		"flood":
			data.stock[i] = max(0, data.stock[i] - 8)
			data.broken[i] = true
			data.weather[i] = 1
			msg = "Mill disabled. Crops washed away"
		"send":
			data.stock[i + 1] += 6
			msg = "Six grain delivered to " + w.towns[i + 1].name
		"tax":
			data.levy = (int(data.levy) + 1) % 3
			msg = "Valley levy now %d per resident" % data.levy
		"relief":
			for j in 12:
				w.people[locals[j % locals.size()]].money += 1
			msg = "Shared 12 coins among households"
		"festival":
			w.grace = min(6, w.grace + 2)
			for a in locals:
				for b in locals:
					if a != b:
						w.people[a].ally[b] = min(9, w.people[a].ally[b] + 1)
			msg = "Neighbours gained trust and grace"
		"elect":
			var high = -1000
			for a in locals:
				var votes = w.people[a].voice
				for b in locals:
					votes += w.people[b].ally[a]
				if votes > high:
					high = votes
					town.leader = a
			msg = w.people[town.leader].name + " won the election"
		"recruit":
			msg = w.people.back().name + " arrived at the village"
		"gift":
			w.people[who].money += 20
			msg = w.people[who].name + " received 20 coins"
	flow(w)
	record("Decree", town.name + " · " + msg, i)
	return msg
