class_name Depot
extends Node3D
## FIREFLIES' Kamiyama depot (the story block's "depot", data/missions/story_01.json): the fuel,
## ammunition and supply depot the whole sector line runs on, out on open ground at the mouth of
## the Nishi-sawa, that Colonel Kuze diverts what's left of Hotaru Flight to hold. Untenable: a
## rookie wing, flat open fields, approaches from every side. It falls, and goes up with them.
##
## Built from the existing prop kits: base_meshes.gd (BM.prop: fuel tanks, containers, bowsers,
## sheds, barracks, walls, roads, signs, generators) and defence_meshes.gd (ammo stacks, the command
## post, crates, sandbags, masts, searchlights), all baked into one static mesh. The tank farm is
## its own mesh (and so is its wreck, hidden till it's needed). Its depot troops are infantry.gd
## figures: they stand to as the BETA close, fire, and die where they stand. Its guns and its ammo
## bunkers are the mission's "defences" positions (defences.gd: crews, fire, the BETA hunt them, an
## ammo bunker cooks off) and its trucks the mission's "allies" (allies.gd).
##
## The end ([t, "depot", what] story cues, Story._cue):
##   fight      the troops stand to (they fire on anything within 300 m)
##   rupture    the BETA are in the tank farm: the first tank bursts and burns (a fire that never
##              goes out), the farm hisses and groans
##   detonate   the chain: two more tanks, the ammunition, then the whole farm in one blast.
##              Everything within kill_r dies: every BETA (Swarm.blast_kill), the depot's troops and
##              guns, and the pilot, whatever they're in (Story.depot_blast: the scripted end). Out
##              to shock_r a TSF is thrown off its feet. The farm is a burning wreck from then on.
##   detonate_far  the same, the pilot already dead (the debrief's dead feed hears it)
##   cook <x> <z>  an ammo stack at that depot-frame spot goes up
## DATA: {"at": place, "face": deg (0 = north), "name": "KAMIYAMA DEPOT", "tanks": [[x, z, r, h]],
## "props": [{"type", "at": [x, z], "face", ...}] (hangar_base.gd's base props; "to" / "pts" too),
## "soldiers": [{"at": [x, z], "n", "r", "face", "pose": idle | aim | load | point | walk | mix}],
## "blast": {"kill_r", "shock_r", "beta_r", "chain": [s, ...]}, "fort": path (default
## data/depot_fort.json, "" none: the perimeter walls, trenches, wire, obstacles, see _fort_build)}.
## Every "at" is in the depot's own frame: x right, z back (toward "face" + 180), metres from "at".
## Cost: 5 static meshes (3 drawn at once: props + fort walls, the farm or its wreck, the fort's
## near detail or its far berms), the troops 1 MultiMesh (shader-posed), a 1 Hz troop tick, the
## fires a handful of FX instances a second (only within FIRE_R of the player).

const DM := preload("res://scripts/defence_meshes.gd")
const BM := preload("res://scripts/base_meshes.gd")
const MB := DM.MB
const DFx := preload("res://scripts/defence_fx.gd")
const Infantry := preload("res://scripts/infantry.gd")
const POSES := {"idle": Infantry.POSE_IDLE, "aim": Infantry.POSE_AIM, "load": Infantry.POSE_LOAD, "point": Infantry.POSE_POINT,
	"walk": Infantry.POSE_RUN, "kneel": Infantry.POSE_KNEEL_AIM}
const FIRE_R := 3500.0  # the fires smoke and burn only this close to the player
const CHARRED := Color(0.07, 0.065, 0.06)
const FORT_NEAR := 1400.0  # the fortifications' small stuff is drawn only this close (the far trench berms beyond)
const FORT_FILE := "res://data/depot_fort.json"

var s  # Story
var m  # main.gd
var data := {}
var at := Vector3.ZERO  # the depot's centre (the tank farm's), on the ground
var bas := Basis()
var tanks: Array = []  # [world pos, r, h, burning]
var ammo_at: Array = []  # world positions of the ammo stacks (the chain cooks them off)
var fx  # DFx: the depot's own fire and smoke
var detonated := false
var ruptured := false
var _farm: Node3D  # (the tank farm, whole; the base kit's merged meshes under a holder, or the old mesh)
var _wreck: Node3D
var _inf
var _troops: Array = []  # soldier index -> [world pos, rest pose]
var _troop_t := 0.0
var _stood_to := false
var _siege_due := -1.0  # the "siege" cue: mission t by which the Grapplers are on the line regardless (-1: not armed)
var _fires: Array = []  # [world pos, size]
var _fire_t := 0.0
var _chain: Array = []  # [due (mission s), what, arg]
var _groan_t := -1.0
var _log := true
var net: ArmyNet  # the depot troops' own net, faint under the radio as they're overrun (scripts/army_net.gd)
var fort := {}  # data/depot_fort.json (see _fort_build)
var _cam := PackedFloat32Array()  # --depotcam (tests)


func setup(story) -> void:
	s = story
	m = story.m
	data = story.data["depot"]
	at = story.pt(data.get("at", "depot"))
	bas = Basis(Vector3.UP, -deg_to_rad(float(data.get("face", 0.0))))
	var t0 := Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1712
	var b := MB.new()
	var pkb := BaseKit.Batch.new()  # (the base kit's props and T-walls: scripts/base_kit.gd)
	pkb.near_end = 2000.0
	for pr in data.get("props", []):
		_prop(b, pr, rng, pkb)
	var nb := MB.new()  # the fortifications' close detail (wire, bags, duckboards, obstacles)
	var far := MB.new()  # the trenches' berms from further out
	_fort_build(b, nb, far, pkb)
	pkb.build(self)
	if not b.v.is_empty():
		add_child(_mesh(b.commit(), 7000.0))
	if not nb.v.is_empty():
		add_child(_mesh(nb.commit(), FORT_NEAR))
	if not far.v.is_empty():
		var fm := _mesh(far.commit(), 7000.0)
		fm.visibility_range_begin = FORT_NEAR
		add_child(fm)
	var fb := MB.new()
	var wb := MB.new()
	# The base kit's farm and wreck (Blender models: the tanks, their bunds, the torn shells, the scorched ground);
	# the old builders still run into throwaway meshes for the collision boxes and the same random draws.
	var kit := BaseKit.has("fuel_tank") and BaseKit.has("fuel_tank_wreck")
	var fkb := BaseKit.Batch.new()
	var wkb := BaseKit.Batch.new()
	for t in data.get("tanks", []):
		var p := _w(t)
		var r := float(t[2])
		var h := float(t[3])
		var solids: Array = []
		if kit:
			BaseKit.prop(fkb, "fuel_tank", {"r": r, "h": h}, p, 0.0)
			wkb.add("fuel_tank_wreck", Transform3D(Basis().scaled(Vector3(r / 6.0, h / 10.0, r / 6.0)), p))
			wkb.add("bund_ring", Transform3D(Basis().scaled(Vector3((r + 4.0) / 10.0, 1.0, (r + 4.0) / 10.0)), p))
		BM.prop(MB.new() if kit else fb, "fuel_tank", {"r": r, "h": h}, p, 0.0, rng, solids)
		for box in solids:
			Game.props.solids.append(box)
		_wreck_tank(MB.new() if kit else wb, p, r, h, rng)
		tanks.append([p, r, h, false])
	# The scorched ground the blast leaves, under the wreck.
	if kit:
		wkb.add("scorch_mound", Transform3D(Basis(), at))
		_farm = Node3D.new()
		_wreck = Node3D.new()
		fkb.build(_farm)
		wkb.build(_wreck)
	else:
		wb.prism(at + Vector3(0, -0.3, 0), at + Vector3(0, 0.25, 0), 95.0, 80.0, 18, CHARRED.lightened(0.04), true)
		_farm = _mesh(fb.commit(), 7000.0)
		_wreck = _mesh(wb.commit(), 7000.0)
	add_child(_farm)
	_wreck.visible = false
	add_child(_wreck)
	fx = DFx.new()
	add_child(fx)
	_troops_build(rng)
	net = ArmyNet.new(story.radio)
	add_child(net)
	_log = m.shots_dir != "" or m.auto_name != ""
	LogBatch.out("DEPOT %s built in %.1f ms at %s: %d tanks, %d ammo stacks, %d troops; fort %d+%d+%d verts (%.1f ms)" % [String(data.get("name", "DEPOT")), (Time.get_ticks_usec() - t0) / 1000.0,
		at.round(), tanks.size(), ammo_at.size(), _troops.size(), _fort_v.x, _fort_v.y, _fort_v.z, _fort_ms])
	for x in OS.get_cmdline_user_args():
		if String(x).begins_with("--depotcam="):
			# --depotcam=x:z:h[:lx:lz] (tests): the main view from depot-frame (x, z), h m up, on (lx, lz).
			for v in String(x).substr(11).split(":"):
				_cam.append(float(v))
			process_priority = 1001
	set_process(_cam.size() >= 3)


func _ready() -> void:
	set_process(_cam.size() >= 3)


## --depotcam (tests): set after main.gd and Story place the sensor camera each frame.
func _process(_dt: float) -> void:
	if _cam.size() < 3 or m == null:
		return
	var e := _w([_cam[0], _cam[1]]) + Vector3(0, _cam[2], 0)
	var l := _w([_cam[3], _cam[4]] if _cam.size() >= 5 else [0.0, 0.0]) + Vector3(0, 4.0, 0)
	var cam: Camera3D = m.sensor_cam
	cam.global_position = e - Game.origin
	cam.look_at(l - Game.origin)


## Depot frame -> world: [x, z] (x right, z back), on the ground.
func _w(a) -> Vector3:
	var o := bas * Vector3(float(a[0]), 0, float(a[1]))
	var p := at + o
	p.y = Terrain.height(p.x, p.z)
	return p


func _mesh(mesh: Mesh, vis: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = DM.material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis
	return mi


## A base prop (hangar_base.gd's kinds) in the depot frame.
func _prop(b: MB, pr: Dictionary, rng: RandomNumberGenerator, kb: BaseKit.Batch = null) -> void:
	var ty := String(pr.get("type", ""))
	var p := _w(pr.get("at", [0.0, 0.0]))
	var yaw := -deg_to_rad(float(pr.get("face", 0.0))) + bas.get_euler().y
	var w := pr.duplicate()
	if pr.has("to"):
		var q := _w(pr["to"])
		w["to"] = [q.x, q.z]
	if pr.has("pts"):
		var pts: Array = []
		for k in pr["pts"]:
			var q := _w(k)
			pts.append([q.x, q.z])
		w["pts"] = pts
	var solids: Array = []
	if BM.prop(MB.new() if BaseKit.prop(kb, ty, w, p, yaw) else b, ty, w, p, yaw, rng, solids):  # (the kit's model, or the old one)
		for box in solids:
			Game.props.solids.append(box)
		return
	var xf := Transform3D(Basis(Vector3.UP, yaw), p)
	match ty:
		"ammo":
			_merge(b, DM.ammo_dump()[0], xf)
			b.bag_ring(p, 8.5, 1.4, 0.0, TAU * 0.85, rng, 0.8)
			ammo_at.append(p)
			Game.props.solids.append(AABB(p - Vector3(5.0, 1.0, 5.0), Vector3(10.0, 4.0, 10.0)))
		"command":
			_merge(b, DM.command_post()[0], xf)
			DM.radio_mast(b, Transform3D(xf.basis, xf * Vector3(6.5, 0, -1.5)), float(pr.get("h", 16.0)))
			b.bag_ring(p, 10.0, 1.2, yaw - 2.3, yaw + 2.3, rng, 0.7)
		"crates":
			DM.crates(b, xf, rng)
			DM.crates(b, Transform3D(xf.basis, xf * Vector3(2.6, 0, 1.2)), rng)
		"mast":
			DM.radio_mast(b, xf, float(pr.get("h", 14.0)))
		"searchlight":
			var h := float(pr.get("h", 12.0))
			for c: Vector3 in [Vector3(-1.4, 0, -1.4), Vector3(1.4, 0, -1.4), Vector3(1.4, 0, 1.4), Vector3(-1.4, 0, 1.4)]:
				b.beam(xf * c, xf * (c * 0.6 + Vector3(0, h, 0)), 0.16, BM.STEEL)
			DM.searchlight(b, Transform3D(xf.basis, xf * Vector3(0, h - 4.2, 0)))
		"bags":
			var e: Array = w.get("to", [p.x, p.z])
			b.bag_wall(p, Vector3(float(e[0]), Terrain.height(float(e[0]), float(e[1])), float(e[1])), float(pr.get("h", 1.3)), rng, 0.7)
		"bag_ring":
			b.bag_ring(p, float(pr.get("r", 4.0)), float(pr.get("h", 1.3)), deg_to_rad(float(pr.get("a0", 0.0))), deg_to_rad(float(pr.get("a1", 360.0))), rng, 0.7)
		"drums":
			# A pallet field of fuel drums: rows of olive and rust 200 l drums.
			var nx := int(pr.get("nx", 6))
			var nz := int(pr.get("nz", 4))
			for i in nx:
				for k in nz:
					if rng.randf() < 0.12:
						continue
					var q := xf * Vector3((i - nx * 0.5) * 0.75, 0, (k - nz * 0.5) * 0.75)
					var col: Color = [DM.OLIVE, Color(0.42, 0.2, 0.12), Color(0.28, 0.32, 0.36)][rng.randi() % 3]
					b.prism(q, q + Vector3(0, 0.95, 0), 0.3, 0.3, 6, col)
		"pipe":
			# Fuel lines on low trestles from "at" to "to" (the farm's manifold to the filling stands).
			var e: Array = w.get("to", [p.x, p.z])
			var q := Vector3(float(e[0]), 0, float(e[1]))
			q.y = Terrain.height(q.x, q.z)
			var n := maxi(1, int(p.distance_to(q) / 6.0))
			for k in n + 1:
				var c := p.lerp(q, float(k) / n)
				c.y = Terrain.height(c.x, c.z)
				b.beam(c, c + Vector3(0, 1.2, 0), 0.08, BM.STEEL)
			for off: float in [-0.3, 0.3]:
				var side := Vector3(-(q - p).z, 0, (q - p).x).normalized() * off
				b.beam(p + side + Vector3(0, 1.25, 0), q + side + Vector3(0, 1.25, 0), 0.18, Color(0.5, 0.48, 0.4))
		_:
			push_warning("depot: unknown prop %s" % ty)


func _merge(b: MB, mesh: ArrayMesh, xf: Transform3D) -> void:
	if mesh.get_surface_count() == 0:
		return
	var arr := mesh.surface_get_arrays(0)
	var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cc: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	for k in vv.size():
		b.v.append(xf * vv[k])
		b.n.append((xf.basis * nn[k]).normalized())
		b.c.append(cc[k])


## A tank after the blast: a torn, blackened stub of its shell, plates peeled out, its bund ring.
func _wreck_tank(b: MB, p: Vector3, r: float, h: float, rng: RandomNumberGenerator) -> void:
	var stub := h * rng.randf_range(0.18, 0.4)
	b.prism(p, p + Vector3(0, stub, 0), r, r * 1.04, 12, CHARRED, false)
	b.prism(p, p + Vector3(0, 0.8, 0), r + 0.3, r + 0.3, 12, CHARRED.lightened(0.05), false)
	for k in 7:
		var a := TAU * k / 7.0 + rng.randf() * 0.5
		var base := p + Vector3(cos(a), 0, sin(a)) * r * 0.96 + Vector3(0, stub, 0)
		var out := Vector3(cos(a), 0, sin(a))
		var tip := base + out * rng.randf_range(1.5, 4.5) + Vector3(0, rng.randf_range(1.0, 5.0), 0)
		b.beam(base, tip, rng.randf_range(0.5, 1.2), CHARRED.lightened(rng.randf() * 0.06))
	for k in 5:  # debris thrown out across the farm
		var a := rng.randf() * TAU
		var q := p + Vector3(cos(a), 0, sin(a)) * rng.randf_range(r + 4.0, r + 30.0)
		q.y = Terrain.height(q.x, q.z)
		b.box(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.6, 0.6)), q + Vector3(0, 0.4, 0)),
			Vector3(rng.randf_range(2.0, 5.0), 0.3, rng.randf_range(1.5, 3.5)), CHARRED.lightened(0.08))


# --- the fortifications (data/depot_fort.json) ---
# A supply depot dug in in a hurry, not a fortress: concrete T-walls round the perimeter (gaps at
# the gates and the gun pits, two breaches where slabs went over), corner bunkers, a fire trench
# with its sandbag parapet round the threatened sides, wire, hedgehogs and concrete teeth on the
# approaches, chicanes and booms at the gates. All static: the walls and bunkers baked into the
# props mesh (no extra draw call), the small stuff into one near mesh (FORT_NEAR), the trench
# berms beyond that into one far mesh (one or the other drawn). No collision: a T-wall is knee
# high to an 18 m TSF (a solid there would be a crash), and the BETA pour over and through it.

var _fort_v := Vector3i.ZERO  # vertices: props mesh, near, far (the build print)
var _fort_ms := 0.0


func _fort_build(b: MB, nb: MB, far: MB, kb: BaseKit.Batch = null) -> void:
	var path := String(data.get("fort", FORT_FILE))
	if path == "" or not FileAccess.file_exists(path) or "--nofort" in OS.get_cmdline_user_args():  # (--nofort: A/B tests)
		return
	var parsed = Mods.read_json(path)
	if not parsed is Dictionary:
		push_warning("depot: bad fort file %s" % path)
		return
	fort = parsed
	var t0 := Time.get_ticks_usec()
	var v0 := b.v.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3117  # (its own: the depot's props and troops stay where they were)
	for run in fort.get("walls", []):
		for k in run.size() - 1:
			_twall_run(b, run[k], run[k + 1], rng, kb)
			_wall_solids(_w(run[k]), _w(run[k + 1]), 3.7)
	for br in fort.get("breaches", []):
		_breach(b, [br[0], br[1]], [br[2], br[3]], rng)
	for bk in fort.get("bunkers", []):
		var xf := Transform3D(Basis(Vector3.UP, _yaw(bk[2])), _w([bk[0], bk[1]]))
		_merge(b, (DM.pillbox() if String(bk[3]) == "pillbox" else DM.bunker())[0], xf)
		var bp: Vector3 = xf.origin
		var hs := 3.0 if String(bk[3]) == "pillbox" else 4.5
		Game.props.solids.append(AABB(bp - Vector3(hs, 1.0, hs), Vector3(hs * 2.0, 4.5, hs * 2.0)))
	for tr in fort.get("trenches", []):
		_trench(nb, far, tr, rng)
	for w in fort.get("wire", []):
		_wire(nb, _w([w[0], w[1]]), _w([w[2], w[3]]))
	for hb in fort.get("hedgehogs", []):
		var a := Vector2(float(hb["from"][0]), float(hb["from"][1]))
		var c := Vector2(float(hb["to"][0]), float(hb["to"][1]))
		var across := (c - a).orthogonal().normalized() * float(hb.get("depth", 20.0)) * 0.5
		for k in int(hb.get("n", 10)):
			var q := a.lerp(c, rng.randf()) + across * rng.randf_range(-1.0, 1.0)
			DM.hedgehog(nb, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), _w([q.x, q.y]) - Vector3(0, 0.15, 0)))
	for t in fort.get("teeth", []):
		_teeth(nb, t, rng)
	for j in fort.get("jersey", []):
		_jersey(nb, _w([j[0], j[1]]), _w([j[2], j[3]]), rng)
	for bm in fort.get("booms", []):
		_boom(nb, _w([bm[0], bm[1]]), _yaw(bm[2]), float(bm[3]))
	for gp in fort.get("posts", []):
		var t := deg_to_rad(float(gp[2])) - bas.get_euler().y  # (bag_ring: 0 = north, clockwise)
		nb.bag_ring(_w([gp[0], gp[1]]), 2.6, 1.3, t - 2.0, t + 2.0, rng, 0.6)
	_fort_v = Vector3i(b.v.size() - v0, nb.v.size(), far.v.size())
	_fort_ms = (Time.get_ticks_usec() - t0) / 1000.0


## A wall run's collision (a TSF walks into it, slides along it; slow contacts don't hurt: PilotMech.crash):
## axis-aligned boxes, so a run that isn't is cut into 6 m pieces.
func _wall_solids(p: Vector3, q: Vector3, h: float) -> void:
	var d := q - p
	d.y = 0.0
	var len := d.length()
	if len < 0.5:
		return
	var n := 1 if absf(d.x) < 0.5 or absf(d.z) < 0.5 else maxi(1, int(ceil(len / 6.0)))
	for k in n:
		var a := p + d * (float(k) / n)
		var c := p + d * (float(k + 1) / n)
		var y := minf(Terrain.height(a.x, a.z), Terrain.height(c.x, c.z)) - 1.0
		var lo := Vector3(minf(a.x, c.x) - 0.6, y, minf(a.z, c.z) - 0.6)
		var hi := Vector3(maxf(a.x, c.x) + 0.6, y + 1.0 + h, maxf(a.z, c.z) + 0.6)
		Game.props.solids.append(AABB(lo, hi - lo))


## A face in degrees (0 = north, clockwise) in the depot frame -> a world yaw (local -z its front).
func _yaw(face) -> float:
	return -deg_to_rad(float(face)) + bas.get_euler().y


## A straight run of T-walls (3.6 m concrete blast walls on an inverted-T foot, 1.5 m sections),
## each section on the ground under it, a little out of true, its own shade.
func _twall_run(b: MB, a, c, rng: RandomNumberGenerator, kb: BaseKit.Batch = null) -> void:
	var p := _w(a)
	var q := _w(c)
	var d := q - p
	d.y = 0.0
	var len := d.length()
	if len < 0.5:
		return
	var f := d / len
	var basis := Basis(Vector3.UP, atan2(-f.x, -f.z))  # local z along the run, x across it
	var n := maxi(1, int(round(len / 1.52)))
	for k in n:
		var c0 := p + d * ((k + 0.5) / n)
		c0.y = Terrain.height(c0.x, c0.z) - 0.2
		var bs := basis * Basis(Vector3.UP, rng.randf_range(-0.03, 0.03))
		var cc := BM._k(DM.CONCRETE, rng.randf_range(0.8, 1.03))
		if kb != null and kb.add("twall_num" if k % 9 == 4 else "twall", Transform3D(bs, c0)):
			continue  # (the base kit's T-wall; the colour draw above keeps the random sequence)
		b.box(Transform3D(bs, c0 + Vector3(0, 1.95, 0)), Vector3(0.32, 3.7, 1.47), cc)
		b.box(Transform3D(bs, c0 + Vector3(0, 0.45, 0)), Vector3(1.7, 0.5, 1.47), BM._k(cc, 0.84))
		if k % 9 == 4:
			# A stencilled section number / a grime streak, on both faces.
			for sd: float in [-1.0, 1.0]:
				var o := c0 + bs.x * sd * 0.17 + Vector3(0, 2.7, 0)
				b.quad(o - bs.z * 0.4 - Vector3(0, 0.25, 0), o + bs.z * 0.4 - Vector3(0, 0.25, 0), o + bs.z * 0.4 + Vector3(0, 0.25, 0),
					o - bs.z * 0.4 + Vector3(0, 0.25, 0), Color(0.16, 0.16, 0.15), bs.x * sd)


## A breach: the slabs that went over lie where they fell (either side), some gone, one leaning.
func _breach(b: MB, a, c, rng: RandomNumberGenerator) -> void:
	var p := _w(a)
	var q := _w(c)
	var d := q - p
	d.y = 0.0
	var len := d.length()
	if len < 0.5:
		return
	var f := d / len
	var basis := Basis(Vector3.UP, atan2(-f.x, -f.z))
	var n := maxi(1, int(round(len / 1.52)))
	for k in n:
		var r := rng.randf()
		if r < 0.3:
			continue  # dragged off, or under the rubble
		var c0 := p + d * ((k + 0.5) / n) + f * rng.randf_range(-0.6, 0.6)
		c0.y = Terrain.height(c0.x, c0.z)
		var cc := BM._k(DM.CONCRETE, rng.randf_range(0.7, 0.95))
		if r > 0.88:
			# Still up, leaning on its neighbour's stub.
			var bs := basis * Basis(Vector3.BACK, rng.randf_range(0.25, 0.45) * (1.0 if rng.randf() < 0.5 else -1.0))
			b.box(Transform3D(bs, c0 + bs.y * 1.85), Vector3(0.32, 3.7, 1.47), cc)
			continue
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var bs := basis * Basis(Vector3.UP, rng.randf_range(-0.35, 0.35)) * Basis(Vector3.BACK, side * rng.randf_range(1.35, 1.55))
		b.box(Transform3D(bs, c0 + basis.x * side * 1.6 + Vector3(0, 0.2, 0)), Vector3(0.32, 3.7, 1.47), cc)
		b.box(Transform3D(bs, c0 + basis.x * side * 0.1 + Vector3(0, 0.6, 0)), Vector3(1.7, 0.5, 1.47), BM._k(cc, 0.84))
	for k in 6:  # broken concrete
		var c0 := p + d * rng.randf() + basis.x * rng.randf_range(-3.0, 3.0)
		c0.y = Terrain.height(c0.x, c0.z)
		var s := Vector3(rng.randf_range(0.4, 1.1), rng.randf_range(0.2, 0.5), rng.randf_range(0.4, 1.0))
		b.box(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.4, 0.4)), c0 + Vector3(0, s.y * 0.3, 0)), s, DM.CONCRETE_DARK)


## A trench run (defence_meshes.gd's draped strips: berms, duckboards, revetment, a sandbag
## parapet on the fire trench) through depot-frame points, resampled every 3.5 m.
func _trench(nb: MB, far: MB, tr: Dictionary, rng: RandomNumberGenerator) -> void:
	var src: Array = tr.get("pts", [])
	if src.size() < 2:
		return
	var pts := PackedVector2Array()
	for k in src.size() - 1:
		var p := _w(src[k])
		var q := _w(src[k + 1])
		var a2 := Vector2(p.x, p.z)
		var c2 := Vector2(q.x, q.z)
		var n := maxi(1, int(ceil(a2.distance_to(c2) / 3.5)))
		for i in n:
			pts.append(a2.lerp(c2, float(i) / n))
	var e := _w(src[src.size() - 1])
	pts.append(Vector2(e.x, e.z))
	var fl: Array = tr.get("front", [0.0, -1.0])
	var fw := bas * Vector3(float(fl[0]), 0, float(fl[1]))
	DM.trench(nb, far, pts, Vector2(fw.x, fw.z).normalized(), int(tr.get("style", 0)), rng)


## Concertina wire on pickets from p to q: two coils, each a run of crossing thin strips (a strip
## per wire, not a beam: a sixth of the vertices), facing across the run.
func _wire(b: MB, p: Vector3, q: Vector3) -> void:
	var d := q - p
	d.y = 0.0
	var len := d.length()
	if len < 0.5:
		return
	var f := d / len
	var s := Vector3(-f.z, 0, f.x)
	var n := maxi(2, int(len / 0.9))
	var prev := p
	prev.y = Terrain.height(p.x, p.z)
	for i in n:
		var c1 := p + d * (float(i + 1) / n)
		c1.y = Terrain.height(c1.x, c1.z)
		for off: float in [-0.55, 0.55]:
			var o := s * off
			_strip(b, prev + o + Vector3(0, 0.08, 0), c1 + o + Vector3(0, 0.95, 0), s, DM.WIRE)
			_strip(b, prev + o + Vector3(0, 0.95, 0), c1 + o + Vector3(0, 0.08, 0), s, DM.WIRE)
		if i % 4 == 0:
			_strip(b, prev, prev + Vector3(0, 1.25, 0), s, DM.TIMBER_DARK, 0.05)
		prev = c1


## A thin strip from a to b, w either side, facing nrm (the material draws both sides).
func _strip(b: MB, a: Vector3, c: Vector3, nrm: Vector3, col: Color, w := 0.02) -> void:
	var o := (c - a).cross(nrm).normalized() * w
	b.quad(a - o, c - o, c + o, a + o, col, nrm)


## Rows of concrete anti-tank obstacles: cubes and pyramid teeth, staggered.
func _teeth(b: MB, t: Dictionary, rng: RandomNumberGenerator) -> void:
	var a := Vector2(float(t["from"][0]), float(t["from"][1]))
	var c := Vector2(float(t["to"][0]), float(t["to"][1]))
	var len := a.distance_to(c)
	if len < 0.5:
		return
	var f := (c - a) / len
	var across := f.orthogonal()
	for row in int(t.get("rows", 2)):
		var u := 1.4 if row % 2 == 1 else 0.0
		var k := 0
		while u <= len:
			var q := a + f * u + across * row * 2.6
			var p := _w([q.x, q.y]) - Vector3(0, 0.15, 0)
			var col := BM._k(DM.CONCRETE, rng.randf_range(0.78, 0.98))
			if (k + row) % 2 == 0:
				b.block(p, rng.randf_range(-0.2, 0.2), Vector3(1.3, 1.3, 1.3), col)
			else:
				b.prism(p, p + Vector3(0, 1.5, 0), 1.0, 0.3, 4, col)
			u += 2.8
			k += 1


## Jersey barriers (a concrete chicane on a road) from p to q, 3 m sections.
func _jersey(b: MB, p: Vector3, q: Vector3, rng: RandomNumberGenerator) -> void:
	var d := q - p
	d.y = 0.0
	var len := d.length()
	if len < 0.5:
		return
	var f := d / len
	var basis := Basis(Vector3.UP, atan2(-f.x, -f.z))
	var n := maxi(1, int(round(len / 3.05)))
	for k in n:
		var c0 := p + d * ((k + 0.5) / n)
		c0.y = Terrain.height(c0.x, c0.z)
		var cc := BM._k(Color(0.72, 0.71, 0.66), rng.randf_range(0.85, 1.0))
		b.box(Transform3D(basis, c0 + Vector3(0, 0.2, 0)), Vector3(0.8, 0.4, 2.95), cc)
		b.box(Transform3D(basis, c0 + Vector3(0, 0.65, 0)), Vector3(0.34, 0.6, 2.95), BM._k(cc, 0.93))


## A gate boom: a post with a counterweight, the red-and-white pole raised (trucks in and out).
func _boom(b: MB, p: Vector3, yaw: float, len: float) -> void:
	var bs := Basis(Vector3.UP, yaw)
	b.box(Transform3D(bs, p + Vector3(0, 0.6, 0)), Vector3(0.35, 1.2, 0.35), DM.STEEL)
	var piv := p + Vector3(0, 1.15, 0)
	var dir := (bs.x * cos(1.15) + Vector3.UP * sin(1.15)).normalized()
	b.box(Transform3D(bs, piv - dir * 0.6), Vector3(0.5, 0.4, 0.4), DM.CONCRETE_DARK)
	var n := maxi(2, int(len / 0.9))
	for k in n:
		b.beam(piv + dir * (len * k / n), piv + dir * (len * (k + 1) / n), 0.13, DM.SIGN_RED if k % 2 == 0 else DM.SIGN_WHITE)


# --- the depot troops ---

func _troops_build(rng: RandomNumberGenerator) -> void:
	_inf = Infantry.new()
	var g := 0
	for sd in data.get("soldiers", []) + fort.get("soldiers", []):
		var c := _w(sd.get("at", [0.0, 0.0]))
		var n := int(sd.get("n", 4))
		var r := float(sd.get("r", 5.0))
		var pose := String(sd.get("pose", "idle"))
		var face := -deg_to_rad(float(sd.get("face", 0.0))) + bas.get_euler().y
		for k in n:
			var a := rng.randf() * TAU
			var p := c + Vector3(cos(a), 0, sin(a)) * r * sqrt(rng.randf()) if n > 1 else c
			var ps := pose
			if pose == "mix":
				ps = ["idle", "idle", "point", "load", "aim"][rng.randi() % 5]
			var y := face + rng.randf_range(-0.6, 0.6) if sd.has("face") else rng.randf() * TAU
			var pz := int(POSES.get(ps, Infantry.POSE_IDLE))
			var idx: int = _inf.add(g, p, y, pz, rng.randf(), 26.0 if ps == "walk" else 0.0)
			while _troops.size() <= idx:
				_troops.append([])
			_troops[idx] = [p, pz]
		g += 1
	if _inf.count > 0:
		_inf.commit(self)


## Once a second: the troops stand to and fire as the BETA come within 300 m, and die where they
## stand when one reaches them (a burst of gore and that's it).
func _troop_tick() -> void:
	if _inf == null or _inf.count == 0:
		return
	var sw: Swarm = m.swarm
	# Each soldier's nearest BETA within 300 m (as Swarm.nearest_active), searched among only those
	# within 300 m of the troops' circle: the same answer (same order, same ties) without walking
	# every hunter once per soldier (63 x 250: 3-4 ms in one tick, once a second).
	if _troop_r < 0.0:
		_troop_circle()
	var cand: Array = []
	var reach := (300.0 + _troop_r) * (300.0 + _troop_r)
	for c in sw._active:
		if Swarm.balive(c) and Swarm.bpos(c).distance_squared_to(_troop_c) < reach:
			cand.append(c)
	for i in _troops.size():
		if _troops[i].is_empty() or not _inf.alive(i):
			continue
		var p: Vector3 = _troops[i][0]
		var c: Dictionary = {}
		var bd := 300.0
		for cc: Dictionary in cand:
			var dd := Swarm.bpos(cc).distance_to(p)
			if dd < bd:
				bd = dd
				c = cc
		if c.is_empty():
			if _stood_to and _inf.pose(i) != Infantry.POSE_KNEEL_AIM:
				_inf.set_pose(i, Infantry.POSE_KNEEL_AIM)
			continue
		var d := Swarm.bpos(c).distance_to(p)
		if _siege_due >= 0.0 and Swarm.bkind(c) == "grappler" and d < SIEGE_R:
			_siege("a Grappler-class #%d %.0f m from the troops" % [int(c["id"]), d])
		if d < 9.0:
			_inf.kill(i)
			net.death(Swarm.bkind(c) == "grappler")
			if Game.gore and d < 300.0:
				if Swarm.bkind(c) == "destroyer" or Swarm.bkind(c) == "tank":  # (run down flat, not blown apart: Gore.crush)
					Game.gore.crush(p, p - Swarm.bpos(c))
				else:
					Game.gore.burst(p + Vector3(0, 0.8, 0), 0.3, Color(0.5, 0.06, 0.05), 4, false)  # (a man's size, his red: was BETA ichor at a creature's)
			continue
		var to: Vector3 = Swarm.bpos(c) - p
		_inf.set_yaw(i, atan2(-to.x, -to.z))
		_inf.set_pose(i, Infantry.POSE_FIRE if i % 3 != 0 else Infantry.POSE_KNEEL_FIRE)


var _troop_c := Vector3.ZERO  # the troops' circle (they stand where they were put): centre, radius
var _troop_r := -1.0


func _troop_circle() -> void:
	var n := 0
	for t in _troops:
		if not t.is_empty():
			_troop_c += t[0]
			n += 1
	_troop_c /= maxf(n, 1)
	_troop_r = 0.0
	for t in _troops:
		if not t.is_empty():
			_troop_r = maxf(_troop_r, (t[0] as Vector3).distance_to(_troop_c))
	_troop_r += 1.0  # (float slack)


## The Grapplers are on the line (the first within SIEGE_R of a soldier, or the "siege" cue's
## fallback time): the army net doesn't wait for a death to be heard any more (ArmyNet.siege).
const SIEGE_R := 260.0


func _siege(why: String) -> void:
	_siege_due = -1.0
	if _log:
		LogBatch.out("STORY %.1f depot: the Grapplers are on the line (%s): the army net breaks; %d troops alive" % [m.mission_t, why, troops_alive()])
	net.siege()


func troops_alive() -> int:
	var n := 0
	for i in _troops.size():
		if not _troops[i].is_empty() and _inf.alive(i):
			n += 1
	return n


# --- the end ---

func cue(c: Array) -> void:
	var what := String(c[2])
	match what:
		"fight":
			_stood_to = true
		"siege":
			# [t, "depot", "siege", s]: the Grapplers are coming: the first of them on the line (within
			# SIEGE_R of a soldier) or s seconds from now, whichever's first, the army net breaks.
			_siege_due = m.mission_t + (float(c[3]) if c.size() > 3 else 30.0)
		"rupture":
			rupture()
		"burn_all":
			# [t, "depot", "burn_all", over s]: the tank farm goes, tank by tank (each a fireball, a
			# burning column), over that many seconds: by the withdrawal every tank is alight.
			var over := float(c[3]) if c.size() > 3 else 20.0
			var left: Array = []
			for i in tanks.size():
				if not bool(tanks[i][3]):
					left.append(i)
			left.shuffle()
			for k in left.size():
				_chain.append([m.mission_t + over * (k + 0.5) / maxf(left.size(), 1.0) + randf_range(-0.6, 0.6), "burst", left[k]])
		"detonate":
			detonate(false)
		"detonate_far":
			detonate(true)
		"cook":
			var p: Vector3 = _w([float(c[3]), float(c[4])]) if c.size() > 4 else (ammo_at[0] if not ammo_at.is_empty() else at)
			_cook(p)
		_:
			push_warning("depot: unknown cue %s" % what)


## The BETA are in the tank farm: the tank nearest them bursts and burns.
func rupture() -> void:
	if ruptured or detonated or tanks.is_empty():
		return
	ruptured = true
	net.poke()
	var best := 0
	var bd := INF
	for i in tanks.size():
		var c: Dictionary = m.swarm.nearest_active(tanks[i][0], 400.0)
		var d: float = Swarm.bpos(c).distance_to(tanks[i][0]) if not c.is_empty() else 400.0 + i
		if d < bd:
			bd = d
			best = i
	var t: Array = tanks[best]
	t[3] = true
	var top: Vector3 = t[0] + Vector3(0, float(t[2]), 0)
	Game.bombing.explosion(top, 0.7)
	Net.send_fx("boom", top, Vector3(0.7, 0, 0))
	_fires.append([top, float(t[1]) * 1.8])
	_groan_t = 0.0
	if _log:
		LogBatch.out("STORY %.1f depot: tank %d ruptured and burning (BETA %.0f m from it); %d of the depot's troops still alive" % [m.mission_t, best, bd, troops_alive()])


func _cook(p: Vector3) -> void:
	net.poke()
	Game.bombing.explosion(p + Vector3(0, 2, 0), 0.6)
	for k in 5:
		fx.explosion(p + Vector3(randf_range(-6, 6), randf_range(0.5, 4.0), randf_range(-6, 6)), randf_range(6.0, 12.0), 0.25 + k * randf_range(0.25, 0.55))
	m.swarm.blast_kill(p, 26.0)
	_fires.append([p + Vector3(0, 1.5, 0), 9.0])


## The depot goes up: a chain through the tanks and the ammunition, then the whole farm at once.
## far: the pilot's already dead (only the world sees it).
func detonate(far: bool) -> void:
	if detonated or not _chain.is_empty():
		return
	var chain: Array = data.get("blast", {}).get("chain", [0.0, 0.55, 0.9, 1.5])
	var now: float = m.mission_t
	var order: Array = range(tanks.size())
	order.sort_custom(func(a, b): return int(tanks[a][3]) > int(tanks[b][3]))  # (the burning one first)
	if order.size() > 0:
		_chain.append([now + float(chain[0]), "tank", order[0]])
	if order.size() > 1:
		_chain.append([now + float(chain[1]), "tank", order[1]])
	_chain.append([now + float(chain[2]), "ammo", 0])
	_chain.append([now + float(chain[3]), "main", 1 if far else 0])
	if _log:
		LogBatch.out("STORY %.1f depot: the chain starts (%s); the main blast in %.1f s" % [now, "far" if far else "the pilot's there", float(chain[3])])


func _chain_step(what: String, arg: int) -> void:
	match what:
		"tank":
			var t: Array = tanks[arg]
			var top: Vector3 = t[0] + Vector3(0, float(t[2]) * 0.6, 0)
			Game.bombing.explosion(top, 1.3)
			Net.send_fx("boom", top, Vector3(1.3, 0, 0))
			fx.explosion(top, float(t[1]) * 3.0)
			m.swarm.blast_kill(t[0], 60.0)
			m.cockpit.jolt(0.8)
		"burst":
			# One tank of the farm bursts and burns (a fireball, its column of black smoke).
			var t: Array = tanks[arg]
			if bool(t[3]) or detonated:
				return
			t[3] = true
			var top: Vector3 = t[0] + Vector3(0, float(t[2]) * 0.8, 0)
			Game.bombing.explosion(top, 0.9)
			Net.send_fx("boom", top, Vector3(0.9, 0, 0))
			fx.explosion(top, float(t[1]) * 2.0)
			m.swarm.blast_kill(t[0], 30.0)
			_fires.append([top, float(t[1]) * 1.8])
			net.poke()
			if _groan_t < 0.0:
				_groan_t = 0.0
			if _log:
				LogBatch.out("STORY %.1f depot: tank %d bursts and burns" % [m.mission_t, arg])
		"ammo":
			for k in ammo_at.size():
				_cook(ammo_at[k])
		"main":
			_main_blast(arg == 1)


func _main_blast(far: bool) -> void:
	detonated = true
	net.stop()  # (nobody's left on it)
	var bl: Dictionary = data.get("blast", {})
	var kill_r := float(bl.get("kill_r", 380.0))
	Game.bombing.explosion(at, 3.2)
	Net.send_fx("boom", at, Vector3(3.2, 0, 0))
	for k in 8:
		var a := TAU * k / 8.0 + randf() * 0.4
		var q := at + Vector3(cos(a), 0, sin(a)) * randf_range(40.0, 95.0)
		q.y = Terrain.height(q.x, q.z)
		Game.bombing.explosion(q, 1.5, k % 3 == 0)
	for k in 6:
		fx.explosion(at + Vector3(randf_range(-60, 60), randf_range(10, 60), randf_range(-60, 60)), randf_range(40.0, 70.0), k * 0.12)
	if Game.gore:
		Game.gore.crater(at, 110.0)
	var n: int = m.swarm.blast_kill(at, float(bl.get("beta_r", 450.0)))
	_farm.visible = false
	_wreck.visible = true
	_fires.clear()
	for t in tanks:
		_fires.append([(t[0] as Vector3) + Vector3(0, float(t[2]) * 0.3, 0), float(t[1]) * 2.2])
	if _inf != null:
		for i in _troops.size():
			if not _troops[i].is_empty() and _inf.alive(i) and (_troops[i][0] as Vector3).distance_to(at) < kill_r:
				_inf.kill(i)
	_wreck_the_rest(kill_r)
	if _log:
		LogBatch.out("STORY %.1f depot: THE DEPOT GOES UP (%d BETA killed within %.0f m)%s" % [m.mission_t, n, float(bl.get("beta_r", 450.0)), " (the pilot already gone)" if far else ""])
	s.depot_blast(at, kill_r, float(bl.get("shock_r", 1500.0)), far)


## The depot's guns and trucks inside the blast (the Allies registry: defences.gd's DefUnits and
## allies.gd's vehicles) are wrecked with it.
func _wreck_the_rest(r: float) -> void:
	var al = Game.allies
	if al == null or not al.has_method("units_near"):
		return
	for u in al.units_near(at, r):
		if u.alive and u.has_method("ally_hit"):
			u.ally_hit("hull", 9999.0, "destroyer")


func tick(dt: float) -> void:
	for i in range(_chain.size() - 1, -1, -1):
		if m.mission_t >= float(_chain[i][0]):
			var c: Array = _chain[i]
			_chain.remove_at(i)
			_chain_step(String(c[1]), int(c[2]))
	if _siege_due >= 0.0 and m.mission_t >= _siege_due:
		_siege("the cue's time")
	_troop_t -= dt
	if _troop_t <= 0.0:
		_troop_t = 1.0
		if not detonated and _flat(m.player.pos, at) < 2500.0:
			_troop_tick()
	if _groan_t >= 0.0 and not detonated:
		# A ruptured farm: the tanks groan and the fire roars.
		_groan_t -= dt
		if _groan_t <= 0.0:
			_groan_t = randf_range(1.6, 3.2)
			Game.sfx.play("metal_twist", 0.0, 0.08, m.player.pos.distance_to(at))
	_fire_t -= dt
	if _fire_t > 0.0 or _fires.is_empty():
		return
	_fire_t = 0.22
	if _flat(m.player.pos, at) > FIRE_R:
		return
	for f in _fires:
		var p: Vector3 = f[0]
		var sz := float(f[1])
		var o := Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.5), randf_range(-0.4, 0.4)) * sz
		fx.flash(p + o, sz * 0.5, sz * 1.1, 0.6, Color(1.0, randf_range(0.35, 0.55), 0.12, 0.85))
		if randf() < 0.6:
			fx.smoke(p + o + Vector3(0, sz * 0.6, 0), sz * 0.8, sz * 3.2, randf_range(6.0, 9.0), Color(0.06, 0.055, 0.05, 0.85))


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
