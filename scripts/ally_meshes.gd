extends RefCounted
## Low-poly meshes for the allied ground forces (scripts/allies.gd): late-1990s army vehicles in
## the game's PS1 style, and the little crew figures (1.7 m) that sell the scale next to an 18 m
## TSF. Our own generic designs (no copies of real vehicles beyond the usual type conventions).
## Flat-shaded faces with vertex colours; olive drab with dark-brown camouflage patches picked
## per face from a position hash. Local space: -Z forward, +Y up, X right, origin on the ground
## under the vehicle's centre.
##
## build(kind) returns {"hull": ArrayMesh, "turret": ArrayMesh or null, "gun": ArrayMesh or null,
##   "hull_far" / "turret_far" / "gun_far": their far LODs (or null: draw the near one),
##   "turret_at": pivot in hull space, "gun_at": pivot in turret space, "muzzle": the gun's muzzle
##   in gun space, "mg_at": the MG's muzzle in turret space (some)}.
## v2 (2026-10-23, the Developer: "all the vehicle assets could use a slight pass to improve model and
## texture but conservatively triangle-wise"): the meshes are Blender's (tools/blender/army_vehicles.py
## -> assets/allies/army_vehicles.glb: the same shapes, sizes and pivots as the builders below, cleaner,
## with hatches, cupolas, vision blocks, road wheels, mudguards, lamps and grilles, hidden faces left
## out, a far LOD a part), true olive drab (the colours linear: the old ones were read as linear and
## came out pale), and a shared decal atlas (atlas(): white numbers, unit marks, louvres, glass, lamps,
## wheel faces, plates; tools/blender/army_vehicles_tex.py) the vehicle shader blends over the paint.
## --allymesh=v1 (A/B benches) or the .glb missing: the builders below, as before.
## (No class_name: preload it.)

const OLIVE := Color(0.31, 0.34, 0.21)
const BROWN := Color(0.25, 0.2, 0.13)
const TRACK := Color(0.13, 0.12, 0.11)
const RUBBER := Color(0.09, 0.09, 0.09)
const STEEL := Color(0.22, 0.23, 0.21)
const GLASS := Color(0.12, 0.15, 0.17)
const CANVAS := Color(0.4, 0.38, 0.26)
const SKIN := Color(0.78, 0.6, 0.45)
const UNIFORM := Color(0.3, 0.33, 0.22)
const BOOTS := Color(0.12, 0.1, 0.08)
const HELMET := Color(0.27, 0.3, 0.19)

static var _camo := true
static var _lin := false  # (v2's crew: the colours as sRGB, made linear)
static var v1 := "--allymesh=v1" in OS.get_cmdline_user_args()
const GLB := "res://assets/allies/army_vehicles.glb"
const CIV_GLB := "res://assets/allies/civ_cars.glb"  # (REFUGEE (NEW)'s fleeing cars: tools/blender/civ_cars.py, civ_<kind>_hull)
const CIV_Q_GLB := "res://assets/allies/civ_cars_q.glb"  # (THE SEAWALL's: Quaternius' Lowpoly Cars, tools/blender/civ_cars_quaternius.py, civ_qc_<kind>_hull)
## THE FIELD FLEET (the Developer 2026-12-14, Codex's redesign: "add all three"): the propellant bowser (F-07) and the
## ammunition carrier (A-12) in place of the old two, and the G-05 mobile repair truck in place of the rig truck
## (tools/blender/field_fleet.py -> assets/allies/field_fleet.glb, the vehicles' own format and names: "supply_fuel_hull",
## "supply_ammo_hull" and their "_far"; "g05_<part>", a mesh a rigid part, moved by scripts/resupply.gd from
## field_fleet_g05.json; "crew_welder_near" / "_far"). The rig truck's hull is the G-05's chassis, a chassis-only far LOD (its moving
## parts are resupply.gd's own nodes: the full road proxy would stand a second folded mast under them). --fleet=old: the old ones.
const FIELD_GLB := "res://assets/allies/field_fleet.glb"
const ATLAS := "res://assets/allies/army_atlas.png"


static func field_on() -> bool:
	return not v1 and not "--fleet=old" in OS.get_cmdline_user_args() and ResourceLoader.exists(FIELD_GLB)
## Each kind's pivots (as the builders below return them): turret_at, gun_at, muzzle[, mg_at].
const PIVOTS := {
	"mbt": [Vector3(0, 1.62, -0.25), Vector3(0, 0.5, -2.0), Vector3(0, 0, -5.7), Vector3(0.75, 1.42, -1.15)],
	"ifv": [Vector3(-0.2, 2.05, -0.7), Vector3(0, 0.38, -1.05), Vector3(0, 0, -3.1)],
	"jeep": [Vector3(0, 2.1, 1.5), Vector3.ZERO, Vector3(0, 0, -1.05)],
	"mlrs": [Vector3(0, 1.48, 2.0), Vector3(0, 0.8, 0.0), Vector3(0, 0.55, -4.4)],
	"howitzer": [Vector3(0, 0.9, -0.2), Vector3(0, 0.7, 0.1), Vector3(0, 0.05, -6.6)],
	"spg": [Vector3(0, 1.55, 0.6), Vector3(0, 0.75, -1.7), Vector3(0, 0, -7.6)],
}
static var _glb := {}  # mesh name -> Mesh
static var _glb_tried := false
static var _glb_from := ""  # the army vehicles' file (Game.army_model: ARMY & CIVILIAN MODELS)
static var _atlas: Texture2D


static func build(kind: String) -> Dictionary:
	if not v1:
		var d := _from_glb(kind)
		if not d.is_empty():
			return d
	return _build_v1(kind)


## The decal atlas the vehicle shader blends over the paint (null under --allymesh=v1).
static func atlas() -> Texture2D:
	if v1:
		return null
	if _atlas == null and ResourceLoader.exists(ATLAS):
		_atlas = load(ATLAS)
	return _atlas


## THE VEHICLE CREWS v2 (the Developer's playtest 2026-10-25: "did army guys on top of tanks get redone?"): Blender's
## crewman on infantry v2's look (tools/blender/vehicle_crew_v2.py -> assets/allies/crew_v2.glb: the painted face,
## Type 2 camouflage, the padded helmet and the old earpieces), [near, far] (the far one for a vehicle drawn with its
## far LOD), for the vehicles' shader's "cloth" path over CREW_TEX (allies.gd's crew material). [] with --allymesh=v1
## or the .glb missing: figure(2), as before.
const CREW_GLB := "res://assets/allies/crew_v2.glb"
const CREW_TEX := "res://assets/allies/infantry_tex.png"


static func crew_tex() -> String:
	return Game.army_model(CREW_TEX)


static func crew_v2() -> Array:
	if v1 or not ResourceLoader.exists(CREW_GLB):
		return []
	var root: Node = (load(Game.army_model(CREW_GLB)) as PackedScene).instantiate()
	var out := [null, null]
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var i := ["crew_near", "crew_far"].find(String(n.name))
		if i >= 0:
			out[i] = (n as MeshInstance3D).mesh
	root.free()
	return out if out[0] != null else []


## A loose part from the vehicles' .glb by name (THE RIG TRUCKS' moving parts, "rig_*": scripts/resupply.gd), or null.
static func part(name: String) -> Mesh:
	_from_glb("truck")
	return _glb.get(name)


## The complete road proxy also contains a folded mast. Reuse just the
## cab, frame, wheels and bed. Reject a changed layout and retain the near chassis.
static func _chassis_proxy(src: Mesh) -> ArrayMesh:
	if src == null or src.get_surface_count()!=1 or src.surface_get_array_index_len(0)!=624:
		return null
	var a := src.surface_get_arrays(0)
	var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var src_idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var ids := PackedInt32Array()
	var remap := {}
	var dst := PackedInt32Array()
	for j in range(0, src_idx.size(), 3):
		var mast := true
		for o in 3:
			var v := pts[src_idx[j+o]]
			if v.y < 2.22 or v.z < -0.26:
				mast = false
		if mast:
			continue
		for o in 3:
			var n := src_idx[j+o]
			if not remap.has(n):
				remap[n] = ids.size()
				ids.append(n)
			dst.append(remap[n])
	if dst.size()!=534:
		return null
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_COLOR]:
		if a[slot] == null:
			return null
		var vals = a[slot].slice(0,0)
		for i in ids:
			vals.append(a[slot][i])
		data[slot]=vals
	data[Mesh.ARRAY_INDEX]=dst
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh


static func _from_glb(kind: String) -> Dictionary:
	if not _glb_tried or _glb_from != Game.army_model(GLB):
		_glb_tried = true
		_glb_from = Game.army_model(GLB)
		_glb = {}
		if ResourceLoader.exists(GLB):
			var root: Node = (load(_glb_from) as PackedScene).instantiate()
			for n in root.find_children("*", "MeshInstance3D", true, false):
				_glb[String(n.name)] = (n as MeshInstance3D).mesh
			root.free()
		else:
			push_warning("AllyMeshes: %s missing: the old builders' vehicles are drawn" % GLB)
		for cg in [CIV_GLB, CIV_Q_GLB]:
			if ResourceLoader.exists(cg):  # (the fleeing civilian cars: their own files, the same names and atlas)
				var croot: Node = (load(cg) as PackedScene).instantiate()
				for n in croot.find_children("*", "MeshInstance3D", true, false):
					_glb[String(n.name)] = (n as MeshInstance3D).mesh
				croot.free()
		if field_on():
			var froot: Node = (load(FIELD_GLB) as PackedScene).instantiate()
			for n in froot.find_children("*", "MeshInstance3D", true, false):
				_glb[String(n.name)] = (n as MeshInstance3D).mesh
			froot.free()
			if _glb.has("g05_chassis"):
				_glb["supply_rig_hull"] = _glb["g05_chassis"]
				var chassis_far := _chassis_proxy(_glb.get("g05_road_far"))
				if chassis_far != null:
					_glb["supply_rig_hull_far"] = chassis_far
				else:
					_glb.erase("supply_rig_hull_far")
	var kk := kind if _glb.has(kind + "_hull") else ("truck" if _glb.has("truck_hull") else "")
	if kk == "":
		return {}
	var pv: Array = PIVOTS.get(kk, [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	var d := {"turret_at": pv[0], "gun_at": pv[1], "muzzle": pv[2]}
	if pv.size() > 3:
		d["mg_at"] = pv[3]
	for part in ["hull", "turret", "gun"]:
		d[part] = _glb.get("%s_%s" % [kk, part])
		d[part + "_far"] = _glb.get("%s_%s_far" % [kk, part]) if d[part] != null else null
	return d


static func _build_v1(kind: String) -> Dictionary:
	match kind:
		"mbt":
			return _mbt()
		"ifv":
			return _ifv()
		"jeep":
			return _jeep()
		"truck":
			return _truck()
		"bus":
			return _bus()
		"mlrs":
			return _mlrs()
		"howitzer":
			return _howitzer()
		"spg":
			return _spg()
		"supply_frame":
			return _supply_frame()
		"supply_ammo":
			return _supply_ammo()
		"supply_fuel":
			return _supply_fuel()
		"supply_rig":
			return _supply_frame()
	return _truck()


# --- primitives ---

static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _end(st: SurfaceTool) -> ArrayMesh:
	return st.commit()


static func _hash(v: Vector3) -> float:
	var h := sin(v.x * 12.9898 + v.y * 78.233 + v.z * 37.719) * 43758.5453
	return h - floorf(h)


## Olive faces turn brown where the camouflage pattern says (big soft patches, by position).
static func _tint(col: Color, at: Vector3) -> Color:
	if not _camo or col != OLIVE:
		return col
	var n := sin(at.x * 0.9 + 1.3) * sin(at.z * 0.55 + 0.4) + 0.5 * sin(at.y * 1.7 + at.z * 0.8)
	return BROWN if n > 0.35 else OLIVE


## One flat quad (a, b, c, d counter-clockwise seen from outside), shaded by its own normal.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		n = (c - a).cross(d - a)
	n = n.normalized()
	var k := _tint(col, (a + b + c + d) * 0.25)
	if _lin:
		k = k.srgb_to_linear()
	# A touch of baked light so the PS1 vertex lighting has edges to work with.
	k = k * (0.86 + 0.14 * maxf(n.y, 0.0))
	st.set_color(k)
	st.set_normal(n)
	for p in [a, b, c, a, c, d]:
		st.add_vertex(p)


## A hexahedron from 8 corners in cube order (bit 0: +x, bit 1: +y, bit 2: +z). Sloped and
## tapered boxes (glacis plates, turrets) are just boxes with moved corners.
static func _hexa(st: SurfaceTool, c: Array, col: Color) -> void:
	# Faces wound to face outward (as BetaMeshes._cube_xf).
	_quad(st, c[0], c[4], c[6], c[2], col)  # -x
	_quad(st, c[1], c[3], c[7], c[5], col)  # +x
	_quad(st, c[0], c[1], c[5], c[4], col)  # -y
	_quad(st, c[2], c[6], c[7], c[3], col)  # +y
	_quad(st, c[0], c[2], c[3], c[1], col)  # -z
	_quad(st, c[4], c[5], c[7], c[6], col)  # +z


static func _box(st: SurfaceTool, centre: Vector3, size: Vector3, col: Color, xf := Transform3D.IDENTITY) -> void:
	var h := size * 0.5
	var c := []
	for i in 8:
		c.append(xf * (centre + Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1))))
	_hexa(st, c, col)


## A box from y0 to y1 whose front (-z) and back (+z) top edges are pulled in: zf/zb at the
## bottom, tf/tb at the top, half-widths wb (bottom) and wt (top).
static func _slab(st: SurfaceTool, x: float, y0: float, y1: float, zf: float, zb: float, tf: float, tb: float, wb: float, wt: float, col: Color) -> void:
	_hexa(st, [
		Vector3(x - wb, y0, zf), Vector3(x + wb, y0, zf), Vector3(x - wt, y1, tf), Vector3(x + wt, y1, tf),
		Vector3(x - wb, y0, zb), Vector3(x + wb, y0, zb), Vector3(x - wt, y1, tb), Vector3(x + wt, y1, tb)], col)


## A cylinder (n sides) from a to b.
static func _cyl(st: SurfaceTool, a: Vector3, b: Vector3, r: float, n: int, col: Color, caps := true) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := ax.cross(u)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var o0 := (u * cos(a0) + v * sin(a0)) * r
		var o1 := (u * cos(a1) + v * sin(a1)) * r
		_quad(st, a + o0, a + o1, b + o1, b + o0, col)
		if caps:
			_tri(st, b, b + o0, b + o1, col)
			_tri(st, a, a + o1, a + o0, col)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	st.set_color(_tint(col, (a + b + c) / 3.0) * (0.86 + 0.14 * maxf(n.y, 0.0)))
	st.set_normal(n)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## A wheel lying across x (its axle), centre c.
static func _wheel(st: SurfaceTool, c: Vector3, r: float, w: float) -> void:
	_cyl(st, c - Vector3(w * 0.5, 0, 0), c + Vector3(w * 0.5, 0, 0), r, 8, RUBBER)
	_cyl(st, c + Vector3(w * 0.5, 0, 0), c + Vector3(w * 0.5 + 0.02, 0, 0), r * 0.55, 6, STEEL)


## A run of track either side: a long block with its ends rounded off (8 corners), road wheels
## peeking under a side skirt.
static func _tracks(st: SurfaceTool, half_gap: float, w: float, h: float, zf: float, zb: float, skirt: bool) -> void:
	for s in [-1.0, 1.0]:
		var x: float = s * half_gap
		_hexa(st, [
			Vector3(x - w, 0.0, zf + 0.5), Vector3(x + w, 0.0, zf + 0.5), Vector3(x - w, h, zf), Vector3(x + w, h, zf),
			Vector3(x - w, 0.0, zb - 0.4), Vector3(x + w, 0.0, zb - 0.4), Vector3(x - w, h, zb), Vector3(x + w, h, zb)], TRACK)
		var n := 6
		for i in n:
			var z: float = lerpf(zf + 0.8, zb - 0.7, float(i) / (n - 1))
			_cyl(st, Vector3(x + s * w, 0.38, z), Vector3(x + s * (w + 0.05), 0.38, z), 0.34, 6, STEEL, true)
		if skirt:
			_box(st, Vector3(x + s * (w + 0.06), h * 0.78, (zf + zb) * 0.5), Vector3(0.08, h * 0.45, (zb - zf) * 0.92), OLIVE)


# --- vehicles ---

static func _mbt() -> Dictionary:
	var hull := _begin()
	_tracks(hull, 1.32, 0.36, 1.05, -3.9, 3.7, true)
	# Lower hull between the tracks, glacis sloping back from the nose, flat engine deck.
	_slab(hull, 0.0, 0.45, 1.62, -4.05, 3.75, -3.1, 3.75, 1.72, 1.72, OLIVE)
	_box(hull, Vector3(0, 1.66, 2.6), Vector3(2.6, 0.08, 1.8), STEEL)  # engine grille
	_box(hull, Vector3(-0.55, 1.68, -2.75), Vector3(0.7, 0.12, 0.6), OLIVE)  # driver's hatch
	_box(hull, Vector3(1.2, 1.7, 3.2), Vector3(0.5, 0.18, 0.7), STEEL)  # stowage
	_box(hull, Vector3(-1.2, 1.7, 3.2), Vector3(0.5, 0.18, 0.7), STEEL)
	var tur := _begin()
	# A low, angular box turret: near-vertical sides, a wedged front, a long bustle.
	_hexa(tur, [
		Vector3(-1.62, 0.0, -2.0), Vector3(1.62, 0.0, -2.0), Vector3(-1.45, 0.92, -1.75), Vector3(1.45, 0.92, -1.75),
		Vector3(-1.62, 0.0, 1.6), Vector3(1.62, 0.0, 1.6), Vector3(-1.5, 0.92, 1.6), Vector3(1.5, 0.92, 1.6)], OLIVE)
	_slab(tur, 0.0, 0.08, 0.86, 1.55, 3.0, 1.55, 2.9, 1.35, 1.3, OLIVE)  # bustle
	_box(tur, Vector3(0.75, 1.02, 0.25), Vector3(0.8, 0.22, 0.8), OLIVE)  # commander's cupola
	_box(tur, Vector3(-0.7, 1.0, 0.1), Vector3(0.6, 0.16, 0.6), OLIVE)  # loader's hatch
	_box(tur, Vector3(0.75, 1.3, 0.0), Vector3(0.12, 0.35, 0.12), STEEL)  # pintle
	_cyl(tur, Vector3(0.75, 1.42, 0.05), Vector3(0.75, 1.42, -1.1), 0.05, 5, STEEL)  # 12.7 mm
	for s in [-1.0, 1.0]:
		for k in 3:
			_cyl(tur, Vector3(s * 1.45, 0.65 + k * 0.1, -0.9), Vector3(s * 1.85, 0.78 + k * 0.1, -1.05), 0.07, 5, STEEL)  # smoke dischargers
		_box(tur, Vector3(s * 1.7, 0.5, 0.9), Vector3(0.12, 0.5, 1.3), OLIVE)  # side bins
	var gun := _begin()
	_box(gun, Vector3(0, 0, -0.15), Vector3(0.9, 0.6, 0.5), OLIVE)  # mantlet
	_cyl(gun, Vector3(0, 0, -0.3), Vector3(0, 0, -5.6), 0.11, 6, STEEL)
	_cyl(gun, Vector3(0, 0, -2.4), Vector3(0, 0, -3.3), 0.17, 6, OLIVE)  # fume extractor
	return {"hull": _end(hull), "turret": _end(tur), "gun": _end(gun),
		"turret_at": Vector3(0, 1.62, -0.25), "gun_at": Vector3(0, 0.5, -2.0), "muzzle": Vector3(0, 0, -5.7),
		"mg_at": Vector3(0.75, 1.42, -1.15)}


static func _ifv() -> Dictionary:
	var hull := _begin()
	_tracks(hull, 1.28, 0.34, 0.95, -3.1, 3.1, true)
	# Tall boxy hull for the dismounts in the back, sharp glacis, rear doors.
	_slab(hull, 0.0, 0.42, 2.05, -3.4, 3.2, -2.2, 3.1, 1.62, 1.55, OLIVE)
	_box(hull, Vector3(0, 1.3, 3.24), Vector3(1.4, 1.2, 0.08), STEEL)  # rear doors
	_box(hull, Vector3(-0.85, 2.1, -1.75), Vector3(0.6, 0.12, 0.6), OLIVE)  # driver's hatch
	for k in 3:
		_box(hull, Vector3(1.64, 1.65, 0.6 + k * 0.9), Vector3(0.06, 0.18, 0.35), GLASS)  # firing ports
		_box(hull, Vector3(-1.6, 1.65, 0.6 + k * 0.9), Vector3(0.06, 0.18, 0.35), GLASS)
	var tur := _begin()
	_hexa(tur, [
		Vector3(-0.95, 0.0, -1.1), Vector3(0.95, 0.0, -1.1), Vector3(-0.8, 0.7, -0.85), Vector3(0.8, 0.7, -0.85),
		Vector3(-0.95, 0.0, 1.2), Vector3(0.95, 0.0, 1.2), Vector3(-0.85, 0.7, 1.1), Vector3(0.85, 0.7, 1.1)], OLIVE)
	_box(tur, Vector3(0.45, 0.8, 0.3), Vector3(0.55, 0.18, 0.55), OLIVE)  # commander's hatch
	for s in [-1.0, 1.0]:
		_box(tur, Vector3(s * 1.05, 0.45, 0.4), Vector3(0.2, 0.35, 0.9), OLIVE)  # missile box / bins
	var gun := _begin()
	_box(gun, Vector3(0, 0, -0.1), Vector3(0.45, 0.35, 0.4), OLIVE)
	_cyl(gun, Vector3(0, 0, -0.25), Vector3(0, 0, -3.0), 0.06, 6, STEEL)
	_cyl(gun, Vector3(0, 0, -2.6), Vector3(0, 0, -3.05), 0.09, 6, STEEL)
	return {"hull": _end(hull), "turret": _end(tur), "gun": _end(gun),
		"turret_at": Vector3(-0.2, 2.05, -0.7), "gun_at": Vector3(0, 0.38, -1.05), "muzzle": Vector3(0, 0, -3.1)}


static func _jeep() -> Dictionary:
	var hull := _begin()
	for z in [-1.35, 1.25]:
		for s in [-1.0, 1.0]:
			_wheel(hull, Vector3(s * 0.82, 0.38, z), 0.38, 0.26)
	_box(hull, Vector3(0, 0.62, 0), Vector3(1.55, 0.3, 3.7), STEEL)  # chassis
	_slab(hull, 0.0, 0.75, 1.2, -1.95, -0.45, -1.9, -0.6, 0.86, 0.8, OLIVE)  # bonnet
	_box(hull, Vector3(0, 0.95, 0.75), Vector3(1.7, 0.42, 2.4), OLIVE)  # tub
	_box(hull, Vector3(0, 1.45, -0.42), Vector3(1.5, 0.55, 0.05), GLASS)  # windscreen
	_box(hull, Vector3(0, 1.75, -0.42), Vector3(1.55, 0.06, 0.08), OLIVE)
	for s in [-1.0, 1.0]:
		_box(hull, Vector3(s * 0.8, 1.55, 0.95), Vector3(0.06, 0.95, 0.06), STEEL)  # roll bar
		_box(hull, Vector3(s * 0.93, 0.95, -1.35), Vector3(0.22, 0.12, 0.85), OLIVE)  # wings
	_box(hull, Vector3(0, 2.02, 0.95), Vector3(1.66, 0.06, 0.06), STEEL)
	_cyl(hull, Vector3(-0.5, 1.0, 1.95), Vector3(-0.5, 1.0, 2.15), 0.33, 7, RUBBER)  # spare wheel
	_box(hull, Vector3(0, 1.6, 1.5), Vector3(0.1, 0.9, 0.1), STEEL)  # MG post
	var gun := _begin()
	_box(gun, Vector3(0, 0, 0.15), Vector3(0.16, 0.18, 0.5), STEEL)
	_cyl(gun, Vector3(0, 0, -0.1), Vector3(0, 0, -1.0), 0.035, 5, STEEL)
	return {"hull": _end(hull), "turret": null, "gun": _end(gun),
		"turret_at": Vector3(0, 2.1, 1.5), "gun_at": Vector3.ZERO, "muzzle": Vector3(0, 0, -1.05)}


## The truck chassis and cab shared by the cargo truck and the rocket launcher.
static func _truck_base(st: SurfaceTool, long_frame: bool) -> void:
	for z in [-2.4, 1.0, 2.45]:
		for s in [-1.0, 1.0]:
			_wheel(st, Vector3(s * 1.0, 0.52, z), 0.52, 0.38)
	_box(st, Vector3(0, 0.95, 0.1), Vector3(1.2, 0.35, 6.9 if long_frame else 6.6), STEEL)
	# Cab: forward control, flat face, dark windscreen, a bumper.
	_slab(st, 0.0, 1.0, 2.85, -3.55, -1.6, -3.35, -1.75, 1.22, 1.15, OLIVE)
	_box(st, Vector3(0, 2.3, -3.42), Vector3(2.1, 0.55, 0.06), GLASS)
	for s in [-1.0, 1.0]:
		_box(st, Vector3(s * 1.2, 2.3, -2.55), Vector3(0.06, 0.5, 0.9), GLASS)
		_box(st, Vector3(s * 1.15, 1.0, -2.4), Vector3(0.35, 0.12, 1.2), OLIVE)  # wings
	_box(st, Vector3(0, 1.05, -3.65), Vector3(2.3, 0.22, 0.15), STEEL)


static func _truck() -> Dictionary:
	var hull := _begin()
	_truck_base(hull, false)
	# Cargo bed with a canvas tilt over hoops.
	_box(hull, Vector3(0, 1.45, 1.2), Vector3(2.4, 0.6, 4.6), OLIVE)
	_slab(hull, 0.0, 1.75, 3.2, -1.1, 3.5, -0.95, 3.4, 1.2, 1.0, CANVAS)
	_box(hull, Vector3(0, 2.4, 3.48), Vector3(1.9, 1.3, 0.04), Color(0.08, 0.08, 0.07))  # open back
	return {"hull": _end(hull), "turret": null, "gun": null,
		"turret_at": Vector3.ZERO, "gun_at": Vector3.ZERO, "muzzle": Vector3.ZERO}


## The resupply convoy (scripts/resupply.gd): the reloading frame's carrier (a long flatbed with the
## gantry folded on it: yellow steel lattice, hazard-striped), the ammunition truck (a box body with
## its loading crane) and the propellant bowser (a tank). The same cab and chassis as the cargo truck.
static func _supply_frame() -> Dictionary:
	var hull := _begin()
	_truck_base(hull, true)
	var yel := Color(0.72, 0.56, 0.12)
	_box(hull, Vector3(0, 1.25, 1.3), Vector3(2.5, 0.25, 4.8), STEEL)  # the flatbed
	for x in [-0.8, 0.8]:
		_box(hull, Vector3(x, 1.85, 1.3), Vector3(0.35, 0.95, 4.6), yel)  # the folded columns
	for z in [-0.6, 0.5, 1.6, 2.7]:
		_box(hull, Vector3(0, 2.38, z), Vector3(1.95, 0.14, 0.18), STEEL)  # their cross-braces
	_box(hull, Vector3(0, 2.6, 1.3), Vector3(2.3, 0.3, 4.9), yel)  # the folded beam
	for i in 5:
		_box(hull, Vector3(0, 2.77, -0.7 + i * 1.0), Vector3(2.32, 0.04, 0.4), Color(0.08, 0.08, 0.08))  # hazard stripes
	_box(hull, Vector3(0, 3.05, -1.25), Vector3(0.5, 0.25, 0.3), Color(0.9, 0.45, 0.05))  # the beacon
	return {"hull": _end(hull), "turret": null, "gun": null,
		"turret_at": Vector3.ZERO, "gun_at": Vector3.ZERO, "muzzle": Vector3.ZERO}


static func _supply_ammo() -> Dictionary:
	var hull := _begin()
	_truck_base(hull, false)
	_box(hull, Vector3(0, 2.15, 1.25), Vector3(2.45, 2.0, 4.5), OLIVE)  # the box body
	_box(hull, Vector3(0, 2.15, 3.52), Vector3(2.2, 1.7, 0.05), STEEL)  # the rear doors
	_box(hull, Vector3(0, 2.6, 3.56), Vector3(1.6, 0.35, 0.03), Color(0.75, 0.6, 0.1))  # the yellow AMMO band
	_box(hull, Vector3(0.75, 3.35, -0.6), Vector3(0.4, 0.4, 0.4), STEEL)  # the crane's turret
	_box(hull, Vector3(0.75, 3.55, 1.2), Vector3(0.25, 0.25, 3.6), Color(0.72, 0.56, 0.12))  # its boom, stowed
	return {"hull": _end(hull), "turret": null, "gun": null,
		"turret_at": Vector3.ZERO, "gun_at": Vector3.ZERO, "muzzle": Vector3.ZERO}


static func _supply_fuel() -> Dictionary:
	var hull := _begin()
	_truck_base(hull, false)
	_cyl(hull, Vector3(0, 2.15, -1.0), Vector3(0, 2.15, 3.4), 1.05, 10, OLIVE)  # the tank
	_box(hull, Vector3(0, 3.25, 1.2), Vector3(0.5, 0.15, 3.6), STEEL)  # the catwalk
	_box(hull, Vector3(0, 1.25, 3.55), Vector3(1.6, 0.6, 0.3), STEEL)  # the pump cabinet
	_box(hull, Vector3(0, 2.15, 3.42), Vector3(0.7, 0.7, 0.05), Color(0.6, 0.12, 0.08))  # the red FLAMMABLE plate
	return {"hull": _end(hull), "turret": null, "gun": null,
		"turret_at": Vector3.ZERO, "gun_at": Vector3.ZERO, "muzzle": Vector3.ZERO}


## A civilian bus (REFUGEE EXTRACTION's evacuation, scripts/evac.gd): a late-90s Japanese
## route bus, cream over a red band, dark windows down both sides. Civilian paint: no camouflage.
static func _bus() -> Dictionary:
	_camo = false
	var hull := _begin()
	var cream := Color(0.78, 0.75, 0.66)
	var band := Color(0.55, 0.12, 0.1)
	for z in [-3.4, 3.0]:
		for s in [-1.0, 1.0]:
			_wheel(hull, Vector3(s * 1.05, 0.5, z), 0.5, 0.34)
	_box(hull, Vector3(0, 1.0, 0), Vector3(2.4, 0.55, 10.4), band)  # skirt and the band
	_box(hull, Vector3(0, 2.05, 0), Vector3(2.45, 1.55, 10.5), cream)  # the body
	_box(hull, Vector3(0, 2.95, 0), Vector3(2.3, 0.22, 10.2), cream.darkened(0.08))  # the roof
	for s in [-1.0, 1.0]:
		_box(hull, Vector3(s * 1.235, 2.2, 0.3), Vector3(0.04, 0.75, 8.6), GLASS)  # the windows
	_box(hull, Vector3(0, 2.15, -5.26), Vector3(2.2, 1.0, 0.04), GLASS)  # the windscreen
	_box(hull, Vector3(0, 2.25, 5.26), Vector3(1.9, 0.6, 0.04), GLASS)  # the back window
	_box(hull, Vector3(0, 0.85, -5.3), Vector3(2.35, 0.3, 0.12), STEEL)  # bumper
	_box(hull, Vector3(0, 2.85, -5.2), Vector3(1.4, 0.22, 0.06), Color(0.1, 0.1, 0.1))  # destination board
	_camo = true
	return {"hull": _end(hull), "turret": null, "gun": null,
		"turret_at": Vector3.ZERO, "gun_at": Vector3.ZERO, "muzzle": Vector3.ZERO}


static func _mlrs() -> Dictionary:
	var hull := _begin()
	_truck_base(hull, true)
	_box(hull, Vector3(0, 1.3, 1.2), Vector3(2.3, 0.35, 4.4), OLIVE)  # launcher bed
	for s in [-1.0, 1.0]:
		_box(hull, Vector3(s * 1.05, 0.55, 3.3), Vector3(0.18, 0.9, 0.18), STEEL)  # stabiliser jacks
	var tur := _begin()
	_cyl(tur, Vector3(0, 0, 0), Vector3(0, 0.35, 0), 0.95, 8, OLIVE)  # turntable
	_box(tur, Vector3(0, 0.6, 0.0), Vector3(1.0, 0.5, 1.1), OLIVE)  # trunnion
	var gun := _begin()
	# The launcher pod: 2 rows of 6 tubes, pivoting at its back end.
	_box(gun, Vector3(0, 0.55, -2.1), Vector3(2.3, 1.05, 4.4), OLIVE)
	for row in 2:
		for i in 6:
			_box(gun, Vector3(-0.95 + i * 0.38, 0.32 + row * 0.48, -4.31), Vector3(0.3, 0.34, 0.04), Color(0.05, 0.05, 0.05))
	return {"hull": _end(hull), "turret": _end(tur), "gun": _end(gun),
		"turret_at": Vector3(0, 1.48, 2.0), "gun_at": Vector3(0, 0.8, 0.0), "muzzle": Vector3(0, 0.55, -4.4)}


static func _howitzer() -> Dictionary:
	var hull := _begin()
	# Split trails spread on the ground behind, spades dug in.
	for s in [-1.0, 1.0]:
		var a := Vector3(s * 0.35, 0.55, 0.3)
		var b := Vector3(s * 1.9, 0.1, 5.2)
		var d := b - a
		_box(hull, Vector3.ZERO, Vector3(0.28, 0.32, d.length()), OLIVE, Transform3D(Basis.looking_at(d, Vector3.UP), (a + b) * 0.5))
		_box(hull, b + Vector3(0, -0.05, 0.1), Vector3(0.7, 0.45, 0.12), STEEL)
		_wheel(hull, Vector3(s * 1.15, 0.62, -0.2), 0.62, 0.34)
	_box(hull, Vector3(0, 0.75, -0.2), Vector3(1.9, 0.3, 0.9), OLIVE)  # axle / lower carriage
	var tur := _begin()
	_box(tur, Vector3(0, 0.25, 0.0), Vector3(1.1, 0.5, 1.4), OLIVE)  # upper carriage
	_box(tur, Vector3(0, 0.95, -0.95), Vector3(2.3, 1.0, 0.06), OLIVE)  # shield
	_box(tur, Vector3(-0.75, 0.75, 0.2), Vector3(0.15, 0.6, 0.15), STEEL)  # sight / handwheels
	_cyl(tur, Vector3(-0.85, 0.6, 0.2), Vector3(-1.0, 0.6, 0.2), 0.2, 6, STEEL)
	var gun := _begin()
	_box(gun, Vector3(0, 0, 0.5), Vector3(0.6, 0.5, 2.0), OLIVE)  # cradle and recuperators
	_box(gun, Vector3(0, 0, 1.6), Vector3(0.5, 0.45, 0.6), STEEL)  # breech
	_cyl(gun, Vector3(0, 0.05, -0.4), Vector3(0, 0.05, -6.2), 0.1, 6, STEEL)
	_box(gun, Vector3(0, 0.05, -6.35), Vector3(0.36, 0.26, 0.4), STEEL)  # muzzle brake
	return {"hull": _end(hull), "turret": _end(tur), "gun": _end(gun),
		"turret_at": Vector3(0, 0.9, -0.2), "gun_at": Vector3(0, 0.7, 0.1), "muzzle": Vector3(0, 0.05, -6.6)}


static func _spg() -> Dictionary:
	var hull := _begin()
	_tracks(hull, 1.35, 0.36, 1.0, -3.6, 3.6, true)
	_slab(hull, 0.0, 0.45, 1.55, -3.85, 3.65, -2.9, 3.65, 1.72, 1.72, OLIVE)
	_box(hull, Vector3(-0.55, 1.6, -2.55), Vector3(0.7, 0.12, 0.6), OLIVE)
	var tur := _begin()
	# A big slab-sided turret set well back, for the long 155 mm.
	_hexa(tur, [
		Vector3(-1.65, 0.0, -1.7), Vector3(1.65, 0.0, -1.7), Vector3(-1.5, 1.45, -1.35), Vector3(1.5, 1.45, -1.35),
		Vector3(-1.65, 0.0, 2.4), Vector3(1.65, 0.0, 2.4), Vector3(-1.55, 1.45, 2.4), Vector3(1.55, 1.45, 2.4)], OLIVE)
	_box(tur, Vector3(0.8, 1.55, 0.4), Vector3(0.7, 0.2, 0.7), OLIVE)
	_cyl(tur, Vector3(-0.9, 1.6, 0.6), Vector3(-0.9, 1.6, -0.5), 0.05, 5, STEEL)
	var gun := _begin()
	_box(gun, Vector3(0, 0, -0.1), Vector3(0.8, 0.7, 0.5), OLIVE)
	_cyl(gun, Vector3(0, 0, -0.3), Vector3(0, 0, -7.2), 0.12, 6, STEEL)
	_box(gun, Vector3(0, 0, -7.3), Vector3(0.4, 0.3, 0.45), STEEL)
	return {"hull": _end(hull), "turret": _end(tur), "gun": _end(gun),
		"turret_at": Vector3(0, 1.55, 0.6), "gun_at": Vector3(0, 0.75, -1.7), "muzzle": Vector3(0, 0, -7.6)}


# --- the crew (1.7 m) ---

## A soldier: 0 standing, 1 mid-stride (running), both with the rifle held at the low ready;
## 2 a vehicle crewman (padded crew helmet, no pack or rifle: commanders, drivers, gun crews).
## Olive drab with darker webbing and pouches, a helmet with a brim, a face, boots (the same
## look as the line's infantry, scripts/infantry.gd). The origin is at the feet; -Z forward.
static func figure(pose: int) -> ArrayMesh:
	_camo = false
	_lin = not v1  # (v2: the vehicles' paint is linear, so the crew's is too, as the line's infantry)
	var st := _begin()
	var stride := pose == 1
	var crew := pose == 2
	var gear := Color(0.22, 0.23, 0.16)
	var trousers := UNIFORM.darkened(0.06)
	for s in [-1.0, 1.0]:
		var swing: float = (0.35 * s) if stride else 0.0
		var hip := Vector3(s * 0.11, 0.86, 0.0)
		var foot := hip + Basis(Vector3.RIGHT, swing) * Vector3(0, -0.8, 0)
		_limb(st, hip, foot, 0.15, trousers)
		_box(st, foot + Vector3(0, 0.05, -0.06), Vector3(0.14, 0.11, 0.27), BOOTS)
	_box(st, Vector3(0, 1.18, 0.0), Vector3(0.42, 0.6, 0.26), UNIFORM)  # torso
	_box(st, Vector3(0, 1.0, 0.0), Vector3(0.44, 0.16, 0.28), gear)  # webbing belt
	if not crew:
		for s in [-1.0, 1.0]:
			_box(st, Vector3(s * 0.11, 1.0, -0.16), Vector3(0.11, 0.1, 0.06), gear.lightened(0.08))  # pouches
		_box(st, Vector3(0, 1.22, 0.19), Vector3(0.3, 0.36, 0.13), gear)  # pack
		_box(st, Vector3(0, 1.43, 0.17), Vector3(0.34, 0.08, 0.09), UNIFORM.darkened(0.15))  # bedroll
	# Arms: on the rifle at the low ready (right hand at the grip, left under the handguard),
	# or hanging (crew); stride swings them.
	var grip := Vector3(0.17, 1.12, -0.3)
	var fore := Vector3(0.06, 1.0, -0.58)
	for s in [-1.0, 1.0]:
		var sh := Vector3(s * 0.27, 1.43, 0.0)
		var hand: Vector3
		if crew:
			hand = sh + Vector3(0, -0.58, -0.08)
		else:
			hand = grip if s > 0.0 else fore
			if stride:
				hand += Vector3(0, 0.1, 0.1)
		_limb(st, sh, hand, 0.11, UNIFORM)
		_box(st, hand, Vector3(0.09, 0.09, 0.09), SKIN)
	_box(st, Vector3(0, 1.58, 0.0), Vector3(0.18, 0.2, 0.19), SKIN)  # head
	_box(st, Vector3(0, 1.61, -0.096), Vector3(0.13, 0.03, 0.004), Color(0.36, 0.26, 0.2))  # eyes in the brim's shadow
	if crew:
		_box(st, Vector3(0, 1.69, 0.0), Vector3(0.24, 0.13, 0.26), Color(0.17, 0.16, 0.13))  # padded crew helmet
		_box(st, Vector3(0, 1.6, 0.0), Vector3(0.26, 0.08, 0.09), Color(0.17, 0.16, 0.13))  # its earpieces
	else:
		_box(st, Vector3(0, 1.7, 0.0), Vector3(0.25, 0.12, 0.27), HELMET)  # helmet
		_box(st, Vector3(0, 1.645, 0.0), Vector3(0.3, 0.03, 0.32), HELMET.darkened(0.12))  # its brim
		# The rifle, muzzle forward and down, from the hip.
		var dir := (fore - grip).normalized()
		var b := Basis.looking_at(dir, Vector3.UP)
		var o := grip - dir * 0.3
		_box(st, Vector3(0, 0, -0.25), Vector3(0.05, 0.08, 0.56), RUBBER, Transform3D(b, o))  # stock and receiver
		_box(st, Vector3(0, 0, -0.71), Vector3(0.03, 0.035, 0.36), RUBBER, Transform3D(b, o))  # handguard and barrel
		_box(st, Vector3(0, -0.08, -0.4), Vector3(0.035, 0.12, 0.07), RUBBER, Transform3D(b, o))  # magazine
	_camo = true
	_lin = false
	return _end(st)


static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, t: float, col: Color) -> void:
	var d := b - a
	var up := Vector3.FORWARD if absf(d.normalized().y) > 0.9 else Vector3.UP
	_box(st, Vector3.ZERO, Vector3(t, t, d.length() + t * 0.3), col, Transform3D(Basis.looking_at(d, up), (a + b) * 0.5))


## A rocket (the MLRS) or a shell: a small dart along -Z.
static func rocket() -> ArrayMesh:
	_camo = false
	var st := _begin()
	_cyl(st, Vector3(0, 0, 1.6), Vector3(0, 0, -1.4), 0.12, 5, Color(0.45, 0.47, 0.4))
	_cyl(st, Vector3(0, 0, -1.4), Vector3(0, 0, -1.75), 0.06, 5, Color(0.45, 0.47, 0.4))
	for k in 4:
		var b := Basis(Vector3.FORWARD, k * PI * 0.5)
		_box(st, Vector3.ZERO, Vector3(0.02, 0.32, 0.4), STEEL, Transform3D(b, b * Vector3(0, 0.18, 1.35)))
	_camo = true
	return _end(st)
