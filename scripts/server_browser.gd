class_name ServerBrowser
extends Control
## The menu's JOIN panel: a server list with no central server.
##   * Saved servers: a friendly name + a host name (e.g. a DuckDNS name) or IP + port. ADD SERVER
##     saves one (in settings.cfg [servers]); data/servers.json ships a build-time default list
##     (an entry with an empty "host" is a placeholder and is skipped).
##   * LAN: hosts on the local network announce themselves every 2 s (Hosting, UDP LAN_PORT);
##     they appear here by themselves while the panel is open.
##   * REFRESH asks each server's status port (game port + 1, Hosting) and shows online/offline,
##     ping, host name, pilots n/4, lounge / in sortie, version match and a lock if it has a
##     password. JOIN asks for the password when there is one.
##   * Public list: with a master server in data/master_server.json (or --master=URL), REFRESH also asks
##     <url>/list?proto=NET_PROTOCOL&names=1 for the games hosted publicly right now (tools/master_server) and adds
##     each as a PUBLIC row. The list gives names, not addresses (the Developer 2026-12-16): the row shows the list's word
##     on the game (LISTED) and its guess at the ping ("~40 ms"), and only JOIN asks where it is (/ask, _join_named), for
##     that one go.
##   * No row shows a numeric address, ours or anyone's.
##   * ADVANCED / DIRECT IP: the old type-an-address join.
## Sockets are open only while the panel is open.

signal join_requested(host: String, port: int, password: String, label: String, local_port: int, via: Relay)

## The menu's Rejoin (scripts/rejoin.gd) keeps a hidden one of these: the same asking and knocking, with no panel.
var background := false
var listed := 0  # the public list: 0 being asked, 1 it answered, -1 it didn't
var turned_back := ""  # why the last JOIN never got as far as connecting ("" = it did, or it's still going): _no_way's word, or "sortie"
var relay_goes := 0  # times the relay was tried

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const GREEN := Color(0.45, 1.0, 0.6)
const RED := Color(1.0, 0.35, 0.3)
const GREY := Color(0.55, 0.6, 0.65)
const QUERY_TIMEOUT := 2.5
const LAN_FORGET := 7.0  # a LAN host not heard for this long drops off the list
const PUBLIC_MAX := 200  # rows taken from the public list

## (public rows: sid, mport, ip6, st: what the list says of the game, for a JOIN through an introduction
##  (scripts/punch.gd). "listed" = it's on the list but hasn't answered us: it can be asked to let us in. via: the address
##  that answered. host "" = the list only named it; a row with an address comes from a list older than that)
## {name, host, port, src: default|saved|lan|public, ip, state: idle|resolving|querying|online|listed|offline,
##  ping (ms), info (Hosting.clean_info), nonce, sent (usec), resend, heard (s, LAN)}
var entries: Array = []
var status: Label
var _rows: VBoxContainer
var _sock: PacketPeerUDP
var _sock6: PacketPeerUDP  # only where this PC has an internet IPv6 address
var _lan: PacketPeerUDP
var _add_box: Control
var _add_name: LineEdit
var _add_host: LineEdit
var _add_port: LineEdit
var _direct_box: Control
var direct_ip: LineEdit
var _direct_port: LineEdit
var _pw_box: Control
var _pw_label: Label
var pw_edit: LineEdit
var _pw_target: Dictionary = {}
var _dirty := false
var _t := 0.0
var _http: HTTPRequest  # the public list
var _public_note := ""  # " Public list: ..." for the status line
var _public_url := ""  # the address this REFRESH is asking
var _public_hops := 0  # addresses that failed to connect in this round
var _public_tries := 0  # retries of this REFRESH's ask (a loading hitch can time the first out)


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.035)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 28)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	v.add_child(_label("JOIN A WING  -  SERVER LIST", 26, CYAN))
	v.add_child(_label("Your saved servers, games listed publicly and any game hosted on your local network. REFRESH to check who is up; JOIN asks for the password if the host set one.", 13, CYAN * 0.85))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 0)  # (as the rows')
	v.add_child(head)
	for c in [["", 96], ["SERVER", 300], ["PING", 70], ["PILOTS", 70], ["WHERE", 100], ["CAUSALITY GLITCH", 150], ["VIEW", 130], ["VERSION", 165], ["", 30]]:
		var l := _label(c[0], 12, GREY)
		l.custom_minimum_size = Vector2(c[1], 0)
		head.add_child(l)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)
	# ADD SERVER form
	var add := HBoxContainer.new()
	add.add_theme_constant_override("separation", 8)
	add.visible = false
	_add_box = add
	v.add_child(add)
	add.add_child(_label("NAME", 13, AMBER))
	_add_name = _edit("", "e.g. Kei's wing", 180)
	add.add_child(_add_name)
	add.add_child(_label("ADDRESS", 13, AMBER))
	_add_host = _edit("", "name.duckdns.org or IP", 260)
	add.add_child(_add_host)
	add.add_child(_label("PORT", 13, AMBER))
	_add_port = _edit(str(Net.PORT), "", 80)
	add.add_child(_add_port)
	add.add_child(_button("SAVE", _save_new))
	add.add_child(_button("CANCEL", func(): _add_box.visible = false))
	# ADVANCED / DIRECT IP
	var direct := HBoxContainer.new()
	direct.add_theme_constant_override("separation", 8)
	direct.visible = false
	_direct_box = direct
	v.add_child(direct)
	direct.add_child(_label("DIRECT IP", 13, AMBER))
	direct_ip = _edit("127.0.0.1", "IP or host name", 260)
	direct.add_child(direct_ip)
	direct.add_child(_label("PORT", 13, AMBER))
	_direct_port = _edit(str(Net.PORT), "", 80)
	direct.add_child(_direct_port)
	direct.add_child(_button("JOIN DIRECT", func():
		_ask_password({"name": direct_ip.text.strip_edges(), "host": direct_ip.text.strip_edges(), "port": _port_of(_direct_port.text), "info": {}})))
	# the password prompt
	var pw := HBoxContainer.new()
	pw.add_theme_constant_override("separation", 8)
	pw.visible = false
	_pw_box = pw
	v.add_child(pw)
	_pw_label = _label("PASSWORD", 13, AMBER)
	pw.add_child(_pw_label)
	pw_edit = _edit("", "lobby password", 240)
	pw_edit.secret = true
	pw_edit.text_submitted.connect(func(_t: String): _confirm_join())
	pw.add_child(pw_edit)
	pw.add_child(_button("JOIN", _confirm_join))
	pw.add_child(_button("CANCEL", func(): _pw_box.visible = false))
	status = _label("", 15, AMBER)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(status)
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", 10)
	v.add_child(b)
	b.add_child(_button("REFRESH", refresh))
	b.add_child(_button("ADD SERVER", func(): _add_box.visible = not _add_box.visible; _add_name.grab_focus()))
	b.add_child(_button("ADVANCED / DIRECT IP", func(): _direct_box.visible = not _direct_box.visible))
	b.add_child(_button("CLOSE", close))


func open() -> void:
	visible = true
	_load()
	_open_sockets()
	set_process(true)
	refresh()


## Is anyone still waiting for the answer?
func _up() -> bool:
	return is_inside_tree() and (visible or background)


func open_background() -> void:
	background = true
	_open_sockets()
	set_process(true)


func close() -> void:
	visible = false
	_pw_box.visible = false
	_close_sockets()
	set_process(false)


func _ready() -> void:
	set_process(false)


func _exit_tree() -> void:
	_close_sockets()
	if _knock_via != null:  # (left the menu in the middle of a try: its thread)
		_knock_via.close()
		_knock_via = null


func _open_sockets() -> void:
	if _sock == null:
		_sock = PacketPeerUDP.new()
		if _sock.bind(0, "0.0.0.0") != OK:
			_sock = null
			_status("Couldn't open a network socket for the server list.", true)
	if _sock6 == null and Punch.ip6() != "":
		_sock6 = PacketPeerUDP.new()
		if _sock6.bind(0, "::") != OK:
			_sock6 = null
	if _lan == null and not background:
		_lan = PacketPeerUDP.new()
		if _lan.bind(Hosting.LAN_PORT, "0.0.0.0") != OK:
			_lan = null  # another copy of the game on this PC is already listening: saved servers still work
			LogBatch.out("BROWSER: LAN listen port %d busy (another copy of the game?)" % Hosting.LAN_PORT)


func _close_sockets() -> void:
	if _sock:
		_sock.close()
		_sock = null
	if _sock6:
		_sock6.close()
		_sock6 = null
	if _lan:
		_lan.close()
		_lan = null


# --- the list ---

func _load() -> void:
	var keep_lan := entries.filter(func(e): return e["src"] in ["lan", "public"])
	entries = []
	var f := FileAccess.get_file_as_string("res://data/servers.json")
	var d = JSON.parse_string(f) if f != "" else null
	if d is Dictionary and d.get("servers") is Array:
		for s in d["servers"]:
			if s is Dictionary and String(s.get("host", "")).strip_edges() != "":
				entries.append(_entry(String(s.get("name", "")), String(s["host"]), _port_of(str(s.get("port", Net.PORT))), "default"))
	var saved = Game.get_setting("servers", "list", [])
	if saved is Array:
		for s in saved:
			if s is Dictionary and String(s.get("host", "")) != "":
				entries.append(_entry(String(s.get("name", "")), String(s["host"]), _port_of(str(s.get("port", Net.PORT))), "saved"))
	entries.append_array(keep_lan)
	_dirty = true


func _entry(name: String, host: String, port: int, src: String) -> Dictionary:
	host = host.strip_edges()
	return {"name": name.strip_edges().substr(0, 24) if name.strip_edges() != "" else host, "host": host, "port": port, "src": src,
		"ip": host if host.is_valid_ip_address() else "", "state": "idle", "ping": -1, "info": {}, "nonce": 0, "sent": 0, "resend": false, "heard": 0.0,
		"sid": "", "mport": 0, "ip6": "", "uip": [], "st": {}, "via": "", "guess": 0}


func _save_list() -> void:
	var out := []
	for e in entries:
		if e["src"] == "saved":
			out.append({"name": e["name"], "host": e["host"], "port": e["port"]})
	Game.set_setting("servers", "list", out)


func _save_new() -> void:
	var host := _add_host.text.strip_edges().trim_prefix("[").trim_suffix("]")
	if host == "" or host.contains(" ") or host.contains("/") or host.length() > 253:
		_status("Type the host's address: their DuckDNS name (name.duckdns.org) or IP.", true)
		return
	var e := _entry(_add_name.text, host, _port_of(_add_port.text), "saved")
	entries.insert(0, e)
	_save_list()
	_add_box.visible = false
	_add_name.text = ""
	_add_host.text = ""
	_status("Saved %s." % e["name"])
	_query(e)
	_dirty = true


func add_server(name: String, host: String, port: int) -> void:  # (tests)
	var e := _entry(name, host, port, "saved")
	entries.insert(0, e)
	_dirty = true


func _remove(e: Dictionary) -> void:
	entries.erase(e)
	_save_list()
	_dirty = true


static func _port_of(t: String) -> int:
	var p := int(t.strip_edges())
	return p if p > 0 and p < 65535 else Net.PORT


# --- refresh: resolve names, ask each status port ---

func refresh() -> void:
	if _sock == null:
		_open_sockets()
	for e in entries:
		_query(e)
	_status("Refreshing %d server(s)%s ..." % [entries.size(), "" if _lan else "  (LAN listening is off: another copy of the game holds the port)"])
	_dirty = true
	_public_tries = 0
	_public_hops = 0
	_fetch_public()


# --- the public list (tools/master_server) ---

func _fetch_public() -> void:
	var url := Hosting.master_url()
	listed = 0
	if url == "":
		listed = -1
		_public_note = ""
		return
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = Hosting.master_timeout(8.0)  # (shorter with a second address to fall back to)
		_http.body_size_limit = 256 * 1024
		add_child(_http)
		_http.request_completed.connect(_public_done)
	_http.cancel_request()
	_public_note = " Public list: asking..."
	_public_url = url
	if _http.request("%s/list?proto=%d&names=1" % [url, Net.NET_PROTOCOL]) != OK:
		_public_note = " Public list: couldn't ask."
		listed = -1


func _public_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var d = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
	if not (d is Dictionary and d.get("servers") is Array):
		if result != HTTPRequest.RESULT_SUCCESS and _up():
			# never connected: the next address, at once, until every one has been tried this round
			_public_hops += 1
			if _public_hops < Hosting.master_urls().size() and Hosting.master_failed(_public_url) != "":
				_fetch_public()
				return
		if result != HTTPRequest.RESULT_SUCCESS and _public_tries < 2 and _up():
			_public_tries += 1
			_public_hops = 0
			get_tree().create_timer(1.5).timeout.connect(func(): if _up(): _fetch_public())
			return
		_public_note = " Public list: couldn't reach it."
		if Hosting.master_urls().size() > 1 and result != HTTPRequest.RESULT_SUCCESS:
			_public_note = " Public list: couldn't reach it (%s)." % ", ".join(Hosting.master_urls().map(func(u): return Hosting._host_of(u)))
		listed = -1
		LogBatch.out("BROWSER public: no list (result %d, HTTP %d)" % [result, code])
		_dirty = true
		return
	Hosting.master_ok(_public_url)
	var seen := {}
	var added := 0
	var rows := 0
	_relay_ok = bool(d.get("relay", false))
	var six := {}  # sid -> the same game's IPv6 address (it's on the list twice)
	var four := {}
	for s in d["servers"]:
		if s is Dictionary and String(s.get("sid", "")) != "":
			(six if String(s.get("ip", "")).contains(":") else four)[String(s["sid"])] = String(s.get("ip", ""))
	for s in d["servers"]:
		if rows >= PUBLIC_MAX:
			break
		if not s is Dictionary:
			continue
		var ip := String(s.get("ip", ""))
		var port := int(s.get("port", 0))
		var sid := String(s.get("sid", ""))
		if port < 1024 or port > 65535 or not (ip.is_valid_ip_address() or (ip == "" and sid != "" and s.get("st") is Dictionary)):
			continue
		if ip.contains(":") and (_sock6 == null or four.has(sid)):
			continue  # (an IPv6 host and we have none, or the row of its IPv4 address stands for both)
		rows += 1
		seen[sid if ip == "" else "%s:%d" % [ip, port]] = true
		var have := {}
		for e in entries:
			if (e["src"] == "public" and e["host"] == "" and e["sid"] == sid) if ip == "" else (int(e["port"]) == port and (e["ip"] == ip or e["host"] == ip)):
				have = e
				break
		if not have.is_empty():
			_list_says(have, s, six)
			if ip == "":
				_query(have)  # (the list's newer word on it)
			continue
		var name := String(s.get("name", "")).strip_edges()
		var e := _entry(name if name != "" else "?", ip, port, "public")
		_list_says(e, s, six)
		entries.append(e)
		_query(e)
		added += 1
	for e in entries.duplicate():
		if e["src"] == "public" and not seen.has(e["sid"] if e["host"] == "" else "%s:%d" % [e["host"], e["port"]]):
			entries.erase(e)  # no longer hosting
	_public_note = " Public list: %d game(s)." % rows
	listed = 1
	if not background:
		LogBatch.out("BROWSER public: %d listed, %d new" % [rows, added])
	_dirty = true


func _list_says(e: Dictionary, s: Dictionary, six: Dictionary) -> void:
	var sid := String(s.get("sid", ""))
	e["sid"] = sid
	e["mport"] = int(s.get("mport", 0)) if not String(s.get("ip", "")).contains(":") else 0
	e["ip6"] = String(six.get(sid, "")) if _sock6 else ""
	e["guess"] = clampi(int(s["ms"]), 0, 999) if s.get("ms") is float else 0
	e["st"] = {}
	if s.get("st") is Dictionary:
		e["st"] = Hosting.clean_info(JSON.stringify({"n": s.get("name", "?"), "v": s.get("ver", "?"), "p": s.get("proto", 0),
			"gp": e["port"]}.merged(s["st"])))


## Can it be asked to let us in?
func _can_knock(e: Dictionary) -> bool:
	return e["sid"] != "" and not e["st"].is_empty() and (int(e["mport"]) > 0 or e["ip6"] != "" or (_relay_ok and not String(e["ip"]).contains(":")))


func _query(e: Dictionary) -> void:
	if Crash.testing and e["src"] == "default":
		e["state"] = "idle"  # tests never contact the shipped servers (not even their DNS)
		return
	if e["src"] == "public" and e["host"] == "":
		e["state"] = "listed"  # we don't know where it is, and don't ask before JOIN
		e["info"] = e["st"]
		return
	if e["host"].is_valid_ip_address() == false and e["host"] != "":
		# A name (a DuckDNS address): look it up again on every refresh. A home connection's address
		# changes; the old answer kept for the whole session showed a live host as offline.
		IP.clear_cache(e["host"])
		e["ip"] = ""
	if e["ip"] == "":
		e["state"] = "resolving"
		e["rid"] = IP.resolve_hostname_queue_item(e["host"], IP.TYPE_IPV4)
		e["sent"] = Time.get_ticks_usec()
		return
	_send_query(e)


func _send_query(e: Dictionary) -> void:
	if _sock == null:
		return
	e["state"] = "querying"
	e["nonce"] = randi()
	e["sent"] = Time.get_ticks_usec()
	e["resend"] = false
	e["via"] = ""
	_put_query(e)


func _put_query(e: Dictionary) -> void:
	for ip: String in [e["ip"], e["ip6"]]:
		var s := _sock6 if ip.contains(":") else _sock
		if ip != "" and s:
			s.set_dest_address(ip, int(e["port"]) + 1)
			s.put_packet(Hosting.make_query(e["nonce"]))


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	for e in entries:
		if e["state"] == "resolving":
			var st := IP.get_resolve_item_status(e["rid"])
			if st == IP.RESOLVER_STATUS_DONE:
				e["ip"] = IP.get_resolve_item_address(e["rid"])
				IP.erase_resolve_item(e["rid"])
				if e["ip"] == "":
					e["state"] = "offline"
					e["why"] = "name not found"
					_dirty = true
				else:
					_send_query(e)
			elif st == IP.RESOLVER_STATUS_ERROR or st == IP.RESOLVER_STATUS_NONE or now - int(e["sent"]) > 6000000:
				IP.erase_resolve_item(e["rid"])
				e["state"] = "offline"
				e["why"] = "name not found"
				_dirty = true
		elif e["state"] == "querying":
			var age := (now - int(e["sent"])) / 1000000.0
			if age > 0.8 and not e["resend"] and _sock:  # one resend: a lost packet isn't "offline"
				e["resend"] = true
				_put_query(e)
			if age > QUERY_TIMEOUT:
				e["state"] = "listed" if _can_knock(e) else "offline"
				e["info"] = e["st"] if e["state"] == "listed" else {}
				e["why"] = "no answer"
				_dirty = true
	var n := 0
	for s: PacketPeerUDP in [_sock, _sock6]:
		while s and s.get_available_packet_count() > 0 and n < 64:
			n += 1
			_heard_reply(s.get_packet(), s.get_packet_ip(), now)
	n = 0
	while _lan and _lan.get_available_packet_count() > 0 and n < 64:
		n += 1
		var pkt := _lan.get_packet()
		var ip := _lan.get_packet_ip()
		var inf := Hosting.parse_lan(pkt)
		if inf.is_empty() or not ip.is_valid_ip_address():
			continue
		_heard_lan(ip, inf)
	_t += dt
	if _t >= 0.5:
		_t = 0.0
		var t := Time.get_ticks_msec() / 1000.0
		for e in entries.duplicate():
			if e["src"] == "lan" and t - float(e["heard"]) > LAN_FORGET:
				entries.erase(e)
				_dirty = true
	if _dirty and not background:
		_dirty = false
		_draw_rows()
		if (status.text.begins_with("Refreshing") or status.text.ends_with("Public list: asking...")) and not entries.any(func(e): return e["state"] in ["querying", "resolving"]):
			_status("%d of %d server(s) online.%s" % [entries.filter(func(e): return e["state"] == "online").size(), entries.size(), _public_note])


func _heard_reply(pkt: PackedByteArray, from: String, now: int) -> void:
	var r := Hosting.parse_reply(pkt)
	if r.is_empty() or Punch.no_direct():
		return
	for e in entries + _asked:
		if e["state"] == "querying" and int(e["nonce"]) == int(r["nonce"]):
			e["state"] = "online"
			e["ping"] = roundi((now - int(e["sent"])) / 1000.0)
			e["info"] = r["info"]
			e["via"] = from
			_dirty = true
			_on_answer(e)
			return


func _heard_lan(ip: String, inf: Dictionary) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for e in entries:
		if e["ip"] == ip and int(e["port"]) == int(inf["gp"]):
			e["heard"] = t
			if e["src"] == "lan" and e["state"] != "querying":
				e["info"] = inf
				e["name"] = "%s (LAN)" % inf["n"]
				if e["state"] != "online":
					_send_query(e)  # (for the ping)
			return
	var e := _entry("%s (LAN)" % inf["n"], ip, int(inf["gp"]), "lan")
	e["heard"] = t
	e["info"] = inf
	entries.append(e)
	LogBatch.out("BROWSER LAN: found '%s' on port %d (%d/%d pilots, %s%s)" % [inf["n"], inf["gp"], inf["c"], inf["m"], inf["ph"], ", password" if inf["pw"] else ""])
	_send_query(e)
	_dirty = true


func _on_answer(e: Dictionary) -> void:
	var i: Dictionary = e["info"]
	LogBatch.out("BROWSER %s: online %d ms  host '%s'  %d/%d pilots  %s  v%s p%d %s  password %s" % [e["src"], e["ping"], i["n"], i["c"], i["m"],
		i["ph"], i["v"], i["p"], "compatible" if _compatible(i) else "INCOMPATIBLE", "yes" if i["pw"] else "no"])


static func _compatible(i: Dictionary) -> bool:
	return String(i.get("v", "")) == Version.number() and int(i.get("p", 0)) == Net.NET_PROTOCOL


## Are the host's mods that change the game's data the same as ours, as far as it says? (Else its game turns us away.)
static func _same_mods(i: Dictionary) -> bool:
	return String(i.get("eq", "?")) in ["?", Mods.mp_key()]


static func _mods_differ(i: Dictionary) -> bool:
	return not i.is_empty() and _compatible(i) and not _same_mods(i)


# --- drawing the rows ---

const GLITCH := ["OFF", "PLAYERS ONLY", "WINGMATES ONLY", "EVERYONE"]  # Causality.NAMES, as a guest reads them
const VIEW := ["ANY", "1ST PERSON ONLY", "3RD PERSON ONLY"]  # MpView.NAMES, short
const VIEW_TIP := ["Every pilot switches views as they like.", "Everyone flies from the cockpit.", "Everyone flies from the outside views."]
const GLITCH_TIP := ["Permadeath: a pilot who dies in a mission is gone.",
	"Players who die in a mission are back alive at the base afterwards. Wingmates who die are gone.",
	"Wingmates who die in a mission are back alive at the base afterwards. Players who die are gone.",
	"Everyone who dies in a mission is back alive at the base afterwards."]


func _draw_rows() -> void:
	for c in _rows.get_children():
		c.queue_free()
	if entries.is_empty():
		_rows.add_child(_label("No servers yet.%s Public games and games on your network show up here by themselves. For a private game, ADD SERVER with the address the host gives you." % _public_note, 14, GREY))
		return
	for e in entries:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		_rows.add_child(row)
		var i: Dictionary = e["info"]
		var st := String(e["state"])
		var st_txt: String = {"online": "ONLINE", "listed": "LISTED", "offline": "OFFLINE", "querying": "...", "resolving": "...", "idle": "-"}.get(st, st)
		var own := _on_own_network(e)
		if own:
			st_txt = "LOCAL"
		_cell(row, st_txt, 96, GREEN if st == "online" else (AMBER if st == "listed" and not own else (RED if st == "offline" and not own else GREY)), 14)
		var src: String = {"lan": "LAN", "default": "LISTED", "saved": "SAVED", "public": "PUBLIC"}.get(e["src"], "")
		# no numeric address on the screen, a stranger's or your own (a screenshot, a stream); a name like a DuckDNS one is fine
		var where := "on your network" if e["src"] == "lan" else ("address hidden" if e["src"] == "public" or e["host"].is_valid_ip_address() else "%s:%d" % [e["host"], e["port"]])
		var title := String(e["name"])
		if not i.is_empty() and not e["src"] in ["lan", "public"]:
			title += "  -  " + String(i["n"])
		var name_col := VBoxContainer.new()
		name_col.custom_minimum_size = Vector2(300, 0)
		name_col.add_theme_constant_override("separation", -2)
		row.add_child(name_col)
		if int(i.get("cm", 0)) == 1:  # (the host's game runs scripts that aren't the game's: Mods.code_mod, the Developer 2026-12-19)
			var title_row := HBoxContainer.new()
			title_row.add_theme_constant_override("separation", 10)
			name_col.add_child(title_row)
			title_row.add_child(_label(title, 15, CYAN))
			var cm := _label("CODE MOD", 12, AMBER)
			cm.mouse_filter = Control.MOUSE_FILTER_PASS  # (for a tooltip; the list still scrolls)
			cm.tooltip_text = "The host's game is running scripts that aren't part of the game (added through an override.cfg). The game's checks can't see what they change."
			title_row.add_child(cm)
		else:
			name_col.add_child(_label(title, 15, CYAN))
		var why := "on your network: can't be checked from here" if own else ("press JOIN to ask to be let in" if st == "listed" else String(e.get("why", "")))
		name_col.add_child(_label("%s   %s%s" % [src, where, ("   " + why) if st in ["offline", "listed"] else ""], 11, GREY))
		_cell(row, ("%d ms" % e["ping"]) if st == "online" else (("~%d ms" % e["guess"]) if st == "listed" and not own and int(e["guess"]) > 0 else ""), 70, CYAN, 14)
		_cell(row, ("%d/%d" % [i["c"], i["m"]]) if not i.is_empty() else "", 70, CYAN if int(i.get("c", 0)) < int(i.get("m", 4)) else AMBER, 14)
		var can: bool = i.get("ph", "") == "sortie" and int(i.get("jo", 0)) == 1  # (an operation being flown that takes players: JoinRun)
		_cell(row, ("CAN JOIN" if can else ("IN SORTIE" if i["ph"] == "sortie" else "LOUNGE")) if not i.is_empty() else "", 100, AMBER if i.get("ph", "") == "sortie" and not can else CYAN, 14).tooltip_text = \
			"Their operation has started. You can still join it." if can else ""
		# The host's CAUSALITY GLITCH, fixed for the session when it was made, and whether our gun and shield mods are theirs
		# (a player 2026-12-17: "show whether the host has causality glitch enabled/disabled", "an indicator if the host and
		# guest's modlist has a mismatch?"; the Developer: "Build them"). JOIN still asks the host, whose refusal names their mods.
		var cg := int(i.get("cg", -1))
		_cell(row, GLITCH[cg] if cg >= 0 else "", 150, CYAN if cg > 0 else GREY, 13).tooltip_text = GLITCH_TIP[cg] if cg >= 0 else ""
		var vw := int(i.get("vw", -1))  # (the host's VIEW IN MULTIPLAYER, Ripzoid's suggestion 2026-12-18: -1 a host or list that doesn't say)
		_cell(row, VIEW[vw] if vw >= 0 else "", 130, CYAN if vw > 0 else GREY, 13).tooltip_text = VIEW_TIP[vw] if vw >= 0 else ""
		var ok := _compatible(i)
		var gear := not ok or _same_mods(i)
		var ver := _cell(row, ("v%s %s" % [i["v"], ("OK" if gear else "MODS DIFFER") if ok else "MISMATCH"]) if not i.is_empty() else "", 165, (GREEN if gear else AMBER) if ok else RED, 13)
		if not gear:
			ver.tooltip_text = "Your mods that change the game's data aren't the same as the host's, so you can't join yet. Press JOIN to see what's different."
		var lock := LockIcon.new()
		lock.custom_minimum_size = Vector2(30, 24)
		lock.visible = bool(i.get("pw", false))
		lock.tooltip_text = "Password protected"
		if not lock.visible:
			row.add_child(_spacer(30))
		row.add_child(lock)
		var join := _button("JOIN", _ask_password.bind(e))
		row.add_child(join)
		if e["src"] == "saved":
			var rm := _button("X", _remove.bind(e))
			rm.tooltip_text = "Remove this server"
			row.add_child(rm)


## A public row that gets no answer while a LAN game with the same host name and port does answer: that's
## a game on this network. Most home routers won't loop a request to their own internet address back in,
## so it reads as "no answer" here whatever friends outside see. (The public list keeps 32 characters of
## the name, the status reply 16.)
func _on_own_network(e: Dictionary) -> bool:
	if e["src"] != "public" or not e["state"] in ["offline", "listed"]:
		return false
	return entries.any(func(o): return o["src"] == "lan" and o["state"] == "online" and _same_game(e, o))


## Is `o`, found another way, the public row `e`'s game? The list doesn't say where its games are: go by name and port.
static func _same_game(e: Dictionary, o: Dictionary) -> bool:
	return int(o["port"]) == int(e["port"]) and String(o["info"].get("n", "")).strip_edges() == String(e["name"]).strip_edges().substr(0, 16)


func _cell(row: HBoxContainer, t: String, w: int, col: Color, size: int) -> Label:
	var l := _label(t, size, col)
	l.custom_minimum_size = Vector2(w, 0)
	l.mouse_filter = Control.MOUSE_FILTER_PASS  # (for a tooltip; the list still scrolls)
	row.add_child(l)
	return l


func _spacer(w: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	return c


# --- joining ---

func _ask_password(e: Dictionary) -> void:
	var i: Dictionary = e.get("info", {})
	if String(e.get("host", "")) == "" and String(e.get("sid", "")) == "":
		_status("Type an address first.", true)
		return
	# MODS DIFFER: its game turns us away over the mods before anything else, and says which they are (Net._auth_host,
	# scripts/mods_diff_panel.gd). So no password first, and a wing out on a sortie can be compared with too.
	var compare: bool = e.get("state", "") == "online" and _mods_differ(i)
	if not compare and _on_sortie(i):
		return
	if not i.is_empty() and not _compatible(i):
		LogBatch.out("BROWSER: won't join: version mismatch (host %s, me %s)" % [i["v"], Version.number()])
		_status("That host runs version %s; you have %s. You both need the same version." % [i["v"], Version.number()], true)
		return
	_pw_target = e
	if compare or (not i.is_empty() and not i["pw"]):
		_confirm_join()  # no password set: straight in
		return
	_pw_label.text = "PASSWORD for %s%s" % [e["name"], "" if not i.is_empty() else " (leave empty if none)"]
	pw_edit.text = ""
	_pw_box.visible = true
	pw_edit.grab_focus()


func _on_sortie(i: Dictionary) -> bool:
	if i.is_empty() or i["ph"] != "sortie" or int(i.get("jo", 0)) == 1:
		return false
	_status("%s's wing is out on a sortie: you can join when they're back in the lounge. REFRESH to check." % i["n"], true)
	return true


func _confirm_join() -> void:
	if _pw_target.is_empty():
		return
	var e := _pw_target
	# (a game on the public list, wherever this entry came from: other players' own decals stay hidden there, DecalNet)
	Net.decals.joined_public = e.get("src", "") == "public" or entries.any(func(x): return x["src"] == "public" and int(x["port"]) == int(e["port"]) and ((x["ip"] != "" and x["ip"] == e.get("ip", "")) or (e.has("info") and _same_game(x, e))))
	_pw_box.visible = false
	var pw := pw_edit.text
	pw_edit.text = ""
	turned_back = ""
	if e.get("src", "") == "public" and e["host"] == "":
		_join_named(e, pw)
		return
	if e.get("state", "") == "listed":
		_knock(e, pw)
		return
	_status(("Asking %s's game which mods it has ..." if _mods_differ(e.get("info", {})) else "Joining %s ...") % e["name"])
	var to := String(e.get("via", ""))
	if to == "":
		to = e["ip"] if String(e.get("ip", "")) != "" else e["host"]
	_go(e, to, int(e["port"]), pw)


## Connect. How we found it is kept for a rejoin (Net.rejoin): in memory, for this session.
func _go(e: Dictionary, to: String, port: int, pw: String, local := 0, via: Relay = null) -> void:
	Net.next_way = {"host": e["host"], "port": int(e["port"]), "sid": e.get("sid", ""), "src": e.get("src", "direct"), "pub": Net.decals.joined_public, "pw": pw}
	if int((e.get("info", {}) as Dictionary).get("jo", 0)) == 1:
		Net.next_way["run"] = true  # (into the operation they're flying: JoinRun)
	join_requested.emit(to, port, pw, String(e["name"]), local, via)


var _knocking := false
var _relay_ok := false  # the list can give us a relay
var _asked: Array = []  # the game JOIN has just asked the list about, while it's being queried


## JOIN on a game the list only named: ask where it is and see if it answers us, then in as usual. The address is in a
## copy, gone when this is over: the row never has it.
func _join_named(row: Dictionary, pw: String) -> void:
	if _knocking:
		return
	_knocking = true
	_status("Asking %s's game to let you in ..." % row["name"])
	var e := row.duplicate()
	var bad := await _ask_where(e)
	_knocking = false
	if not _up():
		return
	if bad != "":
		_no_way(e, bad)
	elif e["state"] != "online":
		_knock(e, pw)
	elif not _mods_differ(e["info"]) and _on_sortie(e["info"]):  # (its own word is newer than the list's)
		turned_back = "sortie"
	else:
		_status("Joining %s ..." % e["name"])
		_go(e, String(e["via"]), int(e["port"]), pw)


## Fills in e's addresses and queries it -> "" or what went wrong.
func _ask_where(e: Dictionary) -> String:
	var r := await Hosting.master_post(self, "/ask", {"sid": e["sid"]}, IP.TYPE_IPV4)
	if int(r["code"]) != 200:
		return "gone" if int(r["code"]) == 404 else "busy"
	var d: Dictionary = r["data"]
	var four := String(d.get("ip", ""))
	var six := String(d.get("ip6", ""))
	e["ip6"] = six if _sock6 and six.is_valid_ip_address() else ""
	e["ip"] = four if four.is_valid_ip_address() else e["ip6"]
	e["mport"] = int(d.get("mport", 0))
	# (the host's other IPv4 addresses, as address-check servers saw them: the relay lets those in too)
	var more = d.get("uip")
	e["uip"] = []
	for x in (more if more is Array else []).slice(0, 4):
		if String(x).is_valid_ip_address() and not String(x).contains(":"):
			e["uip"].append(String(x))
	if e["ip"] == "" or _sock == null:
		return "shut"
	_asked = [e]
	_send_query(e)
	var t0 := Time.get_ticks_msec()
	while e["state"] == "querying" and Time.get_ticks_msec() - t0 < QUERY_TIMEOUT * 1000.0 and _sock:
		if not e["resend"] and Time.get_ticks_msec() - t0 > 800:
			e["resend"] = true
			_put_query(e)
		await get_tree().process_frame
	_asked = []
	return ""


## JOIN on a game that didn't answer us: ask it, through the list, to let us in, and try each way until one is proven
## open: IPv6, IPv4 (scripts/punch.gd), then the relay (scripts/relay.gd). Only then does the game connect.
## MODS DIFFER: the direct ways are still tried (they're free, and the host's refusal names its mods), the relay isn't:
## it'd only carry that refusal, and use up one of the few relay keys an address gets an hour (2026-12-21: about half
## of the day's relay joins ended in a refusal, most of them this one).
func _knock(e: Dictionary, pw: String) -> void:
	if _knocking:
		return
	_knocking = true
	_status("Asking %s's game to let you in ..." % e["name"])
	var bad := ""
	var mods_differ := not _same_mods(e["st"])
	for way: String in ["IPv6", "IPv4", "relay"]:
		if (way == "IPv6" and e["ip6"] == "") or (way == "IPv4" and int(e["mport"]) == 0) or (way == "relay" and not _relay_ok):
			continue
		if way == "relay" and mods_differ:
			LogBatch.out("BROWSER knock (relay): not tried, the host's mods differ")
			continue
		var r := {}
		if way == "relay":
			_status("No direct way to %s. Trying the relay ..." % e["name"])
			r = await _knock_relay(e)
		else:
			r = await _knock_direct(e, way == "IPv6")
		LogBatch.out("BROWSER knock (%s): %s" % [way, "open" if r.has("to") else r.get("bad", "no way through")])
		if not _up():
			if r.get("via"):
				r["via"].close()
			break
		if r.has("to"):
			_knocking = false
			_status("Joining %s ..." % e["name"])
			_go(e, r["to"][0], r["to"][1], pw, r.get("local", 0), r.get("via"))
			return
		bad = String(r.get("bad", ""))
		if bad != "":
			break
	_knocking = false
	if _up():
		_no_way(e, "mods" if bad == "" and mods_differ else bad)


func _no_way(e: Dictionary, bad: String) -> void:
	turned_back = bad if bad != "" else "shut"
	_status({"gone": "%s has stopped hosting. REFRESH to check.", "busy": "Couldn't ask %s's game to let you in. Wait a minute, then try again.",
		"mods": "You can't join %s: your mods that change the game's data aren't the same as theirs. Ask them which ones they have, and if they have XINBA'S TECH TREE on (SETTINGS > MOD SETTINGS).",
		"limit": "Couldn't get through to %s's game: too many tries through the relay. Wait an hour, then try again."}.get(bad,
		"Couldn't get through to %s's game. See the FAQ, MULTIPLAYER.") % e["name"], true)


## Tell the host we're at `port` -> "" or what went wrong.
func _tell(e: Dictionary, body: Dictionary, type: int) -> String:
	var r := await Hosting.master_post(self, "/knock", body.merged({"sid": e["sid"]}), type)
	if int(r["code"]) == 200 and r["data"].get("waiting") == false:
		LogBatch.out("BROWSER the host's game wasn't listening for us just then")
	return "" if int(r["code"]) == 200 else ("gone" if int(r["code"]) == 404 else "busy")


func _knock_direct(e: Dictionary, six: bool) -> Dictionary:
	var local := 0
	var shown := 0
	if six:
		var s := PacketPeerUDP.new()
		if s.bind(0, "::") == OK:
			local = s.get_local_port()
			shown = local
			s.close()
	else:
		var seen := await Punch.probe(get_tree())
		local = int(seen["local"])
		shown = int(seen["port"]) if int(seen["port"]) > 0 else local
	var bad := await _tell(e, {"port": shown}, IP.TYPE_IPV6 if six else IP.TYPE_IPV4)
	if bad != "":
		return {} if six and bad == "busy" else {"bad": bad}  # (our IPv6 may not reach the list at all)
	var to := await Punch.reach(get_tree(), local, e["ip6"] if six else e["ip"], int(e["port"]) if six else int(e["mport"]))
	return {} if to.is_empty() else {"to": to, "local": local}


const RELAY_KNOCKS := 4
const RELAY_KNOCK_S := 7.0  # s between them
const RELAY_KEY_MS := 6 * 3600 * 1000  # a key works for 8 h (worker.js, RELAY_TTL)
## The relay key we were last given, for the same game again (a rejoin takes no second one): {sid, d, at}. In memory only.
static var _relay_key := {}
var _knock_via: Relay  # the relay being tried just now


func _knock_relay(e: Dictionary) -> Dictionary:
	relay_goes += 1
	if _relay_key.get("sid", "") != e["sid"] or Time.get_ticks_msec() - int(_relay_key["at"]) > RELAY_KEY_MS:
		_relay_key = {}
		var r := await Hosting.master_post(self, "/relay", {"sid": e["sid"]}, IP.TYPE_IPV4)
		if int(r["code"]) != 200:
			return {"bad": "gone"} if int(r["code"]) == 404 else ({"bad": "limit"} if int(r["code"]) == 429 else {})
		_relay_key = {"sid": e["sid"], "d": r["data"], "at": Time.get_ticks_msec()}
	else:
		LogBatch.out("BROWSER relay: the key we already have for this game")
	var d: Dictionary = _relay_key["d"]
	var host := String(d.get("host", ""))
	var ip := host if host.is_valid_ip_address() else IP.resolve_hostname(host, IP.TYPE_IPV4)
	# Every IPv4 address the host may come from: the one the list saw and the ones address-check servers saw.
	var hosts: Array = [] if String(e["ip"]).contains(":") else [e["ip"]]
	for x in e.get("uip", []):
		if not hosts.has(x):
			hosts.append(x)
	var via := Relay.new()
	_knock_via = via
	if ip == "" or hosts.is_empty() or not via.start([ip, int(d.get("port", 0))], String(d.get("user", "")), String(d.get("pass", "")), hosts):
		_knock_via = null
		return {}
	if await _relay_gets(via, "ready", 8.0):
		var bad := await _tell(e, {"port": via.address()[1], "relay": via.address()[0]}, IP.TYPE_IPV4)
		if bad != "":
			_knock_via = null
			via.close()
			return {"bad": bad}
		# (2026-12-22, NDIV-4R: most relay joins with nothing from the host were knocks its game never picked up: it was loading, or
		# its line to the list had gone quiet. The list keeps a knock 10 s; so knock again while we wait)
		for i in RELAY_KNOCKS:
			if i > 0:
				if via.state().begins_with("failed") or not _up():
					break
				if await _tell(e, {"port": via.address()[1], "relay": via.address()[0]}, IP.TYPE_IPV4) == "gone":
					_knock_via = null
					via.close()
					return {"bad": "gone"}
			if await _relay_gets(via, "open", RELAY_KNOCK_S):
				_knock_via = null
				return {"to": ["127.0.0.1", via.near_port], "via": via}
	LogBatch.out("BROWSER relay: %s" % (via.state() if via.state().begins_with("failed") else "the host didn't come through it"))
	if via.state().begins_with("failed: error"):
		_relay_key = {}  # (the key may be the trouble: a new one next time)
	_knock_via = null
	via.close()
	return {}


func _relay_gets(via: Relay, want: String, time: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < time * 1000.0 and not via.state().begins_with("failed"):
		if via.state() == want:
			return true
		await get_tree().process_frame
	return false


## Fill in and confirm the password prompt (tests).
func test_join(e: Dictionary, pw: String) -> void:
	_pw_target = e
	pw_edit.text = pw
	_confirm_join()


func show_status(t: String, bad := false) -> void:
	_status(t, bad)


func _status(t: String, bad := false) -> void:
	status.text = t
	status.add_theme_color_override("font_color", RED if bad else AMBER)


## The keyboard's and the controller's way back in, after a panel over the list has closed.
func refocus() -> void:
	var b := _rows.find_children("*", "Button", true, false)
	if b.is_empty():
		b = find_children("*", "Button", true, false).filter(func(x): return x.is_visible_in_tree())
	if not b.is_empty():
		b[0].grab_focus.call_deferred()


# --- widgets ---

func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _edit(t: String, hint: String, w: int) -> LineEdit:
	var e := LineEdit.new()
	e.text = t
	e.placeholder_text = hint
	e.custom_minimum_size = Vector2(w, 0)
	e.add_theme_font_override("font", Game.font)
	e.add_theme_font_size_override("font_size", 15)
	return e


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(cb)
	return b


## A small padlock: the server has a password.
class LockIcon extends Control:
	func _draw() -> void:
		var c := Color(1.0, 0.75, 0.3)
		var cx := size.x * 0.5
		var cy := size.y * 0.5
		draw_arc(Vector2(cx, cy - 2), 5.0, PI, TAU, 12, c, 2.0)
		draw_line(Vector2(cx - 5, cy - 2), Vector2(cx - 5, cy + 1), c, 2.0)
		draw_line(Vector2(cx + 5, cy - 2), Vector2(cx + 5, cy + 1), c, 2.0)
		draw_rect(Rect2(cx - 8, cy + 1, 16, 10), c)
		draw_rect(Rect2(cx - 1, cy + 4, 2, 4), Color(0.05, 0.05, 0.08))
