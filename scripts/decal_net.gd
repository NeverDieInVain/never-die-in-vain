class_name DecalNet
extends Node
## Players' own decal images in co-op (TsfDecals, DecalImages), a child of Net (Net.decals). Where the decals sit travels with the
## livery as ever (Livery.pack); a custom one is named there by its id alone. This fetches the pictures.
##
## THEY COME FROM STRANGERS, so: no path or file name is ever sent or taken; nothing is sent that wasn't asked for, and nothing
## taken that we didn't ask that very player for; only ids some pilot in the lobby is wearing are answered; sizes are checked
## before a byte is kept and again, by the PNG's own header, before anything is decoded (DecalImages.take_net); every count has a
## cap. Guests talk to the host alone, and the host passes on only what it has checked, unpacked and packed again itself.
##
##   host -> guest   STATE  is this game on the public server list?
##   guest -> host   WANT   ids it hasn't got (only while its setting lets it show them)
##   host -> guest   WANT   ids the host needs from the one who wears them (for itself, or to pass on)
##   both            HEAD   an id and how many bytes are coming; CHUNK  the next CHUNK of them; NONE  no such image
## On a channel of their own (Net.CH_DECAL), RATE a second a player at most, and only while this machine is in the lobby: what isn't
## across by the launch waits for the way back (the decal simply isn't drawn that sortie).
##
## SETTINGS > GAMEPLAY > OTHER PLAYERS' DECALS: auto (shown in private and LAN games, not in one on the public list), on, off. A
## guest who hasn't been told what kind of game it is takes it for a public one. Built-in decals always show.

enum {M_STATE = 1, M_WANT, M_HEAD, M_CHUNK, M_NONE}
const CHUNK := 1024
const MSG_MAX := CHUNK + 32
const RATE := 48 * 1024  # bytes a second to each player
const WANT_MAX := 32  # ids in one message
const WANTS := 12  # WANT messages answered from one player every 10 s
const AGAIN := 30.0  # s: asked and nothing came: ask again
const SENDS := 3  # times one image goes to one player
const PLAYER_IMAGES := 24  # taken from one player in a session (they can repaint three times over)
const SESSION_IMAGES := 64
const SESSION_BYTES := 2 * 1024 * 1024
const JUNK := 40  # messages that broke a rule before a player isn't listened to any more

const MODES := ["auto", "on", "off"]
const MODE_NAMES := {"auto": "PRIVATE GAMES", "on": "ALWAYS", "off": "NEVER"}
static var _mode := ""


static func mode() -> String:
	if _mode == "":
		_mode = String(Game.get_setting("gameplay", "others_decals", "auto"))
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--others-decals="):  # (tests)
				_mode = a.get_slice("=", 1)
		if not _mode in MODES:
			_mode = "auto"
	return _mode


## As saved (SETTINGS > RESET TO DEFAULTS: SettingsRows.load_own): read again when it's next asked for.
static func load_settings() -> void:
	_mode = ""


static func set_mode(m: String) -> void:
	_mode = m if m in MODES else "auto"
	Game.save_setting("gameplay", "others_decals", _mode)


var joined_public := false  # the JOIN panel: this game was on the public list (ServerBrowser)
var _host_says := -1  # guest: the host's word (1 public, 0 not, -1 not said yet)
var _was_public := false  # host: listed at any time since it began hosting
var _told := {}  # host: peer -> what it was last told
var _asked := {}  # id -> [peer, when (s)]
var _rx := {}  # id -> {"peer", "total", "buf", "next"}
var _out := {}  # peer -> [[id, bytes, sent so far (-1: its HEAD is next)], ...]
var _budget := {}  # peer -> bytes it may be sent now
var _waiting := {}  # host: id -> [peers who want it]
var _bad := {}  # id -> why it was refused
var _taken := {}  # peer -> images taken from it
var _sent := {}  # "peer|id" -> times
var _wants := {}  # peer -> [WANT messages, since (s)]
var _junk := {}  # peer -> messages that broke a rule
var _codes := {}  # a livery code -> the ids in it
var _t := 0.0
var asked_total := 0  # (tests: ids ever asked for)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():  # (tools/decals/net_test.sh; tools/ isn't in a build)
		if a.begins_with("--decal-test=") and ResourceLoader.exists("res://tools/decals/net_test.gd"):
			var n := (load("res://tools/decals/net_test.gd") as GDScript).new() as Node
			get_tree().root.add_child.call_deferred(n)
			break


func reset() -> void:
	_host_says = -1
	_was_public = false
	for d: Dictionary in [_told, _asked, _rx, _out, _budget, _waiting, _bad, _taken, _sent, _wants, _junk, _codes]:
		d.clear()
	DecalImages.drop_net()


## On the public list, as far as this machine can tell; not told: yes.
func public_game() -> bool:
	if Net.role == "host":
		return _was_public
	return joined_public or _host_says != 0


func allowed() -> bool:
	if Net.role == "solo":
		return false
	match mode():
		"on":
			return true
		"off":
			return false
	return not public_game()


## In the lobby, nothing being flown: images may travel.
func _quiet() -> bool:
	return Net.role != "solo" and Net._peer_up() and not Net.in_sortie() and Net.phase() == "lounge"


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(dt: float) -> void:
	_t += dt
	if _t >= 0.25:
		_t = 0.0
		_tick()
	if _out.is_empty() or not _quiet():
		return
	var peers := multiplayer.get_peers()
	for p: int in _out.keys():
		if not p in peers:
			_out.erase(p)
			continue
		_budget[p] = minf(float(_budget.get(p, 0.0)) + RATE * dt, CHUNK * 8.0)
		var q: Array = _out[p]
		while not q.is_empty() and float(_budget[p]) >= CHUNK:
			var e: Array = q[0]
			var all: PackedByteArray = e[1]
			var msg := PackedByteArray([M_HEAD if int(e[2]) < 0 else M_CHUNK])
			msg.append_array(String(e[0]).hex_decode())
			msg.resize(21)
			if int(e[2]) < 0:
				msg.encode_u32(17, all.size())
				e[2] = 0
			else:
				msg.encode_u32(17, int(e[2]) / CHUNK)
				msg.append_array(all.slice(e[2], int(e[2]) + CHUNK))
				e[2] = int(e[2]) + CHUNK
				if int(e[2]) >= all.size():
					q.pop_front()
			_budget[p] = float(_budget[p]) - msg.size()
			Net.send_decal(p, msg)
		if q.is_empty():
			_out.erase(p)


func _tick() -> void:
	if Net.role == "host":
		_was_public = _was_public or (Net.hosting != null and Net.hosting.active and Net.hosting._master != "")
	var ok := allowed()
	if ok != DecalImages.net_ok:
		DecalImages.net_ok = ok
		TsfDecals.images_changed()
	if not _quiet():
		return
	if Net.role == "host":
		for s in Net.roster:
			var p := int(Net.roster[s]["peer"])
			if p > 1 and _told.get(p) != _was_public:
				_told[p] = _was_public
				Net.send_decal(p, PackedByteArray([M_STATE, 1 if _was_public else 0]))
	if ok:
		var want := []
		for s in Net.roster:
			if int(s) != Net.my_slot:
				for h: String in _worn(int(s)):
					if DecalImages.mine(h) == null and not DecalImages.has_net(h) and not h in want:
						want.append(h)
		if Net.role == "client":  # (the host's AI wing in the host's liveries, after the players')
			for h: String in _wing_worn():
				if DecalImages.mine(h) == null and not DecalImages.has_net(h) and not h in want:
					want.append(h)
		_ask(want)


## The custom images the pilot in a slot is wearing: [id, ...].
func _worn(slot: int) -> Array:
	var code := String(Net.liveries.get(slot, "")).get_slice("|", 0)
	if not _codes.has(code):
		if _codes.size() > 64:
			_codes.clear()
		var l := Livery.unpack(code)
		var here: bool = (l.get("marks", {}) as Dictionary).keys().all(MechModel.known)  # (a custom TSF this PC hasn't got shows as its base machine, without them: the host still fetches them, to pass on)
		_codes[code] = TsfDecals.images_in(l) if here or Net.is_host() else []
	return _codes[code]


## The custom images on the wingmates the host has painted (WingLiveries): the host's, on any machine. A
## guest isn't told of a research-tree TSF till the spawn (WingFit), too late to ask: on the machine its record says first, then on any.
func _wing_worn() -> Array:
	var out := []
	if Net.role == "client" and not Pilots.server_foreign:
		return out
	var crew := PilotGen.living().filter(func(m): return m.has(PilotGen.WingLiveries.KEY))
	for any: bool in ([true] if Net.is_host() else [false, true]):
		for m: Dictionary in crew:
			var st := "" if any else PilotGen.tsf_of(m)
			var k := "wing|%s|%d" % [st, hash(m[PilotGen.WingLiveries.KEY])]
			if not _codes.has(k):
				if _codes.size() > 64:
					_codes.clear()
				_codes[k] = TsfDecals.images_in(PilotGen.WingLiveries.look_of(m), st)
			for h: String in _codes[k]:
				if not h in out:
					out.append(h)
	return out if Net.is_host() else out.slice(0, PilotGen.WingLiveries.IMAGES)


func _wearers(h: String) -> Array:
	var out := []
	for s in Net.roster:
		if h in _worn(int(s)):
			out.append(int(s))
	return out


## Ask for these: a guest asks the host, the host each one's wearer.
func _ask(ids: Array) -> void:
	var by := {}
	if _asked.size() > 512:  # (a guest naming new ones without end)
		_asked.clear()
	for h: String in ids:
		if _bad.has(h) or (_asked.has(h) and _now() - float(_asked[h][1]) < AGAIN):
			continue
		var p := 1
		if Net.role == "host":
			var who := _wearers(h).filter(func(s): return s != Net.my_slot and int(_junk.get(int(Net.roster[s]["peer"]), 0)) < JUNK)
			if who.is_empty():
				continue
			var was := int(_asked[h][0]) if _asked.has(h) else 0
			p = int(Net.roster[who[0]]["peer"])
			for s in who:  # (the last one asked never sent it: another wearer, if there is one)
				if int(Net.roster[s]["peer"]) != was:
					p = int(Net.roster[s]["peer"])
					break
		_asked[h] = [p, _now()]
		asked_total += 1
		if not by.has(p):
			by[p] = []
		(by[p] as Array).append(h)
	for p: int in by:
		for k in range(0, (by[p] as Array).size(), WANT_MAX):
			var some: Array = (by[p] as Array).slice(k, k + WANT_MAX)
			var msg := PackedByteArray([M_WANT, some.size()])
			for h: String in some:
				msg.append_array(h.hex_decode())
			Net.send_decal(p, msg)


func _none(p: int, h: String) -> void:
	var msg := PackedByteArray([M_NONE])
	msg.append_array(h.hex_decode())
	Net.send_decal(p, msg)


func _queue(p: int, h: String) -> void:
	var k := "%d|%s" % [p, h]
	if not _out.has(p):
		_out[p] = []
	for e in _out[p]:
		if e[0] == h:
			return
	if int(_sent.get(k, 0)) >= SENDS:
		return
	var b := DecalImages.packed(h)
	if b.is_empty() or b.size() > DecalImages.MAX_BYTES + 4096:
		_none(p, h)
		return
	_sent[k] = int(_sent.get(k, 0)) + 1
	(_out[p] as Array).append([h, b, -1])


func _broke(p: int, what: String) -> void:
	_junk[p] = int(_junk.get(p, 0)) + 1
	if int(_junk[p]) <= 3 or int(_junk[p]) == JUNK:
		LogBatch.out("DECALS refused from peer %d: %s%s" % [p, what, " (not listening to it any more)" if int(_junk[p]) == JUNK else ""])


## A message from a player (Net._decal_msg has checked that a guest hears only the host).
func on_msg(b: PackedByteArray, from: int) -> void:
	if Net.role == "solo" or int(_junk.get(from, 0)) >= JUNK:
		return
	if b.is_empty() or b.size() > MSG_MAX:
		_broke(from, "a message of %d bytes" % b.size())
		return
	match b[0]:
		M_STATE:
			if b.size() == 2 and Net.role == "client":
				_host_says = 1 if b[1] != 0 else 0
			else:
				_broke(from, "a bad STATE")
		M_WANT:
			_on_want(b, from)
		M_HEAD:
			_on_head(b, from)
		M_CHUNK:
			_on_chunk(b, from)
		M_NONE:
			if b.size() != 17:
				_broke(from, "a bad NONE")
		_:
			_broke(from, "message %d" % b[0])


func _on_want(b: PackedByteArray, from: int) -> void:
	if b.size() < 18 or b[1] < 1 or b[1] > WANT_MAX or b.size() != 2 + b[1] * 16:
		_broke(from, "a bad WANT")
		return
	var w: Array = _wants.get(from, [0, _now()])
	if _now() - float(w[1]) > 10.0:
		w = [0, _now()]
	w[0] = int(w[0]) + 1
	_wants[from] = w
	if int(w[0]) > WANTS:
		_broke(from, "asking too often")
		return
	var fetch := []
	for k in b[1]:
		var h := b.slice(2 + k * 16, 18 + k * 16).hex_encode()
		if Net.role == "client":  # (the host wants one of mine)
			if h in _worn(Net.my_slot) and DecalImages.mine(h) != null:
				_queue(from, h)
			else:
				_none(from, h)
			continue
		var who := _wearers(h)
		if (who.is_empty() and not (DecalImages.mine(h) != null and h in _wing_worn())) or _bad.has(h):
			_none(from, h)
		elif DecalImages.mine(h) != null or DecalImages.has_net(h):
			_queue(from, h)
		else:
			if not _waiting.has(h):
				_waiting[h] = []
			if not from in _waiting[h]:
				(_waiting[h] as Array).append(from)
			fetch.append(h)
	_ask(fetch)


func _on_head(b: PackedByteArray, from: int) -> void:
	if b.size() != 21:
		_broke(from, "a bad HEAD")
		return
	var h := b.slice(1, 17).hex_encode()
	var total := b.decode_u32(17)
	if not _asked.has(h) or int(_asked[h][0]) != from or _bad.has(h):
		_broke(from, "an image we didn't ask for")
		return
	if total < 64 or total > DecalImages.MAX_BYTES + 4096:
		_refuse(h, from, "%d bytes" % total)
		return
	if Net.role == "host" and int(_taken.get(from, 0)) >= PLAYER_IMAGES:
		_refuse(h, from, "more than %d images from one player" % PLAYER_IMAGES)
		return
	_asked[h][1] = _now()
	_rx[h] = {"peer": from, "total": total, "buf": PackedByteArray(), "next": 0}


func _on_chunk(b: PackedByteArray, from: int) -> void:
	if b.size() < 22:
		_broke(from, "a bad CHUNK")
		return
	var h := b.slice(1, 17).hex_encode()
	var r: Dictionary = _rx.get(h, {})
	if r.is_empty() or int(r["peer"]) != from:
		_broke(from, "bytes of an image that isn't on its way")
		return
	var buf: PackedByteArray = r["buf"]
	if b.decode_u32(17) != int(r["next"]) or b.size() - 21 != mini(CHUNK, int(r["total"]) - buf.size()):
		_rx.erase(h)
		_refuse(h, from, "its bytes don't add up")
		return
	buf.append_array(b.slice(21))
	r["buf"] = buf
	r["next"] = int(r["next"]) + 1
	_asked[h][1] = _now()
	if buf.size() < int(r["total"]):
		return
	_rx.erase(h)
	if not _room(buf.size()):
		_refuse(h, from, "this session holds no more images")
		return
	var why := DecalImages.take_net(h, buf)
	if why != "":
		_refuse(h, from, why)
		return
	_asked.erase(h)
	_taken[from] = int(_taken.get(from, 0)) + 1
	var sz := DecalImages.net_size()
	LogBatch.out("DECALS got %s from peer %d: %d bytes (%d images, %d KB this session)" % [h.left(8), from, buf.size(), sz.x, sz.y / 1024])
	TsfDecals.images_changed(h)
	for p: int in _waiting.get(h, []):
		_queue(p, h)
	_waiting.erase(h)


func _refuse(h: String, from: int, why: String) -> void:
	_bad[h] = why
	_broke(from, "image %s: %s" % [h.left(8), why])
	for p: int in _waiting.get(h, []):
		_none(p, h)
	_waiting.erase(h)


## Room for one more? Images no pilot here is wearing any more go first.
func _room(bytes: int) -> bool:
	var sz := DecalImages.net_size()
	if sz.x < SESSION_IMAGES and sz.y + bytes <= SESSION_BYTES:
		return true
	var wing := _wing_worn()
	for h: String in DecalImages._net.keys():
		if _wearers(h).is_empty() and not h in wing:
			DecalImages.drop_net(h)
	sz = DecalImages.net_size()
	return sz.x < SESSION_IMAGES and sz.y + bytes <= SESSION_BYTES
