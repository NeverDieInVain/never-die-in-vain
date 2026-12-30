class_name JoinRun
extends Node
## JOIN IN PROGRESS (the Developer 2026-12-23, "possibly one for custom missions?" / "build first version"): a player joins a
## MISSION BUILDER operation that's already being flown (co-op), from the server list, straight into the fight.
##   HOST SETTINGS > "Let players join an operation that's already started", off by default. Off: everyone's turned away while
##   the host is out on a sortie, as ever, and nothing here runs.
## WHICH OPERATIONS: a sortie type whose own data/sorties/<type>/variant.json says "join_running": true (never through "base").
## The rest of who's let in is the host's word: Net._auth_host asks refusal().

const READY := true  # the switch is shown in HOST SETTINGS (false: hidden, and off for everyone)
const COOLDOWN_S := 120.0  # one address, between two joins of a running operation

const NO_PLACE := "The host's flight has no free place. Try again when they're back in the lounge."
const BUSY := "Another player is joining that operation. Try again in a minute."
const ENDING := "The host's operation is nearly over. Try again when they're back in the lounge."
const TOO_SOON := "You've just joined that operation. Wait %d seconds, then try again."
const SLOW := "Joining took too long. You're going to the lounge instead."
const CATCHING := "JOINING THE OPERATION\n\nCatching up with the fight ..."
const WAITING := "JOINING THE OPERATION\n\nWaiting for your drop ..."
const YOURE_IN := "YOU'VE JOINED THE OPERATION"
const JOINED := "%s HAS JOINED THE OPERATION"
const TAKE_US := 6000  # a frame's time for taking the pieces in

static var host_live: JoinRun = null  # the host's, while it flies an operation that can be joined
static var guest_live: JoinRun = null  # the joining pilot's own, from its load till the sortie's end
static var _last := {}  # address -> when (s) it last joined a running operation
static var _off_word := ""  # (joining) the host called it off while I was between two scenes
static var _wing_was = null  # (joining) Game.ai_wing as it was
static var _wing_set := false

const LOAD_MAX_S := 300.0  # a pilot still loading after this is let go
const CATCH_MAX_S := 90.0  # ... or still catching up
const PATIENCE_S := 90.0  # the long link timeout stays on this long after it's in (its first frames: Net.LOAD_AFTER_S)
const PIECE_BYTES := 4000  # the state so far goes in pieces about this big,
const PIECE_TICKS := 2  # one every so many physics ticks
const LIVERY_MAX := 8192

var m  # main
var _on_way := {}  # (host) the pilot joining: {id (peer), addr, t (s, the clock), step (hello, load, catch, wait), slot}; {} nobody
var _ai0 := {}  # (host) slot -> true: the AI wing's as launched (dead or taken over, the slot is still theirs)
var _out: Array = []  # (host) pieces still to go to the pilot joining
var _spot: OpRespawn = null  # an operation without respawns: one of these for its places and its fresh machine only
var _field: Array = []  # (host) [Vector3, yaw]: where the flight first stood on open ground
var _look_t := 0.0
var _patience := {}  # (host) peer -> when its link timeout goes back
var inside := false  # (joining) in the fight
var arrived_t := 0.0  # (joining) the mission's clock then
var _told := false
var _work: Array = []  # (joining) pieces to take in
var _all_here := false
var _box: CanvasLayer
var _line: Label
var _mute_was := false
var _going := -1.0


## HOST SETTINGS' switch. Tests: --join-running.
static func enabled() -> bool:
	if "--join-running" in OS.get_cmdline_user_args():
		return true
	return READY and not Crash.testing and bool(Game.get_setting("host", "join_running", false))


## Can this mission be joined while it's flown: a MISSION BUILDER operation, co-op, of a type that says so.
static func allowed(md: Dictionary) -> bool:
	if not Ops.flying(md) or PvpMatch.wanted(md):
		return false
	if md.get("big_beta") is Array and not (md["big_beta"] as Array).is_empty():
		return false  # (BetaBig's: what one has done so far, dead or alive, isn't in what a joining pilot is told)
	var type := String(md.get("sortie_type", (md.get("sortie_roll", {}) as Dictionary).get("type", "")))
	return type != "" and SortieGen._json(SortieGen.DIR + type + "/variant.json").get("join_running", false) == true


## Main, once its pilots are in the world: the host has one of these if this operation can be joined, a joining pilot always.
static func begin(main) -> void:
	var host := Net.role == "host" and enabled() and allowed(main.mission_data)
	if not (Net.role == "client" and Net.late):
		_off_word = ""  # (an earlier operation's, whose mission never got to say it: not this one's)
	if not host and not (Net.role == "client" and Net.late):
		if _logs and Net.online():  # (tests: a guest from the start, and a host nobody can join, log what they have too, and do nothing else)
			var w := JoinRun.new()
			w.m = main
			main.add_child(w)
		return
	var j := JoinRun.new()
	j.name = "JoinRun"
	j.m = main
	if host:
		host_live = j
		if main.props != null:
			j._broke0 = main.props.broken.duplicate()
		for w in Game.wing:
			if w is Wingman and int(w.slot) <= Net.FLIGHT:
				j._ai0[int(w.slot)] = true
	else:
		guest_live = j
	main.add_child(j)


## (joining) My mission is up, but I'm not in the fight yet: Story and Main hold their openings.
static func joining() -> bool:
	return guest_live != null and not guest_live.inside


const Ops := preload("res://scripts/custom_missions/variant.gd")


func _ready() -> void:
	if guest_live == self:
		_guest_ready()


func _exit_tree() -> void:
	if host_live == self:
		host_live = null
		if not _on_way.is_empty() and int(_on_way.get("slot", 0)) > 0:
			Net.send_late(int(_on_way["id"]), {"off": ENDING})
	if guest_live == self:
		guest_live = null
		_off_word = ""  # (the mission gone before it was built, the host lost or the load failed: it's this operation's word only)
		_unmute()
		if not inside:
			Net.late = false
		if _wing_set:
			Game.ai_wing = _wing_was
			_wing_set = false
	if _spot != null:
		_spot.free()


## (host) Could a player join right now? The server list's word.
static func open() -> bool:
	return refusal("") == ""


## (host) Why the player at `addr` can't join the operation being flown, "" if they can.
static func refusal(addr: String) -> String:
	if host_live == null or not enabled():
		return Net.OUT_ON_SORTIE
	if host_live._ending():
		return ENDING
	if host_live.free_slots().is_empty():
		return NO_PLACE
	if not host_live._on_way.is_empty():
		return BUSY
	var left := COOLDOWN_S - (_now() - float(_last.get(addr, -INF)))
	if addr != "" and addr != "?" and left > 0.0:
		return TOO_SOON % ceili(left)
	return ""


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## The operation is over or going home.
func _ending() -> bool:
	if m == null or m.hud == null or m._returned or m._sortie_over() or m.after_action != null or float(m._results_t) >= 0.0:
		return true
	var s = m.story
	if s == null or s.ss == null or s.ss.op_result != 0:
		return true
	var id := String(s.beat.get("id", ""))
	return String(s.beat.get("stage", "")) == "rtb" or id in [String(s.data.get("win_beat", "")), String(s.data.get("lose_beat", ""))] \
		or (s.events != null and s.events._ended)


## The slots a joining pilot can take, in the order they fill: nobody of the lobby's in it, and no AI wingman flying it.
func free_slots() -> Array:
	if Net._lobby().size() >= Net.wing_cap():
		return []
	return Net.fill_order().filter(func(s): return not Net._lobby().has(s) and not _ai0.has(int(s)))


# =========================================================================================
# The host: one pilot let in, step by step
# =========================================================================================

## Net._auth_host has let this peer in.
func admit(id: int, addr: String) -> void:
	_on_way = {"id": id, "addr": addr, "t": _now(), "step": "hello", "slot": 0}
	_last[addr] = _now()
	LogBatch.out("JOINRUN %.1f a pilot is let in" % m.mission_t)


## It said hello and has a slot in the lobby: what to load. (Back in the lounge meanwhile: it comes there, as anyone.)
static func seated(id: int, slot: int) -> void:
	var j := host_live
	if j == null or int(j._on_way.get("id", 0)) != id:
		Net.send_late(id, {})
		return
	if j._ending():
		j._on_way = {}
		Net.send_late(id, {})
		return
	j._on_way.merge({"slot": slot, "t": _now(), "step": "load"}, true)
	Net.load_patience(id, true)
	Net.send_late(id, j._start_word(slot))
	LogBatch.out("JOINRUN %.1f slot %d (%s) is loading the operation" % [j.m.mission_t, slot, String(Net._lobby()[slot]["name"])])


## What a launch tells a guest, all at once (the lounge's "prime" and the hellos, then Net._begin).
func _start_word(slot: int) -> Dictionary:
	var group: Array = Net.sortie_group.filter(func(s): return Net._lobby().has(s) and s != slot) + [slot]
	var d := {"mid": Game.mission_id, "roll": SortieGen.roll_of(Game.mission_id), "tv": Terrain.version, "group": group, "wing": PilotGen.last_wire.duplicate(true),
		"flight": Game.flight_callsign, "ai": _ai0.keys(), "fc": FreeCam.rule_on(), "liv": {}, "looks": {}, "class": {}, "hname": String(Net._lobby()[Net.my_slot]["name"]),
		"wliv": PilotGen.liveries_wire()}  # (wliv: the AI wing's paint; it hasn't got our roster)
	for s in group:
		if s != slot:
			d["liv"][s] = String(Net.liveries.get(s, ""))
			d["looks"][s] = Net.looks.get(s, {})
			d["class"][s] = String(Net.classes.get(s, ""))
	if d["liv"].get(Net.my_slot, "") == "":
		d["liv"][Net.my_slot] = Livery.pack(m.my_livery()) + "|" + MechModel.wire_style()
	return d


## The pilot joining, by its own link (`id`: the RPC's sender). "in": its mission is up, and who it is; "ok": it has caught up.
func heard(d: Dictionary, id: int) -> void:
	if int(_on_way.get("id", 0)) != id or id <= 1:
		return
	var slot := int(_on_way["slot"])
	match String(d.get("k", "")):
		"in":
			if String(_on_way["step"]) != "load":
				return
			var who := _clean_who(d)
			_on_way["who"] = who
			_wear(slot, who)
			var cs := Pilots.clean_callsign(String(d.get("cs", "")).left(32)) if d.get("cs") is String else ""
			if cs != "":
				Net._lobby()[slot]["cs"] = Net._free_callsign(slot, cs, String(Net._lobby()[slot]["name"]))
				Net._publish_roster()
			_fresh_slot(m, slot)
			Net.group_add(slot)  # (what happens from here on reaches it too; what happened before is the package)
			m._stats_sent.erase(slot)
			m._shots_heard.erase(slot)
			_on_way.merge({"step": "catch", "t": _now()}, true)
			var t0 := Time.get_ticks_usec()
			_out = _package(d)
			LogBatch.out("JOINRUN %.1f slot %d is up: the state so far goes in %d pieces, %.0f KB (%.1f ms)" % [m.mission_t, slot, _out.size(), _bytes(_out) / 1024.0, (Time.get_ticks_usec() - t0) / 1000.0])
		"ok":
			if String(_on_way["step"]) == "catch" and _out.is_empty():
				_on_way.merge({"step": "wait", "t": _now()}, true)


static func _bytes(a: Array) -> float:
	var n := 0.0
	for x in a:
		n += var_to_bytes(x).size()
	return n


## A pilot's paint, look and class as another machine sent them: checked, bounded.
static func _clean_who(d: Dictionary) -> Dictionary:
	var c := String(d["class"]) if d.get("class") is String else ""
	return {"liv": String(d["liv"]).left(LIVERY_MAX) if d.get("liv") is String else "", "look": Net.Guard.clean_look(d["look"]) if d.get("look") is Dictionary else {},
		"class": c if c in PilotRanks.ids() else ""}


static func _wear(slot: int, who: Dictionary) -> void:
	Net.liveries[slot] = who["liv"]
	Net.looks[slot] = who["look"]
	Net.classes[slot] = who["class"]


func _physics_process(dt: float) -> void:
	if host_live == self:
		_host_tick(dt)
	elif guest_live == self:
		_guest_tick(dt)
	_log_state()
	if _logs:
		_log_places()


func _host_tick(dt: float) -> void:
	_look_t -= dt
	if _field.is_empty() and _look_t <= 0.0:
		_look_t = 1.0
		if _places()._on_open_ground(m.player) and not _opening():
			_field = [Vector3(m.player.pos.x, 0.0, m.player.pos.z), float(m.player.yaw)]
	for id in _patience.keys():
		if _now() > float(_patience[id]):
			_patience.erase(id)
			Net.load_patience(id, false)
	if _on_way.is_empty():
		return
	var id := int(_on_way["id"])
	var slot := int(_on_way["slot"])
	var step := String(_on_way["step"])
	var t := _now() - float(_on_way["t"])
	if not id in multiplayer.get_peers() and not (step == "hello" and t < Net.HELLO_WITHIN):
		_drop("their connection is gone")
	elif step == "hello" and t > Net.HELLO_WITHIN + 10.0:
		_drop("never said hello")
	elif step in ["catch", "wait"] and not slot in Net.sortie_group:
		_drop("they left")  # (the pause menu, while still catching up)
	elif step != "hello" and _ending():
		_drop("the operation is ending", ENDING)
	elif (step == "load" and t > LOAD_MAX_S) or (step == "catch" and t > CATCH_MAX_S):
		_drop("too slow (%s)" % step, SLOW)
	elif step == "catch" and not _out.is_empty() and Engine.get_physics_frames() % PIECE_TICKS == 0:
		Net.send_sortie_ev("jr", _out.pop_front(), slot)
	elif step == "wait" and not _opening():
		_let_in(slot)


## The flight is still in its pods or on the carrier: a joining pilot waits for it.
func _opening() -> bool:
	return m.story != null and (m.story.orbital != null or (m.story.carrier != null and m.story.carrier.busy()))


func _drop(why: String, say := "") -> void:
	LogBatch.out("JOINRUN %.1f slot %d didn't make it: %s" % [m.mission_t, int(_on_way["slot"]), why])
	if say != "":
		Net.send_late(int(_on_way["id"]), {"off": say})
	if int(_on_way["slot"]) > 0:
		Net.group_drop(int(_on_way["slot"]))
	_patience[int(_on_way["id"])] = _now() + PATIENCE_S
	_on_way = {}
	_out = []


## In: where it stands, the last of the state (what must be the same moment for everything), and its machine in our world.
func _let_in(slot: int) -> void:
	var sp := _place_for(slot)
	var at: Vector3 = sp[0]
	var t0 := Time.get_ticks_usec()
	var d := {"k": "go", "x": snappedf(at.x, 0.1), "z": snappedf(at.z, 0.1), "yaw": snappedf(float(sp[1]), 0.001), "now": _package_now()}
	Net.send_sortie_ev("jr", d, slot)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var who: Dictionary = _on_way["who"]
	Net.send_late_in(slot, who.merged({"x": d["x"], "z": d["z"], "yaw": d["yaw"]}))
	_add_pilot(m, slot, at, float(sp[1]))
	m._wear_sent.clear()  # (everyone's damage is told again)
	_patience[int(_on_way["id"])] = _now() + PATIENCE_S
	LogBatch.out("JOINRUN %.1f slot %d (%s) is in, at %s (%.0f, %.0f); the last of the state %.0f KB (%.1f ms)" % [m.mission_t, slot, String(Net._lobby()[slot]["name"]), sp[2], at.x, at.z, _bytes([d]) / 1024.0, ms])
	_on_way = {}


## The respawn code's own places and its fresh machine: the operation's, or (no respawns in it) one that does nothing else.
func _places() -> OpRespawn:
	if OpRespawn.live != null and is_instance_valid(OpRespawn.live):
		return OpRespawn.live
	if _spot == null:
		_spot = OpRespawn.new()
		_spot.m = m
		for d in m.mission_data.get("respawn_points", []):
			if d is Dictionary and d.get("at") is Array and (d["at"] as Array).size() >= 2:
				var x := float(d["at"][0])
				var z := float(d["at"][1])
				var f := float(d.get("face", 0.0)) if (d.get("face") is float or d.get("face") is int) else 0.0
				if is_finite(x) and is_finite(z) and is_finite(f):
					_spot.points.append({"at": Vector3(x, Terrain.height(x, z), z), "yaw": -deg_to_rad(f)})
	return _spot


## Where a joining pilot stands: the RESPAWN POINT or command post nearest the flight, else the flight's start.
func _place_for(slot: int) -> Array:
	var o := _places()
	var near: Vector3 = m.player.pos
	if not m.player.alive:
		for s in m.remotes:
			if Net.is_human(int(s)) and m.remotes[s].alive:
				near = m.remotes[s].pos
				break
	o._fell[slot] = near
	o._field.erase(slot)  # (an earlier pilot's in this slot)
	if not _field.is_empty():
		o._field[slot] = _field
	var sp := o._spawn_for(slot)
	o._fell.erase(slot)
	return sp


## Whoever flew this slot before (a pilot who left) is out of the books: their machine, their tally, their respawns.
static func _fresh_slot(main, slot: int) -> void:
	var old = main.remotes.get(slot)
	if is_instance_valid(old):
		old.visible = false
		old.process_mode = Node.PROCESS_MODE_DISABLED
		Game.wing.erase(old)
	main.remotes.erase(slot)
	main._left_pilots.erase(slot)
	main._net_humans.erase(slot)
	Game.stats.erase(slot)
	var o := OpRespawn.live
	if o != null and is_instance_valid(o):
		for k in [o.left, o.due, o._back, o._fell, o._await, o._phase]:
			(k as Dictionary).erase(slot)


## A pilot more in this machine's world (the host's, the other guests'): as Main's own loop makes one at the launch.
static func _add_pilot(main, slot: int, at: Vector3, yaw: float) -> void:
	_fresh_slot(main, slot)
	var rp := RemotePilot.new()
	rp.setup(slot, main.SLOT_COLOUR[slot], main.livery_for(slot))
	rp.pos = at
	rp.position = Game.to_render(at)
	rp.rotation.y = yaw
	main.world_root.add_child(rp)
	Game.wing.append(rp)
	main.remotes[slot] = rp
	Set4Figure.request([PilotFigure.look_of(rp)])
	var e: Dictionary = Net.roster.get(slot, {})
	main._net_humans[slot] = {"name": String(e.get("name", "")), "cs": String(e.get("cs", "")), "look": (Net.looks.get(slot, {}) as Dictionary).duplicate(true), "class": String(Net.classes.get(slot, ""))}
	if main.hud != null:
		var nm := String(e.get("cs", "")) if String(e.get("cs", "")) != "" else String(e.get("name", ""))
		main.hud.toast(JOINED % (nm if nm != "" else "0%d" % slot), 3.0)
		if _logs:
			LogBatch.out("JOINRUN %.1f on the HUD: %s" % [main.mission_t, main.hud.haf_msg])


## (another guest) The host's word: a pilot has joined us.
static func other_in(slot: int, d: Dictionary) -> void:
	var main = Net.get_tree().current_scene
	if slot < 1 or slot > Net.MAX_PILOTS or slot == Net.my_slot or Net.role != "client" or not Net.in_sortie() or Net.local_sortie \
			or main == null or not main.scene_file_path.ends_with("main.tscn") or main.world_root == null:
		return
	var x := _num(d.get("x"))
	var z := _num(d.get("z"))
	_wear(slot, _clean_who(d))
	Net.group_add(slot)
	if Net.roster.has(slot):
		_add_pilot(main, slot, Vector3(x, Terrain.ground_top(x, z), z), _num(d.get("yaw")))
		main._wear_sent.clear()


static func _num(v, lim := 40000.0) -> float:
	return clampf(float(v), -lim, lim) if (v is float or v is int) and is_finite(float(v)) else 0.0


# =========================================================================================
# The pilot joining
# =========================================================================================

## The host's word (Net._late): what to load, {} (they're back in the lounge: go there), or {"off": why}.
static func word(d: Dictionary) -> void:
	if Net.role != "client" or not Net.late:
		return
	if not d.has("mid"):
		var why := String(d["off"]).left(200) if d.get("off") is String else ""
		LogBatch.out("JOINRUN the host: %s" % (why if why != "" else "to the lounge"))
		if guest_live != null:
			guest_live._away(why)
		elif Net.in_sortie():
			_off_word = why if why != "" else ENDING  # (between the menu and the mission: begin)
		else:
			Net.late = false
			Net.roster_changed.emit()  # (the menu walks into the lounge)
		return
	var id := String(d["mid"]) if d["mid"] is String else ""
	if Net.in_sortie() or not Net.safe_mission_id(id) or not d.get("roll") is Dictionary or not d.get("group") is Array:
		return
	var bad := SortieGen.roll_issue(id, d["roll"])
	if bad != "":
		LogBatch.out("JOINRUN refused the host's mission %s: %s" % [id, bad.left(200)])
		Net.late = false
		Net.roster_changed.emit()  # (back to the lounge, as when the host calls it off)
		return
	_off_word = ""
	Net.Guard.clean_looks(d)
	if d.get("tv") is int and int(d["tv"]) > 0:
		Terrain.set_version(int(d["tv"]))
	Game.mission_id = id
	FreeCam.told = d["fc"] if d.get("fc") is bool else null  # (the host's free camera rule: scripts/free_cam.gd)
	SortieGen.forget(id)
	SortieGen.set_roll(id, d["roll"])
	if d.get("wing") is Dictionary:
		PilotGen.apply_wire(d["wing"])
		PilotGen.last_wire = (d["wing"] as Dictionary).duplicate(true)
	PilotGen.told_liv = PilotGen.WingLiveries.unwire(d.get("wliv"))
	var f := String(d["flight"]).to_upper() if d.get("flight") is String else ""
	if f == "" or f in Radio.flight_choices():
		Game.flight_callsign = f
	if not _wing_set:
		_wing_was = Game.ai_wing
		_wing_set = true
	Game.ai_wing = _slots(d.get("ai"), Net.FLIGHT)
	for s in _slots(d["group"], Net.MAX_PILOTS):
		if s != Net.my_slot:
			_wear(s, _clean_who({"liv": _of(d.get("liv"), s), "look": _of(d.get("looks"), s), "class": _of(d.get("class"), s)}))
	var g := _slots(d["group"], Net.MAX_PILOTS)
	if not Net.my_slot in g:
		g.append(Net.my_slot)
	Net._enter_group(g)
	LogBatch.out("JOINRUN joining %s as slot %d with %s" % [id, Net.my_slot, str(g)])
	Net.start_mission.emit()


static func _of(v, s: int) -> Variant:
	return (v as Dictionary).get(s) if v is Dictionary else null


static func _slots(v, most: int) -> Array:
	var out := []
	for x in (v as Array).slice(0, Net.MAX_PILOTS) if v is Array else []:
		if x is int and x >= 1 and x <= most and not x in out:
			out.append(x)
	return out


func _guest_ready() -> void:
	Net.sortie_ev.connect(_on_ev)
	_mute_was = AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, true)  # (the opening's radio and music: not for a pilot who comes in the middle)
	_box = CanvasLayer.new()
	_box.layer = 90  # (under the loading screen, over the HUD)
	add_child(_box)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.035)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.add_child(bg)
	_line = Label.new()
	_line.set_anchors_preset(Control.PRESET_FULL_RECT)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.add_theme_font_override("font", Game.font)
	_line.add_theme_font_size_override("font_size", 20)
	_line.add_theme_color_override("font_color", Color(1.0, 0.68, 0.2))
	_line.text = CATCHING
	_box.add_child(_line)


func _unmute() -> void:
	if _mute_was != AudioServer.is_bus_mute(0) and _box != null:
		AudioServer.set_bus_mute(0, _mute_was)


func _guest_tick(dt: float) -> void:
	if _going >= 0.0:
		_going -= dt
		if _going < 0.0:
			Net.late = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().change_scene_to_file(m._home())
			set_physics_process(false)
		return
	if inside or m._building:
		return
	if _off_word != "":
		_away(_off_word)
		return
	m.player.input_enabled = false
	m.player.invuln = true
	m.player.vel = Vector3.ZERO
	if not _told:
		_told = true
		var liv: String = Livery.pack(m.my_livery()) + "|" + MechModel.wire_style()
		Net.liveries[Net.my_slot] = liv
		Net.send_late_me({"k": "in", "liv": liv, "look": OwnPilot.wire_look(), "class": PilotRanks.player_class(), "cs": Pilots.session_callsign() if Pilots.has_pilot() else ""})
		return
	var t0 := Time.get_ticks_usec()
	while not _work.is_empty() and Time.get_ticks_usec() - t0 < TAKE_US:
		if _take(_work[0]):
			_work.pop_front()
	if _all_here and _work.is_empty():
		_all_here = false
		_line.text = WAITING
		Net.send_late_me({"k": "ok"})


## The host's pieces, then its "go".
func _on_ev(kind: String, d: Dictionary, _from: int) -> void:
	if kind != "jr" or inside or _going >= 0.0:
		return
	match String(d.get("k", "")):
		"bit":
			_work.append(d)
		"end":
			_all_here = true
		"go":
			_open(d)


## Called off: said on the screen a moment, then the lounge.
func _away(why: String) -> void:
	_off_word = ""
	if inside or _going >= 0.0:
		return
	_line.text = why if why != "" else ENDING
	_going = 4.0


## In the fight: the last of the state, a fresh machine where the host says, the eyes and ears open.
func _open(d: Dictionary) -> void:
	if d.get("now") is Dictionary:
		_take_now(d["now"])
	inside = true
	Net.late = false
	var x := _num(d.get("x"))
	var z := _num(d.get("z"))
	var p: PilotMech = m.player
	var auto: bool = m.shots_dir != "" or Game.automated()
	_places()._fresh_machine(Vector3(x, 0.0, z), _num(d.get("yaw"), 100.0))
	p.input_enabled = not auto
	p.invuln = "--invuln" in OS.get_cmdline_user_args()
	Game.recenter(p.pos)
	arrived_t = m.mission_t
	_quiet()
	_box.visible = false
	_unmute()
	m._wear_sent.clear()
	m.hud.toast(YOURE_IN, 3.0)
	LogBatch.out("JOINRUN %.1f I'm in: slot %d at (%.0f, %.0f)" % [m.mission_t, Net.my_slot, p.pos.x, p.pos.z])


## The opening's radio lines, said or waiting while I loaded: none of them.
func _quiet() -> void:
	m._signal_lost_t = -1.0
	var r = m.radio
	r.queue.clear()
	if not r.current.is_empty():
		r.cut()
	for q in r.history:
		m.comms.drop_radio(String(q[2]))
	r.history.clear()
	if m.story != null:
		m.story._queue.clear()


# =========================================================================================
# THE STATE SO FAR. A system hands over its own part and takes it in: one entry in PARTS (or PARTS_NOW) and its two functions.
# =========================================================================================


## Going in pieces, taken in over many frames: what only ever adds up (a BETA dead, a house down), so the order doesn't matter.
## _give_<name>() -> [pieces], _take_<name>(piece) -> true when it's all in.
const PARTS := ["props", "beta"]
## At one moment, in this order, with the "go": what changes back and forth. _give_<name>() -> anything sendable (null: nothing to
## say), _take_<name>(it).
const PARTS_NOW := ["clock", "army", "units", "cues", "formations", "strains", "defences", "supplies", "relief", "takeovers", "respawns", "lasers", "orders", "story", "events", "tally"]

## The mission's cues whose effect lasts: a joining pilot's machine runs them again (the radio's and the beat's own never).
const CUES_ALL := ["heavy_raise", "heavy_go", "line_marks", "relief"]  # each one that ran, in order
const CUES_LAST := ["fleet_fire", "fleet_aim", "fleet_forts", "charge_scale", "music", "music_out"]  # the last of each
const CORPSE_R := 1500.0  # bodies this near the flight are laid where they lie; the rest of the dead are just gone
const CORPSES_MAX := 1500
const CORPSES_PIECE := 250

var _log: Array = []  # (host) what brought something into the world since the launch, in order: ["ally", group, spec], ["cue", cue], ["strain", unit, net id]
var _wires := PackedInt32Array()  # (host) the power lines' torn spans (Landmarks.WIRE_BIT codes)
var _codes := {}  # (host) prop id -> how it broke (Props.net_code)
var _cuts: Array = []  # (host) the big blocks that lost their tops, likewise
var _broke0 := PackedByteArray()  # (host) what was down at the launch: a ruin on every machine
var _drops := {}  # (host) formation -> [where it was last put (BetaDrop), {id: its moved place in it}]


# --- the host's notes, taken as things happen (each caller asks for host_live first: nothing with the switch off) ---

func broke(id: int, dir: Vector3, shatter: bool) -> void:
	_codes[id] = Props.net_code(id, dir, shatter)


## A power line's span torn off its pylons (Landmarks.cut_wires).
func wires(code: int) -> void:
	_wires.append(code)


func cut(id: int, dir: Vector3) -> void:
	_cuts.append(Props.net_code(id, dir, true))


func allied(gi: int, spec: Dictionary) -> void:
	_log.append(["ally", gi, spec.duplicate(true)])


func cued(c: Array) -> void:
	if String(c[1]) in CUES_ALL or String(c[1]) in CUES_LAST:
		_log.append(["cue", [0.0] + c.slice(1).duplicate(true)])


func raised(i: int, net: int) -> void:
	_log.append(["strain", i, net])


func dropped(bi: int, p: Vector3, ids: PackedInt32Array, offs: PackedVector2Array) -> void:
	var e: Array = _drops.get(bi, [p, {}])
	e[0] = p
	for i in ids.size():
		e[1][ids[i]] = offs[i]
	_drops[bi] = e


# --- the package ---

func _package(_who: Dictionary) -> Array:
	var out := []
	for part in PARTS:
		for x in call("_give_" + part):
			out.append({"k": "bit", "p": part, "d": x})
	out.append({"k": "end"})
	return out


func _package_now() -> Dictionary:
	var out := {}
	for part in PARTS_NOW:
		var x = call("_give_" + part)
		if x != null:
			out[part] = x
	return out


## (joining) One piece, as far as this frame's time goes: true once it's done with.
func _take(e: Dictionary) -> bool:
	var part := str(e.get("p", ""))
	if not part in PARTS or not e.get("d") is Dictionary:
		return true
	return bool(call("_take_" + part, e["d"]))


func _take_now(d: Dictionary) -> void:
	for part in PARTS_NOW:
		if d.has(part):
			call("_take_" + part, d[part])


static func _dict(v) -> Dictionary:
	return v if v is Dictionary else {}


static func _list(v, most := 4096) -> Array:
	return (v as Array).slice(0, most) if v is Array else []


# --- props: every tree, pole and building down since the launch ---

func _give_props() -> Array:
	var ids := PackedInt32Array()
	if m.props != null:
		var b: PackedByteArray = m.props.broken
		var id := b.find(1)
		while id >= 0:
			if id >= _broke0.size() or _broke0[id] == 0:
				ids.append(int(_codes.get(id, Props.net_code(id, Vector3.BACK))))
			id = b.find(1, id + 1)
	ids.append_array(_wires)
	var out := []
	for i in range(0, ids.size(), PIECE_BYTES / 4):
		out.append({"c": ids.slice(i, i + PIECE_BYTES / 4)})
	if not _cuts.is_empty():
		out.append({"cut": PackedInt32Array(_cuts)})
	return out


func _take_props(d: Dictionary) -> bool:
	if m.props == null:
		return true
	if d.get("cut") is PackedInt32Array:
		for code in d["cut"]:
			var x := Props.net_decode(code)
			if m.props.wounds != null and int(x[0]) >= 0 and m.props.wounds.whole.has(int(x[0])):
				m.props.wounds.cut(int(x[0]), x[1])
	if not d.get("c") is PackedInt32Array:
		return true
	var c: PackedInt32Array = d["c"]
	var i := int(d.get("at", 0))
	var t0 := Time.get_ticks_usec()
	while i < c.size() and Time.get_ticks_usec() - t0 < TAKE_US:
		if c[i] & Landmarks.WIRE_BIT:
			if m.props.landmarks != null:
				m.props.landmarks.cut_wires(c[i], true)
			i += 1
			continue
		var x := Props.net_decode(c[i])
		m.props.break_silent(int(x[0]), x[1], bool(x[2]))
		i += 1
	d["at"] = i
	return i >= c.size()


# --- beta: who's dead ---

func _give_beta() -> Array:
	var sw = m.swarm
	var near: Array = []
	for c in sw.creatures:
		if not Swarm.balive(c) and Swarm.bdet(c) and not c.get("buried", false) and (int(c.get("mv", 0)) > 0 or int(c.get("mvd", 0)) > 0):
			var r: float = Vector2(Swarm.bpos(c).x - m.player.pos.x, Swarm.bpos(c).z - m.player.pos.z).length()
			if r < CORPSE_R:
				near.append([r, c])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var out := []
	for i in range(0, mini(near.size(), CORPSES_MAX), CORPSES_PIECE):
		var ids := PackedInt32Array()
		var at := PackedVector3Array()
		for e in near.slice(i, mini(i + CORPSES_PIECE, CORPSES_MAX)):
			ids.append(int(e[1]["id"]))
			at.append(Swarm.bpos(e[1]))
		out.append({"ids": ids, "at": at})
	out.append({"n": sw.creatures.size(), "live": (sw._alive as PackedByteArray).compress(FileAccess.COMPRESSION_ZSTD)})
	return out


func _take_beta(d: Dictionary) -> bool:
	var sw = m.swarm
	var ids := PackedInt32Array()
	var at := PackedVector3Array()
	var gone := false
	if d.get("ids") is PackedInt32Array and d.get("at") is PackedVector3Array:
		ids = d["ids"]
		at = d["at"]
	elif d.get("live") is PackedByteArray:
		var live := _alive_of(d)
		for id in live.size():
			if live[id] == 0 and sw._alive[id] != 0:
				ids.append(id)
		gone = true
		d.erase("live")
		d["ids"] = ids  # (the rest of it on the frames to come)
		d["at"] = at
		d["gone"] = true
	gone = gone or bool(d.get("gone", false))
	var i := int(d.get("i", 0))
	var t0 := Time.get_ticks_usec()
	var hush := _hush()
	while i < ids.size() and Time.get_ticks_usec() - t0 < TAKE_US:
		if ids[i] >= 0 and ids[i] < sw.creatures.size() and Swarm.balive(sw.creatures[ids[i]]):
			if gone:
				_vanish(sw.creatures[ids[i]])
			elif i < at.size() and at[i].is_finite():
				Swarm.set_bpos(sw.creatures[ids[i]], at[i])
				Swarm.set_bdet(sw.creatures[ids[i]], true)
				sw._die(sw.creatures[ids[i]], true)
		i += 1
	_unhush(hush)
	d["i"] = i
	return i >= ids.size()


func _alive_of(d: Dictionary) -> PackedByteArray:
	var n: int = m.swarm.creatures.size()
	if not d.get("live") is PackedByteArray or not d.get("n") is int or int(d["n"]) != n or n == 0:
		LogBatch.out("JOINRUN the host's BETA aren't mine: %s against %d" % [str(d.get("n")), n])
		return PackedByteArray()
	var live := (d["live"] as PackedByteArray).decompress(n, FileAccess.COMPRESSION_ZSTD)
	return live if live.size() == n else PackedByteArray()


## Dead long ago, nothing left of it to see (as Swarm.vaporise leaves one).
func _vanish(c: Dictionary) -> void:
	var sw = m.swarm
	var b: Dictionary = sw.blobs[Swarm.bblob(c)]
	var w: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else (b["pos"] as Vector3) + Swarm.boff(c)
	Swarm.set_balive(c, false)
	Swarm.set_bdet(c, true)
	Swarm.set_bpos(c, w)
	if c.has("swing"):
		(c["swing"]["mi"] as Node).queue_free()
		c.erase("swing")
		sw._pouncing.erase(c)
		sw._set_flag(c, Swarm.F_SWING, false)
	sw._hide(c)
	sw._puppet_remove(c)


## Nobody hears of these deaths: no kill counted, no blood (as Swarm.story_stow).
func _hush() -> Array:
	var conns: Array = m.swarm.killed.get_connections()
	for k in conns:
		m.swarm.killed.disconnect(k["callable"])
	var g = Game.gore
	Game.gore = null
	return [conns, g]


func _unhush(h: Array) -> void:
	Game.gore = h[1]
	for k in h[0]:
		m.swarm.killed.connect(k["callable"], k["flags"])


# --- formations: where each is and what it's doing, and the last word on who's alive ---

func _give_formations() -> Variant:
	var fl := PackedByteArray()
	var at := PackedFloat32Array()
	for b in m.swarm.blobs:
		fl.append((1 if b.get("asleep", false) else 0) + (2 if b.get("hidden", false) else 0) + (4 if b.get("gone", false) else 0) + (8 if b.get("lurk", false) else 0))
		at.append(b["pos"].x)
		at.append(b["pos"].z)
	var put := []  # (what has fallen or been moved by an event: on the ground where it was put, the rest below)
	for bi in _drops:
		put.append({"b": bi, "x": _drops[bi][0].x, "z": _drops[bi][0].z, "h": 0.0, "q": fl[bi] & 1 != 0, "ms": Net.clock_ms(), "n": PackedInt32Array(_drops[bi][1].keys()), "o": PackedVector2Array(_drops[bi][1].values())})
	return {"put": put, "f": fl, "at": at, "ms": Net.clock_ms(), "n": m.swarm.creatures.size(), "live": (m.swarm._alive as PackedByteArray).compress(FileAccess.COMPRESSION_ZSTD)}


func _take_formations(v) -> void:
	var d := _dict(v)
	var sw = m.swarm
	var fl: PackedByteArray = d["f"] if d.get("f") is PackedByteArray else PackedByteArray()
	var at: PackedFloat32Array = d["at"] if d.get("at") is PackedFloat32Array else PackedFloat32Array()
	for e in _list(d.get("put")):
		if BetaDrop.live != null and e is Dictionary and e.get("b") is int and e.get("q") is bool:
			BetaDrop.live.from_net({"b": e["b"], "x": _num(e.get("x")), "z": _num(e.get("z")), "h": 0.0, "q": e["q"], "ms": int(_num(e.get("ms"), 1.0e12)), "n": e.get("n"), "o": e.get("o")})
			BetaDrop.live._moved.erase(int(e["b"]))
	for i in mini(mini(sw.blobs.size(), fl.size()), at.size() / 2):
		var b: Dictionary = sw.blobs[i]
		if is_finite(at[i * 2]) and is_finite(at[i * 2 + 1]):
			b["pos"] = Vector3(at[i * 2], b["pos"].y, at[i * 2 + 1])
		if b.get("lurk", false) and not fl[i] & 8:
			sw.unlurk_blob(i)
		if b.get("asleep", false) and not fl[i] & 1:
			sw._client_wake(b)
		b["hidden"] = fl[i] & 2 != 0
		if fl[i] & 4:
			b["gone"] = true
			(b["node"] as Node3D).visible = false
	var live := _alive_of(d)
	var back := PackedInt32Array()
	var hush := _hush()
	for id in live.size():
		if live[id] == 0 and sw._alive[id] != 0:
			_vanish(sw.creatures[id])
		elif live[id] != 0 and sw._alive[id] == 0:
			back.append(id)
	_unhush(hush)
	if not back.is_empty() and d.get("ms") is int:
		sw.remote_revive(back, int(d["ms"]))


# --- clock, army, cues ---

func _give_clock() -> Variant:
	return m.mission_t


func _take_clock(v) -> void:
	m.mission_t = maxf(_num(v, 1.0e6), 0.0)


## The allied groups that came in after the launch: the same specs in the same order, so every unit has the host's number.
func _give_army() -> Variant:
	return _log.filter(func(e): return e[0] == "ally").map(func(e): return [e[1], e[2]])


## (Mine has made the mission's own by now, some of them over its first frames: what's missing is what comes after.)
func _take_army(v) -> void:
	var mine: int = Game.allies.groups.size() if Game.allies != null else 0
	for e in _list(v):
		if e is Array and e.size() == 2 and e[0] is int and e[1] is Dictionary and Game.allies != null and int(e[0]) >= mine:
			if Game.allies.groups.size() != int(e[0]):
				LogBatch.out("JOINRUN an allied group out of step: mine %d, the host's %d" % [Game.allies.groups.size(), int(e[0])])
			Game.allies.spawn_group(e[1])


## Where each allied vehicle is, and which are wrecks (Allies tells a guest the rest itself, all the time).
func _give_units() -> Variant:
	var al = Game.allies
	if al == null or al.vehicles.is_empty():
		return null
	var at := PackedVector3Array()
	var how := PackedFloat32Array()  # (its heading, and how long it's been a wreck: -1 it isn't)
	for u in al.vehicles:
		at.append(u.pos)
		how.append(u.yaw)
		how.append(-1.0 if u.alive else maxf(u.dead_t, 0.0))
	return [at, how]


func _take_units(v) -> void:
	var l := _list(v, 2)
	var al = Game.allies
	if al == null or l.size() != 2 or not l[0] is PackedVector3Array or not l[1] is PackedFloat32Array:
		return
	var bombs = Game.bombing
	Game.bombing = null  # (they blew up long ago)
	for i in mini(mini(al.vehicles.size(), l[0].size()), l[1].size() / 2):
		var u = al.vehicles[i]
		var p: Vector3 = l[0][i]
		var yaw: float = l[1][i * 2]
		var gone: float = l[1][i * 2 + 1]
		if not p.is_finite() or not is_finite(yaw) or not is_finite(gone):
			continue
		u.pos = p
		u.sim_pos = p
		u.yaw = yaw
		u.vel = Vector3.ZERO
		if u.snap_pos != Vector3.INF:
			u.snap_pos = Vector3(p.x, 0, p.z)
			u.snap_yaw = yaw
		u.hull_dirty = true
		if gone >= 0.0 and u.alive:
			al._destroy(u, "before I joined")
			u.dead_t = gone
			al._wreck_tint(u)
		else:
			al._place(u)
	Game.bombing = bombs


## What put something into the world, in order, then the last word of each that sets something.
func _give_cues() -> Variant:
	var last := {}
	var all := []
	for e in _log:
		if e[0] == "strain":
			all.append(e)
		elif e[0] == "cue":
			var what := String(e[1][1])
			if what in CUES_ALL:
				if what != "relief" and not all.has(e):
					all.append(e)
			else:
				last["music" if what == "music_out" else what] = e
	var ss = m.story.ss if m.story != null else null
	return {"all": all + last.values(), "later": ss._spawned_later.keys() if ss != null else []}


func _take_cues(v) -> void:
	var d := _dict(v)
	if m.story == null or m.story.ss == null:
		return
	for k in _list(d.get("later"), 64):
		m.story.ss._spawned_later[str(k)] = true
	for e in _list(d.get("all")):
		if not (e is Array) or e.size() < 2:
			continue
		if str(e[0]) == "strain" and e.size() == 3 and OpStrains.live != null and int(e[1]) >= 0 and int(e[1]) < OpStrains.live.units.size():
			OpStrains.live._raise(OpStrains.live.units[int(e[1])], int(e[2]), "was raised before I joined")
		elif str(e[0]) == "cue" and e[1] is Array and (e[1] as Array).size() >= 2 and (str(e[1][1]) in CUES_ALL or str(e[1][1]) in CUES_LAST):
			m.story._cue(e[1])


# --- strains: the Heavy Laser-class and Fort-class, each as hurt as it is ---

func _give_strains() -> Variant:
	var hl := []
	for h in HeavyLaser.all:
		hl.append([h.state == "dead", h.hp] if is_instance_valid(h) else null)
	var ft := []
	for f in FortClass.all:
		if is_instance_valid(f):
			ft.append([f.net_id, Vector3(f.pos.x, f.pos.z, f.yaw), Vector3(int(FortClass.ST_CODE.get(f.state, 0)) + (32 if f.dead else 0) + (64 if f.awake else 0) + (128 if f.submerged else 0), -1,
				f.severed), Array(f.knee_hp), f.marching])
	return {"h": hl, "f": ft} if not hl.is_empty() or not ft.is_empty() else null


func _take_strains(v) -> void:
	var d := _dict(v)
	var hl := _list(d.get("h"))
	for i in mini(hl.size(), HeavyLaser.all.size()):
		var h = HeavyLaser.all[i]
		if not is_instance_valid(h):
			continue
		if hl[i] == null:
			h.visible = false
		elif hl[i] is Array and hl[i].size() == 2:
			h.hp = _num(hl[i][1], 1.0e7)
			if bool(hl[i][0]) and h.state != "dead":
				h._go("dead")
	var seen := {}
	for e in _list(d.get("f")):
		if not (e is Array) or e.size() < 5 or not (e[1] is Vector3) or not (e[2] is Vector3) or not e[1].is_finite() or not e[2].is_finite():
			continue
		seen[int(e[0])] = true
		var f := FortClass.by_id(int(e[0]))
		if f == null:
			continue
		f._net_has = false  # (there at once, not eased over)
		f.marching = bool(e[4])
		f._net_apply(e[1], e[2])
		for i in mini(_list(e[3], 8).size(), f.knee_hp.size()):
			f.knee_hp[i] = _num(e[3][i], 1.0e7)
	for f in FortClass.all:
		if is_instance_valid(f) and not seen.has(f.net_id):
			f.visible = false  # (the host's is gone: its body cleared, or put out of sight)


# --- defences: the line's squads and guns ---

func _give_defences() -> Variant:
	var df = Game.defences
	if df == null:
		return null
	var out := []
	for u in df.units:
		if u.idx < 0:
			out.append([int(df.s_alive[-1 - u.idx]), int(df.s_state[-1 - u.idx])])
		else:
			out.append([int(df.g_alive[u.idx]), float(df.g_hp[u.idx])])
	return out


func _take_defences(v) -> void:
	var df = Game.defences
	var l := _list(v)
	if df == null or l.size() != df.units.size():
		return
	for i in l.size():
		var u = df.units[i]
		if not (l[i] is Array) or l[i].size() != 2:
			continue
		if u.idx < 0:
			df.ally_net_state(u, Defences.NET_ALIVE, clampi(int(l[i][0]), 0, 255))
			if int(l[i][0]) > 0:
				df.ally_net_state(u, Defences.NET_STATE, int(l[i][1]))
		elif int(l[i][0]) == 0:
			if df.g_alive[u.idx] != 0:
				df.ally_net_state(u, Defences.NET_DESTROYED, 1)
		else:
			df.g_hp[u.idx] = _num(l[i][1], 1.0e7)


# --- supplies: the containers (Resupply's own list) and the reloading frame ---

const POD_KEYS := ["i", "state", "fire_t", "b", "c", "T", "H", "w", "fail", "aim", "wild", "kind", "pos", "dmg", "load", "gear", "ready_t", "yaw"]

func _give_supplies() -> Variant:
	var rs = _rs()
	if rs == null:
		return null
	var pods := []
	for d in rs.drops:
		var e := {}
		if not d.is_empty():
			for k in POD_KEYS:
				if d.has(k):
					e[k] = d[k].duplicate(true) if d[k] is Dictionary or d[k] is Array else d[k]
		pods.append(e)
	if not rs.bays.is_empty():
		rs._send_bays.call_deferred()
	return {"pods": pods, "cv": rs.cv_state, "cvt": rs._cv_t, "fk": rs._frame_k, "fat": rs.frame_at if rs.frame_at.is_finite() else null, "fyaw": rs.frame_yaw}


func _rs():
	return m.story.rs if m.story != null else null


func _take_supplies(v) -> void:
	var d := _dict(v)
	var rs = _rs()
	if rs == null:
		return
	var pods := _list(d.get("pods"), 512)
	for i in pods.size():
		var e := _dict(pods[i])
		if not e.has_all(["state", "fire_t", "b", "c", "T", "H", "w", "fail", "aim", "wild", "kind", "pos", "dmg"]) or not (e["b"] is Vector3 and e["c"] is Vector3 and e["pos"] is Vector3 \
				and e["w"] is Vector2 and e["aim"] is Vector3) or not (e["b"].is_finite() and e["c"].is_finite() and e["pos"].is_finite()):
			continue
		var fresh: bool = i >= rs.drops.size() or rs.drops[i].is_empty()
		var b: Vector3 = e["b"]
		var c: Vector3 = e["c"]
		if fresh:
			rs._dr_spawn([[i, _num(e["fire_t"], 1.0e6) - m.mission_t, b.x, b.y, b.z, c.x, c.y, c.z, maxf(_num(e["T"]), 0.1), _num(e["H"]), e["w"].x, e["w"].y, int(e["fail"]), e["aim"].x, e["aim"].z, bool(e["wild"]), str(e["kind"])]])
			rs._salvo = []
		var p: Dictionary = rs.drops[i]
		var st := str(e["state"])
		for k in ["pos", "dmg", "yaw", "ready_t", "gear"]:
			if e.has(k):
				p[k] = e[k]
			elif k in ["ready_t", "gear"]:
				p.erase(k)
		if e.get("load") is Dictionary:
			p["load"] = e["load"]
		if st in ["landed", "open", "empty"]:
			p["state"] = st
			if fresh:
				p["turn"] = 1.0
				p["leg_k"] = 0.99
				rs._dr_node(p)
				for part in ["booster", "bflame"]:
					if p["parts"].get(part) is Node3D:
						(p["parts"][part] as Node3D).visible = false
			if st != "landed":
				p["open_on"] = true
		elif st == "burned":
			p["state"] = st
		elif st != "queued" and fresh:
			p["state"] = "queued"  # (still in the air: its own clock flies it from here, and the host says where it lands)
	var cv := str(d.get("cv", "idle"))
	if cv != rs.cv_state and cv in ["rolling", "deploying", "open", "packing", "gone", "lost"]:
		if d.get("fat") is Vector3 and d["fat"].is_finite() and cv in ["deploying", "open", "packing"]:
			rs.frame_at = d["fat"]
			rs.frame_yaw = _num(d.get("fyaw"), 100.0)
			rs._build_frame()
		rs.cv_state = cv
		rs._cv_t = _num(d.get("cvt"), 1.0e6)
		rs._frame_k = clampf(_num(d.get("fk")), 0.0, 1.0)


# --- relief: the flight CP sent for ---

const RELIEF_KEYS := ["t", "eta", "phase", "_delay", "_delay_at", "_said30", "_said_short", "on_station", "done", "_seen_hold"]

func _give_relief() -> Variant:
	var ss = m.story.ss if m.story != null else null
	if ss == null or ss.relief == null or not is_instance_valid(ss.relief):
		return null
	var d := {}
	for k in RELIEF_KEYS:
		d[k] = ss.relief.get(k)
	for e in _log:
		if e[0] == "cue" and String(e[1][1]) == "relief":
			d["cue"] = e[1]
			break
	return d


func _take_relief(v) -> void:
	var d := _dict(v)
	var ss = m.story.ss if m.story != null else null
	if ss == null or not d.get("cue") is Array or (d["cue"] as Array).size() < 3 or str(d["cue"][1]) != "relief":
		return
	ss.cue(d["cue"])
	var r = ss.relief
	if r == null:
		return
	if str(d.get("phase", "")) in ["inbound", "station"]:
		r._spawn()  # (its machines, for their states to fly)
	for k in RELIEF_KEYS:
		if typeof(d.get(k)) == typeof(r.get(k)):
			r.set(k, d[k])


# --- takeovers, respawns ---

func _give_takeovers() -> Variant:
	return OpTakeover.live.taken.duplicate() if OpTakeover.live != null and not OpTakeover.live.taken.is_empty() else null


func _take_takeovers(v) -> void:
	var o := OpTakeover.live
	if o == null:
		return
	var d := _dict(v)
	for a in d:
		if not (a is int and d[a] is int) or o.taken.has(a):
			continue
		o.taken[a] = d[a]
		o.n_taken += 1
		if OpFlights.live != null:
			OpFlights.live.taken[a] = d[a]
		var w = o._machine(a)
		if w != null:
			(w as Node3D).visible = false
			w.process_mode = Node.PROCESS_MODE_DISABLED
			Game.wing.erase(w)


func _give_respawns() -> Variant:
	var o := OpRespawn.live
	if o == null:
		return null
	return {"left": o.left.duplicate(), "lost": o.fcps.map(func(f): return bool(f.get("lost", false))), "gone": o.fcps.map(func(f): return float(f.get("gone", 0.0)))}


func _take_respawns(v) -> void:
	var o := OpRespawn.live
	var d := _dict(v)
	if o == null:
		return
	var left := _dict(d.get("left"))
	for s in left:
		if s is int and left[s] is int and s != Net.my_slot:
			o.left[s] = left[s]
	var lost := _list(d.get("lost"), 64)
	var gone := _list(d.get("gone"), 64)
	for i in mini(mini(lost.size(), gone.size()), o.fcps.size()):
		o.fcps[i]["gone"] = _num(gone[i])
		if bool(lost[i]):
			o.fcps[i]["lost"] = true
			(o.fcps[i]["lamp"] as StandardMaterial3D).albedo_color = Color(1.0, 0.12, 0.08)


# --- lasers: the groups found so far; orders: the flight's weapons ---

func _give_lasers() -> Variant:
	return {"known": m.story == null or m.story._laser_known, "c": m.lasers._confirmed.duplicate(), "r": m.lasers._revealed.duplicate(), "f": m.lasers._fired_at.duplicate()}


func _take_lasers(v) -> void:
	var d := _dict(v)
	if m.story != null:
		m.story._laser_known = bool(d.get("known", true))
	m.lasers.confirm_all = bool(d.get("known", true))
	for k in [["c", m.lasers._confirmed], ["r", m.lasers._revealed], ["f", m.lasers._fired_at]]:
		var x := _dict(d.get(k[0]))
		for bi in x:
			if bi is int and bi >= 0 and bi < m.swarm.blobs.size() and (x[bi] is String or x[bi] is float):
				(k[1] as Dictionary)[bi] = x[bi]


func _give_orders() -> Variant:
	return WeaponsOrder.hold if WeaponsOrder.in_play else null


func _take_orders(v) -> void:
	WeaponsOrder.set_order(bool(v), false, "", true)


# --- story: the beat and its clock, the marks and words on the HUD ---

const STORY_KEYS := ["beat_t", "_cue_i", "_wait_t", "_quiet_t", "_exit_why", "_plan_cue"]
const SS_KEYS := ["hunt_done", "op_result", "aborted", "end_mark", "supply_watch", "recalled"]

func _give_story() -> Variant:
	var st = m.story
	if st == null:
		return null
	var d := {"id": String(st.beat.get("id", "")), "done": st.cue_done.duplicate(true), "seen": st.beats_seen.duplicate(), "since": st.radio.t - st._beat_radio_t, "mark": st.op_mark.duplicate(true),
		"obj": [st.hud.objective, st.hud.objective_key, st.hud.objective_note], "lead": [st.lead.pos, st.lead.yaw, st.lead.noe, st.lead.agl], "facts": Game.sortie_revealed.duplicate()}
	for k in STORY_KEYS:
		d[k] = st.get(k)
	if st.ss != null:
		for k in SS_KEYS:
			d[k] = st.ss.get(k)
	return d


func _take_story(v) -> void:
	var d := _dict(v)
	var st = m.story
	var id := str(d.get("id", ""))
	if st == null or not st.beats.has(id):
		return
	Game.sortie_revealed.clear()
	for t in _list(d.get("facts"), 64):
		Game.sortie_revealed.append(str(t).left(200))
	if st.ss != null:
		for k in SS_KEYS:
			if typeof(d.get(k)) == typeof(st.ss.get(k)):
				st.ss.set(k, d[k])
	var l := _list(d.get("lead"), 4)
	if l.size() == 4 and l[0] is Vector3 and l[0].is_finite():
		st.lead.pos = l[0]
		st.lead.yaw = _num(l[1], 100.0)
		st.lead.noe = bool(l[2])
		st.lead.agl = _num(l[3])
		st.nav.alt = st.lead.agl
	st.beat = {}  # (nothing of the first beat's is carried over: its cues ran long ago)
	st._enter(id)
	for k in STORY_KEYS:
		if d.has(k) and (typeof(d[k]) == typeof(st.get(k)) or k == "_plan_cue" and (d[k] == null or d[k] is bool)):
			st.set(k, d[k])
	st._cue_i = clampi(st._cue_i, 0, (st.beat.get("cues", []) as Array).size())
	st._beat_radio_t = st.radio.t - maxf(_num(d.get("since"), 1.0e6), 0.0)
	if typeof(d.get("done")) == typeof(st.cue_done):
		st.cue_done = d["done"]
	var seen := _dict(d.get("seen"))
	for b in seen:
		st.beats_seen[str(b)] = _num(seen[b], 1.0e6)
	st.set_op_mark(_dict(d.get("mark")))
	var o := _list(d.get("obj"), 3)
	if o.size() == 3:
		st.hud.objective = str(o[0])
		st.hud.objective_key = str(o[1])
		st.hud.objective_note = str(o[2])
	if st.ss != null and st.ss.hunt_done and st.ss.ceil_holo_ref() != null:
		st.ss.ceil_holo_ref().open_sky()


# --- events: a mission maker's, which have fired and when (they run on every machine: none of them runs again) ---

const EVENT_KEYS := ["fired", "_since", "_last", "_reached", "_tries", "_ended", "_words", "_board"]

func _give_events() -> Variant:
	if m.story == null or m.story.events == null:
		return null
	var d := {}
	for k in EVENT_KEYS:
		var x = m.story.events.get(k)
		d[k] = x.duplicate(true) if x is Dictionary or x is Array else x
	if m.story.events.objs != null:
		d["objs"] = m.story.events.objs.give()
	return d


func _take_events(v) -> void:
	var d := _dict(v)
	if m.story == null or m.story.events == null:
		return
	for k in EVENT_KEYS:
		if typeof(d.get(k)) == typeof(m.story.events.get(k)):
			m.story.events.set(k, d[k])
	if m.story.events.objs != null:
		m.story.events.objs.take(d.get("objs"))


# --- tally: the flight's kills ---

func _give_tally() -> Variant:
	return [int(m.kills), int(m.hud.kills)]


func _take_tally(v) -> void:
	var l := _list(v, 2)
	if l.size() == 2:
		m.kills = maxi(int(_num(l[0], 1.0e7)), 0)
		m.hud.kills = maxi(int(_num(l[1], 1.0e7)), 0)


# --- tests (--joinlog): what this machine has, every 5 s of the mission's clock; tools/join_test.py sets the machines' side by side ---

static var _logs := "--joinlog" in OS.get_cmdline_user_args()
var _placed := 0
var _logged := -1

## (host, --join-refusals) What refusal() says with each thing in the way, one after another; nothing's left changed.
func _log_refusals() -> void:
	var s = m.story.ss
	LogBatch.out("JOINREFUSAL free: %s" % refusal("test"))
	_on_way = {"id": 0}
	LogBatch.out("JOINREFUSAL one on the way: %s" % refusal("test"))
	_on_way = {}
	_last["test"] = _now() - 30.0
	LogBatch.out("JOINREFUSAL just joined: %s" % refusal("test"))
	_last.erase("test")
	var ai := _ai0
	_ai0 = {1: true, 2: true, 3: true, 4: true}
	LogBatch.out("JOINREFUSAL a full wing: %s (%d places)" % [refusal("test"), free_slots().size()])
	_ai0 = ai
	var was: int = s.op_result
	s.op_result = 1
	LogBatch.out("JOINREFUSAL won: %s; the list says joinable: %s" % [refusal("test"), open()])
	s.op_result = was


## (host, --join-mess) A long fight's worth of loss at 15 s: BETA wiped out in two places, 1 in 3 of what's awake dead where it stands,
## thousands of props down, every other squad and gun gone.
func _make_mess() -> void:
	var sw = m.swarm
	for i in range(0, sw.blobs.size(), 3):
		sw.vaporise(sw.blobs[i]["pos"], 120.0)
	var n := 0
	for c in sw.creatures:
		if Swarm.balive(c) and Swarm.bdet(c):
			n += 1
			if n % 3 == 0:
				sw._die(c, true)
	if m.props != null:
		for id in range(0, m.props.broken.size(), 11):
			m.props.break_prop(id, Vector3(sin(id), 0, cos(id)), 0.0, id % 2 == 0)
	var df = Game.defences
	if df != null:
		for i in range(0, df.units.size(), 2):
			var u = df.units[i]
			df.ally_net_state(u, Defences.NET_ALIVE if u.idx < 0 else Defences.NET_DESTROYED, 0 if u.idx < 0 else 1)
	LogBatch.out("JOINRUN %.1f the test's mess is made" % m.mission_t)


## Where every human's machine is here, 4 times a second by the PC's own clock (the machines' mission clocks run a few seconds apart).
func _log_places() -> void:
	var now := Time.get_unix_time_from_system()
	if int(now * 4.0) == _placed or (guest_live == self and not inside):
		return
	_placed = int(now * 4.0)
	var d := {int(m.player.slot): [snappedf(m.player.pos.x, 0.1), snappedf(m.player.pos.z, 0.1)]}
	for s in m.remotes:
		if Net.is_human(int(s)) and is_instance_valid(m.remotes[s]):
			d[int(s)] = [snappedf(m.remotes[s].pos.x, 0.1), snappedf(m.remotes[s].pos.z, 0.1)]
	LogBatch.out("JOINPOS %.3f %d %s" % [now, int(m.player.slot), JSON.stringify(d)])


func _log_state() -> void:
	if not _logs or (guest_live == self and not inside) or int(m.mission_t) / 5 == _logged:
		return
	_logged = int(m.mission_t) / 5
	if _logged == 4 and host_live == self and "--join-refusals" in OS.get_cmdline_user_args():
		_log_refusals()
	if _logged == 3 and host_live == self and "--join-mess" in OS.get_cmdline_user_args():
		_make_mess()
	var alive := []
	for b in m.swarm.blobs:
		alive.append(0)
	for c in m.swarm.creatures:
		if Swarm.balive(c):
			alive[Swarm.bblob(c)] += 1
	var down := []
	if m.props != null:
		for id in m.props.broken.size():
			if m.props.broken[id] != 0:
				down.append(id)
	var st = m.story
	var df = Game.defences
	var pilots := {int(m.player.slot): [roundi(m.player.pos.x), roundi(m.player.pos.z), Livery.pack(m.player_model.livery), m.player_model.style]}
	for s in m.remotes:
		var r = m.remotes[s]
		if Net.is_human(int(s)) and is_instance_valid(r):
			pilots[int(s)] = [roundi(r.pos.x), roundi(r.pos.z), Livery.pack(r.model.livery), r.model.style]
	var d := {"pilots": pilots, "group": Net.sortie_group.duplicate(), "legs": FortClass.all.map(func(f): return [f.net_id, f.severed, f.dead, roundi(f.pos.x), roundi(f.pos.z)] if is_instance_valid(f) else []),
		"trucks": Game.allies.groups.map(func(g): return (g["units"] as Array).filter(func(u): return u.alive).map(func(u): return [roundi(u.pos.x), roundi(u.pos.z)])) if Game.allies != null and Game.allies.groups.size() < 12 else [],
		"t": _logged * 5, "blobs": alive, "down": down, "beat": String(st.beat.get("id", "")), "beat_t": snappedf(st.beat_t, 0.1), "mark": str(st.op_mark.get("at", "")),
		"fired": st.events.fired.keys() if st.events != null else [], "pods": st.rs.drops.map(func(x): return String(x.get("state", "-"))) if st.rs != null else [],
		"squads": Array(df.s_alive) if df != null else [], "guns": Array(df.g_alive) if df != null else [],
		"allies": Game.allies.groups.map(func(g): return (g["units"] as Array).filter(func(u): return u.alive).size()) if Game.allies != null else [],
		"heavy": HeavyLaser.all.map(func(h): return is_instance_valid(h) and h.state != "dead"), "forts": FortClass.all.filter(func(f): return is_instance_valid(f) and not f.dead).size(),
		"kills": m.kills, "wing": Game.wing.map(func(w): return int(w.slot)), "me": [int(m.player.slot), roundi(m.player.pos.x), roundi(m.player.pos.z), m.player.phase, m.player.alive]}
	LogBatch.out("JOINSTATE " + JSON.stringify(d))
