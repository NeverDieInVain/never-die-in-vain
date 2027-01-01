class_name LastResort
extends Node
## When it's over: the self-destruct (K twice, a short countdown, then the TSF goes up and takes
## every BETA near it along), ejecting the cockpit block (J: allowed once the self-destruct is
## running or the machine is crippled) on a ballistic arc away from the mech, and the pilot on foot
## afterwards: a person walking very slowly through a BETA swarm that instinctively wants to eat
## them. Also the delayed laser death (a second to scream, then the machine explodes).
## Driven from main.gd; the AI wingmen use blast() and the pod/figure meshes too.

const SD_CONFIRM := 2.5  # seconds the first K press waits for the second
const SD_COUNT := 8.0  # countdown once confirmed (8 s, the Developer 2026-10-10: the arming lines, up to 8.3 s, now play out)
const SD_ABORT_MIN := 0.75  # G aborts the countdown (the disembark key) only while more than this is left: never racing the blast
const SD_RADIUS := 75.0  # every BETA inside this dies; mechs nearby get hurt
const WRECK_BLAST_TOP := 0.6  # of a machine's torso (PilotMech.PART_MAX): the most a wreck going up that isn't a self-destruct ("JUMP UNIT LOST") does point-blank
const DOOM_TIME := 5.0  # both jump units gone: seconds until the machine is finished
const LASER_DOOM := 1.0  # beam hits -> scream -> the machine explodes
const EAT_TIME := 0.9  # caught on foot: scream, then nothing
const POD_WAIT := 1.6  # the simulator: seconds sat in the landed pod before climbing out
const POD_HULL := 150.0  # the landed pod's armour: claws and teeth take it down (x POD_DMG_K per hit)
const POD_DMG_K := 0.5  # a Warrior-class bite takes 3, a Grappler-class haymaker 30
const POD_GNAW := 4.0  # hull per second per Tank-class clinging to it
## THE DOWNED BREACH (the Developer 2026-10-15: not every Tank-class on the machine chews the hull, and
## the chest's armour counts). Two stages, worked by the crew at the cockpit only:
##   1. the CHEST ARMOUR: the torso's hit points chewed down to TORSO_FLOOR of full (a machine in good
##      order: a long job; one already shot up: little left to go);
##   2. the HATCH: then BREACH_TIME to pry it open, at one Tank-class's rate.
## The crew: CHEST_SLOTS of room at the cockpit (the Developer 2026-10-15: 2 Tank-class and 3 Soldier-class
## at once was too many): a Tank-class takes TANK_COST of it, a Soldier-class SOLDIER_COST: two Tank-class,
## or one and a Soldier-class, or three Soldier-class. Tank-class first (those clinging to the torso, then
## any crawling over it within CREW_R), then Soldier-class within CREW_R, the Soldier-class far slower (they're small): *_CHEW armour a second
## each, *_PRY of the hatch's seconds a second each. Every other one on the machine eats the part it
## holds (an arm, a leg, a jump unit, the head, the mounts: main.gd bite_parts). Nobody at the cockpit:
## nothing gets through. (Was: a 30 s countdown from the moment it went down, faster per clinger.)
const BREACH_TIME := 14.0  # s: the hatch, at one Tank-class's rate (the chest armour first)
const TORSO_FLOOR := 0.25  # of the torso's full hit points: the armour's gone, the hatch is next
const TORSO_MAX := 150.0  # (PilotMech.PART_MAX["torso"], the standard's: not read from there, PilotMech's scripts load this one. A player's
## machine with its own armour (TSF STATS) passes its own torso's full HP as `mx` below: PilotMech.part_max("torso"))
const CHEST_SLOTS := 6
const TANK_COST := 3
const SOLDIER_COST := 2
const TANK_SLOTS := CHEST_SLOTS / TANK_COST  # (the most Tank-class at the chest: the clingers' moves use it)
const CREW_R := 10.0  # m round the machine: on it, at the hatch
const TANK_CHEW := 3.0  # torso hp a second each (full armour, two at it: ~19 s)
const SOLDIER_CHEW := 0.12  # (three at it: ~5 minutes)
const TANK_PRY := 1.0
const SOLDIER_PRY := 0.04  # (three at it: ~2 minutes)


## The hit points the chest armour ends at (the hatch stage from there). mx: the torso's full HP.
static func torso_floor(mx := TORSO_MAX) -> float:
	return mx * TORSO_FLOOR


## The hatch's integrity, 0..1: whole while any chest armour's left, then the hatch's seconds left of its
## full BREACH_TIME. The eject's charges blow it: the more it's been pried and bent, the likelier it jams
## (the Developer 2026-10-15): eject_works.
static func hatch_integrity(torso: float, breach_s: float, mx := TORSO_MAX) -> float:
	if torso > torso_floor(mx) + 0.5 or breach_s < 0.0:
		return 1.0
	return clampf(breach_s / BREACH_TIME, 0.0, 1.0)


## One go at the eject with the hatch at integrity h: near certain at 90%, near hopeless at 10%.
static func eject_works(h: float) -> bool:
	return randf() < smoothstep(0.0, 1.0, h)


## The chest armour left, 0..1 (1: untouched, 0: through to the hatch).
static func armour_left(torso: float, mx := TORSO_MAX) -> float:
	var fl := torso_floor(mx)
	return clampf((torso - fl) / (mx - fl), 0.0, 1.0)


## The crew at the cockpit: (Tank-class, Soldier-class), each capped at its slots. spots: the parts the
## clingers hold (Swarm.CLING_PARTS names); at: the machine (absolute).
static func breach_crew(spots: Array, at: Vector3) -> Vector2i:
	var tanks := mini(spots.count("torso"), TANK_SLOTS)
	var soldiers := 0
	if Game.swarm != null:
		var near: Array = Game.swarm.near(at, CREW_R)
		for c in near:  # (Tank-class first: the bigger jaws get the room)
			if tanks < TANK_SLOTS and String(Swarm.bkind(c)) == "tank" and not Swarm.blatched(c) and not Swarm.bair(c):
				tanks += 1
		for c in near:
			if String(Swarm.bkind(c)) == "warrior" and not Swarm.bair(c) 					and tanks * TANK_COST + (soldiers + 1) * SOLDIER_COST <= CHEST_SLOTS:
				soldiers += 1
	return Vector2i(tanks, soldiers)


## One tick of the crew's work on parts (the machine's parts dictionary, torso written): the armour
## first, then the hatch. Returns the hatch's seconds left.
static func breach_work(parts: Dictionary, hatch: float, at_it: Vector2i, dt: float, mx := TORSO_MAX) -> float:
	var hp := float(parts["torso"])
	var fl := torso_floor(mx)
	if hp > fl:
		parts["torso"] = maxf(fl, hp - (at_it.x * TANK_CHEW + at_it.y * SOLDIER_CHEW) * dt)
		return hatch
	return hatch - (at_it.x * TANK_PRY + at_it.y * SOLDIER_PRY) * dt


## A blow landing on the machine lying there (a Grappler's swipe ...): into the chest armour while
## there's any, else it wrenches the hatch. Returns the hatch's seconds left.
static func downed_blow(parts: Dictionary, hatch: float, blow: float, mx := TORSO_MAX) -> float:
	var hp := float(parts["torso"])
	var fl := torso_floor(mx)
	if hp > fl:
		parts["torso"] = maxf(fl, hp - minf(blow, 60.0) * 0.5)
		return hatch
	return hatch - minf(blow, 60.0) * 0.08

var m  # main.gd
var p: PilotMech
var confirm_t := 0.0  # > 0: K pressed once, waiting for the second press
var sd_t := -1.0  # > 0: self-destruct counting down
var doom_t := -1.0  # > 0: both jump units lost, going down
var mech_gone := false  # the abandoned machine has gone up (or is a dead wreck)
var _hulk_v := Vector3.INF  # the abandoned machine falling (ejected in the air): its velocity; INF on the ground
var heart := 80.0  # on foot: the pilot's heart rate
var nearest_beta := INF
var _weev_owned := false
var banner := ""  # a part just blown off: shown on the HUD
var banner_t := 0.0
var pod: Node3D
var _land_t := -1.0
var _foot_t := 0.0
var _trail_t := 0.0
var _death_t := -1.0  # lasered / being eaten: seconds until the end
var _feed_c: Dictionary = {}  # caught on foot by a Soldier- or Tank-class: the one eating you (BetaFeed; the view from outside)
static var _blast_prof := "--blastprof" in OS.get_cmdline_user_args()  # (tests: what a self-destruct's blast costs, BLASTPROF lines)
var _death_cause := ""
var _lk := false  # (lasered: LaserKill has the machine's end, the hole and its flames or breakup, on every machine)
var _cam_drop := 0.0
var _thrown_rider: Node3D
var _throw_dir := Vector3.ZERO
var _beta_t := 0.0
var _grind: AudioStreamPlayer
var _hull_players: Array[AudioStreamPlayer] = []
var _hull_next := 0
var _no_hull := OS.get_cmdline_user_args().has("--nohull")  # tests: A/B the hull sounds
var _twist_t := 2.0  # downed: seconds to the next armour plate being wrenched back
var breach := -1.0  # downed: hull left before the cockpit is breached (seconds at the base rate)
const EJECT_RETRY := 1.2  # s after a jammed eject before J can try again
var _eject_fail_t := 0.0
## Downed and not yet breached: the timer is live. A flag rather than `breach > 0`, so a blow that
## takes the hull to zero from outside update() (main.gd's hits, anyone's write) still breaches.
var _breaching := false
var _breach_said := false
var _getoff_t := 0.0
var _last_latched := 0
var breach_hold := false  # a story rescue is on its way: the hull holds (the BETA keep at it)
var pod_safe := false  # a story rescue rings the ejected pod: nothing gets to the pilot
## A story that owns the pilot's fate (FIREFLIES: Story.protect): no eject, no self-destruct, and a
## laser hit is a hard knock rather than the end, while it's set (the story clears it for its end).
var story_lock := false
var sd_allowed := false  # a story lets the self-destruct through its lock (FIREFLIES' last stand: Story._guard)
var no_eject := false  # a story with no way out of the machine at all (FIREFLIES: "no_eject")
var pod_hull := POD_HULL  # the landed pod: what's left between the pilot and the BETA
var pod_clingers := 0  # Tank-class clinging to the landed pod, gnawing at it
var _pod_trampled := -100.0  # (mission s) the last Destroyer-class blow on the pod
var sidearm  # the pilot's handgun on foot (scripts/sidearm.gd, list item 33)
var pod_pistol  # ...and in the pod, with BETA at it (scripts/pod_pistol.gd)


func setup(main_node) -> void:
	m = main_node
	p = m.player
	_weev_owned = preload("res://scripts/commissary_gear.gd").owns_weev()
	_grind = AudioStreamPlayer.new()  # the hull being gnawed while we lie there (silent until downed)
	if ResourceLoader.exists("res://audio/sfx/metal_grind_loop.ogg"):
		var st: AudioStream = load("res://audio/sfx/metal_grind_loop.ogg")
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		_grind.stream = st
	_grind.bus = "ExplNear"  # right in your ears, never trimmed or ducked under the radio
	_grind.volume_db = -60.0
	add_child(_grind)
	for i in 4:
		var hp := AudioStreamPlayer.new()
		hp.bus = "ExplNear"
		add_child(hp)
		_hull_players.append(hp)
	Game.last_resort = self
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ejcam="):
			_ejcam = a.substr(8)
		elif a.begins_with("--ejwho="):
			_ejwho = int(a.substr(8))
	p.part_destroyed.connect(_on_part_destroyed)
	p.pod_landed.connect(_on_pod_landed)
	p.knocked_down.connect(_on_knocked_down)
	sidearm = XinbaMake.sidearm()
	sidearm.name = "Sidearm"
	add_child(sidearm)
	sidearm.setup(m, p)
	pod_pistol = preload("res://scripts/pod_pistol.gd").new()
	pod_pistol.name = "PodPistol"
	add_child(pod_pistol)
	pod_pistol.setup(m, p, self)


func can_eject() -> bool:
	if story_lock or no_eject:
		return false
	return p.alive and p.phase == "mech" and _death_t < 0.0 and (sd_t > 0.0 or doom_t > 0.0 or p.crippled())


func sd_running() -> bool:
	return sd_t > 0.0


## G while the countdown runs (the Developer, 2026-10-11: a teammate cleared the clingers off the
## machine before it went up): the latched button pulled back out, the cover snapped shut. Only the
## player's own countdown, never a story's (story_lock / sd_allowed: FIREFLIES' last stand is his
## end, not a choice he can take back), and never in its last SD_ABORT_MIN s.
func can_abort_sd() -> bool:
	return sd_t > SD_ABORT_MIN and p.alive and p.phase == "mech" and _death_t < 0.0 and crush_kind == "" 		and not story_lock and not sd_allowed


## Why G can't abort right now ("" = it can), for the HUD's toast; only asked while sd_t runs.
func abort_refusal() -> String:
	if story_lock or sd_allowed:
		return "NO ABORT - SELF-DESTRUCT LOCKED"
	if sd_t <= SD_ABORT_MIN:
		return "TOO LATE TO ABORT"
	return "CANNOT ABORT"


## G: stand the self-destruct down.
func abort_sd() -> bool:
	if not can_abort_sd():
		if sd_t > 0.0:
			m.hud.toast(abort_refusal(), 1.5)
		return false
	var left := sd_t
	sd_t = -1.0
	p.sd_hold = false
	m.audio.sd_alarm = false
	m.audio.tone("off")  # (the klaxon dies; the system's stand-down tone under the switch clicks)
	banner = "SELF-DESTRUCT ABORTED"
	banner_t = 3.5
	m.cockpit.jolt(0.25)
	if m.cockpit.dress != null:
		m.cockpit.dress.abort_sd()  # (the hand pulls the button back out, then snaps the cover shut: its clicks)
	m.radio.purge()
	m.radio.event("me_sdabort", true, true)
	if m.training == null:
		# Zero-1 ("Idiot! Don't scare me like that!") when it's Kagari flying lead; else CP (the
		# sequence gone off its board), whoever the wing is (generated pilots, humans).
		var zero1: bool = m.radio.speaker_ok("01") and not PilotGen.covers("01") \
			and Game.wing.any(func(w): return w is Wingman and w.callsign == "01" and w.alive)
		m.radio.event("react_sdabort_four" if zero1 else "sd_four_abort", true)
	Net.send_fx("sdab", p.pos, Vector3(p.slot, 0, 0))
	LogBatch.out("SELF-DESTRUCT ABORTED at %.1f s (%.1f s left)" % [m.mission_t, left])
	return true


# --- the player's keys ---

## K: first press asks for confirmation; the second starts the countdown.
func press_sd() -> void:
	if story_lock and not sd_allowed:
		return
	if not p.alive or p.phase != "mech" or sd_t > 0.0 or _death_t >= 0.0:
		return
	if confirm_t <= 0.0:
		confirm_t = SD_CONFIRM
		m.cockpit.jolt(0.1)  # (the cover's clack: CockpitDress, as the fingertip flips it up)
		return
	confirm_t = 0.0
	sd_t = SD_COUNT
	p.sd_hold = true  # (from this moment nothing but the blast ends it: PilotMech.sd_hold)
	m.audio.sd_alarm = true
	m.cockpit.jolt(0.4)
	m.radio.purge()
	m.radio.event("me_sd", true, true)
	if m.training == null:
		m.radio.event("sd_four", true)
	if m.shots_dir != "":
		LogBatch.out("SELF-DESTRUCT armed at %.1f s" % m.mission_t)


## J: blow the cockpit block out of the back of the machine; in the landed pod, open the
## hatch and get out.
##
## EJECTION v2 (the Developer 2026-10-22, docs/cockpit_access_eject_rescue.md 2b): the back door's charges, the ram, the
## motor, the drogue, the airbags (EjectPod's timeline, its beats felt here in the seat: _on_pod_beat), the pilot
## staying in the cockpit with the screens faulted and the corner POD CAM (PodFeed). The jam (eject_works, kept as
## the Developer set it 2026-10-15): the charges fire and the door's gone, but the block won't come out of its bent
## rails; J again after EJECT_RETRY, the hands yanking the handles again each time.
var door_blown := false
var force_jams := 0  # (tests: the debug scene's "eject" trigger: the next n pulls jam whatever the hatch)
var epod: EjectPod  # the player's own flying / landed pod (pod is the same node)
var feed: PodFeed
var _burn_kick := 0.0
const JAM_SAY_GAP := 5.0  # s: me_eject_jam at most this often (the first jammed pull, then not every press)
var _jam_said_at := -100.0
const NET_EJDOOR := "ejdoor"  # Net fx: a pilot's eject door blew without the block coming out (the jam): b.x = the slot


func press_eject() -> void:
	if GroundRide.press_j(m):
		return  # (on foot, a vehicle coming or being ridden: waved off / jumped off)
	if can_leave_pod():
		leave_pod()
		return
	if not can_eject():
		return
	if p.downed and _breaching:  # (the chest pried and chewed: the block's rails bent, it may jam)
		if _eject_fail_t > 0.0:
			_ej_soon += 1
			return
		var h := hatch_integrity(float(p.parts["torso"]), breach, p.part_max("torso"))
		var jams := force_jams > 0
		force_jams = maxi(force_jams - 1, 0)
		if jams or not eject_works(h):
			_eject_fail_t = EJECT_RETRY
			_ej_jams += 1
			m.hud.toast("EJECT FAILURE - BLOCK JAMMED  (INTEGRITY %d%%)" % roundi(h * 100.0), 2.2)
			var now := Time.get_ticks_msec() / 1000.0
			if now - _jam_said_at >= JAM_SAY_GAP:
				_jam_said_at = now
				m.radio.event("me_eject_jam", true, true)  # ("I can't eject! The block's jammed... move, MOVE!": not every pull)
			if m.cockpit.dress != null:
				m.cockpit.dress.pull_eject()  # (both hands yank the handles: again, every try)
				get_tree().create_timer(0.55).timeout.connect(func() -> void:
					if p.phase == "mech" and m.cockpit.dress != null:
						m.cockpit.dress.reset_eject())
			if not door_blown:
				_blow_door(true)  # (the charges fire all the same: the door's gone, the block stays)
			m.sfx.play("sd_slam", 2.0, 0.05, 0.0, 0.8)  # (the ram slamming into the bent rails, nothing moves)
			m.sfx.play("hatch_strain", 0.0, 0.05)
			m.sfx.play("latch", 4.0, 0.05, 0.0, 0.7)
			m.cockpit.jolt(0.6)
			m.cockpit.recoil(0.05, -0.08)
			FeedSplash.fault_flare = 1.0
			LogBatch.out("EJECT JAMMED: hatch integrity %.2f (the charges fired, the block stays in its rails)" % h)
			return
	# The flight: from the block's place in the chest (as the model's drawn), back along its own rails.
	var mdl: MechModel = m.player_model
	var inv: Transform3D = m.world_root.global_transform.affine_inverse()
	var bx: Transform3D = inv * mdl.block_xform()
	var back := Vector3(bx.basis.z.x, 0.0, bx.basis.z.z)
	if back.length() < 0.3:
		back = -p.flat_forward()
	var burn := 1.0 if float(p.parts.get("back", 1.0)) > 0.0 else 0.6  # (the back armour breached: the motor's hurt, it lands short)
	var feet: Vector3 = mdl.position
	var pl := EjectPod.plan(bx.origin, bx.basis, feet, back, burn)
	# Whatever was clinging to the hull stays with the machine.
	if Net.is_host():
		m.swarm.shake_off(p.slot, 99)
	else:
		Net.request_shake(99)
	m._on_latched(0)
	var keep_b := mdl.basis
	var v0 := p.vel
	p.eject(pl)
	p.mech_pos = feet  # (the machine stays exactly as it's drawn: main puts the model there every frame)
	_hulk_v = v0 if EjectPod.hulk_airborne(feet) else Vector3.INF  # (ejected in the air: it falls, EjectPod.hulk_step)
	p.mech_basis = keep_b
	_ej_apex = 0.0
	_land_t = -1.0
	pod_hull = POD_HULL
	_pod_open = -1.0
	pod_clingers = 0
	_foot_t = 0.0
	m.radio.purge()
	m.radio.event("me_eject", true, true)
	if m.training == null:
		m.radio.event("eject_four", true)
	m.sfx.play("sw_heavy", 6.0, 0.05, 0.0, 0.7)  # (the handles' clunk; the bolts drive home)
	m.sfx.play("latch", 4.0, 0.05, 0.0, 0.8)
	m.audio.tone("deny")
	m.cockpit.jolt(0.35)
	if pod:
		pod.queue_free()
	epod = EjectPod.make(bx.basis)
	epod.inside = true
	pod = epod
	m.world_root.add_child(epod)
	epod.position = bx.origin
	epod.reset_physics_interpolation()
	epod.beat.connect(_on_pod_beat)
	mdl.show_block(false)
	if sd_t <= 0.0 and doom_t <= 0.0:
		# A crippled machine left behind: dead, dark and still.
		mech_gone = true
		mdl.wreck(false)
	# In the seat still: the hands on the yellow-black handles, yanked; the screens drop to their faults, the cabin
	# to its red lamp; the eyes on the pod's camera in the corner.
	m.cockpit.dress.pull_eject()
	FeedSplash.fault_step = 0
	FeedSplash.fault_flare = 0.6
	m.cockpit.set_screens("fault")
	m.cockpit.set_emergency(true)
	m._sync_views()
	if feed:
		feed.queue_free()
	feed = PodFeed.new(m, epod)
	add_child(feed)
	feed.red = 1.0
	LogBatch.out("EJECT at %.1f s from %s: rear exit, burn %.1f, aiming %.0f m back, apex %.1f m (rails %s, back %s, hull back %s)" % [m.mission_t, p.mech_pos.round(), burn, EjectPod.RANGE,
		EjectPod.APEX, bx.basis.z.snapped(Vector3.ONE * 0.01), back.snapped(Vector3.ONE * 0.01), (-p.flat_forward()).snapped(Vector3.ONE * 0.01)])


## The door's charge frame: the door thrown off the back (the model's, every machine's picture: Net fx), and in the
## seat a hard BANG through the hull. jam: the block won't follow (the toast says so).
func _blow_door(jam := false) -> void:
	door_blown = true
	m.player_model.blow_back_panel(m.world_root)
	Net.send_fx(NET_EJDOOR, p.mech_pos, Vector3(p.slot, 1.0 if jam else 0.0, 0))
	m.sfx.play("shell_blast", 6.0, 0.05, 0.0, 1.15)
	m.sfx.play("expl_part", 2.0, 0.05)
	m.sfx.play("hull_tear", 0.0, 0.05, 0.0, 1.25)
	m.audio.thump(1.0)
	m.cockpit.jolt(1.1)
	m.cockpit.recoil(-0.07, 0.1, 1.0)
	m.cockpit.flash = 0.6
	if feed:
		feed.deafen(0.9 if not jam else 0.6)
		feed.cut(0.25)
	elif jam:
		pass
	FeedSplash.fault_flare = 1.0


## The pod's timeline felt in the seat (EjectPod.beat): the kicks through the camera and the body, the sounds,
## the screens' faults, the corner camera cutting out on the knocks. Every kick goes through the cockpit's own
## shake / recoil (Game.settings.shake scales them: the player's COCKPIT MOTION choice).
func _on_pod_beat(name: String) -> void:
	if not p.alive:
		return
	match name:
		"door":
			FeedSplash.fault_step = 1
			if not door_blown:
				_blow_door()
		"ram":
			FeedSplash.fault_step = 2
			m.sfx.play("sd_slam", 6.0, 0.05, 0.0, 0.85)  # (the ram: a huge thump through the seat)
			m.sfx.play("metal_twist", 2.0, 0.05, 0.0, 1.3)  # (the rails screeching)
			m.audio.thump(1.0)
			m.cockpit.jolt(1.0)
			m.cockpit.recoil(0.12, -0.16)  # (thrown forward into the straps as the block's shoved back)
			FeedSplash.fault_flare = 0.8
			if feed:
				feed.cut(0.2)
		"motor":
			FeedSplash.fault_step = 3
			m.sfx.play("ally_rocket", 8.0, 0.05, 0.0, 0.75)
			m.sfx.play("jet_burst", 4.0, 0.05, 0.0, 0.6)
			m.sfx.play("jet_hard", 0.0, 0.05, 0.0, 0.7)
			m.audio.thump(0.8)
			m.cockpit.jolt(0.8)
			m.cockpit.recoil(-0.1, 0.12)  # (crushed down and back into the seat)
			_burn_kick = EjectPod.BURN
		"burnout":
			FeedSplash.fault_step = 4
			m.sfx.play("whoosh", 0.0, 0.05, 0.0, 0.6)
		"drogue":
			FeedSplash.fault_step = 5
			m.sfx.play("rs_chute", 6.0, 0.05)
			m.sfx.play("whoosh", 2.0, 0.05, 0.0, 0.8)
			m.cockpit.jolt(0.75)
			m.cockpit.recoil(0.1, -0.12)  # (the snap: a sharp jerk)
			FeedSplash.fault_flare = 0.5
		"bags":
			FeedSplash.fault_step = 6
			m.sfx.play("tank_hiss", 6.0, 0.05, 0.0, 0.6)
			m.sfx.play("hop_kick", 2.0, 0.05, 0.0, 0.7)
			m.cockpit.jolt(0.3)


# --- every tick ---

func update(dt: float) -> void:
	if _ejcam != "":
		_capture_cam()
	confirm_t = maxf(confirm_t - dt, 0.0)
	banner_t = maxf(banner_t - dt, 0.0)
	p.sd_hold = sd_t > 0.0 and p.phase == "mech" and _death_t < 0.0
	if crush_kind != "" or soldier_in:
		breach = -1.0  # (caving in / it's in: no hatch timer, no breach box, whatever blows still land)
	_eject_fail_t = maxf(_eject_fail_t - dt, 0.0)
	if _hulk_v != Vector3.INF and p.phase != "mech":
		_hulk_fall(dt)
	if sd_t > 0.0:
		sd_t -= dt
		if sd_t <= 0.0:
			_detonate(true)
	if doom_t > 0.0:
		doom_t -= dt
		if doom_t <= 0.0:
			_detonate(false)
	if _death_t >= 0.0:
		_death_t -= dt
		if _death_t < 0.0:
			_finish_death()
	sidearm.tick(dt, _death_t < 0.0 and _feed_c.is_empty() and _thrown_rider == null)
	if not p.alive:
		return
	if _thrown_rider != null and (p.weev_recovery <= 0.0 or p.phase != "foot" or p.ride_unit >= 0 or p.car != null):
		_clear_throw()
	_foot_catch(dt)
	if p.downed and p.phase == "mech" and _breaching and _death_t < 0.0:
		# The crew at the cockpit (two Tank-class, three Soldier-class at most): the chest armour, then
		# the hatch (breach_work). The rest eat the parts they hold (main.gd).
		_crew_t -= dt
		if _crew_t <= 0.0:
			_crew_t = 0.5
			crew = breach_crew(m.cling_spots, p.pos)
		if not breach_hold and not p.sd_hold:
			breach = breach - dt * test_rate if test_rate > 0.0 else breach_work(p.parts, breach, crew, dt, p.part_max("torso"))
		if BLOG:
			_blog_t -= dt
			if _blog_t <= 0.0:
				_blog_t = 2.0
				LogBatch.out("BREACH %.1f s: crew %d tank %d soldier, chest armour %d%% (torso %.0f), hatch %.1f s, clinging %s" % [m.mission_t, crew.x, crew.y,
					roundi(armour_left(float(p.parts["torso"]), p.part_max("torso")) * 100.0), float(p.parts["torso"]), breach, str(m.cling_spots)])
		if p.sd_hold:
			breach = maxf(breach, 1.0)  # (armed: the hatch holds till the blast, whatever's at it)
		_getoff_t -= dt
		if p.latched > _last_latched and _getoff_t <= 0.0:
			_getoff_t = 7.0
			m.radio.event("me_getoff", true, true)
		_last_latched = p.latched
		if not _breach_said and breach < BREACH_TIME * 0.4:
			_breach_said = true
			m.radio.event("me_breach", true, true)
		_hull_audio(dt)
		if breach <= 0.0:
			_breached()
		else:
			_clear_up(dt)
	elif _grind and _grind.playing:
		_grind.volume_db -= dt * 40.0
		if _grind.volume_db < -50.0:
			_grind.stop()
	match p.phase:
		"pod":
			if epod:
				epod.position = p.pos  # (it draws itself: its attitude, plume, drogue, bags, bounce: EjectPod)
				epod.t = p.eject_t
				epod.landed = p.grounded
			_fp_ride(dt)
			if not p.grounded:
				pass
			elif _land_t >= 0.0:
				_land_t += dt
				if m.training != null and _land_t >= POD_WAIT and _death_t < 0.0:
					leave_pod()  # (the simulator: out and walking, then the step resets)
				elif _death_t < 0.0:
					_pod_siege(dt)
		"foot":
			_foot_t += dt
			if m.training != null and _foot_t > 6.0:
				p.kill("EJECTED")  # the simulator: machine lost, reset the step
				return
	if p.phase != "mech":
		_beta_t -= dt
		if _beta_t <= 0.0:
			_beta_t = 0.25
			var c: Dictionary = m.swarm.nearest_active(p.pos, 600.0)
			nearest_beta = Swarm.bpos(c).distance_to(p.pos) if not c.is_empty() else INF
		var fear := clampf(1.0 - nearest_beta / 250.0, 0.0, 1.0)
		var want := 95.0 + 85.0 * fear + (20.0 if p.boosting else 0.0) + (25.0 if sd_t > 0.0 else 0.0)
		heart = move_toward(heart, want, dt * 18.0)


func _on_part_destroyed(part: String) -> void:
	var pn: String = PilotMech.PART_NAMES.get(part, part.to_upper())
	banner = "%s BREACHED" % pn if part == "back" else ("%s SEVERED - TANK LOST" % pn if part.ends_with("_leg") else "%s DESTROYED" % pn)
	banner_t = 3.5
	# Sparks and a burst where it was.
	var off := {"head": Vector3(0, 16, 0), "torso": Vector3(0, 13, 0), "l_arm": Vector3(-4, 12, 0), "r_arm": Vector3(4, 12, 0),
		"l_leg": Vector3(-1.4, 4, 0), "r_leg": Vector3(1.4, 4, 0), "l_jump": Vector3(-2.2, 10, 2), "r_jump": Vector3(2.2, 10, 2), "back": Vector3(0, 12, 2.5),
		"l_pintle": Vector3(-2.4, 15, 2.5), "r_pintle": Vector3(2.4, 15, 2.5)}
	var at: Vector3 = p.origin() + p.basis() * (off.get(part, Vector3(0, 10, 0)) as Vector3)
	var real: Vector3 = m.player_model.part_world(part) if m.player_model != null else Vector3.INF
	if real.is_finite():
		at = real + Game.origin  # where the part really is on the drawn machine (posed, leaning, lying down)
	if m.shots_dir != "" or "--partfxlog" in OS.get_cmdline_user_args():
		var lp := p.basis().inverse() * (at - p.pos)  # (hull frame: x right, y up, z back)
		LogBatch.out("PARTFX %s blast at hull-local (%.1f, %.1f, %.1f) m (%s)" % [part, lp.x, lp.y, lp.z, "the model's part" if real.is_finite() else "fixed offset"])
	Game.bombing.explosion(at, 0.12, false)
	Net.send_fx("part", at, Vector3.ZERO)
	m.cockpit.jolt(0.9)  # (the blast itself is heard through Bombing.explosion -> ExplosionAudio)
	if m.shots_dir != "":
		LogBatch.out("PART DESTROYED %s at %.1f s" % [part, m.mission_t])
	if p.jump_lost and doom_t < 0.0:
		doom_t = DOOM_TIME
		m.radio.purge()
		m.radio.event("me_jumplost", true, true)
		if m.training == null:
			m.radio.event("jumplost_four", true)
	elif part in ["l_jump", "r_jump"]:
		m._me("me_limb", 8.0)
	elif part in ["l_arm", "r_arm", "l_leg", "r_leg"]:
		m._me("me_limb", 20.0)


func _on_knocked_down(why: String) -> void:
	breach = BREACH_TIME
	_breaching = true
	_breach_said = false
	_clear_t = 0.0
	_last_latched = p.latched
	_getoff_t = 6.0
	m.radio.purge()
	m.radio.event("me_down", true, true)
	if m.training == null:
		m.radio.event("down_four_a", true)
		m.radio.event("down_four_b", true)
		m.radio.event("cp_down_four", true)
	m.hud.white = 0.5
	m.sfx.play("trample", 4.0, 0.05)
	m.audio.thump(1.0)
	if m.shots_dir != "":
		LogBatch.out("KNOCKED DOWN (%s) at %.1f s" % [why, m.mission_t])


## THE RISE AFTER A RESCUE, the player's (two players' reports, 2026-12-25: swamped, shot clear at the last second, the armour green, and
## down for good all the same: eject or self-destruct). The wing has had it since 2026-11-04 (Wingman._clear_up); the same rule: nothing on
## it, no crew at the hatch and no live BETA within HURT_CLEAR_R for CLEAR_UP_T s, and it gets up. Not with no legs to stand on, not with
## the self-destruct running (stood down: then it does), nor where a story has the fall in hand (its rescue, its last stand, its end).
var _clear_t := 0.0


func _clear_up(dt: float) -> bool:
	if p.legless() or sd_t > 0.0 or p.sd_hold or breach_hold or story_lock or test_rate > 0.0 or p.invuln_downs or Wingman._clear_off \
			or (m.story != null and (m.story._downed_seen or m.story.ending != "")):
		_clear_t = 0.0
		return false
	if p.latched > 0 or crew != Vector2i.ZERO or not p.grounded or not m.swarm.nearest_active(p.pos, Wingman.HURT_CLEAR_R).is_empty() \
			or (TunnelSwarm.live != null and TunnelSwarm.live.near(p.pos, Wingman.HURT_CLEAR_R) > 0):
		_clear_t = 0.0
		return false
	_clear_t += dt
	if _clear_t < Wingman.CLEAR_UP_T:
		return false
	_clear_t = 0.0
	breach = -1.0
	_breaching = false
	p.up_again()
	LogBatch.out("CLEAR me at %.1f s: nothing on it, up again" % m.mission_t)
	return true


var test_rate := 0.0  # (a debug scene's "breach" trigger: the hatch goes at this many s a second, crew or not)
const BLOG_ARG := "--breachlog"
var BLOG := BLOG_ARG in OS.get_cmdline_user_args()  # (--breachlog: the crew and the stages every 2 s)
var _blog_t := 0.0
var crew := Vector2i.ZERO  # (Tank-class, Soldier-class) at the cockpit now (breach_crew, twice a second)
var _crew_t := 0.0
var _near_count := 0
var _near_t := 0.0


## BETA within 25 m (refreshed twice a second).
func nearest_count() -> float:
	_near_t -= get_physics_process_delta_time()
	if _near_t <= 0.0:
		_near_t = 0.5
		_near_count = m.swarm.near(p.pos, 25.0).size()
	return float(_near_count)


## Downed and swarmed: teeth and claws grinding at the hull, louder the more of them there are
## and the closer they are to getting in, with plates wrenched back now and then.
func _hull_audio(dt: float) -> void:
	var k := clampf(1.0 - breach / BREACH_TIME, 0.0, 1.0)  # how far through the hull they are
	var crowd := clampf(0.3 + 0.25 * crew.x + 0.08 * crew.y + 0.02 * minf(nearest_count(), 10.0), 0.0, 1.0)
	if _grind and _grind.stream and not _no_hull:
		if not _grind.playing:
			_grind.play()
			if m.shots_dir != "":
				LogBatch.out("HULL grind on at %.1f s (breach %.1f, latched %d)" % [m.mission_t, breach, p.latched])
		var want := -6.0 + 8.0 * k + 3.0 * crowd
		_grind.volume_db = move_toward(_grind.volume_db, want, dt * 30.0)
	_twist_t -= dt * (0.6 + 1.6 * k + crowd)
	if _twist_t <= 0.0:
		_twist_t = randf_range(2.0, 4.0)
		hull_sound("metal_twist", 0.0 + 4.0 * k)
		m.cockpit.jolt(0.15 + 0.25 * k)


## A hull sound right in the pilot's ears (own players on the open near bus, not the World mix).
func hull_sound(sound: String, db: float) -> void:
	if _no_hull:
		return
	var takes: Array = m.sfx._takes(sound)
	if takes.is_empty() or _hull_players.is_empty():
		return
	var hp := _hull_players[_hull_next]
	_hull_next = (_hull_next + 1) % _hull_players.size()
	hp.stream = takes[randi() % takes.size()]
	hp.pitch_scale = randf_range(0.92, 1.06)
	hp.volume_db = db + randf_range(-1.5, 1.0)
	hp.play()


## The open mic as they're dragged out: the first take (me_breached_drag, "MOMMM—") or one of the three without
## "mom" (__b / __c / __d, the Developer 2026-12-20, list item 51), at random; only takes this voice has, and
## a story's end lets out (Radio.story_blocks: its radio_keep / me_only). None: the old plea (me_breached).
const DRAG_LINES := ["me_breached_drag", "me_breached_drag__b", "me_breached_drag__c", "me_breached_drag__d"]


func _drag_line() -> String:
	var ok := DRAG_LINES.filter(func(id): return m.radio.line_length(id) > 0.0 and (id == DRAG_LINES[0] or not m.radio.story_blocks(id)))
	return String(ok[randi() % ok.size()]) if not ok.is_empty() else "me_breached"


## They're in.
func _breached() -> void:
	breach = 0.0
	_breaching = false
	_death_cause = "BREACHED"
	if _at_once():
		return
	if not story_lock and HatchCam.inst != null and HatchCam.inst.kind == "soldier" and CockpitDeath.inst != null:
		_soldier_in()
		return
	# The open mic as they're dragged out (me_breached_drag or a variant, _drag_line), cut off by the bite partway in; the
	# drag-out itself is BreachScene's, on this machine and (Net "breach") everyone else's.
	var line := _drag_line()
	_death_t = BreachScene.length_for(m.radio.line_length(line)) if line != "me_breached" else cut_time(line, 2.0, 9.0)
	m.radio.purge()
	m.radio.event(line, true, true)
	BreachScene.now_on_air()  # (on the frame the hatch goes)
	BreachScene.begin(p, _death_t)
	hull_sound("hull_tear", 6.0)  # the hatch ripped open
	m.sfx.play("gore", 0.0, 0.05)
	m.sfx.play("g_slam_hit", -2.0, 0.05)  # (the hatch wrenched off: steel tearing)
	if _grind:
		_grind.stop()
	m.cockpit.jolt(1.5)
	m.cockpit.flash = 0.5
	m.hud.white = 0.7
	LogBatch.out("COCKPIT BREACHED at %.1f s: dead in %.1f s%s" % [m.mission_t, _death_t, " (--invuln: survives)" if p.invuln else ""])


## DEATH SEQUENCES OFF (AESTHETICS): the end (_death_cause) comes now, nothing played out; on_died has the picture go to static. True:
## taken care of. (Not this very frame: a story's last stand lifts its no_death in _death_t's last 0.3 s, StoryEndings.)
const AT_ONCE_T := 0.2


func _at_once() -> bool:
	if Game.death_scenes:
		return false
	_death_t = AT_ONCE_T
	m.radio.purge()
	LogBatch.out("DEATH SEQUENCES OFF: %s at %.1f s" % [_death_cause, m.mission_t])
	return true


## The BETA that's been at the hatch all along (HatchCam's EXT CAM) is a Soldier-class: small
## enough to squeeze in after the pilot instead of dragging them out (a Tank-class can't fit, and
## does the drag-out). CockpitDeath shows it from the seat; everyone else's BreachScene hands it to
## SoldierInCam (the cockpit camera's datalink inset). Not under a story's lock (its scripted ends
## are the drag-out's).
var soldier_in := false


func _soldier_in() -> void:
	soldier_in = true
	var own := CockpitDeath.own_lines()  # (your own plea and scream, if you're a pilot with them: the scene runs to its cut)
	_death_t = float(own["dur"]) + 0.1 if not own.is_empty() else CockpitDeath.SOLDIER_T
	m.radio.purge()
	BreachScene.begin(p, _death_t, "soldier")  # (tells the others; nothing of its own for yours)
	if _grind:
		_grind.stop()
	CockpitDeath.inst.soldier_in(own)
	LogBatch.out("COCKPIT BREACHED by a Soldier-class at %.1f s: it's squeezing in, dead in %.1f s%s" % [m.mission_t, _death_t, " (--invuln: survives)" if p.invuln else ""])


## Down in the pod: it's armour, not a safe room. Clingers gnaw at it and every bite and claw
## that lands takes some of it (main.gd pod_hit); when it's gone, they're in. A committed story
## rescue (pod_safe) holds it whole.
func _pod_siege(dt: float) -> void:
	if pod_clingers > 0 or pod_hull < POD_HULL:
		pod_pistol.wake()  # (the sidearm in the seat: asleep otherwise)
	if pod_clingers > 0 and not pod_safe:
		pod_hull -= dt * POD_GNAW * pod_clingers
	if pod_clingers > 0 or nearest_count() > 0.0:
		_twist_t -= dt * (0.8 + 0.4 * pod_clingers)
		if _twist_t <= 0.0:
			_twist_t = randf_range(1.5, 3.5)
			hull_sound("metal_twist", -2.0 + 6.0 * (1.0 - pod_hull / POD_HULL))
			m.cockpit.jolt(0.2)
	if pod_hull <= 0.0:
		if _pod_open < 0.0:
			_pod_breached()
		else:
			_pod_open += dt
			if _pod_open >= POD_GETIN and pod_eaters() > 0:
				_pod_eaten()


## BETA at the landed pod that could get at the pilot: its gnawers, or any within POD_EAT_R m.
func pod_eaters() -> int:
	return BarkContext.eaters(p, POD_EAT_R)


func can_leave_pod() -> bool:
	return p.alive and p.phase == "pod" and p.grounded and _land_t >= 0.0 and _death_t < 0.0


## The simulator owns its eject/reset sequence, as do scripted rescues.
func can_deploy_scooter() -> bool:
	return _weev_owned and can_leave_pod() and p.carried_by == null and not p.pod_saved and not pod_safe and not story_lock and m.training == null


## The normal boarding action. Leave the walking exit and pod pickup intact.
func scooter_key() -> bool:
	if p.scooter != null:
		if not p.grounded:
			p.scooter.notice("LAND FIRST")
		elif absf(p.scooter.speed) > 2.0:
			p.scooter.notice("BRAKE FIRST")
		else:
			_end_scooter()
		return true
	if not can_deploy_scooter():
		return false
	leave_pod(true)
	return true


## The pilot is already outside, either from the hatch or a WEEV practice preset.
func mount_scooter(choice := 0) -> void:
	p.scooter = PilotMech.EvacScooter.new()
	p.scooter.mount(p, m.world_root, Pilots.flying_look(), choice)


func _end_scooter() -> void:
	_clear_throw()
	if p.scooter != null:
		p.scooter.release(p)
		p.scooter = null


func _clear_throw() -> void:
	p.weev_recovery = 0.0
	if _thrown_rider != null:
		_thrown_rider.queue_free()
		_thrown_rider = null


func _tank_impact(direction: Vector3) -> void:
	# Separate the two before releasing the controls. Carry some momentum
	# into the fall without inheriting the scooter's powered jump speed.
	var kick := p.vel.slide(Vector3.UP) * 0.32 + direction * 10.0
	kick.y = clampf(p.vel.y * 0.35 + 1.0, -5.0, 3.0) if not p.grounded else 3.0
	_throw_dir = direction
	_thrown_rider = p.scooter.model.rider
	_thrown_rider.reparent(m.world_root)
	_thrown_rider.set("anim", "squirm")
	_thrown_rider.set_process(true)
	p.scooter.release(p, true)
	p.scooter = null
	p.thrown_from_weev(kick)
	m.cockpit.jolt(1.0)
	m.sfx.play("ground_hit", 0.0, 0.05)


## THE POD CARRY (scripts/pod_carry.gd; the Developer 2026-11-09: "do so the AI can grab my pod and save me"): the seat's
## side of it. Down, the pilot still in it, nobody's got it, not already saved; never the simulator's or a story's own.
func pod_grabbable() -> bool:
	return Net.is_host() and can_leave_pod() and p.carried_by == null and not p.pod_saved and m.training == null and not story_lock \
		and epod != null and is_instance_valid(epod)


## On foot out of a lost machine: may a hand take them now (PodCarry, host)?
func foot_grabbable() -> bool:
	return p.alive and p.phase == "foot" and not p.dismounted and _death_t < 0.0 and not story_lock and p.ride_unit < 0 and p.car == null \
		and p.scooter == null and p.weev_recovery <= 0.0


## A hand has me (PodCarry._apply): sat on the palm, looking about; nothing on the ground reaches me.
func foot_taken() -> void:
	if Net.is_host():
		m.swarm.shake_off(p.slot, 99)
	if p.car != null:
		p.car_out(p.pos)
	_end_scooter()
	m._on_latched(0)
	p.vel = Vector3.ZERO
	p.boosting = false
	m.sfx.play("latch", -2.0, 0.05, 0.0, 0.8)
	m.cockpit.jolt(0.3)
	m.hud.toast("PICKED UP - HOLD ON", 2.5)
	LogBatch.out("FOOT IN A HAND at %.1f s" % m.mission_t)


## Out of the hand: set down safe (out of the fight), or dropped / put down short of home (thrown clear, winded: GroundRide's rule).
func foot_down(safe: bool) -> void:
	p.ride_off(p.pos, not safe)
	if safe:
		pod_safe = true
		m.hud.toast("SET DOWN - YOU'RE SAFE", 3.0)
	LogBatch.out("FOOT OUT OF THE HAND at %.1f s: %s" % [m.mission_t, "safe" if safe else "on their own again"])


## The hand closes on it: whatever was gnawing at it falls off, and it's off its airbags (not grounded: no siege, no
## hatch, HUD's ALT readout; PilotMech._pod_step leaves it to PodCarry).
func pod_taken() -> void:
	if Net.is_host():
		m.swarm.shake_off(p.slot, 99)  # (a guest's: the host's PodCarry.grab has done it)
	m._on_latched(0)
	pod_clingers = 0
	p.grounded = false
	p.vel = Vector3.ZERO
	m.sfx.play("latch", 4.0, 0.05, 0.0, 0.7)
	hull_sound("metal_twist", 2.0)
	m.cockpit.jolt(1.0)
	if feed:
		feed.cut(0.3)
	LogBatch.out("POD IN A HAND at %.1f s: armour %.0f, can leave %s" % [m.mission_t, pod_hull, can_leave_pod()])


## Dropped (the carrier down, pinned, dead): it falls from where it is, the airbags take it, and the pilot's back on their
## own in it (_on_pod_landed; the armour as it was).
func pod_dropped() -> void:
	_land_t = -1.0
	p.eject_plan = {}
	m.cockpit.jolt(1.2)
	m.sfx.play("hatch_strain", 0.0, 0.05)
	if feed:
		feed.cut(0.4)


## Set down at home: on its airbags, safe (ONE FATE: alive, ejected). Solo, a sortie ends on it (StorySortie._pod_home_tick);
## else the mission goes on to its own end from here.
func pod_set_down() -> void:
	p.pos.y = Terrain.ground(p.pos) + EjectPod.REST_H
	p.prev_pos = p.pos
	p.grounded = true
	pod_safe = true
	pod_clingers = 0
	if epod != null and is_instance_valid(epod):
		epod.set_clingers(0)
	m.sfx.play("trample", -2.0, 0.05)
	m.cockpit.jolt(0.8)
	if feed:
		feed.cut(0.3)
	LogBatch.out("POD SET DOWN at %.1f s: safe, pilot alive and ejected (armour %.0f)" % [m.mission_t, pod_hull])


## J in the landed pod: the hatch blows and the pilot climbs out (whatever was gnawing at the
## pod is still right there).
func leave_pod(deploy := false) -> void:
	if Net.is_host():
		m.swarm.shake_off(p.slot, 99)
	else:
		Net.request_shake(99)
	pod_clingers = 0
	if epod != null and is_instance_valid(epod):
		epod.set_clingers(0)  # (shaken off as the hatch blows: off the block too)
	p.climb_out()
	if pod:
		pod.visible = true
	_end_fp()
	m.set_outside(true)  # (out of the block: the pilot's own eyes)
	if deploy:
		mount_scooter(p.pod_ride)
		var line := "W.E.E.V. deployed. Keep both wheels on the ground."
		if p.pod_ride != 0:
			line = "%s deployed. Get clear of the pod." % PilotMech.EvacScooter.Rides.LABEL[p.pod_ride]
		m.comms.add_radio("CP", line)
	else:
		m.radio.event("me_onfoot", true, true)
	if m.shots_dir != "":
		LogBatch.out("ON FOOT at %.1f s, %d m from the mech (pod hull %.0f)" % [m.mission_t, Vector2(p.pos.x - p.mech_pos.x, p.pos.z - p.mech_pos.z).length(), pod_hull])


## A blow on the landed pod (main.gd, instead of the pilot being caught in the open).
func pod_hit(amount: float, kind: String) -> void:
	if _death_t >= 0.0 or p.carried_by != null:
		return  # (one fate already under way; or up in a wingman's hand, out of their reach)
	if kind.begins_with("destroyer"):
		# A Destroyer-class going over the pod: one blow per pass (its legs and belly are one charge).
		var now: float = m.mission_t
		if now - _pod_trampled < 2.5:
			return
		_pod_trampled = now
	hull_sound("metal_chomp", 4.0)
	m.cockpit.jolt(1.2 if kind.begins_with("destroyer") else (0.35 if kind == "grappler" else 0.15))
	if kind == "grappler":
		m.sfx.play("g_swipe_hit", -4.0, 0.06)
	elif kind.begins_with("destroyer"):
		m.sfx.play("trample", 4.0, 0.05)
		hull_sound("metal_twist", 6.0)
	if pod_safe:
		return
	if kind.begins_with("destroyer") and (amount >= 999.0 or kind != "destroyer"):
		_pod_crushed()  # under its feet at a run: the block folds up like a can
		return
	pod_hull -= minf(amount, 100.0) * POD_DMG_K
	if m.shots_dir != "":
		LogBatch.out("POD HIT (%s) at %.1f s: hull %.0f" % [kind, m.mission_t, pod_hull])
	if pod_hull <= 0.0:
		if _pod_open < 0.0:
			_pod_breached()
		elif _pod_open >= POD_GETIN:
			_pod_eaten()  # (open already: the blow that lands is one of them in with the pilot)


## A Destroyer-class ran over the pod (Swarm._under_foot): nothing left to breach. In the seat, the block caves in on
## the pilot as a downed machine's cockpit does (CockpitDeath.crush, the pod's variant: the Developer 2026-11-05, "oh i
## was trampled, still should be crush animation"), the kill on its black (crush_kind: _finish_death); no cockpit to
## show it in (a test's pod by hand), the old instant death.
func _pod_crushed() -> void:
	pod_hull = 0.0
	_death_cause = "TRAMPLED"
	m.radio.purge()
	hull_sound("hull_tear", 6.0)
	m.cockpit.jolt(1.8)
	if CockpitDeath.inst != null and p.alive and p.phase == "pod" and Game.death_scenes:
		crush_kind = "destroyer"
		_death_t = CockpitDeath.CRUSH_T
		if feed:
			feed.cut(99.0)  # (the corner POD CAM: knocked out, snow)
		CockpitDeath.inst.crush(crush_kind, true)
		LogBatch.out("POD CRUSHED by a Destroyer-class at %.1f s: the block caves in, dead in %.1f s" % [m.mission_t, _death_t])
		return
	_death_t = 0.05
	m.sfx.play("gore", 0.0, 0.05)
	m.hud.white = 0.8
	LogBatch.out("POD CRUSHED by a Destroyer-class at %.1f s" % m.mission_t)


## They're through the pod's armour (the Developer 2026-10-26 #3, "incorrect death bark here, I'm not being eaten":
## the armour going used to play "they're in, they're eating me" at once, the pilot unharmed in an intact-looking pod
## for seconds after, whatever was still at it). Now in two beats, each line true when it's said: the armour gives
## ("They're getting in, the armour won't hold!", the hull torn), then POD_GETIN s on, if BETA are still at the pod
## (pod_eaters), they're in and it's over (_pod_eaten: "they're eating me", the gore). Nobody left at it (the bombs,
## the wing's guns cleared them): the pod's open, and the next BETA to reach it gets straight in.
const POD_GETIN := 2.2  # s from the armour giving to the BETA at the pilot
const POD_EAT_R := 14.0  # m: BETA this close to the pod are at it
var _pod_open := -1.0  # s since the pod's armour gave (-1: whole)


func _pod_breached() -> void:
	pod_hull = 0.0
	_pod_open = 0.0
	m.radio.purge()
	m.radio.event("me_breach", true, true)
	hull_sound("hull_tear", 6.0)
	m.cockpit.jolt(1.5)
	m.hud.white = 0.4
	LogBatch.out("POD BREACHED at %.1f s: the armour's gone, %d BETA at it" % [m.mission_t, pod_eaters()])


## They're in (the Developer 2026-10-26: "the pod breaching scene should play when you've ejected and are still in your
## pod"): the machine breach's scene, from the pod. In the seat (HatchCam._open_pod): the corner camera knocked out,
## the screens dying to the red light, the block's front torn away, the arm in through the hole, the grab, the drag
## into the mouth, black. Everyone else: BreachScene's drag-out on the pod (the DATALINK inset for those near, the
## wing's reaction barks round the bite; Net "breach" with its POD_BIT). The open mic as the machine's: the plea
## (me_breached_drag), cut by the bite scream; the death at the scene's end (BreachScene.length_for), one fate,
## POD BREACHED. (No pod node to tear, a test's pod by hand: the old beat, the line, the gore, the flash.)
var pod_scene := false
var _pod_deaths := 0  # (tests: the pod breach's kills, one each)


func _pod_eaten() -> void:
	if _death_t >= 0.0:
		return  # (one fate: a death's already under way)
	_death_cause = "POD BREACHED"
	if _at_once():
		return
	m.radio.purge()
	if epod != null and is_instance_valid(epod) and BreachScene.inst != null and not story_lock:
		pod_scene = true
		var line := _drag_line()
		_death_t = BreachScene.length_for(m.radio.line_length(line)) if line != "me_breached" else cut_time(line, 2.0, 9.0)
		m.radio.event(line, true, true)
		BreachScene.now_on_air()  # (on the frame the pod goes)
		BreachScene.begin(p, _death_t, BreachScene.pod_kind(p), true, true, true)
		if _grind:
			_grind.stop()
		m.sfx.play("gore", 0.0, 0.05)
		m.sfx.play("g_slam_hit", -2.0, 0.05)  # (the front plate wrenched off: steel tearing)
		m.hud.white = 0.7
		LogBatch.out("POD EATEN at %.1f s: %d BETA at the pod, the breach scene, dead in %.1f s" % [m.mission_t, pod_eaters(), _death_t])
		return
	_death_t = cut_time("me_breached", 2.0, 9.0)
	m.radio.event("me_breached", true, true)
	EatenVox.play(p, "eaten", -6.0)
	hull_sound("hull_tear", 6.0)
	m.sfx.play("gore", 0.0, 0.05)
	m.cockpit.jolt(1.5)
	m.hud.white = 0.7
	LogBatch.out("POD EATEN at %.1f s: %d BETA in the pod, dead in %.1f s" % [m.mission_t, pod_eaters(), _death_t])


## The ride in the seat between the beats (EjectPod's timeline): the motor's second of crushing G (the whole
## cabin shaking, the edges greying out), the screens' flares fading, the hands let go a moment after it's down.
var _ej_jams := 0  # (this machine's jammed pulls before it got out, and the pulls inside EJECT_RETRY: the EJECTV2 line)
var _ej_soon := 0
var _ej_apex := 0.0  # (the flight's highest, over the ground at the machine's feet: the EJECTV2 line)
var _ejcam := ""  # (captures: --ejcam=behind|far|side|close|close_side|close_back|hole|pod, a fixed camera on the eject; with "view": "chase")
var _ejwho := 0  # (--ejwho=<slot>: that wingman's eject instead of yours)
var _ej_yaw := 0.0


func _fp_ride(dt: float) -> void:
	if not p.grounded:
		_ej_apex = maxf(_ej_apex, p.pos.y - Terrain.height(p.mech_pos.x, p.mech_pos.z))
	FeedSplash.fault_flare = maxf(FeedSplash.fault_flare - dt * 1.4, 0.0)
	if _burn_kick > 0.0:
		_burn_kick -= dt
		m.cockpit.trauma = maxf(m.cockpit.trauma, 0.62)
	if feed:
		var g_want := 0.6 if _burn_kick > 0.0 else 0.0
		feed.grey = move_toward(feed.grey, g_want, dt * (1.6 if g_want > feed.grey else 0.7))
	if _land_t >= 0.0 and _land_t < 0.4 and _land_t + dt >= 0.4:
		m.cockpit.jolt(0.6)  # (the bounce on the bags, coming back down)
		m.sfx.play("rs_canister_land", 0.0, 0.05, 0.0, 0.8)
		if feed:
			feed.cut(0.3)
	if _land_t >= 1.3 and _land_t - dt < 1.3 and m.cockpit.dress != null:
		m.cockpit.dress.reset_eject()  # (the hands come off the handles)


func _on_pod_landed() -> void:
	_land_t = 0.0
	var rng := Vector2(p.pos.x - p.mech_pos.x, p.pos.z - p.mech_pos.z).length()
	var full: bool = not p.eject_plan.is_empty() and float(p.eject_plan.get("burn", 1.0)) >= 1.0
	var ok := rng > SD_RADIUS and (not full or (rng >= 85.0 and rng <= 95.0 and _ej_apex <= 20.0))
	if p.eject_plan.is_empty():
		LogBatch.out("POD DOWN AGAIN at %.1f s (dropped from a hand): armour %.0f, can leave %s" % [m.mission_t, pod_hull, can_leave_pod()])
	else:
		LogBatch.out("EJECTV2 LANDED at %.2f s after the J: %.1f m back (SD radius %.0f), apex %.1f m over the machine's ground, burn %.1f: %s (after %d jams, %d too soon)" % [
			p.eject_t, rng, SD_RADIUS, _ej_apex, float(p.eject_plan.get("burn", 1.0)), "PASS" if ok else "FAIL", _ej_jams, _ej_soon])
	m.sfx.play("trample", 4.0, 0.05)
	m.sfx.play("ground_hit", 4.0, 0.05)
	m.sfx.play("crash_impact", 2.0, 0.05, 0.0, 0.9)
	m.audio.thump(1.0)
	m.cockpit.jolt(1.5)
	m.cockpit.recoil(0.14, -0.08, 1.0)
	FeedSplash.fault_flare = 1.0
	if feed:
		feed.cut(0.9)
		feed.deafen(0.35)
	if Game.gore:
		Game.gore.dirt(p.pos, 3.0, 8)
	if m.shots_dir != "":
		LogBatch.out("POD LANDED at %.1f s, %d m from the mech" % [m.mission_t, Vector2(p.pos.x - p.mech_pos.x, p.pos.z - p.mech_pos.z).length()])


## The machine goes up: a self-destruct (big: every BETA near dies) or a finished jump-unit-less
## wreck hitting home (smaller). Kills the pilot if they're still inside.
func _detonate(big: bool) -> void:
	sd_t = -1.0
	doom_t = -1.0
	m.audio.sd_alarm = false
	var inside := p.phase == "mech"
	p.sd_hold = false  # (the blast itself is the one thing that gets through)
	var at: Vector3 = p.pos if inside else p.mech_pos
	if big:
		blast(at, SD_RADIUS, p.slot, 1.0)
	else:
		blast(at, 30.0, p.slot, 0.55)
	mech_gone = true
	if m.shots_dir != "":
		LogBatch.out("DETONATION (%s) at %.1f s, pilot %s" % ["self-destruct" if big else "jump unit lost", m.mission_t, "inside" if inside else p.phase])
	if inside:
		m.radio.cut("ME")
		if big and CockpitDeath.inst != null and Game.death_scenes:
			CockpitDeath.inst.sd_flash()  # (from the seat: white-hot, then black)
		p.kill("SELF-DESTRUCT" if big else "JUMP UNIT LOST")
	else:
		m.player_model.wreck()
		m.cockpit.jolt(1.2)


## A TSF exploding at `at` (self-destruct): fireball everywhere; the host kills the BETA inside
## `radius` (credited to `slot`) and hurts mechs caught near it. `send` tells the other machines.
func blast(at: Vector3, radius: float, slot: int, size: float, send := true) -> void:
	var bp_t0 := Time.get_ticks_usec()
	var sd := size >= 0.9  # (the self-destruct's, not a smaller wreck going up)
	if sd:
		Game.bombing.self_destruct(at)  # (list item 55: the bigger boom, a little mushroom cloud)
	else:
		Game.bombing.explosion(at, size)
	var bp_t1 := Time.get_ticks_usec()
	TsfDebris.on_blast(m, at, radius, slot, size)  # (a self-destruct: the machine torn apart, the FLIGHT RECORDER's event)
	var bp_t2 := Time.get_ticks_usec()
	if send:
		Net.send_fx("blast", at, Vector3(radius, slot, size))
	if m.remotes.has(slot):
		m.remotes[slot].mech_blown()
	# A self-destruct kills the Fort-class and Heavy Laser-class in its reach outright (list item 55, the Developer 2026-12-21: they
	# aren't in the swarm, so blast_kill never had them). Every machine marks its own pilot's (the AWARDS); the host kills them.
	var big_n := 0
	if sd:
		var mine: bool = slot == p.slot
		big_n = FortClass.blast_kill_all(at, radius, mine) + HeavyLaser.blast_kill_all(at, radius, mine)
	if not Net.is_host():
		return
	for _k in big_n:
		Game.add_stat(slot, "kills", 1)  # (credited to who set it off, as the BETA below)
	if big_n > 0:
		LogBatch.out("SELF-DESTRUCT slot %d took %d Fort / Heavy Laser-class with it (its kills now %d)" % [slot, big_n, int(Game.stats.get(slot, {}).get("kills", 0))])
	var n: int = m.swarm.blast_kill(at, radius, slot)
	if TunnelSwarm.live != null:
		TunnelSwarm.live.splash(at + Vector3.UP * 6.0, radius, 100000.0, slot, true)  # (a Hive's, where the rock doesn't shelter them)
	if _blast_prof:
		LogBatch.out("BLASTPROF slot %d: explosion %.2f ms, breakup %.2f ms, the BETA killed (%d) %.2f ms" % [slot, (bp_t1 - bp_t0) / 1000.0,
			(bp_t2 - bp_t1) / 1000.0, n, (Time.get_ticks_usec() - bp_t2) / 1000.0])
		LogBatch.out("BLASTPROF the breakup's own work (no prints): gathered %.2f ms, the wreck's paint %.2f ms, the pieces %.2f ms" % [TsfDebris.last_prof[0] / 1000.0, TsfDebris.last_prof[1] / 1000.0, TsfDebris.last_prof[2] / 1000.0])
	if m.shots_dir != "":
		LogBatch.out("BLAST slot %d at %s: %d BETA killed, %d Fort / Heavy Laser-class" % [slot, at.round(), n, big_n])
	var reach := radius * 1.3
	# (a wreck going up that isn't a self-destruct, "JUMP UNIT LOST": 170 point-blank against a torso of 150 killed a whole machine beside it
	# outright: list item 70, the Developer 2026-12-21, "TSF wrecks still cause instant death on the beach map". It hurts now, at most
	# WRECK_BLAST_TOP of a torso, and can still finish one already badly hit; the S-11 self-destruct keeps its full 170)
	var top: float = 170.0 if sd else float(PilotMech.PART_MAX["torso"]) * WRECK_BLAST_TOP
	var dmg_at := func(d: float) -> float: return lerpf(top, 15.0, clampf(d / reach, 0.0, 1.0))
	for w in Game.wing:
		if w.slot == slot or not w.alive:
			continue
		var d: float = w.pos.distance_to(at)
		if d > reach:
			continue
		if w is Wingman:
			w.take_damage("torso", dmg_at.call(d), "blast")
		elif Net.is_human(w.slot):
			Net.send_hit_to(w.slot, "torso", dmg_at.call(d), "blast")
	if p.slot != slot and p.alive and p.pos.distance_to(at) < reach:
		m._on_player_hit("torso", dmg_at.call(p.pos.distance_to(at)), "blast")


## The Laser-class beam is on the player's machine: a second to scream, then it explodes. `from`: the beam's
## source (world; INF: not known); heavy: a Heavy Laser-class's (LaserKill: the hole, then flames or a breakup).
func lasered(from := Vector3.INF, heavy := false) -> void:
	if not p.alive or _death_t >= 0.0:
		return
	if m.shield != null and m.shield.laser_block(from, heavy):
		return  # (THE LASER BLOCK: the raised Type-92 took it and melted)
	if ShieldBlock.cover_laser(p, p.pos, from, heavy):
		return  # (COVERED: a wingman's raised Type-92 in the way took it)
	if p.sd_hold:
		# (armed: the beam scorches the armour and shakes the machine, but the countdown finishes it)
		m.cockpit.jolt(1.4)
		m.hud.white = 0.8
		m.audio.static_burst()
		p.take_damage("torso", 60.0, "LASER STRIKE")
		if m.shots_dir != "":
			LogBatch.out("LASER HIT with the self-destruct armed at %.1f s: held for the blast" % m.mission_t)
		return
	if story_lock:
		# (the story isn't done with this pilot: the beam scores the armour and throws the machine down to the deck)
		m.cockpit.jolt(1.6)
		m.hud.white = 0.8
		m.audio.static_burst()
		p.take_damage("torso", 40.0, "LASER STRIKE")
		p.vel.y = minf(p.vel.y, -45.0)
		m.radio.event("me_hit", true, true)
		if m.shots_dir != "":
			LogBatch.out("LASER HIT under the story lock at %.1f s: a hard knock" % m.mission_t)
		return
	_death_cause = "LASER STRIKE"
	sd_t = -1.0
	m.audio.sd_alarm = false
	if _at_once():
		m.cockpit.jolt(1.0)
		_lk = p.phase == "mech" and not p.invuln and not p.no_death and LaserKill.struck(p.slot, m.player_model, from, heavy, AT_ONCE_T) >= 0  # (the machine still goes up, for everyone else)
		return
	_death_t = CockpitDeath.LASER_T  # BWAAAA, half a scream, *kaboom*: the explosion cuts it off (no long goodbye)
	m.radio.purge()
	m.radio.event("me_lasered", true, true)
	var out := LaserKill.struck(p.slot, m.player_model, from, heavy, CockpitDeath.LASER_BLOW) if p.phase == "mech" and not p.invuln and not p.no_death else -1  # (a test pilot who can't die keeps their machine)
	_lk = out >= 0
	if p.phase == "mech" and CockpitDeath.inst != null:
		CockpitDeath.inst.laser(out == LaserKill.OUT_BURN)  # (from the seat: superheated, then the machine goes up / the fire floods in)


## The machine left in the air falls (EjectPod.hulk_step) to the ground: on its feet, or over on a hard landing.
func _hulk_fall(dt: float) -> void:
	var r := EjectPod.hulk_step(p.mech_pos, _hulk_v, dt)
	var v0 := _hulk_v
	p.mech_pos = r[0]
	_hulk_v = r[1]
	if not r[2]:
		return
	_hulk_v = Vector3.INF
	p.mech_basis = EjectPod.yaw_basis(p.mech_basis)
	var mdl: MechModel = m.player_model
	mdl.grounded = true
	var hard := EjectPod.hulk_hard(v0)
	if hard and not mech_gone:
		mdl.knock_down("crash", Vector3.ZERO, false)
	Game.gore.rubble(p.mech_pos, 3.0 if hard else 1.8, Color(0.36, 0.31, 0.25), Vector3(v0.x, 0.0, v0.z) * 0.5)
	LogBatch.out("EJECT the empty machine down at %.1f s, %.0f km/h down%s" % [m.mission_t, float(r[3]) * 3.6, ", over" if hard and not mech_gone else ""])


## Lying downed and killed by a Grappler-class's clubs or a Destroyer-class going over it
## (PilotMech.kill routes "GRAPPLER-CLASS" / "DESTROYER-CLASS" here while downed): not at once.
## The cockpit caves in on the pilot first (CockpitDeath.crush: the screens crack and die, bangs
## on the hull in the dark, it implodes, a strut through the seat), then the kill, on the black.
## Never for a Tank / Soldier-class breach (that's _breached). True: the kill is taken care of
## (begun now, or another death's already running); false: let it happen now.
var crush_kind := ""  # "grappler" | "destroyer" while the cockpit's caving in
var _finishing := false


## Is the cockpit caving in now (crushed: CockpitDeath's few seconds running)? Nothing else kills the
## pilot meanwhile (a clinger's bite, the hull landing on a pintle): that death finishes it, with its cause.
func crushing() -> bool:
	return crush_kind != "" and not _finishing


func crushed(cause: String) -> bool:
	if _finishing:
		return false
	if crush_kind != "" or _death_t >= 0.0:
		return true  # (already going: that death finishes it)
	if not p.alive or p.phase != "mech" or CockpitDeath.inst == null or not Game.death_scenes:
		return false
	crush_kind = "grappler" if cause == "GRAPPLER-CLASS" else "destroyer"
	if cause == DeathCause.LABEL["spire_breach"]:
		crush_kind = "superior"
	_death_cause = cause
	_death_t = CockpitDeath.CRUSH_T
	_breaching = false  # (HatchCam stands down: this is the cockpit's own death, not the hatch's)
	breach = -1.0  # (and the HUD's breach box goes with it)
	sd_t = -1.0
	doom_t = -1.0
	confirm_t = 0.0
	m.audio.sd_alarm = false
	m.radio.purge()
	CockpitDeath.inst.crush(crush_kind)
	LogBatch.out("CRUSHED (%s) at %.1f s: dead in %.1f s" % [crush_kind, m.mission_t, _death_t])
	return true


## Run through by a Fort-class's stinger (FortClass): in the machine, upright or down, the stinger through
## the screen and the acid (CockpitDeath.impale), then the kill on the black. True: begun (or a death is
## already running); false: not in the machine (let it kill now).
func impaled(cause: String) -> bool:
	if _finishing:
		return false
	if crush_kind != "" or _death_t >= 0.0:
		return true
	if not p.alive or p.phase != "mech" or CockpitDeath.inst == null:
		return false
	_death_cause = cause
	if _at_once():
		return true
	crush_kind = "impale"
	_death_t = CockpitDeath.IMPALE_T
	_breaching = false
	breach = -1.0
	sd_t = -1.0
	doom_t = -1.0
	confirm_t = 0.0
	m.audio.sd_alarm = false
	m.radio.purge()
	CockpitDeath.inst.impale(cause)
	LogBatch.out("IMPALED (%s) at %.1f s: dead in %.1f s" % [cause, m.mission_t, _death_t])
	return true


## Caught out of the machine: a scream, and it's over. By a Soldier- or Tank-class (the Developer 2026-11-12: "if the
## player gets caught out of their mech after a bail out etc they also get eaten showing this animation"): it grabs
## you, lifts you and eats you over three chomps (BetaFeed, as the civilians), seen from outside (camera()).
func eaten(kind := "", catcher: Dictionary = {}) -> void:
	if not p.alive or _death_t >= 0.0 or pod_safe or p.carried_by != null:
		return
	var can_feed := kind in ["warrior", "tank", "ram", "ram_tank"]
	if (p.scooter != null or p.weev_recovery > 0.0) and can_feed and catcher.is_empty():
		return  # Ignore a late bite or latch event. Only confirmed contact counts.
	_end_scooter()
	_death_cause = "TRAMPLED" if kind == "destroyer" else "EATEN ALIVE"
	if _at_once():
		return
	if p.phase == "foot" and can_feed and _feed_start(kind, catcher):
		return  # (a ram: whichever of them ran into you)
	_death_t = 0.05 if kind == "destroyer" else cut_time("me_eaten", 0.9, 2.2)
	m.radio.purge()
	m.radio.event("me_eaten", true, true)
	EatenVox.play(p, "eaten", -6.0)  # (the generic pool under the line: more of a person being eaten)
	m.sfx.play("gore", 2.0, 0.05)
	m.sfx.play("hit_flesh", 0.0, 0.05)
	m.cockpit.jolt(1.5)
	m.hud.white = 0.6
	if Game.gore:
		Game.gore.burst(p.pos + Vector3(0, 1.0, 0), 1.0, Color(0.12, 0.13, 0.2), 10, false)
	if m.shots_dir != "":
		LogBatch.out("CAUGHT ON FOOT (%s) at %.1f s" % [_death_cause, m.mission_t])


## A Tank-class reaching a pilot on foot (it has no bite for one, and won't leap at one: Swarm): within TANK_CATCH_R, it
## takes them (eaten: BetaFeed). The Soldier-class's own bite does it for that kind (main.gd _on_hit).
const TANK_CATCH_R := 5.0
var _catch_t := 0.0


func _foot_catch(dt: float) -> void:
	_catch_t -= dt
	if p.phase != "foot" or _death_t >= 0.0 or Game.swarm == null or p.carried_by != null or p.weev_recovery > 0.0:
		return
	if p.scooter != null:
		var nearby: Array = Game.swarm.near(p.pos, p.scooter.CONTACT_SCAN)
		var shove := p.scooter.leap_hit(p, nearby)
		if shove != Vector3.ZERO:
			_tank_impact(shove)
			return
		var catcher: Dictionary = p.scooter.catcher(p, dt, nearby)
		if not catcher.is_empty():
			eaten(Swarm.bkind(catcher), catcher)
		return
	if _catch_t > 0.0:
		return
	_catch_t = 0.15
	var c: Dictionary = Game.swarm.nearest_active(p.pos, TANK_CATCH_R)
	if not c.is_empty() and Swarm.balive(c) and String(Swarm.bkind(c)) == "tank" and not Swarm.blatched(c) and not Swarm.binert(c):
		eaten("tank")


## On foot, pick the nearest available attacker. A W.E.E.V. grab already has one.
const FEED_CATCH_R := 14.0


func _foot_feeder(kind: String) -> Dictionary:
	var kinds := ["warrior", "tank"] if kind == "ram" else (["tank"] if kind == "ram_tank" else [kind])
	if Game.swarm == null:
		return {}
	if not (Game.swarm.latched.get(p.slot, []) as Array).is_empty() and "tank" in kinds:
		Game.swarm.release(p.slot, p.pos)  # (one landed on you: off again beside you, to take you in its hands)
	var c: Dictionary = {}
	var bd := FEED_CATCH_R
	for x in Game.swarm.creatures:
		if Swarm.balive(x) and String(Swarm.bkind(x)) in kinds and not BetaFeed.track(String(Swarm.bkind(x))).is_empty() and not x.has("feed_hold") and not Swarm.blatched(x):
			var d := Vector2(Swarm.bpos(x).x - p.pos.x, Swarm.bpos(x).z - p.pos.z).length()
			if d < bd:
				bd = d
				c = x
	return c


func _feed_start(kind: String, catcher: Dictionary) -> bool:
	var c := _foot_feeder(kind) if catcher.is_empty() else catcher
	if c.is_empty():
		return false
	var fig := figure_node(PilotFigure.look_of(p))
	m.world_root.add_child(fig)
	fig.position = Vector3(p.pos.x, Terrain.height(p.pos.x, p.pos.z), p.pos.z)
	if "anim" in fig:
		fig.anim = "squirm"
	if not BetaFeed.start_node(c, fig):
		fig.queue_free()
		return false
	_feed_c = c
	p.feed_held = true
	_death_cause = "EATEN ALIVE"
	kind = String(Swarm.bkind(c))
	_death_t = float(BetaFeed.track(kind).get("len", 4.0)) + 0.5
	m.radio.purge()
	m.radio.event("me_eaten", true, true)
	EatenVox.play(p, "eaten", -6.0)
	m.sfx.play("hit_flesh", 0.0, 0.05)
	m.cockpit.jolt(1.0)
	LogBatch.out("CAUGHT ON FOOT by a %s at %.1f s: grabbed and eaten (BetaFeed), dead in %.1f s" % [kind, m.mission_t, _death_t])
	return true


## The view while it eats you: from in front of it and to one side, on its hands and mouth.
func _feed_view(cam: Camera3D, sh: Vector3) -> void:
	var cp: Vector3 = Swarm.bpos(_feed_c)
	var yb := Basis(Vector3.UP, float(Swarm.byaw(_feed_c)))
	var o := Vector3(cp.x, Terrain.height(cp.x, cp.z), cp.z)
	var k := float(Swarm.SIZE_K.get(String(Swarm.bkind(_feed_c)), 1.0))
	var eye := o + yb * (Vector3(2.3, 1.9, -4.6) * k)
	var at := o + yb * (Vector3(0.0, 1.45, -1.3) * k)
	cam.global_transform = Transform3D(Basis.looking_at((at - eye).normalized(), Vector3.UP), Game.to_render(eye) + sh * 0.05)


## When to cut a death line off: inside its last scream, near the end of the recording.
func cut_time(id: String, lo: float, hi: float) -> float:
	var n: float = m.radio.line_length(id)
	return clampf(n - 0.45, lo, hi) if n > 0.0 else lo


func _finish_death() -> void:
	m.radio.cut("ME")
	if crush_kind != "" or soldier_in:
		_finishing = true
		p.kill(_death_cause)  # (CockpitDeath has cut to black and silence: nothing more here)
		_finishing = false
		return
	if not (_death_cause in ["BREACHED", "POD BREACHED"] and HatchCam.inst != null and HatchCam.inst.swallowing()):
		m.audio.static_burst()  # (swallowed: no static tail, HatchCam cuts to black and silence)
	if _death_cause == "POD BREACHED":
		_pod_deaths += 1
		if Game.gore:
			Game.gore.burst(p.pos + Vector3(0, 1.2, 0), 1.6, Color(0.55, 0.06, 0.05), 20, false)
		LogBatch.out("POD BREACH DEATH at %.1f s (%s)" % [m.mission_t, "the scene" if pod_scene else "no scene"])
		p.kill(_death_cause)
		return
	if _death_cause == "LASER STRIKE":
		if _lk:
			p.kill(_death_cause)  # (LaserKill has had the machine go up / burst into flames at LASER_BLOW, everywhere)
			return
		Game.bombing.explosion(p.pos + Vector3(0, 6, 0), 0.6)
		Net.send_fx("boom", p.pos + Vector3(0, 6, 0), Vector3(0.6, 0, 0))
	elif _death_cause == "BREACHED":
		if Game.gore:
			Game.gore.burst(p.origin() + p.basis() * Vector3(0, 13, -2), 2.0, Color(0.55, 0.06, 0.05), 24, false)
	elif Game.gore and _feed_c.is_empty():  # (eaten whole on foot: nothing left to burst)
		Game.gore.burst(p.pos + Vector3(0, 0.6, 0), 1.2, Color(0.55, 0.06, 0.05), 18, false)
	p.kill(_death_cause)


## Captures (--ejcam, EJECTION v2's sheets): the chase camera held still on the eject, from behind the machine
## (behind, far), the side (side), close on the back door (close) or riding beside the pod (pod). Yours, or a
## wingman's (--ejwho=<slot>).
## (captures of THE POD CARRY's pose: --ejcam=carry_all|carry_front|carry_side|carry_close|carry_gun, --ejwho=<the carrier's slot>)
func _carry_cam() -> void:
	var w = PodCarry.pilot(_ejwho)
	if w == null:
		return
	m.cam_hold = true
	var b := Basis(Vector3.UP, float(w.yaw))
	var c: Vector3 = (w.pos as Vector3) + Vector3(0, 12.5, 0)
	for s in PodCarry.held:
		if int(PodCarry.held[s][0]) == int(w.slot):
			c = PodCarry.pilot(int(s)).pos  # (close on the pod in the hand)
	var eye: Vector3 = c - b.z * 9.0 + Vector3(0, 0.5, 0)
	var at := c
	var mode := _ejcam
	if mode == "carry_all":  # (one run, a second each)
		mode = ["carry_front", "carry_side", "carry_close", "carry_close"][clampi(int(m.mission_t) - 16, 0, 3)]
	match mode:
		"carry_side":
			eye = c - b.x * 9.0 + Vector3(0, 0.5, 0)
		"carry_close":
			eye = c - b.z * 5.5 - b.x * 6.5 + Vector3(0, -1.5, 0)
		"carry_gun":
			var d: Array = w.model._pdebris
			if not d.is_empty():
				at = d[-1]["abs"]
				eye = at + b.z * 9.0 - b.x * 7.0 + Vector3(0, 3.5, 0)
	m.chase_cam.global_position = Game.to_render(eye)
	m.chase_cam.look_at(Game.to_render(at))
	m.chase_cam.fov = 50.0


func _capture_cam() -> void:
	if not m.chase:
		return
	var feet: Vector3
	var yaw: float
	var pod_at: Vector3
	if _ejcam.begins_with("carry"):
		_carry_cam()
		return
	if _ejwho > 0:
		var w = null
		for x in Game.wing:
			if x is Wingman and x.slot == _ejwho:
				w = x
		if w == null:
			return
		feet = w._mech_pos if w.phase != "mech" else w.pos
		yaw = w.yaw
		pod_at = w.pos
	else:
		if p.phase == "mech":
			_ej_yaw = p.yaw
		feet = p.mech_pos if p.phase != "mech" else p.pos
		yaw = _ej_yaw
		pod_at = p.pos
	m.cam_hold = true
	var b := Basis(Vector3.UP, yaw)
	var back := b.z
	var right := b.x
	var eye: Vector3
	var at: Vector3
	match _ejcam:
		"behind":
			eye = feet + back * 26.0 + right * 24.0 + Vector3(0, 11.0, 0)
			at = feet + back * 14.0 + Vector3(0, 12.0, 0)
		"far":
			eye = feet + back * 140.0 + right * 10.0 + Vector3(0, 8.0, 0)
			at = feet + back * 45.0 + Vector3(0, 10.0, 0)
		"side":
			eye = feet + back * 46.0 + right * 60.0 + Vector3(0, 7.0, 0)
			at = feet + back * 46.0 + Vector3(0, 10.0, 0)
		"close":
			eye = feet + back * 13.0 + right * 7.0 + Vector3(0, 15.5, 0)
			at = feet + back * 2.0 + Vector3(0, 13.0, 0)
		"close_side":  # (square on to the machine's side, close: the door and the block's ram out of the back)
			eye = feet + back * 6.0 + right * 15.0 + Vector3(0, 18.0, 0)
			at = feet + back * 5.0 + Vector3(0, 14.0, 0)
		"hole":  # (close in behind, square on: into the door's hole and the tunnel once the block's gone)
			eye = feet + back * 7.5 + Vector3(0, 15.6, 0)
			at = feet + back * 2.0 + Vector3(0, 14.2, 0)
		"close_back":  # (straight behind, between the pylons: the door's hole and the block coming out of it)
			eye = feet + back * 13.0 + right * 2.5 + Vector3(0, 17.0, 0)
			at = feet + back * 1.0 + Vector3(0, 14.0, 0)
		_:
			eye = pod_at + right * 14.0 + back * -4.0 + Vector3(0, 3.0, 0)
			at = pod_at
	var ground := Terrain.height(eye.x, eye.z) + 1.5
	eye.y = maxf(eye.y, ground)
	m.chase_cam.global_position = Game.to_render(eye)
	m.chase_cam.look_at(Game.to_render(at))
	m.chase_cam.fov = {"close": 50.0, "side": 78.0, "far": 45.0, "close_side": 55.0, "close_back": 50.0, "hole": 45.0}.get(_ejcam, 60.0)


## The ejected cockpit's first person over: the corner camera and its deafness gone, the cabin light back.
func _end_fp() -> void:
	if feed:
		feed.queue_free()
		feed = null
	m.cockpit.set_emergency(false)
	FeedSplash.fault_flare = 0.0
	_burn_kick = 0.0


func on_died() -> void:
	_end_scooter()
	if feed:
		_end_fp()  # (the corner camera and the deafness go with the pilot: not over the death's cut, the debrief)
	p.sd_hold = false
	sd_t = -1.0
	doom_t = -1.0
	confirm_t = 0.0
	m.audio.sd_alarm = false
	if not Game.death_scenes and CockpitDeath.inst != null and p.cause != Misconduct.CAUSE:
		CockpitDeath.inst.fade()
	# The hull being gnawed is a loop that only update() fades, and update() stops at "not alive":
	# killed while they were at the hull (a self-destruct, a crush), it ground on into the epilogue,
	# the funeral and the debrief. It goes with the pilot.
	if _grind and _grind.playing:
		_grind.stop()
		_grind.volume_db = -60.0


## The simulator brings the machine back: everything here starts over.
func reset() -> void:
	_end_scooter()
	m.feed_off = false  # (a fresh machine's sensor feed is on, whatever N had done in the last one)
	p.sd_hold = false
	sd_t = -1.0
	doom_t = -1.0
	confirm_t = 0.0
	mech_gone = false
	_hulk_v = Vector3.INF
	breach = -1.0
	_breaching = false
	if HatchCam.inst:
		HatchCam.inst.reset()
	if CockpitDeath.inst:
		CockpitDeath.inst.reset()
	crush_kind = ""
	soldier_in = false
	p.downed = false
	p.pitch = 0.0
	_death_t = -1.0
	_feed_c = {}
	p.feed_held = false
	_land_t = -1.0
	_cam_drop = 0.0
	banner_t = 0.0
	heart = 80.0
	m.audio.sd_alarm = false
	if pod:
		pod.queue_free()
		pod = null
	epod = null
	door_blown = false
	_ej_jams = 0
	_jam_said_at = -100.0
	_ej_soon = 0
	_end_fp()
	m.cockpit.set_screens("video")
	pod_safe = false
	pod_hull = POD_HULL
	_pod_open = -1.0
	pod_clingers = 0
	pod_scene = false
	p.phase = "mech"
	p.jump_lost = false
	sidearm.reset()
	pod_pistol.reset()
	# (last, the screens back on "video": the world view and the side sensors render again. CockpitDeath / HatchCam do it too, but
	# while the screens are still on the pod's "fault" pages or "dark", which stops them: a respawn flew on with nothing outside
	# but the pylon gun's own sight, a player 2026-12-22)
	m._sync_views()


# --- the view from outside the machine ---

## Place the world camera at the pilot's eyes (in the pod, or on foot). Called per frame.
func camera(dt: float, cam: Camera3D) -> void:
	if p.scooter != null:
		p.scooter.camera(p, dt, cam)
		return
	if _thrown_rider != null:
		var at := p.render_pos()
		var lean := smoothstep(0.18, 2.8, p.agl)
		var tilt := Basis(Vector3.UP.cross(_throw_dir), 1.04 * lean)
		_thrown_rider.basis = tilt * Basis(Vector3.UP, p.yaw)
		_thrown_rider.position = at + (Vector3.UP - tilt.y) * 0.9
		_thrown_rider.set("anim", "auto" if p.grounded else "squirm")
		var focus := at + Vector3.UP
		var eye := focus + Basis(Vector3.UP, p.yaw) * Vector3(1.55, 1.05 + lean, 4.3)
		if Game.props:
			var hit: Array = Game.props.trace_building(focus, eye)
			if not hit.is_empty():
				eye = (hit[1] as Vector3).move_toward(focus, 0.18)
		eye.y = maxf(eye.y, Terrain.ground(eye) + 0.38)
		cam.global_position = Game.to_render(eye)
		cam.look_at(Game.to_render(focus), Vector3.UP)
		return
	if p.car != null and p.phase == "foot" and p.alive and _death_t < 0.0:
		var ct: CityTraffic = CityTraffic.owner_of(p.car)
		if ct != null:
			ct.camera(p.car, cam, dt)  # (THE CITY'S TRAFFIC: driving, the F4 high chase over the car)
			return
	var rp := p.render_pos()
	var shake: float = m.cockpit.trauma * m.cockpit.trauma * Game.settings.shake
	var sh := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake
	var eye: Vector3
	var b: Basis
	if not _feed_c.is_empty() and p.phase == "foot":
		_feed_view(cam, sh)
		return
	if p.phase == "pod":
		eye = rp + Vector3(0, 0.6, 0)
		var look_dir := Vector3(p.vel.x, p.vel.y, p.vel.z)
		if p.grounded or p.carried_by != null or look_dir.length() < 1.0:
			look_dir = p.flat_forward() + Vector3(0, -0.05, 0)
		b = Basis.looking_at(look_dir.normalized(), Vector3.UP)
		if not p.grounded and p.carried_by == null:
			b = b * Basis(Vector3.BACK, sin(float(m.mission_t) * 3.1) * 0.35)
	else:
		# Lowest as each foot comes down (Cockpit's footfall: p.stride crossing a multiple of PI).
		var bob := (absf(sin(p.stride)) - 0.5) * (0.1 if p.boosting else 0.07) * (1.0 if p.alive else 0.0)
		eye = rp + Vector3(0, (PilotMech.RIDE_EYE if p.ride_unit >= 0 else PilotMech.FOOT_EYE) + bob, 0)
		b = Basis.from_euler(Vector3(p.aim_pitch, p.yaw, 0.0))
		if not p.alive or _death_t >= 0.0:
			# Dragged down: the view drops to the dirt and rolls over.
			_cam_drop = minf(_cam_drop + dt * 1.8, 1.0)
			eye.y -= 1.4 * _cam_drop
			b = b * Basis(Vector3.BACK, 1.3 * _cam_drop) * Basis(Vector3.RIGHT, -0.4 * _cam_drop)
	b = b * Basis.from_euler(sh * 0.05)
	cam.global_transform = Transform3D(b.orthonormalized(), Game.to_render(eye) + sh * 0.05)


# --- meshes shared with the wingmen and remote pilots ---

## The ejected cockpit block, as a still mesh (the flight recorder's replay): the real 1.6 x 1.5 x 2.2 m block
## (tools/blender/k89_pod.py). The flying one, with its plume, drogue and airbags, is EjectPod.
static func pod_node() -> Node3D:
	return EjectPod.mesh_node()


## A pilot out of the machine, standing at the origin, facing -Z: the newer model (Set4Figure, their hardsuit) where their
## look has one, else PilotFigure (the Developer 2026-11-19: "use the newer model"); animates itself from how it's moved,
## set .anim for squirm, dead... (ejected wingmen, others' pods, eaten on foot).
static func figure_node(look: Dictionary = {}) -> Node3D:
	return Set4Figure.make(look)


## A puff of smoke behind a flying pod.
static func trail(at: Vector3) -> void:
	var bmb = Game.bombing
	if bmb:
		bmb._add_fx(bmb._smoke_mat, at, 2.2, 1.6, 7.0, 0.8)
		if randf() < 0.5:
			bmb._add_fx(bmb._fire_mat, at, 0.25, 1.2, 1.0, 0.0)


static func _b(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


static func _m(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	return PropDetail.std(mat, "metal", 1.0)  # (the cockpit's painted steel: scripts/prop_detail.gd)
