class_name CharChat
extends Control
## The lounge conversation window, visual-novel style, two-speaker framing: E on an NPC (Capt.
## Kurenai, the Hotaru cast, Zero wing, the generated pilots) dims and blurs the room; their large
## bust stands top-right (its talk frame flaps while they speak, and it reacts to their mood) over
## their box and name plate (a typewriter reveal; click / Space / Enter to go on); YOUR pilot's
## portrait (made from your look) sits bottom-left beside your box (your last line, the text field)
## and plate; whoever doesn't have the floor dims a little. Their sheet and the backlog top-left,
## choice buttons between the boxes, and a text field to say anything: an
## LLM answers as that character (personas: data/characters.json; generated pilots: PilotGen).
## Zero wing's three and the generated pilots can be asked out from here (scripts/romance.gd,
## scripts/romance_gen.gd), with the button or in your own words (RomanceGen.detect_ask); what each
## character remembers of you goes into their prompt (scripts/char_memory.gd).
##
## Backend: OpenRouter (chat completions over HTTPS, HTTPRequest, never blocks). Whose key answers
## is AiShare's call (scripts/ai_share.gd): your own (pasted in SETTINGS > AI CHAT and kept in
## the local settings file only, else the OPENROUTER_API_KEY environment variable), else, as a guest,
## the host's relay if they share AI chat (your messages go to the host, which calls with its key and
## sends back only the reply; no key ever crosses the network), else canned in-character lines. Every
## key is registered with Crash.add_secret and never printed. The status line says which:
## "AI: your key" / "AI: host's key" / "AI: offline". History is per character, in memory only,
## for this session (never written to disk; the memory file keeps only a one-line note of it).
##
## Mood: the model starts each reply with a tag ([happy], [shy]...; MOODS), stripped from the text
## and shown on the bust (a hop, a blush tint, a droop, a shake). Authored lines carry their own.
##
## The prompt (system_prompt, docs/char_chat_prompts.md), the fixed front first (cacheable): who they are and how they talk (ChatHooks voice
## cards), the world, their dossier (CharDossier), how to answer; then per reply: the pilot and where you stand, right now (time of day), what they remember, their
## state of mind, and this reply's TOPIC HOOKS (ChatHooks: one concrete anchor for an
## open-ended line, away from what they talked about lately); a reply that breaks the validator
## (ChatHooks.check: the forbidden word, a repeated opening, the vending machine unasked) is asked for once more.
##
## Another service than OpenRouter (Ollama, any OpenAI-style one; SETTINGS > AI CHAT): AiService, called from relay().
## To swap the model: SETTINGS > AI CHAT MODEL (model(); MODEL is the default, FALLBACK_MODELS, REASONING). A call that fails on every
## model shows a canned line and COMMS STATIC on her sheet; the next message simply tries again.

signal closed
signal speaking(secs: float)  # the NPC starts a line that types out for `secs`
signal reply_done(text: String)  # an answer to something you sent has finished typing (all pages)
signal scene_finished(cid: String)  # a scripted scene (play_scene) has played to the end
signal story_done  # a story (story()) has been read to its end
signal story_choice(i: int)  # a story's question answered (story_choices)

## The default chat model (the Developer 2026-10-22: "samey"; the blind A/B in docs/char_chat_prompts.md picked it).
## The host's choice is SETTINGS > AI CHAT MODEL ([ai] model in the settings file: model()), one of MODEL_CHOICES.
const MODEL := "deepseek/deepseek-v4.1-flash-1017"  # the Developer 2026-10-31 (was gpt-6.1-sol, the 2026-10-22 blind A/B winner); 1M context
const FALLBACK_MODELS := ["openai/gpt-6.1-sol", "openai/gpt-6-sol", "google/gemini-3.8-flash", "anthropic/claude-haiku-5.5"]  # tried in turn if the model fails or answers empty (relay)
## SETTINGS > AI CHAT MODEL: [id, label] (the first is the default). Any other OpenRouter id typed into the settings file works too.
const MODEL_CHOICES := [["deepseek/deepseek-v4.1-flash-1017", "DEEPSEEK V4.1 FLASH 1017"], ["openai/gpt-6.1-sol", "GPT-6.1 SOL"], ["openai/gpt-6-sol", "GPT-6 SOL (FASTEST GOOD)"],
	["anthropic/claude-sonnet-5.5", "CLAUDE SONNET 5.5 (PRICEY)"], ["google/gemini-3.8-flash", "GEMINI 3.8 FLASH"], ["deepseek/deepseek-v4.1-flash", "DEEPSEEK V4.1 FLASH (CHEAPEST)"]]
const MODEL_SETTING := "model"
## Hidden reasoning per model (OpenRouter "reasoning.effort"): off where the model allows it, else the
## least ("none" is a 400 on Gemini 3.x and on the models where reasoning is mandatory: GPT-6.1 Sol, Sonnet 5.5,
## Grok 4.7). Left on, Haiku 5.5 thought through the whole MAX_TOKENS on the dating prompt and answered nothing
## (content null, finish "length"): "she stopped responding".
const REASONING := {"openai/gpt-6-sol": "none", "openai/gpt-6.1-sol": "minimal", "google/gemini-3.8-flash": "minimal", "anthropic/claude-haiku-5.5": "none",
	"anthropic/claude-sonnet-5.5": "minimal", "x-ai/grok-4.7": "minimal", "deepseek/deepseek-v4.1-flash": "none", "deepseek/deepseek-v4.1-flash-1017": "none"}
const ATTEMPT_TIMEOUT := 15.0  # seconds per model before the next one is tried
const STATIC_SECS := 8.0  # "COMMS STATIC" on her sheet after a failed call
const API_URL := "https://openrouter.ai/api/v1/chat/completions"
const KEY_ENV := "OPENROUTER_API_KEY"
const MAX_TOKENS := 400  # room for a real answer; the rules keep short questions short
const TEMPERATURE := 0.8
const MIN_GAP := 3.0  # seconds between sends (any character)
const MAX_REQUESTS := 0  # relay calls per session, then canned lines only (0: no cap; the Developer, 2026-10-10: tighten when more people play)
const HISTORY := 80  # messages kept per character (40 exchanges)
const MAX_INPUT := 200
const TYPE_RATE := 42.0  # characters per second, like the subtitles
const PAGE_CHARS := 150  # a dialogue-box page; longer lines go on over several (click to go on): 3 lines at SPEECH_SIZE
# The dialogue's text sizes at 720p (scaled with the window height: _fs). The backlog keeps its own.
const SPEECH_SIZE := 28  # her line
const MINE_SIZE := 22  # your last line
const PLATE_SIZE := 21  # the name plates
const PLATE_UP := 23  # her plate's top above her box's top (at 720p, _fs)
const HER_BOX_TOP := 0.46  # her box's top edge (of the window height): her bust's face must sit above it
const HER_BOX_BOTTOM := 0.705
const ME_BOX_TOP := 0.72
const TABS := ["OPTIONS", "LOG", "PROFILE"]
const MENU_SIZE := 15  # the TALK MENU's items (at 720p, _fs)
# Where a portrait's chin sits (of the square portrait's height; measured over every portrait,
# with a little margin), and how much empty room is above the heads (the bust may rise into it,
# off the top of the window). The painted cast (assets/portraits/*.png: Kurenai, the
# Hotaru cast): chins 0.53-0.58, the hair touching the top. The layered pilot portraits
# (PilotPortrait: generated pilots and yours): chins 0.62-0.71 (beards), heads from about 0.06.
const FACE_PAINTED := {"chin": 0.60, "room": 0.0}
const FACE_PAIRED := {"chin": 0.78, "room": 0.0}
const FACE_LAYERED := {"chin": 0.72, "room": 0.06}
const CONTROL_SIZE := 16  # the choice buttons, SEND / CLOSE, the text field
const DATA := "res://data/characters.json"
const MOODS := ["neutral", "happy", "shy", "sad", "annoyed", "surprised", "serious"]
const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.75, 0.3)
const DIM := Color(0.6, 0.75, 0.85)
const INK := Color(0.99, 0.98, 0.95)
const PINK := Color(1.0, 0.5, 0.66)
## THE BOARD WITHOUT A PRIME (0.6.3 playtest: "pilots that are included in a mission on the mission board,
## but with no mission primed, obsess over it and reference it constantly"). Only a PRIMED sortie (and its
## briefing / launch) is "on": the scripted lines that talk as if one is (out there, the briefing, today's
## patrol...: IMMINENT) go out unprimed at most once per MENTION_GAP s across the lounge, and then only
## MENTION_CHANCE of the time (pick_line, mention_ok); the AI chat's prompt calls an unprimed board pick
## tentative, not ordered, and only some conversations (MENTION_CHANCE) hear of it at all (system_prompt).
const IMMINENT := "(?i)(out there|briefing|sortie|patrol|tomorrow|today|tonight|launch|the board|you'll need it|first live|before a|the night before|back for dinner|just like training|we go)"
const MENTION_GAP := 120.0
const MENTION_CHANCE := 0.35
static var _mention_t := -1.0e9
static var _imminent_re: RegEx = null
## The host's relay said no (AiShare error codes): shown in your box, then a canned line.
const REFUSALS := {
	"off": "[COMMS] The host's AI relay is closed: they've stopped sharing. Canned lines only (or add your own key: SETTINGS > AI CHAT).",
	"nokey": "[COMMS] The host's AI relay is closed: they've stopped sharing. Canned lines only (or add your own key: SETTINGS > AI CHAT).",
	"cap": "[COMMS] Your allowance on the host's AI relay is spent for this session. Canned lines only (or add your own key: SETTINGS > AI CHAT).",
	"rate": "[COMMS] The host's AI relay is throttling you. Give it a minute, then try again.",
	"busy": "[COMMS] The host's AI relay is still on your last message. Try again in a moment.",
	"bad": "[COMMS] The host's AI relay couldn't take that message (too long?). Try something shorter."}
const QUICK := ["How are you holding up?", "Tell me about yourself.", "Any advice for the next sortie?"]
const TOPICS := "res://data/chat_topics.json"  # the datable pilots' quick topics, with keyless answers (_topic_answer)
const TOPIC_BUTTONS := 3
static var _topics_data := {}

const BG_SHADER := """shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.09, 0.07, 0.13, 1.0);
uniform float dim = 0.58;
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 7.0;
	vec3 c = textureLod(screen_tex, SCREEN_UV, 3.0).rgb * 0.36;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, px.y), 3.0).rgb * 0.16;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, px.y), 3.0).rgb * 0.16;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, -px.y), 3.0).rgb * 0.16;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, -px.y), 3.0).rgb * 0.16;
	float v = 1.0 - 0.55 * dot(SCREEN_UV - 0.5, SCREEN_UV - 0.5) * 2.0;
	COLOR = vec4(mix(c, tint.rgb, dim) * v + vec3(0.03, 0.015, 0.0), 1.0);
}"""
const BUST_SHADER := """shader_type canvas_item;
uniform float fade_from = 0.74;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float a = 1.0 - smoothstep(fade_from, 0.99, UV.y);
	vec2 q = (UV - vec2(0.5, 0.5)) * vec2(1.0, 0.85);
	a *= 1.0 - smoothstep(0.40, 0.56, length(q));  // a soft oval: the portrait's square backdrop melts away
	a *= smoothstep(0.0, 0.10, UV.x) * smoothstep(0.0, 0.10, 1.0 - UV.x) * smoothstep(0.0, 0.06, UV.y);
	COLOR = vec4(c.rgb, c.a * a) * COLOR;
}"""

static var _data := {}
static var _history := {}  # id -> [{role, content}] (session only)
static var _requests := 0
static var _failed_once := false  # (tests: --chat-fail-first)
static var _last_send := -100.0

var id := ""
var def := {}
var ctx := {}  # from the lounge: primed, mission, where, flown, on_wing (this character on the board's WING)
var _board_hint := false  # unprimed: this conversation knows the board's tentative pick (MENTION_CHANCE)
var greeting := ""
var accent := AMBER
var _spr: ChibiSprite  # the NPC in the world (talks while their line types out)
var _talk_cb := Callable()  # or this, for NPCs whose update() owns their talking flag
var _busy := false
var _sent: Array = []  # the messages of the request in flight (the validator's one retry: ChatHooks.check)
var _sent_text := ""
var _retried := false
var _static_t := 0.0  # COMMS STATIC shows on her sheet while > 0 (a failed call)
var _mode := "off"  # whose key answers: own | host | off (AiShare.mode)
var _k := 1.0  # the dialogue's text scale: the window height / 720 (_fs)
var _told := {}  # the host relay's refusals already explained in this window (code -> true)
# the look
var _stage: Control
var _bust: TextureRect
var _npc_tex: Texture2D
var _npc_talk_tex: Texture2D
var _swap_back: Button  # ORIGINAL (shown while a picture of the player's own is up)
var _swap_dialog: FileDialog
var _bust_home := Vector2.ZERO
var _face: Dictionary = FACE_PAINTED  # her portrait's chin and headroom (_layout_bust)
var _float_heart: HeartIcon
var _plate: PanelContainer  # her name plate (top-right, on her box)
var _plate_lbl: Label
var _me_plate: PanelContainer  # yours (bottom-left, on your box)
var _text: RichTextLabel  # her line, in her box under her bust
var _me_text: RichTextLabel  # your last line (or a thought), in your box
var _her_box: PanelContainer
var _me_box: PanelContainer
var _me_stage: Control
var _me_bust: TextureRect
var _me_home := Vector2.ZERO
var _active := "npc"  # who has the floor: npc | you (the other is dimmed)
var _more: Label
var _backlog: RichTextLabel
var _status: Label
var _lamp: Label
var _heart: HeartIcon
var _heart_lbl: Label
var _choices: VBoxContainer  # the TALK MENU's items (Buttons only: headers are disabled ones named "_hdr_*")
var _menu_scroll: ScrollContainer
var _head_mood: Label
var _tab_btns := {}
var _tab_pages := {}
var _tab := "OPTIONS"
var _menu_n := -1  # _choices' child count last dressed (_process re-dresses on a change)
var _menu_sig := ""
var _ask_map := {}  # an ASK ABOUT line -> its keyless answer
static var _seen_opts := {}  # "<cid>|<option>" chosen before this session: the rest show NEW
var _field: LineEdit
var _send_btn: Button
var _me_talk_t := 0.0
# the dialogue
var _entries: Array = []  # the backlog: [who, text, colour]
var _queue: Array = []  # lines still to show: {who: npc|you|narr, text, mood, reply, choice}
var _cur := {}  # the line in the box
var _pages: Array = []
var _page := 0
var _reveal := -1.0  # characters of this page shown while it types out (-1 = all)
var _bed_due := -1.0  # their reply carried [bed] (BedScene): seconds since their line finished showing (-1 = none)
var _wait_t := 0.0  # tests: auto-advance after a pause
var _mood := "neutral"
var _mood_t := 0.0
var _t := 0.0
var _scene := false  # a scripted scene is playing: no free input until it ends
var _visit: Array = []  # this visit's exchanges (the memory note when the window closes)
var _follow_req := ""  # "come" | "go": she comes along / heads back when the chat closes (LoungeFollow)
var _ask_sys := ""  # her system prompt as you asked her out (RomanceGen.write_lines: before the outcome's notes)
var _topics_said: Array = []  # this visit's topics (ids): the buttons move on to others


static func data() -> Dictionary:
	if _data.is_empty():
		var d = Mods.read_json(DATA)
		_data = d if d is Dictionary else {"characters": {}}
	return _data


static func has_character(cid: String) -> bool:
	return (data().get("characters", {}) as Dictionary).has(cid)


## This machine's own key (AiShare.own_key: the one saved in SETTINGS > AI CHAT, else the
## OPENROUTER_API_KEY environment variable). Registered as a secret every time it's read.
static func _relay_key() -> String:
	return AiShare.own_key()


## The chat model this machine calls with (SETTINGS > AI CHAT MODEL; a guest's requests run on the host's).
static func model() -> String:
	if not AiService.is_openrouter():
		return String(AiService.config()["model"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--chat-model="):
			return a.substr(13)
	var m := String(Game.get_setting(AiShare.SEC, MODEL_SETTING, MODEL)).strip_edges()
	return m if m != "" else MODEL


static func model_label(m := "") -> String:
	if m == "":
		m = model()
	if m == "":
		return "NONE PICKED"
	for c in MODEL_CHOICES:
		if String(c[0]) == m:
			return String(c[1])
	return m.to_upper()


## SETTINGS > AI CHAT MODEL: the next (d 1) or previous (d -1) of MODEL_CHOICES.
static func cycle_model(d: int) -> void:
	if not AiService.is_openrouter():
		AiService.cycle_model(d)
		return
	var i := 0
	for k in MODEL_CHOICES.size():
		if String(MODEL_CHOICES[k][0]) == model():
			i = k
	Game.set_setting(AiShare.SEC, MODEL_SETTING, String(MODEL_CHOICES[posmod(i + d, MODEL_CHOICES.size())][0]))


static func quota_left() -> bool:
	return MAX_REQUESTS <= 0 or _requests < MAX_REQUESTS


static func count_request() -> void:
	_requests += 1


static func clear_history() -> void:
	_history.clear()
	ChatLog.reset()  # (what's in the chat logs so far is recall's now: scripts/chat_log.gd)


# --- building the window ---

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


## Opens on character `cid`. `spr` = their chibi (shown if they have no portrait; talks while
## they do); `talk_cb(secs)` = make them talk instead (captain / cast own their talking flag).
## context["scene"] = [[mood, text], ...]: play that scripted scene instead of a greeting (play_scene).
func open(cid: String, greet: String, context: Dictionary, spr: ChibiSprite = null, talk_cb := Callable()) -> void:
	id = cid
	ctx = context
	_spr = spr
	_talk_cb = talk_cb
	def = (data().get("characters", {}) as Dictionary).get(cid, {})
	if def.is_empty():
		def = PilotGen.chat_def(cid)  # "gen:<id>": a generated pilot (scripts/pilot_gen.gd)
	if def.is_empty():
		def = {"sheet": {"name": cid.to_upper()}, "persona": "You are a TSF pilot stationed at this base.", "canned": ["..."]}
	var sheet: Dictionary = def.get("sheet", {})
	if sheet.has("accent"):
		accent = Color.html(String(sheet["accent"]))
	elif sheet.get("look", {}).has("suit"):
		accent = Color.html(String(sheet["look"]["suit"])).lightened(0.25)
	greeting = greet
	var rg := Romance.greet(cid)  # Zero wing and the generated pilots greet you as where you stand with them
	if not rg.is_empty():
		greeting = "[%s] %s" % [rg[0], rg[1]]
	if greeting == "":
		var g: Array = alive_lines(def.get("greet", def.get("canned", ["..."])))
		greeting = pick_line(g, bool(ctx.get("primed", false)))
	# (unprimed: does this conversation hear of the board's pick at all? Rolled once per opening)
	_board_hint = bool(ctx.get("primed", false)) or imminent(greeting) or mention_ok()
	_mode = AiShare.mode()
	var tree := Engine.get_main_loop() as SceneTree
	_k = clampf(tree.root.get_visible_rect().size.y / 720.0, 1.0, 2.5) if tree else 1.0
	_build()
	ChatLog.begin(id, String(ctx.get("where", "the pilots' lounge")))  # (SAVE CHAT LOGS: this chat's header in the file)
	if not _history.has(id):
		_history[id] = []
	for m in _history[id]:  # carry on where you left off (in the backlog)
		_entries.append([_you_name() if m["role"] == "user" else _short_name(), m["content"], CYAN if m["role"] == "user" else accent])
	if context.has("story"):
		story(context["story"])
	elif context.has("scene"):
		play_scene(context["scene"])
	else:
		var ms := _mood_split(greeting)
		_say("npc", ms[1], ms[0], false)
		_field.grab_focus.call_deferred()
	_refresh_backlog()


func _build() -> void:
	var sheet: Dictionary = def.get("sheet", {})
	# The room behind, blurred and dimmed.
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = BG_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	bg.material = mat
	add_child(bg)
	# Two-speaker framing: her bust top-right with her box under it (her lines), yours bottom-left
	# with your box beside it (your lines and the input); her sheet and the backlog top-left.
	var filt := _pick_faces()
	_stage = _stage_at(0.555, 0.995, 0.0, 0.72)
	_bust = _bust_in(_stage, _npc_tex, filt, 0.70)
	_stage.resized.connect(_layout_bust)
	_float_heart = HeartIcon.new(22.0)
	_float_heart.visible = false
	_stage.add_child(_float_heart)
	if not ctx.has("story"):
		_build_swap()
	# You, bottom-left: your pilot's portrait (made from your look, like the generated pilots').
	_me_stage = _stage_at(0.0, 0.215, 0.5, 1.0)
	_me_bust = _bust_in(_me_stage, PilotPortrait.texture(Pilots.me.get("look", {})), CanvasItem.TEXTURE_FILTER_LINEAR, 0.78)
	_me_bust.flip_h = true  # (facing her)
	PilotPortrait.texture(Pilots.me.get("look", {}), true)  # (the mouth-open frame made now: made when you first spoke, it flashed up blank)
	_me_stage.resized.connect(_layout_bust)
	_layout_bust.call_deferred()
	# Top-left: her name line, then the TALK MENU with its tabs (OPTIONS: what you can say, by category,
	# numbered; LOG: the backlog; PROFILE: her sheet). The Developer 2026-10-22: the old row of buttons
	# between the boxes had no room for more options. The menu scrolls; 1-9 pick (the field empty), Tab
	# switches tabs, the wheel scrolls; it never covers the dialogue boxes.
	var left := VBoxContainer.new()
	left.name = "TalkMenu"
	left.anchor_left = 0.025
	left.anchor_right = 0.535
	left.anchor_top = 0.03
	left.anchor_bottom = 0.445
	left.add_theme_constant_override("separation", _fs(4))
	add_child(left)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", _box(Color(0.05, 0.05, 0.09, 0.82), Color(accent, 0.55), 10, _fs(8)))
	left.add_child(head)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", _fs(8))
	head.add_child(top)
	var nm := _label(String(sheet.get("name", id.to_upper())), _fs(18), accent)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	top.add_child(nm)
	_head_mood = _label("", _fs(12), DIM)
	top.add_child(_head_mood)
	_heart = HeartIcon.new(float(_fs(14)))
	_heart.col = PINK
	top.add_child(_heart)
	_lamp = _label("", _fs(12), AMBER)
	top.add_child(_lamp)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", _fs(4))
	left.add_child(tabs)
	for tn in TABS:
		var tb := _tab_button(tn)
		tabs.add_child(tb)
		_tab_btns[tn] = tb
	var tab_hint := _label("TAB", _fs(10), Color(DIM, 0.6))
	tab_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tabs.add_child(tab_hint)
	var pages := PanelContainer.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_theme_stylebox_override("panel", _box(Color(0.03, 0.03, 0.06, 0.72), Color(accent, 0.3), 8, _fs(6)))
	left.add_child(pages)
	# OPTIONS: the menu (the buttons go in _choices; _dress_menu numbers them, headers between categories)
	_menu_scroll = ScrollContainer.new()
	_menu_scroll.name = "Options"
	_menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pages.add_child(_menu_scroll)
	_choices = VBoxContainer.new()
	_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choices.add_theme_constant_override("separation", _fs(3))
	_menu_scroll.add_child(_choices)
	# PROFILE: her sheet
	var prof := ScrollContainer.new()
	prof.name = "Profile"
	prof.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pages.add_child(prof)
	_tab_pages["PROFILE"] = prof
	_tab_pages["OPTIONS"] = _menu_scroll
	var cv := VBoxContainer.new()
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_theme_constant_override("separation", 3)
	prof.add_child(cv)
	cv.add_child(_label("%s   \"%s\"%s" % [sheet.get("rank", ""), _shown_callsign(String(sheet.get("callsign", ""))),
		("   ·   " + String(sheet.get("unit", ""))) if String(sheet.get("unit", "")) != "" else ""], 13, Color(0.9, 0.9, 0.95)))
	var pcl := PilotRanks.cast_class(id)
	if pcl != "":
		# PILOT CLASS (scripts/pilot_ranks.gd): their badge, and for a roster pilot how far to the next
		var pl := _label("%s%s" % [PilotRanks.name(pcl), ("   ·   " + String(sheet["progress"])) if sheet.has("progress") else ""], 12, PilotRanks.colour(pcl))
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pl.name = "class_line"
		cv.add_child(pl)
	if String(sheet.get("bio", "")) != "":
		var b := _label(String(sheet["bio"]), 12, Color(0.8, 0.82, 0.86))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(b)
	var stats: Dictionary = sheet.get("stats", {})
	if not stats.is_empty():
		var parts := PackedStringArray()
		for k in stats:
			parts.append("%s %s" % [String(k), String(stats[k])])
		var st := _label("   ·   ".join(parts), 11, Color(accent, 0.85))
		st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(st)
	var mst := PilotMood.state_of(id)  # a roster pilot's mood (scripts/pilot_mood.gd): a word, quietly, and what it's from
	if mst["label"] != "":
		var ml := _label("%s   ·   %s" % [mst["word"], String(mst["card"])] if String(mst["card"]) != "" else String(mst["word"]), 12, Color.html(String(mst["colour"])) if String(mst["colour"]) != "" else DIM)
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ml.name = "mood_line"
		cv.add_child(ml)
		_head_mood.text = String(mst["word"])
		if String(mst["colour"]) != "":
			_head_mood.add_theme_color_override("font_color", Color.html(String(mst["colour"])))
	for t in PilotMood.traits_of(id):  # earned traits, with their cause: "SOMBRE: lost HAYABUSA, sortie 14"
		var tl := _label(PilotMood.trait_line(t), 11, Color(0.92, 0.82, 0.6) if String(PilotMood.trait_def(String(t.get("id", ""))).get("kind", "")) != "love" else Color(1.0, 0.72, 0.82))
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.name = "trait_line"
		cv.add_child(tl)
	_heart_lbl = _label("", 12, PINK)
	_heart_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(_heart_lbl)
	_status = _label("", _fs(11), DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_status)
	_set_status()
	_update_heart()
	# LOG: the backlog
	_backlog = RichTextLabel.new()
	_backlog.name = "Log"
	_backlog.bbcode_enabled = true
	_backlog.scroll_following = true
	_backlog.selection_enabled = false
	_backlog.add_theme_font_override("normal_font", Game.font)
	_backlog.add_theme_font_size_override("normal_font_size", _fs(12))
	pages.add_child(_backlog)
	_tab_pages["LOG"] = _backlog
	_show_tab("OPTIONS")
	# Her box: under her bust, reaching left; her name plate on its top-right corner.
	_her_box = PanelContainer.new()
	_her_box.anchor_left = 0.245
	_her_box.anchor_right = 0.975
	_her_box.anchor_top = HER_BOX_TOP
	_her_box.anchor_bottom = HER_BOX_BOTTOM
	_her_box.add_theme_stylebox_override("panel", _box(Color(0.03, 0.03, 0.06, 0.95), Color(accent, 0.8), 12, _fs(16)))
	_her_box.gui_input.connect(_box_click)
	add_child(_her_box)
	var trow := HBoxContainer.new()
	_her_box.add_child(trow)
	_text = _rich(SPEECH_SIZE)
	_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (both: Lang.whole() in the pages; an AI's or a player's own words are never picked at)
	_text.bbcode_enabled = true  # (_fmt: *actions* in italics)
	trow.add_child(_text)
	_more = _label("▼", _fs(18), accent)
	_more.size_flags_vertical = Control.SIZE_SHRINK_END
	_more.visible = false
	trow.add_child(_more)
	_plate = _name_plate(_short_name(), accent, 0.95, HER_BOX_TOP, true)
	_plate_lbl = _plate.get_meta("label")
	# Your box: beside your portrait; your last line, then the input; your plate top-left. (The choices
	# no longer sit in a row between the boxes: they're the TALK MENU, top-left.)
	_me_box = PanelContainer.new()
	_me_box.anchor_left = 0.2
	_me_box.anchor_right = 0.975
	_me_box.anchor_top = ME_BOX_TOP
	_me_box.anchor_bottom = 0.98
	_me_box.add_theme_stylebox_override("panel", _box(Color(0.03, 0.04, 0.07, 0.95), Color(CYAN, 0.7), 12, _fs(14)))
	_me_box.gui_input.connect(_box_click)
	add_child(_me_box)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", _fs(6))
	_me_box.add_child(bv)
	_me_text = _rich(MINE_SIZE)
	_me_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_me_text.bbcode_enabled = true
	bv.add_child(_me_text)
	var in_row := HBoxContainer.new()
	in_row.add_theme_constant_override("separation", _fs(8))
	bv.add_child(in_row)
	_field = LineEdit.new()
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.max_length = MAX_INPUT
	_field.placeholder_text = "Say something...   (Enter sends · 1-9 picks from the menu · Space goes on · Esc closes)"
	_field.add_theme_font_override("font", Game.font)
	_field.add_theme_font_size_override("font_size", _fs(CONTROL_SIZE))
	_field.add_theme_color_override("font_color", INK)
	_field.add_theme_color_override("font_placeholder_color", Color(0.7, 0.76, 0.84, 0.75))
	_field.add_theme_stylebox_override("normal", _box(Color(0.0, 0.0, 0.0, 0.5), Color(CYAN, 0.45), 6, _fs(7)))
	_field.add_theme_stylebox_override("focus", _box(Color(0.0, 0.0, 0.0, 0.5), Color(CYAN, 0.9), 6, _fs(7)))
	_field.text_submitted.connect(func(t: String): submit(t))
	_field.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			_field.accept_event()
			closed.emit())
	in_row.add_child(_field)
	_send_btn = _button("SEND", CYAN, func(): submit(_field.text))
	in_row.add_child(_send_btn)
	in_row.add_child(_button("CLOSE", DIM, func(): closed.emit()))
	_me_plate = _name_plate(_you_name(), CYAN, 0.225, ME_BOX_TOP, false)
	_build_choices()


## Their portrait (and its mouth-open frame): the painted one, a custom character's, a recoloured one or their chibi, with
## the player's own picture over any of them. Returns the texture filter it wants.
func _pick_faces() -> int:
	var sheet: Dictionary = def.get("sheet", {})
	_npc_tex = null
	_npc_talk_tex = null
	var portrait := String(sheet.get("portrait", ""))
	var casual: bool = ctx.get("base_outfit", "") == "casual"
	var paired := portrait != "" and PilotPortrait.variant("res://assets/portraits/" + portrait, "_casual")
	if paired and casual:
		portrait += "_casual"
	var path := "res://assets/portraits/%s.png" % portrait
	if portrait != "" and ResourceLoader.exists(path):
		_npc_tex = load(path)
		var base := path.trim_suffix(".png")
		_npc_talk_tex = load(base + "_talk.png") if PilotPortrait.variant(base, "_talk") else null
	_face = FACE_PAIRED if paired else FACE_PAINTED
	var own := CustomPilots.face("zero:" + id)  # (a player's own character in a Zero wing pilot's place: scripts/custom_pilots.gd)
	if own != null:
		_face = FACE_LAYERED
		_npc_tex = own
		_npc_talk_tex = CustomPilots.face("zero:" + id, true)
	if _npc_tex == null and sheet.has("look"):
		var lk: Dictionary = sheet["look"]
		_face = FACE_PAIRED if PilotPortrait.paired_path(String(lk.get("portrait", ""))) != "" else FACE_LAYERED
		_npc_tex = PilotPortrait.texture(lk, false, casual)
		_npc_talk_tex = PilotPortrait.texture(lk, true, casual)
	var filt := CanvasItem.TEXTURE_FILTER_LINEAR
	if _npc_tex == null and _spr != null and _spr._spr != null:  # no portrait: their chibi
		_npc_tex = _spr._spr.texture
		filt = CanvasItem.TEXTURE_FILTER_NEAREST
	var swap := PortraitSwap.face(_swap_key())  # (the player's own picture of them)
	if swap != null:
		_face = FACE_LAYERED
		_npc_tex = swap
		_npc_talk_tex = null
		filt = CanvasItem.TEXTURE_FILTER_LINEAR
	return filt


# --- CHANGE PICTURE (scripts/portrait_swap.gd): only on this machine ---

func _swap_key() -> String:
	var portrait := String((def.get("sheet", {}) as Dictionary).get("portrait", ""))
	return PortraitSwap.key_of(id, portrait if ResourceLoader.exists("res://assets/portraits/%s.png" % portrait) else "")


func _build_swap() -> void:
	var row := HBoxContainer.new()
	row.name = "Swap"
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, _fs(10))
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.add_theme_constant_override("separation", _fs(4))
	_stage.add_child(row)
	_swap_back = _small_button("ORIGINAL", "Put their own portrait back", func():
		if PortraitSwap.clear_picture(_swap_key()):
			_reface())
	row.add_child(_swap_back)
	row.add_child(_small_button("CHANGE PICTURE", "Choose a picture for them. Only you see it.", _ask_picture))
	_swap_back.visible = PortraitSwap.has(_swap_key())


func _small_button(t: String, tip: String, cb: Callable) -> Button:
	var b := _button(t, DIM, cb)
	b.add_theme_font_size_override("font_size", _fs(11))
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE  # (the text field keeps the keys)
	return b


## Windows' own file window.
func _ask_picture() -> void:
	if _swap_dialog == null:
		_swap_dialog = FileDialog.new()
		_swap_dialog.use_native_dialog = true
		_swap_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_swap_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_swap_dialog.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp,*.bmp;Pictures"])
		_swap_dialog.title = "Choose a picture"
		_swap_dialog.file_selected.connect(_pictured)
		add_child(_swap_dialog)
	_swap_dialog.popup_centered(Vector2i(900, 600))


func _pictured(path: String) -> void:
	var why := PortraitSwap.set_picture(_swap_key(), path)
	if why != "":
		_status.text = "Couldn't use it: %s." % why
		return
	_set_status()
	_reface()


func _reface() -> void:
	_bust.texture_filter = _pick_faces() as CanvasItem.TextureFilter
	_bust.texture = _npc_tex
	_swap_back.visible = PortraitSwap.has(_swap_key())
	_layout_bust()


## A size given at 720p, scaled with the window (the boxes scale with it by their anchors).
func _fs(px: float) -> int:
	return roundi(px * _k)


func _box_click(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		advance()


func _stage_at(l: float, r: float, t: float, b: float) -> Control:
	var c := Control.new()
	c.anchor_left = l
	c.anchor_right = r
	c.anchor_top = t
	c.anchor_bottom = b
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _bust_in(stage: Control, tex: Texture2D, filt: int, fade_from: float) -> TextureRect:
	var b := TextureRect.new()
	b.texture = tex
	b.texture_filter = filt
	b.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	b.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = BUST_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("fade_from", fade_from)
	b.material = mat
	stage.add_child(b)
	return b


## A dialogue text: `size` at 720p, scaled with the window (_fs); a soft dark outline and shadow
## so it reads over any bust or room behind.
func _rich(size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = false
	r.fit_content = false
	r.scroll_active = false
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_override("normal_font", Game.font)
	r.add_theme_font_size_override("normal_font_size", _fs(size))
	r.add_theme_color_override("default_color", INK)
	r.add_theme_constant_override("line_separation", _fs(7))
	r.add_theme_constant_override("outline_size", maxi(_fs(3), 2))
	r.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.02, 0.55))
	r.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.6))
	r.add_theme_constant_override("shadow_offset_x", 1)
	r.add_theme_constant_override("shadow_offset_y", maxi(_fs(2), 1))
	r.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	return r


## A name plate over a box's top edge at (ax, ay): right = its right end there (hers), else its left.
func _name_plate(t: String, col: Color, ax: float, ay: float, right: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.anchor_left = ax
	p.anchor_right = ax
	p.anchor_top = ay
	p.anchor_bottom = ay
	p.offset_top = -_fs(PLATE_UP)
	p.offset_bottom = _fs(16)
	var w := ceilf(Game.font.get_string_size(Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(PLATE_SIZE)).x) + _fs(40)
	if right:
		p.offset_left = -w
	else:
		p.offset_right = w
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _box(col, col.lightened(0.3), 8, 0))
	add_child(p)
	var pm := MarginContainer.new()
	for side in ["left", "right"]:
		pm.add_theme_constant_override("margin_" + side, _fs(16))
	p.add_child(pm)
	var l := _label(t, _fs(PLATE_SIZE), Color(0.04, 0.03, 0.06))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pm.add_child(l)
	p.set_meta("label", l)
	return p


## Her bust: sized and lifted so her chin clears the top of her name plate (and so her box) with
## room for the sad droop, rising into the portrait's empty headroom; the rest of her goes on down
## behind her box, fading out there. Centred in her stage. Yours: bottom-left in yours.
func _layout_bust() -> void:
	var s := _stage.size
	var chin := float(_face["chin"])
	var room := float(_face["room"])
	var clear := size.y * HER_BOX_TOP - _fs(PLATE_UP) - _fs(4) - 8.0  # (8: the sad droop, _animate_bust)
	var side := minf(minf(s.x, s.y), clear / (chin - room))
	_bust.size = Vector2(side, side)
	_bust.pivot_offset = Vector2(side * 0.5, side)
	_bust_home = Vector2((s.x - side) * 0.5, -room * side)
	_bust.position = _bust_home
	var under := (size.y * HER_BOX_TOP - _bust_home.y) / side  # (the portrait's row at her box's top)
	(_bust.material as ShaderMaterial).set_shader_parameter("fade_from", clampf(under, 0.6, 0.9))
	var ms := _me_stage.size
	var mside := minf(ms.x * 1.15, ms.y)
	_me_bust.size = Vector2(mside, mside)
	_me_bust.pivot_offset = Vector2(mside * 0.5, mside)
	_me_home = Vector2(-mside * 0.06, ms.y - mside)
	_me_bust.position = _me_home


func _box(bg: Color, border: Color, radius: int, margin: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1 if border.a < 0.6 else 2)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 6 if margin > 0 else 0
	return sb


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _button(t: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", _fs(CONTROL_SIZE))
	b.add_theme_color_override("font_color", col)
	b.add_theme_stylebox_override("normal", _box(Color(0.05, 0.05, 0.09, 0.92), Color(col, 0.55), 14, 0))
	b.add_theme_stylebox_override("hover", _box(Color(0.12, 0.1, 0.16, 0.95), Color(col, 0.9), 14, 0))
	b.add_theme_stylebox_override("pressed", _box(Color(0.16, 0.12, 0.2, 0.95), Color(col, 1.0), 14, 0))
	b.add_theme_stylebox_override("disabled", _box(Color(0.05, 0.05, 0.07, 0.6), Color(col, 0.15), 14, 0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for st in ["normal", "hover", "pressed", "disabled"]:
		(b.get_theme_stylebox(st) as StyleBoxFlat).content_margin_left = _fs(14)
		(b.get_theme_stylebox(st) as StyleBoxFlat).content_margin_right = _fs(14)
		(b.get_theme_stylebox(st) as StyleBoxFlat).content_margin_top = _fs(6)
		(b.get_theme_stylebox(st) as StyleBoxFlat).content_margin_bottom = _fs(6)
	b.pressed.connect(cb)
	return b


## The choice buttons for where things stand: Zero wing's three and the generated pilots can be asked out.
## A choice button goes (freed at the end of the frame): its name goes now, so the rebuilt row's
## named buttons (AskOut, Promise, BreakUp...) keep theirs.
func _drop(c: Node) -> void:
	c.name = "_gone_%d" % c.get_instance_id()
	c.queue_free()


## The TALK MENU, by category: TALK (the topics for where you stand, or the quick questions), ASK ABOUT
## (from what they have going on: home, a sortie they flew, someone they lost, their machine, the news),
## ROMANCE (ask out / promise / break up), TOGETHER (come with me), and LEAVE. _dress_menu numbers them.
func _build_choices() -> void:
	for c in _choices.get_children():
		_drop(c)
	if _scene:
		return
	_section("TALK", Color(0.85, 0.88, 0.95))
	for q in (topic_says() if Romance.can_date(id) else QUICK):
		var tb := _button(q, Color(0.85, 0.88, 0.95), func(): submit(q))
		tb.set_meta("said", _topics_said.has(String(_topic_of(q).get("id", "-"))))
		_choices.add_child(tb)
	var asks := ask_abouts()
	if not asks.is_empty():
		_section("ASK ABOUT", Color(0.6, 0.85, 1.0))
		for a in asks:
			var s := String(a[1])
			_ask_map[s] = String(a[2])
			_choices.add_child(_button(String(a[0]), Color(0.6, 0.85, 1.0), func(): submit(s)))
	var rom_at := _choices.get_child_count()
	_section("ROMANCE", PINK)
	if Romance.can_date(id) and Romance.stage_with(id) == "" and Romance.alive(id) and not (Romance.ask_block(id) in ["pairing", "cooldown"]):  # (pairing: data/romance.json "pairings"; cooldown: they said no or not yet, a typed ask still hears why)
		var grief := Romance.ask_block(id) == "grieving"  # (scripts/pilot_mood.gd "no_ask": greyed, with why)
		var ab := _button(PilotMood.no_ask_text(id) if grief else Romance.choice_ask(id), PINK, func(): ask_out())
		ab.name = "AskOut"
		ab.disabled = grief
		if grief:
			ab.tooltip_text = PilotMood.no_ask_text(id)
		_choices.add_child(ab)
	if Romance.level_of(id) >= 1:  # (together: stage 2+, docs/romance_stage2.md)
		var pb := Romance.promise_block(id)
		if pb in ["", "grieving", "wait"]:
			var pt := String((Romance.data().get("promise_blocked", {}) as Dictionary).get(pb, "")) if pb != "" else String(Romance.data().get("choice_promise", "Ask her to promise"))
			var b := _button(pt, PINK, func(): promise_out())
			b.name = "Promise"
			b.disabled = pb != ""
			_choices.add_child(b)
		var bu := _button(String(Romance.data().get("choice_breakup", "We need to talk")), DIM, func(): confirm_breakup())
		bu.name = "BreakUp"
		_choices.add_child(bu)
	if _choices.get_child_count() == rom_at + 1:  # (nothing romantic on offer: no header)
		_drop(_choices.get_child(rom_at))
	var fl := LoungeFollow.current()  # (in the lounge, dating her: "come with me", LoungeFollow)
	if fl != null and Romance.stage_with(id) == "dating" and _follow_req == "":
		if fl.mine(id):
			_section("TOGETHER", PINK)
			var gb := _button("You can head back", DIM, func(): _follow_req = "go"; closed.emit())
			gb.name = "FollowGo"
			_choices.add_child(gb)
		elif fl.can_start(id) == "":
			_section("TOGETHER", PINK)
			var cb := _button("Come with me", PINK, func(): _follow_req = "come"; closed.emit())
			cb.name = "FollowCome"
			_choices.add_child(cb)
	_section("LEAVE", DIM)
	_choices.add_child(_button("Talk later", DIM, func(): closed.emit()))


## A category header in the TALK MENU (a disabled, flat Button: the menu holds Buttons only).
func _section(title: String, col: Color) -> void:
	var h := Button.new()
	h.text = title
	h.name = "_hdr_%s_%d" % [title.replace(" ", "_"), _choices.get_child_count()]
	h.disabled = true
	h.focus_mode = Control.FOCUS_NONE
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.alignment = HORIZONTAL_ALIGNMENT_LEFT
	h.add_theme_font_override("font", Game.font)
	h.add_theme_font_size_override("font_size", _fs(11))
	h.add_theme_color_override("font_disabled_color", Color(col, 0.8))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(col, 0.35)
	sb.border_width_bottom = 1
	sb.content_margin_top = _fs(5)
	sb.content_margin_bottom = _fs(1)
	sb.content_margin_left = _fs(2)
	h.add_theme_stylebox_override("disabled", sb)
	h.set_meta("header", true)
	_choices.add_child(h)


## A TAB of the TALK MENU's page (OPTIONS / LOG / PROFILE).
func _tab_button(tn: String) -> Button:
	var b := Button.new()
	b.text = tn
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", _fs(11))
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var on := String(st).contains("pressed")
		var sb := _box(Color(0.1, 0.09, 0.14, 0.95) if on else Color(0.04, 0.04, 0.07, 0.8), Color(accent, 0.85 if on else 0.3), 6, 0)
		sb.content_margin_left = _fs(10)
		sb.content_margin_right = _fs(10)
		sb.content_margin_top = _fs(3)
		sb.content_margin_bottom = _fs(3)
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_pressed_color", accent)
	b.add_theme_color_override("font_hover_pressed_color", accent)
	b.pressed.connect(func(): _show_tab(tn))
	return b


func _show_tab(tn: String) -> void:
	_tab = tn
	for k in _tab_pages:
		(_tab_pages[k] as Control).visible = k == tn
	for k in _tab_btns:
		(_tab_btns[k] as Button).set_pressed_no_signal(k == tn)
	if tn == "LOG":
		_refresh_backlog()


## The TALK MENU's items, styled as a list: full width, left-aligned, wrapping, a number 1-9 on the
## left (the enabled ones, in order), NEW on the right for an option not chosen with this character
## yet this session, a said topic dimmed with a tick. Re-run whenever the items change (_process).
func _dress_menu() -> void:
	_menu_n = _choices.get_child_count()
	var n := 0
	for c in _choices.get_children():
		if not c is Button or c.is_queued_for_deletion() or bool(c.get_meta("header", false)):
			continue
		var b := c as Button
		if not b.has_meta("dressed"):
			b.set_meta("dressed", true)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", _fs(MENU_SIZE))
			var col: Color = b.get_theme_color("font_color")
			for st in ["normal", "hover", "pressed", "disabled"]:
				var sb := _box(Color(0.05, 0.05, 0.09, 0.0) if st == "normal" else (Color(0.13, 0.11, 0.18, 0.95) if st != "disabled" else Color(0, 0, 0, 0)),
					Color(col, 0.0 if st in ["normal", "disabled"] else 0.8), 6, 0)
				sb.content_margin_left = _fs(30)
				sb.content_margin_right = _fs(44)
				sb.content_margin_top = _fs(3)
				sb.content_margin_bottom = _fs(3)
				if st == "normal":
					sb.border_width_left = 2
					sb.border_color = Color(col, 0.35)
				b.add_theme_stylebox_override(st, sb)
			var num := Label.new()
			num.name = "Num"
			num.add_theme_font_override("font", Game.font)
			num.add_theme_font_size_override("font_size", _fs(12))
			num.add_theme_color_override("font_color", Color(AMBER, 0.85))
			num.position = Vector2(_fs(9), _fs(4))
			num.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(num)
			var tag := Label.new()
			tag.name = "Tag"
			tag.add_theme_font_override("font", Game.font)
			tag.add_theme_font_size_override("font_size", _fs(10))
			tag.anchor_left = 1.0
			tag.anchor_right = 1.0
			tag.offset_left = -_fs(40)
			tag.offset_right = -_fs(6)
			tag.offset_top = _fs(5)
			tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(tag)
			var seen_key := "%s|%s" % [id, b.text]
			b.pressed.connect(func(): _seen_opts[seen_key] = true)
		var nl := b.get_node("Num") as Label
		var tg := b.get_node("Tag") as Label
		if not b.disabled and n < 9:
			n += 1
			nl.text = str(n)
			b.set_meta("key", n)
		else:
			nl.text = ""
			b.remove_meta("key")
		var said := bool(b.get_meta("said", false))
		b.modulate.a = 0.55 if said else 1.0
		if said:
			tg.text = "✓"
			tg.add_theme_color_override("font_color", DIM)
		elif not b.disabled and not _seen_opts.has("%s|%s" % [id, b.text]) and b.text != "Talk later":
			tg.text = "NEW"
			tg.add_theme_color_override("font_color", AMBER)
		else:
			tg.text = ""
	_tab_btns["OPTIONS"].text = "OPTIONS (%d)" % n


## Pick the menu's item number n (keys 1-9). true = there was one.
func pick_option(n: int) -> bool:
	for c in _choices.get_children():
		if c is Button and not c.is_queued_for_deletion() and int(c.get_meta("key", 0)) == n and not (c as Button).disabled:
			_show_tab("OPTIONS")
			_menu_scroll.ensure_control_visible(c)
			(c as Button).pressed.emit()
			return true
	return false


## ASK ABOUT: [menu label, what you say, the keyless answer "[mood] text"] from what this character has
## going on (ChatHooks: home, a sortie they flew, someone they lost, the war news, their machine).
func ask_abouts() -> Array:
	var out := []
	var home := ChatHooks.home_of(id)
	if not home.is_empty():
		var town := String(home["town"]).get_slice(",", 0)
		var fam: Array = (home.get("family", []) as Array).filter(func(f): return not String(f).begins_with("you"))  # (the facts in their own voice)
		var fact := String(fam[0]) if not fam.is_empty() else "they were all right"
		var place := town if town.substr(0, 1) == town.substr(0, 1).to_upper() else ""  # ("a UN volunteers' barracks near Nagoya": no "in")
		out.append(["Your family in %s?" % place if place != "" else "Your family? Any word?", ("How's your family in %s? Any word?" % place) if place != "" else "How's your family? Heard anything from home?",
			"[sad] Last I heard? %s. The letters come when they come." % (fact.substr(0, 1).to_upper() + fact.substr(1))])
	if PilotMood.member_of(id).size() > 0:
		var fl := SortiesFlown.flown_by(id, 1)
		if not fl.is_empty():
			var e: Dictionary = fl[0]
			var mi := SortiesFlown.short(String(e.get("mission", "")))
			var ev: Array = e.get("events", [])
			out.append(["About %s..." % mi, "About %s. How are you with it?" % mi,
				"[serious] %s. I keep going over it." % (String(ev[0]).capitalize() if not ev.is_empty() else "We came back") ])
		for x in SortiesFlown.known_dead(id, 1):
			var cs := String((x["d"] as Dictionary).get("cs", "")).capitalize()
			out.append(["About %s..." % cs, "I keep thinking about %s. You knew them." % cs, "[sad] %s... Yeah. Not today. Ask me another time." % cs])
	out.append(["Heard the news?", "Heard anything on the radio? The war news, I mean.", "[serious] " + _news_line()])
	out.append(["How's your machine?", "How's your machine holding up?", ""])
	return out


func _news_line() -> String:
	var news: Array = ChatHooks.data().get("news", [])
	if news.is_empty():
		return "Same as yesterday. Evacuations, rationing, promises."
	var n: Dictionary = news[randi() % news.size()]
	return "%s says %s%s" % [{"radio": "The radio", "newspaper": "The paper", "rumour": "Rumour", "official notice": "The notice board", "letter": "A letter"}.get(String(n.get("source", "radio")), "The radio"),
		String(n["text"]).substr(0, 1).to_lower(), String(n["text"]).substr(1)]


## The profile's callsign: the old placeholder "ZERO-1" shows as the slot, "01" (Kurenai's wing is unnamed).
func _shown_callsign(cs: String) -> String:
	if cs.to_upper().begins_with("ZERO-") and cs.substr(5).is_valid_int():
		return "%02d" % int(cs.substr(5))
	return cs


func _short_name() -> String:
	var sheet: Dictionary = def.get("sheet", {})
	if id.begins_with("gen:"):
		return String(sheet.get("callsign", id)).to_upper()
	var n := String(sheet.get("name", id.to_upper()))
	return n.get_slice(" ", n.get_slice_count(" ") - 1)  # AYANE TACHIBANA -> TACHIBANA


func _you_name() -> String:
	return String(Pilots.me.get("callsign", "YOU")) if Pilots.has_pilot() else "YOU"


func _set_status(extra := "") -> void:
	var who := AiShare.mode_label(_mode)
	if _mode == "host" and AiShare.host_left > 0:
		who = "%s (%d left)" % [who, AiShare.host_left]
	if _mode == "off":
		_status.text = "%s   Comms relay down: canned lines.%s" % [who, ("   " + extra) if extra != "" else ""]
		_status.add_theme_color_override("font_color", AMBER)
	elif _mode == "own" and MAX_REQUESTS > 0 and _requests >= MAX_REQUESTS:
		_status.text = "%s   Comms relay down: quota spent for this session" % who
		_status.add_theme_color_override("font_color", AMBER)
	else:
		_status.text = (who + "   Secure line open." + (("   " + extra) if extra != "" else ""))
		_status.add_theme_color_override("font_color", DIM)


func _update_heart() -> void:
	var st := Romance.status(id)
	_heart.visible = st[0] != ""
	_heart.filled = st[0] == "dating"
	_heart_lbl.text = st[1]


# --- the dialogue box ---

## Queue a line: who = npc | you | narr; mood (npc) moves the bust. reply = an LLM answer.
func _say(who: String, text: String, mood := "neutral", reply := false, choice := "", front := false) -> void:
	var line := {"who": who, "text": text, "mood": mood, "reply": reply, "choice": choice}
	if who == "npc" or who == "you":
		ChatLog.line(id, _short_name() if who == "npc" else _you_name(), Lang.whole(text))  # (SAVE CHAT LOGS: as said, in the order said)
	if front:
		_queue.push_front(line)
	else:
		_queue.append(line)
	if _cur.is_empty() or _line_done():
		_next_line()


func _line_done() -> bool:
	return _reveal < 0.0 and _page >= _pages.size() - 1 and String(_cur.get("choice", "")) == ""


func _next_line() -> void:
	if _queue.is_empty():
		return
	_cur = _queue.pop_front()
	_story_line()
	var who := String(_cur["who"])
	if String(_cur["text"]) != "":
		_entries.append([_short_name() if who == "npc" else (_you_name() if who == "you" else ""), _cur["text"],
			accent if who == "npc" else (CYAN if who == "you" else DIM)])
	_pages = _paginate(Lang.whole(String(_cur["text"]))) if who == "npc" else [Lang.whole(String(_cur["text"]))]
	_page = 0
	_active = "npc" if who == "npc" else "you"
	if who == "npc":
		_set_mood(String(_cur["mood"]))
	_refresh_backlog()
	_start_page()


func _start_page() -> void:
	var who := String(_cur["who"])
	var t := String(_pages[_page]) if not _pages.is_empty() else ""
	_wait_t = 0.0
	if who != "npc":  # your words (or a thought) appear at once, in your box
		_me_text.text = _fmt(t)
		_me_text.add_theme_color_override("default_color", INK if who == "you" else Color(0.72, 0.76, 0.85))
		_me_text.visible_characters = -1
		if who == "you":
			_me_talk_t = minf(0.6 + t.length() * 0.035, 2.4)
		_reveal = -1.0
		_page_done()
		return
	_text.text = _fmt(t)
	_reveal = 0.0
	_text.visible_characters = 0
	_more.visible = false
	if who == "npc":
		var secs := t.length() / TYPE_RATE + 0.3
		speaking.emit(secs)
		if _talk_cb.is_valid():
			_talk_cb.call(secs)


func _page_done() -> void:
	_reveal = -1.0
	_text.visible_characters = -1
	var more := _page < _pages.size() - 1 or not _queue.is_empty()
	var choice := String(_cur.get("choice", ""))
	_more.visible = more and choice == "" and (String(_cur.get("who", "")) == "npc" or _story)
	if _story and not more and choice == "":
		_story_wait = true  # (the last line stays up until it's been read: advance)
		_more.visible = true
		return
	if choice != "" and _page >= _pages.size() - 1:
		_offer_choice(choice)
		return
	if more:
		_field.release_focus()
		return
	if bool(_cur.get("reply", false)):
		reply_done.emit(String(_cur["text"]))
	if _scene:
		_scene = false
		_build_choices()
		scene_finished.emit(id)
	_field.grab_focus.call_deferred()


## A scripted scene played straight to its end (its choice, "...And?", picked on the way), so what you typed can go.
func _skip_scene() -> void:
	for i in 300:
		if not _scene:
			return
		if _reveal < 0.0 and String(_cur.get("choice", "")) != "" and _page >= _pages.size() - 1:
			var b := _choices.get_node_or_null("Choice")
			if not b is Button:
				return
			(b as Button).pressed.emit()
		else:
			advance()


## Click / Space / Enter: finish this page, else the next page or line.
func advance() -> void:
	if _cur.is_empty():
		return
	if _story_wait and _reveal < 0.0 and _queue.is_empty():
		_story_wait = false
		_more.visible = false
		story_done.emit()
		return
	if _reveal >= 0.0:
		_page_done()
	elif String(_cur.get("choice", "")) != "" and _page >= _pages.size() - 1:
		return  # (waiting on a choice button)
	elif _page < _pages.size() - 1:
		_page += 1
		_start_page()
	elif not _queue.is_empty():
		_next_line()


## Lines longer than a page go on over several, split at sentence ends.
static func _paginate(t: String) -> Array:
	if t.length() <= PAGE_CHARS:
		return [t]
	var out := []
	var cur := ""
	var re := RegEx.create_from_string("[^.!?。！？]+[.!?。！？]+[\"')」』]*\\s*|[^.!?。！？]+$")
	var pieces := []
	for m in re.search_all(t):  # (a sentence longer than a page: cut at the words)
		var s := m.get_string()
		while s.length() > PAGE_CHARS:
			var cut := s.rfind(" ", PAGE_CHARS)
			if cut <= 0:  # (Thai, Chinese: no spaces)
				cut = 0
				for p in Lang.pieces(s.left(PAGE_CHARS)):
					if cut + p.length() >= PAGE_CHARS:
						break
					cut += p.length()
				if cut == 0:
					cut = PAGE_CHARS
			pieces.append(s.substr(0, cut) + (" " if s[cut] == " " else ""))
			s = s.substr(cut).strip_edges(true, false)
		pieces.append(s)
	for s in pieces:
		if cur != "" and (cur + s).length() > PAGE_CHARS:
			out.append(cur.strip_edges())
			cur = ""
		cur += s
	if cur.strip_edges() != "":
		out.append(cur.strip_edges())
	return out if not out.is_empty() else [t]


func _refresh_backlog() -> void:
	var out := PackedStringArray()
	for i in _entries.size() - 1:  # (the line in the box isn't repeated here)
		var e: Array = _entries[i]
		var who := String(e[0])
		out.append(("[color=#%s]%s[/color]  " % [(e[2] as Color).to_html(false), who] if who != "" else "") + "[color=#c8cbd4]%s[/color]" % _fmt(String(e[1])))
	_backlog.text = "\n\n".join(out)


## Plain text -> the speech boxes' BBCode: '[' made safe, *an action* in dim italics (the asterisks
## dropped); a stray '*' (a page cut mid-action) just goes.
static func _fmt(t: String) -> String:
	t = t.replace("[", "[lb]")
	t = RegEx.create_from_string("\\*([^*]+)\\*").sub(t, "[i][color=#aab6cc]$1[/color][/i]", true)
	return t.replace("*", "")


## A choice in a scene (e.g. "...And?"): the line waits for it; picking it says it and goes on.
func _offer_choice(text: String) -> void:
	for c in _choices.get_children():
		_drop(c)
	var b := _button(text, PINK, func():
		_cur["choice"] = ""
		for c in _choices.get_children():
			_drop(c)
		_say("you", text, "neutral", false, "", true))
	b.name = "Choice"
	_section("REPLY", PINK)
	_choices.add_child(b)
	_show_tab("OPTIONS")
	_more.visible = false


## Several replies to choose from (LoungeRomance's approach: accept / later / decline): items =
## [[node name, what you say, colour, cb]]. Picking one says it (unless cb returns true: it says it
## itself, e.g. by submit) and calls cb; the menu comes back after.
func offer_choices(items: Array) -> void:
	for c in _choices.get_children():
		_drop(c)
	_section("REPLY", PINK)
	for it in items:
		var said := String(it[1])
		var cb: Callable = it[3]
		var b := _button(said, it[2], func():
			for c in _choices.get_children():
				_drop(c)
			var own := bool(cb.call())
			if not own:
				_say("you", said, "neutral", false, "", true)
			_build_choices.call_deferred())
		b.name = String(it[0])
		_choices.add_child(b)
	_show_tab("OPTIONS")
	_field.release_focus()


# --- a STORY: scripted, voiced, many speakers (the new intro; the Developer 2026-11-06: this window, not a second one) ---
var _story := false
var _story_wait := false
var _voice: AudioStreamPlayer


## lines: {"who": character id, "en": text, "vo": audio/intro/<vo>.ogg, "art": assets/intro/scenes/<art>.png} or {"stage": narration}.
## Space / click goes on; story_done at the end (the window stays open: the owner closes it, or plays another story).
func story(lines: Array) -> void:
	_story = true
	_story_wait = false
	_scene = true
	_build_choices()
	get_node("TalkMenu").visible = false
	_field.editable = false
	_field.focus_mode = Control.FOCUS_NONE
	_field.placeholder_text = "SPACE / CLICK: GO ON"
	_field.release_focus()
	_send_btn.visible = false
	var row := _field.get_parent()
	row.get_child(row.get_child_count() - 1).visible = false
	for l in lines:
		if l.has("stage"):
			_queue.append({"who": "narr", "text": String(l["stage"]), "mood": "neutral", "reply": false, "choice": ""})
		else:
			_queue.append({"who": "npc", "text": String(l["en"]), "mood": "neutral", "reply": false, "choice": "", "cid": String(l["who"]), "vo": String(l.get("vo", "")), "art": String(l.get("art", ""))})
	if _cur.is_empty() or _line_done():
		_next_line()


## A story's question: the answers in the menu, top-left. story_choice(i) once picked; what was picked is said in your box.
func story_choices(answers: Array) -> void:
	var items := []
	for i in answers.size():
		items.append(["q%d" % i, String(answers[i]), CYAN, func():
			get_node("TalkMenu").visible = false
			story_choice.emit.call_deferred(i)
			return false])
	_story_wait = false
	_more.visible = false
	get_node("TalkMenu").visible = true
	offer_choices(items)
	_field.placeholder_text = "CLICK AN ANSWER, OR 1-%d" % answers.size()


func _story_line() -> void:
	if _voice != null:
		_voice.stop()
	if not _cur.has("cid"):
		return
	_story_speaker(String(_cur["cid"]), String(_cur.get("art", "")))
	var vo := "res://audio/intro/%s.ogg" % String(_cur.get("vo", ""))
	if String(_cur.get("vo", "")) != "" and ResourceLoader.exists(vo):
		if _voice == null:
			_voice = AudioStreamPlayer.new()
			_voice.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
			add_child(_voice)
		_voice.stream = load(vo)
		_voice.play()
		DevFlags.note("intro", String(_cur["vo"]), _voice, {"subtitle": String(_cur["text"])})


func _story_speaker(cid: String, art: String) -> void:
	id = cid
	def = (data().get("characters", {}) as Dictionary).get(cid, def)
	var sheet: Dictionary = def.get("sheet", {})
	if sheet.has("accent"):
		accent = Color.html(String(sheet["accent"]))
	var ap := "res://assets/intro/scenes/%s.png" % art
	if art != "" and ResourceLoader.exists(ap):
		_npc_tex = load(ap)  # (a picture of them in the place: the Developer 2026-11-06)
		_npc_talk_tex = null
	else:
		_bust.texture_filter = _pick_faces() as CanvasItem.TextureFilter
	_bust.texture = _npc_tex
	_plate_lbl.text = _short_name()


## Play a scripted scene: [[mood, text], ...] her lines; [["choice", ""]] = wait for the scene's
## choice (romance.json choice_answer); [["you", text]] = the player says it.
func play_scene(lines: Array) -> void:
	_scene = true
	_build_choices()
	_field.release_focus()
	for l in lines:
		var mood := String(l[0])
		if mood == "choice":  # (["choice", ""]: the answer scene's "...And?"; ["choice", text]: that)
			if not _queue.is_empty():
				_queue[-1]["choice"] = String(l[1]) if String(l[1]) != "" else String(Romance.data().get("choice_answer", "...And?"))
		elif mood == "you":
			_say("you", String(l[1]))
		else:
			_say("npc", String(l[1]), mood)
	_queue_history_scene(lines)


func _queue_history_scene(lines: Array) -> void:
	var said := PackedStringArray()
	for l in lines:
		if String(l[0]) != "choice" and String(l[0]) != "you":
			said.append(String(l[1]))
	if not said.is_empty():
		var hist: Array = _history.get(id, [])
		hist.append({"role": "user", "content": "(I come back from the sortie and find you waiting for me.)"})
		hist.append({"role": "assistant", "content": " ".join(said)})
		_history[id] = hist


func _set_mood(m: String) -> void:
	_mood = m if m in MOODS else "neutral"
	_mood_t = 0.0
	_float_heart.visible = (_mood == "shy" and Romance.heart_ok(id)) or (_mood == "happy" and Romance.stage_with(id) == "dating")


func _process(dt: float) -> void:
	_t += dt
	var sig := ",".join(_choices.get_children().filter(func(c): return not c.is_queued_for_deletion()).map(func(c): return "%s%s" % [c.name, (c as Button).disabled]))
	if _choices.get_child_count() != _menu_n or sig != _menu_sig:
		_menu_sig = sig
		_dress_menu()
	if _choices.has_node("Choice"):  # (a scene's reply waiting on you: the menu's one item glows)
		(_choices.get_node("Choice") as Button).modulate = Color(1, 1, 1, 0.6 + 0.4 * absf(sin(_t * 3.0)))
	var typing := _reveal >= 0.0 and String(_cur.get("who", "")) == "npc"
	if _bed_due >= 0.0 and _reveal < 0.0 and not _more.visible:
		_bed_due += dt
		if _bed_due > 1.8:  # (a beat to read their line)
			_bed_due = -1.0
			_bed()
	if _reveal >= 0.0:
		_reveal += dt * TYPE_RATE
		var full := String(_pages[_page]) if not _pages.is_empty() else ""
		_text.visible_characters = int(_reveal)
		if _reveal >= full.length():
			_page_done()
	elif String(_cur.get("who", "")) != "npc" and not _cur.is_empty() and not _queue.is_empty() and not _story:
		_wait_t += dt  # (your line: a beat, then hers)
		if _wait_t > 0.7:
			advance()
	elif _more.visible or (String(_cur.get("choice", "")) != "" and Game.automated()):
		_wait_t += dt
		_more.modulate.a = 0.45 + 0.55 * absf(sin(_t * 3.0))
		if Game.automated() and _wait_t > (2.4 if String(_cur.get("choice", "")) != "" else 1.1):  # tests: nobody clicks
			if String(_cur.get("choice", "")) != "" and _choices.has_node("Choice"):
				(_choices.get_node("Choice") as Button).pressed.emit()
			else:
				advance()
	var blink := int(Time.get_ticks_msec() / 110) % 2 == 0
	if _spr != null and is_instance_valid(_spr) and not _talk_cb.is_valid():
		_spr.chibi.talking = typing
	if _npc_talk_tex != null:  # a portrait with a mouth-open frame flaps while they talk
		_bust.texture = _npc_talk_tex if typing and blink else _npc_tex
	_animate_bust(dt, typing)
	if _busy:
		_lamp.text = "● RECEIVING" if int(Time.get_ticks_msec() / 400) % 2 == 0 else "○ RECEIVING"
		_lamp.modulate.a = 1.0
		_more.visible = true
		_more.text = "." .repeat(1 + int(_t * 3.0) % 3)
	elif _static_t > 0.0:  # a failed call: static on the line (the next message tries again)
		_static_t -= dt
		_lamp.text = "COMMS STATIC " + "▒░▓▒░▒▓░".substr(int(_t * 12.0) % 4, 4)
		_lamp.modulate.a = (0.55 + 0.45 * randf()) * minf(_static_t, 1.0)
		_more.text = "▼"
	else:
		_lamp.text = ""
		_more.text = "▼"
	if _me_talk_t > 0.0:
		_me_talk_t -= dt
	var me_talking := _me_talk_t > 0.0
	_me_bust.texture = PilotPortrait.texture(Pilots.me.get("look", {}), me_talking and blink)
	if _field.has_focus() and _field.text != "" and _reveal < 0.0 and not _busy:
		_active = "you"  # (you're typing: you have the floor)
	var you_on := _active == "you"
	var k := minf(dt * 6.0, 1.0)
	_me_bust.modulate = _me_bust.modulate.lerp(Color.WHITE if you_on else Color(0.55, 0.57, 0.65), k)
	_me_bust.position = _me_home + Vector2(0, sin(_t * 1.1 + 1.0) * 1.2 + (sin(_t * 15.0) * 1.5 if me_talking else 0.0))
	_me_box.modulate = _me_box.modulate.lerp(Color.WHITE if you_on else Color(1, 1, 1, 0.78), k)
	_her_box.modulate = _her_box.modulate.lerp(Color(1, 1, 1, 0.78) if you_on else Color.WHITE, k)
	_plate.modulate.a = lerpf(_plate.modulate.a, 0.6 if you_on else 1.0, k)
	_me_plate.modulate.a = lerpf(_me_plate.modulate.a, 1.0 if you_on else 0.6, k)


## The bust's small acting: a hop when happy, a blush tint and a drifting heart when shy, a droop
## when sad, a shake when annoyed, a start when surprised; a gentle bob while talking without a
## talk frame; and always a slow breath.
func _animate_bust(dt: float, typing: bool) -> void:
	_mood_t += dt
	var off := Vector2(0, sin(_t * 1.3) * 1.5)
	var tint := Color.WHITE
	var sc := 1.0
	var e := exp(-_mood_t * 3.0)
	match _mood:
		"happy":
			off.y -= absf(sin(_mood_t * 9.0)) * 10.0 * e
			tint = Color(1.0, 0.98, 0.92)
		"shy":
			off.x += sin(_mood_t * 1.4) * 3.0
			tint = Color(1.0, 0.88, 0.92)
		"sad":
			off.y += 8.0 * minf(_mood_t * 2.0, 1.0)
			tint = Color(0.82, 0.86, 0.97)
		"annoyed":
			off.x += sin(_mood_t * 45.0) * 5.0 * exp(-_mood_t * 5.0)
			tint = Color(1.0, 0.9, 0.88)
		"surprised":
			off.y -= 12.0 * exp(-_mood_t * 7.0)
			sc = 1.0 + 0.035 * exp(-_mood_t * 4.0)
		"serious":
			tint = Color(0.9, 0.93, 1.0)
	if typing and _npc_talk_tex == null:
		off.y += sin(_t * 17.0) * 1.6
	_bust.position = _bust_home + off
	_bust.scale = Vector2(sc, sc)
	if _active == "you":
		tint = tint * Color(0.62, 0.64, 0.72)  # (not her turn: she waits a little in shadow)
	_bust.modulate = _bust.modulate.lerp(tint, minf(dt * 5.0, 1.0))
	if _float_heart.visible:
		var ph := fmod(_mood_t * 0.45, 1.0)
		_float_heart.position = _bust_home + Vector2(_bust.size.x * 0.74 + sin(_mood_t * 2.0) * 8.0, _bust.size.y * (0.32 - ph * 0.2))
		_float_heart.modulate.a = sin(ph * PI)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: int = event.keycode
	if k == KEY_TAB:  # the TALK MENU's tabs: OPTIONS -> LOG -> PROFILE
		_show_tab(TABS[(TABS.find(_tab) + (TABS.size() - 1 if event.shift_pressed else 1)) % TABS.size()])
		get_viewport().set_input_as_handled()
		return
	var digit := k - KEY_1 if k >= KEY_1 and k <= KEY_9 else (k - KEY_KP_1 if k >= KEY_KP_1 and k <= KEY_KP_9 else -1)
	if event.shift_pressed or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		digit = -1  # (Shift+8 is '*', the start of an *action*: typing, not the menu's 8)
	if digit >= 0 and _field.text == "" and not _busy:  # 1-9: the menu's numbered items (the field empty: you're not typing)
		if pick_option(digit + 1):
			get_viewport().set_input_as_handled()
		return
	if k != KEY_SPACE and k != KEY_ENTER and k != KEY_KP_ENTER:
		return
	var typing_own := _field.has_focus() and _field.text != ""
	var pending := _reveal >= 0.0 or _more.visible
	if pending and not typing_own and not _busy:
		if k == KEY_SPACE and _field.has_focus() and not _more.visible:
			return  # (typing a space while their last page types out)
		advance()
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if _spr != null and is_instance_valid(_spr) and not _talk_cb.is_valid():
		_spr.chibi.talking = false
	if _busy and _history.has(id) and not _history[id].is_empty() and _history[id][-1]["role"] == "user":
		_history[id].pop_back()  # closed mid-request: drop the unanswered question
		if not _visit.is_empty() and _visit[-1]["role"] == "user":
			_visit.pop_back()
	if not _story:
		CharMemory.chat_closed(id, String(ctx.get("where", "the pilots' lounge")), _visit)
	var fl := LoungeFollow.current()  # (asked her to come along / head back: she does once the chat's closed)
	if fl != null and _follow_req == "come":
		fl.start(id)
	elif fl != null and _follow_req == "go" and fl.mine(id):
		fl.send_home()


# --- asking her out (scripts/romance.gd) ---

## Ask her out: the button (the canned ask line) or your own words (`own`: an ask-out typed in free
## chat, RomanceGen.detect_ask). The game decides the answer (Romance.ask); her words follow (_on_ask).
func ask_out(own := "") -> void:
	if _busy or _scene:
		return
	var ask := own if own != "" else String(Romance.data().get("ask", "Would you go out with me?"))
	_flush()
	var pre := Romance.ask_block(id)
	if pre in ["you_pending", "you_dating", "gone", "already", "cooldown", "pairing", "no", "grieving", "you_cooldown", "ex_cooldown"]:  # (you know better than to say it)
		if own != "":  # (you said it anyway: it's in your box)
			_say("you", ask)
		_on_ask(pre, ask)
		return
	_say("you", ask)
	_visit.append({"role": "user", "content": ask})
	for c in _choices.get_children():
		(c as Button).disabled = true
	get_tree().create_timer(1.0).timeout.connect(func():  # (a beat to read your own line)
		if is_inside_tree():
			_ask_sys = system_prompt()  # (her prompt as she was asked: the outcome's notes aren't in it yet)
			Romance.ask(id, func(code: String): _on_ask(code, ask)))


## The answer's words. code: "" (she'll think about it), yes, decline, not_yet, busy_*, or why you
## didn't ask (you_*, gone, cooldown: a narrated line). Zero wing: data/romance.json; a generated
## pilot: the chat model's lines for the decided outcome (RomanceGen.write_lines), else canned.
func _on_ask(code: String, ask: String) -> void:
	if not is_inside_tree():
		return
	var her := Romance.name_of(id)
	var gen := RomanceGen.is_gen(id)
	var what := ""
	match code:
		"":
			what = "consider"
		"yes", "decline", "not_yet", "busy_pending", "busy_dating":
			what = code
		"you_pending", "you_dating":
			var other := String(Romance.mine().get("with", ""))
			_say("narr", String(Romance.data().get(code, "")).replace("{her}", Romance.name_of(other)), "neutral", true)
		"gone":
			_say("narr", "%s is gone." % her, "neutral", true)
		"you_cooldown", "ex_cooldown":
			_say("narr", String(Romance.data().get(code, "")).replace("{her}", her), "neutral", true)
		"grieving":  # (a typed ask-out while they grieve: a gentle deflection in character, no roll)
			var dl := _mood_split(PilotMood.deflect_line(id))
			_say("npc", dl[1], dl[0], true)
			var hist: Array = _history.get(id, [])
			hist.append({"role": "user", "content": ask})
			hist.append({"role": "assistant", "content": dl[1]})
			_visit.append({"role": "assistant", "content": dl[1]})
			print("CHAT ask-out while grieving (%s): deflected, no roll: %s" % [id, dl[1]])
		"cooldown":
			var n := RomanceGen.cooldown_left(id)
			_say("narr", RomanceGen.narr("cooldown", id, {"n": n, "s": "" if n == 1 else "s"}), "neutral", true)
	if what == "":
		_after_ask(code)
		return
	if not gen:
		_ask_beats(code, ask, Romance.lines(id, what))
		return
	_busy = true
	_send_btn.disabled = true
	_set_status("Waiting for %s..." % _short_name().capitalize())
	var sys := (_ask_sys if _ask_sys != "" else system_prompt()).replace(Romance.RULE, "")
	_ask_sys = ""
	RomanceGen.write_lines(self, id, what, sys, _history.get(id, []), ask, func(beats: Array):
		if not is_inside_tree():
			return
		_busy = false
		_send_btn.disabled = false
		_set_status()
		_ask_beats(code, ask, beats))


func _ask_beats(code: String, ask: String, ls: Array) -> void:
	var said := PackedStringArray()
	for i in ls.size():
		var l: Array = ls[i]
		_say("npc", String(l[1]), String(l[0]), i == ls.size() - 1)  # (the last beat is the reply: tests wait for it)
		said.append(String(l[1]))
	if not said.is_empty():
		var hist: Array = _history[id]
		hist.append({"role": "user", "content": ask})
		hist.append({"role": "assistant", "content": " ".join(said)})
		_visit.append({"role": "assistant", "content": " ".join(said)})
	_after_ask(code)


func _after_ask(code: String) -> void:
	_update_heart()
	if code in ["", "yes"]:
		_heart.pop()
	_build_choices()
	print("CHAT ask-out %s -> %s (stage now '%s')" % [id, code if code != "" else "considering", Romance.stage_with(id)])


# --- stage 2+ (scripts/romance.gd): the promise, the break-up ---

## Ask her to promise (PROMISED). The game decides (Romance.promise); her words follow: Zero wing's
## authored lines, a generated pilot's from the chat model for that outcome (else canned).
func promise_out() -> void:
	if _busy or _scene or Romance.promise_block(id) != "":
		return
	var ask := String(Romance.data().get("promise_ask", "Will you promise yourself to me?"))
	_flush()
	_say("you", ask)
	_visit.append({"role": "user", "content": ask})
	for c in _choices.get_children():
		(c as Button).disabled = true
	var sys := system_prompt()
	get_tree().create_timer(1.0).timeout.connect(func():
		if not is_inside_tree():
			return
		var code := Romance.promise(id)
		_reaction_lines("promise_" + code, sys, ask, "yes" if code == "yes" else "promise_" + code))


## "We need to talk" (or a break-up typed in free chat: `own`): are you sure? Then it's over.
func confirm_breakup(own := "") -> void:
	if _busy or _scene or Romance.level_of(id) == 0:
		return
	_flush()
	for c in _choices.get_children():
		_drop(c)
	var her := Romance.name_of(id)
	_say("narr", String(Romance.data().get("breakup_confirm", "End it with {her}?")).replace("{her}", her))
	var yes := _button(String(Romance.data().get("breakup_yes", "End it")), PINK, func(): _break_up(own))
	yes.name = "BreakUpYes"
	_choices.add_child(yes)
	var no := _button(String(Romance.data().get("breakup_no", "Never mind")), DIM, func(): _build_choices())
	no.name = "BreakUpNo"
	_choices.add_child(no)


func _break_up(own: String) -> void:
	var said := own if own != "" else String(Romance.data().get("breakup_say", "I think we should stop."))
	_flush()
	_say("you", said)
	_visit.append({"role": "user", "content": said})
	for c in _choices.get_children():
		_drop(c)
	var sys := system_prompt()  # (her prompt while you were still together: the reaction is written from it)
	get_tree().create_timer(1.0).timeout.connect(func():
		if not is_inside_tree():
			return
		var how := Romance.break_up(id)
		if how == "":
			_build_choices()
			return
		_reaction_lines("breakup_" + how, sys, said, "breakup"))


## Her decided reaction's beats (what: promise_yes | promise_not_yet | breakup_<how>), then _ask_beats.
func _reaction_lines(what: String, sys: String, said: String, code: String) -> void:
	if not RomanceGen.is_gen(id):
		_ask_beats(code, said, Romance.lines(id, "breakup" if what.begins_with("breakup") else what))
		return
	_busy = true
	_send_btn.disabled = true
	_set_status("Waiting for %s..." % _short_name().capitalize())
	RomanceGen.write_lines(self, id, what, sys.replace(Romance.RULE, ""), _history.get(id, []), said, func(beats: Array):
		if not is_inside_tree():
			return
		_busy = false
		_send_btn.disabled = false
		_set_status()
		_ask_beats(code, said, beats))


# --- topics (data/chat_topics.json): the datable pilots' quick buttons; keyless, their answers ---

static func topics() -> Array:
	if _topics_data.is_empty():
		var d = Mods.read_json(TOPICS)
		_topics_data = d if d is Dictionary else {"topics": []}
	return _topics_data.get("topics", [])


## Where I stand with them, for the topics: friend | together | ex.
func topic_group() -> String:
	var k := Romance.stage_key(id)
	return "together" if k == "dating" else ("ex" if k == "ex" else "friend")


## The TALK topics now: every one for where I stand (its own topics first), not yet said this visit
## first, the said ones after (the menu dims them). (The old button row only had room for TOPIC_BUTTONS.)
func topic_says() -> Array:
	var g := topic_group()
	var fit := topics().filter(func(t): return g in (t.get("groups", []) as Array))
	fit = fit.filter(func(t): return (t["groups"] as Array).size() == 1) + fit.filter(func(t): return (t["groups"] as Array).size() > 1)  # (where you stand's own first)
	var fresh := fit.filter(func(t): return not _topics_said.has(t["id"]))
	var said := fit.filter(func(t): return _topics_said.has(t["id"]))
	return (fresh + said).map(func(t): return String(t["say"]))


func _topic_of(text: String) -> Dictionary:
	if not Romance.can_date(id):
		return {}
	for t in topics():
		if String(t.get("say", "")) == text:
			return t
	return {}


## A topic's keyless answer "[mood] text" for this character where we stand, or "" (not a topic).
## answers.<group>.<who> (who: Zero wing's id, else their temper, else "any"), then answers.all.<who>.
func _topic_answer(text: String) -> String:
	if String(_ask_map.get(text, "")) != "":  # (an ASK ABOUT item's keyless answer, from their context)
		return String(_ask_map[text])
	var t := _topic_of(text)
	if t.is_empty():
		return ""
	if bool(t.get("mood_first", false)) and String(PilotMood.state_of(id)["label"]) != "":
		var ml := PilotMood.canned_line(id)
		if ml != "":
			return ml
	var whos := [id, String(RomanceGen.profile(id)["pers"]) if RomanceGen.is_gen(id) else "", "any"]
	var ans: Dictionary = t.get("answers", {})
	for g in [topic_group(), "all"]:
		var by: Dictionary = ans.get(g, {})
		for w in whos:
			var vs: Array = by.get(w, [])
			if not vs.is_empty():
				var v: Array = vs[randi() % vs.size()]
				return "[%s] %s" % [String(v[0]), RomanceGen.fill(String(v[1]), id)]
	return ""


## Everything still queued goes straight to the backlog (you said something over it).
func _flush() -> void:
	if _reveal >= 0.0:
		_page_done()
	while not _queue.is_empty():
		var q: Dictionary = _queue.pop_front()
		_entries.append([_short_name() if q["who"] == "npc" else _you_name(), q["text"], accent if q["who"] == "npc" else CYAN])
	_page = maxi(_pages.size() - 1, 0)
	_cur["choice"] = ""


# --- sending ---

## Send what you typed (Enter / SEND / a choice; tests call it directly).
func submit(text: String) -> void:
	text = text.strip_edges().substr(0, MAX_INPUT)
	if text != "" and _scene and not _busy:
		_skip_scene()  # (typed while her scene still plays: the rest of it at once, then yours goes; the Developer 2026-11-01: "when they come to talk to you on their own, you cant reply without escaping")
	if text == "" or _busy or _scene or (_reveal >= 0.0 and bool(_cur.get("reply", false))):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_send < MIN_GAP:
		_set_status("Stand by... (%.0f s)" % ceilf(MIN_GAP - (now - _last_send)))
		return
	_last_send = now
	_field.text = ""
	if Romance.level_of(id) >= 1 and Romance.detect_breakup(text):  # (ending it in your own words: asked to confirm, never taken alone)
		print("CHAT free text is a break-up: \"%s\"" % text)
		confirm_breakup(text)
		return
	if _follow_typed(text):
		return
	if id == KurenaiHeart.CID and KurenaiHeart.detect(text):  # (Ace's FROG SQUAD line: she swoons, scripted, no model call)
		print("CHAT free text is Ace's line to Kurenai: \"%s\"" % text)
		_flush()
		_say("you", text)
		_history[id].append({"role": "user", "content": text})
		_visit.append({"role": "user", "content": text})
		_answer(KurenaiHeart.swoon())
		return
	if Romance.can_date(id) and not (Romance.ask_block(id) in ["already", "no", "pairing"]):  # an ask-out in your own words: the button's flow
		var det := RomanceGen.detect_ask(text)
		if det == "yes":
			print("CHAT free text is an ask-out: \"%s\"" % text)
			ask_out(text)
			return
		if det == "maybe" and RomanceGen._ai_up() and not ("--chat-mock" in OS.get_cmdline_user_args()):
			_busy = true
			_send_btn.disabled = true
			RomanceGen.classify(self, text, func(yes: bool):
				if not is_inside_tree():
					return
				_busy = false
				_send_btn.disabled = false
				if yes:
					ask_out(text)
				else:
					_send_chat(text))
			return
	_send_chat(text)


## "Come with me" / "you can head back" in your own words (LoungeFollow.detect), dating her in the lounge: a short
## answer, and she comes along (or heads back) when the chat's closed, like the buttons. false = not that.
func _follow_typed(text: String) -> bool:
	var fl := LoungeFollow.current()
	var det := LoungeFollow.detect(text)
	if fl == null or det == "" or Romance.stage_with(id) != "dating" or _follow_req != "":
		return false
	if det == "come" and fl.can_start(id) != "":
		return false  # (already with you, or she can't now: an ordinary answer)
	if det == "go" and not fl.mine(id):
		return false
	print("CHAT free text is a follow request (%s): \"%s\"" % [det, text])
	_follow_req = det
	_flush()
	_say("you", text)
	_history[id].append({"role": "user", "content": text})
	_visit.append({"role": "user", "content": text})
	_answer(fl.line("start" if det == "come" else "sent"))
	_build_choices.call_deferred()
	return true


## Free chat (not an ask-out): your line, then her answer (the model, the mock or a canned line).
func _send_chat(text: String) -> void:
	_flush()
	var tp := _topic_of(text)
	if not tp.is_empty() and not _topics_said.has(tp["id"]):
		_topics_said.append(tp["id"])
		_build_choices.call_deferred()
	_say("you", text)
	var hist: Array = _history[id]
	hist.append({"role": "user", "content": text})
	_visit.append({"role": "user", "content": text})
	if "--chat-mock" in OS.get_cmdline_user_args():  # tests: a local stand-in for the LLM that only reads the prompt
		var mr := _mock_reply()
		if "--chat-bed" in OS.get_cmdline_user_args() and BedScene.allowed(id):  # (tests: as if they'd said yes to bed)
			_bed_due = 0.0
		ChatHooks.after_reply(id, _mood_split(mr)[1])
		_answer(mr)
		return
	_mode = AiShare.mode()  # your own key, else the host's relay (a guest, sharing on), else canned
	if _mode == "off" or (_mode == "own" and not quota_left()):
		var why := AiShare.host_refusal()  # (a guest the host no longer answers: say why, once a window)
		if why != "" and not _told.has(why):
			_told[why] = true
			_on_reply({"text": "", "error": why})
			return
		_set_status()
		var ta := _topic_answer(text)  # (a topic button: its keyless answer, by where you stand)
		_answer(ta if ta != "" else _canned())
		return
	var messages := [{"role": "system", "content": system_prompt()}]
	messages.append_array(hist.slice(-HISTORY))
	_sent = messages
	_sent_text = text
	_retried = false
	_busy = true
	_send_btn.disabled = true
	_set_status("Waiting for %s..." % _short_name().capitalize())
	AiShare.request(self, messages, "chat", _on_reply)


## The relay's answer (relay): a clean "[mood] line", or the failure path: a canned line on screen,
## COMMS STATIC on her sheet, and the unanswered question taken back out of the history, so the
## next message simply tries again.
func _on_reply(r: Dictionary) -> void:
	_busy = false
	_send_btn.disabled = false
	var reply := ""
	var text := String(r.get("text", ""))
	if text != "":
		var ms := _mood_split(text)
		var said := _clean(ms[1], String(r.get("finish", "")) == "length")
		reply = ("[%s] %s" % [ms[0], said]) if said != "" else ""
	if reply != "":
		var bad := ChatHooks.check(id, _mood_split(reply)[1], _sent_text) if not _sent.is_empty() else ""
		if bad != "" and not _retried:  # (the validator: once more, the fix in the system prompt; the host's relay takes a system message only first)
			_retried = true
			print("CHAT reply rejected by the validator (%s): asking once more" % bad)
			var again: Array = _sent.duplicate()
			again[0] = {"role": "system", "content": String(_sent[0]["content"]) + "\n\nFOR THIS REPLY: your first draft was \"%s\". %s Write a different reply as yourself." % [_mood_split(reply)[1].substr(0, 300), bad]}
			_busy = true
			_send_btn.disabled = true
			AiShare.request(self, again, "chat", _on_reply)
			return
		if bad != "":
			reply = ChatHooks.scrub(reply)
		_sent = []
		if text.to_lower().contains("[bed]") and BedScene.allowed(id):  # (they said yes to bed, now: the fade to black once their line has shown)
			_bed_due = 0.0
		ChatHooks.after_reply(id, _mood_split(reply)[1])  # (the topic it used and how it opened: the next prompt steers elsewhere)
		_static_t = 0.0
		_set_status()
		_answer(reply)
		return
	var err := String(r.get("error", ""))
	var refusal: String = REFUSALS.get(err, "")
	var hist: Array = _history.get(id, [])
	if refusal != "":  # the host's relay said no (off / spent / throttled): a clear word why, then a canned line
		print("CHAT host relay refused (%s): canned line" % err)
		_told[err] = true
		_mode = AiShare.mode()
		_set_status()
		if not hist.is_empty() and hist[-1]["role"] == "user":
			hist.pop_back()
		if not _visit.is_empty() and _visit[-1]["role"] == "user":
			_visit.pop_back()
		_say("narr", refusal)
		var mc := _mood_split(_canned())
		_say("npc", mc[1], mc[0], true)
		return
	print("CHAT relay failed on every model: canned line, COMMS STATIC")
	_static_t = STATIC_SECS
	_set_status("Static on the line. Say it again?")
	if not hist.is_empty() and hist[-1]["role"] == "user":
		hist.pop_back()
	if not _visit.is_empty() and _visit[-1]["role"] == "user":
		_visit.pop_back()
	var ms := _mood_split(_canned())
	_say("npc", ms[1], ms[0], true)


## One relay call with fallbacks, done here: MODEL, then each of FALLBACK_MODELS (each with its own
## REASONING setting, which is why OpenRouter's own "models" list isn't used), until one gives a
## non-empty answer. Its HTTPRequests live under `parent` (closing the chat window cancels them; cb
## isn't called then). cb(r): r = {text, finish, model, ...} ("" text: every model failed).
## Each attempt is logged (model, result, HTTP code, finish_reason, provider, the error message;
## never the key) and counted against MAX_REQUESTS. Never throws on an odd body (null content...).
## private: a guest's request relayed by the host (AiShare): the log keeps no provider error text.
## --chat-relay-mock: no HTTP, a mock answer (tests).
## A guest's relayed request (private) tries at most this many models: an empty answer forced on
## purpose mustn't cost the host a paid call on every fallback model.
const RELAY_TRIES := 2


static func relay(parent: Node, messages: Array, max_tokens: int, temperature: float, cb: Callable, private := false, i := 0, chain: Array = [], request_timeout := 0.0) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if AiShare.mock() and i == 0:
		if not AiShare.ready() or not quota_left():
			cb.call({"text": "", "finish": "", "model": "", "provider": "", "error": "no key"})
			return
		count_request()
		parent.get_tree().create_timer(0.3).timeout.connect(func():
			print("CharChat relay: mock -> %d messages" % messages.size())
			cb.call({"text": "[neutral] (own key mock) Copy that, pilot.", "finish": "stop", "model": "mock", "provider": "mock", "error": ""}))
		return
	if chain.is_empty() and not AiService.is_openrouter():  # (no chain there: one service, the one model the player picked)
		AiService.relay(parent, messages, max_tokens, temperature, cb, private, {}, -1, request_timeout)
		return
	if chain.is_empty():
		var mm := model()
		chain = [mm] + FALLBACK_MODELS.filter(func(f): return f != mm)
		if "--chat-fail-first" in OS.get_cmdline_user_args() and not _failed_once:  # tests: the first call fails on every model (a bad id: HTTP 400)
			_failed_once = true
			chain = ["test/no-such-model"]
	var key := _relay_key()
	if i >= chain.size() or (private and i >= RELAY_TRIES) or key == "" or not quota_left():
		cb.call({"text": "", "finish": "", "model": "", "provider": "", "error": "no model answered"})
		return
	var mdl := String(chain[i])
	var body := {"model": mdl, "messages": messages, "max_tokens": max_tokens, "temperature": temperature}
	if REASONING.has(mdl):  # (no hidden thinking: it ate the whole token budget and left an empty answer)
		body["reasoning"] = {"effort": REASONING[mdl], "exclude": true}
	var http := HTTPRequest.new()
	http.timeout = request_timeout if request_timeout > 0.0 else ATTEMPT_TIMEOUT
	http.use_threads = true  # (the TLS handshake and the read off the main thread: a lounge chat request no longer stalls a frame)
	parent.add_child(http)
	count_request()
	var t0 := Time.get_ticks_msec()
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, b: PackedByteArray):
		http.queue_free()
		var r := parse_reply(result, code, b)
		r["model"] = mdl
		print("CharChat relay%s: %s -> result %d, HTTP %d, finish '%s', provider '%s', %d chars, %.1f s%s" % [" (for a guest)" if private else "", mdl, result, code, r["finish"], r["provider"],
			String(r["text"]).length(), (Time.get_ticks_msec() - t0) / 1000.0, ("  error: " + (String(r["error"]) if not private else "(withheld)")) if String(r["error"]) != "" else ""])
		if String(r["text"]).strip_edges() != "":
			cb.call(r)
		else:
			relay(parent, messages, max_tokens, temperature, cb, private, i + 1, chain, request_timeout))
	var err := http.request(API_URL, PackedStringArray(["Authorization: Bearer " + key, "Content-Type: application/json", "X-Title: TSF Lounge"]),
		HTTPClient.METHOD_POST, JSON.stringify(body))
	key = ""
	if err != OK:
		print("CharChat relay: %s request failed to start (%d)" % [mdl, err])
		http.queue_free()
		relay(parent, messages, max_tokens, temperature, cb, private, i + 1, chain, request_timeout)


## An OpenRouter chat-completions response -> {text, finish, provider, error}; "" text on anything
## unexpected (an error body, no choices, null or list content, bad JSON).
static func parse_reply(result: int, code: int, b: PackedByteArray) -> Dictionary:
	var r := {"text": "", "finish": "", "provider": "", "error": ""}
	var d = JSON.parse_string(b.get_string_from_utf8()) if b.size() > 0 else null
	if not d is Dictionary:
		r["error"] = "no JSON body" if result == HTTPRequest.RESULT_SUCCESS else "transport (result %d)" % result
		return r
	if d.get("provider") is String:
		r["provider"] = d["provider"]
	if d.get("error") is Dictionary:
		r["error"] = String(d["error"].get("message", "")).substr(0, 200)
	var ch = d.get("choices")
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not ch is Array or (ch as Array).is_empty() or not ch[0] is Dictionary:
		return r
	var c0: Dictionary = ch[0]
	if c0.get("finish_reason") is String:
		r["finish"] = c0["finish_reason"]
	if c0.get("error") is Dictionary:
		r["error"] = String(c0["error"].get("message", "")).substr(0, 200)
	var msg = c0.get("message")
	var content = msg.get("content") if msg is Dictionary else null
	if content is String:
		r["text"] = content
	elif content is Array:  # (content parts)
		var parts := PackedStringArray()
		for p in content:
			if p is Dictionary and p.get("text") is String:
				parts.append(p["text"])
		r["text"] = "".join(parts)
	if String(r["text"]).strip_edges() == "" and r["error"] == "":
		r["error"] = "empty answer" + ((" (refusal: %s)" % String(msg["refusal"]).substr(0, 120)) if msg is Dictionary and msg.get("refusal") is String else "")
	return r


## The fade to black (BedScene), then back here: a line of narration, the night in their memory and
## in this conversation (so their next line knows it happened).
func _bed() -> void:
	_field.release_focus()
	BedScene.play(self, id, func():
		if not is_instance_valid(self):
			return
		CharMemory.note(id, "You spent the night together with the pilot, in your quarters.")
		var hist: Array = _history.get(id, [])
		if not hist.is_empty() and hist[-1]["role"] == "assistant":
			hist[-1]["content"] = String(hist[-1]["content"]) + " (You went to bed together. It's later now; you're lying together afterwards.)"
		_say("narr", "Later.", "neutral", true))


## An answer: "[mood] text" (the tag is optional) -> the history keeps the bare text.
func _answer(text: String) -> void:
	var ms := _mood_split(text)
	var hist: Array = _history[id]
	hist.append({"role": "assistant", "content": ms[1]})
	_visit.append({"role": "assistant", "content": ms[1]})
	while hist.size() > HISTORY:
		hist.pop_front()
	while not hist.is_empty() and hist[0]["role"] != "user":  # always start on a question
		hist.pop_front()
	_say("npc", ms[1], ms[0], true)


## Tests (--chat-mock): what the prompt gave her to remember, said back (proves the memory and
## romance blocks reach the model without calling it).
func _mock_reply() -> String:
	var sp := system_prompt()
	var m := RegEx.create_from_string("Sorties flown together: ([0-9]+)").search(sp)
	var n := int(m.get_string(1)) if m else 0
	var last := ""
	var r := RegEx.create_from_string("- (?:[0-9-]+|today|yesterday|[0-9]+ days ago): (Flew [^(.]+)").search_all(sp)  # (relative_dates)
	if not r.is_empty():
		last = r[-1].get_string(1)
	var dating := sp.contains("ROMANCE: you and the pilot")
	var rm := RegEx.create_from_string("- (YOUR PARTNER|flew beside you|your wing sister|a friend): ([A-Za-z0-9 \\-\"()]+?) died").search(sp)
	if rm != null and sp.contains("You are grieving"):  # (a grieving pilot: WHAT YOU REMEMBER and the state of mind reached the prompt; say it back)
		return "[sad] (mock) I keep thinking about %s. (grieving)" % rm.get_string(2).get_slice(" (", 0)
	if n == 0:
		return "[neutral] (mock) I don't think we've flown together yet."
	return "[%s] (mock) That makes %d sorties together now.%s%s" % ["happy" if dating else "neutral", n,
		(" Last time we %s." % last.to_lower().trim_prefix("flew ").strip_edges().trim_suffix(" together").insert(0, "flew ")) if last != "" else "", " ...I'm glad it's you." if dating else ""]


func _canned() -> String:
	var c: Array = def.get("canned", ["..."])
	if not PilotMood.member_of(id).is_empty() and (not id in Pilots.ZERO_WING or randf() < 0.65):
		var ml := PilotMood.canned_line(id)  # a roster pilot: their mood's, a death they knew, a trait's, their temper's lounge talk
		if ml != "":
			return ml
	return Romance.fill(String(c[randi() % c.size()]))


## "[shy] text" -> ["shy", "text"]; no (known) tag -> ["neutral", text].
static func _mood_split(t: String) -> Array:
	t = t.strip_edges()
	var re := RegEx.create_from_string("^\\[\\s*([A-Za-z]+)\\s*\\]\\s*")
	var m := re.search(t)
	if m != null:
		var mood := m.get_string(1).to_lower()
		return [mood if mood in MOODS else "neutral", t.substr(m.get_end()).strip_edges()]
	return ["neutral", t]


## Model output -> one clean spoken line: no stage directions, no name prefix, not too long.
## cut = the model hit MAX_TOKENS: end on the last whole sentence instead of mid-word.
static func _clean(t: String, cut := false) -> String:
	t = t.strip_edges()
	var re := RegEx.create_from_string("\\*[^*]*\\*")
	t = re.sub(t, "", true)
	re = RegEx.create_from_string("^[A-Z][A-Za-z .'-]{0,30}:\\s*")
	t = re.sub(t, "")
	re = RegEx.create_from_string("\\[[a-z]+\\]\\s*")  # (a stray mood tag mid-reply)
	t = re.sub(t, "", true)
	re = RegEx.create_from_string("\\s+")
	t = re.sub(t, " ", true).strip_edges()
	t = t.trim_prefix("\"").trim_suffix("\"").strip_edges()
	if cut or t.length() > 420:
		t = t.substr(0, 420)
		var end := -1
		for p in [". ", "! ", "? ", "... "]:
			end = maxi(end, (t + " ").rfind(p))
		for p in ["\u3002", "\uff01", "\uff1f"]:  # (Chinese and Japanese: no space after a sentence)
			end = maxi(end, t.rfind(p))
		t = t.substr(0, end + 1) if end > 8 else t.rstrip(" ,;") + "..."
	return t.strip_edges()


# --- the board without a prime (see IMMINENT) ---

## Does this line talk as if a sortie is on?
static func imminent(text: String) -> bool:
	if _imminent_re == null:
		_imminent_re = RegEx.create_from_string(IMMINENT)
	return _imminent_re.search(text) != null


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Canned lines without the ones that talk about a fallen Zero wing pilot as if she's still about
## ("Hayabusa's been at the COFEFE again" with Hayabusa on the wall); all of them if that leaves none.
static func alive_lines(lines: Array) -> Array:
	var dead := []
	for zid in Romance.CANDIDATES:
		if not Romance.alive(zid):
			dead.append(String(Romance.NAMES[zid]).to_lower())
	if dead.is_empty():
		return lines
	var ok := lines.filter(func(l): return not dead.any(func(n): return String(l).to_lower().contains(n)))
	return ok if not ok.is_empty() else lines


## Unprimed: may a line about the sortie go out now? (rate-limited lounge-wide; `take`: it's going out)
static func mention_ok(take := true) -> bool:
	if _now() - _mention_t < MENTION_GAP or randf() >= MENTION_CHANCE:
		return false
	if take:
		_mention_t = _now()
	return true


## One of a character's lines (a greeting, an E-talk line). Primed (or no sortie on the board at
## all to obsess about): any. Unprimed: the calm ones, a sortie one only now and then (mention_ok).
static func pick_line(lines: Array, primed: bool) -> String:
	if lines.is_empty():
		return "..."
	if primed:
		return Romance.fill(String(lines[randi() % lines.size()]))
	var calm := lines.filter(func(l): return not imminent(String(l)))
	var hot := lines.filter(func(l): return imminent(String(l)))
	if not hot.is_empty() and mention_ok():
		return Romance.fill(String(hot[randi() % hot.size()]))
	if calm.is_empty():
		return "..."  # (nothing but the sortie to talk about, and it isn't time for it again)
	return Romance.fill(String(calm[randi() % calm.size()]))


# --- the prompt ---

## The whole system prompt stays under this (the host's relay refuses a system message over
## AiShare.MAX_SYSTEM; the romance scenes add their direction on top): the memory block gives way first.
const PROMPT_BUDGET := 40000

func system_prompt() -> String:
	var d := data()
	var own := CustomPilots.who_block(id, def)  # (a player's own character with a background: in place of who this pilot was)
	var parts := PackedStringArray([String(d.get("world", "")), own if own != "" else String(def.get("persona", ""))])
	var vb := ChatHooks.voice_block(id)  # HOW YOU TALK: a voice card per temper / named character (data/chat_context.json)
	if vb != "":
		parts.append(vb)
	var hb := ChatHooks.home_block(id)  # YOUR HOME: a generated pilot's town, family, a memory (seeded from their id)
	if hb != "":
		parts.append(hb)
	if String(d.get("primer", "")) != "":  # (the world as its people know it, 1998: docs/lore/muvluv_primer.md; after the voice, which comes first)
		parts.append(String(d["primer"]))
	if String(d.get("lounge_talk", "")) != "":  # (what people talk about between sorties: base life, home, the war in 1998, TSFs, fear, superstition)
		parts.append(String(d["lounge_talk"]))
	if bool(ctx.get("flown", false)) and def.has("knows_flown") and own == "":
		parts.append(String(def["knows_flown"]))
	var dos := CharDossier.prompt_block(id)  # WHO YOU ARE: their dossier (data/dossiers, a generated pilot's user://dossiers)
	if dos != "":
		parts.append(dos)
	# (Everything above and the policy below are the same message to message: the fixed front, which the
	# provider can cache. What changes per reply comes after it: right now, the romance, the memory, the
	# state of mind, this reply's topic hooks.)
	if String(d.get("conversation", "")) != "":  # HOW TO ANSWER + VARIETY (the GPT-designed policy, data/characters.json)
		parts.append(String(d["conversation"]))
	parts.append(String(d.get("rules", "")))
	var me: Dictionary = Pilots.me
	var now := PackedStringArray()
	now.append("RIGHT NOW you are in %s, talking face to face with a pilot. %s" % [String(ctx.get("where", "the pilots' lounge")), ChatHooks.time_line()])
	if String(ctx.get("situation", "")) != "":  # (the new intro: who everyone is at this point)
		now.append(String(ctx["situation"]))
	if String(ctx.get("approach", "")) != "":  # (you went over to them: LoungeRomance's approach; what you came over for)
		now.append("YOU CAME OVER TO THEM: " + String(ctx["approach"]))
	var pp := RomanceGen.player_pron()
	now.append("THE PILOT: %s %s, callsign \"%s\", %d sorties completed, %d BETA killed%s." % [me.get("rank", "2ND LT."), me.get("name", "?"),
		Pilots.session_callsign(), int(me.get("sorties", 0)), int(me.get("kills", 0)), (", a %s (%s/%s)" % [pp["noun"], pp["they"], pp["them"]]) if pp["noun"] != "person" else ""])
	var cs_short := String(Pilots.pool_callsigns().get(Pilots.session_callsign(), {}).get("casual", ""))
	now.append("Call the pilot by that callsign, never by a slot number (not \"Four\", not \"Zero-4\").")  # (the Developer 2026-12-11: Kagari "should use my callsign")
	if cs_short != "":
		now.append("Friends call the pilot \"%s\" in casual conversation; the full callsign is for formal talk." % cs_short.capitalize())
	var rb := PilotRanks.chat_block(id)
	if rb != "":
		now.append(rb)  # (both classes and how to address them: no talking down, the Developer 2026-10-11)
	now.append(mission_block())
	now.append("You opened with: \"%s\"" % Lang.whole(_mood_split(greeting)[1]))  # (as the player read it)
	parts.append("\n".join(now))
	var rom := Romance.prompt_block(id)
	if rom != "":
		parts.append(rom)
	if id == KurenaiHeart.CID:
		var kh := KurenaiHeart.prompt_block()  # her FROG SQUAD soft spot and how far you've got with her (scripts/kurenai_heart.gd)
		if kh != "":
			parts.append(kh)
	var mem := CharMemory.prompt_block(id)
	var mem_at := parts.size()
	if mem != "":
		parts.append(mem)
	var said := ""
	for i in range((_history.get(id, []) as Array).size() - 1, -1, -1):
		if String(_history[id][i]["role"]) == "user":
			said = String(_history[id][i]["content"])
			break
	var recall := ChatLog.prompt_block(id, said, _you_name(), _short_name())  # (EARLIER CONVERSATIONS: the chat logs, scripts/chat_log.gd)
	if recall != "":
		parts.append(recall)
	var gids: String = Causality.prompt_block(id)  # GIDS: a death that didn't hold, yours or their own (scripts/causality.gd)
	if gids != "":
		parts.append(gids)
	var fallen := Fallen.prompt_block(id)  # THE FALLEN: the base's dead, who this character flew with (scripts/fallen.gd)
	if fallen != "":
		parts.append(fallen)
	var flown := SortiesFlown.digest_for(id) if PilotMood.member_of(id).size() > 0 else ""  # WHAT YOU REMEMBER: the sorties they flew, the dead they knew (scripts/sorties_flown.gd)
	if flown != "":
		parts.append(flown)
	var mood := PilotMood.prompt_block(id)  # YOUR STATE OF MIND: grief, a close call, a win, being dated; earned traits (scripts/pilot_mood.gd)
	if mood != "":
		parts.append(mood)
	var f2 := FlightTwo.prompt_block(id)  # THE OTHER FLIGHT: flight 2 out on its own sortie, or just back (scripts/flight_two.gd)
	if f2 != "":
		parts.append(f2)
	parts.append(ChatHooks.block(id))  # this reply's TOPIC HOOKS, RECENTLY USED, RECENT OPENINGS (near the end: what the reply picks from)
	if own != "":
		parts.append(CustomPilots.stay_block(id))
	parts.append("FORMAT: start every reply with exactly one mood tag for your face, one of [neutral] [happy] [shy] [sad] [annoyed] [surprised] [serious], then your spoken words.")
	var ll := language_line()
	if ll != "":
		parts.append(ll)
	var out := relative_dates("\n\n".join(parts))
	if out.length() > PROMPT_BUDGET and mem != "":  # over budget: the memory's oldest notes go (its header and latest stay)
		var cut := out.length() - PROMPT_BUDGET + 40
		var head := mini(mem.find("\n<<<\n") + 5, mem.length())
		parts[mem_at] = mem.substr(0, head) + "(older notes trimmed)\n" + mem.substr(mini(head + cut, mem.length()))
		out = relative_dates("\n\n".join(parts))
	return out


## THE GAME'S LANGUAGE, for every prompt whose answer is shown (a player 2026-12-17: the interface in Japanese, the pilots answering in
## English). "" in English: the prompt is as it always was. A guest writes their own prompts, so each player reads their own language.
static func language_line() -> String:
	if not Lang.on:
		return ""
	var nm := TranslationServer.get_locale_name(Lang.code)
	return ("LANGUAGE: the game is being played in %s (locale %s). Write every spoken word in natural, everyday %s, whatever language these notes, the "
		+ "conversation so far or the pilot's message are in; keep people's names and callsigns as they are. The tags in square brackets are read by the "
		+ "game: copy them exactly as given, in English.") % [nm, Lang.code, nm]


## The records' dates (2026-10-22) as the people in 1998 would say them: today, yesterday, 3 days ago.
## (The machine's calendar is not the war's: a real date in the prompt read as a year to the model.)
static func relative_dates(t: String) -> String:
	var re := RegEx.create_from_string("\\b(20\\d\\d)-(\\d\\d)-(\\d\\d)\\b")
	var today := Time.get_unix_time_from_datetime_string(Time.get_date_string_from_system())
	var out := ""
	var at := 0
	for m in re.search_all(t):
		var days := int(round((today - Time.get_unix_time_from_datetime_string(m.get_string())) / 86400.0))
		out += t.substr(at, m.get_start() - at) + ("today" if days <= 0 else ("yesterday" if days == 1 else "%d days ago" % days))
		at = m.get_end()
	return out + t.substr(at)


## What this character knows of the next sortie (see IMMINENT). Primed: it's ordered, the briefing is
## imminent, and whether they fly it. Unprimed: nothing is ordered; some conversations (_board_hint)
## know the board's tentative pick and the draft WING, as background, never as the subject.
func mission_block() -> String:
	var m: Dictionary = ctx.get("mission", {})
	var on_wing := bool(ctx.get("on_wing", false))
	if m.is_empty():
		return "No sortie is ordered right now."
	var nm := String(m.get("name", "?"))
	if bool(ctx.get("primed", false)):
		var desc := String(m.get("description", "")).substr(0, 450)
		return "THE NEXT SORTIE (primed on the MISSION BOARD: ordered, briefing imminent): %s. %s %s" % [nm, desc,
			"You are in its wing: you fly it with the pilot." if on_wing else "You are not flying this one."]
	if not _board_hint:
		return ("No sortie is ordered right now: nothing is primed on the MISSION BOARD and no briefing is scheduled. Don't talk about an upcoming "
			+ "mission or briefing; if the pilot asks, nothing's been ordered yet.")
	return ("IN THE BACKGROUND, NOT ORDERED: someone has %s up on the MISSION BOARD as an option, but nothing is primed: no sortie is ordered, no briefing "
		+ "is scheduled, and it may never fly.%s It isn't on your mind much: don't bring it up yourself, or at most once in passing; if the pilot raises "
		+ "it, treat it as tentative. Talk about other things.") % [nm,
		" Your name is pencilled in on its draft WING, nothing more." if on_wing else ""]


# --- test: -- --lounge-test-boardtalk=<dir> (test saves; no AI calls): LASERJAGD selected on the MISSION
# BOARD with a roster pilot picked into its WING, not primed: what the picked pilot's chat prompt says of
# it (BOARDTALK prompt lines, several openings) and how often their lines talk about it (BOARDTALK lines);
# then primed: the same. BOARDTALK PASS / FAIL. ---

static func board_talk_steps(L) -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var box := {"cid": "", "fails": []}
	var lines := func() -> Array:  # every greeting a roster / Zero wing pilot or the Hotaru cast may open on
		var out := []
		for pd in (PilotGen.pool()["personalities"] as Dictionary).values():
			out += pd.get("greet", [])
		for zid in ["kagari", "tsukikage", "hayabusa"]:
			out += (data().get("characters", {}).get(zid, {}) as Dictionary).get("greet", [])
		for cd in LoungeCast.CAST:
			out += cd["lines"]
		return out
	var probe := func(tag: String, primed_now: bool):
		var blocks := []
		for i in 6:
			var c: CharChat = L._open_char_chat(String(box["cid"]), "", null)
			if c == null:
				box["fails"].append("%s: no chat window" % tag)
				return
			var b := c.mission_block()
			blocks.append(b)
			print("BOARDTALK %s opening %d (on_wing %s, greeting \"%s\"): %s" % [tag, i + 1, c.ctx.get("on_wing", false), _mood_split(c.greeting)[1], b])
			L._close_panel()
		var all: Array = lines.call()
		var hot := 0
		var said := []
		for i in 40:
			var l := pick_line(all, primed_now)
			said.append(l)
			if imminent(l):
				hot += 1
		print("BOARDTALK %s lines: %d of 40 picks talk about the sortie (%d of %d lines could): %s" % [tag, hot, all.filter(func(x): return imminent(String(x))).size(), all.size(), " | ".join(said.slice(0, 8))])
		var imm := blocks.filter(func(b): return String(b).contains("imminent")).size()
		if primed_now:
			if imm != blocks.size():
				box["fails"].append("primed: %d of %d prompts say imminent" % [imm, blocks.size()])
			if not blocks.all(func(b): return String(b).contains("You are in its wing")):
				box["fails"].append("primed: the picked pilot isn't told they fly it")
		else:
			if imm > 0:
				box["fails"].append("unprimed: %d prompts call it imminent" % imm)
			if blocks.filter(func(b): return String(b).contains("NOT ORDERED")).size() > 2:
				box["fails"].append("unprimed: more than 2 of 6 conversations hear of the board's pick")
			if hot > 1:
				box["fails"].append("unprimed: %d sortie lines in a burst (want at most 1 per %.0f s)" % [hot, MENTION_GAP])
	at.call(0.6, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		L._close_panel(); L._enter()
		L._pick_mission("hunt_laser")
		var m: Dictionary = PilotGen.experienced()[0]
		L._wing_pick(2, String(m["id"]))
		L._close_panel()
		box["cid"] = PilotGen.chat_id(m)
		print("BOARDTALK board: %s selected, WING picks %s, %s picked; primed %s" % [Game.mission_id, JSON.stringify(PilotGen.picks_wire()), box["cid"], L.primed]))
	at.call(0.6, func(): probe.call("UNPRIMED", false))
	at.call(0.4, func():
		_mention_t = -1.0e9  # (a fresh start for the primed half)
		L._host_prime(true)
		print("BOARDTALK primed: %s" % L.primed))
	at.call(0.6, func(): probe.call("PRIMED", true))
	at.call(0.4, func():
		print("BOARDTALK %s%s" % ["PASS" if (box["fails"] as Array).is_empty() else "FAIL: ", "; ".join(box["fails"])])
		L.get_tree().quit())
	return s


# --- test: -- --lounge-test=<dir> --chat-test=<id>:<question> (test saves). Opens the window on
# that character, shoots it, asks the question, shoots the answer once it has typed out, closes
# (the memory note), quits. Several questions: "q1|q2|q3", each after the last answer.
# --chat-stage=pending|answer_due|dating: where you stand with Zero wing's <id> or a generated pilot
# first (answer_due plays the answer scene, then the questions in the same window, like after a sortie;
# a generated pilot's verdict: --chat-answer=yes|no).
# --chat-ask=consider|yes|decline|not_yet|busy_pending|busy_dating|cooldown: press the ask-out button
# first, the outcome forced (busy: another pilot's claim on them first; cooldown: a no just before), then
# the questions. A question that is an ask-out ("Will you go out with me?") takes the same flow by itself.
# Ids gen-female / gen-male: the first generated pilot of that body (--pilot-seed=N picks the roster).
# --chat-fail-first: the first call fails on every model (COMMS STATIC, a canned line; the next retries).
# One relay call per question plus the memory note (none with --chat-nokey or no key). ---

## Tests: does a full page (up to PAGE_CHARS) fit her box, and a full MAX_INPUT line
## yours, at this window size? (A throwaway label of the same width, font and size.)
func fit_test() -> String:
	var out := PackedStringArray()
	for pair in [[_text, PAGE_CHARS], [_me_text, MAX_INPUT]]:
		var r: RichTextLabel = pair[0]
		var probe := _rich(SPEECH_SIZE if r == _text else MINE_SIZE)
		probe.fit_content = true
		probe.size_flags_vertical = 0
		probe.custom_minimum_size.x = r.size.x
		probe.size.x = r.size.x
		probe.text = _paginate("Mmm. We hold the line. ".repeat(20))[0] if r == _text else "How do you keep your head straight out there, Captain? ".repeat(6).substr(0, int(pair[1]))
		add_child(probe)
		var h := probe.get_content_height()
		probe.queue_free()
		out.append("%s %d chars: %.0f of %.0f px %s" % ["her" if r == _text else "mine", probe.text.length(), h, r.size.y, "OK" if h <= r.size.y + 1.0 else "OVERFLOW"])
	return ", ".join(out)


static func test_steps(L, spec: String) -> Array:
	var cid := spec.get_slice(":", 0)
	var q := spec.substr(cid.length() + 1).strip_edges()
	if q.begins_with("\"") and q.ends_with("\"") and q.length() >= 2:
		q = q.substr(1, q.length() - 2)
	if q == "":
		q = "What's my next mission?"
	var qs := Array(q.split("|", false))  # several questions: asked in turn, each after the last reply
	var stage := ""  # --chat-stage=pending|answer_due|dating: where you stand with <id> (romance.gd)
	var chat_ask := ""  # --chat-ask=<outcome>: the ask-out button first
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--chat-stage="):
			stage = a.substr(13)
		elif a.begins_with("--chat-ask="):
			chat_ask = a.substr(11)
		elif a.begins_with("--chat-answer="):
			RomanceGen.force_answer = a.substr(14)
	var who := {"id": cid}  # ("gen-female" / "gen-male": the first generated pilot of that body, once the lounge is in)
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var box := {"i": 0}
	at.call(0.6, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		L._close_panel(); L._enter()
		if "--fallen-seed" in OS.get_cmdline_user_args():  # deaths on the record first (Fallen.seed_test: THE FALLEN, the memory notes)
			Fallen.seed_test()
		if L._test_mission != "":
			L._pick_mission(L._test_mission)
		L._host_prime(true)
		if who["id"] in ["gen-female", "gen-male"]:
			for m in PilotGen.generated():
				if "gen-" + String(m["look"].get("body", "")) == who["id"]:
					who["id"] = "gen:" + String(m["id"])
					break
			print("CHAT generated pilot: ", who["id"])
		for a in OS.get_cmdline_user_args():
			if a == "--mood-seed=grief":  # (a grieving pilot: their partner died beside them last sortie; scripts/pilot_mood_test.gd)
				load("res://scripts/pilot_mood_test.gd").seed_grief(String(who["id"]))
		if stage != "" and Romance.can_date(who["id"]):
			Pilots.me["romance"] = {"with": who["id"], "stage": stage, "asked": Time.get_date_string_from_system(), "sorties_together": 0 if stage == "pending" else 1}
			if stage == "dating":
				Pilots.me["romance"]["since"] = Time.get_date_string_from_system()
			if stage == "answer_due" and RomanceGen.is_gen(who["id"]):
				Pilots.me["romance"]["verdict"] = RomanceGen.roll_answer(who["id"])
			Pilots.save_pilot()
			CharMemory.note(who["id"], "The pilot asked you out, properly. You said you'd think about it and answer after a sortie flown together, if you both come home.")
			CharMemory.set_romance(who["id"], "considering their request")
			if stage != "pending":
				CharMemory.note(who["id"], "Flew OPERATION: TEST together (your sortie no. 1 with them). Both came home.")
			if stage == "dating":
				CharMemory.note(who["id"], "After flying a sortie together and both coming home, you gave the pilot your answer: yes. You're dating now.")
				CharMemory.set_romance(who["id"], "dating (stage 1, newly together since %s)" % Time.get_date_string_from_system())
			# (what you'd said before asking: the session history the Developer's path carries)
			_history[who["id"]] = [{"role": "user", "content": "Hey. Got a minute?"}, {"role": "assistant", "content": "For you? Sure. What is it?"},
				{"role": "user", "content": Romance.data().get("ask", "Would you go out with me?")}, {"role": "assistant", "content": "...Oh. I- let me think about it. After the next sortie, alright?"}]
			print("CHAT stage: %s with %s" % [stage, who["id"]])
		if chat_ask != "" and Romance.can_date(who["id"]):  # (--chat-ask: the outcome forced; busy: someone else's claim first)
			for i in 3:  # (sorties flown together, so a forced outcome reads like it would in play)
				CharMemory.note(who["id"], "Flew OPERATION: TEST %d together. Both came home." % (i + 1))
			var mm := CharMemory.load_mem(who["id"])
			mm["counters"]["sorties_together"] = 3
			mm["counters"]["came_home_together"] = 3
			CharMemory.save_mem(who["id"], mm)
			if chat_ask.begins_with("busy_"):
				Romance.host_claim(who["id"], "p-rival", "RIVAL")
				if chat_ask == "busy_dating":
					Romance.host_set_state(who["id"], "p-rival", "dating")
			elif chat_ask == "cooldown":
				RomanceGen.record_try(who["id"], "decline")
			elif chat_ask in RomanceGen.OUTCOMES:
				RomanceGen.force_ask = chat_ask
			print("CHAT ask setup (%s): %s, ask_block '%s'" % [who["id"], chat_ask, Romance.ask_block(who["id"])]))
	var ask := func(c: CharChat):
		if chat_ask != "" and not box.has("asked"):  # (the button first)
			box["asked"] = true
			box["asking"] = true
			print("CHAT ask-out button (%s): %s" % [who["id"], c._choices.get_children().map(func(b): return b.text)])
			c.ask_out()
			return
		var qi := String(qs[box["i"]])
		print("CHAT ask (%s) #%d: %s" % [who["id"], box["i"] + 1, qi])
		c.submit(qi)
	at.call(1.0, func():
		print("CHAT relay key present: ", _relay_key() != "", "  model: ", model(), "  fallbacks: ", FALLBACK_MODELS)
		var spr: ChibiSprite = L.officer if who["id"] == "kurenai" else null
		var greet := ""
		for cd in LoungeCast.CAST:  # the Hotaru cast open on one of their lounge lines, like in play
			if cd["id"] == who["id"]:
				greet = String(cd["lines"][0])
		print("CHAT clean test: [%s] [%s]" % [_clean("\"Fine. *sighs* We go at dawn. Then the b", true), _clean("OGATA: \"Top of the class.\"")])
		print("CHAT mood test: %s %s" % [str(_mood_split("[shy] ...Oh. Hi.")), str(_mood_split("No tag here."))])
		print("CHAT pages test: %s" % str(_paginate("This is one sentence that goes on for a while. " .repeat(6))))
		box["open"] = func():
			var c: CharChat
			if stage == "answer_due":  # her answer scene first (lounge_romance.gd _open_answer), then talk in the same window
				var scene: Array = box.get("scene", Romance.lines(who["id"], "answer"))  # (a generated pilot's: written for the verdict, canned with no key)
				c = L._open_char_chat(who["id"], "", spr, Callable(), {"scene": scene})
				c.scene_finished.connect(func(_id):
					var v := Romance.resolve(who["id"])
					print("CHAT scene done: verdict %s, stage=%s, ask_block='%s'" % [v, Romance.stage_with(who["id"]), Romance.ask_block(who["id"])])
					c._update_heart()
					L.get_tree().create_timer(0.5).timeout.connect(func(): ask.call(c)))
			else:
				c = L._open_char_chat(who["id"], greet, spr)
			box["c"] = c
			c.reply_done.connect(func(text: String):
				print("CHAT reply (%s) #%d [%s]: %s" % [who["id"], box["i"] + 1, c._mood, text])
				if box.get("asking", false):  # (the ask-out's answer: then the questions)
					box["asking"] = false
					print("CHAT ask-out result (%s): stage '%s', ask_block '%s', status %s, heart %s" % [who["id"], Romance.stage_with(who["id"]), Romance.ask_block(who["id"]), str(Romance.status(who["id"])), c._heart.visible])
					L.get_tree().create_timer(0.5).timeout.connect(func():
						L._shot("chat_ask_%s_%s" % [who["id"].replace(":", "_"), chat_ask])
						L.get_tree().create_timer(MIN_GAP).timeout.connect(func(): ask.call(c)))
					return
				box["i"] += 1
				L.get_tree().create_timer(0.5).timeout.connect(func():
					L._shot("chat_reply_%s_%d" % [who["id"].replace(":", "_"), box["i"]])
					if box["i"] < qs.size():
						L.get_tree().create_timer(MIN_GAP).timeout.connect(func(): ask.call(c))
						return
					print("CHAT history size: ", _history.get(who["id"], []).size())
					L.get_tree().create_timer(32.0 if "--chat-bed" in OS.get_cmdline_user_args() else 0.0).timeout.connect(func():  # (--chat-bed: the fade to black plays out first)
						L._shot("chat_after_bed_%s" % who["id"].replace(":", "_"))
						L._close_panel()  # (the memory note: an LLM summary when the relay is up)
						L.get_tree().create_timer(8.0).timeout.connect(func():
							LoungeRomance._mem_dump(who["id"])
							L.get_tree().quit()))))
		if stage == "answer_due" and RomanceGen.is_gen(who["id"]):  # (their scene, written for the verdict: the model takes a few seconds)
			RomanceGen.answer_scene(L, who["id"], Romance.verdict(who["id"]), func(lines: Array):
				box["scene"] = lines
				box["open"].call())
		else:
			box["open"].call())
	at.call(1.8, func(): L._shot("chat_open_" + who["id"].replace(":", "_")))
	at.call(0.2, func():
		if not box.has("c"):
			return  # (still waiting on the scene being written)
		var cc: CharChat = box["c"]
		print("CHAT system prompt chars: ", cc.system_prompt().length())
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--chat-dump-prompt="):  # (docs/char_chat_prompts.md: the prompt as the model sees it, for the evaluation)
				var fp := FileAccess.open(a.substr(19), FileAccess.WRITE)
				if fp != null:
					fp.store_string(cc.system_prompt())
					fp.close()
					print("CHAT prompt dumped: ", a.substr(19))
		print("CHAT fit test: %s" % cc.fit_test())
		if stage != "answer_due":
			ask.call(box["c"]))
	at.call(0.6, func(): L._shot("chat_waiting_" + who["id"].replace(":", "_")))
	at.call(50.0 * qs.size() + 15.0, func(): print("CHAT timed out"); L._shot("chat_timeout_" + who["id"].replace(":", "_")); L.get_tree().quit())
	return s
