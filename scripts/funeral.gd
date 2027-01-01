class_name Funeral
extends CanvasLayer
## FIREFLIES' ending (the epilogue's "funeral" story cue; also SETTINGS > DEBUG SCENES > FIREFLIES:
## FUNERAL, scripts/funeral_scene.gd): after the depot, a chibi funeral in the lounge's 2D art style,
## outdoors: the parade ground on the Kitayama airfield under a grey sky (assets/lounge/funeral.png,
## painted in the lounge backgrounds' style: docs/art/funeral_bg_job2.json), the flag at half mast
## over the dais and its lectern at the top. Down the middle of the ground, a column of flag-draped
## coffins (Tachibana alone at its head, then her seven cadets three wide, Kirishima among them), a name
## plate at the foot of each. An honour guard of riflemen in a line down each side of the column,
## facing it, their sergeant apart. At the lectern Col. Kuze; beside the dais, silent, Lt. Gen. Arisaka
## (the Northern Front's commander, Kuze's superior, in dress uniform). At the foot of
## the column the mourners: Capt. Kurenai and her Zero wing (Kagari, Tsukikage, Hayabusa), the CP
## staff, rows of army soldiers from the line. All ChibiSprites (the lounge's live pixel chibis,
## scripts/chibi_sprite.gd) in simple uniform variants of the existing looks.
##
## The sequence (seconds): a slow pan down the coffin column from the flag to the mourners, the
## camera rising back to the lectern; "The Last Post" on a solo bugle (audio/music/last_post.ogg, a
## real performance, public domain: audio/music/last_post.CREDITS.txt) timed so its last notes fall
## just after the last volley (_bugle_at), ducked under the words; Kuze's words over the base PA
## across the parade ground (T_WORDS: data/pa_lines.json pa_fu_kuze, recorded through the lounge PA
## chain, tools/voice/pa.mjs; subtitled phrase by phrase, CAPTIONS): he names each of the dead with
## the rank they're promoted to posthumously (Tachibana to Captain, her cadets to 2nd Lt.), a light
## coming up on each coffin as it's named (NAME_MARKS: the name onsets in the take, measured with
## tools/voice/segments.py), the camera on it, the ground dimmed round it. The honour guard at port
## arms, at present arms through the words; then their three volleys into the air (the sergeant's
## "Chou-juu, KAMAE!" and "UTE!" each time, st_fu_kamae / st_fu_ute1, 2, then 1 again (UTE_TAKE): a raw shout in the open,
## no mic, tools/voice/outdoors.py, well under the PA in the mix): rifles raised on "kamae", all
## firing in unison on "ute" (recoil, muzzle flashes, smoke; one crisp volley sound with its echo
## off the hangars: audio/sfx/funeral_volley_1/2.mp3, alternating), back to port arms between, and
## present arms again for the bugle's last notes; the fade to black with them; the memorial card
## (the names and their posthumous ranks, NEVER DIE IN VAIN); then the debrief
## (Story.funeral_done), or, as a debug scene, back to the menu. Any key (Space / Enter / Esc / R)
## skips it once SKIP_AFTER s have passed.
## Costs: ~36 small SubViewports (the chibis) while it runs; the mission's 3D view is switched off
## underneath (nothing of it shows) and back on when it's done.
## Tests: with --shots=<dir>, it saves funeral_pan / funeral_names / funeral_aim / funeral_volley /
## funeral_bugle / funeral_card.

## The funeral to play: the base's 3D one (scripts/funeral_3d.gd, the Developer 2026-11-06); --old-funeral this one.
static func make() -> Node:
	if "--old-funeral" in OS.get_cmdline_user_args():
		return (load("res://scripts/funeral.gd") as GDScript).new()
	return Funeral3D.new()


const GameFiles := preload("res://scripts/game_files.gd")
const SKIP_AFTER := 4.0
const BG := "res://assets/lounge/funeral.png"
const W := 1536.0  # the background's size: the stage's frame
const H := 1024.0
const CX := 770.0  # the column's centre line
const CHIBI_K := 0.78  # the chibis' scale on this ground
const LAST_POST := "res://audio/music/last_post.ogg"
const PA_KUZE := "res://audio/lounge/pa/pa_fu_kuze.wav"
const T_WORDS := 13.0  # Kuze's words on the PA (51 s with the PA's tail); the volleys 1.5 s after them
const VOLLEY_GAP := 4.5  # "kamae" to "kamae"
const UTE_AFTER := 1.7  # each "kamae"; "ute" 1.7 s later, the rifles on its last syllable
## Which "ute" take each volley's command is (st_fu_ute<n>.wav): the third is the first's take again
## (2026-10-09, the Developer: "replace the 3rd UTE with the first one, as the first one is good").
const UTE_TAKE := {"fire1": "1", "fire2": "2", "fire3": "1"}
const VOLLEY_SFX := ["res://audio/sfx/funeral_volley_1.mp3", "res://audio/sfx/funeral_volley_2.mp3"]
## Each name in Kuze's take (s from the start of pa_fu_kuze.wav: the name's onset, after its "少尉,"),
## and whose coffin it is (COFFINS index). Re-measure on a re-record: tools/voice/segments.py <wav> 0.3 -12.
const NAME_MARKS := [[2.0, 0], [12.0, 7], [14.66, 2], [17.42, 5], [20.24, 6], [23.24, 1], [26.16, 4], [29.04, 3]]
const NAMES_END := 31.4  # (the names done: "彼らは命令を受け...")
## The subtitles, phrase by phrase (s from the start of the take).
const CAPTIONS := [[0.0, "ホタル小隊。小隊長、立花綾音中尉。大尉に特進とする。", "\"Hotaru Flight. Flight leader, First Lieutenant Ayane Tachibana: promoted posthumously to Captain.\""],
	[7.2, "以下の候補生七名を、少尉に特進とする。", "\"The following seven cadets are promoted posthumously to Second Lieutenant.\""],
	[11.3, "少尉、朝倉ひなた。", "\"Second Lieutenant Hinata Asakura.\""], [14.0, "少尉、緒方駿。", "\"Second Lieutenant Shun Ogata.\""],
	[16.8, "少尉、岩崎陽翔。", "\"Second Lieutenant Haruto Iwasaki.\""], [19.6, "少尉、藤村大地。", "\"Second Lieutenant Daichi Fujimura.\""],
	[22.6, "少尉、森下楓。", "\"Second Lieutenant Kaede Morishita.\""], [25.5, "少尉、黒沢凛。", "\"Second Lieutenant Rin Kurosawa.\""],
	[28.4, "少尉、霧島悠真。", "\"Second Lieutenant Yuma Kirishima.\""],
	[31.5, "彼らは命令を受け、その地を守り、最後の一人まで退かなかった。", "\"They were given their orders. They held their ground, and not one of them fell back.\""],
	[37.8, "その務めは、命をもって果たされた。", "\"They paid for that duty with their lives.\""],
	[41.8, "…戦において、無駄な死など、ひとつもない。", "\"...In war, no death is in vain.\""]]
const NAMES := [["HOTARU-1", "CAPT. AYANE TACHIBANA", "立花 綾音"], ["HOTARU-2", "2LT. KAEDE MORISHITA", "森下 楓"],
	["HOTARU-3", "2LT. SHUN OGATA", "緒方 駿"], ["HOTARU-4", "2LT. YUMA KIRISHIMA", "霧島 悠真"],
	["HOTARU-5", "2LT. RIN KUROSAWA", "黒沢 凛"], ["HOTARU-6", "2LT. HARUTO IWASAKI", "岩崎 陽翔"], ["HOTARU-7", "2LT. DAICHI FUJIMURA", "藤村 大地"],
	["HOTARU-8", "2LT. HINATA ASAKURA", "朝倉 ひなた"]]
## Where each coffin lies (stage px): Tachibana alone at the head, then three by three (Ogata between
## Morishita and Asakura, his oldest friend), Fujimura alone at the foot.
const COFFINS := [Vector2(770, 345), Vector2(700, 480), Vector2(770, 480), Vector2(700, 615), Vector2(770, 615), Vector2(840, 615),
	Vector2(770, 750), Vector2(840, 480)]
const ARMY := {"head": "human", "hair_style": 0, "hair": "#1e1a16", "skin": 1, "eyes": "#3a2a1a", "suit": "#6a7a4a", "suit_base": "#3e4630", "plate": "#5a6440", "glow": "#3a4030", "officer": false, "body": "male"}
const GUARD := {"head": "human", "head_row": "army_helmet", "hair_style": 0, "hair": "#1e1a16", "skin": 1, "eyes": "#3a2a1a", "suit": "#5f6b42", "suit_base": "#4a5234", "plate": "#56603c", "glow": "#3a4030", "officer": false, "body": "male"}  # (army fatigues and a steel helmet)
const CP_STAFF := {"head": "human", "hair_style": 4, "hair": "#2a2026", "skin": 0, "eyes": "#4a3a5a", "suit": "#9aa3a8", "suit_base": "#3a4250", "plate": "#6f8fb5", "glow": "#9aa3a8", "officer": false, "body": "female"}
const KUZE := {"head": "human", "head_row": "kuze_cap", "hair_style": 0, "hair": "#8a8a8e", "skin": 1, "eyes": "#3a3030", "suit": "#3e4632", "officer": true, "dress": true, "body": "male"}  # (dress uniform: peaked cap, ribbons, aiguillette, white gloves)
const GENERAL := {"head": "human", "head_row": "general_cap", "hair_style": 0, "hair": "#c8c8cc", "skin": 1, "eyes": "#2a2420", "suit": "#3e4a36", "suit_base": "#20261c", "plate": "#c9a227", "glow": "#d8c27a", "officer": true, "dress": true, "body": "male"}
const KURENAI := {"head": "human", "hair_style": 2, "hair": "#2e2240", "skin": 0, "eyes": "#8a4bd0", "suit": "#c0392b", "officer": true}
const ZERO := [{"head": "human", "hair_style": 4, "hair": "#7a2230", "skin": 1, "eyes": "#d0a030", "suit": "#c0392b", "officer": false},
	{"head": "human", "hair_style": 1, "hair": "#e8e6f0", "skin": 0, "eyes": "#c0392b", "suit": "#2c6ac0", "officer": false},
	{"head": "human", "hair_style": 0, "hair": "#2a2320", "skin": 1, "eyes": "#e0a020", "suit": "#e08a20", "officer": false}]

var s  # Story
var t := 0.0
var _stage: Node2D
var _fx: Node2D
var _people: Node2D
var _guards: Array = []  # ChibiSprite
var _rifle := []  # per guard: [kick 0..1, side (-1 left line, 1 right)]
var _flashes: Array = []  # [pos, t]
var _smoke: Array = []  # [pos, t]
var _bugle: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _bark: AudioStreamPlayer
var _crack: AudioStreamPlayer  # the volley (all the rifles at once, and its echo)
var _fired := 0
var _crack_t := INF
var _shots: Array = []  # one per guard: each rifle's own report (audio/sfx/funeral_shot_N), at its own moment
const SHOT_SFX := ["res://audio/sfx/funeral_shot_1.mp3", "res://audio/sfx/funeral_shot_2.mp3", "res://audio/sfx/funeral_shot_3.mp3",
	"res://audio/sfx/funeral_shot_4.mp3"]
const RAGGED_MIN := 0.06  # s after the sergeant's "UTE!" lands: each guard fires at its own moment in here (re-rolled every volley:
const RAGGED_MAX := 0.25  # a ragged crackle that's still one volley; the Developer, 2026-10-09)  # (the first volley's moment: its test shot)
var _vt: Array = []  # each volley's "kamae" (s)
var _bugle_at := 0.3
var _keys: Array = []  # the camera: [t, zoom, y]
## The honour guard's drill: "port" (port arms), "present" (present arms), "aim" (raised for a volley).
var _pose_from := "port"
var _pose_to := "port"
var _pose_u := 1.0
var _lit: Array = []  # per coffin: its light, 0..1
var _lit_to: Array = []
var _dim := 0.0  # the ground dimmed round the named coffin
var _speaker: ChibiSprite
var _mourners: Array = []  # ChibiSprite: everyone not in the guard (they salute the volleys)
var _plan: Array = []  # [t, what]
var _fade := 1.0
var _card := 0.0
var _card_at := INF
var _end_at := INF
var host = null  # main.gd (in a story) or the debug scene (scripts/funeral_scene.gd)
var _log := true
signal finished
var _done := false
var _shots_dir := ""
var _shot_taken := {}
var _caption_until := INF


func setup(story) -> void:
	s = story
	host = story.m
	_log = story._log
	_shots_dir = story.m.shots_dir
	if _prepping:
		_start()  # (prepared during the epilogue: prepare())
	else:
		_build()
	# The mission's world falls silent under it (the wing still fighting, the BETA still at them,
	# the self-destruct's tail): only the funeral's own sounds from here (scripts/mission_hush.gd).
	MyMusic.hold(self)  # (the player's own music waits)
	MissionHush.hush(host, self, [_crack.bus], 0.0, "the funeral")
	AudioLog.dump(get_tree(), "funeral start, hushed")


## As its own scene (the debug menu): no story, no mission underneath.
func setup_standalone(shots_dir := "") -> void:
	_shots_dir = shots_dir
	_build()


## Built ahead, hidden, while the epilogue plays (Story: its beat has a "funeral" cue): the painted ground,
## the bugle and the PA loaded on a thread, the people one a frame (each a 3D chibi in its own little
## viewport, ~2.6 ms), so the cue only shows it (built there and then it cost ~145 ms in one frame).
var _prepping := false
var _steps: Array = []  # Callables still to run: one person each
var _pre := {}  # path -> the loaded resource (held: load() hits the cache)
var _bg: Sprite2D
var _lect: Polygon2D


func prepare(story) -> void:
	s = story
	host = story.m
	_log = story._log
	_prepping = true
	visible = false
	for path in [BG, LAST_POST, PA_KUZE] + VOLLEY_SFX + SHOT_SFX:
		if ResourceLoader.exists(path) and not _pre.has(path):
			ResourceLoader.load_threaded_request(path)
			_pre[path] = null
	_build_stage(null)
	_steps = _cast_steps()


func _prep_step() -> void:
	var h0 := Hitch.t()
	var f: Callable = _steps.pop_front()
	f.call()
	var c = _people.get_child(_people.get_child_count() - 1)
	if c is ChibiSprite:
		c._vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # (hidden: not drawn every frame yet)
	Hitch.lap("funeral.prep", h0)


func _start() -> void:
	var h0 := Hitch.t()
	while not _steps.is_empty():
		_prep_step()
	for path in _pre:
		if _pre[path] == null:
			_pre[path] = ResourceLoader.load_threaded_get(path)
	for c in _people.get_children():
		if c is ChibiSprite:
			c._vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var tex: Texture2D = _pre.get(BG)
	_bg.texture = tex
	_lect.texture = tex
	_prepping = false
	visible = true
	Hitch.lap("funeral.start", h0)
	_build_rest()


func _build() -> void:
	var h0 := Hitch.t()
	_build_stage(load(BG) if ResourceLoader.exists(BG) else null)
	Hitch.lap("funeral.stage", h0)
	h0 = Hitch.t()
	for f in _cast_steps():
		f.call()
	Hitch.lap("funeral.cast", h0)
	_build_rest()


func _build_stage(tex: Texture2D) -> void:
	layer = 120
	ChibiSprite.room_off()  # (no lounge room's depth test on the parade ground: it hid the General, Kuze, a guard)
	_stage = Node2D.new()
	add_child(_stage)
	_bg = Sprite2D.new()
	_bg.texture = tex
	_bg.centered = false
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_stage.add_child(_bg)
	_stage.add_child(_Draw.new(self, "coffins"))  # (under the people: the guard and the mourners stand round them)
	_people = Node2D.new()
	_people.y_sort_enabled = true
	_stage.add_child(_people)
	_lect = _lectern(tex)
	_stage.add_child(_lect)  # (over the people: Kuze stands behind it)
	_fx = _Draw.new(self, "fx")
	_stage.add_child(_fx)
	var spot := _Draw.new(self, "spot")  # (the coffin's light: added over the dimmed ground)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	spot.material = add
	_stage.add_child(spot)
	add_child(_Draw.new(self, "over"))


func _build_rest() -> void:
	var h0 := Hitch.t()
	for c in _people.get_children():
		if c is ChibiSprite and not _guards.has(c):
			_mourners.append(c)
	for i in COFFINS.size():
		_lit.append(0.0)
		_lit_to.append(0.0)
	_bugle = _player(LAST_POST, -3.0)
	_bugle.bus = Game.music_bus()  # (SETTINGS > AUDIO: MUSIC, MUSIC VOLUME)
	_voice = _player(PA_KUZE, 1.0)  # (Kuze on the base PA: data/pa_lines.json, the lounge PA chain)
	_voice.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
	_bark = AudioStreamPlayer.new()
	_bark.bus = Game.voice_bus()
	_bark.volume_db = -9.0  # (the sergeant isn't on a mic: under the PA, the rifles over him)
	add_child(_bark)
	_crack = AudioStreamPlayer.new()
	_crack.volume_db = 0.0
	_crack.bus = _echo_bus()
	add_child(_crack)
	for i in 10:
		var sp := AudioStreamPlayer.new()
		sp.volume_db = -3.0
		sp.bus = _crack.bus
		add_child(sp)
		_shots.append(sp)
	var v0 := T_WORDS + _voice_len() + 1.5
	_vt = [v0, v0 + VOLLEY_GAP, v0 + VOLLEY_GAP * 2.0]
	var blen: float = _bugle.stream.get_length() if _bugle.stream != null else 70.0
	# The bugle's last notes just after the last volley (its crack ~0.7 s after "ute").
	_bugle_at = maxf(0.3, _vt[2] + UTE_AFTER + 0.7 + 2.5 - blen)
	_plan = [[_bugle_at, "bugle"], [T_WORDS - 0.8, "present"], [T_WORDS, "words"], [T_WORDS + _voice_len() + 0.3, "port"]]
	for m in NAME_MARKS:
		_plan.append([T_WORDS + float(m[0]), "name%d" % int(m[1])])
	_plan.append([T_WORDS + NAMES_END, "named"])
	for k in _vt.size():
		_plan.append([_vt[k], "ready"])
		_plan.append([_vt[k] + UTE_AFTER, "fire%d" % (k + 1)])
		_plan.append([_vt[k] + UTE_AFTER + 2.0, "port"])
	_plan.append([_vt[2] + UTE_AFTER + 3.4, "present"])  # (for the bugle's last notes)
	_plan.append([_vt[2] + UTE_AFTER + 3.0, "salute_off"])  # (the salutes held through the three volleys)
	_plan.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	_card_at = maxf(_bugle_at + blen + 0.8, _vt[2] + 12.0)
	_end_at = _card_at + 8.0
	_build_camera()
	get_viewport().disable_3d = true
	Hitch.lap("funeral.rest", h0)
	AudioLog.dump(get_tree(), "funeral start")  # (--audiolog: anything playing here is the mission's, leaking)
	if _log:
		LogBatch.out("FUNERAL starts (%d chibis; the words %.0f s from %.1f s; the volleys at %.1f / %.1f / %.1f s; The Last Post %.0f s from %.1f s; the card at %.0f s)" % [
			_people.get_child_count(), _voice_len(), T_WORDS, _vt[0], _vt[1], _vt[2], blen, _bugle_at, _card_at])


## The lectern, cut out of the painted ground and drawn again over the people: Kuze stands behind it,
## his legs hidden (2026-10-10, the Developer: "Kuze's legs should be obscured behind podium"). Its
## outline traced off assets/lounge/funeral.png (the box, and its wider plinth); re-trace on a repaint.
const LECTERN := [Vector2(758, 224), Vector2(793, 224), Vector2(793, 247), Vector2(796, 247), Vector2(796, 261),
	Vector2(755, 261), Vector2(755, 247), Vector2(758, 247)]
const KUZE_AT := Vector2(CX + 5, 247)  # his feet, behind the lectern (its front face hides him to the waist)


func _lectern(tex: Texture2D) -> Node2D:
	var pg := Polygon2D.new()
	pg.texture = tex
	pg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var pts := PackedVector2Array(LECTERN)
	pg.polygon = pts
	pg.uv = pts  # (the painting is drawn at the stage's origin, 1:1)
	return pg


func _player(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = Game.sfx_bus()
	if ResourceLoader.exists(path):
		p.stream = load(path)
	p.volume_db = db
	add_child(p)
	return p


func _chibi(look: Dictionary, at: Vector2, face: Vector2) -> ChibiSprite:
	var c := ChibiSprite.new(Vector2i(80, 120), look)
	c.position = at
	c.scale = Vector2(CHIBI_K, CHIBI_K)
	c.face(face)
	_people.add_child(c)
	return c


## The people (y-sorted: those further down the ground draw over those above), one Callable each.
func _cast_steps() -> Array:
	var st: Array = []
	var up := Vector2(0, -1)
	# Col. Kuze at the lectern (on the PA); the General beside the dais, silent.
	st.append(func(): _speaker = _chibi(KUZE, KUZE_AT, Vector2(0, 1)))
	st.append(func(): _chibi(GENERAL, Vector2(668, 300), Vector2(0.4, 1)))
	# The honour guard: two lines flanking the column, facing in.
	for side: float in [-1.0, 1.0]:
		for k in 5:
			st.append(func(): _guard(Vector2(CX + side * 196.0, 430 + k * 96), side))
	st.append(func(): _chibi(ARMY, Vector2(CX - 250, 360), Vector2(1, 0.3)))  # the guard's sergeant
	# The mourners at the foot of the column: Zero wing and the CP staff in front, the soldiers behind.
	st.append(func(): _chibi(KURENAI, Vector2(CX - 105, 900), up))
	for k in 3:
		st.append(func(): _chibi(ZERO[k], Vector2(CX - 35 + k * 70, 904), up))
	st.append(func(): _chibi(CP_STAFF, Vector2(CX - 200, 910), up))
	var cp2 := CP_STAFF.duplicate()
	cp2["body"] = "male"
	cp2["hair_style"] = 0
	st.append(func(): _chibi(cp2, Vector2(CX + 180, 910), up))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for row in 2:
		for i in 9:
			var lk := ARMY.duplicate()
			lk["hair_style"] = [0, 0, 4, 2][(i + row) % 4]
			lk["skin"] = (i + row) % 3
			var at := Vector2(CX - 320 + i * 80 + rng.randf_range(-8, 8) + row * 40, 968 + row * 44)
			st.append(func(): _chibi(lk, at, up))
	return st


func _guard(at: Vector2, side: float) -> void:
	var g := _chibi(GUARD, at, Vector2(-side, 0))
	g.chibi.with_rifle()  # (a 3D rifle in both hands: Chibi.drill puts the hands on it)
	g.chibi.drill = "port"
	_guards.append(g)
	_rifle.append([0.0, side])


func _process(dt: float) -> void:
	if _done:
		return
	if _prepping:
		if not _steps.is_empty():
			_prep_step()
		return
	if t < 6.0 and t + dt >= 6.0:
		AudioLog.dump(get_tree(), "funeral +6 s")
	t += dt
	while not _plan.is_empty() and t >= float(_plan[0][0]):
		_do(String(_plan.pop_front()[1]))
	_camera()
	if t < _card_at - 7.0:
		_fade = maxf(_fade - dt * 0.45, 0.0)
	else:
		_fade = minf(_fade + dt / 6.5, 1.0)  # (to black with the bugle's last note)
	if _bugle.playing:
		# Under the words, and a little under the volleys; then its last notes in full.
		var want := -3.0
		if t > T_WORDS - 1.0 and t < T_WORDS + _voice_len() + 0.8:
			want = -17.0
		elif t > _vt[0] - 0.5 and t < _vt[2] + UTE_AFTER + 2.0:
			want = -10.0
		_bugle.volume_db = move_toward(_bugle.volume_db, want, dt * 9.0)
	if t >= _card_at:
		_card = minf(_card + dt / 1.5, 1.0)
	if t >= _end_at - 1.6:
		_card = maxf(_card - dt / 1.5, 0.0)
	if t >= _end_at:
		finish()
		return
	_speaker.chibi.talking = _voice.playing
	_pose_u = minf(_pose_u + dt / 0.45, 1.0)
	var naming := t > T_WORDS + float(NAME_MARKS[0][0]) - 0.6 and t < T_WORDS + NAMES_END + 1.0
	_dim = move_toward(_dim, 1.0 if naming else 0.0, dt * 0.8)
	for i in _lit.size():
		_lit[i] = move_toward(float(_lit[i]), float(_lit_to[i]), dt * (2.5 if float(_lit_to[i]) > float(_lit[i]) else 0.5))
	for i in _rifle.size():
		_rifle[i][0] = maxf(float(_rifle[i][0]) - dt * 6.0, 0.0)
		_guards[i]._spr.position.y = float(_rifle[i][0]) * 3.0
	for i in range(_flashes.size() - 1, -1, -1):
		if t - float(_flashes[i][1]) > 0.12:
			_flashes.remove_at(i)
	for i in range(_smoke.size() - 1, -1, -1):
		if t - float(_smoke[i][1]) > 2.6:
			_smoke.remove_at(i)
	for c in get_children():
		if c is _Draw:
			c.queue_redraw()
	for c in _stage.get_children():
		if c is _Draw:
			c.queue_redraw()
	_test_shots()


## The camera: down the column from the flag to the mourners, back up to the lectern for the words,
## to each coffin as it's named (a slow glide, then still on it), back to the lectern, out to the
## whole ground for the volleys, then a slow push down the column under the bugle.
func _build_camera() -> void:
	_keys = [[0.0, 1.45, 250.0], [2.5, 1.45, 250.0], [T_WORDS - 2.0, 1.45, 860.0], [T_WORDS + 0.8, 1.3, 330.0]]
	for k in NAME_MARKS.size():
		var at := T_WORDS + float(NAME_MARKS[k][0])
		var y: float = (COFFINS[int(NAME_MARKS[k][1])] as Vector2).y + 40.0
		var nxt := T_WORDS + (float(NAME_MARKS[k + 1][0]) if k + 1 < NAME_MARKS.size() else NAMES_END)
		_keys.append([at + 1.1, 1.5, y])
		_keys.append([nxt - 0.2, 1.5, y])
	_keys.append([T_WORDS + NAMES_END + 2.5, 1.3, 330.0])
	_keys.append([T_WORDS + _voice_len() - 3.0, 1.38, 300.0])
	_keys.append([_vt[0], 1.15, 600.0])
	_keys.append([_vt[2] + 4.0, 1.15, 600.0])
	_keys.append([_card_at, 1.45, 600.0])


func _camera() -> void:
	var sw: Vector2 = get_viewport().get_visible_rect().size
	var fit := maxf(sw.x / W, sw.y / H * 0.0)  # fit the width (the ground's full breadth)
	var keys := _keys
	var z: float = keys[0][1]
	var y: float = keys[0][2]
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if t >= float(a[0]) and t < float(b[0]):
			var u := smoothstep(float(a[0]), float(b[0]), t)
			z = lerpf(float(a[1]), float(b[1]), u)
			y = lerpf(float(a[2]), float(b[2]), u)
			break
		elif t >= float(b[0]):
			z = float(b[1])
			y = float(b[2])
	var k := fit * z
	var half := sw * 0.5 / k
	var cy := clampf(y, half.y, H - half.y) if half.y * 2.0 < H else H * 0.5
	var cx := clampf(CX, half.x, W - half.x)
	_stage.scale = Vector2(k, k)
	_stage.position = sw * 0.5 - Vector2(cx, cy) * k


func _do(what: String) -> void:
	match what:
		"words":
			if _voice.stream:
				_voice.play()
				DevFlags.note("funeral", "pa_fu_kuze", _voice)
			_caption_until = T_WORDS + _voice_len() + 1.5
		"port", "present":
			_pose(what)
		"named":
			for i in _lit_to.size():
				_lit_to[i] = 0.0
		"ready":
			_play_bark("res://audio/radio/st_fu_kamae.wav")
			_pose("aim")
			if _fired == 0:
				for c in _mourners:
					c.chibi.drill = "salute"  # (everyone salutes the volleys, held through all three)
		"salute_off":
			for c in _mourners:
				c.chibi.drill = ""
		"fire1", "fire2", "fire3":
			var path := "res://audio/radio/st_fu_ute%s.wav" % UTE_TAKE[what]
			_play_bark(path)
			# The rifles crack on the command's last syllable.
			var lag := 0.0
			if ResourceLoader.exists(path):
				lag = clampf((GameFiles.sound_length(path) - 1.6) * 0.75, 0.25, 0.9)  # (tools/voice/outdoors.py adds 1.6 s of tail)
			get_tree().create_timer(lag).timeout.connect(_volley)
		"bugle":
			if _bugle.stream:
				_bugle.play()
		_:
			if what.begins_with("name"):
				var k := int(what.substr(4))
				for i in _lit_to.size():
					if float(_lit_to[i]) > 0.0:
						_lit_to[i] = 0.3  # (those named before stay faintly lit)
				_lit_to[k] = 1.0
				if _log:
					LogBatch.out("FUNERAL named %s at %.1f s" % [NAMES[k][1], t])


func _pose(p: String) -> void:
	for g in _guards:
		g.chibi.drill = p
	if p == _pose_to:
		return
	_pose_from = _pose_to
	_pose_to = p
	_pose_u = 0.0


## The subtitle for now: the phrase of Kuze's take that's being spoken.
func _caption_now() -> String:
	if t < T_WORDS or t >= _caption_until:
		return ""
	var c := ""
	for cap in CAPTIONS:
		if t - T_WORDS >= float(cap[0]) - 0.15:
			c = "%s\n%s" % [cap[1], cap[2]]
	return c


func _play_bark(path: String) -> void:
	if ResourceLoader.exists(path):
		_bark.stream = load(path)
		_bark.play()
		DevFlags.note("funeral", path.get_file().get_basename(), _bark)


## The whole guard fires as one: every rifle kicks on the same frame, one volley sound (the rifles
## together and their echo off the hangars: funeral_volley_1, _2, _1).
func _volley() -> void:
	_fired += 1
	if _crack_t == INF:
		_crack_t = t + RAGGED_MIN
	for i in _guards.size():
		# Each rifle at its own moment: its own report, kick and flash (the volley built from ten real shots,
		# the parade ground's echo on all of them: _echo_bus).
		var d := randf_range(RAGGED_MIN, RAGGED_MAX)
		var g: ChibiSprite = _guards[i]
		var sp: AudioStreamPlayer = _shots[i % _shots.size()]
		var rp: String = SHOT_SFX[(i + _fired) % SHOT_SFX.size()]
		if ResourceLoader.exists(rp):
			sp.stream = load(rp)
			sp.pitch_scale = randf_range(0.95, 1.05)
			sp.volume_db = randf_range(-5.0, -2.0)
		get_tree().create_timer(d).timeout.connect(func():
			if sp.stream != null:
				sp.play()
			_rifle[i][0] = 1.0
			g.chibi.drill_kick = 1.0
			var m := _muzzle(i)
			_flashes.append([m, t])
			_smoke.append([m, t]))
	if _log:
		LogBatch.out("FUNERAL volley %d at %.1f s" % [_fired, t])


## The volleys' bus: the parade ground's echo (a slap off the hangars and a long, rolling tail,
## ~2 s), made once.
static func _echo_bus() -> String:
	var name := "FuneralEcho"
	if AudioServer.get_bus_index(name) >= 0:
		return name
	AudioServer.add_bus()
	var bi := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bi, name)
	AudioServer.set_bus_send(bi, Game.sfx_bus())
	var dl := AudioEffectDelay.new()
	dl.tap1_active = true
	dl.tap1_delay_ms = 190.0
	dl.tap1_level_db = -7.0
	dl.tap2_active = true
	dl.tap2_delay_ms = 430.0
	dl.tap2_level_db = -12.0
	dl.feedback_active = false
	AudioServer.add_bus_effect(bi, dl)
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.92
	rv.damping = 0.35
	rv.spread = 1.0
	rv.wet = 0.42
	rv.dry = 1.0
	rv.predelay_msec = 60.0
	AudioServer.add_bus_effect(bi, rv)
	return name


func _voice_len() -> float:
	return _voice.stream.get_length() if _voice.stream != null else 24.0


func _muzzle(i: int) -> Vector2:
	var g: ChibiSprite = _guards[i]
	return g.position + g.point_2d(g.chibi.muzzle_global()) * g.scale


func _unhandled_input(e: InputEvent) -> void:
	if _done or t < SKIP_AFTER:
		return
	if e is InputEventKey and e.pressed and e.keycode in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE, KEY_R]:
		get_viewport().set_input_as_handled()
		if _log:
			LogBatch.out("FUNERAL skipped at %.1f s" % t)
		finish()


func finish() -> void:
	if _done:
		return
	_done = true
	for p in [_bugle, _voice]:
		p.stop()
	get_viewport().disable_3d = false
	finished.emit()
	if s != null:
		s.funeral_done()
	queue_free()


func _test_shots() -> void:
	if _shots_dir == "":
		return
	for pair in [["kuze", 1.6], ["pan", 7.0], ["names", T_WORDS + float(NAME_MARKS[2][0]) + 1.5], ["aim", _vt[1] + 1.0], ["volley", _crack_t + 0.03],
			["bugle", _vt[2] + 7.0], ["card", _card_at + 3.0]]:
		if t >= float(pair[1]) and not _shot_taken.has(pair[0]):
			_shot_taken[pair[0]] = true
			DirAccess.make_dir_recursive_absolute(_shots_dir)
			var path := "%s/funeral_%s.png" % [_shots_dir, pair[0]]
			if DisplayServer.get_name() != "headless":  # (nothing is drawn headless)
				get_viewport().get_texture().get_image().save_png(path)
			print("FUNERAL shot ", path)


# --- drawing ---

func draw_layer(ci: CanvasItem, which: String) -> void:
	match which:
		"coffins":
			_draw_coffins(ci)
		"fx":
			_draw_fx(ci)
		"spot":
			_draw_spot(ci)
		"over":
			_draw_over(ci)


## The coffins, end on down the column (the lid and the flag over it, the foot facing us), and the
## name plate on a little stand at each foot.
func _draw_coffins(ci: CanvasItem) -> void:
	var f := ThemeDB.fallback_font
	for i in COFFINS.size():
		var c: Vector2 = COFFINS[i]
		var w := 54.0
		var l := 84.0
		var top := c.y - l * 0.5
		ci.draw_rect(Rect2(c.x - w * 0.5 + 3, top + 5, w, l + 12), Color(0, 0, 0, 0.28))  # its shadow on the wet concrete
		ci.draw_colored_polygon(PackedVector2Array([Vector2(c.x - w * 0.42, top), Vector2(c.x + w * 0.42, top), Vector2(c.x + w * 0.5, top + l * 0.3),
			Vector2(c.x + w * 0.5, top + l), Vector2(c.x - w * 0.5, top + l), Vector2(c.x - w * 0.5, top + l * 0.3)]), Color("#5e3a26"))
		ci.draw_rect(Rect2(c.x - w * 0.5, top + l, w, 12), Color("#3e2618"))  # the foot end, toward us
		ci.draw_line(Vector2(c.x - w * 0.5, top + l + 12), Vector2(c.x + w * 0.5, top + l + 12), Color("#1e140c"), 2.0)
		# The flag over the lid, its edges hanging over the sides.
		ci.draw_colored_polygon(PackedVector2Array([Vector2(c.x - w * 0.4, top + 3), Vector2(c.x + w * 0.4, top + 3), Vector2(c.x + w * 0.54, top + l * 0.3),
			Vector2(c.x + w * 0.54, top + l - 4), Vector2(c.x - w * 0.54, top + l - 4), Vector2(c.x - w * 0.54, top + l * 0.3)]), Color("#ece9e2"))
		for k in 3:
			ci.draw_line(Vector2(c.x - w * 0.5, top + 20 + k * 26), Vector2(c.x - w * 0.36, top + 30 + k * 26), Color("#c9c5bc"), 1.0)
			ci.draw_line(Vector2(c.x + w * 0.5, top + 20 + k * 26), Vector2(c.x + w * 0.36, top + 30 + k * 26), Color("#c9c5bc"), 1.0)
		ci.draw_circle(Vector2(c.x, top + l * 0.48), 13.0, Color("#b8262c"))
		ci.draw_circle(Vector2(c.x - 16, top + 12), 3.2, Color("#f4f2ea"))  # a white flower
		ci.draw_circle(Vector2(c.x - 16, top + 12), 1.3, Color("#e2cf6a"))
		ci.draw_circle(Vector2(c.x + 18, top + l - 14), 2.6, Color("#c6e23c"))  # the flight's firefly
		var py := top + l + 15
		ci.draw_rect(Rect2(c.x - 30, py, 60, 22), Color("#24241f"))
		ci.draw_rect(Rect2(c.x - 30, py, 60, 22), Color("#b89a52").lerp(Color("#fff1b8"), float(_lit[i])), false, 1.5 + float(_lit[i]))
		var nm: Array = NAMES[i]
		ci.draw_string(f, Vector2(c.x - 30, py + 9), Lang.t(String(nm[0])), HORIZONTAL_ALIGNMENT_CENTER, 60, 8, Color("#d8c27a"))
		ci.draw_string(f, Vector2(c.x - 30, py + 19), Lang.t(String(nm[1]).get_slice(" ", String(nm[1]).get_slice_count(" ") - 1)), HORIZONTAL_ALIGNMENT_CENTER, 60, 9, Color("#ece4cc"))


func _draw_fx(ci: CanvasItem) -> void:
	if _dim > 0.0:
		ci.draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.03, 0.06, 0.42 * _dim))  # (the ground in shadow round the named coffin)
	for fl in _flashes:
		if t >= float(fl[1]):
			ci.draw_circle(fl[0], 7.0, Color(1.0, 0.85, 0.4, 0.9))
			ci.draw_circle(fl[0], 3.0, Color(1, 1, 0.9, 1))
	for sm in _smoke:
		var age := t - float(sm[1])
		if age < 0.0:
			continue
		var a := clampf(0.5 - age * 0.18, 0.0, 0.5)
		ci.draw_circle((sm[0] as Vector2) + Vector2(0, -age * 12.0), 5.0 + age * 8.0, Color(0.82, 0.82, 0.8, a))


## The light on each coffin as it's named (drawn added over the dimmed ground): a soft shaft from
## above and a pool on the flag.
func _draw_spot(ci: CanvasItem) -> void:
	for i in COFFINS.size():
		var lt := float(_lit[i])
		if lt < 0.01:
			continue
		var c: Vector2 = COFFINS[i] + Vector2(0, 8)
		var warm := Color(1.0, 0.9, 0.7)
		ci.draw_polygon(PackedVector2Array([c + Vector2(-16, -330), c + Vector2(16, -330), c + Vector2(48, 30), c + Vector2(-48, 30)]),
			PackedColorArray([Color(warm, 0.0), Color(warm, 0.0), Color(warm, 0.08 * lt), Color(warm, 0.08 * lt)]))
		for ring in 4:
			var rr := 1.0 - ring * 0.22
			var pts := PackedVector2Array()
			for k in 24:
				var a := k * TAU / 24.0
				pts.append(c + Vector2(cos(a) * 46.0 * rr, sin(a) * 62.0 * rr))
			ci.draw_colored_polygon(pts, Color(warm, 0.045 * lt))


func _draw_over(ci: CanvasItem) -> void:
	var sw: Vector2 = get_viewport().get_visible_rect().size
	var f := ThemeDB.fallback_font
	ci.draw_rect(Rect2(0, 0, sw.x, sw.y * 0.07), Color.BLACK)  # letterbox bars
	ci.draw_rect(Rect2(0, sw.y * 0.93, sw.x, sw.y * 0.07), Color.BLACK)
	var cap := _caption_now()
	if cap != "":
		var lines := cap.split("\n")
		var y := sw.y * 0.8
		ci.draw_rect(Rect2(sw.x * 0.06, y - 24, sw.x * 0.88, lines.size() * 24 + 14), Color(0, 0, 0, 0.55))
		for i in lines.size():
			ci.draw_string(f, Vector2(sw.x * 0.06, y + i * 24), Lang.t(lines[i]), HORIZONTAL_ALIGNMENT_CENTER, sw.x * 0.88, 18 if i < 1 else 16, Color("#e8e2cc") if i < 1 else Color("#c8d0d8"))
	ci.draw_rect(Rect2(Vector2.ZERO, sw), Color(0, 0, 0, _fade))
	if _card > 0.0:
		var c := Color(0.92, 0.88, 0.74, _card)
		var cy := sw.y * 0.2
		ci.draw_string(f, Vector2(0, cy), Lang.t("HOTARU FLIGHT   ホタル小隊"), HORIZONTAL_ALIGNMENT_CENTER, sw.x, 34, c)
		ci.draw_string(f, Vector2(0, cy + 34), Lang.t("THE KAMIYAMA DEPOT AND THE NISHI-SAWA, KITAYAMA VALLEY"), HORIZONTAL_ALIGNMENT_CENTER, sw.x, 15, Color(0.7, 0.72, 0.7, _card))
		ci.draw_string(f, Vector2(0, cy + 54), Lang.t("KILLED IN ACTION - PROMOTED POSTHUMOUSLY"), HORIZONTAL_ALIGNMENT_CENTER, sw.x, 13, Color(0.6, 0.62, 0.6, _card))
		for i in NAMES.size():
			var nm: Array = NAMES[i]
			ci.draw_string(f, Vector2(0, cy + 80 + i * 30), Lang.t("%s   %s   %s" % [nm[0], nm[1], nm[2]]), HORIZONTAL_ALIGNMENT_CENTER, sw.x, 18, c)
		ci.draw_string(f, Vector2(0, cy + 80 + NAMES.size() * 30 + 40), Lang.t("NEVER DIE IN VAIN"), HORIZONTAL_ALIGNMENT_CENTER, sw.x, 26, Color(0.78, 0.9, 0.3, _card))
	if t > SKIP_AFTER and _card <= 0.0 and _fade < 0.9:
		ci.draw_string(f, Vector2(sw.x - 260, sw.y - 14), Lang.t("SPACE: SKIP"), HORIZONTAL_ALIGNMENT_RIGHT, 240, 12, Color(0.6, 0.6, 0.6, 0.6))


## A layer that draws through the funeral's own drawing code.
class _Draw:
	extends Node2D
	var f
	var which := ""

	func _init(owner_f, w: String) -> void:
		f = owner_f
		which = w

	func _draw() -> void:
		f.draw_layer(self, which)
