extends RefCounted
## The player-facing reader. Plans are data only. Keep these checks aligned with
## Docs/MissionBuilder/plan.schema.json and check.py in the authoring workspace.
const Ops = preload("res://scripts/custom_missions/operations.gd")
const CATALOGUE = "res://data/ndiv_plan_kitayama.json"
const LIMITS = {"tsf": 16, "army": 128, "herd": 10000}
const MAX_BYTES = 1048576
const DIVE = "res://scripts/dive/insertion.gd"
var catalogue: Dictionary
var plan: Dictionary
var error = ""
var identifier = RegEx.create_from_string("^[a-z][a-z0-9_]{0,39}$")


# Launch mode belongs to the person playing. A delayed or reserve flight
# stays available for a later takeover without spawning early.
static func opening_flight(p: Dictionary) -> String:
	for id in p.start.takeover:
		var g = p.groups[id]
		if not g.get("reserve",false) and g.get("arrival_s",0) == 0:
			return id
	return ""


# The orbital sequence is authored for two four-ship sections. Editing
# down the flight leaves a playable ground start. Watch and trials skip it.
static func orbital(p: Dictionary, flight: String) -> bool:
	return flight != "" and p.start.get("insertion","ground")=="orbital" and p.groups[flight].count==8 and ResourceLoader.exists(DIVE)


static func lead(p: Dictionary, id: String) -> String:
	var name = p.groups[id].get("slots",{}).get("0",{}).get("pilot","").strip_edges()
	return (name if name else id + "-01").to_upper()


func read(path: String) -> bool:
	error = ""
	plan = {}
	catalogue = Mods.read_json(CATALOGUE)
	var file = FileAccess.open(path, FileAccess.READ)
	if not file:
		return fail("Cannot open the mission file.")
	if file.get_length() > MAX_BYTES + 262144:
		return fail("Mission files must be under 1 MiB.")
	return read_text(file.get_as_text())


func read_text(raw: String) -> bool:
	if raw.to_utf8_buffer().size()>MAX_BYTES+262144:
		return fail("Maximum size is 1 MiB.")
	raw = raw.trim_prefix("\ufeff")
	var json = JSON.new()
	if json.parse(raw) != OK:
		return fail("Line %d • %s" % [json.get_error_line(), json.get_error_message()])
	if not json.data is Dictionary:
		return fail("Expected a mission object.")
	if not unique_keys(raw):
		return false
	plan = json.data
	if plan.get("format")=="ndiv.package.1":
		if plan.size()!=2 or not plan.get("plan") is Dictionary:
			return fail("Expected a single mission package.")
		plan = plan.plan
		if JSON.stringify(plan,"\t",false).to_utf8_buffer().size()>MAX_BYTES:
			return fail("Packaged plan exceeds 1 MiB.")
	elif raw.to_utf8_buffer().size()>MAX_BYTES:
		return fail("Maximum size is 1 MiB.")
	return validate()


# Godot JSON silently replaces repeated group names. Compare decoded object
# keys, including escaped names, within each object in the original text.
func unique_keys(raw: String) -> bool:
	var tokens = RegEx.create_from_string('"(?:(?:\\\\.)|[^"\\\\])*"\\s*:?|[{}]')
	var stack = []
	for token in tokens.search_all(raw):
		var key = token.get_string()
		if key == "{":
			stack.append({})
		elif key == "}":
			stack.pop_back()
		elif key.ends_with(":") and stack:
			key = JSON.parse_string(key.trim_suffix(":"))
			if stack.back().has(key):
				return fail("Repeated key '%s'." % str(key).left(40))
			stack.back()[key] = true
	return true


func fail(message: String) -> bool:
	error = message
	return false


func fields(obj, required: Array, optional: Array, where: String) -> bool:
	if not obj is Dictionary:
		return fail(where + " must be an object.")
	for field in required:
		if not obj.has(field):
			return fail(where + " needs " + field + ".")
	for field in obj:
		if field not in required and field not in optional:
			return fail(where + " has an unknown field " + field.left(40) + ".")
	return true


func number(v, lo, hi) -> bool:
	return (v is float or v is int) and is_finite(v) and v >= lo and v <= hi


func whole(v, lo = 1, hi = 86400) -> bool:
	return number(v, lo, hi) and v == floor(v)


func valid_id(v) -> bool:
	return v is String and identifier.search(v) != null and v == v.strip_edges()


func location(v) -> bool:
	if v is Array:
		return v.size() == 2 and number(v[0], -Terrain.HALF, Terrain.HALF) and number(v[1], -Terrain.HALF, Terrain.HALF)
	return v is String and catalogue.locations.has(v)


func validate() -> bool:
	error = ""
	if not fields(plan, ["format", "title", "map", "seed", "groups", "start", "objectives"], ["events","briefing","beta_cap","supply"], "Plan"):
		return false
	if plan.format != "ndiv.plan.1" or not plan.map is String or not Ops.MAPS.has(plan.map):
		return fail("Choose a supported surface map and ndiv.plan.1 plan.")
	if catalogue.get("map")!=plan.map or "diamond" not in catalogue.rules.allied.formations:
		catalogue = Ops.catalogue(Mods.read_json(CATALOGUE),plan.map)
	if not plan.get("briefing","") is String or plan.get("briefing","").length()>500:
		return fail("Keep the briefing to 500 characters.")
	if not plan.title is String or plan.title.strip_edges() == "" or plan.title.length() > 100:
		return fail("Give the mission a title of 1–100 characters.")
	if not whole(plan.seed, 0, 2147483647):
		return fail("Seed must be an integer from 0 to 2147483647.")
	if not fields(plan.start, ["view", "takeover"], ["insertion"], "Start"):
		return false
	if plan.start.get("insertion","ground") not in ["ground","orbital"]:
		return fail("Choose ground or orbital insertion.")
	if plan.start.view != "spectator" or not plan.start.takeover is Array:
		return fail("Start in spectator view with a takeover list.")
	if not plan.groups is Dictionary or plan.groups.is_empty() or not plan.objectives is Array:
		return fail("Provide at least one group and an objectives list.")
	var capacity = 0
	var totals = {"tsf": 0, "army": 0, "herd": 0}
	for id in plan.groups:
		var g = plan.groups[id]
		if not valid_id(id):
			return fail("Group IDs use lower-case letters, digits and underscores.")
		if not fields(g, ["unit", "count", "at", "heading_deg", "formation", "orders"], ["arrival_s", "spacing_m", "width_m","reserve","lasers","slots","repeat_s","ramp"], id):
			return false
		if not g.unit is String or not catalogue.units.has(g.unit) or not location(g.at):
			return fail(id + " has an unknown unit or starting point.")
		var kind = catalogue.units[g.unit]["class"]
		var category = kind if kind in totals else "army"
		if kind == "tsf" and not MechModel.in_build(g.unit):
			return fail("This build lacks the " + g.unit + " model.")
		if not whole(g.count, 1, LIMITS[category] - totals[category]):
			return fail(id + " needs a positive count within the %d %s limit." % [LIMITS[category], category])
		totals[category] += int(g.count)
		if not whole(g.get("arrival_s", 0), 0) or not number(g.heading_deg, 0, 360) or g.heading_deg == 360:
			return fail(id + " has an invalid arrival or heading.")
		var rules = catalogue.rules[catalogue.units[g.unit].side]
		var size = "width_m" if kind == "herd" else "spacing_m"
		var limit = 8000 if kind == "herd" else 8000.0 / maxi(1, int(g.count) - 1)
		if g.formation not in rules.formations or g.has("width_m") == g.has("spacing_m") or not number(g.get(size), 0, limit) or g[size] <= 0:
			return fail(id + " needs a valid formation and positive " + size + " within 8 km.")
		if not Ops.check_group(self,id,g):
			return false
		if category=="herd":
			capacity += Ops.Waves.pool(g)
			if capacity>10000:
				return fail("All herd limits and reserved Laser-class slots must fit within the 10000 BETA pool.")
		if not g.orders is Array:
			return fail(id + " needs an orders list.")
		for i in g.orders.size():
			var o = g.orders[i]
			var where = "%s order %d" % [id, i + 1]
			if not o is Dictionary or o.get("do") not in rules.orders:
				return fail(where + " is unsupported.")
			if o.do == "hold":
				if o.size() != 1 or i != g.orders.size() - 1:
					return fail(where + " must be a final hold.")
			elif o.do == "wait":
				if o.size() != 2 or not whole(o.get("seconds")):
					return fail(where + " needs a duration in seconds.")
			else:
				if not fields(o, ["do", "to"], ["via"], where):
					return false
				if not location(o.to) or not o.get("via", []) is Array:
					return fail(where + " needs a valid destination and route.")
				for leg in o.get("via", []):
					if not location(leg):
						return fail(where + " contains an unknown waypoint.")
	if plan.has("supply"):
		if not fields(plan.supply,["at","interval_s"],[],"Supply"):
			return false
		if not plan.supply.at is Array or not location(plan.supply.at) or not whole(plan.supply.interval_s,60,86400):
			return fail("Choose a supply drop point on the map and an interval of 60–86400 seconds.")
		for axis in plan.supply.at:
			if absf(axis)>Terrain.HALF-80:
				return fail("Leave 80 m around the drop zone for incoming rockets.")
	if plan.has("beta_cap") and not whole(plan.beta_cap,maxi(1,totals.herd),10000):
		return fail("Battlefield max alive must allow every group's starting count, including reserves, up to 10000.")
	var seen = {}
	for id in plan.start.takeover:
		if not valid_id(id) or seen.has(id) or not plan.groups.has(id) or catalogue.units[plan.groups[id].unit]["class"] != "tsf":
			return fail("Takeover must list distinct F-4 or F-15 groups.")
		seen[id] = true
	seen.clear()
	for o in plan.objectives:
		if not fields(o, ["id", "group", "type", "min_alive", "seconds"], [], "Objective"):
			return false
		if not valid_id(o.id) or seen.has(o.id) or o.type != "protect" or not valid_id(o.group) or not plan.groups.has(o.group):
			return fail("Check objective IDs, protection type and group.")
		seen[o.id] = true
		var target = plan.groups[o.group]
		if target.get("reserve",false) or target.get("arrival_s", 0) != 0 or catalogue.units[target.unit].side != "allied" or not whole(o.min_alive, 1, int(target.count)) or not whole(o.seconds):
			return fail(o.id + " needs an allied group present at launch, a feasible minimum and a duration.")
	return Ops.check_events(self)
