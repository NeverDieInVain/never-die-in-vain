class_name Hosting
extends Node
## Internet + LAN hosting extras, a child of Net. Idle (no sockets, no _process) unless hosting.
##
##   * UPnP: on HOST, a worker thread finds the router and maps UDP PORT (the game) and PORT+1
##     (the status query) to this PC, described as "NDIV"; the mappings go when hosting
##     stops or the game quits. If the router's own internet address is private or shared
##     (10/8, 172.16/12, 192.168/16, 100.64/10), the internet provider uses carrier-grade NAT and
##     friends over the internet can't reach us without a relay: the status line says so.
##   * DuckDNS: with a subdomain + token saved in HOST SETTINGS, https://www.duckdns.org/update
##     points <sub>.duckdns.org at this PC when hosting starts and every 5 minutes after. The
##     token is never printed or logged (and is registered with Crash.add_secret as a backstop).
##   * Status query (UDP PORT+1): a 64-byte "TSFQ" + nonce request gets a small "TSFI" reply
##     (at most 256 bytes): host name, version, protocol, pilots n/4 (n/8 at WING SIZE 8), phase, password yes/no.
##     Unauthenticated, rate-limited per address, anything else is ignored.
##   * LAN broadcast: every 2 s the same info goes to 255.255.255.255:LAN_PORT as "TSFL", so
##     the server list finds games on the local network by itself.
##   * Public list: with "List this game publicly" on in HOST SETTINGS and a master server address in
##     data/master_server.json, POST <url>/announce (port, name, version, protocol) when hosting starts and
##     every minute after (the master says how often), POST <url>/leave when it stops. data/master_server.json may give
##     "urls": [first, second, ...] (a custom domain first, workers.dev second: some providers block workers.dev) instead
##     of one "url": a request that never connects (no connection / DNS / TLS / timeout, not an HTTP error reply) moves to
##     the next, and the one that answered is used for the rest of the session (master_url, master_failed, master_ok;
##     the JOIN panel and its /ask /knock /relay go through master_post). Log: "MASTER: <host> unreachable, trying <host>",
##     "MASTER: using <host>". Test flag --master-urls=A,B. The master records
##     the address the request came from. "hide" keeps that out of the list: only a player who presses JOIN is
##     told it (ServerBrowser, /ask). Off by default all the same.
##   * Letting friends in without open ports (scripts/punch.gd), on the public list only: prepare() learns the port
##     our router shows the internet, the announce carries it, a request left open at the list (/wait) says who is
##     knocking, and _knocked sends them a few packets from the game's socket. With IPv6 it announces over that too.
## UPnP, DuckDNS and the public list never run in test runs (Crash.testing), except the public list with
## --master=URL (a local tools/master_server/local.mjs). The status line (lines) is shown
## by a small overlay in the lounge / menu while hosting. It starts each session minimized to its title,
## which a click opens and closes; minimized, it still turns orange on a warning and names a lost pilot.
## The top right of the base is one column: Xinba's R&D chip, this box, then a nearby pilot's card (iso_net.gd).
##
## Test flag: --upnp-test (menu) discovers the router and prints what it found, maps nothing.

signal status_changed

const LAN_PORT := 47778
const LAN_EVERY := 2.0
const DUCK_EVERY := 300.0
const QUERY_SIZE := 64
const INFO_MAX := 256
const MAGIC_QUERY := "TSFQ"
const MAGIC_INFO := "TSFI"
const MAGIC_LAN := "TSFL"
const UPNP_DESC := "NDIV"
const RATE_PER_SEC := 8  # status replies per address per second
const RATE_TOTAL := 60  # ... and in all
const MASTER_EVERY := 60.0  # until the master says otherwise (clamped 30..300)

var active := false
var game_port := 0
## The status lines (shown in the lounge overlay; HOST SETTINGS shows them too).
var lines := {"host": "", "upnp": "", "warn": "", "duck": "", "query": "", "list": "", "reach": ""}

const KEEP_EVERY := 15.0  # the router forgets our port after ~30 s without traffic
const PUNCH_EVERY := 0.25
const PUNCH_COUNT := 24  # 6 s of them, for a guest still setting up
const ADDR_EVERY := 300.0  # how often a listed host asks the address-check servers again what its addresses are
const ADDR_KEEP := 4

var _sock: PacketPeerUDP
var _sock6: PacketPeerUDP  # the status query over IPv6 (its own socket: the LAN broadcast needs a plain IPv4 one)
var _seen := {}  # Punch.probe's answer for this session's port ({} = not asked)
var _sid := ""  # this session's public name at the list, and the secret that proves it's ours
var _key := ""
var _gen := 0  # counts sessions: the open /wait of an old one ends itself
var _waiting := false
var _keep_t := 0.0
var _punch_t := 0.0
var _punches: Array = []  # {ip, port, left}
var _relayed := {}  # "ip:port" on the relay -> the guest's own address (who)
var _has_relay := false  # the list can send a guest round by the relay
## Our internet IPv4 addresses as the address-check servers saw them, newest first. The list passes them on at JOIN,
## and a guest's relay lets in all of them: a provider with more than one address may send our packets from one the
## list never saw (2026-12-20: of 57 relay knocks hosts picked up, 12 never reached the relay).
var _ips: Array = []
var _addr_t := 0.0
var _addr_busy := false
var _reached := false  # a status query came from outside our network: the ports are open
var _lan_t := 0.0
var _duck_t := 0.0
var _ui_t := 0.0
var _http: HTTPRequest
var _duck_busy := false
var _thread: Thread
var _upnp: UPNP
var _mapped: Array = []
var _want_upnp := false
var _rate := {}  # address -> replies this second
var _rate_total := 0
var _rate_t := 0.0
var _master := ""  # the public list's address while announcing, else ""
var _master_t := 0.0
var _master_every := MASTER_EVERY
var _master_ph := ""  # the phase the list was last told; a change goes out at once, not at the next minute (Rejoin waits for it)
var _master_ph_t := 0.0  # s the phase has differed from it
const PHASE_HOLD := 3.0  # (a scene changing)
const MASTER_GAP := 12.0  # the list refuses announces closer than 10 s
var _master_hops := 0  # addresses of the list that failed in a row
var _master_http: HTTPRequest
var _master_busy := false
var _master_due := false  # an announce is owed: it goes as soon as the address is known and nothing's in flight
var _master_host := ""  # the public list's host name, or "" when its address is an IPv4 one already
var _master_ip := ""  # ... and the IPv4 address it was looked up to
var _master_rid := IP.RESOLVER_INVALID_ID
var _overlay: CanvasLayer
var _panel: PanelContainer
var _toggle: Button
var _label: Label
var _expanded := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	for k in ["duck_token", "password"]:
		Crash.add_secret(String(Game.get_setting("host", k, "")))


# --- settings ---

## The lobby password: HOST SETTINGS; tests: --host-password=X, else none (a leftover password
## in the test settings file must never break the other tests).
static func lobby_password() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--host-password="):
			return a.substr(16)
	if Crash.testing:
		return ""
	return String(Game.get_setting("host", "password", ""))


## HOST SETTINGS > WING SIZE (list item 26): 4 humans, or 8 (experimental: ONE 8-pilot flight, the AI fill only 01-04). The
## live cap on joins (Net.wing_cap). Tests: --wing-size=4|8.
static func wing_size() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wing-size="):
			return Net.MAX_PILOTS if int(a.substr(12)) > Net.FLIGHT else Net.FLIGHT
	if Crash.testing:
		return Net.FLIGHT
	return Net.MAX_PILOTS if int(Game.get_setting("host", "wing_size", Net.FLIGHT)) > Net.FLIGHT else Net.FLIGHT


## HOST SETTINGS > LEAD (list item 27): "human" = the host flies 01 and leads the flight (guests fill 02 on); "ai" = as ever,
## the host flies 04 and the AI keep 01. Read as hosting starts (Net.host). Tests: --lead=ai|human.
static func host_leads() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lead="):
			return a.substr(7) == "human"
	if Crash.testing:
		return false
	return String(Game.get_setting("host", "lead", "ai")) == "human"


## The DuckDNS subdomain as saved ("name" or "name.duckdns.org" -> "name"), "" if unset/invalid.
static func duck_domain() -> String:
	var d := String(Game.get_setting("host", "duck_domain", "")).strip_edges().to_lower().trim_suffix(".duckdns.org")
	return d if valid_domain(d) else ""


static func valid_domain(d: String) -> bool:
	var re := RegEx.create_from_string("^[a-z0-9][a-z0-9-]{0,62}$")
	return re.search(d) != null


static func valid_token(t: String) -> bool:
	var re := RegEx.create_from_string("^[A-Za-z0-9-]{8,64}$")
	return re.search(t) != null


static func upnp_enabled() -> bool:
	return bool(Game.get_setting("host", "upnp", true))


## The public list's addresses, in the order to try them: --master-urls=A,B (tests), --master=URL (tests and local
## runs), else data/master_server.json's "urls" array (or its single "url") outside test runs; [] = no public list.
## Only http(s), no trailing slash, no repeats.
static func master_urls() -> Array:
	var raw: Array = []
	var flag := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--master-urls="):
			raw = Array(a.substr(14).split(","))
			flag = true
		elif a.begins_with("--master=") and not flag:
			raw = [a.substr(9)]
			flag = true
	if not flag:
		if Crash.testing:
			return []
		if _file_urls == null:
			var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/master_server.json"))  # (the game's own: no mod may change it, Mods.NET_LOCKED)
			_file_urls = []
			if d is Dictionary:
				if d.get("urls") is Array:
					_file_urls.append_array(d["urls"])
				if d.get("url") != null and String(d["url"]) != "":
					_file_urls.append(d["url"])
		raw = _file_urls
	var out: Array = []
	for r in raw:
		var u := String(r).strip_edges().trim_suffix("/")
		if (u.begins_with("https://") or u.begins_with("http://")) and not u.contains(" ") and not out.has(u):
			out.append(u)
	return out


static var _file_urls = null  # data/master_server.json's list, read once
static var _master_cur := 0  # the address in use: the one that answered last (or the first); one for the whole session
static var _master_said := -1  # the one "MASTER: using" was logged for


## The public list's address now in use ("" = no public list).
static func master_url() -> String:
	var l := master_urls()
	return "" if l.is_empty() else String(l[mini(_master_cur, l.size() - 1)])


## A request to `url` never connected (no connection, DNS, TLS, timeout; not an HTTP error reply). Moves on to the
## next address and returns it ("" if there is only one, or `url` isn't the one in use: someone else moved on already).
static func master_failed(url: String) -> String:
	var l := master_urls()
	if l.size() < 2 or url != master_url():
		return master_url() if l.size() > 1 else ""
	_master_cur = (_master_cur + 1) % l.size()
	var nxt := String(l[_master_cur])
	LogBatch.out("MASTER: %s unreachable, trying %s" % [_host_of(url), _host_of(nxt)])
	return nxt


## `url` answered: it is the one to use from now on.
static func master_ok(url: String) -> void:
	var l := master_urls()
	var i := l.find(url)
	if i < 0:
		return
	_master_cur = i
	if _master_said != i:
		_master_said = i
		LogBatch.out("MASTER: using %s" % _host_of(url))


## The seconds to wait for a request to the list: shorter when there is another address to fall back to.
static func master_timeout(normal: float) -> float:
	return minf(normal, 5.0) if master_urls().size() > 1 else normal


## POST to the list (Punch.post) and, if it never connects, to the next address(es); -> {code, data} as Punch.post.
## `which` = IP.TYPE_IPV4 / IPV6.
static func master_post(parent: Node, path: String, data: Dictionary, which: int, timeout := 8.0) -> Dictionary:
	var r := {"code": 0, "data": {}}
	for _i in maxi(1, master_urls().size()):
		var url := master_url()
		if url == "":
			break
		r = await Punch.post(parent, url, path, data, which, master_timeout(timeout))
		if int(r["code"]) != 0:
			master_ok(url)
			break
		if master_failed(url) == "":
			break
	return r


## HOST SETTINGS "List this game publicly" (off by default). --master=URL
## counts as on, so a test can announce.
static func list_public() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--master="):
			return true
	return bool(Game.get_setting("host", "list_public", false))


# --- start / stop ---

## Before Net.host, when the game will be listed publicly: learn how our router shows this port (Punch.probe needs
## the port free). Takes up to 2 s; without it hosting works as before, with no knocking.
func prepare(port: int) -> void:
	_seen = {}
	if list_public() and master_url() != "" and not Punch.servers().is_empty():
		_seen = await Punch.probe(get_tree(), port)
		LogBatch.out("HOST port check: %s" % ("no answer" if int(_seen["port"]) == 0 else ("steady" if _seen["steady"] else "changes per destination")))


func start(port: int, extras := true) -> void:
	stop()
	active = true
	game_port = port
	_gen += 1
	_sid = Crypto.new().generate_random_bytes(8).hex_encode()
	_key = Crypto.new().generate_random_bytes(16).hex_encode()
	_waiting = false
	_reached = false
	_expanded = false
	_keep_t = 0.0
	if int(_seen.get("local", port)) != port:
		_seen = {}
	_ips = Array(_seen.get("ips", [])).duplicate()
	_addr_t = 0.0 if not _ips.is_empty() else ADDR_EVERY - 15.0  # (none yet: ask soon)
	_want_upnp = false
	lines = {"host": "", "upnp": "", "warn": "", "duck": "", "query": "", "list": "", "reach": ""}
	_sock = PacketPeerUDP.new()
	if _sock.bind(port + 1, "0.0.0.0") != OK:
		lines["query"] = "Status query: UDP %d is busy, so the server list can't see this game." % (port + 1)
		_sock = null
	else:
		_sock.set_broadcast_enabled(true)
	if Punch.ip6() != "":
		_sock6 = PacketPeerUDP.new()
		if _sock6.bind(port + 1, "::") != OK:
			_sock6 = null
	var test := Crash.testing or not extras
	if test:
		lines["upnp"] = "UPnP: skipped (test run)"
	elif not upnp_enabled():
		lines["upnp"] = "UPnP: off (HOST SETTINGS). Forward UDP %d-%d on your router for internet play." % [port, port + 1]
	else:
		_want_upnp = true
		_upnp_start()
	_duck_t = 0.0
	if test:
		lines["duck"] = "DuckDNS: skipped (test run)"
	else:
		_duck_update()
	_lan_t = LAN_EVERY  # announce at once
	_master = ""
	if master_url() == "":
		pass  # (no public list in this build, or a test run without --master)
	elif not list_public():
		lines["list"] = "Public list: off (HOST SETTINGS). Friends join by your address."
	elif _sock == null:
		lines["list"] = "Public list: not listed, because the status query port is busy."
	else:
		_master = master_url()
		_master_every = MASTER_EVERY
		_master_ph = ""
		_master_t = 0.0
		_master_due = true
		_master_host = _host_of(_master)
		if _master_host.is_valid_ip_address():
			_master_host = ""
		_master_ip = ""
	set_process(true)
	_show_overlay(true)
	LogBatch.out("HOST hosting on UDP %d (status query %d)%s" % [port, port + 1, "" if _sock else " - status query port busy"])
	_changed()


func stop() -> void:
	if not active:
		return
	active = false
	_want_upnp = false
	if _sock:
		_sock.close()
		_sock = null
	if _sock6:
		_sock6.close()
		_sock6 = null
	_punches = []
	_relayed = {}
	_seen = {}
	_ips = []
	if _http:
		_http.cancel_request()
	_duck_busy = false
	_master_leave()
	_upnp_release(false)
	set_process(false)
	_show_overlay(false)
	_changed()


func _exit_tree() -> void:
	_want_upnp = false
	if _thread:
		_thread.wait_to_finish()  # (a discovery in flight: at most a few seconds, at quit only)
		_thread = null
	_upnp_release(true)


func _changed() -> void:
	_refresh_overlay()
	status_changed.emit()


# --- per frame while hosting ---

func _process(dt: float) -> void:
	if _overlay and _overlay.visible:
		if _panel.visible != _overlay_wanted():
			_refresh_overlay()
		_place_overlay()  # (the chip above grows and shrinks)
	if _sock:
		_rate_t += dt
		if _rate_t >= 1.0:
			_rate_t = 0.0
			_rate.clear()
			_rate_total = 0
		var n := 0
		while _sock.get_available_packet_count() > 0 and n < 32:
			n += 1
			var pkt := _sock.get_packet()
			_answer(_sock, pkt, _sock.get_packet_ip(), _sock.get_packet_port())
		while _sock6 and _sock6.get_available_packet_count() > 0 and n < 64:
			n += 1
			var pkt6 := _sock6.get_packet()
			_answer(_sock6, pkt6, _sock6.get_packet_ip(), _sock6.get_packet_port())
		_lan_t += dt
		if _lan_t >= LAN_EVERY:
			_lan_t = 0.0
			_sock.set_dest_address("255.255.255.255", LAN_PORT)
			_sock.put_packet(MAGIC_LAN.to_ascii_buffer() + _info_bytes())
	if _master != "":
		_master_t += dt
		if _master_t >= _master_every:
			_master_t = 0.0
			_master_due = true
		_master_ph_t = _master_ph_t + dt if _master_ph != "" and Net.phase() != _master_ph else 0.0
		if _master_ph_t >= PHASE_HOLD and _master_t >= MASTER_GAP and not _master_due:
			_master_t = 0.0
			_master_due = true
		if _master_due and not _master_busy and _master_ready():
			_master_due = false
			_master_announce()
		_addr_t += dt
		if _addr_t >= ADDR_EVERY and _has_relay:
			_addr_t = 0.0
			_check_addresses()
	_keep_open(dt)
	_duck_t += dt
	if _duck_t >= DUCK_EVERY:
		_duck_t = 0.0
		if not Crash.testing:
			_duck_update()
	_ui_t += dt
	if _ui_t >= 0.5:
		_ui_t = 0.0
		_refresh_overlay()


## A status query: exactly QUERY_SIZE bytes starting "TSFQ" (padding the request keeps the
## reply from amplifying anything), within the rate limits. Anything else is ignored.
func _answer(sock: PacketPeerUDP, pkt: PackedByteArray, ip: String, from_port: int) -> void:
	if pkt.size() != QUERY_SIZE or pkt.slice(0, 4).get_string_from_ascii() != MAGIC_QUERY or ip == "" or from_port <= 0:
		return
	var c := int(_rate.get(ip, 0))
	if c >= RATE_PER_SEC or _rate_total >= RATE_TOTAL:
		return
	_rate[ip] = c + 1
	_rate_total += 1
	var out := MAGIC_INFO.to_ascii_buffer() + pkt.slice(4, 8) + _info_bytes()
	sock.set_dest_address(ip, from_port)
	sock.put_packet(out)
	if not _reached and not ip.contains(":") and private_kind(ip) == "" and ip != String(_seen.get("ip", "")):
		_reached = true
		LogBatch.out("HOST a player outside this network reached the status port")
		_reach_line()
		_changed()


func info() -> Dictionary:
	var d := {"n": String(Net.callsign).substr(0, 16), "v": Version.number().substr(0, 24), "p": Net.NET_PROTOCOL,
		"c": Net.roster.size(), "m": Net.wing_cap(), "ph": Net.phase(), "pw": Net._password != "", "gp": game_port,
		"cg": Causality.who(), "eq": Mods.mp_key(), "vw": MpView.rule()}  # (the server list's CAUSALITY column and MODS DIFFER: a player 2026-12-17; VIEW, 2026-12-19)
	if d["ph"] == "sortie" and JoinRun.open():
		d["jo"] = 1  # (an operation being flown that a player can join: scripts/join_run.gd)
	if Mods.code_mod() != "":
		d["cm"] = 1  # (a game running scripts that aren't the game's: Mods.code_mod; the server list's CODE MOD, 2026-12-19)
	return d


func _info_bytes() -> PackedByteArray:
	var b := JSON.stringify(info()).to_utf8_buffer()
	return b if b.size() <= INFO_MAX - 8 else b.slice(0, INFO_MAX - 8)  # (a cut reply just fails to parse)


# --- the client side of the protocol (ServerBrowser) ---

static func make_query(nonce: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(QUERY_SIZE)
	b.fill(0)
	var m := MAGIC_QUERY.to_ascii_buffer()
	for i in 4:
		b[i] = m[i]
	b.encode_u32(4, nonce)
	return b


## A "TSFI" reply -> {nonce, info}, or {} if it isn't one.
static func parse_reply(pkt: PackedByteArray) -> Dictionary:
	if pkt.size() < 10 or pkt.size() > INFO_MAX or pkt.slice(0, 4).get_string_from_ascii() != MAGIC_INFO:
		return {}
	var inf := clean_info(pkt.slice(8).get_string_from_utf8())
	return {} if inf.is_empty() else {"nonce": pkt.decode_u32(4), "info": inf}


## A "TSFL" LAN announcement -> info, or {}.
static func parse_lan(pkt: PackedByteArray) -> Dictionary:
	if pkt.size() < 6 or pkt.size() > INFO_MAX or pkt.slice(0, 4).get_string_from_ascii() != MAGIC_LAN:
		return {}
	return clean_info(pkt.slice(4).get_string_from_utf8())


## The info JSON, checked field by field (anything off -> {}).
static func clean_info(text: String) -> Dictionary:
	var d = JSON.parse_string(text)
	if not d is Dictionary:
		return {}
	var gp := int(d.get("gp", 0)) if (d.get("gp", 0) is float or d.get("gp", 0) is int) else 0
	if gp <= 0 or gp > 65534:
		return {}
	return {"n": String(d.get("n", "?")).substr(0, 16), "v": String(d.get("v", "?")).substr(0, 24),
		"p": int(d.get("p", 0)) if d.get("p", 0) is float else 0, "c": clampi(int(d.get("c", 0)) if d.get("c", 0) is float else 0, 0, 99),
		"m": clampi(int(d.get("m", 4)) if d.get("m", 4) is float else 4, 1, 99),
		"ph": "sortie" if String(d.get("ph", "")) == "sortie" else "lounge", "pw": d.get("pw", false) == true, "gp": gp,
		"jo": 1 if d.get("jo") is float and d["jo"] == 1.0 else 0,  # (on a sortie a player can join: JoinRun)
		# (-1 and "?": it doesn't say, as from a public list that doesn't pass them on)
		"cg": clampi(int(d["cg"]), Causality.OFF, Causality.ALL) if d.get("cg") is float else -1,
		"vw": clampi(int(d["vw"]), MpView.ANY, MpView.THIRD) if d.get("vw") is float else -1,
		"eq": d["eq"] if d.get("eq") is String and (d["eq"] == "" or (d["eq"].length() <= 16 and d["eq"].is_valid_hex_number())) else "?"}


## "" for a public IPv4 address, else what kind of private/shared address it is.
static func private_kind(ip: String) -> String:
	var o := ip.split(".")
	if o.size() != 4:
		return "unknown"
	var a := int(o[0])
	var b := int(o[1])
	if a == 10 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168):
		return "private"
	if a == 100 and b >= 64 and b <= 127:
		return "shared (100.64/10)"
	if a == 127 or (a == 169 and b == 254) or a == 0:
		return "local"
	return ""


# --- UPnP (a worker thread; the UI never waits on the router) ---

func _upnp_start() -> void:
	if _thread != null or not _want_upnp or not _mapped.is_empty():
		return  # busy (the job's end starts us again if still wanted)
	lines["upnp"] = "UPnP: asking your router to open UDP %d-%d ..." % [game_port, game_port + 1]
	_thread = Thread.new()
	_thread.start(_upnp_job.bind([game_port, game_port + 1]))


func _upnp_job(ports: Array) -> void:
	var r := {"ok": false, "ports": ports, "mapped": [], "err": ""}
	var u := UPNP.new()
	var err := u.discover(2000, 2, "InternetGatewayDevice")
	var gw: UPNPDevice = u.get_gateway() if err == UPNP.UPNP_RESULT_SUCCESS else null
	if gw == null or not gw.is_valid_gateway():
		r["err"] = "no UPnP router answered"
	else:
		r["ext"] = u.query_external_address()
		var mapped := []
		for p in ports:
			var e := u.add_port_mapping(p, p, UPNP_DESC, "UDP", 0)
			if e == UPNP.UPNP_RESULT_SUCCESS:
				mapped.append(p)
			else:
				r["err"] = "the router refused (code %d)" % e
		r["mapped"] = mapped
		r["ok"] = mapped.size() == ports.size()
		r["upnp"] = u
	_upnp_done.call_deferred(r)


func _upnp_done(r: Dictionary) -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	if r.has("upnp"):
		_upnp = r["upnp"]
		_mapped = r["mapped"]
	if not active or not _want_upnp:
		_upnp_release(false)  # hosting stopped while we were asking
		return
	var a: int = r["ports"][0]
	if r["ok"]:
		lines["upnp"] = "UPnP: router opened UDP %d-%d" % [a, a + 1]
	else:
		lines["upnp"] = "UPnP unavailable (%s): enable UPnP on your router or forward UDP %d-%d manually" % [r["err"], a, a + 1]
	LogBatch.out("HOST UPnP: %s" % ("opened UDP %d-%d" % [a, a + 1] if r["ok"] else "unavailable - " + String(r["err"])))
	var ext := String(r.get("ext", ""))
	lines["warn"] = ""
	if ext != "":
		var kind := private_kind(ext)
		if kind != "":
			lines["warn"] = ("WARNING: your router's internet address is %s: your internet provider uses carrier-grade NAT, "
				+ "so friends over the internet can't connect without a relay or VPN (LAN play still works).") % ("a " + kind + " one" if kind != "unknown" else "unreadable")
			LogBatch.out("HOST UPnP: carrier-grade NAT suspected (router's internet address is %s)" % kind)
		elif String(_seen.get("ip", "")) != "" and _seen["ip"] != ext:
			lines["warn"] = ("WARNING: the internet sees you on a different address from your router's, so there is another router in "
				+ "between (your provider's, or a second one at home). Opening ports on yours won't be enough.")
			LogBatch.out("HOST UPnP: the router's address isn't the one the internet sees")
	_changed()


## Drops our port mappings (sync: right now, at quit; else on the worker thread).
func _upnp_release(sync: bool) -> void:
	if _upnp == null or _mapped.is_empty():
		return
	var u := _upnp
	var ports := _mapped.duplicate()
	_upnp = null
	_mapped = []
	if sync or _thread != null:
		if _thread != null:
			_thread.wait_to_finish()
			_thread = null
		for p in ports:
			u.delete_port_mapping(p, "UDP")
		LogBatch.out("HOST UPnP: closed UDP %s" % str(ports))
		return
	_thread = Thread.new()
	_thread.start(func():
		for p in ports:
			u.delete_port_mapping(p, "UDP")
		_release_done.call_deferred(ports))


func _release_done(ports: Array) -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	LogBatch.out("HOST UPnP: closed UDP %s" % str(ports))
	if active and _want_upnp:
		_upnp_start()  # hosting again already


## --upnp-test: find the router and print what it says; maps nothing. Quits when done.
func upnp_test() -> void:
	LogBatch.out("UPNP TEST: looking for a UPnP router (a few seconds) ...")
	var t := Thread.new()
	t.start(func():
		var u := UPNP.new()
		var err := u.discover(2000, 2, "InternetGatewayDevice")
		var out := ["UPNP TEST: discover result %d (%s), %d device(s)" % [err, "success" if err == UPNP.UPNP_RESULT_SUCCESS else "failed", u.get_device_count()]]
		var gw: UPNPDevice = u.get_gateway() if err == UPNP.UPNP_RESULT_SUCCESS else null
		if gw == null:
			out.append("UPNP TEST: no internet gateway answered. UPnP is off on the router (or blocked): forward UDP %d-%d by hand." % [Net.PORT, Net.PORT + 1])
		else:
			out.append("UPNP TEST: gateway valid=%s igd_status=%d" % [gw.is_valid_gateway(), gw.igd_status])
			var ext := u.query_external_address()
			var kind := private_kind(ext) if ext != "" else "unreadable"
			var masked := ext.get_slice(".", 0) + ".x.x.x" if ext != "" else "?"
			out.append("UPNP TEST: router's internet address %s -> %s" % [masked, "PUBLIC: internet hosting should work" if kind == "" else kind + ": CARRIER-GRADE NAT, friends over the internet can't connect without a relay"])
			out.append("UPNP TEST: nothing was mapped (test only). HOST WING maps UDP %d-%d as \"%s\"." % [Net.PORT, Net.PORT + 1, UPNP_DESC])
		return out)
	while t.is_alive():
		await get_tree().create_timer(0.1).timeout
	for l in t.wait_to_finish():
		print(l)
	get_tree().quit()


# --- DuckDNS ---

func _duck_update() -> void:
	var dom := duck_domain()
	var tok := String(Game.get_setting("host", "duck_token", "")).strip_edges()
	if dom == "" and tok == "":
		lines["duck"] = "DuckDNS: not set up (optional: HOST SETTINGS)"
		_changed()
		return
	if dom == "" or not valid_token(tok):
		lines["duck"] = "DuckDNS: the subdomain or token looks wrong (HOST SETTINGS)"
		_changed()
		return
	if _duck_busy:
		return
	Crash.add_secret(tok)
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = 15.0
		add_child(_http)
		_http.request_completed.connect(_duck_done)
	_duck_busy = true
	if _http.request("https://www.duckdns.org/update?domains=%s&token=%s&ip=" % [dom.uri_encode(), tok.uri_encode()]) != OK:
		_duck_busy = false
		lines["duck"] = "DuckDNS: couldn't send the update (will retry)"
		_changed()


func _duck_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_duck_busy = false
	if not active:
		return
	var text := body.get_string_from_utf8().strip_edges().substr(0, 8)
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and text.begins_with("OK"):
		lines["duck"] = "DuckDNS: %s.duckdns.org points here (OK)" % duck_domain()
	elif result == HTTPRequest.RESULT_SUCCESS and text.begins_with("KO"):
		lines["duck"] = "DuckDNS: KO - check the subdomain and token in HOST SETTINGS"
	else:
		lines["duck"] = "DuckDNS: couldn't reach duckdns.org (will retry in 5 min)"
	LogBatch.out("HOST DuckDNS: %s" % ("OK" if text.begins_with("OK") else ("KO" if text.begins_with("KO") else "no answer (result %d, HTTP %d)" % [result, code])))
	_changed()


# --- the public list (tools/master_server) ---

func _master_node() -> HTTPRequest:
	if _master_http == null:
		_master_http = HTTPRequest.new()
		_master_http.timeout = master_timeout(10.0)
		add_child(_master_http)
		_master_http.request_completed.connect(_master_done)
	return _master_http


## "name" out of "https://name:port/path".
static func _host_of(url: String) -> String:
	return url.get_slice("://", 1).get_slice("/", 0).get_slice(":", 0)


## The public list shows the address we ask from, and the JOIN panel can only use IPv4 ones (our sockets are
## IPv4). Left to itself the engine takes whichever address the PC offers first, IPv6 where there is one, and the
## game would be listed where nobody sees it. So look the list's name up as IPv4 ourselves. True = ready to ask.
func _master_ready() -> bool:
	if _master_host == "" or _master_ip != "":
		return true
	if _master_rid == IP.RESOLVER_INVALID_ID:
		_master_rid = IP.resolve_hostname_queue_item(_master_host, IP.TYPE_IPV4)
		return false
	var st := IP.get_resolve_item_status(_master_rid)
	if st == IP.RESOLVER_STATUS_WAITING:
		return false
	if st == IP.RESOLVER_STATUS_DONE:
		_master_ip = IP.get_resolve_item_address(_master_rid)
	IP.erase_resolve_item(_master_rid)
	_master_rid = IP.RESOLVER_INVALID_ID
	if _master_ip != "":
		return true
	IP.clear_cache(_master_host)
	_master_due = false
	_master_failed("no answer")
	_master_next()
	_changed()
	return false


## POST to that IPv4 address, with the site's name in the Host header and in the certificate check.
func _master_post(url: String, path: String, data: Dictionary) -> bool:
	var n := _master_node()
	var heads := PackedStringArray(["Content-Type: application/json"])
	if _master_host != "":
		var site := url.get_slice("://", 1).get_slice("/", 0)
		heads.append("Host: " + site)
		url = url.replace("://" + _master_host, "://" + _master_ip)
		n.set_tls_options(TLSOptions.client(null, _master_host))
	return n.request(url + path, heads, HTTPClient.METHOD_POST, JSON.stringify(data)) == OK


func _master_announce() -> void:
	if _master == "" or _master_busy:
		return
	_master_busy = true
	var i := info()
	_master_ph = i["ph"]
	var d := {"port": game_port, "name": String(Net.callsign).strip_edges().substr(0, 32), "ver": Version.number().substr(0, 24),
		"proto": Net.NET_PROTOCOL, "sid": _sid, "key": _key, "hide": true, "mport": int(_seen["port"]) if _seen.get("steady", false) else 0,
		"st": {"c": i["c"], "m": i["m"], "ph": i["ph"], "pw": i["pw"], "cg": i["cg"], "eq": i["eq"], "vw": i["vw"]}.merged({"jo": 1} if i.has("jo") else {})}
	if not _ips.is_empty():
		d["uip"] = _ips.duplicate()
	if Punch.ip6() != "":
		# (over IPv6 too, so the list knows that address; the port there is the game's own)
		Punch.post(self, _master, "/announce", d.merged({"mport": game_port}, true), IP.TYPE_IPV6)
	if not _master_post(_master, "/announce", d):
		_master_busy = false
		lines["list"] = "Public list: couldn't send (will retry)"
		_changed()


func _master_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_master_busy = false
	if _master == "":
		return  # (the answer to a leave, or to an announce cut short by stopping)
	var d = JSON.parse_string(body.get_string_from_utf8()) if body.size() > 0 and body.size() < 4096 else null
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and d is Dictionary and bool(d.get("ok", false)):
		_master_every = clampf(float(d.get("every", MASTER_EVERY)), 30.0, 300.0)
		master_ok(_master)
		_master_hops = 0
		if not String(lines["list"]).begins_with("Public list: listed"):
			LogBatch.out("HOST public list: listed (every %d s)" % int(_master_every))
		lines["list"] = "Public list: listed - anyone with the game can see this game"
		# (an older list doesn't know introductions: then nobody can knock)
		var seen_as := String(d.get("ip", ""))
		if _seen.get("steady", false) and seen_as != "" and not seen_as.contains(":") and seen_as != String(_seen["ip"]):
			_seen["steady"] = false  # more than one internet address: the list would send guests to the wrong one
			LogBatch.out("HOST port check: the provider uses more than one address for us")
		_has_relay = bool(d.get("relay", false))
		if bool(d.get("intro", false)) and not _waiting:
			_wait_for_knocks()
		_reach_line()
	elif result == HTTPRequest.RESULT_SUCCESS and code == 429 and d is Dictionary and String(d.get("error", "")) == "too_soon":
		pass  # (a double announce: the next one counts)
	else:
		var why := "no answer"
		if d is Dictionary and d.has("error"):
			why = String(d["error"]).substr(0, 32)
		elif result == HTTPRequest.RESULT_SUCCESS:
			why = "HTTP %d" % code
		if result != HTTPRequest.RESULT_SUCCESS and _master_host != "":
			_master_ip = ""  # (the site may have moved: look it up again)
			IP.clear_cache(_master_host)
		_master_failed(why)
	_changed()


## The list's address never connected: announce again at once to the next one, if the build has another.
func _master_next() -> void:
	var nxt := master_failed(_master)
	if nxt == "":
		return
	_master = nxt
	_master_host = _host_of(nxt)
	if _master_host.is_valid_ip_address():
		_master_host = ""
	_master_ip = ""
	if _master_rid != IP.RESOLVER_INVALID_ID:
		IP.erase_resolve_item(_master_rid)
		_master_rid = IP.RESOLVER_INVALID_ID
	_master_hops += 1
	_master_due = _master_hops < master_urls().size()  # (all of them failed in a row: the 10 s retry, not a loop)


func _master_failed(why: String) -> void:
	LogBatch.out("HOST public list: not listed (%s)" % why)
	lines["list"] = "Public list: not listed (%s; will retry)" % why
	# Retry in 10 s, not a full minute: hosting usually starts just before a scene loads, and a
	# long loading frame can time the first request out before it ever connects.
	_master_t = maxf(_master_t, _master_every - 10.0)


## Tell the master we've stopped. Fire and forget: if it never arrives the entry times out (~2.5 min).
func _master_leave() -> void:
	if _master == "":
		return
	var url := _master
	_master = ""
	_master_due = false
	if _master_rid != IP.RESOLVER_INVALID_ID:
		IP.erase_resolve_item(_master_rid)
		_master_rid = IP.RESOLVER_INVALID_ID
	_master_node().cancel_request()
	_master_busy = false
	if _master_host != "" and _master_ip == "":
		return  # (never got as far as being listed)
	_master_busy = _master_post(url, "/leave", {"port": game_port})
	if Punch.ip6() != "":
		Punch.post(self, url, "/leave", {"port": game_port}, IP.TYPE_IPV6)
	LogBatch.out("HOST public list: left")


# --- letting friends in without open ports (scripts/punch.gd) ---

## Asks the address-check servers again, from a spare port, what our addresses are now (a provider can move us to
## another during a long evening); the newest go first, ADDR_KEEP kept.
func _check_addresses() -> void:
	if _addr_busy or Punch.servers().is_empty():
		return
	_addr_busy = true
	var gen := _gen
	var s := await Punch.probe(get_tree())
	_addr_busy = false
	if gen != _gen or not active:
		return
	var ips: Array = s["ips"].duplicate()
	for ip in _ips:
		if not ips.has(ip):
			ips.append(ip)
	_ips = ips.slice(0, ADDR_KEEP)


## Can a friend knock? Over IPv4 the port must be steady; IPv6 and the relay always can.
func can_let_in() -> bool:
	return _waiting and (bool(_seen.get("steady", false)) or Punch.ip6() != "" or _has_relay)


## Who a player at this address is: themselves, or the guest behind it if it's one of the relay's (kicks and the
## wrong-password lockout go by this, and everyone on the relay shares its address).
func who(ip: String, port: int) -> String:
	return _relayed.get("%s:%d" % [ip, port], ip)


func _reach_line() -> void:
	if _reached:
		lines["reach"] = "A player outside your network has reached this PC: your ports are open."
	elif can_let_in():
		lines["reach"] = "Friends can join even if your router's ports are closed. If one can't: see the FAQ, MULTIPLAYER."
	else:
		lines["reach"] = "Being listed doesn't mean friends can connect. If they see OFFLINE: see the FAQ, MULTIPLAYER."


## One request at a time left open at the list while we host; each ends with whoever knocked, or with nobody.
const WAIT_S := 32.0  # (the list answers within 25 s: past this the line's dead, and knocks go down it unheard)


func _wait_for_knocks() -> void:
	var gen := _gen
	_waiting = true
	while gen == _gen and active and _master != "":
		var r := await Punch.post(self, _master, "/wait", {"sid": _sid, "key": _key}, IP.TYPE_IPV4, WAIT_S)
		if gen != _gen or not active:
			return
		if int(r["code"]) == 200:
			var ks = r["data"].get("knocks")
			for k in (ks if ks is Array else []):
				if k is Dictionary:
					_knocked(String(k.get("ip", "")), int(k.get("port", 0)), String(k.get("from", "")))
		elif int(r["code"]) in [403, 404]:
			break  # (the list has restarted and forgotten us: the next announce starts this again)
		else:
			await get_tree().create_timer(5.0).timeout
	if gen == _gen:
		_waiting = false
		_reach_line()
		_changed()


func _knocked(ip: String, port: int, from: String) -> void:
	if not ip.is_valid_ip_address() or port < 1024 or port > 65535 or _punches.size() >= 8:
		return
	if not Crash.testing and not (Punch.global6(ip) if ip.contains(":") else private_kind(ip) == ""):
		return
	if from != "":
		_relayed["%s:%d" % [ip, port]] = from
	LogBatch.out("HOST a pilot is knocking (%s): letting them in" % ("relay" if from != "" else ("IPv6" if ip.contains(":") else "IPv4")))
	for p in _punches:
		if p["ip"] == ip and int(p["port"]) == port:
			p["left"] = PUNCH_COUNT  # (the same guest knocking again)
			return
	_punches.append({"ip": ip, "port": port, "left": PUNCH_COUNT})
	_punch_t = PUNCH_EVERY


func _keep_open(dt: float) -> void:
	var mp := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if mp == null or mp.host == null:
		return
	if _waiting and _seen.get("steady", false):
		_keep_t += dt
		if _keep_t >= KEEP_EVERY:
			_keep_t = 0.0
			mp.host.socket_send(_seen["server"][0], _seen["server"][1], Punch.request())  # (ENet drops the answer)
	if _punches.is_empty():
		return
	_punch_t += dt
	if _punch_t < PUNCH_EVERY:
		return
	_punch_t = 0.0
	for p in _punches:
		mp.host.socket_send(p["ip"], p["port"], Punch.PACKET.to_ascii_buffer())
		p["left"] -= 1
	_punches = _punches.filter(func(p): return p["left"] > 0)


# --- the status overlay (lounge / menu, while hosting) ---

func _show_overlay(on: bool) -> void:
	if on and _overlay == null:
		_overlay = CanvasLayer.new()
		_overlay.layer = 40
		add_child(_overlay)
		_panel = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.02, 0.04, 0.07, 0.72)
		sb.set_content_margin_all(6)
		_panel.add_theme_stylebox_override("panel", sb)
		_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.add_child(_panel)
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.add_child(col)
		_toggle = Button.new()
		_toggle.flat = true
		_toggle.focus_mode = Control.FOCUS_NONE  # (Space / Enter in the base must not press it)
		_toggle.size_flags_horizontal = Control.SIZE_SHRINK_END
		_toggle.add_theme_font_override("font", Game.font)
		_toggle.add_theme_font_size_override("font_size", 12)
		_toggle.pressed.connect(func():
			_expanded = not _expanded
			_refresh_overlay())
		col.add_child(_toggle)
		_label = Label.new()
		_label.add_theme_font_override("font", Game.font)
		_label.add_theme_font_size_override("font_size", 12)
		_label.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0, 0.9))
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_label.custom_minimum_size = Vector2(380, 0)
		col.add_child(_label)
	if _overlay:
		_overlay.visible = on
	_refresh_overlay()


func _refresh_overlay() -> void:
	if _overlay == null or not _overlay.visible:
		return
	_panel.visible = _overlay_wanted()
	var dom := duck_domain()
	var lost := Net.lost_line() if _panel.visible else ""
	var t := ""
	if _expanded:
		t = "port %d   pilots %d/%d   password %s   %s" % [game_port, Net.roster.size(), Net.wing_cap(),
			"ON" if Net._password != "" else "OFF", "IN SORTIE" if Net.phase() == "sortie" else "LOUNGE"]
		if _master != "":
			t += "\nFriends find this game in JOIN WING"
		else:
			t += "\nFriends add: %s  (port %d)" % [(dom + ".duckdns.org") if dom != "" else "your public IP", game_port]
		for k in ["upnp", "warn", "duck", "query", "list", "reach"]:
			if String(lines[k]) != "":
				t += "\n" + String(lines[k])
	if lost != "":
		t += ("\n" if t != "" else "") + lost
	_toggle.text = "HOSTING  [-]" if _expanded else "HOSTING  %d/%d  [+]" % [Net.roster.size(), Net.wing_cap()]
	_label.text = t
	_label.visible = t != ""
	var tint := Color(1.0, 0.55, 0.3) if String(lines["warn"]) != "" else Color(0.45, 0.85, 1.0, 0.9)
	_label.add_theme_color_override("font_color", tint)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		_toggle.add_theme_color_override(c, tint)
	_panel.offset_left = -8
	_panel.offset_right = -8
	_place_overlay()


## Not in a sortie, nor over a screen of the base (ChibiLobby.corner_taken).
func _overlay_wanted() -> bool:
	var cs := get_tree().current_scene
	return active and not (cs and (cs.scene_file_path.ends_with("main.tscn") or (cs.has_method("corner_taken") and cs.corner_taken())))


## Under the R&D chip, or in the corner without one.
func _place_overlay() -> void:
	var top := maxf(8.0, _board_bottom() + 6.0)
	_panel.offset_top = top
	_panel.offset_bottom = top  # (no height of its own: the container is as small as what it shows)


## Where Xinba's R&D chip ends; 0 with his mod off or the chip elsewhere.
func _board_bottom() -> float:
	var research := get_node_or_null("/root/Xinba/XinbaResearch")
	return research.board.chip_bottom() if research else 0.0


## Where the column above a nearby pilot's card ends: this box while it shows (a host's), else the chip.
func column_bottom() -> float:
	if _overlay and _overlay.visible and _panel.visible:
		return _panel.offset_top + _panel.size.y
	return _board_bottom()
