class_name Defences
extends Node3D
## Front-line defensive positions, built from a mission's "defences" block (DATA below): zig-zag
## trench lines with sandbag parapets, timber revetments, duckboards and firing steps, and the
## communication trenches between them; wire belts, hedgehog fields and minefield signs out in
## front; concrete bunkers and pillboxes, a command post with its radio mast, ammo dumps and
## searchlights behind; guns that fight (HMG nests, twin 35 mm autocannons, the anti-BETA heavy
## gun turret, mortar pits, rocket batteries); and the little soldiers manning it all.
##
## How it stays exact and cheap:
## - The trenches are earthworks RAISED on the ground (berms, parapet and parados), not cut into
##   it, so Terrain.height() and the terrain shader (height.gdshaderinc) stay untouched and
##   identical, and so do the swarm's and the lasers' inlined copies of it. Every vertex is
##   draped on Terrain.height at build time, so the strips follow the ground as exactly as the
##   terrain mesh itself (4 m grid). The floor between the berms is the ground.
## - Everything static (trenches, wire, hedgehogs, signs, crates, masts) is baked into one mesh
##   per SECTOR m of line, plus a berms-only far mesh: 2 draws per sector, with visibility
##   ranges. Emplacements are 2 MultiMeshes per kind (base, turning gun) for the whole map.
##   Soldiers: one MultiMesh per sector, posed and animated in shaders/soldier.gdshader.
##   Fire, smoke and explosions: defence_fx.gd (the GPU animates them from their spawn data).
## - Guns run a light per-tick loop (cooldown, slew, fire) and pick targets at staggered low
##   rates from the BETA picture (defence_picture.gd; no per-frame allocation). Trench sections
##   think at 1 Hz. main.gd calls tick() every physics tick (after Allies.update).
## - Placement is deterministic from the data and its seed (unit ids match on every machine).
##   The host decides everything that matters (damage, destruction, who is shooting at what);
##   clients are told (Net.send_defence_state / send_defence_fire) and draw the fire themselves.
##
## The BETA go for the line through the shared Allies registry (scripts/allies.gd: each section,
## gun and structure is a DefUnit registered there; only the few the BETA are nearest are exposed
## as prey at once, see defence_picture.gd): trench sections lose soldiers to bites, claws and Tank-class jumping in;
## emplacements are bitten, clawed and trampled into smoking wrecks; an ammo dump cooks off.
##
## DATA (mission JSON "defences"):
##   {"seed": 1, "garrison": "full" | "half" | "skeleton" | "none",
##    "lines": [{"line": [[x, z], ...], "front": [dx, dz] (toward the enemy; default north) or
##               "enemy": [x, z], "depth": 2 (trench rows), "row_gap": 70, "comm_every": 220,
##               "bunkers": 4, "pillboxes": 0, "wire": true, "hedgehogs": true, "mines": true,
##               "searchlights": 600 (m apart, 0 none), "command": true, "ammo": 2,
##               "guns": [{"type": "hmg", "count": 8} | {"type": "autocannon", "every": 400} | ...],
##               "garrison": ...}],
##    "positions": [{"prefab": <kind> | "strongpoint" | "mortar_battery" | "heavy_battery",
##                   "at": [x, z] or a zone point name, "facing": deg (0 = north, 90 = east) or
##                   "front": [dx, dz]; "id": its name (lost_of: a custom mission's "loss" event), "hp": over
##                   the kind's own, "mast": true (a command post's radio mast)}]}
##   A single line can also sit at the top level: {"line": [...], "depth": 2, "guns": [...]}.
##   Kinds: hmg, autocannon, heavy, mortar, rockets, bunker, pillbox, command, ammo.
##   A mission formation with "assault": true is driven at the line (assault_speed m/s, default
##   9) rather than halting out of reach as formations do when the wing is near (swarm ENGAGE_R).

const DM := preload("res://scripts/defence_meshes.gd")
const Infantry := preload("res://scripts/infantry.gd")
const DFx := preload("res://scripts/defence_fx.gd")
const DAudio := preload("res://scripts/defence_audio.gd")
const Picture := preload("res://scripts/defence_picture.gd")


## One of the line's units as the swarm and the Allies registry see it (Allies' duck-typed unit
## contract: slot, pos, sim_pos, vel, agl, alive, radius, ally_hit, ally_latched). exposed: the
## BETA hunt it now (Allies.swarm_targets takes only exposed defences units).
class DefUnit extends RefCounted:
	var slot := 0  # (Allies.register)
	var nid := 0  # its index in Defences.units: the network id
	var kind := ""
	var owner: Object  # the Defences
	var idx := -1  # structure index g, or -1 - section index
	var pos := Vector3.ZERO
	var sim_pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var agl := 0.0
	var alive := true
	var targetable := true
	var radius := 4.0
	var threat := INF
	var exposed := false

	func set_pos(p: Vector3) -> void:
		pos = p
		sim_pos = p

	func ally_hit(part: String, amount: float, kind_: String) -> void:
		owner.ally_hit(self, part, amount, kind_)

	func ally_latched(count: int) -> void:
		owner.ally_latched(self, count)

const SECTOR := 400.0  # m of line per static mesh / soldier group
const NEAR_END := 1700.0  # detailed sector mesh drawn to here
const FAR_END := 7000.0
const FX_R := 4500.0  # fire is drawn within this of the pilot (it's still fought further off)
const SOLDIER_HP := 5.0
const KINDS := ["hmg", "autocannon", "heavy", "mortar", "rockets", "bunker", "pillbox", "command", "ammo"]
## Per kind. hp, armour (x incoming BETA damage), r (footprint), crew; guns: range / min (m),
## rate (rounds/s), burst [min, max] rounds and pause [min, max] s between bursts, dmg per round,
## hit (chance per round at 300 m), splash (m), slew (deg/s), arc (deg either side of its
## facing it can traverse), mask (BETA kinds it engages: 1 tank, 2 soldier, 4 grappler,
## 8 destroyer), big (prefers big ones), tracer (every nth round), pivot (where its gun turns,
## base frame), muz (the muzzle, gun frame), think (s between target checks).
const STATS := {
	"hmg": {"hp": 16.0, "armour": 1.0, "r": 3.0, "crew": 2, "range": 950.0, "min": 0.0, "rate": 9.0, "burst": [7, 16], "pause": [0.4, 1.3],
		"dmg": 0.45, "hit": 0.3, "splash": 0.0, "slew": 90.0, "arc": 180.0, "mask": 7, "big": false, "tracer": 2, "sound": "def_hmg",
		"pivot": Vector3(0, 0.95, 0), "muz": Vector3(0, 0.1, -1.35), "think": 0.3},
	"bunker": {"hp": 150.0, "armour": 0.3, "r": 4.5, "crew": 0, "range": 1000.0, "min": 0.0, "rate": 10.0, "burst": [8, 18], "pause": [0.4, 1.2],
		"dmg": 0.45, "hit": 0.3, "splash": 0.0, "slew": 70.0, "arc": 55.0, "mask": 7, "big": false, "tracer": 2, "sound": "def_hmg",
		"pivot": Vector3(0, 1.55, -2.7), "muz": Vector3(0, 0, -0.9), "think": 0.3},
	"pillbox": {"hp": 100.0, "armour": 0.35, "r": 3.2, "crew": 0, "range": 950.0, "min": 0.0, "rate": 9.0, "burst": [6, 14], "pause": [0.5, 1.4],
		"dmg": 0.45, "hit": 0.3, "splash": 0.0, "slew": 70.0, "arc": 75.0, "mask": 7, "big": false, "tracer": 2, "sound": "def_hmg",
		"pivot": Vector3(0, 1.45, 0), "muz": Vector3(0, 0, -3.4), "think": 0.3},
	"autocannon": {"hp": 40.0, "armour": 0.8, "r": 4.5, "crew": 3, "range": 2200.0, "min": 30.0, "rate": 5.0, "burst": [4, 9], "pause": [0.6, 1.5],
		"dmg": 1.6, "hit": 0.45, "splash": 4.0, "slew": 55.0, "arc": 180.0, "mask": 15, "big": true, "tracer": 1, "sound": "def_ac",
		"pivot": Vector3(0, 1.05, 0), "muz": Vector3(0.65, 0.35, -4.6), "think": 0.3},
	"heavy": {"hp": 280.0, "armour": 0.3, "r": 6.5, "crew": 2, "range": 3800.0, "min": 120.0, "rate": 0.22, "burst": [1, 1], "pause": [0.0, 0.0],
		"dmg": 32.0, "hit": 0.85, "splash": 14.0, "slew": 20.0, "arc": 180.0, "mask": 13, "big": true, "tracer": 1, "sound": "def_heavy",
		"pivot": Vector3(0, 3.3, 0), "muz": Vector3(0, 1.2, -12.4), "think": 0.5, "speed": 850.0},
	"mortar": {"hp": 20.0, "armour": 1.0, "r": 3.0, "crew": 3, "range": 3200.0, "min": 200.0, "rate": 0.3, "burst": [1, 1], "pause": [0.0, 0.0],
		"dmg": 3.0, "hit": 1.0, "splash": 15.0, "kill_r": 3.5, "indirect": true, "flight": [8.0, 13.0], "slew": 40.0, "arc": 180.0, "mask": 15,
		"big": false, "tracer": 1, "sound": "def_mortar", "pivot": Vector3(0, 0, 0), "muz": Vector3(0, 1.2, -0.5), "think": 1.0},
	"rockets": {"hp": 55.0, "armour": 0.8, "r": 5.0, "crew": 2, "range": 8000.0, "min": 700.0, "rate": 6.0, "burst": [16, 16], "pause": [30.0, 30.0],
		"dmg": 4.0, "hit": 1.0, "splash": 20.0, "kill_r": 6.0, "indirect": true, "flight": [9.0, 15.0], "slew": 25.0, "arc": 180.0, "mask": 15,
		"big": false, "tracer": 1, "sound": "def_rockets", "pivot": Vector3(0, 1.2, 0), "muz": Vector3(0, 1.4, -1.6), "think": 1.0},
	"command": {"hp": 120.0, "armour": 0.5, "r": 5.0, "crew": 4, "range": 0.0},
	"ammo": {"hp": 40.0, "armour": 0.8, "r": 5.0, "crew": 1, "range": 0.0},
}
## Where a kind's crew stand (base frame) and how: [x, z, pose].
const CREW := {
	"hmg": [[0.55, 0.75, 7], [-0.8, 0.9, 6]],
	"autocannon": [[1.5, 0.9, 6], [-1.5, 1.0, 9], [0.4, 2.4, 8]],
	"heavy": [[3.0, 6.0, 9], [-3.2, 6.2, 2]],
	"mortar": [[0.8, 0.4, 8], [-0.9, 0.6, 6], [0.2, 1.6, 9]],
	"rockets": [[3.0, 3.5, 9], [-3.0, 3.2, 2]],
	"command": [[-2.5, 4.0, 9], [-1.6, 4.4, 0], [1.6, 3.8, 1], [5.0, -1.0, 2]],
	"ammo": [[5.5, 1.0, 0]],
}
const ST_IDLE := 0
const ST_ALERT := 1
const ST_FIRING := 2
const NET_DESTROYED := 2
const NET_ALIVE := 3
const NET_STATE := 4
const BLOW_MOST := 0.001  # a structure with a health of its own: the most one blow takes, of the whole (a charge or a Grappler-class's claw is a kill: 999)
const NET_HP := 5  # (a named position's: its health, %)

var data := {}
var rng := RandomNumberGenerator.new()
var allies: Allies
var pic  # Picture: the BETA picture and the exposure of our units
var units: Array = []  # DefUnit, by network id
var inf
var fx
var audio
var authority := true
var _clock := 0.0
var _scream_t := -10.0  # _clock of the last man heard dying in the trench (def_scream: one every SCREAM_GAP at most)
const SCREAM_GAP := 0.9
const SCREAM_R := 650.0  # heard from the cockpit only this close (the radio's army net carries the rest)
var _mat: Material
var _sectors := {}  # sector key -> {"near": MB (clutter), "trench": MB (the trenches near), "far": MB (the trenches far), "sum": Vector3, "n": int}
var _lines: Array = []  # [pts PackedVector2Array, cum PackedFloat32Array, front Vector2] per line (assault target)
var fire_trench := PackedVector2Array()  # the first line's longest fire-trench run

# --- structures (guns, bunkers, the command post, ammo dumps): index g ---
var g_kind := PackedByteArray()
var g_pos := PackedVector3Array()
var g_rest := PackedFloat32Array()  # its facing (yaw, 0 = -z)
var g_yaw := PackedFloat32Array()  # its gun's yaw now
var g_hp := PackedFloat32Array()
var g_alive := PackedByteArray()
var g_cd := PackedFloat32Array()
var g_burst := PackedInt32Array()  # rounds left in this burst
var g_round := PackedInt32Array()
var g_tgt := PackedInt32Array()  # the creature it's shooting at (-1: none / area fire)
var g_aim := PackedVector3Array()
var g_has := PackedByteArray()  # engaged (has an aim point)
var g_think := PackedFloat32Array()
var g_net := PackedFloat32Array()
var g_sent := PackedInt32Array()
var g_lat := PackedInt32Array()
var g_ok := PackedByteArray()  # its gun is laid on the aim (the trigger may pull between aims)
var g_inst := PackedInt32Array()  # its instance in its kind's MultiMeshes
var g_wreck := PackedFloat32Array()  # s since destroyed (-1 alive)
var g_smoke := PackedFloat32Array()
var g_crew: Array[PackedInt32Array] = []
var g_unit: Array = []
var _base_mm: Array = []  # by kind
var _gun_mm: Array = []
var _kn := PackedInt32Array()
var _kst: Array = []  # STATS by kind index

# --- trench sections: index s ---
var s_unit: Array = []
var s_pos := PackedVector3Array()
var s_front := PackedVector2Array()
var s_sold: Array[PackedInt32Array] = []
var s_alive := PackedInt32Array()
var s_state := PackedByteArray()
var s_think := PackedFloat32Array()
var s_lat := PackedInt32Array()
var s_row := PackedByteArray()
var s_shout := PackedFloat32Array()

# --- shells in flight (damage and sound on arrival; their visuals were scheduled at launch) ---
const IMPACTS := 256
var _i_t := PackedFloat64Array()
var _i_at := PackedVector3Array()
var _i_g := PackedInt32Array()
var _i_cid := PackedInt32Array()
var _i_n := 0

# --- assault formations ---
var _assault: Array = []  # [blob index, speed]

var _shots_t := 0.0
var _shots_n := 0.0
var _crackle_t := 0.0
var _prof_on := OS.get_cmdline_user_args().has("--prof")
var _pf := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])  # guns, sections, impacts, wrecks, assault us; ticks; worst of each
var g_most := {}  # a structure with a health of its own (a position's "hp") -> the most one blow takes off it (BLOW_MOST)
var named := {}  # a position's "id" -> {"g": its structures, "hp": theirs whole, "sent": % the clients last heard, "t"}
var stats := {"rounds": 0, "shells": 0, "kills_hit": 0, "destroyed": 0, "soldiers_lost": 0}


var _laps := ""
const TRENCH_CODE := 2  # (the trenches' build cache key: bump when DefenceMeshes.trench's output changes; 2: UV / UV2 for trench.gdshader)


func setup(mission: Dictionary) -> void:
	var t0 := Time.get_ticks_msec()
	data = mission.get("defences", {})
	authority = Net.is_host()
	rng.seed = int(data.get("seed", 1))
	allies = Game.allies
	pic = Picture.new()
	pic.units = units
	Net.defence_state.connect(_on_net_state)
	Net.defence_fire.connect(_on_net_fire)
	_mat = DM.material()
	fx = DFx.new()
	add_child(fx)
	audio = DAudio.new()
	add_child(audio)
	inf = Infantry.new()
	for k in KINDS.size():
		_kst.append(STATS[KINDS[k]])
		_kn.append(0)
	var lines: Array = (data.get("lines", []) as Array).duplicate()
	if data.has("line"):
		lines.push_front(data)
	# The trenches' geometry from the build cache (DefenceMeshes.trench_begin: per run, by its inputs and the RNG's
	# state; a hit leaves the RNG as the run would have). The entry is for this ground and this code.
	var tkey := ""
	if BuildCache.enabled():
		var T = Terrain
		tkey = BuildCache.digest(BuildCache.code_key("defence_trench", TRENCH_CODE, ["res://scripts/defence_meshes.gd", "res://scripts/terrain.gd"]) + [
			T.zone, T.loaded_version, T.relief_on, T.road_a1, T.road_p1, T.road_a2, T.road_p2, T.road_ph, T.road_x0, T.micro_step, T.micro_z0, T.micro_z1,
			T.heights, T.flat, T.farm, data])  # (data: this mission's lines: each line-up its own entry)
		DM.trench_begin(BuildCache.fetch("defence_trench", tkey).get("runs", {}))
	var t1 := Time.get_ticks_msec()
	for li in lines.size():
		_build_line(lines[li], li)
	var t2 := Time.get_ticks_msec()
	for p in data.get("positions", []):
		_build_position(p)
	var t3 := Time.get_ticks_msec()
	if tkey != "":
		var tr: Array = DM.trench_end()
		if int(tr[2]) > 0:
			BuildCache.store("defence_trench", tkey, {"runs": tr[0]})  # (only the runs this line used: a stale one never piles up)
	_commit()
	var t4 := Time.get_ticks_msec()
	if Game.swarm != null and Game.swarm.has_method("set_line"):
		Game.swarm.set_line(s_pos)  # (the Destroyer-class vanguard runs at the line: Swarm.D_VANGUARD_R)
	_assault_setup(mission)
	_laps = "setup %d, lines %d, positions %d, commit %d, assault %d" % [t1 - t0, t2 - t1, t3 - t2, t4 - t3, Time.get_ticks_msec() - t4]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dcam=") or arg == "--skycam":  # tests: the showcase camera
			add_child(preload("res://scripts/frontline_cam.gd").new())
			break
		if arg.begins_with("--soldiercam"):  # tests: close-ups of the infantry figures
			add_child(preload("res://scripts/soldier_cam.gd").new())
			break
	LogBatch.out("DEFENCES built in %d ms (%s): %d lines, %d sectors, %d structures, %d trench sections, %d soldiers, %d units" % [
		Time.get_ticks_msec() - t0, _laps, lines.size(), _sectors.size(), g_kind.size(), s_unit.size(), inf.count, units.size()])


# --- the line: geometry helpers ------------------------------------------------------------

static func _v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


func _place_of(at) -> Vector2:
	if at is Array:
		return _v2(at)
	var p := Terrain.point(String(at))
	return Vector2(float(p.get("x", 0.0)), float(p.get("z", 0.0)))


static func _yaw_of(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


## Point, tangent and front-facing normal at arc length s along a polyline.
static func _at(pts: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Vector2:
	var n := pts.size()
	s = clampf(s, 0.0, cum[n - 1])
	var i := 0
	while i < n - 2 and cum[i + 1] < s:
		i += 1
	var seg := cum[i + 1] - cum[i]
	return pts[i].lerp(pts[i + 1], (s - cum[i]) / maxf(seg, 0.001))


static func _tan(pts: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Vector2:
	var a := _at(pts, cum, s - 6.0)
	var b := _at(pts, cum, s + 6.0)
	return (b - a).normalized()


static func _normal(pts: PackedVector2Array, cum: PackedFloat32Array, s: float, front: Vector2) -> Vector2:
	var t := _tan(pts, cum, s)
	var n := Vector2(-t.y, t.x)
	return n if n.dot(front) >= 0.0 else -n


## Can a trench / a position go here? Not in water, not on the road, inside the map.
static func _blocked(p: Vector2, road_gap := 14.0) -> bool:
	if not Terrain.in_bounds(p.x, p.y):
		return true
	if Terrain.zone_at(p.x, p.y).b > 0.05:
		return true
	return absf(p.x - Terrain.road_x(p.y)) < road_gap


func _sector(li: int, s: float) -> Dictionary:
	var key := li * 1000 + int(s / SECTOR)
	if not _sectors.has(key):
		_sectors[key] = {"near": DM.MB.new(), "trench": DM.MB.new(), "far": DM.MB.new(), "sum": Vector3.ZERO, "n": 0, "group": _sectors.size(), "wire": []}
	return _sectors[key]


## A trench's trace: the line offset `off` m toward the front, zig-zagging +-amp every half
## period, cut into runs where it's blocked; points every <= 3 m. Returns [[pts, s], ...] with
## s the main line's arc length at each point (for sectors and sections).
func _trace(pts: PackedVector2Array, cum: PackedFloat32Array, front: Vector2, off: float, amp: float, period: float) -> Array:
	var total := cum[cum.size() - 1]
	var keys: Array[Vector2] = []
	var ks := PackedFloat32Array()
	var k := 0
	var half := period * 0.5
	while k * half <= total + 0.01:
		var s := minf(k * half, total)
		var z := 0.0 if amp <= 0.0 else (amp if k % 2 == 1 else -amp)
		keys.append(_at(pts, cum, s) + _normal(pts, cum, s, front) * (off + z))
		ks.append(s)
		k += 1
	var runs: Array = []
	var cur := PackedVector2Array()
	var cur_s := PackedFloat32Array()
	for i in keys.size() - 1:
		var a := keys[i]
		var b := keys[i + 1]
		var n := maxi(1, ceili(a.distance_to(b) / 3.0))
		for j in n + (1 if i == keys.size() - 2 else 0):
			var t := float(j) / n
			var p := a.lerp(b, t)
			var s := lerpf(ks[i], ks[i + 1], t)
			if _blocked(p):
				if cur.size() >= 3:
					runs.append([cur, cur_s])
				cur = PackedVector2Array()
				cur_s = PackedFloat32Array()
				continue
			cur.append(p)
			cur_s.append(s)
	if cur.size() >= 3:
		runs.append([cur, cur_s])
	return runs


## Add a trench run to the sector meshes, splitting it where it crosses into another sector.
func _trench_run(li: int, run: Array, front: Vector2, style: int) -> void:
	var pts: PackedVector2Array = run[0]
	var ss: PackedFloat32Array = run[1]
	var a := 0
	while a < pts.size() - 1:
		var key := int(ss[a] / SECTOR)
		var b := a + 1
		while b < pts.size() - 1 and int(ss[b] / SECTOR) == key:
			b += 1
		var part := pts.slice(a, b + 1)
		var sec := _sector(li, ss[a])
		DM.trench(sec["trench"], sec["far"], part, front, style, rng)
		sec["sum"] = (sec["sum"] as Vector3) + Vector3(part[0].x, 0, part[0].y)
		sec["n"] = int(sec["n"]) + 1
		a = b


func _build_line(L: Dictionary, li: int) -> void:
	var raw: Array = L.get("line", [])
	if raw.size() < 2:
		return
	var pts := PackedVector2Array()
	for p in raw:
		pts.append(_place_of(p))
	var cum := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total := cum[cum.size() - 1]
	var front := Vector2(0, -1)
	if L.has("front"):
		front = _v2(L["front"]).normalized()
	elif L.has("enemy"):
		front = (_v2(L["enemy"]) - _at(pts, cum, total * 0.5)).normalized()
	_lines.append([pts, cum, front])
	if bool(L.get("hasty", false)):
		# A HASTY LINE (REFUGEE (NEW), the Developer 2026-11-02: "there shouldn't be trenches ... this is an evac of a
		# place that is civvy and not defended, so army guys are just on sandbags, tanks, IFVs"): no trenches, wire,
		# bunkers or communication trenches: sandbagged gun pits along it every "every" m ("guns" kinds in turn), the
		# line itself still there for THE LINE POSTS (the flight's firing positions along it) and the front.
		var kinds: Array = L.get("pits", ["hmg", "hmg", "autocannon"])
		var every := float(L.get("every", 90.0))
		var yaw := _yaw_of(front)
		var k := 0
		var s := every * 0.5
		while s < total:
			_structure(String(kinds[k % kinds.size()]), li, _at(pts, cum, s), yaw)
			k += 1
			s += every
		return
	var depth := clampi(int(L.get("depth", 2)), 1, 3)
	var gap := float(L.get("row_gap", 70.0))
	var garrison := String(L.get("garrison", data.get("garrison", "full")))
	var per: float = {"full": 8.0, "half": 16.0, "skeleton": 36.0}.get(garrison, 0.0)
	var srng := RandomNumberGenerator.new()
	srng.seed = rng.seed * 31 + li
	# Trench rows: the fire trench in front, support trenches behind; their sections.
	for r in depth:
		var off := -r * gap
		var runs := _trace(pts, cum, front, off, 4.0 if r == 0 else 1.5, 22.0 if r == 0 else 46.0)
		for run in runs:
			_trench_run(li, run, front, 0 if r == 0 else 1)
			if r == 0 and li == 0 and (run[0] as PackedVector2Array).size() > fire_trench.size():
				fire_trench = run[0]  # (the showcase camera walks it)
		_sections(li, runs, front, r, per, srng)
	# Communication trenches between the rows, and back from the last one.
	var comm := float(L.get("comm_every", 220.0))
	var k := 0
	while (k + 0.5) * comm < total:
		var s := (k + 0.5) * comm + srng.randf_range(-20.0, 20.0)
		var n := _normal(pts, cum, s, front)
		var base := _at(pts, cum, s)
		var rows := depth if k % 2 == 0 else depth - 1
		for r in rows:
			var a := base + n * (-r * gap - 3.0)
			var b := base + n * (-(r + 1) * gap + (3.0 if r + 1 < depth else -10.0))
			if r + 1 >= depth:
				b = base + n * (-(depth - 1) * gap - 55.0)
			var path := _zig(a, b, 3.0, 14.0)
			if path.size() >= 3:
				var ss := PackedFloat32Array()
				ss.resize(path.size())
				ss.fill(s)
				_trench_run(li, [path, ss], front, 2)
				# Runners up and down it.
				if per > 0.0:
					for q in 2:
						var i0 := srng.randi_range(0, path.size() - 3)
						var leg := (path[i0 + 1] - path[i0]).normalized()
						inf.add(_sector(li, s)["group"], Vector3(path[i0].x, 0, path[i0].y), _yaw_of(leg), Infantry.POSE_RUN,
							srng.randf(), clampf(path[i0].distance_to(path[mini(i0 + 4, path.size() - 1)]), 4.0, 12.0), 0.11)
		k += 1
	# Out in front: wire belts, hedgehogs, minefield signs; craters in no man's land.
	for wov in ([26.0, 38.0] if bool(L.get("wire", true)) else []):
		var wo: float = wov
		var s := 0.0
		while s + 6.0 < total:
			var p0 := _at(pts, cum, s) + _normal(pts, cum, s, front) * wo
			var p1 := _at(pts, cum, s + 6.0) + _normal(pts, cum, s + 6.0, front) * wo
			if not _blocked(p0, 6.0) and not _blocked(p1, 6.0):
				var d := Vector3(p1.x - p0.x, 0, p1.y - p0.y).normalized()
				var xf := Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), Vector3(p0.x, Terrain.height(p0.x, p0.y), p0.y))
				_sector(li, s)["wire"].append([xf, p0.distance_to(p1)])  # (drawn as instances: _wire_draw)
			s += 6.0
	if bool(L.get("hedgehogs", true)):
		for row in 3:
			var s := 5.0 + row * 5.5
			while s < total:
				var p := _at(pts, cum, s) + _normal(pts, cum, s, front) * (62.0 + row * 12.0 + srng.randf_range(-2.0, 2.0))
				if not _blocked(p, 0.0):
					var xf := Transform3D(Basis(Vector3.UP, srng.randf() * TAU), Vector3(p.x, Terrain.height(p.x, p.y), p.y))
					DM.hedgehog(_sector(li, s)["near"], xf)
				s += 11.0
		# A road through the line is blocked with hedgehogs at the fire trench.
		for i in range(1, 60):
			var s := total * i / 60.0
			var p := _at(pts, cum, s)
			if absf(p.x - Terrain.road_x(p.y)) < 12.0:
				for q in 4:
					var o := p + _normal(pts, cum, s, front) * (q * 4.0 - 4.0) + _tan(pts, cum, s) * srng.randf_range(-8.0, 8.0)
					DM.hedgehog(_sector(li, s)["near"], Transform3D(Basis(Vector3.UP, srng.randf() * TAU), Vector3(o.x, Terrain.height(o.x, o.y), o.y)))
	if bool(L.get("mines", true)):
		var s := 10.0
		while s < total:
			var p := _at(pts, cum, s) + _normal(pts, cum, s, front) * 33.0
			if not _blocked(p, 6.0):
				var xf := Transform3D(Basis(Vector3.UP, _yaw_of(front) + srng.randf_range(-0.2, 0.2)), Vector3(p.x, Terrain.height(p.x, p.y), p.y))
				DM.mine_sign(_sector(li, s)["near"], xf)
			s += 45.0
	if Game.gore:
		for i in int(total / 60.0):
			var s := srng.randf() * total
			var p := _at(pts, cum, s) + _normal(pts, cum, s, front) * srng.randf_range(45.0, 420.0)
			Game.gore.crater(Vector3(p.x, Terrain.height(p.x, p.y), p.y), srng.randf_range(3.0, 8.0))
	# Searchlights, crates.
	var sl := float(L.get("searchlights", 600.0))
	if sl > 0.0:
		var s := sl * 0.5
		var r := mini(1, depth - 1)
		while s < total:
			var p := _at(pts, cum, s) + _normal(pts, cum, s, front) * (-r * gap - 6.0)
			if not _blocked(p, 8.0):
				DM.searchlight(_sector(li, s)["near"], Transform3D(Basis(Vector3.UP, _yaw_of(front)), Vector3(p.x, Terrain.height(p.x, p.y), p.y)))
			s += sl
	var s2 := 40.0
	while s2 < total:
		var p := _at(pts, cum, s2) + _normal(pts, cum, s2, front) * (-(depth - 1) * gap - 9.0)
		if not _blocked(p, 8.0):
			DM.crates(_sector(li, s2)["near"], Transform3D(Basis(Vector3.UP, srng.randf() * TAU), Vector3(p.x, Terrain.height(p.x, p.y), p.y)), srng)
		s2 += 90.0
	# Structures.
	var behind := -(depth - 1) * gap
	if bool(L.get("command", true)):
		var p := _free_spot(li, pts, cum, front, total * 0.5, behind - 32.0)
		if p.x != INF:
			_structure("command", li, p, _yaw_of(front))
			var m := p + Vector2(front.y, -front.x) * 9.0
			DM.radio_mast(_sector(li, total * 0.5)["near"], Transform3D(Basis(), Vector3(m.x, Terrain.height(m.x, m.y), m.y)), 18.0)
	var n_ammo := int(L.get("ammo", 2))
	for i in n_ammo:
		var p := _free_spot(li, pts, cum, front, total * (i + 0.5) / n_ammo + 35.0, behind - 48.0)
		if p.x != INF:
			_structure("ammo", li, p, _yaw_of(front))
	_spread(li, pts, cum, front, "bunker", int(L.get("bunkers", 0)), 0.0, 5.5)
	_spread(li, pts, cum, front, "pillbox", int(L.get("pillboxes", 0)), 0.0, -gap + 4.0 if depth > 1 else 4.0)
	for gspec in L.get("guns", []):
		var kind := String(gspec.get("type", "hmg"))
		if not STATS.has(kind):
			push_warning("defences: unknown gun type %s" % kind)
			continue
		if gspec.has("at"):
			var p := _place_of(gspec["at"])
			_structure(kind, li, p, deg_to_rad(float(gspec["facing"])) * -1.0 if gspec.has("facing") else _yaw_of(front))
			continue
		var count := int(gspec.get("count", 0))
		if gspec.has("every"):
			count = maxi(1, int(total / float(gspec["every"])))
		var off: float = {"hmg": 3.5, "autocannon": -gap * 0.45 if depth > 1 else -28.0, "heavy": behind - 40.0, "mortar": behind - 62.0,
			"rockets": behind - 260.0, "bunker": 5.5, "pillbox": 4.0, "command": behind - 32.0, "ammo": behind - 48.0}[kind]
		off += float(gspec.get("offset", 0.0))
		_spread(li, pts, cum, front, kind, count, 0.37 if kind in ["hmg"] else 0.0, off, int(gspec.get("group", 2 if kind == "mortar" else 1)))


## A zig-zag path from a to b (points every <= 3 m), stopping where it's blocked.
func _zig(a: Vector2, b: Vector2, amp: float, period: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var d := b - a
	var len := d.length()
	if len < 4.0:
		return out
	var f := d / len
	var side := Vector2(-f.y, f.x)
	var nk := maxi(2, int(len / (period * 0.5)))
	var prev := a
	out.append(a)
	for k in range(1, nk + 1):
		var t := float(k) / nk
		var p := a + d * t + side * (0.0 if k == nk else (amp if k % 2 == 1 else -amp))
		var n := maxi(1, ceili(prev.distance_to(p) / 3.0))
		for j in range(1, n + 1):
			var q := prev.lerp(p, float(j) / n)
			if _blocked(q):
				return out
			out.append(q)
		prev = p
	return out


## Spread `count` of a kind along the line, `off` m toward the front (negative: behind), in
## groups of `group` (mortar pits come in pairs), moved along a little if the spot is blocked.
func _spread(li: int, pts: PackedVector2Array, cum: PackedFloat32Array, front: Vector2, kind: String, count: int, phase: float, off: float, group := 1) -> void:
	var total := cum[cum.size() - 1]
	var groups := ceili(float(count) / group)
	var placed := 0
	for gi in groups:
		var s := total * (gi + 0.5 + phase * 0.5) / groups
		for m in mini(group, count - placed):
			var p := _free_spot(li, pts, cum, front, s + (m - (group - 1) * 0.5) * 16.0, off)
			if p.x != INF:
				_structure(kind, li, p, _yaw_of(_normal(pts, cum, s, front)))
			placed += 1


## A free spot near arc length s, `off` m toward the front; Vector2(INF, 0) if none within 60 m.
func _free_spot(li: int, pts: PackedVector2Array, cum: PackedFloat32Array, front: Vector2, s: float, off: float) -> Vector2:
	for k in 9:
		var ds := (k + 1) / 2 * 15.0 * (1.0 if k % 2 == 0 else -1.0)
		var p := _at(pts, cum, s + ds) + _normal(pts, cum, s + ds, front) * off
		if _blocked(p, 18.0) or _blocked(p + Vector2(9, 0), 0.0) or _blocked(p - Vector2(9, 0), 0.0) \
				or _blocked(p + Vector2(0, 9), 0.0) or _blocked(p - Vector2(0, 9), 0.0):
			continue  # (its footprint clear of water too)
		var clash := false
		for g in g_pos.size():
			if Vector2(g_pos[g].x, g_pos[g].z).distance_to(p) < float(_kst[g_kind[g]]["r"]) + 6.0:
				clash = true
				break
		if not clash:
			return p
	return Vector2(INF, 0)


## Trench sections: a stretch of trench with its soldiers, one allied unit each.
func _sections(li: int, runs: Array, front: Vector2, row: int, per: float, srng: RandomNumberGenerator) -> void:
	var sec_len := 60.0 if row == 0 else 100.0
	for run in runs:
		var pts: PackedVector2Array = run[0]
		var ss: PackedFloat32Array = run[1]
		var a := 0
		while a < pts.size() - 2:
			var b := a
			while b < pts.size() - 1 and ss[b] - ss[a] < sec_len:
				b += 1
			if b - a < 3:
				break
			var mid := pts[(a + b) / 2]
			var idx := s_unit.size()
			var u := DefUnit.new()
			u.kind = "trench"
			u.owner = self
			u.idx = -1 - idx
			u.radius = sec_len * 0.4
			u.set_pos(Vector3(mid.x, Terrain.height(mid.x, mid.y), mid.y))
			_register(u)
			s_unit.append(u)
			s_pos.append(u.pos)
			s_front.append(front)
			s_state.append(ST_IDLE)
			s_think.append(srng.randf() * 0.5)
			s_lat.append(0)
			s_row.append(row)
			s_shout.append(0.0)
			# Its soldiers along the trench: most on the firing step (front row), some on the
			# duckboards, a runner.
			var sold := PackedInt32Array()
			var group: int = _sector(li, ss[(a + b) / 2])["group"]
			if per > 0.0:
				var spacing := per * (1.0 if row == 0 else 2.0)
				var acc := srng.randf() * spacing
				for i in range(a, b):
					var seg := pts[i + 1] - pts[i]
					var l := seg.length()
					var t := seg / maxf(l, 0.001)
					var across := Vector2(-t.y, t.x)
					if across.dot(front) < 0.0:
						across = -across
					while acc < l:
						var p := pts[i] + t * acc
						var on_step := row == 0 and srng.randf() < 0.65
						var u_off := (0.8 if on_step else srng.randf_range(-0.6, 0.2))
						var q := p + across * u_off
						var lift := 0.48 if on_step else 0.11
						sold.append(inf.add(group, Vector3(q.x, 0, q.y), _yaw_of(front) + srng.randf_range(-0.35, 0.35),
							Infantry.POSE_IDLE if srng.randf() < 0.6 else Infantry.POSE_LEAN, srng.randf(), 0.0, lift))
						acc += spacing * srng.randf_range(0.7, 1.3)
					acc -= l
				if row == 0 and per <= 16.0:
					var i0 := srng.randi_range(a, b - 1)
					var leg := (pts[i0 + 1] - pts[i0]).normalized()
					sold.append(inf.add(group, Vector3(pts[i0].x, 0, pts[i0].y), _yaw_of(leg), Infantry.POSE_RUN, srng.randf(), 9.0, 0.11))
			s_sold.append(sold)
			s_alive.append(sold.size())
			a = b


## One emplacement / structure (an allied unit) at p (x/z) facing yaw.
func _structure(kind: String, li: int, p: Vector2, yaw: float, hp := 0.0) -> void:
	var ki := KINDS.find(kind)
	var st: Dictionary = STATS[kind]
	var g := g_kind.size()
	var pos := Vector3(p.x, Terrain.height(p.x, p.y), p.y)
	g_kind.append(ki)
	g_pos.append(pos)
	g_rest.append(yaw)
	g_yaw.append(yaw)
	if hp > 0.0:
		g_most[g_hp.size()] = hp * BLOW_MOST
	g_hp.append(hp if hp > 0.0 else float(st["hp"]))
	g_alive.append(1)
	g_cd.append(rng.randf() * 0.5)
	g_burst.append(0)
	g_round.append(0)
	g_tgt.append(-1)
	g_aim.append(pos)
	g_has.append(0)
	g_think.append(rng.randf() * float(st.get("think", 1.0)))
	g_net.append(0.0)
	g_sent.append(-3)
	g_lat.append(0)
	g_ok.append(0)
	g_inst.append(_kn[ki])
	_kn[ki] += 1
	g_wreck.append(-1.0)
	g_smoke.append(0.0)
	var u := DefUnit.new()
	u.kind = kind
	u.owner = self
	u.idx = g
	u.radius = float(st["r"])
	u.set_pos(pos)
	_register(u)
	g_unit.append(u)
	var crew := PackedInt32Array()
	var group: int = _sector(li, 0.0)["group"] if li < 0 else _group_near(li, p)
	var b := Basis(Vector3.UP, yaw)
	for c in CREW.get(kind, []):
		var o: Vector3 = b * Vector3(float(c[0]), 0, float(c[1]))
		crew.append(inf.add(group, pos + o, yaw + rng.randf_range(-0.3, 0.3), int(c[2]), rng.randf(), 0.0, 0.0))
	g_crew.append(crew)


## The soldier group (sector) nearest a point on line li.
func _group_near(li: int, p: Vector2) -> int:
	if li < 0 or li >= _lines.size():
		return _sector(maxi(li, 99), 0.0)["group"]
	var L: Array = _lines[li]
	var pts: PackedVector2Array = L[0]
	var cum: PackedFloat32Array = L[1]
	# The nearest arc length, coarsely.
	var best := 0.0
	var bd := INF
	var s := 0.0
	while s <= cum[cum.size() - 1]:
		var d := _at(pts, cum, s).distance_to(p)
		if d < bd:
			bd = d
			best = s
		s += 25.0
	return _sector(li, best)["group"]


func _build_position(P: Dictionary) -> void:
	var p := _place_of(P.get("at", [0, 0]))
	var yaw := 0.0
	if P.has("facing"):
		yaw = -deg_to_rad(float(P["facing"]))
	elif P.has("front"):
		yaw = _yaw_of(_v2(P["front"]).normalized())
	var prefab := String(P.get("prefab", "hmg"))
	var b := Basis(Vector3.UP, yaw)
	var li := 99  # positions get their own sectors
	var first := g_kind.size()
	if P.has("id"):
		li = 100 + named.size()  # (a custom mission's: anywhere on the map, so each its own: one shared mesh is drawn from their middle)
	var at := func(dx: float, dz: float) -> Vector2:
		var o: Vector3 = b * Vector3(dx, 0, dz)
		return p + Vector2(o.x, o.z)
	match prefab:
		"strongpoint":
			_structure("bunker", li, p, yaw)
			_structure("hmg", li, at.call(-14.0, 2.0), yaw - 0.4)
			_structure("hmg", li, at.call(14.0, 2.0), yaw + 0.4)
			var sec := _sector(li, 0.0)
			for k in 10:
				var a0 := TAU * k / 10.0
				var w0: Vector2 = at.call(sin(a0) * 34.0, -cos(a0) * 34.0)
				var w1: Vector2 = at.call(sin(a0 + TAU / 10.0) * 34.0, -cos(a0 + TAU / 10.0) * 34.0)
				var d := Vector3(w1.x - w0.x, 0, w1.y - w0.y).normalized()
				sec["wire"].append([Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), Vector3(w0.x, Terrain.height(w0.x, w0.y), w0.y)), w0.distance_to(w1)])
		"mortar_battery":
			for k in 3:
				_structure("mortar", li, at.call((k - 1) * 14.0, 0.0), yaw)
			_structure("ammo", li, at.call(0.0, 18.0), yaw)
		"heavy_battery":
			_structure("heavy", li, at.call(-20.0, 0.0), yaw)
			_structure("heavy", li, at.call(20.0, 0.0), yaw)
		_:
			if STATS.has(prefab):
				_structure(prefab, li, p, yaw, float(P.get("hp", 0.0)))
			else:
				push_warning("defences: unknown prefab %s" % prefab)
	if bool(P.get("mast", false)):
		var q: Vector2 = at.call(9.0, 0.0)
		DM.radio_mast(_sector(li, 0.0)["near"], Transform3D(b, Vector3(q.x, Terrain.height(q.x, q.y), q.y)), 18.0)
	if P.has("id"):
		var gs := range(first, g_kind.size())
		var whole := 0.0
		for g in gs:
			whole += g_hp[g]
		named[String(P["id"])] = {"g": gs, "hp": whole, "sent": 100, "t": 0.0}


## How much of a named position is gone, 0..1 (1: every structure of it destroyed; a name there isn't: 0).
func lost_of(id: String) -> float:
	if not named.has(id):
		return 0.0
	var n: Dictionary = named[id]
	var left := 0.0
	for g in n["g"]:
		if g_alive[g] == 1:
			left += maxf(g_hp[g], 0.01)
	return 1.0 - left / maxf(float(n["hp"]), 0.01)


## (host) The clients hear a named position's health as it falls, once a second at most (its end is NET_DESTROYED's).
func _tick_named(dt: float) -> void:
	for id in named:
		var n: Dictionary = named[id]
		n["t"] = float(n["t"]) + dt
		if float(n["t"]) < 1.0:
			continue
		n["t"] = 0.0
		var pct := ceili((1.0 - lost_of(id)) * 100.0)
		if pct != int(n["sent"]):
			n["sent"] = pct
			for g in n["g"]:
				if g_alive[g] == 1:
					_send_state(g_unit[g], NET_HP, clampi(ceili(g_hp[g] / float(n["hp"]) * 100.0), 1, 100))


func _commit() -> void:
	# Sector meshes: vertices made relative to the sector's centre (its node's position is what
	# the visibility range measures from).
	for key in _sectors:
		var sec: Dictionary = _sectors[key]
		var near: DM.MB = sec["near"]
		var tnear: DM.MB = sec["trench"]
		var wires: Array = sec["wire"]
		if near.v.is_empty() and tnear.v.is_empty() and wires.is_empty():
			continue
		var c := Vector3.ZERO
		if not near.v.is_empty() or not tnear.v.is_empty():
			# (the centre of the trenches' and the clutter's vertices, as when they were one mesh)
			var cn := 0
			for mb: DM.MB in [tnear, near]:
				for i in range(0, mb.v.size(), 97):
					c += mb.v[i]
					cn += 1
			c /= float(cn)
		else:
			for w in wires:
				c += (w[0] as Transform3D).origin
			c /= wires.size()
		c.y = 0.0
		# The wire belts' bounds (their runs: one MultiMesh instance each, _wire_draw), so the near mesh and the
		# wire switch at the same distance, from the same box, as when the wire was part of the near mesh.
		var wbox := AABB()
		var wany := false
		for w in wires:
			var xf: Transform3D = w[0]
			var wb: AABB = (xf * Transform3D(Basis.from_scale(Vector3(float(w[1]) / DM.WIRE_L0, 1.0, 1.0)), Vector3.ZERO)) * DM.wire_mesh(DM.wire_parts(float(w[1]))).get_aabb()
			wbox = wb if not wany else wbox.merge(wb)
			wany = true
		# THE TRENCHES' LOOK: the trenches near (their own mesh, DefenceMeshes.trench_material: textured, shaded and
		# shadowed in the cut as the painted ground; they cast the sun's shadow when SHADOWS is on, nothing when off)
		# and the clutter (the vertex-colour props material) share one box with the wire, so all of the near tier
		# switches at the same distance, from the same box, as when it was one mesh.
		var near_box := AABB()
		var nany := false
		var meshes := {}
		for mb: DM.MB in [near, tnear, sec["far"]]:
			if mb.v.is_empty():
				continue
			mb.v = Transform3D(Basis.IDENTITY, -c) * mb.v  # (every vertex - c, in one call)
			meshes[mb] = mb.commit()
			if mb != sec["far"]:
				near_box = meshes[mb].get_aabb() if not nany else near_box.merge(meshes[mb].get_aabb())
				nany = true
		if wany:
			near_box = AABB(wbox.position - c, wbox.size) if not nany else near_box.merge(AABB(wbox.position - c, wbox.size))
		for pair in [[near, 0.0, NEAR_END, _mat], [tnear, 0.0, NEAR_END, DM.trench_material()], [sec["far"], NEAR_END, FAR_END, DM.trench_material()]]:
			var mb: DM.MB = pair[0]
			if not meshes.has(mb):
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = meshes[mb]
			mi.material_override = pair[3]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mb == tnear else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = c
			mi.visibility_range_begin = float(pair[1])
			mi.visibility_range_end = float(pair[2])
			if mb != sec["far"]:
				mi.custom_aabb = near_box
			add_child(mi)
		if wany:
			_wire_draw(wires, c, near_box if near_box.has_volume() else AABB(wbox.position - c, wbox.size))
	# Emplacements: a base and a gun MultiMesh per kind.
	var meshes := {"hmg": DM.hmg(), "autocannon": DM.autocannon(), "heavy": DM.heavy(), "mortar": DM.mortar(), "rockets": DM.rockets(),
		"bunker": DM.bunker(), "pillbox": DM.pillbox(), "command": DM.command_post(), "ammo": DM.ammo_dump()}
	for ki in KINDS.size():
		var pair: Array = meshes[KINDS[ki]]
		var mms := []
		for j in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = pair[j]
			mm.instance_count = _kn[ki]
			if j == 1:
				mm.physics_interpolation_quality = MultiMesh.INTERP_QUALITY_FAST
			if _kn[ki] > 0 and (pair[j] as ArrayMesh).get_surface_count() > 0:
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				mi.material_override = _mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.custom_aabb = AABB(Vector3(-40000, -500, -40000), Vector3(80000, 3000, 80000))
				add_child(mi)
			mms.append(mm)
		_base_mm.append(mms[0])
		_gun_mm.append(mms[1])
	for g in g_kind.size():
		var mb: MultiMesh = _base_mm[g_kind[g]]
		mb.set_instance_transform(g_inst[g], Transform3D(Basis(Vector3.UP, g_rest[g]), g_pos[g]))
		mb.set_instance_color(g_inst[g], Color.WHITE)
		_gun_mm[g_kind[g]].set_instance_color(g_inst[g], Color.WHITE)
		_place_gun(g)
		_gun_mm[g_kind[g]].reset_instance_physics_interpolation(g_inst[g])
	inf.commit(self)


## A sector's wire belts (perf: they were millions of vertices of beams built one by one into the sector's
## mesh, ~0.7 s of a front line's load and its biggest buffer): each run one instance of its wire mesh
## (DefenceMeshes.wire_mesh: the same coils and posts for its length), stretched along the run to its
## length; drawn like the near mesh (its box, its range, its material) at the sector's centre c.
func _wire_draw(wires: Array, c: Vector3, box: AABB) -> void:
	var by := {}  # Vector2i(coils, posts) -> [transforms]
	for w in wires:
		var len := float(w[1])
		var k := DM.wire_parts(len)
		if not by.has(k):
			by[k] = []
		var xf: Transform3D = w[0]
		by[k].append(Transform3D(xf.basis * Basis.from_scale(Vector3(len / DM.WIRE_L0, 1.0, 1.0)), xf.origin - c))
	for k in by:
		var xfs: Array = by[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = DM.wire_mesh(k)
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.position = c
		mmi.custom_aabb = box
		mmi.visibility_range_end = NEAR_END
		add_child(mmi)


func _place_gun(g: int) -> void:
	var st: Dictionary = _kst[g_kind[g]]
	if not st.has("pivot"):
		return
	var piv: Vector3 = g_pos[g] + Basis(Vector3.UP, g_rest[g]) * (st["pivot"] as Vector3)
	_gun_mm[g_kind[g]].set_instance_transform(g_inst[g], Transform3D(Basis(Vector3.UP, g_yaw[g]), piv))


func _muzzle(g: int) -> Vector3:
	var st: Dictionary = _kst[g_kind[g]]
	var piv: Vector3 = g_pos[g] + Basis(Vector3.UP, g_rest[g]) * (st["pivot"] as Vector3)
	return piv + Basis(Vector3.UP, g_yaw[g]) * (st["muz"] as Vector3)


# --- assault formations ------------------------------------------------------------------------

func _assault_setup(mission: Dictionary) -> void:
	var fl: Array = mission.get("formations", [])
	var swarm = Game.swarm
	for i in mini(fl.size(), swarm.blobs.size()):
		var f: Dictionary = fl[i]
		if bool(f.get("assault", false)):
			_assault.append([i, float(f.get("assault_speed", 9.0)), float(f.get("assault_delay", 0.0))])
			swarm.blobs[i]["vel"] = Vector3.ZERO  # (we move it; the swarm mustn't as well)


## Host: a formation that wasn't an assault at the start goes for the line now (Story's march: the
## Laser-class wave has reached the line), at speed m/s.
func add_assault(bi: int, speed: float) -> void:
	for a in _assault:
		if int(a[0]) == bi:
			return
	_assault.append([bi, speed, _clock])
	Game.swarm.blobs[bi]["vel"] = Vector3.ZERO  # (we move it; the swarm mustn't as well)


## Host: assault formations roll on toward the nearest point of a line until their centre is
## close to it or most of them have broken off.
func _drive_assault(dt: float) -> void:
	var swarm = Game.swarm
	_assault_tick += 1
	for a in _assault:
		if a.size() > 3:
			continue  # spent
		if _clock < float(a[2]):
			continue
		var b: Dictionary = swarm.blobs[int(a[0])]
		if b.get("asleep", false):
			continue
		# A move re-places every creature that has left its mass (pinned: hunting or dead), so
		# once there are many it moves in bigger steps, less often (the mass is far off by then
		# or nearly spent).
		var every := 2 if (b["pinned"] as Array).size() < 24 else 30
		if not Swarm.near_old and swarm.near_human(b["pos"], Swarm.ROLL_NEAR):
			every = 1  # (in a human's sight: every tick; 30 ticks' steps were 9 m jumps 400 m off, the Developer 2026-10-22 report #1)
		if (_assault_tick + int(a[0])) % every != 0:
			continue
		var sdt := dt * every
		var bp: Vector3 = b["pos"]
		var best := Vector2.ZERO
		var bd := INF
		for L in _lines:
			var pts: PackedVector2Array = L[0]
			for i in pts.size() - 1:
				var q := Geometry2D.get_closest_point_to_segment(Vector2(bp.x, bp.z), pts[i], pts[i + 1])
				var d := q.distance_to(Vector2(bp.x, bp.z))
				if d < bd:
					bd = d
					best = q
		var left := (b["creatures"] as Array).size()
		if int(_clock) != int(_clock - sdt):  # (about once a second: how many are still in its mass)
			left = Scan.mass_n(swarm, b)  # (THE BETA STORE stage 3: the native head count)
		if bd < float(b["rz"]) * 0.4 + 40.0 or left < 6:
			a.append(true)
			continue
		var dir := (best - Vector2(bp.x, bp.z)).normalized()
		b["assault_dir"] = Vector3(dir.x, 0, dir.y)  # (the way it came at the line: Story._assault_creep only goes on that way)
		var to := Vector2(bp.x, bp.z) + dir * float(a[1]) * sdt
		swarm.move_formation(b, Vector3(to.x, 0, to.y))


var _assault_tick := 0


# --- the per-tick loop ------------------------------------------------------------------------

func tick(dt: float) -> void:
	_clock += dt
	if authority:
		pic.update(dt)
	var t0 := Time.get_ticks_usec() if _prof_on else 0
	if authority:
		_drive_assault(dt)
	var t1 := Time.get_ticks_usec() if _prof_on else 0
	_tick_guns(dt)
	var t2 := Time.get_ticks_usec() if _prof_on else 0
	if authority:
		_tick_sections(dt)
		_tick_named(dt)
	var t3 := Time.get_ticks_usec() if _prof_on else 0
	_tick_impacts()
	var t4 := Time.get_ticks_usec() if _prof_on else 0
	_tick_wrecks(dt)
	_tick_audio(dt)
	if _prof_on:
		var t5 := Time.get_ticks_usec()
		_pf[0] += t2 - t1
		_pf[1] += t3 - t2
		_pf[2] += t4 - t3
		_pf[3] += t5 - t4
		_pf[4] += t1 - t0
		_pf[5] += 1
		_pf[11] += pic.us_picture
		_pf[12] += pic.us_threat
		_pf[6] = maxi(_pf[6], t2 - t1)
		_pf[7] = maxi(_pf[7], t3 - t2)
		_pf[8] = maxi(_pf[8], t4 - t3)
		_pf[9] = maxi(_pf[9], t5 - t4)
		_pf[10] = maxi(_pf[10], t1 - t0)
		if _pf[5] >= 120:
			var n := float(_pf[5])
			var engaged := 0
			for g in g_kind.size():
				engaged += g_has[g]
			var firing := 0
			for s in s_state.size():
				firing += 1 if s_state[s] == ST_FIRING else 0
			_log.call_deferred("DEFENCES per tick: picture %.3f  threat %.3f  guns %.3f  sections %.3f  impacts %.3f  wrecks+audio %.3f  assault %.3f ms (worst %.2f %.2f %.2f %.2f %.2f) | exposed %d  beta %d  engaged %d/%d  sections firing %d/%d  soldiers %d  in flight %d  rounds %d  sounds %s  %s" % [
				_pf[11] / 1000.0 / n, _pf[12] / 1000.0 / n, _pf[0] / 1000.0 / n, _pf[1] / 1000.0 / n, _pf[2] / 1000.0 / n, _pf[3] / 1000.0 / n, _pf[4] / 1000.0 / n,
				_pf[6] / 1000.0, _pf[7] / 1000.0, _pf[8] / 1000.0, _pf[9] / 1000.0, _pf[10] / 1000.0,
				pic._exposed.size(), pic.bn, engaged, g_kind.size(), firing, s_state.size(), _soldiers_alive(), _i_n, stats["rounds"], str(audio.stats), str(stats)])
			_pf = PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])


func _soldiers_alive() -> int:
	var n := 0
	for i in inf.count:
		n += 1 if inf.alive(i) else 0
	return n


func _near_player(p: Vector3, r: float) -> bool:
	var me = Game.player
	if me == null:
		return true
	return Vector2(p.x - me.pos.x, p.z - me.pos.z).length_squared() < r * r


var _gun_tick := 0
## SIMULATION LOD (perf pass 3, host; main.gd's _ai_lod has the why): a gun more than Swarm.EYE_LOD_MID m from
## every human's eye follows its target and slews every 6th tick (6 ticks' slew), not every 3rd; its trigger,
## think and rounds keep their own rates. Off when the swarm has no eyes (--ai-lod-off, clients).
var _g_aim_every := PackedByteArray()
var _g_lod_t := 0.0
## OUT OF THE FIGHT (the Developer 2026-11-27: "can you drop them out but if we did wander that way and get witin a few km, they are
## simulated again?"; Allies' rule, allies_state.gd SLEEP_R): a gun with every pilot GUN_SLEEP_R m or more off and no awake BETA
## formation within GUN_SLEEP_BETA m isn't ticked at all (no target look, no slew, no fire). Looked at twice a second.
const GUN_SLEEP_R := 4500.0
const GUN_WAKE_R := 4000.0
const GUN_SLEEP_BETA := 4500.0
const GUN_SLEEP_PAD := 700.0
var _g_sleep := PackedByteArray()
var guns_asleep := 0


func _gun_lod(dt: float, eyes: PackedVector3Array) -> void:
	_g_lod_t -= dt
	if _g_lod_t > 0.0 and _g_aim_every.size() == g_kind.size():
		return
	_g_lod_t = 0.5
	_g_aim_every.resize(g_kind.size())
	if _g_sleep.size() != g_kind.size():
		_g_sleep.resize(g_kind.size())
		_g_sleep.fill(0)
	var bl: Array = []
	var sl_on := authority and not eyes.is_empty() and Game.swarm != null and not "--ally-sleep=off" in OS.get_cmdline_user_args()
	if sl_on:
		for b in Game.swarm.blobs:
			if bool(b.get("asleep", false)) or (b.get("creatures", []) as Array).is_empty():
				continue
			var bp: Vector3 = b["pos"]
			bl.append(Vector3(bp.x, bp.z, maxf(float(b.get("rx", 0.0)), float(b.get("rz", 0.0)))))
	guns_asleep = 0
	var r2 := Swarm.EYE_LOD_MID * Swarm.EYE_LOD_MID
	for g in g_kind.size():
		var e := 3
		if not eyes.is_empty():
			var p := g_pos[g]
			var d2 := INF
			for q in eyes:
				d2 = minf(d2, (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z))
			if d2 >= r2:
				e = 6
		_g_aim_every[g] = e
		var gs := 0
		if sl_on and g_alive[g] != 0 and g_lat[g] == 0:
			var gp := g_pos[g]
			var gr := GUN_WAKE_R if _g_sleep[g] != 0 else GUN_SLEEP_R
			gs = 1
			for q in eyes:
				if (q.x - gp.x) * (q.x - gp.x) + (q.z - gp.z) * (q.z - gp.z) < gr * gr:
					gs = 0
					break
			if gs == 1:
				# (BETA "near" a gun: inside its own reach + GUN_SLEEP_PAD of a formation's edge, GUN_SLEEP_BETA at most)
				var reach := minf(float(_kst[g_kind[g]].get("range", 0.0)) + GUN_SLEEP_PAD, GUN_SLEEP_BETA)
				for b3 in bl:
					if (b3.x - gp.x) * (b3.x - gp.x) + (b3.y - gp.z) * (b3.y - gp.z) < (b3.z + reach) * (b3.z + reach):
						gs = 0
						break
		_g_sleep[g] = gs
		guns_asleep += gs


func _tick_guns(dt: float) -> void:
	_gun_tick += 1
	var swarm = Game.swarm
	var creatures: Array = swarm.creatures
	_gun_lod(dt, swarm.eyes if authority else PackedVector3Array())
	for g in g_kind.size():
		if g_alive[g] == 0:
			continue
		if authority and _g_sleep.size() > g and _g_sleep[g] != 0:
			continue  # (OUT OF THE FIGHT)
		var st: Dictionary = _kst[g_kind[g]]
		if float(st["range"]) <= 0.0:
			if authority and g_lat[g] > 0:
				_latched_damage(g, dt)
			continue
		if authority:
			g_think[g] -= dt
			if g_think[g] <= 0.0:
				g_think[g] += float(st["think"])
				_think_gun(g, st, creatures)
		var cd := g_cd[g] - dt
		g_cd[g] = cd
		if g_has[g] == 0:
			continue
		var every := _g_aim_every[g] if not Swarm.half_on else (_g_aim_every[g] + 1) / 2  # (--half-ai: its ticks are two already)
		if (_gun_tick + g) % every != 0:
			# Between aims (20 Hz; 10 Hz far from every human): just the trigger.
			if cd <= 0.0 and g_ok[g] == 1:
				_fire(g, st, creatures, g_aim[g])
			continue
		# Direct fire follows its creature (where this machine sees it).
		var tgt := g_tgt[g]
		if tgt >= 0 and not st.has("indirect") and tgt < creatures.size():
			# (the store's arrays by id through the swarm, no local copy (this loop fires and kills): tgt IS the BETA's id,
			# creatures[id]; an accessor call is ~5x the old Dictionary read, perf 2026-12-08)
			var cur: Swarm = Swarm._cur
			if cur._alive[tgt] != 0:
				var cp: Vector3 = cur._pos[tgt]
				if authority or cp.distance_squared_to(g_aim[g]) < 250.0 * 250.0:
					g_aim[g] = cp + Vector3(0, float(Swarm._HALF_H[Swarm.KIND_OF[cur._ki[tgt]]]) + cur._lift[tgt], 0)
			elif not authority:
				g_has[g] = 0
				continue
		# Slew toward the aim (within the embrasure's arc).
		var piv: Vector3 = g_pos[g] + Basis(Vector3.UP, g_rest[g]) * (st["pivot"] as Vector3)
		var aim := g_aim[g]
		var want := atan2(-(aim.x - piv.x), -(aim.z - piv.z))
		var arc := deg_to_rad(float(st["arc"]))
		if arc < PI:
			want = g_rest[g] + clampf(angle_difference(g_rest[g], want), -arc, arc)
		var err := angle_difference(g_yaw[g], want)
		var step := deg_to_rad(float(st["slew"])) * dt * every
		if absf(err) > 0.0005:
			var e2 := clampf(err, -step, step)
			g_yaw[g] = g_yaw[g] + e2
			err -= e2
			if _near_player(piv, 2600.0):
				_place_gun(g)
		g_ok[g] = 1 if absf(err) <= 0.06 else 0
		if cd > 0.0 or g_ok[g] == 0:
			continue
		_fire(g, st, creatures, aim)


## Host: does this gun have something to shoot at? Keep a living target in range (direct
## fire), else pick one; indirect fire re-aims every think (individuals first, else the mass).
func _think_gun(g: int, st: Dictionary, creatures: Array) -> void:
	if g_lat[g] > 0:
		_latched_damage(g, float(st["think"]))
		if g_alive[g] == 0:
			return
	var p := g_pos[g]
	var rmin := float(st["min"])
	var rmax := float(st["range"])
	var tgt := g_tgt[g]
	var keep := false
	if tgt >= 0 and not st.has("indirect") and tgt < creatures.size():
		var cur: Swarm = Swarm._cur  # (the arrays by id: tgt is the BETA's id; see _tick_guns)
		if cur._alive[tgt] != 0 and (cur._fl[tgt] & Swarm.F_LATCHED) == 0:
			var cp: Vector3 = cur._pos[tgt]
			var d := Vector2(cp.x - p.x, cp.z - p.z).length()
			keep = d <= rmax and d >= rmin and randf() > 0.12  # (now and then it looks for a better one)
	if not keep:
		var i: int = pic.pick_target(p.x, p.z, rmin, rmax, int(st["mask"]), bool(st["big"]))
		if i >= 0:
			g_tgt[g] = pic.bid[i]
			g_aim[g] = Vector3(pic.bx[i], pic.by[i] + 1.5, pic.bz[i])
			g_has[g] = 1
		elif st.has("indirect"):
			var m: Array = pic.pick_mass(p.x, p.z, rmin, rmax)
			if not m.is_empty():
				g_tgt[g] = -1
				g_aim[g] = m[1]
				g_has[g] = 1
			else:
				g_tgt[g] = -1
				g_has[g] = 0
		else:
			g_tgt[g] = -1
			g_has[g] = 0
	elif st.has("indirect") and tgt >= 0:
		var c: Dictionary = creatures[tgt]
		g_aim[g] = Swarm.bpos(c)
	# Tell the clients what it's shooting at (when that changes, and now and then anyway).
	var cid := g_tgt[g] if g_has[g] == 1 else -2
	if cid != g_sent[g] or (g_has[g] == 1 and _clock - g_net[g] > 1.5):
		g_sent[g] = cid
		g_net[g] = _clock
		_send_fire(g_unit[g], cid, g_aim[g])


func _fire(g: int, st: Dictionary, creatures: Array, aim: Vector3) -> void:
	var muz := _muzzle(g)
	if SeawallSite.current != null and not (KINDS[g_kind[g]] in ["mortar", "rockets"]) and SeawallSite.current.blocks(muz, aim):
		g_cd[g] = 1.0  # (the gun pits on THE SEAWALL's line, under its concrete: no round through it, the Developer's playtest 2026-11-11 "ground army units still shooting through the concrete wall")
		return
	if not (KINDS[g_kind[g]] in ["mortar", "rockets"]) and HiveSpireShape.hides(muz, aim):
		g_cd[g] = 1.0  # (nor through a Hive's spire)
		return
	var vis := _near_player(muz, FX_R)
	# Bursts with a pause between them (rockets: a ripple salvo, then the reload). The sound is
	# one take per burst (a burst on the recording; one shot for the big guns).
	if g_burst[g] == 0 and g_round[g] > 0 and float(st["pause"][1]) > 0.0:
		g_burst[g] = -1
		g_cd[g] = randf_range(float(st["pause"][0]), float(st["pause"][1]))
		return
	if g_burst[g] <= 0:
		g_burst[g] = randi_range(int(st["burst"][0]), int(st["burst"][1]))
		audio.play(String(st["sound"]), muz)
	var kind: String = KINDS[g_kind[g]]
	var pair := 2 if float(st["rate"]) >= 4.5 and g_burst[g] >= 2 else 1  # fast guns: two rounds a pull
	g_burst[g] -= pair
	g_round[g] += pair
	g_cd[g] = pair / float(st["rate"]) * randf_range(0.9, 1.1)
	stats["rounds"] += pair
	_shots_n += pair
	var to := aim - muz
	var d := to.length()
	var dir := to / maxf(d, 0.001)
	match kind:
		"heavy":
			var t: float = fx.tracer(muz, aim, float(st["speed"]), 22.0, Color(1.0, 0.85, 0.55, 1.0)) if vis else d / float(st["speed"])
			if vis:
				fx.flash(muz + dir * 2.0, 6.0, 12.0, 0.12, Color(1.0, 0.8, 0.5, 1.0))
				for k in 4:
					fx.smoke(muz + dir * (2.0 + k * 2.5), 3.0, 9.0, 2.5, Color(0.55, 0.52, 0.48, 0.5))
				fx.smoke(g_pos[g] + dir * 8.0, 4.0, 12.0, 1.8, Color(0.55, 0.47, 0.36, 0.45))  # the blast lifts the dust
				fx.explosion(aim, 9.0, t)
			_impact_add(t, aim, g, g_tgt[g])
		"mortar", "rockets":
			var spread := d * (0.012 if kind == "mortar" else 0.02)
			var at := aim + Vector3(randf_range(-spread, spread), 0, randf_range(-spread, spread))
			at.y = Terrain.height(at.x, at.z)
			var fl: Array = st["flight"]
			var T := lerpf(float(fl[0]), float(fl[1]), clampf(d / float(st["range"]), 0.0, 1.0)) * randf_range(0.95, 1.05)
			var gr := 9.8
			var v0 := (at - muz) / T + Vector3(0, 0.5 * gr * T, 0)
			if vis:
				if kind == "mortar":
					fx.flash(muz, 1.2, 2.5, 0.08, Color(1.0, 0.8, 0.5, 1.0))
					fx.smoke(muz, 1.0, 4.0, 2.0, Color(0.6, 0.58, 0.55, 0.45))
					fx.arc(muz, v0, gr, T, 1.2, Color(0.9, 0.6, 0.35, 0.25))
				else:
					fx.flash(muz, 2.0, 4.0, 0.15, Color(1.0, 0.75, 0.4, 1.0))
					fx.smoke(g_pos[g] + Vector3(0, 1.0, 0) - dir * 4.0, 4.0, 10.0, 3.0, Color(0.62, 0.6, 0.56, 0.5))
					fx.arc(muz, v0, gr, T, 7.0, Color(1.0, 0.7, 0.35, 1.0))
					# The smoke trail along its arc, laid down ahead of time.
					for k in 14:
						var tk := k * 0.22
						var pk := muz + v0 * tk - Vector3(0, 0.5 * gr * tk * tk, 0)
						fx.smoke(pk, 1.4, 6.0, 5.5, Color(0.75, 0.73, 0.7, 0.55), tk)
			if _near_player(at, FX_R):
				fx.explosion(at, 7.0 if kind == "mortar" else 10.0, T)
			_impact_add(T, at, g, -1)
		_:
			# Machine guns and autocannons: the round's fate is settled as it's fired.
			var spread := float(st.get("spread", 0.0)) + 0.006
			var miss := aim + Vector3(randf_range(-1, 1), randf_range(-0.6, 0.4), randf_range(-1, 1)) * d * spread * 2.0
			var pk := float(st["hit"]) * clampf(300.0 / maxf(d, 1.0), 0.3, 1.0)
			if data.get("aim") is Dictionary:  # (THE ARMY'S AIM, as Allies.aim: "far_hit" the hit chance's share left at "far")
				var am: Dictionary = data["aim"]
				pk *= lerpf(1.0, float(am.get("far_hit", 1.0)), clampf((d - float(am.get("near", 300.0))) / maxf(float(am.get("far", 900.0)) - float(am.get("near", 300.0)), 1.0), 0.0, 1.0))
			var hits := 0
			if authority and g_tgt[g] >= 0:
				for k in pair:
					hits += 1 if randf() < pk else 0
			var hit := hits > 0
			var end := aim if hit else miss
			var speed := 1000.0
			if vis:
				if g_round[g] % int(st["tracer"]) < pair:
					fx.tracer(muz, end, speed, 9.0 if kind == "autocannon" else 6.0,
						Color(1.0, 0.45, 0.2, 1.0) if kind == "autocannon" else Color(1.0, 0.6, 0.3, 0.9))
				fx.flash(muz, 0.8 if kind != "autocannon" else 1.6, 1.4 if kind != "autocannon" else 2.6, 0.05, Color(1.0, 0.8, 0.45, 1.0))
				if not hit and g_round[g] % 3 == 0:
					var gp := Vector3(end.x, Terrain.height(end.x, end.z) + 0.5, end.z)
					fx.smoke(gp, 0.8, 2.4, 0.7, Color(0.55, 0.48, 0.38, 0.6), d / speed)
				if kind == "autocannon" and g_round[g] % 2 == 0:
					fx.flash(end, 1.2, 2.4, 0.1, Color(1.0, 0.7, 0.35, 1.0), d / speed)
			if hit:
				var c: Dictionary = creatures[g_tgt[g]]
				if Swarm.balive(c):
					Game.swarm.hit(c, float(st["dmg"]) * hits, dir, 0, aim)
					if not Swarm.balive(c):
						stats["kills_hit"] += 1
				if float(st["splash"]) > 0.0:
					Game.swarm.splash_hit(aim, float(st["splash"]), float(st["dmg"]) * 0.35)


func _impact_add(t: float, at: Vector3, g: int, cid: int) -> void:
	if _i_n >= IMPACTS:
		return
	if _i_t.size() < IMPACTS:
		_i_t.resize(IMPACTS)
		_i_at.resize(IMPACTS)
		_i_g.resize(IMPACTS)
		_i_cid.resize(IMPACTS)
	_i_t[_i_n] = _clock + t
	_i_at[_i_n] = at
	_i_g[_i_n] = g
	_i_cid[_i_n] = cid
	_i_n += 1
	stats["shells"] += 1


const IMPACT_BUDGET := 4  # shells landed a tick at most (a mortar line's salvo: the rest a tick later)


## Shells landing now: the bang (heard from here), the scorch, and on the host the damage.
func _tick_impacts() -> void:
	var i := 0
	var landed := 0
	while i < _i_n:
		if _i_t[i] > _clock:
			i += 1
			continue
		if landed >= IMPACT_BUDGET:
			break  # (the rest next tick: perf pass 3, as Allies.IMPACT_BUDGET)
		landed += 1
		var at := _i_at[i]
		var g := _i_g[i]
		var cid := _i_cid[i]
		_i_n -= 1
		_i_t[i] = _i_t[_i_n]
		_i_at[i] = _i_at[_i_n]
		_i_g[i] = _i_g[_i_n]
		_i_cid[i] = _i_cid[_i_n]
		var st: Dictionary = _kst[g_kind[g]]
		var kind: String = KINDS[g_kind[g]]
		if Game.boom and _near_player(at, 14000.0):  # (every impact seen is heard, a far one as a rumble: note #9)
			Game.boom.play_explosion(("arty_rocket" if kind == "rockets" else "shell") if kind != "mortar" else "arty_mortar", at)  # (what it was: the Developer 2026-12-10)
		if Game.gore and _near_player(at, 2500.0):
			# (mortars and rockets: a small 3D crater and debris, ImpactPits; the flat scorch where it makes none)
			if not ((kind == "mortar" or kind == "rockets") and Game.gore.pit(at, ShellImpact.MORTAR if kind == "mortar" else ShellImpact.ROCKET)):
				Game.gore.crater(at, 6.0 if kind == "mortar" else 9.0)
			Game.gore.dirt(at, 5.0, 6)
		if not authority:
			continue
		var swarm = Game.swarm
		if cid >= 0 and cid < swarm.creatures.size():
			var c: Dictionary = swarm.creatures[cid]
			if Swarm.balive(c) and Swarm.bpos(c).distance_to(at) < float(Swarm._RADIUS[Swarm.bkind(c)]) + 3.0:
				swarm.hit(c, float(st["dmg"]), (at - _muzzle(g)).normalized(), 0, at)
		if st.has("kill_r"):
			stats["kills_blast"] = int(stats.get("kills_blast", 0)) + swarm.blast_kill(at, float(st["kill_r"]))
		swarm.splash_hit(at, float(st["splash"]), float(st["dmg"]))


# --- trench sections (host) ---------------------------------------------------------------------

var _sec_rr := 0
const SECTION_THINK := 1.0


## Each section thinks once a second: a slice of them each tick.
func _tick_sections(dt: float) -> void:
	var n := s_unit.size()
	if n == 0:
		return
	for _i in mini(ceili(n * dt / SECTION_THINK), n):
		_sec_rr = (_sec_rr + 1) % n
		var s := _sec_rr
		var u: DefUnit = s_unit[s]
		if not u.alive:
			continue
		var th := u.threat
		var want := ST_FIRING if th < 330.0 else (ST_ALERT if th < 1700.0 else ST_IDLE)
		if want != s_state[s]:
			if want == ST_FIRING and randf() < 0.6:
				_shout(s)
			_set_state(s, want)
			_send_state(u, NET_STATE, want)
		if s_lat[s] > 0:
			# Tank-class in the trench: men die, and the rest kill them at close quarters.
			var lost := 0
			for k in s_lat[s]:
				if randf() < 0.5:
					lost += 1
			if lost > 0:
				_lose(s, lost)
			if u.alive and randf() < 0.7:
				Game.swarm.shake_off(u.slot, 1)
		if want == ST_FIRING and s_alive[s] > 0:
			# Their rifles and light machine guns: a little at a time against the small ones.
			var p := s_pos[s]
			var i: int = pic.nearest_beta(p.x, p.z, 330.0, 3)
			if i >= 0:
				var c: Dictionary = Game.swarm.creatures[pic.bid[i]]
				var tp := Vector3(pic.bx[i], pic.by[i] + 1.2, pic.bz[i])
				Game.swarm.hit(c, 0.035 * s_alive[s] * SECTION_THINK / 0.5, (tp - p).normalized(), 0, tp)
				if _near_player(p, 1500.0) and randf() < 0.6:
					var sold: PackedInt32Array = s_sold[s]
					var who: int = sold[randi() % sold.size()]
					if inf.alive(who):
						var from: Vector3 = inf.spot(who)
						from.y = Terrain.height(from.x, from.z) + 1.9
						fx.tracer(from, tp + Vector3(randf_range(-3, 3), randf_range(-1, 1), randf_range(-3, 3)), 850.0, 4.0, Color(1.0, 0.55, 0.3, 0.8))


func _set_state(s: int, st: int) -> void:
	s_state[s] = st
	var sold: PackedInt32Array = s_sold[s]
	# A section that's lost over a third of its men in the fight starts to break: some cower,
	# some blaze away wildly (Infantry.POSE_PANIC). From the alive count: the same on every machine.
	var broken := st == ST_FIRING and s_alive[s] < sold.size() * 0.65
	for k in sold.size():
		var i := sold[k]
		if not inf.alive(i) or inf.pose(i) == Infantry.POSE_RUN:
			continue
		var h := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		var pose := Infantry.POSE_IDLE
		match st:
			ST_IDLE:
				pose = Infantry.POSE_IDLE if h < 0.6 else Infantry.POSE_LEAN
			ST_ALERT:
				pose = Infantry.POSE_AIM if h < 0.5 else (Infantry.POSE_LEAN if h < 0.8 else Infantry.POSE_KNEEL_AIM)
			ST_FIRING:
				pose = Infantry.POSE_FIRE if h < 0.62 else (Infantry.POSE_KNEEL_FIRE if h < 0.82 else (Infantry.POSE_AIM if h < 0.95 else Infantry.POSE_POINT))
				if broken and fposmod(h * 7.31, 1.0) < 0.4:
					pose = Infantry.POSE_PANIC
		inf.set_pose(i, pose)


func _shout(s: int) -> void:
	if _clock - s_shout[s] < 4.0:
		return
	s_shout[s] = _clock
	audio.play("def_shout", s_pos[s] + Vector3(0, 1.5, 0))


## n soldiers of a section fall (the same ones on every machine: last in the list first).
func _lose(s: int, n: int) -> void:
	var sold: PackedInt32Array = s_sold[s]
	var k := sold.size() - 1
	while n > 0 and k >= 0:
		var i := sold[k]
		if inf.alive(i):
			inf.kill(i)
			n -= 1
			stats["soldiers_lost"] += 1
			if _clock - _scream_t > SCREAM_GAP and _near_player(s_pos[s], SCREAM_R):
				# A man dying in the trench, heard where he is (the shared male death screams;
				# throttled: a section going under is a few of them, not a wall).
				_scream_t = _clock + randf_range(0.0, 0.6)
				var sp: Vector3 = inf.spot(i)
				audio.play("def_scream", Vector3(sp.x, Terrain.height(sp.x, sp.z) + 1.5, sp.z), randf_range(-3.0, 1.0))
			if Game.gore and randf() < 0.5 and _near_player(s_pos[s], 900.0):
				var p: Vector3 = inf.spot(i)
				Game.gore.blood(Vector3(p.x, Terrain.height(p.x, p.z), p.z), 0.9, false)
		k -= 1
	var alive := 0
	for i in sold:
		alive += 1 if inf.alive(i) else 0
	var was := s_alive[s]
	s_alive[s] = alive
	if s_state[s] == ST_FIRING and alive < sold.size() * 0.65 and was >= sold.size() * 0.65:
		_set_state(s, ST_FIRING)  # breaking
	var u: DefUnit = s_unit[s]
	if randf() < 0.6:
		_shout(s)
	if authority:
		_send_state(u, NET_ALIVE, alive)
	if alive == 0 and u.alive:
		u.alive = false
		pic.withdraw(u)
		if authority and s_lat[s] > 0:
			Game.swarm.shake_off(u.slot, s_lat[s])


# --- the BETA's side (Allies callbacks, host) ----------------------------------------------------

func ally_hit(u: DefUnit, _part: String, amount: float, kind: String) -> void:
	if u.idx < 0:
		var s := -1 - u.idx
		var n := s_alive[s] if amount >= 500.0 else ceili(amount / SOLDIER_HP)
		_lose(s, maxi(n, 1))
		return
	var g := u.idx
	var st: Dictionary = _kst[g_kind[g]]
	g_hp[g] -= minf(amount * (float(st["armour"]) if amount < 500.0 and kind != "acid" else 1.0), g_most.get(g, INF))  # (the Fort-class's acid eats armour: all of it)
	if kind == "grappler" or amount >= 500.0:
		_crew_lose(g, 1)
	if g_hp[g] <= 0.0:
		_destroy(g)


func ally_latched(u: DefUnit, count: int) -> void:
	if u.idx < 0:
		var s := -1 - u.idx
		var before := s_lat[s]
		s_lat[s] = count
		if count > before:
			_lose(s, 1)  # it lands among them
	else:
		g_lat[u.idx] = count


func _latched_damage(g: int, dt: float) -> void:
	g_hp[g] -= 2.0 * g_lat[g] * dt * float(_kst[g_kind[g]]["armour"])
	if randf() < 0.35 * dt / 0.5:
		Game.swarm.shake_off((g_unit[g] as DefUnit).slot, 1)  # the crew fight them off
	if g_hp[g] <= 0.0:
		_destroy(g)


func _crew_lose(g: int, n: int) -> void:
	var crew: PackedInt32Array = g_crew[g]
	for i in crew:
		if n <= 0:
			break
		if inf.alive(i):
			inf.kill(i)
			stats["soldiers_lost"] += 1
			n -= 1


## A position is overrun or smashed: it burns. (Host decides; clients get NET_DESTROYED.)
func _destroy(g: int) -> void:
	if g_alive[g] == 0:
		return
	g_alive[g] = 0
	g_has[g] = 0
	g_wreck[g] = 0.0
	stats["destroyed"] += 1
	var u: DefUnit = g_unit[g]
	u.alive = false
	pic.withdraw(u)
	if authority:
		_send_state(u, NET_DESTROYED, 1)
		if g_lat[g] > 0:
			Game.swarm.shake_off(u.slot, g_lat[g])
	var kind: String = KINDS[g_kind[g]]
	_crew_lose(g, 99)
	var p := g_pos[g]
	var mm: MultiMesh = _base_mm[g_kind[g]]
	mm.set_instance_color(g_inst[g], Color(0.3, 0.27, 0.25))
	var gm: MultiMesh = _gun_mm[g_kind[g]]
	gm.set_instance_color(g_inst[g], Color(0.22, 0.2, 0.19))
	var st: Dictionary = _kst[g_kind[g]]
	if st.has("pivot"):
		var piv: Vector3 = p + Basis(Vector3.UP, g_rest[g]) * (st["pivot"] as Vector3) * 0.75
		gm.set_instance_transform(g_inst[g], Transform3D(Basis(Vector3.UP, g_yaw[g] + randf_range(-0.6, 0.6)) * Basis(Vector3.RIGHT, -0.32) * Basis(Vector3.FORWARD, 0.28), piv))
		gm.reset_instance_physics_interpolation(g_inst[g])
	var size := float(st["r"]) * 1.4
	fx.explosion(p + Vector3(0, 1.5, 0), size)
	if Game.gore:
		Game.gore.crater(p, size * 1.4)
		Game.gore.dirt(p + Vector3(0, 1.0, 0), 6.0, 10)
	if Game.boom:
		Game.boom.play_explosion("wreck" if kind in ["heavy", "ammo"] else "part", p)
	if kind == "ammo":
		# It cooks off: a string of secondary blasts that take the BETA crowding it with them.
		for k in 6:
			var o := Vector3(randf_range(-6, 6), randf_range(0.5, 4.0), randf_range(-6, 6))
			var dl := 0.3 + k * randf_range(0.3, 0.7)
			fx.explosion(p + o, randf_range(6.0, 12.0), dl)
			if Game.boom and k % 2 == 1:
				Game.boom.play_explosion("part", p + o, dl)  # (the secondaries heard as they go: note #9)
		if authority:
			Game.swarm.blast_kill(p, 24.0)
			Game.swarm.splash_hit(p, 40.0, 4.0)


func _tick_wrecks(dt: float) -> void:
	for g in g_kind.size():
		if g_wreck[g] < 0.0:
			continue
		g_wreck[g] += dt
		g_smoke[g] -= dt
		if g_smoke[g] > 0.0:
			continue
		var p := g_pos[g]
		if not _near_player(p, FX_R):
			g_smoke[g] = 1.0
			continue
		var w := g_wreck[g]
		var big := float(_kst[g_kind[g]]["r"])
		g_smoke[g] = 0.35 if w < 90.0 else 0.8
		fx.smoke(p + Vector3(randf_range(-1, 1) * big * 0.3, big * 0.3, randf_range(-1, 1) * big * 0.3), big * 0.5, big * 2.2, 7.0,
			Color(0.13, 0.12, 0.11, 0.65 if w < 90.0 else 0.4))
		if w < 120.0:
			for k in 2:
				fx.flash(p + Vector3(randf_range(-1, 1) * big * 0.35, randf_range(0.3, 1.2), randf_range(-1, 1) * big * 0.35),
					big * 0.2, big * 0.45, 0.3, Color(1.0, 0.45, 0.12, 0.8), k * 0.17)


func _tick_audio(dt: float) -> void:
	_shots_t += dt
	if _shots_t >= 1.0:
		audio.intensity = lerpf(audio.intensity, _shots_n / _shots_t, 0.5)
		_shots_n = 0.0
		_shots_t = 0.0
	_crackle_t -= dt
	if _crackle_t > 0.0:
		return
	_crackle_t = 0.25
	var me = Game.player
	if me == null:
		return
	var best := [Vector3.INF, Vector3.INF]
	var bd := [INF, INF]
	for s in s_unit.size():
		if s_state[s] != ST_FIRING or not (s_unit[s] as DefUnit).alive:
			continue
		var d := s_pos[s].distance_squared_to(me.pos)
		if d < bd[0]:
			bd[1] = bd[0]
			best[1] = best[0]
			bd[0] = d
			best[0] = s_pos[s]
		elif d < bd[1]:
			bd[1] = d
			best[1] = s_pos[s]
	for k in 2:
		audio.set_crackle(k, best[k])


# --- network (clients) ---------------------------------------------------------------------------

func ally_net_state(u: DefUnit, code: int, val: int) -> void:
	if u.idx < 0:
		var s := -1 - u.idx
		match code:
			NET_ALIVE:
				var lose := s_alive[s] - val
				if lose > 0:
					_lose(s, lose)
				if val == 0:
					u.alive = false
			NET_STATE:
				if val != s_state[s]:
					if val == ST_FIRING:
						_shout(s)
					_set_state(s, val)
		return
	if code == NET_DESTROYED:
		_destroy(u.idx)
	elif code == NET_HP:
		for id in named:
			if u.idx in named[id]["g"]:
				g_hp[u.idx] = float(named[id]["hp"]) * clampi(val, 1, 100) / 100.0


func ally_net_fire(u: DefUnit, cid: int, at: Vector3) -> void:
	if u.idx < 0:
		return
	var g := u.idx
	if g_alive[g] == 0:
		return
	if cid == -2:
		g_has[g] = 0
		g_tgt[g] = -1
		return
	g_tgt[g] = cid
	g_aim[g] = at + Vector3(0, 1.5, 0)
	g_has[g] = 1


func _log(line: String) -> void:
	print(line)


func _register(u: DefUnit) -> void:
	u.owner = self
	u.nid = units.size()
	units.append(u)
	allies.register(u)


func _send_state(u: DefUnit, code: int, val: int) -> void:
	if authority and Net.online():
		Net.send_defence_state(u.nid, code, val)


func _send_fire(u: DefUnit, cid: int, at: Vector3) -> void:
	if authority and Net.online():
		Net.send_defence_fire(u.nid, cid, at)


func _on_net_state(id: int, code: int, val: int) -> void:
	if authority or id < 0 or id >= units.size():
		return
	ally_net_state(units[id], code, val)


func _on_net_fire(data: PackedByteArray) -> void:
	if authority:
		return
	var o := 0
	while o + 8 <= data.size():
		var id := data.decode_u16(o)
		var cid := data.decode_u16(o + 2)
		var at := Vector3(data.decode_s16(o + 4) * 2.0, 0.0, data.decode_s16(o + 6) * 2.0)
		o += 8
		if id < units.size():
			ally_net_fire(units[id], -1 if cid == 0xFFFF else (-2 if cid == 0xFFFE else cid), Vector3(at.x, Terrain.height(at.x, at.z), at.z))
