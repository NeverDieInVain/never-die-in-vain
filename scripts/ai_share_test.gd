class_name AiShareTest
extends RefCounted
## Two-process test of AI chat sharing (AiShare), tools/ai_share_test.sh:
##   -- --lounge-test-aishare=<host|client>:DIR [--aishare-real]   (test saves and settings)
## The host shares (cap 4 per guest, 3 a minute) and answers with "(host relay mock)" lines
## (--chat-relay-mock --chat-nokey: no HTTP, no key). The client has no key (--chat-nokey) and:
##   1. sees the host's relay ON and its chat window says "AI: host's key"; a question through the
##      window comes back relayed; closing the window sends the memory summary through the relay too;
##   2. a malformed request (a bad role, an oversized line) is refused "bad" (not counted);
##   3. the 3-a-minute rate limit refuses the next one ("rate");
##   4. (the host raises the rate) the 4th is answered, the 5th, through the window, is refused
##      ("cap"): the window shows the COMMS note and a canned line;
##   5. the host turns sharing OFF: the window says "AI: offline", canned lines; a direct request
##      is refused "off";
##   6. the host turns sharing back ON, the client saves its own (fake) key: "AI: your key", and its
##      question is answered by its own key's path (CharChat.relay's mock), not the host's.
## Each question carries a marker word the host's log must never contain (the guest's privacy).
## --aishare-real: the host relays with its real key (the environment's); one question, a real answer.

const MARK := "ZEBRAMARK"


static func steps(L, role: String) -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var real := "--aishare-real" in OS.get_cmdline_user_args()
	Net.port = L._test_port(7795)
	if role == "host":
		at.call(0.3, func():
			AiShare.set_limits(4, 3)
			AiShare.set_sharing(true)
			Net.host("HOSTY"); L._close_panel(); Pilots.create("HOSTY", "HOST", Chibi.default_look()); L._enter()
			print("AISHARE host: hosting, sharing %s, key %s, mock %s" % [AiShare.sharing(), AiShare.own_key() != "", AiShare.mock()]))
		if real:
			at.call(40.0, func(): print("AISHARE host: done (%s)" % AiShare.counter_text()); L.get_tree().quit())
			return s
		at.call(18.0, func():  # the client has hit the rate limit by now
			AiShare.set_limits(4, 30)
			print("AISHARE host: rate raised (%s)" % AiShare.counter_text()))
		at.call(10.0, func():
			AiShare.set_sharing(false)
			print("AISHARE host: sharing OFF (%s)" % AiShare.counter_text()))
		at.call(8.0, func():
			AiShare.set_sharing(true)
			print("AISHARE host: sharing ON again (%s)" % AiShare.counter_text()))
		at.call(14.0, func():
			print("AISHARE host: done (%s)" % AiShare.counter_text())
			var ok := AiShare.relayed == 4 and AiShare.refused >= 5
			print("AISHARE host: %s" % ("PASS" if ok else "FAIL (expected 4 relayed, 5+ refused)"))
			L.get_tree().quit())
		return s
	# --- the client ---
	var ok := {}
	var box := {}
	var check := func(name: String, cond: bool, detail := ""):
		ok[name] = cond
		print("AISHARE client: %s %s%s" % [name, "PASS" if cond else "FAIL", ("  (" + detail + ")") if detail != "" else ""])
	var direct := func(name: String, messages: Array, want: String):  # a request straight to the host
		AiShare.ask_host(messages, "chat", func(r: Dictionary):
			var got := String(r.get("error", ""))
			check.call(name, got == want and (want != "" or String(r.get("text", "")).contains("host relay mock")), "error '%s', %d chars" % [got, String(r.get("text", "")).length()]))
	var q := func(text: String) -> Array:
		return [{"role": "system", "content": "You are a test."}, {"role": "user", "content": text + " " + MARK}]
	var ask := func(text: String):  # through the chat window, as a player would
		var c: CharChat = box.get("c")
		box["reply"] = ""
		CharChat._last_send = -100.0
		c.submit(text + " " + MARK)
	at.call(0.3, func(): Net.join("127.0.0.1", "CLIENTO"))
	at.call(2.5, func():
		L._close_panel(); Pilots.create("CLIENTO", "CLIENT", Chibi.default_look()); L._enter())
	at.call(1.5, func():
		check.call("host_on", AiShare.host_on and AiShare.mode() == "host", "mode %s, left %d" % [AiShare.mode(), AiShare.host_left])
		var c: CharChat = L._open_char_chat("kurenai", "", L.officer)
		box["c"] = c
		c.reply_done.connect(func(text: String): box["reply"] = text)
		check.call("status_host", c._status.text.begins_with("AI: host's key"), c._status.text)
		ask.call("How are you holding up?"))
	if real:
		at.call(20.0, func():
			var rep := String(box.get("reply", ""))
			check.call("real_reply", rep != "" and not rep.contains("mock") and not (CharChat.REFUSALS.values().has(rep)), "%d chars" % rep.length())
			print("AISHARE client real reply: %s" % rep)
			# The key panel's TEST: the real key (from the environment, read here only) OK, a made-up one INVALID.
			var env := OS.get_environment(CharChat.KEY_ENV).strip_edges()
			Crash.add_secret(env)
			AiShare.test_key(L, env, func(good: bool, msg: String):
				check.call("test_real_key", good, msg)
				AiShare.test_key(L, "sk-or-v1-" + "0".repeat(64), func(good2: bool, msg2: String):
					check.call("test_bad_key", not good2 and msg2.begins_with("INVALID"), msg2)
					_finish(L, ok))))
		return s
	at.call(3.0, func():
		check.call("relayed_reply", String(box["reply"]).contains("host relay mock"), String(box["reply"]))
		L._close_panel())  # (the memory summary: a "memo" request through the relay)
	at.call(2.0, func():
		var mem: Dictionary = CharMemory.load_mem("kurenai")
		var last := String((mem.get("events", []) as Array).back()) if not (mem.get("events", []) as Array).is_empty() else ""
		check.call("memo_relayed", last.contains("host relay mock"), last)
		direct.call("bad_role", [{"role": "tool", "content": "x"}, {"role": "user", "content": "hi"}], "bad"))
	at.call(1.0, func(): direct.call("bad_size", q.call("x".repeat(AiShare.MAX_LINE + 1)), "bad"))
	at.call(1.0, func(): direct.call("third_ok", q.call("Third."), ""))
	at.call(1.0, func(): direct.call("rate_limited", q.call("Fourth, too soon."), "rate"))
	# (the host raises the rate at ~21 s)
	at.call(6.5, func():
		box["c"] = L._open_char_chat("kurenai", "", L.officer)
		(box["c"] as CharChat).reply_done.connect(func(text: String): box["reply"] = text)
		ask.call("What's the plan for tomorrow?"))
	at.call(3.0, func():
		check.call("fourth_ok", String(box["reply"]).contains("host relay mock"), String(box["reply"]))
		ask.call("And after that?"))
	at.call(3.0, func():
		var c: CharChat = box["c"]
		check.call("cap_refused", not String(box["reply"]).contains("mock") and String(box["reply"]) != "" and c._me_text.text.contains("allowance"), "reply '%s', box '%s'" % [box["reply"], c._me_text.text])
		check.call("cap_left_zero", AiShare.host_left == 0 and AiShare.mode() == "off", "left %d, mode %s" % [AiShare.host_left, AiShare.mode()])
		direct.call("cap_host", q.call("Past the cap, straight to the host."), "cap"))  # (the host's own check, not just the guest's)
	# (the host turns sharing off at ~31 s)
	at.call(5.0, func():
		var c: CharChat = box["c"]
		check.call("off_state", not AiShare.host_on and AiShare.mode() == "off")
		ask.call("Are you there?"))
	at.call(1.5, func():
		var c: CharChat = box["c"]
		check.call("off_canned", String(box["reply"]) != "" and not String(box["reply"]).contains("mock") and c._status.text.begins_with("AI: offline")
			and c._me_text.text.contains("stopped sharing"), "%s / box '%s'" % [c._status.text, c._me_text.text])
		direct.call("off_refused", q.call("Direct while off."), "off"))
	# (the host turns sharing back on at ~39 s)
	at.call(4.0, func():
		# (waits for the host's ON, up to 8 s: the two processes boot at different speeds, so a fixed time raced it)
		var t0 := Time.get_ticks_msec()
		while not AiShare.host_on and Time.get_ticks_msec() - t0 < 8000:
			await L.get_tree().create_timer(0.25).timeout
		check.call("on_again", AiShare.host_on, "left %d, waited %.1f s" % [AiShare.host_left, (Time.get_ticks_msec() - t0) / 1000.0])
		L._close_panel()
		var fake: String = "sk-or-v1-" + "0123456789abcdef".repeat(4)  # (a fake key: --chat-relay-mock, no HTTP)
		var kp := AiKeyPanel.new()  # SETTINGS > AI CHAT, as a player would: paste, SAVE
		L.ui.add_child(kp)
		kp.open()
		kp.key_edit.text = fake
		kp._save()
		check.call("panel_saved", AiShare.saved_key() and kp.key_edit.text == "" and kp.info.text.contains(AiShare.masked(fake)) and not kp.info.text.contains(fake),
			"masked, last 4 shown")
		kp.close()
		kp.queue_free()
		box["c"] = L._open_char_chat("kurenai", "", L.officer)
		var c: CharChat = box["c"]
		c.reply_done.connect(func(text: String): box["reply"] = text)
		check.call("own_first", AiShare.mode() == "own" and c._status.text.begins_with("AI: your key"), c._status.text)
		ask.call("Own key now.")
		await L.get_tree().create_timer(3.0).timeout  # (in this step: it may have waited above)
		check.call("own_reply", String(box["reply"]).contains("own key mock"), String(box["reply"]))
		AiShare.clear_key()
		check.call("cleared", AiShare.mode() != "own" and not AiShare.saved_key())
		L._close_panel()
		_finish(L, ok))
	return s


static func _finish(L, ok: Dictionary) -> void:
	var pass_ := not ok.is_empty() and not ok.values().has(false)
	print("AISHARE client: %s %s" % ["PASS" if pass_ else "FAIL", str(ok)])
	L.get_tree().quit(0 if pass_ else 1)
