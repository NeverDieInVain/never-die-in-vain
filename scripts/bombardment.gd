class_name Bombardment
extends Node3D
## The fleet's bombardment of a BETA-held shore (2026-10-18, the Developer: "add some battleships firing their main
## cannons at a beta filled shore"): the battleships (scripts/battleship.gd) fire timed salvos on the mass; the
## shells fly real arcs; the Laser-class shoot some of them down (the game's own LaserNet.intercept: the nearest
## charged Laser-class with a clear line burns it, then recharges); the rest land in the BETA.
##
## Everything it draws or does is the game's: DefenceFx (flashes, smoke, debris arcs), Bombing.explosion (the
## fireball, ring, smoke, crater, dirt and the boom), Gore (dirt, craters, the bursts), the Swarm's own deaths
## (blast_kill: gore bursts and corpses; the nearest Tank-class thrown end over end, Swarm._tumble_start) and the
## zone's Sea (splashes). Its own: the shells (one MultiMesh of faint streaks), the muzzle shockwave rings on the
## water, the muzzle flash lights.
## 2026-10-25 (the Developer on the trailer: "yellow nerf darts falling on them; explosions weak and tiny"): the shells
## are fast faint streaks now (shaders/shell_streak.gdshader; 8 s to the beach on a steeper, faster arc, not 12), and each lands as a big gun's
## shell should (ShellImpact: the flash, the fireball, the column of earth, the dust skirt, the shockwave ring, the
## fragments, the crater; the Tank-class round it flung end over end, the rest within KILL_R burst).
##
##   var b := Bombardment.new(); add_child(b)
##   b.setup(ships, fx, {"gap": 8.0, "first": 3.0, "tof": 12.0}); b.aim_points = [...]   (world points to shell)
## Every salvo: each ship lays on a point (a live BETA from the mass near aim_points), then fires every turret
## that bears, rippled. Signals for cameras: salvo(ship, turret), shell_landed(at, in_water), shot_down(at).

signal salvo(ship: Battleship, turret: int)
signal shell_landed(at: Vector3, in_water: bool)
signal shot_down(at: Vector3)

const SHELL_MAX := 96
const FORT_DMG := 150.0  # into a Fort-class's knees within KILL_R (FortClass.splash: less the farther; KNEE_HP 120)
const KILL_R := 45.0  # m: BETA within this die outright (the nearest burst in gore)
const THROW_R := 80.0  # m: the Tank-class out to this are flung (the few the swarm can tumble)
const THROW_N := 6
const BLAST_SIZE := 38.0  # m: ShellImpact's size for a 46 cm shell
const STREAK_S := 0.05  # s of flight the streak smears over (the eye's / the lens's blur)

var ships: Array = []
var fx  # DefenceFx
var aim_points: Array = []  # world points the guns are laid near
var gap := 8.0  # s between a ship's salvos
var spread := 220.0  # m either way its aim wanders off the point (was 35, then 160; the Developer 2026-11-07: "spread out the artillery fire a little so its not so clumped up")
const PICK_R := 650.0  # m: the BETA a salvo goes for are any within this of the aim point, not the nearest to it (that piled every salvo on one spot)
## THE FORT-CLASS AS TARGETS (the Developer 2026-11-07: "have the ships target the fort class, they still miss, shells get shot down by
## laser class, but they help"): while fort_r > 0, a share of the salvos (fort_share) go for a live Fort-class within fort_r of fort_c,
## where it is as the guns are laid, wandering FORT_SPREAD m either way: most fall wide; the Laser-class burn some as ever.
var fort_c := Vector3.ZERO
var fort_r := 0.0
var fort_share := 0.5
const FORT_SPREAD := 110.0
var fort_salvos := 0
var first := 3.0  # s: the first salvo
var stagger := 1.3  # s between the ships' salvos
var ripple := 0.35  # s between a salvo's turrets
var tof := 8.0  # s each shell flies
var lay_lead := 3.5  # s the guns are laid before they fire
var light_k := maxf(1.0 - Weather.dark, 0.3):  # the ambient light on the smoke and the water ring (night: ~0.3)
	set(v):
		light_k = v
		for r: Array in _rings:
			((r[0] as MeshInstance3D).mesh as PlaneMesh).material.set_shader_parameter("light", v * v)  # (the foam's white: dimmer still)
var running := false
## far (the fleet's ships down the coast on the other beaches, ZoneFleet "far_bombard"): the shells land as the
## flashes and smoke alone (no game blast, no BETA killed, no crater), heard as "distant", no muzzle lights.
var far := false
## danger (a Callable(point) -> bool, ZoneFleet's): true where a shell would fall on our own (the flight, the
## landing force): the salvo is checked, the guns laid again on the next pick (CHECK_FIRE_WAIT s).
var danger: Callable
const CHECK_FIRE_WAIT := 2.5
const PICK_TRIES := 8  # picks a laying tries before it's a check fire
var checked := 0
const LOG_S := 30.0  # s between the log's FLEET summaries (salvos fired, held, ships silenced)
var _log_t := LOG_S
var _salvos := 0
var _rerolls := 0  # layings whose first pick was on our own (each one a check fire before 2026-11-28)
## Tests: --bship-no=boom,land leaves out the game's explosion / this impact's own columns (to see which draws what).
var _dbg_no: PackedStringArray = (func():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bship-no="):
			return a.substr(11).split(",")
	return PackedStringArray()).call()
var clock := 0.0
var shots := 0
var downed := 0
var landed := 0

var _plan: Array = []  # per ship: {"next": t, "laid_for": t, "wait": s, "turret": i}
var _shells: Array = []  # {"p0", "v", "t", "life", "check", "slot"}
var _mm: MultiMesh
var _free: Array[int] = []
var _rings: Array = []  # [MeshInstance3D, age]
var _ring_i := 0
var _lights := {}  # ship -> [OmniLight3D, energy]
var _rng := RandomNumberGenerator.new()


# --- THE SAME SALVOS FOR EVERYONE (docs/MP_AUDIT.md 17, the Developer 2026-12-02: "fix all 17 in order"). Each machine ran the
# bombardment on its own: its own picks off its own view of the BETA, so the shells fell in different places; and a guest's
# shells called LaserNet.intercept, whose beam goes to everyone and put the HOST's Laser-class on recharge (phantom beams, the
# host's lasers kept busy by shells that kill nothing). Now the host's are the ones: it sends where each ship lays ("flt" lay)
# and which shells its Laser-class burned ("flt" burn); a guest lays only on the host's word, never asks the lasers, and burns
# its own copy of a shell where the host's was.
static var all: Array = []
var net_lays := 0  # (tests) a guest: salvos laid on the host's word
var _net_burns: Array = []  # a guest: [point, clock] the host's Laser-class burned a shell at
const NET_BURN_R := 160.0  # m: its own copy of that shell is the one this near
const NET_BURN_KEEP := 1.5  # s


static func _guest() -> bool:
	return Net.online() and not Net.is_host()


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


## A guest: the host's word (main_net's sortie events: "flt").
static func on_net(d: Dictionary) -> void:
	var bi := int(d.get("b", 0))
	if bi < 0 or bi >= all.size() or not is_instance_valid(all[bi]):
		return
	var b: Bombardment = all[bi]
	if d.has("lay"):
		var i := int(d["lay"][0])
		if i >= 0 and i < b._plan.size() and i < b.ships.size() and d["lay"][1] is Vector3:
			var p: Dictionary = b._plan[i]
			(b.ships[i] as Battleship).lay(d["lay"][1], b.tof)
			p["laid"] = true
			p["wait"] = 0.0
			p["next"] = b.clock + b.lay_lead  # (the host fires lay_lead after it lays)
			b.net_lays += 1
			if b.net_lays <= 3:
				LogBatch.out("FLEET (a guest) ship %d lays on the host's word at (%.0f, %.0f)" % [i, (d["lay"][1] as Vector3).x, (d["lay"][1] as Vector3).z])
	elif d.has("burn") and d["burn"] is Vector3:
		b._net_burns.append([d["burn"], b.clock])


func setup(p_ships: Array, p_fx, cfg := {}) -> void:
	ships = p_ships
	fx = p_fx
	gap = float(cfg.get("gap", gap))
	first = float(cfg.get("first", first))
	stagger = float(cfg.get("stagger", stagger))
	tof = float(cfg.get("tof", tof))
	_rng.seed = int(cfg.get("seed", 46))
	_plan.clear()
	for i in ships.size():
		_plan.append({"next": first + i * stagger, "laid": false, "wait": 0.0})
		var s: Battleship = ships[i]
		s.fired.connect(_on_fired)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.7, 0.35)
		l.omni_range = 260.0
		l.omni_attenuation = 1.2
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.light_volumetric_fog_energy = EnvFx.fx_fog(0.6)  # (VOLUMETRIC HAZE: the broadside lights the sea haze)
		l.visible = false
		add_child(l)
		_lights[s] = [l, 0.0]
	_build_shells()
	_build_rings()


func start() -> void:
	running = true
	clock = 0.0


func _process(dt: float) -> void:
	if running:
		clock += dt
		for i in ships.size():
			_ship_step(i, dt)
		_log_t -= dt
		if _log_t <= 0.0 and not far:
			_log_t = LOG_S
			var sil := 0
			for sh in ships:
				if (sh as Battleship).silenced:
					sil += 1
			LogBatch.out("FLEET %.0f s: %d salvos (%d laid again off our own), %d check fires (our own under every pick), %d of %d battleships silenced, %d points; shells %d fired, %d shot down, %d landed" % [clock, _salvos, _rerolls, checked, sil, ships.size(), aim_points.size(), shots, downed, landed])
	_fly(dt)
	_rings_step(dt)
	for s in _lights:
		var e: Array = _lights[s]
		e[1] = maxf(float(e[1]) - dt * 40.0, 0.0)
		var l: OmniLight3D = e[0]
		l.light_energy = e[1]
		l.visible = e[1] > 0.05


# --- The salvos -------------------------------------------------------------------------------------------------

func _ship_step(i: int, dt: float) -> void:
	var p: Dictionary = _plan[i]
	var s: Battleship = ships[i]
	if s.silenced:
		return
	if not p["laid"] and _guest():
		return  # (a guest lays on the host's word: on_net)
	if not p["laid"] and clock >= float(p["next"]) - lay_lead:
		var tgt := _pick_target()
		var tries := 1
		while danger.is_valid() and danger.call(tgt) and tries < PICK_TRIES:
			tgt = _pick_target()  # (another of the points, another body: the Developer's playtest 2026-11-28 21:54 #3, "why do the battleships stop
			tries += 1  # firing": one pick near our own held the ship's whole salvo; only every pick on our own is a check fire now)
		if tries > 1:
			_rerolls += 1
		if danger.is_valid() and danger.call(tgt):
			checked += 1
			p["next"] = clock + lay_lead + CHECK_FIRE_WAIT  # (check fire: our own are there; lay again shortly)
			return
		s.lay(tgt, tof)
		p["laid"] = true
		p["wait"] = 0.0
		if Net.online() and Net.is_host():
			Net.send_sortie_ev("flt", {"b": all.find(self), "lay": [i, tgt]})
	if p["laid"] and clock >= float(p["next"]):
		# Every turret that bears and is laid (or has had 3 s more to get there), rippled.
		var ready := true
		for t in s.turrets.size():
			if s.bears(t) and not s.laid(t):
				ready = false
		p["wait"] = float(p["wait"]) + dt
		if ready or float(p["wait"]) > 6.0:
			var k := 0
			for t in s.turrets.size():
				if s.bears(t):
					get_tree().create_timer(ripple * k, false).timeout.connect(s.fire.bind(t))
					k += 1
			p["next"] = float(p["next"]) + gap + float(p["wait"])
			p["laid"] = false
			_salvos += 1


## A point in the mass to shell: a live BETA near one of the aim points (so the rounds fall where the bodies are).
func _pick_target() -> Vector3:
	if fort_r > 0.0 and _rng.randf() < fort_share:
		var forts: Array = []
		for f in FortClass.all:
			if is_instance_valid(f) and not f.dead and f.awake and not f.submerged and Vector2(f.pos.x - fort_c.x, f.pos.z - fort_c.z).length() < fort_r:  # (awake: a sleeping one shelled would wake early)
				forts.append(f)
		if not forts.is_empty():
			fort_salvos += 1
			var fp: Vector3 = (forts[_rng.randi() % forts.size()] as FortClass).pos
			fp += Vector3(_rng.randf_range(-FORT_SPREAD, FORT_SPREAD), 0.0, _rng.randf_range(-FORT_SPREAD, FORT_SPREAD))
			fp.y = Terrain.height(fp.x, fp.z)
			LogBatch.out("FLEET salvo %d on a Fort-class (%d awake in reach)" % [fort_salvos, forts.size()])
			return fp
	var base: Vector3 = aim_points[_rng.randi() % aim_points.size()] if not aim_points.is_empty() else Vector3.ZERO
	var sw = Game.swarm
	if sw != null and not sw.creatures.is_empty():
		for n in 24:
			var c: Dictionary = sw.creatures[_rng.randi() % sw.creatures.size()]
			if not Swarm.balive(c) or Swarm.bkind(c) == "laser":
				continue
			var b: Dictionary = sw.blobs[Swarm.bblob(c)]
			var w: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else (b["pos"] as Vector3) + Swarm.boff(c)
			if Vector2(w.x - base.x, w.z - base.z).length() < PICK_R:
				base = w  # (the first live one in reach of the point: a different body each salvo)
				break
	base += Vector3(_rng.randf_range(-spread, spread), 0.0, _rng.randf_range(-spread, spread))  # (the Developer 2026-11-04: "spread out the fire from the ships guns so its not so concentrated and accurate")
	base.y = Terrain.height(base.x, base.z)
	return base


func _on_fired(s: Battleship, turret: int, shells: Array) -> void:
	shots += 1
	salvo.emit(s, turret)
	var first_shell: Dictionary = shells[0]
	var dir: Vector3 = first_shell["dir"]
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	for sh: Dictionary in shells:
		var m: Vector3 = sh["pos"]
		var d: Vector3 = sh["dir"]
		var dl := float(sh["delay"])
		# The muzzle blast: a white-hot core, the orange fireball pushed out along the bore, the smoke rolling after.
		fx.flash(m + d * 6.0, 10.0, 34.0, 0.16, Color(1.0, 0.92, 0.7, 1.0), dl)
		fx.flash(m + d * 22.0, 18.0, 62.0, 0.34, Color(1.0, 0.52, 0.16, 0.95), dl)
		fx.flash(m + d * 40.0, 12.0, 46.0, 0.42, Color(1.0, 0.38, 0.1, 0.7), dl + 0.04)
		for k in 5:
			fx.smoke(m + d * (12.0 + k * 15.0) + Vector3(0, k * 1.5, 0), 14.0 + k * 3.0, 52.0 + k * 10.0, 7.0 + k * 1.2,
				_lit(Color(0.4, 0.38, 0.36, 0.72)), dl + 0.06 + k * 0.03)
		_launch(m, sh["vel"], dl)
	if far:
		return  # (a ship 10 km down the coast: her flash and smoke are all there is to see of her from here)
	# The pressure wave flattening the sea beside her, the flash on her side, the thunder.
	var wpos := first_shell["pos"] as Vector3 + flat * 30.0
	wpos.y = 0.0
	_ring(wpos, 150.0)
	var e: Array = _lights[s]
	(e[0] as OmniLight3D).global_position = (first_shell["pos"] as Vector3) + flat * 15.0 + Battleship.render_off(self)
	e[1] = 14.0
	if Game.boom:
		Game.boom.play_explosion("carpet", first_shell["pos"])


# --- The shells ---------------------------------------------------------------------------------------------------

func _build_shells() -> void:
	# (a 46 cm round: a faint thread of light STREAK_S s of its flight long, turned to the camera in the shader)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/shell_streak.gdshader")
	mat.set_shader_parameter("width", 0.8)
	mat.set_shader_parameter("tint", Color(1.0, 0.88, 0.72, 0.8))
	plane.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = plane
	_mm.instance_count = SHELL_MAX
	for i in SHELL_MAX:
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_free.append(i)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-40000, -500, -40000), Vector3(80000, 6000, 80000))
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (moved every frame, not every tick)
	add_child(mmi)


func _launch(p0: Vector3, v: Vector3, delay: float) -> void:
	if _free.is_empty():
		return
	var g: float = ships[0].g if not ships.is_empty() else 15.7
	# Fly it until it comes down (on land or water); the Laser-class get one look at it on the way down.
	var life := tof * 1.5
	_shells.append({"p0": p0, "v": v, "t": -delay, "g": g, "life": life, "check": tof * _rng.randf_range(0.55, 0.8), "looked": false, "slot": _free.pop_back()})


func _fly(dt: float) -> void:
	if not _net_burns.is_empty():
		_net_burns = _net_burns.filter(func(nb): return clock - float(nb[1]) < NET_BURN_KEEP)
	var i := 0
	while i < _shells.size():
		var s: Dictionary = _shells[i]
		s["t"] = float(s["t"]) + dt
		var t: float = s["t"]
		if t < 0.0:
			i += 1
			continue
		var v0: Vector3 = s["v"]
		var g: float = s["g"]
		var p: Vector3 = (s["p0"] as Vector3) + v0 * t - Vector3(0, 0.5 * g * t * t, 0)
		var v := v0 - Vector3(0, g * t, 0)
		var gone := false
		if not s["looked"] and not far and t >= float(s["check"]):
			s["looked"] = true
			# (spare_busy: a Laser-class with a TSF over its line lets the shell by, the Developer 2026-11-18: "a TSF close by
			# should be the bigger target". Its look is already late in the flight (check 0.55-0.8), and no SHELL_REACH here:
			# the fleet's shells come down on the Laser-class's own shore)
			if not _guest() and Game.lasers != null and Game.lasers.intercept(p, INF, true):
				_burn(p)
				gone = true
				if Net.online():
					Net.send_sortie_ev("flt", {"b": all.find(self), "burn": p})
		if not gone and not _net_burns.is_empty():  # (a guest: the host's Laser-class burned one here: this machine's copy of it)
			for nb in _net_burns:
				if (nb[0] as Vector3).distance_to(p) < NET_BURN_R:
					_net_burns.erase(nb)
					_burn(p)
					gone = true
					break
		if not gone:
			var ground := Terrain.height(p.x, p.z)
			var surf := maxf(ground, Terrain.sea_level if Terrain.has_sea() else -INF)
			if p.y <= surf or t > float(s["life"]):
				_land(Vector3(p.x, surf, p.z), ground < Terrain.sea_level - 0.5 and Terrain.has_sea(), v)
				gone = true
		if gone:
			_mm.set_instance_transform(int(s["slot"]), Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			_free.append(int(s["slot"]))
			_shells.remove_at(i)
			continue
		_mm.set_instance_transform(int(s["slot"]), streak_xf(p, v, STREAK_S))
		i += 1


## A shell's streak (shaders/shell_streak.gdshader): its head at p, smeared back along v over `smear` s.
static func streak_xf(p: Vector3, v: Vector3, smear: float) -> Transform3D:
	var sp := maxf(v.length(), 0.001)
	var dir := v / sp
	var L := clampf(sp * smear, 4.0, 60.0)
	var x := dir.cross(Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, x.cross(dir), -dir * L), p - dir * L * 0.5)


## A smoke or spray colour in the scene's light (light_k).
func _lit(c: Color) -> Color:
	return Color(c.r * light_k, c.g * light_k, c.b * light_k, c.a)


## Burned in the air by a Laser-class: an airburst, a smudge of smoke, the crack late.
func _burn(p: Vector3) -> void:
	downed += 1
	fx.flash(p, 10.0, 48.0, 0.3, Color(1.0, 0.8, 0.55, 1.0))
	fx.flash(p, 6.0, 30.0, 0.6, Color(1.0, 0.35, 0.12, 0.8))
	# (the smudge: a ragged cluster of lighter, thinner puffs that thin out fast; the Developer 2026-11-09, "whats this black rcircle above the TSFs head": one 46 m dark puff read as a perfect black ball hung in the sky)
	for k in 5:
		var so := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.8), _rng.randf_range(-1, 1)) * 14.0
		var sg := _rng.randf_range(0.3, 0.42)
		fx.smoke(p + so, _rng.randf_range(6.0, 10.0), _rng.randf_range(20.0, 32.0), _rng.randf_range(3.5, 5.0), _lit(Color(sg, sg * 0.95, sg * 0.9, 0.4)), _rng.randf_range(0.0, 0.25))
	for k in 6:
		var a := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.4), _rng.randf_range(-1, 1)).normalized()
		fx.arc(p, a * _rng.randf_range(40.0, 90.0), 9.8, _rng.randf_range(1.2, 2.4), 8.0, Color(1.0, 0.55, 0.2, 1.0))
	if Game.boom:
		Game.boom.play_explosion("distant", p)
	shot_down.emit(p)


## A 46 cm shell lands: in the water, a column of spray; ashore, the blast, the dirt and gore thrown up, the BETA
## near it dead (the closest few flung), the crater.
func _land(at: Vector3, in_water: bool, v: Vector3) -> void:
	landed += 1
	if in_water:
		Sea.splash(at, 26.0, 22, 42.0)
		Sea.splash(at, 12.0, 10, 70.0)
		fx.smoke(at + Vector3(0, 25, 0), 18.0, 46.0, 4.0, _lit(Color(0.85, 0.88, 0.9, 0.7)))
		if Game.boom:
			Game.boom.play_explosion("shell", at)
		shell_landed.emit(at, true)
		return
	if far:
		fx.flash(at, 20.0, 90.0, 0.5, Color(1.0, 0.7, 0.4, 1.0))
		fx.flash(at, 30.0, 120.0, 1.0, Color(1.0, 0.4, 0.12, 0.8), 0.05)
		for k in 3:
			fx.smoke(at + Vector3(0, 20.0 + k * 25.0, 0), 30.0, 110.0, 14.0, _lit(Color(0.3, 0.28, 0.26, 0.75)), 0.1 + k * 0.15)
		if Game.boom:
			Game.boom.play_explosion("distant", at)
		shell_landed.emit(at, false)
		return
	if not _dbg_no.has("boom"):
		ShellImpact.blast(fx, at, BLAST_SIZE, 0.0, light_k, Vector3.INF, ShellImpact.NAVAL, v)  # (its own look and a crater: the Developer 2026-12-10)
		if Game.boom:
			Game.boom.play_explosion("naval", at)  # (a 46 cm shell: its own colossal boom on the big blast's stack, heard across the bay)
	_kill(at)
	shell_landed.emit(at, false)


## The BETA it catches: the Tank-class out to THROW_R flung end over end (their deaths with a lift and a throw:
## Swarm._die's tumble), the rest within KILL_R dead (Swarm.blast_kill: the nearest burst in gore, corpses).
func _kill(at: Vector3) -> void:
	var sw = Game.swarm
	if sw == null:
		return
	ShellImpact.throw_tanks(sw, at, THROW_R, THROW_N)
	sw.blast_kill(at, KILL_R)
	if not FortClass.all.is_empty():
		FortClass.splash_all(at, KILL_R, FORT_DMG)  # (a 46 cm shell on a Fort-class: its knees in reach hurt, the Developer 2026-11-05: "ship artillery can start shifting targets to the fort class")


# --- The muzzle shockwave on the water ----------------------------------------------------------------------------

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
instance uniform float k = 1.0; // 0..1 the ring's life
uniform float light = 1.0;
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float front = 0.25 + 0.75 * sqrt(k);
	float band = smoothstep(0.0, 0.05, r - (front - 0.16)) * (1.0 - smoothstep(0.0, 0.05, r - front));
	float inner = (1.0 - smoothstep(0.0, front, r)) * 0.25; // the flattened, darkened water inside it
	ALBEDO = mix(vec3(0.05, 0.06, 0.07), vec3(0.92, 0.94, 0.95), band) * light;
	ALPHA = (band * 0.4 + inner) * (1.0 - k) * step(r, 1.0);
}
"""


func _build_rings() -> void:
	var sh := Shader.new()
	sh.code = RING_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	plane.material = mat
	for n in 8:
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_rings.append([mi, 99.0, 1.0])


func _ring(at: Vector3, radius: float) -> void:
	var r: Array = _rings[_ring_i]
	_ring_i = (_ring_i + 1) % _rings.size()
	var mi: MeshInstance3D = r[0]
	mi.global_position = at + Vector3(0, 0.6, 0) + Battleship.render_off(self)
	r[1] = 0.0
	r[2] = radius
	mi.visible = true


func _rings_step(dt: float) -> void:
	for r: Array in _rings:
		if float(r[1]) > 1.2:
			continue
		r[1] = float(r[1]) + dt
		var k := clampf(float(r[1]) / 1.1, 0.0, 1.0)
		var mi: MeshInstance3D = r[0]
		mi.scale = Vector3.ONE * float(r[2])
		mi.set_instance_shader_parameter("k", k)
		mi.visible = k < 1.0
