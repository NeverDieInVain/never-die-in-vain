class_name PodFeed
extends CanvasLayer
## EJECTION v2, first person (the Developer 2026-10-22): after the J the pilot stays in the seat. The cockpit is
## unchanged (locked), but its screens have lost the machine's sensors (FeedSplash "fault": black, the error lines)
## and the cabin's on its red emergency light (Cockpit.set_emergency). This is the rest of it, over the cockpit view:
##   * the POD CAM: the block's own emergency camera (EjectPod.CAM_MOUNT, on the roof's rear corner) patched into the
##     pilot's eye feed, in a CORNER: a small low-res picture at a low rate (RES at HZ; one SubViewport on the main
##     world, freed with this), grainy, near-monochrome, a wide fisheye, REC and a clock; it drops to snow on hard
##     knocks (cut()). Flying it looks the way the block flies; down, it slews round to look back at the machine.
##   * the G's grey-out at the edges through the motor's burn (grey), and the red emergency pulse (red).
##   * the bang's deafness: the whole mix muffled (a low-pass on Master) and a ringing tone, easing back (deafen()).
## LastResort makes it at the J and frees it when the pilot climbs out, dies, or the simulator resets.

const RES := Vector2i(200, 150)  # the camera's own pixels (shown at 2x)
const HZ := 12.0  # its frame rate
const SHOW := Vector2(400, 300)
const MARGIN := Vector2(28, 210)  # from the screen's top-right corner (under the radio's box and the roster)

var m  # main.gd
var pod: EjectPod
var vp: SubViewport
var cam: Camera3D
var t := 0.0
var cut_t := 0.0  # s of no signal left
var grey := 0.0  # 0..1 the grey-out (the owner sets it)
var red := 0.0  # 0..1 the emergency pulse's strength
var _frame_t := 0.0
var _dump := "--podcamdump" in OS.get_cmdline_user_args()
var _view: TextureRect
var _mat: ShaderMaterial
var _vig: ColorRect
var _vig_mat: ShaderMaterial
var _over: Control
var _look := Basis()
var _lp: AudioEffectLowPassFilter
var _deaf := 0.0  # 0..1
var _ring: AudioStreamPlayer
static var _ring_wav: AudioStreamWAV

const FEED_SHADER := """
shader_type canvas_item;
uniform float t = 0.0;
uniform float signal_k = 1.0;
uniform float shake = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 c = UV - 0.5;
	float r2 = dot(c, c);
	vec2 uv = 0.5 + c * (0.8 + 0.62 * r2);
	float row = floor(UV.y * 75.0);
	uv.x += (hash(vec2(row, floor(t * 12.0))) - 0.5) * (0.004 + 0.03 * shake);
	vec3 col = texture(TEXTURE, uv).rgb;
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	l = pow(max(l, 0.0), 0.8) * 1.2;
	float n = hash(floor(UV * vec2(200.0, 150.0)) + fract(t * 7.0) * 91.0);
	l = l * 0.8 + (n - 0.5) * 0.3;
	l *= 0.86 + 0.14 * sin(UV.y * 470.0 + t * 30.0);
	vec3 mono = vec3(l * 0.8, l, l * 0.74);
	mono *= smoothstep(0.78, 0.3, length(c * vec2(1.05, 1.0)));
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { mono = vec3(0.0); }
	float snow = hash(floor(UV * vec2(150.0, 112.0)) + floor(t * 30.0) * 1.7);
	mono = mix(vec3(snow * 0.75), mono, signal_k);
	COLOR = vec4(mono, 1.0);
}
"""

const VIG_SHADER := """
shader_type canvas_item;
uniform float grey = 0.0;
uniform float red = 0.0;
void fragment() {
	vec2 c = UV - 0.5;
	float d = length(c * vec2(1.5, 1.0));
	float g = clamp(smoothstep(0.18, 0.8, d) * grey * 1.35 + grey * 0.18, 0.0, 0.94);
	float r = clamp(red * smoothstep(0.3, 0.95, d) * 0.55, 0.0, 0.6);
	vec3 col = mix(vec3(0.0), vec3(0.55, 0.0, 0.0), r / (g + r + 0.0001));
	COLOR = vec4(col, max(g, r));
}
"""


func _init(main_node, the_pod: EjectPod) -> void:
	m = main_node
	pod = the_pod


func _ready() -> void:
	layer = 60  # (over the cockpit view and the HUD; CockpitDeath's and HatchCam's layers are above it)
	process_priority = 100  # (after the pod's moved and turned this frame: else the lens is a frame behind, inside its own block)
	vp = SubViewport.new()
	vp.size = RES
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if m != null and m.world_vp != null:
		vp.world_3d = m.world_vp.find_world_3d()  # (its own world: own_world_3d, so world_3d itself is null)
	add_child(vp)
	cam = Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (moved at its own 12 Hz: drawn where it's put)
	cam.fov = 112.0
	cam.near = 0.25
	cam.far = 700.0
	vp.add_child(cam)
	cam.current = true
	_vig = ColorRect.new()
	_vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vig_mat = ShaderMaterial.new()
	_vig_mat.shader = Shader.new()
	_vig_mat.shader.code = VIG_SHADER
	_vig.material = _vig_mat
	add_child(_vig)
	_view = TextureRect.new()
	_view.texture = vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = FEED_SHADER
	_view.material = _mat
	add_child(_view)
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
	_layout()
	get_viewport().size_changed.connect(_layout)
	_ring = AudioStreamPlayer.new()
	_ring.bus = Game.sfx_bus()
	_ring.stream = _ring_stream()
	_ring.volume_db = -80.0
	add_child(_ring)


func _layout() -> void:
	var w := get_viewport().get_visible_rect().size
	var k := clampf(w.y / 1080.0, 0.6, 1.5)
	var sz := SHOW * k
	var at := Vector2(w.x - sz.x - MARGIN.x * k, MARGIN.y * k)
	_view.position = at
	_view.size = sz
	UiScale.fit(vp, sz, RES)
	_view.texture_filter = UiScale.filter()
	_over.position = at - Vector2(6, 22) * k
	_over.size = sz + Vector2(12, 40) * k
	_over.set_meta("k", k)


## A knock: the picture drops to snow for `s` seconds.
func cut(s: float) -> void:
	cut_t = maxf(cut_t, s)


## The bang's deafness: everything muffled and a ring in the ears, `k` 0..1, easing back over a few seconds.
func deafen(k: float) -> void:
	_deaf = maxf(_deaf, clampf(k, 0.0, 1.0))
	if _lp == null:
		_lp = AudioEffectLowPassFilter.new()
		_lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(0, _lp)
	_ring.volume_db = linear_to_db(0.28 * _deaf)
	if not _ring.playing:
		_ring.play()


func _process(dt: float) -> void:
	t += dt
	cut_t = maxf(cut_t - dt, 0.0)
	visible = not (m != null and (m.chase or m._outside))  # (the eye feed is the seat's: not over an outside view)
	if not is_instance_valid(pod):
		return
	# The pod's camera: along the flight; once down, slewing round to the machine it left.
	var xf := pod.cam_xform()
	var want := xf.basis * Basis(Vector3.UP, PI)  # (the lens looks out of the tail: the block's +z)
	if pod.landed and m != null and m.player != null:
		var to: Vector3 = Game.to_render(m.player.mech_pos + Vector3(0, 8.0, 0)) - xf.origin
		if to.length() > 1.0:
			want = Basis.looking_at(to.normalized(), Vector3.UP)
	_look = want if _look == Basis() else _look.slerp(want.orthonormalized(), minf(dt * (1.2 if pod.landed else 8.0), 1.0)).orthonormalized()
	_frame_t += dt
	if _frame_t >= 1.0 / HZ and cut_t <= 0.0:
		_frame_t = 0.0
		cam.global_transform = Transform3D(_look, xf.origin)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		if _dump and m.shots_dir != "" and fmod(t, 0.5) < 1.0 / HZ:
			var img := vp.get_texture().get_image()
			if img:
				img.save_png("%s/podcam_%05.2f.png" % [m.shots_dir, t])
			LogBatch.out("PODCAM t %.2f cam %s pod %s world %s cur %s" % [t, cam.global_position.round(), pod.global_position.round(), vp.world_3d, cam.current])
	var shake: float = m.cockpit.trauma if m != null and m.cockpit != null else 0.0
	_mat.set_shader_parameter(&"t", t)
	_mat.set_shader_parameter(&"signal_k", 0.0 if cut_t > 0.0 else 1.0)
	_mat.set_shader_parameter(&"shake", clampf(shake, 0.0, 1.0))
	_vig_mat.set_shader_parameter(&"grey", grey)
	_vig_mat.set_shader_parameter(&"red", red * (0.55 + 0.45 * sin(t * 5.0)))
	# The deafness easing back.
	if _deaf > 0.0:
		_deaf = maxf(_deaf - dt * 0.32, 0.0)
		if _lp:
			_lp.cutoff_hz = lerpf(20000.0, 450.0, pow(_deaf, 0.6))
		_ring.volume_db = linear_to_db(maxf(0.28 * _deaf * _deaf, 0.0001))
		if _deaf <= 0.0:
			_ring.stop()
	_over.queue_redraw()


func _draw_over() -> void:
	var k: float = _over.get_meta("k", 1.0)
	var f := FeedSplash.font()
	var s := _over.size
	var inner := Rect2(Vector2(6, 22) * k, s - Vector2(12, 40) * k)
	_over.draw_rect(inner.grow(2.0), Color(0.05, 0.06, 0.05, 0.9), false, 3.0)
	var green := Color(0.55, 0.9, 0.55)
	var fs := int(13 * k)
	_over.draw_string(f, Vector2(6 * k, 16 * k), Lang.t("POD CAM 1  緊急カメラ"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, green)
	if fmod(t, 1.0) < 0.6:
		_over.draw_circle(Vector2(s.x - 58 * k, 11 * k), 5.0 * k, Color(1.0, 0.15, 0.1))
		_over.draw_string(f, Vector2(s.x - 50 * k, 16 * k), Lang.t("REC"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.3, 0.25))
	var et := t
	var stamp := "'98  T+%02d:%02d.%02d" % [int(et / 60.0), int(et) % 60, int(fmod(et, 1.0) * 100.0)]
	_over.draw_string(f, Vector2(10 * k, s.y - 4 * k), Lang.t(stamp), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, green)
	var alt := ""
	if m != null and m.player != null:
		alt = "ALT %3d  %3d km/h" % [roundi(m.player.agl), roundi(m.player.speed_kmh())]
	_over.draw_string(f, Vector2(0, s.y - 4 * k), Lang.t(alt + "  "), HORIZONTAL_ALIGNMENT_RIGHT, s.x, fs, green)
	if cut_t > 0.0:
		_over.draw_string(f, Vector2(0, s.y * 0.55), Lang.t("NO SIGNAL"), HORIZONTAL_ALIGNMENT_CENTER, s.x, int(22 * k), Color(1.0, 0.95, 0.9))


func _exit_tree() -> void:
	if _lp != null:
		for i in AudioServer.get_bus_effect_count(0):
			if AudioServer.get_bus_effect(0, i) == _lp:
				AudioServer.remove_bus_effect(0, i)
				break
		_lp = null


## The ringing in the ears: a few seconds of a high, slightly beating tone (made once).
static func _ring_stream() -> AudioStreamWAV:
	if _ring_wav != null:
		return _ring_wav
	var rate := 22050
	var n := rate * 4
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var tt := float(i) / rate
		var v := sin(TAU * 3520.0 * tt) * 0.6 + sin(TAU * 3527.0 * tt) * 0.4
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 12000.0))
	_ring_wav = AudioStreamWAV.new()
	_ring_wav.format = AudioStreamWAV.FORMAT_16_BITS
	_ring_wav.mix_rate = rate
	_ring_wav.stereo = false
	_ring_wav.data = data
	_ring_wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_ring_wav.loop_end = n - 1  # (the last sample, not one past it: the mixer plays the loop's end too)
	return _ring_wav
