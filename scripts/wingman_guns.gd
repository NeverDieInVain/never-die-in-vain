extends "res://scripts/wingman_tactics.gd"
## Part of wingman.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 5 of 6: shooting support: selector, MG pylon, reloads, shot logs
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is wingman.gd, which extends the top layer.



func _selector(i: int, dist: float) -> void:
	var auto := dist < SEL_BURST
	var semi := dist >= SEL_SEMI
	if rgun.has("modes"):  # (a mod's gun: the nearest its own selector has)
		var ms: Array = rgun["modes"]
		if auto and not "AUTO" in ms:
			auto = false
			semi = not "BURST" in ms
		elif semi and not "SEMI" in ms:
			semi = false
			auto = not "BURST" in ms
		elif not auto and not semi and not "BURST" in ms:
			semi = "SEMI" in ms
			auto = not semi
	if auto:
		_burst[i] = 0
		return
	if semi:
		_burst[i] = 0
		_cool[i] = maxf(float(_cool[i]), 1.0 / Weapons.SEMI_RATE * randf_range(1.0, 1.3 + 0.2 * float(sk["react"])))
		return
	_burst[i] = int(_burst[i]) + 1
	if int(_burst[i]) >= Weapons.BURST_N:
		_burst[i] = 0
		_cool[i] = float(_cool[i]) + Weapons.BURST_GAP * randf_range(1.0, 1.4 + 0.3 * float(sk["react"]))


## PYLON MAGAZINES (the Developer 2026-12-16: "make the AI pilots' pylon guns reload too"): as the player's (Weapons.pylon_reloading), on
## the same machines (the Jian gun arms; the old ones' drum feeds straight through). ammo["cannon"][i] stays every round the pylon
## has, so resupply, ammo_frac and dry() count as they did; the loaded magazine is what's over a whole number of PYLON_MAG. The
## last round of one with more behind it: both arms stow (wingman.gd: model.pintles_out) for Weapons.PYLON_RELOAD_TIME, then come
## back out. The hands' guns go on meanwhile. The player's two run dry together; a pilot's end up a few rounds apart, so the other
## gun, down to PYLON_TOP_OFF or less with a magazine behind it, changes on the same stow (those rounds lost, as R's are).
const PYLON_TOP_OFF := 100
var _pylon_rl := [0.0, 0.0]  # seconds into a pylon gun's magazine change (0: not changing)


func pylon_reloading() -> bool:
	return float(_pylon_rl[0]) > 0.0 or float(_pylon_rl[1]) > 0.0


func _start_pylon_reload(i: int) -> void:
	for k in 2:
		var loaded := int(ammo["cannon"][k]) % Weapons.PYLON_MAG
		if k != i and (String(pgun[k]) != "t87" or int(ammo["cannon"][k]) < Weapons.PYLON_MAG or loaded == 0 or loaded > PYLON_TOP_OFF or float(parts["l_pintle" if k == 0 else "r_pintle"]) <= 0.0):
			continue
		ammo["cannon"][k] = int(ammo["cannon"][k]) - loaded
		_pylon_rl[k] = 0.0001
		LogBatch.out("PYLON RELOAD %s %s: stowing to change the magazine, dropped %d rounds, %d left" % [callsign, "L" if k == 0 else "R", loaded, int(ammo["cannon"][k])])


func _tick_pylon_reloads(dt: float) -> void:
	for i in 2:
		if float(_pylon_rl[i]) <= 0.0:
			continue
		_pylon_rl[i] = float(_pylon_rl[i]) + dt
		if float(_pylon_rl[i]) >= Weapons.PYLON_RELOAD_TIME or float(parts["l_pintle" if i == 0 else "r_pintle"]) <= 0.0:  # (its mount torn off: nothing to wait for)
			_pylon_rl[i] = 0.0
			LogBatch.out("PYLON RELOAD %s %s done" % [callsign, "L" if i == 0 else "R"])


## Pylon i's AC Type 87-P on the target, with the hands' guns (GUN SWEEPER, STORM VANGUARD's one): its own arc
## and barrel, its own cycle, its magazines (PYLON MAGAZINES above).
## A gun whose line or barrel didn't bear looks again this much later, not next tick: each look reads the muzzle's and the
## barrel's world transforms (the pose caught up first), and a wingman tracking onto a target looked every tick with both
## hands and both pylons (perf 2026-11-22, THE SEAWALL's hold: the pylons alone 0.27 ms a frame). Two ticks: not seen.
const AIM_RETRY := 0.034


func _fire_mg_pylon(i: int, tp: Vector3, dist: float, dir: Vector3, want: Vector3, swarm: Swarm, eye: Vector3) -> void:
	if dist > RIFLE_R - MUZZLE_OFF or model.pintles_deployed() < 0.9 or pylon_reloading():
		return
	var pst := PilotMech.pintle_state_of(parts, i)
	if pst == 2:
		return
	var gun: Dictionary = Weapons.T87_PINTLE
	var from := eye + Basis(Vector3.UP, yaw) * Vector3(-4.0 if i == 0 else 4.0, 1.0, -2.0)
	if model.is_inside_tree():
		from = model.pintle_muzzle(i) + Game.origin
	var line := (tp - from).normalized()
	if not Weapons.arc_ok(hull_basis().inverse() * line, true, noe, yaw_limit()):
		_pcool[i] = maxf(float(_pcool[i]), AIM_RETRY)
		return
	var spread := float(gun["spread"]) + float(sk["spread"]) + (Weapons.JAM_SPREAD if pst == 1 else 0.0)
	var d := (line + (dir - want) + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
	if model.is_inside_tree() and model.posed() and model.pintle_bore(i).angle_to(d) > BARREL_CONE:
		_pcool[i] = maxf(float(_pcool[i]), AIM_RETRY)
		return
	if not Weapons.wall_clear(from, tp):
		_pcool[i] = maxf(float(_pcool[i]), AIM_RETRY)
		return  # (THE SEAWALL's edge in front of this muzzle: the hands' guns may have the line, held further out)
	model.fire_pintle(i)
	ammo["cannon"][i] -= 1
	if int(ammo["cannon"][i]) > 0 and int(ammo["cannon"][i]) % Weapons.PYLON_MAG == 0 and MechV3.jian(model):
		_start_pylon_reload(i)
	_post_shots += 1
	shots += 1
	_pcool[i] += 1.0 / float(gun["rate"]) * randf_range(0.95, 1.1)
	if dist >= SEL_BURST:
		_pcool[i] = float(_pcool[i]) + (Weapons.BURST_GAP / float(Weapons.BURST_N) if dist < SEL_SEMI else 1.0 / Weapons.SEMI_RATE)  # (the selector's discipline, as the hands')
	if _fire_log:
		_log_shot("rifle", from, tp, swarm, eye)
	Game.weapons.ai_fire(from, d, gun, slot, [], vel)


func _log_shot(key: String, from: Vector3, tp: Vector3, swarm: Swarm, eye: Vector3) -> void:
	var d := from.distance_to(tp)
	var los := los_exact(from, tp)
	var st := target_state(_target, swarm)
	fire_stats["shots"] += 1
	if d > (CANNON_R if key == "cannon" else RIFLE_R):
		fire_stats["far"] += 1
	if not los:
		fire_stats["nolos"] += 1
	if st != "ok":
		fire_stats["hidden"] += 1
	LogBatch.out("WINGFIRE t=%.1f %s %s %s d=%.0f los=%s state=%s ai=%s h=%.1f" % [_t, callsign, key, Swarm.bkind(_target), d, "Y" if los else "N", st, "Y" if _sight(eye, tp) else "N", from.y - eye.y])


func _arc_mode() -> String:
	return ("haf" if haf else "noe") if noe else ("ground" if agl < 1.0 else "jump")


func _log_arc(key: String, i: int, from: Vector3, tp: Vector3, d: Vector3) -> void:
	var l := hull_basis().inverse() * (tp - from).normalized()
	var pin := key == "cannon"
	var arc := Weapons.arc_ok(l, pin, noe, yaw_limit())
	var reach := Weapons.arc_ok(l, pin, noe, deg_to_rad(60.0))
	var berr := -1.0
	if model.is_inside_tree() and model.posed():
		berr = rad_to_deg((model.pintle_bore(i) if pin else model.rifle_bore(i)).angle_to(d))
		arc_stats["posed"] += 1
		if berr > ARC_BARREL_LOG:
			arc_stats["barrel"] += 1
	arc_stats["shots"] += 1
	if not arc:
		arc_stats["out"] += 1
	if not reach:
		arc_stats["unreach"] += 1
	LogBatch.out("FIREARC t=%.1f %s %s %s mode=%s yaw=%+.0f pitch=%+.0f d=%.0f arc=%s reach=%s barrel=%.0f spin=%s" % [_t, callsign, key, Swarm.bkind(_target),
		_arc_mode(), rad_to_deg(atan2(-l.x, -l.z)), rad_to_deg(asin(clampf(l.y, -1.0, 1.0))), from.distance_to(tp),
		"Y" if arc else "N", "Y" if reach else "N", berr, "Y" if _spin_t >= 0.0 else "N"])


static func arc_sum() -> void:
	LogBatch.out("FIREARC SUM shots=%d out=%d unreach=%d barrel=%d/%d | scripted=%d s_out=%d" % [arc_stats["shots"], arc_stats["out"],
		arc_stats["unreach"], arc_stats["barrel"], arc_stats["posed"], arc_stats["scripted"], arc_stats["s_out"]])


static func log_sum() -> void:
	var k := 0.0
	for w in Game.wing:
		k += float(Game.stats.get(int(w.slot), {}).get("kills", 0.0))
	LogBatch.out("WINGFIRE SUM shots=%d far=%d nolos=%d hidden=%d | scripted=%d s_far=%d s_nolos=%d | wing_kills=%d" % [fire_stats["shots"], fire_stats["far"],
		fire_stats["nolos"], fire_stats["hidden"], fire_stats["scripted"], fire_stats["s_far"], fire_stats["s_nolos"], int(k)])


## A rifle magazine that's run dry is changed for a spare off the hip rack (the model shows the
## arm doing it); that rifle doesn't fire until it's done.
func _tick_reloads(dt: float) -> void:
	_tick_pylon_reloads(dt)
	_pool_hip_mags()
	for i in 2:
		if gun_lost[i]:
			ammo["rifle"][i] = 0
			spare_mags[i] = 0
			he[i] = 0
			_reload[i] = 0.0
			continue
		if _reload[i] > 0.0:
			_reload[i] += dt
			if _reload[i] >= rreload:
				_reload[i] = 0.0
				ammo["rifle"][i] = rmag
		elif ammo["rifle"][i] <= 0 and spare_mags[i] > 0 and float(parts["l_arm" if i == 0 else "r_arm"]) > 0.0:
			spare_mags[i] -= 1
			_reload[i] = 0.0001
			model.start_reload(i, rreload)
			LogBatch.out("RELOAD %s %s (empty): %d spare mag(s) left" % [callsign, "L" if i == 0 else "R", spare_mags[i]])
