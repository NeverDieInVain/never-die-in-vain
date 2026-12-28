class_name FlightRecorder
extends Node
## THE FLIGHT RECORDER: how each pilot went out. In a busy fight you look round and two of the
## flight are gone; this keeps the last moments of every pilot so you can see what happened.
##
## Recording (every machine, from what it simulates or draws: the host's own sim, a client's
## snapshots; nothing new on the wire): a ring buffer per pilot (you, the AI wing, other humans,
## a client's puppets of the host's AI), KEEP_S seconds at HZ, fixed-size PackedFloat32Arrays
## allocated once per pilot. One pilot is sampled per physics tick (round robin, each at HZ), so a
## tick costs one pilot's sample at most. A sample (FS floats): the machine as drawn (its model's
## transform, stance, throttle, HAF, thrust, aim, fallen / pinned / downed, firing, damage, the
## clingers), the pilot (pod / on foot: where they are), the wingmates within OTHERS_R, and the
## nearest NB BETA within NEAR_R (kind, position, heading, flags: leaping, swinging, winding up,
## down; any Grappler / Destroyer always gets a place) read off the swarm's own 32 m grid. Beams
## go into a ring of their own, explosions into another (note(): a fight's hundreds of beams can't
## push a pilot's own blast out before their clip freezes), a TSF's self-destruct into a third
## (note_sd: where, the radius, whose, how many Tank-class were on its hull); radio lines into
## another (the speaker's id, subtitle and clip). The BETA that die are noted too (note_kill, from
## Swarm._die: who, where, how): a sample carries the ones that died near in the last DEAD_KEEP
## seconds (flags F_DEAD, F_BLASTED), so the replay shows them dying (blown apart), not vanishing.
## The Fort-class (not in the swarm: FortClass.all, on every machine) go in every sample too: the nearest NFT within FORT_R
## (one striking this pilot always gets a place), FFT floats each: as drawn (place, rotation with the slump in it, pose,
## severed legs, the cord's point), so the replay poses a copy of it (FortClass.Puppet) as it stood: the Developer's playtest
## 2026-11-06, "fort class still dont show up on death cams".
##
## Freezing: a pilot's death (alive -> false, whatever killed them) keeps recording TAIL_S more,
## past their machine's self-destruct if it has one (the blast is the death: TAIL_S after it; a
## remote pilot's KIA can come ahead of its blast's event, so a SELF-DESTRUCT waits up to
## BLAST_WAIT for it), then the buffer is frozen as a Clip with the cause (DESTROYER-CLASS, BREACHED, LASER STRIKE,
## GRAPPLER-CLASS...), the killer picked out of it (the nearest BETA of the cause's kind at the
## end, or the beam that burnt them), their own radio in the window (their last words) and what
## it takes to rebuild their machine (livery, number, style, the pilot's look: meme heads too).
##
## Watching (FlightReplay): in the mission a teammate's death puts "<CALLSIGN> KIA - [L] REPLAY"
## up for a while; L opens it in a picture-in-picture inset (never on its own, never pausing:
## the fight goes on), L again closes it, the next L the next one. At the debrief each dead
## pilot's row gets a HOW THEY WENT OUT button (or L, in turn): the clip full size, their voice.
##
## No footage: a death the after-action resolved (the last human gone dark, the rest of the sortie
## rolled, scripts/after_action.gd) was never fought in the world: there's nothing to show but a
## pilot standing still. Its clip is kept without frames, `unavailable` (DATALINK LOST); and as a
## safety net any clip whose pilot never moved with no BETA, beams or blasts round them in the
## whole window (a scripted or abstract death) is too. No KIA notice for them; at the debrief
## their row's button reads RECORDING UNAVAILABLE (disabled).
##
## Tests: --recorder-test (any mission where pilots die: each death must freeze a clip with the
## pilot's own cause and enough frames, and the player is run through every clip headless; the
## debrief's buttons too); --wingdeath-test turns it on as well. --recorder-shots=<dir>[:<slot>]
## opens the first (or that slot's) clip full size the moment it freezes and saves PNG frames, then
## quits (a short windowed capture). --prof: the recorder's own cost every 2 s ("PROF recorder").

const HZ := 10.0
const STEP := 1.0 / HZ
const KEEP_S := 12.0  # seconds kept before the death
const TAIL_S := 1.6  # ...and recorded after it (the machine going up, falling, the BETA on it)
const BLAST_WAIT := 2.5  # a SELF-DESTRUCT's KIA waits this long at most for its blast's event
const FRAMES := 165  # ceil((KEEP_S + BLAST_WAIT + TAIL_S) * HZ) + 4
const NEAR_R := 150.0  # BETA this close are recorded
const OTHERS_R := 400.0  # wingmates this close too
const NB := 40  # at most this many BETA a frame
const NB_BIG := 6  # (of them, places only a Grappler / Destroyer can take)
const NB_DEAD := 12  # (of them, places for the dead of the last DEAD_KEEP s: taken first)
const DEAD_KEEP := 5.0
const BF := 7  # per BETA: kind, x, y, z, yaw, flags, id
const FORT_R := 400.0  # Fort-class this close are recorded (flat)
const NFT := 3  # at most this many a frame
const FFT := 18  # per Fort-class: FT_* below
# A frame: the pilot's PF floats, then the BETA count and NB x BF, then the Fort-class count and NFT x FFT.
const P_T := 0
const P_POS := 1  # the machine as drawn (world), 3
const P_ROT := 4  # its rotation, a quaternion (x, y, z, w)
const P_PILOT := 8  # the pilot (world), 3: the machine's spot in it, or the pod / on foot
const P_VEL := 11
const P_STANCE := 14
const P_THROTTLE := 15
const P_HAF := 16
const P_FLAGS := 17
const P_PHASE := 18  # 0 mech, 1 pod, 2 foot
const P_LATCHED := 19
const P_BROKEN := 20
const P_HP := 21
const P_AIM := 22  # 2
const P_THRUST := 24  # 3
const P_FALL := 27
const PF := 28
const B_N := PF  # the BETA in this frame (-1: not scanned this frame)
const B0 := PF + 1
const FT_N := B0 + NB * BF  # the Fort-class in this frame (every sample, not only the BETA's turns)
const FT0 := FT_N + 1
const FS := FT0 + NFT * FFT  # 364
# A Fort-class's floats: its net_id first (FT0 + i x FFT + 0)
const FT_POS := 1  # the node's position (world, the slump's sink in it), 3
const FT_ROT := 4  # its rotation (euler: the yaw, the slump's roll), 3
const FT_CYC := 7  # its two cycles: a + b x 32
const FT_UA := 8
const FT_UB := 9
const FT_KB := 10
const FT_BITS := 11  # severed (bit per leg) and FTB_*
const FT_TIP := 12  # the stinger's point (world), 3
const FT_DIR := 15  # its way, 3
const FTB_CORD := 256  # the cord is out
const FTB_ON := 512  # its target or victim is this pilot
const FTB_DOWN := 1024
const FTB_DEAD := 2048
# P_FLAGS bits
const F_GROUND := 1
const F_FALLEN := 2
const F_LETHAL := 4
const F_FIRE := 8
const F_PINTLE := 16
const F_ALIVE := 32
const F_DOWNED := 64
const F_PINNED := 128
const F_JET := 256
const F_SLIDE := 512  # braced and skidding on its feet (MechModel.sliding)
# A BETA's flags (BF's 6th): the swarm's own (Swarm.F_*: latched, swinging, in the air, winding
# up, prey, down: 1..32) and the recorder's
const F_DEAD := 64  # died (in the last DEAD_KEEP s): where it died
const F_SWING_SHIFT := 8  # bits 8-20: a Grappler-class's attack (Swarm.swing_code), 0 if it isn't swinging
const F_BLASTED := 128  # ...in a blast (Swarm.CAUSE_BLAST: a self-destruct, a shell, a bomb)
const FALLS := MechModel.FALL_KINDS  # (append only: the old recordings' codes)
const PHASES := ["mech", "pod", "foot"]
# The shared event rings: beams, explosions, self-destructs (each its own: see the top).
const EV_N := 256  # beams
const EV_BOOM_N := 160  # explosions
const EV_SD_N := 16  # self-destructs
const EV := 9  # t, kind, a (3), b (3: a beam's target; x: an explosion's size; a self-destruct's radius, slot, size), n (a self-destruct: its clingers)
const EV_BOOM := 0
const EV_BEAM := 1
const EV_SD := 2
const KILL_N := 256  # the BETA deaths: t, id, kind, x, y, z, cause
const KF := 7
const RADIO_N := 48

static var inst: FlightRecorder

var m  # main.gd
var tracks: Array = []  # Track
var clips: Array = []  # Clip, in the order they froze
var no_clip := {}  # slot -> true: no footage is kept of this death (PodPistol; another machine's: its fx)
var _wing_n := -1
var _ev := PackedFloat32Array()  # the three rings one after another (EV_BOOM's, EV_BEAM's, EV_SD's)
const _EV_BASE := [0, EV_BOOM_N, EV_BOOM_N + EV_N]  # (by kind)
const _EV_SIZE := [EV_BOOM_N, EV_N, EV_SD_N]
var _ev_head := PackedInt32Array([0, 0, 0])
var _ev_count := PackedInt32Array([0, 0, 0])
var _kills := PackedFloat32Array()
var _k_head := 0
var _k_count := 0
var _radio: Array = []  # [mission t, speaker, id, text, stream]
var _rr := 0  # round-robin cursor
var view: FlightReplay = null  # the clip on screen
var _over: Control  # the KIA notices (and the debrief's buttons)
var _notices: Array = []  # [Clip, shown until (mission t)]
var _buttons: Array = []  # [Button, Clip]
var _debrief_up := false
var _clock := 0.0
# --prof
var _prof := "--prof" in OS.get_cmdline_user_args()
var _pf_us := 0
var _pf_n := 0
var _pf_worst := 0
var _pf_beta := 0
var _pf_t := 0.0
var _pf_ticks := 0
var _pf_frames := 0
var _ticks := 0
var _pf_scans := 0
var _pf_scan_us := 0
# tests
var _log := Game.automated() or "--prof" in OS.get_cmdline_user_args() or "--recorderlog" in OS.get_cmdline_user_args()
var test := "--recorder-test" in OS.get_cmdline_user_args() or "--wingdeath-test" in OS.get_cmdline_user_args()
var _shots_dir := ""
var _shots_slot := -1
var _test_log: Array = []  # results lines
var _test_fail := 0
var _test_q: Array = []  # clips still to be played through headless
var _test_played := 0
var _test_deaths := {}  # slot -> [cause at death, mission t]
var _test_debrief := false
var _test_want := 0  # --recorder-test=N: done (the verdict, quit) once N clips have played
var _test_done := false


class Track:
	var who  # PilotMech, Wingman or RemotePilot
	var mine := false
	var slot := 0
	var cs := ""
	var buf := PackedFloat32Array()
	var head := 0
	var count := 0
	var next_t := 0.0
	var dead_t := -1.0
	var frozen := false
	var shots := 0
	var beta_turn := false
	var start_t := 0.0
	var skipped := false
	var busy := true  # BETA were round them at the last scan, or they're down / pinned / clung to
	var parts := false  # (a Wingman or PilotMech: its parts' integrity is here)
	var blast_t := -1.0  # their machine's self-destruct went off (mission t)
	var hot_t := -1.0  # their death began (a scripted end, a crash, a claw on them, down, clung to: mission t; -1 not)
	var killer_id := -1  # the BETA a story kill named (note_dying): framed as the killer whatever is nearer


class Clip:
	var slot := 0
	var cs := ""
	var label := ""
	var cause := ""
	var death_t := 0.0
	var n := 0
	var f := PackedFloat32Array()  # n frames, oldest first
	var events := PackedFloat32Array()  # beams, explosions and self-destructs in the window (EV each)
	var blast_t := -1.0  # their own machine's self-destruct (mission t; -1: none)
	var radio: Array = []  # [t, text, stream, id]: their own lines in the window
	var killer_id := -1  # a BETA's id in the frames (-1: none)
	var killer_kind := -1
	var killer_fort := -1  # a Fort-class's net_id in the frames (-1: none): what a FORT-CLASS death frames
	var laser_from := Vector3.INF  # the beam that burnt them came from here
	var livery := {}
	var number := 4
	var style := ""
	var look := {}
	var others := {}  # slot -> {f: their frames (same layout), n, livery, number, style}: the wingmates who were near
	var mine := false
	var seen := false
	var fell_in_mech := true  # dead in the machine (the wreck), not in a pod / on foot
	var unavailable := ""  # why there's no footage ("": there is)
	var impact := false  # flown into something (COLLISION / CRASH / a STRIKE): no BETA killer, the wall in the frame
	var solids: Array = []  # [AABB, building?]: what stood round the death (world space), drawn in the replay
	var fatal_t := -1.0  # when the death began (a laser's burn, the claw, the dive in): before death_t; -1 unknown

	func t_of(i: int) -> float:
		return f[i * FS + P_T]

	## Seconds of footage (0 for a clip without frames: `unavailable`, resolved by the after-action; t_of has no frame to read there).
	func span() -> float:
		return t_of(n - 1) - t_of(0) if n > 0 else 0.0


func setup(main) -> void:
	m = main
	inst = self
	name = "FlightRecorder"
	Net.fx.connect(_on_fx)
	process_priority = 60
	_ev.resize((EV_BOOM_N + EV_N + EV_SD_N) * EV)
	_kills.resize(KILL_N * KF)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--recorder-shots="):
			_shots_dir = a.substr(17)
			DirAccess.make_dir_recursive_absolute(_shots_dir)
		elif a.begins_with("--recorder-slot="):
			_shots_slot = int(a.substr(16))
		elif a.begins_with("--recorder-test="):
			test = true
			_test_want = int(a.substr(16))
	if m.radio != null:
		m.radio.line_started.connect(func(_sp) -> void:
			if not m.radio.current.is_empty():
				_on_line(m.radio.current))
		m.radio.over_started.connect(func(_sp, _tx) -> void:
			var lo = m.radio.get("last_over")
			if lo is Array and not (lo as Array).is_empty():
				_on_line(lo))
	_over = Control.new()
	_over.name = "FlightRecorderOver"
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	m.hud.add_child(_over)


func _exit_tree() -> void:
	if test and not _test_done and m != null:
		test_verdict()  # (the mission quit first: --quit)
	if inst == self:
		inst = null


# --- recording ---

## A beam or an explosion on this machine (LaserNet.beam, Bombing.explosion): kind EV_BOOM (b.x
## its size) or EV_BEAM (a the site, b the target); EV_SD: note_sd.
static func note(kind: int, a: Vector3, b: Vector3, n := 0.0) -> void:
	if inst == null or inst.m == null or inst._ev.is_empty():
		return
	var r := inst
	var o: int = (int(_EV_BASE[kind]) + r._ev_head[kind]) * EV
	var e := r._ev
	e[o] = r.m.mission_t
	e[o + 1] = kind
	e[o + 2] = a.x
	e[o + 3] = a.y
	e[o + 4] = a.z
	e[o + 5] = b.x
	e[o + 6] = b.y
	e[o + 7] = b.z
	e[o + 8] = n
	r._ev_head[kind] = (r._ev_head[kind] + 1) % int(_EV_SIZE[kind])
	r._ev_count[kind] = mini(r._ev_count[kind] + 1, int(_EV_SIZE[kind]))


## A TSF's self-destruct went off (TsfDebris.on_blast, every machine): at `at`, `slot`'s machine,
## killing every BETA within `radius`. Its own event (with the Tank-class on its hull that moment),
## and that pilot's recording carries on TAIL_S past it.
static func note_sd(at: Vector3, radius: float, slot: int, size: float) -> void:
	if inst == null or inst.m == null:
		return
	var clingers := 0
	for tr: Track in inst.tracks:
		if tr.slot == slot and is_instance_valid(tr.who):
			tr.blast_t = inst.m.mission_t
			clingers = int(tr.who.latched)
	note(EV_SD, at, Vector3(radius, slot, size), clingers)
	if inst._log:
		LogBatch.out("FLIGHT RECORDER self-destruct: slot %d at %s (%.1f s), radius %d, %d Tank-class on the hull" % [slot, at.round(), inst.m.mission_t, radius, clingers])


## A BETA died (Swarm._die, every machine): its id, kind (Swarm.KIND_I), where, how (Swarm.CAUSE_*).
static func note_kill(id: int, kind: int, at: Vector3, how: int) -> void:
	if inst == null or inst.m == null:
		return
	var r := inst
	var o := r._k_head * KF
	r._kills[o] = r.m.mission_t
	r._kills[o + 1] = id
	r._kills[o + 2] = kind
	r._kills[o + 3] = at.x
	r._kills[o + 4] = at.y
	r._kills[o + 5] = at.z
	r._kills[o + 6] = how
	r._k_head = (r._k_head + 1) % KILL_N
	r._k_count = mini(r._k_count + 1, KILL_N)


func _on_line(line: Array) -> void:
	if line.size() < 3:
		return
	_radio.append([m.mission_t, String(line[1]), String(line[0]), String(line[2]), line[5] if line.size() > 5 else null])
	if _radio.size() > RADIO_N:
		_radio.pop_front()


## The pilots this machine has: you and Game.wing (AI wingmen, other humans, a client's puppets).
func _sync() -> void:
	var want: Array = [m.player]
	for w in Game.wing:
		if w != null and is_instance_valid(w) and w.get("model") != null:
			want.append(w)
	var keep: Array = []
	for tr in tracks:
		if is_instance_valid(tr.who) and want.has(tr.who):
			keep.append(tr)
	for w in want:
		var have := false
		for tr in keep:
			if tr.who == w:
				have = true
				break
		if have:
			continue
		var tr := Track.new()
		tr.who = w
		tr.mine = w == m.player
		tr.slot = Net.my_slot if tr.mine else int(w.get("slot")) if w.get("slot") != null else 0
		tr.cs = String(w.get("callsign")) if w.get("callsign") != null else "%02d" % tr.slot
		tr.parts = w.get("parts") is Dictionary
		tr.buf.resize(FRAMES * FS)  # (the one allocation: the frames are written in place)
		tr.next_t = m.mission_t + randf() * STEP
		tr.start_t = m.mission_t
		keep.append(tr)
	tracks = keep
	_wing_n = Game.wing.size()


func _model_of(tr: Track) -> MechModel:
	return m.player_model if tr.mine else tr.who.get("model")


## Each physics tick (main.gd): one pilot's turn (round robin), sampled if it's due; every
## CHECK_EVERY ticks the deaths are looked for and the dead past their tail frozen.
const CHECK_EVERY := 6
const FAST_V := 55.0  # m/s (~200 km/h): sampled at HZ like a fight
const MAX_RATE := 40.0  # samples a second, all the pilots together (FIREFLIES' eight in a fight: 5 Hz each)
var _budget := 0.0


func tick() -> void:
	if m == null or m.player == null:
		return
	var t0 := Time.get_ticks_usec() if _prof else 0
	if Game.wing.size() != _wing_n or tracks.is_empty():
		_sync()
	var now: float = m.mission_t
	_ticks += 1
	# (your own death caught the tick it happens, and that frame sampled now: at 190 m/s a tenth of a second
	# late is 19 m past the house you flew into)
	for tr: Track in tracks:
		if tr.mine and not tr.frozen and tr.dead_t < 0.0 and is_instance_valid(tr.who) and not tr.who.alive and now - tr.start_t >= 2.0 \
				and String(tr.who.cause) != "SKIPPED":
			tr.dead_t = now
			tr.next_t = now
			if test:
				_test_deaths[tr.slot] = [String(tr.who.cause), now]
	if _ticks % CHECK_EVERY == 0:
		for tr: Track in tracks:
			if tr.frozen or not is_instance_valid(tr.who):
				continue
			if tr.dead_t < 0.0 and not tr.who.alive:
				tr.dead_t = now
				if String(tr.who.cause) == "SKIPPED" or now - tr.start_t < 2.0:
					tr.frozen = true  # (written off before anything was seen: a debug scene's dead, a slot empty from the start)
					tr.skipped = true
					continue
				if test:
					_test_deaths[tr.slot] = [String(tr.who.cause), now]
			if tr.dead_t >= 0.0 and now >= _tail_end(tr):
				_freeze(tr)
	_budget = minf(_budget + MAX_RATE / Engine.physics_ticks_per_second, 2.0)
	# A death under way (a scripted end, a crash, a claw on them, down or clung to, dying): every HZ step, the BETA
	# round them each time, outside the shared budget (the Developer 2026-10-21, note 15: "janky and not representative
	# of what happened": shared out, a dying pilot was sampled ~4 Hz and their BETA ~2 Hz, the blow lerped away).
	var hot_n := 0
	for tr: Track in tracks:
		if tr.frozen or not is_instance_valid(tr.who):
			continue
		var hot := tr.dead_t >= 0.0 or _dying_now(tr)
		if not hot:
			continue
		if tr.hot_t < 0.0 and tr.dead_t < 0.0 and _scripted_end(tr.who, false):
			tr.hot_t = now
		if now >= tr.next_t:
			tr.next_t = now + STEP
			tr.beta_turn = false  # (_sample flips it: scanned)
			_sample(tr, now)
			hot_n += 1
	if _prof:
		_pf_n += hot_n
	var due: Track = null
	for i in (tracks.size() if _budget >= 1.0 else 0):  # (the next one round that's due: mostly the first looked at)
		var tr: Track = tracks[(_rr + i) % tracks.size()]
		if not tr.frozen and now >= tr.next_t:
			due = tr
			_rr = (_rr + i + 1) % tracks.size()
			break
	if due != null and is_instance_valid(due.who):
		_budget -= 1.0
		# In the thick of it (BETA round them, down, clingers on, dying): HZ; quiet: a quarter of it.
		# (and flying fast: 0.4 s apart is 75 m at NOE speed, the moment it hit something lerped away)
		var fast: bool = is_instance_valid(due.who) and (due.who.vel as Vector3).length_squared() > FAST_V * FAST_V
		due.next_t = now + (STEP if due.busy or due.dead_t >= 0.0 or fast else STEP * 4.0)
		_sample(due, now)
	if _prof:
		var us := Time.get_ticks_usec() - t0
		_pf_us += us
		_pf_n += 1 if due != null else 0
		_pf_ticks += 1
		_pf_worst = maxi(_pf_worst, us)


## Is this pilot's death under way? Down, pinned, clung to, a story kill named on them (note_dying), or a scripted
## end begun (_scripted_end).
func _dying_now(tr: Track) -> bool:
	var w = tr.who
	if not w.alive:
		return true
	if tr.hot_t >= 0.0 or w.downed or w.pinned or int(w.latched) > 0:
		return true
	return _scripted_end(w)


## A Wingman's scripted end begun: the laser's scream, a story death's last line (_end_t), the dive in (_crash_t);
## sd: or its self-destruct counting down (_sd_t: it can still be stood down, so not a fatal moment).
static func _scripted_end(w, sd := true) -> bool:
	if not (w is Wingman):
		return false
	return w._end_t >= 0.0 or w._crash_t >= 0.0 or (sd and w._sd_t > 0.0)


## A story kill under way on `slot` (DeathCam: the gallop's Destroyer-class, the claw's Grappler-class, the blind side):
## from now the recording is at its full rate, and `killer_id` (a swarm id, -1 none) is the one that kills them.
static func note_dying(slot: int, killer_id := -1) -> void:
	if inst == null or inst.m == null:
		return
	for tr: Track in inst.tracks:
		if tr.slot == slot and not tr.frozen and tr.dead_t < 0.0:
			if tr.hot_t < 0.0:
				tr.hot_t = inst.m.mission_t
			if killer_id >= 0:
				tr.killer_id = killer_id


## When a dead pilot's recording stops: TAIL_S past the death, or past their machine's
## self-destruct (waiting up to BLAST_WAIT for a SELF-DESTRUCT's blast that hasn't come yet).
func _tail_end(tr: Track) -> float:
	var until := tr.dead_t + TAIL_S
	if tr.blast_t >= tr.dead_t - 1.0:
		until = maxf(until, tr.blast_t + TAIL_S)
	elif String(tr.who.cause) == "SELF-DESTRUCT":
		until = tr.dead_t + BLAST_WAIT + TAIL_S  # (its blast's event not here yet)
	return until


func _sample(tr: Track, now: float) -> void:
	var w = tr.who
	var mdl := _model_of(tr)
	if mdl == null or not mdl.is_inside_tree():
		return
	var b := tr.buf
	var o := tr.head * FS
	var org: Vector3 = Game.origin
	var gx := mdl.global_transform
	var q := gx.basis.get_rotation_quaternion()
	b[o + P_T] = now
	b[o + P_POS] = gx.origin.x + org.x
	b[o + P_POS + 1] = gx.origin.y + org.y
	b[o + P_POS + 2] = gx.origin.z + org.z
	b[o + P_ROT] = q.x
	b[o + P_ROT + 1] = q.y
	b[o + P_ROT + 2] = q.z
	b[o + P_ROT + 3] = q.w
	var pp: Vector3 = w.pos
	b[o + P_PILOT] = pp.x
	b[o + P_PILOT + 1] = pp.y
	b[o + P_PILOT + 2] = pp.z
	var v: Vector3 = w.vel
	b[o + P_VEL] = v.x
	b[o + P_VEL + 1] = v.y
	b[o + P_VEL + 2] = v.z
	b[o + P_STANCE] = mdl.stance
	b[o + P_THROTTLE] = mdl.throttle
	b[o + P_HAF] = mdl.haf
	var fl := 0
	if mdl.grounded:
		fl |= F_GROUND
	if mdl.fallen:
		fl |= F_FALLEN
	if mdl.down_lethal:
		fl |= F_LETHAL
	if mdl.shots != tr.shots:
		fl |= F_FIRE
		tr.shots = mdl.shots
	if mdl.pintles_out:
		fl |= F_PINTLE
	if w.alive:
		fl |= F_ALIVE
	if w.downed:
		fl |= F_DOWNED
	if w.pinned:
		fl |= F_PINNED
	var th: Vector3 = mdl.thrust_dir
	if th.length_squared() > 0.01:
		fl |= F_JET
	if mdl.sliding:
		fl |= F_SLIDE
	b[o + P_FLAGS] = fl
	b[o + P_PHASE] = PHASES.find(String(w.phase))
	b[o + P_LATCHED] = int(w.latched)
	b[o + P_BROKEN] = mdl.broken
	if tr.parts:
		var s := 0.0
		var pd: Dictionary = w.parts
		for pk in pd:
			s += pd[pk]
		b[o + P_HP] = s / (w.part_total() if w is PilotMech else _part_sum)  # (a player's machine: its own armour, TSF STATS)
	else:
		b[o + P_HP] = 1.0 - 0.1 * float(_bits(mdl.broken))
	var aim: Vector2 = mdl.aim
	b[o + P_AIM] = aim.x
	b[o + P_AIM + 1] = aim.y
	b[o + P_THRUST] = th.x
	b[o + P_THRUST + 1] = th.y
	b[o + P_THRUST + 2] = th.z
	b[o + P_FALL] = FALLS.find(mdl.fall_kind)
	var nft := _scan_forts(b, o, Vector3(b[o + P_POS], b[o + P_POS + 1], b[o + P_POS + 2]) if String(w.phase) == "mech" else pp, w)
	b[o + FT_N] = nft
	# The BETA round them, every other sample (B_N -1 between: the replay interpolates across).
	tr.beta_turn = not tr.beta_turn
	if tr.beta_turn or tr.dead_t >= 0.0:
		var tb := Time.get_ticks_usec() if _prof else 0
		var me := Vector3(b[o + P_POS], b[o + P_POS + 1], b[o + P_POS + 2])
		var nb := _scan_all(b, o, me if String(w.phase) == "mech" else pp, now)
		b[o + B_N] = nb
		tr.busy = nb > 0 or nft > 0 or (fl & (F_DOWNED | F_PINNED | F_FALLEN)) != 0 or int(w.latched) > 0
		if _prof:
			_pf_beta += nb
			_pf_scans += 1
			_pf_scan_us += Time.get_ticks_usec() - tb
	else:
		b[o + B_N] = -1
	tr.head = (tr.head + 1) % FRAMES
	tr.count = mini(tr.count + 1, FRAMES)


var _part_sum := 0.0  # PilotMech.PART_MAX summed


static func _bits(x: int) -> int:
	var n := 0
	while x != 0:
		n += x & 1
		x >>= 1
	return n


func _ready() -> void:
	for k in PilotMech.PART_MAX:
		_part_sum += float(PilotMech.PART_MAX[k])


## The nearest BETA round `at` off the swarm's 32 m grid (host: its persistent cells; client: the
## cells rebuilt from the snapshots each tick), ring by ring outwards until NB or NEAR_R. The last
## NB_BIG places are kept for a Grappler or a Destroyer. Returns the count written.
static var _offs := PackedInt32Array()


## The grid cells (dx, dz pairs round the pilot's own) that can hold a BETA within NEAR_R of a
## point anywhere in that cell, nearest first (made once).
static func _offsets() -> PackedInt32Array:
	if not _offs.is_empty():
		return _offs
	var cells: Array = []
	var rr := ceili(NEAR_R / 32.0) + 1
	for dz in range(-rr, rr + 1):
		for dx in range(-rr, rr + 1):
			var mx := maxf(absf(dx) - 1.0, 0.0) * 32.0
			var mz := maxf(absf(dz) - 1.0, 0.0) * 32.0
			if mx * mx + mz * mz < NEAR_R * NEAR_R:
				cells.append(Vector3i(dx, dz, dx * dx + dz * dz))
	cells.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.z < b.z)
	for cl in cells:
		_offs.append(cl.x)
		_offs.append(cl.y)
	return _offs


## The BETA round `at` for a sample: the dead of the last DEAD_KEEP s near it (NB_DEAD at most,
## the newest first), then the living (_scan_beta) in the places left. Returns the count.
func _scan_all(b: PackedFloat32Array, o: int, at: Vector3, now: float) -> int:
	var nd := 0
	var w := o + B0
	var r2 := NEAR_R * NEAR_R
	for k in _k_count:
		if nd >= NB_DEAD:
			break
		var e := ((_k_head - 1 - k + KILL_N * 2) % KILL_N) * KF
		if _kills[e] < now - DEAD_KEEP:
			break  # (newest first: the rest are older)
		var ex := _kills[e + 3] - at.x
		var ez := _kills[e + 5] - at.z
		if ex * ex + ez * ez > r2:
			continue
		b[w] = _kills[e + 2]
		b[w + 1] = _kills[e + 3]
		b[w + 2] = _kills[e + 4]
		b[w + 3] = _kills[e + 5]
		b[w + 4] = 0.0
		b[w + 5] = F_DEAD | (F_BLASTED if int(_kills[e + 6]) == Swarm.CAUSE_BLAST else 0)
		b[w + 6] = _kills[e + 1]
		w += BF
		nd += 1
	return nd + _scan_beta(b, o + nd * BF, at, NB - nd)


func _scan_beta(b: PackedFloat32Array, o: int, at: Vector3, cap := NB) -> int:
	var sw = Game.swarm
	if sw == null:
		return 0
	var grid: Dictionary = sw._grid
	if grid.is_empty() or (sw._active.is_empty() if sw.authority else sw._plist.is_empty()):
		return 0  # (nothing broken off the herds anywhere: nothing close)
	var ki: PackedByteArray = sw._ki
	var flg: PackedByteArray = sw._fl
	# (THE BETA STORE: a BETA's row by its id, straight from the store's arrays; the grid's cells still list records)
	var alv: PackedByteArray = sw._alive
	var pos: PackedVector3Array = sw._pos
	var yaws: PackedFloat32Array = sw._yaw
	var cx := floori(at.x / 32.0)
	var cz := floori(at.z / 32.0)
	var r2 := NEAR_R * NEAR_R
	var n := 0
	var small := 0
	var w := o + B0
	var offs := _offsets()
	var i := 0
	while i < offs.size() and n < cap:
		var cell = grid.get(Vector2i(cx + offs[i], cz + offs[i + 1]))
		i += 2
		if cell == null:
			continue
		for c: Dictionary in cell:
			var id: int = c["id"]
			if alv[id] == 0:
				continue
			var p: Vector3 = pos[id]
			var ex := p.x - at.x
			var ez := p.z - at.z
			if ex * ex + ez * ez > r2:
				continue
			var k := int(ki[id]) if id < ki.size() else 0
			var big := k == Swarm.K_GRAPPLER or k == Swarm.K_DESTROYER
			if not big and small >= cap - NB_BIG:
				continue
			if n >= cap:
				break
			if not big:
				small += 1
			b[w] = k
			b[w + 1] = p.x
			b[w + 2] = p.y
			b[w + 3] = p.z
			b[w + 4] = yaws[id]
			# (a Grappler-class mid-attack: which blow, which club, how far into it (Swarm.swing_code), so the
			# replay draws the swipe / slam as it came: the Developer 2026-10-23 #9, "you don't see grappler class
			# attacks on the playback")
			b[w + 5] = (int(flg[id]) if id < flg.size() else 0) | ((Swarm.swing_code(c) << 8) if big and k == Swarm.K_GRAPPLER else 0)
			b[w + 6] = id
			w += BF
			n += 1
	return n


## The Fort-class round `at` for a sample (FORT_R, flat): as drawn, written in place. More than NFT: the nearest,
## one on this pilot first. Returns the count.
func _scan_forts(b: PackedFloat32Array, o: int, at: Vector3, who) -> int:
	var n := 0
	var r2 := FORT_R * FORT_R
	for fc: FortClass in FortClass.all:
		if fc.submerged or fc.vat.is_empty():
			continue
		var p := fc.position
		var d2 := (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z)
		if d2 > r2:
			continue
		var on: bool = fc.target == who or fc.victim == who
		var i := n
		if n < NFT:
			n += 1
		else:
			i = _fort_place(b, o, at, d2, on)
			if i < 0:
				continue
		var e := o + FT0 + i * FFT
		var r := fc.rotation
		b[e] = fc.net_id
		b[e + FT_POS] = p.x
		b[e + FT_POS + 1] = p.y
		b[e + FT_POS + 2] = p.z
		b[e + FT_ROT] = r.x
		b[e + FT_ROT + 1] = r.y
		b[e + FT_ROT + 2] = r.z
		b[e + FT_CYC] = fc._ca + fc._cb * 32
		b[e + FT_UA] = fc._ua
		b[e + FT_UB] = fc._ub
		b[e + FT_KB] = fc._kb
		b[e + FT_BITS] = fc.severed | (FTB_CORD if fc.tent.visible else 0) | (FTB_ON if on else 0) | (FTB_DOWN if fc.down else 0) | (FTB_DEAD if fc.dead else 0)
		b[e + FT_TIP] = fc.tip.x
		b[e + FT_TIP + 1] = fc.tip.y
		b[e + FT_TIP + 2] = fc.tip.z
		b[e + FT_DIR] = fc.tip_dir.x
		b[e + FT_DIR + 1] = fc.tip_dir.y
		b[e + FT_DIR + 2] = fc.tip_dir.z
	return n


## All NFT places taken: the one a Fort-class d2 off (`on`: on this pilot) takes, the farthest that isn't on this pilot
## and is farther than it (-1: none).
func _fort_place(b: PackedFloat32Array, o: int, at: Vector3, d2: float, on: bool) -> int:
	var best := -1
	var far := -1.0 if on else d2
	for i in NFT:
		var e := o + FT0 + i * FFT
		if (int(b[e + FT_BITS]) & FTB_ON) != 0:
			continue
		var ex := b[e + FT_POS] - at.x
		var ez := b[e + FT_POS + 2] - at.z
		var d := ex * ex + ez * ez
		if d > far:
			far = d
			best = i
	return best


func _on_fx(kind: String, a: Vector3, _b: Vector3) -> void:
	if kind == "nofoot":  # (PodPistol.FX)
		no_clip[int(a.x)] = true


# --- freezing ---

func _freeze(tr: Track) -> void:
	tr.frozen = true
	if tr.count < 2:
		return
	var fz0 := Time.get_ticks_usec()
	var w = tr.who
	var c := Clip.new()
	c.slot = tr.slot
	c.cs = tr.cs
	c.mine = tr.mine
	c.cause = String(w.cause) if String(w.cause) != "" else "KIA"
	c.death_t = tr.dead_t
	c.fatal_t = tr.hot_t if tr.hot_t >= 0.0 and tr.hot_t <= tr.dead_t else -1.0
	if tr.blast_t >= tr.dead_t - 1.0:
		c.blast_t = tr.blast_t
		if c.cause == "SELF-DESTRUCT":
			c.death_t = tr.blast_t  # (the blast is the death: the KIA was seen a tick or two after it, or ahead of its event)
	c.label = m.hud.callsign(c.slot).strip_edges() if m.hud != null else tr.cs
	if not tr.mine and _resolved(tr.slot):
		c.unavailable = "LOST AFTER YOUR SIGNAL WENT DARK"
		clips.append(c)
		if _log:
			LogBatch.out("FLIGHT RECORDER %s (slot %d): %s at %.1f s, resolved by the after-action: recording unavailable" % [c.label, c.slot, c.cause, c.death_t])
		if test:
			_test_q.append(c)
		return
	if no_clip.has(tr.slot):
		c.unavailable = "NO DATALINK FOOTAGE"
		clips.append(c)
		if test:
			_test_q.append(c)
		return
	c.n = tr.count
	c.f = _ordered(tr)
	var mdl := _model_of(tr)
	if mdl != null:
		c.livery = mdl.livery.duplicate(true)
		c.number = mdl.number
		c.style = mdl.style_id()
	c.look = PilotFigure.look_of(w)
	# Did they die in the machine? (the frame nearest the death)
	var di := _frame_at(c, c.death_t)
	c.fell_in_mech = int(c.f[di * FS + P_PHASE]) <= 0
	c.impact = is_impact(c.cause)
	if c.impact:
		_grab_solids(c, Vector3(c.f[di * FS + P_POS], c.f[di * FS + P_POS + 1], c.f[di * FS + P_POS + 2]))
	# The wingmates who were near: their own frames over the same seconds (their rings hold them
	# still) and what it takes to build their machines.
	for ot: Track in tracks:
		if ot == tr or ot.count < 2 or not is_instance_valid(ot.who):
			continue
		var om := _model_of(ot)
		if om == null:
			continue
		var of := _ordered(ot)
		var near := false
		var oi := 0
		for i in range(0, c.n, 4):
			var o := i * FS
			while oi + 1 < ot.count and of[(oi + 1) * FS + P_T] <= c.f[o + P_T]:
				oi += 1
			var p := Vector3(c.f[o + P_POS], c.f[o + P_POS + 1], c.f[o + P_POS + 2])
			if Vector3(of[oi * FS + P_POS], of[oi * FS + P_POS + 1], of[oi * FS + P_POS + 2]).distance_squared_to(p) < OTHERS_R * OTHERS_R:
				near = true
				break
		if near:
			c.others[ot.slot] = {"f": of, "n": ot.count, "livery": om.livery.duplicate(true), "number": om.number, "style": om.style_id()}
	# The beams, explosions and self-destructs in the window, near them.
	var t0 := c.t_of(0) - 0.5
	var at := Vector3(c.f[di * FS + P_POS], c.f[di * FS + P_POS + 1], c.f[di * FS + P_POS + 2])
	var ev := _ev
	for kind in 3:
		var rn: int = _EV_SIZE[kind]
		for k in _ev_count[kind]:
			var e: int = (int(_EV_BASE[kind]) + (_ev_head[kind] - 1 - k + rn * 2) % rn) * EV
			var et := ev[e]
			if et < t0:
				break  # (newest first: the rest are older)
			var beam := int(ev[e + 1]) == EV_BEAM
			var a := Vector3(ev[e + 2], ev[e + 3], ev[e + 4])
			var bb := Vector3(ev[e + 5], ev[e + 6], ev[e + 7])
			var own := int(ev[e + 1]) == EV_SD and int(ev[e + 6]) == c.slot
			if own or (bb if beam else a).distance_to(at) < (250.0 if beam else 600.0):
				c.events.append_array(ev.slice(e, e + EV))

	# Their own words in it.
	for r in _radio:
		if float(r[0]) >= t0 - 1.0 and _speaks_for(String(r[1]), c):
			c.radio.append([float(r[0]), String(r[3]), r[4], String(r[2])])
	_pick_killer(c, tr.killer_id)
	if _static(c):
		c.unavailable = "NO DATALINK FOOTAGE"
	clips.append(c)
	if _log:  # (tests and helpers' runs: a print can cost a player's frame milliseconds)
		LogBatch.out("FLIGHT RECORDER %s (slot %d) froze in %.2f ms: %s at %.1f s, %d frames (%.1f s), %d BETA at the end, killer %s, %d wingmates near, %d events, %d radio lines%s" % [
			c.label, c.slot, (Time.get_ticks_usec() - fz0) / 1000.0, c.cause, c.death_t, c.n, c.t_of(c.n - 1) - c.t_of(0), maxi(int(c.f[di * FS + B_N]), int(c.f[maxi(di - 1, 0) * FS + B_N])),
			("Fort-class #%d" % c.killer_fort) if c.killer_fort >= 0 else ("%s #%d" % [Swarm.KIND_I.find_key(c.killer_kind), c.killer_id]) if c.killer_id >= 0 else ("laser at %s" % str(c.laser_from.round()) if c.laser_from != Vector3.INF else "none"),
			c.others.size(), c.events.size() / EV, c.radio.size(), (": last words \"%s\"" % String(c.radio.back()[1])) if not c.radio.is_empty() else ""])
		if c.unavailable != "":
			LogBatch.out("FLIGHT RECORDER %s: a static clip (no movement, no BETA, no events): recording unavailable" % c.label)
		if c.impact:
			var dp := Vector3(c.f[di * FS + P_POS], c.f[di * FS + P_POS + 1], c.f[di * FS + P_POS + 2])
			var gap := c.t_of(di) - c.t_of(maxi(di - 1, 0))
			var wall := INF
			for e in c.solids:
				var bx: AABB = e[0]
				var q := dp.clamp(bx.position, bx.end)
				wall = minf(wall, Vector2(q.x - dp.x, q.z - dp.z).length())
			var after := Vector3(c.f[(c.n - 1) * FS + P_POS], c.f[(c.n - 1) * FS + P_POS + 1], c.f[(c.n - 1) * FS + P_POS + 2])
			LogBatch.out("FLIGHT RECORDER %s IMPACT: %d solids round it, the death frame %.2f s after the one before, %.1f m from the nearest wall, the wreck %.0f m on by the clip's end" % [
				c.label, c.solids.size(), gap, wall, Vector2(after.x - dp.x, after.z - dp.z).length()])
	if not c.mine and c.unavailable == "":
		_notices.append([c, m.mission_t + 9.0])
		if _notices.size() > 3:
			_notices.pop_front()
	if test:
		_test_q.append(c)
	if _shots_dir != "" and view == null and c.unavailable == "" and (_shots_slot < 0 and not c.mine or _shots_slot == c.slot):
		open_clip(c, true)


## Was this slot's death the after-action's roll (a KIA in its resolution), not a fight? (Every
## machine has the resolution before the deaths: the host's sortie_ev comes first.)
func _resolved(slot: int) -> bool:
	var aa = m.get("after_action")
	if aa == null:
		return false
	for f in aa.res.get("fates", []):
		if int(f["slot"]) == slot and bool(f["kia"]):
			return true
	return false


## Nothing to watch: the pilot (machine and body) never moved more than a few metres, no BETA in
## any frame, no beam or blast in the window.
static func _static(c: Clip) -> bool:
	if c.n < 2:
		return true
	if not c.events.is_empty():
		return false
	var p0 := Vector3(c.f[P_POS], c.f[P_POS + 1], c.f[P_POS + 2])
	var q0 := Vector3(c.f[P_PILOT], c.f[P_PILOT + 1], c.f[P_PILOT + 2])
	for i in c.n:
		var o := i * FS
		if int(c.f[o + B_N]) > 0 or int(c.f[o + FT_N]) > 0:
			return false
		if Vector3(c.f[o + P_POS], c.f[o + P_POS + 1], c.f[o + P_POS + 2]).distance_squared_to(p0) > 9.0:
			return false
		if Vector3(c.f[o + P_PILOT], c.f[o + P_PILOT + 1], c.f[o + P_PILOT + 2]).distance_squared_to(q0) > 9.0:
			return false
	return true


## A track's ring, oldest first (one copy).
static func _ordered(tr: Track) -> PackedFloat32Array:
	var start := (tr.head - tr.count + FRAMES) % FRAMES
	if start + tr.count <= FRAMES:
		return tr.buf.slice(start * FS, (start + tr.count) * FS)
	var f := tr.buf.slice(start * FS, FRAMES * FS)
	f.append_array(tr.buf.slice(0, tr.head * FS))
	return f


## Is this radio speaker the pilot (their callsign, the story's S<slot>, 0<slot>; you: ME)?
static func _speaks_for(sp: String, c: Clip) -> bool:
	if sp == c.cs or sp == "%02d" % c.slot or sp == "S%d" % c.slot:
		return true
	return c.mine and sp == "ME"


static func _frame_at(c: Clip, t: float) -> int:
	var best := 0
	for i in c.n:
		if c.t_of(i) <= t:
			best = i
	return best


## (Matched with String.contains against the clip's cause: the DeathCause labels CRUSHED: GRAPPLER-CLASS / DESTROYER-CLASS,
## DEVOURED: TANK-CLASS / SOLDIER-CLASS and CRASHED INTO THE HERD land on their kind; kinds 0 Tank, 1 Soldier, 2 Grappler, 3 Destroyer.)
const _CAUSE_KINDS := {"DESTROYER": [3], "TRAMPLED": [3], "GRAPPLER": [2], "TANK": [0], "SOLDIER": [1], "HERD": [0, 1, 2, 3],
	"BREACHED": [0, 1], "EATEN": [0, 1], "DEVOURED": [0, 1], "POD": [0, 1], "OVERRUN": [0, 1, 2, 3], "SWAMPED": [0, 1]}


## A death by flying into something (the Developer 2026-10-19, report #1: "the KIA camera didn't record
## my death correctly - I flew into a house"): a building, the ground, a prop. Its clip has no BETA killer
## (the nearest one used to be framed as one), carries the buildings and trees that stood round the death
## (the replay's world has none of its own: the machine died in mid-air), and the replay's camera frames
## the machine against what it hit.
## (Not the LASER STRIKE: a beam, not a wall. Counted as one, a lasered pilot's replay had no beam's source as the
## killer and blocks of the nearest houses drawn round a machine burnt out of the sky: the Developer 2026-10-21, note 15.)
static func is_impact(cause: String) -> bool:
	if cause.contains("LASER") or cause.contains("HERD"):
		return false  # (the herd is BETA: CRASHED INTO THE HERD has a killer to frame, not a wall)
	for k in ["COLLISION", "CRASH", "STRIKE"]:
		if cause.contains(k):
			return true
	return false


const SOLIDS_R := 170.0
const SOLIDS_MAX := 48


func _grab_solids(c: Clip, at: Vector3) -> void:
	var pr = m.get("props")
	if pr == null:
		return
	var near := []
	for box: AABB in pr.solids:
		var bc := box.get_center()
		var d := Vector2(bc.x - at.x, bc.z - at.z).length()
		if d < SOLIDS_R:
			near.append([d, box, true])
	# the breakables standing there (houses, barns, trees): the props' own grid, a few cells
	var g0: Vector2i = pr._cell(at - Vector3(SOLIDS_R, 0.0, SOLIDS_R))
	var g1: Vector2i = pr._cell(at + Vector3(SOLIDS_R, 0.0, SOLIDS_R))
	for cz in range(g0.y, g1.y + 1):
		for cx in range(g0.x, g1.x + 1):
			for id in pr._tree_grid.get(Vector2i(cx, cz), []):
				var box: AABB = pr.tree_solids[id]
				var bc := box.get_center()
				var d := Vector2(bc.x - at.x, bc.z - at.z).length()
				if d < SOLIDS_R:
					near.append([d, box, bool(pr.is_building(id))])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for e in near.slice(0, SOLIDS_MAX):
		c.solids.append([e[1], e[2]])


## Who did it: a beam aimed at them near the end (LASER), else the nearest BETA of the cause's
## kind (any kind: the nearest) in the frames round the death. Flown into something: nobody.
func _pick_killer(c: Clip, named := -1) -> void:
	if c.impact:
		return
	var di := _frame_at(c, c.death_t)
	if named >= 0:  # (a story kill: the one the story sent, if the frames have it)
		for i in range(di, maxi(di - 30, -1), -1):
			var o := i * FS
			for j in maxi(int(c.f[o + B_N]), 0):
				var e := o + B0 + j * BF
				if int(c.f[e + 6]) == named:
					c.killer_id = named
					c.killer_kind = int(c.f[e])
					return
	var at := Vector3(c.f[di * FS + P_POS], c.f[di * FS + P_POS + 1], c.f[di * FS + P_POS + 2])
	if c.cause.contains("FORT"):
		_pick_fort(c, di, at)
		if c.killer_fort >= 0:
			return
	if c.cause.contains("LASER"):
		for k in c.events.size() / EV:
			var e := k * EV
			if int(c.events[e + 1]) == EV_BEAM and c.events[e] <= c.death_t + 0.6 and c.events[e] >= c.death_t - 3.0:
				c.laser_from = Vector3(c.events[e + 2], c.events[e + 3], c.events[e + 4])
		if c.laser_from != Vector3.INF:
			return
	var kinds: Array = [0, 1, 2, 3, 4]
	for key in _CAUSE_KINDS:
		if c.cause.contains(key):
			kinds = _CAUSE_KINDS[key]
			break
	var pilot := Vector3(c.f[di * FS + P_PILOT], c.f[di * FS + P_PILOT + 1], c.f[di * FS + P_PILOT + 2])
	if int(c.f[di * FS + P_PHASE]) > 0:
		at = pilot
	# Nearest at the death; failing that, the frames before it.
	for back in [0, 1, 2, 3, 5, 10]:
		var i := maxi(di - back, 0)
		var o := i * FS
		var bd := INF
		for j in int(c.f[o + B_N]):
			var e := o + B0 + j * BF
			if not (int(c.f[e]) in kinds) or (int(c.f[e + 5]) & F_DEAD) != 0:
				continue  # (not its kind, or dead already: one the blast took)
			var d := Vector3(c.f[e + 1], c.f[e + 2], c.f[e + 3]).distance_squared_to(at)
			if d < bd:
				bd = d
				c.killer_id = int(c.f[e + 6])
				c.killer_kind = int(c.f[e])
		if c.killer_id >= 0:
			return
	if kinds.size() < 5:  # (none of the cause's kind in reach: whatever was nearest, close)
		var o := (di if int(c.f[di * FS + B_N]) >= 0 else maxi(di - 1, 0)) * FS
		var bd := 40.0 * 40.0
		for j in int(c.f[o + B_N]):
			var e := o + B0 + j * BF
			if (int(c.f[e + 5]) & F_DEAD) != 0:
				continue
			var d := Vector3(c.f[e + 1], c.f[e + 2], c.f[e + 3]).distance_squared_to(at)
			if d < bd:
				bd = d
				c.killer_id = int(c.f[e + 6])
				c.killer_kind = int(c.f[e])


## A FORT-CLASS death: the Fort-class that had them (its target or victim, in the last 3 s), else the nearest at the death.
func _pick_fort(c: Clip, di: int, at: Vector3) -> void:
	var bd := INF
	for i in range(mini(di + 2, c.n - 1), maxi(di - 30, -1), -1):
		var o := i * FS
		for j in int(c.f[o + FT_N]):
			var e := o + FT0 + j * FFT
			if (int(c.f[e + FT_BITS]) & FTB_ON) != 0:
				c.killer_fort = int(c.f[e])
				return
			if i <= di and (bd == INF or i == di):
				var d := Vector3(c.f[e + FT_POS], c.f[e + FT_POS + 1], c.f[e + FT_POS + 2]).distance_squared_to(at)
				if d < bd:
					bd = d
					c.killer_fort = int(c.f[e])


## The latest clip of a slot (null: none).
func clip_for(slot: int) -> Clip:
	for i in range(clips.size() - 1, -1, -1):
		if clips[i].slot == slot:
			return clips[i]
	return null


## Anyone dead but not frozen yet (the debrief came first: the world stopped): frozen now.
func flush() -> void:
	for tr in tracks:
		if not tr.frozen and is_instance_valid(tr.who) and (tr.dead_t >= 0.0 or not tr.who.alive) and tr.count >= 2 				and String(tr.who.cause) != "SKIPPED":
			if tr.dead_t < 0.0:
				tr.dead_t = m.mission_t
			_freeze(tr)


# --- watching ---

## L (main.gd): close the one on screen; else the newest teammate's clip not seen yet (the
## debrief: the next dead pilot's, in the table's order, round again).
func press() -> void:
	if view != null:
		close()
		return
	if m.hud != null and not m.hud.results.is_empty():
		flush()
		var dead: Array = []
		for row in m.hud.results:
			var cl := clip_for(int(row[0]))
			if cl != null and not bool(row[2]) and cl.unavailable == "":
				dead.append(cl)
		if dead.is_empty():
			m.hud.toast("FLIGHT RECORDER: NO RECORDINGS", 2.0)
			return
		var pick: Clip = null
		for cl in dead:
			if not cl.seen:
				pick = cl
				break
		if pick == null:
			for cl in dead:
				cl.seen = false
			pick = dead[0]
		open_clip(pick, true)
		return
	for i in range(clips.size() - 1, -1, -1):
		var cl: Clip = clips[i]
		if not cl.mine and not cl.seen and cl.unavailable == "":
			open_clip(cl, false)
			return
	for i in range(clips.size() - 1, -1, -1):  # (all seen: the newest again)
		if not clips[i].mine and clips[i].unavailable == "":
			open_clip(clips[i], false)
			return
	m.hud.toast("FLIGHT RECORDER: NO LOSSES RECORDED", 1.6)


func open_clip(c: Clip, full: bool) -> void:
	close()
	if c.unavailable != "":
		return
	c.seen = true
	view = FlightReplay.new()
	view.name = "FlightReplay"
	m.hud.add_child(view)
	view.open(m, c, full, full and m.hud != null and not m.hud.results.is_empty())
	view.finished.connect(func() -> void:
		if _shots_dir != "":
			LogBatch.out("FLIGHT RECORDER SHOTS done: %d frames in %s" % [view.shots_saved, _shots_dir])
			m.get_tree().quit()
		close())
	if _shots_dir != "":
		view.shots_dir = _shots_dir
	for nt in _notices:
		if nt[0] == c:
			nt[1] = minf(float(nt[1]), m.mission_t + 0.5)


func close() -> void:
	if view != null:
		view.queue_free()
		view = null


func _process(dt: float) -> void:
	if m == null or m.hud == null:
		return
	_clock += dt
	if _prof:
		_pf_t += dt
		_pf_frames += 1
		if _pf_t >= 2.0:
			var frames := maxf(_pf_frames, 1.0)
			_pf_frames = 0
			LogBatch.out("PROF recorder BETA scans: %d, %.1f us each" % [_pf_scans, _pf_scan_us / maxf(_pf_scans, 1)])
			_pf_scans = 0
			_pf_scan_us = 0
			LogBatch.out("PROF recorder  %.4fms/frame (%d samples, %.1f us each, %.1f BETA each; worst tick %d us; %d pilots, %d clips)" % [
				_pf_us / 1000.0 / frames, _pf_n, float(_pf_us) / maxf(_pf_n, 1), float(_pf_beta) / maxf(_pf_n, 1), _pf_worst, tracks.size(), clips.size()])
			_pf_t = 0.0
			_pf_us = 0
			_pf_n = 0
			_pf_beta = 0
			_pf_worst = 0
			_pf_ticks = 0
	var debrief: bool = not m.hud.results.is_empty()
	if debrief and not _debrief_up:
		_debrief_up = true
		flush()
		_notices.clear()
	if debrief:
		_debrief_buttons()
	for i in range(_notices.size() - 1, -1, -1):
		if m.mission_t > float(_notices[i][1]):
			_notices.remove_at(i)
	_over.visible = not _notices.is_empty() or not _buttons.is_empty()
	if not _notices.is_empty():
		_over.queue_redraw()
	if test:
		_test_step()


func _draw_over() -> void:
	if _notices.is_empty() or (m.hud.results.size() > 0):
		return
	var f: Font = Game.font
	var sz: Vector2 = _over.size
	# (under the HUD's toasts (Hud._haf_message, size.y - 345 to - 311) and over the arms' line (size.y - 233): it sat on the
	# radio's box, 0.215 of the height down; the newest two)
	var y := sz.y - 306.0 + 24.0
	var shown := 0
	for i in range(_notices.size() - 1, -1, -1):
		shown += 1
		if shown > 2:
			break
		var c: Clip = _notices[i][0]
		var left: float = float(_notices[i][1]) - float(m.mission_t)
		var a := clampf(left / 1.0, 0.0, 1.0)
		var txt := "%s  %s  -  %s" % [c.label, Lang.t("KIA"), Lang.t(c.cause)]  # (the callsign and name stay as they are)
		var key := ("[%s] REPLAY" % KeyBinds.short("replay")) if i == _notices.size() - 1 else ""
		var fs := 18
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var kw := f.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if key != "" else 0.0
		var wd := tw + kw + (40.0 if key != "" else 20.0)
		var r := Rect2(Vector2(sz.x * 0.5 - wd * 0.5, y - fs - 6), Vector2(wd, fs + 14))
		_over.draw_rect(r, Color(0, 0, 0, 0.6 * a))
		_over.draw_rect(r, Color(1.0, 0.25, 0.2, 0.8 * a), false, 1.5)
		_over.draw_string(f, Vector2(r.position.x + 10, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.32, 0.26, a))
		if key != "" and (fmod(_clock, 1.0) < 0.7 or left < 2.0):
			_over.draw_string(f, Vector2(r.position.x + 30 + tw, y), key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.8, 0.3, a))
		y += fs + 16


## The debrief: a HOW THEY WENT OUT button on each dead pilot's row that has a clip.
func _debrief_buttons() -> void:
	var rows: Array = m.hud.results
	var fade: float = m.hud.get("_fade") if m.hud.get("_fade") != null else 1.0
	if fade < 1.0:
		return
	var geo: Dictionary = m.hud.debrief_geom()
	var want: Array = []
	for r in rows.size():
		var row: Array = rows[r]
		if bool(row[2]):
			continue
		var cl := clip_for(int(row[0]))
		if cl == null:
			continue
		want.append([r, cl])
	if want.size() != _buttons.size():
		for bt in _buttons:
			(bt[0] as Button).queue_free()
		_buttons.clear()
		for wr in want:
			var b := Button.new()
			var cl: Clip = wr[1]
			var na := cl.unavailable != ""
			b.text = "RECORDING UNAVAILABLE" if na else "> HOW THEY WENT OUT"
			b.disabled = na
			b.tooltip_text = "DATALINK LOST - %s" % cl.unavailable if na else ""
			b.focus_mode = Control.FOCUS_NONE
			b.mouse_filter = Control.MOUSE_FILTER_STOP
			b.add_theme_font_override("font", Game.font)
			b.add_theme_font_size_override("font_size", 11 if na else 13)
			for st in ["normal", "hover", "pressed", "disabled"]:
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(0.12, 0.12, 0.12, 0.7) if st == "disabled" else Color(0.35, 0.04, 0.03, 0.75) if st == "normal" else Color(0.6, 0.08, 0.05, 0.9)
				sb.border_color = Color(0.45, 0.45, 0.45) if st == "disabled" else Color(1.0, 0.3, 0.22)
				sb.set_border_width_all(1)
				sb.content_margin_left = 8
				sb.content_margin_right = 8
				b.add_theme_stylebox_override(st, sb)
			b.add_theme_color_override("font_color", Color(1.0, 0.75, 0.6))
			b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
			b.add_theme_color_override("font_disabled_color", Color(0.62, 0.62, 0.62))
			b.pressed.connect(func() -> void: open_clip(cl, true))
			_over.add_child(b)
			_buttons.append([b, cl, int(wr[0])])
	for bt in _buttons:
		var r := int(bt[2])
		var rh := float(geo["row_h"])
		var ry := float(geo["y"]) + 126.0 + r * rh
		(bt[0] as Button).position = Vector2(float(geo["x"]) + 812.0, ry - rh * 0.72)
		(bt[0] as Button).size = Vector2(196.0, rh - 6.0)
		(bt[0] as Button).visible = view == null


# --- tests ---

func _test_step() -> void:
	if view != null or _test_done:
		return
	if not _test_q.is_empty():
		var c: Clip = _test_q.pop_front()
		if c.unavailable != "":
			LogBatch.out("RECORDER TEST %s: cause %s, recording unavailable (%s)" % [c.label, c.cause, c.unavailable])
			for nt in _notices:
				if nt[0] == c:
					_fail("%s's unavailable clip has a KIA notice" % c.label)
			return
		_test_check(c)
		open_clip(c, _test_played % 2 == 1)
		var v := view
		v.finished.connect(func() -> void:
			_test_played += 1
			LogBatch.out("RECORDER TEST replay of %s (%s) played to the end: %d frames drawn, %d BETA drawn at most, framed on %s; build step at most %.1f ms, %.3f ms a frame; %d self-destructs shown, %d debris pieces (%d clingers flung dead), %d BETA killed by blasts shown" % [c.label, "full size" if v.full else "inset", v.frames_drawn, v.beta_drawn, v.framed, v.build_ms_max, v.apply_us / 1000.0 / maxf(v.frames_drawn, 1),
				v.blasts_shown, v.debris.pieces_thrown if v.debris else 0, v.debris.clingers_flung if v.debris else 0, v.blasted_shown])
			if v.swings_shown > 0 or c.cause.contains("GRAPPLER"):
				LogBatch.out("RECORDER TEST replay of %s: a Grappler-class mid-attack drawn in %d frames" % [c.label, v.swings_shown])
			if c.cause.contains("CRUSHED: GRAPPLER") and v.swings_shown == 0 and v.beta_drawn > 0:
				_fail("%s's replay never showed the Grappler-class's blows" % c.label)
			if c.blast_t >= 0.0 and v.blasts_shown == 0:
				_fail("%s's replay never showed their self-destruct" % c.label)
			if c.cause == "SELF-DESTRUCT" and c.fell_in_mech and (v.debris == null or v.debris.breakups == 0):
				_fail("%s's replay never tore their machine apart" % c.label)
			if v.forts_shown > 0 or c.cause.contains("FORT"):
				LogBatch.out("RECORDER TEST replay of %s: Fort-class drawn: %d at once, %d frames with the cord out, %d with legs gone, %d down or dead (the killer #%d)" % [c.label, v.forts_shown, v.fort_cord_frames, v.fort_sev_frames, v.fort_dead_frames, c.killer_fort])
			if c.cause.contains("FORT") and (v.forts_shown == 0 or c.killer_fort < 0):
				_fail("%s was killed by a Fort-class and the replay has none" % c.label))
		return
	if _test_want > 0 and _test_played >= _test_want and _test_q.is_empty():
		_test_done = true
		test_verdict()
		m.get_tree().quit()
		return
	var fade: float = float(m.hud.get("_fade")) if m.hud.get("_fade") != null else 1.0
	if m.hud.results.size() > 0 and not _test_debrief and _debrief_up and fade >= 1.0:
		_test_debrief = true
		var dead := 0
		for row in m.hud.results:
			if not bool(row[2]) and clip_for(int(row[0])) != null:
				dead += 1
		var live: Button = null
		for bt in _buttons:
			var bc: Clip = bt[1]
			var bb: Button = bt[0]
			LogBatch.out("RECORDER TEST debrief button for %s: %s%s" % [bc.label, bb.text, " (disabled)" if bb.disabled else ""])
			if bb.disabled != (bc.unavailable != ""):
				_fail("%s's debrief button is %s but its clip is %s" % [bc.label, "disabled" if bb.disabled else "enabled", "unavailable" if bc.unavailable != "" else "available"])
			if live == null and not bb.disabled:
				live = bb
		if dead > 0 and _buttons.size() != dead:
			_fail("the debrief has %d dead pilots with clips but %d HOW THEY WENT OUT buttons" % [dead, _buttons.size()])
		if live != null:
			live.pressed.emit()  # (as a click)
			if view == null:
				_fail("the debrief's button opened nothing")
			else:
				var v := view
				v.finished.connect(func() -> void: print("RECORDER TEST debrief replay played to the end (%d frames, voice %s)" % [v.frames_drawn, v.voice]))


func _test_check(c: Clip) -> void:
	var exp = _test_deaths.get(c.slot)
	var why := "" if exp == null else String(exp[0])
	if why != "" and why != c.cause:
		_fail("%s's clip has cause %s, the pilot died of %s" % [c.label, c.cause, why])
	var span := c.t_of(c.n - 1) - c.t_of(0)
	var need := minf(5.0, maxf(c.death_t - 1.0, 1.0))  # (a death in the first seconds has less to keep)
	if span < need or c.n < int(need * HZ * 0.2):  # (a quiet pilot is sampled at a quarter rate)
		_fail("%s's clip is only %d frames (%.1f s)" % [c.label, c.n, span])
	if c.t_of(c.n - 1) < c.death_t:
		_fail("%s's clip ends before the death" % c.label)
	if c.cause.contains("LASER") and (c.impact or c.laser_from == Vector3.INF):
		_fail("%s was lasered and the clip %s" % [c.label, "frames it as flying into something" if c.impact else "has no beam's source"])
	# The death's last second at the full rate (the claw, the beam, the dive in: not lerped across a gap).
	var di := _frame_at(c, c.death_t)
	var gap := 0.0
	var from_t := (c.fatal_t + 0.15) if c.fatal_t >= 0.0 else c.death_t - 0.8  # (from the fatal moment: hot from its next sample)
	for i in range(1, mini(di + 2, c.n)):
		if c.t_of(i - 1) >= from_t:
			gap = maxf(gap, c.t_of(i) - c.t_of(i - 1))
	LogBatch.out("RECORDER TEST %s: the death's frames at most %.2f s apart%s" % [c.label, gap, (", the fatal moment %.1f s before the KIA" % (c.death_t - c.fatal_t)) if c.fatal_t >= 0.0 else ""])
	if gap > STEP * 2.5 and c.fatal_t >= 0.0 and c.death_t - c.fatal_t >= 0.3:
		_fail("%s's death is sampled %.2f s apart" % [c.label, gap])
	var with_beta := 0
	var with_swing := 0
	for i in c.n:
		if int(c.f[i * FS + B_N]) > 0:
			with_beta += 1
			for j in int(c.f[i * FS + B_N]):
				var e := i * FS + B0 + j * BF
				if int(c.f[e]) == Swarm.K_GRAPPLER and (int(c.f[e + 5]) >> F_SWING_SHIFT) != 0:
					with_swing += 1
					break
	if c.cause.contains("GRAPPLER") or with_swing > 0:
		# (the Developer 2026-10-23 #9: the Grappler-class's blows are in the clip, so the replay draws them)
		LogBatch.out("RECORDER TEST %s: %d frames with a Grappler-class mid-attack" % [c.label, with_swing])
		if c.cause.contains("CRUSHED: GRAPPLER") and with_swing == 0 and with_beta > 0:
			_fail("%s was crushed by a Grappler-class and the clip has none of its blows" % c.label)
	LogBatch.out("RECORDER TEST %s: cause %s, %d frames over %.1f s, %d with BETA in them, killer %s" % [c.label, c.cause, c.n, span, with_beta,
		("fort %d" % c.killer_fort) if c.killer_fort >= 0 else str(c.killer_id) if c.killer_id >= 0 else ("laser" if c.laser_from != Vector3.INF else "none")])
	# A self-destruct: the blast is in it (its own event), the recording carries on past it, the
	# Tank-class on the hull and the BETA round it die in it.
	var sd := -1
	for k in c.events.size() / EV:
		if int(c.events[k * EV + 1]) == EV_SD and int(c.events[k * EV + 6]) == c.slot:
			sd = k * EV
	if c.cause == "SELF-DESTRUCT" or sd >= 0:
		if sd < 0:
			_fail("%s self-destructed and the clip has no self-destruct event" % c.label)
			return
		var bt := c.events[sd]
		var after := c.t_of(c.n - 1) - bt
		var dead := {}
		var blasted := 0
		for i in c.n:
			if c.t_of(i) < bt:
				continue
			for j in maxi(int(c.f[i * FS + B_N]), 0):
				var e := i * FS + B0 + j * BF
				var fl := int(c.f[e + 5])
				if (fl & F_DEAD) != 0 and not dead.has(int(c.f[e + 6])):
					dead[int(c.f[e + 6])] = true
					blasted += 1 if (fl & F_BLASTED) != 0 else 0
		var lat_before := int(c.f[maxi(_frame_at(c, bt - 0.01), 0) * FS + P_LATCHED])
		LogBatch.out("RECORDER TEST %s: self-destruct at %.2f s (death at %.2f), %.1f s recorded after it, %d Tank-class on the hull (%d in the last frame before), %d BETA dead round it in the samples (%d blasted)" % [
			c.label, bt, c.death_t, after, int(c.events[sd + 8]), lat_before, dead.size(), blasted])
		if after < TAIL_S - 0.3:
			_fail("%s's clip stops %.1f s after the blast" % [c.label, after])
		if absf(c.death_t - bt) > 0.3 and c.cause == "SELF-DESTRUCT":
			_fail("%s's death (%.2f) isn't the blast (%.2f)" % [c.label, c.death_t, bt])



func _fail(why: String) -> void:
	_test_fail += 1
	LogBatch.out("RECORDER TEST FAIL: %s" % why)


## The verdict (main.gd's quit, WingDeathTest): every death froze, every clip played.
func test_verdict() -> bool:
	_test_done = true
	flush()
	for tr in tracks:
		if tr.dead_t >= 0.0 and not tr.skipped and clip_for(tr.slot) == null and tr.count >= 2:
			_fail("slot %d died (%s) and has no clip" % [tr.slot, String(tr.who.cause) if is_instance_valid(tr.who) else "?"])
	if clips.is_empty():
		_fail("nobody died: nothing recorded")
	elif _test_played == 0 and clips.any(func(cl) -> bool: return cl.unavailable == ""):
		_fail("%d clips, none played through" % clips.size())
	LogBatch.out("RECORDER TEST %s: %d deaths recorded, %d replays played through%s" % ["PASS" if _test_fail == 0 else "FAIL", clips.size(), _test_played,
		"" if _test_fail == 0 else " (%d failures)" % _test_fail])
	return _test_fail == 0
