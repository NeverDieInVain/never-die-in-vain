extends SceneTree
## THE RED BOX ON A LASER-CLASS, host against guest (tools/laser_tags/mp.sh): a player 2026-12-25, a guest: "Laser Class wasn't getting a
## Red Box Tag". The same battle on both: every formation with Laser-class alive, is it asleep / lurking / shown here (what the HUD's
## brackets ask), and every Heavy Laser-class, up / marked. The guest is put beside one group after another (invulnerable), 350 m off, and
## says what its HUD would box there. LT lines; compare.py sets the two logs side by side.

var host := false
var t := 0.0
var said := -1
var spot := -1
var slept := {}
var spot_t := 0.0
var from := 12.0  # (--lt-from=S: the guest stays away till then)


func _initialize() -> void:
	host = "--host" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lt-from="):
			from = float(a.get_slice("=", 1))
	change_scene_to_file("res://menu.tscn")


func _process(dt: float) -> bool:
	var m = current_scene
	if m == null or m.get("mission_t") == null or m.player == null or m.get("story") == null or m.lasers == null:
		return false
	var p = m.player
	p.invuln = true
	var sw = m.swarm
	if not host and m.mission_t > from and p.phase == "mech":
		spot_t -= dt
		var by := {}
		for c in sw.lasers:
			if sw._alive[c["id"]] != 0:
				by[int(sw._bl[c["id"]])] = c
		var ks: Array = by.keys()
		ks.sort()
		if spot_t <= 0.0 and not ks.is_empty():
			spot = (spot + 1) % ks.size()
			spot_t = 8.0
		if spot >= 0 and spot < ks.size():
			var id: int = by[ks[spot]]["id"]
			var at: Vector3 = _at(sw, id)
			p.input_enabled = false
			p.pos = Vector3(at.x + 350.0, 0, at.z)
			p.pos.y = p.ground_h + 12.0
			p.vel = Vector3.ZERO
			if spot_t < 4.0 and spot_t + dt >= 4.0:
				_box(m, sw, ks[spot])
	var s := int(m.mission_t / 2.0)
	if s != said:
		said = s
		_say(m, sw, s * 2)
	return false


func _at(sw, id: int) -> Vector3:
	return sw._pos[id] if sw._det[id] != 0 else (sw.blobs[sw._bl[id]]["pos"] as Vector3) + sw._off[id]


## What Hud._priority_targets would do with each Laser-class of this group from here.
func _box(m, sw, bi: int) -> void:
	var n := 0
	var boxed := 0
	var why := {}
	for c in sw.lasers:
		var id: int = c["id"]
		if sw._alive[id] == 0 or int(sw._bl[id]) != bi:
			continue
		if _at(sw, id).distance_to(m.player.pos) > 600.0:
			continue
		n += 1
		if m.hud.lasers_unknown:
			why["unknown"] = true
		elif sw.blobs[bi].get("asleep", false):
			why["asleep"] = true
		elif not m.lasers.blob_shown(bi):
			why["not shown"] = true
		else:
			boxed += 1
	print("LT box %.1f blob %d: %d of %d within 600 m boxed %s (drawn %s)" % [m.mission_t, bi, boxed, n, why.keys(), (sw.blobs[bi]["node"] as Node3D).visible])


func _say(m, sw, at: int) -> void:
	var by := {}
	for c in sw.lasers:
		var id: int = c["id"]
		if sw._alive[id] != 0:
			var bi := int(sw._bl[id])
			by[bi] = int(by.get(bi, 0)) + 1
	for bi in by:
		var b: Dictionary = sw.blobs[bi]
		print("LT %s %d blob %d nest %d n %d asleep %s hidden %s shown %s drawn %s pos %.0f,%.0f unknown %s" % ["host" if host else "guest", at, bi, int(b.get("nest", -1)), by[bi], b.get("asleep", false),
			b.get("hidden", false), m.lasers.blob_shown(bi), (b["node"] as Node3D).visible, b["pos"].x, b["pos"].z, m.hud.lasers_unknown])
	for bi in sw.blobs.size():  # (every other formation, once each time it wakes or sleeps)
		var z := bool(sw.blobs[bi].get("asleep", false))
		if not slept.has(bi) or slept[bi] != z:
			slept[bi] = z
			print("LT %s %d formation %d %s drawn %s, %d up" % ["host" if host else "guest", at, bi, "asleep" if z else "awake", (sw.blobs[bi]["node"] as Node3D).visible,
				(sw.blobs[bi]["creatures"] as Array).filter(func(c): return sw._alive[c["id"]] != 0).size()])
	var lk := {}
	for c in sw._lurking:
		if sw._alive[c["id"]] != 0:
			lk[int(sw._bl[c["id"]])] = true
	if not lk.is_empty():
		print("LT %s %d lurking %s" % ["host" if host else "guest", at, lk.keys()])
	for h in load("res://scripts/heavy_laser.gd").all:
		print("LT %s %d heavy %d alive %s up %s marked %s d %.0f" % ["host" if host else "guest", at, h.idx, h.hp > 0.0, h.is_visible_in_tree(), h.marked, h.pos.distance_to(m.player.pos)])

