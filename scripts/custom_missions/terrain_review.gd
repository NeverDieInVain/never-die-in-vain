extends RefCounted
## Static terrain screening. Work in metres with positive Z south.
const Ops = preload("res://scripts/custom_missions/operations.gd")


static func surface(p):
	if maxf(absf(p.x),absf(p.y))>Terrain.HALF:
		return "outside the map"
	var h = Terrain.height(p.x,p.y)
	var data = Terrain.zone_at(p.x,p.y)
	if h<Terrain.sea_level or data.b>0.34:
		return "water"
	if maxf(absf(Terrain.height(p.x+25,p.y)-h),absf(Terrain.height(p.x,p.y+25)-h))>9:
		return "steep ground"
	return ""


static func first_hazard(a: Vector2,b: Vector2):
	# A full raster cell is 31.25 m. A road-biased grid can step over a river
	# even if none of its nodes touch the water. Check the actual output legs.
	var n = maxi(1,ceili(a.distance_to(b)/8.0))
	for i in n+1:
		var p = a.lerp(b,float(i)/n)
		var issue = surface(p)
		if issue:
			return {"point":p,"issue":issue}
	return {}


static func report(doc):
	var messages = []
	var used = {}
	var units = 0
	var enemies = 0
	for id in doc.plan.groups:
		var g = doc.plan.groups[id]
		var prev = doc.point(g.at)
		var herd = g.unit=="beta_mixed"
		if herd:
			enemies+=int(g.count)
		else:
			units+=int(g.count)
		var issues = {}
		for i in (1 if herd else int(g.count)):
			var p = prev if herd else prev+Ops.offset(g,i)
			var terrain = surface(p)
			if terrain:
				issues[terrain] = true
			if not g.get("reserve",false):
				for k in used:
					if used[k].time==g.get("arrival_s",0) and used[k].p.distance_to(p)<12:
						issues["overlap with "+k] = true
				used[id+" #"+str(i+1)] = {"p":p,"time":g.get("arrival_s",0)}
		if issues:
			messages.append(id+" • deployment • "+", ".join(issues.keys()))
		for j in g.orders.size():
			var o = g.orders[j]
			if not o.has("to"):
				continue
			var next = doc.point(o.to)
			var hazard = first_hazard(prev,next)
			if hazard:
				messages.append("%s • leg %d • %s near %d, %d" % [id,j+1,hazard.issue,hazard.point.x,hazard.point.y])
			prev = next
		if messages.size()>=24:
			messages.append("Further warnings hidden.")
			break
	if messages.is_empty():
		messages.append("No placement or route warnings at the sampled points.")
	return "\n".join(messages)


static func _roads(box):
	var roads = []
	for f in Terrain.zone_data.get("roads",[])+Terrain.zone_data.get("features",[]):
		if f is Dictionary and f.get("type","road")=="road" and f.has("pts"):
			roads.append(f.pts)
	var main = []
	var extent = Terrain.zone_data.get("road_z",[-15700,15700])
	for z in range(maxi(box.position.y,extent[0]),mini(box.end.y,extent[1]),45):
		main.append([Terrain.road_x(z),z])
	roads.append(main)
	return roads


static func _waterways(box):
	# Use the terrain version's authored centre lines. A sparse height grid alone
	# cannot distinguish a dry valley from a thin river between sample points.
	var lines = Terrain.zone_data.get("rivers",[])
	if lines.is_empty():
		lines = Terrain.zone_data.get("features",[]).filter(func(f): return f is Dictionary and f.get("type")=="river")
	var out = []
	for line in lines:
		if not line is Dictionary or not line.has("pts"):
			continue
		var segments = []
		for i in range(1,line.pts.size()):
			var a = line.pts[i-1]
			var b = line.pts[i]
			if box.intersects(Rect2(Vector2(a[0],a[1]),Vector2.ZERO).expand(Vector2(b[0],b[1])).grow(1)):
				segments.append([a,b])
		if segments:
			out.append({"name":line.get("name",""),"half_width_m":line.get("hw"),"segments":segments})
	return out


# Compact evidence for the planner. A narrow section here is a candidate for
# review, never a claim that a bridge, lane or approach is safely passable.
static func context(center,doc):
	var box = Rect2(center-Vector2(2200,2200),Vector2(4400,4400))
	var roads = []
	var narrow = []
	var samples = 0
	for line in _roads(box):
		var last = Vector2.INF
		var segment = []
		for i in range(1,line.size()):
			var a = Vector2(line[i-1][0],line[i-1][1])
			var b = Vector2(line[i][0],line[i][1])
			if not box.intersects(Rect2(a,Vector2.ZERO).expand(b).grow(1)):
				if segment:
					roads.append(segment)
					segment = []
				last = Vector2.INF
				continue
			var n = maxi(1,ceili(a.distance_to(b)/150))
			var side = (b-a).normalized().orthogonal()
			for j in n+1:
				var p = a.lerp(b,float(j)/n)
				if not box.has_point(p) or p.distance_to(last)<145 or maxf(absf(p.x),absf(p.y))>Terrain.HALF:
					continue
				last = p
				var at = [roundi(p.x),roundi(p.y)]
				var issue = surface(p)
				segment.append([at[0],at[1],issue])
				var left = surface(p-side*90)
				var right = surface(p+side*90)
				if left and right and not issue and narrow.size()<12:
					narrow.append([at,left,right])
				samples+=1
				if samples>=128:
					break
			if samples>=128:
				break
		if segment:
			roads.append(segment)
		if samples>=128:
			break
	return {"focus":[roundi(center.x),roundi(center.y)],"nearby_road_segments_x_z_hazard":roads,"waterways":_waterways(box),
		"possible_chokepoints_xz_and_flank_hazards_90m":narrow,"existing_plan_warnings":report(doc)}


static func route(start: Vector2,goal: Vector2,road_bias: bool):
	# Bound the work per leg. Do not cut diagonally across impassable cells.
	var step = clampf(start.distance_to(goal)/100,30,350)
	var box = Rect2(start,Vector2.ZERO).expand(goal).grow(maxf(750,step*18))
	var dim = Vector2i((box.size/step).ceil())+Vector2i.ONE
	var grid = AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO,dim)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var road = {}
	for line in _roads(box):
		for i in range(1,line.size()):
			var a = Vector2(line[i-1][0],line[i-1][1])
			var b = Vector2(line[i][0],line[i][1])
			if not box.intersects(Rect2(a,Vector2.ZERO).expand(b).grow(2)):
				continue
			var n = maxi(1,ceili(a.distance_to(b)/(step*0.45)))
			for j in n+1:
				road[Vector2i(((a.lerp(b,float(j)/n)-box.position)/step).round())] = true
	for y in dim.y:
		for x in dim.x:
			var cell = Vector2i(x,y)
			var p = box.position + Vector2(cell)*step
			var block = surface(p)
			if block:
				grid.set_point_solid(cell)
				continue
			var cover = Terrain.zone_at(p.x,p.y)
			var cost = 1.0 if road.has(cell) else ((4.0 if road_bias else 1.0)+cover.a*2.5)
			grid.set_point_weight_scale(cell,cost)
	var src = Vector2i(((start-box.position)/step).round())
	var end = Vector2i(((goal-box.position)/step).round())
	if surface(start) or surface(goal):
		return []
	grid.set_point_solid(src,false)
	grid.set_point_solid(end,false)
	# Recheck compressed, rounded turns and both exact endpoints. If a leg is
	# unsafe, exclude its nearest intermediate cell and try another path.
	for attempt in 12:
		var path = grid.get_id_path(src,end)
		if path.is_empty():
			break
		var out = []
		for i in range(1,path.size()-1):
			if path[i]-path[i-1]!=path[i+1]-path[i]:
				out.append((box.position+Vector2(path[i])*step).round())
		out.append(goal)
		var prev = start
		var hazard = {}
		for point in out:
			hazard = first_hazard(prev,point)
			if hazard:
				break
			prev = point
		if hazard.is_empty():
			return out
		if path.size()<3:
			break
		var nearest = path[1]
		var dist = INF
		for i in range(1,path.size()-1):
			var d = (box.position+Vector2(path[i])*step).distance_squared_to(hazard.point)
			if d<dist:
				dist=d
				nearest=path[i]
		grid.set_point_solid(nearest)
	return []


static func reroute(doc,prefer_roads):
	var g = doc.current()
	if not g:
		return "Select a group with a route."
	var start = doc.point(g.at)
	var commands = []
	var legs = 0
	for o in g.orders:
		if not o.has("to"):
			commands.append(o)
			continue
		var target = doc.point(o.to)
		var path = route(start,target,prefer_roads)
		if not path:
			return "No dry route found for movement leg %d. Try another crossing or move the endpoints." % (legs+1)
		for i in path.size():
			commands.append({"do":o.do,"to":o.to if i==path.size()-1 else doc.coords(path[i])})
		start = target
		legs+=1
	if not legs:
		return "Draw a route on the map first."
	var before = doc.snapshot()
	g.orders = commands
	doc.record(before)
	return "Updated %d legs. Check the route and use Undo to revert." % legs
