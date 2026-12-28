class_name IsoWalker
extends Node3D
## A person walking about the iso base (the lounge port, phase 6: docs/lobby_iso_port_plan.md): a Chibi at the rooms'
## scale with their name over their head, walking a path (ChibiLobby.nav_path: round the furniture, through the
## doors, which open for them), sitting down in a chair (its seat, facing its way) and getting up again, and saying a
## line in a bubble. ChibiLobby shows a walker only in a room that's lit (the room veil).

signal arrived  # the path's end reached (and sat down, if it ended at a chair)

const SPEED := 1.25  # m/s (the player's walk)
## Sat down: back against the chair's back and down into its seat (the Developer 2026-10-30: "they kind of hover on the
## edge too high"): metres back from the seat point, and down.
const SIT_BACK := 0.09
const SIT_SINK := 0.035
var speed := SPEED  # (a follower hurries to keep up: IsoFollow)
var chibi: Chibi
var id := ""  # the roster member's id, "kurenai", "kuze", ...
var path: Array = []  # world points still to walk
var _sit_at := Vector3.INF  # the chair the path ends at
var _sit_yaw := 0.0
var seated := false
var _label: Label3D
var _bubble: Label3D
var _bubble_t := 0.0
var talk_t := 0.0
var remote := false  # (another human: IsoNet places them from their lounge state, no path of their own)
## (a guest's copy of one of the host's NPCs, the Developer 2026-12-02 "base NPC's need syncing to the hosts": where she is,
## how she faces and whether she sits are the host's (IsoNet "npc"); this machine's own life for her moves nothing.)
var puppet := false
var _pup_to := Vector3.INF
var _pup_yaw := 0.0
var _pup_sit := false
static var PUP_OLD := "--pup-old" in OS.get_cmdline_user_args()  # (tests: the old easing, to compare)
var _pup_v := 0.0  # m/s the host walks her at, from its last two places
var _pup_ms := 0
var _scale := 1.3
## Bodies (the Developer 2026-11-02: "pilots need to have collision so they dont walk over each other when entering
## briefing"): someone standing in her way, within LOOK ahead and BODY to the side, she gives way: behind someone going
## her way she falls in behind them; someone coming at her or stood still, she steps round to her right (both do, so
## they pass). Stuck GHOST s in all (a doorway jam), she walks on through rather than freeze.
const BODY := 0.42  # m: two people's centres, shoulder to shoulder
const LOOK := 0.85
const GHOST := 2.5
var _stuck := 0.0


func setup(look: Dictionary, name_text: String, sc: float, col := Color(0.85, 0.9, 1.0)) -> void:
	_scale = sc
	scale = Vector3.ONE * sc
	chibi = Chibi.new()
	chibi.setup(look)
	add_child(chibi)
	_label = _tag(name_text, 17, col)  # (small, as the old lounge's name labels: the Developer 2026-10-30)
	_label.outline_size = 6
	_label.position = Vector3(0, 1.13, 0)
	add_child(_label)
	_bubble = _tag("", 30, Color(1, 1, 1))
	_bubble.position = Vector3(0, 1.42, 0)
	_bubble.visible = false
	add_child(_bubble)


func _tag(t: String, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font = Game.font
	l.font_size = size
	l.outline_size = 10
	l.modulate = col
	l.outline_modulate = Color(0.02, 0.03, 0.05)
	l.pixel_size = 0.0028
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 105
	l.width = 900.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Walk `pts` (world points); `sit` (a chair's seat point, its yaw) to sit down at the end.
func go(pts: Array, sit := Vector3.INF, yaw := 0.0) -> void:
	if puppet:
		path = []
		arrived.emit.call_deferred()  # (whatever waits on her here goes on; the host's moves her)
		return
	if seated:
		stand_up()
		var L := get_parent()
		if not pts.is_empty() and L != null and L.has_method("nav_path"):
			pts = L.nav_path(position, pts.back())  # (the route was planned from the chair: again from where she stood up)
	path = pts.duplicate()
	_stuck = 0.0
	_sit_at = sit
	_sit_yaw = yaw
	if path.is_empty():  # (no route at all: down in the chair, or done, rather than waiting for ever)
		if sit != Vector3.INF:
			_sit()
		arrived.emit.call_deferred()


## Straight into chair (seat point, yaw): no walk (a spawn).
func sit_now(p: Vector3, yaw: float) -> void:
	if puppet:
		return
	path = []
	_sit_at = p
	_sit_yaw = yaw
	_sit()


## Up out of the chair, onto open floor by it: in front, else beside or behind (ChibiLobby.approach: a desk chair's
## front is under the desk, and stood up there she walked out through it, the Developer 2026-11-01 "pathfinding").
func stand_up() -> void:
	if not seated or puppet:
		return
	seated = false
	_label.position.y = 1.18
	_bubble.position.y = 1.42
	chibi.sitting = false
	chibi.dangle = false
	var L := get_parent()
	if L != null and L.has_method("approach"):
		position = L.approach(_sit_at, _sit_yaw)
	else:
		position = Vector3(_sit_at.x + sin(_sit_yaw) * 0.45, 0.0, _sit_at.z + cos(_sit_yaw) * 0.45)  # (the seat's front is +Z)


func _sit() -> void:
	seated = true
	_label.position.y = 0.9  # (sat down: the name just over the head, not where it'd be standing)
	_bubble.position.y = 1.12
	chibi.move = 0.0
	chibi.sitting = true
	var lift := _sit_at.y - chibi.seat_drop() * _scale  # (the seat's height over the chibi's own seated hips)
	chibi.dangle = lift > 0.03
	position = Vector3(_sit_at.x - sin(_sit_yaw) * SIT_BACK, maxf(lift - SIT_SINK, 0.0), _sit_at.z - cos(_sit_yaw) * SIT_BACK)
	rotation.y = _sit_yaw + PI  # (the seat's front is +Z, the chibi's -Z)


## A line of her own accord (the base's life, the cast's banter): on a guest it's the host's copy that says it.
func ambient(text: String) -> void:
	if not puppet:
		say(text)


## The host's word for her (IsoNet "npc"): there, facing that way, sat or stood.
func pup_set(to: Vector3, yaw: float, sit: bool, dangle: bool) -> void:
	puppet = true
	path = []
	if _pup_to == Vector3.INF or position.distance_to(to) > 3.0 or sit != _pup_sit:
		position = to
		rotation.y = yaw
		_pup_v = 0.0
	elif to.distance_to(_pup_to) > 0.01:
		var now := Time.get_ticks_msec()
		var v := clampf(to.distance_to(_pup_to) / maxf(float(now - _pup_ms) * 0.001, 0.1), 0.0, SPEED * 2.5)
		_pup_v = v if _pup_v <= 0.0 else lerpf(_pup_v, v, 0.35)  # (the packets' own jitter evened out)
		_pup_ms = now
	_pup_to = to
	_pup_yaw = yaw
	if sit != _pup_sit or sit != seated:
		_pup_sit = sit
		seated = sit
		chibi.sitting = sit
		chibi.dangle = sit and dangle
		_label.position.y = 0.9 if sit else 1.18
		_bubble.position.y = 1.12 if sit else 1.42
		if sit:
			chibi.move = 0.0


func say(text: String, secs := 0.0) -> void:
	if not remote and not puppet and id != "" and Net.online() and Net.is_host():
		Net.send_lounge("npc_say", {"id": id, "t": text, "s": secs})  # (the guests' copy of her says it too)
	_bubble.text = text
	_bubble.visible = true
	_bubble_t = secs if secs > 0.0 else 2.5 + text.length() * 0.045
	talk_t = _bubble_t


func walking() -> bool:
	return not path.is_empty()


func _process(d: float) -> void:
	if _bubble_t > 0.0:
		_bubble_t -= d
		_bubble.visible = _bubble_t > 0.0
	talk_t -= d
	chibi.talking = talk_t > 0.0
	if remote:
		return
	if puppet:
		if _pup_to != Vector3.INF and not _pup_sit:
			var gap := Vector2(_pup_to.x - position.x, _pup_to.z - position.z).length()
			# (At the host's own pace, the legs at that pace: eased eight times a second onto a place that comes five times a
			# second, she surged and coasted under a steady gait. Players 2026-12-14: "npcs kinda skate a little when walking
			# to briefing".)
			if PUP_OLD:
				position = position.lerp(_pup_to, minf(d * 8.0, 1.0))
				rotation.y = lerp_angle(rotation.y, _pup_yaw, minf(d * 10.0, 1.0))
				chibi.move = 0.55 if gap > 0.06 else 0.0
				return
			var v := maxf(_pup_v, gap * 2.0)
			var step := minf(v * d, gap)
			if gap > 0.001:
				position = position.move_toward(_pup_to, step * position.distance_to(_pup_to) / gap)
			rotation.y = lerp_angle(rotation.y, _pup_yaw, minf(d * 10.0, 1.0))
			chibi.move = clampf(v / SPEED * 0.55, 0.0, 1.0) if gap > 0.03 else 0.0
		return
	if path.is_empty():
		chibi.move = 0.0
		return
	var to: Vector3 = path[0]
	var dv := Vector3(to.x - position.x, 0.0, to.z - position.z)
	var step := speed * d
	if dv.length() <= step:
		position = Vector3(to.x, 0.0, to.z)
		path.pop_front()
		if path.is_empty():
			chibi.move = 0.0
			if _sit_at != Vector3.INF:
				_sit()
			arrived.emit()
		return
	var mv := _give_way(dv.normalized(), dv.length(), d)
	position += mv * step
	if mv.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-mv.x, -mv.z), minf(1.0, 10.0 * d))
	chibi.move = (0.55 if speed <= SPEED else 1.0) * minf(1.0, mv.length())


## Her step this frame round whoever's in her way (dir: towards the path's next point, left: how far it is): the
## direction times how much of her pace (0: she waits).
func _give_way(dir: Vector3, left: float, d: float) -> Vector3:
	var L := get_parent()
	if L == null or not ("walkers" in L) or _stuck > GHOST or (path.size() == 1 and left < 0.5):
		return dir  # (the last half metre to her chair or spot: on in)
	var best := LOOK
	var by: Node3D = null
	var their := Vector3.ZERO
	var bodies: Array = []
	bodies.append_array(L.walkers)
	if L.her != null:
		bodies.append(L.her)
	for b: Node3D in bodies:
		if b == self or not b.visible or bool(b.get_meta("hidden", false)) or (b is IsoWalker and (b as IsoWalker).seated):
			continue
		var o := Vector3(b.position.x - position.x, 0.0, b.position.z - position.z)
		var ahead := o.dot(dir)
		if ahead <= 0.0 or ahead >= best or (o - dir * ahead).length() > BODY:
			continue
		best = ahead
		by = b
	if by == null:
		_stuck = maxf(0.0, _stuck - d)
		return dir
	if by is IsoWalker and (by as IsoWalker).walking():
		var bw := by as IsoWalker
		their = Vector3(bw.path[0].x - bw.position.x, 0.0, bw.path[0].z - bw.position.z).normalized()
	if their.dot(dir) > 0.5:  # (going her way: in behind them, at their pace once close)
		_stuck += d * 0.25
		return dir * clampf((best - BODY) / (LOOK - BODY), 0.0, 1.0)
	_stuck += d
	var right := Vector3(-dir.z, 0.0, dir.x)
	for side in [right, -right]:  # (round to her right; the left if a wall's there)
		var sd: Vector3 = (dir * 0.35 + side).normalized()
		var to := position + sd * 0.3
		if L.has_method("_clear_line") and L._clear_line(Vector2(position.x, position.z), Vector2(to.x, to.z)):
			return sd
	return Vector3.ZERO
