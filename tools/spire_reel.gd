extends Node
## Film in the offline debug preset only. Use a 30 fps Movie Maker clock and
## a separate audio take from the hive bus for editorial control over gunfire.
const RATE := 30
const START := Vector3(0,-1990.96,130)
var folder: String
var cam: Camera3D
var frame := 0
var m
var boss
var detail: SubViewport
var second: Camera3D
var timeline: FileAccess

func stamp(msg: String) -> void:
	var line := "REEL %05d  %s"%[frame,msg]
	print(line)
	timeline.store_line(line)
	timeline.flush()

func point(c: Camera3D, p: Vector3, aim: Vector3, fov: float) -> void:
	c.global_position = Game.to_render(p)
	c.look_at(Game.to_render(aim))
	c.fov = fov

func grab(extra := false, hud := false) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img.save_jpg(folder.path_join("a%05d.jpg"%frame),.965)!=OK:
		push_error("Scene capture failed")
		get_tree().quit()
	if extra:
		detail.get_texture().get_image().save_jpg(folder.path_join("b%05d.jpg"%frame),.97)
	if hud:
		get_tree().root.get_texture().get_image().save_jpg(folder.path_join("h%05d.jpg"%frame),.96)
	frame += 1

func run(root, dest: String) -> void:
	if Net.online():
		push_error("Use --write-movie for fixed audio timing")
		get_tree().quit()
		return
	folder = dest
	timeline = FileAccess.open(folder.path_join("frames.txt"),FileAccess.WRITE)
	m = TunnelSwarm.live.m
	boss = root.defences
	for item in Game.get_children():
		if item.get_script()!=null and item.get_script().resource_path.ends_with("/fps_counter.gd"):
			item.visible = false
	if "--spire-seat" in OS.get_cmdline_user_args():
		await _seat(root)
		return
	if not m.chase:
		m._toggle_chase()
	m.cam_hold = true
	# The film camera is not the pilot's gun sight.
	m.weapons.view_cam = null
	cam = m.chase_cam
	cam.far = 9600.
	cam.current = true
	var cap: Dictionary = root.layout.caps[10]
	var gate: Vector3 = root._v(cap.p)
	var n: Vector3 = root._v(cap.n)
	var pod: Vector3 = root._sample_pod
	var shots := [
		["dust",90,Vector3(-550,517,1710),Vector3(-311,408,1470),Vector3(0,221,-54),57.],
		["perimeter",90,Vector3(1208,133,1648),Vector3(1123,70,1565),Vector3(985,-36,1330),62.],
		["drift",102,Vector3(910,-138,1102),Vector3(846,-144,947),Vector3(732,-131,653),64.],
		["intake",104,Vector3(-26,-348,-1829),Vector3(-53,-366,-1910),Vector3(0,-382,-2105),64.],
		["crusher",145,Vector3(-119,-368,-1983),Vector3(-115,-366,-1993),Vector3(-110,-358,-2089),54.],
		["drop",84,Vector3(-1053,-523,-2842),Vector3(-1081,-576,-2930),Vector3(-1025,-735,-3136),65.],
		["nursery",105,Vector3(927,-1143,-1831),Vector3(951,-1135,-1868),Vector3(921,-1055,-2073),67.],
		["pods",83,pod+Vector3(.11,.046,.44),pod+Vector3(-.02,.025,.33),pod,59.],
		["iris",135,gate+n*162.-Vector3.UP*24.,gate+n*82.-Vector3.UP*16.,gate,60.],
		["return",85,Vector3(-344,-1356,-1546),Vector3(-392,-1379,-1542),Vector3(-554,-1412,-1426),72.],
		["crown",115,Vector3(-62,-1868,188),Vector3(29,-1831,91),Vector3(0,-1841,-58),45.]]
	if "--spire-fight-only" in OS.get_cmdline_user_args():
		shots = [shots[-1]]
	var rescue := "--spire-rescue-demo" in OS.get_cmdline_user_args()
	if rescue:
		shots = [shots[2],shots[4],shots[6],shots[8],shots[10]]
		for shot in shots:
			shot[1] = 55
		shots[3][1] = 76
	detail = SubViewport.new()
	detail.size = Vector2i(1920,1080)
	detail.world_3d = get_viewport().world_3d
	detail.render_target_update_mode = SubViewport.UPDATE_DISABLED
	detail.msaa_3d = Viewport.MSAA_2X
	add_child(detail)
	second = Camera3D.new()
	detail.add_child(second)
	second.current = true
	second.near = .25
	second.far = 3200.
	point(cam,shots[0][2],shots[0][4],57.)
	for j in 12:
		await RenderingServer.frame_post_draw
	if "--spire-study" in OS.get_cmdline_user_args():
		# Compare excavated banks to the first growth and the deep relief.
		# Choose views from the navigable centreline, including reverse angles.
		for idx in [7,9,14,21,23,25,27,29,31,35,37,41]:
			var path: Array = root.layout.graph.edges[idx].pts
			var k := int(path.size()*.58)
			var eye: Vector3 = root._v(path[k])+Vector3.UP*29.
			var fwd: Vector3 = root._v(path[k-2]).direction_to(root._v(path[k+2]))
			var trans := fwd.cross(Vector3.UP).normalized()
			stamp("bore %d at %s"%[idx,eye])
			for a in [-1.,-.39,.39,1.]:
				point(cam,eye,eye+trans*a+fwd*(1.15-absf(a)*.83)+Vector3.UP*.15,66.)
				for t in 5:
					await RenderingServer.frame_post_draw
				await grab()
		for eye in [Vector3(-58,-1832,144),Vector3(81,-1962,205),Vector3(-152,-1882,175),Vector3(-314,-1641,390)]:
			point(cam,eye,Vector3(0,-1840,-55) if eye.y==-1832. else Vector3(0,-1905,-80),41. if eye.y==-1832. else 58.)
			for t in 6:
				await RenderingServer.frame_post_draw
			await grab()
		# Verify that the slumped crown never exposes the solid voxel proxy.
		var death_eye := Vector3(94,-1940,211)
		point(cam,death_eye,Vector3(0,-1915,-77),53.)
		var source := START+Vector3.UP*14.
		for j in 600:
			root.ray(source,Vector3(0,-1928,-95),true)
		for j in 4:
			for t in 27:
				await RenderingServer.frame_post_draw
			await grab()
		stamp("shutdown study HP=%d"%boss.hp)
		get_tree().quit()
		return
	var stems: Array[AudioEffectRecord] = []
	for bus in ["MarrowTest","Master"]:
		var r := AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus),r)
		r.set_recording_active(true)
		stems.append(r)
	stamp("begin %s %s"%[get_viewport().size,Engine.get_process_frames()])
	for shot in shots:
		stamp(shot[0])
		cam.near = .023 if shot[0]=="pods" else .36
		var count: int = shot[1]
		for j in count:
			var u := float(j)/float(count-1)
			point(cam,shot[2].lerp(shot[3],u),shot[4],shot[5])
			if shot[0]=="iris" and j==(18 if rescue else 41):
				for h in int(root._gates[10].hp):
					root._gate_round(10)
			await grab()
	detail.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if rescue:
		await _rescue_demo(root)
	else:
		await _duel()
	stamp("end")
	for k in stems.size():
		stems[k].set_recording_active(false)
		var wav := stems[k].get_recording()
		var err := wav.save_to_wav(folder.path_join("hive.wav" if k==0 else "master.wav"))
		stamp("recording %d seconds %.3f status %d"%[k,wav.get_length(),err])
	timeline.close()
	get_tree().quit()
func _duel() -> void:
	var p = Game.player
	p.pos = START
	p.vel = Vector3.ZERO
	p.yaw = 0.
	p.aim_pitch = .2
	p.reset_physics_interpolation()
	boss.attack_in = 1.45
	var first_dead := -1
	var prev := ""
	stamp("combat | terrain %.2f | TSF %.2f"%[Terrain.height(START.x,START.z),START.y])
	for j in 1260:
		var t := j/30.
		var feet: Vector3 = p.pos
		var firing: bool = not boss.dead and t>1.2 and not (t>6.25 and t<9.15) and not (t>16.85 and t<19.5)
		p.auto["fire"] = firing
		p.aim_pitch = .205+.048*sin(t*1.3)
		p.yaw = .045*sin(t*.82)
		var tag := "%s %s"%[boss.arms[0].state,boss.arms[1].state]
		if prev!=tag or j%30==0:
			stamp("%s hp=%d pos=%s attacks=%d hits=%d grabs=%d crushes=%d"%[tag,boss.hp,feet,boss.attacks,boss.slaps,boss.grabs,boss.crushes])
			prev = tag
		if boss.dead and first_dead<0:
			first_dead=j
		if first_dead>=0 and j-first_dead>135:
			break
		# Three-quarter establishing angle. See the full sweep all the way to impact.
		var theta := .152*sin(.46*t)
		var eye := Vector3(249.*sin(theta),-1968.+6.*sin(t*.61),207.*cos(theta))
		var center := Vector3(0,-1911.,-72.)
		var lens := 59.
		if t>9.8 and t<15.8:
			eye = Vector3(69.+24.*sin(t*.67),-1850.,107.)
			center = Vector3(-2,-1834,-54.)
			lens = 48.
		if t>15.8 and t<22.:
			eye = Vector3(-95.+4.*(t-16.),-1956.,187.)
			center = Vector3(13,-1908.,-26.)
			lens = 62.
		if first_dead>=0:
			eye = Vector3(28.+.25*(j-first_dead),-1948.,210.+.32*(j-first_dead))
			center = Vector3(0,-1911.,-77.)
			lens = 54.
		point(cam,eye,center,lens)
		var grab_left := t<12. or t>=23.
		var side := -1. if grab_left else 1.
		var orbit := .68*sin(t*.94)
		var tight := t>5.9 and t<10. or t>15. and t<21. or t>23.
		var scale := 1.43 if tight else 1.78
		var local := Vector3(side*26.*cos(orbit),13.+6.*sin(t*1.5),26.*sin(orbit)+5.)*scale
		var focus := feet+Vector3(0,10.,-2.)
		if t>15. and t<21.:
			local=Vector3(-27.,16.+4.*sin(t),-26.+3.*cos(t))
			focus=feet+Vector3(0,10.,0)
		if t>10. and t<14.6:
			local=Vector3(23.,19.,39.)
			focus=feet+Vector3(0.,25.,-45.)
		if first_dead>=0:
			local=Vector3(-13,14.+.085*(j-first_dead),39.+.31*(j-first_dead))
			focus=feet+Vector3(0,68.,-192.)
		point(second,feet+local,focus,52. if tight else 59.)
		await grab(true,true)
	p.auto.erase("fire")

func _set_mark(root, who, x: float, z: float) -> void:
	var mark := Vector3(x,-1943,z)
	mark.y = root.floor_at(mark)
	who.pos = mark
	who.vel = Vector3.ZERO
	who.yaw = 0.
	if who is Wingman:
		who.story_park = true
		who.park_drive = {"at":mark,"yaw":0.}
		who.position = mark
		who.agl = 0.
	who.reset_physics_interpolation()

# Offline blocking only. All impacts, input, bullets, escapes and lighting
# are handled by the mission. Camera two records the victim up close.
func _rescue_demo(root) -> void:
	var p = Game.player
	p.invuln_downs = true
	boss.attack_in = 150.
	for take in 4:
		_set_mark(root,p,0.,130.)
		for k in Game.wing.size():
			_set_mark(root,Game.wing[k],350.+40.*k,243.)
		if take==0:
			_set_mark(root,Game.wing[0],23.,124.)
			_set_mark(root,Game.wing[1],-22.,133.)
		if take==2:
			_set_mark(root,Game.wing[0],28.,113.)
		var who = Game.wing[0] if take==2 else p
		var arm: Dictionary = boss.arms[take%2]
		var prev := ""
		var duration: int = [138,248,218,208][take]
		for j in duration:
			var t := j/30.
			if j==12:
				boss._prepare(arm,who,take!=0)
			var hit: bool = take==2 and j>=142 and j<=175
			p.auto["fire"] = hit
			p.aim_pitch = .21
			p.yaw = 0.
			p.auto["d"] = (1. if (j-124)%22<11 else -1.) if take==3 and j>=124 and arm.state=="grip" else 0.
			var feet: Vector3 = who.pos
			var seq := "%d %s"%[take,arm.state]
			if seq!=prev or j%15==0:
				stamp("%s j=%d pos=%s hp=%d slaps=%d grabs=%d breaches=%d escape=%s reason=%s"%[seq,j,feet,boss.hp,boss.slaps,boss.grabs,boss.crushes,arm.get("escape",0),arm.get("saved","")])
				prev = seq
			var eye := Vector3(-32.+6.*t,-1969.+3.*sin(t),208.-1.8*t)
			var focus := Vector3(0,-1912.,-67.)
			var lens := 58.
			if take==2:
				eye = Vector3(71.-t*4.,-1963.,182.)
				focus = Vector3(3,-1931,-24)
				lens = 57.
			if take==1:
				eye.x = 32.+t*4.
			if take==3:
				eye = Vector3(-30.+4.*t,-1976.,183.)
				lens = 65.
			point(cam,eye,focus,lens)
			var theta := .95+.23*(t-4.)
			var offset := Vector3(29.*cos(theta),12.+3.*cos(t),-29.*sin(theta))
			var aim := feet+Vector3.UP*10.
			var field := 51.
			if take==0:
				offset = Vector3(13.,14.+3.*t,48.)
				aim = feet+Vector3(-1.,8.,0.)
				field = 58.
			if take==2:
				offset = Vector3(-33.*cos(theta),13.+3.*cos(t),32.*sin(theta))
				aim = feet+Vector3(-4.,10.,0.)
			if take==3:
				offset = Vector3(-33.+t,15.+4.*cos(t),-10.+t*4.)
				field = 57.
			point(second,feet+offset,aim,field)
			await grab(true,true)
	p.auto.erase("d")
	p.auto.erase("fire")

func _seat(root) -> void:
	var study := "--seat-study" in OS.get_cmdline_user_args()
	var fatal := "--spire-fatal" in OS.get_cmdline_user_args()
	if m.chase:
		m._toggle_chase()
	for nd in get_tree().root.find_children("*","Label",true,false):
		if nd.text.begins_with("DEBUG SCENE:"):
			nd.visible = false
	stamp("canopy %s"%is_instance_valid(boss.canopy))
	boss.attack_in = 120.
	var p = Game.player
	_set_mark(root,p,0.,130.)
	for k in Game.wing.size():
		_set_mark(root,Game.wing[k],420.+k*35.,307.)
	p.yaw_target = 0.
	p.aim_pitch = .24
	m.sensor_cam.current = true
	for j in 32:
		await RenderingServer.frame_post_draw
	var stems: Array[AudioEffectRecord] = []
	if not study:
		for bus in ["MarrowTest","Master"]:
			var r := AudioEffectRecord.new()
			AudioServer.add_bus_effect(AudioServer.get_bus_index(bus),r)
			r.set_recording_active(true)
			stems.append(r)
	stamp("seat %s cockpit %s near %.2f fov %.2f"%[get_tree().root.size,m.cockpit.lore,m.sensor_cam.near,m.sensor_cam.fov])
	# Offline only. Stage a weakened torso so the normal final blow kills.
	if fatal:
		p.invuln = false
		p.parts["torso"] = 23.
	for take in (1 if study or fatal else 2):
		var arm: Dictionary = boss.arms[take]
		var prev := ""
		for j in (466 if fatal else 286):
			if j==26:
				boss._prepare(arm,p,true)
			p.aim_pitch = .24+.032*sin(frame*.071)
			p.auto["d"] = (1. if (j-143)%20<10 else -1.) if take==1 and j>=143 and arm.state=="grip" else 0.
			if fatal and j%15==0:
				stamp("torso=%s alive=%s sequence=%s clock=%.2f cause=%s"%[p.parts.torso,p.alive,m.last_resort.crush_kind,CockpitDeath.inst.t,p.cause])
			if prev!=arm.state or j%15==0:
				stamp("%s t=%.2f escape=%s result=%s hits=%s eye=%s"%[arm.state,arm.t,arm.get("escape",0),arm.get("saved",""),boss.crushes,m.sensor_cam.global_position+Game.origin])
				prev = arm.state
			await RenderingServer.frame_post_draw
			if not study or j%8==0:
				get_tree().root.get_texture().get_image().save_jpg(folder.path_join("c%05d.jpg"%frame),.976)
			frame+=1
	p.auto.erase("d")
	if fatal:
		stamp("fatal %s"%("PASS" if not p.alive and p.cause==DeathCause.LABEL["spire_breach"] and boss.crushes==1 else "FAIL"))
	for k in stems.size():
		stems[k].set_recording_active(false)
		var wav := stems[k].get_recording()
		var err := wav.save_to_wav(folder.path_join("hive.wav" if k==0 else "master.wav"))
		stamp("recording %d seconds %.3f status %d"%[k,wav.get_length(),err])
	timeline.close()
	get_tree().quit()
