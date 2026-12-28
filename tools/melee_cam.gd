class_name MeleeCam
extends Node
## Tests / review clips (--melee-cam[=slot]): the chase camera taken off the player and put beside the AI melee
## (MeleeAI): the pilot in `slot` (else the first engaged) and what it's fighting, framed from the side, with a
## caption (each fighter's class / style and their tally). DebugScenes.attach adds it.

var m  # main.gd
var slot := -1
var _eye := Vector3.INF
var _at := Vector3.INF
var _lbl: Label
var _side := 1.0
var _title := ""


func _init(p_main, p_slot := -1, title := "") -> void:
	m = p_main
	slot = p_slot
	_title = title
	process_priority = 10000
	name = "MeleeCam"


func _ready() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 90
	add_child(cl)
	_lbl = Label.new()
	_lbl.position = Vector2(24, 18)
	_lbl.add_theme_font_size_override("font_size", 22)
	_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_lbl.add_theme_constant_override("outline_size", 6)
	cl.add_child(_lbl)


func _who() -> MeleeAI:
	var best: MeleeAI = null
	for a in MeleeAI.all:
		if not is_instance_valid(a):
			continue
		if slot >= 0 and int(a.w.slot) == slot:
			return a
		if best == null or (a.engaged and not best.engaged):
			best = a
	return best


func _process(dt: float) -> void:
	var me := _who()
	if me == null or m.chase_cam == null:
		return
	if not m.chase:
		m._toggle_chase()
	var a: Vector3 = me.w.pos
	var b: Vector3 = me._foe_pos() if not me.foe.is_empty() else a + Basis(Vector3.UP, me.w.yaw) * Vector3(0, 0, -30)
	var crowd: Array = MeleeAI.all.filter(func(x): return is_instance_valid(x) and x.w.alive and (x.engaged or x.hostile) and x.act != "down")
	if slot < 0 and crowd.size() > 2:
		# (a flight fight: the whole melee in frame, its two furthest apart as the ends)
		var best := -1.0
		for i in crowd.size():
			for j in range(i + 1, crowd.size()):
				var dd: float = Vector2(crowd[i].w.pos.x - crowd[j].w.pos.x, crowd[i].w.pos.z - crowd[j].w.pos.z).length()
				if dd > best and dd < 400.0:
					best = dd
					a = crowd[i].w.pos
					b = crowd[j].w.pos
	var mid := (a + b) * 0.5 + Vector3(0, 9, 0)
	var ax := b - a
	ax.y = 0.0
	var sep := maxf(ax.length(), 20.0)
	var n := Vector3(-ax.z, 0, ax.x).normalized() if ax.length() > 1.0 else Vector3.RIGHT
	var dist := clampf(sep * 0.9 + 40.0, 55.0, 160.0)
	var want_eye := mid + n * dist * _side + Vector3(0, 14.0 + dist * 0.12, 0)
	if _eye == Vector3.INF:
		_eye = want_eye
		_at = mid
	var k := minf(dt * 1.6, 1.0)
	_eye = _eye.lerp(want_eye, k)
	_at = _at.lerp(mid, minf(dt * 3.0, 1.0))
	var gy := Terrain.height(_eye.x, _eye.z) + 6.0
	_eye.y = maxf(_eye.y, gy)
	var o: Vector3 = Game.origin
	m.chase_cam.global_transform = Transform3D(Basis.looking_at(_at - _eye, Vector3.UP), _eye - o)
	m.chase_cam.fov = 55.0
	var lines := [_title] if _title != "" else []
	for x in MeleeAI.all:
		if not is_instance_valid(x):
			continue
		var st: Dictionary = MeleeAI.stats.get(String(x.w.callsign), {})
		lines.append("%s %s%s%s  %s/%s  cuts %d  hits %d  whiffs %d  parries %d  blocks %d  %s" % [
			"ENEMY" if x.hostile else String(x.w.callsign), x.cls,
			" (%s)" % PilotRanks.ace_style_name(x.style) if x.style != "" else "", "",
			x.mode if x.mode != "" else "-", x.act if x.act != "" else "-",
			int(st.get("cuts", 0)), int(st.get("hits", 0)), int(st.get("whiffs", 0)), int(st.get("parries", 0)), int(st.get("blocks", 0)),
			("hp %.0f" % x.hp) if x.hostile else ("torso %.0f" % float(x.w.parts["torso"])) + (" KIA" if not x.w.alive else "")])
	_lbl.text = "\n".join(lines)
