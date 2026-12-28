extends "res://scripts/custom_missions/operation_map.gd"
## A TEST RUN'S MAP (test_run.gd's, M while watching): the MISSION BUILDER's own map with the mission running on it. The
## places are the plan's, as EDIT MAP draws them (spawn points, defences, command posts, units still to come: dashed); what
## moves is live: the BETA as the tactical map draws them (RadarPlot's picture, each herd's outline and its way), the big
## strains, the allied groups with how many are left, the TSFs, and the camera with the way it looks. Unlike a pilot's map it
## shows everything, reported or not: it's for whoever made the mission.
## Mouse: a click on something follows it, a click on the ground sends the camera there; drag to pan; the wheel zooms.

signal follow(what: String, where: Callable)  # (where() -> its place now, Vector3.INF once it's gone)
signal go(at: Vector2)

const REDRAW := 0.1
const STILL := ["defence", "spawn", "fcp", "respawn", "pod_drop", "start", "farp", "supply"]  # (the plan's kinds that never move)

var plan: Array = []  # the builder's own items, as placed
var unit_names := {}
var gone := {}  # ids of the plan's units that are on the map now (their dashed mark goes)
var points: Array = []  # [[Vector2, r, fired, "2"], ...]: the events' points
var targets: Array = []  # [[Vector2, name, Callable], ...]: what a click can follow
var eye := Vector3.ZERO
var eye_yaw := 0.0
var _live_t := 0.0
var _moved_px := 0.0


func _ready() -> void:
	super()
	hud = main.hud  # (TacMap's herds and TSFs read the HUD's radar and names)
	_herd = Control.new()
	_herd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_herd.show_behind_parent = true
	_herd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_herd_mat.shader = MASS_SHADER
	_herd.material = _herd_mat
	_herd.draw.connect(_draw_herd)
	_herd.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_herd)
	_herd_mat.set_shader_parameter("cell", RadarPlot.CELL)
	_herd_mat.set_shader_parameter("mass_col", Color(0.95, 0.14, 0.1, 1.0))
	_herd_mat.set_shader_parameter("mass_a", 0.8)
	_herd_mat.set_shader_parameter("dot_col", Color(1.0, 0.3, 0.22))
	project()


func project() -> void:
	super()
	if _herd == null:
		return
	_herd_mat.set_shader_parameter("centre", size * 0.5)
	_herd_mat.set_shader_parameter("dot_px", 1.8 * _ui)
	_herd_mat.set_shader_parameter("me", view)
	_herd_mat.set_shader_parameter("linear_px", 1.0 / mpx)
	_herd.queue_redraw()


## The mission as it stands, every REDRAW s while it's up (test_run.gd calls it: the map runs while the mission's stopped).
func live(dt: float) -> void:
	_live_t += dt
	if _live_t < REDRAW:
		return
	_live_t = 0.0
	targets.clear()
	var out := []
	var on_map := {}
	if Game.allies != null:
		for g in Game.allies.groups:
			var at := Vector3.ZERO
			var n := 0
			for u in g["units"]:
				if u.alive:
					at += u.pos
					n += 1
			var nm := String(g["name"])
			on_map[nm.trim_prefix("op_")] = true
			on_map["ally:" + nm] = true
			if n == 0:
				continue
			at /= n
			var here := Vector2(at.x, at.z)
			var all: int = g["units"].size()
			var label := String(unit_names.get(nm, nm.trim_prefix("op_").replace("_", " ").to_upper()))
			out.append({"id": "live:" + nm, "kind": "ally", "at": here, "name": label, "sub": "" if n == all else "%d OF %d LEFT" % [n, all],
				"mine": nm.begins_with("op_"), "type": String(g["units"][0].type), "count": n, "face": null})
			targets.append([here, label, _group_at.bind(g)])
	var tf = main.story.ss.fight if main.story != null and main.story.ss != null else null
	for g in (tf.gs if tf != null and tf.own else []):
		if g.here:
			on_map[String(g.id).trim_prefix("op_")] = true
		var up: Array = tf._of(g)
		if up.is_empty():
			continue
		var mid := Vector2.ZERO
		for w in up:
			mid += Vector2(w.pos.x, w.pos.z)
			targets.append([Vector2(w.pos.x, w.pos.z), "ENEMY TSF", _thing_at.bind(w)])
		out.append({"id": "live:" + String(g.id), "kind": "enemy_tsf", "at": mid / up.size(), "name": String(unit_names.get(g.id, "ENEMY TSFs")),
			"sub": "" if up.size() == int(g.room) else "%d OF %d LEFT" % [up.size(), g.room], "mine": true, "count": up.size(), "face": null})
	var late: Dictionary = main.story._advancing if main.story != null and main.story.get("_advancing") is Dictionary else {}
	for it in plan:
		var id := String(it["id"])
		if STILL.has(it["kind"]) or (bool(it.get("reserve", false)) and not on_map.has(id) and not _out(id, late)):
			out.append(it)
	for hl in HeavyLaser.all:
		if is_instance_valid(hl) and hl.state != "dead":
			_big(out, "HEAVY LASER-CLASS", "heavy", hl)
	for f in FortClass.all:
		if is_instance_valid(f) and f.get("dead") != true:
			_big(out, _big_name(f, "FORT-CLASS"), "big" if f.has_meta("big_beta") else "fort", f)
	for l in [BigCreature.all, AlphaTank.all, Reaver.all]:
		for c in l:
			if is_instance_valid(c) and c.has_meta("big_beta") and not c.dead:
				_big(out, _big_name(c, "BIG BETA"), "big", c)
	_laser_groups(out)
	for w in ([main.player] + Game.wing):
		if is_instance_valid(w) and w.alive and not (w is Wingman and w.hostile):  # (theirs: above)
			var who := "YOUR TSF" if w == main.player else String(w.callsign)
			targets.append([Vector2(w.pos.x, w.pos.z), who, _thing_at.bind(w)])
	if main.swarm != null:
		for b in main.swarm.blobs:
			if not b.get("asleep", false) and not b.get("hidden", false):
				targets.append([Vector2(b["pos"].x, b["pos"].z), "BETA", _herd_at.bind(b)])
	items = out
	queue_redraw()
	_herd.queue_redraw()


## A placed reserve herd that has set off (its own story group's formation is awake).
func _out(id: String, _late: Dictionary) -> bool:
	if main.story == null or main.swarm == null:
		return false
	var g = main.story.groups.get("op_" + id)
	if g == null:
		return false
	for b in main.swarm.blobs:
		if int(b.get("nest", -1)) == int(g) and not b.get("asleep", false):
			return true
	return false


## A BIG BETA's own name (BetaBig puts its id on it).
func _big_name(who: Node, or_else: String) -> String:
	return String(BetaBig.get_def(String(who.get_meta("big_beta", ""))).get("name", or_else)).to_upper()


func _big(out: Array, nm: String, kind: String, who) -> void:
	var here := Vector2(who.pos.x, who.pos.z)
	out.append({"id": "live:%d" % who.get_instance_id(), "kind": kind, "at": here, "name": nm, "sub": "", "mine": true, "count": 1, "face": null})
	targets.append([here, nm, _thing_at.bind(who)])


## The Laser-class alive, a mark for each lot standing together.
func _laser_groups(out: Array) -> void:
	if main.swarm == null:
		return
	var lots := {}
	for c in main.swarm.lasers:
		if Swarm.balive(c):
			var p: Vector3 = Swarm.bpos(c)
			var k := Vector2i(roundi(p.x / 600.0), roundi(p.z / 600.0))
			var l: Array = lots.get_or_add(k, [0, Vector2.ZERO])
			l[0] += 1
			l[1] += Vector2(p.x, p.z)
	for k in lots:
		var here: Vector2 = lots[k][1] / float(lots[k][0])
		out.append({"id": "live:l%d_%d" % [k.x, k.y], "kind": "laser", "at": here, "name": "%d LASER-CLASS" % int(lots[k][0]), "sub": "", "mine": true, "count": int(lots[k][0]), "face": null})


func _group_at(g: Dictionary) -> Vector3:
	var at := Vector3.ZERO
	var n := 0
	for u in g["units"]:
		if u.alive:
			at += u.pos
			n += 1
	return at / n if n > 0 else Vector3.INF


func _thing_at(w) -> Vector3:
	if not is_instance_valid(w) or w.get("alive") == false or w.get("state") == "dead":
		return Vector3.INF
	return w.pos


func _herd_at(b: Dictionary) -> Vector3:
	for c in b["creatures"]:
		if Swarm.balive(c):
			return Vector3(b["pos"].x, Terrain.height(b["pos"].x, b["pos"].z), b["pos"].z)
	return Vector3.INF


# --- drawing ------------------------------------------------------------------------------------

func _draw() -> void:
	var u := _ui
	for pt in points:
		var q := _px(pt[0])
		var r := maxf(float(pt[1]) / _m_px, 6.0 * u)
		var col := Color(0.35, 1.0, 0.55, 0.45) if pt[2] else Color(AMBER, 0.9)
		var n := 48
		for k in n:
			if k % 2 == 0:
				draw_arc(q, r, TAU * k / n, TAU * (k + 1) / n, 4, col, 1.4 * u)
		_text(q + Vector2(-3 * u, -r - 4 * u), "EVENT " + String(pt[3]), 11, col, u)
	_herds(self, u)
	super()
	if main.player != null:
		_wing(self, u)
	_draw_eye(u)


## The camera: where it is and what it takes in.
func _draw_eye(u: float) -> void:
	var q := _px3(eye)
	var d := Vector2(-sin(eye_yaw), -cos(eye_yaw))
	var far := 46.0 * u
	var fan := PackedVector2Array([q, q + d.rotated(-0.55) * far, q + d.rotated(0.55) * far])
	draw_colored_polygon(fan, Color(AMBER, 0.16))
	draw_line(q, fan[1], Color(AMBER, 0.7), 1.2 * u)
	draw_line(q, fan[2], Color(AMBER, 0.7), 1.2 * u)
	draw_circle(q, 4.0 * u, AMBER)
	_text(q + Vector2(7, 14) * u, "CAMERA", 10, AMBER, u)


# --- the mouse ----------------------------------------------------------------------------------

func _near(p: Vector2) -> Array:
	var best := []
	var lim := pow(PICK_PX * _ui, 2.0)
	for t in targets:
		var d := _px(t[0]).distance_squared_to(p)
		if d <= lim:
			lim = d
			best = t
	return best


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover = event.position
		if _drag == "pan":
			_moved_px = maxf(_moved_px, hover.distance_to(_press))
			if _moved_px > DRAG_PX * _ui:
				view = _origin - (hover - _press) * mpx
				project()
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not _near(hover).is_empty() else Control.CURSOR_CROSS
		return
	if not event is InputEventMouseButton:
		return
	accept_event()
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				zoom(0.84 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.19, event.position)
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				_drag = "pan"
				_origin = view
				_press = event.position
				_moved_px = 0.0
			else:
				_drag = ""
				if event.button_index != MOUSE_BUTTON_LEFT or _moved_px > DRAG_PX * _ui:
					return
				var t := _near(event.position)
				if not t.is_empty():
					follow.emit(String(t[1]), t[2])
				else:
					var w := world(event.position)
					if absf(w.x) < HALF_PLAY and absf(w.y) < HALF_PLAY:
						go.emit(w)
