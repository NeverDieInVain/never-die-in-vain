class_name CarrierShip
extends Node3D
## The TSF CARRIER (2026-10-18): a carrier built for Tactical Surface Fighters, not jets. The geometry is
## Blender's (tools/blender/tsf_carrier.py -> assets/naval/tsf_carrier/tsf_carrier.glb; the concept sheet
## docs/art/concept/tsf-carrier-concept.png); this node loads it and drives its moving parts:
##   five ELEVATORS on the centreline (the lift platforms: the hangar floor <-> the flight deck),
##   ten LAUNCH PADS (port and starboard of each elevator: 01 port bow .. 10 starboard stern) with a
##   BLAST DEFLECTOR aft of each, the elevators' rotating amber BEACONS, the island's RADAR, steam at the
##   shafts, and the deck, island and hangar lights (time of day: lights_on).
## Its frame: the origin at the waterline amidships, the bow toward -Z, starboard +X (the island).
## Elevators run on their own: move_elevator(i, up) sends one (beacons, steam and its spot light on while it
## moves), elevator_k(i) / elevator_top(i) say where it is. Nothing here touches the game state: it can sit in
## any scene (the launch debug scene, scripts/carrier_scene.gd; later the missions: CarrierLaunch).
## THE 10-LIFT CARRIER (2026-11-05, the Developer: "keep the existing one, but that one isnt enough slots ... (do 10)", "no
## need for those angled jump ramp things"): CarrierShip.new("tsf_carrier10") loads tools/blender/tsf_carrier10.py's hull
## instead: ten lifts in two rows of five (LAYOUTS: port 1-5, starboard 6-10, bow to stern), one TSF a lift, the lift's
## platform its launch pad; no pads beside them and no deflectors; its hangar walkable (CarrierDeck: the floor under the
## deck, the platforms by height; CarrierStart's "free" mode walls it in). Each platform's ram (Ram_<n>) telescopes with it.
## The old ship ("tsf_carrier", the default) is unchanged. lifts[i] is lift i's centre (x, z); ELEV_Z stays the old's.

const GLB := "res://assets/naval/tsf_carrier/tsf_carrier.glb"
const GLB10 := "res://assets/naval/tsf_carrier10/tsf_carrier10.glb"
## The hulls: "lifts" the platforms' centres (x, z), "pads" launch pads (two per lift, with deflectors), "beacons" per lift,
## "walk" the hangar walkable (the floor under the deck), "hangar" [half width, z0, z1] (its walls), "ram" the
## telescoping rams, "gantry" [z offset fore of the lift, half width, depth, height] (each slot's boarding gantry),
## "lamps" the hangar lights' z, "spots" one beacon spot light per lift pair (on the centreline) or per lift.
## tools/blender/tsf_carrier.py / tsf_carrier10.py build these.
const LAYOUTS := {
	"tsf_carrier": {"glb": GLB, "lifts": [Vector2(0, -112), Vector2(0, -56), Vector2(0, 0), Vector2(0, 56), Vector2(0, 112)],
		"pads": 10, "beacons": 4, "walk": false, "ram": false, "cover": [24.0, -128.0, 150.0], "lamps": [-84.0, -28.0, 28.0, 84.0, 136.0], "spots": "lift"},
	"tsf_carrier10": {"glb": GLB10, "lifts": [Vector2(-16.5, -92), Vector2(-16.5, -46), Vector2(-16.5, 0), Vector2(-16.5, 46),
		Vector2(-16.5, 92), Vector2(16.5, -92), Vector2(16.5, -46), Vector2(16.5, 0), Vector2(16.5, 46), Vector2(16.5, 92)],
		"pads": 0, "beacons": 2, "walk": true, "ram": true, "hangar": [30.5, -108.0, 128.0], "cover": [30.5, -108.0, 128.0], "pit": 1.6,
		"gantry": [-14.6, 6.0, 3.0, 17.5], "lamps": [-69.0, -23.0, 23.0, 69.0, 116.0], "spots": "pair"},
}
const RAM_TOP := -3.0  # (tsf_carrier10.py: the ram's top under the platform's)
const DECK_Y := 32.0  # the flight deck's top (m above the waterline)
const HANGAR_Y := 6.0  # the hangar floor
const ELEV_Z := [-112.0, -56.0, 0.0, 56.0, 112.0]  # the elevators' centres, bow to stern (56 m apart: the full-sized ship, 2026-11-04)
const ELEV_HALF := 12.0  # an elevator's half size (the shaft; the platform 0.2 m less)
const PAD_X := 25.0  # the pads either side of each elevator
const BAY_DZ := 28.0  # the hangar's centre parking berths: aft of each elevator (where the second wave waits)
# The flight deck's outline (the builder's deck_outline: tools/blender/tsf_carrier.py), 360 m x 84 m: the bow's tip
# BOW_Z (half width DECK_BOW_HW) widening to DECK_W at DECK_TAPER_Z, full width to DECK_STERN_CH_Z, chamfered
# corners to DECK_STERN_HW at the transom STERN_Z. ZoneFleet.CarrierDeck walks on exactly this.
const DECK_W := 42.0
const BOW_Z := -182.0
const DECK_BOW_HW := 18.0
const DECK_TAPER_Z := -144.0
const STERN_Z := 178.0
const DECK_STERN_HW := 40.0
const DECK_STERN_CH_Z := 174.0
const ELEV_TIME := 9.0  # s the hangar floor to the deck (the default; move_elevator takes its own)
const DEFLECT_DEG := 16.0  # a deflector raised: a low ramp (was 52; tools/blender/tsf_carrier.py RAMP_DEG, its sides built to this)
const LOD_FAR := 1400.0  # m: past this only the silhouette (Ship_LOD)
const HANGAR_FAR := 700.0  # m: the hangar isn't drawn past this (it's only seen through the shafts)

var model := "tsf_carrier"
var layout: Dictionary = LAYOUTS["tsf_carrier"]
var lifts: Array = LAYOUTS["tsf_carrier"]["lifts"]  # per lift: its centre (x, z), ship frame
var elevators: Array[Node3D] = []
var rams: Array[Node3D] = []
var deflectors: Array[Node3D] = []
var beacons: Array = []  # per elevator: its four spinning reflectors
var radar: Node3D
var hangar: Node3D
var ship: Node3D
var lights_on := true:  # the deck's lamps lit (dusk / night); set_look turns them on
	set(v):
		lights_on = v
		_apply_lights()

var _k := PackedFloat32Array()  # per elevator: 0 at the hangar floor .. 1 flush with the deck
var _target := PackedFloat32Array()
var _rate := PackedFloat32Array()  # its travel per second (1 / time)
var _alarm := PackedFloat32Array()  # s the beacons keep turning (they start before it moves and stop after)
var _defl := PackedFloat32Array()  # per pad: 0 flat .. 1 raised
var _defl_t := PackedFloat32Array()
var _spin := 0.0
var _steam: Array[CPUParticles3D] = []
var _beacon_light: Array[Node3D] = []  # per spot light: its turning pivot
var _beacon_lifts: Array = []  # per spot light: the lifts it turns for
var _lamp_mat: Array[BaseMaterial3D] = []  # the lights palette's materials (emission on / off)
var _surface := {}  # glTF material -> its carrier_surface ShaderMaterial
var _lamps: Array[Light3D] = []  # the real lights (floods, hangar), on with lights_on
var _blast := {}  # pad (or -1 - elevator) -> its lift-off blast (CPUParticles3D), made on first use
var _puff_mesh: QuadMesh


func _init(p_model := "tsf_carrier") -> void:
	name = "CarrierShip"
	model = p_model if LAYOUTS.has(p_model) else "tsf_carrier"
	layout = LAYOUTS[model]
	lifts = layout["lifts"]


## The hull's layout by its model's name (the old ship's for an unknown one).
static func layout_of(p_model: String) -> Dictionary:
	return LAYOUTS.get(p_model, LAYOUTS["tsf_carrier"])


## The lift slot n (a wing slot) starts on: the old ship's five, two to a lift ((n - 1) % 5); the 10-lift's: the flight
## (slots 1-5) on the port lifts 1-5 (the side toward the beach), the second flight (OtherWing 21-24) on the starboard
## lifts 6-9; -1 for any other slot (the free lifts are an escort's).
static func slot_lift(p_model: String, slot: int) -> int:
	if p_model != "tsf_carrier10":
		return (maxi(slot, 1) - 1) % 5
	if slot >= 1 and slot <= 5:
		return slot - 1
	if slot >= OtherWing.SLOT0 and slot < OtherWing.SLOT0 + 4:
		return 5 + slot - OtherWing.SLOT0
	return -1


func _ready() -> void:
	var inst := (load(String(layout["glb"])) as PackedScene).instantiate() as Node3D
	add_child(inst)
	ship = _find(inst, "Ship")
	hangar = _find(inst, "Hangar")
	radar = _find(inst, "Radar_1")
	var lod := _find(inst, "Ship_LOD")
	for i in lifts.size():
		elevators.append(_find(inst, "Elevator_%d" % (i + 1)))
		var b: Array = []
		for k in int(layout["beacons"]):
			b.append(_find(inst, "Beacon_%d_%d" % [i + 1, k + 1]))
		beacons.append(b)
		if bool(layout["ram"]):
			rams.append(_find(inst, "Ram_%d" % (i + 1)))
	for p in int(layout["pads"]):
		deflectors.append(_find(inst, "Deflector_%d" % (p + 1)))
	_wait.resize(elevators.size())
	_k.resize(elevators.size())
	_target.resize(elevators.size())
	_rate.resize(elevators.size())
	_alarm.resize(elevators.size())
	_defl.resize(deflectors.size())
	_defl_t.resize(deflectors.size())
	for i in elevators.size():
		_rate[i] = 1.0 / ELEV_TIME
		_place_elevator(i)
	# The view ranges: the near ship and its parts to LOD_FAR (fading), the silhouette beyond; the hangar near.
	for mi in _meshes(inst):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.get_parent() == lod or mi == lod:
			mi.visibility_range_begin = LOD_FAR
			mi.visibility_range_begin_margin = 60.0
			_lod_far.append(mi)
		elif _under(mi, hangar):
			mi.visibility_range_end = HANGAR_FAR
		else:
			mi.visibility_range_end = LOD_FAR
			_lod_near.append(mi)
			mi.visibility_range_end_margin = 60.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if mi.get_parent() == ship or mi == ship:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON  # (the island's shadow across the deck at dusk)
		_fix_materials(mi)
	_build_fx()
	_apply_lights()


## The local position of elevator i's platform top (its centre) now.
## Is this world point under the ship's roof (Weather: no rain in here; the Developer 2026-11-09, "it doesnt rain in the carrier
## inside if elevator is up")? Inside the hangar's walls and under the deck, except in a lift's shaft with the platform at or below
## the point: that one's open to the sky. "cover" [half width, z0, z1]: the hangar's inside, tools/blender/tsf_carrier*.py.
func under_cover(p: Vector3) -> bool:
	var c: Array = layout["cover"]
	var lp := transform.affine_inverse() * p
	if lp.y >= DECK_Y - 2.0 or lp.y < HANGAR_Y - 3.0 or absf(lp.x) > float(c[0]) or lp.z < float(c[1]) or lp.z > float(c[2]):
		return false
	for i in lifts.size():
		var lc: Vector2 = lifts[i]
		if absf(lp.x - lc.x) < ELEV_HALF and absf(lp.z - lc.y) < ELEV_HALF:
			return elevator_top(i).y > lp.y + 1.0
	return true


func elevator_top(i: int) -> Vector3:
	var c: Vector2 = lifts[i]
	return Vector3(c.x, lerpf(HANGAR_Y, DECK_Y, _k[i]), c.y)


## 0 at the hangar floor .. 1 flush with the deck.
func elevator_k(i: int) -> float:
	return _k[i]


func elevator_moving(i: int) -> bool:
	return absf(_target[i] - _k[i]) > 1e-4


## Send elevator i up (to the deck) or down (to the hangar), taking `time` seconds for the full travel.
## The beacons start turning `warn` seconds before it moves and keep on a few seconds after.
func move_elevator(i: int, up: bool, time := ELEV_TIME, warn := 1.5) -> void:
	_target[i] = 1.0 if up else 0.0
	_rate[i] = 1.0 / maxf(time, 0.1)
	_alarm[i] = maxf(_alarm[i], 999.0)
	_wait[i] = warn


## Snap elevator i to k (0 the hangar .. 1 the deck), still.
func set_elevator(i: int, k: float) -> void:
	_k[i] = clampf(k, 0.0, 1.0)
	_target[i] = _k[i]
	_place_elevator(i)


## Pad p (0..9: 01 port bow, 02 starboard bow, ... 10 starboard stern): its centre on the deck (local).
func pad(p: int) -> Vector3:
	return Vector3(PAD_X * (-1.0 if p % 2 == 0 else 1.0), DECK_Y, ELEV_Z[p / 2])


## The hangar's scaffold bay behind elevator i (the floor, local).
func bay(i: int) -> Vector3:
	return Vector3(0.0, HANGAR_Y, ELEV_Z[i] + BAY_DZ)


## Raise (1) or lower (0) pad p's blast deflector over ~1.5 s.
func raise_deflector(p: int, up := true) -> void:
	_defl_t[p] = 1.0 if up else 0.0


func set_deflector(p: int, k: float) -> void:
	_defl[p] = k
	_defl_t[p] = k
	deflectors[p].rotation.x = -deg_to_rad(DEFLECT_DEG) * k


var _wait := PackedFloat32Array([0, 0, 0, 0, 0])  # (resized to the lifts in _ready)


## The platforms travel on the physics tick (the machines riding them are posed there: CarrierStart, DeckRecovery);
## stepped per render frame they ran ahead of the interpolated machine on them, a shake in the cockpit (the Developer
## 2026-11-04: "elevator was very shaky in the cockpit view"). The platform nodes interpolate like the machines.
func _physics_process(dt: float) -> void:
	for i in elevators.size():
		if elevator_moving(i):
			if _wait[i] > 0.0:
				_wait[i] -= dt
			else:
				# Eased at both ends (a heavy platform: it creeps off and settles), travel at a steady rate between.
				var ease_k := clampf(minf(_k[i], 1.0 - _k[i]) * 6.0 + 0.25, 0.25, 1.0)
				_k[i] = move_toward(_k[i], _target[i], _rate[i] * ease_k * dt)
				if absf(_target[i] - _k[i]) <= 1e-4:
					_k[i] = _target[i]  # (snapped: k is stored as a 32-bit float, and "there" must read exactly 0 or 1)
				_place_elevator(i)
			if not elevator_moving(i):
				_alarm[i] = 2.5


var _lod_near: Array = []  # (ZoomView.ship_lod)
var _lod_far: Array = []
var _lod_zoom := false


func _process(dt: float) -> void:
	_lod_zoom = ZoomView.ship_lod(self, _lod_near, _lod_far, LOD_FAR, _lod_zoom)
	_spin += dt
	if radar != null:
		radar.rotation.y = _spin * 1.3
	for i in elevators.size():
		if not elevator_moving(i):
			_alarm[i] = maxf(_alarm[i] - dt, 0.0)
		var on := _alarm[i] > 0.0
		for b: Node3D in beacons[i]:
			if b != null:
				b.visible = on
				b.rotation.y = _spin * 7.0 + float(beacons[i].find(b)) * 0.8
		if i < _steam.size():
			_steam[i].emitting = on and elevator_moving(i) and _wait[i] <= 0.0
	for li in _beacon_light.size():
		var lit := false
		for i: int in _beacon_lifts[li]:
			lit = lit or _alarm[i] > 0.0
		var sl := _beacon_light[li]
		sl.visible = lit
		sl.rotation.y = _spin * 7.0
	for p in deflectors.size():
		if _defl[p] != _defl_t[p]:
			_defl[p] = move_toward(_defl[p], _defl_t[p], dt / 1.5)
			deflectors[p].rotation.x = -deg_to_rad(DEFLECT_DEG) * MechModel.servo_ease(_defl[p])


func _place_elevator(i: int) -> void:
	if elevators[i] != null:
		elevators[i].position = elevator_top(i)
	if i < rams.size() and rams[i] != null:  # (telescoped: from under the platform to the pit's floor, never through the hull)
		var pit_y := HANGAR_Y - float(layout.get("pit", 1.6))
		var k := (lerpf(HANGAR_Y, DECK_Y, _k[i]) + RAM_TOP - pit_y) / (DECK_Y + RAM_TOP - pit_y)
		rams[i].scale = Vector3(1.0, maxf(k, 0.01), 1.0)
		rams[i].visible = k > 0.02
	if i < _steam.size():
		var c: Vector2 = lifts[i]
		_steam[i].position = Vector3(c.x, DECK_Y - 0.5, c.y)


## The jump units' blast on the deck as a TSF lifts off: spray and haze thrown out flat from pad p (0..9),
## or from elevator e's platform (p = -1 - e).
func pad_blast(p: int, on: bool) -> void:
	if not _blast.has(p):
		if not on:
			return
		_blast[p] = _puffs(40, 1.6, Vector3(2.5, 0.3, 2.5), Vector3(1, 0.06, 0), 180.0, Vector2(14.0, 26.0), 9.0, 1.2, Vector2(3.0, 6.5),
			[Color(1.0, 0.85, 0.6, 0.45), Color(0.82, 0.8, 0.78, 0.32), Color(0.7, 0.7, 0.72, 0.0)])
		(_blast[p] as CPUParticles3D).flatness = 0.85
	var cp: CPUParticles3D = _blast[p]
	var at := pad(p) if p >= 0 else elevator_top(-1 - p)
	cp.position = at + Vector3(0, 0.6, 0)
	cp.emitting = on


## A puff emitter (CPUParticles3D, as the rest of the game's: a handful each, nothing on the GPU's side):
## a box of `ext`, thrown along dir (spread degrees), damped, drifting up by `lift`, growing from size.x to
## size.y over its life through the colours `ramp` (alpha fading).
func _puffs(n: int, life: float, ext: Vector3, dir: Vector3, spread: float, vel: Vector2, damp: float, lift: float, size: Vector2, ramp: Array) -> CPUParticles3D:
	var cp := CPUParticles3D.new()
	cp.amount = n
	cp.lifetime = life
	cp.emitting = false
	cp.local_coords = false
	cp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	cp.emission_box_extents = ext
	cp.direction = dir
	cp.spread = spread
	cp.initial_velocity_min = vel.x
	cp.initial_velocity_max = vel.y
	cp.damping_min = damp * 0.7
	cp.damping_max = damp
	cp.gravity = Vector3(0, lift, 0)
	cp.scale_amount_min = size.x
	cp.scale_amount_max = size.x * 1.4
	var sc := Curve.new()
	sc.max_value = 4.0
	sc.add_point(Vector2(0, 1.0))
	sc.add_point(Vector2(1, size.y / size.x))
	cp.scale_amount_curve = sc
	var gr := Gradient.new()
	gr.set_color(0, ramp[0])
	gr.set_color(1, ramp[ramp.size() - 1])
	for k in range(1, ramp.size() - 1):
		gr.add_point(float(k) / (ramp.size() - 1), ramp[k])
	cp.color_ramp = gr
	if _puff_mesh == null:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX  # (lit: grey-pink at dusk, dark at night but for the floods and beacons)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		# (keep_scale: without it the billboard drops the particle's scale, so the puffs drew 1 m, not 5-12, and the
		# shaft's steam emitter's unspawned particles (zero scale) drew as a dark 1 m disc over the lift as it started up;
		# the Developer 2026-11-18: "see that circle above the TSF ... it appears just as the lift starts going up")
		mat.billboard_keep_scale = true
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = puff_texture()
		mat.disable_receive_shadows = true
		mat.roughness = 1.0
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_puff_mesh = QuadMesh.new()
		_puff_mesh.material = mat
	cp.mesh = _puff_mesh
	cp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cp)
	return cp


static var _puff: Texture2D


## A soft round puff (steam, blast haze): a radial falloff, no hard edge.
static func puff_texture() -> Texture2D:
	if _puff == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_puff = t
	return _puff


# --- The effects and the lights ---------------------------------------------------------------------------

func _build_fx() -> void:
	# Steam out of each shaft while its platform moves (vents round the shaft walls).
	for i in lifts.size():
		var cp := _puffs(48, 3.2, Vector3(11.0, 0.5, 11.0), Vector3(0, 1, 0), 35.0, Vector2(1.5, 4.0), 1.0, 0.6, Vector2(5.0, 12.0),
			[Color(0.9, 0.9, 0.92, 0.0), Color(0.86, 0.87, 0.9, 0.3), Color(0.82, 0.82, 0.86, 0.14), Color(0.8, 0.8, 0.84, 0.0)])
		_steam.append(cp)
		_place_elevator(i)
	# The beacons' sweep: an amber spot light turning low over the deck, one per shaft (the old ship), or one per pair of
	# lifts on the centreline between them (the 10-lift: five lights, not ten).
	var spots: Array = []  # [position, [lifts]]
	if String(layout["spots"]) == "pair":
		var half := lifts.size() / 2
		for i in half:
			var a: Vector2 = lifts[i]
			spots.append([Vector3(0.0, DECK_Y + 2.0, a.y), [i, i + half]])
	else:
		for i in lifts.size():
			var a: Vector2 = lifts[i]
			spots.append([Vector3(a.x + 13.6, DECK_Y + 2.0, a.y - 13.6), [i]])
	for sp: Array in spots:
		var sl := SpotLight3D.new()
		sl.light_color = Color(1.0, 0.6, 0.15)
		sl.light_energy = 6.0
		sl.spot_range = 40.0
		sl.spot_angle = 28.0
		sl.spot_attenuation = 0.8
		sl.shadow_enabled = false
		sl.visible = false
		var piv := Node3D.new()  # (the light leans down 10 degrees, turning about the vertical)
		add_child(piv)
		piv.position = sp[0]
		sl.rotation.x = deg_to_rad(-12.0)
		var spinner := Node3D.new()
		piv.add_child(spinner)
		spinner.add_child(sl)
		_beacon_light.append(spinner)
		_beacon_lifts.append(sp[1])
	# The island's floods over the deck, and the hangar's lamps (lights_on).
	for zz in [-28.0, 17.0, 56.0]:
		var f := SpotLight3D.new()
		f.light_color = Color(1.0, 0.88, 0.7)
		f.light_energy = 3.0
		f.spot_range = 120.0
		f.spot_angle = 50.0
		f.spot_attenuation = 0.6
		f.shadow_enabled = false
		add_child(f)
		f.position = Vector3(42.0, DECK_Y + 20.0, zz)
		f.look_at_from_position(f.position, Vector3(-10.0, DECK_Y, zz - 5.0) , Vector3.UP)
		_lamps.append(f)
	for zz: float in layout["lamps"]:  # (the hangar: between the shafts, and aft of the last)
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.78, 0.5)
		o.light_energy = 2.5
		o.omni_range = 36.0
		o.omni_attenuation = 0.8
		o.shadow_enabled = false
		add_child(o)
		o.position = Vector3(0.0, 24.0, zz)
		o.distance_fade_enabled = true
		o.distance_fade_begin = HANGAR_FAR - 100.0
		o.distance_fade_length = 100.0
		_lamps.append(o)


func _apply_lights() -> void:
	for m in _lamp_mat:
		m.emission_energy_multiplier = 3.0 if lights_on else 0.25
	for l in _lamps:
		if l is OmniLight3D:
			l.visible = true  # (the hangar's: always lit)
		else:
			l.visible = lights_on


## The glTF's materials, made right for the game: the markings cut out (alpha scissor), the lamps' emission.
func _fix_materials(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
		if m == null:
			continue
		var nm := String(m.resource_name)
		if nm.contains("marks"):
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
		elif nm.contains("lights"):
			m.emission_enabled = true
			m.emission_texture = m.albedo_texture
			m.emission = Color.WHITE
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			if not (m in _lamp_mat):
				_lamp_mat.append(m)
		elif m.albedo_texture != null:
			# A painted surface: the macro-toned surface shader over its own tile and normal map (one per material).
			if not _surface.has(m):
				var sm := ShaderMaterial.new()
				sm.shader = preload("res://shaders/carrier_surface.gdshader")
				sm.set_shader_parameter("albedo_tex", m.albedo_texture)
				sm.set_shader_parameter("normal_tex", m.normal_texture)
				sm.set_shader_parameter("normal_k", 1.0 if m.normal_texture != null else 0.0)
				sm.set_shader_parameter("macro_tex", preload("res://assets/naval/tsf_carrier/tex/ripple.png"))
				sm.set_shader_parameter("macro_k", 0.2 if nm.contains("deck") or nm.contains("hull") else 0.12)
				sm.set_shader_parameter("rough", 0.88 if nm.contains("deck") else 0.8)
				_surface[m] = sm
			mi.set_surface_override_material(s, _surface[m])
			continue
		m.metallic = minf(m.metallic, 0.2)
		m.roughness = maxf(m.roughness, 0.75)


func _find(root: Node, nm: String) -> Node3D:
	var n := root.find_child(nm, true, false)
	if n == null:
		push_warning("CarrierShip: no node %s in %s" % [nm, String(layout["glb"])])
	return n as Node3D


func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


func _under(n: Node, root: Node) -> bool:
	while n != null:
		if n == root:
			return true
		n = n.get_parent()
	return false
