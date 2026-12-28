class_name MpView
## THE HOST'S VIEW RULE (Ripzoid's suggestion on Discord 2026-12-18, "an option when hosting for all players to only be able to
## play in first person or in third person"; the Developer: "Build it", for 0.7.9). GAMEPLAY > VIEW IN MULTIPLAYER:
##   ANY      every pilot switches as ever (F3 cockpit -> rear -> side -> front, F4 high)
##   FIRST    the cockpit only: F3 / F4 do nothing in a sortie (a toast says why)
##   THIRD    the outside views only: a sortie starts in the rear chase camera, F3 goes rear -> side -> front -> rear, F4 high <-> rear
## Multiplayer only, the host's setting as it stood when the session was made (Net.host -> host_begins), in the base's record
## (Pilots.server[KEY]) that every guest has a copy of, as THE CAUSALITY GLITCH's. Solo: always ANY.
## The game's own outside shots (out of the machine, ejection, the mission's cut-ins: Main._outside / cinema) and anything once the
## pilot is dead (the death sequence, spectating a wingmate's cockpit) are never touched: tick() holds the view only while you fly.
## Tests: --mp-view=first / third (any role, as --causality); --mp-view-host=first / third (the host's setting for the session it
## makes, as if picked on the settings page: tools/iso_mp_test.sh HOST_EXTRA=...); --mp-view-test presses F3 and F4 and logs the view.

const KEY := "mp_view"
enum {ANY, FIRST, THIRD}
const NAMES := ["ANY", "FIRST PERSON ONLY", "THIRD PERSON ONLY"]


static func read(v: Variant) -> int:
	return clampi(int(v), ANY, THIRD) if v is int or v is float else ANY


static var _forced := -2  # (--mp-view=..., read once: -1 none)


## The rule in force now.
static func rule() -> int:
	if _forced == -2:
		_forced = -1
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--mp-view="):
				_forced = {"first": FIRST, "third": THIRD}.get(a.substr(10), ANY)
	if _forced >= 0:
		return _forced
	if Net.role == "solo":
		return ANY
	return read(Pilots.server.get(KEY, ANY))


## Net.host: the session is made with the host's setting as it stands (Causality.host_begins saves the record after).
static func host_begins() -> void:
	var v := Game.mp_view
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mp-view-host="):
			v = {"first": FIRST, "third": THIRD}.get(a.substr(15), ANY)
	Pilots.server[KEY] = v
	LogBatch.out("VIEW IN MULTIPLAYER: %s for this session (the host's setting)" % NAMES[v])


## Said when F3 / F4 meet the rule ("" none).
static func refused() -> String:
	return "VIEW: FIRST PERSON ONLY (THE HOST'S RULE)" if rule() == FIRST else ""


## Every frame of a sortie (Main._process): the view held to the rule while the pilot flies their machine.
static func tick(m: Node) -> void:
	_test(m)
	var r := rule()
	if r == ANY or m._outside or m.cinema or m.player == null or not m.player.alive or m.player.phase != "mech":
		return
	if m.embark != null and m.embark.busy():
		return  # (getting in at the start: the boarding plays in the seat)
	if (r == FIRST and m.chase) or (r == THIRD and not m.chase):
		m._toggle_chase()
		LogBatch.out("VIEW RULE: %s, view now %s" % [NAMES[r], "outside" if m.chase else "the cockpit"])


static var _test_at := -1.0
static var _test_step := 0


## --mp-view-test: from 4 s, F3 four times (rear, side, front and round), F4 twice (high and back), F3, F4; the view logged after each.
const TEST_KEYS := [&"chase_view", &"chase_view", &"chase_view", &"chase_view", &"high_view", &"high_view", &"chase_view", &"high_view"]


static func _test(m: Node) -> void:
	if _test_at == -1.0:
		_test_at = 4.0 if "--mp-view-test" in OS.get_cmdline_user_args() else -2.0
	if _test_at < 0.0 or float(m.mission_t) < _test_at:
		return
	if _test_step > 0:
		LogBatch.out("VIEW TEST after %s: chase %s high %s side %s front %s" % ["F3" if TEST_KEYS[_test_step - 1] == &"chase_view" else "F4", m.chase, m._chase_high, m._chase_side, m._chase_front])
	if _test_step >= TEST_KEYS.size():
		_test_at = -2.0
		return
	var ev := InputEventAction.new()
	ev.action = TEST_KEYS[_test_step]
	ev.pressed = true
	Input.parse_input_event(ev)
	_test_step += 1
	_test_at += 0.5
