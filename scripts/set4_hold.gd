class_name Set4Hold
extends Node3D
## A THING IN A SET 4 PILOT'S RIGHT HAND (the Developer 2026-11-02: "whip up some croaka cola and cigarette / cigar
## models for smoking drinking etc", "coffee model"): the prop (assets/iso/props/hand, tools/blender/hand_props.py) on
## the hand bone, held in front of her; every cycle a sip or a drag (Hold_R / Sip_R) over the right arm alone (Set4Pilot.ap_up: so a seated
## pilot sips or draws without getting up), a lit end's smoke curling up and a puff out after each drag. Done after
## LIFE goes (smoked down, drunk): finished. Set4Pilot.set_smoke makes and frees it, as ChibiRig.set_smoke a ChibiSmoke.

signal finished

const DIR := "res://assets/iso/props/hand/%s.glb"
## kind -> [model ("" a plain box), seconds a cycle, goes, smoked]
const KINDS := {
	"cig": ["cigarette", 9.0, 6, true],
	"cigar": ["cigar", 11.0, 8, true],
	"croaka": ["croaka_can", 10.0, 5, false],
	"can": ["croaka_can", 10.0, 5, false],  # (another can: the same can in the drink's own colour)
	"coffee": ["coffee_mug", 12.0, 5, false],
	"packet": ["", 8.0, 5, false],
}
## The PEEPMASTER's names (lounge.gd VEND) with a model of their own (the Developer 2026-11-02: "the peepmaster
## contains everything, cola, coffefe, cigarettes etc")
const ITEMS := {"COFEFE": "coffee", "CROAKA COLA": "croaka"}
## Where it sits in her hand (the Developer 2026-11-02: "hand needs positioning around the cigar cigarette etc"): the
## Meshy hands are one piece on the hand bone (their fingers don't bend), so the thing is placed against the hand's own
## mesh, measured once per model (_hand_frame: the hand's vertices in the bone's frame; F the fingers' way, N out of the
## palm, A across to the thumb): a can or a mug in the palm, upright across it, its top to the thumb; a cigarette or a
## cigar through the fingers near their tips, the mouth end on the palm's side. It stays put there; Set4Reach brings the
## hand to her lips.
## Where along a smoke her fingers hold it (its own metres: a fifth of the way from the filter)
const HELD_AT := {"cig": Vector3(0, -0.011, 0), "cigar": Vector3(0, -0.019, 0)}
## Her fingers round it, where her model has them (tools/blender/pilot_fingers.py: the mitten and thumb, the grips baked
## on her own hand; the Developer 2026-11-02 "try mitten thumb"): Set4Pilot.own_grip
const GRIP_OF := {"cig": "pinch", "cigar": "pinch", "croaka": "can", "can": "can", "coffee": "mug", "packet": "can"}
const PALM := {"croaka": 0.03, "can": 0.03, "packet": 0.016, "coffee": 0.036}  # (real metres: the palm to the thing's axis)
static var _frames := {}  # model path -> the hand frame
## THE DEVELOPER'S HOLDS (2026-11-03: "i saved a position for cigs and cans", the clothing studio's SAVE HOLD):
## data/prop_holds.json, "<prop model> @ <rig file>": the prop on hand_r in cm and degrees off the bone (its own
## axes). Hers for this rig if saved, else the same prop's on any rig (they share one skeleton); else the measured place.
const HOLDS := "res://data/prop_holds.json"
static var _holds = null
const SIZE := 1.0  # life size against her hand (1.25 was too big for it once her fingers closed round it)
## AT THE LIPS (the Developer 2026-11-02: "the animation misses the mouth for drinking, smoking etc"): the clip brings the
## hand up in front of the mouth; as it nears, the thing turns in her fingers so its lip end (LIP_END, the prop's own
## metres) meets her lips (LIPS: off the Head bone at rest, the masters' meshes measured in Blender, the model's units),
## eased in over AIM m (the world's) and out again as the hand comes down.
const LIPS := {"female": Vector3(0.0, 0.021, 0.115), "male": Vector3(0.0, 0.038, 0.128)}  # (the probe's point was the nose: set by eye on a dot, --dot)
const LIP_END := {"cig": Vector3(0, -0.028, 0), "cigar": Vector3(0, -0.047, 0), "can": Vector3(0, 0.05, 0.025),
	"croaka": Vector3(0, 0.05, 0.025), "coffee": Vector3(-0.034, 0.042, 0), "packet": Vector3(0, 0.06, 0)}
const AIM := 0.12   # (Set4Reach: the reach eased in over this, world metres, as the clip brings it near)
const NEAR := 0.06
const NEAR_SEATED := 0.13
const AIM_SEATED := 0.15  # (seated the trunk leans back, so the clip's hand stops further from her mouth: caught from further)
const HOLD := "hand/Hold_R"  # (tools/blender/hand_hold_anims.py: the right arm alone, so she can sit as she likes)
const SIP := "hand/Sip_R"
## THE SMOKING (the Developer 2026-11-03: "rerig the smoking animation entirely", GPT's key poses in the room): the
## forearm low across the belly at rest; the drag up beside the chest, in from her right of the mouth (the face kept
## clear), then held out beside the shoulder for the exhale (the puff at EXHALE_AT s), and back down
const SMOKE_REST := "smoke/Smoke_Rest"
const SMOKE_DRAG := "smoke/Smoke_Drag"
const EXHALE_AT := 1.25
const DRAG := "hand/Drag_R"  # (a smoke: the hand nearer the lips, a cigarette's end being short)

var kind := "cig"
var food := false   # a drink or a snack, not a smoke (ChibiSmoke's)
var stage := "lit"  # "mouth": a cigarette not lit yet (no drags till light())
var _p: Set4Pilot
var _att: BoneAttachment3D
var _prop: Node3D
var _tip: CPUParticles3D
var _puff: CPUParticles3D
var _t := 0.0
var _goes := 0
var _hold := ""
var _sip := ""
var _in_sip := false
var _puffed := false
var frozen := false  # (a test: the goes stopped, the reach still on)
var grip_sk := Transform3D()  # the prop in the hand bone's frame (skeleton units, sized)
var lips := Vector3.ZERO  # her lips off the Head bone at rest (LIPS, her body's)
var _k := 1.0  # skeleton units to a real metre, SIZE'd
var _hf := {}  # her hand's frame off its knuckles: F, A, N, lp, between (the index and middle fingers' middle joints)
var _reach: Set4Reach
var _gripped := false  # (her fingers closed round it: a model with the mitten and thumb)


func setup(p: Set4Pilot, k: String, col := Color.WHITE, st := "lit", item := "") -> void:
	_p = p
	kind = String(ITEMS.get(item, k))
	if not KINDS.has(kind):
		kind = "can"
	food = not bool(KINDS[kind][3])
	stage = "mouth" if st == "mouth" and not food else "lit"
	_t = randf() * 2.0
	_goes = 0
	if _att != null:
		_att.queue_free()
	_att = BoneAttachment3D.new()
	_att.bone_name = "hand_r"
	p._sk.add_child(_att)
	var file := String(KINDS[kind][0])
	if file != "" and ResourceLoader.exists(DIR % file):
		_prop = (load(DIR % file) as PackedScene).instantiate()
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.09, 0.12, 0.03)
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		bm.material = m
		mi.mesh = bm
		_prop = mi
	_att.add_child(_prop)
	_hand_frame()
	_size()
	var f := p._path.get_file()
	var male := f.begins_with("male_") or Set4Pilot.PREFIX["male"].values().any(func(pre): return f.begins_with(pre))
	lips = LIPS["male" if male else "female"]
	_reach = p._sk.get_node_or_null("Set4Reach") as Set4Reach
	if _reach == null:
		_reach = Set4Reach.new()
		_reach.name = "Set4Reach"
		p._sk.add_child(_reach)
	_reach.hold = self
	_reach.active = "--no-reach" not in OS.get_cmdline_user_args()  # (a test: the clip's hand alone)
	if kind == "can":  # (not the Croaka: the can in the drink's own colour, its ends left as they are)
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.metallic = 0.4
		m.roughness = 0.4
		for mi in _prop.find_children("*", "MeshInstance3D", true, false):
			for si in (mi as MeshInstance3D).mesh.get_surface_count():
				var cur := (mi as MeshInstance3D).mesh.surface_get_material(si) as BaseMaterial3D
				if cur != null and cur.albedo_texture != null:
					(mi as MeshInstance3D).set_surface_override_material(si, m)
	_tip = null
	_puff = null
	if bool(KINDS[kind][3]):
		_tip = _smoke(4, 2.6, 0.012, 0.05, 0.08)
		_tip.emitting = stage == "lit"
		_prop.add_child(_tip)
		_tip.position = Vector3(0, 0.06 if kind == "cig" else 0.095, 0)
		_puff = _smoke(10, 1.6, 0.03, 0.12, 0.35)
		_puff.one_shot = true
		_puff.emitting = false
		_puff.explosiveness = 0.7
		p._sk.add_child(_puff)  # (placed at the mouth each time)
	if bool(KINDS[kind][3]):  # (a smoke: the re-rigged smoking clips, tools/blender/smoke_anims.py)
		_hold = p.pack_clip(SMOKE_REST, true, true)
		_sip = p.pack_clip(SMOKE_DRAG, false, true)
		lips += Vector3(-0.012, -0.004, 0.0)  # (her mouth's right corner: the filter comes in from the side)
	else:
		_hold = p.pack_clip(HOLD, true, true)
		_sip = p.pack_clip(SIP + ("_m" if male else "_f"), false, true)
	_puffed = false
	_in_sip = false
	p.ap_up.play(_hold, 0.35)
	var gr := p.own_grip(String(GRIP_OF[kind])) if _own_thumb() else ""
	_gripped = gr != ""
	if _gripped:
		p.ap_grip.play(gr, 0.2)
	elif p.own_grip("open") != "":  # (a glove already a fist: its fingers left as made, not bent on by the hold clip's curl)
		p.ap_grip.play(p.own_grip("open"), 0.2)


## Her hand's own frame off its mesh (the vertices mostly on hand_r, at rest, in the bone's frame; once per model).
func _hand_frame() -> void:
	if _frames.has(_p._path):
		_hf = _frames[_p._path]
		return
	var sk := _p._sk
	var hb := sk.find_bone("hand_r")
	var inv := sk.get_bone_global_rest(hb).affine_inverse()
	var pts := PackedVector3Array()
	for mi: MeshInstance3D in _p.model.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.mesh == null or mi.name.begins_with("hair") or mi.name.begins_with("outfit") or mi.name.begins_with("skin"):  # (a mod's outfit: not the model's own)
			continue
		var bis := []  # (the hand and, where the model has them, its fingers: pilot_fingers.py moved their skin off hand_r)
		for i in mi.skin.get_bind_count():
			var bn := String(mi.skin.get_bind_name(i))
			if bn == "hand_r" or mi.skin.get_bind_bone(i) == hb or (bn.ends_with("_r") and Set4Pilot.FINGERS.any(func(f): return bn.begins_with(f))):
				bis.append(i)
		if bis.is_empty():
			continue
		var to_sk: Transform3D = sk.global_transform.affine_inverse() * mi.global_transform
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			if bs.is_empty():
				continue
			var per := bs.size() / vs.size()
			for v in vs.size():
				var w := 0.0
				for j in per:
					if bs[v * per + j] in bis:
						w += ws[v * per + j]
				if w > 0.6:
					pts.append(inv * (to_sk * vs[v]))
	if pts.size() < 20:
		_hf = {"F": Vector3.UP, "A": Vector3.RIGHT, "N": Vector3.BACK, "len": 0.15, "c": Vector3(0, 0.07, 0), "pn": 0.02}
		return
	var c := Vector3.ZERO
	for q in pts:
		c += q
	c /= pts.size()
	var f := c.normalized()  # (the wrist at the bone's head: the hand's mass out along the fingers)
	if f.dot(Vector3.UP) < 0.8:  # (a glove's armour pulled the mass aside, the male hardsuit's 50 deg off: the bone's own way)
		f = Vector3.UP
	var ln := 0.0
	for q in pts:
		ln = maxf(ln, q.dot(f))
	# across and through the hand: the widest and the thinnest ways square to the fingers
	var u := f.cross(Vector3.UP if absf(f.y) < 0.9 else Vector3.RIGHT).normalized()
	var v2 := f.cross(u)
	var best := [-1.0, Vector3.ZERO]
	var least := [INF, Vector3.ZERO]
	for k in 36:
		var dd := u.rotated(f, PI * k / 36.0)
		var sp := 0.0
		for q in pts:
			sp += pow((q - c).dot(dd), 2.0)
		if sp > best[0]:
			best = [sp, dd]
		if sp < least[0]:
			least = [sp, dd]
	var n: Vector3 = least[1]
	# the palm's side: the fingers' ends curl towards it
	var tip := Vector3.ZERO
	var nt := 0
	for q in pts:
		if q.dot(f) > ln * 0.75:
			tip += q
			nt += 1
	if nt > 0 and ((tip / nt) - c).dot(n) < 0.0:
		n = -n
	var a := f.cross(n)  # (the thumb's side, a right hand: palm to you, fingers up, thumb to the right)
	var pn := 0.0
	for q in pts:
		pn = maxf(pn, (q - c).dot(n))
	_hf = {"F": f, "A": a, "N": n, "len": ln, "c": c, "pn": pn}
	_frames[_p._path] = _hf


## The prop's place in her hand, sized against the skeleton's world scale (the pilot's holder, her import scale).
func _size() -> void:
	var s := _p._sk.global_basis.get_scale().x
	if s < 0.0001 or _hf.is_empty():
		return
	_k = SIZE / s
	var f: Vector3 = _hf["F"]
	var a: Vector3 = _hf["A"]
	var n: Vector3 = _hf["N"]
	var b: Basis
	var o: Vector3
	var c: Vector3 = _hf["c"]
	if bool(KINDS[kind][3]):  # (a smoke, held near its filter, pointing on out past the fingertips and a little up)
		# (the Developer 2026-11-03, GPT's advice in the room: most of it showing beyond the hand, not buried in it)
		var y := (f * 0.94 + a * 0.34).normalized()
		b = Basis(n, y, n.cross(y))
		var g := f * float(_hf["len"]) * 0.9 + a * c.dot(a) + n * c.dot(n)  # (gloves: at the fist's front edge)
		if _gripped:  # (her fingers pinch it: between the thumb's tip and the index finger's middle joint, as posed)
			var sk := _p._sk
			var hi := sk.get_bone_global_pose(sk.find_bone("hand_r")).affine_inverse()
			var th := sk.find_bone("thumb_04_leaf_r")
			var ix := sk.find_bone("index_02_r")
			if th >= 0 and ix >= 0:
				g = hi * ((sk.get_bone_global_pose(th).origin + sk.get_bone_global_pose(ix).origin) * 0.5)
		o = g - b.scaled(Vector3.ONE * _k) * HELD_AT[kind]
	else:  # (upright across the palm, its top to the thumb)
		var x := n if kind == "coffee" else f  # (the mug's handle out away from the hand)
		b = Basis(x, a, x.cross(a))
		o = f * float(_hf["len"]) * 0.6 + a * c.dot(a) + n * (c.dot(n) + float(_hf["pn"]) + float(PALM.get(kind, 0.03)) * _k)  # (mid-fist: a glove's armour pulls its middle back to the wrist)
		if _gripped:  # (in the curl of her fingers: out under the finger roots, against the palm)
			o = c + f * (float(_hf["len"]) * 0.7 - c.dot(f)) + n * (float(_hf["pn"]) * 0.5 + float(PALM.get(kind, 0.03)) * _k)
	grip_sk = Transform3D(b.scaled(Vector3.ONE * _k), o)
	var h := _saved_hold()
	if not h.is_empty():
		var pp: Array = h["pos_cm"]
		var rr: Array = h["rot_deg"]
		grip_sk = Transform3D(Basis.from_euler(Vector3(rr[0], rr[1], rr[2]) * (PI / 180.0)).scaled(Vector3.ONE * _k),
			Vector3(pp[0], pp[1], pp[2]) * 0.01 * _k)
	_prop.transform = grip_sk


func _saved_hold() -> Dictionary:
	if _holds == null:
		_holds = {}
		if FileAccess.file_exists(HOLDS):
			var d: Variant = Mods.read_json(HOLDS)
			if d is Dictionary:
				_holds = d
	var prop := String(KINDS[kind][0])
	if prop == "":
		return {}
	var mine: Variant = _holds.get("%s @ %s" % [prop, _p._path.get_file()])
	if mine is Dictionary and String(mine.get("hand", "")) == "hand_r":
		return mine
	for k: String in _holds:
		var h: Dictionary = _holds[k]
		if String(h.get("prop", "")) == prop and String(h.get("hand", "")) == "hand_r" and h.has("pos_cm") and h.has("rot_deg"):
			return h
	return {}


## Her right thumb has bones of its own (pilot_fingers.py found it free): its tip at rest within the hand's reach.
## A glove with the thumb fused on (the hardsuit HD's, the uniform's, Kurenai's) left it at the pack's offset, and its
## fingers' block is a fist already: no grip there, the thing held rigid as before.
func _own_thumb() -> bool:
	var sk := _p._sk
	var t := sk.find_bone("thumb_04_leaf_r")
	if t < 0 or _hf.is_empty():
		return false
	var hr := sk.get_bone_global_rest(sk.find_bone("hand_r")).affine_inverse()
	return (hr * sk.get_bone_global_rest(t).origin).length() < float(_hf["len"]) * 1.2


func lip_end_sk() -> Vector3:  # (the lip end in the prop's own metres: grip_sk carries the size)
	return LIP_END[kind]


## Which way from the thing's middle its lip end points at her lips (the model's frame, at rest: x her left, y up, z
## her front): a smoke's filter back into the lips from out in front, a little up (so it points out, down and to her
## right); a drink's rim back and down to them (the can tipped up to drink).
func lip_way() -> Vector3:
	if bool(KINDS[kind][3]):
		return Vector3(1.0, -0.17, -0.25)  # (the tip out to her right, a little up and towards the camera: the filter in from the side)
	return Vector3(0.1, -0.3, -1.0)


func near_sk() -> float:
	return (NEAR_SEATED if _p.ap.assigned_animation.begins_with("sitting") else NEAR) / maxf(_p._sk.global_basis.get_scale().x, 0.0001)


func aim_sk() -> float:
	return (AIM_SEATED if _p.ap.assigned_animation.begins_with("sitting") else AIM) / maxf(_p._sk.global_basis.get_scale().x, 0.0001)


func _exit_tree() -> void:
	if _reach != null and is_instance_valid(_reach) and _reach.hold == self:
		_reach.hold = null


## The drag let out: a puff from her mouth.
func _exhale() -> void:
	var hb := _p._sk.find_bone("Head")
	var ht := _p._sk.global_transform * _p._sk.get_bone_global_pose(hb)
	_puff.global_position = ht.origin + ht.basis.y.normalized() * 0.05 * _p.global_basis.get_scale().x - _p.global_basis.z.normalized() * 0.08 * _p.global_basis.get_scale().x
	_puff.restart()


## The lighter to a cigarette in the mouth: lit (false: it was already).
func light() -> bool:
	if stage == "lit":
		return false
	stage = "lit"
	_t = float(KINDS[kind][1]) - 0.5  # (the first draw at once)
	if _tip != null:
		_tip.emitting = true
	return true


func _smoke(n: int, life: float, r0: float, r1: float, up: float) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.amount = n
	c.lifetime = life
	var q := QuadMesh.new()
	q.size = Vector2.ONE * r0 * 2.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_tex()
	q.material = m
	c.mesh = q
	c.local_coords = false
	c.direction = Vector3.UP
	c.spread = 18.0
	c.gravity = Vector3(0, up, 0)
	c.initial_velocity_min = 0.02
	c.initial_velocity_max = 0.06
	c.damping_min = 0.05
	c.damping_max = 0.1
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1.0))
	sc.add_point(Vector2(1, r1 / r0))
	c.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(0.85, 0.85, 0.88, 0.0))
	g.set_color(1, Color(0.85, 0.85, 0.88, 0.0))
	g.add_point(0.15, Color(0.85, 0.85, 0.88, 0.45))
	c.color_ramp = g
	return c


static var _tex: Texture2D
static func _puff_tex() -> Texture2D:
	if _tex == null:
		var gt := GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		gt.gradient = g
		gt.width = 32
		gt.height = 32
		_tex = gt
	return _tex


func _process(d: float) -> void:
	if _p == null or _prop == null:
		return
	_size()
	if stage != "lit" or frozen:
		return
	_t += d
	var cyc := float(KINDS[kind][1])
	if not _in_sip and _t >= cyc and _sip != "":
		_in_sip = true
		_puffed = false
		_p.ap_up.play(_sip, 0.35)
	elif _in_sip and not _puffed and _puff != null and _p.ap_up.assigned_animation == _sip and _p.ap_up.current_animation_position >= EXHALE_AT:
		_puffed = true
		_exhale()
	elif _in_sip and not _p.ap_up.is_playing() or (_in_sip and _p.ap_up.assigned_animation == _sip and _p.ap_up.current_animation_position >= _p.ap_up.current_animation_length - 0.3):
		_in_sip = false
		_t = 0.0
		_goes += 1
		_p.ap_up.play(_hold, 0.35)
		if _puff != null and not _puffed:
			_exhale()
		if _goes >= int(KINDS[kind][2]):
			finished.emit()
