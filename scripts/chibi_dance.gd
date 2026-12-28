class_name ChibiDance
extends RefCounted
## The dance floor's moves on the chibi rig (scripts/chibi.gd: `dance`, `dance_beat`; scripts/dance_floor.gd).
## Original, generic party moves, every one looping on the music's beat (dance_beat: beats, continuous):
##
##   dab      the dab: one arm thrown up and out, the face tucked into the other elbow, side to side
##   floss    a floss-style swing: straight arms swung side to side, front and back, the hips the other way
##   robot    the robot: stiff 90-degree arms snapping to a new pose on every beat, the head clicking round
##   shuffle  a shuffle: quick heel kicks out on the half beats, a bounce, arms pumping
##   disco    the disco point: up to the sky, down across the hip, the hips swaying
##   glide    a moonwalk-style glide: the heels lifting in turn, the body sliding back and forth
##   noodle   the noodle: a wave travelling arm to arm, everything wobbling
##   hype     the hype bounce: hopping on the beat, fists pumping overhead in turn
##   free     freestyle: a new move every 8 beats
##
## Each pose is laid over whatever the chibi's own animation made this frame, weighted (in / out and a
## crossfade between moves): hands by the rig's arm IK (Chibi._drill_arm, torso space), the rest by
## rotations. Cosmetics ride on the head and body, so hats and auras stay on.

const MOVES := ["dab", "floss", "robot", "shuffle", "disco", "glide", "noodle", "hype", "free"]
const NAMES := ["DAB", "FLOSS", "ROBOT", "SHUFFLE", "DISCO POINT", "GLIDE", "NOODLE", "HYPE BOUNCE", "FREESTYLE"]
const FREE_ORDER := ["dab", "shuffle", "disco", "robot", "noodle", "floss", "glide", "hype"]


## Chibi._process: blend toward the move (or out of it) and lay it on.
static func tick(c: Chibi, dt: float) -> void:
	var want := c.dance != "" and not c.sitting
	c._dw = move_toward(c._dw, 1.0 if want else 0.0, dt * 5.0)
	if c.dance != "" and c.dance != c._dance_cur:
		c._dance_prev = c._dance_cur
		c._dance_cur = c.dance
		c._dance_x = 0.0 if c._dance_prev != "" else 1.0
	c._dance_x = move_toward(c._dance_x, 1.0, dt * 4.0)
	var w := c._dw * (1.0 - clampf(c.move, 0.0, 1.0))
	c.hips.position.x = 0.0  # (the moves offset these; the rig's own animation never sets them)
	c.body.position.z = 0.0
	if w <= 0.001:
		if c._dw <= 0.0:
			c._dance_cur = ""
		return
	var b := c.dance_beat
	if c._dance_x < 1.0 and c._dance_prev != "":
		_pose(c, c._dance_prev, b, w)
	_pose(c, c._dance_cur, b, w * _ease(c._dance_x))


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


static func _pose(c: Chibi, id: String, b: float, w: float) -> void:
	if id == "free":
		id = FREE_ORDER[int(floor(b / 8.0)) % FREE_ORDER.size()]
	match id:
		"dab":
			_dab(c, b, w)
		"floss":
			_floss(c, b, w)
		"robot":
			_robot(c, b, w)
		"shuffle":
			_shuffle(c, b, w)
		"disco":
			_disco(c, b, w)
		"glide":
			_glide(c, b, w)
		"noodle":
			_noodle(c, b, w)
		"hype":
			_hype(c, b, w)


# --- helpers ---

## Shoulder of a side (-1 left, +1 right), torso space.
static func _sh(c: Chibi, side: float) -> Vector3:
	return Vector3(side * float(c._B.get("sh_x", 0.12)), float(c._B.get("sh_y", 0.24)), 0.0)


## One hand to `target` (torso space), the elbow toward `pole`, weighted over the current pose.
static func _hand(c: Chibi, side: float, target: Vector3, pole: Vector3, w: float) -> void:
	var arm: Node3D = c.arm_r if side > 0.0 else c.arm_l
	var elb: Node3D = c.elbow_r if side > 0.0 else c.elbow_l
	var rest_b := arm.transform.basis.orthonormalized()
	var rest_e := elb.rotation
	c._drill_arm(arm, elb, side, target, pole)
	arm.transform.basis = rest_b.slerp(arm.transform.basis.orthonormalized(), w)
	elb.rotation = rest_e.lerp(elb.rotation, w)


## Both knees bent by angle a (the thighs forward as much, the shins back twice): the hips drop so
## the feet stay on the floor.
static func _crouch(c: Chibi, a: float, w: float) -> void:
	c.thigh_l.rotation.x = lerpf(c.thigh_l.rotation.x, a, w)
	c.thigh_r.rotation.x = lerpf(c.thigh_r.rotation.x, a, w)
	c.knee_l.rotation.x = lerpf(c.knee_l.rotation.x, -2.0 * a, w)
	c.knee_r.rotation.x = lerpf(c.knee_r.rotation.x, -2.0 * a, w)
	c.body.position.y += -c._hip_y * 0.5 * (1.0 - cos(a)) * 2.0 * w


## A bounce on every beat: lowest on the beat.
static func _bounce(b: float) -> float:
	return 0.5 + 0.5 * cos(TAU * b)


static func _frac(x: float) -> float:
	return x - floor(x)


## A smoothed square wave (-1 .. 1), period 2 beats, switching on the beat.
static func _swing(b: float, sharp := 3.0) -> float:
	return clampf(sin(PI * b) * sharp, -1.0, 1.0)


# --- the moves ---

static func _dab(c: Chibi, b: float, w: float) -> void:
	# Hit the dab on the beat, hold it, switch sides every two beats.
	var side := 1.0 if int(floor(b / 2.0)) % 2 == 0 else -1.0
	var ph := _frac(b / 2.0) * 2.0  # 0..2 within this side
	var hit := clampf(ph / 0.25, 0.0, 1.0)  # (snaps in over a quarter beat)
	hit = _ease(hit) * (1.0 - clampf((ph - 1.75) / 0.25, 0.0, 1.0) * 0.6)
	var sh := _sh(c, side)
	var osh := _sh(c, -side)
	var reach := float(c._B.get("upper", 0.14)) + float(c._B.get("fore", 0.125))
	var out := sh + Vector3(side * reach * 0.62, reach * 0.8, 0.0)
	var tuck := Vector3(side * 0.03, osh.y + 0.13, -0.15)  # the other hand by the far cheek, the elbow up across the face
	var low_a := sh + Vector3(side * 0.08, -reach * 0.8, -0.02)
	var low_b := osh + Vector3(-side * 0.08, -reach * 0.8, -0.02)
	_hand(c, side, low_a.lerp(out, hit), sh + Vector3(side * 0.3, -0.1, 0.1), w)
	_hand(c, -side, low_b.lerp(tuck, hit), osh + Vector3(-side * 0.25, 0.3, -0.1), w)
	c.head.rotation.x -= 0.38 * hit * w
	c.head.rotation.y += -side * 0.35 * hit * w
	c.head.rotation.z += side * 0.25 * hit * w
	c.torso.rotation.z += -side * 0.12 * hit * w
	c.torso.rotation.y += -side * 0.15 * hit * w
	_crouch(c, 0.16 + 0.08 * hit + 0.07 * _bounce(b), w)  # (a bounce in the knees while it holds)


static func _floss(c: Chibi, b: float, w: float) -> void:
	var s := sin(PI * b)  # side to side over two beats
	var fb := sin(PI * b + PI * 0.5)  # front / back, a quarter out of step
	var reach := float(c._B.get("upper", 0.14)) + float(c._B.get("fore", 0.125))
	for side in [-1.0, 1.0]:
		var sh := _sh(c, side)
		var z: float = fb * 0.11 * side  # one arm in front, the other behind
		var tgt := Vector3(s * reach * 0.62 + side * 0.02, sh.y - reach * 0.78, z)
		_hand(c, side, tgt, sh + Vector3(side * 0.1, 0.0, 0.3), w)
	c.hips.position.x += -s * 0.045 * w
	c.hips.rotation.z += -s * 0.12 * w
	c.torso.rotation.z += s * 0.16 * w
	c.head.rotation.z += -s * 0.1 * w
	_crouch(c, 0.12 + 0.06 * _bounce(b * 2.0), w)


static func _robot(c: Chibi, b: float, w: float) -> void:
	# A new stiff pose on every beat, snapped in fast.
	var i := int(floor(b))
	var k := _ease(clampf(_frac(b) / 0.14, 0.0, 1.0))
	var a := _robot_pose(c, i - 1)
	var p := _robot_pose(c, i)
	for side in [-1.0, 1.0]:
		var j := 0 if side < 0.0 else 1
		var sh := _sh(c, side)
		var tgt: Vector3 = (a[j] as Vector3).lerp(p[j], k)
		_hand(c, side, tgt, sh + Vector3(side * 0.35, -0.02, 0.05), w)
	var head_y: float = lerpf(a[2], p[2], k)
	c.head.rotation.y += head_y * w
	c.head.rotation.x -= 0.05 * w
	c.torso.rotation.y += head_y * 0.35 * w
	c.body.rotation.z *= 1.0 - w  # (no sway: a robot)
	_crouch(c, 0.1 + 0.04 * (1.0 - k), w)


## Robot pose n: [left hand, right hand, head turn]: upper arms level out to the side, the forearms up
## or down (90 degrees), or both forearms forward.
static func _robot_pose(c: Chibi, n: int) -> Array:
	var up := float(c._B.get("upper", 0.14))
	var fo := float(c._B.get("fore", 0.125)) + 0.035
	var l := _sh(c, -1.0)
	var r := _sh(c, 1.0)
	var poses := [
		[l + Vector3(-up, fo, 0), r + Vector3(up, -fo, 0), 0.5],
		[l + Vector3(-up, -fo, 0), r + Vector3(up, fo, 0), -0.5],
		[l + Vector3(-up * 0.4, -0.02, -fo), r + Vector3(up * 0.4, -0.02, -fo), 0.0],
		[l + Vector3(-up, fo, 0), r + Vector3(up, fo, 0), 0.0],
	]
	return poses[posmod(n, poses.size())]


static func _shuffle(c: Chibi, b: float, w: float) -> void:
	var hb := b * 2.0  # half beats
	var leg := int(floor(hb)) % 2
	var ph := _frac(hb)
	var kick := sin(ph * PI)  # out and back in each half beat
	var tk: Node3D = c.thigh_l if leg == 0 else c.thigh_r
	var kk: Node3D = c.knee_l if leg == 0 else c.knee_r
	_crouch(c, 0.22 + 0.06 * _bounce(hb), w)
	tk.rotation.x = lerpf(tk.rotation.x, 0.15 + 0.25 * kick, w)
	tk.rotation.z = lerpf(tk.rotation.z, (-0.55 if leg == 0 else 0.55) * kick, w)
	kk.rotation.x = lerpf(kk.rotation.x, -0.25 - 0.3 * (1.0 - kick), w)
	for side in [-1.0, 1.0]:
		var sh := _sh(c, side)
		var pump := sin(PI * hb + (0.0 if side < 0.0 else PI))
		_hand(c, side, sh + Vector3(side * 0.06, -0.1 + 0.05 * pump, -0.12 - 0.04 * pump), sh + Vector3(side * 0.2, -0.25, 0.1), w)
	c.torso.rotation.y += (0.12 if leg == 0 else -0.12) * w
	c.hips.rotation.y += (-0.15 if leg == 0 else 0.15) * w


static func _disco(c: Chibi, b: float, w: float) -> void:
	# Point up on beat 1, down across the hip on beat 2; switch arms every 4 beats.
	var side := 1.0 if int(floor(b / 4.0)) % 2 == 0 else -1.0
	var up := 0.5 - 0.5 * cos(PI * b)  # 0 on even beats -> 1 on odd
	up = _ease(clampf((up - 0.15) / 0.7, 0.0, 1.0))
	var sh := _sh(c, side)
	var osh := _sh(c, -side)
	var reach := float(c._B.get("upper", 0.14)) + float(c._B.get("fore", 0.125))
	var hi := sh + Vector3(side * reach * 0.62, reach * 0.78, 0.0)
	var lo := Vector3(-side * 0.08, sh.y - reach * 0.95, -0.1)
	_hand(c, side, lo.lerp(hi, up), sh + Vector3(side * 0.3, 0.0, 0.1), w)
	_hand(c, -side, osh + Vector3(-side * 0.07, -0.2, 0.02), osh + Vector3(-side * 0.3, -0.1, 0.05), w)  # hand on the hip
	c.head.rotation.x += (0.15 * up - 0.18 * (1.0 - up)) * w
	c.head.rotation.y += side * (0.25 * up - 0.15) * w
	c.hips.rotation.z += side * (0.14 * up - 0.07) * w
	c.hips.position.x += -side * (0.03 * up - 0.015) * w
	c.torso.rotation.z += -side * (0.12 * up - 0.06) * w
	_crouch(c, 0.1 + 0.08 * (1.0 - up), w)


static func _glide(c: Chibi, b: float, w: float) -> void:
	# The heels lift in turn on the beat while the body slides back for 4 beats, then forward for 4.
	var leg := int(floor(b)) % 2
	var ph := _frac(b)
	var lift := _ease(clampf(ph / 0.3, 0.0, 1.0))
	var tk: Node3D = c.thigh_l if leg == 0 else c.thigh_r
	var kk: Node3D = c.knee_l if leg == 0 else c.knee_r
	var to: Node3D = c.thigh_r if leg == 0 else c.thigh_l
	tk.rotation.x = lerpf(tk.rotation.x, 0.35 * lift + 0.35 * (1.0 - lift), w)
	kk.rotation.x = lerpf(kk.rotation.x, -0.75, w)
	to.rotation.x = lerpf(to.rotation.x, -0.12, w)
	var cyc := _frac(b / 8.0) * 2.0
	var slide := cyc if cyc < 1.0 else 2.0 - cyc
	c.hips.position.x += (slide - 0.5) * 0.2 * w
	c.body.position.y += -0.03 * w
	c.torso.rotation.x += 0.12 * w
	for side in [-1.0, 1.0]:
		var sh := _sh(c, side)
		var sw := sin(PI * b + (0.0 if side < 0.0 else PI))
		_hand(c, side, sh + Vector3(side * 0.05, -0.2, -0.06 + 0.07 * sw), sh + Vector3(side * 0.2, -0.2, 0.15), w)
	c.head.rotation.x += 0.08 * w
	c.head.rotation.z += sin(PI * b * 0.5) * 0.08 * w


static func _noodle(c: Chibi, b: float, w: float) -> void:
	var reach := float(c._B.get("upper", 0.14)) + float(c._B.get("fore", 0.125))
	var ph := TAU * b * 0.5
	for side in [-1.0, 1.0]:
		var sh := _sh(c, side)
		var lag: float = 0.0 if side < 0.0 else PI * 0.8  # (the wave runs left hand -> right hand)
		var y: float = sin(ph - lag) * 0.1
		_hand(c, side, sh + Vector3(side * reach * 0.88, y, -0.03), sh + Vector3(side * 0.12, -sin(ph - lag - 0.6) * 0.3, -0.05), w)
	c.torso.rotation.z += sin(ph - PI * 0.4) * 0.14 * w
	c.head.rotation.z += sin(ph - PI * 0.6) * 0.22 * w
	c.head.rotation.x += cos(TAU * b) * 0.06 * w
	c.hips.rotation.z += -sin(ph - PI * 0.2) * 0.1 * w
	_crouch(c, 0.12 + 0.07 * _bounce(b), w)


static func _hype(c: Chibi, b: float, w: float) -> void:
	var ph := _frac(b)
	var air := sin(ph * PI)  # off the floor between the beats
	c.body.position.y += air * 0.07 * w
	_crouch(c, 0.32 * (1.0 - air) + 0.06, w)
	var side := 1.0 if int(floor(b)) % 2 == 0 else -1.0
	var reach := float(c._B.get("upper", 0.14)) + float(c._B.get("fore", 0.125))
	var sh := _sh(c, side)
	var osh := _sh(c, -side)
	var punch := _ease(clampf(ph / 0.35, 0.0, 1.0))
	_hand(c, side, (sh + Vector3(side * 0.05, -0.05, -0.12)).lerp(sh + Vector3(side * reach * 0.45, reach * 0.88, 0.0), punch), sh + Vector3(side * 0.3, 0.1, 0.0), w)
	_hand(c, -side, osh + Vector3(-side * 0.05, -0.04, -0.13), osh + Vector3(-side * 0.25, -0.2, 0.05), w)
	c.head.rotation.x += (0.12 * air - 0.05) * w
	c.torso.rotation.x += -0.08 * (1.0 - air) * w
