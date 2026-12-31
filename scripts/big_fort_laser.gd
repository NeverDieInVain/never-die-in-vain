class_name BigFortLaser
extends FortClass
## THE FORT-LASER CLASS (0.7.12, the Developer 2026-12-23: "something that can do multiple laser attacks at once from several of its
## nodes on its body, as well as the usual fort class features"): a big BETA for mods (BetaBig's base "fort_laser", docs/BETA_BIG.md).
## A Fort-class in everything (its legs, knees, stinger, slap, acid: FortClass, in FortClass.all), with nine laser eyes, three on
## each of its three heads.
## THE MODEL IS BY DEPIBON (sent to the Developer, 2026-12-24; CREDITS.txt), its shape and texture as they came. It had no rig:
## tools/blender/big_fort_laser.py gives it the Fort-class's own cycles (assets/beta/fort_laser/), and says where its knees, eyes,
## barb and hide are in every frame ("tracks", _build_track). It has twelve legs where the Fort-class's rules count eight: each
## side's three outer ones and its inner front one have the knees; the four others only stop rounds (_stay_trace).
##
## An eye (Eye) is one of the model's own dark blue ones, lit in its shader (eyes_lit). The host picks (_choose), at most
## at_once of them charging or firing at a time:
##   volley 0: one after another, each at the pilot the fewest others are on;
##   volley 1: as many as may, together, at the one pilot most of them see.
## It charges charge_s: the eye lights up, its lock line on you, the red brackets, the banner and the tone. Then the beam, and
## cool_s before that eye charges again. It holds to the game's laser rules: a pilot under low_m of the ground is no target, nor one
## behind the ground, a building, a wall (HeavyLaser.sight / hard_block) or chaff; broken before the charge is done, the shot goes
## where you were. An eye only sees the side it's on (FIELD), so its own body is cover too.
## A beam does laser_dmg to the hull; from KILL_DMG it's a laser strike, as the Laser-class's (LastResort.lasered).
## Shoot an eye out (node_hp, a blade in one cut) and it stays dark; its death puts them all out.
##
## Online: the host's say, by Net.send_sortie_ev("big", {"fl": net_id, ...}): "n" eye, "s" charge / fire / idle, "tg" whom, "at"
## where, "hit"; "dk" the dark ones, a bit each. A guest draws them and takes its own hit. Its rounds into an eye: "cq" op "flh".
## Its net_id is NET_FROM + its place in "big_beta", clear of the mission's own Fort-class (theirs count from 0).

const MOD_NUMS := {
	"hp": [50, 100000, 1500],
	"knee_hp": [10, 5000, 120],
	"hide_k": [0.02, 2, 0.5],  # of a round's damage its hide lets through
	"slam": [0, 500, 30],  # the cord's blow
	"nodes": [1, 9, 9],  # laser eyes that work (the rest stay dark blue)
	"node_hp": [5, 5000, 60],
	"laser_range": [100, 12000, 3000],  # m
	"laser_dmg": [0, 1000, 45],  # a beam (a TSF's hull is 150; 150 or more: dead at once)
	"charge_s": [1.5, 20, 3.5],
	"cool_s": [1, 120, 18],  # one eye's rest after its shot
	"at_once": [1, 9, 3],  # eyes charging or firing at the same time
	"volley": [0, 1, 0],
	"cool_spread_s": [0, 60, 0],  # up to this much more rest, at random
	"gap_s": [0.3, 60, 0.3],  # between one eye (a volley) starting to charge and the next
	"pick": [0, 2, 0],  # whom first (volley 0): 0 whom the fewest eyes are on, then the nearest; 1 the highest; 2 the furthest
	"drop_s": [0, 60, 0],  # a charge given up once its target has been out of sight this long (0 never: it fires where they were)
	"ground_block": [0, 1, 1],  # the ground (and THE SEAWALL) hides you from it
	"building_block": [0, 1, 1],
	"bodies_block": [0, 1, 0],  # BETA in its line hold its fire (not its own body: that's its eyes' sides)
	"low_m": [10, 100, 15],  # m: a pilot this low can't be fired at (never under the Laser-class's own LaserNet.FLOOR)
}
const NET_FROM := 500
const KILL_DMG := LaserNet.KILL_DMG
const EYE_R := 1.5
const EYE_HIT_R := 2.0  # m round it a round counts
const SWORD_EYE_R := 4.0
const FIELD := -0.25  # the least cosine off its own way out it can fire at
const FIRE_T := 1.0
const LOOK_EVERY := 0.3  # s between picks
const LOOKS := 6  # sight lines asked a pick, at most
const TRACK_DT := 0.25
const BEAM_W := 0.5
const BEAM_TINT := Color(1.0, 0.2, 0.06, 0.6)
const PACK := "res://assets/beta/fort_laser/fort_laser"
const REST := Color(0.05, 0.16, 0.75)  # an eye's faint glow at rest
const STAY := 4  # the legs with no knee of their own



class Eye:
	var hp := 60.0
	var state := "idle"  # idle | charge | fire | dark
	var st := 0.0
	var cool := 0.0
	var target: Object = null
	var aim := Vector3.ZERO
	var seen := false
	var lost := 0.0  # s its target has been out of its sight
	var look_t := 0.0
	var hurt := 0.0
	var at := Vector3.ZERO  # its middle now (world)
	var out := Vector3.UP  # its way out now (world)
	var halo: MeshInstance3D
	var hmat: StandardMaterial3D


static var _model := {}  # (its pack, and its tracks made ready: the same for every one, worked out once)
static var _glow_tex: GradientTexture2D

var def := {}
var eyes: Array[Eye] = []
var _lit := PackedVector4Array()
var _stay: Array = []  # each knee-less leg: [its collar, its foot] through every frame
var _eye_tr: Array = []  # each eye: [its middle, a metre out the way it looks] through every frame
var _look_t := 1.5
var _gap_t := 0.0  # s till another eye may start (gap_s)
var _next := 0
var _dark_t := 0.0
var _beep: AudioStreamPlayer
var _beep_t := 0.0


static func mod_make(main, d: Dictionary, at: Vector3, face_yaw: float, id: int) -> Node3D:
	var f := BigFortLaser.new(main, at, face_yaw)
	f.def = d
	f.net_id = NET_FROM + id
	f.wake_r = float(d.get("wake_r", 0.0))
	f.awake = f.wake_r <= 0.0
	f.body_max = f.num("hp")
	f.body_hp = f.body_max
	f.knee_max = f.num("knee_hp")
	f.hide_k = f.num("hide_k")
	f.slam_dmg = f.num("slam")
	return f


func num(k: String) -> float:
	return float(def.get(k, MOD_NUMS[k][2]))


func _ready() -> void:
	super()
	if vat.is_empty():
		return
	if def.get("tint") is Color:
		var c: Color = def["tint"]
		_mat.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	_lit.resize(9)
	for i in mini(roundi(num("nodes")), _eye_tr.size()):
		eyes.append(_make_eye(i))
	_place_eyes()
	_beep = AudioStreamPlayer.new()
	_beep.bus = Game.alerts_bus()
	_beep.stream = HeavyLaser._whoop_shared()
	_beep.volume_db = -4.0
	add_child(_beep)
	Net.sortie_ev.connect(_on_word)
	LogBatch.out("FORT-LASER #%d: %d eyes, %d at once%s" % [net_id, eyes.size(), roundi(num("at_once")), ", in volleys" if num("volley") > 0.5 else ""])


# --- the eyes on its body ---

func _pack() -> Dictionary:
	if _model.is_empty() and ResourceLoader.exists(PACK + "_mesh.res"):
		var mesh: ArrayMesh = load(PACK + "_mesh.res")
		_model = {"mesh": mesh, "pos": load(PACK + "_pos.res"), "nrm": load(PACK + "_nrm.res"), "info": mesh.get_meta("vat", {})}
	return _model


func _albedo() -> String:
	return PACK + "_albedo.res"


func _cord_glb() -> String:
	return PACK + "_cord.glb"


## Its body's points, as the bake wrote them down (FortClass works its own out of the mesh).
func _build_track(info: Dictionary) -> void:
	if not _model.has("tr"):
		var tr := {}
		for k in info["tracks"]:
			var a: Array = info["tracks"][k]
			var v := PackedVector3Array()
			for i in range(0, a.size(), 3):
				v.append(Vector3(a[i], a[i + 1], a[i + 2]))
			tr[k] = v
		var w := int(info["w"])
		var img := Image.create(w, int(info["rpf"]), false, Image.FORMAT_R8)
		img.fill(Color(1, 1, 1))
		var mk: Array = info["marks"]
		for i in range(0, mk.size(), 2):
			img.set_pixel(int(mk[i]) % w, int(mk[i]) / w, Color(float(mk[i + 1]) / 255.0, 0, 0))
		_model["leg_tex"] = ImageTexture.create_from_image(img)
		_model["tr"] = tr
	var q: Dictionary = _model["tr"]
	_leg_tex = _model["leg_tex"]
	_spike_len = float(info["spike_len"])
	_track = q["point"]
	_point_tr = q["point"]
	_track_base = q["base"]
	_barb_mid_tr = q["barb_mid"]
	_mouth_tr = q["mouth"]
	for li in 8:
		_knee_tr.append(q["knee%d" % li])
		_foot_tr.append(q["foot%d" % li])
		_hip_tr.append(q["hip%d" % li])
		knee_hp.append(knee_max)
	for i in STAY:
		_stay.append([q["stay_top%d" % i], q["stay_foot%d" % i]])
	for i in 9:
		_eye_tr.append([q["eye%d" % i], q["way%d" % i]])
	own_body = true
	hide_s = []
	var hr: Array = info["hide_r"]
	for i in hr.size():
		_low_tr.append(q["hide%d" % i])
		hide_s.append([(q["hide%d" % i] as PackedVector3Array)[0], float(hr[i])])
	neck_at = Vector3(0, 46, -13)  # (under the middle head, where its neck meets the body)
	if _log:
		LogBatch.out("FORT-LASER body: knees %s; barb %s to %s; %d hide spheres" % [str(_knee_tr.map(func(x): return x[0].snapped(Vector3.ONE * 0.1))),
			_track_base[0].snapped(Vector3.ONE * 0.1), _track[0].snapped(Vector3.ONE * 0.1), hide_s.size()])


func _leg_top(li: int, _kn: Vector3) -> Vector3:
	return _posed(_hip_tr[li])


func _make_eye(i: int) -> Eye:
	var e := Eye.new()
	e.hp = num("node_hp")
	e.cool = 2.0 if num("volley") > 0.5 else 1.0 + 0.5 * i
	if _glow_tex == null:
		_glow_tex = GradientTexture2D.new()
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(0.35, 0.35, 0.35), Color.BLACK])
		_glow_tex.gradient = g
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * EYE_R * 8.0
	e.hmat = StandardMaterial3D.new()
	e.hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	e.hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	e.hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	e.hmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	e.hmat.billboard_keep_scale = true
	e.hmat.disable_fog = true
	e.hmat.albedo_texture = _glow_tex
	e.halo = MeshInstance3D.new()
	e.halo.mesh = qm
	e.halo.material_override = e.hmat
	e.halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(e.halo)
	return e


func _place_eyes() -> void:
	var xf := _xf()
	for i in eyes.size():
		var e := eyes[i]
		var p := _posed(_eye_tr[i][0])
		var way := (_posed(_eye_tr[i][1]) - p).normalized()
		e.halo.position = p + way * EYE_R * 1.6
		e.at = xf * p
		e.out = (xf.basis * way).normalized()


## The light in it: its own dark blue with a faint glow, up through red to white as it charges; burnt black once it's out.
func _light(i: int, dt: float) -> void:
	var e := eyes[i]
	e.hurt = move_toward(e.hurt, 0.0, dt * 4.0)
	var k := 0.0
	match e.state:
		"charge":
			k = clampf(e.st / num("charge_s"), 0.0, 1.0)
		"fire":
			k = 1.0 - smoothstep(0.4, FIRE_T, e.st)
	if e.state == "dark":
		_lit[i] = Vector4(0, 0, 0, 0.9)
		e.halo.visible = false
		return
	var c := REST.lerp(Color(1.0, 0.12, 0.03), smoothstep(0.0, 0.2, k)).lerp(Color(1.0, 0.45, 0.1), smoothstep(0.2, 0.65, k)).lerp(Color(1.0, 0.92, 0.85), smoothstep(0.65, 1.0, k))
	var g := 0.06 + 0.02 * sin(t * 1.7 + i) + 6.0 * k * (0.85 + 0.15 * sin(t * 40.0)) + 2.0 * e.hurt
	_lit[i] = Vector4(c.r * g, c.g * g, c.b * g, 0.0)
	e.halo.visible = true
	e.halo.scale = Vector3.ONE * (0.55 + 1.65 * k)
	e.hmat.albedo_color = c * (0.3 + 0.7 * k)


func _alight() -> int:
	var n := 0
	for e in eyes:
		if e.state != "dark":
			n += 1
	return n


func _mask() -> int:
	var b := 0
	for i in eyes.size():
		if eyes[i].state == "dark":
			b |= 1 << i
	return b


# --- the frame ---

func _process(dt: float) -> void:
	super(dt)
	if eyes.is_empty() or submerged:
		return
	_place_eyes()
	if awake and not dead:
		_test_eyes()
		if authority():
			_choose(dt)
			_dark_t -= dt
			if _dark_t <= 0.0:
				_dark_t = 3.0  # (again now and then, for a machine that came late)
				if _mask() != 0:
					_tell({"dk": _mask()})
		for i in eyes.size():
			_eye_tick(i, dt)
		_beep_tick(dt)
	for i in eyes.size():
		_light(i, dt)
	_mat.set_shader_parameter("eyes_lit", _lit)


# --- whom ---

static func _aim_of(who: Object) -> Vector3:
	return (who.get("pos") as Vector3) + Vector3(0, 8, 0)


## Why eye i can't burn `who` now ("" it can). The dear ones (sight) last; `cheap`: without them.
func _why_not(i: int, who: Object, cheap := false) -> String:
	if not _can_take(who):
		return "gone"
	var g: Vector3 = who.get("pos")
	if HeavyLaser.over_ground(g) < num("low_m"):
		return "too low"
	var e := eyes[i]
	var to := _aim_of(who)
	if e.at.distance_to(to) > num("laser_range"):
		return "out of range"
	if e.out.dot((to - e.at).normalized()) < FIELD:
		return "behind its own body"
	if cheap:
		return ""
	if Game.chaff != null and Game.chaff.blocks(e.at, to):
		return "chaff"
	if num("ground_block") > 0.5 and not HeavyLaser.sight(e.at, to):
		return "behind the ground"
	if num("building_block") > 0.5 and HeavyLaser.hard_block(e.at, to):
		return "behind a building"
	if num("bodies_block") > 0.5 and m.lasers != null and m.lasers.masked_line(e.at, to, -1, true, true):
		return "behind BETA"
	return ""


func _ready_eye(e: Eye) -> bool:
	return e.state == "idle" and e.cool <= 0.0


func _choose(dt: float) -> void:
	_look_t -= dt
	if _look_t > 0.0:
		return
	_look_t = LOOK_EVERY
	_gap_t -= LOOK_EVERY
	if _gap_t > 0.001:
		return
	var room := roundi(num("at_once"))
	var on := {}  # who -> how many are on them
	for e in eyes:
		if e.state == "charge" or e.state == "fire":
			room -= 1
			on[e.target] = int(on.get(e.target, 0)) + 1
	if room <= 0:
		return
	var prey := _prey()
	if num("volley") > 0.5:
		if not on.is_empty():
			return
		var best := []
		var whom: Object = null
		for who in prey:
			var can := []
			for i in eyes.size():
				if can.size() < room and _ready_eye(eyes[i]) and _why_not(i, who) == "":
					can.append(i)
			if can.size() > best.size():
				best = can
				whom = who
		for i in best:
			_charge(i, whom)
		if not best.is_empty():
			_gap_t = num("gap_s")
		return
	var order := []
	var pick := roundi(num("pick"))
	for k in prey.size():
		if pick > 0:
			var g: Vector3 = prey[k].get("pos")
			order.append([0, -HeavyLaser.over_ground(g) if pick == 1 else -g.distance_to(pos), k])
			continue
		order.append([int(on.get(prey[k], 0)), (prey[k].get("pos") as Vector3).distance_to(pos), k])
	order.sort()
	var looks := 0
	for k in eyes.size():
		var i := (_next + k) % eyes.size()
		if not _ready_eye(eyes[i]):
			continue
		for o in order:
			var who: Object = prey[o[2]]
			if _why_not(i, who, true) != "":
				continue
			looks += 1
			if _why_not(i, who) == "":
				_next = i + 1
				_gap_t = num("gap_s")
				_charge(i, who)
				return
			if looks >= LOOKS:
				_next = i + 1
				return


# --- charge, beam ---

func _charge(i: int, who: Object) -> void:
	var e := eyes[i]
	e.state = "charge"
	e.st = 0.0
	e.target = who
	e.seen = true
	e.lost = 0.0
	e.look_t = TRACK_DT
	if who != null and is_instance_valid(who):
		e.aim = _aim_of(who)
	if authority():
		_tell({"n": i, "s": "charge", "tg": _slot_of(who), "at": e.aim})
		if who is Wingman and who._t - who._xcall_t > Wingman.XCALL_T:
			who._xcall_t = who._t
			who._say("st_sj_%s_kp_laser" % who.callsign, 0.0, true)  # (her warning call: HeavyLaser._go)
	_snd("tank_hiss", 2.0, 0.08, _dist())
	if _log:
		LogBatch.out("FORT-LASER #%d eye %d charges at %.2f s (target %s)" % [net_id, i, t, _name(who)])


func _rest(e: Eye, s: float) -> void:
	e.state = "idle"
	e.st = 0.0
	e.cool = s
	e.target = null


func _eye_tick(i: int, dt: float) -> void:
	var e := eyes[i]
	e.st += dt
	e.cool -= dt
	match e.state:
		"charge":
			if authority():
				if not _can_take(e.target):
					_rest(e, 1.5)
					_tell({"n": i, "s": "idle"})
					return
				e.look_t -= dt
				if e.look_t <= 0.0:
					e.look_t = TRACK_DT
					e.seen = _why_not(i, e.target) == ""
				e.lost = 0.0 if e.seen else e.lost + dt
				if num("drop_s") > 0.0 and e.lost >= num("drop_s"):
					_rest(e, 1.5)
					_tell({"n": i, "s": "idle"})
					return
			elif e.st > num("charge_s") + 2.0:
				_rest(e, 0.0)  # (the host's word never came)
				return
			if e.seen and e.target != null and is_instance_valid(e.target):
				e.aim = _aim_of(e.target)
			if m.lasers != null and m.lasers.tell != null:
				m.lasers.tell.lock_line(_mouth_of(e, e.aim), e.aim, 0.35 + 0.65 * clampf(e.st / num("charge_s"), 0.0, 1.0))
			if authority() and e.st >= num("charge_s"):
				_fire(i)
		"fire":
			if e.st >= FIRE_T:
				_rest(e, num("cool_s") + (randf() * num("cool_spread_s") if num("cool_spread_s") > 0.0 else 0.0))


func _mouth_of(e: Eye, to: Vector3) -> Vector3:
	return e.at + (to - e.at).normalized() * (EYE_R + 0.2)


## The host's shot: whoever's still in its sight is burned, else it goes where they were.
func _fire(i: int) -> void:
	var e := eyes[i]
	var why := _why_not(i, e.target)
	var from := _mouth_of(e, e.aim)
	var to: Vector3
	if why == "":
		to = (e.target.get("pos") as Vector3) + Vector3(0, 5, 0)
	else:
		to = HeavyLaser.beam_end(from, from + (e.aim - from).normalized() * minf(from.distance_to(e.aim) * 1.3, num("laser_range")))
	_tell({"n": i, "s": "fire", "tg": _slot_of(e.target), "at": to, "hit": why == ""})
	_beam(i, to, why == "")
	if _log:
		var n := 0
		for o in eyes:
			n += 1 if o.state == "fire" else 0
		LogBatch.out("FORT-LASER #%d eye %d fires at %.2f s at %s: %s (%.0f m, %d firing)" % [net_id, i, t, _name(e.target), "HIT" if why == "" else "missed, " + why, from.distance_to(to), n])


## Every machine's: the beam, and the burn on this machine's pilot and (the host's) the AI wing.
func _beam(i: int, to: Vector3, hits: bool) -> void:
	var e := eyes[i]
	e.state = "fire"
	e.st = 0.0
	var from := _mouth_of(e, to)
	var who: Object = e.target if hits and e.target != null and is_instance_valid(e.target) else null
	if m.lasers != null:
		m.lasers.beam(from, to, who if who is Wingman else null, false, BEAM_W, BEAM_TINT)
	if who == null or not (who == m.player or (who is Wingman and authority())):
		return  # (another human's: their own machine burns them)
	var tw := create_tween()
	tw.tween_interval(LaserNet.BEAM_TIME)
	tw.tween_callback(func():
		if is_instance_valid(who):
			_burn(who, from))


func _burn(who: Object, from: Vector3) -> void:
	var dmg := num("laser_dmg")
	if who is Wingman:
		var w := who as Wingman
		if not w.alive or w.phase != "mech":
			return
		if dmg >= KILL_DMG:
			w.lasered(from)
		else:
			LaserNet.scorch(w, from, dmg)
		return
	var p: PilotMech = m.player
	if not p.alive or p.phase != "mech":
		return
	if dmg >= KILL_DMG and Game.last_resort != null:
		Game.last_resort.lasered(from)
		return
	LaserNet.scorch(p, from, dmg)
	if _log:
		LogBatch.out("FORT-LASER #%d burned ME for %.0f" % [net_id, dmg])


# --- shooting them out ---

func trace(a: Vector3, b: Vector3) -> Array:
	return _eye_trace(a, b, _stay_trace(a, b, super(a, b)))


func _trace_nx(a: Vector3, b: Vector3) -> Array:
	return _eye_trace(a, b, _stay_trace(a, b, super(a, b)))


const STAY_R := 1.7  # m (the shin's, LEG_HIT_R[0]; 2.2 until 2026-12-30)
## The four legs with no knee: a round stops on them, as on its hide.
func _stay_trace(a: Vector3, b: Vector3, met: Array) -> Array:
	var xf := _xf()
	if xf.origin.distance_to(Geometry3D.get_closest_point_to_segment(xf.origin, a, b)) > 60.0:
		return met
	var bd := a.distance_to(met[1]) if not met.is_empty() else INF
	var out := met
	for l in _stay:
		var c := Geometry3D.get_closest_points_between_segments(a, b, xf * _posed(l[0]), xf * _posed(l[1]))
		if c[0].distance_to(c[1]) < STAY_R and a.distance_to(c[0]) < bd:
			bd = a.distance_to(c[0])
			out = [{"hide": true}, c[0]]
	return out


## (and a machine bumps into them)
func collide(p: Vector3, radius: float, h: float) -> Vector3:
	var v := super(p, radius, h)
	if v != Vector3.ZERO or submerged or _low() or _stay.is_empty() or Vector2(p.x - pos.x, p.z - pos.z).length() > 60.0:
		return v
	var xf := _xf()
	for l in _stay:
		var top := xf * _posed(l[0])
		var ft := xf * _posed(l[1])
		for st in 3:
			var q := p + Vector3.UP * h * (0.12 + 0.38 * st)
			var d := q - Geometry3D.get_closest_point_to_segment(q, top, ft)
			if absf(d.y) > radius:
				continue
			d.y = 0.0
			if d.length() < radius + 1.3 and d.length() > 0.01:
				_col_leg = true
				return d.normalized() * (radius + 1.3 - d.length())
	return v


## An eye on the round's way, if it's no deeper than an eye behind what the round met first (the hide's spheres swell past the mesh).
func _eye_trace(a: Vector3, b: Vector3, met: Array) -> Array:
	if dead:
		return met
	var bd := a.distance_to(met[1]) + EYE_HIT_R * 2.0 if not met.is_empty() else INF
	var out := met
	for i in eyes.size():
		if eyes[i].state == "dark":
			continue
		var r := Geometry3D.segment_intersects_sphere(a, b, eyes[i].at, EYE_HIT_R)
		if not r.is_empty() and a.distance_to(r[0]) < bd:
			bd = a.distance_to(r[0])
			out = [{"node": i}, r[0]]
	return out


func hit(what: Dictionary, dmg: float, at: Vector3, dir: Vector3, mine := true) -> void:
	if not what.has("node"):
		super(what, dmg, at, dir, mine)
		return
	var i := int(what["node"])
	if dead or dmg <= 0.0 or eyes[i].state == "dark":
		return
	if mine:
		_my_hit_t = t
	eyes[i].hurt = 1.0
	if Game.gore and _gore_t <= 0.0:
		_gore_t = 0.08
		Game.gore.burst(at - dir * 1.5, 0.7, Color(0.55, 0.85, 0.2), 5, false)
	if authority():
		_eye_hurt(i, dmg)
	elif mine:
		Net.send_sortie_ev("cq", {"op": "flh", "fl": net_id, "n": i, "d": dmg})


## (the host's)
func _eye_hurt(i: int, dmg: float) -> void:
	var e := eyes[i]
	if dead or e.state == "dark":
		return
	e.hp -= dmg
	if e.hp <= 0.0:
		_eye_out(i)
		_tell({"dk": _mask()})


func _eye_out(i: int) -> void:
	var e := eyes[i]
	e.state = "dark"
	e.target = null
	if Game.gore:
		Game.gore.burst(e.at, 2.6, Color(0.55, 0.85, 0.2), 26, false)
	_snd("flesh_squelch", 6.0, 0.05, _dist(), 0.7)
	LogBatch.out("FORT-LASER #%d eye %d shot out at %.1f s (%d left)" % [net_id, i, t, _alight()])


func splash(at: Vector3, radius: float, dmg: float, leg_k := 1.0) -> void:
	super(at, radius, dmg, leg_k)
	if dead or dmg <= 0.0 or not authority():
		return
	for i in eyes.size():
		var d := eyes[i].at.distance_to(at) - EYE_R
		if d < radius:
			_eye_hurt(i, dmg * clampf(1.0 - d / radius, 0.2, 1.0) * (1.0 if d < BLAST_ON else leg_k))


## (a knee first, as ever; else an eye the blade goes through: out in one cut)
func sword_cut(h0: Vector3, t0: Vector3, h1: Vector3, t1: Vector3, shred := false, mine := true) -> bool:
	if super(h0, t0, h1, t1, shred, mine):
		return true
	if dead:
		return false
	for i in eyes.size():
		if eyes[i].state == "dark":
			continue
		for k in 4:
			var f := float(k) / 3.0
			var q := Geometry3D.get_closest_point_to_segment(eyes[i].at, h1.lerp(h0, f), t1.lerp(t0, f))
			if q.distance_to(eyes[i].at) < SWORD_EYE_R:
				_snd("sword_cut", 8.0, 0.05, 0.0 if mine else q.distance_to(m.player.pos))
				hit({"node": i}, 99999.0, q, (t1 - t0).normalized(), mine)
				return true
	return false


func _die(toppled := false) -> void:
	if dead:
		return
	super(toppled)
	for e in eyes:
		e.state = "dark"
		e.target = null
	LogBatch.out("FORT-LASER #%d dead: every eye dark" % net_id)


# --- the net ---

func _tell(d: Dictionary) -> void:
	if Net.online() and Net.is_host():
		d["fl"] = net_id
		Net.send_sortie_ev("big", d)


func _on_word(kind: String, d: Dictionary, _from: int) -> void:
	if int(d.get("fl", -1)) != net_id or dead:
		return
	var i := int(d.get("n", -1))
	if kind == "cq" and Net.is_host() and str(d.get("op", "")) == "flh":  # (a guest's round into an eye)
		var dmg := float(d.get("d", 0.0))
		if i >= 0 and i < eyes.size() and is_finite(dmg) and dmg > 0.0:
			_eye_hurt(i, dmg)
	elif kind == "big" and not Net.is_host():
		if d.has("dk"):
			for k in eyes.size():
				if int(d["dk"]) & (1 << k) and eyes[k].state != "dark":
					_eye_out(k)
		elif i >= 0 and i < eyes.size() and eyes[i].state != "dark":
			match str(d.get("s", "")):
				"charge":
					_charge(i, _who(int(d["tg"])))
					eyes[i].aim = d["at"]
				"fire":
					eyes[i].target = _who(int(d["tg"]))
					_beam(i, d["at"], bool(d["hit"]))
					if _log:
						LogBatch.out("FORT-LASER #%d eye %d fires, the host's word: %s, %s" % [net_id, i, "at ME" if eyes[i].target == m.player else "at another", "HIT" if d["hit"] else "missed"])
				"idle":
					_rest(eyes[i], 0.0)


# --- the warning ---

func _on_me(e: Eye) -> bool:
	return e.state == "charge" and e.target == m.player


func _beep_tick(dt: float) -> void:
	_beep_t -= dt
	var k := -1.0
	for e in eyes:
		if _on_me(e):
			k = maxf(k, e.st / num("charge_s"))
	if k < 0.0 or _beep_t > 0.0:
		return
	_beep_t = lerpf(0.46, 0.2, k)  # (HeavyLaser's: faster and higher to the shot)
	_beep.pitch_scale = 1.1 + 0.35 * k
	_beep.play()


## The Fort-class's own marks, each eye that can be shot out (within KNEE_MARK_R), and those charging at you: red brackets on
## them (the edge arrow for one off the screen), the banner and the bar to the first shot.
func draw_hud(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	super(ci, f, w, h)
	if dead or not m.player.alive:
		return
	var red := Color(1.0, 0.18, 0.15)
	var hud: Hud = m.hud
	var on := 0
	var first := 0.0
	for e in eyes:
		if e.state == "dark":
			continue
		var me := _on_me(e)
		if me:
			on += 1
			first = maxf(first, clampf(e.st / num("charge_s"), 0.0, 1.0))
		var dist := e.at.distance_to(m.player.pos)
		if not me and (dist > KNEE_MARK_R or e.out.dot(m.player.pos - e.at) < 0.0):
			continue
		var q := hud._proj(e.at)
		var s := Vector2(q.x, q.y)
		if q.z > 0.0 and Rect2(20, 20, w - 40, h - 40).has_point(s):
			var r := clampf(3000.0 / maxf(dist, 1.0), 7.0, 22.0)
			if me:
				r = clampf(6000.0 / maxf(dist, 1.0), 14.0, 34.0)
				for c in 4:  # (the priority target's rotating brackets)
					var a := t * 5.0 + c * TAU / 4.0
					var p := s + Vector2.from_angle(a) * r
					ci.draw_polyline(PackedVector2Array([p + Vector2.from_angle(a + 2.4) * r * 0.45, p, p + Vector2.from_angle(a - 2.4) * r * 0.45]), red, 2.5)
			else:
				ci.draw_arc(s, r, 0.0, TAU, 20, Color(red, 0.75), 1.6)
			var k := clampf(e.hp / num("node_hp"), 0.0, 1.0)
			if authority() and k < 1.0:  # (a guest isn't told how hurt it is, only when it's out)
				ci.draw_rect(Rect2(s + Vector2(-r, r + 4.0), Vector2(r * 2.0, 3.0)), Color(red, 0.3))
				ci.draw_rect(Rect2(s + Vector2(-r, r + 4.0), Vector2(r * 2.0 * k, 3.0)), red)
		elif me:
			var cc := Vector2(w * 0.5, h * 0.5)
			var d := s - cc
			d = d.normalized() if d.length() > 0.001 else Vector2.RIGHT
			var g := cc + d * minf((w * 0.5 - 50.0) / maxf(absf(d.x), 0.01), (h * 0.5 - 50.0) / maxf(absf(d.y), 0.01))
			var n := d.orthogonal()
			ci.draw_colored_polygon(PackedVector2Array([g + d * 18.0, g - d * 9.0 + n * 11.0, g - d * 9.0 - n * 11.0]), Color(red, 0.75 + 0.25 * sin(t * 16.0)))
	if on == 0:
		return
	var msg := Lang.t("⚠ LASER ON YOU  レーザー照射  GET LOW OR BEHIND COVER") + ("  x%d" % on if on > 1 else "")
	var y := h * 0.31  # (under STRIKE IMMINENT's line)
	var tw := f.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	ci.draw_rect(Rect2((w - tw) * 0.5 - 14.0, y - 30.0, tw + 28.0, 52.0), Color(0, 0, 0, 0.5))
	ci.draw_string(f, Vector2((w - tw) * 0.5, y), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(red, 0.75 + 0.25 * sin(t * 16.0)))
	ci.draw_rect(Rect2(w * 0.5 - 160.0, y + 9.0, 320.0, 7.0), Color(red, 0.25))
	ci.draw_rect(Rect2(w * 0.5 - 160.0, y + 9.0, 320.0 * first, 7.0), red)


# --- tests ---

## --fl-shoot=2@8,0@9: a 120 mm slug's worth into that eye at that second, from 40 m out, through the rounds' own trace.
## --fl-hide=12: the first charge on you after that, half done: you're put where every eye's line is cut (the nearest hill or
## house), still off the ground, and held there 3 s.
var _shots_at := []
var _tests_read := false
var _said_t := 0.0
var _hide_pt := Vector3.ZERO
var _hide_n := 0.0
var _hide_s := _arg_f("--fl-hide=", 0.0)


func _test_eyes() -> void:
	if not _tests_read:
		_tests_read = true
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--fl-shoot="):
				for x in arg.substr(11).split(","):
					_shots_at.append([int(x.get_slice("@", 0)), float(x.get_slice("@", 1))])
	if _log and int(t / 5.0) != int(_said_t / 5.0):
		_said_t = t
		LogBatch.out("FORT-LASER #%d at %.1f s: on ME, by eye: %s" % [net_id, t, ", ".join(range(eyes.size()).map(func(i): return "%s %s" % [eyes[i].state, _why_not(i, m.player)]))])
	for s in _shots_at:
		if s[0] >= 0 and s[0] < eyes.size() and t >= float(s[1]):
			var e := eyes[int(s[0])]
			var from := e.at + e.out * 40.0
			var r := FortClass.trace_all(from, e.at - e.out * 5.0)
			LogBatch.out("FORT-LASER test round at eye %d meets %s" % [s[0], str(r[0]) if not r.is_empty() else "nothing"])
			if not r.is_empty():
				(r[2] as FortClass).hit(r[0], 300.0, r[1], -e.out)
			s[0] = -1
	if _hide_s > 0.0 and t > _hide_s:
		for i in eyes.size():
			if _on_me(eyes[i]) and eyes[i].st > num("charge_s") * 0.5:
				_hide_s = 0.0
				var p: PilotMech = m.player
				var was := p.pos
				for ring in range(1, 110):
					for a in 16:
						var q := was + Vector3(ring * 25.0, 0, 0).rotated(Vector3.UP, a * TAU / 16.0)
						q.y = Terrain.height(q.x, q.z) + num("low_m") + 2.0
						p.pos = q
						if range(eyes.size()).all(func(k): return _why_not(k, p).begins_with("behind")) and _why_not(i, p) != "behind its own body":
							LogBatch.out("FORT-LASER test: moved %.0f m, %s, %.0f m over the ground" % [was.distance_to(q), _why_not(i, p), num("low_m") + 2.0])
							_hide_pt = q
							_hide_n = 3.0
							return
				p.pos = was
				return
	if _hide_n > 0.0:
		_hide_n -= get_process_delta_time()
		m.player.pos = _hide_pt  # (held there till the shot's gone)
