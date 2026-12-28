class_name CarrierStart
extends Node
## THE DECK START (2026-11-03, the Developer: "launch from the carrier (player goes up in the elevator, then launches
## off the ship)"): a story's "carrier_start": {"at": [x, z], "heading": deg} puts the flight in the TSF carrier's
## hangar, each machine on its own elevator (slot n: elevator n, bow first; CarrierShip's five; a sixth slot and on
## wait on a starboard pad), and plays the launch, on every machine at once, each its own local machines:
##   the platform rises to the deck (the beacons turning, steam at the shaft), the machine steps off and walks to its
##   port pad, turns onto the course, the blast deflector comes up, the units spool, it climbs straight off the pad
##   and goes over the bow. The player sees all of it from the seat (the cockpit's hands throw the start-up
##   switches); at the top of the climb control is the player's, in NOE over the water, and the story starts
##   (Story.update waits on busy()). The AI wing (the host's: a client's are the host's puppets) launch alongside
##   and glide on over the bow until the player has the stick, then form on the lead as usual.
## The deck is ground (ZoneFleet.CarrierDeck, Terrain.deck): the machines stand on it, never on the seabed.
## SPACE / G skips to the top of the climb (every local machine). ~19 s from the mission start to control (slot 4).
## --nocarrier: the story's "air_start" instead (Story.setup). --carrier-log: each step logged.
## THE WAIT ON THE PADS (the Developer 2026-11-04: "right before we launch give a minute or so of tension build up for the
## player, ship guns fire and tries to thin out the herds"): "hold": s, the clock (from the mission start) before which
## nobody spools up: each machine stands on its pad behind its blast deflector until hold + its stagger; "deck": [[t, cue
## ...], ...] the story's cues run at those clock times meanwhile (the guns, the A-6s sent in, the radio: "say" goes on the
## air at once, the beats aren't running yet). SPACE / G skips the wait too: the cues left that aren't lines run then.
## THE HANGAR WAIT (the Developer 2026-11-04: "a bit more time in the ships hangar as the assault begins, pilots talking
## amongst each other, a low rez cam of the beach head and fighting"): "hangar": s the elevators wait before the first
## goes up (the deck cues run meanwhile); "feed": {"title", "shots": [...]} the BEACH FEED on the cockpit's screen
## (scripts/beach_feed.gd) till the launch. On the ship the mouse looks round freely (Cockpit.ship_look); on your pad,
## waiting, the machine is yours to walk about the port side of the deck (ROAM_*: clear of the shafts and the edge),
## and when the hold's up it walks itself back onto its pad and spools.
## THE FULL DECK (the Developer 2026-11-04: "build a full sized TSF carrier, the lore ones have 8 or 10 slots for
## launching"): "escort": {"livery": {...}, "to": [x, z]} fills every pad the flight leaves free (slots up to PADS) with
## another wing's AI machines (models only: no Wingman, no gameplay, every machine its own): up their elevators or
## already on the starboard pads, they launch with the flight, glide over the bow and peel away low over the water
## toward "to", gone once well off (ESCORT_GONE m from the player, or ESCORT_LIFE s).
## THE FREE START ("mode": "free" on the 10-lift carrier, "model": "tsf_carrier10"; the Developer 2026-11-05: "allow my
## movement, start mission with the screen off, i launch myself off the carrier with the others", "full player agency"):
##   every machine stands on its own lift down in the hangar (CarrierShip.slot_lift: the flight on the port lifts 1-5, the
##   second flight on 6-9, an escort on any left free). You open in a DARK cockpit, every screen off (the panels, the
##   MFDs, the HUD and its radar, the beach feed); I powers up (the hint on screen): the hands throw the start-up switches
##   and the screens boot (Embark.start_boot, the field start-up), then the feed comes up. From then the machine is
##   yours: walk the lift, the hangar floor and the deck, boost off whenever you like. Nothing locks you or launches you.
##   The lifts still go up on the deck's timing (hangar + its stagger), each with its machine or without: yours goes up
##   on cue whether you're on it or not; with nobody on it, up top, it goes back down after LIFT_IDLE s, and standing on
##   it down in the hangar calls it up again (CALL_T s). Any lift whose machine has launched goes back down (an open
##   shaft to boost up). The other nine power up, ride up, face the beach and launch on the existing timing ("hold" + their
##   stagger) without waiting for you; the flight's machines then circle low over the water off the side until you're
##   off the ship, the escorts peel away at once. The story (and the HUD's first orders) starts once you're off the ship
##   and Taka-1 is up (_story_t); the deck lines, cues, sounds and music run on the clock as before.
##   The hangar is walled (_hangar_clamp: the walls, the ceiling, each shaft, the rams, the gantries); the floor and the
##   platforms are ZoneFleet.CarrierDeck's. Another human's lift follows them the same way on every machine (their
##   network position); the AI are the host's, as before. Autopilot tests (no player input) launch the player scripted
##   as the AI (power at --carrier-power=T, default 2 s); --carrier-free gives a test run the free start's agency.

const STAGGER := 0.7  # s between the elevators starting (by slot)
const WARN := 1.0  # the beacons turn this long before a platform moves
const RISE := 6.0  # the hangar to the deck
const HOLD := 0.7
const TURN := 1.0
const WALK := 9.0  # m/s to the pad
const SETTLE := 0.4
const SPOOL := 1.6
const CLIMB := 3.2
const CLIMB_H := 34.0  # m over the deck at the top of the climb
const GLIDE_V := 52.0  # m/s the AI glide on at, over the bow, until the player has control (the flight's pace: HAND_CRUISE's)
const HAND_V := 48.0  # m/s forward the player has at the hand-off
const HAND_AGL := 10.0  # NOE height over the water the player settles to
const HAND_CRUISE := 0.13  # (the Developer 2026-11-14, "the player tends to overshoot other TSFs at the start": NOE's own minimum, 0.5, is
#   ~110 m/s and ran the player up through the wing gliding ahead at the flight's pace; this settles at ~55 m/s, the wheel opens it up)
const SKIP_AFTER := 1.0
const PADS := 10  # the carrier's launch pads: every one used at the launch (the flight, then an escort wing's)
const ESCORT_V := 120.0  # m/s the escort leaves at
const ESCORT_GONE := 5000.0
const ESCORT_LIFE := 90.0
## THE SECOND FLIGHT FIRST ("second_first": true on the old ship; the Developer 2026-11-05: "have the first four TSFs go up
## ahead of us on elevator, then we go onto the platform, elevator up, same sequence otherwise"): TAKA 5-8 stand on
## elevators 1-4 and go up first (to the starboard pads); our flight waits standing in the hangar's bay aft of each of
## those elevators, and when the platform is back down walks onto it and rides up to its port pad as before.
const QUEUE_T := 18.0  # s after the first machine's go before ours may step on (its ride, walk off, the platform down)
const BOARD_V := 5.0  # m/s the walk from the bay onto the platform
const BOARD_SETTLE := 1.0  # s on the platform before it goes up

var s  # Story
var m  # main.gd
var p: PilotMech
var fleet: ZoneFleet
var ship: CarrierShip
var bodies: Array = []  # {"w": Wingman or null (the player), "slot", "e", "wave", "pad", "phase", "t", "pos" (ship frame), "yaw" (ship frame), ...}
var clock := 0.0
var handed := false  # the player has control
var done := false
var _log := "--carrier-log" in OS.get_cmdline_user_args()
var _hand_clock := 0.0
var _pace_t := -99.0
var _hint: Label
var _input_after := true
var hold := 0.0  # the carrier_start's "hold": the clock before which nobody spools (THE WAIT ON THE PADS)
var deck: Array = []  # its "deck" cues, by clock time
var _deck_i := 0
var hangar_t := 0.0
## "launch_side": "bow" (over the bow, the default) or "port" / "starboard" (off that side: OPERATION: BEACHHEAD's carrier lies
## broadside to the beach and the flight hops off its port side toward it, the Developer 2026-11-04: "angle the carrier 90
## degrees, it would make more sense, so we all can just hop off the side towards the beach")
var launch_side := "bow"  # the carrier_start's "hangar": s before the first elevator goes up
var feed: BeachFeed = null
# THE SHIP'S SOUNDS (the Developer 2026-11-04: "sound effects during the carrier elevator bit, sound of the lifts, general ship
# sounds, warning beacons etc anything you'd expect in that setting"): the hangar's roar and the open deck's wind and guns as
# where you are (crossfaded; faded out after the launch), each elevator's klaxon while its beacons turn and its motor while it
# travels, the shafts' steam, the lift's start / stop clunks, the deflectors' hydraulics (Sfx one-shots, by distance); the
# deck's "sfx" cues: general quarters, the bosun's pipe before the captain
const AMB_DB := {"hangar": -8.0, "deck": -9.0}
const LIFT_DB := {"klaxon": -17.0, "motor": -6.0, "steam": -14.0}  # (the klaxon well down: the Developer 2026-11-04, "the klaxon sound here is kinda painful")
const LIFT_FALLOFF := 45.0
var _amb := {}  # "hangar" / "deck" -> AudioStreamPlayer
var _lift_snd: Array = []  # per elevator: {"klaxon", "motor", "steam": AudioStreamPlayer, "moving": bool}
var _amb_out := 0.0  # s since the launch: the ship's sounds fade
const ROAM_EDGE := 4.0  # m inside the deck's edge
const ROAM_SHAFT := 3.0  # m clear of the elevator shafts (the port side only: x < -(ELEV_HALF + this))
var _held := {}  # pads a machine flown on another PC stands on (a guest: the host's; no body here), kept clear of escorts
var _departing: Array = []  # the escort wing peeling away: {"node", "model", "pos", "vel", "t", "to"}
# THE FREE START
var free := false  # "mode": "free" on a hull with a lift per machine
var agency := false  # the player drives (false: an autopilot test, launched scripted)
var me: Dictionary = {}  # the player's body
var power_at := -1.0  # (tests: --carrier-power=T, the power-up pressed then)
var _humans: Array = []  # the lifts humans ride: {"e", "go", "state", "t", "who" (null: me, else the RemotePilot)}
var _pending_down := {}  # lift -> true: its lowering waits (someone under the platform)
var _prev_lp := Vector3.INF  # the player's ship-frame position last tick (_hangar_clamp)
var _story_t := 0.0  # the clock before which the story can't start (Taka-1 off her lift)
const TSF_H := 17.5  # m: a standing machine's top over its feet (the hangar's headroom: 24)
const BODY_R := 3.5  # m: its half width (kept off the walls, the shafts' edges, the gantries)
const LIFT_IDLE := 5.0  # s a human's lift waits up top with nobody on it before it goes down
const CALL_T := 1.2  # s standing on your lift down in the hangar calls it up
const ORBIT_R := 230.0  # m: the flight's circle over the water off the side, waiting for you


## Is the story's carrier start on? (and not --nocarrier)
static func wanted(story_data: Dictionary) -> bool:
	return story_data.get("carrier_start") is Dictionary and not "--nocarrier" in OS.get_cmdline_user_args()


## Slot n's elevator / wave (the same on every machine).
static func elevator_of(slot: int) -> int:
	return (maxi(slot, 1) - 1) % 5


## The story's carrier_start block's hull ("model") and whether it's THE FREE START.
static func model_of(mission: Dictionary) -> String:
	var cs = mission.get("story", {}).get("carrier_start", {})
	return String(cs.get("model", "tsf_carrier")) if cs is Dictionary else "tsf_carrier"


static func free_of(mission: Dictionary) -> bool:
	var cs = mission.get("story", {}).get("carrier_start", {})
	return cs is Dictionary and String(cs.get("mode", "")) == "free" and bool(CarrierShip.layout_of(model_of(mission)).get("walk", false))


## Where slot n starts (Story.start_of): [absolute world position, yaw]: on its elevator's platform down in the hangar
## (a sixth slot and on: on a starboard pad). The deck as ground is installed here (before the player is placed).
static func start_spot(mission: Dictionary, slot: int) -> Array:
	ZoneFleet.install_deck(mission)
	var x := ZoneFleet.carrier_xf(ZoneFleet.block_of(mission))
	if free_of(mission):  # (THE FREE START: on its own lift's platform, down in the hangar, facing the bow)
		var lifts: Array = CarrierShip.layout_of(model_of(mission))["lifts"]
		var le := CarrierShip.slot_lift(model_of(mission), slot)
		var c: Vector2 = lifts[le if le >= 0 else lifts.size() - 1]
		return [x * Vector3(c.x, CarrierShip.HANGAR_Y, c.y), x.basis.get_euler().y]
	var e := elevator_of(slot)
	var local := Vector3(0.0, CarrierShip.HANGAR_Y, CarrierShip.ELEV_Z[e])
	if (maxi(slot, 1) - 1) / 5 > 0:
		local = Vector3(CarrierShip.PAD_X, CarrierShip.DECK_Y, CarrierShip.ELEV_Z[e])
	return [x * local, x.basis.get_euler().y]


func setup(story, p_fleet: ZoneFleet) -> void:
	s = story
	m = story.m
	p = story.p
	fleet = p_fleet
	ship = fleet.carrier
	name = "CarrierStart"
	_input_after = m.shots_dir == "" and not Game.automated()
	var cfg: Dictionary = s.data.get("carrier_start", {})
	hold = float(cfg.get("hold", 0.0))
	deck = (cfg.get("deck", []) as Array).duplicate()
	deck.sort_custom(func(x, y): return float(x[0]) < float(y[0]))  # (run by clock time: an out-of-order cue held up every one after it)
	hangar_t = float(cfg.get("hangar", 0.0))
	launch_side = String(cfg.get("launch_side", "bow"))
	free = String(cfg.get("mode", "")) == "free" and bool(ship.layout.get("walk", false))
	agency = free and (_input_after or "--carrier-free" in OS.get_cmdline_user_args())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--carrier-power="):
			power_at = float(a.substr(16))
		elif a.begins_with("--carrier-hangar="):  # (tests: a shorter hangar wait / hold, for a short capture)
			hangar_t = float(a.substr(17))
		elif a.begins_with("--carrier-hold="):
			hold = float(a.substr(15))
	if free and not _input_after and power_at < 0.0 and "--carrier-free" not in OS.get_cmdline_user_args():
		power_at = 2.0  # (an autopilot test: nobody to press it)
	_sound_setup()
	var fd: Dictionary = cfg.get("feed", {})
	if not fd.is_empty() and m.shots_dir == "" or (not fd.is_empty() and "--feedshots" in OS.get_cmdline_user_args()):
		feed = BeachFeed.new()
		feed.setup(m, fd.get("shots", []), String(fd.get("title", "")))
	# The story's lead waits ahead of the bow, low over the water on the course: the flight forms on it at the hand-off.
	var cfg0: Dictionary = s.data.get("carrier_start", {})
	launch_side = String(cfg0.get("launch_side", "bow"))
	var lp := fleet.to_world(_launch_dir() * 420.0)
	lp.y = Terrain.surface(lp.x, lp.z)
	s.lead.pos = lp
	s.lead.yaw = fleet.ship_yaw() + _course_yaw()
	s.lead.noe = true
	if free:
		_setup_free(cfg)
		return
	_add(null, Net.my_slot)
	for cs in s.flight:
		var w = s.flight[cs]
		if w is Wingman and w.alive:
			_add(w, int(w.slot))
	for w in Game.wing:
		if w is RemotePilot and int(w.slot) >= 1 and int(w.slot) != Net.my_slot and (int(w.slot) - 1) / 5 == 0:
			# (another machine's pilot, flown there: only its elevator's run here, on the same timeline, so it isn't
			# seen rising through an open shaft or standing on a platform still down)
			var ge := elevator_of(int(w.slot))
			var queued := bool(cfg.get("second_first", false)) and ge < 4 and _second_count() > ge
			_held[ge * 2] = true
			bodies.append({"ghost": true, "w": w, "slot": int(w.slot), "e": ge, "phase": "wait", "t": 0.0,
				"go": hangar_t + float(int(w.slot) - 1) * STAGGER + (QUEUE_T + 28.0 / BOARD_V + BOARD_SETTLE if queued else 0.0), "free": false})
		elif w is RemotePilot and Net.is_human(int(w.slot)) and int(w.slot) > 5 and int(w.slot) <= Net.MAX_PILOTS and int(w.slot) != Net.my_slot:
			_held[elevator_of(int(w.slot)) * 2 + 1] = true  # (WING SIZE 8: 06-08 start on the deck's pads, start_spot; kept clear of escorts)
	for b: Dictionary in bodies:
		if not b.get("ghost", false):
			_pose(b, 0.0)
	_hint = Label.new()
	_hint.add_theme_font_override("font", Game.font)
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(0.55, 0.9, 1.0, 0.85))
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.position = Vector2(-260, -44)
	_hint.text = "SPACE / I : SKIP"
	_hint.visible = false
	if m.hud != null and "--nohud" not in OS.get_cmdline_user_args():
		m.hud.get_parent().add_child(_hint)
	# THE SECOND FLIGHT (OtherWing, IN FORMATION: TAKA 5-8, the host's Wingmen; a client's are puppets of the host's):
	# up on free pads, starboard first, launching with the flight
	var second := _second()
	var first_up := bool(cfg.get("second_first", false))
	for i in second.size():
		var w = second[i]
		if first_up and i < 4:
			if w is Wingman:
				_add_first(w, i)
			else:
				_add_first_ghost(w, i)
			continue
		if not (w is Wingman):  # (a guest's copy: the host flies it, to the pad it'd take here)
			_held[_free_pad(true)] = true
			continue
		var pd := _free_pad(true)
		if pd >= 0:
			_add(w, int(w.slot), pd)
	var esc: Dictionary = cfg.get("escort", {})
	if not esc.is_empty() and "--noescort" not in OS.get_cmdline_user_args():
		var pd := _free_pad(false)
		while pd >= 0:
			_add_escort(pd, esc)
			pd = _free_pad(false)
	LogBatch.out("CARRIER START: %d machines on the elevators (player slot %d, elevator %d)" % [bodies.size(), Net.my_slot, elevator_of(Net.my_slot) + 1])


## A pad nobody has (-1: none left); starboard (odd) ones first if asked.
func _free_pad(starboard_first: bool) -> int:
	var used := _held.duplicate()  # (a guest filled these with escorts: nine where the host had three)
	for b: Dictionary in bodies:
		if b.has("pad"):
			used[int(b["pad"])] = true
	var order: Array = range(1, PADS, 2) + range(0, PADS, 2) if starboard_first else range(PADS)
	for pd in order:
		if not used.has(pd):
			return pd
	return -1


## slot's machine: up its elevator (the flight's first wave) or, with `pad`, already standing on that pad.
func _add(w, slot: int, pad := -1) -> void:
	var e := elevator_of(slot)
	var wave := (maxi(slot, 1) - 1) / 5
	var b := {"w": w, "slot": slot, "e": e, "wave": wave, "pad": e * 2 + (1 if wave > 0 else 0), "t": 0.0,
		"phase": "wait" if wave == 0 else "settle", "yaw": 0.0, "go": float(maxi(slot, 1) - 1) * STAGGER,
		"pos": Vector3(0.0, CarrierShip.HANGAR_Y, CarrierShip.ELEV_Z[e]) if wave == 0 else Vector3(CarrierShip.PAD_X, CarrierShip.DECK_Y, CarrierShip.ELEV_Z[e]),
		"last": Vector3.INF, "gvel": Vector3.ZERO}
	if pad >= 0:
		b["e"] = pad / 2
		b["wave"] = 1
		b["pad"] = pad
		b["phase"] = "settle"
		b["go"] = float(pad) * STAGGER * 0.5
		b["pos"] = ship.pad(pad)
	if w != null:
		b["puppet0"] = w.puppet
		w.puppet = self
		w.story_park = false
		w.noe = false
	bodies.append(b)


## How many of the second flight are up (the ones who'd go up the lifts first).
func _second_count() -> int:
	return _second().size()


## The second flight's machines, by slot: the host's Wingmen; on a guest's machine the host's puppets of them (RemotePilots).
## (A guest counted none, so it never waited in the bay: it rode up in the first wave, with the second flight. Players
## 2026-12-14: "network players get launched from carrier with the second flight".)
func _second() -> Array:
	var out := []
	for w in Game.wing:
		if (w is Wingman or (w is RemotePilot and not Net.is_human(int(w.slot)))) and w.alive and OtherWing.owns(int(w.slot)) and not ReliefFlight.owns(int(w.slot)):
			out.append(w)
	out.sort_custom(func(x, y): return int(x.slot) < int(y.slot))
	return out


## THE SECOND FLIGHT FIRST on a guest's machine: the host flies the i-th machine up elevator i; here only that lift's run,
## on the same timeline (as another human's, setup), and our flight's machine on it back in the bay to wait its turn.
func _add_first_ghost(w, i: int) -> void:
	var b := {"ghost": true, "w": w, "slot": int(w.slot), "e": i, "phase": "wait", "t": 0.0, "go": hangar_t + float(i) * STAGGER, "free": false}
	_held[i * 2 + 1] = true
	bodies.append(b)
	for o: Dictionary in bodies:
		if o != b and int(o["e"]) == i and int(o.get("wave", 1)) == 0 and String(o["phase"]) == "wait" and not o.get("ghost", false):
			o["phase"] = "queue"
			o["pos"] = ship.bay(i)
			o["go_q"] = float(i) * STAGGER


## THE SECOND FLIGHT FIRST: the second flight's i-th machine on elevator i, going up first to that elevator's starboard
## pad; our flight's machine on that elevator steps back into the hangar's bay aft of it to wait its turn.
func _add_first(w, i: int) -> void:
	var pd := i * 2 + 1
	if _held.has(pd) or bodies.any(func(o): return int(o.get("pad", -1)) == pd):
		var alt := _free_pad(true)  # (WING SIZE 8, list item 26: a human in 06-08 stands on this pad: the next free one)
		if alt >= 0:
			pd = alt
	_add(w, int(w.slot))
	var b: Dictionary = bodies[-1]
	b["e"] = i
	b["wave"] = 0
	b["pad"] = pd
	b["phase"] = "wait"
	b["go"] = float(i) * STAGGER
	b["pos"] = Vector3(0.0, CarrierShip.HANGAR_Y, CarrierShip.ELEV_Z[i])
	for o: Dictionary in bodies:
		if o != b and int(o["e"]) == i and int(o.get("wave", 1)) == 0 and String(o["phase"]) == "wait" and not o.get("ghost", false):
			o["phase"] = "queue"
			o["pos"] = ship.bay(i)
			o["go_q"] = float(i) * STAGGER
	_pose(b, 0.0)


## Another wing's machine on a free pad (THE FULL DECK): a TSF model of its own, posed like a wingman's.
func _add_escort(pad: int, esc: Dictionary) -> void:
	var slot := 11 + pad  # (no wing slot: a number for its model's markings)
	var node := Node3D.new()
	node.name = "Escort_%d" % pad
	p.get_parent().add_child(node)
	var mo := MechModel.new(Color(0.84, 0.83, 0.78), Color(0.17, 0.2, 0.28), false, Livery.as_ai(esc.get("livery", {})), slot, MechModel.style_for({"flight": "escort", "role": "wingman"}))  # (an AI's machine: Livery.AI_MARKINGS)
	node.add_child(mo)
	_add(null, slot, pad)
	var b: Dictionary = bodies[-1]
	b["esc"] = true
	b["node"] = node
	b["model"] = mo
	b["to"] = esc.get("to", [6000.0, 6900.0])
	_pose(b, 0.0)


## The story waits on this (Story.update): the player isn't flying yet.
func busy() -> bool:
	return not handed


## Wingman.update: the AI's body is ours while it's on the ship and gliding off.
func drives(w) -> bool:
	for b: Dictionary in bodies:
		if b["w"] == w:
			return not b.get("free", false) and not b.get("ghost", false)
	return false


func drive(_w, _dt: float) -> void:
	pass  # (posed in _physics_process, after main's step)


## main.gd's keys while the deck start runs: true when the key was ours. The old start: SPACE / I skip. The free start:
## I powers up (dark), and does nothing else on the ship (no getting out on the deck); every other key is the machine's.
func key(event: InputEvent) -> bool:
	if not busy():
		return false
	if not free:
		if event.is_action_pressed("embark") or event.is_action_pressed("jump"):
			skip()
			return true
		return false
	var ph := String(me.get("power", ""))
	if event.is_action_pressed("embark"):
		if ph == "dark":
			power()
			return true
		return ph != "boot"  # (booting: Embark's own skip)
	return ph == "dark" and event.is_action_pressed("jump")


## SPACE / G: straight to the top of the climb (every machine of ours still on the ship).
func skip() -> void:
	if free or handed or clock < SKIP_AFTER:
		return
	for e in ship.lifts.size():
		ship.set_elevator(e, 0.0)
	for b: Dictionary in bodies:
		if b.get("roam", false):
			b["roam"] = false
			p.input_enabled = false
		if String(b["phase"]) in ["climb", "glide"] or b.get("free", false) or b.get("ghost", false):
			continue
		var pd := ship.pad(int(b["pad"]))
		b["ch"] = _climb_h(fleet.to_world(pd))
		b["pos"] = pd + Vector3(0, float(b["ch"]), 0)
		b["yaw"] = 0.0
		b["y0"] = pd.y
		b["last"] = Vector3.INF
		_go(b, "climb")
		b["t"] = CLIMB
	while _deck_i < deck.size():
		var c: Array = deck[_deck_i]
		_deck_i += 1
		if not String(c[1]) in ["say", "urgent", "sfx"]:
			s._cue(c)  # (the guns, the A-6s: the world goes on as it would have; the lines and the PA's sounds are dropped)
	LogBatch.out("CARRIER START skipped at %.1f s" % clock)


func _loop_player(sound: String) -> AudioStreamPlayer:
	var path := "res://audio/sfx/%s_1.mp3" % sound
	if not ResourceLoader.exists(path):
		return null
	var st := (load(path) as AudioStreamMP3).duplicate() as AudioStreamMP3
	st.loop = true
	var ap := AudioStreamPlayer.new()
	ap.stream = st
	ap.bus = "World"
	ap.volume_db = -80.0
	add_child(ap)
	return ap


func _sound_setup() -> void:
	if "--noshipsound" in OS.get_cmdline_user_args():
		return
	_amb["hangar"] = _loop_player("carrier_hangar_amb")
	_amb["deck"] = _loop_player("carrier_deck_amb")
	for k in _amb:
		if _amb[k] != null:
			(_amb[k] as AudioStreamPlayer).play(randf() * 5.0)
	for e in ship.lifts.size():
		_lift_snd.append({"klaxon": _loop_player("carrier_klaxon"), "motor": _loop_player("carrier_lift_motor"),
			"steam": _loop_player("carrier_steam"), "moving": false})


## Where the player is on the ship now: in the hangar (on its floor, or riding up but still under the deck) or on deck.
func _in_hangar() -> bool:
	if free:
		var lp := fleet.xf.affine_inverse() * p.pos
		return lp.y < CarrierShip.DECK_Y - 3.0 and absf(lp.x) < CarrierShip.DECK_W and lp.z > CarrierShip.BOW_Z and lp.z < CarrierShip.STERN_Z
	for b: Dictionary in bodies:
		if b["w"] == null and not b.get("esc", false):
			var ph := String(b["phase"])
			if ph == "wait":
				return true
			if ph == "ride":
				return ship.elevator_k(int(b["e"])) < 0.6
			return false
	return false


func _db_at(base: float, d: float) -> float:
	return base - 20.0 * log(1.0 + d / LIFT_FALLOFF) / log(10.0)


func _sound_tick(dt: float) -> void:
	if _amb.is_empty():
		return
	if handed:
		_amb_out += dt
	var fade := clampf(1.0 - _amb_out / 6.0, 0.0, 1.0)  # (gone over the bow: the ship's sounds die away behind you)
	var inside := _in_hangar()
	for k in _amb:
		var ap: AudioStreamPlayer = _amb[k]
		if ap == null:
			continue
		var on: bool = (String(k) == "hangar") == inside
		var want := float(AMB_DB[k]) if on and fade > 0.0 else -60.0
		want += 20.0 * log(maxf(fade, 0.001)) / log(10.0)
		ap.volume_db = move_toward(ap.volume_db, want, dt * 20.0)
		if fade <= 0.0 and ap.playing:
			ap.stop()
	var me := fleet.xf.affine_inverse() * p.pos
	for e in _lift_snd.size():
		var ls: Dictionary = _lift_snd[e]
		var at := ship.elevator_top(e)
		at.y = CarrierShip.DECK_Y
		var d := Vector2(me.x - at.x, me.z - at.z).length()
		var moving := ship.elevator_moving(e) and ship._wait[e] <= 0.0
		if moving != bool(ls["moving"]):
			ls["moving"] = moving
			if Game.sfx != null and fade > 0.0:
				Game.sfx.play("lift_start" if moving else "lift_stop", 2.0, 0.03, d)
		var lv := {"klaxon": ship._alarm[e] > 0.0, "motor": moving, "steam": moving}
		for k in lv:
			var ap: AudioStreamPlayer = ls[k]
			if ap == null:
				continue
			var want := _db_at(float(LIFT_DB[k]), d) if bool(lv[k]) and fade > 0.0 else -60.0
			if not ap.playing and want > -59.0:
				ap.play(randf() * 2.0)
			ap.volume_db = move_toward(ap.volume_db, want, dt * (60.0 if want > ap.volume_db else 30.0))
			if ap.playing and ap.volume_db <= -59.0 and want <= -59.0:
				ap.stop()


func _deflector_sound(pad: int) -> void:
	if Game.sfx == null or _amb.is_empty():
		return
	var at := fleet.to_world(ship.pad(pad))
	Game.sfx.play("carrier_deflector", 0.0, 0.05, p.pos.distance_to(at))


func _process(dt: float) -> void:
	_sound_tick(dt)
	if feed != null:
		feed.update(dt, not handed and not done and (not free or String(me.get("power", "")) == "on"))
		if handed:
			feed.queue_free()
			feed = null
	if free:
		_free_process()
		return
	if m.cockpit != null:
		var roaming := false
		var launching := false
		for b: Dictionary in bodies:
			roaming = roaming or b.get("roam", false)
			if b["w"] == null and not b.get("esc", false) and String(b["phase"]) in ["spool", "climb"]:
				launching = true
		# (the Developer 2026-11-14, "they can take off depending on where they are looking rather than straight ahead": the head
		# looks round freely on the ship, but from the spool it's eyes front, so at the hand-off the view, the hull and the
		# course are one, and the first mouse move doesn't swing the machine off toward where you'd been looking)
		m.cockpit.ship_look = not handed and not done and not roaming and not launching


func _physics_process(dt: float) -> void:
	_pace_log(dt)
	if not _departing.is_empty():
		_depart(dt)
	if free and agency and ship != null and p.alive:
		_hangar_clamp()  # (the hangar's walls and ceiling: after main's step, as long as this runs)
	if done or ship == null:
		return
	clock += dt
	while _deck_i < deck.size() and clock >= float(deck[_deck_i][0]):
		var c: Array = deck[_deck_i]
		_deck_i += 1
		if _log:
			LogBatch.out("CARRIER START t %6.2f  deck cue %s" % [clock, str(c.slice(1))])
		if String(c[1]) in ["say", "urgent"]:
			s._say(String(c[2]), String(c[1]) == "urgent")  # (on the air now: the beats' line queue isn't running yet)
		elif String(c[1]) == "sfx":
			if Game.sfx != null and not _amb.is_empty():
				Game.sfx.play(String(c[2]), float(c[3]) if c.size() > 3 else 0.0, 0.0)  # (the ship's PA: general quarters, the pipe)
		else:
			s._cue(c)
	for b: Dictionary in bodies:
		if b.get("free", false):
			continue
		if b.get("ghost", false):
			_ghost(b, dt)
			continue
		if not b.get("esc", false) and b["w"] != null and not (is_instance_valid(b["w"]) and b["w"].alive):
			b["free"] = true
			continue
		if free:
			if b.get("me", false) and agency:
				_me_tick(b, dt)
				continue
			_step_free(b, dt)
		else:
			_step(b, dt)
		if not b.get("free", false):
			_pose(b, dt)
	if free:
		_free_physics(dt)
	elif _hint != null:
		_hint.visible = not handed and clock >= SKIP_AFTER
	if handed:
		var left := false
		for b: Dictionary in bodies:
			left = left or not b.get("free", false)
		if not left:
			done = true
			if _hint != null:
				_hint.queue_free()
			LogBatch.out("CARRIER START over at %.1f s" % clock)


## After the hand-off (it runs on after the start's own steps are done): the throttle's ease up, and (--carrier-log) the pace,
## a line a second for 16 s.
var _pace_clock := 0.0
var _pace_ramp := false
var _pace_set := 0.0
func _pace_log(dt: float) -> void:
	_pace_clock = clock if not handed else _pace_clock + dt
	if handed and _pace_ramp and p.alive and p.noe:
		# THE PACE OFF THE DECK: the flight's own pace while it's still close ahead (not on up through it), then the throttle
		# eases up to NOE's usual (Story's 0.6) as it pulls away, so the player keeps up; the wheel touched, the player's own
		var t := _pace_clock - _hand_clock
		if absf(p.cruise - _pace_set) > 0.01:
			_pace_ramp = false  # (the player's hand on the throttle)
		else:
			_pace_set = lerpf(HAND_CRUISE, 0.6, smoothstep(2.0, 6.0, t))
			p.cruise = _pace_set
			if t > 6.0:
				_pace_ramp = false
	if handed and _log and _pace_clock - _pace_t >= 1.0 and _pace_clock - _hand_clock < 16.0:
		# (--carrier-log: the pace after the hand-off: the player's speed and heading off the course, the nearest of the flight)
		_pace_t = _pace_clock
		var fwd := fleet.xf.basis * _launch_dir()
		var near := INF
		var ahead := 0.0
		for w in Game.wing:
			if w is Wingman and w.alive and w.pos.distance_to(p.pos) < near:
				near = w.pos.distance_to(p.pos)
				ahead = (w.pos - p.pos).dot(fwd)
		var hv := Vector3(p.vel.x, 0.0, p.vel.z)
		LogBatch.out("CARRIER PACE t+%.0f  you %.0f m/s, %.0f deg off the course  nearest of the flight %.0f m, %.0f m %s" % [_pace_clock - _hand_clock,
			hv.length(), rad_to_deg(hv.angle_to(fwd)) if hv.length() > 1.0 else 0.0, near, absf(ahead), "ahead" if ahead >= 0.0 else "behind"])


func _go(b: Dictionary, ph: String) -> void:
	if _log:
		LogBatch.out("CARRIER START t %6.2f  %s (slot %d, elevator %d) -> %s" % [clock, ("ESCORT" if b.get("esc", false) else "ME") if b["w"] == null else String(b["w"].callsign), int(b["slot"]), int(b["e"]) + 1, ph])
	b["phase"] = ph
	b["t"] = 0.0


func _course_yaw() -> float:
	match launch_side:
		"port":
			return PI * 0.5  # (ship frame: facing -x, off the port side)
		"starboard":
			return -PI * 0.5
	return 0.0  # (ship frame: over the bow)


## The way off the ship, in its frame: over the bow (-z) or off a side.
func _launch_dir() -> Vector3:
	match launch_side:
		"port":
			return Vector3(-1, 0, 0)
		"starboard":
			return Vector3(1, 0, 0)
	return Vector3(0, 0, -1)


func _step(b: Dictionary, dt: float) -> void:
	b["t"] = float(b["t"]) + dt
	var t: float = b["t"]
	var e: int = b["e"]
	match String(b["phase"]):
		"queue":
			# (THE SECOND FLIGHT FIRST: standing in the bay aft of the shaft till the platform is back down)
			if clock >= hangar_t + float(b["go_q"]) + QUEUE_T and not ship.elevator_moving(e) and ship.elevator_k(e) <= 0.001:
				_go(b, "board")
		"board":
			var to := Vector3(0.0, CarrierShip.HANGAR_Y, CarrierShip.ELEV_Z[e])
			var at: Vector3 = b["pos"]
			var d := to - at
			var dist := d.length()
			if dist < 0.2:
				b["pos"] = to
				_go(b, "aboard")
			else:
				var v := BOARD_V * clampf(dist / 4.0 + 0.35, 0.0, 1.0)
				b["pos"] = at + d / dist * minf(v * dt, dist)
		"aboard":
			if t >= BOARD_SETTLE:
				ship.move_elevator(e, true, RISE, WARN)
				_go(b, "ride")
				_gesture(b, "order")
		"wait":
			if clock >= hangar_t + float(b["go"]):
				ship.move_elevator(e, true, RISE, WARN)
				_go(b, "ride")
				_gesture(b, "order")  # (the lift's call: the master switch on the right pod)
		"ride":
			b["pos"] = ship.elevator_top(e)
			if ship.elevator_k(e) >= 0.999 and not ship.elevator_moving(e):
				_go(b, "hold")
		"hold":
			if t >= HOLD:
				var to := ship.pad(int(b["pad"]))
				var at: Vector3 = b["pos"]
				b["yaw0"] = b["yaw"]
				b["yaw1"] = atan2(-(to.x - at.x), -(to.z - at.z))
				_go(b, "turn_out")
		"turn_out":
			b["yaw"] = lerp_angle(float(b["yaw0"]), float(b["yaw1"]), MechModel.servo_ease(clampf(t / TURN, 0.0, 1.0)))
			if t >= TURN:
				_go(b, "walk")
		"walk":
			var to := ship.pad(int(b["pad"]))
			var at: Vector3 = b["pos"]
			var d := Vector3(to.x - at.x, 0.0, to.z - at.z)
			var dist := d.length()
			if not b.get("left_lift", false) and absf(at.x) > CarrierShip.ELEV_HALF + 3.0:
				b["left_lift"] = true
				if _lift_wanted(e, b):
					ship.move_elevator(e, false, RISE, 0.6)  # (back down: the hangar's next)
			if dist < 0.2:
				b["pos"] = to
				b["yaw0"] = b["yaw"]
				_go(b, "turn_in")
			else:
				var v := WALK * clampf(dist / 4.0 + 0.35, 0.0, 1.0)
				b["pos"] = at + d / dist * minf(v * dt, dist)
				b["pos"].y = to.y
		"turn_in":
			b["yaw"] = lerp_angle(float(b["yaw0"]), _course_yaw(), MechModel.servo_ease(clampf(t / TURN, 0.0, 1.0)))
			if t >= TURN:
				if not b.get("defl", false):
					b["defl"] = true
					ship.raise_deflector(int(b["pad"]), true)  # (up behind it, on the pad and facing out)
					_deflector_sound(int(b["pad"]))
				_go(b, "settle")
		"settle":
			if t >= SETTLE:
				_go(b, "spool" if clock >= hold + float(b["go"]) else "ready")
				if String(b["phase"]) == "spool":
					_gesture(b, "form")
		"ready":
			# (THE WAIT ON THE PADS: on the pad, the deflector up, the units idling, till the hold's up; the player's
			# free to walk about the deck meanwhile)
			if b["w"] == null and not b.get("esc", false) and not b.get("roam", false) and _input_after and not b.get("roamed", false):
				b["roam"] = true
				b["roamed"] = true
				p.input_enabled = true
				m.cockpit.ship_look = false
			if clock >= hold + float(b["go"]):
				if b.get("roam", false):
					b["roam"] = false
					p.input_enabled = false
					m.cockpit.ship_look = true
					var lp := fleet.xf.affine_inverse() * p.pos
					b["pos"] = Vector3(lp.x, (b["pos"] as Vector3).y, lp.z)
					b["yaw"] = wrapf(p.yaw - fleet.ship_yaw(), -PI, PI)
					var pd := ship.pad(int(b["pad"]))
					if Vector2(lp.x - pd.x, lp.z - pd.z).length() > 1.0:
						b["yaw0"] = b["yaw"]
						b["yaw1"] = atan2(-(pd.x - lp.x), -(pd.z - lp.z))
						_go(b, "turn_back")
						return
				_go(b, "spool")
				_gesture(b, "form")
		"turn_back":
			# (back from walking about: face the pad, walk onto it, turn onto the course; then the spool)
			b["yaw"] = lerp_angle(float(b["yaw0"]), float(b["yaw1"]), MechModel.servo_ease(clampf(t / TURN, 0.0, 1.0)))
			if t >= TURN:
				_go(b, "walk")
		"spool":
			ship.pad_blast(int(b["pad"]), true)
			if t >= SPOOL:
				b["y0"] = (b["pos"] as Vector3).y
				b["ch"] = _climb_h(fleet.to_world(b["pos"]))
				_go(b, "climb")
				_gesture(b, "voice")
		"climb":
			var k := clampf(t / CLIMB, 0.0, 1.0)
			var at: Vector3 = b["pos"]
			at.y = float(b["y0"]) + float(b.get("ch", CLIMB_H)) * (k * k * (3.0 - 2.0 * k) * 0.6 + k * 0.4)
			b["pos"] = at
			if t > 0.9:
				ship.pad_blast(int(b["pad"]), false)
			if t > 1.5:
				ship.raise_deflector(int(b["pad"]), false)
			if k >= 1.0:
				if b["w"] == null and not b.get("esc", false):
					_hand_off(b)
				else:
					b["gpos"] = fleet.to_world(b["pos"])
					# (off the top of the climb at the player's hand-off pace, HAND_V: from a standstill they were still ~10 m/s when
					# released, and the player, handed 48, ran up into the one ahead; the Developer 2026-11-15 "i still shoot ahead and
					# nearly crash into the TSF in front of me when launching")
					b["gvel"] = fleet.xf.basis * _launch_dir() * HAND_V
					_go(b, "glide")
		"glide":
			# Over the bow and on, easing down toward the water, until the player has control (the story's on).
			var fwd := fleet.xf.basis * _launch_dir()
			var gv: Vector3 = b["gvel"]
			var hv := Vector3(gv.x, 0, gv.z).move_toward(fwd * GLIDE_V, 14.0 * dt)
			var gp: Vector3 = b["gpos"]
			var floor_y := Terrain.ground_surface(gp)
			var want_y := floor_y + 22.0
			if Game.lasers != null:
				want_y = minf(want_y, float(Game.lasers.feet_ceiling(gp.x, gp.z, LaserNet.body_top(1.0), floor_y)[0]) - 3.0)
			var vy := clampf((maxf(want_y, floor_y + 8.0) - gp.y) * 0.5, -8.0, 4.0)
			gv = Vector3(hv.x, vy, hv.z)
			gp += gv * dt
			b["gpos"] = gp
			b["gvel"] = gv
			if handed and t > 0.3:
				if b.get("esc", false):
					_escort_away(b)
				else:
					_release(b)


## How high the climb off the pad goes: CLIMB_H, or under the Laser-class's displayed ceiling there (3 m clear of it;
## never under 6 m: off the deck at least).
func _climb_h(at: Vector3) -> float:
	if Game.lasers == null:
		return CLIMB_H
	var fc := float(Game.lasers.feet_ceiling(at.x, at.z, LaserNet.body_top(0.0), at.y)[0])
	return clampf(fc - 3.0 - at.y, 6.0, CLIMB_H)


## Another machine's pilot: its elevator up at its time, back down once it has walked off (the launch's own timing).
func _ghost(b: Dictionary, dt: float) -> void:
	b["t"] = float(b["t"]) + dt
	if String(b["phase"]) == "wait" and clock >= float(b["go"]):
		ship.move_elevator(int(b["e"]), true, RISE, WARN)
		b["phase"] = "ride"
		b["t"] = 0.0
	elif String(b["phase"]) == "ride" and float(b["t"]) > WARN + RISE + 1.5 + HOLD + TURN + 2.0:
		if _lift_wanted(int(b["e"]), b):
			ship.move_elevator(int(b["e"]), false, RISE, 0.6)
		b["free"] = true


## Whether another machine still has to come up lift e (then it goes back down for it; else it stays up, flush with the deck,
## through the launch: the Developer 2026-11-08, "hold the elevators up when we take off").
func _lift_wanted(e: int, me: Dictionary) -> bool:
	for o: Dictionary in bodies:
		if o != me and int(o["e"]) == e and String(o["phase"]) in ["queue", "board", "aboard", "wait"]:
			return true
	return false


## The pose this step: the player's machine (after main's step: its camera rides it) or a wingman's.
func _pose(b: Dictionary, dt: float) -> void:
	var ph := String(b["phase"])
	var world: Vector3 = b["gpos"] if ph == "glide" else fleet.to_world(b["pos"])
	var yaw := fleet.ship_yaw() + float(b["yaw"])
	var last: Vector3 = b["last"]
	var raw := (world - last) / dt if last != Vector3.INF and dt > 0.0 else Vector3.ZERO
	b["last"] = world
	# (smoothed: frame to frame the step comes out 4.98, 5.04, 4.98 m/s, and that ripple was the machine's acceleration, the
	# cockpit's arms swaying back and forth every three frames on the walk to the lift: the Developer's playtest 2026-11-21,
	# "my hands/arms jitter when autowalked to elevator")
	var sv0: Vector3 = b.get("sv", raw)
	var vel: Vector3 = raw if raw.distance_to(sv0) > 15.0 else sv0.lerp(raw, minf(dt * 6.0, 1.0))  # (a jump, a placement: as it is)
	b["sv"] = vel
	var walking := ph == "walk" or ph == "board"
	var on_feet := ph in ["queue", "board", "aboard", "wait", "ride", "hold", "turn_out", "walk", "turn_in", "settle", "ready", "spool", "dark"]
	var w = b["w"]
	if b.get("roam", false):
		_roam_clamp()
		return  # (walking about the deck: its own steps)
	var mo: MechModel = null
	if b.get("esc", false):
		var nd: Node3D = b["node"]
		nd.position = world
		nd.rotation = Vector3(0, yaw, 0)
		mo = b["model"]
	elif w == null:
		p.input_enabled = false
		p.pos = world
		p.yaw = yaw
		p.yaw_target = yaw
		p.vel = Vector3(vel.x, 0.0, vel.z) if on_feet else vel  # (riding the lift: its climb isn't the machine's speed)
		p.grounded = on_feet
		p.agl = 0.0 if on_feet else world.y - Terrain.ground_surface(world)
		if walking:
			p.stride += vel.length() * dt / 7.0
		return
	else:
		var wm: Wingman = w
		wm.pos = world
		wm.vel = vel if ph != "glide" else b["gvel"]
		wm.yaw = yaw
		wm.agl = 0.0 if on_feet else world.y - Terrain.ground_surface(world)
		wm.noe = ph == "glide"
		wm.position = world
		wm.rotation = Vector3(0, yaw, 0)
		mo = wm.model
	if mo == null:
		return
	mo.grounded = on_feet
	match ph:
		"spool":
			var k := clampf(float(b["t"]) / SPOOL, 0.0, 1.0)
			mo.throttle = k * 0.8
			mo.thrust_dir = Vector3(0, 1, 0) * k * 0.6
			mo.stance = 0.0
		"climb":
			mo.throttle = 1.0
			mo.thrust_dir = Vector3(0, 1, 0)
			mo.stance = 0.0
		"glide":
			var gvv: Vector3 = b["gvel"]
			var hv := Vector2(gvv.x, gvv.z).length()
			mo.throttle = clampf(0.6 + hv / 160.0, 0.0, 1.0)
			mo.stance = move_toward(mo.stance, 1.0 if hv > 30.0 else 0.0, dt * 0.9)
			mo.thrust_dir = mo.thrust_dir.lerp(Vector3(0, 0.35, -hv / 40.0).limit_length(1.0), minf(dt * 3.0, 1.0))
		_:
			mo.throttle = 0.0
			mo.thrust_dir = Vector3.ZERO
			mo.stance = 0.0
			if walking or ph in ["turn_out", "turn_in", "face"]:
				mo.stride += maxf(vel.length() * dt / 7.0, 0.012 if ph != "walk" else 0.0)


## The player's: the top of the climb, the stick is theirs: NOE, low over the water, on the course.
func _hand_off(b: Dictionary) -> void:
	b["free"] = true
	handed = true
	_hand_clock = clock
	var fwd := fleet.xf.basis * _launch_dir()
	p.grounded = false
	p.set_noe(true)
	p.noe_agl = HAND_AGL
	p.cruise = HAND_CRUISE  # (the flight's pace: not on through the wing ahead; _pace_log eases it up as they pull away)
	_pace_set = HAND_CRUISE
	_pace_ramp = true
	p.vel = fwd * HAND_V + Vector3(0, 1.0, 0)
	p.yaw = atan2(-fwd.x, -fwd.z)  # (dead ahead off the deck: the course, wherever the head was)
	p.yaw_target = p.yaw
	if m.cockpit != null:
		m.cockpit.look_off = Vector2.ZERO
	p.input_enabled = _input_after
	if _hint != null:
		_hint.visible = false
	LogBatch.out("CARRIER START hand-off at %.1f s: NOE at %.0f m over the deck, the story begins" % [clock, float(b.get("ch", CLIMB_H))])
	if _log:
		LogBatch.out("CARRIER START t %6.2f  ME -> control" % clock)
	# The AI that are still on the ship carry on; those gliding join the flight now (_step's glide).


func _release(b: Dictionary) -> void:
	b["free"] = true
	var wm: Wingman = b["w"]
	if wm.puppet == self:
		wm.puppet = b.get("puppet0", null)
	wm.noe = true
	wm.story_park = false
	wm.vel = b["gvel"]
	if _log:
		LogBatch.out("CARRIER START t %6.2f  %s -> the flight" % [clock, wm.callsign])


## Walking about the deck: kept on the port side, inside the edge, clear of the shafts (and on the deck, not off it).
func _roam_clamp() -> void:
	var inv := fleet.xf.affine_inverse()
	var lp := inv * p.pos
	var hw := CarrierShip.DECK_W - ROAM_EDGE
	var cx := clampf(lp.x, -hw, -(CarrierShip.ELEV_HALF + ROAM_SHAFT))
	var cz := clampf(lp.z, CarrierShip.DECK_TAPER_Z + 10.0, CarrierShip.DECK_STERN_CH_Z - ROAM_EDGE)
	if cx != lp.x or cz != lp.z:
		var w := fleet.xf * Vector3(cx, lp.y, cz)
		p.pos = Vector3(w.x, p.pos.y, w.z)
		p.vel = Vector3(0.0, p.vel.y, 0.0)


func _gesture(b: Dictionary, g: String) -> void:
	if free:
		return  # (the free start: the start-up's own switches, Embark.start_boot)
	if b["w"] == null and not b.get("esc", false) and m.cockpit != null and m.cockpit.has_method("gesture"):
		m.cockpit.gesture(g)


## The escort wing's machine off the pad's glide: away low over the water toward its sector.
func _escort_away(b: Dictionary) -> void:
	b["free"] = true
	var to: Array = b["to"]
	_departing.append({"node": b["node"], "model": b["model"], "pos": b["gpos"], "vel": b["gvel"], "t": 0.0,
		"to": Vector3(float(to[0]), 0.0, float(to[1])) + Vector3(randf_range(-300, 300), 0, randf_range(-300, 300))})
	if _log:
		LogBatch.out("CARRIER START t %6.2f  ESCORT (slot %d) -> away" % [clock, int(b["slot"])])


func _depart(dt: float) -> void:
	for i in range(_departing.size() - 1, -1, -1):
		var d: Dictionary = _departing[i]
		var nd: Node3D = d["node"]
		d["t"] = float(d["t"]) + dt
		var gp: Vector3 = d["pos"]
		if not is_instance_valid(nd) or float(d["t"]) > ESCORT_LIFE or (float(d["t"]) > 8.0 and gp.distance_to(p.pos) > ESCORT_GONE):
			if is_instance_valid(nd):
				nd.queue_free()
			_departing.remove_at(i)
			continue
		var to: Vector3 = d["to"]
		var dir := Vector3(to.x - gp.x, 0, to.z - gp.z).normalized()
		var gv: Vector3 = d["vel"]
		var hv := Vector3(gv.x, 0, gv.z).move_toward(dir * ESCORT_V, 16.0 * dt)
		var floor_y := Terrain.ground_surface(gp)
		var vy := clampf((floor_y + 18.0 - gp.y) * 0.5, -8.0, 4.0)
		gv = Vector3(hv.x, vy, hv.z)
		gp += gv * dt
		d["pos"] = gp
		d["vel"] = gv
		nd.position = gp
		nd.rotation = Vector3(0, atan2(-hv.x, -hv.z), 0)
		var mo: MechModel = d["model"]
		var sp := hv.length()
		mo.grounded = false
		mo.throttle = clampf(0.6 + sp / 160.0, 0.0, 1.0)
		mo.stance = move_toward(mo.stance, 1.0 if sp > 30.0 else 0.0, dt * 0.9)
		mo.thrust_dir = mo.thrust_dir.lerp(Vector3(0, 0.35, -sp / 40.0).limit_length(1.0), minf(dt * 3.0, 1.0))


func _exit_tree() -> void:
	if free and m != null and m.embark != null:
		m.embark.hold_dark = false
	if _hint != null and is_instance_valid(_hint):
		_hint.queue_free()
	if feed != null and is_instance_valid(feed):
		feed.queue_free()



# --- THE FREE START ------------------------------------------------------------------------------------------------

func _setup_free(cfg: Dictionary) -> void:
	var used := {}
	_add_free(null, Net.my_slot, used)
	me = bodies[0]
	me["power"] = "dark"
	for cs in s.flight:
		var w = s.flight[cs]
		if w is Wingman and w.alive:
			_add_free(w, int(w.slot), used)
	for w in Game.wing:
		if w is Wingman and w.alive and OtherWing.owns(int(w.slot)) and not ReliefFlight.owns(int(w.slot)):
			_add_free(w, int(w.slot), used)
	# Other humans: their lift runs here by their position (as yours does), so every machine sees the same lifts.
	for w in Game.wing:
		if w is RemotePilot and int(w.slot) >= 1 and int(w.slot) != Net.my_slot:
			var e := _lift_for(int(w.slot), used)
			if e >= 0:
				used[e] = true
				_humans.append({"e": e, "go": _go_of(e), "state": "wait", "t": 0.0, "who": w})
	var esc: Dictionary = cfg.get("escort", {})
	if not esc.is_empty() and "--noescort" not in OS.get_cmdline_user_args():
		for e in ship.lifts.size():
			if not used.has(e):
				used[e] = true
				_add_escort_free(e, esc)
	if agency:
		_humans.append({"e": int(me["e"]), "go": float(me["go"]), "state": "wait", "t": 0.0, "who": null})
	# Dark: every screen off till the power-up (the cockpit's panels, the MFDs, the HUD and its radar; the feed waits).
	if m.cockpit != null:
		m.cockpit.set_screens("dark")
		m.cockpit.screen_power = 0.0
		_mfds(false)
		m._sync_views()
	p.input_enabled = false  # (the HUD: Embark.hold_dark, set by _free_process once main has made the Embark)
	_story_t = hold + SPOOL + CLIMB  # (Taka-1, lift 1: at the top of her climb)
	_hint = Label.new()
	_hint.add_theme_font_override("font", Game.font)
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_color", Color(0.55, 0.9, 1.0, 0.9))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position = Vector2(-300, -120)
	_hint.size = Vector2(600, 30)
	_hint.text = "I : POWER UP"
	if m.hud != null and "--nohud" not in OS.get_cmdline_user_args():
		m.hud.get_parent().add_child(_hint)
	LogBatch.out("CARRIER START (FREE): %d machines on the lifts of the %s (player slot %d, lift %d)%s" % [bodies.size(), ship.model,
		Net.my_slot, int(me["e"]) + 1, "" if agency else ", scripted (no player input)"])


## Slot n's lift on this hull, or a free one if its own is taken / it has none (-1: none left).
func _lift_for(slot: int, used: Dictionary) -> int:
	var e := CarrierShip.slot_lift(ship.model, slot)
	if e >= 0 and not used.has(e):
		return e
	for k in ship.lifts.size():
		if not used.has(k):
			return k
	return -1


## Lift e's stagger (s after the hangar wait / the hold): bow to stern, port then starboard.
func _go_of(e: int) -> float:
	return float(e % 5) * STAGGER + float(e / 5) * STAGGER * 0.5


func _add_free(w, slot: int, used: Dictionary) -> void:
	var e := _lift_for(slot, used)
	if e < 0:
		return
	used[e] = true
	var top := ship.elevator_top(e)
	var b := {"w": w, "slot": slot, "e": e, "phase": "wait", "t": 0.0, "yaw": 0.0, "go": _go_of(e),
		"pos": Vector3(top.x, CarrierShip.HANGAR_Y, top.z), "last": Vector3.INF, "gvel": Vector3.ZERO, "me": w == null}
	if w != null:
		b["puppet0"] = w.puppet
		w.puppet = self
		w.story_park = false
		w.noe = false
	bodies.append(b)


func _add_escort_free(e: int, esc: Dictionary) -> void:
	var slot := 11 + e
	var node := Node3D.new()
	node.name = "Escort_%d" % e
	p.get_parent().add_child(node)
	var mo := MechModel.new(Color(0.84, 0.83, 0.78), Color(0.17, 0.2, 0.28), false, Livery.as_ai(esc.get("livery", {})), slot, MechModel.style_for({"flight": "escort", "role": "wingman"}))  # (an AI's machine: Livery.AI_MARKINGS)
	node.add_child(mo)
	var top := ship.elevator_top(e)
	bodies.append({"w": null, "slot": slot, "e": e, "phase": "wait", "t": 0.0, "yaw": 0.0, "go": _go_of(e),
		"pos": Vector3(top.x, CarrierShip.HANGAR_Y, top.z), "last": Vector3.INF, "gvel": Vector3.ZERO,
		"esc": true, "node": node, "model": mo, "to": esc.get("to", [6000.0, 6900.0])})
	_pose(bodies[-1], 0.0)


## The power-up (I, or --carrier-power): the start-up's hands and boot (Embark.start_boot), the screens after it.
func power() -> void:
	if String(me.get("power", "")) != "dark":
		return
	me["power"] = "boot"
	if m.embark != null:
		m.embark.hold_dark = false
		m.embark.start_boot()
	if _hint != null:
		_hint.visible = false
	LogBatch.out("CARRIER START power-up at %.1f s" % clock)


## The console MFDs off (a black cover over each page, drawn once) or on.
var _mfd_covers: Array = []


func _mfds(on: bool) -> void:
	if m.cockpit == null:
		return
	if _mfd_covers.is_empty():
		for mf in m.cockpit.mfds:
			var vp := (mf as Node).get_parent() as SubViewport
			if vp == null:
				continue
			var cr := ColorRect.new()
			cr.color = Color.BLACK
			cr.size = Vector2(vp.size)
			cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vp.add_child(cr)
			_mfd_covers.append(cr)
	for cr: ColorRect in _mfd_covers:
		if is_instance_valid(cr) and cr.visible == on:
			cr.visible = not on
			var vp := cr.get_parent() as SubViewport
			if vp != null:
				vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Per frame: the power's state (the boot's end), the screens, the mouse look, the hint.
func _free_process() -> void:
	var pw := String(me.get("power", ""))
	if pw == "dark":
		if m.cockpit != null and m.cockpit.screens != "dark":
			m.cockpit.set_screens("dark")
		if m.embark != null and not m.embark.hold_dark:
			m.embark.hold_dark = true
			m.hud.visible = false
	elif pw == "boot":
		var booting: bool = m.embark != null and m.embark.busy()
		_mfds(not booting or m.embark.t >= Embark.B_BOOT)
		if not booting:
			me["power"] = "on"
			_mfds(true)
			if agency:
				p.input_enabled = true
			LogBatch.out("CARRIER START powered up at %.1f s: the machine is yours" % clock)
	if m.cockpit != null:
		m.cockpit.ship_look = not handed and not done and (pw != "on" or not agency)
	if _hint != null:
		var t := ""
		if pw == "dark":
			t = "I : POWER UP"
		elif pw == "on" and agency and not handed and _off_ship() and clock < _story_t:
			t = "STAND BY OFF THE SHIP - TAKA FLIGHT IS LAUNCHING"
		elif pw == "on" and agency and not handed and clock < 12.0 + float(me.get("on_t", 0.0)):
			t = "YOUR TSF - LAUNCH WHEN YOU'RE READY - STAY LOW OVER THE WATER"
		_hint.text = t
		_hint.visible = t != "" and agency and (pw != "dark" or fmod(clock, 1.2) < 0.85)


## Per tick, after the bodies: the power at --carrier-power, the humans' lifts, the deferred lowerings, the story's start.
func _free_physics(dt: float) -> void:
	if _log and agency and int(clock / dt) % int(round(1.0 / dt)) == 0:
		var lp := fleet.xf.affine_inverse() * p.pos
		LogBatch.out("CARRIER START t %6.2f  ME at ship (%.1f, %.1f, %.1f) %s vel %.1f %s lift %d k %.2f" % [clock, lp.x, lp.y, lp.z,
			"grounded" if p.grounded else "airborne", p.vel.length(), String(me.get("power", "")), int(me["e"]) + 1, ship.elevator_k(int(me["e"]))])
	if power_at >= 0.0 and clock >= power_at and String(me.get("power", "")) == "dark":
		power()
	if String(me.get("power", "")) == "on" and not me.has("on_t"):
		me["on_t"] = clock
	for h: Dictionary in _humans:
		_human_lift(h, dt)
	if agency and p.alive and not handed:
		_body_push()
	for e in _pending_down.keys():
		if not _someone_under(int(e)):
			_pending_down.erase(e)
			ship.move_elevator(int(e), false, RISE, 0.6)


## The player's body in the free start: nobody poses it; its lift and the story's start are watched.
func _me_tick(b: Dictionary, _dt: float) -> void:
	if not handed and clock >= _story_t and _off_ship() and String(me.get("power", "")) == "on":
		handed = true
		b["free"] = true
		if _hint != null:
			_hint.visible = false
		LogBatch.out("CARRIER START: off the ship at %.1f s (%s), the story begins" % [clock, "NOE" if p.noe else ("HAF" if p.haf else "jump mode")])


## Off the ship: in the air, and off the deck's outline or well over it.
func _off_ship() -> bool:
	if p.grounded:
		return false
	var lp := fleet.xf.affine_inverse() * p.pos
	if lp.y > CarrierShip.DECK_Y + 25.0:
		return true
	return absf(lp.x) > CarrierShip.DECK_W + 2.0 or lp.z < CarrierShip.BOW_Z - 2.0 or lp.z > CarrierShip.STERN_Z + 2.0


## The other machines: up their lifts on the deck's timing, face the beach, launch at the hold (+ stagger), the lift back
## down behind them; the flight circles off the side till you're off, the escorts leave; a scripted player as the AI.
func _step_free(b: Dictionary, dt: float) -> void:
	b["t"] = float(b["t"]) + dt
	var t: float = b["t"]
	var e: int = b["e"]
	match String(b["phase"]):
		"wait":
			b["pos"] = ship.elevator_top(e)
			if clock >= hangar_t + float(b["go"]):
				ship.move_elevator(e, true, RISE, WARN)
				_go(b, "ride")
		"ride":
			b["pos"] = ship.elevator_top(e)
			if ship.elevator_k(e) >= 0.999 and not ship.elevator_moving(e):
				_go(b, "hold")
		"hold":
			if t >= HOLD:
				b["yaw0"] = b["yaw"]
				_go(b, "face")
		"face":
			var turn := TURN * 1.8  # (a quarter turn on the platform toward the beach)
			b["yaw"] = lerp_angle(float(b["yaw0"]), _course_yaw(), MechModel.servo_ease(clampf(t / turn, 0.0, 1.0)))
			if t >= turn:
				_go(b, "ready")
		"ready":
			if clock >= hold + float(b["go"]) and (not b.get("me", false) or String(me.get("power", "")) == "on"):
				_go(b, "spool")
		"spool":
			ship.pad_blast(-1 - e, true)
			if t >= SPOOL:
				b["y0"] = (b["pos"] as Vector3).y
				b["ch"] = _climb_h(fleet.to_world(b["pos"]))
				_go(b, "climb")
		"climb":
			var k := clampf(t / CLIMB, 0.0, 1.0)
			var at: Vector3 = b["pos"]
			at.y = float(b["y0"]) + float(b.get("ch", CLIMB_H)) * (k * k * (3.0 - 2.0 * k) * 0.6 + k * 0.4)
			b["pos"] = at
			if t > 0.9:
				ship.pad_blast(-1 - e, false)
			if t > 1.6 and not b.get("lowered", false):
				b["lowered"] = true
				_lower(e)  # (its lift back down: an open shaft behind it)
			if k >= 1.0:
				if b.get("me", false):
					_hand_off(b)
				else:
					b["gpos"] = fleet.to_world(b["pos"])
					b["gvel"] = Vector3.ZERO
					if b.get("esc", false):
						_escort_away(b)
					else:
						_go(b, "glide")
		"glide":
			# Off the side and down toward the water, then round the lead's waiting point, low and at a steady pace, until
			# you're off the ship and the story starts (clear water, no BETA within kilometres: MISSION_RULES 2.3).
			var gp: Vector3 = b["gpos"]
			var c: Vector3 = s.lead.pos
			var to := Vector3(c.x - gp.x, 0.0, c.z - gp.z)
			var d := to.length()
			var r := ORBIT_R + 30.0 * float(int(b["slot"]) % 4)
			var want := fleet.xf.basis * _launch_dir()
			if d > 1.0 and (t > 4.0 or d < r * 1.2):
				var tang := Vector3(-to.z, 0.0, to.x) / d
				want = (tang + to / d * clampf((d - r) / r, -1.0, 1.0) * 1.2).normalized()
			var gv: Vector3 = b["gvel"]
			var hv := Vector3(gv.x, 0, gv.z).move_toward(want * GLIDE_V, 14.0 * dt)
			var floor_y := Terrain.ground_surface(gp)
			var want_y := floor_y + 22.0
			if Game.lasers != null:
				want_y = minf(want_y, float(Game.lasers.feet_ceiling(gp.x, gp.z, LaserNet.body_top(1.0), floor_y)[0]) - 3.0)
			var vy := clampf((maxf(want_y, floor_y + 8.0) - gp.y) * 0.5, -8.0, 4.0)
			gv = Vector3(hv.x, vy, hv.z)
			gp += gv * dt
			b["gpos"] = gp
			b["gvel"] = gv
			if handed and t > 0.3:
				_release(b)


## The other machines on the ship (standing on their lifts, turning, spooling): yours kept a body's width off each.
func _body_push() -> void:
	var inv := fleet.xf.affine_inverse()
	var lp := inv * p.pos
	for b: Dictionary in bodies:
		if b.get("me", false) or b.get("free", false) or not String(b["phase"]) in ["wait", "ride", "hold", "face", "ready", "spool"]:
			continue
		var at: Vector3 = b["pos"]
		var d := Vector2(lp.x - at.x, lp.z - at.z)
		var r := BODY_R * 2.0
		if d.length() < r and absf(lp.y - at.y) < TSF_H:
			d = (d.normalized() if d.length() > 0.01 else Vector2(1, 0)) * r
			_set_local(Vector3(at.x + d.x, lp.y, at.z + d.y), false)
			return


## A lift back down to the hangar, unless a human stands under its platform (then once they're clear).
func _lower(e: int) -> void:
	if _someone_under(e):
		_pending_down[e] = true
		return
	ship.move_elevator(e, false, RISE, 0.6)


## A human's machine in lift e's column below its platform (the platform would come down on it).
func _someone_under(e: int) -> bool:
	var top := ship.elevator_top(e)
	for q in _human_positions():
		var lp: Vector3 = fleet.xf.affine_inverse() * q
		if absf(lp.x - top.x) < CarrierShip.ELEV_HALF + BODY_R and absf(lp.z - top.z) < CarrierShip.ELEV_HALF + BODY_R \
				and lp.y < top.y - 2.0 and lp.y > CarrierShip.HANGAR_Y - 3.0:
			return true
	return false


func _human_positions() -> Array:
	var out: Array = []
	if agency and p.alive:
		out.append(p.pos)
	for h: Dictionary in _humans:
		if h["who"] != null and is_instance_valid(h["who"]):
			out.append((h["who"] as Node).get("pos"))
	return out


## A human's machine standing on lift e's platform (wherever it is).
func _on_lift(pos: Vector3, e: int) -> bool:
	var lp := fleet.xf.affine_inverse() * pos
	var top := ship.elevator_top(e)
	return absf(lp.x - top.x) < CarrierShip.ELEV_HALF - 1.0 and absf(lp.z - top.z) < CarrierShip.ELEV_HALF - 1.0 and absf(lp.y - top.y) < 1.5


## A human's lift (yours, or another player's by their position): up on cue whatever; up top with nobody on it, down
## after LIFT_IDLE; down in the hangar, stood on for CALL_T, up again.
func _human_lift(h: Dictionary, dt: float) -> void:
	var e: int = h["e"]
	var who = h["who"]
	var pos: Vector3 = p.pos if who == null else (who.get("pos") if is_instance_valid(who) else Vector3.INF)
	var on := pos != Vector3.INF and _on_lift(pos, e)
	h["t"] = float(h["t"]) + dt
	match String(h["state"]):
		"wait":
			if clock >= hangar_t + float(h["go"]):
				ship.move_elevator(e, true, RISE, WARN)
				h["state"] = "up_go"
				if _log:
					LogBatch.out("CARRIER START t %6.2f  lift %d up (%s, %s)" % [clock, e + 1, "mine" if who == null else "slot %d" % int(who.slot), "on it" if on else "empty"])
		"up_go":
			if ship.elevator_k(e) >= 0.999 and not ship.elevator_moving(e):
				h["state"] = "up"
				h["t"] = 0.0
		"up":
			if on:
				h["t"] = 0.0
			elif float(h["t"]) >= LIFT_IDLE and not _pending_down.has(e):
				_lower(e)
				h["state"] = "down_go"
		"down_go":
			if ship.elevator_k(e) <= 0.001 and not ship.elevator_moving(e):
				h["state"] = "down"
				h["t"] = 0.0
		"down":
			if not on:
				h["t"] = 0.0
			elif float(h["t"]) >= CALL_T and not handed:
				ship.move_elevator(e, true, RISE, WARN)
				h["state"] = "up_go"
				if _log:
					LogBatch.out("CARRIER START t %6.2f  lift %d called up" % [clock, e + 1])


## THE HANGAR'S WALLS (the free start: the floor and the platforms are CarrierDeck's): under the deck the machine is kept
## inside the walls and under the ceiling, off the gantries and the rams; in a shaft (under the deck's level) inside its
## square; under a platform that's up, under it.
func _hangar_clamp() -> void:
	var inv := fleet.xf.affine_inverse()
	var lp := inv * p.pos
	var prev := _prev_lp
	_prev_lp = lp
	var hg: Array = ship.layout.get("hangar", [0.0, 0.0, 0.0])
	var hx := float(hg[0])
	var z0 := float(hg[1])
	var z1 := float(hg[2])
	var under := lp.y < CarrierShip.DECK_Y - 2.5
	var inside := absf(lp.x) < hx + 2.0 and lp.z > z0 - 2.0 and lp.z < z1 + 2.0
	if not under or not inside:
		return
	var through := prev != Vector3.INF and prev.y < CarrierShip.DECK_Y - 2.5 \
		and not (absf(prev.x) < hx + 2.0 and prev.z > z0 - 2.0 and prev.z < z1 + 2.0)
	if through:
		# (in from outside below the deck: through the hull. Back out where it came from)
		_set_local(Vector3(prev.x, lp.y, prev.z), true)
		return
	var c := lp
	var head := lp.y + TSF_H
	var ceil_y := CarrierShip.DECK_Y - 2.05
	var e := _shaft(lp)
	var pe := _shaft(prev) if prev != Vector3.INF else -1
	if e >= 0:
		var top := ship.elevator_top(e)
		if top.y > lp.y + 1.0:
			# Under its platform (risen over you): the ram, the platform's underside.
			var r := Vector2(lp.x - top.x, lp.z - top.z)
			if r.length() < 2.2 + BODY_R:
				r = (r.normalized() if r.length() > 0.01 else Vector2(1, 0)) * (2.2 + BODY_R)
				c.x = top.x + r.x
				c.z = top.z + r.y
			var under_y := top.y - 3.0
			if head > under_y:
				c.y = minf(c.y, under_y - TSF_H)
				if c.y < CarrierShip.HANGAR_Y - 0.5:
					c.y = CarrierShip.HANGAR_Y  # (no room under it: pushed out of the shaft, below)
					c = _out_of_square(c, top)
		elif head > ceil_y:
			# Up the open shaft: inside its walls.
			var m2 := CarrierShip.ELEV_HALF - BODY_R
			c.x = clampf(c.x, top.x - m2, top.x + m2)
			c.z = clampf(c.z, top.z - m2, top.z + m2)
	else:
		if head > ceil_y:
			if pe >= 0 and prev.y + TSF_H > ceil_y:
				# (sideways out of a shaft with your head up in it: kept in the shaft)
				var tp := ship.elevator_top(pe)
				var m2 := CarrierShip.ELEV_HALF - BODY_R
				c.x = clampf(c.x, tp.x - m2, tp.x + m2)
				c.z = clampf(c.z, tp.z - m2, tp.z + m2)
			else:
				c.y = ceil_y - TSF_H
	c.x = clampf(c.x, -hx + BODY_R, hx - BODY_R)  # (the walls: in a shaft's square too, its outboard side's 2 m off them)
	c.z = clampf(c.z, z0 + BODY_R, z1 - BODY_R)
	# The boarding gantries in front of each lift: stepped round (from the floor, a shaft's or the aisle's side alike).
	var g: Array = ship.layout.get("gantry", [])
	if not g.is_empty() and c.y < CarrierShip.HANGAR_Y + float(g[3]):
		for li in ship.lifts.size():
			var lc: Vector2 = ship.lifts[li]
			var gz := lc.y + float(g[0])
			var hwx := float(g[1]) + BODY_R
			var hwz := float(g[2]) * 0.5 + BODY_R
			var dx := c.x - lc.x
			var dz := c.z - gz
			if absf(dx) < hwx and absf(dz) < hwz:
				if hwx - absf(dx) < hwz - absf(dz):
					c.x = lc.x + signf(dx if dx != 0.0 else 1.0) * hwx
				else:
					c.z = gz + signf(dz if dz != 0.0 else -1.0) * hwz
	if not c.is_equal_approx(lp):
		_set_local(c, c.y < lp.y - 0.01)


func _set_local(c: Vector3, capped: bool) -> void:
	var w := fleet.xf * c
	var lp := fleet.xf.affine_inverse() * p.pos
	var moved := Vector2(c.x - lp.x, c.z - lp.z)
	p.pos = w
	if moved.length() > 0.001:
		var n := fleet.xf.basis * Vector3(moved.x, 0.0, moved.y).normalized()
		var vn := p.vel.dot(n)
		if vn < 0.0:
			p.vel -= n * vn  # (the push's way: no speed into the wall)
	if capped and p.vel.y > 0.0:
		p.vel.y = 0.0
	_prev_lp = c


## Which lift's square (ship frame) a point is in, -1 none.
func _shaft(lp: Vector3) -> int:
	for e in ship.lifts.size():
		var c: Vector2 = ship.lifts[e]
		if absf(lp.x - c.x) < CarrierShip.ELEV_HALF and absf(lp.z - c.y) < CarrierShip.ELEV_HALF:
			return e
	return -1


## Out of a lift's square by its nearest side (BODY_R clear).
func _out_of_square(c: Vector3, top: Vector3) -> Vector3:
	var dx := c.x - top.x
	var dz := c.z - top.z
	var h := CarrierShip.ELEV_HALF + BODY_R
	if h - absf(dx) < h - absf(dz):
		c.x = top.x + signf(dx if dx != 0.0 else 1.0) * h
	else:
		c.z = top.z + signf(dz if dz != 0.0 else 1.0) * h
	return c
