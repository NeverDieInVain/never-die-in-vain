extends RefCounted
## (no class_name: preload("res://scripts/chase_roll.gd") where it's used, so no editor scan is needed for the class list)
## CHASE CAMERA ROLL (SETTINGS > HUD & CAMERA; a player's suggestion 2026-12-21, "add toggle to lock orientation of third person camera
## to TSF in third person": "during NOE flight, when the TSF is upside down, the third person camera stays in the same orientation,
## making it feel unintuitive flying upside down"). HORIZON, the default: the chase views keep the horizon level, as before. FOLLOW TSF:
## they roll with the machine, so upside down in NOE it stays the right way up on screen and the world turns over instead.
##
## Only main.gd's chase views (F3 / F4: rear, side, front, high). The cockpit, the spectator's and the replay's cameras, the trailer and
## test cameras are their own. How: main.gd frames the machine as ever, in PilotMech.cam_basis, which with FOLLOW TSF has the roll taken
## out (level); then SpeedFx.chase_extra (the chase view's extras, after the framing and THE LATCH's swing) turns the rig (the camera's
## place, aim and up) about the machine's roll axis through its middle by `roll` (turn), eased toward the machine's drawn roll (TAU_S, at
## most MAX_RATE). THE BARREL ROLL's turn is already out of cam_basis (the camera holds still through it). Knocked down, pinned, getting
## up, latched on a wall, out of the machine or dead: level. Thrown tumbling: held where it was. Turned over past 90 degrees, the
## mouse's turn and the aim's lead into it go the way the screen shows them (PilotMech.set_view_roll), and the zoom's inset and the
## LORE HUD's pitch ladder turn with the picture. No allocations: a few vector sums a frame.

const TAU_S := 0.12  # s: the roll's ease toward the machine's (a short lag: a landing's jolt or a hit's twitch is smoothed out)
const MAX_RATE := 4.0  # rad/s at most (the pilot's own roll tops out ~2.8): a big change (a knockdown) swings round, never spins
const FLOOR := 2.0  # m: turned over, the camera kept no lower than this under the machine's middle (HORIZON's own clamp's height)

static var roll := 0.0  # rad: the chase camera's roll now, about the machine's roll axis (+ left, as PilotMech.roll)
static var _axis := Vector3.BACK  # the machine's roll axis this frame (its back)
static var _lx := Vector3.RIGHT  # the level frame's right this frame (kept for a frame pointing straight up or down)
static var _frame := -10  # the process frame level() last ran in
static var _lvl := Basis()  # its level frame (asked again the same frame: the same, not stepped twice)
static var _dir := 0.0  # the last step's sign (about half a turn off, it goes on round the same way)
static var _on := -1  # the setting, read once: 1 FOLLOW TSF


static func on() -> bool:
	if _on < 0:
		_on = 1 if bool(Game.get_setting("display", "chase_roll", false)) else 0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--chase-roll="):  # (tests: follow | horizon for a run, not saved)
				_on = 1 if a.get_slice("=", 1) == "follow" else 0
	return _on == 1


static func set_on(v: bool) -> void:
	_on = 1 if v else 0
	Game.save_setting("display", "chase_roll", v)


## The chase camera's roll this frame (0: HORIZON, or no chase view live): for the HUD's ladder and the zoom's inset.
static func live() -> float:
	return roll if Engine.get_process_frames() - _frame <= 1 else 0.0


## The chase camera's frame `b` (PilotMech.cam_basis) with its roll taken out, its yaw and pitch kept; `roll` stepped toward the
## machine's own and handed to the mouse (PilotMech.set_view_roll).
static func level(p, b: Basis, dt: float) -> Basis:
	var f := Engine.get_process_frames()
	if f == _frame:
		return _lvl
	var ax := b.z
	var lx := Vector3.UP.cross(ax)
	if lx.length_squared() < 0.0025:  # (within ~3 deg of straight up or down: the last frame's level kept, no flip)
		lx = _lx - ax * _lx.dot(ax)
	lx = lx.normalized()
	var ly := ax.cross(lx)
	var want := atan2(b.x.dot(ly), b.x.dot(lx))  # (b is this frame turned about ax by its roll)
	if p.phase != "mech" or not p.alive or p.downed or p.pinned or p.rise_t > 0.0 or p.brace_normal() != Vector3.ZERO:
		want = 0.0
	elif p.tumble_t > 0.0:
		want = roll  # (thrown tumbling: held, not spun round with it)
	if f - _frame > 2:
		roll = want  # (the view just taken up: straight onto it, no swing)
		_dir = 0.0
	else:
		var d := wrapf(want - roll, -PI, PI)
		if absf(d) > PI - 0.15 and _dir != 0.0:
			d = absf(d) * _dir
		var s := clampf(d * (1.0 - exp(-dt / TAU_S)), -MAX_RATE * dt, MAX_RATE * dt)
		if absf(s) > 0.00001:
			_dir = signf(s)
		roll = wrapf(roll + s, -PI, PI)
	_frame = f
	_axis = ax
	_lx = lx
	_lvl = Basis(lx, ly, ax)
	p.set_view_roll(roll)
	return _lvl


## The chase camera, framed level (main.gd, in PilotMech.cam_basis), turned with the machine `p`: its place round the machine's middle
## (main.gd's framing point: rolled about the cockpit, PilotMech.pivot_w), its aim and its up.
static func turn(cam: Camera3D, p) -> void:
	if _frame != Engine.get_process_frames() or absf(roll) < 0.0001:
		return
	var rp: Vector3 = p.render_pos()
	if p.phase == "mech":
		rp = p.render_origin() + (p.render_basis() * Vector3(0, 8, 0) - Vector3(0, 8, 0)) * p.pivot_w
	var pivot := Game.to_render(rp) + Vector3(0, 8, 0)
	var rb := Basis(_axis, roll)
	var b := rb * cam.global_basis
	var at := pivot + rb * (cam.global_position - pivot)
	if at.y >= pivot.y - FLOOR:
		cam.global_transform = Transform3D(b, at)
		return
	# (turned over, a view from high above (F4) would go under the machine and into the ground: kept FLOOR m under its middle,
	# still looking at what it looked at)
	var tgt := pivot + rb * (cam.global_position - cam.global_basis.z * cam.global_position.distance_to(pivot) - pivot)
	at.y = pivot.y - FLOOR
	cam.global_transform = Transform3D(b, at)
	cam.look_at(tgt, b.y)
