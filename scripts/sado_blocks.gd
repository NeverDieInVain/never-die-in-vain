extends RefCounted
## Low shop streets and fishing households along the edges of Sado's big
## blocks. The public roads, civic compounds and playing fields stay clear.
## Work after the normal town is laid out, with independent random streams.
const P := preload("res://scripts/city_plan.gd")


static func fill(cp: CityPlan) -> void:
	var bay := cp.id == "sado_mano"
	var taken := {}
	for bi in cp.blocks.size():
		var b := cp.blocks[bi]
		if b.zone != "wide" or b.court or b.yard_kind not in ["apron","lawn","meadow"]:
			continue
		var at := P._box(b.lot).get_center()-cp.centre
		if bay:
			# Shore road, east market, inland school route and western neighbourhood.
			at = Vector2(at.dot(Vector2(0.6,0.8)),at.dot(Vector2(0.8,-0.6)))
			if not (Rect2(-1230,-1060,2260,930).has_point(at)
					or Rect2(-470,185,1030,680).has_point(at)
					or Rect2(-1470,-85,690,710).has_point(at)):
				continue
		elif at.y < -475 or at.x > 480:
			continue  # freight lanes and open quay
		taken[bi] = []
	for bl in cp.bldgs:
		if taken.has(bl.block):
			taken[bl.block].append(bl)
	for rows in [cp.isles,cp.paths]:
		for row in rows:
			if taken.has(row[1]):
				var keep := P.Bldg.new()
				keep.poly = row[0]
				taken[row[1]].append(keep)
	var plots := {}
	var start := cp.bldgs.size()
	for bi: int in taken:
		var block := cp.blocks[bi]
		var r := RandomNumberGenerator.new()
		r.seed = cp.seed * 307 + bi * 139
		var sides := cp._sides_longest(block.lot)
		for edge in sides.slice(0,3 if block.yard_kind == "meadow" else 2):
			var a: Vector2 = edge[0]
			var z: Vector2 = edge[1]
			var span := a.distance_to(z)
			if span < 64.0:
				continue
			var ax := a.direction_to(z)
			var inward := P._left(ax)
			# Short terraces follow the old plot lines, then change bearing
			# at a gap. The gaps also give a view into the yard.
			var cursor := r.randf_range(6.0,21.0)
			while cursor < span-21.0:
				var shops := r.randf() < (0.54 if block.yard_kind == "apron" else 0.21)
				var slope := r.randf_range(-0.14,0.14)
				var depth := r.randf_range(4.0,9.0)
				var members := r.randi_range(3,6)
				for k in members:
					var bl := P.Bldg.new()
					bl.block = bi
					bl.kind = 15 if shops and r.randf()<0.76 else (4 if r.randf()<0.69 else 3)
					bl.w = r.randf_range(8.1,12.6)
					bl.d = r.randf_range(8.3,11.4)
					bl.h = r.randf_range(4.8,5.9) if bl.kind == 3 else r.randf_range(7.2,10.1)
					var along := cursor+bl.w*0.5
					cursor += bl.w + r.randf_range(1.9,3.6)
					if cursor > span-5.0:
						break
					var face := inward.rotated(slope+r.randf_range(-0.03,0.03))
					bl.yaw = atan2(face.x,face.y)
					var offset := maxf(3.5,depth-(k-members*0.5)*slope*12.0)
					bl.c = a+ax*along+inward*(offset+bl.d*0.5)
					var side := Vector2(face.y,-face.x)
					# Include the eaves and entrance, in addition to the solid.
					var keep := P._rect(bl.c-face*1.1,side,face,bl.w+1.9,bl.d+4.4)
					if not P._fits(keep,block.lot,taken[bi]):
						continue
					bl.poly = P._rect(bl.c,side,face,bl.w,bl.d)
					cp.bldgs.append(bl)
					taken[bi].append(bl)
					# Keep an entrance strip on the grass verge. Don't lay
					# one over an existing cross path or a planted island.
					var pad := P.Bldg.new()
					pad.poly = P._rect(bl.c-face*(bl.d*0.5+1.5),side,face,bl.w*0.78,2.9)
					cp.drives.append([pad.poly,bi,"c"])
					taken[bi].append(pad)
					var cell := Vector2i((bl.c/32.0).floor())
					if not plots.has(cell):
						plots[cell] = []
					plots[cell].append(P._rect(bl.c-face,side,face,bl.w+5.0,bl.d+7.0))
				cursor += r.randf_range(10.0,23.0)
	# Remove only planting that would now be inside a new house or gateway.
	for i in range(cp.trees.size()-1,-1,-1):
		var q: Vector2 = cp.trees[i][0]
		if _occupied(plots,q):
			cp.trees.remove_at(i)
	LogBatch.out("SADO %s: %d small buildings in %d mixed blocks" % [cp.id,cp.bldgs.size()-start,taken.size()])


static func _occupied(plots: Dictionary, q: Vector2) -> bool:
	var cell := Vector2i((q/32.0).floor())
	for x in range(cell.x-1,cell.x+2):
		for z in range(cell.y-1,cell.y+2):
			for poly in plots.get(Vector2i(x,z),[]):
				if Geometry2D.is_point_in_polygon(q,poly):
					return true
	return false
