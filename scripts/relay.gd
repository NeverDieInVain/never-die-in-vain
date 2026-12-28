class_name Relay
extends RefCounted
## The last way to a host nobody can reach (scripts/punch.gd tries the direct ones first): through a relay, Cloudflare's
## TURN service (RFC 8656 over UDP). Only the guest talks TURN. It's given an address on the relay; the host, told that
## address by the public list, sends to it from the game's own socket like to any knocking guest, and from then on
## sees an ordinary player there.
##
##   guest's ENet <-> 127.0.0.1 (_near) <-> this thread <-> _far <-> the relay <-> the host
##
## Its own thread, so the game's frames (and long loads) don't hold packets up. The keys come from the public list
## (/relay), for one game, for a few hours; the relay costs money past a monthly free amount, so it's never the first
## choice. Owned by Net.relay while a relayed game lasts (Net.leave / join / host close it).

const COOKIE := 0x2112A442
const CHANNEL := 0x4000
const RENEW := 200.0  # s: permissions last 5 minutes, channels and the address 10
const RESEND := 0.5
const A_USER := 0x0006
const A_INTEGRITY := 0x0008
const A_ERROR := 0x0009
const A_CHANNEL := 0x000C
const A_LIFETIME := 0x000D
const A_PEER := 0x0012
const A_DATA := 0x0013
const A_REALM := 0x0014
const A_NONCE := 0x0015
const A_RELAYED := 0x0016
const A_TRANSPORT := 0x0019

var near_port := 0  # ENet's host address is 127.0.0.1:near_port

var _far := PacketPeerUDP.new()
var _near := PacketPeerUDP.new()
var _thread := Thread.new()
var _mutex := Mutex.new()
var _stop := false
var _state := ""  # "" | "ready" (we have an address on the relay) | "open" (the host is there) | "failed: why"
var _address := ["", 0]
# the thread's own from here on
var _user := ""
var _pass := ""
var _realm := PackedByteArray()
var _nonce := PackedByteArray()
var _allow: Array = []  # the host's IPv4 addresses
var _peer := PackedByteArray()  # the host as the relay sees it: XOR-PEER-ADDRESS, from its first packet
var _bound := false
var _asks := {}  # transaction id (hex) -> {type, attrs, sent, tries}
var _crypto := Crypto.new()


## Begin: `server` [ip, port], the keys, and the addresses the host may come from. False = no sockets.
func start(server: Array, user: String, password: String, hosts: Array) -> bool:
	_user = user
	_pass = password
	_allow = hosts
	if _near.bind(0, "127.0.0.1") != OK or _far.connect_to_host(server[0], server[1]) != OK:  # (connected: hears the relay only)
		return false
	near_port = _near.get_local_port()
	return _thread.start(_run) == OK


func state() -> String:
	_mutex.lock()
	var s := _state
	_mutex.unlock()
	return s


## Our address on the relay, [ip, port]: what the host is told. Set once state() is "ready".
func address() -> Array:
	_mutex.lock()
	var a := _address.duplicate()
	_mutex.unlock()
	return a


func close() -> void:
	_mutex.lock()
	_stop = true
	_mutex.unlock()
	if _thread.is_started():
		_thread.wait_to_finish()


func _set_state(s: String) -> void:
	_mutex.lock()
	_state = s
	_mutex.unlock()


# --- the thread ---

func _run() -> void:
	var transport := PackedByteArray([17, 0, 0, 0])  # (UDP)
	_ask(0x0003, [[A_TRANSPORT, transport]])
	var renewed := Time.get_ticks_msec()
	var game := ["", 0]  # where ENet sends from
	while true:
		_mutex.lock()
		var over := _stop
		_mutex.unlock()
		var busy := false
		for i in 256:
			if _far.get_available_packet_count() == 0:
				break
			busy = true
			var data := _from_relay(_far.get_packet())
			if not data.is_empty() and game[1] > 0:
				_near.set_dest_address(game[0], game[1])
				_near.put_packet(data)
		for i in 256:
			if _near.get_available_packet_count() == 0:
				break
			busy = true
			var pkt := _near.get_packet()
			game = [_near.get_packet_ip(), _near.get_packet_port()]
			if _bound:
				_far.put_packet(_send(pkt))
		if over:
			break  # (only now: ENet's goodbye was still on its way, and without it the host waits for a timeout)
		var now := Time.get_ticks_msec()
		for id in _asks.keys():
			var a: Dictionary = _asks[id]
			if now - int(a["sent"]) > RESEND * 1000.0 * (1 + int(a["tries"])):
				if int(a["tries"]) >= 6:
					_asks.erase(id)
					if state() in ["", "ready"]:
						_set_state("failed: no answer")
					continue
				a["tries"] += 1
				a["sent"] = now
				_far.put_packet(a["pkt"])
		if state() in ["ready", "open"] and now - renewed > RENEW * 1000.0:
			renewed = now
			_ask(0x0004, [[A_LIFETIME, _u32(600)]])
			_permit()
			if not _peer.is_empty():
				_bind()
		if not busy:
			OS.delay_usec(500)
	if state() in ["ready", "open"]:
		_ask(0x0004, [[A_LIFETIME, _u32(0)]])  # give the address back
	_far.close()
	_near.close()


func _permit() -> void:
	var at: Array = []
	for ip in _allow:
		at.append([A_PEER, _xor_address(ip, 0)])
	_ask(0x0008, at)


func _bind() -> void:
	_ask(0x0009, [[A_CHANNEL, PackedByteArray([CHANNEL >> 8, CHANNEL & 255, 0, 0])], [A_PEER, _peer]])


## The game's packet as a Send indication. 36 bytes on top, where the channel's form would take 4; but what we send the
## relay isn't billed, and the relay we test against (node-turn) doesn't read the channel's from this side. The other
## way, which is billed, uses the channel.
func _send(data: PackedByteArray) -> PackedByteArray:
	var body := _attr(A_PEER, _peer)
	body.append_array(_attr(A_DATA, data))
	var pkt := _u16(0x0016)
	pkt.append_array(_u16(body.size()))
	pkt.append_array(_cookie())
	pkt.append_array(_crypto.generate_random_bytes(12))
	pkt.append_array(body)
	return pkt


## What came from the relay; returns the game's data in it, if any.
func _from_relay(pkt: PackedByteArray) -> PackedByteArray:
	var none := PackedByteArray()
	if pkt.size() < 4:
		return none
	if pkt[0] >= 0x40 and pkt[0] < 0x80:
		var size := (pkt[2] << 8) | pkt[3]
		return pkt.slice(4, 4 + size) if _bound and (pkt[0] << 8 | pkt[1]) == CHANNEL and 4 + size <= pkt.size() else none
	if pkt.size() < 20 or pkt[4] != 0x21 or pkt[5] != 0x12 or pkt[6] != 0xA4 or pkt[7] != 0x42:
		return none
	var type := (pkt[0] << 8) | pkt[1]
	var at := _attrs(pkt)
	if type == 0x0017:  # data from someone we let write to us: the host, whichever port its router gave it
		if not at.has(A_PEER) or not at.has(A_DATA):
			return none
		if _peer.is_empty():
			_peer = at[A_PEER]
			_bind()
		return at[A_DATA] if at[A_PEER] == _peer and _bound else none
	var id := pkt.slice(8, 20).hex_encode()
	if not _asks.has(id):
		return none
	var ask: Dictionary = _asks[id]
	_asks.erase(id)
	if type == (int(ask["type"]) | 0x0110):
		var code := 0
		if at.has(A_ERROR) and at[A_ERROR].size() >= 4:
			code = at[A_ERROR][2] * 100 + at[A_ERROR][3]
		# 401: the first answer always, it hands out the realm and nonce. 438: the nonce is out of date.
		if at.has(A_NONCE) and (code == 438 or (code == 401 and _nonce.is_empty())):
			_nonce = at[A_NONCE]
			if at.has(A_REALM):
				_realm = at[A_REALM]
			_ask(ask["type"], ask["attrs"])
		elif int(ask["type"]) == 0x0004 and code == 437:
			_set_state("failed: the relay dropped us")
		elif state() != "open":
			_set_state("failed: error %d" % code)
		return none
	match type:
		0x0103:
			if at.has(A_RELAYED) and at[A_RELAYED].size() == 8:
				var v: PackedByteArray = at[A_RELAYED]
				var key := _cookie()
				_mutex.lock()
				_address = ["%d.%d.%d.%d" % [v[4] ^ key[0], v[5] ^ key[1], v[6] ^ key[2], v[7] ^ key[3]], ((v[2] << 8) | v[3]) ^ (COOKIE >> 16)]
				_mutex.unlock()
				_permit()
		0x0108:
			if state() == "":
				_set_state("ready")
		0x0109:
			_bound = true
			_set_state("open")
	return none


# --- messages ---

static func _u16(n: int) -> PackedByteArray:
	return PackedByteArray([(n >> 8) & 255, n & 255])


static func _u32(n: int) -> PackedByteArray:
	return PackedByteArray([(n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255])


static func _cookie() -> PackedByteArray:
	return _u32(COOKIE)


static func _xor_address(ip: String, port: int) -> PackedByteArray:
	var b := PackedByteArray([0, 1])
	b.append_array(_u16(port ^ (COOKIE >> 16)))
	var o := ip.split(".")
	var key := _cookie()
	for i in 4:
		b.append(int(o[i]) ^ key[i])
	return b


static func _attr(kind: int, value: PackedByteArray) -> PackedByteArray:
	var b := _u16(kind)
	b.append_array(_u16(value.size()))
	b.append_array(value)
	while b.size() % 4 != 0:
		b.append(0)
	return b


static func _attrs(pkt: PackedByteArray) -> Dictionary:
	var out := {}
	var at := 20
	while at + 4 <= pkt.size():
		var kind := (pkt[at] << 8) | pkt[at + 1]
		var size := (pkt[at + 2] << 8) | pkt[at + 3]
		if at + 4 + size > pkt.size():
			break
		if not out.has(kind):
			out[kind] = pkt.slice(at + 4, at + 4 + size)
		at += 4 + ((size + 3) & ~3)
	return out


## Send a request, signed once the relay has told us its realm and nonce, and keep it until it's answered.
func _ask(type: int, attrs: Array) -> void:
	var id := _crypto.generate_random_bytes(12)
	var body := PackedByteArray()
	for a in attrs:
		body.append_array(_attr(a[0], a[1]))
	var head := func(size: int) -> PackedByteArray:
		var h := _u16(type)
		h.append_array(_u16(size))
		h.append_array(_cookie())
		h.append_array(id)
		return h
	var pkt: PackedByteArray
	if _nonce.is_empty():
		pkt = head.call(body.size())
		pkt.append_array(body)
	else:
		body.append_array(_attr(A_USER, _user.to_utf8_buffer()))
		body.append_array(_attr(A_REALM, _realm))
		body.append_array(_attr(A_NONCE, _nonce))
		pkt = head.call(body.size() + 24)  # (the signature covers a length that already counts it)
		pkt.append_array(body)
		var key := (_user + ":" + _realm.get_string_from_utf8() + ":" + _pass).md5_buffer()
		pkt.append_array(_attr(A_INTEGRITY, _crypto.hmac_digest(HashingContext.HASH_SHA1, key, pkt)))
	_asks[id.hex_encode()] = {"type": type, "attrs": attrs, "pkt": pkt, "sent": Time.get_ticks_msec(), "tries": 0}
	_far.put_packet(pkt)
