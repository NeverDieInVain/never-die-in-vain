extends RefCounted
## Wartime Emergency Egress Vehicle. An exposed pilot, still in phase "foot".
## All travel is on PilotMech in world metres, all stunt rotation on the model.
const Model = preload("res://scripts/evac_scooter_model.gd")
const CRUISE := 23.0  # m/s: 83 km/h, a Tank-class runs at 80 (the Developer 2026-12-31: keep pace with them, outrun them on boost)
const BOOST := 38.0  # 137 km/h (the fastest Tank-class: 104; tools/weev_speed_test.gd)
const BATTERY_SECONDS := 600.0
const JUMP_COST := 0.2
const SOLDIER_GRAB_R := 1.8
const TANK_GRAB_R := 3.1
const GRAB_TIME := 0.08
# Tank torso plus the exposed pilot, in the Tank's local axes. Ignore the
# outstretched legs and the much larger latch volume used against a mech.
const HIT_RADII := Vector3(2.25, 2.65, 3.1)
const CONTACT_SCAN := 13.0
# A single parabola. At cruise the tyres clear both edges of a Tank.
const GRAVITY := 36.0
const POP := 21.5
const TIME_TO_PEAK := POP / GRAVITY
const MAX_SLIP := 0.82  # radians
const ACTIONS := ["", "roll_left", "roll_right", "fire_l", "fire_r", "descend"]
const NAMES := ["", "BACKFLIP", "FRONTFLIP", "LEFT 360", "RIGHT 360", "TAILWHIP"]
const DURATIONS := [0.0, 0.49, 0.49, 0.42, 0.42, 0.35]
const POINTS := [0, 500, 500, 360, 360, 250]
# STYLE METER: tricks and drifts fill it, it drains after a short hold. Its level is the score multiplier (x1..x4); a trick landed
# with BETA close doubles the points. The best score is kept for the session.
const STYLE_HOLD := 1.5  # s the meter holds after a gain
const STYLE_DRAIN := 0.2  # per s (from full: 5 s)
const STYLE_TRICK := 0.22
const STYLE_MAX_MULT := 4
const BETA_CLOSE := 60.0  # m (LastResort.nearest_beta, looked at 4 times a second)

static var best := 0  # this session
static var _shown := -1  # the HUD setting (hud/scooter_style), read once

var model := Model.new()
var speed := 0.0
var charge := 1.0
var battery_s := BATTERY_SECONDS
var score := 0
var style := 0.0  # 0..1
var _style_hold := 0.0
var slip := 0.0
var slide := 0.0  # signed drift intensity while touching down
var drift_m := 0.0
var looking_back := false
var _grab_id := -1
var _grab_t := 0.0
var _flying := {}
var _last_mark := Vector3.INF
var trick := 0
var progress := 0.0
var combo: Array[String] = []
var pot := 0
var result := ""
var result_t := 0.0
var _jump := false
var _next := 0
var _steer := 0.0
var _slope := 0.0
var _cutout := false
var _braking := false
var _motor := AudioStreamPlayer.new()
var _cam_yaw := 0.0
var _orbit := 0.0
var _orbit_t := 0.0
var _cam_height := 0.0


func mount(p, world: Node3D, look: Dictionary) -> void:
	p.aim_pitch = 0.0
	p.yaw_target = p.yaw
	_cam_yaw = p.yaw
	_cam_height = p.pos.y
	world.add_child(model)
	model.build(look)
	model.position = p.pos
	model.rotation.y = p.yaw
	model.pose(0.0, 0.0, 0.0, 0.0, false, false, 0, 0.0)
	_motor.stream = _whine()
	_motor.bus = "World"
	_motor.volume_db = -60.0
	model.add_child(_motor)
	_motor.play()
	_sound("latch", -3.0, 1.35)


func release(p, crashed := false) -> void:
	_motor.stop()
	if crashed:
		model.skid(p.vel)
	else:
		model.hide()
		model.queue_free()
	p.vel = Vector3.ZERO
	p.boosting = false
	p.aim_pitch = 0.0
	p.yaw_target = p.yaw
	p._foot_vy = 0.0


# Buffer a single follow-up so a second tap during a spin can chain a flip.
func press(event: InputEvent) -> void:
	if event.is_action_pressed("jump"):
		_jump = true
	for i in range(1, ACTIONS.size()):
		if event.is_action_pressed(ACTIONS[i]):
			_next = i
			return


## The meter and score on the HUD (SETTINGS > HUD & CAMERA); read from the file once.
static func style_shown() -> bool:
	if _shown < 0:
		_shown = 1 if bool(Game.get_setting("display", "scooter_style", true)) else 0
	return _shown == 1


static func set_style_shown(on: bool) -> void:
	_shown = 1 if on else 0
	Game.save_setting("display", "scooter_style", on)


## The score multiplier the meter gives now: 1..STYLE_MAX_MULT.
func mult() -> int:
	return clampi(1 + int(style * STYLE_MAX_MULT), 1, STYLE_MAX_MULT)


func _gain_style(v: float) -> void:
	style = minf(1.0, style + v)
	_style_hold = STYLE_HOLD


func _add_score(points: int) -> void:
	score += points
	if score > best:
		best = score


func notice(text: String) -> void:
	result = text
	result_t = 1.2


# A Tank's map position stays on the ground throughout its leap. Sweep the
# relative motion of the two centres, including the last step down to land.
func leap_hit(p, nearby: Array) -> Vector3:
	var flying := {}
	for c: Dictionary in nearby:
		if Swarm.bkind(c) != "tank" or Swarm.binert(c) or Swarm.blatched(c) or c.has("flung"):
			continue
		var lift := Swarm.blift(c)
		# Network puppets replicate lift rather than the host's leap flag.
		var air: bool = Swarm.bair(c) or (not Game.swarm.authority and lift > 0.05)
		if not air and not _flying.has(c.id):
			continue
		var offset: Vector3 = Swarm.bpos(c) + Vector3.UP * (lift + 2.0) - (p.pos + Vector3.UP)
		if air:
			flying[c.id] = offset
		var before: Vector3 = _flying.get(c.id, offset)
		var yaw := Swarm.byaw(c)
		var a := before.rotated(Vector3.UP, -yaw) / HIT_RADII
		var b := offset.rotated(Vector3.UP, -yaw) / HIT_RADII
		var sweep := b - a
		var t := clampf(-a.dot(sweep) / maxf(0.000001, sweep.length_squared()), 0.0, 1.0)
		if (a + sweep * t).length_squared() <= 1.0:
			# Carry the pilot with the strike, deflecting away from the body
			# on a grazing hit. A puppet's facing follows its leap.
			var velocity: Vector3 = c.get("lv", Vector3.FORWARD.rotated(Vector3.UP, yaw))
			var strike := velocity.slide(Vector3.UP).normalized()
			var away := -before.slide(Vector3.UP).normalized()
			var push := strike * 0.75 + away * 0.25
			return push.normalized() if push.length_squared() > 0.001 else p.flat_right()
	_flying = flying
	return Vector3.ZERO


# A glancing pass isn't a grab. Keep the same grounded attacker in reach
# continuously, and pass that exact BETA to the feeding animation.
func catcher(p, dt: float, nearby: Array) -> Dictionary:
	var contact: Dictionary = {}
	if p.grounded:
		for c: Dictionary in nearby:
			var kind := Swarm.bkind(c)
			if kind != "tank" and kind != "warrior":
				continue
			if Swarm.binert(c) or Swarm.blatched(c) or Swarm.bair(c) or Swarm.blift(c) > 0.0 or c.has("feed_hold"):
				continue
			var reach := SOLDIER_GRAB_R if kind == "warrior" else TANK_GRAB_R
			if p.pos.distance_squared_to(Swarm.bpos(c)) >= reach * reach:
				continue
			contact = c
			if c.id == _grab_id:
				break
	var id := int(contact.get("id", -1))
	if id == -1 or id != _grab_id:
		_grab_id = id
		_grab_t = 0.0
		return {}
	_grab_t += dt
	return contact if _grab_t >= GRAB_TIME else {}


func step(p, dt: float) -> void:
	result_t = maxf(0.0, result_t - dt)
	if style > 0.0:
		if _style_hold > 0.0:
			_style_hold -= dt
		else:
			style = maxf(0.0, style - STYLE_DRAIN * dt)
	var gas: float = p._axis("back", "fwd", "w")
	_steer = move_toward(_steer, p._axis("left", "right", "d"), 7.5 * dt)
	# Standby while parked. Tricks and drifting only replenish the boost reserve.
	var powered := battery_s > 0.0
	if not powered and gas * speed >= 0.0:
		gas = 0.0  # coast, with the opposite input still available to brake
	if _jump and p.grounded and powered:
		if charge >= JUMP_COST:
			charge -= JUMP_COST
			p.vel.y = POP
			p.grounded = false
			_sound("arm_servo", -9.0, 1.7)
		else:
			notice("JUMP NEEDS %d%% BOOST" % roundi(JUMP_COST * 100.0))
	_jump = false
	if charge > 0.24:
		_cutout = false
	var boost: bool = powered and charge > 0.0 and gas > 0.1 and p._held("boost", "boost") and not _cutout
	if powered and (boost or p.grounded):
		charge = clampf(charge + (-0.32 if boost else 0.075) * dt, 0.0, 1.0)
	if charge <= 0.0:
		_cutout = true
	p.boosting = boost
	# Hold the brake to stop for dismount. A fresh press from rest reverses.
	_braking = gas < 0.0 and (speed > 0.0 or _braking)
	var target := gas * (4.0 if gas < 0.0 else (BOOST if boost else CRUISE))
	if _braking or not powered:
		target = 0.0
	var power := 22.0 if boost else 12.0
	if gas == 0.0:
		power = 4.5
	elif gas * speed < 0.0:
		power = 28.0
	speed = move_toward(speed, target, power * dt * (1.0 if p.grounded else 0.22))
	if powered and (not p.grounded or speed != 0.0):
		battery_s = 0.0 if battery_s <= dt + 1e-8 else battery_s - dt
	var yaw_rate := lerpf(2.65, 1.36, absf(speed) / BOOST)
	# Pan from either view. Snap on press and release to skip the 180-degree sweep.
	var pan: float = wrapf(p.yaw_target - p.yaw, -PI, PI)
	_turn(p, dt, yaw_rate)
	var rear: bool = p._held("freelook", "freelook")
	if rear != looking_back:
		looking_back = rear
		_orbit = 0.0
		_orbit_t = 0.0
		p.aim_pitch = 0.0
		_cam_yaw = p.yaw + slip * 0.86
	elif absf(pan) > 0.0001:
		_orbit += pan
		_orbit_t = 0.85
	_orbit_t -= dt
	if not looking_back and _orbit_t <= 0.0:
		_orbit = lerp_angle(_orbit, 0.0, 1.0 - exp(-4.0 * dt))
	p.yaw_target = p.yaw
	p.accel = Vector3.ZERO
	var vertical: float = p.vel.y
	var start_vertical := vertical
	if not p.grounded:
		_air(dt)
		vertical -= GRAVITY * dt
	else:
		_next = 0
	var f: Vector3 = p.flat_forward()
	var travel := f.rotated(Vector3.UP, slip)
	var before_hit := speed
	var next: Vector3 = p.pos + travel * speed * dt
	next.y += (start_vertical + vertical) * 0.5 * dt
	if Game.props:
		var push: Vector3 = Game.props.collide(next, 0.53, 1.77)
		if push.y < 0.0:
			next.y += push.y
			vertical = minf(vertical, 0.0)
		if push.x != 0.0 or push.z != 0.0:
			var normal := Vector3(push.x, 0, push.z).normalized()
			next += Vector3(push.x, 0, push.z)
			speed *= 1.0 - maxf(0.0, -signf(speed) * travel.dot(normal))
	var floor_y := Terrain.ground(next)
	if not Terrain.in_bounds(next.x, next.z) or floor_y - next.y > 0.62:
		next.x = p.pos.x
		next.z = p.pos.z
		speed = 0.0
		floor_y = Terrain.ground(next)
	var snap := 0.42 if p.grounded else 0.0
	if next.y <= floor_y + snap and vertical <= 0.0:
		if not p.grounded:
			_land()
		next.y = floor_y
		p.grounded = true
		vertical = 0.0
		var front := Terrain.ground(next + f * 0.6)
		var back := Terrain.ground(next - f * 0.6)
		_slope = clampf(atan2(front - back, 1.2), -0.57, 0.57)
	else:
		p.grounded = false
	var distance := Vector2(next.x - p.pos.x, next.z - p.pos.z).length()
	p.pos = next
	p.ground_h = floor_y
	p.agl = maxf(0.0, next.y - floor_y)
	_drift(p, distance, before_hit - speed > 3.0)
	p.vel = travel * speed + Vector3.UP * vertical
	var rpm := absf(speed) / BOOST
	_motor.pitch_scale = 0.65 + 1.9 * rpm
	_motor.volume_db = lerpf(-55.0, -19.0 if boost else -24.0, smoothstep(0.0, 0.3, rpm)) if powered else -80.0


# The chassis turns faster than the contact patch can redirect momentum.
# slip is the signed angle between the nose and the path over the ground.
func _turn(p, dt: float, yaw_rate: float) -> void:
	var loose: bool = p.grounded and speed > 6.0 and p._held("stance", "drift")
	var turn := -_steer * yaw_rate * dt * (1.0 if p.grounded else 0.38)
	if loose:
		turn *= 1.25
		slip = clampf((slip - turn) * exp(-2.75 * dt), -MAX_SLIP, MAX_SLIP)
		# Scrub speed under lateral load. Turning back into the slide catches it early.
		speed = maxf(0.0, speed - absf(slip) * 5.5 * dt)
	else:
		slip = move_toward(slip, 0.0, dt * (2.6 if p.grounded else 1.45))
	p.yaw += turn


func _drift(p, distance: float, blocked: bool) -> void:
	if blocked or speed < 1.0:
		slip = 0.0
	slide = clampf(slip / MAX_SLIP, -1.0, 1.0) if p.grounded else 0.0
	if absf(slide) > 0.22 and speed > 4.0:
		drift_m += distance
		var tyre: Vector3 = p.pos - p.flat_forward() * Model.AXLE
		tyre.y = Terrain.ground(tyre)
		if _last_mark == Vector3.INF:
			_last_mark = tyre
		elif _last_mark.distance_squared_to(tyre) >= 0.36:
			SlideMarks.tyre(_last_mark, tyre, absf(slide))
			_last_mark = tyre
		return
	_last_mark = Vector3.INF
	if drift_m >= 2.0 and not blocked:
		var points := int(drift_m * 10.0) * mult()
		_add_score(points)
		_gain_style(minf(drift_m * 0.012, 0.3))
		charge = minf(1.0, charge + drift_m * 0.003)
		notice("DRIFT   %.1f m    +%d" % [drift_m, points])
	drift_m = 0.0


func _air(dt: float) -> void:
	if trick == 0 and _next != 0:
		trick = _next
		progress = 0.0
		_next = 0
		_sound("whoosh", -12.0, 1.3)
	if trick == 0:
		return
	progress += dt / float(DURATIONS[trick])
	if progress >= 1.0:
		_complete()


func _complete() -> void:
	combo.append(NAMES[trick])
	pot += int(POINTS[trick])
	_gain_style(STYLE_TRICK)
	trick = 0
	progress = 0.0


func _land() -> void:
	# Forgive the last few degrees. A late attempt costs the whole combo.
	if trick != 0 and progress >= 0.88:
		_complete()
	if trick != 0:
		result = "BAILED   /   " + String(NAMES[trick])
		style = 0.0
		speed *= 0.22
		_sound("ground_hit", -4.0, 1.35)
	elif pot > 0:
		var m := mult()
		var close: bool = Game.last_resort != null and Game.last_resort.nearest_beta < BETA_CLOSE
		var points := pot * combo.size() * m * (2 if close else 1)
		_add_score(points)
		charge = minf(1.0, charge + 0.16 * combo.size())
		result = "%s   x%d    +%d" % [" + ".join(combo), combo.size(), points]
		if m > 1:
			result += "   STYLE x%d" % m
		if close:
			result += "   BETA CLOSE x2"
		_sound("latch", -6.0, 1.7)
	if trick != 0 or pot > 0:
		result_t = 2.0
	_sound("footrun_asphalt", -3.0, 0.82)
	combo.clear()
	pot = 0
	trick = 0
	progress = 0.0
	_next = 0


# BoardingB uses positive timeline IDs. A negative ID in those same two
# fields means rider + stunt, with turn progress or the grounded slide in the time field.
func net_pose() -> Vector2:
	return Vector2(-1 - trick, progress if trick != 0 else slide)


func camera(p, dt: float, cam: Camera3D) -> void:
	var at: Vector3 = p.render_pos()
	model.position = at
	model.rotation.y = p.yaw
	model.pose(dt, speed, _steer, _slope, not p.grounded, p.boosting, trick, progress, slide)
	_cam_yaw = lerp_angle(_cam_yaw, p.yaw + _orbit + slip * 0.86, 1.0 - exp(-9.0 * dt))
	_cam_height = lerpf(_cam_height, at.y, 1.0 - exp(-12.0 * dt))
	# Keep the rider in frame on takeoff and bring the landing into view up high.
	_cam_height = clampf(_cam_height, at.y - 0.4, at.y + 0.55)
	var b := Basis(Vector3.UP, _cam_yaw + (PI if looking_back else 0.0))
	var centre := Vector3(at.x, _cam_height + 1.05, at.z)
	var pull := absf(speed) / BOOST
	var air := smoothstep(0.0, 3.5, p.agl)
	var high := smoothstep(1.0, 7.5, p.agl)
	var lift := 0.9 + high * 1.75 - clampf(p.aim_pitch, -0.8, 0.42) * 2.5
	var eye := centre + b * Vector3(0.97 + air * 0.78, lift, 2.67 + pull * 0.67 - air * 0.42 + high * 0.5)
	var focus := centre + b * Vector3(0.07, 0.1 - high * 0.35, -1.03)
	if looking_back:
		# Frame the rider to the left so pursuers directly behind stay visible.
		eye = centre + b * Vector3(1.45, lift + 0.25, 3.0 + pull * 0.45)
		focus = centre + b * Vector3(1.0, 0.1 - high * 0.35, -2.65)
	if Game.props:
		var hit: Array = Game.props.trace_building(centre, eye)
		if not hit.is_empty():
			eye = (hit[1] as Vector3).move_toward(centre, 0.18)
	eye.y = maxf(eye.y, Terrain.ground(eye) + 0.38)
	cam.global_position = Game.to_render(eye)
	cam.look_at(Game.to_render(focus), Vector3.UP)


static func _sound(id: String, db: float, pitch: float) -> void:
	if Game.sfx:
		Game.sfx.play(id, db, 0.05, 0.0, pitch)


# A quiet electric drive with an overtone. Whole cycles keep the loop seamless.
static func _whine() -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 22050
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_end = 2205
	var samples := PackedByteArray()
	samples.resize(wave.loop_end * 2)
	for i in wave.loop_end:
		var t := TAU * i / wave.loop_end
		samples.encode_s16(i * 2, int(12000 * (sin(11 * t) + 0.33 * sin(22 * t) + 0.12 * sin(66 * t))))
	wave.data = samples
	return wave
