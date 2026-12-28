class_name ExplosionAudio
extends Node
## Layered explosions (Game.boom.play_explosion(kind, at)). Each blast is built from up to four
## recorded layers, picked at random from audio/sfx/expl_<layer>_<n>.mp3 and slightly re-pitched:
##   body   - the close blast for the kind (shell, part, wreck, selfdestruct, carpet; small reuses shell)
##   sub    - the shockwave thump, pitched further down the bigger the blast
##   debris - rocks and metal raining back down after the big ones
##   distant- the rolling far-off boom: crossfaded in (and the body out) past the kind's range
## Distance does four things: level falls off (each kind has its own reference distance), the
## sound is low-passed harder the further it travelled (four buses with fixed cut-offs), it
## arrives late (343 m/s: the flash first, the boom seconds later), and past the kind's "far"
## range the distant takes replace the close ones. When the front reaches the pilot, big ones
## also thump the hull, rumble the cockpit, jolt the camera and briefly duck everything else on
## the World bus (engines, guns, music) so the blast itself feels deafening.
## Voices come from a fixed pool with stealing (quietest/oldest first) and a per-kind rate limit,
## so a 120 mm pintle burst or a carpet bombing never stacks more than the pool holds.
## Nothing seen goes off in silence (the Developer's playtest 2026-10-19, note #9: "seeing explosions but
## hearing nothing, are they artillery?"): past a kind's far range every blast, the small ones too, still
## rolls in as a low rumble (the distant takes on the darkest band), falling off slower than the close
## blast (FAR_REF), heard up to the background front's 14 km; a blast can be queued ahead of its flash
## (play_explosion's delay: a shell still in flight), and only the background front's own booms give way
## when the pool is crowded.

const SOUND := 343.0  # m/s
const VOICES := 16
static var voice_cap := VOICES  # (EFFECTS & ANIMATION (CPU) LOW: fewer at once; shells and the far front give way first)
const MAX_PENDING := 64
## THE GUNS AND ROCKET TRUCKS FIRING HAVE THEIR OWN PLACES IN THE QUEUE (the Developer's playtest 2026-11-27 #2 on THE SAKAIGAWA
## LINE: "rocket launchers could do with sounds"): with ~190 trench guns' and 16 vehicles' shells landing, each queued up to
## 10 s ahead of being heard, the MAX_PENDING queue stood full of "shell"s, and a full queue only takes a sound over a less
## important one: "gun_fire" / "rocket_fire" (PRIO -0.5) were dropped as they were made, every one (--expllog: 0 heard, 0 gave
## way in 140 s with 9 ripples fired 2.3 km off). They no longer count against MAX_PENDING nor are dropped for a blast: up to
## FIRE_PENDING of each kind wait beside the blasts, and one that would be heard within the kind's own gap ("gap_body") of one
## already on its way is not queued (it would be skipped on arrival: a battery's guns don't crowd out the rocket trucks).
## (--expllog-old-queue: as it was, for A/Bs.)
const FIRE_PENDING := 20
## The rolling far boom's falloff: from at least this reference distance (m), FAR_DB under the kind's level,
## so a shell 2.5 km off is a rumble (~-19 dB) rather than all but gone (~-27 dB under the close blast's falloff; on a
## small one nothing at all), and FAR_SMALL_DB more off the small ones'.
const FAR_REF := 150.0
const FAR_DB := 0.0
const FAR_SMALL_DB := -6.0
const DISTANT_ROOM := 3  # the background front's booms only into a pool with at least this many voices free
## Low-pass per distance band: [bus, from metres, cut-off Hz (0 = open)].
const BANDS := [["ExplNear", 0.0, 0.0], ["ExplMid", 160.0, 6000.0], ["ExplFar", 550.0, 2200.0], ["ExplVeryFar", 1400.0, 750.0]]
## Per kind: body sound and level, reference distance for the falloff, range where the distant
## takes take over ("air" stretches the low-pass bands for the big ones; "roll" keeps at least that
## much of the distant takes as a rolling tail), sub / sub-drop / debris / punch levels (-99 = none),
## cockpit feel (size) and its reach, how far the World bus ducks, the shortest gap between two
## full stacks and between two bodies, how many voices the kind may hold, and (shells) how long a
## body-only / full-stack voice rings before it is faded out (0 = the whole take).
## punch = the old short shell_blast crack on top: the Mixkit bodies bloom, this gives the hit.
## drop = a synthetic 74 -> 26 Hz sine sweep (expl_subdrop): the weight under the big ones.
const KINDS := {
	"small": {"body": "expl_shell", "db": -2.0, "pitch": 1.25, "ref": 35.0, "far": 400.0, "sub": -99.0, "sub_pitch": 1.2,
		"drop": -99.0, "debris": -99.0, "punch": -4.0, "size": 0.0, "reach": 1.0, "duck": 0.0,
		"gap_full": 0.25, "gap_body": 0.12, "max": 3, "life": 0.8, "life_full": 1.2},
	"shell": {"body": "expl_shell", "db": 5.0, "pitch": 1.0, "ref": 55.0, "far": 700.0, "sub": 2.0, "sub_pitch": 1.05,
		"drop": -99.0, "debris": -99.0, "punch": 3.0, "size": 0.22, "reach": 160.0, "duck": 3.0,
		"gap_full": 0.4, "gap_body": 0.1, "max": 9, "life": 1.0, "life_full": 1.8},
	# The corps guns' 155 mm shells and rockets landing (Allies' indirect rounds): heavier than a tank's
	# shell and heard kilometres off (the 2026-10-19 artillery pass: as "shell" (far 700 m, ref 55 m) a
	# barrage 2-3 km away was ~-28 dB on the far band: the guns' work went unheard). A rolling boom.
	"arty": {"body": "expl_shell", "db": 8.0, "pitch": 0.84, "ref": 200.0, "far": 2600.0, "air": 1.5, "roll": 0.35, "sub": 6.0, "sub_pitch": 0.78,
		"drop": -99.0, "debris": -99.0, "punch": 2.0, "size": 0.35, "reach": 420.0, "duck": 4.0,
		"gap_full": 0.35, "gap_body": 0.1, "max": 6, "life": 0.0},
	# WHAT IT WAS (the Developer 2026-12-10: "a better explosion visual and sound so we know what it was"): the army's 155 mm
	# shell (arty_shell_*: a hard crack and a deep crump, earth raining down), its rockets (arty_rocket_*: a hiss in and a
	# ripping, fiery blast with sizzling fragments), the defences' mortar bombs (arty_mortar_*) and the fleet's 46 cm shells
	# (naval_shell_*: a colossal low boom rolling on). ElevenLabs sound effects, loudness-matched to expl_shell / expl_selfdestruct
	# (-14.5 / -13 LUFS). The same distance bands, falloffs and voice limits as "arty" / "small" / "selfdestruct".
	"arty_shell": {"body": "arty_shell", "db": 8.0, "pitch": 0.95, "ref": 200.0, "far": 2600.0, "air": 1.5, "roll": 0.35, "sub": 6.0, "sub_pitch": 0.74,
		"drop": -99.0, "debris": -99.0, "punch": 0.0, "size": 0.35, "reach": 420.0, "duck": 4.0,
		"gap_full": 0.35, "gap_body": 0.1, "max": 6, "life": 0.0},
	"arty_rocket": {"body": "arty_rocket", "db": 7.0, "pitch": 1.0, "ref": 180.0, "far": 2300.0, "air": 1.3, "roll": 0.25, "sub": 3.0, "sub_pitch": 0.9,
		"drop": -99.0, "debris": -99.0, "punch": -99.0, "size": 0.3, "reach": 380.0, "duck": 3.5,
		"gap_full": 0.3, "gap_body": 0.08, "max": 6, "life": 0.0},
	"arty_mortar": {"body": "arty_mortar", "db": 0.0, "pitch": 1.0, "ref": 45.0, "far": 600.0, "sub": -99.0, "sub_pitch": 1.2,
		"drop": -99.0, "debris": -99.0, "punch": -6.0, "size": 0.0, "reach": 1.0, "duck": 0.0,
		"gap_full": 0.25, "gap_body": 0.12, "max": 3, "life": 0.9, "life_full": 1.2},
	"naval": {"body": "naval_shell", "db": 12.0, "pitch": 1.0, "ref": 260.0, "far": 2400.0, "air": 1.6, "roll": 0.4,
		"sub": 12.0, "sub_pitch": 0.68, "drop": 7.0, "debris": 4.0, "punch": 4.0, "size": 1.0, "reach": 1400.0, "duck": 11.0,
		"gap_full": 0.3, "gap_body": 0.2, "max": 6, "life": 0.0},
	"part": {"body": "expl_part", "db": 4.0, "pitch": 1.0, "ref": 40.0, "far": 600.0, "sub": 2.0, "sub_pitch": 0.95,
		"drop": -99.0, "debris": -99.0, "punch": 2.0, "size": 0.0, "reach": 1.0, "duck": 4.0,
		"gap_full": 0.3, "gap_body": 0.15, "max": 4, "life": 0.0},
	"wreck": {"body": "expl_selfdestruct", "db": 8.0, "pitch": 1.08, "ref": 120.0, "far": 1300.0, "air": 1.2, "roll": 0.2,
		"sub": 8.0, "sub_pitch": 0.82, "drop": 2.0, "debris": 2.0, "punch": 2.0, "size": 0.7, "reach": 700.0, "duck": 8.0,
		"gap_full": 0.3, "gap_body": 0.2, "max": 5, "life": 0.0},
	"selfdestruct": {"body": "expl_selfdestruct", "db": 12.0, "pitch": 0.94, "ref": 260.0, "far": 1800.0, "air": 1.4, "roll": 0.3,
		"sub": 12.0, "sub_pitch": 0.7, "drop": 6.0, "debris": 4.0, "punch": 4.0, "size": 1.0, "reach": 1400.0, "duck": 11.0,
		"gap_full": 0.3, "gap_body": 0.2, "max": 6, "life": 0.0},
	# A TSF's self-destruct (Bombing.self_destruct, list item 55, the Developer 2026-12-21: "a better/bigger boom"): the
	# selfdestruct's layers louder, lower and longer, carried further, the carpet's body under it pitched down, and "late": layers
	# a beat after the front ([s after it, sound, dB, pitch]: the rolling boom coming back off the land, a last low rumble, falling
	# off slower than the blast). The cockpit's shake ("size", "reach") by the distance, as every blast's.
	"sd": {"body": "expl_selfdestruct", "db": 14.0, "pitch": 0.86, "ref": 320.0, "far": 2400.0, "air": 1.6, "roll": 0.5,
		"sub": 14.0, "sub_pitch": 0.62, "drop": 9.0, "debris": 5.0, "punch": 5.0, "size": 1.2, "reach": 1700.0, "duck": 13.0,
		"gap_full": 0.3, "gap_body": 0.2, "max": 6, "life": 0.0,
		"late": [[0.05, "expl_carpet", 6.0, 0.7], [1.3, "expl_distant", 8.0, 0.62], [2.6, "expl_subdrop", 6.0, 0.85]]},
	"carpet": {"body": "expl_carpet", "db": 18.0, "pitch": 0.86, "ref": 900.0, "far": 4400.0, "air": 2.2, "roll": 0.55,
		"sub": 17.0, "sub_pitch": 0.6, "drop": 8.0, "debris": 4.0, "punch": -99.0, "size": 1.5, "reach": 3800.0, "duck": 12.0,
		"gap_full": 0.5, "gap_body": 0.12, "max": 10, "life": 0.0, "merge": 0.35},
	# The background front (scripts/front_life.gd): guns firing and shells landing kilometres off.
	# Only the rolling distant takes, quiet, rate-limited and few: it never crowds the fight's voices.
	"distant": {"body": "expl_distant", "db": -3.0, "pitch": 0.9, "ref": 700.0, "far": 99999.0, "air": 1.6,
		"sub": -99.0, "sub_pitch": 1.0, "drop": -99.0, "debris": -99.0, "punch": -99.0, "size": 0.0, "reach": 1.0, "duck": 0.0,
		"gap_full": 0.7, "gap_body": 0.45, "max": 3, "life": 0.0},
	# The guns FIRING (2026-10-25, the Developer: "firing sound for the rocket pods and the artillery guns, NOT too
	# loud"): the army's howitzers and the corps' batteries (audio/sfx/arty_fire_*: a deep distant report) and the
	# rocket trucks' ripples (mlrs_fire_*: the rockets' roar going up), Allies and FrontLife. Late by the distance like
	# every blast, low-passed by the bands, never the distant takes (far 99999), no thump, jolt or duck: ~10 dB under
	# a shell landing at the same range, and only into a pool with room once it is far off (they give way to the fight).
	"gun_fire": {"body": "arty_fire", "db": -6.0, "pitch": 1.0, "ref": 400.0, "far": 99999.0, "air": 2.0,
		"sub": -99.0, "sub_pitch": 1.0, "drop": -99.0, "debris": -99.0, "punch": -99.0, "size": 0.0, "reach": 1.0, "duck": 0.0,
		"gap_full": 0.15, "gap_body": 0.12, "max": 3, "life": 0.0},
	"rocket_fire": {"body": "mlrs_fire", "db": -8.0, "pitch": 1.0, "ref": 400.0, "far": 99999.0, "air": 2.0,
		"sub": -99.0, "sub_pitch": 1.0, "drop": -99.0, "debris": -99.0, "punch": -99.0, "size": 0.0, "reach": 1.0, "duck": 0.0,
		"gap_full": 0.8, "gap_body": 0.8, "max": 2, "life": 0.0},
}
const PRIO := {"small": 0.0, "shell": 2.0, "arty": 3.0, "part": 6.0, "wreck": 8.0, "selfdestruct": 10.0, "sd": 10.0, "carpet": 10.0, "distant": -1.0,
	"gun_fire": -0.5, "rocket_fire": -0.5, "arty_shell": 3.0, "arty_rocket": 3.0, "arty_mortar": 0.5, "naval": 10.0}
const OLD_KIND := {"arty_shell": "arty", "arty_rocket": "arty", "arty_mortar": "small", "naval": "selfdestruct"}
const FIRE_ROOM_M := 1500.0  # m: a gun firing further off than this only sounds into a pool with DISTANT_ROOM free

var jolt: Callable  # main._on_jolt: camera kick + hull thump
var cockpit_audio: CockpitAudio
var log_events := false

var _bank := {}
var _players: Array[AudioStreamPlayer] = []
var _voice: Array = []  # per player: {kind, t0, score, life}
var _pending: Array = []  # {kind, at, t0, dist0}
var _later: Array = []  # [time, _voice_play args]: layers that start a beat after the blast
var _clock := 0.0
var _last_full := {}
var _last_body := {}
var _duck := 0.0  # dB the World bus is held down by
## The World bus sits a little down so it isn't slammed into the master limiter all the time
## (it peaked around +7 dB in a fight, which flattened everything quieter, e.g. the wing's guns).
const WORLD_TRIM := -5.0
const ENGINE_TRIM := -2.0  # the Engine bus (into World)
const ENGINE_EQ := [0.0, 0.0, -1.0, -3.0, -6.0, -3.0]  # 32, 100, 320, 1k, 3.2k, 10k Hz: the weight stays, the hiss steps aside
const MUSIC_TRIM := 0.0  # the Music bus (into Master; -4 until the Developer 2026-11-05, BEACHHEAD note 20261105_160510: "music is still so quiet i can barely hear")
const MUSIC_DUCK_SHARE := 0.35  # how much of the World duck (blasts, beams) the music takes
## Tests: --oldmix puts the mix back as it was before the Engine/Music/Radio buses were balanced
## (engine flat at 0 dB, music ducked like World, radio and story trims as they were), for A/Bs.
static var OLD_MIX := OS.get_cmdline_user_args().has("--oldmix")
var _duck_hold := 0.0
var _music_bus := -1
var _stats := {"full": 0, "body": 0, "skipped": 0}
var _fire_stats := {"gun_fire": 0, "gun_fire_gave_way": 0, "gun_fire_dropped": 0, "rocket_fire": 0, "rocket_fire_gave_way": 0, "rocket_fire_dropped": 0}  # (--expllog: the guns / rocket trucks FIRING, heard or not)
var _fire_t := 0.0
var _fire_n := 0  # the firing sounds in _pending
var _fire_kind_n := {"gun_fire": 0, "rocket_fire": 0}
var _old_queue := OS.get_cmdline_user_args().has("--expllog-old-queue")
var _stats_t := 0.0
var _roll_db := -99.0  # (the last blast's distant roll, for the EXPL log)


## The Engine bus's EQ (and the cockpit alarms', which left that bus for ALERTS VOLUME: CockpitBaked.ALARM_BUS).
static func engine_eq() -> AudioEffectEQ6:
	var eq := AudioEffectEQ6.new()  # bands: 32, 100, 320, 1000, 3200, 10000 Hz
	for k in 6:
		eq.set_band_gain_db(k, 0.0 if OLD_MIX else ENGINE_EQ[k])
	return eq


## Idempotent: the World bus (everything that should dip under a huge blast) and the explosion
## buses with their low-pass filters, plus a hard limiter on Master so stacked blasts never clip.
static func ensure_buses() -> void:
	if AudioServer.get_bus_index("World") != -1:
		return
	var add := func(bus_name: String) -> int:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, Game.sfx_bus())
		return i
	add.call("World")
	# The pilot's own machine (jump-unit loops, the synth roar and wind, canopy rattle): its own
	# bus into World (so it still dips under a blast), trimmed and EQ'd so it doesn't fill the
	# 1-5 kHz where the radio, the music and the wing's gunfire have to be heard.
	var eng: int = add.call("Engine")
	AudioServer.set_bus_send(eng, "World")
	AudioServer.set_bus_volume_db(eng, 0.0 if OLD_MIX else ENGINE_TRIM)
	AudioServer.add_bus_effect(eng, engine_eq())
	# Music: its own bus so the blasts' and beams' World ducks only take part of it.
	var mus: int = add.call("Music")
	AudioServer.set_bus_send(mus, Game.music_bus())  # (SETTINGS > AUDIO: MUSIC, MUSIC VOLUME)
	for b in BANDS:
		var i: int = add.call(b[0])
		if float(b[2]) > 0.0:
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = float(b[2])
			lp.db = AudioEffectFilter.FILTER_12DB
			AudioServer.add_bus_effect(i, lp)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, lim)


func _ready() -> void:
	ensure_buses()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "ExplNear"
		add_child(p)
		_players.append(p)
		_voice.append({"kind": "", "t0": -99.0, "score": -999.0, "life": 0.0})
	for sound in ["expl_shell", "expl_part", "expl_selfdestruct", "expl_carpet", "expl_sub", "expl_subdrop", "expl_debris",
			"expl_distant", "expl_ring", "shell_blast", "arty_fire", "mlrs_fire", "arty_shell", "arty_rocket", "arty_mortar", "naval_shell"]:
		_takes(sound)  # load now, not on the first blast
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--auto=") or a == "--prof" or a == "--expllog":
			log_events = true
		if a.begins_with("--mixrec="):
			_rec_dir = a.substr(9)
			get_tree().create_timer(0.5, false).timeout.connect(_rec_start)


## Tests: --mixrec=<dir> records the mix (Master) and a few buses (each before its own fader) from 0.5 s in,
## saved as <dir>/<bus>.wav when the scene goes: offline loudness of what the game actually played
## (ffmpeg ebur128 / volumedetect; works under --audio-driver Dummy, which still mixes).
const REC_BUSES := ["Master", "World", "OwnGun", "Gore", "Guns0", "Guns1", "Guns2", "Guns3", "Guns4", "Guns5", "ExplNear", "ExplMid", "ExplFar", "ExplVeryFar", "Engine", "Cockpit", "CockpitLive", "JetOwn", "JetWhine", "JetBed0", "Voice", "Misery", "MiseryBed"]
var _rec_dir := ""
var _recs := {}  # bus -> AudioEffectRecord


func _rec_start() -> void:
	DirAccess.make_dir_recursive_absolute(_rec_dir)
	for b in REC_BUSES:
		var bi := AudioServer.get_bus_index(b)
		if bi < 0:
			continue
		var r := AudioEffectRecord.new()
		r.format = AudioStreamWAV.FORMAT_16_BITS
		AudioServer.add_bus_effect(bi, r)
		r.set_recording_active(true)
		_recs[b] = r
	LogBatch.out("MIXREC recording %s -> %s" % [", ".join(_recs.keys()), _rec_dir])


func _exit_tree() -> void:
	for b in _recs:
		var r: AudioEffectRecord = _recs[b]
		var w := r.get_recording()
		r.set_recording_active(false)
		if w != null:
			w.save_to_wav("%s/%s.wav" % [_rec_dir, b])
			LogBatch.out("MIXREC saved %s/%s.wav (%.1f s, bus fader %.1f dB)" % [_rec_dir, b, w.get_length(), AudioServer.get_bus_volume_db(AudioServer.get_bus_index(b))])
	_recs.clear()


## Hold everything on the World bus down by `db` for at least `hold` seconds (LaserAudio: the
## beam's roar cuts through the engines and the music while it lasts).
func duck_for(db: float, hold: float) -> void:
	_duck = maxf(_duck, db)
	_duck_hold = maxf(_duck_hold, hold)


## A blast at `at` (world position). The sound (and the shockwave's thump and jolt) reach the
## pilot when the front does; call it on the flash, or ahead of it with `delay` (s till the flash:
## a shell still in flight, a cook-off's later blasts), with no timer or node per blast.
func play_explosion(kind: String, at: Vector3, delay := 0.0) -> void:
	if ShellImpact.old_look and OLD_KIND.has(kind):
		kind = OLD_KIND[kind]  # (--impacts=old: as before the army's own sounds)
	if not KINDS.has(kind):
		kind = "shell"
	var me = Game.player
	var d := 0.0
	if me:
		d = at.distance_to(me.pos)
	var mg := float(KINDS[kind].get("merge", 0.0))
	if mg > 0.0:
		# (a kind with "merge": one whose sound would reach you within mg s of one already on its way is that one's
		# echo, not queued: a carpet's 120-odd bombs 2-10 km off filled the queue and each row's sounds pushed the last
		# row's out before they arrived, so only one wave was heard, the Developer 2026-11-02 #14)
		var hear := _clock + maxf(delay, 0.0) + d / SOUND
		for q in _pending:
			if q["kind"] == kind and absf(float(q["t0"]) + float(q["dist0"]) / SOUND - hear) < mg:
				return
	var firing := (kind == "gun_fire" or kind == "rocket_fire") and not _old_queue
	if firing:
		var gap := float(KINDS[kind]["gap_body"])
		var hear_at := _clock + maxf(delay, 0.0) + d / SOUND
		for q in _pending:
			if q["kind"] == kind and absf(float(q["t0"]) + float(q["dist0"]) / SOUND - hear_at) < gap:
				_fire_stats[kind + "_gave_way"] += 1
				return
		if int(_fire_kind_n[kind]) >= FIRE_PENDING:
			_fire_stats[kind + "_dropped"] += 1
			return
		_fire_n += 1
		_fire_kind_n[kind] += 1
	elif _pending.size() - _fire_n >= MAX_PENDING:
		# Full: drop the least important one still in flight (or this one).
		var worst := -1
		for i in _pending.size():
			var pk: String = _pending[i]["kind"]
			if (pk == "gun_fire" or pk == "rocket_fire") and not _old_queue:
				continue  # (the firing sounds: their own places)
			if worst < 0 or float(PRIO[pk]) < float(PRIO[_pending[worst]["kind"]]):
				worst = i
		if float(PRIO[_pending[worst]["kind"]]) > float(PRIO[kind]):
			if kind == "gun_fire" or kind == "rocket_fire":
				_fire_stats[kind + "_dropped"] += 1
			return
		_pending.remove_at(worst)
	_pending.append({"kind": kind, "at": at, "t0": _clock + maxf(delay, 0.0), "dist0": d})


func _process(delta: float) -> void:
	_clock += delta
	var me = Game.player
	var lp: Vector3 = me.pos if me else Vector3.ZERO
	var i := 0
	while i < _pending.size():
		var e: Dictionary = _pending[i]
		var front := (_clock - float(e["t0"])) * SOUND
		var d := (e["at"] as Vector3).distance_to(lp)
		if front >= d:
			_pending.remove_at(i)
			if (e["kind"] == "gun_fire" or e["kind"] == "rocket_fire") and not _old_queue:
				_fire_n -= 1
				_fire_kind_n[e["kind"]] -= 1
			_arrive(e, d)
		else:
			i += 1
	for j in range(_later.size() - 1, -1, -1):  # delayed layers (the debris tail)
		if _clock >= float(_later[j][0]):
			_voice_play.callv(_later[j][1])
			_later.remove_at(j)
	# Voices with a life (shell bodies in a burst) fade out early to free the pool.
	for k in VOICES:
		var v: Dictionary = _voice[k]
		var p := _players[k]
		if not p.playing:
			continue
		var life := float(v["life"])
		if life > 0.0 and _clock - float(v["t0"]) > life:
			p.volume_db -= delta * 45.0
			if p.volume_db < -50.0:
				p.stop()
	# The duck: held while the blast peaks, then released over ~2 s.
	_duck_hold -= delta
	if _duck_hold <= 0.0:
		_duck *= exp(-delta * 2.6)  # ~1.2 s smooth release
		if _duck < 0.05:
			_duck = 0.0
	var wb := AudioServer.get_bus_index("World")
	if wb >= 0:
		AudioServer.set_bus_volume_db(wb, WORLD_TRIM - _duck)
		if _music_bus < 0:
			_music_bus = AudioServer.get_bus_index("Music")
		AudioServer.set_bus_volume_db(_music_bus, WORLD_TRIM - _duck if OLD_MIX else MUSIC_TRIM - _duck * MUSIC_DUCK_SHARE)
	if log_events:
		_fire_t += delta
		if _fire_t > 10.0:
			_fire_t = 0.0
			LogBatch.out("EXPL firing heard so far: %s; voices busy %d/%d; on their way %d (%d of them firing)" % [str(_fire_stats), _busy(), VOICES, _pending.size(), _fire_n])
		_stats_t += delta
		if _stats_t > 5.0 and _stats["full"] + _stats["body"] + _stats["skipped"] > 0:
			LogBatch.out("EXPL shells (5 s): %d full, %d body only, %d skipped; voices busy %d/%d" % [_stats["full"], _stats["body"], _stats["skipped"], _busy(), VOICES])
			_stats = {"full": 0, "body": 0, "skipped": 0}
			_stats_t = 0.0


func _arrive(e: Dictionary, d: float) -> void:
	var kind: String = e["kind"]
	if kind == "distant" and _busy() > VOICES - DISTANT_ROOM:
		return  # (the background front: only into a quiet pool, never over the fight)
	var firing := kind == "gun_fire" or kind == "rocket_fire"
	if firing and ((d > FIRE_ROOM_M and _busy() > VOICES - DISTANT_ROOM) or (voice_cap < VOICES and _busy() >= voice_cap)):
		_fire_stats[kind + "_gave_way"] += 1
		return  # (far guns firing give way to the fight's own sounds)
	if voice_cap < VOICES and _busy() >= voice_cap and (kind == "shell" or kind == "small" or kind == "arty_mortar" or kind == "distant"):
		if kind == "shell" or kind == "small":
			_stats["skipped"] += 1
		return
	var k: Dictionary = KINDS[kind]
	if (kind == "wreck" or kind == "selfdestruct" or kind == "sd") and is_instance_valid(Game.laser_audio):
		Game.laser_audio.blast(e["at"])  # a lasered machine going up cuts its beam dead
	var att := 20.0 * log(1.0 + d / float(k["ref"])) / log(10.0)
	var far := float(k["far"])
	var w_far := smoothstep(far * 0.55, far * 1.1, d)  # crossfade the close takes into the distant ones
	var bus := _band(d / float(k.get("air", 1.0)))  # big blasts carry more low end: their highs survive further
	var full := _clock - float(_last_full.get(kind, -99.0)) >= float(k["gap_full"])
	var body_ok := _clock - float(_last_body.get(kind, -99.0)) >= float(k["gap_body"])
	if not full and not body_ok:
		if kind == "shell" or kind == "small":
			_stats["skipped"] += 1
		elif firing:
			_fire_stats[kind + "_gave_way"] += 1
		return
	if _count(kind) >= int(k["max"]):  # this kind already fills its share of the pool
		if kind == "shell" or kind == "small":
			_stats["skipped"] += 1
		elif firing:
			_fire_stats[kind + "_gave_way"] += 1
		return
	if firing:
		_fire_stats[kind] += 1
	var prio := float(PRIO[kind])
	var life := float(k.get("life_full", 0.0)) if full else float(k["life"])
	var base := float(k["db"]) - att
	_roll_db = -99.0
	# Body: the close blast, fading out as the distant takes take over.
	if w_far < 0.98:
		_voice_play(kind, str(k["body"]), base + linear_to_db(maxf(1.0 - w_far, 0.001)), float(k["pitch"]), 0.05, bus, prio, life)
	# Punch: a short hard crack on the front of the close ones, so they hit before they bloom.
	if float(k["punch"]) > -90.0 and w_far < 0.5:
		_voice_play(kind, "shell_blast", float(k["punch"]) - att * 1.1, float(k["pitch"]) * 0.85, 0.06, bus, prio + 0.5, 0.0)
	_last_body[kind] = _clock
	if full:
		_last_full[kind] = _clock
		# Sub: the shockwave thump; low end carries, so it falls off a little slower.
		if float(k["sub"]) > -90.0:
			_voice_play(kind, "expl_sub", float(k["sub"]) - att * 0.8, float(k["sub_pitch"]), 0.04, bus, prio + 1.0, life)
		# Sub-drop: pure low end, never filtered, falls off slowest of all.
		if float(k["drop"]) > -90.0:
			_voice_play(kind, "expl_subdrop", float(k["drop"]) - att * 0.6, 1.0, 0.05, "ExplNear", prio + 1.0, 0.0)
		# Distant roll: the far takes, and for the big ones a rolling tail even at mid range.
		var roll := maxf(w_far, float(k.get("roll", 0.0)))
		if roll > 0.02 and (kind != "small" or w_far > 0.5):
			# (far off: the rolling boom falls off from FAR_REF at the least, so it carries kilometres; the small
			# ones too, quieter, rather than nothing past their far range: note #9)
			var a_far := minf(att, 20.0 * log(1.0 + d / maxf(float(k["ref"]), FAR_REF)) / log(10.0) - FAR_DB) if w_far > 0.5 else att
			_roll_db = float(k["db"]) + 1.0 - a_far + linear_to_db(roll) + (FAR_SMALL_DB if kind == "small" else 0.0)
			_later.append([_clock + (0.0 if w_far > 0.5 else 0.12), [kind, "expl_distant", _roll_db, float(k["pitch"]) * 0.95, 0.07, bus, prio, 0.0]])
		# Debris raining back down: only for the big ones, only within earshot of it.
		if float(k["debris"]) > -90.0 and d < far * 0.8:
			_later.append([_clock + randf_range(0.25, 0.55), [kind, "expl_debris", float(k["debris"]) - att * 1.2, 1.0, 0.08, bus, prio - 2.0, 0.0]])
		# (a kind's "late" layers: [s after the front, sound, dB, pitch], the rumble falling off slower than the blast; the sub-drop
		# never filtered, as above)
		for ly in k.get("late", []):
			_later.append([_clock + float(ly[0]), [kind, String(ly[1]), float(ly[2]) - att * 0.7, float(ly[3]), 0.05,
				"ExplNear" if String(ly[1]) == "expl_subdrop" else bus, prio, 0.0]])
	if kind == "shell" or kind == "small":
		_stats["full" if full else "body"] += 1
	# The shockwave arrives with the sound: hull thump, cockpit rumble, camera jolt, the duck.
	var reach := float(k["reach"])
	var size := float(k["size"])
	var s := size * clampf(1.0 - d / reach, 0.0, 1.0) if reach > 1.0 else (1.0 if d < 30.0 else 0.0)
	if s > 0.03:
		if jolt.is_valid() and size > 0.0:
			jolt.call(minf(s, 1.5))
		if cockpit_audio and size >= 0.6:
			cockpit_audio.boom(minf(s, 1.0))
		if size >= 0.6 and Game.bombing:
			Game.bombing.intensity = maxf(Game.bombing.intensity, clampf(s, 0.0, 1.0))
		# Duck everything else: hard on frame one, held through the peak, released smoothly.
		var dk := float(k["duck"]) * sqrt(clampf(s / maxf(minf(size, 1.0), 0.01), 0.0, 1.0))
		if dk > 0.5:
			_duck = maxf(_duck, dk)
			_duck_hold = maxf(_duck_hold, 0.08 if size < 0.6 else 0.3 + 0.4 * minf(s, 1.0))
		# Ears ringing after a huge one close by.
		if size >= 0.9 and s > 0.6:
			_voice_play(kind, "expl_ring", -20.0 + 8.0 * minf(s, 1.0), 1.0, 0.03, "ExplNear", prio - 3.0, 0.0)
	if log_events and not firing and ((kind != "shell" and kind != "small") or (w_far > 0.5 and full)):  # (the far shells too: each one heard)
		LogBatch.out("EXPL %s flash %.2f s -> heard %.2f s (delay %.2f s, %d m now / %d m at the flash), band %s, far mix %.2f, level %.1f dB, roll %.1f dB, feel %.2f%s" % [
			kind, float(e["t0"]), _clock, _clock - float(e["t0"]), int(d), int(float(e["dist0"])), bus, w_far, base, _roll_db, s,
			" (full stack)" if full else " (body only)"])


func _band(d: float) -> String:
	var name: String = BANDS[0][0]
	for b in BANDS:
		if d >= float(b[1]):
			name = b[0]
	return name


func _count(kind: String) -> int:
	var n := 0
	for k in VOICES:
		if _players[k].playing and _voice[k]["kind"] == kind:
			n += 1
	return n


func _busy() -> int:
	var n := 0
	for p in _players:
		if p.playing:
			n += 1
	return n


## One layer on a free voice, or on the least important one still sounding (older = weaker).
func _voice_play(kind: String, sound: String, db: float, pitch: float, spread: float, bus: String, prio: float, life: float) -> void:
	if db < -45.0:
		return
	var takes := _takes(sound)
	if takes.is_empty():
		return
	var score := prio + db * 0.3
	var pick := -1
	var low := INF
	for k in VOICES:
		if not _players[k].playing:
			pick = k
			break
		var v: Dictionary = _voice[k]
		var s := float(v["score"]) - (_clock - float(v["t0"])) * 2.0
		if s < low:
			low = s
			pick = k
	if pick < 0 or (_players[pick].playing and low > score):
		return
	var p := _players[pick]
	p.stop()
	p.stream = takes[randi() % takes.size()]
	p.bus = bus
	p.pitch_scale = pitch * (1.0 + randf_range(-spread, spread))
	p.volume_db = db + randf_range(-1.0, 0.5)
	p.play()
	_voice[pick] = {"kind": kind, "t0": _clock, "score": score, "life": life}


func _takes(sound: String) -> Array:
	if _bank.has(sound):
		return _bank[sound]
	var list: Array = []
	for n in range(1, 9):
		var path := "res://audio/sfx/%s_%d.mp3" % [sound, n]
		if ResourceLoader.exists(path):
			list.append(load(path))
	_bank[sound] = list
	return list
