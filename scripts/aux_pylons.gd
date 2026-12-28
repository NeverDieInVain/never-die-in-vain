class_name AuxPylons
extends RefCounted
## THE EXTRA PYLON ARMS (0.7.10; the Developer 2026-12-21: "a 4 pylon framework for the advanced TSFs ... the extra 2 arms ...
## modularity for FCS (autoaim) for each arm", "add flexibility for both options, so a player can deploy 2 forward and have 2 on
## autoaim firing all around", "for future use"). A second pair of gun arms a machine's data turns on: no machine has them until
## its data says where they hang (the game's own machines don't; a mod's patch or a custom TSF does). The shoulder pair stays as it
## is (Weapons' pintles, PINTLE AUTO): these are their own system, as the pauldron racks are (PauldronRack).
##
##   - The MACHINE says where: "aux_pylons" in its data/tsf_stats/<id>.json (a built-in machine: a mod's patch file adds it) or a
##     custom TSF's tsf.json: up to two, one a side (parse_mounts). Each hangs off the torso (or the hips) at "offset" / "rot", a
##     mast "reach" long on a hinge that swings "stow_deg" back to stow; the gun on a turret at its tip turns "yaw" / "pitch"
##     (degrees, [min, max]) round the mount's forward (-Z); "fcs" names its PylonFcs profile; "model" a res:// scene or mesh for
##     the mast in place of the plain one.
##   - The LOAD (Livery "aux_pylons": [left, right]): "same" (the default: what the shoulder pylon that side carries; a sword's or
##     an empty one's: the 87-P), "t87" (the AC Type 87-P), "ac57" (the 57 mm), "empty", or a registry gun's id that can ride a
##     pylon (Equipment.pylon_ok: THE PYLON GUNS' "pylon" block places it). The hangar's EXTRA LEFT / RIGHT PYLON.
##   - TWO MODES for the pair (Weapons.aux_mode; the EXTRA PYLONS key, KeyBinds "aux_auto", - by default):
##       AUTO (the default): out whenever the machine is up, whatever T says; each arm picks, lays on and fires at its own targets
##         all round within its arcs, by its own FCS profile (PylonFcs: PINTLE AUTO's rule and numbers), split over two targets.
##       FORWARD: out with the shoulder pylons (T); laid on the reticle within their arcs and fired on the pylons' triggers (each
##         its own side's: Weapons.pintle_hand's). So the shoulder pair forward and these on AUTO all round, or PINTLE AUTO (3) on
##         the shoulder pair and these forward on the triggers, or all four either way.
##   - Their own rounds (Weapons.shoot_aux): the gun's numbers, its own magazines (refilled in a RELOADING FRAME, as the racks).
##     A gun's "projectile" isn't used on an extra arm yet (the shot wire has no room for a fifth source): its plain round.
##   - Other players see the arms built from the livery, out while the shoulder pylons are or a round came off one, the gun turned
##     to its last round (hear: no protocol change). The AI wing's machines carry them stowed (it doesn't fire them).
## Tests: --auxlog (each pick, mode change and a line a second; AUX HEARD: another player's arm as it's seen here, a line a second); --aux-mode=fwd; --aux-live (an automated run's guns live).

const MOUNTS_MAX := 2
const SIDES := ["left", "right"]
const PARTS := ["torso", "hips"]
const OFFSET_MAX := 10.0
const LOADS := ["same", "t87", "ac57", "empty"]
const REACH := [2.5, 0.5, 8.0]  # m: the mast, [the game's, min, max]
const STOW := [150.0, 0.0, 180.0]  # deg the mast swings back to stow
const YAW := Vector2(-150.0, 150.0)  # deg either way of the mount's forward (the most: -180 .. 180)
const PITCH := Vector2(-20.0, 70.0)  # deg down / up (the most: -90 .. 90)
const SWING_S := 1.2  # s stowed -> out
const FWD_SLEW := 180.0  # deg/s FORWARD lays on the reticle
const FWD_ON := 3.0  # deg: FORWARD fires when its bore is this near the reticle's point
const HEAR_R := 8.0  # m: a round this near where an extra arm fires from may be its own (hear)
const HEAR_S := 3.0  # s another player's arm stays out and turned after a round heard off it
const MAST_W := 0.45

static var _mounts := {}  # base machine id -> its mounts, read once
static var watch := {}  # slot -> MechModel: other players' machines (RemotePilot), their rounds heard off the arms (hear)
static var _log := "--auxlog" in OS.get_cmdline_user_args()
static var _live_test := "--aux-live" in OS.get_cmdline_user_args()  # (tests: an automated run's guns live, no trigger held)

var w  # Weapons (untyped: this file and weapons.gd don't wait on each other to compile)
var model: MechModel
var arms: Array = []  # model.style_state["aux"]: per arm {side, mount, base, swing, seat, yaw_n, pitch_n, yoke, barrel, kind, mod, k, y, p, flash}
var guns: Array = []  # per arm: its gun (Weapons' entry; {} for an empty arm)
var prof: Array = []  # per arm: its FCS profile
var tgt: Array = []  # per arm: its AUTO target ({}: none)
var lay: Array = []  # per arm: the lay (world direction; ZERO: none)
var react := PackedFloat32Array()
var lost := PackedFloat32Array()
var firing: Array = []  # per arm: fired this tick
var _why: Array = ["", ""]  # (tests, --auxlog: why each arm held last tick)
var _scan_t := 0.0
var _log_t := 0.0


# --- the machine's mounts ---

## A machine's mounts (parse_mounts' dictionaries); [] for none.
static func mounts_of(style: String, custom := "") -> Array:
	if custom != "" and TsfCustom.has(custom):
		var own = TsfCustom.entry(custom).get("aux_pylons", null)
		if own is Array and not (own as Array).is_empty():
			return own
	if _mounts.has(style):
		return _mounts[style]
	var out: Array = []
	var d = TsfStats._file(style)
	if d is Dictionary and (d as Dictionary).has("aux_pylons"):
		var notes: Array = []
		out = parse_mounts(d["aux_pylons"], notes)
		for n in notes:
			TsfStats._note(TsfStats._path(style), str(n), "aux_pylons")
	_mounts[style] = out
	return out


## Can this machine carry extra arms (the hangar's rows)?
static func fits(style: String, custom := "") -> bool:
	return not mounts_of(style, custom).is_empty()


## "aux_pylons" read and checked (TsfCustom.register too): each bad one left out, a bad value to the game's, a line each in `notes`.
static func parse_mounts(v, notes: Array) -> Array:
	if v == null:
		return []
	if not v is Array:
		notes.append("\"aux_pylons\" must be a list: left out")
		return []
	var out: Array = []
	for e in v:
		if out.size() >= MOUNTS_MAX:
			notes.append("\"aux_pylons\": two at most, one a side: the rest left out")
			break
		if not e is Dictionary:
			notes.append("\"aux_pylons\": each must be an object: one left out")
			continue
		var side := SIDES.find(String(e.get("side", "")) if e.get("side", "") is String else "")
		if side < 0:
			notes.append("\"aux_pylons\": \"side\" must be \"left\" or \"right\": one left out")
			continue
		if out.any(func(m): return int(m["side"]) == side):
			notes.append("\"aux_pylons\": one a side: a second %s left out" % SIDES[side])
			continue
		var off = PauldronRack._vec(e.get("offset", [0, 0, 0]), OFFSET_MAX)
		var rot = PauldronRack._vec(e.get("rot", [0, 0, 0]), 360.0)
		if off == null or rot == null:
			notes.append("\"aux_pylons\": \"offset\" (metres, within %d) and \"rot\" (degrees) must be [x, y, z]: one left out" % int(OFFSET_MAX))
			continue
		var part := String(e.get("part", "torso")) if e.get("part", "torso") is String else ""
		if not part in PARTS:
			notes.append("\"aux_pylons\": \"part\" must be \"torso\" or \"hips\": the torso")
			part = "torso"
		var r: Vector3 = rot
		var m := {"side": side, "part": part, "xf": Transform3D(Basis.from_euler(r * (PI / 180.0)), off),
			"reach": _num(e, "reach", REACH, notes), "stow": _num(e, "stow_deg", STOW, notes),
			"yaw": _arc(e, "yaw", YAW, Vector2(-180.0, 180.0), notes), "pitch": _arc(e, "pitch", PITCH, Vector2(-90.0, 90.0), notes),
			"fcs": String(e.get("fcs", PylonFcs.STANDARD)).substr(0, 40) if e.get("fcs", "") is String else PylonFcs.STANDARD, "model": ""}
		var mp = e.get("model", "")
		if mp is String and mp != "":
			if String(mp).begins_with("res://") and ResourceLoader.exists(String(mp)):
				m["model"] = String(mp)
			else:
				notes.append("\"aux_pylons\": \"model\" must be a res:// scene or mesh that exists: the plain mast")
		out.append(m)
	return out


static func _num(e: Dictionary, key: String, lim: Array, notes: Array) -> float:
	var v = e.get(key, null)
	if v == null:
		return float(lim[0])
	if not (v is float or v is int) or not is_finite(float(v)):
		notes.append("\"aux_pylons\": \"%s\" must be a number: %s" % [key, lim[0]])
		return float(lim[0])
	var n := clampf(float(v), float(lim[1]), float(lim[2]))
	if n != float(v):
		notes.append("\"aux_pylons\": \"%s\" %s -> %s (%s to %s)" % [key, v, n, lim[1], lim[2]])
	return n


static func _arc(e: Dictionary, key: String, std: Vector2, most: Vector2, notes: Array) -> Vector2:
	var v = e.get(key, null)
	if v == null:
		return std
	if not v is Array or (v as Array).size() != 2 or not ((v[0] is float or v[0] is int) and (v[1] is float or v[1] is int)) or float(v[0]) > float(v[1]):
		notes.append("\"aux_pylons\": \"%s\" must be [min, max] degrees: [%s, %s]" % [key, std.x, std.y])
		return std
	return Vector2(clampf(float(v[0]), most.x, most.y), clampf(float(v[1]), most.x, most.y))


# --- the load ---

## "aux_pylons" as Livery.normalize keeps it: [left, right], each LOADS' or a gun that can ride a pylon (never a path: NET_RULES 3);
## [] when both are "same" (the default).
static func clean_loads(v) -> Array:
	if not v is Array or (v as Array).size() != 2:
		return []
	var out := ["same", "same"]
	for i in 2:
		var s := String(v[i]).substr(0, 40) if v[i] is String else ""
		if s in LOADS or (s != "" and Equipment.pylon_ok(s)):
			out[i] = s
	return out if out != ["same", "same"] else []


## The livery's load for arm `side` as it's built and fired: [kind ("t87", "ac57", "none"), a registry gun's id ("" the game's)].
static func load_of(liv: Dictionary, side: int) -> Array:
	var ax = liv.get("aux_pylons", null)
	var s := String(ax[side]) if ax is Array and (ax as Array).size() == 2 else "same"
	if s == "same":
		var ps := Livery.pylon_side(String(liv.get("pintle", Livery.PINTLE_DEFAULT)), side)
		if ps == "ac57":
			return ["ac57", ""]
		return ["t87", Livery.pylon_gun(liv, side) if ps == "t87" else ""]
	if s == "empty":
		return ["none", ""]
	if s in ["t87", "ac57"]:
		return [s, ""]
	return ["t87", s if Equipment.pylon_ok(s) else ""]


## The hangar's words for a load.
static func load_name(s: String) -> String:
	match s:
		"same":
			return "AS THE SHOULDER PYLON"
		"t87":
			return "AC TYPE 87-P"
		"ac57":
			return "57 MM AUTOCANNON"
		"empty":
			return "EMPTY"
	return String(Equipment.gun(s).get("name", s)).to_upper()


# --- the model ---

## The livery's arms built on the model (MechV3.build_v3, every machine: the player's, the wing's, other players'); nothing without
## mounts. style_state["aux"]: the arms.
static func fit_model(m: MechModel) -> void:
	var mounts := mounts_of(m.style, m.custom)
	if mounts.is_empty():
		return
	var mats := Livery.materials(m.livery)
	var made: Array = []
	for mt: Dictionary in mounts:
		var parent: Node3D = m.hips if String(mt["part"]) == "hips" else m.torso
		if parent == null:
			continue
		var side := int(mt["side"])
		var ld := load_of(m.livery, side)
		var base := Node3D.new()
		base.name = "AuxPylon%d" % side
		parent.add_child(base)
		base.transform = mt["xf"]
		var swing := Node3D.new()
		swing.name = "swing"
		base.add_child(swing)
		var reach := float(mt["reach"])
		if String(mt["model"]) != "":
			var n := PauldronRack._instance(load(String(mt["model"])))
			if n != null:
				swing.add_child(n)
		else:
			var hinge := MeshInstance3D.new()
			var cy := CylinderMesh.new()
			cy.top_radius = MAST_W * 0.8
			cy.bottom_radius = MAST_W * 0.8
			cy.height = MAST_W * 2.2
			hinge.mesh = cy
			hinge.material_override = mats["dk"]
			hinge.rotation = Vector3(0, 0, PI * 0.5)
			swing.add_child(hinge)
			var mast := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = Vector3(MAST_W, reach, MAST_W * 1.2)
			mast.mesh = bx
			mast.material_override = mats["fr"]
			mast.position = Vector3(0, reach * 0.5, 0)
			swing.add_child(mast)
			var cap := MeshInstance3D.new()
			var cb := BoxMesh.new()
			cb.size = Vector3(MAST_W * 1.6, MAST_W * 0.6, MAST_W * 1.6)
			cap.mesh = cb
			cap.material_override = mats["dk"]
			cap.position = Vector3(0, reach, 0)
			swing.add_child(cap)
		var seat := Node3D.new()
		seat.name = "seat"
		seat.position = Vector3(0, reach + MAST_W * 0.3, 0)
		swing.add_child(seat)
		var yn := Node3D.new()
		yn.name = "yaw"
		seat.add_child(yn)
		var pn := Node3D.new()
		pn.name = "pitch"
		yn.add_child(pn)
		var arm := {"side": side, "mount": mt, "base": base, "swing": swing, "seat": seat, "yaw_n": yn, "pitch_n": pn,
			"yoke": null, "barrel": null, "kind": String(ld[0]), "mod": String(ld[1]), "k": 0.0, "y": 0.0, "p": 0.0, "flash": 0.0,
			"heard": -100000, "heard_dir": Vector3.ZERO}
		if String(ld[0]) != "none":
			var y := MechV3.pylon_gun(String(ld[0]), side == 0)
			if String(ld[1]) != "":
				MechV3.dress_pylon_gun(y, String(ld[1]), false)
			y.position = Vector3.ZERO
			pn.add_child(y)
			arm["yoke"] = y
			arm["barrel"] = y.get_node_or_null("gun/barrel")
		made.append(arm)
		pose(arm)
	if not made.is_empty():
		m.style_state["aux"] = made


## An arm's nodes as its state says: k (0 stowed .. 1 out), y / p (the turret's yaw / pitch, degrees).
static func pose(arm: Dictionary) -> void:
	var mt: Dictionary = arm["mount"]
	var e := ease(float(arm["k"]), -2.0)
	(arm["swing"] as Node3D).rotation = Vector3(deg_to_rad(float(mt["stow"]) * (1.0 - e)), 0, 0)
	(arm["yaw_n"] as Node3D).rotation = Vector3(0, deg_to_rad(float(arm["y"])), 0)
	(arm["pitch_n"] as Node3D).rotation = Vector3(deg_to_rad(float(arm["p"])), 0, 0)
	var fl := (arm["yoke"] as Node3D).get_node_or_null("gun/barrel/flash") as Node3D if arm["yoke"] != null else null
	if fl != null:
		fl.visible = float(arm["flash"]) > 0.0


## The arm's muzzle (render space) and bore.
static func muzzle(arm: Dictionary) -> Vector3:
	var b := arm["barrel"] as Node3D
	if b == null:
		return (arm["seat"] as Node3D).global_position
	var y := arm["yoke"] as Node3D
	var mz: Vector3 = y.get_meta("muzzle") if y.has_meta("muzzle") else MechV3._gun_muzzle(String(arm["kind"]), false)
	return b.global_transform * mz


static func bore(arm: Dictionary) -> Vector3:
	var b := arm["pitch_n"] as Node3D
	return -(b.global_basis.orthonormalized().z)


## The turret's yaw / pitch (degrees) that would lay it along world direction d, out (k 1), and whether that's inside its arcs.
static func lay_for(arm: Dictionary, d: Vector3) -> Array:
	var mt: Dictionary = arm["mount"]
	var sb := (arm["base"] as Node3D).global_basis.orthonormalized()  # (out, the seat's frame is the mount's)
	var l := sb.inverse() * d.normalized()
	var yaw := rad_to_deg(atan2(-l.x, -l.z))
	var pit := rad_to_deg(asin(clampf(l.y, -1.0, 1.0)))
	var ya: Vector2 = mt["yaw"]
	var pa: Vector2 = mt["pitch"]
	var inside := yaw >= ya.x and yaw <= ya.y and pit >= pa.x and pit <= pa.y
	return [clampf(yaw, ya.x, ya.y), clampf(pit, pa.x, pa.y), inside]


## Other players' and the AI's machines (MechModel._process): out while the shoulder pylons are or a round was heard off one in the
## last HEAR_S, turned to that round; else stowed, laid ahead.
static func pose_other(m: MechModel, dt: float) -> void:
	var now := Time.get_ticks_msec()
	for arm: Dictionary in m.style_state["aux"]:
		var recent := now - int(arm["heard"]) < int(HEAR_S * 1000.0)
		var out := m.pintles_out or recent
		arm["k"] = move_toward(float(arm["k"]), 1.0 if out else 0.0, dt / SWING_S)
		var ty := 0.0
		var tp := 0.0
		if recent and float(arm["k"]) >= 1.0 and arm["heard_dir"] != Vector3.ZERO:
			var l := lay_for(arm, arm["heard_dir"])
			ty = float(l[0])
			tp = float(l[1])
		arm["y"] = move_toward(float(arm["y"]), ty, FWD_SLEW * dt)
		arm["p"] = move_toward(float(arm["p"]), tp, FWD_SLEW * dt)
		arm["flash"] = maxf(float(arm["flash"]) - dt, 0.0)
		pose(arm)


## A round heard from a watched machine (main_net's Net.shot, before its hand guns and shoulder pylons are asked): the extra arm it left
## (0 / 1 in style_state["aux"]), that arm out and turned to it here; -1: one of its other guns'. `late`: how far the machine is drawn
## behind its newest word (RemotePilot), so the round is set against the guns where they're drawn. An arm still swinging out is measured
## where it fires from: out, laid along the round.
static func hear(slot: int, from: Vector3, vel: Vector3, cal: float, late: Vector3) -> int:
	var m: MechModel = watch.get(slot)
	if m == null or not is_instance_valid(m) or not m.is_inside_tree() or not m.style_state.has("aux") or vel == Vector3.ZERO:
		return -1
	var p := from - Game.origin - late
	var best := -1
	var bd := HEAR_R * HEAR_R
	var aux: Array = m.style_state["aux"]
	for i in aux.size():
		var arm: Dictionary = aux[i]
		if arm["barrel"] == null or String(arm["mod"]) == "" and (String(arm["kind"]) == "ac57") != (cal >= 1.5):
			continue  # (no gun on it, or not its calibre)
		var d := _fired_from(arm, vel).distance_squared_to(p)
		if d < bd:
			bd = d
			best = i
	if best < 0:
		return -1
	for i in 2:
		if ((m.broken >> (2 + i)) & 1) == 0 and m.rifle_muzzle(i).distance_squared_to(p) < bd:
			return -1
		if m.pintle_parts.size() > i and m.pintles_deployed() > 0.5 and m.pintle_muzzle(i).distance_squared_to(p) < bd:
			return -1
	var a: Dictionary = aux[best]
	var now := Time.get_ticks_msec()
	if _log:
		a["heard_n"] = int(a.get("heard_n", 0)) + 1
	if _log and now - int(a.get("heard_log", -1000)) >= 1000:
		a["heard_log"] = now
		LogBatch.out("AUX HEARD slot %d %s arm: round %d, %.1f m from where it fires, out %.2f, %.1f deg off the round" % [slot, SIDES[int(a["side"])], int(a["heard_n"]), sqrt(bd), float(a["k"]), rad_to_deg(bore(a).angle_to(vel))])
	a["heard"] = now
	a["heard_dir"] = vel.normalized()
	a["flash"] = 0.05
	return best


## Where an arm's muzzle is once it's out and laid along `dir` (render space).
static func _fired_from(arm: Dictionary, dir: Vector3) -> Vector3:
	var l := lay_for(arm, dir)
	var pn := arm["pitch_n"] as Node3D
	var mz := pn.global_transform.affine_inverse() * muzzle(arm)
	var turned := Basis(Vector3.UP, deg_to_rad(float(l[0]))) * Basis(Vector3.RIGHT, deg_to_rad(float(l[1])))
	return (arm["base"] as Node3D).global_transform * ((arm["seat"] as Node3D).position + turned * mz)


# --- the player's ---

## (tests, --aux-selftest: the livery's field over the wire and back, a bad load, bad mounts; AUXTEST lines)
static func selftest() -> void:
	var u := Livery.unpack(Livery.pack(Livery.normalize({"pintle": "t87", "aux_pylons": ["ac57", "empty"]})))
	print("AUXTEST wire %s (%s)" % [u.get("aux_pylons"), "PASS" if u.get("aux_pylons") == ["ac57", "empty"] else "FAIL"])
	var u2 := Livery.unpack(Livery.pack(Livery.normalize({"pintle": "t87"})))
	print("AUXTEST none (%s)" % ("PASS" if not u2.has("aux_pylons") else "FAIL"))
	var l3 := Livery.normalize({"aux_pylons": ["same", "res://x"]})
	print("AUXTEST bad load (%s)" % ("PASS" if not l3.has("aux_pylons") else "FAIL"))
	print("AUXTEST same on a 57 mm pylon: %s (%s)" % [load_of(Livery.normalize({"pintle": "ac57"}), 0), "PASS" if load_of(Livery.normalize({"pintle": "ac57"}), 0)[0] == "ac57" else "FAIL"])
	var notes := []
	var ms := parse_mounts([{"side": "left", "offset": [0, 99, 0]}, {"side": "right", "reach": 20, "yaw": [10, -10]}, {"side": "right"}, {"side": "up"}], notes)
	print("AUXTEST mounts %d (%s): %s" % [ms.size(), "PASS" if ms.size() == 1 and float(ms[0]["reach"]) == 8.0 else "FAIL", " | ".join(notes)])


## hear() on machine `m` as if it were another player's: a round off each extra arm is that arm's (moved with the machine too), one of the
## wrong calibre or off a hand gun is not.
static func selftest_hear(m: MechModel) -> void:
	if not is_instance_valid(m) or not m.is_inside_tree() or not m.style_state.has("aux"):
		print("AUXTEST hear (FAIL): no arms in the scene")
		return
	watch[99] = m
	var aux: Array = m.style_state["aux"]
	var late := Vector3(12, 1, -9)  # (drawn this far behind where it is: about 150 m/s, 0.1 s)
	for i in aux.size():
		var arm: Dictionary = aux[i]
		var cal := 1.8 if String(arm["kind"]) == "ac57" else 1.0
		var got := []
		for yaw: float in [-60.0, 0.0, 60.0]:
			var v := (arm["base"] as Node3D).global_basis.orthonormalized() * (Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(0, 0.1, -1.0)) * 1000.0
			var at := _fired_from(arm, v) + Game.origin
			got.append_array([hear(99, at, v, cal, Vector3.ZERO), hear(99, at + late, v, cal, late), hear(99, at, v, 2.8 - cal, Vector3.ZERO)])
		print("AUXTEST hear %s arm %s: %s (%s)" % [SIDES[int(arm["side"])], arm["kind"], got, "PASS" if got == [i, i, -1, i, i, -1, i, i, -1] else "FAIL"])
	for i in 2:
		var h := hear(99, m.rifle_muzzle(i) + Game.origin, m.rifle_bore(i) * 1000.0, 1.0, Vector3.ZERO)
		print("AUXTEST hear hand gun %d: %d (%s)" % [i, h, "PASS" if h == -1 else "FAIL"])
	watch.erase(99)


## The player's arms as fitted on `m` (null: this machine has none).
static func make(weapons, m: MechModel) -> AuxPylons:
	if "--aux-selftest" in OS.get_cmdline_user_args() and m != null:
		selftest()
		selftest_hear.call_deferred(m)
	if m == null or not m.style_state.has("aux"):
		return null
	var a := XinbaMake.aux_pylons()
	a.w = weapons
	a.model = m
	a.arms = m.style_state["aux"]
	m.style_state["aux_driven"] = true  # (posed here, not by pose_other)
	for arm: Dictionary in a.arms:
		a.guns.append(a._gun_for(arm))
		a.prof.append(PylonFcs.profile(String((arm["mount"] as Dictionary)["fcs"])))
		a.tgt.append({})
		a.lay.append(Vector3.ZERO)
		a.firing.append(false)
	a.react.resize(a.arms.size())
	a.lost.resize(a.arms.size())
	print("AUX PYLONS: %s" % ", ".join(a.arms.map(func(r): return "%s %s%s (fcs %s, yaw %s, pitch %s)" % [SIDES[int(r["side"])],
		r["kind"], (" " + String(r["mod"])) if String(r["mod"]) != "" else "", (r["mount"] as Dictionary)["fcs"], (r["mount"] as Dictionary)["yaw"], (r["mount"] as Dictionary)["pitch"]])))
	return a


func _gun_for(arm: Dictionary) -> Dictionary:
	match String(arm["kind"]):
		"none":
			return {}
		"ac57":
			var c: Dictionary = w.AC57_PINTLE.duplicate()
			c["left"] = int(c["ammo"])
			c["cool"] = 0.0
			return c
	var g: Dictionary = w._pylon_mod_entry(String(arm["mod"])) if String(arm["mod"]) != "" else w._pylon_t87_entry()
	g.erase("alt")
	return g


## Everything this machine's arms carry, refilled (Resupply: a RELOADING FRAME).
func refill() -> void:
	for j in arms.size():
		guns[j] = _gun_for(arms[j])


## Short of rounds (Resupply: worth a stop)?
func short() -> bool:
	for g: Dictionary in guns:
		if not g.is_empty() and int(g["left"]) + int(g.get("spare", 0)) * int(g.get("mag", 0)) < int(g["ammo"]) / 2:
			return true
	return false


## One tick (Weapons.update). held: each side's pylon trigger (Weapons' as the shoulder pylons'); live: nothing holds the guns
## (SAFE on the pylons, a lock, down); the mode Weapons.aux_mode.
func tick(dt: float, held: Array, live: bool) -> void:
	var p = w.player
	if _live_test and p != null and not p.auto.has("fire"):
		p.auto["fire"] = false
	var up: bool = p != null and p.alive and p.phase == "mech" and not p.downed and model != null and model.is_inside_tree()
	var auto: bool = w.aux_mode == "auto"
	if auto and up:
		_scan_t -= dt
		if _scan_t <= 0.0:
			_scan_t = _scan_period()
			_scan()
	for j in arms.size():
		var arm: Dictionary = arms[j]
		var g: Dictionary = guns[j]
		firing[j] = false
		arm["flash"] = maxf(float(arm["flash"]) - dt, 0.0)
		var out: bool = up and not g.is_empty() and (auto or w.use_pintles)
		arm["k"] = move_toward(float(arm["k"]), 1.0 if out else 0.0, dt / SWING_S)
		if not g.is_empty():
			g["cool"] = maxf(float(g.get("cool", 0.0)) - dt, -0.1)
			_tick_reload(g, dt)
		var want := Vector3.ZERO  # (the world direction it's laying on; ZERO: rest ahead)
		var fire := false
		if float(arm["k"]) >= 1.0 and out:
			if auto:
				var c: Dictionary = tgt[j]
				if not c.is_empty() and Swarm.balive_or(c, false):
					var pt := Weapons._auto_aim_pt(c) - Game.origin
					want = (pt - muzzle(arm)).normalized()
			else:
				want = ((w._aim_point - Game.origin) - muzzle(arm)).normalized()
		var ty := 0.0
		var tp := 0.0
		var inside := false
		if want != Vector3.ZERO:
			var l := lay_for(arm, want)
			ty = float(l[0])
			tp = float(l[1])
			inside = bool(l[2])
		var slew: float = float(prof[j]["slew_deg_s"]) if auto else FWD_SLEW
		arm["y"] = move_toward(float(arm["y"]), ty, slew * dt)
		arm["p"] = move_toward(float(arm["p"]), tp, slew * dt)
		pose(arm)
		if _log:
			_why[mini(j, 1)] = "stowed" if not out else ("swinging" if float(arm["k"]) < 1.0 else ("no target" if want == Vector3.ZERO else ("out of arc" if not inside else "")))
		if want != Vector3.ZERO and inside:
			var off := rad_to_deg(bore(arm).angle_to(want))
			if _log:
				_why[mini(j, 1)] = "off %.1f deg, settle %.2f, live %s" % [off, react[j], live]
			if auto:
				react[j] = maxf(react[j] - dt, 0.0)
				fire = react[j] <= 0.0 and off <= float(prof[j]["fire_deg"])
			else:
				fire = bool(held[int(arm["side"])]) and off <= FWD_ON
		if not g.is_empty():
			fire = w._pylon_wants(2 + int(arm["side"]), g, fire and live, auto, dt)  # (its fire mode: TsfOs)
		if fire and live and not g.is_empty():
			var from := muzzle(arm) + Game.origin
			var b := bore(arm)
			if int(Weapons.iff_scan(from, b, 1500.0, p)[0]) != Weapons.IFF_HOLD:
				while float(g["cool"]) <= 0.0 and int(g["left"]) > 0 and float(g.get("reload", 0.0)) <= 0.0:
					w.shoot_aux(j, g, from, b, auto, prof[j])
					g["left"] = int(g["left"]) - 1
					g["cool"] = float(g["cool"]) + 1.0 / maxf(float(g["rate"]), 0.1)
					w._pylon_fired(2 + int(arm["side"]), g, auto)
					arm["flash"] = 0.05
					firing[j] = true
		if _log:
			_log_t -= dt / maxf(arms.size(), 1)
	if _log and _log_t <= 0.0:
		_log_t = 1.0
		LogBatch.out("AUX %s (pylon lock '%s', SAFE %s, input %s): %s" % [w.aux_mode.to_upper(), w.pintle_lock, w.safe["pintles"], p.input_enabled if p != null else false, "  ".join(range(arms.size()).map(func(j): return "%s k %.2f yaw %.0f pitch %.0f %s rounds %s%s" % [SIDES[int(arms[j]["side"])],
			float(arms[j]["k"]), float(arms[j]["y"]), float(arms[j]["p"]), ("on %s %.0f m" % [String(Swarm.bkind(tgt[j])), Swarm.bpos(tgt[j]).distance_to(p.origin())]) if not (tgt[j] as Dictionary).is_empty() and Swarm.balive_or(tgt[j], false) else "no target",
			int(guns[j]["left"]) if not (guns[j] as Dictionary).is_empty() else 0, " FIRING" if firing[j] else " (%s)" % _why[mini(j, 1)]]))])


func _tick_reload(g: Dictionary, dt: float) -> void:
	if not g.has("mag"):
		return
	if float(g.get("reload", 0.0)) > 0.0:
		g["reload"] = float(g["reload"]) - dt
		if float(g["reload"]) <= 0.0:
			g["reload"] = 0.0
			g["spare"] = int(g["spare"]) - 1
			g["left"] = int(g["mag"])
	elif int(g["left"]) <= 0 and int(g.get("spare", 0)) > 0:
		g["reload"] = Weapons._pylon_reload_time(g)


func _scan_period() -> float:
	var s := 2.0
	for pr: Dictionary in prof:
		s = minf(s, float(pr["scan_s"]))
	return s


## Each arm's AUTO target: the best its profile scores that it can bear on (inside its arcs, a clear line from its seat), kept
## unless another scores `keep` times more or it's been out of reach `grace_s`; the second arm takes another worth `split` of the
## best unless the best is a Laser-class (PINTLE AUTO's rule, Weapons._auto_scan).
func _scan() -> void:
	if Game.swarm == null:
		return
	var me: Vector3 = w.player.origin()
	var mv: Vector3 = w.player.vel
	var picks: Array = []
	for j in arms.size():
		picks.append([])
	var cands: Array = []
	for lst in Weapons.scan_lists(me):
		for c: Dictionary in lst:
			if not is_same(lst, Game.swarm.lasers) and not c.has("tun") and String(Swarm.bkind_or(c, "")) == "laser":
				continue
			var ss: Array = []
			var best := 0.0
			for j in arms.size():
				var k := 0.0 if (guns[j] as Dictionary).is_empty() else Weapons.TsfOs.weigh(2 + int(arms[j]["side"]), c, me)
				var s := PylonFcs.score(prof[j], c, me, mv) * k if k > 0.0 else 0.0
				ss.append(s)
				best = maxf(best, s)
			if best > 0.0:
				cands.append([best, c, ss])
	cands.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	cands = Weapons.TsfOs.fair(cands, 1, func(e, g): return e[2][g] if g < (e[2] as Array).size() else 0.0)
	var tries := 0
	var most := 0
	for pr: Dictionary in prof:
		most = maxi(most, int(pr["los_tries"]))
	for e in cands.slice(0, 16):
		if tries >= most:
			break
		var c: Dictionary = e[1]
		var pt := Weapons._auto_aim_pt(c) - Game.origin
		var bears: Array = []
		for j in arms.size():
			bears.append(float(e[2][j]) > 0.0 and bool(lay_for(arms[j], pt - (arms[j]["seat"] as Node3D).global_position)[2]))
		if not bears.has(true):
			continue
		tries += 1
		for j in arms.size():
			var from := (arms[j]["seat"] as Node3D).global_position + Game.origin
			if bears[j] and Wingman.los_exact(from, pt + Game.origin) and Weapons.wall_clear(from, pt + Game.origin):  # (THE SEAWALL's concrete too, 2026-12-24)
				picks[j].append([float(e[2][j]), c])
	Weapons.TsfOs.sort_picks(picks)
	var chosen: Array = []
	for j in arms.size():
		var held: Dictionary = tgt[j]
		var live: bool = not held.is_empty() and bool(Swarm.balive_or(held, false))
		var hp: Array = []
		for pk in picks[j]:
			if is_same(pk[1], held):
				hp = pk
				break
		if live:
			lost[j] = 0.0 if not hp.is_empty() else lost[j] + _scan_period()
		var keep_it := live and (not hp.is_empty() or lost[j] < float(prof[j]["grace_s"]))
		var best: Array = picks[j][0] if not (picks[j] as Array).is_empty() else []
		if keep_it and (best.is_empty() or hp.is_empty() or float(hp[0]) * float(prof[j]["keep"]) >= float(best[0])):
			best = [0.0, held] if hp.is_empty() else hp
		chosen.append(best)
	if chosen.size() == 2 and not chosen[0].is_empty() and not chosen[1].is_empty() and is_same(chosen[0][1], chosen[1][1]) and String(Swarm.bkind(chosen[0][1])) != "laser":
		for pk in picks[1]:
			if not is_same(pk[1], chosen[0][1]) and float(pk[0]) >= float(chosen[0][0]) * float(prof[1]["split"]):
				chosen[1] = pk
				break
	for j in arms.size():
		var was: Dictionary = tgt[j]
		var now: Dictionary = chosen[j][1] if not (chosen[j] as Array).is_empty() else {}
		if not is_same(was, now) and not now.is_empty():
			var from := muzzle(arms[j])
			var turn := rad_to_deg(bore(arms[j]).angle_to(((Weapons._auto_aim_pt(now) - Game.origin) - from).normalized()))
			react[j] = PylonFcs.settle(prof[j], turn, not was.is_empty())
			if _log:
				LogBatch.out("AUX %s: %s at %.0f m score %.0f, settles %.2f s" % [SIDES[int(arms[j]["side"])], String(Swarm.bkind(now)), Swarm.bpos(now).distance_to(me), float(chosen[j][0]), react[j]])
		tgt[j] = now


## The HUD's line: "EXTRA AUTO 3,980 / 3,980" or "EXTRA FWD ...", the rounds each side.
func hud_text() -> String:
	var r: Array = []
	for j in arms.size():
		var g: Dictionary = guns[j]
		r.append("--" if g.is_empty() else ("RELOAD" if float(g.get("reload", 0.0)) > 0.0 else str(int(g["left"]) + int(g.get("spare", 0)) * int(g.get("mag", 0)))))
	return "EXTRA %s  %s" % ["AUTO" if w.aux_mode == "auto" else "FWD", " / ".join(PackedStringArray(r))]
