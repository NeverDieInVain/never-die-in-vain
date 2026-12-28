class_name AiServiceTest
extends RefCounted
## tools/ai_service_test.sh (--menu-test=<dir>:aiservice=<port> --settings-file=<name>): the AI chat on a service other than
## OpenRouter (AiService), against a stand-in server on this PC (tools/ai_service_mock.py). The address checks, finding the
## models, each way a model can turn a request down, a wrong key, a redirect, the settings panel driven as a player would,
## and the lounge's own call. With a window: <dir>/ai_<service>.png, the panel on each service.
## Prints "AISERVICE: PASS" / "FAIL".

const KEY := "test-key-123"


static func run(menu: Control, dir: String, port: int) -> void:
	var fails: Array = []
	var ok := func(what: String, good: bool, detail := ""):
		print("AISERVICE %s  %s  %s" % ["ok  " if good else "FAIL", what, detail])
		if not good:
			fails.append(what)
	if not Game._settings_file.contains("test_settings_"):
		print("AISERVICE: FAIL (needs --settings-file=<name>: never the real settings)")
		return
	var base := "http://localhost:%d" % port
	var tree := menu.get_tree()
	await tree.create_timer(4.0).timeout  # (the menu's own start-up: its long frames ran out the first call's time)

	# the address
	for t in [["ollama", "localhost:11434", "http://localhost:11434"], ["ollama", "http://localhost:11434/v1/", "http://localhost:11434"],
			["ollama", "http://192.168.1.20:11434/api/chat", "http://192.168.1.20:11434"], ["other", "api.example.com/v1/", "https://api.example.com/v1"],
			["other", "https://api.example.com/v1/chat/completions", "https://api.example.com/v1"]]:
		var u := AiService.clean_url(t[0], t[1])
		ok.call("address %s" % t[1], u == t[2] and AiService.url_problem(u) == "", u)
	for t in ["http://api.example.com/v1", "http://10.evil.com/v1", "https://me:pw@example.com/v1", "https://example.com/v1?key=1", "ftp://example.com", "https://exa mple.com"]:
		ok.call("address refused: %s" % t, AiService.url_problem(t) != "", AiService.url_problem(t))

	# nothing set up: as before
	ok.call("OpenRouter is the default", AiService.is_openrouter() and CharChat.model() == CharChat.MODEL and AiShare.mode() == "off", AiShare.mode())

	# the models, and each way a model answers
	var ol := {"id": "ollama", "api": "ollama", "url": base + "/ol", "key": "", "model": ""}
	var oa := {"id": "other", "api": "openai", "url": base + "/oa/v1", "key": KEY, "model": ""}
	for c in [ol, oa]:
		var got := []
		AiService.find_models(menu, c, func(names: Array, msg: String): got.append_array([names, msg]))
		await _until(tree, func(): return got.size() > 0)
		ok.call("%s: models found" % c["id"], got.size() == 2 and got[0] == ["good", "inline", "newer", "nothink", "thinker"], str(got))
		for m in ["good", "nothink", "newer", "thinker", "inline"]:
			if m == "newer" and c == ol:
				continue
			var cm: Dictionary = c.duplicate()
			cm["model"] = m
			for turn in ["first", "again"]:  # (the second time straight to the form that worked)
				var r := await _ask(menu, cm)
				var t := String(r["text"])
				ok.call("%s / %s %s" % [c["id"], m, turn], t.begins_with("[happy]") and t.contains("auth=%s" % ("True" if c == oa else "False")) and (c == oa or t.contains("ctx=16384"))
					and t.contains("switch=%s" % ("True" if m in ["good", "inline"] else "False")) and t.contains("room=%d" % (2000 if m in ["newer", "thinker"] else 400)), t if t != "" else str(r))
	var no := oa.duplicate()
	no["model"] = "good"
	no["key"] = "wrong-key"
	ok.call("a wrong key", await _test(menu, no) == "INVALID: the service refused the key.")
	no["key"] = KEY
	no["model"] = "nobody"
	ok.call("no such model", (await _test(menu, no)).begins_with("Not found"), await _test(menu, no))
	no["model"] = "good"
	for red in ["/redir/v1", "/redir7/v1"]:
		no["url"] = base + red
		ok.call("a redirect isn't followed", (await _test(menu, no)).contains("final address"), await _test(menu, no))
	var off := ol.duplicate()
	off["url"] = "http://localhost:1"
	off["model"] = "good"
	var t0 := Time.get_ticks_msec()
	var said_off := await _test(menu, off)
	ok.call("Ollama not running: said within 5 s", said_off.contains("Is it running?") and Time.get_ticks_msec() - t0 < 5000, "%s  %.1f s" % [said_off, (Time.get_ticks_msec() - t0) / 1000.0])
	var http := HTTPRequest.new()
	menu.add_child(http)
	http.request("http://127.0.0.1:%d/stolen/count" % port)
	var a: Array = await http.request_completed
	ok.call("the key went nowhere else", a[3].get_string_from_utf8() == "{\"n\": 0}", a[3].get_string_from_utf8())

	# the panel, as a player would
	var p := AiKeyPanel.new()
	menu.add_child(p)
	p.open()
	ok.call("panel: opens on OpenRouter", p.svc == "openrouter" and p.key_row.visible and not p.url_row.visible and not p.model_row.visible)
	await _shot(p, dir, "openrouter")
	_pick(p, "ollama")
	ok.call("panel: Ollama's fields", p.url_edit.text == "http://localhost:11434" and not p.key_row.visible and p.model_row.visible)
	ok.call("panel: picking changes nothing yet", AiService.is_openrouter())
	p.url_edit.text = "localhost:%d/ol" % port
	p._save()
	ok.call("panel: no model, not saved", AiService.is_openrouter() and p.result.text == "Pick a model first.", p.result.text)
	p._find()
	await _until(tree, func(): return not p._testing)
	ok.call("panel: FIND MODELS", p.model_pick.item_count == 5 and p.model_edit.text == "good", p.result.text)
	p._test()
	await _until(tree, func(): return not p._testing)
	ok.call("panel: TEST", p.result.text.begins_with("OK: good answered"), p.result.text)
	await _shot(p, dir, "ollama")
	p._save()
	ok.call("panel: SAVE", AiService.id() == "ollama" and AiShare.mode() == "own" and CharChat.model() == "good" and AiShare.mode_label("own") == "AI: Ollama", p.info.text)
	CharChat.cycle_model(1)
	ok.call("AI CHAT MODEL steps through them", CharChat.model() == "inline" and CharChat.model_label() == "INLINE", CharChat.model())
	CharChat.cycle_model(-1)
	var said := []
	AiShare.request(menu, [{"role": "system", "content": "You are a pilot."}, {"role": "user", "content": "Hello."}], "chat", func(r: Dictionary): said.append(r))
	await _until(tree, func(): return said.size() > 0)
	ok.call("the lounge's own call", said.size() == 1 and String(said[0]["text"]).contains("msgs=2"), str(said))
	CharChat.relay(menu, [{"role": "user", "content": "Hello."}], 300, 0.4, func(r: Dictionary): said.append(r), true)
	await _until(tree, func(): return said.size() > 1)
	ok.call("a guest's call", said.size() == 2 and String(said[1]["text"]).contains("room=300"), str(said[-1]["text"]))

	_pick(p, "other")
	p.url_edit.text = base + "/oa/v1/chat/completions"
	p.key_edit.text = KEY
	p.model_edit.text = "good"
	p._test()
	await _until(tree, func(): return not p._testing)
	ok.call("panel, other: TEST", p.result.text.begins_with("OK: good answered"), p.result.text)
	await _shot(p, dir, "other")
	p._save()
	ok.call("panel, other: SAVE, the key masked", AiService.id() == "other" and AiService.config()["key"] == KEY and p.key_edit.text == "" and not p.info.text.contains(KEY), p.info.text)
	ok.call("the key is blanked out of reports", not Crash.redact("x %s y" % KEY).contains(KEY))
	p.url_edit.text = "https://elsewhere.example.com/v1"
	ok.call("a new address doesn't get the old key", p._cfg()["key"] == "")
	_pick(p, "openrouter")
	ok.call("nor does OpenRouter", p._cfg()["key"] == "", p.info.text)
	_pick(p, "ollama_cloud")
	ok.call("nor Ollama Cloud, whose address is fixed", p._cfg()["key"] == "" and p._cfg()["url"] == "https://ollama.com" and not p.url_row.visible)
	await _shot(p, dir, "ollama_cloud")
	_pick(p, "other")
	p._clear()
	ok.call("CLEAR", AiShare.mode() == "off" and AiService.config("other")["key"] == "" and AiService.config("other")["url"] == "", p.info.text)
	_pick(p, "openrouter")
	p._save()
	ok.call("back on OpenRouter", AiService.is_openrouter() and CharChat.model() == CharChat.MODEL)
	p.queue_free()
	print("AISERVICE: %s" % ("PASS" if fails.is_empty() else "FAIL %s" % [fails]))


static func _pick(p: AiKeyPanel, s: String) -> void:
	for i in AiService.LIST.size():
		if AiService.LIST[i]["id"] == s:
			p.svc_pick.item_selected.emit(i)


static func _ask(menu: Node, c: Dictionary) -> Dictionary:
	var got := []
	AiService.relay(menu, [{"role": "user", "content": "Hello."}], 400, 0.8, func(r: Dictionary): got.append(r), false, c)
	await _until(menu.get_tree(), func(): return got.size() > 0)
	return got[0] if got.size() > 0 else {"text": "", "error": "never answered"}


static func _test(menu: Node, c: Dictionary) -> String:
	var got := []
	AiService.test(menu, c, func(_good: bool, msg: String): got.append(msg))
	await _until(menu.get_tree(), func(): return got.size() > 0)
	return got[0] if got.size() > 0 else "never answered"


static func _until(tree: SceneTree, done: Callable) -> void:
	var t0 := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - t0 < 20000:
		await tree.process_frame


static func _shot(p: AiKeyPanel, dir: String, name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await p.get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(dir)
	p.get_viewport().get_texture().get_image().save_png(dir.path_join("ai_%s.png" % name))
