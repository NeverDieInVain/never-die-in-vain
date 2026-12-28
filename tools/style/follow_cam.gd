extends Camera3D
## Captures (the Developer's clips of a wingmate's scripted moment, e.g. FIREFLIES' Morishita running dry):
## --follow-cam=CS[:back,up,side] keeps a camera on that pilot of the story flight, `back` m behind it, `up` m
## over it and `side` m to its right (default 70, 18, 35), looking at it, made current every frame (the
## game's own views give way). Added by Story.setup only when the argument is given; nothing otherwise.

var story
var cs := ""
var off := Vector3(35.0, 18.0, 70.0)
var _at := Vector3.INF


static func wanted() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--follow-cam="):
			return a.substr(13)
	return ""


func setup(s, spec: String) -> void:
	story = s
	cs = spec.get_slice(":", 0)
	if spec.contains(":"):
		var v := spec.get_slice(":", 1).split(",")
		if v.size() >= 3:
			off = Vector3(float(v[2]), float(v[1]), float(v[0]))
	fov = 60.0
	far = 30000.0
	near = 0.3
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(dt: float) -> void:
	if story == null:
		return
	var w = story.flight.get(cs)
	if w == null:
		for x in Game.wing:  # (another flight's machine: LASERJAGD's other flight, --follow-cam=21)
			if String(x.callsign) == cs and x.visible:
				w = x
	if w == null:
		return
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	var fwd: Vector3 = hv.normalized() if hv.length() > 3.0 else Basis(Vector3.UP, w.yaw) * Vector3(0, 0, -1)
	var right := Vector3(-fwd.z, 0, fwd.x)
	var want: Vector3 = w.pos - fwd * off.z + right * off.x + Vector3(0, off.y, 0)
	want.y = maxf(want.y, Terrain.height(want.x, want.z) + 4.0)
	_at = want if _at == Vector3.INF else _at.lerp(want, minf(dt * 3.0, 1.0))
	global_position = Game.to_render(_at)
	look_at(Game.to_render(w.pos + Vector3(0, 8.0, 0)))
	current = true
