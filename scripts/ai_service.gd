class_name AiService
extends RefCounted
## Which AI service answers the lounge character chat on this machine (the Developer 2026-12-12: "can you
## add in support for other services"; a player has used Ollama and OpenCode). SETTINGS > AI CHAT, AiKeyPanel:
##   openrouter    the default, unchanged: its own path in CharChat.relay (the model chain, REASONING).
##   ollama        the Ollama app on this PC, or on another one at home: no key.
##   ollama_cloud  Ollama's own servers, with a key.
##   other         anything with an OpenAI-style API (POST <address>/chat/completions): OpenAI, LM Studio, OpenCode's
##                 paid models (https://opencode.ai/inference/openai/v1) ... OpenCode GO isn't offered by name:
##                 its docs (2026-12-12) say it's for coding agents and ask for coding-agent traffic only.
##
## Saved in the settings file's [ai] section, this PC only: "service", and for each service its own <id>_url,
## <id>_key, <id>_model and <id>_models (the names FIND MODELS last got: AI CHAT MODEL steps through them).
## OpenRouter keeps its older names (openrouter_key, model).
##
## Security: each key belongs to one service, so one service's key is never sent to another's address; a new
## address for "other" drops the key saved with the old one (AiKeyPanel._cfg); http:// is for the home network
## only (url_problem); a redirect is refused, not followed with the key. Keys are registered with
## Crash.add_secret. The address is never logged. A guest's request runs on the host's service exactly as it
## does on the host's OpenRouter key (AiShare: the same checks, caps and "private" logging).
##
## TEST: tools/ai_service_test.sh (a stand-in server on this PC; scripts/ai_service_test.gd).

const SEC := "ai"
const DEFAULT := "openrouter"
const LIST := [
	{"id": "openrouter", "name": "OPENROUTER", "api": "openrouter", "url": "", "needs": ["key"]},
	{"id": "ollama", "name": "OLLAMA (THIS PC)", "api": "ollama", "url": "http://localhost:11434", "needs": ["url", "model"]},
	{"id": "ollama_cloud", "name": "OLLAMA CLOUD", "api": "ollama", "url": "https://ollama.com", "needs": ["key", "model"]},
	{"id": "other", "name": "OTHER", "api": "openai", "url": "", "needs": ["url", "model"]},
]
const TIMEOUT := 45.0
const TIMEOUT_LOCAL := 90.0  # (a model on this PC is loaded from disk for the first answer)
const CONNECT_MS := 3000  # this PC or the home network: no connection by then = nothing's there (_listening)
const TIMEOUT_GUEST := 55.0  # (a guest gives up after AiShare.REPLY_TIMEOUT)
## Ollama's context: its default is 4k tokens on most graphics cards, less than the character prompt, and what doesn't
## fit is dropped without a word. One size for nearly everything: a change of size reloads the model.
const CTX := 16384
const CTX_BIG := 32768
const EXTRA_TOKENS := 1600  # the last form's room for a model that insists on thinking first
const MAX_MODELS := 500
const MAX_BODY := 4 * 1024 * 1024

static var _form := {}  # "<service>|<address>|<model>" -> the request form it answered to (body())


static func def(svc: String) -> Dictionary:
	for d in LIST:
		if d["id"] == svc:
			return d
	return LIST[0]


## The service this machine uses.
static func id() -> String:
	return String(def(String(Game.get_setting(SEC, "service", DEFAULT)))["id"])


static func is_openrouter() -> bool:
	return id() == DEFAULT


static func label(svc := "") -> String:
	return String(def(svc if svc != "" else id())["name"])


## A service as saved: {id, api, url, key, model}.
static func config(svc := "") -> Dictionary:
	var d := def(svc if svc != "" else id())
	var s := String(d["id"])
	if s == DEFAULT:
		return {"id": s, "api": d["api"], "url": "", "key": AiShare.own_key(), "model": CharChat.model()}
	var c := {"id": s, "api": d["api"], "url": d["url"], "key": "", "model": _saved(s + "_model")}
	if s != "ollama_cloud" and _saved(s + "_url") != "":
		c["url"] = _saved(s + "_url")
	if s != "ollama":
		c["key"] = _saved(s + "_key")
		Crash.add_secret(c["key"])
	return c


static func _saved(key: String) -> String:
	return String(Game.get_setting(SEC, key, "")).strip_edges()


## Saves a service's settings and makes it the one in use (not OpenRouter's key: AiShare.save_key).
static func save(c: Dictionary) -> void:
	var s := String(c["id"])
	Game.set_setting(SEC, "service", s)
	if s == DEFAULT:
		return
	if s != "ollama_cloud":
		Game.set_setting(SEC, s + "_url", c["url"])
	if s != "ollama":
		Crash.add_secret(c["key"])
		Game.set_setting(SEC, s + "_key", c["key"])
	Game.set_setting(SEC, s + "_model", c["model"])


static func clear(svc: String) -> void:
	if svc == DEFAULT:
		AiShare.clear_key()
		return
	for k in ["_url", "_key", "_model"]:
		Game.set_setting(SEC, svc + k, "")
	save_models(svc, [])


## What's missing or wrong with a service's settings, in words ("" = ready to use).
static func problem(c: Dictionary, model_too := true) -> String:
	var needs: Array = def(c["id"])["needs"]
	if "url" in needs:
		if c["url"] == "":
			return "Type the service's address first."
		var u := url_problem(c["url"])
		if u != "":
			return u
	if "key" in needs and c["key"] == "":
		return "Paste a key first."
	if model_too and "model" in needs and c["model"] == "":
		return "Pick a model first."
	return ""


# --- the models ---

static func models(svc := "") -> Array:
	var v = Game.get_setting(SEC, (svc if svc != "" else id()) + "_models", [])
	return v if v is Array else []


static func save_models(svc: String, names: Array) -> void:
	Game.set_setting(SEC, svc + "_models", names)


## SETTINGS > AI CHAT MODEL: the next (d 1) or previous (d -1) of the names FIND MODELS got.
static func cycle_model(d: int) -> void:
	var s := id()
	var names := models(s)
	if names.is_empty():
		return
	var i := names.find(_saved(s + "_model"))
	Game.set_setting(SEC, s + "_model", String(names[posmod(i + d, names.size()) if i >= 0 else 0]))


## Asks the service which models it has. cb(names: Array, msg: String): msg says what went wrong ("" = fine).
static func find_models(parent: Node, c: Dictionary, cb: Callable) -> void:
	var p := problem(c, false)
	if p != "":
		cb.call([], p)
		return
	var ollama: bool = c["api"] == "ollama"
	var there := await _listening(c["url"])
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if not there:
		cb.call([], explain(c, {"result": HTTPRequest.RESULT_CANT_CONNECT, "code": 0, "error": ""}))
		return
	var http := _http(parent, 15.0)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, b: PackedByteArray):
		http.queue_free()
		var r := parse(c["api"], result, code, b)
		var names: Array = []
		var d = _json(b) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
		var rows = d.get("models" if ollama else "data") if d is Dictionary else null
		if rows is Array:
			for m in rows:
				var n = m.get("name" if ollama else "id") if m is Dictionary else null
				if n is String and n != "" and n.length() <= 160 and names.size() < MAX_MODELS:
					names.append(n)
		names.sort()
		print("AI service: %s models -> result %d, HTTP %d, %d names" % [c["id"], result, code, names.size()])
		if not names.is_empty():
			cb.call(names, "")
		elif result == HTTPRequest.RESULT_SUCCESS and code == 200 and ollama:
			cb.call([], "Ollama has no models yet. Get one in Ollama first.")
		elif result == HTTPRequest.RESULT_SUCCESS and code in [200, 404, 405]:
			cb.call([], "This service doesn't list its models: type the model's name.")
		else:
			cb.call([], explain(c, r)))
	var err := http.request(_call_url(c["url"]) + ("/api/tags" if ollama else "/models"), _headers(c))
	if err != OK:
		http.queue_free()
		cb.call([], "Couldn't start the request (%d)." % err)


# --- the address ---

## An address as typed -> the base the calls are made on: a pasted full endpoint is cut back to it.
static func clean_url(svc: String, u: String) -> String:
	u = u.strip_edges()
	if u == "":
		return ""
	if not "://" in u:
		u = ("http://" if is_local(host_of(u)) else "https://") + u
	u = u.rstrip("/")
	for tail in (["/chat/completions"] if def(svc)["api"] == "openai" else ["/chat/completions", "/v1", "/api/chat", "/api"]):
		u = u.trim_suffix(tail)
	return u.rstrip("/")


static func host_of(u: String) -> String:
	var s := (u.get_slice("://", 1) if "://" in u else u).get_slice("/", 0)
	if s.begins_with("["):
		return s.substr(1).get_slice("]", 0).to_lower()
	return s.get_slice(":", 0).to_lower()


## scheme://host:port (is it still the place a key was saved for?).
static func origin_of(u: String) -> String:
	return u.get_slice("://", 0).to_lower() + "://" + u.get_slice("://", 1).get_slice("/", 0).to_lower() if "://" in u else ""


## This PC or the home network.
static func is_local(h: String) -> bool:
	if h.is_valid_ip_address():
		if ":" in h:
			return h == "::1" or h.begins_with("fc") or h.begins_with("fd") or h.begins_with("fe80")
		var p := h.split(".")
		var a := int(p[0])
		var b := int(p[1])
		return a == 127 or a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31) or (a == 169 and b == 254) or (a == 100 and b >= 64 and b <= 127)
	return h != "" and (not "." in h or h.ends_with(".local") or h.ends_with(".lan") or h.ends_with(".home.arpa"))


static func url_problem(u: String) -> String:
	if RegEx.create_from_string("^https?://(\\[[0-9A-Fa-f:]+\\]|[A-Za-z0-9.\\-]+)(:[0-9]{1,5})?(/[A-Za-z0-9._~%\\-/]*)?$").search(u) == null:
		return "That address doesn't look right. It should be like https://api.example.com/v1"
	if u.begins_with("http://") and not is_local(host_of(u)):
		return "That address must start with https:// (http:// is only for your own network)."
	return ""


## (Ollama listens on 127.0.0.1 only; Windows may try "localhost" as ::1 first and wait on it.)
static func _call_url(u: String) -> String:
	if host_of(u) == "localhost":
		return u.replace("://localhost", "://127.0.0.1")
	return u


# --- a call ---

## Is anything listening there? Windows refuses a connection to this PC at once, but Godot doesn't notice and waits out its
## 30 s limit: without this, "Ollama isn't running" took half a minute to say. This PC and the home network only, by number
## (a name would have to be looked up first); anything else is taken as there.
static func _listening(u: String) -> bool:
	u = _call_url(u)
	var h := host_of(u)
	if not h.is_valid_ip_address() or not is_local(h):
		return true
	var rest := u.get_slice("://", 1).get_slice("/", 0)
	var port := (443 if u.begins_with("https") else 80)
	if rest.get_slice("]", 1).contains(":") if rest.begins_with("[") else rest.contains(":"):
		port = int(rest.substr(rest.rfind(":") + 1))
	var s := StreamPeerTCP.new()
	if s.connect_to_host(h, port) != OK:
		return false
	var t0 := Time.get_ticks_msec()
	var n := 0
	while s.get_status() == StreamPeerTCP.STATUS_CONNECTING and (Time.get_ticks_msec() - t0 < CONNECT_MS or n < 10):  # (n: a long frame isn't a missing service)
		await (Engine.get_main_loop() as SceneTree).process_frame
		s.poll()
		n += 1
	var there := s.get_status() == StreamPeerTCP.STATUS_CONNECTED
	s.disconnect_from_host()
	return there


static func _http(parent: Node, timeout: float) -> HTTPRequest:
	var http := HTTPRequest.new()
	http.timeout = timeout
	http.use_threads = true  # (as CharChat.relay: never stalls a frame)
	http.max_redirects = 0  # (the key goes to the address the player typed and nowhere else)
	http.body_size_limit = MAX_BODY
	parent.add_child(http)
	return http


static func _headers(c: Dictionary) -> PackedStringArray:
	var h := PackedStringArray(["Content-Type: application/json"])
	if String(c["key"]) != "":
		h.append("Authorization: Bearer " + String(c["key"]))
	return h


## The request's body. Services and models differ in what they take, so there are three forms, tried in turn
## (next_form) and the one that worked remembered:
##   0  the game's usual limits, thinking switched off
##   1  the same without the thinking switch (a model that doesn't know it answers HTTP 400)
##   2  no temperature, the newer name for the token limit, and room to think first (OpenAI's newer models;
##      a model that can't stop thinking and spent the whole of form 0 on it)
static func body(c: Dictionary, messages: Array, max_tokens: int, temperature: float, form: int) -> Dictionary:
	var b := {"model": c["model"], "messages": messages, "stream": false}
	if c["api"] == "ollama":
		var n := 0
		for m in messages:
			n += String(m["content"]).length()
		var room := max_tokens + (EXTRA_TOKENS if form == 2 else 0)
		b["options"] = {"num_ctx": CTX if n / 3 + room <= CTX else CTX_BIG, "num_predict": room, "temperature": temperature}
		if form == 0:
			b["think"] = false
		return b
	if form == 2:
		b["max_completion_tokens"] = max_tokens + EXTRA_TOKENS
		return b
	b["max_tokens"] = max_tokens
	b["temperature"] = temperature
	if form == 0:
		b["reasoning_effort"] = "none"
	return b


## The form to try after `form` failed (-1: give up). A refused request costs nothing, so on to the next; an empty
## answer is thinking that ate the limit: straight to the roomy one. Anything else won't be cured by asking again.
static func next_form(form: int, r: Dictionary) -> int:
	if int(r["result"]) != HTTPRequest.RESULT_SUCCESS or form >= 2:
		return -1
	if int(r["code"]) in [400, 422]:
		return form + 1
	return 2 if int(r["code"]) == 200 else -1


## One chat call on this machine's service (CharChat.relay, for every service but OpenRouter). cb(r): r = {text, finish,
## model, error ...}, "" text on failure. private: a guest's request: the log keeps no error text.
## c: other settings than the saved ones (the panel's TEST).
static func relay(parent: Node, messages: Array, max_tokens: int, temperature: float, cb: Callable, private := false, c := {}, form := -1, request_timeout := 0.0) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if c.is_empty():
		c = config()
	if problem(c) != "" or not CharChat.quota_left():
		cb.call({"text": "", "finish": "", "model": c["model"], "provider": "", "error": "not set up", "result": -1, "code": 0})
		return
	var fk := "%s|%s|%s" % [c["id"], c["url"], c["model"]]
	if form < 0:
		form = int(_form.get(fk, 0))
		var there := await _listening(c["url"])
		if not is_instance_valid(parent) or not parent.is_inside_tree():
			return
		if not there:
			print("AI service: %s isn't there (nothing is listening)" % c["id"])
			cb.call({"text": "", "finish": "", "model": c["model"], "provider": "", "error": "nothing is listening", "result": HTTPRequest.RESULT_CANT_CONNECT, "code": 0})
			return
	var usual_timeout := TIMEOUT_GUEST if private else (TIMEOUT_LOCAL if is_local(host_of(c["url"])) else TIMEOUT)
	var http := _http(parent, request_timeout if request_timeout > 0.0 else usual_timeout)
	CharChat.count_request()
	var t0 := Time.get_ticks_msec()
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, b: PackedByteArray):
		http.queue_free()
		var r := parse(c["api"], result, code, b)
		r["model"] = c["model"]
		r["secs"] = (Time.get_ticks_msec() - t0) / 1000.0
		print("AI service%s: %s, %s (form %d) -> result %d, HTTP %d, finish '%s', %d chars, %.1f s%s" % [" (for a guest)" if private else "", c["id"], c["model"], form, result, code,
			r["finish"], String(r["text"]).length(), r["secs"], ("  error: " + (String(r["error"]) if not private else "(withheld)")) if r["error"] != "" else ""])
		if r["text"] != "":
			_form[fk] = form
			cb.call(r)
			return
		var nf := next_form(form, r)
		if nf < 0:
			cb.call(r)
		else:
			relay(parent, messages, max_tokens, temperature, cb, private, c, nf, request_timeout))
	var err := http.request(_call_url(c["url"]) + ("/api/chat" if c["api"] == "ollama" else "/chat/completions"), _headers(c),
		HTTPClient.METHOD_POST, JSON.stringify(body(c, messages, max_tokens, temperature, form)))
	if err != OK:
		print("AI service: %s request failed to start (%d)" % [c["id"], err])
		http.queue_free()
		cb.call({"text": "", "finish": "", "model": c["model"], "provider": "", "error": "didn't start (%d)" % err, "result": -1, "code": 0})


static func _json(b: PackedByteArray):
	var j := JSON.new()
	return j.data if b.size() > 0 and j.parse(b.get_string_from_utf8()) == OK else null


## Either API's answer -> {text, finish, provider, error, result, code}; "" text on anything unexpected.
static func parse(api: String, result: int, code: int, b: PackedByteArray) -> Dictionary:
	var r := {"text": "", "finish": "", "provider": "", "error": "", "result": result, "code": code}
	if result != HTTPRequest.RESULT_SUCCESS:
		r["error"] = "transport (result %d)" % result
		return r
	var d = _json(b)
	if not d is Dictionary:
		r["error"] = "no JSON body"
		return r
	var e = d.get("error")
	if e is Dictionary:
		e = e.get("message")
	if e is String:
		r["error"] = e.substr(0, 200)
	if code != 200:
		if r["error"] == "":
			r["error"] = "HTTP %d" % code
		return r
	var from = d
	if api != "ollama":
		var ch = d.get("choices")
		from = ch[0] if ch is Array and not (ch as Array).is_empty() else null
	if not from is Dictionary:
		return r
	var fin = from.get("done_reason" if api == "ollama" else "finish_reason")
	if fin is String:
		r["finish"] = fin
	var msg = from.get("message")
	var content = msg.get("content") if msg is Dictionary else null
	if content is Array:  # (content parts)
		var parts := PackedStringArray()
		for p in content:
			if p is Dictionary and p.get("text") is String:
				parts.append(p["text"])
		content = "".join(parts)
	if content is String:
		r["text"] = strip_think(content)
	if r["text"] == "" and r["error"] == "":
		r["error"] = "empty answer"
	return r


## Some local models write their thinking into the answer: <think>...</think>, then the line.
static func strip_think(t: String) -> String:
	var i := t.rfind("</think>")
	if i >= 0:
		t = t.substr(i + 8)
	elif t.strip_edges().begins_with("<think>"):
		return ""  # (cut off before it got to the line)
	return t.strip_edges()


## TEST: a real one-word chat with these settings. cb(ok: bool, msg: String).
static func test(parent: Node, c: Dictionary, cb: Callable) -> void:
	var p := problem(c)
	if p != "":
		cb.call(false, p)
		return
	if AiShare.mock():
		cb.call(true, "OK (mock)")
		return
	relay(parent, [{"role": "user", "content": "Reply with the one word READY."}], 60, 0.2, func(r: Dictionary):
		if r["text"] != "":
			cb.call(true, "OK: %s answered in %.1f s." % [c["model"], r["secs"]])
		else:
			cb.call(false, explain(c, r)), false, c)


## A failed call, in words (on screen only: it may name the address).
static func explain(c: Dictionary, r: Dictionary) -> String:
	var code := int(r["code"])
	match int(r["result"]):
		HTTPRequest.RESULT_SUCCESS:
			pass
		HTTPRequest.RESULT_TIMEOUT:
			return "No answer in time. A model on your own PC can be slow the first time: try again."
		HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
			code = 302
		_:
			return "Couldn't reach Ollama. Is it running?" if c["id"] == "ollama" else "Couldn't reach %s (check the address and your connection)." % host_of(c["url"])
	if code >= 300 and code < 400:
		return "That address sends the game on to another one. Use the final address."
	if code in [401, 403]:
		return "INVALID: the service refused the key." if c["key"] != "" else "This service needs a key."
	var why := String(r["error"])
	if code == 404:
		return "Not found: check the model's name%s.  (%s)" % [" and the address" if c["id"] == "other" else "", why]
	if code == 429:
		return "The service says you've reached its limit.  (%s)" % why
	return "The service answered HTTP %d.  (%s)" % [code, why]
