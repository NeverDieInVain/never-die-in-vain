class_name OrbitalDivers
extends Node
## THE ORBITAL DIVERS (the Developer 2026-12-13: "Work on a reinforcement system so if shiden is wiped out and the players squad loses
## 2 or more TSFs, there is reinforcements in the form of a UN orbital diver squad, 4 Aces that deploy from high up in entry drop
## pods (the pods blow apart before landing and smash into the ground as a weapon in their own right)"): four UN TSFs in slots
## SLOT0..SLOT0+3 (43-46), once a mission.
##
## On for a mission whose sortie's "mission" block has "reinforce": {"kind": "orbital", "own_lost": 2, "stages": [...]}; the rest is
## shared, data/orbital_divers.json (the callsign, the pilots' class, the livery, the times, the lines). StorySortie makes it.
##
## THE TRIGGER (host, _watch): the other flight (OtherWing) has no machine left up, and own_lost or more of the player's own flight are
## down (a machine lost stays counted: the pilot ejecting is a machine lost too).
## THE SHOW (every machine, from the host's two events "call" and "drop"): CP's call and the ETA on the HUD; the host picks the zone as
## the pods come in (_pick_lz: the thickest BETA near the player that's clear of every friendly); four streaks out of the sky
## (FALL_S); SPLIT_AGL up the bolts blow and the reentry shell (tools/blender/orbital_pod.py) comes apart: its nine pieces go on into the
## ground on their own, the big ones a naval shell's worth (_slam: the host's kills, every machine's blast and crater; the wreckage stays); the
## TSF drops out of the middle and burns it all off just over the ground (drive: Wingman.puppet).
## AFTER: they hold the ground they cleared for clear_s, then fly a station off the flight's lead (OtherWing.fly_station) and fight as any
## wing does; on the way home they stay and hold. OtherWing.owns() covers their slots: not the player's flight (supply, the
## roster, the debrief's losses).
## Net: sortie event "orb" ({"k": "call"} / {"k": "drop", x, z, yaw, sd}), NET_PROTOCOL 105; the guests' machines are RemotePilot puppets
## on the host's state, as the relief flight's. Log: DIVERS lines. Debug scene: orbital_divers ("divers_test").

const SLOT0 := 43
const N := 4
const CFG_PATH := "res://data/orbital_divers.json"
const GLB := "res://assets/orbital/orbital_pod.glb"
const ALBEDO := "res://assets/orbital/orbital_pod_albedo.png"
const DefenceFxS := preload("res://scripts/defence_fx.gd")
const COL := Color(0.62, 0.6, 0.78)  # (the radar's other wings' violet: OtherWing.owns)
const RADIO_COL := Color(0.56, 0.74, 1.0)  # (the UN's blue)
const STAGES := ["beach", "deploy", "reload", "heavy", "push"]

# --- the fall ---
const FALL_S := 8.0  # s from first light to the split
const V_SPLIT := 380.0  # m/s at the split
const A_FALL := 100.0  # m/s^2: how much faster it was before (the air taking it off)
const SPLIT_AGL := 450.0
const STAGGER := 0.45  # s between the four
const DIVE := 73.0  # deg below the horizon
const PODS_AT := [Vector3(-46, 0, -34), Vector3(46, 0, -34), Vector3(-46, 0, 40), Vector3(46, 0, 40)]
# --- the shell's pieces (tools/blender/orbital_pod.py, the Developer's "REENTRY SHELL" sheet): t s from the split to the ground, out m from
# the pod's own spot (each the way it came off), size the blast's, kill m round it the BETA die in, stand how far its middle is off the
# ground in the wreck, tilt rad off upright in it ---
const PIECES := [
	{"part": "toe", "t": 1.25, "out": 6.0, "size": 34.0, "kill": 45.0, "stand": 1.2, "tilt": [0.1, 0.5]},
	{"part": "spine", "t": 1.6, "out": 75.0, "size": 26.0, "kill": 34.0, "stand": 6.5, "tilt": [0.15, 0.5]},
	{"part": "plate_l", "t": 1.5, "out": 85.0, "size": 20.0, "kill": 28.0, "stand": 1.8, "tilt": [0.2, 0.7]},
	{"part": "plate_r", "t": 1.65, "out": 85.0, "size": 20.0, "kill": 28.0, "stand": 1.8, "tilt": [0.2, 0.7]},
	{"part": "crown", "t": 2.1, "out": 45.0, "size": 22.0, "kill": 30.0, "stand": 1.5, "tilt": [1.6, 2.7]},
	{"part": "side_lu", "t": 1.75, "out": 110.0, "size": 10.0, "kill": 12.0, "stand": 1.0, "tilt": [0.4, 1.3]},
	{"part": "side_ll", "t": 1.55, "out": 100.0, "size": 10.0, "kill": 12.0, "stand": 1.0, "tilt": [0.4, 1.3]},
	{"part": "side_ru", "t": 1.85, "out": 110.0, "size": 10.0, "kill": 12.0, "stand": 1.0, "tilt": [0.4, 1.3]},
	{"part": "side_rl", "t": 1.6, "out": 100.0, "size": 10.0, "kill": 12.0, "stand": 1.0, "tilt": [0.4, 1.3]},
]
const FORT_DMG := 110.0  # into a Fort-class's knees (a 46 cm shell: 150)
const HL_DMG := 600.0
# --- the TSF's own landing ---
const V_OUT := 150.0  # m/s down as it comes out
const BRAKE_A := 42.0  # m/s^2: the burn (~4 g), begun as late as it can be
const LAND_V := 5.0
const ASK_MAX := 25.0  # s CP's call may wait for the air
const LAND_S := 6.0  # s from the split till a guest takes them as down

# --- the zone ---
const CELL := 80.0
const R_IN := 260.0  # m from the player, at least
const R_OUT := 1400.0
const SAFE_R := 210.0  # m from any friendly TSF
const SAFE_UNIT := 170.0  # m from any of the army's

var s: Story
var ss: StorySortie
var m
var want := {}  # the mission's "reinforce"
var cfg := {}
var host := true
var lead := Story.Lead.new()
var _nav: FlightNav = lead.navi("DIVERS", "the divers' lead")
var members: Array = []
var pilots: Array = []
var _tsfs: Array = []  # the four machines, built in the load and kept out of the world till their pods split (_make, _out_of_the_pod)
var cs := "HALBERD"
var phase := "watch"  # watch -> asking (CP's call waiting for the air) -> called -> drop -> clear (down, holding the zone) -> station -> stay; lost
var t := 0.0  # s in this phase
var lz := Vector3.ZERO
var yaw := 0.0  # the way the pods come from, seen from the zone
var _eta := 30.0
var _chk := 0.5
var _lost := {}  # slots of the player's flight seen down
var _test := {}
var _clips: Array = []
var _banked := 0
var _rng := RandomNumberGenerator.new()
var _falls := {}  # slot -> {"burn"}: a machine on its way down (drives)

var _root: Node3D
var fx
var _parts := {}  # part -> [mesh, pivot]
var _mat: StandardMaterial3D
var _mat_hot: StandardMaterial3D
var _built: Array = []  # the four shells' pieces (a MeshInstance3D a PIECES entry), hidden till the drop
var _pods: Array = []  # {at, split, dir, t0, nodes, done, puff}
var _flying: Array = []  # {node, part, p0, v, t, T, to, ax, w, b0, size, kill, slot}
var _clock := 0.0  # s since the drop began (the visuals')
var _mm_head: MultiMesh
var _mm_tail: MultiMesh
var killed := 0
var _split_t := -1.0  # (mission s) the lead's call at the split


static func owns(slot) -> bool:
	var sl := int(slot)
	return sl >= SLOT0 and sl < SLOT0 + N


func setup(story: Story, p_ss: StorySortie, block: Dictionary) -> void:
	s = story
	ss = p_ss
	m = story.m
	want = block
	host = Net.is_host()
	cfg = Mods.read_json(CFG_PATH)
	_eta = float(cfg.get("eta", 30.0))
	_test = DebugScenes.story_cfg().get("divers_test", {})
	var fl := Radio.flight_for(m.mission_data, String(m.mission_data.get("id", "")))
	for k in cfg.get("callsigns", ["HALBERD"]):
		if String(k) != fl:
			cs = String(k)
			break
	members = ReliefFlight._make_members(m, ss, 97, ReliefFlight._pre_members)
	for k in cfg.get("lines", {}):
		var wav := "res://audio/radio/%s.wav" % String(cfg["lines"][k])
		if ResourceLoader.exists(wav):
			_clips.append(load(wav))  # (held, so the radio finds them in the cache)
	# (in the load, never on the drop's frames: the pods, the effects, the machines themselves, the pilots' faces and figures. THE
	# DROP'S HITCHES, 2026-12-14: each machine was made as its pod split, 6-7 ms a pod, and the radio drew its first sight of the four
	# faces as they came down, 7-9 ms each: eight frames of 21-27 ms against 17)
	var t0 := Time.get_ticks_usec()
	_root = Node3D.new()
	_root.name = "OrbitalDivers"
	_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (moved every frame, not every tick)
	m.world_root.add_child(_root)
	_load_pod()
	_build_pods()
	for i in N:
		_tsfs.append(_make(i))
		m.hud.warm_looks.append(members[i]["look"])  # (their faces, drawn with the wing's in the sortie's first seconds)
	Set4Figure.warm_more(_tsfs.map(func(w): return PilotFigure.look_of(w)))  # (their figures for an eject, as THE OTHER FLIGHT's)
	LogBatch.out("DIVERS on call: %s FLIGHT, at %d of the flight down and the other flight gone (built in the load: %.0f ms)" % [cs, int(want.get("own_lost", 2)), (Time.get_ticks_usec() - t0) / 1000.0])


func _livery(i: int) -> Dictionary:
	var lo: Array = cfg.get("loadouts", [])
	var liv := Livery.normalize(cfg.get("livery", {}))
	return Livery.with_loadout(liv, String(lo[i % lo.size()])) if not lo.is_empty() else liv


# --- the trigger and the phases ---

func tick(dt: float) -> void:
	t += dt
	match phase:
		"watch":
			if host:
				_watch(dt)
		"asking":
			_ask(dt)
		"called":
			_bank()
			var left := _eta - t
			_note(left)
			if host and left <= FALL_S + LAND_S:
				_pick_and_drop()
		"drop":
			_bank()
			_note(FALL_S + LAND_S - t)
			if _split_t >= 0.0 and m.mission_t - _split_t > 2.5:
				_unsay("split")  # (still behind something on the air: they're nearly down, it's no use now)
				_split_t = -1.0
			var down := true
			for w in pilots:
				down = down and not _falls.has(int(w.slot))
			if (host and pilots.size() == N and down) or (not host and t > FALL_S + STAGGER * (N - 1) + LAND_S):
				_landed()
		"clear":
			if host:
				_hold()
				if t > float(cfg.get("clear_s", 12.0)):
					_go("station")
		"station":
			if host:
				_station(dt)
		"stay":
			if host:
				_hold()
	if host and phase in ["clear", "station", "stay"] and _up_n() == 0:
		_go("lost")


func _go(p: String) -> void:
	LogBatch.out("DIVERS %.1f %s -> %s (%d up)" % [m.mission_t, phase, p, _up_n()])
	phase = p
	t = 0.0


## Is this machine still in the fight? (an ejected pilot's machine isn't)
static func _up(w) -> bool:
	return w != null and is_instance_valid(w) and bool(w.alive) and String(w.phase if "phase" in w else "mech") == "mech"


func _up_n() -> int:
	var n := 0
	for w in pilots:
		n += 1 if _up(w) else 0
	return n


func _watch(dt: float) -> void:
	_chk -= dt
	if _chk > 0.0:
		return
	_chk = 0.5
	if not _test.is_empty() and m.mission_t >= float(_test.get("at", 3.0)):
		_test_losses()
	if Game.player != null and is_instance_valid(Game.player) and not Game.player.alive:
		_lost[Net.my_slot] = true
	for w in Game.wing:
		if is_instance_valid(w) and int(w.slot) >= 1 and not OtherWing.owns(w.slot) and not TsfFight.owns(w.slot) and not _up(w):
			_lost[int(w.slot)] = true
	if _lost.size() < int(want.get("own_lost", 2)) or ss.hunt_done or ss.aborted or not (String(s.beat.get("stage", "")) in want.get("stages", STAGES)):
		return
	if ss.other == null or ss.other.pilots.is_empty() or ss.other.pilots.any(func(w): return _up(w)):
		return
	LogBatch.out("DIVERS %.1f called: the other flight gone, %d of the flight down (slots %s), beat %s" % [m.mission_t, _lost.size(), str(_lost.keys()), s.beat.get("id", "")])
	_go("asking")
	_chk = 0.0


## CP has to get it on the air before the clock starts (the radio's at its fullest just then, mates going down: the call went
## stale behind it and was never heard): said again as it's dropped, till it's being spoken; ASK_MAX s and they come all the same.
func _ask(dt: float) -> void:
	_chk -= dt
	if _chk > 0.0:
		return
	_chk = 0.5
	var id := String((cfg.get("lines", {}) as Dictionary).get("call", ""))
	if t < ASK_MAX and s.radio.EVENTS.has(id) and not (not s.radio.current.is_empty() and String(s.radio.current[0]) == id):
		if not s.radio.queue.any(func(q): return String(q[0]) == id):
			s._say(id, true)
		return
	if Net.online():
		Net.send_sortie_ev("orb", {"k": "call"})
	_call()


func _call() -> void:
	_go("called")
	var pre := Prefetch.new()  # (their voice banks on a worker, as the relief flight's)
	add_child(pre)
	for mb in members:
		pre.request(PilotVoice.DIR + String(mb["voice"]) + ".wav")


func _bank() -> void:
	if _banked >= members.size():
		return
	var key := String(members[_banked]["voice"])
	var wav := PilotVoice.DIR + key + ".wav"
	if ResourceLoader.has_cached(wav) and ResourceLoader.load_threaded_get_status(wav) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		PilotVoice.preload_bank(key)
		_banked += 1


func _note(left: float) -> void:
	if s.timer > 0.0 or (ss.relief != null and not ss.relief.done):
		return  # (the hold's clock has the line)
	s.hud.objective_note = "%s  0:%02d" % [String(cfg.get("note", "ORBITAL DIVERS")), clampi(ceili(left), 0, 59)] if left > 0.0 else ""


func _say(key: String, urgent := false) -> void:
	var id := String((cfg.get("lines", {}) as Dictionary).get(key, ""))
	if id != "" and s.radio.EVENTS.has(id):
		s._say(id, urgent)


## A line of ours still waiting its turn, taken back.
func _unsay(key: String) -> void:
	var id := String((cfg.get("lines", {}) as Dictionary).get(key, ""))
	for k in range(s.radio.queue.size() - 1, -1, -1):
		if String(s.radio.queue[k][0]) == id:
			s.radio.queue.remove_at(k)


func on_net(d: Dictionary) -> void:
	if host:
		return
	match String(d.get("k", "")):
		"call":
			if phase == "watch":
				_call()
		"drop":
			var x := float(d.get("x", INF))
			var z := float(d.get("z", INF))
			var y := float(d.get("yaw", 0.0))
			if phase in ["watch", "called"] and is_finite(x) and is_finite(z) and is_finite(y):
				_drop(Vector3(x, Terrain.height(x, z), z), y, int(d.get("sd", 1)))


# --- the zone (host) ---

func _pick_and_drop() -> void:
	var at := _pick_lz()
	var p := _eye()
	var away := Vector3(at.x - p.x, 0, at.z - p.z)
	# (in from beyond the zone, a little to one side: the whole dive is in the player's view as they look at it)
	var y := atan2(away.x, away.z) + deg_to_rad(randf_range(18.0, 36.0)) * (1.0 if randf() < 0.5 else -1.0)
	var sd := randi() % 1000000
	if Net.online():
		Net.send_sortie_ev("orb", {"k": "drop", "x": at.x, "z": at.z, "yaw": y, "sd": sd})
	_drop(at, y, sd)


func _eye() -> Vector3:
	if Game.player != null and is_instance_valid(Game.player) and Game.player.alive:
		return Game.player.pos + (Game.player.vel as Vector3).limit_length(90.0) * 5.0  # (where they'll be about then)
	for w in Game.wing:
		if _up(w) and not OtherWing.owns(w.slot):
			return w.pos
	return s.lead.pos


## The thickest BETA R_IN-R_OUT m from the player that's clear of every friendly, on ground a TSF can stand on.
func _pick_lz() -> Vector3:
	var t0 := Time.get_ticks_usec()
	var c := _eye()
	var fwd := Vector3.ZERO
	if Game.player != null and is_instance_valid(Game.player):
		fwd = -Basis(Vector3.UP, Game.player.yaw).z
	var grid: Dictionary = m.swarm.density_grid(c, R_OUT + CELL * 2.0, CELL)
	var cands: Array = []
	for g: Vector2i in grid:
		var at := Vector3((g.x + 0.5) * CELL, 0, (g.y + 0.5) * CELL)
		var to := Vector3(at.x - c.x, 0, at.z - c.z)
		var d := to.length()
		if d < R_IN or d > R_OUT:
			continue
		var n := 0
		for ox in range(-1, 2):
			for oz in range(-1, 2):
				n += int(grid.get(g + Vector2i(ox, oz), 0))
		# (the thickest first; a little for one ahead of the player and near, so it's seen)
		cands.append([n + 8.0 * fwd.dot(to / d) - d * 0.012, at, n])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	for pad in [1.0, 0.6]:
		for e in cands:
			if _lz_ok(e[1], pad):  # (nearly always one of the first few)
				var at: Vector3 = e[1]
				at.y = Terrain.height(at.x, at.z)
				LogBatch.out("DIVERS %.1f zone (%.0f, %.0f), %.0f m off, %d BETA in it (picked in %.1f ms)" % [m.mission_t, at.x, at.z, _flat(at, c), int(e[2]),
					(Time.get_ticks_usec() - t0) / 1000.0])
				return at
	var at := c + (fwd if fwd != Vector3.ZERO else Vector3.FORWARD) * 420.0
	at.y = Terrain.height(at.x, at.z)
	LogBatch.out("DIVERS %.1f no clear zone: (%.0f, %.0f), ahead of the player" % [m.mission_t, at.x, at.z])
	return at


func _lz_ok(at: Vector3, pad: float) -> bool:
	for o: Vector3 in PODS_AT:
		var q := at + o
		if Terrain.normal(q.x, q.z).y < 0.9 or (Terrain.has_sea() and Terrain.height(q.x, q.z) < Terrain.sea_level + 1.0):
			return false
	if Game.player != null and is_instance_valid(Game.player) and _flat(Game.player.pos, at) < SAFE_R * pad:
		return false
	for w in Game.wing:
		if is_instance_valid(w) and bool(w.alive) and _flat(w.pos, at) < SAFE_R * pad:
			return false
	if Game.allies != null:
		for u in Game.allies.units:
			if u.alive and _flat(u.pos, at) < SAFE_UNIT * pad:
				return false
	for f in FortClass.all:
		if is_instance_valid(f) and not f.dead and _flat(f.pos, at) < 170.0 * pad:
			return false
	return true


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- the drop (every machine) ---

func _drop(at: Vector3, y: float, sd: int) -> void:
	_go("drop")
	lz = at
	yaw = y
	_rng.seed = sd
	_clock = 0.0
	_say("drop", true)
	var from := Vector3(sin(yaw), 0, cos(yaw))  # (from the zone toward where they come from)
	var dir := (-from * cos(deg_to_rad(DIVE)) + Vector3.DOWN * sin(deg_to_rad(DIVE))).normalized()
	for i in N:
		var g := lz + PODS_AT[i] as Vector3
		g.y = Terrain.height(g.x, g.z)
		_pods.append({"at": g, "split": g + Vector3(0, SPLIT_AGL, 0), "dir": dir, "t0": i * STAGGER, "nodes": _built[i], "done": false, "puff": 0.0})
	LogBatch.out("DIVERS %.1f the pods are in: zone (%.0f, %.0f)" % [m.mission_t, lz.x, lz.z])


## The four shells and their streaks, hidden: built in the load (on the drop's own frame it was a 31 ms hitch).
func _build_pods() -> void:
	_mm_head = _streaks(11.0, Color(1.0, 0.86, 0.62, 1.0))
	_mm_tail = _streaks(8.0, Color(1.0, 0.42, 0.14, 0.75))
	for i in N:
		var nodes: Array = []
		for q in PIECES:
			var mi := MeshInstance3D.new()
			mi.mesh = _parts[q["part"]][0]
			mi.material_override = _mat_hot if q["part"] == "toe" else _mat
			mi.visible = false
			_root.add_child(mi)
			nodes.append(mi)
		_built.append(nodes)


func _streaks(width: float, tint: Color) -> MultiMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	var mt := ShaderMaterial.new()
	mt.shader = preload("res://shaders/shell_streak.gdshader")
	mt.set_shader_parameter("width", width)
	mt.set_shader_parameter("tint", tint)
	mt.set_shader_parameter("fade0", 12000.0)  # (seen from as far as the sky is)
	mt.set_shader_parameter("fade1", 20000.0)
	plane.material = mt
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.instance_count = N
	for i in N:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-40000, -500, -40000), Vector3(80000, 12000, 80000))
	_root.add_child(mmi)
	return mm


static func _streak_xf(head: Vector3, dir: Vector3, length: float) -> Transform3D:
	var x := dir.cross(Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, x.cross(dir), -dir * length), head - dir * length * 0.5)


func _process(dt: float) -> void:
	if _pods.is_empty() and _flying.is_empty():
		return
	_clock += dt
	for i in _pods.size():
		if not _pods[i]["done"]:
			_pod_tick(i, _pods[i], dt)
	var k := 0
	while k < _flying.size():
		if _piece_tick(_flying[k], dt):
			_flying.remove_at(k)
		else:
			k += 1
	if _flying.is_empty() and _pods.all(func(e): return e["done"]):
		_pods.clear()
		LogBatch.out("DIVERS %.1f the pieces are down: %d BETA killed by them" % [m.mission_t, killed])


func _pod_tick(i: int, e: Dictionary, dt: float) -> void:
	var tau := FALL_S - (_clock - float(e["t0"]))  # s to the split
	if tau > FALL_S:
		return
	var dir: Vector3 = e["dir"]
	if tau <= 0.0:
		_split(i, e)
		return
	var pos: Vector3 = (e["split"] as Vector3) - dir * (V_SPLIT * tau + 0.5 * A_FALL * tau * tau)
	var v := V_SPLIT + A_FALL * tau
	# (toe down the way it's going, its front to the side it's coming from over, each a little turned; the toe's tip at pos)
	var up := -dir
	var fwd := Vector3(dir.x, 0, dir.z).normalized().rotated(Vector3.UP, (i - 1.5) * 0.35)
	var z := -(fwd - up * fwd.dot(up)).normalized()
	var b := Basis(up.cross(z), up, z)
	for q in PIECES.size():
		var n: MeshInstance3D = e["nodes"][q]
		n.transform = Transform3D(b, pos + b * (_parts[PIECES[q]["part"]][1] as Vector3))
		n.visible = true
	var hot := clampf(1.2 - tau / FALL_S * 0.4, 0.0, 1.0)
	_mm_head.set_instance_transform(i, _streak_xf(pos - dir * 3.0, dir, 70.0 * hot + 30.0))
	_mm_tail.set_instance_transform(i, _streak_xf(pos - dir * 4.0, dir, minf(v * 0.9, 900.0)))
	e["puff"] = float(e["puff"]) - dt
	if tau < 3.5 and float(e["puff"]) <= 0.0:
		e["puff"] = 0.065  # (one a 25-45 m: they run into each other, a trail and not a row of beads)
		var g := 0.52
		fx.smoke(pos - dir * 34.0, 20.0, 46.0, 7.0, Color(g, g * 0.97, g * 0.94, 0.42))
	if not e.has("boom") and tau < 5.0:
		e["boom"] = true
		if Game.boom:
			Game.boom.play_explosion("distant", pos)  # (the air breaking over it)


## The bolts blow: the pieces on their own ways down, the TSF out of the middle.
func _split(i: int, e: Dictionary) -> void:
	e["done"] = true
	var at: Vector3 = e["split"]
	_mm_head.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_mm_tail.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	fx.flash(at, 14.0, 60.0, 0.18, Color(1.0, 0.96, 0.85, 1.0))
	fx.flash(at, 18.0, 46.0, 0.5, Color(1.0, 0.55, 0.2, 0.8))
	for k in 6:
		var o := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.5, 0.8), _rng.randf_range(-1, 1)) * 14.0
		fx.smoke(at + o, 10.0, 34.0, 6.0, Color(0.62, 0.61, 0.6, 0.6))
	if Game.boom:
		Game.boom.play_explosion("shell", at)
	for q in PIECES.size():
		var pc: Dictionary = PIECES[q]
		var n: MeshInstance3D = e["nodes"][q]
		# (off the way it was facing: a plate to the front, the spine to the back, the side panels to the sides)
		var piv: Vector3 = _parts[pc["part"]][1]
		var out := n.basis * Vector3(piv.x, 0, piv.z)
		out = Vector3(out.x, 0, out.z).normalized() if absf(piv.x) + absf(piv.z) > 1.0 else Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)
		out = out.rotated(Vector3.UP, _rng.randf_range(-0.3, 0.3))
		var to: Vector3 = (e["at"] as Vector3) + out * float(pc["out"]) * _rng.randf_range(0.6, 1.15)
		to.y = Terrain.height(to.x, to.z)
		var tt := float(pc["t"]) * _rng.randf_range(0.95, 1.08)
		var p0 := n.position
		var v := (to - p0) / tt + Vector3(0, 0.5 * 9.8 * tt, 0)  # (so it comes down exactly there)
		_flying.append({"node": n, "pc": pc, "p0": p0, "v": v, "t": 0.0, "T": tt, "to": to, "b0": n.basis, "slot": SLOT0 + i,
			"ax": Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1, 1)).normalized(), "w": _rng.randf_range(2.0, 5.0) * (0.35 if pc["part"] == "toe" else 1.0)})
		if float(pc["size"]) >= 20.0:
			fx.arc(p0, v, 9.8, tt, 26.0, Color(1.0, 0.5, 0.18, 1.0))
	var t0 := Time.get_ticks_usec()
	_out_of_the_pod(i, at - (e["dir"] as Vector3) * 6.0, e["at"])
	LogBatch.out("DIVERS %.1f pod %d apart: its TSF in the world in %.1f ms" % [m.mission_t, i + 1, (Time.get_ticks_usec() - t0) / 1000.0])


func _piece_tick(f: Dictionary, dt: float) -> bool:
	f["t"] = float(f["t"]) + dt
	var tt: float = f["t"]
	var n: MeshInstance3D = f["node"]
	if tt < float(f["T"]):
		n.position = (f["p0"] as Vector3) + (f["v"] as Vector3) * tt - Vector3(0, 4.9 * tt * tt, 0)
		n.basis = Basis(f["ax"], float(f["w"]) * tt) * (f["b0"] as Basis)
		return false
	_slam(f)
	return true


## A piece in the ground: its blast and its crater, the BETA round it dead, the wreckage left standing in it.
func _slam(f: Dictionary) -> void:
	var at: Vector3 = f["to"]
	var pc: Dictionary = f["pc"]
	var size := float(pc["size"])
	var r := float(pc["kill"])
	var toe: bool = pc["part"] == "toe"
	ShellImpact.blast(fx, at, size, 0.0, _light(), Vector3.INF, ShellImpact.NAVAL if toe else ShellImpact.HEAVY, f["v"])
	if Game.boom and size >= 20.0:
		Game.boom.play_explosion("naval" if toe else "shell", at)
	if host and m.swarm != null:
		ShellImpact.throw_tanks(m.swarm, at, r * 1.6, 6 if toe else 2)
		killed += int(m.swarm.blast_kill(at, r, int(f["slot"])))
		if size >= 20.0:
			FortClass.splash_all(at, r, FORT_DMG)
			HeavyLaser.splash_all(at, r, HL_DMG)
	if Game.player != null and is_instance_valid(Game.player) and Game.player.alive and size >= 20.0:
		var d := _flat(Game.player.pos, at)
		if d < 420.0:
			Game.player.jolt.emit((1.0 if toe else 0.45) * (1.0 - d / 420.0))
	# (what's left of it, dug in: the toe sunk, the spine and the plates standing in the ground at a lean, the crown over on its bells)
	var n: MeshInstance3D = f["node"]
	n.material_override = _mat
	n.visibility_range_end = 2500.0 if size >= 20.0 else 1200.0
	var tl: Array = pc["tilt"]
	var tilt := Basis(Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU), _rng.randf_range(tl[0], tl[1]))
	n.transform = Transform3D(tilt * Basis(Vector3.UP, _rng.randf() * TAU), at + Vector3(0, float(pc["stand"]), 0))


func _light() -> float:
	var zf = ZoneFleet.current
	return float(zf.bomb.light_k) if zf != null and is_instance_valid(zf) and zf.bomb != null else 1.0


# --- the machines ---

## One of the four, whole (its model, guns and skill), not in the world: the host's an AI wingman, a guest's the copy of it.
func _make(i: int) -> Node3D:
	var slot := SLOT0 + i
	if not host:
		var rp := RemotePilot.new()
		rp.flight = "orbital"
		rp.setup(slot, COL, _livery(i))
		rp.callsign = str(slot)
		return rp
	var off: Array = (cfg.get("slots", {}) as Dictionary).get(str(i), [0.0, 0.0, 0.0])
	var fl: Array = (cfg.get("flanks", {}) as Dictionary).get(str(i), [0.0, 0.0, 0.0])
	var wm := Wingman.new()
	wm.slot = slot
	wm.flight = "orbital"  # (THE TSF CHOICE: data/tsf_models.json)
	wm.died.connect(_on_died)
	wm.setup(str(slot), Vector3(float(off[0]), 0, float(off[2])), Vector3.ZERO, COL, _livery(i))
	wm.label = "%s-%d" % [cs, i + 1]
	wm.flank = Vector3(float(fl[0]), 0, float(fl[2]))
	var cl := String(cfg.get("class", "ACE"))
	if cl in PilotRanks.ids():
		wm.set_skill(PilotRanks.skill(cl))
		wm.pilot_class = cl
	return wm


## Pod i's machine into the world, on its way down.
func _out_of_the_pod(i: int, at: Vector3, ground: Vector3) -> void:
	var slot := SLOT0 + i
	var mb: Dictionary = members[i]
	var label := "%s-%d" % [cs, i + 1]
	PilotVoice.preload_bank(String(mb["voice"]))
	m.hud.names[slot] = [label, String(mb["callsign"])]
	Radio.CAST[str(slot)] = {"name": "%s  %s" % [label, String(mb["callsign"])], "col": RADIO_COL, "look": mb["look"], "gen": true, "voice": String(mb["voice"])}
	if i == 1:
		_say("split", true)
		_split_t = m.mission_t
	var face := s.lead.pos - ground
	var fy := atan2(-face.x, -face.z)
	var w: Node3D = _tsfs[i]
	_tsfs[i] = null  # (the world's from here)
	if host:
		var wm: Wingman = w
		wm.pos = at
		wm.yaw = fy
		wm.vel = Vector3(0, -V_OUT, 0)
		wm.puppet = self
		_falls[slot] = {"burn": false, "to": ground}
		if pilots.is_empty():
			lead.pos = ground
			lead.yaw = fy
			lead.noe = false
			lead.agl = 0.0
			lead.vel = Vector3.ZERO
		m.world_root.add_child(wm)
		Game.wing.append(wm)
		pilots.append(wm)
	else:
		var rp: RemotePilot = w
		rp.pos = at
		rp.position = at
		m.world_root.add_child(rp)
		Game.wing.append(rp)
		m.remotes[slot] = rp
		pilots.append(rp)


## Wingman.puppet: the machine on its way down, straight, its units held back till the last moment they can be.
func drives(w) -> bool:
	if not _falls.has(int(w.slot)):
		return false
	if not _up(w) or w.downed:
		_falls.erase(int(w.slot))
		w.puppet = null
		return false
	return true


func drive(w, dt: float) -> void:
	var f: Dictionary = _falls[int(w.slot)]
	var ground := Terrain.height(w.pos.x, w.pos.z)
	var h := maxf(w.pos.y - ground, 0.0)
	var vy: float = w.vel.y
	var need := (vy * vy - LAND_V * LAND_V) / (2.0 * maxf(h - 1.5, 0.6))
	if need >= BRAKE_A and not f["burn"]:
		f["burn"] = true
		if m.sfx != null and _flat(w.pos, _eye()) < 1500.0 and Game.boom:
			Game.boom.play_explosion("distant", w.pos)  # (four jump units lit at once)
	if f["burn"]:
		vy = minf(vy + need * dt, -LAND_V)
	else:
		vy = maxf(vy - 9.8 * dt, -V_OUT * 1.15)
	w.pos.y += vy * dt
	var mo = w.model
	if w.pos.y <= ground + 0.4:
		# (down: the legs take it, the dust goes out, the pilot has the controls)
		w.pos.y = ground
		w.vel = Vector3.ZERO
		w.agl = 0.0
		w.noe = false
		w.puppet = null
		_falls.erase(int(w.slot))
		for k in 8:
			var a := TAU * k / 8.0
			fx.smoke(w.pos + Vector3(cos(a) * 9.0, 2.0, sin(a) * 9.0), 7.0, 22.0, 3.5, Color(0.5, 0.46, 0.4, 0.55))
		if mo != null:
			mo.grounded = true
			mo.throttle = 0.0
	else:
		w.vel = Vector3(0, vy, 0)
		w.agl = w.pos.y - ground
		w.noe = false
		if mo != null:
			mo.stance = 1.0
			mo.haf = 0.0
			mo.throttle = 1.0 if f["burn"] else 0.15
			mo.thrust_dir = Vector3(0, 1.0 if f["burn"] else 0.2, 0)
			mo.grounded = false
			mo.arms_up = 0.0
			w._aim = -Basis(Vector3.UP, w.yaw).z
			mo.aim = w._aim_hull()
	w._prev_vel = w.vel
	w.position = w.pos
	w.rotation = Vector3(0, w.yaw, 0)


func _landed() -> void:
	_go("clear")
	s.hud.objective_note = ""
	_say("down")


func _on_died(slot: int, why: String) -> void:
	LogBatch.out("DIVERS %.1f %s-%d KIA: %s (%s, %d left)" % [m.mission_t, cs, slot - SLOT0 + 1, why, phase, _up_n()])


# --- on the ground (host) ---

## On the legs where they are: each on its flank of the lead's spot, fighting what comes (ReliefFlight._land).
func _hold() -> void:
	lead.noe = false
	lead.agl = 0.0
	lead.vel = Vector3.ZERO
	lead.pos.y = Terrain.height(lead.pos.x, lead.pos.z)


func _station(dt: float) -> void:
	if String(s.beat.get("stage", "")) == "rtb" or ss.aborted:
		_go("stay")  # (the flight's going home: they keep the ground)
		_hold()
		return
	var st: Array = cfg.get("station", [-300.0, 0.0, 60.0])
	OtherWing.fly_station(s.lead, lead, _nav, s.lead.pos + Basis(Vector3.UP, s.lead.yaw) * Vector3(float(st[0]), 0.0, float(st[2])), dt, phase)


# --- the pod (tools/blender/orbital_pod.py) ---

func _load_pod() -> void:
	var sc := (load(GLB) as PackedScene).instantiate()
	for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
		_parts[String(mi.name)] = [mi.mesh, mi.position]
	sc.free()
	_mat = StandardMaterial3D.new()
	_mat.albedo_texture = load(ALBEDO)
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat.roughness = 0.8
	_mat_hot = _mat.duplicate()
	_mat_hot.emission_enabled = true
	_mat_hot.emission = Color(1.0, 0.36, 0.1)
	_mat_hot.emission_energy_multiplier = 3.0
	var zf = ZoneFleet.current
	if zf != null and is_instance_valid(zf) and zf.fx != null:
		fx = zf.fx
	else:
		fx = DefenceFxS.new()
		fx.flash_fog_free = true
		_root.add_child(fx)


# --- tests (the debug scene "orbital_divers": "divers_test": {"at": s, "own": [slots]}) ---

func _test_losses() -> void:
	LogBatch.out("DIVERS %.1f test: the other flight and slots %s lost" % [m.mission_t, str(_test.get("own", []))])
	if ss.other != null:
		for w in ss.other.pilots:
			if _up(w) and w is Wingman:
				w._die("OVERRUN")
	for w in Game.wing.duplicate():
		if w is Wingman and _up(w) and int(w.slot) in (_test.get("own", []) as Array).map(func(q): return int(q)):
			w._die("OVERRUN")
	_test = {}


func _exit_tree() -> void:
	for i in N:
		Radio.CAST.erase(str(SLOT0 + i))
	for w in _tsfs:
		if w != null:
			w.free()  # (never called, or the sortie over first: they're out of the tree, nothing else would)
	_tsfs.clear()
