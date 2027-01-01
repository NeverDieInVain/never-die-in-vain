class_name SettingsRows
extends RefCounted
## THE SETTINGS, SORTED (the Developer 2026-12-12, for the release: "tidy up the various options into proper easy to use menu
## categories ... e.g. graphics, audio, general gameplay etc"). One table for the main menu's SETTINGS (menu.gd) and the Esc
## menu's (pause_menu.gd), so the two never drift apart:
##   GRAPHICS      GfxOptions: the presets, every picture option, the window and the FPS cap (and EXTRA_GFX below)
##   AUDIO, GAMEPLAY, CAMERA, AESTHETICS, CONTROLLER, AI CHAT    SettingsPage, one page each: PAGES below. The HUD's and the cockpit's options
##     are on GAMEPLAY (the Developer 2026-12-14: "move options like that to a clearer place in the menu ... maybe under gameplay")
##   CONTROLS      KeyBindsPage; the controller's own buttons: PadPage, from the CONTROLLER page
## A new setting goes in one of these, never loose on the SETTINGS page: give it a row() and put its id on a page. A row whose
## id is a Game.GFX key (camshake, fov ...) comes from that table; it just shows on its page here instead of under GRAPHICS.

## [id, the category's name, what's in it (the tooltip), [a heading, or a row's id ...]]
const PAGES := [
	["audio", "AUDIO", "Volume, music, voices and subtitles.",
		["# VOLUME", "vol_master", "vol_music", "vol_voice", "vol_pa", "vol_sfx", "vol_alerts", "music", "# YOUR MUSIC", "music_channel", "my_music_order", "my_music_folder", "# VOICES", "voice", "radio_voice", "sys_voice", "cockpit_voice", "mode_voice", "subs", "# RADIO SILENCE", "radio_wing", "radio_others"]],
	["gameplay", "GAMEPLAY", "The game's language, the HUD's style and size, the cockpit, your TSF, flight aids and the base's second flight.",
		["# LANGUAGE", "language", "lang_check", "# UPDATES", "update_check", "# HUD", "hudstyle", "hud_size", "radar_orient", "squad_marks", "distress", "fp_marker", "col_warn", "modefig", "dmgdisp", "other_flight", "# COCKPIT", "cklayout", "cockpitview", "screenlook", "# VR", "vr_turn",
		"# FLYING", "tsf_model", "flight_plan", "formation", "auto_assist", "jump_style", "aero_trial", "sword_cam", "# AIMING", "aim_assist", "sword_lock", "sword_lock_cut", "jump_slash_assist", "# DEATH", "causality", "pod_own_hand", "# THE BASE", "flight2", "flight2_ask", "# MULTIPLAYER", "mp_view", "others_decals", "others_pics"]],
	["view", "CAMERA", "Field of view and camera shake. The speed effects are on the GRAPHICS page.",
		["fov", "camshake", "cmotion", "chase_roll"]],
	["looks", "AESTHETICS", "How your TSF looks and moves. Looks only: nothing here changes how it flies or fights.",
		["# POSES", "ground_skate", "retro_pose", "# TSF", "tsftex", "casings", "# RADIO", "pilot_comms", "# COCKPIT", "camshake", "spin_view", "lore_seat", "hit_glitch", "death_scenes", "# ESCAPE RIDES", "scooter_style", "# LOADING SCREEN", "hate_mode"]],
	["mods", "MOD SETTINGS", "Xinba's tech tree and lighting, and the settings of the mods you have on.",
		["# XINBA'S MOD", "xinba", "xinba_light"]],
	["pad", "CONTROLLER", "Untested: here for you to experiment with. The sticks, and which button does what.",
		["pad_on", "# STICKS", "pad_speed", "pad_invert", "pad_swap", "pad_zone", "# BUTTONS", "pad_buttons"]],
	["ai", "AI CHAT", "Optional: your own AI service (OpenRouter, Ollama or another) for talking to the characters in the base.",
		["ai_key", "ai_model", "ai_share", "chat_logs", "chat_logs_folder"]],
]
## The same setting on two pages, on purpose (the Developer 2026-12-17: "add option to aesthetics to change the cockpit shake from there
## too, so people dont have to dig deep into menus"): HUD & CAMERA and AESTHETICS. Any other repeat fails SettingsPage.run_test.
const ON_TWO_PAGES := ["camshake"]
## The rows here that are about the picture: on the GRAPHICS page, under LOOK & STYLE. None now: casings and TSF textures are on
## AESTHETICS (the Developer 2026-12-16: "options like these, aesthetics basically, should have a clear menu category").
const EXTRA_GFX := []
const SUB_NAMES := {"both": "JA + EN", "ja": "JAPANESE", "en": "ENGLISH"}
const LangCheck := preload("res://scripts/lang_check.gd")
const UpdateCheck := preload("res://scripts/update_check.gd")
const HateMode := preload("res://scripts/hate_mode.gd")
const TSF_NAMES := {"f4": "TYPE-77 / F-4J GEKISHIN", "f15": "TYPE-89 / F-15J KAGEROU", "k89": "TYPE-89 / F-15J KAGEROU (OLD)", "j16": "J-16 (TEST)", "f16": "F-16 (TEST)",
	"t94": "TYPE-94 SHIRANUI", "s94": "TYPE-94 SHIRANUI (OLD)", "a10k": "A-10 THUNDERBOLT II (TSA)", "a10": "A-10 THUNDERBOLT II (OLD)", "v3": "V3", "v2": "V2 (OLD)", "v1": "V1 (OLD)",
	"t89": "TYPE-89 KAGEROU (OLD TEST)"}
const TSF_PICKS := ["f4", "f15", "t94", "k89", "s94", "a10k", "v3", "v2", "v1", "t89"]


## RESET TO DEFAULTS (the Developer 2026-12-13: "add a reset option for the menu, to go back to vanilla / default settings"):
## what it clears from the settings file, section -> its keys ([]: all of them). A new setting in a section of its own goes in
## here. Never in here: [ai], [host], [servers], [mods], [custom_pilots], [menu] (the player's own things, not settings).
const RESET := {"audio": [], "gameplay": [], "controls": [], "display": [], "graphics": [], "keys": [], "pad": [], "pad_buttons": [],
	"wing": ["flight2", "flight2_ask"], "vr": ["turn"], "mod_settings": []}


## The settings a script of their own keeps, not Game.load_settings(): read from the file again. A new one like that goes in here.
static func load_own() -> void:
	MyMusic.load_settings()
	DecalNet.load_settings()
	Lang.load_settings()
	# (0.7.10's, each read once and kept: forgotten here, so the next ask reads the file)
	SysVoice._lang = ""
	OtherWing.roster_each_cache = -1
	OwnPilot._shown = -1
	preload("res://scripts/chase_roll.gd")._on = -1
	HateMode._on = -1
	preload("res://scripts/spin_view.gd")._on = -1
	preload("res://scripts/evac_scooter.gd")._shown = -1
	if XinbaLighting.node() != null:
		XinbaLighting.node().set_enabled(XinbaLighting.saved())


## Every setting back to what a new player has: taken out of the file, then read again as the next start would, so the
## defaults live in one place. True: the renderer or the render thread changes too, at the next start.
static func reset_all() -> bool:
	Game.gfx_trial_end()
	var cf := ConfigFile.new()
	cf.load(Game._settings_file)
	for s: String in RESET:
		if not cf.has_section(s):
			continue
		if (RESET[s] as Array).is_empty():
			cf.erase_section(s)
			continue
		for k: String in RESET[s]:
			if cf.has_section_key(s, k):
				cf.erase_section_key(s, k)
	cf.save(Game._settings_file)
	RenderThread.reset()
	RenderApi.reset()
	Game.Upscale.save_boot({})
	Game.load_settings()
	load_own()
	MechModel.set_surf_on(MechModel.surf_on)  # (the machines already standing)
	KeyBinds.reset_all()
	PadInput.load_settings()
	Game.quality_changed.emit()
	LogBatch.out("SETTINGS: all back to default")
	return RenderThread.restart_due() or RenderApi.restart_due()


## A machine's name for the menus: a built-in one's, or a custom machine's own (TsfCustom).
static func tsf_name(st: String) -> String:
	return TsfCustom.name_of(st) if TsfCustom.has(st) else String(TSF_NAMES.get(st, st.to_upper()))


## The machines the TSF pick steps through: the built-in ones this build has, then every registered custom machine (not one a
## mod's research tree still locks: Research.style_locked).
static func tsf_picks() -> Array:
	return Research.open_styles(TSF_PICKS.filter(MechModel.in_build) + TsfCustom.ids())


static func page(id: String) -> Array:
	for p in PAGES:
		if p[0] == id:
			return p
	return []


## A page's rows. MOD SETTINGS' go on with those of the loaded mods, under each one's name ("mod:<mod>/<setting>": Mods, "a mod's own settings").
static func ids(p: Array) -> Array:
	var out: Array = p[3].duplicate()
	if p[0] == "mods":
		for m: Dictionary in Mods.active:
			if not (m.settings as Array).is_empty():
				out.append("# " + String(m.name).to_upper())
				out.append_array((m.settings as Array).map(func(s): return "mod:%s/%s" % [m.id, s["id"]]))
	return out


## A mod's own setting: on or off, in at the next launch.
static func _mod_row(id: String) -> Dictionary:
	var key := id.trim_prefix("mod:")
	for m: Dictionary in Mods.active:
		for s: Dictionary in m.settings:
			if "%s/%s" % [m.id, s["id"]] == key:
				var want := func() -> bool: return Game.get_setting("mod_settings", key, s["on"] if Mods.testing else s["default"]) == true
				return {"label": s["name"], "hint": (String(s["hint"]) + "  " if s["hint"] != "" else "") + "Restart the game after changing it. In multiplayer everyone may need the same setting.",
					"value": func() -> String: return _on(want.call()) + ("" if want.call() == s["on"] else "  (RESTART)"),
					"step": func(_d: int): Game.save_setting("mod_settings", key, not want.call())}
	return {"label": key, "hint": "", "value": func() -> String: return "", "step": func(_d: int): pass}


## Does a GFX row live on one of these pages (and so not under GRAPHICS)?
static func on_a_page(gfx_key: String) -> bool:
	for p in PAGES:
		if gfx_key in p[3]:
			return true
	return false


## Is a row shown here? where: "menu" (the main menu) | "base" (the base's Esc menu) | "mission" (a sortie's).
static func shown(id: String, where: String) -> bool:
	match id:
		"tsf_model":
			return where == "menu"  # (machines already built keep theirs)
		"flight2", "flight2_ask":
			return where == "menu" or (where == "base" and Net.role != "client")  # (the host's setting)
		"lang_check":
			Lang.find()  # (a file dropped in since)
			return LangCheck.any()
		"xinba_light":
			return XinbaContent.on()
		"ai_share":
			return where == "base" and Net.online() and Net.role == "host"
	return true


## TRANSLATION CHECK's value: the file in use, else the one with something wrong.
static func _lang_check() -> String:
	if not LangCheck.me.ready():
		return "CHECKING..."
	var f := LangCheck.me.first()
	if f.is_empty():
		return ""
	if f["bad"] != "":
		return "%s CAN'T BE USED" % String(f["file"]).get_file()
	return LangCheck.percent(f) + ("  /  MISTAKES: %d" % f["wrong"].size() if not f["wrong"].is_empty() else "")


static func page_shown(id: String, where: String) -> bool:
	return id != "ai" or where != "mission"


static func _on(b: bool, off := "OFF") -> String:
	return "ON" if b else off


## A row: {"label", "hint", "value": () -> String, "step": (d: +1 / -1)}; a volume also has "get" and "set" (0..100: a slider);
## one that opens a panel has "open": true (SettingsPage.open_requested), or a Callable that does it.
static func row(id: String) -> Dictionary:
	if id.begins_with("mod:"):
		return _mod_row(id)
	match id:
		# --- AUDIO ---
		"vol_master":
			return {"label": "MASTER VOLUME", "hint": "Everything: music, voices, guns, the base.",
				"get": func() -> float: return Game.master_volume, "set": func(v: float): Game.set_master_volume(v)}
		"vol_music":
			return {"label": "MUSIC VOLUME", "hint": "Just the music, under the master volume: the title, the missions, the base's jukebox, the story scenes.",
				"get": func() -> float: return Game.music_volume, "set": func(v: float): Game.set_music_volume(v)}
		"vol_voice":
			return {"label": "VOICE VOLUME", "hint": "Just the voices, under the master volume: the radio, the briefings, the story, the base and your TSF's computer.",
				"get": func() -> float: return Game.voice_volume, "set": func(v: float): Game.set_voice_volume(v)}
		"vol_pa":
			return {"label": "BASE PA VOLUME", "hint": "Just the loudspeaker announcements around the base, under the voice volume.",
				"get": func() -> float: return Game.pa_volume, "set": func(v: float): Game.set_pa_volume(v)}
		"vol_sfx":
			return {"label": "EFFECTS VOLUME", "hint": "Everything that isn't music, a voice or an alert, under the master volume: guns, engines, explosions, the BETA, the base.",
				"get": func() -> float: return Game.sfx_volume, "set": func(v: float): Game.set_sfx_volume(v)}
		"vol_alerts":
			return {"label": "ALERTS VOLUME", "hint": "Just your TSF's warnings, under the master volume: the laser alarm, Destroyer-class charges, missile locks, the self-destruct and the system beeps.",
				"get": func() -> float: return Game.alerts_volume, "set": func(v: float): Game.set_alerts_volume(v)}
		"music":
			return {"label": "MUSIC", "hint": "OFF: no music anywhere. Everything else sounds the same.",
				"value": func() -> String: return _on(Game.music_on), "step": func(_d: int): Game.set_music_on(not Game.music_on)}
		"music_channel":
			return {"label": "MUSIC CHANNEL", "hint": "MY MUSIC: your own songs, in a sortie and at the base; only you hear them. %s: the radio show, at the base only. Story scenes keep their own music. [%s] changes it in the game." % [RadioStation.NAME, KeyBinds.short("music_channel")],
				"value": func() -> String: return MyMusic.channel_name() + (" (NO SONGS)" if MyMusic.channel == "mine" and MyMusic.me.songs().is_empty() else ""),
				"step": func(d: int): MyMusic.set_channel(MyMusic.CHANNELS[posmod(MyMusic.CHANNELS.find(MyMusic.channel) + d, MyMusic.CHANNELS.size())])}
		"my_music_order":
			return {"label": "MY MUSIC ORDER", "hint": "SHUFFLE: your songs in a random order. IN ORDER: by file name. [%s] skips to the next song." % KeyBinds.short("music_next"),
				"value": func() -> String: return "SHUFFLE" if MyMusic.shuffle else "IN ORDER", "step": func(_d: int): MyMusic.set_shuffle(not MyMusic.shuffle)}
		"my_music_folder":
			return {"label": "OPEN MY MUSIC FOLDER", "hint": "The user-dropbox folder. Put MP3, OGG or WAV files in it; the game finds them while it runs.", "open": true,
				"value": func() -> String: return MyMusic.count_text()}
		"scooter_style":
			return {"label": "ESCAPE RIDE STYLE METER", "hint": "On stunt-capable escape rides, the style meter (tricks and drifts fill it, it drains, and it multiplies your points), the score and your best this session. OFF hides them; points are still counted.  Applies at once.",
				"value": func() -> String: return "SHOWN" if preload("res://scripts/evac_scooter.gd").style_shown() else "HIDDEN",
				"step": func(_d: int): preload("res://scripts/evac_scooter.gd").set_style_shown(not preload("res://scripts/evac_scooter.gd").style_shown())}
		"voice":
			return {"label": "VOICE ACTING", "hint": "Every voice line: the radio, the briefings, the story, the base, the PA. OFF: no voices at all, only their text.",
				"value": func() -> String: return _on(Game.voice_on, "OFF (TEXT ONLY)"), "step": func(_d: int): Game.set_voice_on(not Game.voice_on)}
		"radio_voice":
			return {"label": "RADIO VOICES", "hint": "Your wing and the other flights talking on the radio in a sortie. OFF: you read it instead; briefings, story scenes and the base keep their voices.",
				"value": func() -> String: return _on(Game.radio_voice_on, "OFF (TEXT ONLY)") if Game.voice_on else "OFF (NO VOICE ACTING)",
				"step": func(_d: int): Game.set_radio_voice_on(not Game.radio_voice_on)}
		"radio_wing":
			return {"label": "WINGMATE RADIO", "hint": "SILENT: the AI pilots in your own flight say nothing on the radio in a sortie, no voice and no text. They fly and fight as ever. Not in story missions or the simulator.",
				"value": func() -> String: return _on(Game.radio_wing_on, "SILENT"),
				"step": func(_d: int):
					Game.radio_wing_on = not Game.radio_wing_on
					Game.save_setting("audio", "radio_wing", Game.radio_wing_on)}
		"radio_others":
			return {"label": "CP & OTHERS RADIO", "hint": "SILENT: CP, the other flights and everyone else outside your own flight say nothing on the radio in a sortie, no voice and no text. Your orders still show on the objective. Not in story missions or the simulator.",
				"value": func() -> String: return _on(Game.radio_others_on, "SILENT"),
				"step": func(_d: int):
					Game.radio_others_on = not Game.radio_others_on
					Game.save_setting("audio", "radio_others", Game.radio_others_on)}
		"sys_voice":
			return {"label": "SYSTEM VOICE", "hint": "Your TSF's own computer calling out flight modes, warnings and damage. [%s] switches it in a sortie." % KeyBinds.short("sys_voice"),
				"value": func() -> String: return _on(Game.sys_voice_on),
				"step": func(_d: int):
					Game.sys_voice_on = not Game.sys_voice_on
					Game.save_setting("audio", "sys_voice", Game.sys_voice_on)}
		"cockpit_voice":
			return {"label": "COCKPIT VOICE", "hint": "The language your TSF's computer speaks. On JAPANESE, a modded TSF may bring its own.  Applies at once.",
				"value": func() -> String: return String(SysVoice.LANGS[SysVoice.setting()]),
				"step": func(d: int):
					var ls: Array = SysVoice.LANGS.keys()
					SysVoice.set_setting(ls[posmod(ls.find(SysVoice.setting()) + d, ls.size())])}
		"mode_voice":
			return {"label": "MODE CALLOUTS IN 3RD PERSON", "hint": "The system voice calling NOE, jump, walk and HAF mode in the third-person views too. The cockpit always has them.",
				"value": func() -> String: return _on(Game.mode_voice_3p),
				"step": func(_d: int):
					Game.mode_voice_3p = not Game.mode_voice_3p
					Game.save_setting("gameplay", "mode_voice_3p", Game.mode_voice_3p)}
		"language":
			return {"label": "LANGUAGE", "hint": "The language of the game's text; the voices stay as they are. A translation (a .po file) put in the user-dropbox folder beside the game shows up here.",
				"value": func() -> String: return Lang.title(), "step": func(d: int): Lang.step(d)}
		"lang_check":
			return {"label": "TRANSLATION CHECK", "hint": "For translators: how much of the game your .po file translates, and which lines have mistakes. Click it for the full list.",
				"value": _lang_check, "open": func() -> void: LangCheck.me.open_report()}
		"update_check":
			return {"label": "CHECK FOR UPDATES", "hint": "When the game starts, it asks the server that keeps the game list for the newest version number, and says so on the main menu if yours is older.",
				"value": func() -> String: return _on(UpdateCheck.on()),
				"step": func(_d: int): UpdateCheck.set_on(not UpdateCheck.on())}
		"subs":
			return {"label": "SUBTITLES", "hint": "The language the voice lines are written in on screen.",
				"value": func() -> String: return String(SUB_NAMES.get(Game.subs, Game.subs)),
				"step": func(d: int): Game.set_subs(Game.SUB_MODES[posmod(Game.SUB_MODES.find(Game.subs) + d, Game.SUB_MODES.size())])}
		# --- GAMEPLAY ---
		"hud_size":
			return {"label": "HUD SIZE", "hint": "The size of the HUD, the menus and the base's text. At 100% it grows with the window above 1080p, so it looks the same size at 4K. A small window may have no room for a bigger one.",
				"value": func() -> String: return "%d%%" % UiScale.size,
				"step": func(d: int): UiScale.set_size(Game.get_tree(), UiScale.SIZES[posmod(UiScale.SIZES.find(UiScale.size) + d, UiScale.SIZES.size())])}
		"tsf_model":
			return {"label": "TSF MODEL", "hint": "The machine you fly. The hangar's LOADOUT has it too, with its paint and weapons.",
				"value": func() -> String: return tsf_name(MechModel.style_default if not Research.style_locked(MechModel.style_default) else MechModel.AI_STYLE),  # (a locked one: flown as the Gekishin)
				"step": func(d: int):
					var picks := tsf_picks()
					Game.set_tsf_model(picks[posmod(picks.find(MechModel.style_default) + d, picks.size())])
					Net.tell_tsf(Pilots.livery())}
		"flight_plan":
			return {"label": "FLIGHT PLAN", "hint": "The briefed route: a green trail of chevrons in the world and a line on the minimap.",
				"value": func() -> String: return String(Game.FLIGHT_PLAN_NAMES[Game.flight_plan]), "step": func(d: int): Game.cycle_flight_plan(d)}
		"formation":
			return {"label": "FORMATION LOCK", "hint": "Near your flight, the TSF can hold its place in the formation for you. [%s] locks on and off in a sortie." % KeyBinds.short("formation"),
				"value": func() -> String: return _on(Game.formation_on),
				"step": func(_d: int):
					Game.formation_on = not Game.formation_on
					Game.save_setting("controls", "formation_lock", Game.formation_on)}
		"jump_style":
			return {"label": "JUMP MODE STYLE", "hint": "STANDARD: let go of the keys and the TSF brakes itself. FOREFRONT: it coasts on and leans into its thrust. [%s] switches it in a sortie." % KeyBinds.short("jump_style"),
				"value": func() -> String: return "FOREFRONT" if Game.jump_style_ff else "STANDARD",
				"step": func(_d: int):
					Game.jump_style_ff = not Game.jump_style_ff
					Game.save_setting("controls", "jump_style_ff", Game.jump_style_ff)}
		"aero_trial":
			return {"label": "AIR DRAG (TRIAL)", "hint": "A trial (0.7.10). ON: in NOE each TSF's shape and what it carries set its drag: the chunky F-4 or a shield and pylon guns top out slower and coast down sooner, the slim Shiranui goes faster. A sideways slide you aren't pushing bleeds off harder, so a skid or a turn-round is shorter and easier to judge; A / D and the dodges keep their reach. OFF: as before.  Applies at once.",
				"value": func() -> String: return _on(Game.aero_trial),
				"step": func(_d: int):
					Game.aero_trial = not Game.aero_trial
					Game.save_setting("gameplay", "aero_trial", Game.aero_trial)}
		"sword_cam":
			return {"label": "SWORD EXT CAMERA", "hint": "ON: a small outside view at the foot of the screen while a sword is out. OFF (the default): the cockpit only. In a sortie, the TSF's console [%s] takes EXT CAMERA ON and EXT CAMERA OFF.  Applies at once." % KeyBinds.short("os_terminal"),
				"value": func() -> String: return _on(Game.sword_cam),
				"step": func(_d: int):
					Game.sword_cam = not Game.sword_cam
					Game.save_setting("gameplay", "sword_cam", Game.sword_cam)}
		"sword_lock":
			return {"label": "SWORD SOFT LOCK", "hint": "With the cut button held and the blade ready, the nearest BETA to your aim inside an Alt dash's reach is locked: the aim eases onto it and Alt + W dashes at it. OFF: no lock, the dash goes where the TSF faces.  Applies at once.",
				"value": func() -> String: return _on(Game.sword_lock),
				"step": func(_d: int):
					Game.sword_lock = not Game.sword_lock
					Game.save_setting("gameplay", "sword_lock", Game.sword_lock)}
		"sword_lock_cut":
			return {"label": "LOCK DASH CUT", "hint": "AUTO: after Alt + W at a locked BETA, the cut goes by itself as it comes into the blade's reach. MANUAL: the dash takes you there and you let the button go yourself.  Applies at once.",
				"value": func() -> String: return "AUTO" if Game.sword_lock_cut else "MANUAL",
				"step": func(_d: int):
					Game.sword_lock_cut = not Game.sword_lock_cut
					Game.save_setting("gameplay", "sword_lock_cut", Game.sword_lock_cut)}
		"jump_slash_assist":
			return {"label": "JUMP SLASH ASSIST", "hint": "In Jump Mode, lower normal sword swings for short BETA in front of you. Aim up to keep the cut high. Switch OFF for manual aim.",
				"value": func() -> String: return _on(Game.jump_slash_assist),
				"step": func(_d: int):
					Game.jump_slash_assist = not Game.jump_slash_assist
					Game.save_setting("gameplay", "jump_slash_assist", Game.jump_slash_assist)}
		"aim_assist":
			return {"label": "AIM ASSIST", "hint": "With the reticle close beside a BETA, the guns converge on it. SLIGHT: a hair off still hits. MODERATE: a clear near miss. GENEROUS: a wide one, for a controller's stick. The rounds still scatter as ever. In a sortie, the TSF's console [%s] takes AIM ASSIST ON and AIM ASSIST OFF.  Applies at once." % KeyBinds.short("os_terminal"),
				"value": func() -> String: return String(Game.AIM_NAMES[Game.aim_level()]),
				"step": func(d: int): Game.set_aim_level(posmod(Game.aim_level() + d, 4))}
		"xinba":  # (XINBA'S MOD, BUILT IN: scripts/xinba/xinba_content.gd; read once at the start)
			return {"label": "XINBA'S TECH TREE", "hint": "Xinba's mod, built in: 45 more TSFs, 13 guns, missile racks and a research tree (F8 in the hangar). While it's on, the F-15J, Type-94, A-10 and AMWS-21 have to be researched too. Restart the game after changing it. In multiplayer everyone needs the same setting.",
				"value": func() -> String:
					var want: bool = Game.get_setting("gameplay", "xinba", XinbaContent.DEFAULT) == true  # (XinbaContent.wanted(), from a test run's own file too)
					var held := XinbaContent.held() if want else ""
					return _on(want) + ("" if want == XinbaContent.on() else "  (%s)" % held if held != "" else "  (RESTART)"),
				"step": func(_d: int):
					Game.save_setting("gameplay", "xinba", Game.get_setting("gameplay", "xinba", XinbaContent.DEFAULT) != true)}
		"xinba_light":  # (also Alt+F7 and the F8 board's LIGHTING, which pick its strength: scripts/xinba/light/Light.gd keeps this setting)
			return {"label": "XINBA'S LIGHTING", "hint": "Xinba's sunlight, shadows and rain mist in missions. OFF: the game's own lighting, which runs faster. Picking a graphics preset sets this too: ON from MEDIUM up, OFF below. Alt+F7 switches it in a mission. How strong it is: F8 in the hangar.  Applies at once.",
				"value": func() -> String:
					return _on(XinbaLighting.saved()) + ("" if XinbaLighting.node() == null or XinbaLighting.can() else "  (NOT WITH THIS RENDERER)"),
				"step": func(_d: int): XinbaLighting.choose(not XinbaLighting.saved())}
		"causality":
			return {"label": "CAUSALITY GLITCH", "hint": "OFF: permadeath. A pilot who dies is gone, yours and your wingmates'. YOU ONLY, WINGMATES ONLY or EVERYONE: those who die in a mission are back alive at the base afterwards, and nobody can quite explain it. In multiplayer the host's setting counts, as it stood when the session was made.",
				"value": func() -> String: return ("%s (HOST)" % Causality.NAMES[Causality.who()]) if Net.role != "solo" else String(Causality.NAMES[Game.causality]),
				"step": func(d: int):
					if Net.role != "solo":
						return  # (the session's: set when it was made)
					Game.causality = posmod(Game.causality + d, Causality.NAMES.size())
					Game.save_setting("gameplay", "causality", Game.causality)}
		"pod_own_hand":
			return {"label": "POD: TURN THE SIDEARM ON YOURSELF", "hint": "ON: when BETA are breaking into your pod, you can turn your sidearm on yourself. It counts as the death that was coming, and nothing is shown. OFF: it's never offered. You can still draw and fire at the hatch.",
				"value": func() -> String: return _on(Game.pod_own_hand), "step": func(_d: int):
					Game.pod_own_hand = not Game.pod_own_hand
					Game.save_setting("gameplay", "pod_own_hand", Game.pod_own_hand)}
		"flight2":
			return {"label": "FLIGHT 2 SORTIES", "hint": "How often the other flight of your wing goes out on sorties of its own, after yours. The MISSION BOARD's FLIGHT 2 tab shows how they did. In multiplayer the host's setting counts.",
				"value": func() -> String: return String(FlightTwo.FREQ_NAMES[FlightTwo.freq()]),
				"step": func(d: int): FlightTwo.set_freq(FlightTwo.FREQS[posmod(FlightTwo.FREQS.find(FlightTwo.freq()) + d, FlightTwo.FREQS.size())])}
		"flight2_ask":
			return {"label": "FLIGHT 2: ASK ME FIRST", "hint": "ON: you're asked before they go (SEND THEM / NOT THIS TIME on the FLIGHT 2 tab).",
				"value": func() -> String: return _on(FlightTwo.ask_first()), "step": func(_d: int): FlightTwo.set_ask(not FlightTwo.ask_first())}
		"mp_view":
			return {"label": "VIEW IN MULTIPLAYER", "hint": "For the games you host. ANY: every pilot switches views as they like (F3, F4). FIRST PERSON ONLY: everyone flies from the cockpit. THIRD PERSON ONLY: everyone flies from the outside views. The host's setting counts, as it stood when the session was made.",
				"value": func() -> String: return ("%s (HOST)" % MpView.NAMES[MpView.rule()]) if Net.role != "solo" else String(MpView.NAMES[Game.mp_view]),
				"step": func(d: int):
					if Net.role != "solo":
						return  # (the session's: set when it was made)
					Game.mp_view = posmod(Game.mp_view + d, MpView.NAMES.size())
					Game.save_setting("gameplay", "mp_view", Game.mp_view)}
		"others_decals":
			return {"label": "OTHER PLAYERS' DECALS", "hint": "The images other players have made for their TSFs. PRIVATE GAMES: shown in private and LAN games, hidden in games on the public server list. The built-in decals always show.",
				"value": func() -> String: return String(DecalNet.MODE_NAMES[DecalNet.mode()]),
				"step": func(d: int): DecalNet.set_mode(DecalNet.MODES[posmod(DecalNet.MODES.find(DecalNet.mode()) + d, DecalNet.MODES.size())])}
		"others_pics":
			return {"label": "OTHER PLAYERS' PICTURES", "hint": "The pictures other players chose for their pilots (MODS > CUSTOM PILOTS), on the radio and in the base. HIDDEN: none are taken, their usual faces show. Back to SHOWN: from your next time in the base.",
				"value": func() -> String: return "SHOWN" if OwnPilot.shown() else "HIDDEN",
				"step": func(_d: int): OwnPilot.set_shown(not OwnPilot.shown())}
		# --- AESTHETICS ---
		"retro_pose":
			return {"label": "S RETRO POSE", "hint": "ON: thrusting backwards, the jump units swing round and brake with their main nozzles. OFF: the original pose, with small jets out of their tops. F-4, F-15 and Type-94.  Applies at once.",
				"value": func() -> String: return _on(MechModel.retro_pose, "OFF (ORIGINAL)"),
				"step": func(_d: int):
					MechModel.retro_pose = not MechModel.retro_pose
					Game.save_setting("display", "retro_pose", MechModel.retro_pose)}
		"ground_skate":
			return {"label": "GROUND SKATE POSE", "hint": "ON: boosting along right over the ground, your TSF drops into a low, wide skating stance. OFF: the original pose.  Applies at once.",
				"value": func() -> String: return _on(GroundSkate.enabled, "OFF (ORIGINAL)"),
				"step": func(_d: int):
					GroundSkate.enabled = not GroundSkate.enabled
					Game.save_setting("display", "ground_skate", GroundSkate.enabled)}
		"hate_mode":
			return {"label": "HATE MODE", "hint": "ON: the loading screen shows real hate comments about this game instead of tips. Some of them swear.",
				"value": func() -> String: return _on(HateMode.on()),
				"step": func(_d: int): HateMode.set_on(not HateMode.on())}
		"casings":
			return {"label": "36 MM CASINGS", "hint": "Spent cases flying from the 36 mm guns. The rounds are caseless in the lore, so it's OFF to start with. The 57 mm always throws its cases.  Applies at once.",
				"value": func() -> String: return _on(Game.cases_36),
				"step": func(_d: int):
					Game.cases_36 = not Game.cases_36
					Game.save_setting("gameplay", "cases_36", Game.cases_36)}
		"hit_glitch":
			return {"label": "HIT INTERFERENCE", "hint": "LORE cockpit: the picture breaks up for a moment when your TSF is hit. VIEW ONLY: the HUD stays steady. OFF: none of it.  Applies at once.",
				"value": func() -> String: return String(Game.HIT_GLITCH_NAMES[Game.hit_glitch]),
				"step": func(d: int):
					Game.hit_glitch = posmod(Game.hit_glitch + d, Game.HIT_GLITCH_NAMES.size())
					Game.save_setting("display", "hit_glitch", Game.hit_glitch)}
		"chase_roll":  # (ChaseRoll: a player's suggestion 2026-12-21)
			return {"label": "CHASE CAMERA ROLL", "hint": "Third person only. HORIZON: the view keeps the horizon level. FOLLOW TSF: the view rolls with your TSF, so upside down it stays the right way up on screen and the world turns over instead. The cockpit is the same either way.  Applies at once.",
				"value": func() -> String: return "FOLLOW TSF" if preload("res://scripts/chase_roll.gd").on() else "HORIZON",
				"step": func(_d: int): preload("res://scripts/chase_roll.gd").set_on(not preload("res://scripts/chase_roll.gd").on())}
		"spin_view":
			return {"label": "SWORD SPIN VIEW", "hint": "First person only. STEADY: the cockpit keeps facing your aim during the Q+E sword spin. SPINS WITH TSF: the view goes round with your TSF, which can make you feel sick. Always steady in VR.  Applies at once.",
				"value": func() -> String: return "SPINS WITH TSF" if preload("res://scripts/spin_view.gd").on() else "STEADY",
				"step": func(_d: int): preload("res://scripts/spin_view.gd").set_on(not preload("res://scripts/spin_view.gd").on())}
		"auto_assist":
			return {"label": "AUTO TERRAIN FOLLOW", "hint": "ON: switching between NOE and jump mode turns terrain follow on by itself. OFF: both start without it, so your height is up to you. X still turns it on and off.  Applies at your next switch.",
				"value": func() -> String: return _on(Game.auto_assist),
				"step": func(_d: int):
					Game.auto_assist = not Game.auto_assist
					Game.save_setting("gameplay", "auto_assist", Game.auto_assist)}
		"distress":
			return {"label": "DISTRESS BEACONS", "hint": "Marks pilots in trouble, each with its own shape, colour and sound: pink for a TSF that's down, amber for an escape pod, yellow for a pilot on foot. STANDARD: small. BOLD: big, with their name. OFF: no marks or sound. Turn your own on or off from the radio wheel.  Applies at once.",
				"value": func() -> String: return String(Game.DISTRESS_NAMES[Game.distress_mode]),
				"step": func(d: int):
					Game.distress_mode = posmod(Game.distress_mode + d, Game.DISTRESS_NAMES.size())
					Game.save_setting("display", "distress", Game.distress_mode)}
		"fp_marker":
			return {"label": "FLIGHT PATH MARKER", "hint": "ON: a small winged circle on the HUD shows where your TSF is actually going, apart from where it points and aims. A crossed circle: you're flying backwards. Only when flying or jumping at speed.  Applies at once.",
				"value": func() -> String: return _on(Game.fp_marker),
				"step": func(_d: int):
					Game.fp_marker = not Game.fp_marker
					Game.save_setting("display", "fp_marker", Game.fp_marker)}
		"col_warn":
			return {"label": "COLLISION WARNING", "hint": "ON: if your course will hit a big BETA, a wall, a building or the ground in about 2 seconds, the flight path marker turns red with COLLISION, and a red arrow points to it when it's off the screen, with a tone.  Applies at once.",
				"value": func() -> String: return _on(Game.col_warn),
				"step": func(_d: int):
					Game.col_warn = not Game.col_warn
					Game.save_setting("display", "col_warn", Game.col_warn)}
		"pilot_comms":
			return {"label": "PILOT COMMS", "hint": "A look only. OFF: a still picture beside the radio's words. CAMERA: a pilot talking on the radio moves and speaks in a small window low on the screen. VN LARGE: a bigger one where there is room. Not in VR; anyone without a moving face keeps the still picture.  Applies at once.",
				"value": func() -> String: return String(Game.COMMS_NAMES[Game.pilot_comms]),
				"step": func(d: int):
					Game.pilot_comms = posmod(Game.pilot_comms + d, Game.CommsMode.size())
					Game.save_setting("display", "pilot_comms", Game.pilot_comms)}
		"radar_orient":
			return {"label": "RADAR", "hint": "NORTH UP: the scope stays fixed, N at the top. HEADING UP: the scope turns so the way your TSF faces is always up, and N moves round the edge. The zoom key changes the range.  Applies at once.",
				"value": func() -> String: return "HEADING UP" if Game.radar_heading else "NORTH UP",
				"step": func(_d: int):
					Game.radar_heading = not Game.radar_heading
					Game.save_setting("display", "radar_heading", Game.radar_heading)}
		"squad_marks":
			return {"label": "SQUADMATE MARKERS", "hint": "SUBTLE: a small faint triangle over each of your flight, gone when you're close. BOLD: a bigger green one with the distance, always there, and they're green on the radar too.  Applies at once.",
				"value": func() -> String: return "BOLD" if Game.squad_bold else "SUBTLE",
				"step": func(_d: int):
					Game.squad_bold = not Game.squad_bold
					Game.save_setting("display", "squad_bold", Game.squad_bold)}
		"other_flight":
			return {"label": "OTHER FLIGHT", "hint": "ONE LINE: the other flight shows as one line on the roster, \"SHIDEN FLIGHT 3/4\". EACH PILOT: a row for every pilot of it, under your own flight's.  Applies at once.",
				"value": func() -> String: return "EACH PILOT" if OtherWing.roster_each() else "ONE LINE",
				"step": func(_d: int): OtherWing.set_roster_each(not OtherWing.roster_each())}
		"vr_turn":
			return {"label": "VR TURNING", "hint": "In a VR headset, the right stick turns your TSF: SMOOTH for as long as it's held, or in STEPS, so far for each flick, which is easier on the stomach.",
				"value": func() -> String: return "SMOOTH" if Game.vr_step == 0 else "STEPS: %d DEGREES" % Game.vr_step,
				"step": func(d: int):
					Game.vr_step = Game.VR_STEPS[posmod(Game.VR_STEPS.find(Game.vr_step) + d, Game.VR_STEPS.size())]
					Game.save_setting("vr", "turn", Game.vr_step)}
		"lore_seat":
			return {"label": "LORE COCKPIT SEAT", "hint": "LORE cockpit, with the sensor feed on. SHOWN: the seat, consoles and your pilot are half see-through. HIDDEN: none of them, just the world. With the feed off they're always there.  Applies at once.",
				"value": func() -> String: return "SHOWN" if Game.lore_seat else "HIDDEN",
				"step": func(_d: int):
					Game.lore_seat = not Game.lore_seat
					Game.save_setting("display", "lore_seat", Game.lore_seat)}
		"death_scenes":
			return {"label": "DEATH SEQUENCES", "hint": "ON: your own death plays out in front of you. OFF: the picture just fades to static, then the mission info.  Applies at once.",
				"value": func() -> String: return _on(Game.death_scenes),
				"step": func(_d: int):
					Game.death_scenes = not Game.death_scenes
					Game.save_setting("display", "death_scenes", Game.death_scenes)}
		"tsftex":
			return {"label": "TSF TEXTURES", "hint": "The wear, panel lines and grime on every TSF. OFF: flat paint.  Applies at once.",
				"value": func() -> String: return _on(MechModel.surf_on), "step": func(_d: int): Game.set_tsf_textures(not MechModel.surf_on)}
		# --- CONTROLLER ---
		"pad_on":
			return {"label": "CONTROLLER", "hint": "Plug one in and it works: Xbox, PlayStation, Switch and most others. Found: %s." % (PadInput.pad_name() if PadInput.pad_name() != "" else "none plugged in"),
				"value": func() -> String: return _on(PadInput.on), "step": func(_d: int): PadInput.save_option("on", not PadInput.on)}
		"pad_speed":
			return {"label": "AIM SPEED", "hint": "How fast the aiming stick turns you, 1 to 10. It slows by itself when you zoom in.",
				"value": func() -> String: return str(PadInput.speed), "step": func(d: int): PadInput.save_option("speed", posmod(PadInput.speed - 1 + d, 10) + 1)}
		"pad_invert":
			return {"label": "INVERT AIM UP / DOWN", "hint": "ON: pull the stick back to look up, as in an aircraft.",
				"value": func() -> String: return _on(PadInput.invert), "step": func(_d: int): PadInput.save_option("invert", not PadInput.invert)}
		"pad_swap":
			return {"label": "STICKS", "hint": "Which stick moves the TSF and which one aims.",
				"value": func() -> String: return "LEFT AIMS" if PadInput.swap_sticks else "RIGHT AIMS", "step": func(_d: int): PadInput.save_option("swap_sticks", not PadInput.swap_sticks)}
		"pad_zone":
			return {"label": "STICK DEAD ZONE", "hint": "How far a stick moves before it counts. LARGE if yours drifts when you let go.",
				"value": func() -> String: return PadInput.zone,
				"step": func(d: int): PadInput.save_option("zone", PadInput.ZONES.keys()[posmod(PadInput.ZONES.keys().find(PadInput.zone) + d, PadInput.ZONES.size())])}
		"pad_buttons":
			return {"label": "BUTTONS", "hint": "Which button does what. The quick menu (%s) has every lesser switch, so they don't need one." % PadInput.code_name(PadInput.code_of(PadInput.QUICK)),
				"value": func() -> String: return "CHANGE", "open": true}
		# --- AI CHAT ---
		"ai_key":
			return {"label": "AI CHAT SERVICE", "hint": "Set up OpenRouter, Ollama or another service and the characters in the base answer whatever you type. Without one they use their written lines. Kept on this PC only.",
				"value": func() -> String: return AiShare.mode_label(AiShare.mode()).trim_prefix("AI: ").to_upper(), "open": true}
		"ai_model":
			return {"label": "AI CHAT MODEL", "hint": "Which model plays the characters on your service (and for your guests, if you share it).",
				"value": func() -> String: return CharChat.model_label(), "step": func(d: int): CharChat.cycle_model(d)}
		"chat_logs":
			return {"label": "SAVE CHAT LOGS", "hint": "ON: every chat with a character is saved as a text file on this PC, and the characters can look back through your earlier chats with them. OFF: nothing is saved and they only remember what's in their memory of you.",
				"value": func() -> String: return _on(Game.chat_logs),
				"step": func(_d: int):
					Game.chat_logs = not Game.chat_logs
					Game.save_setting("ai", "chat_logs", Game.chat_logs)}
		"chat_logs_folder":
			return {"label": "OPEN CHAT LOGS FOLDER", "hint": "One folder per pilot, one text file per character.", "open": true,
				"value": func() -> String: return ""}
		"ai_share":
			return {"label": "SHARE AI CHAT", "hint": "Guests without a key talk to the characters through yours. The key itself never leaves this PC.%s" % (
					"  You have no key yet, so there's nothing to share." if not AiShare.ready() and not AiShare.mock() else ""),
				"value": func() -> String: return "%s  (%s)" % [_on(AiShare.sharing()), AiShare.counter_text()],
				"step": func(_d: int): AiShare.set_sharing(not AiShare.sharing())}
	return {}
