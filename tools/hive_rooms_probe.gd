extends Node
## Every chamber and passage of a Hive: how high and how wide it is where a big BETA would stand (rays), and which of them the nav lets
## a Destroyer-class (group 1) into. HIVEROOM lines. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/hive_rooms_probe.tscn -- --debug-scene=hive_spire_solo --invuln

var t := 0.0
var done := false


func _ready() -> void:
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	tr.root.add_child((get_script() as GDScript).new())
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _room(sp, f: Vector3) -> String:
	var c := f + Vector3(0, 12, 0)
	var up: Vector3 = sp.ray(c, c + Vector3(0, 400, 0))
	var h := (up.y - f.y) if up.is_finite() else 412.0
	var out := []
	for y in [6.0, 30.0, 55.0]:
		var o := f + Vector3(0, y, 0)
		var least := 999.0
		if y > h - 2.0:
			out.append("-")
			continue
		for q in 24:
			var d := Vector3.FORWARD.rotated(Vector3.UP, q * TAU / 24.0)
			var x: Vector3 = sp.ray(o, o + d * 400.0)
			if x.is_finite():
				least = minf(least, x.distance_to(o))
		out.append("%.0f" % least)
	return "high %4.0f, clear round it at 6/30/55 m: %s" % [h, " / ".join(out)]


func _physics_process(dt: float) -> void:
	if done or get_tree().current_scene == self or Game.player == null or TunnelSwarm.live == null:
		return
	t += dt
	if t < 3.0:
		return
	done = true
	var nav := TunnelSwarm.live.nav
	var sp = Terrain.interior
	for v in nav.vp.size():
		var es := []
		for j in range(nav.adj0[v], nav.adj0[v + 1]):
			es.append("%d%s" % [nav.adje[j], "" if nav.allowed(nav.adje[j], 1) else "x"])
		print("HIVEROOM vertex %d chamber %d at %s: %s, edges %s" % [v, nav.vnode[v], nav.vp[v].round(), _room(sp, nav.vp[v]), es])
	for e in nav.ea.size():
		var least_h := 999.0
		var least_w := 999.0
		var most := ""
		var most_h := 0.0
		for i in range(nav.ep0[e], nav.ep0[e + 1]):
			var f: Vector3 = nav.pp[i]
			f.y = sp.floor_at(f + Vector3(0, 3, 0))
			var c := f + Vector3(0, 10, 0)
			var u: Vector3 = sp.ray(c, c + Vector3(0, 400, 0))
			var h := (u.y - f.y) if u.is_finite() else 410.0
			least_h = minf(least_h, h)
			for q in 12:
				var d := Vector3.FORWARD.rotated(Vector3.UP, q * TAU / 12.0)
				var x: Vector3 = sp.ray(c, c + d * 200.0)
				if x.is_finite():
					least_w = minf(least_w, x.distance_to(c))
			if h > most_h:
				most_h = h
				most = "%s %s" % [f.round(), _room(sp, f)]
		print("HIVEROOM edge %d type %d size %d %s-%s %.0f m, D %s: least high %.0f, least wide %.0f; highest %s" % [e, nav.et[e], nav.esize[e], nav.ea[e], nav.eb[e], nav.elen[e],
			nav.allowed(e, 1), least_h, least_w, most])
	get_tree().quit()
