class_name TunnelSwarm
extends Node3D
## THE BETA IN THE TUNNELS (docs/maps/hive_tunnel_swarm.md): the creatures of a tunnel map, driven over the shared
## movement layer (TunnelNav: the graph, the fields, the bores' walls and ceilings, the shafts) the way the surface
## Swarm drives its own over the terrain. This is the driver: the waves coming in (from the layout's spawn points: the
## sleeper skins, the shafts' tops and bottoms; or rolling in along the graph from out of sight), the bites and the
## rams, the damage they take, their deaths, and drawing them (the surface swarm's own meshes and materials, the
## material's own_ground on: stood where their transforms put them, turned onto a wall or a ceiling).
##
## Rounds and shells reach it as they reach the Fort-class: weapons.gd asks trace() on the way to the rock
## (HiveTunnels.ray), then hit(); a burst's splash goes to splash().
##
## A debug scene's "tunnel_swarm" block (data/debug_scenes.json: HIVE: TUNNELS, SWARM TEST; "scale": every wave's small
## kinds times this, as --tunnel-swarm-k=<k> does):
##   "waves": [{"t": s, "kinds": {"tank": n, "warrior": n, "grappler": n, "destroyer": n},
##              "from": "route" (rolling in along the graph "dist" m out, "spread" m deep; "size": "n" | "m" | "w" only in
##                      bores of that size; "nth": the nth such place) |
##                      "skin" | "skin_drift" | "skin_port" | "shaft_top" | "shaft_bottom" (a layout spawn point: the nth
##                      nearest by the field, "node": only that chamber's, "min": no nearer than this, m),
##              or "hole" (the trunk's burrows, the layout's "holes": the nearest few "min" to "max" m from the prey, each BETA out of
##              one of them, its way across the bore from there),
##              "at": a named point: the wave waits till one of you is within "r" m (300) of it, "t" s from then (none: "t" s in),
##              "every": s between each coming out (a spawn point), "crawl": the share of the climbing kinds on the
##              walls and the crown, "ceiling": of those, the share on the crown, "drop": the share that let go of a
##              shaft's wall going down}]
##   "pool": {kind: n}: BETA of nobody's wave, brought in one at a time by HiveDirector (spawn_hole, spawn_route), used again once they're
##   dead and gone. "crowd": {...}: thousands more asleep along the map, up out of the pool as you come near (scripts/tunnel_crowd.gd).
##   "lasers": [{"at": a named point or [x, y, z], "n": how many (1), "spread": m round it (20), "yaw": deg (any way), "t": s in (0)}]: LASER-CLASS
##   standing there, on the floor (none by default: no map of ours has them). "laser" is a kind for the waves and the pool too: those walk,
##   and stand while one of you is in their sight. See THE LASER-CLASS DOWN HERE.
##   "director": {...}: a HiveDirector paces the mission with them (scripts/hive_director.gd).
## THE LEAP (a voxel map's Tank-class, off the walls, the crown or the floor: _leap_tick): it crouches LEAP_WIND s, then springs where its prey
## will be (TunnelNav.M_LEAP); one that meets the machine takes hold of it as a surface one does (Swarm._latch_on: the shake, the sword, the
## bites are all that system's). The surface swarm can make none mid-mission, so one of a sleeping formation of its own stands in for it
## while it's on (LEAP_NEST, DebugScenes makes it); shaken off, it's this one's body that falls.
## CO-OP (NET_PROTOCOL 91): the host runs it all (you, the wing and the other players its prey: a bite on another player goes to
## them, Net.send_hit_to); every SNAP_EVERY s each client gets the ones within SNAP_R of it (snapshot_packets: feet, up, facing,
## mode, speed) and draws them, eased between snapshots (_client_tick). A client's rounds and bursts go to the host (EV_TUN_HIT /
## EV_TUN_SPLASH) and kill here at once if they'd kill on its own count; the host's kills come back (EV_TUN_KILL).

static var live: TunnelSwarm = null

const KINDS := ["tank", "warrior", "grappler", "destroyer", "laser"]
## In the stab: speed (m/s; the surface swarm's own for the small kinds, the Destroyer-class's charge held down for the
## bends), acceleration, its hit volume (a sphere this big this high up its body), how near it bites, the blow.
const TK := {
	"tank": {"speed": 22.2, "acc": 24.0, "hit_r": 2.9, "hit_y": 1.8, "reach": 9.5, "part": "legs", "dmg": 2.5, "every": 1.1},
	"warrior": {"speed": 13.0, "acc": 30.0, "hit_r": 2.0, "hit_y": 1.5, "reach": 7.0, "part": "legs", "dmg": 6.0, "every": 1.2},
	"grappler": {"speed": 26.0, "acc": 18.0, "hit_r": 6.8, "hit_y": 7.5, "reach": 16.0, "part": "torso", "dmg": 22.0, "every": 2.5},
	"destroyer": {"speed": 36.0, "acc": 10.0, "hit_r": 11.0, "hit_y": 8.0, "reach": 24.0, "part": "torso", "dmg": 60.0, "every": 3.0},
	"laser": {"speed": 6.0, "acc": 8.0, "hit_r": 3.2, "hit_y": 2.7, "reach": 120.0, "part": "torso", "dmg": 0.0, "every": 2.0},
}
const D_TRAMPLE_V := 10.0  # (Swarm's: a Destroyer-class into a machine faster than this tramples it)
const D_HIT_V := 4.0  # (Swarm's: slower than this it only leans on you)
const CREST_COS := 0.42  # (cos 65 deg, Swarm.CREST_ARC_DEG: a round from in front of a Destroyer-class strikes its crest)
const CREST_K := 0.05

var m  # main
var cfg := {}
var nav: TunnelNav
var space  # HiveTunnels
var n := 0
var kind := PackedStringArray()
var hp := PackedFloat32Array()
var alive := PackedByteArray()
var cd := PackedFloat32Array()
var ph := PackedFloat32Array()  # its seed (the shader's w)
var slot := PackedInt32Array()  # its instance in its band's MultiMesh
const BANDS := 2  # near, middling
const MID_R := 150.0  # m from you: past this the middle LOD
const MID_BACK := 130.0  # ... and back inside this the full one
const LIE_R := 260.0  # m: a body this far off, dead LIE_S, is taken away (and any out of sight)
const LIE_S := 30.0
var _band := PackedInt32Array()  # which it's drawn in, -1 none
var _in_band := {}  # kind -> per band the creatures in it, by slot
var _lain := PackedByteArray()  # dead and lying, written: 1, 2 (its last tick's place the same too); nothing more to write
var _drawn_in := PackedByteArray()  # 1: in _by_kind
var reached := PackedByteArray()  # it got to bite at its prey
var arrived := PackedByteArray()  # the graph brought it to its prey: into its chamber (or its bore near it), or within ARRIVED_R
var reach := PackedFloat32Array()  # (TK's, per creature: no lookups in the tick)
var hit_r := PackedFloat32Array()
var hit_y := PackedFloat32Array()
var blow_every := PackedFloat32Array()
var blow_dmg := PackedFloat32Array()
var blow_part := PackedStringArray()
var is_d := PackedByteArray()
const ARRIVED_R := 45.0
const LOOK_R := 80.0  # m flat: inside this a creature looks for its bite every tick; further off, when either could have closed the rest
const LOOK_V := 4.0  # m a tick: the fastest they close (240 m/s)
var _look := PackedInt32Array()  # the tick each looks next
const LOSE_S := 20.0  # s
var _lost := PackedFloat32Array()  # (a wave map's "lose": how long each has been left behind)
var _tick := 0
var _unseen := PackedByteArray()  # 1: its section isn't drawn (_sections)
var released := PackedByteArray()
var _rel_t := PackedFloat32Array()  # (tests: when each came in)
var dead_bt := PackedFloat32Array()
var gq := PackedInt32Array()  # (the Destroyer-class's gait: its speed step and phase, as Swarm._d_gait)
var goff := PackedFloat32Array()
var _mechs: Array = []  # (this tick's prey: you and the wing)
var _proxies := {}  # creature -> its target dictionary (pick_for)
var _mm := {}  # kind -> per band its MultiMesh
var _mat_of := {}  # kind -> their material
var crowd: Node3D  # (cfg "crowd": TunnelCrowd)
var _cur := {}  # kind -> per band a PackedFloat32Array (this tick's buffer)
var _prev := {}
var _count := {}  # kind -> how many
var _by_kind := {}  # kind -> PackedInt32Array of its creatures that are in
var _pending: Array = []  # [release time, wave index, agent, k within the wave]
var _waiting: Array = []  # (... of the waves with an "at": their times from when they're set off)
var _set_off := {}  # wave -> true: an "at" wave that's been set off
var _waves: Array = []
var _wave_at: Array = []  # per wave its resolved place: [kind of place, a, b] (route: [0, edge, s, away]; vertex: [1, v])
var _t := 0.0
var _started := false
var _cell := {}  # Vector3i -> PackedInt32Array: the living, for trace (rebuilt every tick)
const CELL := 32.0
var kills := 0
var _log_t := 0.0
var _log := "--tunnel-swarm-log" in OS.get_cmdline_user_args()
var _prof_us := PackedInt64Array([0, 0, 0, 0])  # nav step, attacks + separation, drawing, ticks
# --- tests (--tunnel-swarm-check[=s]): every BETA watched; TUNNEL SWARM CHECK PASS / FAIL at the end
var _check_end := -1.0
var _chk := {"samples": 0, "out": 0, "level": 0, "heavy": 0, "worst": []}
var _chk_t := 0.0
var _chk_miss := {}
const CHECK_GRACE := 30.0  # s: one in later than this before the end isn't judged on getting there
const LEVEL_TOL := 3.0  # m off every floor there is a level off (this map's levels are 30 m and more apart)
var _trace_i := -1
var _aim_test := "--tunnel-aim" in OS.get_cmdline_user_args()  # (tests: the player's machine turned onto the nearest one it can see)
var _fire_check := -1.0  # (--tunnel-fire-check=s: at s, TUNNEL FIRE PASS if rounds have killed BETA and the rock has stopped some)
var rock_hits := 0  # (rounds and shells stopped by the tunnels' rock: weapons.gd)
var hits := 0  # (--tunnel-swarm-trace=<i>: that one's every tenth of a second)
var authority := true  # (the host, or offline: it runs them; a client draws the host's)
var _stale := PackedByteArray()  # (a client: 1, nothing from the host on it lately: not drawn)
var _seen_t := PackedFloat32Array()  # (a client: when the host last told it where this one was)
var _tgt := PackedVector3Array()  # (a client: where it's eased toward, and how fast that moves; its up and facing)
var _tvel := PackedVector3Array()
var _tlast := PackedVector3Array()  # (a client: where the host last said it was; _tgt runs on ahead of that)
var _tup := PackedVector3Array()
var _tfwd := PackedVector3Array()
var _dead_t := PackedFloat32Array()  # (the host: when it died; a falling body's sent on a while)
var _snap_t := 0.0
const SNAP_EVERY := 0.1  # s
const SNAP_R := 1400.0  # m round each client
const SNAP_MAX := 320  # the nearest this many
const SNAP_PER_PKT := 80
const SNAP_Q := 4.0  # (feet to a quarter metre)
const SNAP_B := 16  # bytes each
const STALE_S := 1.0
var _net_test := "--tunnel-net-test" in OS.get_cmdline_user_args()  # (tests: both sides log every 2 s; a client shoots the nearest it draws each second)
var _nt_log := 0.0
var _nt_fire := 0.0
var _nt_shot := 0
var remote_kills := 0  # (the host: killed by another player's rounds)
var _snaps_in := 0
const LEAP_NEST := 9700  # the sleeping formation's "nest" (DebugScenes)
const LEAP_CLINGERS := 48
const LEAP_WIND := 0.5  # s
const LEAP_V := 40.0  # m/s flat
const LEAP_MIN := 13.0  # m
const LEAP_FLOOR := 42.0  # m: from a floor
const LEAP_WALL := 82.0  # ... from a wall or the crown
const LEAP_CD := Vector2(3.0, 8.0)
var _lp := PackedFloat32Array()  # s till it may leap; under 0: winding up, that much left (+ -100)
var _wbt := PackedFloat32Array()  # (the shader's clock when it crouched)
var _gen := PackedByteArray()  # how often it's been used again (3 bits: in the snapshots, so a client knows it lives again)
var _pool_of := {}  # kind -> PackedInt32Array of its pool's creatures
var _pool_at := {}  # kind -> where the next look for a free one starts
var _leap_tok := 2.0  # leaps there's room for now (cfg "leaps" a second)
var _clings: Array = []  # [the surface Tank-class standing in, this one, the slot it's on]
var leaps := 0
var leap_hits := 0
var director: HiveDirector = null
var _vox := false
var _bites_in := 0  # (tests: a client, bites the host sent it)


static func make(main, block: Dictionary) -> TunnelSwarm:
	var ts := TunnelSwarm.new()
	ts.name = "TunnelSwarm"
	ts.m = main
	ts.cfg = block
	return ts


func _ready() -> void:
	space = Terrain.interior
	if space == null:
		push_error("TunnelSwarm: not on a tunnel map")
		return
	nav = TunnelNav.from_layout(space.layout, space)
	if nav == null:
		return
	live = self
	var mult := 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tunnel-swarm-k="):
			mult = float(a.substr(17))
		if a.begins_with("--tunnel-fire-check="):
			_fire_check = float(a.substr(20))
		if a.begins_with("--tunnel-swarm-trace="):
			_trace_i = int(a.substr(21))
		if a.begins_with("--tunnel-swarm-check"):
			_check_end = float(a.substr(21)) if a.length() > 21 else 75.0
	mult *= float(cfg.get("scale", 1.0))
	_waves = (cfg.get("waves", []) as Array).duplicate(true)
	for k in KINDS:
		_count[k] = 0
	_vox = space is VoxelTunnels
	_posts()
	_forts.call_deferred()
	var pool: Dictionary = cfg.get("pool", {})
	if not pool.is_empty():
		_waves.append({"t": INF, "pool": true, "kinds": pool, "at": "-"})
	for wi in _waves.size():
		var w: Dictionary = _waves[wi]
		var order: Array = []
		var ks: Dictionary = w.get("kinds", {})
		var left := {}
		for k in ks:
			left[k] = maxi(1, roundi(float(ks[k]) * (mult if k != "destroyer" and k != "laser" and not w.has("pool") else 1.0)))
		# (interleaved: a wave is a mix all the way through, not the tanks first)
		var more := true
		while more:
			more = false
			for k in ks:
				if int(left[k]) > 0:
					order.append(k)
					left[k] = int(left[k]) - 1
					more = true
		var rng := RandomNumberGenerator.new()
		rng.seed = 7001 + wi * 31
		for j in order.size():
			var k: String = order[j]
			var tk: Dictionary = TK[k]
			var i := nav.add_agent(k, float(tk["speed"]), float(tk["acc"]), float(Swarm.KINDS[k]["r"]), float(Swarm.KINDS[k]["h"]),
				14.0 if k == "destroyer" else float(tk["reach"]) * 0.55)  # (a Destroyer-class rams, then stops with its front on you)
			kind.append(k)
			hp.append(float(Swarm.KINDS[k]["hp"]))
			alive.append(1)
			cd.append(rng.randf_range(0.2, float(tk["every"])))
			ph.append(rng.randf_range(1.0, 997.0))
			slot.append(-1)
			_count[k] = int(_count[k]) + 1
			reached.append(0)
			arrived.append(0)
			reach.append(float(tk["reach"]))
			hit_r.append(float(tk["hit_r"]))
			hit_y.append(float(tk["hit_y"]))
			blow_every.append(float(tk["every"]))
			blow_dmg.append(float(tk["dmg"]))
			blow_part.append(String(tk["part"]))
			is_d.append(1 if k == "destroyer" else 0)
			released.append(0)
			_rel_t.append(INF)
			_unseen.append(0)
			dead_bt.append(0.0)
			gq.append(-2)
			goff.append(rng.randf() * TAU)
			_lp.append(rng.randf_range(0.6, LEAP_CD.y))
			_wbt.append(0.0)
			_gen.append(0)
			is_l.append(0 if k != "laser" else (2 if w.has("post") else 1))
			lgroup.append(wi)
			if k == "laser":
				lasers.append(i)
			nav.a_crawl[i] = 1 if _vox and (k == "tank" or (k == "warrior" and rng.randf() < 0.35)) else 0
			n += 1
			if w.has("pool"):
				var pl_: PackedInt32Array = _pool_of.get(k, PackedInt32Array())
				pl_.append(i)
				_pool_of[k] = pl_
				continue
			(_pending if not w.has("at") else _waiting).append([float(w.get("t", 0.0)) + j * float(w.get("every", 0.0 if String(w.get("from", "route")) == "route" else 0.3)), wi, i, j])
	_pending.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	if not pool.is_empty():
		_waves.pop_back()
	_wave_at.resize(_waves.size())
	authority = not Net.online() or Net.is_host()
	_stale.resize(n)
	_stale.fill(0)
	_dead_t.resize(n)
	if not authority:
		_seen_t.resize(n)
		_tgt.resize(n)
		_tvel.resize(n)
		_tlast.resize(n)
		_tup.resize(n)
		_tfwd.resize(n)
		Net.tun_snapshot.connect(apply_snapshot)
		Net.tun_killed.connect(remote_killed)
		if _net_test:
			Net.you_hit.connect(func(_p, _a, k: String):
				if k in TK:
					_bites_in += 1)
	elif Net.online():
		Net.tun_hit_request.connect(_on_hit_request)
		Net.tun_splash_request.connect(_on_splash_request)
	_build_draw()
	if authority and cfg.has("director"):
		director = HiveDirector.new()
		director.setup(self, cfg["director"])
	if authority and cfg.get("crowd") is Dictionary:
		crowd = preload("res://scripts/tunnel_crowd.gd").new(self, cfg["crowd"])
		add_child(crowd)
	LogBatch.out("TUNNEL SWARM: %d BETA in %d waves (%s), graph %d vertices / %d edges, %d spawn points" % [n, _waves.size(),
		", ".join(KINDS.filter(func(k): return k != "laser" or int(_count[k]) > 0).map(func(k): return "%s %d" % [k, int(_count[k])])), nav.vp.size(), nav.ea.size(), nav.spawns.size()])


func _exit_tree() -> void:
	if live == self:
		live = null


func kind_of(i: int) -> String:
	return kind[i]


func is_alive(i: int) -> bool:
	return alive[i] != 0


## Every kind two MultiMeshes (BANDS): near, the surface swarm's near mesh (its VAT) and a copy of its material with own_ground; and
## the same mesh's own middle LOD past MID_R (a MultiMesh takes one LOD for the lot, and you're always in the middle of it: the full one).
## Only those in sight are in them: an instance each, the last one's moved into the place of one that leaves (_set_band).
func _build_draw() -> void:
	var sw = Game.swarm
	_band.resize(n)
	_band.fill(-1)
	_lain.resize(n)
	for k in KINDS:
		var cnt := int(_count[k])
		if cnt == 0:
			continue
		var mesh: Mesh = null
		var mat: ShaderMaterial = null
		if sw != null and (sw._near_mesh as Dictionary).has(k):
			mesh = sw._near_mesh[k]
			mat = (sw._mats[k] as ShaderMaterial).duplicate() as ShaderMaterial
		else:
			mesh = {"tank": BetaMeshes.tank(), "warrior": BetaMeshes.warrior(), "grappler": BetaMeshes.grappler(), "destroyer": BetaMeshes.destroyer(), "laser": BetaMeshes.laser()}[k]
			mat = ShaderMaterial.new()
			mat.shader = load("res://shaders/swarm.gdshader")
		mat.set_shader_parameter("own_ground", 1.0)
		_mat_of[k] = mat
		_mm[k] = []
		_cur[k] = []
		_prev[k] = []
		_in_band[k] = []
		for b in BANDS:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = mesh if b == 0 else _mid_mesh(mesh)
			mm.instance_count = cnt
			mm.visible_instance_count = 0
			mm.physics_interpolation_quality = MultiMesh.INTERP_QUALITY_FAST
			var mi := MultiMeshInstance3D.new()
			mi.name = "tunnel_%s_%d" % [k, b]
			mi.multimesh = mm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.custom_aabb = AABB(Vector3(-20000, -3000, -20000), Vector3(40000, 6000, 40000))  # (the whole of any tunnel map: the first one ran south, these run north; past the box they were culled)
			add_child(mi)
			var buf := PackedFloat32Array()
			buf.resize(cnt * 16)
			_mm[k].append(mm)
			_cur[k].append(buf)
			_prev[k].append(buf.duplicate())
			_in_band[k].append(PackedInt32Array())
	_write_draw(true)


## The mesh at its first LOD down, as one of its own (the same vertices: the VAT moves it unchanged); itself if it has none.
static func _mid_mesh(mesh: Mesh) -> Mesh:
	var sd: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var lods: Array = sd.get("lods", [])
	if lods.size() < 2 or not mesh is ArrayMesh:  # (the last is the far stand-in, a box)
		return mesh
	var arr := mesh.surface_get_arrays(0)
	var raw: PackedByteArray = lods[0]["index_data"]
	var idx := PackedInt32Array()
	if int(sd["vertex_count"]) <= 65536:
		idx.resize(raw.size() / 2)
		for q in idx.size():
			idx[q] = raw.decode_u16(q * 2)
	else:
		idx = raw.to_int32_array()
	arr[Mesh.ARRAY_INDEX] = idx
	var fmt := (mesh as ArrayMesh).surface_get_format(0)
	var flags := 0
	for ch in 4:  # (custom arrays' formats travel in the flags: Vat.lod_mesh)
		flags |= fmt & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + ch * Mesh.ARRAY_FORMAT_CUSTOM_BITS))
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	return out


## It's in (its wave's time, or a client's first word of it): stepped and drawn from now.
func _come_in(i: int) -> void:
	nav.wake(i)
	if _drawn_in.size() < n:
		_drawn_in.resize(n)
	if _drawn_in[i] == 0:
		_drawn_in[i] = 1
		var bk: PackedInt32Array = _by_kind.get(kind[i], PackedInt32Array())
		bk.append(i)
		_by_kind[kind[i]] = bk


func _physics_process(dt: float) -> void:
	if nav == null:
		return
	_t += dt
	if not authority:
		_client_tick(dt)
		return
	var t0 := Time.get_ticks_usec()
	var pts := PackedVector3Array()
	_mechs.clear()
	var pl = Game.player
	if pl != null and pl.alive:
		pts.append(pl.pos)
		_mechs.append(pl)
	for w in Game.wing:  # (the wing's as much their prey as you are: the fields lead to the nearest of you)
		# (and the other players: the host's, out of their machines too, as the host is)
		if w.alive and ((w is RemotePilot and Net.is_human(w.slot)) or (w is Wingman and w.phase == "mech")):
			pts.append(w.pos)
			_mechs.append(w)
	if pts.is_empty():
		if not _started or nav.tgt_p.is_empty():
			return
		pts = nav.tgt_p.duplicate()  # (nobody left to go for: on to where they last were, not frozen in mid-stride)
	if not _started and "--tunnel-swarm-qbench" in OS.get_cmdline_user_args():
		var q0 := Time.get_ticks_usec()
		for k in 2000:
			space.floor_at(pts[0] + Vector3(k % 40 - 20, 4.0, k / 40 - 25))
		var q1 := Time.get_ticks_usec()
		for k in 2000:
			space.is_free(pts[0] + Vector3(k % 40 - 20, 6.0, k / 40 - 25))
		var q2 := Time.get_ticks_usec()
		LogBatch.out("TUNNEL SWARM QBENCH: floor_at %.2f us, is_free %.2f us (by the prey: %d volumes in its cell)" % [(q1 - q0) / 2000.0, (q2 - q1) / 2000.0, space._near(pts[0]).size()])
	var hq := Hitch.ts()  # (--cpuprof / --hitchsub: tun.* sub-sections)
	nav.set_targets(pts, dt, not _started)
	hq = Hitch.lap2("tun.fields", hq)
	_started = true
	_release()
	_tick += 1
	if director != null:
		director.tick(dt)
	if crowd != null:
		crowd.tick(dt)
	if _vox:
		_leap_tok = minf(_leap_tok + float(cfg.get("leaps", 1.6)) * dt, 4.0)
		_cling_tick()
	_attack(dt)
	swings.tick(dt)
	claws.tick()
	hq = Hitch.lap2("tun.attack", hq)
	_sections()
	hq = Hitch.lap2("tun.sections", hq)
	nav.step_all(dt)
	if not lasers.is_empty():
		_laser_tick(dt)
	Hitch.lap_s("tun.step", hq)
	var t1 := Time.get_ticks_usec()
	if _tick % SEP_EVERY == 0:
		_separate()
	if _tick % 60 == 0:
		nav.purge(_dead_t, _t)
		if cfg.has("lose"):
			_lose(float(cfg["lose"]))
	_grid_dirty = true
	var t2 := Time.get_ticks_usec()
	_write_draw(false)
	var t3 := Time.get_ticks_usec()
	Hitch.add_s("tun.separate", t2 - t1)
	Hitch.add_s("tun.write", t3 - t2)
	Hitch.lap("tunnel_swarm", t0)
	if Net.online():
		_net_send(dt)
		if _net_test:
			_nt_log -= dt
			if _nt_log <= 0.0:
				_nt_log = 2.0
				var rem := 0
				for w in Game.wing:
					rem += 1 if w is RemotePilot and Net.is_human(w.slot) else 0
				LogBatch.out("TUNNEL NET HOST t %.0f: %d in, %d alive, %d killed (%d by the other players' rounds), %d other players its prey" % [_t, released.count(1), alive.count(1), kills, remote_kills, rem])
				if _t > 15.0 and _t < 17.5:
					for w in _mechs:
						if w is RemotePilot:
							_blow(w, "legs", 1.0, "warrior")  # (the test's: one bite on the other player, down the real path)
	_prof_us[0] += t1 - t0
	_prof_us[1] += t2 - t1
	_prof_us[2] += t3 - t2
	_prof_us[3] += 1
	if _aim_test:
		_aim_tick()
	if _fire_check > 0.0 and _t >= _fire_check:
		_fire_check = -1.0
		LogBatch.out("TUNNEL FIRE %s: %d hits, %d killed, %d rounds and shells stopped by the rock" % ["PASS" if kills > 0 and rock_hits > 0 else "FAIL", hits, kills, rock_hits])
	if _trace_i >= 0 and _trace_i < n and released[_trace_i] != 0 and _tick % 6 == 0:
		var ti := _trace_i
		LogBatch.out("TSTRACE t %.2f #%d %s mode %d e %d s %.1f pos %s spd %.1f lat %.2f fy %.1f good %s floor_q %.1f floor_at %.1f" % [_t, ti, kind[ti], nav.a_mode[ti], nav.a_e[ti], nav.a_s[ti],
			nav.a_pos[ti], nav.a_spd[ti], nav.a_lat[ti], nav.a_fy[ti], nav.a_good[ti], nav.floor_q(nav.a_pos[ti] + Vector3(0, 1, 0)), space.floor_at(nav.a_pos[ti] + Vector3(0, 2, 0))])
	if _check_end > 0.0:
		_check(dt)
	if _log:
		_log_t -= dt
		if _log_t <= 0.0:
			_log_t = 2.0
			_print_log()


func _print_log() -> void:
	var by_mode := [0, 0, 0, 0, 0, 0, 0, 0]
	for i in n:
		by_mode[nav.a_mode[i]] += 1
	var tk := maxi(1, _prof_us[3])
	LogBatch.out("TUNNEL SWARM t %.0f: out %d, edge %d, free %d, falling %d, holding %d, dead %d; arrived %d, biting %d; kills %d (hits %d, rounds into the rock %d); per tick nav %.2f ms (%d stepped), fight %.2f ms, draw %.2f ms, fields %.2f ms; falls crown %d drop %d ledge %d onto prey %d" % [
		_t, by_mode[0], by_mode[1], by_mode[2], by_mode[3], by_mode[4], by_mode[5], arrived.count(1), reached.count(1), kills, hits, rock_hits,
		_prof_us[0] / 1000.0 / tk, nav.stepped, _prof_us[1] / 1000.0 / tk, _prof_us[2] / 1000.0 / tk, nav.field_us / 1000.0, nav.falls[0], nav.falls[1], nav.falls[2], nav.falls[3]])
	if _vox:
		LogBatch.out("  leaping %d, over the rock %d; leaps %d, took hold %d, on now %d%s" % [by_mode[6], by_mode[7], leaps, leap_hits, _clings.size(), director.line() if director != null else ""])
	if _vox:
		for w in Game.wing:
			if w is Wingman:
				LogBatch.out("  wing %02d: alive %s down %s why %s target %s at %s on it %d" % [w.slot, w.alive, w.downed, w._why, w._target.get("tun", w._target.get("def", "-")), (w.pos as Vector3).round(),
					(Game.swarm.latched.get(w.slot, []) as Array).size() if Game.swarm != null else 0])
	for i in n:
		if is_d[i] != 0 and released[i] != 0 and alive[i] != 0:
			LogBatch.out("  destroyer %d: mode %d edge %d (rmin %.0f) s %.0f at %s speed %.0f alive %d" % [i, nav.a_mode[i], nav.a_e[i], nav.ermin[nav.a_e[i]], nav.a_s[i], nav.a_pos[i].round(), nav.a_spd[i], alive[i]])
	_prof_us = PackedInt64Array([0, 0, 0, 0])


# --- the waves ------------------------------------------------------------------------------------------------------

func _release() -> void:
	if not _waiting.is_empty() and _tick % 15 == 0:
		_trigger()
	while not _pending.is_empty() and float(_pending[0][0]) <= _t:
		var pd: Array = _pending.pop_front()
		_bring(int(pd[1]), int(pd[2]), int(pd[3]))


## Left behind ("lose": m): further than this from all of you, and out of sight, for LOSE_S s: gone (no kill of anybody's).
func _lose(r: float) -> void:
	if _lost.size() < n:
		_lost.resize(n)
	for i in nav.act:
		if alive[i] == 0 or is_l[i] == 2:
			continue
		var near := false
		for mech in _mechs:
			if (mech.pos as Vector3).distance_squared_to(nav.a_pos[i]) < r * r:
				near = true
				break
		if near:
			_lost[i] = 0.0
			continue
		_lost[i] += 1.0
		if _lost[i] >= LOSE_S:
			alive[i] = 0
			_dead_t[i] = _t - LIE_S - 1.0
			nav.a_mode[i] = TunnelNav.M_DEAD
			nav.a_cool[i] = 0.0


## The waves that wait for someone to get somewhere ("at": a point's name, "r": m from it): due now ("t" s after).
func _trigger() -> void:
	var hit_w := {}
	for wi in _waves.size():
		var w: Dictionary = _waves[wi]
		if not w.has("at") or _set_off.has(wi):
			continue
		var wp: Dictionary = Terrain.zone_data.get("waypoints", {}).get(String(w["at"]), {})
		if wp.is_empty():
			push_warning("TunnelSwarm: wave %d waits at %s, no such point" % [wi, w["at"]])
			_set_off[wi] = true
			continue
		var at := Vector3(float(wp["x"]), float(wp["y"]), float(wp["z"]))
		for mech in _mechs:
			if (mech.pos as Vector3).distance_to(at) < float(w.get("r", 300.0)):
				hit_w[wi] = true
				_set_off[wi] = true
				break
	if hit_w.is_empty():
		return
	var still: Array = []
	for pd in _waiting:
		if hit_w.has(int(pd[1])):
			_pending.append([_t + float(pd[0]), pd[1], pd[2], pd[3]])
		else:
			still.append(pd)
	_waiting = still
	_pending.sort_custom(func(a, b): return float(a[0]) < float(b[0]))


## Where a wave comes in, worked out when its first one does (the field is the prey's by then).
## Which of them are in a section that's off (HiveTunnels): a fifteenth of them a tick. Out of sight isn't drawn; with
## no machine near either it's stepped rarely. It still comes on: nothing's lost, and it's back as soon as it's near.
func _sections() -> void:
	for i in range(_tick % TunnelNav.SLEEP_EVERY, n, TunnelNav.SLEEP_EVERY):
		if nav.a_mode[i] == TunnelNav.M_OFF:
			continue
		var s: int = space.section_at(nav.a_pos[i])
		nav.a_sleep[i] = 0 if space.sec_awake(s) else 1
		_unseen[i] = 1 if s >= 0 and s < space.sec_vis.size() and space.sec_vis[s] == 0 else 0


func _place_of(wi: int, grp: int) -> Array:
	if _wave_at[wi] != null:
		return _wave_at[wi]
	var w: Dictionary = _waves[wi]
	var from := String(w.get("from", "route"))
	var out := []
	if from == "hole":
		var prey: Vector3 = Game.player.pos if Game.player != null else Vector3.ZERO
		var lo := float(w.get("min", 140.0))
		var hi := float(w.get("max", 600.0))
		var cands := []
		for h in space.layout.get("holes", []):
			var hp := TunnelNav._v(h["p"])
			var dh := hp.distance_to(prey)
			if dh >= lo and dh <= hi:
				cands.append([dh, hp, float(h["side"]), float(h["floor"])])
		cands.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
		if not cands.is_empty():
			out = [2, cands.slice(0, int(w.get("holes", 4)))]
	elif from == "route":
		var size := {"n": 0, "m": 1, "w": 2}.get(String(w.get("size", "")), -1) as int
		var cand := nav.route_points(float(w.get("dist", 300.0)), grp, size)
		if not cand.is_empty():
			cand = unseen(cand, true)
			var c: Array = cand[int(w.get("nth", 0)) % cand.size()]
			var e := int(c[0])
			var s := float(c[1])
			var away := 1.0 if nav.dist_at(e, minf(s + 1.0, nav.elen[e]), grp) > nav.dist_at(e, s, grp) else -1.0
			out = [0, e, s, away]
	else:
		var d: PackedFloat32Array = nav.fields[grp]
		var node_id := String(w.get("node", ""))
		var cands := []
		for sp in nav.spawns:
			var sk := String(sp["kind"])
			if not (sk == from or (from == "skin" and sk.begins_with("skin"))):
				continue
			if node_id != "" and String(nav.nodes[int(sp["node"])]["id"]) != node_id:
				continue
			var dv := d[int(sp["v"])]
			if dv == INF or dv < float(w.get("min", 40.0)):
				continue
			cands.append([dv, int(sp["v"]), TunnelNav._v(sp["p"]), TunnelNav._v(sp["dir"])])
		cands.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
		if not cands.is_empty():
			var c: Array = cands[mini(int(w.get("nth", 0)), cands.size() - 1)]
			out = [1, int(c[1]), c[2], c[3]]
	if out.is_empty():
		push_warning("TunnelSwarm: wave %d (%s) has nowhere to come in" % [wi, from])
		out = [-1]
	else:
		LogBatch.out("TUNNEL SWARM t %.1f: wave %d comes in %s" % [_t, wi, ("along edge %d, %.0f m out" % [out[1], nav.dist_at(int(out[1]), float(out[2]), grp)])
			if out[0] == 0 else (("out of %d burrows" % (out[1] as Array).size()) if out[0] == 2 else ("at %s %s" % [from, str((out[2] as Vector3).round())]))])
	_wave_at[wi] = out
	return out


## Of nav.route_points' places those no player can see (all of them if there's none), the ones further in first (a pack rolling in stood
## in plain sight down a straight, or came from behind every time: the list's own order).
func unseen(cand: Array, inward := false) -> Array:
	var out := cand.filter(func(c): return not seen(nav.edge_point(int(c[0]), float(c[1]))))
	if out.is_empty():
		out = cand.duplicate()
	if inward and director != null:
		var rank := {}
		for c in out:
			rank[c] = director.core_at(int(c[0]), float(c[1]))
		out.sort_custom(func(a, b): return float(rank[a]) < float(rank[b]))
	return out


func seen(p: Vector3) -> bool:
	for mech in _mechs:
		if mech is Wingman and not mech is RemotePilot:
			continue
		var at: Vector3 = mech.pos
		if at.distance_to(p) < 700.0 and not space.ray(at + Vector3(0, 14, 0), p + Vector3(0, 8, 0)).is_finite():
			return true
	return false


func _bring(wi: int, i: int, j: int) -> void:
	var w: Dictionary = _waves[wi]
	var k := kind[i]
	if w.has("post"):
		_post(wi, i, j)
		return
	var grp := int(TunnelNav.KIND_GROUP[k])
	var at := _place_of(wi, grp)
	if int(at[0]) < 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = i * 7919 + 13
	# its way round a bore: the floor, or (a climbing kind, its share of the wave) a wall or the crown
	var surf := int(TunnelNav.SURFACES[k])
	var thw := rng.randf_range(-0.55, 0.55)
	if surf > 0 and rng.randf() < float(w.get("crawl", 0.0)):
		if surf > 1 and rng.randf() < float(w.get("ceiling", 0.4)):
			thw = rng.randf_range(2.35, 3.14) * (1.0 if rng.randf() < 0.5 else -1.0)
		else:
			thw = rng.randf_range(1.25, 1.85) * (1.0 if rng.randf() < 0.5 else -1.0)
	var lat := rng.randf_range(-14.0, 14.0)
	nav.a_drop[i] = 1 if (surf > 1 and rng.randf() < float(w.get("drop", 0.0))) else 0
	if int(at[0]) == 2:
		# out of a burrow: on the bore's edge there, from the wall it's in, then across to its lane
		var hl: Array = at[1][j % (at[1] as Array).size()]
		var hp: Vector3 = hl[1]
		var here := nav.locate(Vector3(hp.x, float(hl[3]) + 1.0, hp.z), grp, 260.0)
		if here.x < 0.0:
			return
		var e := int(here.x)
		var s := here.z
		var toward := -1.0 if nav.dist_at(e, minf(s + 1.0, nav.elen[e]), grp) > nav.dist_at(e, s, grp) else 1.0
		nav.put_on_edge(i, e, s, toward, thw, 0.0)
		if nav.et[e] == TunnelNav.E_BORE:
			nav.a_th[i] = float(hl[2]) * (1.4 if surf > 0 else nav._th_c)
		if j % 3 == 0 and Game.gore:
			Game.gore.dust(hp, 7.0)
	elif int(at[0]) == 0:
		var e := int(at[1])
		var s: float = float(at[2]) + float(at[3]) * rng.randf_range(0.0, float(w.get("spread", 120.0)))
		nav.put_on_edge(i, e, s, -float(at[3]), thw, lat)
	else:
		nav.put_at_vertex(i, int(at[1]), thw, lat, at[3])
		if j == 0 and Game.gore:  # (the skin bursts: rock and dust thrown out)
			var p: Vector3 = at[2]
			Game.gore.dust(p + Vector3(0, 8, 0), 14.0)
			for _r in 6:
				Game.gore.rubble(p + Vector3(0, 6, 0), rng.randf_range(1.0, 2.4), Color(0.36, 0.33, 0.3),
					Vector3(rng.randf_range(-8, 8), rng.randf_range(2, 9), rng.randf_range(-8, 8)))
	released[i] = 1
	_come_in(i)
	_rel_t[i] = _t
	nav.a_spd[i] = float(TK[k]["speed"]) * 0.6


# --- the pool (HiveDirector) -----------------------------------------------------------------------------------------

## One of the pool's kind k that's free (never been in, or dead and its body gone; failing that the one longest dead), whole again; -1 none.
func _take(k: String) -> int:
	var l: PackedInt32Array = _pool_of.get(k, PackedInt32Array())
	if l.is_empty():
		return -1
	var at := int(_pool_at.get(k, 0))
	var old := -1
	for q in l.size():
		var i := l[(at + q) % l.size()]
		if released[i] == 0:
			_pool_at[k] = (at + q + 1) % l.size()
			return i
		if alive[i] == 0 and _t - _dead_t[i] > 7.0:
			if _drawn_in.size() > i and _drawn_in[i] == 0:
				_pool_at[k] = (at + q + 1) % l.size()
				_renew(i)
				return i
			if old < 0 or _dead_t[i] < _dead_t[old]:
				old = i
	if old >= 0:
		_renew(old)
	return old


func _renew(i: int) -> void:
	_gen[i] = (_gen[i] + 1) & 7
	_whole(i)


func _whole(i: int) -> void:
	alive[i] = 1
	hp[i] = float(Swarm.KINDS[kind[i]]["hp"])
	claws.fresh(i)
	reached[i] = 0
	arrived[i] = 0
	dead_bt[i] = 0.0
	_lain[i] = 0
	_unseen[i] = 0
	_lp[i] = randf_range(0.6, LEAP_CD.y)
	if is_l[i] != 0:
		_lrec.erase(i)
		if Game.lasers != null:
			Game.lasers._ready_at.erase(LaserNet.TUN_ID + i)
	if _look.size() > i:
		_look[i] = 0
	if _lost.size() > i:
		_lost[i] = 0.0
	nav.held[i] = 0
	nav.a_vel[i] = Vector3.ZERO
	nav.a_em[i] = 0.0
	nav.a_cool[i] = 0.0
	nav.a_up[i] = Vector3.UP
	nav.a_mode[i] = TunnelNav.M_OFF


## How many of kind k the pool could give now (-> many).
func pool_free(k: String) -> int:
	var c := 0
	for i in _pool_of.get(k, PackedInt32Array()):
		c += 1 if released[i] == 0 or (alive[i] == 0 and _t - _dead_t[i] > 7.0) else 0
	return c


func alive_in() -> int:
	var c := 0
	for i in nav.act:
		c += alive[i]
	return c


## How many are alive within r of p.
func near(p: Vector3, r: float) -> int:
	var c := 0
	var r2 := r * r
	for i in nav.act:
		if alive[i] != 0 and nav.a_pos[i].distance_squared_to(p) < r2:
			c += 1
	return c


## One of the pool out of a burrow's mouth h (the layout's "holes"): up its bore from its back, then along the way, on the wall it came out
## of if it climbs. False: none free, or no way from there.
func spawn_hole(k: String, h: Dictionary) -> bool:
	var grp := int(TunnelNav.KIND_GROUP[k])
	var hp_: Vector3 = h["p"]
	var src: Vector3 = h["q"]
	var e := -1
	var s := 0.0
	if not bool(h["cav"]):
		var here := nav.locate(Vector3(hp_.x, float(h["floor"]), hp_.z), grp, 260.0)
		if here.x < 0.0:
			return false
		e = int(here.x)
		s = here.z
	var i := _take(k)
	if i < 0:
		return false
	var jit := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * float(h["r"]) * (0.45 if k == "tank" or k == "warrior" else 0.0)
	var v := float(TK[k]["speed"]) * (0.7 if k == "destroyer" else (1.0 if k == "tank" else 1.7))
	if e >= 0:
		var climbs := int(TunnelNav.SURFACES[k]) > 0
		var th := float(h["th"]) * randf_range(0.85, 1.1)
		if not climbs or (k == "warrior" and absf(th) > 1.9) or randf() < 0.25:
			th = clampf(th, -0.5, 0.5)
		var toward := -1.0 if nav.dist_at(e, minf(s + 1.0, nav.elen[e]), grp) > nav.dist_at(e, s, grp) else 1.0
		nav.put_on_edge(i, e, s, toward, clampf(th, -3.1, 3.1), randf_range(-14.0, 14.0))
		if climbs and absf(th) > 0.6:
			nav.a_th[i] = clampf(th, -3.1, 3.1)
			nav._place(i, 0.0)
		var dst := nav.a_pos[i]
		var drop := absf(th) <= 0.6 and dst.distance_to(hp_) > 26.0 and hp_.y - dst.y > 12.0
		if drop:  # (out of a hole high up, and it can't hold on: it drops)
			dst = hp_ + (hp_ - src).normalized() * 5.0
		nav.emerge(i, src + jit, dst, maxf(0.3, ((src + jit).distance_to(hp_) + hp_.distance_to(dst)) / v), drop, hp_)
	else:
		nav.a_e[i] = 0
		nav.a_mode[i] = TunnelNav.M_FREE
		var into := (hp_ - src).normalized()
		nav.emerge(i, src + jit, hp_ + into * (4.0 if k == "tank" else 14.0), maxf(0.3, (src.distance_to(hp_) + 8.0) / v), true)
	released[i] = 1
	_come_in(i)
	_rel_t[i] = _t
	return true


## One of the pool on edge e, s m along it, coming at its prey (a surge from out of sight).
func spawn_route(k: String, e: int, s: float, away: float, crawl: float) -> bool:
	var i := _take(k)
	if i < 0:
		return false
	var surf := int(TunnelNav.SURFACES[k])
	var thw := randf_range(-0.55, 0.55)
	if surf > 0 and randf() < crawl:
		thw = (randf_range(2.35, 3.1) if surf > 1 and randf() < 0.4 else randf_range(1.25, 1.85)) * (1.0 if randf() < 0.5 else -1.0)
	nav.put_on_edge(i, e, clampf(s, 0.0, nav.elen[e]), -away, thw, randf_range(-14.0, 14.0))
	released[i] = 1
	_come_in(i)
	_rel_t[i] = _t
	return true


# --- the leap --------------------------------------------------------------------------------------------------------

## Creature i (a Tank-class of a voxel map) by its prey, d2 m squared off flat: winding up, in the air, or about to. True: that's all for it this tick.
func _leap_tick(i: int, prey, d2: float, md: int, dt: float) -> bool:
	var p := nav.a_pos[i]
	var body: Vector3 = (prey.pos as Vector3) + Vector3(0, 8.0, 0)
	if md == TunnelNav.M_LEAP:
		# (at the machine: a post 5 m round from its feet to its head)
		var c := _centre(i)
		var foot: Vector3 = prey.pos
		var dy := c.y - foot.y
		if d2 < 6.5 * 6.5 and dy > -3.0 and dy < 20.0:
			_take_hold(i, prey, c)
		return true
	if _lp[i] < -50.0:
		_lp[i] += dt
		nav.held[i] = 1
		if _lp[i] >= -100.0:
			_lp[i] = randf_range(LEAP_CD.x, LEAP_CD.y)
			var v3: Vector3 = prey.vel if "vel" in prey else Vector3.ZERO
			var from := p + nav.a_up[i] * 1.5
			var t := clampf(from.distance_to(body) / LEAP_V, 0.4, 2.2)
			var lead := v3 * t
			var at := body + lead.limit_length(45.0) * 0.85
			t = clampf(from.distance_to(at) / LEAP_V, 0.4, 2.2)
			var v := (at - from) / t + Vector3(0, 0.5 * TunnelNav.LEAP_G * t, 0)
			nav.a_pos[i] = from
			nav.start_leap(i, v)
			leaps += 1
		return true
	_lp[i] -= dt
	if _lp[i] > 0.0 or _leap_tok < 1.0 or nav.a_em[i] > 0.0:
		return false
	_lp[i] = randf_range(0.3, 0.9)  # (looked: again in a while)
	var d := _centre(i).distance_to(body)
	if d < LEAP_MIN or d > (LEAP_FLOOR if nav.a_up[i].y > 0.7 else LEAP_WALL) or prey.get("downed") == true:
		return false
	if space.ray(p + nav.a_up[i] * 3.0, body).is_finite():
		return false
	_leap_tok -= 1.0
	_lp[i] = -100.0 - LEAP_WIND * randf_range(0.8, 1.5)
	_wbt[i] = float(Game.swarm._bt) if Game.swarm != null else 0.0
	var to := body - p
	to -= nav.a_up[i] * to.dot(nav.a_up[i])
	if to.length_squared() > 1.0:
		nav.a_fwd[i] = to.normalized()
	if Game.swarm != null:
		Game.swarm._hiss(p)
	return true


## It's met the machine: on it, by way of the surface swarm's own (a sword stroke or a parry meets it first).
func _take_hold(i: int, prey, at: Vector3) -> void:
	var sw = Game.swarm
	var v := nav.a_vel[i]
	if sw == null or sw._cling_full(prey):
		nav._start_fall(i, -v * 0.15)
		return
	var c := {}
	for b in sw.blobs:
		if int(b.get("nest", -1)) != LEAP_NEST:
			continue
		for q in b["creatures"]:
			if (int(sw._fl[q["id"]]) & Swarm.F_LATCHED) != 0 or _stands_in(q):
				continue
			if not Swarm.balive(q):
				if sw._die_q.any(func(x): return is_same(x, q)):
					continue
				sw._revive_one(q, b)
				sw._revive_send()
			c = q
			break
	if c.is_empty():  # (every one of them's on somebody: it hits and falls off)
		_blow(prey, "torso", 4.0, "tank")
		nav._start_fall(i, -v * 0.15)
		return
	leap_hits += 1
	Swarm.set_bpos(c, at)
	sw._latch_on(c, prey, v, at)
	if (int(sw._fl[c["id"]]) & Swarm.F_LATCHED) == 0:
		_fell(i, at, v * -0.1)  # (cut down in the air)
		return
	_clings.append([c, i, int(prey.slot)])
	nav.a_mode[i] = TunnelNav.M_OFF
	_unseen[i] = 1


func _stands_in(c: Dictionary) -> bool:
	for q in _clings:
		if is_same(q[0], c):
			return true
	return false


## Those on a machine: when its stand-in's off (shaken, cut, blown), this one falls by it, dead; or, its prey a wreck, hunts on.
func _cling_tick() -> void:
	var sw = Game.swarm
	for q in range(_clings.size() - 1, -1, -1):
		var c: Dictionary = _clings[q][0]
		var i := int(_clings[q][1])
		var host = null
		for mech in _mechs:
			if int(mech.slot) == int(_clings[q][2]):
				host = mech
		if host != null:
			nav.a_pos[i] = (host.pos as Vector3) + Vector3(0, 8, 0)
		if (int(sw._fl[c["id"]]) & Swarm.F_LATCHED) != 0:
			continue
		_clings.remove_at(q)
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var at := nav.a_pos[i] + out * 5.0
		if not space.is_free(at):
			at = nav.a_pos[i]
		var let_go: bool = Swarm.balive(c) and not sw._die_q.any(func(x): return is_same(x, c))
		_unseen[i] = 0
		if let_go:
			for b in sw.blobs:
				if int(b.get("nest", -1)) == LEAP_NEST:
					sw._revive_one(c, b)  # (back asleep)
			nav.a_pos[i] = at
			nav._start_fall(i, out * 6.0)
		else:
			_fell(i, at, out * 9.0 + Vector3(0, 3.0, 0))


## Dead, off a machine (the surface swarm has counted it).
func _fell(i: int, at: Vector3, v: Vector3) -> void:
	nav.a_pos[i] = at
	nav.a_mode[i] = TunnelNav.M_FREE
	nav.a_up[i] = Vector3(sin(ph[i]), 0.3, cos(ph[i])).normalized()
	nav.kill(i)
	nav.a_vel[i] = v
	alive[i] = 0
	_unseen[i] = 0
	dead_bt[i] = float(Game.swarm._bt) if Game.swarm != null else 0.0
	_dead_t[i] = _t
	kills += 1
	if Net.online():
		Net.send_tun_killed(i)


# --- the fight ------------------------------------------------------------------------------------------------------

## At its prey: it bites (or rams) when its time comes round, and stands there doing it (a Destroyer-class charges on
## through: into a machine at speed it tramples it, as on the surface).
## m: how far over its own feet each can get at a machine's: the surface's own (Swarm.ATTN_REACH: its bite, its high swipe, its height), where all
## of them stopped at 6 (hovering 7 m up over a Grappler-class or in a Destroyer-class's way was safe). A Tank-class leaps at what's higher.
static var UP_REACH := {"tank": 6.0, "warrior": float(Swarm.ATTN_REACH[1]), "grappler": float(Swarm.ATTN_REACH[2]), "destroyer": float(Swarm.ATTN_REACH[3])}
var swings := TunnelSwings.new(self)
var claws := TunnelClaws.new(self)
const G_LOOK := 1.0  # m past the pounce's range a Grappler-class looks for one


func _attack(dt: float) -> void:
	var pl = Game.player
	if _look.size() < n:
		_look.resize(n)
	for i in nav.act:
		if is_l[i] != 0:
			nav.held[i] = 1 if is_l[i] == 2 or _t < float(laser_rec(i)["hold"]) else 0
			continue  # (it bites nobody: LaserNet has its shots)
		if _look[i] > _tick:
			continue  # (too far off for anything to have reached it yet)
		nav.held[i] = 1 if swings.on.has(i) else 0  # (it stands to its swipe)
		if alive[i] == 0:
			continue
		var md := nav.a_mode[i]
		if md == TunnelNav.M_OFF or md == TunnelNav.M_FALL or md == TunnelNav.M_DEAD:
			continue
		var p := nav.a_pos[i]
		# (the nearest machine to it, yours or the wing's)
		var prey = null
		var d2 := INF
		for mech in _mechs:
			var mp: Vector3 = mech.pos
			var dh := maxf(absf(mp.y - p.y) - 27.0, 0.0)  # (past any reach: one in the passage over this one isn't the nearest)
			var dm := (mp.x - p.x) * (mp.x - p.x) + (mp.z - p.z) * (mp.z - p.z) + dh * dh
			if dm < d2:
				d2 = dm
				prey = mech
		if prey == null:
			continue
		var lr := maxf(LOOK_R, Swarm.G_POUNCE_MAX + G_LOOK) if kind[i] == "grappler" else LOOK_R
		if d2 > lr * lr:
			_look[i] = _tick + mini(int((sqrt(d2) - lr) / LOOK_V), 60) + 1
			continue
		var dy: float = p.y - (prey.pos as Vector3).y
		if _vox and nav.a_crawl[i] != 0 and kind[i] == "tank" and _leap_tick(i, prey, d2, md, dt):
			continue
		if md == TunnelNav.M_FREE or md == TunnelNav.M_SURF or (d2 < ARRIVED_R * ARRIVED_R and absf(dy) < 25.0):
			arrived[i] = 1  # (the graph brought it into its prey's chamber, or its bore near it)
		if kind[i] == "grappler":  # (the surface's own attacks and their cooldowns: TunnelSwings.think)
			nav.a_vmax[i] = float(TK["grappler"]["speed"]) * (Swarm.G_GUARD_ADV if claws.guarding(i) else 1.0)
			if swings.on.has(i):
				reached[i] = 1
				continue
			if swings.stunned(i) or claws.planted(i):
				nav.held[i] = 1
			cd[i] -= dt
			if cd[i] <= 0.0 and not swings.stunned(i) and md != TunnelNav.M_LEAP and nav.a_em[i] <= 0.0 and swings.think(i, prey, dt):
				nav.held[i] = 1
				reached[i] = 1
				continue
		if dy < -float(UP_REACH.get(kind[i], 6.0)) or dy > 22.0 or d2 > reach[i] * reach[i]:
			continue
		reached[i] = 1
		cd[i] -= dt
		if is_d[i] != 0:
			# (its body, not a ring round it: the surface's own contact box and blow, Swarm._nx_d_hit. Till 2026-12-26 it killed at 24 m, whichever side)
			var fw := nav.a_fwd[i]
			var rel: Vector3 = (prey.pos as Vector3) - p
			var along := rel.x * fw.x + rel.z * fw.z
			var across := absf(rel.x * fw.z - rel.z * fw.x)
			var dk: Dictionary = Swarm.KINDS["destroyer"]
			if along < -float(dk["len"]) * 0.3 or along > float(dk["len"]) * 0.5 + 2.0 or across > float(dk["r"]) + 1.5:
				continue
			var v := nav.a_spd[i]
			if v > D_HIT_V and _bites(i, prey):
				if prey.phase != "mech" or prey.get("downed") == true:
					_blow(prey, "torso", 999.0, "destroyer")
				else:
					var hit := DestroyerImpact.describe(p, atan2(-fw.x, -fw.z), v, float(TK["destroyer"]["speed"]), prey.pos, prey.vel)
					_blow(prey, hit[1], hit[2], hit[0])
				nav.a_spd[i] = 0.0
				cd[i] = blow_every[i]
				continue
		else:
			nav.held[i] = 1
		# (as on the surface, the Developer 2026-12-27: a machine on its feet is never bitten by the small ones. A Soldier-class mills round its feet;
		# a Tank-class is run into: crushed, or it grabs on, or it's thrown aside)
		if kind[i] == "warrior" and (_stands(prey) or dy < -WARRIOR_UP):
			continue
		if kind[i] == "tank" and prey.phase == "mech" and prey.get("downed") != true:
			_ram(i, prey, sqrt(d2), dy)
			continue
		if kind[i] == "grappler":
			if not _bites(i, prey):
				nav.held[i] = 0  # (the rock between them: on round it)
			continue
		if cd[i] <= 0.0:
			if not _bites(i, prey):
				cd[i] = 0.4
				nav.held[i] = 0  # (the rock between them: on round it)
				continue
			cd[i] = blow_every[i] * randf_range(0.8, 1.2)
			_blow(prey, blow_part[i], Swarm.WARRIOR_PEEL if kind[i] == "warrior" and prey.get("downed") == true else blow_dmg[i], kind[i])


const WARRIOR_UP := 6.0  # m off the floor its prey may be (the surface's own)
var _ramt := {}  # Tank-class -> when it was last run into


## A player's machine on its feet (the wing's are the surface's TM_SOFT: bitten standing too).
func _stands(prey) -> bool:
	return not prey is Wingman and prey.phase == "mech" and prey.get("downed") != true


## A Tank-class and a machine's legs: Swarm._contact's own rules and numbers.
func _ram(i: int, prey, d: float, dy: float) -> void:
	if d > float(Swarm.KINDS["tank"]["r"]) + 3.5 or absf(dy) > float(Swarm.KINDS["tank"]["h"]) + Swarm.RAM_AGL or not _bites(i, prey):
		return
	var to: Vector3 = ((prey.pos as Vector3) - nav.a_pos[i]) * Vector3(1, 0, 1)
	var vel: Vector3 = prey.vel if "vel" in prey else Vector3.ZERO
	var pv := Vector2(vel.x, vel.z).length()
	if prey is Wingman:
		if pv > 18.0:
			_blow(prey, "legs", 0.5, "ram")
			hit(i, 99.0, nav.a_pos[i], Vector3.ZERO, int(prey.slot))
		return
	if _t - float(_ramt.get(i, -99.0)) < Swarm.RAM_CD:
		return
	_ramt[i] = _t
	var v := maxf(-(vel.x * to.x + vel.z * to.z) / maxf(d, 0.1), pv * 0.6)
	if randf() < clampf((v - Swarm.RAM_V0) / Swarm.RAM_V1, Swarm.RAM_K_MIN, Swarm.RAM_K_MAX):
		var q := nav.a_pos[i]
		hit(i, 99.0, q, Vector3.ZERO, int(prey.slot))
		_blow(prey, "legs", Swarm.RAM_DMG + Swarm.RAM_DMG_V * v, "ram_tank")
		if Game.swarm != null:
			Game.swarm._crunch(q, "gore", -4.0, 0.75, "ground_hit")
		return
	var out := -to / maxf(d, 0.1)
	var chest := nav.a_pos[i] + Vector3(0, 7.0, 0)
	var sw = Game.swarm
	if sw != null and randf() < clampf(Swarm.RAM_LATCH - v * Swarm.RAM_LATCH / Swarm.RAM_LATCH_V, Swarm.RAM_LATCH_MIN, Swarm.RAM_LATCH) and not sw._cling_full(prey):
		if SwordCqb.held_catches(prey, chest):
			hit(i, 99.0, chest, -out, int(prey.slot))
		elif ShieldBlock.deflects(prey, chest):
			_flung(i, out, maxf(pv, 8.0))
		else:
			nav.a_vel[i] = Vector3.ZERO
			_take_hold(i, prey, _centre(i))
	elif pv > 4.0 and d > 0.1:
		_flung(i, out, pv)


func _flung(i: int, out: Vector3, v: float) -> void:
	var side := Vector3(-out.z, 0, out.x) * randf_range(-0.5, 0.5)
	nav.a_pos[i] += Vector3(0, 0.5, 0)
	nav._start_fall(i, (out + side).normalized() * (6.0 + v * 0.8) + Vector3(0, 5.0 + v * 0.3, 0))


## Nothing but air between it and its prey (from the next passage it bit through the wall).
func _bites(i: int, prey) -> bool:
	var a := nav.a_pos[i] + nav.a_up[i] * 3.0
	return not space.ray(a, (prey.pos as Vector3) + Vector3(0, 7, 0)).is_finite() or not space.ray(a + Vector3(0, 3, 0), (prey.pos as Vector3) + Vector3(0, 11, 0)).is_finite()


func _blow(prey, part: String, dmg: float, k: String) -> void:
	if prey == Game.player:
		if m != null and m.has_method("_on_player_hit"):
			m._on_player_hit(part, dmg, k)
	elif prey is RemotePilot:
		Net.send_hit_to(prey.slot, part, dmg, k)  # (another player: on their own machine)
	elif k.begins_with("destroyer") and float(prey._dimp_t) > 0.0:
		pass  # (its shield has just taken one: the same collision)
	elif not prey.downed or dmg > 0.0:
		prey.take_damage(part, dmg, k)


## THE SHIELD AND THE SWORD ON A DESTROYER-CLASS DOWN HERE (a player 2026-12-26, BLACK MARROW: "as if I'm not holding anything at
## all"): ShieldBlock and SwordCqb looked for the one that struck among the surface's (Swarm.near), found none, and let the blow
## through. These are the tunnels' within a blow's reach of a machine at p, as records Swarm's statics read ("tun": its number here).
const GUARD_R := 32.0  # m: a Destroyer-class's reach (TK), and a client's lag


static func rammers(p: Vector3) -> Array:
	var out := []
	var s := live
	if s == null or s.nav == null:
		return out
	for i in s.n:
		if s.is_d[i] == 0 or s.alive[i] == 0 or s.released[i] == 0 or s.nav.a_mode[i] == TunnelNav.M_OFF:
			continue
		var q := s.nav.a_pos[i]
		if Vector2(q.x - p.x, q.z - p.z).length() > GUARD_R or q.y - p.y < -float(UP_REACH["destroyer"]) or q.y - p.y > 24.0:
			continue
		var fw := s.nav.a_fwd[i]
		# (at the trample's speed at least: the host stops it as it strikes, so a client may see it standing already)
		out.append({"tun": i, "id": -1, "kind": "destroyer", "alive": true, "detached": true, "pos": q, "yaw": atan2(-fw.x, -fw.z), "v": maxf(s.nav.a_spd[i], D_TRAMPLE_V)})
	return out


## Number i alone, as rammers has them, however far off ({}: gone): the wing's brace (Wingman._brace_foe).
static func charger(i: int) -> Dictionary:
	var s := live
	if s == null or s.nav == null or i < 0 or i >= s.n or s.is_d[i] == 0 or not s._out(i):
		return {}
	var fw := s.nav.a_fwd[i]
	return {"tun": i, "id": BODY_ID - i, "kind": "destroyer", "alive": true, "detached": true, "pos": s.nav.a_pos[i], "yaw": atan2(-fw.x, -fw.z), "v": s.nav.a_spd[i]}


# --- THE LASER-CLASS DOWN HERE (0.7.12) -------------------------------------------------------------------------------

## They see and fire by LaserNet's rules (scripts/laser_tunnels.gd: line of sight through the tunnels); here is where they stand, which way
## they face, how they walk, and that they die as the rest do. The posts ("lasers") never leave their place; the ones of a wave or the pool
## walk the graph's floors (group 1: no cramped bore) and stand while they have someone (laser_hold).
const LASER_POST_MAX := 16  # a post
const LASER_MAX := 64  # all the posts together
const LASER_FACE := 3.0  # rad/s it comes round to its way again
var lasers := PackedInt32Array()  # every one of them, in or not
var is_l := PackedByteArray()  # 1 one that walks, 2 one on a post
var lgroup := PackedInt32Array()  # (its wave or post: laser.fire.group_gap_s)
var _lrec := {}  # creature -> its record: what LaserNet and LaserTell take for one of the surface's


func _posts() -> void:
	var left := LASER_MAX
	var posts: Array = (cfg["lasers"] as Array).duplicate() if cfg.get("lasers") is Array else []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tunnel-lasers="):  # (tests: point:n:spread, on any tunnel map)
			var b := a.substr(16).split(":")
			posts.append({"at": b[0], "n": int(b[1]) if b.size() > 1 else 1, "spread": float(b[2]) if b.size() > 2 else 20.0})
	for q in posts:
		if not q is Dictionary:
			continue
		var many := mini(clampi(int(q.get("n", 1)), 1, LASER_POST_MAX), left)
		if many <= 0:
			break
		left -= many
		_waves.append({"t": maxf(float(q.get("t", 0.0)), 0.0), "every": 0.0, "kinds": {"laser": many}, "post": q})


## The odd Fort-class in a hall big enough ("forts": [{"at": a waypoint or [x, y, z], "r": how far from there it walks, "wake_r"}]), asleep
## until somebody's in there with it. On every machine, the host's word on what they do (FortClass's own).
const FORT_ID := 700  # (their net_ids from here: a tunnel mission has no others)
func _forts() -> void:
	var k := -1
	for q in cfg.get("forts", []):
		k += 1
		var v = q.get("at")
		var at := Vector3.INF
		if v is Array and (v as Array).size() == 3:
			at = Vector3(float(v[0]), float(v[1]), float(v[2]))
		elif v is String and (Terrain.zone_data.get("waypoints", {}) as Dictionary).has(v):
			var wp: Dictionary = Terrain.zone_data["waypoints"][v]
			at = Vector3(float(wp["x"]), float(wp["y"]), float(wp["z"]))
		if not at.is_finite() or m == null:
			push_warning("TunnelSwarm: \"forts\" at %s: no such place in the tunnels" % str(v))
			continue
		at.y = space.floor_at(at + Vector3(0, 6.0, 0))
		var f := XinbaMake.fort(m, at, deg_to_rad(float(q.get("yaw", 0.0))))
		f.hall = at
		f.hall_r = float(q.get("r", 60.0))
		f.net_id = FORT_ID + k
		f.wake_r = float(q.get("wake_r", 220.0))
		f.awake = false
		m.world_root.add_child(f)


## Laser-class i to its place on its post: the j-th of them, somewhere open on the same floor.
func _post(wi: int, i: int, j: int) -> void:
	var q: Dictionary = _waves[wi]["post"]
	var v = q.get("at")
	var at := Vector3.INF
	if v is Array and (v as Array).size() == 3:
		at = Vector3(float(v[0]), float(v[1]), float(v[2]))
	elif v is String:
		var wp: Dictionary = Terrain.zone_data.get("waypoints", {}).get(v, {})
		if wp.has("y"):
			at = Vector3(float(wp["x"]), float(wp["y"]), float(wp["z"]))
	var fl: float = space.floor_at(at + Vector3(0, 3.0, 0)) if at.is_finite() else -INF
	if not at.is_finite() or not space.is_free(Vector3(at.x, fl + 3.0, at.z)):
		if j == 0:
			push_warning("TunnelSwarm: \"lasers\" at %s: no such place in the tunnels" % str(v))
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = i * 7919 + 29
	var p := Vector3(at.x, fl, at.z)
	var r := clampf(float(q.get("spread", 20.0)), 0.0, 400.0)
	for k in 40 if j > 0 else 0:
		var a := rng.randf() * TAU
		var d := r * sqrt(rng.randf())
		var c := Vector3(at.x + cos(a) * d, fl, at.z + sin(a) * d)
		var cf: float = space.floor_at(c + Vector3(0, 6.0, 0))
		c.y = cf
		if absf(cf - fl) > 12.0 or space.in_column(c, 3.0) or not space.is_free(c + Vector3(0, 3.0, 0)) or not space.floor_near(c, 2.0):
			continue
		var apart := true
		for o in lasers:
			if o != i and is_l[o] == 2 and released[o] != 0 and nav.a_pos[o].distance_squared_to(c) < 64.0:
				apart = false
				break
		if apart:
			p = c
			break
	nav.a_e[i] = 0
	nav.a_mode[i] = TunnelNav.M_HOLD
	nav.a_pos[i] = p
	nav.a_up[i] = Vector3.UP
	nav.a_spd[i] = 0.0
	laser_rec(i)["yaw"] = deg_to_rad(float(q["yaw"])) if q.has("yaw") else rng.randf() * TAU
	nav.a_fwd[i] = Basis(Vector3.UP, float(laser_rec(i)["yaw"])) * Vector3.FORWARD
	released[i] = 1
	_come_in(i)
	_rel_t[i] = _t


## Is it in, alive, and (a guest) heard of lately?
func laser_up(i: int) -> bool:
	return i < n and released[i] != 0 and alive[i] != 0 and _stale[i] == 0 and nav.a_mode[i] != TunnelNav.M_OFF


## Living, and how many have come in: the HUD's tally.
func laser_tally() -> Vector2i:
	var t := Vector2i.ZERO
	for i in lasers:
		if released[i] != 0:
			t += Vector2i(alive[i], 1)
	return t


func laser_rec(i: int) -> Dictionary:
	var r = _lrec.get(i)
	if r == null:
		var f := nav.a_fwd[i]
		r = {"tl": i, "id": LaserNet.TUN_ID + i, "kind": "laser", "alive": alive[i] != 0, "detached": true, "pos": nav.a_pos[i], "yaw": atan2(-f.x, -f.z), "hold": -1.0, "turn": -1.0}
		_lrec[i] = r
	return r


func laser_hold(i: int, secs: float) -> void:
	laser_rec(i)["hold"] = _t + secs


## Turned toward `at`, `most` rad at most; how far off it still is.
func laser_turn(i: int, at: Vector3, most: float) -> float:
	var r := laser_rec(i)
	var p := nav.a_pos[i]
	var want := atan2(-(at.x - p.x), -(at.z - p.z))
	r["yaw"] = float(r["yaw"]) + clampf(angle_difference(float(r["yaw"]), want), -most, most)
	r["turn"] = _t + 0.25
	return absf(angle_difference(float(r["yaw"]), want))


## It's irradiating (as Swarm.laser_firing).
func laser_firing(i: int, lead: float, hold: float) -> void:
	if not laser_up(i):
		return
	var r := laser_rec(i)
	r["lfu"] = maxf(float(r.get("lfu", 0.0)), _t + hold)
	if not r.has("lfs"):
		r["lfs"] = fposmod((float(Game.swarm._bt) if Game.swarm != null else 0.0) - lead, Swarm.BT_WRAP)
		r.erase("lre")


## The one nearest a beam's start that hasn't just fired (-1: none within r).
func laser_near(p: Vector3, r: float) -> int:
	var best := -1
	var bd := r * r
	for i in lasers:
		if laser_up(i) and not Game.lasers.recharging_id(LaserNet.TUN_ID + i):
			var d := nav.a_pos[i].distance_squared_to(p)
			if d < bd:
				bd = d
				best = i
	return best


func _laser_tick(dt: float) -> void:
	for i in lasers:
		if released[i] == 0:
			continue
		var r := laser_rec(i)
		r["pos"] = nav.a_pos[i]
		r["alive"] = laser_up(i)
		if alive[i] == 0:
			continue
		var f := nav.a_fwd[i]
		var y := float(r["yaw"])
		if _t >= float(r["turn"]) and (not authority or (is_l[i] == 1 and nav.held[i] == 0)):
			var w := atan2(-f.x, -f.z)
			y += clampf(angle_difference(y, w), -LASER_FACE * dt, LASER_FACE * dt)
			r["yaw"] = y
		if absf(angle_difference(atan2(-f.x, -f.z), y)) > 0.01:
			nav.a_fwd[i] = Vector3(-sin(y), 0.0, -cos(y))
		if r.has("lfs") and _t > float(r["lfu"]):
			r.erase("lfs")
			r["lre"] = float(Game.swarm._bt) if Game.swarm != null else 0.0
			r["lrt"] = _t
		elif r.has("lre") and _t - float(r["lrt"]) > 1.0:
			r.erase("lre")


# --- what the wing sees (Wingman._pick_target, _shoot) --------------------------------------------------------------

## Anything alive within r of p? (is she in a fight)
func contact(p: Vector3, r: float) -> bool:
	var r2 := r * r
	for i in nav.act:
		if alive[i] != 0 and released[i] != 0 and nav.a_pos[i].distance_squared_to(p) < r2:
			return true
	return false


## A wing machine's pick: the one nearest her that she can see (the big ones count as nearer), as a target her guns take like any other.
## One dictionary a creature, so "the same target" stays the same.
func pick_for(eye: Vector3, r: float, who: Wingman = null) -> Dictionary:
	var r2 := r * r
	var near: Array = []
	for i in nav.act:
		if alive[i] == 0 or released[i] == 0:
			continue
		var d2 := nav.a_pos[i].distance_squared_to(eye)
		if d2 < r2:
			near.append([d2 * (0.35 if is_d[i] != 0 or kind[i] == "grappler" else (0.2 if is_l[i] != 0 else 1.0)), i])
	near.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	if _vox and who != null:
		# (in the voxel hive they're overhead and on every wall: the nearest it can bring its guns to bear on, looked for further down the list)
		var inv := who.hull_basis().inverse()
		var tries := 0
		for q in near:
			var i := int(q[1])
			var c := _centre(i) + nav.a_up[i] * 1.5
			var to := (c - eye).normalized()
			var pitch := asin(clampf(to.y, -1.0, 1.0))
			if pitch < PilotMech.AIM_PITCH_LO + 0.05 or pitch > PilotMech.AIM_PITCH_HI - 0.05 or (who.noe and not Weapons.arc_ok(inv * to, false, true, who.yaw_limit())):
				continue
			if not space.ray(eye, c).is_finite():
				return _proxy(i)
			tries += 1
			if tries >= 14:
				break
		return {}
	for q in near.slice(0, 18 if _vox else 6):  # (the voxel hive: the nearest few are often the other side of a wall)
		var i := int(q[1])
		if not space.ray(eye, _centre(i) + (nav.a_up[i] * 1.5 if _vox else Vector3.ZERO)).is_finite():
			return _proxy(i)
	return {}


func _proxy(i: int) -> Dictionary:
	if not _proxies.has(i):
		_proxies[i] = {"tun": i, "kind": kind[i], "alive": true, "detached": true, "pos": _centre(i)}
	var d: Dictionary = _proxies[i]
	d["pos"] = _centre(i)
	d["alive"] = alive[i] != 0
	var fw := nav.a_fwd[i]
	d["yaw"] = atan2(-fw.x, -fw.z)
	return d


# --- THE MACHINE'S OWN ARMS ON THEM (Hive review 2026-12-26: the pylons' AUTO, the swords, the bash, the feet and the self-destruct all
# asked the surface swarm alone, and did nothing down here) ---------------------------------------------------------------------------

func _out(i: int) -> bool:
	return alive[i] != 0 and released[i] != 0 and nav.a_mode[i] != TunnelNav.M_OFF


## The living within r of p, for the pylons' AUTO: the one record each has (_proxy), so "the same target" stays the same.
func targets(p: Vector3, r: float) -> Array:
	var out := []
	var r2 := r * r
	for i in nav.act:
		if _out(i) and nav.a_pos[i].distance_squared_to(p) < r2:
			out.append(_proxy(i))
	return out


## The living within r of p as the swords read a BETA (Swarm.near's kind of record; "pos" where its feet would be for its middle to be
## where it is, on a wall or a roof too). Blows go back through Swarm.blade_hit -> blade.
const BODY_ID := -100000  # (their ids: BODY_ID - number, never a surface one's nor a Fort-class knee's)
static func bodies(p: Vector3, r: float) -> Array:
	var out := []
	var s := live
	if s == null or s.nav == null:
		return out
	for i in s.nav.act:
		if not s._out(i):
			continue
		var h := float((Swarm.KINDS[s.kind[i]] as Dictionary)["h"])
		var at := s.nav.a_pos[i] + s.nav.a_up[i] * h * 0.5 - Vector3(0, h * 0.5, 0)
		if at.distance_to(p) < r:
			var fw := s.nav.a_fwd[i]
			out.append({"tun": i, "id": BODY_ID - i, "kind": s.kind[i], "alive": true, "detached": true, "pos": at, "yaw": atan2(-fw.x, -fw.z), "up": s.nav.a_up[i].y,
					"v": s.nav.a_spd[i]})
			if s.swings.on.has(i):
				(out[-1] as Dictionary)["swing"] = s.swings.on[i]  # (its attack, as the surface's: MeleeAI._threat, Wingman._slam_dodge)
	return out


## The Grappler-class wrestling this slot's machine, as bodies() has it, or {} (ShieldBlock.pounce_plate).
func pounced(slot_: int) -> Dictionary:
	var i := swings.pouncer_on(slot_)
	if i < 0:
		return {}
	for c in grapplers(nav.a_pos[i], 5.0):
		if int(c["tun"]) == i:
			return c
	return {}


## The living Grapplers-class within r of p, as bodies() has them (whoever looks for the one that struck).
static func grapplers(p: Vector3, r: float) -> Array:
	var out := []
	var s := live
	if s == null or s.nav == null:
		return out
	for i in s.nav.act:
		if s.kind[i] == "grappler" and s._out(i) and s.nav.a_pos[i].distance_squared_to(p) < r * r:
			var fw := s.nav.a_fwd[i]
			var c := {"tun": i, "id": BODY_ID - i, "kind": "grappler", "alive": true, "detached": true, "pos": s.nav.a_pos[i], "yaw": atan2(-fw.x, -fw.z), "up": s.nav.a_up[i].y, "v": s.nav.a_spd[i]}
			if s.swings.on.has(i):
				c["swing"] = s.swings.on[i]
			out.append(c)
	return out


## A record from bodies() brought up to date (a wingman's blade holds on to its foe from look to look).
static func renew(c: Dictionary) -> void:
	var s := live
	var i := int(c["tun"])
	if s == null or not s._out(i):
		c["alive"] = false
		return
	var h := float((Swarm.KINDS[s.kind[i]] as Dictionary)["h"])
	c["pos"] = s.nav.a_pos[i] + s.nav.a_up[i] * h * 0.5 - Vector3(0, h * 0.5, 0)
	if s.swings.on.has(i):
		c["swing"] = s.swings.on[i]
	else:
		c.erase("swing")
	c["up"] = s.nav.a_up[i].y
	c["yaw"] = atan2(-s.nav.a_fwd[i].x, -s.nav.a_fwd[i].z)
	c["v"] = s.nav.a_spd[i]


## The Destroyer-class bearing down on p, as Swarm.destroyer_lanes gives the surface's (the wing's dodge and shields: they never saw one
## coming down here). Only one with nothing but air between: round a bend it isn't on this line yet.
const LANE_DY := 14.0
static func lanes(p: Vector3, see: float, lane: float) -> Array:
	var out := []
	var s := live
	if s == null or s.nav == null:
		return out
	for i in s.nav.act:
		if s.is_d[i] == 0 or not s._out(i) or s.nav.a_spd[i] < 3.0:
			continue
		var cp := s.nav.a_pos[i]
		var cf := Vector3(s.nav.a_fwd[i].x, 0.0, s.nav.a_fwd[i].z)
		if absf(cp.y - p.y) > LANE_DY + 0.35 * Vector2(p.x - cp.x, p.z - cp.z).length() or cf.length() < 0.1:
			continue  # (another level; a ramp's slope between them is let be)
		cf = cf.normalized()
		var dd := Vector3(p.x - cp.x, 0.0, p.z - cp.z)
		var at := dd.dot(cf)
		var ve := maxf(s.nav.a_spd[i], 15.0)
		if at < -12.0 or at > ve * see + 30.0:
			continue
		var off := dd - cf * at
		if off.length() > lane or s.space.ray(cp + Vector3(0, 8, 0), p + Vector3(0, 8, 0)).is_finite():
			continue
		out.append({"id": BODY_ID - i, "pos": cp, "fwd": cf, "v": s.nav.a_spd[i], "along": at, "off": off, "tti": maxf(at, 0.0) / ve})
	return out


## Which way off the nearest one's line (Swarm.destroyer_escape's answer); ZERO: none on p.
static func escape(p: Vector3, l: Array) -> Vector3:
	var best := INF
	var way := Vector3.ZERO
	for c in l:
		if float(c["tti"]) < best and float(c["v"]) >= D_TRAMPLE_V:
			best = float(c["tti"])
			var f: Vector3 = c["fwd"]
			var side := Vector3(-f.z, 0, f.x)
			way = side if (c["off"] as Vector3).dot(side) >= 0.0 else -side
			for q: Vector3 in [way, -way]:  # (not into a wall it's stood against)
				if not live.space.ray(p + Vector3(0, 8, 0), p + Vector3(0, 8, 0) + q * 25.0).is_finite():
					way = q
					break
	return way


const BLADE_STUN := 0.8  # s before one that lives through a cut strikes

func blade(c: Dictionary, dmg: float, way: Vector3, by: int, at: Vector3) -> void:
	var i := int(c["tun"])
	hit(i, dmg, at, way, by)
	cd[i] = maxf(cd[i], BLADE_STUN)
	c["alive"] = alive[i] != 0
	if Game.gore != null and at.is_finite():
		Game.gore.spurt(at, way, 2.0 if kind[i] == "grappler" else 1.0)


## Underfoot at `at`: those of `kinds` within `reach` of it (Swarm.stomp_under's measure) crushed; how many.
func stomp(at: Vector3, by: int, kinds: Array, reach: float) -> int:
	var c := 0
	for i in nav.act:
		if not _out(i) or not kind[i] in kinds or nav.a_up[i].y < 0.6:
			continue
		var q := nav.a_pos[i]
		if absf(q.y - at.y) < 4.0 and Vector2(q.x - at.x, q.z - at.z).length() < float((Swarm.KINDS[kind[i]] as Dictionary)["r"]) * 0.6 + reach:
			hit(i, 1000.0, q, Vector3.DOWN, by)
			if Game.gore != null:
				Game.gore.blood(q, 2.0)
			c += 1
	return c


## Parried, or a plate in its face (Swarm.parry_stun, the host's): it reels where it is.
func reel(i: int, from: Vector3, t: float) -> void:
	if i < 0 or i >= n or alive[i] == 0:
		return
	if kind[i] == "grappler":
		swings.stun(i, from, t)
	elif is_d[i] == 0 and is_l[i] == 0:
		nav.a_spd[i] = 0.0
		cd[i] = maxf(cd[i], t)


## A shield's bash (ShieldBlock.bash_hits, the host's): [cut down, thrown, reeling].
func bash(pos: Vector3, fwd: Vector3, r: float, cos_a: float, edge_dmg: float, edge_g: float, fling: float, stun: float, g_stun: float, by: int) -> Array:
	var o := [0, 0, 0]
	for i in nav.act.duplicate():
		if not _out(i) or not kind[i] in ["tank", "warrior", "grappler"]:
			continue
		var to := nav.a_pos[i] - pos
		if to.length() > r or absf(to.y) > 14.0:
			continue
		to.y = 0.0
		if to.length() < 0.5 or to.normalized().dot(fwd) < cos_a:
			continue
		var dir := to.normalized()
		if kind[i] == "grappler":
			if edge_g > 0.0:
				hit(i, edge_g, _centre(i), dir, by)
			swings.stun(i, pos, g_stun)
			o[2] += 1
		elif edge_dmg > 0.0:
			hit(i, edge_dmg, _centre(i), dir, by)
			o[0] += 1
		else:
			nav.a_pos[i] += nav.a_up[i] * 0.5
			nav._start_fall(i, dir * fling + Vector3.UP * 5.0)
			cd[i] = maxf(cd[i], stun)
			o[1] += 1
	return o


## Her target brought up to date this tick.
func refresh(d: Dictionary) -> void:
	_proxy(int(d["tun"]))


## Those standing round their prey kept apart (the bores' traffic keeps its own lanes). A packed spatial hash (SEP_B
## buckets of SEP_CELL m cells, every SEP_EVERY ticks, a linked list through _sn): no allocation, no dictionary.
const SEP_B := 2048
const SEP_CELL := 8.0
const SEP_EVERY := 3  # (ticks)
const SEP_MAX := 6  # (contacts: deep in a crowd, the first few are shove enough)
var _sh := PackedInt32Array()
var _sn := PackedInt32Array()


static func _sep_bucket(cx: int, cy: int, cz: int) -> int:
	return ((cx * 73856093) ^ (cy * 19349663) ^ (cz * 83492791)) & (SEP_B - 1)


func _separate() -> void:
	if _sh.size() != SEP_B:
		_sh.resize(SEP_B)
		_sn.resize(n)
	_sh.fill(-1)
	var any := false
	for i in nav.act:
		var md := nav.a_mode[i]
		if alive[i] != 0 and (md == TunnelNav.M_FREE or md == TunnelNav.M_HOLD or md == TunnelNav.M_SURF):
			var p := nav.a_pos[i]
			var b := _sep_bucket(floori(p.x / SEP_CELL), floori(p.y / 20.0), floori(p.z / SEP_CELL))
			_sn[i] = _sh[b]
			_sh[b] = i
			any = true
	if not any:
		return
	var dt := get_physics_process_delta_time()
	for i in n:
		var md := nav.a_mode[i]
		if alive[i] == 0 or not (md == TunnelNav.M_FREE or md == TunnelNav.M_HOLD or md == TunnelNav.M_SURF) or nav.held[i] != 0:
			continue  # (biting: it holds its ground; the others go round it)
		var p := nav.a_pos[i]
		var cx := floori(p.x / SEP_CELL)
		var cy := floori(p.y / 20.0)
		var cz := floori(p.z / SEP_CELL)
		var ri := nav.a_r[i]
		var push := Vector3.ZERO
		var contacts := 0
		for oz in range(-1, 2):
			for ox in range(-1, 2):
				var j := _sh[_sep_bucket(cx + ox, cy, cz + oz)]
				while j >= 0 and contacts < SEP_MAX:
					if j != i and nav.a_r[j] >= ri * 0.5:  # (the small ones don't shove a Destroyer-class about)
						var q := nav.a_pos[j]
						var dx := p.x - q.x
						var dz := p.z - q.z
						var want := (ri + nav.a_r[j]) * 0.75
						var d2 := dx * dx + dz * dz
						if d2 < want * want and absf(p.y - q.y) < 12.0:
							var dd := sqrt(d2)
							if dd < 0.01:
								dx = sin(float(i))
								dz = cos(float(i))
								dd = 1.0
							push += Vector3(dx / dd, 0.0, dz / dd) * (want - dd) * 2.5
							contacts += 1
					j = _sn[j]
		if md != TunnelNav.M_HOLD:
			nav.a_vel[i] = push * float(SEP_EVERY)  # (every SEP_EVERY ticks)
		elif push != Vector3.ZERO:
			nav.a_pos[i] += push * dt * float(SEP_EVERY)


# --- the hits -------------------------------------------------------------------------------------------------------

var _grid_dirty := true


func _grid() -> void:
	_grid_dirty = false
	_cell.clear()
	for i in nav.act:
		if alive[i] == 0 or nav.a_mode[i] == TunnelNav.M_OFF:
			continue
		var c := _centre(i)
		var key := Vector3i(floori(c.x / CELL), floori(c.y / CELL), floori(c.z / CELL))
		var l: PackedInt32Array = _cell.get(key, PackedInt32Array())
		l.append(i)
		_cell[key] = l


func _centre(i: int) -> Vector3:
	return nav.a_pos[i] + nav.a_up[i] * hit_y[i]


## The first living BETA a round's step from a to b passes within its size (plus the round's own, rr) of: [index, the
## point on it], or [].
func trace(a: Vector3, b: Vector3, rr: float) -> Array:
	if _grid_dirty:
		_grid()  # (built on the tick's first round only: nothing fired, nothing built)
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z)) - Vector3(14, 14, 14)
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z)) + Vector3(14, 14, 14)
	var ab := b - a
	var l2 := maxf(ab.length_squared(), 1e-6)
	var best := -1
	var bt := INF
	for cz in range(floori(lo.z / CELL), floori(hi.z / CELL) + 1):
		for cy in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
				var l = _cell.get(Vector3i(cx, cy, cz))
				if l == null:
					continue
				for i in l:
					if alive[i] == 0:
						continue
					var c := _centre(i)
					var t := clampf((c - a).dot(ab) / l2, 0.0, 1.0)
					var r := hit_r[i] + rr
					if (a + ab * t).distance_squared_to(c) < r * r and t < bt:
						bt = t
						best = i
	if best < 0:
		return []
	var c := _centre(best)
	var t := clampf((c - a).dot(ab) / l2, 0.0, 1.0)
	var q := a + ab * t
	var out := q - c
	var at := c + (out.normalized() * minf(out.length(), float(TK[kind[best]]["hit_r"])) if out.length() > 0.01 else Vector3.ZERO)
	return [best, at - ab.normalized() * float(TK[kind[best]]["hit_r"]) * 0.4]


## A round into it (dir: the round's way). True if the Destroyer-class's crest turned it (a shot from in front).
func hit(i: int, dmg: float, at: Vector3, dir: Vector3, by := 0, cause := -1) -> bool:
	if alive[i] == 0:
		return false
	var glance := false
	hits += 1
	if kind[i] == "grappler" and not (_asked and authority):  # (a guest's round: its claws have had their share there. cause -1: a blade, a bash, a plate)
		dmg = claws.through(i, dmg, at, dir, cause, cause < 0)
	if not authority:
		Net.request_tun_hit(i, dmg, dir)  # (the host decides; on this machine's own count it may die here now)
	if kind[i] == "destroyer" and dir.dot(nav.a_fwd[i]) < -CREST_COS:
		dmg *= CREST_K
		glance = true
	if swings.exposed(i):
		dmg *= Swarm.EXPOSED_MULT  # (its clubs stuck in the dirt, or thrown off a pounce)
	hp[i] -= BetaKinds.soaked(dmg, Swarm.SOAK[Swarm.KIND_I[kind[i]]])  # (BETA ARMOUR: a mod's soak; its parts are the surface's only)
	if hp[i] <= 0.0:
		_die(i, by)
	return glance


## A burst: everything within radius takes dmg, less further out (clear: only those with no rock between, a self-destruct's).
func splash(at: Vector3, radius: float, dmg: float, by := 0, clear := false) -> void:
	if dmg <= 0.0:
		return
	if not authority:
		Net.request_tun_splash(at, radius, dmg)
	for i in n:
		if alive[i] == 0 or nav.a_mode[i] == TunnelNav.M_OFF:
			continue
		var d := _centre(i).distance_to(at)
		if d < radius + float(TK[kind[i]]["hit_r"]) and not (clear and space.ray(at, _centre(i) + nav.a_up[i] * 1.5).is_finite()):
			hp[i] -= BetaKinds.soaked(dmg * clampf(1.0 - d / (radius + float(TK[kind[i]]["hit_r"])), 0.25, 1.0), Swarm.SOAK[Swarm.KIND_I[kind[i]]])
			if hp[i] <= 0.0:
				_die(i, by)


func _die(i: int, by := 0) -> void:
	alive[i] = 0
	nav.kill(i)
	dead_bt[i] = float(Game.swarm._bt) if Game.swarm != null else 0.0
	_dead_t[i] = _t
	if not authority:
		return  # (a client: dead here on its own count; the host's word comes back as EV_TUN_KILL)
	kills += 1
	Game.add_stat(by, "kills", 1)  # (as the surface swarm's: the HUD's tally, the debrief)
	if is_l[i] != 0:
		Game.add_stat(by, "lasers", 1)
	if Net.online():
		Net.send_tun_killed(i)


var _asked := false  # (a guest's hit being settled)


# --- co-op (see the top) ---------------------------------------------------------------------------------------------

func _on_hit_request(by: int, id: int, dmg: float, dir: Vector3) -> void:
	if id >= 0 and id < n:
		var was := alive[id]
		_asked = true
		hit(id, dmg, Vector3.ZERO, dir, by)
		_asked = false
		if was != 0 and alive[id] == 0:
			remote_kills += 1


func _on_splash_request(by: int, at: Vector3, radius: float, dmg: float) -> void:
	splash(at, radius, dmg, by)


var _snap_n := 0
## The host: each other player the ones near them.
func _net_send(dt: float) -> void:
	_snap_t -= dt
	if _snap_t > 0.0:
		return
	_snap_t = SNAP_EVERY
	_snap_n += 1
	for w in Game.wing:
		if w is RemotePilot and Net.is_human(w.slot):
			var peer := Net.peer_of_slot(w.slot)
			if peer > 1:
				for pkt in snapshot_packets(w.pos if w.alive else _watched(w.pos)):
					Net.send_tun_snapshot(peer, pkt)


## A dead player watches whoever's left, wherever they've got to (their machine doesn't say whom): each group of the living in turn, a snapshot each
## (nearly always one group: every snapshot). By their wreck alone, those they watched went on with no BETA round them.
var _watch_n := 0
func _watched(wreck: Vector3) -> Vector3:
	var at := PackedVector3Array()
	for mech in _mechs:
		var p: Vector3 = mech.pos
		var apart := true
		for q in at:
			apart = apart and q.distance_squared_to(p) > 400.0 * 400.0
		if apart:
			at.append(p)
	if at.is_empty():
		return wreck
	_watch_n += 1
	return at[_watch_n % at.size()]


## The nearest SNAP_MAX within SNAP_R of at (the dead a few seconds, while they fall): a header (at, f32 x3; the count, u16), then
## SNAP_B bytes each: id u16, feet s16 x3 (from at, SNAP_Q a metre), up s8 x3, facing s8 x3, mode | held << 3 | alive << 4 | how often it's
## been used again << 5, speed x2.
func snapshot_packets(at: Vector3) -> Array:
	var near: Array = []
	var r2 := SNAP_R * SNAP_R
	for i in nav.act:
		if released[i] == 0 or nav.a_mode[i] == TunnelNav.M_OFF or (alive[i] == 0 and _t - _dead_t[i] > 4.0):
			continue
		var d2 := nav.a_pos[i].distance_squared_to(at)
		if is_l[i] != 0:  # (a Laser-class can have a line on them from further than that, down a shaft: always sent, seldomer far off)
			if d2 < r2 or (_snap_n + i) % 5 == 0:
				near.append(Vector2(0.0, i))
		elif d2 < r2:
			near.append(Vector2(d2, i))
	if near.size() > SNAP_MAX:
		near.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
		near.resize(SNAP_MAX)
	var out: Array = []
	var k := 0
	while k < near.size():
		var cnt := mini(SNAP_PER_PKT, near.size() - k)
		var d := PackedByteArray()
		d.resize(14 + cnt * SNAP_B)
		d.encode_float(0, at.x)
		d.encode_float(4, at.y)
		d.encode_float(8, at.z)
		d.encode_u16(12, cnt)
		var o := 14
		for j in cnt:
			var i := int((near[k + j] as Vector2).y)
			var q := (nav.a_pos[i] - at) * SNAP_Q
			var up := nav.a_up[i]
			var fw := nav.a_fwd[i]
			d.encode_u16(o, i)
			d.encode_s16(o + 2, clampi(roundi(q.x), -32767, 32767))
			d.encode_s16(o + 4, clampi(roundi(q.y), -32767, 32767))
			d.encode_s16(o + 6, clampi(roundi(q.z), -32767, 32767))
			d.encode_s8(o + 8, clampi(roundi(up.x * 127.0), -127, 127))
			d.encode_s8(o + 9, clampi(roundi(up.y * 127.0), -127, 127))
			d.encode_s8(o + 10, clampi(roundi(up.z * 127.0), -127, 127))
			d.encode_s8(o + 11, clampi(roundi(fw.x * 127.0), -127, 127))
			d.encode_s8(o + 12, clampi(roundi(fw.y * 127.0), -127, 127))
			d.encode_s8(o + 13, clampi(roundi(fw.z * 127.0), -127, 127))
			d[o + 14] = (nav.a_mode[i] & 7) | (nav.held[i] << 3) | (alive[i] << 4) | (_gen[i] << 5)
			d[o + 15] = clampi(roundi(nav.a_spd[i] * 2.0), 0, 255)
			o += SNAP_B
		out.append(d)
		k += cnt
	return out


## A client: the host's word on where these are.
const REVIVE_S := 1.5  # s: a kill counted here should be the host's by then
func apply_snapshot(d: PackedByteArray) -> void:
	if d.size() < 14 or nav == null:
		return
	_snaps_in += 1
	var at := Vector3(d.decode_float(0), d.decode_float(4), d.decode_float(8))
	var cnt := d.decode_u16(12)
	var o := 14
	for j in cnt:
		if o + SNAP_B > d.size():
			return
		var i := d.decode_u16(o)
		var p := at + Vector3(d.decode_s16(o + 2), d.decode_s16(o + 4), d.decode_s16(o + 6)) / SNAP_Q
		var up := Vector3(d.decode_s8(o + 8), d.decode_s8(o + 9), d.decode_s8(o + 10)) / 127.0
		var fw := Vector3(d.decode_s8(o + 11), d.decode_s8(o + 12), d.decode_s8(o + 13)) / 127.0
		var fl := int(d[o + 14])
		var spd := d[o + 15] / 2.0
		o += SNAP_B
		if i >= n:
			continue
		if (fl >> 5) != _gen[i]:  # (one of the pool's, out again)
			_gen[i] = fl >> 5
			_whole(i)
			released[i] = 0
		if (fl >> 4) & 1 == 1 and alive[i] == 0 and _t - _dead_t[i] > REVIVE_S:
			_whole(i)  # (dead here on this machine's own count, never the host's: it bit on, unseen and past shooting)
			released[i] = 0
		if (fl >> 4) & 1 == 0 and alive[i] != 0:
			remote_killed(i)  # (its kill's on its way: dead here now)
		var md := fl & 7
		if alive[i] == 0:
			md = TunnelNav.M_DEAD  # (dead here: it stays dead, whatever the host has)
		var up_n := up.normalized() if up.length() > 0.5 else Vector3.UP
		var fw_n := fw.normalized() if fw.length() > 0.5 else nav.a_fwd[i]
		if released[i] == 0 or _stale[i] == 1 or nav.a_pos[i].distance_squared_to(p) > 900.0:
			nav.a_pos[i] = p
			nav.a_up[i] = up_n
			nav.a_fwd[i] = fw_n
			_tvel[i] = Vector3.ZERO
		else:
			var gap := _t - _seen_t[i]
			_tvel[i] = (p - _tlast[i]) / maxf(gap, SNAP_EVERY) if gap < 0.5 else Vector3.ZERO  # (from the host's last word, not from _tgt, run on ahead since: that made it v, 0, v, 0, and backwards after a late snapshot; one come early still covers SNAP_EVERY. A player 2026-12-26, NDIV-7V: "wiggling back and forth")
		_tgt[i] = p
		_tlast[i] = p
		_tup[i] = up_n
		_tfwd[i] = fw_n
		_seen_t[i] = _t
		_stale[i] = 0
		released[i] = 1
		_come_in(i)
		if md == TunnelNav.M_LEAP and nav.a_mode[i] != md:
			nav.a_air[i] = 0.0
		nav.a_mode[i] = md
		nav.a_spd[i] = spd
		nav.held[i] = (fl >> 3) & 1


## A client: the host killed it (or the snapshot says it's dead).
func remote_killed(i: int) -> void:
	if i >= 0 and i < n and alive[i] != 0:
		_die(i)
		kills += 1


## A client's tick: no driving, no fight; each eased toward where the host says it is (and on along its way a little past the
## last word); one it hasn't heard of lately isn't drawn; the bodies are left lying.
func _client_tick(dt: float) -> void:
	var k := 1.0 - exp(-14.0 * dt)
	for i in n:
		if released[i] == 0 or _stale[i] == 1:
			continue
		var since := _t - _seen_t[i]
		if since > STALE_S and alive[i] != 0:
			_stale[i] = 1
			continue
		nav.a_air[i] += dt
		if since < 0.25:
			_tgt[i] += _tvel[i] * dt
		nav.a_pos[i] = nav.a_pos[i].lerp(_tgt[i], k)
		nav.a_up[i] = nav.a_up[i].lerp(_tup[i], k).normalized()
		var fw := nav.a_fwd[i].lerp(_tfwd[i], k)
		if fw.length_squared() > 1e-4:
			nav.a_fwd[i] = fw.normalized()
	if not lasers.is_empty():
		_laser_tick(dt)
	swings.tick(dt)
	claws.tick()
	_tick += 1
	_sections()
	_grid_dirty = true
	_write_draw(false)
	if _net_test:
		_net_test_tick(dt)


func _net_test_tick(dt: float) -> void:
	_nt_fire -= dt
	if _nt_fire <= 0.0 and Game.player != null:
		_nt_fire = 1.0
		var best := -1
		var bd := INF
		for i in n:
			if alive[i] != 0 and released[i] != 0 and _stale[i] == 0:
				var d2 := nav.a_pos[i].distance_squared_to(Game.player.pos)
				if d2 < bd:
					bd = d2
					best = i
		if best >= 0:
			_nt_shot += 1
			hit(best, 30.0, Vector3.ZERO, (nav.a_pos[best] - Game.player.pos).normalized(), Net.my_slot)
	_nt_log -= dt
	if _nt_log <= 0.0:
		_nt_log = 2.0
		var drawn := 0
		var near := INF
		for i in n:
			if released[i] != 0 and _stale[i] == 0 and alive[i] != 0:
				drawn += 1
				if Game.player != null:
					near = minf(near, nav.a_pos[i].distance_to(Game.player.pos))
		LogBatch.out("TUNNEL NET CLIENT t %.0f: %d snapshots in, %d drawn alive (nearest %.0f m), %d dead here, %d host kills heard, %d shots fired, %d bites taken" % [_t, _snaps_in, drawn, near, alive.count(0), kills, _nt_shot, _bites_in])


# --- drawing --------------------------------------------------------------------------------------------------------

## What each was last drawn as: where, which way, and 1 if its data moves by itself (a body, a leap, a Destroyer-class's stride).
var _wp := PackedVector3Array()
var _wf := PackedVector3Array()
var _wu := PackedVector3Array()
var _wk := PackedByteArray()


func _write_draw(first: bool) -> void:
	if _wk.size() != n:
		_wp.resize(n)
		_wf.resize(n)
		_wu.resize(n)
		_wk.resize(n)
		_wk.fill(1)
	var eye: Vector3 = Game.player.pos if Game.player != null else Vector3.ZERO
	for k in _mm:
		for b in BANDS:
			_prev[k][b] = (_cur[k][b] as PackedFloat32Array).duplicate()  # (last tick's, for the physics interpolation)
		var gone := false
		for i in _by_kind.get(k, PackedInt32Array()):
			var want := 0
			if _unseen[i] == 1 or _stale[i] == 1 or swings.on.has(i):
				want = -1
			else:
				var d2 := nav.a_pos[i].distance_squared_to(eye)
				want = 1 if d2 > (MID_R * MID_R if _band[i] != 1 else MID_BACK * MID_BACK) else 0
				if alive[i] == 0 and d2 > LIE_R * LIE_R:
					want = want if _t - _dead_t[i] < LIE_S else -1
			if alive[i] == 0 and want == -1 and _t - _dead_t[i] > LIE_S:
				_drawn_in[i] = 0  # (a body nobody can see: gone for good)
				gone = true
			if want != _band[i]:
				_set_band(i, k, want)
			if want >= 0 and _lain[i] < 2 and not (_wk[i] == 0 and alive[i] != 0 and _lp[i] >= -50.0 and nav.a_mode[i] != TunnelNav.M_LEAP
					and nav.a_pos[i] == _wp[i] and nav.a_fwd[i] == _wf[i] and nav.a_up[i] == _wu[i]):
				_write_one(i, k, _cur[k][want])
				if nav.a_mode[i] == TunnelNav.M_DEAD and nav.a_cool[i] <= 0.0:
					_lain[i] += 1
		if gone:
			var keep := PackedInt32Array()
			for i in _by_kind[k]:
				if _drawn_in[i] != 0:
					keep.append(i)
			_by_kind[k] = keep
		for b in BANDS:
			var mm: MultiMesh = _mm[k][b]
			var cnt: int = _in_band[k][b].size()
			if mm.visible_instance_count != cnt:
				mm.visible_instance_count = cnt
			if cnt == 0 and not first:
				continue
			if first or RenderThread.separate:  # (Godot 4.7 can't interpolate a MultiMesh with a separate render thread: the update would be dropped, BETA invisible. See RenderThread)
				mm.buffer = _cur[k][b]
			else:
				mm.set_buffer_interpolated(_cur[k][b], _prev[k][b])


## Creature i into band b of its kind (-1: not drawn): out of the one it was in, the last one there into its place.
func _set_band(i: int, k: String, b: int) -> void:
	var was := _band[i]
	var old := PackedFloat32Array()
	if was >= 0:
		var l: PackedInt32Array = _in_band[k][was]
		var o := slot[i] * 16
		old = (_prev[k][was] as PackedFloat32Array).slice(o, o + 16)
		var last := l[l.size() - 1]
		if last != i:
			var lo := slot[last] * 16
			for buf: PackedFloat32Array in [_cur[k][was], _prev[k][was]]:
				for q in 16:
					buf[o + q] = buf[lo + q]
			slot[last] = slot[i]
			l[slot[i]] = last
		l.resize(l.size() - 1)
		_in_band[k][was] = l
	_band[i] = b
	slot[i] = -1
	_lain[i] = 0
	if b < 0:
		return
	var l2: PackedInt32Array = _in_band[k][b]
	slot[i] = l2.size()
	l2.append(i)
	_in_band[k][b] = l2
	var cur: PackedFloat32Array = _cur[k][b]
	_write_one(i, k, cur)
	# (where it was last tick, so it isn't eased in from whoever had the place before)
	var prev: PackedFloat32Array = _prev[k][b]
	var at := slot[i] * 16
	for q in 16:
		prev[at + q] = old[q] if old.size() == 16 else cur[at + q]


func _write_one(i: int, k: String, buf: PackedFloat32Array) -> void:
	# (what stood still since its last write, or wasn't stepped this tick, is there already: _write_draw)
	_wp[i] = nav.a_pos[i]
	_wf[i] = nav.a_fwd[i]
	_wu[i] = nav.a_up[i]
	_wk[i] = 1 if alive[i] == 0 or k == "destroyer" or k == "laser" or nav.a_mode[i] == TunnelNav.M_LEAP or _lp[i] < -50.0 else 0
	if true:
		var o := slot[i] * 16
		var up := nav.a_up[i]
		var fwd := nav.a_fwd[i]
		var bz := -fwd
		var bx := up.cross(bz)
		if bx.length_squared() < 1e-6:
			bx = up.cross(Vector3.FORWARD)
		bx = bx.normalized()
		bz = bx.cross(up).normalized()
		var p := nav.a_pos[i]
		# (the 12 floats are the rows of the 3x4 transform: basis columns x, y (up), z (back))
		buf[o] = bx.x
		buf[o + 1] = up.x
		buf[o + 2] = bz.x
		buf[o + 3] = p.x
		buf[o + 4] = bx.y
		buf[o + 5] = up.y
		buf[o + 6] = bz.y
		buf[o + 7] = p.y
		buf[o + 8] = bx.z
		buf[o + 9] = up.z
		buf[o + 10] = bz.z
		buf[o + 11] = p.z
		if alive[i] == 0:
			# dying, then lying: the shader's death on the live mesh (Swarm._corpse's data: 1 + pose, its seed, 1 + beta_t)
			buf[o + 12] = 1.0
			buf[o + 13] = fposmod(ph[i] * 0.37, 1.0)
			buf[o + 14] = 1.0 + dead_bt[i]
		else:
			buf[o + 12] = 0.0
			buf[o + 13] = 0.0
			buf[o + 14] = 0.0
			if k == "tank" and _vox:
				if nav.a_mode[i] == TunnelNav.M_LEAP:
					buf[o + 14] = -1.0 - clampf(nav.a_air[i] / 0.6, 0.01, 1.0)  # (the surface one's pounce in the air)
				elif _lp[i] < -50.0:
					buf[o + 14] = 1.0 + _wbt[i]  # (its crouch before it)
			if k == "laser":
				var lr := laser_rec(i)
				if lr.has("lfs"):
					buf[o + 12] = -(1.0 + float(lr["lfs"]))  # (as Swarm._laser_write's)
				elif lr.has("lre"):
					buf[o + 12] = -(2000.0 + float(lr["lre"]))
				buf[o + 14] = -snappedf(nav.a_spd[i], 0.5) if nav.held[i] == 0 and nav.a_mode[i] != TunnelNav.M_HOLD else 0.0
			if k == "destroyer":
				buf[o + 12] = -1.0 - float(Swarm.D_MX_A0 + 128 * Swarm.D_MX_T0)
				buf[o + 14] = _d_gait(i, nav.a_spd[i] if nav.held[i] == 0 else 0.0)
			if k == "grappler":
				buf[o + 12] = 0.1 * float(claws.lost(i))
				buf[o + 13] = claws.y_of(i)
		buf[o + 15] = ph[i]


## The Destroyer-class's stride (Swarm._d_gait: its speed in whole m/s x 8 + a phase kept continuous as the speed steps).
func _d_gait(i: int, v: float) -> float:
	var q := int(roundf(v))
	if q != gq[i]:
		var t := fmod(Time.get_ticks_usec() / 1000000.0, 3600.0)
		var off := goff[i]
		if gq[i] > 0:
			off += t * Swarm._stride_rate(float(gq[i]))
		if q > 0:
			off -= t * Swarm._stride_rate(float(q))
		goff[i] = fposmod(off, TAU)
		gq[i] = q
	return float(q) * 8.0 + goff[i] if q > 0 else -1.0


# --- tests ----------------------------------------------------------------------------------------------------------

## --tunnel-aim: the player's machine turned onto the nearest living BETA it can see (no rock between), as the debug
## scenes' "aim" trigger does for the surface swarm: with LMB held (--realkeys), the guns' rounds into them.
func _aim_tick() -> void:
	var p = Game.player
	if p == null:
		return
	var eye: Vector3 = p.pos + Vector3(0, lerpf(15.0, 6.5, p.stance), 0)
	var best := -1
	var bd := 260.0 * 260.0
	for i in n:
		if alive[i] == 0 or released[i] == 0 or nav.a_mode[i] == TunnelNav.M_OFF:
			continue
		var d := _centre(i).distance_squared_to(eye)
		if d < bd and d > 100.0 and not space.ray(eye, _centre(i)).is_finite():
			bd = d
			best = i
	if best < 0:
		return
	var to := _centre(best) - eye
	p.yaw = atan2(-to.x, -to.z)
	p.yaw_target = p.yaw
	p.aim_pitch = atan2(to.y, Vector2(to.x, to.z).length())


## --tunnel-swarm-check[=s]: twice a second every BETA in: its body in the open (never in the rock), one standing on a
## floor on that floor (never a level off), a Destroyer-class never in a cramped bore; at the end, how many got to
## their prey. TUNNEL SWARM CHECK PASS / FAIL.
func _check(dt: float) -> void:
	_chk_t -= dt
	if _chk_t <= 0.0:
		_chk_t = 0.5
		for i in n:
			var md := nav.a_mode[i]
			if alive[i] == 0 or released[i] == 0 or md == TunnelNav.M_OFF or md == TunnelNav.M_FALL or md == TunnelNav.M_DEAD \
					or md == TunnelNav.M_LEAP or nav.a_em[i] > 0.0:  # (in the air, or still in its burrow: no floor to be on)
				continue
			_chk["samples"] = int(_chk["samples"]) + 1
			var p := nav.a_pos[i]
			var c := p + nav.a_up[i] * minf(float(Swarm.KINDS[kind[i]]["h"]) * 0.5, 6.0)
			if not space.is_free(c):
				_chk["out"] = int(_chk["out"]) + 1
				_chk_note("%s %d in the rock at %s (mode %d, edge %d)" % [kind[i], i, c.round(), md, nav.a_e[i]])
			if nav.a_up[i].y > 0.95 and not space.floor_near(p, LEVEL_TOL):
				var fl: float = space.floor_at(p + Vector3(0, 2.0, 0))
				if true:
					_chk["level"] = int(_chk["level"]) + 1
					_chk_note("%s %d %.1f m off its floor at %s (mode %d, edge %d)" % [kind[i], i, p.y - fl, p.round(), md, nav.a_e[i]])
			if kind[i] == "destroyer":
				var bad := false
				if md == TunnelNav.M_EDGE:
					bad = nav.ermin[nav.a_e[i]] < TunnelNav.NEED_R[1]
				bad = bad or space.bore_r_at(p + Vector3(0, 8, 0)) < TunnelNav.NEED_R[1]
				if bad:
					_chk["heavy"] = int(_chk["heavy"]) + 1
					_chk_note("destroyer %d in a cramped bore at %s" % [i, p.round()])
	if _t >= _check_end:
		_check_end = -1.0
		var small := 0
		var small_got := 0
		var heavy := 0
		var heavy_ok := 0
		var late := 0
		var shot := 0
		var walking := 0
		for i in n:
			if released[i] == 0:
				continue
			if _t - _rel_t[i] < CHECK_GRACE and arrived[i] == 0:
				late += 1  # (came in too near the end to get there: not judged)
				continue
			if kind[i] != "destroyer" and alive[i] == 0 and arrived[i] == 0:
				shot += 1  # (killed on its way: the wing's work, not the graph's; judged are the ones left)
				continue
			if kind[i] != "destroyer" and arrived[i] == 0 and nav.a_mode[i] == TunnelNav.M_EDGE and nav.a_sleep[i] == 0 and nav.a_spd[i] >= 0.8 * nav.a_vmax[i]:
				walking += 1  # (still on its way at full pace: a Tank-class crossing the core's floor; slow, not lost)
				continue
			if kind[i] == "destroyer":
				heavy += 1
				if arrived[i] != 0 or nav.a_mode[i] == TunnelNav.M_HOLD or alive[i] == 0:
					heavy_ok += 1
			else:
				small += 1
				if arrived[i] != 0:
					small_got += 1
				else:
					var mk := "m%d" % nav.a_mode[i]
					_chk_miss[mk] = int(_chk_miss.get(mk, 0)) + 1
					_chk_miss["far"] = maxf(float(_chk_miss.get("far", 0.0)), nav.a_pos[i].distance_to(Game.player.pos) if Game.player != null else 0.0)
		var share := float(small_got) / maxf(1.0, float(small))
		var ok: bool = int(_chk["out"]) == 0 and int(_chk["level"]) == 0 and int(_chk["heavy"]) == 0 and share >= 0.6 and heavy_ok == heavy and small > 0
		LogBatch.out("TUNNEL SWARM CHECK: %d came in too late to judge, %d small ones shot on the way, %d still walking at full pace, %d let go of a pocket they were stuck in; the stalled by mode %s" % [late, shot, walking, nav.unstuck, str(_chk_miss)])
		LogBatch.out("TUNNEL SWARM CHECK %s: %d BETA in, %d of %d small ones got to their prey (%.0f%%; %d biting it), heavies there or held %d of %d; %d samples: in the rock %d, off their floor %d, heavies in cramped bores %d %s" % [
			"PASS" if ok else "FAIL", small + heavy, small_got, small, share * 100.0, reached.count(1), heavy_ok, heavy, int(_chk["samples"]),
			int(_chk["out"]), int(_chk["level"]), int(_chk["heavy"]), _chk["worst"]])


func _chk_note(s: String) -> void:
	if (_chk["worst"] as Array).size() < 25:
		(_chk["worst"] as Array).append(s)
