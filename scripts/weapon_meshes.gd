class_name WeaponMeshes
extends RefCounted
## The TSF's multi-purpose assault rifle (docs/art/concept/tsf-design.png, WEAPONS panel):
## a long slab receiver, a chunky square barrel shroud with a hollow muzzle, an under-barrel
## launcher tube, a top sight block with a red lens, a skeletal stock, pistol grip and magazine.
## Origin at the pistol grip, barrel along -Z. Muzzle at MUZZLE.
##
## A second type, the Type-18A 36 mm assault cannon (docs/ref/tsf_rifle_sheet.png), is built
## further down: same grip point, size and MUZZLE, so hands, tracers and flashes line up. A
## pilot picks it in the hangar terminal (Livery "rifle"); dress() puts either type on a mesh.

const MUZZLE := Vector3(0.0, 1.05, -7.1)
const T18_MUZZLE := Vector3(0.0, 1.6, -9.33)  # the Type-18A Mk.II's (its brake's end plate)
## Rifle types, as stored in a livery's "rifle" (append only: livery codes store the index).
## type21 .. type26 are the 2026-10-07 candidates built round the TSF's hand (see CANDIDATES).
## "type18" is the Type-18A as issued now: since 2026-10-12 the stocked B2 redesign (the
## Developer's pick of the design pass; built in scripts/t18_designs.gd as design "t18x").
## "type18mk1" the first Type-18A model and "type18mk2" the 2026-10-10 rebuild (held in the hand,
## no stock), both kept selectable (old saves' "type18" get the new one).
## The design pass's other variants (t18r refined, t18s brace stock, t18b bullpup, t18h heavy)
## stay buildable for the previews (held_mesh / T18Designs) but aren't issued.
## "type87v3" is the Type-87 assault cannon ("AC TYPE 87"; its pylon version AC TYPE 87-P) modelled in Blender for TSF V3 (tools/blender/v3_type87.py,
## the Developer 2026-10-14); V3 machines carry it (MechV3.RIFLE).
const TYPES := ["type87", "type18", "type21", "type24", "type19", "type26", "type28", "type30", "type18mk1", "type18mk2", "type87v3", "amws21", "t87s", "amws21s"]
const TYPE_NAMES := ["T-87 CLASSIC", "T-18A", "T-21 BATTLE", "T-24 BULLPUP", "T-19 LMG", "T-26 CARBINE", "T-28 LOOP", "T-30 OPTIC", "T-18A MK.I (OLD)", "T-18A MK.II (OLD)", "AC TYPE 87", "AMWS-21", "TYPE 87 SUPPORT", "AMWS-21 SUPPORT"]
const T87_GLB := "res://assets/tsf/v3/v3_type87.glb"
## (T87_GLB: one UV-mapped mesh "rifle" whose material is the baked albedo: wear, grime, markings.)
## The new designs the Developer is choosing between (renders: docs/art/rifle_designs.png).
const CANDIDATES := ["type21", "type24", "type19", "type26", "type28", "type30"]
## The rifles the hangar issues now (the Developer 2026-10-16: the old guns mothballed; their builds stay,
## TYPES keeps them for old codes and tests (--rifle=), but a livery holding one is refitted to DEFAULT_RIFLE).
## Since 2026-12-05 these come from THE EQUIPMENT REGISTRY (Equipment, data/equipment/guns/<id>.json): the Type 87
## family's files and any a mod adds. TYPES stays the wire's list (livery codes carry a built-in's index, a modded
## gun's id). known() is "is this a gun", issued() the hangar's list.
static func issued() -> Array:
	return Equipment.ids("guns")


## A gun the game can build: one of TYPES or one in the registry.
static func known(type: String) -> bool:
	return type in TYPES or Equipment.has("guns", type)
## Everyone's rifle unless a pilot picks another in the hangar (player, AI wingmates, other
## players, old saves and livery codes without a rifle). THE one switch: set it to a TYPES entry
## ("type87" classic, "type18" Type-18A, or a candidate). The Type-18A stays the default until the
## Developer says otherwise. Tests: --rifle=<type> forces the player's.
const DEFAULT_RIFLE := "type87v3"
## Where things leave each rifle, in the rifle mesh's own frame (barrel along -Z; the Type-18A's
## points are after its THICKEN about the bore line), for the RIGHT-hand gun: the muzzle (rounds,
## flashes, the muzzle light, barrel smoke), the ejection port on the right (outer) side (spent
## cases) and the magazine's middle. The left-hand gun is the mirror image (point(.., left)):
## its port and cases are on its left, the outer side again. Effects read these so any type lines up.
## The candidates also carry the hand: "grip" (the grip's top centre) and "rake" (radians the
## grip leans back) place the TSF's fingers round it (hand_boxes); "mesh_pos" puts the rifle in
## MechModel's fist node (metres) so the palm sits on the forearm's end; "mag_size" is the
## magazine (box, drum or belt can, metres) on the hip racks and dropped on a reload; "wrist" (degrees)
## tips the forearm up toward the hand while aiming so a long stock rides over it (MechModel._wrist).
const POINTS := {
	"type87": {"muzzle": MUZZLE, "port": Vector3(0.6, 1.25, -0.4), "mag": Vector3(0.0, -0.25, -1.45)},
	# Type-18A Mk.I (the first model): the long slot on the receiver's right side above the magazine.
	"type18mk1": {"muzzle": MUZZLE, "port": Vector3(0.82, 1.34, -1.0), "mag": Vector3(0.0, -0.76, -1.17)},
	# Type-18A (current, B2): T18Designs' "t18x" (the stock rides over the forearm, its saddle on
	# the armour); the hand baked into the gun's own mesh like the Mk.II.
	"type18": T18Designs.POINTS["t18x"],
	# Type-18A Mk.II (2026-10-10): built round the TSF's hand like the candidates, the hand baked
	# into the gun's own mesh ("baked": one draw per arm, gun-metal material; see held_mesh).
	"type18mk2": {"muzzle": T18_MUZZLE, "port": Vector3(0.66, 1.88, -0.85), "mag": Vector3(0, -0.45, -2.15),
		"grip": Vector3(0, 0.82, -0.2), "rake": 0.24, "mesh_pos": Vector3(0, 0, 0), "mag_size": Vector3(0.59, 1.12, 0.62),
		"baked": true},
	# Candidates: the palm at the origin, so the forearm's end meets the hand.
	"type21": {"muzzle": Vector3(0, 1.62, -9.4), "port": Vector3(0.49, 1.74, -0.7), "mag": Vector3(0, -0.15, -2.4),
		"grip": Vector3(0, 0.82, -0.2), "rake": 0.24, "mesh_pos": Vector3(0, 0, 0), "mag_size": Vector3(0.44, 1.2, 0.56)},
	"type24": {"muzzle": Vector3(0, 1.8, -7.9), "port": Vector3(0.6, 1.95, 1.2), "mag": Vector3(0, 3.45, 1.75),
		"grip": Vector3(0, 0.82, -0.2), "rake": 0.24, "mesh_pos": Vector3(0, 0, 0), "mag_size": Vector3(0.6, 1.2, 0.62),
		"reload_pitch": 55.0, "reload_roll": -0.7},
	"type19": {"muzzle": Vector3(0, 1.65, -9.4), "port": Vector3(0.57, 1.5, -0.75), "mag": Vector3(-0.35, 0.05, -2.6),
		"grip": Vector3(0, 0.82, -0.2), "rake": 0.24, "mesh_pos": Vector3(0, 0, 0), "mag_size": Vector3(0.66, 0.95, 0.6)},
	"type26": {"muzzle": Vector3(0, 1.65, -7.1), "port": Vector3(0.49, 1.78, -0.6), "mag": Vector3(0, -0.2, -2.1),
		"grip": Vector3(0, 0.82, -0.2), "rake": 0.24, "mesh_pos": Vector3(0, 0, 0), "mag_size": Vector3(0.5, 1.15, 0.6)},
	# Second batch: the Type-28's magazine stands up out of its top (reloads like the top drum);
	# the Type-30's is canted out on the inner side behind the grip.
	"type28": {"muzzle": Vector3(0, 1.76, -6.95), "port": Vector3(0.6, 2.05, 1.35), "mag": Vector3(0, 3.3, -0.65),
		"grip": Vector3(0, 0.82, -0.2), "rake": 0.24, "mesh_pos": Vector3(0, 0, 0), "mag_size": Vector3(0.38, 0.95, 0.47),
		"reload_pitch": 55.0, "reload_roll": -0.7},
	"type30": {"muzzle": Vector3(0, 1.78, -8.2), "port": Vector3(0.52, 2.02, 1.5), "mag": Vector3(-1.65, 0.65, 1.85),
		"grip": Vector3(0, 0.82, -0.2), "rake": 0.24, "mesh_pos": Vector3(0, 0, 0), "mag_size": Vector3(0.24, 1.2, 0.4)},
	# (The issued guns, the Type 87 family: the AC Type 87 "type87v3", the AMWS-21, the Type 87 Support "t87s" (one gun in both
	# hands: "two_hand", MechModel.gun_two_hand; the left under the fore-end "two_support", the fore-end's flat "two_palm"), the
	# AMWS-21 SUPPORT (its own butt in the shoulder "two_butt"): their points live in data/equipment/guns/<id>.json since
	# 2026-12-05, THE EQUIPMENT REGISTRY; _pts reads them there.)
}


## A rifle type's marker point ("muzzle", "port" or "mag"), rifle mesh frame; left: the left-hand
## (mirrored) gun's.
static func point(type: String, what: String, left := false) -> Vector3:
	if not known(type):
		type = DEFAULT_RIFLE
	var p: Vector3 = _pts(type)[what]
	return Vector3(-p.x, p.y, p.z) if left else p


## A type's POINTS entry: the registry's (Equipment "guns": the issued guns, modded ones), else the code's (the old
## designs; the design-pass types keep theirs in T18Designs.POINTS).
static func _pts(type: String) -> Dictionary:
	var g := Equipment.gun(type)
	if not g.is_empty():
		return g["points"]
	if POINTS.has(type):
		return POINTS[type]
	return T18Designs.POINTS.get(type, POINTS["type87"])


## A per-type setting from POINTS (grip, rake, mesh_pos, mag_size, muzzle2: a second barrel's mouth,
## the Type-87's 120 mm), or dflt.
static func info(type: String, what: String, dflt = null) -> Variant:
	if not known(type):
		type = DEFAULT_RIFLE
	return _pts(type).get(what, dflt)


## True for the types built round the TSF's hand (fingers wrap their grip; see hand_boxes).
static func has_hand(type: String) -> bool:
	return info(type, "grip") != null


## True for the types whose hand is part of the gun's own mesh (held_mesh), not separate boxes.
static func baked(type: String) -> bool:
	return bool(info(type, "baked", false))

static var _cache: ArrayMesh
static var _meshes := {}  # "type|detail|left" -> ArrayMesh (every mech shares them)


## Put a rifle of this type on a MeshInstance3D (mesh and material). detail: the first-person
## build (near the camera); otherwise the light one for external models. left: the left-hand gun
## (mirrored: ejection port on its left). Unknown = DEFAULT_RIFLE.
static func dress(mi: MeshInstance3D, type: String, detail := false, left := false) -> void:
	if not known(type):
		type = DEFAULT_RIFLE
	mi.mesh = mesh(type, detail, left)
	if baked(type):
		mi.material_override = MechModel.pintle_material()  # (gun metal, shared with the cannons)
		return
	if Equipment.has("guns", type):
		mi.material_override = equip_gun(type)[1]
		return
	mi.material_override = material() if type == "type87" else t18_material(detail)


## A rifle type's mesh (cached), right- or left-handed.
static func mesh(type: String, detail := false, left := false) -> ArrayMesh:
	if not known(type):
		type = DEFAULT_RIFLE
	var key := "%s|%s|%s" % [type, detail, left]
	if baked(type):  # (the default paint on the hand: a pilot's machine uses held_mesh)
		return held_mesh(type, 1.0, left, HELD_COLS)
	if not _meshes.has(key):
		if left:
			_meshes[key] = _mirrored(mesh(type, detail, false))
		elif Equipment.has("guns", type):
			_meshes[key] = equip_gun(type)[0]
		elif type == "type87":
			_meshes[key] = rifle()
		elif type == "type18mk1":
			_meshes[key] = t18(detail)
		else:
			var b := _B18.new(detail, type)
			b.build()
			_meshes[key] = b.st.commit()
	return _meshes[key]


## Triangles in a type's build (for the previews / budget).
static func tris(type: String, detail := false) -> int:
	var m := mesh(type, detail)
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		if idx != null and (idx as PackedInt32Array).size() > 0:
			n += (idx as PackedInt32Array).size() / 3
		else:
			n += (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


## The mirror image of a mesh across x = 0 (the left-hand gun): positions and normals flipped,
## and every triangle's winding reversed so its faces still point out.
static func _mirrored(src: ArrayMesh, keep_tangents := false) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for k in v.size():
			v[k] = Vector3(-v[k].x, v[k].y, v[k].z)
		a[Mesh.ARRAY_VERTEX] = v
		if a[Mesh.ARRAY_NORMAL] != null:
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			for k in n.size():
				n[k] = Vector3(-n[k].x, n[k].y, n[k].z)
			a[Mesh.ARRAY_NORMAL] = n
		if keep_tangents and a[Mesh.ARRAY_TANGENT] != null:  # (a normal-mapped gun: tangents mirrored, their handedness flipped)
			var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			for k in range(0, t.size(), 4):
				t[k] = -t[k]
				t[k + 3] = -t[k + 3]
			a[Mesh.ARRAY_TANGENT] = t
		else:
			a[Mesh.ARRAY_TANGENT] = null
		var idx = a[Mesh.ARRAY_INDEX]
		var lods := {}
		if idx != null and (idx as PackedInt32Array).size() > 0:
			a[Mesh.ARRAY_INDEX] = _flip_winding(idx)
			var sl := surface_lods(src, s)  # (its distance versions, wound the same way)
			for k in sl:
				lods[k] = _flip_winding(sl[k])
		else:
			for ai in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				var arr = a[ai]
				if arr == null or arr.size() == 0:
					continue
				for t in range(0, arr.size(), 3):
					var tmp = arr[t + 1]
					arr[t + 1] = arr[t + 2]
					arr[t + 2] = tmp
				a[ai] = arr
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods)
	return out


static func _flip_winding(src: PackedInt32Array) -> PackedInt32Array:
	var ii := src.duplicate()
	for t in range(0, ii.size() - 2, 3):
		var tmp := ii[t + 1]
		ii[t + 1] = ii[t + 2]
		ii[t + 2] = tmp
	return ii


## The index LODs (distance versions) of src's surface si as add_surface_from_arrays takes them (edge
## length -> indices), read back from the renderer. A copy made from surface_get_arrays alone loses the
## ones the glb importer generated (perf audit 2026-10-16: the Type-87s, the Type-79 and the 57 mm drew
## their full mesh at any distance). Empty without a renderer (headless) or if it has none.
static func surface_lods(src: Mesh, si: int) -> Dictionary:
	var out := {}
	if src == null or not src.get_rid().is_valid():
		return out
	var d := RenderingServer.mesh_get_surface(src.get_rid(), si)
	var n := int(d.get("index_count", 0))
	var ixd = d.get("index_data")
	if n <= 0 or not (ixd is PackedByteArray):
		return out
	var ib := (ixd as PackedByteArray).size() / n  # (2: 16-bit indices, 4: 32-bit)
	for l: Dictionary in d.get("lods", []):
		var b: PackedByteArray = l["index_data"]
		var ix := PackedInt32Array()
		if ib == 4:
			ix = b.to_int32_array()
		else:
			ix.resize(b.size() / 2)
			for i in ix.size():
				ix[i] = b.decode_u16(i * 2)
		if ix.size() >= 3:
			out[float(l["edge_length"])] = ix
	return out


## A copy of a Blender mesh's surfaces (its materials dropped: the caller sets the baked one as an
## override) with the importer's distance versions kept (surface_lods).
static func copy_surfaces(src: Mesh) -> ArrayMesh:
	var am := ArrayMesh.new()
	for si in src.get_surface_count():
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(si), [], surface_lods(src, si))
	return am


## (The run's --rifle= / --rifle-l=, picked out once: player_type is asked several times a tick.)
static var _gun_args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("--rifle=") or a.begins_with("--rifle-l="))


## The player's rifle type: --rifle=<type> (tests: type21, t24, 19, classic ...) forces it, else
## the pilot's hangar choice. hand: 1 the right hand's (the one gun, for anything that asks for one), 0 the left's (A GUN EACH
## HAND, list item 40: the livery's "rifle_l", Livery.gun_of; tests: --rifle-l=<type> forces the left's alone).
static func player_type(hand := 1) -> String:
	# Mission Builder seats carry the issued rifle. Keep the shared cockpit,
	# gun statistics and the external model independent of the local hangar.
	if Game.mission_id == "debug/custom_battle" and Game.has_meta("custom_rifle"):
		if hand == 0 and str(Game.get_meta("custom_rifle_l", "")) != "":
			return str(Game.get_meta("custom_rifle_l"))
		return str(Game.get_meta("custom_rifle"))
	var fit := Training.fit_for(Game.mission_id)
	if fit.has("rifle"):
		return parse_type(String(fit["rifle"]))  # (a simulator's own gun: the 4 v 4's long Support gun)
	var forced := ""
	for a in _gun_args:
		if a.begins_with("--rifle="):
			forced = parse_type(a.substr(8))
		elif hand == 0:
			return parse_type(a.substr(10))
	if forced != "":
		return forced
	if DebugScenes.current == "cockpit_poser" and CockpitPoser.hands != "":  # (the COCKPIT POSER's HANDS menu: CockpitPoser.hands_livery)
		return "t87s" if CockpitPoser.hands == "support" else "type87v3"
	var pilots = Engine.get_main_loop().root.get_node_or_null("Pilots") if Engine.get_main_loop() is SceneTree else null
	if pilots != null and not pilots.persona.is_empty():
		# (a story's premade pilot (Kirishima) flies her own machine: not my hangar's rifle choice)
		var tsf = pilots.persona.get("tsf", {})
		return parse_type(Livery.gun_of(tsf, hand)) if tsf is Dictionary else DEFAULT_RIFLE
	if MechModel.is_v3(MechModel.default_style()) and MechV3.RIFLE != "":
		# (V3's own, unless the hangar's picked another issued gun: the AMWS-21, the Developer 2026-11-05)
		var mine: String = pilots.sortie_gun(hand) if pilots != null else ""
		return mine if Equipment.is_issued("guns", mine) else MechV3.RIFLE
	if pilots != null:
		return pilots.sortie_gun(hand)
	return DEFAULT_RIFLE


## A loose rifle name to a TYPES entry: "type24", "t24", "24", "classic", "18a" ...
static func parse_type(s: String) -> String:
	s = s.to_lower()
	if known(s):
		return s
	if s.contains("classic"):
		return "type87"
	for t: String in TYPES:
		if s.contains(t.substr(4)):
			return t
	return DEFAULT_RIFLE


## The Blender Type-87's mesh (its surfaces' materials dropped: dress() sets the baked one) and material.
static func t87() -> Array:
	return textured_glb(T87_GLB)


## A registry gun's (Equipment "guns": the issued Type 87 family, modded guns) [mesh, material], loaded once per id: the
## model's one UV-mapped mesh and its baked albedo through the Type-87's heat shader (textured_glb), with the item's own
## barrel heat ("heat": barrel_z, bore_y, bore_r) and its own normal / roughness-metal maps if it gives them. A model
## without a baked texture keeps its own material (no barrel glow). Unknown: the default rifle's.
static var _equip := {}
static func equip_gun(type: String) -> Array:
	if _equip.has(type):
		return _equip[type]
	var g := Equipment.gun(type)
	if g.is_empty():
		return t87()
	var path := String(g["model"])
	var res = load(path)
	var root: Node = (res as PackedScene).instantiate() if res is PackedScene else null
	var mis: Array = root.find_children("*", "MeshInstance3D", true, false) if root != null else []
	if mis.is_empty():
		if root != null:
			root.free()
		print("EQUIPMENT: gun %s: %s has no mesh, the default rifle stands in" % [type, path])
		_equip[type] = t87()
		return _equip[type]
	var src: Mesh = (mis[0] as MeshInstance3D).mesh
	var src_mat = src.surface_get_material(0)
	root.free()
	if not (src_mat is StandardMaterial3D and (src_mat as StandardMaterial3D).albedo_texture != null):
		_equip[type] = [copy_surfaces(src), src_mat if src_mat != null else material()]
		return _equip[type]
	var out := textured_glb(path)
	var heat: Dictionary = g["heat"]
	if not heat.is_empty() or g["normal_map"] != "" or g["rm_map"] != "":
		var mat: ShaderMaterial = (out[1] as ShaderMaterial).duplicate()  # (its own: another gun on the same model keeps its look)
		if heat.has("barrel_z"):
			mat.set_shader_parameter(&"BARREL_Z", heat["barrel_z"])
		if not heat.is_empty():
			mat.set_shader_parameter(&"BORE_Y", heat["bore_y"])
			mat.set_shader_parameter(&"BORE_R", heat["bore_r"])
		if g["normal_map"] != "":
			mat.set_shader_parameter(&"normal_tex", load(String(g["normal_map"])))
			mat.set_shader_parameter(&"use_normal", true)
		if g["rm_map"] != "":
			mat.set_shader_parameter(&"rm_tex", load(String(g["rm_map"])))
			mat.set_shader_parameter(&"use_rm", true)
		out = [out[0], mat]
	_equip[type] = out
	return out


## One gun carried in both hands (the Type 87 Support).
static func two_handed(type: String) -> bool:
	return bool(info(type, "two_hand", false))


## The Type-87's pintle variant (tools/blender/t87_v2.py --variant=pintle, 2026-11-12: the hand Type 87 as it is in a
## short clamp rail under it, the Developer: "just this gun but in the clamp"): [mesh, material], rifle units like t87().
## Its pylon bracket: T87P_GUN_PINS (the two pin holes' middle, on the rail's underside), the pins 0.8 m apart on the
## machine. T87P_PINS: the old 87-P's, kept as the pylon frame the AC 57 (v3_ac57.py) is built to.
const T87P_GLB := "res://assets/tsf/v3/v3_type87_pintle.glb"
const T87P_PINS := Vector3(0, -0.05, 1.98)
const T87P_GUN_PINS := Vector3(0, -0.99, 1.34)
static func t87_pintle() -> Array:
	return textured_glb(T87P_GLB)


## The 57 mm pylon autocannon (tools/blender/v3_ac57.py, the Developer 2026-10-16): two parts, "body" and
## "barrel" (the shroud, barrel and brake: it runs out deployed and recoils), built with the drum on the
## right; left: the mirror image (the drum outboard on the left pylon). The same pins as the 87-P.
const AC57_GLB := "res://assets/tsf/v3/v3_ac57.glb"
const AC57_MUZZLE := Vector3(0, 1.35, -6.2)
static var _ac57 := {}  # left -> {"body", "barrel", "mat"}
static func ac57_parts(left: bool) -> Dictionary:
	if not _ac57.has(left):
		var root := (load(AC57_GLB) as PackedScene).instantiate()
		var out := {}
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var am := copy_surfaces(mi.mesh)
			var nm := String(mi.name).to_lower()
			var key := "barrel" if nm.begins_with("barrel") else ("stencil" if nm.begins_with("stencil") else "body")
			out[key] = (_stencil_left(am) if key == "stencil" else _mirrored(am)) if left else am
			if not out.has("mat"):
				var mat := (mi.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				mat.metallic = 0.12
				mat.roughness = 0.78
				mat.metallic_specular = 0.35
				out["mat"] = mat
		root.free()
		_ac57[left] = out
	return _ac57[left]


## The "57" stencil on the left gun: mirrored with the gun, then turned about its own centre (z flipped too:
## a half turn about the vertical, so the digits read the right way round from outboard).
static func _stencil_left(src: ArrayMesh) -> ArrayMesh:
	var zc := src.get_aabb().get_center().z
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for k in v.size():
			v[k] = Vector3(-v[k].x, v[k].y, 2.0 * zc - v[k].z)
			n[k] = Vector3(-n[k].x, n[k].y, -n[k].z)  # (a proper rotation: the winding stays)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, src.surface_get_material(s))
	return out


static var _textured := {}  # glb path -> [ArrayMesh, Material]
## A Blender gun exported as one UV-mapped mesh with its baked material: [ArrayMesh, Material], loaded once.
## (The Type-87s: shaders/t87_heat.gdshader, the baked albedo plus the 36 mm barrel's heat, per instance
## "barrel_heat": MechModel.gun_heat, set_gun_heat.)
static func textured_glb(path: String) -> Array:
	if not _textured.has(path):
		var root := (load(path) as PackedScene).instantiate()
		var mi := root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var src := mi.mesh
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/t87_heat.gdshader")
		mat.set_shader_parameter(&"albedo_tex", (src.surface_get_material(0) as StandardMaterial3D).albedo_texture)
		var am := copy_surfaces(src)
		root.free()
		_textured[path] = [am, mat]
	return _textured[path]


## A Blender-built gun (objects "<part>_<colour>", already in the rifle frame) as one vertex-coloured mesh.
static func glb_mesh(path: String, cols: Dictionary, uv_tile := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root := (load(path) as PackedScene).instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		# (a Blender duplicate's ".001", "_001" once imported: fp_fist_l's parts missed the palette and took the fallback below)
		var col: Color = cols.get(nm.substr(nm.find("_") + 1).trim_suffix("_001").trim_suffix(".001"), Color(0.2, 0.22, 0.31))
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var order := PackedInt32Array()
			if arr[Mesh.ARRAY_INDEX] != null:
				order = arr[Mesh.ARRAY_INDEX]
			else:
				for j in v.size():
					order.append(j)
			for j in order:
				st.set_color(col)
				st.set_normal(n[j])
				if uv_tile > 0.0:  # (a livery's camo: box-projected, one tile per uv_tile m, as the model's parts)
					var an := n[j].abs()
					st.set_uv((Vector2(v[j].z, v[j].y) if an.x >= an.y and an.x >= an.z else (Vector2(v[j].x, v[j].z) if an.y >= an.z else Vector2(v[j].x, v[j].y))) / uv_tile)
				st.add_vertex(v[j])
	root.free()
	st.index()
	return st.commit()


static func rifle() -> ArrayMesh:
	if _cache:
		return _cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var g1 := Color(0.17, 0.18, 0.21)  # main gunmetal
	var g2 := Color(0.25, 0.26, 0.3)  # lighter panels
	var g3 := Color(0.1, 0.1, 0.12)  # dark recesses
	var red := Color(1.0, 0.18, 0.12)
	var c := func(p: Vector3, s: Vector3, col: Color) -> void: BetaMeshes._cube(st, p, s, col)
	# Stock: two rails into a tall butt plate.
	c.call(Vector3(0, 1.35, 1.9), Vector3(0.7, 0.35, 2.4), g1)
	c.call(Vector3(0, 0.55, 2.1), Vector3(0.7, 0.3, 2.0), g1)
	c.call(Vector3(0, 0.85, 3.25), Vector3(0.95, 2.0, 0.45), g2)
	# Pistol grip, trigger guard, magazine.
	c.call(Vector3(0, -0.15, 0.25), Vector3(0.62, 1.5, 0.85), g3)
	c.call(Vector3(0, 0.15, -0.35), Vector3(0.5, 0.15, 0.7), g3)
	c.call(Vector3(0, -0.25, -1.45), Vector3(0.75, 1.75, 1.05), g1)
	c.call(Vector3(0, -1.05, -1.45), Vector3(0.82, 0.2, 1.12), g2)
	# Receiver with a lighter side panel and an ejection port.
	c.call(Vector3(0, 1.0, -0.9), Vector3(1.1, 1.35, 4.2), g1)
	c.call(Vector3(0, 0.75, -0.9), Vector3(1.16, 0.45, 3.4), g2)
	c.call(Vector3(0.56, 1.25, -0.4), Vector3(0.06, 0.35, 0.9), g3)
	# Top sight block with red lenses on both sides and the front.
	c.call(Vector3(0, 1.98, -0.7), Vector3(0.85, 0.7, 1.7), g2)
	c.call(Vector3(0, 2.4, -0.5), Vector3(0.6, 0.18, 1.1), g1)
	for sx in [-0.44, 0.44]:
		c.call(Vector3(sx, 2.0, -1.15), Vector3(0.05, 0.32, 0.4), red)
	c.call(Vector3(0, 2.0, -1.57), Vector3(0.45, 0.3, 0.05), red)
	# Barrel shroud: a big square section, rail on top, vents on the sides.
	c.call(Vector3(0, 1.05, -4.85), Vector3(1.4, 1.4, 3.9), g1)
	c.call(Vector3(0, 1.82, -4.85), Vector3(0.55, 0.16, 3.5), g2)
	for z in [-3.6, -4.4, -5.2, -6.0]:
		for sx in [-0.71, 0.71]:
			c.call(Vector3(sx, 1.05, z), Vector3(0.04, 0.6, 0.3), g3)
	# Hollow muzzle: a square ring with a dark bore.
	c.call(Vector3(0, 1.62, -6.95), Vector3(1.5, 0.35, 0.3), g2)
	c.call(Vector3(0, 0.48, -6.95), Vector3(1.5, 0.35, 0.3), g2)
	c.call(Vector3(-0.58, 1.05, -6.95), Vector3(0.35, 0.8, 0.3), g2)
	c.call(Vector3(0.58, 1.05, -6.95), Vector3(0.35, 0.8, 0.3), g2)
	c.call(Vector3(0, 1.05, -6.85), Vector3(0.82, 0.82, 0.1), g3)
	# Under-barrel launcher tube.
	c.call(Vector3(0, -0.05, -4.3), Vector3(0.85, 0.75, 3.2), g1)
	c.call(Vector3(0, -0.05, -5.95), Vector3(0.95, 0.85, 0.2), g3)
	st.generate_normals()
	_cache = st.commit()
	return _cache


static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.metallic = 0.4
	m.roughness = 0.55
	return PropDetail.std(m, "metal", 1.0)  # (gun-metal wear over the baked colours: scripts/prop_detail.gd)


# --- Type-18A 36 mm assault cannon ---------------------------------------------------------
# Built like CockpitDress: one merged mesh per build with a small generated pixel atlas in full
# colour (navy plates with seams, bevels, bolts, vents, stencils; a cyan sensor lens that glows
# through an emission atlas), nearest filtering, chamfered long edges and baked top-light.
# Two builds: detail (first person: real vent slots, muzzle ports and bore, magazine ribs,
# stencil ticks) and light (external models: the same silhouette, holes painted on).

const AT := 128.0  # atlas size, pixels
const R_PLATE := Rect2(0, 0, 32, 32)
const R_FLAT := Rect2(32, 0, 8, 8)
const R_EDGE := Rect2(40, 0, 8, 8)  # lighter navy: chamfers catch the light
const R_DARK := Rect2(48, 0, 8, 8)
const R_WHITE := Rect2(56, 0, 4, 4)
const R_RED := Rect2(60, 0, 4, 4)
const R_CYAN := Rect2(56, 4, 4, 4)
const R_LENS := Rect2(64, 0, 16, 16)
const R_BORE := Rect2(80, 0, 16, 16)
const R_BARS := Rect2(96, 0, 16, 4)  # white barcode stencil
const R_LOWER := Rect2(96, 8, 32, 8)
const R_MAG := Rect2(64, 16, 32, 32)
const R_BRAKE := Rect2(96, 16, 32, 16)
const R_PORTS := Rect2(96, 32, 32, 16)
const R_RECV := Rect2(0, 32, 64, 16)
const R_SHROUD := Rect2(0, 48, 64, 16)
const R_VENTS := Rect2(64, 48, 64, 16)

const THICKEN_X := 1.6  # cross-section scale about the bore line: as wide as the classic and a bit
const THICKEN_Y := 1.45  # more, deeper too, so it reads as a heavy 36 mm cannon in a TSF's hand
const NAVY := Color(0.2, 0.22, 0.31)  # the sheet's dark navy, a touch lifted to read in game
const LENS := Color(0.45, 0.9, 1.0)

# Shroud side panel (face coordinates: u rear -> front from z -2.9, v up from y 0.89).
const SHROUD_W := 2.7
const SHROUD_H := 0.64
const VENT_U := [[0.2, 0.57], [0.75, 1.12], [1.29, 1.66], [1.84, 2.21]]
const VENT_V := [[0.16, 0.26], [0.38, 0.48]]
# Muzzle brake side (u rear -> front from z -6.05, v up from y 0.70).
const BRAKE_W := 1.05
const BRAKE_H := 0.7
const PORT_U := [[0.22, 0.45], [0.62, 0.85]]
const PORT_V := [0.2, 0.5]

static var _t18_mesh := {}  # detail -> ArrayMesh
static var _t18_mat := {}  # detail -> StandardMaterial3D
static var _t18_tex: Array[ImageTexture] = []  # albedo, emission
static var t18_tris := {}  # detail -> triangle count (for the preview / budget)


## The Type-18A mesh (cached: every mech shares it).
static func t18(detail := false) -> ArrayMesh:
	if not _t18_mesh.has(detail):
		var b := _B18.new(detail)
		b.build()
		_t18_mesh[detail] = b.st.commit()
		t18_tris[detail] = b.tris
	return _t18_mesh[detail]


static func t18_material(detail := false) -> StandardMaterial3D:
	if not _t18_mat.has(detail):
		if _t18_tex.is_empty():
			var imgs := _t18_atlas()
			_t18_tex = [ImageTexture.create_from_image(imgs[0]), ImageTexture.create_from_image(imgs[1])]
		var m := StandardMaterial3D.new()
		m.albedo_texture = _t18_tex[0]
		m.vertex_color_use_as_albedo = true  # baked shade and recess darkening
		m.vertex_color_is_srgb = true
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if detail else BaseMaterial3D.SHADING_MODE_PER_VERTEX
		m.metallic = 0.35
		m.roughness = 0.5
		m.emission_enabled = true
		m.emission = Color.WHITE
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission_texture = _t18_tex[1]
		m.emission_energy_multiplier = 1.6
		_t18_mat[detail] = m
	return _t18_mat[detail]


## The mesh builder: quads with atlas UVs, chamfered prisms, panels with real holes.
class _B18:
	var st := SurfaceTool.new()
	var tris := 0
	var hi := false
	var xf := Transform3D.IDENTITY
	## The whole gun is drawn to the sheet's slim proportions, then thickened a little about the
	## bore line (muzzle unchanged) so it carries the classic rifle's bulk on screen.
	var post := Transform3D(Basis.from_scale(Vector3(THICKEN_X, THICKEN_Y, 1.0)), Vector3(0, MUZZLE.y * (1.0 - THICKEN_Y), 0))
	var post_n := post.basis.inverse().transposed()

	var design := "type18mk1"
	var edge_r := R_EDGE  # chamfer swatch
	var wall_r := R_FLAT  # hole walls and floors

	func _init(detail: bool, p_design := "type18mk1") -> void:
		hi = detail
		design = p_design
		if design != "type18mk1":  # the candidates: full size, neutral swatches tinted per vertex
			post = Transform3D.IDENTITY
			post_n = Basis.IDENTITY
			edge_r = R_GEDGE
			wall_r = R_GFLAT
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# A quad from 4 corners (p0 bottom-left, p1 bottom-right, p2 top-right, p3 top-left as seen
	# from outside) with uv fractions f of atlas rect r; n = outward normal. Points in xf's frame.
	func quad(p: Array, f: Array, n: Vector3, col: Color, r: Rect2) -> void:
		var w: Array[Vector3] = []
		for q in p:
			w.append(post * (xf * (q as Vector3)))
		var nw := (post_n * (xf.basis * n)).normalized()
		var order := [0, 2, 1, 0, 3, 2]
		if (w[1] - w[0]).cross(w[2] - w[0]).dot(nw) < 0.0:
			order = [0, 1, 2, 0, 2, 3]
		_emit(w, f, order, nw, col, r)
		tris += 2

	func tri(p: Array, f: Array, n: Vector3, col: Color, r: Rect2) -> void:
		var w: Array[Vector3] = []
		for q in p:
			w.append(post * (xf * (q as Vector3)))
		var nw := (post_n * (xf.basis * n)).normalized()
		var order := [0, 2, 1]
		if (w[1] - w[0]).cross(w[2] - w[0]).dot(nw) < 0.0:
			order = [0, 1, 2]
		_emit(w, f, order, nw, col, r)
		tris += 1

	func _emit(w: Array[Vector3], f: Array, order: Array, nw: Vector3, col: Color, r: Rect2) -> void:
		var s := 0.84 + 0.16 * nw.y - 0.04 * absf(nw.z)  # baked light: tops lighter, undersides darker
		var c := Color(col.r * s, col.g * s, col.b * s)
		var lo := r.position + Vector2(0.02, 0.02)
		var sz := r.size - Vector2(0.04, 0.04)
		st.set_normal(nw)
		st.set_color(c)
		for k in order:
			var fk: Vector2 = f[k]
			st.set_uv(Vector2(lo.x + sz.x * fk.x, lo.y + sz.y * (1.0 - fk.y)) / AT)
			st.add_vertex(w[k])

	func rect_q(o: Vector3, u: Vector3, v: Vector3, n: Vector3, u0: float, u1: float, v0: float, v1: float,
			fw: float, fh: float, col: Color, r: Rect2, flip := false) -> void:
		var a := v0 / fh
		var b := v1 / fh
		if flip:  # v runs down the face: keep the texture upright
			a = 1.0 - a
			b = 1.0 - b
		quad([o + u * u0 + v * v0, o + u * u1 + v * v0, o + u * u1 + v * v1, o + u * u0 + v * v1],
			[Vector2(u0 / fw, a), Vector2(u1 / fw, a), Vector2(u1 / fw, b), Vector2(u0 / fw, b)], n, col, r)

	## A flat panel (origin o at its u=0,v=0 corner, unit axes u, v, normal n, size fw x fh) with
	## rectangular holes cut in (Rect2s in u,v), each sunk depth d with walls and a dark floor.
	func holed(o: Vector3, u: Vector3, v: Vector3, n: Vector3, fw: float, fh: float, holes: Array, d: float,
			col: Color, r: Rect2, flip := false) -> void:
		var us := [0.0, fw]
		var vs := [0.0, fh]
		for h: Rect2 in holes:
			us.append_array([h.position.x, h.end.x])
			vs.append_array([h.position.y, h.end.y])
		us.sort()
		vs.sort()
		for j in vs.size() - 1:
			var v0: float = vs[j]
			var v1: float = vs[j + 1]
			if v1 - v0 < 1e-4:
				continue
			var run := -1.0
			for i in us.size() - 1:
				var u0: float = us[i]
				var u1: float = us[i + 1]
				if u1 - u0 < 1e-4:
					continue
				var cpt := Vector2((u0 + u1) * 0.5, (v0 + v1) * 0.5)
				var inside := false
				for h: Rect2 in holes:
					inside = inside or h.has_point(cpt)
				if inside:
					if run >= 0.0:
						rect_q(o, u, v, n, run, u0, v0, v1, fw, fh, col, r, flip)
						run = -1.0
				elif run < 0.0:
					run = u0
			if run >= 0.0:
				rect_q(o, u, v, n, run, fw, v0, v1, fw, fh, col, r, flip)
		var wall := col * Color(0.42, 0.42, 0.42)
		var floor_c := col * Color(0.12, 0.12, 0.12)
		var one := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for h: Rect2 in holes:
			var a := o + u * h.position.x + v * h.position.y
			var b := o + u * h.end.x + v * h.position.y
			var c := o + u * h.end.x + v * h.end.y
			var e := o + u * h.position.x + v * h.end.y
			var dn := -n * d
			quad([a + dn, b + dn, b, a], one, v, wall, wall_r)  # bottom wall, facing up
			quad([e, c, c + dn, e + dn], one, -v, wall * Color(0.7, 0.7, 0.7), wall_r)  # top wall
			quad([a + dn, a, e, e + dn], one, u, wall, wall_r)
			quad([b, b + dn, c + dn, c], one, -u, wall, wall_r)
			quad([a + dn, b + dn, c + dn, e + dn], one, n, floor_c, wall_r)

	## A box with chamfered long edges, extruded along local -Z from zb (back) to zf (front), in
	## frame t. Profile half-size hx, hy, chamfer ch. opt: "faces" {index: rect} overrides (0 +X,
	## 2 +Y, 4 -X, 6 -Y, odd = chamfers, 8 back cap, 9 front cap); "tile": split default-rect
	## flat sides into ~tile-long plates; "holes": {index: [Rect2...]} cut into a flat side
	## ("depth" deep); "bore": a hole size in the front cap; "caps": bit 1 back, bit 2 front.
	func prism(t: Transform3D, hx: float, hy: float, zb: float, zf: float, ch: float, col: Color,
			r := R_PLATE, opt := {}) -> void:
		xf = t
		var faces: Dictionary = opt.get("faces", {})
		var tile: float = opt.get("tile", 0.0)
		var holes: Dictionary = opt.get("holes", {})
		var caps: int = opt.get("caps", 3)
		var c := minf(ch, minf(hx, hy) * 0.95)
		var pr: Array[Vector2] = [Vector2(hx, -hy + c), Vector2(hx, hy - c), Vector2(hx - c, hy), Vector2(-hx + c, hy),
			Vector2(-hx, hy - c), Vector2(-hx, -hy + c), Vector2(-hx + c, -hy), Vector2(hx - c, -hy)]
		var length := zb - zf
		for i in 8:
			var a := pr[i]
			var b := pr[(i + 1) % 8]
			var dv := b - a
			if dv.length() < 1e-4:
				continue
			var n := Vector3(dv.y, -dv.x, 0).normalized()
			var fr: Rect2 = faces.get(i, edge_r if i % 2 == 1 else r)
			if holes.has(i):
				holed(Vector3(a.x, a.y, zb), Vector3(0, 0, -1), Vector3(dv.x, dv.y, 0).normalized(), n, length, dv.length(),
					holes[i], opt.get("depth", 0.12), col, fr, i == 4)
				continue
			var segs := 1
			if tile > 0.0 and not faces.has(i) and i % 2 == 0:
				segs = maxi(1, roundi(length / tile))
			var f0 := 1.0 if i == 4 else 0.0  # the -X side runs top-down: keep its texture upright
			for k in segs:
				var z0 := zb - length * k / segs
				var z1 := zb - length * (k + 1) / segs
				quad([Vector3(a.x, a.y, z0), Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(b.x, b.y, z0)],
					[Vector2(0, f0), Vector2(1, f0), Vector2(1, 1.0 - f0), Vector2(0, 1.0 - f0)], n, col, fr)
		for cap in 2:
			if not caps & (1 << cap):
				continue
			var z := zb if cap == 0 else zf
			var n := Vector3(0, 0, 1 if cap == 0 else -1)
			var fr: Rect2 = faces.get(8 + cap, r)
			# The middle band (or a band with a sunk bore), then the chamfer trapezoids.
			if cap == 1 and opt.has("bore"):
				var bs: Vector2 = opt["bore"]
				var hole := Rect2(Vector2(hx - bs.x * 0.5, hy - c - bs.y * 0.5), bs)
				holed(Vector3(hx, -hy + c, z), Vector3(-1, 0, 0), Vector3(0, 1, 0), n, 2.0 * hx, 2.0 * (hy - c), [hole],
					opt.get("bore_depth", 0.3), col, fr)
			else:
				_capq([Vector2(-hx, -hy + c), Vector2(hx, -hy + c), Vector2(hx, hy - c), Vector2(-hx, hy - c)], z, n, col, fr, hx, hy)
			if c > 1e-4:
				_capq([Vector2(-hx, hy - c), Vector2(hx, hy - c), Vector2(hx - c, hy), Vector2(-hx + c, hy)], z, n, col, fr, hx, hy)
				_capq([Vector2(-hx + c, -hy), Vector2(hx - c, -hy), Vector2(hx, -hy + c), Vector2(-hx, -hy + c)], z, n, col, fr, hx, hy)
		xf = Transform3D.IDENTITY

	func _capq(p: Array, z: float, n: Vector3, col: Color, r: Rect2, hx: float, hy: float) -> void:
		var q := []
		var f := []
		for v: Vector2 in p:
			q.append(Vector3(v.x, v.y, z))
			f.append(Vector2((v.x + hx) / (2.0 * hx), (v.y + hy) / (2.0 * hy)))
		quad(q, f, n, col, r)

	## A flat decal quad on a face: centre, half-extent axes, outward normal.
	func decal(cn: Vector3, ru: Vector3, up: Vector3, n: Vector3, col: Color, r: Rect2) -> void:
		var p := cn + n * 0.006
		quad([p - ru - up, p + ru - up, p + ru + up, p - ru + up], [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], n, col, r)

	## A red triangle marking pointing along -up.
	func marker(cn: Vector3, ru: Vector3, up: Vector3, n: Vector3, s: float) -> void:
		var p := cn + n * 0.007
		var h := Vector2(0.5, 0.5)
		tri([p - ru * s * 0.5 + up * s * 0.4, p + ru * s * 0.5 + up * s * 0.4, p - up * s * 0.45], [h, h, h], n, Color.WHITE, R_RED)

	func build() -> void:
		match design:
			"type21":
				_type21()
				return
			"type24":
				_type24()
				return
			"type19":
				_type19()
				return
			"type26":
				_type26()
				return
			"type28":
				_type28()
				return
			"type30":
				_type30()
				return
		var W := Color.WHITE
		var DK := Color(0.62, 0.62, 0.62)
		var X := Vector3.RIGHT
		var Y := Vector3.UP
		var Z := Vector3.BACK
		var at := func(y: float) -> Transform3D: return Transform3D(Basis(), Vector3(0, y, 0))
		var ch := func(v: float) -> float: return v if hi else minf(v, 0.06)
		# Receiver: a long navy body, a stepped hump and top shelf, a raised front block.
		prism(at.call(1.055), 0.5, 0.395, 0.75, -2.9, ch.call(0.08), W, R_PLATE, {"faces": {0: R_RECV, 4: R_RECV}, "tile": 1.2})
		prism(at.call(1.53), 0.4, 0.09, 0.35, -0.95, ch.call(0.05), W, R_PLATE)
		prism(at.call(1.485), 0.36, 0.045, -0.95, -2.12, 0.0, W, R_FLAT, {"caps": 2 if hi else 0})
		prism(at.call(1.12), 0.54, 0.56, -2.08, -2.96, ch.call(0.07), W, R_PLATE)
		prism(at.call(0.565), 0.43, 0.115, 0.25, -2.55, ch.call(0.04), W, R_PLATE, {"faces": {0: R_LOWER, 4: R_LOWER}})
		# Skeletal stock: top and bottom bars, a front post and the butt plate round an open window.
		prism(at.call(1.08), 0.25, 0.12, 2.7, 0.7, ch.call(0.04), W, R_PLATE, {"tile": 1.0, "caps": 0})
		prism(at.call(0.48), 0.25, 0.1, 2.7, 0.85, ch.call(0.04), W, R_PLATE, {"tile": 1.0, "caps": 0})
		prism(at.call(0.54), 0.25, 0.16, 0.95, 0.5, 0.0, W, R_PLATE, {"caps": 1})
		prism(at.call(0.79), 0.3, 0.51, 2.98, 2.65, ch.call(0.05), W, R_PLATE)
		if hi:
			prism(at.call(0.79), 0.26, 0.47, 3.05, 2.98, 0.03, DK, R_FLAT, {"caps": 1})  # rubber pad
		# Pistol grip, raked back (the fist covers it).
		var d := Vector3(0, cos(-0.16), sin(-0.16))
		var gb := Basis(X, d.cross(X), d)
		prism(Transform3D(gb, Vector3(0, 0.02, 0.22)), 0.27, 0.3, 0.45, -0.45, ch.call(0.05), DK, R_FLAT, {"caps": 1})
		# Box magazine with vertical ribs and a lighter base plate.
		prism(at.call(-0.2), 0.42, 0.65, -0.42, -1.92, ch.call(0.04), W, R_PLATE, {"faces": {0: R_MAG, 4: R_MAG}})
		prism(at.call(-0.83), 0.46, 0.05, -0.38, -1.96, 0.0, W, R_EDGE)
		if hi:
			for zc: float in [-0.6, -1.17, -1.74]:
				for sx: float in [-1.0, 1.0]:
					prism(Transform3D(Basis(), Vector3(sx * 0.44, -0.17, 0)), 0.03, 0.54, zc + 0.05, zc - 0.05, 0.0, W, R_EDGE)
		# Sensor block on a riser: cyan lens at the front, glowing strips on the sides.
		prism(at.call(1.6), 0.2, 0.07, -1.0, -1.6, 0.0, DK, R_FLAT, {"caps": 0})
		prism(at.call(1.83), 0.36, 0.19, -0.72, -1.86, ch.call(0.07), W, R_PLATE)
		prism(at.call(1.83), 0.27, 0.14, -1.86, -1.97, ch.call(0.04), W, R_PLATE, {"faces": {9: R_LENS}, "caps": 2})
		for sx: float in [-1.0, 1.0]:
			decal(Vector3(sx * 0.36, 1.84, -1.72), Vector3(0, 0, 0.09), Vector3(0, 0.07, 0), X * sx, W, R_CYAN)
		if hi:
			prism(at.call(2.05), 0.24, 0.03, -0.95, -1.6, 0.02, W, R_EDGE)  # top cap
			decal(Vector3(0, 1.84, -0.72), Vector3(0.2, 0, 0), Vector3(0, 0.1, 0), Z, W, R_BORE)  # rear display
			for sx: float in [-1.0, 1.0]:
				decal(Vector3(sx * 0.36, 1.93, -0.92), Vector3(0, 0, 0.08), Vector3(0, 0.012, 0), X * sx, W, R_WHITE)
				decal(Vector3(sx * 0.36, 1.89, -0.92), Vector3(0, 0, 0.08), Vector3(0, 0.012, 0), X * sx, W, R_WHITE)
		# Barrel shroud with two rows of vent slots (cut in close up, painted on far away).
		var vents := []
		for vu: Array in VENT_U:
			for vv: Array in VENT_V:
				vents.append(Rect2(vu[0], vv[0], vu[1] - vu[0], vv[1] - vv[0]))
		var sopt := {"faces": {0: R_SHROUD if hi else R_VENTS, 4: R_SHROUD if hi else R_VENTS}, "tile": 1.35}
		if hi:
			sopt["holes"] = {0: vents, 4: vents}
			sopt["depth"] = 0.16
		prism(at.call(1.21), 0.43, 0.41, -2.9, -5.6, ch.call(0.09), W, R_PLATE, sopt)
		prism(at.call(0.78), 0.4, 0.04, -2.95, -5.5, 0.0, DK, R_FLAT, {"caps": 2})  # lower lip
		prism(at.call(1.08), 0.3, 0.2, -5.6, -5.72, ch.call(0.04), W, R_PLATE, {"caps": 2})  # front step
		if hi:
			prism(at.call(1.635), 0.14, 0.015, -3.0, -5.45, 0.0, W, R_EDGE)  # top rail strip
		# Lower rail and rod under the barrel, clamped at the front.
		prism(at.call(0.67), 0.21, 0.07, -2.85, -5.35, ch.call(0.03), DK, R_PLATE, {"caps": 2})
		prism(at.call(0.66), 0.08, 0.06, -5.35, -6.2, 0.0, DK, R_FLAT, {"caps": 2})
		prism(at.call(0.82), 0.12, 0.22, -6.0, -6.15, 0.0, DK, R_FLAT)
		# Barrel and collar (octagonal), then the boxy muzzle brake with square ports.
		prism(at.call(1.05), 0.19, 0.19, -5.65, -6.1, 0.111, DK, R_FLAT, {"caps": 0})
		prism(at.call(1.05), 0.25, 0.25, -5.92, -6.08, 0.146, W, R_EDGE, {"caps": 1})
		var bopt := {"faces": {0: R_BRAKE if hi else R_PORTS, 4: R_BRAKE if hi else R_PORTS, 9: R_BRAKE if hi else R_BORE}}
		if hi:
			var ports := []
			for pu: Array in PORT_U:
				ports.append(Rect2(pu[0], PORT_V[0], pu[1] - pu[0], PORT_V[1] - PORT_V[0]))
			bopt["holes"] = {0: ports, 4: ports}
			bopt["depth"] = 0.2
			bopt["bore"] = Vector2(0.3, 0.3)
		prism(at.call(1.05), 0.5, 0.43, -6.05, -7.1, ch.call(0.08), W, R_PLATE, bopt)
		# Markings: red triangles, white stencil ticks.
		for sx: float in [-1.0, 1.0]:
			marker(Vector3(sx * 0.54, 1.24, -2.52), Vector3(0, 0, -sx), Y, X * sx, 0.22)
			if hi:
				marker(Vector3(sx * 0.43, 0.97, -5.4), Vector3(0, 0, -sx), Y, X * sx, 0.1)
				for k in 3:
					decal(Vector3(sx * 0.25, 1.1, 2.0 + k * 0.1), Vector3(0, 0, 0.015), Vector3(0, 0.05, 0), X * sx, W, R_WHITE)
				decal(Vector3(sx * 0.25, 0.48, 2.3), Vector3(0, 0, 0.1), Vector3(0, 0.015, 0), X * sx, W, R_WHITE)
				decal(Vector3(sx * 0.54, 0.75, -2.5), Vector3(0, 0, 0.18), Vector3(0, 0.03, 0), X * sx, W, R_BARS)
		marker(Vector3(0, 1.62, -5.3), Vector3(1, 0, 0), Z, Y, 0.14)

	# --- The candidates (2026-10-07): big machine guns built round the TSF's hand ------------
	# All right-handed (port on +X); the left gun is the mirror. Palm at the origin, the grip
	# from POINTS "grip"/"rake", the bore about y 1.6, the barrel along -Z. Behind the hand the
	# forearm runs under everything below y ~1.4, so stocks and bodies there sit on top of it.

	func _ch(v: float) -> float:
		return v if hi else 0.0

	func _at(y: float, x := 0.0) -> Transform3D:
		return Transform3D(Basis(), Vector3(x, y, 0))

	## A frame whose local -Z runs down, its bottom leaning forward by tilt (grips, magazines):
	## local x stays x, hy is the depth along the bore.
	func _down(o: Vector3, tilt: float) -> Transform3D:
		return Transform3D(Basis(Vector3.RIGHT, tilt - PI * 0.5), o)

	## Side vents on faces 0 and 4 of a prism: cut in close up, painted on (R_GVENT) far away.
	func _vents(length: float, height: float, n: int) -> Dictionary:
		if not hi:
			return {"faces": {0: R_GVENT, 4: R_GVENT}}
		var s := []
		var pitch := length / n
		for k in n:
			s.append(Rect2(pitch * (k + 0.2), height * 0.3, pitch * 0.6, height * 0.4))
		return {"holes": {0: s, 4: s}, "depth": 0.14}

	## A muzzle device's front: a sunk bore close up, painted far away.
	func _bore(size: float) -> Dictionary:
		return {"bore": Vector2(size, size), "bore_depth": 0.4} if hi else {"faces": {9: R_BORE}}

	## The ejection port on the right (outer) side: a dark slot with a deflector lip above it.
	func _port(p: Vector3, hl: float, hh: float) -> void:
		decal(p, Vector3(0, 0, -hl), Vector3(0, hh, 0), Vector3.RIGHT, Color(0.06, 0.06, 0.07), R_GFLAT)
		prism(Transform3D(Basis(), Vector3(p.x + 0.03, p.y + hh + 0.05, 0)), 0.05, 0.05, p.z + hl + 0.15, p.z - hl, 0.0, GM, R_GEDGE)

	## Pistol grip (raked back, finger-grooved: the hand wraps it), trigger and guard.
	func _grip(col: Color) -> void:
		var g0: Vector3 = POINTS[design]["grip"]
		var t := _down(g0, -float(POINTS[design]["rake"]))
		prism(t, 0.3, 0.42, 0.25, -1.9, _ch(0.08), col, R_GRIB, {"caps": 0})
		prism(t, 0.34, 0.47, -1.85, -2.05, _ch(0.05), col, R_GFLAT)  # flared base
		prism(_down(Vector3(0, 0.82, -1.3), -0.15), 0.09, 0.08, 0.0, -0.65, 0.0, BK, R_GFLAT, {"caps": 2})  # trigger
		prism(_at(-0.04), 0.09, 0.06, -0.85, -1.62, 0.0, col, R_GFLAT, {"caps": 1})  # guard
		prism(_down(Vector3(0, 0.84, -1.56), 0.0), 0.09, 0.06, 0.0, -0.9, 0.0, col, R_GFLAT, {"caps": 0})

	## A curved box magazine below the receiver from top (two bends), and its base plate.
	func _box_mag(top: Vector3, hx: float, hy: float, l1: float, l2: float, col: Color) -> void:
		var m1 := _down(top, 0.12)
		var mo := {"faces": {2: R_GPLATE, 6: R_GPLATE}, "caps": 0}
		prism(m1, hx, hy, 0.0, -l1, _ch(0.05), col, R_GPLATE, mo)
		var m2 := _down(m1 * Vector3(0, 0, -l1 + 0.05), 0.42)
		prism(m2, hx, hy - 0.02, 0.06, -l2, _ch(0.05), col, R_GPLATE, mo)
		prism(m2, hx + 0.04, hy + 0.04, -l2, -l2 - 0.14, 0.0, FU, R_GFLAT)

	## Red triangles each side and white stencils.
	func _marks(x: float, y: float, z: float) -> void:
		for sx: float in [-1.0, 1.0]:
			marker(Vector3(sx * x, y, z), Vector3(0, 0, -sx), Vector3.UP, Vector3.RIGHT * sx, 0.24)
			if hi:
				decal(Vector3(sx * x, y - 0.22, z + 0.55), Vector3(0, 0, 0.3), Vector3(0, 0.035, 0), Vector3.RIGHT * sx, Color.WHITE, R_BARS)

	## Type-21 battle rifle: the classic profile, long receiver under a carry handle, a curved box
	## magazine ahead of the hand, a ribbed octagonal handguard and a long barrel.
	func _type21() -> void:
		prism(_at(1.1), 0.5, 0.3, 1.1, -3.0, _ch(0.06), GM, R_GPLATE, {"tile": 1.4})  # lower receiver
		prism(_at(1.76), 0.47, 0.37, 1.1, -3.0, _ch(0.08), GM, R_GPLATE, {"tile": 1.4})  # upper
		_port(Vector3(0.47, 1.74, -0.7), 0.5, 0.15)
		prism(_at(0.72), 0.4, 0.1, -1.6, -2.95, 0.0, GM, R_GFLAT)  # magwell
		# Carry handle with sights, a cyan sensor lens at its front.
		prism(_at(2.35), 0.16, 0.25, 0.95, 0.5, 0.0, GM, R_GFLAT)
		prism(_at(2.35), 0.16, 0.25, -2.3, -2.75, 0.0, GM, R_GFLAT)
		prism(_at(2.66), 0.17, 0.1, 1.0, -2.8, _ch(0.04), FU, R_GPLATE, {"tile": 1.9})
		prism(_at(2.86), 0.1, 0.1, 0.95, 0.6, 0.0, GM, R_GFLAT)
		prism(_at(2.66), 0.13, 0.08, -2.8, -2.88, 0.0, Color.WHITE, R_LENS, {"faces": {9: R_LENS}, "caps": 2})
		# Octagonal handguard with vents, a collar, the front sight post.
		prism(_at(1.62), 0.55, 0.55, -3.0, -6.0, 0.16, FU, R_GPLATE, _vents(3.0, 0.78, 4))
		prism(_at(1.62), 0.36, 0.36, -6.0, -6.25, 0.1, GM, R_GFLAT)
		prism(_at(2.3), 0.09, 0.42, -6.05, -6.22, 0.0, GM, R_GFLAT)
		# Barrel and a slotted flash hider.
		prism(_at(1.62), 0.21, 0.21, -6.25, -8.6, 0.08, BK, R_GFLAT, {"caps": 0})
		prism(_at(1.62), 0.27, 0.27, -8.6, -9.4, 0.1, BK, R_GPLATE, _bore(0.22))
		_box_mag(Vector3(0, 0.82, -2.27), 0.34, 0.55, 1.2, 1.0, OD)
		# Straight-line stock over the forearm.
		prism(_at(1.86), 0.36, 0.42, 2.3, 1.1, _ch(0.1), GM, R_GPLATE, {"caps": 1})
		prism(_at(1.98), 0.36, 0.52, 4.1, 2.2, _ch(0.12), FU, R_GPLATE, {"tile": 1.0})
		prism(_at(1.98), 0.38, 0.56, 4.32, 4.1, _ch(0.08), BK, R_GFLAT)
		_grip(FU)
		_marks(0.5, 1.1, -2.55)
		for sx: float in [-1.0, 1.0]:
			decal(Vector3(sx * 0.365, 2.05, 3.2), Vector3(0, 0, 0.55), Vector3(0, 0.08, 0), Vector3.RIGHT * sx, NV, R_GFLAT)

	## Type-24 bullpup: the action and body behind the hand riding on the forearm, a big drum
	## standing on top of it (the sight offset to the outer side to see past it, as on old
	## top-fed guns), a vented shroud and a muzzle brake out front.
	func _type24() -> void:
		prism(_at(1.1), 0.5, 0.32, 0.4, -2.4, _ch(0.06), FU, R_GPLATE)  # trigger housing
		prism(_at(1.95), 0.58, 0.55, 3.75, -2.8, 0.2, GM, R_GPLATE, {"tile": 1.6})  # body
		prism(_at(1.92), 0.48, 0.44, -2.8, -3.2, 0.14, GM, R_GFLAT)  # nose
		prism(_at(2.55), 0.4, 0.12, 3.75, 2.9, _ch(0.06), FU, R_GPLATE)  # cheek rest
		prism(_at(1.92), 0.62, 0.62, 4.35, 3.75, 0.22, BK, R_GRIB, {"faces": {8: R_GFLAT}})  # thick butt pad
		_port(Vector3(0.58, 1.95, 1.2), 0.5, 0.17)
		# The drum on the body, fed down its neck: round from the side, the hub outboard.
		prism(_at(2.62), 0.3, 0.16, 2.35, 1.15, 0.0, FU, R_GFLAT, {"caps": 0})
		var dt := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0, 3.6, 1.75))
		prism(dt, 1.18, 1.18, 0.5, -0.5, 0.34, OD, R_GRIB, {"faces": {8: R_GDRUM, 9: R_GDRUM}})
		prism(dt, 0.28, 0.28, -0.5, -0.62, 0.08, GM, R_GFLAT, {"caps": 2})
		prism(dt, 0.28, 0.28, 0.62, 0.5, 0.08, GM, R_GFLAT, {"caps": 1})
		# Offset sight on an outboard bracket ahead of the drum, the cyan lens forward.
		prism(_at(2.55), 0.2, 0.06, 0.4, -2.7, 0.0, GM, R_GRIB)
		prism(_at(2.62, 0.5), 0.12, 0.08, -1.0, -2.2, 0.0, GM, R_GFLAT)  # bracket
		prism(_at(2.95, 0.62), 0.24, 0.28, -0.9, -2.3, _ch(0.07), FU, R_GPLATE)
		prism(_at(2.95, 0.62), 0.17, 0.19, -2.3, -2.38, 0.0, Color.WHITE, R_LENS, {"faces": {9: R_LENS}, "caps": 2})
		# Shroud with vents, barrel and a ported muzzle brake.
		prism(_at(1.85), 0.42, 0.42, -3.2, -6.0, 0.14, FU, R_GPLATE, _vents(2.8, 0.56, 4))
		prism(_at(1.8), 0.19, 0.19, -6.0, -6.9, 0.08, BK, R_GFLAT, {"caps": 0})
		var bo := _bore(0.24)
		if hi:
			var ports := [Rect2(0.15, 0.12, 0.25, 0.24), Rect2(0.55, 0.12, 0.25, 0.24)]
			bo["holes"] = {0: ports, 4: ports}
			bo["depth"] = 0.16
		prism(_at(1.8), 0.36, 0.32, -6.9, -7.9, _ch(0.06), GM, R_GPLATE, bo)
		_grip(FU)
		_marks(0.5, 1.1, -1.9)
		for sx: float in [-1.0, 1.0]:
			decal(Vector3(sx * 0.585, 1.65, 2.9), Vector3(0, 0, 0.7), Vector3(0, 0.09, 0), Vector3.RIGHT * sx, NV, R_GFLAT)

	## Type-19 light machine gun: a tall receiver with a navy feed cover, a belt can slung under
	## the inner side feeding a brass belt up into it, a finned heavy barrel with a carry handle,
	## a folded bipod and a skeleton stock.
	func _type19() -> void:
		prism(_at(1.55), 0.55, 0.62, 1.0, -2.7, _ch(0.1), GM, R_GPLATE, {"tile": 1.3})
		prism(_at(2.28), 0.5, 0.13, 0.7, -1.8, _ch(0.05), NV, R_GPLATE)  # feed cover
		prism(_at(2.2), 0.56, 0.08, -1.8, -1.95, 0.0, GM, R_GFLAT)  # its hinge
		prism(_at(2.6), 0.15, 0.2, 0.6, 0.38, 0.0, GM, R_GFLAT)  # rear sight leaf
		_port(Vector3(0.55, 1.45, -0.75), 0.45, 0.16)
		# Belt can under the inner side, lid and handle; the belt climbs into the feed.
		prism(_at(0.05, -0.35), 0.55, 0.75, -1.9, -3.3, _ch(0.06), OD, R_GPLATE)
		prism(_at(0.86, -0.35), 0.58, 0.07, -1.85, -3.35, 0.0, FU, R_GFLAT)
		prism(_at(0.1, -0.93), 0.04, 0.12, -2.2, -3.0, 0.0, FU, R_GFLAT)
		var nb := 5 if hi else 4
		for k in nb:
			var f := k / float(nb - 1)
			var p := Vector3(-0.62, lerpf(0.98, 1.6, f), lerpf(-2.65, -1.35, f))
			prism(Transform3D(Basis(), p), 0.09, 0.09, 0.15, -0.34, 0.0, BR, R_GFLAT, {"caps": 2})
			if hi:  # the links
				prism(Transform3D(Basis(), p), 0.11, 0.11, 0.3, 0.15, 0.0, BK, R_GFLAT, {"caps": 0})
		# Jacket, heavy barrel with cooling fins, carry handle.
		prism(_at(1.65), 0.45, 0.45, -2.7, -3.6, 0.14, GM, R_GPLATE, _vents(0.9, 0.62, 2))
		prism(_at(1.65), 0.22, 0.22, -3.6, -8.6, 0.09, BK, R_GFLAT, {"caps": 0})
		for z: float in [-3.95, -4.35, -4.75, -5.15]:
			prism(_at(1.65), 0.33, 0.33, z, z - 0.12, _ch(0.1), BK, R_GFLAT)
		prism(_at(2.25), 0.1, 0.15, -2.75, -2.9, 0.0, GM, R_GFLAT)
		prism(_at(2.25), 0.1, 0.15, -3.45, -3.6, 0.0, GM, R_GFLAT)
		prism(_at(2.47), 0.12, 0.09, -2.7, -3.65, 0.0, FU, R_GFLAT)
		# Gas tube and block, the folded bipod under the barrel.
		prism(_at(1.15), 0.12, 0.12, -3.6, -6.8, 0.0, GM, R_GFLAT, {"caps": 0})
		prism(_at(1.32), 0.22, 0.4, -6.8, -7.15, _ch(0.05), GM, R_GFLAT)
		prism(_at(0.92), 0.28, 0.12, -6.85, -7.25, 0.0, BK, R_GFLAT)
		for sx: float in [-1.0, 1.0]:
			prism(_at(0.86, sx * 0.2), 0.07, 0.07, -4.4, -6.9, 0.0, BK, R_GFLAT, {"caps": 1})
			prism(_at(0.86, sx * 0.2), 0.1, 0.12, -4.25, -4.45, 0.0, BK, R_GFLAT)
		prism(_at(2.1), 0.08, 0.3, -8.15, -8.3, 0.0, GM, R_GFLAT)  # front sight
		prism(_at(1.65), 0.29, 0.29, -8.6, -9.4, 0.1, BK, R_GPLATE, _bore(0.24))
		# Small optic on the rail ahead of the feed cover.
		prism(_at(2.42), 0.22, 0.2, -1.98, -2.65, _ch(0.05), FU, R_GPLATE)
		prism(_at(2.42), 0.15, 0.13, -2.65, -2.72, 0.0, Color.WHITE, R_LENS, {"faces": {9: R_LENS}, "caps": 2})
		# Skeleton stock: buffer, top bar, strut, butt plate.
		prism(_at(1.8), 0.3, 0.28, 1.9, 1.0, _ch(0.08), GM, R_GFLAT, {"caps": 1})
		prism(_at(2.2), 0.25, 0.18, 3.85, 1.9, 0.0, FU, R_GPLATE, {"caps": 0})
		prism(_at(1.6), 0.25, 0.15, 3.85, 1.9, 0.0, FU, R_GPLATE, {"caps": 0})
		prism(_at(1.9), 0.3, 0.6, 4.1, 3.8, _ch(0.06), BK, R_GPLATE)
		_grip(FU)
		_marks(0.55, 1.2, -2.2)

	## Type-26 carbine: short and fat, a railed square handguard over an under-barrel grenade
	## launcher, a square suppressor, a holo sight with a glowing window, a long magazine, a rod stock.
	func _type26() -> void:
		prism(_at(1.1), 0.5, 0.3, 0.9, -2.2, _ch(0.06), GM, R_GPLATE)
		prism(_at(1.78), 0.47, 0.38, 0.9, -2.2, _ch(0.08), GM, R_GPLATE)
		_port(Vector3(0.47, 1.78, -0.6), 0.45, 0.15)
		prism(_at(0.72), 0.42, 0.1, -1.45, -2.65, 0.0, GM, R_GFLAT)  # magwell
		# Square railed handguard, the launcher tube under it.
		prism(_at(1.68), 0.52, 0.5, -2.2, -5.3, _ch(0.08), FU, R_GPLATE, _vents(3.1, 0.84, 3))
		prism(_at(2.22), 0.2, 0.05, 0.85, -5.25, 0.0, GM, R_GRIB, {"caps": 0})
		for sx: float in [-1.0, 1.0]:
			prism(_at(1.68, sx * 0.54), 0.03, 0.17, -2.4, -5.1, 0.0, GM, R_GRIB, {"caps": 0})
		prism(_at(0.88), 0.32, 0.32, -2.85, -5.08, 0.1, GM, R_GPLATE, {"caps": 1})
		prism(_at(0.88), 0.36, 0.36, -5.08, -5.3, 0.11, BK, R_GFLAT, _bore(0.34))
		prism(_at(1.18), 0.2, 0.06, -2.8, -4.9, 0.0, FU, R_GFLAT, {"caps": 0})  # its rail mount
		# Square suppressor.
		prism(_at(1.65), 0.33, 0.33, -5.3, -7.1, 0.1, BK, R_GPLATE, _bore(0.2))
		# Holo sight: a base, a frame round a glowing window.
		prism(_at(2.33), 0.3, 0.06, -0.2, -1.4, 0.0, FU, R_GFLAT)
		for sx: float in [-1.0, 1.0]:
			prism(_at(2.72, sx * 0.27), 0.05, 0.34, -0.45, -1.25, 0.0, FU, R_GFLAT)
		prism(_at(3.08), 0.32, 0.06, -0.4, -1.3, 0.0, FU, R_GFLAT)
		prism(_at(2.72), 0.22, 0.3, -1.12, -1.17, 0.0, Color.WHITE, R_LENS, {"faces": {8: R_LENS, 9: R_LENS}})
		_box_mag(Vector3(0, 0.82, -2.05), 0.4, 0.56, 1.15, 1.05, OD)
		# Collapsing stock: buffer, two rods, butt plate.
		prism(_at(1.8), 0.26, 0.26, 1.8, 0.9, _ch(0.08), GM, R_GFLAT, {"caps": 1})
		prism(_at(2.05), 0.1, 0.09, 3.3, 1.8, 0.0, GM, R_GFLAT, {"caps": 0})
		prism(_at(1.56), 0.1, 0.08, 3.3, 1.5, 0.0, GM, R_GFLAT, {"caps": 0})
		prism(_at(1.8), 0.32, 0.5, 3.55, 3.25, _ch(0.08), FU, R_GPLATE)
		_grip(FU)
		_marks(0.5, 1.1, -1.6)

	# --- Lofted shapes (the 2026-10-07 second batch): sculpted bodies and swept frames -------

	## An 8-point section (prism order: 0 lower right, round to 7 lower front-right) centred on c,
	## u across, v up; xb / xt the half-widths at the bottom / top (a trapezoid), hy the half-height,
	## ch the chamfer.
	func _ring(c: Vector3, u: Vector3, v: Vector3, xb: float, xt: float, hy: float, ch: float) -> Array:
		var k := minf(ch, minf(minf(xb, xt), hy) * 0.95)
		var xw := func(y: float) -> float: return lerpf(xb, xt, (y + hy) / (2.0 * hy))
		var pts: Array[Vector2] = [Vector2(xw.call(-hy + k), -hy + k), Vector2(xw.call(hy - k), hy - k), Vector2(xt - k, hy),
			Vector2(-xt + k, hy), Vector2(-xw.call(hy - k), hy - k), Vector2(-xw.call(-hy + k), -hy + k), Vector2(-xb + k, -hy),
			Vector2(xb - k, -hy)]
		var out := []
		for p in pts:
			out.append(c + u * p.x + v * p.y)
		return out

	## A section across the bore (z) at z, centre height y.
	func _zr(z: float, y: float, xb: float, xt: float, hy: float, ch: float, x := 0.0) -> Array:
		return _ring(Vector3(x, y, z), Vector3.RIGHT, Vector3.UP, xb, xt, hy, ch)

	## Skin a run of sections (from _ring): flat-shaded sides, the end sections capped (caps bit
	## 1 first, bit 2 last). faces: {side index: rect} overrides (0 outer side, 4 inner, 2 top).
	func _loft(rings: Array, col: Color, r: Rect2, caps := 3, faces := {}) -> void:
		var one := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for s in rings.size() - 1:
			var a: Array = rings[s]
			var b: Array = rings[s + 1]
			var ca := _mid(a)
			var cb := _mid(b)
			for i in 8:
				var j := (i + 1) % 8
				var p0: Vector3 = a[i]
				var p1: Vector3 = a[j]
				var p2: Vector3 = b[j]
				var p3: Vector3 = b[i]
				if p0.distance_to(p1) < 1e-4 and p3.distance_to(p2) < 1e-4:
					continue
				var n := (p1 - p0).cross(p3 - p0)
				if n.length_squared() < 1e-10:
					n = (p2 - p3).cross(p3 - p0)
				n = n.normalized()
				if n.dot((p0 + p1 + p2 + p3) * 0.25 - (ca + cb) * 0.5) < 0.0:
					n = -n
				var fr: Rect2 = faces.get(i, edge_r if i % 2 == 1 else r)
				quad([p0, p3, p2, p1], one, n, col, fr)
		for e in 2:
			if not caps & (1 << e):
				continue
			var ring: Array = rings[0] if e == 0 else rings[rings.size() - 1]
			var other: Array = rings[1] if e == 0 else rings[rings.size() - 2]
			var n := (_mid(ring) - _mid(other)).normalized()
			var fr: Rect2 = faces.get(8 + e, r)
			quad([ring[5], ring[0], ring[1], ring[4]], one, n, col, fr)
			if (ring[1] as Vector3).distance_to(ring[2]) > 1e-4:
				quad([ring[4], ring[1], ring[2], ring[3]], one, n, col, fr)
				quad([ring[6], ring[7], ring[0], ring[5]], one, n, col, fr)

	func _mid(ring: Array) -> Vector3:
		var c := Vector3.ZERO
		for p: Vector3 in ring:
			c += p
		return c / ring.size()

	## Sections along a path in the y-z plane (a swept frame member): u across (x), v the
	## path's normal; hx half-width, hy half-thickness.
	func _sweep(path: Array, hx: float, hy: float, ch: float, col: Color, r: Rect2, caps := 3, xo := 0.0) -> void:
		var rings := []
		for k in path.size():
			var p: Vector3 = path[k]
			var t: Vector3 = (path[mini(k + 1, path.size() - 1)] as Vector3) - (path[maxi(k - 1, 0)] as Vector3)
			var v := Vector3.RIGHT.cross(t.normalized())
			rings.append(_ring(Vector3(xo, p.y, p.z), Vector3.RIGHT, v, hx, hx, hy, ch))
		_loft(rings, col, r, caps)

	## A frame at o whose local -Z runs along dir (a magazine leaning any way), local x kept
	## along the bore (-Z) as far as it can be.
	func _along(o: Vector3, dir: Vector3) -> Transform3D:
		var z := -dir.normalized()
		var x := (Vector3.FORWARD - z * z.dot(Vector3.FORWARD)).normalized()
		return Transform3D(Basis(x, z.cross(x), z), o)

	## A thin dark panel line on a side (x = sx * x), from z0 to z1 at height y; or vertical with h.
	func _seam(x: float, y: float, z0: float, z1: float, h := 0.0) -> void:
		for sx: float in [-1.0, 1.0]:
			if h > 0.0:
				decal(Vector3(sx * x, y, z0), Vector3(0, 0, 0.025), Vector3(0, h, 0), Vector3.RIGHT * sx, SEAM, R_GFLAT)
			else:
				decal(Vector3(sx * x, y, (z0 + z1) * 0.5), Vector3(0, 0, (z1 - z0) * 0.5), Vector3(0, 0.025, 0), Vector3.RIGHT * sx, SEAM, R_GFLAT)

	## Type-28 bullpup: one smooth slab-sided body, its lower frame sweeping down and back under
	## the hand into a closed loop (the hand wraps the loop's rear bar; no separate pistol grip);
	## a box magazine standing straight up out of the top just behind the barrel housing; a short,
	## heavy round barrel; a square block of a butt. Dark blue-grey.
	func _type28() -> void:
		var c := 0.24  # big chamfers, kept in the light build too: the sculpted look is the design
		# The body behind the hand (the action, over the forearm) into the barrel housing.
		_loft([_zr(4.05, 1.97, 0.56, 0.5, 0.6, c), _zr(1.1, 1.97, 0.56, 0.5, 0.6, c),
			_zr(-0.2, 1.9, 0.56, 0.5, 0.62, c), _zr(-1.3, 1.82, 0.52, 0.48, 0.56, c)], SL, R_GPLATE, 0,
			{0: R_GPLATE, 4: R_GPLATE})
		_loft([_zr(-1.3, 1.82, 0.52, 0.48, 0.56, c), _zr(-4.0, 1.78, 0.5, 0.46, 0.52, c),
			_zr(-4.55, 1.76, 0.4, 0.36, 0.42, c)], SL, R_GPLATE, 2)
		# Square butt block, a touch proud of the body, and its pad.
		_loft([_zr(4.0, 1.9, 0.6, 0.6, 0.74, _ch(0.08)), _zr(4.75, 1.9, 0.6, 0.6, 0.74, _ch(0.08))], SD, R_GPLATE)
		prism(_at(1.9), 0.54, 0.68, 4.9, 4.75, 0.0, BK, R_GRIB, {"caps": 1})
		# The lower frame: a slab under the housing above the hand, its front sweeping down and
		# back into the bar under the fingers, and up the rear bar the hand holds (the grip).
		_loft([_zr(0.45, 1.06, 0.44, 0.48, 0.34, _ch(0.1)), _zr(-2.75, 1.06, 0.44, 0.48, 0.34, _ch(0.1))], SL, R_GPLATE)
		_sweep([Vector3(0, 1.0, -2.5), Vector3(0, 0.3, -2.45), Vector3(0, -0.5, -2.15), Vector3(0, -1.05, -1.55),
			Vector3(0, -1.3, -0.75), Vector3(0, -1.32, 0.05), Vector3(0, -1.22, 0.42)], 0.34, 0.2, _ch(0.08), SL, R_GPLATE, 0)
		var g0: Vector3 = POINTS[design]["grip"]
		var gt := _down(g0, -float(POINTS[design]["rake"]))
		prism(gt, 0.31, 0.42, 0.25, -2.2, _ch(0.08), SD, R_GRIB, {"caps": 0})  # the rear bar
		prism(_down(Vector3(0, 0.82, -1.3), -0.15), 0.09, 0.08, 0.0, -0.65, 0.0, BK, R_GFLAT, {"caps": 2})  # trigger
		# The magazine standing straight up out of the top, just behind the housing; its well.
		prism(_at(2.6), 0.4, 0.12, -0.15, -1.15, 0.0, SD, R_GFLAT, {"caps": 3})
		var mt := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 2.55, -0.65))  # local -z up
		prism(mt, 0.3, 0.38, 0.0, -1.55, _ch(0.05), MG, R_GRIB, {"caps": 2, "faces": {0: R_GPLATE, 4: R_GPLATE}})
		prism(mt, 0.34, 0.42, -1.55, -1.7, 0.0, SD, R_GFLAT)  # base plate
		# The short heavy barrel: a plain round tube (octagonal) out of a collar.
		prism(_at(1.76), 0.41, 0.41, -4.45, -4.8, 0.24, SD, R_GFLAT, {"caps": 2})
		prism(_at(1.76), 0.34, 0.34, -4.8, -6.85, 0.2, BK, R_GFLAT, {"caps": 0})
		prism(_at(1.76), 0.34, 0.34, -6.85, -6.95, 0.2, BK, R_GFLAT, _bore(0.24))
		prism(_at(1.76), 0.38, 0.38, -6.45, -6.65, 0.22, SD, R_GFLAT, {"caps": 3})  # crown ring
		# A small sight offset to the inner side on a bracket (the magazine blocks the centreline).
		prism(_at(2.55, -0.52), 0.1, 0.1, 1.7, 0.7, 0.0, SD, R_GFLAT, {"caps": 0})
		prism(_at(2.85, -0.6), 0.17, 0.2, 1.9, 0.5, _ch(0.05), SD, R_GPLATE)
		prism(_at(2.85, -0.6), 0.12, 0.13, 0.5, 0.44, 0.0, Color.WHITE, R_LENS, {"faces": {9: R_LENS}, "caps": 2})
		# A low rail along the top behind the magazine, a charging knob on the inner side.
		prism(_at(2.6), 0.17, 0.06, 3.3, 0.1, 0.0, SD, R_GRIB, {"caps": 3})
		prism(_at(2.1, -0.6), 0.1, 0.12, 2.5, 2.1, 0.0, SD, R_GFLAT, {"caps": 3})
		# Ejection port behind the hand, a low sight blade up front, a cyan sensor eye.
		_port(Vector3(0.57, 2.05, 1.35), 0.5, 0.16)
		prism(_at(2.4), 0.07, 0.12, -3.6, -3.9, 0.0, SD, R_GFLAT, {"caps": 2})
		prism(_at(1.55, -0.38), 0.12, 0.1, -4.4, -4.56, 0.0, Color.WHITE, R_LENS, {"faces": {9: R_LENS}, "caps": 2})
		# Panel lines: the body/housing split, a long seam, the stock joint; stencils and marks.
		_seam(0.505, 1.6, -1.3, -1.3, 0.3)
		_seam(0.53, 1.62, 1.2, 3.6)
		_seam(0.505, 1.97, -3.9, -1.5)
		if hi:
			_seam(0.53, 2.0, 3.0, 3.0, 0.36)
			_seam(0.52, 1.95, -0.9, -0.9, 0.36)
		_marks(0.58, 2.15, 2.6)
		for sx: float in [-1.0, 1.0]:
			decal(Vector3(sx * 0.515, 1.72, -2.6), Vector3(0, 0, 0.6), Vector3(0, 0.06, 0), Vector3.RIGHT * sx, NV, R_GFLAT)

	## Type-30 bullpup: an angular near-black body, a long squared-off stock, a curved box
	## magazine behind the pistol grip (canted out to the inner side, clear of the forearm), a
	## tall faceted optic housing with a red window and strips, a handguard with round vents and
	## a stepped muzzle.
	func _type30() -> void:
		# Body (the action, over the forearm) and the long squared-off stock.
		_loft([_zr(3.5, 1.97, 0.5, 0.46, 0.57, _ch(0.07)), _zr(-0.6, 1.97, 0.5, 0.46, 0.57, _ch(0.07)),
			_zr(-1.9, 1.88, 0.48, 0.44, 0.5, _ch(0.07))], NB, R_GPLATE, 2)
		prism(_at(1.1), 0.46, 0.3, 0.55, -1.95, _ch(0.05), NB2, R_GPLATE)  # trigger housing over the hand
		prism(_at(1.92), 0.44, 0.55, 5.1, 3.5, 0.0, NB2, R_GPLATE, {"tile": 0.9, "caps": 0})
		prism(_at(2.62), 0.3, 0.14, 5.0, 3.2, 0.0, NB, R_GFLAT, {"caps": 3})  # cheek riser
		prism(_at(1.92), 0.47, 0.6, 5.3, 5.1, 0.0, BK, R_GRIB, {"faces": {8: R_GFLAT}})  # square butt
		prism(_at(1.92), 0.5, 0.6, 3.6, 3.4, 0.0, NB, R_GFLAT)  # the joint collar
		_port(Vector3(0.5, 2.02, 1.5), 0.5, 0.15)
		# The magazine behind the grip: its well under the inner side of the body, then a curved
		# box canted out and down past the forearm's inner side.
		prism(_at(1.48, -0.42), 0.26, 0.12, 2.6, 1.45, 0.0, NB2, R_GFLAT)
		var m1 := _along(Vector3(-0.4, 1.7, 2.05), Vector3(-0.96, -0.28, 0.0))
		var mo := {"faces": {0: R_GRIB, 4: R_GRIB}, "caps": 0}
		prism(m1, 0.34, 0.21, 0.0, -1.15, _ch(0.04), MB, R_GPLATE, mo)
		var m2 := _along(m1 * Vector3(0, 0, -1.1), Vector3(-0.3, -0.95, -0.15))
		prism(m2, 0.34, 0.21, 0.1, -1.0, _ch(0.04), MB, R_GPLATE, mo)
		var m3 := _along(m2 * Vector3(0, 0, -0.95), Vector3(-0.12, -0.9, -0.36))  # the curve forward
		prism(m3, 0.34, 0.21, 0.1, -0.85, _ch(0.04), MB, R_GPLATE, mo)
		prism(m3, 0.38, 0.25, -0.85, -0.98, 0.0, NB, R_GFLAT)  # base plate
		for sx: float in [-1.0, 1.0]:  # a red witness stripe down each face
			decal(m2 * Vector3(0, sx * 0.215, -0.5), m2.basis * Vector3(0.12, 0, 0), m2.basis * Vector3(0, 0, 0.32),
				m2.basis * Vector3(0, sx, 0), Color.WHITE, R_GRED)
		# Handguard with rows of round vents, a bottom rail, the barrel and a stepped muzzle.
		prism(_at(1.78), 0.44, 0.46, -1.9, -5.3, _ch(0.08), NB2, R_GPLATE, {"faces": {0: R_GHOLES, 4: R_GHOLES}})
		prism(_at(1.27), 0.2, 0.06, -2.1, -5.1, 0.0, NB, R_GRIB, {"caps": 2})
		prism(_at(1.78), 0.34, 0.34, -5.3, -5.45, 0.1, NB, R_GFLAT, {"caps": 2})
		prism(_at(1.78), 0.22, 0.22, -5.45, -7.15, 0.13, BK, R_GFLAT, {"caps": 0})
		prism(_at(1.78), 0.34, 0.34, -7.15, -7.65, 0.2, NB2, R_GPLATE, {"caps": 3})
		prism(_at(1.78), 0.27, 0.27, -7.65, -8.0, 0.16, NB, R_GFLAT, {"caps": 0})
		prism(_at(1.78), 0.2, 0.2, -8.0, -8.2, 0.12, BK, R_GFLAT, _bore(0.18))
		# The tall angular optic housing on a base: faceted front, a red window and side strips.
		prism(_at(2.62), 0.24, 0.1, -0.2, -1.9, 0.0, NB2, R_GFLAT, {"caps": 2})
		_loft([_zr(-0.15, 3.12, 0.4, 0.26, 0.5, _ch(0.1)), _zr(-1.45, 3.12, 0.4, 0.26, 0.5, _ch(0.1)),
			_zr(-2.0, 2.98, 0.36, 0.2, 0.36, _ch(0.06))], NB, R_GPLATE, 3, {8: R_GFLAT})
		decal(Vector3(0, 2.98, -2.006), Vector3(0.25, 0, 0), Vector3(0, 0.2, 0), Vector3.FORWARD, Color.WHITE, R_GRED)
		for sx: float in [-1.0, 1.0]:
			var n := Vector3(sx, 0.14, 0).normalized()
			decal(Vector3(sx * 0.338, 3.1, -0.8), Vector3(0, 0, 0.55), Vector3(0, 0.05, 0), n, Color.WHITE, R_GRED)
		if hi:
			decal(Vector3(0, 3.12, -0.145), Vector3(0.22, 0, 0), Vector3(0, 0.22, 0), Vector3.BACK, Color.WHITE, R_BORE)
			prism(_at(3.68), 0.14, 0.06, -0.4, -1.3, 0.0, NB2, R_GFLAT)  # top cap
		_grip(NB2)
		_seam(0.505, 1.75, 0.3, 3.0)
		_seam(0.505, 2.2, -0.4, -0.4, 0.3)
		_marks(0.5, 1.1, -1.5)
		for sx: float in [-1.0, 1.0]:
			decal(Vector3(sx * 0.445, 1.7, 4.6), Vector3(0, 0, 0.35), Vector3(0, 0.05, 0), Vector3.RIGHT * sx, Color.WHITE, R_GRED)


# Candidate colours (vertex tints over the neutral swatches).
const GM := Color(0.44, 0.45, 0.48)  # gunmetal receivers
const FU := Color(0.23, 0.24, 0.27)  # dark furniture: grips, stocks, handguards
const BK := Color(0.14, 0.14, 0.15)  # barrels, pads
const NV := Color(0.28, 0.33, 0.5)  # the TSF's navy, as accents
const OD := Color(0.47, 0.47, 0.33)  # olive magazines, drums and belt cans: they read apart
const BR := Color(0.85, 0.66, 0.28)  # brass
# Neutral atlas swatches (rows 64+), tinted by vertex colour.
const R_GPLATE := Rect2(0, 64, 32, 32)
const R_GFLAT := Rect2(32, 64, 8, 8)
const R_GEDGE := Rect2(40, 64, 8, 8)
const R_GVENT := Rect2(32, 80, 32, 16)
const R_GRIB := Rect2(64, 64, 32, 16)
const R_GDRUM := Rect2(96, 64, 32, 32)
const R_GHOLES := Rect2(0, 96, 64, 16)  # a plate with a row of four round vents
const R_GRED := Rect2(64, 96, 8, 8)  # glowing red (the Type-30's optic window and strips)
# The second batch's colours.
const SL := Color(0.37, 0.42, 0.51)  # Type-28 dark blue-grey
const SD := Color(0.25, 0.28, 0.35)  # its darker trim
const MG := Color(0.46, 0.49, 0.55)  # its magazine, a lighter slate
const NB := Color(0.17, 0.17, 0.19)  # Type-30 near-black
const NB2 := Color(0.24, 0.24, 0.26)  # its furniture
const MB := Color(0.42, 0.42, 0.44)  # its magazine
const SEAM := Color(0.05, 0.05, 0.06)  # panel lines

## The TSF's right hand round a candidate's grip, in the grip's frame (y up the grip, -z ahead):
## [centre, size, kind]. A palm slab on the outer side and heel behind, three fingers wrapping
## the front with their tips on the inner side, the index along the guard onto the trigger, the
## thumb over the inner side, an armour guard on the knuckles. Rifle units (x0.62 on the mech).
const HAND := [
	[Vector3(0.5, -0.88, 0.02), Vector3(0.4, 1.62, 1.3), "palm"],
	[Vector3(0.08, -0.95, 0.6), Vector3(0.84, 1.45, 0.36), "palm"],
	[Vector3(0.06, -0.72, -0.6), Vector3(0.96, 0.33, 0.36), "finger"],
	[Vector3(0.06, -1.08, -0.6), Vector3(0.96, 0.33, 0.36), "finger"],
	[Vector3(0.06, -1.44, -0.58), Vector3(0.92, 0.31, 0.34), "finger"],
	[Vector3(-0.43, -0.72, -0.28), Vector3(0.26, 0.31, 0.5), "finger"],
	[Vector3(-0.43, -1.08, -0.28), Vector3(0.26, 0.31, 0.5), "finger"],
	[Vector3(-0.42, -1.44, -0.3), Vector3(0.24, 0.29, 0.46), "finger"],
	[Vector3(0.38, -0.36, -0.84), Vector3(0.26, 0.27, 0.84), "finger"],
	[Vector3(0.12, -0.42, -1.2), Vector3(0.52, 0.22, 0.22), "finger"],
	[Vector3(-0.42, -0.28, -0.1), Vector3(0.28, 0.32, 0.9), "finger"],
	[Vector3(0.74, -0.8, -0.1), Vector3(0.12, 1.05, 0.8), "armour"],
]


## The hand's boxes for a type, in the rifle mesh's frame: [Transform3D (rotation, centre), size,
## kind "palm" / "finger" / "armour"]. left: the left hand (mirrored). Empty for old types.
static func hand_boxes(type: String, left := false) -> Array:
	if not has_hand(type):
		return []
	var g0: Vector3 = info(type, "grip")
	var gb := Basis(Vector3.RIGHT, -float(info(type, "rake", 0.0)))
	var out := []
	for h: Array in HAND:
		var c: Vector3 = g0 + gb * (h[0] as Vector3)
		if left:
			c.x = -c.x  # a turn about x commutes with the mirror: same rotation, mirrored centre
		out.append([Transform3D(gb, c), h[1], h[2]])
	return out


## The hand as one vertex-coloured mesh (the first-person arms).
static func hand_mesh(type: String, left: bool, palm: Color, armour: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in hand_boxes(type, left):
		var col: Color = armour if b[2] == "armour" else (palm.lightened(0.1) if b[2] == "finger" else palm)
		_box_n(st, b[0], b[1], col)
	return st.commit()


## A box with flat normals (front faces clockwise, as Godot wants).
static func _box_n(st: SurfaceTool, xf: Transform3D, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	for ax in 3:
		var a1 := (ax + 1) % 3
		var a2 := (ax + 2) % 3
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			u[a1] = h[a1]
			var v := Vector3.ZERO
			v[a2] = h[a2] * sg  # u x v along n: the corners run anticlockwise seen from outside
			var o := n * h[ax]
			var q := [o - u - v, o + u - v, o + u + v, o - u + v]
			var nw := (xf.basis * n).normalized()
			st.set_normal(nw)
			st.set_color(col)
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.add_vertex(xf * (q[k] as Vector3))


## The Type-18A atlas: [albedo (full colour), emission (black but the lens and glow strips)].
static func _t18_atlas() -> Array[Image]:
	var img := Image.create(int(AT), int(AT), false, Image.FORMAT_RGBA8)
	img.fill(NAVY)
	var em := Image.create(int(AT), int(AT), false, Image.FORMAT_RGBA8)
	em.fill(Color.BLACK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1918
	var px := func(x: int, y: int, k: float) -> void: img.set_pixel(x, y, Color(NAVY.r * k, NAVY.g * k, NAVY.b * k))
	var white := func(x: int, y: int, w: int, h: int) -> void:
		for yy in h:
			for xx in w:
				img.set_pixel(x + xx, y + yy, Color(0.88, 0.89, 0.86))
	# A bordered plate (seam, bevel highlight top-left, shadow bottom-right, faint wear).
	var plate := func(r: Rect2, bolts: bool) -> void:
		var x0 := int(r.position.x)
		var y0 := int(r.position.y)
		var w := int(r.size.x)
		var h := int(r.size.y)
		for y in h:
			for x in w:
				var k := 1.0 + rng.randf_range(-0.035, 0.035)
				if y > h - 4 and rng.randf() < 0.3:
					k -= 0.07  # grime settles low
				if x == 0 or y == 0 or x == w - 1 or y == h - 1:
					k = 0.42
				elif x == 1 or y == 1:
					k = 1.38
				elif x == w - 2 or y == h - 2:
					k = 0.72
				px.call(x0 + x, y0 + y, k)
		if bolts:
			for b: Vector2i in [Vector2i(3, 3), Vector2i(w - 4, 3), Vector2i(3, h - 4), Vector2i(w - 4, h - 4)]:
				px.call(x0 + b.x, y0 + b.y, 1.7)
				px.call(x0 + b.x + 1, y0 + b.y + 1, 0.45)
	var fill := func(r: Rect2i, k: float) -> void:
		for y in r.size.y:
			for x in r.size.x:
				px.call(r.position.x + x, r.position.y + y, k)
	# A sunk slot: dark, shadowed upper edge, lit lower lip.
	var slot := func(r: Rect2i) -> void:
		for y in r.size.y:
			for x in r.size.x:
				var k := 0.16
				if y == 0:
					k = 0.08
				elif y == r.size.y - 1:
					k = 0.55
				px.call(r.position.x + x, r.position.y + y, k)

	plate.call(R_PLATE, true)
	# Flat, edge and dark swatches (a little noise), white, red and the glowing cyan.
	for y in 8:
		for x in 8:
			px.call(32 + x, y, 1.0 + rng.randf_range(-0.03, 0.03))
			px.call(40 + x, y, 1.45 + rng.randf_range(-0.04, 0.04))
			px.call(48 + x, y, 0.3)
	white.call(56, 0, 4, 4)
	for y in 4:
		for x in 4:
			img.set_pixel(60 + x, y, Color(0.78, 0.13, 0.1))
			img.set_pixel(56 + x, 4 + y, LENS)
			em.set_pixel(56 + x, 4 + y, LENS * 0.8)
	# Lens: dark bezel, cyan glass with a bright glint (glows).
	for y in 16:
		for x in 16:
			var c := Color(NAVY.r * 0.25, NAVY.g * 0.25, NAVY.b * 0.25)
			if x >= 2 and x <= 13 and y >= 3 and y <= 12:
				var g := 0.75 + 0.25 * (1.0 - float(y - 3) / 9.0)
				c = Color(LENS.r * g, LENS.g * g, LENS.b * g)
				if (x == 4 or x == 5) and y == 5:
					c = Color(0.95, 1.0, 1.0)
				em.set_pixel(64 + x, y, c * 0.85)
			elif x == 1 or x == 14 or y == 2 or y == 13:
				c = Color(NAVY.r * 0.6, NAVY.g * 0.6, NAVY.b * 0.6)
			img.set_pixel(64 + x, y, c)
	# Bore (a dark square sunk in a plate; also the sensor's rear display) and barcode ticks.
	plate.call(R_BORE, false)
	slot.call(Rect2i(84, 4, 8, 8))
	for x in 16:
		for y in 3:
			img.set_pixel(96 + x, y, Color(0.88, 0.89, 0.86) if x % 3 != 2 else NAVY)
	# Lower receiver: dark slots in a row.
	plate.call(R_LOWER, false)
	for k in 4:
		slot.call(Rect2i(100 + k * 6, 11, 4, 3))
	# Receiver side: stepped panels, a long groove, a slot, bolts, stencils.
	plate.call(R_RECV, false)
	for x in range(2, 62):
		px.call(x, 32 + 6, 0.45)
		px.call(x, 32 + 7, 1.25)
	for y in range(1, 6):
		px.call(22, 32 + y, 0.45)
		px.call(23, 32 + y, 1.25)
	for y in range(8, 15):
		px.call(46, 32 + y, 0.45)
		px.call(47, 32 + y, 1.25)
	fill.call(Rect2i(2, 34, 20, 4), 1.12)
	slot.call(Rect2i(26, 41, 18, 2))
	slot.call(Rect2i(5, 41, 5, 3))
	for b: Vector2i in [Vector2i(25, 35), Vector2i(44, 35), Vector2i(58, 42)]:
		px.call(b.x, b.y, 1.7)
		px.call(b.x + 1, b.y + 1, 0.45)
	for k in 5:
		white.call(50 + k * 2, 44, 1, 2)
	white.call(3, 35, 3, 1)
	# Magazine side: two sunk vertical panels, a lighter base band, a stencil tick.
	plate.call(R_MAG, true)
	for pnl: Vector2i in [Vector2i(7, 13), Vector2i(18, 24)]:
		for y in range(5, 25):
			for x in range(pnl.x, pnl.y + 1):
				var k := 0.55
				if x == pnl.x:
					k = 0.35
				elif x == pnl.y:
					k = 1.2
				px.call(64 + x, 16 + y, k)
	fill.call(Rect2i(66, 16 + 27, 28, 3), 1.15)
	white.call(64 + 24, 16 + 28, 4, 1)
	# Shroud side: plate with a lower seam and stencils; the far version paints the slots in.
	for v in 2:
		var r := R_SHROUD if v == 0 else R_VENTS
		plate.call(r, true)
		var x0 := int(r.position.x)
		var y0 := int(r.position.y)
		for x in range(2, 62):
			px.call(x0 + x, y0 + 12, 0.5)
		white.call(x0 + 58, y0 + 8, 3, 1)
		img.set_pixel(x0 + 59, y0 + 10, Color(0.78, 0.13, 0.1))
		if v == 1:
			for vu: Array in VENT_U:
				for vv: Array in VENT_V:
					var ax := int(round(vu[0] / SHROUD_W * 64.0))
					var bx := int(round(vu[1] / SHROUD_W * 64.0))
					var ay := int(round((1.0 - vv[1] / SHROUD_H) * 16.0))
					var by := int(round((1.0 - vv[0] / SHROUD_H) * 16.0))
					slot.call(Rect2i(x0 + ax, y0 + ay, bx - ax, maxi(by - ay, 2)))
	# Brake side: plate; the far version with its two square ports painted in.
	plate.call(R_BRAKE, true)
	plate.call(R_PORTS, true)
	for pu: Array in PORT_U:
		var ax := int(round(pu[0] / BRAKE_W * 32.0))
		var bx := int(round(pu[1] / BRAKE_W * 32.0))
		var ay := int(round((1.0 - PORT_V[1] / BRAKE_H) * 16.0))
		var by := int(round((1.0 - PORT_V[0] / BRAKE_H) * 16.0))
		slot.call(Rect2i(96 + ax, 32 + ay, bx - ax, by - ay))
	# Neutral swatches for the candidates (tinted per vertex): plate, flat, edge, vents, ribs, drum face.
	var gp := func(x: int, y: int, k: float) -> void: img.set_pixel(x, y, Color(k, k, k))
	var gplate := func(r: Rect2i, bolts: bool) -> void:
		for y in r.size.y:
			for x in r.size.x:
				var k := 0.86 + rng.randf_range(-0.03, 0.03)
				if x == 0 or y == 0 or x == r.size.x - 1 or y == r.size.y - 1:
					k = 0.42
				elif x == 1 or y == 1:
					k = 1.0
				elif x == r.size.x - 2 or y == r.size.y - 2:
					k = 0.64
				gp.call(r.position.x + x, r.position.y + y, k)
		if bolts:
			for b: Vector2i in [Vector2i(3, 3), Vector2i(r.size.x - 4, 3), Vector2i(3, r.size.y - 4), Vector2i(r.size.x - 4, r.size.y - 4)]:
				gp.call(r.position.x + b.x, r.position.y + b.y, 1.0)
				gp.call(r.position.x + b.x + 1, r.position.y + b.y + 1, 0.4)
	gplate.call(Rect2i(0, 64, 32, 32), true)
	for x in range(2, 30):  # a panel line across the plate
		gp.call(x, 64 + 20, 0.55)
		gp.call(x, 64 + 21, 0.95)
	for y in 8:
		for x in 8:
			gp.call(32 + x, 64 + y, 0.88 + rng.randf_range(-0.02, 0.02))
			gp.call(40 + x, 64 + y, 1.0)
	gplate.call(Rect2i(32, 80, 32, 16), false)
	for k in 4:
		for y in range(5, 11):
			for x in range(3 + k * 7, 8 + k * 7):
				gp.call(32 + x, 80 + y, 0.12 if y > 5 else 0.06)
	for y in 16:
		for x in 32:
			gp.call(64 + x, 64 + y, 0.92 if x % 4 < 2 else 0.66)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length()
			var k := 0.84 + rng.randf_range(-0.02, 0.02)
			if d > 15.0:
				k = 0.4
			elif d > 13.0:
				k = 1.0
			elif d > 12.0 or (d > 8.5 and d < 9.5):
				k = 0.55
			elif d < 1.5:
				k = 1.0
			elif d < 4.0:
				k = 0.66
			gp.call(96 + x, 64 + y, k)
	# A plate with four round vents (dark holes, a shadowed top edge and a lit lower lip).
	gplate.call(Rect2i(0, 96, 64, 16), false)
	for k in 4:
		for y in 16:
			for x in 16:
				var d := Vector2(x - 7.5, y - 7.5).length()
				if d < 5.2:
					gp.call(k * 16 + x, 96 + y, 0.07 if y < 6 else 0.12)
				elif d < 6.4:
					gp.call(k * 16 + x, 96 + y, 0.45 if y < 8 else 1.0)
	# Glowing red: the window and strips.
	for y in 8:
		for x in 8:
			var red := Color(1.0, 0.16, 0.1) if x > 0 and y > 0 and x < 7 and y < 7 else Color(0.5, 0.06, 0.05)
			img.set_pixel(64 + x, 96 + y, red)
			em.set_pixel(64 + x, 96 + y, red * 0.7)
	return [img, em]


# --- Type-18A (current, 2026-10-10): the gun with the TSF's hand round its grip, one mesh ------
# The sheet's 36 mm assault cannon redrawn round the hand (palm at the origin, the bore at y 1.6,
# the barrel along -Z): a slab receiver with the sensor block on top, a rear block that rides on
# top of the forearm (nothing behind the hand comes below y 1.45: the forearm runs there), a big
# forward-canted box magazine ahead of the grip, a square vented shroud over a handguard rail and
# a chunky foregrip block, a short heavy barrel and a three-baffle muzzle brake. The hand (palm,
# fingers wrapped round the raked grip, the index along the guard, the knuckle guard) is in the
# same mesh in the machine's own paint, so a held gun is ONE draw on the shared gun-metal
# material (shaders/gun_metal.gdshader, MechModel.pintle_material) like the shoulder cannons.
# Small parts carry levels for the mesh LOD: 1 drops first (vent slots, port, tabs), 2 further
# out (ribs, rails, rods, the hood): past mid range it is the silhouette and the hand.

## The hand's default paint (first-person view, previews): frame navy, off-white armour, red accent.
const HELD_COLS := {"hand": Color(0.2, 0.22, 0.27), "armour": Color(0.84, 0.83, 0.78), "accent": Color(0.72, 0.12, 0.1)}
const T18_LOD_KEYS := [0.3, 0.9]  # x k: Godot's LOD keys (edge length) for levels 1 and 2
static var _held := {}  # "type|k|left|colours|mag" -> ArrayMesh


## A baked-hand type's mesh at scale k (metres per rifle unit: MechModel.RIFLE_MESH_SCALE on
## the machine, 1 in the first-person view), right or left hand (the mirror: port outboard),
## the hand in cols {hand, armour, accent}; mag false: without its magazine (mid-reload).
static func held_mesh(type: String, k: float, left: bool, cols: Dictionary, mag := true) -> ArrayMesh:
	var key := "%s|%s|%s|%s|%s|%s|%s" % [type, k, left, cols["hand"], cols["armour"], cols["accent"], mag]
	if not _held.has(key):
		var sd := -1.0 if left else 1.0
		var design := "t18x" if type == "type18" else type
		if design in T18Designs.DESIGNS:
			var mz: float = T18Designs.POINTS[design]["muzzle"].z
			_held[key] = MechModel._pmesh(T18Designs.parts(design, sd, cols, mag), k,
				Vector2(mz + 2.6, mz), PackedFloat32Array(T18_LOD_KEYS))
		else:
			_held[key] = MechModel._pmesh(_t18b_parts(sd, cols, mag), k,
				Vector2(-6.75, T18_MUZZLE.z), PackedFloat32Array(T18_LOD_KEYS))
	return _held[key]


## The Type-18A Mk.II's parts (MechModel._pmesh's format: ["b", size, pos, rot_deg, colour,
## sides, finish, level] boxes, ["c", Vector2(radius, length), ...] cylinders), rifle units.
## side -1: the left hand's mirror image (rotations here are only about x, so mirroring x is enough).
static func _t18b_parts(side: float, cols: Dictionary, mag: bool) -> Array:
	var body := Color(0.2, 0.22, 0.3)  # the sheet's navy
	var plate := Color(0.25, 0.27, 0.36)  # lighter navy: cover, proud panels
	var furn := Color(0.13, 0.14, 0.18)  # dark furniture: grips, rails, collars
	var mcol := Color(0.17, 0.19, 0.25)  # the magazine
	var steel := Color(0.34, 0.35, 0.38)  # machined: the brake, rings
	var tube := Color(0.15, 0.16, 0.19)  # the barrel
	var hole := Color(0.03, 0.03, 0.035)
	var glass := Color(0.05, 0.08, 0.1)
	var hand: Color = cols["hand"]
	var arm: Color = cols["armour"]
	var acc: Color = cols["accent"]
	var X := Vector3.ZERO
	var ZZ := Vector3(90, 0, 0)  # a cylinder along z
	var RK := Vector3(-rad_to_deg(float(POINTS["type18mk2"]["rake"])), 0, 0)  # the grip's lean back
	var MT := Vector3(8, 0, 0)  # the magazine's forward cant
	var P := []
	var b := func(sz: Vector3, at: Vector3, col: Color, fin := MechModel.GF_BODY, lvl := 0, rot := Vector3.ZERO) -> void:
		P.append(["b", sz, Vector3(at.x * side, at.y, at.z), rot, col, 0, fin, lvl])
	var c := func(r: float, l: float, at: Vector3, col: Color, sides := 12, fin := MechModel.GF_RING, lvl := 0) -> void:
		P.append(["c", Vector2(r, l), Vector3(at.x * side, at.y, at.z), ZZ, col, sides, fin, lvl])
	# Receiver: the slab, the trigger housing under it, the top cover, the front step.
	b.call(Vector3(1.3, 1.5, 3.9), Vector3(0, 1.7, -1.25), body)  # (GF_RECEIVER would stencil the cannon's calibre on it)
	b.call(Vector3(1.1, 0.22, 3.2), Vector3(0, 0.88, -1.3), furn)
	b.call(Vector3(1.1, 0.26, 2.6), Vector3(0, 2.58, -1.0), plate)
	b.call(Vector3(1.42, 1.3, 0.36), Vector3(0, 1.66, -3.15), furn, MechModel.GF_RING)
	for sx: float in [-1.0, 1.0]:  # proud armour panels on the flanks, ahead of the port
		b.call(Vector3(0.08, 0.6, 1.4), Vector3(sx * 0.68, 1.45, -2.25), plate, MechModel.GF_BODY, 2)
	b.call(Vector3(0.04, 0.22, 0.7), Vector3(0.66, 1.88, -0.85), hole, MechModel.GF_PLAIN, 1)  # ejection port (outer side)
	b.call(Vector3(0.1, 0.08, 0.9), Vector3(0.69, 2.04, -0.85), furn, MechModel.GF_RING, 1)  # its deflector lip
	b.call(Vector3(0.24, 0.18, 0.4), Vector3(-0.76, 2.0, -0.25), steel, MechModel.GF_RING, 1)  # charging handle (inner side)
	# The rear block over the forearm, its cheek riser and the butt pad.
	b.call(Vector3(1.0, 1.0, 1.9), Vector3(0, 1.97, 1.65), body)
	b.call(Vector3(0.7, 0.22, 1.3), Vector3(0, 2.58, 1.7), furn, MechModel.GF_BODY, 2)
	b.call(Vector3(1.12, 1.16, 0.3), Vector3(0, 1.97, 2.75), Color(0.08, 0.08, 0.09), MechModel.GF_PLAIN)
	# The pistol grip (raked back: the fingers wrap it), the guard and the trigger.
	var g0: Vector3 = POINTS["type18mk2"]["grip"]
	var gb := Basis(Vector3.RIGHT, -float(POINTS["type18mk2"]["rake"]))
	b.call(Vector3(0.56, 2.0, 0.8), g0 + gb * Vector3(0, -1.0, 0), furn, MechModel.GF_BODY, 0, RK)
	b.call(Vector3(0.16, 0.1, 1.0), Vector3(0, -0.08, -0.95), furn, MechModel.GF_RING)
	b.call(Vector3(0.16, 0.92, 0.1), Vector3(0, 0.37, -1.42), furn, MechModel.GF_RING)
	# The magazine: its well (always), the canted box with ribs, a base plate and an accent band.
	b.call(Vector3(1.08, 0.4, 1.3), Vector3(0, 0.62, -2.15), furn)
	if mag:
		var mb := Basis(Vector3.RIGHT, deg_to_rad(MT.x))
		var mc: Vector3 = POINTS["type18mk2"]["mag"]
		b.call(Vector3(0.95, 1.8, 1.0), mc, mcol, MechModel.GF_BODY, 0, MT)
		for sx: float in [-1.0, 1.0]:
			for z: float in [0.22, -0.22]:
				b.call(Vector3(0.06, 1.4, 0.14), mc + mb * Vector3(sx * 0.5, 0.05, z), plate, MechModel.GF_RING, 2, MT)
		b.call(Vector3(1.0, 0.16, 1.05), mc + mb * Vector3(0, -0.8, 0), acc, MechModel.GF_PAINT, 0, MT)
		b.call(Vector3(1.08, 0.18, 1.12), mc + mb * Vector3(0, -0.97, 0), furn, MechModel.GF_BODY, 0, MT)
	# The shroud: square, two rows of vent slots each side, a ribbed top rail, the front collar.
	b.call(Vector3(1.3, 1.25, 3.3), Vector3(0, 1.65, -4.95), body)
	for sx: float in [-1.0, 1.0]:
		for y: float in [1.88, 1.45]:
			for z: float in [-3.75, -4.45, -5.15, -5.85]:
				b.call(Vector3(0.04, 0.15, 0.5), Vector3(sx * 0.65, y, z), hole, MechModel.GF_PLAIN, 1)
	b.call(Vector3(0.46, 0.1, 3.0), Vector3(0, 2.32, -4.95), furn, MechModel.GF_BODY, 2)
	for j in 6:
		b.call(Vector3(0.52, 0.07, 0.12), Vector3(0, 2.4, -3.7 - j * 0.5), furn, MechModel.GF_RING, 1)
	b.call(Vector3(1.06, 1.02, 0.28), Vector3(0, 1.62, -6.73), furn, MechModel.GF_RING)
	# The handguard rail under it and the chunky foregrip block.
	b.call(Vector3(0.75, 0.2, 2.8), Vector3(0, 0.93, -4.9), furn)
	b.call(Vector3(0.55, 1.0, 0.6), Vector3(0, 0.42, -5.55), furn, MechModel.GF_BODY, 0, Vector3(-10, 0, 0))
	# The barrel: a short heavy tube, a gas ring, the rod under it and its clamp.
	c.call(0.32, 1.2, Vector3(0, 1.6, -7.45), tube, 10, MechModel.GF_TUBE)
	c.call(0.42, 0.24, Vector3(0, 1.6, -7.0), steel, 10)
	c.call(0.35, 0.12, Vector3(0, 1.6, -7.85), acc, 10, MechModel.GF_PAINT)  # painted band behind the brake
	c.call(0.12, 1.3, Vector3(0, 0.95, -7.25), furn, 6, MechModel.GF_RING, 2)
	b.call(Vector3(0.28, 0.8, 0.18), Vector3(0, 1.28, -7.6), furn, MechModel.GF_BODY, 2)
	# The muzzle brake: a core, three baffle plates with the ports between, straps, the end plate.
	c.call(0.36, 1.2, Vector3(0, 1.6, -8.55), steel, 10, MechModel.GF_BRAKE)
	for z: float in [-8.1, -8.5, -8.9]:
		b.call(Vector3(1.3, 1.1, 0.16), Vector3(0, 1.6, z), steel, MechModel.GF_BRAKE)
	for y: float in [1.04, 2.16]:
		b.call(Vector3(0.62, 0.12, 1.15), Vector3(0, y, -8.6), steel, MechModel.GF_BRAKE, 2)
	b.call(Vector3(1.2, 1.04, 0.16), Vector3(0, 1.6, -9.22), steel, MechModel.GF_BRAKE)
	c.call(0.2, 0.05, Vector3(0, 1.6, -9.31), hole, 8, MechModel.GF_BORE)
	# The sensor block on its riser: housing, sun hood, the glass, a rear display, accent tabs.
	b.call(Vector3(0.36, 0.16, 1.0), Vector3(0, 2.79, -1.2), furn)
	b.call(Vector3(0.75, 0.6, 1.35), Vector3(0, 3.17, -1.25), body)
	b.call(Vector3(0.84, 0.08, 0.35), Vector3(0, 3.51, -1.95), furn, MechModel.GF_BODY, 2)
	b.call(Vector3(0.54, 0.36, 0.04), Vector3(0, 3.17, -1.94), glass, MechModel.GF_LENS)
	b.call(Vector3(0.48, 0.3, 0.04), Vector3(0, 3.17, -0.56), glass, MechModel.GF_LENS, 1)
	for sx: float in [-1.0, 1.0]:
		b.call(Vector3(0.04, 0.12, 0.5), Vector3(sx * 0.39, 3.3, -1.0), acc, MechModel.GF_PAINT, 1)
	# The hand round the grip (WeaponMeshes.HAND, in the grip's frame): the palm and fingers in
	# the frame colour, the knuckle guard in armour; the inner fingertips only close up.
	for k in HAND.size():
		var h: Array = HAND[k]
		var col: Color = arm if h[2] == "armour" else (hand.lightened(0.08) if h[2] == "finger" else hand)
		var lvl := 2 if k >= 5 and k <= 7 else 0
		b.call(h[1], g0 + gb * (h[0] as Vector3), col, MechModel.GF_PAINT, lvl, RK)
	return P
