extends Node3D
## BETA GENERATORS (the Developer 2026-12-24: "constantly churns out beta at a steady rate e.g. tank class so theres always a modest
## herd near where its placed, for things like hive tunnel points"): a point the maker places (placements.gd's "generator") that
## keeps "count" BETA round it. As they're killed, others come up out of its hole one at a time, about "rate" a minute, each at
## its own moment, and walk out to their places or go for whoever's there.
##
## Its herd is one formation (a nest of its own, awake, standing at the point), EXTRA bigger than "count": those start gone
## (Swarm.gen_stow, every machine alike). Nothing is ever made in the fight: one that comes up is one of the herd's dead, whole
## again (Swarm.gen_out); a body in someone's sight stays lying there, as every recycled herd's.
## Hunters that followed a pilot off (past NEAR_R) don't count as "near", so the place fills up behind them, up to the formation.
## "total": how many come up in all after the first herd (0: no end). "off": nothing there till an event's ["waves", "op_<id>",
## "on"]; "off" stops it, and what's out stays. "hole": false for a place with a mouth of its own (a Hive's).
##
## The host decides; guests hear of each batch by the revive event ("brv" with "o": they come out of the hole, drawn from the
## host's next snapshot). Nobody within WALK_R: they're just back in the herd, nothing walks.
## Cost: per generator one native head count every TICK s, and its broken-off ones' distances; the herd itself is an ordinary
## awake herd. Held while the map has AWAKE_MAX awake or the swarm's thinking places are full.
## Tests: tools/beta_gen_test.gd, beta_gen_builder_test.gd; --genlog: a line a generator every 5 s, on every machine; --gen-cull:
## the host kills 25 of each every 12 s.

const TICK := 0.25
const NEAR_R := 600.0  # m from the hole: one of its herd
const WALK_R := 950.0  # m, a human's: they're seen coming out (under Swarm.KEEP_R: past it nobody broken off moves)
const BATCH := 4  # at most in one tick
const AWAKE_MAX := 2000  # (OpHerds.AWAKE_MAX)
const ROOM := 12  # of the swarm's thinking places left free
const JITTER := Vector2(0.5, 1.5)  # x the gap between two
const MOUND_K := 0.42  # x the tunneler's broken ground

static var live = null

var s  # Story
## [{id, nest, b: its formation, at: Vector3, keep, gap: s, total, on, due: s, made, cur: where the search for a dead one goes on}]
var gens: Array = []
var _t := 0.0
var _now := 0.0
var _log_t := 0.0
var _plog := "--genlog" in OS.get_cmdline_user_args()
var _cull := 12.0 if "--gen-cull" in OS.get_cmdline_user_args() else INF


static func wanted(mission: Dictionary) -> bool:
	return mission.get("op_generators") is Array and not (mission["op_generators"] as Array).is_empty()


## How many more than it keeps its formation has.
static func extra(keep: int) -> int:
	return clampi(keep / 2, 10, 100)


func setup(story, mission: Dictionary) -> void:
	s = story
	name = "OpGenerators"
	live = self
	for e in mission["op_generators"]:
		var bl: Array = s.swarm.nest_blobs(int(e["nest"]))
		if bl.is_empty():
			continue
		var x := float(e["at"][0])
		var z := float(e["at"][1])
		var g := {"id": String(e["id"]), "b": bl[0], "at": Vector3(x, Terrain.height(x, z), z), "keep": int(e["keep"]),
			"gap": 60.0 / float(e["rate"]), "total": int(e.get("total", 0)), "on": not bool(e.get("off", false)), "due": 0.0, "made": 0, "cur": 0}
		var n: int = (bl[0]["creatures"] as Array).size()
		bl[0]["holds"] = true  # (they walk to their places round the hole, not off toward a far pilot: Swarm._ag)
		s.swarm.gen_stow(bl[0], n if not g["on"] else maxi(n - int(g["keep"]), 0))
		gens.append(g)
		if bool(e.get("hole", true)):
			_hole(g["at"])
	LogBatch.out("GENERATORS %d: %s" % [gens.size(), ", ".join(PackedStringArray(gens.map(func(g): return "%s keeps %d, %.0f a minute%s%s" % [g["id"], g["keep"],
		60.0 / float(g["gap"]), (", %d in all" % g["total"]) if g["total"] > 0 else "", "" if g["on"] else ", off"])))])


func _exit_tree() -> void:
	if live == self:
		live = null


## The broken ground they come up through: the Tunneler's, smaller. Nothing to walk into: it's low.
func _hole(at: Vector3) -> void:
	var src: Node = (load("res://assets/beta/tunneler/tunneler.glb") as PackedScene).instantiate()
	var mi := MeshInstance3D.new()
	mi.mesh = (src.find_child("mound", true, false) as MeshInstance3D).mesh
	src.free()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/big_tunneler.gdshader")
	mi.material_override = mat
	mi.scale = Vector3.ONE * MOUND_K
	mi.position = at
	mi.rotation.y = at.x * 0.37 + at.z * 0.71
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 2500.0
	add_child(mi)


func has(g: String) -> bool:
	return gens.any(func(q): return "op_" + String(q["id"]) == g)


## An event's ["waves", "op_<id>", "on" | "off"]; host.
func switch(which: String, on: bool) -> void:
	for g in gens:
		if "op_" + String(g["id"]) == which and bool(g["on"]) != on:
			g["on"] = on
			g["due"] = _now
			LogBatch.out("GENERATORS %.1f %s %s" % [s.m.mission_t, which, "on" if on else "off"])


func _process(dt: float) -> void:
	_t += dt
	if _t < TICK or s == null or s.swarm == null:
		return
	_now += _t
	_log_t += _t
	_t = 0.0
	if _plog and _log_t >= 5.0:
		_log_t = 0.0
		for g in gens:
			LogBatch.out("GENERATORS %.0f %s %s: %d near, %d alive, %d come up" % [s.m.mission_t, "host" if Net.is_host() else "guest", g["id"], near_n(g), Scan.alive_n(s.swarm, g["b"]), g["made"]])
	if Net.is_host():
		for g in gens:
			_tick(g)
		if _now >= _cull:
			_cull += 12.0
			for g in gens:
				for c in (g["b"]["creatures"] as Array).filter(func(q): return Swarm.balive(q)).slice(0, 25):
					s.swarm.hit(c, 1000.0, Vector3.ZERO)


func _tick(g: Dictionary) -> void:
	if not g["on"] or _now < float(g["due"]) or (int(g["total"]) > 0 and int(g["made"]) >= int(g["total"])):
		return
	var room := int(g["keep"]) - near_n(g)
	if room <= 0:
		g["due"] = _now + _gap(g)  # (full: the next is a gap after one's lost, nothing saved up)
		return
	if Scan.awake_count(s.swarm) >= AWAKE_MAX:
		g["due"] = _now + 1.0
		return
	var sw = s.swarm
	var walk: bool = sw.near_human(g["at"], WALK_R)
	room = mini(room, BATCH)
	if walk:
		room = mini(room, sw.max_active - ROOM - sw._active.size())
	if int(g["total"]) > 0:
		room = mini(room, int(g["total"]) - int(g["made"]))
	if room <= 0:
		g["due"] = _now + 0.5
		return
	var n := 0
	while n < room and float(g["due"]) <= _now:
		g["due"] = float(g["due"]) + _gap(g)
		n += 1
	g["due"] = maxf(float(g["due"]), _now)
	var got: Array = sw.gen_out(g["b"], n, g["at"], walk, int(g["cur"]))
	g["made"] = int(g["made"]) + int(got[0])
	g["cur"] = got[1]


func _gap(g: Dictionary) -> float:
	return float(g["gap"]) * randf_range(JITTER.x, JITTER.y)


## Its living BETA at the place: the mass, and the broken-off within NEAR_R.
func near_n(g: Dictionary) -> int:
	var b: Dictionary = g["b"]
	var n: int = Scan.mass_n(s.swarm, b)
	if Scan.alive_n(s.swarm, b) == n:
		return n
	var at: Vector3 = g["at"]
	for c in b["creatures"]:
		if Swarm.balive(c) and Swarm.bdet(c):
			var p: Vector3 = Swarm.bpos(c)
			if (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z) < NEAR_R * NEAR_R:
				n += 1
	return n
