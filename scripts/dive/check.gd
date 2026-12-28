extends Node
# --dive-test[=absolute shot directory|skip|late]  (main scene only)
var main
var arg := ""
var frames := PackedFloat32Array()
var last := 0
var phase := 0
var done := false
var shot := 0
var success := false
var loaded := false
# Optional frame spans for a reproducible hitch. All times are sampled only
# by the playtest probe. Avoid synchronous readbacks from the rendering thread.
var profiling := false
var stamps := PackedInt64Array([0,0,0,0,0,0])
var pipes := 0
var prev_t := 0.
var original := 0
var parts := PackedInt64Array()
var direct := false
var same_vehicle := false
var same_parts := false
const TIMES := [-2.7,1.,3.8,5.6,8.5,12.3,14.4,18.6,20.1,22.6,23.95,25.6,28.58,30.81,31.85,32.19,32.53,33.31,34.,34.35,35.2]
var initial := 0
var last_contacts := 0
var start_kills := 0
var seat := false
var score_lit := false
var overlapping := false
var gap := false
var seen_seat := false
var toggles := 0
var glance_sent := false
var glance_seen := false
var centred := false
var carrier_pose: Transform3D
var steady := true
var observed_join := false
var last_relative := Vector3.ZERO
var last_wing_time := -1.
var last_release := false
var top_speed := 0.
var flight_clock := -1.

# Sample the previous rendered pose. The player pod changes origin at the
# wide shot, so measure the other cradle relative to it, in metres per second.
func _flight(d) -> void:
	var stage = d.orbital
	var bay = stage.bay
	steady = steady and bay.ship.get_parent()==bay and carrier_pose.is_equal_approx(bay.ship.global_transform)
	if not bay.released:
		return
	var wing = stage.formation[0]
	var rel: Vector3 = wing.global_position-d.pod.global_position
	if last_wing_time>=0. and flight_clock>last_wing_time:
		top_speed = maxf(top_speed,rel.distance_to(last_relative)/(flight_clock-last_wing_time))
	if not bay.visible:
		steady = steady and not bay.ship.is_visible_in_tree() and bay.ship.get_child_count()==0
		if last_release:
			observed_join = true
			if d.pov:
				for i in range(1,stage.formation.size()):
					var escort: MeshInstance3D = stage.formation[i]
					for j in 8:
						var point: Vector3 = escort.global_transform*escort.get_aabb().get_endpoint(j)
						steady = steady and not stage.cam.is_position_in_frustum(point)
	last_release = bay.visible
	last_wing_time = flight_clock
	last_relative = rel

func begin(d, option: String) -> void:
	main = d.m
	start_kills = main.kills
	initial = main.swarm.near_all(d.drop.ground[0],4500.)[0]
	var bay = d.orbital.bay
	carrier_pose = bay.ship.global_transform
	loaded = bay.get_child_count()==1 and bay.ship.get_child_count()==2 and bay.capsules.size()==2
	loaded = loaded and d.pod.get_parent()==bay.ship and d.orbital.formation[0].get_parent()==bay.ship
	var bounds: AABB = d.pod.whole.get_aabb()
	var dims := bounds.size
	var spacing: float = absf(bay.capsules[0].position.x-bay.capsules[1].position.x)
	print("DIVE pod dimensions ",dims," rail gap ",spacing-dims.x)
	loaded = loaded and dims.y>35. and dims.z<8.3 and spacing>dims.x and d.pod.whole.get_surface_count()==1
	original = d.pod.get_instance_id()
	for p in d.pod.pieces:
		parts.append(p.get_instance_id())
	arg = option.get_slice("=",1)
	set_process(false)
	profiling = "--dive-profile" in OS.get_cmdline_user_args()
	if profiling:
		get_tree().process_frame.connect(_mark.bind(0))
		RenderingServer.frame_pre_draw.connect(_mark.bind(3))
		RenderingServer.frame_post_draw.connect(_mark.bind(4))
		pipes = main._pipelines()

func _mark(i: int) -> void:
	stamps[i] = Time.get_ticks_usec()

func _probe(t: float) -> void:
	var now := Time.get_ticks_usec()
	var next: int = main._pipelines()
	var delta := (now-last)*.001
	if last and (delta>27. or (prev_t>30.19 and prev_t<30.36)):
		print("DIVE span %.3f ms %.2f before %.2f dive %.2f other %.2f draw %.2f wait %.2f pipes %d calls %d" %
			[prev_t,delta,(now-stamps[0])*.001,(stamps[2]-stamps[1])*.001,(stamps[3]-stamps[2])*.001,
			(stamps[4]-stamps[3])*.001,(stamps[0]-stamps[4])*.001,next-pipes,Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	prev_t = t
	pipes = next
	stamps[1] = now

func _sample(p: int) -> void:
	var now := Time.get_ticks_usec()
	if last:
		frames.append((now-last)*.001)
	last = now
	if p!=phase and frames.size():
		frames.sort()
		var n := frames.size()
		print("DIVE phase ",phase," frames ",n," median_ms ",frames[n/2]," p95_ms ",frames[int(n*.95)]," max_ms ",frames[n-1]," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		frames.clear()
		phase = p

func sample(d) -> void:
	var t: float = d.clock
	if not d.on_map:
		_flight(d)
	flight_clock = t
	if profiling:
		_probe(t)
	score_lit = score_lit or d.score.playing
	overlapping = overlapping or main.music.playing
	gap = gap or not d.score.playing
	seen_seat = seen_seat or (d.cockpit_live and main.sensor_cam.current and not d.screen.visible and not d.ui.visible and d.gameplay_layer.visible)
	if t>3.4 and t<5. and not direct:
		direct = d.orbital.bay.ship.get_child_count()==0 and d.pod.get_parent()==d.orbital
		direct = direct and d.pod.get_instance_id()==original and d.pod.is_visible_in_tree() and d.orbital.formation[0].is_visible_in_tree()
	if t>21. and t<30. and not same_vehicle:
		same_vehicle = d.drop.pod.get_instance_id()==original and d.drop.pod.get_parent()==d.drop
	if t>31.35 and t<32. and not same_parts:
		same_parts = parts.size()==9 and d.drop.fragments.size()==9
		for piece in d.drop.fragments:
			same_parts = same_parts and parts.has(piece.mesh.get_instance_id())
	if arg=="switch" and toggles<5 and t>[2.,11.,25.,32.1,33.][toggles]:
		var v := InputEventKey.new()
		v.keycode = KEY_V
		v.pressed = true
		Input.parse_input_event(v)
		toggles+=1
	if arg=="switch" and t>4.:
		if not glance_sent:
			var mouse := InputEventMouseMotion.new()
			mouse.relative = Vector2(128.,45.)
			Input.parse_input_event(mouse)
			glance_sent = true
		if t<5.:
			glance_seen = glance_seen or d.optics.gimbal.length()>.1
		elif t>7. and t<9.:
			centred = centred or d.optics.gimbal.length()<.01
	if last and t>29.:
		var elapsed := (Time.get_ticks_usec()-last)*.001
		if elapsed>28.:
			print("DIVE slow frame at ",snappedf(t,.01)," ms ",snappedf(elapsed,.1)," strikes ",last_contacts," -> ",d.drop.contacts," losses ",d.drop.losses)
	last_contacts = d.drop.contacts
	_sample(0 if t<5.2 else (1 if t<20.8 else (2 if t<31.2 else 3)))
	if arg.is_absolute_path() and shot<TIMES.size() and t>=TIMES[shot]:
		shot+=1
		_save(shot)
	if (arg=="skip" and t>.4) or (arg=="late" and t>32.5):
		var e := InputEventKey.new()
		e.keycode = KEY_ENTER
		e.pressed = true
		Input.parse_input_event(e)

func _save(i: int) -> void:
	await RenderingServer.frame_post_draw
	var err := get_viewport().get_texture().get_image().save_png(arg.path_join("dive%02d.png" % i))
	if err!=OK:
		push_error("DIVE could not save frame "+str(i))

func handoff(d, skipped: bool) -> void:
	success = loaded and d.drop.sleeping==0 and d.drop.land_mask==255 and (skipped or d.drop.struck==9) and main.is_physics_processing() and not main.cam_hold
	print("DIVE pod mounted ",loaded," free ",direct," on map ",same_vehicle," original fragments ",same_parts)
	if not skipped or arg=="late":
		success = success and direct and same_vehicle and same_parts and observed_join
	print("DIVE carrier level ",steady," joined ",observed_join," peak relative m/s ",top_speed)
	success = success and steady and top_speed<110.
	seat = d.pov
	var wakes: int = d.drop.sheaths.peak_mask if d.on_map else 0
	print("DIVE feed pod ",seat," native seat ",seen_seat," heat mask ",wakes," music ",score_lit," overlap ",overlapping," gap ",gap," stopped ",not d.score.playing," toggles ",toggles)
	success = success and (skipped or (wakes==127 and (not seat or seen_seat))) and score_lit and not gap and not overlapping and not d.score.playing
	if arg=="switch":
		print("DIVE glance ",glance_seen," centred ",centred)
		success = success and seat and toggles==5 and glance_seen and centred
	var near := []
	for site in d.drop.ground:
		near.append(main.swarm.near_all(site,15.)[0])
	var outer: int = main.swarm.near_all(d.drop.ground[0],260.)[0]
	var remaining: int = main.swarm.near_all(d.drop.ground[0],4500.)[0]
	success = success and main.kills-start_kills==initial-remaining
	print("DIVE initial ",initial," alive ",remaining," upright ",not main.player.downed," latched ",main.player.latched)
	success = success and initial-remaining==d.drop.losses[0]+d.drop.losses[1] and not main.player.downed and not main.player.pinned and main.player.latched==0
	print("DIVE impacts ",d.drop.contacts," kills ",d.drop.losses," pockets ",near," outer ",outer," refracted ",d.drop.crossing.refracted," clouds ",Game.chaff.clouds.size()," lasers ",main.swarm.lasers.size())
	success = success and d.drop.contacts==23 and d.drop.losses.min()>0 and near.max()==0 and outer>0 and (skipped or d.drop.crossing.refracted==6)
	for w in d.drop.pilots:
		success = success and w.agl==0. and w.visible and w.vel.is_zero_approx()
	_sample(4)
	set_process(true)

func _process(_dt: float) -> void:
	if done:
		return
	_sample(4)
	if main.mission_t<2.:
		return
	done = true
	_sample(5)
	var far := 0
	for w in Game.wing:
		if w is Wingman and w.slot>4 and w.lod_every==3:
			far+=1
	var view_ok: bool = (not main.chase and main.sensor_cam.current) if seat else main.player_model.visible
	success = success and main.player.grounded and view_ok and far==4 and not main.player.downed and main.player.input_enabled
	print("DIVE CHECK ", "PASS" if success else "FAIL","  position ",main.player.pos,"   far LOD ",far,"  wing ",Game.wing.size(),"  control ",main.player.input_enabled)
	if arg.is_absolute_path():
		await _save(22)
	get_tree().quit(0 if success else 1)
