class_name HangarBase
extends Node3D
## A story mission's hangar start and return (Tutorial 2): Hangar Four, a cavernous TSF hangar at
## a small, calm rear base. The flight stands in its bays with hatches open and lifts down; the
## rookies ride up and board (staggered) while the player's own embark (embark.gd, started
## mid-ascent by the mission's "embark_at") plays; then the doors roll open and the flight walks
## out in a column to its spots on the pad, where the story's beats carry on. Coming home, each
## machine sets down on its own numbered hardstand (Tutorial 2 ends there; the walkin and hatches
## cues can still walk a flight back in to its bays and open them up).
##
## DATA: the story block's "hangar" (data/missions/tutorial_02.json):
##   "at": [x, z]           the door's centre on the ground (the hangar runs back from it)
##   "face": deg            compass way the door faces (0 north, 90 east); a multiple of 90 (the
##                          collision boxes are axis-aligned)
##   "column": ["S1", "S2", "S3", "ME", ...]  the walk-out order; bay i: row i/2, left / right
##   "return": [...]        the walk-in order
##   "boarding": {cs: s}    when each rookie's lift starts up (s after the mission start)
##   "walk_in": {cs: m}     a rookie still walking up to the lift's foot from this far out
##   "apron": "pad", "apron_heading": "runway_n"  the frame the flight's "park" spots are in
##   "hardstands": {cs: [x, z]}  each machine's landing spot (drawn, numbered by its label)
##   "base": {"props": [...], "soldiers": [...]}   the base's dressing (below)
##   "start": "bays" (default: in the bays, boarding, the walk-out) | "apron" (Prologue I: the
##                          flight already lined up on its apron spots, the doors open; the player
##                          on the story's own start, the pad: Story.start_of)
## Cues (Tutorial.cue, [t, "hangar", what]): doors (roll open), moveout (the column steps off),
##   land (everyone to their hardstands), overshoot:<cs>:<m> (one sails m past its spot),
##   walkin (the flight walks back in), hatches (they open up in the bays).
## Until (Tutorial.until): "boarded": s, everyone aboard and the radio quiet s.
## Autopilot (Tutorial.autopilot): "file", the test pilot keeps its place in the column.
##
## Base props (scripts/base_meshes.gd, defence_meshes.gd; all one merged static mesh, 1 draw):
##   {"type": t, "at": [x, z], "face": deg, ...}: barracks (len, wid, floors) | mess | shed (len, h) |
##   water_tower (h) | fuel_tank (r, h) | radar | container (n) | bowser | cart | generator |
##   wall (to) | road (pts, w) | sign (col, n) | hardstand (n) | command (h) | ammo |
##   autocannon (elev) | searchlight | mast (h) | crates | tent | gate | bags (to, h) |
##   bag_ring (r, h, a0, a1). Big ones are collision boxes for the TSFs.
## Soldiers (shaders/soldier.gdshader MultiMeshes, ~1 draw a cluster): {"at", "n", "r", "face",
##   "pose": idle | point | load | walk | salute | mix | pass ("pass": at ease, saluting while a TSF
##   walks by), "run": m (walkers: up and down this far)}; the hangar crew are added here.
## The vehicles are the mission's "allies" groups (parked "hold", or "patrol" with a "speed").
##
## Tests: --basecam=bays|high|door|apron|spots|sky|tour (with --chase after the boot).
## Cost: the hangar is 4 draws (shell, lamps, two door leaves), the base 1, the soldiers a few;
## the rookie figures (1 draw each) only while boarding; the puppets a few vector ops a tick.

const DM := preload("res://scripts/defence_meshes.gd")
const BM := preload("res://scripts/base_meshes.gd")
const MB := DM.MB
const Infantry := preload("res://scripts/infantry.gd")

const W := BM.W
const L := BM.L
const BAY_X := BM.BAY_X
const ROW0 := BM.ROW0
const ROW_GAP := BM.ROW_GAP
const DOOR_W := BM.DOOR_W
const OUT_Z := -30.0  # the column's point out on the apron, before each turns for its spot
const WALK := 10.0  # m/s: a steady walk in column
const TURN := 0.9  # rad/s turning on the spot
const SPACING := 20.0  # m kept to the machine ahead while in the column
const GO0 := 0.5  # s after "moveout": One steps off
const GO_GAP := 2.5  # s between machines stepping off (at least)
const RIDE := 2.3  # the rookies' boarding timeline (embark.gd's E_RIDE / E_CLIMB, the seal)
const CLIMB := 0.8
const SEAL := 1.0
const FIG_WALK := 1.6  # m/s: a pilot walking up to the lift
const POSES := {"idle": 0, "point": 9, "load": 8, "walk": 10, "salute": 11, "pass": 0}

var m  # main.gd
var s  # Story
var hd: Dictionary
var at := Vector3.ZERO  # the door's centre (world, on the ground)
var bas := Basis.IDENTITY
var column: Array = []
var apron_yaw := 0.0
var t := 0.0
var _door := 0.0
var _door_to := 0.0
var _door_box := AABB()
var _door_solid := false
var _leaves: Array[MeshInstance3D] = []
var _boarders: Array = []  # [wm, fig, ride s, walk m, done]
var _boarded := false
var _walkers: Array = []  # the column (out or in): see _walk()
var _going := "out"
var _out_t := -1.0  # s since the column was told to go (< 0: not yet)
var _player_k := 0  # the test pilot's place on its path ("file")
var _parks := {}  # cs -> world spot on the pad (the walk-out's end)
var _stands := {}  # cs -> world hardstand
var _opening := {}  # Wingman -> s since its hatch began to open (back in its bay)
var _inf
var _pass: PackedInt32Array = []  # soldiers who salute a passing TSF
var _pass_spot: Array[Vector3] = []
var _pass_t := 0.0
var _cam := ""
var _log := false
var _kb: BaseKit.Batch  # the base kit's placements (scripts/base_kit.gd), built after the props


# --- the layout (static: Story.start_of needs the player's bay before anything is built) ---

static func frame(h: Dictionary) -> Array:
	var a: Array = h.get("at", [0.0, 0.0])
	var x := float(a[0])
	var z := float(a[1])
	return [Vector3(x, Terrain.height(x, z), z), Basis(Vector3.UP, -deg_to_rad(float(h.get("face", 0.0))))]


static func column_of(h: Dictionary) -> Array:
	return h.get("column", ["S1", "S2", "S3", "ME", "S5", "S6", "S7"])


static func bay_local(i: int) -> Vector3:
	return BM.bay_local(i)


## [world position on the ground, yaw] of who's bay ("ME": the player), facing the aisle.
static func bay(h: Dictionary, who: String) -> Array:
	var i := maxi(column_of(h).find(who), 0)
	var f := frame(h)
	var b: Basis = f[1]
	var lp := bay_local(i)
	var w: Vector3 = f[0] + b * lp
	w.y = Terrain.height(w.x, w.z)
	var d := b * Vector3(-signf(lp.x), 0, 0)
	return [w, atan2(-d.x, -d.z)]


func _w(local: Vector3) -> Vector3:
	return at + bas * local


func _local(world: Vector3) -> Vector3:
	return bas.inverse() * (world - at)


func _xz(a) -> Vector3:
	return Vector3(float(a[0]), Terrain.height(float(a[0]), float(a[1])), float(a[1]))


# --- setup ---

func setup(story) -> void:
	s = story
	m = story.m
	hd = story.data["hangar"]
	var f := frame(hd)
	at = f[0]
	bas = f[1]
	column = column_of(hd)
	_log = m.shots_dir != ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--basecam="):
			_cam = a.substr(10)
			# (this camera is placed after the machines have posed for the frame (process_priority below), so their
			# animation LOD judged them by main.gd's chase camera, 170 m off on the pad, saw them off screen and froze
			# their gait: the walk-out slid along on still legs (the Developer on trailer v16). A test camera: every
			# machine posed every frame.)
			MechModel.anim_lod = false
	process_priority = 1100  # (after main.gd has placed the chase camera: --basecam)
	var t0 := Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var root := Node3D.new()
	root.transform = Transform3D(bas, at)
	add_child(root)
	# The hangar: one mesh, its lamps (unshaded), the two door leaves.
	var b := MB.new()
	var lb := MB.new()
	var labels := []
	for i in 8:
		labels.append(_label(String(column[i])) if i < column.size() else "")
	# (the base kit's shell: base_meshes.gd's outside goes to a throwaway builder, the kit's hangar4_shell is drawn)
	var kit_shell := BaseKit.has("hangar4_shell")
	for box in BM.hangar(b, lb, labels, rng, MB.new() if kit_shell else null):
		_door_box = _solid(box[0], box[1])
	_door_solid = true
	root.add_child(_mesh(b.commit(), PropDetail.vc("hull", 20.0, true, 900.0, 0.0, 1.0, "rough"), 9000.0))  # (the liner: GPT's big plates at this building's scale; the floor keeps its own)
	if kit_shell:
		var kb := BaseKit.Batch.new()
		kb.near_end = 2600.0
		kb.add("hangar4_shell", Transform3D())
		kb.build(root)
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lm.vertex_color_is_srgb = true
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	root.add_child(_mesh(lb.commit(), lm, 4000.0))
	var leaf: Mesh = BM.door_leaf(rng)
	var leaf_mat: Material = DM.material("metal")
	if BaseKit.has("hangar4_door"):
		leaf = BaseKit.mesh("hangar4_door")
		leaf_mat = null  # (the kit's material is on the mesh)
	for j in 2:
		var mi := _mesh(leaf, leaf_mat, 9000.0)
		mi.position = Vector3((-1.0 if j == 0 else 1.0) * (DOOR_W * 0.25 + 0.6), 0, -BM.WALL_T - 1.4)
		root.add_child(mi)
		_leaves.append(mi)
	if ResourceLoader.exists(BM.TUG):
		var tug: PackedScene = load(BM.TUG)
		for s: Vector3 in BM.TUG_SPOTS:
			var n := tug.instantiate() as Node3D
			n.transform = Transform3D(Basis(Vector3.UP, s.y), Vector3(s.x, 0, s.z))
			root.add_child(n)
	_build_base(rng)
	_place_flight()
	LogBatch.out("HANGAR built in %.1f ms: %d solids, %d soldiers, %d boarding" % [(Time.get_ticks_usec() - t0) / 1000.0, Game.props.solids.size(), _inf.count if _inf else 0, _boarders.size()])


func _label(cs: String) -> String:
	if cs == "ME":
		return String(s.data.get("player_label", "04"))
	for fl in s.data["flight"]:
		if String(fl["cs"]) == cs:
			return String(fl.get("label", ""))
	return ""


func _mesh(mesh: Mesh, mat: Material, vis: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis
	return mi


## A collision box from hangar-frame corners (the frame turns in quarter turns only).
func _solid(lo: Vector3, hi: Vector3) -> AABB:
	var a := _w(lo)
	var c := _w(hi)
	var box := AABB(Vector3(minf(a.x, c.x), at.y + lo.y, minf(a.z, c.z)), Vector3(absf(c.x - a.x), hi.y - lo.y, absf(c.z - a.z)))
	Game.props.solids.append(box)
	return box


## The flight into its bays, hatches open, lifts on the floor, rifles lowered; the rookies at
## the foot of their lifts (or walking up to them).
func _place_flight() -> void:
	var base: Vector3 = s.pt(hd.get("apron", "pad"))
	var head: Vector3 = s.pt(hd.get("apron_heading", "runway_n"))
	apron_yaw = atan2(-(head - base).x, -(head - base).z)
	var b := Basis(Vector3.UP, apron_yaw)
	_parks["ME"] = base
	for fl in s.data["flight"]:
		var sp: Array = fl.get("park", [0.0, 0.0])
		_parks[String(fl["cs"])] = base + b * Vector3(float(sp[0]), 0, float(sp[1]))
	var hs: Dictionary = hd.get("hardstands", {})
	for cs in hs:
		_stands[cs] = _xz(hs[cs])
	if String(hd.get("start", "bays")) == "apron":
		# (Prologue I: the flight already out on the apron, lined up on its spots, the doors open
		# behind it; the player's own embark plays on the pad: Story.start_of puts them there)
		for fl in s.data["flight"]:
			var cs := String(fl["cs"])
			if not s.flight.has(cs):
				continue
			var wm: Wingman = s.flight[cs]
			wm.pos = _parks[cs]
			wm.pos.y = Terrain.height(wm.pos.x, wm.pos.z)
			wm.yaw = apron_yaw
			wm.position = wm.pos
			wm.rotation = Vector3(0, wm.yaw, 0)
			wm.reset_physics_interpolation()
		_boarded = true
		skip()
		return
	var ride: Dictionary = hd.get("boarding", {})
	var walk_in: Dictionary = hd.get("walk_in", {})
	for i in column.size():
		var cs := String(column[i])
		if not s.flight.has(cs):
			continue
		var spot: Array = bay(hd, cs)
		var wm: Wingman = s.flight[cs]
		wm.pos = spot[0]
		wm.yaw = spot[1]
		wm.position = wm.pos
		wm.rotation = Vector3(0, wm.yaw, 0)
		wm.reset_physics_interpolation()
		wm.model.aim = Vector2(-0.7, 0.0)  # rifles down, clear of the lift
		var fig := Set4Figure.make(PilotFigure.look_of(wm))  # (each rookie as their lobby pilot, in the hardsuit)
		fig.visible = false
		m.world_root.add_child(fig)
		_boarders.append([wm, fig, float(ride.get(cs, 0.5 + 1.5 * i)), float(walk_in.get(cs, 0.0)), false])
	_make_walkers("out")


## The column's paths: out of the bays, down the aisle, out of the door to the pad; or back in
## from wherever each one stands to its bay.
func _make_walkers(way: String) -> void:
	_going = way
	_walkers.clear()
	_player_k = 0
	var order: Array = column if way == "out" else hd.get("return", column)
	for cs in order:
		var i := column.find(cs)
		if i < 0:
			continue
		var wm: Wingman = s.flight.get(cs, null)
		if cs != "ME" and wm == null:
			continue
		var bl := bay_local(i)
		var aisle := _w(Vector3(0, 0, bl.z))
		var door := _w(Vector3(0, 0, 6.0))
		var out := _w(Vector3(0, 0, OUT_Z))
		var bay_w: Vector3 = bay(hd, cs)[0]
		var from: Vector3 = (m.player.pos if cs == "ME" else wm.pos) if way == "in" else bay_w
		var path: Array
		var yaw_end: float
		if way == "out":
			path = [aisle, door, out, _parks.get(cs, _parks["ME"])]
			yaw_end = apron_yaw
		else:
			path = [out, door, aisle, bay_w]
			var lf := _local(from)
			if absf(lf.x) > W * 0.5 and lf.z > OUT_Z * 0.3:
				path.push_front(_w(Vector3(signf(lf.x) * (W * 0.5 + 30.0), 0, OUT_Z)))  # (round the corner, not through the wall)
			yaw_end = bay(hd, cs)[1]
		_walkers.append({"cs": cs, "wm": wm, "i": _walkers.size(), "k": 0, "started": false, "done": false,
			"spd": 0.0, "from": from, "path": path, "yaw": yaw_end})


# --- every tick (Story.update) ---

func update(dt: float) -> void:
	t += dt
	_board()
	if _door != _door_to:
		_door = move_toward(_door, _door_to, dt / 6.0)
		var k := MechModel.servo_ease(_door)
		for j in 2:
			var side := -1.0 if j == 0 else 1.0
			_leaves[j].position.x = side * lerpf(DOOR_W * 0.25 + 0.6, DOOR_W * 0.75 + 2.0, k)
		if _door_solid and _door > 0.6:
			Game.props.solids.erase(_door_box)
			_door_solid = false
	if _out_t >= 0.0:
		_out_t += dt
		for w in _walkers:
			if w["wm"] != null and not w["done"]:
				_walk(w, dt)
	for w: Wingman in _opening:
		var ht: float = _opening[w] + dt
		_opening[w] = ht
		if w.alive and w.story_park and Embark.variant == "b" and w.model.has_belly():
			BoardingB.apply(w.model, BoardingB.state("disembark", minf(ht, BoardingB.D_CLIMB.x)))  # (down on its knee, the belly open: boarding B)
			if ht - dt < 0.01 and Game.sfx:
				Game.sfx.play("pintle_servo", -10.0, 0.05, w.pos.distance_to(m.player.pos), 0.65)
		elif w.alive and w.story_park and ht < 4.0:
			w.model.set_hatch(MechModel.servo_ease(clampf(ht / 1.6, 0.0, 1.0)))
			w.model.set_lift(clampf((ht - 1.4) / 1.8, 0.0, 1.0))
			if ht - dt < 0.01 and Game.sfx:
				Game.sfx.play("pintle_servo", -10.0, 0.05, w.pos.distance_to(m.player.pos), 0.65)
	_pass_t -= dt
	if _pass_t <= 0.0 and not _pass.is_empty():
		_pass_t = 0.4
		_salutes()


func _board() -> void:
	if _boarded:
		return
	var all_in := true
	var skip: bool = m.embark != null and m.embark.skipped  # (Space / G: everyone else is aboard too)
	for bd in _boarders:
		if bd[4]:
			continue
		var wm: Wingman = bd[0]
		var fig: Node3D = bd[1]
		var tt: float = t - float(bd[2])
		if skip or not wm.alive or not wm.story_park:
			tt = RIDE + CLIMB + SEAL + 1.0
		var hatch := 1.0
		var lift := 1.0
		var fwd := Basis(Vector3.UP, wm.yaw) * Vector3(0, 0, -1)
		var mdl: MechModel = wm.model
		if Embark.variant == "b" and mdl.has_belly():
			if skip or not wm.alive or not wm.story_park:
				tt = BoardingB.E_DONE
			_board_b(bd, tt, fwd)
			if bd[4]:
				fig.visible = false
				wm.model.aim = Vector2(-0.3, 0.0)
				if _log:
					LogBatch.out("HANGAR %s aboard at %.1f s (boarding B)" % [wm.callsign, m.mission_t])
			else:
				all_in = false
			continue
		if tt < 0.0:
			pass
		elif tt < RIDE:
			lift = 1.0 - MechModel.servo_ease(tt / RIDE)
		elif tt < RIDE + CLIMB:
			lift = 0.0
		elif tt < RIDE + CLIMB + SEAL:
			lift = 0.0
			hatch = 1.0 - MechModel.servo_ease((tt - RIDE - CLIMB) / SEAL)
		else:
			hatch = 0.0
			lift = 0.0
			bd[4] = true
		mdl.set_hatch(hatch)
		mdl.set_lift(lift)
		if tt < 0.0:
			var foot := mdl.lift_point() + Game.origin
			var walk: float = bd[3]
			var k := clampf(1.0 + tt * FIG_WALK / maxf(walk, 0.01), 0.0, 1.0) if walk > 0.0 else 1.0
			var p := (foot + fwd * walk).lerp(foot, k)
			if walk > 0.0:
				p.y = Terrain.height(p.x, p.z) + (absf(sin(k * walk * 1.6)) * 0.08 if k > 0.0 and k < 1.0 else 0.0)
			_place(fig, p, -fwd)
		elif tt < RIDE:
			_place(fig, mdl.lift_point() + Game.origin, -fwd)
			fig.set("anim", "auto")
		elif tt < RIDE + CLIMB:
			var k := (tt - RIDE) / CLIMB
			var a := mdl.lift_point() + Game.origin
			var c := mdl.entry_point() + Game.origin
			_place(fig, a.lerp(c, k) + Vector3(0, sin(k * PI) * 0.6, 0), -fwd)
			fig.set("anim", "climb")
		else:
			fig.visible = false
		_sound(tt, wm)
		if bd[4]:
			fig.visible = false
			wm.model.aim = Vector2(-0.3, 0.0)
			if _log:
				LogBatch.out("HANGAR %s aboard at %.1f s" % [wm.callsign, m.mission_t])
		else:
			all_in = false
	if all_in:
		_boarded = true
		LogBatch.out("HANGAR all aboard at %.1f s (%d rookies, %s)" % [m.mission_t, _boarders.size(), "boarding B" if Embark.variant == "b" else "the lift"])
		for bd in _boarders:
			(bd[1] as Node).queue_free()  # (the figures are done with)
		_boarders.clear()


var _snd := {}


## A rookie's boarding B (BoardingB; the machine waits in its bay knelt and open, the cable down): walking up to the
## stirrup, then from their 'boarding' time (tt 0) the ride, the climb in, the belly shut, the seal, and the stand-up
## (done once it's up: the column waits for it).
func _board_b(bd: Array, tt: float, fwd: Vector3) -> void:
	var wm: Wingman = bd[0]
	var fig: Node3D = bd[1]
	var mdl: MechModel = wm.model
	var tb := BoardingB.E_CLIP.y + tt
	var st := BoardingB.state("open", 0.0)
	if tt >= 0.0:
		st = BoardingB.state("embark", tb)
		if tb < BoardingB.E_CLOSE.x:  # (waiting open: it stays so until the ride's done)
			st["doors"] = 1.0
			st["hatch"] = 1.0
			st["block"] = 1.0
	BoardingB.apply(mdl, st)
	if tb >= BoardingB.E_DONE:
		bd[4] = true
		return
	var d: float = wm.pos.distance_to(m.player.pos)
	if Game.sfx and tt >= 0.0 and not _snd.has(wm.callsign):
		_snd[wm.callsign] = true
		Game.sfx.play("pintle_servo", -12.0, 0.05, d, 1.1)  # (the winch)
	if Game.sfx and tb >= BoardingB.E_SEAL and not _snd.has(wm.callsign + "s"):
		_snd[wm.callsign + "s"] = true
		Game.sfx.play("latch", -8.0, 0.05, d, 0.75)
	if tt < 0.0:
		var foot := mdl.hoist_foot() + fwd * BoardingB.FIG_FWD + Game.origin
		var walk: float = bd[3]
		var k := clampf(1.0 + tt * FIG_WALK / maxf(walk, 0.01), 0.0, 1.0) if walk > 0.0 else 1.0
		var p := (foot + fwd * walk).lerp(foot, k)
		p.y = Terrain.height(p.x, p.z)
		_place(fig, p, -fwd)
		fig.set("anim", "auto")
		return
	var r: Variant = BoardingB.rider(mdl, st, "embark", tb, mdl.hoist_foot(), Vector3.ZERO)
	if r == null:
		fig.visible = false
		return
	var rd: Dictionary = r
	_place(fig, (rd["pos"] as Vector3) + Game.origin, rd["face"])
	fig.set("anim", String(rd["anim"]))
	fig.set("phase", float(rd.get("k", -1.0)))


func _sound(tt: float, wm: Wingman) -> void:
	if Game.sfx == null or tt < 0.0 or tt > RIDE + CLIMB + SEAL:
		return
	var d: float = wm.pos.distance_to(m.player.pos)
	if not _snd.has(wm.callsign):
		_snd[wm.callsign] = true
		Game.sfx.play("pintle_servo", -12.0, 0.05, d, 0.6)
	if tt >= RIDE + CLIMB + SEAL * 0.8 and not _snd.has(wm.callsign + "s"):
		_snd[wm.callsign + "s"] = true
		Game.sfx.play("latch", -8.0, 0.05, d, 0.75)


func _place(fig: Node3D, world: Vector3, facing: Vector3) -> void:
	fig.visible = true
	fig.position = world
	var f := Vector3(facing.x, 0, facing.z)
	if f.length() > 0.01:
		fig.basis = Basis.looking_at(f.normalized(), Vector3.UP)
	fig.reset_physics_interpolation()


func boarded() -> bool:
	return _boarded


## Everyone's down on their hardstand (or wherever they overshot to), feet on the ground.
func flight_down() -> bool:
	for wm in s.flight.values():
		var w: Wingman = wm
		if w.alive and w.story_post != Vector3.INF and (Vector2(w.pos.x - w.story_post.x, w.pos.z - w.story_post.z).length() > 30.0 or w.agl > 1.0):
			return false
	return true


## The walk-in's done: every machine in its bay, the player too.
func in_bays() -> bool:
	if not _player_clear():
		return false
	for w in _walkers:
		if w["wm"] != null and not w["done"] and (w["wm"] as Wingman).alive:
			return false
	return true


# --- the cues ---

func cue(what: String) -> void:
	var q := what.split(":")
	match String(q[0]):
		"doors":
			_door_to = 1.0
			if Game.sfx:
				Game.sfx.play("pintle_servo", -2.0, 0.02, at.distance_to(m.player.pos), 0.3, 200.0)
		"moveout":
			_make_walkers("out")
			_out_t = 0.0
			_door_to = 1.0
		"land":
			# Each to its own hardstand: walking and hopping in, then feet planted there.
			for cs in s.flight:
				var wm: Wingman = s.flight[cs]
				if _stands.has(cs) and wm.alive:
					wm.story_post = _stands[cs]
					wm.story_face = apron_yaw + PI
		"overshoot":
			# overshoot:<cs>:<m>: sails that far past its spot (on the way the flight came in).
			var cs := String(q[1]) if q.size() > 1 else ""
			if s.flight.has(cs) and _stands.has(cs):
				var dir: Vector3 = Basis(Vector3.UP, apron_yaw) * Vector3(0, 0, 1)
				s.flight[cs].story_post = _stands[cs] + dir * (float(q[2]) if q.size() > 2 else 250.0)
		"walkin":
			for wm in s.flight.values():
				(wm as Wingman).story_post = Vector3.INF
				(wm as Wingman).story_park = true
				(wm as Wingman).model.aim = Vector2(-0.3, 0.0)
			_make_walkers("in")
			_out_t = 0.0
		"hatches":
			for wm in s.flight.values():
				if not _opening.has(wm):
					_opening[wm] = 0.0
		_:
			push_warning("hangar: unknown cue %s" % what)


# --- the column ---

## The machine ahead of column place i is far enough on (or clear) for i to keep walking.
func _clear_ahead(i: int, pos: Vector3) -> bool:
	if i <= 0:
		return true
	var w: Dictionary = _walkers[i - 1]
	if w["done"]:
		return true
	var pp: Vector3 = m.player.pos if w["cs"] == "ME" else (w["wm"] as Wingman).pos
	if w["cs"] == "ME" and _player_clear():
		return true
	return Vector2(pp.x - pos.x, pp.z - pos.z).length() > SPACING


## The player is out of the column's way: out on the apron (going out), in its bay (coming in).
func _player_clear() -> bool:
	if _going == "out":
		return _local(m.player.pos).z < OUT_Z + 8.0
	var b: Vector3 = bay(hd, "ME")[0]
	return Vector2(m.player.pos.x - b.x, m.player.pos.z - b.z).length() < 12.0


## Has column place i stepped off yet?
func _stepped_off(i: int) -> bool:
	var w: Dictionary = _walkers[i]
	if w["done"]:
		return true
	var f: Vector3 = w["from"]
	if w["cs"] == "ME":
		return Vector2(m.player.pos.x - f.x, m.player.pos.z - f.z).length() > 14.0 or _player_clear()
	var p: Vector3 = (w["wm"] as Wingman).pos
	return w["started"] and Vector2(p.x - f.x, p.z - f.z).length() > 14.0


func _walk(w: Dictionary, dt: float) -> void:
	var wm: Wingman = w["wm"]
	if not wm.story_park or not wm.alive:
		w["done"] = true  # (the story has it now: the launch)
		return
	var i: int = w["i"]
	if not w["started"]:
		if _out_t < GO0 + (GO_GAP if _going == "out" else 1.2) * i or (i > 0 and not _stepped_off(i - 1)) or not _boarded:
			return
		w["started"] = true
	var path: Array = w["path"]
	var k: int = w["k"]
	var spd: float = w["spd"]
	var want: float
	var to := Vector3.ZERO
	if k < path.size():
		to = (path[k] as Vector3) - wm.pos
		to.y = 0.0
		want = atan2(-to.x, -to.z)
	else:
		want = float(w["yaw"])
	var err := wrapf(want - wm.yaw, -PI, PI)
	var go := k < path.size() and _clear_ahead(i, wm.pos)
	if absf(err) > 0.4 or k >= path.size():
		# Turning on the spot: a shuffle of the feet, no way on.
		wm.yaw += signf(err) * minf(TURN * dt, absf(err))
		spd = move_toward(spd, 0.0, 10.0 * dt)
		wm.model.stride += dt * 0.8 * (1.0 if absf(err) > 0.01 else 0.0)
		if k >= path.size() and absf(err) < 0.01:
			w["done"] = true
			wm.model.aim = Vector2.ZERO if _going == "out" else Vector2(-0.7, 0.0)
			if _going == "in" and not _opening.has(wm):
				_opening[wm] = 0.0  # home: hatch up, lift down
			if _log:
				LogBatch.out("HANGAR %s on its spot (%s) at %.1f s" % [wm.callsign, _going, m.mission_t])
	else:
		wm.yaw = lerp_angle(wm.yaw, want, minf(dt * 2.5, 1.0))
		spd = move_toward(spd, (WALK if _going == "out" else WALK * 1.25) if go else 0.0, (5.0 if go else 9.0) * dt)
	var d := to.length()
	if k < path.size():
		var step := minf(spd * dt, d)
		if d > 0.01:
			wm.pos += to / d * step
		if d - step < (1.0 if k == path.size() - 1 else 3.0):
			w["k"] = k + 1
	wm.model.stride += spd * dt / 7.0
	wm.model.grounded = true
	wm.pos.y = Terrain.height(wm.pos.x, wm.pos.z)
	wm.position = wm.pos
	wm.rotation = Vector3(0, wm.yaw, 0)
	w["spd"] = spd


## --auto=story "file": where the test pilot walks, and whether it may (its place in the column).
func file_step(p: PilotMech) -> Array:
	var w: Dictionary = {}
	for x in _walkers:
		if x["cs"] == "ME":
			w = x
	if w.is_empty():
		return [s._waypoint(), true]
	var path: Array = w["path"]
	_player_k = mini(_player_k, path.size() - 1)
	var tgt: Vector3 = path[_player_k]
	if _player_k < path.size() - 1 and Vector2(tgt.x - p.pos.x, tgt.z - p.pos.z).length() < 6.0:
		_player_k += 1
		tgt = path[_player_k]
	var i: int = w["i"]
	var go := _out_t >= GO0 + GO_GAP * i and (i == 0 or _stepped_off(i - 1)) and _clear_ahead(i, p.pos)
	if _player_clear():
		w["done"] = true
	return [tgt, go or w["done"]]


## --beat=<id> (tests): everyone aboard, doors open, the column gone (the story moves the flight).
func skip() -> void:
	t = 1000.0
	_board()
	_door_to = 1.0
	_door = 0.999
	_out_t = -1.0
	for w in _walkers:
		w["done"] = true


func _salutes() -> void:
	var tsf: Array[Vector3] = [m.player.pos]
	for wm in s.flight.values():
		tsf.append((wm as Wingman).pos)
	for j in _pass.size():
		var sp: Vector3 = _pass_spot[j]
		var near := false
		for q in tsf:
			if Vector2(q.x - sp.x, q.z - sp.z).length() < 45.0:
				near = true
				break
		_inf.set_pose(_pass[j], 11 if near else 0)


# --- test cameras (--basecam) ---

func _process(_dt: float) -> void:
	if _cam == "" or m == null or m.chase_cam == null:
		return
	var md := _cam
	if md == "tour":
		md = ["bays", "high", "door", "apron", "sky"][mini(int(m.mission_t / 10.0), 4)]
	var cam: Camera3D = m.chase_cam
	var o := Game.origin
	var eye: Vector3
	var look: Vector3
	if md.begins_with("rookie:"):  # --basecam=rookie:S2: close on that rookie's figure, boarding
		for bd in _boarders:
			var fig: Node3D = bd[1]
			if String((bd[0] as Wingman).callsign) == md.substr(7) and fig.visible:
				var c := fig.global_position + Vector3(0, 1.2, 0)
				m.chase_cam.global_position = c + fig.global_basis * Vector3(1.4, 0.5, -3.2)
				m.chase_cam.look_at(c)
				m.chase_cam.fov = 50.0
		return
	match md:
		"bays":
			eye = _w(Vector3(-12, 6, 4))
			look = _w(Vector3(16, 14, 60))
		"high":
			eye = _w(Vector3(-38, 35, 104))
			look = _w(Vector3(10, 4, 20))
		"door":
			eye = _w(Vector3(40, 12, -95))
			look = _w(Vector3(0, 14, 0))
		"apron":
			eye = _w(Vector3(-80, 26, -150))
			look = _w(Vector3(30, 4, -60))
		"spots":
			eye = _w(Vector3(150, 70, -330))
			look = _w(Vector3(0, 0, -200))
		_:
			eye = at + Vector3(250, 250, -390)
			look = at + Vector3(-190, 0, 110)
	cam.global_position = eye - o
	cam.look_at(look - o)
	cam.fov = 62.0
	if m.hud:
		m.hud.visible = false


# --- the base ---

func _build_base(rng: RandomNumberGenerator) -> void:
	var bd: Dictionary = hd.get("base", {})
	var b := MB.new()
	_kb = BaseKit.Batch.new()
	for pr in bd.get("props", []):
		_prop(b, pr, rng)
	# The hardstands, numbered by who lands there.
	var hs: Dictionary = hd.get("hardstands", {})
	for cs in hs:
		_prop(b, {"type": "hardstand", "at": hs[cs], "face": 180.0 - rad_to_deg(apron_yaw_of()), "n": _label(String(cs))}, rng)
	if not b.v.is_empty():
		add_child(_mesh(b.commit(), DM.material(), 5000.0))
	_kb.build(self)
	_inf = Infantry.new()
	var g := 0
	# The hangar crew: a pair by each TSF's feet (an officer pointing), a runner down each wall.
	for i in 8:
		var bl := bay_local(i)
		var side := signf(bl.x)
		for dz: float in [-6.5, 6.5]:
			var p := _w(Vector3(side * (BAY_X + 1.0) + rng.randf_range(-1.5, 1.5), 0, bl.z + dz))
			var face := _w(bl) - p
			_inf.add(g, p, atan2(-face.x, -face.z), 9 if rng.randf() < 0.25 else 0, rng.randf())
	for side: float in [-1.0, 1.0]:
		var p := _w(Vector3(side * (W * 0.5 - 4.0), 0, 8.0))
		var dir := bas * Vector3(0, 0, 1)
		_inf.add(g, p, atan2(-dir.x, -dir.z), 10, rng.randf(), L - 20.0)
	g += 1
	for sd in bd.get("soldiers", []):
		var c := _pt(sd)
		var n := int(sd.get("n", 4))
		var r := float(sd.get("r", 5.0))
		var pose := String(sd.get("pose", "idle"))
		var yaw := -deg_to_rad(float(sd.get("face", 0.0)))
		for k in n:
			var a := rng.randf() * TAU
			var p := c + Vector3(cos(a), 0, sin(a)) * r * sqrt(rng.randf()) if n > 1 else c
			var ps := pose
			if pose == "mix":
				ps = ["idle", "idle", "point", "load", "idle"][rng.randi() % 5]
			var y := yaw + rng.randf_range(-0.5, 0.5) if sd.has("face") else rng.randf() * TAU
			var idx: int = _inf.add(g, p, y, int(POSES.get(ps, 0)), rng.randf(), float(sd.get("run", 0.0)) if ps == "walk" else 0.0)
			if pose == "pass":
				_pass.append(idx)
				_pass_spot.append(p)
		g += 1
	_inf.commit(self)


## The apron's heading (before _place_flight has run).
func apron_yaw_of() -> float:
	var base: Vector3 = s.pt(hd.get("apron", "pad"))
	var head: Vector3 = s.pt(hd.get("apron_heading", "runway_n"))
	return atan2(-(head - base).x, -(head - base).z)


func _pt(d: Dictionary) -> Vector3:
	var a = d.get("at", [0.0, 0.0])
	if a is String:
		return s.pt(a)
	return _xz(a)


func _prop(b: MB, pr: Dictionary, rng: RandomNumberGenerator) -> void:
	var ty := String(pr.get("type", ""))
	var p := _pt(pr) if pr.has("at") else Vector3.ZERO
	var yaw := -deg_to_rad(float(pr.get("face", 0.0)))
	var xf := Transform3D(Basis(Vector3.UP, yaw), p)
	var solids: Array = []
	if BM.prop(MB.new() if BaseKit.prop(_kb, ty, pr, p, yaw) else b, ty, pr, p, yaw, rng, solids):  # (the kit's model, or the old one)
		for box in solids:
			Game.props.solids.append(box)
		return
	match ty:
		"command":
			_merge(b, DM.command_post()[0], xf)
			DM.radio_mast(b, Transform3D(xf.basis, xf * Vector3(6.5, 0, -1.5)), float(pr.get("h", 16.0)))
			b.bag_ring(p, 10.0, 1.2, yaw - 2.3, yaw + 2.3, rng, 0.7)
		"ammo":
			_merge(b, DM.ammo_dump()[0], xf)
			b.bag_ring(p, 8.5, 1.4, 0.0, TAU * 0.85, rng, 0.8)
		"autocannon":
			var parts := DM.autocannon()
			_merge(b, parts[0], xf)
			var elev := deg_to_rad(float(pr.get("elev", 20.0)))
			_merge(b, parts[1], Transform3D(xf.basis * Basis(Vector3.RIGHT, elev), xf * Vector3(0, 1.05, 0)))
		"searchlight":
			# On a tall steel tower, the lamp housing up top.
			var h := float(pr.get("h", 12.0))
			for c: Vector3 in [Vector3(-1.4, 0, -1.4), Vector3(1.4, 0, -1.4), Vector3(1.4, 0, 1.4), Vector3(-1.4, 0, 1.4)]:
				b.beam(xf * c, xf * (c * 0.6 + Vector3(0, h, 0)), 0.16, BM.STEEL)
			for y: float in [h * 0.33, h * 0.66]:
				b.beam(xf * Vector3(-1.2, y, -1.2), xf * Vector3(1.2, y, 1.2), 0.07, BM.STEEL)
			DM.searchlight(b, Transform3D(xf.basis, xf * Vector3(0, h - 4.2, 0)))
		"mast":
			DM.radio_mast(b, xf, float(pr.get("h", 14.0)))
		"crates":
			DM.crates(b, xf, rng)
			DM.crates(b, Transform3D(xf.basis, xf * Vector3(2.6, 0, 1.2)), rng)
		"bags":
			var e: Array = pr.get("to", [p.x, p.z])
			b.bag_wall(p, _xz(e), float(pr.get("h", 1.3)), rng, 0.7)
		"bag_ring":
			b.bag_ring(p, float(pr.get("r", 4.0)), float(pr.get("h", 1.3)), deg_to_rad(float(pr.get("a0", 0.0))), deg_to_rad(float(pr.get("a1", 360.0))), rng, 0.7)
		"tent":
			var col := DM.OLIVE.lightened(rng.randf_range(0.0, 0.08))
			var hl := 3.0
			var hwd := 2.4
			var ht := 2.6
			var r0 := xf * Vector3(0, ht, -hl)
			var r1 := xf * Vector3(0, ht, hl)
			for sd: float in [-1.0, 1.0]:
				b.quad_auto(xf * Vector3(sd * hwd, 0, -hl), r0, r1, xf * Vector3(sd * hwd, 0, hl), col if sd < 0.0 else col.darkened(0.1), xf.basis * Vector3(sd, 0.6, 0))
			for ez: float in [-hl, hl]:
				b.tri(xf * Vector3(-hwd, 0, ez), xf * Vector3(hwd, 0, ez), xf * Vector3(0, ht, ez), col.darkened(0.15), xf.basis * Vector3(0, 0, signf(ez)))
		"gate":
			# Facing out: posts either side of a 10 m gap, a red and white boom, the guard booth.
			for sd: float in [-1.0, 1.0]:
				b.block(xf * Vector3(sd * 5.6, 0, 0), yaw, Vector3(1.0, 3.0, 1.0), DM.CONCRETE)
				b.bag_wall(xf * Vector3(sd * 7.0, 0, -2.5), xf * Vector3(sd * 11.0, 0, -2.5), 1.3, rng, 0.7)
			for k in 10:
				var a := xf * Vector3(-5.2 + k * 1.04, 1.15, 0)
				b.beam(a, a + xf.basis * Vector3(1.04, 0, 0), 0.2, Color(0.8, 0.12, 0.1) if k % 2 == 0 else DM.SIGN_WHITE)
			var bp := xf * Vector3(8.5, 0, 3.5)
			b.block(bp, yaw, Vector3(2.8, 2.6, 2.8), DM.CONCRETE)
			b.box(Transform3D(xf.basis, bp + Vector3(0, 1.8, 0)), Vector3(2.9, 0.7, 2.9), Color(0.2, 0.28, 0.32))
			b.block(bp + Vector3(0, 2.6, 0), yaw, Vector3(3.4, 0.3, 3.4), DM.OLIVE)
			Game.props.solids.append(AABB(bp - Vector3(1.5, 1.0, 1.5), Vector3(3.0, 4.0, 3.0)))
		_:
			push_warning("hangar: unknown base prop %s" % ty)


## Bake a committed mesh into the merged one, transformed.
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
