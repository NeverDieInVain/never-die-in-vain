class_name DriftWatchTest
extends Node
## Test (--drift-watch, with --mission=hive_landing --beat=push_gate --auto=story --invuln): the wing round BEACHHEAD's
## DRIFT MOUTH (a gate with "style": "drift": tools/gen_hive.gd _drift_gate, the Developer 2026-11-04 "it messes AI
## pilots up"). Every 5 s a DRIFTWATCH line per flying mech: its distance from the gate point, along (al, + out of the
## mouth) and across, height over the ground, speed. A wingman FLAGGED (FAIL) when it spends 15 s running inside the bore (behind
## the face, in the notch under the roof); STILL lines (under 3 m/s within 400 m for 15 s) are only reported, a held
## firing post is still too (scripts/line_posts.gd). Quits after LIMIT s with
## DRIFTWATCH TEST PASS / FAIL.
## --drift-shot=DIR (windowed, short): also two stills of the mouth from the bench (a camera of its own, from 6 s)
## to DIR/drift_bench.png and DIR/drift_mouth.png, then quits.

const LIMIT := 300.0
const EVERY := 5.0
const FACE := 40.0  # (gen_hive's default: the face this far behind the gate point)
const BORE := 30.0  # (and the sealed bore's floor this deep behind it: further back is the hill's top)
const STUCK_T := 15.0

var m  # main.gd
var _t := 0.0
var _gate := Vector2.ZERO
var _out := Vector2.ZERO
var _still := {}  # slot -> s low and still or in the bore
var _flags := {}
var _ok := false
var _floor := 0.0
var _shot_dir := ""
var _shooting := false
var _solid_on := false


func setup(main_node) -> void:
	m = main_node
	for n in Terrain.points_by_role("gate"):
		var pt: Dictionary = Terrain.point(n)
		if String(pt.get("style", "")) == "drift":
			_gate = Vector2(float(pt["x"]), float(pt["z"]))
			_out = Vector2(float(pt["out"][0]), float(pt["out"][1]))
			_ok = true
			_floor = float(pt.get("mouth_y", 0.0))
			print("DRIFTWATCH gate %s at %.0f,%.0f out %.2f,%.2f floor %.1f" % [n, _gate.x, _gate.y, _out.x, _out.y, float(pt.get("mouth_y", 0.0))])
	if not _ok:
		print("DRIFTWATCH TEST FAIL: no drift gate on this zone")
		m.get_tree().quit()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--drift-shot="):
			_shot_dir = a.substr(13)
		elif a == "--drift-solid":
			_solid_on = true


## --drift-solid: the pieces are hard (the Developer 2026-11-04, "the rocks at the gate have no collision"): a mech
## (r 5, 18 m tall) stood on every piece box of the drift and of every burrow (data/hive_drift_boxes.json, turned as
## HiveSite places them) is pushed out (Props.collide), and walked / flown at the box from 40 m out it's blocked
## (Props.obstacle_top says it's there). DRIFTSOLID TEST PASS / FAIL, then quits.
func _solid() -> void:
	var boxes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HiveSite.PIECE_BOXES))
	var sites := []  # [key, at, yaw, name]
	for n in Terrain.points_by_role("gate"):
		var pt: Dictionary = Terrain.point(n)
		if String(pt.get("style", "")) == "drift":
			sites.append(["drift", Vector3(float(pt["x"]), float(pt["mouth_y"]), float(pt["z"])),
				HiveSite.mi_yaw(Vector2(float(pt["out"][0]), float(pt["out"][1]))), n])
	for n in Terrain.points_by_role("burrow"):
		var pt: Dictionary = Terrain.point(n)
		sites.append(["burrow", Vector3(float(pt["x"]), float(pt["mouth_y"]), float(pt["z"])),
			atan2(float(pt["out"][0]), float(pt["out"][1])), n])
	var n_box := 0
	var miss := []
	for s in sites:
		var b := Basis(Vector3.UP, float(s[2]))
		for p in boxes.get(s[0], []):
			n_box += 1
			var c: Vector3 = s[1] + b * Vector3(p[0], p[1], p[2])
			var foot := Vector3(c.x, c.y - float(p[4]) + 1.0, c.z)  # (feet in its lower part)
			var push: Vector3 = m.props.collide(foot, 5.0, 18.0)
			var d := (Vector3(c.x, 0.0, c.z) - Vector3(s[1].x, 0.0, s[1].z))
			d = (b * Vector3(0, 0, 1)) if d.length() < 1.0 else d.normalized()  # (at it from out in front / from its middle)
			var from := Vector3(c.x, foot.y, c.z) + d * 40.0
			var top: float = m.props.obstacle_top(from, -d, 60.0, 5.0)
			if push == Vector3.ZERO or top < foot.y:
				miss.append("%s box %d (%.0f,%.1f,%.0f) push %s top %.1f" % [s[3], n_box, c.x, c.y, c.z, push, top])
	for t in miss:
		print("DRIFTSOLID MISS " + t)
	print("DRIFTSOLID %d sites, %d piece boxes, %d not hard" % [sites.size(), n_box, miss.size()])
	print("DRIFTSOLID TEST %s" % ("PASS" if miss.is_empty() and n_box > 0 else "FAIL"))
	m.get_tree().quit()


func _shots() -> void:
	var cam := Camera3D.new()
	cam.far = 20000.0
	m.world_vp.add_child(cam)  # (the world renders in its own viewport, under the HUD)
	var side := Vector2(-_out.y, _out.x)
	for v in [["drift_bench", 300.0, 90.0, 14.0, -30.0, 16.0, 60.0], ["drift_mouth", 90.0, -30.0, 9.0, -60.0, 20.0, 75.0]]:
		var eye := _gate + _out * float(v[1]) + side * float(v[2])
		var at := _gate + _out * float(v[4])
		var o: Vector3 = Game.origin
		cam.fov = float(v[6])
		cam.global_position = Vector3(eye.x, _floor + float(v[3]), eye.y) - o
		cam.look_at(Vector3(at.x, _floor + float(v[5]), at.y) - o, Vector3.UP)
		cam.make_current()
		for _i in 12:
			await m.get_tree().process_frame
		m.world_vp.get_texture().get_image().save_png(_shot_dir.path_join(String(v[0]) + ".png"))
		print("DRIFTWATCH shot %s" % v[0])
	# a burrow (tunnel_t6, beside the mouth) from 45 m out
	var bp: Dictionary = Terrain.point("tunnel_t6")
	if not bp.is_empty():
		var bo := Vector2(float(bp["out"][0]), float(bp["out"][1]))
		var bc := Vector2(float(bp["x"]), float(bp["z"]))
		var eye := bc + bo * 45.0 + Vector2(-bo.y, bo.x) * 15.0
		var by := float(bp["mouth_y"])
		cam.fov = 55.0
		cam.global_position = Vector3(eye.x, by + 6.0, eye.y) - Game.origin
		cam.look_at(Vector3(bc.x, by + 3.0, bc.y) - Game.origin, Vector3.UP)
		for _i in 12:
			await m.get_tree().process_frame
		m.world_vp.get_texture().get_image().save_png(_shot_dir.path_join("burrow_t6.png"))
		print("DRIFTWATCH shot burrow_t6")
	m.get_tree().quit()


func _physics_process(dt: float) -> void:
	if not _ok or m == null:
		return
	if _solid_on:
		if m.mission_t > 2.0:
			_solid_on = false
			_ok = false
			_solid()
		return
	if _shot_dir != "":
		if m.mission_t > 6.0 and not _shooting:
			_shooting = true
			_shots()
		return
	var side := Vector2(-_out.y, _out.x)
	var log_now := int((m.mission_t - dt) / EVERY) != int(m.mission_t / EVERY)
	for w in Game.wing:
		if not is_instance_valid(w) or not w.alive or w.phase != "mech":
			continue
		var p: Vector3 = w.pos if "pos" in w else w.global_position + Game.origin  # (the world frame: the floating origin)
		var d := Vector2(p.x, p.z) - _gate
		var al := d.dot(_out)
		var lat := d.dot(side)
		var agl := p.y - Terrain.height(p.x, p.z)
		var v := float((w.vel as Vector3).length()) if "vel" in w else 0.0
		var human: bool = Net.is_human(int(w.slot)) or not (w is Wingman)
		var in_bore := al < -FACE - 15.0 and al > -FACE - BORE - 10.0 and absf(lat) < 70.0 and agl < 60.0
		if not human and (in_bore or (d.length() < 400.0 and v < 3.0)):
			_still[w.slot] = float(_still.get(w.slot, 0.0)) + dt
			if float(_still[w.slot]) > STUCK_T and not _flags.has(w.slot):
				_flags[w.slot] = "%s %s at %.0f s (al %.0f lat %.0f agl %.1f v %.1f)" % [w.callsign, "IN THE BORE" if in_bore else "STILL", m.mission_t, al, lat, agl, v]
				if in_bore:
					print("DRIFTWATCH FLAG " + String(_flags[w.slot]))
				else:
					print("DRIFTWATCH STILL " + String(_flags[w.slot]))
					_flags.erase(w.slot)
					_still[w.slot] = -1.0e9  # (reported once)
		else:
			_still[w.slot] = 0.0
		if log_now:
			print("DRIFTWATCH t=%5.0f beat=%s %-10s d %4.0f al %5.0f lat %5.0f agl %5.1f v %5.1f%s" % [m.mission_t,
				String(m.story.beat.get("id", "")) if m.story != null else "", String(w.callsign), d.length(), al, lat, agl, v, " BORE" if in_bore else ""])
	if m.mission_t > LIMIT:
		_ok = false
		print("DRIFTWATCH TEST %s (%d flagged)" % ["PASS" if _flags.is_empty() else "FAIL", _flags.size()])
		m.get_tree().quit()
