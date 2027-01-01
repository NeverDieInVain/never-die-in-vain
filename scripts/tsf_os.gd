extends RefCounted
## THE TSF OPERATING SYSTEM (0.7.11; a player 2026-12-22, "Enhanced pintle gun + autofire controls"; the Developer: "additional functionality
## that players can do in their OS, with configs set from the hangar as operating system config", "basic word recognition for commands like
## old text based adventure games"). What the console (TsfOsConsole, O) understands, and the settings it changes:
##
##   - each shoulder pylon's FIRE MODE (auto: the gun's full rate, as it always was; semi; burst; follow: the hand guns' selector), on the
##     triggers and on PINTLE AUTO alike (Weapons._pylon_wants),
##   - how far out and at which BETA PINTLE AUTO engages (allows()). Only ever LESS than the pylon's own fire control does (PylonFcs):
##     a choice, never a better gun,
##   - what PINTLE AUTO takes FIRST of what it can bear on ("first": weigh()), and whether it fires its 120 mm ("big": all the classes, on; none, off, as standard; or
##     only those named:
##     the Developer's playtest 2026-11-22, "that mode should be bullets only"; Weapons._auto_barrel),
##   - the machine's own (`sys`): Z's zoom, the hand guns' selector, the low ammunition and fuel warnings, the pylons at the start of a sortie,
##     PINTLE AUTO's camera, the HUD's brightness, the quick turn (Q + D / A + E: a set angle, or for as long as it's held), what a mod's missiles lock first; and the flashlight (`lamps`, on or off: never saved; sys "light": on by itself in low light).
##
## `cur` is what's running now. The START-UP settings and the named PRESETS are saved with the pilot (and on the account, so a new pilot
## starts with the last one's, as the TSF's fit is): the hangar's OS tab (scripts/os_config.gd) or SAVE in the console. FOUR PYLONS: 1 and 2 the
## shoulders', 3 and 4 the extra arms (AuxPylons, a mod's machines: no 120 mm); L is 1 and 3. The A-10's rotaries have range, targets and
## priority only (no fire mode: they spin).
## Tests: tools/tsf_os_test.gd.

const KEY := "tsf_os"
const MODES := ["auto", "semi", "burst", "follow"]
const MODE_NAMES := {"auto": "FULL AUTO", "semi": "SEMI", "burst": "BURST", "follow": "AS THE HAND GUNS"}
## The classes PINTLE AUTO engages, as the pilot names them (cls): the Heavy Laser-class is a LASER, "special" the Fort-class, the Reaver and
## a mod's big BETA.
const KINDS := ["laser", "grappler", "tank", "destroyer", "special", "warrior"]
const KIND_NAMES := {"laser": "LASER-CLASS", "grappler": "GRAPPLER-CLASS", "tank": "TANK-CLASS", "destroyer": "DESTROYER-CLASS", "special": "BIG BETA", "warrior": "SOLDIER-CLASS"}
const CLS := {"heavy_laser": "laser", "fort": "special", "reaver": "special", "big": "special"}
const SHORT := {"special": "BIG BETA", "laser": "LASER", "grappler": "GRAPPLER", "tank": "TANK", "destroyer": "DESTROYER", "warrior": "SOLDIER", "tsf": "TSF"}
const SIDES := ["LEFT PYLON", "RIGHT PYLON", "EXTRA LEFT PYLON", "EXTRA RIGHT PYLON"]
const PYLONS := 4
const FIRST_K := 1.0e4  # a class put first outweighs any score of the next one's
const LOCK_KINDS := ["laser", "grappler", "tank", "destroyer", "warrior", "tsf"]  # (MissileLock.KINDS)
const ZOOMS := [2, 3, 4, 5, 7, 10, 14, 20]  # (ZoomView.LEVELS)
const OUTS := ["", "out", "auto"]
const OUT_NAMES := {"": "STOWED", "out": "OUT", "auto": "OUT, AUTOFIRE ON"}
const RANGE_MIN := 50
const RANGE_MAX := 1500  # m: the furthest any class is engaged from; at or past it is no limit
const TURN_MIN := 15  # degrees
const PRESETS_MAX := 8
const NAME_MAX := 16
const NamedSaves := preload("res://scripts/named_saves.gd")

static var cur: Array = _four()
static var _limited := [false, false, false, false]  # (weigh() is asked of every BETA at each scan: this first)
static var any_first := false  # (a priority set on any of them: each gun's picks sorted on its own)
static var _apart := [false, false]  # (the shoulder pair, the extra pair: its two guns told different things)
static var sys: Dictionary = sys_default()
static var lamps := true  # the flashlight now, or underground the site's lamps (scripts/flashlight.gd)
static var _lamps_want := true  # (what it would be by itself: each change of that takes it over from the key)
static var _under_f := -9
static var os_name := ""  # what the pilot calls the operating system ("": nothing yet): own_name
# (what's asked each frame or tick, out of `sys`)
static var zoom_at := 3
static var warn_ammo := 0.2
static var warn_fuel := 20.0
static var hud_k := 1.0
static var pylon_cam := true


static func side_default() -> Dictionary:
	return {"mode": "auto", "range": 0, "targets": [], "first": [], "big": []}  # (range 0: the pylon's own; targets []: all of KINDS)


static func _four() -> Array:
	return range(PYLONS).map(func(_i): return side_default())


## zoom: Z's; hands: the hand guns' selector at the start ("" as it was left); out: OUTS; ammo, fuel: %, ammo 0 never; hud: %; locks: LOCK_KINDS.
static func sys_default() -> Dictionary:
	return {"zoom": 5, "hands": "", "out": "", "ammo": 20, "fuel": 20, "cam": true, "hud": 100, "locks": [], "light": false, "turn": 180}


static func _clean_sys(v) -> Dictionary:
	var out := sys_default()
	if not v is Dictionary:
		return out
	out["zoom"] = clean_zoom(_num(v, "zoom", 5.0))
	out["ammo"] = clean_ammo(_num(v, "ammo", 20.0))
	out["fuel"] = clampi(roundi(_num(v, "fuel", 20.0)), 20, 90)  # (never later than BINGO)
	out["hud"] = clampi(roundi(_num(v, "hud", 100.0)), 40, 100)
	if str(v.get("hands", "")) in ["auto", "semi", "burst"]:
		out["hands"] = str(v["hands"])
	if str(v.get("out", "")) in OUTS:
		out["out"] = str(v["out"])
	out["cam"] = v.get("cam", true) is not bool or bool(v.get("cam", true))
	out["locks"] = _order(v.get("locks", null), LOCK_KINDS)
	out["light"] = v.get("light", false) is bool and bool(v.get("light", false))
	out["turn"] = clean_turn(_num(v, "turn", 180.0))
	return out


static func _num(v: Dictionary, k: String, dflt: float) -> float:
	var x = v.get(k, dflt)
	return float(x) if (x is float or x is int) and is_finite(float(x)) else dflt


static func clean_zoom(m: float) -> int:
	var best := 0
	for i in ZOOMS.size():
		if absf(float(ZOOMS[i]) - m) < absf(float(ZOOMS[best]) - m):
			best = i
	return ZOOMS[best]


## The quick turn (PilotMech._turn_programmed): TURN_MIN to 180 degrees, 0 held.
static func clean_turn(a: float) -> int:
	return 0 if a <= 0.0 else clampi(roundi(a), TURN_MIN, 180)


static func clean_ammo(p: float) -> int:
	return 0 if p <= 0.0 else clampi(roundi(p), 5, 90)


## Those of `of` in `a`, in a's own order, each once.
static func _order(a, of: Array) -> Array:
	var out: Array = []
	if a is Array:
		for k in a:
			if k is String and k in of and not k in out:
				out.append(k)
	return out


# --- the settings ---

static func _clean_side(v) -> Dictionary:
	var out := side_default()
	if not v is Dictionary:
		return out
	if String(str(v.get("mode", ""))) in MODES:
		out["mode"] = String(str(v["mode"]))
	var r = v.get("range", 0)
	if (r is float or r is int) and is_finite(float(r)):
		out["range"] = clean_range(float(r))
	if v.get("targets", null) is Array:
		out["targets"] = clean_targets(v["targets"])
	out["first"] = _order(v.get("first", null), KINDS)
	if v.get("big", null) is Array:
		out["big"] = KINDS.filter(func(k): return k in v["big"])
		if out["big"] == ["laser", "grappler", "tank", "destroyer"]:
			out["big"] = KINDS.duplicate()  # (ON, saved before 0.8.1: those were all of them)
	return out


static func clean_range(m: float) -> int:
	return 0 if m <= 0.0 or m >= float(RANGE_MAX) else maxi(roundi(m), RANGE_MIN)


## In KINDS' order, each once; [] when that's all of them.
static func clean_targets(a: Array) -> Array:
	var out: Array = KINDS.filter(func(k): return k in a)
	return [] if out.size() == KINDS.size() else out


## Four of them. A save of two (the shoulders'): the extra arms as their side's.
static func _clean_four(v) -> Array:
	if not v is Array or not (v as Array).size() in [2, PYLONS]:
		return _four()
	return range(PYLONS).map(func(i): return _clean_side(v[i % (v as Array).size()]))


## {"start": [four], "sys": {}, "name": the OS's own, "presets": [{"name", "sides": [four], "autofire": "" (as it is) | "on" | "off"}]}
static func saved() -> Dictionary:
	var v = Pilots.me.get(KEY, null) if Pilots.has_pilot() and not Pilots.is_stand_in() else null
	if not v is Dictionary:
		v = Pilots.account.get(KEY, null)
	if not v is Dictionary:
		v = {}
	var ps: Array = []
	if v.get("presets", null) is Array:
		for p in v["presets"]:
			if p is Dictionary and ps.size() < PRESETS_MAX:
				var n := clean_name(str(p.get("name", "")))
				if n != "" and not ps.any(func(q): return q["name"] == n):
					var af := str(p.get("autofire", ""))
					ps.append({"name": n, "sides": _clean_four(p.get("sides", null)), "autofire": af if af in ["on", "off"] else ""})
	return {"start": _clean_four(v.get("start", null)), "sys": _clean_sys(v.get("sys", null)), "presets": ps, "name": NamedSaves.clean_name(str(v.get("name", "")))}


## What the pilot calls their operating system; "" for nothing, or in a story's premade pilot's machine.
static func own_name() -> String:
	return String(saved()["name"]) if Pilots.persona.is_empty() else ""


static func name_it(t: String) -> void:  # (not set_name: a script object has its own)
	var d := saved()
	d["name"] = NamedSaves.clean_name(t)
	store(d)
	os_name = own_name()


static func store(d: Dictionary) -> void:
	Pilots.account[KEY] = d.duplicate(true)
	if Pilots.has_pilot() and not Pilots.is_stand_in():
		Pilots.me[KEY] = d.duplicate(true)
		Pilots.save_pilot()
	else:
		Pilots.save_account()


## A sortie's start: the start-up settings. w: its Weapons (null: none, tests).
static func boot(w = null) -> void:
	var d := saved()
	apply(d["start"])
	apply_sys(d["sys"])
	lamps = false
	_lamps_want = false
	os_name = own_name()
	if w != null:
		w.os_start = sys["out"]
		if sys["hands"] != "" and String(sys["hands"]).to_upper() in w.gun_modes():
			Weapons.fire_mode = String(sys["hands"]).to_upper()


static func apply(sides: Array) -> void:
	cur = _clean_four(sides.duplicate(true))
	any_first = false
	for i in PYLONS:
		var s: Dictionary = cur[i]
		_limited[i] = int(s["range"]) > 0 or not (s["targets"] as Array).is_empty() or not (s["first"] as Array).is_empty()
		any_first = any_first or not (s["first"] as Array).is_empty()
	for p in 2:
		_apart[p] = ["range", "targets", "first"].any(func(k): return str(cur[p * 2][k]) != str(cur[p * 2 + 1][k]))


static func apply_sys(s: Dictionary) -> void:
	sys = _clean_sys(s.duplicate(true))
	zoom_at = ZOOMS.find(sys["zoom"])
	warn_ammo = float(sys["ammo"]) / 100.0
	warn_fuel = float(sys["fuel"])
	hud_k = float(sys["hud"]) / 100.0
	pylon_cam = sys["cam"]


static func clean_name(t: String) -> String:
	return " ".join(_split(t)).left(NAME_MAX).strip_edges()


static func preset_index(presets: Array, nm: String) -> int:
	var n := clean_name(nm)
	for i in presets.size():
		if String(presets[i]["name"]) == n:
			return i
	return -1


# --- what the guns ask ---

## Pylon i's fire mode now: AUTO / SEMI / BURST (Weapons.fire_mode's words).
static func mode(i: int) -> String:
	var m := String(cur[i]["mode"])
	return Weapons.fire_mode if m == "follow" else m.to_upper()


## The class a mark counts as here (KINDS).
static func cls(c: Dictionary) -> String:
	var k := String(Swarm.bkind_or(c, ""))
	return CLS.get(k, k)


## May PINTLE AUTO's gun i engage creature c, `me` where the machine is?
static func allows(i: int, c: Dictionary, me: Vector3) -> bool:
	if not _limited[i]:
		return true
	var s: Dictionary = cur[i]
	var t: Array = s["targets"]
	if not t.is_empty() and not cls(c) in t:
		return false
	var r := float(s["range"])
	return r <= 0.0 or Swarm.bpos(c).distance_to(me) <= r


## What creature c's score is worth to PINTLE AUTO's gun i: 0 not to be engaged, 1 as it is, far more for a class told to go first.
static func weigh(i: int, c: Dictionary, me: Vector3) -> float:
	if not _limited[i]:
		return 1.0
	if not allows(i, c, me):
		return 0.0
	var f: Array = cur[i]["first"]
	var k := f.find(cls(c))
	return 1.0 if k < 0 else pow(FIRST_K, f.size() - k)


## A pair's candidates ([.., creature, ..], best first), only the best few of which are looked at: its two guns told different things, each gun's
## own best in turn, or the one after tanks would fill the list and the other, told to leave them, find nothing. of: (entry, gun 0 / 1) -> its score.
static func fair(cands: Array, pair: int, of: Callable) -> Array:
	if not _apart[pair]:
		return cands
	var own: Array = []
	for g in 2:
		var l := cands.filter(func(e): return float(of.call(e, g)) > 0.0)
		l.sort_custom(func(a, b): return float(of.call(a, g)) > float(of.call(b, g)))
		own.append(l.slice(0, 16))
	var out: Array = []
	for k in 16:
		for g in 2:
			if k < own[g].size() and not out.any(func(e): return is_same(e, own[g][k])):
				out.append(own[g][k])
	return out


## A gun's own picks ([score, ...]), best first: only needed with a priority set (the guns share one list, sorted by the better of their scores).
static func sort_picks(picks: Array) -> void:
	if any_first:
		for p: Array in picks:
			p.sort_custom(func(a, b): return float(a[0]) > float(b[0]))


## The classes PINTLE AUTO's gun i puts its 120 mm on.
static func big(i: int) -> Array:
	return cur[i]["big"]


## A missile launcher's own ranks (MissileLock.Cfg.rank, per MissileLock.KINDS: lower first) with the pilot's order before them.
static func lock_rank(own: PackedInt32Array) -> PackedInt32Array:
	var l: Array = sys["locks"]
	if l.is_empty():
		return own
	var out := own.duplicate()
	for k in out.size():
		var at := l.find(String(MissileLock.KINDS[k]))
		out[k] = at if at >= 0 else out[k] + l.size()
	return out


## On by itself: underground always, in low light if that's chosen. The key and LIGHTS hold till that changes.
static func lamps_tick(under: bool, dark: bool) -> void:
	var want: bool = under or (dark and bool(sys["light"]))
	if want != _lamps_want:
		_lamps_want = want
		lamps = want


## A site underground has its lamps up (dim, this frame or the last).
static func underground() -> bool:
	return Engine.get_process_frames() - _under_f <= 1


## The machine's lamps underground (HiveTunnels, DriftCavern), each frame: LIGHTS OFF, and back.
static func dim(lights: Array) -> void:
	_under_f = Engine.get_process_frames()
	lamps_tick(true, false)
	for l: Light3D in lights:
		if l == null or lamps != l.has_meta("os_energy"):
			continue
		if lamps:
			l.light_energy = l.get_meta("os_energy")
			l.remove_meta("os_energy")
		else:
			l.set_meta("os_energy", l.light_energy)
			l.light_energy = 0.0


# --- the words ---

## What each word means to it. "": a word that adds nothing ("set the left pylon TO burst").
const WORDS := {
	"PYLON": "PYLON", "PYLONS": "PYLON", "PINTLE": "PYLON", "PINTLES": "PYLON", "PYL": "PYLON", "SHOULDER": "PYLON", "SHOULDERS": "PYLON",
	"L": "L", "LEFT": "L", "R": "R", "RIGHT": "R", "LR": "LR", "RL": "LR", "BOTH": "LR", "ALL": "ALL", "EVERYTHING": "ALL", "ANYTHING": "ALL", "ANY": "ALL",
	"FIREMODE": "MODE", "MODE": "MODE", "SELECTOR": "MODE",
	"AUTO": "AUTO", "AUTOMATIC": "AUTO", "AUTOFIRE": "AUTOFIRE", "FULLAUTO": "FULLAUTO", "SEMI": "SEMI", "SEMIAUTO": "SEMI", "SINGLE": "SEMI",
	"BURST": "BURST", "BURSTS": "BURST", "FOLLOW": "FOLLOW", "SLAVE": "FOLLOW", "SLAVED": "FOLLOW", "MATCH": "FOLLOW", "SYNC": "FOLLOW", "LINK": "FOLLOW", "COPY": "FOLLOW",
	"RANGE": "RANGE", "DISTANCE": "RANGE", "REACH": "RANGE", "WITHIN": "RANGE", "INSIDE": "RANGE", "UNDER": "RANGE", "LIMIT": "RANGE",
	"TARGET": "TARGET", "TARGETS": "TARGET", "TARGETING": "TARGET", "ENGAGE": "TARGET", "SHOOT": "TARGET", "ATTACK": "TARGET", "KILL": "TARGET",
	"IGNORE": "NOT", "NOT": "NOT", "NO": "NOT", "EXCEPT": "NOT", "AVOID": "NOT", "WITHOUT": "NOT", "BUT": "NOT",
	"TANK": "tank", "TANKS": "tank", "LASER": "laser", "LASERS": "laser", "GRAPPLER": "grappler", "GRAPPLERS": "grappler", "DESTROYER": "destroyer", "DESTROYERS": "destroyer",
	"SOLDIER": "warrior", "SOLDIERS": "warrior", "WARRIOR": "warrior", "WARRIORS": "warrior", "FORT": "special", "FORTS": "special", "BIG": "special",
	"SPECIAL": "special", "SPECIALS": "special", "REAVER": "special", "REAVERS": "special",
	"PRIORITY": "FIRST", "PRIORITIES": "FIRST", "PRIORITISE": "FIRST", "PRIORITIZE": "FIRST", "FIRST": "FIRST", "PREFER": "FIRST", "BEFORE": "FIRST",
	"120MM": "BIG", "36MM": "SMALL", "EXTRA": "EXTRA", "EXTRAS": "EXTRA", "THEN": "", "OVER": "", "ORDER": "", "MM": "",
	"ON": "ON", "OFF": "OFF", "RESET": "RESET", "STANDARD": "RESET", "DEFAULT": "RESET", "DEFAULTS": "RESET", "NORMAL": "RESET",
	"FULL": "FULL", "MAX": "FULL", "MAXIMUM": "FULL", "UNLIMITED": "FULL", "FIRE": "FIRE",
	"SET": "", "TO": "", "THE": "", "MY": "", "A": "", "AN": "", "AND": "", "PLEASE": "", "GUN": "", "GUNS": "", "USE": "", "MAKE": "", "PUT": "",
	"CHANGE": "", "SWITCH": "", "TURN": "", "IN": "", "INTO": "", "FOR": "", "AT": "", "OF": "", "WITH": "", "ONLY": "", "JUST": "", "ROUND": "", "ROUNDS": "",
	"METRES": "", "METERS": "", "M": "", "ENEMY": "", "ENEMIES": "", "BETA": "", "CLASS": "", "TYPE": "", "TYPES": "", "OUT": "", "HAND": "", "HANDS": "",
	"HANDHELD": "", "HANDHELDS": "", "RIFLE": "", "RIFLES": "", "FIRING": "", "THEM": "", "IT": "", "I": "", "WANT": "", "AS": "",
}
const VERBS := {"NAME": "NAME", "RENAME": "NAME", "HELP": "HELP", "COMMANDS": "HELP", "CLEAR": "CLEAR", "CLS": "CLEAR", "EXIT": "EXIT", "QUIT": "EXIT", "CLOSE": "EXIT", "STATUS": "STATUS", "SHOW": "STATUS",
	"SAVE": "SAVE", "RUN": "RUN", "LOAD": "RUN", "PRESET": "RUN", "PRESETS": "PRESETS", "LIST": "PRESETS", "EXT": "CAMERA", "CAMERA": "CAMERA", "CAM": "CAMERA", "AIM": "AIM", "ASSIST": "AIM"}
## The machine's own settings (_machine), taken before the pylons'.
const SYS_WORDS := {"ZOOM": "ZOOM", "OPTICS": "ZOOM", "LIGHT": "LAMPS", "LIGHTS": "LAMPS", "LAMP": "LAMPS", "LAMPS": "LAMPS", "HEADLIGHT": "LAMPS", "HEADLIGHTS": "LAMPS", "FLASHLIGHT": "LAMPS", "TORCH": "LAMPS",
	"WARN": "WARN", "WARNING": "WARN", "WARNINGS": "WARN", "ALERT": "WARN", "AMMO": "AMMO", "AMMUNITION": "AMMO", "FUEL": "FUEL", "PROPELLANT": "FUEL",
	"HUD": "HUD", "BRIGHTNESS": "HUD", "START": "START", "STARTUP": "START", "MISSILE": "MISSILE", "MISSILES": "MISSILE",
	"HAND": "HANDS", "HANDS": "HANDS", "HANDHELD": "HANDS", "HANDHELDS": "HANDS", "RIFLE": "HANDS", "RIFLES": "HANDS", "CAMERA": "CAMERA", "CAM": "CAMERA"}
## The quick turn's own words (_quick_turn). TURN alone adds nothing elsewhere ("turn autofire on").
const TURN_NAMES := ["PIVOT", "PIVOTS", "QUICKTURN", "ROTATE", "ROTATION"]
const TURN_HELD := ["HELD", "HOLD", "HOLDING"]
const TURN_WORDS := ["TURN", "TURNS", "QUICK", "DEGREES", "DEGREE", "DEG", "HALF", "WHILE", "KEY", "KEYS"]
## (what a line it can't follow is measured against, for DID YOU MEAN)
const EXAMPLES := ["PYLON LR FIREMODE BURST", "PYLON LR FIREMODE SEMI", "PYLON LR FIREMODE AUTO", "PYLON LR FIREMODE FOLLOW", "PYLON LR RANGE 300", "PYLON LR TARGET TANKS",
	"PYLON LR TARGET LASERS", "PYLON LR TARGET ALL", "PYLON AUTO ON", "PYLON AUTO OFF", "PYLON RESET", "STATUS", "SAVE", "PRESETS", "HELP", "HELP PYLON", "CLEAR", "EXIT",
	"PYLON 3 FIREMODE BURST", "PYLON LR PRIORITY LASERS GRAPPLERS", "PYLON LR PRIORITY OFF", "PYLON LR 120MM ON", "PYLON LR 120MM OFF", "PYLON CAMERA ON", "PYLON CAMERA OFF",
	"HANDS FIREMODE BURST", "HANDS 120MM", "HANDS 36MM", "ZOOM 10", "LIGHTS ON", "LIGHTS OFF", "LIGHTS AUTO", "LIGHTS AUTO OFF", "WARN AMMO 30", "WARN AMMO OFF", "WARN FUEL 40", "HUD BRIGHTNESS 80",
	"NAME", "START PYLONS OUT", "START PYLONS STOWED", "START PYLONS AUTO", "MISSILES PRIORITY LASERS GRAPPLERS", "MISSILES PRIORITY OFF", "HELP MACHINE", "TURN 75", "TURN 180", "TURN HELD",
	"EXT CAMERA ON", "EXT CAMERA OFF", "AIM ASSIST ON", "AIM ASSIST OFF"]


## A line's words: upper case, letters and digits ("pylonLR" -> PYLON LR, "300m" -> 300, "0.5km" -> 500).
static func _split(line: String) -> Array:
	var s := ""
	for ch in line.to_upper():
		s += ch if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "." else " "
	var out: Array = []
	for w: String in s.split(" ", false):
		w = w.trim_prefix(".").trim_suffix(".")
		if w == "":
			continue
		out.append(w)
	return out


static func words(line: String) -> Array:
	var glued := RegEx.create_from_string("^(PYLONS?|PINTLES?|PYL)(LR|RL|L|R|LEFT|RIGHT|BOTH|AUTO|[1-4])$")
	var num := RegEx.create_from_string("^X?(\\d+(?:\\.\\d+)?)(M|KM|X|DEG)?$")
	var out: Array = []
	for w: String in _split(line):
		var g := glued.search(w)
		if g != null:
			var tail := g.get_string(2)
			out.append(g.get_string(1))
			out.append(tail.to_float() if tail.is_valid_int() else tail)
			continue
		var n := num.search(w)
		if n != null:
			out.append(n.get_string(1).to_float() * (1000.0 if n.get_string(2) == "KM" else 1.0))
			continue
		if w in ["KM", "K"] and not out.is_empty() and out[-1] is float:  # ("1 km")
			out[-1] = float(out[-1]) * 1000.0
			continue
		if w == "MM" and not out.is_empty() and out[-1] is float:  # ("120 mm")
			out[-1] = "%dMM" % int(out[-1])
			continue
		out.append(w)
	return out


## A word in `table`, or the one it's a slip of the keys from (one letter out, two in a long word; never a guess between two meanings). "?": none.
static func _meaning(w: String, table: Dictionary) -> String:
	if table.has(w):
		return String(table[w])
	if w.length() < 4:
		return "?"
	var best := 99
	var found := "?"
	for k: String in table:
		if k.length() < 4:
			continue
		var d := _slips(w, k)
		if d > (2 if mini(w.length(), k.length()) >= 7 else 1):
			continue
		if d < best:
			best = d
			found = String(table[k])
		elif d == best and found != String(table[k]):
			found = "?"
	return found


## How many letters are wrong, missing, extra or swapped with the next.
static func _slips(a: String, b: String) -> int:
	if absi(a.length() - b.length()) > 2:
		return 99
	var rows: Array = [range(b.length() + 1)]
	for i in range(1, a.length() + 1):
		var row: Array = [i]
		for j in range(1, b.length() + 1):
			var c := 0 if a[i - 1] == b[j - 1] else 1
			var v := mini(mini(int(rows[i - 1][j]) + 1, int(row[j - 1]) + 1), int(rows[i - 1][j - 1]) + c)
			if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
				v = mini(v, int(rows[i - 2][j - 2]) + 1)
			row.append(v)
		rows.append(row)
	return int(rows[a.length()][b.length()])


## What a pylon command asks for: {"sides": [0..3], and any of "mode", "range", "targets", "first", "big", "autofire" ("on" / "off" / "flip"),
## "reset": true}, or {"error": why}. Known words in any order; one it doesn't know and nothing is changed. `have`: the pylons this machine has
## ("pylon 3 burst" on one with two of them is the burst's 3).
static func parse_pylon(line: String, have := [0, 1]) -> Dictionary:
	var t: Array = []  # meanings, numbers as they are
	var by_no: Array = []  # pylons named by number
	var ws := words(line)
	for wi in ws.size():
		var w = ws[wi]
		if w is float:
			var next = ws[wi + 1] if wi + 1 < ws.size() else ""
			var burst3: bool = float(w) == 3.0 and next is String and (next in ["ROUND", "ROUNDS"] or (String(WORDS.get(next, "")) == "BURST" and not 2 in have))
			if not t.is_empty() and t[-1] is String and t[-1] in ["PYLON", "P#"] and float(w) in [1.0, 2.0, 3.0, 4.0] and not burst3:
				by_no.append(int(w) - 1)
				t.append("P#")
				continue
			t.append(w)
			continue
		var m := _meaning(w, WORDS)
		if m == "?":
			return {"error": "I DON'T KNOW \"%s\"." % String(w).left(24)}
		if m == "" and w in ["ROUND", "ROUNDS"] and not t.is_empty() and t[-1] is float:
			t.pop_back()  # ("3 round burst": the 3 isn't a range)
		elif m == "BURST" and not t.is_empty() and t[-1] is float and float(t[-1]) == 3.0:
			t.pop_back()
		elif m == "BURST" and wi + 1 < ws.size() and ws[wi + 1] is float and float(ws[wi + 1]) == 3.0:
			ws[wi + 1] = "ROUND"  # ("burst 3")
		if m != "":
			t.append(m)
	# (pairs that mean one thing)
	var i := 0
	while i < t.size() - 1:
		var a = t[i]
		var b = t[i + 1]
		var join := ""
		if a is String and b is String:
			if a == "FIRE" and b == "MODE":
				join = "MODE"
			elif a == "FULL" and b == "AUTO":
				join = "FULLAUTO"
			elif a == "SEMI" and b == "AUTO":
				join = "SEMI"
			elif a == "AUTO" and b == "FIRE" and not (i + 2 < t.size() and t[i + 2] is String and t[i + 2] == "MODE"):
				join = "AUTOFIRE"
			elif (a == "ALL" and b == "PYLON") or (a == "PYLON" and b == "ALL" and not "TARGET" in t):
				join = "PYLON"  # (no side named: both)
			elif (a == "TARGET" and b in ["FIRST", "BIG"]) or (b == "TARGET" and a in ["FIRST", "BIG"]):
				join = b if a == "TARGET" else a  # ("target priority", "120mm target grapplers")
			elif a == "BIG" and b == "ON":
				join = "BIG"  # ("120mm on")
			elif a == "ON" and (b in KINDS or b == "BIG"):
				join = b  # ("120mm on grapplers")
		if join != "":
			t[i] = join
			t.remove_at(i + 1)
		else:
			i += 1
	var out := {}
	var named := []
	for k in PYLONS:
		if k in by_no or (by_no.is_empty() and ("LR" in t or ("L" if k % 2 == 0 else "R") in t or not ("L" in t or "R" in t)) and (k >= 2 or not "EXTRA" in t)):
			named.append(k)
	var said := "L" in t or "R" in t or "LR" in t or "EXTRA" in t or not by_no.is_empty()
	out["sides"] = named
	# the fire mode
	var modes: Array = []
	for p in [["BURST", "burst"], ["SEMI", "semi"], ["FOLLOW", "follow"], ["FULLAUTO", "auto"]]:
		if p[0] in t:
			modes.append(p[1])
	if modes.is_empty() and "AUTO" in t and "MODE" in t:
		modes = ["auto"]
	if modes.size() > 1:
		return {"error": "ONE FIRE MODE AT A TIME."}
	if not modes.is_empty():
		if not ("PYLON" in t or said or "AUTOFIRE" in t):
			return {"error": "WHICH GUNS? PYLON OR HANDS."}
		out["mode"] = modes[0]
	# the range
	var nums := t.filter(func(x): return x is float)
	if nums.size() > 1:
		return {"error": "ONE RANGE AT A TIME."}
	if nums.size() == 1 and float(nums[0]) in [120.0, 36.0] and not "RANGE" in t and t.any(func(x): return x is String and (x in KINDS or x == "TARGET")):
		return {"error": "%dMM, OR RANGE %d?" % [int(nums[0]), int(nums[0])]}
	if nums.size() == 1:
		out["range"] = clean_range(float(nums[0]))
		if float(nums[0]) <= 0.0:
			return {"error": "THE RANGE IS IN METRES, %d OR MORE." % RANGE_MIN}
	elif "RANGE" in t:
		if not ("FULL" in t or "OFF" in t or "RESET" in t or "ALL" in t):
			return {"error": "HOW FAR? A NUMBER IN METRES."}
		out["range"] = 0
	# the targets
	# (each class goes to the list its keyword opened: the targets, what's FIRST, the 120 mm's; one keyword alone takes them wherever they stand)
	var lists := {"TARGET": [], "FIRST": [], "BIG": []}
	var nots := {"TARGET": [], "FIRST": [], "BIG": []}
	var at := "TARGET"
	if not "TARGET" in t and ("FIRST" in t) != ("BIG" in t):
		at = "FIRST" if "FIRST" in t else "BIG"
	var bar := false
	var alls := []
	for x in t:
		if not x is String:
			continue
		if x == "NOT":
			bar = true
		elif x in ["TARGET", "FIRST", "BIG"]:
			bar = bar and x == at and (lists[at] as Array).is_empty() and (nots[at] as Array).is_empty()  # ("ignore tanks target lasers")
			at = x
		elif x in ["ALL", "OFF", "RESET", "FULL"]:
			alls.append([at, x])
		elif x in KINDS:
			((nots if bar else lists)[at] as Array).append(x)
	if not (nots["FIRST"] as Array).is_empty():
		return {"error": "PRIORITY IS AN ORDER: NAME WHAT COMES FIRST."}
	var ty: Array = lists["TARGET"]
	var tn: Array = nots["TARGET"]
	if not ty.is_empty() or not tn.is_empty():
		var left: Array = (ty if not ty.is_empty() else KINDS).filter(func(k): return not k in tn)
		if left.is_empty():
			return {"error": "THAT LEAVES NOTHING TO SHOOT."}
		out["targets"] = clean_targets(left)
	elif "TARGET" in t:
		if not ("ALL" in t or "RESET" in t):
			return {"error": "WHICH? TANKS, GRAPPLERS, DESTROYERS, LASERS, SOLDIERS, BIG BETA OR ALL."}
		out["targets"] = []
	if "FIRST" in t:
		if (lists["FIRST"] as Array).is_empty() and not (alls.any(func(a): return a[0] == "FIRST") or "RESET" in t):
			return {"error": "WHAT FIRST? LIKE PRIORITY LASERS GRAPPLERS, OR OFF."}
		out["first"] = _order(lists["FIRST"], KINDS)
	if "BIG" in t or "SMALL" in t:
		var by: Array = lists["BIG"]
		var bn: Array = nots["BIG"]
		if "SMALL" in t and "BIG" in t:
			return {"error": "36MM OR 120MM?"}
		if "BIG" in t and by.is_empty() and bn.is_empty():
			if not (alls.any(func(a): return a[0] == "BIG" and a[1] in ["OFF", "RESET"]) or "RESET" in t):
				by = KINDS  # (on)
		out["big"] = KINDS.filter(func(k): return (k in by or (by.is_empty() and not bn.is_empty())) and not k in bn)
	# autofire
	var settings := out.size() > 1
	if "AUTOFIRE" in t or ("AUTO" in t and not "MODE" in t):
		if "OFF" in t and not ("RANGE" in t or "FIRST" in t or "BIG" in t):
			out["autofire"] = "off"
		elif "ON" in t:
			out["autofire"] = "on"
		elif "AUTOFIRE" in t and not settings and not "RESET" in t:
			out["autofire"] = "flip"
		elif not settings and not "RESET" in t:
			return {"error": "PYLON FIREMODE AUTO, OR PYLON AUTO ON?"}  # ("pylon auto")
	if "RESET" in t and not settings:
		if "MODE" in t:
			out["mode"] = "auto"
		else:
			out["reset"] = true
	if out.size() == 1:
		return {"error": ("WHICH MODE? AUTO, SEMI, BURST OR FOLLOW." if "MODE" in t else "I DON'T FOLLOW.")}
	return out


## The EXAMPLES line nearest to what was typed ("" when nothing's near).
static func nearest(line: String) -> String:
	var best := 0.35
	var out := ""
	var s := " ".join(_split(line))
	for e: String in EXAMPLES:
		var k := s.similarity(e)
		if k > best:
			best = k
			out = e
	return out


# --- doing it ---

static func describe(s: Dictionary) -> String:
	var t: Array = s["targets"]
	return "%s,  %s,  %s" % [MODE_NAMES[s["mode"]], "FULL RANGE" if int(s["range"]) <= 0 else "WITHIN %d M" % int(s["range"]),
		"ALL TARGETS" if t.is_empty() else " + ".join(t.map(func(k): return KIND_NAMES[k]))]


## Pylon i as it's set, said: a line, and one more for a priority or the 120 mm's targets.
static func told(i: int) -> Array:
	var s: Dictionary = cur[i]
	var out: Array = ["%s:  %s" % [SIDES[i], describe(s)]]
	var more: Array = []
	if not (s["first"] as Array).is_empty():
		more.append("FIRST:  %s" % listed(s["first"], " > "))
	if not (s["big"] as Array).is_empty():
		more.append("120MM:  ON" if (s["big"] as Array).size() == KINDS.size() else "120MM ON:  %s" % listed(s["big"], " + "))
	if not more.is_empty():
		out.append("    " + ",  ".join(more))
	return out


static func listed(a: Array, by: String) -> String:
	return by.join(a.map(func(k): return Lang.t(SHORT[k], Lang.BETA)))


## The pylons this machine has: 0 and 1, and any extra arms (AuxPylons: a mod's machine).
static func have(w) -> Array:
	var out: Array = [0, 1]
	if w != null and w.aux != null:
		for a: Dictionary in w.aux.arms:
			if not 2 + int(a["side"]) in out:
				out.append(2 + int(a["side"]))
	out.sort()
	return out


static func status(w) -> Array:
	var out: Array = []
	for i in have(w):
		out.append_array(told(i))
	if w != null:
		out.append("AUTOFIRE:  %s" % ("ON" if w.pintle_auto else "OFF"))
		out.append("HAND GUNS:  %s,  %s" % [w.mode_text(), "120MM" if w.alt_mode else "36MM"])
	return (["THIS SYSTEM:  %s" % os_name] if os_name != "" else []) + out + _sys_told()


static func _light_told() -> String:
	return "FLASHLIGHT IN LOW LIGHT:  %s" % ("COMES ON BY ITSELF" if sys["light"] else "BY KEY ONLY")


static func _sys_told() -> Array:
	return ["ZOOM KEY:  X%d" % sys["zoom"],
		"LOW AMMO WARNING:  %s" % ("OFF" if int(sys["ammo"]) == 0 else "%d%%" % sys["ammo"]), "LOW FUEL WARNING:  %d%%" % sys["fuel"],
		"HUD BRIGHTNESS:  %d%%" % sys["hud"], "PYLONS AT THE START:  %s" % OUT_NAMES[sys["out"]], _light_told(), _turn_told()] \
		+ (["MISSILES LOCK FIRST:  %s" % listed(sys["locks"], " > ")] if not (sys["locks"] as Array).is_empty() else [])


static func _autofire(w, want: String) -> String:
	if w == null:
		return ""
	var on: bool = not w.pintle_auto if want == "flip" else want == "on"
	if on != w.pintle_auto:
		w.toggle_pintle_auto()
	if on != w.pintle_auto:
		return "AUTOFIRE NOT AVAILABLE"
	return "AUTOFIRE: %s" % ("ON" if on else "OFF")


## A line typed at the console, done. w: Weapons (null: none, tests). {"lines": what it answers, "do": "" | "clear" | "exit" | "camera" | "aim", "words"}.
static func run(line: String, w) -> Dictionary:
	var ws := _split(line)
	var out := {"lines": [], "do": "", "words": ws}
	if ws.is_empty():
		out["lines"] = help() if line.contains("?") else []
		return out
	var d := saved()
	var verb := _meaning(ws[0], VERBS) if _meaning(ws[0], WORDS) == "?" or VERBS.has(ws[0]) else "?"
	if verb == "?" and ("CAMERA" in ws or "CAM" in ws):
		verb = "CAMERA"
	elif verb == "?" and "ASSIST" in ws:
		verb = "AIM"
	var rest := " ".join(ws.slice(1))
	if (not VERBS.has(ws[0]) or verb in ["CAMERA", "AIM"]) and preset_index(d["presets"], line) < 0:
		var ms := _machine(line, w, d)
		if not ms.is_empty():
			out["lines"] = ms
			return out
	match verb:
		"HELP":
			out["lines"] = help()
			if ws.size() > 1:
				out["lines"] = help_pylon() if _meaning(ws[1], WORDS) == "PYLON" else (help_machine() if ws[1] in ["MACHINE", "TSF", "SYSTEM"] or _sys_word(ws[1]) != "?" else help())
		"CLEAR", "EXIT", "CAMERA", "AIM":
			out["do"] = verb.to_lower()
		"STATUS":
			out["lines"] = status(w)
		"NAME":  # (as typed: any letters)
			var nm := line.strip_edges().get_slice(" ", 0)
			nm = line.strip_edges().substr(nm.length()).strip_edges()
			if nm != "":
				name_it("" if nm.to_upper() in ["OFF", "NONE", "RESET", "CLEAR"] else nm)
			out["lines"] = ["THIS SYSTEM:  %s" % (os_name if os_name != "" else "NO NAME.  NAME <WHAT YOU LIKE>")]
		"PRESETS":
			out["lines"] = _list(d)
		"SAVE":
			out["lines"] = _save(d, ws, w)
		"RUN":
			out["lines"] = _list(d) if rest == "" else _run(d, rest, w)
		_:
			if preset_index(d["presets"], line) >= 0:  # (its name alone)
				out["lines"] = _run(d, line, w)
			else:
				out["lines"] = _pylon(line, w)
	return out


static func _lost(why: String, line: String) -> Array:
	var near := nearest(line)
	return [why, "DID YOU MEAN:  %s" % near if near != "" else "TYPE HELP FOR COMMANDS."]


static func _sys_word(w: String) -> String:
	if SYS_WORDS.has(w):
		return SYS_WORDS[w]
	if WORDS.has(w) or VERBS.has(w) or _meaning(w, WORDS) != "?" or _meaning(w, VERBS) != "?":
		return "?"
	return _meaning(w, SYS_WORDS)


static func _turn_told() -> String:
	return "QUICK TURN:  %s" % ("FOR AS LONG AS YOU HOLD IT" if int(sys["turn"]) == 0 else "%d DEGREES" % sys["turn"])


## A line about the quick turn ("turn 75", "quick turn held", "pivot 90 degrees"), done. []: it isn't one.
static func _quick_turn(line: String) -> Array:
	var ws := words(line)
	var nums := ws.filter(func(x): return x is float)
	var said := ws.filter(func(x): return x is String)
	var turn: bool = "TURN" in said or "TURNS" in said
	var held := said.any(func(x): return x in TURN_HELD)
	var reset := said.any(func(x): return x == "HALF" or WORDS.get(x, "") in ["RESET", "FULL", "OFF"])
	var odd := said.filter(func(x): return not (x in TURN_NAMES or x in TURN_HELD or x in TURN_WORDS or WORDS.get(x, "?") in ["", "RESET", "FULL", "OFF"]))
	if not said.any(func(x): return x in TURN_NAMES) and not (turn and odd.is_empty() and (held or "QUICK" in said or reset or not nums.is_empty() or said.size() == 1)):
		return []
	if not odd.is_empty():
		return _lost("I DON'T KNOW \"%s\"." % String(odd[0]).left(24), line)
	if nums.size() > 1 or (held and not nums.is_empty()) or (nums.is_empty() and not held and not reset) or (nums.size() == 1 and float(nums[0]) <= 0.0):
		return ["HOW FAR? TURN %d TO 180, OR TURN HELD." % TURN_MIN]
	var s := sys.duplicate(true)
	s["turn"] = 0 if held else (180 if nums.is_empty() else clean_turn(float(nums[0])))
	apply_sys(s)
	return [_turn_told()]


## A line about the machine's own settings, done: what it answers. []: it isn't one (the pylons', then).
static func _machine(line: String, w, d: Dictionary) -> Array:
	var qt := _quick_turn(line)
	if not qt.is_empty():
		return qt
	var t: Array = []
	var raw: Array = []
	var nums: Array = []
	var odd := ""
	for x in words(line):
		if x is float:
			nums.append(x)
			continue
		raw.append(x)
		var m := _sys_word(x)
		if m == "?":
			m = _meaning(x, WORDS)
			if m == "?" and not x in ["STOWED", "AWAY", "DEPLOYED", "KEY", "LEVEL", "DIM", "LOW", "LOCK", "LOCKS", "TSF", "TSFS", "RIVAL", "RIVALS", "SORTIE", "WHEN", "DARK", "MANUAL"] and odd == "":
				odd = x
		if m != "" and m != "?":
			t.append(m)
	var pyl := "PYLON" in t or "AUTOFIRE" in t
	var about := ""
	for k in ["MISSILE", "START", "WARN", "AMMO", "FUEL", "ZOOM", "LAMPS", "HUD"]:
		if k in t:
			about = k
			break
	if "CAMERA" in t:
		if not pyl or "EXT" in raw:
			return []
		about = "CAMERA"
	elif about == "":
		if not "HANDS" in t or pyl or "FOLLOW" in t:
			return []
		about = "HANDS"
	if odd != "":
		return _lost("I DON'T KNOW \"%s\"." % odd.left(24), line)
	var s := sys.duplicate(true)
	var on: bool = "ON" in t
	var off: bool = "OFF" in t or "NOT" in t
	var reset: bool = "RESET" in t
	var n := float(nums[0]) if nums.size() == 1 else -1.0
	match about:
		"CAMERA":
			s["cam"] = on or (not off and not sys["cam"])
			apply_sys(s)
			return ["PYLON CAMERA:  %s" % ("ON" if sys["cam"] else "OFF")]
		"ZOOM":
			if n <= 0.0 and not reset:
				return _lost("WHAT ZOOM? %d TO %d." % [ZOOMS[0], ZOOMS[-1]], line)
			s["zoom"] = 5 if n <= 0.0 else clean_zoom(n)
			apply_sys(s)
			return ["ZOOM KEY:  X%d" % sys["zoom"]]
		"LAMPS":
			if "AUTO" in t or "DARK" in raw or "MANUAL" in raw:
				s["light"] = not off and not "MANUAL" in raw
				apply_sys(s)
				return [_light_told()]
			lamps = on or (not off and not lamps)
			return ["FLASHLIGHT:  %s" % ("ON" if lamps else "OFF")]
		"HUD":
			if n < 0.0 and not (reset or "FULL" in t):
				return _lost("HOW BRIGHT? 40 TO 100.", line)
			s["hud"] = 100 if n < 0.0 else roundi(n)
			apply_sys(s)
			return ["HUD BRIGHTNESS:  %d%%" % sys["hud"]]
		"WARN", "AMMO", "FUEL":
			if ("AMMO" in t) == ("FUEL" in t):
				return _lost("WARN OF WHAT? AMMO OR FUEL.", line)
			var k := "ammo" if "AMMO" in t else "fuel"
			if n < 0.0 and not (reset or off):
				return _lost("AT WHAT PERCENT LEFT?", line)
			if k == "fuel" and (off or (n >= 0.0 and n < 20.0)):
				return ["THE FUEL WARNING CAN'T GO BELOW 20%."]
			s[k] = 20 if reset else (0 if off else (clean_ammo(n) if k == "ammo" else roundi(n)))
			apply_sys(s)
			if k == "ammo" and w != null:
				w._low_warned = false
			return _sys_told().slice(1, 2) if k == "ammo" else _sys_told().slice(2, 3)
		"START":
			var o := ""
			if "AUTO" in t or "AUTOFIRE" in t:
				o = "auto" if not off else "out"
			elif off or reset or "STOWED" in raw or "AWAY" in raw:
				o = ""
			elif on or "OUT" in raw or "DEPLOYED" in raw:
				o = "out"
			else:
				return _lost("START WITH THE PYLONS OUT, STOWED OR AUTO?", line)
			if not pyl:
				return _lost("START WITH WHAT? PYLONS OUT, STOWED OR AUTO.", line)
			s["out"] = o
			apply_sys(s)
			d["sys"]["out"] = o  # (it's only about the next one: saved now)
			store(d)
			return ["PYLONS AT THE START:  %s" % OUT_NAMES[o], "SAVED FOR EVERY SORTIE."]
		"MISSILE":
			var l: Array = []
			for x: String in raw:
				var m := _meaning(x, WORDS)
				var k := "tsf" if x in ["TSF", "TSFS", "RIVAL", "RIVALS"] else ("warrior" if m == "never" and not x.begins_with("FORT") else m)
				if k in LOCK_KINDS and not k in l:
					l.append(k)
			if "NOT" in t:
				return _lost("PRIORITY IS AN ORDER: NAME WHAT COMES FIRST.", line)
			if l.is_empty() and not (off or reset):
				return _lost("LOCK WHAT FIRST? LIKE MISSILES PRIORITY LASERS.", line)
			s["locks"] = l
			apply_sys(s)
			return ["MISSILES LOCK FIRST:  %s" % (listed(l, " > ") if not l.is_empty() else "THE LAUNCHER'S OWN ORDER")]
		"HANDS":
			if ("L" in t) != ("R" in t):
				return ["BOTH HAND GUNS SHARE ONE SELECTOR.  HANDS FIREMODE BURST."]
			var out: Array = []
			if ("BIG" in t) != ("SMALL" in t):
				if w == null or (w.alt_mode != ("BIG" in t) and String(w.toggle_alt()) == ""):
					return ["NO 120MM IN HAND."]
				out.append("HAND GUNS:  %s" % ("120MM" if w.alt_mode else "36MM"))
			var want := ""
			for k in ["BURST", "SEMI", "FULLAUTO", "AUTO"]:
				if k in t and want == "":
					want = "SEMI" if k == "AUTO" and "SEMI" in t else k.trim_prefix("FULL")
			if want != "":
				if w != null and not want in w.gun_modes():
					return out + ["NO %s ON THIS GUN." % want]
				Weapons.fire_mode = want
				s["hands"] = want.to_lower()
				apply_sys(s)
				out.append("HAND GUNS:  %s" % (w.mode_text() if w != null else want))
			return out if not out.is_empty() else _lost("WHICH MODE? AUTO, SEMI OR BURST.", line)
	return []


static func _pylon(line: String, w) -> Array:
	var own := have(w)
	var c := parse_pylon(line, own)
	if c.has("error"):
		return _lost(String(c["error"]), line)
	var to: Array = (c["sides"] as Array).filter(func(i): return i in own)
	if to.is_empty():
		return ["NO PYLON %d ON THIS MACHINE." % (int(c["sides"][0]) + 1)]
	var out: Array = []
	var sides := cur.duplicate(true)
	if c.size() > (2 if c.has("autofire") else 1):
		for i: int in c["sides"]:
			if c.has("reset"):
				sides[i] = side_default()
			for k in ["mode", "range", "targets", "first", "big"]:
				if c.has(k):
					sides[i][k] = c[k]
		apply(sides)
		for i: int in to:
			out.append_array(told(i))
		if not (c.get("big", []) as Array).is_empty() and w != null and not to.any(func(i): return w.pylon_has_120(i)):
			out.append("NO 120MM ON THESE PYLONS.")
		if c.has("mode") and w != null and w.a10 != null:
			out.append("ROTARY CANNON:  NO FIRE MODE, ALWAYS FULL AUTO.")
	if c.has("autofire") and to.all(func(i): return i >= 2) and w != null:  # (the extra arms' own: AUTO, or forward with the triggers)
		var on: bool = w.aux_mode != "auto" if c["autofire"] == "flip" else c["autofire"] == "on"
		if on != (w.aux_mode == "auto"):
			w.toggle_aux_mode()
		out.append("EXTRA PYLONS:  %s" % ("AUTOFIRE" if w.aux_mode == "auto" else "FORWARD, ON THE TRIGGERS"))
	elif c.has("autofire"):
		out.append(_autofire(w, String(c["autofire"])))
	return out.filter(func(l): return l != "")


static func _list(d: Dictionary) -> Array:
	if (d["presets"] as Array).is_empty():
		return ["NO PRESETS. MAKE THEM IN THE HANGAR'S OS TAB, OR SAVE AS <NAME>."]
	return (d["presets"] as Array).map(func(p): return "RUN %s" % p["name"])


static func _run(d: Dictionary, nm: String, w) -> Array:
	var ps: Array = d["presets"]
	var i := preset_index(ps, nm)
	if i < 0:  # (the start of one's name, or a slip of the keys, when only one fits)
		var n := clean_name(nm)
		var near: Array = range(ps.size()).filter(func(k): return String(ps[k]["name"]).begins_with(n) or (n.length() >= 4 and _slips(n, String(ps[k]["name"])) <= 1))
		if n == "" or near.size() != 1:
			return ["NO PRESET \"%s\"." % n] + _list(d)
		i = near[0]
	var p: Dictionary = ps[i]
	apply(p["sides"])
	var out: Array = ["%s RUNNING" % p["name"]]
	for k in have(w):
		out.append_array(told(k))
	if p["autofire"] != "":
		out.append(_autofire(w, String(p["autofire"])))
	return out


static func _save(d: Dictionary, ws: Array, w) -> Array:
	var nm := clean_name(" ".join(ws.slice(2 if ws.size() > 1 and ws[1] == "AS" else 1)))
	if ws.size() == 1:
		d["start"] = cur.duplicate(true)
		d["sys"] = sys.duplicate(true)
		store(d)
		return ["SAVED: EVERY SORTIE STARTS WITH THESE SETTINGS."]
	if nm == "":
		return ["SAVE AS WHAT?"]
	var p := {"name": nm, "sides": cur.duplicate(true), "autofire": "on" if w != null and w.pintle_auto else ""}
	var i := preset_index(d["presets"], nm)
	if i >= 0:
		d["presets"][i] = p
	elif (d["presets"] as Array).size() >= PRESETS_MAX:
		return ["%d PRESETS AT MOST: DELETE ONE IN THE HANGAR FIRST." % PRESETS_MAX]
	else:
		d["presets"].append(p)
	store(d)
	return ["SAVED.  RUN %s" % nm]


static func help() -> Array:
	return ["HELP PYLON:  THE PYLON GUNS AND AUTOFIRE",
		"HELP MACHINE:  ITS NAME, ZOOM, HAND GUNS, WARNINGS, LIGHTS, HUD",
		"STATUS:  WHAT EVERYTHING IS SET TO",
		"RUN <NAME>:  A PRESET.  PRESETS LISTS THEM",
		"SAVE:  START EVERY SORTIE WITH THESE SETTINGS",
		"SAVE AS <NAME>:  KEEP THE PYLONS' AS A PRESET",
		"EXT CAMERA ON / OFF:  THE OUTSIDE VIEW WHILE A SWORD IS OUT",
		"AIM ASSIST ON / OFF:  THE GUNS CONVERGE ON A BETA BESIDE THE RETICLE",
		"AIM ASSIST SLIGHT / MODERATE / GENEROUS:  HOW WIDE",
		"CLEAR:  CLEAR THE SCREEN",
		"EXIT:  CLOSE THE INTERFACE"]


static func help_machine() -> Array:
	return ["NAME RAIJIN:  WHAT YOU CALL THIS SYSTEM.  NAME OFF: NOTHING",
		"ZOOM 10:  WHAT THE ZOOM KEY OPENS AT",
		"HANDS FIREMODE BURST:  OR AUTO, SEMI",
		"HANDS 120MM / 36MM:  THE HAND GUNS' BARREL",
		"WARN AMMO 30:  WARNED AT 30% LEFT, OR OFF",
		"WARN FUEL 40:  THE SAME FOR PROPELLANT",
		"START PYLONS OUT / STOWED / AUTO:  AS A SORTIE STARTS",
		"HUD BRIGHTNESS 80",
		"TURN 75:  HOW FAR THE QUICK TURN GOES.  TURN HELD: WHILE YOU HOLD IT",
		"LIGHTS ON / OFF:  THE FLASHLIGHT",
		"LIGHTS AUTO ON / OFF:  ON BY ITSELF IN LOW LIGHT",
		"MISSILES PRIORITY LASERS TANKS:  WHAT THEY LOCK FIRST"]


static func help_pylon() -> Array:
	return ["PYLON L / R / LR, OR PYLON 1 TO 4, THEN ANY OF:",
		"  FIREMODE AUTO / SEMI / BURST",
		"  FIREMODE FOLLOW:  AS THE HAND GUNS' SELECTOR",
		"  RANGE 300:  AUTOFIRE HOLDS PAST 300 M.  RANGE FULL: NO LIMIT",
		"  TARGET TANKS:  OR GRAPPLERS, DESTROYERS, LASERS, SOLDIERS, BIG, ALL",
		"  IGNORE DESTROYERS:  ALL BUT THOSE",
		"  PRIORITY LASERS GRAPPLERS:  AUTOFIRE TAKES THOSE FIRST",
		"  120MM ON / OFF:  AUTOFIRE FIRES THE 120MM WHILE IT LASTS",
		"  RESET:  BACK TO STANDARD",
		"PYLON AUTO ON / OFF:  AUTOFIRE",
		"PYLON CAMERA ON / OFF:  AUTOFIRE'S CAMERA",
		"EXAMPLE:  PYLON LR BURST RANGE 300 TARGET TANKS"]
