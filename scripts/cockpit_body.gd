class_name CockpitBody
extends MeshInstance3D
## The pilot's own first-person body in the cockpit (2026-10-19, the default; docs/cockpit_body.md): the 3D
## pilot's hardsuit body (assets/pilots/rigged/gel_<sex>.glb, in the hardsuit's texture and shader, so it
## matches the third-person figure) cut down and posed for the seat in Blender
## (tools/blender/cockpit_body.py -> assets/pilots/cockpit_body_<sex>.json): the torso with the look's bust,
## the shoulders, arms to the wrists, the legs to the boots on the pedals. ONE connected skinned surface, one
## draw. The hands stay CockpitDress's articulated fingers and palm (in the glove's black), seated on the wrists.
##
## Not animated here: CockpitDress poses its pivots exactly as for the classic body (every gesture) and hands
## pose() the bone frames (CockpitDress._ckb_frames); each bone's skinning transform is its frame now times
## the inverse of its frame at rest (the frames the mesh was posed to in Blender, kept in the JSON). A bare
## RenderingServer skeleton (no Skeleton3D, no Skin): one transform per bone per frame, skinned on the GPU.

const B_HIPS := 0
const B_MID := 1  # the waist: halfway between the hips and the torso
const B_TORSO := 2
const B_CLAV := 3  # + side (0 left, 1 right): the shoulder joint, turned with the torso
const B_UPPER := 5
const B_FORE := 7
const B_HAND := 9
const B_THIGH := 11
const B_SHIN := 13
const B_FOOT := 15  # the pedals
const BONES := 17
const HIPS := Vector3(0, -0.87, 0.14)  # the hip joints' centre (CockpitDress._update_body)
const C_GLOVE := Color("#101014")  # the procedural fingers and palm: the suit's near-black gloves
const BUST_K := 1.33  # (the bust is a built round dome now, cockpit_body.py: x1.33 puts the looks' 0.45..0.75 at 0.6..1 of its design size)


## The gloves (CockpitDress's fingers and palm): near-black, low specular, lit per pixel (no grey wash
## from the flood light right by them), no detail texture.
static func glove_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = C_GLOVE
	m.roughness = 0.7
	m.metallic_specular = 0.12
	m.rim_enabled = true  # (a faint edge so the fingers read against the dark consoles)
	m.rim = 0.15
	m.rim_tint = 0.0
	return m

static var variant := ""  # (a variant build to load, e.g. "ref": the body viewer sets it; --ck-variant= overrides)
var tris := 0
var bones_rid: RID
var _rest_inv: Array[Transform3D] = []
var _last: Array[Transform3D] = []


## Loads the body for the look (its sex, bust, trim and rank); false (nothing built) if the assets are
## missing: the cockpit keeps the classic body.
func setup(look: Dictionary) -> bool:
	var male := String(look.get("body", "female")) == "male"
	if "--ck-suit=figure" in OS.get_cmdline_user_args():
		suit_style = "figure"
	var path :="res://assets/pilots/cockpit_body_%s.json" % ("male" if male else "female")
	var vr := variant
	for arg in OS.get_cmdline_user_args():  # (--ck-variant=ref: a variant build, cockpit_body_<sex>_ref.json)
		if arg.begins_with("--ck-variant="):
			vr = arg.get_slice("=", 1)
		elif arg.begins_with("--ck-tex="):
			suit_tex = arg.get_slice("=", 1)
	if vr != "" and FileAccess.file_exists(path.replace(".json", "_%s.json" % vr)):
		path = path.replace(".json", "_%s.json" % vr)
	var mat := PilotFigure._hardsuit_mat(male)
	if not FileAccess.file_exists(path) or mat == null:
		push_warning("CockpitBody: %s or the hardsuit textures missing, the classic cockpit body" % path)
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary or not (d as Dictionary).has("v"):
		return false
	var D: Dictionary = d
	var fv: Array = D["v"]
	var fn: Array = D["n"]
	var ft: Array = D["uv"]
	var fb: Array = D["b"]
	var fw: Array = D["w"]
	var bust := 0.0 if male else PilotFigure.bust_of(look)
	var bd: Array = D.get("bd", [])
	var fn1: Array = D.get("n1", [])
	var nv := fv.size() / 3
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	v.resize(nv)
	n.resize(nv)
	uv.resize(nv)
	for k in nv:
		var p := Vector3(fv[k * 3], fv[k * 3 + 1], fv[k * 3 + 2])
		var q := Vector3(fn[k * 3], fn[k * 3 + 1], fn[k * 3 + 2])
		if bust > 0.0 and bd.size() == fv.size():
			# the bust (PilotFigure.bust_of, as the 3D figure's blend shape at that weight, BUST_K stronger)
			p += Vector3(bd[k * 3], bd[k * 3 + 1], bd[k * 3 + 2]) * bust * BUST_K
			q = q.lerp(Vector3(fn1[k * 3], fn1[k * 3 + 1], fn1[k * 3 + 2]), bust).normalized()
		v[k] = p
		n[k] = q
		uv[k] = Vector2(ft[k * 2], ft[k * 2 + 1])
	var bones := PackedInt32Array()
	var wts := PackedFloat32Array()
	bones.resize(fb.size())
	wts.resize(fw.size())
	for k in fb.size():
		bones[k] = int(fb[k])
		wts[k] = float(fw[k])
	var idx := PackedInt32Array()
	for k: Variant in D["i"]:
		idx.append(int(k))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	var fc: Array = D.get("c", [])
	var fc2: Array = D.get("c2", [])
	var fu2: Array = D.get("uv2", [])
	var fc3: Array = D.get("c3", [])  # (b: the boots and their cuffs, the near-black)
	var fc4: Array = D.get("c4", [])  # (a: the armour, the knee plates and wrist cuffs: the plain suit's gunmetal)
	if fc.size() == nv:  # (r: the upper torso's mask, g: the painted plates: the shader's, _cockpit_mat)
		var cols := PackedColorArray()
		cols.resize(nv)
		for k in nv:
			cols[k] = Color(fc[k], float(fc2[k]) if fc2.size() == nv else 0.0, float(fc3[k]) if fc3.size() == nv else 0.0, float(fc4[k]) if fc4.size() == nv else 0.0)
		arr[Mesh.ARRAY_COLOR] = cols
	if fu2.size() == nv * 2:  # (the plates' own coordinates: across, front to back: the rank bars)
		var uv2 := PackedVector2Array()
		uv2.resize(nv)
		for k in nv:
			uv2[k] = Vector2(fu2[k * 2], fu2[k * 2 + 1])
		arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = wts
	arr[Mesh.ARRAY_INDEX] = idx
	var plain := suit_style == "plain"
	var fmt := 0
	if plain:  # (the rest shape for the grain: it rides the body, never swims as the limbs move)
		var rp := PackedFloat32Array()
		var rn := PackedFloat32Array()
		for k in nv:
			rp.append_array([v[k].x, v[k].y, v[k].z, 0.0])
			rn.append_array([n[k].x, n[k].y, n[k].z, 0.0])
		arr[Mesh.ARRAY_CUSTOM0] = rp
		arr[Mesh.ARRAY_CUSTOM1] = rn
		fmt = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
	tris = idx.size() / 3
	mesh = am
	if plain:
		material_override = _plain_mat()
	else:
		material_override = _cockpit_mat(mat, male)
		PilotFigure._hardsuit_look(self, look)  # (the look's TRIM on the piping, its RANK bars on the shoulder plates)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1.5, -2.2, -1.6), Vector3(3.0, 3.0, 3.2))  # (the cockpit round the seat: the bones move it)
	for r: Array in D["rest"]:
		_rest_inv.append(_xf(r).affine_inverse())
	bones_rid = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(bones_rid, BONES)
	for b in BONES:
		RenderingServer.skeleton_bone_set_transform(bones_rid, b, Transform3D())
	_last.resize(BONES)
	return true


## The 3D figure's hardsuit material (PilotFigure._hardsuit_mat: the same textures, mask, trim and rank) made
## matte for the cockpit: the figure's gloss and clearcoat mirror the open sky, which in here (a closed
## cockpit, the console flood light right by the chest) read as silver. The figure's shader with only its
## gloss lines toned down (if they ever change, it falls back to the figure's own look).
static var _ck_mats := {}
const ALBEDO_K := 1.0  # (the figure's own colours: the navy reads)
const PIPE_GLOW := 0.6  # the trim piping's glow (the figure's: 0.06)


static func _cockpit_mat(src: ShaderMaterial, male: bool) -> ShaderMaterial:
	if _ck_mats.has(male):
		return _ck_mats[male]
	var code: String = src.shader.code
	# (the upper torso, right under the eye (vertex colour r, cockpit_body.py): the yoke, what is left of the collar
	# and the upper chest painted the suit's navy #262e40 (its own shading kept faintly), the shoulder plates (the
	# rank) and the piping (laid on after) kept: navy fabric framed by the piping, no pale ring round the view)
	var lift := "vec3 a = texture(albedo_tex, UV).rgb;\n\tvec3 m0 = texture(mask_tex, UV).rgb;\n" + \
		"\tfloat pw = step(0.5, COLOR.g);\n" + \
		"\tfloat up = max(COLOR.r, smoothstep(0.03, 0.08, m0.g)) * (1.0 - pw);\n" + \
		"\tfloat lum = dot(a, vec3(0.3, 0.5, 0.2));\n" + \
		"\tvec3 navy = vec3(0.019, 0.027, 0.051) * mix(0.85, 1.15, smoothstep(0.0, 0.3, lum));\n" + \
		"\ta = mix(a, navy, up);\n" + \
		"\ta = mix(a, vec3(0.275, 0.31, 0.38), pw);\n" + \
		"\ta = mix(a, vec3(0.0052, 0.0052, 0.0069), smoothstep(0.4, 0.6, COLOR.b));"  # (the plates: clean ellipses, one even light grey #8f97a6)
	# (the plates' mask from the mesh, not the texture: the bars across the clean ellipse; no piping on them)
	var plate_m := "vec3 m = texture(mask_tex, UV).rgb;\n\tm = mix(vec3(m.r, 0.0, m.b), vec3(0.0, 0.1 + 0.9 * UV2.x, UV2.y), step(0.5, COLOR.g));"
	for r: Array in [["ROUGHNESS = mix(0.8, 0.14, gloss);", "ROUGHNESS = mix(0.86, 0.6, gloss);"],
			["vec3 a = texture(albedo_tex, UV).rgb;", lift], ["vec3 m = texture(mask_tex, UV).rgb;", plate_m],
			["CLEARCOAT = ", "CLEARCOAT = 0.0 * "], ["SPECULAR = 0.5;", "SPECULAR = 0.12;"],
			["trim * pipe * 0.06", "trim * pipe * PIPE_GLOW"],  # (the piping catches the eye)
			["ALBEDO = a;", "ALBEDO = a * ALBEDO_K;"]]:
		code = code.replace(r[0], r[1])
	if "--ckbody-unlit" in OS.get_cmdline_user_args():  # (tests: the texture alone, no light)
		code = code.replace("render_mode ", "render_mode unshaded, ")
		if "--ckbody-raw" in OS.get_cmdline_user_args():
			code = code.replace("ALBEDO = a * ALBEDO_K;", "ALBEDO = vec3(UV, 0.0);" if "--ckbody-uv" in OS.get_cmdline_user_args() else "ALBEDO = texture(albedo_tex, UV).rgb;")
	code = code.replace("void fragment() {", "const float ALBEDO_K = %.2f;\nconst float PIPE_GLOW = %.2f;\nvoid fragment() {" % [ALBEDO_K, PIPE_GLOW])
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	for p in ["albedo_tex", "mask_tex"]:
		m.set_shader_parameter(p, src.get_shader_parameter(p))
	_ck_mats[male] = m
	return m


## THE PLAIN SUIT (the Developer 2026-10-31: "remove all coloring, pauldrons, any detail from the suit, and try applying
## the hardsuit texture from our chibi lobby"): the whole body one colour, the lobby's refined hardsuit (Chibi: its
## near-black #16171d, the "elastomer" gloss's pebbled grain assets/sprites/suit_elastomer.png at the head's texel size,
## Chibi.HEAD_PPM, strength 0.6), laid planar on the rest shape like suit_gloss.gdshader; matte, a faint rim. No
## piping, rank, painted plates or the figure's texture. --ck-suit=figure keeps the figure's hardsuit (above).
static var suit_style := "plain"
const SUIT_PLAIN := Color("#16171d")
const SUIT_ARMOUR := Color("#4a5262")  # (the knee plates and wrist cuffs: the reference's gunmetal grey)
static var _plain: ShaderMaterial
## THE SUIT'S TEXTURE TRIALS (the Developer 2026-11-01: "try some different textures for the body suit, nothing too
## wild, still needs to match the original reference"): all the reference's near-black, only the surface changes.
## --ck-tex=<name> picks one (weave, the default since the Developer 2026-11-01 "try weave"; pebble: the lobby's elastomer).
static var suit_tex := "weave"
const SUIT_TEX := {
	"pebble": {},
	"weave": {"tex": "res://assets/sprites/suit_weave.png", "rough": 0.7, "spec": 0.2},  # (the lobby's ballistic weave)
	"ribs": {"pattern": 1, "grain_k": 0.5},  # (fine compression ribs)
	"hex": {"pattern": 2, "grain_k": 0.6, "rough": 0.6},  # (a micro-hex ballistic mesh)
	"satin": {"pattern": 3, "rough": 0.38, "spec": 0.45, "col": Color("#181a22")},  # (smooth, a stronger cool sheen: the reference's gloss)
}


static func _plain_mat() -> ShaderMaterial:
	if _plain != null:
		return _plain
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_back;
uniform vec3 suit : source_color;
uniform sampler2D grain : filter_nearest, repeat_enable;
uniform float texels_per_m = 96.0;
uniform float grain_px = 16.0;
uniform float grain_k = 0.6;
uniform int pattern = 0;
uniform float rough = 0.55;
uniform float spec = 0.3;
uniform vec3 armour : source_color;  // the knee plates and wrist cuffs (vertex alpha): the reference's gunmetal
varying vec3 r_pos;
varying vec3 r_nrm;
void vertex() {
	r_pos = CUSTOM0.xyz;
	r_nrm = CUSTOM1.xyz;
}
void fragment() {
	vec3 an = abs(r_nrm);
	vec2 pl = an.x > an.y && an.x > an.z ? r_pos.zy : (an.y > an.z ? r_pos.xz : r_pos.xy);
	float w = texture(grain, pl * texels_per_m / grain_px).r * 2.0;
	if (pattern == 1) {  // ribs: fine compression ribs running along the limbs and up the torso
		vec3 ax = abs(r_nrm.y) > 0.7 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
		vec3 ac = normalize(cross(r_nrm, ax));
		float s = dot(r_pos, ac) * 55.0;
		w = mix(0.75, 1.2, smoothstep(0.2, 0.5, abs(fract(s) - 0.5)));
	} else if (pattern == 2) {  // micro-hex: a ballistic hex mesh, its lines a shade darker
		vec2 p = pl * 38.0;
		vec2 r = vec2(1.0, 1.7320508);
		vec2 a = mod(p, r) - r * 0.5;
		vec2 b = mod(p - r * 0.5, r) - r * 0.5;
		vec2 g = dot(a, a) < dot(b, b) ? a : b;
		vec2 q = abs(g);
		float e = 0.5 - max(dot(q, normalize(r)), q.x);
		w = mix(0.7, 1.1, smoothstep(0.02, 0.08, e));
	} else if (pattern == 3) {  // smooth: no grain at all, the sheen carries it
		w = 1.0;
	}
	float ar = step(0.5, COLOR.a);
	// (the armour, per the reference: a dark bevel round its rim (UV2: across and along the piece, its rim walls
	// at 0), a lighter face, one seam across it, a faint grain)
	float e = min(min(UV2.x, 1.0 - UV2.x), min(UV2.y, 1.0 - UV2.y));
	vec3 arm = armour * mix(0.3, 1.0, smoothstep(0.0, 0.12, e)) * (1.0 + 0.12 * smoothstep(0.15, 0.4, e));
	arm *= 1.0 - 0.25 * (1.0 - smoothstep(0.003, 0.009, abs(UV2.y - 0.45))) * step(0.1, e);
	arm *= mix(1.0, w, 0.12);
	ALBEDO = mix(suit * mix(1.0, w, grain_k), arm, ar);
	ROUGHNESS = mix(rough, 0.58, ar);  // (a soft sheen, the Developer 2026-10-31: matte near-black seen from above hid the body's shape)
	SPECULAR = mix(spec, 0.34, ar);
	RIM = 0.35;
	RIM_TINT = 0.3;
}
"""
	_plain = ShaderMaterial.new()
	_plain.shader = sh
	var st: Dictionary = SUIT_TEX.get(suit_tex, SUIT_TEX["pebble"])
	_plain.set_shader_parameter("suit", st.get("col", SUIT_PLAIN))
	_plain.set_shader_parameter("grain", load(str(st.get("tex", "res://assets/sprites/suit_elastomer.png"))))
	_plain.set_shader_parameter("texels_per_m", Chibi.HEAD_PPM)
	_plain.set_shader_parameter("armour", SUIT_ARMOUR)
	for k in ["pattern", "rough", "spec", "grain_k"]:
		if st.has(k):
			_plain.set_shader_parameter(k, st[k])
	return _plain


static func _xf(r: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(r[0], r[1], r[2]), Vector3(r[3], r[4], r[5]), Vector3(r[6], r[7], r[8])), Vector3(r[9], r[10], r[11]))


## A bone frame on `o`: z along `z`, y toward `hint` (made square to z), x = y cross z.
static func frame(o: Vector3, z: Vector3, hint: Vector3) -> Transform3D:
	var zn := z.normalized()
	var y := hint - zn * hint.dot(zn)
	if y.length_squared() < 1e-8:
		y = Vector3.UP - zn * zn.y if absf(zn.y) < 0.99 else Vector3.BACK
	y = y.normalized()
	return Transform3D(Basis(y.cross(zn), y, zn), o)


func _enter_tree() -> void:
	# (MeshInstance3D detaches any skeleton of its own on entering the tree: attach ours after)
	_attach.call_deferred()


func _attach() -> void:
	if bones_rid.is_valid():
		RenderingServer.instance_attach_skeleton(get_instance(), bones_rid)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and bones_rid.is_valid():
		RenderingServer.free_rid(bones_rid)


## The bone frames now (CockpitDress._ckb_frames, in the parent's space): each bone's skinning transform is
## its frame times the inverse of its rest frame; only the bones that moved are written.
func pose(f: Array[Transform3D]) -> void:
	if f.size() != BONES or _rest_inv.size() != BONES:
		return
	for b in BONES:
		if f[b] != _last[b]:
			_last[b] = f[b]
			RenderingServer.skeleton_bone_set_transform(bones_rid, b, f[b] * _rest_inv[b])
