extends Node
## THE PILOT'S SIDEARM (list item 33, the Developer 2026-12-20): out of the machine (ejected, on foot, on a tank's deck:
## GroundRide), the pilot can draw a handgun and fire it, aimed where they look. Every pilot is issued the 9 mm; bigger
## ones are bought at the COMMISSARY (the EQUIPMENT tab, owned by the account like clothing: "arm:<id>" unlocks) and the
## one carried is chosen there (account "sidearm").
##   5 (the sword's key, free on foot) draws / holsters it, LMB fires (holstered: draws it), R reloads.
##   A 9 mm round on a Soldier-class staggers it and stops it for a moment (its AI paused, as a blade's cut does:
##   Swarm._blade_stuns); it can't kill one with what a pilot carries. A big calibre kills one in two or three.
##   Tank-class and anything bigger: nothing, a spark off its hide.
## Data: data/sidearms.json (the guns: damage, stun, rounds, magazines, sound ...). Models: assets/sidearms/<model>.res,
## the bought itHappy pack's pistols (tools/sidearm_meshes.gd). Made and ticked by LastResort.
## MULTIPLAYER (docs/architecture/NET_RULES.md): the host decides. A guest's hit on a Soldier-class goes to the host as a hit
## request flagged NET_BITS (main_net's handler does the damage as any hit; the host's listener here adds the stun, only for
## a known sidearm's damage); everyone sees and hears the shot ("sdarm" fx: effects only).

const CATALOGUE := "res://data/sidearms.json"
const UNLOCK := "arm:"
const NET_BITS := 160  # (Swarm.HIT_KNIFE_BIT | Swarm.HIT_HEAVY_BIT: no blade sends that pair)
const DRAW_T := 0.35  # s to draw or holster
const SCALE_K := 2.4  # the gun drawn this much further out and bigger (the same picture): the on-foot camera's near plane is 0.5 m
const VIEW_AT := Vector3(0.16, -0.25, -0.46)  # (m, the camera's frame, before SCALE_K) the gun's origin: low right, looked down onto
const VIEW_TOE := 0.1  # (rad) its muzzle turned in toward the middle (its left side seen)

static var _cat := {}

var m  # main.gd
var p  # PilotMech
var spec: Dictionary = {}
var drawn := false
var rounds := 0
var spares := 0
var _draw := 0.0  # 0 holstered .. 1 up
var _cool := 0.0
var _reload := 0.0
var _kick := 0.0
var _flash_t := 0.0
var _usable := false
var _hinted := false
var view: Node3D
var _gun: MeshInstance3D
var _glove: MeshInstance3D
var _forearm: MeshInstance3D
var _flash: Node3D
var _wflash: Node3D
var _wflash_t := 0.0
var _hud: Control
var _hud_key := ""
var _font: Font
var _test := "--sidearm-test" in OS.get_cmdline_user_args()
var _test_t := 0.0
var _test_step := 0
var _test_ids: Array = []
var _test_hp := 0.0
var _test_shots := 0
var _shot_dir := ""  # (--sidearm-shots=<folder>, with --sidearm-test: the screen saved at each step)


# ---------------------------------------------------------------- the catalogue, owning, carrying

static func catalogue() -> Dictionary:
	if _cat.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(CATALOGUE)) if FileAccess.file_exists(CATALOGUE) else null
		_cat = d if d is Dictionary else {"default": "", "items": []}
	return _cat


static func items() -> Array:
	return catalogue().get("items", [])


static func item(id: String) -> Dictionary:
	for it in items():
		if String(it.get("id", "")) == id:
			return it
	return {}


static func default_id() -> String:
	return String(catalogue().get("default", ""))


static func _pilots():
	var ml := Engine.get_main_loop()
	return (ml as SceneTree).root.get_node_or_null("Pilots") if ml is SceneTree else null


static func owned(id: String) -> bool:
	var it := item(id)
	if it.is_empty():
		return false
	var pl = _pilots()
	return int(it.get("price", 0)) <= 0 or (pl != null and pl.has_unlock(UNLOCK + id))


## The one the account carries (an unknown or unowned id: the issued one).
static func carried() -> String:
	var pl = _pilots()
	var id := String(pl.account.get("sidearm", "")) if pl != null and pl.account is Dictionary else ""
	return id if owned(id) else default_id()


## The COMMISSARY's rows (IsoQuarters.shop_items): the EQUIPMENT tab, SIDEARMS. An owned one not carried: CARRY.
static func listings(credits: int) -> Array:
	var out := []
	var now := carried()
	for it in items():
		var id := String(it["id"])
		var own := owned(id)
		out.append({"id": UNLOCK + id, "name": String(it["name"]), "tab": "EQUIPMENT", "cat": "SIDEARMS", "price": int(it.get("price", 0)),
			"owned": own, "can": (own and id != now) or (not own and int(it.get("price", 0)) <= credits), "note": String(it.get("desc", "")),
			"equip": "CARRY", "equipped": own and id == now, "square": true})
	return out


## Bought (the credits checked here, taken by the caller) or, owned already, carried from now on. Returns the credits
## spent (0: just carried), -1 refused.
static func take(id: String, credits: int) -> int:
	var it := item(id)
	var pl = _pilots()
	if it.is_empty() or pl == null:
		return -1
	var price := 0
	if not owned(id):
		price = int(it.get("price", 0))
		if price > credits or not pl.grant_unlock(UNLOCK + id, "commissary"):
			return -1
	pl.account["sidearm"] = id
	pl.save_account()
	return price


# ---------------------------------------------------------------- in the field

func setup(main_node, pilot) -> void:
	m = main_node
	p = pilot
	_arm(carried())
	_font = Game.own_font()
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	_hud = Control.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.visible = false
	_hud.draw.connect(_draw_hud)
	layer.add_child(_hud)
	if Net.online():
		Net.fx.connect(_on_fx)
		if Net.is_host():
			Net.hit_request.connect(_on_hit_request)


func _arm(id: String) -> void:
	spec = item(id)
	if spec.is_empty():
		spec = item(default_id())
	rounds = int(spec.get("mag", 0))
	spares = int(spec.get("spares", 0))
	_reload = 0.0
	_cool = 0.0
	if _gun != null:
		_gun.mesh = _model()
		_fit_hand()


func reset() -> void:
	drawn = false
	_draw = 0.0
	_hinted = false
	_arm(String(spec.get("id", default_id())))
	if view != null:
		view.visible = false


func _model() -> Mesh:
	var path := XinbaContent.file("res://assets/sidearms/%s.res" % String(spec.get("model", "")))
	return load(path) as Mesh if ResourceLoader.exists(path) else null


## Each tick from LastResort.update: `ok` = LastResort lets the pilot act (not being eaten, not thrown).
## Boarding (Embark): still "foot" until the cut, the exterior camera on: gun and readout away (a player 2026-12-23).
func tick(dt: float, ok: bool) -> void:
	_usable = ok and spec.size() > 0 and p.alive and p.phase == "foot" and p.scooter == null and p.car == null \
		and not p.feed_held and p.carried_by == null and not p.pod_saved \
		and (m.embark == null or not m.embark.busy())
	if not _usable:
		drawn = false
		_draw = 0.0
		_reload = 0.0
	elif not _hinted:
		_hinted = true
		if m.hud != null:
			m.hud.toast("SIDEARM: [%s] DRAW   [%s] FIRE   [%s] RELOAD" % [KeyBinds.short("sword"), KeyBinds.short("fire_l"), KeyBinds.short("reload")], 4.0)
	_cool = maxf(_cool - dt, 0.0)
	_kick = move_toward(_kick, 0.0, dt * 7.0)
	_draw = move_toward(_draw, 1.0 if drawn else 0.0, dt / DRAW_T)
	if _reload > 0.0:
		_reload -= dt
		if _reload <= 0.0 and spares > 0:
			spares -= 1
			rounds = int(spec.get("mag", 0))
			m.sfx.play("mag_seat", -8.0, 0.08, 0.0, 1.3)
	if _test:
		_test_tick(dt)
	_view_tick(dt)
	_flash_t = maxf(_flash_t - dt, 0.0)
	if _flash != null:
		_flash.visible = _flash_t > 0.0
	if _wflash != null and _wflash.visible:
		_wflash_t -= dt
		_wflash.visible = _wflash_t > 0.0
	_hud_tick()


## Another sortie's pilot's (a custom mission keeps a LastResort each): not shown.
func _process(_dt: float) -> void:
	if Game.last_resort != get_parent() and (_hud.visible or (view != null and view.visible)):
		_hud.visible = false
		_hud_key = ""
		if view != null:
			view.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not _usable or not p.input_enabled or event.is_echo() or TypingGuard.active() or Game.last_resort != get_parent():
		return
	if m.pause_menu != null and m.pause_menu.is_open:
		return
	if event.is_action_pressed("sword"):
		toggle()
	elif event.is_action_pressed("fire_l"):
		if not drawn:
			toggle()
		else:
			fire()
	elif event.is_action_pressed("reload") and drawn:
		reload()


func toggle() -> void:
	if not _usable:
		return
	drawn = not drawn
	if drawn:
		m.sfx.play("rifle_cock", -10.0, 0.08, 0.0, 1.35)
	else:
		_reload = 0.0
		m.sfx.play("sw_detent", -8.0, 0.08)


func reload() -> void:
	if _reload > 0.0 or spares <= 0 or rounds >= int(spec.get("mag", 0)):
		return
	_reload = float(spec.get("reload", 2.0))
	m.sfx.play("mag_release", -8.0, 0.08, 0.0, 1.3)


## One round where the pilot looks (+ the gun's spread). The effect: _strike, the host's say.
func fire() -> void:
	if not drawn or _draw < 0.9 or _cool > 0.0 or _reload > 0.0:
		return
	if rounds <= 0:
		m.sfx.play("sw_detent", -6.0, 0.05, 0.0, 1.6)  # (the click)
		reload()
		return
	rounds -= 1
	_cool = float(spec.get("cool", 0.3))
	_kick = 1.0
	_flash_t = 0.05
	var eye: Vector3 = p.pos + Vector3(0, PilotMech.RIDE_EYE if p.ride_unit >= 0 else PilotMech.FOOT_EYE, 0)
	var sp := 0.0 if _test else deg_to_rad(float(spec.get("spread", 1.0)))
	var b := Basis.from_euler(Vector3(p.aim_pitch, p.yaw, 0.0))
	var dir: Vector3 = (b * Vector3(randf_range(-sp, sp), randf_range(-sp, sp), -1.0)).normalized()
	p.aim_pitch = clampf(p.aim_pitch + deg_to_rad(float(spec.get("climb", 0.5))), deg_to_rad(-75.0), deg_to_rad(75.0))
	m.sfx.play(String(spec.get("sound", "ar_single")), float(spec.get("db", -4.0)), 0.05, 0.0, float(spec.get("pitch", 1.2)))
	var end := _strike(eye, dir, float(spec.get("range", 60.0)))
	var muzzle: Vector3 = eye + b * Vector3(0.14, -0.08, -0.5)
	if Net.online():
		Net.send_fx("sdarm", muzzle, end)
	if rounds == 0 and spares > 0:
		reload()


## The round from `eye` along `dir`: the first of the ground, a building or a BETA. Returns where it stopped.
func _strike(eye: Vector3, dir: Vector3, reach: float) -> Vector3:
	var stop := reach
	var k := 2.0
	while k <= reach:  # (the ground: a few dozen samples, once a shot)
		var q := eye + dir * k
		if q.y < Terrain.height(q.x, q.z):
			stop = k - 1.0
			break
		k += 2.0
	if Game.props != null:
		var hb: Array = Game.props.trace_building(eye, eye + dir * stop)
		if not hb.is_empty():
			stop = eye.distance_to(hb[1])
	var sw = Game.swarm
	var c: Dictionary = sw.trace(eye, eye + dir * stop, 0.0, -1, -1) if sw != null else {}  # (-1: the dead passed over)
	var hp: Vector3 = sw.hit_point if not c.is_empty() else Vector3.INF
	if c.is_empty() and sw != null and sw._grid.is_empty():
		c = _ray_near(sw, eye, dir, stop)  # (the host's grid is empty while nothing hunts anyone: Swarm.update)
		hp = _ray_at
	if c.is_empty():
		var at := eye + dir * stop
		if stop < reach and Game.gore != null:
			Game.gore.dust(at, 0.35)
		return at
	if String(Swarm.bkind(c)) != "warrior":
		_spark(hp, -dir)  # (Tank-class and bigger: off its hide, nothing more)
		if _test:
			LogBatch.out("SIDEARM hit a %s #%d: nothing (a spark)" % [Swarm.bkind(c), int(c["id"])])
		return hp
	if Game.gore != null:
		Game.gore.spurt(hp, -dir, 0.5)
	var dmg := float(spec.get("dmg", 0.0))
	if sw.authority:
		apply(c, dmg, float(spec.get("stun", 1.0)), dir, p.slot)
	else:
		sw.react(c, dir, dmg)  # (seen here now; the host decides)
		Net.request_hit(int(c["id"]), dmg, dir, NET_BITS)
	return hp


## The first live one of those near the line within `len` (the same hit volumes as Swarm.trace: a sphere round its
## middle; a Destroyer-class too). _ray_at: where.
var _ray_at := Vector3.INF
func _ray_near(sw, a: Vector3, dir: Vector3, len: float) -> Dictionary:
	var best := {}
	var bt := INF
	for c in sw.near(a + dir * (len * 0.5), len * 0.5 + 14.0):
		var k := String(Swarm.bkind(c))
		var centre: Vector3 = Swarm.bpos(c) + Vector3(0, float(Swarm._HALF_H.get(k, 1.5)), 0)
		var t := clampf((centre - a).dot(dir), 0.0, len)
		if t < bt and (a + dir * t).distance_to(centre) < float(Swarm._RADIUS.get(k, 2.5)):
			bt = t
			best = c
	_ray_at = a + dir * bt if not best.is_empty() else Vector3.INF
	return best


## The host's (or solo): a sidearm round into a Soldier-class: its damage (a kill's credit to `by`), then, alive, the stun.
static func apply(c: Dictionary, dmg: float, stun: float, dir: Vector3, by: int) -> void:
	var sw = Game.swarm
	if sw == null or not Swarm.balive(c) or String(Swarm.bkind(c)) != "warrior":
		return
	var cause: int = sw.hit_cause
	sw.hit_cause = Swarm.CAUSE_RIFLE
	sw.hit(c, dmg, dir, by)
	sw.hit_cause = cause
	if Swarm.balive(c) and stun > 0.0:
		stun_one(c, stun)


## Its AI held for `secs` (movement and attack, as a blade's cut stuns: Swarm._blade_pause), longer if already held.
static func stun_one(c: Dictionary, secs: float) -> void:
	var sw = Game.swarm
	var id := int(c["id"])
	var until: float = sw._herd_t + secs
	var w: Vector2 = sw._blade_stuns.get(id, Vector2.ZERO)
	sw._blade_stuns[id] = Vector2(maxf(w.x, until), maxf(w.y, until))


## The host: a guest's sidearm round (main_net did its damage as any hit request); the stun, for a known sidearm's damage.
func _on_hit_request(_slot: int, id: int, dmg: float, _dir: Vector3, claw: int) -> void:
	var sw = Game.swarm
	if claw != NET_BITS or sw == null or id < 0 or id >= sw.creatures.size() or Game.last_resort != get_parent():
		return
	var c: Dictionary = sw.creatures[id]
	if not Swarm.balive(c) or String(Swarm.bkind(c)) != "warrior":
		return
	for it in items():
		if absf(float(it.get("dmg", -1.0)) - dmg) < 0.0005:
			stun_one(c, float(it.get("stun", 0.0)))
			return


## Another pilot's shot: the flash and the bang where they stand, and what it struck.
func _on_fx(kind: String, a: Vector3, b: Vector3) -> void:
	if kind != "sdarm" or a.distance_squared_to(b) > 250000.0 or Game.last_resort != get_parent():
		return  # (one pilot's LastResort hears it: a custom sortie keeps one per pilot)
	var d: float = a.distance_to(p.pos) if p != null else 0.0
	if d < 400.0:
		m.sfx.play("ar_single", -2.0, 0.08, d, 1.15, 40.0)
	if d > 250.0:
		return
	if _wflash == null:
		_wflash = _flash_node(1.4)
		Game.world_root.add_child(_wflash)
	_wflash.position = a
	_wflash.visible = true
	_wflash_t = 0.06
	var sw = Game.swarm
	var dir := (b - a).normalized()
	var c: Dictionary = sw.trace(a, b + dir * 0.5, 0.0, -1, -1) if sw != null and a.distance_to(b) > 0.1 else {}
	if c.is_empty():
		if Game.gore != null:
			Game.gore.dust(b, 0.35)
	elif String(Swarm.bkind(c)) == "warrior":
		if Game.gore != null:
			Game.gore.spurt(b, -dir, 0.5)
	else:
		_spark(b, -dir)


func _spark(at: Vector3, out: Vector3) -> void:
	if Game.gore == null:
		return
	for i in 3:
		Game.gore.spark(at, (out + Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 0.8), randf_range(-0.6, 0.6))) * randf_range(4.0, 8.0))


# ---------------------------------------------------------------- the gun in view and the readout

func _view_tick(dt: float) -> void:
	var show: bool = _usable and _draw > 0.0 and m.get("_outside") == true
	if view == null:
		if not show:
			return
		_build_view()
	var cam: Camera3D = m.get("chase_cam")
	if cam != null and view.get_parent() != cam:
		if view.get_parent() != null:
			view.get_parent().remove_child(view)
		cam.add_child(view)
	view.visible = show and view.get_parent() != null
	if not view.visible:
		return
	var down := 1.0 - smoothstep(0.0, 1.0, _draw)
	var rl := 0.0
	if _reload > 0.0:
		var f := 1.0 - _reload / maxf(float(spec.get("reload", 2.0)), 0.01)
		rl = sin(clampf(f, 0.0, 1.0) * PI)
	var bob := sin(p.stride) * 0.006 * minf(p.vel.length() / 3.0, 1.0)
	var at := VIEW_AT + Vector3(bob, -0.24 * down - 0.07 * rl - absf(bob) * 0.5, 0.035 * _kick)
	var b := Basis(Vector3.UP, PI + VIEW_TOE) * Basis(Vector3.RIGHT, -0.9 * down - 0.5 * rl - 0.22 * _kick * float(spec.get("kick", 1.0))) * Basis(Vector3.FORWARD, 0.4 * rl)
	view.transform = Transform3D(b.scaled(Vector3.ONE * SCALE_K), at * SCALE_K)


func _build_view() -> void:
	view = Node3D.new()
	view.name = "SidearmView"
	_gun = MeshInstance3D.new()
	_gun.mesh = _model()
	_gun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(_gun)
	# The suit's glove round the grip and the forearm back out of the picture (the gun's frame: +Z out of the barrel).
	var suit := StandardMaterial3D.new()
	suit.albedo_color = Color(0.17, 0.19, 0.23)
	suit.roughness = 0.8
	suit.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_glove = MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(0.06, 0.075, 0.072)
	_glove.mesh = gb
	_glove.material_override = suit
	_glove.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(_glove)
	_forearm = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.046  # (+Y: the elbow's end)
	cm.bottom_radius = 0.034
	cm.height = 0.4
	cm.radial_segments = 8
	cm.rings = 1
	_forearm.mesh = cm
	_forearm.material_override = suit
	_forearm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(_forearm)
	_fit_hand()
	_flash = _flash_node(0.6)
	var mz: Array = spec.get("muzzle", [0.0, 0.1, 0.19])
	_flash.position = Vector3(float(mz[0]), float(mz[1]), float(mz[2]) + 0.02)
	_flash.visible = false
	view.add_child(_flash)


## The glove round this gun's grip (the middle of its lowest vertices, read once a gun) and the forearm from it back
## and down out of the picture, to the right (the gun's frame: +Z out of the barrel, -X the view's right).
func _fit_hand() -> void:
	if _glove == null or _gun.mesh == null:
		return
	var ab := _gun.mesh.get_aabb()
	var v: PackedVector3Array = _gun.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lo := ab.position.y + ab.size.y * 0.3
	var zs := 0.0
	var n := 0
	for q in v:
		if q.y < lo:
			zs += q.z
			n += 1
	var wrist := Vector3(0.0, ab.position.y + ab.size.y * 0.38, zs / maxf(n, 1))
	_glove.position = wrist
	var dir := Vector3(-0.3, -0.42, -0.8).normalized()  # (back toward the right shoulder)
	_forearm.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), wrist + dir * 0.22)


## A muzzle flash: a bright sprite and a short light (k: its size; the light's range with it).
func _flash_node(k: float) -> Node3D:
	var n := Node3D.new()
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.16, 0.16) * k
	q.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.75, 0.35, 0.9)
	var g := Gradient.new()  # (a soft round burst, not a square)
	g.set_color(0, Color(1.0, 0.95, 0.8, 1.0))
	g.set_color(1, Color(1.0, 0.5, 0.1, 0.0))
	g.add_point(0.35, Color(1.0, 0.72, 0.3, 0.75))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	mat.albedo_texture = gt
	q.material_override = mat
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(q)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.35)
	l.light_energy = 2.0
	l.omni_range = 4.0 * k
	n.add_child(l)
	return n


func _hud_tick() -> void:
	var show: bool = _usable and m.get("_outside") == true and (m.hud == null or m.hud.results.is_empty())
	var key := ""
	if show:
		var state := "RELOADING" if _reload > 0.0 else ("EMPTY" if rounds == 0 and spares == 0 else "")
		key = "%s|%d|%d|%s|%s" % [spec.get("name", ""), rounds, spares, state, drawn]
	if key != _hud_key:
		_hud_key = key
		_hud.visible = show
		_hud.queue_redraw()


func _draw_hud() -> void:
	var w := _hud.size.x
	var h := _hud.size.y
	var r := Rect2(w - 290, h - 104, 260, 74)
	_hud.draw_rect(r, Color(0.0, 0.03, 0.05, 0.55))
	_hud.draw_rect(r, Color(0.45, 0.85, 1.0, 0.45), false, 1.0)
	var cyan := Color(0.45, 0.85, 1.0)
	var amber := Color(1.0, 0.68, 0.2)
	_hud.draw_string(_font, r.position + Vector2(12, 24), Lang.t(String(spec.get("name", ""))), HORIZONTAL_ALIGNMENT_LEFT, 236, 17, amber)
	var line := ""
	if not drawn:
		line = "HOLSTERED   [%s] DRAW" % KeyBinds.short("sword")
	elif _reload > 0.0:
		line = "RELOADING"
	elif rounds == 0 and spares == 0:
		line = "EMPTY"
	else:
		line = "ROUNDS %d   MAGS %d" % [rounds, spares]
	_hud.draw_string(_font, r.position + Vector2(12, 52), Lang.t(line), HORIZONTAL_ALIGNMENT_LEFT, 236, 16, amber if line == "EMPTY" else cyan)
	if drawn:  # (the aim: a dot where the round goes)
		_hud.draw_circle(Vector2(w, h) * 0.5, 2.0, Color(1.0, 0.68, 0.2, 0.85))


# ---------------------------------------------------------------- the check (--sidearm-test, the scene in its report)

## Draws, fires the issued 9 mm at the nearest Soldier-class (staggered, alive), a .44 twice at the next (dead), and at a
## Tank-class (nothing). Prints SIDEARM TEST lines.
func _test_tick(dt: float) -> void:
	_test_t += dt
	var sw = Game.swarm
	if sw == null or not _usable:
		return
	match _test_step:
		0:
			if _test_t < 1.0:
				return
			for kind in ["warrior", "warrior", "tank"]:
				var best := -1
				var bd := INF
				for c in sw.creatures:
					if Swarm.balive(c) and String(Swarm.bkind(c)) == kind and int(c["id"]) not in _test_ids:
						var d: float = Swarm.bpos(c).distance_to(p.pos)
						if d < bd:
							bd = d
							best = int(c["id"])
				_test_ids.append(best)
			if -1 in _test_ids:
				print("SIDEARM TEST FAIL: targets not found %s" % [_test_ids])
				_test_step = 99
				return
			print("SIDEARM TEST carried %s, targets %s, model %s" % [spec.get("id", ""), _test_ids, "loaded" if _model() != null else "MISSING"])
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--sidearm-shots="):
					_shot_dir = a.substr(16)
			_test_aim(0)
			toggle()
			_test_step = 1
			_test_t = 0.0
		1:
			if _draw < 1.0 or _test_t < 1.0:
				return
			if _test_shots == 0:
				_snap("p9_drawn")
				_test_shots = -1
				return
			if _test_t < 1.4:
				return
			_test_shots = 0
			_test_fire(0)
			_snap("p9_firing")
			_test_step = 2
			_test_t = 0.0
		2:
			if _test_t < 0.1:
				return
			var c: Dictionary = sw.creatures[_test_ids[0]]
			print("SIDEARM TEST 9mm on a Soldier-class #%d: alive %s, stunned %s, hp %.2f -> %.2f, rounds %d mags %d" % [_test_ids[0], Swarm.balive(c),
				sw.blade_stunned(_test_ids[0]), _test_hp, float(Swarm.bhp(c)), rounds, spares])
			_arm("r44")
			_test_aim(1)
			_test_step = 3
			_test_t = 0.0
		3:
			if _cool > 0.0 or _test_t < 1.0:
				return
			if _test_shots == 0 and _test_t < 1.4:
				if _test_t < 1.1:
					_snap("r44_drawn")
					_test_t = 1.1
				return
			if Swarm.balive(sw.creatures[_test_ids[1]]) and _test_shots < 3:
				_test_fire(1)
				if _test_shots == 0:
					_snap("r44_firing")
				_test_shots += 1
				_test_t = 0.9
				return
			var c: Dictionary = sw.creatures[_test_ids[1]]
			print("SIDEARM TEST .44 on a Soldier-class #%d: alive %s after %d rounds (hp before the last %.2f)" % [_test_ids[1], Swarm.balive(c), _test_shots, _test_hp])
			_test_step = 6
		6:
			if _cool > 0.0:
				return
			_test_fire(2)
			_test_step = 7
			_test_t = 0.0
		7:
			if _test_t < 0.1:
				return
			var c: Dictionary = sw.creatures[_test_ids[2]]
			print("SIDEARM TEST .44 on a Tank-class #%d: alive %s, hp %.2f -> %.2f, stunned %s" % [_test_ids[2], Swarm.balive(c), _test_hp,
				float(Swarm.bhp(c)), sw.blade_stunned(_test_ids[2])])
			_test_step = 8
			print("SIDEARM TEST DONE")


func _test_fire(i: int) -> void:
	_test_aim(i)
	_test_hp = float(Swarm.bhp(Game.swarm.creatures[_test_ids[i]]))
	fire()


func _test_aim(i: int) -> void:
	var c: Dictionary = Game.swarm.creatures[_test_ids[i]]
	var k := float(Swarm.SIZE_K.get(String(Swarm.bkind(c)), 1.0))
	var at: Vector3 = Swarm.bpos(c) + Vector3(0, 1.3 * k, 0)
	var eye: Vector3 = p.pos + Vector3(0, PilotMech.FOOT_EYE, 0)
	var to := at - eye
	p.yaw = atan2(-to.x, -to.z)
	p.yaw_target = p.yaw
	p.aim_pitch = atan2(to.y, Vector2(to.x, to.z).length())


## (--sidearm-shots) this frame, once drawn: <folder>/<name>.png
func _snap(n: String) -> void:
	if _shot_dir == "":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shot_dir, n])
	print("SIDEARM SHOT %s" % n)
