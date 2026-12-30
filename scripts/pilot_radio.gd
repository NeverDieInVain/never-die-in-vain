class_name PilotRadio
extends Node
## What the generated pilots say on the radio (docs/pilot_gen.md).
##
## 1. The game's own lines for a wing slot ("hit_02", "react_sd_01", "a3"...) become the generated
##    pilot's: data/pilot_pool.json "map" turns the id into a bark category (+ who it's aimed at), a
##    variant is picked for the pilot's personality and assembled in the pilot's voice:
##      free-form                  [bark]
##      to a mate by name          [mate's NAME, in my voice][body]           "Pepe, drinks are on you!"
##      to a slot (procedure)      [slot][this is <my slot>][body]            "Taka-1, this is Taka-2. I'm hit!"
##    A mate with no name clip (a human pilot, a voice without names yet) is called by their slot.
## 2. This node (one per sortie, PilotGen.begin_sortie) adds their own chatter: banter by name in the
##    lulls, a kill call now and then, "watch your fire" when you aim through them, and a mate's name
##    screamed when one of them dies.
## Radio.say(id, speaker, text, urgent, story, stream) puts the assembled stream on the air.

const XFADE := 0.012
const TIGHT := {"calm": 0.012, "urgent": 0.04, "scream": 0.075}
# (2026-10-19, the Developer: "not enough idle banter between my current teammates": 55-110 s apart and
# 25-45 s before the first gave one exchange per transit stretch at best, the story's own calls taking
# the rest; now about twice as often, the quiet checks below unchanged: never in a fight)
const BANTER_GAP := Vector2(30.0, 60.0)  # seconds between lull exchanges (occasional, not constant)
const BANTER_FIRST := Vector2(15.0, 30.0)  # the first one, after launch
const QUIET_AIR := 5.0  # the radio has been silent this long
# The player's own pilot answers (the Developer 2026-10-19: "does the player ever get banter barks?").
# A generated pilot's lull line to the player by name gets the player's reply in their own voice (me_bt_*:
# every player voice, data/radio_lines.json, tools/voice/lines.mjs); after two mates' exchange the
# player now and then has the last word. Each said at most once a sortie (Radio.event).
const ME_REPLY := {"n_drinks": ["me_bt_on"], "n_food": ["me_bt_on"], "n_alive": ["me_bt_alive"], "n_locker": ["me_bt_jinx"],
	"n_promise": ["me_bt_promise"], "n_scared": ["me_bt_scared", "me_bt_promise"], "n_fuel": ["me_bt_fuel"], "humour": ["me_bt_laugh"],
	"quiet": ["me_bt_quiet"]}
const PLAYER_REPLY_ONLY := ["n_quiet"]  # lull categories that answer the player's chatter: never an opener to a silent player
const ME_TO_PLAYER := 0.4  # with two or more generated pilots, the share of lulls one of them spends on the player
const ME_LAST_WORD := 0.3  # the share of two mates' exchanges the player closes (me_bt_cut / me_bt_agree)
const QUIET_BETA := 1500.0  # no awake formation's edge within this of the player...
const QUIET_NEAR := 1200.0  # ...and no living BETA within this
const QUIET_KILL := 20.0  # nor a kill in the flight within this many seconds
const REPLY_WAIT := 6.0  # a reply waits this long at most for the air to clear, then is dropped
const KILL_CHANCE := 0.3
const HIT_REACT_CHANCE := 0.5
# No repeats (the Developer, 2026-10-11: "people repeat the same chatter barks: 'when we're back let's
# get something to eat', someone else says the exact same thing next bark"). Every pilot picks from the
# same pool, and many of the game's ids map onto one category (the wind-down's st_sj_wd_0N_clean is
# wd_clean for every slot; Kurenai's ammo check is "ammo" for each one who answers it), so the same
# text came out of two or three cockpits in a row. Now a line's TEXT (its body, whoever says it, to
# whomever) is tracked for the sortie (_said: reset at every sortie's start) and pick() takes one not
# said yet:
#   ONCE  the chatter (banter, humour, the way home, the moods): each text at most once per sortie;
#         all said: nothing (the line's "alt" category, else silence; never a repeat)
#   GAP   the routine calls (a kill, contact, a copy): never the same text within REPEAT_GAP s;
#         nothing fresh: silence
#   (the rest: procedure, warnings, a pilot's own distress: always said, the least recently said
#   text first, so never back to back while there's another)
const REPEAT_GAP := 120.0
const ONCE := ["humour", "humour_reply", "quiet", "lull", "gripe", "tired", "home", "loss", "relief", "wake",
	"plateau", "wrecks", "shock", "protest", "more", "bombers", "thanks", "grief", "wingdown", "n_drinks",
	"n_food", "n_locker", "n_promise", "n_scared", "n_wing", "n_quiet", "n_stop", "n_fuel", "n_alive",
	"intro_nerves", "intro_sky", "intro_dirt", "escort", "escort_kids", "scare"]
const ONCE_PREFIX := ["bt_", "wd_", "reply_"]
const GAP := ["kill", "contact", "ack", "ack_free", "ack_hold", "chaff_ack", "n_nice", "bump", "n_slow",
	"n_react_hit", "ammo", "fuel", "c_short", "c_fuel", "c_pammo", "c_scrape", "proceed", "in_sight"]

# Cross-sortie memory (the Developer 2026-10-20: "I'm getting a lot of repeats about sleeping for a week").
# _said forgets everything at each sortie's start, and "humour" had three takes, every voice the same three,
# so "When we get back, I'm sleeping for a week" came back nearly every sortie (op_humour_03, st_sj_03_short,
# st_cw_02_tease, st_cw_amb_03_bigger and the lull pair humour -> humour_reply all ask for "humour"). Now:
#   - every pool text heard (whoever said it: a generated pilot, Hayabusa's own take of it) is remembered
#     by the sortie it was last heard in (user://bark_memory.json; tests: the test folder). This machine's
#     listener is who hears repeats, so the memory is the listener's, across every pilot (a superset of a
#     per-pilot memory: one pilot can't repeat a line another just used either).
#   - pick() prefers a take not heard for LINE_COOL sorties, then the one heard longest ago;
#   - lines carry a "theme" (sleep, food, home, luck...): a theme said this sortie is passed over while
#     another fits, and one said within THEME_COOL sorties ranks below a fresh one, so the sleep lines
#     (humour.a, bt_awake, bt_sleep, bt_m_rtb) never cluster;
#   - banter exchanges (bt_*) used within BT_COOL sorties are skipped while others fit.
const MEM_FILE := "user://bark_memory.json"
const MEM_KEEP := 60  # sorties a heard line / theme / exchange is remembered (older: pruned)
const LINE_COOL := 8  # sorties before a heard line counts as fresh again
const THEME_COOL := 2  # sorties before a theme counts as fresh again
const BT_COOL := 4  # sorties before a banter exchange may come back while others fit
const ONCE_MIN_GAP := 4  # chatter (ONCE): a take heard within this many sorties is never said (silence instead); a line's own "min_gap" overrides it (the sleep-for-a-week line: 8)
static var _mem := {}  # {"n": sorties begun, "l": {text key: n}, "th": {theme: n}, "bt": {exchange id: n}}
static var _mem_dirty := false
static var _mem_on := false  # (loaded and counted for this sortie)
static var _theme_now := {}  # theme -> the sortie clock it was last said (this sortie)
static var _pool_keys := {}  # a pool line's text key -> its theme ("" none): heard() remembers pool texts only
static var mem_off := false  # tests (--bark-repeat-test=old): the old picking, no memory and no themes (the "before")

static var _map := {}  # game radio id -> {"cat", "target"}
static var _rng := RandomNumberGenerator.new()
static var _self: PilotRadio
static var _cs := {}  # radio_lines.json callsigns (intensity tags)
static var _said := {}  # a pool line's text (its en body) -> the sortie clock when it was last picked (every pilot)
static var _stand_in := false  # line_for: a story line's stand-in (the rest: GAP's rule, never a repeat)
static var _repeat := false  # the last pick() fell back to a text said within REPEAT_GAP s
static var _skips := {}  # category -> times it had nothing fresh (the log)
static var _need_slot := -1  # the slot pick() is choosing for (need "hurt" reads that machine; -1: unknown)

var _t := 0.0
var _banter_at := 0.0
var _kills := {}  # slot -> kills seen
var _kill_t := -100.0
var _fire_t := -100.0
var _cling_t := {}  # slot -> _t a clinger was last on that mate (no "watch your fire" for CLING_GRACE s)
const CLING_GRACE := 15.0
var _reply: Array = []  # {t: due, slot, cat, target, id (radio id override), clear (wait for a quiet air), banter}
var _used := {}  # banter exchange ids said this sortie (no repeats)
var _air_t := 0.0  # the last time anything was on the radio
var _kill_sum := 0
var _kill_seen_t := -100.0
var _seen_id := ""  # the radio line on the air last frame (the reactions watch it)
var _react_t := {}  # reaction kind -> last time
var _gap := BANTER_GAP
var _last_len := 0.0  # the length of the last line _say put out (a reply waits for it)
var _log := OS.get_cmdline_user_args().has("--radiolog")
var _wd_now := false  # the wind-down has begun (StorySortie asked for its banter): the job's over


static func reset() -> void:
	_self = null
	_lasers_seen = false
	_said.clear()
	_skips.clear()
	_theme_now.clear()
	mem_save()
	_mem_on = false  # (the next sortie's first line counts it)


# --- the cross-sortie memory (see MEM_FILE) ---

static func _mem_path() -> String:
	return Crash.test_path("test_bark_memory.json") if Pilots.SERVER_FILE.contains("test_") else MEM_FILE


## The memory, loaded (once), counted for this sortie (the first time it's asked in a sortie).
static func mem() -> Dictionary:
	if _mem.is_empty():
		_mem = {"n": 0, "l": {}, "th": {}, "bt": {}}
		var f := _mem_path()
		if FileAccess.file_exists(f):
			var d = JSON.parse_string(FileAccess.get_file_as_string(f))
			if d is Dictionary:
				for k in ["l", "th", "bt"]:
					if d.get(k) is Dictionary:
						_mem[k] = d[k]
				_mem["n"] = int(d.get("n", 0))
	if not _mem_on:
		_mem_on = true
		_mem["n"] = int(_mem["n"]) + 1
		_mem_dirty = true
	return _mem


static func mem_save() -> void:
	if not _mem_dirty or _mem.is_empty():
		return
	_mem_dirty = false
	var n := int(_mem["n"])
	for k in ["l", "th", "bt"]:  # (prune: forget what's older than MEM_KEEP sorties)
		var d: Dictionary = _mem[k]
		for key in d.keys():
			if n - int(d[key]) > MEM_KEEP:
				d.erase(key)
	var f := FileAccess.open(_mem_path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_mem))


## Sorties since `key` (a text key, a theme, an exchange id) was last heard in table `t` ("l", "th", "bt"):
## 0 = this sortie, 999 = never (or forgotten).
static func mem_age(t: String, key: String) -> int:
	var m := mem()
	var d: Dictionary = m[t]
	return int(m["n"]) - int(d[key]) if d.has(key) else 999


static func _mem_mark(t: String, key: String) -> void:
	if key == "":
		return
	var m := mem()
	(m[t] as Dictionary)[key] = int(m["n"])
	_mem_dirty = true


static func _theme_of(l: Dictionary) -> String:
	return String(l.get("theme", ""))


## Zero wing's takes of one line (Radio._variant): the index of the one to say, by text ("ja\nen"): one not
## said this sortie, then the one heard longest ago across sorties (ties: random). Marked heard.
static func pick_variant(texts: Array) -> int:
	var best := -1
	var out := []
	for i in texts.size():
		var en := String(texts[i]).get_slice("\n", 1) if String(texts[i]).contains("\n") else String(texts[i])
		var k := _key(en)
		var score := (0 if _said.has(k) else 1000) + mini(mem_age("l", k), 999)
		if mem_off:
			score = 0
		if score > best:
			best = score
			out = [i]
		elif score == best:
			out.append(i)
	var pick: int = out[_rng.randi() % out.size()]
	var pk := String(texts[pick])
	_mem_mark("l", _key(pk.get_slice("\n", 1) if pk.contains("\n") else pk))
	return pick


## Tests: forget the memory (in memory only; the test folder's file is the test's own).
static func mem_clear() -> void:
	_mem = {"n": 0, "l": {}, "th": {}, "bt": {}}
	_mem_on = false
	_theme_now.clear()


## A line's words as the repeat check sees them ("Thanks... I owe you one!" = "thanks... i owe you one").
static func _key(en: String) -> String:
	return en.strip_edges().to_lower().rstrip(".!?…— ")


## The pool texts' keys (heard()'s look-up), built once: at the sortie's start (PilotGen.begin_sortie), not on
## the first line on the air (~7 ms, the first wingmate swamped mid-fight: the clinger-latch spike, 2026-11-05).
static func warm() -> void:
	cat_lines("")
	if _pool_keys.is_empty() and PilotGen.pool().has("lines"):
		var lines: Dictionary = PilotGen.pool()["lines"]
		for lid in lines:
			_pool_keys[_key(String(lines[lid]["en"]))] = _theme_of(lines[lid])


## Anything said on the radio by anyone ("ja\n en" or one language): a generated pilot won't say the same
## words for the repeat window (a pool body said by the player or a Zero wing pilot counts too).
static func heard(text: String) -> void:
	var en := text.get_slice("\n", 1) if text.contains("\n") else text
	var k := _key(en)
	if k != "":
		_said[k] = _now()
		# (a pool text heard, whoever said it: remembered across sorties, and its theme for this one)
		warm()
		if _pool_keys.has(k):
			_mem_mark("l", k)
			var th := String(_pool_keys[k])
			if th != "":
				_theme_now[th] = _now()
				_mem_mark("th", th)


## The sortie clock (the repeats' window): the radio node's own, or the engine's outside one.
static func _now() -> float:
	if _self != null and is_instance_valid(_self):
		return _self._t
	return Time.get_ticks_msec() / 1000.0


## A pool line's "need" (data/pilot_pool.json lines[].need), read against the sortie as it stands
## (the Developer 2026-10-19, reports #6 / #15 / #16: a line that wasn't true when it was said):
##   lost      someone in the flight died this sortie ("...We're taking them home with us.")
##   clean     nobody in the flight died this sortie ("Everybody's still here.")
##   not_done  the job isn't over ("...Wait, there's MORE?!" never on the way home)
##   lasers    there are (or were, this sortie) Laser-class ("we wiped out the Laser-class")
##   laserjagd a LASERJAGD sortie (mission_data "sortie" laserjagd*): "Charge a Laser-class wave?" only where the
##             job is charging the Laser-class (the Developer 2026-11-28 #5, THE SEAWALL: "we arent charging laser class,
##             so gate this line to laserjagd missions only")
##   lasers_up there are Laser-class alive now ("Get back in formation! The Laser-class come first!" not on the fall-back
##             after the kill: the Developer 2026-10-30, "police up any incorrect radio barks")
##   fought    the flight has been in a fight in the last FOUGHT_S s ("you still alive?!" not at launch)
##   hurt      the speaker's own machine is really damaged (the Developer 2026-10-20, report #3: "Shot my
##             machine full of holes again" in the transit, nothing touched yet): HURT_FRAC
##   danger    a grim one ("if I don't make it back... see to my locker"): the job not done AND real
##             danger now (Laser-class still up, a fight in the last DANGER_S s, or someone already lost);
##             never once the Laser-class are down / the wind-down's begun (the Developer 2026-10-20,
##             report #5: "line about not sure I'm coming home but we've basically won the mission")
## "a,b": all of them. "" = always.
static func need_ok(need: String) -> bool:
	if need == "":
		return true
	for n in need.split(","):
		match n.strip_edges():
			"lost":
				if not flight_lost():
					return false
			"clean":
				if flight_lost():
					return false
			"not_done":
				if job_done():
					return false
			"lasers":
				if not lasers_seen():
					return false
			"lasers_up":
				if not lasers_up():
					return false
			"laserjagd":
				if not in_laserjagd():
					return false
			"hurt":
				if not slot_hurt(_need_slot):
					return false
			"fought":
				if _self == null or not is_instance_valid(_self) or _self._kill_sum <= 0 or _self._t - _self._kill_seen_t > FOUGHT_S:
					return false
			"danger":
				if not in_danger():
					return false
	return true


const FOUGHT_S := 240.0
const HURT_FRAC := 0.85  # (need "hurt": a part at or below this share of its max, or the machine's average)


## Slot `slot`'s machine really damaged right now (a wingman's parts; the player's too). -1 / not found: no.
static func slot_hurt(slot: int) -> bool:
	if slot < 0:
		return false
	var who = null
	for w in Game.wing:
		if is_instance_valid(w) and int(w.slot) == slot:
			who = w
			break
	if who == null and Game.player != null and is_instance_valid(Game.player) and "slot" in Game.player and int(Game.player.slot) == slot:
		who = Game.player
	if who == null or not ("parts" in who):
		return false
	var parts: Dictionary = who.parts
	var tot := 0.0
	var n := 0
	for pn in parts:
		var mx := float((who.part_hp if who is PilotMech else PilotMech.PART_MAX).get(pn, 100.0))  # (yours: your machine's own armour, TSF STATS)
		if mx <= 0.0:
			continue
		var f := float(parts[pn]) / mx
		if f <= HURT_FRAC - 0.15:
			return true  # (one part badly hit)
		tot += f
		n += 1
	return n > 0 and tot / n <= HURT_FRAC


const DANGER_S := 90.0


## The flight's in real danger and the job isn't done (need "danger": the grim lines).
static func in_danger() -> bool:
	if job_done():
		return false
	if Game.lasers != null and bool(Game.lasers.ops_on):
		return true  # (Laser-class still up: the ceiling over everyone)
	if flight_lost():
		return true
	return _self != null and is_instance_valid(_self) and _self._kill_sum > 0 and _self._t - _self._kill_seen_t <= DANGER_S


static var _lasers_seen := false  # (this sortie: any Laser-class alive in it at some point; reset())


## Laser-class in this sortie (alive now, or seen alive earlier: a LASERJAGD after the nest's down).
static func lasers_seen() -> bool:
	if Game.lasers != null and bool(Game.lasers.ops_on):
		_lasers_seen = true
	return _lasers_seen


## This sortie is a LASERJAGD (any "laserjagd*" mission_data sortie).
static func in_laserjagd() -> bool:
	if _self == null or not is_instance_valid(_self):
		return false
	var main := _self.get_parent()
	if not is_instance_valid(main) or not ("mission_data" in main):
		return false
	return String((main.mission_data as Dictionary).get("sortie", "")).begins_with("laserjagd")


## Laser-class alive now (the swarm's count; no swarm: the Laser-class ops still on).
static func lasers_up() -> bool:
	if Game.swarm != null and is_instance_valid(Game.swarm) and Game.swarm.has_method("lasers_alive"):
		return int(Game.swarm.lasers_alive()) > 0
	return Game.lasers != null and bool(Game.lasers.ops_on)


## Anyone in this sortie's flight (the player too) dead.
static func flight_lost() -> bool:
	for w in Game.wing:
		if is_instance_valid(w) and not bool(w.alive) and not OtherWing.owns(w.slot) and not TsfFight.is_hostile(w):
			return true
	return Game.player != null and is_instance_valid(Game.player) and not bool(Game.player.alive)


## The sortie's job over (the hunt done, the wind-down begun).
static func job_done() -> bool:
	if _self == null or not is_instance_valid(_self):
		return false
	if _self._wd_now:
		return true
	var main := _self.get_parent()
	if is_instance_valid(main) and "story" in main and main.story != null and "ss" in main.story and main.story.ss != null:
		return bool(main.story.ss.hunt_done) or bool(main.story.ss.winding_down())
	return false


static func once(cat: String) -> bool:
	if cat in ONCE:
		return true
	for p in ONCE_PREFIX:
		if cat.begins_with(p):
			return true
	return false


## Something fresh for slot `slot` in category `cat` right now (nothing recorded: the check only)?
static func can_cat(slot: int, cat: String) -> bool:
	var m := PilotGen.member_for_slot(slot)
	_need_slot = slot
	return not m.is_empty() and pick(m, cat, false) != ""


## line_for, the check only: would generated speaker `speaker` say something for `id` right now?
static func can_line(id: String, speaker: String) -> bool:
	var g = line_for(id, speaker, false)
	return g == null or (g is Array and not g.is_empty())


func _exit_tree() -> void:
	mem_save()


func _ready() -> void:
	_self = self
	_rng.randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--banter-gap="):  # tests: a,b seconds between exchanges (the first after a)
			var v := a.substr(13).split(",")
			_gap = Vector2(float(v[0]), float(v[1] if v.size() > 1 else v[0]))
	_banter_at = _rng.randf_range(BANTER_FIRST.x, BANTER_FIRST.y) if _gap == BANTER_GAP else _gap.x


# --- mapping the game's ids ---

static func _lookup(id: String) -> Dictionary:
	if _map.is_empty():
		var m: Dictionary = PilotGen.pool().get("map", {})
		for pat in m:
			var e: Dictionary = m[pat]
			if String(pat).contains("{n}"):
				for n in range(1, 8):
					var t := String(e.get("target", "")).replace("{n}", str(n))
					_map[String(pat).replace("{n}", str(n))] = {"cat": e["cat"], "target": t, "alt": String(e.get("alt", ""))}
			else:
				_map[pat] = {"cat": e["cat"], "target": String(e.get("target", "")), "alt": String(e.get("alt", ""))}
	return _map.get(id, {})


## Radio.say's hook for a line a generated pilot speaks: [stream, "ja\nen"] to play, [] to stay
## silent (no stand-in for it), or null if the speaker isn't a generated pilot.
static func line_for(id: String, speaker: String, record := true):
	if not PilotGen.covers(speaker):
		return null
	var e := _lookup(id)
	if e.is_empty():
		return []
	var slot := int(speaker)
	var target := -1
	var tg := String(e.get("target", ""))
	if tg.begins_with("slot:"):
		target = int(tg.substr(5))
	elif tg == "player":
		target = Game.radio._my_slot() if Game.radio else Net.my_slot
	var cat := String(e["cat"])
	var alt := String(e.get("alt", ""))
	if (cat == "onme" or alt == "onme") and not clung(slot):
		# "They're on me! Somebody shoot them off!" is the latched cry, only ever with a clinger on that
		# machine (the Developer 2026-10-19, report #2: it came out as SEARCH AND DESTROY's launch call, at
		# the pad, nothing within 6 km: the map had the SL's "all units, on me!" orders as "onme")
		if cat == "onme":
			if alt == "" or alt == "onme":
				return []
			cat = alt
		alt = ""
		e = {"cat": cat, "target": e.get("target", ""), "alt": ""}
	var m := PilotGen.member_for_slot(slot)
	_need_slot = slot
	if alt != "" and not m.is_empty():
		# (a must-say line whose every take was said just now, "I'm down... I can't move!" from two
		# cockpits: the stand-in's words, if they're fresh)
		pick(m, cat, false)
		if _repeat and pick(m, alt, false) != "" and not _repeat:
			cat = alt
	# (a story line's stand-in, "They're on me!" for the SL's "the town's breaking", is no pilot's own
	# distress: said fresh or not at all, never the same words again within REPEAT_GAP; the SL's own
	# sl_* calls keep their must-say)
	_stand_in = id.begins_with("st_") and not cat.begins_with("sl_")
	var b := build(slot, cat, target, record)
	if b.is_empty() and String(e.get("alt", "")) != "":
		b = build(slot, String(e["alt"]), target, record)  # (a voice without the category yet, or all of it said: the older stand-in)
	_stand_in = false
	return b


## A clinger (latched BETA) on slot n's machine now, or just come off (CLING_GRACE s).
static func clung(slot: int) -> bool:
	for w in Game.wing:
		if is_instance_valid(w) and int(w.slot) == slot and int(w.get("latched")) > 0:
			return true
	if _self != null and is_instance_valid(_self) and _self._t - float(_self._cling_t.get(slot, -100.0)) < 3.0:
		return true
	return false


## Lines by other speakers that bake in the named wingmates (CP's "Kagari... signal lost"): silent
## when that slot is a generated pilot (their mates scream their callsign instead: main.gd _wing_grief).
static func silenced(id: String) -> bool:
	if not PilotGen.live or id.length() != 7 or not id.begins_with("down_0"):
		return false
	return PilotGen.covers(id.substr(5))


## The pool's lines by category, in the pool's order ("cat" for every line id "cat.x"): made once. pick() walked all ~730 for its few, and a
## lull's banter asks it some 570 times: 80-100 ms in one frame (perf 2026-12-22).
static var _by_cat := {}
static var _by_cat_of := {}  # (the lines it was made from)
static func cat_lines(cat: String) -> Array:
	var lines: Dictionary = PilotGen.pool()["lines"]
	if not is_same(lines, _by_cat_of):
		_by_cat_of = lines
		_by_cat = {}
		for lid in lines:
			var s := String(lid)
			var at := s.find(".")
			while at >= 0:
				var c := s.left(at)
				if not _by_cat.has(c):
					_by_cat[c] = []
				(_by_cat[c] as Array).append(lid)
				at = s.find(".", at + 1)
	return _by_cat.get(cat, [])


## A variant of category `cat` for this pilot (their personality, recorded in their voice), never one
## whose text was said this sortie if there's another (ONCE / GAP / the rest: the top of the file).
## "" if there's nothing (or nothing fresh). `record`: it's going out (false: a check).
static func pick(m: Dictionary, cat: String, record := true) -> String:
	_repeat = false
	var lines: Dictionary = PilotGen.pool()["lines"]
	var mine := []
	var any := []
	var other := []  # (another personality's take: a must-say line's last resort before a repeat)
	for lid in cat_lines(cat):
		if not need_ok(String(lines[lid].get("need", ""))):
			continue  # (a take that isn't true right now: "we're taking them home with us" with nobody lost)
		if not PilotVoice.has(String(m["voice"]), "line_" + lid):
			continue
		var pers: Array = lines[lid].get("pers", [])
		if pers.is_empty():
			any.append(lid)
		elif m["pers"] in pers:
			mine.append(lid)
		else:
			other.append(lid)
	if mine.is_empty() and any.is_empty():
		return ""
	var now := _now()
	var unsaid := func(lid): return not _said.has(_key(String(lines[lid]["en"])))
	var m2 := mine.filter(unsaid)
	var a2 := any.filter(unsaid)
	if m2.is_empty() and a2.is_empty() and not once(cat):
		var aged := func(lid): return now - float(_said[_key(String(lines[lid]["en"]))]) >= REPEAT_GAP
		m2 = mine.filter(aged)
		a2 = any.filter(aged)
		if m2.is_empty() and a2.is_empty() and not (cat in GAP or _stand_in):
			a2 = other.filter(unsaid)  # ("They're on me!" from two cockpits: one of them in another's words)
		if m2.is_empty() and a2.is_empty() and not (cat in GAP or _stand_in):
			# (procedure, a warning, a scream: said anyway, the one said longest ago)
			var all := mine + any
			all.sort_custom(func(x, y): return float(_said[_key(String(lines[x]["en"]))]) < float(_said[_key(String(lines[y]["en"]))]))
			a2 = [all[0]]
			_repeat = now - float(_said[_key(String(lines[all[0]]["en"]))]) < REPEAT_GAP
	if m2.is_empty() and a2.is_empty():
		if record:
			_skips[cat] = int(_skips.get(cat, 0)) + 1
			if _self != null and is_instance_valid(_self) and _self._log:
				LogBatch.out("PILOTGEN %.1f %s: nothing fresh for %s (%s said; %s)" % [now, m["callsign"], cat, (mine + any).size(), "once a sortie" if once(cat) else "%.0f s window" % REPEAT_GAP])
		return ""
	# the freshest across sorties (and not a theme said this sortie): see MEM_FILE
	var fr := _freshest(m2 + a2, lines)
	if once(cat) and not mem_off and not fr.is_empty():
		# chatter: never a take heard within ONCE_MIN_GAP sorties, nor (bar an exchange's own replies) a
		# theme already said this sortie; nothing left: silence (the map's alt), never the same joke again
		var bt := cat.begins_with("bt_")
		fr = fr.filter(func(x): return mem_age("l", _key(String(lines[x]["en"]))) >= int(lines[x].get("min_gap", ONCE_MIN_GAP)) 			and (bt or _theme_of(lines[x]) == "" or not _theme_now.has(_theme_of(lines[x]))))
		if fr.is_empty():
			if record:
				_skips[cat] = int(_skips.get(cat, 0)) + 1
				if _self != null and is_instance_valid(_self) and _self._log:
					LogBatch.out("PILOTGEN %.1f %s: nothing fresh for %s (heard within %d sorties, or its theme said)" % [now, m["callsign"], cat, ONCE_MIN_GAP])
			return ""
	m2 = m2.filter(func(x): return x in fr)
	a2 = a2.filter(func(x): return x in fr)
	# their own personality's take most of the time, the common one otherwise
	var src := m2 if not m2.is_empty() and (a2.is_empty() or _rng.randf() < 0.7) else a2
	var lid := String(src[_rng.randi() % src.size()])
	if record:
		var k := _key(String(lines[lid]["en"]))
		_said[k] = now
		_mem_mark("l", k)
		var th := _theme_of(lines[lid])
		if th != "":
			_theme_now[th] = now
			_mem_mark("th", th)
	return lid


## The candidates worth saying now, by freshness (cheap: a handful of takes):
##   2  not heard for LINE_COOL sorties, its theme not said this sortie nor within THEME_COOL sorties
##   1  its theme not said this sortie (the ones heard longest ago)
##   0  the rest (the ones heard longest ago)
## The best non-empty rank; below rank 2, only those heard longest ago.
static func _freshest(cands: Array, lines: Dictionary) -> Array:
	if cands.size() <= 1 or mem_off:
		return cands
	var best := -1
	var out := []
	var ages := {}
	for lid in cands:
		var l: Dictionary = lines[lid]
		var age := mem_age("l", _key(String(l["en"])))
		var th := _theme_of(l)
		var r := 2
		if th != "" and _theme_now.has(th):
			r = 0
		elif age < LINE_COOL or (th != "" and mem_age("th", th) < THEME_COOL):
			r = 1
		ages[lid] = age
		if r > best:
			best = r
			out = [lid]
		elif r == best:
			out.append(lid)
	if best < 2 and out.size() > 1:
		var top := -1
		for lid in out:
			top = maxi(top, int(ages[lid]))
		out = out.filter(func(x): return int(ages[x]) == top)
	return out


## Calls in trouble ("BEHIND YOU!", a mate hit, down, ejected, flying too high): now and then the callsign YELLED, its
## screamed take (names_X, "HOTDOOOG!!"), in place of the urgent one (the Developer 2026-12-11: "sometimes?"). Not a level-headed
## ("[focused]") line. A dead mate's always is (name_form).
const YELL_CATS := ["n_behind", "n_react_hit", "n_react_down", "n_react_eject", "n_react_panic"]
const YELL_CHANCE := 0.35


## Build what slot `slot`'s pilot says for category `cat` (aimed at slot `target` where it names
## someone): [stream, "ja\nen"], or [] if there's nothing recorded for it.
static func build(slot: int, cat: String, target := -1, record := true) -> Array:
	var m := PilotGen.member_for_slot(slot)
	_need_slot = slot
	if m.is_empty():
		return []
	var lid := pick(m, cat, record)
	if lid == "":
		return []
	var l: Dictionary = PilotGen.pool()["lines"][lid]
	var vk := String(m["voice"])
	var inten := _intensity(l)
	var to := String(l.get("to", ""))
	var radio: Radio = Game.radio
	var wing := String(radio._wing_id).to_lower() if radio else "zero"
	var addr := []  # [clip, en, ja]
	var addr2 := []  # (a "pair" call's second name: "Taka-4, Taka-2, take those Laser-class...")
	match to:
		"name", "slot":
			var ts := target if target > 0 else (radio._my_slot() if radio else Net.my_slot)
			var tm := PilotGen.member_for_slot(ts)
			var hc := _human_callsign(ts) if tm.is_empty() else ""
			if to == "name" and not tm.is_empty() and CustomPilots.name_of(tm) == "" and PilotVoice.has(vk, _name_clip(tm)):  # (a player's own character: nobody has their name recorded, the slot)
				addr = _casual_addr(vk, String(tm["callsign"]), inten, [name_form(vk, String(tm["callsign"]), inten), PilotGen.display(tm), String(tm["ja"])])
			elif to == "name" and hc != "" and PilotVoice.has(vk, "name_" + hc.replace(" ", "_")):
				# a human with a LIST callsign: this voice says it ("Reaper, BEHIND YOU!")
				addr = _casual_addr(vk, hc, inten, [name_form(vk, hc, inten), hc.capitalize(), String(Pilots.pool_callsigns()[hc].get("ja", hc))])
			else:  # (a CUSTOM callsign has no clip: the slot, "Zero-4, BEHIND YOU!")
				addr = _slot_addr(radio, wing, ts, inten)
		"player":
			addr = _slot_addr(radio, wing, radio._my_slot() if radio else Net.my_slot, inten)
		"pair":
			var pr: Array = radio.pair if radio != null and radio.pair.size() == 2 else [radio._my_slot() if radio else Net.my_slot]
			addr = _slot_addr(radio, wing, int(pr[0]), inten)
			if pr.size() == 2:
				addr2 = _slot_addr(radio, wing, int(pr[1]), inten)
		"self":
			addr = _slot_addr(radio, wing, slot, inten)
		"leader":
			var lead := radio.leader_slot if radio else 1
			if slot == lead or not (radio == null or radio._leader_up()):
				addr = ["to_cp_" + inten, "CP", "CP"]
			else:
				addr = _slot_addr(radio, wing, lead, inten)
	var yell := false
	if not addr.is_empty() and String(addr[0]).begins_with("name_") and lid.get_slice(".", 0) in YELL_CATS and not String(l.get("tags", "")).contains("focused") and randf() < YELL_CHANCE:
		var yc := "names_" + String(addr[0]).substr(5)
		if PilotVoice.has(vk, yc):
			addr[0] = yc
			yell = true
	if not addr.is_empty() and not PilotVoice.has(vk, String(addr[0])):
		if radio != null and radio._rlog:
			LogBatch.out("RADIOLOG generated %s MISSING %s (the body alone)" % [vk, addr[0]])
		addr = []  # (a wing this voice has no callsigns for: the body alone)
	if not addr2.is_empty() and not PilotVoice.has(vk, String(addr2[0])):
		if radio != null and radio._rlog:
			LogBatch.out("RADIOLOG generated %s MISSING %s (the first name alone)" % [vk, addr2[0]])
		addr2 = []
	if addr.is_empty() and not addr2.is_empty():
		addr = addr2
		addr2 = []
	elif not addr2.is_empty():
		addr = [addr[0], "%s, %s" % [addr[1], addr2[1]], "%s、%s" % [addr[2], addr2[2]]]
	var from := []
	if l.get("self_id", false):
		from = _slot_addr(radio, wing, slot, inten)
		if not PilotVoice.has(vk, "from" + String(from[0]).substr(2)):
			if radio != null and radio._rlog:
				LogBatch.out("RADIOLOG generated %s MISSING %s (no self-ID)" % [vk, "from" + String(from[0]).substr(2)])
			from = []
		else:
			from[0] = "from" + String(from[0]).substr(2)
	# the subtitle
	var en := String(l["en"])
	var ja := String(l["ja"])
	if not addr.is_empty():
		var to_en := String(addr[1]).to_upper() if inten == "scream" or yell else String(addr[1])
		if l.has("en_tpl"):
			en = String(l["en_tpl"]).format({"to": to_en})
		elif not from.is_empty():
			en = "%s, this is %s. %s" % [to_en, from[1], en]
		else:
			var w := en.get_slice(" ", 0)
			if w != w.to_upper() and not (w == "I" or w.begins_with("I'")):
				en = en.left(1).to_lower() + en.substr(1)
			en = "%s, %s" % [to_en, en]
		ja = ("%s、こちら%s。%s" % [addr[2], from[2], ja]) if not from.is_empty() else ("%s、%s" % [addr[2], ja])
	en = en.left(1).to_upper() + en.substr(1)
	# the audio: [to][(squelch)][from][(open channel)][body]
	var parts := []
	var g := (absi(lid.hash()) % 3) + 1
	var tight: float = TIGHT.get(inten, XFADE)
	if not addr.is_empty():
		parts.append([vk, addr[0], 0.0])
		if not addr2.is_empty():
			if inten == "calm":
				parts.append(["_glue", "sq_%d" % g, XFADE])
			parts.append([vk, addr2[0], XFADE if inten == "calm" else tight])
	if not from.is_empty():
		if inten == "calm":
			parts.append(["_glue", "sq_%d" % g, XFADE])
		parts.append([vk, from[0], XFADE if inten == "calm" else tight])
	if not parts.is_empty() and inten == "calm":
		parts.append(["_glue", "bed_%d" % g, XFADE])
	parts.append([vk, "line_" + lid, XFADE if inten == "calm" or parts.is_empty() else tight])
	var s := PilotVoice.join(parts, radio != null)
	if s == null:
		return []
	DevFlags.gen_take(s, vk, lid, parts)  # (the DEV FLAG key names the bank clips: scripts/dev_flags.gd)
	return [s, "%s\n%s" % [ja, en], lid]


## A human pilot's callsign in slot n if it's a list (voiced) one, else "" (custom: called by slot).
static func _human_callsign(n: int) -> String:
	var mine: bool = (Game.radio._my_slot() if Game.radio else Net.my_slot) == n
	var cs: String = Pilots.flying_callsign() if mine else (String(Net.roster[n].get("cs", "")) if Net.online() and Net.roster.has(n) else "")
	return cs if Pilots.is_voiced(cs) else ""


static func _name_clip(m: Dictionary) -> String:
	return "name_" + String(m["callsign"]).replace(" ", "_")


## The callsign clip for a line of this intensity, in voice vk: calm "namec_X" (banter, at a comma),
## screamed "names_X" (a dead mate, in anguish), else the urgent call "name_X". A voice without the
## form uses the urgent one.
static func name_form(vk: String, callsign: String, inten: String) -> String:
	var base := callsign.replace(" ", "_")
	var c: String = {"calm": "namec_", "scream": "names_"}.get(inten, "name_") + base
	return c if PilotVoice.has(vk, c) else "name_" + base


## A callsign with a short form (the pool's casual, "MAV" for MAVERICK): calm banter says the short one
## (its namec_ clip does), so the subtitle follows. A voice without that clip says the long form.
static func _casual_addr(vk: String, callsign: String, inten: String, addr: Array) -> Array:
	var c: Dictionary = Pilots.pool_callsigns().get(callsign, {})
	if inten == "calm" and c.has("casual") and PilotVoice.has(vk, "namec_" + callsign.replace(" ", "_")):
		return [addr[0], String(c["casual"]).capitalize(), String(c.get("ja_casual", addr[2]))]
	return addr


## [clip, en, ja] for wing slot n ("to_taka2_urgent", "Taka-2", "タカツー").
static func _slot_addr(radio: Radio, wing: String, n: int, inten: String) -> Array:
	if radio == null:
		return ["to_%s%d_%s" % [wing, n, inten], "%s-%d" % [wing.capitalize(), n], "%s%d" % [wing, n]]
	var nm: Array = radio._name("slot:%d" % n)
	if OtherWing.owns(n):  # (another flight's machine: its own callsign's clip, "to_shiden2_scream"; a voice without it says the body alone: build)
		return ["to_%s_%s" % [nm[0], inten], nm[1], nm[2]]
	return ["to_%s%d_%s" % [wing, n, inten], nm[1], nm[2]]


static func _intensity(l: Dictionary) -> String:
	if l.has("intensity"):
		return String(l["intensity"])
	var tags := String(l.get("tags", "")).to_lower()
	if _cs.is_empty():
		_cs = Game.radio.CS if Game.radio else Mods.read_json("res://data/radio_lines.json").get("callsigns", {})
	var cs := _cs
	for lvl in ["scream", "urgent"]:
		for w in cs.get("intensity_tags", {}).get(lvl, []):
			if tags.contains(String(w)):
				return lvl
	return "calm"


# --- their own chatter ---

## A wingmate (generated, Zero wing or human) in slot `dead` died: generated pilot `slot` screams
## their name, now (main.gd _wing_grief picks who). False if they have nothing for it.
## The reaction is the dead mate's callsign SCREAMED in the speaker's voice (names_X) and a raw anguished
## scream (n_grief, recorded at STABILITY 0: "HOTDOG! NOOOOOO—"); a voice without it says "Hotdog,
## answer me... ANSWER ME!" (n_react_dead). A few seconds later the same pilot's grief follows.
static func say_dead(slot: int, dead: int) -> bool:
	if _self == null or not is_instance_valid(_self):
		return false
	var ok := _self._say(slot, "n_grief", dead, true, "pg_n_react_dead_0%d" % slot)
	if not ok:
		ok = _self._say(slot, "n_react_dead", dead)
	if ok:
		_self._reply.append({"t": _self._t + _self._last_len + _self._rng.randf_range(3.0, 5.0), "slot": slot,
			"cat": "grief" if _self._rng.randf() < 0.6 else "wingdown", "target": -1, "clear": true})
		if _self._log:
			LogBatch.out("PILOTGEN %s reacts to slot %d's death" % [PilotGen.member_for_slot(slot)["callsign"], dead])
	return ok


## The way home (StorySortie's wind-down): generated pilot `slot` says category `cat` (aimed at slot
## `target`: a dead mate's name in the speaker's voice), now. False if they can't (not generated, dead,
## nothing recorded for it).
static func say_cat(slot: int, cat: String, target := -1, id := "") -> bool:
	if _self == null or not is_instance_valid(_self) or not PilotGen.covers("%02d" % slot):
		return false
	return _self._say(slot, cat, target, false, id)


## The RADIO WHEEL (scripts/radio_wheel.gd): generated pilot `slot` answers a human's bark with category `cat`
## (aimed at `target`, the speaker's slot, for a by-name line), `after` s from now: a "clear" reply, so it waits
## for the air to clear (never over the bark itself) and is dropped if it never does. False if they can't.
static func queue_reply(slot: int, cat: String, target: int, after: float) -> bool:
	if _self == null or not is_instance_valid(_self) or not PilotGen.covers("%02d" % slot) or not _alive(slot):
		return false
	_self._reply.append({"t": _self._t + after, "slot": slot, "cat": cat, "target": target, "clear": true, "id": "pg_rw_%s_0%d" % [cat, slot]})
	return true


## The way home: two living generated pilots trade an exchange for the moment (the banter inventory's,
## its "when" read against the flight's state: the stage is "rtb", a loss, the hunt done...), now,
## whatever the lull timer says. False if none fits (or fewer than two of them are up).
static func winddown_banter() -> bool:
	if _self == null or not is_instance_valid(_self):
		return false
	var up := 0
	for sl in PilotGen.slots():
		if _alive(int(sl)):
			up += 1
	if up < 2:
		return false
	_self._wd_now = true  # (the sortie's over: from here on the banter speaks to its outcome)
	var ok := _self._banter()
	if ok:
		_self._banter_at = _self._t + _self._rng.randf_range(_self._gap.x, _self._gap.y)  # (the lull timer starts over)
	return ok


static func _alive(slot: int) -> bool:
	for w in Game.wing:
		if int(w.slot) == slot:
			return bool(w.alive)
	return false


func _say(slot: int, cat: String, target := -1, urgent := false, id := "") -> bool:
	var radio: Radio = Game.radio
	if radio == null or not _alive(slot):
		return false
	var b := build(slot, cat, target)
	if b.is_empty():
		return false
	var sp := "0%d" % slot
	radio.say(id if id != "" else "pg_%s_%s" % [cat, sp], sp, b[1], urgent, false, b[0])
	_last_len = PilotVoice.secs(b[0])
	if _log:
		LogBatch.out("PILOTGEN %.1f %s (%s, voice %s) %s -> %s" % [_t, sp, PilotGen.member_for_slot(slot)["callsign"], PilotGen.member_for_slot(slot)["voice"], b[2], String(b[1]).get_slice("\n", 1)])
	return true


## Tests: --pilotgen-debrief=T: at T seconds, the back-to-base roster update (PilotGen.finish_sortie,
## the same call main.gd makes), the roster and the Hall of Heroes printed, then quit.
var _debrief_at := -1.0


func _process(dt: float) -> void:
	_t += dt
	if _debrief_at < 0.0:
		_debrief_at = 0.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--pilotgen-debrief="):
				_debrief_at = float(a.substr(19))
	if _debrief_at > 0.0 and _t >= _debrief_at:
		_debrief_at = 0.0
		var dead := PilotGen.finish_sortie(get_parent())
		LogBatch.out("PILOTGEN DEBRIEF dead: %s" % [dead.map(func(e): return e["full"])])
		LogBatch.out("PILOTGEN DEBRIEF roster now:")
		for m in PilotGen.living():
			LogBatch.out("  " + PilotGen.describe(m))
		LogBatch.out("PILOTGEN DEBRIEF hall: %s" % [Pilots.server["hall"].map(func(e): return "%s \"%s\" (%s)" % [e["name"], e["callsign"], e["cause"]])])
		get_tree().quit()
		return
	var radio: Radio = Game.radio
	# FURY is every wingman's, Zero wing's too: before the generated-pilots-only part (PilotGen.live).
	if radio != null and not radio.closed and not radio.mourning and not radio.crisis and fmod(_t, 1.0) < dt:
		_fury()
	if radio == null or not PilotGen.live or radio.closed:  # (closed: the debrief is up)
		return
	if _cs_calls_at < 0.0:
		_cs_calls_at = 0.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--callsign-calls="):
				_cs_calls_at = float(a.substr(17))
	if _cs_calls_at > 0.0 and _t >= _cs_calls_at:
		_cs_calls_at = 0.0
		_callsign_calls()
	if fmod(_t, 1.0) < dt:
		lasers_seen()  # (latched while they're alive: still true once they're all dead)
	if not radio.current.is_empty() or not radio.queue.is_empty():
		_air_t = _t
	var cur_id := String(radio.current[0]) if not radio.current.is_empty() else ""
	if cur_id != _seen_id:
		_seen_id = cur_id
		if cur_id != "":
			_on_air(cur_id, String(radio.current[1]))
	_replies(radio)
	if radio.mourning or radio.crisis:
		return
	# Kills: now and then a pilot calls their own.
	if fmod(_t, 1.0) < dt:
		var ksum := int(Game.stats.get(radio._my_slot(), {}).get("kills", 0))
		for w in Game.wing:
			ksum += int(Game.stats.get(int(w.slot), {}).get("kills", 0))
		if ksum > _kill_sum:
			_kill_sum = ksum
			_kill_seen_t = _t
		for s in PilotGen.slots():
			var k := int(Game.stats.get(s, {}).get("kills", 0))
			if k > int(_kills.get(s, 0)):
				_kills[s] = k
				if _t - _kill_t > 9.0 and radio.current.is_empty() and _rng.randf() < KILL_CHANCE:
					_kill_t = _t
					_say(s, "kill")
		_shtf()
	# Aiming through one of them: "Watch your fire, Taka-4!" But not at a mate you're shooting the
	# Tank-class off (or just did): CLING_GRACE s after the last one came off (playtest 2026-10-15).
	for w in Game.wing:
		if is_instance_valid(w) and int(w.get("latched")) > 0:
			_cling_t[int(w.slot)] = _t
	var wp = Game.weapons
	if wp != null and wp.iff == Weapons.IFF_HOLD and wp.iff_who != null and _t - _fire_t > 20.0 \
			and _t - float(_cling_t.get(int(wp.iff_who.slot), -100.0)) > CLING_GRACE \
			and ((Input.is_action_pressed("fire_l") and _side_shoots(wp, 0)) or (Input.is_action_pressed("fire_r") and _side_shoots(wp, 1))):
		var s := int(wp.iff_who.slot)
		if PilotGen.member_for_slot(s).size() > 0:
			_fire_t = _t
			_say(s, "c_fire", radio._my_slot(), true)
	# Lulls: two of them talk, by name, when it's quiet (checked once a second; the gap restarts after one).
	if _t >= _banter_at and fmod(_t, 1.0) < dt:
		var why := quiet_why(radio)
		if why == "":
			_banter_at = _t + (_rng.randf_range(_gap.x, _gap.y) if _banter() else 15.0)
		elif _log and fmod(_t, 10.0) < dt:
			LogBatch.out("PILOTGEN %.1f banter due, not quiet: %s" % [_t, why])


# A generated pilot's own emergencies, said only while they're true (the Developer 2026-10-20: "SHTF barks for
# the general cast"): checked once a second from the wingman's own state, each an edge (it has to stop being
# true before it can be said again) with a per-pilot gap, and never two of these within SHTF_GAP s:
#   x_jump      one of their jump units just shot off (parts l_jump / r_jump at 0; both gone = it's going
#               down: the downed / crash calls have that)
#   x_surround  SURROUND_N+ living BETA within the wingman's CROWD_R (its own count, _near_n), none latched
#               on (that's "onme"), not knocked down; clears below SURROUND_CLEAR
const SURROUND_N := 12
const SURROUND_AGL := 10.0
const SURROUND_SPEED := 22.0  # m/s flat (~80 km/h): faster than this she's going through them, not boxed in
const SURROUND_SIDES := 3
const SURROUND_CLEAR := 5
const SHTF_GAP := 8.0
const SHTF_SAME := 45.0
var _shtf_state := {}  # "kind:slot" -> true while the condition holds (said once per spell)
var _shtf_t := {}  # "kind:slot" -> when last said
var _shtf_last := -100.0


## Does trigger side i fire a gun now (not a shield block, a sword cut or a holstered hand: the Developer's playtest
## 2026-11-22, "blocking counts as friendly fire (blocking with shield aimed at someone)").
func _side_shoots(wp: Weapons, i: int) -> bool:
	if wp.scope_ready():
		return i == 0  # (one gun in both hands: LMB fires it and the pintles, RMB is its scope)
	return not wp.melee_hand(i) or wp.pintles_over_melee()


func _shtf() -> void:
	for w in Game.wing:
		if not is_instance_valid(w) or not bool(w.alive) or not PilotGen.covers("%02d" % int(w.slot)):
			continue
		var s := int(w.slot)
		_shtf_try("x_jump", s, shtf_jump(w))
		var k := "x_surround:%d" % s
		_shtf_try("x_surround", s, shtf_surround(w, _shtf_state.get(k, false)))


# FURY (the Developer 2026-11-05: "general barks that play during intense combat... DIE MONSTERS!!"): a battle
# cry in the thick of it, for EVERY wingman: a generated pilot from their bank (cat "fury"), Zero wing and
# Capt. Kurenai their own takes (fury_<callsign>; Radio picks one of the takes). In the thick of it (fury_on):
# FURY_KILLS+ kills inside FURY_KILL_T s, or shooting (a target, not holding fire) with FURY_N+ BETA within
# the wingman's CROWD_R. Checked once a second, only into a quiet radio (and it's ambient: Radio drops it for
# anything bigger), at most one every FURY_GAP s flight-wide and FURY_SAME s per pilot. The player's: main.gd _fury_me.
const FURY_N := 6
const FURY_KILLS := 3
const FURY_KILL_T := 6.0
const FURY_GAP := 12.0
const FURY_SAME := 50.0
var _fury_t := {}  # slot -> when they last yelled
var _fury_last := -100.0
var _fury_kills := {}  # slot -> their kill times in the last FURY_KILL_T s
var _fury_k := {}  # slot -> kills counted so far


var _fury_test := -1.0  # tests: --fury-test=T: at T s every living wingman yells at once (the gates skipped), FURY lines in the log


func _fury() -> void:
	if _fury_test < 0.0:
		_fury_test = 0.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--fury-test="):
				_fury_test = float(a.substr(12))
	var forced := _fury_test > 0.0 and _t >= _fury_test
	if forced:
		_fury_test = 0.0
	var ready: bool = forced or (_t - _fury_last >= FURY_GAP and Game.radio.current.is_empty())
	for w in Game.wing:
		if not is_instance_valid(w) or not bool(w.alive):
			continue
		var s := int(w.slot)
		var k := int(Game.stats.get(s, {}).get("kills", 0))
		var ts: Array = _fury_kills.get(s, [])
		for i in maxi(k - int(_fury_k.get(s, k)), 0):
			ts.append(_t)
		_fury_k[s] = k
		while not ts.is_empty() and _t - float(ts[0]) > FURY_KILL_T:
			ts.pop_front()
		_fury_kills[s] = ts
		if not forced and (not ready or _t - float(_fury_t.get(s, -100.0)) < FURY_SAME or not fury_on(w, ts.size())):
			continue
		var said := false
		if PilotGen.covers("%02d" % s):
			said = _say(s, "fury", -1, false, "pg_fury_%02d" % s)
		elif Game.radio.EVENTS.has("fury_%s" % w.callsign):
			w._say("fury_%s" % w.callsign, 0.0)
			said = true
		if said:
			ready = forced
			_fury_t[s] = _t
			_fury_last = _t
			if _log or forced:
				LogBatch.out("PILOTGEN %.1f FURY slot %d (%s): %d kills in %.0f s, %d BETA close" % [_t, s, w.callsign, ts.size(), FURY_KILL_T, int(w.get("_near_n"))])


## In the thick of it (FURY's gate): on its feet and fighting (not down, nothing on the hull, not running or
## blowing itself up), and a streak (`recent` kills inside FURY_KILL_T s) or shooting into a crowd.
static func fury_on(w, recent: int) -> bool:
	if not (w is Wingman):
		return false  # (another player's machine, RemotePilot, in co-op: their own voice, not an AI battle cry; it has no panic either)
	if bool(w.get("downed")) or int(w.get("latched")) > 0 or String(w.get("panic")) != "" or String(w.get("phase")) != "mech":
		return false
	if recent >= FURY_KILLS:
		return true
	var near := int(w.get("_near_n")) if w.get("_near_n") != null else 0
	var tgt = w.get("_target")
	return near >= FURY_N and not bool(w.get("hold_fire")) and tgt is Dictionary and not tgt.is_empty()


## One of this wingman's jump units shot off, the other still working (x_jump's gate).
static func shtf_jump(w) -> bool:
	var parts = w.get("parts")
	if not (parts is Dictionary and parts.has("l_jump") and parts.has("r_jump")):
		return false
	var gone := int(float(parts["l_jump"]) <= 0.0) + int(float(parts["r_jump"]) <= 0.0)
	return gone == 1 and not bool(w.get("jump_lost"))


## Boxed in (x_surround's gate): SURROUND_N+ BETA close, none on the hull, not knocked down; once in it
## (`was`), still in it until fewer than SURROUND_CLEAR are close.
## Boxed in means low and hemmed in: on her feet or just off them (agl < SURROUND_AGL), not flying through
## (flat speed < SURROUND_SPEED), BETA in reach on SURROUND_SIDES of her four quarters (Wingman._box_sides):
## a machine flying over a herd isn't boxed in (the Developer 2026-10-23 #1).
static func shtf_surround(w, was: bool) -> bool:
	var near := int(w.get("_near_n")) if w.get("_near_n") != null else 0
	if int(w.get("latched")) > 0 or bool(w.get("downed")):
		return false
	var wv = w.get("vel")
	if (w.get("agl") != null and float(w.get("agl")) > SURROUND_AGL) or (wv is Vector3 and Vector2(wv.x, wv.z).length() > SURROUND_SPEED):
		return false
	if w.get("_box_sides") != null and int(w.get("_box_sides")) < SURROUND_SIDES:
		return false
	return near >= SURROUND_N or (was and near > SURROUND_CLEAR)


## kind's condition for slot s is `on` now: said once when it turns on (the gaps allowing; a call the gaps
## held back is tried again next second while it's still true).
func _shtf_try(kind: String, s: int, on: bool) -> void:
	var k := "%s:%d" % [kind, s]
	if not on:
		_shtf_state.erase(k)
		return
	if _shtf_state.get(k, false):
		return
	if _t - _shtf_last < SHTF_GAP or _t - float(_shtf_t.get(k, -100.0)) < SHTF_SAME:
		return
	_shtf_state[k] = true  # (said now, or nothing recorded for it in this voice: either way once a spell)
	if _say(s, kind, -1, true, "pg_%s_%02d" % [kind, s]):
		_shtf_t[k] = _t
		_shtf_last = _t
		if _log:
			LogBatch.out("PILOTGEN %.1f SHTF %s slot %d" % [_t, kind, s])


## Tests: --callsign-calls=T: at T seconds each generated wingmate says a by-name line to the
## player, on the air (docs/player_callsigns.md: a list callsign is spoken, a custom one is the slot).
var _cs_calls_at := -1.0


func _callsign_calls() -> void:
	var me_slot: int = Game.radio._my_slot() if Game.radio else Net.my_slot
	var cs := Pilots.flying_callsign()
	LogBatch.out("CALLSIGN CALLS to the player (slot %d, callsign %s, %s)" % [me_slot, cs, "voiced" if Pilots.is_voiced(cs) else "custom: the slot form"])
	var cats := ["n_behind", "n_alive", "n_nice", "n_cover"]
	var i := 0
	for s in PilotGen.slots():
		var b := build(int(s), cats[i % cats.size()], me_slot)
		i += 1
		LogBatch.out("CALLSIGN CALL %s (%s) %s -> %s  [%.2f s]" % [PilotGen.member_for_slot(int(s))["callsign"], PilotGen.member_for_slot(int(s))["voice"],
			b[2] if not b.is_empty() else "-", String(b[1]).get_slice("
", 1) if not b.is_empty() else "(nothing)", PilotVoice.secs(b[0]) if not b.is_empty() else 0.0])
		if not b.is_empty() and _alive(int(s)):
			Game.radio.say("pg_cs_0%d" % int(s), "0%d" % int(s), b[1], false, false, b[0])
	# ... and the debrief table's names (the callsign beside a human's name)
	var main := get_parent()
	if is_instance_valid(main) and main.has_method("_results_rows"):
		LogBatch.out("CALLSIGN DEBRIEF rows: %s" % [(main._results_rows() as Array).map(func(r): return r[1])])


## Is it a quiet moment for banter? "" if so, else why not. Never in combat (an awake formation or a
## living BETA near the player, a kill in the flight just now), never over the radio (anything on the
## air in the last QUIET_AIR s, a busy net, a crisis, the player dead), never in a story's scripted
## radio (story_only blocks pg_ lines anyway). Banter lines are ambient (radio.gd tier 0): a story line
## or a call queued behind one cuts it off.
func quiet_why(radio: Radio) -> String:
	if radio.mourning or radio.crisis:
		return "crisis"
	if radio.story_only:
		return "story radio"
	var mn := get_parent()
	if is_instance_valid(mn) and "mission_data" in mn and not bool((mn.get("mission_data") as Dictionary).get("idle_banter", true)):
		return "no idle banter this mission"  # (OPERATION: BEACHHEAD: its own mission-nerves lines later)
	if radio.busy() or not radio.current.is_empty() or not radio.queue.is_empty():
		return "radio busy"
	if _t - _air_t < QUIET_AIR:
		return "radio %.0f s ago" % (_t - _air_t)
	if _t - _kill_seen_t < QUIET_KILL:
		return "kill %.0f s ago" % (_t - _kill_seen_t)
	var main := get_parent()
	if is_instance_valid(main) and "swarm" in main and main.swarm != null and main.player != null:
		var p: Vector3 = main.player.pos
		var edge: float = main.swarm.nearest(p)[0]
		if edge < QUIET_BETA:
			return "formation %.0f m" % edge
		if not (main.swarm.nearest_active(p, QUIET_NEAR) as Dictionary).is_empty():
			return "BETA within %.0f m" % QUIET_NEAR
	return ""


## What the flight knows right now, for the banter's "when": the sortie type, the stage (the beat id's
## prefix: start / front / push / find / arty / kill / exit / extra / rtb), the facts revealed so far
## (Game.sortie_revealed: never a hidden roll), the nest down, joker called, a wingmate lost.
func _context() -> Dictionary:
	var main := get_parent()
	var c := {"sortie": "", "stage": "", "facts": Game.sortie_revealed, "hunt_done": false, "joker": false, "lost": false}
	if is_instance_valid(main) and "mission_data" in main:
		c["sortie"] = String((main.mission_data as Dictionary).get("sortie", ""))
		var st = main.story
		if st != null:
			c["stage"] = String(st.beat.get("id", "")).get_slice("_", 0)
			if st.ss != null:
				c["hunt_done"] = bool(st.ss.hunt_done)
				c["joker"] = bool(st.ss._joker_said)
	# (THIS sortie's losses only: anyone in the flight down, a human wingmate or the player too; Game.wing is
	# this sortie's flight, so a pilot lost on an earlier sortie never counts)
	for w in Game.wing:
		if not bool(w.alive) and not OtherWing.owns(w.slot) and not TsfFight.is_hostile(w):  # (THE OTHER FLIGHT's dead aren't the flight's own loss, nor an enemy TSF's: the Developer 2026-12-27)
			c["lost"] = true
	if is_instance_valid(main) and "player" in main and main.player != null and not bool(main.player.alive):
		c["lost"] = true
	c["winddown"] = _wd_now
	return c


## Slot b really is behind slot a: both flying their machines, more than LAG_R apart. Never an A-10: it's as fast as it goes.
const LAG_R := 350.0
static func _lagging(a: int, b: int) -> bool:
	if _slow_tsa(b) or SupportCarry.held.has(b):  # (nor one being carried home)
		return false
	var pa := _slot_pos(a)
	var pb := _slot_pos(b)
	return pa != Vector3.INF and pb != Vector3.INF and Vector2(pa.x - pb.x, pa.z - pb.z).length() > LAG_R


static func _slow_tsa(s: int) -> bool:
	if Game.player != null and int(Game.player.slot) == s:
		return Game.player.tsa_low
	for w in Game.wing:
		if is_instance_valid(w) and int(w.get("slot")) == s:
			return w.get("_a10") == true  # (RemotePilot's: the AI wing never flies one)
	return false


static func _slot_pos(s: int) -> Vector3:
	var cands: Array = [Game.player] if Game.player != null else []
	cands.append_array(Game.wing)
	for w in cands:
		if is_instance_valid(w) and int(w.get("slot")) == s and w.get("pos") is Vector3:
			return w.pos
	return Vector3.INF


func _when_ok(w: Dictionary, c: Dictionary, a: int, b: int) -> bool:
	if w.has("sortie") and String(w["sortie"]) != String(c["sortie"]):
		return false
	if w.has("stage") and not (c["stage"] in (w["stage"] as Array)):
		return false
	if w.has("fact"):
		var hit := false
		for f in c["facts"]:
			hit = hit or String(f).contains(String(w["fact"]))
		if not hit:
			return false
	for k in ["hunt_done", "joker", "lost"]:
		if w.has(k) and bool(w[k]) != bool(c[k]):
			return false
	if w.has("lasers") and bool(w["lasers"]) != lasers_seen():
		return false  # (report #16: "we wiped out the Laser-class" on a SEARCH AND DESTROY that had none)
	if w.has("bombers") and bool(w["bombers"]) != BarkContext.bombers_coming():
		return false  # (a player, NDIV-97: "the bombers are coming" 40 s after they'd been)
	if not _grief_ok(String(w.get("grief", "")), c):
		return false
	if w.has("kills_a") and int(Game.stats.get(a, {}).get("kills", 0)) < int(w["kills_a"]):
		return false
	if w.has("kills_b") and int(Game.stats.get(b, {}).get("kills", 0)) < int(w["kills_b"]):
		return false
	return true


## Grief lines (the Developer, 2026-10-11: "Their seats are still in the mess" played on the way home from
## a 100 % victory with no losses). when.grief "now" = about someone lost on THIS sortie: only when one was.
## "past" = an older loss (the empty seat, yesterday's funeral): never once the job's done, in the wind-down
## or on the way home, unless this sortie lost someone too (no mourning straight after a clean victory).
static func _grief_ok(g: String, c: Dictionary) -> bool:
	match g:
		"now":
			return bool(c["lost"])
		"past":
			if bool(c["lost"]):
				return true
			return not (bool(c["hunt_done"]) or bool(c.get("winddown", false)) or String(c["stage"]) in ["kill", "exit", "extra", "rtb"])
	return true


static func _can_say(m: Dictionary, cat: String) -> bool:
	return PilotVoice.has(String(m["voice"]), "line_" + cat + ".a")


## Two living generated pilots trade an exchange from the pool's banter inventory (entries with an
## "id": a, b and an optional c, A addressing B by callsign in A's voice; "when" ties it to what the
## flight knows, "a_pers" / "b_pers" to personalities; after a loss only the "subdued" ones or the
## loss's own). With one generated pilot, the older pairs to the player. Returns whether one went out.
func _banter() -> bool:
	var up := []
	for s in PilotGen.slots():
		if _alive(s):
			up.append(int(s))
	if up.is_empty():
		return false
	if up.size() < 2:
		return _banter_player(up[0])
	if _rng.randf() < ME_TO_PLAYER and not _wd_now and _banter_player(up[_rng.randi() % up.size()]):
		return true
	var c := _context()
	var opts := []
	var weights := []
	var asked := {}  # [slot, cat] -> can_cat (nothing changes within one pick, and every pair asks again)
	var can := func(s: int, cat: String) -> bool:
		var k := [s, cat]
		if not asked.has(k):
			asked[k] = can_cat(s, cat)
		return asked[k]
	var who := {}  # slot -> its member (looked up once, not for every exchange and pair)
	for s: int in up:
		who[s] = PilotGen.member_for_slot(s)
	for ex in PilotGen.pool().get("banter", []):
		if not ex.has("id") or _used.has(ex["id"]):
			continue
		var w: Dictionary = ex.get("when", {})
		if c["lost"] and not bool(w.get("lost", false)) and not bool(ex.get("subdued", false)):
			continue
		if c["winddown"] and not c["lost"] and not bool(ex.get("relief", false)):
			continue  # (on the way home with everyone alive: the relief ones, never the fear or the grief)
		var th := String(ex.get("theme", ""))
		if th != "" and _theme_now.has(th) and not mem_off:
			continue  # (a theme already talked about this sortie: the sleep lines never cluster)
		for a in up:
			for b in up:
				if a == b:
					continue
				var ma: Dictionary = who[a]
				var mb: Dictionary = who[b]
				if ex.has("a_pers") and not (ma["pers"] in ex["a_pers"]):
					continue
				if ex.has("b_pers") and not (mb["pers"] in ex["b_pers"]):
					continue
				if not _when_ok(w, c, a, b) or not _can_say(ma, ex["a"]) or not _can_say(mb, ex["b"]) or (ex.has("c") and not _can_say(ma, ex["c"])):
					continue
				if not can.call(a, String(ex["a"])) or not can.call(b, String(ex["b"])) or (ex.has("c") and not can.call(a, String(ex["c"]))):
					continue  # (a line of it said already this sortie)
				if String(ex["a"]) == "n_slow" and not _lagging(a, b):
					continue  # ("you're falling behind" only to one who is: the Developer's playtest 2026-11-21, waiting in THE SEAWALL's launch tube: "incorrect voice call, falling behind?")
				opts.append([ex, a, b])
				weights.append(4.0 if w.keys().any(func(k): return k != "grief") else (2.0 if ex.has("a_pers") else 1.0))  # (the moment's own first)
	if opts.is_empty():
		if _log:
			LogBatch.out("PILOTGEN %.1f quiet, but no banter exchange fits (stage '%s', lost %s)" % [_t, c["stage"], c["lost"]])
		return false
	var fw := bt_fresh(opts, weights)
	opts = fw[0]
	weights = fw[1]
	var tot := 0.0
	for x in weights:
		tot += x
	var r := _rng.randf() * tot
	var pick: Array = opts[0]
	for i in opts.size():
		r -= weights[i]
		if r <= 0.0:
			pick = opts[i]
			break
	var ex: Dictionary = pick[0]
	var a: int = pick[1]
	var b: int = pick[2]
	if not _say(a, String(ex["a"]), b, false, "pg_bt_%s_0%d" % [ex["id"], a]):
		return false
	_used[ex["id"]] = true
	_mem_mark("bt", String(ex["id"]))
	if String(ex.get("theme", "")) != "":
		_theme_now[String(ex["theme"])] = _t
		_mem_mark("th", String(ex["theme"]))
	if _log:
		LogBatch.out("PILOTGEN %.1f BANTER %s: %s (slot %d) -> %s (slot %d), stage '%s'" % [_t, ex["id"], PilotGen.member_for_slot(a)["callsign"], a, PilotGen.member_for_slot(b)["callsign"], b, c["stage"]])
	var due := _t + _last_len + 0.7
	_reply.append({"t": due, "slot": b, "cat": String(ex["b"]), "target": a, "id": "pg_bt_%s_0%d" % [ex["id"], b], "clear": true, "banter": true})
	var last := b
	if ex.has("c") and _grief_ok(String(ex.get("c_grief", "")), c):  # (a grieving close only after a loss)
		_reply.append({"t": due + 0.1, "slot": a, "cat": String(ex["c"]), "target": b, "id": "pg_bt_%s_0%d" % [ex["id"], a], "clear": true, "banter": true, "after": b})
		last = a
	if not c["lost"] and not bool(ex.get("subdued", false)) and _rng.randf() < ME_LAST_WORD:
		# (the player has the last word: a nudge back to the job, or a short laugh along with a light one)
		var mid := "me_bt_agree" if bool(ex.get("relief", false)) or String(ex["a"]).begins_with("humour") else "me_bt_cut"
		_reply.append({"t": due + 0.2, "me": mid, "clear": true, "banter": true, "after": last})
	return true


## Across sorties: of the exchanges that fit (opts: [exchange, ...], weights alike), the ones not heard
## within BT_COOL sorties; none: the ones heard longest ago. [opts, weights].
static func bt_fresh(opts: Array, weights: Array) -> Array:
	if mem_off:
		return [opts, weights]
	var fresh := []
	for i in opts.size():
		if mem_age("bt", String(opts[i][0]["id"])) >= BT_COOL:
			fresh.append(i)
	if fresh.is_empty():
		var top := -1
		for o in opts:
			top = maxi(top, mem_age("bt", String(o[0]["id"])))
		for i in opts.size():
			if mem_age("bt", String(opts[i][0]["id"])) == top:
				fresh.append(i)
	return [fresh.map(func(i): return opts[i]), fresh.map(func(i): return weights[i])]


## The older lull pairs, to the player by name (one generated pilot in the flight).
func _banter_player(a: int) -> bool:
	var b: int = Game.radio._my_slot() if Game.radio else Net.my_slot
	# (never an opener that answers something the player said: "Cut the chatter, Ace." out of a silent
	# radio, the Developer 2026-10-23 report #4 "I didn't say anything"; n_quiet stays a reply)
	var opts: Array = PilotGen.pool().get("banter", []).filter(func(e): return not e.has("id") and not (String(e["a"]) in PLAYER_REPLY_ONLY) and can_cat(a, String(e["a"])) \
			and (String(e["a"]) != "n_slow" or _lagging(a, b)))  # ("you're dropping back": only to one who is, as between the wingmen)
	if opts.is_empty():
		return false  # (all of it said this sortie: quiet rather than the same line again)
	var cat := String(opts[_rng.randi() % opts.size()]["a"])
	if not _say(a, cat, b):
		return false
	# The player answers in their own voice (one not said yet this sortie).
	var rad: Radio = Game.radio
	for mid in ME_REPLY.get(cat, []):
		if rad != null and not rad.event_said(String(mid)):
			_reply.append({"t": _t + _last_len + 0.7, "me": String(mid), "clear": true, "banter": true})
			break
	return true


## Queued replies: once due, a "clear" one waits for the air to clear (REPLY_WAIT s at most, then it's
## dropped); a banter reply is dropped outright if the moment has gone (a crisis, the story's radio).
## "after": that slot's reply in the same exchange goes out first.
func _replies(radio: Radio) -> void:
	var i := 0
	while i < _reply.size():
		var r: Dictionary = _reply[i]
		if _t < float(r["t"]):
			i += 1
			continue
		if r.has("after") and _reply.any(func(o): return o != r and int(o.get("slot", -1)) == int(r["after"]) and o.get("banter", false)):
			r["t"] = _t + 0.2
			i += 1
			continue
		if r.get("banter", false) and (radio.crisis or radio.mourning or radio.story_only):
			_reply.remove_at(i)
			if _log:
				LogBatch.out("PILOTGEN %.1f banter reply dropped (the moment's gone)" % _t)
			continue
		if r.get("clear", false) and (not radio.current.is_empty() or not radio.queue.is_empty()):
			if _t - float(r["t"]) > REPLY_WAIT:
				_reply.remove_at(i)
				if _log:
					LogBatch.out("PILOTGEN %.1f reply %s dropped (the air never cleared)" % [_t, r["cat"]])
				continue
			i += 1
			continue
		_reply.remove_at(i)
		if r.has("me"):
			# The player's own reply (their voice, Radio.event: once a sortie): alive and in the machine.
			var me = Game.player
			if me != null and bool(me.alive) and String(me.phase) == "mech":
				radio.event(String(r["me"]))
				if _log:
					LogBatch.out("PILOTGEN %.1f the player answers: %s" % [_t, r["me"]])
			continue
		if _say(int(r["slot"]), String(r["cat"]), int(r["target"]), false, String(r.get("id", ""))) and r.get("banter", false):
			for o in _reply:
				if int(o.get("after", -1)) == int(r["slot"]):
					o["t"] = _t + _last_len + 0.7


## A line just went on the air: the generated pilots' reactions to it.
##   "chaff" (the player's)            a generated pilot: "Chaff's up! Pushing through while it lasts!"
##   "hit_0n" (a wingmate hit)          another generated pilot, by name: "Hotdog, you're hit?! Can you still fly?!"
##   "weapons_free_*" / "weapons_hold_*"   a generated wingman (not the lead) acks it
func _on_air(id: String, speaker: String) -> void:
	var up := []
	for s in PilotGen.slots():
		if _alive(s):
			up.append(int(s))
	if up.is_empty():
		return
	var lead: int = Game.radio.leader_slot if Game.radio else 1
	if id == "chaff" and _t - float(_react_t.get("chaff", -100.0)) > 20.0:
		_react_t["chaff"] = _t
		_reply.append({"t": _t + 1.2, "slot": up[_rng.randi() % up.size()], "cat": "chaff_ack", "target": -1, "clear": true})
	elif id.length() == 6 and id.begins_with("hit_0") and _t - float(_react_t.get("hit", -100.0)) > 12.0 and _rng.randf() < HIT_REACT_CHANCE:
		var n := int(id.substr(5))
		var who := up.filter(func(x): return x != n)
		if not who.is_empty():
			_react_t["hit"] = _t
			_reply.append({"t": _t + 0.6, "slot": who[_rng.randi() % who.size()], "cat": "n_react_hit", "target": n, "clear": true})
	elif (id.begins_with("weapons_free_") or id.begins_with("weapons_hold_")) and _t - float(_react_t.get("wpn", -100.0)) > 4.0:
		var who := up.filter(func(x): return x != lead and "0%d" % x != speaker)
		if not who.is_empty():
			_react_t["wpn"] = _t
			_reply.append({"t": _t + 0.8, "slot": who[_rng.randi() % who.size()], "cat": "ack_hold" if id.begins_with("weapons_hold_") else "ack_free", "target": -1, "clear": true})


# --- tests: -- --pilotgen-calls (every category for each generated pilot, printed) ---

static func dump_all() -> void:
	var cats := {}
	for lid in PilotGen.pool()["lines"]:
		cats[String(lid).get_slice(".", 0)] = true
	for s in PilotGen.slots():
		var m := PilotGen.member_for_slot(s)
		LogBatch.out("PILOTGEN calls for slot %d %s (%s, %s):" % [s, m["callsign"], m["voice"], m["pers"]])
		for c in cats:
			var others := PilotGen.slots().keys().filter(func(x): return x != s)
			var b := build(s, c, others[0] if not others.is_empty() else -1, false)
			if not b.is_empty():
				LogBatch.out("  %-16s %5.2f s  %s" % [c, PilotVoice.secs(b[0]), String(b[1]).get_slice("\n", 1)])
