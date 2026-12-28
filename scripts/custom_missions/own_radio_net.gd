extends Node
## A mission maker's own sounds in co-op (own_radio.gd), a child of Net (Net.own_radio). The mission travels with the prime, or with a
## late joiner's launch, as ever; its lines name their sounds by id alone, and this fetches the bytes.
##
## THEY COME FROM STRANGERS, so, as with the decal images (decal_net.gd, whose channel this shares): no path or file name is ever sent or
## taken; only sounds the mission being primed or flown uses are asked for, answered or kept; nothing is taken that we didn't ask that
## very player for; a sound's size, form and hash are checked before it's kept (OwnRadio.take), and it stays in memory. Guests talk to the host
## alone; the host passes on only what it has checked itself.
##
##   guest -> host   WANT   ids it hasn't got       host -> guest   WANT   to the sortie's leader, when a guest primed it
##   both            HEAD   an id and how many bytes are coming; CHUNK  the next piece; NONE  not here (yet)
##
## In the lobby RATE a second to each player; once anyone's flying, FLYING in all (someone still loading, or a late joiner). A line whose sound
## isn't across yet shows its words alone.

enum {M_WANT = 16, M_HEAD, M_CHUNK, M_NONE}
const OwnRadio := preload("res://scripts/custom_missions/own_radio.gd")
const CHUNK := 1024
const RATE := 64 * 1024
const FLYING := 16 * 1024
const AGAIN := 4.0  # s between two askings
const STALLED := 20.0  # s with nothing of a sound that was coming
const ASKS := 200  # times one sound is asked for (a guest that primed it may be slow to send it to the host)
const WANTS := 12  # WANT messages answered from one player every 10 s
const SENDS := 3  # times one sound is sent to one player
const JUNK := 20

var _rx := {}  # id -> {"peer", "total", "buf", "next", "t"}
var _asked := {}  # id -> [peer, when, times]
var _out := {}  # peer -> [[id, bytes, sent so far (-1: its HEAD is next)], ...]
var _budget := {}
var _sent := {}  # "peer|id" -> times
var _wants := {}
var _junk := {}
var _roll_at := 0  # (the roll last looked at: its hash)
var _t := 0.0
var got := 0  # (tests)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func reset() -> void:
	for d: Dictionary in [_rx, _asked, _out, _budget, _sent, _wants, _junk]:
		d.clear()


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## The custom mission primed here or being flown: its changes, or {}.
static func _mission() -> Dictionary:
	var r = SortieGen.rolls.get(Game.mission_id)
	return r["variant"] if r is Dictionary and r.get("variant") is Dictionary else {}


func _process(dt: float) -> void:
	if Net.role == "solo":
		return
	_t += dt
	if _t >= 0.5:
		_t = 0.0
		_tick()
	if not _out.is_empty():
		_send(dt)


func _tick() -> void:
	if not Net._peer_up():
		return
	var ch := _mission()
	var h := hash([ch.get("radio"), ch.get("events"), Game.mission_id])
	if h != _roll_at:
		_roll_at = h
		_asked.clear()
		_rx.clear()
		_sent.clear()
		OwnRadio.want(ch)
	for id in _rx.keys():
		if _now() - float(_rx[id]["t"]) > STALLED:
			_rx.erase(id)
	var from := _from()
	if from < 1:
		return
	var ask := []
	for id in OwnRadio.wanted:
		if OwnRadio.bank.has(id) or _rx.has(id):
			continue
		var a: Array = _asked.get(id, [from, -INF, 0])
		if _now() - float(a[1]) >= AGAIN and int(a[2]) < ASKS:
			_asked[id] = [from, _now(), int(a[2]) + 1]
			ask.append(id)
	if ask.is_empty():
		return
	var msg := PackedByteArray([M_WANT, ask.size()])
	for id: String in ask:
		msg.append_array(id.hex_decode())
	Net.send_decal(from, msg)


## Who has them: a guest asks the host; the host asks the guest who primed it (-1: nobody, they're its own).
func _from() -> int:
	if Net.role == "client":
		return 1
	var cs := get_tree().current_scene
	var fl = cs.get("flow") if cs != null else null
	if fl is SortieFlow:
		_led = int(fl.leader) if fl.primed else -1
	var lead := _led
	return Net.peer_of_slot(lead) if lead > 0 and lead != Net.my_slot and Net.peer_of_slot(lead) > 1 else -1


var _led := -1  # (the leader's slot, as the lobby last had it: kept for the flight)


func _send(dt: float) -> void:
	var peers := multiplayer.get_peers()
	var flying := Net.in_sortie() or Net.phase() != "lounge"
	for p: int in _out.keys():
		if not p in peers:
			_out.erase(p)
			continue
		_budget[p] = minf(float(_budget.get(p, 0.0)) + (float(FLYING) / _out.size() if flying else float(RATE)) * dt, CHUNK * (2.0 if flying else 8.0))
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


func _broke(p: int, what: String) -> void:
	_junk[p] = int(_junk.get(p, 0)) + 1
	if int(_junk[p]) <= 3 or int(_junk[p]) == JUNK:
		LogBatch.out("OWNRADIO refused from peer %d: %s%s" % [p, what, " (not listening to it any more)" if int(_junk[p]) == JUNK else ""])


static func ours(b: PackedByteArray) -> bool:
	return b.size() > 0 and b[0] >= M_WANT and b[0] <= M_NONE


## A message from a player (Net._decal_msg has checked its size, that a guest hears only the host, and that a guest has a seat).
func on_msg(b: PackedByteArray, from: int) -> void:
	if Net.role == "solo" or int(_junk.get(from, 0)) >= JUNK:
		return
	match b[0]:
		M_WANT:
			_on_want(b, from)
		M_HEAD:
			_on_head(b, from)
		M_CHUNK:
			_on_chunk(b, from)
		M_NONE:
			if b.size() != 17:
				_broke(from, "a bad NONE")


func _on_want(b: PackedByteArray, from: int) -> void:
	if b.size() < 18 or b[1] < 1 or b[1] > OwnRadio.MAX_SOUNDS or b.size() != 2 + b[1] * 16:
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
	for k in b[1]:
		var id := b.slice(2 + k * 16, 18 + k * 16).hex_encode()
		var key := "%d|%s" % [from, id]
		if not id in OwnRadio.wanted or not OwnRadio.bank.has(id) or int(_sent.get(key, 0)) >= SENDS:
			var no := PackedByteArray([M_NONE])
			no.append_array(id.hex_decode())
			Net.send_decal(from, no)
			continue
		if not _out.has(from):
			_out[from] = []
		if not (_out[from] as Array).any(func(e): return e[0] == id):
			_sent[key] = int(_sent.get(key, 0)) + 1
			(_out[from] as Array).append([id, OwnRadio.bank[id], -1])


func _on_head(b: PackedByteArray, from: int) -> void:
	if b.size() != 21:
		_broke(from, "a bad HEAD")
		return
	var id := b.slice(1, 17).hex_encode()
	var total := b.decode_u32(17)
	if not id in OwnRadio.wanted or OwnRadio.bank.has(id):
		return  # (the mission changed while it was on its way)
	if not _asked.has(id) or int(_asked[id][0]) != from:
		_broke(from, "a sound we didn't ask for")
		return
	if total < OwnRadio.HEAD + 64 or total > OwnRadio.ONE_MAX:
		_broke(from, "a sound of %d bytes" % total)
		return
	_rx[id] = {"peer": from, "total": total, "buf": PackedByteArray(), "next": 0, "t": _now()}


func _on_chunk(b: PackedByteArray, from: int) -> void:
	if b.size() < 22:
		_broke(from, "a bad CHUNK")
		return
	var id := b.slice(1, 17).hex_encode()
	var r: Dictionary = _rx.get(id, {})
	if r.is_empty() or int(r["peer"]) != from:
		return  # (one we've stopped waiting for)
	var buf: PackedByteArray = r["buf"]
	if b.decode_u32(17) != int(r["next"]) or b.size() - 21 != mini(CHUNK, int(r["total"]) - buf.size()):
		_rx.erase(id)
		_broke(from, "a sound's bytes don't add up")
		return
	buf.append_array(b.slice(21))
	r["buf"] = buf
	r["next"] = int(r["next"]) + 1
	r["t"] = _now()
	if buf.size() < int(r["total"]):
		return
	_rx.erase(id)
	if not OwnRadio.take(id, buf):
		_asked[id] = [from, INF, ASKS]
		_broke(from, "that isn't the sound the mission names")
		return
	got += 1
	LogBatch.out("OWNRADIO got %s from peer %d: %d bytes (%d of %d sounds here)" % [id.left(8), from, buf.size(), OwnRadio.wanted.filter(func(i): return OwnRadio.bank.has(i)).size(), OwnRadio.wanted.size()])
	OwnRadio.prepare()
