extends Node
## One mixer per listener. Nothing here spawns enemies or consumes the game's random stream.
const MILL := Vector3(112,-362,-2123)
var clips := {}
var beds: Array[AudioStreamPlayer] = []
var mills: Array[AudioStreamPlayer3D] = []
var voices: Array[AudioStreamPlayer3D] = []
var holes := PackedVector3Array()
var rng := RandomNumberGenerator.new()
var call_in := 4.5
var creak_in := 1.4
var ear := Vector3.ZERO
var head := Basis.IDENTITY
var emitter_root: Node3D
var latency := 0.
var running := false
var machine: ShaderMaterial
var bus := "World"

func _ready() -> void:
	var f := FileAccess.open("res://data/zones/hive_spire_audio.bin",FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "HSA1":
		push_error("Black Marrow sound bank missing or invalid")
		return
	var hz := f.get_32()
	for i in f.get_32():
		var size := f.get_8()
		var loop := f.get_8()
		var count := f.get_32()
		var id := f.get_buffer(size).get_string_from_ascii()
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = hz
		wav.data = f.get_buffer(count*2)
		if loop:
			wav.loop_end = count
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clips[id] = wav
	ExplosionAudio.ensure_buses()
	if "--spire-audio-test" in OS.get_cmdline_user_args() and not Net.online():
		AudioServer.add_bus()
		bus = "MarrowTest"
		AudioServer.set_bus_name(AudioServer.bus_count-1,bus)
		AudioServer.set_bus_send(AudioServer.bus_count-1,"World")
		rng.seed = 517
	for id in ["rock","lung","pulse","whisper"]:
		var player := AudioStreamPlayer.new()
		player.bus = bus
		player.stream = clips[id]
		player.volume_db = -80.
		add_child(player)
		beds.append(player)
	for i in 8:
		var v := AudioStreamPlayer3D.new()
		v.bus = bus
		v.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		v.attenuation_filter_cutoff_hz = 15000.
		v.panning_strength = .83
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(v)
		if i < 2:
			v.stream = clips.grind
			mills.append(v)
		else:
			voices.append(v)
	var map = get_parent()
	for h in map.layout.holes:
		holes.append(map._v(h.p))
	machine = map._mill_mat
	latency = AudioServer.get_output_latency()

func _exit_tree() -> void:
	if is_instance_valid(emitter_root):
		emitter_root.queue_free()
	if bus == "MarrowTest" and AudioServer.get_bus_index(bus) >= 0:
		AudioServer.remove_bus(AudioServer.get_bus_index(bus))

func emit_at(id: String, at: Vector3, db: float, radius: float, speed := 1.) -> void:
	if not clips.has(id) or ear.distance_squared_to(at) >= radius*radius:
		return
	var v := voices[0]
	for candidate in voices:
		if not candidate.playing:
			v = candidate
			break
		if candidate.volume_db < v.volume_db:
			v = candidate
	v.set_meta("source",at)
	v.set_meta("power",db)
	v.set_meta("reach",radius)
	v.stream = clips[id]
	v.pitch_scale = speed
	_locate(v,at,db,radius)
	v.play()

func _locate(v: AudioStreamPlayer3D, at: Vector3, db: float, radius: float) -> void:
	# The world SubViewport has no listener. Project the direction into
	# the cockpit's listener space as BetaFootfalls does. Range stays in metres.
	var rel := head*(at-ear)
	v.position = rel.normalized()*2. if rel.length_squared()>.01 else Vector3.FORWARD*2.
	var u := ear.distance_to(at)/radius
	v.volume_db = db + linear_to_db(maxf(.0001,(1.-smoothstep(.33,1.,u))/(1.+2.*u*u)))

func _bed(i: int, level: float, dt: float) -> void:
	var v := beds[i]
	var level_now := lerpf(db_to_linear(v.volume_db),level,1.-exp(-dt*2.1))
	v.volume_db = linear_to_db(maxf(.0001,level_now))
	if level_now < .0003:
		if v.playing:
			v.stop()
	elif not v.playing:
		v.play()

func tick(p: Vector3, dt: float, dead: bool) -> void:
	if beds.is_empty():
		return
	if not is_instance_valid(emitter_root):
		var swarm := TunnelSwarm.live
		if not is_instance_valid(swarm) or not is_instance_valid(swarm.m.cockpit):
			return
		emitter_root = Node3D.new()
		swarm.m.cockpit.add_child(emitter_root)
		for v in mills+voices:
			v.reparent(emitter_root,false)
	ear = p
	head = get_viewport().get_camera_3d().global_basis.inverse()
	for v in voices:
		if v.playing:
			_locate(v,v.get_meta("source"),v.get_meta("power"),v.get_meta("reach"))
	var deep := smoothstep(100.,1900.,-p.y)
	var cave := smoothstep(-6.,94.,-p.y)
	var alive := .07 if dead else 1.
	_bed(0,.37*cave*(1.-deep*.71),dt)
	_bed(1,(.07+.39*deep)*cave*alive,dt)
	_bed(2,.32*smoothstep(460.,1670.,-p.y)*alive,dt)
	_bed(3,.24*smoothstep(865.,1320.,-p.y)*alive,dt)
	beds[2].pitch_scale = .77+.48*deep
	# Use the audible tooth contact as the shader clock. Both jaws keep the
	# same offset, even if the game pauses or the renderer skips frames.
	var near := p.distance_squared_to(Vector3(0,MILL.y,MILL.z)) < 625.*625.
	if near or running:
		for i in 2:
			var v := mills[i]
			if near:
				_locate(v,Vector3(MILL.x*(i*2-1),MILL.y,MILL.z),-3.,490.)
				if not running:
					v.play(i*1.88)
			else:
				v.stop()
		var phase := fposmod(mills[0].get_playback_position()+AudioServer.get_time_since_last_mix()-latency,4.) if near else -1.
		machine.set_shader_parameter("mill_seconds",phase)
		get_parent()._rock_mat.set_shader_parameter("mill_seconds",phase)
		running = near
	if cave < .35 or dead:
		return
	creak_in -= dt
	if creak_in <= 0.:
		creak_in = rng.randf_range(5.,10.)
		var gate: int = get_parent().shut_gate_near(p,240.)
		if gate >= 0:
			emit_at("strain",get_parent()._v(get_parent().layout.caps[gate].p),-6.,325.,rng.randf_range(.71,.91))
	call_in -= dt
	if call_in <= 0.:
		call_in = rng.randf_range(13.,23.)*(1.-.56*deep)
		var start := rng.randi_range(0,holes.size()-1)
		for j in holes.size():
			var source := holes[(start+j)%holes.size()]
			var dist := p.distance_squared_to(source)
			if dist > 90.*90. and dist < 460.*460. and absf(source.y-p.y)<140.:
				var howl := rng.randf() < .16+.49*deep
				emit_at("howl" if howl else "chitter",source,-9.+4.*deep,660.,rng.randf_range(.8,1.13)-deep*.13)
				break
