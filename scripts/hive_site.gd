class_name HiveSite
extends Node3D
## THE HIVE'S SURFACE (docs/maps/hive_plan.md): the meshes on a zone with a "hive" block (data/zones/hive.json),
## built under the zone's Props (zone_props.gd build_a calls attach). The ground itself is the zone's heightmap
## (tools/gen_hive.gd), painted bare by shaders/hive_ground.gdshaderinc.
##   the monument   assets/hive/hive_monument.glb (tools/blender/hive_kit.py), three LODs by distance, standing on
##                  the crater floor. Its core is in the heightmap (the flight's ground, laser sight lines and the
##                  BETA's walking all meet it); the mesh is its skin. Nothing damages it: no breakable, no hit test
##                  of its own (conventional weapons barely mark it; the design doc has the lore).
##   the gates      assets/hive/hive_gate.glb (unit size) at each gate point (hive_points.json: x, z, the mouth's
##                  ground y, its radius r), scaled by r, two LODs, turned so the broken-down ramp of the lip faces
##                  OUT, away from the monument (the terrain's tongue of churned rock runs the same way).
##                  A gate with "style": "drift" (BEACHHEAD's g02) is a horizontal DRIFT MOUTH instead: the zone's
##                  "drift_model" (assets/hive/hive_drift.glb, tools/blender/hive_drift.py, in metres, unscaled) on the
##                  floor of the bench gen_hive cut, its mouth facing out, the monument's slab material. Its arch is
##                  SEALED (rubble-choked 16 m in, a hard box on the choke through HiveRocks: nobody gets in).
##   the burrows    (hive "burrows", points tunnel_<id>) the small BETA mouths the waves come up from: the drift
##                  model's burrow mesh on gen_hive's hump, its mouth along "out", hard (too small for a TSF).
##   the wrecks     assets/hive/hive_wrecks.glb (tools/blender/hive_wrecks.py: broken Kagerous, burnt-out tanks,
##                  IFVs and trucks), scattered by the "wrecks" fields (seeded), leant to the ground.
##   the army       (hive.json "ops": stage (a)'s staging areas, batteries and firebases) the army's own vehicles
##                  (assets/allies/army_vehicles.glb, scripts/ally_meshes.gd) parked there: set dressing only,
##                  no AI, no collision (a mission spawns its live allies itself).
## Wrecks and the army are Scatters: one MultiMesh a part for the near LOD and one for the far, their instance
## lists re-sorted round the cameras when one has moved 60 m (checked four times a second) (near within NEAR_R, far within FAR_R, nothing past it):
## a fixed ~50 draws whatever the count. Cosmetic: nothing networked (every machine places the same from the seed).
## (The dust layer over the plain is the terrain's own: hive_ground.gdshaderinc hive_dust.)

const MAT := preload("res://shaders/hive_mineral.gdshader")
const MON_MAT := preload("res://shaders/hive_monument.gdshader")
const MON_DETAIL := preload("res://assets/hive/hive_slab_detail.png")
const ROCK_MAT := preload("res://shaders/hive_rock.gdshader")
const MON_NORMAL := preload("res://assets/hive/hive_slab_normal.png")
const AllyMeshes := preload("res://scripts/ally_meshes.gd")
const MON_RANGES := [[0.0, 3000.0], [3000.0, 9000.0], [9000.0, 80000.0]]  # [begin, end] m
const GATE_NEAR := 1500.0  # LOD0 within, LOD1 to GATE_FAR
const GATE_FAR := 14000.0
const CAVERN_NEAR := 2600.0  # (the drift's cavern: its lod0 within, lod1 to GATE_FAR; it's 1 km long)
const BURROW_NEAR := 600.0
const BURROW_FAR := 6000.0
## The drift and burrow pieces' own hard boxes (tools/blender/hive_drift.py: the Developer 2026-11-04, "the rocks at
## the gate have no collision"): per model [cx, cy, cz, hx, hy, hz, yaw] in its frame.
const PIECE_BOXES := "res://data/hive_drift_boxes.json"
const WRECK_NEAR := 1300.0
const WRECK_FAR := 6500.0
const ARMY_NEAR := 1500.0
const ARMY_FAR := 7000.0
## The wrecks' kinds and their shares of a field's "tsf" / "tank" counts.
const WRECK_KINDS := {
	"tsf": [["wreck_tsf_torso", 0.24], ["wreck_tsf_down", 0.2], ["wreck_tsf_kneel", 0.14], ["wreck_tsf_arm", 0.22], ["wreck_tsf_leg", 0.2]],
	"tank": [["wreck_tank", 0.45], ["wreck_ifv", 0.33], ["wreck_truck", 0.22]],
}

var built := {}  # (tests / logs: what was placed)
var _mats: Array[ShaderMaterial] = []
var spire: HiveSpireShape = null  # (a monument with a baked "shape": hard by its outline, Props.collide)
var _scatters: Array = []
var _fog_t := 0.0
var _scatter_t := 0.0
var _cams: Array = []
var _cams_t := 0.0
var _log_t := 0.0
var _sorted_at: Array[Vector3] = []
var rocks: HiveRocks = null  # (HiveRocks, or null: a zone without "rocks")
const RESORT_STEP := 60.0  # m a camera moves before the scatters are re-sorted
var _plain := 285.0
var _hard: Array = []  # [centre, half size, yaw]: the drift choke's and the burrows' boxes, for HiveRocks
var _pieces := {}  # PIECE_BOXES, read with the drift model


## THE WAY DOWN (docs/maps/hive_tunnels.md): where a gate leads below the surface: {"zone": the tunnel map's zone,
## "start": its named point at the gate's mouth} from hive.json's "tunnels" (g05, the plan's entry), or {} for a gate
## with no tunnel map. A STUB for a future mission's threshold beat (cross the gate, the cut, the load); nothing calls
## it yet and no sortie leads there. The debug scene HIVE: TUNNELS (PREVIEW) loads the same zone and point.
static func tunnel_entry(gate_id: String) -> Dictionary:
	var hv: Dictionary = Terrain.zone_data.get("hive", {})
	var tn: Dictionary = hv.get("tunnels", {})
	return (tn.get(gate_id, {}) as Dictionary).duplicate()


## Where nothing is scattered round a gate (wrecks here at k 1.6, HiveRocks at 2.2): [centre, radius], a disc of k
## radii round its mouth, or for a drift mouth the whole bench and the face over it (gen_hive's _drift_gate: the
## bench runs ~260 m out, the face 40 m behind the gate point).
static func gate_keep(hv: Dictionary, g: Dictionary, k: float) -> Array:
	var gc := Vector2(float(g["c"][0]), float(g["c"][1]))
	if String(g.get("style", "")) != "drift":
		return [gc, float(g["r"]) * k]
	var out := (gc - Vector2(float(hv["c"][0]), float(hv["c"][1]))).normalized()
	return [gc + out * 90.0, maxf(float(g["r"]) * k, 400.0)]


static func attach(props: Node3D) -> void:
	var hv: Dictionary = Terrain.zone_data.get("hive", {})
	if hv.is_empty():
		return
	var s := HiveSite.new()
	s.name = "HiveSite"
	props.add_child(s)
	s._build(hv)
	props.hive_rocks = s.rocks  # (Props.collide / obstacle_top: the big rocks are hard)
	props.hive_spire = s.spire  # (Props.collide: the monument, its own outline)
	HiveSpireShape.current = s.spire


func _exit_tree() -> void:
	if spire != null and HiveSpireShape.current == spire:
		HiveSpireShape.current = null


func _build(hv: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	_plain = float(hv["plain"])
	var stone := ShaderMaterial.new()
	stone.shader = MAT
	if ResourceLoader.exists("res://assets/terrain/hive_slate.png"):  # (the gates textured: the ground's slate tile, hive_mineral.gdshader tex_on)
		stone.set_shader_parameter("tex", load("res://assets/terrain/hive_slate.png"))
		stone.set_shader_parameter("tex_on", 1.0)
	_mats.append(stone)
	# The monument's own (phase 3c): its slabs textured (hive_monument.gdshader: the tiling slab maps authored by
	# tools/blender/hive_kit.py, mineral grain, strata, chipped edges, dust and grime, a sheen that catches the sun).
	var slabs := ShaderMaterial.new()
	slabs.shader = MON_MAT
	slabs.set_shader_parameter("detail", MON_DETAIL)
	slabs.set_shader_parameter("detail_n", MON_NORMAL)
	_mats.append(slabs)
	var mon: Dictionary = hv["monument"]
	var cr: Dictionary = hv["crater"]
	var c := Vector3(float(hv["c"][0]), _plain + float(cr["floor_h"]), float(hv["c"][1]))
	c.y -= float(mon.get("sink", 0.0))  # (THE NAVAL HIVE's Meshy spire: its lowest plates sunk into the floor, no gap under them)
	var mm := _meshes(String(mon["model"]))
	var own: ShaderMaterial = null
	if bool(mon.get("own_material", false)):
		# THE NAVAL HIVE's Meshy spire (2026-11-17): its baked albedo through the Hive's mineral shader (its haze, the
		# sheen) with the ground's slate tile over it close up, so it reads at a TSF's distance as at the map's edge.
		var sm: Material = (mm.get("monument_lod0") as Mesh).surface_get_material(0) if mm.has("monument_lod0") else null
		if sm is BaseMaterial3D:
			own = ShaderMaterial.new()
			own.shader = MAT
			own.set_shader_parameter("albedo_tex", (sm as BaseMaterial3D).albedo_texture)
			own.set_shader_parameter("albedo_on", 1.0)
			own.set_shader_parameter("sheen", 0.12)
			own.set_shader_parameter("metal", 0.1)
			own.set_shader_parameter("rough", 0.7)
			# (the Developer 2026-11-18: "spire looks too weird from a distance": near black and barely hazed it read as a
			# dark bush on the horizon from 5-8 km; lighter slate, and hazed most of the way like the hills behind it)
			own.set_shader_parameter("albedo_gain", float(mon.get("albedo_gain", 1.0)))
			own.set_shader_parameter("haze_k", float(mon.get("haze_k", 0.18)))
			own.set_shader_parameter("haze_max", float(mon.get("haze_max", 0.7)))
			if ResourceLoader.exists("res://assets/terrain/hive_slate.png"):
				own.set_shader_parameter("tex", load("res://assets/terrain/hive_slate.png"))
				own.set_shader_parameter("tex_on", 0.75)
				own.set_shader_parameter("tex_m", 14.0)
			_mats.append(own)
	for k in 3:
		var me: Mesh = mm.get("monument_lod%d" % k)
		if me == null:
			push_error("HiveSite: monument_lod%d missing in %s" % [k, mon["model"]])
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Monument%d" % k
		mi.mesh = me
		if not bool(mon.get("own_material", false)):
			mi.material_override = slabs  # (own_material: the model's baked texture kept, THE NAVAL HIVE's Meshy spire)
		elif own != null:
			mi.material_override = own
		mi.position = c
		mi.rotation.y = deg_to_rad(-float(mon.get("yaw", 0.0)))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_begin = MON_RANGES[k][0]
		mi.visibility_range_end = MON_RANGES[k][1]
		add_child(mi)
	built["monument"] = c
	if mon.has("shape"):  # (the spire hard by its own outline: HiveSpireShape, Props.collide)
		spire = HiveSpireShape.load_at(String(mon["shape"]), c, float(mon.get("yaw", 0.0)))
	# THE MOUTHS' STONE (the Developer 2026-12-14: "make sure the tunnel / rock pieces on that map have proper textures
	# (optimised)"): on a slate zone the funnels, the drift mouth and the burrows wear the loose rocks' own fractured stone and
	# relief (hive_rock.gdshader), wrapped triplanar at real size: the same two textures, nothing new loaded. They had the
	# monument's 150 m plate map (a flat board at the drift mouth, chrome on the burrows). Elsewhere: as they were.
	var slate := hv.has("ground_slate") and not "--no-hive-stone" in OS.get_cmdline_user_args()  # (the flag: as they were, to measure against)
	var funnel_m := _mouth_stone(11.0, 1.7) if slate else stone
	var drift_m := _mouth_stone(19.0, 2.0) if slate else slabs
	var burrow_m := _mouth_stone(7.0, 0.8) if slate else slabs
	# The gates, their ramps facing out.
	var gm := _meshes(String(hv["gate_model"]))
	var dm := _meshes(String(hv["drift_model"])) if hv.has("drift_model") else {}
	if not dm.is_empty() and FileAccess.file_exists(PIECE_BOXES):
		_pieces = Mods.read_json(PIECE_BOXES)
	var n_g := 0
	for g in hv["gates"]:
		var pt: Dictionary = Terrain.point("gate_" + String(g["id"]))
		if pt.is_empty():
			continue
		var r := float(g["r"])
		var y := float(pt.get("mouth_y", pt["y"]))  # (the mouth's ground, baked: Terrain.point's y is the funnel's bottom)
		var out := Vector2(float(pt["x"]) - c.x, float(pt["z"]) - c.z)
		var drift := String(g.get("style", "")) == "drift" and not dm.is_empty()
		var near_gate: MeshInstance3D
		for k in 2:
			var mi := MeshInstance3D.new()
			mi.name = "Gate_%s_%d" % [g["id"], k]
			mi.mesh = dm.get("drift_lod%d" % k) if drift else gm.get("gate_lod%d" % k)
			mi.material_override = drift_m if drift else funnel_m
			mi.position = Vector3(float(pt["x"]), y, float(pt["z"]))
			mi.rotation.y = mi_yaw(out)  # (the mesh's +z, its ramp or the drift's mouth, along out)
			mi.scale = Vector3.ONE * (1.0 if drift else r)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_begin = 0.0 if k == 0 else GATE_NEAR
			mi.visibility_range_end = GATE_NEAR if k == 0 else GATE_FAR
			add_child(mi)
			if k == 0:
				near_gate = mi
			elif Terrain.zone == "ashfall":
				# The two meshes have different centres. Let the distant one
				# alone decide the handover so the mouth never doubles or vanishes.
				mi.visibility_range_begin_margin = 6.0
				near_gate.visibility_range_end = 0.0
				near_gate.visibility_parent = near_gate.get_path_to(mi)
		if drift and g.get("cavern") is Dictionary and ResourceLoader.exists(CAVERN_KIT):
			# THE DRIFT'S CAVERN (the Developer 2026-11-13: an underground cavern behind the gate, "use some pieces from the hive
			# tunnel ... the rebuild, the newest version"): THE TRUNK KIT's pieces assembled behind the lining
			# (tools/blender/drift_cavern_kit.py: the bores, the ramps down, the cavern piece, the columns and spindles), drawn as
			# the trunk's own (shaders/hive_trunk.gdshader, as HiveTunnels draws it), its shape baked for DriftCavern
			var at := Vector3(float(pt["x"]), y, float(pt["z"]))
			var kit: Node3D = (load(CAVERN_KIT) as PackedScene).instantiate()
			kit.name = "Cavern_%s" % g["id"]
			kit.position = at
			kit.rotation.y = mi_yaw(out)
			add_child(kit)
			_cavern_kit_surfaces(kit)
			_hard_pieces("drift", at, mi_yaw(out))
			_hard_pieces("cavern", at, mi_yaw(out))
			DriftCavern.setup_at(at, out, float(g.get("face", 40.0)), g["cavern"])
			add_child(DriftCavern.new())  # (inside it: the daylight dims, the TSF's lamps)
			built["cavern"] = true
		elif drift:  # (the choke: a hard box across the arch, its front where the rubble spills out)
			var face := float(g.get("face", 40.0))
			_hard.append([Vector3(float(pt["x"]), y, float(pt["z"])) + Basis(Vector3.UP, mi_yaw(out)) * Vector3(0.0, 35.0, -face - 6.0),
				Vector3(56.0, 35.0, 10.0), mi_yaw(out)])
			_hard_pieces("drift", Vector3(float(pt["x"]), y, float(pt["z"])), mi_yaw(out))
		n_g += 1
	built["gates"] = n_g
	# The burrows: small mouths, hard.
	for b in hv.get("burrows", []):
		var pt: Dictionary = Terrain.point("tunnel_" + String(b["id"]))
		if pt.is_empty() or dm.is_empty():
			continue
		var yaw := atan2(float(pt["out"][0]), float(pt["out"][1]))
		var at := Vector3(float(pt["x"]), float(pt["mouth_y"]), float(pt["z"]))
		for k in 2:
			var mi := MeshInstance3D.new()
			mi.name = "Burrow_%s_%d" % [b["id"], k]
			mi.mesh = dm.get("burrow_lod%d" % k)
			mi.material_override = burrow_m
			mi.position = at
			mi.rotation.y = yaw
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_begin = 0.0 if k == 0 else BURROW_NEAR
			mi.visibility_range_end = BURROW_NEAR if k == 0 else BURROW_FAR
			add_child(mi)
		_hard.append([at + Basis(Vector3.UP, yaw) * Vector3(0.0, 4.5, -4.0), Vector3(13.0, 5.0, 11.0), yaw])
		_hard_pieces("burrow", at, yaw)
		built["burrows"] = int(built.get("burrows", 0)) + 1
	# The wrecks.
	var wmat := ShaderMaterial.new()
	wmat.shader = MAT
	wmat.set_shader_parameter("metal", 0.15)
	wmat.set_shader_parameter("rough", 0.8)
	wmat.set_shader_parameter("sheen", 0.0)
	wmat.set_shader_parameter("haze_k", 1.0)
	_mats.append(wmat)
	var wm := _meshes("res://assets/hive/hive_wrecks.glb")
	var wx := {}  # kind -> [Transform3D]
	var wf: Dictionary = hv.get("wrecks", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = int(wf.get("seed", 1))
	for f in wf.get("fields", []):
		for cls in ["tsf", "tank"]:
			for i in int(f.get(cls, 0)):
				var x := 0.0
				var z := 0.0
				if f.has("a"):  # a line: from a to b, w m either side (a front where an offensive broke), the wrecks
					# bunched where the fighting was (clusters along the line: a company caught here, a platoon there)
					var a := Vector2(float(f["a"][0]), float(f["a"][1]))
					var b := Vector2(float(f["b"][0]), float(f["b"][1]))
					var nc := maxi(1, int(f.get("clusters", 1)))
					var ci := rng.randi() % nc
					var t := (ci + 0.5 + rng.randfn(0.0, 0.22)) / nc if nc > 1 else rng.randf()
					var side := (b - a).normalized().orthogonal()
					var off := rng.randfn(0.0, float(f["w"]) * 0.5) if nc == 1 else float(f["w"]) * (0.5 * sin(ci * 2.7) + rng.randfn(0.0, 0.18))
					var q := a.lerp(b, clampf(t, 0.0, 1.0)) + side * off
					x = q.x
					z = q.y
				else:
					var ang := rng.randf() * TAU
					var d := sqrt(rng.randf()) * float(f["r"])
					x = float(f["c"][0]) + sin(ang) * d
					z = float(f["c"][1]) + cos(ang) * d
				var nm := _pick(WRECK_KINDS[cls], rng.randf())
				var yaw := rng.randf() * TAU
				if _in_gate(hv, x, z):
					continue
				if not wx.has(nm):
					wx[nm] = []
				wx[nm].append(_ground_xf(x, z, yaw, -0.2))
	var n_w := 0
	for nm in wx:
		if wm.get(nm) == null:
			push_warning("HiveSite: %s missing in hive_wrecks.glb" % nm)
			continue
		_scatter("Wrecks_" + String(nm), wm[nm], wm.get(nm + "_far"), wx[nm], wmat, WRECK_NEAR, WRECK_FAR)
		n_w += (wx[nm] as Array).size()
	built["wrecks"] = n_w
	# The army's vehicles on the assault's ground.
	built["army"] = _army(hv.get("ops", {}), wmat) if bool(hv.get("army_dressing", true)) else 0  # (THE NAVAL HIVE: the mission's own landing force instead)
	# THE ROCKS (a zone whose hive block has "rocks": THE NAVAL HIVE): broken bedrock over the plain (HiveRocks).
	# (their stone: GPT's fractured slate, the towns' broken concrete its own; the Developer 2026-12-10, "give them proper textures")
	var rmat := ShaderMaterial.new()
	rmat.shader = ROCK_MAT
	rmat.set_shader_parameter("tex", load("res://assets/terrain/hive_rock.png"))
	rmat.set_shader_parameter("tex_n", load("res://assets/terrain/hive_rock_n.png"))
	rmat.set_shader_parameter("tex_mean", Vector3(0.1227, 0.1352, 0.1481))  # (tools/make_hive_rock_tile.py prints it)
	rmat.set_shader_parameter("hue", 0.8)
	rmat.set_shader_parameter("gain", 1.6)  # (as light as the slate ground round them)
	_mats.append(rmat)
	var cmat := ShaderMaterial.new()
	cmat.shader = ROCK_MAT
	cmat.set_shader_parameter("tex", load("res://assets/terrain/painterly_concrete.png"))
	cmat.set_shader_parameter("tex_n", load("res://assets/terrain/hive_rock_n.png"))
	cmat.set_shader_parameter("tex_mean", Vector3(0.2754, 0.2653, 0.2334))
	cmat.set_shader_parameter("bump", 0.4)
	_mats.append(cmat)
	rocks = HiveRocks.attach(self, hv, rmat, cmat)
	if rocks != null:
		for h in _hard:
			rocks.add_box(h[0], h[1], h[2])
	elif not _hard.is_empty():
		push_warning("HiveSite: no HiveRocks on this zone: the drift choke and the burrows aren't hard")
	_update_scatters(true)
	LogBatch.out("HIVE SITE: monument at %.0f, %.0f (floor %.0f m), %d gates, %d wrecks, %d army vehicles, %d scatter draws, in %.1f ms" % [c.x, c.z, c.y, n_g, n_w,
		built["army"], _scatters.size() * 2, (Time.get_ticks_usec() - t0) / 1000.0])


## The loose rocks' stone for a mouth's own mesh: m metres a tile (bigger on a bigger face), gain its lightness.
func _mouth_stone(m: float, gain: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ROCK_MAT
	mat.set_shader_parameter("tex", load("res://assets/terrain/hive_rock.png"))
	mat.set_shader_parameter("tex_n", load("res://assets/terrain/hive_rock_n.png"))
	mat.set_shader_parameter("tex_mean", Vector3(0.1227, 0.1352, 0.1481))
	mat.set_shader_parameter("hue", 0.8)
	mat.set_shader_parameter("tex_m", m)
	mat.set_shader_parameter("gain", gain)
	_mats.append(mat)
	return mat


## The army's dressing: vehicles parked in rows on the staging pads, guns in a line on the battery pads (pointing at
## the Hive, elevated), tanks and IFVs round each firebase's berm.
func _army(ops: Dictionary, mat: Material) -> int:
	if ops.is_empty():
		return 0
	var c := Vector2(float(Terrain.zone_data["hive"]["c"][0]), float(Terrain.zone_data["hive"]["c"][1]))
	var parts := {}  # "<kind>_<part>" -> [Transform3D]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var n := 0
	var place := func(kind: String, x: float, z: float, yaw: float, elev: float) -> void:
		var xf := _ground_xf(x, z, yaw, 0.0)
		var d := AllyMeshes.build(kind)
		if d.is_empty() or d.get("hull") == null:
			return
		for part in ["hull", "turret", "gun"]:
			if d.get(part) == null:
				continue
			var pxf := xf
			if part != "hull":
				pxf = pxf * Transform3D(Basis(), d["turret_at"])
			if part == "gun":
				pxf = pxf * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(elev)), d["gun_at"])
			var key: String = kind + "_" + part
			if not parts.has(key):
				parts[key] = [d[part], d.get(part + "_far"), []]
			parts[key][2].append(pxf)
	for s in ops.get("staging", []):
		var sc := Vector2(float(s["c"][0]), float(s["c"][1]))
		var hx := float(s["half"][0])
		var hz := float(s["half"][1])
		var long_x := hx > hz
		var to_hive := (c - sc).normalized()
		var yaw := atan2(-to_hive.x, -to_hive.y)  # (the vehicles' -z front toward the Hive)
		# Vehicle parks: blocks of a unit's vehicles in tight rows (15 m apart, 22 m between rows), along the pad's
		# long axis; tanks and IFVs in front (toward the Hive), the trucks and launchers behind.
		var blocks := 5
		var cols := 7
		var rows := 4
		var fwd := Vector2(to_hive.x, to_hive.y)
		var along := Vector2(1, 0) if long_x else Vector2(0, 1)
		var span := (hx if long_x else hz) * 1.6
		for bl in blocks:
			var bc := sc + along * ((bl + 0.5) / blocks - 0.5) * span
			for rw in rows:
				var kind: String = ["mbt", "ifv", "truck", "mlrs" if bl % 2 == 0 else "jeep"][rw]
				for k in cols:
					var off := along * ((k - (cols - 1) * 0.5) * 15.0) + fwd * ((1.5 - rw) * 22.0)
					off += Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
					place.call(kind, bc.x + off.x, bc.y + off.y, yaw + rng.randf_range(-0.04, 0.04), 0.0)
					n += 1
	for s in ops.get("artillery", []):
		var sc := Vector2(float(s["c"][0]), float(s["c"][1]))
		var hx := float(s["half"][0])
		var hz := float(s["half"][1])
		var to_hive := (c - sc).normalized()
		var yaw := atan2(-to_hive.x, -to_hive.y)
		var guns := int(s.get("guns", 6))
		var kind := "spg" if String(s["id"]).ends_with("1") else ("howitzer" if String(s["id"]).ends_with("2") else "mlrs")
		for k in guns:
			var u := (k + 0.5) / guns * 2.0 - 1.0
			var off := Vector2(u * hx * 0.85, 0.0) if hx > hz else Vector2(0.0, u * hz * 0.85)
			place.call(kind, sc.x + off.x, sc.y + off.y, yaw, 32.0)
			n += 1
		place.call("truck", sc.x + (hz if hx > hz else hx) * 0.5, sc.y + (hz if hx > hz else hx) * 0.6, yaw + 1.2, 0.0)
		n += 1
	for f in ops.get("firebases", []):
		var fc := Vector2(float(f["c"][0]), float(f["c"][1]))
		var r := float(f["r"]) * 0.78
		var to_hive := (c - fc).normalized()
		var yaw := atan2(-to_hive.x, -to_hive.y)
		for k in 6:
			var a := k / 6.0 * TAU + 0.3
			var kind := "mbt" if k % 2 == 0 else "ifv"
			place.call(kind, fc.x + sin(a) * r, fc.y + cos(a) * r, yaw + rng.randf_range(-0.3, 0.3), 0.0)
			n += 1
		for k in 2:
			place.call("howitzer", fc.x + (k - 0.5) * 30.0, fc.y + 10.0, yaw, 28.0)
			n += 1
	for key in parts:
		var e: Array = parts[key]
		_scatter("Army_" + String(key), e[0], e[1], e[2], mat, ARMY_NEAR, ARMY_FAR)
	return n


## A transform standing on the ground at (x, z), yawed, leant to the slope there (a 16 m footprint), dropped dy.
func _ground_xf(x: float, z: float, yaw: float, dy: float) -> Transform3D:
	var e := 8.0
	var nrm := Vector3(Terrain.height(x - e, z) - Terrain.height(x + e, z), 2.0 * e, Terrain.height(x, z - e) - Terrain.height(x, z + e)).normalized()
	var b := Basis(Vector3.UP, yaw)
	var tilt := Vector3.UP.cross(nrm)
	if tilt.length() > 1e-4:
		b = Basis(tilt.normalized(), Vector3.UP.angle_to(nrm)) * b
	return Transform3D(b, Vector3(x, Terrain.height(x, z) + dy, z))


func _pick(table: Array, t: float) -> String:
	var acc := 0.0
	for e in table:
		acc += float(e[1])
		if t <= acc:
			return String(e[0])
	return String(table[-1][0])


## A Scatter: a near and a far MultiMesh over the same instances (near within near_r of the camera, far within
## far_r, nothing past it), re-sorted by _update_scatters.
func _scatter(nm: String, near: Mesh, far: Mesh, xfs: Array, mat: Material, near_r: float, far_r: float) -> void:
	var pos := PackedVector2Array()
	var rows := PackedFloat32Array()
	for xf: Transform3D in xfs:  # (the MultiMesh buffer's rows, once: 3 x 4, row-major)
		var b := xf.basis
		pos.append(Vector2(xf.origin.x, xf.origin.z))
		rows.append_array([b.x.x, b.y.x, b.z.x, xf.origin.x, b.x.y, b.y.y, b.z.y, xf.origin.y, b.x.z, b.y.z, b.z.z, xf.origin.z])
	var sc := {"pos": pos, "rows": rows, "near_r": near_r, "far_r": far_r, "mm": []}
	for k in 2:
		var me: Mesh = near if k == 0 else (far if far != null else near)
		var mmesh := MultiMesh.new()
		mmesh.transform_format = MultiMesh.TRANSFORM_3D
		mmesh.mesh = me
		mmesh.instance_count = xfs.size()
		mmesh.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.name = nm + ("_far" if k == 1 else "")
		mmi.multimesh = mmesh
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (re-sorted from _process: never interpolated)
		mmi.custom_aabb = AABB(Vector3(-17000, -500, -17000), Vector3(34000, 3000, 34000))  # (the lists change: never culled wrong)
		add_child(mmi)
		sc["mm"].append(mmesh)
	_scatters.append(sc)


func _update_scatters(force := false) -> void:
	# Round every camera looking at this world (the cockpit's, the chase view's: each its own viewport).
	_cams_t -= 0.25
	if _cams_t <= 0.0 or force:
		_cams_t = 4.0
		_cams.clear()
		for n in get_tree().root.find_children("*", "Camera3D", true, false):
			var cam := n as Camera3D
			if cam.get_world_3d() == get_world_3d():
				_cams.append(cam)
	var cps: Array[Vector3] = []
	for c in _cams:  # (untyped: a camera freed since the last look, the death cam's, can't be assigned to a typed loop variable)
		if is_instance_valid(c) and (c as Camera3D).is_current() and (c as Camera3D).is_visible_in_tree():
			cps.append(to_local((c as Camera3D).global_position))
	if cps.is_empty():
		var vc := get_viewport().get_camera_3d() if get_viewport() != null else null
		cps.append(to_local(vc.global_position) if vc != null else Vector3(0, 0, 1.0e6))
	# Only when a camera has moved RESORT_STEP m since the last sort (most ticks: nothing to do).
	if not force and cps.size() == _sorted_at.size():
		var moved := false
		for i in cps.size():
			if Vector2(cps[i].x - _sorted_at[i].x, cps[i].z - _sorted_at[i].z).length() > RESORT_STEP:
				moved = true
		if not moved:
			return
	_sorted_at = cps.duplicate()
	var t0 := Time.get_ticks_usec()
	var tot_n := 0
	var tot_f := 0
	for sc in _scatters:
		var pos: PackedVector2Array = sc["pos"]
		var rows: PackedFloat32Array = sc["rows"]
		var nr2: float = sc["near_r"] * sc["near_r"]
		var fr2: float = sc["far_r"] * sc["far_r"]
		var bn := PackedFloat32Array()
		var bf := PackedFloat32Array()
		var nn := 0
		var nf := 0
		for i in pos.size():
			var d2 := 1.0e18
			for cp in cps:
				d2 = minf(d2, Vector2(pos[i].x - cp.x, pos[i].y - cp.z).length_squared())
			if d2 > fr2:
				continue
			if d2 <= nr2:
				bn.append_array(rows.slice(i * 12, i * 12 + 12))
				nn += 1
			else:
				bf.append_array(rows.slice(i * 12, i * 12 + 12))
				nf += 1
		var n_all := pos.size() * 12
		bn.resize(n_all)
		bf.resize(n_all)
		var mm: Array = sc["mm"]
		(mm[0] as MultiMesh).buffer = bn
		(mm[0] as MultiMesh).visible_instance_count = nn
		(mm[1] as MultiMesh).buffer = bf
		(mm[1] as MultiMesh).visible_instance_count = nf
		tot_n += nn
		tot_f += nf
	if force or (_log_t >= 0.0 and Time.get_ticks_msec() > _log_t):
		_log_t = -1.0 if not force else Time.get_ticks_msec() + 6000.0
		LogBatch.out("HIVE SCATTER %d cameras: %d near, %d far drawn, sorted in %.2f ms" % [cps.size(), tot_n, tot_f, (Time.get_ticks_usec() - t0) / 1000.0])


func _process(dt: float) -> void:
	_scatter_t -= dt
	if _scatter_t <= 0.0:
		_scatter_t = 0.25
		_update_scatters()
	_fog_t -= dt
	if _fog_t > 0.0:
		return
	_fog_t = 0.5
	var env: Environment = get_world_3d().environment if get_world_3d() != null else null
	if env == null:
		var vp := get_viewport()
		env = vp.world_3d.environment if vp != null and vp.world_3d != null else null
	if env == null or not env.fog_enabled:
		return
	for m in _mats:
		m.set_shader_parameter("fog_col", env.fog_light_color)
		m.set_shader_parameter("fog_density", env.fog_density)


## A mesh's rotation.y putting its +z along the flat direction out.
const CAVERN_KIT := "res://assets/hive/drift_cavern_kit.glb"
const TRUNK_SHADER := preload("res://shaders/hive_trunk.gdshader")
const TUNNEL_DETAIL := preload("res://assets/hive/tex/tunnel_detail.png")
const CAVERN_DEPTH := 0.12  # (the trunk shader's depth: 0 bare rock at a gate .. 1 the heart; a drift, near the surface: a touch)


## The drift cavern's pieces drawn as the trunk's (HiveTunnels._trunk_surfaces): each surface's Meshy texture on the trunk shader,
## the props' cores their own rock, the throat black; lod0 near, lod1 out to GATE_FAR (the names: kit0_ / kit1_, pillar0_ /
## pillar1_, throat0 / throat1).
func _cavern_kit_surfaces(kit: Node) -> void:
	for n in kit.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		var lod := 1 if (nm.begins_with("kit1") or nm.begins_with("pillar1") or nm.begins_with("throat1")) else 0
		mi.visibility_range_begin = 0.0 if lod == 0 else CAVERN_NEAR
		mi.visibility_range_end = CAVERN_NEAR if lod == 0 else GATE_FAR
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_instance_shader_parameter(&"big_k", CAVERN_DEPTH)
		var me := mi.mesh
		var tex: Texture2D = null
		for si in me.get_surface_count():
			var t0 := me.surface_get_material(si) as BaseMaterial3D
			if t0 != null and t0.albedo_texture != null:
				tex = t0.albedo_texture
		for si in me.get_surface_count():
			var sm := me.surface_get_material(si) as BaseMaterial3D
			if sm == null:
				continue
			if sm.resource_name == "burrow_throat":
				var dark := StandardMaterial3D.new()
				dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				dark.albedo_color = Color.BLACK
				dark.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.set_surface_override_material(si, dark)
				continue
			var mat := ShaderMaterial.new()
			mat.shader = TRUNK_SHADER
			if sm.albedo_texture != null:
				mat.set_shader_parameter(&"albedo_tex", sm.albedo_texture)
				if sm.normal_texture != null:
					mat.set_shader_parameter(&"normal_tex", sm.normal_texture)
			else:
				mat.set_shader_parameter(&"core", true)  # (a prop's solid core: its own rock)
				mat.set_shader_parameter(&"albedo_tex", tex)
			mat.set_shader_parameter(&"detail", TUNNEL_DETAIL)
			mi.set_surface_override_material(si, mat)


## A model's piece boxes (PIECE_BOXES[key]) into _hard, the model at `at` turned yaw.
func _hard_pieces(key: String, at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	for p in _pieces.get(key, []):
		_hard.append([at + b * Vector3(p[0], p[1], p[2]), Vector3(p[3], p[4], p[5]), yaw + float(p[6])])


static func mi_yaw(out: Vector2) -> float:
	return atan2(out.x, out.y)


func _in_gate(hv: Dictionary, x: float, z: float) -> bool:
	for b in hv.get("burrows", []):
		if Vector2(x, z).distance_to(Vector2(float(b["c"][0]), float(b["c"][1]))) < 60.0:
			return true
	for g in hv["gates"]:
		var kp := gate_keep(hv, g, 1.6)
		if Vector2(x, z).distance_to(kp[0]) < float(kp[1]):
			return true
	return false


## Every mesh in a .glb by its node's name.
func _meshes(path: String) -> Dictionary:
	var out := {}
	var ps := load(path) as PackedScene
	if ps == null:
		push_error("HiveSite: can't load %s" % path)
		return out
	var root := ps.instantiate()
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			out[String(n.name)] = (n as MeshInstance3D).mesh
		stack.append_array(n.get_children())
	root.free()
	return out
