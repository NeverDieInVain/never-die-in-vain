class_name IsoStaff
extends RefCounted
## The base's staff with a place of their own (the Developer 2026-11-02: "Yashiro should stay in the classroom most of
## the time although can wonder, chat to Kurenai, go toilet etc"): 1st Lt. Yashiro, the cadets' teacher (her own Meshy
## model, Set4Pilot.YASHIRO), at home in the CLASSROOM: at the front of the class before the seats, at the whiteboard,
## at her desk, down the aisle between the desks. IsoLife runs her day with her own odds (IsoLife.extra, meta
## life_acts / life_home / life_spots): mostly there, now and then a stroll about the base, a word with the captain
## wherever she's stood, the washroom, the vending machine; never a smoke, a game or a rec-room chair. E talks to her
## (her conversation, data/characters.json "yashiro"). Not in a lobby without a classroom. Nothing goes over the network
## (as the roster's day).

const LOOK := {"refined": true, "body": "female", "head_row": "yashiro", "skin": 1}  # (her model as built: Set4Pilot.YASHIRO)
## [what, weight]: her day (IsoLife's acts plus "home" and "kurenai")
const ACTS := [["home", 10.0], ["loiter", 1.2], ["kurenai", 1.5], ["visit", 0.4], ["toilet", 1.0], ["vend", 0.7]]
## [classroom metres, a point there to face, the clip]: the class's seats are south of the board (z 3.4 - 5.9)
const SPOTS := [[Vector3(4.6, 0, 2.1), Vector3(4.6, 0, 6.0), "Idle_Talking"],  # (front of the class, to the seats)
	[Vector3(4.6, 0, 2.1), Vector3(4.6, 0, 6.0), ""],
	[Vector3(1.9, 0, 1.7), Vector3(1.3, 0, 1.0), ""],  # (at the whiteboard)
	[Vector3(7.2, 0, 0.95), Vector3(7.2, 0, 4.0), "ual2/Idle_FoldArms"],  # (behind her desk)
	[Vector3(4.9, 0, 4.6), Vector3(3.1, 0, 5.4), ""],  # (down the aisle between the desks)
	[Vector3(4.9, 0, 4.6), Vector3(6.7, 0, 3.4), "ual2/Idle_FoldArms"]]
const TIPS := ["Oh, hello. Did something from today's lecture not make sense? Ask me anything.",
	"The archive terminals are open if you want to read up. I'll be right here if you get stuck.",
	"Sit wherever you like. There's tea in the pot, if you'd like some.",
	"You made it back. Good. Honestly, that's the most important lesson I can teach you."]

var L  # the iso base (scripts/chibi_lobby.gd)
var yashiro: IsoWalker


func _init(lobby) -> void:
	L = lobby
	if not L.rooms.any(func(ir): return String(ir.data["name"]) == "classroom"):
		return
	if not L.sortie_side():
		_come()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--staff-test="):
			_test.call_deferred(a.substr(13))


func _come() -> void:
	yashiro = L.add_walker(LOOK, "1ST LT. YASHIRO", "yashiro", Color(1.0, 0.88, 0.55))
	var at: Array = SPOTS[0]
	yashiro.position = L.open_spot(L.at_room("classroom", at[0]))
	yashiro.rotation.y = atan2(at[0].x - at[1].x, at[0].z - at[1].z)
	yashiro.set_meta("life_acts", ACTS)
	yashiro.set_meta("life_home", "classroom")
	yashiro.set_meta("life_spots", SPOTS)
	yashiro.set_meta("life_pace", 1.0)
	L.life.extra.append(yashiro)


## The base's side changed (ChibiLobby.sortie_side): the story's teacher is out of it on the sortie side.
func set_side(sorties: bool) -> void:
	if not L.rooms.any(func(ir): return String(ir.data["name"]) == "classroom"):
		return
	if sorties and yashiro != null:
		L.life.release(yashiro)
		L.life.extra.erase(yashiro)
		L.drop_walker(yashiro)
		yashiro = null
	elif not sorties and yashiro == null:
		_come()


func has(w: IsoWalker) -> bool:
	return w != null and w == yashiro


func talk(w: IsoWalker) -> void:
	var line := String(TIPS[randi() % TIPS.size()])
	w.say(line)
	L.open_char_chat("yashiro", line, func(secs: float): w.talk_t = secs)


## --staff-test=<dir>: her at home in the classroom, then a word with the captain, then the washroom, a shot of each
## (STAFF TEST lines: what she's doing and where); quits.
func _test(dir: String) -> void:
	var t: SceneTree = L.get_tree()
	L._see_all = true
	Engine.time_scale = 3.0
	DirAccess.make_dir_recursive_absolute(dir)
	var shot := func(n: String, at: Vector3) -> void:
		L.her.position = at + Vector3(1.5, 0, 1.5)
		L._zoom_user = 7.0
		await t.create_timer(0.5 * 3.0).timeout
		await RenderingServer.frame_post_draw
		L.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
		print("STAFF TEST %s: %s at %s (room %s)" % [n, str(L.life.describe().get("yashiro", "")), yashiro.position, 			L.room_of(yashiro.position).data["name"] if L.room_of(yashiro.position) != null else "?"])
	await t.create_timer(3.0 * 3.0).timeout
	await shot.call("1_classroom_start", yashiro.position)
	L.life.release(yashiro)
	L.life._st[yashiro] = {"act": "", "t": 0.0}
	print("STAFF TEST force kurenai: %s" % L.life.force(yashiro, "kurenai"))
	await _until(t, "kurenai do")
	await shot.call("2_with_kurenai", yashiro.position)
	await _until(t, "home do")
	await shot.call("3_back_home", yashiro.position)
	L.life._end(yashiro, L.life._st[yashiro], false)
	L.life._st[yashiro] = {"act": "", "t": 0.0}
	print("STAFF TEST force toilet: %s" % L.life.force(yashiro, "toilet"))
	await _until(t, "toilet do")
	await shot.call("4_washroom", yashiro.position)
	await _until(t, "home do")
	await shot.call("5_home_again", yashiro.position)
	Engine.time_scale = 1.0
	t.quit()


func _until(t: SceneTree, what: String) -> void:  # (the test: until she's at it, a minute at most)
	for i in 120:
		if String(L.life.describe().get("yashiro", "")).begins_with(what):
			return
		await t.create_timer(1.5).timeout
	print("STAFF TEST never got to %s" % what)
