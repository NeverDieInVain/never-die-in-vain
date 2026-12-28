class_name MechT89N
extends RefCounted
## The Type-89 on its NEW skeleton (MechModel style "t89n"), round 5 (2026-10-14, docs/tsf_t89n_mesh.md): the
## Developer's Meshy model of the simplified design (models-inbox/t89n/t89-simplified-splitapart.fbx, not in
## git) as ONE SKINNED MESH, its shape kept as Meshy made it, on the t89n skeleton (MechModel.RIG_T89N, the
## joints fitted to the model's own joint drums). Built in Blender (tools/blender/t89n_mesh_build.py ->
## assets/tsf/t89n/t89n_skin.glb, rig.json): remeshed and reduced per part, every armour plate weighted 1.0 to
## ONE bone (rigid: no plate ever bends), a short blend only where a plate runs across a joint. Three meshes
## on the same skin: near (~22k triangles), mid (past NEAR_M) and far (the far silhouette, posed on the CPU).
##
## The skeleton follows MechModel's pivots: MechModel poses hips, torso, head, arms, forearms, legs, shins and
## feet exactly as for every style (the planted IK gait, stance, jump, NOE, HAF, aim, reload, knock-down, limb
## loss...), and pose_extra (called at the end of every _pose) turns each bone to its pivot. The bones' rest
## frames map the model's A-pose onto MechModel's rest (every limb straight down its node's -Y, knees and
## elbows hinging on the node's X), so the A-pose's splay straightens at rest and the stance gives it back.
## Extra pivots (pose_extra):
##   ShoulderBlockL/R  on the torso at the shoulder cap: the shoulder unit, following a little of the arm's pitch
##   HipGuardL/R       on the hips at the hip joint: the tall thigh plates, swung part way with their thighs
##   FrontSkirt        on the hips along its top edge: swung forward ahead of the leading thigh
##   RearSkirt         on the hips along its top edge: lifted as a thigh swings back under it
##   Toe               on each foot at the toe cap's hinge: kept flat on the ground as the heel lifts
## The model's hands ride hand bones: shown when the gun brings no hand of its own, folded away when it does.
##
## No jump units or pintles yet (MechModel.no_units / no_pintles). Paint: every face corner carries a livery
## ROLE (main, lower, dark, frame, accent, glow) and a SHADE (baked AO) in its UV (u role + 0.5, v 1 - shade);
## they become vertex colours from this machine's livery (cached per paint).

const SKIN_GLB := "res://assets/tsf/t89n/t89n_skin.glb"
const RIG_JSON := "res://assets/tsf/t89n/rig.json"
const ROLE_KEYS := ["lt", "lo", "dk", "fr", "red", "glow", "jt"]  # (jt: the joints' mid grey, from the frame and the armour)
## The two-tone: the lower armour (hips, skirts, legs, feet) this much of the main armour's tone; the joints'
## grey this far from the frame toward the main armour.
const LOWER_TONE := 0.78
const JOINT_TONE := 0.42
## Metres from the camera past which the mid mesh stands in for the near one (the far silhouette takes over
## at MechModel.lod_far as for every style).
const NEAR_M := 110.0
## How much of its arm's pitch a shoulder block follows; of its thigh's swing (forward, back) and splay a hip
## guard follows; of the leading thigh's forward swing (past 15 degrees) the front skirt follows.
const BLOCK_FOLLOW := 0.3
const GUARD_FOLLOW := Vector2(0.8, 0.25)
const GUARD_SPLAY := 0.6
const SKIRT_FOLLOW := 0.6
const RSKIRT_FOLLOW := 0.7
## Degrees the shoulder blocks nod (and roll out) a beat after each strike, and the hip guards kick out on it.
const BLOCK_NOD := 3.5
const GUARD_FLAP := 8.0

## The joints in the mesh (Godot axes: x the machine's right, y up, z back; metres; the right side, the left
## mirrored), as the Blender build wrote them (rig.json). MechModel.RIG_T89N is these as limb lengths and offsets.
static var J := {}
static var _src := {}  # level -> [verts, normals, roles (bytes), shades, indices, bones, weights]
static var _bind_names := PackedStringArray()  # the meshes' bone indices -> bone names
static var _bind := {}  # bone name -> its rest frame in the mesh (Transform3D, model space)
static var _cache := {}  # paint key + level -> ArrayMesh


static func _sx(v: Vector3, side: float) -> Vector3:
	return Vector3(side * v.x, v.y, v.z)


## The joint on a side (-1 left, 1 right).
static func joint(name: String, side := 1.0) -> Vector3:
	return _sx(J[name], side)


## A limb's rest frame in the mesh: at its joint, -Y down the limb to the next joint, X square to it (the hinge:
## MechModel bends knees and elbows about the node's X).
static func _limb_frame(at: Vector3, to: Vector3) -> Transform3D:
	var y := (at - to).normalized()
	var x := (Vector3.RIGHT - y * y.x).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), at)


static func _frames() -> void:
	if not _bind.is_empty():
		return
	var js: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RIG_JSON))["joints"]
	for k in js:
		var p: Array = js[k]
		J[k] = Vector3(p[0], p[1], p[2])
	# (RIG_T89N must be these joints as lengths: a rebuild that moved a joint without it would tear the body.)
	var R := MechModel.RIG_T89N
	for chk: Array in [["thigh_l", "hipj", "knee"], ["shin_l", "knee", "ankle"]]:
		if absf(float(R[chk[0]]) - (J[chk[1]] as Vector3).distance_to(J[chk[2]])) > 0.01:
			push_warning("MechT89N: RIG_T89N %s %.3f, the mesh's %.3f (rig.json)" % [chk[0], R[chk[0]], (J[chk[1]] as Vector3).distance_to(J[chk[2]])])
	_bind["hips"] = Transform3D(Basis(), J["hips"])
	_bind["torso"] = Transform3D(Basis(), J["waist"])
	_bind["head"] = Transform3D(Basis(), J["neck"])
	_bind["skirt"] = Transform3D(Basis(), J["skirt"])
	_bind["rskirt"] = Transform3D(Basis(), J["rskirt"])
	_bind["hatch"] = Transform3D(Basis(), J["hatch"])
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var sd := "_l" if i == 0 else "_r"
		_bind["block" + sd] = Transform3D(Basis(), joint("shoulder", side))
		_bind["arm" + sd] = _limb_frame(joint("shoulder", side), joint("elbow", side))
		_bind["fore" + sd] = _limb_frame(joint("elbow", side), joint("grip", side))
		_bind["hand" + sd] = Transform3D(_bind["fore" + sd].basis, joint("wrist", side))
		_bind["guard" + sd] = Transform3D(Basis(), joint("guard", side))
		_bind["leg" + sd] = _limb_frame(joint("hipj", side), joint("knee", side))
		_bind["shin" + sd] = _limb_frame(joint("knee", side), joint("ankle", side))
		_bind["foot" + sd] = Transform3D(Basis(), joint("ankle", side))
		_bind["toe" + sd] = Transform3D(Basis(), joint("ball", side))


static func _load() -> void:
	if not _src.is_empty():
		return
	_frames()
	var ps: PackedScene = load(SKIN_GLB)
	var root := ps.instantiate()
	for mi: MeshInstance3D in root.find_children("t89n_*", "MeshInstance3D", true, false):
		var lvl := String(mi.name).substr(5)
		if _bind_names.is_empty() and mi.skin:
			for b in mi.skin.get_bind_count():
				_bind_names.append(String(mi.skin.get_bind_name(b)))
		var arr := mi.mesh.surface_get_arrays(0)
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var roles := PackedByteArray()
		var shades := PackedFloat32Array()
		roles.resize(uv.size())
		shades.resize(uv.size())
		for j in uv.size():
			roles[j] = clampi(int(uv[j].x), 0, ROLE_KEYS.size() - 1)
			shades[j] = 1.0 - uv[j].y  # (glTF's v runs down: the exporter wrote 1 - shade)
		_src[lvl] = [arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], roles, shades, arr[Mesh.ARRAY_INDEX],
			arr[Mesh.ARRAY_BONES], arr[Mesh.ARRAY_WEIGHTS]]
	root.free()


## A level's mesh in this paint (cached per paint): vertex colours from the roles and shades, skinned.
static func level_mesh(lvl: String, pal: Array, key: String) -> ArrayMesh:
	var ck := key + "#" + lvl
	if _cache.has(ck):
		return _cache[ck]
	var s: Array = _src[lvl]
	var v: PackedVector3Array = s[0]
	var roles: PackedByteArray = s[2]
	var shades: PackedFloat32Array = s[3]
	var cols := PackedColorArray()
	cols.resize(v.size())
	for j in v.size():
		var c: Color = pal[roles[j]]
		var k := shades[j] if c.a > 0.5 else 1.0
		cols[j] = Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0), c.a)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = s[1]
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = s[4]
	arr[Mesh.ARRAY_BONES] = s[5]
	arr[Mesh.ARRAY_WEIGHTS] = s[6]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_cache[ck] = am
	return am


## The palette by role from this machine's paints (P: MechModel's). A camo scheme's armour (paint white,
## alpha 0.5) takes its base colour: the skin has no pattern UVs.
static func palette(m: MechModel, P: Dictionary) -> Array:
	var pal := []
	for rk in ROLE_KEYS:
		if rk == "jt":
			var f: Color = pal[3]
			var l: Color = pal[0]
			pal.append(Color(lerpf(f.r, l.r * 0.85, JOINT_TONE), lerpf(f.g, l.g * 0.85, JOINT_TONE), lerpf(f.b, l.b * 0.85, JOINT_TONE), 1.0))
			continue
		var c: Color = P[rk]
		if rk == "lo" and absf(c.a - 0.5) >= 0.1:
			var lt: Color = P["lt"]
			c = Color(lt.r * LOWER_TONE, lt.g * LOWER_TONE, lt.b * LOWER_TONE, lt.a)  # (the two-tone: the lower armour a shade darker)
		if absf(c.a - 0.5) < 0.1:
			c = Livery.col(m.livery, "main") if rk in ["lt", "lo"] else Color(c.r, c.g, c.b)
			c.a = 1.0
		if rk == "glow":
			c = Color(1.0, 0.7, 0.25, 0.0)  # the eyes and lamps: unlit, the Kagerou's amber
		pal.append(c)
	return pal


static func build(m: MechModel, P: Dictionary) -> void:
	_load()
	MechV2.strip(m, false)  # (no v1 boxes; no pintle mounts)
	m.no_units = true
	m.no_pintles = true
	for i in 2:  # (hidden for good: MechModel._pose leaves them alone with no_units)
		m.units[i].visible = false
		m._unit_stub[i].visible = false
		m._unit_smoke[i].visible = false
		m._unit_spark[i].visible = false
	m.planted_gait = true  # (the IK gait: feet planted, MechModel._pg_ik)
	var rtype := String(m.livery.get("rifle", ""))
	var pal := palette(m, P)
	var key := "%s" % [pal]
	var hips_at: Vector3 = J["hips"]
	var blocks: Array[Node3D] = []
	var guards: Array[Node3D] = []
	var toes: Array[Node3D] = []
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var blk := m._node(m.torso, joint("shoulder", side) - J["waist"])
		blk.name = "ShoulderBlock" + ("L" if i == 0 else "R")
		blocks.append(blk)
		var gd := m._node(m.hips, joint("guard", side) - hips_at)
		gd.name = "HipGuard" + ("L" if i == 0 else "R")
		guards.append(gd)
		var toe := m._node(m.feet[i], joint("ball", side) - joint("ankle", side))
		toe.name = "Toe"
		toes.append(toe)
		# The markings: the shoulder units' outer ends, the shins' outer faces.
		m._decal(blk, "l_shoulder" if i == 0 else "r_shoulder", Vector3(side * 2.45, 1.25, -0.19), PI, 1.0)  # (on the pod's front face: its outer end is open)
	var skirt := m._node(m.hips, J["skirt"] - hips_at)
	skirt.name = "FrontSkirt"
	var rskirt := m._node(m.hips, J["rskirt"] - hips_at)
	rskirt.name = "RearSkirt"
	# The skeleton, on the hips (so the far LOD and a blown-apart machine hide it with the rest).
	var sk := Skeleton3D.new()
	sk.name = "T89NSkeleton"
	var skin := Skin.new()
	for b in _bind_names.size():
		var bn := _bind_names[b]
		sk.add_bone(bn)
		skin.add_named_bind(bn, (_bind[bn] as Transform3D).affine_inverse())
	m.hips.add_child(sk)
	var mis: Array[MeshInstance3D] = []
	for lvl in ["near", "mid"]:
		var mi := MeshInstance3D.new()
		mi.name = "T89N_" + lvl
		mi.mesh = level_mesh(lvl, pal, key)
		mi.skin = skin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-10, -14, -9), Vector3(20, 25, 18))  # (posed: the bounds of any pose, hips frame)
		if lvl == "near":
			mi.visibility_range_end = NEAR_M
			mi.visibility_range_end_margin = 6.0
		else:
			mi.visibility_range_begin = NEAR_M
			mi.visibility_range_begin_margin = 6.0
		sk.add_child(mi)
		mi.skeleton = NodePath("..")
		mis.append(mi)
	var idx := {}
	for b in _bind_names.size():
		idx[_bind_names[b]] = b
	m.style_state = {"skel": sk, "mis": mis, "blocks": blocks, "guards": guards, "toes": toes, "skirt": skirt, "rskirt": rskirt,
		"pal": pal, "key": key, "idx": idx, "hands": not WeaponMeshes.has_hand(rtype)}


## After MechModel._pose: the extra pivots to their share of their limbs' swing, then every bone to its pivot
## (in the hips' frame, where the skeleton is). Lost limbs fold up into their joint (pose scale ~0: the plates
## weighted to them go with them).
static func pose_extra(m: MechModel) -> void:
	var st: Dictionary = m.style_state
	if st.is_empty():
		return
	var blocks: Array = st["blocks"]
	var guards: Array = st["guards"]
	var toes: Array = st["toes"]
	# Walking and running, the heavy blocks and plates lag each strike: the blocks nod a beat after the chest,
	# the hip guards kick out on the impact and settle.
	var gk := m._amp * (1.0 - m._air) if m.grounded else 0.0
	var qs := fposmod(m._ph / PI, 1.0)
	var nod := deg_to_rad(BLOCK_NOD) * MechModel.pulse(qs, 0.22, 0.1, 0.1) * gk
	var flap := deg_to_rad(GUARD_FLAP) * MechModel.pulse(qs, 0.08, 0.08, 0.08) * gk
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var ap := (m.arms[i].basis as Basis).get_euler()
		(blocks[i] as Node3D).rotation = Vector3(clampf(ap.x * BLOCK_FOLLOW, -0.15, 0.3) - nod, 0.0, -side * nod * 0.5)  # (clamped: a raised arm (HAF, a fall) never swings the pod into the chest)
		var lr: Vector3 = m.legs[i].rotation
		(guards[i] as Node3D).rotation = Vector3(maxf(lr.x, 0.0) * GUARD_FOLLOW.x + minf(lr.x, 0.0) * GUARD_FOLLOW.y - flap * 0.5, 0.0, lr.z * GUARD_SPLAY + side * flap)
		# The toe flat on the ground as the heel lifts (on the legs; in the air it hangs with the foot).
		var fb: Basis = m.hips.basis * m.legs[i].basis * m.shins[i].basis * m.feet[i].basis
		var fz := fb * Vector3.FORWARD
		var pitch := asin(clampf(fz.y / maxf(fz.length(), 0.001), -1.0, 1.0))  # (+ toe up)
		var hx: Transform3D = m.hips.transform * m.legs[i].transform * m.shins[i].transform * m.feet[i].transform
		var hy := (hx * (toes[i] as Node3D).position).y - (toes[i] as Node3D).position.y - m._ankle  # (the hinge off the ground, model frame: 0 standing)
		var on := 0.0 if m.fallen else (1.0 - m._air) * clampf(1.0 - hy / 0.6, 0.0, 1.0)
		(toes[i] as Node3D).rotation.x = clampf(-pitch, 0.0, deg_to_rad(50.0)) * on
	var lead := maxf(maxf(m.legs[0].rotation.x, m.legs[1].rotation.x) - deg_to_rad(15.0), 0.0)  # (past the standing pose's forward thigh)
	var skirt: Node3D = st["skirt"]
	skirt.rotation.x = lead * SKIRT_FOLLOW
	# The rear skirt (a flap over the seat) lifts as either thigh swings back past 5 degrees, and a little as one
	# comes up high in front, so the thighs never go through it.
	var l0: float = m.legs[0].rotation.x
	var l1: float = m.legs[1].rotation.x
	var trail := maxf(-minf(l0, l1) - deg_to_rad(5.0), 0.0)
	var high := maxf(maxf(l0, l1) - deg_to_rad(40.0), 0.0)
	var rskirt: Node3D = st["rskirt"]
	rskirt.rotation.x = -(trail * RSKIRT_FOLLOW + high * 0.3)
	# --- the bones
	var sk: Skeleton3D = st["skel"]
	var ix: Dictionary = st["idx"]
	var tor := m.torso.transform
	sk.set_bone_pose(ix["hips"], Transform3D.IDENTITY)
	sk.set_bone_pose(ix["skirt"], skirt.transform)
	sk.set_bone_pose(ix["rskirt"], rskirt.transform)
	# The chest hatch (the breastplate block) on MechModel's hatch pivot (boarding opens it).
	var hp: Transform3D = m.hatch_pivot.transform if m.hatch_pivot else Transform3D(Basis(), J["hatch"] - J["waist"])
	sk.set_bone_pose(ix["hatch"], tor * hp)
	sk.set_bone_pose(ix["torso"], tor)
	var hd := tor * m.head.transform
	if not m.head.visible:
		hd.basis = hd.basis.scaled(Vector3.ONE * 0.001)
	sk.set_bone_pose(ix["head"], hd)
	for i in 2:
		var sd := "_l" if i == 0 else "_r"
		var side := -1.0 if i == 0 else 1.0
		var arm: Node3D = m.arms[i]
		sk.set_bone_pose(ix["block" + sd], tor * (blocks[i] as Node3D).transform)
		var ax := tor * arm.transform
		var fx := ax * m.forearms[i].transform
		if not arm.visible:
			ax.basis = ax.basis.scaled(Vector3.ONE * 0.001)
			fx = ax
		sk.set_bone_pose(ix["arm" + sd], ax)
		sk.set_bone_pose(ix["fore" + sd], fx)
		# The hand rides the forearm from the wrist; folded away when the gun brings its own.
		var wr: Vector3 = (_bind["fore" + sd] as Transform3D).affine_inverse() * joint("wrist", side)
		var hx2 := fx * Transform3D(Basis(), wr)
		if not st["hands"] or not arm.visible:
			hx2.basis = hx2.basis.scaled(Vector3.ONE * 0.001)
		sk.set_bone_pose(ix["hand" + sd], hx2)
		sk.set_bone_pose(ix["guard" + sd], (guards[i] as Node3D).transform)
		var lx: Transform3D = m.legs[i].transform
		var sx := lx * m.shins[i].transform
		var ft := sx * m.feet[i].transform
		if not m.shins[i].visible:
			sx.basis = sx.basis.scaled(Vector3.ONE * 0.001)
			ft = sx
		sk.set_bone_pose(ix["leg" + sd], lx)
		sk.set_bone_pose(ix["shin" + sd], sx)
		sk.set_bone_pose(ix["foot" + sd], ft)
		sk.set_bone_pose(ix["toe" + sd], ft * (toes[i] as Node3D).transform)


## The far silhouette's mesh arrays as posed now (model frame): the far level skinned on the CPU, in this
## machine's paint. Appended by MechModel._bake_silhouette to whatever box parts it has.
static func far_arrays(m: MechModel, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray,
		uvs: PackedVector2Array, idx: PackedInt32Array) -> void:
	var st: Dictionary = m.style_state
	if not st.has("skel"):
		return
	pose_extra(m)
	var sk: Skeleton3D = st["skel"]
	var hx := m.hips.transform
	var mats: Array[Transform3D] = []
	for b in _bind_names.size():
		mats.append(hx * sk.get_bone_pose(b) * (_bind[_bind_names[b]] as Transform3D).affine_inverse())
	var am := level_mesh("far", st["pal"], st["key"])
	var arr := am.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var base := verts.size()
	for j in v.size():
		var p := Vector3.ZERO
		var q := Vector3.ZERO
		for k in 4:
			var wk := w[j * 4 + k]
			if wk > 0.0:
				var t: Transform3D = mats[bo[j * 4 + k]]
				p += (t * v[j]) * wk
				q += (t.basis * n[j]) * wk
		verts.append(p)
		norms.append(q.normalized())
		uvs.append(Vector2.ZERO)
	cols.append_array(arr[Mesh.ARRAY_COLOR])
	for j in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
		idx.append(base + j)


## The skinned meshes (the damage scorch reaches them; the debris and the silhouette leave them out).
static func meshes(m: MechModel) -> Array:
	return m.style_state.get("mis", [])
