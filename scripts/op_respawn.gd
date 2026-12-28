class_name OpRespawn
extends Node3D
## ARCADE RESPAWNS for GAME OPERATIONS (list item 37: Yuba's "Respawn mode and in mission gear change", the Developer 2026-12-20:
## arcade-style modes in the MISSION BUILDER with mid-mission respawn; "RESPAWN = A GENERIC PILOT": the same pilot back "would be
## muddy, player assumes control of a generic pilot if they respawn").
##
## The operation's "respawns" change (scripts/custom_missions/variant.gd: CHANGE ORDERS > RESPAWNS, OFF / 3 / 5 / 10 / UNLIMITED,
## each human pilot's own count) compiles into the mission's "respawns"; Story.setup makes one of these on every machine then.
## Missions without it, and every story sortie, are as they were: a lost pilot spectates (scripts/spectate.gd).
##
## THE LOSS: a human's machine destroyed or its pilot killed (PilotMech.died), or the pilot ejected (the pod out: phase "pod").
## The death stays a death in that sortie's story (the wing's grief, SIGNAL LOST, CP's call); an operation is off the record
## (main_debrief: no save changes), so nobody's pilot is lost for good. With respawns left, WAIT s later a fresh TSF (the pilot's
## hangar fit) takes the field, flown by a RESERVE PILOT made by PilotGen (a pool face; a player voice of their gender, so the
## pilot's own lines have takes), in the same slot under the same callsign (the radio's addresses and the wing's calls stand).
## Pilots.persona carries the reserve for the rest of the sortie (the HUD's name and portrait, the radio's ME voice, the figure
## on foot); main._exit_tree clears it: the player's own pilot is back for the next mission. Meanwhile the lost pilot spectates
## (Spectate: sooner than after a death for good, SPECTATE_AFTER, and solo too: the living wing).
## WHERE: the FORWARD COMMAND POST or bare RESPAWN POINT (the mission's "respawn_points", 2026-12-21) nearest where they fell
## (an operation's placed "fcp" units, the mission's "fcp" list:
## scripts/custom_missions/placements.gd), else the flight's start: where that pilot first stood on open ground this sortie
## (a carrier's deck, a hangar's tubes: the ground it came out onto), else the start spot.
## THE FCP CAN BE LOST (the Developer 2026-12-22, "Build all three": "Let FOB be a lose condition"): its command bunker is a Defences
## position of the same name (placements.gd), hunted and hit by the BETA like any other. Every machine reads its health there
## (_posts_tick): the pilots are told it's under attack and lost, and a lost post refits nobody and nobody comes out of it. It
## ends the mission only where an event says so ("post:op_<id>": StoryEvents). With an FCP this is made without respawns too.
## THE FCP: a one-bay RELOADING FRAME (Resupply's meshes) and its marker. Standing still in its bay FCP_SERVICE_S s: a fresh
## machine where you stand (repaired, rearmed, refuelled: the simulator's refit, MainCore.restore_mech). [gear_shield] there
## opens the hangar's LOADOUT screen (LoadoutEditor: solo, the game pauses); the new fit is saved to your pilot's hangar and is
## on the machine as the screen closes. Every machine services its own pilot; the AI wing uses the mission's own resupply.
## A FARP (the MISSION BUILDER's, players' Discord 2026-12-23: "FARP can actual work as Forward Arming and Refueling Point"; the
## Developer: "for mission builder"): an entry of the same "fcp" list with "farp": true: the same frame, refit and LOADOUT, with
## a fuel bowser and an ammunition truck by it and an ammunition dump for the BETA to destroy (placements.gd). No respawned
## pilot comes out of it. "service": false: it only stands there, as the FARPs on the game's own maps do.
## MULTIPLAYER (docs/architecture/NET_RULES.md): the host decides. It sees each human's loss (its own pilot's died signal;
## Net.pilot_died for a guest, sender-checked; the pod in a guest's state), keeps each slot's count, picks the place and the
## reserve and tells every machine: sortie events, host -> all, "rsp_due" {s, left, in} and "rsp" {s, x, z, yaw, r: the
## reserve, left}. The owner's game puts its pilot in the new machine; every other game rebuilds that slot's RemotePilot (a
## fresh model, its playback cleared: once that pilot's state says alive again, so a late packet from the wreck can't wreck the
## new one) and draws its figure with the reserve's look (Net.looks, put back at the end). A refit at an FCP: the host's own
## goes out as "rsp" {s, fix, tsf}; a guest's as "opfix" {tsf} (guest -> host: the slot from the sender, near an FCP, alive),
## which the host checks and sends on as "rsp" {s, fix, tsf}: the others rebuild that machine in its new fit.
##
## Cost: nothing per BETA; a few checks a frame; the FCP is one frame mesh and a marker.
## TEST: RESPAWN log lines (always: losses, counts, each respawn's place, slot, callsign and reserve, each refit);
## --rsp-test=N: kill the local pilot N times (RSP_TEST_FIRST s into the mission, then RSP_TEST_GAP s after each respawn); --rsp-wait=S: the wait;
## --rsp-shot=<png>: a windowed run's picture of the countdown 6 s into the first wait (spectating), then quit; --rsp-fcp-test: 2 s after the
## first respawn, the FCP's refit, then its LOADOUT screen opened and closed on another hand gun (the cockpit's arms rebuilt).

const Meshes := preload("res://scripts/resupply_meshes.gd")
const AllyMeshes := preload("res://scripts/ally_meshes.gd")
const Ops := preload("res://scripts/custom_missions/variant.gd")
const Placements := preload("res://scripts/custom_missions/placements.gd")

const WAIT := 10.0  # s from the loss to the new machine
const SPECTATE_AFTER := 4.5  # s after the loss: spectating starts (Spectate.START_AFTER for a death for good)
const UNLIMITED := -1
const FCP_BAY_R := 9.0  # m from the bay's stand mark: in the bay (Resupply.BAY_R)
const FCP_OUT := 14.0  # m: past this you've left it (a refit only once a visit)
const FCP_STILL := 4.0  # m/s
const FCP_SERVICE_S := 6.0
const FCP_MARK_R := 1500.0  # m: the bay's marker shows inside this
const FCP_NEAR := 60.0  # m: a guest's refit is taken this near an FCP (the host's check)
const SITE_R := 12.0  # m round the bay with no building in it (_clear_site)
const SITE_BACK_R := 8.0  # m round its bunker
const SPAWN_GAP := 14.0  # m between slots spawned at one place
const RSP_TEST_GAP := 6.0
const RSP_TEST_FIRST := 20.0  # s into the mission: the first --rsp-test kill (the launch done)
const AMBER := Color(1.0, 0.68, 0.2)
const CYAN := Color(0.45, 0.85, 1.0)
const RED := Color(1.0, 0.3, 0.25)

static var live: OpRespawn = null

var m  # main
var per := 0  # each pilot's respawns (UNLIMITED)
var left := {}  # slot -> respawns left (the host's count; a guest's own as the host said)
var due := {}  # (host) slot -> the mission time its new machine is due
var _back := {}  # (every machine) slot -> true: lost with a respawn granted, till that pilot is in its new machine
var _fell := {}  # (host) slot -> where it was lost
var _await := {}  # (not the owner) slot -> true: rebuild its RemotePilot once its state says alive
var _field := {}  # (host) slot -> [Vector3, yaw]: where that pilot first stood on open ground
var _phase := {}  # (host) slot -> its phase last frame (the pod out)
var _looks0 := {}  # slot -> Net.looks as it was before a reserve wore it
var _my_cs := ""
var my_due := -1.0  # (every machine) when my own new machine is due, mission time; -1 none
var my_left := -2  # my respawns left as last heard
var _none_t := -1.0  # "NO RESPAWNS LEFT" shown till then
var _k := 0  # reserves made (the generator's index)
var _seed := 0
var _taken := {}  # reserve callsigns / portraits / voices handed out this sortie
var fcps: Array = []  # [{at: Vector3 (the bay's stand mark), yaw}]
var points: Array = []  # RESPAWN POINTS (an operation's "respawn_points": bare, no frame): [{at: Vector3, yaw}]
var _mat: StandardMaterial3D
var _truck_mat: ShaderMaterial
var _marker: WaypointMarker
var _bay_t := 0.0
var _bay_done := false
var _bay_said := false
var _editor: LoadoutEditor
var _ed_fit := ""
var _ed_guns: Array = []
var _paused_by_me := false
var _box: Control
var _big: Label
var _sub: Label
var _hint: Label
var _test_n := 0
var _test_t := -1.0
var _wait := WAIT
var _shot := ""
var _fcp_test := false
var _fix_t := {}  # (host) slot -> when its last refit was taken
var losses := 0
var respawned := 0


## Is this mission flown with respawns? (A game operation's "respawns", not off.)
## (TAKEOVER, list item 8: an operation with it has one too, respawns or not: OpTakeover puts its taker in a fresh machine here)
## A FORWARD COMMAND POST too: it stands and refits with respawns off (the Developer 2026-12-22, "a command post you can lose").
const OpTunnels = preload("res://scripts/op_tunnels.gd")


static func wanted(mission: Dictionary) -> bool:
	var n = mission.get("respawns", 0)
	var post: bool = mission.get("fcp") is Array and not (mission["fcp"] as Array).is_empty()
	return (((n is int or n is float) and int(n) != 0) or post or OpTakeover.wanted(mission)) and (Ops.flying(mission) or mission.has("game_operation"))


## (host) A pilot's new machine is on its way: the sortie isn't over with every human down (Story.update).
## (_back, not due: a guest's new machine is given out before its own state says it's flying)
static func holds() -> bool:
	return live != null and is_instance_valid(live) and Net.is_host() and not live._back.is_empty()


## (every machine) Is this human pilot down but coming back? They don't count as lost then (StoryEvents: the flight lost).
static func coming(slot: int) -> bool:
	if live == null or not is_instance_valid(live) or live.per == 0:
		return false
	if live._back.has(slot):
		return true
	# (a pilot's state can say dead a moment before the word of its loss does: the respawns it has left say it)
	var w = live._machine(slot)
	return w != null and not bool(w.alive) and (slot == Net.my_slot or Net.is_human(slot)) and int(live.left.get(slot, live.per)) != 0


## A respawn's coming for this machine's own pilot (Spectate: sooner, and solo too; Story: the sortie goes on).
static func mine_coming() -> bool:
	if live == null or not is_instance_valid(live):
		return false
	if live.my_due >= 0.0:
		return true
	if OpTakeover.mine_possible():
		return true  # (TAKEOVER, list item 8: a machine of ours to take over: the operation goes on for me too)
	# (a guest just lost: the host's word on it is on its way, unless it's already said none are left)
	return not Net.is_host() and not live.m.player.alive and live._none_t < 0.0 and live.my_left != 0 and live.per != 0


func setup(main, mission: Dictionary) -> void:
	m = main
	live = self
	name = "OpRespawn"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	per = int(mission.get("respawns", 0))
	if per != UNLIMITED:
		per = clampi(per, 0, Ops.RESPAWNS_MAX)
	_seed = int((mission.get("sortie_roll", {}) as Dictionary).get("seed", 0)) if mission.get("sortie_roll") is Dictionary else 0
	_my_cs = Pilots.flying_callsign()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rsp-test="):
			_test_n = int(a.substr(11))
			_test_t = RSP_TEST_FIRST
		elif a.begins_with("--rsp-wait="):
			_wait = clampf(float(a.substr(11)), 1.0, 60.0)
		elif a.begins_with("--rsp-shot="):
			_shot = a.substr(11)
		elif a == "--rsp-fcp-test":
			_fcp_test = true
	for d in mission.get("fcp", []):
		if d is Dictionary and d.get("at") is Array and (d["at"] as Array).size() >= 2:
			var x := float(d["at"][0])
			var z := float(d["at"][1])
			if is_finite(x) and is_finite(z):
				var fc := float(d.get("face", 0.0)) if (d.get("face") is float or d.get("face") is int) else 0.0
				fcps.append({"at": Vector3(x, Terrain.height(x, z), z), "yaw": -deg_to_rad(fc), "id": "op_" + String(d.get("id", "")),
					"farp": str(d.get("farp", false)) == "true", "service": str(d.get("service", true)) != "false"})  # (a Godot yaw: "face" is the map's, 0 north, 90 east)
	for d in mission.get("respawn_points", []):
		if d is Dictionary and d.get("at") is Array and (d["at"] as Array).size() >= 2:
			var x := float(d["at"][0])
			var z := float(d["at"][1])
			if is_finite(x) and is_finite(z):
				var fc := float(d.get("face", 0.0)) if (d.get("face") is float or d.get("face") is int) else 0.0
				points.append({"at": Vector3(x, Terrain.height(x, z), z), "yaw": -deg_to_rad(fc)})
	for f in fcps:
		_build_fcp(f)
	_mark_posts()
	_build_box()
	m.player.died.connect(_on_my_died)
	Net.sortie_ev.connect(_on_ev)
	if Net.is_host():
		Net.pilot_died.connect(_on_net_died)
	LogBatch.out("RESPAWN setup: %s each, %d forward command post%s%s, %d respawn point%s%s, the wait %.0f s" % ["UNLIMITED" if per == UNLIMITED else str(per),
		fcps.size(), "" if fcps.size() == 1 else "s", (" at " + ", ".join(fcps.map(func(f): return "(%.0f, %.0f)" % [f["at"].x, f["at"].z]))) if not fcps.is_empty() else "",
		points.size(), "" if points.size() == 1 else "s", (" at " + ", ".join(points.map(func(f): return "(%.0f, %.0f)" % [f["at"].x, f["at"].z]))) if not points.is_empty() else "",
		_wait])


func _exit_tree() -> void:
	if live == self:
		live = null
	for s in _looks0:
		if _looks0[s] == null:
			Net.looks.erase(s)
		else:
			Net.looks[s] = _looks0[s]  # (the lounge's own look back for that player)
	if _paused_by_me and is_inside_tree():
		get_tree().paused = false


# =========================================================================================
# The loss (the host decides)
# =========================================================================================

func _on_my_died(cause: String) -> void:
	if Net.is_host():
		_lost(Net.my_slot, cause)


func _on_net_died(slot: int, cause: String) -> void:
	if Net.is_host() and slot != Net.my_slot and Net.is_human(slot):
		_lost(slot, String(cause))


func _lost(slot: int, cause: String) -> void:
	if due.has(slot) or not m.hud.results.is_empty():
		return  # (ejected, then the pod lost too: one loss)
	if per == 0:
		return  # (no respawns at all: an operation with TAKEOVER alone; nothing to count or say)
	losses += 1
	var w = _machine(slot)
	_fell[slot] = w.pos if w != null else m.player.pos
	var n: int = int(left.get(slot, per))
	if n == 0:
		LogBatch.out("RESPAWN %.1f slot %d lost (%s): no respawns left" % [m.mission_t, slot, cause])
		_send({"k": "due", "s": slot, "left": 0, "in": -1.0})
		_due_in(slot, 0, -1.0)
		return
	if n > 0:
		n -= 1
	left[slot] = n
	due[slot] = m.mission_t + _wait
	LogBatch.out("RESPAWN %.1f slot %d lost (%s) at (%.0f, %.0f): a reserve pilot in %.0f s, %s left after it" % [m.mission_t, slot, cause,
		_fell[slot].x, _fell[slot].z, _wait, "unlimited" if n == UNLIMITED else str(n)])
	_send({"k": "due", "s": slot, "left": n, "in": _wait})
	_due_in(slot, n, _wait)


## The countdown (every machine: its own pilot's HUD; others a toast).
func _due_in(slot: int, n: int, secs: float) -> void:
	left[slot] = n
	if secs < 0.0:
		_back.erase(slot)
	else:
		_back[slot] = true
	if slot == Net.my_slot:
		my_left = n
		if secs < 0.0:
			my_due = -1.0
			_none_t = m.mission_t + 8.0
		else:
			my_due = m.mission_t + secs


# =========================================================================================
# The tick
# =========================================================================================

func _process(dt: float) -> void:
	if m == null or not is_instance_valid(m) or m.player == null:
		return
	var p: PilotMech = m.player
	if Net.is_host():
		_host_tick()
	for s in _back.keys():
		if int(s) != Net.my_slot and not (m.remotes.has(s) and Net.is_human(int(s))):
			_back.erase(s)  # (that pilot left the sortie)
	for s in _await.keys():
		var rp = m.remotes.get(s)
		if not is_instance_valid(rp):
			_await.erase(s)
		elif rp.alive and String(rp.phase) == "mech":  # (in its new machine: an ejected pilot's pod kept it alive)
			_await.erase(s)
			_back.erase(s)
			_rebuild_remote(int(s))
	_fcp_tick(dt, p)
	_test_tick(dt, p)
	_box_tick()


func _host_tick() -> void:
	var p: PilotMech = m.player
	# The pod out (an ejection): a loss too.
	for s in _humans():
		var w = _machine(s)
		if w == null:
			continue
		var ph := String(w.phase)
		if ph == "pod" and String(_phase.get(s, "mech")) == "mech" and bool(w.alive):
			_lost(s, "EJECTED")
		_phase[s] = ph
		if not _field.has(s) and _on_open_ground(w):
			_field[s] = [Vector3(w.pos.x, 0.0, w.pos.z), float(w.yaw)]
			LogBatch.out("RESPAWN field spot slot %d: (%.0f, %.0f) at %.1f s" % [s, w.pos.x, w.pos.z, m.mission_t])
	for s in due.keys():
		if m.mission_t < float(due[s]):
			continue
		due.erase(s)
		if not m.hud.results.is_empty() or (s != Net.my_slot and not (m.remotes.has(s) and Net.is_human(int(s)))):
			continue  # (the sortie's over, or that pilot left it)
		_respawn_slot(int(s))
	if not p.alive and due.is_empty() and my_due >= 0.0:
		my_due = -1.0


## Every human slot flying this sortie (this machine's own first).
func _humans() -> Array:
	var out := [Net.my_slot]
	for s in m.remotes:
		if int(s) != Net.my_slot and Net.is_human(int(s)):
			out.append(int(s))
	return out


func _machine(slot: int):
	if slot == Net.my_slot:
		return m.player
	var rp = m.remotes.get(slot)
	return rp if is_instance_valid(rp) else null


## In the machine, on its legs on natural ground (not a deck, a gallery, a tunnel), the launch done: a place to come back to.
func _on_open_ground(w) -> bool:
	if not bool(w.alive) or String(w.phase) != "mech" or m.mission_t < 2.0 or float(w.agl) > 2.5 or Terrain.interior != null:
		return false
	if m.story != null and m.story.carrier != null and m.story.carrier.busy():
		return false
	var x: float = w.pos.x
	var z: float = w.pos.z
	return absf(Terrain.ground_top(x, z) - Terrain.height(x, z)) < 0.6 and absf(w.pos.y - Terrain.height(x, z)) < 4.0


static func _ground(at: Vector3) -> Vector3:
	return OpTunnels.live.ground(at) if OpTunnels.live != null else Vector3(at.x, Terrain.ground_top(at.x, at.z), at.z)


## (host) Where slot comes back, and which way it faces: [Vector3 on the ground, yaw].
func _spawn_for(slot: int) -> Array:
	var fell: Vector3 = _fell.get(slot, m.player.pos)
	var at := Vector3.INF
	var yaw := 0.0
	var how := ""
	var outs := _posts_up().filter(func(f): return not f["farp"]) + points
	if not outs.is_empty():
		# (the nearest to where they fell: a forward command post's bay, or a bare RESPAWN POINT)
		var best := INF
		for f in outs:
			var d := Vector2(f["at"].x - fell.x, f["at"].z - fell.z).length()
			if d < best:
				best = d
				at = f["at"]
				yaw = float(f["yaw"])
				how = "the forward command post" if fcps.has(f) else "the respawn point"
	elif _field.has(slot):
		at = _field[slot][0]
		yaw = float(_field[slot][1])
		how = "the flight's start (where it came out)"
	else:
		var st: Array = Story.start_of(m.mission_data, slot) if m.story != null else []
		if not st.is_empty():
			at = st[0]
			yaw = float(st[1])
			how = "the flight's start"
		else:
			at = m.player.pos
			yaw = m.player.yaw
			how = "the lead"
	# (two coming back at one place: side by side, never inside each other)
	var others := 0
	for s in _humans():
		if s != slot and _machine(s) != null and bool(_machine(s).alive) and Vector2(_machine(s).pos.x - at.x, _machine(s).pos.z - at.z).length() < SPAWN_GAP * 0.8:
			others += 1
	if others > 0 or (how == "the forward command post" and slot != Net.my_slot):
		var side := Basis(Vector3.UP, yaw) * Vector3(1, 0, 0)
		at += side * SPAWN_GAP * float(maxi(others, 1)) * (1.0 if slot % 2 == 0 else -1.0)
	if OpTunnels.live != null:  # (a tunnel map: its own start's rock floor, each slot's own place)
		return OpTunnels.live.spot(slot) + ["the flight's start"]
	at.y = Terrain.ground_top(at.x, at.z)
	return [at, yaw, how]


## (host) The new machine for slot: the place, the reserve, every machine told.
func _respawn_slot(slot: int) -> void:
	var sp := _spawn_for(slot)
	var at: Vector3 = sp[0]
	var r := _reserve()
	var d := {"k": "go", "s": slot, "x": snappedf(at.x, 0.1), "z": snappedf(at.z, 0.1), "yaw": snappedf(float(sp[1]), 0.001), "r": r, "left": int(left.get(slot, per))}
	LogBatch.out("RESPAWN %.1f slot %d (%s) back at %s (%.0f, %.0f): reserve pilot %s %s %s (%s, %s, voice %s), %s left" % [m.mission_t, slot,
		_cs_of(slot), sp[2], at.x, at.z, String(r.get("rank", "")), String(r.get("given", "")), String(r.get("surname", "")), String(r["look"].get("body", "")),
		String(r["look"].get("portrait", "")), String(r.get("voice", "")), "unlimited" if int(d["left"]) == UNLIMITED else str(d["left"])])
	_send(d)
	_apply_go(d)


## (host) A reserve pilot (PilotGen's: a pool face and name; a player voice of their gender: the pilot's own lines' takes).
func _reserve() -> Dictionary:
	_k += 1
	var taken := PilotGen._taken()
	for k in ["callsign", "portrait", "voice"]:
		(taken[k] as Dictionary).merge(_taken.get(k, {}), true)
	var r := PilotGen.generate(_seed + 7777, 9000 + _k, taken)
	var body := "male" if String(r["look"].get("body", "female")) == "male" else "female"
	var voices: Array = Pilots.PLAYER_VOICES.get(body, [])
	var fresh := voices.filter(func(v): return not (_taken.get("voice", {}) as Dictionary).has(v) and String(v) != Pilots.flying_voice())
	var vk := String((fresh if not fresh.is_empty() else voices)[(_seed + _k) % maxi((fresh if not fresh.is_empty() else voices).size(), 1)]) if not voices.is_empty() else String(r.get("voice", ""))
	r["voice"] = vk
	r["look"]["voice"] = vk
	for k in ["callsign", "portrait", "voice"]:
		if not _taken.has(k):
			_taken[k] = {}
	_taken["callsign"][String(r.get("callsign", ""))] = true
	_taken["portrait"][String(r["look"].get("portrait", ""))] = true
	_taken["voice"][vk] = true
	return {"given": String(r.get("given", "")), "surname": String(r.get("surname", "")), "rank": String(r.get("rank", "2ND LT.")),
		"callsign": String(r.get("callsign", "")), "voice": vk, "look": r["look"]}


func _cs_of(slot: int) -> String:
	if slot == Net.my_slot:
		return _my_cs
	return String((Net.roster.get(slot, {}) as Dictionary).get("cs", "0%d" % slot))


# =========================================================================================
# The new machine (every machine)
# =========================================================================================

func _apply_go(d: Dictionary) -> void:
	var slot := int(d["s"])
	var at := Vector3(float(d["x"]), 0.0, float(d["z"]))
	at = _ground(at)
	var r: Dictionary = d.get("r", {})
	if slot == Net.my_slot:
		my_left = int(d.get("left", -2))
		my_due = -1.0
		_respawn_me(at, float(d["yaw"]), r)
		return
	if not m.remotes.has(slot):
		return
	if not _looks0.has(slot):
		_looks0[slot] = Net.looks.get(slot)
	if r.get("look") is Dictionary:
		Net.looks[slot] = r["look"]  # (its figure on foot, its portrait: the reserve's)
	_await[slot] = true  # (rebuilt once its own state says it's back: _process)
	m.hud.toast("%s: RESERVE PILOT %s IN A FRESH TSF" % [_cs_of(slot), String(r.get("surname", "")).to_upper()], 3.0)


## This machine's own pilot: out of the wreck (or the pod) and into a fresh TSF at `at`, flown by the reserve `r`.
## took: TAKEOVER (op_takeover.gd): the machine's label ("TSURUGI-2"), its pilot now flying as `r`.
func _respawn_me(at: Vector3, yaw: float, r: Dictionary, took := "") -> void:
	_close_editor(false)
	if m.spectate != null:
		m.spectate.stop()
	var p: PilotMech = m.player
	_back.erase(Net.my_slot)
	_fresh_machine(at, yaw)
	if not r.is_empty():
		var look: Dictionary = (r.get("look", {}) as Dictionary).duplicate(true)
		var tsf := _own_fit()
		Pilots.persona = {"tsf": tsf, "name": String(r.get("surname", "RESERVE")).to_upper(), "full": ("%s %s" % [String(r.get("given", "")), String(r.get("surname", ""))]).strip_edges().to_upper(),
			"callsign": _my_cs, "rank": String(r.get("rank", "2ND LT.")), "look": look, "voice": String(r.get("voice", "")), "reserve": true}
		if String(look.get("portrait", "")) != "":
			Pilots.persona["portrait"] = String(look["portrait"])  # (the debrief's face for this slot)
	m.dead_t = 0.0
	if m.radio != null:
		m.radio.mourning = false  # (the flight's radio again)
		_drop_signal_lost()
	if m.story != null:
		m.story._death_at = -1.0  # (a later loss starts its own count to the debrief)
	respawned += 1
	_bay_done = true  # (a fresh machine: no refit till you've left the bay and come back)
	LogBatch.out("RESPAWN %.1f I'm back: slot %d, callsign %s, at (%.0f, %.0f) heading %.0f, pilot %s %s (voice %s), respawns left %s" % [m.mission_t, Net.my_slot, Pilots.flying_callsign(),
		p.pos.x, p.pos.z, rad_to_deg(yaw), String(Pilots.persona.get("rank", "")), String(Pilots.persona.get("full", "")), Pilots.flying_voice(),
		"unlimited" if my_left == UNLIMITED else str(my_left)])
	if took != "":
		LogBatch.out("RESPAWN %.1f that was a takeover: %s" % [m.mission_t, took])
		m.hud.toast("YOU NOW FLY %s: %s %s" % [took, String(Pilots.persona.get("rank", "")), String(Pilots.persona.get("full", ""))], 4.0)
	else:
		m.hud.toast("RESERVE PILOT: %s %s" % [String(Pilots.persona.get("rank", "")), String(Pilots.persona.get("full", ""))], 4.0)
	if _test_n > 0:
		_test_t = RSP_TEST_GAP
	if _fcp_test and respawned == 1:
		get_tree().create_timer(2.0, false).timeout.connect(_fcp_test_run)


## CP's last call for the pilot just lost ("signal lost"), with the reserve already flying (the Developer 2026-12-23: "Skip it"): said
## 5 s after the loss, it was still up in the HUD's radio log; still to come or on the air if the radio was busy.
func _drop_signal_lost() -> void:
	m._signal_lost_t = -1.0
	var r = m.radio
	r.queue = r.queue.filter(func(q): return not String(q[0]).begins_with("signal_lost"))
	if not r.current.is_empty() and String(r.current[0]).begins_with("signal_lost"):
		r.cut("CP")
	for q in r.history:
		if String(q[0]).begins_with("signal_lost"):
			m.comms.drop_radio(String(q[2]))


## The machine my own pilot flies (the hangar's fit, the hand guns as the game reads them for my pilot), for the reserve's persona:
## a persona without "tsf" flies the default gun (WeaponMeshes.player_type), so it carries this.
func _own_fit() -> Dictionary:
	var keep: Dictionary = Pilots.persona
	Pilots.persona = {}
	var tsf: Dictionary = (m.my_livery() as Dictionary).duplicate(true)
	var g1 := WeaponMeshes.player_type(1)
	var g0 := WeaponMeshes.player_type(0)
	Pilots.persona = keep
	tsf["rifle"] = g1
	if g0 != g1:
		tsf["rifle_l"] = g0
	else:
		tsf.erase("rifle_l")
	return tsf


## A fresh machine for this pilot at `at` (the simulator's: Training._respawn), its tanks and racks full, the hangar's fit.
func _fresh_machine(at: Vector3, yaw: float) -> void:
	var p: PilotMech = m.player
	if m.weapons != null:
		m.weapons.pintle_load = String(m.my_livery().get("pintle", Livery.PINTLE_DEFAULT))  # (before set_loadout: the fit's pylons)
		m.weapons.pylon_guns = Livery.pylon_guns(m.my_livery())  # (a mod's gun on a pylon: list item 6)
	m.restore_mech()  # (the wreck, the pod, the black: LastResort.reset; a new model in the fit)
	p.alive = true
	p.cause = ""
	p.parts = p.full_parts()  # (its own armour: TSF STATS)
	p.heat = 0.0
	p.overheated = false
	p.latched = 0
	p.vel = Vector3.ZERO
	p.roll = 0.0
	p.yaw = yaw
	p.yaw_target = yaw
	p.yaw_rate = 0.0
	p.hover = false
	p.noe = false
	p.stance = 0.0
	p.assist = true
	p.downed = false
	p.pinned = false
	p.pos = _ground(at)
	p.grounded = true
	p.prev_pos = p.pos
	p.prev_basis = p.basis()
	p.propellant = p.prop_cap()
	p.input_enabled = true
	if m.weapons != null:
		m.weapons.set_loadout(m.weapons.loadout_name)  # (full magazines, full pylon guns)
		if m.fp_arms != null:
			m.fp_arms.set_pintle_load(m.weapons.pintle_load)
			if MechModel.is_v3(m.player_model.style):
				m.fp_arms.mirror_pylons(m.player_model)
	if m.cockpit != null:
		m.cockpit.static_amount = 0.0


## Another pilot's machine, in its RemotePilot, made new (its model in its fit, its pod and figure gone, its playback cleared).
func _rebuild_remote(slot: int) -> void:
	var rp = m.remotes.get(slot)
	if not (rp is RemotePilot) or not is_instance_valid(rp):
		return
	var old: MechModel = rp.model
	if old != null and is_instance_valid(old):
		if A10Guns.watch.get(slot) == old:
			A10Guns.watch.erase(slot)
		if old.get_parent() != null:
			old.get_parent().remove_child(old)
		old.queue_free()
	for k in ["_pod", "_figure", "scooter"]:
		var n = rp.get(k)
		if n is Node and is_instance_valid(n):
			(n as Node).queue_free()
		rp.set(k, null)
	rp._out = false
	rp._wrecked = false
	rp.cause = ""
	rp.downed = false
	rp.pinned = false
	rp.latched = 0
	rp._buf.clear()  # (the next state places it: no slide from the wreck)
	rp.setup(slot, m.SLOT_COLOUR.get(slot, Color(0.6, 0.62, 0.7)), m.livery_for(slot))
	rp.model.visible = true
	if m.spectate != null and m.spectate.watching(slot):
		m.spectate._switch(rp)  # (sat inside it: the new one hidden too)
	LogBatch.out("RESPAWN %.1f slot %d's machine rebuilt here (%s, the figure's look %s)" % [m.mission_t, slot, rp.model.style, String((Net.looks.get(slot, {}) as Dictionary).get("portrait", "own"))])


# =========================================================================================
# The FORWARD COMMAND POST
# =========================================================================================

func _build_fcp(f: Dictionary) -> void:
	if _mat == null:
		_mat = Meshes.material()
	var fr := Node3D.new()
	fr.name = "ForwardCommandPost"
	var y: float = f["yaw"]
	var bay: Vector3 = f["at"]
	# (the frame's own origin a metre behind its stand mark: Resupply.bay_point)
	var org := bay + Basis(Vector3.UP, y) * Vector3(0, 0, 1.0)
	org.y = Terrain.height(org.x, org.z)
	fr.position = org
	fr.basis = Basis(Vector3.UP, y)
	add_child(fr)
	_clear_site(f, fr)
	var base := MeshInstance3D.new()
	base.mesh = Meshes.frame_base(1)
	base.material_override = _mat
	fr.add_child(base)
	var arm := Meshes.frame_arm()
	for side in [-1.0, 1.0]:
		var pv := Node3D.new()
		pv.position = Vector3(side * Meshes.BAY_W * 0.5, Meshes.ARM_H, Meshes.BEAM_Z)
		pv.rotation = Vector3(0, side * PI * 0.5, 0)  # (folded: the arm along the column's back)
		fr.add_child(pv)
		var am := MeshInstance3D.new()
		am.mesh = arm
		am.material_override = _mat
		if side > 0.0:
			am.rotation = Vector3(0, PI, 0)
		pv.add_child(am)
	var lamp := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.9, 0.9)
	lamp.mesh = bm
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.2, 1.0, 0.3)
	lamp.material_override = lm
	lamp.position = Vector3(2.5, Meshes.COL_H + 2.0, Meshes.BEAM_Z - 0.9)
	fr.add_child(lamp)
	f["lamp"] = lm
	if f["farp"]:
		if not f["service"]:
			lm.albedo_color = Color(0.25, 0.25, 0.25)  # (out of use)
		# (the FARP's two trucks, where a FARP start's stand: PadService._farp_trucks; scenery, no Allies units)
		if _truck_mat == null:
			_truck_mat = ShaderMaterial.new()
			_truck_mat.shader = load("res://shaders/ally_vehicle.gdshader")
			_truck_mat.set_shader_parameter("detail_tex", PropDetail.tex("metal"))
			_truck_mat.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
			_truck_mat.set_shader_parameter("atlas_tex", AllyMeshes.atlas())
		for e: Array in [["supply_fuel", Vector3(15.0, 0, 11.0), 0.0], ["supply_ammo", Vector3(-16.0, 0, 9.0), PI * 0.5]]:
			var tr := MeshInstance3D.new()
			tr.mesh = AllyMeshes.build(e[0])["hull"]
			tr.material_override = _truck_mat
			tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tr.visibility_range_end = 3500.0
			var w: Vector3 = fr.transform * (e[1] as Vector3)
			w.y = Terrain.height(w.x, w.z)
			tr.transform = fr.transform.affine_inverse() * Transform3D(Basis(Vector3.UP, y + float(e[2])), w)
			fr.add_child(tr)


## No building standing in the bay or on its bunker: the MISSION BUILDER's map doesn't show buildings, and a post put down in a town
## or in ASHFALL could be inside one, out of sight and with no room for a TSF. They're gone as if never built, the same ones on every machine.
func _clear_site(f: Dictionary, fr: Node3D) -> void:
	var pr = Game.props
	if pr == null or not is_instance_valid(pr):
		return
	var bay: Vector3 = f["at"]
	var back: Vector3 = fr.transform * Vector3(0, 0, Placements.FCP_BACK - 1.0)  # (its bunker, or a FARP's ammunition: placements.gd)
	back.y = Terrain.height(back.x, back.z)
	var gone := 0
	for id in pr.houses_on_segment(bay, back, minf(bay.y, back.y) - 50.0, SITE_R):  # (y well under them: low sheds too)
		if pr.house_hit(id, bay, SITE_R) or pr.house_hit(id, back, SITE_BACK_R):
			pr.remove_building(id)
			gone += 1
	if gone > 0:
		LogBatch.out("RESPAWN %s %s: %d building%s cleared from its ground" % [_name_of(f).to_lower(), f["id"], gone, "" if gone == 1 else "s"])


## What the pilots are told it is.
static func _name_of(f: Dictionary) -> String:
	return "FARP" if f["farp"] else "FORWARD COMMAND POST"


## The forward command posts still standing.
func _posts_up() -> Array:
	return fcps.filter(func(f): return not bool(f.get("lost", false)))


## The standing ones on this pilot's radar and tactical map (Hud.post_marks): at the start, and again as one is lost.
func _mark_posts() -> void:
	m.hud.post_marks = _posts_up().map(func(f): return {"pos": f["at"], "kind": "farp" if f["farp"] else "fcp", "label": "FARP" if f["farp"] else "COMMAND POST"})


## The ones of them a TSF can be refitted at.
func refits() -> Array:
	return _posts_up().filter(func(f): return f["service"])


## Each post's bunker (a Defences position of the same name): the pilots hear it's being hit, and that it's gone. A lost one takes
## no refit and no respawn, and its lamp is red.
const POST_EVERY := 0.5
const POST_SAY_S := 25.0  # s between the notices of one post under attack
var _post_t := 0.0
func _posts_tick(dt: float) -> void:
	_post_t += dt
	if _post_t < POST_EVERY or Game.defences == null:
		return
	_post_t = 0.0
	for f in fcps:
		if bool(f.get("lost", false)):
			continue
		var gone: float = Game.defences.lost_of(String(f["id"]))
		if gone >= 1.0:
			f["lost"] = true
			(f["lamp"] as StandardMaterial3D).albedo_color = Color(1.0, 0.12, 0.08)
			_mark_posts()
			m.hud.toast("FARP LOST" if f["farp"] else "COMMAND POST LOST", 5.0)
			LogBatch.out("RESPAWN %.1f forward command post %s lost, %d left" % [m.mission_t, f["id"], _posts_up().size()])
		elif gone > float(f.get("gone", 0.0)) + 0.01 and m.mission_t >= float(f.get("say", 0.0)):
			f["gone"] = gone
			f["say"] = m.mission_t + POST_SAY_S
			m.hud.toast(("FARP UNDER ATTACK: %d%%" if f["farp"] else "COMMAND POST UNDER ATTACK: %d%%") % maxi(roundi((1.0 - gone) * 100.0), 1), 3.5)
			LogBatch.out("RESPAWN %.1f forward command post %s under attack, %d%% left" % [m.mission_t, String(f["id"]), roundi((1.0 - gone) * 100.0)])


## The nearest bay in use (a standing FCP's or FARP's) and how far: [index, metres] ([-1, INF] none).
func _nearest_fcp(at: Vector3) -> Array:
	var bi := -1
	var bd := INF
	for i in fcps.size():
		if bool(fcps[i].get("lost", false)) or not fcps[i]["service"]:
			continue
		var d := Vector2(fcps[i]["at"].x - at.x, fcps[i]["at"].z - at.z).length()
		if d < bd:
			bd = d
			bi = i
	return [bi, bd]


func _fcp_tick(dt: float, p: PilotMech) -> void:
	if fcps.is_empty():
		return
	_posts_tick(dt)
	var nf := _nearest_fcp(p.pos)
	var d: float = nf[1]
	var ok: bool = p.alive and p.phase == "mech" and not p.downed and m.hud.results.is_empty()
	var in_bay: bool = ok and d < FCP_BAY_R and Resupply.on_feet(p) and Vector2(p.vel.x, p.vel.z).length() < FCP_STILL
	if d > FCP_OUT or not ok:
		_bay_done = false
		_bay_t = 0.0
		_bay_said = false
	# The marker on the bay (near it, in the machine)
	if ok and d < FCP_MARK_R:
		if _marker == null:
			_marker = WaypointMarker.new()
			add_child(_marker)
			_marker.designate()
		_marker.show_spot(fcps[int(nf[0])]["at"], FCP_BAY_R, d < FCP_BAY_R, d, dt)
	elif _marker != null:
		_marker.hide_all()
	_hint.visible = false
	if not ok or d > FCP_BAY_R or _editor != null:
		return
	_hint.visible = true
	_hint.size = Vector2(_box.size.x, 30)
	_hint.position = Vector2(0, _box.size.y * 0.75)  # (under the guns' ammunition row)
	var key := KeyBinds.short("gear_shield")
	var nm := _name_of(fcps[int(nf[0])])
	if _bay_done:
		_hint.text = nm + "   REFITTED   [%s] LOADOUT" % key
	elif in_bay:
		_bay_t += dt
		_hint.text = nm + "   REFIT %d%%   [%s] LOADOUT" % [mini(roundi(_bay_t / FCP_SERVICE_S * 100.0), 100), key]
		if _bay_t >= FCP_SERVICE_S:
			_refit("service")
	else:
		_bay_t = 0.0
		_hint.text = nm + ("   STAND STILL TO REFIT" if Resupply.on_feet(p) else "   LAND AND STAND STILL TO REFIT") + "   [%s] LOADOUT" % key
	if Input.is_action_just_pressed("gear_shield"):
		if Resupply.on_feet(p):
			_open_editor()  # (closing it on a changed fit is a fresh machine: not from a hover)
		else:
			m.hud.toast("LAND AND STAND STILL TO REFIT", 2.5)


## A fresh machine where this pilot stands (the FCP's refit): repaired, rearmed, refuelled, in the hangar's fit; the others told.
func _refit(why: String) -> void:
	var p: PilotMech = m.player
	var at := p.pos
	_fresh_machine(at, p.yaw)
	_bay_done = true
	_bay_t = 0.0
	var code := Livery.pack(m.my_livery()) + "|" + MechModel.wire_style()
	Net.liveries[Net.my_slot] = code
	if Net.online():
		if Net.is_host():
			_send({"k": "fix", "s": Net.my_slot, "tsf": code})
		else:
			Net.send_sortie_ev("opfix", {"tsf": code})
	var at_f := int(_nearest_fcp(at)[0])
	m.hud.toast("%s: REFITTED" % (_name_of(fcps[at_f]) if at_f >= 0 else "FORWARD COMMAND POST"), 2.5)
	LogBatch.out("RESPAWN %.1f FCP refit (%s): slot %d at (%.0f, %.0f), %s, propellant %.0f, rounds %s" % [m.mission_t, why, Net.my_slot, at.x, at.z,
		LoadoutEditor.summary(m.my_livery()) if Pilots.has_pilot() else "the standard fit", p.propellant, _rounds_str()])


func _rounds_str() -> String:
	if m.weapons == null:
		return "-"
	var out := []
	for g in m.weapons.guns.get("arms", []):
		out.append(str(Weapons.rounds_total(m.weapons.main_barrel(g))))
	return "/".join(out)


## The cockpit's arms made again for a new hand gun (their guns are built once, in FpArms._ready: main.gd's own steps).
func _rebuild_fp() -> void:
	var old: FpArms = m.fp_arms
	if old == null or not is_instance_valid(old):
		return
	var fa := FpArms.new()
	fa.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	old.get_parent().add_child(fa)
	fa.set_pintle_load(m.weapons.pintle_load)
	var pm: MechModel = m.player_model
	fa.set_palette(pm.style_state.get("v3_P", {}), pm.held_cols, pm.armour_material((Livery.materials(pm.livery)["lt"] as StandardMaterial3D).albedo_texture, true), pm.style_state.get("v3_parts", {}), pm)
	if MechModel.is_v3(pm.style):
		fa.prewarm()
		fa.mirror_pylons(pm)
	m.fp_arms = fa
	m.weapons.fp = fa
	if m.cockpit != null and m.cockpit.fp_arms == old:
		m.cockpit.fp_arms = fa
	old.queue_free()
	LogBatch.out("RESPAWN %.1f the cockpit's arms rebuilt for %s / %s" % [m.mission_t, WeaponMeshes.player_type(0), WeaponMeshes.player_type(1)])


## THE HANGAR'S LOADOUT at the FCP (LoadoutEditor, as the lobby's terminal opens it): saved to the pilot as it changes, on the
## machine as it closes. Solo: the game pauses meanwhile.
func _open_editor() -> void:
	if _editor != null:
		return
	if not Pilots.has_pilot() or Pilots.is_stand_in():
		m.hud.toast("LOADOUT: NEEDS YOUR OWN PILOT", 2.5)
		return
	_ed_fit = Livery.pack(Pilots.livery())
	_ed_guns = [WeaponMeshes.player_type(0), WeaponMeshes.player_type(1)]
	_editor = LoadoutEditor.new(Pilots.livery(), Net.my_slot)
	_editor.wing_rows = false  # (the wing's machines are built: their paint is picked at the base)
	var at_f := int(_nearest_fcp(m.player.pos)[0])
	_editor.subtitle = "%s   on your machine as you close this" % (_name_of(fcps[at_f]) if at_f >= 0 else "FORWARD COMMAND POST")
	_editor.process_mode = Node.PROCESS_MODE_ALWAYS
	_editor.changed.connect(func(l: Dictionary) -> void:
		Pilots.set_livery(l)
		if Pilots.persona.get("reserve", false):
			Pilots.persona["tsf"] = _own_fit())  # (the reserve flies the hangar's new fit too)
	_editor.closed.connect(_close_editor.bind(true))
	m.hud.get_parent().add_child(_editor)
	m.player.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not Net.online() and not get_tree().paused:
		get_tree().paused = true
		_paused_by_me = true
	LogBatch.out("RESPAWN %.1f FCP loadout screen open" % m.mission_t)


func _close_editor(apply: bool) -> void:
	if _editor == null:
		return
	var ed := _editor
	_editor = null
	if is_instance_valid(ed):
		ed.queue_free()
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	m.player.input_enabled = true
	if not Game.automated():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if apply and m.player.alive and Livery.pack(Pilots.livery()) != _ed_fit:
		_refit("new loadout")
		if [WeaponMeshes.player_type(0), WeaponMeshes.player_type(1)] != _ed_guns:
			_rebuild_fp()
	elif apply:
		LogBatch.out("RESPAWN %.1f FCP loadout screen closed, the fit unchanged" % m.mission_t)


# =========================================================================================
# The network
# =========================================================================================

## (host) To every other machine.
func _send(d: Dictionary) -> void:
	Net.send_sortie_ev("rsp", d)


func _on_ev(kind: String, d: Dictionary, from_slot: int) -> void:
	if kind == "opfix":
		_on_opfix(d, from_slot)
		return
	if kind != "rsp" or Net.is_host() or not d is Dictionary:
		return  # (the host's word alone: a guest can't send "rsp", Net._sortie_ev)
	var slot := int(_num(d.get("s"), -1.0))
	if slot < 1 or slot > Net.MAX_PILOTS:
		return
	match String(d.get("k", "")) if d.get("k") is String else "":
		"due":
			_due_in(slot, clampi(int(_num(d.get("left"), 0.0)), UNLIMITED, Ops.RESPAWNS_MAX), clampf(_num(d.get("in"), -1.0), -1.0, 120.0))
		"go":
			var x := _num(d.get("x"), INF)
			var z := _num(d.get("z"), INF)
			var yw := _num(d.get("yaw"), 0.0)
			if absf(x) > 30000.0 or absf(z) > 30000.0:
				return
			_apply_go({"s": slot, "x": x, "z": z, "yaw": yw, "left": clampi(int(_num(d.get("left"), -2.0)), -2, Ops.RESPAWNS_MAX), "r": _clean_reserve(d.get("r", {}))})
		"fix":
			if slot != Net.my_slot and m.remotes.has(slot) and d.get("tsf") is String:
				Net.liveries[slot] = (d["tsf"] as String).left(4096)
				_rebuild_remote(slot)


## A number from the wire, else `def` (not a number, or not finite).
static func _num(v, def: float) -> float:
	return float(v) if (v is int or (v is float and is_finite(v))) else def


## (host) A guest's refit at an FCP: its slot from the sender, alive, in the machine, near an FCP; then every machine told.
func _on_opfix(d: Dictionary, slot: int) -> void:
	if not Net.is_host() or slot == Net.my_slot or not Net.is_human(slot) or not m.remotes.has(slot):
		return
	if m.mission_t - float(_fix_t.get(slot, -100.0)) < FCP_SERVICE_S:
		return  # (one refit a bay's service time: a guest can't make every machine rebuild its model over and over)
	var rp = m.remotes[slot]
	if not bool(rp.alive) or String(rp.phase) != "mech" or float(_nearest_fcp(rp.pos)[1]) > FCP_NEAR:
		LogBatch.out("RESPAWN refused slot %d's refit (not at a forward command post)" % slot)
		return
	if not d.get("tsf") is String:
		return
	_fix_t[slot] = m.mission_t
	var code := (d["tsf"] as String).left(4096)
	Net.liveries[slot] = code
	_rebuild_remote(slot)
	_send({"k": "fix", "s": slot, "tsf": code})
	LogBatch.out("RESPAWN %.1f slot %d refitted at the forward command post" % [m.mission_t, slot])


## A reserve from the wire: its words capped, its look's plain values only.
func _clean_reserve(r) -> Dictionary:
	if not r is Dictionary:
		return {}
	var out := {}
	for k in ["given", "surname", "rank", "callsign", "voice"]:
		out[k] = String(r.get(k, "")).left(32)
	var lk := {}
	if r.get("look") is Dictionary:
		for k in (r["look"] as Dictionary).keys().slice(0, 40):
			var v = r["look"][k]
			if v is String:
				lk[String(k).left(32)] = (v as String).left(64)
			elif v is int or v is bool or (v is float and is_finite(v)):
				lk[String(k).left(32)] = v
	out["look"] = lk
	return out


# =========================================================================================
# The HUD: the countdown, the count, the FCP's prompt
# =========================================================================================

func _build_box() -> void:
	_box = Control.new()
	_box.name = "RespawnHud"
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.hud.get_parent().add_child(_box)
	_big = _label(30, AMBER)
	_sub = _label(18, CYAN)
	_hint = _label(16, CYAN)
	_hint.visible = false


func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(l)
	return l


func _box_tick() -> void:
	var p: PilotMech = m.player
	var t: float = m.mission_t
	var big := ""
	var sub := ""
	var col := AMBER
	if my_due >= 0.0:  # (dead, or out in the pod)
		big = "RESERVE TSF IN %d" % maxi(ceili(my_due - t), 0)
		sub = "RESPAWNS: UNLIMITED" if my_left == UNLIMITED else "RESPAWNS LEFT %d" % maxi(my_left, 0)
	elif not p.alive and t < _none_t:
		big = "NO RESPAWNS LEFT"
		col = RED
	_big.visible = big != ""
	_sub.visible = sub != ""
	if big == "":
		return
	if _big.text != big:
		_big.text = big
		_big.add_theme_color_override("font_color", col)
	if _sub.text != sub:
		_sub.text = sub
	var vs: Vector2 = _box.size
	# (under the radio's box (Hud._radio_box, 80-212 px) and over SIGNAL LOST; spectating, under its header (Hud._spectate, to 284 px))
	var y := 292.0 if m.spectate != null and m.spectate.active else maxf(vs.y * 0.32, 222.0)
	_big.size = Vector2(vs.x, 40)
	_sub.size = Vector2(vs.x, 40)
	_big.position = Vector2(0, y)
	_sub.position = Vector2(0, y + 40)


# =========================================================================================
# Tests
# =========================================================================================

func _test_tick(dt: float, p: PilotMech) -> void:
	if _shot != "" and not p.alive and my_due >= 0.0 and my_due - m.mission_t <= _wait - 6.0:
		var path := _shot
		_shot = ""
		_take_shot(path)
	if _test_n <= 0 or _test_t < 0.0 or not p.alive:
		return
	_test_t -= dt
	if _test_t > 0.0:
		return
	_test_t = -1.0
	_test_n -= 1
	var inv := [p.invuln, p.no_death]
	p.invuln = false
	p.no_death = false
	LogBatch.out("RESPAWN TEST %.1f killing slot %d (callsign %s, pilot %s), %d more after this" % [m.mission_t, Net.my_slot, Pilots.flying_callsign(),
		String(Pilots.persona.get("full", "my own")), _test_n])
	p.kill("RESPAWN TEST")
	p.invuln = inv[0]  # (--invuln: nothing else kills it between the test's own)
	p.no_death = inv[1]


func _fcp_test_run() -> void:
	if not m.player.alive:
		return
	m.player.vel = Vector3.ZERO
	_refit("test")
	_open_editor()
	if _editor == null:
		LogBatch.out("RESPAWN TEST the loadout screen didn't open")
		return
	var liv := Pilots.livery()
	var guns := WeaponMeshes.issued().filter(func(g): return g != Livery.gun_of(liv, 1))
	LogBatch.out("RESPAWN TEST loadout screen open (paused %s): the hand gun %s -> %s" % [get_tree().paused, Livery.gun_of(liv, 1), String(guns[0]) if not guns.is_empty() else "-"])
	if not guns.is_empty():
		Pilots.set_livery(Livery.set_gun(liv, String(guns[0])))
		if Pilots.persona.get("reserve", false):
			Pilots.persona["tsf"] = _own_fit()
	get_tree().create_timer(1.0, true).timeout.connect(func() -> void:
		_close_editor(true)
		LogBatch.out("RESPAWN TEST loadout screen closed: weapons %s, fp arms %s" % [m.weapons._rifle_type(1), WeaponMeshes.player_type(1)]))


func _take_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()  # (the window's: this node's own viewport is the world's, no HUD)
	if img != null:
		img.save_png(path)
	LogBatch.out("RESPAWN shot: %s (spectating %s)" % [path, m.spectate != null and m.spectate.active])
	LogBatch.flush()
	get_tree().quit()
