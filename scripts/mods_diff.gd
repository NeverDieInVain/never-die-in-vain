extends RefCounted
## THEIR MODS AND MINE (the Developer 2026-12-24: "it shows what mods someone is running vs what you have"): which mods keep two
## games apart, one by one, once Mods.mp_key() (still the only gate) says they differ. The page: scripts/mods_diff_panel.gd.
##
## A MOD THAT COUNTS puts something in the key: a data/ file or a patch the key covers, or a custom TSF's own stats. Each has a
## FINGERPRINT of just those files, so two copies that differ only in looks are the same mod here. The others (looks, sounds)
## are never sent.
##
## ON THE WIRE (the join handshake only, scripts/net.gd): "mods": [[id, name, version, fingerprint], ...] in the load order and
## "mods_n", how many there are in all. Nothing else: no path, file name, author or description. At most MODS_MAX of them and
## BYTES_MAX bytes. What comes in is a stranger's: clean() keeps what fits those rules and leaves the rest out.
## Static, and compare() is told everything it goes by: tools/mods_diff_test.gd tries it without a connection.

const MODS_MAX := 64
const ID_MAX := 64
const NAME_MAX := 40
const VERSION_MAX := 16
const FP_MAX := 10
const BYTES_MAX := 14000  # (the list's share of a handshake message: Net.AUTH_MODS_BYTES)

static var _own: Array = []
static var _own_known := false
static var _fps := {}  # a zip's path and time -> its fingerprint


# --- mine ---

## The loaded mods that count, in load order: [{id, name, version, fp}]. Read once: Net.host() asks before anyone joins, so a
## guest turned away in a fight costs the host nothing.
static func own() -> Array:
	if not _own_known:
		var t0 := Time.get_ticks_usec()
		_own = []
		for m: Dictionary in Mods.active:
			var fp := fingerprint(m)
			if fp != "":
				_own.append(_entry(m, fp))
		_own_known = true
		if not Mods.active.is_empty():
			LogBatch.out("MODS: %d of %d loaded count for multiplayer (read in %.1f ms)" % [_own.size(), Mods.active.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	return _own


static func forget() -> void:  # (tests: the loaded mods changed)
	_own_known = false
	_fps.clear()


static func _entry(m: Dictionary, fp: String) -> Dictionary:
	var nm := clean_text(m.get("name", ""), NAME_MAX)
	return {"id": String(m.id), "name": nm if nm != "" else String(m.id), "version": clean_text(m.get("version", ""), VERSION_MAX), "fp": fp}


## The loaded mods that don't count, by name.
static func looks_only() -> Array:
	var ids := own().map(func(e): return e["id"])
	return Mods.active.filter(func(m): return not m.id in ids).map(func(m): return _entry(m, "")["name"])


## A mod's fingerprint, loaded or not: "" when nothing in it counts. The files its settings switch on count with it, so two
## games with the same mod set differently show it as different.
static func fingerprint(m: Dictionary) -> String:
	var fp := _fingerprint(m)
	if m.has("set_zip"):
		var on := _fingerprint({"file": m["set_zip"], "id": m.id})
		if on != "":
			return (fp + "+" + on).md5_text().left(FP_MAX)
	return fp


static func _fingerprint(m: Dictionary) -> String:
	var path := String(m.get("file", ""))
	var folder := bool(m.get("folder", false))
	if m.get("loaded", false) and String(m.get("zip", "")) != "":
		path = String(m["zip"])  # (as it was at launch: that's what the game reads)
		folder = false
	var key := "" if folder else "%s|%d" % [path, FileAccess.get_modified_time(path)]
	if key != "" and _fps.has(key):
		return _fps[key]
	var z: ZIPReader = null
	var names := PackedStringArray()
	if folder:
		Mods._list_files(path, "", names)
	else:
		z = ZIPReader.new()
		if z.open(path) != OK:
			return ""
		names = z.get_files()
	var read := func(f: String) -> PackedByteArray:
		return FileAccess.get_file_as_bytes(path.path_join(f)) if z == null else z.read_file(f)
	var lines := PackedStringArray()
	var patch := Mods.PATCH_DIR + String(m.get("id", "")) + "/"
	for raw: String in names:
		var f := raw.replace("\\", "/").trim_prefix("/")
		if f.ends_with("/"):
			continue
		if Mods._keyed(f):
			var b: PackedByteArray = read.call(raw)
			lines.append("%s:%s" % [f, _md5(b)])
			if f.begins_with("data/equipment/guns/") and f.ends_with(".json"):  # (a gun's own sounds are in the key: Equipment.wire)
				var g = _json(b)
				var st = g.get("stats") if g is Dictionary else null
				for k: String in ["snd_fire", "snd_reload"]:
					var s := str((st as Dictionary).get(k, "")).trim_prefix("res://") if st is Dictionary else ""
					if s != "" and s in names:
						lines.append("%s:%s" % [s, _md5(read.call(s))])
		elif f.begins_with(patch) and f.ends_with(".json"):
			var target := f.trim_prefix(patch).simplify_path()
			if not Mods._keyed(target) or target.to_lower() in Mods.NET_LOCKED:
				continue
			var d = _json(read.call(raw))
			if d is Dictionary and target.begins_with("data/missions/"):
				d.erase("board_art")  # (its picture on this machine's board: Mods._key_text)
				if d.is_empty():
					continue
			if d != null:
				lines.append("%s:%s" % [f, JSON.stringify(d).md5_text()])
		elif f.begins_with("tsf/") and f.get_file() == "tsf.json":  # (a custom machine's own stats: TsfStats.wire)
			var d = _json(read.call(raw))
			if d is Dictionary and (d.get("armour") is Dictionary or d.get("move") is Dictionary):
				lines.append("%s:%s" % [f, JSON.stringify([d.get("armour"), d.get("move")]).md5_text()])
	if z != null:
		z.close()
	lines.sort()
	var fp := "" if lines.is_empty() else "\n".join(lines).md5_text().left(FP_MAX)
	if key != "":
		_fps[key] = fp
	return fp


static func _md5(b: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	if not b.is_empty():
		h.update(b)
	return h.finish().hex_encode()


static func _json(b: PackedByteArray) -> Variant:
	var js := JSON.new()
	return js.data if js.parse(b.get_string_from_utf8()) == OK else null


# --- the wire ---

## {"mods": [...], "mods_n": n}, to go in a handshake message.
static func wire(list: Array = own()) -> Dictionary:
	var out := []
	var room := BYTES_MAX
	for e: Dictionary in list:
		var row := [e["id"], e["name"], e["version"], e["fp"]]
		room -= var_to_bytes(row).size()
		if out.size() >= MODS_MAX or room < 0:
			break
		out.append(row)
	return {"mods": out, "mods_n": list.size()}


## Another game's list from its message: {"list": [{id, name, version, fp}], "n": how many it has}; {} when it sent none (an
## older game): the caller falls back to the one line. A row that isn't one is left out, and still counted in "n".
static func clean(d: Dictionary) -> Dictionary:
	if not d.get("mods") is Array:
		return {}
	var rows: Array = d["mods"]
	var out := []
	var seen := {}
	for r in rows.slice(0, MODS_MAX):
		if not r is Array or (r as Array).size() < 4 or not r[0] is String or not r[3] is String:
			continue
		var id: String = r[0]
		var fp: String = r[3]
		if id == "" or id.length() > ID_MAX or not Mods._id_ok(id) or seen.has(id) or fp == "" or fp.length() > FP_MAX or not fp.is_valid_hex_number():
			continue
		seen[id] = true
		var nm := clean_text(r[1], NAME_MAX)
		out.append({"id": id, "name": nm if nm != "" else id.left(NAME_MAX), "version": clean_text(r[2], VERSION_MAX), "fp": fp})
	var n: int = d["mods_n"] if d.get("mods_n") is int else rows.size()
	return {"list": out, "n": clampi(maxi(n, rows.size()), out.size(), 999)}


## One line of plain text: no control or invisible characters, none that turn the writing round, no [tags].
static func clean_text(v: Variant, most: int) -> String:
	if not v is String:
		return ""
	var out := ""
	for c: String in (v as String).left(most * 4):
		var u := c.unicode_at(0)
		if u < 32 or (u >= 0x7F and u < 0xA0) or u == 0xAD or u == 0x61C or (u >= 0x200B and u <= 0x200F) or (u >= 0x2028 and u <= 0x202E) \
				or (u >= 0x2060 and u <= 0x206F) or u == 0xFEFF or (u >= 0xFFF0 and u <= 0xFFFF) or (u >= 0xE0000 and u <= 0xE0FFF):
			continue
		out += {"[": "(", "]": ")"}.get(c, c)
	return out.strip_edges().left(most).strip_edges()


# --- side by side ---

## theirs: clean()'s; mine: own()'s; installed: id -> {version, fp, ok, on} for theirs I haven't loaded (look_up); leaving: ids
## of mine that are loaded but unticked; clash: does the order of two of my mods matter? (id, id) -> bool.
## {"rows": [{kind, id, name, theirs, yours}], "same": [names], "order": the same mods must go in their order too, "more": how
## many of theirs weren't in the list}. kind: get, broken, on, restart, off, version, contents, order.
static func compare(theirs: Dictionary, mine: Array, installed := {}, leaving: Array = [], clash := Callable()) -> Dictionary:
	var rows := []
	var same := []
	var list: Array = theirs["list"]
	var more: int = maxi(0, int(theirs["n"]) - list.size())
	var have := {}
	for e: Dictionary in mine:
		have[e["id"]] = e
	var ids := {}
	var both := []  # (the same on both sides, in their order)
	for t: Dictionary in list:
		ids[t["id"]] = true
		var row := {"kind": "", "id": t["id"], "name": t["name"], "theirs": _v(t["version"]), "yours": ""}
		if have.has(t["id"]):
			var m: Dictionary = have[t["id"]]
			row["yours"] = _v(m["version"])
			if m["fp"] == t["fp"]:
				same.append(t["name"])
				both.append(t["id"])
				continue
			row["kind"] = "version" if m["version"] != t["version"] else "contents"
		elif installed.has(t["id"]):
			var i: Dictionary = installed[t["id"]]
			row["yours"] = _v(i["version"])
			if i["fp"] != t["fp"]:
				row["kind"] = "version" if i["version"] != t["version"] else "contents"
			elif not i["ok"]:
				row["kind"] = "broken"
			else:
				row["kind"] = "restart" if i["on"] else "on"
		else:
			row["kind"] = "get"
		rows.append(row)
	for e: Dictionary in mine:
		if not ids.has(e["id"]) and more == 0:  # (a list cut short: it may be among the ones left out)
			rows.append({"kind": "restart" if e["id"] in leaving else "off", "id": e["id"], "name": e["name"], "theirs": "", "yours": _v(e["version"])})
	var here := mine.map(func(e): return e["id"]).filter(func(id): return id in both)
	var order := false
	if here != both:
		for i in both.size():  # (another order only counts where two mods out of step set the same file)
			for j in range(i + 1, both.size()):
				if not order and here.find(both[i]) > here.find(both[j]) and (not clash.is_valid() or clash.call(both[i], both[j])):
					order = true
	if order and rows.is_empty():
		for i in both.size():
			var at := here.find(both[i])
			if at != i:
				rows.append({"kind": "order", "id": both[i], "name": have[both[i]]["name"], "theirs": "#%d" % (i + 1), "yours": "#%d" % (at + 1)})
	return {"rows": rows, "same": same, "order": order, "more": more}


static func _v(version: String) -> String:
	return version if version.to_lower().begins_with("v") else "v" + version


## Theirs against this game as it is now, the mods folder looked at again first.
static func against(theirs: Dictionary) -> Dictionary:
	Mods.refresh()
	var on := ticked()
	var mine := own()
	var loaded := mine.map(func(e): return e["id"])
	var installed := {}
	for t: Dictionary in theirs["list"]:
		var m := Mods.find_mod(t["id"])
		if not m.is_empty() and not t["id"] in loaded:
			installed[t["id"]] = {"version": clean_text(m.version, VERSION_MAX), "fp": fingerprint(m), "ok": m.ok, "on": m.id in on}
	return compare(theirs, mine, installed, loaded.filter(func(id): return not id in on), _clash)


## Do two loaded mods set the same data file, so that their order counts?
static func _clash(a: String, b: String) -> bool:
	var ta := _targets(a)
	return _targets(b).any(func(f): return f in ta)


static func _targets(id: String) -> Array:
	var patch := Mods.PATCH_DIR + id + "/"
	return Array(Mods.files_of(Mods.find_mod(id))).map(func(f): return String(f).trim_prefix(patch)).filter(func(f): return Mods._keyed(f))


## The mods ticked in MODS (a test run's own come from --mods).
static func ticked() -> Array:
	var on := Array(Game.get_setting("mods", "enabled", []))
	if Mods.testing:
		for m in Mods.active:
			if not m.id in on:
				on.append(m.id)
	return on


# --- switching mine to match ---

## What to tick and in which order so that the next launch has exactly their mods that count, my others left as they are:
## {"on": [names], "off": [names], "enabled", "order", "check": [mods to check first]}; {} when what's installed can't do it.
static func plan(theirs: Dictionary) -> Dictionary:
	if int(theirs["n"]) != (theirs["list"] as Array).size():
		return {}
	var ids: Array = (theirs["list"] as Array).map(func(t): return t["id"])
	var was := ticked()
	var on := was.duplicate()
	for m: Dictionary in Mods.found:
		if m.ok and m.id in on and not m.id in ids and fingerprint(m) != "":
			_drop(String(m.id), on)
	for t: Dictionary in theirs["list"]:
		var m := Mods.find_mod(t["id"])
		if m.is_empty() or not m.ok or fingerprint(m) != t["fp"] or not _add(m, on, ids):
			return {}
	var order: Array = Mods.ordered(Array(Game.get_setting("mods", "order", []))).map(func(x): return x.id).filter(func(x): return x != "")
	var turn := 0
	for i in order.size():  # (theirs take the places they already have between my others, in their order)
		if order[i] in ids:
			order[i] = ids[turn]
			turn += 1
	var there := []
	for m: Dictionary in Mods.ordered(order):
		if not m.ok or not m.id in on:
			continue
		if Mods.needs_missing(m, on, there).is_empty():
			there.append(m.id)
	if there.filter(func(id): return id in ids) != ids:
		return {}
	var name_of := func(id): return clean_text(Mods.find_mod(id).get("name", id), NAME_MAX)
	var fresh := on.filter(func(id): return not id in was)
	return {"on": fresh.map(name_of), "off": was.filter(func(id): return not id in on).map(name_of), "enabled": on, "order": order,
		"check": fresh.map(func(id): return Mods.find_mod(id))}


static func _drop(id: String, on: Array) -> void:
	on.erase(id)
	for m: Dictionary in Mods.found:
		if m.id in on and id in m.get("requires", []):
			_drop(String(m.id), on)


## Ticks m and what it needs; false when that's a mod I don't have, or one that counts and they don't have.
static func _add(m: Dictionary, on: Array, ids: Array) -> bool:
	if m.id in on:
		return true
	on.append(m.id)
	for r: String in m.get("requires", []):
		var d := Mods.find_mod(r)
		if d.is_empty() or not d.ok or (not r in ids and fingerprint(d) != "") or not _add(d, on, ids):
			return false
	return true


## Saves a plan's ticks and order, each new mod through the safety check first. "" or why not (nothing's saved then).
static func apply(p: Dictionary) -> String:
	for m: Dictionary in p["check"]:
		var why := Mods.scan(m.file)
		if why != "":
			m.ok = false
			m.status = "REFUSED: " + why
			return "%s: %s" % [clean_text(m.name, NAME_MAX), why]
	Game.set_setting("mods", "enabled", p["enabled"])
	Game.set_setting("mods", "order", p["order"])
	return ""


# --- the host's line ---

## Why a guest was turned away, for the host. The guest's own names for its mods stay out of it: a stranger at the door doesn't
## get to write on the host's screen.
static func host_line(guest: Dictionary) -> String:
	var c := compare(guest, own(), {}, [], _clash)
	var by := {}
	for r: Dictionary in c["rows"]:
		by.get_or_add(r["kind"], []).append(r)
	var mine := {}
	for e: Dictionary in own():
		mine[e["id"]] = e["name"]
	var out := "Their mods don't match yours."
	if by.has("off"):
		out += " They don't have: %s." % names(by["off"].map(func(r): return r["name"]))
	var other: Array = by.get("version", []) + by.get("contents", [])
	if not other.is_empty():
		out += " They have another copy of: %s." % names(other.map(func(r): return mine[r["id"]]))
	var extra: int = by.get("get", []).size() + c["more"]
	if extra > 0:
		out += " They have %d mod%s you don't." % [extra, "" if extra == 1 else "s"]
	if by.has("order"):
		out += " They have the same mods in another order."
	return out


## "A, B, C +2 more"
static func names(list: Array, most := 3) -> String:
	return ", ".join(list.slice(0, most)) + (" +%d more" % (list.size() - most) if list.size() > most else "")
