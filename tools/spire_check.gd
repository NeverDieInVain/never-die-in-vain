extends Node
## Load through the actual game autoloads. Check every entry point and replay
## eight separated machines' collision, floor and firing queries each tick.
func _ready() -> void:
	var root := get_parent() as VoxelTunnels
	var zone: Dictionary = Terrain.zone_data
	await get_tree().create_timer(1.8).timeout
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--spire-reel=") and not Net.online() and "--spire-audio-test" in OS.get_cmdline_user_args():
			var recorder = load("res://tools/spire_reel.gd").new()
			add_child(recorder)
			await recorder.run(root,arg.trim_prefix("--spire-reel="))
			return
	if "--spire-audio-test" in OS.get_cmdline_user_args():
		await _encounter(root)
		return
	if "--spire-wing-test" in OS.get_cmdline_user_args() and not Net.online() and not Game.wing.is_empty():
		await _wing_check(root)
		return
	if DebugScenes.current=="hive_spire_solo" and "--spire-dodge-test" in OS.get_cmdline_user_args() and not Net.online():
		await _escape_check(root)
		return
	if DebugScenes.current=="hive_spire_solo":
		await _solo_check(root,zone)
		return
	var errors := 0
	# Check the full base, trunk and crown as well as every independent cut.
	for height in range(16,490,8):
		for x in range(-96,97,16):
			for z in range(-96,97,16):
				if x*x+z*z <= 96*96 and root.sdf(Vector3(x,height,z)) >= 0.:
					errors += 1
					print("OPEN SPIRE ",Vector3(x,height,z))
	for id in ["vox_start","west_mouth","east_cut","west_cut"]:
		var lip: Dictionary = zone.waypoints[id]
		var feet := Vector3(lip.x,lip.y,lip.z)
		var sky := feet + Vector3.UP * 315.
		var radial := Vector2(feet.x,feet.z).length()
		print("SPIRE MOUTH ",id," centre radius ",radial)
		if radial<1000. or radial>2000. or root.ray(feet+Vector3.UP*8.,sky).is_finite():
			errors += 1
			print("BLOCKED MOUTH ", id)
	print("SPIRE VOLUME solid centre and four perimeter openings, errors ",errors)
	for name_ in ["spire_rim","spire_nursery","vox_core","spire_solo"]:
		var wp: Dictionary = zone.waypoints[name_]
		for off in root.get_script().get_script_constant_map()["FILES"]:
			var p := Vector3(wp.x,wp.y,wp.z) + Basis(Vector3.UP,deg_to_rad(wp.yaw))*Vector3(off.x,0,off.y)
			p.y = root.floor_at(p+Vector3.UP*45.)
			var push := root.collide(p,6.,18.)
			if push.length() > .65 or not root.is_free(p+Vector3.UP*12.) or absf(p.y-float(wp.y))>48.:
				errors += 1
				print("BAD SPAWN ", name_, " ", p, " ", push)
	for mouth in root.layout.surface_burrows:
		var face := root._v(mouth.p)
		var inside := root._v(mouth.q)
		for j in 21:
			var x := inside.lerp(face,j/20.)
			if root.sdf(x)<2.:
				print("DEN OBSTRUCTION ",x," sdf ",root.sdf(x))
				errors += 1
		if not root.ray(inside+Vector3.UP*6.,inside+Vector3.UP*215.).is_finite():
			print("DEN ROOF MISSING ",inside)
			errors += 1
	print("SPIRE DENS ",root.layout.surface_burrows.size()," interiors checked, errors ",errors)
	var seals := root._caps.duplicate()
	for cp in seals:
		var c: Vector3 = cp.p
		var n: Vector3 = cp.n
		for h in [-18.,0.,35.]:
			var at: Vector3 = c+Vector3.UP*h
			if root.sdf(at) < 8.:
				continue
			if not root.ray(at+n*30.,at-n*30.).is_finite() or root.collide(at+n*5.-Vector3.UP*9.,6.,18.).dot(n) < 8.:
				errors += 1
				print("SPIRE LEAK gate ",cp.gate," height ",h)
	print("SPIRE SEALERS ",seals.size()," closed checked, ",errors," errors")
	var pts := PackedVector3Array()
	for edge in root.layout.graph.edges:
		for a in edge.pts:
			pts.append(root._v(a))
	var us := PackedInt64Array()
	var hits := 0
	for tick in 1200:
		var t := Time.get_ticks_usec()
		for i in 8:
			var p := pts[(i*137+tick)%pts.size()]
			p.y = root.floor_at(p+Vector3.UP*2.)
			p += root.collide(p,6.,18.)
			p.y += 12.
			if root.ray(p,p+Vector3(81,12,-125)).is_finite():
				hits += 1
		us.append(Time.get_ticks_usec()-t)
	us.sort()
	print("SPIRE TEST ", "PASS" if errors==0 else "FAIL"," 32 slots, ",errors," failures. 8 x floor/collide/ray usec median ",us[600]," p95 ",us[1140]," hits ",hits)
	var sw := TunnelSwarm.live
	if sw != null and sw.alive_in()>0:
		# Seven receivers near a host, using the live encoder, without sending.
		# Keep packet construction separate from the frame-by-frame movement test.
		var uses := PackedInt64Array()
		var bytes := 0
		for k in 32:
			var t := Time.get_ticks_usec()
			for seat in range(1,8):
				var a := TAU * seat / 7.
				var p: Vector3 = Game.player.pos + Vector3(cos(a),0,sin(a))*31.
				for packet in sw.snapshot_packets(p):
					bytes += packet.size()
			uses.append(Time.get_ticks_usec()-t)
		uses.sort()
		print("SPIRE PACKETS ",sw.alive_in()," alive, 7 receivers, median ",uses[16]," usec, ",bytes/32," bytes per update")
	if DisplayServer.get_name() == "headless":
		return
	var camera := Camera3D.new()
	camera.fov = 67.
	camera.far = 7000.
	add_child(camera)
	var output := "res://deliverables/hive_spire"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var ingress: Dictionary = root.layout.caps[2]
	var c0 := root._v(ingress.p)
	var front := root._v(ingress.n)
	var inner: Dictionary = root.layout.caps[10]
	var c1 := root._v(inner.p)
	var inner_front := root._v(inner.n)
	var pod: Vector3 = root.get("_sample_pod")
	var den: Dictionary = root.layout.surface_burrows[0]
	var p0 := root._v(den.p)
	var axis := (p0-root._v(den.q)).normalized()
	var side := axis.cross(Vector3.UP)
	var requested := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--spire-film="):
			await _film(camera,arg.trim_prefix("--spire-film="),c1,inner_front,pod)
		if arg.begins_with("--spire-shot="):
			requested = arg.trim_prefix("--spire-shot=")
	print("SPIRE SAMPLE POD ",pod)
	for shot in [
		["skyline", Vector3(-550,517,1710), Vector3(0,215,-64)],
		["approach", Vector3(15,65,1510), Vector3(0,153,0)],
		["rim", Vector3(514,696,807), Vector3(0,148,0)],
		["perimeter", Vector3(1318,553,1856), Vector3(620,-35,876)],
		["breach", Vector3(1208,133,1648), Vector3(985,-36,1330)],
		["outcrop",Vector3(462,111,1030),Vector3(695,68,737)],
		["burrow",p0+axis*141.+side*28.+Vector3.UP*29.,p0+Vector3.UP*16.],
		["emergence",p0+axis*73.+side*19.+Vector3.UP*11.,p0+Vector3.UP*5.],
		["solo_start",Vector3(910,-146,1102),Vector3(812,-158,873)],
		["floor",c0+front*182.-Vector3.UP*37.,c0-Vector3.UP*44.],
		["sealer", c0+front*132.,c0],
		["inner_seal", c1+inner_front*142.-Vector3.UP*28.,c1],
		["breached", c0+front*132.,c0],
		["fork", Vector3(0,-144,-553), Vector3(-117,-180,-729)],
		["factory", Vector3(-46,-352,-1834), Vector3(-18,-388,-2113)],
		["intake",Vector3(-116,-388,-2020),Vector3(-112,-365,-2120)],
		["vat",Vector3(213,-379,-1958),Vector3(278,-378,-2014)],
		["drop",Vector3(-1068,-528,-2930),Vector3(-1033,-713,-3100)],
		["nursery", Vector3(927,-1143,-1831), Vector3(921,-1055,-2073)],
		["brain_pods",pod+Vector3(.08,.03,.48),pod],
		["heart",Vector3(-132,-1938,304),Vector3(0,-1858,-95)],
		["superior", Vector3(-49,-1899,163), Vector3(0,-1875,-77)]]:
		if requested=="waste":
			if shot[0] not in ["skyline","rim","perimeter","approach","breach","outcrop","burrow","emergence"]:
				continue
		elif (requested!="" and shot[0]!=requested) or (requested=="" and shot[0]=="skyline"):
			continue
		if shot[0]=="breached" and not seals.is_empty():
			for cp in seals:
				var c: Vector3 = cp.p
				var n: Vector3 = cp.n
				for hit in int(root.layout.gates[cp.gate].hp):
					root._gate_round(cp.gate)
				if root.ray(c+n*9.,c-n*9.).is_finite() or root.shut_gate_near(c,5.) >= 0:
					errors += 1
					print("STILL CLOSED ",cp.gate)
			await get_tree().create_timer(1.5).timeout
			print("SPIRE OPENED ",seals.size()," seals, ",errors," errors")
		if shot[0]=="burrow" and "--spire-surface-test" in OS.get_cmdline_user_args():
			var pos := p0+axis*108.
			pos.y = root.floor_at(pos+Vector3.UP*15.)
			Game.player.pos = pos
			Game.player.vel = Vector3.ZERO
			await get_tree().create_timer(1.).timeout
		if shot[0]=="emergence" and "--spire-surface-test" in OS.get_cmdline_user_args():
			await get_tree().create_timer(1.6).timeout
			print("SPIRE RAID ",root.get("_raid_count")," / near mouth ",sw.near(p0,136.))
		camera.near = .025 if shot[0]=="brain_pods" else .32
		camera.current = true
		camera.global_position = Game.to_render(shot[1])
		camera.look_at(Game.to_render(shot[2]))
		await get_tree().create_timer(.3).timeout
		var samples := PackedInt64Array()
		var now := Time.get_ticks_usec()
		for i in 18:
			await RenderingServer.frame_post_draw
			var t := Time.get_ticks_usec()
			samples.append(t-now)
			now = t
		samples.sort()
		print("SPIRE PERF ",shot[0]," median us ",samples[9]," primitives ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var img := get_viewport().get_texture().get_image()
		var path := output.path_join(shot[0]+".png")
		var status := img.save_png(path)
		if status!=OK:
			await get_tree().create_timer(.6).timeout
			if img.save_png(path)!=OK:
				push_error("SPIRE SHOT failed to write "+path)
				continue
		print("SPIRE SHOT ",shot[0]," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	camera.queue_free()
	# Run last so the closed-gate renders can also be checked in this run.
	if "--spire-paths" in OS.get_cmdline_user_args():
		root.voxel_test()

# Offline only. The two jumps test the encounter triggers and completion
# state independently of the all-pairs floor and path test above.
func _solo_check(root: VoxelTunnels, zone: Dictionary) -> void:
	var sw := TunnelSwarm.live
	var start: Dictionary = zone.waypoints.spire_solo
	var here := Vector3(start.x,start.y,start.z)
	var errors := 0
	if not Game.wing.is_empty() or not root.get("_solo") or not root.get("_burrows").is_empty():
		errors += 1
	if Game.player.pos.distance_to(here)>8. or not root.ray(here+Vector3.UP*18.,here+Vector3.UP*450.).is_finite():
		errors += 1
	if sw == null or sw.director == null:
		print("SPIRE SOLO FAIL missing director")
		return
	print("SPIRE SOLO launch ",Game.player.pos," wing ",Game.wing.size()," marker ",sw.m.hud.marker_label," pool and waves ",sw.n)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://deliverables/hive_spire/solo_cockpit.png")
	for id in ["spire_fork","vox_core"]:
		var wp: Dictionary = zone.waypoints[id]
		Game.player.pos = Vector3(wp.x,wp.y,wp.z)
		Game.player.vel = Vector3.ZERO
		await get_tree().create_timer(7. if id=="spire_fork" else 1.5).timeout
		print("SPIRE SOLO ",id," active ",sw.alive_in()," marker ",sw.m.hud.marker_label)
		if id=="spire_fork" and (sw.alive_in()<1 or root.get("_at_core")):
			errors += 1
		if id=="vox_core" and not root.get("_at_core"):
			errors += 1
	var boss = root.defences
	if root.get("_finished") or boss.hp != 12000:
		errors += 1
	var eye := Vector3(0,-1976,350)
	var at := Vector3(0,-1928,-95)
	for j in 599:
		root.ray(eye,at,true)
	if boss.hp != 20 or boss.dead:
		errors += 1
	root.ray(eye,at,true)
	await get_tree().create_timer(.45).timeout
	if not boss.dead or not root.get("_finished") or sw.m.hud.marker_label!="HIVE SILENCED":
		errors += 1
	print("SPIRE SOLO KILL ",boss.hp," ",sw.m.hud.marker_label)
	print("SPIRE SOLO ", "PASS" if errors==0 else "FAIL"," errors ",errors)
# Optional offline camera track. Capture the actual rendered frames before
# opening any gates for the path test. Select --fixed-fps 24 for the reel.
func _film(camera: Camera3D, folder: String, gate: Vector3, facing: Vector3, pod: Vector3) -> void:
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		push_error("Cannot create the requested capture folder")
		return
	var frame := 0
	var track := [
		["rim",2.5,Vector3(514,696,807),Vector3(636,560,744),Vector3(0,148,0),60.],
		["cut",2.5,Vector3(1208,133,1648),Vector3(1123,70,1565),Vector3(985,-36,1330),62.],
		["drift",2.5,Vector3(910,-138,1102),Vector3(846,-144,947),Vector3(732,-131,653),64.],
		["works",4.5,Vector3(-26,-348,-1829),Vector3(-53,-366,-1910),Vector3(0,-382,-2105),64.],
		["feed",5.,Vector3(-80,-377,-1956),Vector3(-84,-383,-2003),Vector3(-112,-377,-2070),60.],
		["bite",5.,Vector3(-119,-368,-1983),Vector3(-115,-366,-1993),Vector3(-110,-358,-2089),54.],
		["vat",2.5,Vector3(208,-382,-1956),Vector3(222,-377,-1952),Vector3(280,-378,-2014),67.],
		["narrows",2.,Vector3(-1053,-523,-2842),Vector3(-1081,-576,-2930),Vector3(-1025,-735,-3136),65.],
		["nursery",4.,Vector3(927,-1143,-1831),Vector3(951,-1135,-1868),Vector3(921,-1055,-2073),67.],
		["pods",2.,pod+Vector3(.11,.046,.44),pod+Vector3(-.02,.025,.33),pod,59.],
		["seal",5.,gate+facing*162.-Vector3.UP*24.,gate+facing*145.-Vector3.UP*24.,gate,60.],
		["return",3.,Vector3(-344,-1356,-1546),Vector3(-392,-1379,-1542),Vector3(-554,-1412,-1426),72.],
		["core",4.,Vector3(-83,-1934,215),Vector3(-35,-1904,121),Vector3(0,-1879,-69),53.]]
	for cut in track:
		camera.current=true
		camera.near=.023 if cut[0]=="pods" else .36
		camera.fov=cut[5]
		var count:=int(cut[1]*24.)
		print("SPIRE FILM ",cut[0]," ",frame," ",count)
		for i in range(-9,count):
			camera.global_position=Game.to_render(cut[2].lerp(cut[3],maxf(0.,float(i)/(count-1))))
			camera.look_at(Game.to_render(cut[4]))
			await RenderingServer.frame_post_draw
			if i<0:
				continue
			var img:=get_viewport().get_texture().get_image()
			if img.save_jpg(folder.path_join("%05d.jpg"%frame),.96)!=OK:
				push_error("Frame capture interrupted")
				return
			frame+=1
	# Check all four sightlines to the first turn after the camera tour.
	for key in ["vox_start","west_mouth","east_cut","west_cut"]:
		var wp: Dictionary = Terrain.zone_data.waypoints[key]
		var lip := Vector3(wp.x,wp.y,wp.z)
		var outward := Vector3(lip.x,0.,lip.z).normalized()
		camera.fov=64.
		camera.global_position=Game.to_render(lip+outward*134.+Vector3.UP*96.)
		camera.look_at(Game.to_render(lip-outward*164.-Vector3.UP*47.))
		await get_tree().create_timer(.45).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(folder.path_join(key+".jpg"),.95)
	print("SPIRE FILM done ",frame)

# Offline, through the live player, World bus, defences, voxel field and HUD.
func _encounter(root) -> void:
	var out := "res://deliverables/hive_spire/"
	var bus := AudioServer.get_bus_index("MarrowTest")
	if bus<0:
		push_error("Missing Black Marrow audit bus")
		return
	var rec := AudioEffectRecord.new()
	AudioServer.add_bus_effect(bus,rec)
	var cockpit := get_viewport().get_camera_3d()
	var camera := Camera3D.new()
	camera.far = 9800.
	camera.fov = 68.
	add_child(camera)
	camera.current = true
	camera.global_position = Game.to_render(Vector3(-550,517,1710))
	camera.look_at(Game.to_render(Vector3(0,215,-64)))
	await get_tree().create_timer(.9).timeout
	await _still(out+"skyline.png")
	rec.set_recording_active(true)
	var cap: Dictionary = root.layout.caps[10]
	var pos: Vector3 = root._v(cap.p)
	var front: Vector3 = root._v(cap.n)
	for shot in [
		[Vector3(910,-136,1102),Vector3(822,-161,975),4.9],
		[Vector3(-116,-388,-2020),Vector3(-112,-365,-2120),6.3],
		[pos+front*100.,pos,4.4],
		[Vector3(927,-1143,-1831),Vector3(921,-1055,-2073),3.6]]:
		camera.current = true
		camera.global_position = Game.to_render(shot[0])
		camera.look_at(Game.to_render(shot[1]))
		await get_tree().create_timer(.8).timeout
		if shot[1]==pos:
			for n in int(root._gates[10].hp):
				root._gate_round(10)
		print("SPIRE AUDIO ",shot[0]," press ",root._sound.running," bus ",AudioServer.get_bus_peak_volume_left_db(bus,0))
		await get_tree().create_timer(shot[2]-.8).timeout
	var player = Game.player
	var boss = root.defences
	var start := Vector3(0,-1990.96,350)
	player.pos = start
	player.vel = Vector3.ZERO
	cockpit.current = true
	camera.queue_free()
	player.reset_physics_interpolation()
	var eye := start+Vector3.UP*14.
	var at := Vector3(0,-1928,-95)
	var old_hp: int = boss.hp
	var surface: Vector3 = root.ray(eye,at,false)
	var guarded: bool = boss.hp==old_hp
	for j in 160:
		root.ray(eye,at,true)
	print("SPIRE CORE ",surface," hp ",boss.hp," probes safe ",guarded," arms ",boss.arms.size()," clear ",boss._clear(eye))
	await get_tree().create_timer(1.).timeout
	await _still(out+"superior_combat.png")
	for i in 42:
		await get_tree().create_timer(.18).timeout
		if i==13:
			await _still(out+"superior_charge.png")
		if boss.grabs>0 and boss.arms[1].state=="grip" and boss.arms[1].t>.74:
			await _still(out+"superior_crush.png")
	print("SPIRE ATTACKS ",boss.attacks," slap ",boss.slaps," grab ",boss.grabs," pos ",player.pos," hp ",boss.hp)
	for j in 605:
		root.ray(eye,at,true)
	await get_tree().create_timer(2.65).timeout
	print("SPIRE ENCOUNTER ", "PASS" if guarded and boss.dead and boss.arms.size()==2 and boss.slaps>0 and boss.grabs>0 and root._finished else "FAIL"," dead ",boss.dead," HP ",boss.hp," finished ",root._finished)
	rec.set_recording_active(false)
	var wav := rec.get_recording()
	var err := wav.save_to_wav(ProjectSettings.globalize_path(out+"Black_Marrow_live.wav"))
	print("SPIRE WAV ",wav.get_length()," save ",err)
	get_tree().quit()

func _still(file: String) -> void:
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var view := get_viewport() if file.ends_with("skyline.png") else get_tree().root
		view.get_texture().get_image().save_png(file)

# Offline regression. Move the target after lock, then break a live tether
# before it tightens. Keep the normal pilot physics and attack clock.
func _wing_check(root: VoxelTunnels) -> void:
	var boss = root.defences
	boss.attack_in = 100.
	var p = Game.player
	var stage = preload("res://tools/spire_reel.gd").new()
	add_child(stage)
	stage._set_mark(root,p,0.,130.)
	for i in Game.wing.size():
		stage._set_mark(root,Game.wing[i],(i-1)*21.,210.)
		# A parked movie extra doesn't run Wingman._shoot or cycle its gun.
		Game.wing[i].story_park = false
		Game.wing[i].story_post = Game.wing[i].pos
	var arm: Dictionary = boss.arms[0]
	boss._prepare(arm,p,true)
	for i in 570:
		await get_tree().physics_frame
		if arm.state=="rest":
			break
	print("SPIRE WING ", "PASS" if arm.saved=="wing" and boss.crushes==0 else "FAIL"," reason ",arm.saved," strength ",arm.escape)
	for i in Game.wing.size():
		stage._set_mark(root,Game.wing[i],300.+i*40.,215.)
	var sword = Game.sword
	if sword!=null:
		sword.draw()
	boss._prepare(arm,p,true)
	var ticks := 0
	for i in 570:
		await get_tree().physics_frame
		if arm.state=="grip":
			ticks+=1
			if ticks in [24,93] and sword!=null:
				sword._slash()
		if arm.state=="rest":
			break
	print("SPIRE SWORD ", "PASS" if arm.saved=="blade" else "FAIL"," reason ",arm.saved," strength ",arm.escape," active ",sword!=null)
	var prior: int = boss.crushes
	boss._prepare(arm,p,true)
	for i in 390:
		await get_tree().physics_frame
		if arm.state=="grip" and arm.t>1.:
			boss._damage(600)
			break
	await get_tree().create_timer(3.5).timeout
	print("SPIRE INTERRUPT DEATH ","PASS" if boss.dead and not arm.filaments.visible and root._finished and prior==boss.crushes and boss.grabs==3 else "FAIL"," count ",boss.crushes)
	get_tree().quit()

func _escape_check(root: VoxelTunnels) -> void:
	var boss = root.defences
	var pilot = Game.player
	var start := Vector3(0,-1990.96,350)
	var failures := 0
	boss.attack_in = 60.
	for case_id in 3:
		var arm: Dictionary = boss.arms[case_id%2]
		pilot.pos = start
		pilot.vel = Vector3.ZERO
		pilot.reset_physics_interpolation()
		boss._prepare(arm,pilot,case_id!=0)
		var moved := false
		for n in 450:
			await get_tree().physics_frame
			if not moved and ((case_id<2 and arm.state=="strike") or (case_id==2 and arm.state=="grip" and arm.t>.35)):
				pilot.pos = start+Vector3.BACK*97.
				pilot.vel = Vector3.ZERO
				pilot.reset_physics_interpolation()
				moved = true
			if arm.state=="rest":
				break
		if not moved or arm.state!="rest" or boss.slaps!=0 or boss.grabs!=int(case_id==2) or boss.crushes!=0:
			failures += 1
		print("SPIRE EVADE case ",case_id," moved ",moved," state ",arm.state," grabs ",boss.grabs," crushes ",boss.crushes)
	var guard := preload("res://scripts/net_guard.gd")
	var event := Vector3(boss.STRUGGLE,1,7)
	if guard.fx_slot("hv",event,Vector3.RIGHT)!=7 or not guard.guest_fx_ok("hv",event,Vector3.RIGHT,true,false) or guard.guest_fx_ok("hv",event,Vector3.RIGHT,false,false):
		failures+=1
	for mode in ["strafe","blade","cover","hold"]:
		var arm: Dictionary = boss.arms[0]
		pilot.pos = start
		pilot.vel = Vector3.ZERO
		pilot.reset_physics_interpolation()
		boss._prepare(arm,pilot,true)
		var before: int = boss.crushes
		var ticks := 0
		for n in 620:
			await get_tree().physics_frame
			if arm.state=="grip":
				ticks += 1
				match mode:
					"strafe": pilot.auto["d"] = 1. if ticks%24<12 else -1.
					"blade":
						if ticks in [20,62]:
							boss._resist(arm,2)
					"cover":
						boss._assist(pilot.slot,8)
						if ticks==72:
							boss._assist(9,8)
					"hold": pilot.auto["d"] = 1.  # Continuous pressure is not a reversal.
			if arm.state=="rest":
				break
		pilot.auto.erase("d")
		if arm.state!="rest" or boss.crushes-before!=int(mode=="hold") or (mode!="hold" and arm.saved!=mode):
			failures+=1
		print("SPIRE BREAK ",mode," outcome ",arm.saved," ticks ",ticks," crushes ",boss.crushes-before)
	if "--spire-fatal-test" in OS.get_cmdline_user_args() and not Game.death_scenes:
		pilot.invuln = false
		pilot.parts.torso = 100.
		boss._hurt(pilot,"torso",boss.CRUSH,"spire_breach")
		if not pilot.alive or pilot.parts.torso>=100. or Game.last_resort.crushing():
			failures+=1
		pilot.parts.torso = 1.
		boss._hurt(pilot,"torso",boss.CRUSH,"spire_breach")
		if pilot.alive or Game.last_resort.crushing() or pilot.cause!=DeathCause.LABEL["spire_breach"]:
			failures+=1
		print("SPIRE FATAL OFF alive=",pilot.alive," cause=",pilot.cause," errors=",failures)
	print("SPIRE EVADE ", "PASS" if failures==0 else "FAIL"," errors ",failures)
	get_tree().quit()
