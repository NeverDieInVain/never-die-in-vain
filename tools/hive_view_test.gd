extends Node
## What's seen of a Hive (Hive review 2026-12-26): its BETA on the radar, the third-person, spectator and free cameras this side of the rock,
## the marker's distance down to it, a guest's own false kill undone. HIVEVIEW lines, PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/hive_view_test.tscn -- --debug-scene=hive_voxel_fight --invuln

var t := 0.0
var p: PilotMech
var fails := 0
var spots: Array = []
var k := 0
var inside := 0
var short := 0
var n := 0
var st := 0
var most := 0


func _ready() -> void:
	process_priority = 1000
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	tr.root.add_child((get_script() as GDScript).new())
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _row(ok: bool, what: String, note: String) -> void:
	fails += 0 if ok else 1
	print("HIVEVIEW %s %-9s %s" % ["ok " if ok else "BAD", what, note])


func _process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or TunnelSwarm.live == null:
		return
	t += dt
	p = Game.player
	var ts := TunnelSwarm.live
	var m = ts.m
	var sp = Terrain.interior
	if t < 14.0:
		most = maxi(most, m.hud.radar.dot_n)
		if t > 12.0:  # (down among them)
			for q in ts.n:
				if ts.alive[q] != 0 and ts.released[q] != 0 and ts.nav.a_mode[q] == TunnelNav.M_EDGE:
					p.pos = ts.nav.a_pos[q]
					break
		return
	match st:
		0:
			_row(most > 5, "radar", "%d dots at the most, %d BETA in" % [most, ts.alive_in()])
			var d: float = p.pos.distance_to(m.hud.waypoint)
			_row(absf(m.hud._mk_d - d) < 15.0, "marker", "%.0f m on the HUD, %.0f m there" % [m.hud._mk_d, d])
			for arr in [ts._seen_t, ts._tgt, ts._tvel, ts._tup, ts._tfwd]:
				arr.resize(ts.n)
			ts.authority = false
			var i := -1
			for q in ts.n:
				if ts.alive[q] != 0 and ts.released[q] != 0 and ts.nav.a_mode[q] != TunnelNav.M_OFF and ts.is_l[q] == 0:
					i = q
					break
			var pk := ts.snapshot_packets(ts.nav.a_pos[i])
			ts._die(i)
			ts.apply_snapshot(pk[0])
			var early := ts.alive[i]
			ts._dead_t[i] = ts._t - 2.0
			ts.apply_snapshot(pk[0])
			_row(early == 0 and ts.alive[i] == 1, "falsekill", "dead here %s at once, back after 2 s %s" % [early == 0, ts.alive[i] == 1])
			ts.authority = true
			if not m.chase:
				m._toggle_chase()
			for v in range(0, ts.nav.vp.size()):
				var a: Vector3 = ts.nav.vp[v]
				if sp.is_free(a + Vector3(0, 8, 0)):
					spots.append(a)
			st = 1
			t = 20.0
		1:
			if k > 0 and k % 4 == 3:
				var c: Vector3 = m.chase_cam.global_position + Game.origin
				var mid := p.pos + Vector3(0, 8, 0)
				n += 1
				inside += 0 if sp.is_free(c) else 1
				short += 1 if c.distance_to(mid) < 30.0 else 0
			if k / 4 >= mini(spots.size(), 90):
				_row(inside * 50 <= n, "chase", "%d of %d places with the camera in the rock (drawn in at %d)" % [inside, n, short])
				inside = 0
				n = 0
				for a in spots:
					for yaw in 6:
						var from: Vector3 = a + Vector3(0, 8, 0)
						var e := Terrain.cam_fix(from, from + Basis(Vector3.UP, yaw * TAU / 6.0) * Vector3(0, 6, 60))
						n += 1
						inside += 0 if sp.is_free(e) else 1
				_row(inside * 50 <= n, "others", "%d of %d views from in the rock" % [inside, n])
				print("HIVEVIEW %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
				get_tree().quit()
				return
			if k % 4 == 0:
				p.pos = spots[(k / 4) * spots.size() / mini(spots.size(), 90) % spots.size()]
				p.vel = Vector3.ZERO
				p.yaw = float(k) * 0.7
			k += 1
