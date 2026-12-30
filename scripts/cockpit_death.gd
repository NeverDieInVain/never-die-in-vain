class_name CockpitDeath
extends Node
## The player's own death seen from the seat, for the two deaths the cockpit itself shows:
##
## The self-destruct (sd_flash, from LastResort._detonate with the pilot inside): the charge goes
## off under the seat. A blinding white-orange flash fills the view on the blast's slam, and a
## third of a second later it's a hard cut to black and silence: no external camera, no lingering
## on the wreck. Held a beat, then SIGNAL LOST fades up out of it. (Everyone else, and the datalink
## cams, see the explosion from outside as ever: LastResort.blast.)
##
## Crushed (crush, from LastResort.crushed: the player killed lying downed by a Grappler-class or
## a Destroyer-class; never a Tank / Soldier-class breach, which stays BreachScene's / HatchCam's):
##   0.0  the blow: the front video screen ruptures (screen_feed.gdshader's damage / rupture /
##        bulge: the picture tears, rolls, splits its colour channels, dead and stuck blocks and
##        lines spread; the panel bulges in and splits open round the hit, the image smeared out
##        across the splits, the backlight bleeding through, sparks from behind); a side screen
##        goes at 0.55 s, the chin screen at 1.1 s (CRACK_T)
##   1.5  the feeds give out: the pictures die (only the backlight bleed through the splits,
##        fading), a dim red emergency light, the HUD nearly gone (DARK_T)
##   1.9  in the dark, heavy bangs on the hull (BANGS): each a jolt, a dent (the frame steps in),
##        a spit of sparks
##   3.3  the cockpit implodes (IMPLODE_T): the panels and framing fold in toward the pilot, the
##        roof comes down, bent plates swing in from the edges, the metal shrieks and grinds
##   4.2  a strut's point punches through the front screen (POKE_T); 4.75 it drives into the seat
##        (STRUT_T), and it's a hard cut to black (CUT_T)
## LastResort kills the pilot at CRUSH_T (the frame the black comes down). PS2-stylised and cheap:
## the cockpit's own meshes moved (their transforms; the merged dress mesh squashed as one), a
## handful of extra boxes, the panels' own shader (no extra draw: uniforms, and a subdivided quad
## for the bulge while it runs), a pooled spark emitter, two lights.
##
## A Soldier-class squeezes in (soldier_in, from LastResort._breached when the BETA at the hatch is a
## Soldier-class: small enough to force its way in after the pilot rather than drag them out):
##   0.0  the hatch torn open, daylight through the hole, then its bulk forced in through it in
##        lurches (shoulders squashed, the torn frame straining), filling the space (SQUEEZE)
##   3.0  its head goes down at the pilot's legs: chewing (implied, below the frame edge, the jaw
##        and the bobbing skull), blood on the lens, every bite dragging the pilot a little further
##        forward and down; the pilot screams in horror throughout (EatenVox, by gender) (CHEW_T)
##   6.4  it rises and pulls them into its mouth, the scream choking to a gurgle (PULL_T); black
## With a pilot's own lines (BreachScene.soldier_lines, the clean seat takes: voice_as), the
## Tank-class drag-out's structure instead: their plea from the hatch tearing, the chewing running
## on until its "cut", then the pull into the mouth on their scream, cut dead into black and silence
## SOLDIER_BITE_T s later. The pilot's view squirms with them (PilotFigure.squirm_effort's bursts).
## Everything it touched goes back on reset() (the simulator's fresh machine).
##
## AESTHETICS > DEATH SEQUENCES on OFF (Game.death_scenes; the Developer 2026-12-17: "toggle for cockpit death sequences on/off, default
## on", "death can instead just be fade to static and then mission info"): none of the above, nor the drag-out (HatchCam) or being eaten
## on foot (BetaFeed): LastResort kills you at once and every death is fade(): the picture goes to static, then SIGNAL LOST.
##
## Tests: with --shots (or --crushlog), "COCKPIT DEATH" lines at each stage.

const CRACK_T := 0.0
const DARK_T := 1.5
const BANGS := [1.95, 2.55, 3.0]
const IMPLODE_T := 3.3
const POKE_T := 4.2  # the strut's point through the front screen...
const STRUT_T := 4.75  # ...and into the seat
const CUT_T := 4.95
const CRUSH_T := 5.0  # (LastResort: the kill, as the black comes down)
const SD_WHITE_T := 0.32  # the self-destruct's flash, then black
const BLACK_T := 2.0  # black and silence before SIGNAL LOST comes up out of it
const BLACK_UNDER := 0  # the held black's canvas layer once the beat's over: under the HUD
const CHEW_T := 3.0  # the Soldier-class: through the hatch by now, at the legs...
const PULL_T := 6.4  # ...then pulling the pilot into its mouth...
const SOLDIER_CUT := 8.3  # ...black
const SOLDIER_T := 8.4  # (LastResort: the kill)
const SOLDIER_K_LORE := 1.1  # .. and in the LORE room, which is real size: at 1.9 its body filled the whole hole from outside, no daylight round it
const SOLDIER_K := 1.9  # its puppet's size in the seat's view (the cockpit view is drawn bigger than life: HatchCam.COCKPIT_K)

static var inst: CockpitDeath
## The player's own Soldier-class death uses this pilot's own takes (a debug scene's "player":
## {"voice_as": "02"}: you in Tsukikage's seat); "": the generic EatenVox pool.
static var voice_as := ""

var m  # main.gd
var kind := ""  # "": nothing; "crush" | "sd" | "smash" | "soldier" | "impale" | "laser" | "quiet" (PodPistol) | "static" (DEATH SEQUENCES OFF)
var crush_by := ""  # "grappler" | "destroyer"
var t := 0.0
var _stage := -1
var _bang_i := 0
var _black: CanvasLayer
var _black_rect: ColorRect
var _black_t := -1.0
var _muted := false
var _hud_a := 1.0
# what the crush moved, to put it all back
var _orig := {}  # Node3D -> Transform3D
var _bend := {}  # Node3D -> [Vector3 pull (0..1 toward the pilot), Vector3 rot (rad), float drop]
var _dent := 0.0  # 0..1 the frame stepped in by the bangs
var _crush := 0.0  # 0..1 the implosion
var _added: Array[Node] = []
var _scr := {}  # feed index -> {mat, damage, rupture, bulge, dead, on}: the screens being destroyed
var _panel_mesh := {}  # panel -> its own mesh (swapped for a subdivided one for the bulge)
var _plates: Array = []  # [node, from Transform3D, to Transform3D]
var _strut: Node3D
var _strut_from := Vector3.ZERO
var _strut_to := Vector3.ZERO
var _sparks: Array[CPUParticles3D] = []
var _spark_i := 0
var _spark_light: OmniLight3D
var _red: OmniLight3D
var _env: Environment
var _env_ambient := -1.0
var _env_col := Color.WHITE
var _spark_t := 0.0
var _log := false
# the Soldier-class squeezing in
var _sol := {}  # BreachScene.make_beta: node, jaw, arms
var _hole: Node3D
var _shards: Array = []  # [node, base rotation]
var _flood: OmniLight3D
var _chew_t := 0.0
var _bite_n := 0
var _scream_t := 0.0
var _gurgled := false
var _pull := 0.0  # 0..1 the pilot dragged toward the mouth
var _blood_layer: CanvasLayer
var _blood: Control
var _splats: Array = []  # [pos, radius, born t]
var _hidden: Array = []  # the cockpit nodes hidden for the torn hole
var _own := {}  # BreachScene.soldier_lines (seat): the pilot's own plea and scream ({}: the pool)
var _s_pull := PULL_T  # this one's pull into the mouth...
var _s_cut := SOLDIER_CUT  # ...and its cut to black
var _voice: AudioStreamPlayer  # the pilot's own plea / scream, in their own ears
var _bit := false
var _sq_seed := 0.0


func setup(main) -> void:
	m = main
	inst = self
	name = "CockpitDeath"
	process_priority = 61  # (after HatchCam, which stands down the frame the crush begins)
	_log = m.shots_dir != "" or "--crushlog" in OS.get_cmdline_user_args() or "--breachlog" in OS.get_cmdline_user_args()
	voice_as = ""  # (a debug scene sets it again after this: DebugScenes.setup)


## The black is down (or on its way), its beat not over: the wing's grief call waits for it (main.gd _on_died), and so does Spectate.
static func blacked() -> bool:
	return inst != null and is_instance_valid(inst) and inst.kind != "" and (inst.t if inst.kind == "static" else inst._black_t) < BLACK_T


## The cockpit isn't to be seen any more: the black is down for good, or the static's all over it. On a monitor they cover the window; in
## VR they only cover the HUD's sheet, so VrRig takes the room away.
static func covered() -> bool:
	return inst != null and is_instance_valid(inst) and inst.kind != "" and (inst._black_t >= 0.0 or inst.kind == "quiet" or inst.kind == "static" and inst.t >= STATIC_IN)


# --- DEATH SEQUENCES OFF ---

const STATIC_IN := 0.7  # s: the picture's all static...
const STATIC_DIM := 1.1  # ...it starts to dim, the HUD's SIGNAL LOST coming up on it...
const STATIC_DIMMED := 1.9  # ...and it's down to STATIC_LEFT
const STATIC_LEFT := 0.14
const STATIC_GONE := Vector2(2.5, 6.0)  # (and what's left dies away between these: black, as after the scenes)
var _static: ColorRect


## You're dead, however it was (LastResort.on_died): the picture breaks up into static, then the mission info on what's left of it.
func fade() -> void:
	if kind != "":
		return
	kind = "static"
	t = 0.0
	_static = ColorRect.new()
	_static.set_anchors_preset(Control.PRESET_FULL_RECT)
	_static.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mt := ShaderMaterial.new()
	mt.shader = load("res://shaders/signal_static.gdshader")
	mt.set_shader_parameter("cover", 0.0)
	_static.material = mt
	var v: Control = m.chase_view  # (over the view, from the seat or outside; under the HUD and everything after it)
	v.get_parent().add_child(_static)
	v.get_parent().move_child(_static, v.get_index() + 1)
	m.hud.modulate.a = 0.0
	m.audio.breach_alarm = false
	m.audio.static_burst()
	if _log:
		LogBatch.out("COCKPIT DEATH static: the picture going at %.2f s" % m.mission_t)


## Is the static still spreading over the picture (HatchCam leaves the dark cockpit be till it has)?
static func going() -> bool:
	return inst != null and is_instance_valid(inst) and inst.kind == "static" and inst.t < STATIC_IN


func _static_tick(dt: float) -> void:
	var mt: ShaderMaterial = _static.material
	mt.set_shader_parameter("cover", clampf(t / STATIC_IN, 0.0, 1.0))
	mt.set_shader_parameter("level", lerpf(1.0, STATIC_LEFT, smoothstep(STATIC_DIM, STATIC_DIMMED, t)) * (1.0 - smoothstep(STATIC_GONE.x, STATIC_GONE.y, t)))
	m.hud.modulate.a = 0.0 if t < STATIC_DIM else move_toward(m.hud.modulate.a, 1.0, dt / 0.6)


# --- the sidearm in the pod (PodPistol) ---

const QUIET_SHOT := 0.12  # s of black before the one sound...
const QUIET_CUT := 0.6  # ...and then the silence
var _quiet_snd := Callable()


## Black at once, the sound after it, silence. The same with DEATH SEQUENCES off: nothing is ever shown.
func quiet(sound: Callable) -> void:
	if kind != "":
		reset()
	kind = "quiet"
	t = 0.0
	_stage = -1
	_quiet_snd = sound
	_make_black(Color.BLACK)
	m.hud.modulate.a = 0.0
	m.radio.cut()
	m.audio.breach_alarm = false
	if _log:
		LogBatch.out("COCKPIT DEATH quiet: black at %.2f s" % m.mission_t)


func _quiet_tick() -> void:
	m.hud.modulate.a = 0.0
	if _stage < 0 and t >= QUIET_SHOT:
		_stage = 0
		_quiet_snd.call()
	if t >= QUIET_CUT:
		_cut_to_black()


# --- the self-destruct ---

## The charge under the seat goes: white-hot, then black.
func sd_flash() -> void:
	if kind != "":
		return
	kind = "sd"
	t = 0.0
	_make_black(Color(1.0, 0.72, 0.38, 0.75))
	m.cockpit.flash = 1.0
	m.cockpit.jolt(1.4)
	m.audio.thump(1.0)
	m.audio.boom(1.0)
	m.last_resort.hull_sound("sd_slam", 6.0)
	_hud_a = m.hud.modulate.a
	m.hud.modulate.a = 0.0
	if _log:
		LogBatch.out("COCKPIT DEATH sd: flash at %.2f s" % m.mission_t)


# --- smashed (a lethal collision at speed) ---

## Flown into something big and hard fast enough to die of it (PilotMech.crash / the lethal landing, the
## Developer 2026-10-15), and NOT the crush (something bashing its way in over seconds): one violent hit,
## then a split second of the cockpit mangled. The hit (SMASH_HIT s): a short flash, the hardest jolt, the
## head thrown forward into the straps. Then at once the wreck: the front driven back at the seat in one
## piece (SMASH_DRIVE), the crush's bent plates jammed in at full, every screen burst and cracked on its
## frozen last picture, sparks spitting, a red emergency light; held a split second, then a fast fade to
## black (SMASH_FADE .. SMASH_BLACK), then the usual black, silence and SIGNAL LOST.
const SMASH_HIT := 0.08
const SMASH_FADE := 0.42
const SMASH_BLACK := 0.6
const SMASH_DRIVE := 0.75  # m the front comes back at the seat (scaled by how far forward each part sits)


func smash(what: String) -> void:
	if kind != "":
		return
	kind = "smash"
	crush_by = what
	t = 0.0
	_stage = -1
	_hud_a = m.hud.modulate.a if m.hud.modulate.a > 0.5 else 1.0
	_to_seat()  # (it's seen from the seat)
	var c: Cockpit = m.cockpit
	if c.screens != "video":
		c.set_screens("video")
		m._sync_views()
	c.video_fade = 1.0
	c._apply_video_fade()
	_build()
	c.jolt(2.0)
	c.flash = 0.75
	c.trauma = 1.0
	c.head_vel += Vector3(0.0, -3.5, -7.0) * Game.settings.get("shake", 1.0)  # (thrown forward into the straps)
	m.audio.thump(1.0)
	m.audio.boom(1.0)
	m.last_resort.hull_sound("crash_impact", 10.0)
	m.last_resort.hull_sound("crush_metal", 6.0)
	m.hud.modulate.a = 0.0
	_make_black(Color(0, 0, 0, 0))
	if _log:
		LogBatch.out("COCKPIT DEATH smash (%s) at %.2f s" % [what, m.mission_t])


func _smash_tick(dt: float) -> void:
	var c: Cockpit = m.cockpit
	c.trauma = 1.0
	if _stage < 0 and t >= SMASH_HIT:
		# The wreck, all at once: the screens burst on their last picture, the plates jammed in.
		_stage = 0
		m.world_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # (the pictures frozen)
		c.side_feeds = false
		for fi in c.feeds.size():
			_rupture(fi, Vector2(randf_range(0.3, 0.7), randf_range(0.3, 0.65)))
		for pl in _plates:
			(pl[0] as Node3D).visible = true
			(pl[0] as Node3D).transform = pl[2]
		_lights_down()
		m.last_resort.hull_sound("screen_burst", 6.0)
		m.last_resort.hull_sound("spark_burst", 4.0)
		for i in 8:
			_spark(Vector3(randf_range(-1.3, 1.3), randf_range(-0.4, 1.3), randf_range(-1.4, -0.5)))
		if _log:
			LogBatch.out("COCKPIT DEATH smash: mangled at %.2f s" % m.mission_t)
	var k := clampf(t / SMASH_HIT, 0.0, 1.0)
	var drive := 1.0 - pow(1.0 - k, 3.0)
	# The front driven straight back at the seat, the further forward the further, the roof down onto it,
	# twisted: one piece crumpled toward the pilot.
	for n in _orig:
		if not is_instance_valid(n):
			continue
		var o: Transform3D = _orig[n]
		var front := clampf(-o.origin.z / 2.0, 0.0, 1.0)  # (how far ahead of the seat it sits)
		var to := o.origin + Vector3(0.0, -0.4 * drive * (0.4 + front), SMASH_DRIVE * drive * (0.3 + front))
		var b: Array = _bend[n]
		var rot: Vector3 = (b[1] as Vector3) * 0.6 * drive
		var bs := Basis.from_euler(rot) * o.basis
		if n == c.dress:
			bs = bs.scaled(Vector3(1.0 - 0.2 * drive, 1.0 - 0.25 * drive, 1.0 - 0.3 * drive))
		(n as Node3D).transform = Transform3D(bs, to)
	CockpitLoreWreck.apply(c, 3 if _stage >= 0 else 0, drive * 0.85, dt)  # (LORE: the room driven in with it)
	if _stage >= 0:
		_screens_tick(dt)
		if randf() < dt * 14.0:
			_spark(Vector3(randf_range(-1.3, 1.3), randf_range(-0.4, 1.3), randf_range(-1.3, -0.5)))
		if _red:
			_red.light_energy = 3.0 + 1.5 * randf()
	_spark_light_decay(dt)
	_black_rect.color = Color(0, 0, 0, smoothstep(SMASH_FADE, SMASH_BLACK, t))
	if t >= SMASH_BLACK:
		_cut_to_black()


# --- lasered (a Laser-class beam on your machine) ---

## Burned by a Laser-class (LastResort.lasered; the Developer 2026-10-17: "as you get hit, you get a death bark of
## extreme pain as you are superheated to a thousand C ... maybe 0.5 seconds"). From the seat, LASER_T all told:
## the beam punches a white-hot glare through the front screen, the jolt, the screens bursting; the view
## shimmering and going orange-white, char blistering out across it (shaders/laser_burn.gdshader), the cockpit
## glowing and sagging in the heat, sizzling, under the pilot's scream (LastResort's me_lasered); at LASER_BLOW
## the machine goes up: a white flash, the bang, and the cut to black and silence (the world's explosion is
## LastResort._finish_death's).
const LASER_BLOW := 0.48
const LASER_CUT := 0.58
const LASER_T := 0.6  # (LastResort: the kill, as the black comes down)

var _burn_layer: CanvasLayer
var _burn_mat: ShaderMaterial
var _heat_light: OmniLight3D
## (LaserKill, 2026-10-25) The beam MELTS THROUGH the front of the cockpit (laser_burn.gdshader's `melt`: a
## molten-lipped hole opening round the glare, the beam's white core through it); then the machine either goes
## up (the white flash, as ever) or, `burn`, bursts into flames: the fire floods in through the hole (an orange
## flash) before the black. As the world sees it (LaserKill's outcome at LASER_BLOW).
var _laser_burn := false


func laser(burn := false) -> void:
	if kind != "":
		return
	kind = "laser"
	_laser_burn = burn
	t = 0.0
	_stage = -1
	_hud_a = m.hud.modulate.a if m.hud.modulate.a > 0.5 else 1.0
	_to_seat()  # (it's seen from the seat)
	var c: Cockpit = m.cockpit
	if c.screens != "video":
		c.set_screens("video")
		m._sync_views()
	c.video_fade = 1.0
	c._apply_video_fade()
	_build()
	_heat_light = OmniLight3D.new()
	_heat_light.light_color = Color(1.0, 0.55, 0.2)
	_heat_light.omni_range = 6.0
	_heat_light.light_energy = 0.0
	_heat_light.position = Vector3(0.3, 0.9, -1.4)
	c.add_child(_heat_light)
	_added.append(_heat_light)
	_burn_layer = CanvasLayer.new()
	_burn_layer.layer = 100
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_burn_mat = ShaderMaterial.new()
	_burn_mat.shader = load("res://shaders/laser_burn.gdshader")
	rect.material = _burn_mat
	_burn_layer.add_child(rect)
	add_child(_burn_layer)
	_added.append(_burn_layer)
	_make_black(Color(0, 0, 0, 0))
	# The beam hits.
	_rupture(0, Vector2(0.56, 0.3))
	c.jolt(2.0)
	c.flash = 1.0
	c.trauma = 0.8
	m.audio.thump(0.8)
	m.audio.boom(0.5)
	m.last_resort.hull_sound("screen_burst", 8.0)
	m.last_resort.hull_sound("spark_burst", 6.0)
	m.sfx.play("tank_hiss", 12.0, 0.05)  # (everything round the pilot boiling)
	m.hud.modulate.a = _hud_a * 0.4
	for i in 5:
		_spark(Vector3(randf_range(-0.9, 0.9), randf_range(0.2, 1.2), randf_range(-1.4, -0.9)))
	if _log:
		LogBatch.out("COCKPIT DEATH laser at %.2f s" % m.mission_t)


func _laser_tick(dt: float) -> void:
	var c: Cockpit = m.cockpit
	var heat := clampf(t / LASER_BLOW, 0.0, 1.0)
	_burn_mat.set_shader_parameter("heat", heat)
	_burn_mat.set_shader_parameter("tsec", t)
	_burn_mat.set_shader_parameter("melt", sqrt(clampf((t - 0.04) / 0.36, 0.0, 1.0)))
	_heat_light.light_energy = (4.0 + 18.0 * heat) * (0.8 + 0.4 * randf())
	_heat_light.light_color = Color(1.0, 0.45, 0.15).lerp(Color(1.0, 0.95, 0.85), heat)
	c.trauma = maxf(c.trauma, 0.5 + 0.5 * heat)
	c.static_amount = maxf(c.static_amount, 0.2 + 0.5 * heat)
	m.hud.modulate.a = _hud_a * 0.4 * (1.0 - heat) * (0.5 + 0.5 * randf())
	if _stage < 0 and t >= 0.15:
		_stage = 0
		for fi in range(1, c.feeds.size()):
			_rupture(fi, Vector2(randf_range(0.3, 0.7), randf_range(0.3, 0.7)))
		m.sfx.play("tank_hiss", 10.0, 0.1)
	if randf() < dt * 25.0:
		_spark(Vector3(randf_range(-1.2, 1.2), randf_range(-0.2, 1.3), randf_range(-1.4, -0.6)))
	# The cockpit sagging, glowing hot.
	for n in _orig:
		if not is_instance_valid(n):
			continue
		var o: Transform3D = _orig[n]
		var b: Array = _bend[n]
		var sag := heat * heat * 0.6
		var bs := Basis.from_euler((b[1] as Vector3) * 0.15 * sag) * o.basis
		(n as Node3D).transform = Transform3D(bs, o.origin + Vector3(0.0, -0.25 * sag, 0.08 * sag))
	CockpitLoreWreck.apply(c, 0, heat * heat * 0.2, dt)  # (LORE: the room sagging in the heat)
	_screens_tick(dt)
	_spark_light_decay(dt)
	if t >= LASER_BLOW:
		if _stage < 1:
			# The machine goes up.
			_stage = 1
			m.audio.boom(1.0)
			m.audio.thump(1.0)
			m.last_resort.hull_sound("sd_slam", 8.0)
			c.jolt(2.5)
			if _log:
				LogBatch.out("COCKPIT DEATH laser: the machine goes up at %.2f s" % m.mission_t)
		var k := clampf((t - LASER_BLOW) / 0.04, 0.0, 1.0)
		if _laser_burn:
			_black_rect.color = Color(1.0, lerpf(0.55, 0.42, k), lerpf(0.12, 0.05, k), k * 0.92)  # (the fire flooding in)
		else:
			_black_rect.color = Color(1.0, lerpf(0.8, 0.97, k), lerpf(0.55, 0.9, k), k)
	if t >= LASER_CUT:
		_cut_to_black()


# --- impaled (the Fort-class's stinger) ---

## Run through by a Fort-class's stinger (FortClass; LastResort.impaled; the Developer 2026-10-17: "showing
## the tail punching in and impaling you, along with bubbling corrosive acid oozing out of it and melting
## you / cockpit"). The stinger punches through the front screen into the pilot's chest in a tenth of a
## second (the screen bursts, the hardest jolt, the head thrown back), the pictures die to the red
## emergency light; then the acid: it wells out of the barb glowing yellow-green, bubbling and dripping off
## the shaft, a green glow pulsing, hissing, the cockpit sagging and melting round it, and over the eyes
## (shaders/acid_melt.gdshader) the view eaten away and running down; the pilot's screams; black.
const IMPALE_HIT := 0.1  # the point through the screen and into the chest
const IMPALE_ACID := 0.55  # the acid comes
const IMPALE_FADE := 3.3
const IMPALE_CUT := 3.8
const IMPALE_T := 3.9  # (LastResort: the kill)
const IMPALE_K := 0.42  # the stinger's size in the seat (the cockpit's drawn bigger than life)
const IMPALE_FROM := Vector3(0.1, 0.55, -4.6)
const IMPALE_TO := Vector3(0.0, -0.5, -0.12)  # (the chest, just under the eye)
const TENT_TIP_Y := 47.71  # (fort_v1.py: the cord's mesh tip, its barb's point)

var _impaler: Node3D
var _imp_dir := Vector3.BACK
var _acid_light: OmniLight3D
var _acid_drip: CPUParticles3D
var _acid_bubbles: CPUParticles3D
var _acid_layer: CanvasLayer
var _acid_mat: ShaderMaterial
var _hiss_t := 0.0
var _screamed := 0


func impale(what: String) -> void:
	if kind != "":
		return
	kind = "impale"
	crush_by = what
	t = 0.0
	_stage = -1
	_screamed = 0
	_hiss_t = 0.0
	_hud_a = m.hud.modulate.a if m.hud.modulate.a > 0.5 else 1.0
	var _hq := Hitch.ts()  # (--hitchsub: the death's first frame, death.impale.*)
	_to_seat()  # (it's seen from the seat)
	_hq = Hitch.lap2("death.impale.chase", _hq)
	var c: Cockpit = m.cockpit
	if c.screens != "video":
		c.set_screens("video")
		m._sync_views()
	c.video_fade = 1.0
	c._apply_video_fade()
	_hq = Hitch.lap2("death.impale.screens", _hq)
	_build()
	_hq = Hitch.lap2("death.impale.build", _hq)
	# The cord and its stinger (fort_v1.py's tentacle, straight), its point outside the front screen.
	var mesh: Mesh = _st_mesh  # (kept from the warm-up: a fresh load and instance of the glb was most of a 40 ms frame)
	if mesh == null:
		var sc: PackedScene = load("res://assets/beta/fort/fort_tentacle.glb")
		var inst := sc.instantiate()
		var mi: MeshInstance3D = inst.find_children("*", "MeshInstance3D", true, false)[0]
		mesh = mi.mesh
		inst.free()
	_impaler = Node3D.new()
	c.add_child(_impaler)
	_added.append(_impaler)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	var wet := ShaderMaterial.new()  # (the cord wet and acid-lit; the barb the body's own spike red: fort_stinger_wet.gdshader)
	wet.shader = load("res://shaders/fort_stinger_wet.gdshader")
	wet.set_shader_parameter("barb_tex", load("res://assets/beta/fort/fort_barb.png"))
	wet.set_shader_parameter("acid", 0.0)
	body.material_override = wet
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.scale = Vector3.ONE * IMPALE_K
	_impaler.add_child(body)
	_imp_dir = (IMPALE_TO - IMPALE_FROM).normalized()
	_impaler.basis = Basis.looking_at(_imp_dir, Vector3.UP)  # (its -Z, the imported mesh's length, down the line)
	_impaler.position = IMPALE_FROM - _imp_dir * TENT_TIP_Y * IMPALE_K
	_impaler.visible = false
	_hq = Hitch.lap2("death.impale.stinger", _hq)
	# The acid: dripping off the shaft, bubbling at the wound, a green glow.
	_acid_drip = _acid_particles(90, 1.1, 0.06, Vector3(0, -9.0, 0), Color(0.7, 1.0, 0.15))
	_acid_drip.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_acid_drip.emission_sphere_radius = 0.18
	_acid_bubbles = _acid_particles(50, 0.55, 0.06, Vector3(0, 0.6, 0), Color(0.85, 1.0, 0.4))
	_acid_bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_acid_bubbles.emission_sphere_radius = 0.22
	_acid_bubbles.initial_velocity_min = 0.05
	_acid_bubbles.initial_velocity_max = 0.3
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.2))
	grow.add_point(Vector2(0.8, 1.0))
	grow.add_point(Vector2(1.0, 0.0))  # (it bursts)
	_acid_bubbles.scale_amount_curve = grow
	_acid_light = OmniLight3D.new()
	_acid_light.light_color = Color(0.55, 1.0, 0.1)
	_acid_light.omni_range = 5.0
	_acid_light.light_energy = 0.0
	_acid_light.position = IMPALE_TO + Vector3(0, 0.25, -0.5)
	c.add_child(_acid_light)
	_added.append(_acid_light)
	# Over the eyes.
	_acid_layer = CanvasLayer.new()
	_acid_layer.layer = 100
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_acid_mat = ShaderMaterial.new()
	_acid_mat.shader = load("res://shaders/acid_melt.gdshader")
	rect.material = _acid_mat
	_acid_layer.add_child(rect)
	_acid_layer.visible = false
	add_child(_acid_layer)
	_added.append(_acid_layer)
	_make_black(Color(0, 0, 0, 0))
	Hitch.lap_s("death.impale.acid", _hq)
	if _log:
		LogBatch.out("COCKPIT DEATH impale (%s) at %.2f s" % [what, m.mission_t])


func _acid_particles(n: int, life: float, size: float, grav: Vector3, col: Color) -> CPUParticles3D:
	var sp := CPUParticles3D.new()
	sp.emitting = false
	sp.amount = n
	sp.lifetime = life
	sp.local_coords = false
	sp.direction = Vector3(0, -1, 0)
	sp.spread = 30.0
	sp.initial_velocity_min = 0.1
	sp.initial_velocity_max = 0.6
	sp.gravity = grav
	sp.scale_amount_min = 0.6
	sp.scale_amount_max = 1.4
	var q := SphereMesh.new()
	q.radius = size
	q.height = size * 2.0
	q.radial_segments = 8
	q.rings = 4
	var sm := StandardMaterial3D.new()
	sm.albedo_color = col
	sm.emission_enabled = true
	sm.emission = col
	sm.emission_energy_multiplier = 1.6
	sm.roughness = 0.1
	q.material = sm
	sp.mesh = q
	sp.position = IMPALE_TO + Vector3(0, 0.1, -0.35)
	m.cockpit.add_child(sp)
	_added.append(sp)
	return sp


func _impale_tick(dt: float) -> void:
	var c: Cockpit = m.cockpit
	var tip_at: Vector3
	if t < IMPALE_HIT:
		var k := t / IMPALE_HIT
		_impaler.visible = true
		tip_at = IMPALE_FROM.lerp(IMPALE_TO, k * k)
	else:
		# Lodged, twitching, worked a little deeper.
		var dig := 0.12 * smoothstep(IMPALE_HIT, 1.5, t) + 0.025 * sin(t * 31.0) * (1.0 - smoothstep(1.0, 3.0, t))
		tip_at = IMPALE_TO + _imp_dir * dig
	_impaler.position = tip_at - _imp_dir * TENT_TIP_Y * IMPALE_K
	if _stage < 0 and t >= IMPALE_HIT * 0.45:
		# Through the screen.
		_stage = 0
		_rupture(0, Vector2(0.52, 0.42))
		for pl in _plates:
			(pl[0] as Node3D).visible = true
		c.jolt(2.4)
		c.flash = 0.9
		c.trauma = 1.0
		c.head_vel += Vector3(0.0, 1.5, 6.5) * Game.settings.get("shake", 1.0)  # (thrown back into the seat)
		m.audio.thump(1.0)
		m.audio.boom(0.8)
		m.last_resort.hull_sound("screen_burst", 8.0)
		m.last_resort.hull_sound("hull_tear", 10.0)
		m.last_resort.hull_sound("crash_impact", 6.0)
		m.sfx.play("g_slam_hit", 6.0, 0.05)
		m.hud.modulate.a = 0.0
		for i in 6:
			_spark(Vector3(randf_range(-0.8, 0.8), randf_range(0.0, 1.0), randf_range(-1.4, -0.9)))
	if _stage == 0 and t >= IMPALE_HIT:
		_stage = 1
		m.sfx.play("gore", 4.0, 0.05)
		m.sfx.play("hit_flesh", 4.0, 0.05)
		c.side_feeds = false
		m.world_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # (the pictures die)
		for fi in c.feeds.size():
			if not _scr.has(fi):
				_scr[fi] = {"mat": c.feeds[fi]["mat"], "at": Vector2(0.5, 0.5), "t": 0.0, "bulge": 0.0, "flick": 0.0, "passive": true}
		_lights_down()
	if _screamed == 0 and t >= IMPALE_HIT:
		_screamed = 1
		# (the Developer 2026-10-17: "BLEARughh... rapid death scream / rasp followed by a bubbling gurgling as
		# they get melted by the acid, then cut off": your own take, then the gurgle under it; the black cuts it)
		m.radio.event("me_impaled" if m.radio.line_length("me_impaled") > 0.0 else "me_lasered", true, true)
	# The plates the stinger tore in, jammed round it.
	for pl in _plates:
		var a: Transform3D = pl[1]
		(pl[0] as Node3D).transform = a.interpolate_with(pl[2], clampf(t / 0.25, 0.0, 1.0) * 0.75)
	# The acid.
	var acid := smoothstep(IMPALE_ACID, IMPALE_CUT, t)
	CockpitLoreWreck.apply(c, 1 if _stage >= 0 else 0, acid * 0.3, dt)  # (LORE: the wall stove in where it came through, the room slumping in the acid)
	if t >= IMPALE_ACID:
		if _stage < 2:
			_stage = 2
			_acid_drip.emitting = true
			_acid_bubbles.emitting = true
			_acid_layer.visible = true
			m.sfx.play("tank_hiss", 8.0, 0.1)
			if _log:
				LogBatch.out("COCKPIT DEATH impale: the acid at %.2f s" % m.mission_t)
		_hiss_t -= dt
		if _hiss_t <= 0.0:
			_hiss_t = randf_range(0.25, 0.45)
			m.sfx.play("tank_hiss", 4.0 + 6.0 * acid, 0.2)
		if _screamed == 1 and t >= 0.85:
			_screamed = 2
			EatenVox.play(m.player, "gurgle", 0.0)  # (the acid: bubbling, gargling)
		if _screamed == 2 and t >= 2.3:
			_screamed = 3
			EatenVox.play(m.player, "gurgle", -4.0)  # (weaker: going)
		_acid_drip.position = tip_at - _imp_dir * randf_range(0.2, 1.4)
		_acid_light.light_energy = (2.6 + 1.4 * sin(t * 13.0) + randf() * 0.6) * smoothstep(IMPALE_ACID, IMPALE_ACID + 0.4, t)
		var wet: ShaderMaterial = (_impaler.get_child(0) as MeshInstance3D).material_override
		wet.set_shader_parameter("acid", 0.2 + 0.7 * acid)  # (the cord coated in it, a sickly glow; the barb stays the body's red)
		_acid_mat.set_shader_parameter("melt", pow(acid, 0.8))
		_acid_mat.set_shader_parameter("tsec", t)
		if randf() < dt * 6.0:
			_spark(Vector3(randf_range(-0.9, 0.9), randf_range(0.2, 1.1), randf_range(-1.3, -0.8)))
		# The cockpit melting round it: everything sagging, slumping toward the wound.
		for n in _orig:
			if not is_instance_valid(n):
				continue
			var o: Transform3D = _orig[n]
			var near := clampf(1.4 - o.origin.distance_to(tip_at) * 0.6, 0.2, 1.0)
			var sag := acid * near
			var to := o.origin + Vector3(0.0, -0.45 * sag, 0.15 * sag) + (tip_at - o.origin) * 0.12 * sag
			var b: Array = _bend[n]
			var bs := Basis.from_euler((b[1] as Vector3) * 0.35 * sag) * o.basis
			bs = bs.scaled(Vector3(1.0 + 0.08 * sag, 1.0 - 0.3 * sag, 1.0))
			(n as Node3D).transform = Transform3D(bs, to)
		# The pilot going: the head drops forward, the view swimming.
		if t > 2.4:
			c.head_vel += Vector3(0.0, -0.9, -0.4) * dt * 3.0
		c.trauma = maxf(c.trauma, 0.3 + 0.3 * acid)
	_screens_tick(dt)
	_spark_light_decay(dt)
	if _red:
		_red.light_energy = 3.0 * pow(0.5 + 0.5 * sin(t * TAU * 1.4), 3.0) + 0.6
	_black_rect.color = Color(0, 0, 0, smoothstep(IMPALE_FADE, IMPALE_CUT, t))
	if t >= IMPALE_CUT:
		_cut_to_black()


# --- crushed ---

## Downed and killed by a Grappler-class or Destroyer-class: the cockpit caves in on the pilot. pod: the ejected
## block, landed, with the pilot in the seat, run over by a Destroyer-class (LastResort._pod_crushed: the Developer
## 2026-11-05, "oh i was trampled, still should be crush animation"): the same cave-in, but the block has no sensors
## of its own to kick back (its screens stay on their fault pages, the corner POD CAM knocked out), and they go
## dark with the rest at DARK_T.
var _in_pod := false


func crush(by: String, pod := false) -> void:
	if kind != "":
		return
	kind = "crush"
	crush_by = by
	_in_pod = pod
	t = 0.0
	_stage = -1
	_bang_i = 0
	_dent = 0.0
	_crush = 0.0
	_hud_a = m.hud.modulate.a if m.hud.modulate.a > 0.5 else 1.0
	_to_seat()  # (it's seen from the seat)
	var c: Cockpit = m.cockpit
	if not pod:
		if c.screens != "video":
			c.set_screens("video")  # (the emergency bus kicks the feeds back for a moment: then they die)
			m._sync_views()
		c.video_fade = 1.0
		c._apply_video_fade()
	_build()
	if by == "superior" and not pod:
		# Keep the seat's normal teardown, light and implosion clocks.
		var breach = load("res://scripts/spire_fatal.gd").new()
		c.add_child(breach)
		_added.append(breach)
		breach.begin(self)
	if _log:
		LogBatch.out("COCKPIT DEATH crush (%s%s) begins at %.2f s" % [by, ", in the pod" if pod else "", m.mission_t])


func _process(dt: float) -> void:
	if kind == "":
		return
	t += dt
	Crash.note_step("cockpit_death.gd: %s, stage %d%s" % [kind, _stage, ", black" if _black_t >= 0.0 else ""])  # (a freeze in here named only the file: NDIV-8W, 2026-12-28)
	if _black_t >= 0.0:
		_hold_black(dt)
		return
	if kind == "static":
		_static_tick(dt)
		return
	if kind == "quiet":
		_quiet_tick()
		return
	if kind == "sd":
		var k := clampf(t / 0.07, 0.0, 1.0)
		_black_rect.color = Color(1.0, lerpf(0.72, 0.97, k), lerpf(0.38, 0.88, k), lerpf(0.75, 1.0, k))
		if t >= SD_WHITE_T:
			_cut_to_black()
		return
	if kind == "soldier":
		_soldier_tick(dt)
		return
	if kind == "smash":
		_smash_tick(dt)
		return
	if kind == "impale":
		_impale_tick(dt)
		return
	if kind == "laser":
		_laser_tick(dt)
		return
	_crush_tick(dt)


# --- a Soldier-class in the cockpit ---

## The player's own Soldier-class lines (the clean seat takes), {} for the generic pool.
static func own_lines() -> Dictionary:
	return BreachScene.soldier_lines(voice_as, true) if voice_as != "" else {}


## The hatch is open and a Soldier-class forces itself in after the pilot (LastResort._breached).
## own: own_lines() (LastResort has timed the death to it).
func soldier_in(own := {}) -> void:
	if kind != "":
		return
	kind = "soldier"
	t = 0.0
	_own = own
	_s_pull = float(own["pull"]) if not own.is_empty() else PULL_T
	_s_cut = float(own["dur"]) if not own.is_empty() else SOLDIER_CUT
	_bit = false
	_sq_seed = randf() * 100.0
	if not own.is_empty():
		if _voice == null:
			_voice = AudioStreamPlayer.new()
			_voice.bus = Game.voice_bus()  # (your own voice, in your own ears: no radio) (VOICE ACTING: muted with the setting)
			add_child(_voice)
		_voice.stream = own["drag_stream"]
		_voice.volume_db = 0.0
		_voice.play()
		DevFlags.note("cockpit_death", String(own.get("drag", "")), _voice, {"speaker": String(own.get("cs", ""))})
		BreachScene.blog("SOLDIER IN (you, %s's own): plea on, scream at %.2f s, cut at %.2f s" % [own["cs"], _s_pull, _s_cut])
	_stage = -1
	_bite_n = 0
	_chew_t = 0.0
	_scream_t = 0.5
	_gurgled = false
	_pull = 0.0
	_splats.clear()
	_to_seat()
	var c: Cockpit = m.cockpit
	c.set_screens("dark")
	m._sync_views()
	_hud_a = 1.0
	m.hud.modulate.a = 0.15
	_lights_down()
	# The front screen and the overhead one over it are gone: the hatch.
	for i in [0, 3]:
		if i < c.panels.size() and c.panels[i].visible:
			c.panels[i].visible = false
			_hidden.append(c.panels[i])
	_hole = Node3D.new()
	_hole.name = "SoldierHole"
	c.add_child(_hole)
	_added.append(_hole)
	var sky := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(9.0, 6.0)
	sky.mesh = q
	# (sky, haze and the ground outside, not a blank card. LORE: from the dark of the real-size room the day outside is
	# blown out, near white: the overcast grey read as a flat grey wall in the hole)
	sky.material_override = PropDetail.daylight(Color(1.0, 0.98, 0.93) if CockpitLoreWreck.on(c) else Color(0.8, 0.82, 0.85))
	sky.position = Vector3(0, 0.3, -6.5)
	_hole.add_child(sky)
	_flood = OmniLight3D.new()
	_flood.light_color = Color(1.0, 0.95, 0.85)
	_flood.omni_range = 7.0
	_flood.light_energy = 4.0
	_flood.position = Vector3(0, 0.6, -2.2)
	_hole.add_child(_flood)
	var dark := BreachScene._mat(Color(0.06, 0.065, 0.075))
	var steel := BreachScene._mat(Color(0.3, 0.32, 0.35))
	var edge := BreachScene._mat(Color(0.75, 0.72, 0.66))
	_shards.clear()
	# (LORE: a real hole cut in the room's front wall, its own metal bent in round it: no loose plates)
	for i in (0 if CockpitLoreWreck.cut_hole(c).is_finite() else 10):
		var a := TAU * float(i) / 10.0 + randf_range(-0.2, 0.2)
		var shard := Node3D.new()
		shard.position = Vector3(cos(a) * 1.7, 0.1 + sin(a) * 1.2, -1.65)
		shard.rotation = Vector3(sin(a) * -0.9, cos(a) * 0.9, a + randf_range(-0.4, 0.4))
		_hole.add_child(shard)
		_box(shard, Vector3(randf_range(0.6, 1.2), randf_range(0.35, 0.7), 0.06), Vector3.ZERO, steel if i % 2 == 0 else dark)
		_box(shard, Vector3(randf_range(0.5, 1.0), 0.04, 0.07), Vector3(0, 0.2, 0.01), edge)
		_shards.append([shard, shard.rotation])
	# It: the Soldier-class, a black maw and teeth on its jaw, pale arms reaching in ahead of it.
	_sol = BreachScene.make_beta("soldier")
	var node: Node3D = _sol["node"]
	_hole.add_child(node)
	var jaw: Node3D = _sol["jaw"]
	if not BetaMeshes.soldier_v2_on():  # (the v2 opens its own toothed mouth: BreachScene._soldier_v2_puppet)
		var black := BreachScene._mat(Color(0.05, 0.0, 0.01))
		var tooth := BreachScene._mat(Color(0.95, 0.92, 0.82))
		var gum := BreachScene._mat(Color(0.55, 0.12, 0.16))
		_box(node, Vector3(0.3, 0.2, 0.1), jaw.position + Vector3(0, 0.0, -0.2), black)
		_box(node, Vector3(0.32, 0.05, 0.05), jaw.position + Vector3(0, 0.1, -0.27), gum)
		for i in 6:
			var x := -0.125 + i * 0.05
			_box(node, Vector3(0.04, 0.06, 0.03), jaw.position + Vector3(x, 0.06, -0.28), tooth)
			_box(jaw, Vector3(0.04, 0.05, 0.03), Vector3(x, 0.05, -0.28), tooth)
	# The lens: blood on it, more with every bite.
	_blood_layer = CanvasLayer.new()
	_blood_layer.layer = 100  # (over the HUD, under the black)
	_blood = Control.new()
	_blood.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blood.draw.connect(_draw_blood)
	_blood_layer.add_child(_blood)
	add_child(_blood_layer)
	_added.append(_blood_layer)
	c.jolt(1.6)
	c.flash = 1.0
	m.audio.thump(1.0)
	m.last_resort.hull_sound("hull_tear", 8.0)
	m.last_resort.hull_sound("metal_twist", 6.0)
	if _log:
		LogBatch.out("COCKPIT DEATH soldier: the hatch is open, it's coming in at %.2f s" % m.mission_t)


func _soldier_tick(dt: float) -> void:
	var c: Cockpit = m.cockpit
	var p: PilotMech = m.player
	if not p.alive or t >= _s_cut:
		EatenVox.stop()
		if _voice:
			_voice.stop()
		_cut_to_black()
		return
	if c.screens != "dark":
		c.set_screens("dark")
		m._sync_views()
	m.hud.modulate.a = _hud_a * (0.12 + 0.08 * float(fmod(t, 0.6) < 0.06))
	if _red:
		_red.light_energy = 3.0 * pow(0.5 + 0.5 * sin(t * TAU * 1.4), 3.0) + 0.2
	if not _own.is_empty():
		# Their own plea (on since the hatch went), cut by their scream as it pulls them in.
		if t >= _s_pull and not _bit:
			_bit = true
			_voice.stream = _own["bite_stream"]
			_voice.volume_db = 2.0
			_voice.play()
			DevFlags.note("cockpit_death", String(_own.get("bite", "")), _voice, {"speaker": String(_own.get("cs", ""))})
			BreachScene.blog("SOLDIER IN (you): pulled into its mouth, the scream")
	else:
		# The pilot screaming the whole way, take after take, till it chokes off.
		_scream_t -= dt
		if _scream_t <= 0.0 and t < _s_pull + 0.5:
			var n := EatenVox.play(p, "eaten", 0.0)
			_scream_t = maxf(n - 0.25, 0.8) if n > 0.0 else 99.0
		if t >= _s_pull + 0.5 and not _gurgled:
			_gurgled = true
			EatenVox.stop()
			EatenVox.play(p, "gurgle", 2.0)
	var node: Node3D = _sol["node"]
	var jaw: Node3D = _sol["jaw"]
	var cam: Camera3D = c.pilot_cam
	var eye := cam.position
	var mouth: Vector3
	var lean := 0.25
	var squash := 1.0
	var pitch := 0.0
	if t < CHEW_T:
		# Forcing its way in: lurch, stick, lurch, the torn frame straining round its shoulders.
		var k := t / CHEW_T
		var lurch: float = floor(t * 2.2) / (CHEW_T * 2.2) + clampf(fmod(t * 2.2, 1.0) * 3.0, 0.0, 1.0) / (CHEW_T * 2.2)
		k = clampf(lerpf(k, lurch, 0.7), 0.0, 1.0)
		mouth = Vector3(0.0, 0.55, -3.7).lerp(Vector3(0.05, -0.25, -1.35), k * k * (3.0 - 2.0 * k))
		mouth += Vector3(sin(t * 5.1) * 0.06, sin(t * 7.3) * 0.04, 0.0)
		squash = 0.72 + 0.1 * sin(t * 9.0)
		lean = 0.25 + 0.2 * k
		jaw.rotation.x = 0.25 + 0.3 * (0.5 + 0.5 * sin(t * 5.0))
		if _stage < 0 and t >= 0.3:
			_stage = 0
			m.last_resort.hull_sound("hatch_strain", 6.0)
		if _stage == 0 and t >= 1.7:
			_stage = 1
			m.last_resort.hull_sound("hatch_strain", 8.0)
		if fmod(t * 2.2, 1.0) < dt * 2.2:
			c.jolt(0.55)
			m.last_resort.hull_sound("metal_twist", 2.0)
		for sh in _shards:  # (the torn frame bent and shoved by its bulk)
			(sh[0] as Node3D).rotation = (sh[1] as Vector3) + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.06 * k
		if _flood:
			_flood.light_energy = lerpf(4.0, 0.6, k)  # (its body blotting out the daylight)
		pitch = -0.25 * k
	elif t < _s_pull:
		# At the legs: the head down below the frame's edge, bobbing in, biting, pulling.
		var u := t - CHEW_T
		_chew_t -= dt
		if _chew_t <= 0.0:
			_chew_t = randf_range(0.48, 0.62)
			_bite_n += 1
			c.jolt(0.7)
			m.audio.thump(0.6)
			if _bite_n % 2 == 1:
				m.last_resort.hull_sound("soldier_chew", 6.0)
			_pull = minf(_pull + 0.06, 0.4)
			_splat(1 + int(_bite_n > 3))
		var bite := pow(clampf(_chew_t / 0.55, 0.0, 1.0), 2.0)  # (1 just after a bite, easing back)
		mouth = Vector3(0.0, -1.0, -0.75) + Vector3(0.0, 0.08 * bite, 0.12 * (1.0 - bite)) + Vector3(sin(u * 3.0) * 0.08, 0.0, 0.0)
		lean = 0.95
		squash = 0.95
		jaw.rotation.x = 0.15 + 0.6 * (1.0 - bite)
		pitch = lerpf(-0.25, -0.85, clampf(u / 0.8, 0.0, 1.0))  # (the pilot looking down at it, at their legs)
		if _flood:
			_flood.light_energy = 0.6
	else:
		# Up out of the footwell and the pilot pulled into its mouth.
		var u := clampf((t - _s_pull) / (_s_cut - _s_pull), 0.0, 1.0)
		var e := u * u
		mouth = Vector3(0.0, -1.0, -0.75).lerp(eye + Vector3(0.0, -0.05, -0.45), clampf(u * 1.6, 0.0, 1.0))
		lean = lerpf(0.95, 0.0, clampf(u * 2.0, 0.0, 1.0))
		jaw.rotation.x = 0.85
		_pull = lerpf(0.4, 1.0, e)
		pitch = lerpf(-0.85, -0.1, clampf(u * 2.0, 0.0, 1.0))
		if randf() < dt * 6.0:
			c.jolt(0.6)
			_splat(1)
	var r := Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, lean)
	var sk := SOLDIER_K_LORE if CockpitLoreWreck.on(c) else SOLDIER_K
	r = r.scaled(Vector3(sk * squash, sk, sk))
	node.transform = Transform3D(r, mouth - r * jaw.position)
	# The view: the pilot's head pitched down at it and dragged forward toward the mouth, squirming
	# against it in bursts (slow, irregular: PilotFigure's squirm), weaker as it goes on.
	var e := PilotFigure.squirm_effort(t, _sq_seed, lerpf(1.0, 0.5, clampf(t / _s_cut, 0.0, 1.0)))
	var q := t + _sq_seed
	var shake := Vector3(PilotFigure.noise1(q * 2.2 + 3.0), PilotFigure.noise1(q * 1.9 + 7.0), 0.0) * (0.01 + 0.025 * _pull) * (0.4 + 0.6 * e)
	var to := mouth + Vector3(0.0, 0.25, 0.4)
	cam.position = eye.lerp(to, _pull * 0.85) + shake
	cam.rotation = Vector3(pitch + shake.y, cam.rotation.y * 0.3 + shake.x, 0.05 * e * PilotFigure.noise1(q * 1.4 + 11.0) * _pull)
	_blood.queue_redraw()


## Blood on the lens: n more splats, somewhere toward the bottom (where it's eating).
func _splat(n: int) -> void:
	for i in n:
		_splats.append([Vector2(randf_range(0.1, 0.9), randf_range(0.35, 1.0)), randf_range(0.02, 0.07), t])


func _draw_blood() -> void:
	var sz := _blood.size
	for sp in _splats:
		var at: Vector2 = (sp[0] as Vector2) * sz
		var r: float = float(sp[1]) * sz.y
		var age: float = t - float(sp[2])
		var col := Color(0.42, 0.02, 0.03, 0.85)
		_blood.draw_circle(at, r, col)
		for k in 4:  # (a ragged edge)
			var a := float(k) * 1.7 + float(sp[1]) * 40.0
			_blood.draw_circle(at + Vector2(cos(a), sin(a)) * r * 0.8, r * 0.45, col)
		var drip := minf(age * 0.08, 0.25) * sz.y  # (running down the lens)
		_blood.draw_rect(Rect2(at + Vector2(-r * 0.12, 0.0), Vector2(r * 0.24, drip)), col)


func _crush_tick(dt: float) -> void:
	var c: Cockpit = m.cockpit
	var p: PilotMech = m.player
	if not p.alive or t >= CUT_T:
		_cut_to_black()
		return
	if _stage < 0:
		_stage = 0
		c.jolt(1.6)
		c.flash = 0.8
		m.audio.thump(1.0)
		m.last_resort.hull_sound("screen_burst", 6.0)
		m.last_resort.hull_sound("spark_burst", 2.0)
		m.last_resort.hull_sound("metal_twist", 4.0)
		_rupture(0, Vector2(randf_range(0.35, 0.65), randf_range(0.35, 0.6)))
	# The damage spreads: a side screen goes at 0.55 s, the chin screen at 1.1 s.
	if _stage == 0 and t >= 0.55:
		_stage = 1
		_rupture(1 if randf() < 0.5 else 2, Vector2(randf_range(0.3, 0.7), randf_range(0.3, 0.7)))
		m.last_resort.hull_sound("screen_burst", 3.0)
		c.jolt(0.6)
	if _stage == 1 and t >= 1.1:
		_stage = 2
		_rupture(3, Vector2(randf_range(0.3, 0.7), 0.45))
		m.last_resort.hull_sound("spark_burst", 0.0)
	if t < DARK_T:
		# The pictures breaking down, the HUD stuttering.
		c.static_amount = maxf(c.static_amount, 0.08 + 0.25 * randf() * t / DARK_T)
		m.hud.modulate.a = _hud_a * (0.25 + 0.6 * randf())
		_spark_t -= dt
		if _spark_t <= 0.0:
			_spark_t = randf_range(0.18, 0.4)
			var ks: Array = _scr.keys()
			if not ks.is_empty():
				var fi: int = ks.pick_random()
				_spark(_panel_point(fi, _scr[fi]["at"] + Vector2(randf_range(-0.15, 0.15), randf_range(-0.15, 0.15))))
	elif _stage < 3:
		_stage = 3
		m.audio.static_burst()
		m.hud.modulate.a = _hud_a * 0.12
		_lights_down()
		if _in_pod:
			c.set_screens("dark")  # (the pod's fault pages: dead with the rest)
		# (the pictures are dead: nothing renders the world or the side sensors for them any more)
		c.side_feeds = false
		m.world_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for fi in c.feeds.size():
			if not _scr.has(fi):
				# (a screen that never burst: its picture dies with the rest, broken up as it goes)
				_scr[fi] = {"mat": c.feeds[fi]["mat"], "at": Vector2(0.5, 0.5), "t": 0.0, "bulge": 0.0, "flick": 0.0, "passive": true}
		if _log:
			LogBatch.out("COCKPIT DEATH crush: feeds dead at %.2f s" % m.mission_t)
	_screens_tick(dt)
	if _stage >= 3:
		m.hud.modulate.a = _hud_a * (0.1 + 0.08 * float(fmod(t, 0.7) < 0.08))
		if _red:
			_red.light_energy = 4.0 * pow(0.5 + 0.5 * sin(t * TAU * 1.4), 3.0) + 0.12
	# The bangs on the hull, in the dark.
	while _bang_i < BANGS.size() and t >= float(BANGS[_bang_i]):
		_bang_i += 1
		m.last_resort.hull_sound("hull_bang", 6.0 + 1.5 * _bang_i)
		m.audio.thump(1.0)
		c.jolt(1.1 + 0.25 * _bang_i)
		_dent = minf(_dent + 0.09, 0.3)
		for fi in _scr:
			_scr[fi]["bulge"] = float(_scr[fi]["bulge"]) + 0.06
			_scr[fi]["flick"] = 1.0  # (the backlight bleed flares with the blow)
		_spark(Vector3(randf_range(-1.6, 1.6), randf_range(0.0, 1.6), randf_range(-1.6, -0.6)))
		if _log:
			LogBatch.out("COCKPIT DEATH crush: bang %d at %.2f s" % [_bang_i, m.mission_t])
	# The implosion.
	if t >= IMPLODE_T and _stage < 4:
		_stage = 4
		m.last_resort.hull_sound("crush_metal", 8.0)
		m.last_resort.hull_sound("metal_twist", 6.0)
		if crush_by != "superior":  # The Superior uses the in-seat pilot voice on the first tear.
			m.radio.event("me_lasered", true, true)  # (the scream: cut off by the black)
		for pl in _plates:
			(pl[0] as Node3D).visible = true
		if _log:
			LogBatch.out("COCKPIT DEATH crush: implosion at %.2f s" % m.mission_t)
	if _stage >= 4:
		var k := clampf((t - IMPLODE_T) / (STRUT_T + 0.1 - IMPLODE_T), 0.0, 1.0)
		_crush = k * k * (1.6 - 0.6 * k)  # (slow, then giving way all at once)
		c.trauma = maxf(c.trauma, 0.55 + 0.4 * k)
		if randf() < dt * 5.0:
			_spark(Vector3(randf_range(-1.4, 1.4), randf_range(-0.6, 1.4), randf_range(-1.3, -0.5)))
		for pl in _plates:
			var a: Transform3D = pl[1]
			(pl[0] as Node3D).transform = a.interpolate_with(pl[2], _crush)
	# The strut: its point punches through the front screen first (POKE_T), then lunges for the seat.
	if t >= POKE_T and _strut != null and crush_by != "superior":
		if not _strut.visible:
			_strut.visible = true
			c.jolt(1.2)
			m.last_resort.hull_sound("screen_burst", 6.0)
			_spark(_strut_from.lerp(_strut_to, 0.3))
		var poke := _strut_from.lerp(_strut_to, 0.3)
		if t < STRUT_T:
			var k := clampf((t - POKE_T) / 0.12, 0.0, 1.0)
			_strut.position = _strut_from.lerp(poke, k) + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.015
		else:
			if _stage < 5:
				_stage = 5
				c.jolt(1.6)
				m.last_resort.hull_sound("hull_tear", 8.0)
				m.last_resort.hull_sound("hull_bang", 10.0)
				if _log:
					LogBatch.out("COCKPIT DEATH crush: strut through at %.2f s" % m.mission_t)
			_strut.position = poke.lerp(_strut_to, clampf((t - STRUT_T) / 0.14, 0.0, 1.0))
	_deform()
	_spark_light_decay(dt)


## The cockpit's meshes (and the dress, as one) folded in toward the pilot by _dent + _crush.
func _deform() -> void:
	var amount := _dent + _crush * (1.0 - _dent)
	for n in _orig:
		if not is_instance_valid(n):
			continue
		var o: Transform3D = _orig[n]
		var b: Array = _bend[n]
		var pull: Vector3 = b[0]
		var pos := o.origin
		var to := Vector3(pos.x * (1.0 - pull.x * amount), pos.y * (1.0 - pull.y * amount) - float(b[2]) * amount, pos.z * (1.0 - pull.z * amount))
		var rot: Vector3 = b[1]
		var basis := Basis.from_euler(rot * amount) * o.basis
		if n == m.cockpit.dress:
			basis = basis.scaled(Vector3(1.0 - 0.3 * amount, 1.0 - 0.28 * amount, 1.0 - 0.22 * amount))
		(n as Node3D).transform = Transform3D(basis, to)
	if crush_by != "superior":
		CockpitLoreWreck.apply(m.cockpit, _bang_i, _crush, get_process_delta_time())  # (LORE: a dent a bang, then the room crumpled in)


func _build() -> void:
	Crash.note_step("cockpit_death.gd: %s, the wreck being built" % kind)
	var c: Cockpit = m.cockpit
	c.retinal_quiet = true  # (LORE: the projection comes and goes without the switch's light and sound from here on)
	if kind != "crush" or crush_by != "superior":  # The Superior splits the wall mesh instead.
		CockpitLoreWreck.prepare_crush(c)  # (LORE: the room's own walls buckle: their shapes worked out from now, on a thread)
	_orig.clear()
	_bend.clear()
	for n in c.get_children():
		if not (n is MeshInstance3D or n == c.dress):
			continue
		var nd := n as Node3D
		_orig[nd] = nd.transform
		var pz := randf_range(0.3, 0.5)
		var pull := Vector3(randf_range(0.3, 0.5), randf_range(0.2, 0.4), pz)
		var drop := 0.55 if nd.position.y > 1.6 else (0.25 if nd.position.y > 0.9 else 0.0)  # (the roof comes down)
		var rot := Vector3(randf_range(-0.45, 0.45), randf_range(-0.35, 0.35), randf_range(-0.5, 0.5))
		if n == c.dress:
			pull = Vector3(0.12, 0.1, 0.1)
			rot = Vector3(randf_range(-0.06, 0.06), randf_range(-0.05, 0.05), randf_range(-0.08, 0.08))
			drop = 0.12
		_bend[nd] = [pull, rot, drop]
	# Bent plates waiting just outside the screens: they swing in when it goes.
	var steel := _mat(Color(0.3, 0.31, 0.34))
	var dark := _mat(Color(0.08, 0.085, 0.095))
	var edge := _mat(Color(0.8, 0.74, 0.62))
	for i in 7:
		var a := TAU * float(i) / 7.0 + randf_range(-0.25, 0.25)
		var plate := Node3D.new()
		c.add_child(plate)
		_added.append(plate)
		_box(plate, Vector3(randf_range(0.9, 1.5), randf_range(0.5, 0.9), 0.07), Vector3.ZERO, steel if i % 2 == 0 else dark)
		_box(plate, Vector3(randf_range(0.6, 1.1), 0.045, 0.08), Vector3(0, randf_range(0.2, 0.35), 0.01), edge)
		var from := Transform3D(Basis.from_euler(Vector3(sin(a) * 0.3, cos(a) * 0.3, a)), Vector3(cos(a) * 2.4, 0.2 + sin(a) * 1.7, -1.75))
		var to := Transform3D(Basis.from_euler(Vector3(sin(a) * -1.1 + randf_range(-0.3, 0.3), cos(a) * 1.0, a + randf_range(-0.6, 0.6))),
			Vector3(cos(a) * randf_range(0.55, 0.9), 0.05 + sin(a) * randf_range(0.45, 0.7), randf_range(-0.95, -0.7)))
		plate.transform = from
		plate.visible = false
		_plates.append([plate, from, to])
	# The strut: a torn-off frame member, its end sheared to a point, through the front-right panel
	# and into the seat (stopping just short of the camera, low: the pilot's chest).
	_strut = Node3D.new()
	c.add_child(_strut)
	_added.append(_strut)
	_strut_to = Vector3(0.08, -0.32, -0.05)
	_strut_from = Vector3(1.15, 0.75, -2.3)
	var dir := (_strut_to - _strut_from).normalized()
	_strut.basis = Basis.looking_at(dir, Vector3.UP)  # (its -Z down the strut, the tip forward)
	_box(_strut, Vector3(0.16, 0.2, 2.6), Vector3(0, 0, 1.3), dark)
	_box(_strut, Vector3(0.18, 0.05, 2.4), Vector3(0, 0.11, 1.4), edge)  # (the torn bright edge: it reads in the dark)
	var tip := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.13
	cm.height = 0.45
	cm.radial_segments = 4
	cm.rings = 1
	tip.mesh = cm
	tip.material_override = edge
	tip.rotation = Vector3(-PI * 0.5, 0, 0)  # (its point along -Z)
	tip.position = Vector3(0, 0, -0.2)
	_strut.add_child(tip)
	_strut.position = _strut_from
	_strut.visible = false
	# The spark emitters and their light.
	for i in 3:
		var sp := CPUParticles3D.new()
		sp.emitting = false
		sp.one_shot = true
		sp.amount = 22
		sp.lifetime = 0.4
		sp.explosiveness = 0.95
		sp.local_coords = false
		sp.direction = Vector3(0, 0.3, 1)
		sp.spread = 40.0
		sp.initial_velocity_min = 1.0
		sp.initial_velocity_max = 2.6
		sp.gravity = Vector3(0, -9.0, 0)
		sp.scale_amount_min = 0.5
		sp.scale_amount_max = 1.2
		var q := QuadMesh.new()
		q.size = Vector2(0.03, 0.03)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm.billboard_keep_scale = true  # (without it the billboard drops the particle scale: metre-wide quads)
		sm.vertex_color_use_as_albedo = true
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		q.material = sm
		sp.mesh = q
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.97, 0.8, 1.0))
		g.set_color(1, Color(1.0, 0.35, 0.05, 0.0))
		sp.color_ramp = g
		c.add_child(sp)
		_added.append(sp)
		_sparks.append(sp)
	_spark_light = OmniLight3D.new()
	_spark_light.light_color = Color(1.0, 0.75, 0.4)
	_spark_light.omni_range = 3.5
	_spark_light.light_energy = 0.0
	c.add_child(_spark_light)
	_added.append(_spark_light)


## A spit of sparks at a cockpit-space point, thrown toward the pilot.
func _spark(at: Vector3) -> void:
	if _sparks.is_empty():
		return
	var sp := _sparks[_spark_i]
	_spark_i = (_spark_i + 1) % _sparks.size()
	if at.length() < 1.3:
		at = at.normalized() * 1.3 if at.length() > 0.01 else Vector3(0, 0, -1.3)  # (never right in the pilot's face)
	sp.position = at
	# (spat out along the surface, a little toward the pilot and falling: never into the camera,
	# where one billboard would fill the screen)
	var along := at.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
	sp.direction = (along - at.normalized() * 0.25 + Vector3(0, 0.25, 0)).normalized()
	sp.restart()
	sp.emitting = true
	_spark_light.position = at * 0.85
	_spark_light.light_energy = 2.6
	if randf() < 0.5:
		m.last_resort.hull_sound("spark_burst", -4.0)


func _spark_light_decay(dt: float) -> void:
	if _spark_light:
		_spark_light.light_energy = move_toward(_spark_light.light_energy, 0.0, dt * 14.0) * (0.6 + 0.4 * randf())


## Feed `fi`'s screen (0 front + overhead, 1 left, 2 right, 3 chin) ruptures round `at` (panel uv):
## a burst of sparks out of it, its picture breaking down from now on (_screens_tick).
var _lore_dark := false  # LORE: _room_back put the screens dark (reset puts the projection back)


func _rupture(fi: int, at: Vector2) -> void:
	var c: Cockpit = m.cockpit
	if fi >= c.feeds.size():
		return
	var mat: ShaderMaterial = c.feeds[fi]["mat"]
	if _retinal():
		# (COCKPIT LAYOUT LORE / TSF BODY: no screens to burst. The one picture, thrown straight into the eye, breaks down
		# instead: shaders/retinal_world's damage / dead. Whichever "screen" goes first takes it; the rest have nothing to break.)
		if _scr.has(0):
			return
		fi = 0
		mat = c.retinal_bg
	_scr[fi] = {"mat": mat, "at": at, "t": 0.0, "bulge": 0.0, "flick": 1.0}
	mat.set_shader_parameter(&"rup_uv", at)
	mat.set_shader_parameter(&"rup_seed", randf() * 10.0)
	# A finer quad on its panels so the surface can buckle in (the stock one is a single quad).
	for pi in c.panels.size():
		if c._panel_feed(pi) != fi:
			continue
		var panel: MeshInstance3D = c.panels[pi]
		var qm := panel.mesh as QuadMesh
		if qm == null or _panel_mesh.has(panel):
			continue
		_panel_mesh[panel] = qm
		var fine := QuadMesh.new()
		fine.size = qm.size
		fine.subdivide_width = 20
		fine.subdivide_depth = 14
		panel.mesh = fine
	for k in 2:
		_spark(_panel_point(fi, at + Vector2(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05))))


## Per frame: each ruptured screen's picture breaking down, its split widening, the surface
## pushed in (deeper with every bang and the implosion), then dying (DARK_T on) to the bleed.
func _screens_tick(dt: float) -> void:
	for fi in _scr:
		var s: Dictionary = _scr[fi]
		s["t"] = float(s["t"]) + dt
		var st: float = s["t"]
		var mat: ShaderMaterial = s["mat"]
		if s.has("passive"):
			mat.set_shader_parameter(&"damage", 0.7)
			mat.set_shader_parameter(&"dead", clampf((t - DARK_T) / 0.3, 0.0, 1.0))
			continue
		var dmg := clampf(0.45 + st * 0.45, 0.0, 1.0)
		var rup := clampf(st / 0.25, 0.0, 1.0) * (0.55 + 0.25 * clampf(st / 1.5, 0.0, 1.0)) + 0.35 * _crush
		s["flick"] = maxf(float(s["flick"]) - dt * 5.0, 0.0)
		var dead := clampf((t - DARK_T) / 0.3, 0.0, 1.0) * (1.0 - 0.6 * float(s["flick"]))
		var bulge := (0.1 * clampf(st / 0.2, 0.0, 1.0) + float(s["bulge"]) + 0.35 * _crush) * (0.85 + 0.15 * randf())
		mat.set_shader_parameter(&"damage", dmg)
		mat.set_shader_parameter(&"rupture", rup)
		mat.set_shader_parameter(&"dead", dead)
		mat.set_shader_parameter(&"bulge", bulge)


## A cockpit-space point on feed `fi`'s first panel at panel uv `at` (where a spark comes out).
func _panel_point(fi: int, at: Vector2) -> Vector3:
	var c: Cockpit = m.cockpit
	for pi in c.panels.size():
		if c._panel_feed(pi) == fi:
			var panel: MeshInstance3D = c.panels[pi]
			var qm := _panel_mesh.get(panel, panel.mesh) as QuadMesh
			if qm == null:  # (COCKPIT LAYOUT LORE: a pod wall, not a quad: the middle of it, a little in)
				var ab := panel.mesh.get_aabb()
				return panel.transform * ab.get_center() * 0.95
			var sz: Vector2 = qm.size
			return panel.transform * Vector3((at.x - 0.5) * sz.x, (0.5 - at.y) * sz.y, 0.05)
	return Vector3(0, 0, -1.5)


## COCKPIT LAYOUT LORE / TSF BODY: the picture is thrown into the pilot's eye, and the cockpit round them is faded out of it.
func _retinal() -> bool:
	var c: Cockpit = m.cockpit
	return c.lore and c.retinal_bg != null and c.panels.is_empty()


## .. so with the feeds dead the projection goes and the real cockpit is round the pilot again (Cockpit._feeds_retinal: quietly,
## not the switch's light and sound), to be dented, folded in and broken into as the CLASSIC one is.
func _room_back() -> void:
	var c: Cockpit = m.cockpit
	if _retinal() and c.screens == "video":
		_lore_dark = true
		c.set_screens("dark")


## The cockpit's own lights down (the feeds dead): a red emergency light, the ambient almost gone.
func _lights_down() -> void:
	var c: Cockpit = m.cockpit
	_room_back()
	for ch in c.get_children():
		if ch is WorldEnvironment:
			_env = (ch as WorldEnvironment).environment
			_env_ambient = _env.ambient_light_energy
			_env_col = _env.ambient_light_color
			_env.ambient_light_energy = 0.35
			_env.ambient_light_color = Color(0.35, 0.03, 0.02)  # (the emergency lighting: everything a dim red)
	_red = OmniLight3D.new()
	_red.light_color = Color(1.0, 0.08, 0.04)
	_red.omni_range = 6.0
	_red.position = Vector3(0.4, 1.5, -0.3)
	c.add_child(_red)
	_added.append(_red)
	m.audio.breach_alarm = true


# --- the black ---

func _make_black(col: Color) -> void:
	_black = CanvasLayer.new()
	_black.layer = 128
	_black_rect = ColorRect.new()
	_black_rect.color = col
	_black_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.add_child(_black_rect)
	add_child(_black)


## Black and silence, at once, everything.
func _cut_to_black() -> void:
	if _black_t >= 0.0:
		return
	_black_t = 0.0
	if _black == null:
		_make_black(Color.BLACK)
	_black_rect.color = Color.BLACK
	for n in _added:
		if n is CanvasLayer:
			n.visible = false  # (the burn, the acid, the blood: over the HUD, so once the black went under it (BLACK_UNDER) they glowed on over SIGNAL LOST and the rest of the sortie, the Developer 2026-12-12)
	m.hud.modulate.a = 0.0
	AudioServer.set_bus_mute(0, true)
	_muted = true
	m.radio.cut()
	m.audio.breach_alarm = false
	if _log:
		LogBatch.out("COCKPIT DEATH %s: cut to black at %.2f s" % [kind, m.mission_t])


func _hold_black(dt: float) -> void:
	_black_t += dt
	if m.chase_view.visible:
		m.chase_view.visible = false  # (no world view over the black)
	if _black_t >= BLACK_T:
		if _black.layer != BLACK_UNDER:
			# The beat's over: the sound comes back and the black stays under whatever's drawn on top
			# (the HUD's SIGNAL LOST, the radio, the debrief): the cockpit is never seen again.
			_black.layer = BLACK_UNDER
			_unmute()
			if _log:
				LogBatch.out("COCKPIT DEATH %s: black held under the HUD, sound back at %.2f s" % [kind, m.mission_t])
		m.hud.modulate.a = move_toward(m.hud.modulate.a, 1.0, dt / 0.8)


func _unmute() -> void:
	if _muted:
		_muted = false
		AudioServer.set_bus_mute(0, false)


## The simulator's fresh machine (LastResort.reset): everything back as it was.
var _was_chase := false  # (the machine was being flown from outside: reset puts that view back)


func _to_seat() -> void:
	if m.chase:
		_was_chase = true
		m._toggle_chase()


func reset() -> void:
	Crash.note_step("cockpit_death.gd: %s, put back" % kind)
	_unmute()
	if is_instance_valid(_black):
		_black.queue_free()
	_black = null
	_black_t = -1.0
	if is_instance_valid(_static):
		_static.queue_free()
	_static = null
	for n in _orig:
		if is_instance_valid(n):
			(n as Node3D).transform = _orig[n]
	_orig.clear()
	_bend.clear()
	for n in _added:
		if is_instance_valid(n):
			n.queue_free()
	_added.clear()
	for n in _hidden:
		if is_instance_valid(n):
			(n as Node3D).visible = true
	_hidden.clear()
	_splats.clear()
	_sol = {}
	_shards.clear()
	_hole = null
	_flood = null
	_blood = null
	_blood_layer = null
	EatenVox.stop()
	if _voice:
		_voice.stop()
	_own = {}
	for fi in _scr:
		var mat: ShaderMaterial = _scr[fi]["mat"]
		for k in [&"damage", &"rupture", &"dead", &"bulge"]:
			mat.set_shader_parameter(k, 0.0)
	_scr.clear()
	m.cockpit.retinal_quiet = false
	CockpitLoreWreck.restore(m.cockpit)
	if _lore_dark:  # (LORE: the projection back for the fresh machine)
		_lore_dark = false
		m.cockpit.set_screens("off" if m.feed_off else "video")
	for panel in _panel_mesh:
		if is_instance_valid(panel):
			(panel as MeshInstance3D).mesh = _panel_mesh[panel]
	_panel_mesh.clear()
	if kind != "":
		m._sync_views()  # (the world and side sensors render again: the "smash" was left out, and a sim's reset flew on with them dead, the Developer 2026-12-11)
		if _was_chase and not m.chase:
			m._toggle_chase()  # (back to the view it was flown in)
	_was_chase = false
	_plates.clear()
	_sparks.clear()
	_strut = null
	_impaler = null
	_heat_light = null
	_burn_layer = null
	_burn_mat = null
	_acid_light = null
	_acid_drip = null
	_acid_bubbles = null
	_acid_layer = null
	_acid_mat = null
	_spark_light = null
	_red = null
	if _env:
		_env.ambient_light_energy = _env_ambient
		_env.ambient_light_color = _env_col
	_env = null
	if kind != "":
		m.hud.modulate.a = 1.0
	kind = ""
	_in_pod = false
	t = 0.0
	_stage = -1


func _exit_tree() -> void:
	_unmute()  # (never leave the game silent)
	if inst == self:
		inst = null


## For main._warmup (the cockpit camera's pass): what a death in the seat first draws (the laser burn-through, the impale,
## the crush), made at the load, not on the frame you die: built on that frame its shaders and particles compiled there
## (the Developer's 2.6 s freeze as a Fort-class's tail took the machine, THE SEAWALL playtest 2026-11-09; perf audit 2026-11-12).
## What the warm-up made, held so the death doesn't load and compile it again in its first frame (an impale's
## first frame was 60 ms of it windowed, 406 ms in a busy horde: the Developer 2026-11-17 "fps hitch on death").
static var _keep: Array = []
static var _st_mesh: Mesh


static func warm_items() -> Array:
	var out: Array = []
	if "--nodeathwarm" in OS.get_cmdline_user_args():
		return out  # (A / B)
	var box := BoxMesh.new()
	out.append([box, _mat(Color(0.3, 0.31, 0.34))])  # (the bent plates and the strut: PropDetail's painted steel)
	var tsc: PackedScene = load("res://assets/beta/fort/fort_tentacle.glb") if ResourceLoader.exists("res://assets/beta/fort/fort_tentacle.glb") else null
	if tsc != null:
		var inst := tsc.instantiate()
		var mis := inst.find_children("*", "MeshInstance3D", true, false)
		if not mis.is_empty():
			var wet := ShaderMaterial.new()
			wet.shader = load("res://shaders/fort_stinger_wet.gdshader")
			wet.set_shader_parameter("barb_tex", load("res://assets/beta/fort/fort_barb.png"))
			out.append([(mis[0] as MeshInstance3D).mesh, wet])
			_st_mesh = (mis[0] as MeshInstance3D).mesh
			_keep.append(wet)  # (its shader and the barb held: loaded again at the death they were read and compiled again)
		inst.free()
	var q := SphereMesh.new()  # (the acid's drops: _acid_particles)
	q.radial_segments = 8
	q.rings = 4
	var am := StandardMaterial3D.new()
	am.emission_enabled = true
	am.roughness = 0.1
	q.material = am
	out.append([q, null, true, true, true])
	_keep.append(am)  # (a BaseMaterial3D's generated shader lives only while a material with its features does)
	var sq := QuadMesh.new()  # (the sparks: _build)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.billboard_keep_scale = true
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sq.material = sm
	out.append([sq, null, true, true, true])
	_keep.append(sm)  # (the sparks': let go, the death's first frame generated and compiled it again, 9 ms)
	return out


## The full-screen layers' shaders (the laser's burn, the acid), drawn once small and faint on the HUD for a second.
static func warm_canvas(parent: Control) -> void:
	if "--nodeathwarm" in OS.get_cmdline_user_args():
		return
	for path in ["res://shaders/laser_burn.gdshader", "res://shaders/acid_melt.gdshader", "res://shaders/signal_static.gdshader"]:
		if not ResourceLoader.exists(path):
			continue
		var r := ColorRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.size = Vector2(4, 4)
		r.modulate = Color(1, 1, 1, 0.02)
		var mt := ShaderMaterial.new()
		mt.shader = load(path)
		_keep.append(mt.shader)  # (held for the mission: let go, the death's load() compiled it again)
		r.material = mt
		parent.add_child(r)
		parent.get_tree().create_timer(1.0, true, false, true).timeout.connect(r.queue_free)


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _mat(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.roughness = 0.6
	mat.metallic = 0.3
	return PropDetail.std(mat, "metal", 1.0)  # (the cockpit's painted steel: scripts/prop_detail.gd)
