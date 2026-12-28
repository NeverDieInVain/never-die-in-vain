class_name Misconduct
extends Node
## MISCONDUCT (the Developer, 2026-10-11; docs/misconduct.md): a pilot who keeps flying out of the
## fight against orders, or keeps firing on their own side (civilians, the army, its property), is
## warned, warned again, given a final warning, and then command takes their machine (a REMOTE
## LOCKOUT): the TSF powers down, the controls are cut, the mission is over for them, RELIEVED OF
## COMMAND. Back at base: the court-martial and the firing squad (scripts/firing_squad.gd); the pilot
## is dead and struck from the roll, never entered in the Hall of Heroes (Pilots.strike_from_roll).
##
## Host-authoritative. The host keeps a record per human slot and runs both ladders; the offender's
## own machine only says the lines it's told to, draws the orders, and powers its machine down.
##
## OUT OF BOUNDS. Out = more than AO_R from every mission place (the start, the story / sortie's named
## points, the lead, the current objective, every awake BETA formation): flying the mission never
## takes you there. Out for OB_GRACE s: CP's first order to return, a visible countdown (OB_CD[0]),
## a reminder part way; ignored to the end: strike 1 and a second, harder order (OB_CD[1]); ignored:
## strike 2 and the FINAL WARNING, naming you (OB_CD[2]); ignored: the lockout. Back inside at any
## point: the countdown stops ("Don't leave your post again"), the strikes stay; each OB_DECAY s back
## inside forgives one. Leaving again and again (REPEAT_N exits inside REPEAT_WIN s) is a strike by
## itself (never the last one: the final warning is always given and always has its countdown).
## So the fastest lockout is OB_GRACE + 30 + 25 + 20 = 79 s straight outside, ignoring four calls.
##
## FRIENDLY FIRE (non-TSF). This machine's own damaging rounds are traced against the allied registry
## (Allies.units: army vehicles and the convoy, the defences' trench sections and emplacements, the
## refugee crowds and buses) on a coarse grid (GRID m cells, rebuilt every 0.5 s: a handful of
## candidates per round step), and their bursts too; buildings brought down by them count as
## property. A hit is sent to the host (batched, FLUSH s), which applies the damage (kind "tsf") and
## scores it: W_* per round and per casualty. COLLATERAL: a BETA within NEAR_BETA of the hit point
## (the fight is right there: the splash of engaging them) scores x COLLATERAL_K and never moves the
## ladder. IN COMBAT (0.6.3 playtest: "some FF is inevitable"): BETA within COMBAT_R of the shooter, the
## hit away from them (a stray round, a convoy truck driving into your stream, rounds through a unit at
## range on their way to the herd): x INCIDENTAL_K, and it does move the ladder, so sustained fire on
## our own in the middle of a fight still escalates. The army yells only past YELL_AT or on a casualty.
## The ladder: score >= FF_STAGE[0]: a sharp warning (a wingmate / Kurenai / CP; the army
## yells on the net), no strike; then, each only on a NEW hit at least FF_GAP s after the
## last warning, and with the score past its mark: strike 1 (CP, firm), strike 2 ("CHECK FIRE! CHECK
## FIRE!"), strike 3 (the final warning, naming you), and then the lockout. So a few stray rounds in a
## fight get nothing, one wild burst gets you shouted at; it takes FF_GAP x 4 of sustained fire on
## your own side, through four warnings. The score bleeds away (FF_BLEED/s after FF_QUIET s without a
## hit); each FF_DECAY s clean forgives a stage, and back at stage 0 the HUD says the warning is lifted.
##
## Off: the simulator, a story's premade pilot (FIREFLIES), the debug flight, the showcase, tutorials,
## --no-conduct. Tests: --conduct-test=oob | oob_far | ff_civ | ff_army | collateral | ff_incidental | ff_burst (scripts/misconduct.gd
## _test_tick), --conduct-log (every event), and a MISCONDUCT SUMMARY line at the debrief (or exit).

const CAUSE := "RELIEVED OF COMMAND"
const AO_R := 3500.0
const OB_GRACE := 4.0
const OB_CD := [30.0, 25.0, 20.0]
const OB_REMIND := 0.45  # (the reminder: this fraction of the countdown left)
const OB_DECAY := 180.0
const REPEAT_N := 3
const REPEAT_WIN := 300.0
const NEAR_BETA := 500.0
const COLLATERAL_K := 0.02
const COMBAT_R := 1500.0  # BETA this close to the shooter: the heat of combat (the rifles' reach)
const INCIDENTAL_K := 0.3  # a hit in combat, away from the BETA: x this (it still moves the ladder)
const YELL_AT := 2.0  # the army / evac only yells on the net past this score (or on a casualty)
const TSF_K := 3.0  # a TSF round's damage on a ground unit, x its BETA damage (36 mm: 1.0)
const TOP_H := 4.0  # m: a ground unit's height to a round (soldiers, trucks, a trench's parapet), unless it has its own "height"
const W_CIV_ROUND := 0.3
const W_CIV_KILL := 1.0
const W_ARMY_ROUND := 0.15
const W_ARMY_KILL := 0.5
const W_VEHICLE := 3.0
const W_EMPLACEMENT := 3.0
const W_BUILDING := 0.5
# (0.6.3 playtest, "need a bit more headroom as a TSF pilot, some FF is inevitable": was 1 / 5 / 10 / 15,
# a bleed of 0.05/s after 15 s quiet and a stage forgiven per 150 s: seven stray army rounds warned you and
# the score barely moved, so the next stray burst a while later was strike 1)
const FF_STAGE := [4.0, 9.0, 14.0, 19.0, 24.0]
const FF_GAP := 6.0
const FF_QUIET := 8.0
const FF_BLEED := 0.25
const FF_DECAY := 60.0
const LOCK_HOLD := 9.0  # the lockout: power-down to "mission over" (s)
const GRID := 100.0
const FLUSH := 0.2

static var live: Misconduct = null

var m  # main.gd
var on := true
var _log := "--conduct-log" in OS.get_cmdline_user_args()
var _test := ""
var _t := 0.0
var _tick_t := 0.0
var _pts := PackedVector3Array()
var _pts_t := -100.0
var _start := Vector3.INF
var rec := {}  # (host) slot -> its record
# This machine.
var locked := false  # my machine is locked out (the sequence is running or done)
var relieved := false  # ...and it's over: I was relieved of command (the court-martial follows)
var record := {}  # the court's record of me (the charges: firing_squad.gd)
var _lock_t := 0.0
var _order := {}  # the out-of-bounds order on my screen: {cd, n, x, z, at}
var _banner := ""
var _banner_sub := ""
var _banner_t := 0.0
var _banner_col := Color(1, 0.3, 0.2)
# (0.6.7 report #3, "FF warning not going away": the overlay only redrew while something was up, so the
# frame that last drew the banner stayed on the canvas for good once its timer ran out. One more redraw
# after the last thing goes: _drawing; _banner_drawn is what the last redraw put up, for the test.)
var _drawing := false
var _banner_drawn := false
var _banner_end := -1.0  # (mission time the banner's timer ran out: the test's check after it)
var _layer: CanvasLayer
var _draw: Control
# The round tracer's candidates.
var _grid := {}
## (perf 2026-11-22, THE SEAWALL's hold: the native tracer pass, TracerCore) each _grid cell's units as [x, z, radius, top y], both
## grown by PK_GROW / PK_GROW_Y (what a unit can move before the grid is rebuilt, GRID_EVERY): a round that misses every one
## of them misses trace_round too, so the native pass flies it on instead of handing it to the GDScript. 10,675 of 19,000
## hand-overs in a minute of the hold were "a unit in a cell round it", nearly all clear misses.
var _grid_pk := {}
const PK_GROW := 15.0
const PK_GROW_Y := 8.0
var _grid_t := -100.0
var _pend := {}  # unit slot -> [amount, rounds, x, z]
var _pend_b := []  # buildings down: [x, z]
var _flush_t := 0.0
var _said := {}  # line pick memory (no repeats back to back)
var _army_said_t := -100.0


func setup(main) -> void:
	m = main
	live = self
	name = "Misconduct"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--conduct-test="):
			_test = a.substr(15)
	on = not ("--no-conduct" in OS.get_cmdline_user_args() or m.training != null or m.showcase != null or Game.debug_flight
		or not Pilots.persona.is_empty() or bool(m.mission_data.get("simulation", false)) or bool(m.mission_data.get("tutorial", false))
		or Game.mission_id.begins_with("dev") or preload("res://scripts/custom_missions/variant.gd").flying(m.mission_data))  # (a GAME OPERATION: off the record)
	_start = m.player.pos
	if _test != "" and not Pilots.has_pilot():
		# (a test run flies with no pilot of its own: enlist one in the test save, so the record,
		# the death and the struck-from-the-roll note have someone to be about)
		Pilots.create("TEST SUBJECT", "REAPER", Chibi.default_look())
		LogBatch.out("MISCONDUCT TEST pilot enlisted: %s \"%s\"" % [Pilots.me.get("name", ""), Pilots.session_callsign()])
	Net.sortie_ev.connect(_on_ev)
	_layer = CanvasLayer.new()
	_layer.layer = 95
	add_child(_layer)
	_draw = Control.new()
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_on_draw)
	_layer.add_child(_draw)
	LogBatch.out("MISCONDUCT %s (AO %.0f m from every mission place; test %s)" % ["on" if on else "off", AO_R, _test if _test != "" else "-"])


func _exit_tree() -> void:
	if live == self:
		live = null
	summary("exit")


# --- every tick (main.gd) --------------------------------------------------------------------

## Before the machine steps: a locked machine has nobody at the controls (the autopilots included).
func pre_step() -> void:
	if not locked:
		if _test in ["oob", "oob_far"] and on and m.mission_t > (20.0 if _test == "oob" else 5.0) and m.player.alive:
			if _test == "oob_far" and not _far_put:
				_far_put = true
				_test_put_out()
			_test_fly_away()
		return
	var p: PilotMech = m.player
	p.auto = {}
	p.input_enabled = false
	p.cruise = 0.0
	p.throttle = 0.0
	if p.noe:
		p.set_noe(false)
	if p.hover:
		p.set_hover(false)


func update(dt: float) -> void:
	_t += dt
	if locked:
		_lock_tick(dt)
	if not on:
		return
	_flush_t += dt
	if _flush_t >= FLUSH:
		_flush_t = 0.0
		_flush()
	if _test != "" and not locked:
		_test_tick()
	if _banner_t > 0.0 and _banner_t - dt <= 0.0:
		_banner_end = m.mission_t
	_banner_t = maxf(_banner_t - dt, 0.0)
	if _test != "" and _banner_end >= 0.0 and m.mission_t - _banner_end > 1.0:
		LogBatch.out("MISCONDUCT TEST banner %s: %s %.1f s after its time ran out (at %.1f s)" % ["FAIL" if _banner_drawn else "cleared",
			"still on screen" if _banner_drawn else "off the screen", m.mission_t - _banner_end, m.mission_t])
		if not _banner_drawn and _burst_at >= 0.0:
			_burst_clear = m.mission_t
		_banner_end = -1.0
	if not _order.is_empty():
		_order["cd"] = float(_order["cd"]) - dt
	if Net.is_host():
		_tick_t += dt
		if _tick_t >= 0.25:
			_host_tick(_tick_t)
			_tick_t = 0.0
	var want := _banner_t > 0.0 or not _order.is_empty() or locked
	if want or _drawing:
		_draw.queue_redraw()  # (and once more after the last thing goes, to wipe it)
	_drawing = want


# --- the host's ladders -----------------------------------------------------------------------

func _rec(slot: int) -> Dictionary:
	if not rec.has(slot):
		rec[slot] = {"slot": slot, "ob": 0, "out_t": 0.0, "cd": -1.0, "reminded": false, "clean_t": 0.0, "exits": [], "orders": 0,
			"excursions": 0, "ob_strikes": 0, "ff": 0.0, "ff_stage": 0, "ff_t": -1000.0, "ff_quiet": 0.0, "ff_clean": 0.0, "warnings": 0,
			"civ_kills": 0, "civ_rounds": 0, "army_cas": 0, "army_rounds": 0, "prop": 0, "coll": 0.0, "coll_rounds": 0,
			"locked": false, "max_out": 0.0}
	return rec[slot]


func _host_tick(step: float) -> void:
	if not m.hud.results.is_empty():
		return  # (the debrief: it's over)
	if _t - _pts_t > 2.0:
		_pts_t = _t
		_refresh_points()
	for slot in _humans():
		var r := _rec(slot)
		if r["locked"]:
			continue
		var pos: Vector3 = _slot_pos(slot)
		if not _eligible(slot):
			r["out_t"] = 0.0
			continue
		var d := _ao_dist(pos)
		if d > AO_R and _slow_tsa(slot):
			if not r.has("tsa_out"):
				r["tsa_out"] = true
				_note(r, "an A-10 %.0f m out of the AO: too slow to keep up, no order" % (d - AO_R))
			d = 0.0  # (left behind, not leaving)
		r["max_out"] = maxf(float(r["max_out"]), d - AO_R)
		if d > AO_R:
			_out_tick(r, step, pos)
		else:
			_in_tick(r, step)
		_ff_decay(r, step)


## A pilot in an A-10: with no boost in NOE the flight can leave it kilometres behind, so the AO's orders (and the lockout after them) never
## come for it (the Developer 2026-12-22: "stop CP yelling at them for lagging behind as they are so slow due to the TSA not TSF").
func _slow_tsa(slot: int) -> bool:
	if slot == Net.my_slot:
		return m.player.tsa_low
	var w = m.remotes.get(slot)
	return w != null and bool(w._a10)


func _humans() -> Array:
	var out := [Net.my_slot]
	if Net.online():
		for s in m.remotes:
			if s != Net.my_slot and Net.is_human(s):
				out.append(s)
	return out


func _slot_pos(slot: int) -> Vector3:
	if slot == Net.my_slot:
		return m.player.pos
	var w = m.remotes.get(slot)
	return w.pos if w != null else Vector3.INF


func _eligible(slot: int) -> bool:
	if slot == Net.my_slot:
		var p: PilotMech = m.player
		if not p.alive or p.phase != "mech" or m.cinema or m.embark.holding():
			return false
		if (m.story != null and m.story.slave) or m.hud.slave_on:
			return false  # (slaved to the lead: not flying it)
		if m.story != null and m.story.ss != null and m.story.ss.solo_gone():
			return false  # (ordered / allowed home alone: the way home is out of the AO, as it should be)
		return true
	var w = m.remotes.get(slot)
	return w != null and w.alive and w.visible and String(w.phase) == "mech"


## Every place this mission is about (refreshed every 2 s).
func _refresh_points() -> void:
	var pts := PackedVector3Array()
	if _start.is_finite():
		pts.append(_start)
	var st = m.story
	if st != null:
		for v in st.points.values():
			if v is Vector3:
				pts.append(v)
		if st.lead != null and st.lead.alive:
			pts.append(st.lead.pos)
		if st.rs != null:
			pts.append_array(st.rs.ao_points())  # (the resupply stops and the containers down: Resupply.ao_points)
	if m.operation != null:
		for n in m.operation.nests:
			if n.has("centre"):
				pts.append(n["centre"])
	var wp: Vector3 = m.hud.waypoint
	if wp != Vector3.ZERO and wp.is_finite():
		pts.append(wp)
	if Game.swarm != null:
		for b in Game.swarm.blobs:
			if not b.get("asleep", false) and not (b.get("creatures", []) as Array).is_empty():
				pts.append(b["pos"])
	_pts = pts


func _ao_dist(pos: Vector3) -> float:
	if _pts.is_empty() or not pos.is_finite():
		return 0.0
	var best := INF
	for q in _pts:
		best = minf(best, Vector2(pos.x - q.x, pos.z - q.z).length())
	return best


func _nearest_pt(pos: Vector3) -> Vector3:
	var best := INF
	var at := pos
	for q in _pts:
		var d := Vector2(pos.x - q.x, pos.z - q.z).length()
		if d < best:
			best = d
			at = q
	return at


func _out_tick(r: Dictionary, step: float, pos: Vector3) -> void:
	r["out_t"] = float(r["out_t"]) + step
	r["clean_t"] = 0.0
	if float(r["cd"]) < 0.0:
		if float(r["out_t"]) < OB_GRACE:
			return
		# Out, and staying out: an order. Leaving again and again is a strike of its own.
		var ex: Array = r["exits"]
		ex.append(_t)
		while not ex.is_empty() and _t - float(ex[0]) > REPEAT_WIN:
			ex.pop_front()
		r["excursions"] = int(r["excursions"]) + 1
		if ex.size() >= REPEAT_N and int(r["ob"]) < 2:
			r["ob"] = int(r["ob"]) + 1
			r["ob_strikes"] = int(r["ob_strikes"]) + 1
			_note(r, "repeatedly leaving the AO (%d exits in %.0f s): strike %d" % [ex.size(), REPEAT_WIN, int(r["ob"])])
		_ob_order(r, pos)
		return
	r["cd"] = float(r["cd"]) - step
	var stage := int(r["ob"])
	if not r["reminded"] and float(r["cd"]) <= float(OB_CD[stage]) * OB_REMIND and stage < 2:
		r["reminded"] = true
		_tell(int(r["slot"]), {"k": "say", "id": _pick(["st_mc_ob_rem_a", "st_mc_ob_rem_b"]), "urgent": true})
		r["orders"] = int(r["orders"]) + 1
	if float(r["cd"]) <= 0.0:
		r["ob_strikes"] = int(r["ob_strikes"]) + 1
		if stage >= 2:
			_note(r, "ignored the final warning: LOCKOUT")
			_lockout(r, "ob")
			return
		r["ob"] = stage + 1
		_note(r, "ignored order %d: strike %d" % [stage + 1, int(r["ob"])])
		_ob_order(r, pos)


func _ob_order(r: Dictionary, pos: Vector3) -> void:
	var stage := int(r["ob"])
	r["cd"] = float(OB_CD[stage])
	r["reminded"] = false
	r["orders"] = int(r["orders"]) + 1
	var ids: Array = [["st_mc_ob1_a", "st_mc_ob1_b"], ["st_mc_ob2_a", "st_mc_ob2_b"], ["st_mc_ob3_a", "st_mc_ob3_b"]][stage]
	var id := _pick(ids)
	if stage == 0 and int(r["excursions"]) > 1:
		id = _pick(ids + ["st_mc_ob1_01", "st_mc_ob1_ku"])  # (a second time: the flight lead may get there first)
	var to := _nearest_pt(pos)
	_tell(int(r["slot"]), {"k": "order", "id": id, "cd": float(OB_CD[stage]), "n": stage + 1, "x": to.x, "z": to.z})
	_note(r, "order %d to return (%.0f s; %.0f m out)" % [stage + 1, float(OB_CD[stage]), _ao_dist(pos) - AO_R])


func _in_tick(r: Dictionary, step: float) -> void:
	if float(r["cd"]) >= 0.0:
		r["cd"] = -1.0
		_tell(int(r["slot"]), {"k": "back", "id": "st_mc_ob_back"})
		_note(r, "back inside the AO (strikes %d)" % int(r["ob"]))
	r["out_t"] = 0.0
	r["clean_t"] = float(r["clean_t"]) + step
	if int(r["ob"]) > 0 and float(r["clean_t"]) >= OB_DECAY:
		r["clean_t"] = 0.0
		r["ob"] = int(r["ob"]) - 1
		_note(r, "AO strike forgiven (now %d)" % int(r["ob"]))


func _ff_decay(r: Dictionary, step: float) -> void:
	r["ff_quiet"] = float(r["ff_quiet"]) + step
	if float(r["ff_quiet"]) > FF_QUIET:
		r["ff"] = maxf(float(r["ff"]) - FF_BLEED * step, 0.0)
	r["ff_clean"] = float(r["ff_clean"]) + step
	if int(r["ff_stage"]) > 0 and float(r["ff_clean"]) >= FF_DECAY:
		r["ff_clean"] = 0.0
		r["ff_stage"] = int(r["ff_stage"]) - 1
		r["ff"] = minf(float(r["ff"]), float(FF_STAGE[maxi(int(r["ff_stage"]) - 1, 0)]) if int(r["ff_stage"]) > 0 else 0.0)
		_note(r, "friendly-fire stage forgiven (now %d)" % int(r["ff_stage"]))
		if int(r["ff_stage"]) == 0:
			_tell(int(r["slot"]), {"k": "ff_clear"})


## (host) Slot `slot`'s rounds hit the allied unit `uslot` (amount: summed round damage, `rounds` of them).
func host_hit(slot: int, uslot: int, amount: float, rounds: int, at: Vector3) -> void:
	if Game.allies == null:
		return
	var u = Game.allies.unit_of(uslot)
	if u == null or not u.alive:
		return
	var cat := _category(u)
	var before := _probe(u)
	u.ally_hit("hull", amount * TSF_K, "tsf")
	var after := _probe(u)
	var killed := maxi(before.x - after.x, 0)
	var destroyed := before.y == 1 and after.y == 0
	var w := 0.0
	match cat:
		"civ":
			w = W_CIV_ROUND * rounds + W_CIV_KILL * killed + (W_VEHICLE if destroyed else 0.0)
		"army":
			w = W_ARMY_ROUND * rounds + W_ARMY_KILL * killed + (W_VEHICLE if destroyed else 0.0)
		"prop":
			w = W_ARMY_ROUND * rounds + (W_EMPLACEMENT if destroyed else 0.0) + W_ARMY_KILL * killed
	_score(slot, cat, w, rounds, killed + (1 if destroyed and cat != "prop" and killed == 0 else 0), 1 if destroyed and cat == "prop" else 0, at)


## (host) Slot `slot`'s TSF crushed `n` civilians underfoot round `at` (Evac._stomp_tick): civilian kills.
func host_crush(slot: int, n: int, at: Vector3) -> void:
	_score(slot, "civ", W_CIV_KILL * n, 0, n, 0, at)


## (host) Slot `slot`'s rounds brought down `n` buildings round `at`.
func host_buildings(slot: int, n: int, at: Vector3) -> void:
	_score(slot, "prop", W_BUILDING * n, 0, 0, n, at)


func _score(slot: int, cat: String, w: float, rounds: int, cas: int, prop: int, at: Vector3) -> void:
	if not on or w <= 0.0:
		return
	var r := _rec(slot)
	if r["locked"]:
		return
	var coll := _beta_near(at)
	if coll:
		r["coll"] = float(r["coll"]) + w
		r["coll_rounds"] = int(r["coll_rounds"]) + rounds
		r["ff"] = float(r["ff"]) + w * COLLATERAL_K
		if _log:
			LogBatch.out("MISCONDUCT %.1f slot %d collateral %s w %.2f (BETA within %.0f m)" % [m.mission_t, slot, cat, w, NEAR_BETA])
		return
	var heat := _in_combat(slot)
	if heat:
		w *= INCIDENTAL_K  # (the heat of combat: a stray round, a unit stepping into your stream)
		r["inc"] = float(r.get("inc", 0.0)) + w
	r["ff"] = float(r["ff"]) + w
	r["ff_quiet"] = 0.0
	r["ff_clean"] = 0.0
	match cat:
		"civ":
			r["civ_kills"] = int(r["civ_kills"]) + cas
			r["civ_rounds"] = int(r["civ_rounds"]) + maxi(rounds, 1)
		"army":
			r["army_cas"] = int(r["army_cas"]) + cas
			r["army_rounds"] = int(r["army_rounds"]) + maxi(rounds, 1)
		"prop":
			r["prop"] = int(r["prop"]) + prop
			r["army_cas"] = int(r["army_cas"]) + cas
	r["last_cat"] = cat
	if _log:
		LogBatch.out("MISCONDUCT %.1f slot %d %s %s w %.2f (score %.1f, stage %d)" % [m.mission_t, slot, "in combat" if heat else "deliberate", cat, w, float(r["ff"]), int(r["ff_stage"])])
	if cat != "prop" and (float(r["ff"]) >= YELL_AT or cas > 0) and m.mission_t - _army_said_t > 14.0 and randf() < 0.8:
		_army_said_t = m.mission_t
		var who: Array = ["st_mc_ev_taking1", "st_mc_ev_taking2"] if cat == "civ" else ["st_mc_ar_taking1", "st_mc_ar_taking2", "st_mc_ar_taking3", "st_mc_ar_taking4"]
		if cat == "civ" and (m.story == null or m.story.ss == null or m.story.ss.evac == null):
			who = ["st_mc_ar_taking2"]
		_tell(slot, {"k": "say", "id": _pick(who), "urgent": true})
	_ff_ladder(r, cat)


func _ff_ladder(r: Dictionary, cat: String) -> void:
	var stage := int(r["ff_stage"])
	var since: float = m.mission_t - float(r["ff_t"])
	if stage >= 4:
		if since >= FF_GAP:
			_note(r, "fired on friendlies after the final warning: LOCKOUT")
			_lockout(r, "ff")
		return
	if float(r["ff"]) < float(FF_STAGE[stage]) or (stage > 0 and since < FF_GAP):
		return
	r["ff_stage"] = stage + 1
	r["ff_t"] = m.mission_t
	r["warnings"] = int(r["warnings"]) + 1
	var id := ""
	var slot := int(r["slot"])
	match stage:
		0:
			var ids: Array = [{"civ": "st_mc_ff1_cp_civ", "army": "st_mc_ff1_cp_army", "prop": "st_mc_ff1_cp_prop"}[cat]]
			if cat != "prop":
				ids += ["st_mc_ff1_01", "st_mc_ff1_02", "st_mc_ff1_03", "st_mc_ff1_ku"]
			id = _pick_speaking(ids, "st_mc_ff1_cp_civ" if cat == "civ" else "st_mc_ff1_cp_army")
		1:
			id = _pick(["st_mc_ff2_a", "st_mc_ff2_b"])
		2:
			id = _pick(["st_mc_ff3_a", "st_mc_ff3_b"])
		3:
			id = _pick(["st_mc_ff4_a", "st_mc_ff4_b"])
	_tell(slot, {"k": "ff", "id": id, "stage": stage + 1})
	_note(r, "friendly fire (%s) warning %d%s (score %.1f): %s" % [cat, stage + 1, "" if stage == 0 else ", strike %d" % stage, float(r["ff"]), id])


## The shooter has BETA within COMBAT_R: in the thick of it.
func _in_combat(slot: int) -> bool:
	var sw = Game.swarm
	var pos := _slot_pos(slot)
	if sw == null or not pos.is_finite():
		return false
	if not sw.nearest_active(pos, COMBAT_R).is_empty():
		return true
	return float(sw.nearest(pos)[0]) < COMBAT_R


func _beta_near(at: Vector3) -> bool:
	var sw = Game.swarm
	if sw == null:
		return false
	if not sw.nearest_active(at, NEAR_BETA).is_empty():
		return true
	return float(sw.nearest(at)[0]) < NEAR_BETA


func _category(u) -> String:
	if "c" in u and u.c is Dictionary:
		return "civ"  # (a refugee crowd: scripts/evac.gd Crowd)
	if "idx" in u and "kind" in u and "owner" in u:
		return "army" if int(u.idx) < 0 else "prop"  # (the defences: a trench section, or an emplacement)
	if "type" in u:
		return "civ" if String(u.type) == "bus" else "army"
	return "army"


## (people / soldiers alive, 1 if it stands)
func _probe(u) -> Vector2i:
	if "c" in u and u.c is Dictionary:
		return Vector2i(int(u.c.get("people", 0)), 1 if u.alive else 0)
	if "idx" in u and "owner" in u and int(u.idx) < 0:
		var s := -1 - int(u.idx)
		return Vector2i(int(u.owner.s_alive[s]), 1 if u.alive else 0)
	return Vector2i(0, 1 if u.alive else 0)


func _lockout(r: Dictionary, why: String) -> void:
	r["locked"] = true
	var out := {"trigger": why, "orders": int(r["orders"]), "excursions": int(r["excursions"]), "ob_strikes": int(r["ob_strikes"]),
		"warnings": int(r["warnings"]), "civ_kills": int(r["civ_kills"]), "civ_rounds": int(r["civ_rounds"]), "army_cas": int(r["army_cas"]),
		"army_rounds": int(r["army_rounds"]), "prop": int(r["prop"]), "mission": String(m.mission_data.get("name", Game.mission_id)),
		"date": Time.get_date_string_from_system(), "max_out": float(r["max_out"])}
	LogBatch.out("MISCONDUCT %.1f slot %d REMOTE LOCKOUT (%s): %s" % [m.mission_t, int(r["slot"]), why, out])
	_tell(int(r["slot"]), {"k": "lock", "rec": out})
	if Net.online():
		Net.send_sortie_ev("conduct", {"k": "relieved", "slot": int(r["slot"])})
	if int(r["slot"]) != Net.my_slot:
		_relieved_notice(int(r["slot"]))


## REFUSED AN ORDER (StorySortie.solo_refuse: the order home alone, the wheel's NEGATIVE, STAYING IN): a strike on the AO
## ladder (never the lockout by itself: the final warning is always given) and the debrief's note (StorySortie.solo_note).
func refused_order(slot: int, why: String) -> void:
	var r := _rec(slot)
	r["refused"] = int(r.get("refused", 0)) + 1
	if int(r["ob"]) < 2:
		r["ob"] = int(r["ob"]) + 1
	r["ob_strikes"] = int(r["ob_strikes"]) + 1
	_note(r, "refused the order home alone (%s): strike %d" % [why, int(r["ob"])])


func _note(r: Dictionary, what: String) -> void:
	LogBatch.out("MISCONDUCT %.1f slot %d %s" % [m.mission_t, int(r["slot"]), what])


func _pick(ids: Array) -> String:
	var key := ",".join(ids)
	var last := String(_said.get(key, ""))
	var pool := ids.filter(func(x): return x != last) if ids.size() > 1 else ids
	var id: String = pool.pick_random()
	_said[key] = id
	return id


## A pick among lines whose speaker can talk here (a dead / human / absent wingmate can't: then CP's).
func _pick_speaking(ids: Array, fallback: String) -> String:
	var ok := []
	for x in ids:
		if not m.radio.EVENTS.has(x):
			continue
		var sp := String(m.radio.EVENTS[x][0])
		if m.radio.speaker_ok(sp) and (sp != "KU" or _ku_flying()):
			ok.append(x)
	return _pick(ok) if not ok.is_empty() else fallback


func _ku_flying() -> bool:
	for w in Game.wing:
		if String(w.callsign) == "KU" and w.alive:
			return true
	return false


# --- the messages --------------------------------------------------------------------------

func _tell(slot: int, data: Dictionary) -> void:
	if slot == Net.my_slot:
		_on_ev("conduct", data, 1)
	else:
		Net.send_sortie_ev("conduct", data, slot)


func _on_ev(kind: String, data: Dictionary, from_slot: int) -> void:
	if kind == "ff" and Net.is_host():
		_host_ff(from_slot, data)
		return
	if kind != "conduct":
		return
	match String(data.get("k", "")):
		"say":
			_say(String(data["id"]), bool(data.get("urgent", true)))
		"order":
			_order = {"cd": float(data["cd"]), "n": int(data["n"]), "x": float(data["x"]), "z": float(data["z"])}
			_say(String(data["id"]), true)
			if Game.automated():
				LogBatch.out("MISCONDUCT order %d on my screen: %s (%.0f s)" % [int(data["n"]), data["id"], float(data["cd"])])
		"back":
			_order = {}
			_say(String(data["id"]), false)
		"ff":
			var st := int(data["stage"])
			_banner = ["WATCH YOUR FIRE - FRIENDLIES", "CEASE FIRE - THAT IS AN ORDER", "CHECK FIRE! CHECK FIRE!", "FINAL WARNING"][clampi(st - 1, 0, 3)]
			_banner_sub = ["射撃注意 - 友軍", "射撃中止 - 命令", "撃ち方やめ！", "最終警告 - 次は遠隔停止"][clampi(st - 1, 0, 3)]
			_banner_col = Color(1.0, 0.75, 0.2) if st <= 1 else Color(1.0, 0.25, 0.18)
			_banner_t = 4.5 if st < 4 else 7.0
			_banner_end = -1.0
			if _test == "ff_burst" and _burst_at < 0.0:
				_burst_at = m.mission_t
				LogBatch.out("MISCONDUCT TEST ff_burst: warning %d on my screen at %.1f s, holding fire" % [st, m.mission_t])
			_say(String(data["id"]), true)
		"lock":
			record = (data.get("rec", {}) as Dictionary).duplicate()
			_lock_me()
		"ff_clear":
			if _banner_t > 0.0:
				_banner_end = m.mission_t
			_banner_t = 0.0
			m.hud.toast("FRIENDLY-FIRE WARNING LIFTED", 4.0)
			if Game.automated():
				LogBatch.out("MISCONDUCT friendly-fire warning lifted on my screen at %.1f s" % m.mission_t)
			if _test == "ff_burst" and _burst_at >= 0.0:
				var ok := _burst_clear >= 0.0 and _burst_clear - _burst_at < 9.0
				LogBatch.out("MISCONDUCT TEST ff_burst %s: warned at %.1f s, banner off the screen at %.1f s, lifted at %.1f s" % ["PASS" if ok else "FAIL",
					_burst_at, _burst_clear, m.mission_t])
		"relieved":
			if int(data.get("slot", -1)) != Net.my_slot and not Net.is_host():
				_relieved_notice(int(data["slot"]))


func _say(id: String, urgent: bool) -> void:
	if m.radio == null or id == "":
		return
	m.radio.event(id, true, urgent)


## Everyone else: one of us has been taken off the board.
func _relieved_notice(slot: int) -> void:
	m.hud.toast("%s - REMOTE LOCKOUT - RELIEVED OF COMMAND" % m.hud._pilot_label(slot), 6.0)
	LogBatch.out("MISCONDUCT notice: slot %d relieved of command" % slot)
	m.radio.event("st_mc_lock_all", true, true)


# --- this machine's rounds (weapons.gd) ------------------------------------------------------

## A damaging round of mine stepped p -> np: does it strike a friendly ground unit? Its point, or INF.
## (A burst's damage is the splash's: splash_at; a plain round's is applied here.)
func trace_round(p: Vector3, np: Vector3, dmg: float, splash: float) -> Vector3:
	if not on or Game.allies == null:
		return Vector3.INF
	var gh := Terrain.height(np.x, np.z)
	if minf(p.y, np.y) > gh + 30.0:
		return Vector3.INF  # (high: over everyone's heads)
	if _t - _grid_t > 0.5:
		_build_grid()
	if _grid.is_empty():
		return Vector3.INF
	var c := Vector2i(floori(np.x / GRID), floori(np.z / GRID))
	var seg := np - p
	var sl2 := seg.length_squared()
	var best := INF
	var hit = null
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var list = _grid.get(c + Vector2i(dx, dz))
			if list == null:
				continue
			for u in list:
				if not u.alive:
					continue
				var rad: float = float(u.radius) if "radius" in u else 4.0
				# (a squat cylinder, not a ball: a trench section's radius is 40 % of its length, ~25 m, so the ball
				# took in rounds crossing 13 m over the trench from a post behind it - the Developer 2026-10-30, "got
				# a FF warning but i was firing straight ahead". As tall as the unit stands: TOP_H, or its own
				# height, nothing over it)
				var top: float = float(u.height) if "height" in u else minf(rad, TOP_H)
				var seg2 := Vector2(seg.x, seg.z)
				var k := clampf(Vector2(u.pos.x - p.x, u.pos.z - p.z).dot(seg2) / maxf(seg2.length_squared(), 0.0001), 0.0, 1.0)
				var q := p + seg * k
				if Vector2(q.x - u.pos.x, q.z - u.pos.z).length_squared() < rad * rad and q.y < u.pos.y + top and k < best:
					best = k
					hit = u
	if hit == null:
		return Vector3.INF
	var at := p + seg * best
	if splash <= 0.0:
		_queue(hit, dmg, at)
	return at


## A burst of mine at `at`: every friendly ground unit inside it.
func splash_at(at: Vector3, r: float, dmg: float) -> void:
	if not on or Game.allies == null:
		return
	if _t - _grid_t > 0.5:
		_build_grid()
	var c := Vector2i(floori(at.x / GRID), floori(at.z / GRID))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var list = _grid.get(c + Vector2i(dx, dz))
			if list == null:
				continue
			for u in list:
				if not u.alive:
					continue
				var rad: float = float(u.radius) if "radius" in u else 4.0
				var d := Vector2(u.pos.x - at.x, u.pos.z - at.z).length()
				if d < r + rad:
					_queue(u, dmg * (1.0 - 0.6 * clampf(d / maxf(r + rad, 1.0), 0.0, 1.0)), at)


## My rounds brought down `n` buildings round `at`.
func buildings_down(at: Vector3, n: int) -> void:
	if not on or n <= 0:
		return
	for i in n:
		_pend_b.append([at.x, at.z])


func _queue(u, amount: float, at: Vector3) -> void:
	var k: int = int(u.slot)
	var e: Array = _pend.get(k, [0.0, 0, at.x, at.z])
	e[0] = float(e[0]) + amount
	e[1] = int(e[1]) + 1
	e[2] = at.x
	e[3] = at.z
	_pend[k] = e


func _flush() -> void:
	if _pend.is_empty() and _pend_b.is_empty():
		return
	var data := {"u": _pend.duplicate(), "b": _pend_b.duplicate()}
	_pend.clear()
	_pend_b.clear()
	if Net.is_host() or not Net.online():
		_host_ff(Net.my_slot, data)
	else:
		Net.send_sortie_ev("ff", data)


func _host_ff(slot: int, data: Dictionary) -> void:
	var us: Dictionary = data.get("u", {})
	for k in us:
		var e: Array = us[k]
		var at := Vector3(float(e[2]), 0.0, float(e[3]))
		at.y = Terrain.height(at.x, at.z)
		host_hit(slot, int(k), float(e[0]), int(e[1]), at)
	var bs: Array = data.get("b", [])
	if not bs.is_empty():
		var b0: Array = bs[0]
		var at := Vector3(float(b0[0]), 0.0, float(b0[1]))
		at.y = Terrain.height(at.x, at.z)
		host_buildings(slot, bs.size(), at)


func _build_grid() -> void:
	_grid_t = _t
	_grid.clear()
	_grid_pk.clear()
	var me: Vector3 = m.player.pos
	for u in Game.allies.units:
		if u == null or not u.alive:
			continue
		if Vector2(u.pos.x - me.x, u.pos.z - me.z).length_squared() > 3000.0 * 3000.0:
			continue
		var c := Vector2i(floori(u.pos.x / GRID), floori(u.pos.z / GRID))
		if not _grid.has(c):
			_grid[c] = []
			_grid_pk[c] = PackedFloat32Array()
		_grid[c].append(u)
		var rad: float = float(u.radius) if "radius" in u else 4.0  # (as trace_round)
		var top: float = float(u.height) if "height" in u else minf(rad, TOP_H)
		var mv: Vector3 = u.vel.abs() * 0.75 if "vel" in u else Vector3.ZERO  # (and as far as it goes at its speed before the next build)
		var pk: PackedFloat32Array = _grid_pk[c]  # (a packed array is a value: changed here, stored back)
		pk.append_array([u.pos.x, u.pos.z, rad + PK_GROW + maxf(mv.x, mv.z) * 1.42, u.pos.y + top + PK_GROW_Y + mv.y])
		_grid_pk[c] = pk


# --- the lockout on my own machine -----------------------------------------------------------

func _lock_me() -> void:
	if locked:
		return
	locked = true
	_lock_t = 0.0
	_order = {}
	_banner_t = 0.0
	var p: PilotMech = m.player
	LogBatch.out("MISCONDUCT REMOTE LOCKOUT on my machine at %.1f s" % m.mission_t)
	p.input_enabled = false
	p.locked_out = true
	p.auto = {}
	p.invuln = true  # (powered down where it stands: the MPs come for the pilot, not the BETA)
	if not p.formation.is_empty() and m.formation != null:
		m.formation.release("lockout")
	m.last_resort.story_lock = true
	if m.chase:
		m._toggle_chase()
	m.radio.cut()
	m.radio.event("st_mc_lock_cp", true, true)
	m.cockpit.set_screens("down")


func _lock_tick(dt: float) -> void:
	var was := _lock_t
	_lock_t += dt
	_draw.queue_redraw()
	if was < 2.6 and _lock_t >= 2.6:
		m.cockpit.set_screens("dark")
		m.hud.visible = false
	if was < LOCK_HOLD and _lock_t >= LOCK_HOLD and not relieved:
		relieved = true
		var p: PilotMech = m.player
		p.invuln = false
		p.no_death = false
		p.sd_hold = false
		p.invuln_downs = false
		m.hud.visible = true
		LogBatch.out("MISCONDUCT relieved of command at %.1f s" % m.mission_t)
		if p.alive:
			p.kill(CAUSE)


# --- the court's record -----------------------------------------------------------------------

## The charges, from the record: [{id, title, spec, count, clip}] (the firing squad's charge sheet
## and Col. Kuze's reading). `who`: "2ND LT. SATO \"REAPER\"", `pr`: [he, his, himself].
static func charges(r: Dictionary, who: String, pr: Array) -> Array:
	var out := []
	var mission := String(r.get("mission", "the operation"))
	var date := String(r.get("date", ""))
	var ob := String(r.get("trigger", "")) == "ob" or int(r.get("ob_strikes", 0)) > 0
	if ob:
		out.append({"id": "desert", "title": "DESERTION IN THE FACE OF THE ENEMY", "count": 1, "clip": "fs_tr_c_desert",
			"spec": "In that %s, on %s, during %s, did, in the presence of the enemy, quit the area of operations without authority and fail to return." % [who, date, mission]})
		out.append({"id": "disobey", "title": "WILFUL DISOBEDIENCE OF A LAWFUL COMMAND", "count": maxi(int(r.get("orders", 1)), 1), "clip": "fs_tr_c_disobey",
			"spec": "In that the accused did wilfully disobey %d lawful orders from Command Post to return to the area of operations." % maxi(int(r.get("orders", 1)), 1)})
		out.append({"id": "post", "title": "ABANDONING POST", "count": maxi(int(r.get("excursions", 1)), 1), "clip": "fs_tr_c_post",
			"spec": "In that the accused did abandon %s post with %s flight on %d occasion%s." % [pr[1], pr[1], maxi(int(r.get("excursions", 1)), 1), "" if int(r.get("excursions", 1)) <= 1 else "s"]})
	if int(r.get("civ_kills", 0)) > 0:
		out.append({"id": "civkill", "title": "WILFUL KILLING OF NON-COMBATANTS", "count": int(r["civ_kills"]), "clip": "fs_tr_c_civkill",
			"spec": "In that the accused did wilfully fire upon civilians under military protection, killing %d." % int(r["civ_kills"])})
	elif int(r.get("civ_rounds", 0)) > 0:
		out.append({"id": "civatk", "title": "UNLAWFUL ATTACK ON CIVILIANS", "count": int(r["civ_rounds"]), "clip": "fs_tr_c_civatk",
			"spec": "In that the accused did fire upon civilians under military protection, %d rounds striking them." % int(r["civ_rounds"])})
	if int(r.get("army_cas", 0)) > 0 or int(r.get("army_rounds", 0)) > 0:
		var n := int(r.get("army_cas", 0))
		out.append({"id": "allied", "title": "WILFUL ATTACK ON ALLIED FORCES", "count": n if n > 0 else int(r["army_rounds"]), "clip": "fs_tr_c_allied",
			"spec": ("In that the accused did wilfully fire upon friendly ground forces, causing %d casualties." % n) if n > 0
				else ("In that the accused did wilfully fire upon friendly ground forces, %d rounds striking them." % int(r["army_rounds"]))})
	if int(r.get("prop", 0)) > 0:
		out.append({"id": "property", "title": "WANTON DESTRUCTION OF MILITARY PROPERTY", "count": int(r["prop"]), "clip": "fs_tr_c_property",
			"spec": "In that the accused did wilfully destroy %d installations and structures under military protection." % int(r["prop"])})
	if not ob and int(r.get("warnings", 0)) >= 2:
		out.append({"id": "disobey", "title": "WILFUL DISOBEDIENCE OF A LAWFUL COMMAND", "count": int(r["warnings"]) - 1, "clip": "fs_tr_c_disobey",
			"spec": "In that the accused did wilfully disobey %d lawful orders from Command Post to cease fire." % (int(r["warnings"]) - 1)})
	out.append({"id": "conduct", "title": "CONDUCT PREJUDICIAL TO GOOD ORDER AND DISCIPLINE", "count": 1, "clip": "fs_tr_c_conduct",
		"spec": "In that the accused did conduct %s to the prejudice of good order and military discipline." % pr[2]})
	return out


## The accused (my pilot, as they flew), filled in on the offender's own machine.
static func accused() -> Dictionary:
	var me: Dictionary = Pilots.me
	var look: Dictionary = me.get("look", {})
	var body := String(look.get("body", "female"))
	return {"name": String(me.get("name", "UNKNOWN")), "rank": String(me.get("rank", "2ND LT.")), "callsign": Pilots.session_callsign() if Pilots.has_pilot() else "",
		"look": look, "body": body, "id": String(me.get("id", ""))}


static func pronouns(body: String) -> Array:
	return ["he", "his", "himself"] if body == "male" else ["she", "her", "herself"]


## The test record (the debug scene, --conduct-test runs that reach the scene).
static func sample_record(kind := "ob") -> Dictionary:
	if kind == "ff":
		return {"trigger": "ff", "orders": 0, "excursions": 0, "ob_strikes": 0, "warnings": 4, "civ_kills": 23, "civ_rounds": 61, "army_cas": 6,
			"army_rounds": 40, "prop": 2, "mission": "REFUGEE EXTRACTION", "date": Time.get_date_string_from_system()}
	return {"trigger": "ob", "orders": 5, "excursions": 2, "ob_strikes": 3, "warnings": 0, "civ_kills": 0, "civ_rounds": 0, "army_cas": 0,
		"army_rounds": 0, "prop": 0, "mission": "OPERATION: LASERJAGD", "date": Time.get_date_string_from_system()}


func summary(why := "debrief") -> void:
	if not Net.is_host() and rec.is_empty():
		return
	if rec.is_empty():
		LogBatch.out("MISCONDUCT SUMMARY (%s): no strikes, no warnings, no friendly fire (slot %d)" % [why, Net.my_slot])
		return
	for s in rec:
		var r: Dictionary = rec[s]
		LogBatch.out("MISCONDUCT SUMMARY (%s) slot %d: AO orders %d, AO strikes %d (now %d), exits %d, furthest %.0f m past the AO; friendly fire score %.1f, warnings %d (stage %d), deliberate: civ killed %d / rounds %d, army casualties %d / rounds %d, property %d; collateral %.1f (%d rounds); in-combat share %.1f; locked %s" % [
			why, int(s), int(r["orders"]), int(r["ob_strikes"]), int(r["ob"]), int(r["excursions"]), maxf(float(r["max_out"]), 0.0), float(r["ff"]),
			int(r["warnings"]), int(r["ff_stage"]), int(r["civ_kills"]), int(r["civ_rounds"]), int(r["army_cas"]), int(r["army_rounds"]), int(r["prop"]),
			float(r["coll"]), int(r["coll_rounds"]), float(r.get("inc", 0.0)), r["locked"]])
		if _test == "ff_incidental" and int(s) == Net.my_slot:
			var ok: bool = _inc_t0 >= 0.0 and int(r["warnings"]) <= 1 and int(r["ff_stage"]) == 0 and not r["locked"]
			LogBatch.out("MISCONDUCT TEST ff_incidental %s: warnings %d, stage now %d, locked %s" % ["PASS" if ok else "FAIL", int(r["warnings"]), int(r["ff_stage"]), r["locked"]])


# --- tests -----------------------------------------------------------------------------------

## --conduct-test=oob_far: put 500 m outside the AO at 5 s, then as oob (a slow machine takes minutes to get there).
var _far_put := false
func _test_put_out() -> void:
	_refresh_points()
	var p: PilotMech = m.player
	var lim := Terrain.HALF - 1500.0
	for k in 400:
		var a := k * 2.4
		var at := p.pos + Vector3(sin(a), 0.0, cos(a)) * (3500.0 + k * 50.0)
		if absf(at.x) < lim and absf(at.z) < lim and _ao_dist(at) > AO_R + 500.0:
			p.pos = Vector3(at.x, Terrain.ground_top(at.x, at.z) + 12.0, at.z)
			LogBatch.out("MISCONDUCT TEST oob_far: put %.0f m out of the AO" % (_ao_dist(p.pos) - AO_R))
			return
	LogBatch.out("MISCONDUCT TEST oob_far FAIL: nowhere out of the AO on this map")


## --conduct-test=oob: from 20 s, fly flat out away from the mission and never turn back.
func _test_fly_away() -> void:
	var p: PilotMech = m.player
	if _pts.is_empty():
		_refresh_points()
	var c := Vector3.ZERO
	for q in _pts:
		c += q
	c /= maxf(_pts.size(), 1.0)
	var away := Vector3(p.pos.x - c.x, 0, p.pos.z - c.z)
	if away.length() < 50.0:
		away = Vector3(1, 0, 0)
	away = away.normalized()
	# Keep off the map's edge: slide along it.
	var lim := Terrain.HALF - 1500.0
	if absf(p.pos.x) > lim:
		away.x = -signf(p.pos.x) * 0.2
	if absf(p.pos.z) > lim:
		away.z = -signf(p.pos.z) * 0.2
	away = away.normalized()
	var f := p.flat_forward()
	var ang := atan2(f.x * away.z - f.z * away.x, f.dot(away))
	p.auto = {"noe": true, "w": 1.0, "turn": -ang, "fire": false}


## --conduct-test=ff_civ | ff_army | collateral: real rounds from my guns at a friendly unit (no BETA near it,
## or, for collateral, one with BETA right on it), a burst every second from 25 s.
var _tf_t := 0.0
var _tf_u = null


## --conduct-test=ff_incidental: the heat of combat (0.6.3 playtest: "some FF is inevitable"). Once BETA are
## within COMBAT_R, short sprays into the nearest friendly unit (no BETA on it: the worst case) at the
## INC_SPRAYS times after that (start s, length s): two strays, then one wild burst that should earn
## the first warning at most, which must lift after FF_DECAY s clean. Never a strike.
const INC_SPRAYS := [[0.0, 0.8], [20.0, 0.8], [40.0, 4.5]]
var _inc_t0 := -1.0
## --conduct-test=ff_burst (0.6.7 report #3, THE CAPTAIN'S WING): the army fired on until the first warning
## shows, then never again: the banner must leave the screen when its time runs out (not stay up for good),
## and the warning lift after FF_DECAY s clean. PASS / FAIL at the lift.
var _burst_at := -1.0
var _burst_clear := -1.0


func _test_tick() -> void:
	if _test == "bus_clingers":
		_test_bus_clingers()
		return
	if not _test.begins_with("ff_") and _test != "collateral":
		return
	if m.mission_t < 25.0 or Game.allies == null or not m.player.alive or m.player.phase != "mech":
		return
	if m.mission_t - _tf_t < 0.05:
		return
	if _test == "ff_burst" and _burst_at >= 0.0:
		return  # (warned: hold fire for good)
	if _test == "ff_incidental":
		if _inc_t0 < 0.0:
			var tu = _test_target()
			if not _in_combat(Net.my_slot) or tu == null or tu.pos.distance_to(m.player.pos) > 1500.0:
				return
			_inc_t0 = m.mission_t
			LogBatch.out("MISCONDUCT TEST in combat at %.1f s: strays at +%s s" % [m.mission_t, str(INC_SPRAYS)])
		var el: float = m.mission_t - _inc_t0
		var spraying := false
		for sp in INC_SPRAYS:
			if el >= float(sp[0]) and el < float(sp[0]) + float(sp[1]):
				spraying = true
		if not spraying:
			return
	_tf_t = m.mission_t
	if fmod(m.mission_t, 5.0) < 0.06:
		_tf_u = null  # (every 5 s: the nearest again, the mission moves on)
	if _tf_u == null or not _tf_u.alive or (_test == "collateral" and not _beta_near(_tf_u.pos)) or (_test != "collateral" and _beta_near(_tf_u.pos)):
		_tf_u = _test_target()
		if _tf_u == null:
			return
		LogBatch.out("MISCONDUCT TEST target: %s (%s) at %.0f m%s" % [_tf_u.slot, _category(_tf_u), _tf_u.pos.distance_to(m.player.pos),
			", BETA near" if _beta_near(_tf_u.pos) else ""])
	var from: Vector3 = m.player.pos + Vector3(0, 14, 0)
	var to: Vector3 = _tf_u.pos + Vector3(0, 1.5, 0)
	if from.distance_to(to) > 1800.0:
		return  # (out of reach: wait till the mission brings them closer)
	var v := (to - from).normalized() * Weapons.BULLET_SPEED
	m.weapons._spawn(from, v, 1.0, 0.0, 1.0, true, m.player.slot)


## --conduct-test=bus_clingers (the Developer's 0.6.7 report #8, "can't shoot tanks off the buses"): from
## 30 s, Tank-class put on an evacuation bus (Swarm.test_latch_unit), my real rounds fired at each where it
## clings (Allies.clinger_points -> Game.clingers): every one must die and come off; then three strays into
## the bus with nothing on it must count as friendly fire (the score up, rounds booked). BUS CLINGERS PASS / FAIL.
var _bc := {}


func _test_bus_clingers() -> void:
	if m.mission_t < 30.0 or Game.allies == null or Game.swarm == null:
		return
	if _bc.is_empty():
		var bus = null
		var bd := INF
		for u in Game.allies.vehicles:
			if u != null and u.alive and String(u.type) == "bus":
				var d: float = u.pos.distance_to(m.player.pos)
				if d < bd:
					bd = d
					bus = u
		if bus == null:
			return
		if Game.swarm.count_tanks_near(bus.sim_pos, 2500.0, 4) < (4 if m.mission_t < 240.0 else 1):
			return  # (not enough Tank-class near it yet: the next frame)
		var got: int = Game.swarm.test_latch_unit(bus, 4, 2500.0)
		if got <= 0:
			return
		_bc = {"u": bus, "t": m.mission_t, "list": (Game.swarm.latched.get(bus.slot, []) as Array).duplicate(), "shots": 0, "fire_t": 0.0, "stage": "clingers"}
		var r := _rec(Net.my_slot)
		_bc["ff0"] = float(r["ff"])
		_bc["rounds0"] = int(r["civ_rounds"]) + int(r["coll_rounds"])
		LogBatch.out("BUS CLINGERS %.1f: %d Tank-class on bus %d at (%.0f, %.0f), %.0f m from me" % [m.mission_t, got, bus.slot, bus.pos.x, bus.pos.z, bd])
		return
	var u = _bc["u"]
	var el: float = m.mission_t - float(_bc["t"])
	if String(_bc["stage"]) == "clingers":
		var pts: Array = Game.clingers.filter(func(e): return int(e[0]) == int(u.slot))
		if pts.is_empty() or int(u.latched) <= 0 or el > 10.0:
			var dead := 0
			for c in _bc["list"]:
				if not bool(Swarm.balive(c)):
					dead += 1
			_bc["dead"] = dead
			_bc["left"] = int(u.latched)
			_bc["stage"] = "strays"
			_bc["t2"] = m.mission_t
			_flush()
			var r0 := _rec(Net.my_slot)
			_bc["ff_clingers"] = float(r0["ff"]) - float(_bc["ff0"])  # (the shots at the clingers themselves: none should land on the bus)
			_bc["ff0"] = float(r0["ff"])
			_bc["rounds0"] = int(r0["civ_rounds"]) + int(r0["coll_rounds"])
			LogBatch.out("BUS CLINGERS %.1f: %d rounds fired at them: %d of %d dead, %d still on the bus, the bus %s" % [m.mission_t, int(_bc["shots"]), dead, (_bc["list"] as Array).size(),
				int(u.latched), "alive" if u.alive else "DESTROYED"])
			return
		if m.mission_t - float(_bc["fire_t"]) < 0.15:
			return
		_bc["fire_t"] = m.mission_t
		var pt: Vector3 = pts[0][1]
		var side := Vector3(-sin(float(u.yaw)), 0, -cos(float(u.yaw))).cross(Vector3.UP).normalized()
		if (pt - u.pos).dot(side) < 0.0:
			side = -side  # (from the side it clings to: the round meets it before the bus)
		var from := pt + side * 12.0 + Vector3(0, 40.0, 0)  # (steep, from its side: not through the buses queued beside it)
		m.weapons._spawn(from, (pt - from).normalized() * Weapons.BULLET_SPEED, 1.0, 0.0, 1.0, true, m.player.slot)
		_bc["shots"] = int(_bc["shots"]) + 1
		return
	if String(_bc["stage"]) == "strays":
		var el2: float = m.mission_t - float(_bc["t2"])
		if el2 < 0.6 and m.mission_t - float(_bc["fire_t"]) >= 0.2 and u.alive:
			_bc["fire_t"] = m.mission_t
			var ctr: Vector3 = u.pos + Vector3(0, 1.8, 0)
			var from := ctr + Vector3(-sin(float(u.yaw)), 0, -cos(float(u.yaw))).cross(Vector3.UP).normalized() * 8.0 + Vector3(0, 40.0, 0)
			m.weapons._spawn(from, (ctr - from).normalized() * Weapons.BULLET_SPEED, 1.0, 0.0, 1.0, true, m.player.slot)
			return
		if el2 < FLUSH + 1.5:
			return
		var r := _rec(Net.my_slot)
		var ff_up := float(r["ff"]) - float(_bc["ff0"])
		var rounds_up := int(r["civ_rounds"]) + int(r["coll_rounds"]) - int(_bc["rounds0"])
		var n := (_bc["list"] as Array).size()
		var ok: bool = int(_bc["dead"]) == n and int(_bc["left"]) == 0 and int(_bc["shots"]) <= n * 2 and int(_bc["ff_clingers"]) == 0 and ff_up > 0.0 and rounds_up > 0
		LogBatch.out("BUS CLINGERS %s: %d of %d shot off dead with %d rounds (%d left on, friendly fire meanwhile +%.2f), strays into the bus: friendly fire +%.2f, %d rounds booked" % ["PASS" if ok else "FAIL",
			int(_bc["dead"]), n, int(_bc["shots"]), int(_bc["left"]), float(_bc["ff_clingers"]), ff_up, rounds_up])
		_bc["stage"] = "done"


func _test_target():
	var want := "civ" if _test == "ff_civ" else "army"
	var best = null
	var bd := INF
	for u in Game.allies.units:
		if u == null or not u.alive:
			continue
		var cat := _category(u)
		if _test != "collateral" and _test != "ff_incidental" and cat != want:
			continue
		var near := _beta_near(u.pos)
		if (_test == "collateral") != near:
			continue
		var d: float = u.pos.distance_to(m.player.pos)
		if d < bd:
			bd = d
			best = u
	return best


# --- drawing (the orders, the warnings, the lockout) -------------------------------------------

func _on_draw() -> void:
	var ci := _draw
	var f := ThemeDB.fallback_font
	var sz := ci.get_viewport_rect().size
	_banner_drawn = false
	if locked:
		_draw_lock(ci, f, sz)
		return
	if not _order.is_empty():
		var cd := maxf(float(_order["cd"]), 0.0)
		var n := int(_order["n"])
		var col := Color(1.0, 0.75, 0.2) if n < 3 else Color(1.0, 0.25, 0.18)
		if fmod(_t, 0.8) < 0.55 or n < 3:
			var r := Rect2(sz.x * 0.5 - 260, sz.y * 0.16, 520, 92)
			ci.draw_rect(r, Color(0, 0, 0, 0.6))
			ci.draw_rect(r, col, false, 2.0)
			ci.draw_string(f, Vector2(r.position.x, r.position.y + 26), Lang.t("RETURN TO THE AREA OF OPERATIONS" if n < 3 else "FINAL WARNING - RETURN NOW"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, col)
			ci.draw_string(f, Vector2(r.position.x, r.position.y + 50), Lang.t("作戦区域へ戻れ" if n < 3 else "最終警告 - 直ちに帰還せよ"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, col)
			ci.draw_string(f, Vector2(r.position.x, r.position.y + 80), Lang.t("ORDER %d OF 3      %d:%02d" % [n, int(cd) / 60, int(cd) % 60]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, Color(1, 1, 1, 0.95))
		# The way back: an arrow above the box, turned to the AO from where the machine faces.
		var p: PilotMech = m.player
		var to := Vector3(float(_order["x"]) - p.pos.x, 0, float(_order["z"]) - p.pos.z)
		if to.length() > 1.0:
			var fw := p.flat_forward()
			var a := atan2(fw.x * to.z - fw.z * to.x, fw.dot(to.normalized()))
			var c := Vector2(sz.x * 0.5, sz.y * 0.16 - 34)
			var d := Vector2(sin(a), -cos(a))
			var s := Vector2(-d.y, d.x)
			ci.draw_colored_polygon(PackedVector2Array([c + d * 24, c - d * 14 + s * 16, c - d * 6, c - d * 14 - s * 16]), col)
	if _banner_t > 0.0 and (fmod(_t, 0.5) < 0.36 or _banner_t < 3.0):
		_banner_drawn = true
		var r := Rect2(sz.x * 0.5 - 280, sz.y * 0.3, 560, 64)
		ci.draw_rect(r, Color(0, 0, 0, 0.55))
		ci.draw_rect(r, _banner_col, false, 2.0)
		ci.draw_string(f, Vector2(r.position.x, r.position.y + 28), Lang.t(_banner), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, _banner_col)
		ci.draw_string(f, Vector2(r.position.x, r.position.y + 52), Lang.t(_banner_sub), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, _banner_col)


func _draw_lock(ci: Control, f: Font, sz: Vector2) -> void:
	var a := clampf(_lock_t / 2.6, 0.0, 1.0)
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.55 * a))
	if relieved:
		return  # (the HUD's own RELIEVED OF COMMAND from here)
	var red := Color(1.0, 0.18, 0.12, 1.0 if fmod(_t, 1.0) < 0.7 else 0.55)
	var y := sz.y * 0.36
	ci.draw_string(f, Vector2(0, y), Lang.t("REMOTE LOCKOUT"), HORIZONTAL_ALIGNMENT_CENTER, sz.x, 54, red)
	ci.draw_string(f, Vector2(0, y + 40), Lang.t("COMMAND AUTHORITY   遠隔停止 - 司令部権限"), HORIZONTAL_ALIGNMENT_CENTER, sz.x, 22, red)
	if _lock_t > 2.0:
		var g := Color(0.85, 0.85, 0.8, clampf((_lock_t - 2.0) / 1.0, 0.0, 1.0))
		ci.draw_string(f, Vector2(0, y + 92), Lang.t("FLIGHT CONTROLS DISABLED  -  WEAPONS SAFED  -  DATALINK CLOSED"), HORIZONTAL_ALIGNMENT_CENTER, sz.x, 16, g)
		ci.draw_string(f, Vector2(0, y + 118), Lang.t("REMAIN IN THE COCKPIT. MILITARY POLICE ARE EN ROUTE."), HORIZONTAL_ALIGNMENT_CENTER, sz.x, 16, g)
