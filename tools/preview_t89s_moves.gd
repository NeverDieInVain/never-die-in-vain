extends SceneTree
## Every movement a TSF style supports, as a contact sheet of stills (docs/tsf_t89_scratch.md): one machine per
## panel, each driven into its state and posed by MechModel itself, then shot from a front quarter.
## Usage (windowed, muted, a few seconds; --quit=999 keeps the window in the background):
##   godot --path . --resolution 800x800 -s tools/preview_t89s_moves.gd -- OUT.png [STYLE] --quit=999
## Panels: stand (idle stance), crouch, leg jump (just off the ground), hover legs (on the units), NOE glide,
## HAF, firing (arms up, aimed), reload (mid-swap), sidestep (strafing right at 8 m/s), turning on the spot,
## knock-down (lying), get-up (half way), limb loss (left arm, right shin), hatch open.

var out := "shots/t89s_moves.png"
var style := "t89n"
var stage: Node3D
var cam: Camera3D
var frame := 0
var shots: Array[Image] = []
var labels: Array[String] = []
var _cur: MechModel
var _k := 0
var _t0 := 0
const PANELS := ["stand", "crouch", "jump", "hover", "noe", "haf", "fire", "reload", "sidestep", "turn", "down", "getup", "limbs", "hatch"]
const SETTLE := 90  # frames a machine is posed before its shot


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1 and not a[1].begins_with("--"):
		style = a[1]
	stage = Node3D.new()
	get_root().add_child(stage)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.44, 0.4)
	g.material_override = gm
	stage.add_child(g)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 210, 0)
	stage.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	stage.add_child(env)
	cam = Camera3D.new()
	cam.fov = 32.0
	stage.add_child(cam)
	cam.current = true
	_start(0)


func _start(k: int) -> void:
	if _cur:
		_cur.queue_free()
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	_cur = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, style)
	stage.add_child(_cur)
	_k = k
	_t0 = frame
	var m := _cur
	match PANELS[k]:
		"crouch":
			m.crouch = 1.0
		"jump", "hover":
			m.grounded = false
			m.position.y = 6.0
			m.throttle = 0.0 if PANELS[k] == "jump" else 0.8
		"noe":
			m.grounded = false
			m.position.y = 8.0
			m.stance = 1.0
			m.throttle = 0.8
		"haf":
			m.grounded = false
			m.position.y = 8.0
			m.stance = 1.0
			m.haf = 1.0
			m.throttle = 1.0
		"fire":
			m.arms_up = 1.0
			m.aim = Vector2(0.1, 0.15)
		"limbs":
			m.broken = (1 << 2) | (1 << 5)  # (PilotMech.PART_BITS: the left arm, the right leg below the knee)
		"hatch":
			m.set_hatch(1.0)


func _process(_d: float) -> bool:
	frame += 1
	var m := _cur
	var t := frame - _t0
	var dt := 1.0 / 60.0
	match PANELS[_k]:
		"jump":
			if t < SETTLE - 12:
				m.grounded = true
				m.position.y = 0.0
			else:
				m.grounded = false
				m.position.y += 9.0 * dt
		"hover":
			m.position.y = 6.0
		"noe", "haf":
			m.position.z -= 60.0 * dt
		"sidestep":
			m.position.x += 8.0 * dt
			m.stride += 8.0 * dt / 7.0
		"turn":
			m.rotation.y += 0.9 * dt
		"reload":
			if t == SETTLE - 40:
				m.start_reload(1, 2.8)
		"fire":
			if t > 40 and t % 6 == 0:
				m.fire_rifle(t / 6 % 2)
		"down":
			if t == 5:
				m.fall_kind = "blow"
				m.fallen = true
		"getup":
			if t == 5:
				m.fall_kind = "blow"
				m.fallen = true
	var settle := SETTLE + (200 if PANELS[_k] == "down" else 0) + (260 if PANELS[_k] == "getup" else 0)
	if PANELS[_k] == "getup" and t == SETTLE + 200:
		m.fallen = false
	var p := m.global_position
	var focus := p + Vector3(0, 8.5 if PANELS[_k] != "down" else 3.0, 0)
	cam.look_at_from_position(focus + Vector3(-24, 6, -34), focus)
	if t == settle:
		pass
	elif t == settle + 3:
		var im := get_root().get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		shots.append(im)
		if _k + 1 < PANELS.size():
			_start(_k + 1)
		else:
			_finish()
	return false


func _finish() -> void:
	var sw := shots[0].get_width()
	var sh := shots[0].get_height()
	var cols := 7
	var rows := int(ceil(shots.size() / float(cols)))
	var cw := int(sw * 0.7)
	var sheet := Image.create(cw * cols, sh * rows, false, Image.FORMAT_RGBA8)
	for k in shots.size():
		sheet.blit_rect(shots[k], Rect2i((sw - cw) / 2, 0, cw, sh), Vector2i((k % cols) * cw, (k / cols) * sh))
	sheet.save_png(out)
	print("SAVED ", out, " panels: ", ", ".join(PANELS))
	quit()
