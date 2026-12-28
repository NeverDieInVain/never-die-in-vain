extends Node3D
## The pilot's guns' dressing, kept out of the gun logic (Weapons owns this node, so it shares its
## render origin): the firing sound, a flickering muzzle light per player gun, a lingering smoke puff per
## round and barrel smoke after long bursts, spent cases tumbling out (one pooled MultiMesh for everyone's,
## the case mesh from Blender: tools/blender/shell_case.py), and the muzzle blast's pressure wave on the
## ground when the guns fire low over it (a dust ripple and dust thrown out). Positions are absolute world
## coordinates, like Weapons' tracers.
##
## The sound (tools/make_autocannon.py, the Developer 2026-10-16: "the 36 mm right now are laser pointers";
## autocannons, not rifles): every report is THUMP (the propellant: a real generated 30 mm round, a tight
## 45-95 Hz kick and an 80-120 Hz thump), CRACK (an N-wave and a snap, longer and lower the bigger the shell)
## and BOOM (the blast off the ground, a slapback); from the seat the mechanism's CLANK on top (clank(): the
## breech cycling, the frame ringing; never heard outside).
##   SEMI   each round a whole report (ac36_single_*: its own rolling echo), never the same take twice.
##   AUTO   each round layered at the gun's real rate (ac36_shot_*, ~0.45 s, the low end reset inside
##          40 ms so the rounds chug instead of droning); let go and the burst's echo rolls away (ac36_stop_*).
##   heavy  the 57 mm (ac57_*) and the 120 mm (ac120_*): their own voices, louder the bigger the calibre.
## Everything goes through the OwnGun bus (left guns via OwnGunL, right via OwnGunR: a little apart, so two
## guns are two guns, not one smeared buzz). From the seat (SPACE true) very loud but slightly muffled by
## the hull: a 12 dB/oct low-pass at 5.5 kHz and more low end; outside (chase view, on foot) deafening:
## full bandwidth, +6 dB. Under a radio line every gun dips RADIO_DUCK_DB (eased in fast, out slower).
## (No class_name: preload it, like fx_pool.gd.)

const FxPool := preload("res://scripts/fx_pool.gd")
const DefenceFxS := preload("res://scripts/defence_fx.gd")
## PARTICLES FULL (Weapons._rich_tick -> set_rich; the Developer 2026-11-11 battle effects, pass 2): the muzzle smoke and the
## blast's dust drawn as the smoke atlas's lit puffs, soft on the ground, fading as they tear apart; the wing's guns smoke too
## (other_puff: every OTHER_EVERY-th 36 mm round, the 57 / 120 mm every round, near only, never past OTHER_CAP of the pool).
var _rich_on := false
var _smoke_mats: Array = []
var _dust_mats: Array = []
var _other_n := 0
const OTHER_EVERY := 3
const OTHER_R := 600.0
const OTHER_CAP := 0.7
const CASE_MESH := "res://assets/fx/shell_case.glb"

## The player's 36 mm guns this dresses: 0 / 1 the hand guns, 2 / 3 the pylon Type-87s (pintle load "t87",
## the Developer 2026-10-15: four of the same gun, one sound: the same takes, the pylons a touch deeper and
## a little under the hands, each with its own burst tail, light, heat and smoke).
const GUNS := 4
var _gun_voice: Array[AudioStreamPlayer] = [null, null, null, null]  # (CUT_TAIL: each gun's last AUTO round)
const PYLON_PITCH := 0.9  # the pylon guns' takes pitched down a little: same gun, heavier mount, up by the ears
const PYLON_DB := -1.5
## TSF FOREFRONT-STYLE WEIGHT (the Developer 2026-11-16: ours "a bit more 'submachine' gun weak calibre"; theirs a limiter-slammed wall of
## low end): the OwnGun bus drives the guns into a soft saturation (GUN_DRIVE) and a hard limiter (GUN_LIMIT_DB ceiling, GUN_PUSH_DB in), so a
## burst sits as one dense, heavy wall; the takes themselves are boom-first (tools/make_autocannon.py BOOM_FIRST).
const GUN_SLAM := false  # (off 2026-11-16: even a light limiter smeared the CHOP crackle shut; the takes clip themselves)
const GUN_DRIVE := 0.0  # AudioEffectDistortion (atan) drive, 0 = none (was 0.45: it filled the CHOP's little silences, the crackle)
const GUN_PUSH_DB := 3.0  # into the limiter (was 8: slammed, it smeared the CHOP's gaps shut)
const GUN_LIMIT_DB := -1.5  # its ceiling
## Each AUTO round cuts the last one's tail on the same gun (their choppy "brrrt", the Developer 2026-11-16: "the sound seems to glitch and
## cut out due to the rapid fire rate"). A switch to compare: false = the rounds overlap as before. (CHOP does it its own way.)
const CUT_TAIL := false
## CHOP: MINI EXPLOSIONS CHAINED (the Developer 2026-11-16: still "tg-tg-tg-tg ... light caliber, the forefront one sounds like
## miniexplosions chained together"). Each AUTO round is two takes: its low end (ac36_low_*, under 160 Hz, its own overlapping voices:
## the weight rolls on) and the mini explosion above it (ac36_pop_*, 18-27 ms, hard-gated) on ONE shared voice for every gun, each pop
## cutting the last; the little silences between them are the crackle. false (or no pop takes): the ac36_shot rounds as before.
const CHOP := true
const CHOP_DB := 0.0  # the pops against the low layer
const LOW_DB := -1.0
## THE ELEVENLABS 36 mm TRIAL (the Developer 2026-11-23: "trial ElevenLabs ... Massive 36mm ch ... as the 36mm sound"): their
## generated burst (sound-inbox/gun sounds/) cut into single rounds, el36_round_1..8 (one each, from its onset to the next),
## and its decay as the release tail, el36_stop_1. On, CHOP plays a round slice per shot on its one voice (each cutting the
## last, so 18 a second re-makes the burst) and no low layer (the slices are the whole sound); EL36_DB on top (the files are
## capped at -0.4 dBFS, 1.8 dB short of the old burst's loudness: the gun bus's limiter takes the rest). false: as before.
const EL36_TRIAL := false  # (superseded by SS36, the Developer's pick 2026-11-23)
const EL36_DB := 1.8
var _no_low := false  # (EL36_TRIAL: the round slices alone)
## THE 36 mm FROM ONE SHOT, "A3" (the Developer 2026-11-23: their "single shot 1 test" (sound-inbox/gun sounds/) stacked into a
## burst three ways, A overlap picked, "except the tails all overlay into each other once the firing stops and it sounds odd";
## the fix A3 chosen): ss36_shot_1, the whole 1.9 s report. Every AUTO round plays it in full on the overlapping voices (no
## CHOP), SS36_DB each (an 18/s burst at the old one's loudness, -10 dB RMS); let go, every other voice of that gun's burst
## fades out in SS36_FADE s and the last round swells SS36_SWELL_DB, ringing out alone as the burst's tail (no stop take).
## SEMI rounds are the same report, SS36_SINGLE_DB. false: as before (CHOP / EL36_TRIAL).
const SS36 := false  # (off 2026-11-27, the Developer: "revert the gunshot sounds back for now": CHOP as before the trials)
## (the Developer 2026-11-23: "its far too quiet": matched by average loudness, -5.9, its rounds peaked ~6 dB under the old
## pops; now matched by peak, the gun bus's limiter (GUN_LIMIT_DB) taking the rest)
const SS36_DB := 1.0  # (was -5.9)
const SS36_SINGLE_DB := 2.0  # (was -3.7)
const SS36_FADE := 0.12
const SS36_SWELL_DB := 4.0
## M36 (the Developer 2026-11-23, "fix 2 sounds better"): the ElevenLabs "mech 1" take as the round, cut at 0.32 s (its
## clank and pulsing rumble after, "like a hydralic door closing", gone): m36_shot_1. Let go, the last round swaps on to
## m36_tail_1, the same take to 0.21 s then single shot 1's outdoor ring-out (crossfaded, level-matched), a 20 ms overlap so
## the swap never clicks. false: ss36_shot (single shot 1, A3) as before.
const M36 := true
## LOOP36 (the Developer 2026-12-10: new gun sounds in sound-inbox/gun sounds/, "Yes, trial it"): the 36 mm on AUTO is one loop per
## gun while the trigger's held (l36_loop_1: 047_Loop_32mm to 1.36 s, its last 60 ms crossfaded over its start so it runs on without a
## seam); let go and the loop fades out (LOOP36_OUT) under a release tail (l36_tail_1 / _2: 047b / 047c 36mmLong from their last
## rounds through the ring-out, at the loop's pitch). SEMI, the clank and the heavy guns as before. false (or --no-loop36, an A/B in
## one build: loop36_on()): CHOP as before.
const LOOP36 := true
const LOOP36_DB := 2.0  # (the loop's average loudness -10.1 dB vs the CHOP burst's -8.3 at 18 a second: matched)
const LOOP36_TAIL_TRIM := [1.8, 0.4]  # per tail take: their bursts sat this far under the loop's
const LOOP36_OUT := 0.03  # s
## Taps (the gun range's 1-round taps rang out at the full tail, one into the next: a rumble, not taps): a burst of LOOP36_SHORT_N
## rounds or fewer plays its tail from LOOP36_TAIL_SKIP s (past its last rounds), and every tail is down LOOP36_SHORT_DB for a
## 1-round burst, easing to 0 at 9 rounds.
const LOOP36_SHORT_N := 3
const LOOP36_TAIL_SKIP := 0.07
const LOOP36_SHORT_DB := -8.0
const LOOP36_STALE_MS := 400  # a loop with no round for this long (Weapons stopped calling update) is cut
var _loop36 := false
var _loop_takes: Array = []
var _loops: Array[AudioStreamPlayer] = []
var _loop_ms := PackedInt64Array([0, 0, 0, 0])
var _last_tail := -1
var _ss36 := false
var _m36_tail: Array = []
var _tail_p: AudioStreamPlayer
var _burst_v: Array = [[], [], [], []]  # per gun: [voice index, its use count] of this burst's rounds
var _use_n := PackedInt32Array()  # per shot voice: plays so far (a voice taken by another round since isn't faded)
var _ramps: Array = []  # [player, target dB, dB per s, stop at the end]
const SHOT_VOICES := 24  # AUTO rounds: 0.45 s takes at up to 2 x 18 + 2 x 14 a second; round-robin, oldest cut
const SINGLE_VOICES := 4  # SEMI reports (2 s each, at most 2 x SEMI_RATE a second)
const HEAVY_VOICES := 10  # the 57 mm (3 a second a pylon, 1.5 s takes) and the 120 mm's 3 s report on top
const CLANK_VOICES := 8
const BUS := "OwnGun"
const SIDE_BUS := ["OwnGunL", "OwnGunR"]
const SIDE_PAN := 0.28
## The OwnGun bus by where the pilot hears it from: [low-pass Hz, volume dB, 32 Hz, 100 Hz EQ gain dB].
## (The Developer 2026-10-16: deafening outside; very loud in the seat but muted slightly.)
const SPACE := {true: [5500.0, 0.0, 3.0, 2.5], false: [20500.0, 6.0, 1.0, 1.0]}
const RADIO_DUCK_DB := -8.0
const CARVE_DB := -2.5  # the OwnGun EQ at 3.2 kHz, in both spaces: room for the hits (FleshAudio) to cut through
const FEED_AT := 0.2  # s after a heavy round: the feed / autoloader clunk (the 57 mm's rammer, above the cockpit)
const KILL_DIP_DB := -1.0  # a kill's burst (FleshAudio) pulls the guns down this far for a moment (was -3.5: with a thwack's dip too
## the guns sank under the gore in a held burst; the Developer's note #8 2026-10-19, "death squelches seem louder than gunfire")
const SHOT_DB := Vector2(-1.0, 1.0)  # AUTO rounds' level (random in this range)
const STOP_DB := -2.0  # the release tail after a long burst (shorter: down to STOP_DB - 5)
const CLANK_DB := -9.0  # the mechanism from the seat, per 36 mm round (the 57 mm: +5, pitched down)
const CASES := 260
const CASE_LIFE := 1.6
const SMOKES := 120
const PUFF_EVERY := 2  # a lingering muzzle puff every this many 36 mm rounds per gun
## The muzzle blast on the ground (ground_blast): only this low over it (m, the muzzle's height), at most
## one ripple per gun every RIPPLE_GAP s (a held burst keeps one going without stacking 18 a second).
const RIPPLE_H := 16.0
const RIPPLE_GAP := 0.11
const RIPPLES := 24
const DUSTS := 64

var _shots: Array[AudioStreamPlayer] = []
var _singles: Array[AudioStreamPlayer] = []
var _heavy: Array[AudioStreamPlayer] = []
var _clanks: Array[AudioStreamPlayer] = []
var _shot_takes: Array = []
var _pop_takes: Array = []
var _low_takes: Array = []
var _chop: AudioStreamPlayer
var _last_pop := -1
var _last_low := -1
var _single_takes: Array = []
var _stop_takes: Array = []
var _clank_takes: Array = []
var _heavy_takes := {}  # name -> Array
var _next_shot := 0
var _next_single := 0
var _next_heavy := 0
var _next_clank := 0
var _last_take := -1
var _last_single := -1
var _tails: Array[AudioStreamPlayer] = []
var _since := PackedFloat32Array([9.0, 9.0, 9.0, 9.0])  # s since each player gun last fired
var _rounds := PackedInt32Array([0, 0, 0, 0])  # AUTO rounds in each gun's current burst (0: none owed a tail)
var _duck := 0.0
var _kill_dip := 0.0
var _feed := PackedFloat32Array([0.0, 0.0])  # per pylon side: s till its feed clunk (0: none due)
var _feed_cal := PackedFloat32Array([0.0, 0.0])
var _log_t := 0.0
var has_audio := false
var inside := true  # the pilot hears the guns from the seat (Weapons.update sets it: set_space)
var _space_set := false
var log_on := OS.get_cmdline_user_args().has("--inputlog") or OS.get_cmdline_user_args().has("--gunlog")

var _lights: Array[OmniLight3D] = []
var _light_t := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var heat := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  # barrel heat per player gun: smoke past ~0.35
var _smoke_t := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _puff_n := PackedInt32Array([0, 0, 0, 0])
var _ripple_t := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])  # per gun (4) and the pylons' heavy guns (2)

# Spent cases: parallel arrays, swap-removed; a case at rest is no longer moved.
var _case_pool
var _c_slot := PackedInt32Array()
var _c_pos := PackedVector3Array()
var _c_vel := PackedVector3Array()
var _c_axis := PackedVector3Array()  # tumble axis * rate (rad/s)
var _c_rot: Array[Basis] = []
var _c_life := PackedFloat32Array()
var _c_rest: Array[bool] = []
var _c_size := PackedFloat32Array()

# Smoke (barrel smoke and the muzzle puffs) and the ground dust: the same parallel arrays, per pool.
var _smoke_pool
var _s_slot := PackedInt32Array()
var _s_pos := PackedVector3Array()
var _s_vel := PackedVector3Array()
var _s_life := PackedFloat32Array()
var _s_max := PackedFloat32Array()
var _s_size := PackedFloat32Array()
var _s_grow := PackedFloat32Array()

var _dust_pool
var _d_slot := PackedInt32Array()
var _d_pos := PackedVector3Array()
var _d_vel := PackedVector3Array()
var _d_life := PackedFloat32Array()
var _d_max := PackedFloat32Array()
var _d_size := PackedFloat32Array()
var _d_grow := PackedFloat32Array()

# The pressure wave: a flat ring on the ground, growing and fading.
var _ring_pool
var _r_slot := PackedInt32Array()
var _r_pos := PackedVector3Array()
var _r_life := PackedFloat32Array()
var _r_max := PackedFloat32Array()
var _r_size := PackedFloat32Array()
var _r_a := PackedFloat32Array()


func _ready() -> void:
	_shot_takes = _load("ac36_shot")
	if _shot_takes.is_empty():
		_shot_takes = _load("ar_shot")
	_single_takes = _load("ac36_single")
	if _single_takes.is_empty():
		_single_takes = _load("ar_single")
	_stop_takes = _load("ac36_stop")
	if _stop_takes.is_empty():
		_stop_takes = _load("ar_stop")
	_clank_takes = _load("ac36_clank")
	_pop_takes = _load("ac36_pop")
	_low_takes = _load("ac36_low")
	if EL36_TRIAL:
		var el := _load("el36_round")
		if not el.is_empty():
			_pop_takes = el
			_no_low = true
			var es := _load("el36_stop")
			if not es.is_empty():
				_stop_takes = es
	if SS36:
		var ss := _load("m36_shot") if M36 else []
		if not ss.is_empty():
			_m36_tail = _load("m36_tail")
		else:
			ss = _load("ss36_shot")
		if not ss.is_empty():
			_ss36 = true
			_shot_takes = ss
			_single_takes = ss
			_stop_takes = []  # (the last round's own ring-out is the tail)
	if loop36_on() and not _ss36:
		var lt := _load("l36_tail")
		_loop_takes = _load("l36_loop")
		if not _loop_takes.is_empty() and not lt.is_empty():
			_loop36 = true
			_stop_takes = lt
			for s in _loop_takes:  # (looped here: the whole take, end to start)
				var wav := s as AudioStreamWAV
				if wav != null:
					wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
					wav.loop_begin = 0
					wav.loop_end = int(round(wav.get_length() * wav.mix_rate)) - 1  # (the last sample, not one past it: the mixer plays the loop's end too)
				elif s is AudioStreamOggVorbis:
					(s as AudioStreamOggVorbis).loop = true
	has_audio = not _shot_takes.is_empty()
	_ensure_bus()
	for k in SHOT_VOICES:
		_shots.append(_player())
	_use_n.resize(SHOT_VOICES)
	_tail_p = _player()  # (M36: the let-go round's ring-out)
	_chop = _player()  # (CHOP: the one voice every gun's pop goes through, on the OwnGun bus itself: centred)
	for k in SINGLE_VOICES:
		_singles.append(_player())
	for k in HEAVY_VOICES:
		_heavy.append(_player())
	for k in CLANK_VOICES:
		_clanks.append(_player("World"))  # (inside the machine with you: not through the hull's dulling)
	for i in GUNS:
		_tails.append(_player())
		_loops.append(_player())  # (LOOP36: this gun's held fire)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.38)
		l.omni_range = 34.0
		l.omni_attenuation = 1.4
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.light_volumetric_fog_energy = EnvFx.fx_fog(0.25)  # (VOLUMETRIC HAZE: the flash lights the dust round the gun)
		l.visible = false
		add_child(l)
		_lights.append(l)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.86, 0.64, 0.26)
	brass.metallic = 0.85
	brass.roughness = 0.35
	brass.emission_enabled = true
	brass.emission = Color(0.35, 0.2, 0.05)  # still hot, and it reads against the dirt
	_case_pool = FxPool.new(self, _case_mesh(), brass, CASES)
	var q := QuadMesh.new()
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.62, 0.6, 0.57, 0.28)  # (the Developer 2026-11-13: thinner, as the rich look; was 0.42)
	sm.albedo_texture = BetaMeshes.soft_dot()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.billboard_keep_scale = true
	_smoke_pool = FxPool.new(self, q, sm, SMOKES, true)  # (colours: the rich look's fade)
	var dm := sm.duplicate() as StandardMaterial3D
	dm.albedo_color = Color(0.58, 0.5, 0.38, 0.4)  # the ground's dust, thrown up by the blast
	Weather.dims(sm)
	Weather.dims(dm)
	_dust_pool = FxPool.new(self, q, dm, DUSTS, true)
	_smoke_mats = [sm, DefenceFxS.rich_billboard("blend_mix", 0.0, Color(0.6, 0.58, 0.55, 0.3))]  # (the Developer 2026-11-13: "a bit thick and hazy" at 0.5: thinner wisps)
	_dust_mats = [dm, DefenceFxS.rich_billboard("blend_mix", 0.0, Color(0.56, 0.48, 0.37, 0.4))]
	var pm := PlaneMesh.new()  # (flat on the ground, facing up)
	pm.size = Vector2(1.0, 1.0)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.72, 0.64, 0.5, 0.6)
	Weather.dims(rm)
	rm.albedo_texture = _ring_texture()
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	rm.vertex_color_use_as_albedo = true  # (the instance colour's alpha: each ring's own strength, fading)
	_ring_pool = FxPool.new(self, pm, rm, RIPPLES, true)


## The case mesh (Blender: tools/blender/shell_case.py); a plain cylinder only if the file is missing.
static func _case_mesh() -> Mesh:
	if ResourceLoader.exists(CASE_MESH):
		var sc := load(CASE_MESH) as PackedScene
		if sc != null:
			var n := sc.instantiate()
			var found: Mesh = null
			for c in n.find_children("*", "MeshInstance3D", true, false):
				found = (c as MeshInstance3D).mesh
				break
			n.free()
			if found != null:
				return found
	var cm := CylinderMesh.new()
	cm.top_radius = 0.075
	cm.bottom_radius = 0.09
	cm.height = 0.45
	cm.radial_segments = 6
	cm.rings = 1
	return cm


## A soft ring (the blast's pressure front on the dust): bright at r ~0.8, nothing inside or out.
static func _ring_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var v := exp(-pow((r - 0.78) / 0.13, 2.0)) + 0.25 * exp(-pow((r - 0.45) / 0.3, 2.0))
			img.set_pixel(x, y, Color(1, 1, 1, clampf(v, 0.0, 1.0) * clampf((1.0 - r) * 6.0, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func _player(bus := BUS) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _load(sound: String) -> Array:
	var list: Array = []
	for n in range(1, 9):
		for ext in ["wav", "ogg", "mp3"]:
			var path := XinbaContent.file("res://audio/sfx/%s_%d.%s" % [sound, n, ext])
			if ResourceLoader.exists(path):
				list.append(load(path))
				break
	return list


## The pilot's own guns' bus: into World (so it still dips under a huge blast), a low-pass and an EQ
## that set_space moves between the seat and outside; the left and right guns come in through their own
## small buses, panned a little apart.
static func _ensure_bus() -> void:
	ExplosionAudio.ensure_buses()
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		var bi := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, BUS)
		AudioServer.set_bus_send(bi, "World")
		var lp := AudioEffectLowPassFilter.new()
		lp.db = AudioEffectFilter.FILTER_12DB
		lp.resonance = 0.5
		AudioServer.add_bus_effect(bi, lp)
		AudioServer.add_bus_effect(bi, AudioEffectEQ6.new())
		if GUN_SLAM and GUN_DRIVE > 0.0:  # (after the low-pass and the EQ; set_space only touches 0 and 1)
			var dist := AudioEffectDistortion.new()
			dist.mode = AudioEffectDistortion.MODE_ATAN
			dist.drive = GUN_DRIVE
			dist.pre_gain = 0.0
			dist.post_gain = -2.0
			dist.keep_hf_hz = 16000.0
			AudioServer.add_bus_effect(bi, dist)
		if GUN_SLAM:
			var lim := AudioEffectHardLimiter.new()
			lim.pre_gain_db = GUN_PUSH_DB
			lim.ceiling_db = GUN_LIMIT_DB
			lim.release = 0.08
			AudioServer.add_bus_effect(bi, lim)
	for k in 2:
		if AudioServer.get_bus_index(SIDE_BUS[k]) == -1:
			AudioServer.add_bus()
			var si := AudioServer.bus_count - 1
			AudioServer.set_bus_name(si, SIDE_BUS[k])
			AudioServer.set_bus_send(si, BUS)
			var pan := AudioEffectPanner.new()
			pan.pan = -SIDE_PAN if k == 0 else SIDE_PAN
			AudioServer.add_bus_effect(si, pan)


## In the seat (true) or outside (false): the OwnGun bus's dulling. Weapons.update, every tick.
func set_space(seat: bool) -> void:
	if seat == inside and _space_set:
		return
	inside = seat
	_space_set = true
	var bi := AudioServer.get_bus_index(BUS)
	if bi == -1:
		return
	var v: Array = SPACE[seat]
	(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = v[0]
	AudioServer.set_bus_volume_db(bi, float(v[1]) + RADIO_DUCK_DB * _duck + KILL_DIP_DB * _kill_dip)
	var eq := AudioServer.get_bus_effect(bi, 1) as AudioEffectEQ6
	eq.set_band_gain_db(0, v[2])
	eq.set_band_gain_db(1, v[3])
	eq.set_band_gain_db(4, CARVE_DB)  # (3.2 kHz: a pocket for the flesh hits' wet top end)
	if log_on:
		LogBatch.out("GUNSPACE %s: OwnGun bus low-pass %.0f Hz, %+.1f dB, EQ 32 Hz %+.1f / 100 Hz %+.1f -> %s" % [
			"COCKPIT" if seat else "OUTSIDE", v[0], v[1], v[2], v[3], AudioServer.get_bus_name(AudioServer.get_bus_index(AudioServer.get_bus_send(bi)))])


## Pick a take, never the one just played.
static func _pick(takes: Array, last: int) -> int:
	var k := randi() % takes.size()
	if k == last and takes.size() > 1:
		k = (k + 1 + randi() % (takes.size() - 1)) % takes.size()
	return k


## SS36 let go: the burst's other voices fade out (SS36_FADE), the last round swells (SS36_SWELL_DB) and rings out alone.
func _ss36_release(i: int) -> void:
	var vs: Array = _burst_v[i]
	for k in vs.size():
		var e: Array = vs[k]
		var p := _shots[int(e[0])]
		if _use_n[int(e[0])] != int(e[1]) or not p.playing:
			continue  # (taken by a later round, or done)
		if k == vs.size() - 1 and not _m36_tail.is_empty() and _tail_p != null:
			# (M36: on to the tail take at the same place, the round's own voice out over 20 ms under it)
			for r in _ramps:
				if r[0] == _tail_p:
					_ramps.erase(r)
					break
			_tail_p.stream = _m36_tail[0]
			_tail_p.bus = p.bus
			_tail_p.pitch_scale = p.pitch_scale
			_tail_p.volume_db = p.volume_db
			_tail_p.play(p.get_playback_position() + AudioServer.get_time_since_last_mix() * p.pitch_scale)
			_ramps.append([_tail_p, p.volume_db + SS36_SWELL_DB, SS36_SWELL_DB / 0.08, false])
			_ramps.append([p, -60.0, maxf(p.volume_db + 60.0, 1.0) / 0.02, true])
		elif k == vs.size() - 1:
			_ramps.append([p, p.volume_db + SS36_SWELL_DB, SS36_SWELL_DB / 0.08, false])
		else:
			_ramps.append([p, -60.0, maxf(p.volume_db + 60.0, 1.0) / SS36_FADE, true])
	vs.clear()
	if log_on:
		LogBatch.out("GUNSND ss36 release %d gun %d: %d voices ramping" % [Time.get_ticks_msec(), i, _ramps.size()])


static func loop36_on() -> bool:
	return LOOP36 and not OS.get_cmdline_user_args().has("--no-loop36")


## LOOP36 let go: the gun's release tail at the loop's pitch and level, the loop out under it over LOOP36_OUT s.
func _loop36_release(i: int) -> void:
	var lp := _loops[i]
	var t := _tails[i]
	_last_tail = _pick(_stop_takes, _last_tail)
	t.stream = _stop_takes[_last_tail]
	t.bus = lp.bus
	t.pitch_scale = lp.pitch_scale
	# (a short burst: the ring-out alone, from past the tail's last rounds, quieter the shorter, as the old stop takes' STOP_DB - 5)
	var short := _rounds[i] <= LOOP36_SHORT_N
	t.volume_db = LOOP36_DB + float(LOOP36_TAIL_TRIM[_last_tail % LOOP36_TAIL_TRIM.size()]) + (PYLON_DB if i >= 2 else 0.0) \
		+ LOOP36_SHORT_DB * (1.0 - clampf((_rounds[i] - 1) / 8.0, 0.0, 1.0))
	t.play(LOOP36_TAIL_SKIP if short else 0.0)
	if lp.playing:
		_ramps.append([lp, -60.0, maxf(lp.volume_db + 60.0, 1.0) / LOOP36_OUT, true])
	if log_on:
		LogBatch.out("GUNSND auto-stop %d gun %d after %d rounds (loop36 tail %d, %.1f dB)" % [Time.get_ticks_msec(), i, _rounds[i], _last_tail + 1, t.volume_db])
	_rounds[i] = 0


## LOOP36: a gun's loop left running with no round for LOOP36_STALE_MS (update() stopped: the gun's gone, the view's changed) is cut.
func _process(_dt: float) -> void:
	if not _loop36:
		return
	var now := Time.get_ticks_msec()
	for i in _loops.size():
		if _loops[i].playing and now - _loop_ms[i] > LOOP36_STALE_MS:  # (its fade out is long done by now, if update ran it)
			_loops[i].stop()
			_rounds[i] = 0


func _ss36_ramps(dt: float) -> void:
	var k := 0
	while k < _ramps.size():
		var r: Array = _ramps[k]
		var p: AudioStreamPlayer = r[0]
		p.volume_db = move_toward(p.volume_db, float(r[1]), float(r[2]) * dt)
		if is_equal_approx(p.volume_db, float(r[1])) or not p.playing:
			if bool(r[3]):
				p.stop()
			_ramps.remove_at(k)
		else:
			k += 1


## A player 36 mm round: its sound, the light, heat, the lingering puff. `muzzle` is world (absolute).
## `semi`: fired on the SEMI selector (a whole single report, no burst tail). `own`: a mod gun's own takes (Equipment.sound_takes),
## a whole report each round, the oldest voice cut as the AUTO rounds'.
func player_shot(i: int, muzzle: Vector3, semi := false, dir := Vector3.ZERO, own: Array = []) -> void:
	var side: String = SIDE_BUS[i % 2]
	if has_audio:
		if not own.is_empty():
			var p := _shots[_next_shot]
			_use_n[_next_shot] += 1
			for r in _ramps:
				if r[0] == p:
					_ramps.erase(r)
					break
			_next_shot = (_next_shot + 1) % SHOT_VOICES
			p.stream = own[randi() % own.size()]
			p.bus = side
			p.pitch_scale = randf_range(0.97, 1.03)
			p.volume_db = randf_range(-1.0, 0.5)
			p.play()
			_rounds[i] = 0  # (its own tail is in the take)
		elif semi and not _single_takes.is_empty():
			var p := _singles[_next_single]
			_next_single = (_next_single + 1) % SINGLE_VOICES
			_last_single = _pick(_single_takes, _last_single)
			p.stream = _single_takes[_last_single]
			p.bus = side
			p.pitch_scale = randf_range(0.96, 1.03)
			p.volume_db = randf_range(-1.0, 0.5) + (SS36_SINGLE_DB if _ss36 else 0.0)
			p.play()
			_rounds[i] = 0  # (its own tail is in the take)
			if log_on:
				LogBatch.out("GUNSND single %d take %d gun %d" % [Time.get_ticks_msec(), _last_single + 1, i])
		elif _loop36:
			var lp := _loops[i]
			for r in _ramps:  # (still fading out from the last burst: taken back)
				if r[0] == lp:
					_ramps.erase(r)
					break
			lp.bus = side
			lp.volume_db = LOOP36_DB + (PYLON_DB if i >= 2 else 0.0)
			if _rounds[i] == 0 or not lp.playing:
				lp.stream = _loop_takes[randi() % _loop_takes.size()]
				lp.pitch_scale = randf_range(0.97, 1.03) * (PYLON_PITCH if i >= 2 else 1.0)
				lp.play()
				if log_on:
					LogBatch.out("GUNSND auto-start %d gun %d (loop36, pitch %.2f)" % [Time.get_ticks_msec(), i, lp.pitch_scale])
			_loop_ms[i] = Time.get_ticks_msec()
			_rounds[i] += 1
		elif CHOP and not _ss36 and not _pop_takes.is_empty() and (_no_low or not _low_takes.is_empty()):
			if not _no_low:
				var lp := _shots[_next_shot]  # (the low end: overlapping voices, panned with its gun)
				_next_shot = (_next_shot + 1) % SHOT_VOICES
				_last_low = _pick(_low_takes, _last_low)
				lp.stream = _low_takes[_last_low]
				lp.bus = side
				lp.pitch_scale = randf_range(0.95, 1.03) * (PYLON_PITCH if i >= 2 else 1.0)
				lp.volume_db = LOW_DB + randf_range(SHOT_DB.x, SHOT_DB.y) + (PYLON_DB if i >= 2 else 0.0)
				lp.play()
			_last_pop = _pick(_pop_takes, _last_pop)
			_chop.stream = _pop_takes[_last_pop]  # (play() restarts it: the last pop cut dead)
			_chop.pitch_scale = randf_range(0.92, 1.06) * (PYLON_PITCH if i >= 2 else 1.0)
			_chop.volume_db = CHOP_DB + randf_range(SHOT_DB.x, SHOT_DB.y) + (PYLON_DB if i >= 2 else 0.0) + (EL36_DB if _no_low else 0.0)
			_chop.play()
			_rounds[i] += 1
			if log_on and _rounds[i] == 1:
				LogBatch.out("GUNSND auto-start %d gun %d (chop)" % [Time.get_ticks_msec(), i])
		else:
			var p := _shots[_next_shot]
			if _ss36:
				_use_n[_next_shot] += 1
				(_burst_v[i] as Array).append([_next_shot, _use_n[_next_shot]])
				for r in _ramps:  # (a voice taken back from a release fade: its fade's off)
					if r[0] == p:
						_ramps.erase(r)
						break
			_next_shot = (_next_shot + 1) % SHOT_VOICES
			if CUT_TAIL and _gun_voice[i] != null and _gun_voice[i] != p and _gun_voice[i].playing:
				_gun_voice[i].stop()  # (the last round's tail cut by this one: the choppy brrrt)
			_gun_voice[i] = p
			_last_take = _pick(_shot_takes, _last_take)
			p.stream = _shot_takes[_last_take]
			p.bus = side
			p.pitch_scale = randf_range(0.95, 1.03) * (PYLON_PITCH if i >= 2 else 1.0)
			p.volume_db = randf_range(SHOT_DB.x, SHOT_DB.y) + (PYLON_DB if i >= 2 else 0.0) + (SS36_DB if _ss36 else 0.0)
			p.play()
			_rounds[i] += 1
			if log_on and _rounds[i] == 1:
				LogBatch.out("GUNSND auto-start %d gun %d" % [Time.get_ticks_msec(), i])
		clank(1.0, i)
	_since[i] = 0.0
	heat[i] = minf(heat[i] + 0.03, 1.2)
	var l := _lights[i]
	l.position = muzzle  # (this node sits at the render origin offset, like the tracers)
	l.light_energy = randf_range(7.0, 12.0) * (0.5 if inside and i >= 2 else 1.0)  # (the pylon guns' from the seat: by the eye line, Weapons._seat_flash)
	l.visible = true
	_light_t[i] = 0.06
	_puff_n[i] += 1
	if dir != Vector3.ZERO and _puff_n[i] % PUFF_EVERY == 0:
		muzzle_puff(muzzle, dir, 1.0)


## A round with its sound elsewhere (the A-10's rotaries: their roar is one loop, A10Guns): the muzzle light, the smoke and heat as player_shot's.
func silent_round(i: int, muzzle: Vector3, dir: Vector3, puff := 1.5) -> void:
	_since[i] = 0.0
	heat[i] = minf(heat[i] + 0.09, 1.2)
	var l := _lights[i]
	l.position = muzzle
	l.light_energy = randf_range(10.0, 16.0)
	l.visible = true
	_light_t[i] = 0.06
	_puff_n[i] += 1
	if dir != Vector3.ZERO and _puff_n[i] % PUFF_EVERY == 0:
		muzzle_puff(muzzle, dir, puff)


## The mechanism from the seat (never outside): the breech cycling, the frame ringing. `cal` 1 the 36 mm;
## heavier pitched down and louder. `i`: the gun (its side).
func clank(cal: float, i := 0) -> void:
	if not inside or _clank_takes.is_empty():
		return
	var p := _clanks[_next_clank]
	_next_clank = (_next_clank + 1) % CLANK_VOICES
	p.stream = _clank_takes[randi() % _clank_takes.size()]
	p.pitch_scale = randf_range(0.94, 1.06) / sqrt(maxf(cal, 0.5)) * (PYLON_PITCH if i >= 2 else 1.0)
	p.volume_db = CLANK_DB + 9.0 * clampf(cal - 1.0, 0.0, 1.4) + randf_range(-1.5, 0.5) + RADIO_DUCK_DB * _duck  # (the 57's breech: +7 dB)
	p.play()


## One of your heavy guns' reports (the 57 mm "ac57", the 120 mm "ac120") on the OwnGun bus: the seat's
## dulling or the outside's roar, ducked under the radio. `i`: the gun (0 left, 1 right). False: no takes.
func heavy(sound: String, db: float, cal: float, i := 0, pitch := 1.0) -> bool:
	if not _heavy_takes.has(sound):
		_heavy_takes[sound] = _load(sound)
	var takes: Array = _heavy_takes[sound]
	if takes.is_empty():
		return false
	var p := _heavy[_next_heavy]
	_next_heavy = (_next_heavy + 1) % HEAVY_VOICES
	p.stream = takes[randi() % takes.size()]
	p.bus = SIDE_BUS[i % 2]
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	p.volume_db = db + randf_range(-1.0, 0.5)
	p.play()
	clank(cal, i)
	_feed[i % 2] = FEED_AT * randf_range(0.9, 1.15)
	_feed_cal[i % 2] = cal
	if log_on:
		LogBatch.out("GUNSND heavy %s %+.1f dB (radio duck %.2f)" % [sound, p.volume_db, _duck])
	return true


## A kill heard (FleshAudio): the guns dip a moment under it (KILL_DIP_DB, back in ~0.15 s).
func kill_dip(k := 1.0) -> void:
	_kill_dip = maxf(_kill_dip, k)


## A lingering puff of propellant smoke at the muzzle, drifting off ahead along the bore (`k`: size,
## 1 the 36 mm; the 57 mm ~2, the 120 mm ~3.5).
func set_rich(on: bool) -> void:
	_rich_on = on
	if _smoke_pool != null:
		_smoke_pool.node.material_override = _smoke_mats[int(on)]
		_dust_pool.node.material_override = _dust_mats[int(on)]


## (rich) Another machine's gun smoking: as muzzle_puff, thinned (a held burst from three wingmen must not fog the view).
func other_puff(muzzle: Vector3, dir: Vector3, k: float) -> void:
	_other_n += 1
	if k < 1.5 and _other_n % OTHER_EVERY != 0:
		return
	if _smoke_pool.used() > int(SMOKES * OTHER_CAP) or Game.player == null or muzzle.distance_squared_to(Game.player.pos) > OTHER_R * OTHER_R:
		return
	muzzle_puff(muzzle, dir, k)


func muzzle_puff(muzzle: Vector3, dir: Vector3, k: float) -> void:
	var at := muzzle + dir * randf_range(1.5, 3.0) * k
	var v := dir * randf_range(4.0, 8.0) * sqrt(k) + Vector3(randf_range(-0.8, 0.8), randf_range(0.6, 1.6), randf_range(-0.8, 0.8))
	_smoke(at, v, randf_range(1.8, 2.6) * k * 0.75, randf_range(2.0, 3.0) * sqrt(k), 2.4)  # (0.75: thinner, both looks)


## The muzzle blast's pressure wave on the ground under a low gun: a ripple of dust spreading from below
## the muzzle and dust thrown out. `g` the gun (0-3; 4 / 5 the pylons' heavy guns), `k` its size (1 the 36 mm).
func ground_blast(g: int, muzzle: Vector3, dir: Vector3, k: float) -> void:
	if _ripple_t[g] > 0.0:
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	var ahead := flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
	var under := muzzle + ahead * 3.0 * k
	var gh := Terrain.ground(under)
	var h := muzzle.y - gh
	if h > RIPPLE_H * sqrt(k) or h < -2.0:
		return
	_ripple_t[g] = RIPPLE_GAP * (1.0 if k < 1.5 else 0.6)
	var near := 1.0 - clampf(h / (RIPPLE_H * sqrt(k)), 0.0, 1.0)  # (stronger the lower the gun)
	under.y = gh + 0.15
	var slot: int = _ring_pool.take(Transform3D(Basis.from_scale(Vector3.ONE * 2.0 * k), under))
	if slot >= 0:
		_r_slot.append(slot)
		_r_pos.append(under)
		_r_life.append(0.0)
		_r_max.append(0.38 + 0.12 * k)
		_r_size.append((10.0 + 12.0 * near) * k)
		_r_a.append(0.6 + 0.4 * near)
		(_ring_pool.mm as MultiMesh).set_instance_color(slot, Color(1, 1, 1, 0.5 + 0.5 * near))
	var n := 2 + int(near * 2.0 * minf(k, 2.0))
	for m in n:
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var at := under + out * randf_range(1.5, 4.0) * k + Vector3(0, 0.8 * k, 0)
		if _rich_on:  # (rich: bigger, fainter and longer, so the blast's dust runs together into one low skirt, not round blobs)
			_dust(at, out * randf_range(9.0, 16.0) * k + Vector3(0, randf_range(0.8, 1.6), 0), randf_range(3.8, 5.6) * k, randf_range(1.2, 1.8))
		else:
			_dust(at, out * randf_range(9.0, 16.0) * k + Vector3(0, randf_range(1.5, 3.0), 0), randf_range(2.2, 3.4) * k, randf_range(0.8, 1.3))


## A spent case out of an ejection port: `side` is the gun's outward (port) side, `fwd` its
## bore; `carry` the shooter's own velocity.
## `size`: 1 for the first-person 36 mm (drawn full size near the sensor), less for the smaller external
## models; the 57 mm's case ~1.6.
## `caseless`: a 36 mm round's (Game.cases_36 off: none, the rounds are caseless in the lore); the 57 mm's always.
func eject(port: Vector3, side: Vector3, fwd: Vector3, carry: Vector3, size := 1.0, caseless := true) -> void:
	if caseless and not Game.cases_36:
		return
	var slot: int = _case_pool.take(Transform3D(Basis(), port))
	if slot < 0:
		return
	var up := side.cross(fwd).normalized()
	var heft := 1.0 / sqrt(maxf(size, 0.5))  # (a big case comes out slower)
	_c_slot.append(slot)
	_c_pos.append(port)
	_c_vel.append(carry + (side * randf_range(7.0, 11.0) + up * randf_range(3.0, 6.0) - fwd * randf_range(0.0, 2.0)) * heft)
	_c_axis.append(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(14.0, 26.0) * heft)
	_c_rot.append(Basis(Vector3(randf(), randf(), randf()).normalized(), randf() * TAU).scaled(Vector3.ONE * size))
	_c_size.append(size)
	_c_life.append(CASE_LIFE * randf_range(0.8, 1.1) * (1.0 + 0.4 * (size - 1.0)))
	_c_rest.append(false)


## Per physics tick. `muzzle_of` gives a player gun's muzzle (absolute) for the barrel smoke.
func update(dt: float, muzzle_of: Callable) -> void:
	# (under a radio line the guns dip: RADIO_DUCK_DB, eased in fast, out slower)
	var talk: bool = Game.radio != null and not (Game.radio.current as Array).is_empty()
	var d0 := _duck + _kill_dip
	_duck = move_toward(_duck, 1.0 if talk else 0.0, dt * (6.0 if talk else 2.0))
	_kill_dip = move_toward(_kill_dip, 0.0, dt * 7.0)
	if _duck + _kill_dip != d0:
		var bi := AudioServer.get_bus_index(BUS)
		if bi != -1:
			AudioServer.set_bus_volume_db(bi, float(SPACE[inside][1]) + RADIO_DUCK_DB * _duck + KILL_DIP_DB * _kill_dip)
	for g in _ripple_t.size():
		_ripple_t[g] = maxf(_ripple_t[g] - dt, 0.0)
	if not _ramps.is_empty():
		_ss36_ramps(dt)
	for k in 2:
		if _feed[k] > 0.0:
			_feed[k] -= dt
			if _feed[k] <= 0.0:
				clank(_feed_cal[k] * 1.25, k)  # (the next round rammed home: deeper, the frame ringing)
	for i in GUNS:
		_since[i] += dt
		# AUTO let go (no round for a cycle and a half at 18 a second): the burst's echo rolls away.
		if _rounds[i] > 0 and _since[i] > 0.085 and _ss36:
			_ss36_release(i)
		if _rounds[i] > 0 and _since[i] > 0.085 and _loop36:
			_loop36_release(i)
		elif _rounds[i] > 0 and _since[i] > 0.085:
			if not _stop_takes.is_empty():
				var t := _tails[i]
				t.stream = _stop_takes[randi() % _stop_takes.size()]
				t.bus = SIDE_BUS[i % 2]
				t.volume_db = STOP_DB - 5.0 * (1.0 - clampf((_rounds[i] - 1) / 8.0, 0.0, 1.0)) + (PYLON_DB if i >= 2 else 0.0)
				t.pitch_scale = randf_range(0.97, 1.02) * (PYLON_PITCH if i >= 2 else 1.0)
				t.play()
				if log_on:
					LogBatch.out("GUNSND auto-stop %d gun %d after %d rounds, tail %.1f dB" % [Time.get_ticks_msec(), i, _rounds[i], t.volume_db])
			_rounds[i] = 0
		if _light_t[i] > 0.0:
			_light_t[i] -= dt
			if _light_t[i] <= 0.0:
				_lights[i].visible = false
			else:
				_lights[i].light_energy *= 0.6
		# Barrel smoke: a hot barrel trails grey smoke, thicker the hotter, for a while after.
		heat[i] = maxf(heat[i] - dt * (0.12 if _since[i] < 0.2 else 0.22), 0.0)
		# (and the Type-87's barrel itself, MechModel.gun_heat: once it's tinting / glowing it smokes thicker, and
		# goes on smoking as it cools)
		var w = Game.weapons
		var bh: float = (w.model as MechModel).gun_heat[i] if i < 4 and w != null and w.model != null else 0.0
		var bk := smoothstep(0.3, 0.8, bh)
		if heat[i] > 0.35 or bk > 0.0:
			_smoke_t[i] -= dt
			if _smoke_t[i] <= 0.0:
				_smoke_t[i] = minf(lerpf(0.16, 0.05, clampf((heat[i] - 0.35) / 0.65, 0.0, 1.0)) if heat[i] > 0.35 else 1.0, lerpf(0.25, 0.06, bk))
				var m: Vector3 = muzzle_of.call(i)
				_smoke(m + Vector3(randf_range(-0.2, 0.2), 0.3, randf_range(-0.2, 0.2)), Vector3(randf_range(-0.6, 0.6), randf_range(2.0, 3.5), randf_range(-0.6, 0.6)), randf_range(0.7, 1.2) * (0.6 + heat[i] * 0.5 + bk * 0.5), randf_range(1.1, 1.7) + bk * 0.6)
	if log_on:
		_log_t += dt
		if _log_t > 1.0:
			_log_t = 0.0
			LogBatch.out("GUNFX cases %d smoke %d dust %d ripples %d" % [_c_slot.size(), _s_slot.size(), _d_slot.size(), _r_slot.size()])
	_move_cases(dt)
	_move_soft(dt, _smoke_pool, _s_slot, _s_pos, _s_vel, _s_life, _s_max, _s_size, _s_grow, 0.8)
	_move_soft(dt, _dust_pool, _d_slot, _d_pos, _d_vel, _d_life, _d_max, _d_size, _d_grow, 3.5)
	_move_rings(dt)


func _smoke(at: Vector3, v: Vector3, size: float, life: float, grow := 3.0) -> void:
	var slot: int = _smoke_pool.take(Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	if slot < 0:
		return
	_s_slot.append(slot)
	_s_pos.append(at)
	_s_vel.append(v)
	_s_life.append(life)
	_s_max.append(life)
	_s_size.append(size)
	_s_grow.append(grow)


func _dust(at: Vector3, v: Vector3, size: float, life: float) -> void:
	if SimBout.live != null:
		return  # (the simulator's crude world has no dust)
	var slot: int = _dust_pool.take(Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	if slot < 0:
		return
	_d_slot.append(slot)
	_d_pos.append(at)
	_d_vel.append(v)
	_d_life.append(life)
	_d_max.append(life)
	_d_size.append(size)
	_d_grow.append(2.2)


func _move_cases(dt: float) -> void:
	var mm: MultiMesh = _case_pool.mm
	var n := _c_slot.size()
	var i := 0
	while i < n:
		_c_life[i] -= dt
		if _c_life[i] <= 0.0:
			_case_pool.put(_c_slot[i])
			n -= 1
			_c_slot[i] = _c_slot[n]
			_c_pos[i] = _c_pos[n]
			_c_vel[i] = _c_vel[n]
			_c_axis[i] = _c_axis[n]
			_c_rot[i] = _c_rot[n]
			_c_life[i] = _c_life[n]
			_c_rest[i] = _c_rest[n]
			_c_size[i] = _c_size[n]
			continue
		if not _c_rest[i]:
			var v := _c_vel[i]
			v.y -= 9.8 * dt
			var p := _c_pos[i] + v * dt
			var g := Terrain.ground(p) + 0.08 * _c_size[i]
			if p.y <= g:
				p.y = g
				if v.y < -4.0:  # one bounce, then it lies there
					v = Vector3(v.x * 0.3, -v.y * 0.25, v.z * 0.3)
					_c_axis[i] *= 0.4
				else:
					_c_rest[i] = true
					_c_rot[i] = (Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5)).scaled(Vector3.ONE * _c_size[i])
			_c_vel[i] = v
			_c_pos[i] = p
			if not _c_rest[i]:
				var ax := _c_axis[i]
				var r := ax.length()
				if r > 0.001:
					_c_rot[i] = Basis(ax / r, r * dt) * _c_rot[i]
			mm.set_instance_transform(_c_slot[i], Transform3D(_c_rot[i], p))
		i += 1
	_c_slot.resize(n)
	_c_pos.resize(n)
	_c_vel.resize(n)
	_c_axis.resize(n)
	_c_rot.resize(n)
	_c_life.resize(n)
	_c_rest.resize(n)
	_c_size.resize(n)


## Soft billboards (smoke, dust): drift with drag, spread to `grow` times, then thin away.
func _move_soft(dt: float, pool, slot: PackedInt32Array, pos: PackedVector3Array, vel: PackedVector3Array, life: PackedFloat32Array,
		mx: PackedFloat32Array, size: PackedFloat32Array, grow: PackedFloat32Array, drag: float) -> void:
	var mm: MultiMesh = pool.mm
	var n := slot.size()
	var i := 0
	while i < n:
		life[i] -= dt
		if life[i] <= 0.0:
			pool.put(slot[i])
			n -= 1
			slot[i] = slot[n]
			pos[i] = pos[n]
			vel[i] = vel[n]
			life[i] = life[n]
			mx[i] = mx[n]
			size[i] = size[n]
			grow[i] = grow[n]
			continue
		vel[i] *= maxf(1.0 - drag * dt, 0.0)
		pos[i] += vel[i] * dt
		var k := 1.0 - life[i] / mx[i]
		var sz := size[i] * (1.0 + k * grow[i]) * (1.0 - k * k)  # spreads, then thins away
		if _rich_on:
			sz = size[i] * (1.0 + k * grow[i]) * (1.0 - 0.4 * k * k)  # (rich: it tears apart instead of shrinking)
			mm.set_instance_color(slot[i], Color(1, 1, 1, 1.0 - k))
		mm.set_instance_transform(slot[i], Transform3D(Basis.from_scale(Vector3.ONE * maxf(sz, 0.01)), pos[i]))
		i += 1
	slot.resize(n)
	pos.resize(n)
	vel.resize(n)
	life.resize(n)
	mx.resize(n)
	size.resize(n)
	grow.resize(n)


func _move_rings(dt: float) -> void:
	var mm: MultiMesh = _ring_pool.mm
	var n := _r_slot.size()
	var i := 0
	while i < n:
		_r_life[i] += dt
		if _r_life[i] >= _r_max[i]:
			_ring_pool.put(_r_slot[i])
			n -= 1
			_r_slot[i] = _r_slot[n]
			_r_pos[i] = _r_pos[n]
			_r_life[i] = _r_life[n]
			_r_max[i] = _r_max[n]
			_r_size[i] = _r_size[n]
			_r_a[i] = _r_a[n]
			continue
		var k := _r_life[i] / _r_max[i]
		var sz := _r_size[i] * (0.25 + 0.75 * (1.0 - (1.0 - k) * (1.0 - k)))  # fast out, slowing
		mm.set_instance_transform(_r_slot[i], Transform3D(Basis.from_scale(Vector3(sz, 1.0, sz)), _r_pos[i]))
		mm.set_instance_color(_r_slot[i], Color(1, 1, 1, _r_a[i] * (1.0 - k) * (1.0 - k)))
		i += 1
	_r_slot.resize(n)
	_r_pos.resize(n)
	_r_life.resize(n)
	_r_max.resize(n)
	_r_size.resize(n)
	_r_a.resize(n)
