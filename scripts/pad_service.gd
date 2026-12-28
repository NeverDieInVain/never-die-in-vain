class_name PadService
extends Node3D
## THE START'S GROUND CREW: the flight being fuelled and armed where it starts, so the world
## matches the radio ("Hoses off, you're full!", "Fuelled and loaded!", "Topped up?"). Built by
## main.gd when the mission has a "pad_service" block (a sortie start pack's "service", merged by
## SortieGen.compile; a story mission's own):
##
##   {"kind": "pad"    a bowser hosed to each TSF's hip port, an ammunition truck by every other
##                     one, ground crew (the hose man, the pump man, a marshaller)
##            "none"   nothing round the flight (only "waiting", below)
##            "farp" | "post"   a RELOADING FRAME round each TSF (resupply.gd's gantry: the arms
##                     swung in with magazines on the cradles, the propellant boom down on its back),
##                     a bowser feeding the frame along a hose on the ground, an ammunition truck,
##                     the crew chief out in front
##    "waiting": [x, z] | "role:..."   (optional) a row of bowsers and an ammunition truck parked,
##                     waiting, at another place (THE CAPTAIN'S WING's patrol start: the FARP the
##                     flight goes home to, "The fuel trucks are full and waiting")}
##
## When this machine's intro ends (Embark busy -> idle; LEAVE_AFTER s into the mission with no
## intro), the hoses come off, the frames' arms swing out and the boom goes up, the crew climb
## aboard and the trucks pull away and park off to the side (they stay, parked). Then nothing runs
## per frame (processing off).
##
## Cosmetic and local: every machine builds it from the flight's start spots (the same data
## everywhere: Story.start_of / the story's parks), and plays it out on its own intro. Not Allies
## units: no ids, nothing on the network, the BETA ignore it. One MultiMesh per mesh kind for the
## whole scene (nine draw calls at most), the allied vehicles' textured shader, no shadows.
##
## Tests: PADSERVICE log lines (built: what, for how many TSFs; leaving; parked).

const AllyMeshes := preload("res://scripts/ally_meshes.gd")
const RsMeshes := preload("res://scripts/resupply_meshes.gd")

const LEAVE_AFTER := 1.5  # s into the mission: the trucks go (no intro playing)
const NEAR := 500.0  # m: a TSF this close to the player's start is serviced too
const CROWD := 32.0  # m: a TSF parked closer than this to one already served gets crew only
const HOSE_SEGS := 6
const HOSE_OFF := 0.7  # s: the hoses coming off
const ARMS_OUT := 1.6  # s: the frame's arms swinging out
const BOOM_UP := 1.5
const CREW_RUN := 1.3  # s: the crew to their trucks
const CREW_ON := false  # (no ground crew on the pads for now: the Developer 2026-11-20, "remove them for now from boarding sequence"; true: the v2 crewmen, _build_mms)
const DRIVE_AT := 1.5  # s: the trucks move off
const DRIVE_TOP := 7.0  # m/s
const DRIVE_DIST := 38.0  # m: then they park
const DONE_AT := 14.0  # s after the start of leaving: all parked, processing off

var m  # main.gd
var kind := "pad"
var state := "serving"  # serving | leaving | parked
var _t := 0.0
var _mm := {}  # mesh kind -> MultiMesh
var _counts := {}  # mesh kind -> instances used
var trucks: Array = []  # {mm: "bowser"|"ammo", i, pos, yaw, steer, v, d}
var crew: Array = []  # {i, from: Vector3, to_truck: int, yaw}
var hoses: Array = []  # {a: Vector3, b: Vector3, sag, base: int (first instance), truck: int}
var frames: Array = []  # {xf: Transform3D, arms: [i, i], mags: [i, i], boom: i, nozzle: i}
var _hidden := Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0, -5000, 0))
var _sound_at := Vector3.INF
var _hold_until := _arg_f("--ps-hold=")  # tests: keep serving until this many s in (a capture of the hoses on)
var _frame_me :="--ps-frame-me" in OS.get_cmdline_user_args()  # tests: a frame round your own TSF on a pad start too
var _ref := Vector3.INF  # where the TSF stood once settled (SETTLE s in): the "it moved" fallback measures from here
var _air_t := 0.0  # s off the ground since settling
const SETTLE := 1.0  # s: spawn placement, the first ground contact and a co-op client's first state are past
const MOVED_R := 25.0  # m walked from the settled spot
const AIR_S := 1.0  # s off the ground (a real take-off, not a spawn frame)


static func _arg_f(key: String) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key):
			return float(a.substr(key.length()))
	return 0.0


func setup(main_node, cfg: Dictionary) -> void:
	m = main_node
	name = "PadService"
	kind = String(cfg.get("kind", "pad"))
	var p: PilotMech = m.player
	var spots: Array = [[p.pos, p.yaw]]
	for w in Game.wing:
		var wp: Vector3 = w.pos
		if Vector2(wp.x - p.pos.x, wp.z - p.pos.z).length() <= NEAR:
			spots.append([wp, p.yaw])  # (the flight's all parked facing the start heading)
	# Count the pieces first (MultiMeshes are sized once).
	var want := {"bowser": 0, "ammo": 0, "crew": 0, "hose": 0, "frame": 0, "arm": 0, "mag": 0, "boom": 0, "nozzle": 0, "footing": 0}
	var plan: Array = []
	for i in (spots.size() if kind != "none" else 0):
		var at: Vector3 = spots[i][0]
		var yaw: float = spots[i][1]
		var b := Basis(Vector3.UP, yaw)
		var o := Vector3(at.x, Terrain.height(at.x, at.z), at.z)
		var xf := Transform3D(b, o)
		var e := {"xf": xf, "ammo": kind != "pad" or i % 2 == 0, "crowded": false}
		for q in plan:
			if Vector2(o.x - q["xf"].origin.x, o.z - q["xf"].origin.z).length() < CROWD:
				e["crowded"] = true  # (parked tight beside another: no room for trucks or a frame, two crew only)
		plan.append(e)
		if e["crowded"]:
			want["crew"] += 2
			continue
		want["bowser"] += 1
		want["hose"] += HOSE_SEGS
		want["crew"] += 3 if kind == "pad" else 2
		if e["ammo"]:
			want["ammo"] += 1
			want["crew"] += 1
		if kind != "pad" or (i == 0 and _frame_me):
			want["frame"] += 1
			want["arm"] += 2
			want["mag"] += 2
			want["boom"] += 1
			want["nozzle"] += 1
			want["footing"] += FOOTS.size()
	if not CREW_ON:
		want["crew"] = 0
	var wait_at = cfg.get("waiting", null)
	if wait_at is Array and wait_at.size() >= 2:
		want["bowser"] += 3
		want["ammo"] += 1
	_build_mms(want)
	for e in plan:
		if e["crowded"]:
			var xf: Transform3D = e["xf"]
			_man(xf, Vector3(3.0, 0, 2.0), xf.origin, -1)
			_man(xf, Vector3(-3.0, 0, -6.0), xf.origin, -1)
		else:
			_service(e["xf"], bool(e["ammo"]))
	if wait_at is Array and wait_at.size() >= 2:
		_waiting(Vector2(float(wait_at[0]), float(wait_at[1])))
	for k in _mm:
		(_mm[k] as MultiMesh).reset_instances_physics_interpolation()
	_sound_at = p.pos
	if kind == "none":
		state = "parked"
		set_physics_process(false)
	LogBatch.out("PADSERVICE built: %s for %d TSF (%d bowsers, %d ammo trucks, %d crew, %d frames)%s" % [kind, spots.size(), _counts.get("bowser", 0), _counts.get("ammo", 0), _counts.get("crew", 0), _counts.get("frame", 0),
		(" + a waiting row at %s" % str(wait_at)) if wait_at is Array else ""])
	var where := ""
	for e in plan:
		var d: Vector3 = Basis(Vector3.UP, p.yaw).inverse() * (e["xf"].origin - p.pos)
		where += "(%+.0f, %+.0f)%s " % [d.x, d.z, " crew only" if e["crowded"] else ""]
	LogBatch.out("PADSERVICE spots (m right / back of you): %s" % where)


# --- building ---

func _build_mms(want: Dictionary) -> void:
	var veh := ShaderMaterial.new()
	veh.shader = load("res://shaders/ally_vehicle.gdshader")
	veh.set_shader_parameter("detail_tex", PropDetail.tex("metal"))
	veh.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
	veh.set_shader_parameter("atlas_tex", AllyMeshes.atlas())  # (the bowser's and the ammo truck's decals)
	var steel := veh.duplicate() as ShaderMaterial  # (the frame: less road dust)
	steel.set_shader_parameter("dust", 0.4)
	var cloth := veh.duplicate() as ShaderMaterial
	cloth.set_shader_parameter("detail_tex", PropDetail.tex("rough"))
	cloth.set_shader_parameter("mean", PropDetail.MEAN["rough"])
	cloth.set_shader_parameter("tile", 0.35)
	cloth.set_shader_parameter("dust", 0.0)
	cloth.set_shader_parameter("detail_far", 120.0)
	# (the crew: the vehicle crews' v2 crewman, Blender's, infantry v2's look and cloth, as on the tanks; the old hand-built
	# figure was the blocky one on LASERJAGD's pad, the Developer 2026-11-20: "make sure no old army guys are visible")
	var crew_mesh: Mesh = AllyMeshes.figure(2)
	var crew2 := AllyMeshes.crew_v2()
	if not crew2.is_empty():
		crew_mesh = crew2[0]
		cloth.set_shader_parameter("cloth", true)
		cloth.set_shader_parameter("cloth_tex", load(AllyMeshes.crew_tex()))
	var hose_st := AllyMeshes._begin()
	AllyMeshes._box(hose_st, Vector3.ZERO, Vector3(0.2, 0.2, 1.0), Color(0.07, 0.07, 0.065))
	var meshes := {"bowser": [AllyMeshes.build("supply_fuel")["hull"], veh], "ammo": [AllyMeshes.build("supply_ammo")["hull"], veh],
		"crew": [crew_mesh, cloth], "hose": [hose_st.commit(), veh]}
	if int(want.get("frame", 0)) > 0:
		meshes["frame"] = [RsMeshes.frame_base(1), steel]
		meshes["arm"] = [RsMeshes.frame_arm(), steel]
		meshes["mag"] = [RsMeshes.frame_mag(), steel]
		meshes["boom"] = [RsMeshes.frame_boom(), steel]
		meshes["nozzle"] = [RsMeshes.frame_nozzle(), steel]
		var foot_st := AllyMeshes._begin()
		AllyMeshes._box(foot_st, Vector3.ZERO, Vector3.ONE, Color(0.4, 0.4, 0.38))  # (a unit block: scaled per foot)
		meshes["footing"] = [foot_st.commit(), veh]
	for k in meshes:
		var n := int(want.get(k, 0))
		if n <= 0:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[k][0]
		mm.physics_interpolation_quality = MultiMesh.INTERP_QUALITY_FAST
		mm.instance_count = n
		for i in n:
			mm.set_instance_transform(i, _hidden)
			mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
		var node := MultiMeshInstance3D.new()
		node.name = "PS_" + k
		node.multimesh = mm
		node.material_override = meshes[k][1]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 3500.0
		add_child(node)
		_mm[k] = mm
		_counts[k] = 0


func _put(k: String, xf: Transform3D) -> int:
	var i: int = _counts[k]
	_counts[k] = i + 1
	(_mm[k] as MultiMesh).set_instance_transform(i, xf)
	return i


## A local point (the TSF's frame, -Z forward) on the ground.
func _ground(xf: Transform3D, local: Vector3) -> Vector3:
	var w := xf * local
	return Vector3(w.x, Terrain.height(w.x, w.z) + local.y, w.z)


func _truck(k: String, xf: Transform3D, local: Vector3, yaw_off: float, steer: float) -> int:
	var at := _ground(xf, Vector3(local.x, 0.0, local.z))
	var yaw := xf.basis.get_euler().y + yaw_off
	var i := _put(k, Transform3D(Basis(Vector3.UP, yaw), at))
	trucks.append({"mm": k, "i": i, "pos": at, "yaw": yaw, "steer": steer, "v": 0.0, "d": 0.0, "moving": true})
	return trucks.size() - 1


func _man(xf: Transform3D, local: Vector3, face: Vector3, truck: int) -> void:
	if not CREW_ON:
		return
	var at := _ground(xf, local)
	var f := face - at
	var yaw := atan2(-f.x, -f.z)
	var i := _put("crew", Transform3D(Basis(Vector3.UP, yaw), at))
	crew.append({"i": i, "from": at, "yaw": yaw, "truck": truck})


func _hose(a: Vector3, b: Vector3, sag: float, truck: int) -> void:
	var h := {"a": a, "b": b, "sag": sag, "base": _counts["hose"], "truck": truck}
	for _s in HOSE_SEGS:
		_put("hose", _hidden)
	hoses.append(h)
	_hose_draw(h, 1.0)


## A hose from a to b (k: 1 connected .. 0 reeled back to a), sagging `sag` m at its middle (never
## under the ground).
func _hose_draw(h: Dictionary, k: float) -> void:
	var mm: MultiMesh = _mm["hose"]
	var a: Vector3 = h["a"]
	var b: Vector3 = a.lerp(h["b"], k)
	var pts := PackedVector3Array()
	for s in HOSE_SEGS + 1:
		var u := float(s) / HOSE_SEGS
		var q := a.lerp(b, u) - Vector3(0, float(h["sag"]) * 4.0 * u * (1.0 - u) * k, 0)
		q.y = maxf(q.y, Terrain.height(q.x, q.z) + 0.12)
		pts.append(q)
	for s in HOSE_SEGS:
		var d := pts[s + 1] - pts[s]
		var ln := d.length()
		if k <= 0.02 or ln < 0.01:
			mm.set_instance_transform(int(h["base"]) + s, _hidden)
			continue
		var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
		var bs := Basis.looking_at(d / ln, up).scaled_local(Vector3(1, 1, ln))
		mm.set_instance_transform(int(h["base"]) + s, Transform3D(bs, (pts[s] + pts[s + 1]) * 0.5))


## One TSF's service, round its spot `xf` (on the ground, facing the start heading).
func _service(xf: Transform3D, ammo: bool) -> void:
	if kind == "pad":
		# The bowser off the right foot, nose forward; its hose up to the hip port.
		var bw := _truck("bowser", xf, Vector3(11.0, 0, 4.0), 0.0, -0.35)
		var tb: Dictionary = trucks[bw]
		var pump := Transform3D(Basis(Vector3.UP, float(tb["yaw"])), tb["pos"]) * Vector3(0, 1.25, 3.7)
		_hose(pump, xf * Vector3(2.3, 7.2, 1.2), 2.6, bw)
		_man(xf, Vector3(3.4, 0, 2.6), xf * Vector3(1.0, 0, 1.0), bw)  # on the nozzle
		_man(xf, Vector3(12.2, 0, 8.6), pump, bw)  # at the pump
		_man(xf, Vector3(-1.5, 0, -15.0), xf.origin, bw)  # the marshaller, out in front
		if ammo:
			var am := _truck("ammo", xf, Vector3(-11.5, 0, 6.5), PI * 0.5, 0.25)  # (its rear doors to the TSF)
			_man(xf, Vector3(-7.4, 0, 6.0), xf * Vector3(-2.0, 0, 3.0), am)
		if _frame_me and frames.is_empty():
			_frame(xf)  # (tests: --ps-frame-me, the pad's bowser hose and a frame in one capture)
		return
	_frame(xf)
	# The bowser behind the frame's right column, feeding it along the ground; the ammunition truck
	# off the left.
	_farp_trucks(xf, ammo)


## A reloading frame round the TSF at `xf` (bay centre on the stand mark): the arms swung in with
## magazines on the cradles, the propellant boom down on its back.
func _frame(xf: Transform3D) -> void:
	var f := {"xf": xf, "arms": [], "mags": [], "boom": -1, "nozzle": -1}
	_put("frame", xf)
	for side in [-1.0, 1.0]:
		var pv := xf * Transform3D(Basis(), Vector3(side * RsMeshes.BAY_W * 0.5, RsMeshes.ARM_H, RsMeshes.BEAM_Z))
		f["arms"].append(_put("arm", pv * _arm_local(side, 1.0)))
		f["mags"].append(_put("mag", pv * Transform3D(Basis(), Vector3(-side * RsMeshes.ARM_L, -1.2, 0))))
	f["boom"] = _put("boom", xf * Transform3D(Basis().scaled(Vector3(1, 9.0, 1)), _boom_at()))
	f["nozzle"] = _put("nozzle", xf * Transform3D(Basis(), _boom_at() - Vector3(0, 9.0, 0)))
	_footings(xf)
	frames.append(f)


## The frame's feet (its two columns, its two rear outriggers), frame-local XZ.
const FOOTS := [Vector2(-RsMeshes.BAY_W * 0.5, RsMeshes.BEAM_Z), Vector2(RsMeshes.BAY_W * 0.5, RsMeshes.BEAM_Z),
	Vector2(-RsMeshes.BAY_W * 0.5, RsMeshes.BEAM_Z + 9.0), Vector2(RsMeshes.BAY_W * 0.5, RsMeshes.BEAM_Z + 9.0)]
const FOOT_W := 2.6  # m: a footing's side (the columns are 1.8 m lattices)
const FOOT_UP := 0.5  # m: its top over the ground (or the frame's base, whichever is higher)


## A concrete footing under each foot (the Developer 2026-10-19: "tsf fueling platform clipping into
## the ground"): the frame stands level at the TSF's spot, so on a slope its uphill feet went into the
## hillside and its downhill feet hung in the air. Each footing runs from under the lower of the
## ground and the frame's base to FOOT_UP over the higher: the downhill feet stand on it, the uphill
## ones come up out of it.
func _footings(xf: Transform3D) -> void:
	var by := xf.origin.y
	var yaw := xf.basis.get_euler().y
	for q in FOOTS:
		var w := xf * Vector3(q.x, 0.0, q.y)
		var g := Terrain.height(w.x, w.z)
		var lo := minf(g, by) - 0.6
		var hi := maxf(g, by) + FOOT_UP
		_put("footing", Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(FOOT_W, hi - lo, FOOT_W)), Vector3(w.x, (lo + hi) * 0.5, w.z)))


func _farp_trucks(xf: Transform3D, ammo: bool) -> void:
	var bw := _truck("bowser", xf, Vector3(15.0, 0, 11.0), 0.0, -0.3)
	var tb: Dictionary = trucks[bw]
	var pump := Transform3D(Basis(Vector3.UP, float(tb["yaw"])), tb["pos"]) * Vector3(0, 1.25, 3.7)
	_hose(pump, _ground(xf, Vector3(RsMeshes.BAY_W * 0.5 + 0.6, 0.5, RsMeshes.BEAM_Z)), 0.6, bw)
	_man(xf, Vector3(15.8, 0, 15.6), pump, bw)
	_man(xf, Vector3(4.5, 0, -12.0), xf * Vector3(0, 0, 0), bw)  # the crew chief, out in front
	if ammo:
		var am := _truck("ammo", xf, Vector3(-16.0, 0, 9.0), PI * 0.5, 0.25)
		_man(xf, Vector3(-11.8, 0, 8.6), xf * Vector3(-RsMeshes.BAY_W * 0.5, 0, RsMeshes.BEAM_Z), am)


## A row parked and waiting (no crew out, nothing hosed): three bowsers and an ammunition truck.
func _waiting(at: Vector2) -> void:
	var o := Vector3(at.x, Terrain.height(at.x, at.y), at.y)
	var xf := Transform3D(Basis(Vector3.UP, 0.4), o + Vector3(-98.0, 0, 12.0))  # (off to the side: clear of a built FARP's pads, bladders and huts)
	for k in 4:
		var i := _put("ammo" if k == 3 else "bowser", Transform3D(xf.basis, _ground(xf, Vector3(k * 7.0, 0, 0))))
		trucks.append({"mm": "ammo" if k == 3 else "bowser", "i": i, "pos": Vector3.ZERO, "yaw": 0.0, "steer": 0.0, "v": 0.0, "d": 0.0, "moving": false})


## The frame arm's own transform under its pivot (sw: 1 swung in at the TSF .. 0 folded back).
func _arm_local(side: float, sw: float) -> Transform3D:
	var b := Basis(Vector3.UP, lerpf(side * PI * 0.5, 0.0, sw))
	if side > 0.0:
		b = b * Basis(Vector3.UP, PI)  # (the right column's arm reaches -X)
	return Transform3D(b, Vector3.ZERO)


func _boom_at() -> Vector3:
	return Vector3(0, RsMeshes.COL_H - 0.7, RsMeshes.BEAM_Z - 1.4)


# --- leaving ---

func _physics_process(dt: float) -> void:
	if m == null or m.player == null:
		return
	match state:
		"serving":
			var intro: bool = m.embark != null and m.embark.busy()
			# The fallback (the pilot's already going: the trucks clear off): only once settled, and
			# only on a real move (walked MOVED_R m, or off the ground AIR_S s), never spawn placement.
			var moved := false
			if m.mission_t >= SETTLE:
				if _ref == Vector3.INF:
					_ref = m.player.pos
				_air_t = 0.0 if m.player.grounded else _air_t + dt
				moved = _air_t >= AIR_S or Vector2(m.player.pos.x - _ref.x, m.player.pos.z - _ref.z).length() > MOVED_R
			var done: bool = not intro and m.mission_t >= maxf(LEAVE_AFTER, _hold_until)
			if done or moved:
				state = "leaving"
				_t = 0.0
				LogBatch.out("PADSERVICE leaving at %.1f s (%s)" % [m.mission_t, "intro done" if done else "the TSF moved"])
				if Game.sfx != null and not frames.is_empty():
					Game.sfx.play("pintle_servo", -12.0, 0.05, 0.0, 0.6)
		"leaving":
			_t += dt
			_leave_tick(dt)
			if _t >= DONE_AT:
				state = "parked"
				set_physics_process(false)  # (nothing per frame from here: the trucks stay parked)
				LogBatch.out("PADSERVICE parked at %.1f s" % m.mission_t)


func _leave_tick(dt: float) -> void:
	# The hoses come off.
	if _t <= HOSE_OFF + dt:
		var k := 1.0 - clampf(_t / HOSE_OFF, 0.0, 1.0)
		for h in hoses:
			_hose_draw(h, k)
	# The frames: magazines onto the hips (gone), the arms swing out, the boom goes up.
	if _t <= maxf(ARMS_OUT, BOOM_UP) + dt and not frames.is_empty():
		var sw := 1.0 - smoothstep(0.0, ARMS_OUT, _t)
		var bk := lerpf(9.0, 1.0, smoothstep(0.0, BOOM_UP, _t))
		for f in frames:
			var xf: Transform3D = f["xf"]
			for s in 2:
				var side := -1.0 if s == 0 else 1.0
				var pv := xf * Transform3D(Basis(), Vector3(side * RsMeshes.BAY_W * 0.5, RsMeshes.ARM_H, RsMeshes.BEAM_Z))
				(_mm["arm"] as MultiMesh).set_instance_transform(f["arms"][s], pv * _arm_local(side, sw))
				if _t >= 0.15:
					(_mm["mag"] as MultiMesh).set_instance_transform(f["mags"][s], _hidden)
			(_mm["boom"] as MultiMesh).set_instance_transform(f["boom"], xf * Transform3D(Basis().scaled(Vector3(1, bk, 1)), _boom_at()))
			(_mm["nozzle"] as MultiMesh).set_instance_transform(f["nozzle"], xf * Transform3D(Basis(), _boom_at() - Vector3(0, bk, 0)))
	# The crew to their trucks' cabs, then aboard.
	if _t <= CREW_RUN + dt and not crew.is_empty():
		var mmc: MultiMesh = _mm["crew"]
		var k := clampf(_t / CREW_RUN, 0.0, 1.0)
		for c in crew:
			var from: Vector3 = c["from"]
			var door := from + Basis(Vector3.UP, float(c["yaw"])) * Vector3(0, 0, 14.0)  # (no truck: they back off and clear the pad)
			if int(c["truck"]) >= 0:
				var tr: Dictionary = trucks[int(c["truck"])]
				door = Transform3D(Basis(Vector3.UP, float(tr["yaw"])), tr["pos"]) * Vector3(-1.7, 0, -2.4)
			var at := from.lerp(door, k)
			at.y = Terrain.height(at.x, at.z) + absf(sin(k * 18.0)) * 0.06
			var d := door - from
			var yaw := atan2(-d.x, -d.z) if d.length() > 0.5 else float(c["yaw"])
			mmc.set_instance_transform(int(c["i"]), _hidden if k >= 1.0 else Transform3D(Basis(Vector3.UP, yaw), at))
	# The trucks pull away and park off to the side.
	if _t >= DRIVE_AT:
		for tr in trucks:
			if not bool(tr["moving"]):
				continue
			var v := minf(float(tr["v"]) + 2.2 * dt, DRIVE_TOP)
			var left := DRIVE_DIST - float(tr["d"])
			v = minf(v, maxf(left * 0.6, 0.0))  # (braking into the parking spot)
			tr["v"] = v
			tr["yaw"] = float(tr["yaw"]) + float(tr["steer"]) * dt * (v / DRIVE_TOP)
			var fwd := Basis(Vector3.UP, float(tr["yaw"])) * Vector3(0, 0, -1)
			var p: Vector3 = tr["pos"] + fwd * v * dt
			p.y = Terrain.height(p.x, p.z)
			tr["pos"] = p
			tr["d"] = float(tr["d"]) + v * dt
			if left <= 0.3:
				tr["moving"] = false
			(_mm[String(tr["mm"])] as MultiMesh).set_instance_transform(int(tr["i"]), Transform3D(Basis(Vector3.UP, float(tr["yaw"])), p))
