extends RefCounted
## A plan is always plain JSON data. View state, the save path and history are
## kept separately, including across a test flight.
const Ops = preload("res://scripts/custom_missions/operations.gd")
const Reader = preload("res://scripts/custom_missions/plan.gd")
const FOLDER = "user://missions"
const HISTORY = 50
const LABELS = {"f4":"F-4", "f15":"F-15", "a10":"A-10", "mbt":"Type 9X", "beta_mixed":"BETA"}
var reader = Reader.new()
var plan: Dictionary
var selected = ""
var path = ""
var saved = ""
var past = []
var future = []
var issue = ""


static func folder() -> String:
	var dir = ProjectSettings.globalize_path(FOLDER)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


func _init():
	reader.catalogue = Mods.read_json(Reader.CATALOGUE)
	reset({"format":"ndiv.plan.1", "map":"kitayama", "title":"Untitled mission", "seed":42,
		"start":{"view":"spectator", "takeover":[]}, "groups":{}, "objectives":[]})


func reset(data: Dictionary, filename = ""):
	plan = data.duplicate(true)
	reader.catalogue = Ops.catalogue(Mods.read_json(Reader.CATALOGUE),plan.map)
	# Give every via point an editable handle. Execution expands the same legs.
	for g in plan.groups.values():
		var commands = []
		for o in g.orders:
			for v in o.get("via", []):
				commands.append({"do":o.do, "to":v})
			o.erase("via")
			commands.append(o)
		g.orders = commands
	selected = plan.groups.keys().front() if not plan.groups.is_empty() else ""
	path = filename if filename.get_extension().to_lower()=="json" and filename.get_base_dir().simplify_path() == folder().simplify_path() else ""
	saved = encode()
	past.clear()
	future.clear()


func encode() -> String:
	return JSON.stringify(plan, "\t", false) + "\n"


func check() -> bool:
	reader.plan = plan
	issue = ""
	if plan.groups.is_empty():
		issue = "Choose a unit on the left, then click the map to place it."
	elif not reader.validate():
		issue = reader.error
	elif encode().to_utf8_buffer().size() > Reader.MAX_BYTES:
		issue = "This plan exceeds the 1 MiB mission limit."
	return issue.is_empty()


func suggest() -> String:
	var base = plan.title.strip_edges().validate_filename().left(60).strip_edges()
	var file = folder().path_join("NDIV - " + base)
	var name = file + ".json"
	var n = 2
	while FileAccess.file_exists(name):
		name = "%s (%d).json" % [file, n]
		n += 1
	return name


func save_as(file: String) -> bool:
	if not check():
		return false
	if file.get_extension().to_lower() != "json":
		issue = "Choose a .json filename."
		return false
	var text = encode()
	issue = write_file(file,text)
	if issue:
		return false
	path = file
	saved = text
	return true


static func write_file(file,text):
	var tmp = file + ".%d.tmp" % Time.get_ticks_usec()
	var out = FileAccess.open(tmp, FileAccess.WRITE)
	if not out:
		return "Can't write here. Choose a different folder with Save as."
	out.store_string(text)
	out.flush()
	var ok = out.get_error() == OK
	out.close()
	# Check the entire temporary file before replacing an existing mission.
	if not ok or FileAccess.get_file_as_string(tmp) != text or DirAccess.rename_absolute(tmp, file) != OK:
		DirAccess.remove_absolute(tmp)
		return "Save failed. Check the folder and free space."
	return ""


func snapshot() -> Dictionary:
	return {"plan":plan.duplicate(true), "selected":selected}


func record(before: Dictionary):
	if before.plan == plan:
		return
	past.append(before)
	if past.size() > HISTORY:
		past.pop_front()
	future.clear()


func undo(redo: bool):
	var src = future if redo else past
	if src.is_empty():
		return
	var dest = past if redo else future
	dest.append(snapshot())
	var state = src.pop_back()
	selected = state.selected
	plan = state.plan


func point(mark) -> Vector2:
	var v = mark if mark is Array else reader.catalogue.locations[mark].m
	return Vector2(v[0], v[1])


func coords(p: Vector2) -> Array:
	return [roundi(p.x), roundi(p.y)]


func current() -> Dictionary:
	return plan.groups.get(selected, {})


func unit(g):
	return reader.catalogue.units[g.unit]


func unique(prefix, ids):
	var n = 1
	while "%s_%02d" % [prefix, n] in ids:
		n += 1
	return "%s_%02d" % [prefix, n]


func place(kind, at):
	var before = snapshot()
	var herd = kind == "beta_mixed"
	var tsf = reader.catalogue.units[kind]["class"] == "tsf"
	selected = unique("herd" if herd else kind, plan.groups)
	var g = {"unit":kind, "at":coords(at), "count":80 if herd else (2 if tsf else 4),
		"heading_deg":180 if herd else 0, "formation":"front" if herd else "line", "orders":[]}
	g["width_m" if herd else "spacing_m"] = 400 if herd else 60
	plan.groups[selected] = g
	if tsf:
		plan.start.takeover.append(selected)
	record(before)


func remove():
	if not current():
		return
	var before = snapshot()
	plan.groups.erase(selected)
	if plan.has("events"):
		var keep = {}
		for e in plan.events:
			if selected not in [e.get("source"), e.get("target")] and (not e.has("after") or keep.has(e.after)):
				keep[e.id] = true
		plan.events = plan.events.filter(func(e): return keep.has(e.id))
	plan.start.takeover.erase(selected)
	plan.objectives = plan.objectives.filter(func(o): return o.group != selected)
	selected = ""
	record(before)


func rename(value: String) -> bool:
	var id = value.strip_edges().to_lower().replace(" ", "_").replace("-", "_")
	if id == selected:
		return true
	if not reader.valid_id(id) or plan.groups.has(id):
		return false
	var before = snapshot()
	var groups = {}
	for k in plan.groups:
		groups[id if k == selected else k] = plan.groups[k]
	plan.groups = groups
	var i = plan.start.takeover.find(selected)
	if i >= 0:
		plan.start.takeover[i] = id
	for o in plan.objectives:
		if o.group == selected:
			o.group = id
	for e in plan.get("events",[]):
		for key in ["source","target"]:
			if e.get(key)==selected:
				e[key] = id
	selected = id
	record(before)
	return true


func protect():
	var before = snapshot()
	var ids = plan.objectives.map(func(o): return o.id)
	plan.objectives.append({"id":unique("protect", ids), "type":"protect", "group":selected, "min_alive":1, "seconds":180})
	record(before)


func append_orders(items):
	var orders = current().orders
	var before = snapshot()
	var held = not orders.is_empty() and orders.back().do == "hold"
	if held:
		orders.pop_back()
	orders.append_array(items)
	if held and orders.back().do != "hold":
		orders.append({"do":"hold"})
	record(before)
