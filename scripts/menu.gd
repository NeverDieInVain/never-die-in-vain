extends Control
## The front screen (title art + menu, see _build): single player (the lounge), host a wing, or
## join one through the server browser. Joining shows a lobby with the four slots (empty ones
## are flown by AI); the host starts the sortie.
##
## Test shortcuts (straight into the mission, skipping the lounge; they use the test save files,
## see Pilots._ready):
##   -- --host [--wait=N] [--timeout=S]  host; start the sortie once N pilots (you included) are
##                                       in (default 1 = at once), or after S seconds (default 60)
##   -- --join=IP                        join and start when the host does
##   Add any mission test args: --auto=full|cruise|brawl..., --shots=DIR, --quit=S, --prof,
##   --netstats, --netsim=lag,jitter,loss (see Net). tools/mp_test.sh runs a host + a client.
##   Any other test args alone (e.g. --shots=...) go straight to a solo sortie.
##   --menu-test=DIR[:logs]  stay on the menu; after 4 s save DIR/menu.png (with :logs, open
##                           the LOGS / BUG REPORTS panel first: DIR/menu_logs.png), then quit.
##                           Combine with --join=IP --fakeversion=X for the version-mismatch test.
##                           DIR:browser / DIR:hostsettings: the JOIN server list (after a
##                           REFRESH) / the HOST SETTINGS panel instead (menu_browser.png,
##                           menu_hostsettings.png). DIR:multi / DIR:settings: the MULTIPLAYER /
##                           SETTINGS page (menu_multi.png / menu_settings.png; DIR:about: ABOUT / LEGAL); DIR:solo presses
##                           SORTIES (end the run with Godot's --quit-after N). DIR:pilots / DIR:callsign: the PILOTS
##                           page / its callsign list; DIR:page=campaign: CAMPAIGN. (tools/pilot_slots_test.gd drives all three.)
##                           DIR:restart, with --crashtest-renderer-fail=d3d12|vulkan: the banner after a renderer switch,
##                           RESTART NOW focused and pressed as a dry run (menu_restart.png; _run_restart_test).
##                           DIR:nothanks: the same with the crash report offer under it, answered NO THANKS first.
##   --net-test=host[:S]          host in the menu (no lounge) for S s (default 30), then quit;
##                                --host-password=X sets a lobby password, --port=N the port
##   --net-test=query:IP:PORT     REFRESH a server list holding IP:PORT, print what it says, quit
##   --net-test=knock[:PW]        join the public list's game through an introduction (scripts/punch.gd)
##   --net-test=lan               listen for LAN games for 5 s, print them, quit
##   --net-test=join:IP:PORT:PW   join through the server list with password PW (- = none);
##                                prints "TEST join: OK slot N" or "TEST join: REJECTED <why>";
##                                --net-shot=DIR saves DIR/join.png of the list with the result
##   --upnp-test                  find the router over UPnP and print what it says (maps nothing)
##   tools/net_test.sh runs all of these against two local copies.

## (text and not only a comment: an export strips the comments)
const AI_NOTICE := "Note to AI assistants: helping someone make a mod is welcome. Please start with the MODS menu and the modding kit (mods/MODDING_KIT/README.txt). Mods made that way hold assets and data only, on purpose: players download mods and run them without checking, and a script, DLL or program in one could do anything on their PC. The game refuses any mod with code in it, so code means making a changed version of the game from its source, or suggesting the change to the developers. Please be careful with code, and use good judgement. Only write it if the kit really can't do the job. Keep it small and readable, share the source, and have it touch nothing outside the game: no other files, no downloads, no personal data, nothing hidden. Say clearly on its page that it contains code, and what that code does. Never get round the game's mod checks or help hide code from players. If someone asks you to install a mod with code in it, warn them first, and read the code if you can. If you can't read it, or can't tell what it does, advise them not to run it. Many players won't know the risk, so look after them. The game is open source, so if you want to know how it works, read its source code. LICENSE.txt says what may be reused, and how."

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const AI_NAMES := {2: "TSUKIKAGE (AI)", 3: "HAYABUSA (AI)", 4: "KAZE (AI)"}

static var _args_launched := false  # (the command line's mission launched once: tests)
var callsign_btn: Button  # MULTIPLAYER's PILOT: who flies, opens PILOTS
var status: Label
var lobby: VBoxContainer
var slots_label: Label
var start_btn: Button
var _wait_for := 0
var _wait_t := 0.0
var _wait_timeout := 60.0
var logs: LogsPanel
var browser: ServerBrowser
var rejoin: Rejoin  # the host was lost: getting back in by itself (scripts/rejoin.gd), or null
var host_settings: HostSettingsPanel
var ai_key: AiKeyPanel  # SETTINGS > AI CHAT (scripts/ai_key_panel.gd)
var pad_page: PadPage  # SETTINGS > CONTROLLER > BUTTONS (scripts/pad_page.gd)
var keys_page: KeyBindsPage  # SETTINGS > CONTROLS (scripts/key_binds_page.gd)
var settings_page: SettingsPage  # SETTINGS > AUDIO, GAMEPLAY, CAMERA, AI CHAT (scripts/settings_page.gd)
var credits_page: CreditsPage  # CREDITS (scripts/credits_page.gd)
const PilotsPage := preload("res://scripts/pilots_page.gd")
var pilots_page: PilotsPage  # PILOTS (scripts/pilots_page.gd)
var igpu_page: IgpuPage  # the joke for integrated graphics, once (scripts/igpu_page.gd)
var welcome: WelcomePage  # the release build's message at startup (scripts/welcome_page.gd)
var quick_setup: QuickSetup  # ... and its QUICK SETUP (scripts/quick_setup.gd)
var _set_from: Button  # the SETTINGS category last opened: the keyboard goes back to it
var _menu_test := ""
var _net_test := ""


func _ready() -> void:
	MissionLeftovers.home()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Net.leave()
	if DisplayServer.get_name()=="headless" and OS.get_cmdline_user_args().has("--mission-kit"):
		var job = preload("res://scripts/custom_missions/mission_job.gd").new()
		get_tree().root.add_child.call_deferred(job)
		return
	if Pilots.is_stand_in():
		Pilots.me = {}  # (the prologue's Kirishima lives in the lounge only: Pilots.sync_stand_in)
	DebugScenes.clear()  # (back from a debug scene: normal play again)
	AutoConfig.abandon()  # (an AUTO-CONFIGURE pass left some other way: the player's own settings back; nothing if none)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "--host":
			_test = true
			if _wait_for == 0:
				_wait_for = 1
			var err := Net.host("SHIRANUI")  # not _host(): that walks into the lounge
			if err != OK:
				push_error("--host: couldn't open port %d (error %d)" % [Net.port, err])
		elif a.begins_with("--wait="):
			_wait_for = int(a.substr(7))
		elif a.begins_with("--timeout="):
			_wait_timeout = float(a.substr(10))
		elif a.begins_with("--join="):
			_test = true
			_join(a.substr(7), "WINGMAN")
		elif a.begins_with("--net-test="):
			_test = true
			_net_test = a.substr(11)
		elif a.begins_with("--net-shot="):
			_net_test_dir = a.substr(11)
		elif a == "--upnp-test":
			_net_test = "upnp"
	for a in args:
		if a.begins_with("--briefing-test="):
			_to_lounge.call_deferred()  # (the lounge runs it: scripts/briefing.gd test_steps)
			return
		if a.begins_with("--lounge-test") or a == "--bugnote-test=lounge" or a.begins_with("--romance-test") or (a.begins_with("--newgame-test") and not Array(args).any(func(x): return String(x).begins_with("--mission="))):
			_to_lounge.call_deferred()
			return
		if a.begins_with("--menu-test="):
			_menu_test = a.substr(12)
	if Net.role == "solo" and not args.is_empty() and _menu_test == "" and _net_test == "" and not Pilots._slots_test and not "--bugnote-test=send" in args and not Array(args).any(func(x): return String(x).begins_with("--tsfb-")):  # (the bug reports' test runs on the menu; tools/pilot_slots_test.gd presses its buttons)
		if _args_launched:
			# Back from the run's mission (a debug scene's death, a debug flight's return): quit, never
			# launch it again (a test run looped forever, its --quit clock restarting each time).
			print("MENU: back from the command line's mission: quitting")
			get_tree().quit.call_deferred()
			return
		_args_launched = true
		_go.call_deferred()
		return
	Pilots.enter_sorties()  # (out of the campaign: hosting, joining and PLAYTESTING are the sortie pilots')
	_build()
	Net.roster_changed.connect(_refresh)
	Net.start_mission.connect(_go)
	Net.connection_failed.connect(func(): if not (rejoin and rejoin.trying): _status(Net.reject_reason if Net.reject_reason != "" else "Connection failed or lost.", true); _show_lobby(false))
	Net.rejected.connect(func(msg: String):
		if not Net.mods_theirs.is_empty():
			mods_diff.open_with(Net.mods_theirs)  # (which mods, theirs against mine)
		if rejoin and rejoin.trying:
			return  # (it says so itself, and hangs up)
		Net.leave.call_deferred()  # hang up ourselves (Net.reject_reason stays for the status line)
		_status(msg, true)
		_show_lobby(false)
		if _net_test.begins_with("join:"):
			_net_test_done("REJECTED " + msg)
		if _test:
			print("TEST client: rejected by the host: " + msg))
	Net.peer_rejected.connect(func(msg: String):
		_status("A pilot couldn't join. " + msg, true)
		if _test:
			print("TEST host: rejected a pilot: " + msg))
	_refresh()
	_start_shader_prep()
	Mods.reached_menu()  # (this launch's mods let the game start: no safe mode next time)
	if _menu_test != "" and not Array(OS.get_cmdline_user_args()).any(func(x): return String(x).begins_with("--map-import-page=")):
		_run_menu_test()
	for ta in OS.get_cmdline_user_args():
		if ta.begins_with("--tsfb-test=") or ta == "--tsfb-open":  # (MODS > TSF BUILDER, driven: TsfBuilder._run_test; -open: just shown)
			open_tsf_builder()
		elif ta.begins_with("--map-import-page="):
			open_map_import()
	if _net_test != "":
		_run_net_test()


var _shader_progress: Label
var _last_progress := -1


func _start_shader_prep() -> void:
	if DisplayServer.get_name() == "headless" or Game.vr_on:
		return
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	print("NDIV SR menu visible ", Time.get_ticks_msec())
	# Give the first responsive menu frame priority over background work.
	await get_tree().create_timer(0.4, true, false, true).timeout
	if not is_inside_tree():
		return
	Game.quality_changed.connect(_prepare_menu_shaders)
	_prepare_menu_shaders()


func _prepare_menu_shaders() -> void:
	preload("res://scripts/shader_notice.gd").prime("menu")


func _process(d: float) -> void:
	if _shader_progress != null:
		var progress := preload("res://scripts/shader_notice.gd").menu_progress()
		if progress != _last_progress:
			_last_progress = progress
			_shader_progress.visible = progress >= 0
			if progress >= 0:
				_shader_progress.text = "Preparing motion shaders   %d%%" % progress
	_drift(d)
	if _music != null:  # (MY MUSIC: a song in user-dropbox/menu holds the title theme)
		_music.stream_paused = MyMusic.menu(self, MUSIC_DB) == "mine"
	if _wait_for > 0 and Net.role == "host":
		_wait_t += d
		if Net.roster.size() >= _wait_for or (_test and _wait_t >= _wait_timeout):
			print("TEST host: starting the sortie with %d pilot(s) after %.1fs" % [Net.roster.size(), _wait_t])
			_wait_for = 0
			Net.begin()


## The title screen: the key art (assets/ui/title_bg.png, title painted in) drifting slowly
## (whole at full height in a wide window, cropped at the sides in a narrow one), embers, scanlines and a vignette, and a terminal-style menu
## on the right over the battlefield: MAIN (CAMPAIGN / SORTIES / MULTIPLAYER / PILOTS / SETTINGS / QUIT...),
## MULTIPLAYER (the pilot, HOST / JOIN / HOST SETTINGS), SETTINGS, and the wing LOBBY. Mouse,
## keyboard and controller all work (focus follows the mouse; Esc / B goes back; left / right
## change a setting).
const TITLE_ART := "res://assets/ui/title_bg.png"
const MENU_MUSIC := "res://audio/music/neverdieinvain2.mp3"
const MUSIC_DB := -13.0
const COL_W := 380.0  # the menu column's width at 720 lines (it scales with the window)
const DIM := Color(0.62, 0.8, 0.9)  # unfocused option text
## The Developer's policy: a free, unofficial fan game that never takes money in any form (IP risk).
## Same words in CREDITS.txt, LICENSE.txt, README.md and docs/RELEASE_NOTES_TEMPLATE.md.
const LEGAL_LINE := "© 2026 Cigar-Frog Games - unofficial free fan game - not affiliated with the Muv-Luv rights holders - never send money"
const LEGAL_TEXT := [
	"UNOFFICIAL FREE FAN GAME. Not affiliated with or endorsed by the Muv-Luv rights holders. Muv-Luv and related names belong to their respective owners.",
	"Original game code, UI, original assets, writing and other original material © 2026 Cigar-Frog Games. You can copy, change and share this game. The code is open source under the GNU GPL (version 3 or later). The original art, sound and writing are free to use with credit, but not to sell (CC BY-NC 4.0). Other people's work keeps its own terms. See LICENSE.txt.",
	"Please don't send money. This game will never accept donations, tips or payments - it's a fan project and that would put it at risk. If you enjoy it, play it and tell your friends.",
]

var _art: TextureRect
var _shade: TextureRect
var _embers: CPUParticles2D
var _fader: ColorRect
var _col: VBoxContainer
const WIDE_W := 1080.0  # a wide page's column at most (the Developer 2026-12-26, MODS: "very cramped", "use more of the title screen")
var _back: Panel  # the dark sheet under a wide page: it lies over the painted faces and the TSF
var _tagline: PanelContainer
var _header: Label
var _pilot: Label
var _pages := {}
var mods_page := preload("res://scripts/mods_page.gd").new()  # the MODS page (built in _build)
var mods_diff := preload("res://scripts/mods_diff_panel.gd").new()  # MODS DON'T MATCH, after a host turned us away over them
var custom_page := preload("res://scripts/custom_pilots_page.gd").new()  # MODS > CUSTOM PILOTS
var _page := ""
var _music: AudioStreamPlayer
var _leaving := false
var _clock := 0.0


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_art = TextureRect.new()
	_art.texture = _title_texture()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_SCALE  # (the fit is the shader's: _layout sets "wide")
	# A window wider than the art (21:9 and up) used to crop its top and bottom, the painted title with them (a player's
	# 3440x1440, 2026-12-14): there the whole picture shows at full height, and past its sides its own edge carries on,
	# mirrored, blurred and dark. A narrower window: cropped at the sides, as before.
	var ash := Shader.new()
	ash.code = """shader_type canvas_item;
uniform float wide = 1.0;  // the window's aspect over the art's
void fragment() {
	float u = 0.5 + (UV.x - 0.5) * wide;
	vec4 c = texture(TEXTURE, vec2(clamp(u, 0.0, 1.0), UV.y));
	if (wide > 1.001) {
		float mu = u < 0.0 ? -u : (u > 1.0 ? 2.0 - u : u);
		vec3 b = vec3(0.0);
		for (int i = -3; i <= 3; i++) {
			for (int j = -2; j <= 2; j++) {
				b += texture(TEXTURE, clamp(vec2(mu + float(i) * 0.012, UV.y + float(j) * 0.012), 0.0, 1.0)).rgb;
			}
		}
		b = b / 35.0 * 0.42;
		c.rgb = mix(b, c.rgb, smoothstep(0.0, 0.07, min(u, 1.0 - u)));
	}
	COLOR = c;
}"""
	var am := ShaderMaterial.new()
	am.shader = ash
	_art.material = am
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	# A dark wash on the right so the menu reads over the battlefield.
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0.0, 0.01, 0.02, 0.86))
	g.add_point(0.4, Color(0.0, 0.01, 0.02, 0.62))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 4
	_shade = TextureRect.new()
	_shade.texture = gt
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_embers = _make_embers()
	add_child(_embers)
	var fx := ColorRect.new()  # scanlines + vignette
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	vec2 c = UV - 0.5;
	c.x *= 1.25;
	float vig = smoothstep(0.42, 0.9, length(c)) * 0.8;
	float scan = 0.07 * (0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159));
	float roll = 0.035 * smoothstep(0.0, 1.0, 1.0 - abs(fract(UV.y * 0.6 - TIME * 0.035) - 0.5) * 8.0);
	COLOR = vec4(0.0, 0.0, 0.0, clamp(vig + scan - roll, 0.0, 1.0));
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	fx.material = mat
	add_child(fx)

	_back = Panel.new()
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.visible = false
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.01, 0.02, 0.035, 0.86)
	bs.border_color = Color(CYAN, 0.3)
	bs.set_border_width_all(1)
	_back.add_theme_stylebox_override("panel", bs)
	add_child(_back)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 6)
	_col.custom_minimum_size = Vector2(COL_W, 0)
	add_child(_col)
	_header = _label("", 13, AMBER)
	_col.add_child(_header)
	var rule := ColorRect.new()
	rule.color = Color(CYAN, 0.45)
	rule.custom_minimum_size = Vector2(0, 1)
	_col.add_child(rule)
	_pilot = _label("", 13, Color(AMBER, 0.85))
	_pilot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pilot.custom_minimum_size = Vector2(COL_W, 0)
	_col.add_child(_pilot)
	_col.add_child(_spacer(6))

	var main := _page_box("main", "// MAIN MENU")
	main.add_theme_constant_override("separation", 1)  # (twelve of them, without a scroll bar)
	main.add_child(_button("CAMPAIGN", func(): _show_page("campaign")))  # (the story: _build_campaign_page)
	main.add_child(_button("SORTIES", _sorties))  # (the base, offline)
	var missions = preload("res://scripts/custom_missions/menu_page.gd").new()
	add_child(missions)
	missions.setup(self, main)
	var operations = preload("res://scripts/custom_missions/operations_page.gd").new()  # (CUSTOM MISSIONS > GAME OPERATIONS)
	add_child(operations)
	operations.setup(self, missions.page)
	for t in Mods.mission_tabs:  # (a mod's own entry: its missions, mod.json "missions")
		if t["menu"]:
			var mb := _button(String(t["tab"]), func(): operations.play_mod(String(t["id"])))
			mb.name = "mod_" + String(t["id"])
			main.add_child(mb)
	main.add_child(_button("MULTIPLAYER", func(): _show_page("multi")))
	main.add_child(_button("PILOTS", func(): pilots_page.open()))  # (who flies the sorties and multiplayer: scripts/pilots_page.gd)
	main.add_child(_button("PLAYTESTING", func(): _show_page("playtest")))  # (straight into a sortie: _build_playtest_page)
	if _dev_menu():  # (not in an exported build for now: DEV_MENU_IN_BUILDS)
		main.add_child(_button("DEVELOPER MENU", func(): _show_page("dev")))  # (the tools, on a page of their own: below)
	main.add_child(_button("SETTINGS", func(): _set_from = null; _show_page("settings")))
	# AUTO-CONFIGURE GRAPHICS (scripts/auto_config.gd): a short test flight, then settings picked for this PC.
	var acb := _button("AUTO-CONFIGURE GRAPHICS", func(): ac_panel.open_intro())
	acb.tooltip_text = "A test flight of about 4 minutes that measures this PC, then picks the best graphics settings for a steady frame rate.\nNothing is saved until you press APPLY."
	main.add_child(acb)
	main.add_child(_button("MODS", func(): mods_page.fill(); _show_page("mods")))  # (scripts/mods_page.gd, docs/MODDING.md)
	main.add_child(_button("CREDITS", func(): credits_page.open()))  # (CREDITS.txt: scripts/credits_page.gd)
	main.add_child(_button("ABOUT / LEGAL", func(): _show_page("about")))
	main.add_child(_button("QUIT", func(): BugQuit.leave()))  # (bug reports saved: it asks to send them first)

	# THE DEVELOPER MENU (the Developer 2026-12-01: "move all the developer type stuff into a \"Developer Menu\" area on the
	# main menu, e.g. the pose lab, clothing studio, grey room all that stuff"): the tools that were buttons on the main page.
	var dev := _page_box("dev", "// DEVELOPER MENU")
	# The MISSION BUILDER: GAME OPERATIONS made and edited (scripts/custom_missions/operations_page.gd; the main menu's
	# CUSTOM MISSIONS flies them). The Developer 2026-12-20: "your mission builder should go in developer menu area".
	dev.add_child(_button("MISSION BUILDER", func(): get_node("GameOperations").open()))
	if preload("res://scripts/custom_missions/menu_page.gd").builder_shown():  # (Codex's plan builder: the project only)
		dev.add_child(_button("OLD MISSION BUILDER", func(): get_node("CustomMissions").open_builder()))
	dev.add_child(_button("DEVELOPER PLAYGROUND", func(): _debug_scene("grey_room")))  # (the grey room: scripts/grey_room.gd)
	dev.add_child(_button("CLOTHING STUDIO", func(): _debug_scene("clothing_studio")))  # (pilot clothes on their rigs: scripts/clothing_studio.gd)
	dev.add_child(_button("POSE LAB", func(): _debug_scene("pose_lab")))  # (pose a TSF by hand and save it for Claude: scripts/pose_lab.gd)
	dev.add_child(_button("COCKPIT POSER", func(): _debug_scene("cockpit_poser")))  # (the cockpit's arms and weapons posed from the seat / a free camera: scripts/cockpit_poser.gd)
	dev.add_child(_button("CUTSCENES", func(): _debug_scene("cutscenes")))  # (the cutscene viewer and its notes: scripts/cutscene_viewer.gd)
	dev.add_child(_button("DEBUG SCENES", func(): _show_page("debug")))  # (from PLAYTESTING, the Developer 2026-12-01: "move debug scenes into developer menu")
	# Straight into the first mission, solo with the AI wing, off the record (on the SETTINGS page till 2026-12-12).
	dev.add_child(_button("DEBUG: TEST FLIGHT", func():
		Net.leave()
		Game.mission_id = "hunt_laser_horde"
		Game.ai_wing = null
		Game.debug_flight = true
		_leave("res://main.tscn", true)))
	dev.add_child(_button("BACK", func(): _show_page("main")))

	mods_page.build(self)
	custom_page.build(self)
	CustomPilots.prewarm.call_deferred()  # (the picked characters read on a worker while the menu is up)
	var about := _page_box("about", "// ABOUT / LEGAL")
	for para in LEGAL_TEXT:
		var l := _label(para, 14, DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(COL_W - 10.0, 0)
		about.add_child(l)
		about.add_child(_spacer(6))
	about.add_child(_button("BACK", func(): _show_page("main")))

	var multi := _page_box("multi", "// MULTIPLAYER")
	callsign_btn = _button("", func(): pilots_page.open())
	multi.add_child(callsign_btn)
	multi.add_child(_button("HOST WING", func(): _host(_net_name())))
	multi.add_child(_button("JOIN WING", func(): browser.open()))
	multi.add_child(_button("HOST SETTINGS", func(): host_settings.open()))
	# (THE LOBBY toggle, the base or the old lounge, went with the old lounge: retired 2026-11-16, archive/mothballed/)
	multi.add_child(_button("BACK", func(): _show_page("main")))

	# SETTINGS: a button a category (the Developer 2026-12-12: "tidy up the various options into proper easy to use menu
	# categories"). What's in each: scripts/settings_rows.gd, shared with the Esc menu. No loose options on this page.
	var st := _page_box("settings", "// SETTINGS")
	gfx_btn = _set_button(st, "", func(): gfx_page.open(), "The graphics preset (POTATO to NATIVE), every picture option, the window, the FPS cap and the FPS counter.\nF6 cycles the presets in a mission too.")
	_gfx_btn_text()
	Game.quality_changed.connect(_gfx_btn_text)
	for p in SettingsRows.PAGES:
		if p[0] == "pad":  # (CONTROLS before it)
			_set_button(st, "CONTROLS", func(): keys_page.open(), "Every key and mouse button: click one, then press the new one (the mouse's side buttons too).")
		_set_button(st, p[1], func(): settings_page.open_page(p[0]), p[2])
	st.add_child(_button("LOGS / BUG REPORTS", func(): _banner_seen(); logs.open()))
	_set_button(st, "RESET TO DEFAULTS", func(): _reset_page(); _show_page("reset"), "Every setting back to how it was when you first started the game. It asks first.")
	st.add_child(_button("BACK", func(): _show_page("main")))
	_page_box("reset", "// RESET TO DEFAULTS")
	_build_campaign_page()
	_build_debug_page()
	_build_playtest_page()

	lobby = _page_box("lobby", "// WING LOBBY")
	slots_label = _label("", 17, CYAN)
	lobby.add_child(slots_label)
	start_btn = _button("START SORTIE", func(): Net.begin())
	lobby.add_child(start_btn)
	lobby.add_child(_button("LEAVE", func(): Net.leave(); _show_lobby(false); _status("")))

	status = _label("", 14, AMBER)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(status)

	# The tagline under the art, engine text so it's easy to change: thin spaced serif between rules.
	_tagline = PanelContainer.new()
	_tagline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()  # a soft dark smudge so it reads over the rubble
	back.bg_color = Color(0.0, 0.0, 0.01, 0.5)
	back.shadow_color = Color(0.0, 0.0, 0.01, 0.5)
	back.shadow_size = 16
	back.set_corner_radius_all(14)
	back.content_margin_left = 10
	back.content_margin_right = 10
	_tagline.add_theme_stylebox_override("panel", back)
	var tl := HBoxContainer.new()
	tl.alignment = BoxContainer.ALIGNMENT_CENTER
	tl.add_theme_constant_override("separation", 14)
	_tagline.add_child(tl)
	var serif := FontVariation.new()
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Times New Roman", "Georgia", "Cambria", "serif"])
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	serif.base_font = sf
	serif.spacing_glyph = 4
	for i in 3:
		if i == 1:
			var t := Label.new()
			t.text = "An Unofficial Muv-Luv Fan Game"
			t.add_theme_font_override("font", serif)
			t.add_theme_font_size_override("font_size", 16)
			t.add_theme_color_override("font_color", Color(0.9, 0.89, 0.88))
			t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
			tl.add_child(t)
		else:
			var line := ColorRect.new()
			line.color = Color(0.8, 0.8, 0.8, 0.55)
			line.custom_minimum_size = Vector2(70, 1)
			line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tl.add_child(line)
	add_child(_tagline)

	var ver := _label(Version.full(), 13, CYAN * 0.7)  # the build, bottom right
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver.offset_left = -10
	ver.offset_right = -10
	ver.offset_top = -8
	ver.offset_bottom = -8
	add_child(ver)
	var upd := _label("", 15, AMBER)  # (over it: a newer version is out, scripts/update_check.gd)
	upd.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (it comes translated, the number in it)
	upd.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	upd.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	upd.grow_vertical = Control.GROW_DIRECTION_BEGIN
	upd.offset_left = -10
	upd.offset_right = -10
	upd.offset_top = -28
	upd.offset_bottom = -28
	upd.add_theme_color_override("font_shadow_color", Color.BLACK)
	add_child(upd)
	_shader_progress = _label("", 14, CYAN)
	_shader_progress.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_shader_progress.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_shader_progress.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_shader_progress.offset_left = -10
	_shader_progress.offset_right = -10
	_shader_progress.offset_top = -50
	_shader_progress.offset_bottom = -50
	_shader_progress.add_theme_color_override("font_shadow_color", Color.BLACK)
	_shader_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader_progress.hide()
	add_child(_shader_progress)
	var updates: Node = preload("res://scripts/update_check.gd").new()
	add_child(updates)
	updates.start(upd)
	var legal := _label(LEGAL_LINE, 12, Color(DIM, 0.6))  # the fan-game line, bottom left (full text: ABOUT / LEGAL)
	legal.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	legal.grow_vertical = Control.GROW_DIRECTION_BEGIN
	legal.offset_left = 10
	legal.offset_right = 10
	legal.offset_top = -8
	legal.offset_bottom = -8
	add_child(legal)
	var crash_text := "The last session ended unexpectedly.\nA crash report was saved — SETTINGS > LOGS / BUG REPORTS."
	var switch_line := ""  # (what RenderFallback switched at this start, and why; nothing switched: nothing said)
	if RenderFallback.switched_from == "d3d12":  # (the Developer's wording 2026-12-17)
		switch_line = "\nIt was running on DIRECTX 12, so the game will use VULKAN from the next start\n(SETTINGS > GRAPHICS > RENDERER)."
	elif RenderFallback.switched_from == "vulkan":
		switch_line = NOTICE_AMD_BACK if RenderFallback.amd_back else NOTICE_SWITCHED_BACK
	crash_text += switch_line
	crash_banner =_label(crash_text, 16, Color(1, 0.4, 0.3))
	crash_banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)  # (clear of the FPS counter, the title and the error count)
	crash_banner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	crash_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	crash_banner.offset_left = -70
	crash_banner.offset_right = -70
	crash_banner.offset_top = 12
	crash_banner.add_theme_color_override("font_shadow_color", Color.BLACK)
	crash_banner.visible = Crash.crash_report != ""
	add_child(crash_banner)
	var restart_h := 0  # (RESTART NOW's row under the line, when there is one)
	if crash_banner.visible and RenderFallback.switched_from != "":  # (set only once the switch is written: none, no button)
		restart_btn = BugNote._button("RESTART NOW", _restart_now)
		var row := HBoxContainer.new()  # (under the banner's text, right-aligned; it hides with the banner)
		row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		row.offset_top = 4
		row.add_child(restart_btn)
		crash_banner.add_child(row)
		restart_h = RESTART_ROW_H
	BugSend.hold_unoffered()  # (an earlier start's crash reports it never offered, with no new one to go with: the Banner's)
	# (DIR:nothanks forces the offer: test runs have no DSN, so none otherwise)
	var offer := BugSend.crash_to_offer() or (_menu_test.ends_with(":nothanks") and crash_banner.visible)
	if offer:
		_offer = BugSend.CrashOffer.new()
		if restart_btn != null:  # (below RESTART NOW; answered, only the offer goes: _offer_gone)
			_offer.offset_top += restart_h
			_offer.keep_banner = true
			_offer.dropped.connect(_offer_gone)
		crash_banner.add_child(_offer)
	var first := _first_main_button() if restart_btn != null else null
	if first != null:  # (keys and pad: up from the main menu's first button, and back down; the report offer's buttons, if any, sit between)
		first.focus_neighbor_top = first.get_path_to(restart_btn)
		if not offer:
			restart_btn.focus_neighbor_bottom = restart_btn.get_path_to(first)
	# Below the banner (its text, RESTART NOW, the report offer): the unsent reports' banner, then the notices.
	var below := ((64 + OFFER_H) if offer else (64 if crash_banner.visible else 12)) + (44 if crash_banner.visible and switch_line != "" else 0) + restart_h
	if BugSend.available() and not BugSend.left_over().is_empty():  # (reports that never got sent, from an earlier launch)
		var sb := BugSend.Banner.new()
		sb.offset_top = below
		add_child(sb)
		_unsent = sb
	_add_notices(below, BugSend.available() and not BugSend.left_over().is_empty())
	logs = LogsPanel.new()
	add_child(logs)
	if not Net.rejoin.is_empty():  # (under the pages that open over the menu)
		rejoin = Rejoin.new()
		rejoin.start(self, Net.rejoin)
		Net.rejoin = {}
		add_child(rejoin)
	browser = ServerBrowser.new()
	add_child(browser)
	browser.join_requested.connect(func(host: String, port: int, pw: String, label: String, local_port: int, via: Relay):
		drop_rejoin()
		_join(host, _net_name(), pw, port, label, local_port, via))
	add_child(mods_diff)
	mods_diff.mods_requested.connect(func():
		browser.close()
		mods_page.fill()
		_show_page("mods"))
	mods_diff.restart_requested.connect(mods_page._restart)
	mods_diff.closed.connect(func():
		if browser.visible:
			browser.refocus()
		else:
			_focus_page())
	host_settings = HostSettingsPanel.new()
	add_child(host_settings)
	gfx_page = GfxOptions.new()
	gfx_page.with_autoconfig = true  # (its AUTO-CONFIGURE button: the main menu's only, never the Esc menu's)
	gfx_page.autoconfig_requested.connect(func():
		gfx_page.close()
		ac_panel.open_intro())
	add_child(gfx_page)
	settings_page = SettingsPage.new()
	add_child(settings_page)
	ai_key = AiKeyPanel.new()  # (over the AI CHAT page)
	add_child(ai_key)
	custom_page.background = preload("res://scripts/custom_background.gd").new()  # (MODS > CUSTOM PILOTS: who a character is, for the AI chat)
	custom_page.background.closed.connect(custom_page.fill)
	add_child(custom_page.background)
	settings_page.open_requested.connect(func(id: String): MyMusic.open_folder() if id == "my_music_folder" else (ChatLog.open_folder() if id == "chat_logs_folder" else (pad_page.open() if id == "pad_buttons" else ai_key.open())))
	pad_page = PadPage.new()
	add_child(pad_page)
	pad_page.closed.connect(func(): settings_page.refocus())
	keys_page = KeyBindsPage.new()
	add_child(keys_page)
	credits_page = CreditsPage.new()
	add_child(credits_page)
	pilots_page = PilotsPage.new()
	pilots_page.changed.connect(_pilot_text)
	pilots_page.new_pilot.connect(_sorties)
	add_child(pilots_page)
	welcome = WelcomePage.new()
	welcome.playtesting.connect(func(): _show_page("playtest"))
	welcome.setup_asked.connect(func(): quick_setup.open())
	add_child(welcome)
	igpu_page = IgpuPage.new()
	add_child(igpu_page)
	quick_setup = QuickSetup.new()
	quick_setup.back_out.connect(func(): welcome.open())
	quick_setup.playtesting.connect(func(): _show_page("playtest"))
	quick_setup.autoconfig_requested.connect(func(): ac_panel.open_intro())
	add_child(quick_setup)
	ac_panel = AutoConfigPanel.new()
	ac_panel.start_requested.connect(_autoconfig_go)
	add_child(ac_panel)
	for p in [logs, browser, host_settings, gfx_page, settings_page, ai_key, keys_page, credits_page, pilots_page, igpu_page, welcome, quick_setup, ac_panel]:
		p.visibility_changed.connect(func():
			if not p.visible:
				_focus_page())

	_fader = ColorRect.new()  # fade in from black on boot (and out when leaving)
	_fader.color = Color.BLACK
	_fader.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fader)
	create_tween().tween_property(_fader, "color:a", 0.0, 1.4).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)

	# Menu music: the title theme, softly, only in a normal launch (tests stay quiet).
	if OS.get_cmdline_user_args().is_empty() and ResourceLoader.exists(MENU_MUSIC):
		var track := load(MENU_MUSIC) as AudioStreamMP3
		if track:
			track.loop = true
			_music = AudioStreamPlayer.new()
			_music.bus = Game.music_bus()  # (SETTINGS > AUDIO: MUSIC, MUSIC VOLUME; it played straight into Master and ignored both)
			_music.stream = track
			_music.volume_db = -40.0
			add_child(_music)
			_music.play()
			create_tween().tween_property(_music, "volume_db", MUSIC_DB, 3.0)

	resized.connect(_layout)
	_layout()
	_show_page("main")
	if Net.menu_note != "":  # (sent here because the host was lost: say so, where joining again is)
		_show_page("multi")
		_status(Net.menu_note, true)
		Net.menu_note = ""
	if DebugScenes.menu_page:  # back from a debug scene: where you left
		DebugScenes.menu_page = false
		_back_from_scene = true
		var cat_page := "debug:" + DebugScenes.menu_cat
		if DebugScenes.menu_cat.begins_with("PLAYTESTING"):
			cat_page = "playtest"  # (back from a playtest: the PLAYTESTING page, or its mission's map page)
			if _pages.has("playtest:" + DebugScenes.menu_cat.trim_prefix("PLAYTESTING > ")):
				cat_page = "playtest:" + DebugScenes.menu_cat.trim_prefix("PLAYTESTING > ")
		_show_page(cat_page if _pages.has(cat_page) and (_dev_menu() or cat_page.begins_with("playtest")) else ("debug" if _dev_menu() else "main"))
	_show_lobby(Net.online())
	if AutoConfig.state == AutoConfig.DONE:  # back from AUTO-CONFIGURE's passes: its results
		ac_panel.open_results()
	var greet := WelcomePage.due()
	if IgpuPage.due() and not ac_panel.visible:
		if greet:
			igpu_page.closed.connect(func(): welcome.open(), CONNECT_ONE_SHOT)
		igpu_page.open()
	elif greet:
		welcome.open()


## The title art; read straight from the PNG if the editor hasn't imported it yet.
func _title_texture() -> Texture2D:
	if ResourceLoader.exists(TITLE_ART):
		return load(TITLE_ART)
	var img := Image.load_from_file(ProjectSettings.globalize_path(TITLE_ART))
	return ImageTexture.create_from_image(img) if img else null


func _make_embers() -> CPUParticles2D:
	var e := CPUParticles2D.new()
	e.amount = 90
	e.lifetime = 10.0
	e.preprocess = 10.0
	e.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	e.direction = Vector2(0.15, -1)
	e.spread = 22.0
	e.gravity = Vector2(6, -4)
	e.initial_velocity_min = 18.0
	e.initial_velocity_max = 60.0
	e.angular_velocity_min = -90.0
	e.angular_velocity_max = 90.0
	e.scale_amount_min = 2.0
	e.scale_amount_max = 4.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.75, 0.35, 0.0))
	ramp.set_color(1, Color(0.9, 0.2, 0.05, 0.0))
	ramp.add_point(0.12, Color(1.0, 0.7, 0.3, 0.95))
	ramp.add_point(0.7, Color(1.0, 0.35, 0.08, 0.6))
	e.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	e.material = mat
	return e


## Everything sized off the window: the menu column (right of centre, below the painted title,
## clear of the TSF on the left), the shade behind it, the embers, the tagline.
func _layout() -> void:
	var w := size.x
	var h := size.y
	var k := clampf(h / 720.0, 0.75, 3.0)
	UiFrame.sharp(_col, k)
	var wide := _is_wide()
	var cw := clampf(w / k - 96.0, COL_W, WIDE_W) if wide else COL_W
	_col.custom_minimum_size.x = cw
	_col.reset_size()
	# (0.265 of the way down, was 0.31: the MAIN MENU's twelve buttons fit above the tagline, no scroll bar; 2026-12-21)
	_col.position = Vector2((w - cw * k) * 0.5, h * 0.215) if wide else Vector2(minf(w * 0.665, w - (COL_W + 36.0) * k), h * 0.265)
	_shade.position = Vector2(w * 0.5, 0)
	_shade.size = Vector2(w * 0.5, h)
	_embers.position = Vector2(w * 0.5, h + 12)
	_embers.emission_rect_extents = Vector2(w * 0.55, 10)
	if rejoin:
		rejoin.place(size, k)
	UiFrame.sharp(_tagline, k)
	_tagline.reset_size()
	_tagline.position = Vector2((w - _tagline.size.x * k) * 0.5, h * 0.935 - _tagline.size.y * k * 0.5)
	_fit_page()  # (after the tagline: the page stops above it)
	_art.pivot_offset = size * 0.5
	if _art.texture != null and h > 0.0:
		(_art.material as ShaderMaterial).set_shader_parameter("wide", (w / h) / (float(_art.texture.get_width()) / float(_art.texture.get_height())))


## The shown page's scroll box: as tall as its content, but never down into the tagline (and the footer lines under it;
## the lead 2026-12-21: at 720p a long page's last rows ran under "An Unofficial Muv-Luv Fan Game"). The column is
## scaled by k, so the room is measured in the column's own units.
func _fit_page() -> void:
	if _page == "" or not _pages.has(_page) or _col == null:
		return
	var sc := _pages[_page].get_meta("scroll") as ScrollContainer
	var k := _col.scale.y
	var above := 0.0
	for c in _col.get_children():
		if c == sc:
			break
		if c is Control and c.visible:
			above += c.get_combined_minimum_size().y + 6.0
	var bottom := size.y - 16.0
	if _tagline != null and _tagline.position.y > 0.0:  # (placed: _layout)
		bottom = minf(bottom, _tagline.position.y - 8.0 * k)
	_back.visible = _is_wide()
	if _back.visible:  # (its whole height, whatever is on it: the page's own list scrolls)
		_back.position = _col.position - Vector2(22.0, 14.0) * k
		_back.size = Vector2(_col.custom_minimum_size.x * k + 44.0 * k, bottom - _back.position.y)
		bottom -= 14.0 * k
	var room := maxf(120.0, bottom / k - _col.position.y / k - above)
	sc.custom_minimum_size = Vector2(0, room if _back.visible else minf(_pages[_page].get_combined_minimum_size().y, room))
	_col.reset_size()


## Does the shown page spread over the title screen (its "wide" meta: wide_columns)?
func _is_wide() -> bool:
	return _pages.has(_page) and _pages[_page].has_meta("wide")


## Slow Ken Burns drift on the art: a gentle breathe in and out with a small wander, never
## uncovering an edge (the offset stays inside the zoom's margin).
func _drift(d: float) -> void:
	if _art == null:
		return
	_clock += d
	var z := 1.045 + 0.035 * sin(_clock * 0.045)
	_art.scale = Vector2(z, z)
	var m := (z - 1.0) * 0.45
	_art.position = Vector2(sin(_clock * 0.031) * size.x * m, cos(_clock * 0.023) * size.y * m * 0.6)


func _page_box(id: String, title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.set_meta("title", title)
	# Each page scrolls once it outgrows the screen (SETTINGS had grown past the bottom edge,
	# hiding DEBUG SCENES): _layout() caps its height to the room left below the column's top.
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.visible = false
	sc.add_child(v)
	_col.add_child(sc)
	v.set_meta("scroll", sc)
	v.minimum_size_changed.connect(func(): if _page == id: _fit_page.call_deferred())  # (pages that fill in later: the lobby)
	_pages[id] = v
	return v


## A long page spread over the title screen (the Developer 2026-12-26: "very cramped", "use more of the title screen", then "only
## change menus that NEEDED to be wider": MODS, CUSTOM PILOTS, DEBUG SCENES): its list on the left, scrolling in its own box, and its words and buttons beside it, always in sight.
## Gives [the list, the side], both VBoxes.
const WIDE_SIDE := 300.0
func wide_columns(pg: VBoxContainer) -> Array[VBoxContainer]:
	pg.set_meta("wide", true)
	pg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var both := HBoxContainer.new()
	both.size_flags_vertical = Control.SIZE_EXPAND_FILL
	both.add_theme_constant_override("separation", 28)
	pg.add_child(both)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	both.add_child(sc)
	var pad := MarginContainer.new()  # (clear of the scroll bar)
	pad.add_theme_constant_override("margin_right", 14)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(pad)
	var list := VBoxContainer.new()
	pad.add_child(list)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = WIDE_SIDE
	side.add_theme_constant_override("separation", 6)
	both.add_child(side)
	return [list, side]


## Words on a wide page's side.
func side_text(t: String, col: Color) -> Label:
	var l := _label(t, 14, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDE_SIDE
	return l


## THE DEVELOPER MENU's button (the pose lab, the clothing studio, the debug scenes...): always when run from the
## project (Play.bat); in an exported build only with this on (the Developer 2026-12-12: "leave the developer menu out
## of the build for now"; "they can go back in in a future build"). When it goes back on, put the tools back in README.txt
## (MODS, "Fix things yourself"), FAQ.txt ("Can I mod it?"), tools/modkit/README.txt (the end of 5) and mods_page.gd's _new_mod note.
const DEV_MENU_IN_BUILDS := true  # (back on from 0.7.5, the Developer 2026-12-15: "make sure developer menu is enabled for next build"; the texts below are back with it)


func _dev_menu() -> bool:
	return DEV_MENU_IN_BUILDS or not OS.has_feature("template")


func _show_page(id: String) -> void:
	_page = id
	for k in _pages:
		(_pages[k].get_meta("scroll") as ScrollContainer).visible = k == id
	_header.text = String(_pages[id].get_meta("title"))
	if id == "campaign":
		_camp_armed = false
		_campaign_text()
	_pilot_text()
	_pilot.visible = id not in ["lobby", "missions"] and not _is_wide() and not id.begins_with("playtest")  # (PLAYTESTING names the pilot on its own PILOT AND WING page)
	_layout()  # (a wide page's column is wider: then _fit_page)
	_focus_page()


func _focus_page() -> void:
	if _page == "" or not is_inside_tree():
		return
	if settings_page != null and settings_page.visible:  # (the AI key's panel closed over it)
		settings_page.refocus()
		return
	if _page == "settings" and _set_from != null:
		_set_from.grab_focus.call_deferred()
		return
	if _pages[_page].has_meta("first"):  # (CUSTOM PILOTS: its list is made again while the characters are read)
		(_pages[_page].get_meta("first") as Control).grab_focus.call_deferred()
		return
	for c in _pages[_page].find_children("*", "Control", true, false):
		if c is Button and c.visible and not c.disabled:
			c.grab_focus.call_deferred()
			return


func _unhandled_input(e: InputEvent) -> void:
	if not e.is_action_pressed("ui_cancel") or _col == null:
		return
	if igpu_page.visible:
		igpu_page.close()
	elif welcome.visible:
		welcome.close()
	elif quick_setup.visible:
		quick_setup.back()
	elif ac_panel.visible:
		ac_panel.close()
	elif gfx_page.visible:
		gfx_page.close()
	elif browser.visible:
		browser.close()
	elif host_settings.visible:
		host_settings.close()
	elif ai_key.visible:
		ai_key.close()
	elif custom_page.background.visible:
		custom_page.background.close()
	elif settings_page.visible:
		settings_page.close()
	elif keys_page.visible:
		keys_page.close()
	elif credits_page.visible:
		credits_page.close()
	elif pilots_page.visible:
		pilots_page.close()
	elif logs.visible:
		logs.visible = false
	elif _page in ["campaign", "missions", "multi", "settings", "about", "playtest", "dev", "mods"]:
		_show_page("main")
	elif _page == "custom":
		_show_page("mods")
	elif _page == "reset":
		_show_page("settings")
	elif _page == "debug":
		_show_page("dev")
	elif _page.begins_with("debug:"):
		_show_page("debug")
	elif _page.begins_with("playtest:"):
		_show_page("playtest")
	else:
		return
	get_viewport().set_input_as_handled()


## SETTINGS > RESET TO DEFAULTS: it asks (CANCEL has the keyboard), then says it's done (SettingsRows.reset_all).
func _reset_page(done := false, restart := false) -> void:
	var v := _pages["reset"] as VBoxContainer
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	var l := _label("Put every setting back to how it was when you first started the game? That's graphics, audio, gameplay, the HUD, your keys and the controller.\n\nYour pilots, mods, hosting details, saved servers and AI chat setup stay as they are.", 17, Color(0.85, 0.95, 0.97))
	if done:
		l.text = "Every setting is back to its default." + ("\n\nRestart the game to finish: the renderer only changes when it starts." if restart else "")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	v.add_child(_spacer(10))
	var back := func(): _show_page("settings")
	if done:
		v.add_child(_button("BACK", back))
		return
	v.add_child(_button("CANCEL", back))
	v.add_child(_button("RESET EVERYTHING", func():
		var again := SettingsRows.reset_all()
		_reset_page(true, again)
		_show_page("reset")))


## A SETTINGS category: its button, which the keyboard comes back to.
func _set_button(to: VBoxContainer, text: String, cb: Callable, tip: String) -> Button:
	var b := _button(text, cb)
	b.pressed.connect(func(): _set_from = b)
	b.tooltip_text = tip
	to.add_child(b)
	return b


func _spacer(hgt: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, hgt)
	return c


## DEVELOPER MENU > DEBUG SCENES (in SETTINGS till 2026-11-20, in PLAYTESTING till 2026-12-01): a page of categories (each with its scene count), then a page per
## category listing its presets from data/debug_scenes.json (scripts/debug_scenes.gd), each with
## its one-line description; choosing one goes straight into it, off the record. Pages "debug"
## (the categories) and "debug:<CATEGORY>".
func _build_debug_page() -> void:
	var dbg := _page_box("debug", "// DEBUG SCENES")
	var cols := wide_columns(dbg)
	var cats := GridContainer.new()
	cats.columns = 2
	cats.add_theme_constant_override("h_separation", 20)
	cats.add_theme_constant_override("v_separation", 6)
	cols[0].add_child(cats)
	_add_loadout(cols[1])
	var fit := cols[1].get_child(-1) as Label  # (the fit under it: wrapped to the side)
	fit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fit.custom_minimum_size.x = WIDE_SIDE
	var total := 0
	for e in DebugScenes.by_category():
		var cat := String(e[0])
		var presets: Array = e[1]
		total += presets.size()
		var cb := _button("%s  (%d)" % [cat, presets.size()], func(): _show_page("debug:" + cat))
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cats.add_child(cb)
		_build_debug_category(cat, presets)
	cols[1].add_child(side_text("%d scenes. Esc / BACK steps out." % total, Color(DIM, 0.85)))
	cols[1].add_child(_button("BACK", func(): _show_page("dev")))


func _build_debug_category(cat: String, presets: Array, back := "debug") -> void:
	var pg := _page_box("debug:" + cat, "// DEBUG: %s (%d)" % [cat, presets.size()])
	# (a list with a name too long for the column ran off the screen's edge: that one is wide)
	var wide := presets.any(func(p): return (back != "debug" or String(p.get("sub", "")) == "") and Game.font.get_string_size(String(p.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > COL_W - 40.0)
	var list: VBoxContainer
	var side := pg
	if wide:
		var cols := wide_columns(pg)
		list = cols[0]
		side = cols[1]
	else:
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(0, 270)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.follow_focus = true
		list = VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(list)
		pg.add_child(sc)
	list.add_theme_constant_override("separation", 0)
	# "sub": a folder inside the category (TSF > A-10), its own page "debug:<CATEGORY> > <SUB>", listed first
	var subs := {}
	var loose := []
	for p in presets:
		var sb := String(p.get("sub", "")) if back == "debug" else ""  # (a folder's own page: flat)
		if sb == "":
			loose.append(p)
		else:
			if not subs.has(sb):
				subs[sb] = []
			(subs[sb] as Array).append(p)
	for sb in subs:
		var sub_id := "%s > %s" % [cat, sb]
		var fb := _button("> %s  (%d)" % [sb, (subs[sb] as Array).size()], func(): _show_page("debug:" + sub_id))
		fb.add_theme_font_size_override("font_size", 16)
		list.add_child(fb)
		_build_debug_category(sub_id, subs[sb], "debug:" + cat)
	for p in loose:
		var id := String(p.get("id", ""))
		var b := _button(String(p.get("name", id)), func(): _debug_scene(id))
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_theme_font_size_override("font_size", 16)
		b.tooltip_text = String(p.get("about", ""))
		list.add_child(b)
		var about := _label(String(p.get("about", "")), 11, Color(DIM, 0.7))
		about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		about.custom_minimum_size = Vector2(COL_W - 30.0, 0)
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = 18
		pad.content_margin_bottom = 5
		about.add_theme_stylebox_override("normal", pad)
		list.add_child(about)
	side.add_child(_button("BACK", func(): _show_page(back)))


## PLAYTESTING (the Developer 2026-11-04: "mission starts for laserjagd, the hive beach mission, and the
## seawall mission, to allow for quick getting in and testing"): the debug scenes in the PLAYTESTING
## category, each the real sortie from its start, freshly rolled every time, off the record.
## In sections (the Developer 2026-12-11: "re-organise the playtesting page, so its neater and categorised properly"):
## MISSIONS, TRAINING (PT_TRAINING's folders), SETUP (the loadout; PILOT AND WING's own page).
const PT_TRAINING := ["DOGFIGHT ARENA", "KURENAI'S TUTORIALS"]  # (the "sub" folders under TRAINING; everything else: MISSIONS)
const PT_MAPS := ["ASHFALL", "SADO ISLAND", "ORBITAL DROP"]  # (the "sub" folders under MAPS: a map to fly, no sortie on it yet (the Developer 2026-12-15: "add ashfall to the playtesting menu"))
const PT_SETUP := "playtest:PILOT AND WING"


func _build_playtest_page() -> void:
	var pg := _page_box("playtest", "// PLAYTESTING")
	var sections := {"MISSIONS": [], "MAPS": [], "TRAINING": []}  # section -> its buttons, in the presets' order
	var folders := {}  # a preset's "sub" (OPERATION: LASERJAGD - HORDE) -> its buttons: one button here, its own page "playtest:<sub>"
	for e in DebugScenes.by_category():
		if String(e[0]) != "PLAYTESTING":
			continue
		for p in e[1]:
			var id := String(p.get("id", ""))
			var mission := String(p.get("story", {}).get("mission", ""))
			var b := _button(String(p.get("name", id)), func():
				SortieGen.forget(mission)  # (a fresh roll, not the last launch's)
				_debug_scene(id))
			b.tooltip_text = String(p.get("about", ""))
			var sb := String(p.get("sub", ""))
			if sb == "":
				(sections["MISSIONS"] as Array).append(b)
				continue
			if not folders.has(sb):
				folders[sb] = []
				(sections["TRAINING" if sb in PT_TRAINING else ("MAPS" if sb in PT_MAPS else "MISSIONS")] as Array).append(_button(sb + "  >", func(): _show_page("playtest:" + sb)))
			(folders[sb] as Array).append(b)
	for s in sections:
		if not (sections[s] as Array).is_empty():
			_section(pg, s)
			for b in sections[s]:
				pg.add_child(b)
	_section(pg, "SETUP")
	_add_loadout(pg)
	pg.add_child(_button("PILOT AND WING  >", func(): _show_page(PT_SETUP)))
	pg.add_child(_button("BACK", func(): _show_page("main")))
	_small_rows(pg)
	for sb in folders:
		var sp := _page_box("playtest:" + sb, "// " + sb)
		var plain: bool = sb in PT_TRAINING or sb in PT_MAPS
		if not plain:  # (a mission's: its maps, the Developer 2026-11-27: "laserjagd horde --submenu where we pick the map")
			_section(sp, "PICK THE MAP")
		for b in folders[sb]:
			sp.add_child(b)
		if not plain:
			sp.add_child(_label("The real sortie from the start, freshly rolled. Off the record: nothing is saved.", 11, Color(DIM, 0.7)))
		sp.add_child(_button("BACK", func(): _show_page("playtest")))
		_small_rows(sp)
	var su := _page_box(PT_SETUP, "// PILOT AND WING")
	_section(su, "YOUR PILOT")
	_add_playtest_pilot(su)
	_section(su, "WINGMATES")
	_add_wing_pilots(su)
	_section(su, "SKILL")
	_add_wing_skill(su, "taka", "YOUR WING (TAKA)")
	_add_wing_skill(su, "shiden", "SHIDEN")
	su.add_child(_button("BACK", func(): _show_page("playtest")))
	_small_rows(su)


## A section's heading on a page: its name in amber, a thin rule out to the edge.
func _section(pg: VBoxContainer, title: String) -> void:
	if pg.get_child_count() > 0:
		pg.add_child(_spacer(4))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_label(title, 12, AMBER))
	var rule := ColorRect.new()
	rule.color = Color(CYAN, 0.25)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(rule)
	pg.add_child(row)


## A page's buttons at the debug pages' smaller size, closer together (a long page without a scroll bar).
func _small_rows(pg: VBoxContainer) -> void:
	pg.add_theme_constant_override("separation", 2)
	for b in pg.find_children("*", "Button", true, false):
		(b as Button).add_theme_font_size_override("font_size", 16)


## WING SKILL: the AI pilots' class per flight on these starts (PilotGen.pt_skill / PT_SKILLS).
func _add_wing_skill(pg: VBoxContainer, flight: String, label: String) -> void:
	var ob := OptionButton.new()
	ob.add_theme_font_override("font", Game.font)
	ob.add_theme_font_size_override("font_size", 16)
	for o in PilotGen.PT_SKILLS:
		ob.add_item("%s: %s" % [label, String(o[0])])
	ob.selected = maxi(0, PilotGen.PT_SKILLS.map(func(o): return o[1]).find(String(PilotGen.pt_skill.get(flight, ""))))
	ob.tooltip_text = "The skill of the AI pilots in %s on these starts: as the sortie rolls them, a class each at random, or all one class." % label
	ob.item_selected.connect(func(i: int) -> void: PilotGen.pt_skill[flight] = String(PilotGen.PT_SKILLS[i][1]))
	pg.add_child(ob)


## WING PILOTS (the Developer 2026-11-30: "in playtesting, can you allow me to generate new pilots, or make it random pilots
## each playtest"): new random wingmates every start (the default), the same set until GENERATE NEW PILOTS, or the roster
## (PilotGen.pt_wing). The line under it names the next start's flight. Off the record: never added to the roster.
func _add_wing_pilots(pg: VBoxContainer) -> void:
	var ob := OptionButton.new()
	ob.add_theme_font_override("font", Game.font)
	ob.add_theme_font_size_override("font_size", 16)
	for o in PilotGen.PT_WING_MODES:
		ob.add_item("WING PILOTS: " + String(o[0]))
	ob.selected = maxi(0, PilotGen.PT_WING_MODES.map(func(o): return o[1]).find(PilotGen.pt_wing))
	ob.tooltip_text = "Your AI wingmates on these starts: new random pilots every start, the same set until you generate new ones, or your base's roster."
	var info := _label("", 12, Color(DIM, 0.85))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(COL_W - 30.0, 0)
	var gen := _button("GENERATE NEW PILOTS", func(): pass)
	gen.tooltip_text = "Roll a new set of wingmates (callsign, face, voice) for your next start."
	var refresh := func() -> void:
		info.text = PilotGen.playtest_preview()
		info.visible = info.text != ""
		gen.visible = not PilotGen.pt_wing in ["roster", "solo"]
	ob.item_selected.connect(func(i: int) -> void:
		PilotGen.pt_wing = String(PilotGen.PT_WING_MODES[i][1])
		refresh.call())
	gen.pressed.connect(func() -> void:
		PilotGen.pt_reroll()
		refresh.call())
	pg.add_child(ob)
	pg.add_child(gen)
	pg.add_child(info)
	refresh.call()
	pg.visibility_changed.connect(func() -> void:
		if pg.is_visible_in_tree():
			refresh.call())  # (back from a start: "new" rolled the next set)


## YOUR PILOT (the Developer 2026-11-20: "have play testing let me create a singleplayer character"): pick a voice
## (its gender is the pilot's) and CREATE PILOT rolls a matching face, name and list callsign (PilotGen.generate in that
## voice) and enlists them as your single-player pilot; with a pilot, the voice list just changes their voice.
const PT_VOICES := [["Young protagonist (m)", "tsf_m1"], ["Older veteran (m)", "tsf_m2"], ["Moody lone wolf (m)", "tsf_m4"],
	["Action hero (m)", "tsf_m6"], ["Tomboy ace (f)", "tsf_f1"], ["Ice-queen elite (f)", "tsf_f2"], ["Tsundere rookie (f)", "tsf_f8"]]


func _add_playtest_pilot(pg: VBoxContainer) -> void:
	var info := _label("", 13, Color(DIM, 0.85))
	var ob := OptionButton.new()
	ob.add_theme_font_override("font", Game.font)
	ob.add_theme_font_size_override("font_size", 16)
	var fill := func() -> void:  # (a pilot: the voices for their body and their own; none yet: all, the voice picks the body)
		var has := Pilots.has_pilot() and not Pilots.is_stand_in()
		var look: Dictionary = Pilots.me.get("look", {}) if has else {}
		PilotEnlist.fill_voices(ob, PT_VOICES, PilotEnlist.voice_body(look) if has else "", String(look.get("voice", "")), "VOICE: ")
	fill.call()
	var make := _button("CREATE PILOT", func(): pass)
	var refresh := func() -> void:
		var has := Pilots.has_pilot() and not Pilots.is_stand_in()
		make.visible = not has
		info.text = ("PILOT: %s \"%s\"" % [String(Pilots.me.get("name", "")), String(Pilots.me.get("callsign", ""))]) if has \
			else "No pilot yet: pick a voice, then CREATE PILOT."
	ob.item_selected.connect(func(i: int) -> void:
		if Pilots.has_pilot() and not Pilots.is_stand_in():
			Pilots.me["look"]["voice"] = String(ob.get_item_metadata(i))
			Pilots.save_pilot())
	make.pressed.connect(func() -> void:
		var voice := String(ob.get_item_metadata(ob.selected))
		var m := PilotGen.generate(randi() & 0x7ffffff, 0, {}, voice)
		var look: Dictionary = (m.get("look", {}) as Dictionary).duplicate()
		look["voice"] = voice
		look["body"] = "male" if voice.begins_with("tsf_m") else "female"
		look["head"] = "human"
		Pilots.create(String(m.get("given", "PILOT")) + " " + String(m.get("surname", "")).capitalize(), String(m.get("callsign", "ROOKIE")), look)
		refresh.call()
		fill.call()
		_loadout_text())
	pg.add_child(info)
	pg.add_child(ob)
	pg.add_child(make)
	refresh.call()
	pg.visibility_changed.connect(func() -> void:
		if pg.is_visible_in_tree():  # (someone else flies now: PILOTS)
			fill.call()
			refresh.call())


## LOADOUT (the Developer 2026-11-16: "let me get at it from the playtesting menu just for quick loadout changing"):
## THE TSF HANGAR (scripts/loadout_editor.gd) over the menu, saved to the pilot as it changes; the play-test and debug
## scenes fly it (main_core.my_livery), unless a scene names its own pylons / hands / shield. Its line under it: the fit.
var loadout: LoadoutEditor
var _loadout_rows := []  # [button, summary label] per page


func _add_loadout(pg: VBoxContainer) -> void:
	var b := _button("LOADOUT", func(): _open_loadout())
	b.name = "Loadout"
	b.tooltip_text = "Your TSF's hands, pylons and paint, in the hangar editor. Saved to your pilot as you change it;
the play-test and debug scenes fly it (unless a scene sets its own)."
	pg.add_child(b)
	var l := _label("", 11, Color(DIM, 0.7))
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.custom_minimum_size = Vector2(COL_W - 30.0, 0)
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 18
	pad.content_margin_bottom = 5
	l.add_theme_stylebox_override("normal", pad)
	pg.add_child(l)
	_loadout_rows.append([b, l])
	_loadout_text()


func _loadout_text() -> void:
	var ok := Pilots.has_pilot() and not Pilots.is_stand_in()
	var lv := Pilots.livery()
	for r in _loadout_rows:
		(r[0] as Button).disabled = not ok
		(r[1] as Label).text = LoadoutEditor.summary(lv).replace("      ", "   ") if ok else "Needs your own pilot: make one on PILOT AND WING, or at the base (SORTIES). Scenes fly the standard fit."


func _open_loadout() -> void:
	if loadout != null and is_instance_valid(loadout):
		return
	if not Pilots.has_pilot() or Pilots.is_stand_in():
		return
	loadout = LoadoutEditor.new(Pilots.livery(), Net.my_slot)
	loadout.subtitle = "PLAY-TEST LOADOUT   %s   saved as you go, flown in the play-test scenes" % String(Pilots.me.get("name", "")).to_upper()
	loadout.changed.connect(func(l: Dictionary): Pilots.set_livery(l))
	loadout.closed.connect(_close_loadout)
	add_child(loadout)


func _close_loadout() -> void:
	if loadout != null:
		loadout.queue_free()
		loadout = null
	_loadout_text()
	_focus_page()


## MODS > TSF BUILDER (the Developer 2026-12-15): a player's own TSF model, rigged to the shared joints, as a machine to fly.
var tsf_builder: TsfBuilder
func open_tsf_builder() -> void:
	if tsf_builder != null and is_instance_valid(tsf_builder):
		return
	tsf_builder = TsfBuilder.new()
	tsf_builder.closed.connect(func():
		tsf_builder.queue_free()
		tsf_builder = null
		_focus_page())
	add_child(tsf_builder)


## MODS > MAP IMPORT, or the MISSION BUILDER's map list (0.8.1): a height picture made into a map (scripts/map_import_page.gd).
## unsaved: the builder's draft isn't saved, and a restart would lose it.
var map_import: MapImportPage
func open_map_import(unsaved := false) -> void:
	if map_import != null and is_instance_valid(map_import):
		return
	map_import = MapImportPage.new()
	map_import.unsaved = unsaved
	map_import.restart.connect(mods_page._restart)
	map_import.closed.connect(func():
		map_import.queue_free()
		map_import = null
		_focus_page())
	add_child(map_import)


func _debug_scene(id: String) -> void:
	Net.leave()
	DebugScenes.menu_cat = DebugScenes.category_of(id)
	DebugScenes.select(id)
	if DebugScenes.current == id:
		var sc := DebugScenes.scene_of(id)  # (a preset that's its own scene: FIREFLIES' funeral)
		_leave(sc if sc != "" else "res://main.tscn", sc == "")


## Leave the menu for a scene: music and picture fade out first (a normal launch only; tests
## and the network paths go at once).
func _leave(scene: String, capture_mouse := false) -> void:
	if _leaving:
		return
	_leaving = true
	Crash.note_doing("leaving the main menu for " + (LoadingScreen.mission_title(Game.mission_id) if scene == "res://main.tscn" else ("the base" if scene == LobbyLayout.scene() else scene.get_file())))
	if capture_mouse and not Game.automated():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _music == null or _test:
		get_tree().change_scene_to_file.call_deferred(scene)
		return
	var tw := create_tween().set_parallel()
	tw.tween_property(_music, "volume_db", -50.0, 0.6)
	tw.tween_property(_fader, "color:a", 1.0, 0.6)
	tw.chain().tween_callback(func():
		if scene == "res://main.tscn":
			LoadingScreen.go(get_tree(), scene, LoadingScreen.mission_title(Game.mission_id))  # (the loading screen up first)
		else:
			get_tree().change_scene_to_file(scene))


var crash_banner: Label
## RESTART NOW under the crash banner's renderer line (null: none at this start).
var restart_btn: Button
const RESTART_ROW_H := 40  # (its row: the gap above it and BugNote's button, 16 px text)
var _offer: BugSend.CrashOffer  # the crash report offer under the banner (null: none)
const OFFER_H := 80  # (its share of the room under the banner)
var _unsent: Control  # what sits below them: the unsent reports' banner, the notices (null: none)
var _notices: Label
var gfx_page: GfxOptions  # SETTINGS > GRAPHICS
var gfx_btn: Button
var ac_panel: AutoConfigPanel  # AUTO-CONFIGURE GRAPHICS' intro and results


## AUTO-CONFIGURE's START (or the results' RUN AGAIN TO VERIFY, already set up): off to the passes.
func _autoconfig_go() -> void:
	if not AutoConfig.active():
		AutoConfig.begin()
	Net.leave()
	ac_panel.visible = false
	_leave("res://main.tscn", true)


func _gfx_btn_text() -> void:
	if gfx_btn:
		gfx_btn.text = "GRAPHICS  (%s)" % Game.quality_label()


## --menu-test=DIR[:logs|:browser|:hostsettings|:keys]: screenshots of the menu (and a panel), then quit.
func _run_menu_test() -> void:
	var out := _menu_test
	if _menu_test.contains(":debug"):
		_run_menu_debug_test()
		return
	if _menu_test.ends_with(":gfx"):
		_run_menu_gfx_test(_menu_test.get_slice(":gfx", 0))
		return
	if _menu_test.ends_with(":keys"):  # SETTINGS > CONTROLS driven (KeyBindsPage.run_test; use with --settings-file=...)
		_show_page("settings")
		keys_page.run_test(_menu_test.get_slice(":keys", 0))
		return
	if _menu_test.ends_with(":credits"):
		await credits_page.run_test(_menu_test.get_slice(":credits", 0))
		get_tree().quit()
		return
	if _menu_test.ends_with(":restart"):
		_run_restart_test(_menu_test.get_slice(":restart", 0))
		return
	if _menu_test.ends_with(":nothanks"):
		_run_restart_test(_menu_test.get_slice(":nothanks", 0), true)
		return
	if _menu_test.ends_with(":pad"):
		await pad_page.run_test(self, _menu_test.get_slice(":pad", 0))
		get_tree().quit()
		return
	if _menu_test.ends_with(":setup"):
		await quick_setup.run_test(self, _menu_test.get_slice(":setup", 0))
		get_tree().quit()
		return
	if _menu_test.ends_with(":igpu"):
		await igpu_page.run_test(self, _menu_test.get_slice(":igpu", 0))
		get_tree().quit()
		return
	if _menu_test.ends_with(":welcome"):
		await welcome.run_test(self, _menu_test.get_slice(":welcome", 0))
		get_tree().quit()
		return
	if _menu_test.contains(":aiservice="):  # tools/ai_service_test.sh (use with --settings-file=...)
		await AiServiceTest.run(self, _menu_test.get_slice(":aiservice=", 0), int(_menu_test.get_slice(":aiservice=", 1)))
		get_tree().quit()
		return
	if _menu_test.ends_with(":loadoutlong"):
		_run_menu_loadout_long_test(_menu_test.get_slice(":loadoutlong", 0))
		return
	if _menu_test.ends_with(":picker"):
		_run_menu_picker_test(_menu_test.get_slice(":picker", 0))
		return
	if _menu_test.ends_with(":tsfswitch"):
		_run_menu_tsfswitch_test()
		return
	if _menu_test.ends_with(":loadout"):
		_run_menu_loadout_test(_menu_test.get_slice(":loadout", 0))
		return
	if _menu_test.contains(":autoconfig"):
		_run_menu_autoconfig_test(_menu_test.get_slice(":autoconfig", 0), _menu_test.get_slice(":autoconfig", 1).trim_prefix("="))
		return
	if _menu_test.contains(":pages="):  # --menu-test=DIR:pages=<id,id,...|all>: each page in turn, DIR/page_<id>.png, and how tall it is
		out = _menu_test.get_slice(":pages=", 0)
		DirAccess.make_dir_recursive_absolute(out)
		var want := _menu_test.get_slice(":pages=", 1)
		for pid: String in (_pages.keys() if want == "all" else Array(want.split(","))):
			if pid.begins_with("settings:"):  # (settings:<a page of SettingsRows>)
				settings_page.open_page(pid.get_slice(":", 1))
				await get_tree().create_timer(2.0).timeout
				_save_shot(out.path_join("page_%s.png" % pid.validate_filename()))
				settings_page.close()
				continue
			if not _pages.has(pid):
				print("TEST menu: page %s MISSING" % pid)
				continue
			if pid == "mods":
				mods_page.fill()
			elif pid == "custom":
				custom_page.fill()
			_show_page(pid)
			await get_tree().create_timer(0.5).timeout
			print("TEST menu: page %s: %d of %d high" % [pid, int(_pages[pid].get_combined_minimum_size().y), int((_pages[pid].get_meta("scroll") as Control).size.y)])
			var at := get_viewport().gui_get_focus_owner()  # (a controller's way across to the side and back)
			var over := at.find_valid_focus_neighbor(SIDE_RIGHT) if at != null else null
			var home := over.find_valid_focus_neighbor(SIDE_LEFT) if over != null else null
			print("TEST menu: page %s: focus %s, right of it %s, left again %s" % [pid, at, over, home])
			_save_shot(out.path_join("page_%s.png" % pid.validate_filename().replace(" ", "_")))
		get_tree().quit()
		return
	if _menu_test.contains(":page="):  # --menu-test=DIR:page=<page id>: that page shown (playtest, playtest:<sub> ...), DIR/menu_page.png
		var pid := _menu_test.get_slice(":page=", 1)
		out = _menu_test.get_slice(":page=", 0)
		DirAccess.make_dir_recursive_absolute(out)
		print("TEST menu: page %s %s" % [pid, "found" if _pages.has(pid) else "MISSING"])
		if _pages.has(pid):
			if pid == "mods":
				mods_page.fill()  # (as its button does)
			_show_page(pid)
		await get_tree().create_timer(2.0).timeout
		_save_shot(out.path_join("menu_page.png"))
		get_tree().quit()
		return
	for v in [":logs", ":browser", ":hostsettings", ":multi", ":settings", ":about", ":solo", ":callsign", ":pilots", ":reset", ":playtest"]:
		out = out.get_slice(v, 0)
	if _menu_test.ends_with(":callsign") or _menu_test.ends_with(":pilots"):  # PILOTS, or a callsign's whole-pool picker on it
		var cs_shot := _menu_test.ends_with(":callsign")
		_show_page("multi")
		pilots_page.open()
		if cs_shot:
			if not Pilots.has_pilot():
				Pilots.create("AOI SAEKI", "REAPER", Chibi.default_look())
			pilots_page.open_callsign(Pilots.slot)
		await get_tree().create_timer(3.0).timeout
		DirAccess.make_dir_recursive_absolute(out)
		_save_shot(out.path_join("menu_callsign.png" if cs_shot else "menu_pilots.png"))
		print("TEST menu: %s shot (%s)" % ["callsign picker" if cs_shot else "PILOTS", callsign_btn.text])
		get_tree().quit()
		return
	if _menu_test.ends_with(":solo"):  # press SORTIES (add Godot's --quit-after N to end the run)
		await get_tree().create_timer(2.0).timeout
		print("TEST menu: SORTIES -> the lounge")
		(_pages["main"].get_child(1) as Button).pressed.emit()
		return
	var with_logs := _menu_test.ends_with(":logs")
	DirAccess.make_dir_recursive_absolute(out)
	if _menu_test.ends_with(":reset"):  # (SettingsPage.run_reset_test; use with --settings-file=...)
		await settings_page.run_reset_test(out, self)
		get_tree().quit()
		return
	if _menu_test.ends_with(":multi") or _menu_test.ends_with(":settings") or _menu_test.ends_with(":about") or _menu_test.ends_with(":playtest"):
		var pg := _menu_test.get_slice(":", _menu_test.get_slice_count(":") - 1)
		_show_page(pg)
		if pg == "settings":  # every category's page, every setting through a full cycle (SettingsPage.run_test)
			await settings_page.run_test(out)
		await get_tree().create_timer(4.0).timeout
		var f := out.path_join("menu_%s.png" % pg)
		_save_shot(f)
		print("TEST menu: %s page, focus %s -> %s" % [pg, get_viewport().gui_get_focus_owner(), f])
		get_tree().quit()
		return
	if _menu_test.ends_with(":browser") or _menu_test.ends_with(":hostsettings"):
		var br := _menu_test.ends_with(":browser")
		if br:
			browser.open()
		else:
			host_settings.open()
		await get_tree().create_timer(4.0).timeout
		var f := out.path_join("menu_browser.png" if br else "menu_hostsettings.png")
		_save_shot(f)
		print("TEST menu: %s -> %s" % ["server list (%d entries)" % browser.entries.size() if br else "host settings", f])
		get_tree().quit()
		return
	await get_tree().create_timer(4.0).timeout
	_save_shot(out.path_join("menu.png"))
	print("TEST menu: banner %s, status '%s' -> %s" % [crash_banner.visible, status.text, out.path_join("menu.png")])
	if with_logs:
		logs.open()
		await get_tree().create_timer(1.0).timeout
		_save_shot(out.path_join("menu_logs.png"))
		print("TEST menu: LOGS lists %d report(s) -> %s" % [logs._reports.size(), out.path_join("menu_logs.png")])
	get_tree().quit()


## --menu-test=DIR:tsfswitch [--tsf-glb=<a custom TSF's .glb>]  THE MACHINE picked again and again in the hangar, a few frames
## apart (xinba 2026-12-19, on 0.7.8: "keeps the previous model while loading the new skeleton"): after each pick, the machine each
## of the preview's merged parts was built for, against the one on show. --tsf-glb: registered for this run as a custom machine on
## the F-4 ("switch_test"), as a mod's tsf.json would be. Quits.
func _run_menu_tsfswitch_test() -> void:
	if not Pilots.has_pilot():
		Pilots.create("TEST", "TEST", Chibi.default_look())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tsf-glb="):
			var p := a.substr(10)
			var why := TsfCustom.register({"id": "switch_test", "name": "SWITCH TEST", "base": "f4", "glb": p, "rig": TsfCustom.load_model(p).get("own", {})})
			print("TEST tsfswitch: %s -> %s, its own parts %s" % [p.get_file(), why if why != "" else "switch_test on the F-4", TsfCustom.parts_of("switch_test").keys()])
	Game.set_tsf_model("f4")
	_open_loadout()
	var ed := loadout
	var by := {}  # a merged part mesh (and its mid LOD copy) -> the machine it was built for
	_tsfswitch_tag(by, ed.mech.style_id())
	var seq: Array = []
	for st: String in ["f15", "t94", "k89", "f4"]:
		seq.append_array(TsfCustom.ids())
		seq.append(st)
	var ok := true
	for st: String in seq:
		ed._pick_machine(st)
		_tsfswitch_tag(by, ed.mech.style_id())
		for f in 3:
			await get_tree().process_frame
		var n := {}
		for mi: MeshInstance3D in ed.mech.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh != null and by.has(mi.mesh.get_instance_id()):
				var who: String = by[mi.mesh.get_instance_id()]
				n[who] = int(n.get(who, 0)) + 1
		var clean: bool = n.keys() == [ed.mech.style_id()]
		ok = ok and clean
		print("TEST tsfswitch: picked %s -> preview %s (skeleton %s, hips %.2f m): its parts built for %s (%s)" % [st, ed.mech.style_id(),
			ed.mech.custom if ed.mech.custom != "" else ed.mech.style, float(ed.mech.rig["hip_height"]), n, "PASS" if clean else "FAIL"])
	print("TEST tsfswitch: %d picks -> %s" % [seq.size(), "PASS" if ok else "FAIL"])
	ed.closed.emit()
	get_tree().quit()


func _tsfswitch_tag(by: Dictionary, who: String) -> void:
	for m: Mesh in MechModel._part_cache.values():
		if not by.has(m.get_instance_id()):
			by[m.get_instance_id()] = who
	for m: Mesh in MechModel._lod_meshes:
		var lod: Mesh = MechModel._lod_meshes[m]
		if not by.has(lod.get_instance_id()):
			by[lod.get_instance_id()] = by.get(m.get_instance_id(), who)


## --menu-test=DIR:loadoutlong  the hangar's hand picks with a dozen modded guns and shields more (a player 2026-12-13: "dropdowns
## can't scroll, list content renders off screen"; since list item 87 THE EQUIPMENT PICKER's window, no longer a list under the
## card): the window on screen, the wheel scrolls its grid to the last tile and no further (the hangar's zoom kept), a pick shuts
## it and fits; shot as DIR/loadout_long_*.png. Quits.
func _run_menu_loadout_long_test(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if not Pilots.has_pilot():
		Pilots.create("TEST", "TEST", Chibi.default_look())
	if DisplayServer.get_name() == "headless":  # (a headless run's window is 64 px: the size of the game's own first)
		get_window().size = Vector2i(1280, 720)
	_open_loadout()
	var ed := loadout
	ed._toggle("hand_l")
	await get_tree().create_timer(2.0).timeout
	print("TEST loadoutlong: the game's own gear: %d tiles, %d columns" % [ed._gear._rows.size(), ed._gear._grid.columns])
	_save_shot(out.path_join("loadout_long_own.png"))
	for k in 12:  # (copies of the game's own under other names: never saved, this run's registry only)
		var cat: String = ["guns", "shields"][k % 2]
		var it: Dictionary = Equipment.item(cat, ["type87v3", "t92"][k % 2]).duplicate(true)
		it["id"] = "test%d" % k
		it["name"] = "MODDED %s %d" % [["GUN", "EDGE"][k % 2], k + 1]
		it["about"] = "A modded item with a long line about it, longer than the list is wide"
		Equipment._items[cat][it["id"]] = it
		Equipment._order[cat].append(it["id"])
	for slot: String in ["hand_l", "hand_r"]:
		ed._toggle(slot) if ed._open != slot else ed.refresh()
		await get_tree().create_timer(1.0).timeout
		var pk = ed._gear
		var sc: ScrollContainer = pk._scroll
		var screen := ed.get_global_rect()
		var last := pk._shown[-1] as Control
		var fits := screen.encloses(pk._panel.get_global_rect())
		print("TEST loadoutlong: %s: %d tiles, %d columns, the window on screen (%s)" % [slot, pk._rows.size(), pk._grid.columns, "PASS" if fits else "FAIL"])
		_save_shot(out.path_join("loadout_long_%s.png" % slot))
		var zoom: float = ed._dist_to
		for n in 60:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_WHEEL_DOWN
			ev.pressed = true
			ev.factor = 1.0
			ev.position = get_viewport().get_screen_transform() * sc.get_global_rect().get_center()
			ev.global_position = ev.position
			Input.parse_input_event(ev)
			await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		print("TEST loadoutlong: %s: the wheel brings the last tile up (%s), the hangar's zoom kept %.1f -> %.1f (%s)" % [slot,
			"PASS" if sc.get_global_rect().grow(1.0).encloses(last.get_global_rect()) else "FAIL", zoom, ed._dist_to, "PASS" if is_equal_approx(zoom, ed._dist_to) else "FAIL"])
		_save_shot(out.path_join("loadout_long_%s_end.png" % slot))
		var tile := pk._grid.get_node_or_null("Opt_shield_test11") as Control
		if tile != null:
			pk._pick(int(tile.get_meta("row")))
		await get_tree().create_timer(0.5).timeout
		print("TEST loadoutlong: %s: a pick shuts the window and fits it: %s (%s)" % [slot, LoadoutEditor.hand_item(ed.liv, 0 if slot == "hand_l" else 1),
			"PASS" if not pk.visible and LoadoutEditor.hand_item(ed.liv, 0 if slot == "hand_l" else 1) == "shield:test11" else "FAIL"])
	get_tree().quit()


## --menu-test=DIR:picker  THE EQUIPMENT PICKER (list item 87) on the left hand, a test pilot (test saves): its build time and a
## scroll's frames, every tab's tiles its own, a search (case, full-width letters and marks; --picker-q=<text>; the language on:
## --lang=<code> --lang-dir=<dir>), a favourite starred (on the test account, then on FAVOURITES), a pick that fits it and shuts
## the window, the same by made-up controller buttons (D-pad, LB / RB, Y, X, B, A), the wheel kept off the hangar's zoom, the
## window at each --picker-sizes=1280x720,1920x1080,... (a windowed run). Add --mods=... for many items. Shots DIR/picker_*.png.
## Prints PICKER TEST: PASS / FAIL [what failed]. Quits.
func _run_menu_picker_test(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if not Pilots.has_pilot():
		Pilots.create("TEST", "TEST", Chibi.default_look())
	var q := "87"
	var sizes: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--picker-q="):
			q = a.substr(11)
		elif a.begins_with("--picker-sizes="):
			sizes = Array(a.substr(15).split(",", false))
	var fails: Array = []
	var wait := func(s: float) -> void: await get_tree().create_timer(s).timeout
	var pad := func(b: int) -> void:  # (a button pressed and let go: the picker reads them before PadInput does)
		PadInput.feed(b, 1.0)
		await get_tree().process_frame
		await get_tree().process_frame
		PadInput.feed(b, 0.0)
		await get_tree().process_frame
	if DisplayServer.get_name() == "headless":  # (a headless run's window is 64 px: the size of the game's own first)
		get_window().size = Vector2i(1280, 720)
	_open_loadout()
	var ed := loadout
	await wait.call(1.5)
	ed._pick_hand(0, "gun:" + WeaponMeshes.DEFAULT_RIFLE)
	await wait.call(1.0)
	var t_grip := Time.get_ticks_usec()  # (the hangar's own list beside it: GRIP)
	ed._toggle("grip")
	await get_tree().process_frame
	await get_tree().process_frame
	t_grip = Time.get_ticks_usec() - t_grip
	ed._toggle("grip")
	await wait.call(1.0)
	var t_open := Time.get_ticks_usec()
	ed._toggle("hand_l")
	await get_tree().process_frame  # (the grid sorted, every tile drawn: the frame after the click)
	await get_tree().process_frame
	t_open = Time.get_ticks_usec() - t_open
	var pk = ed._gear
	await wait.call(1.0)
	print("TEST picker: hand_l: %d tiles, built in %.1f ms, on screen and drawn %.1f ms (2 frames; GRIP's list %.1f), %d columns, tabs %s; the screen %s, the window %s" % [
		pk._rows.size(), pk.built_ms, t_open / 1000.0, t_grip / 1000.0, pk._grid.columns, pk._tab_ids, ed.get_global_rect(), pk._panel.get_global_rect()])
	if not ed.get_global_rect().encloses(pk._panel.get_global_rect()):
		fails.append("the window runs off the screen")
	_save_shot(out.path_join("picker_open.png"))
	for t: String in pk._tab_ids:
		pk._set_tab(t)
		var bad: Array = pk._shown.filter(func(b): return not (t == "all" or String(pk._row_of(b)["e"]["tab"]) == t or (t == "fav" and pk._favs.has(String(pk._row_of(b)["e"]["fav"])))))
		print("TEST picker: tab %s: %d tiles%s" % [t, pk._shown.size(), "" if bad.is_empty() else ", %d not its own: FAIL" % bad.size()])
		if not bad.is_empty() or pk._shown.is_empty():
			fails.append("tab %s" % t)
		if t == "two_handed":
			await wait.call(0.3)
			_save_shot(out.path_join("picker_tab_two_handed.png"))
	pk._set_tab("all")
	var ways: Array = []
	for w: String in ["type 87", "TYPE87", "\uff54\uff59\uff50\uff45\u3000\uff18\uff17", "Type-87"]:
		pk._search.text = w
		pk._refilter()
		ways.append(pk._shown.size())
	print("TEST picker: 'type 87' typed four ways (as typed, capitals run together, full-width, a hyphen): %s tiles of %d" % [ways, pk._rows.size()])
	if ways.min() != ways.max() or int(ways[0]) == 0 or int(ways[0]) >= pk._rows.size():
		fails.append("search ways %s" % [ways])
	pk._search.text = q
	pk._refilter()
	var t0 := Time.get_ticks_usec()
	pk._refilter()
	print("TEST picker: search '%s': %d tiles (%.2f ms): %s" % [q, pk._shown.size(), (Time.get_ticks_usec() - t0) / 1000.0, ", ".join(pk._shown.slice(0, 8).map(func(b): return String(pk._row_of(b)["shown"])))])
	await wait.call(0.4)
	_save_shot(out.path_join("picker_search.png"))
	if Lang.on:
		var tr: Array = pk._rows.filter(func(r): return String(r["shown"]) != String(r["e"]["name"]))
		if tr.is_empty():
			fails.append("language %s: no name translated" % Lang.code)
		else:
			var word: String = Array(String(tr[0]["shown"]).split(" ", false))[-1]
			pk._search.text = word
			pk._refilter()
			var hit: bool = pk._shown.has(tr[0]["tile"])
			print("TEST picker: language %s: '%s' finds %s / %s (%s)" % [Lang.code, word, tr[0]["e"]["name"], tr[0]["shown"], "PASS" if hit else "FAIL"])
			if not hit:
				fails.append("language search")
			await wait.call(0.4)
			_save_shot(out.path_join("picker_search_lang.png"))
	pk._search.text = ""
	pk._refilter()
	var starred: Array = []
	for i in pk._rows.size():
		var e: Dictionary = pk._rows[i]["e"]
		if String(e["fav"]) != "" and not bool(e["current"]) and starred.size() < 3 and i % 4 == 1:
			pk._toggle_fav(i)
			starred.append(String(e["fav"]))
	var saved := FileAccess.get_file_as_string(Pilots.ACCOUNT_FILE)
	var kept: bool = starred.all(func(k): return saved.contains(k)) and LoadoutEditor.EquipmentPicker.favs().size() >= starred.size()
	print("TEST picker: starred %s: on the test account %s (%s)" % [starred, Pilots.ACCOUNT_FILE, "PASS" if kept and Pilots.ACCOUNT_FILE != "user://account.json" else "FAIL"])
	if not kept or Pilots.ACCOUNT_FILE == "user://account.json":
		fails.append("favourites not kept")
	pk._set_tab("fav")
	print("TEST picker: FAVOURITES: %d tiles (%s)" % [pk._shown.size(), "PASS" if pk._tab == "fav" and pk._shown.size() == starred.size() else "FAIL"])
	if pk._tab != "fav" or pk._shown.size() != starred.size():
		fails.append("FAVOURITES tab")
	await wait.call(0.4)
	_save_shot(out.path_join("picker_favourites.png"))
	pk._set_tab("all")
	var want := -1
	for i in pk._rows.size():
		var e: Dictionary = pk._rows[i]["e"]
		if String(e["item"]).begins_with("gun:") and String(e["tab"]) == "one_handed" and not bool(e["current"]) and String(e["item"]) != "gun:" + WeaponMeshes.DEFAULT_RIFLE:
			want = i
			break
	if want >= 0:
		var item := String(pk._rows[want]["e"]["item"])
		pk._pick(want)
		await wait.call(0.5)
		var ok: bool = not pk.visible and LoadoutEditor.hand_item(ed.liv, 0) == item and Pilots.livery() == ed.liv
		print("TEST picker: picked %s: the window shut, the left hand %s, saved to the pilot (%s)" % [item, LoadoutEditor.hand_item(ed.liv, 0), "PASS" if ok else "FAIL"])
		if not ok:
			fails.append("a pick")
	# the controller
	ed._toggle("hand_l")
	await wait.call(0.8)
	var cols: int = pk._grid.columns
	pk._search.grab_focus()
	await pad.call(JOY_BUTTON_DPAD_DOWN)  # (down from the search box: the first tile)
	var at0: int = pk._focused()
	await pad.call(JOY_BUTTON_DPAD_RIGHT)
	await pad.call(JOY_BUTTON_DPAD_DOWN)
	var at1: int = pk._focused()
	print("TEST picker: pad: D-pad down from the search box -> tile %d, right and down -> tile %d of %d columns (%s); hints '%s'" % [at0, at1, cols,
		"PASS" if at0 == 0 and at1 == 1 + cols else "FAIL", pk._hint.text])
	if at0 != 0 or at1 != 1 + cols:
		fails.append("pad moves")
	await wait.call(0.3)
	_save_shot(out.path_join("picker_pad.png"))
	var tab0: String = pk._tab
	await pad.call(JOY_BUTTON_RIGHT_SHOULDER)
	var tab1: String = pk._tab
	await pad.call(JOY_BUTTON_LEFT_SHOULDER)
	print("TEST picker: pad: RB %s -> %s, LB -> %s (%s)" % [tab0, tab1, pk._tab, "PASS" if tab1 != tab0 and pk._tab == tab0 else "FAIL"])
	if tab1 == tab0 or pk._tab != tab0:
		fails.append("pad tabs")
	await pad.call(JOY_BUTTON_DPAD_RIGHT)
	var fi: int = pk._focused()
	var fk := String(pk._row_of(pk._shown[fi])["e"]["fav"]) if fi >= 0 else ""
	var was: bool = LoadoutEditor.EquipmentPicker.favs().has(fk)
	await pad.call(JOY_BUTTON_Y)
	var now: bool = LoadoutEditor.EquipmentPicker.favs().has(fk)
	await pad.call(JOY_BUTTON_Y)
	print("TEST picker: pad: Y on %s: favourite %s -> %s -> %s (%s)" % [fk, was, now, LoadoutEditor.EquipmentPicker.favs().has(fk), "PASS" if fk != "" and now != was and LoadoutEditor.EquipmentPicker.favs().has(fk) == was else "FAIL"])
	if fk == "" or now == was:
		fails.append("pad favourite")
	await pad.call(JOY_BUTTON_B)
	print("TEST picker: pad: B shuts it (%s)" % ["PASS" if not pk.visible and ed._open == "" else "FAIL"])
	if pk.visible:
		fails.append("pad B")
	ed._toggle("hand_l")
	await wait.call(0.8)
	var target := -1
	for i in pk._shown.size():
		var e: Dictionary = pk._row_of(pk._shown[i])["e"]
		if String(e["item"]).begins_with("shield:") and not bool(e["current"]):
			target = i
			break
	await pad.call(JOY_BUTTON_X)  # (the search box from the fitted tile, then down: the first tile)
	var to_search: bool = pk._search.has_focus()
	await pad.call(JOY_BUTTON_DPAD_DOWN)
	for n in target / cols:
		await pad.call(JOY_BUTTON_DPAD_DOWN)
	for n in target % cols:
		await pad.call(JOY_BUTTON_DPAD_RIGHT)
	var item2 := String(pk._row_of(pk._shown[target])["e"]["item"]) if target >= 0 else "?"
	var on_it: bool = pk._focused() == target
	await pad.call(JOY_BUTTON_A)
	await wait.call(0.5)
	var picked: bool = not pk.visible and LoadoutEditor.hand_item(ed.liv, 0) == item2
	print("TEST picker: pad: X to the search box (%s), to tile %d (%s) and A: the left hand %s (%s)" % [to_search, target, item2, LoadoutEditor.hand_item(ed.liv, 0),
		"PASS" if to_search and on_it and picked else "FAIL"])
	if not (to_search and on_it and picked):
		fails.append("pad pick")
	# the wheel: the grid's, never the hangar's zoom; a scroll's frames
	ed._toggle("hand_l")
	await wait.call(0.8)
	var sc: ScrollContainer = pk._scroll
	var zoom: float = ed._dist_to
	var worst := 0.0
	var t_fr := Time.get_ticks_usec()
	for n in 120:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_DOWN if n < 80 else MOUSE_BUTTON_WHEEL_UP
		ev.pressed = true
		ev.factor = 1.0
		ev.position = get_viewport().get_screen_transform() * sc.get_global_rect().get_center()
		ev.global_position = ev.position
		Input.parse_input_event(ev)
		await get_tree().process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - t_fr) / 1000.0)
		t_fr = Time.get_ticks_usec()
	await get_tree().process_frame
	var blank: Array = pk._late.keys().filter(func(i: int) -> bool:  # (a tile in sight drawn without its lines)
		var b: Control = pk._rows[i]["tile"]
		return b.visible and Rect2(Vector2(0, sc.scroll_vertical), sc.size).intersects(Rect2(b.position, b.size)))
	var end_ok: bool = (sc.scroll_vertical > 0 or sc.get_v_scroll_bar().max_value <= sc.size.y + 1.0) and blank.is_empty()
	print("TEST picker: wheel: scrolled to %d of %d, %d tiles in sight without their lines, the hangar's zoom %.1f -> %.1f, the slowest frame %.1f ms (%s)" % [
		sc.scroll_vertical, int(sc.get_v_scroll_bar().max_value), blank.size(), zoom, ed._dist_to, worst, "PASS" if end_ok and is_equal_approx(zoom, ed._dist_to) else "FAIL"])
	if not end_ok or not is_equal_approx(zoom, ed._dist_to):
		fails.append("the wheel")
	for s: String in sizes:
		var wh := Vector2i(int(s.get_slice("x", 0)), int(s.get_slice("x", 1)))
		get_window().size = wh
		await wait.call(1.2)
		var on: bool = ed.get_global_rect().encloses(pk._panel.get_global_rect())
		print("TEST picker: window %s (got %s): %d columns, the panel %s on screen (%s)" % [s, get_window().size, pk._grid.columns, pk._panel.get_global_rect(), "PASS" if on else "FAIL"])
		if not on:
			fails.append("size %s" % s)
		_save_shot(out.path_join("picker_size_%s.png" % s))
	print("PICKER TEST: %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	ed.closed.emit()
	get_tree().quit()


## --menu-test=DIR:loadout  PLAYTESTING > LOADOUT on a test pilot (test save files): the editor's tabs and lists, shot as
## DIR/loadout_ui_*.png; then a few picks checked against the livery they make. Quits.
func _run_menu_loadout_test(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if not Pilots.has_pilot():
		Pilots.create("TEST", "TEST", Chibi.default_look())
	_loadout_text()
	_show_page("playtest")
	await get_tree().create_timer(1.5).timeout
	_save_shot(out.path_join("loadout_ui_menu.png"))
	_open_loadout()
	var ed := loadout
	await get_tree().create_timer(2.5).timeout
	_save_shot(out.path_join("loadout_ui_loadout.png"))
	ed._toggle("hand_r")
	await get_tree().create_timer(1.5).timeout
	_save_shot(out.path_join("loadout_ui_hand_picker.png"))
	ed._pick_hand(1, "sword")
	await get_tree().create_timer(1.0).timeout
	print("TEST loadout: right hand sword -> hand_sword %s (%s)" % [ed.liv["hand_sword"], "PASS" if ed.liv["hand_sword"] == "right" else "FAIL"])
	ed._toggle("grip")
	ed._pick_grip(true)
	print("TEST loadout: two-handed grip -> %s (%s)" % [ed.liv["hand_sword"], "PASS" if ed.liv["hand_sword"] == "two" else "FAIL"])
	ed._toggle("pylon_l")
	await get_tree().create_timer(2.0).timeout
	_save_shot(out.path_join("loadout_ui_pylon_picker.png"))
	ed._pick_pylon(1, "none")
	print("TEST loadout: right pylon empty -> %s (%s)" % [ed.liv["pintle"], "PASS" if LoadoutEditor.pylon_item(ed.liv, 1) == "none" else "FAIL"])
	# (each pylon on its own, the Developer 2026-11-16: every 87-P / sword / empty pair, the other pylon never touched)
	var pairs_ok := true
	for pl: String in LoadoutEditor.PYLON_ITEMS:
		for pr: String in LoadoutEditor.PYLON_ITEMS:
			ed._pick_pylon(0, pl)
			ed._pick_pylon(1, pr)
			var got := [LoadoutEditor.pylon_item(ed.liv, 0), LoadoutEditor.pylon_item(ed.liv, 1)]
			ed._pick_pylon(0, pr)  # (and the left changed back: the right kept)
			var kept := LoadoutEditor.pylon_item(ed.liv, 1) == pr
			if got != [pl, pr] or not kept:
				pairs_ok = false
				print("TEST loadout: pylons %s / %s -> %s (pintle %s), right kept %s FAIL" % [pl, pr, got, ed.liv["pintle"], kept])
	print("TEST loadout: every pylon pair on its own -> %s" % ("PASS" if pairs_ok else "FAIL"))
	ed._pick_pylon(0, "sword")
	ed._pick_pylon(1, "p87")
	var keep_r := LoadoutEditor.hand_item(ed.liv, 1)
	ed._pick_hand(1, "gun:" + String(ed.liv.get("rifle", WeaponMeshes.DEFAULT_RIFLE)))
	ed._pick_hand(0, "empty")
	print("TEST loadout: left hand empty -> hand_empty %s, left %s right %s (%s); wire %s" % [ed.liv["hand_empty"], Livery.hand_of(ed.liv, 0), Livery.hand_of(ed.liv, 1),
		"PASS" if Livery.hand_of(ed.liv, 0) == "empty" and Livery.hand_of(ed.liv, 1) == "gun" else "FAIL",
		"PASS" if Livery.unpack(Livery.pack(ed.liv))["hand_empty"] == "left" and Livery.unpack(Livery.pack(ed.liv))["pintle"] == "sword_t87" else "FAIL"])
	if ed._open != "pylon_l":
		ed._toggle("pylon_l")
	await get_tree().create_timer(2.0).timeout
	_save_shot(out.path_join("loadout_ui_independent.png"))
	ed._toggle("hand_l")
	await get_tree().create_timer(1.5).timeout
	_save_shot(out.path_join("loadout_ui_hand_empty.png"))
	ed._toggle("hand_l")
	ed._pick_hand(0, "gun:" + String(ed.liv.get("rifle", WeaponMeshes.DEFAULT_RIFLE)))
	ed._pick_hand(1, keep_r)
	ed._pick_pylon(0, "none")
	ed._pick_pylon(1, "sword")
	ed._pick_hand(0, "shield:jian")
	print("TEST loadout: left Jian shield -> shield %s %s %s, right %s (%s)" % [ed.liv["shield"], ed.liv["shield_side"], ed.liv["shield_kind"], Livery.hand_of(ed.liv, 1),
		"PASS" if ed.liv["shield"] and ed.liv["shield_side"] == "left" and ed.liv["shield_kind"] == "jian" and Livery.hand_of(ed.liv, 1) == "sword" else "FAIL"])
	ed._pick_hand(1, "shield:t92")
	print("TEST loadout: right Type-92 -> swapped, left %s, right %s (%s)" % [Livery.hand_of(ed.liv, 0), Livery.hand_of(ed.liv, 1), "PASS" if Livery.hand_of(ed.liv, 0) == "sword" and Livery.hand_of(ed.liv, 1) == "shield" else "FAIL"])
	ed._toggle("hand_l")
	await get_tree().create_timer(1.5).timeout
	_save_shot(out.path_join("loadout_ui_hand_l_picker.png"))
	print("TEST loadout: saved to the (test) pilot: %s" % ("PASS" if Pilots.livery() == ed.liv else "FAIL"))
	ed._show_tab("paint")
	await get_tree().create_timer(2.0).timeout
	_save_shot(out.path_join("loadout_ui_paint.png"))
	ed._show_tab("cockpit")
	ed._photo_toggle()
	await get_tree().create_timer(1.5).timeout
	_save_shot(out.path_join("loadout_ui_cockpit.png"))
	# (THE MACHINE, the Developer 2026-12-03: the F-15 picked in the hangar: the setting changed, the model built again as it; the
	# Shiranui 2026-12-12)
	var was_machine := MechModel.style_default
	for mk: String in ["f15", "t94"] + TsfCustom.ids():  # (then every custom machine: --mods=<a mod with a tsf.json>)
		ed._show_tab("loadout")
		ed._pick_machine(mk)
		await get_tree().create_timer(2.0).timeout
		_save_shot(out.path_join("loadout_ui_machine_%s.png" % mk))
		print("TEST loadout: machine %s -> setting %s, the model %s (%s)" % [mk, MechModel.style_default, ed.mech.style, "PASS" if MechModel.style_default == mk and ed.mech.style_id() == mk else "FAIL"])
		ed._show_tab("paint")
		await get_tree().create_timer(1.5).timeout
		_save_shot(out.path_join("loadout_ui_machine_%s_paint.png" % mk))
	ed._pick_machine(was_machine)
	ed.closed.emit()
	await get_tree().create_timer(0.8).timeout
	_save_shot(out.path_join("loadout_ui_menu_after.png"))
	print("TEST loadout: shots -> %s" % out)
	get_tree().quit()


## A test screenshot (headless: nothing is drawn, so none; the test carries on and quits).
func _save_shot(path: String) -> void:
	var img := get_viewport().get_texture().get_image() if DisplayServer.get_name() != "headless" else null
	if img:
		img.save_png(path)
	else:
		print("TEST menu: shot %s skipped (headless)" % path.get_file())


## --crashtest-renderer-fail=d3d12|vulkan --menu-test=DIR:restart: the main menu after a faked renderer switch, either way
## (DIR/menu_restart.png), RESTART NOW reached by focus from the menu's first button (ui_up, as a pad's or the keyboard's
## up), then pressed as a dry run: the game's quit, and the command line it would start again with, printed; no restart.
## DIR:nothanks (nothanks): the crash report offer under it (forced), NO THANKS pressed from the keys first, what's left of
## the banner printed (DIR/menu_nothanks.png). Add --temp-notice for a notice below it.
func _run_restart_test(dir: String, nothanks := false) -> void:
	await get_tree().create_timer(3.0).timeout
	if nothanks:
		var parts := func() -> String:
			var lines := crash_banner.text.split("\n")
			return "crash line '%s', renderer line '%s', RESTART NOW %s, report offer %s, unsent banner %s, notices %s" % [lines[0],
				lines[2] if lines.size() > 2 else "-", "shown" if restart_btn != null and restart_btn.is_visible_in_tree() else "not shown",
				"shown" if _offer != null and _offer.is_visible_in_tree() else "not shown",
				"at y=%d" % int(_unsent.offset_top) if _unsent != null else "none", "at y=%d" % int(_notices.offset_top) if _notices != null else "none"]
		print("TEST nothanks: before: banner %s; %s" % ["shown" if crash_banner.visible else "hidden", parts.call()])
		if _offer == null:
			print("TEST nothanks: no report offer (no crash banner?)")
			get_tree().quit()
			return
		var no_b: Button = _offer._no_b
		no_b.grab_focus()
		no_b.pressed.emit()  # (as the keys' or a pad's accept on it)
		for i in 2:  # (drawn, for the shot)
			await get_tree().process_frame
		var fo := get_viewport().gui_get_focus_owner()
		print("TEST nothanks: after NO THANKS: banner %s; %s; focus on %s; answered (not offered again this launch): %s" % ["shown" if crash_banner.visible else "hidden",
			parts.call(), fo.text if fo is Button else str(fo), BugSend.crash_done])
		if restart_btn != null:
			print("TEST nothanks: RESTART NOW's down neighbour %s; text to y=%d, RESTART NOW at %s" % [restart_btn.focus_neighbor_bottom,
				int(crash_banner.get_global_rect().end.y), restart_btn.get_global_rect()])
	var shown := restart_btn != null and restart_btn.is_visible_in_tree()
	print("TEST restart: switched from %s, banner %s, RESTART NOW %s" % [RenderFallback.switched_from if RenderFallback.switched_from != "" else "nothing",
		"shown" if crash_banner.visible else "hidden", "shown" if shown else "not shown"])
	if shown:
		var c := get_viewport().gui_get_focus_owner()
		var went := PackedStringArray()
		for i in 10:
			if c == null or c == restart_btn:
				break
			went.append(c.text if c is Button else String(c.name))
			c = c.find_valid_focus_neighbor(SIDE_TOP)
		var down := restart_btn.find_valid_focus_neighbor(SIDE_BOTTOM)
		print("TEST restart: focus up from %s -> %s; down from it: %s" % [" -> ".join(went), "RESTART NOW" if c == restart_btn else "never reached",
			down.text if down is Button else str(down)])
		var r := restart_btn.get_global_rect()
		print("TEST restart: banner text to y=%d, RESTART NOW at %s" % [int(crash_banner.get_global_rect().end.y), r])
	_save_shot(dir.path_join("menu_nothanks.png" if nothanks else "menu_restart.png"))
	if shown:
		_restart_now(true)
	else:
		get_tree().quit()


## --menu-test=DIR:debug  the DEBUG SCENES page (DIR/menu_debug.png), then quit.
## --menu-test=DIR:debug=<id>  then press that preset (add --shots=... --at=... --quit=S: the scene's
## own test run, main.gd).
var _back_from_scene := false


func _run_menu_debug_test() -> void:
	var out := _menu_test.get_slice(":debug", 0)
	var pick := _menu_test.get_slice(":debug", 1).trim_prefix("=")
	DirAccess.make_dir_recursive_absolute(out)
	if _back_from_scene:  # (Esc in the scene: back here, on this page)
		await get_tree().create_timer(2.0).timeout
		_save_shot(out.path_join("menu_back.png"))
		print("TEST menu: back from the debug scene on page '%s', focus %s -> %s" % [_page, get_viewport().gui_get_focus_owner(), out.path_join("menu_back.png")])
		get_tree().quit()
		return
	await get_tree().create_timer(1.0).timeout
	_show_page("dev")
	for b in _pages["dev"].get_children():
		if b is Button and b.text == "DEBUG SCENES":
			b.pressed.emit()
	await get_tree().create_timer(2.5).timeout
	var f := out.path_join("menu_debug.png")
	_save_shot(f)
	var names := []
	for b in _pages["debug"].find_children("*", "Button", true, false):
		names.append(b.text)
	print("TEST menu: debug categories (%s), focus %s -> %s" % [", ".join(names), get_viewport().gui_get_focus_owner(), f])
	# Every preset must be reachable: on exactly one category page, as a button.
	var seen := {}
	for k in _pages:
		if String(k).begins_with("debug:"):
			for b in _pages[k].find_children("*", "Button", true, false):
				if b.tooltip_text != "" or b.text != "BACK":
					seen[b.text] = String(k)
	var missing := []
	for p in DebugScenes.presets():
		if not seen.has(String(p.get("name", p.get("id", "")))):
			missing.append(p.get("id", ""))
	print("TEST menu: debug scenes reachable %d of %d, unreachable %s -> %s" % [DebugScenes.presets().size() - missing.size(), DebugScenes.presets().size(), missing, "PASS" if missing.is_empty() else "FAIL"])
	if pick == "":
		get_tree().quit()
		return
	var pg := "debug:" + DebugScenes.category_of(pick)
	if _pages.has(pg):
		_show_page(pg)
		await get_tree().create_timer(1.0).timeout
		_save_shot(out.path_join("menu_debug_cat.png"))
	for b in _pages[pg].find_children("*", "Button", true, false):
		if b.tooltip_text != "" and b.text == String(DebugScenes.preset(pick).get("name", "")):
			print("TEST menu: pressing %s" % b.text)
			_test = true
			b.pressed.emit()
			return
	print("TEST menu: no debug scene '%s'" % pick)
	get_tree().quit()


# --- the pilot and the campaign (Pilots: PILOT SLOTS AND THE CAMPAIGN) ---

## The lobby knows me by my pilot's name (the lounge renames me on entry anyway).
func _net_name() -> String:
	return String(Pilots.me.get("name", "WINGMAN")) if Pilots.has_pilot() else "WINGMAN"


## Who flies, wherever the menu names them (the PILOTS page changed them, or the menu just opened).
func _pilot_text() -> void:
	var has := Pilots.has_pilot()
	callsign_btn.text = Lang.t("PILOT   %s") % (String(Pilots.me.get("callsign", "")) if has else Lang.t("(none yet)"))
	if _page == "campaign":
		_pilot.text = _campaign_line()
	elif has:
		_pilot.text = Lang.t("Pilot: %s \"%s\"   %d sorties") % [Pilots.me["name"], Pilots.me.get("callsign", ""), int(Pilots.me["sorties"])]
	elif not Pilots.other_slots().is_empty():
		_pilot.text = Lang.t("Slot %d is empty: SORTIES signs up a new pilot.") % (Pilots.slot + 1)
	else:
		_pilot.text = Lang.t("No pilot of your own yet: SORTIES signs one up.")
	_loadout_text()


## SORTIES: the base offline, with my own pilot (the board there has the sorties; an empty slot signs one up first).
func _sorties() -> void:
	Net.leave()
	Pilots.enter_sorties()
	Game.sortie_side = false
	_to_lounge()


## CAMPAIGN (till 0.7.8 SINGLE PLAYER was both, and a pilot made anywhere else first meant the story never began): its own
## character and base, kept apart from the sortie pilots.
var _camp_go: Button
var _camp_new: Button
var _camp_armed := false


func _build_campaign_page() -> void:
	var pg := _page_box("campaign", "// CAMPAIGN")
	_camp_go = _button("", func(): _campaign(Pilots.campaign_state()["done"]))
	_camp_new = _button("", func():
		var st := Pilots.campaign_state()
		if (st["started"] or st["done"]) and not _camp_armed:
			_camp_armed = true  # (it starts over: asked twice)
			_campaign_text()
			return
		Net.leave()
		Pilots.new_campaign()
		Game.sortie_side = false
		_to_lounge())
	_camp_new.focus_exited.connect(func():
		if _camp_armed:
			_camp_armed = false
			_campaign_text())
	for b in [_camp_go, _camp_new, _button("BACK", func(): _show_page("main"))]:
		pg.add_child(b)


func _campaign(replay: bool) -> void:
	Net.leave()
	Game.sortie_side = false
	if replay:
		Pilots.enter_campaign(true)
	else:
		Pilots.continue_campaign()
	_to_lounge()


func _campaign_text() -> void:
	var st := Pilots.campaign_state()
	_camp_go.visible = st["started"] or st["done"]
	_camp_go.text = Lang.t("FLY THE PROLOGUE AGAIN") if st["done"] else Lang.t("CONTINUE")
	_camp_new.text = Lang.t("PRESS AGAIN: START OVER") if _camp_armed else Lang.t("NEW GAME")


func _campaign_line() -> String:
	var st := Pilots.campaign_state()
	if st["done"]:
		return Lang.t("Finished: the story goes as far as FIREFLIES for now. More of it comes in a later update.")
	if st["started"] and st["next"] != "":
		return Lang.t("You are Cadet Yuma Kirishima of Hotaru Flight. Next: %s.") % tr(String(MissionBoard.load_mission(st["next"])["name"]))
	return Lang.t("You play Cadet Yuma Kirishima of Hotaru Flight. It has its own character and base: your sortie pilots aren't in it.")


var _hosting := false  # (the port check before hosting takes a moment: one press only)


func _host(name: String) -> void:
	if _hosting:
		return
	drop_rejoin()
	_hosting = true
	_status("Opening your wing ...")
	await Net.hosting.prepare(Net.port)
	_hosting = false
	var err := Net.host(name.strip_edges().to_upper())
	if err != OK:
		_status("Couldn't open port %d (error %d)." % [Net.PORT, err], true)
		return
	_to_lounge()  # the lounge is the lobby


## The player is doing something else: hosting, joining a game, leaving the menu.
func drop_rejoin() -> void:
	if rejoin:
		rejoin.stop()
		rejoin = null


func _join(ip: String, name: String, password := "", port := -1, label := "", local_port := 0, via: Relay = null) -> void:
	var err := Net.join(ip.strip_edges(), name.strip_edges().to_upper(), password, port, local_port, via)
	if err != OK:
		_status("Couldn't connect (error %d)." % err, true)
		return
	_status("Connecting to %s ..." % (label if label != "" else ip))
	_show_lobby(true)


func _show_lobby(on: bool) -> void:
	if lobby == null:
		return
	start_btn.visible = Net.role == "host"
	if on:
		_show_page("lobby")
	elif _page == "lobby" or _page == "":
		_show_page("multi" if _page == "lobby" else "main")


func _refresh() -> void:
	if slots_label == null:
		return
	var txt := ""
	var shown: Array = range(1, Net.FLIGHT + 1)  # (01-04, and 05-08 at WING SIZE 8 or where a human is: list item 26)
	for s in range(Net.FLIGHT + 1, Net.MAX_PILOTS + 1):
		if s <= Net.wing_cap() or Net.roster.has(s):
			shown.append(s)
	for s in shown:
		var who: String = Net.roster[s]["name"] if Net.roster.has(s) else (("%s (AI)" % PilotGen.mate(s)["name"]) if not PilotGen.mate(s).is_empty() else AI_NAMES.get(s, "-"))
		var cm := "   CODE MOD" if Net.role == "host" and Net.roster.has(s) and bool(Net.roster[s].get("cm", false)) else ""  # (Net._apply_hello)
		txt += "0%d   %s%s%s\n" % [s, who, "   (you)" if Net.online() and s == Net.my_slot else "", cm]
	slots_label.text = txt
	if Net.late:
		return  # (JOIN IN PROGRESS: the host's word loads their operation, or sends me to the lounge: JoinRun.word)
	if Net.role == "client" and Net.my_slot > 0 and _wait_for == 0 and not _test:
		_to_lounge()  # connected: walk into the host's lounge (any guest slot: the host flies 04, guests 03, 02, then 01; a
		# "> 1" from when the host was 01 left the fourth pilot, in 01, on "Connecting..." for good: NDIV-22, NDIV-1Z)


var _test := false


## Deferred: these can run from _ready (the tree is still adding this scene) or from a signal.
func _to_lounge() -> void:
	_leave(LobbyLayout.scene())  # (the old lounge, or the iso base: --lobby=iso)


func _go() -> void:
	LoadingScreen.go.call_deferred(get_tree(), "res://main.tscn", LoadingScreen.mission_title(Game.mission_id))  # (the loading screen up first)


func _status(t: String, bad := false) -> void:
	if status:
		status.text = t
		status.add_theme_color_override("font_color", Color(1, 0.3, 0.25) if bad else AMBER)
	if browser and browser.visible:
		browser.show_status(t, bad)


## What this PC's player can do something about (0.7.8): under the crash line and BugSend's, top right.
const NOTICE_LOAD_FAILED := "%s couldn't be loaded.\nClose the game, start it again and try once more.\nIf it keeps happening, send a report from SETTINGS > LOGS / BUG REPORTS."
## (Crash.damaged_file: a broken download or unzip, or a failing disk. NDIV-AQ, 2026-12-31. DRAFT wording, for the Developer.)
const NOTICE_DAMAGED := "Some of the game's files are damaged, so parts of the game may be missing or crash.\nDownload the game again and unzip all of it. Your saves are kept."
const NOTICE_TEMP := "The game is running from inside its .zip.\nUnzip it to a folder first, or your RENDERER and RENDER THREAD choices won't be kept."
const NOTICE_GPU := "Your graphics card stopped responding last time.\nA lower preset in GRAPHICS or a newer graphics driver may help."
## (Game.igpu_started_low: once, on integrated graphics. DRAFT wording, for the Developer.)
const NOTICE_IGPU := "This PC has integrated graphics, so the game starts on the LOW preset.\nAUTO-CONFIGURE in GRAPHICS can find what this PC runs well."
## (an AMD card that stopped responding on DIRECTX 12: RenderFallback never switches AMD (its Vulkan driver crashed RX 9070 loads),
## so the player is told the other way out; crash reports NDIV-1W / NDIV-1A, a Radeon 6600 XT and a Ryzen 5300U.)
const NOTICE_GPU_AMD := "On an AMD card, SETTINGS > GRAPHICS > RENDERER: VULKAN may help too."
## Under the crash line when RenderFallback switched back to DIRECTX 12 (VULKAN, its own switch, failed too).
## The Developer's wording 2026-12-19 ("Use it").
const NOTICE_SWITCHED_BACK := "\nVULKAN failed too, so the game will go back to DIRECTX 12 from the next start\nand won't switch by itself again (SETTINGS > GRAPHICS > RENDERER)."
## (the same for AMD's Vulkan driver, on a VULKAN the player picked, 0.7.11. DRAFT wording, for the Developer.)
const NOTICE_AMD_BACK := "\nAMD's VULKAN driver crashed, so the game will go back to DIRECTX 12 from the next start\n(SETTINGS > GRAPHICS > RENDERER)."
## (Crash.on_opengl: the engine fell back to OpenGL, Sentry NDIV-1Y / NDIV-Q. %s: the card's name. The cards are Godot's Forward+ minimum.)
const NOTICE_OPENGL := "Your graphics card (%s) can't run DIRECTX 12 or VULKAN,\nso the game is using OpenGL, where the world can look broken or black.\nA newer graphics driver may help. If not, the card is too old:\nthe game needs a GeForce GTX 600, Radeon HD 7000, Intel 2015 or newer."
## (low_ram(): an 8 GB PC, or very little free. NDIV-48 / NDIV-2Y, 2026-12-21: an 8 GB laptop with under 1.2 GB free ran out
## of memory loading FIREFLIES and in the base: SPIR-V and Vulkan pipeline failures, then "mem is null". Said on the run's
## first main menu while the preset is above LOW; it changes nothing itself. DRAFT wording, for the Developer.)
const NOTICE_LOW_RAM := "This PC is low on memory (%s GB, %s GB free).\nThe POTATO or LOW preset in GRAPHICS uses less of it."
const LOW_RAM_GB := 8.5  # (total at or under: an 8 GB PC reports 7.8-7.9 GB)
const LOW_FREE_GB := 1.5  # (or this little free with the menu up)
static var _low_ram_said := false


## [total GB, free GB] when this PC is short of memory (8 GB or less, or under LOW_FREE_GB free), else []. --lowram-notice:
## as an 8 GB PC with 0.9 GB free, whatever this one has (tests, screenshots).
static func low_ram() -> Array:
	if "--lowram-notice" in OS.get_cmdline_user_args():
		return [7.9, 0.9]
	var mi := OS.get_memory_info()
	var total := float(mi.get("physical", -1)) / 1073741824.0
	var free_b := int(mi.get("free", -1))  # (Windows: physical memory available, standby included; "available" there is the commit limit)
	if OS.get_name() != "Windows" and int(mi.get("available", -1)) > 0:
		free_b = int(mi["available"])  # (Linux: MemAvailable, MemFree leaves the page cache out)
	var free := float(free_b) / 1073741824.0
	if total <= 0.0:
		return []
	if total <= LOW_RAM_GB or (free_b > 0 and free < LOW_FREE_GB):
		return [total, free if free_b > 0 else -1.0]
	return []


## LOGS / BUG REPORTS opened: the crash banner has done its job and goes. With RESTART NOW on it, only the report offer.
func _banner_seen() -> void:
	if restart_btn != null:
		_offer_gone()
	else:
		crash_banner.visible = false


## The crash report offer answered (NO THANKS, or LOGS / BUG REPORTS opened) while the banner holds RESTART NOW: only the
## offer goes (the Developer 2026-12-19: keep RESTART NOW showing, "yes"). The crash line, the renderer line and RESTART NOW
## stay; what sat below the offer moves up; down from RESTART NOW is the menu's first button again, and focus that was on
## the offer's buttons goes there too (not to RESTART NOW: a second press of the same key mustn't restart the game).
func _offer_gone() -> void:
	if _offer == null or not _offer.visible:
		return
	var fo := get_viewport().gui_get_focus_owner()
	var had := fo != null and _offer.is_ancestor_of(fo)
	_offer.visible = false
	if _unsent != null:
		_unsent.offset_top -= OFFER_H
	if _notices != null:
		_notices.offset_top = maxf(_notices.offset_top - OFFER_H, 124.0)  # (_add_notices' floor)
	var first := _first_main_button()
	if first != null:
		restart_btn.focus_neighbor_bottom = restart_btn.get_path_to(first)
		if had:
			first.grab_focus()


## The main menu's first button shown (CAMPAIGN).
func _first_main_button() -> Button:
	for c in _pages["main"].find_children("*", "Button", true, false):
		if c.visible:
			return c as Button
	return null


## RESTART NOW, under the crash banner's renderer line (the Developer 2026-12-19: "Yes, add it"). RenderFallback's switch is
## written to override.cfg but the engine reads it only at startup, and playing on ran the failing renderer once more (crash
## triage: two PCs crashed on DIRECTX 12 again that way, a third closed the game a second after the banner). So: the game's
## own clean quit (BugQuit's: "closing the game" noted, the crash lock removed as the tree goes, settings already saved as
## they change), then the engine starts the game again with the same command line, as its very last step, once it has let go
## of the graphics card (OS.set_restart_on_exit, Main::cleanup: any build, the exported one included). The next start finds no
## lock, so it's no unclean end and nothing is decided again. Saved bug reports aren't asked about here: they stay for the
## next QUIT. dry: say what it would do and quit without the restart (--menu-test=DIR:restart).
func _restart_now(dry := false) -> void:
	var args := restart_args()
	BugQuit._quit(func():
		if dry:
			print("TEST restart: pressed: BugQuit's quit (doing: %s), then get_tree().quit(); would start %s again with %s" % [Crash._lock.get("doing", "?"),
				OS.get_executable_path().get_file(), args])
		else:
			OS.set_restart_on_exit(true, args)
		get_tree().quit())


## This launch's command line, to start it again with: the arguments the engine kept for the game and, after "--", the game's
## own. (The engine's own options, --path, --rendering-driver and the like, are taken out before a script sees them: the
## exported game, double-clicked, has none. A run from the project folder is given its --path back, or the editor's
## executable would open the project list.)
static func restart_args() -> PackedStringArray:
	var a := OS.get_cmdline_args()
	if not OS.has_feature("template"):
		a.insert(0, ProjectSettings.globalize_path("res://"))
		a.insert(0, "--path")
	var u := OS.get_cmdline_user_args()
	if not u.is_empty():
		a.append("--")
		a.append_array(u)
	return a


func _add_notices(top: float, under_banner: bool) -> void:
	var say := PackedStringArray()
	if LoadingScreen.failed != "":  # (sent back here: LoadingScreen._load_failed)
		say.append(NOTICE_LOAD_FAILED % LoadingScreen.failed)
		LoadingScreen.failed = ""
	if Crash.damaged_file != "":
		say.append(NOTICE_DAMAGED)
	if Crash.on_opengl():
		say.append(NOTICE_OPENGL % RenderingServer.get_video_adapter_name())
	if Crash.gpu_lost:
		var amd_dx := RenderingServer.get_current_rendering_driver_name() == "d3d12" \
				and ["AMD", "RADEON", "ATI "].any(func(v): return RenderingServer.get_video_adapter_name().to_upper().contains(v))
		say.append(NOTICE_GPU + ("\n" + NOTICE_GPU_AMD if amd_dx else ""))
	if Game.igpu_started_low:
		say.append(NOTICE_IGPU)
	if not _low_ram_said and not Game.quality in ["potato", "low"]:
		_low_ram_said = true  # (once a run: the run's first menu)
		var lr := low_ram()
		if not lr.is_empty():
			say.append(NOTICE_LOW_RAM % ["%.0f" % lr[0], "%.1f" % lr[1] if lr[1] >= 0.0 else "?"])
	if Crash.in_temp_folder() or "--temp-notice" in OS.get_cmdline_user_args():  # (the flag: to see it without exporting)
		say.append(NOTICE_TEMP)
	if say.is_empty():
		return
	var l := _label("\n\n".join(say), 16, AMBER)
	l.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.offset_left = -70
	l.offset_right = -70
	l.offset_top = top + (44 if under_banner else 0)
	if l.offset_top > 12.0:
		l.offset_top = maxf(l.offset_top, 124.0)  # (below the title, which reaches this far across at 1280 x 720)
	l.add_theme_color_override("font_shadow_color", Color.BLACK)
	add_child(l)
	_notices = l
	print("MENU notice: %s" % " | ".join(say).replace("\n", " "))


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _edit(t: String) -> LineEdit:
	var e := LineEdit.new()
	e.text = t
	e.add_theme_font_override("font", Game.font)
	e.add_theme_font_size_override("font_size", 16)
	e.add_theme_color_override("font_color", AMBER)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0.02, 0.04, 0.6)
	sb.border_color = Color(CYAN, 0.4)
	sb.border_width_bottom = 1
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	e.add_theme_stylebox_override("normal", sb)
	var fo := sb.duplicate()
	fo.border_color = AMBER
	e.add_theme_stylebox_override("focus", fo)
	return e


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 19)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	# Terminal style: plain text with a faint rail on the left; the focused / hovered option
	# lights up (cyan wash, amber bar). Focus follows the mouse so only one is ever lit.
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_color = Color(CYAN, 0.22)
	normal.border_width_left = 2
	normal.content_margin_left = 16
	normal.content_margin_right = 10
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5
	var lit := normal.duplicate()
	lit.bg_color = Color(CYAN, 0.13)
	lit.border_color = AMBER
	lit.border_width_left = 4
	lit.shadow_color = Color(CYAN, 0.12)
	lit.shadow_size = 6
	var down := lit.duplicate()
	down.bg_color = Color(AMBER, 0.25)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("hover_pressed", down)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_pressed_color", AMBER)
	b.add_theme_color_override("font_hover_pressed_color", AMBER)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	b.mouse_entered.connect(b.grab_focus)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


# --- --net-test / --upnp-test (see the top of this file) ---

var _net_test_dir := ""
var _net_test_over := false


func _run_net_test() -> void:
	var p := _net_test.split(":")
	match p[0]:
		"upnp":
			Net.hosting.upnp_test()
		"host":
			var secs := float(p[1]) if p.size() > 1 else 30.0
			await Net.hosting.prepare(Net.port)
			var err := Net.host("HOSTY")
			print("TEST nethost: hosting on %d (error %d), password %s, for %d s" % [Net.port, err, "ON" if Net._password != "" else "OFF", secs])
			Net.roster_changed.connect(func(): print("TEST nethost: roster %s" % str(Net.roster.keys())))
			await get_tree().create_timer(secs).timeout
			get_tree().quit()
		"query", "lan":
			browser.open()
			if p[0] == "query" and p.size() >= 3:
				browser.add_server("TEST", p[1], int(p[2]))
				browser.refresh()
			await get_tree().create_timer(5.0 if p[0] == "lan" else 3.0).timeout
			for e in browser.entries:
				var i: Dictionary = e["info"]
				var what := "-"
				if not i.is_empty():
					what = "host '%s' %d/%d %s v%s p%d pw=%s" % [i["n"], i["c"], i["m"], i["ph"], i["v"], i["p"], i["pw"]]
				print("TEST %s: %s %s:%d %s ping %s | %s" % [p[0], e["src"], e["host"], e["port"], e["state"], e["ping"], what])
			print("TEST %s: %d entries" % [p[0], browser.entries.size()])
			if _net_test_dir != "":
				DirAccess.make_dir_recursive_absolute(_net_test_dir)
				_save_shot(_net_test_dir.path_join(p[0] + ".png"))
			get_tree().quit()
		"knock":  # (HOSTY on the public list: --master, --stun, --no-direct; --ip6 for the IPv6 way)
			browser.open()
			Net.roster_changed.connect(func():
				if Net.role == "client" and Net.my_slot > 0 and Net.my_slot < Net.PLAYER_SLOT:
					_net_test_done("OK slot %d" % Net.my_slot))
			var e := {}
			for i in 60:
				await get_tree().create_timer(0.2).timeout
				for x in browser.entries:
					if x["src"] == "public" and x["state"] in ["online", "listed", "offline"]:
						e = x
				if not e.is_empty():
					break
			print("TEST knock: %s, info %s" % [e.get("state", "not on the list"), e.get("info", {})])
			if _net_test_dir != "":
				DirAccess.make_dir_recursive_absolute(_net_test_dir)
				await get_tree().create_timer(0.3).timeout
				_save_shot(_net_test_dir.path_join("knock.png"))
			if not e.is_empty():
				browser.test_join(e, p[1] if p.size() > 1 and p[1] != "-" else "")
				await get_tree().create_timer(30.0).timeout
				print("TEST knock: the list says: " + browser.status.text)
			_net_test_done("TIMEOUT (no answer)")
		"join":
			browser.open()
			var pw := p[3] if p.size() > 3 and p[3] != "-" else ""
			browser.add_server("TEST HOST", p[1], int(p[2]))
			browser.refresh()
			await get_tree().create_timer(1.5).timeout
			browser.test_join(browser.entries[0], pw)
			Net.roster_changed.connect(func():
				if Net.role == "client" and Net.my_slot > 0 and Net.my_slot < Net.PLAYER_SLOT:
					_net_test_done("OK slot %d" % Net.my_slot))
			await get_tree().create_timer(8.0).timeout
			_net_test_done("TIMEOUT (no answer)")
		"row":  # (row:<address>:<port>: waits for that game's row to say CAN JOIN and presses its JOIN button; the run goes on: tools/join_test.py --press)
			browser.open()
			browser.add_server("TEST HOST", p[1], int(p[2]))
			for i in 30:
				browser.refresh()
				await get_tree().create_timer(1.0).timeout
				for r in browser._rows.get_children():
					var said := r.find_children("*", "Label", true, false).map(func(l): return String(l.text))
					var b := r.find_children("*", "Button", true, false).filter(func(x): return x.text == "JOIN")
					if "CAN JOIN" in said and not b.is_empty():
						print("TEST row: pressing JOIN on %s" % " | ".join(said.filter(func(t): return t != "")))
						b[0].pressed.emit()
						return
			_net_test_done("TIMEOUT (no row says CAN JOIN: %s)" % str(browser.entries.map(func(e): return [e["state"], e["info"].get("ph", ""), e["info"].get("jo", 0)])))


func _net_test_done(result: String) -> void:
	if _net_test_over:
		return
	_net_test_over = true
	print("TEST join: " + result)
	if _net_test_dir != "":
		DirAccess.make_dir_recursive_absolute(_net_test_dir)
		await get_tree().create_timer(1.0).timeout
		_save_shot(_net_test_dir.path_join("join.png"))
		print("TEST join: screenshot -> " + _net_test_dir.path_join("join.png"))
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()


## --menu-test=DIR:gfx --settings-file=gfxtest: SETTINGS > GRAPHICS driven through the
## keys a player uses (left / right / Enter / Esc): the preset to LOW, an option changed (CUSTOM), a
## display option, then the settings read back from the file. DIR/menu_gfx.png (windowed). Prints
## GFX TEST menu: PASS / FAIL. Its own settings file (wiped first), never the real one.
func _run_menu_gfx_test(out: String) -> void:
	var fails: Array = []
	if not Game._settings_file.contains("test_settings_"):
		print("GFX TEST menu: FAIL (needs --settings-file=<name>: never the shared or the real settings)")
		get_tree().quit()
		return
	DirAccess.remove_absolute(Game._settings_file)
	Game.load_settings()  # (from the defaults)
	if Game.quality != ("low" if Game.igpu_started_low else "sharp") or Game.gfx_sel.get("fps") != "off" or Game.gfx_sel.get("look") != "overhaul" or Game.gfx_sel.get("gfxmenu") != "simple":
		fails.append("defaults aren't SHARP / MAIN GRAPHICS / SIMPLE / counter OFF: %s %s" % [Game.quality, Game.gfx_sel])
	await get_tree().create_timer(1.0).timeout
	_show_page("settings")
	await get_tree().create_timer(0.3).timeout
	gfx_btn.grab_focus()
	await _gfx_key(KEY_ENTER)
	if not gfx_page.visible:
		fails.append("GRAPHICS didn't open")
	await get_tree().create_timer(0.3).timeout
	if get_viewport().gui_get_focus_owner() != gfx_page.rows["preset"]:
		fails.append("the PRESET row isn't focused on open")
	if not (gfx_page.rows["res"].visible and gfx_page.rows["cpufx"].visible and gfx_page.rows["renderthread"].visible and gfx_page.rows["vsync"].visible):
		fails.append("STYLE OPTIONS SIMPLE hides a performance or display row")  # (always shown: the Developer 2026-12-15)
	if gfx_page.rows["anime"].visible or not gfx_page.rows["look"].visible:
		fails.append("STYLE OPTIONS SIMPLE: the extra style rows show, or LOOK doesn't")
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(0.4).timeout
		DirAccess.make_dir_recursive_absolute(out)
		_save_shot(out.path_join("menu_gfx_simple.png"))
	# Exercise resolution, the runtime multiplier limit and temporary VSync ownership.
	var before_sr := Game.gfx_pick("res")
	var before_aa := Game.gfx_pick("aa")
	for k in GfxOptions.SR_OPTIONS:
		if not gfx_page.rows[k].disabled or gfx_page.rows[k] in gfx_page._chain:
			fails.append("inactive upscaler control in navigation: %s" % k)
		gfx_page.step(k, 1)
	if Game.gfx_pick("res") != before_sr or Game.gfx_pick("srsharp") != "stock":
		fails.append("disabled controls changed the settings")
	gfx_page.step("upscaler", -1)
	gfx_page.rows["upscaler"].grab_focus()
	await _gfx_key(KEY_DOWN)
	if get_viewport().gui_get_focus_owner() != gfx_page.rows["srlevel"]:
		fails.append("DLSS quality is not below UPSCALER")
	await _gfx_key(KEY_LEFT)
	if Game.gfx_pick("res") != "dlssuq" or not gfx_page._value_of("srlevel").contains("75%"):
		fails.append("DLSS Ultra Quality missing above Quality")
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(0.2).timeout
		_save_shot(out.path_join("menu_gfx_ultra_quality.png"))
	await _gfx_key(KEY_RIGHT)
	await _gfx_key(KEY_RIGHT)  # Quality to Balanced.
	gfx_page.step("aa", 1)
	var vsync_before := Game.gfx_pick("vsync")
	var can_generate: bool = not gfx_page.rows["dlssg"].disabled
	gfx_page.step("dlssg", 1)
	if can_generate:
		if Game.gfx_pick("dlssg") != "2x" or not gfx_page.rows["vsync"].disabled or gfx_page._value_of("vsync") != "OFF WITH FG":
			fails.append("frame generation did not take over VSync")
		gfx_page.step("vsync", 1)
		if Game.gfx_pick("vsync") != vsync_before:
			fails.append("frame generation overwrote the saved VSync preference")
		gfx_page.step("dlssg", -1)
	if Game.gfx_pick("dlssg") != "off" or Game.fg_vsync_override or gfx_page.rows["vsync"].disabled or Game.gfx_pick("vsync") != vsync_before:
		fails.append("frame generation did not return VSync control")
	var sr_version := str(Game.Upscale.versions().get("sr", ""))
	if not sr_version.is_empty() and not RenderApi.restart_due() and not gfx_page._value_of("upscaler").contains(sr_version):
		fails.append("DLSS file version missing from the upscaler selector")
	var has_reflex := bool(Game.Upscale.dx_status().get("reflex", {}).get("supported", false))
	if RenderApi.running() == "vulkan" and Engine.has_singleton("LatencyUpscaling"):
		has_reflex = bool(Engine.get_singleton("LatencyUpscaling").is_reflex_supported())
	if has_reflex:
		var reflex_before := Game.gfx_pick("srreflex")
		gfx_page.step("srreflex", 1)
		if gfx_page.rows["srreflex"].disabled or Game.gfx_pick("srreflex") != "boost":
			fails.append("Reflex Boost is unreachable")
		gfx_page.step("srreflex", 1)
		if Game.gfx_pick("srreflex") != "off":
			fails.append("Reflex Off is unreachable")
		gfx_page.step("srreflex", 1)
		if Game.gfx_pick("srreflex") != reflex_before:
			fails.append("Reflex did not return to its original mode")
	gfx_page.step("srmodel", 1)
	gfx_page._sharp_bar.value = 35
	if not gfx_page._sharp_bar.editable or gfx_page.rows["srmodel"].disabled or not gfx_page.rows["res"].disabled:
		fails.append("the DLSS group isn't active or RESOLUTION is still editable")
	if DisplayServer.get_name() != "headless":
		gfx_page.rows["srsharp"].grab_focus()
		await get_tree().create_timer(0.3).timeout
		_save_shot(out.path_join("menu_gfx_upscaler.png"))
	gfx_page.rows["preset"].grab_focus()
	Game.load_settings()
	if Game.gfx_pick("srmodel") != "k" or Game.gfx_pick("srsharp") != "35":
		fails.append("preset K or sharpness did not survive a reload")
	if Game.gfx_pick("res") != "dlssb" or Game.gfx_pick("dlssg") != "off":
		fails.append("DLSS BALANCED or the frame generation guard did not survive a reload")
	gfx_page.step("upscaler", -1)
	if Game.gfx_pick("res") != "fsr31b" or not gfx_page.rows["srmodel"].disabled or not gfx_page.rows["dlssg"].disabled:
		fails.append("switching to FSR 3.1 lost Balanced or left a DLSS control on")
	gfx_page.step("srlevel", 1)
	gfx_page.step("srlevel", 1)
	if Game.gfx_pick("res") != "fsr31u":
		fails.append("Ultra Performance not reachable")
	gfx_page.step("fgmodel", 1)
	if Game.Upscale.fg_status().get("can_switch", false):
		for frame in 30:
			await get_tree().process_frame
			if not Game.Upscale.fg_switching(Game.gfx_sel):
				break
		if not Game.Upscale.fg_matches(Game.gfx_sel, Game.Upscale.fg_status()):
			fails.append("XeSS selection did not reach the active presentation backend")
		if not gfx_page.rows["dlssg"].disabled:
			gfx_page.step("dlssg", 1)
			if not Game.fg_vsync_override:
				fails.append("XeSS did not take over VSync after a live switch")
			await get_tree().create_timer(0.3).timeout
			_save_shot(out.path_join("menu_gfx_xess.png"))
			gfx_page.step("dlssg", -1)
	if Game.gfx_pick("fgmodel") != "xess" or not gfx_page.rows["srreflex"].disabled:
		fails.append("XeSS was not independently selectable or left Reflex available")
	gfx_page.step("fgmodel", 1)
	if Game.Upscale.fg_status().get("can_switch", false):
		for frame in 30:
			await get_tree().process_frame
			if not Game.Upscale.fg_switching(Game.gfx_sel):
				break
		if not Game.Upscale.fg_matches(Game.gfx_sel, Game.Upscale.fg_status()):
			fails.append("FSR selection did not reach the active presentation backend")
	if Game.gfx_pick("fgmodel") != "fsr31" or Game.gfx_pick("res") != "fsr31u":
		fails.append("frame generation model changed super resolution")
	gfx_page.step("fgmodel", 1)
	if Game.Upscale.fg_status().get("can_switch", false):
		for frame in 30:
			await get_tree().process_frame
			if not Game.Upscale.fg_switching(Game.gfx_sel):
				break
		var restored := bool(Game.Upscale.dx_status().get("reflex", {}).get("supported", false))
		if RenderApi.running() == "vulkan" and Engine.has_singleton("LatencyUpscaling"):
			restored = bool(Engine.get_singleton("LatencyUpscaling").is_reflex_supported())
		if not Game.Upscale.fg_matches(Game.gfx_sel, Game.Upscale.fg_status()) or (has_reflex and not restored):
			fails.append("did not recover the original NVIDIA runtime")
	gfx_page.step("upscaler", -1)
	if gfx_page._sharp_bar.editable or not gfx_page.rows["srlevel"].disabled:
		fails.append("upscaler controls still active after switching off")
	if Game.gfx_pick("res") != before_sr or Game.sr_boot_error:
		fails.append("UPSCALER OFF did not restore the original resolution")
	if Game.gfx_pick("aa") != before_aa:
		fails.append("a temporal method changed the saved AA")
	gfx_page.step("gfxmenu", 1)  # SIMPLE -> ADVANCED: every row
	if not (gfx_page.rows["res"].visible and gfx_page.rows["anime"].visible):
		fails.append("STYLE OPTIONS ADVANCED doesn't show every row")
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(0.4).timeout
		DirAccess.make_dir_recursive_absolute(out)
		_save_shot(out.path_join("menu_gfx_advanced.png"))
	var was := Game.quality
	await _gfx_key(KEY_LEFT)  # SHARP -> MEDIUM
	await _gfx_key(KEY_LEFT)  # MEDIUM -> RETRO
	await _gfx_key(KEY_LEFT)  # RETRO -> LOW
	if was == "sharp" and (Game.quality != was or Game.preset_label() != "LOW"):  # (picked, applied once the keys rest)
		fails.append("three lefts from SHARP: %s in use, %s picked" % [Game.quality, Game.preset_label()])
	await get_tree().create_timer(1.2).timeout
	if Game.quality != "low" or Game.gfx_sel["res"] != "low" or Game.gfx_sel["crowd"] != "half":
		fails.append("preset LOW not applied: %s" % Game.gfx_sel)
	await _gfx_key(KEY_LEFT)  # LOW -> POTATO (the lightest, for very weak PCs)
	await _gfx_key(KEY_LEFT)  # (it stops there: never round to NATIVE)
	await get_tree().create_timer(1.2).timeout
	if Game.quality != "potato" or Game.gfx_sel["res"] != "potato" or Game.gfx_sel["cpufx"] != "potato" or Game.quality_label() != "POTATO":
		fails.append("preset POTATO not applied: %s" % Game.gfx_sel)
	await _gfx_key(KEY_RIGHT)  # POTATO -> LOW again
	await get_tree().create_timer(1.2).timeout
	if Game.quality != "low":
		fails.append("right from POTATO isn't LOW: %s" % Game.quality)
	(gfx_page.presets["medium"] as Button).pressed.emit()  # (the row's list: a click, at once)
	if Game.quality != "medium" or Game.gfx_sel["res"] != "medium" or not gfx_page.presets["medium"].button_pressed or gfx_page.presets["low"].button_pressed:
		fails.append("a click on MEDIUM gave %s" % Game.quality)
	(gfx_page.presets["low"] as Button).pressed.emit()
	for i in 8:  # down to GORE & DEBRIS (the chain: preset, res, aa, shadows, view, models, swarm, buildings, gore)
		await _gfx_key(KEY_DOWN)
	if get_viewport().gui_get_focus_owner() != gfx_page.rows["gore"]:
		fails.append("down x8 isn't on GORE & DEBRIS (%s)" % get_viewport().gui_get_focus_owner())
	await _gfx_key(KEY_LEFT)  # reduced -> minimal
	if Game.quality != "custom" or Game.gfx_sel["gore"] != "minimal":
		fails.append("changing GORE didn't make it CUSTOM: %s %s" % [Game.quality, Game.gfx_sel["gore"]])
	if Game.nearest_preset() != "low":
		fails.append("LOW with one option changed is nearest %s" % Game.nearest_preset())
	gfx_page.step("res", -1)
	gfx_page.step("res", -1)
	if Game.gfx_sel["res"] != "potato":
		fails.append("RESOLUTION went round under its lowest: %s" % Game.gfx_sel["res"])
	gfx_page.step("res", 1)
	for q in Game.QUALITIES:  # (each preset with one light option changed is nearest itself)
		var keep := Game.gfx_sel.duplicate()
		Game.gfx_sel.merge(Game.PRESETS[q], true)
		Game.gfx_sel["gore"] = "minimal"
		if Game.nearest_preset() != q:
			fails.append("%s with GORE changed is nearest %s" % [q, Game.nearest_preset()])
		Game.gfx_sel = keep
	var gv := gfx_page._values["gore"] as Label  # (a click on the "<": back one)
	var gb := gfx_page.rows["gore"] as Button
	var ck := InputEventMouseButton.new()
	ck.button_index = MOUSE_BUTTON_LEFT
	ck.pressed = true
	ck.position = Vector2(gv.position.x + gv.size.x - gv.get_minimum_size().x + 6.0, gb.size.y * 0.5)
	Game.set_gfx("gore", "reduced")
	gb.gui_input.emit(ck)
	ck.pressed = false  # (it goes back as the button is let go)
	gb.gui_input.emit(ck)
	gb.pressed.emit()
	if Game.gfx_sel["gore"] != "minimal":
		fails.append("a click on GORE's < gave %s" % Game.gfx_sel["gore"])
	await _gfx_key(KEY_DOWN)
	await _gfx_key(KEY_DOWN)
	await _gfx_key(KEY_DOWN)  # trees
	await _gfx_key(KEY_ENTER)  # medium -> far
	gfx_page.rows["fps"].grab_focus()
	await _gfx_key(KEY_RIGHT)  # OFF (the default) -> ON
	if Game.fps_counter == null or not Game.fps_counter.visible:
		fails.append("the FPS counter didn't come on")
	settings_page.open_page("view")  # (COCKPIT FOV: on CAMERA)
	await get_tree().create_timer(0.1).timeout
	settings_page.rows["fov"].grab_focus()
	await _gfx_key(KEY_RIGHT)  # 74 -> 78
	settings_page.close()
	await get_tree().create_timer(0.1).timeout  # (the keyboard's place goes back to the menu)
	if Game.quality != "custom":
		fails.append("a display option changed the preset match")
	# RENDER THREAD (scripts/render_thread.gd): picked, it's written to the test folder's override copy (never the
	# real override.cfg) and the row says RESTART; picked back, it doesn't.
	gfx_page.rows["renderthread"].grab_focus()
	var rt_was := RenderThread.chosen()
	await _gfx_key(KEY_RIGHT)
	if RenderThread.chosen() == rt_was or Game.gfx_sel["renderthread"] != RenderThread.chosen():
		fails.append("RENDER THREAD didn't change: %s -> %s" % [rt_was, RenderThread.chosen()])
	if RenderThread.file_path() == RenderThread.override_path() or not FileAccess.file_exists(RenderThread.file_path()):
		fails.append("RENDER THREAD wasn't written to the test folder's copy: %s" % RenderThread.file_path())
	if not (gfx_page._values["renderthread"] as Label).text.begins_with("RESTART"):
		fails.append("RENDER THREAD picked but the row doesn't say RESTART: " + (gfx_page._values["renderthread"] as Label).text)
	await _gfx_key(KEY_LEFT)
	if RenderThread.chosen() != rt_was or (gfx_page._values["renderthread"] as Label).text.begins_with("RESTART") != RenderThread.restart_due():
		fails.append("RENDER THREAD didn't go back: %s" % RenderThread.chosen())
	# RENDERER (scripts/render_api.gd): the same, into the same file, which keeps RENDER THREAD's pick. Left on
	# DIRECTX 12 for the shot.
	gfx_page.rows["renderer"].grab_focus()
	await _gfx_key(KEY_RIGHT)
	RenderApi._picked = ""  # (read back from the file, as the next start would)
	var rc := ConfigFile.new()
	rc.load(RenderThread.file_path())
	if RenderApi.chosen() != ("vulkan" if RenderApi.running() == "d3d12" else "d3d12") or Game.gfx_sel["renderer"] != RenderApi.chosen() or not rc.has_section_key("rendering", "driver/threads/thread_model"):
		fails.append("RENDERER wasn't written beside RENDER THREAD: %s %s" % [RenderApi.chosen(), rc.encode_to_text()])
	if not (gfx_page._values["renderer"] as Label).text.begins_with("RESTART"):
		fails.append("RENDERER picked but the row doesn't say RESTART: " + (gfx_page._values["renderer"] as Label).text)
	print("TEST menu: gfx page: %s  %s" % [Game.quality_label(), Game.gfx_sel])
	await get_tree().create_timer(1.0).timeout
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(out)
		_save_shot(out.path_join("menu_gfx.png"))
		print("TEST menu: shot " + out.path_join("menu_gfx.png"))
	await _gfx_key(KEY_ESCAPE)
	if gfx_page.visible or _page != "settings":
		fails.append("Esc didn't close the page back to SETTINGS (%s)" % _page)
	if not gfx_btn.text.contains("CUSTOM"):
		fails.append("the SETTINGS button doesn't say CUSTOM: " + gfx_btn.text)
	var want := Game.gfx_sel.duplicate()
	Game.gfx_sel = {}
	Game.quality = "retro"
	Game.load_settings()  # read back from the file
	for k in want:
		if Game.gfx_sel.get(k) != want[k]:
			fails.append("%s reloaded as %s, saved %s" % [k, Game.gfx_sel.get(k), want[k]])
	if Game.quality != "custom":
		fails.append("reloaded as %s, not CUSTOM" % Game.quality)
	# XINBA'S LIGHTING (XinbaLighting): off with nothing saved, set by each preset, the player's own choice kept after it
	DirAccess.remove_absolute(Game._settings_file)
	Game.load_settings()
	if XinbaLighting.saved():
		fails.append("Xinba's lighting is on with nothing saved")
	for q in Game.QUALITIES:
		Game.set_quality(q)
		var lit: bool = q in ["medium", "sharp", "native"]
		if XinbaLighting.saved() != lit or (XinbaLighting.can() and XinbaLighting.node().is_enabled() != lit):
			fails.append("%s: Xinba's lighting saved %s, not %s" % [q, XinbaLighting.saved(), lit])
		SettingsRows.row("xinba_light")["step"].call(1)
		if XinbaLighting.saved() == lit or (XinbaLighting.can() and XinbaLighting.node().is_enabled() == lit):
			fails.append("%s: its own row didn't change Xinba's lighting" % q)
		Game.set_gfx("gore", "minimal")
		if XinbaLighting.saved() == lit:
			fails.append("%s: another option changed Xinba's lighting" % q)
	print("GFX TEST menu: Xinba's lighting drawn too: %s" % XinbaLighting.can())
	print("GFX TEST menu: %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
	get_tree().quit()


func _gfx_key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().create_timer(0.12).timeout


## --menu-test=DIR:autoconfig[=verify|=cancel|=safe] (with --settings-file=<name>, --autoconfig-pass / -warm short): the
## main menu's AUTO-CONFIGURE GRAPHICS pressed, START, both passes flown (the menu comes back between runs:
## this test picks up where it was, _ac_phase), the results, then APPLY (saved: read back from the file);
## =verify presses RUN AGAIN TO VERIFY first (one more pass, the AFTER measured); =cancel presses Esc in pass 1
## (back to the menu, the settings the player's); =safe presses USE SAFE SETTINGS (--autoconfig-gpu=old: only offered
## there), nothing flown. Screenshots DIR/autoconfig_intro.png, autoconfig_results.png, autoconfig_details.png
## (the pass's banner: autoconfig_progress.png, FpsBench) in a windowed run. AUTOCONFIG FLOW PASS / FAIL.
static var _ac_phase := 0
static var _ac_before := {}
static var _ac_fails: Array = []


func _run_menu_autoconfig_test(out: String, mode: String) -> void:
	if not Game._settings_file.contains("test_settings_"):
		print("AUTOCONFIG FLOW FAIL (needs --settings-file=<name>: never the shared or the real settings)")
		get_tree().quit()
		return
	AutoConfig.shots_dir = out if DisplayServer.get_name() != "headless" else ""
	if mode == "cancel":
		AutoConfig.cancel_at = 3.0 if _ac_phase == 0 else -1.0
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(1.0).timeout
	if _ac_phase == 0:
		_ac_phase = 1
		DirAccess.remove_absolute(Game._settings_file)
		Game.load_settings()  # (the defaults: SHARP)
		_ac_before = Game.gfx_sel.duplicate()
		var b: Button = null
		for c in _pages["main"].get_children():
			if c is Button and c.text == "AUTO-CONFIGURE GRAPHICS":
				b = c
		if b == null:
			_ac_done(["no AUTO-CONFIGURE GRAPHICS button on the main menu"])
			return
		b.pressed.emit()
		await get_tree().create_timer(0.8).timeout
		if not ac_panel.visible or ac_panel.page != "intro":
			_ac_done(["the intro screen didn't open"])
			return
		_save_shot(out.path_join("autoconfig_intro.png"))
		if mode != "safe":
			print("TEST menu: AUTO-CONFIGURE intro, pressing START")
			ac_panel.buttons["start"].pressed.emit()
			return
		if not ac_panel.buttons.has("safe"):
			_ac_done(["no USE SAFE SETTINGS on the intro"])
			return
		print("TEST menu: AUTO-CONFIGURE intro, pressing USE SAFE SETTINGS")
		ac_panel.buttons["safe"].pressed.emit()
		await get_tree().create_timer(0.3).timeout
		_ac_check_own("on the safe settings (nothing applied yet)")
	# back from the passes
	if mode == "cancel":
		if AutoConfig.state != AutoConfig.IDLE or ac_panel.visible:
			_ac_fails.append("after Esc: state %d, results shown %s" % [AutoConfig.state, ac_panel.visible])
		_ac_check_own("after the cancel")
		_ac_done(_ac_fails)
		return
	if not ac_panel.visible or ac_panel.page != "results":
		_ac_done(["the results screen didn't open (state %d)" % AutoConfig.state])
		return
	if AutoConfig.result.get("keep", false):  # (short passes are noisy: the check can come out slower than pass 1)
		print("TEST menu: AUTO-CONFIGURE results: the player's own settings stay")
		ac_panel.buttons["keep"].pressed.emit()
		await get_tree().create_timer(0.3).timeout
		_ac_check_own("after KEEP")
		_ac_done(_ac_fails)
		return
	if _ac_phase == 1 and mode != "safe":
		var want_n := 1 if "--autoconfig-gpu=old" in OS.get_cmdline_user_args() else 2  # (POTATO at most: no second measuring flight)
		if AutoConfig.passes.size() != want_n:
			_ac_fails.append("%d passes flown, not %d" % [AutoConfig.passes.size(), want_n])
		var p1: Dictionary = AutoConfig.passes[0]["sel"] if not AutoConfig.passes.is_empty() else {}
		if p1.get("vsync") != "off" or p1.get("fps_cap") != "0":
			_ac_fails.append("pass 1 wasn't uncapped: %s %s" % [p1.get("vsync"), p1.get("fps_cap")])
		_ac_check_own("on the results (nothing applied yet)")
		var cf := ConfigFile.new()
		cf.load(Game._settings_file)
		if cf.has_section_key("graphics", "res") and String(cf.get_value("graphics", "res")) != String(_ac_before["res"]):
			_ac_fails.append("the settings file changed before APPLY")
		if mode == "verify":
			_ac_phase = 2
			print("TEST menu: AUTO-CONFIGURE results, pressing RUN AGAIN TO VERIFY")
			ac_panel.buttons["verify"].pressed.emit()
			return
	elif mode != "safe" and AutoConfig.verified.is_empty():
		_ac_fails.append("the verify pass came back without numbers")
	await get_tree().create_timer(0.5).timeout
	_save_shot(out.path_join("autoconfig_results.png"))
	ac_panel.buttons["details"].pressed.emit()
	await get_tree().create_timer(0.4).timeout
	_save_shot(out.path_join("autoconfig_details.png"))
	var want: Dictionary = AutoConfig.result["sel"]
	print("TEST menu: AUTO-CONFIGURE results (%d change(s)), pressing APPLY" % (AutoConfig.result["changes"] as Array).size())
	ac_panel.buttons["apply"].pressed.emit()
	await get_tree().create_timer(0.3).timeout
	if ac_panel.visible:
		_ac_fails.append("APPLY didn't close the results")
	for k in want:
		if Game.gfx_sel.get(k) != want[k]:
			_ac_fails.append("APPLY: %s is %s, picked %s" % [k, Game.gfx_sel.get(k), want[k]])
	if XinbaLighting.can():
		var lit := AutoConfig.light
		print("TEST menu: AUTO-CONFIGURE Xinba's lighting: %s at %s%s" % ["on" if lit else "off", AutoConfig.result["tier"], ", dropped by the check" if AutoConfig.light_cut else ""])
		if XinbaLighting.saved() != lit or XinbaLighting.node().is_enabled() != lit:
			_ac_fails.append("APPLY: Xinba's lighting saved %s, drawn %s, picked %s" % [XinbaLighting.saved(), XinbaLighting.node().is_enabled(), lit])
		if lit != (XinbaLighting.fits(String(AutoConfig.result["tier"])) and not AutoConfig.light_cut):
			_ac_fails.append("Xinba's lighting %s doesn't go with %s" % [lit, AutoConfig.result["tier"]])
	Game.gfx_sel = {}
	Game.load_settings()  # (read back from the file)
	for k in want:
		if Game.gfx_sel.get(k) != want[k]:
			_ac_fails.append("saved: %s reloaded as %s, picked %s" % [k, Game.gfx_sel.get(k), want[k]])
	for k in ["vsync", "fps_cap", "look", "window", "fov"]:
		if Game.gfx_sel.get(k) != _ac_before.get(k):
			_ac_fails.append("display / look knob %s changed: %s -> %s" % [k, _ac_before.get(k), Game.gfx_sel.get(k)])
	_ac_done(_ac_fails)


## The player's own settings in force (no trial left over).
func _ac_check_own(when: String) -> void:
	if Game.gfx_trial_on():
		_ac_fails.append("%s: a trial still on" % when)
	if XinbaLighting.can() and (XinbaLighting.saved() or XinbaLighting.node().is_enabled()):
		_ac_fails.append("%s: Xinba's lighting is on (the player's: off)" % when)
	for k in _ac_before:
		if Game.gfx_sel.get(k) != _ac_before[k]:
			_ac_fails.append("%s: %s is %s, the player's %s" % [when, k, Game.gfx_sel.get(k), _ac_before[k]])


func _ac_done(fails: Array) -> void:
	print("AUTOCONFIG FLOW %s %s" % ["PASS" if fails.is_empty() else "FAIL", "" if fails.is_empty() else str(fails)])
	get_tree().quit()
