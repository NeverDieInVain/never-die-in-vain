extends Node
## Headless entry point in the exported game. No script or scene override.
## Job arguments are data. Never load paths from a mission as code or resources.
const Reader = preload("res://scripts/custom_missions/plan.gd")
const Document = preload("res://scripts/custom_missions/document.gd")
const Ops = preload("res://scripts/custom_missions/operations.gd")
const Presets = preload("res://scripts/custom_missions/presets.gd")
const Review = preload("res://scripts/custom_missions/terrain_review.gd")
const Packs = preload("res://scripts/custom_missions/mission_packs.gd")
const Variant = preload("res://scripts/custom_missions/variant.gd")  # (GAME OPERATIONS: check_operation)
const Audit = preload("res://scripts/custom_missions/op_audit.gd")
const Picture = preload("res://scripts/custom_missions/op_picture.gd")
var job = {}
var output = ""
var done = false
var action = ""
var reader = Reader.new()
var deadline_ms := 0


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	Pilots._slots_test = true
	# --fixed-fps advances SceneTree timers in simulated time. The watchdog
	# must use wall time so that 30–60 minute scenarios can reach their goal.
	deadline_ms = Time.get_ticks_msec() + 1800 * 1000
	run.call_deferred()


func _process(_delta):
	if not done and Time.get_ticks_msec() >= deadline_ms:
		fail("Simulation timed out.")


func finish(result):
	if done:
		return
	done = true
	result.ok = not result.has("error")
	result.action = action
	result.format = "ndiv.result.1"
	var text = JSON.stringify(result,"",false)
	var code = 0 if result.ok else 2
	if output:
		var file = FileAccess.open(output,FileAccess.WRITE)
		if not file:
			print("NDIV_KIT_RESULT ",text)
			get_tree().quit(3)
			return
		file.store_string(text)
		file.close()
	else:
		print("NDIV_KIT_RESULT ",text)
	get_tree().quit(code)


func fail(reason):
	finish({"error":reason})


func run():
	var config = ""
	var op_file = ""
	var op_result = ""
	var picture = ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mk-request="):
			config=arg.trim_prefix("--mk-request=")
		elif arg.begins_with("--mk-operation="):
			op_file=arg.trim_prefix("--mk-operation=")
		elif arg.begins_with("--mk-result="):
			op_result=arg.trim_prefix("--mk-result=")
		elif arg.begins_with("--mk-picture="):
			picture=arg.trim_prefix("--mk-picture=")
	if op_file != "":
		# MISSION_KIT/check-operation.cmd: the paths as arguments (no JSON to escape), the result to --mk-result.
		action="operation"
		if op_result != "":
			if not op_result.is_absolute_path() or op_result.begins_with("res://") or FileAccess.file_exists(op_result):
				return fail("Supply a new absolute --mk-result=... path.")
			output=op_result
		if picture != "" and (not picture.is_absolute_path() or picture.begins_with("res://") or picture.get_extension().to_lower() != "png"):
			return fail("Supply an absolute path ending in .png for the picture.")
		return check_operation(op_file,picture)
	if not config.is_absolute_path() or config.begins_with("res://") or not FileAccess.file_exists(config):
		return fail("Supply an absolute --mk-request=... path.")
	var input = FileAccess.open(config,FileAccess.READ)
	if not input or input.get_length()>65536:
		return fail("Invalid job file.")
	var json = JSON.new()
	if json.parse(input.get_as_text().trim_prefix("\ufeff"))!=OK or not json.data is Dictionary:
		return fail("Expected a JSON job object.")
	job=json.data
	if job.get("write_result",false)==true:
		var destination = config.get_base_dir().path_join("result.json")
		if FileAccess.file_exists(destination):
			return fail("Use an empty job directory for results.")
		output=destination
	action=str(job.get("action","")).to_lower()
	if action=="catalogue":
		var cat=Ops.catalogue(Mods.read_json(Reader.CATALOGUE),"kitayama")
		return finish({"maps":Ops.MAPS,"templates":Presets.NAMES,"descriptions":Presets.BRIEFS,
			"units":cat.units,"rules":cat.rules,
			"limits":Reader.LIMITS,"target_active":Ops.Waves.ACTIVE_BUDGET,"events":Ops.CONDITIONS,"actions":Ops.ACTIONS,"cues":Ops.CP.LINES,
			"supply":{"at":[0,100],"interval_s":300},"waves":{"unit":"beta_mixed","repeat_s":[5,86400],"lasers":0,"limit":"Optional beta_cap across the plan. Wave 1 is count. Increase by add every N checks up to max_alive. Specialists use free slots.","mixes":Ops.Waves.MIXES.keys(),"ramp":{"max_alive":120,"add":10,"every":2,"mix":"mixed","lasers":2,"laser_from":4,"forts":1,"fort_from":8}}})
	if action=="verify":
		return verify_pack()
	if action=="operation":
		return check_operation(str(job.get("file","")))
	if action in ["template","terrain"]:
		return describe_map()
	if action not in ["validate","review","route","simulate","balance","install","package"]:
		return fail("Unknown action. See MISSION_KIT/AGENTS.md.")
	var path = str(job.get("plan",""))
	if not path.is_absolute_path() or path.get_extension().to_lower() not in ["json","ndiv"]:
		return fail("Supply the absolute path of your .json or .ndiv plan.")
	if not reader.read(path):
		return fail(reader.error)
	var plan = reader.plan
	if action=="validate":
		return finish({"title":plan.title,"map":plan.map,"groups":plan.groups.keys(),"takeover":plan.start.takeover,
			"objectives":plan.objectives.size(),"events":plan.get("events",[]).size()})
	if action in ["install","package"]:
		return publish(plan)
	if action in ["simulate","balance"]:
		await simulate()
		return
	Terrain.set_version(3)
	Terrain.set_zone(plan.map)
	var doc=Document.new()
	doc.reset(plan)
	if action=="route":
		doc.selected=str(job.get("group",""))
		if not doc.plan.groups.has(doc.selected):
			return fail("Choose a group with destinations.")
		var message=Review.reroute(doc,job.get("roads",false)==true)
		if not message.begins_with("Updated"):
			return fail(message)
		if not doc.check():
			return fail(doc.issue)
		return finish({"plan":doc.plan,"route":message.get_slice(".",0)+". Review the generated waypoints before playing.","terrain":Review.report(doc)})
	var notes = []
	for event in plan.get("events",[]):
		if event.when in ["seat","player"]:
			notes.append(event.id+" needs a human pilot and cannot fire in an unattended trial.")
		for key in ["point","to"]:
			if event.has(key):
				var hazard = Review.surface(doc.point(event[key]))
				if hazard:
					notes.append(event.id+" "+key+" is on "+hazard)
	return finish({"terrain":Review.report(doc),"notes":notes,"map":plan.map,"version":Terrain.loaded_version})


## A GAME OPERATIONS file (MISSION_KIT/OPERATIONS.md) checked as the game checks it when a player opens it: its shape, then
## every unit, group, beat and radio line it names against the mission it changes. ok + what it will fly, or every problem in it,
## each with where it is in the file and what to put there (op_audit.gd). picture: a .png of it from above (op_picture.gd).
func check_operation(path,picture=""):
	if not path.is_absolute_path() or path.begins_with("res://") or path.get_extension().to_lower() != "json" or not FileAccess.file_exists(path):
		return fail("Supply the absolute path of an operation .json file.")
	var input = FileAccess.open(path,FileAccess.READ)
	if not input or input.get_length()>262144:
		return fail("Invalid operation file.")
	input.close()
	var json = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path).trim_prefix("\ufeff")) != OK:
		return fail("Not JSON: %s, line %d." % [json.get_error_message(),json.get_error_line()+1])
	if not json.data is Dictionary:
		return fail("Not a JSON object. See MISSION_KIT/OPERATIONS.md.")
	var doc = json.data
	var found = Audit.audit(doc)
	var issue = Variant.check(doc)
	if issue != "":
		return finish({"error":issue,"problems":found.problems})
	var ch = doc.get("changes",{})
	var pl = ch.get("place",{}) if ch.get("place") is Dictionary else {}
	if picture != "" and Picture.save(doc,picture) == "":
		return fail("Can't write the picture to "+picture)
	return finish({"title":doc.get("title",""),"base":doc.get("base",""),"zone":doc.get("zone",""),"grade":doc.get("grade",""),
		"orders":Variant.describe(doc).replace("\n","   /   "),"added":pl.get("add",{}).size(),"moved":pl.get("update",{}).size(),
		"removed":pl.get("remove",[]).size(),"events":ch.get("events",[]).size() if ch.get("events") is Array else 0,"warnings":found.warnings})


func describe_map():
	var zone = str(job.get("map","kitayama"))
	if not Ops.MAPS.has(zone):
		return fail("Unknown surface map. Use catalogue.")
	Terrain.set_version(3)
	Terrain.set_zone(zone)
	var center = Presets.anchor(zone)
	if job.has("center"):
		if not job.center is Array or not reader.location(job.center):
			return fail("Use [east,south] within +/-16000 metres.")
		center = Vector2(job.center[0],job.center[1])
	if action=="template":
		var index=Presets.NAMES.map(func(n): return n.to_lower()).find(str(job.get("template","laserjagd")).to_lower())
		if index<0:
			return fail("Unknown template. Use catalogue for mission names.")
		var plan=Presets.make(zone,index,center)
		if index and not reader.read_text(Packs.encoded(plan)):
			return fail(reader.error)
		return finish({"plan":plan,"draft":not index})
	var doc = Document.new()
	doc.reset(Presets.make(zone,0,center))
	var grid = []
	for z in range(-5,6):
		for x in range(-5,6):
			var p=center+Vector2(x,z)*300
			if maxf(absf(p.x),absf(p.y))<=Terrain.HALF:
				grid.append([roundi(p.x),roundi(p.y),roundi(Terrain.height(p.x,p.y)),Review.surface(p)])
	var evidence = Review.context(center,doc)
	evidence.erase("existing_plan_warnings")
	var waterways = evidence.waterways
	evidence.erase("waterways")
	return finish({"map":zone,"version":Terrain.loaded_version,"marks":doc.reader.catalogue.locations,
		"east_south_elevation_hazard":grid,"roads":evidence,"waterways":waterways,
		"scope":"Local samples can miss narrow water. Check river segments and review every route. Check bridges and props in play."})


func publish(plan):
	var id = str(job.get("mod",""))
	if job.get("replace",false)==true and (action!="install" or not job.has("key")):
		return fail("Replacement requires install and an explicit mission key.")
	var key = str(job.get("key",Packs.slug(plan.title)))
	if action=="package":
		return finish(Packs.package(plan,id,key,str(job.get("zip","")),str(job.get("author",""))))
	if not Packs.valid_pack(id,key):
		return fail("Use a lowercase mod ID of 1 to 40 letters, digits, hyphens or internal underscores and a valid mission key.")
	var new_name = ""
	if Mods.find_mod(id).is_empty():
		if DirAccess.dir_exists_absolute(Mods.dir.path_join(id)) or FileAccess.file_exists(Mods.dir.path_join(id+".zip")):
			return fail("Mod path already occupied. Choose another mod ID.")
		new_name=id
	var result = Packs.save(plan,id,key,job.get("replace",false)==true,new_name,str(job.get("author","")).left(80))
	if not result.has("error"):
		result.next="Enable the pack in Mods and restart. Select Custom Missions > My Missions."
	finish(result)


func verify_pack():
	var id = str(job.get("mod",""))
	if not Packs.valid_key(id):
		return fail("Choose a valid mod ID.")
	var pack = Mods.find_mod(id)
	if not pack.get("loaded",false):
		return fail("Mod did not load. "+str(pack.get("status","Unknown mod.")))
	var entries = Packs.entries()
	var found = []
	for path in entries:
		if entries[path].id==id:
			if not reader.read(path):
				return fail(path+" — "+reader.error)
			found.append({"path":path,"title":reader.plan.title,"map":reader.plan.map})
	if not found:
		return fail("The loaded mod contains no mission files under its ID.")
	finish({"id":id,"missions":found})


func simulate():
	if not reader.whole(job.get("seconds",180),1,3600):
		return fail("Use 1–3600 simulation seconds.")
	if not reader.number(job.get("target",0.25),0,1):
		return fail("Target allied loss ratio must be 0–1.")
	Game.set_meta("custom_battle",{"plan":reader.plan,"catalogue":reader.catalogue})
	if get_tree().change_scene_to_file("res://custom_mission.tscn")!=OK:
		return fail("Could not start sortie.")
	await get_tree().scene_changed
	var scene = get_tree().current_scene
	if not scene or not scene.get("director"):
		return fail("Custom sortie did not load.")
	var b = scene.director
	while is_instance_valid(scene) and not b.running:
		await get_tree().physics_frame
	if not is_instance_valid(scene):
		return fail("Sortie failed to prepare.")
	var stop = int(job.get("seconds",180))*b.hz
	while b.status=="running" and b.tick<stop:
		await get_tree().physics_frame
	var report = b.statistics()
	report.tick=b.tick
	report.seconds=float(b.tick)/b.hz
	report.hz=b.hz
	report.status=b.status
	report.swarm=b.swarm_stats.duplicate()
	if b.supply:
		report.supply={"salvos":b.supply.launches,"rockets":b.supply.drops.size(),"opened":b.supply.opened_n,
			"landed":b.supply.drops.filter(func(d): return d.state in ["landed","open","empty"]).size()}
	report.events=b.fired
	report.objectives=b.results
	report.groups={}
	report.unfired=[]
	for event in reader.plan.get("events",[]):
		if not b.fired.has(event.id):
			report.unfired.append(event.id)
	for id in b.groups:
		var g=b.groups[id]
		var state={"active":g.active,"alive":b.count(g),"order":g.order,"total":g.spec.count}
		if g.has("waves"):
			state.waves = g.waves
			state.deferred_refills = g.get("deferred_refills",0)
			state.wave_no = g.wave_no
			state.target_alive = Ops.Waves.target(g.spec,g.wave_no)
			if g.spec.has("ramp"):
				state.live_lasers=Ops.Waves.alive_lasers(g)
				state.live_forts=Ops.Waves.alive_forts(g)
				state.laser_deployments=g.laser_deployed
				state.fort_deployments=g.fort_deployed
			state.deployed = g.deployed
			state.next_wave_s = float(g.next_wave)/b.hz
		if g.active and state.alive:
			var center = b.view.center(g)
			state.center_m=[roundi(center.x),roundi(center.z)]
			if g.order in ["move","withdraw","advance"]:
				state.destination_m=[roundi(g.at.x),roundi(g.at.z)]
				state.order_number=g.index+1
				state.queue_length=g.queue.size()
		report.groups[id]=state
	if action=="balance":
		var candidate=reader.plan.duplicate(true)
		var target=float(job.get("target",0.25))
		var factor = 1.0
		var waiting = b.status=="running" and (reader.plan.objectives.size()>0 or b.has_finish)
		if not waiting and report.enemies>0:
			if b.status=="failed" or report.ratio>target+0.1:
				factor=0.8
			elif report.ratio<target-0.1:
				factor=1.2
		var left=10000
		var room=int(candidate.get("beta_cap",10000))-Ops.Waves.opening(candidate)
		for g in candidate.groups.values():
			if g.unit=="beta_mixed":
				left-=Ops.Waves.pool(g)
		var changes={}
		for id in candidate.groups:
			var g=candidate.groups[id]
			if g.unit!="beta_mixed" or not b.groups[id].active:
				continue
			var count=int(g.count)
			var top=int(g.ramp.max_alive) if g.has("ramp") else count+left
			var next=clampi(roundi(count*factor),maxi(1,int(g.get("lasers",0))),mini(top,count+room))
			if next!=count:
				changes[id]=[count,next]
				g.count=next
				room-=next-count
				if not g.has("ramp"):
					left-=next-count
		if not reader.read_text(Packs.encoded(candidate)):
			return fail(reader.error)
		report.balance={"changes":changes,"target":target,"incomplete":waiting,"retest":not changes.is_empty()}
		report.plan=candidate
	finish(report)
