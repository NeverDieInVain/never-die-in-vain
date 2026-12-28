class_name BreachScene
extends Node
## The breach and the drag: a downed TSF's hatch is torn open, a Tank-class (or Soldier-class)
## reaches in, pulls the pilot out (a small chibi-ish figure in their colours, squirming) and eats
## them alive. A few seconds, brutal but PS1-abstract: a jaw, a few bites, small blood bursts.
## Then the death the caller already has timed (wingman.gd _end_t, last_resort.gd _death_t).
##
## Anyone close enough sees it in a DATALINK inset (bottom right): a 320x240 SubViewport with its
## own camera on the hatch, sharing the world, grainy and scanlined, labelled with the victim's
## callsign, ending on SIGNAL LOST. One inset at a time (one more waits, the rest are skipped).
## It's a child of the HUD, so it hides with it; the viewport exists only while it's up.
##
## Every machine plays it locally: the host's wingmen and anyone's own breach send "breach"
## (Net.send_fx: a = where, b = (slot, seconds, 0 tank / 1 soldier)); main.gd _on_fx calls on_fx().
## Radio: the victim's open mic (breached_<cs>_drag, me_breached_drag) is the caller's; the wing
## reacting (react_breach_<cs>_<shoot|sob|listen|retch>, react_breach_<cs>_to_<victim>) is here,
## stepping on the scream (data/radio_lines_breach.json).
##
## One BETA at the hatch: while it's on, the victim's own clingers are moved off the chest and
## shoulders (MechModel.set_hatch_clear) and the swarm round it is drawn held back in a ring
## (the swarm shader's breach_clear: CLEAR_R .. 1.7 x out from the hatch), so the feeds see the
## pilot go into that one's mouth. Both are drawn only, from this machine's own drag-out.
##
## Tests: --breach=<slot>[@t] knocks that wingman down and breaches it at once (main.gd test hook
## below); --breachcam puts the chase camera close on the drag-out.
##
## THE POD (the Developer 2026-10-26: "the pod breaching scene should play when you've ejected and are still in your
## pod"): an ejected pilot's landed pod torn open (LastResort._pod_eaten, Wingman._pod_eaten) is the same drag-out,
## anchored on the pod instead of the machine's chest (begin(.., pod = true); Act.pod): the BETA on the ground in front
## of the block, its front plate torn off (a ragged hole), the pilot hauled out of it up to the mouth. Either kind
## reaches in and drags them out (the block's too small for a Soldier-class to squeeze into: no SoldierInCam). Your own
## from the seat is HatchCam's tear (the same cockpit, the pod's front torn away). On the net the "breach" fx's b.z
## carries POD_BIT (NET_PROTOCOL 85).

const INSET_RES := Vector2i(320, 240)
const NEAR_M := 900.0  # a breach this close shows on the inset
const LINK_M := 4000.0  # ...or one of your own flight's, this close (the datalink's reach)
const TAIL := 1.6  # seconds the inset stays on SIGNAL LOST after the death
const AUDIO_LEAD := 0.0  # s the bite scream is sent ahead of the visual bite (now_on_air starts it at once)
const BITE_T := 1.7  # seconds of the bite scream before the cut
const SOLDIER_BITE_T := 2.6  # ...and of a pilot's own Soldier-class scream (soldier_in_<cs>_bite) before its cut
const CLEAR_R := 16.0  # m: the swarm drawn held back this far from the hatch (and out to 1.7x) while one is dragged out
const CLEAR_IN := 1.2  # s for them to back off to it (and to close in again after)
const HAND_K := 1.15  # the drag-out puppet's own arms (make_beta hands): the hand, the forearm and upper arm thickness
const FORE_K := 1.3
const UPPER_K := 1.5
const WRIST_BACK := 0.55  # m (x the Tank-class's size): the wrist short of what the hand grips
const POD_DROP := 1.3  # m: the Tank-class at a pod lowered onto its tucked legs (the cling pose floated it)
const PILOT_H := 2.0  # (bigger than life: it has to read at a glance in a 320x240 feed)  # the figure's height (m)

const POD_BIT := 2  # (the "breach" fx's b.z: + POD_BIT, an ejected pilot's landed pod, not the machine)
const POD_HATCH := Vector3(0.0, -0.1, -1.12)  # the pod's front face (the block's frame: -z ahead), where it's torn open
const POD_SEAT := Vector3(0.0, 0.05, -0.2)  # the pilot's seat in the block
const POD_STAND := {"tank": 3.4, "soldier": 1.5}  # m out from the pod's front the BETA stands (its own origin)
static var pod_log := {"scenes": 0, "insets": 0, "reacts": 0}  # (tests: pod drag-outs begun here, shown on the inset, with the wing's reactions)

static var inst: BreachScene

var m  # main.gd
var acts: Array = []  # Act
var _waiting: Array = []  # acts queued for the inset
var _shown: Act = null
var vp: SubViewport
var cam: Camera3D
var inset: Control
var _tex: TextureRect
var _over: Control
var _feed_mat: ShaderMaterial
var _clock := 0.0
var _breachcam := "--breachcam" in OS.get_cmdline_user_args() or "--breachwide" in OS.get_cmdline_user_args()
var _breachwide := "--breachwide" in OS.get_cmdline_user_args()  # tests: the chase camera high and wide over the drag-out (the ring held back round it)
static var _blog := "--breachlog" in OS.get_cmdline_user_args()
static var _blog_t0 := -1
var _blog_ids := {}  # player -> the line id it's playing (the radio's pane and over-the-top players)
var _force_kind := ""

var _prof := "--prof" in OS.get_cmdline_user_args()
var _prof_t := 0.0
var _prof_n := 0
var _prof_gpu := 0.0
var _prof_cpu := 0
static var _mats := {}
static var _meshes := {}  # kind -> the BETA mesh (built once: a Tank-class takes a few ms)


class Act:
	var victim  # PilotMech, Wingman or RemotePilot
	var slot := 0
	var cs := ""
	var label := ""
	var model: Node3D
	var kind := "tank"  # tank | soldier
	var t := 0.0
	var dur := 5.0
	var mine := false  # the local player's own machine
	var root: Node3D
	var beta: Node3D
	var jaw: Node3D
	var arms: Array = []
	var fig: Node3D
	var parts := {}  # name -> Node3D
	var bites := 0
	var screams := true  # the bite scream at the first bite
	var bite_sent := false
	var bite_t := 0.0
	var tore := false
	var grabbed := false
	var finished := false
	var reacts: Array = []  # [t, id]
	var mouth := Vector3.ZERO  # render space, last frame
	var mat: ShaderMaterial  # the Tank-class puppet's own (its jaw: jaw_set)
	var hatch := Vector3.ZERO
	var out := Vector3.UP
	var up := Vector3.FORWARD
	var pod := false  # an ejected pilot's landed pod, not the machine (the frame: pod_node's, else pod_at / pod_yaw)
	var pod_node: Node3D
	var pod_at := Vector3.ZERO  # (game coordinates)
	var pod_yaw := 0.0
	var hole: Node3D  # (the pod's front plate torn off)
	var pup: Dictionary = {}  # (make_beta's: its own arms, pose_hands)


func setup(main) -> void:
	m = main
	inst = self
	name = "BreachScene"
	process_priority = 50  # after main.gd placed the models and cameras this frame
	if _blog:
		m.radio.line_started.connect(func(_sp) -> void:
			if not m.radio.current.is_empty():
				blog("radio line on air: %s" % m.radio.current[0]))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--breachkind="):
			_force_kind = arg.substr(13)
	_make_inset()  # (made at the load, kept: the first breach's inset was 8-12 ms to build mid-fight)


# --- starting one ---

## The scream a pilot's open mic carries when they're breached.
static func scream_for(cs: String) -> String:
	var r = Game.radio
	if r != null and r.EVENTS.has("breached_%s_drag" % cs):
		return "breached_%s_drag" % cs
	return "breached_%s" % cs


## A pilot's own Soldier-class lines (it gets into their cockpit), the Tank-class drag-out's
## structure: the plea (soldier_in_<cs>_drag) from the hatch tearing, cut at its "cut" by the scream
## (soldier_in_<cs>_bite) as it pulls them into its mouth, the scream cut dead SOLDIER_BITE_T s
## later. {drag, bite, pull (s: the scream takes over), dur (s: the cut, the end)}; `seat`: the
## clean takes for your own ears (audio/radio/seat/<id>.wav: + drag_stream, bite_stream). {} when
## they have none (or a generated pilot flies the slot): the generic EatenVox pool. Recording
## soldier_in_<cs>_drag / _bite for another pilot is all it takes to give them theirs.
static func soldier_lines(cs: String, seat := false) -> Dictionary:
	var r = Game.radio
	if r == null or cs == "" or PilotGen.covers(cs):
		return {}
	var out := {"cs": cs, "drag": "soldier_in_%s_drag" % cs, "bite": "soldier_in_%s_bite" % cs}
	if not (r.EVENTS.has(out["drag"]) and r.EVENTS.has(out["bite"])):
		return {}
	var len := 0.0
	if seat:
		for k in ["drag", "bite"]:
			var path := "res://audio/radio/seat/%s.wav" % out[k]
			if not ResourceLoader.exists(path):
				return {}
			out[k + "_stream"] = load(path)
		len = (out["drag_stream"] as AudioStream).get_length()
	else:
		len = r.line_length(out["drag"])
		if len <= 0.0 or r.line_length(out["bite"]) <= 0.0:
			return {}
		len -= r.LEAD_IN  # (as heard: the radio skips the baked click)
	var cut: Array = r.CUT.get(out["drag"], [])
	var pull: float = (float(cut[1]) if seat else float(cut[0])) if not cut.is_empty() else len - 0.3
	out["pull"] = clampf(pull, CockpitDeath.CHEW_T + 1.0, maxf(len, CockpitDeath.CHEW_T + 1.0))
	out["dur"] = float(out["pull"]) + SOLDIER_BITE_T
	return out


## How long the drag-out runs for a scream of `len` seconds (cut off by the bite partway in).
## The begging and the drag-out, then BITE_T of the bite scream before it's cut dead.
## Never longer than the plea itself (a short take would leave a silence before the bite).
static func length_for(len: float) -> float:
	if len <= 0.0:
		return 3.5 + BITE_T
	return minf(clampf(len * 0.55, 3.0, 4.5), maxf(len - 0.3, 1.5)) + BITE_T


## Seconds of `id` as `cs` will say it: their recorded take, or a generated pilot's own stand-in.
static func scream_length(cs: String, id: String) -> float:
	if PilotGen.covers(cs):
		var g = PilotRadio.line_for(id, cs, false)  # (a check: the scream itself picks when it goes out)
		if g is Array and not g.is_empty() and g[0] != null:
			return PilotVoice.secs(g[0])
	return Game.radio.line_length(id) if Game.radio else 0.0


## Put a breach scream on the air for `cs` (urgent): a generated pilot's own take when their
## voice has one, else another of their own screams (never the slot's recorded take: that's a Zero
## wing pilot's voice coming out of someone else's cockpit).
const OWN_SCREAMS := ["breach_plea", "bite_scream", "eaten", "breached", "lasered", "panic"]


static func say_scream(cs: String, id: String) -> void:
	var r = Game.radio
	if r == null or not r.EVENTS.has(id):
		return
	if PilotGen.covers(cs):
		var g = PilotRadio.line_for(id, cs)
		if not (g is Array and not g.is_empty()):
			for cat in OWN_SCREAMS:
				g = PilotRadio.build(int(cs), cat)
				if not g.is_empty():
					break
		if g is Array and not g.is_empty():
			r.say(id, cs, String(g[1]), true, false, g[0])
		else:
			LogBatch.out("BREACH %s: generated pilot %s has no scream of their own for %s: silent" % [id, cs, id])
		now_on_air()
		return
	r.event(id, true, true)
	now_on_air()


## An urgent line just queued goes out this tick, not on the radio's next one (a breach line
## lands on the frame it belongs to).
static func now_on_air() -> void:
	if Game.radio:
		Game.radio.update(0.0)


## Lines about the victim that are stale now they're being eaten ("Two's down! Hold on!").
static func _drop_stale(cs: String) -> void:
	var r = Game.radio
	if r == null:
		return
	r.queue = r.queue.filter(func(q): return not (String(q[0]) in ["react_down_%s" % cs, "react_panic_%s" % cs, "downed_%s" % cs, "onme_%s" % cs]))


## The bite: a wordless scream that chokes into gargling, cut into static (loud + clear).
static func bite_for(cs: String) -> String:
	var r = Game.radio
	var id := "me_breached_bite" if cs == "ME" else "breached_%s_bite" % cs
	return id if r != null and r.EVENTS.has(id) else ""


## `victim` is breached: its hatch is torn open and it's over in `dur` seconds. Sends the event
## to the other machines unless it came from one.
## `screams`: the bite scream goes out at the first bite (a story's own scripted scream: false).
## `pod`: the victim's ejected, landed pod (pod_of), not their machine.
static func begin(victim, dur: float, kind := "", send := true, screams := true, pod := false) -> void:
	if inst == null or victim == null:
		return
	inst._begin(victim, dur, kind, send, screams, pod)


## The victim's landed pod (the player's LastResort.epod, a wingman's or a remote pilot's own), or null.
static func pod_of(victim) -> Node3D:
	if victim == null:
		return null
	var n = null
	if victim == Game.player:
		var lr = Game.get("last_resort")
		n = lr.epod if lr != null and is_instance_valid(lr) else null
	elif victim.get("_pod") != null:
		n = victim.get("_pod")
	return n if n is Node3D and is_instance_valid(n) else null


## What's at a landed pod to get the pilot out: Tank-class gnawing at it, else the nearest there.
static func pod_kind(victim) -> String:
	if victim == Game.player:
		var lr = Game.get("last_resort")
		if lr != null and is_instance_valid(lr) and int(lr.pod_clingers) > 0:
			return "tank"
	return pick_kind(victim)


## Another machine's breach (main.gd _on_fx "breach").
static func on_fx(_at: Vector3, b: Vector3) -> void:
	if inst == null:
		return
	var slot := int(b.x)
	if slot == Net.my_slot or not inst.m.remotes.has(slot):
		return
	var v = inst.m.remotes[slot]
	var soldier := (int(b.z) & 1) == 1
	var pod := (int(b.z) & POD_BIT) != 0
	inst._begin(v, b.y, "soldier" if soldier else "tank", false, true, pod, _at)
	if not Net.is_human(slot):  # an AI wingman the host flies: its open mic plays here too
		var cs := String(v.callsign)
		if not soldier or pod:  # (out of the pod, either kind drags them out: the drag-out's scream)
			say_scream(cs, scream_for(cs))
		elif not soldier_lines(cs).is_empty():
			say_scream(cs, soldier_lines(cs)["drag"])  # (their own plea; SoldierInCam the scream and the cut)


func _begin(victim, dur: float, kind: String, send: bool, screams := true, pod := false, at := Vector3.INF) -> void:
	for a in acts:
		if a.slot == int(victim.slot):
			return
	var a := Act.new()
	a.victim = victim
	a.slot = int(victim.slot)
	a.cs = String(victim.callsign) if victim.get("callsign") != null else "%02d" % int(victim.slot)
	a.mine = victim == m.player
	a.pod = pod
	if pod:
		# (the pod: its own node if this machine has it, else where the fx says it is, facing the victim's way)
		a.pod_node = pod_of(victim)
		a.pod_at = at if at.is_finite() else (victim.pos as Vector3)
		a.pod_yaw = float(victim.get("yaw")) if victim.get("yaw") != null else 0.0
		a.model = a.pod_node if a.pod_node != null else (m.player_model if a.mine else victim.get("model"))
		if a.model == null or not is_instance_valid(a.model):
			return
	else:
		a.model = m.player_model if a.mine else victim.get("model")
		if a.model == null or not is_instance_valid(a.model) or a.model.get("torso") == null:
			return
	a.dur = maxf(dur, 1.5)
	a.screams = screams
	a.kind = kind if kind != "" else (pod_kind(victim) if pod else pick_kind(victim))
	if a.mine and not pod and HatchCam.inst != null and HatchCam.inst.kind != "":
		a.kind = HatchCam.inst.kind  # (the one that's been at the hatch all along)
	if _force_kind != "" and send:
		a.kind = _force_kind  # (tests: --breachkind=tank|soldier)
	a.label = _label(a.cs, a.slot)
	if send:
		Net.send_fx("breach", victim.pos, Vector3(a.slot, a.dur, (1 if a.kind == "soldier" else 0) + (POD_BIT if pod else 0)))
	if a.kind == "soldier" and SoldierInCam.inst != null and not pod:
		# A Soldier-class squeezes in after them instead (no drag-out): yours is CockpitDeath's, anyone
		# else's SoldierInCam's (their cockpit camera's inset; the wing's reactions go with it).
		if not a.mine:
			_drop_stale(a.cs)
			_schedule_reacts(a)
			SoldierInCam.inst.begin(victim, a.dur, a.label, a.reacts, _wants_inset(a))
		return
	_build(a, _look_of(victim))
	acts.append(a)
	if pod:
		pod_log["scenes"] += 1
	if not pod and a.model.has_method("set_hatch_clear"):
		a.model.set_hatch_clear(true)  # (only the drag-out's own BETA at the hatch)
	if not a.mine:
		_drop_stale(a.cs)
	blog("VISUAL breach %s (%s%s): hatch torn, %.2f s to the end, bite at +%.2f" % [a.label, a.kind, ", pod" if pod else "", a.dur, _pull_end(a)])
	_schedule_reacts(a)
	if pod and not a.reacts.is_empty():
		pod_log["reacts"] += 1
	if m.shots_dir != "" or pod:
		LogBatch.out("BREACH SCENE %s (%s%s) %.1f s at %.1f s, %d m from me%s" % [a.label, a.kind, ", the pod" if pod else "", a.dur, m.mission_t, int(_dist(a)),
			", the inset" if _wants_inset(a) else ""])
	if _wants_inset(a):
		if _shown == null:
			_open_inset(a)
		elif _waiting.size() < 1:
			_waiting.append(a)


static func pick_kind(victim) -> String:
	if int(victim.get("latched") if victim.get("latched") != null else 0) > 0:
		return "tank"  # what's clinging to the hull is Tank-class
	var sw = Game.swarm
	if sw != null:
		var c: Dictionary = sw.nearest_active(victim.pos, 60.0)
		if not c.is_empty():
			return "soldier" if Swarm.bkind(c) == "warrior" else "tank"
	return "tank" if randf() < 0.7 else "soldier"


## "HOTARU-03": the mission's wing name and the victim's number.
func _label(cs: String, slot: int) -> String:
	var wing := "ZERO"
	var r = m.radio
	if r != null:
		var wid := String(r.get("_wing_id")) if r.get("_wing_id") != null else "ZERO"
		var wd: Dictionary = r.CS.get("wings", {}).get(wid, {}) if r.get("CS") != null else {}
		wing = String(wd.get("en", wid)).to_upper()
	var n := slot
	if cs.begins_with("S") and cs.substr(1).is_valid_int():
		n = int(cs.substr(1))
	return "%s-%02d" % [wing, n]


func _dist(a: Act) -> float:
	return (a.victim.pos as Vector3).distance_to(m.player.pos)


func _wants_inset(a: Act) -> bool:
	if a.mine:
		return false
	var d := _dist(a)
	return d < NEAR_M or (Game.wing.has(a.victim) and d < LINK_M)


## The pilot's chibi look: the player's own, the cast's (Hotaru Flight, the Zero wing's three),
## a generated pilot's (any `look` on the wingman), else a plain suit by slot.
func _look_of(v) -> Dictionary:
	return PilotFigure.look_of(v)  # (the player: Pilots.flying_look, a story's premade pilot too; generated wingmates)


## The Zero wing's three as the lounge draws them (lounge.gd WINGMATES).
const WING_LOOKS := {
	"01": {"head": "human", "hair_style": 4, "hair": "#7a2230", "skin": 1, "eyes": "#d0a030", "suit": "#c0392b"},
	"02": {"head": "human", "hair_style": 1, "hair": "#e8e6f0", "skin": 0, "eyes": "#c0392b", "suit": "#2c6ac0"},
	"03": {"head": "human", "hair_style": 0, "hair": "#2a2320", "skin": 1, "eyes": "#e0a020", "suit": "#e08a20"},
}


## The wing hears it: one screams the victim's name (or tries to shoot it off), a moment later
## another begs them all to stop listening, sobs or chokes.
func _schedule_reacts(a: Act) -> void:
	var r = m.radio
	if r == null or a.mine or (is_instance_valid(a.victim) and TsfFight.is_hostile(a.victim)):  # (an enemy pilot dragged out: no mate of ours)
		return  # (your own: the wing's grief call, after the black: main.gd _on_died)
	var who: Array = []
	for w in Game.wing:
		if w == a.victim or not w.alive or Net.is_human(int(w.slot)):
			continue
		if r.EVENTS.has("react_breach_%s_shoot" % w.callsign) or PilotGen.covers(String(w.callsign)):
			who.append(String(w.callsign))
	if who.is_empty():
		return
	who.shuffle()
	var first: String = who[0]
	var named := "react_breach_%s_to_%s" % [first, a.cs]
	if PilotGen.covers(first):
		# (a generated pilot: PilotRadio screams the eaten mate's name, then their own grief. Not the
		# react_breach_* stand-in: the pool maps it to c_grief, the lines for YOUR death, "Taka-4, answer
		# me!": the Developer 2026-11-20, 02 eaten and 01 screaming "noooo 04 noooo")
		named = "pg_dead:%d:%d" % [int(first), a.slot]
	elif PilotGen.covers(a.cs) or Net.is_human(a.slot):
		# Zero wing's takes scream only Zero wing's names: a generated pilot (or a human) flying
		# that slot gets the wordless sob, as in main.gd _wing_grief.
		named = ""
	# After the bite: the scream is cut and the static's gone (the bite scream clears the air
	# while it lasts), then the wing breaks.
	a.reacts.append([a.dur + 0.3, named if named != "" and (named.begins_with("pg_") or r.EVENTS.has(named)) else "react_breach_%s_%s" % [first, ["sob", "listen"].pick_random()]])
	var second: String = who[1] if who.size() > 1 else first
	if PilotGen.covers(second):
		if second != first:  # (the first's own grief already follows their scream)
			a.reacts.append([a.dur + 1.5, "pg_cat:%d:wingdown" % int(second)])
		return
	a.reacts.append([a.dur + 1.5, "react_breach_%s_%s" % [second, ["listen", "sob", "retch"].pick_random()]])


# --- the puppets ---

func _build(a: Act, look: Dictionary) -> void:
	a.root = Node3D.new()
	a.root.name = "Breach_%s" % a.cs
	m.world_root.add_child(a.root)
	a.root.top_level = true  # (placed in render space every frame)
	# The BETA.
	var pup := make_beta(a.kind, true)
	a.pup = pup
	a.beta = pup["node"]
	if a.kind == "tank":
		a.mat = (a.beta.get_child(0) as MeshInstance3D).material_override
	a.jaw = pup["jaw"]
	a.arms = pup["arms"]
	a.root.add_child(a.beta)
	# The pilot.
	a.fig = _figure(look, a.parts)
	a.fig.visible = false
	a.root.add_child(a.fig)
	if a.pod:
		_pod_hole(a)


## The pod's front plate torn off: a black hole in the block's face, its ragged bent edges (placed on the pod every
## frame, _animate). Boxes, as the cockpit's torn hull.
func _pod_hole(a: Act) -> void:
	a.hole = Node3D.new()
	a.root.add_child(a.hole)
	a.hole.visible = false
	_box(a.hole, Vector3(1.05, 0.85, 0.04), Vector3.ZERO, _mat(Color(0.03, 0.025, 0.03)))
	var steel := _mat(Color(0.3, 0.32, 0.35))
	var edge := _mat(Color(0.75, 0.72, 0.66))
	for i in 7:
		var ang := TAU * float(i) / 7.0 + 0.3
		var sh := Node3D.new()
		sh.position = Vector3(cos(ang) * 0.6, sin(ang) * 0.48, -0.08)
		sh.rotation = Vector3(sin(ang) * 0.9, -cos(ang) * 0.9, ang)
		a.hole.add_child(sh)
		_box(sh, Vector3(0.42, 0.22, 0.04), Vector3.ZERO, steel)
		_box(sh, Vector3(0.38, 0.03, 0.05), Vector3(0, 0.1, 0.0), edge)


## A puppet BETA (also HatchCam's, inside and outside the player's own machine): the Tank-class
## mesh in the swarm rig's cling mode (its own jaw and human hands bite and grip) or the
## Soldier-class with a jaw and long arms to pitch. {"node", "jaw", "arms"}; front faces -Z.
static func make_beta(kind: String, hands := false) -> Dictionary:
	if kind != "tank" and BetaMeshes.soldier_v2_on():
		return _soldier_v2_puppet()
	var node := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _beta_mesh(kind)
	if kind == "tank":
		mi.material_override = BetaMeshes.cling_material()  # (the swarm rig's cling mode: gripping, biting)
		(mi.material_override as ShaderMaterial).set_shader_parameter("munch", 0.0)  # (placed by the caller, not eating the hull)
	elif Game.swarm != null and (Game.swarm._mats as Dictionary).has("warrior"):
		mi.material_override = _warrior_mat()  # the swarm's own skin (chitin, mottle, pits: beta_detail), no walk cycle
	else:
		var bm := StandardMaterial3D.new()
		bm.vertex_color_use_as_albedo = true
		bm.vertex_color_is_srgb = true
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		mi.material_override = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	# A jaw that drops and snaps over the mouth (generic: whatever the model's own mouth is).
	var jaw := Node3D.new()
	node.add_child(jaw)
	var arms: Array = []
	if kind == "tank":
		# (its own jaw bites in the rig's cling mode: this only marks the mouth, the abdomen's front)
		jaw.position = (BetaMeshes.TANK2_MOUTH if BetaMeshes.tank_v2_on() else Vector3(0, 0.85, -1.1) * BetaMeshes.TANK_SCALE) * float(Swarm.SIZE_K["tank"])
	else:
		# (at its mouth: the old mushroom head's, or the 2026-10 Warrior's human lower face)
		jaw.position = Vector3(0, 1.98, -0.35) if BetaMeshes.old_look() or BetaMeshes.soldier_old() else BetaMeshes.W_MOUTH + Vector3(0, -0.03, 0.12)
		_box(jaw, Vector3(0.34, 0.1, 0.3), Vector3(0, -0.05, -0.12), _mat(Color(0.35, 0.05, 0.06)))
		_box(jaw, Vector3(0.3, 0.06, 0.06), Vector3(0, 0.02, -0.26), _mat(Color(0.95, 0.92, 0.85)))
		# Long pale arms that reach into the cockpit and hold the pilot up to the mouth.
		var pale := _mat(Color(0.86, 0.82, 0.88))
		for side in [-1.0, 1.0]:
			var sh := Node3D.new()
			sh.position = Vector3(side * 0.42, 1.7, -0.1) if BetaMeshes.old_look() or BetaMeshes.soldier_old() else Vector3(side * 0.3, 1.74, -0.12)
			node.add_child(sh)
			_box(sh, Vector3(0.14, 0.14, 1.5), Vector3(0, 0, -0.75), pale)
			_box(sh, Vector3(0.24, 0.12, 0.3), Vector3(0, 0, -1.55), pale)
			arms.append(sh)
	var reach: Array = []
	if hands and kind == "tank" and BetaMeshes.tank_v2_on():
		# (the drag-out's: its own arms folded away, these two hold the pilot to the mouth, pose_hands; the Developer
		# 2026-11-19: "the hands dont hold them")
		(mi.material_override as ShaderMaterial).set_shader_parameter("arm_hide", 2.0)
		for side in [-1.0, 1.0]:
			var parts := BetaMeshes.tank_reach(HAND_K)
			var upper := BetaMeshes.reach_copy(parts[0])
			((upper.get_child(0)) as Node3D).scale = Vector3(UPPER_K, UPPER_K, 1.0)
			((parts[0] as Node3D).get_child(0) as Node3D).scale = Vector3(FORE_K, FORE_K, 1.0)
			for n in [upper, parts[0], parts[1]]:
				node.add_child(n)
			reach.append({"side": side, "upper": upper, "fore": parts[0], "hand": parts[1]})
	return {"node": node, "jaw": jaw, "arms": arms, "reach": reach}


## The Soldier-class v2 puppet (BetaMeshes.soldier_v2_on): its own baked gape pose (arms reaching
## forward to grab, the mouth from shut to gaping: the swarm shader's SV_GAPE) instead of boxes. Its
## "jaw" marks the gaping mouth; the caller's jaw.rotation.x (0 shut .. 0.85 wide, as for the old
## puppet) opens its real mouth (_SoldierPuppet, every frame). No separate arms: its own reach in.
static func _soldier_v2_puppet() -> Dictionary:
	var node := _SoldierPuppet.new()
	# (a MultiMesh of one: the swarm shader reads INSTANCE_CUSTOM, undefined on a plain MeshInstance3D)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = BetaMeshes.warrior()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 1.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	node.mat = BetaMeshes.soldier_puppet_material()
	mi.material_override = node.mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2.0
	node.add_child(mi)
	var jaw := Node3D.new()
	jaw.position = BetaMeshes.SOLDIER2_GAPE_MOUTH
	node.add_child(jaw)
	node.jaw = jaw
	return {"node": node, "jaw": jaw, "arms": []}


class _SoldierPuppet extends Node3D:
	var mat: ShaderMaterial
	var jaw: Node3D

	func _process(_dt: float) -> void:
		if mat != null and jaw != null:
			mat.set_shader_parameter("w_gape", clampf(jaw.rotation.x / 0.85, 0.0, 1.0))


## The pilot: their 3D figure (Set4Figure, the newer model, where their look has one: the Developer 2026-11-19, "use the
## newer model"; else PilotFigure), PILOT_H tall, squirming in the grip (its "squirm" anim); this scene places it and takes
## off the parts bitten off (lose: arm_l/r, leg_l/r).
func _figure(look: Dictionary, _parts: Dictionary) -> Node3D:
	var f := Set4Figure.make(look)
	f.set("anim", "squirm")  # (the drag-out places it; it squirms in the grip on its own)
	f.scale = Vector3.ONE * (PILOT_H / float(f.get("height")))
	return f


# --- every frame ---

## --breachlog: a timing event (seconds since the first one, to the ms).
static func blog(what: String) -> void:
	if not _blog:
		return
	var now := Time.get_ticks_usec()
	if _blog_t0 < 0:
		_blog_t0 = now
	LogBatch.out("BREACHLOG %8.3f  f%-6d %s" % [(now - _blog_t0) / 1e6, Engine.get_process_frames(), what])  # (f: the rendered frame it lands on)


## --breachlog: when each radio line actually starts and stops sounding (polled every tick and
## frame), with where in its clip it started and the clip's length.
func _watch_radio() -> void:
	var r = m.radio
	if r == null:
		return
	var players: Array = [[r._player, r.current]]
	for o in r._over:
		players.append([o["p"], o["line"]])
	for i in players.size():
		var pl: AudioStreamPlayer = players[i][0]
		var line: Array = players[i][1]
		var id := String(line[0]) if pl.playing and not line.is_empty() else ""
		var was := String(_blog_ids.get(i, ""))
		if id == was:
			continue
		if was != "":
			blog("audio stop  %s" % was)
		if id != "":
			var ln := pl.stream.get_length() if pl.stream else 0.0
			blog("audio start %s  (from %.2f s of a %.2f s clip%s)" % [id, pl.get_playback_position(), ln, ", +%.0f dB" % r.LOUD[id][0] if r.LOUD.has(id) else ""])
		_blog_ids[i] = id
	var muted := AudioServer.is_bus_mute(0)
	if muted != bool(_blog_ids.get("mute", false)):
		_blog_ids["mute"] = muted
		blog("master bus %s" % ("MUTED" if muted else "unmuted"))


func _physics_process(_dt: float) -> void:
	if _blog:
		_watch_radio()


func _process(dt: float) -> void:
	if _blog:
		_watch_radio()
	var t0 := Time.get_ticks_usec()
	_clock += dt
	for i in range(acts.size() - 1, -1, -1):
		var a: Act = acts[i]
		a.t += dt
		if not is_instance_valid(a.model) or a.t > a.dur + TAIL + 0.4:
			if is_instance_valid(a.root):
				a.root.queue_free()
			if is_instance_valid(a.model) and a.model.has_method("set_hatch_clear"):
				a.model.set_hatch_clear(false)
			acts.remove_at(i)
			continue
		_animate(a, dt)
		for r in a.reacts:
			if a.t >= float(r[0]) and r.size() == 2:
				r.append(true)
				_react(String(r[1]))
	if _breachcam and not acts.is_empty() and m.chase:
		_close_cam(acts[0])
	_update_inset(dt)
	_clear_ring()
	if _prof and _shown != null:
		_prof_cpu += Time.get_ticks_usec() - t0


var _clear_on := false


## The swarm drawn held back from the hatch of the drag-out on the feed (the inset's, else your
## own, else the first): backing off over CLEAR_IN as it starts, closing in again after.
func _clear_ring() -> void:
	var a: Act = _shown
	if a == null:
		for b in acts:
			if b.mine:
				a = b
		if a == null and not acts.is_empty():
			a = acts[0]
	if a == null:
		if _clear_on:
			_clear_on = false
			RenderingServer.global_shader_parameter_set("breach_clear", Vector4.ZERO)
		return
	var k := clampf(a.t / CLEAR_IN, 0.0, 1.0) * clampf((a.dur + TAIL - a.t) / CLEAR_IN, 0.0, 1.0)
	var at := a.hatch
	RenderingServer.global_shader_parameter_set("breach_clear", Vector4(at.x, at.y, at.z, CLEAR_R * smoothstep(0.0, 1.0, k)))
	_clear_on = true


func _react(id: String) -> void:
	var r = m.radio
	if r == null or r.mourning:
		return
	if id.begins_with("pg_"):  # (a generated pilot's: "pg_dead:<slot>:<victim>" / "pg_cat:<slot>:<category>")
		var p := id.split(":")
		if p[0] == "pg_dead":
			PilotRadio.say_dead(int(p[1]), int(p[2]))
		else:
			PilotRadio.say_cat(int(p[1]), p[2])
		return
	if not r.EVENTS.has(id):
		return
	if r.current.is_empty():
		r.event(id, true, false)
	else:
		r.step_on(id)  # over the top of the scream: it carries on underneath


func _animate(a: Act, dt: float) -> void:
	var right: Vector3
	var seat: Vector3
	if a.pod:
		# The landed pod: the BETA on the ground in front of the block (its "up", the way it stands back from the
		# hatch, is the pod's front; "out", the way the pilot's hauled, is the sky), the front plate torn off.
		var px := _pod_xform(a)
		var fwd := -px.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
		a.out = Vector3.UP
		a.up = fwd
		right = a.out.cross(a.up).normalized()
		a.hatch = px * POD_HATCH
		seat = px * POD_SEAT
	else:
		var torso: Node3D = a.model.torso
		var tx := torso.global_transform.orthonormalized()
		a.out = -tx.basis.z
		a.up = tx.basis.y
		right = tx.basis.x
		a.hatch = tx * Vector3(0, 3.1, -2.05)  # the bay's mouth, on the chest's surface
		seat = tx * Vector3(0, 3.0, -0.6)
	var t := a.t
	var d := a.dur
	# 0: the hatch is torn open (fast, jerking).
	var pull_end := _pull_end(a)
	var tear_end := minf(0.5, pull_end * 0.18)
	var reach_end := minf(1.3, pull_end * 0.45)
	var k_tear := clampf(t / tear_end, 0.0, 1.0)
	if a.pod and a.hole != null:
		var hb := Basis.looking_at(-a.up, Vector3.UP)  # (the hole on the pod's face, facing out of it)
		var jag := 0.05 * sin(t * 47.0) if k_tear < 1.0 else 0.0
		a.hole.global_transform = Transform3D(hb.scaled(Vector3.ONE * maxf(0.15, k_tear + jag)), a.hatch + a.up * 0.03)
		a.hole.visible = true
	elif a.model.has_method("set_hatch"):
		var jag := 0.04 * sin(t * 47.0) if k_tear < 1.0 else 0.0
		a.model.set_hatch(clampf(0.62 * k_tear + jag, 0.0, 0.62))
	if not a.tore:
		a.tore = true
		_sfx(a, "hull_tear", 4.0)
		_sfx(a, "metal_twist", 2.0)
	if k_tear < 1.0 and Game.gore and randf() < 0.5:
		Game.gore.spark(a.hatch + Game.origin, (a.out + Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1)) * 0.6) * 9.0)
	# The BETA: perched on the chest above the hatch, facing down the chest, mouth over the bay (drag_pose: shared with the
	# flight recorder's replays).
	var bite_nod := 0.0
	if t >= pull_end - AUDIO_LEAD and not a.bite_sent:
		# The open mic: the begging stops and it's just screaming, choking, until the cut. Sent
		# AUDIO_LEAD ahead of the jaws: the radio starts it on its next tick (and a generated
		# pilot's take is assembled first), so the scream lands on the bite, not after it.
		a.bite_sent = true
		var id := bite_for("ME" if a.mine else a.cs)
		if a.screams and id != "" and (a.mine or not Net.is_human(a.slot)):
			blog("bite scream sent: %s" % id)
			if a.mine:
				m.radio.event(id, true, true)
				now_on_air()
			else:
				say_scream(a.cs, id)
	if t >= pull_end and t < d:
		a.bite_t -= dt
		if a.bite_t <= 0.0:
			a.bite_t = 0.42 if a.kind == "tank" else 0.5
			_bite(a)
		bite_nod = clampf(a.bite_t / 0.42, 0.0, 1.0)
	var po := drag_pose(a.kind, a.pod, a.hatch, a.up, a.out, right, seat, t, d, bite_nod, a.bites, a.jaw.position, float(a.fig.get("squirm_seed")))
	a.beta.global_transform = po["beta"]
	a.jaw.rotation.x = float(po["jaw"]) * 0.6
	if a.mat != null:
		a.mat.set_shader_parameter("jaw_set", float(po["jaw"]) * 1.35)  # (the Tank-class's own jaw: gaping for the pilot, the bites)
	for i in a.arms.size():
		(a.arms[i] as Node3D).rotation.x = float(po["arm"])
	a.mouth = po["mouth"]
	pose_hands(a.pup, po, a.hatch, PILOT_H)
	# The pilot: hauled out of the seat up to the mouth, squirming, then bitten down to nothing.
	if not po["held"]:
		a.fig.visible = false
		return
	if not a.grabbed:
		a.grabbed = true
		_sfx(a, "gore", 2.0)
		_sfx(a, "metal_chomp", 0.0)
	if a.finished:
		return
	a.fig.set("squirm_k", po["squirm_k"])
	a.fig.global_transform = po["fig"]
	a.fig.scale = Vector3.ONE * (PILOT_H / float(a.fig.get("height"))) * float(po["shrink"])
	a.fig.visible = true
	if t >= d and not a.finished:
		_finish(a)


## The drag-out's pose at t of d (a pod's or a machine's: hatch, up (the way the BETA stands back from it), out (the way the
## pilot's hauled), right, seat, in render space): {"beta": its transform, "jaw": 0 shut .. 0.9 gaping, "arm": the
## puppet arms' swing, "mouth", "held": the pilot in its hands yet, "fig": the pilot's transform (feet first into the
## mouth), "shrink": their scale as they're bitten down, "squirm_k"}. The live drag-out's (_animate) and the flight
## recorder's replays' (FlightReplay: the Developer 2026-11-19, "line the pilot, monsters hands etc to mouth").
static func drag_pose(kind: String, pod: bool, hatch: Vector3, up: Vector3, out: Vector3, right: Vector3, seat: Vector3, t: float, d: float,
		bite_nod: float, bites: int, jaw_local: Vector3, seed: float, org := Vector3.INF) -> Dictionary:
	if org == Vector3.INF:
		org = Game.origin  # (render space; a replay passes its own)
	var pull_end := pull_end_of(d)
	var tear_end := minf(0.5, pull_end * 0.18)
	var reach_end := minf(1.3, pull_end * 0.45)
	var lunge := 0.0
	if t < reach_end:
		lunge = clampf((t - tear_end * 0.5) / (reach_end - tear_end * 0.5), 0.0, 1.0)
	elif t < pull_end:
		lunge = 1.0 - clampf((t - reach_end) / (pull_end - reach_end), 0.0, 1.0) * 0.8
	else:
		lunge = 0.2
	var fwd := -up  # the BETA faces down the chest toward the hatch
	var pitch := lunge * 0.55 + bite_nod * 0.18
	var bb := (Basis(right, -pitch) * Basis(right, out, -fwd)).orthonormalized()
	var back := 2.4 if kind == "tank" else 1.3
	if pod:
		back = float(POD_STAND.get(kind, 2.0))
	var base := hatch + up * (back - lunge * 0.8) + out * (0.05 + 0.15 * sin(t * 13.0) * (1.0 if t < pull_end else 0.3))
	if pod:
		var gb := base + org  # (stood on the ground in front of the pod, not floating at the hatch's height)
		base.y = Terrain.height(gb.x, gb.z) - org.y - POD_DROP + 0.15 * sin(t * 13.0) * (1.0 if t < pull_end else 0.3)  # (its cling pose's legs tucked: down onto them)
	var bx := Transform3D(bb, base)
	var jaw_open := 0.0
	if t < reach_end:
		jaw_open = lunge
	elif t < pull_end:
		jaw_open = 0.9
	elif t < d:
		jaw_open = bite_nod
	var mouth := bx * jaw_local + bb.y * 0.05
	var r := {"beta": bx, "jaw": jaw_open, "arm": -0.9 * lunge + (0.25 if t >= pull_end else 0.0), "mouth": mouth, "held": false,
		"fig": Transform3D.IDENTITY, "shrink": 1.0, "squirm_k": 1.0}
	# The pilot: hauled out of the seat up to the mouth, squirming, then bitten down to nothing.
	if t < reach_end * 0.85:
		return r
	var kp := clampf((t - reach_end * 0.85) / (pull_end - reach_end * 0.85), 0.0, 1.0)
	var ease := kp * kp * (3.0 - 2.0 * kp)
	# Feet first into the mouth, the rest sticking out in front of it, squirming (eaten from the
	# feet up); on the way there, hauled up out of the bay in an arc.
	var bfwd := -bb.z
	var sink := 0.0
	if t >= pull_end:
		sink = clampf(float(bites) / 6.0, 0.0, 1.0)
	var side := out.cross(up).normalized()
	# (a little off to the side the gun cameras watch from, so the hands don't hide it all)
	var held := mouth + bfwd * (0.3 - 0.9 * sink) + side * (0.7 - 0.5 * sink)
	var at := seat.lerp(held, ease) + out * sin(kp * PI) * 1.5
	var fy := (bfwd * 0.55 + Vector3.UP * 0.85).normalized()
	if t < pull_end:
		fy = out.slerp(fy, ease).normalized()
	var fz := side.slide(fy).normalized()
	if fz.length() < 0.1:
		fz = up.slide(fy).normalized()
	var fb := Basis(fy.cross(fz).normalized(), fy, fz)
	# Squirming in its grip (bursts of struggle with pauses, weaker as it goes on and with every bite); the whole body
	# twisting against the hand a little with it.
	var sk := lerpf(1.0, 0.75, kp) * (1.0 - 0.65 * sink)
	var e := PilotFigure.squirm_effort(t, seed, sk)
	var q := t + seed
	fb = fb * Basis(Vector3.BACK, 0.16 * e * PilotFigure.noise1(q * 1.2 + 5.0)) * Basis(Vector3.RIGHT, 0.12 * e * PilotFigure.noise1(q * 1.0 + 9.0))
	r["held"] = true
	r["fig"] = Transform3D(fb, at)
	r["shrink"] = 1.0 - 0.2 * sink
	r["squirm_k"] = sk
	return r


## The drag-out puppet's own two arms (make_beta hands): from its shoulders, elbows out and down, the hands on the pilot's
## waist either side (fingers closed round it) once it has them (po: drag_pose's), else reaching for the hatch, open.
## Puppet-local, so the caller's transform of the node carries them.
static func pose_hands(pup: Dictionary, po: Dictionary, hatch: Vector3, fig_h: float) -> void:
	var reach: Array = pup.get("reach", [])
	if reach.is_empty():
		return
	var inv := (po["beta"] as Transform3D).affine_inverse()
	var k := float(Swarm.SIZE_K["tank"])
	var held := bool(po["held"])
	var fx: Transform3D = po["fig"]
	var waist := fx.origin + fx.basis.y.normalized() * fig_h * 0.5 * float(po["shrink"])
	for r in reach:
		var side := float(r["side"])
		var sh := Vector3(side * BetaMeshes.TANK2_SHOULDER.x, BetaMeshes.TANK2_SHOULDER.y, BetaMeshes.TANK2_SHOULDER.z) * k
		var at: Vector3
		if held:
			at = inv * (waist + fx.basis.x.normalized() * side * 0.32)
		else:
			at = inv * hatch + Vector3(side * 0.4, 0.3, 0.0)
		var el := sh.lerp(at, 0.5) + Vector3(side * 0.7, -0.5, 0.2) * k
		var d := (at - el).normalized()
		var wr := at - d * WRIST_BACK * k  # (the hand's origin is its wrist: the palm and claws close on the target past it)
		_seg(r["upper"], sh, el)
		_seg(r["fore"], el, wr)
		var hand: Node3D = r["hand"]
		hand.transform = Transform3D(Basis.looking_at(d, Vector3.UP) * Basis(Vector3.BACK, -side * 1.2), wr)
		for f in hand.get_children():
			if f is Node3D and not (f is MeshInstance3D):
				(f as Node3D).rotation.x = -1.25 if held else -0.2


static func _seg(n: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	if d.length() < 0.05:
		n.visible = false
		return
	n.transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.BACK), a)
	n.scale = Vector3(1, 1, d.length())
	n.visible = true


## When the pull ends and the biting starts: BITE_T before the end (half way, if it's short).
static func pull_end_of(d: float) -> float:
	return maxf(d - BITE_T, d * 0.5)


## One bite: the jaw snaps, a little blood, and the figure loses a bit more of itself.
func _bite(a: Act) -> void:
	a.bites += 1
	if a.bites == 1:
		blog("VISUAL first bite (%s, jaw snaps)" % a.label)
		if a.mine and HatchCam.inst:
			HatchCam.inst.bite()  # (first person: the drag out of the seat starts with the scream)
	if a.bites == 1:
		_sfx(a, "metal_chomp", 4.0)
		EatenVox.play(a.victim, "gurgle", -6.0, "ExplNear" if a.mine else "Radio")  # (under the bite scream: the choke)
	_sfx(a, "gore" if a.bites % 2 == 1 else "hit_flesh", 0.0)
	if a.bites % 3 == 0:
		_sfx(a, "tank_hiss" if a.kind == "tank" else "hit_flesh", -4.0)
	var lose := {2: "leg_l", 3: "leg_r", 4: "arm_l", 6: "arm_r"}
	if lose.has(a.bites):
		a.fig.call("lose", lose[a.bites])
	if Game.gore:
		var at: Vector3 = a.mouth + Game.origin
		Game.gore.burst(at, 0.35 + 0.05 * a.bites, Color(0.55, 0.06, 0.05), 4)
		if a.bites % 2 == 0:
			Game.gore.spurt(at, (a.out + Vector3(randf_range(-0.6, 0.6), 0.4, randf_range(-0.6, 0.6))).normalized())
	if _shown == a:
		_shake = 1.0


## The pod's frame (render space): its own node, else where the fx put it, level, facing the victim's way.
func _pod_xform(a: Act) -> Transform3D:
	if a.pod_node != null and is_instance_valid(a.pod_node) and a.pod_node.is_inside_tree():
		return a.pod_node.global_transform.orthonormalized()
	var at := a.pod_at
	at.y = EjectPod._floor(at) + EjectPod.REST_H
	return Transform3D(Basis(Vector3.UP, a.pod_yaw), Game.to_render(at))


## When the pull ends and the biting starts: BITE_T before the end (half way, if it's short).
func _pull_end(a: Act) -> float:
	return pull_end_of(a.dur)


func _finish(a: Act) -> void:
	blog("VISUAL eaten: the figure gone, %s" % ("black (HatchCam)" if a.mine else "radio cut + static"))
	a.finished = true
	a.fig.visible = false
	if _blog:
		_watch_radio.call_deferred()  # (the stop, logged the frame it happens)
	_sfx(a, "gore", 3.0)
	if not a.mine:  # (your own: LastResort cuts it, with the static)
		m.radio.cut(a.cs)  # dead, mid-scream...
		if not Net.is_human(a.slot) and m.audio != null:
			m.audio.static_burst()  # ...into static
	if Game.gore:
		Game.gore.burst(a.mouth + Game.origin, 1.0, Color(0.55, 0.06, 0.05), 12)
		Game.gore.mist(a.mouth + Game.origin, 1.4, Color(0.5, 0.05, 0.05))


func _sfx(a: Act, sound: String, db: float) -> void:
	var sfx = Game.sfx
	if sfx == null:
		return
	var d := 0.0 if a.mine else _dist(a)
	sfx.play(sound, db, 0.06, d)
	if _shown == a and d > 60.0:
		sfx.play(sound, db - 16.0, 0.06, 0.0, 0.9)  # through the datalink feed: thin and close


## --breachcam (tests): the chase camera close on the drag-out.
func _close_cam(a: Act) -> void:
	var c: Camera3D = m.chase_cam
	c.global_transform = _feed_xform(a, Vector3.ZERO)
	c.fov = 40.0
	if "--nohud" in OS.get_cmdline_user_args():  # (tests: a clean picture of the drag-out)
		m.hud.visible = false
	if _breachwide:
		var side := a.out.cross(a.up).normalized()
		var eye := a.hatch + side * 30.0 + Vector3(0, 32, 0) + a.out * 8.0
		c.global_transform = Transform3D(Basis.looking_at((a.hatch - eye).normalized(), Vector3.UP), eye)
		c.fov = 55.0


# --- the inset ---

var _shake := 0.0


func _open_inset(a: Act) -> void:
	_shown = a
	if a.pod:
		pod_log["insets"] += 1
	_make_inset()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	inset.visible = true
	if m.shots_dir != "":
		LogBatch.out("BREACH INSET on: %s at %.1f s" % [a.label, m.mission_t])


## The inset's viewport, camera and screen: made once (at setup) and kept, hidden and not drawn while no breach is up
## (perf audit 2026-10-19).
func _make_inset() -> void:
	if vp == null:
		vp = SubViewport.new()
		vp.world_3d = m.world_vp.find_world_3d()
		vp.size = INSET_RES
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		vp.positional_shadow_atlas_size = 0
		vp.use_occlusion_culling = false
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
		cam = Camera3D.new()
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cam.near = 0.3
		cam.far = 400.0  # (a close shot: nothing past the fog matters, fewer draws)
		cam.fov = 40.0
		cam.cull_mask = m.sensor_cam.cull_mask & ~2  # (no first-person arms)
		vp.add_child(cam)
		cam.current = true
		inset = Control.new()
		inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inset.set_anchors_preset(Control.PRESET_FULL_RECT)
		_tex = TextureRect.new()
		_tex.texture = vp.get_texture()
		_tex.texture_filter = UiScale.filter()  # (hard pixels on the pixel presets)
		_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_tex.stretch_mode = TextureRect.STRETCH_SCALE
		_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_feed_mat = ShaderMaterial.new()
		_feed_mat.shader = _feed_shader()
		_tex.material = _feed_mat
		inset.add_child(_tex)
		_over = Control.new()
		_over.set_anchors_preset(Control.PRESET_FULL_RECT)
		_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_over.draw.connect(_draw_over)
		inset.add_child(_over)
		inset.visible = false
		m.hud.add_child(inset)  # (hides with the HUD)
		if _prof:
			RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)


func _close_inset() -> void:
	if m.shots_dir != "" and _shown != null:
		LogBatch.out("BREACH INSET off: %s at %.1f s" % [_shown.label, m.mission_t])
	_shown = null
	if vp != null:  # (kept for the next one: hidden, not drawn)
		inset.visible = false
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	while not _waiting.is_empty():
		var nxt: Act = _waiting.pop_front()
		if acts.has(nxt) and nxt.t < nxt.dur - 1.5:
			_open_inset(nxt)
			break


func _update_inset(dt: float) -> void:
	if _shown == null:
		return
	var a := _shown
	if not acts.has(a) or a.t > a.dur + TAIL:
		_close_inset()
		return
	var on: bool = m.hud.is_visible_in_tree()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on:
		return
	_shake = maxf(_shake - dt * 4.0, 0.0)
	# A gun camera on the hatch from a wingmate's machine: off to one side, a little above,
	# drifting slowly in, jolting with each bite.
	var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (0.06 + 0.25 * _shake)
	cam.global_transform = _feed_xform(a, j)
	var r := inset_rect()
	_tex.position = r.position
	_tex.size = r.size
	UiScale.fit(vp, r.size, INSET_RES)
	var lost := clampf((a.t - a.dur) / 0.35, 0.0, 1.0)
	_feed_mat.set_shader_parameter("t", _clock)
	_feed_mat.set_shader_parameter("lost", lost)
	_feed_mat.set_shader_parameter("noise", 0.16 + 0.1 * _shake + 0.2 * clampf((a.t - a.dur + 1.0), 0.0, 1.0))
	_over.queue_redraw()
	if _prof:
		_prof_report(dt)


## The gun camera's view of the hatch: off to one side, a little above, drifting slowly in; once
## the pilot's in its hands, round in front of its face and above it (however the machine lies),
## on its mouth and the pilot going into it.
func _feed_xform(a: Act, jitter: Vector3) -> Transform3D:
	var side := a.out.cross(a.up).normalized()
	var k := clampf(a.t / maxf(a.dur, 0.1), 0.0, 1.0)
	var eye := a.hatch + a.out * lerpf(6.0, 4.5, k) + side * lerpf(9.0, 7.0, k) - a.up * 3.0 + Vector3(0, 2.0, 0)
	if a.pod:  # (off to the pod's side, out in front of it and a little up: the block, its torn face and the BETA at it)
		eye = a.hatch + a.up * lerpf(3.0, 2.6, k) + side * lerpf(8.5, 6.5, k) + Vector3(0, lerpf(2.6, 2.0, k), 0)
	var look := a.hatch.lerp(a.mouth, 0.6) + a.out * 0.5
	var pe := _pull_end(a)
	var f := smoothstep(minf(1.3, pe * 0.45) * 0.7, pe * 0.85, a.t)  # (from the grab to the mouth)
	if f > 0.0:
		var bf := -a.beta.global_basis.z
		bf.y = 0.0
		bf = bf.normalized() if bf.length() > 0.2 else Vector3(side.x, 0.0, side.z).normalized()
		var bs := Vector3(-bf.z, 0.0, bf.x)
		# Out off the chest (the open side: nothing of the machine between) and a little round in
		# front of its face; lying face down there's no open side: from above, in front.
		var face := a.mouth + a.out * 4.0 + bf * 6.0 + bs * 1.4 + Vector3(0, 1.0, 0)
		if a.out.y < -0.2:
			face = a.mouth + bf * 6.8 + bs * 2.6 + Vector3(0, 4.2, 0)
		var at := a.mouth.lerp(a.fig.global_position, 0.35) if a.fig.visible else a.mouth
		eye = eye.lerp(face, f)
		look = look.lerp(at, f)
	var g := Terrain.height(eye.x + Game.origin.x, eye.z + Game.origin.z) - Game.origin.y + 1.5
	eye.y = maxf(eye.y, g)
	return Transform3D(Basis.looking_at((look + jitter - eye).normalized(), Vector3.UP), eye)


## Bottom right, 4:3, a sixth of the screen's width (HatchCam's is the bottom-left one).
func inset_rect() -> Rect2:
	var sz: Vector2 = m.hud.size
	var w := clampf(sz.x * 0.175, 200.0, 420.0)
	var h := w * 0.75
	# Left of the damage paperdoll, under the altitude tape, clear of the rifle readout.
	return m.hud.inset_place(Rect2(Vector2(sz.x * 0.852 - w, sz.y * 0.885 - h), Vector2(w, h)))


func _draw_over() -> void:
	if _shown == null:
		return
	var a := _shown
	var f: Font = Game.font
	var r := inset_rect()
	var lost := a.t >= a.dur
	var col := Color(1.0, 0.25, 0.2) if lost else Color(0.55, 0.95, 0.65)
	var dim := Color(col.r, col.g, col.b, 0.55)
	_over.draw_rect(r.grow(2.0), Color(0, 0, 0, 0.6), false, 3.0)
	_over.draw_rect(r, col, false, 1.5)
	var fs := clampi(int(r.size.x / 20.0), 11, 17)
	_over.draw_rect(Rect2(r.position + Vector2(0, -fs - 8), Vector2(r.size.x, fs + 8)), Color(0, 0, 0, 0.65))
	_over.draw_string(f, r.position + Vector2(6, -6), Lang.t("DATALINK - %s" % a.label), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 70, fs, col)
	if fmod(_clock, 1.0) < 0.6 and not lost:
		_over.draw_circle(r.position + Vector2(r.size.x - 44, -fs * 0.5 - 4), 4.0, Color(1, 0.15, 0.1))
		_over.draw_string(f, r.position + Vector2(r.size.x - 36, -6), Lang.t("REC"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, Color(1, 0.3, 0.25))
	var tc := a.t
	_over.draw_string(f, r.position + Vector2(6, fs + 4), "%02d:%05.2f" % [int(tc / 60.0), fmod(tc, 60.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3, dim)
	var status := "SIGNAL LOST" if lost else (("POD BREACHED" if a.pod else "HATCH BREACHED") if a.t < a.dur * 0.3 else "PILOT EXTRACTED BY BETA")
	if lost or fmod(_clock, 0.8) < 0.55:
		_over.draw_string(f, Vector2(r.position.x, r.end.y - 8), Lang.t(status), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


func _prof_report(dt: float) -> void:
	_prof_n += 1
	_prof_t += dt
	_prof_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	if _prof_t < 1.0:
		return
	LogBatch.out("PROF breach inset  gpu %.2fms  cpu %.3fms  draws %d  (%dx%d)" % [_prof_gpu / _prof_n, _prof_cpu / 1000.0 / _prof_n,
		RenderingServer.viewport_get_render_info(vp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		vp.size.x, vp.size.y])
	_prof_t = 0.0
	_prof_n = 0
	_prof_gpu = 0.0
	_prof_cpu = 0


static var _shader: Shader


## Grain, scanlines, a rolling bar, line jitter, a washed-out green-grey; `lost` fades to static.
static func _feed_shader() -> Shader:
	if _shader != null:
		return _shader
	_shader = Shader.new()
	_shader.code = """
shader_type canvas_item;
uniform float t = 0.0;
uniform float noise = 0.18;
uniform float lost = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	float line = floor(uv.y * 240.0);
	uv.x += (h(vec2(line, floor(t * 24.0))) - 0.5) * (0.004 + 0.05 * lost);
	vec3 c = texture(TEXTURE, uv).rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(g), c, 0.4) * vec3(0.86, 1.0, 0.88) * 1.1;
	float n = h(floor(UV * vec2(320.0, 240.0)) + vec2(floor(t * 30.0) * 7.31, 0.0));
	c += (n - 0.5) * noise;
	c *= 0.8 + 0.2 * step(0.5, fract(UV.y * 120.0));
	c *= 0.92 + 0.08 * smoothstep(0.0, 0.06, abs(fract(UV.y - t * 0.21) - 0.5));
	c = mix(c, vec3(n * 0.9), lost);
	c *= 1.0 - 0.45 * pow(length(UV - 0.5) * 1.3, 2.0);
	COLOR = vec4(c, 1.0);
}
"""
	return _shader


static var _wmat: ShaderMaterial


## The Soldier-class's material from the swarm (shaders/swarm.gdshader: its surface detail and
## lighting, as in the herd) with the walk cycle off: this scene moves its breachers itself.
static func _warrior_mat() -> ShaderMaterial:
	if _wmat == null:
		_wmat = (Game.swarm._mats["warrior"] as ShaderMaterial).duplicate() as ShaderMaterial
		_wmat.set_shader_parameter("gait_on", 0.0)
	return _wmat


## For the mission's pipeline warm-up (main._warmup, scripts/warmup.gd): what a breach first draws mid-fight, so the
## first one builds no pipeline (perf audit 2026-10-19: Morishita's, 2-4 pipelines and a 41-51 ms frame). The drag-out's
## Tank-class (a plain mesh in the swarm shader's cling rig, not the swarm's MultiMesh), the Soldier-class puppet
## (SoldierInCam's), the cockpit diorama's boxes and sky, and a bitten limb's stump (PilotFigure). The pilot's own
## figure: warm_figure().
static func warm_items() -> Array:
	var out := [[_beta_mesh("tank"), BetaMeshes.cling_material()]]
	if BetaMeshes.tank_v2_on():
		out += BetaMeshes.reach_items()  # (the hands it holds the pilot in)
	if BetaMeshes.soldier_v2_on():
		out.append([BetaMeshes.warrior(), BetaMeshes.soldier_puppet_material(), true, true])
	elif Game.swarm != null and (Game.swarm._mats as Dictionary).has("warrior"):
		out.append([_beta_mesh("warrior"), _warrior_mat()])
	out.append([BoxMesh.new(), _mat(Color(0.12, 0.13, 0.15))])
	out.append([QuadMesh.new(), PropDetail.daylight(Color(0.75, 0.78, 0.8))])
	out += PilotFigure.warm_items()
	return out


## A pilot figure for the warm-up's sweep (the breach's and the cockpit camera's figures: skinned, their own materials).
static func warm_figure() -> Node3D:
	var f := PilotFigure.new()  # (not make(): no randf drawn, the mission's random sequence untouched)
	f.setup(PilotFigure.look_of(Game.player) if Game.player != null else {})
	return f


static func _beta_mesh(kind: String) -> Mesh:
	if not _meshes.has(kind):
		_meshes[kind] = BetaMeshes.tank() if kind == "tank" else BetaMeshes.warrior()
	return _meshes[kind]


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


static func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	PropDetail.std(mat, "metal", 1.0)  # (painted steel: scripts/prop_detail.gd)
	_mats[key] = mat
	return mat


static func _col(v, fallback: Color) -> Color:
	if v is Color:
		return v
	if v is String and String(v) != "" and Color.html_is_valid(String(v)):
		return Color.html(String(v))
	return fallback
