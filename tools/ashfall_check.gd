extends Node
## Headless map check. Run res://tools/ashfall_check.tscn -- --auto=stand
func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	Terrain.set_zone("ashfall")
	var props := Props.new()
	add_child(props)
	var bad := 0
	var count := 0
	var leaning := 0
	var min_clear := INF
	for id in props.skyline:
		var form = props.skyline[id]
		var center: Vector3 = form.c
		var turn: Basis = form.inv.transposed()
		var aim: Vector3 = center + turn*Vector3(form.core.x*cos(form.angle)-form.height*sin(form.angle),form.height*cos(form.angle)+form.core.x*sin(form.angle),form.half.y*.15)
		var y := props.roof_at(aim.x,aim.z,aim.y+20.)
		if absf(y-aim.y)>.1:
			bad += 1
		var box: AABB = props.tree_solids[id]
		var c := box.get_center()
		min_clear = min(min_clear,125.-absf(fposmod(c.x,250.)-125.)-box.size.x*.5,125.-absf(fposmod(c.z,250.)-125.)-box.size.z*.5)
		var hit_at: Vector3 = center + turn*Vector3(-form.deck*.4*sin(form.angle),form.deck*.4*cos(form.angle),0.)
		if props.collide(hit_at,3.,18.).is_zero_approx():
			bad += 1
		if absf(form.angle)>.01:
			leaning += 1
		count += 1
	for x in range(-15500,15501,250):
		for z in range(-15500,15501,250):
			if x==0 and z==0:
				continue
			if not props.collide(Vector3(x,Terrain.height(x,z),z),7.,18.).is_zero_approx():
				bad += 1
	# Check every street segment on the height grid outside the hive rim.
	# The playtest ingress is from the south on X=0.
	var major := 0.
	var side := 0.
	var south := 0.
	var tested := 0
	for v in [Vector2.RIGHT,Vector2.DOWN]:
		for lane in range(-15750,15751,250):
			var cross_axis := Vector2(v.y,v.x)
			for index in range(-511,511):
				var a: Vector2 = cross_axis*lane + v*(index*31.25)
				var b: Vector2 = a + v*31.25
				if minf(a.length(),b.length())<340.:
					continue
				var y := Terrain.height(a.x,a.y)
				var slope := absf(Terrain.height(b.x,b.y)-y)/31.25
				if lane%1000==0:
					major = maxf(major,slope)
				else:
					side = maxf(side,slope)
				if lane==0 and v==Vector2.DOWN and a.y>=440. and a.y<1600.:
					south = maxf(south,slope)
				if maxf(absf(a.x),absf(a.y))<=2500.:
					for offset in [-24.,0.,24.]:
						var q: Vector2 = a+cross_axis*offset
						if not props.collide(Vector3(q.x,Terrain.height(q.x,q.y),q.y),7.,18.).is_zero_approx():
							bad += 1
						tested += 1
	if major>.116 or side>.181 or south>.076:
		bad += 1
	print("ASHFALL ROADS max grades major %.2f%%, side %.2f%%, South Avenue %.2f%%, %d clear-path probes" % [major*100.,side*100.,south*100.,tested])
	if props.hive_spire==null or props.hive_spire.collide(Vector3(13,76,6),4.,18.).is_zero_approx():
		bad += 1
	if count < 9000 or min_clear<39.0:
		bad += 1
	print("ASHFALL CHECK %d wall and roof pairs, %d tilted, %.2f m minimum setback, %d failures" % [count,leaning,min_clear,bad])
	props.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if bad==0 else 1)
