class_name WatchFeed
extends Node
## MISSION WATCH, the sending end: on the machine that runs a sortie (the host flying a group, or
## a pilot flying a local sortie), a compact tactical picture for the lounge pilots watching it at
## the MISSION WATCH terminal (scripts/mission_watch.gd). Never video: a ~200-byte snapshot every
## RATE seconds, unreliable (a lost one is simply replaced by the next), plus reliable text as it
## changes: the roster (when someone starts watching), the objective, and each radio subtitle as
## it plays. Nothing is built or sent unless somebody is watching (Net.watchers, kept alive by the
## terminal's keepalive). Cost: one pass over the wing, the formations and the radar's chunk
## counts (already kept by hud.radar) twice a second.
##
## Snapshot (little-endian, StreamPeerBuffer):
##   u8 version, u16 mission seconds, u16 wing kills, u8 Laser-class alive, s16 x2 waypoint
##   u8 pilots: u8 slot, u8 flags (FL_*), s16 x, s16 z (QM m units), u8 heading (256ths of a turn),
##              u8 speed (2 m/s units), u8 AGL (2 m units), u8 integrity % (255 unknown),
##              u8 BETA clinging, u16 kills                                      (14 B each)
##   u8 formations: s16 x, s16 z, u8 rx, u8 rz (QB m units), u8 heading, u16 head-count, u8 flags
##   u16 broken-off BETA, u8 dots shown: s16 x, s16 z each
##   u8 Laser-class sites: s16 x, s16 z each

const RATE := 0.5  # s between snapshots (2 Hz; the terminal interpolates)
const VERSION := 1
const QM := 2.0  # m per unit, positions (s16: +-65 km)
const QB := 40.0  # m per unit, formation radii (u8: 10 km)
const MAX_PILOTS := 12
const MAX_BLOBS := 24
const MAX_DOTS := 24
const MAX_LASERS := 16
const FL_ALIVE := 1
const FL_DOWNED := 2
const FL_PINNED := 4
const FL_NOE := 8
const FL_POD := 16
const FL_FOOT := 32
const FL_HUMAN := 64
const FL_ME := 128  # the sortie machine's own pilot

var main  # the mission scene (scripts/main.gd)
var _t := 0.0
var _obj := ""
var _known := {}  # watcher slots already sent the roster
var _part_max := 0.0
var _counts := PackedInt32Array()
# Measurement (--netstats or --watchstats): bytes and build time, printed every few seconds.
var _stats := "--netstats" in OS.get_cmdline_user_args() or "--watchstats" in OS.get_cmdline_user_args()
var _st_t := 0.0
var _st_bytes := 0
var _st_pkts := 0
var _st_us := 0
var _st_text := 0


func _init(m) -> void:
	main = m
	name = "WatchFeed"
	for k in PilotMech.PART_MAX:
		_part_max += float(PilotMech.PART_MAX[k])


func _ready() -> void:
	main.radio.line_started.connect(func(who: String) -> void:
		if not main.radio.current.is_empty():
			_radio(who, String(main.radio.current[2]), main.radio.current, false))
	main.radio.over_started.connect(func(who: String, text: String) -> void:
		_radio(who, text, main.radio.last_over, true))


## Watched at all? (Cheap: no watchers, nothing happens.)
func _live() -> bool:
	return Net.watch_authority() and not Net.watchers.is_empty()


func _process(dt: float) -> void:
	if _stats:
		_st_t += dt
		if _st_t >= 4.0:
			if _st_pkts > 0 or _st_text > 0:
				LogBatch.out("WATCH feed: %d watcher(s)  %.0f B/s snapshots (%d B avg, %.1f/s)  %.0f B/s text  build %.3f ms avg" % [Net.watchers.size(),
					_st_bytes / _st_t, _st_bytes / maxi(_st_pkts, 1), _st_pkts / _st_t, _st_text / _st_t, _st_us / 1000.0 / maxi(_st_pkts, 1)])
			_st_t = 0.0
			_st_bytes = 0
			_st_pkts = 0
			_st_us = 0
			_st_text = 0
	if not _live():
		_known.clear()
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = RATE
	var t0 := Time.get_ticks_usec()
	var fresh := false
	for s in Net.watchers:
		if not _known.has(s):
			_known[s] = true
			fresh = true
	if fresh:
		_text("roster", JSON.stringify(_roster()))
	var obj := _objective()
	if fresh or obj != _obj:
		_obj = obj
		_text("obj", obj)
	var pkt := _pack()
	Net.send_watch(pkt)
	_st_us += Time.get_ticks_usec() - t0
	_st_bytes += pkt.size() * Net.watchers.size()
	_st_pkts += 1


func _text(kind: String, text: String) -> void:
	Net.send_watch_text(kind, text)
	_st_text += text.length() * Net.watchers.size()


## The voice clips a radio line played (no audio is sent: the lounge has every take and plays
## them itself): a take "<id>" (audio/radio/<id>.*), or an assembled call's parts in order
## ("cs/..._to_...", "cs/..._from_...", "body/<id>"). [] = nothing recorded (subtitle only).
func _clips(line: Array) -> Array:
	var r = main.radio
	if line.is_empty():
		return []
	var id := String(line[0])
	var out := []
	if line.size() > 5 and line[5] != null and r.CALLS.has(id):
		var l: Dictionary = r.CALLS[id]
		var sp := String(l["speaker"])
		var to_key: String = r._resolve(String(l["to"]), sp) if l["to"] != null else ""
		for p in r._call_paths(id, to_key):
			if p != "" and ResourceLoader.exists(p):
				out.append(String(p).trim_prefix("res://audio/radio/").get_basename())
		return out
	if String(line[1]) == "ME":
		id += "_" + Pilots.flying_voice()
	var path: String = r._take_path(id)
	return [path.trim_prefix("res://audio/radio/").get_basename()] if path != "" else []


func _radio(who: String, text: String, line: Array = [], over := false) -> void:
	if not _live():
		return
	var sp: Dictionary = Radio.speaker_info(who)
	var nm := String(sp.get("name", who))
	var portrait := String(sp.get("portrait", who))
	if who == "ME":
		nm = "%s  %s" % [main.hud._pilot_label(Net.my_slot), main.hud._pilot_name(Net.my_slot)]
		portrait = "@%d" % Net.lobby_slot()
	elif nm != who and not sp.get("solo", false) and not Radio.CAST.has(who):
		nm = "%s  %s" % [who, nm]
	var col: Color = sp.get("col", Color(0.6, 1, 0.7))
	var clips := _clips(line)
	var loud: float = r_loud(line)
	_text("radio", JSON.stringify([nm, portrait, col.to_html(false), text, clips, 1 if over else 0, String(line[0]) if not line.is_empty() else "", loud]))
	if _stats:
		LogBatch.out("WATCH radio sent: %s %s%s" % [String(line[0]) if not line.is_empty() else "?", clips, " (over)" if over else ""])


func r_loud(line: Array) -> float:
	if line.is_empty():
		return 0.0
	return float(main.radio.LOUD.get(String(line[0]), [0.0, false])[0])


## Who's flying: [slot, label, name, portrait id ("@lobby slot" for a human: the lounge draws
## their own face), human]. Sent once to each new watcher.
func _roster() -> Dictionary:
	var rows := []
	for p in _pilots():
		var s: int = p.slot
		var human: bool = p == main.player or p is RemotePilot
		var label := String(main.hud._pilot_label(s))
		var portrait := String(Radio.speaker_info(label).get("portrait", label))
		if p == main.player:
			portrait = "@%d" % Net.lobby_slot()
		elif p is RemotePilot:
			portrait = "@%d" % s
		rows.append([s, label, String(main.hud._pilot_name(s)), portrait, human])
	var mname := String(main.mission_data.get("name", Game.mission_id))
	if main.flight_record() != "":
		mname += "  -  " + main.flight_record()  # (a sortie's FLIGHT CALLSIGN: "HAYATE FLIGHT")
	return {"mission": mname, "pilots": rows}


func _pilots() -> Array:
	var out := [main.player]
	for w in Game.wing:
		if out.size() >= MAX_PILOTS:
			break
		out.append(w)
	return out


func _objective() -> String:
	var h = main.hud
	if h.has_objective():
		return String(h.objective_text())
	if main.bombing != null and main.bombing.active:
		return "BOMBING RUN IN PROGRESS - CLEAR THE AREA"
	var n: int = main.swarm.lasers_alive()
	if n > 0:
		return "KILL THE LASER-CLASS  -  %d LEFT" % n
	return "RETURN TO BASE"


static func _q(v: float, unit: float) -> int:
	return clampi(roundi(v / unit), -32767, 32767)


static func _hd(v: Vector3, yaw: float) -> int:
	var h := atan2(-v.x, -v.z) if Vector2(v.x, v.z).length() > 4.0 else yaw
	return int(wrapf(h, 0.0, TAU) / TAU * 256.0) & 255


func _pack() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	var sw = main.swarm
	var kills := 0
	for s in Game.stats:
		kills += int(Game.stats[s].get("kills", 0))
	kills = maxi(kills, int(main.kills))
	b.put_u8(VERSION)
	b.put_u16(clampi(int(main.mission_t), 0, 65535))
	b.put_u16(clampi(kills, 0, 65535))
	b.put_u8(clampi(sw.lasers_alive(), 0, 255))
	var wp: Vector3 = main.hud.waypoint
	b.put_16(_q(wp.x, QM))
	b.put_16(_q(wp.z, QM))
	var ps := _pilots()
	b.put_u8(ps.size())
	for p in ps:
		var fl := 0
		if p.alive:
			fl |= FL_ALIVE
		if p.downed:
			fl |= FL_DOWNED
		if p.pinned:
			fl |= FL_PINNED
		if p.noe:
			fl |= FL_NOE
		if p.phase == "pod":
			fl |= FL_POD
		elif p.phase == "foot":
			fl |= FL_FOOT
		if p == main.player or p is RemotePilot:
			fl |= FL_HUMAN
		if p == main.player:
			fl |= FL_ME
		var pos: Vector3 = p.pos
		var vel: Vector3 = p.vel
		b.put_u8(int(p.slot) & 255)
		b.put_u8(fl)
		b.put_16(_q(pos.x, QM))
		b.put_16(_q(pos.z, QM))
		b.put_u8(_hd(vel, float(p.yaw)))
		b.put_u8(clampi(roundi(vel.length() * 0.5), 0, 255))
		b.put_u8(clampi(roundi(float(p.agl) * 0.5), 0, 255))
		var hp := 255
		if not p is RemotePilot:
			var sum := 0.0
			for k in p.parts:
				sum += maxf(float(p.parts[k]), 0.0)
			hp = clampi(roundi(100.0 * sum / (p.part_total() if p is PilotMech else _part_max)), 0, 100)  # (a player's machine: its own armour)
		b.put_u8(hp)
		b.put_u8(clampi((sw.latched.get(p.slot, []) as Array).size(), 0, 255))
		var k := int(Game.stats.get(p.slot, {}).get("kills", 0))
		if p == main.player:
			k = maxi(k, int(main.kills))
		b.put_u16(clampi(k, 0, 65535))
	# The formations: head-counts from the radar's chunk counts (hud.radar keeps them current).
	var blobs: Array = sw.blobs
	var r: RadarPlot = main.hud.radar
	if _counts.size() != blobs.size():
		_counts.resize(blobs.size())
	_counts.fill(0)
	for j in r._ch_n.size():
		var bi := r._ch_bi[j]
		if bi >= 0 and bi < _counts.size():
			_counts[bi] += r._ch_n[j]
	var at := b.get_position()
	b.put_u8(0)
	var nb := 0
	for i in blobs.size():
		if nb >= MAX_BLOBS:
			break
		var bl: Dictionary = blobs[i]
		if bl.get("asleep", false) or _counts[i] <= 0:
			continue
		var bp: Vector3 = bl["pos"]
		b.put_16(_q(bp.x, QM))
		b.put_16(_q(bp.z, QM))
		b.put_u8(clampi(roundi(float(bl["rx"]) / QB), 1, 255))
		b.put_u8(clampi(roundi(float(bl["rz"]) / QB), 1, 255))
		b.put_u8(_hd(bl["vel"], 0.0))
		b.put_u16(clampi(_counts[i], 0, 65535))
		b.put_u8(1 if bl.get("engaged", false) else 0)
		nb += 1
	_poke(b, at, nb)
	# The BETA broken off (fighting the wing): their number, and a few of them on the map.
	b.put_u16(clampi(r.dot_n, 0, 65535))
	var nd := mini(r.dot_n, MAX_DOTS)
	var step := maxf(float(r.dot_n) / maxf(nd, 1), 1.0)
	b.put_u8(nd)
	for i in nd:
		var d: Vector2 = r.dot_pos[mini(int(i * step), r.dot_n - 1)]
		b.put_16(_q(d.x, QM))
		b.put_16(_q(d.y, QM))
	var sites: Array = main.lasers.sites
	var nl := mini(sites.size(), MAX_LASERS)
	b.put_u8(nl)
	for i in nl:
		var s: Vector3 = sites[i]
		b.put_16(_q(s.x, QM))
		b.put_16(_q(s.z, QM))
	return b.data_array


static func _poke(b: StreamPeerBuffer, at: int, v: int) -> void:
	var end := b.get_position()
	b.seek(at)
	b.put_u8(v)
	b.seek(end)


## The other end: a snapshot as plain data (scripts/mission_watch.gd).
static func unpack(data: PackedByteArray) -> Dictionary:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	if data.size() < 12 or b.get_u8() != VERSION:
		return {}
	var out := {"t": b.get_u16(), "kills": b.get_u16(), "lasers_alive": b.get_u8()}
	out["waypoint"] = Vector2(b.get_16(), b.get_16()) * QM
	var pilots := []
	for i in b.get_u8():
		if b.get_available_bytes() < 14:
			return {}
		pilots.append({"slot": b.get_u8(), "fl": b.get_u8(), "pos": Vector2(b.get_16(), b.get_16()) * QM,
			"hd": b.get_u8() / 256.0 * TAU, "spd": b.get_u8() * 2.0, "agl": b.get_u8() * 2.0, "hp": b.get_u8(),
			"latched": b.get_u8(), "kills": b.get_u16()})
	out["pilots"] = pilots
	var blobs := []
	for i in b.get_u8():
		if b.get_available_bytes() < 10:
			return {}
		blobs.append({"pos": Vector2(b.get_16(), b.get_16()) * QM, "rx": b.get_u8() * QB, "rz": b.get_u8() * QB,
			"hd": b.get_u8() / 256.0 * TAU, "n": b.get_u16(), "engaged": b.get_u8() == 1})
	out["blobs"] = blobs
	out["loose"] = b.get_u16()
	var dots := PackedVector2Array()
	for i in b.get_u8():
		dots.append(Vector2(b.get_16(), b.get_16()) * QM)
	out["dots"] = dots
	var lasers := PackedVector2Array()
	for i in b.get_u8():
		lasers.append(Vector2(b.get_16(), b.get_16()) * QM)
	out["lasers"] = lasers
	return out
