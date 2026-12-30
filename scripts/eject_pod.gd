class_name EjectPod
extends Node3D
## EJECTION v2 (the Developer 2026-10-22, docs/cockpit_access_eject_rescue.md 2b): the cockpit block leaves through the
## BACK of the torso. The pack's centre (k89_torso.py's "door", MechModel.back_door) is blown off by its charge frame,
## the block is rammed back out along its rails, its solid motor burns for a second and throws it on a LOW, FLAT arc
## (apex APEX m over the ground at the machine's feet, under the Laser-class ceiling's reach as far as it can be), a
## drogue streams to steady it, and the airbags fire just before the ground. A full burn lands RANGE m behind the
## machine: always outside the self-destruct's 75 m (LastResort.SD_RADIUS). Only a damaged eject lands short: a
## partial burn (the machine's back breached) or the ground in the way.
##
## Two halves:
##   * the flight (static, no node): plan() at the J, state() its position and velocity at any time after it. Exact,
##     frame-rate free: PilotMech._pod_step (the player) and Wingman._update_out (the AI) fly it; the other machines
##     see it through the pilot's network position (RemotePilot).
##   * the picture (this node): the block (tools/blender/k89_pod.py -> assets/tsf/k89/k89_pod.glb, the same 1.6 x 1.5 x
##     2.2 m as the boarding block), the motor's plume, smoke, the drogue, the airbags, the landing's bounce. Its owner
##     only moves it (position, in its parent's frame: world_root, game coordinates) and sets `landed`; it times its
##     own beats from `t` (seconds since the J) and emits `beat` for each (the player's cockpit hangs its kicks,
##     sounds and the fault screens on them: LastResort).

signal beat(name: String)

# --- the timeline (s from the J) ---
const T_DOOR := 0.15  # the door's charge frame fires: BANG, the door spins away
const T_RAM := 0.30  # the rail locks blow: the gas ram shoves the block back along its rails
const T_MOTOR := 0.60  # clear of the hull: the solid motor lights
const BURN := 1.0  # s of motor
const T_DROGUE := 1.75  # burn-out and a beat: the drogue snaps open
const RAM_LEN := 4.3  # m along the rails: the block's front clears the pack's back (k89_torso.py: block z -1.4 .. pack 2.85)
const RAM_DROP := 0.3  # m the rails fall over that: the block passes under the rear RCS pair (k89_torso.py TUNNEL_Y 1.95 .. 3.44)
const APEX := 17.0  # m over the ground at the machine's feet (the Developer: 15-20 m, under the laser ceiling)
const RANGE := 90.0  # m behind the machine on a full burn (85-95: SD_RADIUS 75 + a margin)
const REST_H := 1.15  # the block's middle over the ground, sat on its airbags
const G := 11.0  # (PilotMech.G)
const BAGS_AGL := 4.5  # the airbags fire this high (the block's middle over the ground), coming down
const LOW_START := 6.0  # m: a block starting this low (a machine down) rams out level, never down (plan)
## Where the block sits in the hull's frame (feet at the origin, -z ahead): MechModel's BLOCK_SHUT in the torso
## (0, 3.0, -0.3), the torso 0.6 over the hips, the hips at HIP_HEIGHT. Used when there's no model to read it from.
static func block_local() -> Vector3:
	return Vector3(0, MechModel.HIP_HEIGHT + 0.6 + 3.0, -0.3)


## The flight, fixed at the J. start: the block's middle in the hull (game coordinates); rails: the block frame's
## basis (its +z is back along the rails, out through the door); feet: the machine's feet; back: the flat direction
## it flies (behind the machine); burn: 1 a full burn, less for a damaged motor (lands short).
static func plan(start: Vector3, rails: Basis, feet: Vector3, back: Vector3, burn := 1.0) -> Dictionary:
	var e := (rails.z.normalized() * RAM_LEN - rails.y.normalized() * RAM_DROP)
	var ram_len := e.length()
	e /= ram_len
	if e.y < -0.15:  # (lying on its back: the rails point into the ground; the block skids out along it)
		e = Vector3(e.x, -0.15, e.z).normalized()
	if e.y < 0.0 and start.y - _floor(start) < LOW_START:
		# (a machine down on its side or its front, the block a few metres off the dirt: the ram shoved it down into
		# the ground before the motor lit and it "landed" 5-8 m from the hull, among whatever had the machine down:
		# the Developer's LASERJAGD report 2026-10-25 #5, "she ejected but also got eaten". It skids out level.)
		var lv := Vector3(e.x, 0.0, e.z)
		e = lv.normalized() if lv.length() > 0.1 else (Vector3(back.x, 0.0, back.z).normalized() if Vector2(back.x, back.z).length() > 0.1 else Vector3.BACK)
	back = Vector3(back.x, 0.0, back.z)
	if back.length() < 0.1:
		back = Vector3(e.x, 0.0, e.z)
	back = back.normalized() if back.length() > 0.01 else Vector3.BACK
	if HiveSpireShape.current != null:
		back = HiveSpireShape.current.open_way(feet + Vector3(0, 10.0, 0), back, RANGE + 15.0)  # (not into a Hive's spire, 2026-12-24)
	var ram_t := T_MOTOR - T_RAM
	var a_ram := 2.0 * ram_len / (ram_t * ram_t)
	var p0 := start + e * ram_len
	var v0 := e * a_ram * ram_t
	var rng := RANGE
	if Terrain.interior != null:
		var way := _way_inside(feet, back)
		back = way[0]
		rng = way[1]
	var gf := _floor(feet)
	var land_at := Vector3(feet.x, 0.0, feet.z) + back * rng
	var gl := _floor(Vector3(land_at.x, feet.y + WAY_UP, land_at.z))
	var top := maxf(maxf(gf, gl) + APEX, p0.y + 2.0)
	if Terrain.interior != null:
		var roof: Vector3 = Terrain.interior.ray(p0, p0 + Vector3.UP * 60.0)
		if roof.is_finite():
			top = clampf(top, p0.y + 0.5, maxf(roof.y - 3.0, p0.y + 0.5))  # (a low bore: under its roof)
	# The motor's thrust: vertical first (the apex at `top`), then along `back` (down at land_at's ground), and it
	# kills the ram's sideways drift (a machine lying on its side shoves the block out sideways).
	var tb := BURN
	var qa := tb * tb / (2.0 * G)
	var qb := 0.5 * tb * tb + v0.y * tb / G
	var qc := p0.y + v0.y * tb + v0.y * v0.y / (2.0 * G) - top
	var k := (-qb + sqrt(maxf(qb * qb - 4.0 * qa * qc, 0.0))) / (2.0 * qa)  # net vertical acceleration in the burn
	var ay := (k + G) * burn - G
	var pby := p0.y + v0.y * tb + 0.5 * ay * tb * tb
	var vby := v0.y + ay * tb
	var floor_y := gl + REST_H
	var tf := (vby + sqrt(maxf(vby * vby + 2.0 * G * (pby - floor_y), 0.0))) / G
	var flat_p0 := Vector3(p0.x, 0.0, p0.z)
	var d := (land_at - flat_p0).dot(back)
	var v0h := v0.dot(back)
	var ah := (d - v0h * (tb + tf)) / (0.5 * tb * tb + tb * tf) * burn
	var v0_side := Vector3(v0.x, 0.0, v0.z) - back * v0h
	var acc := back * ah - v0_side / tb + Vector3(0, ay, 0)
	var pb := p0 + v0 * tb + 0.5 * acc * tb * tb
	var vb := v0 + acc * tb
	return {"start": start, "e": e, "a_ram": a_ram, "p0": p0, "v0": v0, "acc": acc, "pb": pb, "vb": vb, "back": back,
		"feet": feet, "burn": burn, "rails": rails}


## [position, velocity, felt acceleration (world, gravity's 1 g taken off: the seat's push)] at t s after the J.
static func state(pl: Dictionary, t: float) -> Array:
	var g := Vector3(0, -G, 0)
	if t < T_RAM:
		return [pl["start"], Vector3.ZERO, Vector3.ZERO]
	if t < T_MOTOR:
		var u := t - T_RAM
		var a: float = pl["a_ram"]
		var e: Vector3 = pl["e"]
		return [(pl["start"] as Vector3) + e * 0.5 * a * u * u, e * a * u, e * a]
	if t < T_MOTOR + BURN:
		var u := t - T_MOTOR
		var acc: Vector3 = pl["acc"]
		return [(pl["p0"] as Vector3) + (pl["v0"] as Vector3) * u + 0.5 * acc * u * u, (pl["v0"] as Vector3) + acc * u, acc - g]
	var u2 := t - T_MOTOR - BURN
	return [(pl["pb"] as Vector3) + (pl["vb"] as Vector3) * u2 + 0.5 * g * u2 * u2, (pl["vb"] as Vector3) + g * u2, Vector3.ZERO]


## The ground under p: the heightmap's, or inside a Hive the floor of the level p is on. (Hive review 2026-12-26: the heightmap
## there is a bed far under the rock, and every pod sank through the floor to it.)
static func _floor(p: Vector3) -> float:
	return Terrain.ground(p)  # (THE SEAWALL's walkway, decks and roofs too: a pod off the wall's top sank into the concrete, a player's report on 0.7.13, NDIV-8Q)


const WAY_UP := 10.0  # m over the feet: the height the way out is looked along
const WAY_OFF := 12.0  # m short of the rock it comes down

## Inside a Hive: [the flat direction, m]: straight back if RANGE is clear of rock, else the clear way nearest it, else the longest.
static func _way_inside(feet: Vector3, back: Vector3) -> Array:
	var from := feet + Vector3.UP * WAY_UP
	var best := back
	var far := 0.0
	for k in 16:
		var d := back.rotated(Vector3.UP, (float((k + 1) >> 1) * (1.0 if k & 1 else -1.0)) * TAU / 16.0)
		var hit: Vector3 = Terrain.interior.ray(from, from + d * (RANGE + WAY_OFF))
		if not hit.is_finite():
			return [d, RANGE]
		var clear := from.distance_to(hit) - WAY_OFF
		if clear > far:
			far = clear
			best = d
	return [best, far]


## The flight's own landing test (after the ram has started: the block in the hull never "lands").
static func down(pos: Vector3, t: float) -> bool:
	return t > T_RAM + 0.05 and pos.y <= _floor(pos) + REST_H


# --- the picture ---------------------------------------------------------------------------------------------

const POD_GLB := "res://assets/tsf/k89/k89_pod.glb"
## The paint: one baked atlas (tools/blender/k89_pod_bake.py: GPT's armour, rescue orange and scorch tiles, crisp
## stencils, AO), the glb's meshes "pod" / "bags" / "chute" carrying its UVs. Without it (k89_pod.py's own glb,
## objects "<part>_<colour>"), the colours below as vertex colours.
const POD_TEX := "res://assets/tsf/k89/k89_pod_albedo.png"
const COLS := {"fr": Color(0.2, 0.21, 0.23), "dk": Color(0.12, 0.15, 0.24), "groove": Color(0.08, 0.08, 0.09),
	"hazard": Color(0.95, 0.72, 0.1), "red": Color(0.75, 0.08, 0.06), "lens": Color(0.1, 0.25, 0.3),
	"bag": Color(0.74, 0.68, 0.52), "chute": Color(0.95, 0.42, 0.08), "chute2": Color(0.92, 0.9, 0.86), "line": Color(0.85, 0.85, 0.8),
	"band": Color(0.9, 0.35, 0.08), "scorch": Color(0.15, 0.13, 0.12)}
const NOZZLE := Vector3(0, -1.08, -0.22)  # the motor's mouth (k89_pod.py), pointing NOZZLE_DIR
const NOZZLE_DIR := Vector3(0, -0.55, -0.83)
const RISER := Vector3(0, 0.8, -1.02)  # the drogue's mount (the lid's front lip: it trails the block)
const CAM_MOUNT := Vector3(0.3, 0.4, 1.12)  # the emergency camera's lens (sunk in the tail face, upper right)
const BAG_PIVOT := Vector3(0, -0.75, 0)
static var _meshes := {}  # part -> ArrayMesh
static var _mat: StandardMaterial3D
static var _plume_mat: StandardMaterial3D
static var _spark_mat: StandardMaterial3D

var t := 0.0  # s since the J (the owner may set it; it runs on by itself)
var landed := false  # the owner's: sat on the ground
var inside := false  # the player's own pod: the world sounds are LastResort's (in the cockpit), not ours
var body: Node3D  # the block (its bounce, its sway)
var bags: Node3D
var chute: Node3D
var plume: MeshInstance3D
var _light: OmniLight3D
var _trail_t := 0.0
var _rails := Basis()  # the block's basis in the hull at the J (the ram keeps it)
var _vel := Vector3.ZERO
var _last := Vector3.INF
var _land_t := -1.0
var _bag_k := 0.0
var _beats := {}
var _att := Basis()
var _jammed := false
var _held := false  # picked up off the ground (THE POD CARRY): the drogue and the bags gone


## The block alone (the flight recorder's replay, the landed pod's mesh anywhere): no fx, no beats.
static func mesh_node() -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _part_mesh("pod")
	mi.material_override = _material()
	n.add_child(mi)
	return n


## A pod to fly. rails: the block's basis in the hull (world), so the ram runs along the machine's own rails.
static func make(rails: Basis) -> EjectPod:
	var p := EjectPod.new()
	p._rails = rails.orthonormalized()
	p._att = p._rails
	return p


## The pod's meshes (built from the glb, ~28 ms) and material, for the mission's warm-up: built at the load, not
## on the frame of the first eject (a wingmate's bail cost a 42 ms frame: perf, LASERJAGD - HORDE 2026-11-18).
static func warm_items() -> Array:
	return [[_part_mesh("pod"), _material()], [_part_mesh("bags"), _material()], [_part_mesh("chute"), _material()]]


static func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		if ResourceLoader.exists(POD_TEX):
			_mat.albedo_texture = load(POD_TEX)
			_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		else:
			_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.75
		_mat.metallic = 0.25
	return _mat


## One mesh per part of the Blender build (the bake's "pod" / "bags" / "chute", their UVs on the atlas; or k89_pod.py's
## "<part>_<colour>" objects, vertex-coloured), cached.
static func _part_mesh(part: String) -> ArrayMesh:
	if _meshes.has(part):
		return _meshes[part]
	var by := {}
	if ResourceLoader.exists(POD_GLB):
		var root: Node = (load(POD_GLB) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var nm := String(mi.name)
			var cut := nm.find("_")
			var pt := nm.substr(0, cut) if cut >= 0 else nm
			var col: Color = COLS.get(nm.substr(cut + 1), Color(0.3, 0.3, 0.3)) if cut >= 0 else Color.WHITE
			if not by.has(pt):
				by[pt] = SurfaceTool.new()
				(by[pt] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
			var st: SurfaceTool = by[pt]
			var xf := mi.transform
			for si in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(si)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				if idx.is_empty():
					for j in v.size():
						idx.append(j)
				for j in idx:
					st.set_color(col)
					if not uv.is_empty():
						st.set_uv(uv[j])
					st.set_normal((xf.basis * n[j]).normalized())
					st.add_vertex(xf * v[j])
		root.free()
	for pt in by:
		_meshes[pt] = (by[pt] as SurfaceTool).commit()
	if not _meshes.has(part):  # (no build: a plain block the right size)
		var bm := BoxMesh.new()
		bm.size = Vector3(1.6, 1.5, 2.2) if part == "pod" else Vector3(0.01, 0.01, 0.01)
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bm.get_mesh_arrays())
		_meshes[part] = am
	return _meshes[part]


func _ready() -> void:
	body = Node3D.new()
	add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = _part_mesh("pod")
	mi.material_override = _material()
	body.add_child(mi)
	bags = Node3D.new()
	bags.position = BAG_PIVOT
	body.add_child(bags)
	var bmi := MeshInstance3D.new()
	bmi.mesh = _part_mesh("bags")
	bmi.material_override = _material()
	bmi.position = -BAG_PIVOT
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bags.add_child(bmi)
	bags.scale = Vector3.ONE * 0.02
	bags.visible = false
	chute = Node3D.new()
	chute.position = RISER
	body.add_child(chute)
	var cmi := MeshInstance3D.new()
	cmi.mesh = _part_mesh("chute")
	cmi.material_override = _material()
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chute.add_child(cmi)
	chute.visible = false
	# The motor: a short hard plume out of the nozzle (unshaded, additive) and its light.
	if _plume_mat == null:
		_plume_mat = StandardMaterial3D.new()
		_plume_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_plume_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_plume_mat.albedo_color = Color(1.0, 0.55, 0.18)
		_plume_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	plume = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.24
	cone.bottom_radius = 0.02
	cone.height = 1.0
	cone.radial_segments = 8
	cone.rings = 1
	plume.mesh = cone
	plume.material_override = _plume_mat
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pn := Node3D.new()
	pn.position = NOZZLE
	pn.basis = Basis(Quaternion(Vector3.DOWN, NOZZLE_DIR.normalized()))  # (the cone's -y down the nozzle)
	body.add_child(pn)
	plume.position = Vector3(0, -0.5, 0)
	pn.add_child(plume)
	pn.visible = false
	plume.set_meta("pivot", pn)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.25)
	_light.omni_range = 14.0
	_light.light_energy = 0.0
	_light.visible = false
	pn.add_child(_light)


## Owner: the charges fire but the block stays (bent rails: LastResort's jam). Only the door's beat.
func jam() -> void:
	_jammed = true


func _beat(name: String) -> void:
	if _beats.has(name):
		return
	_beats[name] = true
	beat.emit(name)
	if inside or not is_inside_tree() or Game.sfx == null or Game.player == null:
		return
	var d := global_position.distance_to(Game.to_render(Game.player.pos)) if Game.player else 0.0
	match name:
		"door":
			Game.sfx.play("shell_blast", 2.0, 0.05, d, 1.1)
			Game.sfx.play("hull_tear", -2.0, 0.05, d, 1.2)
		"ram":
			Game.sfx.play("sd_slam", 0.0, 0.05, d)
		"motor":
			Game.sfx.play("ally_rocket", 4.0, 0.05, d, 0.8)
			Game.sfx.play("jet_burst", 0.0, 0.05, d, 0.7)
		"drogue":
			Game.sfx.play("rs_chute", 0.0, 0.05, d)
		"bags":
			Game.sfx.play("tank_hiss", 2.0, 0.05, d, 0.7)
		"land":
			Game.sfx.play("ground_hit", 4.0, 0.05, d)
			Game.sfx.play("rs_canister_land", 2.0, 0.05, d, 0.8)


func _process(dt: float) -> void:
	t += dt
	var gp := (global_position + Game.origin) if is_inside_tree() else position  # (game coordinates: Terrain's)
	if _last != Vector3.INF and dt > 0.0:
		_vel = _vel.lerp((gp - _last) / dt, minf(dt * 12.0, 1.0))
	_last = gp
	if t >= T_DOOR:
		_beat("door")
	if _jammed:
		return
	if t >= T_RAM:
		_beat("ram")
	var burning := t >= T_MOTOR and t < T_MOTOR + BURN and not landed
	if t >= T_MOTOR:
		_beat("motor")
	var pn: Node3D = plume.get_meta("pivot")
	pn.visible = burning
	_light.visible = burning
	if burning:
		var f := 0.75 + 0.35 * sin(t * 61.0) * sin(t * 23.0)
		plume.scale = Vector3(f, 2.6 + 1.2 * f, f)
		plume.position = Vector3(0, -0.5 * plume.scale.y, 0)
		_light.light_energy = 3.0 * f
	# The motor's smoke trail (the game's own smoke puffs: Bombing's pooled fx), thinning after burn-out.
	if t >= T_MOTOR and not landed and t < T_MOTOR + BURN + 1.4 and Game.bombing != null and is_inside_tree():
		_trail_t -= dt
		if _trail_t <= 0.0:
			_trail_t = 0.045 if burning else 0.12
			var at := gp + global_basis * NOZZLE
			Game.bombing._add_fx(Game.bombing._smoke_mat, at, 2.4 if burning else 1.6, 1.3 if burning else 0.9, 4.5, 0.5)
			if burning and randf() < 0.5:
				Game.bombing._add_fx(Game.bombing._fire_mat, at, 0.2, 0.9, 1.0, 0.0)
	if t >= T_MOTOR + BURN:
		_beat("burnout")
	# Picked up off the ground (THE POD CARRY: its owner clears `landed` again with the pod in a hand): the drogue is
	# cut away, the spent bags are gone (_grabbed), and from here the carrier places the block (PodCarry.square_up),
	# set down included: nothing of ours moves it or shows the drogue again.
	if _land_t >= 0.0 and not landed and not _held:
		_grabbed()
	# The drogue: snaps open at T_DROGUE, streams behind (along the flight), then lies down when it lands.
	if t >= T_DROGUE and not landed and not _held:
		_beat("drogue")
		chute.visible = true
		var u := clampf((t - T_DROGUE) / 0.22, 0.0, 1.0)
		var snap := u * (1.0 + 0.25 * sin(u * PI))  # (a little over and back: the snap)
		chute.scale = Vector3(lerpf(0.15, 1.0, snap), lerpf(0.15, 1.0, snap), lerpf(0.1, 1.0, u))
		chute.rotation = Vector3(0.12 * sin(t * 5.1), 0.15 * sin(t * 3.7), 0.0)
	if _held:
		return
	# Attitude: the hull's own rails through the ram, then the tail turned into the flight (the block flies back
	# first), swaying under the drogue; level on the ground.
	var ground := Terrain.height(gp.x, gp.z) if is_inside_tree() else 0.0
	var agl := gp.y - ground
	if not landed:
		if t < T_MOTOR + 0.05 or _vel.length() < 2.0:
			_att = _rails
		else:
			var fd := _vel.normalized()
			var flat := Vector3(fd.x, 0.0, fd.z)
			var want := Basis.looking_at(-fd, Vector3.UP) if flat.length() > 0.2 else _att
			var sway := 0.0 if t < T_DROGUE else exp(-(t - T_DROGUE) * 0.8)
			want = want * Basis.from_euler(Vector3(0.28 * sway * sin(t * 4.3), 0.0, 0.32 * sway * sin(t * 3.1)))
			if burning:
				want = want * Basis.from_euler(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.012)
			_att = _att.slerp(want.orthonormalized(), minf(dt * (5.0 if t < T_MOTOR + 0.4 else 3.0), 1.0)).orthonormalized()
		# The airbags: fired coming down, just before the ground.
		if t > T_DROGUE and _vel.y < 0.0 and agl < BAGS_AGL:
			_beat("bags")
	else:
		if _land_t < 0.0:
			_land_t = 0.0
			_beat("bags")
			_beat("land")
			var fl := Vector3(_att.z.x, 0.0, _att.z.z)
			if fl.length() < 0.1:
				fl = Vector3.BACK
			_att = Basis.looking_at(-fl.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, 0.05)
		_land_t += dt
	if is_inside_tree():
		global_basis = _att
	# The bags' inflation, the landing's bounce on them, and their slow deflation.
	if _beats.has("bags"):
		bags.visible = true
		_bag_k = minf(_bag_k + dt / 0.12, 1.0)
	var bounce := 0.0
	var squash := 0.0
	if _land_t >= 0.0:
		bounce = 0.55 * exp(-_land_t * 3.2) * absf(sin(_land_t * 8.5))
		squash = 0.35 * exp(-_land_t * 5.0) * absf(cos(_land_t * 8.5))
		var defl := smoothstep(2.5, 5.0, _land_t)
		bags.scale = Vector3(_bag_k * (1.0 + 0.15 * squash + 0.12 * defl), _bag_k * (1.0 - squash - 0.5 * defl), _bag_k * (1.0 + 0.12 * squash + 0.12 * defl))
		body.position = Vector3(0, bounce - 0.22 * defl, 0)
		# The drogue lies down behind it.
		var lay := smoothstep(0.0, 1.2, _land_t)
		chute.rotation = Vector3(lerpf(chute.rotation.x, -0.12, lay), 0.0, 0.0)
		chute.scale = Vector3(1.0, lerpf(1.0, 0.25, lay), lerpf(1.0, 0.85, lay)) if chute.visible else chute.scale
	else:
		bags.scale = Vector3.ONE * maxf(_bag_k, 0.02)


## Grabbed off the ground: the drogue cut away and the deflated bags torn off (both hidden); the body sat level in the hand.
func _grabbed() -> void:
	_held = true
	bags.visible = false
	body.position = Vector3.ZERO
	chute.visible = false  # (cut and gone: lying where it was it stood up in mid-air, with the block no longer under it)


## THE CLINGERS ON THE BLOCK (the Developer's playtest 2026-11-27 #4: "solder jumepd on the ejected pod and disappeared visually"):
## a BETA that latched onto a landed pod was only a count (LastResort.pod_clingers, gnawing at its armour): the swarm stops drawing a
## latched one (the machine's model draws it, MechModel.set_clingers) and the pod drew none. Now on the block as on a hull: the
## clingers' own mesh and eating cycle, flat on its lid and hooked over its two sides (Swarm.POD_CLING_MAX of them at most).
## [the place on the block's skin, the skin's way out, the way the clinger faces along it]
const CLING_AT := [[Vector3(0.0, 0.75, 0.1), Vector3(0, 1, 0), Vector3(0, 0, -1)],
	[Vector3(-0.8, 0.2, 0.25), Vector3(-1, 0.4, 0), Vector3(0, 1, 0)],
	[Vector3(0.8, 0.2, -0.25), Vector3(1, 0.4, 0), Vector3(0, 1, 0)]]
var _clingers: Array[MeshInstance3D] = []


## n on the block (the owner's: main's _on_latched for the player's own pod); seeds: each one's own looks (Swarm.latched_seeds).
func set_clingers(n: int, seeds := PackedFloat32Array()) -> void:
	if body == null:
		return
	n = clampi(n, 0, CLING_AT.size())
	while _clingers.size() > n:
		_clingers.pop_back().queue_free()
	if n > 0 and MechModel._cling_mesh == null:
		MechModel._cling_mesh = BetaMeshes.tank()
	while _clingers.size() < n:
		var i := _clingers.size()
		var e: Array = CLING_AT[i]
		var up := (e[1] as Vector3).normalized()
		var fr := (e[2] as Vector3).slide(up).normalized()
		var mi := MeshInstance3D.new()
		mi.mesh = MechModel._cling_mesh
		mi.material_override = BetaMeshes.chew_mat(i * 5 + 3, BetaMeshes.CLING_FLAT)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# (the hold's plate CLING_HULL_Y under the clinger's origin, at the drawn size: MechModel.CLING_AT's way)
		mi.transform = Transform3D(Basis(up.cross(-fr), up, -fr).scaled(Vector3.ONE * MechModel.CLING_SCALE),
			(e[0] as Vector3) - up * BetaMeshes.CLING_HULL_Y * MechModel.CLING_SCALE)
		body.add_child(mi)
		_clingers.append(mi)
	for i in n:
		_clingers[i].set_instance_shader_parameter("solo_w", seeds[i] if i < seeds.size() else 0.0)


## World point of the pod's emergency camera, and the way it looks (the player's corner feed: PodFeed).
func cam_xform() -> Transform3D:
	var b := global_basis
	return Transform3D(b, global_transform * CAM_MOUNT)


# --- the door's blast and its debris -------------------------------------------------------------------------

## The charge frame firing round the door at `at` (world, in `parent`'s frame), blowing out along `out`: a flash, a
## spray of sparks, a puff, and the opening smoking for a few seconds (the smoke: the game's pooled puffs, Bombing). It
## frees itself.
static func burst(parent: Node3D, at: Vector3, out: Vector3) -> void:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.75, 0.45)
	fl.omni_range = 18.0
	fl.light_energy = 6.0
	n.add_child(fl)
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.albedo_color = Color(1.0, 0.8, 0.35)
		_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var sp := CPUParticles3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.06, 0.06, 0.35)
	bx.material = _spark_mat
	sp.mesh = bx
	sp.amount = 48
	sp.lifetime = 0.9
	sp.one_shot = true
	sp.explosiveness = 0.95
	sp.local_coords = false
	sp.direction = out.normalized() if out.length() > 0.01 else Vector3.BACK
	sp.spread = 70.0
	sp.initial_velocity_min = 8.0
	sp.initial_velocity_max = 22.0
	sp.gravity = Vector3(0, -11, 0)
	sp.particle_flag_align_y = true
	n.add_child(sp)
	sp.emitting = true
	# The puff and the opening smoking a while (the game's pooled smoke: Bombing; game coordinates = parent's frame).
	var bmb = Game.bombing
	if bmb != null:
		var d := out.normalized() if out.length() > 0.01 else Vector3.BACK
		for i in 7:
			bmb._add_fx(bmb._smoke_mat, at + d * randf_range(0.5, 4.0) + Vector3(randf_range(-1, 1), randf_range(-0.5, 1.5), randf_range(-1, 1)),
				randf_range(2.5, 4.0), randf_range(1.6, 2.6), 3.5, 1.0)
		for i in 3:
			bmb._add_fx(bmb._fire_mat, at + d * randf_range(0.3, 1.5), 0.25, randf_range(1.2, 2.0), 3.0, 0.0)
	var tw := n.create_tween()
	tw.tween_property(fl, "light_energy", 0.0, 0.25)
	tw.tween_interval(1.5)
	tw.tween_callback(n.queue_free)
	if bmb != null:
		# (the opening keeps smoking: a thin wisp every 0.3 s for 4 s)
		_wisp(parent, at, 13)


static func _wisp(parent: Node3D, at: Vector3, left: int) -> void:
	if left <= 0 or not is_instance_valid(parent) or Game.bombing == null:
		return
	Game.bombing._add_fx(Game.bombing._smoke_mat, at + Vector3(randf_range(-0.4, 0.4), 0.3, randf_range(-0.4, 0.4)), 3.0, 1.1, 3.0, 1.6)
	# (a weakref, not the node: the world freed before the next wisp (back to base) printed "Lambda capture at index 0
	# was freed", list item 76)
	var ref: WeakRef = weakref(parent)
	parent.get_tree().create_timer(0.3).timeout.connect(func() -> void: _wisp(ref.get_ref() as Node3D, at, left - 1))


## A blown-off piece (the eject door): thrown, tumbling, down on the ground where it lands, then still. Cosmetic.
class Debris extends Node3D:
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO  # axis * rad/s
	var resting := false
	var half := 0.35  # its half thickness over the ground at rest
	var _bounced := false

	func _process(dt: float) -> void:
		if resting:
			return
		vel.y -= EjectPod.G * dt
		vel *= 1.0 - 0.15 * dt
		position += vel * dt
		if spin.length() > 0.001:
			basis = (Basis(spin.normalized(), spin.length() * dt) * basis).orthonormalized()
		var gy := Terrain.height(position.x, position.z) + half
		if position.y <= gy:
			position.y = gy
			if not _bounced and vel.length() > 6.0:
				_bounced = true
				vel = Vector3(vel.x * 0.45, absf(vel.y) * 0.3, vel.z * 0.45)
				spin *= 0.5
				if Game.sfx and Game.player:
					Game.sfx.play("hull_bang", 0.0, 0.05, global_position.distance_to(Game.to_render(Game.player.pos)))
			else:
				resting = true
				var fwd := Vector3(basis.z.x, 0.0, basis.z.z)
				if fwd.length() < 0.1:
					fwd = Vector3.BACK
				# (lies flat: its outer face up or down, whichever it was nearer)
				var up_face := 1.0 if basis.z.y >= 0.0 else -1.0
				basis = Basis.looking_at(Vector3(0, -up_face, 0), fwd.normalized()) if absf(fwd.normalized().y) < 0.99 else basis


## THE EMPTY MACHINE FALLS (the Developer 2026-11-19: "bailling out mid air leaves TSF hovering"): ejected in the air, the
## machine left behind drops with the speed it had (a little air drag on the run) to the ground. One step: [at, v, landed,
## impact m/s]. Landed hard (HULK_HARD m/s down, or HULK_SKID along): it goes over (the caller knocks the model down).
const HULK_HARD := 16.0
const HULK_SKID := 30.0
const HULK_DRAG := 0.35


static func hulk_airborne(at: Vector3) -> bool:
	return at.y > Terrain.ground(at) + 0.5


static func hulk_step(at: Vector3, v: Vector3, dt: float) -> Array:
	v.y -= G * dt
	var dk := exp(-HULK_DRAG * dt)
	v.x *= dk
	v.z *= dk
	at += v * dt
	var g := Terrain.ground(at)
	if at.y > g:
		return [at, v, false, 0.0]
	at.y = g
	return [at, Vector3.ZERO, true, -v.y]


static func hulk_hard(v: Vector3) -> bool:
	return -v.y >= HULK_HARD or Vector2(v.x, v.z).length() >= HULK_SKID


## The machine's turn about the vertical only (stood plumb, or lying: MechModel.down_active keeps the yaw).
static func yaw_basis(b: Basis) -> Basis:
	var f := -b.z
	return Basis(Vector3.UP, atan2(-f.x, -f.z))
