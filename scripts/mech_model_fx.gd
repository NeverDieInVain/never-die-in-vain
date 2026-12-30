extends "res://scripts/mech_model_meshes.gd"
## Part of mech_model.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 4 of 8: damage effects and sparks, clingers on the hull, chew marks and scars, blowing apart, wrecks
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is mech_model.gd, which extends the top layer.



## A leg the gait drags (THE DEAD LEG): at its floor (PilotMech.LEG_FLOOR: on, but dead weight) with the other one still good to
## walk on. Both at their floor, neither is dragged: there's nothing else to stand on, so both still step, slow, at the crawl
## PilotMech.CRIPPLE_BOTH leaves it. (A player's report on 0.7.8: both legs red, the Caps Lock walk trailed both, the feet ~1.5 m
## off the ground and the hull gliding on at 9 km/h; out of walk mode the rig's run table stepped them all along.)
func _leg_dead(i: int) -> bool:
	return _leg_floored(i) and not _leg_floored(1 - i)


func _leg_floored(i: int) -> bool:
	var w := float(_dmg.get("l_leg" if i == 0 else "r_leg", 0.0))
	return w >= 0.85 and w < 0.999


## A leg at its floor: both, the machine's on the crawl (PilotMech.CRIPPLE_BOTH, 9 km/h); one, the limp (CRIPPLE_ONE, the dead
## leg dragged). Either way walked by the gait's own steps, walk toggle or not, never the rig's Blender tables (its run, sidesteps,
## backwards, turn): their full-sized run at that pace held a foot 2-4 m up for seconds (the machine "floating", a player's report
## on 0.7.8), and swung the dead leg as if it ran.
func _legs_crawl() -> bool:
	return _leg_floored(0) or _leg_floored(1)


## -1 the left leg dead, +1 the right, 0 neither or both (both: no lean to either side).
func _drag_side() -> float:
	var l := _leg_dead(0)
	var r := _leg_dead(1)
	return 0.0 if l == r else (-1.0 if l else 1.0)


## A part's damage (its PilotMech.part_ratio: 1 sound, 0 destroyed) scorches and strips its paint.
## Cheap to call every frame: only a change of a 5% step touches the renderer.
func set_damage(part: String, ratio: float) -> void:
	var w := snappedf(clampf(1.0 - ratio, 0.0, 1.0), 0.05)
	if is_equal_approx(float(_dmg.get(part, 0.0)), w):
		return
	_dmg[part] = w
	for mi in _dmg_mis.get(part, []):
		if is_instance_valid(mi):
			(mi as GeometryInstance3D).set_instance_shader_parameter(&"wear", w)
	if part == "torso" and _sil != null:
		_sil.set_instance_shader_parameter(&"wear", w)  # (the far silhouette's grime: the torso's)
	if w >= DMG_FX_FROM and not _dmg_fx.has(part) and part in DMG_FX_PARTS and _fx_mat != null:
		var fx := []
		for mat in [_fx_mat, _fx_mat, _spark_mat]:
			var mi := MeshInstance3D.new()
			mi.mesh = _unit_smoke[0].mesh if not _unit_smoke.is_empty() else QuadMesh.new()
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			fx.append(mi)
		fx.append(randf() * 10.0)  # (its own phase)
		_dmg_fx[part] = fx


## --wearcheck: every drawn armour mesh whose `wear` isn't its damage part's (a mesh that would show
## clean or scorched against the rest of its part, e.g. swapped in after the wear was set).
func wear_audit() -> Array:
	var bad := []
	for g in find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		var mat := gi.material_override as ShaderMaterial
		if mat == null or not is_armour_shader(mat.shader) or not gi.is_visible_in_tree():
			continue
		var z: String = _zone_of(gi)[0] if gi != _sil else "torso"
		var want := float(_dmg.get(z, 0.0))
		var got = gi.get_instance_shader_parameter(&"wear")
		var gw := 0.0 if got == null else float(got)
		if absf(gw - want) > 0.001:
			bad.append("%s/%s %s want %.2f got %.2f" % [gi.get_parent().name, gi.name, z, want, gw])
	return bad


func _dmg_fx_tick(far := false) -> void:
	var now := Time.get_ticks_msec() * 0.001
	for part in _dmg_fx:
		var fx: Array = _dmg_fx[part]
		var sp: MeshInstance3D = fx[2]
		var w := float(_dmg.get(part, 0.0))
		var i := 0 if String(part).begins_with("l_") else 1
		var anchor: Node3D
		var off := Vector3.ZERO
		match String(part):
			"head":
				anchor = head
				off = Vector3(0, 0.5, 0)
			"torso":
				anchor = torso
				off = Vector3(0.6, 2.0, -0.6)
			"l_arm", "r_arm":
				anchor = forearms[i] if i < forearms.size() else null
			_:
				anchor = shins[i] if i < shins.size() else null
		var on := not far and w >= DMG_FX_FROM and anchor != null and anchor.is_visible_in_tree()  # (far: the silhouette, the parts hidden)
		for j in 2:
			(fx[j] as Node3D).visible = on
		if not on:
			sp.visible = false
			continue
		var hurt := clampf((w - DMG_FX_FROM) / (1.0 - DMG_FX_FROM), 0.0, 1.0)
		var at := to_local(anchor.to_global(off))
		for j in 2:  # two puffs half a cycle apart, rising and spreading, drifting back
			var u := fmod(now * 0.6 + float(fx[3]) + j * 0.5, 1.0)
			var sm: MeshInstance3D = fx[j]
			sm.position = at + Vector3(0, 0.4 + u * 4.0, u * 1.2)
			sm.scale = Vector3.ONE * (1.4 + u * 3.6) * (0.6 + 0.6 * hurt)
			sm.transparency = _puff_fade(u)
		_spark_tick(sp, at + Vector3(0, 0.1, 0), Vector3(0.7, 0.6, 0.7), hurt, float(fx[3]))


## Damage FX steady on wingmates (the Developer 2026-10-17: "damaged wingmate TSFs have the damage
## effect flicker and pop"): a smoke puff fades in as it leaves and out as it spreads, instead of
## snapping from its biggest back to its smallest each cycle; transparency for a cycle position u.
static func _puff_fade(u: float) -> float:
	return 1.0 - sin(PI * clampf(u, 0.0, 1.0))


## A crackle of sparks off a hurt part (hurt 0-1; below 0 none): short bursts on a steady beat, each
## held still where it flew out and fading over its life (seeded by the beat, not a coin toss every
## frame: a spark blinking on one frame and off the next, at the animation LOD's 2nd-8th frame
## updates, read as flicker and pop). More often the worse it is.
func _spark_tick(sp: MeshInstance3D, at: Vector3, spread: Vector3, hurt: float, phase: float) -> void:
	if hurt < 0.0:
		sp.visible = false
		return
	var per := lerpf(1.1, 0.45, clampf(hurt, 0.0, 1.0))
	var beat := Time.get_ticks_msec() * 0.001 / per + phase * 7.0
	var v := fmod(beat, 1.0)
	const LIFE := 0.28
	sp.visible = v < LIFE
	if not sp.visible:
		return
	var n := floorf(beat)
	var h := Vector3(fmod(sin(n * 12.9898 + phase) * 43758.5453, 1.0), fmod(sin(n * 78.233 + phase) * 24634.6345, 1.0), fmod(sin(n * 39.425 + phase) * 15731.743, 1.0)).abs()
	sp.position = at + (h * 2.0 - Vector3.ONE) * spread
	sp.scale = Vector3.ONE * (0.5 + 0.7 * h.x) * (1.0 - 0.4 * v / LIFE)
	sp.transparency = v / LIFE


## Build (or reuse) every part's merged mesh, then the far silhouettes. lt: the upper armour
## material (it carries the camo pattern, if any).
## After posing the pivots by hand (preview tools with processing off): a style that draws from its pivots
## (t89n's skinned body) catches up with them. _pose does this itself every frame.
func sync_style_pose() -> void:
	if is_v3(style):
		MechV3.pose_extra(self)  # (its pauldrons follow the arms just posed)
	elif style_state.has("skel"):  # (t89n's own; any other old style only carries the pylon guns' marks, and posing it closed the game. A player's crash, 120 mm on the TYPE-89 OLD TEST)
		MechT89N.pose_extra(self)


## n clinging, on these parts (Swarm.latched_parts: one CLING_PARTS index each; missing ones from
## CLING_ORDER). A part that's full (no more places drawn on it) puts the rest on the torso.
## seeds: each clinger's own (Swarm.latched_seeds, the same order as parts): its looks (swarm.gdshader solo_w).
func set_clingers(n: int, parts := PackedByteArray(), seeds := PackedFloat32Array()) -> void:
	if _cling_mesh == null:
		_cling_mesh = BetaMeshes.tank()
	var want: Array[Vector2i] = []
	var used := {}
	for i in n:
		if want.size() >= CLING_DRAW_MAX:
			break  # (CLING_DRAW_MAX drawn, the first ones on (the swarm spreads them over the parts): the load still counts them all)
		var pi := int(parts[i]) if i < parts.size() else int(CLING_ORDER[i % CLING_ORDER.size()])
		if pi < 0 or pi >= CLING_AT.size():
			pi = 0
		var k := int(used.get(pi, 0))
		if k >= _spots_on(pi):
			pi = 0
			k = int(used.get(0, 0))
			if k >= _spots_on(0):
				continue  # (more than can be drawn: the load still counts them)
		used[pi] = k + 1
		want.append(Vector2i(pi, k))
	while _clingers.size() > want.size():
		_clingers.pop_back().queue_free()
		_cling_spot.pop_back()
	for i in want.size():
		if i >= _clingers.size():
			var mi := MeshInstance3D.new()
			mi.mesh = _cling_mesh
			mi.material_override = BetaMeshes.chew_mat(number * 5 + i)  # (each on its own cycle; its hold: _place_clinger)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_clingers.append(mi)
			_cling_spot.append(Vector2i(-1, -1))
		(_clingers[i] as GeometryInstance3D).set_instance_shader_parameter("solo_w", seeds[i] if i < seeds.size() else 0.0)
		if _cling_spot[i] != want[i]:
			_cling_spot[i] = want[i]
			_chew_s.resize(_clingers.size())
			_chew_t.resize(_clingers.size())
			_place_clinger(i)
	_chew_s.resize(_clingers.size())
	_chew_t.resize(_clingers.size())


static func _spots_on(pi: int) -> int:
	return (CLING_AT[pi - 1 if pi % 2 == 1 and pi >= 3 else pi] as Array).size()


## Breach (BreachScene): only the drag-out's own BETA at the hatch; the rest moved round the back.
func set_hatch_clear(on: bool) -> void:
	if on == hatch_clear:
		return
	hatch_clear = on
	for i in _clingers.size():
		_place_clinger(i)


## The one on the chest over the hatch (HatchCam's puppet takes its place), or null.
func hatch_clinger() -> MeshInstance3D:
	for i in _clingers.size():
		if _cling_spot[i] == Vector2i(0, 0):
			return _clingers[i]
	return null


## [node, offset, basis, hold] for a (part, place): the right side's mirror the left's.
func _spot(sp: Vector2i) -> Array:
	var e: Array
	var nm: String
	var mir := false
	if sp.x == 0 and hatch_clear and CLING_CLEAR.has(sp.y):
		e = CLING_CLEAR[sp.y]
		nm = String(e[0])
	else:
		mir = sp.x >= 3 and sp.x % 2 == 1
		e = CLING_AT[sp.x - 1 if mir else sp.x][sp.y]
		nm = String(e[0]) if sp.x < 2 else ("r_" if mir else "l_") + String(e[0])
	var m := Vector3(-1, 1, 1) if mir else Vector3.ONE
	var up := ((e[2] as Vector3) * m).normalized()
	var fr := ((e[3] as Vector3) * m).slide(up).normalized()
	return [nm, (e[1] as Vector3) * m, Basis(up.cross(-fr), up, -fr), int(e[4])]


## Clinger i's hold (BetaMeshes.CLING_*).
func _hold_of(i: int) -> int:
	return int(_spot(_cling_spot[i])[3]) if i < _cling_spot.size() and _cling_spot[i].x >= 0 else 0


func _part(nm: String) -> Node3D:
	match nm:
		"torso":
			return torso
		"head":
			return head if head != null else torso
	var i := 0 if nm.begins_with("l_") else 1
	var arr: Array = {"arm": arms, "fore": forearms, "leg": legs, "shin": shins, "unit": units}.get(nm.substr(2), [])
	return arr[i] if i < arr.size() and arr[i] != null else torso


func _place_clinger(i: int) -> void:
	var sp := _spot(_cling_spot[i])
	var mi := _clingers[i]
	var par := _part(sp[0])
	if mi.get_parent() != par:
		if mi.get_parent() != null:
			mi.get_parent().remove_child(mi)
		par.add_child(mi)
	mi.transform = Transform3D((sp[2] as Basis).scaled(Vector3.ONE * CLING_SCALE), sp[1])
	mi.material_override = BetaMeshes.chew_mat(number * 5 + i, int(sp[3]))
	# (the drag-out: the ones on the head, arms and legs, all round the hatch and the feeds on it,
	# aren't drawn; the chest's go round the back, the jump units' are behind it already)
	var pk := _cling_spot[i].x
	mi.visible = not (hatch_clear and pk >= 1 and pk <= 5)
	if i < _chew_t.size():
		_chew_t[i] = 0.0


## World positions of the clinging BETA (so they can be shot off).
func clinger_points() -> Array:
	var out := []
	for mi in _clingers:
		out.append(mi.global_position + get_node("/root/Game").origin)  # by path: keeps preview tools (no autoloads) compiling
	return out


## The clingers eating (drawn close: _far_lod false): each one's tear flings scraps off its bite
## (Gore.scrap) and its bite scar grows. Seen only: nothing here feeds back into the damage.
func _chew(dt: float) -> void:
	var g = get_node_or_null("/root/Game")
	if g == null or g.swarm == null or not is_visible_in_tree():
		return
	var bt: float = g.swarm._bt
	var o: Vector3 = g.origin
	for i in _clingers.size():
		var mi := _clingers[i]
		if not mi.visible:
			continue
		var ph := BetaMeshes.chew_ph(number * 5 + i)
		var s := BetaMeshes.chew_s(bt, ph)
		var was := _chew_s[i] if _chew_t[i] > 0.0 else s  # (just put there: from where it is now)
		_chew_s[i] = s
		_chew_t[i] += dt
		var tear := was < BetaMeshes.CHEW_TEAR and s >= BetaMeshes.CHEW_TEAR
		var bite := was < BetaMeshes.CHEW_BITE and s >= BetaMeshes.CHEW_BITE
		if (tear or bite) and g.gore != null:
			var xf := mi.global_transform
			var at := xf * BetaMeshes.chew_mouth(_hold_of(i))
			var out := (xf.basis.y.normalized() + xf.basis.z.normalized() * (0.8 if tear else 0.2)).normalized()
			g.gore.scrap(at + o, out, bite and randf() < 0.35)
		if tear:
			_scar(i)


## The bite scar's mesh and material (torn metal: the props' surface detail over its colours),
## made once: for the mission's shader warm-up too (main.gd), not on the first bite mid-fight.
static func scar_items() -> Array:
	if _scar_mesh == null:
		_scar_mesh = BetaMeshes.bite_scar()
		_scar_mat = StandardMaterial3D.new()
		_scar_mat.vertex_color_use_as_albedo = true
		_scar_mat.vertex_color_is_srgb = true
		_scar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		_scar_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		PropDetail.std(_scar_mat, "metal", 0.6)
	return [[_scar_mesh, _scar_mat]]


## The bite scar under clinger i's mouth: made the first time it tears there, a little bigger
## every bite while it stays (up to full size after SCAR_GROW s); left there when it goes.
func _scar(i: int) -> void:
	if _hold_of(i) == BetaMeshes.CLING_HEAD:
		return  # (astride the head its mouth is over the visor's curve, not on a plate: the scar stood off it as a dark star on top of the head once the clinger was gone, the Developer's playtest 2026-11-11 "destroyed model here ... its on my head")
	var sp := _cling_spot[i]
	var key := sp.x * 16 + sp.y + (100 if hatch_clear and sp.x == 0 and CLING_CLEAR.has(sp.y) else 0)
	var sc: MeshInstance3D = _scars.get(key)
	if sc == null:
		scar_items()
		sc = MeshInstance3D.new()
		sc.mesh = _scar_mesh
		sc.material_override = _scar_mat
		sc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mi := _clingers[i]
		mi.get_parent().add_child(sc)
		sc.layers = mi.layers
		var lx := mi.transform
		sc.transform = Transform3D(lx.basis.orthonormalized().scaled(Vector3.ONE * 0.01), lx * (BetaMeshes.chew_mouth(_hold_of(i)) + Vector3(0, -0.1, 0)))
		_scars[key] = sc
	var k := clampf(_chew_t[i] / SCAR_GROW, 0.0, 1.0)
	sc.scale = Vector3.ONE * maxf(sc.scale.x, lerpf(0.35, 1.6, k))  # (never shrinks: a new one there carries on)


func blow_apart() -> void:
	blown = true
	set_clingers(0)
	hips.visible = false
	if _sil:
		_sil.visible = false


## Knocked out: slumped and dark.
var _wreck_painted := false


func wreck(topple := true) -> void:
	set_clingers(0)
	stance = 0.0
	throttle = 0.0
	thrust_dir = Vector3.ZERO
	unit_health = [0.0, 0.0]  # both units gutted: smoke and sparks pour off them
	if topple:  # (not when it's shot out of the sky: then it just falls, burning)
		rotation = Vector3(0.0, rotation.y, 1.2)
	if _wreck_painted:
		return  # (a self-destruct wrecks it twice, the breakup then the death: painted once; the second
		# pass cost 3-4 ms of that frame and took the plain materials' paint down to 0.09; perf 2026-11-17)
	_wreck_painted = true
	for c in find_children("*", "MeshInstance3D", true, false):
		if c in flames or c in _hazes or c.is_queued_for_deletion():
			continue  # (the clingers: freed by set_clingers(0) above, there until the frame's end)
		var d := _dark_of((c as MeshInstance3D).material_override)
		if d != null:
			(c as MeshInstance3D).material_override = d


## The wreck's darkened paint, one copy per material shared by every wreck (the materials are shared:
## MechModel's static caches). Made when a machine is built (warm_wreck_paint), not in the frame it dies:
## a self-destruct's frame spent 2-5 ms making them (perf 2026-11-17); before, a copy per mesh, 7-9 ms
## (the sortie audit 2026-10-16).
static var _dark := {}  # material -> its darkened copy


static func _dark_of(m: Material) -> Material:
	if m == null:
		return null
	var d: Material = _dark.get(m)
	if d != null:
		return d
	if m is StandardMaterial3D:
		var sd := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
		sd.albedo_color = sd.albedo_color * 0.3
		d = sd
	elif m is ShaderMaterial:
		var hd := (m as ShaderMaterial).duplicate() as ShaderMaterial
		var k := Color(0.3, 0.3, 0.3).srgb_to_linear().r  # as albedo_color * 0.3 does it
		hd.set_shader_parameter(&"tint", Vector3(k, k, k))
		d = hd
	else:
		return null
	if _dark.size() > 512:
		_dark.clear()  # (a long session's worth of liveries: start again)
	_dark[m] = d
	return d


func warm_wreck_paint() -> void:
	if not is_inside_tree():
		return  # (the lobby's, the hangar's, a preview never put in a mission: theirs made if it ever wrecks)
	for c in find_children("*", "MeshInstance3D", true, false):
		if not (c in flames or c in _hazes or c in _clingers):
			_dark_of((c as MeshInstance3D).material_override)
