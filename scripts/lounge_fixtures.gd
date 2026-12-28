class_name LoungeFixtures
extends RefCounted
## The lobby's working fixtures (LoungeLobby), each with its E prompt (lounge.gd _interactions):
##
##   BATH BLOCK   five showers: in behind the curtain, the curtain drawn shut (a shape moving behind
##                it), the water running from the head, steam rising, the shower's sound; four toilet
##                stalls whose doors slide and lock (the lamp red: OCCUPIED), the flush; the basins and
##                the mirror; the soaking tub (a seat: up to the chest in the water, steam over it).
##   THE HALL     the pool table (PoolGame: 8-ball, 1v1 / 2v2, pilots and bots), darts,
##                the arcade cabinet, the TV (on while anyone's on the couch), the PEEPMASTER.
##   CLASSROOM    the big screen (LectureProjector) run from the lectern, three ARCHIVE lore terminals.
##
## Online: what you're in travels as your seat in the lounge state (1000 + shower, 1100 + stall): the
## other pilots see the curtain drawn and the steam, the stall locked, and you hidden; the lectern's
## slide travels as a lounge message ("proj").

const SHOWER_SFX := "res://audio/lounge/shower.mp3"
const DARTS_SFX := "res://audio/lounge/darts.mp3"
const ARCADE_SFX := "res://audio/lounge/arcade.mp3"
const USE_SHOWER := 1000
const USE_STALL := 1100
const SHOWER_SECS := 6.0
const STALL_SECS := 3.0

var L  # the lounge
var showers: Array = []  # ShowerFx
var stalls_busy := [false, false, false, false]  # my own use (the door's lamp shows anyone's)
var my_use := -1  # what I'm in: USE_SHOWER + i / USE_STALL + i, -1 = nothing (sent as my "sitting")
var tub_steam: TubSteam
var tub_shimmer: TubShimmer
var tv: RecTV
var board: DartMarks
var pool_table: Sprite2D
var pool_rack: PoolRack
var projector: LectureProjector
var _soak := {}  # ChibiSprite -> WaterLine
var _view_t := 0.0
var _arcade_hi := 0
var _rng := RandomNumberGenerator.new()


func _init(lounge) -> void:
	L = lounge
	_rng.randomize()
	for i in 5:
		var fx := ShowerFx.new()
		fx.position = LoungeLobby.shower_front(i) + Vector2(0, -38)  # the curtain's hem (y-sorted with the pilots)
		fx.head_y = LoungeLobby.BATH.y + 98.0 - fx.position.y
		fx.rail_y = LoungeLobby.BATH.y + 140.0 - fx.position.y
		L.world.add_child(fx)
		showers.append(fx)
	tub_shimmer = TubShimmer.new()
	tub_shimmer.rect = Rect2(LoungeLobby.TUB.position + LoungeLobby.BATH, LoungeLobby.TUB.size)
	L.overlay.get_parent().add_child(tub_shimmer)
	L.overlay.get_parent().move_child(tub_shimmer, L.overlay.get_index() + 1)
	tub_steam = TubSteam.new()
	tub_steam.rect = tub_shimmer.rect
	tub_steam.position = Vector2(0, tub_shimmer.rect.end.y + 36.0)  # over whoever soaks in it
	L.world.add_child(tub_steam)
	tv = RecTV.new()
	tv.rect = LoungeLobby.rect("tv_screen")  # (REC AREA 1's free-standing TV: lobby_v2.json)
	L.overlay.get_parent().add_child(tv)
	L.overlay.get_parent().move_child(tv, L.overlay.get_index() + 1)
	board = DartMarks.new()
	board.centre = LoungeLobby.point("darts_board")
	L.overlay.get_parent().add_child(board)
	L.overlay.get_parent().move_child(board, L.overlay.get_index() + 1)
	pool_table = Sprite2D.new()
	pool_table.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists("res://assets/lounge/pool_table.png"):
		pool_table.texture = load("res://assets/lounge/pool_table.png")
		pool_table.offset = Vector2(0, -pool_table.texture.get_height() * 0.5)
	pool_table.position = LoungeLobby.pool_at()
	pool_table.scale = Vector2.ONE * LoungeLobby.pool_scale()  # (compact: the Developer, "kept quite small")
	L.world.add_child(pool_table)
	pool_rack = PoolRack.new()
	pool_rack.position = Vector2(0, -pool_table.texture.get_height() * 0.62 if pool_table.texture != null else -120.0)
	pool_table.add_child(pool_rack)
	projector = LectureProjector.new(LoungeLobby.screen())
	L.overlay.get_parent().add_child(projector)
	L.overlay.get_parent().move_child(projector, L.overlay.get_index() + 1)
	projector.idle()
	projector.changed.connect(func(st: Dictionary):
		if not _applying:
			Net.send_lounge("proj", st))


var _applying := false


## Another pilot's lectern (lounge message "proj").
func on_proj(st: Dictionary) -> void:
	_applying = true
	projector.apply(st)
	_applying = false


## Shown with the lobby, hidden in the other rooms (and nothing off camera draws or plays).
func set_area(a: String) -> void:
	var on := a == "lounge"
	for fx in showers:
		fx.visible = on
	for n in [tub_steam, tub_shimmer, tv, board, pool_table, projector]:
		n.visible = on
	_view_t = 0.0


func update(dt: float) -> void:
	_view_t -= dt
	if _view_t > 0.0:
		return
	_view_t = 0.2
	var here: bool = L.area == "lounge"
	# Who's in which shower / stall: me, and the other pilots by their state.
	var shower_who := ["", "", "", "", ""]
	var stall_who := ["", "", "", ""]
	if my_use >= USE_SHOWER and my_use < USE_SHOWER + 5:
		shower_who[my_use - USE_SHOWER] = "me"
	if my_use >= USE_STALL and my_use < USE_STALL + 4:
		stall_who[my_use - USE_STALL] = "me"
	for slot in L.others:
		var o: Dictionary = L.others[slot]
		if o["area"] != "lounge" or o.get("away", false):
			continue
		var u := int(o["sitting"])
		if u >= USE_SHOWER and u < USE_SHOWER + 5:
			shower_who[u - USE_SHOWER] = "slot:%d" % slot
		elif u >= USE_STALL and u < USE_STALL + 4:
			stall_who[u - USE_STALL] = "slot:%d" % slot
	for i in 5:
		var fx: ShowerFx = showers[i]
		fx.set_on(shower_who[i] != "", here and L.in_view(fx.position))
	for i in 4:
		var id := "s%d" % (i + 1)
		if here and L.doors.has(id):
			var door: LoungeDoor = L.doors[id]
			var want_lock: bool = stall_who[i] != ""
			if door.locked != want_lock and not stalls_busy[i]:
				door.locked = want_lock
				door.queue_redraw()
	tub_steam.set_live(here and L.in_view(tub_steam.rect.get_center()))
	tub_shimmer.set_live(tub_steam._live)
	board.set_live(here and L.in_view(board.centre))
	projector.set_live(here and L.in_view(projector.rect.get_center(), 60.0))
	# The TV's on while anyone's on the sofa or in the armchair (or someone's playing at it).
	var watching := false
	for k in range(LoungeLobby.SEAT_SOFA, LoungeLobby.SEAT_BAR):
		watching = watching or L.seats.taken("lounge", k)
	tv.set_live(here and L.in_view(tv.rect.get_center()), watching)
	var pg = L.get_node_or_null("PoolGame")  # (the balls at rest only while nobody's playing)
	pool_rack.visible = pg == null or (pg.game as Dictionary).is_empty()
	_update_soak()


# --- the tub: up to the chest in the water ---

func _update_soak() -> void:
	var want := {}
	var seats: Array = L.MAPS["lounge"]["seats"]
	if L.area == "lounge":
		if L.sitting >= 0 and L.sitting < seats.size() and String(seats[L.sitting][3]) == "soak":
			want[L.me] = true
		for slot in L.others:
			var o: Dictionary = L.others[slot]
			var s := int(o["sitting"])
			if o["area"] == "lounge" and s >= 0 and s < seats.size() and String(seats[s][3]) == "soak":
				want[o["spr"]] = true
		for n in L.roster_npcs.npcs:
			if int(n["seat"]) >= 0 and int(n["seat"]) < seats.size() and String(seats[int(n["seat"])][3]) == "soak" and is_instance_valid(n["spr"]):
				want[n["spr"]] = true
	for spr in _soak.keys():
		if not want.has(spr) or not is_instance_valid(spr):
			if is_instance_valid(_soak[spr]):
				(_soak[spr] as Node).queue_free()
			_soak.erase(spr)
	for spr in want:
		if not _soak.has(spr):
			var w := WaterLine.new()
			(spr as Node).add_child(w)
			_soak[spr] = w


# --- E prompts ---

func add_interactions(cands: Array) -> void:
	if L.area != "lounge":
		return
	var p: Vector2 = L.pos
	var z := LoungeLobby.zone(p)
	if z == "bath":
		for i in 5:
			var at := LoungeLobby.shower_front(i)
			if p.distance_to(at) < 90.0:
				var busy: bool = (showers[i] as ShowerFx).on
				cands.append([p.distance_to(at), "Shower %d: in use" % (i + 1) if busy else "E  Take a shower", (func(): pass) if busy else shower.bind(i)])
		for i in 4:
			var at := LoungeLobby.stall_front(i)
			if p.distance_to(at) < 90.0:
				var busy: bool = L.doors.has("s%d" % (i + 1)) and (L.doors["s%d" % (i + 1)] as LoungeDoor).locked
				cands.append([p.distance_to(at), "Stall %d: OCCUPIED" % (i + 1) if busy else "E  Use stall %d" % (i + 1), (func(): pass) if busy else stall.bind(i)])
		for i in 3:
			cands.append([p.distance_to(LoungeLobby.sink(i)), "E  Wash up (and check the mirror)", L._wash])
	elif z == "hall":  # (layout v2: the pool table in REC AREA 2, darts and the arcade in the games corner)
		var pool_pts: Array = L.MAPS["lounge"]["pool_spots"]
		var pd := INF
		for q in pool_pts:
			pd = minf(pd, p.distance_to(q))
		cands.append([pd, PoolGame.prompt_text(L), open_pool])
		cands.append([p.distance_to(L.MAPS["lounge"]["darts"]), "E  Throw some darts", throw_darts])
		cands.append([p.distance_to(L.MAPS["lounge"]["arcade"]), "E  Arcade: STAR GUARDIAN '86", play_arcade])
	elif z == "classroom":
		cands.append([p.distance_to(L.MAPS["lounge"]["lectern"]), "E  LECTERN: put a lecture on the big screen", open_lectern])
		var names := ["ARCHIVE: THE WAR (general lore)", "ARCHIVE: BETA FIELD GUIDE", "ARCHIVE: THE PILOT'S MANUAL (game lore)"]
		for i in 3:
			cands.append([p.distance_to(L.MAPS["lounge"]["terminals"][i]), "E  " + names[i], open_terminal.bind(i)])


# --- showers and stalls ---

func shower(i: int) -> void:
	var fx: ShowerFx = showers[i]
	if fx.on or L._busy:
		return
	L._busy = true
	my_use = USE_SHOWER + i
	L.pos = LoungeLobby.shower_in(i)
	L.me.position = L.pos
	L.me.visible = false  # behind the curtain
	fx.set_on(true, true)
	L._play_sfx("res://audio/lounge/tap.mp3", 0.8)
	L._say("", ["Hot water's working today. Small mercies.", "Two minutes. Base regulations. ...Make it three.", "Washing off the cockpit sweat."][_rng.randi() % 3], 3.0)
	L.sub_name.text = Pilots.me.get("name", "")
	await L.get_tree().create_timer(SHOWER_SECS).timeout
	if not is_instance_valid(L) or my_use != USE_SHOWER + i:
		return
	L._play_sfx("res://audio/lounge/tap.mp3", 0.85)
	my_use = -1
	fx.set_on(false, true)
	L._step_out(LoungeLobby.shower_front(i), "shower")


func stall(i: int) -> void:
	var id := "s%d" % (i + 1)
	if not L.doors.has(id) or L._busy:
		return
	var door: LoungeDoor = L.doors[id]
	if door.locked:
		return
	L._busy = true
	stalls_busy[i] = true
	door.set_want(true)
	await L.get_tree().create_timer(0.35).timeout
	my_use = USE_STALL + i
	L.pos = LoungeLobby.stall_face(i).get_center() + Vector2(0, 50)
	L.me.position = L.pos
	L.me.visible = false
	door.set_want(false)
	door.locked = true  # OCCUPIED
	door.queue_redraw()
	await L.get_tree().create_timer(STALL_SECS).timeout
	L._play_sfx("res://audio/lounge/flush.mp3")
	await L.get_tree().create_timer(1.6).timeout
	door.locked = false
	door.set_want(true)
	my_use = -1
	await L.get_tree().create_timer(0.35).timeout
	L._step_out(LoungeLobby.stall_front(i), "stall")
	door.set_want(false)
	stalls_busy[i] = false


# --- rec room ---

## The pool table: PoolGame's 8-ball at this table (scripts/pool_game.gd: 1v1 / 2v2, pilots and bots;
## the bots are the roster pilots nearest the table).
func open_pool() -> void:
	PoolGame.open_at_table(L, [], L.MAPS["lounge"]["pool"])


func throw_darts() -> void:
	if L._busy:
		return
	L._busy = true
	L.me.face(board.centre - L.pos)
	var total := 0
	var shots := []
	for k in 3:
		await L.get_tree().create_timer(0.15 if k == 0 else 0.55).timeout
		L.me.chibi.using = true
		L._play_sfx(DARTS_SFX, 0.95 + 0.1 * _rng.randf())
		var r := absf(_rng.randfn(0.0, 0.55))  # mostly near the middle, sometimes the wall
		var a := _rng.randf() * TAU
		board.add(Vector2(cos(a), sin(a)) * r)
		var pts := 0
		if r < 0.06:
			pts = 50
		elif r < 0.13:
			pts = 25
		elif r <= 1.0:
			var seg: int = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5][int(fposmod(a + PI * 0.5 + PI / 20.0, TAU) / (TAU / 20.0)) % 20]
			pts = seg * (3 if absf(r - 0.6) < 0.05 else (2 if r > 0.93 else 1))
		shots.append(pts)
		total += pts
		await L.get_tree().create_timer(0.1).timeout
		L.me.chibi.using = false
	var line := "%s. %d!" % [" - ".join(shots.map(func(x): return str(x) if x > 0 else "wall")), total]
	if total >= 100:
		line += " Ton up!"
	elif total < 20:
		line += " ...Don't tell anyone."
	L._bubble_of(L.me).say(line)
	L._busy = false


func play_arcade() -> void:
	if L._busy:
		return
	L._busy = true
	L.me.facing = 0.0
	L.me.chibi.using = true
	L._play_sfx(ARCADE_SFX)
	await L.get_tree().create_timer(5.2).timeout
	L.me.chibi.using = false
	var score := (_rng.randi_range(8, 140)) * 250
	var line := "STAR GUARDIAN: %06d." % score
	if score > _arcade_hi:
		_arcade_hi = score
		line += " NEW HIGH SCORE!"
	else:
		line += " Hi-score %06d." % _arcade_hi
	L._bubble_of(L.me).say(line)
	L._busy = false


# --- lecture hall ---

func open_terminal(i: int) -> void:
	L._arch_cat = [0, 0, 1][i]
	L._arch_page = [0, 1, 0][i]
	L._open_archive()


## The lectern: pick a lore page for the big screen (the camera on the screen meanwhile).
func open_lectern() -> void:
	var p: Control = L._panel("LECTERN  /  講義台", true)
	p.position = Vector2(30, 410)
	p.set_meta("lectern", true)
	var box: VBoxContainer = p.get_meta("box")
	box.add_child(L._label("The big screen: pick a page from the ARCHIVE to lecture from.", 13, Color(0.6, 1.0, 0.7)))
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(L._small_button("GENERAL LORE", func(): projector.show_lore(0, 0)))
	row.add_child(L._small_button("GAME LORE", func(): projector.show_lore(1, 0)))
	row.add_child(L._small_button("< PREV", func(): projector.prev_slide() if projector.kind == "lore" else projector.show_lore(0, 0)))
	row.add_child(L._small_button("NEXT >", func(): projector.next_slide() if projector.kind == "lore" else projector.show_lore(0, 0)))
	row.add_child(L._small_button("STANDBY", projector.idle))
	row.add_child(L._small_button("CLOSE", L._close_panel))
	if projector.kind != "lore":
		projector.show_lore(0, 0)


# --- the drawn bits ---

## A shower in use: the curtain drawn shut across the cubicle (a shape moving behind it), water
## falling from the head over the rail, steam, splashes under the hem, the water's sound.
class ShowerFx extends Node2D:
	var on := false
	var head_y := -200.0
	var rail_y := -158.0
	var _t := 0.0
	var _rt := 0.0
	var _snd: AudioStreamPlayer2D

	func _ready() -> void:
		set_process(false)

	func set_on(want: bool, live: bool) -> void:
		if want != on:
			on = want
			if on:
				_t = 0.0
		var run := on and live
		if run != is_processing():
			set_process(run)
			queue_redraw()
		if on and _snd == null and ResourceLoader.exists(LoungeFixtures.SHOWER_SFX):
			_snd = AudioStreamPlayer2D.new()
			_snd.bus = Game.sfx_bus()
			var st: AudioStream = load(LoungeFixtures.SHOWER_SFX)
			if st is AudioStreamMP3:
				st = st.duplicate()
				(st as AudioStreamMP3).loop = true
			_snd.stream = st
			_snd.volume_db = -8.0
			_snd.max_distance = 900.0
			_snd.position = Vector2(0, rail_y)
			add_child(_snd)
		if _snd != null:
			if on and not _snd.playing:
				_snd.play()
			elif not on and _snd.playing:
				_snd.stop()
		if not on:
			queue_redraw()

	func _process(dt: float) -> void:
		_t += dt
		_rt -= dt
		if _rt <= 0.0:
			_rt = 1.0 / 20.0
			queue_redraw()

	func _draw() -> void:
		if not on or not is_processing():
			return
		var w := 40.0
		# Water from the head down to the rail (the part over the curtain).
		for k in 7:
			var x := -9.0 + k * 3.0
			var ph := fmod(_t * 3.2 + k * 0.37, 1.0)
			for s in 3:
				var y0 := head_y + 6.0 + fmod(ph + s / 3.0, 1.0) * (rail_y - head_y - 4.0)
				draw_line(Vector2(x * (1.0 + (y0 - head_y) / 120.0), y0), Vector2(x * (1.0 + (y0 + 5.0 - head_y) / 120.0), y0 + 5.0), Color(0.75, 0.9, 1.0, 0.75), 1.0)
		# Steam over the cubicle.
		for k in 9:
			var ph := fmod(_t * 0.35 + k * 0.113, 1.0)
			var p := Vector2(-28.0 + fmod(k * 23.0, 56.0) + sin(_t * 0.8 + k) * 6.0, rail_y + 10.0 - ph * 95.0)
			draw_circle(p, 7.0 + ph * 12.0, Color(0.93, 0.95, 1.0, 0.16 * (1.0 - ph) * minf(_t * 0.6, 1.0)))
		# The curtain, drawn across: folds, the rings on the rail, the hem swaying a little.
		var top := rail_y + 2.0
		var hem := -2.0
		var pts := PackedVector2Array()
		var folds := 10
		for k in folds + 1:
			pts.append(Vector2(-w + 2.0 * w * k / folds, top))
		for k in range(folds, -1, -1):
			var x := -w + 2.0 * w * k / folds
			pts.append(Vector2(x + sin(_t * 2.1 + k * 0.9) * 1.5, hem + (2.0 if k % 2 == 0 else 0.0)))
		draw_colored_polygon(pts, Color(0.6, 0.74, 0.86))
		for k in folds:
			var x := -w + 2.0 * w * (k + 0.5) / folds
			draw_line(Vector2(x, top + 2.0), Vector2(x + sin(_t * 2.1 + k) * 1.2, hem - 1.0), Color(0.42, 0.54, 0.68, 0.8), 2.0)
			draw_line(Vector2(x + 3.0, top + 2.0), Vector2(x + 3.0 + sin(_t * 2.1 + k) * 1.2, hem - 1.0), Color(0.78, 0.88, 0.96, 0.7), 1.0)
		for k in folds + 1:
			draw_circle(Vector2(-w + 2.0 * w * k / folds, top), 1.6, Color(0.25, 0.27, 0.32))
		# Someone behind it: a soft shadow of head and shoulders, moving a little.
		var sx := sin(_t * 1.3) * 4.0
		draw_circle(Vector2(sx, top + 34.0), 9.0, Color(0.32, 0.42, 0.56, 0.35))
		draw_colored_polygon(PackedVector2Array([Vector2(sx - 16, top + 50), Vector2(sx + 16, top + 50), Vector2(sx + 12, top + 96), Vector2(sx - 12, top + 96)]), Color(0.32, 0.42, 0.56, 0.28))
		# Splashes under the hem, and the wet floor.
		draw_rect(Rect2(-w, hem - 1.0, 2.0 * w, 5.0), Color(0.55, 0.7, 0.85, 0.25))
		for k in 6:
			var ph := fmod(_t * 4.0 + k * 0.31, 1.0)
			draw_circle(Vector2(-34.0 + k * 13.0 + sin(k * 5.0) * 3.0, hem + 2.0 - ph * 5.0), 1.2, Color(0.85, 0.95, 1.0, 0.7 * (1.0 - ph)))


## The tub's water catching the light (under whoever's in it).
class TubShimmer extends Node2D:
	var rect := Rect2()
	var _live := false
	var _t := 0.0
	var _rt := 0.0

	func _ready() -> void:
		set_process(false)

	func set_live(on: bool) -> void:
		if on != _live:
			_live = on
			set_process(on)
			queue_redraw()

	func _process(dt: float) -> void:
		_t += dt
		_rt -= dt
		if _rt <= 0.0:
			_rt = 0.1
			queue_redraw()

	func _draw() -> void:
		if not _live:
			return
		for k in 9:
			var y := rect.position.y + 10.0 + fmod(k * 37.0 + _t * 4.0, rect.size.y - 20.0)
			var x := rect.position.x + 12.0 + fmod(k * 71.0 + _t * 9.0 * (1.0 if k % 2 == 0 else -1.0), rect.size.x - 60.0)
			draw_line(Vector2(x, y), Vector2(x + 22.0 + (k % 3) * 8.0, y), Color(0.85, 1.0, 1.0, 0.22), 1.0)


## Steam off the tub, over whoever's in it.
class TubSteam extends Node2D:
	var rect := Rect2()
	var _live := false
	var _t := 0.0
	var _rt := 0.0

	func _ready() -> void:
		set_process(false)

	func set_live(on: bool) -> void:
		if on != _live:
			_live = on
			set_process(on)
			queue_redraw()

	func _process(dt: float) -> void:
		_t += dt
		_rt -= dt
		if _rt <= 0.0:
			_rt = 1.0 / 15.0
			queue_redraw()

	func _draw() -> void:
		if not _live:
			return
		for k in 12:
			var ph := fmod(_t * 0.12 + k * 0.083, 1.0)
			var base := Vector2(rect.position.x + 20.0 + fmod(k * 53.0, rect.size.x - 40.0), rect.position.y + 30.0 + fmod(k * 29.0, rect.size.y - 50.0)) - position
			var p := base + Vector2(sin(_t * 0.5 + k * 1.7) * 10.0, -ph * 70.0)
			draw_circle(p, 9.0 + ph * 16.0, Color(0.95, 0.97, 1.0, 0.11 * sin(ph * PI)))


## Up to the chest in the tub: the water drawn over the sitter's lower half.
class WaterLine extends Node2D:
	## The sitter's sprite is cut off at the water's surface (its region: the tub's own painted water
	## shows below, nothing pasted over it), with the surface's lit line and rings moving out from
	## them. Put back as it was when the sitter gets out.
	const SURFACE := -34.0  # the water's surface, from the sitter's feet (their seat point)
	var _t := 0.0
	var _spr: Sprite2D
	var _off := Vector2.ZERO

	func _ready() -> void:
		z_index = 1
		var cs := get_parent() as ChibiSprite
		if cs != null and cs.get("_spr") != null:
			_spr = cs._spr
			var h := float(_spr.texture.get_height())
			var w := float(_spr.texture.get_width())
			_off = _spr.offset
			var top_y := _off.y - h * 0.5  # (local y of the texture's top row: centred sprite)
			var keep := clampf(SURFACE - top_y, 1.0, h)
			_spr.region_enabled = true
			_spr.region_rect = Rect2(0, 0, w, keep)
			_spr.offset = Vector2(_off.x, top_y + keep * 0.5)

	func _exit_tree() -> void:
		if _spr != null and is_instance_valid(_spr):
			_spr.region_enabled = false
			_spr.offset = _off

	func _process(dt: float) -> void:
		_t += dt
		queue_redraw()

	func _draw() -> void:
		var y := SURFACE
		draw_rect(Rect2(-17, y - 1.0, 34, 3.0), Color(0.3, 0.7, 0.7, 0.55))  # (the water round the body)
		draw_line(Vector2(-18, y), Vector2(18, y), Color(0.8, 0.98, 0.98, 0.9), 1.0)
		for k in 3:
			var r := fmod(_t * 9.0 + k * 9.0, 27.0)
			var a := 0.5 * (1.0 - r / 27.0)
			draw_arc(Vector2(0, y + 1.0), Vector2(16.0 + r, 0).x, PI * 1.05, PI * 1.95, 16, Color(0.85, 1.0, 1.0, a), 1.0)
			draw_arc(Vector2(0, y + 1.0), 16.0 + r, PI * 0.05, PI * 0.95, 16, Color(0.85, 1.0, 1.0, a * 0.4), 1.0)


## The rec room TV: on while someone's watching (a news show, the BETA activity map, a cartoon).
class RecTV extends Node2D:
	var rect := Rect2()
	var _live := false
	var _on := false
	var _t := 0.0
	var _rt := 0.0

	func _ready() -> void:
		set_process(false)

	func set_live(live: bool, watching: bool) -> void:
		var run := live and watching
		if run != is_processing() or watching != _on:
			_on = watching
			_live = live
			set_process(run)
			queue_redraw()

	func _process(dt: float) -> void:
		_t += dt
		_rt -= dt
		if _rt <= 0.0:
			_rt = 0.1
			queue_redraw()

	func _draw() -> void:
		if not (_live and _on):
			return
		var r := rect
		var ch := int(_t / 9.0) % 3
		match ch:
			0:  # the evening news
				draw_rect(r, Color(0.12, 0.2, 0.42))
				draw_rect(Rect2(r.position + Vector2(8, 10), Vector2(46, 56)), Color(0.85, 0.7, 0.55))
				draw_circle(r.position + Vector2(31, 28), 10.0, Color(0.95, 0.82, 0.7))
				draw_rect(Rect2(r.position + Vector2(64, 14), Vector2(r.size.x - 72, 40)), Color(0.75, 0.15, 0.12))
				draw_string(Game.font, r.position + Vector2(68, 30), Lang.t("BASE NEWS"), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1))
				draw_rect(Rect2(r.position.x, r.end.y - 16, r.size.x, 16), Color(0.92, 0.85, 0.2))
				var tick := "  RATIONS UP 3%  ...  NORTHERN FRONT HOLDING  ...  BLOOD DRIVE AT THE INFIRMARY  ...  "
				var tx := r.end.x - fmod(_t * 30.0, 520.0)
				for c in tick:  # (letter by letter, only those on the screen: the free-standing TV has no wall to hide the rest)
					var cw := Game.font.get_string_size(Lang.t(c), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
					if tx >= r.position.x and tx + cw <= r.end.x:
						draw_string(Game.font, Vector2(tx, r.end.y - 4), Lang.t(c), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.1, 0.1, 0.1))
					tx += cw
					if tx > r.end.x:
						break
			1:  # the BETA activity map
				draw_rect(r, Color(0.02, 0.08, 0.06))
				for k in 6:
					draw_line(Vector2(r.position.x, r.position.y + k * 16), Vector2(r.end.x, r.position.y + k * 16), Color(0.1, 0.4, 0.25, 0.6))
				for k in 7:
					var p := r.position + Vector2(20 + fmod(k * 41.0, r.size.x - 40), 14 + fmod(k * 27.0, r.size.y - 28))
					draw_circle(p, 3.0 + 2.0 * sin(_t * 3.0 + k), Color(1, 0.25, 0.2, 0.85))
				draw_string(Game.font, r.position + Vector2(6, 12), Lang.t("BETA ACTIVITY"), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.4, 1, 0.6))
			2:  # a cartoon
				draw_rect(r, Color(0.55, 0.8, 1.0))
				draw_rect(Rect2(r.position.x, r.end.y - 26, r.size.x, 26), Color(0.4, 0.75, 0.35))
				var x := r.position.x + fmod(_t * 25.0, r.size.x + 40.0) - 20.0
				draw_circle(Vector2(x, r.end.y - 34 - absf(sin(_t * 6.0)) * 12.0), 9.0, Color(1, 0.6, 0.75))
				draw_circle(r.position + Vector2(r.size.x - 24, 18), 9.0, Color(1, 0.9, 0.3))
		for y in range(int(r.position.y), int(r.end.y), 2):
			draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0, 0, 0, 0.14))
		draw_rect(r, Color(1, 1, 1, 0.05 + 0.03 * sin(_t * 17.0)))


## Darts in the board: the last throw's three, for a while.
class DartMarks extends Node2D:
	var centre := Vector2.ZERO
	var _darts: Array = []  # [offset (board radii), age]
	var _live := false

	func set_live(on: bool) -> void:
		_live = on
		visible = on
		for d in _darts:
			d[1] += 0.2
		if _darts.size() > 0 and _darts[0][1] > 12.0:
			_darts.clear()
		queue_redraw()

	func add(off: Vector2) -> void:
		if _darts.size() >= 3:
			_darts.clear()
		_darts.append([off, 0.0])
		queue_redraw()

	func _draw() -> void:
		for d in _darts:
			var p: Vector2 = centre + (d[0] as Vector2) * Vector2(30, 30)
			draw_line(p, p + Vector2(5, 7), Color(0.85, 0.85, 0.9), 1.5)
			draw_line(p + Vector2(4, 6), p + Vector2(7, 10), Color(0.85, 0.2, 0.2), 2.0)
			draw_circle(p, 1.2, Color(0.15, 0.15, 0.15))


## The pool table at rest: the balls racked, the cue ball at the far spot (hidden while a game is on).
class PoolRack extends Node2D:
	func _draw() -> void:
		var cols := [Color(0.95, 0.8, 0.15), Color(0.15, 0.3, 0.8), Color(0.85, 0.15, 0.12), Color(0.45, 0.2, 0.6), Color(0.95, 0.45, 0.1),
			Color(0.1, 0.55, 0.25), Color(0.55, 0.12, 0.12), Color(0.05, 0.05, 0.05)]
		var apex := Vector2(60, -4)
		var k := 0
		for row in 5:
			for j in row + 1:
				var p := apex + Vector2(row * 8.0, (j - row * 0.5) * 9.0)
				var c: Color = cols[k % cols.size()] if not (row == 2 and j == 1) else Color(0.05, 0.05, 0.05)
				draw_circle(p + Vector2(0.5, 1.0), 4.2, Color(0, 0, 0, 0.35))
				draw_circle(p, 4.0, c)
				draw_circle(p + Vector2(-1.2, -1.2), 1.1, Color(1, 1, 1, 0.6))
				k += 1
		var cue := Vector2(-90, -4)
		draw_circle(cue + Vector2(0.5, 1.0), 4.2, Color(0, 0, 0, 0.35))
		draw_circle(cue, 4.0, Color(0.96, 0.95, 0.9))
		draw_circle(cue + Vector2(-1.2, -1.2), 1.1, Color(1, 1, 1, 0.8))
