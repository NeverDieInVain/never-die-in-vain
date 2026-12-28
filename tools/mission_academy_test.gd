extends SceneTree
## Run under the disposable user and mod folders in mission_kit_smoke.py.
var failures = 0
var ui
var a


func _initialize():
	run.call_deferred()


func check(ok,label):
	if not ok:
		push_error("FAIL "+label)
		failures += 1
	else:
		print("PASS ",label)


func frames(n=4):
	for i in n:
		await process_frame


func button(node,text):
	for b in node.find_children("*","Button",true,false):
		if b.text==text:
			return b
	push_error("Missing "+text)
	quit(1)
	return null


func set_ui():
	await frames(6)
	ui=current_scene
	a=ui.academy


func lesson(i):
	ui.workshop.open("Help")
	a.start(i)
	if ui.confirm.visible:
		ui.confirm.hide()
		ui.pending.call()
	await frames()
	check(a.progress.lesson==i and a.panel.visible and a.next.disabled,"new lesson %d starts at a checkpoint" % i)
	var frame=ui.get_viewport_rect().size
	check(ui.board.size.x*ui.board.scale.x<=frame.x+1 and ui.board.size.y*ui.board.scale.y<=frame.y+1,"lesson fits inside viewport %s / %s" % [ui.board.size*ui.board.scale,frame])


func demonstrate():
	a.demo.pressed.emit()
	check(not a.next.disabled,"step completed "+a.counter.text.replace("\n"," "))
	a.next.pressed.emit()


func launch():
	var before=ui.doc.encode()
	a.demo.pressed.emit()
	await scene_changed
	while current_scene.get("director")==null or not current_scene.director.running:
		await process_frame
	var b=current_scene.director
	await frames(12)
	check(b.plan.title=="First Contact" and b.seats.size()==2 and b.groups.size()==2,"First Contact starts two seats and a herd")
	b.finish()
	await scene_changed
	await set_ui()
	check(a.progress.played and not a.next.disabled and before==ui.doc.encode(),"guide and editable mission survive playtest")
	a.next.pressed.emit()


func test_supply():
	var d=ui.Document.new()
	d.place("f15",Vector2.ZERO)
	var flight=d.selected
	d.plan.objectives=[{"id":"defence","type":"protect","group":flight,"min_alive":1,"seconds":480}]
	ui._replace(d)
	var t=ui.workshop
	t.open("Group setup")
	var text="Recurring supply rockets • shared by all flights"
	button(t.pane,text).button_pressed=true
	check(d.plan.supply.interval_s==300,"default five-minute salvo")
	t._pick("supply")
	t.picked(Vector2(0,200))
	check(d.plan.supply.at==[0,200],"pick shared supply point on map")
	button(t.pane,text).button_pressed=false
	check(not d.plan.has("supply"),"turn off rocket drops")
	d.undo(false)
	check(d.plan.has("supply"),"undo restores supply point")
	t.close()
	for value in [0,59,60.5,86401,"300",true]:
		d.plan.supply.interval_s=value
		check(not d.check(),"reject invalid supply period "+str(value))
	d.plan.supply.interval_s=60
	for point in [null,"base",[],[0,15921],[0,true]]:
		d.plan.supply.at=point
		check(not d.check(),"reject bad supply point "+str(point))
	d.plan.supply.at=[0,200]
	check(d.check() and d.reader.read_text(d.encode()),"save and reload supply plan")
	ui.play()
	await scene_changed
	while not current_scene or not current_scene.get("director") or not current_scene.director.running:
		await process_frame
	var b=current_scene.director
	var rs=b.supply
	# Scene loading returns on a render frame. Synchronize with combat first.
	while b.tick<2:
		await physics_frame
	b.tick=60*b.hz-2
	await physics_frame
	check(rs.drops.is_empty() and b.tick==60*b.hz-1,"no early launch")
	await physics_frame
	check(rs.drops.size()==2 and b.owner_slot==0,"two rockets launch in spectator mode at %d ticks, period %d"%[b.tick,rs.interval_ticks])
	if rs.drops.size()!=2:
		quit(1)
		await process_frame
		return
	for i in 50*b.hz:
		if rs.drops.all(func(pod): return pod.state=="landed"):
			break
		await physics_frame
	check(rs.drops.size()==2 and rs.drops.all(func(pod): return pod.state=="landed"),"rockets land without a player")
	check(rs.drops[0].pos.distance_to(rs.drops[1].pos)>30,"separate landing sites")
	b.request=1
	await physics_frame
	var p=b.main.player
	for gun in b.main.weapons.guns.arms:
		gun.spare=0
	p.propellant=15
	var need=rs.local_need()
	for i in 7*b.hz:
		p.pos=rs.drops[0].pos+Vector3(0,0,8)
		p.vel=Vector3.ZERO
		await physics_frame
		if rs.opened_n:
			break
	check(b.owner_slot==1 and rs.opened_n==1 and p.propellant>20 and rs.local_need().mags<need.mags,"take over and load real fuel and ammunition")
	b.request=0
	await physics_frame
	check(b.owner_slot==0 and b.main.hud.supply.is_empty(),"return to spectator clears pickup")
	for n in range(2,8):
		b.tick=n*60*b.hz-1
		await physics_frame
	check(rs.launches==7 and rs.drops.size()==14,"rockets repeat beyond five salvos")
	b.tick=480*b.hz-1
	for seat in b.seats.values():
		seat.pilot.alive=false
	await physics_frame
	check(b.status=="failed" and rs.launches==7,"loss on the deadline prevents victory and another salvo")
	b.finish()
	await scene_changed
	await set_ui()


func test_waves():
	var draft=ui.doc
	var herd=draft.plan.groups.assault
	var copy=ui.Document.new()
	copy.reset(draft.plan)
	var valid=copy.check() and copy.reader.read_text(copy.encode())
	check(valid,"wave plan saves and reloads "+copy.issue+copy.reader.error)
	if not valid:
		print(copy.encode())
		quit(1)
		return
	for value in [0,4,5.5,86401,"60",true]:
		copy.plan.groups.assault.repeat_s=value
		check(not copy.check(),"reject invalid interval "+str(value))
	copy.plan.groups.assault.repeat_s=10
	copy.plan.groups.assault.lasers=1
	check(not copy.check(),"reject repeating Laser-class")
	copy.plan.groups.assault.erase("lasers")
	copy.plan.groups.steel.repeat_s=10
	check(not copy.check(),"reject repeating allies")
	herd.repeat_s=5
	herd.arrival_s=2
	# Keep the formation out of weapon range so the only casualties during
	# the clock checks are the ones this test inflicts.
	herd.at=[-300,-8500]
	var growing=herd.duplicate(true)
	growing.erase("arrival_s")
	growing.at=[-5600,-6600]
	growing.count=4
	growing.orders=[{"do":"advance","to":[-5600,-4000]}]
	growing.ramp={"max_alive":12,"add":2,"every":1,"mix":"tank","lasers":1,"laser_from":3,"forts":1,"fort_from":4}
	draft.plan.groups["growing"]=growing
	draft.plan.beta_cap=70
	for test in [["max_alive",3],["laser_from",1],["forts",5],["lasers",17],["mix","mystery"],["every",0],["add",-1]]:
		var old=growing.ramp[test[0]]
		growing.ramp[test[0]]=test[1]
		check(not draft.check(),"reject bad ramp "+test[0])
		growing.ramp[test[0]]=old
	draft.plan.beta_cap=63
	check(not draft.check(),"reserve starting count against battlefield cap")
	draft.plan.beta_cap=70
	# Reserve a separate distant column. It must not consume the break-off
	# budget just because its five-second check finds one casualty.
	var crowd=herd.duplicate(true)
	crowd.count=1200
	crowd.arrival_s=28
	crowd.at=[6500,-8200]
	crowd.orders=[{"do":"advance","to":[6500,-6100]}]
	draft.plan.groups["crowd"]=crowd
	draft.plan.beta_cap+=crowd.count
	var loaded=ui.Document.new()
	check(loaded.reader.read_text(draft.encode()) and loaded.reader.plan.groups.growing.ramp.fort_from==4,"ramp JSON round trip")
	if not draft.check():
		push_error(draft.issue)
		quit(1)
		return
	ui.play()
	await scene_changed
	while current_scene.get("director")==null or not current_scene.director.running:
		await process_frame
	var b=current_scene.director
	var group=b.groups.assault
	check(not group.active,"timed herd initially absent")
	var inc=b.groups.growing
	check(b.count(inc)==4 and inc.forts.is_empty() and not b.swarm.balive(inc.laser_members[0]),"wave one has no late units")
	check(inc.blob.creatures.all(func(c): return b.swarm.bkind(c)=="tank"),"Tank-only pool")
	while b.tick<3*b.hz:
		await physics_frame
	check(group.active and group.next_wave==7*b.hz,"clock starts on actual deployment")
	while b.tick<8*b.hz:
		await physics_frame
	check(inc.wave_no==2 and b.count(inc)==6 and inc.laser_deployed==0 and inc.forts.is_empty(),"second wave grows before laser unlock")
	check(group.waves==1 and b.count(group)==60,"full herd skips refill (%d, %d alive)" % [group.waves,b.count(group)])
	b.swarm._die(group.members[0],true)
	check(b.count(group)==59,"casualty opens one slot")
	var survivor=group.members[1]
	while b.tick<12*b.hz:
		await physics_frame
	var old_pos=b._target_pos(survivor)
	await physics_frame
	check(b._target_pos(survivor).distance_to(old_pos)<20,"survivor stays in place %s -> %s" % [old_pos,b._target_pos(survivor)])
	check(group.waves==2 and group.deployed==61 and b.count(group)==60 and group.members.size()==60,"partial refill uses one slot (%d deployed, %d alive)" % [group.deployed,b.count(group)])
	check(b.flat(group.blob.pos).distance_to(b.mark(herd.at))<5 and group.order=="advance","wave starts at original point and replays route")
	check(b.count(inc)==8 and b.swarm.balive(inc.laser_members[0]) and inc.forts.is_empty(),"wave three has real laser and no Fort")
	b.swarm.story_stow(group.blob)
	while b.tick<17*b.hz+1:
		await physics_frame
	check(group.waves==3 and group.deployed==121 and b.count(group)==60,"whole herd returns within cap")
	check(b.count(inc)==10 and inc.forts.size()==1 and not inc.forts[0].dead and inc.forts[0] in load("res://scripts/fort_class.gd").all,"wave four fields one Fort inside the cap")
	check(b.statistics().enemies==131,"debrief counts all deployments")
	if inc.forts.is_empty():
		quit(1)
		return
	var where=inc.forts[0].pos
	while b.tick<21*b.hz:
		await physics_frame
	check(inc.wave_no==5 and b.count(inc)==10 and inc.deployed==10,"full battlefield blocks growth and advances schedule")
	check(inc.forts[0].pos.distance_to(where)>1,"Fort follows the advance")
	b.swarm._die(inc.laser_members[0],true)
	inc.forts[0]._die()
	check(b.count(inc)==8,"specialist casualties open two slots")
	while b.tick<26*b.hz:
		await physics_frame
	check(b.count(inc)==10 and inc.forts.filter(func(f): return not f.dead).size()==1 and inc.laser_deployed==2 and inc.fort_deployed==2 and inc.deployed==12,"replace fallen specialists without exceeding cap")
	var bulk=b.groups.crowd
	while b.tick<31*b.hz:
		await physics_frame
	check(b.count(bulk)==1200 and b.swarm_stats.mass>=1200 and b.swarm_stats.peak_active<=200,"1,200 BETA march as a swarm")
	b.swarm._die(bulk.members[0],true)
	var before=b.flat(bulk.blob.pos)
	while b.tick<34*b.hz:
		await physics_frame
	check(bulk.get("deferred_refills",0)==1 and bulk.waves==1 and b.count(bulk)==1199,"crowded formation defers without waking survivors")
	check(b.swarm_stats.mass>=1199 and b.swarm_stats.peak_active<=200 and before.distance_to(b.mark(crowd.at))<b.flat(bulk.blob.pos).distance_to(b.mark(crowd.at)),"front advances without teleporting")
	b.swarm.story_stow(bulk.blob)
	while b.tick<39*b.hz:
		await physics_frame
	check(bulk.waves==2 and b.count(bulk)==1200 and b.swarm_stats.mass>=1200,"deferred front can refill again")
	# The exact protection boundary, without spending 30 real minutes in the suite.
	b.tick=1800*b.hz-2
	group.next_wave=b.tick+50
	await physics_frame
	check(b.status=="running","hold remains active before deadline")
	await physics_frame
	check(b.status=="passed" and b.results.values().has("passed"),"hold completes at 1800 seconds")
	b.finish()
	await scene_changed
	await set_ui()


func run():
	var temp=OS.get_environment("NDIV_CUSTOM_TEST").simplify_path()
	if not temp.is_absolute_path() or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(temp+"/"):
		quit(1)
		return
	root.get_node("Pilots")._slots_test=true
	root.size=Vector2i(1280,720)
	change_scene_to_file("res://scripts/custom_missions/builder.tscn")
	await scene_changed
	await set_ui()
	button(ui.board,"Help   F1").pressed.emit()
	var t=ui.workshop
	await frames()
	check(t.visible and t.page=="Help" and a.sections.size()==12,"Help opens Academy and reads manual")
	button(t.pane,"Player manual").pressed.emit()
	for i in 12:
		a._chapter(i)
		await frames(2)
		check(t.pane.get_child_count()>=3 and a.sections[i].length()>300,"manual chapter "+str(i+1))
		check(t.size.x*t.scale.x<=1281,"manual width")
	var key=InputEventKey.new()
	key.keycode=KEY_F1
	key.pressed=true
	ui._input(key)
	check(not t.visible,"F1 closes manual")
	ui._input(key)
	check(t.visible and t.page=="Help","F1 opens Help")
	a._chapter(-1)
	t.close()
	await test_supply()
	await lesson(0)
	demonstrate()
	ui._undo(false)
	check(a.next.disabled,"undo removes required flight")
	ui._undo(true)
	demonstrate()
	demonstrate()
	await launch()
	check(not a.panel.visible,"first lesson ends with its draft open")
	var prev=ui.doc
	t=ui.workshop
	t.open("Help")
	a.start(1)
	check(ui.confirm.visible and ui.doc==prev,"starting another lesson protects unsaved work")
	ui.confirm.hide()
	await lesson(1)
	ui._property("wedge","formation")
	check(not a.next.disabled,"manual formation edit counts")
	a.next.pressed.emit()
	demonstrate()
	ui.arrival.value=45
	check(not a.next.disabled,"manual arrival time counts")
	a.next.pressed.emit()
	ui._protect()
	button(ui.objectives,"30 min").pressed.emit()
	check(not a.next.disabled and ui.doc.plan.objectives[0].seconds==1800,"30 min shortcut")
	a.next.pressed.emit()
	t.open("Group setup")
	button(t.pane,"Endless BETA waves").button_pressed=true
	await frames()
	button(t.pane,"Progressive waves").button_pressed=true
	await frames()
	var herd_plan=ui.doc.plan.groups.assault
	t.pane.find_child("Wave_lasers",true,false).value=2
	t.pane.find_child("Wave_forts",true,false).value=1
	t.pane.find_child("Wave_every",true,false).value=3
	t.pane.find_child("Wave_add",true,false).value=8
	t.pane.find_child("Wave_max_alive",true,false).value=90
	t.pane.find_child("BattlefieldCap",true,false).value=110
	await frames()
	check(herd_plan.ramp.lasers==2 and herd_plan.ramp.forts==1 and herd_plan.ramp.max_alive==90 and ui.doc.plan.beta_cap==110 and "W4  3:00  ×68" in t.wave_preview.text,"ramp controls and forecast")
	check(t.size.x*t.scale.x<=1281,"progressive panel fits")
	button(t.pane,"Progressive waves").button_pressed=false
	await frames()
	check(not herd_plan.has("ramp"),"disable ramp keeps ordinary waves")
	t.close()
	check(not a.next.disabled and ui.doc.plan.groups.assault.repeat_s==60,"toggle endless waves")
	a.next.pressed.emit()
	await test_waves()
	await lesson(2)
	demonstrate()
	demonstrate()
	demonstrate()
	check(ui.doc.check() and ui.doc.plan.events.back().action=="win","evacuation validated with dependency and win event")
	a.demo.pressed.emit()
	await scene_changed
	await scene_changed
	await set_ui()
	check(ui.trial_result.has("summary") and a.progress.trial and ui.workshop.page=="Review","real AI trial returns with guide and balance report")
	ui.workshop.close()
	a.next.pressed.emit()
	demonstrate()
	check(not a.panel.visible and root.get_node("Game").get_meta("academy_completed",[]).size()==3,"all three lessons completed")
	print("MISSION KIT SMOKE academy errors=",failures)
	quit(failures)
