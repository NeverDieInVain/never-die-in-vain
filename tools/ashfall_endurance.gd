extends SceneTree
## Full Ashfall Watch Battle regression. Use an isolated profile as in
## docs/custom_missions.md. With NDIV_CUSTOM_TEST and APPDATA pointing at the
## test directory, run Godot with --headless --fixed-fps 15 --audio-driver Dummy
## --log-file <test directory>/game.log --script res://tools/ashfall_endurance.gd
## -- --auto --no-mods --radiolog. Append --fort-targets for a short strike test.
## No seeking or time scaling. Four 60 Hz physics steps per rendered frame.
## report.json records samples every 30 s and each refill's formation bounds.
var out = OS.get_environment("NDIV_CUSTOM_TEST")
var src = "res://data/ndiv_ashfall_last_watch.json"
var failures = []
var samples = []
var stages = []
var seen = {}
var last_time = 0
var worst = 0
var resource_peak = 0.0

func _initialize():
	if DisplayServer.get_name()!="headless" or not out.is_absolute_path() or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(out.simplify_path()):
		quit(1)
		return
	run.call_deferred()

func check(ok,why):
	if not ok and not why in failures:
		print("FAIL ",why)
		failures.append(why)

func run():
	root.get_node("Pilots")._slots_test=true
	var r=load("res://scripts/custom_missions/plan.gd").new()
	if not r.read(src):
		print("FAIL plan ",r.error)
		quit(1)
		return
	var snap={"plan":r.plan,"catalogue":r.catalogue,"fly":false}
	root.get_node("Game").set_meta("custom_battle",snap)
	print("PLAN ",r.plan.title," sha256 ",FileAccess.get_sha256(src))
	change_scene_to_file("res://custom_mission.tscn")
	await scene_changed
	while not current_scene or current_scene.get("director")==null or not current_scene.director.running:
		await process_frame
	var b=current_scene.director
	if "--fort-targets" in OS.get_cmdline_user_args():
		await _test_targets(b)
		return
	var start=Time.get_ticks_msec()
	last_time=start
	var last_tick=-1
	print("BEGIN watch ",b.tick," hz=",b.hz," max=",b.swarm.max_active)
	check(b.hz==60 and b.owner_slot==0,"Full spectator 60 Hz")
	while b.status=="running" and b.tick<1801*b.hz:
		await physics_frame
		if b.tick==last_tick: continue
		check(b.tick==last_tick+1, "Skipped physics step")
		last_tick=b.tick
		if (b.tick-1)%b.hz!=0: continue
		var elapsed=int(b.tick/b.hz)
		var now=Time.get_ticks_msec()
		worst=maxi(worst,now-last_time)
		last_time=now
		var live=0
		for g in b.groups.values():
			if g.kind!="herd" or not g.active: continue
			live+=b.count(g)
			if seen.get(g.id,0)==g.get("waves",1): continue
			seen[g.id]=g.get("waves",1)
			var n=0
			var lo=Vector3.INF
			var hi=-Vector3.INF
			for c in g.blob.creatures:
				if not b.swarm.balive(c) or b.swarm.bdet(c): continue
				var p=b.swarm.boff(c)
				n+=1
				lo=lo.min(p)
				hi=hi.max(p)
			var size=hi-lo if n>0 else Vector3.ZERO
			stages.append({"s":elapsed,"id":g.id,"count":n,"width":roundi(size.x),"depth":roundi(size.z)})
		check(live<=int(r.plan.beta_cap),"Global live cap")
		check(b.swarm_stats.peak_active<=200,"Active cap")
		check(b.supply.drops.size()==2*mini(5,elapsed/300),"Supply cadence")
		if elapsed%30==0:
			var t=b.statistics()
			var mem=roundi(OS.get_static_memory_usage()/1048576.)
			resource_peak=max(resource_peak,mem)
			var row={"sec":elapsed,"alive":live,"mass":b.swarm_stats.mass,"active":b.swarm_stats.active,"peak_active":b.swarm_stats.peak_active,"raven":b.count(b.groups.raven),"lark":b.count(b.groups.lark),"deployed":t.enemies,"rockets":b.supply.drops.size(),"mb":mem,"wall_s":roundi((now-start)*.001)}
			samples.append(row)
			print("HOLD ",row)
	var end=Time.get_ticks_msec()
	var report=b.statistics()
	report.merge({"sha256":FileAccess.get_sha256(src),"status":b.status,"tick":b.tick,"hz":b.hz,"wall_s":(end-start)*.001,"peak_mb":resource_peak,"worst_sim_second_ms":worst,"events":b.fired,"results":b.results,"peak":b.swarm_stats.peak_alive,"peak_mass":b.swarm_stats.peak_mass,"peak_active":b.swarm_stats.peak_active,"herds":{},"rockets":b.supply.drops.size(),"landings":[],"raven":b.count(b.groups.raven),"lark":b.count(b.groups.lark),"tanks":b.count(b.groups.relief) if b.groups.relief.active else 0,"lasers":b.groups.north.laser_deployed,"forts":b.groups.north.fort_deployed,"samples":samples,"formation_spans":stages,"calls":[]})
	for g in b.groups.values():
		if g.kind=="herd":
			report.herds[g.id]={"active":g.active,"deployed":g.get("deployed",0),"deferred":g.get("deferred_refills",0),"waves":g.get("waves",0)}
	for d in b.supply.drops:
		report.landings.append([d.fire_t,d.state,d.pos.x,d.pos.z])
	check(b.status=="passed" and b.tick==108000 and b.fired.get("ground_relief")==108000 and report.tanks==12,"Relief at 30 minutes")
	check(report.rockets==10 and report.lasers>0 and report.forts>0,"Supply, lasers and forts")
	print("END ",report.summary," peak ",b.swarm_stats," elapsed ",report.wall_s)
	for i in 600:
		if current_scene.radio.closed: break
		await physics_frame
	for row in current_scene.radio.history:
		check(row[0]!="me_impaled","Player death call during spectator battle")
		if row[1]=="CP":
			report.calls.append([row[0],row[2],row[3]])
	check(current_scene.radio.closed,"Radio finish")
	check("SCRIPT ERROR" not in FileAccess.get_file_as_string(out+"/game.log"),"Godot script errors")
	report.failures=failures
	var f=FileAccess.open(out+"/report.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  "))
	f.close()
	print("REPORT ",failures)
	quit(1 if failures else 0)


# Use actual combat paths on individual pilots before, during and after takeover.
func _test_targets(b):
	while b.tick<16: await physics_frame
	var m=b.main
	var lead=b.seats[1].pilot
	var two=b.seats[2]
	var three=b.seats[3].pilot
	var four=b.seats[4].pilot
	var before=lead.parts.duplicate()
	b.Waves._fort(b,b.groups.north,0)
	var fort=b.groups.north.forts[0]
	check(b.owner_slot==0 and fort._ai_pilot_model(lead)==b.seats[1].model,"spectator has no local target")
	fort._pilot_hit(three,"torso",9.)
	check(before==lead.parts and three.parts.torso<before.torso,"spectator hit damaged only the selected pilot")
	b.request=1
	for i in 6: await physics_frame
	check(b.owner_slot==1 and fort._ai_pilot_model(lead)==null and fort._ai_pilot_model(three)==b.seats[3].model,"player classification after handoff")
	fort.poise=three.pos+Vector3.UP*10+Vector3.FORWARD*10
	fort.strike_end=three.pos+Vector3.UP*10+Vector3.BACK*10
	fort.lock_dir=Vector3.BACK
	fort._slam(three)
	check(before==lead.parts and three.parts.torso<before.torso-9,"Fort slammed AI, local intact")
	fort._slapped_me(four,false,Vector3.RIGHT*10.)
	check(before==lead.parts and four.parts.torso<before.torso,"Fort slapped AI, local intact")
	var mo=two.model
	check(mo.shield_fitted,"real shield fitted")
	fort.lock_dir=Vector3.LEFT if mo.shield_side==1 else Vector3.RIGHT
	fort.strike_end=two.pilot.pos+Vector3.UP*10
	fort.poise=fort.strike_end-fort.lock_dir*6
	check(fort._shield_took(two.pilot) and mo.shield_gone and not b.seats[1].model.shield_gone,"AI's own shield caught the stinger")
	fort._impale(b.seats[6].pilot)
	check(not b.seats[6].pilot.alive and lead.alive and lead.parts==before,"Fort killed the AI target only")
	fort._pilot_hit(lead,"torso",4.)
	check(lead.parts.torso<before.torso,"local pilot damage through normal combat")
	b.request=0
	for i in 6: await physics_frame
	fort._impale(b.seats[7].pilot)
	check(b.owner_slot==0 and not b.seats[7].pilot.alive and lead.alive,"spectator impale did not select last cockpit")
	for i in 300: await physics_frame
	check(not m.radio.history.any(func(line):return line[0]=="me_impaled"),"no human death bark for an AI")
	check(lead.alive and b.status=="running" and b.tick>305,"flight intact following impacts")
	check("SCRIPT ERROR" not in FileAccess.get_file_as_string(out+"/game.log"),"no script errors")
	print("FORT REGRESSION ",failures)
	quit(1 if failures else 0)
