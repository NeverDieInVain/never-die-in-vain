class_name PauldronRack
extends RefCounted
## PAULDRON (SHOULDER) RACKS (list item 32, 0.7.10: docs/MODDING.md "Projectiles, missiles and racks"). A missile rack on each
## shoulder's armour, a slot a mod turns on: no machine has one until something declares where they go.
##
##   - The MACHINE says where: "pauldron_mounts" in its data/tsf_stats/<id>.json (the built-in machines: a mod's patch file
##     patches/<mod id>/data/tsf_stats/<id>.json adds it) or in a custom TSF's tsf.json: up to two, one a shoulder,
##       [{"side": "right", "offset": [x, y, z], "rot": [x, y, z]}, {"side": "left", ...}]
##     the offset in metres from the shoulder's pivot (the pauldron's: it swings with the arm), "rot" degrees; the rack's
##     missiles leave along its -Z.
##   - The RACK is an Equipment item, data/equipment/racks/<id>.json: "name", "model" (a res:// scene or mesh), "missiles" a
##     rack, "salvo" (missiles a press), "salvo_gap" (s between them), "muzzle" (where they leave, the model's frame) and its
##     "projectile" (ProjectileKind: a "missile", or "explosive" for unguided rockets). Livery "rack" carries the pick.
##     The model's own missiles, if its scene names them "Missile1" .. "Missile<missiles>" (in the order they go): each leaves
##     from its own place and is hidden as it goes, all shown again at a refill (the player's machine; others' stay loaded).
##   - FIRING: the RACK SALVO key (KeyBinds "rack_fire"). A missile rack: held, its seeker locks what's in its cone
##     (MissileLock: the rack's "lock" block); let go, the salvo, one missile a lock, the extras cycling over them (the
##     salvo is "salvo" missiles, or one a lock when it has more); let go with no lock yet (a tap), at what the reticle's on
##     (ProjectilePass.acquire), as before. Rockets ("explosive"): a press, a salvo, at once.
##     The racks refill only in a RELOADING FRAME (Resupply._apply_local: a "frame" restock), never on their own.
## Weapons owns one (Weapons.pauldron) for the player's machine; the model's racks are hung on its pauldrons by MechV3.build_v3
## (fit_model) for every machine, the player's, the wing's and the other players' alike (their livery carries the rack).

const MOUNTS_MAX := 2
const OFFSET_MAX := 10.0
const SIDES := ["left", "right"]

static var _mounts := {}  # base machine id -> its mounts (parse_mounts), read once
static var _log := "--pjlog" in OS.get_cmdline_user_args()  # (tests: each salvo and refill)

var w  # (Weapons: untyped, so this file and weapons.gd don't wait on each other to compile)
var model: MechModel
const AI_LEAN := 0.35
var aim_at := Vector3.INF  # (an AI pilot's unguided rockets: at this)
var who = null  # (an AI pilot's racks: its Wingman, WingMissiles fires them; null: the player's)
var id := ""
var pk: ProjectileKind
var nodes: Array = []  # the racks drawn on the model (Node3D), mounts' order
var muzzle := Vector3.ZERO
var per := 4
var cap := 8
var left := 8
var salvo := 2
var gap := 0.2
var _queue := 0
var _k := 0  # (the salvo's missile now: its target _targets[_k % size])
var _t := 0.0
var _next := 0
var _targets: Array = []
var _auto_was := false
var _held_was := false  # (the key held last tick: a missile rack arms on the press and fires on the release)
var _cells: Array = []  # per rack: its scene's own missiles, "Missile1" .. "Missile<missiles>" (Node3D; [] for none): drawn loaded
var _used := PackedInt32Array()  # per rack: how many of its missiles are gone (hidden) since the last refill
var _txt := ""
var _txt_key := -1


## A machine's mounts: [[side (0 left, 1 right), Transform3D on that pauldron's pivot], ...]; [] for none (no rack slot).
static func mounts_of(style: String, custom := "") -> Array:
	if custom != "" and TsfCustom.has(custom):
		var own = TsfCustom.entry(custom).get("pauldron_mounts", null)
		if own is Array and not (own as Array).is_empty():
			return own
	if _mounts.has(style):
		return _mounts[style]
	var out: Array = []
	var p := "res://data/tsf_stats/%s.json" % style.validate_filename()
	if FileAccess.file_exists(p):
		var d = Mods.read_json(p)
		if d is Dictionary and (d as Dictionary).has("pauldron_mounts"):
			var notes: Array = []
			out = parse_mounts(d["pauldron_mounts"], notes)
			for n in notes:
				TsfStats._note(p, str(n), "pauldron_mounts")
	_mounts[style] = out
	return out


## "pauldron_mounts" read and checked (TsfCustom.register too): each bad one left out with a line in `notes`.
static func parse_mounts(v, notes: Array) -> Array:
	if v == null:
		return []
	if not v is Array:
		notes.append("\"pauldron_mounts\" must be a list: left out")
		return []
	var out: Array = []
	for e in v:
		if out.size() >= MOUNTS_MAX:
			notes.append("\"pauldron_mounts\": two at most, one a shoulder: the rest left out")
			break
		if not e is Dictionary:
			notes.append("\"pauldron_mounts\": each must be an object: one left out")
			continue
		var side := SIDES.find(String(e.get("side", "")) if e.get("side", "") is String else "")
		if side < 0:
			notes.append("\"pauldron_mounts\": \"side\" must be \"left\" or \"right\": one left out")
			continue
		if out.any(func(m): return int(m[0]) == side):
			notes.append("\"pauldron_mounts\": one a shoulder: a second %s left out" % SIDES[side])
			continue
		var off = _vec(e.get("offset", [0, 0, 0]), OFFSET_MAX)
		var rot = _vec(e.get("rot", [0, 0, 0]), 360.0)
		if off == null or rot == null:
			notes.append("\"pauldron_mounts\": \"offset\" (metres, within %d) and \"rot\" (degrees) must be [x, y, z]: one left out" % int(OFFSET_MAX))
			continue
		var r: Vector3 = rot
		out.append([side, Transform3D(Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z))), off)])
	return out


static func _vec(v, most: float) -> Variant:
	if not v is Array or (v as Array).size() != 3:
		return null
	var out := Vector3.ZERO
	for i in 3:
		if not (v[i] is float or v[i] is int) or not is_finite(float(v[i])) or absf(float(v[i])) > most:
			return null
		out[i] = float(v[i])
	return out


## Can this machine carry racks at all (the hangar's slot)?
static func fits(style: String, custom := "") -> bool:
	return not mounts_of(style, custom).is_empty() and not Equipment.ids("racks").is_empty()


## The livery's racks hung on the model's pauldrons (MechV3.build_v3; nothing without mounts or a rack).
static func fit_model(m: MechModel) -> void:
	var rid := String(m.livery.get("rack", ""))
	if rid == "":
		return
	var it := Equipment.item("racks", rid)
	var pads: Array = m.style_state.get("v3_pads", [])
	var mounts := mounts_of(m.style, m.custom)
	if it.is_empty() or pads.size() < 2 or mounts.is_empty():
		return
	var res = load(String(it["model"]))
	var made: Array = []
	for mt: Array in mounts:
		if not pads[int(mt[0])] is Node3D:
			continue  # (a machine with no pauldron that side)
		var n := _instance(res)
		if n == null:
			print("EQUIPMENT: racks/%s: its model %s is neither a scene nor a mesh: not drawn" % [rid, it["model"]])
			return
		n.name = "PauldronRack%d" % int(mt[0])
		(pads[int(mt[0])] as Node3D).add_child(n)
		n.transform = mt[1]
		made.append(n)
	if not made.is_empty():
		m.style_state["racks_p"] = made


static func _instance(res) -> Node3D:
	if res is PackedScene:
		var n: Node = (res as PackedScene).instantiate()
		if n is Node3D:
			return n
		var holder := Node3D.new()
		holder.add_child(n)
		return holder
	if res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res
		return mi
	return null


## The player's racks as fitted on `m` (null: none fitted, or this machine has no mounts).
static func make(weapons, m: MechModel) -> PauldronRack:
	if m == null or not m.style_state.has("racks_p"):
		return null
	var it := Equipment.item("racks", String(m.livery.get("rack", "")))
	if it.is_empty():
		return null
	var r := PauldronRack.new()
	r.w = weapons
	r.model = m
	r.id = String(it["id"])
	r.pk = it["pj"]
	r.nodes = m.style_state["racks_p"]
	r.muzzle = it["muzzle"]
	r.per = int(it["missiles"])
	r.cap = r.per * r.nodes.size()
	r.left = 0 if "--rack-drain" in OS.get_cmdline_user_args() else r.cap  # (tests: empty from the launch, for a RELOADING FRAME to fill)
	r.salvo = int(it["salvo"])
	r.gap = float(it["gap"])
	for n in r.nodes:
		var row: Array = []
		if is_instance_valid(n):
			for i in r.per:
				var c := (n as Node).find_child("Missile%d" % (i + 1), true, false)
				if not c is Node3D:
					break
				row.append(c)
		r._cells.append(row)
	r._used.resize(r.nodes.size())
	r._load(r.left > 0)
	print("RACK %s: %d x %d %s, salvo %d, %d drawn on the racks" % [r.id, r.nodes.size(), r.per, ProjectileKind.KINDS[r.pk.kind], r.salvo, r._drawn()])
	return r


## One tick (Weapons.update): a press of RACK SALVO starts a salvo; its missiles leave a gap apart, the racks in turn.
## `can`: the machine may fire now (in it, standing, no friendly in the line).
func tick(dt: float, can: bool) -> void:
	var p: PilotMech = w.player
	var auto := bool(p.auto.get("rack_fire", false))
	var pressed: bool = (p.input_enabled and Input.is_action_just_pressed("rack_fire")) or (auto and not _auto_was)
	var held: bool = (p.input_enabled and Input.is_action_pressed("rack_fire")) or auto
	_auto_was = auto
	var released := _held_was and not held
	_held_was = held
	if pk.kind == ProjectileKind.MISSILE:
		# (MissileLock: the press arms the seeker, the release fires the salvo at the locks)
		if pressed and _queue == 0:
			if left <= 0 or not can:
				_click()
			else:
				w.missile_lock_get().press(MissileLock.SRC_RACK, pk, pk.lock, mini(salvo, left))
		elif released and w.missile_lock != null and w.missile_lock.holds(MissileLock.SRC_RACK):
			var locks: Array = w.missile_lock.release(MissileLock.SRC_RACK)
			if left <= 0 or not can or _queue > 0:
				_click()
			else:
				_queue = mini(maxi(salvo, locks.size()), left)
				_k = 0
				_t = 0.0
				_targets = locks if not locks.is_empty() else w.projectiles().acquire(w.aim_from(), w.aim_dir(), pk, _queue)
				if _log:
					LogBatch.out("RACK SALVO %d at %d locks" % [_queue, locks.size()])
	elif pressed and _queue == 0:
		if left <= 0 or not can:
			_click()
		else:
			_queue = mini(salvo, left)
			_k = 0
			_t = 0.0
			_targets = []
	if _queue <= 0:
		return
	_t -= dt
	if _t > 0.0:
		return
	if not can:
		_queue = 0
		return
	if not _fire_one(_k):
		_queue = 0  # (the caps: 12 of my missiles in flight; this one stays on the rack)
		return
	_k += 1
	_queue -= 1
	left -= 1
	if _log:
		LogBatch.out("RACK FIRED %d left, %d drawn on the racks" % [left, _drawn()])
	_t = gap


func _click() -> void:
	if w.sfx:
		w.sfx.play("latch", -20.0, 0.05, 0.0, 2.5)  # (empty, or held: a dry click)


func _fire_one(k: int) -> bool:
	var p = who if who != null else w.player
	var pj: ProjectilePass = w.projectiles()
	if pk.kind == ProjectileKind.MISSILE and not pj.can_launch(who != null):
		return false
	var ri := _next % nodes.size()
	var n: Node3D = nodes[ri]
	_next += 1
	var cell: Node3D = null  # (the rack's own missile this one is: it leaves from there, and is hidden)
	var row: Array = _cells[ri]
	if _used[ri] < row.size() and is_instance_valid(row[_used[ri]]):
		cell = row[_used[ri]]
	_used[ri] += 1
	var from: Vector3
	var dir: Vector3
	if is_instance_valid(n) and n.is_inside_tree():
		var g := n.global_transform
		from = (cell.global_position if cell != null and cell.is_inside_tree() else g * muzzle) + Game.origin
		dir = -g.basis.z.normalized()
	else:
		var hb: Basis = who.hull_basis() if who != null else p.basis()
		from = (who.pos if who != null else p.origin()) + hb * Vector3(4.0 if _next % 2 == 0 else -4.0, 13.5, 0.5)
		dir = hb * Vector3.FORWARD
	if cell != null:
		cell.visible = false
	if pk.kind == ProjectileKind.MISSILE:
		pj.launch(pk, from, dir * pk.launch_speed + p.vel, 0.0, ProjectilePass.SRC_RACK, _targets[k % _targets.size()], p.slot)
	else:
		var sp := pk.speed if pk.speed > 0.0 else 250.0
		if who != null and aim_at.is_finite():  # (an AI pilot leans its machine to bring them on: AI_LEAN off the racks' line at most)
			var to := aim_at - from
			to.y += 0.5 * 9.8 * pk.gravity * pow(to.length() / sp, 2.0)
			var off := dir.angle_to(to)
			dir = to.normalized() if off <= AI_LEAN else dir.slerp(to.normalized(), AI_LEAN / off).normalized()
		pj.fire_rack_round(pk, from, w.launch(dir, p.vel, sp), p.slot)
	if w.sfx:
		w.sfx.play("cannon", -9.0, 0.1, w.player.pos.distance_to(from) if who != null and w.player != null else 0.0, 1.6)
	Game.add_stat(p.slot, "shots", 1)
	return true


## The racks filled (a RELOADING FRAME's restock).
func refill() -> void:
	if _log:
		LogBatch.out("RACK REFILL %d -> %d" % [left, cap])
	left = cap
	_next = 0
	_load(true)
	if _log:
		LogBatch.out("RACK REFILLED: %d drawn on the racks" % _drawn())


## Every rack's own missiles shown (loaded) or hidden (empty); the count of gone ones to match.
func _load(full: bool) -> void:
	for ri in _cells.size():
		_used[ri] = 0 if full else per
		for c in _cells[ri]:
			if is_instance_valid(c):
				(c as Node3D).visible = full


func _drawn() -> int:  # (--pjlog: the rack missiles shown)
	var n := 0
	for row in _cells:
		for c in row:
			n += 1 if is_instance_valid(c) and (c as Node3D).visible else 0
	return n


func short() -> bool:
	return left < cap


## The HUD's line: "MSL RACK 6 / 8   [`] SALVO".
func hud_text() -> String:
	var k := left * 1000 + KeyBinds.version
	if k != _txt_key:
		_txt_key = k
		_txt = "%s %d / %d   [%s] SALVO" % ["MSL RACK" if pk.kind == ProjectileKind.MISSILE else "RKT RACK", left, cap, KeyBinds.short("rack_fire")]
	return _txt
