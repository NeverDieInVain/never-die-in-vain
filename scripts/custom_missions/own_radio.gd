extends RefCounted
## A MISSION MAKER'S OWN RADIO (the Developer 2026-12-24: "options for own radio line plugins with their own wav or mp3 files, a custom
## CP if they choose or other radio officer etc, option for civs and random military personal"): an event's OWN RADIO LINE
## (["packsay", speaker, words(, sound(, urgent))], pack_audio.gd) said by a speaker of the maker's or a ready-made one, with a
## sound of the maker's. The builder's page is operation_radio.gd, the sending to other players own_radio_net.gd.
##
## THE FILE. In "changes" (it travels with the roll, so everyone has it):
##   "radio": {"speakers": {"<id>": {"name": "LT. KAJI", "role": "cp" | "officer" | "civilian" | "military", "face": "<FACES>" | ""}},
##             "cp": "<id>",                     this mission's CP is that speaker: every CP call goes out under their name
##             "cp_lines": {"<line id>": "<sound id>"}}   what they say for one of CP's own calls (without one: the words alone)
## A line names a speaker "@<id>" (one of these or one of READY) and a sound "own:<sound id>".
## Beside "changes" (it stays in the file; other players are sent the bytes):
##   "sounds": {"<sound id>": {"name": "bridge.wav", "s": 4.2, "data": "<base64>"}}
## All of it is left out of a mission that uses none of it.
##
## THE SOUNDS COME FROM STRANGERS. A file the maker picks (import_bytes) must be a WAV or an MP3 by what's in it, and is turned into
## the one thing kept, sent and played: MAGIC, the rate, and plain IMA ADPCM, where any bytes at all are a sound (noise at worst).
## So another player's machine never opens a WAV or MP3 of theirs. A sound's id is the hash of its bytes, and it's
## checked again wherever bytes come in (take). Nothing here writes a file, and no path is ever read from a mission.

const LINE := "own:"
const MAX_SPEAKERS := 12
const NAME_MAX := 20
const MAX_SOUNDS := 40
const MAX_S := 30.0  # s a sound
const MAX_TOTAL := 3 * 1024 * 1024  # bytes of sound a mission (about four and a half minutes)
const SOURCE_MAX := 20 * 1024 * 1024  # bytes of the maker's own file
const FILE_MAX := 8 * 1024 * 1024  # bytes of a mission file
const RATE := 22050
const MAGIC := "NDR1"
const HEAD := 8
const ONE_MAX := HEAD + 8 + int(RATE * (MAX_S + 0.5) / 2.0)
const LEVEL := -17.0  # dB: how loud every sound is brought to (its loud parts, rms), as CP's own takes come out through the same radio
const GAIN := [-14.0, 12.0]
const MIC := 0.35  # (Radio.mic_bus: the radio's colour, and its compressor)

const ROLES := {"cp": ["COMMAND POST", Color(0.9, 0.75, 0.3), "cp"], "officer": ["RADIO OFFICER", Color(0.66, 0.78, 0.9), "bd"],
	"civilian": ["CIVILIAN", Color(0.88, 0.75, 0.44), "civ_m"], "military": ["MILITARY", Color(0.79, 0.66, 0.42), "army"]}
## The pictures a speaker can have (assets/portraits), by the name the builder shows.
const FACES := {"cp": "COMMAND POST", "cp_fleet": "FLEET COMMAND POST", "bd": "DUTY OFFICER", "sc": "SHIP'S CAPTAIN", "army": "SOLDIER", "army_f": "SOLDIER (WOMAN)",
	"police": "POLICE OFFICER", "driver": "DRIVER", "civ_m": "MAN", "civ_f": "WOMAN", "civ_old": "OLD MAN", "civ_kid": "CHILD", "unknown": "NO PICTURE SIGNAL"}
## Speakers ready to use: id -> [the name on the radio, role, face, what the builder calls it].
const READY := {"civ_man": ["CIVILIAN", "civilian", "civ_m", "CIVILIAN, MAN"], "civ_woman": ["CIVILIAN", "civilian", "civ_f", "CIVILIAN, WOMAN"],
	"civ_elder": ["CIVILIAN", "civilian", "civ_old", "CIVILIAN, OLD MAN"], "civ_child": ["CHILD", "civilian", "civ_kid", "CHILD"], "bus_driver": ["BUS DRIVER", "civilian", "driver", "BUS DRIVER"],
	"police": ["POLICE", "civilian", "police", "POLICE"], "infantry": ["INFANTRY", "military", "army", "INFANTRY"], "tank_crew": ["TANK CREW", "military", "army", "TANK CREW"],
	"artillery": ["ARTILLERY", "military", "army", "ARTILLERY"], "medic": ["MEDIC", "military", "army_f", "MEDIC"], "tsf_pilot": ["TSF PILOT", "military", "", "TSF PILOT"],
	"duty_officer": ["DUTY OFFICER", "officer", "bd", "DUTY OFFICER"], "evac_control": ["EVAC CONTROL", "officer", "army_f", "EVAC CONTROL"],
	"fleet": ["FLEET", "officer", "sc", "FLEET"], "unknown": ["UNKNOWN", "military", "unknown", "UNKNOWN"]}

static var bank := {}  # sound id -> its bytes, checked: the mission's being flown or primed
static var wanted: Array = []  # the ids that mission uses, in order (own_radio_net.gd fetches what's not in the bank)
static var cp_on := false  # this mission has a CP of its own
static var cp_info := {}
static var _cp_takes := {}  # line id -> sound id
static var _streams := {}  # id -> AudioStreamWAV
static var _gain := {}  # id -> dB (worked out on a worker thread: prepare)
static var _lock := Mutex.new()
static var _task := -1


# --- words ---------------------------------------------------------------------------------------

## Text for the screen: one line, nothing that hides, turns round or reads as markup.
static func clean(s: String, most: int) -> String:
	var out := ""
	for i in mini(s.length(), most * 4):
		var u := s.unicode_at(i)
		if u < 32 or (u >= 127 and u < 160) or u == 0x2028 or u == 0x2029:
			out += " "
		elif (u >= 0x200B and u <= 0x200F) or (u >= 0x202A and u <= 0x202E) or (u >= 0x2060 and u <= 0x206F) or u == 0xFEFF or u == 0x061C:
			continue
		else:
			out += "(" if u == 91 else (")" if u == 93 else String.chr(u))  # (no BBCode, wherever the line's shown)
	return out.strip_edges().left(most)


static func is_id(v) -> bool:
	return v is String and v.length() == 32 and v == v.to_lower() and v.is_valid_hex_number()


static func sound_of(c: Array) -> String:
	return String(c[3]).substr(LINE.length()) if c.size() > 3 and c[3] is String and String(c[3]).begins_with(LINE) else ""


# --- the checks (Variant.validate, Place.check_events) ----------------------------------------------

## "changes.radio": "" or what's wrong.
static func check(r) -> String:
	if not r is Dictionary:
		return "\"radio\" must be an object"
	for k in r:
		if not k in ["speakers", "cp", "cp_lines"]:
			return "\"radio\" has speakers, cp and cp_lines, not %s" % str(k).left(40)
	var sp = r.get("speakers", {})
	if not sp is Dictionary or sp.size() > MAX_SPEAKERS:
		return "\"radio\": speakers is an object of at most %d" % MAX_SPEAKERS
	for id in sp:
		if not _speaker_id(id) or READY.has(id):
			return "\"radio\": a speaker's id is letters, digits and _, and not one of the ready-made ones: %s" % str(id).left(40)
		var s = sp[id]
		if not s is Dictionary or not s.get("name") is String or clean(s["name"], NAME_MAX) == "" or s["name"].length() > NAME_MAX:
			return "\"radio\": the speaker %s needs a name of 1 to %d letters" % [id, NAME_MAX]
		if not s.get("role") is String or not ROLES.has(s["role"]):
			return "\"radio\": the speaker %s's role is %s" % [id, ", ".join(PackedStringArray(ROLES.keys()))]
		if not s.get("face", "") is String or (s.get("face", "") != "" and not FACES.has(s["face"])):
			return "\"radio\": the speaker %s's face is one of %s, or \"\" for none" % [id, ", ".join(PackedStringArray(FACES.keys()))]
		for k in s:
			if not k in ["name", "role", "face"]:
				return "\"radio\": a speaker has a name, a role and a face, not %s" % str(k).left(40)
	if r.has("cp") and not (r["cp"] is String and sp.has(r["cp"])):
		return "\"radio\": cp names one of its speakers"
	var cl = r.get("cp_lines", {})
	if not cl is Dictionary or cl.size() > MAX_SOUNDS:
		return "\"radio\": cp_lines is an object of at most %d" % MAX_SOUNDS
	for k in cl:
		if not _speaker_id(k) or not is_id(cl[k]):
			return "\"radio\": cp_lines takes a CP line's id and the id of one of the mission's sounds"
	return ""


static func _speaker_id(v) -> bool:
	return v is String and v.length() <= 64 and v.is_valid_ascii_identifier()


## The file's "sounds": "" or what's wrong. (Its shape and size. A sound that can't be played is TEST's to say: usable.)
static func check_sounds(v) -> String:
	if not v is Dictionary or v.size() > MAX_SOUNDS:
		return "Sounds: at most %d in a mission" % MAX_SOUNDS
	var all := 0
	for id in v:
		var s = v[id]
		if not is_id(id) or not s is Dictionary or not s.get("name", "") is String or not s.get("data", "") is String or not (s.get("s", 0.0) is float or s.get("s", 0.0) is int):
			return "Sounds: each is an id with its name, its seconds and its data, as the builder writes them"
		if String(s.get("name", "")).length() > 60 or String(s.get("data", "")).length() > ONE_MAX * 4 / 3 + 8:
			return "Sounds: one is longer than %d s" % int(MAX_S)
		all += String(s.get("data", "")).length() * 3 / 4
	return "Sounds: more than %d MB in all" % (MAX_TOTAL / 1048576) if all > MAX_TOTAL + 4096 else ""


## An OWN RADIO LINE's speaker and sound, where they're this kind: "" or what's wrong.
static func check_line(c: Array) -> String:
	if String(c[1]).begins_with("@") and not _speaker_id(String(c[1]).substr(1)):
		return "packsay's speaker is CP, @<a speaker's id> or a name"
	if c.size() > 3 and not c[3] is String:
		return "packsay's sound is text"
	if c.size() > 4 and not (c[4] is bool or c[4] is int or c[4] is float):
		return "packsay's last value is true or false"
	if c.size() > 3 and String(c[3]).begins_with(LINE) and not is_id(sound_of(c)):
		return "packsay's sound is own:<the id of one of the mission's sounds>"
	return ""


## Can this sound of a file's be played? "" or why not.
static func usable(doc: Dictionary, id: String) -> String:
	var s = (doc["sounds"] as Dictionary).get(id) if doc.get("sounds") is Dictionary else null
	if not s is Dictionary or String(s.get("data", "")) == "":
		return "missing"
	return "" if _good(id, Marshalls.base64_to_raw(s["data"])) else "damaged"


static func _good(id: String, b: PackedByteArray) -> bool:
	return b.size() >= HEAD + 64 and b.size() <= ONE_MAX and b.slice(0, 4).get_string_from_ascii() == MAGIC and b.decode_u16(4) >= 6000 and b.decode_u16(4) <= RATE \
		and float(b.size() - HEAD) * 2.0 / b.decode_u16(4) <= MAX_S + 0.6 and id_of(b) == id


static func id_of(b: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(b)
	return h.finish().slice(0, 16).hex_encode()


## The sounds a mission's changes use, in the order its events have them.
static func used(ch: Dictionary) -> Array:
	var out := []
	for e in (ch["events"] if ch.get("events") is Array else []):
		for c in ((e as Dictionary).get("do", []) if e is Dictionary and e.get("do", []) is Array else []):
			if c is Array and c.size() > 3 and str(c[0]) == "packsay" and is_id(sound_of(c)) and not sound_of(c) in out:
				out.append(sound_of(c))
	var r = ch.get("radio")
	if r is Dictionary and r.has("cp") and r.get("cp_lines") is Dictionary:
		for k in r["cp_lines"]:
			if is_id(r["cp_lines"][k]) and not r["cp_lines"][k] in out:
				out.append(r["cp_lines"][k])
	return out.slice(0, MAX_SOUNDS)


# --- the bank ---------------------------------------------------------------------------------------

## The mission about to be flown or primed from this file: its sounds, checked, and no others.
static func hold(doc: Dictionary) -> void:
	want(doc.get("changes", {}))
	for id in wanted:
		if not bank.has(id) and usable(doc, id) == "":
			take(id, Marshalls.base64_to_raw(doc["sounds"][id]["data"]))
	if not wanted.is_empty():
		LogBatch.out("OWNRADIO %d of %d sounds here" % [wanted.filter(func(i): return bank.has(i)).size(), wanted.size()])


## These changes' sounds are the ones that matter now; the rest go.
static func want(ch: Dictionary) -> void:
	wanted = used(ch)
	for id in bank.keys():
		if not id in wanted:
			_lock.lock()
			bank.erase(id)
			_streams.erase(id)
			_gain.erase(id)
			_lock.unlock()


static func size_of_bank() -> int:
	return bank.values().reduce(func(a, b): return a + b.size(), 0)


## Bytes from a mission file or another player. False: not a sound, or not one this mission uses.
static func take(id: String, b: PackedByteArray) -> bool:
	if not id in wanted or not _good(id, b) or size_of_bank() + b.size() > MAX_TOTAL + 4096:
		return false
	bank[id] = b
	return true


static func make(b: PackedByteArray) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_IMA_ADPCM
	s.mix_rate = b.decode_u16(4)
	s.stereo = false
	s.loop_mode = AudioStreamWAV.LOOP_DISABLED
	s.data = b.slice(HEAD)
	return s


static func stream(id: String) -> AudioStreamWAV:
	if not bank.has(id):
		return null
	if not _streams.has(id):
		_streams[id] = make(bank[id])
	return _streams[id]


static func gain(id: String) -> float:
	_lock.lock()
	var g := float(_gain.get(id, 0.0))
	_lock.unlock()
	return g


## How loud each one is, on a worker thread (the mission's loading, or when one has come in).
static func prepare() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return  # (asked again when the next one's in, and by begin's own look a second later)
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	var todo := {}
	for id in bank:
		if not _gain.has(id):
			todo[id] = bank[id]
	if not todo.is_empty():
		_task = WorkerThreadPool.add_task(_measure.bind(todo), false, "own radio lines' levels")


static func _measure(todo: Dictionary) -> void:
	for id in todo:
		var g := clampf(LEVEL - level(make(todo[id])), GAIN[0], GAIN[1])
		_lock.lock()
		_gain[id] = g
		_lock.unlock()


## The loud parts' level, dB (rms over 50 ms pieces; the quiet between words doesn't count).
static func level(s: AudioStream) -> float:
	var p := s.instantiate_playback()
	p.start(0.0)
	var parts := PackedFloat32Array()
	var n := int(AudioServer.get_mix_rate() * 0.05)
	for i in int((MAX_S + 2.0) / 0.05):
		var f := p.mix_audio(1.0, n)
		var e := 0.0
		for k in range(0, f.size(), 4):
			e += f[k].x * f[k].x
		parts.append(e * 4.0 / n)
		if f.size() < n or not p.is_playing():
			break
	var top := 0.0
	for e in parts:
		top = maxf(top, e)
	var sum := 0.0
	var m := 0
	for e in parts:
		if e > top * 0.05:
			sum += e
			m += 1
	return linear_to_db(maxf(sqrt(sum / maxi(m, 1)), 0.0001))


# --- in the mission -----------------------------------------------------------------------------------

## Radio._load_lines, for every mission: nobody's CP but the game's.
static func clear() -> void:
	cp_on = false
	cp_info = {}
	_cp_takes = {}


## Story.setup, before the events: the speakers, this mission's own CP, and the sounds made ready.
static func begin(radio, ch: Dictionary) -> void:
	if wanted != used(ch):
		want(ch)
	var r: Dictionary = ch["radio"] if ch.get("radio") is Dictionary else {}
	if r.is_empty() and wanted.is_empty():
		return
	if check(r) == "":
		for id in r.get("speakers", {}):
			_register(radio, id, r["speakers"][id])
		if r.has("cp"):
			var s: Dictionary = r["speakers"][r["cp"]]
			cp_on = true
			cp_info = _info(s["name"], s["role"], s.get("face", ""))
			for k in r.get("cp_lines", {}):
				_cp_takes[k] = r["cp_lines"][k]
			LogBatch.out("OWNRADIO this mission's CP is %s (%d calls recorded, the rest as text)" % [cp_info["name"], _cp_takes.size()])
	prepare()


static func _info(nm: String, role: String, face: String) -> Dictionary:
	var shown := clean(nm, NAME_MAX)
	var tag := ""
	for w in shown.split(" ", false):
		tag += w.left(1)
	return {"name": shown, "col": ROLES[role][1], "portrait": face, "solo": true, "tag": tag.left(3)}


static func _register(radio, id: String, s: Dictionary) -> String:
	var key := "OP:" + id
	Radio.CAST[key] = _info(s["name"], s["role"], s.get("face", ""))
	radio.MIC[key] = Radio.mic_bus(MIC)
	return key


## The radio's own name for a line's "@speaker", ready to say something.
static func speaker(radio, ref: String) -> String:
	var id := ref.trim_prefix("@")
	if READY.has(id):
		return _register(radio, id, {"name": READY[id][0], "role": READY[id][1], "face": READY[id][2]})
	if radio.MIC.has("OP:" + id) and Radio.CAST.has("OP:" + id):
		return "OP:" + id
	return speaker(radio, "@unknown")  # (TEST says so)


static func is_cp(sp: String) -> bool:
	return cp_on and (sp == "CP" or sp == "CF")


## One of CP's own calls as this mission's CP says it: the maker's recording, or null (the words alone).
static func cp_take(radio, id: String) -> AudioStream:
	if not _cp_takes.has(id):
		return null
	var s := stream(_cp_takes[id])
	if s != null:
		var was: Array = radio.LOUD.get(id, [0.0, false])
		radio.LOUD[id] = [gain(_cp_takes[id]), was[1]]
		_cp_mic(radio)
	return s


static func cp_has(id: String) -> bool:
	return _cp_takes.has(id) and bank.has(_cp_takes[id])


static func _cp_mic(radio) -> void:
	for k in ["CP", "CF"]:
		radio.MIC[k] = Radio.mic_bus(MIC)


# --- a file of the maker's ------------------------------------------------------------------------------

## A sound from a file on this PC: {"id", "name", "s", "data"}, or {"error": why, in the player's words}. Slow (a second or so): a worker thread's.
static func import_file(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"error": "That file can't be opened."}
	if f.get_length() > SOURCE_MAX:
		return {"error": "That file is over %d MB. Cut the line out and save it as a file of its own." % (SOURCE_MAX / 1048576)}
	var b := f.get_buffer(f.get_length())
	f.close()
	return import_bytes(path.get_file(), b)


static func import_bytes(file: String, b: PackedByteArray) -> Dictionary:
	var too_long := "It's longer than %d seconds. Cut it shorter." % int(MAX_S)
	var w := PackedByteArray()
	if b.size() > 44 and b.slice(0, 4).get_string_from_ascii() == "RIFF" and b.slice(8, 12).get_string_from_ascii() == "WAVE":
		var r := _wav(b)
		if r.has("error"):
			return r
		if float(r["s"]) > MAX_S + 0.05:
			return {"error": too_long}
		w = r["wav"]
	else:
		var m := _mp3(b)
		if m.is_empty():
			return {"error": "That isn't a WAV or MP3 file."}
		if float(m["s"]) > MAX_S + 0.1:
			return {"error": too_long}
		var s := AudioStreamMP3.load_from_buffer(m["mp3"])
		if s == null:
			return {"error": "That MP3 can't be read."}
		w = _pcm(s, float(m["s"]) + 0.5)
	var a := AudioStreamWAV.load_from_buffer(w, {"force/mono": true, "force/max_rate": true, "force/max_rate_hz": RATE, "compress/mode": 1, "edit/loop_mode": 1})
	if a == null or a.format != AudioStreamWAV.FORMAT_IMA_ADPCM or a.stereo or a.data.size() < 64:
		return {"error": "That file can't be read."}
	if a.get_length() < 0.1 or level(a) < -58.0:
		return {"error": "There's no sound in it."}
	var out := MAGIC.to_ascii_buffer()
	out.resize(HEAD)
	out.encode_u16(4, a.mix_rate)
	out.append_array(a.data)
	var id := id_of(out)
	if not _good(id, out):
		return {"error": "That file can't be used."}
	return {"id": id, "name": clean(file, 60), "s": snappedf(a.get_length(), 0.1), "data": Marshalls.raw_to_base64(out)}


## A WAV's sound under a header of our own: {"wav", "s"} or {"error"}. Mono or stereo, 8 to 32 bits.
static func _wav(b: PackedByteArray) -> Dictionary:
	var bad := {"error": "That WAV can't be read. Save it as an ordinary 16-bit WAV."}
	var at := 12
	var fmt := 0
	var ch := 0
	var rate := 0
	var bits := 0
	for _n in 64:
		if at + 8 > b.size():
			return bad
		var id := b.slice(at, at + 4).get_string_from_ascii()
		var n := b.decode_u32(at + 4)
		at += 8
		if id == "fmt ":
			if n < 16 or at + n > b.size():
				return bad
			fmt = b.decode_u16(at)
			ch = b.decode_u16(at + 2)
			rate = b.decode_u32(at + 4)
			bits = b.decode_u16(at + 14)
			if fmt == 0xFFFE and n >= 26:
				fmt = b.decode_u16(at + 24)
			if not ch in [1, 2] or rate < 6000 or rate > 192000 or not ((fmt == 1 and bits in [8, 16, 24, 32]) or (fmt == 3 and bits == 32)):
				return bad
		elif id == "data":
			if rate == 0:
				return bad
			if n >= 0xFFFFFF00 or n == 0:
				n = b.size() - at  # (written as it was recorded: the length never filled in)
			if at + n > b.size():
				return {"error": "That WAV is cut short. Save it again."}
			var frame := ch * bits / 8
			n -= n % frame
			if n <= 0:
				return {"error": "There's no sound in it."}
			var s := float(n / frame) / rate
			if s > MAX_S + 0.05:
				return {"s": s}
			return {"wav": _riff(b.slice(at, at + n), fmt, ch, rate, bits), "s": s}
		at += n + n % 2
	return bad


static func _riff(data: PackedByteArray, fmt: int, ch: int, rate: int, bits: int) -> PackedByteArray:
	var w := "RIFF....WAVEfmt ".to_ascii_buffer()
	w.resize(44)
	w.encode_u32(4, 36 + data.size())
	w.encode_u32(16, 16)
	w.encode_u16(20, fmt)
	w.encode_u16(22, ch)
	w.encode_u32(24, rate)
	w.encode_u32(28, rate * ch * bits / 8)
	w.encode_u16(32, ch * bits / 8)
	w.encode_u16(34, bits)
	w.encode_u32(36, 0x61746164)
	w.encode_u32(40, data.size())
	w.append_array(data)
	return w


const KBPS1 := [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
const KBPS2 := [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]
const HZ := [44100, 48000, 32000]


## An MP3's frames, its tags and anything else left out: {"mp3", "s"}, or {} when it isn't one (at least 4 frames that follow on
## from each other, all the same kind). Stops counting once it's too long.
static func _mp3(b: PackedByteArray) -> Dictionary:
	var at := 0
	if b.size() > 10 and b.slice(0, 3).get_string_from_ascii() == "ID3":
		at = 10 + ((b[6] & 127) << 21 | (b[7] & 127) << 14 | (b[8] & 127) << 7 | (b[9] & 127))
	var from := -1
	for i in range(at, mini(b.size() - 4, at + 65536)):
		if b[i] != 0xFF:
			continue
		var p := i
		var n := 0
		var kind := _frame(b, p)
		while n < 4 and not kind.is_empty():
			var nx := _frame(b, p + int(kind[0]))
			if not nx.is_empty() and (nx[1] != kind[1] or nx[2] != kind[2]):
				break
			p += int(kind[0])
			kind = nx
			n += 1
		if n >= 4 or (n >= 3 and p >= b.size() - 200):
			from = i
			break
	if from < 0:
		return {}
	var k := _frame(b, from)
	var hz: int = k[1]
	var each: int = k[2]
	at = from
	var count := 0
	while true:
		k = _frame(b, at)
		if k.is_empty() or k[1] != hz or k[2] != each or at + int(k[0]) > b.size():
			break
		at += int(k[0])
		count += 1
		if float(count * each) / hz > MAX_S + 5.0:
			break
	return {"mp3": b.slice(from, at), "s": float(count * each) / hz}


## The Layer III frame here: [its bytes, Hz, samples], or [].
static func _frame(b: PackedByteArray, at: int) -> Array:
	if at < 0 or at + 4 > b.size() or b[at] != 0xFF or (b[at + 1] & 0xE0) != 0xE0 or (b[at + 1] >> 1 & 3) != 1:
		return []
	var ver := b[at + 1] >> 3 & 3  # (3: MPEG 1, 2: MPEG 2, 0: MPEG 2.5)
	var kb := b[at + 2] >> 4
	var sr := b[at + 2] >> 2 & 3
	if ver == 1 or kb == 0 or kb == 15 or sr == 3:
		return []
	var hz: int = HZ[sr] / (1 if ver == 3 else (2 if ver == 2 else 4))
	var each := 1152 if ver == 3 else 576
	return [each / 8 * int(KBPS1[kb] if ver == 3 else KBPS2[kb]) * 1000 / hz + (b[at + 2] >> 1 & 1), hz, each]


static func _pcm(s: AudioStream, most: float) -> PackedByteArray:
	var rate := int(AudioServer.get_mix_rate())
	var p := s.instantiate_playback()
	p.start(0.0)
	var data := PackedByteArray()
	var left := int(most * rate)
	while left > 0:
		var f := p.mix_audio(1.0, mini(left, 4096))
		if f.is_empty():
			break
		var o := data.size()
		data.resize(o + f.size() * 2)
		for i in f.size():
			data.encode_s16(o + i * 2, int(clampf((f[i].x + f[i].y) * 0.5, -1.0, 1.0) * 32767.0))
		left -= f.size()
		if not p.is_playing():
			break
	return _riff(data, 1, 1, rate, 16)
