class_name AiShare
extends RefCounted
## Whose AI service the lounge character chat uses (CharChat, CharMemory), and the host's relay for
## guests who have none. Which service that is (OpenRouter, Ollama, another one): AiService.
##
## On each machine, in this order:
##   1. "own":  the player's own key: [ai] openrouter_key in the settings file (the menu's
##              SETTINGS > AI CHAT, AiKeyPanel), else the OPENROUTER_API_KEY environment variable;
##              or the other service picked there, once it's set up (ready()).
##   2. "host": a guest with no key, in a lobby whose host shares AI chat (HOST SETTINGS: "Share AI
##              chat with guests"). The guest's request (the message array its CharChat would send)
##              goes to the host, which checks it and calls OpenRouter with ITS key (CharChat.relay).
##   3. "off":  canned lines.
##
## Security: a key never leaves the machine it's on. Nothing that carries one goes over the game
## network: the guest sends only {kind, messages}; the host answers only {text, finish, error code,
## allowance left}, never a provider error body. Every key read is registered with Crash.add_secret.
## The host picks the model, max tokens and temperature (by kind: "chat" or "memo"); the guest's
## request is size-checked, role-checked, rate-limited and capped per guest connection.
##
## Privacy: a guest's messages pass through the host's machine in memory only. The host logs counts
## (requests, refusals by code), never content; its relay calls run "private" (CharChat.relay logs no
## provider error text for them).
##
## Tests: --chat-nokey ignores the environment variable (the settings key still counts);
## --chat-relay-mock: no HTTP at all (CharChat.relay answers a mock line; a sharing host answers
## "(host relay mock)" lines and counts as having a key). Two-process test: tools/ai_share_test.sh.

const SEC := "ai"
const KEY_SETTING := "openrouter_key"
const DEF_CAP := 60  # relayed messages per guest (per address, for the whole hosting session: reconnecting doesn't reset it)
const DEF_RPM := 6  # relayed messages per guest per minute
const REPLY_TIMEOUT := 60.0  # guest: no answer from the host by then = a failed call
# The host's checks on a guest's request.
const KINDS := {"chat": {"max_tokens": CharChat.MAX_TOKENS, "temperature": CharChat.TEMPERATURE},
	"memo": {"max_tokens": 300, "temperature": 0.4},
	"dossier": {"max_tokens": 1400, "temperature": 0.7}}  # (CharDossier: a generated pilot's dossier, written once)
const MAX_MSGS := CharChat.HISTORY + 1  # the system prompt + the history
const MAX_SYSTEM := 48000  # characters (CharChat.PROMPT_BUDGET 40k and some)
const MAX_LINE := 2400  # a user / assistant message (chat)
const MAX_MEMO := 7000  # the memo kind's one user message (CharMemory's summary prompt)
const MAX_DOSSIER := 12000  # the dossier kind's one user message (CharDossier.gen_prompt)
const MAX_TOTAL := 120000
const MAX_REPLY := 4000  # characters sent back
const HOST_PER_HOUR := 150  # relayed requests an hour, all guests together (a ceiling on what my key can spend)
## The only error codes a guest ever sees (no provider text).
const CODES := ["off", "cap", "rate", "busy", "bad", "nokey", "failed", "timeout"]

# host
static var relayed := 0  # requests relayed (answered) this hosting session
static var refused := 0
static var _guests := {}  # the guest's address -> {used, times: [msec...], busy}
static var _host_times: Array = []  # msec of each relayed request in the last hour (HOST_PER_HOUR)
# guest
static var host_on := false  # the host shares (its last word)
static var host_left := -1  # my allowance left on the host's relay (-1: unknown)
static var host_was_on := false  # the host has shared with me this connection (a refusal then needs a word why)
static var _pending := {}  # request id -> cb
static var _rid := 0
static var _mock_n := 0


static func _args() -> PackedStringArray:
	return OS.get_cmdline_user_args()


static func mock() -> bool:
	return "--chat-relay-mock" in _args()


# --- this player's own key ---

## Can this machine's own service answer (OpenRouter: there's a key; another: AiService.problem)?
static func ready() -> bool:
	if AiService.is_openrouter():
		return own_key() != ""
	return AiService.problem(AiService.config()) == ""


## The OpenRouter key this machine's own calls use ("" = none): the saved one, else the environment's.
## Registered as a secret every time it's read.
static func own_key() -> String:
	var k := String(Game.get_setting(SEC, KEY_SETTING, "")).strip_edges()
	if k == "" and not "--chat-nokey" in _args():
		k = OS.get_environment(CharChat.KEY_ENV).strip_edges()
	if k != "":
		Crash.add_secret(k)
	return k


static func saved_key() -> bool:
	return String(Game.get_setting(SEC, KEY_SETTING, "")).strip_edges() != ""


static func env_key() -> bool:
	return OS.get_environment(CharChat.KEY_ENV).strip_edges() != "" and not "--chat-nokey" in _args()


## A key the player pasted: saved in the settings file only (user://, this PC).
static func save_key(k: String) -> void:
	k = k.strip_edges()
	Crash.add_secret(k)
	Game.set_setting(SEC, KEY_SETTING, k)


static func clear_key() -> void:
	Game.set_setting(SEC, KEY_SETTING, "")


## "sk-or-v1-abcd...wxyz" -> "sk-or-****wxyz" (never more than the last 4).
static func masked(k: String) -> String:
	if k == "":
		return ""
	if k.length() <= 16:
		return "****"
	return ("sk-or-" if k.begins_with("sk-or-") else "") + "****" + k.substr(k.length() - 4)


## Does a pasted key look like a key (no spaces or newlines, a sane length)? least: OpenRouter's are long, another
## service's can be anything.
static func looks_valid(k: String, least := 20) -> bool:
	return k.length() >= least and k.length() <= 400 and not (" " in k or "\n" in k or "\r" in k or "\t" in k)


## TEST: one tiny authenticated call (GET /api/v1/key: the key's own info, no tokens spent).
## cb(ok: bool, msg: String). The answer's body is never printed.
static func test_key(parent: Node, k: String, cb: Callable) -> void:
	k = k.strip_edges()
	if k == "":
		cb.call(false, "No key to test.")
		return
	Crash.add_secret(k)
	if mock():
		cb.call(true, "OK (mock)")
		return
	var http := HTTPRequest.new()
	http.timeout = 12.0
	http.use_threads = true  # (the TLS handshake and the read off the main thread: a lounge chat request no longer stalls a frame)
	parent.add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray):
		http.queue_free()
		LogBatch.out("AI key test: result %d, HTTP %d" % [result, code])
		if result != HTTPRequest.RESULT_SUCCESS:
			cb.call(false, "Couldn't reach OpenRouter (check the connection).")
		elif code == 200:
			cb.call(true, "OK: OpenRouter accepted the key.")
		elif code == 401 or code == 403:
			cb.call(false, "INVALID: OpenRouter refused the key.")
		else:
			cb.call(false, "OpenRouter answered HTTP %d. Try again later." % code))
	var err := http.request("https://openrouter.ai/api/v1/key", PackedStringArray(["Authorization: Bearer " + k]))
	k = ""
	if err != OK:
		http.queue_free()
		cb.call(false, "Couldn't start the test (%d)." % err)


# --- which path this machine uses ---

## "own" | "host" | "off" (see the top).
static func mode() -> String:
	if ready():
		return "own"
	if Net.role == "client" and Net.online() and host_on and host_left != 0:
		return "host"
	return "off"


## A guest whose host shared and no longer answers them: "cap" (their allowance spent) or "off"
## (sharing turned off); "" otherwise (never shared, not a guest, or a service of their own).
static func host_refusal() -> String:
	if Net.role != "client" or not Net.online() or not host_was_on or ready():
		return ""
	if host_on and host_left == 0:
		return "cap"
	return "off" if not host_on else ""


static func mode_label(m: String) -> String:
	if m == "own" and not AiService.is_openrouter():
		return "AI: " + {"ollama": "Ollama", "ollama_cloud": "Ollama Cloud"}.get(AiService.id(), "your service")
	return {"own": "AI: your key", "host": "AI: host's key", "off": "AI: offline"}.get(m, "AI: offline")


## One chat call by whichever path this machine has. cb(r): r = {text, finish, error} (CharChat.relay's
## shape; error is one of CODES on the host path). kind: "chat" | "memo" (the host's settings for it).
static func request(parent: Node, messages: Array, kind: String, cb: Callable) -> void:
	var m := mode()
	if m == "own":
		var k: Dictionary = KINDS[kind]
		CharChat.relay(parent, messages, int(k["max_tokens"]), float(k["temperature"]), cb)
	elif m == "host":
		ask_host(messages, kind, cb)
	else:
		cb.call({"text": "", "finish": "", "error": "off"})


# --- guest ---

static func ask_host(messages: Array, kind: String, cb: Callable) -> void:
	_rid += 1
	var rid := _rid
	_pending[rid] = cb
	Net.send_ai_request(rid, kind, messages)
	LogBatch.out("AI share: request #%d to the host (%s, %d messages)" % [rid, kind, messages.size()])
	var tree := Engine.get_main_loop() as SceneTree
	tree.create_timer(REPLY_TIMEOUT).timeout.connect(func():
		if _pending.has(rid):
			_deliver(rid, {"text": "", "finish": "", "error": "timeout"}))


## Net: the host's answer to my request `rid`.
static func on_reply(rid: int, r: Dictionary) -> void:
	if not _pending.has(rid):
		return
	if r.has("left"):
		host_left = int(r["left"])
	var err := String(r.get("error", ""))
	if not err in CODES:
		err = "failed" if err != "" else ""
	if err == "off" or err == "nokey":
		host_on = false
	var text := String(r.get("text", "")).substr(0, MAX_REPLY)
	LogBatch.out("AI share: answer #%d from the host: %s" % [rid, ("error " + err) if err != "" else "%d chars" % text.length()])
	_deliver(rid, {"text": text if err == "" else "", "finish": String(r.get("finish", "")).substr(0, 20), "error": err})


static func _deliver(rid: int, r: Dictionary) -> void:
	var cb: Callable = _pending[rid]
	_pending.erase(rid)
	if cb.is_valid():
		cb.call(r)


## Net: the host's sharing state (on, my allowance left).
static func on_state(d: Dictionary) -> void:
	host_on = bool(d.get("on", false))
	host_left = int(d.get("left", -1))
	host_was_on = host_was_on or host_on
	LogBatch.out("AI share: the host's relay is %s (%d left)" % ["ON" if host_on else "OFF", host_left])


static func reset_guest() -> void:
	host_on = false
	host_was_on = false
	host_left = -1
	for rid in _pending.keys():
		_deliver(rid, {"text": "", "finish": "", "error": "off"})


# --- host ---

static var _cfg := {}  # the host's sharing settings, read once (set_sharing / set_limits keep it current)


static func _host_setting(key: String, def):
	if not _cfg.has(key):
		_cfg[key] = Game.get_setting(SEC, key, def)
	return _cfg[key]


static func sharing() -> bool:
	return bool(_host_setting("share", false))


static func cap() -> int:
	return clampi(int(_host_setting("share_cap", DEF_CAP)), 1, 1000)


static func rpm() -> int:
	return clampi(int(_host_setting("share_rpm", DEF_RPM)), 1, 30)


## Can this host relay (sharing on and a service of its own)?
static func can_share() -> bool:
	return sharing() and (ready() or mock())


static func set_sharing(on: bool) -> void:
	Game.set_setting(SEC, "share", on)
	_cfg["share"] = on
	LogBatch.out("AI share: sharing %s (host)" % ("ON" if on else "OFF"))
	broadcast_state()


static func set_limits(c: int, r: int) -> void:
	_cfg["share_cap"] = clampi(c, 1, 1000)
	_cfg["share_rpm"] = clampi(r, 1, 30)
	Game.set_setting(SEC, "share_cap", _cfg["share_cap"])
	Game.set_setting(SEC, "share_rpm", _cfg["share_rpm"])
	broadcast_state()


static func counter_text() -> String:
	return "%d relayed, %d refused" % [relayed, refused]


## A guest's allowance, kept by its address (security review 2026-11-16: keyed by the connection,
## a guest reset its cap by reconnecting). Friends behind one router share one allowance.
static func _guest(peer: int) -> Dictionary:
	var who := Net._peer_address(peer)
	if who == "?" or who == "":
		who = "peer:%d" % peer
	if not _guests.has(who):
		_guests[who] = {"used": 0, "times": [], "busy": false}
	return _guests[who]


static func left_for(peer: int) -> int:
	return maxi(cap() - int(_guest(peer)["used"]), 0)


## Host: tell every guest (or one) whether I share and what they have left.
static func broadcast_state(peer := -1) -> void:
	if Net.role != "host" or not Net.online():
		return
	var on := can_share()
	for s in Net.roster:
		var p := int(Net.roster[s]["peer"])
		if p <= 1 or (peer > 0 and p != peer):
			continue
		Net.send_ai_state(p, {"on": on, "left": left_for(p) if on else 0})


static func host_reset() -> void:
	relayed = 0
	refused = 0
	_guests.clear()
	_host_times.clear()


## Net (host): a guest's request. Checked, then relayed with my key; the answer goes back to that
## peer only. Nothing of the content is printed.
static func host_request(peer: int, rid: int, kind, messages) -> void:
	var g := _guest(peer)
	var code := _check(g, kind, messages)
	if code != "":
		refused += 1
		LogBatch.out("AI share: refused a request from peer %d (%s); %s" % [peer, code, counter_text()])
		Net.send_ai_reply(peer, rid, {"text": "", "finish": "", "error": code, "left": left_for(peer) if can_share() else 0})
		return
	g["used"] = int(g["used"]) + 1
	(g["times"] as Array).append(Time.get_ticks_msec())
	_host_times.append(Time.get_ticks_msec())
	g["busy"] = true
	var done := func(r: Dictionary):
		g["busy"] = false
		var text := String(r.get("text", "")).substr(0, MAX_REPLY)
		if text.strip_edges() != "":
			relayed += 1
		LogBatch.out("AI share: relayed a request for peer %d -> %s; %s" % [peer, "answered" if text != "" else "failed", counter_text()])
		Net.send_ai_reply(peer, rid, {"text": text, "finish": String(r.get("finish", "")).substr(0, 20),
			"error": "" if text != "" else "failed", "left": left_for(peer)})
	if mock():
		_mock_n += 1
		var n := _mock_n
		(Engine.get_main_loop() as SceneTree).create_timer(0.3).timeout.connect(func():
			done.call({"text": "[neutral] (host relay mock #%d) Copy that, pilot." % n, "finish": "stop"}))
		return
	var k: Dictionary = KINDS[String(kind)]
	CharChat.relay(Net, messages, int(k["max_tokens"]), float(k["temperature"]), done, true)


## "" = OK, else one of CODES. Every structural check on what a guest may send.
static func _check(g: Dictionary, kind, messages) -> String:
	if not sharing():
		return "off"
	if not ready() and not mock():
		return "nokey"
	if not kind is String or not KINDS.has(kind):
		return "bad"
	if not messages is Array or (messages as Array).is_empty() or (messages as Array).size() > MAX_MSGS:
		return "bad"
	var total := 0
	var arr: Array = messages
	for i in arr.size():
		var m = arr[i]
		if not m is Dictionary or (m as Dictionary).size() != 2 or not m.get("role") is String or not m.get("content") is String:
			return "bad"
		var role := String(m["role"])
		var n := String(m["content"]).length()
		total += n
		if role == "system":
			if i != 0 or kind != "chat" or n > MAX_SYSTEM:
				return "bad"
		elif role == "user" or role == "assistant":
			if n > {"memo": MAX_MEMO, "dossier": MAX_DOSSIER}.get(kind, MAX_LINE):
				return "bad"
		else:
			return "bad"
	if String(arr[-1]["role"]) != "user" or total > MAX_TOTAL or (kind != "chat" and arr.size() != 1):
		return "bad"
	if int(g["used"]) >= cap():
		return "cap"
	if bool(g["busy"]):
		return "busy"
	var now := Time.get_ticks_msec()
	g["times"] = (g["times"] as Array).filter(func(t): return now - int(t) < 60000)
	if (g["times"] as Array).size() >= rpm():
		return "rate"
	_host_times = _host_times.filter(func(t): return now - int(t) < 3600000)
	if _host_times.size() >= HOST_PER_HOUR:
		return "rate"
	return ""
