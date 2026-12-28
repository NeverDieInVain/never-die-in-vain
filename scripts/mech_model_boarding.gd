extends "res://scripts/mech_model_falls.gd"
## Part of mech_model.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 7 of 8: hatch, lift, belly hoist, kneel, ladder and pole, entry points, panels
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is mech_model.gd, which extends the top layer.



func _build_boarding(fr: Material, dk: Material) -> void:
	var bay := _mat(Color(0.03, 0.035, 0.04))
	var hazard := _mat(Color(0.95, 0.72, 0.1))
	var glow := _unshaded(Color(0.25, 1.0, 0.45))
	cockpit_block = _node(torso, BLOCK_SHUT + _cockpit)
	cockpit_block.name = "CockpitBlock"
	if rig.get("cockpit_hide", false):  # (a custom TSF's "cockpit": "hide": none of the base's block, bay or hatch face drawn; the lift or ladder stays for boarding)
		if rig.has("ladder"):
			_build_ladder(fr, dk, hazard)
			return
		_build_lift(fr, dk, hazard)
		return
	if not rig.get("block_boxes", true):  # (a machine with its own modelled cockpit on the block (the F-15's "cabin", MechV3): no stand-in boxes or bay)
		if rig.has("ladder"):
			_build_ladder(fr, dk, _mat(Color(0.95, 0.72, 0.1)))
		return
	# The dark bay behind the hatch (only seen once it's open).
	_box(torso, Vector3(2.0, 2.1, 0.06), Vector3(0, 3.2, -1.52) + _cockpit, bay)
	# The hatch's inner face (hidden in the chest while shut): dark, a hazard stripe on its lip.
	_box(hatch_pivot, Vector3(2.3, 1.9, 0.08), Vector3(0, -1.0, 0.1), fr)
	_box(hatch_pivot, Vector3(2.3, 0.14, 0.1), Vector3(0, -1.9, 0.12), hazard)
	var b := cockpit_block
	_box(b, Vector3(1.6, 0.2, 2.2), Vector3(0, -0.65, 0), fr)  # floor
	for side in [-1.0, 1.0]:
		_box(b, Vector3(0.14, 1.5, 2.2), Vector3(side * 0.73, 0, 0), fr)  # walls
	_box(b, Vector3(1.6, 1.5, 0.14), Vector3(0, 0, 1.03), fr)  # back
	_box(b, Vector3(1.6, 0.14, 1.3), Vector3(0, 0.68, 0.45), fr)  # roof (the front's open to climb in)
	_box(b, Vector3(1.6, 0.35, 0.14), Vector3(0, -0.45, -1.03), dk)  # front lip
	_box(b, Vector3(0.8, 0.9, 0.14), Vector3(0, -0.05, 0.6), dk)  # seat back
	_box(b, Vector3(0.8, 0.14, 0.7), Vector3(0, -0.45, 0.25), dk)  # seat
	if rig.get("block_screen", true):  # (the F-4's: none, the Developer 2026-11-11)
		_box(b, Vector3(1.2, 0.3, 0.05), Vector3(0, 0.45, -0.18), glow)  # the screens, lit
	_box(b, Vector3(1.62, 0.12, 0.12), Vector3(0, -0.3, -1.12), hazard)  # sill stripe
	if rig.has("ladder"):
		_build_ladder(fr, dk, hazard)
		return
	_build_lift(fr, dk, hazard)


func _build_lift(fr: Material, dk: Material, hazard: Material) -> void:
	lift = _node(cockpit_block, LIFT_MOUNT)
	lift.name = "BoardingLift"
	_no_sil.append(lift)
	_box(lift, Vector3(1.9, 0.22, 0.3), Vector3.ZERO, fr)  # the head the rails run out of
	for k in LIFT_SEGS:
		var seg := _node(lift, Vector3.ZERO)
		var w := 0.2 - 0.04 * k
		for side in [-1.0, 1.0]:
			_box(seg, Vector3(w, 1.0, w), Vector3(side * 0.85, -0.5, 0), fr if k % 2 == 0 else dk)
		_lift_segs.append(seg)
		_no_sil.append(seg)
	_lift_deck = _node(lift, Vector3(0, -LIFT_STOWED, 0))
	_no_sil.append(_lift_deck)
	_box(_lift_deck, Vector3(1.8, 0.14, 1.5), Vector3(0, -0.07, -0.55), dk)  # deck
	_box(_lift_deck, Vector3(1.82, 0.16, 0.12), Vector3(0, -0.06, -1.3), hazard)  # toe edge
	for side in [-1.0, 1.0]:
		_box(_lift_deck, Vector3(0.07, 1.0, 0.07), Vector3(side * 0.85, 0.5, -1.25), hazard)  # rail posts
	_box(_lift_deck, Vector3(1.77, 0.07, 0.07), Vector3(0, 1.0, -1.25), hazard)  # hand rail
	lift.visible = false


func set_hatch(open: float) -> void:
	hatch_open = clampf(open, 0.0, 1.0)
	if hatch_pivot == null:
		return
	if not rig.has("hatch_slide"):
		hatch_pivot.rotation.x = deg_to_rad(HATCH_OPEN_DEG) * servo_ease(clampf(hatch_open / 0.7, 0.0, 1.0))
		cockpit_block.position = _cockpit + BLOCK_SHUT.lerp(BLOCK_OUT, servo_ease(clampf((hatch_open - 0.4) / 0.6, 0.0, 1.0)))
		_update_lift()
		return
	var ho := hatch_open
	var kn := float(rig.get("board_kneel", 0.0))  # (a rig that kneels to board, the F-16's: its first part of the hatch's 0..1 the kneel)
	if kn > 0.0:
		set_kneel(servo_ease(clampf(ho / kn, 0.0, 1.0)))
		ho = clampf((ho - kn) / (1.0 - kn), 0.0, 1.0)
	var k: Array[float] = []
	for b: Vector2 in rig.get("hatch_beats", HATCH_BEATS):
		k.append(clampf((ho - b.x) / (b.y - b.x), 0.0, 1.0))
	if hatch_bolt:
		hatch_bolt.position = (rig.get("hatch_bolt", Vector3.ZERO) as Vector3) * servo_ease(k[0])
	hatch_pivot.position = _hatch_rest + (rig["hatch_slide"] as Vector3) * servo_ease(k[1])
	if hatch_rail:
		hatch_rail.position = (rig["hatch_slide"] as Vector3) * servo_ease(k[1])
		var hm: Node3D = style_state.get("hrail_mid")  # (a telescoping runner's middle stage: half the way, the F-15's "rail_stages")
		if hm:
			hm.position = (rig["hatch_slide"] as Vector3) * 0.5 * servo_ease(k[1])
	var hd := deg_to_rad(float(rig.get("hatch_deg", HATCH_OPEN_DEG))) * servo_ease(k[2])
	if String(rig.get("hatch_axis", "x")) == "y":  # (a door hinged on its left edge, swinging out to the left: the F-16's nose)
		hatch_pivot.rotation.y = hd
	else:
		hatch_pivot.rotation.x = hd
	var shut := _cockpit + BLOCK_SHUT
	var out: Vector3 = rig.get("block_out", _cockpit + BLOCK_OUT)
	var dr := clampf(float(rig.get("block_drop", 0.0)), 0.0, 0.95)
	var kd := servo_ease(clampf(k[3] / dr, 0.0, 1.0)) if dr > 0.0 else servo_ease(k[3])
	var kf := servo_ease(clampf((k[3] - dr) / (1.0 - dr), 0.0, 1.0))
	cockpit_block.position = Vector3(lerpf(shut.x, out.x, kf), lerpf(shut.y, out.y, kd), lerpf(shut.z, out.z, kf))
	_update_lift()


## 0 stowed under the block .. 1 the platform on the ground. Call it per frame while it's out
## (it keeps the lift plumb and finds the ground under the machine's feet).
func set_lift(extend: float) -> void:
	lift_extend = clampf(extend, 0.0, 1.0)
	_update_lift()


func _update_lift() -> void:
	if lift == null:
		return
	if rig.has("ladder"):
		_update_ladder()
		return
	lift.visible = lift_extend > 0.001 or hatch_open > float(rig.get("lift_show", 0.55))
	if not lift.visible or not lift.is_inside_tree():
		return
	lift.global_basis = global_basis  # plumb, whatever the torso is doing
	var full := maxf(lift.global_position.y - global_position.y, LIFT_STOWED)
	var d := lerpf(LIFT_STOWED, full, servo_ease(lift_extend))
	_lift_deck.position = Vector3(0, -d, 0)
	for k in LIFT_SEGS:
		var seg := _lift_segs[k]
		seg.position = Vector3(0, -d * float(k) / LIFT_SEGS, 0)
		seg.scale = Vector3(1, d / LIFT_SEGS + 0.25, 1)


## "ladder_style" "pole" (the F-16's, the Developer 2026-11-11: "a telescoping pole that goes down, you step onto a step at the base,
## and it comes back up"): the same sections and run-out as the ladder, as one pole of nested tubes, a foot rung and a grip at its foot
## (_lift_deck: the pilot stands on it and rides up as it comes back in, as on the lift).
func _build_pole(fr: Material, dk: Material, hazard: Material) -> void:
	var on := torso
	if String(rig.get("ladder_on", "")) == "hrail":  # (the F-15's: it hangs from the rails, so it comes out with the cockpit, the Developer 2026-12-05 "the ladder that telscopes isnt actually connected to anything in the cockpit")
		if hatch_rail == null:
			hatch_rail = _node(torso, Vector3.ZERO)
		on = hatch_rail
	lift = _node(on, rig["ladder"])
	lift.name = "BoardingPole"
	_no_sil.append(lift)
	_box(lift, Vector3(0.22, 0.25, 0.22), Vector3(0, 0.1, 0), dk)  # the housing it runs out of
	var cw := float(rig.get("pole_cross", 0.0))  # (a bar across its top to what it hangs from: the F-15's rails, either side)
	if cw > 0.0:
		_box(lift, Vector3(cw, 0.1, 0.12), Vector3(0, 0.05, 0), dk)
	var br: Vector3 = rig.get("pole_bracket", Vector3.ZERO)  # (lift frame, to what it hangs from: the F-15's from the slid prow's back corner, an arm back then across)
	if br != Vector3.ZERO:
		_box(lift, Vector3(0.14, absf(br.y) + 0.14, 0.14), Vector3(0, br.y * 0.5, 0), dk)  # (the housing's mast down to the arm)
		_box(lift, Vector3(0.14, 0.14, absf(br.z) + 0.14), Vector3(0, br.y, br.z * 0.5), dk)
		_box(lift, Vector3(absf(br.x) + 0.14, 0.14, 0.14), Vector3(br.x * 0.5, br.y, br.z), dk)
	var ll := _ladder_len()
	for k in int(rig.get("ladder_secs", LADDER_SECS)):
		var seg := _node(lift, Vector3.ZERO)
		var w := 0.11 - minf(0.012, 0.07 / maxf(float(rig.get("ladder_secs", LADDER_SECS)) - 1.0, 1.0)) * k  # (each tube a little thinner than the one it runs out of; many short ones thin less each)
		_box(seg, Vector3(w, ll, w), Vector3(0, -ll * 0.5, 0), fr if k % 2 == 0 else dk)
		_box(seg, Vector3(w + 0.02, 0.06, w + 0.02), Vector3(0, -ll + 0.03, 0), dk)  # (its collar)
		_lift_segs.append(seg)
		_no_sil.append(seg)
	_lift_deck = _node(lift, Vector3(0, -ll, 0))
	_no_sil.append(_lift_deck)
	# (the Developer 2026-11-11: "no big platform we step on, just a very simple rung with space for feet": a bar across, on a short arm)
	_box(_lift_deck, Vector3(0.04, 0.04, 0.5), Vector3(0, 0.08, -0.25), dk)  # the arm out from the pole
	_box(_lift_deck, Vector3(0.6, 0.045, 0.045), Vector3(0, 0.08, -0.5), hazard)  # the rung, a foot either side
	_box(_lift_deck, Vector3(0.06, 0.06, 0.35), Vector3(0, 1.15, -0.17), hazard)  # the grip, at hand height
	_box(_lift_deck, Vector3(0.06, 0.2, 0.06), Vector3(0, 1.08, -0.33), hazard)
	lift.visible = false


func _build_ladder(fr: Material, dk: Material, hazard: Material) -> void:
	if String(rig.get("ladder_style", "")) == "pole":
		_build_pole(fr, dk, hazard)
		return
	lift = _node(torso, rig["ladder"])
	lift.name = "BoardingLadder"
	_no_sil.append(lift)
	_box(lift, Vector3(0.8, 0.2, 0.3), Vector3(0, 0.05, 0), dk)  # the head it hangs from
	for k in int(rig.get("ladder_secs", LADDER_SECS)):
		var seg := _node(lift, Vector3.ZERO)
		var w := 0.6 - 0.05 * k  # (each a little narrower than the one it runs out of)
		var z := 0.06 * k
		var ll := _ladder_len()
		for side in [-1.0, 1.0]:
			_box(seg, Vector3(0.07, ll, 0.07), Vector3(side * w * 0.5, -ll * 0.5, z), fr if k % 2 == 0 else dk)
		for r in int(ll / 0.35):
			_box(seg, Vector3(w, 0.045, 0.045), Vector3(0, -0.2 - 0.35 * r, z), hazard if r == 0 else fr)
		_lift_segs.append(seg)
		_no_sil.append(seg)
	_lift_deck = _node(lift, Vector3(0, -_ladder_len(), 0))
	lift.visible = false


func _ladder_len() -> float:
	return float(rig.get("ladder_len", LADDER_LEN))


func _update_ladder() -> void:
	var ll := _ladder_len()
	var n := _lift_segs.size()
	var st: Dictionary = rig.get("ladder_stow", {})
	if not st.is_empty():
		# (stowed folded on the room's floor, "back" m in, lying forward: it slides out under the nose, then tips down at the lip,
		# both as set_hatch goes: "out", "tip"; only then does set_lift run it out to the ground)
		var o: Vector2 = st["out"]
		var tp: Vector2 = st["tip"]
		var ko := servo_ease(clampf((hatch_open - o.x) / (o.y - o.x), 0.0, 1.0))
		var kt := servo_ease(clampf((hatch_open - tp.x) / (tp.y - tp.x), 0.0, 1.0))
		lift.visible = hatch_open > o.x or lift_extend > 0.001
		if not lift.visible:
			return
		var up: Vector2 = st.get("up", Vector2(1.0, 1.01))  # (then its head runs up the opening's front "rise" m)
		var ku := servo_ease(clampf((hatch_open - up.x) / (up.y - up.x), 0.0, 1.0))
		lift.position = (rig["ladder"] as Vector3) + Vector3(0, float(st.get("rise", 0.0)) * ku, float(st["back"]) * (1.0 - ko))
		if kt < 1.0 or not lift.is_inside_tree():
			lift.basis = Basis(Vector3.RIGHT, deg_to_rad(lerpf(90.0, float(st.get("lean", 0.0)), kt)))  # (lying forward .. hanging down)
			for k in n:
				_lift_segs[k].position = Vector3.ZERO
			_lift_deck.position = Vector3(0, -ll, 0)
			return
	else:
		lift.visible = lift_extend > 0.001
		if not lift.visible or not lift.is_inside_tree():
			return
	var lean := deg_to_rad(float(st.get("lean", 0.0)))
	lift.global_basis = global_basis * Basis(Vector3.RIGHT, lean)  # plumb (or leant out, its foot ahead)
	var full := maxf((lift.global_position.y - _pole_ground(lean)) / cos(lean), ll)
	var d := lerpf(ll, full, servo_ease(lift_extend))
	_lift_deck.position = Vector3(0, -d, 0)
	for k in n:
		_lift_segs[k].position = Vector3(0, -(d - ll) * float(k) / maxf(n - 1, 1), 0)


## The height (render space) the pole's foot comes down to: the machine's feet, or the ground under the foot where that's
## a little higher (a slope: the footplates and their boss never into the earth, the Developer 2026-11-17), "pole_clear" over it.
## Ground more than POLE_GROUND_UP above the feet isn't the floor it stands on (a hangar's deck, a carrier's): left alone.
func _pole_ground(lean: float) -> float:
	var y := global_position.y
	var d0 := (lift.global_position.y - y) / maxf(cos(lean), 0.1)
	var at := lift.global_position + lift.global_basis * Vector3(0, -d0, 0) + Game.origin
	var g := Terrain.height(at.x, at.z) - Game.origin.y
	if g > y and g - y < POLE_GROUND_UP:
		y = g
	return y + float(rig.get("pole_clear", 0.0))


## Where the pilot stands on the lift's deck (render space): "pole_step" up on the pole's footplates, "pole_stand" out from it.
func lift_point() -> Vector3:
	return _lift_deck.global_transform * Vector3(0, float(rig.get("pole_step", 0.0)), -float(rig.get("pole_stand", 0.55))) if _lift_deck else global_position


## Where the pilot steps into the cockpit block (render space): its floor, just inside the lip. A rig with "entry_sill" (torso
## frame y of its opening's sill, the F-4's: its block's floor is well over the sill): at the sill instead, so the climb in goes
## over it and no higher (the Developer 2026-11-17: "rises a bit too high above the chest").
func entry_point() -> Vector3:
	if not cockpit_block:
		return global_position
	var e := cockpit_block.global_transform * Vector3(0, -0.55, -0.5)
	if rig.has("entry_sill") and torso:
		e.y = (torso.global_transform * Vector3(0, float(rig["entry_sill"]), 0)).y
	return e


## The door's charge frame fires: the door is thrown off backwards, tumbling (EjectPod.Debris, in `world`: the
## parent the pod flies in), a flash and sparks at the opening. Once; cosmetic.
func blow_back_panel(world: Node3D) -> void:
	if door_gone:
		return
	door_gone = true
	if torso == null or not is_inside_tree() or world == null:
		return
	var at := torso.global_transform * ((back_door.position if back_door else DOOR_PIVOT) + Vector3(0, 0, 0.4))
	var out := torso.global_basis.z.normalized()
	var wxf := world.global_transform.affine_inverse()
	EjectPod.burst(world, wxf * at, wxf.basis * out)
	if back_door == null or back_door.get_child_count() == 0:
		return
	var deb := EjectPod.Debris.new()
	world.add_child(deb)
	deb.transform = wxf * back_door.global_transform
	for c in back_door.get_children():
		_part_mis.erase(c)  # (no longer the model's: its far silhouette and range swaps leave it alone)
		_fittings.erase(c)
		c.reparent(deb, true)
	var side := torso.global_basis.x.normalized() * randf_range(-3.0, 3.0)
	deb.vel = wxf.basis * (out * randf_range(15.0, 19.0) + Vector3(0, randf_range(6.0, 9.0), 0) + side)
	deb.spin = Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)).normalized() * randf_range(7.0, 11.0)
	deb.half = 0.25


## The cockpit block's place in the chest (render space): where the ejected pod starts, the rails it runs back on.
func block_xform() -> Transform3D:
	if cockpit_block != null and cockpit_block.is_inside_tree():
		return cockpit_block.global_transform
	return global_transform * Transform3D(Basis(), EjectPod.block_local())


## The block gone (the pod flies in its place) or back (the simulator's reset).
func show_block(on: bool) -> void:
	if cockpit_block != null:
		cockpit_block.visible = on


func has_belly() -> bool:
	return belly_doors.size() == 2


func set_kneel(k: float) -> void:
	kneel = clampf(k, 0.0, 1.0)


## (MechV3.plates: the belly parts' nodes, made when the build has them.)
func build_belly() -> Dictionary:
	var out := {}
	if torso == null:
		return out
	if has_belly():
		return {"bdoorl": belly_doors[0], "bdoorr": belly_doors[1], "bcable": hoist_cable, "bstirrup": hoist_stirrup}
	for i in 2:
		var h: Array = BELLY_HINGE[i]
		var d := _node(torso, ((h[0] as Vector3) + (h[1] as Vector3)) * 0.5)
		d.name = "BellyDoor%s" % ["L", "R"][i]
		belly_doors.append(d)
		out["bdoor" + ["l", "r"][i]] = d
	hoist_cable = _node(torso, HOIST_FAIR + _cockpit)
	hoist_cable.name = "HoistCable"
	hoist_stirrup = _node(torso, HOIST_FAIR + _cockpit)
	hoist_stirrup.name = "HoistStirrup"
	for n in [hoist_cable, hoist_stirrup]:
		_no_sil.append(n)
		n.visible = false
	out["bcable"] = hoist_cable
	out["bstirrup"] = hoist_stirrup
	_belly_lamp = OmniLight3D.new()  # (the shaft's work lamp: lit while it's open)
	_belly_lamp.light_color = Color(1.0, 0.9, 0.7)
	_belly_lamp.light_energy = 2.2
	_belly_lamp.omni_range = 4.5
	_belly_lamp.shadow_enabled = false
	_belly_lamp.position = Vector3(0, 3.9, -1.25) + _cockpit
	_belly_lamp.visible = false
	torso.add_child(_belly_lamp)
	return out


## 0..1 each (eased here): the doors swing out, the hatch cracks, the block backs on its rails.
func set_board_b(doors: float, hatch: float, block: float) -> void:
	belly_open = clampf(doors, 0.0, 1.0)
	if hatch_pivot:
		hatch_pivot.rotation.x = deg_to_rad(HATCH_CRACK_DEG) * servo_ease(clampf(hatch, 0.0, 1.0))
	hatch_open = 0.0
	if cockpit_block:
		cockpit_block.position = _cockpit + BLOCK_SHUT + Vector3(0, 0, BLOCK_BACK * servo_ease(clampf(block, 0.0, 1.0)))
	var a := deg_to_rad(BELLY_DOOR_DEG) * servo_ease(belly_open)
	for i in belly_doors.size():
		var h: Array = BELLY_HINGE[i]
		var ax := ((h[1] as Vector3) - (h[0] as Vector3)).normalized()
		belly_doors[i].basis = Basis(ax, a if i == 0 else -a)  # (each leaf's keel edge out and forward)
	if _belly_lamp:
		_belly_lamp.visible = belly_open > 0.02 or hatch > 0.02
	if chest_decal:
		chest_decal.visible = belly_open < 0.005
	if lift:
		lift.visible = false


## The model's yaw alone, in render space (the hoist hangs plumb, whatever the hull is doing).
func plumb_basis() -> Basis:
	var f := -global_basis.z
	f.y = 0.0
	if f.length() < 0.01:
		return Basis()
	return Basis.looking_at(f.normalized(), Vector3.UP)


## The ground under the fairlead (render space).
func hoist_foot() -> Vector3:
	if hoist_cable == null or not hoist_cable.is_inside_tree():
		return global_position
	var p := hoist_cable.global_position
	var gy := global_position.y
	if ground_fn.is_valid():
		gy = float(ground_fn.call(p.x, p.z))  # (render space in, render space out: as _ground_feet uses it)
	return Vector3(p.x, gy, p.z)


## The block's floor at its front lip (render space): where the ride stops (SILL_DROP under it).
func sill_point() -> Vector3:
	return cockpit_block.global_transform * Vector3(0, -0.55, -0.9) if cockpit_block else global_position


## cable: 0 reeled in .. 1 out (to the ground, or as far as the ride says); ride: 0 the tread on the ground .. 1 at
## the sill. Call it every frame while it's out (it keeps it plumb).
func set_hoist(cable: float, ride := 0.0) -> void:
	hoist_cable_k = clampf(cable, 0.0, 1.0)
	hoist_ride_k = clampf(ride, 0.0, 1.0)
	if hoist_cable == null:
		return
	var on := hoist_cable_k > 0.001 and is_inside_tree()
	hoist_cable.visible = on
	hoist_stirrup.visible = on or belly_open > 0.3
	if not hoist_cable.is_inside_tree():
		return
	var top := hoist_cable.global_position
	var full := maxf(top.y - hoist_foot().y - STIRRUP_TREAD, 0.05)
	var at_sill := clampf(top.y - (sill_point().y - SILL_DROP) - STIRRUP_TREAD, 0.05, full)
	var length := lerpf(full, at_sill, hoist_ride_k) * hoist_cable_k  # (paid out from the fairlead; reeled home from wherever it is)
	var pb := plumb_basis()
	hoist_cable.global_basis = pb.scaled(Vector3(1.0, maxf(length, 0.01), 1.0))
	hoist_stirrup.global_basis = pb
	hoist_stirrup.global_position = top + Vector3(0, -maxf(length, 0.0), 0)


## Where the boots stand on the tread (render space): just out in front of the cable.
func tread_point() -> Vector3:
	if hoist_stirrup == null:
		return global_position
	return hoist_stirrup.global_position + Vector3(0, -STIRRUP_TREAD, 0) + plumb_basis() * Vector3(0, 0, -STIRRUP_STAND)
