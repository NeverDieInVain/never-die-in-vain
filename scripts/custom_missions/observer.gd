extends CanvasLayer
## The observer uses the sortie's existing world viewport. The pilot sees only
## the native cockpit and flight HUD, including when they switch to chase view.
var b
var camera = Camera3D.new()
var ground
var hud
var slot = 0
var group_id = ""
var free = false
var yaw = 0.0
var pitch = -0.27
var radius = 112.0
var holding = 0.0
var requested = 0
var toast_until = 0
var summary = false
var tactical
var member = -1
var cinema = false
var cut = 0.0
var rates = [0.5,1.0,2.0,4.0]
var rate = 1
var trial = false
var clean = false
const HOLD_S = 0.55


func setup(battle):
	b = battle
	layer = 20
	camera.far = 20000
	camera.near = 0.35
	camera.fov = 58
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	b.main.world_root.add_child(camera)
	ground = b.main.terrain_view
	for s in b.seats.values():
		if b.eligible(s.pilot.slot):
			slot = s.pilot.slot
			break
	if not slot:
		_next_group()
	else:
		_orbit_seat()
	hud = preload("res://scripts/custom_missions/hud.gd").new()
	add_child(hud)
	hud.setup(self)
	trial = Game.has_meta("builder_return") and Game.get_meta("builder_return").get("trial",false)
	if trial:
		_speed(3)
	_sync_models()
	_camera(0.0)
	get_window().focus_exited.connect(_lost_focus)


func _sync_models():
	for s in b.seats.values():
		var p = s.pilot
		if p.slot == b.owner_slot:
			continue
		var m = s.model
		m.position = p.render_pos()
		m.basis = p.render_basis()
		m.broken = p.broken_mask()
		m.unit_health = [p.part_ratio("l_jump"), p.part_ratio("r_jump")]
		for part in MechModel.DAMAGE_PARTS:
			m.set_damage(part, p.part_ratio(part))
		m.down_lethal = p.downed or not p.alive
		m.fall_kind = p.fall_kind_now()
		m.fall_from = p.fall_from_model()
		m.fallen = p.downed or p.pinned or not p.alive
		m.stance = p.stance
		m.throttle = p.throttle
		m.stride = p.stride
		m.run_mode = not p.walk_slow
		m.sliding = p.skidding
		m.thrust_dir = p.thrust_local
		m.grounded = p.grounded and not p.noe
		m.units_dead = p.units_cut
		m.crouch = p.hop_crouch
		var local = p.basis().inverse() * (s.aim - p.pos - Vector3.UP * 11).normalized()
		m.aim = Vector2(asin(clampf(local.y, -1, 1)), atan2(-local.x, -local.z))


func _speed(index):
	rate=clampi(index,0,rates.size()-1)
	Engine.time_scale=rates[rate]
	Engine.physics_ticks_per_second=roundi(b.hz*rates[rate])
	Engine.max_physics_steps_per_frame=maxi(8,ceili(8*rates[rate]))


func _tactics():
	if not tactical:
		tactical=preload("res://scripts/custom_missions/orders_map.gd").new()
		add_child(tactical)
		tactical.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tactical.hide()
	if not tactical.visible:
		_pause()
		tactical.open(b)
	else:
		tactical.hide()
		_pause()


func _member():
	if not b.groups.has(group_id):
		return
	var g=b.groups[group_id]
	for i in g.members.size():
		member=(member+1)%g.members.size()
		var u=g.members[member]
		if Swarm.balive(u) if g.kind=="herd" else u.alive:
			slot=u.slot if g.kind=="tsf" else 0
			free=false
			radius=65
			return
	member=-1


func _lost_focus():
	if not trial and not Game.automated() and b.running and not b.main.insertion and not b.paused and not summary:
		_pause()


func _pause():
	b.paused = not b.paused
	# Tactical pause stops our simulation without pausing the whole scene tree.
	for child in b.main.radio.get_children():
		if child is AudioStreamPlayer:
			child.stream_paused = b.paused
	_cancel()
	b.request = -1
	if b.owner_slot:
		b.awaiting_neutral = true
		Game.player.input_enabled = false
	if not Game.automated():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if b.owner_slot and not b.paused else Input.MOUSE_MODE_VISIBLE


func _cancel():
	requested = 0
	holding = 0.0


func switched(new_slot):
	_cancel()
	_speed(1)
	member=-1
	cinema=false
	toast_until = Time.get_ticks_msec() + 2100

	if new_slot:
		slot = new_slot
		free = false
	elif slot and b.seats[slot].pilot.alive:
		_orbit_seat()
	else:
		slot = 0
		free = true
		yaw = camera.rotation.y
		pitch = camera.rotation.x


func end_battle():
	summary = true
	_speed(1)
	_cancel()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _orbit_seat():
	member=-1
	free = false
	group_id = b.seats[slot].group
	yaw = b.seats[slot].pilot.yaw
	pitch = -0.32
	radius = 192 if b.groups[group_id].members.size()>3 else 98


func _next_seat(direction):
	_cancel()
	var choices = []
	for i in b.seats:
		if b.eligible(i):
			choices.append(i)
	if not choices.is_empty():
		var idx = choices.find(slot)
		slot = choices[posmod(idx + direction, choices.size()) if idx >= 0 else 0]
		_orbit_seat()


func _next_group():
	member=-1
	_cancel()
	var choices = []
	for g in b.groups.values():
		if g.active and b.count(g):
			choices.append(g.id)
	slot = 0
	if choices.is_empty():
		free = true
		camera.position = b.groups.values()[0].at + Vector3(0, 700, 550)
		pitch = -0.7
		return
	group_id = choices[(choices.find(group_id) + 1) % choices.size()]
	var g = b.groups[group_id]
	free = false
	yaw = -deg_to_rad(g.spec.heading_deg) - 0.25
	pitch = -0.41
	radius = clampf(g.spec.get("width_m", 190) * 0.85, 90, 850)
	if g.kind == "tsf":
		for p in g.members:
			if p.alive:
				slot = p.slot
				break


func center(g) -> Vector3:
	if g.kind == "herd":
		return g.blob.pos
	var pos = Vector3.ZERO
	var count = 0
	for u in g.members:
		if u.alive:
			pos += u.pos
			count += 1
	return pos / count if count else g.at


func _input(event):
	if not b or not b.running or LoadingScreen.showing():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if tactical and tactical.visible:
			if event.keycode in [KEY_ESCAPE,KEY_SPACE]:
				_tactics()
			elif event.keycode==KEY_H:
				tactical.command(true)
			get_viewport().set_input_as_handled()
			return
		if summary or b.paused:
			if event.keycode == KEY_ENTER or (summary and event.keycode == KEY_ESCAPE):
				b.finish()
			elif event.keycode == KEY_ESCAPE:
				_pause()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and not b.main.comms.typing and not b.main.terminal.is_open:
			_pause()
			get_viewport().set_input_as_handled()
			return
	if b.paused or summary or b.owner_slot:
		return
	if event is InputEventKey and not event.echo:
		var key = event.keycode
		if not event.pressed:
			if key == KEY_T:
				_cancel()
			return
		if key == KEY_H:
			clean = not clean
		match key:
			KEY_SPACE:
				_tactics()
				get_viewport().set_input_as_handled()
			KEY_C:
				cinema=not cinema
				cut=0
			KEY_V:
				cinema=false
				_member()
			KEY_EQUAL,KEY_KP_ADD: _speed(rate+1)
			KEY_MINUS,KEY_KP_SUBTRACT: _speed(rate-1)
			KEY_TAB:
				cinema=false
				_next_seat(-1 if event.shift_pressed else 1)
			KEY_G:
				cinema=false
				_next_group()
			KEY_F:
				cinema=false
				_cancel()
				if free and slot and b.seats[slot].pilot.alive:
					_orbit_seat()
				elif free:
					_next_group()
				else:
					yaw = camera.rotation.y
					pitch = camera.rotation.x
					free = true
			KEY_T:
				if not free and b.eligible(slot):
					requested = slot
	elif not b.paused and not summary:
		if event is InputEventMouseMotion and not b.owner_slot and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			yaw -= event.relative.x * 0.004
			pitch = clampf(pitch - event.relative.y * 0.004, -1.48, 1.25)
		elif event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT and not clean:
				if not event.pressed:
					_cancel()
				elif hud.claim.has_point(event.position) and not free and b.eligible(slot):
					requested = slot
				else:
					for i in hud.rows:
						if hud.rows[i].has_point(event.position) and b.eligible(i):
							_cancel()
							cinema = false
							slot = i
							_orbit_seat()
			elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				radius = clampf(radius * (0.8 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.25), 32, 3200)


func _axis(positive, negative):
	return int(Input.is_physical_key_pressed(positive)) - int(Input.is_physical_key_pressed(negative))


func _camera(dt):
	if cinema:
		cut-=dt
		if cut<=0:
			_next_group()
			_member()
			cut=8.0
		yaw+=dt*0.13
		pitch=-0.30-0.12*sin(cut*0.4)
		radius=70+cut*6
	camera.fov = 58
	camera.rotation = Vector3(pitch, yaw, 0)
	if free:
		var move = camera.basis * Vector3(_axis(KEY_D, KEY_A), 0, _axis(KEY_S, KEY_W))
		move.y += _axis(KEY_E, KEY_Q)
		camera.position += move.normalized() * dt * (600 if Input.is_key_pressed(KEY_SHIFT) else 100)
	else:
		var at = b.seats[slot].pilot.render_pos() if slot else center(b.groups[group_id])
		if member>=0 and not slot:
			var g=b.groups[group_id]
			var u=g.members[member]
			if Swarm.balive(u) if g.kind=="herd" else u.alive:
				at=b._target_pos(u) if g.kind=="herd" else u.pos
			else:
				_member()
		camera.position = at + Vector3.UP * 10 + camera.basis.z * radius
	camera.position.y = maxf(camera.position.y, Terrain.height(camera.position.x, camera.position.z) + 3)
	ground.follow(camera.position)


func _process(dt):
	if not b or not b.running:
		return
	if trial and (summary or b.tick>=b.hz*240):
		b.finish()
		return
	if not b.paused and not summary:
		dt/=Engine.time_scale
		if requested:
			holding += minf(dt, 0.1)
			if holding >= HOLD_S:
				b.request = requested
				_cancel()
		_sync_models()
		if not b.owner_slot:
			_camera(minf(dt, 0.1))
	hud.queue_redraw()
