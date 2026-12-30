extends RefCounted
## (no class_name: preload("res://scripts/spin_view.gd") where it's used, so no editor scan is needed for the class list)
## SWORD SPIN VIEW (SETTINGS > AESTHETICS; a player 2026-12-27: "First person view doesnt spin with the TSF if doing Q+E spin melee while in
## jump mode"; the Developer 2026-12-29: "have as aesthetics option, some people want it some will get sick"). STEADY, the default: the 360
## slash turns the TSF only and the cockpit keeps looking down the aim, as before. SPINS WITH TSF: the cockpit goes round with it.
## The slash's turn is the model's (SwordMoves.ground_yaw), so it's read back from there; the other ground cuts' turn of the hips is
## never taken. The guns, the aim and the hull are the same either way. Never in VR (Cockpit: a view turning about a still head).

static var _on := -1  # the setting, read once
static var _yaw := 0.0  # rad, + left: the view's turn now


static func on() -> bool:
	if _on < 0:
		_on = 1 if bool(Game.get_setting("display", "spin_view", false)) else 0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--spin-view="):  # (tests: on | off for a run, not saved)
				_on = 1 if a.get_slice("=", 1) == "on" else 0
	return _on == 1


static func set_on(v: bool) -> void:
	_on = 1 if v else 0
	Game.save_setting("display", "spin_view", v)


## Each frame of the cockpit's: the view's turn (identity: none).
static func turn(m: MechModel, dt: float) -> Transform3D:
	var spinning := on() and ((m.sword_act == "ground" and SwordGround.is_spin(m.sword_var)) \
		or (m.sword2_held and m.sword2_act == "ground" and SwordGround.is_spin(m.sword2_var)))
	if spinning:
		_yaw = float(m.get_meta("gs_yaw", 0.0))
	elif _yaw != 0.0:
		_yaw = wrapf(_yaw, -PI, PI) * exp(-10.0 * dt)  # (done a whole turn round: nothing left; cut short, eased back onto the aim)
		if absf(_yaw) < 0.001:
			_yaw = 0.0
	return Transform3D(Basis(Vector3.UP, _yaw), Vector3.ZERO) if _yaw != 0.0 else Transform3D.IDENTITY
