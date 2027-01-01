class_name StorySortie
extends Node
## A modular sortie's extras on the story sequencer (scripts/story.gd in sortie mode; the sortie is
## compiled by scripts/sortie_gen.gd, docs/sortie_modules.md). Kept apart so story.gd only calls in
## (as with story_front.gd / tutorial.gd).
##
##   cues   [t, "reveal", text]                    a rolled fact is out (the board, the ticker, WATCH)
##          [t, "barrage", allies group, place, r, s(, {keep, keep_r, adjust, shot, splash})]  a fire mission: the group's guns each lay on
##                                                 their own point within r of the place and fire for
##                                                 s seconds, then go cold ("silent"). Every shell is
##                                                 real: the Laser-class burn what they can see (one
##                                                 each per LaserNet.RECHARGE), the rest land.
##          [t, "al_rounds", place, r, n, delay]   AL (chaff) rounds: n chaff clouds burst over points
##                                                 within r of the place after delay s (they block the
##                                                 Laser-class' sight lines: Chaff.blocks)
##          [t, "bombers", group, eta]             the bombers onto the group's formations (eta s to the
##                                                 first bomb); clients are sent the seed
##          [t, "hunt_done"]                       the objective is done (the mission status)
##          [t, "mark_end", letter]                the ending the RTB will close with (A/B/H/R/X)
##          [t, "end_sortie", s]                   the debrief in s seconds
##          [t, "supply_watch", on]                the recall check runs (help the line, hold the line)
##          [t, "recall_call"]                     the SL's (or CP's) "we're dry: recalled" exchange
##          [t, "sl_window"]                       the recharge window: the SL calls it (never CP; a human
##                                                 SL: a HUD cue)
##          [t, "fire_mission"]                    the story's "fire_plan" now, if the ETA watch hasn't
##                                                 called it already (the fallback: a --beat skip)
##          [t, "winddown", min s, max s]          the way home: the outcome's radio wind-down, then
##                                                 "winddown" (the until) moves on to the debrief
##          [t, "bombers_lost", group, hit s, shooter, eta s]  a strike package that never gets there
##                                                 (Bombing.start_lost): it flies in toward the group, and
##                                                 hit s from now the beams find it (shooter: a place, a
##                                                 Laser-class deep in their rear, or a group: its Laser-class
##                                                 come out (unlurk) and fire); the HUD counts eta s to a bomb
##                                                 that never falls. Every machine (the seed is the roll's)
##          [t, "unlurk", group]                   a lurking group's Laser-class real from now (Swarm.unlurk)
##          [t, "line_guns", group, s(, r)]        the corps guns on a group coming at the line: re-laid on
##                                                 its mass every LINE_GUNS_EVERY s for s seconds, check fire
##                                                 inside LINE_GUNS_DANGER m of the line's hold or the flight
##          [t, "line_marks", [[place, label, "red"|"amber"], ...] | "off"]  the line's marks on the HUD
##                                                 and the minimap (THE CAPTAIN'S WING: FROM HERE: the
##                                                 Destroyer-class charge / DON'T LET THEM REACH HERE)
##   until  "found": r                             a living Laser-class of the objective group within r
##                                                 of the lead or the player
##          "window": [group, frac]                that share of the group's Laser-class recharging
##          "lasers_dead": group                   every Laser-class of the group dead
##          "bombs_done": true                     the bombers have finished
##          "carpet_done": s                       the carpet's last bomb down s seconds ago (the herd strikes may
##                                                 still be landing: staggered 8 s a herd, 15 herds ~170 s)
##          "package_lost": s                      the lost package's last bomber hit, s seconds ago
##          "slip": {"p", "at", "to"}              the bombers slip again: once the beat's timer is down to
##                                                 "at" s, a seeded roll (p) goes to "to" (--bomb-slip=yes|no)
##          "supply": {"ok": beat, "low": beat}    the flight's supply right now: dry or bingo -> low
##          "recalled": beat                       the supply watch (or a withdrawal) recalled them
##          "winddown": true                       the wind-down is over (or skipped: R)
##
## SUPPLY (every SUPPLY_EVERY s, host): the flight's LOWEST tank (the player's, each AI wingman's
## estimate, each human's report) against BINGO = max(BINGO_MIN, propellant to reach the extraction
## point at a NOE transit + BINGO_MARGIN), JOKER = BINGO + JOKER_OVER; and the flight's rifle rounds
## (WINCHESTER: the player under PLAYER_DRY of their load, or the flight's mean under FLIGHT_DRY).
## The SL (slot 01; dead: the lowest living slot acts) calls JOKER once, then at BINGO or WINCHESTER
## the withdrawal: before the nest falls the hunt is aborted (rtb_abort: FAILURE - WITHDRAWN); after
## it, a supply watch in progress recalls them (help the line / hold the line). An AI SL calls it
## itself; a human SL gets the HUD prompt (O: CALL RTB) and the call is theirs (CP orders it after
## HUMAN_GRACE s if they don't). CP acknowledges.
##
## Multiplayer: the host runs the beats (Story._next) and sends each one it enters (Net.sortie_ev
## "beat"); clients enter it on arrival and run only the radio / HUD cues (cue_here). Reveals, the
## ending, the bombers' seed and a human SL's call travel the same way; each human reports their
## tank and rounds (Net "supply") every few seconds.

const SUPPLY_EVERY := 2.0
const BINGO_MIN := 5.0  # % of a tank: never later than this
const BINGO_MARGIN := 1.25  # x the propellant the transit to the extraction point needs
const JOKER_OVER := 5.0  # % above bingo: the heads-up
const TRANSIT_SPEED := 100.0  # m/s: the flight's NOE run home
const PLAYER_DRY := 0.06  # the player's rifle rounds: under this share of the load, dry
const FLIGHT_DRY := 0.12  # the flight's mean
const OTHERS_LOAD := 0.25  # the player dry counts only while nobody else in the flight has this share of a load
var _others_ammo := 0.0  # the best-loaded other machine of the flight (share of its load)
const HUMAN_GRACE := 45.0  # s a human SL has to make the call before CP does
const PRE_EXIT := ["start", "front", "push", "find", "arty", "kill"]
const CLIENT_CUES := ["say", "urgent", "urgent_heard", "over", "cut", "music", "music_after", "music_out", "music_cut", "music_swell", "objective",
	"reveal", "story_radio", "chaos", "interrupt", "zoom_show", "drop_queue", "lasers_known", "advisory",
	"charge_scale", "laser_hold", "hold_fire", "mark_end", "hunt_done", "end_sortie", "laser_tally", "supply_watch", "sl_window", "winddown",
	"evac_start", "evac_when", "air_raid", "evac_cam", "evac_alerts", "evac_last", "evac_bridge", "evac_ships", "evac_follow", "evac_close", "evac_abandon", "evac_net_last", "line_marks",
	"bombers_lost", "unlurk", "relief", "drift_squad", "ally_spawn", "fleet_fire", "fleet_aim", "deck_recover", "craft_run", "heavy_raise", "heavy_kill_rest", "fleet_forts",
	"heavy_go", "cat_lock", "tube_seq", "tube_sfx", "catapult", "hangar_seq"]  # (the tubes' four: docs/MP_AUDIT.md 4: THE SEAWALL's launch for a guest: its own pilot locked on the sled, the klaxon, the tannoy, the shot; each handler is the local pilot's) (heavy_go: docs/MP_AUDIT.md 3: the held Heavy Laser-class come up on a guest too, in the mission's order (HeavyLaser.idx); its charge clock stays the host's)

var s: Story
var _spawned_later := {}  # ("ally_spawn": the names already brought in)
var _breach_wait: Array = []  # (the forced breach, held till there are BETA at the wall: [its cue, mission_t it goes at whatever])
var _breach_look := 0.0
const BREACH_N := 8  # BETA at the wall for it
const BREACH_WAIT := 90.0  # s it waits at the most
var _evac_when := {}  # ("evac_when": the watch on the wall: n, k, cap, cues)
var _evac_q: Array = []  # ([mission_t, cue] its cues still to come)
var _raised: Array = []  # ("heavy_raise": the Heavy Laser-class brought up mid-mission, for "heavy_one" and "heavy_kill_rest")
var m
var mission: Dictionary
const FrontLife := preload("res://scripts/front_life.gd")
var front_life = null  # the background front (scripts/front_life.gd), when the sortie has one
var _carpet_seen := false
var facts: Array = []
var obj_group := "nest"
var hunt_done := false
var op_result := 0  # a custom mission's own ending (StoryEvents' "win" 1 / "lose" -1): it is the result, whatever the mission's own objective says
var aborted := false
var end_mark := ""
var supply_watch := false
var recalled := false
var lowest_prop := 100.0
var flight_ammo := 1.0
var player_ammo := 1.0
var bingo := BINGO_MIN
var joker := BINGO_MIN + JOKER_OVER
var reports := {}  # human slot -> [propellant, ammo frac, t]
var grade := {}
var _withdrawn := false
var cp_permit := ""  # THE RADIO WHEEL's COMMAND set: CP granted a pilot's withdrawal request ("WITHDRAWAL APPROVED BY CP: OUT OF AMMUNITION"): the debrief's reason
var _joker_said := false
var _sup_t := 0.0
var _player_load := 0
var _bombs_called := false
var _bombs_done := false
var _barrages: Array = []  # [group, until mission t]
var _al: Array = []  # [due mission t, place, r, n] (only with no guns to fire real AL rounds: Allies.fire_al)
const AL_GUNS := "battery_guns"  # the battery that fires the AL rounds (the corps' 155 mm guns)
const AL_PER_CLOUD := 2  # shells a planned cloud (the Laser-class shoot many down)
var _al_salvos := 0


## THE AL AUDIT (every automated run with an AL salvo, Story's audits at the end): every AL cloud came from a shell
## that was really fired and burst (none out of nowhere), the Laser-class engaged the shells (some shot down: beams at
## them, their clouds scattered short / off target), and where each burst. "" when no salvo was fired.
func al_report() -> String:
	var al = Game.allies
	if al == null or not is_instance_valid(al) or (_al_salvos == 0 and int(al.al_fired) == 0):
		return ""
	var bursts := int(al.al_shot) + int(al.al_through)
	var offs := PackedStringArray()
	var near_n := 0
	for e in al.al_log:
		if float(e[3]) < 400.0:
			near_n += 1
	for e in (al.al_log as Array).slice(0, 10):
		offs.append("%s %.0f m off, %.0f m up" % [e[1], float(e[3]), (e[2] as Vector3).y - Terrain.height((e[2] as Vector3).x, (e[2] as Vector3).z)])
	var ok: bool = int(al.al_fired) > 0 and int(al.al_clouds) <= bursts and bursts <= int(al.al_fired) and _al.is_empty() and (_al_salvos == 0 or int(al.al_fired) > 0)
	return "AL AUDIT %s: %d salvo(s), %d AL shells fired, %d shot down by the Laser-class (burst early), %d through to their aim, %d still flying; %d clouds formed, every one from a burst (%d within 400 m of its aim); the first: %s" % [
		"PASS" if ok else "FAIL", _al_salvos, int(al.al_fired), int(al.al_shot), int(al.al_through), int(al.al_fired) - bursts, int(al.al_clouds), near_n, ", ".join(offs)]
var _human_call_t := -1.0  # mission t the human SL's prompt went up (< 0: none)
var _why := ""
var _window_t := -100.0
var _go_call_t := -100.0
var _log := true
var _send_t := 0.0
var fire_plan := {}  # the story's "fire_plan" (the arty pick's "fire": SortieGen.compile)
var _fire_called := false
var _fire_q: Array = []  # [due mission t, cue]: the fire plan's cues, in time order
var _fire_log_t := 0.0
var _fire_shots0 := 0  # LaserNet.shots_fired when the fire mission was called (every machine draws the beams)
## REFUGEE EXTRACTION's evacuation (scripts/evac.gd), when the mission has an "evac" block.
var evac: Evac = null
var abort_stages: Array = PRE_EXIT
## THE CAPTAIN'S WING's Capt. Kurenai (scripts/sortie_captain.gd), when the mission has a "captain" block.
var captain: SortieCaptain = null
## Its second element (scripts/captain_element.gd): Two and Three sent on jobs of their own in the hold fights (host).
var cw_el: CaptainElement = null
## Its ambient chatter in the fights' quiet stretches (scripts/sortie_chatter.gd), the captain block's "chatter".
var chatter: SortieChatter = null
## SEARCH AND DESTROY's hunt (scripts/sortie_hunt.gd), when the mission has a "hunt" block.
var hunt: SortieHunt = null
## THE OTHER FLIGHT (scripts/other_wing.gd), when the roll drew it (the story's "other_wing" block).
var other: OtherWing = null
## THE RELIEF FLIGHT (scripts/relief_flight.gd): a hold beat's cue [t, "relief", post, from] (every machine).
var relief: ReliefFlight = null
## THE ORBITAL DIVERS (scripts/orbital_divers.gd): the mission's "reinforce": both elements cut to pieces, four UN aces come down.
var divers: OrbitalDivers = null
var fight: TsfFight = null  # (THE TSF FIGHT: the mission's "tsf_fight", hostile TSFs: scripts/tsf_fight.gd)
var drift: DriftAmbush = null  # (OPERATION: BEACHHEAD's drift ambush: SHIDEN Flight lost in the cavern, then the Alpha Tank-class)
## THE NEW STRAINS (scripts/strain_watch.gd): when the roll drew a Heavy Laser-class or a Fort-class (every machine).
var strains: StrainWatch = null
## THE WAVE DIRECTOR (scripts/wave_director.gd): a mission whose story has a "director" block (LASERJAGD (NEW)); host.
var director: WaveDirector = null


func setup(story: Story, p_mission: Dictionary) -> void:
	s = story
	m = story.m
	mission = p_mission
	facts = mission.get("sortie_facts", [])
	obj_group = String(story.data.get("objective_group", "nest"))
	Game.sortie_revealed = []
	Game.sortie_revealed_key = SortieGen.reveal_key(Game.mission_id)
	for f in facts:
		if String(f.get("when", "")) == "brief":
			_reveal(String(f["en"]), false)
	_player_load = _player_rounds()
	abort_stages = mission.get("sortie_abort_stages", PRE_EXIT)
	fire_plan = story.data.get("fire_plan", {})
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nest-dead-at="):
			_nest_dead_at = float(a.get_slice("=", 1))
		elif a.begins_with("--hold-pace-log"):
			_hp_log = true
	if mission.has("sortie_prop_start"):
		# (a start already in the air a while: ON STATION's tank isn't full)
		var pv := float(mission["sortie_prop_start"])
		s.p.propellant = minf(s.p.propellant, pv)
		for w in Game.wing:
			if w is Wingman:
				w.propellant = minf(w.propellant, pv)
	if mission.has("evac"):
		evac = Evac.new()
		m.world_root.add_child(evac)
		evac.setup(story, mission["evac"])
	if not (mission.get("heavy_lasers", []) as Array).is_empty() or not (mission.get("forts", []) as Array).is_empty():
		strains = StrainWatch.new()
		m.world_root.add_child(strains)
		strains.setup(story)
	if mission.has("hunt"):
		hunt = SortieHunt.new()
		hunt.setup(self, mission["hunt"])
	if mission.has("captain"):
		captain = SortieCaptain.new()
		captain.setup(self, mission["captain"])
		cw_el = CaptainElement.new()
		cw_el.setup(self)
		if mission["captain"].has("chatter"):
			chatter = SortieChatter.new()
			chatter.setup(self, mission["captain"]["chatter"])
	if m.bombing != null:
		m.bombing.bombs_away.connect(_on_bombs_away)
		m.bombing.stream_overhead.connect(_on_stream_overhead)
		m.bombing.finished.connect(func(): _bombs_done = true)
		m.bombing.finished.connect(_on_bombs_finished)
		m.bombing.carpet_rank.connect(_on_carpet_rank)
		m.bombing.carpet_most.connect(_on_carpet_most)
		m.bombing.package_hit.connect(_on_package_hit)
	if mission.has("front_life") and not ("--no-frontlife" in OS.get_cmdline_user_args()):
		front_life = FrontLife.new()
		m.world_root.add_child(front_life)
		front_life.setup(story, mission["front_life"], mission.get("wave_line", {}))
	Net.sortie_ev.connect(_on_net)
	# The broad front's dormant sections promoted / let go on the host (Swarm._line_watch): the clients the same.
	m.swarm.line_section.connect(func(bi: int, awake: bool):
		if authority() and Net.online():
			Net.send_sortie_ev("line", {"b": bi, "on": awake}))
	for w in Game.wing:
		if w is Wingman:
			w.died.connect(func(sl_, why): print("SORTIE %.1f wingman %02d KIA: %s (stage %s, beat %s)" % [m.mission_t, sl_, why, s.beat.get("stage", "?"), s.beat.get("id", "?")]))
	if _log:
		var r: Dictionary = mission.get("sortie_roll", {})
		LogBatch.out("SORTIE run: %s (seed %d, tier %s, grade %s, threat %d, nest site %d, nest groups %d, other flight %s)" % [SortieGen.picks_string(r), int(r.get("seed", 0)),
			r.get("tier", "?"), r.get("grade", "-"), int(r.get("threat", 0)), int(r.get("subs", {}).get("nest_site", -1)), int(r.get("subs", {}).get("nest_groups", 3)),
			"on" if story.data.has("other_wing") else "off"])
	if story.data.has("director"):
		director = WaveDirector.new()
		director.setup(story, self, story.data["director"])
	if story.data.has("tsf_fight"):
		fight = TsfFight.new()
		fight.name = "TsfFight"
		add_child(fight)
		fight.setup(story, self, story.data["tsf_fight"])
	if story.data.has("other_wing"):
		other = OtherWing.new()
		other.name = "OtherWing"
		add_child(other)
		other.setup(story, self, story.data["other_wing"])
	_prewarm_relief()
	_prewarm_allies_later()
	if String((mission.get("reinforce", {}) as Dictionary).get("kind", "")) == "orbital":
		divers = OrbitalDivers.new()
		divers.name = "OrbitalDivers"
		add_child(divers)
		divers.setup(story, self, mission["reinforce"])


var _later_keep: Array = []  # (the later groups' sounds, held from the load to their cue)


## The mission's "allies_later" mech groups built once now (Allies.prewarm_mechs). --nomechwarm: off (A/B).
func _prewarm_allies_later() -> void:
	if Game.allies == null or "--nomechwarm" in OS.get_cmdline_user_args():
		return
	var t0 := Time.get_ticks_usec()
	for later in (mission.get("allies_later", {}) as Dictionary).values():
		_later_keep.append_array(Game.allies.prewarm_mechs(later))
	if mission.has("landing_craft") and ResourceLoader.exists(LandingCraft.GLB):
		_later_keep.append(load(Game.army_model(LandingCraft.GLB)))  # (BEACHHEAD's first craft_run read it from disk on the cue's frame: ~20 ms, perf sweep 2026-11-13)
	if _log and not _later_keep.is_empty():
		LogBatch.out("SORTIE later mech groups built in the load: %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))


## A beat here cues a relief flight ("relief"): its livery's Type-89 built now, in the load, not on its spawn's frame
## (ReliefFlight.prewarm).
func _prewarm_relief() -> void:
	for bt in s.data.get("beats", []):
		for q in (bt as Dictionary).get("cues", []):
			if q is Array and q.size() > 1 and String(q[1]) == "relief":
				var rc := ReliefFlight.cfg_of(String(mission.get("sortie_type", mission.get("sortie_roll", {}).get("type", ""))))
				if not rc.is_empty():
					ReliefFlight.prewarm(rc)
					ReliefFlight.prewarm_members(m, self)  # (its pilots drawn now, not on the cue's frame)
				return


## Tests / captures (--lasers-down, with --beat=exit_bomb): every Laser-class dead as the bombers
## are called, as if the hunt had been flown (the carpet needs them all down).
func _test_lasers_down() -> void:
	var n := 0
	for c in m.swarm.lasers:
		if Swarm.balive(c):
			m.swarm.hit(c, 99999.0, Vector3.ZERO)
			n += 1
	hunt_done = true  # (as if the hunt had been flown: the debrief's grade is the bombing's, not a withdrawal)
	LogBatch.out("SORTIE %.1f --lasers-down: %d Laser-class killed for the test" % [m.mission_t, n])


## The carpet's first bombs on a rank of the broad front (every machine): the lead puts the optics
## on it (the zoom inset) once, so the flight sees what their Laser-class kills bought.
func _on_carpet_rank(at: Vector3) -> void:
	if _carpet_seen:
		return
	_carpet_seen = true
	if _log:
		LogBatch.out("SORTIE %.1f the carpet's on the front at (%.0f, %.0f): the inset" % [m.mission_t, at.x, at.z])
	s._zoom_show([0.0, "zoom_show", [at.x, at.z], 6.0, 8.0])
	_payoff_say("st_sj_ln_valley")  # (the line watching the valley go up)


## (the strike lead's "good hits", once most of the carpet's down: Bombing.carpet_most; at the end if it never came)
var _hits_said := false


func _on_carpet_most() -> void:
	if _carpet_on and not _hits_said:
		_hits_said = true
		_payoff_say("st_sj_bl_hits")


func _on_bombs_finished() -> void:
	if front_life != null:
		front_life.wind_down()
	if _carpet_on and not _hits_said:
		_hits_said = true
		_payoff_say("st_sj_bl_hits")  # (the strike lead: good hits the length of the valley)
	if _log and m.bombing != null:
		LogBatch.out("SORTIE %.1f the bombing run is over: the carpet %d bombs, %d BETA gone with it" % [m.mission_t, m.bombing.carpet_bombs, m.bombing.carpet_kills])


## --- The payoff's radio (the Developer 2026-10-19: the bomber lead, CP clearing the run, danger close if
## you're still forward, the impact chatter, the wing's relief). The check-in and the clearance are the exit
## beats' own cues; these follow the run itself, on every machine, through the story's queue (never over an
## order or CP: Radio.command) and dropped if they go stale (12 s). Danger close is this machine's own pilot:
## caught beyond the extraction point (the carpet's "safe") with the carpet coming, CP's urgent call (once, and
## once more if they're still there when it lands) and the HUD's line.
var _carpet_on := false
var _danger_n := 0
var _away_said := false


func _payoff_say(id: String) -> void:
	if m.radio == null or not m.radio.EVENTS.has(id):
		return
	s._queue.append([m.mission_t, id, false, m.mission_t + 12.0])


## The carpet's stream about to pass over (Bombing.stream_overhead, LJ round 3 report #6: "did bombers
## arrive? I didn't see them flying"): the drone of the heavies swells over the flight and the strike lead
## says they're crossing, so it can't be missed wherever the withdrawal has got to.
func _on_stream_overhead() -> void:
	if m.sfx != null:
		m.sfx.play("bomber_flyover", -2.0, 0.02)
	_payoff_say("st_sj_bl_over")
	if _log:
		LogBatch.out("SORTIE %.1f the bomber stream overhead: the drone and the strike lead's call" % m.mission_t)


func _on_bombs_away() -> void:
	if not _away_said:
		_away_said = true
		_payoff_say("st_sj_bl_away")


func _danger_tick() -> void:
	if not _carpet_on or m.bombing == null or m.bombing.is_done() or _danger_n >= 2 or not s.p.alive:
		return
	var b = m.bombing
	if not b._beyond_safe(s.p.pos) or s.p.agl >= Bombing.SAFE_AGL:
		m.hud.bomb_go_text = ""
		return
	var first_blast := INF
	for d in b._carpet:
		if not d["done"]:
			first_blast = minf(first_blast, float(d["imp_t"]))
	var to_go: float = first_blast - b._c_late - b.t  # (CP's call as early as with every row laid: Bombing._c_late)
	m.hud.bomb_go_text = "DANGER CLOSE - SOUTH OF THE EXTRACTION POINT, NOW"
	var beyond: float = (s.p.pos - b._c_safe).dot(b._c_dir)
	# (only when they won't make it out at the flight's pace (120 m/s, with 8 s to spare): a flight already
	# withdrawing past it isn't told to, over the SL's own order)
	var late := beyond / 120.0 > to_go - 8.0
	if (_danger_n == 0 and to_go < 28.0 and late) or (_danger_n == 1 and to_go < 2.0):
		_danger_n += 1
		s._cue([0.0, "urgent", "st_sj_cp_danger"])
		if _log:
			LogBatch.out("SORTIE %.1f DANGER CLOSE: this machine's pilot is %.0f m beyond the extraction point, %.0f s to the carpet" % [m.mission_t,
				(s.p.pos - b._c_safe).dot(b._c_dir), to_go])


## Does this machine run the beats (the host, or solo)?
func authority() -> bool:
	return Net.is_host()


## Can this cue run here? Everything on the host; on a client only what's its own (the radio, the
## HUD, the music): the host's world (BETA, wingmen, guns, bombers) reaches it over the network.
func cue_here(what: String) -> bool:
	return authority() or what in CLIENT_CUES


## The story entered a beat (host: tell the clients).
func on_enter(id: String) -> void:
	_breach_wait = []
	_evac_when = {}  # (a beat on before the wall failed: that beat has its own order)
	for t in s.beat.get("reveal", []):
		_reveal(String(t))
	if captain != null:
		captain.on_enter(id)
	if hunt != null:
		hunt.on_enter(id)
	if hunt != null and bool(s.beat.get("hunt", false)):
		hunt.start()  # (the first hunt beat: the clock and the reports start)
	if authority() and Net.online():
		Net.send_sortie_ev("beat", {"id": id})
	if _log:
		LogBatch.out("SORTIE %.1f stage %s beat %s" % [m.mission_t, s.beat.get("stage", "?"), id])


# --- cues ---

func cue(c: Array) -> bool:
	match String(c[1]):
		"reveal":
			_reveal(String(c[2]))
		"relief":
			# [t, "relief", post, from(, profile)]: a relief flight's on its way to the post, in from `from`'s side
			# (scripts/relief_flight.gd; data/sorties/<type>/relief.json per grade, a profile's keys over it: a
			# timed hold's). Every machine.
			if relief == null:
				var rc := ReliefFlight.cfg_of(String(mission.get("sortie_type", mission.get("sortie_roll", {}).get("type", ""))))
				if not rc.is_empty():
					relief = ReliefFlight.new()
					relief.name = "ReliefFlight"
					add_child(relief)
					relief.setup(s, self, rc, s.pt(c[2]), s.pt(c[3]) if c.size() > 3 else s.pt(c[2]), String(c[4]) if c.size() > 4 else "")
		"drift_squad":
			# [t, "drift_squad"]: THE DRIFT AMBUSH (scripts/drift_ambush.gd): SHIDEN Flight into the drift, lost there, then
			# the Alpha Tank-class when the flight goes in after them. Every machine (the host flies them). Once.
			if drift == null and DriftCavern.on:
				drift = DriftAmbush.new()
				drift.name = "DriftAmbush"
				add_child(drift)
				drift.setup(s, self)
		"barrage":
			_barrage(String(c[2]), s.pt(c[3]), float(c[4]), float(c[5]), c[6] if c.size() > 6 and c[6] is Dictionary else {})
		"al_rounds":
			# THE AL SHELLS (Allies.fire_al; the Developer 2026-10-26, "the AL chaff appears without the rounds being
			# fired"): the guns fire real AL rounds now, AL_PER_CLOUD a planned cloud (the Laser-class shoot many down),
			# and the clouds are wherever they really burst: over the group, or short and scattered. Only with no guns
			# to fire them (a zone without the battery) the old clouds after `delay`.
			if authority():
				var laid := 0
				if Game.allies != null:
					laid = Game.allies.fire_al(AL_GUNS, s.pt(c[2]), float(c[3]), int(c[4]) * AL_PER_CLOUD + 2)
				if laid > 0:
					_al_salvos += 1
					if _log:
						var ap := s.pt(c[2])
						LogBatch.out("SORTIE %.1f AL rounds: %d shells from %s onto (%.0f, %.0f) r %.0f (the clouds are where they burst)" % [m.mission_t, laid, AL_GUNS, ap.x, ap.z, float(c[3])])
				else:
					_al.append([m.mission_t + (float(c[5]) if c.size() > 5 else 0.0), s.pt(c[2]), float(c[3]), int(c[4])])
		"bombers":
			if authority() and not _bombs_called:
				var seed := randi()
				var dbg := DebugScenes.story_cfg()  # (a debug scene starting at a bombing beat: the hunt as flown)
				if "--lasers-down" in OS.get_cmdline_user_args() or "--bomb-run" in OS.get_cmdline_user_args() or (not dbg.is_empty() and String(dbg.get("beat", "")) == String(s.beat.get("id", ""))):
					_test_lasers_down()
				var carpet: bool = m.swarm.lasers_alive() == 0  # (the host's word: the clients' Laser-class are puppets)
				var eta := float(c[3])
				if "--bomb-run" in OS.get_cmdline_user_args() or (not dbg.is_empty() and String(dbg.get("beat", "")) == String(s.beat.get("id", ""))):
					eta = minf(eta, 20.0)  # (--bomb-run / a bombing debug scene: the payoff straight away, for a look: a short capture)
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--bomb-eta="):
						eta = float(a.substr(11))  # (tests / captures: the bombers sooner)
				call_bombers(seed, String(c[2]), eta, carpet)
				if Net.online():
					Net.send_sortie_ev("bombers", {"seed": seed, "group": String(c[2]), "eta": eta, "carpet": carpet})
		"hunt_done":
			hunt_done = true
			_drop_counts()  # (a count still waiting is stale: the last one is dead)
			# The hunt's own talk still waiting (CP's "kill the Laser-class" order, "where are they?",
			# "there's more") is stale now too: drop it so the sky-open calls come next, not after it.
			var keep: Array = []
			for q in s._queue:
				var qid := String(q[1])
				if not (qid.begins_with("st_sj_cp_kill") or qid.begins_with("st_sj_cp_firemission") or qid.begins_with("st_sj_fd_") or qid in ["st_sj_02_where", "st_sj_03_more", "st_sj_03_beams"]):
					keep.append(q)
			s._queue = keep
			_fire_q = _fire_q.filter(func(q): return not (String(q[1][1]) in ["say", "urgent", "zoom_show"]))  # (the plan's calls still to come: about a wave that's gone)
			_support_stop("the nest is down")
			var ch = s.ceil_holo_ref()
			if ch != null:
				ch.open_sky()  # (the ceiling hologram lifts away: the sky is open)
			# (the ceiling itself is LaserNet's, from the living Laser-class only: it lifts with the last
			# of the job's, or falls back to the survivors'. Logged now and SKY_LOG_AFTER s on: SKY lines)
			_sky_log("the job's Laser-class down")
			_sky_t = m.mission_t + SKY_LOG_AFTER
		"mark_end":
			end_mark = String(c[2])
		"end_sortie":
			_end(float(c[2]) if c.size() > 2 else 8.0)
		"supply_watch":
			supply_watch = bool(c[2])
			if supply_watch:
				recalled = false
		"recall_call":
			_recall_lines("winchester" if flight_ammo < FLIGHT_DRY or player_ammo < PLAYER_DRY else "bingo")
		"laser_tally":
			pass  # (the story's own HUD counts the Laser-class: LASER n)
		"nest_support":
			_nest_support_start()
		"sl_window":
			# (the arty beat's dash: "They're recharging! NOW!" only when they are: a quarter of the
			# group cycling. The dash on a spent barrage or under the AL clouds goes without it: the
			# kill beat's "Jump mode, in we go!" follows at once)
			# (the Developer's LASERJAGD notes 2026-10-21 #4, "recharging bark out of sync": the barrage had landed half a
			# minute before the flight got there and burned nothing; the Laser-class were cycling from other shots, so
			# the call came out of nowhere. Only when the sky drew their fire within the recharge: LaserNet.sky_shot_t)
			var st: Array = m.lasers.nest_state(int(s.groups.get(obj_group, -1)))
			var fresh: bool = m.lasers.now - float(m.lasers.sky_shot_t) < float(m.lasers.recharge)
			if int(st[0]) > 0 and float(st[1]) / float(st[0]) >= 0.25 and fresh:
				sl_window()
			elif _log:
				LogBatch.out("SORTIE %.1f the dash: %d of %d Laser-class recharging (the sky's last beam %.0f s ago): no window to call" % [m.mission_t, int(st[1]), int(st[0]), m.lasers.now - float(m.lasers.sky_shot_t)])
		"fire_mission":
			if authority():
				_fire("the arty beat (no ETA call before it)")
		"winddown":
			_winddown_start(float(c[2]) if c.size() > 2 else WD_MIN, float(c[3]) if c.size() > 3 else WD_MAX)
		"ally_spawn":
			# [t, "ally_spawn", name]: the mission's "allies_later"[name] groups come in now (THE LANDING FORCE, OPERATION:
			# BEACHHEAD: each wave of vehicles off the landing craft, driving up off the strand). On EVERY machine at the same
			# beat, in the same order, so the units' ids match everywhere (as spawn_mission's at the start); once per name.
			if Game.allies != null and not _spawned_later.has(String(c[2])):
				_spawned_later[String(c[2])] = true
				var later: Array = (mission.get("allies_later", {}) as Dictionary).get(String(c[2]), [])
				var t0 := Time.get_ticks_usec()
				for spec in later:
					if spec is Dictionary:
						Game.allies.spawn_group(spec)
				if _log:
					LogBatch.out("SORTIE %.1f allies ashore: %s (%d groups, %.0f ms)" % [m.mission_t, c[2], later.size(), (Time.get_ticks_usec() - t0) / 1000.0])
		"craft_run":
			# [t, "craft_run", wave]: the wave's LANDING CRAFT run in from the fleet, ground, drop their ramps, and the mission's
			# "allies_later"[wave] groups drive off them (scripts/landing_craft.gd, the mission's "landing_craft" block). Every
			# machine; the vehicles spawn at the cue + eta + the ramp's drop, in craft order, so the ids match. Once per wave
			# (and an ally_spawn of the same wave after it does nothing).
			if not _spawned_later.has(String(c[2])):
				_spawned_later[String(c[2])] = true
				LandingCraft.run(m, mission, String(c[2]))
		"heavy_raise":
			# [t, "heavy_raise", [{"x", "z", "first", "fort": [x, z] | null}, ...]]: Heavy Laser-class (each with its Fort-class
			# guard) come up mid-mission, out of the BETA's drifts far off (OPERATION: BEACHHEAD, the Developer 2026-11-05: "then a
			# ship gets hit and its the heavy laser, a small group has appeared with a fort / forts escort, maybe like 3 groups");
			# every machine, in list order (the Net ids match). Once; [t, "heavy_raise", [...], true]: more of them, each time (THE
			# SEAWALL's surge). An entry's "wall": true burns THE SEAWALL first, "rise": s it takes to come up out of the surf.
			if (_raised.is_empty() or (c.size() > 3 and bool(c[3]))) and c.size() > 2 and c[2] is Array:
				var t0 := Time.get_ticks_usec()
				_raised.append_array(m.spawn_heavy_late(c[2]))
				if _log:
					LogBatch.out("SORTIE %.1f heavy_raise: %d Heavy Laser-class up in %.0f ms" % [m.mission_t, _raised.size(), (Time.get_ticks_usec() - t0) / 1000.0])
		"heavy_kill_rest":
			# [t, "heavy_kill_rest", why]: the raised ones still standing killed off screen (the other flight / the fleet's
			# guns got them), the host's: their deaths go out as usual
			for hl in _raised:
				if is_instance_valid(hl) and hl.state != "dead" and HeavyLaser.authority():
					hl._take(99999.0, true)
			if c.size() > 2 and String(c[2]) != "":
				m.hud.toast(String(c[2]), 5.0)
		"fleet_fire":
			# [t, "fleet_fire", on]: the fleet's battleships shell the story's "fleet" "bombard" points, or cease fire
			# (scripts/zone_fleet.gd; every machine: the shells are drawn everywhere, their kills the host's). No fleet: nothing.
			ZoneFleet.fire(bool(c[2]) if c.size() > 2 else true)
		"fleet_aim":
			# [t, "fleet_aim", [[x, z], ...]]: the battleships' guns lifted onto new points as the push moves inland (the
			# plain ahead of the beachhead, the apron, the gate's approaches); checked off our own (ZoneFleet._danger)
			# [t, "fleet_aim", "forts", [x, z], r]: on the Fort-class standing within r m of there (awake or not), each where
			# it is now (repeat the cue as they walk; none: the guns stay where they were). The Developer 2026-11-05: "ship
			# artillery can start shifting targets to the fort class once the main thinning out is done to help out"
			if c.size() > 2 and c[2] is String and String(c[2]) == "forts":
				var fc: Array = c[3] if c.size() > 3 and c[3] is Array else [0.0, 0.0]
				var fr := float(c[4]) if c.size() > 4 else 4000.0
				var fp: Array = []
				for f in FortClass.all:
					if is_instance_valid(f) and not f.dead and Vector2(f.pos.x - float(fc[0]), f.pos.z - float(fc[1])).length() < fr:
						fp.append([f.pos.x, f.pos.z])
				if not fp.is_empty():
					ZoneFleet.aim(fp)
			else:
				ZoneFleet.aim(c[2] if c.size() > 2 and c[2] is Array else [])
		"ally_rearm":
			# [t, "ally_rearm", allies group]: its units' guns back to full (Allies.rearm; host)
			if authority() and Game.allies != null:
				var rn: int = Game.allies.rearm(String(c[2]))
				if _log:
					LogBatch.out("SORTIE %.1f allies %s rearmed: %d units" % [m.mission_t, c[2], rn])
		"fleet_forts":
			# [t, "fleet_forts", [x, z], r, share]: a share of the battleships' salvos on the live Fort-class within r m of there,
			# wherever they are as each is laid (ZoneFleet.aim_forts; r 0 off). They miss a lot and the Laser-class burn some.
			ZoneFleet.aim_forts(c[2] if c.size() > 2 and c[2] is Array else [0, 0], float(c[3]) if c.size() > 3 else 0.0, float(c[4]) if c.size() > 4 else 0.5)
		"ally_order":
			# [t, "ally_order", allies group, what ("hold" / "advance" / "retreat" / "silent"...), place?]
			# (host: the units are Allies', the clients see them move)
			if authority() and Game.allies != null:
				Game.allies.order(String(c[2]), String(c[3]), c[4] if c.size() > 4 else null)
				if _log:
					LogBatch.out("SORTIE %.1f allies %s: %s %s" % [m.mission_t, c[2], c[3], str(c[4]) if c.size() > 4 else ""])
		"bombers_lost":
			var dbg2 := DebugScenes.story_cfg()  # (a debug scene starting here: the hunt as flown)
			if authority() and (("--bomb-run" in OS.get_cmdline_user_args()) or (not dbg2.is_empty() and String(dbg2.get("beat", "")) == String(s.beat.get("id", "")))):
				_test_lasers_down()
			lose_bombers(String(c[2]), float(c[3]), c[4], float(c[5]) if c.size() > 5 else float(c[3]) + 25.0)
		"unlurk":
			var nl: int = m.swarm.unlurk(int(s.groups.get(String(c[2]), -1)))
			if Game.lasers != null:
				for b in m.swarm.nest_blobs(int(s.groups.get(String(c[2]), -1))):
					Game.lasers.confirm_blob(m.swarm.blobs.find(b), "fired")  # (it fired on the bombers: on the ceiling now)
					Game.lasers.reveal_blob(m.swarm.blobs.find(b), "fired")  # (reveal on fire: on the HUD too)
			if _log:
				LogBatch.out("SORTIE %.1f %s comes out: %d Laser-class nobody knew of" % [m.mission_t, c[2], nl])
		"line_guns":
			if authority():
				_line_guns.append({"group": String(c[2]), "until": m.mission_t + float(c[3]), "r": float(c[4]) if c.size() > 4 else 160.0, "next": 0.0, "cold": false})
				if _log:
					LogBatch.out("SORTIE %.1f the line's guns on %s for %.0f s" % [m.mission_t, c[2], float(c[3])])
		"battery_watch":
			# [t, "battery_watch", allies group, s(, r, every s, s a mission, m off the flight)]: that battery fires
			# on whatever's coming (_battery_tick)
			if authority():
				var ev: float = float(c[5]) if c.size() > 5 else LINE_GUNS_EVERY
				_bwatch.append({"group": String(c[2]), "until": m.mission_t + float(c[3]), "r": float(c[4]) if c.size() > 4 else 180.0, "next": 0.0, "cold": true,
					"every": ev, "secs": float(c[6]) if c.size() > 6 else ev + 2.0, "clear": float(c[7]) if c.size() > 7 else LINE_GUNS_DANGER})
				if _log:
					LogBatch.out("SORTIE %.1f the battery %s fires on what's coming for %.0f s" % [m.mission_t, c[2], float(c[3])])
		"rolled":
			# [t, "rolled", sub, cue...]: the cue after the sub-roll's name runs only if that sub-roll came up (REFUGEE (NEW)'s
			# Laser-class group: its wake and advance)
			if bool((mission.get("sortie_roll", {}).get("subs", {}) as Dictionary).get(String(c[2]), false)):
				s._cue([c[0]] + c.slice(3))
		"hangar_seq":
			# [t, "hangar_seq", mode]: THE SEAWALL's box hangar's sequence (SeawallHangar.set_seq: 1 the alarm, the deflectors up; 2 move
			# up, the deflectors down; 3 the clearance, up again; 4 after). Every machine's own hangar. No formation lock in the hall.
			SeawallHangar.set_seq(int(c[2]))
			if int(c[2]) == 1:
				m.formation.allowed = false
				_hangar_form = true
		"hangar_first":
			# [t, "hangar_first"]: the first four on the plates (the other flight's AI) shot out of the mouth. The host's.
			if SeawallHangar.current != null:
				SeawallHangar.current.fire_first()
		"hangar_walk":
			# [t, "hangar_walk"]: the flight's AI walk up their lanes onto the plates (after the order's been said: OrderPace). The host's.
			if SeawallHangar.current != null:
				SeawallHangar.current.walk_up()
		"tube_seq":
			# [t, "tube_seq", mode]: THE SEAWALL's launch tubes' sequence (SeawallSite.tube_seq: 1 the alarm, 2 the launch, 3 after)
			SeawallSite.tube_seq(int(c[2]))
		"tube_sfx":
			# [t, "tube_sfx", sound, dB, jolt]: a sound of the tubes' sequence heard in the cockpit (the operator over the tannoy,
			# the clamps, the catapult charging): one voice of its own, no pitch wobble; jolt: the cockpit shaken with it
			if not m.sfx.play_single(String(c[2]), float(c[3]) if c.size() > 3 else 0.0, 0.0):
				m.sfx.play(String(c[2]), float(c[3]) if c.size() > 3 else 0.0, 0.0)  # (its voice still sounding: the second clamp, a beat after the first)
			if c.size() > 4 and s.p != null:
				s.p.jolt.emit(float(c[4]))
		"catapult":
			# [t, "catapult", m/s]: THE SEAWALL's launch gallery (the Developer 2026-11-03: "cockpit only, will be cool as you get
			# catapulted out of the side of the mountain"): the player's TSF thrown out along its facing at that speed, into
			# NOE, the cockpit slammed, the catapult's roar (audio/sfx/catapult_launch). Every machine its own pilot.
			# (v2, the launch tubes, 2026-11-05: "nice long run": in a tube, the shuttle runs it down its bore's rail from
			# where it stands, CAT_A m/s/s up to that speed, and lets it go past the portal: _cat_tick)
			var cp: PilotMech = s.p
			if SeawallSite.hangar:
				# (THE BOX HANGAR: a machine on its plates is run down the rails and let go at the mouth; one that isn't stays where
				# it is, its pilot's own, and goes by itself when it steps on: _hangar_tick. The host fires the flight's AI too.)
				SeawallHangar.flight_gone = true
				if authority() and SeawallHangar.current != null:
					SeawallHangar.current.fire_flight()
				if cp != null and cp.alive and _cat_lock != Vector3.INF:
					_hangar_fire(float(c[2]))
				elif _log:
					LogBatch.out("SORTIE %.1f catapult: the player isn't on the plates (%.0f m in): left to step on or fly out" % [m.mission_t, SeawallHangar.dl(cp.pos).x if cp != null else -1.0])
				return true
			# (the Developer's playtest 2026-11-28 #3: "third person needs to be constrained during launch ... just behind the TSF slightly
			# overhead until we clear the tubes": THE TUBE'S VIEW holds through the run now, no longer back in the seat for the shot;
			# _cat_tick lets it go past the mouth, and puts the seat back then if it was the sled that put the view out)
			if cp != null and cp.alive and SeawallSite.tunnel_at(cp.pos.x, cp.pos.z, cp.pos.y) > -INF:
				var o := SeawallSite.tube_o
				var r := Vector2(cp.pos.x - o.x, cp.pos.z - o.z)
				var row := SeawallSite.tube_row(cp.pos.y)
				_cat = {"sp": 0.0, "v": float(c[2]), "d": r.dot(SeawallSite.tube_in), "l": r.dot(SeawallSite.tube_lat), "row": row, "floor": o.y + SeawallSite.TUBE_ROW_DY * row}
				SeawallSite.tube_seq(2)
				cp.grounded = false
				cp.set_noe(true)
				cp.assist = false  # (#4, 2026-11-28: "launch us without terrain follow on since it makes us try to hug the floor")
				cp.cruise = 1.0
				cp.jolt.emit(1.2)
				m.sfx.play("catapult_launch", 2.0, 0.0)
				if _log:
					LogBatch.out("SORTIE %.1f catapult: the player's run down the tube from %.0f m in" % [m.mission_t, float(_cat["d"])])
			elif cp != null and cp.alive:
				cp.grounded = false
				cp.set_noe(true)
				cp.assist = false
				cp.pos.y += 1.0
				cp.vel = cp.flat_forward() * float(c[2]) + Vector3(0.0, 3.0, 0.0)
				cp.cruise = 1.0
				cp.jolt.emit(1.0)
				m.sfx.play("catapult_launch", 2.0, 0.0)
				if _log:
					LogBatch.out("SORTIE %.1f catapult: the player out at %.0f m/s from (%.0f, %.0f, %.0f) (tubes at %s)" % [m.mission_t, float(c[2]), cp.pos.x, cp.pos.y, cp.pos.z, SeawallSite.tube_o])
		"fort_go":
			# [t, "fort_go"]: THE MARCH: the Fort-class (a marching one: its "goal") sets off for it (the host's; the
			# clients follow its place)
			# [t, "fort_go", line, n, carrier]: (THE SEAWALL's surge, 2026-11-04) only the next n waiting (0 or none: all), and
			# with carrier the first of them carries the Laser-class (SeawallSite.lz_carrier); without, one marching drops none.
			# (c[5] keep: march only while more than that many would still wait: the surge's carrier is never taken early)
			var went := false
			var want := int(c[3]) if c.size() > 3 else 0
			var carrier := c.size() > 4 and bool(c[4])
			if c.size() > 5:
				var waiting := 0
				for f in FortClass.all:
					if is_instance_valid(f) and f.goal != Vector3.INF and not f.dead and not f.marching:
						waiting += 1
				var allowed := waiting - int(c[5])
				want = mini(want, allowed) if want > 0 else allowed
				if want <= 0:
					want = -1  # (none may go)
			var order: Array = FortClass.all.filter(func(f): return is_instance_valid(f))
			order.sort_custom(func(a, b): return a.pos.distance_to(a.goal) < b.pos.distance_to(b.goal))  # (the nearest its goal first: THE SEAWALL's middle)
			for f in order:
				if want < 0:
					break
				if is_instance_valid(f) and f.goal != Vector3.INF and not f.dead and not f.marching:
					if f.submerged:
						# (THE SEAWALL: up out of the sea f.surf m out from where it waited, away from its goal, and in up the beach)
						var out := Vector3(f.pos.x - f.goal.x, 0.0, f.pos.z - f.goal.z).normalized()
						f.surface_at(f.pos + out * f.surf)
					f.awake = true
					f.marching = true
					if SeawallSite.current != null:
						if carrier and SeawallSite.current.lz_carrier == null:
							SeawallSite.current.lz_carrier = f
						SeawallSite.current.lz_wait = SeawallSite.current.lz_wait or not carrier
					went = true
					want -= 1
					if _log:
						LogBatch.out("SORTIE %.1f the Fort-class marches on (%.0f, %.0f) from (%.0f, %.0f)%s" % [m.mission_t, f.goal.x, f.goal.z, f.pos.x, f.pos.z, " carrying the Laser-class" if SeawallSite.current != null and SeawallSite.current.lz_carrier == f else ""])
					if want == 0:
						break
			if went and c.size() > 2 and String(c[2]) != "":
				s._cue([0.0, "urgent", String(c[2])])
		"cat_lock":
			# [t, "cat_lock"]: THE SEAWALL's tubes (the Developer 2026-11-08: "no formation lock whilst in tunnel ... have us in a crouched NOE type
			# pose whilst locked onto the catapult"): the player held on the shuttle, crouched, till the "catapult" cue takes over
			if s.p != null:
				_cat_lock = s.p.pos
				m.formation.allowed = false
				# (THE TUBE'S VIEW, the Developer's playtest 2026-11-21: "f4 here is a disaster, need a special third person mode or
				# something": the F-4's seat in the bore is all frame, rifle and shield arm. Locked on the sled the view goes out behind
				# the machine; the catapult's shot puts it back in the seat for the ride out, as it was: 2026-11-03 "cockpit only")
				s.p.assist = false  # (terrain follow off for the launch: the Developer 2026-11-28 #4)
				if not m.cinema and not m._outside and (m.auto_name == "" or "--tubecam" in OS.get_cmdline_user_args()):
					if not m.chase:
						m._toggle_chase()
						_tube_cam = true
					m.tube_cam = true  # (already out behind it, F4: held to the bore all the same, 2026-11-28 #3)
		"fort_keep":
			# [t, "fort_keep", n, s]: THE SEAWALL (the Developer 2026-11-04: "one fort class at first but more should appear
			# (especially if one is killed)"): from now on n Fort-class marching at once; one killed (or n raised) brings the
			# next waiting one out of the surf s seconds later. The host's.
			fort_keep_n = int(c[2])
			fort_keep_s = float(c[3]) if c.size() > 3 else 60.0
			if _log:
				LogBatch.out("SORTIE %.1f Fort-class kept up: %d marching (a lost one replaced after %.0f s)" % [m.mission_t, fort_keep_n, fort_keep_s])
		"pour":
			# [t, "pour"]: THE SEAWALL's POUR (SeawallSite.pour): the BETA at a hole follow it into the city, to Evac's city points
			# (Evac.city_pts: the bus stops' queues, else the muster and districts). The host's.
			if SeawallSite.current != null and evac != null:
				SeawallSite.current.pour(evac.city_pts())
		"wall_breakable":
			# [t, "wall_breakable", bool(, k)]: THE SEAWALL: false, the wall's segments are cracked but never breached
			# (SeawallSite.HOLD_FLOOR); true, they can go, the worn ones braced up to k of their HP. The host's (SeawallSite.hurt).
			if SeawallSite.current != null:
				if bool(c[2]):
					SeawallSite.current.unlock(float(c[3]) if c.size() > 3 else SeawallSite.UNLOCK_K)
				else:
					SeawallSite.current.breakable = false
				if _log:
					LogBatch.out("SORTIE %.1f the wall %s" % [m.mission_t, "can be breached" if bool(c[2]) else "holds (cracked at worst)"])
		"breach_force":
			# [t, "breach_force"(, place)]: THE SEAWALL's safety net: the weakest standing segment near the place (the front)
			# breached now, if none is yet. The host's.
			# (tests: --breach-at=x,z puts it there instead: THE BREACH (TEST) in front of downtown)
			# [t, "breach_force", place, true]: THE SPREADING BREACHES (the Developer 2026-11-21: "an eventual grim last stand
			# when a breach is made (that become more breaches)"): another hole even with one open, away from the others.
			var more := c.size() > 3 and bool(c[3])
			# (2026-12-24, a player: "the wall broke with nothing even on the beach": in a beat still waiting on the first hole it's
			# held till BREACH_N BETA are at the wall, BREACH_WAIT s at the most; Story._next holds the beat's "t" with it)
			if not more and authority() and SeawallSite.current != null and SeawallSite.current.breaches() == 0 \
					and (s.beat.get("until", {}) as Dictionary).has("breach_to") and SeawallSite.current.at_wall() < BREACH_N:
				if _breach_wait.is_empty():
					_breach_wait = [c, m.mission_t + BREACH_WAIT]
					if _log:
						LogBatch.out("SORTIE %.1f the breach held: %d BETA at the wall" % [m.mission_t, SeawallSite.current.at_wall()])
				if m.mission_t < float(_breach_wait[1]):
					return true
			if not more:
				_breach_wait = []
			if SeawallSite.current != null and (more or SeawallSite.current.breaches() == 0):
				var bat := s.pt(c[2]) if c.size() > 2 else s._wave_front()
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--breach-at="):
						var q := a.substr(12).split(",")
						bat = Vector3(float(q[0]), 0.0, float(q[1]))
				if more:
					SeawallSite.current.force_breach(bat, 2500.0, SeawallSite.MORE_APART)
				else:
					SeawallSite.current.force_breach(bat, 400.0 if bat != s._wave_front() else 2500.0)
		"evac_when":
			# [t, "evac_when", n, k, cap s, cues]: THE EVACUATION ORDERED WHEN THE WALL'S FAILING (the Developer 2026-11-22: "start
			# the evac sooner, when it's looking clear that the defence isn't going well"): its cues (times from the order) run once
			# n standing segments in the band are under k of their HP, a segment's breached, or cap s on. Every machine
			# (the clients have the wall's HP).
			_evac_when = {"n": int(c[2]), "k": float(c[3]), "cap": m.mission_t + float(c[4]), "cues": c[5]}
		"overrun":
			# [t, "overrun"]: THE SEAWALL's city overrun (SeawallSite.overrun): BETA out of the formations put straight into
			# Shiomi's streets round the crowds, to hunt, eat and raze (the Developer 2026-11-21: "a rapidly overwhelmed city").
			if SeawallSite.current != null:
				SeawallSite.current.overrun(SeawallSite.OVERRUN_MISSION)
		"heavy_go":
			# [t, "heavy_go"(, s)]: the Heavy Laser-class (a sortie's, held back by a long "first") may charge in s (default 6).
			var t0 := Time.get_ticks_usec()
			m.spawn_held_heavy()
			if _log:
				LogBatch.out("SORTIE %.1f heavy_go: the held ones up in %.0f ms" % [m.mission_t, (Time.get_ticks_usec() - t0) / 1000.0])
			for hl in HeavyLaser.all:
				if is_instance_valid(hl) and HeavyLaser.authority():
					hl.cool = minf(hl.cool, float(c[2]) if c.size() > 2 else 6.0)
					if _log:
						LogBatch.out("SORTIE %.1f the Heavy Laser-class let loose at (%.0f, %.0f)" % [m.mission_t, hl.pos.x, hl.pos.z])
		"ow_hold":
			# [t, "ow_hold", place | false]: THE OTHER FLIGHT (in formation) holds that place instead of its station off the
			# flight's lead (THE SEAWALL: SHIDEN keeps the wall while TAKA rearms); false: back on its station.
			if other != null:
				other.hold_at = s.pt(c[2]) if c.size() > 2 and not (c[2] is bool) else Vector3.INF
				if _log:
					LogBatch.out("SORTIE %.1f the other flight %s" % [m.mission_t, "holds (%.0f, %.0f)" % [other.hold_at.x, other.hold_at.z] if other.hold_at != Vector3.INF else "back on its station"])
		"ow_mode":
			# [t, "ow_mode", "flank" | "hunt" | false]: THE OTHER FLIGHT (in formation) finds its own work: OtherWing's THE HUNT.
			if other != null:
				other.hunt_mode = String(c[2]) if c[2] is String else ""
				if other.hunt_mode == "":
					other._hunt_clear()
				if _log:
					LogBatch.out("SORTIE %.1f the other flight: %s" % [m.mission_t, other.hunt_mode if other.hunt_mode != "" else "back on its station"])
		"line_marks":
			m.hud.line_marks = []
			if c[2] is Array:
				for q in c[2]:
					m.hud.line_marks.append({"pos": s.pt(q[0]), "label": String(q[1]), "col": String(q[2]) if q.size() > 2 else "red"})
			if _log:
				LogBatch.out("SORTIE %.1f line marks: %s" % [m.mission_t, ", ".join(m.hud.line_marks.map(func(k): return "%s at (%.0f, %.0f)" % [k["label"], k["pos"].x, k["pos"].z]))])
		_:
			if fight != null and fight.cue(c):
				return true
			if hunt != null and hunt.cue(c):
				return true
			return evac != null and evac.cue(c)
	return true


const STRIKE_STAGGER := 8.0
const STRIKE_SPAN := 24.0


## The bombers onto a group's formations (every machine: the seed keeps the bombs identical).
func call_bombers(seed: int, group: String, eta: float, carpet := false) -> void:
	if _bombs_called or m.bombing == null:
		return
	_bombs_called = true
	var zones := []
	for b in m.swarm.nest_blobs(int(s.groups.get(group, -1))):
		zones.append([b["pos"], Vector2(float(b["rx"]), float(b["rz"]))])
	s.march_stop("the bombers are called")
	_stream_halt()
	# (each herd's flight STRIKE_STAGGER s after the last, the whole within STRIKE_SPAN: LASERJAGD - HORDE's 15 herds at 8 s
	# kept the bombers coming 70 s after the carpet had flattened the valley, on nothing, and the beat (bombs_done) waited on
	# them: the Developer 2026-11-19, "missinos gone off the rails here nothing happening")
	var wl: Dictionary = mission.get("wave_line", {})
	var dv: Array = wl.get("dir", [0, -1])
	m.bombing.set_safe(wl.get("safe", null), Vector2(float(dv[0]), float(dv[1])))  # (the herds' bombs too, carpet or none)
	m.bombing.start_multi(zones, seed, eta, minf(STRIKE_STAGGER, STRIKE_SPAN / maxf(float(zones.size() - 1), 1.0)))
	# The carpet: with every Laser-class down, the whole broad front goes (the Developer, 2026-10-10:
	# "technically the whole lot is bombed as long as there are 0 laser class left").
	if not (wl.get("ranks", []) as Array).is_empty() and carpet:
		var gi: Array = []
		for rk in wl["ranks"]:
			for g in [String(rk["group"]), String(rk["line"])]:
				if s.groups.has(g):
					gi.append(int(s.groups[g]))
		for g in wl.get("sweep", []):  # (a long hold's waves on the line: the pack's "carpet_sweep")
			if s.groups.has(String(g)) and not gi.has(int(s.groups[String(g)])):
				gi.append(int(s.groups[String(g)]))
		if director != null and authority():
			director.follow_on(wl.get("valley", []), wl.get("safe", null), Vector2(float(dv[0]), float(dv[1])))
		# (the payoff: the valley's rows from the extraction point into the search sector, the stream from our
		# side over the flight's heads, everything beyond the extraction point swept: SortieGen._wave_line)
		m.bombing.start_carpet(wl["ranks"], Vector2(float(dv[0]), float(dv[1])), float(wl.get("half_w", 2600.0)), gi, wl.get("keep", []),
			eta + float(wl.get("carpet_after", 12.0)), {"valley": wl.get("valley", []), "safe": wl.get("safe", null), "toward": bool(wl.get("toward", false))})
		_carpet_on = true
		if _log:
			LogBatch.out("SORTIE %.1f the carpet: %d bombers abreast over %d ranks of the front and %d rows up the valley, %d bombs, the first %.0f s after the call" % [m.mission_t,
				m.bombing._c_lanes.size(), m.bombing._c_rows.size() - m.bombing.valley_rows, m.bombing.valley_rows, m.bombing.carpet_bombs, eta + float(wl.get("carpet_after", 12.0)) + m.bombing._c_late])
	# (no stock "bombers_inbound": "Bomber wing inbound, thirty seconds out. Climb to safe altitude, now!"
	# is wrong here: they're 75-85 s out and the flight withdraws on the deck; the exit beat's own CP
	# call says it, and it waited 11 s behind the stock one)
	if _log:
		LogBatch.out("SORTIE %.1f bombers on %s (%d herds), first bomb in %.0f s" % [m.mission_t, group, zones.size(), eta])


func _barrage(group: String, at: Vector3, r: float, secs: float, opt: Dictionary = {}) -> void:
	var al = Game.allies
	if al == null or not authority():
		return
	if opt.has("keep"):
		# AN OBSERVED FIRE MISSION (REFUGEE EXTRACTION's battery, the Developer 2026-10-23 #5: "artillery? in the
		# town?"): the guns lay on the BETA really out there (the densest mass within "adjust" m of the planned
		# point), never inside "keep_r" m of the town ("keep": danger close to the people in it); with none out
		# there (they're all in the streets already, or there's nobody on the axis) the battery checks fire and
		# says nothing. The FD's call goes out with the guns ("shot" now, "splash" splash_s s on), on every machine.
		var keep_r := float(opt.get("keep_r", 700.0))
		var aim := _fd_aim(at, float(opt.get("adjust", 1500.0)), s.pt(opt["keep"]), keep_r + r * 0.5, int(opt.get("min", 12)))
		if aim == Vector3.INF:
			if _log:
				LogBatch.out("SORTIE %.1f fire mission %s checked: no BETA mass out on the approach clear of the town (%.0f m round it): the guns hold" % [m.mission_t, group, keep_r + r * 0.5])
			return
		if _log:
			LogBatch.out("SORTIE %.1f fire mission %s adjusted: (%.0f, %.0f) -> (%.0f, %.0f) (the mass on the approach)" % [m.mission_t, group, at.x, at.z, aim.x, aim.z])
		at = aim
		for k in ["shot", "splash"]:
			if opt.has(k):
				var dl := 0.0 if k == "shot" else float(opt.get("splash_s", 7.0))
				s._queue_line(String(opt[k]), dl, false)
				if Net.online():
					Net.send_sortie_ev("say", {"id": String(opt[k]), "after": dl})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(group) + int(m.mission_t * 10.0)
	var n := 0
	for g in al.groups:
		if String(g["name"]) != group:
			continue
		al.order(group, "fire_at", [at.x, at.z])
		for u in g["units"]:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * r
			var q := at + Vector3(sin(a) * d, 0, cos(a) * d)
			q.y = Terrain.height(q.x, q.z)
			u.fire_at = q
			n += 1
	_barrages.append([group, m.mission_t + secs])
	if _log:
		LogBatch.out("SORTIE %.1f fire mission: %s (%d guns) on (%.0f, %.0f) r %.0f for %.0f s (the player %.0f m off it)" % [m.mission_t, group, n, at.x, at.z, r, secs, s._flat(s.p.pos, at)])


## Where an observed fire mission lays (_barrage's "keep"): the densest BETA (by 150 m cells, with their
## neighbours) within `adjust` m of the planned point and no nearer than keep_r m to `keep` (the town's
## middle): that mass's centroid; INF with fewer than `least` there. (Once a fire mission: not a per-tick path.)
func _fd_aim(at: Vector3, adjust: float, keep: Vector3, keep_r: float, least: int) -> Vector3:
	var pts := PackedVector3Array()
	var sw = m.swarm
	for c in sw._active:
		if Swarm.balive(c) and Swarm.bkind(c) != "laser":
			pts.append(Swarm.bpos(c))
	for b in sw.blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		if Vector2(bp.x - at.x, bp.z - at.z).length() > adjust + maxf(float(b["rx"]), float(b["rz"])) + 200.0:
			continue
		for c in b["creatures"]:
			if not Swarm.bdet(c) and Swarm.balive(c) and Swarm.bkind(c) != "laser":
				pts.append(bp + Swarm.boff(c))
	var cells := {}
	var sums := {}
	for p in pts:
		if Vector2(p.x - at.x, p.z - at.z).length() > adjust or Vector2(p.x - keep.x, p.z - keep.z).length() < keep_r:
			continue
		var k := Vector2i(floori(p.x / 150.0), floori(p.z / 150.0))
		cells[k] = int(cells.get(k, 0)) + 1
		sums[k] = (sums.get(k, Vector3.ZERO) as Vector3) + p
	var best := Vector2i.ZERO
	var bn := 0
	for k in cells:
		var n := 0
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				n += int(cells.get(k + Vector2i(dx, dz), 0))
		if n > bn:
			bn = n
			best = k
	if bn < least:
		return Vector3.INF
	var sum := Vector3.ZERO
	var cnt := 0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var q: Vector2i = best + Vector2i(dx, dz)
			if cells.has(q):
				sum += sums[q]
				cnt += int(cells[q])
	var c := sum / float(maxi(cnt, 1))
	c.y = Terrain.height(c.x, c.z)
	return c


## --- The bombers that don't get there (LASERJAGD's EXIT shotdown / straggler: the Developer 2026-10-19,
## "bombers delayed / shot down, new ones en route, so you have to hold longer than planned") ---
## The package flies in from behind the line toward the group's herds and hit_s from the call the beams
## find it short of them (Bombing.start_lost). The shooter: a place (a group deep in their rear, out of
## anyone's reach: the beams come over the horizon), or a group the hunt never knew of (it comes out,
## Swarm.unlurk: its Laser-class fire from where they stand, and its group is confirmed: on the ceiling
## from now). Every machine runs it (a client cue; the seed is the roll's), so every pilot sees the same
## bombers burn and fall. The first beam: the strike lead's last call and the optics on it.
var _lost_group := ""


func lose_bombers(group: String, hit_s: float, shooter, eta_show: float) -> void:
	if m.bombing == null or m.bombing.lost_called:
		return
	var tgt := Vector3.ZERO
	var n := 0
	for b in m.swarm.nest_blobs(int(s.groups.get(group, -1))):
		tgt += b["pos"]
		n += 1
	tgt = tgt / n if n > 0 else s.pt(s.data.get("points", {}).get("line", [0, 0]))
	var wl: Dictionary = mission.get("wave_line", {})
	var dv: Array = wl.get("dir", [0, -1])
	var fwd := Vector3(float(dv[0]), 0, float(dv[1])).normalized()
	var line: Vector3 = s.pt("line") if s.points.has("line") else tgt - fwd * 9000.0
	var from := line - fwd * 12000.0
	var site := Vector3.INF
	if shooter is String:
		# (a lurking group: it comes out at the first beam (_on_package_hit), not before: brought out at the
		# call it was spotted at once by a flight still near it and the wing called "found them" before it fired)
		var gi := int(s.groups.get(String(shooter), -1))
		_lost_group = String(shooter)
		var nb := 0
		site = Vector3.ZERO
		for b in m.swarm.nest_blobs(gi):
			site += b["pos"]
			nb += 1
		site = site / nb if nb > 0 else tgt
	else:
		site = s.pt(shooter)
	site.y = Terrain.base_height(site.x, site.z) + LaserNet.EYE
	var seed := int(mission.get("sortie_roll", {}).get("seed", 0)) * 7919 + 13
	m.bombing.start_lost(tgt, from, site, hit_s, eta_show, seed)
	if _log:
		LogBatch.out("SORTIE %.1f a strike package inbound on %s that never gets there: the beams from (%.0f, %.0f) in %.0f s (%s)" % [m.mission_t, group, site.x, site.z, hit_s,
			("a group the hunt never knew of: " + _lost_group) if _lost_group != "" else "deep in their rear"])


func _on_package_hit(at: Vector3, first: bool) -> void:
	if _log:
		LogBatch.out("SORTIE %.1f a bomber of the package is hit at (%.0f, %.0f) %.0f m up%s" % [m.mission_t, at.x, at.z, at.y - Terrain.height(at.x, at.z), " (the first)" if first else ""])
	if not first:
		return
	if _lost_group != "":
		var nl: int = m.swarm.unlurk(int(s.groups.get(_lost_group, -1)))  # (the group that fired: real from now)
		if _log:
			LogBatch.out("SORTIE %.1f %s fired: %d Laser-class nobody knew of come out" % [m.mission_t, _lost_group, nl])
	s._cue([0.0, "urgent", "st_sj_bl_hit"])  # (the strike lead's last call: every machine)
	s._zoom_show([0.0, "zoom_show", [at.x, at.z], 8.0, 6.0])
	# (the shooter's group is confirmed by the "unlurk" cue of the beat after, once CP has said so: a
	# confirmation now set off the wing's "found them" bark over the strike lead's last call)


## The bombers slip again (EXIT delayed: "a countdown that may slip once"): once the beat's timer is down to
## "at" s, a roll seeded by the sortie and the beat (the host's: the clients follow its beats) goes to "to"
## with chance "p". --bomb-slip=yes|no forces it (tests).
var _slip_done := {}


func _slip(sv: Dictionary) -> String:
	var id := String(s.beat.get("id", ""))
	if _slip_done.has(id) or s.timer <= 0.0 or s.timer > float(sv.get("at", 40.0)):
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%s" % [int(mission.get("sortie_roll", {}).get("seed", 0)), id])
	var x := rng.randf()
	var yes := x < float(sv.get("p", 0.5))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bomb-slip="):
			yes = a.substr(12) == "yes"
	_slip_done[id] = yes
	if _log:
		LogBatch.out("SORTIE %.1f the bombers %s (rolled %.2f against %.2f, %.0f s on the clock)" % [m.mission_t, "SLIP AGAIN" if yes else "hold to time", x, float(sv.get("p", 0.5)), s.timer])
	return String(sv.get("to", "")) if yes else ""


## --- The line's guns (EXIT's long holds: the corps battery fires on the waves coming at the line) ---
## While a "line_guns" runs: every LINE_GUNS_EVERY s the battery's guns and rockets are laid on the
## group's living, awake mass (where it is now), unless that is within LINE_GUNS_DANGER m of the line's
## hold or the flight (check fire: the wave is on the wire, the line's own guns and the flight have it).
## The Laser-class are all down: what's fired lands. Host (the guns are Allies').
const LINE_GUNS_EVERY := 10.0
const LINE_GUNS_DANGER := 450.0
var _line_guns: Array = []


## Did the roll bring the corps guns (the ARTILLERY pick isn't "none")? (THE WAVE DIRECTOR's hold waves)
func picks_guns() -> bool:
	var pick := String(mission.get("sortie_roll", {}).get("picks", {}).get("arty", "none"))
	return pick != "none" and pick != ""


## A beat's "allies_note": [group, place, "NAME"]: how far off they are on the objective panel, every machine (BEACHHEAD's
## engineers on their way up to the gate). --kill-allies=group@s: that group dead s into the mission (a test of what follows).
var _an_on := false
var _an_t := 0.0
func _allies_note_tick(dt: float) -> void:
	_an_t -= dt
	if _an_t > 0.0:
		return
	_an_t = 0.5
	if Game.allies == null:
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kill-allies=") and authority():
			var ka: PackedStringArray = a.trim_prefix("--kill-allies=").split("@")
			if ka.size() == 2 and m.mission_t >= float(ka[1]):
				for gk in ka[0].split(","):
					Game.allies.kill_group(gk)
	var an: Array = s.beat.get("allies_note", [])
	if an.is_empty():
		if _an_on:
			m.hud.objective_note = ""
			_an_on = false
		return
	var st: Array = Game.allies.group_state(String(an[0]), s.pt(an[1]), 0.0)
	_an_on = true
	m.hud.objective_note = "%s %.1f KM OUT" % [String(an[2]), float(st[3]) / 1000.0] if int(st[1]) > 0 else ""


## The line's guns on a group for `secs` (the "line_guns" cue's, called by the director).
func line_guns_on(group: String, secs: float, r := 160.0) -> void:
	if not authority():
		return
	_line_guns.append({"group": group, "until": m.mission_t + secs, "r": r, "next": 0.0, "cold": false})
	if _log:
		LogBatch.out("SORTIE %.1f the line's guns on %s for %.0f s" % [m.mission_t, group, secs])


func _line_guns_tick(dt: float) -> void:
	if _line_guns.is_empty() or Game.allies == null:
		return
	for i in range(_line_guns.size() - 1, -1, -1):
		var lg: Dictionary = _line_guns[i]
		var gi := int(s.groups.get(String(lg["group"]), -1))
		var c := Vector3.ZERO
		var n := 0
		for b in m.swarm.nest_blobs(gi):
			if b.get("asleep", false):
				continue
			if Scan.live(m.swarm, b):  # (THE BETA STORE stage 3: the native walk of the formation's rows)
				c += b["pos"]
				n += 1
		if m.mission_t >= float(lg["until"]) or (n == 0 and float(lg["next"]) < -30.0):
			_line_guns.remove_at(i)
			Game.allies.order("battery_guns", "silent")
			Game.allies.order("battery_rockets", "silent")
			_barrages = _barrages.filter(func(bq): return not (String(bq[0]) in ["battery_guns", "battery_rockets"]))
			if _log:
				LogBatch.out("SORTIE %.1f the line's guns on %s: done" % [m.mission_t, lg["group"]])
			continue
		lg["next"] = float(lg["next"]) - dt
		if float(lg["next"]) > 0.0 or n == 0:
			continue
		lg["next"] = LINE_GUNS_EVERY
		var aim := c / n
		var hold: Vector3 = s.pt(s.beat["lead"]["to"]) if s.beat.has("lead") and s.beat["lead"].has("to") else s.lead.pos
		var close: bool = s._flat(aim, hold) < LINE_GUNS_DANGER or s._flat(aim, s.p.pos) < LINE_GUNS_DANGER or s._flat(aim, s.lead.pos) < LINE_GUNS_DANGER
		if close:
			if not bool(lg["cold"]):
				lg["cold"] = true
				Game.allies.order("battery_guns", "silent")
				Game.allies.order("battery_rockets", "silent")
				if _log:
					LogBatch.out("SORTIE %.1f the line's guns on %s: check fire, it's on the line (%.0f m from the hold)" % [m.mission_t, lg["group"], s._flat(aim, hold)])
			continue
		lg["cold"] = false
		var secs: float = minf(float(lg["until"]) - m.mission_t, LINE_GUNS_EVERY + 2.0)
		_barrage("battery_guns", aim, float(lg["r"]), secs)
		_barrage("battery_rockets", aim, float(lg["r"]) * 1.3, secs)


## --- A battery's own watch (THE CAPTAIN'S WING: the corps battery the flight saved from the leak pack, the
## Developer 2026-10-20 report #8: "where IS the artillery we just saved": it's marked, and from then on it
## fires). While a "battery_watch" runs: every "every" s that allies group fires a short mission ("secs" s) on
## the awake formation nearest the flight's lead (a living, reported one within BATTERY_REACH of it, past the guns' minimum range BATTERY_MIN_R, none
## within "clear" m of the player or the lead: check fire); nothing to shoot, guns cold. Harassing fire on the
## waves still coming, not a carpet: the line's fight stays the flight's. Host.
const BATTERY_MIN_R := 1300.0
const BATTERY_REACH := 3500.0  # m from the flight's lead at most: the waves coming at the sector, not the BETA's rear
var _bwatch: Array = []
var battery_salvos := 0  # (tests: fire missions the watch has laid)


func _battery_tick(dt: float) -> void:
	if _bwatch.is_empty() or Game.allies == null:
		return
	for i in range(_bwatch.size() - 1, -1, -1):
		var bw: Dictionary = _bwatch[i]
		var grp := String(bw["group"])
		var guns := Vector3.INF
		for g in Game.allies.groups:
			if String(g["name"]) == grp:
				for u in g["units"]:
					if u.alive:
						guns = u.pos
						break
		if m.mission_t >= float(bw["until"]) or guns == Vector3.INF:
			_bwatch.remove_at(i)
			Game.allies.order(grp, "silent")
			if _log:
				LogBatch.out("SORTIE %.1f the battery %s: watch over%s" % [m.mission_t, grp, "" if guns != Vector3.INF else " (no guns left)"])
			continue
		bw["next"] = float(bw["next"]) - dt
		if float(bw["next"]) > 0.0:
			continue
		bw["next"] = float(bw["every"])
		var clear := float(bw["clear"])
		var best := INF
		var aim := Vector3.INF
		for b in m.swarm.blobs:
			if b.get("asleep", false) or b.get("gone", false) or b.get("hidden", false) or b.get("lurk", false) or b.get("unreported", false) or not Story._blob_live(b):
				continue  # (a group nobody's reported isn't a target: the guns fire on what the line can see coming)
			var bp: Vector3 = b["pos"]
			if s._flat(bp, guns) < BATTERY_MIN_R or s._flat(bp, s.p.pos) < clear or s._flat(bp, s.lead.pos) < clear or s._flat(bp, s.lead.pos) > BATTERY_REACH:
				continue
			var d: float = s._flat(bp, s.lead.pos)
			if d < best:
				best = d
				aim = bp
		if aim == Vector3.INF:
			if not bool(bw["cold"]):
				bw["cold"] = true
				Game.allies.order(grp, "silent")
				if _log:
					LogBatch.out("SORTIE %.1f the battery %s: nothing in reach, guns cold" % [m.mission_t, grp])
			continue
		bw["cold"] = false
		battery_salvos += 1
		_barrage(grp, aim, float(bw["r"]), float(bw["secs"]))


## The sky as the job's Laser-class fall (hunt_done): the ceiling over you (LaserNet's, from the
## living Laser-class; "none": no sight line anywhere), the living ones and their groups, the HUD's
## CEIL readout and advisory, the ceiling hologram. Every machine (the deaths and the cue reach all).
const SKY_LOG_AFTER := 3.0
var _sky_t := -1.0
var _sky_before := INF
var _sky_last := INF
var _sky_look_t := -10.0


func _sky_log(when: String) -> void:
	var L: LaserNet = s.lasers
	var groups := {}
	for c in m.swarm.lasers:
		if Swarm.balive(c):
			var g := int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1))
			groups[g] = int(groups.get(g, 0)) + 1
	var names := {}
	for gn in s.groups:
		names[int(s.groups[gn])] = gn
	var gl := []
	for g in groups:
		gl.append("%s x%d" % [names.get(g, str(g)), groups[g]])
	var ch = s.ceil_holo_ref()
	LogBatch.out("SKY %.1f %s: ceiling %s (before: %s), CEIL %s, %d sight lines (living Laser-class: %s), advisory %s, hologram %s" % [m.mission_t, when,
		"none" if is_inf(L.ceiling) else "%.0f m AGL" % (L.ceiling - s.p.ground_h), "none" if is_inf(_sky_before) else "%.0f m AGL" % _sky_before, "----" if L.margin > 900.0 else "%+.0f m" % L.margin,
		L.sites.size(), ", ".join(gl) if not gl.is_empty() else "none", ("%.0f m" % s._advisory) if s._advisory > 0.0 else "off",
		"n/a" if ch == null else ("lifting away" if ch._lift_t >= 0.0 else ("showing" if ch.alpha > 0.0 else ("armed" if ch.active else "off")))])


func _reveal(text: String, live := true) -> void:
	if text == "" or Game.sortie_revealed.has(text):
		return
	Game.sortie_revealed.append(text)
	if live and authority():
		Net.send_watch_text("facts", " / ".join(Game.sortie_revealed), true)
		if Net.online():
			Net.send_sortie_ev("reveal", {"text": text})
	if _log:
		LogBatch.out("SORTIE %.1f revealed: %s" % [m.mission_t if m != null else 0.0, text])


# --- until ---

func until(u: Dictionary, to: String) -> String:
	if authority() and Game.allies != null:
		# ("allies_at": [group, place, r]: one of them has got there; "allies_lost": [group, beat]: it landed and every one is dead)
		if u.has("allies_at"):
			var aa: Array = u["allies_at"]
			if int(Game.allies.group_state(String(aa[0]), s.pt(aa[1]), float(aa[2]))[2]) > 0:
				return to
		if u.has("allies_lost"):
			var al: Array = u["allies_lost"]
			var gs: Array = Game.allies.group_state(String(al[0]), Vector3.ZERO, 0.0)
			if bool(gs[0]) and int(gs[1]) == 0:
				return String(al[1])
	if u.has("hangar") and SeawallHangar.current != null and authority() and SeawallHangar.current.flight_ready(_cat_lock != Vector3.INF and _hangar_set <= 0.0):
		return to  # (THE BOX HANGAR: the flight's on its plates)
	if u.has("found") and _found(float(u["found"])):
		return String(u.get("found_to", to))  # ("found_to": where finding them by eye goes, when "next" is for running out of time)
	if u.has("window"):
		var w: Array = u["window"]
		var ws := window_state(int(s.groups.get(String(w[0]), -1)))
		if int(ws[0]) > 0 and float(int(ws[1]) + int(ws[2])) / float(ws[0]) >= float(w[1]):
			if _log:
				LogBatch.out("SORTIE %.1f the window: %d of %d Laser-class can't shoot (%d recharging, %d blind under the chaff): go" % [m.mission_t, int(ws[1]) + int(ws[2]), int(ws[0]), int(ws[1]), int(ws[2])])
			return to
		# The barrage is spent (the plan's guns done, every round past the Laser-class' look): the
		# window is as open as it will get and only closes from here. Waiting on for half of them
		# to be cycling held the flight 1 km off the surging wave until the beat's 80 s ran out
		# (an exact fix fires from the push: the shells are burned before the arty beat begins;
		# under AL clouds hardly a shell is seen at all), then the SL called a window nobody had.
		if _fire_called and _fire_q.is_empty() and _barrages.is_empty() and Game.allies != null and Game.allies.shells_unchecked() == 0:
			if _log:
				LogBatch.out("SORTIE %.1f the barrage is spent (%d of %d Laser-class recharging, %d blind): no better window coming: go" % [m.mission_t, int(ws[1]), int(ws[0]), int(ws[2])])
			return to
	if u.has("fort_down"):
		# ("fort_down": every Fort-class sent marching ("fort_go") is dead; OPERATION: BEACHHEAD's at the gate)
		# (or none left to send: killed before their cue came, "fort_go" sent nobody and the beat sat out its clock: the Developer's
		# HIVE BEACH: HORDE 2026-12-13, "the next objective is fort class kills but it doesnt seem to update")
		var sent := false
		var up := false
		var left := false
		for f in FortClass.all:
			if is_instance_valid(f) and f.goal != Vector3.INF:
				left = left or not f.dead
				if f.marching:
					sent = true
					up = up or not f.dead
		if (sent and not up) or not left:
			return to
	if u.has("heavy_one") and not _raised.is_empty():
		# ("heavy_one": n of the raised Heavy Laser-class dead, any of them)
		var nd := 0
		for hl in _raised:
			if not is_instance_valid(hl) or hl.state == "dead":
				nd += 1
		if nd >= int(u["heavy_one"]):
			return to
	if u.has("heavy_dead"):
		# ("heavy_dead": every Heavy Laser-class down (HeavyLaser.all); none at all: at once; [x, z]: the one(s) within
		# 900 m of there only, OPERATION: BEACHHEAD's three)
		var any := false
		var hw = u["heavy_dead"]
		for hl in HeavyLaser.all:
			if hw is Array and is_instance_valid(hl) and Vector2(hl.pos.x, hl.pos.z).distance_to(Vector2(float(hw[0]), float(hw[1]))) > 900.0:
				continue
			any = any or (is_instance_valid(hl) and hl.state != "dead")
		if not any:
			return to
	if u.has("lasers_dead") and m.lasers.nest_state(int(s.groups.get(String(u["lasers_dead"]), -1)))[0] == 0:
		return to
	if u.has("bombs_done") and _bombs_done:
		return to
	if u.has("carpet_done") and m.bombing != null and m.bombing.carpet_since() >= float(u["carpet_done"]):
		return to
	if u.has("package_lost") and m.bombing != null and m.bombing.lost_lost and m.bombing._lost_t >= float(m.bombing._lost[-1]["hit"]) + float(u["package_lost"]):
		return to
	if u.has("slip"):
		var sv := _slip(u["slip"])
		if sv != "":
			return sv
	if u.has("supply"):
		# ("ammo" / "prop": low too under that share of the flight's rounds (its mean, or the player's own) / the lowest
		# tank's %: OPERATION: BEACHHEAD's canisters only when they're wanted, the Developer 2026-11-04: "it got fired when
		# we didn't need it")
		_supply_eval()
		var sp: Dictionary = u["supply"]
		var low := _dry() or lowest_prop <= bingo
		if sp.has("ammo") and (flight_ammo < float(sp["ammo"]) or player_ammo < float(sp["ammo"])):
			low = true
		if sp.has("prop") and lowest_prop < float(sp["prop"]):
			low = true
		if _log:
			LogBatch.out("SORTIE %.1f supply check: rounds flight %.0f%% you %.0f%%, lowest tank %.0f%%: %s" % [m.mission_t, flight_ammo * 100.0, player_ammo * 100.0, lowest_prop, "low" if low else "ok"])
		return String(sp["low" if low else "ok"])
	if fight != null and authority():
		var fu := fight.until(u, to)  # (tsf_contact, tsf_left, tsf_down, tsf_gone, tsf_breaking, tsf_escaped)
		if fu != "":
			return fu
	if drift != null:
		var du := drift.until(u, to)  # (squad_lost, in_drift, alpha_gone)
		if du != "":
			return du
	if u.has("relief") and relief != null and relief.done and authority():
		# (on station: the beat named, else `to`; nobody came / every machine lost: `to`)
		return String(u["relief"]) if relief.on_station and u["relief"] is String else to
	if u.has("recalled") and recalled:
		recalled = false
		return String(u["recalled"])
	if u.has("winddown") and bool(_wd.get("done", false)) and (s.recovery == null or s.recovery.on_deck()):
		return to  # (THE DECK LANDING under way: the talk's over, but not the beat till you're down in the hangar)
	if hunt != null:
		var hu := hunt.until(u, to)
		if hu != "":
			return hu
	if evac != null:
		return evac.until(u, to)
	return ""


## THE OBJECTIVE ALREADY DOWN (the Developer's playtest 2026-10-25 #3, "i think laser class are dead but still a way
## point here"): the objective group's Laser-class all killed before the kill stage (the push's fight, an exact fix's
## barrage): the find / window / assault beats would still fly the flight to the dead group's waypoint, CP read out a
## fix on Laser-class that were gone and the lead waited at the standoff for a window. The sortie goes straight to the
## kill's own way out (the beat after the one waiting on "lasers_dead": kill_done, "THE SKY IS OPEN"). Host (the
## beats travel to the clients as ever); every module (the stages before the kill), never per mission.
## --nest-dead-at=<s>: the objective group's Laser-class killed at that mission time (tests).
const GONE_STAGES := ["front", "push", "find", "arty"]
var _gone_beat := "?"  # (the beat after the kill: looked up once)
var _gone_said := false
var _gone_past := {}  # (the beats from there on, along "next": past the kill already, nothing to jump)
var _nest_dead_at := -1.0


func objective_gone() -> String:
	if hunt_done or not authority() or not String(s.beat.get("stage", "")) in GONE_STAGES:
		return ""
	var ni := int(s.groups.get(obj_group, -1))
	if ni < 0 or m.lasers == null or int(m.lasers.nest_state(ni)[0]) > 0:
		return ""
	if _gone_beat == "?":
		_gone_beat = ""
		for bid in s.beats:
			var bu: Dictionary = s.beats[bid].get("until", {})
			if String(bu.get("lasers_dead", "")) == obj_group and s.beats.has(String(s.beats[bid].get("next", ""))):
				_gone_beat = String(s.beats[bid]["next"])
				break
		# (HIVE BEACH: HORDE's kill and all that follows it are one stage, "push": with the apron's Laser-class dead it jumped
		# back to hh_push_lift every tick, for good; found 2026-12-14, in 0.7.3 too)
		var past := _gone_beat
		while past != "" and s.beats.has(past) and not _gone_past.has(past):
			_gone_past[past] = true
			past = String(s.beats[past].get("next", ""))
	if _gone_beat == "" or _gone_past.has(String(s.beat.get("id", ""))) or not _had_lasers(ni):
		return ""
	if not _gone_said and _log:
		_gone_said = true
		LogBatch.out("SORTIE %.1f the objective's Laser-class are all dead already (stage %s, beat %s): straight on to %s" % [m.mission_t,
			s.beat.get("stage", "?"), s.beat.get("id", "?"), _gone_beat])
	return _gone_beat


## Did the group ever have Laser-class (a group with none never "falls")?
func _had_lasers(ni: int) -> bool:
	for c in m.swarm.lasers:
		if int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni:
			return true
	return false


func _nest_dead_tick() -> void:
	if _nest_dead_at < 0.0 or m.mission_t < _nest_dead_at:
		return
	_nest_dead_at = -1.0
	var ni := int(s.groups.get(obj_group, -1))
	var n := 0
	for c in m.swarm.lasers:
		if Swarm.balive(c) and int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni:
			m.swarm.hit(c, 99999.0, Vector3.ZERO)
			n += 1
	LogBatch.out("SORTIE %.1f --nest-dead-at: %d Laser-class of %s killed for the test (stage %s, beat %s)" % [m.mission_t, n, obj_group, s.beat.get("stage", "?"), s.beat.get("id", "?")])


## --- THE WAIT FOR THE BOMBERS, PACED (the Developer's playtest 2026-10-24 #6 "nothing's happening, we cleared the
## wave", #7 "burn what, everything's dead, need more BETA in the distance") ---
## After the hunt, on an EXIT hold waiting for the bombers (stage "exit", the lead holding, the objective done, the
## bombers not yet called), the line is never left quiet: once nothing is coming at it for HP_QUIET s (no formation
## with HP_MIN or more in its mass rolling at the hold or within HP_R of it, nobody fighting there):
## 1. the beat's next wave (a later "wake" cue's group) is brought on now: its wake / advance / line_guns cues run at
##    once (Story.cue_done: not again at their time; its radio stays on its own clock, every machine alike) and Three
##    calls it (st_sj_03_more; the clients hear it through the "say" event);
## 2. no wave left in the beat: the next wave forms in the distance: the nearest awake formation still standing out
##    there (the valley's own first: the objective group's) rolls at the hold from STREAM_FROM m out, one at a time.
## The streams halt where they are when the bombers are called (the bombs fall where the call saw them: Story's
## march_halt rule), so the carpet always has BETA under it. Host; the herds reach the clients as ever (Net blobs).
## --hold-pace-log: HOLDPACE lines; HOLDPACE DEAD AIR at the end (the longest quiet stretch on such a hold).
const HP_EVERY := 1.0
const HP_QUIET := 8.0
const HP_R := 1500.0
const HP_MIN := 15
const HP_FIGHT_R := 700.0  # m: a BETA hunting this close to the hold is a fight on the line
const STREAM_FAR := 9000.0
const STREAM_FROM := 2600.0
const STREAM_V := 16.0
var _hp_t := 0.0
var _hp_quiet := 0.0
var _hp_log := false
var _hp_worst := 0.0  # (tests) the longest quiet stretch on a bomber hold
var _hp_run := 0.0
var _hp_on := false
var streamed := {}  # swarm blob index -> true: formations the director rolled at the line


func _hold_pace_tick(dt: float) -> void:
	_hp_t -= dt
	if _hp_t > 0.0:
		return
	_hp_t = HP_EVERY
	var on: bool = authority() and hunt_done and not _bombs_called and not aborted and String(s.beat.get("stage", "")) == "exit" \
		and s._lead_mode == "hold" and not recalled
	if not on:
		if _hp_on:
			_hp_on = false
			_hp_quiet = 0.0
			_hp_run = 0.0
			if _hp_log:
				# (tests: the longest the line sat quiet with nothing coming; the director acts after HP_QUIET, a wave or
				# a stream needs a few seconds more to show as coming)
				LogBatch.out("HOLDPACE DEAD AIR %s: the longest quiet stretch on the bombers' hold %.0f s (beat %s)" % [
					"PASS" if _hp_worst <= HP_QUIET + 4.0 else "FAIL", _hp_worst, s.beat.get("id", "?")])
		return
	_hp_on = true
	var hold: Vector3 = s._lead_to
	if _hold_pressed(hold):
		_hp_quiet = 0.0
		_hp_run = 0.0
		return
	_hp_quiet += HP_EVERY
	_hp_run += HP_EVERY
	_hp_worst = maxf(_hp_worst, _hp_run)
	if _hp_quiet < HP_QUIET:
		return
	_hp_quiet = 0.0
	if not _pull_wave():
		_stream(hold)


func _mass_alive(b: Dictionary) -> int:
	return Scan.mass_n(m.swarm, b)  # (THE BETA STORE stage 3: the native head count, scripts/area_scan.gd)


## Something coming at the line, or a fight on it? (The broad front's own standing sections, "line" formations, are
## the background front: never the hold's fight.)
var _hp_why := ""


func _hold_pressed(hold: Vector3) -> bool:
	var why := ""
	for bi in s._advancing:
		# (rolling in from further than the stream's start is still out of sight: no pressure on the line yet)
		if int(bi) >= 0 and int(bi) < m.swarm.blobs.size() and s._flat(m.swarm.blobs[bi]["pos"], hold) < STREAM_FROM + 300.0 				and _mass_alive(m.swarm.blobs[bi]) >= HP_MIN:
			why = "formation %d rolling at it (%d in its mass, %.0f m out)" % [int(bi), _mass_alive(m.swarm.blobs[bi]), s._flat(m.swarm.blobs[bi]["pos"], hold)]
			break
	if why == "":
		for bi in m.swarm.blobs.size():
			var b: Dictionary = m.swarm.blobs[bi]
			if b.get("asleep", false) or b.get("line", false):
				continue
			var bp: Vector3 = b["pos"]
			if s._flat(bp, hold) - maxf(float(b["rx"]), float(b["rz"])) < HP_R and _mass_alive(b) >= HP_MIN:
				why = "formation %d within %.0f m" % [bi, HP_R]
				break
	if why == "":
		var c: Dictionary = Scan.nearest(m.swarm, hold, HP_FIGHT_R)
		if not c.is_empty() and String(Swarm.bkind_or(c, "")) != "laser" and not m.swarm.blobs[int(Swarm.bblob(c))].get("line", false):
			why = "a %s fighting %.0f m from it" % [String(Swarm.bkind_or(c, "")), s._flat(Swarm.bpos(c), hold)]
	if _hp_log and (why.get_slice(" ", 0) + why.get_slice(" ", 1) != _hp_why.get_slice(" ", 0) + _hp_why.get_slice(" ", 1) or fmod(m.mission_t, 20.0) < HP_EVERY):
		LogBatch.out("HOLDPACE %.1f the line: %s" % [m.mission_t, why if why != "" else "quiet"])
	_hp_why = why
	return why != ""


## The beat's next wave now (its later "wake" cue's group, and that group's own advance / line_guns cues).
func _pull_wave() -> bool:
	var cues: Array = s.beat.get("cues", [])
	var g := ""
	for i in range(s._cue_i, cues.size()):
		var q: Array = cues[i]
		if q.size() > 2 and String(q[1]) == "wake" and not s.cue_done.has(i) and (q[0] is float or q[0] is int):
			g = String(q[2])
			break
	if g == "" or not s.groups.has(g):
		return false
	var ran := []
	for i in range(s._cue_i, cues.size()):
		var q: Array = cues[i]
		if q.size() > 2 and String(q[1]) in ["wake", "advance", "line_guns"] and String(q[2]) == g and not s.cue_done.has(i):
			s.cue_done[i] = true
			s._cue(q)
			ran.append(String(q[1]))
	_hp_say()
	LogBatch.out("SORTIE %.1f the line's quiet (%s, %.0f s in): %s brought on now (%s), not at its time" % [m.mission_t, s.beat.get("id", "?"), s.beat_t, g, ", ".join(ran)])
	return true


## The next wave forming in the distance: the nearest awake formation still standing out there rolls at the hold.
func _stream(hold: Vector3) -> void:
	var ni := int(s.groups.get(obj_group, -1))
	var best := -1
	var bd := INF
	for bi in m.swarm.blobs.size():
		var b: Dictionary = m.swarm.blobs[bi]
		if b.get("asleep", false) or b.get("line", false) or b.get("lurk", false) or b.get("hidden", false) or streamed.has(bi):
			continue
		var d := s._flat(b["pos"], hold)
		if s._advancing.has(bi) and d < STREAM_FROM + 300.0:
			continue  # (already coming, in sight)
		if d < HP_R or d > STREAM_FAR or _mass_alive(b) < HP_MIN:
			continue
		var score := d - (2000.0 if int(b.get("nest", -1)) == ni else 0.0)  # (the valley's own first)
		if score < bd:
			bd = score
			best = bi
	if best < 0:
		if _hp_log:
			LogBatch.out("HOLDPACE %.1f the line's quiet and nothing's left standing within %.0f km to come at it" % [m.mission_t, STREAM_FAR / 1000.0])
		return
	var b: Dictionary = m.swarm.blobs[best]
	var bp: Vector3 = b["pos"]
	var d0 := s._flat(bp, hold)
	if d0 > STREAM_FROM:
		var away := Vector3(bp.x - hold.x, 0.0, bp.z - hold.z).normalized()
		m.swarm.move_formation(b, Vector3(hold.x, 0.0, hold.z) + away * STREAM_FROM)
	streamed[best] = true
	s._advancing[best] = [Vector3(hold.x, 0.0, hold.z), STREAM_V * m.swarm.speed_k, false, 0.0]
	_hp_say()
	LogBatch.out("SORTIE %.1f the line's quiet (%s, %.0f s in): the next wave forms in the distance: formation %d (%d in its mass, group %d) rolls at the line from %.0f m (was %.0f m out)" % [
		m.mission_t, s.beat.get("id", "?"), s.beat_t, best, _mass_alive(b), int(b.get("nest", -1)), minf(d0, STREAM_FROM), d0])


func _hp_say() -> void:
	var w = null
	for x in Game.wing:
		if x is Wingman and int(x.slot) == 3:
			w = x
	if w == null or not w.alive or w.phase != "mech":
		return  # (Three's own line: nobody else says it for her)
	s._queue_line("st_sj_03_more", 0.0, false)
	if Net.online():
		Net.send_sortie_ev("say", {"id": "st_sj_03_more"})


## The bombers called: the streams stand where they are (the bombs fall where the call saw them).
func _stream_halt() -> void:
	for bi in streamed:
		s._advancing.erase(bi)


## A group's Laser-class that can't shoot at the flight right now: [alive, recharging, blind] (blind:
## charged, but the AL clouds stand between it and the flight lead: Chaff.blocks, the beams' own test).
func window_state(ni: int) -> Array:
	var n := 0
	var r := 0
	var b := 0
	for c in m.swarm.lasers:
		if not Swarm.balive(c) or int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) != ni:
			continue
		n += 1
		if m.lasers.recharging(c):
			r += 1
		elif Game.chaff != null and Game.chaff.blocks(s._cpos(c), s.lead.pos):
			b += 1
	return [n, r, b]


func _found(r: float) -> bool:
	if other != null and other.found and m.lasers.nest_state(int(s.groups.get(obj_group, -1)))[0] > 0:
		return true  # (THE OTHER FLIGHT has eyes on them: CP's word puts the flight onto the wave)
	var ni := int(s.groups.get(obj_group, -1))
	for c in m.swarm.lasers:
		if not Swarm.balive(c) or int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) != ni:
			continue
		var w: Vector3 = s._cpos(c)
		if s._flat(w, s.lead.pos) < r or s._flat(w, s.p.pos) < r:
			return true
	return false


# --- the tick ---

## THE FALLING CEILING (REFUGEE (NEW), design roll C: "the ceiling starts at the ops ceiling and lowers as the groups close
## on the town ... computed from the groups' real distance, not a timer"): the story's "ceiling_fall" {group, c, far, near,
## top, low}: once a second, while that group's Laser-class live, the ops ceiling is low..top m by its distance to c
## (near..far m); when they're all dead it's back to top and Taka-1 says so. Logged: SORTIE ceiling.
var _cf_t := 0.0
var _cf_last := -1.0
var _cf_done := false


func _ceiling_fall_tick(dt: float) -> void:
	var cf: Dictionary = s.data.get("ceiling_fall", {}) if s.data.get("ceiling_fall") is Dictionary else {}
	if cf.is_empty() or _cf_done or s.lasers == null:
		return
	_cf_t -= dt
	if _cf_t > 0.0:
		return
	_cf_t = 1.0
	var ni := int(s.groups.get(String(cf.get("group", "")), -1))
	if ni < 0:
		_cf_done = true  # (not rolled: no group)
		return
	var top := float(cf.get("top", LaserNet.OPS_CEIL))
	if int(s.lasers.nest_state(ni)[0]) <= 0:
		s._ops_ceiling = top
		_cf_done = true
		s._cue([0.0, "say", String(cf.get("done_line", "st_rf_01_lasers_done"))])
		if _log:
			LogBatch.out("SORTIE %.1f ceiling: the Laser-class group is dead: the ops ceiling back to %.0f m" % [m.mission_t, top])
		return
	var mid := Vector3.ZERO
	var bl: Array = s.swarm.nest_blobs(ni)
	for b in bl:
		mid += b["pos"]
	mid /= maxf(float(bl.size()), 1.0)
	var c: Vector3 = s.pt(cf.get("c", [0.0, 0.0]))
	var k := clampf((FlightNav.flat(mid, c) - float(cf.get("near", 1500.0))) / maxf(float(cf.get("far", 5000.0)) - float(cf.get("near", 1500.0)), 1.0), 0.0, 1.0)
	var ceil := snappedf(lerpf(float(cf.get("low", 30.0)), top, k), 1.0)
	s._ops_ceiling = ceil
	if _cf_last < 0.0 or absf(ceil - _cf_last) >= 10.0:
		if _cf_last > 0.0 and ceil < _cf_last:
			if evac != null:
				evac._alert("LASER CEILING DOWN TO %d M" % int(ceil))  # (the evacuation's alert line: every machine)
		_cf_last = ceil
		if _log:
			LogBatch.out("SORTIE %.1f ceiling: the Laser-class group %.0f m from the town: the ops ceiling %.0f m" % [m.mission_t, FlightNav.flat(mid, c), ceil])


## THE HEAVY LASER HUNT (REFUGEE (NEW), design roll D: "one wing must go: a long NOE run under its reach, then the Fort and
## the escort, then back. Meanwhile the town has one wing"; the story's "hl_hunt"): once a Heavy Laser-class has fired on a
## ship, Taka-1 takes the flight for it: the story's "@front" (the flight's one route point: MISSION_RULES 1.1) is the
## Heavy Laser-class until it's dead, then back to the waves. CP's and Taka-1's words are StrainWatch's. (SHIDEN taking it
## instead, if the flight stays, comes with the second flight.)
var _hh_t := 0.0


func _hl_hunt_tick(dt: float) -> void:
	if not bool(s.data.get("hl_hunt", false)):
		return
	_hh_t -= dt
	if _hh_t > 0.0:
		return
	_hh_t = 1.0
	var tgt := Vector3.INF
	for hl in HeavyLaser.all:
		if is_instance_valid(hl) and hl.hp > 0.0 and hl.ships_fired:
			tgt = Vector3(hl.pos.x, 0.0, hl.pos.z)
			break
	if tgt != s.front_override:
		if _log:
			LogBatch.out("SORTIE %.1f the Heavy Laser hunt: %s" % [m.mission_t, ("the flight goes for it at (%.0f, %.0f)" % [tgt.x, tgt.z]) if tgt != Vector3.INF else "over: back to the town"])
		s.front_override = tgt


## THE CATAPULT RUN (THE SEAWALL's launch tubes): the player's TSF held on its bore's rail (after its own physics step:
## main ticks the story after the player), CAT_A up to the run's speed, the cockpit shaken all the way; let go CAT_FREE m
## out past the portal, flying NOE at that speed out over the bay.
const CAT_KICK := 1.6  # (the first instant's extra: x 2.6 CAT_A, ~4 g, gone in ~2 s)
const CAT_A := 16.0  # m/s/s (~1.6 g: the v4 bores' 1.4 km, "nice and long": ~700 m to full speed, ~14 s to the mouth)
const CAT_FREE := 30.0
var _cat := {}
var _cat_lock := Vector3.INF  # (held on the shuttle: "cat_lock")
var cat_out_t := -100.0  # (the player shot out of the portal: the test autopilot flies straight on a while, main_debug)
var _tube_cam := false  # (THE TUBE'S VIEW: the chase view put on by "cat_lock", put back by "catapult")


## THE BOX HANGAR'S PLATES (SeawallHangar; the Developer 2026-12-04: "launch catapult platforms for each foot I think we step on"):
## the local pilot walks their own machine up their lane; standing on the spot's middle (within CAPTURE_R, on the legs, no faster
## than CAPTURE_V, its plates home and empty, the deflector behind down) the plates take it: slid square onto them over
## HANGAR_SET s, the foot clamps shut left then right, and held there (_cat_lock, as the tubes' sled) till the "catapult" cue.
## Short of the spot, off to one side, or in another lane: nothing takes it, it walks on. Stepped on after the flight has gone,
## it's shot by itself LATE_AFTER s after the clamps.
const HANGAR_SET := 0.5
var _hangar_set := -1.0  # (being slid square onto the plates: s left)
var _hangar_from := Vector3.ZERO
var _hangar_yaw0 := 0.0
var _hangar_late := -1.0
var hangar_on_t := -1.0  # (mission time the plates took the local pilot: the tests' timings)
var hangar_out_t := -1.0
var _hangar_form := false  # (the formation lock held off in the hall: given back once the pilot's out of it)


func hangar_locked() -> bool:
	return _cat_lock != Vector3.INF or not _cat.is_empty()


## The local pilot's machine held standing on its plates (after its own physics step, each step): on the legs, not NOE, not
## hovering; its units at `thr`, crouched by `crouch`; `ride`: braced, its feet sliding with the plates (the landing slide's legs).
func _hangar_stand(hp: PilotMech, thr: float, crouch: float, ride: bool) -> void:
	if hp.noe:
		hp.set_noe(false)
	hp.hover = false
	hp.grounded = true
	hp.jets_lit = false
	hp.stance = move_toward(hp.stance, 0.0, 0.05)
	hp.throttle = thr
	hp.hop_crouch = crouch
	hp.skidding = ride
	if ride:
		hp.thrust_local = Vector3(0.0, 0.3, -1.0)  # (the nozzles swung back: thrown forward)
	hp.assist = false
	hp.cruise = 0.0
	hp._still_t = 0.0
	hp._slow_t = 0.0
	hp.scraping = 0.0


func _hangar_fire(v: float) -> void:
	var cp: PilotMech = s.p
	var q := SeawallHangar.dl(cp.pos)
	_cat = {"sp": 0.0, "v": v, "d": q.x, "l": q.y, "row": 0, "floor": SeawallSite.tube_o.y, "hangar": true}
	_hangar_late = -1.0
	cp.jolt.emit(1.2)
	m.sfx.play("rs_clamp", 3.0, 0.0)
	m.sfx.play("catapult_launch", 2.0, 0.0)
	if _log:
		LogBatch.out("SORTIE %.1f catapult: the player's plates run down the rails from %.0f m in" % [m.mission_t, q.x])


func _hangar_tick(dt: float) -> void:
	var hg := SeawallHangar.current
	var cp: PilotMech = s.p
	if hg == null or cp == null or not cp.alive or cp.phase != "mech":
		return
	if SeawallHangar.my_lane < 0:
		var st: Array = Story.start_of(mission)
		if st.is_empty() or not SeawallHangar.inside(st[0]):
			return
		SeawallHangar.my_lane = SeawallHangar.lane_of(SeawallHangar.dl(st[0]).y)
		hg.mark_spot(SeawallHangar.my_lane)
		if _log:
			LogBatch.out("SORTIE %.1f hangar: the player's lane %d, %.0f m in" % [m.mission_t, 4 - SeawallHangar.my_lane, SeawallHangar.dl(cp.pos).x])
	if not _cat.is_empty():
		return
	var sp := SeawallHangar.spot(SeawallHangar.my_lane)
	if _cat_lock != Vector3.INF:
		if _hangar_set > 0.0:
			# (slid square onto the plates: the lock below holds it at this point each step)
			_hangar_set -= dt
			var k := 1.0 - clampf(_hangar_set / HANGAR_SET, 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			_cat_lock = _hangar_from.lerp(sp, k)
		if _hangar_late > 0.0:
			_hangar_late -= dt
			if _hangar_late <= 0.0:
				_hangar_fire(SeawallHangar.CAT_V)
		return
	if not SeawallHangar.inside(cp.pos):
		if _hangar_form:
			_hangar_form = false  # (out of the mouth on its own units, no catapult: the formation lock's theirs again)
			m.formation.allowed = m.auto_name == "" or m.auto_name == "formation"
			if hangar_out_t < 0.0:
				hangar_out_t = m.mission_t
			if _log:
				LogBatch.out("SORTIE %.1f hangar: the player out of the hall on their own units" % m.mission_t)
		return
	var flat := Vector2(cp.pos.x - sp.x, cp.pos.z - sp.z).length()
	if flat < SeawallHangar.CAPTURE_R and cp.grounded and not cp.noe and Vector2(cp.vel.x, cp.vel.z).length() < SeawallHangar.CAPTURE_V \
			and absf(cp.pos.y - sp.y) < 3.0 and SeawallHangar.seq != 1 and hg.plates_free(SeawallHangar.my_lane, cp):
		_hangar_from = Vector3(cp.pos.x, sp.y, cp.pos.z)
		_cat_lock = _hangar_from
		_hangar_set = HANGAR_SET
		hangar_on_t = m.mission_t
		m.formation.allowed = false
		m.sfx.play("rs_clamp", 2.0, 0.0)
		cp.jolt.emit(0.5)
		get_tree().create_timer(0.35).timeout.connect(func():
			if is_instance_valid(cp) and _cat_lock != Vector3.INF:
				m.sfx.play("rs_clamp", 1.0, 0.0)
				cp.jolt.emit(0.5))
		if SeawallHangar.flight_gone:
			_hangar_late = SeawallHangar.LATE_AFTER
		if _log:
			LogBatch.out("SORTIE %.1f hangar: the plates take the player %.1f m off the spot's middle (lane %d)%s" % [m.mission_t, flat, 4 - SeawallHangar.my_lane, ", the flight already gone: shot in %.1f s" % SeawallHangar.LATE_AFTER if SeawallHangar.flight_gone else ""])


func _cat_tick(dt: float) -> void:
	if SeawallSite.hangar:
		_hangar_tick(dt)
	if _cat_lock != Vector3.INF and _cat.is_empty() and SeawallSite.tube_o != Vector3.INF and s.p != null and s.p.alive:
		var hp: PilotMech = s.p
		var hin := SeawallSite.tube_in
		hp.pos = _cat_lock
		hp.vel = Vector3.ZERO
		# (the Developer's playtest 2026-11-09, "im taking shuddeirng hits whilst waiting on the launch paltform": stood still in NOE at the
		# floor the machine's own auto-drop flared it upright every NOE_STILL_T s and this put it back: two hard jolts with their thumps, over and over)
		hp._still_t = 0.0
		hp._slow_t = 0.0
		hp.yaw = atan2(hin.x, hin.y)
		if SeawallSite.hangar and _hangar_set > 0.0:
			hp.yaw = lerp_angle(hp.yaw_target, hp.yaw, clampf(dt * 8.0, 0.0, 1.0))  # (turned square to the rails as it's slid on)
		hp.yaw_target = hp.yaw
		hp.pitch = 0.0
		hp.roll = 0.0
		if SeawallSite.hangar:
			# (THE BOX HANGAR's plates: stood on them, a foot on each, on the legs and a little crouched, the units idling once
			# the clearance is on; not the tubes' NOE crouch over a sled: 2026-12-04, "platforms for each foot I think we step on")
			_hangar_stand(hp, 0.35 if SeawallHangar.seq == 3 else 0.0, 0.5 if SeawallHangar.seq == 3 else 0.0, false)
			return
		hp.grounded = false
		hp.set_noe(true)
		hp.assist = false
		hp.cruise = 0.0
		# (the Developer's playtest 2026-11-28 #1, "cockpit shaking like mad" on the sled: with the terrain assist off the machine sank
		# onto the sled every step, and NOE's floor contact set scraping 1.0, the cockpit's hardest rumble. Held here: no scrape)
		hp.scraping = 0.0
	if _cat.is_empty():
		return
	_cat_lock = Vector3.INF
	var cp: PilotMech = s.p
	if cp == null or not cp.alive or SeawallSite.tube_o == Vector3.INF:
		_cat = {}
		m.tube_cam = false
		return
	# (THE KICK, 2026-11-13: "time the ... catapult launch a bit better": it eased off the mark at 1.6 g; now it's thrown, ~4 g
	# off the clamps falling back to CAT_A over the first couple of seconds)
	_cat["t"] = float(_cat.get("t", 0.0)) + dt
	var hgr := bool(_cat.get("hangar", false))  # (THE BOX HANGAR's plates: a short hard stroke, SeawallHangar.CAT_A, let go at the mouth)
	var sp := minf(float(_cat["sp"]) + ((SeawallHangar.CAT_A if hgr else CAT_A * (1.0 + CAT_KICK * exp(-float(_cat["t"]) / 0.9)))) * dt, float(_cat["v"]))
	var d := float(_cat["d"]) - sp * dt
	_cat["sp"] = sp
	_cat["d"] = d
	var o := SeawallSite.tube_o
	var tin := SeawallSite.tube_in
	var at := Vector2(o.x, o.z) + tin * d + SeawallSite.tube_lat * float(_cat["l"])
	var out := Vector3(-tin.x, 0.0, -tin.y)
	cp.pos = Vector3(at.x, float(_cat["floor"]) + (SeawallSite.SLED_TOP if d > SeawallSite.SLED_STOP else 2.0), at.y)
	if hgr:
		cp.pos.y = float(_cat["floor"]) + (SeawallHangar.PLATE_TOP if d > 0.0 else 1.5)
	else:
		SeawallSite.tube_cat(d, float(_cat["l"]), int(_cat["row"]))
	cp.vel = out * sp
	cp.yaw = atan2(-out.x, -out.z)
	cp.yaw_target = cp.yaw
	cp.pitch = 0.0
	cp.roll = 0.0
	if hgr and d > 0.0:
		_hangar_stand(cp, 1.3, 0.6, true)  # (riding its plates down the rails: on its feet, braced, the units flat out)
	else:
		cp.grounded = false
		cp.set_noe(true)
		cp.assist = false
		cp.cruise = 1.0
	cp.scraping = 0.0  # (on the rail, not on the floor: the run's shake is the shuttle's jolts below, #1 2026-11-28)
	if fmod(m.mission_t, 0.25 if hgr else 0.5) < dt:
		cp.jolt.emit(0.25 + 0.35 * sp / maxf(float(_cat["v"]), 1.0))  # (the shuttle hammering down the rail)
	if d < (SeawallHangar.RELEASE_D if hgr else -CAT_FREE):
		if hgr:
			hangar_out_t = m.mission_t
			cp.skidding = false
			cp.hop_crouch = 0.0
			cp.grounded = false
			cp.set_noe(true)
			cp.assist = false
			cp.cruise = 1.0
			_hangar_form = false
		cp.vel = out * sp + Vector3(0.0, 4.0, 0.0)
		cp.jolt.emit(1.0)
		if _log:
			LogBatch.out("SORTIE %.1f catapult: the player out of the portal at %.0f m/s" % [m.mission_t, sp])
		cat_out_t = m.mission_t
		_cat = {}
		m.tube_cam = false  # (clear of the tube: the chase view's own again)
		if _tube_cam:
			_tube_cam = false
			if m.chase and not m.cinema:
				m._toggle_chase()  # (the sled put the view out behind: back in the seat, out over the sea)
		m.formation.allowed = m.auto_name == "" or m.auto_name == "formation"


## The forced breach still waiting for the BETA (Story._next: the beat's "t" waits with it), never past its cap.
func breach_waits() -> bool:
	return not _breach_wait.is_empty() and m.mission_t < float(_breach_wait[1]) + 1.0


func _evac_when_tick() -> void:
	for i in range(_evac_q.size() - 1, -1, -1):
		if m.mission_t >= float(_evac_q[i][0]):
			var q: Array = _evac_q[i][1]
			_evac_q.remove_at(i)
			s._cue(q)
	if _evac_when.is_empty() or SeawallSite.current == null:
		return
	var w := SeawallSite.current
	var low := w.failing(float(_evac_when["k"]))
	var why := ""
	if w.breaches() > 0:
		why = "a breach"
	elif low >= int(_evac_when["n"]):
		why = "%d segments under %.0f %%" % [low, float(_evac_when["k"]) * 100.0]
	elif m.mission_t >= float(_evac_when["cap"]):
		why = "time (%d under %.0f %%)" % [low, float(_evac_when["k"]) * 100.0]
	if why == "":
		return
	if _log:
		LogBatch.out("SORTIE %.1f the wall's failing (%s, integrity %.2f): the evacuation ordered" % [m.mission_t, why, w.integrity()])
	for q in _evac_when["cues"]:
		var at: float = m.mission_t + float(q[0])
		_evac_q.push_front([at, q])
	_evac_when = {}


func tick(dt: float) -> void:
	var _hq := Hitch.t()  # (--cpuprof / --hitchlog: the sortie layer's parts, mission.sortie.*)
	_ceiling_fall_tick(dt)
	_hl_hunt_tick(dt)
	_fort_keep_tick(dt)
	_evac_when_tick()
	if not _breach_wait.is_empty() and m.mission_t >= _breach_look:  # (by the clock: a frame count's multiple never came up with the mission on the odd ticks, --half-ai)
		_breach_look = m.mission_t + 0.5
		cue(_breach_wait[0])
	_cat_tick(dt)
	_hq = Hitch.lap2("mission.sortie.ceiling_hl", _hq)  # (the helpers split up: THE SEAWALL's wave-launch hitch hunt, 2026-11-04)
	if evac != null:
		evac.tick(dt)
		if evac.lost_all and authority():
			_convoys_lost_out()
	_hq = Hitch.lap2("mission.sortie.evac", _hq)
	if captain != null:
		captain.tick(dt)
	if cw_el != null:
		cw_el.tick(dt)
	if hunt != null:
		hunt.tick(dt)
		hunt.tick_fx(dt)
	if chatter != null:
		chatter.tick(dt)
	_hq = Hitch.lap2("mission.sortie.captain_hunt", _hq)
	if drift != null:
		drift.tick(dt)
	if fight != null:
		fight.tick(dt)
	if relief != null:
		var _rq := Hitch.ts()
		relief.tick(dt)
		Hitch.lap_s("mission.sortie.relief", _rq)
	if divers != null:
		var _dq := Hitch.ts()
		divers.tick(dt)
		Hitch.lap_s("mission.sortie.divers", _dq)
	if strains != null:
		strains.tick(dt)
	_hq = Hitch.lap2("mission.sortie.strains", _hq)
	if other != null:
		var ot0 := Time.get_ticks_usec()
		other.tick(dt)
		m._prof("otherwing", ot0)  # (--prof / --cpuprof: its lead and its rules, not its machines: those are "wingmen")
	_hq = Hitch.lap2("mission.sortie.otherwing", _hq)
	if _sky_t >= 0.0 and m.mission_t >= _sky_t:
		_sky_t = -1.0
		_sky_log("%.0f s after" % SKY_LOG_AFTER)
	if not hunt_done and s.p.alive and m.mission_t - _sky_look_t >= 1.0:
		# (the SKY line's "before": a look 1-2 s back, while the job's last ones were still up)
		_sky_look_t = m.mission_t
		_sky_before = _sky_last
		_sky_last = s.lasers.ceiling - s.p.ground_h
	for i in range(_barrages.size() - 1, -1, -1):
		if m.mission_t >= float(_barrages[i][1]):
			Game.allies.order(String(_barrages[i][0]), "silent")
			if _log:
				var al = Game.allies
				LogBatch.out("SORTIE %.1f fire mission over: %s (Laser-class shots so far %d; the guns' rounds this mission: %d fired, %d burned, %d landed)" % [m.mission_t, _barrages[i][0], m.lasers.shots_fired,
					al.ind_fired, al.ind_burned, al.ind_landed])
			_barrages.remove_at(i)
	_hq = Hitch.lap2("mission.sortie.helpers", _hq)
	for i in range(_al.size() - 1, -1, -1):
		if m.mission_t >= float(_al[i][0]):
			_al_burst(_al[i][1], float(_al[i][2]), int(_al[i][3]))
			_al.remove_at(i)
	_hq = Hitch.lap2("mission.sortie.al_rounds", _hq)
	_hud_window()
	_danger_tick()
	_hq = Hitch.lap2("mission.sortie.danger", _hq)
	_nest_log(dt)
	_kill_calls()
	_hq = Hitch.lap2("mission.sortie.kill_calls", _hq)
	if _pace_audit and authority():
		_pace_audit_tick(dt)
	if authority():
		_sat_tick(dt)
		_fire_watch(dt)
	_fire_tick()
	_winddown_tick(dt)
	_allies_note_tick(dt)
	if authority():
		_support_tick(dt)
		_line_guns_tick(dt)
		_battery_tick(dt)
	_hq = Hitch.lap2("mission.sortie.guns", _hq)
	if _ace and authority():
		_ace_tick(dt)
	_test_supply()
	if authority():
		_nest_dead_tick()
		if director != null and not DebugScenes.inspect:  # (INSPECT: no waves)
			_hq = Hitch.lap2("mission.sortie.nest_dead", _hq)
			director.tick(dt)
			_hq = Hitch.lap2("mission.sortie.director", _hq)
	_hold_pace_tick(dt)
	_sup_t -= dt
	if _sup_t <= 0.0:
		_sup_t = SUPPLY_EVERY
		_supply_eval()
		if _log and fmod(m.mission_t, 30.0) < SUPPLY_EVERY:
			var ws := ""
			for w in Game.wing:
				if w is Wingman:
					ws += "  %s %s prop %.0f ammo %.0f%% %.0f m" % [w.callsign, ("up" if w.phase == "mech" else w.phase) if w.alive else "KIA", w.propellant, w.ammo_frac() * 100.0, s._flat(w.pos, s.p.pos)]
			LogBatch.out("SUPPLY %.0f lowest %.1f%% (joker %.1f, bingo %.1f) rounds you %.0f%% flight %.0f%%%s" % [m.mission_t, lowest_prop, joker, bingo, player_ammo * 100.0, flight_ammo * 100.0, ws])
		if authority():
			_wing_home()
			_solo_rules()
			_supply_rules()
		elif Net.online():
			Net.send_sortie_ev("supply", {"prop": s.p.propellant, "ammo": player_ammo})
	if _human_call_t >= 0.0:
		_human_prompt(dt)
	if solo_gone() and (authority() or Net.online()):
		_solo_tick(dt)  # (a guest's own way home too: _solo_settle)
	if authority():
		_pod_home_tick()
		_stranded_tick(dt)


## --- The fight for the Laser-class, readable (the kill stage) ---
## The Laser-class come in groups of four (a herd each; the player hears "Laser-class groups" and,
## for the whole, a mobile wave: never a "nest"). When a GROUP is wiped out and others remain, the
## flight lead barks how many groups are left (st_sj_0<n>_lzg_<k>: k = 3, 2, or 1 = "last group!"):
## the SL is whoever sl() names (slot 01, or the acting lead when 01 is down), and only an AI SL
## counts: a human SL counts for himself, CP never counts (the Developer, 2026-10-10: "ditch CP
## countdown, just have the SL bark the number of laser groups left"). A generated SL speaks its own
## take (data/pilot_pool.json map st_sj_0{n}_lzg_<k> -> sl_lzg_<k>). A single kill gets at most the
## wingman's own shout (st_sj_02/03_lzkill: a Zero wing take, or a generated pilot's "kill" bark),
## and sparse: LZ_CALL_GAP per pilot, LZ_WING_GAP across the wing, none in the breath of a group
## count. The waypoint's NEAR marker is the group being hunted, labelled with how many are left in it.
## Runs on every machine (the deaths reach every machine; the calls only where the speaker is an AI).
var _lz_left := -1
var _lz_total := 0
var _lz_groups := -1  # groups with a living Laser-class at the last look
var _lz_blob := -1
var _lz_dead := {}  # creature id -> true (already counted)
var _lz_call_t := {}  # slot -> mission t of its last kill call
var _lz_wing_t := -100.0  # mission t of the wing's last kill call
const LZ_CALL_GAP := 20.0
const LZ_WING_GAP := 9.0


func _kill_calls() -> void:
	if String(s.beat.get("id", "")) != "kill_in":
		return
	if bool(s.beat.get("kills_all", false)):
		return  # (a count kill, CULLING: no Laser-class group marked or counted down, the Developer 2026-12-06: "the culling mission had a laser pack to laser pack mission structure")
	var ni := int(s.groups.get(obj_group, -1))
	var left := 0
	var per := {}
	var fresh: Array = []
	for c in m.swarm.lasers:
		if int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) != ni:
			continue
		if Swarm.balive(c):
			left += 1
			per[int(Swarm.bblob(c))] = int(per.get(int(Swarm.bblob(c)), 0)) + 1
		elif not _lz_dead.has(int(c["id"])):
			_lz_dead[int(c["id"])] = true
			if _lz_left >= 0:
				fresh.append(c)
	if _lz_left < 0:
		_lz_left = left
		_lz_total = left
		_lz_groups = per.size()
	# The marker: the group the flight's going for, and how many are left in it.
	var wp: Vector3 = s._waypoint()
	var herd := -1
	var hd := INF
	for b in per:
		var d := s._flat(m.swarm.blobs[b]["pos"], wp)
		if d < hd:
			hd = d
			herd = b
	if herd >= 0 and not s.detour.has("pt"):  # (the lead's off to the resupply: the marker's on that, and read LASER-CLASS over the canisters; a player, NDIV-8X)
		m.hud.set_marker("near", 120.0, false, "LASER-CLASS x%d" % int(per[herd]))
		if herd != _lz_blob:
			if _lz_blob >= 0 and m.hud.marker != null:
				m.hud.marker.designate()  # (the next group: the marker flashes up on it)
			_lz_blob = herd
	var groups := per.size()
	if fresh.is_empty() or left >= _lz_left:
		_lz_left = left
		_lz_groups = groups
		return
	var group_done := groups < _lz_groups
	_lz_left = left
	_lz_groups = groups
	var bys: Array = []
	for c in fresh:
		bys.append(str(int(c.get("by", 0))))
	var line := ""
	if group_done and left > 0 and other != null and OtherWing.owns(int(fresh[fresh.size() - 1].get("by", 0))):
		line = "(the other flight's: its lead counts it)"  # (THE OTHER FLIGHT's group: OtherWing._group_down says the count)
	elif group_done and left > 0:
		# The SL's group count (an AI SL that's up: slot 01, or the acting lead).
		var who := sl()
		if bool(who[1]) and int(who[0]) >= 1 and int(who[0]) <= 3:
			line = "st_sj_%02d_lzg_%d" % [int(who[0]), mini(groups, 3)]
			_drop_counts()
			s._say(line, true)  # (urgent: a count that waits behind the chatter is a lie by the time it plays)
	if line == "" and left > 0 and m.mission_t - _lz_wing_t > LZ_WING_GAP:
		for c in fresh:
			var by := int(c.get("by", 0))
			if by < 2 or by > 3 or m.mission_t - float(_lz_call_t.get(by, -100.0)) <= LZ_CALL_GAP:
				continue
			for w in Game.wing:
				if w is Wingman and w.slot == by and w.alive:
					_lz_call_t[by] = m.mission_t
					_lz_wing_t = m.mission_t
					line = "st_sj_%02d_lzkill" % by
					s._say(line)
					break
			if line != "":
				break
	if _log:
		LogBatch.out("SORTIE %.1f Laser-class down (by slot %s): %d of %d left, %d group%s left%s -> %s" % [m.mission_t, ",".join(bys), left, _lz_total, groups, "" if groups == 1 else "s",
			" (a group finished)" if group_done else "", line if line != "" else "-"])


## A group count still waiting (in the story's queue or the radio's) is stale once a newer one's due.
func _drop_counts() -> void:
	s._queue = s._queue.filter(func(q): return not _is_count(String(q[1])))
	if m.radio != null:
		m.radio.queue = m.radio.queue.filter(func(q): return not _is_count(String(q[0])))


static func _is_count(id: String) -> bool:
	return id.begins_with("st_sj_") and id.contains("_lzg_")


## --- Fire support on the nest during the assault (the grade's "nest_support"; the kill beat's
## "nest_support" cue): where the roll had guns (its arty pick in "arty"), the corps battery keeps
## firing on the far side of the herd being hunted ("back" m beyond its Laser-class, "r" m round),
## re-laid on the next herd as they fall, for "secs" s. The Laser-class burn what they can see and
## recharge: the window opens while the flight is at the nest (LASERS RECHARGING, the SL's "NOW!");
## what lands thins the herd. Check fire (the guns go cold) when the flight is within "danger" m of
## the aim, or the nest is down.
var _sup := {}  # the support running: {until, next, cfg, aim}


func _nest_support_start() -> void:
	var cfg: Dictionary = s.data.get("nest_support", {})
	if cfg.is_empty() or not authority():
		return
	var pick := String(mission.get("sortie_roll", {}).get("picks", {}).get("arty", ""))
	if not (pick in cfg.get("arty", [])):
		return
	_sup = {"until": m.mission_t + float(cfg.get("secs", 60.0)), "next": 0.0, "cfg": cfg, "aim": Vector3.INF}
	# (CP's "timed to your run... rounds land just ahead of you, keep coming!": the flight is going in, in
	# jump mode; the old "Thirty seconds to splash. Hold short and stay low." told it to stop)
	s._queue.append([m.mission_t, "st_sj_cp_firemission_go", false, m.mission_t + FIRE_LINE_LIFE])  # (through the story's queue: the hunt done, it's dropped, not said over a dead wave)
	s._queue.append([m.mission_t + 0.3, "st_sj_fd_shot", false, m.mission_t + FIRE_LINE_LIFE * 2.5])  # ("Rounds on the way!" now or never: it went out 36 s late, the hunt over)
	if _log:
		LogBatch.out("SORTIE %.1f nest support: the battery on the nest for %.0f s (arty %s)" % [m.mission_t, float(cfg.get("secs", 60.0)), pick])


func _support_tick(dt: float) -> void:
	if _sup.is_empty():
		return
	var cfg: Dictionary = _sup["cfg"]
	if m.mission_t >= float(_sup["until"]) or hunt_done:
		_support_stop("time")
		return
	var danger := float(cfg.get("danger", 260.0))
	var aim0: Vector3 = _sup["aim"]
	var close := aim0 != Vector3.INF and (s._flat(s.lead.pos, aim0) < danger or s._flat(s.p.pos, aim0) < danger)
	_sup["next"] = float(_sup["next"]) - dt
	if float(_sup["next"]) > 0.0 and not close:
		return
	_sup["next"] = 12.0 if not close else 4.0
	var herd: Vector3 = s._laser_herd_point(int(s.groups.get(obj_group, -1)))
	var away := Vector3(herd.x - s.lead.pos.x, 0, herd.z - s.lead.pos.z)
	var aim := herd + (away.normalized() * float(cfg.get("back", 120.0)) if away.length() > 1.0 else Vector3.ZERO)
	_sup["aim"] = aim
	_barrages = _barrages.filter(func(b): return not (String(b[0]) in ["battery_guns", "battery_rockets"]))
	if s._flat(s.lead.pos, aim) < danger or s._flat(s.p.pos, aim) < danger:
		# Danger close: check fire (cold) until the flight is clear of where the next rounds would fall.
		if not bool(_sup.get("cold", false)):
			_sup["cold"] = true
			Game.allies.order("battery_guns", "silent")
			Game.allies.order("battery_rockets", "silent")
			if _log:
				LogBatch.out("SORTIE %.1f nest support: check fire, the flight is danger close" % m.mission_t)
		return
	_sup["cold"] = false
	var secs: float = float(_sup["until"]) - m.mission_t
	_barrage("battery_guns", aim, float(cfg.get("r", 120.0)), secs)
	_barrage("battery_rockets", aim, float(cfg.get("r", 120.0)) * 1.2, secs)


func _support_stop(why: String) -> void:
	if _sup.is_empty():
		return
	_sup = {}
	_barrages = _barrages.filter(func(b): return not (String(b[0]) in ["battery_guns", "battery_rockets"]))
	if Game.allies != null and authority():
		Game.allies.order("battery_guns", "silent")
		Game.allies.order("battery_rockets", "silent")
	if _log:
		LogBatch.out("SORTIE %.1f nest support over (%s): Laser-class shots so far %d" % [m.mission_t, why, m.lasers.shots_fired])

## The fight for the nest in the log (every NEST_LOG_EVERY s in the kill stage): per herd its living
## Laser-class (broken off the mass / recharging), the player's and each wingman's distance to the
## nearest living one and what each wingman is shooting at.
const NEST_LOG_EVERY := 5.0
var _nest_log_t := 0.0


func _nest_log(dt: float) -> void:
	if not _log or String(s.beat.get("stage", "")) != "kill":
		return
	_nest_log_t -= dt
	if _nest_log_t > 0.0:
		return
	_nest_log_t = NEST_LOG_EVERY
	var ni := int(s.groups.get(obj_group, -1))
	var per := {}
	var live: Array = []
	for c in m.swarm.lasers:
		if not Swarm.balive(c) or int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) != ni:
			continue
		var e: Array = per.get(int(Swarm.bblob(c)), [0, 0, 0])
		e[0] += 1
		e[1] += 1 if Swarm.bdet(c) else 0
		e[2] += 1 if m.lasers.recharging(c) else 0
		per[int(Swarm.bblob(c))] = e
		live.append(s._cpos(c))
	var near := func(at: Vector3) -> float:
		var bd := INF
		for q in live:
			bd = minf(bd, s._flat(q, at))
		return bd
	var herds := ""
	for b in per:
		herds += " h%d %d(%d out, %d rech)" % [b, per[b][0], per[b][1], per[b][2]]
	var ws := ""
	for w in Game.wing:
		if w is Wingman:
			if not w.alive:
				ws += "  %s KIA" % w.callsign
				continue
			var tk := String(Swarm.bkind_or(w._target, "-")) if not w._target.is_empty() and Swarm.balive_or(w._target, false) else "-"
			ws += "  %s %.0fm %s hp%.0f%%%s" % [w.callsign, near.call(w.pos), tk, w.parts.get("torso", 1.0) * 100.0 / float(PilotMech.PART_MAX.get("torso", 1.0)), " DOWN" if w.downed else ""]
	LogBatch.out("NEST %.0f lasers %d:%s | you %.0fm%s |%s | active %d" % [m.mission_t, live.size(), herds, near.call(s.p.pos), "" if s.p.alive else " KIA", ws, m.swarm._active.size()])


## --sortie-ace (tests: chaining every stage, not difficulty): in the kill stage, a Laser-class of
## the objective within ACE_R of the player dies every ACE_EVERY s (as if a good pilot got to it),
## so a test run always gets past the nest; everything else is as real as ever.
const ACE_R := 1400.0
const ACE_EVERY := 3.0
var _ace := "--sortie-ace" in OS.get_cmdline_user_args()
var _ace_t := 0.0


func _ace_tick(dt: float) -> void:
	# (the hunt's kill stage, or any beat waiting on a group's Laser-class: REFUGEE EXTRACTION's high ground)
	var grp := obj_group
	if String(s.beat.get("stage", "")) != "kill":
		grp = String(s.beat.get("until", {}).get("lasers_dead", ""))
	if grp == "" or not s.p.alive:
		return
	_ace_t -= dt
	if _ace_t > 0.0:
		return
	_ace_t = ACE_EVERY
	var ni := int(s.groups.get(grp, -1))
	var best = null
	var bd := ACE_R
	for c in m.swarm.lasers:
		if Swarm.balive(c) and int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni:
			var d := s._flat(s._cpos(c), s.p.pos)
			if d < bd:
				bd = d
				best = c
	if best != null:
		m.swarm.hit(best, 99999.0, Vector3.ZERO, s.p.slot)
		LogBatch.out("SORTIE %.1f (ace) a Laser-class %.0f m off goes down: %d left" % [m.mission_t, bd, m.lasers.nest_state(ni)[0]])


## Tests: --sortie-bingo-at=<s> drains the test pilot's tank to just under the bingo it's working to
## at mission time s (the withdrawal); --sortie-dry-at=<stage>[:<s>] empties every rifle in the flight
## s seconds into that stage (the no-ammo recall). Printed: SORTIE TEST ...
var _bingo_at := -1.0
var _dry_at := ""
var _dry_s := 0.0
var _dry_done := false
var _stage_t := {}


func _test_supply() -> void:
	if _bingo_at < 0.0 and _dry_at == "" and not _test_args_read:
		_test_args_read = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--sortie-bingo-at="):
				_bingo_at = float(a.substr(18))
			elif a.begins_with("--sortie-call-at="):
				_call_at = float(a.substr(17))  # (the player, as the SL, presses O then)
			elif a.begins_with("--sortie-alone-at="):
				_alone_at = float(a.substr(18))  # (every AI wingman lost then: the player is the acting SL)
			elif a.begins_with("--sortie-dry-at="):
				var q := a.substr(16)
				_dry_at = q.get_slice(":", 0)
				_dry_s = float(q.get_slice(":", 1)) if q.contains(":") else 5.0
	if _alone_at >= 0.0 and m.mission_t >= _alone_at:
		_alone_at = -1.0
		for w in Game.wing:
			if w is Wingman and w.alive:
				w.alive = false
				w.cause = "TEST"
				w.visible = false
		LogBatch.out("SORTIE TEST %.1f: the AI wing is gone: the player is the acting SL (%s)" % [m.mission_t, str(sl())])
	if _call_at >= 0.0 and m.mission_t >= _call_at:
		_call_at = -1.0
		LogBatch.out("SORTIE TEST %.1f: O (the SL's call), prompt '%s'" % [m.mission_t, m.hud.prompt_text])
		sl_call()
	var st := String(s.beat.get("stage", ""))
	if not _stage_t.has(st):
		_stage_t[st] = m.mission_t
	if _bingo_at >= 0.0 and m.mission_t >= _bingo_at:
		_bingo_at = -1.0
		_supply_eval()
		s.p.propellant = maxf(bingo - 0.5, 0.5)
		LogBatch.out("SORTIE TEST %.1f: the tank drained to %.1f%% (bingo %.1f%%)" % [m.mission_t, s.p.propellant, bingo])
	if _dry_at != "" and not _dry_done and st == _dry_at and m.mission_t - float(_stage_t[st]) >= _dry_s:
		_dry_done = true
		for g in m.weapons.guns.get("arms", []):
			if g.has("mag"):
				g["left"] = 0
				g["spare"] = 0
		for w in Game.wing:
			if w is Wingman:
				w.ammo["rifle"] = [0, 0]
				w.spare_mags = [0, 0]
		LogBatch.out("SORTIE TEST %.1f: every rifle in the flight emptied (stage %s)" % [m.mission_t, st])


var _test_args_read := false
var _call_at := -1.0
var _alone_at := -1.0


## The AL rounds: chaff clouds over the target (every machine draws its own: Net sends it as chaff).
func _al_burst(at: Vector3, r: float, n: int) -> void:
	if Game.chaff == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 7.0 + at.z)
	for k in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r
		var q := at + Vector3(sin(a) * d, 0, cos(a) * d)
		q.y = Terrain.height(q.x, q.z) + 120.0
		Game.chaff._cloud(q)
	if _log:
		LogBatch.out("SORTIE %.1f AL rounds: %d chaff clouds over (%.0f, %.0f)" % [m.mission_t, n, at.x, at.z])
	if authority() and Net.online():
		Net.send_sortie_ev("al", {"x": at.x, "z": at.z, "r": r, "n": n})


## LASERS RECHARGING on the HUD while the objective's Laser-class are cycling (the window).
var _blind_t := -1.0
var _blind_n := 0


func _hud_window() -> void:
	if hunt_done or s.timer > 0.0:
		return
	var st: Array = m.lasers.nest_state(int(s.groups.get(obj_group, -1)))
	# (THE AL SHELLS: the window as the salvo really made it, readable: the ones blind under the clouds that formed over
	# or near them counted with the recharging ones; looked at twice a second)
	if m.mission_t - _blind_t >= 0.5:
		_blind_t = m.mission_t
		_blind_n = int(window_state(int(s.groups.get(obj_group, -1)))[2]) if Game.chaff != null and not Game.chaff.clouds.is_empty() else 0
	if int(st[1]) > 0 or _blind_n > 0:
		m.hud.objective_note = ("LASERS RECHARGING %d/%d" % [int(st[1]), int(st[0])]) + ((" - %d SCATTERED BY CHAFF" % _blind_n) if _blind_n > 0 else "")
		_window_t = m.mission_t
		# In the fight for the wave, half of them cycling at once is the moment: the SL calls it
		# (once in a while; the arty stage's own beats call the barrage's window). Every machine
		# (the Laser-class' recharge reaches every machine): the SL's voice, never CP's.
		if String(s.beat.get("stage", "")) == "kill" and int(st[0]) > 1 and float(st[1]) / float(st[0]) >= 0.5 \
				and m.mission_t - _go_call_t > 40.0:
			_go_call_t = m.mission_t
			sl_window()
	elif m.mission_t - _window_t < 0.6:
		m.hud.objective_note = ""


# --- supply: joker, bingo, winchester ---

func _player_rounds() -> int:
	var n := 0
	if m.weapons == null:
		return 0
	for g in m.weapons.guns.get("arms", []):
		if g.has("mag"):
			n += Weapons.rounds_total(g)
	return n


## The hand guns' full load as it stands (Weapons._pool_hip_mags: one gun in hand carries both hips' magazines).
func _player_full() -> int:
	var n := 0
	if m.weapons == null:
		return 0
	for g in m.weapons.guns.get("arms", []):
		if g.has("mag"):
			n += int(g.get("ammo", 0))
	return n


func _supply_eval() -> void:
	# (a test autopilot flying the player's machine doesn't count for joker / bingo: it can sit buried in a herd and
	# burn its tank dry, which aborted a test run at 3 min, the Developer 2026-11-17 "Yes, fix it". The AI wing's tanks
	# still count, and a human's always do)
	var mine: bool = s.p.alive and s.p.phase == "mech" and m.auto_name == "" and not solo_gone()
	var lo := s.p.propellant if mine else 100.0
	_flight_n = 1 if mine else 0
	_bingo_n = 1 if mine and lo <= bingo else 0
	var am: Array = []
	player_ammo = float(_player_rounds()) / maxf(_player_full(), 1.0) if _player_load > 0 else 1.0
	if s.p.alive and s.p.phase == "mech":
		am.append(player_ammo)
	for w in Game.wing:
		if not w.alive or w.phase != "mech" or OtherWing.owns(w.slot):  # (the other flight's tanks are its own)
			continue
		if w is Wingman:
			if (w as Wingman).going_home:
				continue  # (legless and pulling out for good: out of the fight, her tank no longer the flight's joker / bingo.
				# The Developer 2026-11-17: a rookie test run aborted on bingo because three legless wingmen's tanks ran low on the way home)
			lo = minf(lo, w.propellant)
			am.append(w.ammo_frac())
			_flight_n += 1
			if w.propellant <= bingo:
				_bingo_n += 1
		elif reports.has(w.slot):
			lo = minf(lo, float(reports[w.slot][0]))
			am.append(float(reports[w.slot][1]))
	lowest_prop = lo
	_others_ammo = 0.0
	for k in range(1 if s.p.alive and s.p.phase == "mech" else 0, am.size()):
		_others_ammo = maxf(_others_ammo, float(am[k]))
	var sum := 0.0
	for a in am:
		sum += a
	flight_ammo = sum / maxf(am.size(), 1)
	# Bingo: never later than BINGO_MIN; earlier if getting home takes more.
	var home: Vector3 = s.points.get("extract", s.points.get("home", s.lead.pos))
	var need := s._flat(s.lead.pos, home) / TRANSIT_SPEED * PilotMech.NOE_BURN * s.p.burn_scale
	bingo = maxf(BINGO_MIN, need * BINGO_MARGIN)
	joker = bingo + JOKER_OVER


# --- THE SOLO WITHDRAWAL ---
## (the Developer 2026-11-20: "if im damaged and lose fuel it shouldnt bingo the entire mission"; "allow an option to refuse order to
## retreat here and carry on mission solo"; "I should be allowed to retreat solo in this case and mission is rolled after to see who
## lives, succeeds, if mission fails etc"; refusing: "debrief note and misconduct strike but with credit if you finish the mission and
## complete the objective"; the roll "harsh but fair")
## One pilot's tank at bingo is that pilot's problem, not the flight's: an AI wingman peels off for home alone (Wingman._go_home),
## the player is ordered home alone by CP (solo_order: the HUD's RTB ALONE, the waypoint home, the flight's pace and follow calls
## off them). The flight aborts only with most of it at bingo. The player asks to withdraw (RADIO WHEEL > CP, bingo / winchester)
## and isn't the lead: the same, alone. Ordered (not asked): SOLO_REFUSE_S s to refuse on the wheel (CP > NEGATIVE, STAYING IN):
## a strike (Misconduct.refused_order) and a debrief note; the mission's own credit stands if it's done. Gone home: SOLO_HOME_R
## from home, or SOLO_CLEAR_M off the flight for SOLO_CLEAR_T s: the rest of the sortie is rolled (AfterAction, "withdrawn": the
## flight presses on one pilot short), the debrief.
const SOLO_REFUSE_S := 15.0
const SOLO_HOME_R := 2500.0
const SOLO_HIVE_R := 400.0
const HIVE_ABORT_S := 20.0  # s from a withdrawal inside a Hive to the debrief
const SOLO_CLEAR_M := 5000.0
const SOLO_CLEAR_T := 20.0
const PERMIT_WHY := {"bingo": "BINGO FUEL", "winchester": "OUT OF AMMUNITION", "lost": "FLIGHT LOST", "damage": "BATTLE DAMAGE"}
var solo := {}  # {why, t0, open_until, state: "out" | "refused" | "settled", asked}
var _bingo_n := 0
var _flight_n := 0
var _solo_clear := 0.0


## Is the player gone home alone (ordered or asked, not refused)?
func solo_gone() -> bool:
	return String(solo.get("state", "")) in ["out", "settled"]


## May the player still refuse the order home (the wheel's CP > NEGATIVE, STAYING IN)?
func solo_refusable() -> bool:
	return String(solo.get("state", "")) == "out" and not bool(solo.get("asked", false)) and m.mission_t < float(solo.get("open_until", -1.0))


func solo_home() -> Vector3:
	return s.points.get("home", s.points.get("extract", s.points.get("start", s.lead.pos)))


## Tests: --solo-bingo-at=T (at mission time T the player's tank drops to just under bingo), --solo-refuse (refused 3 s after
## the order), --solo-settle=S (settled S s after the order, wherever the player is).
func _solo_test() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--solo-bingo-at=") and solo.is_empty() and m.mission_t >= float(a.substr(16)) and s.p.propellant > bingo:
			s.p.propellant = maxf(bingo - 0.5, 0.5)
			LogBatch.out("SORTIE %.1f (test) the player's tank down to %.1f%% (bingo %.1f%%)" % [m.mission_t, s.p.propellant, bingo])
		if a == "--solo-refuse" and solo_refusable() and m.mission_t >= float(solo["t0"]) + 3.0:
			solo_refuse()
		if a.begins_with("--solo-settle=") and String(solo.get("state", "")) == "out" and m.mission_t >= float(solo["t0"]) + float(a.substr(14)):
			_solo_settle("(test)")


## HOME FOR THE WING: an AI pilot out for home (Wingman._go_home: bingo, both legs gone) or with a pod in hand goes where the
## sortie's RTB goes ("home", the player's own RTB ALONE: solo_home), not where it was launched from. THE SEAWALL starts in a
## hangar up a sea cliff and goes home to the rear FARP, south of the town: its wing flew 8 km back over the water and hung
## off the cliff for the rest of the mission (a player 2026-12-15: "TAKA-2 and TAKA-3 seem to try to return to the mountain
## side base mid mission, and just kinda hover above the water"). Wingman's own (where it started) stands without one.
func _wing_home() -> void:
	if not s.points.has("home"):
		return
	for w in Game.wing:
		if w is Wingman:
			(w as Wingman)._home_pt = s.points["home"]


func _solo_rules() -> void:
	_solo_test()
	if _withdrawn or s.ending != "" or OS.get_cmdline_user_args().has("--sortie-never-dry"):
		return
	if Terrain.interior != null:
		return  # (inside a Hive: no way home alone and no supply; low on fuel you fight on, on the legs. Hive review 2026-12-26)
	var stage := String(s.beat.get("stage", ""))
	if not ((stage in abort_stages and not hunt_done) or supply_watch):
		return
	if _bingo_n * 2 > _flight_n:
		return  # (most of the flight at bingo: the flight's own withdrawal, _supply_rules)
	for w in Game.wing:
		if w is Wingman and w.alive and w.phase == "mech" and not OtherWing.owns(w.slot) and not w.going_home and not w.story_tough \
				and not w.scripted and w.propellant <= bingo and not w.rearming and not (w.puppet is SupportCarry.Hauler):  # (on its way to a supply, or at it: not turned back from the fuel)
			LogBatch.out("SORTIE %.1f SOLO BINGO %s: %.1f%% (bingo %.1f%%), home alone; the flight fights on" % [m.mission_t, w.callsign, w.propellant, bingo])
			w._go_home("bingo")
	if solo.is_empty() and s.p.alive and s.p.phase == "mech" and m.auto_name == "" and s.p.propellant <= bingo and int(sl()[0]) != s.p.slot:
		solo_order("bingo")
	# (a guest at bingo isn't ordered home by this rule: the Developer 2026-12-02 "allow them to radio in but not have it
	# automatic". It asks on the wheel, CP > BINGO: RadioWheel grants it home alone, "solo" to its machine)


## The player ordered (or, asked = true, allowed) home alone.
func solo_order(why: String, asked := false) -> void:
	if not solo.is_empty() or s.p == null or not s.p.alive:
		return
	solo = {"why": why, "t0": m.mission_t, "open_until": m.mission_t + (0.0 if asked else SOLO_REFUSE_S), "state": "out", "asked": asked}
	_solo_clear = 0.0
	var what := String(PERMIT_WHY.get(why, why.to_upper()))
	var line := "st_sj_cp_ack_rtb" if asked else "st_sj_cp_solo_%s" % why
	if m.radio != null and m.radio.EVENTS.has(line):
		s._queue_line(line, 0.0, true)
	m.hud.toast(("%s - RTB ALONE" % what) + ("" if asked else "   (6 > CP: REFUSE, %.0f s)" % SOLO_REFUSE_S), 7.0)
	cp_permit = "WITHDRAWN ALONE: " + what
	LogBatch.out("SORTIE %.1f SOLO %s: the player %s home alone (%s); the flight fights on" % [m.mission_t, why.to_upper(), "goes" if asked else "is ordered", what])


## The wheel's CP > NEGATIVE, STAYING IN: back with the flight; a strike and a debrief note.
func solo_refuse() -> void:
	if not solo_refusable():
		return
	solo["state"] = "refused"
	cp_permit = ""
	if Misconduct.live != null:
		Misconduct.live.refused_order(s.p.slot, String(solo["why"]))
	var line := "st_sj_cp_solo_refused"
	if m.radio != null and m.radio.EVENTS.has(line):
		s._queue_line(line, 0.0, true)
	m.hud.toast("ORDER REFUSED - IT GOES ON YOUR RECORD", 5.0)
	LogBatch.out("SORTIE %.1f SOLO REFUSED: the player stays with the flight (%s): a strike" % [m.mission_t, String(solo["why"])])


## The debrief's word on it ("" none).
func solo_note() -> String:
	var what := String(PERMIT_WHY.get(String(solo.get("why", "")), String(solo.get("why", "")).to_upper()))
	match String(solo.get("state", "")):
		"refused":
			var done: bool = hunt_done or objective_done()
			return "REFUSED THE ORDER TO RTB (%s): A STRIKE ON YOUR RECORD%s" % [what,
				"; STAYED IN AND THE OBJECTIVE WAS TAKEN: CREDITED" if done else "; THE OBJECTIVE WAS NOT TAKEN"]
		"out", "settled":
			return "WITHDREW ALONE: " + what
	return ""


## Home for a machine gone home alone. Under a Hive its rim is overhead, flat close by from anywhere in it: there it's being back up at it.
func _solo_is_home() -> bool:
	if Terrain.interior != null:
		var h := solo_home()
		return s.p.pos.distance_to(Vector3(h.x, Terrain.ground_top(h.x, h.z), h.z)) < SOLO_HIVE_R
	return s._flat(s.p.pos, solo_home()) < SOLO_HOME_R


## Gone home alone: once clear (home, or well away from the flight a while), the rest is rolled without you.
func _solo_tick(dt: float) -> void:
	if String(solo.get("state", "")) != "out" or s.ending != "" or m.after_action != null or not s.p.alive:
		return
	if _solo_is_home():
		_solo_settle("home")
		return
	if SupportCarry.busy():
		_solo_clear = 0.0  # (wingmen on their way to carry you, or carrying you: only home ends it)
		return
	_solo_clear = _solo_clear + dt if s._flat(s.p.pos, s.lead.pos) > SOLO_CLEAR_M else 0.0
	if _solo_clear >= SOLO_CLEAR_T:
		_solo_settle("clear of the fight")


func _solo_settle(where: String) -> void:
	solo["state"] = "settled"
	if not authority():
		# (a guest home alone: the sortie is the host's and goes on, nothing to roll here. Its machine is safe from now and
		# stands by; the host's ending brings its debrief with the flight's real result. docs/MP_AUDIT.md)
		if s.p != null and s.p.alive:
			s.p.no_death = true
		m.hud.toast("HOME - STANDING BY FOR THE FLIGHT", 8.0)
		cp_permit = "HOME ALONE: STANDING BY"
		LogBatch.out("SORTIE %.1f SOLO settled (%s), a guest: safe and standing by for the host's ending" % [m.mission_t, where])
		return
	LogBatch.out("SORTIE %.1f SOLO settled (%s): the rest of the sortie is rolled" % [m.mission_t, where])
	var aa = AfterAction.trigger(m, true)
	if aa == null:
		_end(6.0)  # (nobody left to roll for: the debrief)


func _dry() -> bool:
	if evac != null and evac.can_rearm():
		return false  # (REFUGEE EXTRACTION: the ammunition truck's still there: rearm, don't go home)
	if s.rs != null and s.rs.can_rearm():
		return false  # (a supply convoy on its way / its frame up with stock, supply canisters coming or down: resupply, don't go home)
	# (the player alone dry isn't the flight dry: while a wingman still has a real load, the flight
	# fights on and the player covers; the flight's mean, or everyone low, is)
	return flight_ammo < FLIGHT_DRY or (player_ammo < PLAYER_DRY and _others_ammo < OTHERS_LOAD)


## Who leads the flight now: slot 01, or (dead) the most senior living AI pilot (acting SL; the lowest
## living slot when no AI pilot is left, or when PilotGen.player_leads()). [slot, AI?]
## THE CAPTAIN'S WING: Capt. Kurenai while she's up, whoever flies 01 (a human in 01 doesn't lead).
func sl() -> Array:
	if captain != null and captain.leads():
		return [captain.slot, true]
	var alive := {}
	if s.p.alive and s.p.phase == "mech":
		alive[s.p.slot] = false
	for w in Game.wing:
		if w.alive and w.phase == "mech" and not OtherWing.owns(w.slot):
			if w is Wingman and (w as Wingman).panic != "":
				continue  # (broken and running (the Developer's LASERJAGD note 2026-10-22 #4): she doesn't lead, "FOLLOW TAKA-2" while she was 4 km off)
			# (an AI wingman: the host's Wingman; on a co-op client, the host's AI is a puppet: not in the roster)
			alive[int(w.slot)] = w is Wingman or (Net.online() and not Net.is_human(int(w.slot)))
	var keys := alive.keys()
	keys.sort()
	if keys.is_empty():
		return [-1, false]
	if Net.host_leads() and alive.has(PilotGen.LEAD_SLOT):
		return [PilotGen.LEAD_SLOT, false]  # (HOST SETTINGS > LEAD: HUMAN, list item 27: the host flies 01 and leads while up; down, the rule below)
	if not PilotGen.player_leads():
		# THE FLIGHT LEAD (scripts/pilot_gen.gd): the player doesn't lead while an AI pilot lives; with 01
		# down, the most senior living AI pilot acts (rank, class, sorties; the lower slot on a tie or with
		# no roster record). A human only when no AI pilot is left.
		var best := -1
		for k in keys:
			if bool(alive[k]) and (best < 0 or PilotGen.senior_to(PilotGen.flying(int(k)), PilotGen.flying(best))):
				best = int(k)
		if best >= 0:
			return [best, true]
	return [int(keys[0]), bool(alive[keys[0]])]


func _supply_rules() -> void:
	if _withdrawn or (not s.p.alive and not m.other_humans_alive()) or s.ending != "":
		return
	var stage := String(s.beat.get("stage", ""))
	var live := (stage in abort_stages and not hunt_done) or supply_watch
	if not live:
		return
	var who := sl()
	if not _joker_said and lowest_prop <= joker and lowest_prop > bingo:
		_joker_said = true
		_sl_say("st_sj_01_joker", "st_sj_cp_joker", who)
		if _log:
			LogBatch.out("SORTIE %.1f JOKER: lowest tank %.1f%% (bingo %.1f%%)" % [m.mission_t, lowest_prop, bingo])
	var why := ""
	if OS.get_cmdline_user_args().has("--sortie-never-dry"):
		return  # (a test run that has to reach the mission's far end: an AI flight shoots itself dry long before it)
	if lowest_prop <= bingo and _bingo_n * 2 > _flight_n and Terrain.interior == null:  # (a Hive: _solo_rules)
		why = "bingo"  # (most of the flight at bingo: one pilot's tank sends that pilot home alone, _solo_rules)
	elif _dry():
		why = "winchester"
	if why == "":
		return
	if why == "winchester":
		# (No automatic out-of-ammo withdrawal any more, the Developer 2026-11-07: "get rid of that BLOODY RTB out of ammo auto
		# withdraw". It counted only the rounds in the hands, so it recalled a flight with full pintles. Out of rounds: the
		# rearm hints and THE SEAWALL's divert still come; going home is the SL's call (O / 0). Bingo fuel still recalls)
		_dry_drop(why)
		return
	if _dry_drop(why):
		return
	if _log and _human_call_t < 0.0:
		LogBatch.out("SORTIE %.1f %s: lowest tank %.1f%% (bingo %.1f%%), rounds: you %.0f%%, flight %.0f%% (SL slot %d, %s)%s" % [m.mission_t, why.to_upper(),
			lowest_prop, bingo, player_ammo * 100.0, flight_ammo * 100.0, int(who[0]), "AI" if who[1] else "human",
			("; ammunition truck %s" % ("alive" if evac.can_rearm() else "gone")) if evac != null else ""])
	if int(who[0]) > 0 and not bool(who[1]) and _human_call_t < 0.0:
		# A human leads: theirs to call (the prompt on their HUD); CP steps in if they don't.
		_why = why
		_human_call_t = m.mission_t
		if int(who[0]) != s.p.slot and Net.online():
			Net.send_sortie_ev("prompt", {"why": why}, int(who[0]))
		return
	if _human_call_t < 0.0:
		withdraw(why)


## THE FOB (a mission's "fob_rearm": true; OPERATION: BEACHHEAD, the Developer 2026-11-05: "we got recalled here,
## resupply should be offered instead", "lets have the beachhead setup a FOB with resupply frames"): out of rounds or at
## bingo while the reloading frame is coming or up with stock in its trucks (Resupply: the convoy), there's no recall:
## the flight goes back to the frames (the AI on its own, Resupply's bays). Once the stock's gone, the old rule stands.
var _fob_told := false


func _dry_drop(why: String) -> bool:
	if bool(mission.get("lift_rearm", false)):
		return _lift_drop(why)
	if not bool(mission.get("fob_rearm", false)) or s.rs == null:
		return false
	if not (s.rs.cv_state in ["rolling", "deploying", "open"]):
		return false
	var st: Dictionary = s.rs.stock()
	if int(st["mags"]) <= 0 and float(st["shells"]) <= 0.0 and float(st["prop"]) <= 0.0:
		return false
	if not _fob_told:
		_fob_told = true
		m.hud.toast("%s - REARM AT THE BEACH FOB" % ("OUT OF ROUNDS" if why == "winchester" else "BINGO FUEL"), 6.0)
		if _log:
			LogBatch.out("SORTIE %.1f %s: no recall, the FOB's frames are %s" % [m.mission_t, why.to_upper(), s.rs.cv_state])
	return true


## THE LIFT PAD (THE SEAWALL's "lift_rearm", 2026-11-05 audit: the bingo recall abandoned Shiomi 30 s into THE DIVERT, on
## the flight's way up to refuel): never a recall; dry on the wall in THE HOLD, THE DIVERT comes now; later, the frames on
## the pad are still there for anyone who flies up (a toast says so, once).
var _lift_told := false


func _lift_drop(why: String) -> bool:
	var id := String(s.beat.get("id", ""))
	if id == "town_hold" and s.beats.has("town_divert") and authority():
		if _log:
			LogBatch.out("SORTIE %.1f %s in THE HOLD: THE DIVERT now (the lift pad's frames)" % [m.mission_t, why.to_upper()])
		s._enter("town_divert")
		return true
	if not _lift_told and not id.begins_with("rtb") and id != "town_divert":
		_lift_told = true
		m.hud.toast("%s - REARM AT THE TRUCKS ON THE WALL ROAD" % ("OUT OF ROUNDS" if why == "winchester" else "BINGO FUEL"), 6.0)
		if _log:
			LogBatch.out("SORTIE %.1f %s: no recall, the lift pad's frames (beat %s)" % [m.mission_t, why.to_upper(), id])
	return true


## The withdrawal (bingo, winchester, or a human SL's call): before the nest falls, the hunt is
## aborted; a supply watch recalls them; otherwise they're on their way out already.
## quiet: no recall exchange (nobody asked: the abort beat's own CP line is the word; STRANDED).
func withdraw(why: String, called_by_human := false, quiet := false) -> void:
	if _withdrawn:
		return
	_withdrawn = true
	_human_call_t = -1.0
	m.hud.prompt_text = ""
	var stage := String(s.beat.get("stage", ""))
	var aborting: bool = stage in abort_stages and not hunt_done and s.beats.has("rtb_abort")
	if aborting and captain != null:
		# THE CAPTAIN'S WING: the chatter still queued from the job (a wingman's "they're piled up in the wire!")
		# is stale once the flight turns for home, and rtb_abort says CP's own approval after her call
		# (st_cw_cp_abort): no second "withdrawal approved", none before she's called it.
		s._queue.clear()
	if not quiet:
		_recall_lines(why, called_by_human, not (aborting and captain != null))
	var home := _done_home() if aborting and captain == null else ""
	if home != "":
		# (everyone's out already: the sortie's own way home, the job done. rtb_abort says the town is abandoned, "there's still
		# so many of them", and the debrief called it a failure: THE SEAWALL: NO END at 15,000 of 15,000, 2026-12-24)
		evac.cue([0.0, "evac_close"])
		cue([0.0, "hunt_done"])
		end_mark = "L"
		s._enter(home)
	elif stage in abort_stages and not hunt_done:
		aborted = true
		end_mark = "X"
		_reveal("ABORTED: %s" % ("BINGO FUEL" if why == "bingo" else ("OUT OF AMMO" if why == "winchester" else "WITHDRAWN")))
		if s.beats.has("rtb_abort"):
			s._enter("rtb_abort")
		elif Terrain.interior != null and authority():
			_end(HIVE_ABORT_S)  # (BLACK MARROW has no way-home beat: the withdrawal said ABORTED and nothing ever ended)
	elif supply_watch:
		recalled = true
		_withdrawn = false  # (the recall is this beat's: the rest of the way home is the RTB's)
	if _log:
		LogBatch.out("SORTIE %.1f WITHDRAW (%s%s) in stage %s: %s" % [m.mission_t, why, ", the SL's call" if called_by_human else "", stage,
			"everyone's out: the way home (%s)" % home if home != "" else "the hunt is aborted" if aborted else ("recalled" if recalled else "already on the way out")])


## The way home of a sortie whose evacuation is done before its story says so (Evac.town_away): its first beat of the "rtb" stage; "" none.
func _done_home() -> String:
	if evac == null or not evac.town_away(float(mission.get("sortie_objective", {}).get("min_saved", 0.5))):
		return ""
	for b in s.data.get("beats", []):
		if String(b.get("stage", "")) == "rtb" and not String(b.get("id", "")) in ["rtb_abort", "rtb_lost"]:
			return String(b["id"])
	return ""


## REFUGEE EXTRACTION: every convoy is gone with people still in the town (scripts/evac.gd lost_all):
## nothing left to hold for. The flight is withdrawn on the spot (the pack's rtb_lost: the net's last
## scream, evacuation control, CP's order, the SL's "pull back", the wing's grief, then the wind-down):
## the beat it was in ("hold two more minutes, that gets the last convoys out") isn't played out over
## a lot full of burning buses. FAILURE - WITHDRAWN, "THE CONVOYS WERE LOST" (objective_reason).
func _convoys_lost_out() -> void:
	if _withdrawn or aborted or not s.beats.has("rtb_lost") or not String(s.beat.get("stage", "")) in abort_stages:
		return
	if not s.p.alive and not m.other_humans_alive():
		return  # (the after-action has it)
	_withdrawn = true
	aborted = true
	end_mark = "X"
	_human_call_t = -1.0
	m.hud.prompt_text = ""
	var was := String(s.beat.get("id", ""))
	s._queue.clear()  # (what the beat had queued: "hold two more minutes", "this is the last convoy!")
	_reveal("ABORTED: THE CONVOYS ARE LOST")
	s._enter("rtb_lost")
	if _log:
		LogBatch.out("SORTIE %.1f WITHDRAW (every convoy lost) from beat %s: the town is abandoned" % [m.mission_t, was])


## STRANDED (NDIV-3S, list item 57: ejected, walked clear, then the whole flight died; nine minutes in the kill beat with
## no way out but ABANDON, which costs the pilot): no TSF of the flight left in the fight (every AI pilot of it dead, out
## of the machine or gone home; every human ejected or dead) and a human still alive out there. Nothing else ends it: the
## withdrawal is bingo, winchester or an SL's call, all from a machine. STRANDED_AFTER s of it and CP calls it, as the
## wheel's FLIGHT LOST would have: before the job's done, the hunt aborted (withdraw: rtb_abort, its own CP line; FAILURE -
## WITHDRAWN); past it, the sortie's end. A pilot alive at the debrief came home (MissionStatus: picked up). Out by G
## beside a standing machine (PilotMech.dismounted; a guest's: never seen in its pod) isn't stranded: it can board again.
## A relief flight on its way holds it, as it holds FLIGHT LOST. The other flights (OtherWing.owns) aren't this flight.
## Host / solo; polled every STRAND_POLL s.
const STRANDED_AFTER := 8.0
const STRANDED_END_MAX := 120.0  # s after CP's call with still no end (an abort beat that waits on a flight that's gone): the end
const STRAND_POLL := 0.5
var _strand_t := 0.0
var _strand_poll := 0.0
var _strand_call := -1.0  # mission time CP called it (-1: not yet)
var _strand_pod := {}  # a guest's slot -> seen in its pod since it was last in a machine (out of a lost machine, not by G)


func _stranded_tick(dt: float) -> void:
	_strand_poll -= dt
	if _strand_poll > 0.0:
		return
	var el := STRAND_POLL - _strand_poll
	_strand_poll = STRAND_POLL
	if s.ending != "" or not m.hud.results.is_empty() or m.after_action != null:
		return
	var stranded := _stranded()
	if _strand_call >= 0.0:
		if stranded and m.mission_t - _strand_call > STRANDED_END_MAX:
			LogBatch.out("SORTIE %.1f STRANDED: %.0f s since CP's call and no end (beat %s): the end" % [m.mission_t, m.mission_t - _strand_call, s.beat.get("id", "?")])
			_end(6.0)
		return
	if not stranded:
		_strand_t = 0.0
		return
	_strand_t += el
	if _strand_t < STRANDED_AFTER:
		return
	_strand_call = m.mission_t
	var stage := String(s.beat.get("stage", ""))
	var abort: bool = stage in abort_stages and not hunt_done and s.beats.has("rtb_abort") and not _withdrawn and not aborted and not recalled
	LogBatch.out("SORTIE %.1f STRANDED: no TSF of the flight left in the fight, a pilot alive on the ground, %.0f s (beat %s, stage %s): %s" % [m.mission_t,
		_strand_t, s.beat.get("id", "?"), stage, "CP aborts the hunt" if abort else ("the way home ends it" if winding_down() or stage == "rtb" else "the end")])
	if abort:
		withdraw("lost", false, true)
	elif not winding_down() and stage != "rtb":
		_end(8.0)


## SAVED BY THE WING (a player 2026-12-23, LASERJAGD: their pod carried home and set down, the wing still up, so not STRANDED:
## nothing ended it). Solo, your own pod set down safe (PodCarry: pod_saved, never a pod put down short of home): the sortie's
## end, POD_HOME_END s later. It counts as it stands (objective_done: unfinished is FAILURE - WITHDRAWN), you EJECTED and alive,
## no fates rolled for the wing. Not where the ending is someone else's (AfterAction.applies: a story's own, the simulator, a
## premade pilot, a custom mission; a debug scene). An end already on its way is left to it.
const POD_HOME_END := 6.0


func _pod_home_tick() -> void:
	if not s.p.pod_saved or not s.p.alive or Net.online() or s.ending != "" or m.after_action != null or m._results_t > 0.0 or not m.hud.results.is_empty():
		return
	if DebugScenes.current != "" or OpRespawn.holds() or not AfterAction.applies(m, true):
		return
	LogBatch.out("SORTIE %.1f the player's pod is home (beat %s): the end" % [m.mission_t, s.beat.get("id", "?")])
	m.hud.toast("POD SET DOWN - PILOT SAFE" if s.p.phase == "pod" else "SET DOWN - YOU'RE SAFE", POD_HOME_END)
	_end(POD_HOME_END)


## Is the flight stranded now (_stranded_tick)? Every guest is looked at each time (its pod seen or not).
func _stranded() -> bool:
	if OpRespawn.holds():
		return false  # (a pilot's new TSF is on its way: ejected with the wing dead, the 10 s wait outlasted STRANDED_AFTER and the mission ended seconds after the respawn, a player 2026-12-22)
	var human := false  # (a human alive, out of a lost machine)
	var held := false  # (someone of the flight still in a machine, out by G, or a pod in a hand)
	if s.p.alive:
		if s.p.phase == "mech" or s.p.dismounted or s.p.carried_by != null:
			held = true  # (flying, out by G beside a machine to board again, or the pod in a hand on its way)
		else:
			human = true
	for w in Game.wing:
		if not is_instance_valid(w) or OtherWing.owns(w.slot) or TsfFight.owns(int(w.slot)) or not bool(w.alive):
			continue
		if w is Wingman:
			if (w as Wingman).phase == "mech" and not (w as Wingman).going_home:
				held = true
		elif Net.is_human(int(w.slot)):
			var ph := String(w.get("phase"))
			if ph == "mech":
				_strand_pod.erase(int(w.slot))
			elif ph == "pod":
				_strand_pod[int(w.slot)] = true
			if ph == "mech" or w.get("carried_by") != null or not _strand_pod.has(int(w.slot)):
				held = true  # (flying, a pod in a hand, or on foot by G)
			else:
				human = true
		elif String(w.get("phase")) == "mech":
			held = true
	if held or not human:
		return false
	return not (relief != null and is_instance_valid(relief) and relief.phase in ["coming", "inbound"] and not relief.on_station and not relief.done)


## CP's own word on a withdrawal, as _recall_lines / THE RADIO WHEEL's grant put it on the net ("Copy, withdrawal
## approved. Come on home." / "Your flight is at bingo fuel. Abort and RTB." / "...no rounds. RTB.").
const CP_WD_WORDS := ["st_sj_cp_ack_rtb", "st_sj_cp_bingo", "st_sj_cp_winchester"]
const CP_WD_FRESH := 20.0


## An abort beat's own CP line ("The hunt's off. All units, RTB.") straight after CP has just said the withdrawal
## herself (the Developer 2026-11-27, report #9: the wheel's FLIGHT LOST request, "Copy, withdrawal approved. Come on
## home." and 6 s later "The hunt's off. All units, RTB.": "CP's lines doubled up quickly and needlessly"): not said.
## Story._cue asks for every "say" / "urgent" (every machine: a client hears CP's word through the wheel's event).
## Only CP's lines, only in the abort's RTB beat, only with her word on the air, queued, or out in the last
## CP_WD_FRESH s. (THE CAPTAIN'S WING is untouched: withdraw queues no CP word there, its rtb_abort says the approval.)
func cp_doubled(id: String) -> bool:
	var radio = m.radio
	if radio == null or not radio.EVENTS.has(id) or String(radio.EVENTS[id][0]) != "CP" or id in CP_WD_WORDS:
		return false
	if String(s.beat.get("stage", "")) != "rtb" or not (aborted or String(s.beat.get("id", "")).contains("abort")):
		return false
	var word := ""
	for w in CP_WD_WORDS:
		if radio.t - float(radio.started.get(w, -INF)) <= CP_WD_FRESH:
			word = w
		for q in s._queue:
			if String(q[1]) == w:
				word = w
		for q in radio.queue:
			if String(q[0]) == w:
				word = w
	if word == "":
		return false
	if _log:
		LogBatch.out("SORTIE %.1f %s not said: CP's own word on the withdrawal (%s) is %s (beat %s)" % [m.mission_t, id, word,
			("%.1f s old" % (radio.t - float(radio.started[word]))) if radio.started.has(word) else "still to go out", s.beat.get("id", "?")])
	return true


## The exchange: the SL's call (an AI SL in slot 01 says it; anyone else: CP orders it), CP's ack.
## THE CAPTAIN'S WING: Kurenai makes the call while she leads (her "bingo" / "winchester" lines; a
## wingman's acknowledgement after it: her "<why>_ack" lines, the first that can talk).
func _recall_lines(why: String, human := false, ack := true) -> void:
	var who := sl()
	if captain != null and captain.leads() and captain.speaks() and not human and captain.line(why) != "":
		var said := captain.line(why)
		if ack:
			s._queue.push_front([m.mission_t + 1.2, "st_sj_cp_ack_rtb", true])
		var wa := captain.ack_line(why)
		if wa != "":
			s._queue.push_front([m.mission_t + 0.3, wa, true])
		s._queue.push_front([m.mission_t, said, true])
		if _log:
			LogBatch.out("SORTIE %.1f %s: Capt. Kurenai calls it (%s)%s" % [m.mission_t, why.to_upper(), said, (", %s acknowledges" % wa) if wa != "" else ""])
		return
	var sl_line: String = {"bingo": "st_sj_01_bingo", "winchester": "st_sj_01_winchester"}.get(why, "st_sj_01_recall")
	var cp_line: String = {"bingo": "st_sj_cp_bingo", "winchester": "st_sj_cp_winchester"}.get(why, "st_sj_cp_ack_rtb")
	if human:
		if ack:
			s._queue.push_front([m.mission_t, "st_sj_cp_ack_rtb", true])
	elif int(who[0]) == 1 and bool(who[1]) and not _sl_down(1):
		if ack:
			s._queue.push_front([m.mission_t + 1.2, "st_sj_cp_ack_rtb", true])
		s._queue.push_front([m.mission_t, sl_line, true])
	elif ack:
		s._queue.push_front([m.mission_t, cp_line, true])


## The recharge window ("They're recharging! GO NOW!") is the flight lead's call, never CP's (the
## Developer, 2026-10-10: "remove CP calls about Laser-class firing now / it's your window, that should
## be the SL"). An AI SL (slot 01, or the acting lead 02 / 03 when 01 is down) says it in their own
## voice (st_sj_0<n>_gonow; a generated SL: its sl_gonow take); a human SL gets a HUD cue instead (on
## their own machine: theirs to call on the net). CP's st_sj_cp_window is kept on disk, out of play.
func sl_window() -> void:
	var who := sl()
	var n := int(who[0])
	_go_call_t = m.mission_t
	if n < 1:
		return
	if captain != null and n == captain.slot:
		if captain.line("gonow") != "" and captain.speaks():
			s._say(captain.line("gonow"), true)
		if _log:
			LogBatch.out("SORTIE %.1f the window: Capt. Kurenai leads (%s)" % [m.mission_t, captain.line("gonow") if captain.line("gonow") != "" else "no line of hers for it"])
		return
	if bool(who[1]) and n <= 3:
		s._say("st_sj_%02d_gonow" % n, true)
		if _log:
			LogBatch.out("SORTIE %.1f the window: the SL (slot %02d) calls it" % [m.mission_t, n])
	elif not bool(who[1]):
		if n == s.p.slot:
			m.hud.toast("LASERS RECHARGING - GO NOW", 3.5)
		if _log:
			LogBatch.out("SORTIE %.1f the window: a human SL (slot %02d): the HUD cue" % [m.mission_t, n])


## The SL's line if slot 01's AI is up; else CP's. (THE CAPTAIN'S WING: Kurenai's, while she's up.)
## A downed (or self-destructing) 01 doesn't make the SL's routine calls: CP does.
func _sl_down(slot: int) -> bool:
	for w in Game.wing:
		if int(w.slot) == slot and w is Wingman:
			return (w as Wingman).downed or (w as Wingman).last_act()
	return false


func _sl_say(sl_id: String, cp_id: String, who: Array) -> void:
	var ck := sl_id.trim_prefix("st_sj_01_")
	if captain != null and captain.speaks() and captain.line(ck) != "":
		s._say(captain.line(ck))
	elif int(who[0]) == 1 and bool(who[1]) and not _sl_down(1):
		s._say(sl_id)
	else:
		s._say(cp_id)


## A human SL's prompt: O calls it (this machine: the SL is me). CP orders it after HUMAN_GRACE s.
func _human_prompt(_dt: float) -> void:
	if authority() and lowest_prop > bingo and not _dry():
		# (no longer bingo or dry: refuelled from nowhere never, but rearmed at REFUGEE EXTRACTION's
		# truck, or a wingmate's load counts again: the prompt goes, nobody's ordered out)
		_human_call_t = -1.0
		_why = ""
		m.hud.prompt_text = ""
		if _log:
			LogBatch.out("SORTIE %.1f the withdrawal prompt lapses: not bingo or dry any more" % m.mission_t)
		return
	var mine := int(sl()[0]) == s.p.slot
	if mine:
		m.hud.prompt_text = "%s - O / 0: CALL RTB" % ("BINGO FUEL" if _why == "bingo" else "OUT OF AMMO")
	if authority() and m.mission_t - _human_call_t > HUMAN_GRACE:
		withdraw(_why)


## O: the SL calls the withdrawal (bingo or not: any time below bingo, or dry).
func sl_call() -> void:
	if int(sl()[0]) != s.p.slot or _withdrawn:
		return
	_supply_eval()
	if lowest_prop > bingo and not _dry():
		return
	if authority():
		withdraw(_why if _why != "" else ("bingo" if lowest_prop <= bingo else "winchester"), true)
	else:
		Net.send_sortie_ev("call", {"why": _why})
	m.hud.prompt_text = ""


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		var k: int = (e as InputEventKey).physical_keycode
		# (the Developer's report 2026-10-25 #15, "i cant actually use 0 to call RTB": the prompt's O reads as a zero
		# in the HUD font; 0 / keypad 0 call it too while the prompt is up, the radio wheel closed: it eats its digits)
		if k == KEY_O or ((k == KEY_0 or k == KEY_KP_0) and m.hud.prompt_text.ends_with("CALL RTB")):
			sl_call()


# --- the fire mission, timed to the run in (the Developer, 2026-10-10: "the artillery should start
# earlier so it arrives a bit before you do") ---
## The arty pick's "fire" (the story's "fire_plan"): its cues (s after the call: CP's call, the guns'
## barrage on role:nest.aim, the splash) go when the flight's ETA to the go point (role:nest.approach,
## where the wave is now: it moves) is the shells' time of flight (Allies._flight_time from the guns
## to the aim) + FIRE_LAY + the plan's "lead" (s the shells land before the flight gets there): the
## Laser-class burn the shells over their heads half way in and are recharging (the window) as the
## flight arrives, not before the barrage. Armed with an exact fix from the push on (CP fires on the
## wave's track); with a vague fix or none, once the Laser-class are found (the lead's on its way to
## the approach). The arty beat's "fire_mission" cue is the fallback. Host; clients get "fire".
# --- THE SATELLITE FIX (LASERJAGD - ANIME, the Developer 2026-10-27: "as we push north, satellites search for the main
# laser class cluster and fix position, artillery begins firing in advance to give us some meagre cover (AL shells
# followed by HE)"; the story's "sat_fix": {"at": s into the push, "line": CP's}). A timed beat, not a roll (no
# fix / no-fix: MISSION_RULES 1b.1): at "at" s into the PUSH stage (at once if the story starts past it) the objective's
# Laser-class groups are revealed ("satellite": LaserNet.reveal_blob, the HUD, the waypoint) and CP says so; the fire
# plan (AL, then HE) is armed only from then (_fire_watch). Host; the reveal goes to the clients as ever ("lreveal").
var sat_done := false
var _sat_t := 0.0


func _sat_tick(dt: float) -> void:
	var sf: Dictionary = s.data.get("sat_fix", {})
	if sf.is_empty() or sat_done:
		return
	var st := String(s.beat.get("stage", ""))
	if st in ["start", "front", ""]:
		return
	if st == "push":
		_sat_t += dt
		if _sat_t < float(sf.get("at", 25.0)):
			return
	sat_done = true
	var n := 0
	for b in m.swarm.nest_blobs(int(s.groups.get(obj_group, -1))):
		m.lasers.reveal_blob(m.swarm.blobs.find(b), "satellite")
		n += 1
	s._queue_line(String(sf.get("line", "")), 0.0, false) if s.radio.EVENTS.has(String(sf.get("line", ""))) else null
	if Net.online() and s.radio.EVENTS.has(String(sf.get("line", ""))):
		Net.send_sortie_ev("say", {"id": String(sf["line"]), "after": 0.0})
	if _log:
		LogBatch.out("SORTIE %.1f SATELLITE FIX: the main Laser-class cluster (%d herds) fixed %.0f s into the %s; the fire plan armed" % [m.mission_t, n, _sat_t, st])


const FIRE_LAY := 4.0  # s for the guns to lay before the first round goes
const FIRE_LINE_LIFE := 8.0  # s a fire plan's timed line may wait for the radio before it's no longer true
const FIRE_ETA_SPEED := 135.0  # m/s: the flight's pace from here to the go point (push 145, the fix 120, the dash 160)


func _fire_watch(dt: float) -> void:
	if fire_plan.is_empty() or _fire_called:
		return
	if s.data.has("sat_fix") and not sat_done:
		return  # (THE SATELLITE FIX: the guns go on the cluster once it's fixed)
	var stage := String(s.beat.get("stage", ""))
	var exact := String(fire_plan.get("aim", "exact")) == "exact"
	var appr = fire_plan.get("approach", null)
	var to_appr := appr is Array and s._lead_spec.has("to") and s._lead_spec["to"] is Array \
		and Vector2(float(s._lead_spec["to"][0]), float(s._lead_spec["to"][1])) == Vector2(float(appr[0]), float(appr[1]))
	# (the plan's "arm": the stages it may be called in with the wave tracked; LASERJAGD (NEW)'s push is short from the
	# FARP, so it arms in the transit too, or the rounds land after the flight is already on the Laser-class)
	var arm: Array = fire_plan.get("arm", ["push", "find"])
	if not ((exact and stage in arm) or (stage == "find" and to_appr)):
		return
	if not exact and s.beat_t < 15.0 and (s._cue_i < (s.beat.get("cues", []) as Array).size() or not s._queue.is_empty() or s.radio._top_tier() >= 2):
		return  # (found by eye / the late fix: the find's own calls first, "Got them!" before CP's fire mission, not cut by it)
	var go: Vector3 = s.pt(appr) if appr is Array else s.lead.pos
	# The way the lead still has to fly: its turn points, where it's going, then on to the go point.
	var d := 0.0
	var at: Vector3 = s.lead.pos
	for v in s._via:
		d += s._flat(at, v)
		at = v
	if s._lead_mode in ["route", "climb", "flee"]:
		d += s._flat(at, s._lead_to)
		at = s._lead_to
	elif s._lead_mode == "plan" and s.route != null and s.route.cum.size() >= 2:
		# (the plan's way still to fly, not the straight line: from the transit's plan the straight line was half the
		# real way and the rounds landed ~45 s before the flight got there; LASERJAGD (NEW) C coast 4101)
		d += maxf(s.route.cum[-1] - s.route.path.s, 0.0)
		var pe: Vector2 = s.route.pts[s.route.pts.size() - 1]
		at = Vector3(pe.x, 0.0, pe.y)
	d += s._flat(at, go)
	var eta := d / FIRE_ETA_SPEED
	var gun: Vector3 = s.pt(fire_plan.get("battery", [go.x, go.z]))
	var aim: Vector3 = s.pt(fire_plan.get("aim_at", [go.x, go.z]))
	var tof := Allies._flight_time({"kind": "indirect"}, s._flat(gun, aim))
	var want := tof + FIRE_LAY + float(fire_plan.get("lead", 6.0))
	_fire_log_t -= dt
	if _log and _fire_log_t <= 0.0:
		_fire_log_t = 10.0
		LogBatch.out("SORTIE %.1f fire plan armed: the flight %.0f m (%.0f s) from the go point; the shells %.0f s in flight: call at %.0f s" % [m.mission_t, d, eta, tof, want])
	if eta <= want:
		var land := tof + FIRE_LAY - eta  # (s after the flight reaches the go point the first rounds land: < 0 before)
		_fire("ETA %.0f s to the go point, shells %.0f s in flight + %.0f lay: they land %.0f s %s the flight gets there" % [eta, tof, FIRE_LAY, absf(land), "before" if land < 0.0 else "after"])


## The fire plan goes now (once): its cues on their times; clients are told.
func _fire(why: String) -> void:
	if fire_plan.is_empty() or _fire_called:
		return
	_fire_called = true
	_fire_shots0 = m.lasers.shots_fired
	# Found by eye (a vague fix, none) or the late pass: the guns are laid on the wave where the flight
	# found it, not on the satellite's first guess (the search area's middle, the sector's: 0.6-2.7 km
	# off it), as CP's "rounds land just ahead of you" says. An exact fix: the plan's own aim.
	var found_at = null
	if String(fire_plan.get("aim", "exact")) != "exact":
		var c := Vector3.ZERO
		var n := 0
		for b in m.swarm.nest_blobs(int(s.groups.get(obj_group, -1))):
			c += b["pos"]
			n += 1
		if n > 0:
			found_at = [snappedf(c.x / n, 1.0), snappedf(c.z / n, 1.0)]
	var aim_at = fire_plan.get("aim_at", null)
	for c in fire_plan.get("cues", []):
		if found_at != null and c.size() > 3 and String(c[1]) in ["barrage", "al_rounds"]:
			c = (c as Array).duplicate()
			var k := 3 if String(c[1]) == "barrage" else 2
			if str(c[k]) == str(aim_at):
				c[k] = found_at
		_fire_q.append([m.mission_t + float(c[0]), c])
	_fire_q.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	if _log:
		LogBatch.out("SORTIE %.1f FIRE MISSION called (%s), stage %s beat %s" % [m.mission_t, why, s.beat.get("stage", "?"), s.beat.get("id", "?")])
	if authority() and Net.online():
		Net.send_sortie_ev("fire", {})


func _fire_tick() -> void:
	while not _fire_q.is_empty() and m.mission_t >= float(_fire_q[0][0]):
		var c: Array = (_fire_q.pop_front()[1] as Array).duplicate()
		if String(c[1]) == "say" and String(c[2]) == "st_sj_03_beams" and m.lasers.shots_fired - _fire_shots0 < 3:
			# ("Look... the sky's lighting up. They're shooting every shell down...": not when they
			# aren't: blind under the AL clouds the barrage drew no beams at all)
			if _log:
				LogBatch.out("SORTIE %.1f %s not said: %d beams since the fire mission" % [m.mission_t, c[2], m.lasers.shots_fired - _fire_shots0])
			continue
		if String(c[1]) == "urgent" and not m.radio.current.is_empty() and m.radio.tier(String(m.radio.current[0])) >= 2:
			c[1] = "say"  # (CP's fire mission call after the story line on the air, not cutting "Got them!" 0.4 s in)
		s._cue(c)
		if String(c[1]) == "say" and not s._queue.is_empty() and String(s._queue[-1][1]) == String(c[2]) and (s._queue[-1] as Array).size() <= 3:
			# (the plan's lines are about a moment: "Splash, five seconds!", "the sky's lighting up";
			# held up behind a death on the radio they're dropped after FIRE_LINE_LIFE s rather than
			# said 25 s late, after the hunt, with the Laser-class all dead)
			s._queue[-1].append(m.mission_t + (FIRE_LINE_LIFE * 2.5 if String(c[2]).ends_with("_shot") or String(c[2]).contains("firemission") else FIRE_LINE_LIFE))  # ("shot, rounds on the way" stays true while they fly)


## The wave has reached the line (Story's march): the line is under attack. CP and the line call it.
func wave_at_line() -> void:
	_reveal("THE WAVE HAS REACHED THE LINE")
	if not hunt_done:  # (both hurry the flight on: not once the job's done; a player, NDIV-97)
		s._say("st_sj_cp_wave_line", true)
		s._queue.append([m.mission_t + 0.5, "st_sj_ln_engaged", false])
	if _log:
		LogBatch.out("SORTIE %.1f the Laser-class wave has reached the line: it's under attack" % m.mission_t)


# --- the way home: the radio wind-down (the Developer, 2026-10-10: "when the mission is over, let us do
# part of the flight / RTB, have maybe 30 seconds of banter barks on mission done, depending on success,
# e.g. if we lost anyone") ---
## The RTB beat's "winddown" cue: the player flies the way home (the lead's route, the formation lock
## there to take), the exit clear behind them, while the flight talks it down: once the air is clear of
## BETA (WD_CLEAR_R; WD_CLEAR_WAIT s at most) the outcome's steps go out one by one (each when the
## radio's quiet, WD_GAP s apart): the SL (or acting lead), a wingmate, the generated pilots' own
## banter (PilotRadio.winddown: an exchange for the moment), CP's word on the grade last. Outcomes:
##   clean     the objective done, nobody lost: relief, a joke (st_sj_wd_0N_clean; generated: wd_clean)
##   loss      someone's gone: quiet; a survivor says the dead mate's name (generated: wd_named, aimed at
##             the dead slot: their callsign in the speaker's voice; Zero wing: st_sj_wd_0N_loss)
##   withdraw  the objective failed or abandoned: bitterness (st_sj_wd_0N_withdraw; generated: wd_withdraw)
## Over at max s, or min s once the steps are done (then "winddown" moves on: the debrief fades in). R
## skips (the host; clients told). Every machine plays its own radio from the same steps.
const WD_MIN := 30.0
const WD_MAX := 45.0
const WD_GAP := 1.6
const WD_CLEAR_R := 1200.0
const WD_CLEAR_WAIT := 25.0  # (40 s left 5 s of a 45 s wind-down: one line, cut by the debrief, never CP's word on the grade)
const WD_OVER := 12.0  # (s past max: the line on the air finishes, never cut mid-sentence by the debrief)
var _wd := {}


func winding_down() -> bool:
	return not _wd.is_empty() and not bool(_wd.get("done", false))


## [outcome, the dead slots] right now.
func _wd_outcome() -> Array:
	var dead := []
	for w in Game.wing:
		if not w.alive and not OtherWing.owns(w.slot) and not TsfFight.is_hostile(w):  # (the flight's own losses: not the other flight's, nor an enemy TSF's)
			dead.append(int(w.slot))
	if not s.p.alive:
		dead.append(s.p.slot)
	var ok := objective_done() and not aborted
	var o := "clean" if ok and dead.is_empty() else ("loss" if not dead.is_empty() else "withdraw")
	return [o, dead, ok]


func _wd_alive(slot: int) -> bool:
	if slot == s.p.slot:
		return s.p.alive
	for w in Game.wing:
		if int(w.slot) == slot:
			return bool(w.alive) and w.phase == "mech"
	return false


## An AI pilot (not a human) in slot n, alive?
func _wd_ai(slot: int) -> bool:
	if slot == s.p.slot or not _wd_alive(slot):
		return false
	for w in Game.wing:
		if int(w.slot) == slot:
			return w is Wingman or (Net.online() and not Net.is_human(slot))
	return false


func _winddown_start(mn: float, mx: float) -> void:
	if not _wd.is_empty():
		return
	var oc := _wd_outcome()
	var o: String = oc[0]
	var dead: Array = oc[1]
	var lead := int(sl()[0])
	var ai: Array = []
	for n in [1, 2, 3]:
		if _wd_ai(n):
			ai.append(n)
	var others: Array = ai.filter(func(n): return n != lead)
	var steps: Array = []
	# 0. THE CAPTAIN'S WING: Kurenai first (her word on the day: clean / loss / withdraw, or her recall).
	if captain != null and captain.speaks():
		var ck := "wd_recall" if captain.recalled and captain.reason != "" else ("wd_early" if captain.recalled else "wd_" + o)
		if captain.line(ck) != "":
			steps.append(["line", captain.line(ck)])
	# 1. The SL (an AI one; a human SL says his own).
	if lead in ai:
		steps.append(["line", "st_sj_wd_%02d_%s" % [lead, o]])
	# 2. A wingmate: after a loss, the dead by name (a generated pilot); else their own line.
	if not others.is_empty():
		var w1: int = others[0]
		if o == "loss" and PilotGen.covers("%02d" % w1) and not dead.is_empty():
			steps.append(["gen", w1, "wd_named", int(dead[0]), "st_sj_wd_%02d_loss" % w1])
		elif o == "clean" and not PilotGen.covers("%02d" % w1):
			steps.append(["line", "st_sj_%02d_home" % w1 if w1 in [2, 3] else "st_sj_wd_%02d_clean" % w1])
		else:
			steps.append(["line", "st_sj_wd_%02d_%s" % [w1, o]])
	# 3. The generated pilots' own banter for the moment, or the other wingmate's line.
	if others.size() >= 2:
		var w2: int = others[1]
		steps.append(["banter", w2, "st_sj_wd_%02d_%s" % [w2, o]])
	# 4. The other flight's word on the day (OtherWing.lull_word: its kills against ours, or a word on our loss).
	if other != null:
		steps.append(["ow"])
	# 5. No CP word on the grade (the Developer 2026-10-30: "can CP shut up here, she's incessant, let the pilots
	# chatter"): the debrief shows it; the wind-down is the pilots'. (The grade is still worked out for the log.)
	var rows: Array = m._results_rows() if m.has_method("_results_rows") else []
	var g := MissionStatus.from_rows(bool(oc[2]), rows, objective_short()) if not rows.is_empty() else MissionStatus.grade(bool(oc[2]), dead.size(), 4 - dead.size(), 4, objective_short())
	_wd = {"t0": m.mission_t, "min": mn, "max": mx, "steps": steps, "i": 0, "next": 0.0, "outcome": o, "dead": dead,
		"clear": false, "done": false, "quiet": 0.0}
	# NO INSTANT SKIP AFTER AN ABORT (the Developer 2026-11-27, report #9, alone and crippled 14 km out with the withdrawal just
	# granted and the prompt up over the reticle at once: "no instant skip to debrief in this case"): a sortie that was aborted
	# offers the skip only once the wind-down's own minimum has passed. Every ending since (the Developer's playtest 2026-11-27
	# 19:13 #4, THE LINE's count made and the prompt up 4 s into the RTB: "shouldnt be back to debrief so instantly, short
	# flight home"): the flight home is flown for the wind-down's minimum first.
	_wd["skip_at"] = m.mission_t + mn
	if _log:
		LogBatch.out("SORTIE %.1f WINDDOWN %s (dead %s, SL slot %d, AI %s, grade %s): %d steps, %.0f-%.0f s" % [m.mission_t, o.to_upper(), str(dead), lead, str(ai),
			g["id"], steps.size(), mn, mx])


const WD_SKIP_KEY := " - BACKSPACE: SKIP TO THE DEBRIEF"


func _winddown_tick(dt: float) -> void:
	if _wd.is_empty() or bool(_wd["done"]):
		return
	var el: float = m.mission_t - float(_wd["t0"])
	if _wd.has("skip_at") and m.mission_t < float(_wd["skip_at"]):
		# (NO INSTANT SKIP AFTER AN ABORT: the beat's own key line says "... - BACKSPACE: SKIP TO THE DEBRIEF" too (the packs'
		# rtb_abort keys; seen in the screenshot check 2026-11-27): not while it isn't offered)
		m.hud.objective_key_cut = WD_SKIP_KEY  # (left out of the drawn line only: the story's own key text is untouched)
	elif m.hud.objective_key_cut != "":
		m.hud.objective_key_cut = ""
	if authority() and _wd.has("skip_at") and m.mission_t >= float(_wd["skip_at"]) and not bool(_wd.get("skip_shown", false)):
		_wd["skip_shown"] = true
		m.hud.prompt_text = "BACKSPACE: SKIP TO THE DEBRIEF"  # (NO INSTANT SKIP: offered now)
	if el >= float(_wd["max"]):
		# (the last word finishes rather than the debrief cutting it mid-sentence: up to WD_OVER s more)
		if (bool(_wd["clear"]) or int(_wd["i"]) > 0) and not m.radio.current.is_empty() and el < float(_wd["max"]) + WD_OVER:
			return
		_winddown_end("max %.0f s" % float(_wd["max"]))
		return
	if not bool(_wd["clear"]):
		var edge: float = m.swarm.nearest(s.p.pos)[0]
		var near: bool = not (Scan.nearest(m.swarm, s.p.pos, WD_CLEAR_R) as Dictionary).is_empty()
		if (edge > WD_CLEAR_R and not near) or el > WD_CLEAR_WAIT:
			_wd["clear"] = true
			# (a late start, BETA still about: the talk still gets its min s, not the 5 s left before max;
			# it used to start at 40 s and be cut off at 45 in the SL's first line, the rest never said)
			_wd["max"] = maxf(float(_wd["max"]), el + float(_wd["min"]))
			if _log:
				LogBatch.out("SORTIE %.1f WINDDOWN the air's clear (%s): the talk starts" % [m.mission_t, "%.0f s waiting" % el if el > WD_CLEAR_WAIT else "nothing within %.0f m" % WD_CLEAR_R])
		else:
			return
	var quiet: bool = s._queue.is_empty() and m.radio.current.is_empty() and m.radio.queue.is_empty()
	_wd["quiet"] = float(_wd["quiet"]) + dt if quiet else 0.0
	var steps: Array = _wd["steps"]
	var i := int(_wd["i"])
	if i >= steps.size():
		if float(_wd["quiet"]) >= WD_GAP and el >= float(_wd["min"]):
			_winddown_end("talked out")
		return
	if float(_wd["quiet"]) < WD_GAP:
		return
	_wd["i"] = i + 1
	_wd["quiet"] = 0.0
	var st: Array = steps[i]
	match String(st[0]):
		"line":
			if m.radio.EVENTS.has(String(st[1])):
				s._say(String(st[1]))
		"gen":
			if not PilotRadio.say_cat(int(st[1]), String(st[2]), int(st[3]), "pg_wd_%02d" % int(st[1])):
				s._say(String(st[4]))  # (no take of it in that voice: the line's own stand-in)
		"ow":
			if other == null or not other.lull_word():
				_wd["quiet"] = WD_GAP  # (nothing from them: straight on)
		"banter":
			if not (PilotRadio.winddown_banter() if PilotGen.live else false):
				if _wd_ai(int(st[1])) and m.radio.EVENTS.has(String(st[2])):
					s._say(String(st[2]))
	if _log:
		LogBatch.out("SORTIE %.1f WINDDOWN step %d/%d: %s" % [m.mission_t, i + 1, steps.size(), str(st)])


func _winddown_end(why: String) -> void:
	_wd["done"] = true
	if authority():
		m.hud.prompt_text = ""
	if _log:
		LogBatch.out("SORTIE %.1f WINDDOWN over (%s): %.0f s on the way home" % [m.mission_t, why, m.mission_t - float(_wd.get("t0", m.mission_t))])


## Backspace in the wind-down: straight to the debrief (the host; clients follow its beat).
func skip_winddown() -> void:
	if not winding_down() or not authority():
		return
	if m.mission_t < float(_wd.get("skip_at", 0.0)):
		return  # (NO INSTANT SKIP AFTER AN ABORT: not offered yet)
	_winddown_end("skipped (Backspace)")
	if Net.online():
		Net.send_sortie_ev("winddown_skip", {})


# --- the end ---

func _end(secs: float) -> void:
	var letter := end_mark if end_mark != "" else ("A" if hunt_done or op_result > 0 else "X")
	if s.ending == "":
		s.ending = letter
	s._end_t = secs
	# The sortie is over (the debrief in secs): whoever is still alive came home. Nothing kills them
	# now: the Developer's 0.6.7 report #4, a lethal landing 1.3 s after the end (units cut, the torso
	# at 11%) recorded the pilot KIA and the after-action rolled the extracted wing's fates again.
	if m.player != null and m.player.alive:
		m.player.no_death = true
	if m.auto_name != "" and m.quit_at > m.mission_t + secs + 8.0:
		m.quit_at = m.mission_t + secs + 8.0  # (a test run: done once the debrief is up)
	m.hud.debrief_title = String(mission.get("name", "SORTIE")).trim_prefix("OPERATION: ")
	var bn := bomb_note()
	if bn != "" and m.hud.debrief_note == "":
		m.hud.debrief_note = bn
	if hunt != null and m.hud.debrief_note == "":
		m.hud.debrief_note = hunt.debrief_note()
	var sn := solo_note()
	if sn != "" and not m.hud.debrief_note.contains(sn):
		m.hud.debrief_note = sn if m.hud.debrief_note == "" else m.hud.debrief_note + "; " + sn
	if evac != null:
		evac.debrief_now()
	if authority() and Net.online():
		Net.send_sortie_ev("end", {"ending": letter, "done": hunt_done, "op": op_result, "secs": secs})
	if _log:
		LogBatch.out("SORTIE %.1f the end: ending %s, the hunt %s%s" % [m.mission_t, letter, "DONE" if hunt_done else "NOT done", " (aborted)" if aborted else ""])
	if captain != null:
		LogBatch.out("CAPTAIN %.1f at the end: %s" % [m.mission_t, captain.summary()])
	if cw_el != null and authority():
		cw_el.summary()
	if hunt != null:
		LogBatch.out("HUNT %.1f at the end: %s; %s" % [m.mission_t, hunt.summary(), hunt.debrief_note()])
	if chatter != null:
		LogBatch.out("CHATTER %.1f at the end: %s" % [m.mission_t, chatter.summary()])


## The debrief's word on the bombing (LASERJAGD: what the hunt bought): "" = no bombing run.
func bomb_note() -> String:
	if m.bombing == null or not _bombs_done or m.bombing.carpet_bombs <= 0:
		return ""
	var t := "THE BOMBERS CARPETED THE FRONT: %d BETA DESTROYED" % m.bombing.carpet_kills
	if m.bombing.lost_lost:
		t = "THE FIRST STRIKE PACKAGE WAS SHOT DOWN; THE SECOND CARPETED THE FRONT: %d BETA DESTROYED" % m.bombing.carpet_kills
	return t


## The objective's state for the mission status (main.gd at the debrief).
func objective_done() -> bool:
	if op_result != 0:
		return op_result > 0  # (a win at 500 kills on THE SEAWALL flew home and was scored a loss: under half of Shiomi was out, 2026-12-22)
	if s.events != null and s.events.objs != null and s.events.objs.short_of():
		return false  # (a mission maker's objectives weren't all done when it ended by its own story)
	if hunt != null:
		return hunt.objective_done()
	if evac != null:
		return evac.objective_done(float(mission.get("sortie_objective", {}).get("min_saved", 0.5)))
	return hunt_done


## Why the flight was withdrawn, if the debrief should say ("" = no; MissionStatus.grade's reason):
## THE CAPTAIN'S WING's recall.
func objective_reason() -> String:
	if captain != null and captain.recalled and not hunt_done:
		return captain.reason
	if hunt != null and hunt.objective_reason() != "":
		return hunt.objective_reason()
	if evac != null and evac.lost_all and not evac.objective_done(0.0):
		return "THE CONVOYS WERE LOST"
	if cp_permit != "" and aborted:
		return cp_permit  # (a permitted withdrawal, the pilot's request through the radio wheel: never desertion)
	return ""


## The objective done short of its mark ("" = no; see MissionStatus.grade's short).
## CP's word on the grade. REFUGEE EXTRACTION: who "didn't come back" said plainly (the Developer
## 2026-10-19, report #22: "CP said not everyone came back, does she mean the refugees?"): the town's
## people not all out, with every pilot back, is its own line; pilots and civilians both, another; and
## a clean VICTORY with people still lost in the town never says "no losses".
## SEARCH AND DESTROY (report #17 the same evening: "'not everyone came back' from CP again"): the #22 fix
## only covered the evacuation; a hunt with every pilot home but a town / the convoy hit is PYRRHIC on
## its short ("1 TARGET HIT") and fell through to the plain line. Now "not everyone came back" (and the
## bombing's take of it) is only ever said when a pilot was lost: grade_line_for, every mode.
func grade_line(g: Dictionary) -> String:
	var bomb: bool = evac == null and _bombs_done and m.bombing != null and m.bombing.carpet_bombs > 0
	var civ: bool = evac != null and int(evac.saved) < int(evac.total)  # (some of the town didn't get out: dead, or left behind)
	return grade_line_for(g, bomb, civ, hunt != null and hunt.objective_short() != "")


## The line for grade g: bomb = LASERJAGD's bombing did the job; civ = REFUGEE's town not all out;
## hit = SEARCH AND DESTROY's groups reached a place (a town, the convoy) before the flight got them.
static func grade_line_for(g: Dictionary, bomb: bool, civ: bool, hit: bool) -> String:
	var id := String(MissionStatus.LINES[g["id"]])
	var lost := int(g.get("lost", 0))
	if bomb and g["id"] == MissionStatus.VICTORY:
		return "st_sj_cp_grade_victory_bomb"
	if bomb and g["id"] == MissionStatus.PYRRHIC and lost > 0:
		return "st_sj_cp_grade_pyrrhic_bomb"
	if civ and g["id"] == MissionStatus.VICTORY:
		return "st_sj_cp_grade_victory_civ"
	if g["id"] != MissionStatus.PYRRHIC:
		return id
	if civ:
		return "st_sj_cp_grade_pyrrhic_both" if lost > 0 else "st_sj_cp_grade_pyrrhic_civ"
	if hit:
		return "st_sj_cp_grade_pyrrhic_hit_both" if lost > 0 else "st_sj_cp_grade_pyrrhic_hit"
	return id if lost > 0 else "st_sj_cp_grade_pyrrhic_short"  # (PYRRHIC with every pilot home: never "not everyone came back")


func objective_short() -> String:
	if op_result != 0:
		return ""
	if hunt != null:
		return hunt.objective_short()
	if evac != null:
		return evac.objective_short(float(mission.get("sortie_objective", {}).get("min_saved", 0.5)))
	return ""


# --- network (Net.sortie_ev) ---

func _on_net(kind: String, d: Dictionary, from_slot: int) -> void:
	match kind:
		"beat":
			if not authority() and s.beats.has(String(d.get("id", ""))) and String(d["id"]) != String(s.beat.get("id", "")):
				s._enter(String(d["id"]))
		"opmk":
			if not authority():
				s.set_op_mark(d)  # (a mission maker's mark, StoryEvents._mark: the host's word)
		"bdrop":
			if BetaDrop.live != null:
				BetaDrop.live.from_net(d)  # (a mission maker's BETA put somewhere, or let fall; NET_PROTOCOL 118)
		"opbd":
			if not authority() and s.events != null:
				s.events.board_from_net(d)  # (their clock and counters, StoryEvents' "show")
		"opob":
			if not authority() and s.events != null and s.events.objs != null:
				s.events.objs.from_net(d)  # (their several objectives, StoryObjectives: how each stands)
		"opky":
			if s.events != null:
				s.events.key_from_net(d)  # (a MISSION KEY: a guest's press, or the host's word on what one did)
		"opln":
			if not authority() and s.events != null:
				s.events.line_from_net(d)  # (an own radio line of theirs goes out now)
		"reveal":
			_reveal(String(d.get("text", "")), false)
		"say":
			if not authority() and m.radio.EVENTS.has(String(d.get("id", ""))):
				s._queue_line(String(d["id"]), float(d.get("after", 0.0)), false)  # (the host's own call: an observed fire mission's FD)
		"orb":
			if divers != null and not authority():
				divers.on_net(d)  # (THE ORBITAL DIVERS: the host's call and zone; NET_PROTOCOL 105)
		"kd":
			if not authority():
				s.kd_from_net(String(d.get("d", "")))  # (THE KILL DOCTRINE: the host's lead picked it; NET_PROTOCOL 82)
		"kd_pick":
			if authority() and int(sl()[0]) == from_slot:
				s.kd_player_pick(String(d.get("d", "")))  # (a client leads the flight: their wheel's KILL ORDER)
		"line":
			if not authority():
				m.swarm.set_line_awake(int(d.get("b", -1)), bool(d.get("on", false)))
		"bombers":
			call_bombers(int(d.get("seed", 0)), String(d.get("group", obj_group)), float(d.get("eta", 75.0)), bool(d.get("carpet", false)))
		"fire":
			if not authority():
				_fire("the host's call")
		"winddown_skip":
			if not authority():
				_wd["done"] = true
		"captain":
			if not authority() and captain != null:
				captain.from_net(d)
		"hunt", "hunt_fx":
			if not authority() and hunt != null:
				hunt.from_net(kind, d)
		"al":
			if not authority():
				_al_burst(Vector3(float(d["x"]), 0, float(d["z"])), float(d["r"]), int(d["n"]))
		"end":
			if not authority():
				end_mark = String(d.get("ending", ""))
				hunt_done = bool(d.get("done", false))
				op_result = clampi(int(d.get("op", 0)), -1, 1)
				_end(clampf(float(d.get("secs", 8.0)), 8.0, 90.0))  # (the host's own time: the ending's last words are said to everyone)
		"supply":
			if authority():
				reports[from_slot] = [float(d.get("prop", 100.0)), float(d.get("ammo", 1.0)), m.mission_t]
		"say":
			if not authority():
				s.net_say(String(d.get("id", "")), bool(d.get("u", false)))
		"solo":
			if not authority() and s.p != null and s.p.alive and s.p.phase == "mech":
				solo_order(String(d.get("why", "bingo")), true)  # (this pilot asked CP on the wheel: granted home alone, RadioWheel)
		"prompt":
			if not authority():
				_why = String(d.get("why", "bingo"))
				_human_call_t = m.mission_t
		"call":
			if authority():
				withdraw(String(d.get("why", "bingo")), true)


## --pace-audit (QA: tools/sortie/pace_audit.py; the Developer 2026-10-21: REFUGEE "boring with nothing
## happening, then confusing", "the squad needs to be a lot more aggressive and reactive"): once a second
## a PACEAUDIT line: the beat, the objective, the kills (the player's, the AI wing's), the nearest awake
## BETA to the player, to the AI wing and to the civilians (the muster, the lot, every convoy on the road),
## how many of the AI wing are fighting and how close the nearest of them is to the civilians' threat.
static var _pace_audit := "--pace-audit" in OS.get_cmdline_user_args()
var _pa_t := 0.0


func _pace_audit_tick(dt: float) -> void:
	_pa_t -= dt
	if _pa_t > 0.0 or s.swarm == null:
		return
	_pa_t = 1.0
	var sw = s.swarm
	var kp := 0
	var kw := 0
	for sl in Game.stats:
		if int(sl) == int(s.p.slot):
			kp += int(Game.stats[sl]["kills"])
		else:
			kw += int(Game.stats[sl]["kills"])
	var far := 1500.0
	var np := far
	var c: Dictionary = Scan.nearest(sw, s.p.pos, far)
	if not c.is_empty():
		np = Swarm.bpos(c).distance_to(s.p.pos)
	var nw := far
	var fight := 0
	var wing: Array = []
	for w in Game.wing:
		if not (w is Wingman) or not w.alive:
			continue
		wing.append(w)
		if w._fight:
			fight += 1
		var cw: Dictionary = Scan.nearest(sw, w.pos, nw)
		if not cw.is_empty():
			nw = minf(nw, Swarm.bpos(cw).distance_to(w.pos))
	# The civilians: the nearest awake BETA to any of them, and where.
	var nc := far
	var cat := Vector3.INF
	if evac != null and evac.clock >= 0.0 and not evac.closed:
		var pts: Array = [evac.muster] if evac.by_sea else [evac.muster, evac.lot]  # (by sea nobody waits at the lot: the quay's the place)
		for cv in evac.convoys:
			if String(cv["state"]) == "road":
				var u = evac._lead_of(cv)
				if u != null:
					pts.append(u.pos)
		for pt in pts:
			var cc: Dictionary = Scan.nearest(sw, pt, nc)
			if not cc.is_empty():
				nc = Swarm.bpos(cc).distance_to(pt)
				cat = pt
	var wc := -1.0
	if cat != Vector3.INF:
		wc = far
		for w in wing:
			wc = minf(wc, Vector2(w.pos.x - cat.x, w.pos.z - cat.z).length())
	# (the squad's aggression, 2026-10-22: how many of the AI wing have a target this second, how far the
	# furthest is from the flight lead's point (glued in formation, or out on a job of its own), and the second
	# element's job: Evac.el_tag)
	var eng := 0
	var spread := 0.0
	for w in wing:
		if not w._target.is_empty():
			eng += 1
		spread = maxf(spread, Vector2(w.pos.x - s.lead.pos.x, w.pos.z - s.lead.pos.z).length())
	LogBatch.out("PACEAUDIT %.0f beat=%s kp=%d kw=%d np=%.0f nw=%.0f nc=%.0f wc=%.0f fight=%d/%d eng=%d spread=%.0f el=%s obj=%s | %s" % [m.mission_t, String(s.beat.get("id", "")), kp, kw, np, nw, nc, wc,
		fight, wing.size(), eng, spread, evac.el_tag() if evac != null else (cw_el.tag() if cw_el != null else "-"), String(m.hud.objective), String(m.hud.objective_note)])


## THE SEAWALL's Fort-class kept coming ("fort_keep"): fewer than fort_keep_n marching and alive, the next waiting one marches
## fort_keep_s after the shortfall began (a kill, or the number raised). Host; once a second.
var fort_keep_n := 0
var fort_keep_s := 60.0
var _fk_t := 0.0
var _fk_short := -1.0  # mission_t the shortfall began; < 0 none


func _fort_keep_tick(dt: float) -> void:
	if fort_keep_n <= 0 or not authority():
		return
	_fk_t -= dt
	if _fk_t > 0.0:
		return
	_fk_t = 1.0
	var on := 0
	var waiting := 0
	for f in FortClass.all:
		if is_instance_valid(f) and not f.dead and f.goal != Vector3.INF:
			if f.marching:
				on += 1
			else:
				waiting += 1
	if on >= fort_keep_n or waiting == 0:
		_fk_short = -1.0
		return
	if _fk_short < 0.0:
		_fk_short = m.mission_t
	if m.mission_t - _fk_short >= fort_keep_s:
		_fk_short = -1.0
		var carried := SeawallSite.current == null or SeawallSite.current.lz_carrier != null
		cue([0.0, "fort_go", "", 1, false] if carried else [0.0, "fort_go", "", 1, false, 1])
