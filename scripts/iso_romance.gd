class_name IsoRomance
extends LoungeRomance
## Dating in the iso base (the lounge port, phase 9: docs/lobby_iso_port_plan.md): the old lounge's LoungeRomance (the
## heart in the corner, the answer after a sortie you both survived, CLOSE, the keepsake photo, their approaches, the
## host's one-at-a-time arbitration online), with her walking over as the iso base's people walk: her roster walker
## gets up and comes to you round the furniture (IsoRoster.take, ChibiLobby.nav_path); not about the base, a walker in
## her look comes in. After the scene she lingers, then goes back to a seat.

const NEAR := 0.9  # m from you, where she stops
const WINGMATES: Dictionary = preload("res://scripts/lobby_consts.gd").WINGMATES
var _w: IsoWalker


## Is this roster member's walker with me (coming over, lingering)? IsoRoster leaves them out.
func holds(member_id: String) -> bool:
	return _w != null and is_instance_valid(_w) and not _own and _w.id == member_id


func _init(lobby) -> void:
	super(lobby)
	name = "IsoRomance"


## Her roster walker about the base ({"w"}), or {}.
func _npc_of(cid: String) -> Dictionary:
	for w: IsoWalker in L.roster.npcs.values():
		var m: Dictionary = w.get_meta("member", {})
		if not m.is_empty() and PilotGen.chat_id(m) == cid:
			return {"w": w, "member": m}
	return {}


func _walking_home(_cid: String) -> bool:
	return false


func _come_over(cid: String) -> void:
	_her_id = cid
	_scene = []
	_scene_for = cid
	if RomanceGen.is_gen(cid) and _kind == "answer":  # (their answer, written for the verdict while they walk over)
		RomanceGen.answer_scene(L, cid, Romance.verdict(cid), func(lines: Array):
			if _scene_for == cid:
				_scene = lines)
	if _kind == "approach":
		_approach_lines(cid, func(lines: Array):
			if _scene_for == cid:
				_scene = lines)
	var n := _npc_of(cid)
	if not n.is_empty():
		_w = L.roster.take(String((n["member"] as Dictionary)["id"]))
		_own = false
	else:
		var gm := RomanceGen.member(cid)
		var lk: Dictionary = gm["look"] if not gm.is_empty() else WINGMATES[Romance.CANDIDATES[cid]]["look"]
		_w = L.add_walker(lk, L.plate(String(gm.get("rank", WINGMATES.get(Romance.CANDIDATES.get(cid, -1), {}).get("rank", ""))), Romance.name_of(cid)), "romance:" + cid, Color(1.0, 0.7, 0.8))
		_w.position = L.spawn_at  # (in from the hall)
		_own = true
	_her = _w
	_w.stand_up()
	var her_at: Vector3 = L.her.position
	var off: Vector3 = _w.position - her_at
	off.y = 0.0
	var to := her_at + (off.normalized() if off.length() > 0.01 else Vector3(1, 0, 0)) * NEAR
	_w.go(L.nav_path(_w.position, to))
	_walk_t = 0.0
	_came_as = "stand-in" if _own else "npc"
	print("ROMANCE %s comes over to %s (%s)" % [cid, {"answer": "answer", "close": "bring up CLOSE", "gift": "give the keepsake photo",
		"approach": "talk (%s)" % String(_plan.get("kind", "?"))}.get(_kind, _kind), "her walker" if not _own else "a walker in her look"])


## Lingered long enough: back to a seat about the base (her walker), or gone (one that came in).
func _go_back() -> void:
	if _w != null and is_instance_valid(_w):
		if _own:
			L.drop_walker(_w)
		else:
			L.roster.give_back(_w)
	_w = null
	_her = null
	_walk_t = -1.0


func _process(dt: float) -> void:
	_t += dt
	_update_hud()
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 2.0
		_check_gen_partner()
	_approach_tick(dt)
	if _scene_wait >= 0.0:  # (arrived before their scene was written: a little longer, then canned)
		_scene_wait += dt
		if not _scene.is_empty() or _scene_wait > (8.0 if _kind == "approach" else 12.0):
			_scene_wait = -1.0
			_open_answer()
		return
	if _w != null and not is_instance_valid(_w):
		_w = null
		_her = null
		_walk_t = -1.0
	if _walk_t >= 0.0:
		_walk_t += dt
		var close := Vector2(_w.position.x - L.her.position.x, _w.position.z - L.her.position.z).length() < NEAR + 0.4
		if not _w.walking() or close:
			_w.path = []
			_w.rotation.y = atan2(_w.position.x - L.her.position.x, _w.position.z - L.her.position.z)  # (to you)
			_walk_t = -1.0
			_open_answer()
		elif _walk_t > 2.0 and int(_walk_t * 2.0) != int((_walk_t - dt) * 2.0):  # (you moved: her path to where you are now)
			var off: Vector3 = _w.position - L.her.position
			off.y = 0.0
			_w.go(L.nav_path(_w.position, L.her.position + off.normalized() * NEAR))
	elif _answer != "" and _w == null and _t > 2.6 and L.panel == null and Pilots.has_pilot() and not L._busy:
		_come_over(_answer)
	if _w != null and _walk_t < 0.0 and L.panel == null and _answer == "":
		_linger -= dt
		if _linger <= 0.0:
			_go_back()
