extends "res://tools/gen_zone.gd"
## godot --headless --path . -s tools/check_sado.gd -- [--survey=path/to/sado.raw] [--preview=path.png] [--surfaces] [--builder] [--ram]
## Let autoloads initialise before loading the zone builder and the city planner.

var failed := false


func _init() -> void:
	_check_map.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error("SADO: " + message)
		failed = true


func _check_map() -> void:
	z_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/sado.json"))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--survey="):
			var raw := FileAccess.get_file_as_bytes(arg.substr(9)).to_float32_array()
			if raw.size() != N*N*2:
				push_error("Missing or incomplete survey from gen_sado.py")
				quit(1)
				return
			var b = load("res://tools/sado_builder.gd").new(z_data,"sado")
			b.survey = raw
			var result: Array = b.build()
			_expect(b.warnings.is_empty(),str(b.warnings))
			_save(z_data.heights, result[0].to_byte_array())
			_save(z_data.map, result[1])
			_save(z_data.beach_paint, b.beach)
			var points := FileAccess.open("res://data/zones/sado_points.json", FileAccess.WRITE)
			points.store_string(JSON.stringify({"waypoints": b.points}, " ", true))
			points.close()
			for opt in OS.get_cmdline_user_args():
				if opt.begins_with("--preview="):
					_preview(opt.substr(10),result[0],result[1])
	var terrain = root.get_node("Terrain")
	terrain.set_zone("sado")
	_expect(terrain.zone == "sado", "zone failed to load")
	var planner = load("res://scripts/city_plan.gd")
	var blocks := 0
	var planned := 0
	for f in z_data.features:
		if f.type == "city":
			var cp = planner.for_feature(f, z_data)
			_expect(cp != null, "missing plan " + f.id)
			if cp == null:
				continue
			blocks += cp.blocks.size()
			_expect(cp.blocks.size() == (161 if f.id == "sado_mano" else 39), "missing blocks in " + f.id)
			_expect(cp.trims.size() == 3, "missing road connections in " + f.id)
			var precincts := 0
			var courts := 0
			var lanes := 0
			var tees := 0
			for block in cp.blocks:
				if block.court:
					courts += 1
				if "precinct" in block.yards:
					precincts += 1
					print("SADO precinct ", f.id, " ", block.centre, " ", planner._box(block.lot))
				if "lane" in block.yards or "market" in block.yards:
					lanes += 1
			for n in cp.nodes:
				if n.edges.size() == 3:
					tees += 1
			for e in cp.edges:
				if e.ext_key == "":
					_expect(e.kind.w >= (90.0 if e.kind.name == "avenue" else 32.0), "narrow TSF route")
			print("SADO streets ", f.id, " T junctions ", tees, " mixed yards ", lanes)
			_expect(precincts == 1 and lanes > 0, "missing neighbourhoods in " + f.id)
			var kinds := {}
			var infill := 0
			var wings := 0
			var styled := 0
			planned += cp.bldgs.size()
			for b in cp.bldgs:
				if cp.blocks[b.block].zone == "wide" and b.kind in [3,4,15]:
					infill += 1
				if cp.blocks[b.block].court:
					wings += 1
				elif b.kind == 13 and b.style > 0 and cp.blocks[b.block].zone in ["mid","outer","core"]:
					styled += 1
				kinds[b.kind] = int(kinds.get(b.kind, 0)) + 1
			print("SADO courts ",f.id," ",courts," groups, ",wings," wings, ",styled," varied street facades")
			_expect(infill >= (360 if f.id == "sado_mano" else 90), "missing low street fronts in " + f.id)
			_expect([courts,wings] == ([8,29] if f.id == "sado_mano" else [6,19]),"missing complex in " + f.id)
			_expect(styled > 0 or "--plain-city" in OS.get_cmdline_user_args(), "uniform street facades in " + f.id)
			print("SADO town ", f.id, " building kinds ", kinds, " trees ", cp.trees.size())
			print("SADO %s: %d blocks, %d buildings, %d problems" % [f.id, cp.blocks.size(), cp.bldgs.size(), cp.problems.size()])
			_expect(cp.problems.is_empty(), str(cp.problems.slice(0, 5)))
			_expect(cp.bldgs.size() > cp.blocks.size(), "city too sparse")
			for b in cp.bldgs:
				for v in b.poly:
					if f.id == "sado_mano":
						var q: Vector2 = v-Vector2(-3900,2625)
						_expect(absf(q.dot(Vector2(.6,.8))) >= 45.0, "building in main avenue")
		elif f.type == "road":
			var slope := 0.0
			var last := Vector3.INF
			for v in terrain.road_curve(f, 15.0):
				var p := Vector3(v.x, terrain.height(v.x, v.y), v.y)
				_expect(p.y > 0.0, "submerged road " + f.name)
				if last != Vector3.INF:
					slope = maxf(slope, absf(p.y-last.y) / maxf(0.01, Vector2(p.x-last.x,p.z-last.z).length()))
				last = p
			print("SADO road %s, peak grade %.1f%%" % [f.name, 100.0*slope])
			_expect(slope < 0.10, "grade on " + f.name)
	_expect(blocks == 200, "incomplete town plans")
	for wp in z_data.waypoints:
		var loc: Dictionary = z_data.waypoints[wp]
		_expect(terrain.height(loc.x, loc.z) > 0, "wet point " + wp)
	for edge in range(-16000,16001,125):
		for signum in [-1,1]:
			_expect(terrain.height(edge,signum*16000) < 0 and terrain.height(signum*16000,edge) < 0,"dry island boundary")
	_expect(terrain.height(4200,-3500) < 0,"Lake Kamo missing")
	if "--builder" in OS.get_cmdline_user_args():
		_check_builder()
	if not "--plan-only" in OS.get_cmdline_user_args():
		var props = load("res://scripts/props.gd").new()
		root.add_child(props)
		_expect(props.town_wrecks.size() == planned+3, "wreck coverage of town buildings and landmarks")
		for landmark in ["SadoShrine", "SadoFireWatch"]:
			_expect(props.has_node(landmark), "missing " + landmark)
		for city in ["sado_mano", "sado_ryotsu"]:
			_expect(props.find_child("SadoLines_" + city + "_*", false, false) != null, "missing street details in " + city)
		for f in z_data.features:
			if f.type != "road" or f.name == "Gun road":
				continue
			for v in terrain.road_curve(f, 6.0):
				if not (Rect2(-2440,-890,480,380).has_point(v) or Rect2(2050,-2610,900,400).has_point(v)
						or Rect2(3550,-4800,2100,420).has_point(v)):
					continue
				var bus := AABB(Vector3(v.x-4,terrain.height(v.x,v.y)+0.5,v.y-4),Vector3(8,4,8))
				for box in props.solids:
					if bus.intersects(box):
						_expect(false, "blocked road %s at %s by %s" % [f.name, v, box])
						break
		var site = terrain.deck
		_expect(site != null, "no deck")
		if site != null:
			print("SADO wall sections %d, ramps %d" % [site.seg_mid.size(),site.ramps.size()])
			_expect(site.ramps.size() == 8, "ramp count")
			for i in range(1,7):
				var loc: Dictionary = z_data.waypoints["front_%d" % i]
				var p := Vector3(loc.x,15,loc.z)
				_expect(site.top_at(p.x,p.z) == 66.0, "missing wall deck %d" % i)
				_expect(site.collide(p + Vector3(-22.4,0,16.8),4).length() > 0, "missing wall collision")
			_expect(site.top_at(-5324,3693) == -INF, "phantom wall across gun road")
			for x in [3850,4600,5350]:
				_expect(site.top_at(x,-4860) > 4.0, "pier deck missing")
				_expect(terrain.water_depth(x+26,-4890) > 3.0, "berth too shallow")
			for x in range(3570,5631,20):
				_expect(terrain.water_depth(x,-5160)>3.0, "blocked turning basin at x=%d" % x)
			for x in [3570,5630]:
				for z in range(-5170,-4820,20):
					_expect(site.top_at(x,z)>terrain.height(x,z), "buried breakwater")
		if "--surfaces" in OS.get_cmdline_user_args():
			_expect(load("res://tools/sado_surfaces.gd").new().inspect(props), "surface audit")
		if "--ram" in OS.get_cmdline_user_args():
			_expect(load("res://tools/sado_ram.gd").new().inspect(props), "Destroyer contacts")
		props.free()
	print("SADO ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _check_builder() -> void:
	var doc = load("res://scripts/custom_missions/document.gd").new()
	var presets = load("res://scripts/custom_missions/presets.gd")
	var review = load("res://scripts/custom_missions/terrain_review.gd")
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/mission_kit/maps.json"))
	var schema: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/mission_kit/plan.schema.json"))
	_expect(doc.Ops.MAPS.has("sado") and "sado" in schema.properties.map["enum"],"builder registration")
	var anchor = presets.anchor("sado")
	for i in range(1,presets.NAMES.size()):
		doc.reset(presets.make("sado",i,anchor))
		_expect(doc.check() and doc.reader.read_text(doc.encode()), "template " + presets.NAMES[i])
		var note: String = review.report(doc)
		_expect(note.begins_with("No placement or route warnings"),presets.NAMES[i] + " " + note)
	_expect(doc.reader.catalogue.locations == kit.sado.locations,"stale Mission Kit map coordinates")
	_expect(doc.reader.read("res://tools/sado_convoy_test.json"), "convoy fixture " + doc.reader.error)
	print("SADO BUILDER: %d templates, %d marks" % [presets.NAMES.size()-1,kit.sado.locations.size()])
