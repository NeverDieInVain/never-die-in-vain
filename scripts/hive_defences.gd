class_name HiveDefences
extends Node3D
## THE HIVE'S OWN DEFENCES (the Developer 2026-11-06: "build some various interesting inner hive features like defence pustules filled with acid, a turret
## node with a stinger that tries to slap or stab TSFs at proximity"; "superior will have a tentacle type attack similar to the fort class but with multiple
## tentacles"). From the layout's "defences" and "superior" (tools/gen_hive_trunk.py). The tails are the Fort-class's cord, its mesh and its shader, its
## curve from FortClass.pose_cord_on: one tail's behaviour here (a table of them), for the turrets and the Superior alike.
##
## A TAIL: rests swaying; a machine in reach and in sight: AIM (it homes, a tone at the warning), STRIKE (a lunge at that spot); a machine still at the spot
## is run through, near it's slammed. Close in, a turret SLAPs instead: a sweep round it. Then it pulls back and waits.
## Rounds count, as on a gate: a pustule takes few, a turret many. The Superior's tails can't be hurt yet: it has no mission.
##
## A PUSTULE: a machine close, or a round into it: it swells (the tell, BURST_T) and bursts: a cloud of acid (CLOUD_T, CLOUD_R) that eats whatever's in it, and
## sets off the next one along if that's close enough.

const PUSTULE_HP := 5
const PUSTULE_NEAR := 42.0  # m: a machine this close sets it off
const BURST_T := 0.9
const CLOUD_T := 9.0
const CLOUD_R := 58.0
const CLOUD_DPS := 7.0  # hull a second, on the part it's eating
const PUSTULE_RADIUS := 24.0  # m: its body, for rounds
const CHAIN_R := 75.0
const TURRET_HP := 70
const TURRET_RADIUS := 22.0

# One tail's numbers: [reach, root's height off its base, its girth, aim time, warning, cool, tracks across at m/s, kills on the stab, damage on the stab, slam radius]
const TURRET := {"reach": 150.0, "up": 22.0, "girth": 1.0, "aim": 1.3, "warn": 0.7, "strike": 0.22, "retract": 0.9, "cool": 2.6, "track": 80.0, "kill": false, "stab_dmg": 70.0, "stab_r": 9.0, "slam_r": 17.0, "slam_dmg": 28.0, "shove": 40.0, "slap_r": 58.0, "rest": 34.0}
const SUPERIOR := {"reach": 1500.0, "up": 0.0, "girth": 14.0, "aim": 1.8, "warn": 0.9, "strike": 0.34, "retract": 1.4, "cool": 3.5, "track": 95.0, "kill": true, "stab_dmg": 999.0, "stab_r": 13.0, "slam_r": 30.0, "slam_dmg": 45.0, "shove": 55.0, "slap_r": 0.0, "rest": 270.0}
const SUPERIOR_TAILS := 8
## CO-OP (NET_PROTOCOL 91): the host runs them (the other players are prey too); clients are told by the fx "hv" (HiveTunnels.on_fx:
## a: code, index, slot; b: a point or a push) and play the same tails and pustules out, hurting only their own machine: a client's
## acid is its own, a tail's blow on it comes as HV_SLAM / HV_STAB and lands here as it would on the host's. A client's rounds into
## a pustule or a turret go to the host (HV_RD_*).
const HV_SET_OFF := 0  # a pustule swells (b.x: how far along already)
const HV_TURRET_DOWN := 1
const HV_GATE_OPEN := 2  # (HiveTunnels)
const HV_AIM := 3  # a tail goes for slot
const HV_STRIKE := 4  # ... and strikes at b
const HV_SLAP := 5  # a turret's sweep (b.x: where it starts)
const HV_RD_PUSTULE := 6  # a client's round into one (client -> host)
const HV_RD_TURRET := 7
const HV_RD_GATE := 8  # (HiveTunnels)
const HV_SLAM := 9  # slot is slammed (index: 0 a turret's, 1 the Superior's; b: away)
const HV_STAB := 10  # slot is run through by tail index
const HV_RUMBLE := 11  # the rock shakes at b, index how hard (HiveDirector: a surge on its way)
var authority := true
var _net_test := "--tunnel-net-test" in OS.get_cmdline_user_args()  # (tests: at 12 s the host sets off the pustule nearest another player, turns
var _nt_done := false  # the nearest turret's tail on them and opens gate 0; a client logs what it's told and what hurts it)
var _nt_hurt := {}

static var live: HiveDefences = null
var space  # HiveTunnels
var _pustules: Array = []
var _turrets: Array = []
var _tails: Array = []
var _clouds: Array = []  # {p, t, fx}
var _mechs: Array = []
var _sup: Dictionary = {}
var _sup_mat: ShaderMaterial = null
var _t := 0.0
var _tone: AudioStreamPlayer = null
var _log := "--hive-defence-log" in OS.get_cmdline_user_args()
var bursts := 0
var strikes := 0
static var ai_round := false  # the round Weapons is tracing now is an AI pilot's
var hits := 0


func setup(layout: Dictionary) -> void:
	authority = not Net.online() or Net.is_host()
	for d in layout.get("defences", []):
		var p := Vector3(float(d["p"][0]), float(d["p"][1]), float(d["p"][2]))
		if String(d["kind"]) == "pustule":
			_pustules.append({"p": p, "prop": int(d["prop"]), "hp": PUSTULE_HP, "state": 0, "t": 0.0, "sec": int(d.get("sec", -1)), "i": _pustules.size()})
		else:
			var tail := _make_tail(p + Vector3(0, float(TURRET["up"]), 0), Vector3.UP, TURRET, int(d["prop"]))
			tail["sec"] = int(d.get("sec", -1))
			_turrets.append({"p": p, "prop": int(d["prop"]), "hp": TURRET_HP, "tail": tail, "i": _turrets.size()})
	if layout.has("superior"):
		_build_superior(layout["superior"])
	LogBatch.out("HIVE DEFENCES: %d pustules, %d turrets, %d tails" % [_pustules.size(), _turrets.size(), _tails.size()])


func _enter_tree() -> void:
	live = self


## HiveTunnels: what's drawn has changed. A tail is its own node with a cull margin that never culls it.
func sections_changed() -> void:
	var vis: PackedByteArray = space.sec_vis
	for t in _tails:
		var i := int(t["sec"])
		(t["mi"] as MeshInstance3D).visible = bool(t["alive"]) and (i < 0 or vis[i] == 1)


func _main():
	var nd = Game.world_root
	while nd != null and nd.get("hud") == null:
		nd = nd.get_parent()
	return nd


## A tail's warned and coming at you: the Fort-class's own STRIKE IMMINENT.
func draw_hud(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	for tail in _tails:
		if tail["alive"] and tail["warned"] and tail["who"] == Game.player and String(tail["state"]) in ["aim", "strike"]:
			var main_ = _main()
			if main_ != null:
				FortClass.draw_strike_warning(main_.hud, ci, f, w, h, tail["tip"], (tail["tip"] as Vector3).distance_to(_torso(Game.player)), _t)
			return


## The wing's pick when no BETA's about (Wingman._pick_target): a turret close enough to matter, or a pustule from outside its cloud.
func pick_for(eye: Vector3, r: float) -> Dictionary:
	var best := {}
	var bd := r * r
	for tr in _turrets:
		if int(tr["hp"]) > 0:
			var q: Vector3 = (tr["p"] as Vector3) + Vector3(0, 13, 0)
			var d2 := q.distance_squared_to(eye)
			if d2 < bd and not space.ray(eye, q).is_finite():
				bd = d2
				best = _def_target(tr, q, "tower")
	if not best.is_empty():
		return best
	for pu in _pustules:
		if int(pu["state"]) == 0:
			var q: Vector3 = (pu["p"] as Vector3) + Vector3(0, 14, 0)
			var d2 := q.distance_squared_to(eye)
			if d2 < bd and d2 > (CLOUD_R + 40.0) * (CLOUD_R + 40.0) and not space.ray(eye, q).is_finite():
				bd = d2
				best = _def_target(pu, q, "tank")
	return best


## The Superior, for the wing's guns (Boss): {} none to shoot at from there.
func boss_pick(_eye: Vector3, _r: float) -> Dictionary:
	return {}


func _def_target(d: Dictionary, at: Vector3, kind_name: String) -> Dictionary:
	if not d.has("tgt"):
		d["tgt"] = {"def": d, "kind": "grappler" if kind_name == "tower" else "tank", "alive": true, "detached": true, "pos": at}
	return d["tgt"]


## Her target brought up to date (Wingman._shoot).
static func refresh(t: Dictionary) -> void:
	var d: Dictionary = t["def"]
	t["alive"] = int(d.get("hp", 0)) > 0 and int(d.get("state", 0)) != 2


func _exit_tree() -> void:
	if live == self:
		live = null
	for t in _tails:
		if is_instance_valid(t["mi"]):
			t["mi"].queue_free()


func _build_superior(d: Dictionary) -> void:
	var p := Vector3(float(d["p"][0]), float(d["p"][1]), float(d["p"][2]))
	_sup = {"p": p, "h": float(d["h"]), "r": float(d["r"])}
	# (a smaller one, "scale" of the trunk's: its tails and their reach with it)
	var sk := float(d.get("scale", 1.0))
	var spec := SUPERIOR
	if sk != 1.0:
		spec = SUPERIOR.duplicate()
		for key in ["reach", "girth", "rest"]:
			spec[key] = float(SUPERIOR[key]) * sk
	var home: Node3D = space.section_node(d)  # (out of sight with its section)
	_sup_mat = ShaderMaterial.new()
	_sup_mat.shader = load("res://shaders/hive_superior.gdshader")
	var meshes: Dictionary = space._meshes("res://assets/hive/core/hive_superior.glb")
	for lod in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = meshes.get("superior_lod%d" % lod)
		mi.material_override = _sup_mat
		mi.position = p
		mi.scale = Vector3.ONE * sk
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_begin = 0.0 if lod == 0 else 1800.0
		mi.visibility_range_end = 1800.0 if lod == 0 else 0.0
		home.add_child(mi)
	# its light: the room is lit from its foot
	var ol := OmniLight3D.new()
	ol.position = p + Vector3(0, 90, 0) * sk
	ol.light_color = Color(0.32, 0.9, 0.82)
	ol.light_color = Color(0.55, 0.9, 0.86)
	ol.light_energy = 1.0
	ol.omni_range = 1600.0 * maxf(sk, 0.7)
	ol.omni_attenuation = 1.1
	home.add_child(ol)
	# the tails, out of its crown: thin and long
	var crown := p + Vector3(0, float(d["h"]) - 24.0 * sk, 0)
	var count := int(d.get("stingers", SUPERIOR_TAILS))
	for i in count:
		var a := float(i) / count * TAU
		var dir := Vector3(cos(a) * 0.55, 1.0, sin(a) * 0.55).normalized()
		var tail := _make_tail(crown + Vector3(cos(a), 0, sin(a)) * (64.0 + 42.0 * (i % 3)) * sk, dir, spec, -1)
		tail["delay"] = float(i) * 0.9
		tail["sec"] = int(d.get("sec", -1))
		if i == 0 and not d.has("stingers"):  # (the one with the eyes: it only looks)
			tail["eyes"] = true
			var em := MeshInstance3D.new()
			em.mesh = meshes.get("superior_eyes")
			var mat := ShaderMaterial.new()
			mat.shader = load("res://shaders/hive_eye.gdshader")
			em.material_override = mat
			tail["eye_k"] = 4.0 * sk
			home.add_child(em)
			tail["eye_node"] = em


func _make_tail(root: Vector3, d0: Vector3, spec: Dictionary, prop: int) -> Dictionary:
	var sc: PackedScene = load("res://assets/beta/fort/fort_tentacle.glb")
	var inst := sc.instantiate()
	var src: MeshInstance3D = inst.find_children("*", "MeshInstance3D", true, false)[0]
	var mi := MeshInstance3D.new()
	mi.mesh = src.mesh
	inst.free()
	var tm := ShaderMaterial.new()
	tm.shader = load("res://shaders/fort_tentacle.gdshader")
	tm.set_shader_parameter("seg", FortClass.TENT_LEN / float(FortClass.JOINTS - 1))
	tm.set_shader_parameter("rest_len", FortClass.TENT_LEN)
	tm.set_shader_parameter("sting_from", FortClass.STING_FROM)
	tm.set_shader_parameter("hive", true)
	mi.material_override = tm
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.world_root.add_child(mi)
	var seed_ := float(_tails.size()) * 2.399
	var tail := {"mi": mi, "mat": tm, "root": root, "d0": d0, "spec": spec, "prop": prop, "seed": seed_, "state": "rest", "t": 0.0, "delay": 0.0, "tip": root + d0 * float(spec["rest"]), "tdir": d0,
		"who": null, "aim": Vector3.ZERO, "from": Vector3.ZERO, "alive": true, "warned": false, "slap": 0.0, "sec": -1, "i": _tails.size()}
	_tails.append(tail)
	_pose(tail)
	return tail


var _tickn := 0


## How many ticks between a resting tail's: 1 with someone near enough to go for, 4 past that, 10 far down the way.
func _tail_every(tail: Dictionary) -> int:
	var root: Vector3 = tail["root"]
	var near := INF
	for mech in _mechs:
		near = minf(near, (mech.pos as Vector3).distance_squared_to(root))
	var r := float(tail["spec"]["reach"]) + 60.0
	return 1 if near < r * r else (4 if near < (r + 400.0) * (r + 400.0) else 10)


func _physics_process(dt: float) -> void:
	var t0 := Hitch.t()  # (--cpuprof / --hitchlog / the benchmark: its own section)
	_t += dt
	_mechs.clear()
	var pl = Game.player
	if pl != null and pl.alive:
		_mechs.append(pl)
	for w in Game.wing:
		if authority and (w is Wingman or (w is RemotePilot and Net.is_human(w.slot))) and w.alive and w.phase == "mech":  # (a client: only its own machine)
			_mechs.append(w)
	var hq := Hitch.ts()
	_tickn += 1
	for i in _pustules.size():
		var q: Dictionary = _pustules[i]
		# (one at rest looks round every 4th tick)
		if int(q["state"]) != 0 or ((_tickn + i) % 4 == 0 and space.sec_awake(int(q["sec"]))):
			_pustule_tick(q, dt)
	_clouds_tick(dt)
	Hitch.lap_s("def.pustules", hq)
	for i in _tails.size():
		var tail: Dictionary = _tails[i]
		if not tail["alive"]:
			continue
		var st := String(tail["state"])
		if st == "rest" or st == "cool":  # (one that's mid-strike finishes it, every tick)
			# (nobody it could reach: it sways at a quarter of the rate, further off slower still. A tail's pose is 24 joints' worth of work)
			var every := _tail_every(tail)
			if (_tickn + i) % every == 0 and (st == "cool" or space.sec_awake(int(tail["sec"]))):
				_tail_tick(tail, dt * every)
		else:
			_tail_tick(tail, dt)
	if _sup_mat != null:
		_sup_mat.set_shader_parameter("pulse", 0.2 * sin(_t * 0.7))
	if _net_test and authority and not _nt_done and _t > 12.0 and not "--tunnel-net-boss" in OS.get_cmdline_user_args():
		_net_test_force()
	if _net_test and not _sup.is_empty():
		_net_test_boss(dt)
	Hitch.lap("hive_defences", t0)


## THE WING ROUND THE HAZARDS (Wingman._tunnel_move): the way it wants to go, bent off a resting pustule's reach (round it on the side
## it's already heading) and short of a live acid cloud, which it waits out; inside a cloud, straight out of it.
const STEER_PAD := 16.0  # m past what sets a pustule off (or a cloud's edge) it keeps
const STEER_LOOK := 65.0  # m further out it starts turning
static var _steer_off := "--wing-steer-off" in OS.get_cmdline_user_args()  # (tests: the old straight line, for a before/after)
func steer(p: Vector3, want: Vector3) -> Vector3:
	if _steer_off:
		return want
	var out := want
	for cl in _clouds:
		if float(cl["t"]) <= 0.0:
			continue
		var to: Vector3 = (cl["p"] as Vector3) - p
		to.y = 0.0
		var d := to.length()
		var rr := CLOUD_R + STEER_PAD
		if d < rr:
			return (-to / maxf(d, 0.1)) * maxf(Vector2(want.x, want.z).length(), 60.0)
		if d < rr + STEER_LOOK:
			out = _bend(out, to / d, (rr + STEER_LOOK - d) / STEER_LOOK)
	for q in _pustules:
		var st := int(q["state"])
		if st == 2:
			continue
		var to: Vector3 = (q["p"] as Vector3) - p
		if absf(to.y) > 60.0:
			continue  # (another level)
		to.y = 0.0
		var d := to.length()
		var rr := (PUSTULE_NEAR if st == 0 else CLOUD_R) + STEER_PAD  # (swelling: the cloud it's about to be)
		if d < rr + STEER_LOOK and d > 0.1:
			out = _bend(out, to / d, (rr + STEER_LOOK - d) / STEER_LOOK)
	return out


func _bend(v: Vector3, dir: Vector3, k: float) -> Vector3:
	k = clampf(k, 0.0, 1.0)
	var toward := v.x * dir.x + v.z * dir.z
	if toward > 0.0:
		var side := Vector3(-dir.z, 0.0, dir.x)
		if v.x * side.x + v.z * side.z < 0.0:
			side = -side
		v += (side - dir) * toward * k  # (its closing speed turned aside)
	return v - dir * 45.0 * k * k  # (and off it, close in)


# --- the pustules ---------------------------------------------------------------------------------------------------

func _pustule_tick(q: Dictionary, dt: float) -> void:
	if int(q["state"]) == 2:
		return
	var p: Vector3 = q["p"]
	if int(q["state"]) == 0:
		if not authority:
			return  # (the host sets them off: HV_SET_OFF)
		# (a few a tick would do, but it's a handful of machines by a handful of pustules)
		for mech in _mechs:
			if (mech.pos as Vector3).distance_squared_to(p) < PUSTULE_NEAR * PUSTULE_NEAR:
				_pustule_set_off(q)
				break
		return
	q["t"] = float(q["t"]) + dt
	var k := clampf(float(q["t"]) / BURST_T, 0.0, 1.0)
	for nd in space.prop_nodes(int(q["prop"])):
		nd.scale = Vector3.ONE * (1.0 + 0.22 * k * k + 0.03 * sin(float(q["t"]) * 40.0))
	if k >= 1.0:
		_pustule_burst(q)


func _pustule_set_off(q: Dictionary, t0 := 0.0) -> void:
	if int(q["state"]) == 0:
		q["state"] = 1
		q["t"] = t0
		if authority and Net.online():
			Net.send_fx("hv", Vector3(HV_SET_OFF, int(q["i"]), 0), Vector3(t0, 0, 0))


func _pustule_burst(q: Dictionary) -> void:
	q["state"] = 2
	space.prop_gone(int(q["prop"]))
	bursts += 1
	var p: Vector3 = q["p"]
	for nd in space.prop_nodes(int(q["prop"])):
		nd.visible = false
	if Game.gore:
		Game.gore.burst(p + Vector3(0, 18, 0), 3.0, Color(0.7, 0.85, 0.15), 30, false)
	var m = _main()
	if m != null and m.get("sfx") != null:
		m.sfx.play("g_slam_hit", 2.0, 0.1, p.distance_to(Game.player.pos) if Game.player != null else 0.0)
	_clouds.append({"p": p + Vector3(0, 12, 0), "t": CLOUD_T, "fx": _cloud_fx(p + Vector3(0, 12, 0))})
	for o in _pustules:
		if int(o["state"]) == 0 and (o["p"] as Vector3).distance_to(p) < CHAIN_R:
			_pustule_set_off(o)
	if _log:
		LogBatch.out("HIVE PUSTULE burst at %s" % str(p.round()))


static var _cloud_mat: StandardMaterial3D


func _cloud_fx(at: Vector3) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 9.0
	mesh.height = 18.0
	mesh.radial_segments = 8
	mesh.rings = 4
	if _cloud_mat == null:  # (one for the run: let go, its shader went with it and the next cloud compiled it again)
		_cloud_mat = StandardMaterial3D.new()
		_cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_cloud_mat.albedo_color = Color(0.62, 0.78, 0.12, 0.13)
		_cloud_mat.vertex_color_use_as_albedo = false
	mesh.material = _cloud_mat
	c.mesh = mesh
	c.amount = 26
	c.lifetime = 3.5
	c.position = at
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	c.emission_sphere_radius = CLOUD_R * 0.6
	c.direction = Vector3.UP
	c.spread = 60.0
	c.initial_velocity_min = 2.0
	c.initial_velocity_max = 7.0
	c.gravity = Vector3.ZERO
	c.scale_amount_min = 1.0
	c.scale_amount_max = 2.2
	add_child(c)
	return c


func _clouds_tick(dt: float) -> void:
	for i in range(_clouds.size() - 1, -1, -1):
		var cl: Dictionary = _clouds[i]
		cl["t"] = float(cl["t"]) - dt
		var fx: CPUParticles3D = cl["fx"]
		if float(cl["t"]) <= 0.0:
			fx.emitting = false
			if float(cl["t"]) < -fx.lifetime:
				fx.queue_free()
				_clouds.remove_at(i)
			continue
		var at: Vector3 = cl["p"]
		for mech in _mechs:
			if mech is RemotePilot:
				continue  # (another player's acid is eaten on their own machine)
			if (mech.pos as Vector3).distance_squared_to(at) < CLOUD_R * CLOUD_R:
				_hurt(mech, ["legs", "torso"][randi() % 2], CLOUD_DPS * dt, "acid")


# --- the tails ------------------------------------------------------------------------------------------------------

func _tail_tick(tail: Dictionary, dt: float) -> void:
	var spec: Dictionary = tail["spec"]
	var root: Vector3 = tail["root"]
	tail["t"] = float(tail["t"]) + dt
	var t := float(tail["t"])
	match String(tail["state"]):
		"rest":
			_rest_tip(tail, dt)
			if float(tail["delay"]) > 0.0:
				tail["delay"] = float(tail["delay"]) - dt
			elif t > 0.25 and not tail.has("eyes") and authority:  # (a client's tails wait for the host's word: HV_AIM / HV_SLAP)
				tail["t"] = 0.0
				var who = _pick(root, float(spec["reach"]), tail)
				if who != null:
					var slap_r := float(spec["slap_r"])
					var slap: bool = slap_r > 0.0 and (who.pos as Vector3).distance_to(root) < slap_r
					var sa := atan2((who.pos as Vector3).z - root.z, (who.pos as Vector3).x - root.x) - 1.9
					_go_for(tail, who, slap, sa)
					if Net.online():
						Net.send_fx("hv", Vector3(HV_SLAP if slap else HV_AIM, int(tail["i"]), int(who.slot)), Vector3(sa, 0, 0))
		"aim":
			var who = tail["who"]
			if not is_instance_valid(who) or not who.alive:
				_to_rest(tail)
				return
			# homes: every bit of its motion along the line at once, across the line only up to its track speed (the Fort-class's own rule: the dodge is across)
			var at := _torso(who)
			var aim: Vector3 = tail["aim"]
			var off := at - aim
			var line := (at - root).normalized()
			var along := line * off.dot(line)
			var across := off - along
			tail["aim"] = aim + along + across.limit_length(float(spec["track"]) * dt)
			var poise_d := (tail["aim"] - root) as Vector3
			var poise: Vector3 = root + poise_d.normalized() * minf(poise_d.length() * 0.45, float(spec["reach"]) * 0.45) + Vector3.UP * minf(poise_d.length() * 0.15, 60.0)
			var u := clampf(t / float(spec["aim"]), 0.0, 1.0)
			tail["tip"] = (tail["from"] as Vector3).lerp(poise, u * u * (3.0 - 2.0 * u))
			tail["tdir"] = ((tail["aim"] as Vector3) - (tail["tip"] as Vector3)).normalized()
			if t > float(spec["aim"]) - float(spec["warn"]) and not tail["warned"]:
				tail["warned"] = true
				if who == Game.player:
					_warn_tone()
			if t >= float(spec["aim"]) and authority:  # (a client's holds poised for HV_STRIKE)
				tail["state"] = "strike"
				tail["t"] = 0.0
				tail["from"] = tail["tip"]
				if Net.online():
					Net.send_fx("hv", Vector3(HV_STRIKE, int(tail["i"]), 0), tail["aim"])
		"strike":
			var u := clampf(t / float(spec["strike"]), 0.0, 1.0)
			tail["tip"] = (tail["from"] as Vector3).lerp(tail["aim"], u * u)
			if u >= 1.0:
				_resolve(tail)
				tail["state"] = "back"
				tail["t"] = 0.0
				tail["from"] = tail["tip"]
		"back":
			var u := clampf(t / float(spec["retract"]), 0.0, 1.0)
			var rest := _rest_at(tail)
			tail["tip"] = (tail["from"] as Vector3).lerp(rest, u * u * (3.0 - 2.0 * u))
			tail["tdir"] = ((tail["tdir"] as Vector3).lerp(tail["d0"], u)).normalized()
			if u >= 1.0:
				tail["state"] = "cool"
				tail["t"] = 0.0
		"cool":
			_rest_tip(tail, dt)
			if t >= float(spec["cool"]):
				tail["state"] = "rest"
				tail["t"] = 0.0
		"slap":
			# a sweep round it, low, at arm's length: whatever's in the way is knocked flying
			var dur := 0.75
			var a := float(tail["slap"]) + 3.8 * clampf(t / dur, 0.0, 1.0)
			var r := float(spec["slap_r"]) * 0.8
			var tip := root + Vector3(cos(a) * r, -float(spec["up"]) * 0.45, sin(a) * r)
			tail["tip"] = tip
			tail["tdir"] = Vector3(-sin(a), 0, cos(a))
			for mech in (_mechs if authority else []):
				if not tail.get("slapped_" + str(mech.get_instance_id()), false) and _torso(mech).distance_to(tip) < float(spec["slam_r"]):
					tail["slapped_" + str(mech.get_instance_id())] = true
					_slam(mech, (_torso(mech) - root), spec)
			if t >= dur:
				for key in tail.keys():
					if String(key).begins_with("slapped_"):
						tail.erase(key)
				tail["state"] = "back"
				tail["t"] = 0.0
				tail["from"] = tail["tip"]
	if (tail["mi"] as MeshInstance3D).visible:
		_pose(tail)


## A tail goes for who: the aim (homing, then the strike), or close in a turret's slap starting at angle sa.
func _go_for(tail: Dictionary, who, slap: bool, sa: float) -> void:
	tail["t"] = 0.0
	tail["who"] = who
	tail["aim"] = _torso(who)
	tail["warned"] = false
	tail["state"] = "slap" if slap else "aim"
	tail["from"] = tail["tip"]
	if slap:
		tail["slap"] = sa


func _to_rest(tail: Dictionary) -> void:
	tail["state"] = "back"
	tail["t"] = 0.0
	tail["from"] = tail["tip"]


func _rest_at(tail: Dictionary) -> Vector3:
	var spec: Dictionary = tail["spec"]
	var d0: Vector3 = tail["d0"]
	var s := float(tail["seed"])
	var sway := Vector3(sin(_t * 0.7 + s) + 0.5 * sin(_t * 1.3 + s * 2.0), 0.3 * sin(_t * 0.9 + s * 3.0), cos(_t * 0.8 + s) + 0.5 * cos(_t * 1.1 + s * 1.5))
	# (arched over, as a scorpion's: its stinger hangs out in front, aimed down)
	var lean := Vector3(cos(s), 0.0, sin(s)) * float(spec["rest"]) * 0.7
	return (tail["root"] as Vector3) + d0 * float(spec["rest"]) + lean + sway * float(spec["rest"]) * 0.16


func _rest_tip(tail: Dictionary, dt: float) -> void:
	var want := _rest_at(tail)
	tail["tip"] = (tail["tip"] as Vector3).lerp(want, minf(dt * 1.5, 1.0))
	var d := want - (tail["root"] as Vector3)
	var hang := (Vector3(d.x, 0.0, d.z).normalized() - Vector3.UP * 0.8).normalized()
	tail["tdir"] = ((tail["tdir"] as Vector3).lerp(hang, minf(dt * 1.5, 1.0))).normalized()


func _pose(tail: Dictionary) -> void:
	var d: Vector3 = tail["tdir"]
	if d.length_squared() < 0.01:
		d = tail["d0"]
	FortClass.pose_cord_on(tail["mat"], tail["root"], tail["d0"], tail["tip"], d.normalized(), 0.0)
	(tail["mat"] as ShaderMaterial).set_shader_parameter("girth", float(tail["spec"]["girth"]))
	if tail.has("eye_node"):
		var em: MeshInstance3D = tail["eye_node"]
		em.position = tail["tip"]
		# (held up off the tail's end, turning towards you slowly: it's looking)
		var to: Vector3 = _torso(Game.player) - em.position if Game.player != null else Vector3.FORWARD
		var yaw_ := atan2(to.x, to.z)
		em.transform.basis = Basis(Vector3.UP, yaw_) * Basis(Vector3.RIGHT, 0.35) * float(tail["eye_k"])


func _pick(from: Vector3, reach: float, tail: Dictionary):
	var best = null
	var bd := reach * reach
	for mech in _mechs:
		var q := _torso(mech)
		var d2 := q.distance_squared_to(from)
		if d2 < bd and not space.ray(from, q).is_finite():
			# (the tails of one Superior spread out: not all on one machine at once)
			var taken := 0
			for o in _tails:
				if o != tail and o["who"] == mech and String(o["state"]) in ["aim", "strike"]:
					taken += 1
			if taken < 3:
				bd = d2
				best = mech
	return best


static func _torso(who) -> Vector3:
	return FortClass.torso_of(who)


func _resolve(tail: Dictionary) -> void:
	var spec: Dictionary = tail["spec"]
	var at: Vector3 = tail["aim"]
	strikes += 1
	if Game.gore:
		Game.gore.dust(at, 10.0)
	if not authority:
		return  # (the host's word on who it struck: HV_SLAM / HV_STAB)
	for mech in _mechs:
		var d := _torso(mech).distance_to(at)
		if d < float(spec["stab_r"]):
			hits += 1
			_stab(mech, tail)
		elif d < float(spec["slam_r"]):
			hits += 1
			_slam(mech, _torso(mech) - at, spec)
	if _log:
		LogBatch.out("HIVE TAIL strike at %s (%d strikes, %d hits)" % [str(at.round()), strikes, hits])


func _stab(who, tail: Dictionary) -> void:
	if who is RemotePilot:
		Net.send_fx("hv", Vector3(HV_STAB, int(tail["i"]), int(who.slot)), Vector3.ZERO)  # (another player: run through on their own machine)
		return
	var spec: Dictionary = tail["spec"]
	if bool(spec["kill"]):
		if who == Game.player:
			var m = _main()
			if m != null and not who.invuln:
				m.last_resort.impaled("THE SUPERIOR")
			return
		who._die("THE SUPERIOR")
		return
	_hurt(who, "torso", float(spec["stab_dmg"]), "fort")
	_slam(who, _torso(who) - (tail["root"] as Vector3), spec)


func _slam(who, away_in: Vector3, spec: Dictionary) -> void:
	if who is RemotePilot:
		Net.send_fx("hv", Vector3(HV_SLAM, 1 if bool(spec["kill"]) else 0, int(who.slot)), away_in)  # (another player: on their own machine)
		return
	var away := Vector3(away_in.x, 0.0, away_in.z)
	away = away.normalized() if away.length() > 0.5 else Vector3.RIGHT
	if who is PilotMech:
		var p := who as PilotMech
		if p.grounded:
			p.knock_down("HIVE", "", away * 16.0)
		else:
			p.vel += away * float(spec["shove"]) + Vector3.UP * 6.0
		p.jolt.emit(2.2)
	elif who is Wingman:
		var w := who as Wingman
		if w.agl > 2.0:
			w.vel += away * float(spec["shove"]) + Vector3.UP * 6.0
		else:
			w.knock_down("HIVE", "", away * 16.0)
	_hurt(who, "torso", float(spec["slam_dmg"]), "fort")


func _hurt(who, part: String, dmg: float, kind: String) -> void:
	if who is RemotePilot:
		Net.send_hit_to(who.slot, part, dmg, kind)
		return
	if who == Game.player:
		if _net_test:
			_nt_hurt[kind] = float(_nt_hurt.get(kind, 0.0)) + dmg
			if int(_nt_hurt.get(kind + "_n", 0)) % 60 == 0:
				LogBatch.out("HIVE NET %s hurt by %s: %.1f so far" % ["HOST" if authority else "CLIENT", kind, float(_nt_hurt[kind])])
			_nt_hurt[kind + "_n"] = int(_nt_hurt.get(kind + "_n", 0)) + 1
		var m = _main()
		if m != null:
			m._on_player_hit(part, dmg, kind)
	else:
		who.take_damage(part, dmg, kind)


func _warn_tone() -> void:
	if _tone == null:
		_tone = AudioStreamPlayer.new()
		_tone.bus = Game.alerts_bus()
		var rate := 22050
		var n := int(rate * 0.3)
		var data := PackedByteArray()
		data.resize(n * 2)
		for i in n:
			var tt := float(i) / rate
			var on := 1.0 if (tt < 0.1 or (tt > 0.15 and tt < 0.25)) else 0.0
			data.encode_s16(i * 2, int(clampf(sin(TAU * 1400.0 * tt) * 0.55 * on, -1.0, 1.0) * 32767.0))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = rate
		wav.data = data
		_tone.stream = wav
		_tone.volume_db = -6.0
		add_child(_tone)
	_tone.play()


# --- rounds ---------------------------------------------------------------------------------------------------------

## A real round's step from a to b (HiveTunnels.ray): a pustule or a turret on the way takes it. They count rounds, as a gate does.
func round_along(a: Vector3, b: Vector3) -> void:
	var ab := b - a
	var l2 := maxf(ab.length_squared(), 1e-6)
	for q in _pustules:
		if int(q["state"]) != 2 and _seg_near(a, ab, l2, (q["p"] as Vector3) + Vector3(0, 14, 0), PUSTULE_RADIUS):
			if authority:
				_round_into_pustule(q)
			elif int(q["state"]) == 0:
				Net.send_fx("hv", Vector3(HV_RD_PUSTULE, int(q["i"]), Net.my_slot), Vector3.ZERO)
			return
	for tr in _turrets:
		if int(tr["hp"]) > 0 and _seg_near(a, ab, l2, (tr["p"] as Vector3) + Vector3(0, 13, 0), TURRET_RADIUS):
			if authority:
				_round_into_turret(tr)
			else:
				Net.send_fx("hv", Vector3(HV_RD_TURRET, int(tr["i"]), Net.my_slot), Vector3.ZERO)
			return


func _round_into_pustule(q: Dictionary) -> void:
	q["hp"] = int(q["hp"]) - 1
	if int(q["hp"]) <= 0:
		_pustule_set_off(q, BURST_T)  # (a round through it doesn't wait)


func _round_into_turret(tr: Dictionary, by := 0) -> void:
	if int(tr["hp"]) <= 0:
		return
	tr["hp"] = int(tr["hp"]) - 1
	if int(tr["hp"]) <= 0:
		_turret_dies(tr, by)


## Who's in that slot on this machine: you, or another machine (a client's other players and the host's wing are RemotePilots).
func _net_test_force() -> void:
	var rp = null
	for w in Game.wing:
		if w is RemotePilot and Net.is_human(w.slot):
			rp = w
	if rp == null:
		return
	_nt_done = true
	var bq = null
	for q in _pustules:
		if int(q["state"]) == 0 and (bq == null or (q["p"] as Vector3).distance_to(rp.pos) < (bq["p"] as Vector3).distance_to(rp.pos)):
			bq = q
	var bt = null
	for tr in _turrets:
		if int(tr["hp"]) > 0 and (bt == null or (tr["p"] as Vector3).distance_to(rp.pos) < (bt["p"] as Vector3).distance_to(rp.pos)):
			bt = tr
	# (both brought to the other player: the pustule under them, the turret's root beside them)
	if bq != null:
		bq["p"] = rp.pos
		_pustule_set_off(bq)
	if bt != null:
		var tail: Dictionary = bt["tail"]
		tail["root"] = rp.pos + Vector3(40, 22, 0)
		_go_for(tail, rp, false, 0.0)
		Net.send_fx("hv", Vector3(HV_AIM, int(tail["i"]), int(rp.slot)), Vector3.ZERO)
	LogBatch.out("HIVE NET HOST forced: pustule %d, turret tail %d on slot %d" % [int(bq["i"]) if bq != null else -1, int(bt["tail"]["i"]) if bt != null else -1, int(rp.slot)])
	if space._gates.size() > 0:
		space._gate_open(0)
		Net.send_fx("hv", Vector3(HV_GATE_OPEN, 0, 0), Vector3.ZERO)


var _nt_boss_log := 0.0
var _nt_in := {}  # what hurt this machine on the host's word, by kind


## (tests, --tunnel-net-test: a guest in the Superior's chamber fires at it down the real path, a round a tick; both sides log its health, their
## gates and how far off the other's machines are drawn, every 2 s: the two logs should agree)
func _net_test_boss(dt: float) -> void:
	var pl = Game.player
	if pl == null:
		return
	if _nt_boss_log == 0.0:
		Net.you_hit.connect(func(_p, amount: float, kind: String): _nt_in[kind] = float(_nt_in.get(kind, 0.0)) + amount)
	var home: Vector3 = _sup["p"] if _sup.has("p") else Vector3.INF
	if not authority and home.is_finite() and pl.pos.distance_to(home) < 800.0:
		space.ray(_torso(pl), home + Vector3(0, 200, 0), true)
	for u in OS.get_cmdline_user_args():
		if u.begins_with("--tunnel-net-die=") and pl.alive and _t > float(u.substr(17)):
			_main()._on_player_hit("torso", 9999.0, "fort")  # (killed: what are they shown of the ones still flying?)
	_nt_boss_log -= dt
	if _nt_boss_log > 0.0:
		return
	_nt_boss_log = 2.0
	var shut := []
	for gi in space._gates.size():
		if float(space._gates[gi]["hp"]) > 0.0:
			shut.append(gi)
	var who := ""
	for w in Game.wing:
		var by := 0  # BETA drawn here within 500 m of it
		var sw := TunnelSwarm.live
		for i in (sw.n if sw != null else 0):
			by += 1 if sw.alive[i] != 0 and sw.released[i] != 0 and sw._stale[i] == 0 and sw.nav.a_pos[i].distance_squared_to(w.pos) < 250000.0 else 0
		who += " s%d %s%s (%d BETA by it)" % [w.slot, (w.pos as Vector3).round(), "" if w.alive else " DEAD", by]
	LogBatch.out("HIVE NET %s t %.0f: superior %s, gates shut %s, me %s%s,%s, told of hits %s" % ["HOST" if authority else "CLIENT", _t, str(get("hp")), str(shut), pl.pos.round(), "" if pl.alive else " DEAD", who, str(_nt_in)])


func _who(s: int):
	if Game.player != null and Game.player.slot == s:
		return Game.player
	for w in Game.wing:
		if w != null and int(w.get("slot")) == s:
			return w
	return null


## The fx "hv" (HiveTunnels.on_fx): the host's word (a client), a client's round (the host).
func net_fx(code: int, idx: int, s: int, b: Vector3) -> void:
	if authority:
		match code:
			HV_RD_PUSTULE:
				if idx >= 0 and idx < _pustules.size() and int(_pustules[idx]["state"]) != 2:
					_round_into_pustule(_pustules[idx])
			HV_RD_TURRET:
				if idx >= 0 and idx < _turrets.size():
					_round_into_turret(_turrets[idx], s)
		return
	if _net_test:
		LogBatch.out("HIVE NET CLIENT told: code %d index %d slot %d" % [code, idx, s])
	match code:
		HV_RUMBLE:
			HiveDirector.rumble(b, idx)
		HV_SET_OFF:
			if idx >= 0 and idx < _pustules.size():
				if _net_test and Game.player != null:
					_pustules[idx]["p"] = Game.player.pos  # (the test's: where the host put it)
				_pustule_set_off(_pustules[idx], b.x)
		HV_TURRET_DOWN:
			if idx >= 0 and idx < _turrets.size() and int(_turrets[idx]["hp"]) > 0:
				_turrets[idx]["hp"] = 0
				_turret_dies(_turrets[idx])
		HV_AIM, HV_SLAP:
			var who = _who(s)
			if idx >= 0 and idx < _tails.size() and who != null and _tails[idx]["alive"]:
				_go_for(_tails[idx], who, code == HV_SLAP, b.x)
		HV_STRIKE:
			if idx >= 0 and idx < _tails.size() and _tails[idx]["alive"]:
				var tail: Dictionary = _tails[idx]
				tail["aim"] = b
				tail["state"] = "strike"
				tail["t"] = 0.0
				tail["from"] = tail["tip"]
		HV_SLAM:
			if Game.player != null and s == Game.player.slot:
				_slam(Game.player, b, SUPERIOR if idx == 1 else TURRET)
		HV_STAB:
			if Game.player != null and s == Game.player.slot and idx >= 0 and idx < _tails.size():
				_stab(Game.player, _tails[idx])


static func _seg_near(a: Vector3, ab: Vector3, l2: float, c: Vector3, r: float) -> bool:
	var t := clampf((c - a).dot(ab) / l2, 0.0, 1.0)
	return (a + ab * t).distance_squared_to(c) < r * r


func _turret_dies(tr: Dictionary, by := 0) -> void:
	var tail: Dictionary = tr["tail"]
	tail["alive"] = false
	space.prop_gone(int(tr["prop"]))
	(tail["mi"] as MeshInstance3D).visible = false
	if Game.gore:
		Game.gore.burst((tr["p"] as Vector3) + Vector3(0, 20, 0), 3.0, Color(0.5, 0.3, 0.4), 26, false)
	if authority:
		Game.add_stat(by, "kills", 1)
		if Net.online():
			Net.send_fx("hv", Vector3(HV_TURRET_DOWN, int(tr["i"]), 0), Vector3.ZERO)
	if _log:
		LogBatch.out("HIVE TURRET down at %s" % str((tr["p"] as Vector3).round()))
