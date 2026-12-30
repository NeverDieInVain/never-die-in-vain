extends RefCounted
## A testing sortie can end with a perfectly valid personal debrief.
## Classify it when the mission becomes available and latch the decision.
const KIT=preload("res://scripts/debug_scenes.gd")
const TAGS:=["test","testing","playtest","playtesting","sandbox","debug","training","tutorial","test_flight","testflight","simulation","dev","测试","测试任务","测试飞行","训练"]
var skip:=false
var checked:=""

static func _tag(raw)->bool:
	var text:=str(raw).strip_edges().to_lower().replace("-","_").replace(" ","_")
	if text in TAGS:return true
	for prefix in ["testing_","test_","playtest_","playtesting_","debug_","training_","testflight_","test_flight_","dev/","dev_","testing/","debug/","test/","[testing]","[test]","[debug]","[playtesting]","测试任务_","【测试】"]:
		if text.begins_with(prefix):return true
	return false

static func marked(m:Dictionary)->bool:
	for key in ["dev","tutorial","simulation","training","debug","test","testing","test_flight","playtest","playtesting","sandbox","debug_scene"]:
		if m.get(key) is bool and m[key]:return true
	if m.get("debug_scene") is String and not m.debug_scene.is_empty():return true
	for field in ["id","category","tab","group","mode","section","type","name"]:
		if m.has(field) and _tag(m[field]):return true
	return false

static func is_range(m:Dictionary)->bool:
	if m.is_empty():return false
	if marked(m):return true
	if m.get("game_operation") is Dictionary:
		if marked(m.game_operation):return true
	var id:=str(m.get("id",""))
	return not id.is_empty() and not m.has("game_operation") and not KIT.scene_of(id).is_empty()

func start(scene)->void:
	checked=""
	skip=false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--debug-scene=") or arg.begins_with("--debrieftest="):skip=true
	observe(scene,true)

func observe(scene,force:=false)->bool:
	if skip:return true
	if not is_instance_valid(scene):return false
	# Latch on entry. Leaving the test field can clear the preset before the HUD pays.
	if not KIT.current.is_empty():
		skip=true
		return true
	var m=scene.get("mission_data")
	if scene.get("training")!=null:skip=true
	if not m is Dictionary or m.is_empty():return skip
	var id:=str(m.get("id",""))
	if force or checked!=id:
		checked=id
		skip=skip or is_range(m)
		# Normal custom operations also use debug_flight. Leave those eligible.
		if not skip and not m.has("game_operation") and scene is Node and scene.is_inside_tree():
			var game=scene.get_node_or_null("/root/Game")
			if game!=null and game.get("debug_flight")==true:skip=true
	return skip

