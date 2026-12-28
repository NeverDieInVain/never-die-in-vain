class_name TargetId
extends RefCounted
## The TSF sensor computer's target identification, drawn on the HUD's per-frame layer.
##
##  * New class sighted: the first time a BETA class is seen in a sortie (and again once it has
##    gone unseen for FORGET seconds), an acquisition reticle snaps onto the nearest one in view
##    and shrinks onto it, with a leader line and a label: the class (English + kanji), the range
##    and a threat note. It tracks the creature for ACQ_T seconds, then fades. Several new
##    classes at once are queued, STAGGER apart. The system voice says the class (sys_class_<kind>,
##    if the clips exist; rate-limited and muted by B like the rest of it).
##  * High-threat tracking: small corner brackets on the nearest MAX_TRACK Destroyers and
##    Grapplers inside TRACK_R and in view (a charging Destroyer's blink red).
##  * The Laser-class come first (the Developer 2026-12-17: "can the laser class highlight reticle thing have priority, so they
##    highlight further out and on potato settings, highlight over lesser strains"): under Hud.TARGET_RANGE each has its own
##    lock-on box (Hud._priority_targets); from there to LASER_R the nearest LASER_CAP in view with a clear line to them have the
##    same box, smaller (draw_lasers), as many on every preset. Drawn over every lesser class's brackets, which keep clear of
##    them, and their identification never waits its turn.
##  * Nearby BETA (the Developer 2026-12-16: "more markers ... any nearby beta within a certain radius"): small plain brackets on
##    the nearest near_cap of any class within NEAR_R of the machine, those above left out. near_cap goes by EFFECTS &
##    ANIMATION (CPU) (Game.GFX "cpufx", "marks"): 8 on POTATO, 12 LOW, 16 STANDARD, 24 HIGH.
##  * Friendlies within FRIEND_R (a player, passed on by the Developer 2026-12-16; "green for friendlies, white for civs"): green
##    brackets on the army's vehicles, its A-10s and A-6s and the trench sections, white ones on the civilians (a group of
##    them, a bus, a car). The wing has its own triangles (Hud._wing_marks).
##  * The training range's plywood cut-outs come up as "TARGET / 標的".
## Cheap: the swarm's individuals are scanned SCAN_DT apart (squared-distance and view-cone tests
## only, into fixed arrays); per frame only the handful on screen are projected and drawn.

const SPEAK := false  # the system voice naming each new class (sys_class_* clips kept, in case it comes back): visual only
const SCAN_DT := 0.15  # ~7 Hz
const DETECT_R := 750.0  # sensor identification range (the swarm's individuals are within ~700 m)
const LASER_R := 2500.0  # a Laser-class that has you in sight, or you it, is identified and marked this far out
const LASER_CAP := 24  # marked at once past Hud.TARGET_RANGE (whatever the preset)
const LASER_TAGS := 6  # of them, with their distance written
const LASER_PX := 12.0  # px: their boxes' half size (the near ones': 14 to 40)
const LASER_LOOKS := 6  # sight lines traced a scan
const LASER_LOOK_T := 1.0  # s one's good for
const LASER_STEP := 40.0  # m between its samples of the ground
const CONE := 0.64  # cos of the half-angle (~50 deg) around the head's view a sighting must be in
const TRACK_R := 340.0
const TRACK_CONE := 0.5
const MAX_TRACK := 5
const NEAR_R := 150.0  # m from the machine: any class inside it can be marked
const NEAR_KEEP := 0.7  # (one marked already counts as this much of its distance squared: no flicker between two as near)
const NEAR_PX := [1300.0, 950.0, 1500.0, 2600.0]  # px x m, by class: the small brackets' half size at 1 m (the big ones' as _draw_tracks has them)
const NEAR_CONE := 0.68  # (cos: what's off to the side of this is behind the gauges anyway)
const NEAR_TRIES := 3  # x near_cap: candidates looked at for a place, at most
const NEAR_GAP := 24.0  # px: one bracket to a square of this
const NEAR_UP := [1.75, 1.25, 7.5, 8.5]  # m: INFO's half heights
const FRIEND_R := 400.0
const FRIEND_PX := 500.0  # px x m for each m of its size
const FRIEND_EVERY := 3  # scans between looks at the friendlies (~2 Hz)
const MAX_ACQ := 3  # acquisitions up at once
const FORGET := 60.0  # s unseen before a class is announced again
const STAGGER := 0.7
const ACQ_T := 4.4  # s an acquisition stays up (the last FADE_T fading)
const FADE_T := 0.6
const SNAP_T := 0.32  # s for the reticle to close onto the target
const LABEL_W := 300.0
const LABEL_H := 62.0
const LABEL_TOP := 258.0
const LABEL_SIDE := 280.0  # labels keep under the radio box and the warning boxes when they can
const OFF_LINGER := 1.0  # s an identification lingers once its target has gone off screen

const CYAN := Color(0.45, 0.85, 1.0)
const CYAN_DIM := Color(0.45, 0.85, 1.0, 0.45)
const RED := Color(1.0, 0.18, 0.15)
const AMBER := Color(1.0, 0.68, 0.2)
const PANEL := Color(0.02, 0.06, 0.1, 0.62)
const NEAR_COL := Color(1.0, 0.68, 0.2, 0.75)
const ARMY_COL := Color(0.35, 0.95, 0.45, 0.9)  # (the radar's green for them: Hud.ALLY_GREEN)
const CIV_COL := Color(1.0, 1.0, 1.0, 0.9)

## Class keys (index): the five BETA kinds, then the plywood ones.
const K_TANK := 0
const K_WARRIOR := 1
const K_GRAPPLER := 2
const K_DESTROYER := 3
const K_LASER := 4
const NK := 8
const KI := {"tank": 0, "warrior": 1, "grappler": 2, "destroyer": 3, "laser": 4}
const WOOD_KI := {"tank": 5, "warrior": 6, "grappler": 7}
## [name, kanji, threat note, colour, half height (m, the aim point), voice clip ("" none)]
const INFO := [
	["TANK-CLASS", "戦車級", "SWARMS - DON'T LET THEM LATCH ON", AMBER, 1.75, "sys_class_tank"],
	["SOLDIER-CLASS", "兵士級", "INFANTRY - SWARMS DOWNED MACHINES", AMBER, 1.25, "sys_class_warrior"],
	["GRAPPLER-CLASS", "要撃級", "CLAW REACH - KEEP CLEAR", AMBER, 7.5, "sys_class_grappler"],
	["DESTROYER-CLASS", "突撃級", "FRONTAL ARMOUR - HIT LEGS / REAR", RED, 8.5, "sys_class_destroyer"],
	["LASER-CLASS", "光線級", "DO NOT CLIMB", RED, 1.5, "sys_class_laser"],
	["TARGET", "標的", "SIM - TANK-CLASS", CYAN, 1.45, ""],
	["TARGET", "標的", "SIM - SOLDIER-CLASS", CYAN, 1.65, ""],
	["TARGET", "標的", "SIM - GRAPPLER-CLASS", CYAN, 6.0, ""],
]

## Which goes first when several classes are sighted at once (index: class).
const PRIORITY := [1, 2, 3, 4, 5, 0, 0, 0]

var hud  # Hud
var _clock := 0.0
var _scan_acc := 0.0
var _seen := PackedFloat64Array()  # per class: when last seen (clock), -INF never
var _near_c: Array = []  # per class: the nearest one in view at the last scan (null: none)
var _near_d := PackedFloat64Array()
var _queue := PackedInt32Array()  # classes waiting for their acquisition
var _last_start := -100.0
var _acq: Array = []  # {ki, c, t, new, d, ds, gone}
# High-threat brackets: the nearest MAX_TRACK, fixed arrays.
var _trk_c: Array = []
var _trk_d := PackedFloat64Array()
var _trk_k := PackedInt32Array()
var _trk_charge := PackedByteArray()
var _trk_n := 0
var _trk_tag: Array = []  # "DST 140" (written at the scan: a ~7 Hz readout)
# The nearby BETA and the friendlies: picked at the scan, each colour drawn in one call.
static var near_cap := 16  # (main_gfx.gd, from the preset)
static var marks_on := not "--marks=off" in OS.get_cmdline_user_args()  # (A/B benches)
var _nr_id := PackedInt32Array()
var _nr_k := PackedInt32Array()
var _nr_was := {}  # the ids marked at the last scan
var _pick_c: Array = []  # this scan's candidates
var _pick_key := PackedInt64Array()  # their distance squared above, their place in _pick_c below: sorted natively
var _las: Array = []  # the Laser-class marked past Hud.TARGET_RANGE, nearest first
var _las_c: Array = []  # this scan's candidates
var _las_key := PackedInt64Array()  # (as _pick_key)
var _las_px := PackedVector2Array()  # where the Laser-class in view are on the screen, near and far: the lesser brackets keep off them
var _las_see := {}  # id -> [a clear line to it, when that was looked at]
var _las_tag := PackedVector2Array()
static var RING := _ring()  # their box at 1 px: Hud._priority_targets' four corners, as one multiline
var _army: Array = []  # Allies.Unit | Defences.DefUnit
var _civ: Array = []  # Allies.Unit (a bus, a car) | an Evac clump's Dictionary
var _scan_n := 0
var _bat := PackedVector2Array()  # the colour being drawn: CORNERS for each bracket
static var CORNERS := PackedVector2Array([Vector2(-1, -1), Vector2(-0.55, -1), Vector2(-1, -1), Vector2(-1, -0.55),
	Vector2(1, -1), Vector2(0.55, -1), Vector2(1, -1), Vector2(1, -0.55), Vector2(-1, 1), Vector2(-0.55, 1), Vector2(-1, 1), Vector2(-1, 0.55),
	Vector2(1, 1), Vector2(0.55, 1), Vector2(1, 1), Vector2(1, 0.55)])
var _seg := PackedVector2Array()
var _tick := PackedVector2Array()
const DIAG := [Vector2(0.7071, 0.7071), Vector2(-0.7071, 0.7071), Vector2(-0.7071, -0.7071), Vector2(0.7071, -0.7071)]
# The view this scan / frame.
var _eye := Vector3.ZERO
var _fwd := Vector3.FORWARD
var _inv := Basis()
var _log := false
var _font := Game.own_font()  # (the labels' own shaped-text cache: Game.own_font)
var _prof := "--prof" in OS.get_cmdline_user_args()
var _prof_us := 0
var _prof_draw_us := 0
var _prof_frames := 0
var _prof_t := 0.0
var _prof_scan_us := 0
var _prof_scans := 0


func _init(h) -> void:
	hud = h
	_seen.resize(NK)
	_seen.fill(-INF)
	_near_d.resize(NK)
	_near_c.resize(NK)
	_trk_c.resize(MAX_TRACK)
	_trk_d.resize(MAX_TRACK)
	_trk_k.resize(MAX_TRACK)
	_trk_charge.resize(MAX_TRACK)
	_trk_tag.resize(MAX_TRACK)
	_seg.resize(16)
	_tick.resize(8)
	for a in OS.get_cmdline_user_args():
		_log = _log or a.begins_with("--shots=")


func _active(p: PilotMech) -> bool:
	return p != null and p.alive and p.phase == "mech" and hud.cockpit != null and hud.results.is_empty()


## Per frame (Hud._process): the scan at SCAN_DT, the queue, the acquisitions' clocks.
func update(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_clock += dt
	var p: PilotMech = hud.p
	if not _active(p):
		_acq.clear()
		_trk_n = 0
		_nr_id.clear()
		_las.clear()
		_army.clear()
		_civ.clear()
		_hide_labels()
		return
	_scan_acc += dt
	var scan := _scan_acc >= SCAN_DT
	if scan or not _acq.is_empty() or _trk_n > 0 or _marks() or not _las.is_empty():
		_view(p)  # (the eye and the view: for the scan, and per frame while something's drawn)
	if scan:
		_scan_acc = fmod(_scan_acc, SCAN_DT)
		var ts := Time.get_ticks_usec()
		_scan()
		if _scan_n % FRIEND_EVERY == 0 and marks_on:
			_scan_friends()
		_scan_n += 1
		if _prof:
			_prof_scan_us += Time.get_ticks_usec() - ts
			_prof_scans += 1
	if not _queue.is_empty() and (_queue[0] == K_LASER or _clock - _last_start >= STAGGER and _acq.size() < MAX_ACQ):
		if _acq.size() >= MAX_ACQ:
			_acq.remove_at(1 if int(_acq[0]["ki"]) == K_LASER else 0)  # (a Laser-class doesn't wait for a place)
		_start(_queue[0])
		_queue.remove_at(0)
	for i in range(_acq.size() - 1, -1, -1):
		var a: Dictionary = _acq[i]
		a["t"] = float(a["t"]) + dt
		if not a["gone"] and not _alive(a["c"], int(a["ki"])):
			a["gone"] = true  # shot down mid-identification: say so, and clear off sooner
			a["t"] = maxf(float(a["t"]), ACQ_T - 1.1)
		if float(a["t"]) >= ACQ_T:
			_acq.remove_at(i)
	if not _acq.is_empty() or _shown:
		_layout()
		_shown = not _acq.is_empty()
	if _prof:
		_prof_us += Time.get_ticks_usec() - t0
		_prof_report(dt)


## The pilot's eye point and where the head looks, in world space (the cockpit's own maths).
func _view(p: PilotMech) -> void:
	var ck: Cockpit = hud.cockpit
	var rb := p.render_basis()
	var eye_h := lerpf(Cockpit.EYE_HEIGHT_UP, Cockpit.EYE_HEIGHT_NOE, p.stance) - ck.land_dip
	_eye = p.render_origin() + rb * (Vector3(0, eye_h, 0) + ck.eye_off)
	_inv = rb.inverse()
	_fwd = rb * (Basis.from_euler(Vector3(ck.head_pitch, ck.head_yaw, 0.0)) * Vector3.FORWARD)
	_third = _chase_view()
	if _third:
		# (third person, F3 / F4: seen through the chase camera, not the seat (the Developer 2026-11-19: "the targetting
		# reticles whilst in third person sometimes dont actually appear over the beta they are representing": they were
		# put where the cockpit would see them, from 15 m up the machine and looking where the head looks))
		var cam: Camera3D = hud.world_cam
		_eye = cam.global_position + Game.origin
		_inv = cam.global_basis.orthonormalized().inverse()
		_fwd = -cam.global_basis.z.normalized()


var _third := false
func _chase_view() -> bool:
	return hud.world_cam != null and hud.world_cam.current and hud.world_cam.is_inside_tree()


func _scan() -> void:
	for k in NK:
		_near_c[k] = null
		_near_d[k] = INF
	_trk_n = 0
	var ex := _eye.x
	var ey := _eye.y
	var ez := _eye.z
	var fx := _fwd.x
	var fy := _fwd.y
	var fz := _fwd.z
	var r2 := DETECT_R * DETECT_R
	var mp: Vector3 = hud.p.pos
	_pick_c.clear()
	_pick_key.clear()
	_las_c.clear()
	_las_key.clear()
	_las_px.clear()
	_las.clear()
	var sw = Game.swarm
	if sw != null:
		var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
		var pa := Swarm._cur._pos
		for c: Dictionary in sw._active:
			var id: int = c["id"]
			if al[id] == 0:
				continue
			var cp: Vector3 = pa[id]
			var dx := cp.x - ex
			var dy := cp.y - ey
			var dz := cp.z - ez
			var d2 := dx * dx + dy * dy + dz * dz
			if d2 > r2:
				continue
			var d := sqrt(d2)
			var along := dx * fx + dy * fy + dz * fz
			if along < d * TRACK_CONE:
				continue
			var ki: int = KI.get(Swarm.bkind(c), -1)
			if ki < 0 or ki == K_LASER or Swarm.blatched(c):
				continue
			if along >= d * CONE and d < _near_d[ki]:
				_near_d[ki] = d
				_near_c[ki] = c
			if (ki == K_GRAPPLER or ki == K_DESTROYER) and d < TRACK_R:
				_track(c, d, ki)
			var md2 := cp.distance_squared_to(mp)  # (from the machine: in third person the eye's the camera, 30 m back)
			if md2 < NEAR_R * NEAR_R and along > d * NEAR_CONE and marks_on:
				_pick_key.append((int(md2 * (NEAR_KEEP if _nr_was.has(id) else 1.0)) << 20) | _pick_c.size())
				_pick_c.append(c)
		# The Laser-class: few, and buried in the herd (positions as Hud._priority_targets has them).
		var exposed: bool = hud.lasers != null and hud.lasers.level >= 1 and not hud.lasers.adv
		for l: Dictionary in sw.lasers:
			if hud.lasers_unknown:
				break  # (a story's Laser-class nobody has reported yet: not designated)
			if not Swarm.balive(l) or bool(sw.blobs[Swarm.bblob(l)].get("asleep", false)) or (hud.lasers != null and not hud.lasers.blob_shown(int(Swarm.bblob(l)))):
				continue  # (a group nobody has reported: not designated)
			var at := _laser_pos(l)
			var to := at - _eye
			var d := to.length()
			if d > LASER_R or to.dot(_fwd) < d * CONE:
				continue
			_las_key.append((int(d) << 20) | _las_c.size())
			_las_c.append(l)
			if d > Hud.TARGET_RANGE and not exposed:
				continue  # (identified once there's a clear line to it: _pick_lasers)
			if d < _near_d[K_LASER]:
				_near_d[K_LASER] = d
				_near_c[K_LASER] = l
		_pick_lasers()
	_pick_near()
	var wood := WoodTargets.live
	if wood != null:
		for t: Dictionary in wood.targets:
			if not t["alive"] or float(t["rise"]) < 1.0:
				continue
			var ki: int = WOOD_KI.get(t["kind"], -1)
			var to: Vector3 = (t["pos"] as Vector3) - _eye
			var d := to.length()
			if ki < 0 or d > DETECT_R or to.dot(_fwd) < d * CONE:
				continue
			if d < _near_d[ki]:
				_near_d[ki] = d
				_near_c[ki] = t
	for k in NK:
		if _near_c[k] == null:
			continue
		if _clock - _seen[k] > FORGET and not _queued(k):
			var at := 0  # the deadliest first (it gets the voice if they all come at once)
			while at < _queue.size() and PRIORITY[_queue[at]] >= PRIORITY[k]:
				at += 1
			_queue.insert(at, k)
		_seen[k] = _clock
	# Charging Destroyers among the tracks (the swarm's own test, per tracked one).
	var pp: Vector3 = hud.p.pos
	for i in _trk_n:
		_trk_charge[i] = 0
		if _trk_k[i] != K_DESTROYER:
			continue
		var c: Dictionary = _trk_c[i]
		var v := float(Swarm.bv_or(c, 0.0))
		if v < Swarm.D_TRAMPLE_V:
			continue
		var cp: Vector3 = Swarm.bpos(c)
		var yaw := float(Swarm.byaw(c))
		var cf := Vector3(-sin(yaw), 0, -cos(yaw))
		var dd := Vector3(pp.x - cp.x, 0.0, pp.z - cp.z)
		var a := dd.dot(cf)
		if a > -6.0 and a < v * 3.5 + 30.0 and (dd - cf * a).length() < 25.0:
			_trk_charge[i] = 1
	for i in _trk_n:
		var dm := roundi(_trk_d[i] / 10.0) * 10
		_trk_tag[i] = ("DST CHARGE %d" % dm) if _trk_charge[i] == 1 else ("%s %d" % ["DST" if _trk_k[i] == K_DESTROYER else "GRP", dm])


## Keep the nearest MAX_TRACK (insertion into the fixed arrays).
func _track(c: Dictionary, d: float, ki: int) -> void:
	var at := _trk_n
	while at > 0 and _trk_d[at - 1] > d:
		at -= 1
	if at >= MAX_TRACK:
		return
	var last := mini(_trk_n, MAX_TRACK - 1)
	var i := last
	while i > at:
		_trk_c[i] = _trk_c[i - 1]
		_trk_d[i] = _trk_d[i - 1]
		_trk_k[i] = _trk_k[i - 1]
		i -= 1
	_trk_c[at] = c
	_trk_d[at] = d
	_trk_k[at] = ki
	_trk_n = mini(_trk_n + 1, MAX_TRACK)


## The Laser-class in view, nearest first: where the near ones are on the screen, and the LASER_CAP to mark past Hud.TARGET_RANGE.
func _pick_lasers() -> void:
	_las_key.sort()
	var taken := {}
	var w: float = hud.size.x
	var h: float = hud.size.y
	var looks := LASER_LOOKS
	for key in _las_key:
		if _las.size() >= LASER_CAP:
			break
		var l: Dictionary = _las_c[key & 0xFFFFF]
		var at := _aim(l, K_LASER)
		if not _project(at, w, h, 20.0):
			continue
		if key >> 20 <= int(Hud.TARGET_RANGE):
			_las_px.append(_sp)
			continue
		var cell := Vector2i(_sp / NEAR_GAP)
		if not marks_on or taken.has(cell):
			continue  # (a group far off is a few px across: one box for those on top of each other)
		var id: int = l["id"]
		var seen: Array = _las_see.get(id, [false, -INF])
		if _clock - float(seen[1]) > LASER_LOOK_T and looks > 0:
			looks -= 1
			seen = [_clear_to(at), _clock + randf() * 0.3]  # (spread: not all of a group's due on one scan)
			_las_see[id] = seen
		if not seen[0]:
			continue
		taken[cell] = true
		_las.append(l)
		_las_px.append(_sp)
		if _near_c[K_LASER] == null:
			_near_c[K_LASER] = l
			_near_d[K_LASER] = float(key >> 20)
	if _las_see.size() > 512:
		_las_see.clear()


## Nothing but air between the machine's head and it: the ground every LASER_STEP, and the city's buildings.
func _clear_to(at: Vector3) -> bool:
	if Terrain.interior != null:
		return false  # (the Hive's tunnels)
	var p: PilotMech = hud.p
	var eye: Vector3 = p.pos + Vector3(0.0, lerpf(Cockpit.EYE_HEIGHT_UP, Cockpit.EYE_HEIGHT_NOE, p.stance), 0.0)
	var n := maxi(int(eye.distance_to(at) / LASER_STEP), 2)
	for k in range(1, n):
		var q := eye.lerp(at, float(k) / float(n))
		if q.y < Terrain.height(q.x, q.z):
			return false
	return SimCity.current == null or not SimCity.current.blocks(eye, at)


static func _ring() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 4:
		var a := i * TAU / 4.0
		var c := Vector2.from_angle(a)
		out.append_array([c + Vector2.from_angle(a + 2.4) * 0.45, c, c, c + Vector2.from_angle(a - 2.4) * 0.45])
	return out


## Per frame, over the rest (Hud, after its own lock-on boxes): the Laser-class past Hud.TARGET_RANGE.
func draw_lasers(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	if _las.is_empty():
		return
	_las_tag.clear()
	var box := Transform2D(_clock * 2.5, Vector2.ZERO).scaled(Vector2(LASER_PX, LASER_PX)) * RING
	for l: Dictionary in _las:
		if not Swarm.balive(l):
			continue
		var at := _aim(l, K_LASER)
		var d := at.distance_to(hud.p.pos)
		if d <= Hud.TARGET_RANGE or _in_acq(l) or not _project(at, w, h, 20.0):
			continue
		_bat.append_array(Transform2D(0.0, _sp) * box)
		if _las_tag.size() >= LASER_TAGS:
			continue
		var crowded := false
		for q in _las_tag:
			crowded = crowded or q.distance_to(_sp) < 70.0
		if not crowded:
			_las_tag.append(_sp)
			ci.draw_string(f, _sp + Vector2(-60, LASER_PX + 18.0), Lang.t("LASER  %s" % ("%d m" % roundi(d) if d < 1000.0 else "%.1f km" % (d / 1000.0))), HORIZONTAL_ALIGNMENT_CENTER, 120, 14, RED)
	if not _bat.is_empty():
		ci.draw_multiline(_bat, RED, 2.0)
		_bat.clear()


## The nearest near_cap of the scan's candidates on screen, the ones with the big brackets left out.
func _pick_near() -> void:
	_nr_id.clear()
	_nr_k.clear()
	_nr_was.clear()
	_pick_key.sort()
	var taken := {}
	for s in _las_px:  # (the Laser-class's boxes have the place)
		var c0 := Vector2i(s / NEAR_GAP)
		for i in 9:
			taken[c0 + Vector2i(i % 3 - 1, i / 3 - 1)] = true
	var w: float = hud.size.x
	var h: float = hud.size.y
	for n in mini(_pick_key.size(), near_cap * NEAR_TRIES):
		if _nr_id.size() >= near_cap:
			break
		var key := _pick_key[n]
		var c: Dictionary = _pick_c[key & 0xFFFFF]
		var tracked := false
		for i in _trk_n:
			if is_same(_trk_c[i], c):
				tracked = true
				break
		var k: int = KI[Swarm.bkind(c)]
		if tracked or _in_acq(c) or not _in_frame(_aim(c, k), w, h):
			continue  # (one at your feet or behind the gauges isn't drawn: it takes nobody's place)
		var cell := Vector2i(_sp / NEAR_GAP)
		if taken.has(cell):
			continue  # (right behind one marked already: a pile of brackets says nothing)
		taken[cell] = true
		_nr_id.append(int(c["id"]))
		_nr_k.append(k)
		_nr_was[int(c["id"])] = true


func _marks() -> bool:
	return not (_nr_id.is_empty() and _army.is_empty() and _civ.is_empty())


## The friendlies in view within FRIEND_R, the nearest first: half as many of the army's as of the BETA, a third of the civilians.
func _scan_friends() -> void:
	_army.clear()
	_civ.clear()
	var army: Array = []  # [distance squared, what]
	var civ: Array = []
	if Game.allies != null:
		for u in Game.allies.units:
			if u == null or not u.alive:
				continue
			var own: bool = u is Allies.Unit
			if not own and not u is Defences.DefUnit:
				continue  # (THE SEAWALL's wall and lures; the crowds: below, as a guest has them too)
			var d2 := _friend_d2(u.pos)
			if d2 < 0.0:
				continue
			if own and (u.type == "bus" or u.type == "evac_truck" or u.type.begins_with("civ_")):
				civ.append([d2, u])
			else:
				army.append([d2, u])
	if Evac.live != null:
		for c: Dictionary in Evac.live.clumps:
			if int(c["people"]) <= 0 or c["state"] == "gone":
				continue
			var d2 := _friend_d2(c["pos"])
			if d2 >= 0.0:
				civ.append([d2, c])
	_nearest(army, _army, maxi(near_cap / 2, 4))
	_nearest(civ, _civ, maxi(near_cap / 3, 4))


## Its distance squared from the machine, -1 out of range or out of view.
func _friend_d2(at: Vector3) -> float:
	var d2 := at.distance_squared_to(hud.p.pos)
	if d2 > FRIEND_R * FRIEND_R:
		return -1.0
	var to := at - _eye
	return d2 if to.dot(_fwd) >= to.length() * TRACK_CONE else -1.0


func _nearest(from: Array, into: Array, cap: int) -> void:
	if from.size() > cap:
		from.sort_custom(func(a, b): return a[0] < b[0])
	for i in mini(from.size(), cap):
		into.append(from[i][1])


func _queued(k: int) -> bool:
	if _queue.has(k):
		return true
	for a in _acq:
		if int(a["ki"]) == k:
			return true
	return false


func _start(k: int) -> void:
	var c = _near_c[k]
	if c == null or not _alive(c, k):
		return  # (gone from view since: it'll come up again when one's seen)
	_last_start = _clock
	var first := _seen_before(k)
	var acq := {"ki": k, "c": c, "t": 0.0, "new": not first, "d": -1, "ds": "", "gone": false, "cls": BetaClasses.name_of(c) if k <= K_LASER else ""}  # (cls: a mod's BETA class, by its own name)
	if k == K_LASER:
		_acq.push_front(acq)  # (its card has the first pick of the room: _layout)
	else:
		_acq.append(acq)
	_announced[k] = true
	var clip: String = INFO[k][5]
	if SPEAK and clip != "" and Game.sys_voice != null:  # (off: sightings are visual only, per the Developer)
		Game.sys_voice.say(clip, 20.0)
	if _log:
		LogBatch.out("TARGETID %.1f %s %s %d m" % [_clock, "NEW" if not first else "AGAIN", INFO[k][0], roundi(_near_d[k])])


var _announced := {}


func _seen_before(k: int) -> bool:
	return _announced.has(k)


func _alive(c, k: int) -> bool:
	return c != null and Swarm.balive(c as Dictionary)


func _laser_pos(l: Dictionary) -> Vector3:
	var sw = Game.swarm
	var at: Vector3 = Swarm.bpos(l) if Swarm.bdet(l) else (sw.blobs[Swarm.bblob(l)]["pos"] as Vector3) + Swarm.boff(l)
	at.y = Terrain.height(at.x, at.z)
	return at


## Where to put the reticle: the creature's middle, in world space.
func _aim(c: Dictionary, k: int) -> Vector3:
	var at: Vector3 = _laser_pos(c) if k == K_LASER else Swarm.bpos(c)
	return at + Vector3(0, float(INFO[k][4]), 0)


## Screen point of a world point through the pilot's view; false if behind or off screen.
var _sp := Vector2.ZERO
var _placed: Array = [Rect2(), Rect2(), Rect2(), Rect2(), Rect2(), Rect2()]  # this frame's reticles and labels
var _placed_n := 0
var _ret_n := 0  # the first _ret_n of them are reticles


func _project(at: Vector3, w: float, h: float, margin := 10.0) -> bool:
	if _third:  # (through the chase camera: Hud._proj, as the reticle and the rest of the HUD's marks)
		var q: Vector3 = hud._proj(at, true)
		if q.z <= 0.0:
			return false
		_sp = Vector2(q.x, q.y)
	else:
		var cam: Camera3D = hud.cockpit.pilot_cam
		var local := _inv * (at - _eye).normalized() * 10.0
		if cam.is_position_behind(local):
			return false
		_sp = cam.unproject_position(local)
	if Game.zoom != null and Game.zoom.shown:
		_sp = Game.zoom.mark_at(at, _sp, false)  # (under the zoom's picture: on it there, or hidden if it's out of the picture; NDIV-2J)
		if not _sp.is_finite():
			return false
	return _sp.x > margin and _sp.y > margin and _sp.x < w - margin and _sp.y < h - margin


## Per frame, into the HUD's over layer.
func draw(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	if _acq.is_empty() and _trk_n == 0 and not _marks():
		return
	var t0 := Time.get_ticks_usec()
	_draw_friends(ci, w, h)
	_draw_near(ci, w, h)
	_draw_tracks(ci, f, w, h)
	for i in _acq.size():
		_draw_acq(ci, f, w, h, _acq[i])
	if _prof:
		_prof_draw_us += Time.get_ticks_usec() - t0


## Small corner brackets on the nearest Destroyers and Grapplers (not the one being identified).
func _draw_tracks(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	var blink := fmod(_clock, 0.3) < 0.16
	for i in _trk_n:
		var c: Dictionary = _trk_c[i]
		if not Swarm.balive(c) or _in_acq(c):
			continue
		var k := _trk_k[i]
		if not _project(_aim(c, k), w, h, 30.0) or _sp.x < 270.0 or _sp.x > w - 270.0 or _sp.y > h - 160.0:
			continue  # (not over the speed / altitude columns and the weapon rows)
		var d: float = _trk_d[i]
		var charge := _trk_charge[i] == 1
		var col: Color = RED if k == K_DESTROYER else AMBER
		if charge and not blink:
			col = AMBER
		var big := 2600.0 if k == K_DESTROYER else 1500.0
		var r := clampf(big / maxf(d, 1.0), 11.0, 60.0)
		var l := r * 0.45
		for q in 4:  # four corners, one draw call
			var sx := -1.0 if q & 1 == 0 else 1.0
			var sy := -1.0 if q < 2 else 1.0
			var corner := _sp + Vector2(sx * r, sy * r)
			_seg[q * 4] = corner
			_seg[q * 4 + 1] = corner - Vector2(sx * l, 0)
			_seg[q * 4 + 2] = corner
			_seg[q * 4 + 3] = corner - Vector2(0, sy * l)
		ci.draw_multiline(_seg, col, 3.0 if charge else 2.0)
		if hud.lore:
			continue  # Secondary tracks retain brackets only.
		var tag: String = _trk_tag[i]
		ci.draw_string(f, _sp + Vector2(-r, r + 13), Lang.t(tag), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)


## The small brackets on the nearby BETA.
func _draw_near(ci: CanvasItem, w: float, h: float) -> void:
	if _nr_id.is_empty() or Swarm._cur == null:
		return
	var al := Swarm._cur._alive  # (the store's arrays by id, as _scan)
	var pa := Swarm._cur._pos
	for i in _nr_id.size():
		var id := _nr_id[i]
		if al[id] == 0:
			continue
		var k := _nr_k[i]
		var at: Vector3 = pa[id]
		at.y += NEAR_UP[k]
		_bracket(at, NEAR_PX[k], 7.0, w, h)
	_flush(ci, NEAR_COL)


func _draw_friends(ci: CanvasItem, w: float, h: float) -> void:
	for u in _army:
		_friend(u, w, h)
	_flush(ci, ARMY_COL)
	for x in _civ:
		if x is Dictionary:  # (a crowd: round the middle of it)
			if int(x["people"]) > 0:
				_bracket((x["pos"] as Vector3) + Vector3(0, 1.0, 0), 9.0 * FRIEND_PX, 9.0, w, h)
		else:
			_friend(x, w, h)
	_flush(ci, CIV_COL)


func _friend(u, w: float, h: float) -> void:
	if not u.alive:
		return
	var tall := float(u.def.get("height", 3.0)) * 0.5 if u is Allies.Unit else 1.0
	_bracket(u.pos + Vector3(0, tall, 0), maxf(float(u.radius), tall) * FRIEND_PX, 9.0, w, h)


## On screen and not over the speed / altitude columns and the weapon rows (_sp: where).
func _in_frame(at: Vector3, w: float, h: float) -> bool:
	return _project(at, w, h, 30.0) and _sp.x >= 270.0 and _sp.x <= w - 270.0 and _sp.y <= h - 160.0


## Four corners round a world point into the batch: px / its distance, at least lo px.
func _bracket(at: Vector3, px: float, lo: float, w: float, h: float) -> void:
	if not _in_frame(at, w, h):
		return
	var r := clampf(px / maxf(at.distance_to(_eye), 1.0), lo, 60.0)
	_bat.append_array(Transform2D(Vector2(r, 0.0), Vector2(0.0, r), _sp) * CORNERS)


func _flush(ci: CanvasItem, col: Color) -> void:
	if not _bat.is_empty():
		ci.draw_multiline(_bat, col, 1.5)
		_bat.clear()


func _in_acq(c: Dictionary) -> bool:
	for a in _acq:
		if is_same(a["c"], c):
			return true
	return false


## Per frame, before the draw: where each identification's reticle, leader and label go this
## frame, and its label node (moved by its transform; redrawn only when its text changes).
func _layout() -> void:
	var w: float = hud.size.x
	var h: float = hud.size.y
	_placed_n = 0
	# The reticles first (the labels keep off all of them).
	for i in _acq.size():
		var a: Dictionary = _acq[i]
		var k := int(a["ki"])
		var info: Array = INFO[k]
		var tt: float = a["t"]
		var at := _aim(a["c"], k)
		a["fade"] = clampf((ACQ_T - tt) / FADE_T, 0.0, 1.0)
		var d := int(a["d"])
		if d < 0 or _clock - float(a.get("dt", -1.0)) >= 0.25:  # the range readout ticks over at 4 Hz
			a["dt"] = _clock
			d = roundi(at.distance_to(_eye) / 5.0) * 5
			if d != int(a["d"]):
				a["d"] = d
				a["ds"] = "%d m" % d if d < 1000 else "%.1f km" % (d / 1000.0)
		a["on"] = _project(at, w, h, 20.0)
		a["lt"] = tt - SNAP_T
		if not a["on"]:
			if not a.get("off", false):
				a["off"] = true  # flown past or turned away: point the way briefly, then clear off
				a["t"] = maxf(tt, ACQ_T - OFF_LINGER)
			a["at"] = at
			continue
		var s := _sp
		a["s"] = s
		var r_t := clampf(float(info[4]) * 900.0 / maxf(float(d), 1.0), 16.0, 70.0) + 6.0
		var snap := clampf(tt / SNAP_T, 0.0, 1.0)
		var e := 1.0 - (1.0 - snap) * (1.0 - snap) * (1.0 - snap)
		var r := lerpf(r_t + 150.0, r_t, e)
		a["r"] = r
		a["snap"] = snap
		_placed[_placed_n] = Rect2(s - Vector2(r_t, r_t), Vector2(r_t, r_t) * 2.0)
		_placed_n += 1
	_ret_n = _placed_n
	# Under the radio box and the warning boxes at the top (lower still while a warning is up).
	var warn: bool = hud.lasers != null and hud.lasers.level > 0 or (Game.bombing != null and Game.bombing.active)
	# Give the most central settled contact the card. Bias the current one to prevent flicker.
	var focus := -1
	var best_dist := INF
	if hud.lore:
		for i in _acq.size():
			var candidate: Dictionary = _acq[i]
			if not candidate["on"] or float(candidate["snap"]) < 1.0:
				continue
			var dist := Vector2(candidate["s"]).distance_to(hud.size * 0.5)
			if candidate.get("featured", false):
				dist -= 72.0
			if candidate["gone"]:
				dist += w
			if dist < best_dist:
				best_dist = dist
				focus = i
	for i in MAX_ACQ:
		var lab := _label(i)
		if i >= _acq.size():
			lab.visible = false
			continue
		var a: Dictionary = _acq[i]
		a["featured"] = i == focus
		a["compact"] = hud.lore and i != focus
		if a["compact"] or not a["on"] or float(a["snap"]) < 1.0:
			lab.visible = false
			continue
		var s: Vector2 = a["s"]
		var r: float = a["r"]
		# The leader and the label: up and away from the screen's edge (down if there's no room
		# above), stepped clear of the reticles and the labels already placed.
		var box := Rect2(Vector2.ZERO, Vector2(LABEL_W, LABEL_H))
		var side: float = a.get("side", 1.0)
		if _clock - float(a.get("lay", -1.0)) >= 0.1:  # placed afresh at 10 Hz, riding along between
			a["lay"] = _clock
			var pref := -1.0 if s.x > w * 0.62 else 1.0
			var up_y := s.y - r * 0.7071 - 34.0 - LABEL_H - 6.0
			var prev_y: float = s.y + (a["lo"] as Vector2).y if a.has("lo") else INF
			# Free of the labels and reticles if it can be, else of the labels: the nearest free
			# row to just above the target (a little sticky), on its side away from the screen's
			# edge or else the other, between the top boxes and the weapon rows.
			var best := INF
			var best_pos := Vector2(s.x + pref * (r * 0.7071 + 28.0) - (0.0 if pref > 0.0 else LABEL_W), up_y)
			for pass_i in 2:
				for side_i in 2:
					var sd := pref if side_i == 0 else -pref
					var x0 := s.x + sd * (r * 0.7071 + 28.0) - (0.0 if sd > 0.0 else LABEL_W)
					if x0 < LABEL_SIDE or x0 + LABEL_W > w - LABEL_SIDE:
						continue  # (clear of the speed and altitude columns)
					var top := LABEL_TOP + (100.0 if warn and x0 < w * 0.5 + 270.0 and x0 + LABEL_W > w * 0.5 - 270.0 else 0.0)
					var bottom := maxf(h - 240.0 - LABEL_H, top)  # (above the weapon rows)
					box.position.x = x0
					var y := top
					while y <= bottom:
						box.position.y = y
						var hit := false
						for j in _placed_n:
							if (pass_i == 0 or j >= _ret_n) and (_placed[j] as Rect2).grow(4.0).intersects(box):
								hit = true
								break
						if hud.lore and not hit:
							# Keep the readouts clear when a card follows a contact across a rail.
							var dx := HudLore.tape_dx(w)
							hit = box.intersects(Rect2(w * 0.5 - dx - 145, h * 0.5 - 36, 148, 100)) or box.intersects(Rect2(w * 0.5 + dx - 3, h * 0.5 - 36, 148, 100))
						var score := absf(y - up_y) + (0.0 if absf(y - prev_y) < 13.0 else 40.0) + side_i * 80.0
						if not hit and score < best:
							best = score
							best_pos = box.position
						y += 12.0
				if best < INF:
					break
			a["hide"] = best == INF and i > 0 and int(_acq[0]["ki"]) == K_LASER  # (no room left beside a Laser-class's: its reticle alone)
			if best == INF:
				best_pos.x = clampf(best_pos.x, LABEL_SIDE, maxf(w - LABEL_SIDE - LABEL_W, LABEL_SIDE))
				best_pos.y = clampf(best_pos.y, LABEL_TOP, h - 240.0 - LABEL_H)
			box.position = best_pos
			side = 1.0 if best_pos.x > s.x else -1.0
			a["lo"] = box.position - s
			a["side"] = side
		else:
			box.position = s + (a["lo"] as Vector2)
		if a.get("hide", false):
			lab.visible = false
			a["p0"] = s
			a["elbow"] = s
			continue
		var below := box.position.y > s.y
		var elbow := Vector2(box.position.x if side > 0.0 else box.end.x, box.position.y - 6.0 if below else box.end.y + 6.0)
		var p0 := s + (elbow - s).normalized() * (r + 4.0)
		if _placed_n < _placed.size():
			_placed[_placed_n] = box
			_placed_n += 1
		a["p0"] = p0
		a["elbow"] = elbow
		var lt: float = a["lt"]
		var typed := lt > 1.0 / 6.0
		lab.visible = typed
		if not typed:
			continue
		lab.position = box.position
		lab.modulate = Color(1, 1, 1, float(a["fade"]))
		# Typed out 3 characters at a time (each step is a redraw), until the longest line is done.
		var n := mini(int((lt - 0.2) * 24.0) * 3, 30 + String(INFO[int(a["ki"])][2]).length())
		var head_on := fmod(_clock, 0.4) < 0.24 or lt > 1.4
		var key := ((n * 2 + int(head_on)) * 100000 + int(a["d"])) * 2 + int(a["gone"])
		if not is_same(_lab_acq[i], a) or _lab_key[i] != key:
			_lab_acq[i] = a
			_lab_key[i] = key
			_lab_n[i] = n
			_lab_head[i] = 1 if head_on else 0
			lab.queue_redraw()


var _shown := false  # labels were up last frame (hide them once the last one is done)
var _labels: Array = []  # Node2D per acquisition slot, children of the HUD's over layer
var _lab_acq: Array = [null, null, null]
var _lab_key := PackedInt64Array([-1, -1, -1])
var _lab_n := PackedInt32Array([0, 0, 0])
var _lab_head := PackedByteArray([0, 0, 0])


func _label(i: int) -> Node2D:
	while _labels.size() <= i:
		var lab := Node2D.new()
		lab.visible = false
		lab.draw.connect(_draw_label.bind(_labels.size(), lab))
		hud._over.add_child(lab)
		_labels.append(lab)
	return _labels[i]


func _hide_labels() -> void:
	for lab in _labels:
		(lab as Node2D).visible = false


## A label's text, typed out like the sensor computer printing it (drawn only when it changes).
func _draw_label(i: int, lab: Node2D) -> void:
	var a = _lab_acq[i]
	if a == null:
		return
	var t0 := Time.get_ticks_usec()
	var f: Font = _font
	var info: Array = INFO[int(a["ki"])]
	var col: Color = info[3]
	var n := _lab_n[i]
	lab.draw_rect(Rect2(Vector2.ZERO, Vector2(LABEL_W, LABEL_H)), Color(0.01, 0.055, 0.07, 0.86) if hud.lore else PANEL)
	if _lab_head[i] == 1:
		var head := "NEW CLASS  新種識別" if a["new"] else "CONTACT  目標識別"
		if int(a["ki"]) >= 5:
			head = "SIM TARGET  模擬目標"
		lab.draw_string(f, Vector2(8, 15), Lang.t(head).left(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
	var name := ("%s  %s" % [info[1], info[0]]) if Game.subs == "ja" else ("%s  %s" % [info[0], info[1]])
	if String(a.get("cls", "")) != "":
		name = a["cls"]
	lab.draw_string(f, Vector2(8, 38), Lang.t(name).left(n - 4), HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 12, 21, col)
	var note: String = "TARGET DESTROYED" if a["gone"] else String(info[2])
	lab.draw_string(f, Vector2(8, 56), Lang.t("%s   %s" % [a["ds"], note]).left(n - 10), HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 12, 13,
		CYAN if a["gone"] else col)
	if _prof:
		_prof_draw_us += Time.get_ticks_usec() - t0


## The reticle and leader (the label is its own node): per frame, from _layout's numbers.
func _draw_acq(ci: CanvasItem, f: Font, w: float, h: float, a: Dictionary) -> void:
	var info: Array = INFO[int(a["ki"])]
	var col: Color = info[3]
	col.a = a["fade"]
	if not a["on"]:
		_draw_offscreen(ci, f, w, h, a["at"], info, String(a["ds"]), col)
		return
	var s: Vector2 = a["s"]
	var r: float = a["r"]
	if a.get("compact", false):
		for q in 4:
			var dir: Vector2 = DIAG[q]
			_tick[q * 2] = s + dir * 10.0
			_tick[q * 2 + 1] = s + dir * 17.0
		ci.draw_multiline(_tick, col, 2.0)
		return
	var snap: float = a["snap"]
	if snap < 1.0 and int(float(a["t"]) * 30.0) % 2 == 1:
		return  # (the first frames flicker as the sensor resolves it)
	ci.draw_arc(s, r, 0.0, TAU, 28, col, 2.0)
	for q in 4:  # four ticks pointing in (one draw call)
		var dv: Vector2 = DIAG[q]
		_tick[q * 2] = s + dv * (r + 3.0)
		_tick[q * 2 + 1] = s + dv * (r + 13.0)
	ci.draw_multiline(_tick, col, 2.0)
	if snap < 1.0:
		return
	var spin := _clock * 2.2
	for q in 2:  # a slow segmented outer ring once it has the lock
		var a0 := spin + q * PI
		ci.draw_arc(s, r + 7.0, a0, a0 + 1.0, 8, Color(col, col.a * 0.7), 2.0)
	ci.draw_circle(s, 2.5, col)
	if a.get("hide", false):
		return  # (its card gave way to a Laser-class's)
	var lt: float = a["lt"]
	var p0: Vector2 = a["p0"]
	var elbow: Vector2 = a["elbow"]
	var grow := minf(lt * 6.0, 1.0)  # the leader draws out, then the rule under the label
	ci.draw_line(p0, p0.lerp(elbow, grow), col, 1.5)
	if grow >= 1.0:
		var run := minf((lt - 1.0 / 6.0) * 2400.0, LABEL_W)
		ci.draw_line(elbow, elbow + Vector2(float(a["side"]) * run, 0), col, 1.5)


## Turned away during the identification: an arrow on the screen's edge toward it, with the class.
func _draw_offscreen(ci: CanvasItem, f: Font, w: float, h: float, at: Vector3, info: Array, ds: String, col: Color) -> void:
	var local := _inv * (at - _eye)
	var d2 := Vector2(local.x, -local.y)
	if d2.length() < 0.01:
		d2 = Vector2(0, 1)
	d2 = d2.normalized()
	var c := Vector2(w, h) * 0.5
	var sx := (w * 0.5 - 70.0) / maxf(absf(d2.x), 0.001)
	var sy := (h * 0.5 - 70.0) / maxf(absf(d2.y), 0.001)
	if hud.lore:
		sx = minf(sx, (HudLore.tape_dx(w) - 22.0) / maxf(absf(d2.x), 0.001))
		sy = minf(sy, (h * 0.5 - 110.0) / maxf(absf(d2.y), 0.001))
	var e := c + d2 * minf(sx, sy)
	var n := d2.orthogonal()
	ci.draw_colored_polygon(PackedVector2Array([e + d2 * 14.0, e - d2 * 7.0 + n * 9.0, e - d2 * 7.0 - n * 9.0]), col)
	if hud.lore:
		return
	ci.draw_string(f, e - d2 * 34.0 + Vector2(-90, 4), Lang.t("%s  %s" % [info[0], ds]), HORIZONTAL_ALIGNMENT_CENTER, 180, 12, col)


func _prof_report(dt: float) -> void:
	_prof_frames += 1
	_prof_t += dt
	if _prof_t < 2.0:
		return
	LogBatch.out("PROF targetid %.3fms/frame (scan %.3fms each, %d scans) draw %.3fms/frame  tracks %d acq %d near %d army %d civ %d" % [
		_prof_us / 1000.0 / _prof_frames, _prof_scan_us / 1000.0 / maxf(_prof_scans, 1), _prof_scans,
		_prof_draw_us / 1000.0 / _prof_frames, _trk_n, _acq.size(), _nr_id.size(), _army.size(), _civ.size()])
	_prof_us = 0
	_prof_draw_us = 0
	_prof_frames = 0
	_prof_scan_us = 0
	_prof_scans = 0
	_prof_t = 0.0
