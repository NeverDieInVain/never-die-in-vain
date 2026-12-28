extends RefCounted
## THE BETA A BIG BETA LETS OUT (BetaBig's tunneler). The swarm makes every BETA of a mission at its start, none later, so these are
## formations of the mission's own, asleep till they're let out. A base that needs some has
##   static func mod_reserve(d: Dictionary, at: Vector3, id: int, room: int) -> Array     formations as a mission's; at most room BETA
## and finds them by their "nest". main.gd calls begin just before it makes the swarm and end just after; in between
## SortieGen.load_mission, which the swarm reads its formations from, gives the mission with them in (with). Every machine makes the
## same list from the same mission. A mission without such a big BETA goes through untouched.

const MOST := 1200  # BETA held for all of a mission's big ones together

static var _forms: Array = []


static func begin(mission: Dictionary) -> Dictionary:
	_forms = []
	var add: Array = []
	var room := MOST
	for w in _wanted(mission):
		var d := BetaBig.get_def(String(w[0]))
		if d.is_empty():
			continue
		var sc: GDScript = load(BetaBig.BASES[d["base"]])
		if not sc.get_script_method_list().any(func(f): return f["name"] == "mod_reserve"):
			continue
		for f in sc.mod_reserve(d, w[1], int(w[2]), room):
			room -= int(f["count"])
			add.append(f)
	if add.is_empty():
		return mission
	# (before the last one: "the main herd" is the last formation, main_core.gd)
	var forms: Array = (mission["formations"] if mission.get("formations") is Array else Swarm.FORMATIONS).duplicate()
	var last: Array = [forms.pop_back()] if not forms.is_empty() else []
	_forms = forms + add + last
	print("BIG BETA: %d formations held in reserve, %d BETA" % [add.size(), MOST - room])
	var out := mission.duplicate()
	out["formations"] = _forms
	if is_same(DebugScenes._mission, mission):
		DebugScenes._mission = out  # (a debug scene's: the swarm reads that)
	return out


static func end() -> void:
	_forms = []


static func with(mission: Dictionary) -> Dictionary:
	if _forms.is_empty():
		return mission
	var out := mission.duplicate()
	out["formations"] = _forms
	return out


## [class, place, net id] of each this mission brings in: BetaBig.spawn_all's and from_args' numbering.
static func _wanted(mission: Dictionary) -> Array:
	var out: Array = []
	var l = mission.get("big_beta")
	if l != null and BetaBig.check(l) == "":
		for i in (l as Array).size():
			out.append([l[i]["class"], BetaBig._at(l[i]), i])
	var n := 100
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--big="):
			out.append([a.substr(6).get_slice(",", 0), Vector3.ZERO, n])
			n += 1
	return out
