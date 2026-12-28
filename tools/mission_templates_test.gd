extends SceneTree
func _initialize():
	run.call_deferred()

func run():
	var out = OS.get_environment("NDIV_CUSTOM_TEST")
	var doc = load("res://scripts/custom_missions/document.gd").new()
	var templates = load("res://scripts/custom_missions/presets.gd")
	var n = 0
	var maps = {}
	for zone in doc.Ops.MAPS:
		root.get_node("Terrain").set_zone(zone)
		var center = templates.anchor(zone)
		for index in range(1,8):
			doc.reset(templates.make(zone,index,center))
			if not doc.check() or not doc.reader.read_text(doc.encode()):
				print("FAIL ",zone," ",index," ",doc.issue," ",doc.reader.error)
				quit(1)
				return
			n+=1
			if zone=="kitayama":
				doc.save_as(out.path_join("preset%d.json" % index))
		maps[zone]={"name":doc.Ops.MAPS[zone],"locations":doc.reader.catalogue.locations}
		print("PASS ",zone,"  ",center)
	var registry=FileAccess.open(out.path_join("maps.json"),FileAccess.WRITE)
	registry.store_string(JSON.stringify(maps,"\t"))
	registry.close()
	for script in ["sortie","builder","director"]:
		if not load("res://scripts/custom_missions/"+script+".gd").can_instantiate():
			quit(1)
			return
	print("PASS ",n," templates")
	quit()
