extends RefCounted
## WATCHING WITH A WING (2026-12-24, the Developer: "free camera, especially for mission builder so players can just watch a battle
## unfold"): a player in an online custom co-op mission who picked WATCH instead of FLY on the MISSION BOARD's primed row
## (scripts/mission_board.gd). Any of the wing can, everyone included.
##
## IN THE MISSION (FreeCam: `along`): their TSF is flown by the story's autopilot with the custom missions' test pilot over it
## (scripts/custom_missions/test_pilot.gd), and the free camera is on. F6 (KeyBinds "free_camera") takes the controls and hands them
## back, as often as they like. Not as WATCH alone: the TSF can be hurt and lost like any other (one the BETA could never kill would
## hold them off the rest of the wing), it's only ever their own TSF F6 takes, and there's no stop, speed or map of the test run: the
## others are flying in real time. Lost, they're a lost pilot like any other, straight into the free camera; a respawn goes back to
## watching. They earn nothing, even after F6 (main_debrief._custom_rewards), as WATCH alone.
## NOT: in PvP; with the host's free camera off (FreeCam.RULE); for a player let into a mission already being flown (JOIN IN PROGRESS:
## there's no choice to make before it). The orbital drop, the deck start and the boarding play first, then the camera.
## NET: nothing in the mission. In the base the lounge message "watching" {on} (anyone -> all, the slot the sender's) says who watches,
## for the board, and for a custom mission's SCALE TO PLAYERS and MINIMUM PLAYERS: the host doesn't count them (player_scale.gd).
##
## TEST: --watch-along (this machine watches, straight into a mission with --op-file); --watch-f6=S (S s after the camera is up: F6
## takes the controls, 6 s later F6 hands them back); WATCHER log lines.

const Ops := preload("res://scripts/custom_missions/variant.gd")
const Pilot := preload("res://scripts/custom_missions/test_pilot.gd")

static var wants := false  # my choice for the sortie that's primed
static var others := {}  # slot -> true: who else picked it (the board's line)
static var live := false  # I'm watching the mission being flown now


## Is WATCH a choice for this mission, here? ("" yes; "-" not that kind of mission; else why not, for the board)
static func offered(mission: Dictionary) -> String:
	if not Net.online() or not Ops.flying(mission) or PvpMatch.wanted(mission):
		return "-"
	return "" if FreeCam.rule_on() else "THE HOST HAS THE FREE CAMERA OFF"


static func choose(on: bool) -> void:
	if wants == on:
		return
	wants = on
	Net.send_lounge("watching", {"on": on})
	LogBatch.out("WATCHER I %s this one" % ("watch" if on else "fly"))


## IsoNet: another pilot's choice.
static func heard(slot: int, data: Dictionary) -> void:
	LogBatch.out("WATCHER slot %d watches: %s" % [slot, data.get("on")])
	if data.get("on") is bool and data["on"]:
		others[slot] = true
	else:
		others.erase(slot)


## Nothing primed, or back in the base.
static func clear() -> void:
	wants = false
	others.clear()


## The names of everyone watching, for the board.
static func names() -> String:
	var out := PackedStringArray()
	if wants:
		out.append("YOU")
	for s in others:
		if Net.roster.has(s) and s != Net.my_slot:
			out.append(String(Net.roster[s].get("name", "?")).left(24))
	return ", ".join(out)


## FreeCam.setup, every mission: is it mine to watch? The choice is spent.
static func begins(m: Node) -> void:
	live = (wants or "--watch-along" in OS.get_cmdline_user_args()) and Net.role != "solo" and Ops.flying(m.mission_data) \
		and not PvpMatch.wanted(m.mission_data) and FreeCam.rule_on() and not Net.late and not JoinRun.joining()
	clear()
	if live:
		LogBatch.out("WATCHER %s slot %d: watching this one" % [Net.role, Net.my_slot])


## The mission is under way for my TSF: the drop, the deck start and the boarding are over.
static func ready(m: Node) -> bool:
	var p = m.player
	if m.mission_t < 0.2 or m.story == null or p == null or not p.alive or p.phase != "mech" or not m.hud.results.is_empty() or m.after_action != null:
		return false
	return m.story.orbital == null and not (m.story.carrier != null and m.story.carrier.busy()) and not (m.embark != null and m.embark.busy())


## What the test pilot asks of a test run's record (test_log.gd): when the fight began. Nothing is kept.
class NoRecord extends RefCounted:
	var fight_t := -1.0
	var unit_names := {}
	var _fight := ""

	func _init(mission: Dictionary) -> void:
		for b in (mission.get("story", {}) as Dictionary).get("beats", []):
			var id := String((b as Dictionary).get("id", "")) if b is Dictionary else ""
			if id != "" and not id.begins_with("start_"):
				_fight = id
				break

	func tick(m: Node) -> void:
		if fight_t < 0.0 and (_fight == "" or String(m.story.beat.get("id", "")) == _fight):
			fight_t = m.mission_t

	func _say(_kind: String, text: String) -> void:
		LogBatch.out("WATCHER %s" % text)


static func pilot_for(m: Node) -> RefCounted:
	var pl := Pilot.new(m, NoRecord.new(m.mission_data))
	pl.can_be_lost = true
	return pl
