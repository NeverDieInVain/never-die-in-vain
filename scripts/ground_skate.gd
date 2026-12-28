class_name GroundSkate
## THE GROUND SKATE (the Developer 2026-12-17, with an anime frame: "I want to get TSFs that are in jump mode but basically right
## on the ground to skate in this kind of pose, then as they go higher slightly it goes to how it is currently. Being in ground
## mode and doing boost dashes with shift etc also use this look"): travelling on the jump units right over the ground, the machine
## drops into a long low lunge, the hull pitched over it, the soles on the ground. Every way onto it is the one rule (want()): on
## the units, moving, under LOW m up. So jump mode low down, Shift's boost sprint on the legs and the Alt dash from the legs all
## take it, and all rise out of it into the poses they had (MechModel's surface skate, SKIM_STIFF, DynPose's throws).
##
## Drawn only, from what a model already has (grounded, throttle, its own measured velocity, its height over the ground): no
## flight, aim, damage or cockpit change, nothing on the net; the wing's and other players' machines work it out themselves.
##
## The hull's pitch goes in with _pose's own sums (hip_deg, so the jump units and the head answer to it); the hips' height and the
## legs are laid over the finished pose (hips_y, legs): each sole put at its own spot on the ground and the knee solved from
## there, so the feet stay down over the hull's bob and rough ground whatever the machine's leg lengths.
##
## AESTHETICS > GROUND SKATE POSE: OFF to start with (the Developer 2026-12-17: "have the new skate posing off as default"), all of
## them as they did look. --ground-skate=on|off for a run.
static var enabled := false

## Height over the ground (m): all of it under x, none over y. (Jump mode's assist holds 4 m, PilotMech.HOVER_HEIGHT.)
const LOW := Vector2(5.0, 11.0)
## Speed over the ground (m/s): none under x, all of it over y. Standing still on the units is the stance it was.
const SPEED := Vector2(5.0, 20.0)
const EASE_IN := 3.4  # per s onto it
const EASE_OUT := 2.6  # per s out of it
const EASE_SWORD := 9.0  # per s out of it as a sword move starts: the legs are its own

const AXIS_MAX := 62.0  # degrees the lunge turns from dead ahead toward a sideways travel
## The stance, a row for each machine's own proportions (fitted by Codex against each model's plates down to the lowest aim), the
## lead leg's number first, the trailing leg's second:
##   pitch / chest: the hips' pitch going straight ahead, the chest's on top of it (degrees, - over)
##   hip: the hip joints over the ankles; reach: the lead foot ahead, the trailing foot behind, along the way it's going; out:
##   each foot out from its own hip joint (all in leg lengths, thigh + shin)
##   knee / toe: how far each knee falls out of its leg's plane and each foot turns out (degrees)
##   heel: the trailing foot up on its toe (degrees); unit: the jump units' fire under straight back, pushing ahead (degrees)
##   sole: m the foot's mesh reaches under its rig's sole; arm: arm_k
const ROWS := {
	"f4": {"pitch": -22.0, "chest": -13.0, "hip": 0.74, "reach": Vector2(0.58, 0.42), "out": Vector2(0.176, 0.271), "knee": Vector2(1.0, 12.0),
		"toe": Vector2(4.0, 17.0), "heel": 3.0, "unit": 5.0, "sole": 0.052, "arm": 0.20},
	"f15": {"pitch": -20.0, "chest": -13.0, "hip": 0.76, "reach": Vector2(0.58, 0.42), "out": Vector2(0.148, 0.220), "knee": Vector2(-4.0, 16.0),
		"toe": Vector2(4.0, 21.0), "heel": 3.0, "unit": 6.0, "sole": 0.098, "arm": 0.135},
	"t94": {"pitch": -22.0, "chest": -14.0, "hip": 0.74, "reach": Vector2(0.57, 0.42), "out": Vector2(0.262, 0.270), "knee": Vector2(23.0, 14.0),
		"toe": Vector2(13.0, 17.0), "heel": 3.0, "unit": 6.0, "sole": 0.032, "arm": 0.18},
}
const ROW_ELSE := "f4"  # (any other machine's)
## Sideways and backwards: the hips' pitch, of the row's own.
const PITCH_SIDE := 0.6
const PITCH_BACK := 0.2
const HEAD_LEVEL := 1.0  # how much of the hull's pitch the head takes back out
const ROLL := 7.0  # degrees over toward a sideways travel
## It isn't a statue: speeding up digs the hull in and drops it, braking sits it up (Codex's offsets, 2026-12-17, at PUSH_FULL g): pitch, chest, heel, unit in degrees, hip and reach in leg lengths.
const PUSH_FULL := 3.0
const DRIVE := {"pitch": -3.0, "chest": -1.5, "hip": -0.023, "reach": Vector2(0.015, 0.025), "heel": 2.0, "unit": -2.0}
const BRAKE := {"pitch": 5.0, "chest": 1.5, "hip": 0.008, "reach": Vector2(-0.010, -0.025), "heel": -2.0, "unit": 2.0}
const BOB := Vector3(0.10, 5.3, 2.9)  # m, and its two rates
const STROKE_T := 0.42  # s the feet take to change over when the lead leg changes
const STROKE_LIFT := 0.9  # m the foot coming through is lifted
const STRETCH := 0.96  # of the leg at most: never quite straight
const STEP_MAX := 3.0  # m a foot follows ground higher or lower than the middle's


## How much of it this machine should be in (0..1), before the easing.
static func want(m: MechModel, on_ground: bool) -> float:
	if not enabled or m.fp_body or m.fallen or m.units_dead or m.legs_air or m.no_units or m.auto_pose == false:
		return 0.0
	if m.stance > 0.5 or m.haf > 0.0 or m.kneel > 0.0005 or m.brace_n != Vector3.ZERO or ((m.broken >> 4) & 3) != 0:
		return 0.0
	if m.style == "a10" or m.style == "a10k":
		return 0.0  # (the attackers hover on their own heavy stance)
	if not _sword_free(m) or m.vdash != 0.0:
		return 0.0  # (a sword move's own legs; the straight up and down dashes' own)
	if on_ground and m.throttle <= 0.6:
		return 0.0  # (walking, running, the landing slide)
	if not on_ground and m.throttle <= 0.1:
		return 0.0
	var k := smoothstep(SPEED.x, SPEED.y, Vector2(m._vloc.x, m._vloc.z).length())
	if k <= 0.0:
		return 0.0
	m._gsk_agl = _agl(m)  # (asked of the ground only once the rest holds)
	return k * (1.0 - smoothstep(LOW.x, LOW.y, m._gsk_agl))


static func _sword_free(m: MechModel) -> bool:
	return m._gs_legs.is_empty() and (m.sword_act == "" or m.sword_act == "guard" or m.sword_act == "draw")


## Once a pose (MechModel._motion): the weight, the way it's going, which leg leads.
static func step(m: MechModel, dt: float, on_ground: bool) -> void:
	if not enabled and m._gsk_w <= 0.0:
		return
	if m._gsk_w > 0.0:
		m._gsk_agl = _agl(m)
	var t := want(m, on_ground)
	if m.brace_n != Vector3.ZERO or m.fallen:
		m._gsk_w = 0.0  # (another pose has the whole machine)
	else:
		m._gsk_w = move_toward(m._gsk_w, t, dt * (EASE_IN if t > m._gsk_w else (EASE_OUT if _sword_free(m) else EASE_SWORD)))
	if m._gsk_w <= 0.0:
		m._gsk_fresh = true
		return
	var v := Vector2(m._vloc.x, m._vloc.z)
	var sp := v.length()
	if sp > 3.0:
		m._gsk_dir = v / sp if m._gsk_fresh else m._gsk_dir.lerp(v / sp, 1.0 - exp(-7.0 * dt))
	# The lead leg: the one on the side it's going (backwards, the other: the feet stay along the way it travels). It changes
	# only once the travel is well over to that side, and not again before the last change is done.
	var back := -1.0 if m._gsk_dir.y < -0.25 else 1.0
	var over := m._gsk_dir.x * back
	if m._gsk_fresh:
		m._gsk_lead = 1.0 if over > 0.3 else -1.0
		m._gsk_ph = m._gsk_lead
	elif absf(m._gsk_ph - m._gsk_lead) < 0.01 and absf(over) > 0.3 and signf(over) != m._gsk_lead:
		m._gsk_lead = signf(over)
	m._gsk_ph = move_toward(m._gsk_ph, m._gsk_lead, dt * 2.0 / STROKE_T)
	var th := clampf(rad_to_deg(atan2(over, absf(m._gsk_dir.y))), -AXIS_MAX, AXIS_MAX)
	m._gsk_axis = th if m._gsk_fresh else lerpf(m._gsk_axis, th, 1.0 - exp(-7.0 * dt))
	var g := clampf(m._lacc.z / 9.8, -3.0, 3.0)
	m._gsk_push = MechModel._spring(Vector2.ZERO if m._gsk_fresh else m._gsk_push, g, 5.0, 0.5, dt)
	m._gsk_fresh = false


## The weight now, eased, less what S's retro brake and a straight climb have of the machine.
static func weight(m: MechModel) -> float:
	if m._gsk_w <= 0.0:
		return 0.0
	return smoothstep(0.0, 1.0, m._gsk_w) * (1.0 - m._stance_eased) * (1.0 - m._brake_w) * (1.0 - smoothstep(0.0, 1.0, m._climb_k)) * (1.0 - absf(m._vdash_s))


static var _try := {}  # (tools/ground_skate_shots.gd --row=: numbers tried over a row's)


static func row(m: MechModel) -> Dictionary:
	if not _try.is_empty():
		return (ROWS.get(m.style, ROWS[ROW_ELSE]) as Dictionary).merged(_try, true)
	return ROWS.get(m.style, ROWS[ROW_ELSE])


## The push's share (0..1 speeding up, 0..-1 braking) and what it adds to one of the row's numbers.
static func _push(m: MechModel, k: String) -> float:
	var u := clampf(m._gsk_push.x / PUSH_FULL, -1.0, 1.0)
	return u * float(DRIVE[k]) if u > 0.0 else -u * float(BRAKE[k])


static func chest_deg(m: MechModel) -> float:
	return float(row(m)["chest"]) + _push(m, "chest")


static func unit_deg(m: MechModel) -> float:
	return float(row(m)["unit"]) + _push(m, "unit")


## How much of its sideways swing a jump unit keeps (its arm's servo): little skating ahead, clear of the wide legs; all of it
## going sideways.
static func arm_k(m: MechModel) -> float:
	return lerpf(1.0, float(row(m)["arm"]), m._gsk_now * m._gsk_dir.y * m._gsk_dir.y)


## The hips' pitch (degrees, - forward).
static func hip_deg(m: MechModel) -> float:
	var d := m._gsk_dir
	var p := float(row(m)["pitch"]) * (PITCH_SIDE * d.x * d.x + (1.0 if d.y > 0.0 else PITCH_BACK) * d.y * d.y)
	return p + _push(m, "pitch")


## The hips' roll (degrees, raw: - tips the top right).
static func roll_deg(m: MechModel) -> float:
	return -ROLL * clampf(m._gsk_dir.x, -1.0, 1.0)


## Its height over the ground; with no ground to ask (a hangar, the menu, a stage of its own) far off it: none of this there.
static func _agl(m: MechModel) -> float:
	if not m.is_inside_tree() or not MechModel.ground_fn.is_valid():
		return 1.0e6
	var gp := m.global_position
	return gp.y - float(MechModel.ground_fn.call(gp.x, gp.z))


## The hips' height over the model's origin (m): down onto the ground itself, however high over it the machine rides.
static func hips_y(m: MechModel) -> float:
	var L := m._thigh + m._shin
	var low := float(row(m)["hip"]) + _push(m, "hip")
	var bob := BOB.x * (0.65 * sin(m._hover_t * BOB.y) + 0.35 * sin(m._hover_t * BOB.z + 1.3))
	return low * L + m._ankle + float(row(m)["sole"]) - maxf(m._gsk_agl, 0.0) + bob


## The legs, over the finished pose, the hips at their height: each sole at its own spot on the ground, the knee solved.
static func legs(m: MechModel, w: float) -> void:
	var L := m._thigh + m._shin
	var rw := row(m)
	var u := clampf(m._gsk_push.x / PUSH_FULL, -1.0, 1.0)
	var reach: Vector2 = (rw["reach"] as Vector2) + ((DRIVE["reach"] as Vector2) * u if u > 0.0 else (BRAKE["reach"] as Vector2) * -u)
	var out: Vector2 = rw["out"]
	var knee: Vector2 = rw["knee"]
	var toe: Vector2 = rw["toe"]
	var mx := m.global_transform if m.is_inside_tree() else m.transform
	var f := -mx.basis.z
	var yb := Basis(Vector3.UP, atan2(-f.x, -f.z))  # (the heading alone: a drawn lean of the whole model doesn't tip the ground)
	var hb := (mx.basis.orthonormalized() * m.hips.basis).orthonormalized()
	var hx := mx * m.hips.transform
	var ground := m.is_inside_tree() and MechModel.ground_fn.is_valid() and not m._crude and not m._lite
	var flat := mx.origin.y - m._gsk_agl  # (the ground under the machine's middle)
	var ax := deg_to_rad(m._gsk_axis)
	var along := Vector3(sin(ax), 0.0, -cos(ax))
	var lead_r := smoothstep(-1.0, 1.0, m._gsk_ph)  # 0 the left leg leads .. 1 the right
	# (on its way in or out the hull isn't down at its height yet: the legs take the shape they'll have there, not a reach for the ground)
	var down := (hips_y(m) - m.hips.position.y) * clampf((1.0 - w) * 10.0, 0.0, 1.0)
	var lift := sin(PI * clampf(0.5 + 0.5 * m._gsk_ph, 0.0, 1.0)) * STROKE_LIFT
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var k := lead_r if i == 1 else 1.0 - lead_r  # 1 the leading foot .. 0 the trailing one
		var j := hx * m.legs[i].position
		j.y += down
		var at := yb * (along * lerpf(-reach.y, reach.x, k) * L + Vector3(side * lerpf(out.y, out.x, k) * L, 0.0, 0.0))
		var p := Vector3(j.x + at.x, flat, j.z + at.z)
		if ground:
			p.y = clampf(float(MechModel.ground_fn.call(p.x, p.z)), flat - STEP_MAX, flat + STEP_MAX)
		var heel := deg_to_rad(maxf(float(rw["heel"]) + _push(m, "heel"), 0.0)) * (1.0 - k)
		var drop := j.y - p.y - m._ankle
		var far := Vector2(p.x - j.x, p.z - j.z)
		var most := sqrt(maxf(STRETCH * STRETCH * L * L - drop * drop, 1.0))
		if far.length() > most:  # (more than the leg has, a wide sideways step or falling ground: the foot brought in, not lifted)
			far *= most / far.length()
			p.x = j.x + far.x
			p.z = j.z + far.y
		p.y += float(rw["sole"]) + m._ankle * cos(heel) + float(m.rig["heel"]) * sin(heel) + (lift if (i == 1) == (m._gsk_lead > 0.0) else 0.0)
		var d := p - j
		var dl := clampf(d.length(), 0.45 * L, L * 0.992)
		d = d.normalized()
		# Two bones in the plane of the way ahead and the line to the ankle, the knee ahead of it, then let fall outward.
		var ta := deg_to_rad(lerpf(toe.y, toe.x, k))
		var ahead := yb * Vector3(side * sin(ta), 0.0, -cos(ta))
		var kn := (ahead - d * ahead.dot(d)).normalized()
		kn = kn.rotated(d, side * deg_to_rad(lerpf(knee.y, knee.x, k)))
		var ca := clampf((m._thigh * m._thigh + dl * dl - m._shin * m._shin) / (2.0 * m._thigh * dl), -1.0, 1.0)
		var t_dir := d * ca + kn * sqrt(1.0 - ca * ca)
		var s_dir := (d * dl - t_dir * m._thigh).normalized()
		var x := kn.cross(-d).normalized()
		if x.dot(hb.x) < 0.0:
			x = -x
		var tb := Basis(x, -t_dir, x.cross(-t_dir)).orthonormalized()
		var sb := Basis(x, -s_dir, x.cross(-s_dir)).orthonormalized()
		var fz := -ahead
		var fb := Basis(Vector3.UP.cross(fz).normalized(), Vector3.UP, fz).orthonormalized() * Basis(Vector3.RIGHT, -heel)
		m.legs[i].basis = _mix(m.legs[i].basis, hb.transposed() * tb, w)
		m.shins[i].basis = _mix(m.shins[i].basis, tb.transposed() * sb, w)
		m.feet[i].basis = _mix(m.feet[i].basis, sb.transposed() * fb, w)


static func _mix(a: Basis, b: Basis, w: float) -> Basis:
	return b.orthonormalized() if w >= 0.999 else Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), w))
