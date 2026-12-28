extends SceneTree
# Development test only. The original implementation keeps its hard-coded TLS endpoint.
var received = []


func _initialize():
	test.call_deferred()


func test():
	var temp = OS.get_environment("NDIV_CUSTOM_TEST").simplify_path()
	var port = OS.get_environment("NDIV_KIT_PORT")
	if not temp.is_absolute_path() or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(temp + "/") or not port.is_valid_int():
		quit(1)
		return
	var game = root.get_node("Game")
	game.set_setting("ai","service","openrouter")
	game.set_setting("ai","openrouter_key","only-for-local-transport-test")
	var source = FileAccess.get_file_as_string("res://scripts/char_chat.gd")
	var url = "https://openrouter.ai/api/v1/chat/completions"
	if source.count(url) != 1:
		quit(2)
		return
	var fixture = GDScript.new()
	fixture.source_code = source.replace("class_name CharChat","").replace(url,"http://127.0.0.1:"+port+"/api/v1/chat/completions")
	if fixture.reload()!=OK or fixture.get_script_constant_map().get("API_URL","")!="http://127.0.0.1:"+port+"/api/v1/chat/completions":
		quit(3)
		return
	var node=Node.new()
	root.add_child(node)
	var callback=func(r): received.append(r)
	fixture.call("relay",node,[{"role":"system","content":"Return one complete mission."},{"role":"user","content":"Plan a defence"}],5600,0.3,callback,true,0,[],180.0)
	if node.get_child_count()!=1 or node.get_child(0).timeout!=180.0:
		quit(4)
		return
	for frame in 1000:
		if received:
			break
		await process_frame
	if received.is_empty() or not received[0].text or received[0].finish!="stop":
		quit(5)
		return
	var reader=load("res://scripts/custom_missions/plan.gd").new()
	if not reader.read_text(received[0].text) or reader.plan.title!="Last Line at Nakamura":
		quit(6)
		return
	print("PASS OpenRouter loopback transport and plan parser")
	quit(0)
