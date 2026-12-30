extends Node
## XINBA'S MOD, BUILT IN: his F8 board and all else of his that is drawn, driven with real key and mouse events, photographed. Windowed;
## through tools/xinba_board.sh, which gives each run a user:// folder of its own (his Xinba_*.cfg files have no test names). Jobs:
##   --xb-job=pages    every page and state of the board, English and Chinese
##   --xb-job=buy      buying, upgrading and equipping by mouse and keyboard, each checked on the account file
##   --xb-job=hangar   the hangar: locked machines, the scrolling list, pickers, decals, paint
##   --xb-job=sortie   the panels in a sortie, his map, the sunlight on and off (--xb-tsf=<machine>)
##   --xb-job=brief    the READY badge in the briefing room (hosts a session of its own)
##   --xb-job=fixes    his bugs fixed 2026-12-27 that need the drawn game: a new account, the board's keys over the hangar, painting the BMPT
##   --xb-job=saves    his save files and the account: read, saved, the switch off and on again
## Shots: --xb-out=<folder>. XBBOARD PASS / FAIL last.

var fails: Array = []
var out := "recordings/xinba_board"
var h: Node  # his research controller (Pilot.gd)
var b: Control  # his board
var ed: Control  # the hangar
var shots := 0


func _arg(n: String, dflt := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return dflt


func check(ok: bool, what: String) -> bool:
	print("XBBOARD %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)
	return ok


func _ready() -> void:
	if name != "XbBoard":
		var p = (get_script() as GDScript).new()
		p.name = "XbBoard"
		get_tree().root.add_child.call_deferred(p)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	out = _arg("xb-out", out)
	DirAccess.make_dir_recursive_absolute(out)
	print("XBBOARD user folder: ", OS.get_user_data_dir())
	if not check(OS.get_user_data_dir().contains("xb_sandbox"), "a user folder of its own (tools/xinba_board.sh)"):
		return _end()
	check(Pilots.ACCOUNT_FILE != "user://account.json", "a test account")
	await frames(3)
	var job := _arg("xb-job", "pages")
	await call("_job_" + job)
	check(_done, "the job ran to its end")  # (a script error drops out of it)
	_end()


var _done := false


func _end() -> void:
	print("XBBOARD %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit(0 if fails.is_empty() else 1)


# --- helpers ---

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func shot(nm: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(nm + ".png"))
	shots += 1
	print("XBBOARD shot ", nm)


func key(code: Key, alt := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		e.alt_pressed = alt
		Input.parse_input_event(e)
		await frames(2)


## A point of the root viewport's canvas, in the window's pixels (what a real mouse event carries).
func _px(p: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * p


func mouse(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = _px(p)
	m.global_position = m.position
	Input.parse_input_event(m)
	await frames(2)


func click(p: Vector2, btn := MOUSE_BUTTON_LEFT) -> void:
	await mouse(p)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = btn
		e.pressed = down
		e.factor = 1.0
		e.position = _px(p)
		e.global_position = e.position
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down and btn == MOUSE_BUTTON_LEFT else 0
		Input.parse_input_event(e)
		await frames(2)


func press(c: Control) -> void:
	await click(c.get_global_rect().get_center())


## One of the board's own buttons, by its name in Board.gd (hits).
func tap(id: String) -> bool:
	await frames(2)
	if not b.hits.has(id):
		return check(false, "the board has no button '%s' now (%s)" % [id, b.hits.keys()])
	await click(b.origin + (b.hits[id] as Rect2).get_center() * b.zoom)
	return true


func point(id: String) -> void:
	await frames(2)
	if b.hits.has(id):
		await mouse(b.origin + (b.hits[id] as Rect2).get_center() * b.zoom)


func disk() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(Pilots.ACCOUNT_FILE))


## An account as his mod writes it: `extra` laid over an English one with these balances and these of his nodes owned.
func account(sl: int, ge: int, owned: Array, extra := {}) -> void:
	var a := {"sorties": 3, "unlocks": {}, "research": {"bal": {"xb_sl": sl, "xb_ge": ge}}, "xinba_j8_tree": true,
		"xinba_400": {"version": 2, "en": true, "count": 0, "air_slots": {}, "gun_slots": {}, "gun_parts": {}, "parts": {}, "last": {}}}
	for id: String in owned:
		a["unlocks"]["tech:" + id] = {"at": 1, "from": "research"}
	(a["xinba_400"] as Dictionary).merge(extra, true)
	var f := FileAccess.open(Pilots.ACCOUNT_FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify(a))
	f.close()
	var me: Dictionary = Pilots.me
	Pilots.load_saves()
	Pilots.me = me


func all_nodes() -> Array:
	var ids: Array = []
	for t: String in Research.tree_ids():
		ids.append_array(Research.trees[t]["nodes"])
	if not ids.has("xb_tsf_bmpt"):  # (in the tree only once all the others are owned)
		ids.append("xb_tsf_bmpt")
	return ids


func restart() -> void:
	get_node("/root/Xinba").start()
	await frames(3)
	h = get_node_or_null("/root/Xinba/XinbaResearch")
	check(h != null and h.started and is_instance_valid(h.board), "his controller runs")
	b = h.board if h != null else null


func pilot(rank: String, cls: String) -> void:
	if not Pilots.has_pilot():
		Pilots.create("TEST PILOT", "TEST", Chibi.default_look())
	Pilots.me["rank"] = rank
	Pilots.me["class"] = cls


## F8, past the patch notes.
func board() -> void:
	await key(KEY_F8)
	if b.news_visible:
		await key(KEY_ENTER)
	check(b.expanded and not b.news_visible, "the board is open")


func to_menu() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")
	await wait(5.0)


func to_hangar() -> void:
	get_tree().current_scene._open_loadout()
	await wait(2.5)
	ed = get_tree().current_scene.loadout
	check(is_instance_valid(ed), "the hangar is open")


# --- the board's pages ---

func _job_pages() -> void:
	account(3000, 320, ["xb_tsf_j8f", "xb_gun_type82"], {"air_slots": {"j8": 3}, "parts": {"j8": {"speed": [2, 2], "armor": [1, 1]}},
		"last": {"token": "x", "kills": 14, "lasers": 1, "silver": 210, "silverTenths": 4, "gold": 7}, "silverTenths": 4, "count": 1})
	pilot("2ND LT.", "ROOKIE")
	await restart()
	await to_menu()
	await shot("a_badge_menu")
	await to_hangar()
	await shot("a_badge_hangar")
	# his ESC and Q / E on the board reach the hangar behind it first (scenes get keys before autoloads): so in his mod too
	await board()
	await tap("armory")
	var was: String = ed.tab
	await key(KEY_E)
	print("XBBOARD note  Q / E on the board with the hangar behind it: the hangar went %s -> %s" % [was, ed.tab])
	await key(KEY_F8)
	get_tree().current_scene._close_loadout()
	await frames(3)
	await _tour("en")
	await board()
	await tap("en")
	check(not h.account.data.en and disk()["xinba_400"]["en"] == false, "中文: chosen by its button, on the account file")
	await key(KEY_F8)
	await to_hangar()
	await shot("a_badge_hangar_zh")
	get_tree().current_scene._close_loadout()
	await _tour("zh")
	# everything owned, an ace
	account(90000, 9000, all_nodes(), {"en": _arg("xb-lang", "en") == "en"})
	pilot("CPT.", "ACE")
	await restart()
	await board()
	for i in 5:
		await tap("tab%d" % i)
		b._scroll_to(0)
		await shot("d_all_tab%d" % i)
		b._scroll_to(b._max_scroll())
		await shot("d_all_tab%d_end" % i)
	for k in ["f47", "su57_022", "j20", "su47e", "j36", "f22a", "a10k", "bmpt", "t94p3"]:
		await _show(k)
		await shot("d_%s" % k)
		if k == "bmpt" and b.hits.has("buy"):  # (offered once the other 48 are owned)
			check(Research.style_locked("bmpt"), "the BMPT is locked in the hangar till it's bought")
			await tap("buy")
			check(owned("xb_tsf_bmpt") and not Research.style_locked("bmpt"), "and bought by a click, 600 GE")
		await tap("parts")
		await shot("d_%s_parts" % k)
		if b.hits.keys().any(func(x): return String(x).begins_with("buy_")):
			var id: String = b.hits.keys().filter(func(x): return String(x).begins_with("buy_"))[0]
			await tap(id)
			await shot("d_%s_prompt" % k)
			await key(KEY_ESCAPE)
		await tap("parts")
	await tap("armory")
	for i in 4:
		await tap("weapon_tab/%d" % i)
		var nations: Array = b.DUAL_BRANCHES if i == 0 else [""]
		for n: String in nations:
			if n != "" and b.hits.has("nation/" + n):
				await tap("nation/" + n)
			await wait(0.6)
			for id: String in b._branch_list():
				await tap("gun/" + id)
				await wait(0.3)
				await shot("e_gun_%s" % id)
				if b.hits.has("gunfit"):
					await tap("gunfit")
					await shot("e_gun_%s_fit" % id)
					await tap("gunfit")
	for s in ["HE", "CAN", "AP"]:
		await tap("weapon_tab/0")
		await tap("shell/" + s)
		await shot("e_shell_" + s)
	await key(KEY_F8)
	_done = true


func _show(k: String) -> void:
	for i in 5:
		if k in b.bands[i]:
			await tap("tab%d" % i)
			b._scroll_to(float(b.MAP[i][b.bands[i].find(k)][1]) * 180.0 - 180.0)
			await tap("select/" + k)
			check(b.key == k, "%s chosen by a click" % k)


func _tour(lang: String) -> void:
	await key(KEY_F8)
	check(b.expanded, "F8 opens the board")
	if b.news_visible:
		await shot("b_%s_news" % lang)
		await key(KEY_ENTER)
	check(not b.news_visible, "ENTER goes on from the patch notes")
	for i in 5:
		await tap("tab%d" % i)
		b._scroll_to(0)
		await shot("c_%s_tab%d" % [lang, i])
		if b._max_scroll() > 0:
			b._scroll_to(b._max_scroll())
			await shot("c_%s_tab%d_end" % [lang, i])
	for k in ["j8", "j8f", "j9", "j10", "j20", "j36", "f15", "lavi"]:  # (starter, owned, affordable, too dear, by rank, classified, ours, by GE)
		await _show(k)
		await point("buy")
		await shot("c_%s_%s" % [lang, k])
	await _show("j8")
	await tap("parts")
	await shot("c_%s_parts" % lang)
	await key(KEY_ESCAPE)
	check(not b.parts, "ESC leaves the modifications")
	if b.hits.has("traits"):
		await tap("traits")
		await shot("c_%s_traits" % lang)
		await key(KEY_ESCAPE)
	await tap("premium")
	await shot("c_%s_premium" % lang)
	await key(KEY_ESCAPE)
	await tap("armory")
	for i in 4:
		await tap("weapon_tab/%d" % i)
		await wait(1.2)
		await shot("c_%s_guns%d" % [lang, i])
	await tap("melee")
	await point("blade/B14")
	await shot("c_%s_melee" % lang)
	await tap("guide")
	await shot("c_%s_guide" % lang)
	await key(KEY_END)
	await shot("c_%s_guide_end" % lang)
	await tap("lighting")
	await shot("c_%s_lighting" % lang)
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(not b.guide, "ESC, ESC leaves the guide")
	await key(KEY_F8)
	check(not b.expanded, "F8 closes the board")


# --- buying and equipping, by hand ---

func bal() -> Array:
	var d: Dictionary = disk()["research"]["bal"]
	return [int(d["xb_sl"]), int(d["xb_ge"])]


func owned(id: String) -> bool:
	return disk().get("unlocks", {}).has("tech:" + id)


func extra(k: String) -> Variant:
	return disk()["xinba_400"].get(k)


func cfg(file: String, sec: String, k: String) -> Variant:
	var c := ConfigFile.new()
	return c.get_value(sec, k, null) if c.load("user://" + file) == OK else null


func _job_buy() -> void:
	account(6000, 700, [])
	pilot("1ST LT.", "ROOKIE")
	await restart()
	await to_menu()
	await key(KEY_F8)
	check(b.news_visible, "the patch notes come first")
	await key(KEY_SPACE)
	check(cfg("Xinba_ResearchNews_400.cfg", "updates", "hidden_version") == "v4.1.7", "SPACE: not shown again, in Xinba_ResearchNews_400.cfg")
	await key(KEY_ENTER)
	await key(KEY_F8)
	await key(KEY_F8)
	check(b.expanded and not b.news_visible, "opened again: straight to the board")
	# machines
	await _show("j10")
	check(not b.hits.has("buy"), "J-10: no UNLOCK before the J-8F")
	await _show("j8f")
	await tap("buy")
	check(owned("xb_tsf_j8f") and bal() == [3750, 700], "J-8F bought by a click: 2250 SL: %s" % [bal()])
	await shot("buy_j8f")
	await _show("j9")
	await tap("buy")
	check(owned("xb_tsf_j9") and bal() == [500, 700], "J-9 bought: %s" % [bal()])
	await _show("j36")
	check(not b.hits.has("buy") and not b.hits.has("parts"), "？？？: nothing to press")
	await _show("j10")
	check(not b.hits.has("buy"), "J-10: 3500 SL, too dear")
	await _show("lavi")
	await tap("buy")
	check(owned("xb_tsf_lavi") and bal() == [500, 400], "Lavi bought with GE: %s" % [bal()])
	# modifications
	await _show("j9")
	await tap("parts")
	await tap("buy/speed")
	await tap("buy/armor")
	check(bal() == [500, 300] and int(extra("air_slots")["j9"]) == 2 and h.account.level("j9", "speed") == 1, "two modules on the J-9, 50 GE each: %s" % [bal()])
	await tap("remove/speed")
	check(h.account.level("j9", "speed") == 0 and int(extra("air_slots")["j9"]) == 2, "taken off, the slot kept")
	await tap("equip/turn")
	check(h.account.level("j9", "turn") == 1 and bal() == [500, 300], "another put in it for nothing")
	await shot("buy_j9_parts")
	await tap("parts")
	await tap("use")
	check(MechModel.style_default == "j9", "SELECT AIRCRAFT: the J-9")
	await tap("premium")
	await tap("unlock_confirm")
	check(int(extra("premium")) == 50 and bal() == [500, 100], "premium bought: %s" % [bal()])
	await shot("buy_premium")
	# guns, with the keys
	await tap("armory")
	await key(KEY_Q)
	await key(KEY_Q)
	check(b.ac.gun_defs[b.weapon].nation == "CN" or b.hits.has("nation/CN"), "Q: another nation: %s" % b.ac.gun_defs[b.weapon].nation)
	await tap("nation/CN")
	await tap("gun/type82")
	await tap("buy_gun")
	check(owned("xb_gun_type82") and bal() == [250, 100], "Type 82 bought: %s" % [bal()])
	await tap("gunfit")
	await tap("upgrade/buy/cadence")
	check(extra("gun_parts").get("type82") == ["cadence"] and bal() == [250, 50], "a feeder on it: %s" % [bal()])
	await shot("buy_type82_fit")
	await tap("gunfit")
	await tap("shell/HE")
	check(cfg("Xinba_Shell_400.cfg", "ammo", "mode") == "HE", "HE chosen, in Xinba_Shell_400.cfg")
	await key(KEY_RIGHT)
	check(b._weapon_tab() == 1, "RIGHT: the heavy guns")
	await key(KEY_DOWN)
	check(b.weapon == "amws21s", "DOWN: the next gun (%s)" % b.weapon)
	# swords
	await tap("melee")
	await tap("blade/B14")
	check(cfg("Xinba_Melee.cfg", "skin", "type79") == "B14", "Type 96 blade by a click, in Xinba_Melee.cfg")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(cfg("Xinba_Melee.cfg", "skin", "type79") == "B15", "the next by DOWN and ENTER")
	await shot("buy_melee")
	# the list's scroll bar and wheel
	await tap("airframes")
	await tap("tab0")
	var at: float = b.offset_y
	await click(b.origin + Vector2(400, 500) * b.zoom, MOUSE_BUTTON_WHEEL_DOWN)
	check(b.offset_y > at, "the wheel scrolls the tree")
	await key(KEY_END)
	check(is_equal_approx(b.offset_y, b._max_scroll()), "END: its foot")
	# lighting
	await tap("guide")
	await tap("lighting")
	await tap("lighting/ultra")
	check(cfg("xinba_light.cfg", "light", "profile") == "ultra", "lighting ULTRA, in xinba_light.cfg")
	await tap("lighting/off")
	check(not XinbaLighting.saved(), "lighting OFF, in the settings")
	await key(KEY_F7, true)
	check(XinbaLighting.saved() and cfg("xinba_light.cfg", "light", "profile") == "ultra", "ALT + F7: on again, ULTRA kept")
	await shot("buy_lighting")
	await key(KEY_F8)
	# the hangar: what was bought is offered, and fitted by clicks
	await to_hangar()
	await shot("buy_hangar")
	var names := _machines()
	print("XBBOARD hangar machines: ", names)
	check(names.has("j9") and names.has("lavi") and not names.has("j10"), "the hangar lists the J-9 and the Lavi, not the J-10")
	await press(ed._cards["hand_l"])
	await wait(1.0)
	await shot("buy_hangar_hand")
	var tile: Control = null
	for r: Dictionary in ed._gear._rows:
		if String(r["e"]["id"]).contains("type82"):
			tile = r["tile"]
	if check(tile != null, "the hand's picker has the Type 82: %s" % [ed._gear._rows.map(func(r): return r["e"]["id"])]):
		ed._gear._scroll.ensure_control_visible(tile)
		await frames(3)
		await press(tile)
		await wait(1.0)
		check(LoadoutEditor.hand_item(ed.liv, 0) == "gun:type82", "fitted by a click: %s" % LoadoutEditor.hand_item(ed.liv, 0))
		check(LoadoutEditor.hand_item(Pilots.livery(), 0) == "gun:type82", "and saved on the pilot")
	await shot("buy_hangar_type82")
	get_tree().current_scene._close_loadout()
	# the five special upgrades
	account(100, 1000, all_nodes())
	pilot("CPT.", "ACE")
	await restart()
	await board()
	var ge := 1000
	for s: Array in [["j20", "buy_j20_blades", "j20_blades"], ["su47e", "buy_cocoon", "cocoon_su47e"], ["j36", "buy_speed", "j36_speed"], ["su57_022", "buy_foil", "t50_foil"], ["f47", "buy_formation", "f47_formation"]]:
		await _show(s[0])
		await tap("parts")
		await tap(s[1])
		await tap("unlock_confirm")
		ge -= 200
		check(extra(s[2]) == true and bal()[1] == ge, "%s: %s bought for 200 GE: %s" % [s[0], s[2], bal()])
		await shot("buy_" + s[2])
		if s[0] != "f47":
			await tap("parts")
	await tap("unfit_formation")
	check(extra("f47_formation_fit") == false, "the F-47's datalink taken off")
	await tap("fit_formation")
	check(extra("f47_formation_fit") == true and bal()[1] == 0, "and on again, free")
	await tap("parts")
	await tap("armory")
	await tap("weapon_tab/1")
	await tap("gun/mk57")
	await tap("gunfit")
	await tap("mk57/bore/2")
	await tap("mk57/charge/add")
	print("XBBOARD Mk.57 on the account: ", extra("mk57_loadout"))
	check(extra("mk57_loadout") != null, "Mk.57's calibre and charge on the account")
	await shot("buy_mk57")
	_done = true


func _machines() -> Array:
	return h.gates.map(func(r): return r.get_ref()).filter(func(n): return is_instance_valid(n) and n is Button and n.is_visible_in_tree() and n.has_meta("research_key")).map(func(n): return String(n.get_meta("research_key")))


# --- the hangar ---

func chip(k: String) -> Button:
	for r in h.gates:
		var n = r.get_ref()
		if is_instance_valid(n) and n is Button and n.is_visible_in_tree() and n.get_meta("research_key", "") == k:
			return n
	return null


func fly(k: String) -> void:
	var c := chip(k)
	if not check(c != null, "%s is in the hangar's list" % k):
		return
	var sc := c.get_parent().get_parent() as ScrollContainer
	if sc != null:
		sc.ensure_control_visible(c)
		await frames(3)
	await press(c)
	await wait(1.8)
	check(ed.mech.style_id() == k, "%s picked by a click: the hangar shows %s" % [k, ed.mech.style_id()])


func tab(t: String) -> void:
	ed._show_tab(t)
	await wait(0.8)


## The middle of the machine on the screen.
func body() -> Vector2:
	return get_viewport().get_visible_rect().size * Vector2(0.5, 0.75)  # (the BMPT: low)


func _job_hangar() -> void:
	account(500, 500, all_nodes(), {"en": _arg("xb-lang", "en") == "en"})
	pilot("CPT.", "ACE")
	await restart()
	await to_menu()
	await to_hangar()
	var n := _machines().size()
	print("XBBOARD hangar machines: %d %s" % [n, _machines()])
	check(n == 50, "all 50 machines are listed: %d" % n)
	var sc := chip("f4").get_parent().get_parent() as ScrollContainer
	check(sc != null and sc.size.y < 200, "in his scrolling list: %s" % (sc.size if sc != null else "none"))
	await shot("h_list")
	await click(sc.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await click(sc.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	check(sc.scroll_vertical > 0, "the wheel scrolls it: %d" % sc.scroll_vertical)
	for k in ["j20", "f14", "t94p3", "su30t4", "bmpt", "f47", "a10c", "su47e", "yf23", "f15actv"]:
		await fly(k)
		await shot("h_%s" % k)
		if k == "j20" and ed._cards.has("rack"):
			await press(ed._cards["rack"])
			await wait(1.0)
			await shot("h_rack_picker")
			var got := false
			for r: Dictionary in ed._gear._rows:
				if String(r["e"]["id"]) == "mltms18":
					await press(r["tile"])
					got = true
					break
			await wait(1.5)
			check(got and ed.liv["rack"] == "mltms18", "MLTMS-18 on the shoulders by a click: %s" % ed.liv.get("rack"))
			await shot("h_j20_mltms18")
			ed._pick_rack("none")
			await wait(1.0)
		if k == "t94p3" or k == "f14":
			for s: String in ed._cards:
				print("XBBOARD %s slot %s" % [k, s])
			for s: String in ["aux_l", "aux_r"]:
				if ed._cards.has(s):
					await press(ed._cards[s])
					await wait(1.0)
					await shot("h_%s_%s_picker" % [k, s])
					await key(KEY_ESCAPE)
					break
	for t in ["paint", "advanced", "decals"]:
		await fly_quiet("j20")
		await tab(t)
		await shot("h_tab_%s_j20" % t)
	# his own decals and part paint: the BMPT (the only machine this game doesn't take natively)
	await tab("loadout")
	await fly("bmpt")
	check(ed.dec.get_script().resource_path.ends_with("xinba/research/MarkEditor.gd"), "the decal editor is his")
	await tab("decals")
	ed.dec.take_brush(TsfDecals.builtin()[2])
	for off: Vector2 in [Vector2.ZERO, Vector2(60, 40), Vector2(-60, 60), Vector2(0, -60)]:
		if cfg("Xinba_Marks_400.cfg", "marks", "bmpt") != null:
			break
		await click(body() + off)
		await wait(0.9)
	await wait(1.0)
	var marks = cfg("Xinba_Marks_400.cfg", "marks", "bmpt")
	check(marks is Array and marks.size() == 1, "a decal put on the BMPT by a click, in Xinba_Marks_400.cfg: %s" % [marks])
	await shot("h_bmpt_decal")
	await tab("advanced")
	check(ed.adv.get_script() != load("res://scripts/paint_editor.gd"), "the ADVANCED tab's editor is his Workshop")
	for off: Vector2 in [Vector2.ZERO, Vector2(60, 40), Vector2(-60, 60), Vector2(0, -60)]:
		if cfg("Xinba_PartPaint_400.cfg", "hulls", "bmpt") != null:
			break
		await click(body() + off)
		await wait(0.5)
	var pp = cfg("Xinba_PartPaint_400.cfg", "hulls", "bmpt")
	check(pp != null, "the BMPT painted by a click: %s" % [pp])
	await shot("h_bmpt_paint")
	# original paint: the board's button, over the open hangar
	await tab("loadout")
	await fly("j20" if h.original_paint.PAINT.has("j20") else "su27")
	await fly("su27")
	await tab("paint")
	ed._apply(ed.liv.merged({"main": "#cc3344", "pattern": "solid"}, true))
	await wait(1.0)
	await shot("h_su27_own_red")
	await board()
	await _show("su27")
	await tap("original")
	check(cfg("Xinba_OriginalPaint_400.cfg", "committed", "su27") == true, "ORIGINAL PAINT for the Su-27, in Xinba_OriginalPaint_400.cfg")
	await shot("h_su27_board")
	await key(KEY_F8)
	await wait(0.8)
	check(ed.liv["main"] == "#" + h.original_paint.PAINT["su27"]["lt"], "the machine wears it: %s" % ed.liv["main"])
	await shot("h_su27_original")
	# read again after a restart
	get_tree().current_scene._close_loadout()
	await frames(5)
	await restart()
	check(h.hulls.saved("bmpt").size() == 1 and h.original_paint.active("su27"), "after a restart: the decal and the original colours are read back")
	MechModel.style_default = "bmpt"
	await to_hangar()
	await shot("h_bmpt_after_restart")
	_done = true


func _job_fixes() -> void:
	DirAccess.remove_absolute(Pilots.ACCOUNT_FILE)  # (a brand-new player: no account, nothing unlocked)
	Pilots.account = {}
	Pilots.load_saves()
	pilot("CPT.", "ACE")
	await restart()
	check(h.account.issue == "" and not h.account.read_only, "a new account: his research side is up ('%s')" % h.account.issue)
	await to_menu()
	await to_hangar()
	await board()
	check(h.account.data.en, "in English, as the game is")
	await shot("x_new_account")
	var was: String = ed.tab
	await key(KEY_E)
	await key(KEY_E)
	check(b.expanded and ed.tab == was, "E on the board leaves the hangar's tab: %s -> %s" % [was, ed.tab])
	await key(KEY_ESCAPE)
	await wait(0.5)
	check(is_instance_valid(ed) and get_tree().current_scene.loadout == ed and ed.is_visible_in_tree(), "ESC on the board leaves the hangar open")
	if b.expanded:
		await key(KEY_F8)
	check(not b.expanded, "and the board is closed")
	await key(KEY_E)
	await wait(0.5)
	check(ed.tab != was, "closed, E turns the hangar's tab again: %s -> %s" % [was, ed.tab])
	get_tree().current_scene._close_loadout()
	account(500, 500, all_nodes())
	await restart()
	await to_hangar()
	await fly("bmpt")
	await tab("advanced")
	for off: Vector2 in [Vector2.ZERO, Vector2(60, 40), Vector2(-60, 60), Vector2(0, -60)]:
		if cfg("Xinba_PartPaint_400.cfg", "hulls", "bmpt") != null:
			break
		await click(body() + off)
		await wait(0.5)
	var pp = cfg("Xinba_PartPaint_400.cfg", "hulls", "bmpt")
	check(pp != null, "the BMPT painted by a click: %s" % [pp])
	await shot("x_bmpt_paint")
	await mouse(Vector2(1500, 700))  # (off the hull: the paint itself)
	await wait(0.5)
	await shot("x_bmpt_painted")
	_done = true


func fly_quiet(k: String) -> void:
	if ed.mech.style_id() != k:
		await tab("loadout")
		await fly(k)


# --- in a sortie ---

func _job_sortie() -> void:
	var tsf := _arg("xb-tsf", "su47e")
	account(500, 500, all_nodes(), {"en": _arg("xb-lang", "en") == "en"})
	pilot("CPT.", "ACE")
	await restart()
	MechModel.style_default = tsf
	get_tree().change_scene_to_file("res://main.tscn")
	var m: Node = null
	for i in 240:
		await wait(0.5)
		m = get_tree().current_scene
		if m != null and m.has_method("my_tsf") and m.is_node_ready() and is_instance_valid(m.get("player")) and is_instance_valid(h.wing_panel) and h.wing_panel.visible:
			break
	if not check(is_instance_valid(h.wing_panel), "his wing panel is on the HUD"):
		return
	var wp = h.wing_panel
	for i in 40:  # (past the walk to the machine)
		await key(KEY_SPACE)
		await wait(0.7)
		if wp.visible and i > 3:
			break
	await wait(float(_arg("xb-secs", "6")))
	print("XBBOARD wing panel: shown %s, slots %s, labels %s" % [wp.visible, wp.order, wp.labels])
	check(wp.visible and wp.labels.size() > 0, "the wing panel shows each machine's name")
	var li := get_node_or_null("/root/XinbaLight")
	XinbaLighting.choose(true)  # (off with nothing saved)
	await wait(1.0)
	check(li != null and li.is_supported() and li.applied, "his sunlight is on (%s)" % (li.profile if li != null else "none"))
	await shot("s_light_on")
	for p in ["soft", "ultra"]:
		li.set_profile(p)
		await wait(1.5)
		await shot("s_light_" + p)
	await key(KEY_F7, true)
	check(not li.is_enabled(), "ALT + F7: off")
	await wait(1.0)
	await shot("s_light_off")
	await key(KEY_F7, true)
	check(li.is_enabled(), "ALT + F7: on")
	# his map
	var ev := InputMap.action_get_events("tactical_map")
	print("XBBOARD map keys: ", ev.map(func(e): return e.as_text()))
	var e := (ev[0] as InputEvent).duplicate() as InputEvent
	e.set("pressed", true)
	Input.parse_input_event(e)
	await wait(1.2)
	check(h.get_node("TacInput").is_open(), "the map opens on its key")
	await mouse(get_viewport().get_visible_rect().size * 0.5)
	await shot("s_map")
	var u := e.duplicate() as InputEvent
	u.set("pressed", false)
	Input.parse_input_event(u)
	await wait(0.5)
	check(not h.get_node("TacInput").is_open(), "and shuts when it's let go")
	await shot("s_hud")
	_done = true


# --- the briefing room's READY badge (a session hosted here, nobody else in it) ---

func _job_brief() -> void:
	account(500, 500, all_nodes())
	pilot("CPT.", "ACE")
	await restart()
	Net.port = 7947
	check(Net.host("HOSTY", false) == OK, "a session of our own on port 7947")
	get_tree().change_scene_to_file("res://scenes/chibi_lobby.tscn")
	await wait(6.0)
	var lobby = get_tree().current_scene
	var badge = lobby.get_node_or_null("XBBriefReady")
	check(badge != null, "his badges are in the lobby")
	lobby.board.view("hunt_laser_horde")
	lobby.board.host_prime(true)
	if lobby.has_method("_close_panel"):
		lobby._close_panel()
	await wait(1.0)
	var si: int = lobby.free_seat(["briefing_v2"])
	lobby.her.position = (lobby._seats[si][0] as Vector3) + Vector3(0, 0, 0.3)
	lobby.her.position.y = 0.0
	lobby._sit_toggle()
	await wait(3.0)
	print("XBBOARD lobby: phase %s, seated %s, primed %s" % [lobby.flow.phase, lobby.flow_me_seated(), lobby.flow.primed])
	check(badge.shown.is_empty(), "no badge before R")
	await key(KEY_R)
	await wait(0.6)
	check(badge.shown.size() == 1, "R: READY over our own pilot: %s" % [badge.shown])
	await shot("brief_ready_en")
	h.account.data.en = false
	await wait(0.3)
	await shot("brief_ready_zh")
	Net.leave()
	_done = true


# --- his save files, as his mod leaves them ---

const FILES := {
	"Xinba_Marks_400.cfg": "[marks]\n\nbmpt=[{\n\"at\": [0.0, 0.5, -2.0],\n\"d\": \"star\",\n\"n\": [0.0, 1.0, 0.0],\n\"p\": \"hips\",\n\"r\": 0.0,\n\"s\": 1.0\n}]\nj20=[]\n",
	"Xinba_Melee.cfg": "[skin]\n\ntype79=\"B14\"\n",
	"Xinba_OriginalPaint_400.cfg": "[original]\n\nj20=false\nsu27=true\n\n[committed]\n\nj20=false\nsu27=true\n",
	"Xinba_PartPaint_400.cfg": "[hulls]\n\nbmpt={\n\"areas\": [{\n\"at\": [0.0, 0.0, 0.0],\n\"c\": 2,\n\"k\": \"lt\",\n\"p\": \"hull0\",\n\"z\": \"part\"\n}],\n\"colors\": [\"d8dce6\", \"2a3a5a\", \"b8332e\", \"b4281f\", \"e0a020\", \"2a5fd0\", \"f0f0f0\", \"202020\"]\n}\n",
	"Xinba_Pods_400.cfg": "[j20]\n\nl=\"phenix\"\nr=\"pod16\"\nopen_l=true\n",
	"Xinba_Quad_400.cfg": "[t94p3]\n\nleft=\"type82\"\nright=\"amws21\"\n",
	"Xinba_ResearchNews_400.cfg": "[updates]\n\nhidden_version=\"v4.1.7\"\n",
	"Xinba_Shell_400.cfg": "[ammo]\n\nmode=\"CAN\"\n",
	"xinba_light.cfg": "[light]\n\nenabled=false\nprofile=\"soft\"\n",
}


func whole(file: String) -> Dictionary:
	var c := ConfigFile.new()
	var out := {}
	if c.load("user://" + file) == OK:
		for sec in c.get_sections():
			for k in c.get_section_keys(sec):
				out[sec + "/" + k] = c.get_value(sec, k)
	return out


func _job_saves() -> void:
	account(777, 88, all_nodes(), {"en": true, "air_slots": {"j20": 5}, "premium": 12, "xb_unknown_key": [1, 2],
			"gun_slots": {"j11ac": 2}, "gun_parts": {"j11ac": ["magazine", "cadence"]}})  # (a 4.1.6 account: magazines were an upgrade of one gun)
	var d := disk()
	d["someone_elses_key"] = {"a": 1}
	d["xinba_j8_tree"] = true
	_put(d)
	pilot("CPT.", "ACE")
	for f: String in FILES:
		var w := FileAccess.open("user://" + f, FileAccess.WRITE)
		w.store_string(FILES[f])
		w.close()
	var PG = load("res://scripts/pilot_gen.gd")
	var seed_key := str(PG.roster().get("seed", 0))
	var wing := {seed_key + "/w1": {"frame": "j20", "gun": "type82", "rack": "bare"}, "999/w2": {"frame": "su27", "gun": "type87v3", "rack": "t87"}}
	var wf := FileAccess.open("user://Xinba_WingFit_0711.json", FileAccess.WRITE)
	wf.store_string(JSON.stringify(wing))
	wf.close()
	var before := {}
	for f: String in FILES:
		before[f] = whole(f)
		check(not before[f].is_empty(), "%s: the seed parses" % f)
	var acc0 := disk()
	var lit := get_node_or_null("/root/XinbaLight")  # (it sits on the root, so restart() leaves it: a new start of the game reads its file again)
	if lit != null:
		get_tree().root.remove_child(lit)
		lit.free()
	await restart()
	# read
	check(h.hulls.saved("bmpt").size() == 1, "Marks: read")
	check(h.blades.selected == "B14", "Melee: read")
	var ac = h.account
	check(ac.data.gun_parts.get("j11ac") == ["cadence"] and ac.data.get("legacy_magazine_fits", {}).get("j11ac") == ["magazine", "cadence"] and ac.carry_level() == 0,
			"a 4.1.6 magazine upgrade: set aside and kept, the rest stays: %s" % [ac.data.gun_parts])
	check(int(ac.data.gun_slots.get("j11ac", 0)) == 2 and bal() == [777, 88], "its slots and the money as they were")
	check(h.original_paint.active("su27") and not h.original_paint.active("j20"), "OriginalPaint: read, on and off")
	check(h.detail_paint.data("bmpt").get("areas", []).size() == 1, "PartPaint: read")
	var pods = h.rack_ui.pods
	print("XBBOARD note  Pods: his 4.1.6 never loads this file (Shoulder.gd): %s" % [pods.cfg.get_sections()])
	check(h.quad.config.get_value("t94p3", "left", "") == "type82", "Quad: read")
	check(h.ammunition.mode == "CAN", "Shell: read")
	var li := get_node_or_null("/root/XinbaLight")
	check(li != null and not li.is_enabled() and li.profile == "soft", "light: read, off and SOFT")
	check(h.get_node("WingFit").choices == wing, "WingFit: read")
	# one change to each file: the rest of it is kept
	h.hulls.put("su27", [])
	h.original_paint.prefs.set_value("carry", "zz", 1)
	h.original_paint.prefs.save("user://Xinba_OriginalPaint_400.cfg")
	h.quad.config.set_value("f14", "left", "bare")
	h.quad.config.save("user://Xinba_Quad_400.cfg")
	li.set_profile("ultra")
	await frames(10)
	for f: String in FILES:
		var now := whole(f)
		var lost: Array = before[f].keys().filter(func(k): return f != "xinba_light.cfg" and (not now.has(k) or now[k] != before[f][k]))
		check(lost.is_empty(), "%s: nothing lost by a save %s" % [f, lost])
	# account: through load, a purchase and a save, then the switch off and on
	await to_menu()
	await key(KEY_F8)
	check(b.expanded and b.news_hidden and not b.news_visible, "ResearchNews: read, the notes stay hidden")
	await _show("su27")
	await tap("parts")
	await tap("buy/speed")
	await key(KEY_F8)
	_same(acc0, disk(), "after buying a module")
	check(bal() == [777, 38], "50 GE spent: %s" % [bal()])
	var acc1 := disk()
	XinbaContent._on = 0
	get_node("/root/Xinba").start()
	check(get_node("/root/Xinba").get_child_count() == 0, "switch off: none of his controllers")
	Pilots.load_saves()
	Pilots.save_account()
	await frames(5)
	_same(acc1, disk(), "switch off, loaded and saved")
	XinbaContent._on = 1
	await restart()
	_same(acc1, disk(), "switch on again")
	check(bal() == [777, 38] and h.account.level("su27", "speed") == 1 and int(extra("air_slots")["j20"]) == 5 and int(extra("premium")) == 12, "his progress is there: %s" % [bal()])
	_done = true


func _put(d: Dictionary) -> void:
	var w := FileAccess.open(Pilots.ACCOUNT_FILE, FileAccess.WRITE)
	w.store_string(JSON.stringify(d))
	w.close()
	Pilots.load_saves()


## Every unlock, balance key, his own keys and anyone else's: still there.
func _same(was: Dictionary, now: Dictionary, when: String) -> void:
	var lost := was.keys().filter(func(k): return not now.has(k))
	lost += was["unlocks"].keys().filter(func(k): return not now.get("unlocks", {}).has(k))
	lost += was["research"]["bal"].keys().filter(func(k): return not now["research"]["bal"].has(k))
	lost += was["xinba_400"].keys().filter(func(k): return not now.get("xinba_400", {}).has(k))
	check(lost.is_empty(), "account, %s: nothing lost %s" % [when, lost])
