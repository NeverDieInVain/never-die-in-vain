extends "res://scripts/mech_model_style.gd"
## Part of mech_model.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 3 of 8: pintle meshes and materials, merging parts, paint/armour materials, silhouette and far/mid LOD
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is mech_model.gd, which extends the top layer.



## Servo toward target over `time` seconds for full travel. y is 1.0 on the frame it locks.
static func _servo(x: Vector2, target: float, time: float, dt: float) -> Vector2:
	var nx := move_toward(x.x, target, dt / time)
	return Vector2(nx, 1.0 if nx == target and x.x != target else 0.0)


## Pose one pintle for a deploy amount d (a spring value: it may overshoot past 1 a little).
## The fold sequence, stowing being the same played backwards: from stowed (barrel retracted,
## hanging muzzle-down flat against the back) the gun swings up and back over the top, the mast
## lifts it clear of the shoulder, it comes down level facing forward, and the barrel runs out.
## level_deg: deployed elevation (counters the body lean). kick: recoil 0..1 (the barrel group
## back into the shroud, the gun body a little). k: the build scale. tel: the two telescope stages
## (0 in, 1 out, may overshoot); negative: run out with the swing (no springs: the first-person view).
static func pose_pintle(pp: Dictionary, d: float, level_deg: float, kick: float, k: float, tel := Vector2(-1.0, -1.0)) -> void:
	var sw := clampf((d - 0.12) / 0.88, -0.02, 1.2)  # overshoot past 1: a little nod at the end
	var lift := smoothstep(0.08, 0.55, d)
	if tel.x < 0.0:
		tel = Vector2(smoothstep(0.72, 0.9, d), smoothstep(0.82, 1.0, d))
	(pp["mast"] as Node3D).position = Vector3(0, 1.0 + PINTLE_LIFT * lift, 0) * k
	var yoke: Node3D = pp["yoke"]
	yoke.rotation.x = deg_to_rad(lerpf(PINTLE_STOW_DEG, level_deg, sw))
	(pp["gun"] as Node3D).position = Vector3(0, 0, kick * 0.22) * k
	(pp["rec"] as Node3D).position = Vector3(0, 0, kick * PINTLE_RECOIL) * k
	(pp["tele"] as Node3D).position = Vector3(0, 0, lerpf(PINTLE_TELE_Z.x, PINTLE_TELE_Z.y, tel.x)) * k
	(pp["bar"] as Node3D).position = Vector3(0, 0, lerpf(PINTLE_BAR_Z.x, PINTLE_BAR_Z.y, tel.y)) * k


## Build one shoulder pintle autocannon under `parent` (also used by the first-person view):
## a mount ring with a lifting mast, a yoke that swings about X, and on it a chunky 120 mm gun
## along -Z: receiver with an armour cover, drum magazine on the outboard side, ribbed cooling
## shroud with the recoil damper / recuperator housings, and a long two-stage barrel with a muzzle
## brake that telescopes back into the shroud when stowed (and slides back in it on recoil).
## For speed each moving part is ONE vertex-coloured mesh (5 draws per gun, one shared
## material), cached per colour scheme so wingmen in the same paint share the meshes.
## c: colours {base, armour, dark, barrel, accent}; k scales it; bracket adds the arm that ties
## the mount to the back pack (the external model).
## Returns {root, mast, yoke, gun, bar, bar_mi}; the muzzle is at PINTLE_MUZZLE * k in bar's frame.
static func build_pintle(parent: Node3D, side: float, c: Dictionary, k: float, layer := 1, bracket := false) -> Dictionary:
	var key := "%s|%s|%s|%s|%s|%s|%s|%s" % [side, k, bracket, c["base"], c["armour"], c["dark"], c["barrel"], c["accent"]]
	if not _pint_cache.has(key):
		_pint_cache[key] = _pintle_meshes(side, c, k, bracket)
	var meshes: Array = _pint_cache[key]
	var root := Node3D.new()
	parent.add_child(root)
	var mast := Node3D.new()  # rises on deploy to lift the gun clear of the shoulder
	mast.position = Vector3(0, 1.0, 0) * k
	root.add_child(mast)
	var yoke := Node3D.new()  # swings the gun about X on the trunnions
	mast.add_child(yoke)
	var gun := Node3D.new()  # the gun body (receiver, shroud, damper housings): jolts back a little per round
	yoke.add_child(gun)
	var rec := Node3D.new()  # the barrel group: slides back into the shroud on recoil (no mesh of its own)
	gun.add_child(rec)
	var tele := Node3D.new()  # outer telescoping tube
	rec.add_child(tele)
	tele.position.z = PINTLE_TELE_Z.x * k
	var bar := Node3D.new()  # inner tube with the muzzle brake
	tele.add_child(bar)
	var mis := []
	for j in 5:
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[j]
		mi.material_override = pintle_material()  # (one for every gun; heat / soot / wear per instance)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = layer
		([root, mast, gun, tele, bar][j] as Node3D).add_child(mi)
		mis.append(mi)
	return {"root": root, "mast": mast, "yoke": yoke, "gun": gun, "rec": rec, "tele": tele, "bar": bar,
		"tele_mi": mis[3], "bar_mi": mis[4], "mis": mis}


## An EMPTY pintle (Livery "pintle": "empty"): the gun goes, and an empty weapon cradle rides the
## yoke in its place, so the arm still swings out, lifts and visibly lays on the aim (the yoke's
## pitch and yaw: _pintle_aim never touches the gun) with nothing on it: the mount a pintle sword
## will ride one day. One draw for the cradle against the gun's three (gun, outer and inner tube).
## Sets pp["empty"] and pp["cradle"]; c and k as build_pintle's.
static func empty_pintle(pp: Dictionary, side: float, c: Dictionary, k: float, layer := 1) -> void:
	(pp["gun"] as Node3D).visible = false
	var key := "cradle|%s|%s|%s|%s|%s" % [side, k, c["base"], c["dark"], c["accent"]]
	if not _pint_cache.has(key):
		var bs: Color = c["base"]
		var dk: Color = c["dark"]
		var ac: Color = c["accent"]
		var X := Vector3.ZERO
		var ZX := Vector3(0, 0, 90)  # cylinder along X
		var parts := [["c", Vector2(0.42, 1.4), X, ZX, bs, 8, GF_RING],  # the hub on the trunnion pin
			["b", Vector3(1.1, 0.34, 2.6), Vector3(0, -0.05, -1.3), X, dk, 0, GF_BODY],  # the saddle
			["b", Vector3(0.5, 0.14, 2.2), Vector3(0, 0.18, -1.35), X, bs, 0, GF_RING],  # its mounting rail
			["b", Vector3(1.12, 0.36, 0.2), Vector3(0, -0.05, -2.65), X, ac, 0, GF_PAINT],  # the painted nose
			["c", Vector2(0.1, 1.2), Vector3(0, 0.42, -2.0), ZX, dk, 6, GF_RING]]  # the front latch pin
		for z in [-0.75, -2.0]:
			for sx in [-1.0, 1.0]:
				parts.append(["b", Vector3(0.22, 0.62, 0.45), Vector3(sx * 0.5, 0.26, z), X, bs, 0, GF_BODY])  # open clamp jaws
		_pint_cache[key] = _pmesh(parts, k)
	var mi := MeshInstance3D.new()
	mi.mesh = _pint_cache[key]
	mi.material_override = pintle_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = layer
	(pp["yoke"] as Node3D).add_child(mi)
	(pp["mis"] as Array).append(mi)
	pp["cradle"] = mi
	pp["empty"] = true


## The one material every pintle shares (shaders/gun_metal.gdshader: vertex colours carry the
## paint, the vertex data the finish and the surface detail; heat, soot and wear are instance
## uniforms). Its detail reaches as far as the armour's (detail_far).
static func pintle_material() -> ShaderMaterial:
	if _pint_mat == null:
		_pint_mat = ShaderMaterial.new()
		_pint_mat.shader = load("res://shaders/gun_metal.gdshader")
		_pint_mat.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
		_pint_mat.set_shader_parameter("stencil_tex", load("res://assets/tsf/gun_stencils.png"))
		_pint_mat.set_shader_parameter("detail_far", detail_far())
	return _pint_mat


## The five part meshes [mount, mast + yoke, gun body, outer barrel, inner barrel] for one colour scheme.
## Parts: ["b", size, pos, rot_deg, colour, 0, finish, near] boxes and ["c", Vector2(radius, height),
## ..., sides = 8, finish = GF_BODY, near = false] cylinders. finish: a GF_* (the gun-metal shader's);
## near: only drawn close up (the gun mesh's mesh LOD drops it, no extra draw).
static func _pintle_meshes(side: float, c: Dictionary, k: float, bracket: bool) -> Array:
	var bs: Color = c["base"]
	var ar: Color = c["armour"]
	var dk: Color = c["dark"]
	var br: Color = c["barrel"]
	var ac: Color = c["accent"]
	var st := br.lerp(Color(0.42, 0.43, 0.45), 0.45)  # machined steel: collars, the brake
	var gm := br.lerp(Color(0.4, 0.41, 0.44), 0.28)  # blued gun steel: the barrel tubes
	var X := Vector3.ZERO
	var ZX := Vector3(0, 0, 90)  # cylinder along X
	var ZZ := Vector3(90, 0, 0)  # cylinder along Z
	var mount := [["c", Vector2(0.72, 0.35), X, X, bs], ["b", Vector3(0.75, 1.0, 0.75), Vector3(0, 0.5, 0), X, dk]]
	if bracket:
		mount.append(["b", Vector3(1.3, 0.7, 1.7), Vector3(-side * 0.25, -0.05, -0.35), X, dk])
	var mast := [["b", Vector3(0.5, 0.5 + PINTLE_LIFT, 0.5), Vector3(0, -0.9 - (0.5 + PINTLE_LIFT) * 0.5, 0), X, bs],
		["b", Vector3(1.9, 0.3, 0.8), Vector3(0, -0.9, 0), X, bs],  # yoke cross
		["b", Vector3(0.2, 1.25, 0.85), Vector3(-0.86, -0.3, 0), X, bs], ["b", Vector3(0.2, 1.25, 0.85), Vector3(0.86, -0.3, 0), X, bs],  # cheeks
		["c", Vector2(0.3, 2.0), X, ZX, dk, 8, GF_RING]]  # trunnion pin
	var si := -side * 0.5  # the sight block sits on the cover, inboard
	var gun := [["b", Vector3(1.5, 1.5, 2.5), Vector3(0, 0, -0.75), X, dk, 0, GF_RECEIVER],  # receiver
		["b", Vector3(1.62, 0.32, 2.2), Vector3(0, 0.86, -0.7), X, ar, 0, GF_COVER],  # armour cover
		["b", Vector3(1.64, 0.34, 0.35), Vector3(0, 0.86, -1.55), X, ac, 0, GF_PAINT],  # accent band
		["b", Vector3(0.95, 0.95, 0.5), Vector3(0, -0.1, 0.75), X, bs],  # breech end
		["b", Vector3(0.4, 0.55, 0.9), Vector3(side * 0.9, 0.0, -1.0), X, bs],  # feed chute
		["c", Vector2(0.9, 1.0), Vector3(side * 1.45, -0.1, -1.0), ZX, bs, 8, GF_DRUM],  # drum magazine
		["c", Vector2(0.52, 1.02), Vector3(side * 1.46, -0.1, -1.0), ZX, ac, 8, GF_PAINT],  # drum hub
		["c", Vector2(0.52, 0.3), Vector3(0, 0, -2.12), ZZ, bs, 12, GF_RING],  # shroud's rear collar
		["c", Vector2(0.44, 2.6), Vector3(0, 0, -3.2), ZZ, dk, 12, GF_SHROUD],  # barrel shroud (the outer tube slides in it)
		["c", Vector2(0.5, 0.3), Vector3(0, 0, -4.38), ZZ, st, 12, GF_RING],  # bearing collar at its mouth
		["c", Vector2(0.17, 2.1), Vector3(0, 0.56, -3.15), ZZ, bs, 8],  # recoil damper (top)
		["c", Vector2(0.17, 2.1), Vector3(0, -0.56, -3.15), ZZ, bs, 8],  # recuperator spring housing (bottom)
		["c", Vector2(0.2, 0.16), Vector3(0, 0.56, -4.2), ZZ, ac, 8, GF_PAINT], ["c", Vector2(0.2, 0.16), Vector3(0, -0.56, -4.2), ZZ, ac, 8, GF_PAINT],  # their end caps
		["b", Vector3(0.22, 1.3, 0.3), Vector3(0, 0, -2.6), X, bs], ["b", Vector3(0.22, 1.3, 0.3), Vector3(0, 0, -3.75), X, bs],  # clamps tying them on
		# Close up only: the sight / sensor block on the cover (housing, sun hood, glass).
		["b", Vector3(0.36, 0.34, 0.62), Vector3(si, 1.19, -0.35), X, bs, 0, GF_BODY, true],
		["b", Vector3(0.42, 0.06, 0.3), Vector3(si, 1.39, -0.6), X, dk, 0, GF_BODY, true],
		["b", Vector3(0.26, 0.2, 0.03), Vector3(si, 1.19, -0.675), X, Color(0.05, 0.06, 0.08), 0, GF_LENS, true],
		["c", Vector2(0.05, 0.5), Vector3(si + side * 0.2, 1.08, -0.2), ZZ, dk, 6, GF_RING, true]]  # its cable run
	for z in [-2.75, -3.05, -3.35]:
		gun.append(["c", Vector2(0.5, 0.1), Vector3(0, 0, z), ZZ, bs, 12, GF_RING])  # cooling ribs on the shroud
	# The telescoping barrel (bare gun steel, no paint): the outer tube with a stop collar at its
	# mouth, and the slimmer inner tube with a baffled muzzle brake (local z 0 at each one's breech end).
	var tele := [["c", Vector2(0.3, 3.4), Vector3(0, 0, -1.7), ZZ, gm, 12, GF_TUBE],
		["c", Vector2(0.36, 0.24), Vector3(0, 0, -3.3), ZZ, st, 12, GF_RING]]  # stop collar
	var bar := [["c", Vector2(0.21, 3.5), Vector3(0, 0, -1.75), ZZ, gm.lightened(0.1), 12, GF_TUBE],
		["c", Vector2(0.25, 0.14), Vector3(0, 0, -3.43), ZZ, ac, 12, GF_PAINT],  # painted band (the gun's tint)
		["c", Vector2(0.3, 0.95), Vector3(0, 0, -3.97), ZZ, st, 12, GF_BRAKE],  # muzzle brake body
		["c", Vector2(0.16, 0.06), Vector3(0, 0, -4.45), ZZ, Color(0.03, 0.03, 0.03), 8, GF_BORE]]  # the bore, black
	for z in [-3.7, -3.97, -4.24]:
		bar.append(["b", Vector3(0.86, 0.36, 0.11), Vector3(0, 0, z), X, st, 0, GF_BRAKE])  # brake baffles (the side ports between)
	# Heat reaches back from the muzzle: the inner tube 0 at its breech to 1 at the muzzle; the
	# outer tube (whose mouth sits round the inner one's breech) only its front half, faintly.
	return [_pmesh(mount, k), _pmesh(mast, k), _pmesh(gun, k), _pmesh(tele, k, Vector2(1.5, -8.0)), _pmesh(bar, k, Vector2(0.0, -4.5))]


## Merge primitive parts into one vertex-coloured ArrayMesh with the gun-metal shader's surface
## frame (see shaders/gun_metal.gdshader): UV the point on the surface in metres, UV2.x the heat
## weight (heat_z: the mesh's z where it is 0 and where 1; zero: none), CUSTOM0 the finish +
## facing, a seed and the surface's size. Parts marked near are left out of the mesh LOD.
## near may also be a level (int): with lod_keys [k1, k2, ...] (x k: Godot's LOD keys, edge
## length) level-n parts drop out from the n-th LOD on (true = 1: the pintle's one close-up LOD).
static func _pmesh(parts: Array, k: float, heat_z := Vector2.ZERO, lod_keys := PackedFloat32Array([0.5])) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var idx := PackedInt32Array()
	var lod_idx: Array[PackedInt32Array] = []  # per LOD: without the parts of its level and below
	for j in lod_keys.size():
		lod_idx.append(PackedInt32Array())
	var top_lvl := 0
	var pi := 0
	for p in parts:
		pi += 1
		var prim: PrimitiveMesh
		var cyl: bool = p[0] == "c"
		var r := 0.0
		var h := 0.0
		var karr := []  # a "k" part's own arrays (no PrimitiveMesh)
		if p[0] == "k":
			karr = _kbox_arrays(p[1] * k, float(p[5]) * k, p[8] if p.size() > 8 else Vector3(1, 1, 0))
		elif not cyl:
			var b := BoxMesh.new()
			b.size = p[1] * k
			prim = b
		else:
			var cy := CylinderMesh.new()
			r = p[1].x * k
			h = p[1].y * k
			cy.top_radius = r * (float(p[8]) if p.size() > 8 else 1.0)  # (top: +y, the rear once turned ZZ)
			cy.bottom_radius = r
			cy.height = h
			cy.radial_segments = p[5] if p.size() > 5 and int(p[5]) > 0 else 8
			cy.rings = 0
			prim = cy
		var fin: int = p[6] if p.size() > 6 else GF_BODY
		var lvl: int = int(p[7]) if p.size() > 7 else 0
		var arr: Array = karr if p[0] == "k" else prim.get_mesh_arrays()
		var xf := Transform3D(Basis.from_euler(p[3] * (PI / 180.0)), p[2] * k)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var puv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var base := verts.size()
		var seed := fposmod(sin(pi * 12.9898 + p[1].x * 78.233 + p[1].y * 37.719) * 43758.5453, 1.0)
		# The surface frame per vertex; flat faces (box sides, tube caps) are framed by their
		# normal and then measured from their own top-left corner (min u, min v of the face).
		var fu := PackedVector2Array()
		var fface := PackedFloat32Array()
		var groups := {}
		for j in v.size():
			var nn := (xf.basis * n[j]).normalized()
			var w := xf * v[j]
			verts.append(w)
			norms.append(nn)
			cols.append(p[4])
			uv2s.append(Vector2(clampf((w.z - heat_z.x) / (heat_z.y - heat_z.x), 0.0, 1.0) if heat_z != Vector2.ZERO else 0.0, 0.0))
			if cyl and absf(n[j].y) < 0.5:  # a tube's side: round it, and along it (from its +y end)
				fu.append(Vector2(puv[j].x * TAU * r, h * 0.5 - v[j].y))
				fface.append(0.0)
				continue
			var up := Vector3.UP if absf(nn.y) < 0.7 else Vector3.FORWARD
			var rt := up.cross(nn).normalized()
			up = nn.cross(rt)
			fu.append(Vector2(w.dot(rt), -w.dot(up)))
			var fc := 0.9 if cyl else (0.6 if nn.y > 0.7 else (0.75 if nn.y < -0.7 else (0.4 if absf(nn.z) > absf(nn.x) else 0.2)))
			fface.append(fc)
			var key := Vector3i((nn * 10.0).round())
			if not groups.has(key):
				groups[key] = []
			groups[key].append(j)
		var size := PackedVector2Array()
		size.resize(v.size())
		for j in v.size():
			if fface[j] == 0.0:
				size[j] = Vector2(TAU * r, h)
		for key in groups:
			var lo := Vector2(INF, INF)
			var hi := -lo
			for j in groups[key]:
				lo = lo.min(fu[j])
				hi = hi.max(fu[j])
			for j in groups[key]:
				fu[j] -= lo
				size[j] = hi - lo
		for j in v.size():
			uvs.append(fu[j])
			c0.append_array([fin + fface[j], fposmod(seed + fface[j] * 3.7, 1.0), size[j].x, size[j].y])
		for j in ix:
			idx.append(base + j)
			for l in lod_keys.size():
				if lvl == 0 or lvl > l + 1:
					lod_idx[l].append(base + j)
		top_lvl = maxi(top_lvl, lvl)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TEX_UV2] = uv2s
	a[Mesh.ARRAY_CUSTOM0] = c0
	a[Mesh.ARRAY_INDEX] = idx
	# The close-up parts (well under half a metre) drop out by the renderer's mesh LOD, which
	# switches on its own once they'd be about a pixel on screen (MeshLod's key: edge length).
	var lods := {}
	for l in mini(top_lvl, lod_keys.size()):
		lods[lod_keys[l] * k] = lod_idx[l]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods, CUSTOM0_FLAGS)
	return m


## A "k" part's arrays: a box with its four long (z) edges chamfered by ch (an octagonal
## section), its front (-z) end's section scaled by taper.x / taper.y and raised taper.z (metres
## after scaling): tapered noses, raked fronts, slanted magazine bases. Flat normals; the vertex
## and index layout of a PrimitiveMesh's arrays (TEX_UV unused: _pmesh frames flat faces itself).
static func _kbox_arrays(size: Vector3, ch: float, taper: Vector3) -> Array:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var c := clampf(ch, 0.0, minf(hx, hy) * 0.95)
	var sec := [Vector2(hx - c, hy), Vector2(hx, hy - c), Vector2(hx, -hy + c), Vector2(hx - c, -hy),
		Vector2(-hx + c, -hy), Vector2(-hx, -hy + c), Vector2(-hx, hy - c), Vector2(-hx + c, hy)]
	if c <= 0.0001:  # (a plain box: four corners, not eight)
		sec = [Vector2(hx, hy), Vector2(hx, -hy), Vector2(-hx, -hy), Vector2(-hx, hy)]
	var back := []
	var front := []
	for q: Vector2 in sec:
		back.append(Vector3(q.x, q.y, hz))
		front.append(Vector3(q.x * taper.x, q.y * taper.y + taper.z, -hz))
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var ix := PackedInt32Array()
	var mid := Vector3(0, taper.z * 0.5, 0)
	var face := func(pts: Array) -> void:
		var n := ((pts[1] - pts[0]) as Vector3).cross(pts[2] - pts[0]).normalized()
		var cen := Vector3.ZERO
		for q: Vector3 in pts:
			cen += q
		cen /= pts.size()
		if n.dot(cen - mid) < 0.0:
			n = -n
		var b0 := vs.size()
		for q: Vector3 in pts:
			vs.append(q)
			ns.append(n)
		for t in range(1, pts.size() - 1):  # a fan, wound clockwise seen from outside
			var a: Vector3 = pts[0]
			if ((pts[t] - a) as Vector3).cross(pts[t + 1] - a).dot(n) > 0.0:
				ix.append_array([b0, b0 + t + 1, b0 + t])
			else:
				ix.append_array([b0, b0 + t, b0 + t + 1])
	var m := sec.size()
	for j in m:
		face.call([back[j], back[(j + 1) % m], front[(j + 1) % m], front[j]])
	face.call(back)
	face.call(front)
	var uv := PackedVector2Array()
	uv.resize(vs.size())
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = ix
	return a


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	_items[parent].append(["b", size, Transform3D(Basis.from_euler(rot), pos), _paint(mat)])


## Small flat red triangle decal (point down), facing -Z.
func _tri(parent: Node3D, size: float, pos: Vector3, mat: Material) -> void:
	_items[parent].append(["p", Vector3(size, size * 0.85, 0.08), Transform3D(Basis(Vector3.BACK, PI), pos), _paint(mat)])


## A box's paint for the merged mesh: rgb, and in alpha the kind (1 paint, 0.5 camo, 0 lit-up).
static func _paint(mat: Material) -> Color:
	var m := mat as StandardMaterial3D
	if m.albedo_texture != null:
		return Color(1, 1, 1, 0.5)
	return Color(m.albedo_color, 0.0 if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED else 1.0)


static func set_surf_on(on: bool) -> void:
	surf_on = on
	for mk in _armour_mats:
		if (mk as Array)[3] != null:
			(_armour_mats[mk] as ShaderMaterial).set_shader_parameter("use_surf", on)
			if _pp_twin.has(_armour_mats[mk]):
				(_pp_twin[_armour_mats[mk]] as ShaderMaterial).set_shader_parameter("use_surf", on)


static func armour_material(pattern: Texture2D, clean := false, bake: Texture2D = null, surf: Texture2D = null) -> ShaderMaterial:
	var mk = [pattern, clean, bake, surf]  # (clean: V3's plates, no rivets or panel grid; bake: the Kagerou's baked map)
	if not _armour_mats.has(mk):
		if _armour_shader == null:
			_armour_shader = load("res://shaders/mech.gdshader")
		var m := ShaderMaterial.new()
		m.shader = _armour_shader
		if pattern:
			m.set_shader_parameter("pattern", pattern)
		m.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
		m.set_shader_parameter("stencil_tex", load("res://assets/tsf/stencils.png"))
		m.set_shader_parameter("detail_far", detail_far())
		m.set_shader_parameter("clean", clean)
		if bake:
			m.set_shader_parameter("bake_tex", bake)
			m.set_shader_parameter("use_bake", true)
		if surf:
			m.set_shader_parameter("surf_tex", surf)
			m.set_shader_parameter("use_surf", surf_on)
		_armour_mats[mk] = m
	return _armour_mats[mk]


## How far the armour's surface detail reaches (the shader fades it out by then): lod_mid, kept
## sensible when the mid LOD is off (lod_mid huge). --tsf-detail=off: none (A/B tests: the old look).
static func detail_far() -> float:
	return 0.001 if detail_off else clampf(lod_mid, 150.0, 500.0)


static func pp_material(m: ShaderMaterial) -> ShaderMaterial:
	if not _pp_twin.has(m):
		if _pp_shader == null:
			_pp_shader = Shader.new()
			_pp_sync()
			_armour_shader.changed.connect(_pp_sync)  # (AnimeLook marks the shader by its code: the twin follows)
		var t := m.duplicate() as ShaderMaterial
		t.shader = _pp_shader
		_pp_twin[m] = t
		_pp_back[t] = m
	return _pp_twin[m]


## The armour's shader, vertex-lit or its per-pixel twin (path checks miss the twin: it has no file).
static func is_armour_shader(sh: Shader) -> bool:
	return sh != null and (sh == _pp_shader or sh.resource_path.ends_with("mech.gdshader"))


static func _pp_sync() -> void:
	_pp_shader.code = _armour_shader.code.replace("render_mode vertex_lighting;", "#define MECH_PP")


func _pp_tick(cam: Camera3D, far: bool) -> void:
	if pp_mode == "":
		pp_mode = "off" if "--tsf-pp=off" in OS.get_cmdline_user_args() else ("all" if "--tsf-pp=all" in OS.get_cmdline_user_args() else "near")
	var want := pp_mode == "all"
	if pp_mode == "near" and pp_near > 0.0 and not far:
		var r := pp_near + (5.0 if _pp else -5.0)
		if cam.projection == Camera3D.PROJECTION_PERSPECTIVE:
			r *= tan(deg_to_rad(PP_FOV) * 0.5) / tan(deg_to_rad(cam.fov) * 0.5)
		want = _cam_d2 < r * r
	if want == _pp or _armour_shader == null:
		return
	_pp = want
	for g in find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		var m := gi.material_override as ShaderMaterial
		if m == null:
			continue
		if want and m.shader == _armour_shader:
			gi.material_override = pp_material(m)
		elif not want and _pp_back.has(m):
			gi.material_override = _pp_back[m]


## Which damage part a rigid part belongs to, and how low on the machine it is (road dust).
func _zone_of(part: Node3D) -> Array:
	var n: Node = part
	while n != null and n != self:
		for i in 2:
			if i < feet.size() and n == feet[i]:
				return ["l_leg" if i == 0 else "r_leg", 1.0]
			if i < shins.size() and n == shins[i]:
				return ["l_leg" if i == 0 else "r_leg", 0.8]
			if i < legs.size() and n == legs[i]:
				return ["l_leg" if i == 0 else "r_leg", 0.45]
			if i < units.size() and n == units[i]:
				return ["l_jump" if i == 0 else "r_jump", 0.3]
			if (i < arms.size() and n == arms[i]) or (i < forearms.size() and n == forearms[i]):
				return ["l_arm" if i == 0 else "r_arm", 0.0]
		if n == head:
			return ["head", 0.0]
		if n == torso:
			return ["torso", 0.0]
		if n == hips:
			return ["torso", 0.25]
		n = n.get_parent()
	return ["torso", 0.0]


## A mesh drawn with the armour material joins damage part `part`: it takes the wear that part has now
## (a mesh made after the damage was set, e.g. a pylon merged at rest, would otherwise show clean until
## the next 5% step, then scorched: swapped in and out with its pieces, it flickered).
func dmg_reg(part: String, mi: GeometryInstance3D) -> void:
	if not _dmg_mis.has(part):
		_dmg_mis[part] = []
	_dmg_mis[part].append(mi)
	if _dmg.has(part):
		mi.set_instance_shader_parameter(&"wear", float(_dmg[part]))


## Merge recorded primitives into one ArrayMesh. Camo boxes get the UVs the old box-local
## triplanar projection gave them (each face planar, x/y/z as Godot's BaseMaterial3D does it).
## Every painted box face also gets its surface-detail frame (shaders/mech.gdshader): UV2 the
## point on the face in metres from its top-left as you look at it, CUSTOM0 the face's size, a
## seed and its facing (1 side, 0.5 top, 0.25 underside; 0: no detail).
static func _merge(items: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var uv2s := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var ii := -1
	for it in items:
		ii += 1
		if it[0] == "l":  # a v2 loft
			MechV2.append_loft(it, verts, norms, cols, uvs, idx, PATTERN_SCALE, uv2s, c0)
			continue
		if it[0] == "g":  # a ready vertex-coloured mesh (v2: the pintle mounts), placed by it[2]
			MechV2.append_mesh(it, verts, norms, cols, uvs, idx, uv2s, c0)
			continue
		var prim: PrimitiveMesh
		if it[0] == "b":
			var b := BoxMesh.new()
			b.size = it[1]
			prim = b
		else:
			var pr := PrismMesh.new()
			pr.size = it[1]
			prim = pr
		var arr := prim.get_mesh_arrays()
		var xf: Transform3D = it[2]
		var c: Color = it[3]
		var camo := absf(c.a - 0.5) < 0.1
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var base := verts.size()
		var sz: Vector3 = it[1]
		var detail: bool = it[0] == "b" and c.a > 0.25  # (not the lit-up bits or the little prism decals)
		var bseed := fposmod(sin(ii * 12.9898 + sz.x * 78.233 + sz.y * 37.719 + sz.z * 11.13) * 43758.5453, 1.0)
		for j in v.size():
			verts.append(xf * v[j])
			norms.append((xf.basis * n[j]).normalized())
			cols.append(c)
			if detail:
				_face_frame(v[j], n[j], sz, bseed, uv2s, c0)
			elif it[0] == "b" and c.a < 0.25:  # (a lit box: its face's frame for the lamp's rim, mech.gdshader; facing 0, no surface detail)
				_face_frame(v[j], n[j], sz, bseed, uv2s, c0)
				c0[c0.size() - 1] = 0.0
			else:
				uv2s.append(Vector2.ZERO)
				c0.append_array([0.0, 0.0, 0.0, 0.0])
			if camo:
				var an := n[j].abs()
				var p := v[j] * PATTERN_SCALE
				if an.z >= an.x and an.z >= an.y:
					uvs.append(Vector2(p.x, -p.y))
				elif an.y >= an.x:
					uvs.append(Vector2(p.x, p.z))
				else:
					uvs.append(Vector2(-p.z, -p.y))
			else:
				uvs.append(Vector2.ZERO)
		for j in ix:
			idx.append(base + j)
	return _array_mesh(verts, norms, cols, uvs, idx, uv2s, c0)


## A box-local corner's place on its face (see _merge): u to the right and v down as you look at
## the face from outside (so stencils read the right way round on every side), in metres.
static func _face_frame(p: Vector3, nn: Vector3, sz: Vector3, seed: float, uv2s: PackedVector2Array, c0: PackedFloat32Array) -> void:
	var h := sz * 0.5
	var an := nn.abs()
	var f := 0
	if an.z >= an.x and an.z >= an.y:
		uv2s.append(Vector2(p.x + h.x if nn.z > 0.0 else h.x - p.x, h.y - p.y))
		f = 0 if nn.z > 0.0 else 1
		c0.append_array([sz.x, sz.y, fposmod(seed + f * 0.618034, 1.0), 1.0])
	elif an.x >= an.y:
		uv2s.append(Vector2(h.z - p.z if nn.x > 0.0 else p.z + h.z, h.y - p.y))
		f = 2 if nn.x > 0.0 else 3
		c0.append_array([sz.z, sz.y, fposmod(seed + f * 0.618034, 1.0), 1.0])
	else:
		uv2s.append(Vector2(p.x + h.x, p.z + h.z if nn.y > 0.0 else h.z - p.z))
		f = 4 if nn.y > 0.0 else 5
		c0.append_array([sz.x, sz.z, fposmod(seed + f * 0.618034, 1.0), 0.5 if nn.y > 0.0 else 0.25])


static func _array_mesh(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, idx: PackedInt32Array, uv2s := PackedVector2Array(), c0 := PackedFloat32Array()) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_INDEX] = idx
	var flags := 0
	if uv2s.size() == verts.size() and c0.size() == verts.size() * 4:
		a[Mesh.ARRAY_TEX_UV2] = uv2s
		a[Mesh.ARRAY_CUSTOM0] = c0
		flags = CUSTOM0_FLAGS
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	return m


## Past LOD_FAR from the viewing camera the detailed parts hide behind the one-mesh silhouette
## (upright or glide) and posing pauses; only the stance and a fall keep going. True while far.
func _far_lod(delta: float) -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d() if _sil else null
	var far := false
	if cam:
		var r := lod_far + (-25.0 if _far else 25.0)  # a little hysteresis
		_cam_d2 = cam.global_position.distance_squared_to(global_position)
		far = _cam_d2 > r * r
		if far and ZoomView.near_in_zoom(global_position, r):
			far = false  # (through the zoom: the near model, the Developer's playtest 2026-11-11 "i zoomed in but it was not the close up model")
		_pp_tick(cam, far)
		# (the small fittings hide past lod_mid by the engine's view range, from the zoom's camera too: through the zoom, its
		# true distance, they were missing; the Developer 2026-11-15 "TSFS in distance havent fully loaded in here when im
		# zooming". In the zoom's frame and near as it looks: the range lifted, back after)
		var fz := not _fittings.is_empty() and lod_mid < 1e8 and _cam_d2 > lod_mid * lod_mid and ZoomView.near_in_zoom(global_position, lod_mid)
		if fz != _fit_zoom:
			_fit_zoom = fz
			for gi in _fittings:
				if is_instance_valid(gi):
					gi.visibility_range_end = 0.0 if fz else lod_mid
	if _fit_range != lod_mid and not _fittings.is_empty():
		_fit_ranges()  # (the graphics quality changed)
	if far != _far:
		_far = far
		hips.visible = not far and not blown
		_sil.visible = far and not blown
	if not far:
		return false
	# Lying down out there: the silhouette lies on its side too (it isn't posed).
	var lying := fallen and _dn_t > 0.8
	_sil.basis = Basis(_dn_axis, deg_to_rad(86.0)) if lying else Basis()
	_sil.position.y = 1.2 if lying else 0.0
	_stance_eased = lerpf(_stance_eased, stance, 1.0 - exp(-10.0 * delta))
	# Wingmen wait for the cannons to deploy before firing them: keep that spring going.
	pintle_deploy = _servo(pintle_deploy, 1.0 if pintles_out and not fallen else 0.0, PINTLE_TRAVEL, clampf(delta, 0.0005, 0.05))
	_sil.mesh = _sil_meshes[1 if _stance_eased > 0.5 else 0]
	return true


func _mid_lod() -> void:
	if not use_mid_lod:
		return
	for mi in _part_mis:
		var m := mi.mesh as ArrayMesh
		if m == null:
			continue
		if not _lod_meshes.has(m):
			_lod_meshes[m] = MeshLod.with_mid(m, 0.4)
		mi.mesh = _lod_meshes[m]
	for g in find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi == _sil or gi in _part_mis or not gi is MeshInstance3D or (gi as MeshInstance3D).mesh == null:
			continue
		var bb := (gi as MeshInstance3D).mesh.get_aabb()
		var sz := bb.size * gi.global_transform.basis.get_scale() if gi.is_inside_tree() else bb.size * gi.scale
		if maxf(sz.x, maxf(sz.y, sz.z)) < FITTING_SIZE:
			_fittings.append(gi)
	_fit_ranges()


func _fit_ranges() -> void:
	_fit_range = lod_mid
	for m in _armour_mats.values() + _pp_twin.values():  # (the graphics quality changed: the detail reaches as far)
		(m as ShaderMaterial).set_shader_parameter(&"detail_far", detail_far())
	if _pint_mat:  # (the gun's detail too)
		_pint_mat.set_shader_parameter(&"detail_far", detail_far())
	_fit_zoom = false
	for gi in _fittings:
		if is_instance_valid(gi):
			gi.visibility_range_end = lod_mid if lod_mid < 1e8 else 0.0
