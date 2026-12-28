class_name DynPose
## THE DYNAMIC BOOST POSES (on by default since the Developer approved the mock-up 2026-12-09, "yes looks good"; --dynpose=off, or
## ENABLED false for everyone, puts the old poses back exactly; tag checkpoint-pre-dynpose-default-2026-12-09 is the code before
## the switch. The Developer 2026-12-09: the boost moves "more dynamic than
## vaguely lean in the direction of the dash"). Procedural, layered on MechModel's pose; drawn only, from state the model already
## has (burn_k, thrust_dir, its own measured velocity and turn): no timing, physics, cockpit or aim changes.
##
## THE ALT DASH (the Forefront hard burn, burn_k up, in the air): three phases. A short kick-off crouch (KICK_T), the throw by the
## way it goes (forward: a low dive, the legs trailing; sideways: rolled hard over, the legs scissored and swung the other way as a
## counterweight; back: the knees drawn up, braced), then a settle on a spring that runs a little past rest. THROWS has three
## variants a way, picked at random, never the same one twice running. A dash chained in mid-throw or mid-settle skips the crouch
## and springs from wherever the pose is straight into the new throw; cancelled into anything else the springs carry it out.
##
## THE SHIFT SKIM (the boost sprint on the ground): the lean follows the acceleration (SKIM_*: upright cruising, more pushing
## off, tipped back braking), banks into turns, the legs trail a little on their own springs off the braced stance, the arms
## counter them a touch (not firing), the jump units sway. Kept near upright: the drama is the Alt dash's.
##
## Per style: STYLE_K scales (the F-4 and the F-15 each their own); never one style's look through the other's data.

## THE REVERT SWITCH: false turns the dynamic poses off for everyone (the old poses exactly, as --dynpose=off does for one run).
const ENABLED := true  # (the Developer 2026-12-09: "make them the right hand side": the dynamic poses on again; false puts the old poses back)
static var _on := -1
static var _rng := RandomNumberGenerator.new()

## The channels (degrees unless noted), each a spring (value, rate) in MechModel._dp:
const C_HIP := 0  # the hips' pitch added (- forward)
const C_ROLL := 1  # the hips' roll added (raw: + tips the top left)
const C_TORSO := 2  # the chest's pitch added on the hips (- over)
const C_TROLL := 3  # the chest's roll added
const C_LEG := 4  # 4..7 the left leg's target [thigh from the model's plumb, knee, foot pitch, lat raw (+ the foot to the right)], 8..11 the right's
const C_LW := 12  # the legs' blend onto the targets (0..1, runs a little past on the settle)
const C_SKL := 13  # the skim's lean (degrees forward)
const C_SKR := 14  # the skim's extra bank (raw roll)
const C_TRAIL := 15  # 15, 16: each leg's trail on the skim (thigh, - back)
const C_SLAT := 17  # 17, 18: each leg's swing out of a turn (raw lat)
const C_ARM := 19  # 19, 20: each arm's counter (radians of pitch on the aim, not firing)
const N := 21

## The knees never fold past this in the dash (the Developer 2026-12-09: "undo your edit that made the knee in every pose tucked up
## tight"): the throws' and the kick's knee targets clamped to it, the rest of the dynamic pose as before.
const KNEE_MAX_BEND := -35.0
const KICK_T := 0.1  # s: the kick-off crouch
const CHAIN_W := 0.2  # a dash starting with the pose still this much on is a chain: no crouch
## The kick-off crouch: [thigh, knee, foot, lat out]; and the wind-up against the way it'll go (degrees per unit of the way).
const KICK_LEG := Vector4(30.0, -78.0, -28.0, 8.0)
const KICK_WIND := 6.0
## The throws (legs: left, right, [thigh, knee, foot, lat]); forward and back with lat as the splay out, the sideways ones as
## for a dash to the RIGHT with lat raw (the left dash mirrored). HIP / TORSO / ROLL: the body's share on top of the drawn lean.
const THROWS := {
	"f": [[Vector4(-20.0, -18.0, -58.0, 4.0), Vector4(-32.0, -30.0, -62.0, 4.0)],  # the long dive: both trailing
		[Vector4(28.0, -88.0, -42.0, 6.0), Vector4(-34.0, -18.0, -62.0, 3.0)],  # the sprinter: one knee driven up, one trailing
		[Vector4(-12.0, -62.0, -52.0, 10.0), Vector4(-18.0, -68.0, -50.0, 10.0)]],  # the frog: both heels kicked up behind
	"s": [[Vector4(-26.0, -58.0, -50.0, -20.0), Vector4(26.0, -34.0, -34.0, -8.0)],  # the scissor: the lead leg forward, the other back
		[Vector4(30.0, -96.0, -30.0, -24.0), Vector4(40.0, -102.0, -26.0, -12.0)],  # the tuck: knees up, swung away
		[Vector4(-12.0, -28.0, -52.0, -32.0), Vector4(12.0, -24.0, -44.0, 12.0)]],  # the split: the trailing leg flung wide
	"b": [[Vector4(72.0, -115.0, 12.0, 8.0), Vector4(62.0, -108.0, 6.0, 8.0)],  # both knees up
		[Vector4(38.0, -24.0, 26.0, 6.0), Vector4(72.0, -118.0, 2.0, 9.0)],  # one leg out braced like a brake, one tucked
		[Vector4(60.0, -95.0, 16.0, 16.0), Vector4(64.0, -100.0, 16.0, 16.0)]],  # the wide brace
}
const THROW_HIP := Vector3(-14.0, -4.0, 10.0)  # (forward, sideways, back) the hips' extra pitch
const THROW_TORSO := Vector3(-6.0, 0.0, -10.0)  # the chest's: over the dive; curled into the back brace
const THROW_ROLL := 14.0  # sideways: the hips' extra roll into it
const THROW_TROLL := 6.0
## Springs [stiffness, damping]: into the throw, the settle (below 1: the overshoot), the kick.
const SPR_THROW := Vector2(11.0, 0.55)
const SPR_SETTLE := Vector2(7.5, 0.42)
const SPR_KICK := Vector2(26.0, 0.8)
## The skim: [cruising lean, per g of push, per g of brake (back), most forward, most back] and the bank (deg per rad/s at
## SKIM_V m/s), the legs' trail (deg per g), the swing out of a turn, the arms' counter, the units' sway (deg).
const SKIM_LEAN := Vector4(8.0, 7.0, 6.0, 18.0)
const SKIM_BACK := -6.0
const SKIM_V := 60.0
const SKIM_BANK := 9.0
const SKIM_BANK_MAX := 10.0
const SKIM_TRAIL := 8.0
const SKIM_TRAIL_MAX := 16.0
const SKIM_SWING := 5.0
const SKIM_ARM := 4.0
const SKIM_UNIT_SWAY := 4.0
## Per style (the F-4 "f4", the F-15 "f15"; any other 1.0): [the throw's legs, the body's pitch / roll, the skim's].
const STYLE_K := {
	"f4": Vector3(1.0, 1.0, 1.0),
	"f15": Vector3(1.0, 1.0, 1.0),
	"t94": Vector3(1.0, 1.0, 1.0),
}


## --plumefix (test only, a proposal awaiting the Developer's OK): the units swing clear of the thrown legs (MechModel._plume_clear).
static var _pfix := -1
static func plumefix() -> bool:
	if _pfix < 0:
		_pfix = 1 if "--plumefix" in OS.get_cmdline_user_args() else 0
	return _pfix == 1


static func on() -> bool:
	if _on < 0:
		_on = 1 if ENABLED and not "--dynpose=off" in OS.get_cmdline_user_args() else 0
		_rng.randomize()
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--dynseed="):
				_rng.seed = int(a.substr(10))
	return _on == 1


## Once a pose, before the legs (MechModel._motion): the dash's phase, the targets, the springs.
static func step(m: MechModel, dt: float, on_ground: bool) -> void:
	if m._dp.size() != N:
		m._dp.resize(N)
		m._dp.fill(Vector2.ZERO)
		m._dp_tgt.resize(N)
		m._dp_tgt.fill(0.0)
	var sk: Vector3 = STYLE_K.get(m.style, Vector3.ONE)
	var tgt := m._dp_tgt
	# --- the Alt dash ---
	var td := Vector2(m.thrust_dir.x, -m.thrust_dir.z)  # (right, forward: the hard burn's way, PilotMech._hd_tl)
	var burning := m.burn_k > 0.5 and m.throttle > 0.9 and not on_ground and not m.fallen and td.length() > 0.3
	var spr := SPR_SETTLE
	if burning:
		var d := td.normalized()
		if not m._dp_burn or d.dot(m._dp_dir) < 0.7:  # (a fresh dash, or one chained another way)
			var chained := m._dp[C_LW].x > CHAIN_W
			m._dp_t = KICK_T if chained else 0.0
			m._dp_dir = d
			var cls := _cls(d)
			var last: int = m._dp_last.get(cls, -1)
			var v := _rng.randi_range(0, 1 if last >= 0 else 2)
			if last >= 0 and v >= last:
				v += 1  # (never the same one twice running)
			m._dp_last[cls] = v
			m._dp_var = v
		m._dp_burn = true
		m._dp_t += dt
		var d2 := m._dp_dir
		var wf := maxf(d2.y, 0.0) * maxf(d2.y, 0.0)
		var wb := maxf(-d2.y, 0.0) * maxf(-d2.y, 0.0)
		var ws := d2.x * d2.x
		var r := signf(d2.x) if d2.x != 0.0 else 1.0
		if m._dp_t < KICK_T:  # the kick-off crouch, wound up against the way it'll go
			spr = SPR_KICK
			for i in 2:
				var side := -1.0 if i == 0 else 1.0
				tgt[C_LEG + 4 * i] = KICK_LEG.x
				tgt[C_LEG + 4 * i + 1] = KICK_LEG.y
				tgt[C_LEG + 4 * i + 2] = KICK_LEG.z
				tgt[C_LEG + 4 * i + 3] = side * KICK_LEG.w
			tgt[C_HIP] = KICK_WIND * d2.y * sk.y
			tgt[C_ROLL] = KICK_WIND * d2.x * sk.y
			tgt[C_TORSO] = 0.0
			tgt[C_TROLL] = 0.0
		else:  # the throw
			spr = SPR_THROW
			var vi := m._dp_var
			for i in 2:
				var side := -1.0 if i == 0 else 1.0
				var f: Vector4 = THROWS["f"][vi][i]
				var b: Vector4 = THROWS["b"][vi][i]
				var s: Vector4 = THROWS["s"][vi][i if r > 0.0 else 1 - i]  # (a left dash: the legs swapped and mirrored)
				var s_lat := s.w * r
				for c in 3:
					tgt[C_LEG + 4 * i + c] = f[c] * wf + b[c] * wb + s[c] * ws
				tgt[C_LEG + 4 * i + 3] = side * (f.w * wf + b.w * wb) + s_lat * ws
			tgt[C_HIP] = (THROW_HIP.x * wf + THROW_HIP.y * ws + THROW_HIP.z * wb) * sk.y
			tgt[C_ROLL] = -THROW_ROLL * d2.x * sk.y
			tgt[C_TORSO] = (THROW_TORSO.x * wf + THROW_TORSO.y * ws + THROW_TORSO.z * wb) * sk.y
			tgt[C_TROLL] = -THROW_TROLL * d2.x * sk.y
		tgt[C_LW] = sk.x
	else:
		m._dp_burn = false
		tgt[C_LW] = 0.0
		tgt[C_HIP] = 0.0
		tgt[C_ROLL] = 0.0
		tgt[C_TORSO] = 0.0
		tgt[C_TROLL] = 0.0
	# --- the skim ---
	var skk := smoothstep(0.0, 1.0, m._skim)
	var g := 9.8
	var af := m._lacc.z / g
	var spd := Vector2(m._vloc.x, m._vloc.z).length()
	var turn := clampf(m._yaw_rate, -2.0, 2.0) * clampf(spd / SKIM_V, 0.0, 1.5)
	var lean := SKIM_LEAN.x + (SKIM_LEAN.y * af if af > 0.0 else SKIM_LEAN.z * af)
	tgt[C_SKL] = clampf(lean, SKIM_BACK, SKIM_LEAN.w) * sk.z
	tgt[C_SKR] = clampf(SKIM_BANK * turn, -SKIM_BANK_MAX, SKIM_BANK_MAX) * skk * sk.z
	for i in 2:
		tgt[C_TRAIL + i] = clampf(-SKIM_TRAIL * af, -SKIM_TRAIL_MAX, SKIM_TRAIL_MAX * 0.6) * skk * sk.z
		tgt[C_SLAT + i] = SKIM_SWING * turn * skk * sk.z
		tgt[C_ARM + i] = deg_to_rad(SKIM_ARM) * clampf(af, -1.0, 1.0) * skk * sk.z * (1.0 if i == 0 else 0.8)
	# --- the springs (substepped: the kick's is stiff) ---
	var n := ceili(dt / 0.008)
	var h := dt / n
	# Channels are independent. Keep each spring local across its substeps.
	# Only an exact equilibrium is free: even the last bit of recoil still runs.
	for c in N:
		var x := m._dp[c]
		var target := tgt[c]
		if x.y == 0.0 and x.x == target:
			continue
		var stiff := spr.x
		var damping := spr.y
		if c >= C_SKL:
			stiff = 3.0 + 0.5 * float(c % 2) if c >= C_TRAIL and c < C_ARM else 4.0
			damping = 0.35
		for _j in n:
			x = MechModel._spring(x, target, stiff, damping, h)
		m._dp[c] = x
	m._dp[C_LW].x = clampf(m._dp[C_LW].x, -0.2, 1.15)


static func _cls(d: Vector2) -> String:
	if absf(d.x) > absf(d.y):
		return "s"
	return "f" if d.y > 0.0 else "b"


## The skim's lean (degrees forward), in place of the fixed SKIM_LEAN.
static func skim_lean(m: MechModel) -> float:
	return m._dp[C_SKL].x


## A leg's angles [thigh (from the hips), knee, foot, lat] with the dash's throw and the skim's trail laid on.
static func leg(m: MechModel, i: int, hip_deg: float, a: Vector4, skk: float) -> Vector4:
	var w := m._dp[C_LW].x
	if absf(w) > 0.001:
		var o := C_LEG + 4 * i
		a.x = lerpf(a.x, m._dp[o].x - hip_deg, w)
		a.y = lerpf(a.y, clampf(m._dp[o + 1].x, KNEE_MAX_BEND, -2.0), w)
		a.z = lerpf(a.z, m._dp[o + 2].x, w)
		a.w = lerpf(a.w, m._dp[o + 3].x, w)
	if skk > 0.001:
		a.x += m._dp[C_TRAIL + i].x
		a.y -= 0.5 * absf(m._dp[C_TRAIL + i].x)  # (a knee gives with the trail)
		a.z += 0.4 * m._dp[C_TRAIL + i].x
		a.w += m._dp[C_SLAT + i].x
	return a
