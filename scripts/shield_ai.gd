class_name ShieldAI
extends RefCounted
## The Type-92 on an AI wingman's arm (the Developer 2026-10-20: STORM VANGUARD, data/loadouts.json): the player's
## ShieldBlock rules (docs/shield_type92.md) flown by the AI. Wingman._fit_guns makes one when the livery fits the
## shield; Wingman.update ticks it, Wingman.take_damage hands it each blow.
##
##   raised    something that bites or claws is coming at the front (a Grappler-class inside RAISE_BIG m, a
##             small one inside RAISE_SMALL m, within the block's front cone), read after the pilot's own
##             reaction time (sk react); held HOLD s after the last one. Up, the blow from the front is taken
##             at ShieldBlock.BLOCK_TAKE, the poise loads (POISE_HIT), past POISE_MAX it's knocked aside
##             (BREAK_TAKE, no block for BREAK_T s): the same numbers as the player's.
##   carried   not raised: nothing in melee (ShieldBlock.PASSIVE_MELEE), a ranged blow from the shield's side at
##             PASSIVE_TAKE.
## The machine keeps fighting with its other hand and its pylons while the shield's up (the model draws the
## block: MechModel.shield_block / shield_broken). --shieldlog: a SHIELDAI line per blow.

const RAISE_BIG := 42.0
const RAISE_SMALL := 16.0
const SCAN := 0.15  # s between looks
const HOLD := 1.2

var w  # Wingman
var poise := 0.0
var broken_t := 0.0
var up := false
var blocks := 0  # (tests: blows taken on the raised shield)
var _quiet := 0.0
var _scan_t := 0.0
var _seen_t := 0.0  # s a threat has been in front (raised once past the pilot's reaction)
var _hold_t := 0.0
# THE LASER TURN (the Developer's playtest 2026-11-27 19:23 #7, OMEN lasered with a Type-92 on his arm: "did it not block the
# laser strike for him? can that work for AI?"): it only takes a strike it faces (ShieldBlock.laser_faces), and a wingmate in
# jump mode turned whichever way his target was. With a Laser-class's charge on him (Wingman._expose_t, past the pilot's own
# reaction: sk react), the hull comes round onto the site (Wingman._turn_hull, the pivot burn if it's far round): the
# raised shield toward the beam, as a player would. NAN: no such turn. Not in NOE (the flight path is the hull's there).
var laser_face := NAN
var laser_turns := 0  # (tests)
var fort_raise := -1  # (the Fort-class strike it last raised for: the log's, once a strike)
var show_t := 0.0  # s it's held up for show (PROLOGUE I's loadout talk: DrillMimic's "shield" step), whatever's about
static var _log := "--shieldlog" in OS.get_cmdline_user_args()


func _init(owner) -> void:
	w = owner


func tick(dt: float) -> void:
	var mo: MechModel = w.model
	if mo == null:
		return
	broken_t = maxf(broken_t - dt, 0.0)
	if mo.shield_fitted and not _had_shield:
		plates = ShieldBlock.plates_of(mo)  # (a fresh shield: a fresh set of plates, its kind's count)
	_had_shield = mo.shield_fitted
	_quiet += dt
	if _quiet > ShieldBlock.POISE_HOLD:
		poise = maxf(poise - ShieldBlock.POISE_DRAIN * dt, 0.0)
	var able: bool = w.alive and w.phase == "mech" and not w.downed and not w.pinned and mo.shield_fitted
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = SCAN
		var threat := able and _threat()
		_seen_t = _seen_t + SCAN if threat else 0.0
		if threat and _seen_t >= 0.25 * float(w.sk.get("react", 1.0)):
			_hold_t = HOLD
		# (THE LASER BLOCK: a Laser-class charging on it, the warning tone in its ears: up at once, and held while the
		# charge is on it; ShieldBlock.laser_faces / melt, laser_block below)
		if able and int(w.brace_id) >= 0:
			_hold_t = maxf(_hold_t, HOLD)  # (THE BRACE, Wingman._brace_try: up for the charge)
		if able and float(w._expose_t) > 0.0:
			_hold_t = maxf(_hold_t, HOLD)
		var lf := NAN
		if able and broken_t <= 0.0 and float(w._expose_t) >= 0.25 * float(w.sk.get("react", 1.0)) and Game.lasers != null:
			var g := int(w._ceil_res[4])
			if g >= 0 and g < Game.lasers.sites.size():
				var to: Vector3 = Game.lasers.eye_at(g) - (w.pos as Vector3)
				if Vector2(to.x, to.z).length() > 1.0:
					lf = atan2(-to.x, -to.z)
		# (THE STINGER BLOCK (the Developer's playtest 2026-11-28 #21: "do shields work for AI vs fort stabs"): the barb's taken by
		# the same rule as the player's (stinger_block: ShieldBlock.stinger_faces), but the AI only raised the Type-92 for BETA close
		# in front, never for a Fort-class's rear. Now a Fort-class's stinger reared over it (Wingman._fort_aiming, read after
		# FORT_SEE x sk react, as the dodge reads it) raises it and turns it onto the barb's poise, as a player would; the dodge's
		# run and dash go on as before. Not over a laser's turn: that one's charging now)
		if able and broken_t <= 0.0 and is_nan(lf) and not FortClass.all.is_empty():
			var fc: FortClass = Wingman._fort_aiming(w)
			if fc != null and fc.state == "aim" and fc.st >= Wingman.FORT_SEE * float(w.sk.get("react", 1.0)):
				_hold_t = maxf(_hold_t, HOLD)
				var tf: Vector3 = fc.poise - (w.pos as Vector3)
				if Vector2(tf.x, tf.z).length() > 1.0:
					lf = atan2(-tf.x, -tf.z)
				if _log and fort_raise != fc.strikes:
					LogBatch.out("SHIELDAI %s raises the Type-92 onto a Fort-class stinger (%.2f s into its aim)" % [w.callsign, fc.st])
				fort_raise = fc.strikes
		if able and is_nan(lf) and not Reaver.all.is_empty():  # (THE REAVER coming for it: the shield onto it)
			var rb := Reaver.incoming(w)
			if not rb.is_empty():
				var tr: Vector3 = rb[3].pos - (w.pos as Vector3)
				lf = atan2(-tr.x, -tr.z)
		if not is_nan(lf) and is_nan(laser_face):
			laser_turns += 1
			if _log:
				LogBatch.out("SHIELDAI %s turns the Type-92 onto the Laser-class (%.0f deg round)" % [w.callsign, rad_to_deg(absf(angle_difference(float(w.yaw), lf)))])
		laser_face = lf
		if able and broken_t <= 0.0 and _bash_cd <= 0.0 and _bash_wanted():
			_bash()
	_hold_t -= dt
	_bash_cd = maxf(_bash_cd - dt, 0.0)
	_bash_t = maxf(_bash_t - dt, 0.0)
	if show_t > 0.0:
		show_t -= dt
		_hold_t = maxf(_hold_t, 0.05)
	var was := up
	up = able and _hold_t > 0.0 and broken_t <= 0.0
	if _log and up != was:
		LogBatch.out("SHIELDAI %s %s" % [w.callsign, "RAISED" if up else "lowered"])
	mo.shield_block = up or (_bash_t > 0.0 and able and not ShieldBlock.edged(mo))
	mo.shield_punch = _bash_t > 0.0 and able and ShieldBlock.edged(mo)  # (the Jian's bash: its punch, blade first)
	mo.shield_broken = broken_t > 0.0 and able


## THE BASH (ShieldBlock.bash's rule, flown by the AI): a clinger on its shield's side of the hull, or BASH_CROWD small
## BETA in the bash's reach in front of it: the shield punched out (after its reaction, the scan's), BASH_CD apart.
const BASH_CROWD := 3
var bashes := 0
var _bash_cd := 0.0
var _bash_t := 0.0


func _bash_wanted() -> bool:
	var sw: Swarm = Game.swarm
	if sw == null or not sw.authority:
		return false
	if ShieldBlock.bash_clinger_k(sw, int(w.slot), w.model.shield_side) >= 0:
		return true
	var fwd := -Basis(Vector3.UP, float(w.yaw)).z
	var n := 0
	# (THE JIAN STRIKES BACK ON ITS OWN, as the player's: its block raised, anything small or a Grappler-class in the bash's
	# reach in front is struck at once, not waited on till a crowd)
	var jian := up and ShieldBlock.edged(w.model)
	for c in SwordCqb._about(w.pos, ShieldBlock.BASH_R):
		if not Swarm.balive(c) or Swarm.blatched(c) or not (String(Swarm.bkind(c)) in ShieldBlock.BASH_KINDS or (jian and String(Swarm.bkind(c)) == "grappler")):
			continue
		var to: Vector3 = Swarm.bpos(c) - (w.pos as Vector3)
		to.y = 0.0
		if to.length() > 0.5 and to.normalized().dot(fwd) >= ShieldBlock.BASH_COS:
			n += 1
	return n >= (1 if jian else BASH_CROWD)


func _bash() -> void:
	_bash_cd = ShieldBlock.BASH_CD * randf_range(1.0, 1.6)
	_bash_t = ShieldBlock.BASH_POSE
	bashes += 1
	var b := Basis(Vector3.UP, float(w.yaw))
	var side: Vector3 = b.x * (1.0 if w.model.shield_side == 1 else -1.0)
	ShieldBlock.bash_hits(int(w.slot), w.pos, -b.z, side, w.model.shield_side, ShieldBlock.edged(w.model))


## Something that bites or claws, close, in the block's front cone.
func _threat() -> bool:
	if not Reaver.all.is_empty() and not Reaver.incoming(w).is_empty():
		return true
	var sw: Swarm = Game.swarm
	if sw == null:
		return false
	var fwd := -Basis(Vector3.UP, float(w.yaw)).z
	for c in SwordCqb._about(w.pos, RAISE_BIG):
		if not Swarm.balive(c):
			continue
		var big := String(Swarm.bkind(c)) == "grappler" or String(Swarm.bkind(c)) == "destroyer"
		var to: Vector3 = Swarm.bpos(c) - (w.pos as Vector3)
		to.y = 0.0
		var d := to.length()
		if d > (RAISE_BIG if big else RAISE_SMALL) or d < 0.1:
			continue
		if (to / d).dot(fwd) >= ShieldBlock.FRONT_COS:
			return true
	return false


## The blow's way, flat, in the machine's frame (x right, y forward, unit); ZERO unknown.
func _from(kind: String) -> Vector2:
	var sw: Swarm = Game.swarm
	if sw == null:
		return Vector2.ZERO
	var best := {}
	var bd := ShieldBlock.FROM_R
	for c in SwordCqb._about(w.pos, ShieldBlock.FROM_R):
		if kind.begins_with("grappler") and String(Swarm.bkind(c)) != "grappler":
			continue
		var d := Swarm.bpos(c).distance_to(w.pos)
		if d < bd:
			bd = d
			best = c
	if best.is_empty():
		return Vector2.ZERO
	var b := Basis(Vector3.UP, float(w.yaw))
	var to: Vector3 = Swarm.bpos(best) - (w.pos as Vector3)
	var v := Vector2(to.dot(b.x), to.dot(-b.z))
	return v.normalized() if v.length() > 0.01 else Vector2.ZERO


## A laser strike from `from` on its raised shield, facing it: taken (true) and melted, or not (false).
func laser_block(from: Vector3, heavy := false) -> bool:
	var mo: MechModel = w.model
	if heavy or mo == null or not mo.shield_fitted or not up or broken_t > 0.0:
		return false
	if not ShieldBlock.laser_faces(w.pos, float(w.yaw), from):
		return false
	up = false
	ShieldBlock.melt(mo, (w.pos as Vector3) + Vector3(0, 7, 0))
	w._expose_t = 0.0
	blocks += 1
	LogBatch.out("SHIELD LASER BLOCK: %s's Type-92 took a laser strike and melted" % w.callsign)
	return true


## A Fort-class stinger travelling `way` that would run it through: taken on the shield (true, torn away: `ripped`),
## or not (false). ShieldBlock.stinger_faces / rip.
var ripped: ShieldHusk = null


func stinger_block(way: Vector3) -> bool:
	ripped = null
	var mo: MechModel = w.model
	if mo == null or not mo.shield_fitted or not w.alive or w.phase != "mech":
		return false
	if not ShieldBlock.stinger_faces(float(w.yaw), mo.shield_side, up and broken_t <= 0.0, way):
		return false
	up = false
	ripped = ShieldBlock.rip(mo)
	w._expose_t = 0.0
	blocks += 1
	LogBatch.out("SHIELD STINGER BLOCK: %s's Type-92 took a Fort-class stinger and was torn away" % w.callsign)
	return true


## THE RAM (ShieldBlock's): its raised shield flown into a Destroyer-class at RAM_SPEED or more: flung off it and flat a moment.
func _ram(dir: Vector3, d: Dictionary, sp: float) -> void:
	var way := ShieldBlock.ram_way(dir, w.pos, Swarm.bpos(d), float(w.yaw))
	var fling := ShieldBlock.ram_v(ShieldBlock.RAM_FLING, sp)
	w.vel = way * fling + Vector3.UP * ShieldBlock.ram_v(ShieldBlock.RAM_UP, sp)
	w.stun(ShieldBlock.ram_v(ShieldBlock.RAM_STUN_AI, sp), "ram", way * fling)
	LogBatch.out("SHIELDAI %s RAM: flew its raised shield into a Destroyer-class at %.0f km/h: flung, flat %.1f s" % [w.callsign, sp * 3.6, float(w.stun_t)])


## THE SHOVE (ShieldBlock.destroyer_shove's rule): a Destroyer-class blow taken on its shield throws it aside.
func destroyer_shove(kind: String) -> bool:
	var mo: MechModel = w.model
	if mo == null or not mo.shield_fitted or broken_t > 0.0 or w.downed or w.phase != "mech" or float(w._dimp_t) > 0.0:
		return false
	var air: bool = float(w.agl) >= 2.0
	var plated := not ShieldBlock.edged(mo) and plates > 0
	var ram_dir := ShieldBlock.shove_dir(w.pos, float(w.yaw), mo.shield_side, true) if up and (plated or not air) else Vector3.ZERO
	var bd: Dictionary = ShieldBlock.brace_stop(w.pos, float(w.yaw), plated or not air) if up and (plated or not air) else {}
	var ram := 0.0 if bd.is_empty() else ShieldBlock.ram_speed(w.vel, w.pos, Swarm.bpos(bd))
	if not bd.is_empty() and plated:
		# (THE PLATES ON A CHARGE: one plate (ShieldBlock.PLATE_D_COST) kills it; the block holds)
		var used := ShieldBlock.plate_brace(int(w.slot), w.pos, float(w.yaw), bd, plates, mo)
		plates -= used
		w._dimp_t = DestroyerImpact.DEDUPE_MS / 1000.0
		var back0 := Basis(Vector3.UP, float(w.yaw)).z
		if air:
			w.vel = ShieldBlock.glance_vel(w.vel, w.pos, Swarm.bpos(bd), mo.shield_side, float(w.yaw))
		else:
			var away: Vector3 = (w.pos as Vector3) - Swarm.bpos(bd)
			away.y = 0.0
			var sd: Vector3 = away.normalized() if away.length() > 0.5 else back0
			w.vel = Vector3(sd.x * ShieldBlock.PLATE_SLIDE_V, float(w.vel.y), sd.z * ShieldBlock.PLATE_SLIDE_V)  # (THE SLIDE: its own skid brings it to a stop)
		poise = 0.0
		LogBatch.out("SHIELDAI %s BRACE: its plates (%d used, %d left) met a Destroyer-class %s" % [w.callsign, used, plates, kind])
		if ram >= ShieldBlock.RAM_SPEED:
			_ram(ram_dir, bd, ram)
		return true
	if not bd.is_empty():
		# (THE BRACE: raised, on its feet, the Destroyer-class in front: stopped dead, the machine slid back)
		w._dimp_t = DestroyerImpact.DEDUPE_MS / 1000.0
		var back := Basis(Vector3.UP, float(w.yaw)).z
		w.vel = Vector3(back.x * ShieldBlock.BRACE_SLIDE, float(w.vel.y), back.z * ShieldBlock.BRACE_SLIDE)
		var sarm := "r_arm" if mo.shield_side == 1 else "l_arm"
		if w.parts.has(sarm):
			w.parts[sarm] = maxf(float(w.parts[sarm]) - ShieldBlock.BRACE_ARM, 1.0)
		broken_t = ShieldBlock.BREAK_T
		poise = 0.0
		up = false
		LogBatch.out("SHIELDAI %s BRACE: its raised Type-92 stopped a Destroyer-class %s dead" % [w.callsign, kind])
		if ram >= ShieldBlock.RAM_SPEED:
			_ram(ram_dir, bd, ram)
		return true
	var dir := ShieldBlock.shove_dir(w.pos, float(w.yaw), mo.shield_side, up)
	if dir == Vector3.ZERO:
		return false
	w._dimp_t = DestroyerImpact.DEDUPE_MS / 1000.0
	if air:
		w.vel = ShieldBlock.glance_vel(w.vel, w.pos, (w.pos as Vector3) - dir * 10.0, mo.shield_side, float(w.yaw))  # (THE GLANCE: in the air it skids off)
	else:
		w.vel = Vector3(dir.x * ShieldBlock.SHOVE_V, maxf(float(w.vel.y), 2.0), dir.z * ShieldBlock.SHOVE_V)
	var arm := "r_arm" if mo.shield_side == 1 else "l_arm"
	for pt in ShieldBlock.SHOVE_PARTS:
		if w.parts.has(pt):
			w.parts[pt] = maxf(float(w.parts[pt]) - (ShieldBlock.SHOVE_ARM if pt == arm else ShieldBlock.SHOVE_DMG), 1.0)
	poise = 0.0
	var kept := ShieldBlock.shove_plate(int(w.slot), mo, w.pos, plates, String(w.callsign))
	if kept:
		plates -= 1  # (THE PLATE ON A SHOVE: one plate, the shield not knocked aside: it can raise it for the next of the line)
	else:
		broken_t = ShieldBlock.BREAK_T
		up = false
	if _log:
		LogBatch.out("SHIELDAI %s SHOVE: took a Destroyer-class %s on the shield, thrown aside %.0f deg off its path; %s" % [w.callsign, kind, ShieldBlock.shove_off_deg(dir),
			("one plate spent (%d left), the shield holds" % plates) if kept else ("no plate, the shield knocked aside %.1f s" % broken_t)])
	return true


## The hit through the shield: what gets through.
func defend(kind: String, amount: float) -> float:
	var got := _defend(kind, amount)
	if _log and got != amount:
		LogBatch.out("SHIELDAI %s %s up=%s %.1f -> %.1f poise %.0f broken %.1f" % [w.callsign, kind, up, amount, got, poise, broken_t])
	return got


func _defend(kind: String, amount: float) -> float:
	if amount <= 0.0 or broken_t > 0.0 or w.model == null or not w.model.shield_fitted:
		return amount
	var from := _from(kind)
	if Reaver.striking != null:  # (THE REAVER's blade: from where it is)
		var rt: Vector3 = (Basis(Vector3.UP, float(w.yaw)).inverse() * (Reaver.striking.pos - (w.pos as Vector3)))
		from = Vector2(rt.x, -rt.z).normalized()
	if not up:
		if kind in ShieldBlock.MELEE_KINDS and not ShieldBlock.PASSIVE_MELEE:
			return amount
		var side := -1.0 if int(w.shield_arm) == 0 else 1.0
		if from == Vector2.ZERO or from.x * side < ShieldBlock.LEFT_SIN:
			return amount
		_poise_hit(kind)
		if poise > ShieldBlock.POISE_MAX and not _plate(kind):
			return _knocked(amount)
		_clang(-6.0)
		return amount * ShieldBlock.PASSIVE_TAKE
	if from != Vector2.ZERO and from.y < ShieldBlock.FRONT_COS:
		return amount  # (round the side or from behind: the block faces the front)
	_poise_hit(kind)
	if poise > ShieldBlock.POISE_MAX and not _plate(kind):
		return _knocked(amount)
	blocks += 1
	_clang(-4.0)
	if Reaver.striking != null:
		return 0.0
	return amount * ShieldBlock.BLOCK_TAKE


## THE REACTIVE PLATES (ShieldBlock.plate_fire's rule): the block about to break, a plate fires instead.
var plates := ShieldBlock.PLATES
var _had_shield := false


func _plate(kind: String) -> bool:
	if ShieldBlock.edged(w.model) or plates <= 0:
		return false
	plates -= 1
	poise = 0.0
	_quiet = 0.0
	ShieldBlock.plate_fire(int(w.slot), w.pos, float(w.yaw), kind, w.model)
	if _log:
		LogBatch.out("SHIELDAI %s PLATE fired (%d left)" % [w.callsign, plates])
	return true


func _poise_hit(kind: String) -> void:
	var ph := float(ShieldBlock.POISE_HIT.get(kind, ShieldBlock.POISE_OTHER))
	if ph >= ShieldBlock.POISE_SMALL:
		_quiet = 0.0
	poise += ph


func _knocked(amount: float) -> float:
	poise = 0.0
	broken_t = ShieldBlock.BREAK_T
	_hold_t = 0.0
	_clang(0.0)
	return amount * ShieldBlock.BREAK_TAKE


func _clang(db: float) -> void:
	if Game.sfx != null and Game.player != null:
		Game.sfx.play("sword_clang", db, 0.06, (w.pos as Vector3).distance_to(Game.player.pos))
