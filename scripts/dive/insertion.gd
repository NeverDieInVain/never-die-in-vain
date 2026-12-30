extends CanvasLayer
## Drive the mission's pilots on a render clock, then release physics once.
## In a wing scripts/op_orbital.gd holds it in orbit till everyone is ready (held) and at touchdown till everyone is
## down (wait_down), and the host's Enter is everyone's (skip).
const Descent := preload("res://scripts/dive/descent.gd")
const Orbit := preload("res://scripts/dive/orbit.gd")
const Vehicle := preload("res://scripts/dive/vehicle.gd")
const Telemetry := preload("res://scripts/dive/telemetry.gd")
const CLOUD := Descent.CLOUD
const END := Descent.SPLIT+Descent.FALL+1.05
const CUES := [
	[-3.6,"jet_bed_seat.ogg",-14.,.7],[2.97,"popup_clank_1.wav",-6.,.76],
	[3.17,"hatch_strain_1.ogg",-10.,1.2],[5.69,"popup_clank_2.wav",-8.,.91],
	[6.14,"jet_swoosh_1.ogg",-6.,1.],[6.78,"jet_big_launch_2.ogg",-8.,.91],
	[13.2,"jet_big_dive_1.ogg",-7.,.81],[15.8,"jet_roar_2.ogg",-10.,.8],
	[19.65,"jet_swoosh_1.ogg",-9.,.68],[21.05,"jet_big_dive_2.ogg",-8.,.81],
	[21.7,"laser_alarm_chime.mp3",-11.,1.],[22.36,"laser_crack_3.ogg",-10.,.81],
	[24.35,"jet_bed_air.ogg",-14.,1.14],[25.4,"laser_crack_1.ogg",-9.,1.1],
	[28.27,"laser_crack_2.ogg",-9.,.9],[28.5,"jet_roar_1.ogg",-9.,.92],
	[30.35,"hatch_strain_2.ogg",-8.,1.12],[31.16,"crush_metal_3.ogg",-5.,1.13],
	[31.67,"jet_retro_blast_1.ogg",-3.,.76],[31.78,"jet_thrust_1.ogg",-7.,.8],
	[32.98,"jet_retro_blast_3.ogg",-5.,.84],[33.1,"jet_roar_2.ogg",-7.,1.24],
	[34.51,"jump_land_1.ogg",-3.,.78],[34.62,"jet_cut_1.ogg",-8.,.75]
]
var m
var clock := -3.8
var frame := 0
var orbital := Orbit.new()
var pod := Vehicle.new()
var drop := Descent.new()
var ui := Telemetry.new()
var screen := TextureRect.new()
var grade := ShaderMaterial.new()
var on_map := false
var opposed := false
var started := false
var staged := false
var held := false
var wait_down := false
var down := false
var skip := Callable()
var pilot_control := false
var was_chase := false
var gameplay_layer: CanvasLayer
var layer_visible := true
var sounds: Array[AudioStream] = []
var cue := 0
const RADIO := [[-3.4,"01_orbit"],[.25,"02_release"],[8.15,"03_training"],[16.15,"04_entry"],[22.9,"05_chaff"],[27.52,"06_brace"]]
var radio := AudioStreamPlayer.new()
var score := AudioStreamPlayer.new()
var music_gain := -4.
var pov := false
var cockpit_live := false
var jolt_level := 0.
var aim_start := 0.
var spark := ColorRect.new()
var optics := preload("res://scripts/dive/optics.gd").new()
var calls: Array[AudioStream] = []
# A mission's own words on the way down, [[clock, radio line id], ...] ("drop_radio", op_orbital.gd), in place of RADIO, with a subtitle.
var words := []
var word_text := []  # [speaker's name, subtitle] each
var call_index := 0
var test
var exit_time := -4000
var parked_groups: Array[Dictionary] = []

func setup(main) -> void:
	m = main
	# The playtest starts its own battle loop before applying the preset. Its
	# usual fade is suspended along with the city, so silence it at source.
	if m.music:
		m.music.stop()
	# The solo preset closes generic radio before insertion. Its call assembler
	# would still stitch unused voice clips on the first gameplay frames.
	if m.radio.closed:
		m.radio._pre_jobs.clear()
		m.radio._pre_i = 0
	pov = "--dive-pov" in OS.get_cmdline_user_args()
	aim_start = m.player.aim_pitch
	# The mission clock is stopped. A delayed battery cannot fire during the drop.
	opposed = m.swarm.lasers_alive()>0
	# Ground the formations for the renderer before the mission simulation starts.
	for group in m.swarm.blobs:
		if not group.get("asleep",false):
			m.swarm.move_formation(group,group.pos)
			group.node.position = Vector3(group.pos.x,0.,group.pos.z)
	layer = 99
	process_priority = -10
	pilot_control = m.player.input_enabled
	was_chase = m.chase
	if not m.chase:
		m._toggle_chase()
	m.cam_hold = true
	m.player.input_enabled = false
	m.player.prev_basis = m.player.basis()
	var noise := FastNoiseLite.new()
	noise.seed = 491
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = .036
	noise.fractal_octaves = 3
	var img := noise.get_seamless_image(512,512)
	img.generate_mipmaps()
	var field := ImageTexture.create_from_image(img)
	pod.build(field)
	add_child(orbital)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var pixels := Vector2i(vp*minf(1.,minf(1280./vp.x,720./vp.y)))
	orbital.build(pod,field,pixels)
	m.world_root.add_child(drop)
	drop.setup(m,pod)
	# The launch bay always holds a second cradle.
	orbital.escorts = clampi(drop.pilots.size(),1,7)
	ui.sections = 2 if drop.ground.size()>4 else 1
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.texture = orbital.get_texture()
	grade.shader = preload("res://scripts/dive/feed.gdshader")
	grade.set_shader_parameter("field",field)
	screen.material = grade
	add_child(optics)
	optics.setup(spark)
	optics.visible = pov
	add_child(ui)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(spark)
	spark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spark.visible = false
	for item in CUES:
		sounds.append(load("res://audio/sfx/"+item[1]))
	var directory := "res://audio/dive"
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--dive-voices="):
			directory = option.trim_prefix("--dive-voices=")
	for line in words:
		var e: Array = Game.radio.EVENTS.get(String(line[1]),["",""])
		var path := "res://audio/radio/%s.wav" % line[1]
		calls.append(load(path) if ResourceLoader.exists(path) else null)
		word_text.append([String(Radio.speaker_info(String(e[0])).get("name",e[0])),Game.subtitle(String(e[1]))])
	for line in RADIO if words.is_empty() else []:
		var file := directory.path_join(str(line[1])+".ogg")
		var clip: AudioStreamOggVorbis
		if FileAccess.file_exists(file):
			clip = AudioStreamOggVorbis.load_from_file(file)
			if clip:
				clip.loop = false
		calls.append(clip)
	add_child(radio)
	radio.bus = Game.sfx_bus()
	add_child(score)
	score.bus = Game.music_bus()
	# Dedicated cue for both menu and launcher. Never substitute a battle loop.
	const TRACK := "res://audio/dive/NDIV-OrbitalDescent.mp3"
	if FileAccess.file_exists(TRACK):
		score.stream = AudioStreamMP3.load_from_file(TRACK)
	elif ResourceLoader.exists(TRACK):
		score.stream = load(TRACK)
	if score.stream:
		score.stream.loop = false
	else:
		push_warning("Orbital Descent is missing. Continuing with dive sounds only.")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dive-test"):
			if score.stream:
				print("DIVE score ",TRACK," seconds ",score.stream.get_length())
			test = load("res://scripts/dive/check.gd").new()
			m.add_child(test)
			test.begin(self,arg)
	orbital.fly(clock,0.,0.,pov)
	_readout()
	# Let the engine initialise its native simulation under the loading screen.
	# Keep the BETA out of combat until the pilots have actually landed.
	for group in m.swarm.blobs:
		if not group.get("asleep",false):
			group.asleep = true
			parked_groups.append(group)

## The player's MUSIC CHANNEL (MyMusic; a player 2026-12-28: "it overwrites the custom track as soon as it starts"): with their own music, the
## station or none on, the drop's track plays unheard, and theirs carries on. main.gd, which asks for it each frame, is stopped here.
func _own_music() -> void:
	MyMusic.sortie(m, m.MUSIC_DB-(7. if radio.playing else 0.), false)
	var bus := Game.music_bus() if MyMusic.on_air("mission")=="game" else MyMusic.sortie_bus()
	if score.bus!=bus:
		score.bus = bus

func _sound(dt: float) -> void:
	var list: Array = RADIO if words.is_empty() else words
	while call_index<list.size() and clock>=list[call_index][0]:
		if calls[call_index] and (opposed or list[call_index][1]!="05_chaff"):
			radio.stream = calls[call_index]
			radio.play()
		if not words.is_empty():
			ui.said = word_text[call_index]
			ui.said_till = clock+(calls[call_index].get_length() if calls[call_index] else 3.)+.5
		call_index+=1
	if score.playing:
		music_gain = move_toward(music_gain,-11. if radio.playing else -4.,dt*(55. if radio.playing else 12.))
		score.volume_db = music_gain+linear_to_db(maxf(.0001,1.-smoothstep(END-.98,END,clock)))
	while cue<CUES.size() and clock>=CUES[cue][0]:
		if not opposed and CUES[cue][1].begins_with("laser_"):
			cue+=1
			continue
		var clip := AudioStreamPlayer.new()
		clip.stream = sounds[cue]
		clip.volume_db = CUES[cue][2] - (6. if radio.playing else 0.)
		clip.pitch_scale = CUES[cue][3]
		clip.bus = Game.sfx_bus()
		add_child(clip)
		clip.finished.connect(clip.queue_free)
		clip.play()
		cue+=1

func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and started and pov and clock<Descent.SPLIT:
		optics.glance(e.relative,clock)
	if e is InputEventKey:
		if e.keycode==KEY_V and e.pressed and not e.echo:
			pov = not pov
		if e.keycode==KEY_F9 or e.keycode==KEY_F12:
			return
		if e.keycode==KEY_ESCAPE:
			if e.pressed and not e.echo:
				exit_time = Time.get_ticks_msec()
			return
		if e.keycode in [KEY_ENTER,KEY_KP_ENTER] and e.pressed and not e.echo and (started or (staged and skip.is_valid())):
			if skip.is_valid():
				skip.call()
			elif ui.can_skip:
				_finish(true)
	get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	frame+=1
	if frame==4:
		m.set_physics_process(false)
		for group in parked_groups:
			group.asleep = false
		parked_groups.clear()
	if LoadingScreen.showing() or frame<5:
		return
	if not staged:
		staged = true
		gameplay_layer = m.chase_view.get_parent()
		layer_visible = gameplay_layer.visible
		gameplay_layer.visible = false
		m.set_process(false)
		m.world_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_own_music()
	if held:
		_readout()
		return
	if not started:
		started = true
		if score.stream:
			score.volume_db = music_gain
			score.play()
	clock += minf(dt,.075)
	if test:
		test.sample(self)
	if clock>=END:
		down = true
		if not wait_down:
			_finish(false)
			return
		clock = END
	_sound(dt)
	var shock := maxf(0.,1.-absf(clock-Descent.SPLIT)*5.)
	var hot := smoothstep(13.15,16.6,clock)*(1.-smoothstep(19.55,22.6,clock))
	var cloud := smoothstep(19.12,20.60,clock)*(1.-smoothstep(20.97,22.35,clock))
	var shake := float(Game.settings.shake)
	if not on_map and clock>=CLOUD:
		on_map = true
		m.set_process(true)
		pod.reparent(drop,false)
		drop.sheaths = orbital.sheaths
		drop.sheaths.transfer(drop,drop.trail_bounds)
		orbital.render_target_update_mode = SubViewport.UPDATE_DISABLED
		screen.texture = m.world_vp.get_texture()
		screen.texture_filter = m.chase_view.texture_filter
		m.world_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		orbital.queue_free()
	if on_map:
		drop.step(clock,dt)
		_select_camera(shake)
	else:
		var kick := smoothstep(3.14,3.4,clock)*(1.-smoothstep(4.7,5.4,clock))
		orbital.fly(clock,hot,shake*(kick+hot),pov)
	if pov and not cockpit_live:
		var sensor: Camera3D = m.chase_cam if on_map else orbital.cam
		if on_map:
			optics.glare = drop.crossing.flash_time
		optics.expose(sensor,grade,clock,dt,hot,shake,radio.playing)
	elif optics.visible:
		optics.standby()
	grade.set_shader_parameter("clock",clock)
	grade.set_shader_parameter("heat",hot)
	grade.set_shader_parameter("veil",cloud)
	grade.set_shader_parameter("flash",maxf(shock*.59,drop.pulse))
	var fall := clock-Descent.SPLIT
	grade.set_shader_parameter("pod_lens",pov)
	var rush := smoothstep(14.2,20.,clock)*(1.-smoothstep(.36,Descent.FALL,fall))
	grade.set_shader_parameter("rush",0. if fall>=.78 and fall<1.78 else rush)
	grade.set_shader_parameter("amount",1.-smoothstep(END-.6,END,clock))
	_readout()
	if test and test.profiling:
		test._mark(2)

func _select_camera(shake: float) -> void:
	var elapsed := clock-Descent.SPLIT
	var seat := pov and elapsed>=0.
	if cockpit_live!=seat:
		cockpit_live = seat
		m.chase = not seat
		m._apply_view()
		gameplay_layer.visible = layer_visible and seat
		screen.visible = not seat
		ui.visible = not seat
		if seat:
			m.cockpit.jolt(.78)
	if cockpit_live:
		# Actual sensor, cockpit and HUD. Raise the pilot's gaze as the legs take the load.
		m.player.aim_pitch = lerpf(-.91,aim_start,smoothstep(1.64,Descent.FALL+.17,elapsed))
		if drop.quake>.34 and drop.quake>jolt_level:
			m.cockpit.jolt(minf(.74,drop.quake*.47))
		jolt_level = drop.quake
		var fade := maxf(.74-elapsed*4.7,drop.pulse*.45)
		optics.suit(spark,m.cockpit,elapsed,maxf(fade,0.),shake)
	else:
		spark.visible = false
		if pov:
			# Settle the TSF's sensor on the descent path before the cover opens.
			m.player.aim_pitch = lerpf(aim_start,-.91,smoothstep(-1.1,-.4,elapsed))
			drop.pod_camera(clock,shake)
		else:
			m.player.aim_pitch = aim_start
			drop.camera(clock,shake)

func _readout() -> void:
	var t := clock
	ui.stamp = t
	ui.pov = pov
	ui.roll = optics.roll
	ui.lag = optics.offset
	ui.aperture = optics.aperture
	ui.warning = false
	ui.leave_hint = Time.get_ticks_msec()-exit_time<3000
	if t<0.:
		ui.phase = "EURASIA"
	elif t<3.2:
		ui.phase = "PODS LOCKED"
	elif t<5.75:
		ui.phase = "POD RELEASE"
	elif t<7.85:
		ui.phase = "PAIR DIVERGENCE"
	elif t<13.6:
		ui.phase = "ORBITAL DIVE"
	elif t<19.7:
		ui.phase = "PLASMA  /  LINK DEGRADED"
		ui.warning = true
	elif t<21.73:
		ui.phase = "CLOUD LAYER"
	elif t<30.:
		ui.phase = "CHAFF   /   LASER-CLASS" if opposed else "FINAL APPROACH"
		ui.warning = opposed
	elif t<Descent.SPLIT:
		ui.phase = "SHELL RELEASE"
		ui.warning = true
	elif t<Descent.SPLIT+Descent.COAST:
		ui.phase = "SEPARATION"
	elif t<Descent.SPLIT+Descent.FALL:
		ui.phase = "MAX BURN"
		ui.warning = true
	else:
		ui.phase = "TOUCHDOWN"
	ui.agl = drop.air if on_map else lerpf(168000.,Descent.altitude(CLOUD-Descent.SPLIT),pow(smoothstep(5.75,CLOUD,t),1.66))
	ui.landed = 0
	ui.far_landed = 0
	for i in 4:
		ui.landed += (drop.land_mask>>i)&1
		ui.far_landed += (drop.land_mask>>(i+4))&1
	ui.sink = Descent.sink(t-Descent.SPLIT)
	ui.dead = drop.losses[0]+drop.losses[1]
	ui.bent = drop.crossing.refracted
	ui.street = t>=Descent.SPLIT+.78 and t<Descent.SPLIT+1.78
	if on_map and t>=21.58 and t<(30.8 if pov else 24.54):
		var cam: Camera3D = m.chase_cam
		var dim := Vector2(m.world_vp.size)
		ui.site = cam.unproject_position(Game.to_render(drop.ground[0]))/dim
		ui.other = cam.unproject_position(Game.to_render(drop.ground[4]))/dim if ui.sections>1 else Vector2.INF
	elif t<0.:
		ui.site = Vector2(.5,.5)
		ui.other = Vector2.INF
	else:
		ui.site = Vector2.INF
		ui.other = Vector2.INF
	ui.queue_redraw()

## The wing's go: everyone is down, or the host skipped it.
func release() -> void:
	if not is_queued_for_deletion():
		_finish(not down)

## The mission is being left: no landing, only the picture and the sound off.
func quit() -> void:
	set_process(false)
	set_process_input(false)
	score.stop()
	radio.stop()
	visible = false

func _finish(skipped: bool) -> void:
	set_process(false)
	set_process_input(false)
	score.stop()
	radio.stop()
	drop.finish(skipped)
	m.lasers.mute = false
	m.set_process(true)
	if gameplay_layer:
		gameplay_layer.visible = layer_visible
	else:
		# Called down before the first picture: undo what setup and frame 4 had begun.
		for group in parked_groups:
			group.asleep = false
		parked_groups.clear()
	m.cam_hold = false
	m.player.aim_pitch = aim_start
	m.chase = false if pov else was_chase
	m._apply_view()
	m.player.input_enabled = pilot_control
	m.set_physics_process(true)
	print("DIVE ", "skip" if skipped else "complete", "   craft=",drop.ground.size(),"  landed_mask=",drop.land_mask,"  debris=",drop.struck)
	if test:
		test.handoff(self,skipped)
	queue_free()
