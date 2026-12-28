class_name Punch
extends RefCounted
## Joining a host whose router lets nobody in, with no ports opened (UDP hole punching). Used by Hosting (the
## host's side) and ServerBrowser (the guest's), through the public list's introductions (tools/master_server).
##
## A home router drops packets from strangers, but lets through answers to what its own PCs send. So:
##   1. Each side asks two public address-check (STUN) servers "what port do you see me on?" from the very port
##      the game is about to use (probe). The same port from both = a router this works with ("steady").
##   2. The host gives that port to the public list and leaves a request open there (/wait).
##   3. The guest sends the list its own port (/knock) and starts an ordinary ENet connection to the host's.
##   4. The host, told who is knocking, sends a few small packets to the guest from the game's own socket. Both
##      routers have now seen a packet go out to the other side, so both let the other's in.
## The game then talks PC to PC as always: nothing is relayed. It can't work when a side's router or provider
## gives every destination a different port (not steady), or a firewall drops all of it.
##
## For those the guest goes through a relay instead, if the list has one (scripts/relay.gd).
##
## IPv6 needs no port check (no address sharing, the port stays the same), only step 4 to get past the routers.
##
## Test flags: --stun=IP:PORT,IP:PORT (test runs never ask the real servers), --ip6=ADDR (pretend this is the
## PC's internet IPv6 address, e.g. ::1), --no-direct (the server list ignores status replies, so JOIN must knock).

const SERVERS := [["stun.cloudflare.com", 3478], ["stun.l.google.com", 19302]]
const COOKIE := 0x2112A442
const PROBE_TIME := 2.0
const RESEND := 0.4
const PACKET := "TSFP"  # the host's opening packet: too short and odd for ENet, which drops it


static func _arg(name: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return ""


static func no_direct() -> bool:
	return "--no-direct" in OS.get_cmdline_user_args()


static func servers() -> Array:
	var a := _arg("--stun")
	if a != "":
		return Array(a.split(",")).map(func(s: String): return [s.get_slice(":", 0), int(s.get_slice(":", 1))])
	return [] if Crash.testing else SERVERS


## This PC's internet IPv6 address, "" if it has none.
static func ip6() -> String:
	var a := _arg("--ip6")
	if a != "":
		return a
	if Crash.testing:
		return ""
	for ip in IP.get_local_addresses():
		if global6(ip):
			return ip
	return ""


## 2000::/3: the only IPv6 addresses the internet can reach.
static func global6(ip: String) -> bool:
	return ip.contains(":") and ip.get_slice(":", 0).length() == 4 and ip[0] in ["2", "3"]


# --- what the internet sees (STUN, RFC 8489: a binding request and its XOR-MAPPED-ADDRESS) ---

static func request() -> PackedByteArray:
	var b := PackedByteArray([0, 1, 0, 0, 0x21, 0x12, 0xA4, 0x42])
	b.append_array(Crypto.new().generate_random_bytes(12))
	return b


## The answer to `req` -> {ip, port}, or {} if it isn't one.
static func parse(pkt: PackedByteArray, req: PackedByteArray) -> Dictionary:
	if pkt.size() < 20 or pkt[0] != 1 or pkt[1] != 1 or pkt.slice(4, 20) != req.slice(4, 20):
		return {}
	var at := 20
	while at + 4 <= pkt.size():
		var kind := (pkt[at] << 8) | pkt[at + 1]
		var size := (pkt[at + 2] << 8) | pkt[at + 3]
		if kind == 0x0020 and size == 8 and at + 12 <= pkt.size() and pkt[at + 5] == 1:
			var o := PackedStringArray()
			for i in 4:
				o.append(str(pkt[at + 8 + i] ^ req[4 + i]))
			return {"ip": ".".join(o), "port": ((pkt[at + 6] << 8) | pkt[at + 7]) ^ (COOKIE >> 16)}
		at += 4 + ((size + 3) & ~3)
	return {}


## Ask both servers from UDP `local` (0 = any free port) and let the port go again, for ENet to take over: the
## router remembers it. -> {local, ip, port, steady, server: [ip, port], ips: every address they saw}; port 0 = nobody answered.
static func probe(tree: SceneTree, local := 0) -> Dictionary:
	var out := {"local": 0, "ip": "", "port": 0, "steady": false, "server": [], "ips": []}
	var asks: Array = servers().map(func(s): return {"host": s[0], "port": s[1], "ip": s[0] if String(s[0]).is_valid_ip_address() else "",
		"rid": IP.RESOLVER_INVALID_ID, "req": request(), "sent": -1.0, "got": {}})
	var sock := PacketPeerUDP.new()
	if sock.bind(local, "0.0.0.0") != OK:
		return out
	out["local"] = sock.get_local_port()
	for a in asks:
		if a["ip"] == "":
			a["rid"] = IP.resolve_hostname_queue_item(a["host"], IP.TYPE_IPV4)
	var t0 := Time.get_ticks_msec()
	while not asks.is_empty():
		var t := (Time.get_ticks_msec() - t0) / 1000.0
		if t > PROBE_TIME or asks.all(func(a): return not a["got"].is_empty()):
			break
		for a in asks:
			if a["rid"] != IP.RESOLVER_INVALID_ID and IP.get_resolve_item_status(a["rid"]) != IP.RESOLVER_STATUS_WAITING:
				a["ip"] = IP.get_resolve_item_address(a["rid"]) if IP.get_resolve_item_status(a["rid"]) == IP.RESOLVER_STATUS_DONE else ""
				IP.erase_resolve_item(a["rid"])
				a["rid"] = IP.RESOLVER_INVALID_ID
			if a["ip"] != "" and a["got"].is_empty() and (a["sent"] < 0.0 or t - a["sent"] > RESEND):
				a["sent"] = t
				sock.set_dest_address(a["ip"], a["port"])
				sock.put_packet(a["req"])
		while sock.get_available_packet_count() > 0:
			var pkt := sock.get_packet()
			for a in asks:
				var r := parse(pkt, a["req"])
				if not r.is_empty():
					a["got"] = r
		await tree.process_frame
	for a in asks:
		if a["rid"] != IP.RESOLVER_INVALID_ID:
			IP.erase_resolve_item(a["rid"])
	sock.close()
	var got := asks.filter(func(a): return not a["got"].is_empty())
	if not got.is_empty():
		out.merge(got[0]["got"], true)
		out["server"] = [got[0]["ip"], got[0]["port"]]
		# (one answer only: give it the benefit of the doubt)
		out["steady"] = got.all(func(a): return a["got"] == got[0]["got"])
		for a in got:
			if not out["ips"].has(a["got"]["ip"]):
				out["ips"].append(a["got"]["ip"])
	return out


## The guest's half, once the host has been told: from `local`, send the opening packet to the host and listen for its
## own. -> [ip, port] it came from (the way is open: connect there, from `local`), or [] after `time` s.
static func reach(tree: SceneTree, local: int, ip: String, port: int, time := 4.0) -> Array:
	var sock := PacketPeerUDP.new()
	if sock.bind(local, "::" if ip.contains(":") else "0.0.0.0") != OK or sock.set_dest_address(ip, port) != OK:
		return []
	var out := []
	var t0 := Time.get_ticks_msec()
	var sent := -1000
	while out.is_empty() and Time.get_ticks_msec() - t0 < time * 1000.0:
		if Time.get_ticks_msec() - sent > 200:
			sent = Time.get_ticks_msec()
			sock.put_packet(PACKET.to_ascii_buffer())
		while sock.get_available_packet_count() > 0:
			var pkt := sock.get_packet()
			if pkt == PACKET.to_ascii_buffer() and sock.get_packet_ip() == sock_ip(ip):
				out = [ip, sock.get_packet_port()]
		await tree.process_frame
	sock.close()
	return out


## An address written the way PacketPeerUDP gives it back (IPv6 has several spellings).
static func sock_ip(ip: String) -> String:
	return IP.resolve_hostname(ip, IP.TYPE_ANY) if ip.contains(":") else ip


# --- asking the public list over IPv4 or IPv6, whichever is wanted ---

## POST `data` to url + path over `type` -> {code, data}; code 0 = it never got there. The list passes on the
## address it saw us on, so which of the two we use matters.
static func post(parent: Node, url: String, path: String, data: Dictionary, type: int, timeout := 8.0) -> Dictionary:
	var out := {"code": 0, "data": {}}
	var site := url.get_slice("://", 1).get_slice("/", 0)
	var name := site.get_slice(":", 0)
	var ip := name
	if not name.is_valid_ip_address():
		var rid := IP.resolve_hostname_queue_item(name, type as IP.Type)
		var t0 := Time.get_ticks_msec()
		while IP.get_resolve_item_status(rid) == IP.RESOLVER_STATUS_WAITING and Time.get_ticks_msec() - t0 < 4000:
			await parent.get_tree().process_frame
		ip = IP.get_resolve_item_address(rid) if IP.get_resolve_item_status(rid) == IP.RESOLVER_STATUS_DONE else ""
		IP.erase_resolve_item(rid)
	if ip == "" or ip.contains(":") != (type == IP.TYPE_IPV6):
		return out
	var h := HTTPRequest.new()
	h.timeout = timeout
	h.body_size_limit = 16 * 1024
	parent.add_child(h)
	if url.begins_with("https://"):
		h.set_tls_options(TLSOptions.client(null, name))
	var to := url.replace("://" + name, "://" + ("[%s]" % ip if ip.contains(":") else ip))
	if h.request(to + path, PackedStringArray(["Content-Type: application/json", "Host: " + site]), HTTPClient.METHOD_POST, JSON.stringify(data)) == OK:
		var r: Array = await h.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS:
			out["code"] = r[1]
			var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
			if d is Dictionary:
				out["data"] = d
	h.queue_free()
	return out
