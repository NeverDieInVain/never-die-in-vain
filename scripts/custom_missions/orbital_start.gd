extends Node
## Bridge the solo orbital drop to an already spawned custom flight.
## Descent animates Wingman transforms. The bindings below never enter the
## scene tree, create a model, run AI or replace a PilotMech on the roster.
var m
var dive
var bindings: Array[Wingman] = []
var resume_music = false
var laser_mute = false
var leave_until = 0
var previous_interpolation = 0


func begin(host):
	m = host
	var b = m.director
	dive = load(preload("res://scripts/custom_missions/plan.gd").DIVE).new()
	process_priority = -9 # Immediately after the native insertion clock (-10).
	for slot in range(2,9):
		var s = b.seats[slot]
		var binding = Wingman.new()
		binding.slot = slot
		binding.pos = s.pilot.pos
		binding.yaw = s.pilot.yaw
		binding.model = s.model
		bindings.append(binding)
		dive.drop.pilots.append(binding)
		s.model.visible = false
	b.view.visible = false
	b.view.process_mode = Node.PROCESS_MODE_DISABLED
	previous_interpolation = m.player_model.physics_interpolation_mode
	m.player_model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	resume_music = m.music.playing
	laser_mute = m.lasers.mute
	m.lasers.mute = true
	# No combat, wave, CP or resupply tick is consumed during the launch.
	m.set_physics_process(false)
	add_child(dive)
	dive.setup(m)
	dive.tree_exiting.connect(_land)


func _process(_dt):
	if not is_instance_valid(dive) or dive.is_queued_for_deletion():
		return
	for binding in bindings:
		binding.model.visible = binding.visible
		if binding.visible:
			binding.model.position = binding.pos
			binding.model.rotation.y = binding.yaw


func leave():
	var now = Time.get_ticks_msec()
	if now < leave_until:
		m.return_to_menu()
	leave_until = now + 3000


func _land():
	if m.leaving or not m.is_inside_tree() or not dive.is_queued_for_deletion():
		return
	var b = m.director
	m.player_model.physics_interpolation_mode = previous_interpolation
	m.player_model.reset_physics_interpolation()
	m.lasers.mute = laser_mute
	m.player.input_enabled = false
	b.awaiting_neutral = true
	for binding in bindings:
		binding.model.visible = true
		binding.model.reset_physics_interpolation()
	b.view._sync_models()
	b.view.process_mode = Node.PROCESS_MODE_INHERIT
	b.view.visible = true
	if resume_music:
		m.music.play()
	m.insertion = null
	m.set_physics_process(true)
	queue_free()


func _exit_tree():
	for binding in bindings:
		binding.free()
	bindings.clear()
