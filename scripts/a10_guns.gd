class_name A10Guns
extends RefCounted
## The A-10's shoulder rotaries (the Developer 2026-11-06: "the smoke and red hot effect from others, they should spin up for a second
## or two to get to speed before firing, the fire rate should be awe inspiring ... BWAAAAAAAAAAA, overwhelming deafening sound"). Weapons
## drives this in place of its pintle loop on an "a10" machine. T (use_pintles) swings them from behind (STOW_DEG, through the bays' open
## undersides, "the gatlings seem to be able to swivel down and behind them 180") to forward; each hand's trigger spins that gun up,
## RATE rounds a second once at speed, BUNDLE rounds to a live round (the tracers and hits of a third of them; perf: the pair spawn about what
## four 36 mm guns do). The barrels turn on their own node; heat through MechModel.gun_heat 2 / 3 (so RifleFx's barrel smoke follows it),
## red hot after HOT_S of fire. Model-only helpers (dress, set_spin) work without Weapons.
## THE PLAYER'S A-10 (list item 52, the Developer 2026-12-20: "the miniguns maybe use the shoulder pylon system and lock it out from other
## additions, hands would work as normal TSFs do already"): the rotaries are its pylon guns, whatever the livery's pylons say (fit: nothing
## else rides there; the hangar shows them locked), and its hands carry what the hangar gives them as any TSF's. Out, each fires with its own
## side's trigger as a pylon gun does (Weapons.pintle_hand: with a blade or the shield in one hand, both on the gun hand's). 3: PINTLE AUTO,
## each rotary its own mark ahead or swung behind (auto_tick).

const SPINUP := 1.5  # s to full speed (held)
const SPINDOWN := 3.2  # s to a stop (let go)
const RATE := 65.0  # rounds/s per gun (3900 a minute: the real gun's)
const BUNDLE := 3
const HOT_S := 6.0  # s of fire to the full glow
const SPIN_RAD := 40.0  # rad/s the barrels show at speed (near the true 68 they strobe still at 60 fps)
const STOW_DEG := 180.0
const SWING_DEG := 120.0  # deg/s
const TRACK_YAW := 12.0  # deg either way the mount swivels onto the aim (the Developer 2026-11-07: "swivel laterally (a little bit)")
const TRACK_PITCH := Vector2(-45.0, 30.0)
const MUZZLE_Z := -8.1  # the gun's frame: the muzzle disc's face (a10_torso.py x SIZE_K)
const MUZZLE_Z_K := -7.55  # the kitbash's ("a10k": its barrels' face in a10k_torso.glb, -7.43)


## The muzzle's place along the gun node's -z, this build's.
static func muzzle_z(m: MechModel) -> float:
	return MUZZLE_Z_K if m != null and m.style == "a10k" else MUZZLE_Z
const GUN := {"name": "30 MM ROTARY", "rate": RATE, "ammo": 3900, "cal": 1.0, "dmg": 3.6, "spread": 0.007, "sound": "rifle"}
const BARREL_SHADER := "res://shaders/a10_barrel.gdshader"
const GUN_TEX := "res://assets/tsf/a10/a10_gunmetal.png"
const BARREL_COL := {"fr": Color(0.2, 0.21, 0.23), "groove": Color(0.08, 0.08, 0.09), "slot": Color(0.02, 0.02, 0.025)}
const LOOP_DB := 7.0
const WIND_DB := 2.0
## The motors' whine, up and down with the barrels (the Developer 2026-11-07: "a little electrical whine"): its pitch and level by speed.
const WHINE_PITCH := Vector2(0.3, 1.0)
const WHINE_DB := Vector2(-30.0, -8.0)
const WHINE_FIRE_DUCK := 5.0

static var _meshes := {}  # "barl" / "barr" (they spin), "gunl" / "gunr" (the ball and mount) -> ArrayMesh
static var _mat: ShaderMaterial

var w  # Weapons
var spin := PackedFloat32Array([0.0, 0.0])
var pit := PackedFloat32Array([STOW_DEG, STOW_DEG])  # each mount on its trunnion, degrees: 0 ahead and level, 90 straight down, 180 right round behind
var yaw := PackedFloat32Array([0.0, 0.0])  # and its swivel, degrees (PINTLE AUTO's; by hand it's laid on the aim each tick: _lay)
var _acc := PackedFloat32Array([0.0, 0.0])
var _firing := [false, false]
var _heat_sent := PackedFloat32Array([0.0, 0.0])
var _loop: Array[AudioStreamPlayer] = []
var _wind: Array[AudioStreamPlayer] = []
var _whine: Array[AudioStreamPlayer] = []
var _up: AudioStream
var _down: AudioStream
var _test_t := -1.0
var _cam: Camera3D
var _move_test := false
var _noe_test := false
var _show_test := false  # (--a10-show-test: a boost up, ahead on the units, down to land, then both rotaries; its own camera)
var _mt := 0.0


## The barrels' own meshes on the spin nodes (MechV3.build_v3): one draw each, the heat shader's.
static func dress(m: MechModel) -> void:
	var guns: Array = m.style_state.get("a10_guns", [])
	if guns.is_empty():
		return
	if _meshes.is_empty():
		var root := (load(MechV3.asset(m, "torso")) as PackedScene).instantiate()
		for k in ["barl", "barr", "gunl", "gunr"]:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for mi: MeshInstance3D in root.find_children("%s_*" % k, "MeshInstance3D", true, false):
				var arr := mi.mesh.surface_get_arrays(0)
				var col: Color = BARREL_COL.get(String(mi.name).get_slice("_", 1), BARREL_COL["fr"])
				var cs := PackedColorArray()
				cs.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
				cs.fill(col)
				arr[Mesh.ARRAY_COLOR] = cs
				var am := ArrayMesh.new()
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				st.append_from(am, 0, Transform3D.IDENTITY)
			_meshes[k] = st.commit()
		root.free()
		_mat = ShaderMaterial.new()
		_mat.shader = load(BARREL_SHADER)
		_mat.set_shader_parameter("gun_tex", load(GUN_TEX))
	var spins: Array = []
	for i in 2:
		var mount := MeshInstance3D.new()
		mount.mesh = _meshes["gunl" if i == 0 else "gunr"]
		mount.material_override = _mat
		(guns[i] as Node3D).add_child(mount)
		var n := Node3D.new()
		(guns[i] as Node3D).add_child(n)
		var mi := MeshInstance3D.new()
		mi.name = "barrels"
		mi.mesh = _meshes["barl" if i == 0 else "barr"]
		mi.material_override = _mat
		n.add_child(mi)
		spins.append(n)
	m.style_state["a10_spin"] = spins


## An AI machine's (Allies._mech_tick; a pilot's go through tick()): the guns laid, the barrels turning, the heat and its glow.
## yaw2 / pitch2 / firing2: the right-hand rotary's own (Allies: each laid on its own target); INF / -1: the same as the left's.
## spin2: the right rotary's own spin (0..1; -1: spin_k for both).
static func ai_pose(m: MechModel, yaw: float, pitch_rad: float, spin_k: float, firing: bool, dt: float, yaw2 := INF, pitch2 := 0.0, firing2 := -1, spin2 := -1.0) -> void:
	var guns: Array = m.style_state.get("a10_guns", [])
	var spins: Array = m.style_state.get("a10_spin", [])
	var down := m.down_active()  # (down: the fall poses them, MechModel._a10_fold_guns)
	for i in mini(guns.size(), spins.size()):
		var two := i == 1 and yaw2 != INF
		if not down:
			(guns[i] as Node3D).rotation = Vector3(pitch2, yaw2, 0.0) if two else Vector3(pitch_rad, yaw, 0.0)
		if i == 1 and firing2 >= 0:
			firing = firing2 == 1
		var sn := spins[i] as Node3D
		var sk := spin2 if i == 1 and spin2 >= 0.0 else spin_k
		sn.rotation.z = wrapf(sn.rotation.z + (1.0 if i == 0 else -1.0) * sk * sk * SPIN_RAD * dt, -PI, PI)
		if firing:
			m.add_gun_heat(2 + i, dt * (1.0 / HOT_S + MechModel.GUN_HEAT_COOL))
		var mi := _bar_mi(m, i)
		if mi != null:
			var hs := snappedf(m.gun_heat[2 + i], 0.02)
			if hs != float(mi.get_meta("hs", -1.0)):
				mi.set_meta("hs", hs)
				mi.set_instance_shader_parameter(&"barrel_heat", hs)


## Other players' A-10s (RemotePilot): their models by slot, and when a round last came off each rotary, so their barrels spin and heat
## on this screen as they fire (list item 52: "other players see its guns").
static var watch := {}  # slot -> MechModel
static var heard := {}  # slot -> [msec, msec]: the left / right rotary's last round heard


## Weapons.remote_shot: a round from a watched A-10's slot, off whichever rotary it left (the nearer muzzle as drawn here, a little in the
## past; nearer a hand gun's muzzle, that gun's round).
static func hear(slot: int, from: Vector3) -> void:
	var m: MechModel = watch.get(slot)
	if m == null or not is_instance_valid(m) or not m.is_inside_tree():
		return
	var guns: Array = m.style_state.get("a10_guns", [])
	if guns.size() < 2:
		return
	var p := from - Game.origin
	var best := -1
	var bd := 100.0  # (10 m)
	for i in 2:
		var d := p.distance_squared_to((guns[i] as Node3D).to_global(Vector3(0, 0, muzzle_z(m))))
		if d < bd:
			bd = d
			best = i
	if best < 0:
		return
	for i in 2:
		if m.rifle_muzzle(i).distance_squared_to(p) < bd:
			return
	var h: Array = heard.get(slot, [0, 0])
	h[best] = Time.get_ticks_msec()
	heard[slot] = h


static func _bar_mi(m: MechModel, i: int) -> MeshInstance3D:
	var spins: Array = m.style_state.get("a10_spin", [])
	return (spins[i] as Node3D).get_node("barrels") as MeshInstance3D if i < spins.size() else null


func _init(weapons) -> void:
	w = weapons
	for i in 2:
		_loop.append(_player(i))
		_wind.append(_player(i))
		_whine.append(_player(i))
	if ResourceLoader.exists("res://audio/sfx/a10_brrt.ogg"):
		var s: AudioStreamOggVorbis = load("res://audio/sfx/a10_brrt.ogg")
		s.loop = true
		for i in 2:
			_loop[i].stream = s
			_loop[i].pitch_scale = 0.98 if i == 0 else 1.02  # (a touch apart: the pair beat and tear)
		var ws: AudioStreamOggVorbis = load("res://audio/sfx/a10_whine.ogg")
		ws.loop = true
		for i in 2:
			_whine[i].stream = ws
		_up = load("res://audio/sfx/a10_spinup.ogg")
		_down = load("res://audio/sfx/a10_spindown.ogg")
	_test_t = 0.0 if OS.get_cmdline_user_args().has("--a10-fire-test") else -1.0
	_move_test = OS.get_cmdline_user_args().has("--a10-move-test")
	_noe_test = OS.get_cmdline_user_args().has("--a10-noe-test")
	_show_test = OS.get_cmdline_user_args().has("--a10-show-test")
	fit()
	w.use_pintles = true  # (its main guns: out from the start; T stows them)
	# (its hands carry what the hangar gave them now, list item 52: no set_unarmed; "no guns in its hands for now", 2026-11-07, till then)
	if w.player != null:
		w.player.tsa_low = true


func _player(i: int) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "OwnGunL" if i == 0 else "OwnGunR"  # (RifleFx.SIDE_BUS)
	(w as Node).add_child(p)
	return p


## The rotaries in the pintle slot, whatever the livery's pylons say (Weapons.set_loadout calls this after it); the hands' guns the loadout's.
## ("bare": no pylon of its own to rack a rifle on or draw a sword from; the HUD's A-10 rows.)
func fit() -> void:
	w.pintle_load = "bare"
	var list: Array = []
	for i in 2:
		var g: Dictionary = GUN.duplicate()
		g["left"] = int(g["ammo"])
		g["cool"] = 0.0
		list.append(g)
	w.guns["pintles"] = list


## The gun's muzzle (render space).
func muzzle(i: int) -> Vector3:
	var guns: Array = (w.model as MechModel).style_state.get("a10_guns", [])
	if i >= guns.size():
		return Vector3.ZERO
	return (guns[i] as Node3D).to_global(Vector3(0, 0, muzzle_z(w.model as MechModel)))


## One tick. held: each hand's trigger; live: nothing holding the guns (SAFE, IFF, a lock, down).
func tick(dt: float, held: Array, live: bool) -> void:
	var m: MechModel = w.model
	if m == null or not m.style_state.has("a10_guns"):
		return
	if _move_test:  # (--a10-move-test: up on the units at 1 s, then ahead / back / left / right / up, a line a second; a camera off its rear quarter)
		_mt += dt
		var p = w.player
		if _mt > 1.0 and not p.hover:
			p.set_hover(true)
		p.auto["w"] = 1.0 if _mt > 3.0 and _mt < 6.0 else (-1.0 if _mt > 6.0 and _mt < 9.0 else 0.0)
		p.auto["d"] = -1.0 if _mt > 9.0 and _mt < 11.0 else (1.0 if _mt > 11.0 and _mt < 13.0 else 0.0)
		p.auto["jump"] = _mt > 13.0 and _mt < 15.0
		if _cam == null:
			_cam = Camera3D.new()
			m.add_child(_cam)
			_cam.fov = 45.0
			_cam.far = 4000.0
		_cam.make_current()
		_cam.look_at_from_position(m.global_position + m.global_basis * Vector3(30.0, 22.0, 34.0), m.global_position + m.global_basis * Vector3(0.0, 13.0, 0.0))
		if int(_mt) != int(_mt - dt):
			print("A10MOVE t %.0f hover %s agl %.1f speed %.1f m/s (%.0f km/h) unit pitch %.0f deg" % [_mt, p.hover, p.agl, Vector2(p.vel.x, p.vel.z).length(), Vector2(p.vel.x, p.vel.z).length() * 3.6, rad_to_deg(m.units[1].rotation.x)])
	if _noe_test:  # (--a10-noe-test: NOE from the ground at 1 s, W from 2 s, Shift too 14 - 18 s, Space 18 - 21 s, E 21 - 23 s, assist off and Space 25 - 29 s; a line a second)
		_mt += dt
		var p = w.player
		if _mt > 1.0 and _mt - dt <= 1.0:
			p.set_noe(true)
		if _mt > 25.0:
			p.assist = false
		p.auto["w"] = 1.0 if _mt > 2.0 else 0.0
		p.auto["boost"] = _mt > 14.0 and _mt < 18.0
		p.auto["climb"] = (_mt > 18.0 and _mt < 21.0) or (_mt > 25.0 and _mt < 29.0)
		p.auto["roll"] = -1.0 if _mt > 21.0 and _mt < 23.0 else 0.0
		if int(_mt) != int(_mt - dt):
			print("A10NOE t %.0f noe %s hover %s agl %.1f %.0f km/h roll %.0f deg propellant %.0f heat %.0f" % [_mt, p.noe, p.hover, p.agl, p.speed_kmh(), rad_to_deg(p.roll), p.propellant, p.heat])
	if _show_test:  # (--a10-show-test, the Developer 2026-11-15 "show it jump boosting, landing, firing": up on its units at 1 s with
		# a jump's boost to 3.5 s, ahead to 6.5 s, thrust back 6.5 - 8.5 s (the retro burns), the units off at 9 s (it drops and lands), both rotaries
		# 12 - 19 s at the Tank-class down the range; a camera off its rear quarter, wide)
		_mt += dt
		var p = w.player
		if _mt > 1.0 and _mt < 9.0 and not p.hover:
			p.set_hover(true)
		if _mt >= 9.0 and p.hover:
			p.set_hover(false)
		p.auto["jump"] = _mt > 1.0 and _mt < 3.5
		p.auto["w"] = 1.0 if _mt > 3.5 and _mt < 6.5 else (-1.0 if _mt > 6.5 and _mt < 8.5 else 0.0)  # (ahead, then thrust back: the retro burns)
		w.use_pintles = true
		held = [_mt > 12.0 and _mt < 19.0, _mt > 12.0 and _mt < 19.0]
		if _mt > 12.0:  # (into the ground 420 m down the range: rounds that strike, the follower tracers (Weapons.add_ghosts) ending with them)
			var ap: Vector3 = m.global_position + Game.origin - m.global_basis.z * 420.0
			ap.y = Terrain.height(ap.x, ap.z)
			w._aim_point = ap
		live = true
		if _cam == null:
			_cam = Camera3D.new()
			m.add_child(_cam)
			_cam.fov = 50.0
			_cam.far = 4000.0
		_cam.make_current()
		var side := Vector3(-34.0, 16.0, 30.0) if _mt < 6.0 else (Vector3(-30.0, 12.0, -40.0) if _mt < 11.0 else Vector3(-30.0, 20.0, -26.0))  # (behind for the flight, its side for the retro and the landing, its front quarter for the guns)
		_cam.top_level = true
		_cam.look_at_from_position(m.global_position + m.global_basis * side, m.global_position + m.global_basis * Vector3(0.0, 11.0, -4.0))
		if int(_mt) != int(_mt - dt):
			print("A10SHOW t %.0f hover %s agl %.1f speed %.1f m/s retro %.2f vis %s thrust %s" % [_mt, p.hover, p.agl, Vector2(p.vel.x, p.vel.z).length(), m.retro_k, m.retro_flames[1].visible if m.retro_flames.size() > 1 else false, m.thrust_dir])
	if _test_t >= 0.0:  # (--a10-fire-test: out at 1 s, both triggers 3 - 11 s, then cooling)
		_test_t += dt
		_test_cam(m)
		w.use_pintles = _test_t > 1.0
		held = [_test_t > 3.0 and _test_t < 11.0, _test_t > 3.0 and _test_t < 11.0]
		live = true
	var out: bool = w.use_pintles
	var auto: bool = out and bool(w.pintle_auto) and _test_t < 0.0 and not _show_test
	var guns: Array = m.style_state["a10_guns"]
	var spins: Array = m.style_state.get("a10_spin", [])
	for i in 2:
		var g: Dictionary = w.guns["pintles"][i]
		var ready: bool
		if auto:
			ready = _lay_auto(i, guns[i], dt, not m.down_active())  # (held: Weapons hands it PINTLE AUTO's own fire, auto_tick)
		else:
			pit[i] = move_toward(pit[i], 0.0 if out else STOW_DEG, SWING_DEG * dt)
			yaw[i] = 0.0
			ready = out and pit[i] < 2.0
			if not m.down_active():
				_lay(guns[i], ready, i)
		var ok: bool = live and w.gun_ok("pintles", i) and int(g["left"]) > 0
		var want: bool = bool(held[i]) and ready and ok
		var turn: bool = want or (auto and ok and auto_pt[i].is_finite())  # (PINTLE AUTO: spun up as soon as it has a mark, while it comes round to it)
		var was := spin[i]
		spin[i] = move_toward(spin[i], 1.0 if turn else 0.0, dt / (SPINUP if turn else SPINDOWN))
		if i < spins.size():
			(spins[i] as Node3D).rotation.z = wrapf((spins[i] as Node3D).rotation.z + (1.0 if i == 0 else -1.0) * spin[i] * spin[i] * SPIN_RAD * dt, -PI, PI)
		if _whine[i].stream != null:
			var running := spin[i] > 0.01
			if running != _whine[i].playing:
				if running:
					_whine[i].play(0.7 * i)  # (the pair off each other a little)
				else:
					_whine[i].stop()
			if running:
				_whine[i].pitch_scale = lerpf(WHINE_PITCH.x, WHINE_PITCH.y, spin[i]) * (1.0 if i == 0 else 1.015)
				_whine[i].volume_db = lerpf(WHINE_DB.x, WHINE_DB.y, sqrt(spin[i])) - (WHINE_FIRE_DUCK if _firing[i] else 0.0)  # (just caught under the roar)
		# the wind: up on the first of a pull, down when let go
		if turn and was < 0.05 and _up != null:
			_wind[i].stream = _up
			_wind[i].pitch_scale = _up.get_length() / SPINUP
			_wind[i].volume_db = WIND_DB
			_wind[i].play()
		elif not turn and _firing[i] == false and was >= 0.2 and was > spin[i] and not (_wind[i].playing and _wind[i].stream == _down) and _down != null:
			_wind[i].stream = _down
			_wind[i].pitch_scale = 1.0
			_wind[i].volume_db = WIND_DB - 6.0 + 6.0 * was
			_wind[i].play()
		# the guns speak only at speed
		var fire := want and spin[i] >= 1.0
		if fire != _firing[i]:
			_firing[i] = fire
			if fire and _loop[i].stream != null:
				_loop[i].volume_db = LOOP_DB
				_loop[i].play(randf() * 2.0)
				_wind[i].stop()
			elif not fire:
				_loop[i].stop()
				if _down != null and not turn:
					_wind[i].stream = _down
					_wind[i].pitch_scale = 1.0
					_wind[i].volume_db = WIND_DB
					_wind[i].play()
				_acc[i] = 0.0
		if fire:
			_acc[i] += RATE * dt
			while _acc[i] >= BUNDLE and int(g["left"]) > 0:
				_acc[i] -= BUNDLE
				g["left"] = maxi(int(g["left"]) - BUNDLE, 0)
				m.add_gun_heat(2 + i, float(BUNDLE) / RATE * (1.0 / HOT_S + MechModel.GUN_HEAT_COOL))  # (net of the cooling)
				w.shoot_a10(i, g, auto_pt[i] if auto else Vector3.INF)
		# the barrels' glow, on a change only
		var hs := snappedf(m.gun_heat[2 + i], 0.02)
		if hs != _heat_sent[i]:
			_heat_sent[i] = hs
			var mi := _bar_mi(m, i)
			if mi != null:
				mi.set_instance_shader_parameter(&"barrel_heat", hs)


## (--a10-fire-test: a camera off its front quarter, to see the barrels, the smoke and the glow)
func _test_cam(m: MechModel) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		m.add_child(_cam)
		_cam.fov = 45.0
		_cam.far = 4000.0
	_cam.make_current()
	_cam.look_at_from_position(m.global_position + m.global_basis * Vector3(-26.0, 24.0, -30.0), m.global_position + m.global_basis * Vector3(0.0, 19.0, -5.0))


## The mount: stowed or swinging, the pitch alone; out, it lays on the aim point within its arc.
func _lay(gun: Node3D, ready: bool, i: int) -> void:
	var r := Vector3(-deg_to_rad(pit[i]), 0.0, 0.0)
	if ready and gun.is_inside_tree():
		var l: Vector3 = gun.get_parent_node_3d().global_basis.inverse() * ((w.bore_point - Game.origin) - gun.global_position).normalized()
		r.x = deg_to_rad(clampf(rad_to_deg(asin(clampf(l.y, -1.0, 1.0))), TRACK_PITCH.x, TRACK_PITCH.y))
		r.y = deg_to_rad(clampf(rad_to_deg(atan2(-l.x, -l.z)), -TRACK_YAW, TRACK_YAW))
	gun.rotation = r


# --- PINTLE AUTO (3; list item 52, the Developer 2026-12-20: "A10 minigun pylons work on autofire when activated?", "with front and rear
# independent targeting ideally") ---
# Weapons._auto_tick hands an A-10's to auto_tick. Every Weapons.AUTO_SCAN s each rotary picks its own mark from what the pylon guns' PINTLE
# AUTO weighs (Weapons._auto_score: a Laser-class first, then Grappler, Tank, a Destroyer-class only from its flank; the near, the closing,
# what's ahead at speed): one it can bear on with a clear line, in the AI A-10's arcs (Allies._lay_mech; bears): ahead AUTO_TRAV either way,
# AUTO_UP up and Allies.MECH_SWIVEL_DOWN down; or swung down and over to behind it, square (no swivel back there: the pauldron, the Developer
# 2026-11-07), within Allies.MECH_REAR_TOL of dead astern, level or below. A mark held is kept unless another scores Weapons.AUTO_KEEP times
# more, and through Weapons.AUTO_GRACE out of reach. The right rotary picks as the AI's second gun (Allies._mech_second): a big one (Grappler,
# a Destroyer-class's flank, Laser-class) inside Allies.MECH_PEEL_R that the left isn't on, first; else another worth Weapons.AUTO_SPLIT of
# the left's; else the left's. Each spins up as soon as it has a mark, comes round at SWING_DEG (the swivel centred before it goes down past
# MECH_SWIVEL_DOWN: Allies._mech_lay2's rule), and fires at speed with its barrels within Allies.MECH_HOLD_OFF of the mark, never into a
# friendly; the rounds go along the barrels (auto_dir, Allies.MECH_CONE). Hard, never a power fantasy: the spin-up, the swing and the lay
# all take their time, from the same drums.
const AUTO_TRAV := 30.0  # deg either way, ahead (data/allies.json "a10": "traverse")
const AUTO_UP := 25.0  # deg up, ahead (its "gun_max")
const AUTO_BIG := ["grappler", "destroyer", "laser", "heavy_laser", "fort", "reaver", "big"]  # (the AI's heavy kinds: Allies._sc_heavy)
const AUTO_EYE := 17.0  # m up the hull: the rotaries' trunnions (its "turret_at"), where the clear line starts
var auto_pt: Array[Vector3] = [Vector3.INF, Vector3.INF]  # each rotary's mark (absolute); INF: none
var rear := [false, false]  # each rotary's mark is behind it: swung over
var _alog_t := 0.0


## PINTLE AUTO on, the machine up and the rotaries out (Weapons._auto_tick): the marks, each tick whether each rotary may fire
## (Weapons._auto_fire, which the trigger loop hands to tick) and its lay for other players (Weapons._auto_dir: Weapons.auto_net).
func auto_tick(dt: float) -> void:
	var p = w.player
	var me: Vector3 = p.origin()
	var guns: Array = (w.model as MechModel).style_state.get("a10_guns", [])
	w._auto_scan_t -= dt
	for i in 2:
		var held: Dictionary = w._auto_tgt[i]
		if not held.is_empty() and not Swarm.balive_or(held, false):
			w._auto_scan_t = 0.0  # (one down: the next picked now, not at the next scan)
	if w._auto_scan_t <= 0.0:
		w._auto_scan_t = Weapons.AUTO_SCAN
		_auto_scan(me)
	for i in 2:
		var c: Dictionary = w._auto_tgt[i]
		w._auto_fire[i] = false
		if c.is_empty() or not Swarm.balive_or(c, false) or i >= guns.size() or not (guns[i] as Node3D).is_inside_tree():
			w._auto_tgt[i] = {}
			w._auto_dir[i] = Vector3.ZERO
			auto_pt[i] = Vector3.INF
			continue
		auto_pt[i] = Weapons._auto_aim_pt(c)
		var from := muzzle(i) + Game.origin
		var bore: Vector3 = (guns[i] as Node3D).global_basis.orthonormalized() * Vector3.FORWARD
		w._auto_dir[i] = bore
		var off := rad_to_deg(bore.angle_to(auto_pt[i] - from))
		if not w.gun_ok("pintles", i) or spin[i] < 1.0 or off > Allies.MECH_HOLD_OFF:
			w._auto_hold(i, "gun" if not w.gun_ok("pintles", i) else ("spin-up" if spin[i] < 1.0 else "laying"))
			continue
		if int(w.iff_scan(from, bore, from.distance_to(auto_pt[i]), p)[0]) == Weapons.IFF_HOLD:
			w._auto_hold(i, "iff")
			continue  # (a friendly in its line)
		w._auto_hold(i, "fire")
		w._auto_fire[i] = true
	if w._auto_log:  # (--pintleautolog: each rotary's mark once a second)
		_alog_t -= dt
		if _alog_t <= 0.0:
			_alog_t = 1.0
			LogBatch.out("A10 AUTO  L %s  R %s  spin %.2f/%.2f  trunnion %.0f/%.0f deg swivel %.0f/%.0f  rounds %d/%d" % [_alog(0, me), _alog(1, me), spin[0], spin[1],
				pit[0], pit[1], yaw[0], yaw[1], int(w.guns["pintles"][0]["left"]), int(w.guns["pintles"][1]["left"])])


func _alog(i: int, me: Vector3) -> String:
	var c: Dictionary = w._auto_tgt[i]
	if c.is_empty():
		return "-"
	return "%s %.0f m %s %s" % [String(Swarm.bkind(c)), Swarm.bpos(c).distance_to(me), "BEHIND" if rear[i] else "ahead", "FIRING" if bool(w._auto_fire[i]) else String(w._auto_why[i])]


## Every Weapons.AUTO_SCAN s: each rotary's mark (see above).
func _auto_scan(me: Vector3) -> void:
	_frames()
	var cands: Array = []  # [score, creature]
	for lst in Weapons.scan_lists(me):
		for c: Dictionary in lst:
			if not is_same(lst, Game.swarm.lasers) and not c.has("tun") and String(Swarm.bkind_or(c, "")) == "laser":
				continue  # (the Laser-class from their own list, once)
			var k0 := Weapons.TsfOs.weigh(0, c, me)  # (the range and targets they're told to keep to, and what goes first: TsfOs)
			var k1 := Weapons.TsfOs.weigh(1, c, me)
			if k0 <= 0.0 and k1 <= 0.0:
				continue
			var s: float = w._auto_score(c, me)
			if s > 0.0:
				cands.append([s * maxf(k0, k1), c, s * k0, s * k1])
	cands.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	cands = Weapons.TsfOs.fair(cands, 0, func(e, g): return e[2 + g])
	var eye: Vector3 = me + w.player.basis() * Vector3(0, AUTO_EYE, 0)
	var picks: Array = [[], []]  # per rotary: [score, creature, behind] it bears on with a clear line, best first
	var big_seen := false  # (a big one close for the right rotary: the scan goes on past the best few to find one)
	var tries := 0
	for e in cands:
		if tries >= Weapons.AUTO_LOS_TRIES + 2:
			break
		var c: Dictionary = e[1]
		var big := String(Swarm.bkind(c)) in AUTO_BIG and Swarm.bpos(c).distance_to(me) < Allies.MECH_PEEL_R
		if picks[0].size() >= 2 and picks[1].size() >= 2 and (big_seen or not big):
			if big_seen:
				break
			continue
		var pt := Weapons._auto_aim_pt(c)
		var side := [bears(0, pt), bears(1, pt)]
		if side[0] < 0 and side[1] < 0:
			continue
		tries += 1
		if not Wingman.los_exact(eye, pt):
			continue
		for i in 2:
			if side[i] >= 0 and float(e[2 + i]) > 0.0 and w.gun_ok("pintles", i) and w._auto_wall_clear(i, pt) and not w._auto_lost_in_screen(i, c):
				picks[i].append([float(e[2 + i]), c, side[i] == 1])
				big_seen = big_seen or (i == 1 and big)
	Weapons.TsfOs.sort_picks(picks)
	var chosen: Array = [_choose(0, picks[0], me), null]
	var c0: Dictionary = chosen[0][1] if chosen[0] != null else {}
	# the right rotary (Allies._mech_second): a big one close, not the left's, first
	var peel: Array = []
	for pk in (picks[1] if (Weapons.TsfOs.cur[1]["first"] as Array).is_empty() else []):  # (told what goes first: that instead)
		if String(Swarm.bkind(pk[1])) in AUTO_BIG and Swarm.bpos(pk[1]).distance_to(me) < Allies.MECH_PEEL_R and not is_same(pk[1], c0):
			peel = pk
			break
	if not peel.is_empty():
		var h1: Dictionary = w._auto_tgt[1]
		var on_big: bool = not h1.is_empty() and Swarm.balive_or(h1, false) and String(Swarm.bkind_or(h1, "")) in AUTO_BIG and not is_same(h1, c0)
		chosen[1] = _choose(1, [peel], me) if on_big else peel  # (on one already: kept as any mark; else it peels off now)
	else:
		# another worth it (not with the left on a Laser-class: both on that), else the left's if it bears, else its own best
		var l1: Array = []
		for pk in picks[1]:
			if not is_same(pk[1], c0) and (c0.is_empty() or (String(Swarm.bkind(c0)) != "laser" and float(pk[0]) >= float(chosen[0][0]) * Weapons.AUTO_SPLIT)):
				l1.append(pk)
		if l1.is_empty():
			for pk in picks[1]:
				if is_same(pk[1], c0):
					l1 = [pk]
					break
		chosen[1] = _choose(1, l1 if not l1.is_empty() else picks[1], me)
	for i in 2:
		var was: Dictionary = w._auto_tgt[i]
		if chosen[i] == null:
			w._auto_tgt[i] = {}
			continue
		if w._auto_log and not is_same(was, chosen[i][1]):
			LogBatch.out("A10 AUTO %s: %s at %.0f m %s, score %.0f (from %s)" % ["LR"[i], String(Swarm.bkind(chosen[i][1])), Swarm.bpos(chosen[i][1]).distance_to(me),
				"BEHIND" if bool(chosen[i][2]) else "ahead", float(chosen[i][0]), "none" if was.is_empty() else ("dead" if not Swarm.balive_or(was, false) else "switch")])
		w._auto_tgt[i] = chosen[i][1]
		rear[i] = bool(chosen[i][2])


## Rotary i's mark of `list` ([score, creature, behind], best first): the one it's on kept unless the best scores Weapons.AUTO_KEEP times
## more, or through Weapons.AUTO_GRACE out of reach (kept, not fired on); null: none.
func _choose(i: int, list: Array, me: Vector3) -> Variant:
	var held: Dictionary = w._auto_tgt[i]
	var live := not held.is_empty() and bool(Swarm.balive_or(held, false))
	if not live:
		return list[0] if not list.is_empty() else null
	var hp: Array = []
	for pk in list:
		if is_same(pk[1], held):
			hp = pk
			break
	if hp.is_empty():
		hp = _bears_now(i, held, me)
	w._auto_lost[i] = 0.0 if not hp.is_empty() else w._auto_lost[i] + Weapons.AUTO_SCAN
	if not hp.is_empty():
		return hp if list.is_empty() or float(hp[0]) * Weapons.AUTO_KEEP >= float(list[0][0]) else list[0]
	if w._auto_lost[i] < Weapons.AUTO_GRACE:
		return [0.0, held, rear[i]]
	return list[0] if not list.is_empty() else null


## [score, c, behind] if rotary i bears on creature c now with a clear line, else [] (the mark held, weighed on its own).
func _bears_now(i: int, c: Dictionary, me: Vector3) -> Array:
	if not w.gun_ok("pintles", i) or not Weapons.TsfOs.allows(i, c, me):
		return []
	var s: float = w._auto_score(c, me) * Weapons.TsfOs.weigh(i, c, me)
	if s <= 0.0:
		return []
	var pt := Weapons._auto_aim_pt(c)
	_frames()
	var side := bears(i, pt)
	if side < 0 or not Wingman.los_exact(me + w.player.basis() * Vector3(0, AUTO_EYE, 0), pt) or not w._auto_wall_clear(i, pt) or w._auto_lost_in_screen(i, c):
		return []
	return [s, c, side == 1]


## Can rotary i bear on pt (absolute) as the hull stands: 0 ahead, 1 swung behind, -1 neither (the AI A-10's arcs, Allies._lay_mech).
## (Each mount's frame from _frames, once a scan: not per creature.)
func bears(i: int, pt: Vector3) -> int:
	if not _fr_ok[i]:
		return -1
	var l: Vector3 = _fr_inv[i] * (pt - _fr_at[i])
	var el := rad_to_deg(atan2(l.y, Vector2(l.x, l.z).length()))
	if el < -Allies.MECH_SWIVEL_DOWN:
		return -1
	if absf(rad_to_deg(atan2(-l.x, -l.z))) <= AUTO_TRAV and el <= AUTO_UP:
		return 0
	if absf(rad_to_deg(atan2(l.x, l.z))) <= Allies.MECH_REAR_TOL and el <= 0.0:
		return 1
	return -1


var _fr_ok := [false, false]
var _fr_inv: Array[Basis] = [Basis(), Basis()]  # (each mount's frame, inverted: the pad's, the swivel and trunnion off)
var _fr_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # (its pivot, absolute)


func _frames() -> void:
	var guns: Array = (w.model as MechModel).style_state.get("a10_guns", [])
	for i in 2:
		_fr_ok[i] = i < guns.size() and (guns[i] as Node3D).is_inside_tree()
		if _fr_ok[i]:
			var gun: Node3D = guns[i]
			_fr_inv[i] = gun.get_parent_node_3d().global_basis.orthonormalized().inverse()
			_fr_at[i] = gun.global_position + Game.origin


## PINTLE AUTO's lay of rotary i on its mark: ahead, the swivel and the elevation within the arcs; behind, swung down and over to it, square;
## no mark, ahead and level, waiting. The swing and the lay at SWING_DEG, the swivel centred before it goes down past MECH_SWIVEL_DOWN and
## none down there (Allies._mech_lay2's rule). pose false: a fall poses the guns. True: it has a mark.
func _lay_auto(i: int, gun: Node3D, dt: float, pose: bool) -> bool:
	var wp := 0.0
	var wy := 0.0
	var has := auto_pt[i].is_finite()
	if has and gun.is_inside_tree():
		var l: Vector3 = gun.get_parent_node_3d().global_basis.orthonormalized().inverse() * ((auto_pt[i] - Game.origin) - gun.global_position)
		var el := rad_to_deg(atan2(l.y, Vector2(l.x, l.z).length()))
		if bool(rear[i]):
			wp = 180.0 + clampf(el, -Allies.MECH_SWIVEL_DOWN, 0.0)
		else:
			wp = -clampf(el, -Allies.MECH_SWIVEL_DOWN, AUTO_UP)
			wy = clampf(rad_to_deg(atan2(-l.x, -l.z)), -AUTO_TRAV, AUTO_TRAV)
	var lim := Allies.MECH_SWIVEL_DOWN
	if wp > lim or pit[i] > lim + 0.001:
		wy = 0.0  # (no swivel down there)
	if wp > lim and absf(yaw[i]) > 0.01:
		wp = minf(wp, lim)  # (centred before it goes over)
	pit[i] = move_toward(pit[i], wp, SWING_DEG * dt)
	yaw[i] = move_toward(yaw[i], wy, SWING_DEG * dt)
	if pose:
		gun.rotation = Vector3(-deg_to_rad(pit[i]), deg_to_rad(yaw[i]), 0.0)
	return has


## A PINTLE AUTO round's way out of rotary i (Weapons.shoot_a10): at its mark, never more than Allies.MECH_CONE off the barrels as laid (the
## Developer 2026-11-12: "their miniguns should reasonably aim at what they fire").
func auto_dir(i: int, from: Vector3, at: Vector3) -> Vector3:
	var to := (at - from).normalized()
	var guns: Array = (w.model as MechModel).style_state.get("a10_guns", [])
	if i >= guns.size():
		return to
	var bore: Vector3 = (guns[i] as Node3D).global_basis.orthonormalized() * Vector3.FORWARD
	var off := bore.angle_to(to)
	var cone := deg_to_rad(Allies.MECH_CONE)
	return to if off <= cone else bore.slerp(to, cone / off).normalized()
