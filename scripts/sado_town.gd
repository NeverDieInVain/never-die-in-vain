extends RefCounted
## Sado's streetscape. Lines run along the pavement, never across a road.
## Small fittings use the same live Building Detail range as the ferry berths.
const STRUCTURE := preload("res://scripts/defence_meshes.gd")
const SLATE := Color(0.062,0.076,0.086)
const CONCRETE := Color(0.38,0.37,0.34)
const PORCELAIN := Color(0.78,0.80,0.73)
const VERMILION := Color(0.73,0.095,0.035)
const CEDAR := Color(0.27,0.115,0.058)
const BRASS := Color(0.81,0.55,0.18)
const CELL := 560.0


# Culling is by neighbourhood. A destroyed instance goes far underground,
# so keep the original bounds instead of letting a hidden slot move the cell.
class LocalBatch extends MultiMeshInstance3D:
	var radius := 0.0
	var detail_scale := 1.0
	func _ready() -> void:
		Game.quality_changed.connect(_range)
		_range()

	func _range() -> void:
		visibility_range_end = radius + minf(3200, float(Game.gfx("buildings")) * detail_scale)
		visibility_range_end_margin = 36.0


static func _batch(p: Props, label: String, mesh: Mesh, mat: Material, xfs: Array, scale: float, custom := [], tintable := false) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.use_custom_data = not custom.is_empty()
	mm.use_colors = tintable
	mm.instance_count = xfs.size()
	var bb: AABB = xfs[0] * mesh.get_aabb()
	for i in xfs.size():
		mm.set_instance_transform(i,xfs[i])
		if tintable:
			mm.set_instance_color(i,Color.WHITE)
		if not custom.is_empty():
			mm.set_instance_custom_data(i,custom[i])
		bb = bb.merge(xfs[i]*mesh.get_aabb())
	var n := LocalBatch.new()
	n.name = label
	n.multimesh = mm
	n.custom_aabb = bb.grow(3.0)
	n.radius = bb.size.length()*0.5
	n.detail_scale = scale
	n.material_override = mat
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(n)
	return mm


# One pooled mesh per kind and region. Keep every wreck for return visits,
# while only drawing the cells near the camera. Prewarm before any ram.
static func _ground(p: Props, gr: CityGrade, ids: Array, light: bool) -> void:
	var shadows := {}
	var wrecks := {}
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/sado_contact.gdshader")
	mat.set_shader_parameter("fracture",preload("res://assets/seawall/rubble_concrete.png"))
	for id: int in ids:
		var box: AABB = p.tree_solids[id]
		var at := box.get_center()
		var key := Vector2i(floori(at.x/1100.0),floori(at.z/1100.0))
		var wk := Vector3i(key.x,key.y,p.prop_kind[id])
		if not wrecks.has(wk):
			wrecks[wk] = []
		wrecks[wk].append(id)
		if not shadows.has(key):
			shadows[key] = [[],[],[]]
		var row: Array = shadows[key]
		var half_size := Vector2(p.prop_hx[id],p.prop_hz[id])
		# Solve reach = 0.58 * (half-width + reach), as in the shader.
		var reach := clampf(minf(half_size.x,half_size.y)*0.58/0.42,3.0,13.0)
		var ext := half_size + Vector2.ONE * reach
		var b := Basis(Vector3.UP,p.prop_yaw[id]).scaled_local(Vector3(ext.x*2,1,ext.y*2))
		at.y = box.position.y + 0.5
		var levels := Color()
		for k in 4:
			var v := at + b * Vector3(0.5 if k%2 else -0.5,0,0.5 if k>=2 else -0.5)
			levels[k] = gr.lot_h(Vector2(v.x,v.z)) + 0.105 - at.y
		row[0].append(Transform3D(b,at))
		row[1].append(levels)
		row[2].append(id)
	for key in shadows:
		var row: Array = shadows[key]
		var mm := _batch(p,"SadoShade",plane,mat,row[0],4.0,row[1],true)
		for i in row[2].size():
			p.town_shade[row[2][i]] = [mm,i]
	var rubble := ShaderMaterial.new()
	rubble.shader = preload("res://shaders/sado_rubble.gdshader")
	rubble.set_shader_parameter("fracture",preload("res://assets/seawall/rubble_concrete.png"))
	for key: Vector3i in wrecks:
		var group: Array = wrecks[key]
		var bounds: AABB = p.tree_solids[group[0]]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		# The stock mesh holds three shells. On smaller GPUs, submit one,
		# chosen per kind and cell. The hit direction still mirrors the spill.
		var variant := -1
		if light:
			variant = posmod(key.x + 2*key.y + key.z, Props.WRECK_VARIANTS)
			mm.set_meta("fixed_variant",variant)
		mm.mesh = p._wreck_mesh_cached(key.z,variant)
		# These slots belong only to this cell, not the global wreck pool.
		p._kind_count[key.z] -= group.size()
		mm.use_custom_data = true
		mm.instance_count = group.size()
		mm.set_instance_transform(0,p._hidden)
		mm.visible_instance_count = 0
		for id in group:
			bounds = bounds.merge(p.tree_solids[id])
			p.town_wrecks[id] = mm
		var n := LocalBatch.new()
		n.name = "SadoRubble"
		# A slot appears once at its final pose. Never blend it from an
		# unused slot's zero transform, tint or variant.
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		n.multimesh = mm
		n.custom_aabb = bounds.grow(90.0)
		n.radius = n.custom_aabb.size.length()*0.5
		n.detail_scale = 6.0
		n.material_override = rubble
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.add_child(n)


static func build(p: Props, cp: CityPlan, gr: CityGrade, ids: Array, cars := true) -> void:
	var cells := {}
	var runs := 0
	# Front gardens and small shops also occupy some avenue blocks.
	# Restrict the new lines to the inhabited side of those blocks.
	var fronts := {}
	for house in cp.bldgs:
		if cp.blocks[house.block].zone == "wide" and house.kind in [Props.KIND_HOUSE1,Props.KIND_HOUSE2,Props.KIND_SHOP]:
			if not fronts.has(house.block):
				fronts[house.block] = PackedVector2Array()
			fronts[house.block].append(house.c)
	for bi in cp.blocks.size():
		var b := cp.blocks[bi]
		if "precinct" in b.yards:
			_precinct(p, cp, b, gr, ids)
		if not fronts.has(bi) and b.zone not in ["mid","outer","suburb"]:
			continue
		# Use the long fronts of built-up blocks. End before each crossing.
		for side in cp._sides_longest(b.lot).slice(0, 2):
			var a: Vector2 = side[0]
			var end: Vector2 = side[1]
			var size := a.distance_to(end)
			if size < 85.0:
				continue
			if fronts.has(bi):
				var occupied := false
				for home: Vector2 in fronts[bi]:
					if home.distance_squared_to(Geometry2D.get_closest_point_to_segment(home,a,end)) < 32.0*32.0:
						occupied = true
						break
				if not occupied:
					continue
			var axis := a.direction_to(end)
			var out := -CityPlan._left(axis)
			var start := a + axis * 14.0 + out * 3.1
			var span := size - 28.0
			var count := maxi(1, roundi(span / 41.0))
			var posts := PackedVector3Array()
			for k in count+1:
				var point := start + axis * (span * k / count)
				# A crossarm extends 1.45 m in either direction.
				if not Geometry2D.is_point_in_polygon(point + out*1.6, b.kerb) or Geometry2D.is_point_in_polygon(point - out*1.6, b.lot):
					break
				posts.append(Vector3(point.x, gr.pav_h(point,b.edges,gr.bnodes[bi]), point.y))
			if posts.size() != count+1:
				continue
			var key := Vector2i(((a + end) * 0.5 / CELL).floor())
			if not cells.has(key):
				cells[key] = [[],[],[],[]]
			_run(p, cells[key], posts, Vector3(out.x,0,out.y))
			runs += 1
	var light: bool = Game.gfx_sel.get("models","") in ["potato","low"]
	_fronts(p,cp,gr,ids,light)
	_street(p,cp,ids,light)
	var pole := _pole(light)
	var wire := _wire(light)
	var mat := PropDetail.vc("metal",2.0)
	for key in cells:
		var cell: Array = cells[key]
		var mm := _batch(p,"SadoLines_"+cp.id+"_%d_%d" % [key.x,key.y],pole,mat,cell[0],1.45)
		p._attach(mm,cell[1],cell[0])
		var wm := _batch(p,"SadoWires",wire,mat,cell[2],1.0)
		for i in cell[3].size():
			for id in cell[3][i]:
				if not p._pole_wires.has(id):
					p._pole_wires[id] = []
				p._pole_wires[id].append([wm,i])
	_bayside(p,cp,gr,light,cars and not "--no-city-cars" in OS.get_cmdline_user_args())
	_signals(p,cp,gr,light)
	_ground(p,gr,ids,light)
	LogBatch.out("SADO %s: %d utility runs in %d neighbourhoods" % [cp.id,runs,cells.size()])


# Use the parent building's nominal units. Each of these sets is one mesh
# for the district, with a slot per wing. Only the named courts use them.
const INK := Color(0.035,0.072,0.116)
const JADE := Color(0.075,0.225,0.235)
const SAND := Color(0.69,0.65,0.54)
const ALLOY := Color(0.42,0.48,0.49)
const HOTEL := 0
const OFFICES := 1
const BRICK := 2
const HALL := 3
const AUCTION := 4

static func _fronts(p: Props, cp: CityPlan, gr: CityGrade, ids: Array, light: bool) -> void:
	var groups := {}
	var courts := {}
	for i in cp.bldgs.size():
		var bl := cp.bldgs[i]
		if not cp.blocks[bl.block].court:
			continue
		if not courts.has(bl.block):
			courts[bl.block] = []
		courts[bl.block].append(bl)
		var id: int = ids[i]
		var kind := int(p.prop_kind[id])
		var kit := OFFICES
		match kind:
			Props.KIND_GLASS:
				kit = HOTEL
			Props.KIND_HALL:
				kit = HALL
			Props.KIND_WAREHOUSE:
				kit = AUCTION
			Props.KIND_FLATS:
				if bl.style == 0:
					continue
				if bl.style == 2:
					kit = BRICK
			_:
				continue
		if not groups.has(kit):
			groups[kit] = [[],[]]
		var base := Vector3(bl.c.x,p.tree_solids[id].position.y + 0.5,bl.c.y)
		var ratio: Vector3 = Vector3(bl.w,bl.h,bl.d)/p._nominal(kind)
		groups[kit][0].append(Transform3D(Basis(Vector3.UP,bl.yaw).scaled_local(ratio),base))
		groups[kit][1].append(id)
	_forecourts(p,cp,gr,courts)
	for kit in groups:
		var m := STRUCTURE.MB.new()
		match kit:
			HOTEL:
				_hotel(m,light)
			OFFICES, BRICK:
				_office(m,kit == BRICK,light)
			HALL:
				_hall(m,light)
			AUCTION:
				_bays(m,light)
		var row: Array = groups[kit]
		var label := "SadoFront_%s_%d" % [cp.id,kit]
		var mm := _batch(p,label,m.commit(),PropDetail.vc("rough",2.0),row[0],3.0)
		for i in row[1].size():
			p.town_fronts[row[1][i]] = [mm,i]


# Small lots share three types of gate and three shop fronts. Their slots
# use the building's exact pose and the same damage path as a hotel sign.
static func _street(p: Props, cp: CityPlan, ids: Array, light: bool) -> void:
	var batches := {}
	var meshes := {}
	for i in cp.bldgs.size():
		var b := cp.bldgs[i]
		if b.kind not in [Props.KIND_HOUSE1,Props.KIND_HOUSE2,Props.KIND_SHOP]:
			continue
		var shop := b.kind == Props.KIND_SHOP
		var pick := posmod(roundi(b.c.x*13.0)+roundi(b.c.y*43.0),37)
		if pick < (4 if shop else 7):
			continue
		var kit := (3 if shop else 0) + pick%3
		var block := cp.blocks[b.block]
		if not shop and block.zone == "suburb" and block.yard_kind == "lawn" and Geometry2D.is_point_in_polygon(b.c,block.yard):
			kit = 6 + pick%2
		var cell := Vector3i(floori(b.c.x/640.0),floori(b.c.y/640.0),kit)
		if not batches.has(cell):
			batches[cell] = [[],[]]
		var id: int = ids[i]
		var scale := Vector3(b.w,b.h,b.d)/p._nominal(b.kind)
		var at := Vector3(b.c.x,p.tree_solids[id].position.y+0.5,b.c.y)
		batches[cell][0].append(Transform3D(Basis(Vector3.UP,b.yaw).scaled_local(scale),at))
		batches[cell][1].append(id)
	var mat := PropDetail.vc("rough",2.0)
	for cell: Vector3i in batches:
		if not meshes.has(cell.z):
			var m := STRUCTURE.MB.new()
			if cell.z >= 6:
				_lane_gate(m,cell.z==6,light)
			elif cell.z < 3:
				_garden(m,cell.z,light)
			else:
				_store(m,cell.z-3,light)
			meshes[cell.z] = m.commit()
		var row: Array = batches[cell]
		var name := "SadoStreet_%s_%d_%d_%d" % [cp.id,cell.x,cell.y,cell.z]
		var mm := _batch(p,name,meshes[cell.z],mat,row[0],1.25)
		for i in row[1].size():
			p.town_fronts[row[1][i]] = [mm,i]


# Long driveways down the side lanes. Each low wall runs along one
# property line and turns back to frame the entrance, leaving its car pad free.
static func _lane_gate(m: STRUCTURE.MB, hedge: bool, light: bool) -> void:
	var side := 1.0 if hedge else -1.0
	m.block(Vector3(4.5*side,-0.26,-7.27),0,Vector3(0.28,1.31,6.06),CONCRETE)
	m.block(Vector3(4.5*side,1.05,-7.27),0,Vector3(0.39,0.11,6.19),SLATE)
	m.block(Vector3(3.24*side,-0.27,-10.14),0,Vector3(2.22,1.09,0.26),CONCRETE)
	m.block(Vector3(2.1*side,-0.28,-10.15),0,Vector3(0.42,1.65,0.46),ALLOY)
	if hedge:
		m.block(Vector3(3.6,0,-7.35),0,Vector3(1.35,1.59,4.86),Color(0.079,0.19,0.068))
		m.block(Vector3(3.5,0.04,-5.6),0,Vector3(1.74,2.14,1.7),Color(0.106,0.238,0.073))
	else:
		m.block(Vector3(-4.5,1.16,-7.34),0,Vector3(0.15,0.63,5.8),CEDAR)
		m.block(Vector3(-3.13,0,-5.08),0,Vector3(1.68,0.87,0.95),PORCELAIN)
	if not light:
		m.block(Vector3(2.1*side,0.94,-10.43),0,Vector3(0.34,0.26,0.14),VERMILION)
		for z in [-5.45,-7.47,-9.47]:
			m.block(Vector3(4.5*side,0,z),0,Vector3(0.42,1.21,0.23),SAND)


static func _garden(m: STRUCTURE.MB, kit: int, light: bool) -> void:
	# Entrance on the left. Low block walls, tiled coping and a clipped hedge.
	var h := 0.62 if kit == 1 else 1.12
	var z := -5.25 if kit == 2 else -5.65
	m.block(Vector3(1.78,-0.3,z),0,Vector3(5.94,h+0.3,0.25),CONCRETE)
	m.block(Vector3(1.78,h,z),0,Vector3(6.06,0.11,0.39),SLATE)
	m.block(Vector3(-1.33,-0.31,z),0,Vector3(0.5,1.83,0.52),SAND)
	if kit == 2:
		m.block(Vector3(1.82,1.23,z),0,Vector3(5.7,0.53,0.14),CEDAR)
		m.block(Vector3(-4.5,-0.32,z),0,Vector3(0.51,1.82,0.52),SAND)
	else:
		var shrub := Color(0.115,0.24,0.086) if kit == 0 else Color(0.065,0.15,0.064)
		m.block(Vector3(2.1,0.1,z+0.64),0,Vector3(4.9,1.52 if kit == 0 else 1.16,0.94),shrub)
		m.block(Vector3(3.62,0.12,z+0.57),0,Vector3(1.26,1.88,0.86),shrub.lightened(0.045))
	if not light:
		m.block(Vector3(-1.33,0.97,z-0.3),0,Vector3(0.39,0.28,0.14),VERMILION)
		m.block(Vector3(-1.33,1.53,z),0,Vector3(0.55,0.085,0.56),SLATE)
		for x in [0.65,2.7,4.7]:
			m.block(Vector3(x,0.0,z-0.08),0,Vector3(0.16,h,0.21),ALLOY)


static func _store(m: STRUCTURE.MB, kit: int, light: bool) -> void:
	# Split noren, two timber jambs and a projecting sign over the pavement.
	var cloth: Color = [INK,Color(0.48,0.073,0.038),JADE][kit]
	var x := -3.86 if kit == 1 else 3.86
	for side in [-1,1]:
		m.block(Vector3(2.27*side,-0.18,-4.33),0,Vector3(0.16,2.75,0.23),CEDAR)
	m.block(Vector3(0,2.39,-4.43),0,Vector3(4.9,0.10,0.14),CEDAR)
	for j in 5:
		var u := (j-2)*0.87
		var y := 1.62+0.04*(j%2)
		m.quad(Vector3(u-0.404,y,-4.51),Vector3(u+0.404,y,-4.51),Vector3(u+0.404,2.4,-4.45),Vector3(u-0.404,2.4,-4.45),cloth,Vector3.FORWARD)
	m.block(Vector3(x,4.7,-4.70),0,Vector3(0.32,2.42,1.52),cloth)
	for side in [-1,1]:
		for j in 3:
			# Three pale lozenges on the blade sign, legible from either kerb.
			var y := 5.19+j*0.70
			var a: float = x+side*0.17
			m.quad(Vector3(a,y+0.26,-4.81),Vector3(a,y,-4.51),Vector3(a,y-0.26,-4.81),Vector3(a,y,-5.11),PORCELAIN,Vector3.RIGHT*side)
	if kit == 1:
		m.block(Vector3(x,0,-4.55),0,Vector3(1.14,1.85,0.8),VERMILION)
		m.block(Vector3(x,0.97,-4.967),0,Vector3(1.0,0.72,0.05),PORCELAIN)
		m.block(Vector3(x,0.19,-4.967),0,Vector3(0.86,0.23,0.05),INK)
		if not light:
			for j in 6:
				m.block(Vector3(x-0.38+j*0.15,1.07,-5.005),0,Vector3(0.11,0.46,0.038),[BRASS,JADE,VERMILION][j%3])
	else:
		m.block(Vector3(-x,0,-4.65),0,Vector3(1.44,0.74,0.78),CEDAR if kit == 0 else BRASS)
		m.block(Vector3(-x,0.74,-4.65),0,Vector3(1.25,0.055,0.60),PORCELAIN)
	if not light:
		m.prism(Vector3(-2.62,1.46,-5.12),Vector3(-2.62,2.36,-5.12),0.28,0.29,8,VERMILION)
		m.block(Vector3(-2.62,2.34,-5.12),0,Vector3(0.28,0.43,0.24),INK)
		m.block(Vector3(x,4.59,-4.70),0,Vector3(0.38,0.09,1.56),SLATE)


# Forecourt paint belongs to the ground, so it can survive a ram without
# leaving a standing prop. Keep each run inside the apron, off trees and
# neighbouring wings. One opaque mesh per neighbourhood, no decals.
static func _forecourts(p: Props, cp: CityPlan, gr: CityGrade, courts: Dictionary) -> void:
	var cells := {}
	var parked := 0
	for bed in cp.isles:
		if courts.has(bed[1]):
			var island := CityPlan.Bldg.new()
			island.poly = bed[0]
			courts[bed[1]].append(island)
	for bi: int in courts:
		var yard := cp.blocks[bi].yard
		var taken: Array = courts[bi]
		var key := Vector2i((cp.blocks[bi].centre / 950.0).floor())
		if not cells.has(key):
			cells[key] = STRUCTURE.MB.new()
		for wing: CityPlan.Bldg in taken.duplicate():
			if wing.kind == 0:
				continue  # planting bed
			var ax := Vector2(cos(wing.yaw),-sin(wing.yaw))
			var normal := CityPlan._left(ax)
			var freight := wing.kind == 14
			var rows := 0
			for outward: Vector2 in [-normal,normal,ax,-ax]:
				var end := absf(outward.dot(ax)) > 0.5
				if end and wing.kind == 12:
					continue  # public entrance under the hall's gable
				var half := (wing.w if end else wing.d) * 0.5
				var along := CityPlan._left(outward)
				var count := clampi(floori((wing.d if end else wing.w)/3.2),5,11)
				var length := count*2.8
				# Leave room beneath the canopy and a clear approach lane.
				var mid := wing.c + outward * (half + 9.0)
				var space := CityPlan.Bldg.new()
				space.poly = CityPlan._rect(mid,along,outward,length+2.0,11.6)
				if not CityPlan._fits(space.poly,yard,taken):
					continue
				taken.append(space)
				var start := mid - outward*4.4 - along*length*0.5
				_paint_row(cells[key],gr,start,along,outward,count,freight)
				# CityBuild places the cars next. Reuse a few driveway slots,
				# keeping the same model, colour and total instance count.
				if not freight and rows == 0:
					var pairs := posmod(roundi(wing.c.x + wing.c.y),3)
					for j in pairs:
						var index := parked*6 + 3
						if index >= cp.cars.size():
							break
						var pick := int(cp.cars[index][2])
						var bay := 1 + pick%2 if j == 0 else count-2-pick%2
						var at := start + along*(bay+0.5)*2.8 + outward*2.7
						cp.cars[index] = [at,atan2(outward.x,outward.y) + PI*(pick%2),pick]
						parked += 1
				rows += 1
				if rows == 2:
					break
	LogBatch.out("SADO %s: %d of %d parked cars in forecourts" % [cp.id,parked,cp.cars.size()])
	for key in cells:
		var m: STRUCTURE.MB = cells[key]
		if not m.v.is_empty():
			var label := "SadoPaint_%s_%d_%d" % [cp.id,key.x,key.y]
			_batch(p,label,m.commit(),PropDetail.vc("rough",2.0),[Transform3D.IDENTITY],1.0)


static func _paint_row(m: STRUCTURE.MB, gr: CityGrade, start: Vector2, ax: Vector2, out: Vector2, count: int, freight: bool) -> void:
	var col := BRASS if freight else PORCELAIN
	var span := ax * 2.8
	for i in count:
		var q := start + span*i
		_stripe(m,gr,q,q+span,col)
		if freight:
			var far := q + out*5.8
			_stripe(m,gr,far,far+span,col)
			_stripe(m,gr,q+out*0.21,far+span-out*0.21,col)
		else:
			_stripe(m,gr,q+out*0.13,q+out*5.35,col)
	if not freight:
		var q := start + span*count
		_stripe(m,gr,q+out*0.13,q+out*5.35,col)


static func _stripe(m: STRUCTURE.MB, gr: CityGrade, a: Vector2, b: Vector2, tint: Color) -> void:
	var side := a.direction_to(b).orthogonal()*0.12
	var v := PackedVector3Array()
	for q: Vector2 in [a-side,a+side,b+side,b-side]:
		v.append(Vector3(q.x,gr.lot_h(q)+0.065,q.y))
	m.quad(v[0],v[1],v[2],v[3],tint,Vector3.UP)


# Continuous eaves and projecting piers on the two hotels. The sign reads
# ホテル on both approaches. Solid strokes stay legible without font textures.
static func _hotel(m: STRUCTURE.MB, light: bool) -> void:
	for side in [-1.0,1.0]:
		m.block(Vector3(side*17.0,0,0),0,Vector3(0.72,14.76,2.15),JADE)
		m.block(Vector3(0,13.06,side*7.06),0,Vector3(30.8,1.28,0.29),INK)
		m.block(Vector3(0,14.34,side*7.05),0,Vector3(31.3,0.17,0.55),PORCELAIN)
		m.block(Vector3(0,0.86,side*7.17),0,Vector3(30.4,0.18,0.62),SAND)
		for i in [-1,1]:
			m.block(Vector3(i*13.9,0.14,side*7.07),0,Vector3(0.82,12.92,0.46),PORCELAIN)
		for y in ([6.95] if light else [3.8,6.95,10.1]):
			m.block(Vector3(0,y,side*7.19),0,Vector3(29.7,0.105,0.36),SAND)
			m.block(Vector3(side*17.13,y,0),0,Vector3(0.46,0.105,12.0),SAND)
		if not light:
			for x in [-9,-3,3,9]:
				m.block(Vector3(x,1.04,side*7.025),0,Vector3(0.24,12.0,0.24),ALLOY)
		_lettering(m,side)


static func _lettering(m: STRUCTURE.MB, side: float) -> void:
	var strokes := [
		[0,2,9,2],[4.6,0,4.6,9],[4.6,9,2.7,8.5],[2,4,0,7.5],[7,4,9,7.5],
		[13,1,20,1],[12,4,21,4],[17,4,16,7.4],[16.3,7.1,13.8,9],
		[25,1,24.8,6.5],[24.9,6.2,23,8.7],[28.4,0.3,28.4,8.6],[28.3,8.6,31.5,6.7],[31.3,6.8,33,4.6]]
	for s in strokes:
		var a := Vector2(s[0],s[1])
		var b := Vector2(s[2],s[3])
		var edge := (b-a).normalized().orthogonal()*0.55
		var q := PackedVector3Array()
		for v: Vector2 in [a-edge,a+edge,b+edge,b-edge]:
			q.append(Vector3((v.x-16.5)*0.41*side,14.13-v.y*0.095,side*7.235))
		m.quad(q[0],q[1],q[2],q[3],PORCELAIN,Vector3.BACK*side)
	# The towers scale vertically about 3.7 times as much as across.
	var disc := Vector3(-9.1*side,13.68,7.24*side)
	var rim := disc + Vector3(1.28,0,0)
	for k in range(1,13):
		var next := disc + Vector3(1.28*cos(k*TAU/12.0),0.35*sin(k*TAU/12.0),0)
		m.tri(disc,rim,next,VERMILION,Vector3.BACK*side)
		rim = next


# Long slab edges on the glazed wings, vertical concrete bays on brick.
static func _office(m: STRUCTURE.MB, brick: bool, light: bool) -> void:
	for side in [-1.0,1.0]:
		var z: float = side*7.04
		if brick:
			for x in ([-12,12] if light else [-12,-4,4,12]):
				m.block(Vector3(x,0,z),0,Vector3(0.68,14.38,0.29),SAND)
			m.block(Vector3(0,14.05,z),0,Vector3(34.3,0.26,0.42),SLATE)
		else:
			for y in ([2.1,13.9] if light else [2.1,6.1,10.0,13.9]):
				m.block(Vector3(0,y,z),0,Vector3(34.6,0.19,0.48),PORCELAIN)
				m.block(Vector3(side*17.13,y,0),0,Vector3(0.36,0.19,13.51),PORCELAIN)
			m.block(Vector3(-11.2*side,0,z),0,Vector3(2.1,14.32,0.28),JADE)
		m.box(Transform3D(Basis.IDENTITY,Vector3(1,1.32,side*7.48)),Vector3(12,0.17,1.06),INK,false)


static func _hall(m: STRUCTURE.MB, light: bool) -> void:
	# The long side already has an entrance. Give the blank gable end
	# a sheltered public entrance, with a recessed shadow and deep eaves.
	for side in [-1,1]:
		m.block(Vector3(side*17.04,0.35,0),0,Vector3(0.18,3.28,6.6),INK)
		m.box(Transform3D(Basis.IDENTITY,Vector3(side*17.86,3.78,0)),Vector3(2.02,0.28,9.6),JADE,false)
		for z in [-4,4]:
			m.block(Vector3(side*18.47,0,z),0,Vector3(0.29,3.65,0.22),SAND)
		if not light:
			for z in [-3,-1,1,3]:
				m.block(Vector3(side*17.19,0.32,z),0,Vector3(0.18,3.23,0.077),ALLOY)


static func _bays(m: STRUCTURE.MB, light: bool) -> void:
	# Covered unloading on both sides of the auction and freight sheds.
	for side in [-1,1]:
		m.box(Transform3D(Basis.IDENTITY,Vector3(0,5.66,side*11.03)),Vector3(30.2,0.23,2.2),SLATE,false)
		m.block(Vector3(0,5.11,side*12.13),0,Vector3(30.35,0.65,0.15),JADE)
		for x in [-14,-7,0,7,14]:
			m.block(Vector3(x,0,side*12.08),0,Vector3(0.22,5.57,0.23),ALLOY)
			if not light:
				m.block(Vector3(x,0,side*12.08),0,Vector3(0.26,1.26,0.27),BRASS)
				m.beam(Vector3(x,4.1,side*12.08),Vector3(x,5.55,side*10.3),0.15,ALLOY)


# Horizontal lamps and a pedestrian crossing plate. Position the entire
# fitting between the kerb and lot. Use the game's breakable pole registry
# so an impact takes the mast, arm, sign and lenses down together.
# Parking and street trees share the road's existing strip coordinates.
# The vehicles are scenery like the parked cars on the drives. No colliders,
# and no nodes per car. Leave all the through lanes and crossings clear.
static func _bayside(p: Props, cp: CityPlan, gr: CityGrade, light: bool, cars: bool) -> void:
	var groups := {}
	var trees := []
	var parked := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = cp.seed * 67 + 519
	for ei in cp.edges.size():
		var e := cp.edges[ei]
		if e.kind.w < 60 or e.ext_key != "" or cp.strips[ei].is_empty():
			continue
		var strip: Array = cp.strips[ei]
		var cum: PackedFloat32Array = strip[2]
		if cum.is_empty() or cum[-1] < 72.0:
			continue
		var length := cum[-1]
		var block_id := floori(length+0.5)
		var cut := cp._cut_of(ei,e.a)
		for i in 2:
			# Keep the 35 m frontages and 2.8 m stalls in sync with
			# city_street.gdshader, including the sign of UV.y.
			var side := i*7
			var shift := posmod(block_id+side*3,11)*19.0/11.0
			var row: PackedVector2Array = strip[i]
			var other: PackedVector2Array = strip[1-i]
			for j in ceili((length+shift)/35.0):
				var origin := j*35.0-shift
				if origin < 8.0 or origin+28.0 > length-12.0:
					continue
				var use := posmod(j*5+block_id+side,11)
				var k := clampi(cum.bsearch(origin+17.5)-1,0,cum.size()-2)
				if origin+5.0 < cum[k] or origin+30.0 > cum[k+1]:
					continue
				var dir := row[k].direction_to(row[k+1])
				var inward := CityPlan._left(dir) * (-1.0 if i == 0 else 1.0)
				if rng.randf() < 0.44:
					var sp := 4 if rng.randf() < 0.38 else 2
					for a in rng.randi_range(2,3):
						var u := inverse_lerp(cum[k],cum[k+1],origin+7.0+9.4*a)
						var q := row[k].lerp(row[k+1],u) - inward*1.7
						var height := rng.randf_range(6.3,9.6)
						trees.append([q.x,q.y,sp,height/float(Props.SPECIES_H[sp]),Color(0.86,0.92,0.78),rng.randf()*TAU])
				if not cars or use < 4 or use > 8 or rng.randf() > 0.63:
					continue
				var first := rng.randi_range(3,5)
				for spot in range(first,first+rng.randi_range(2,5)):
					if spot > first and rng.randf() < 0.29:
						continue
					var along := origin + (spot+0.5)*2.8
					if along < 22.0 or length-along < 22.0:
						continue
					var u := inverse_lerp(cum[k],cum[k+1],along)
					var q := row[k].lerp(row[k+1],u).lerp(other[k].lerp(other[k+1],u),13.0/e.kind.w)
					var at := Vector3(q.x,gr.strip_h(ei,cut+along,q)+0.04,q.y)
					var yaw := atan2(inward.x,inward.y) + rng.randf_range(-0.045,0.045)
					var kit := int(rng.randf() < 0.32)
					var cell := Vector3i(floori(q.x/850),floori(q.y/850),kit)
					if not groups.has(cell):
						groups[cell] = [[],[]]
					groups[cell][0].append(Transform3D(Basis(Vector3.UP,yaw+(PI if rng.randf()<0.5 else 0.0)),at))
					groups[cell][1].append(CityBuild._car_paint(rng.randi()%1000))
					parked += 1
	if not trees.is_empty() and not "--no-city-trees" in OS.get_cmdline_user_args():
		p.cosmetic_trees(p,trees)
	var models := [_kei(false,light),_kei(true,light)]
	for cell: Vector3i in groups:
		var batch: Array = groups[cell]
		var label := "SadoParking_%s_%d_%d_%d" % [cp.id,cell.x,cell.y,cell.z]
		var mm := _batch(p,label,models[cell.z],PropDetail.vc("metal",1.5),batch[0],1.0,[],true)
		for i in batch[1].size():
			mm.set_instance_color(i,batch[1][i])
	LogBatch.out("SADO %s: %d bay vehicles, %d verge trees" % [cp.id,parked,trees.size()])


# A short hatchback and a taller delivery van. Tinted in the same palette
# as the parked cars in the yards. Share the wheel blocks across the axle.
static func _kei(van: bool, light: bool) -> Mesh:
	var m := STRUCTURE.MB.new()
	var top := 1.88 if van else 1.48
	var back := -1.69 if van else -1.31
	var rim := Color(0.038,0.041,0.045)
	var glass := Color(0.095,0.145,0.19)
	m.box(Transform3D(Basis.IDENTITY,Vector3(0,0.57,0)),Vector3(1.66,0.68,3.61),Color.WHITE)
	for z in [-1.11,1.11]:
		m.box(Transform3D(Basis.IDENTITY,Vector3(0,0.24,z)),Vector3(1.70,0.48,0.53),rim)
	var end := 1.19 if van else 0.76
	var front := 1.5 if van else 1.34
	var half := 0.76 if van else 0.68
	var l := Vector3(-half,top,back)
	var r := Vector3(half,top,back)
	var a := Vector3(-half,top,end)
	var b := Vector3(half,top,end)
	m.quad_auto(l,r,b,a,Color.WHITE,Vector3.UP)
	m.quad_auto(a,b,Vector3(0.81,0.91,front),Vector3(-0.81,0.91,front),glass,Vector3.BACK)
	m.quad_auto(l,r,Vector3(0.81,0.91,-1.70),Vector3(-0.81,0.91,-1.70),glass,Vector3.FORWARD)
	for side in [-1.0,1.0]:
		var x: float = side*0.81
		var roof: float = side*half
		var normal: Vector3 = Vector3.RIGHT*side
		m.quad_auto(Vector3(x,0.91,-1.70),Vector3(x,0.91,front),Vector3(roof,top,end),Vector3(roof,top,back),glass,normal)
		if not light:
			m.box(Transform3D(Basis.IDENTITY,Vector3(0.58*side,0.66,-1.82)),Vector3(0.31,0.19,0.05),VERMILION)
			m.box(Transform3D(Basis.IDENTITY,Vector3(0.58*side,0.63,1.82)),Vector3(0.34,0.16,0.05),PORCELAIN)
			m.quad_auto(Vector3(x*1.015,0.91,-0.35),Vector3(x*1.015,0.91,-0.22),Vector3(roof*1.015,top,-0.22),Vector3(roof*1.015,top,-0.35),Color.WHITE,normal)
	return m.commit()


static func _signals(p: Props, cp: CityPlan, gr: CityGrade, light: bool) -> void:
	var cells := {}
	var signals := _signal_mesh(light)
	for ni in cp.nodes.size():
		var node := cp.nodes[ni]
		if node.edges.size() < 3:
			continue
		var major := false
		for ei in node.edges:
			major = major or cp.edges[ei].kind.w >= 60
		if not major and node.edges.size() < 4:
			continue
		for ei in node.edges:
			var e := cp.edges[ei]
			if e.ext_key != "" or e.kind.walk < 5.0:
				continue
			var strip: Array = cp.strips[ei]
			# The left verge of traffic coming into this junction.
			var line: PackedVector2Array = strip[0] if e.a == ni else strip[1]
			var a := line[0] if e.a == ni else line[-1]
			var end := line[1] if e.a == ni else line[-2]
			if a.distance_to(end) < 8.0:
				continue
			var toward := a.direction_to(end)
			var edge := a + toward*5.3
			var verge := CityPlan._left(toward)
			var q := edge + verge*4.1
			var pavement := false
			for b in cp.blocks:
				if ei not in b.edges:
					continue
				if Geometry2D.is_point_in_polygon(edge + verge*0.7,b.kerb) and Geometry2D.is_point_in_polygon(q + verge*0.75,b.kerb) and not Geometry2D.is_point_in_polygon(q + verge*0.75,b.lot):
					pavement = true
					break
			if not pavement:
				continue
			var post := Vector3(q.x,gr.pav_h(q,[ei],PackedInt32Array([ni])),q.y)
			var cell := Vector2i((q/880.0).floor())
			if not cells.has(cell):
				cells[cell] = [[],[]]
			var id := p._add_tree_solid(AABB(post-Vector3(0.5,0.35,0.5),Vector3(1,8.2,1)),Props.KIND_POLE,1.0)
			cells[cell][0].append(Transform3D(Basis(Vector3.UP,atan2(toward.x,toward.y)),post))
			cells[cell][1].append(id)
	for cell: Vector2i in cells:
		var row: Array = cells[cell]
		var label := "SadoSignal_%s_%d_%d" % [cp.id,cell.x,cell.y]
		var mm := _batch(p,label,signals,PropDetail.vc("metal",1.5),row[0],1.85)
		p._attach(mm,row[1],row[0])


static func _signal_mesh(light: bool) -> Mesh:
	var m := STRUCTURE.MB.new()
	m.prism(Vector3(0,-0.32,0),Vector3(0,7.5,0),0.18,0.105,4 if light else 7,ALLOY)
	m.block(Vector3(0,0,0),0,Vector3(0.38,1.2,0.38),SLATE)
	for h in [0.48,0.97]:
		if light:
			m.quad(Vector3(-0.19,h,0.208),Vector3(0.19,h,0.208),Vector3(0.19,h+0.18,0.208),Vector3(-0.19,h+0.18,0.208),BRASS,Vector3.BACK)
		else:
			m.block(Vector3(0,h,0),0,Vector3(0.41,0.18,0.41),BRASS)
	m.block(Vector3(1.42,6.55,0),0,Vector3(2.9,0.15,0.16),ALLOY)
	m.block(Vector3(2.02,6.2,0.13),0,Vector3(2.42,0.88,0.41),SLATE)
	var lenses := [Color(0.045,0.39,0.29),Color(0.57,0.30,0.058),Color(0.57,0.045,0.035)]
	for k in 3:
		var x := 1.25+k*0.77
		var at := Vector3(x,6.64,0.34)
		if light:
			# Opaque hexagonal insets on the face, no separate lens housings.
			var rim := at+Vector3.BACK*0.03
			for j in 6:
				m.tri(rim,rim+Vector3.RIGHT.rotated(Vector3.BACK,j*TAU/6.0)*0.278,rim+Vector3.RIGHT.rotated(Vector3.BACK,(j+1)*TAU/6.0)*0.278,lenses[k],Vector3.BACK)
		else:
			m.prism(at,at+Vector3.BACK*0.038,0.278,0.278,10,lenses[k])
			m.block(Vector3(x,6.94,0.49),0,Vector3(0.64,0.06,0.34),SLATE)
	# Blue crossing sign with the white Japanese triangular pedestrian motif.
	m.block(Vector3(0,3.12,0.24),0,Vector3(1.06,1.07,0.14),Color(0.05,0.18,0.55))
	m.tri(Vector3(-0.46,3.26,0.33),Vector3(0,4.08,0.33),Vector3(0.46,3.26,0.33),PORCELAIN,Vector3.BACK)
	# The pictogram is painted. Flat strokes also avoid intersecting the backing.
	var hip := Vector3(-0.04,3.55,0.35)
	var step := Vector3.RIGHT*0.049
	m.quad(hip-step,hip+step,Vector3(0.11,3.79,0.35),Vector3(0.01,3.79,0.35),INK,Vector3.BACK)
	for side in [-1,1]:
		var foot := Vector3(0.18*side,3.32,0.35)
		m.quad(hip-step,hip+step,foot+step,foot-step,INK,Vector3.BACK)
	m.quad(Vector3(-0.015,3.8,0.35),Vector3(0.10,3.8,0.35),Vector3(0.10,3.9,0.35),Vector3(-0.015,3.9,0.35),INK,Vector3.BACK)
	return m.commit()


static func _pole(light: bool) -> Mesh:
	var m := STRUCTURE.MB.new()
	var up := Vector3.UP
	m.prism(-up*0.35,up*12.5,0.235,0.155,4 if light else 6,CONCRETE)
	var arm := 12.24 if light else 11.9
	m.beam(Vector3(-1.45,arm,0),Vector3(1.45,arm,0),0.19,SLATE)
	if light:
		return m.commit()
	m.prism(Vector3(0.64,8.5,0),Vector3(0.64,9.85,0),0.49,0.49,6,Color(0.36,0.43,0.43))
	m.beam(up*8.4,Vector3(1.1,8.4,0),0.22,SLATE)
	for x in [-1.15,1.15]:
		m.prism(Vector3(x,11.99,0),Vector3(x,12.29,0),0.12,0.12,4,PORCELAIN)
	return m.commit()


static func _wire(light: bool) -> Mesh:
	var segments := 2 if light else 4
	var m := STRUCTURE.MB.new()
	for x in [-1.15,1.15]:
		var last := Vector3(x,12.29,0)
		for j in range(1,segments+1):
			var t := float(j)/segments
			var point := Vector3(x,12.29 - 4.2*t*(1.0-t),t)
			for across: Vector3 in [Vector3.UP,Vector3.RIGHT]:
				var d := across*0.042
				m.quad(last-d,last+d,point+d,point-d,SLATE,Vector3.RIGHT if across == Vector3.UP else Vector3.UP)
			last = point
	return m.commit()


# Use the game's pole IDs and wire links. Losing either end drops that span.
static func _run(p: Props, cell: Array, posts: PackedVector3Array, out: Vector3) -> void:
	var along := out.cross(Vector3.UP)
	var last := -1
	for i in posts.size():
		var post := posts[i]
		var id := p._add_tree_solid(AABB(post-Vector3(0.75,0.4,0.75),Vector3(1.5,13,1.5)), Props.KIND_POLE, 1.0)
		cell[0].append(Transform3D(Basis(out,Vector3.UP,along),post))
		cell[1].append(id)
		if last >= 0:
			cell[2].append(Transform3D(Basis(out,Vector3.UP,post-posts[i-1]),posts[i-1]))
			cell[3].append([last,id])
		last = id


# Give unique silhouettes the same swept collision, damage and wreck placement
# as their stock equivalents. Express vertices in the stock model's local units.
static func _landmark(p: Props, label: String, mb: STRUCTURE.MB, kind: int, at: Vector3, yaw: float, size: Vector3) -> int:
	var id := p._register_building(kind,at,yaw,size,CEDAR)
	var xf := Transform3D(Basis(Vector3.UP,yaw).scaled_local(size/p._nominal(kind)),at)
	var inv := xf.affine_inverse()
	var normal := xf.basis.transposed()
	for i in mb.v.size():
		mb.v[i] = inv * mb.v[i]
		mb.n[i] = (normal*mb.n[i]).normalized()
	var tint := Color(CEDAR.r,CEDAR.g,CEDAR.b,0.0)
	var mm := _batch(p,label,mb.commit(),PropDetail.vc("rough",3.0),[xf],12.0,[tint])
	p._attach(mm,[id],[xf],[tint])
	return id


# Both sites occupy purpose-reserved lots. Keep the same solid silhouettes
# at every setting, with no live lights, scripts or physics bodies per fitting.
static func _precinct(p: Props, cp: CityPlan, b: CityPlan.Block, gr: CityGrade, ids: Array) -> void:
	var m := STRUCTURE.MB.new()
	var q := CityPlan._box(b.lot).get_center()
	var centre := Vector3(q.x,gr.lot_h(q),q.y)
	var shrine := cp.id == "sado_mano"
	if shrine:
		var front := Vector3(0.6,0,0.8)
		var yaw := atan2(front.x,front.z)
		var right := Vector3.UP.cross(front)
		var at := centre-front*20
		at.y = gr.lot_h(Vector2(at.x,at.z))
		# Timber worship hall, stone steps and a broad hipped tile roof.
		m.block(at-Vector3.UP*1.4,yaw,Vector3(33,3.4,22),CONCRETE)
		m.block(at+Vector3.UP*2,yaw,Vector3(28,8,17),PORCELAIN)
		m.block(at+Vector3.UP*2+front*8.7,yaw,Vector3(9,7,0.5),CEDAR)
		for i in range(-3,4):
			m.block(at+right*i*4.55+front*9.4+Vector3.UP*2,yaw,Vector3(0.65,8,0.65),VERMILION)
		for i in 4:
			m.block(at+front*(11.8+i*1.6)-Vector3.UP,yaw,Vector3(11,2.6-i*0.4,1.6),CONCRETE)
		m.block(at+Vector3.UP*9.6,yaw,Vector3(33,0.95,22),CEDAR)
		_roof(m,at+Vector3.UP*10.5,right,front,19,13,7)
		ids.append(_landmark(p,"SadoShrine",m,Props.KIND_HALL,at,yaw,Vector3(32,17,21)))
		m = STRUCTURE.MB.new()
		var gate := centre+front*38
		gate.y = gr.lot_h(Vector2(gate.x,gate.z))
		_torii(m,gate,right,front)
		ids.append(_landmark(p,"SadoTorii",m,Props.KIND_SHED,gate,yaw,Vector3(14,16,2)))
		m = STRUCTURE.MB.new()
		for side in [-1,1]:
			for i in 4:
				var lantern := gate+right*float(side)*9-front*(10+i*9)
				lantern.y = gr.lot_h(Vector2(lantern.x,lantern.z))
				m.prism(lantern-Vector3.UP*0.45,lantern+Vector3.UP*2.4,0.52,0.3,6,CONCRETE)
				m.block(lantern+Vector3.UP*2.4,yaw,Vector3(1.15,1.2,1.15),BRASS)
				m.prism(lantern+Vector3.UP*3.6,lantern+Vector3.UP*4.35,1.5,0.18,4,SLATE)
	else:
		_watchtower(m,centre)
		ids.append(_landmark(p,"SadoFireWatch",m,Props.KIND_HALL,centre,0.0,Vector3(12,36,12)))
		return
	var node := MeshInstance3D.new()
	node.name = "SadoLanterns"
	node.mesh = m.commit()
	node.material_override = PropDetail.vc("rough", 3.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(node)


static func _torii(m: STRUCTURE.MB, at: Vector3, x: Vector3, front: Vector3) -> void:
	var up := Vector3.UP
	for side in [-1,1]:
		var foot := at+x*float(side)*6
		m.prism(foot-up,foot+up*2,1.35,1.15,10,SLATE)
		m.prism(foot+up*2,foot+up*15,1.02,0.79,10,VERMILION)
		m.prism(foot+up*14.4,foot+up*14.9,1.22,1.22,10,SLATE)
		m.beam(at+x*side*7.9+up*16.1,at+x*side*12.5+up*16.95,1.0,SLATE)
	m.beam(at-x*9.5+up*11.5,at+x*9.5+up*11.5,0.92,VERMILION)
	m.beam(at-x*11+up*15.15,at+x*11+up*15.15,1.22,VERMILION)
	m.beam(at-x*8+up*16.15,at+x*8+up*16.15,1.0,SLATE)
	var plaque := at+front*0.5
	m.beam(plaque+up*12.2,plaque+up*14.5,1.58,BRASS)
	m.beam(plaque+up*12.35+front*0.24,plaque+up*14.35+front*0.24,1.24,SLATE)


static func _roof(m: STRUCTURE.MB, p: Vector3, x: Vector3, z: Vector3, w: float, d: float, h: float) -> void:
	var ridge := p+Vector3.UP*h
	var half := w*0.57
	for side in [-1,1]:
		var edge := p+z*d*float(side)
		var end := p+x*w*float(side)
		var top := ridge+x*half*float(side)
		m.quad_auto(edge-x*w,edge+x*w,ridge+x*half,ridge-x*half,SLATE,Vector3.UP)
		m.tri(end-z*d,end+z*d,top,SLATE.lightened(0.06),(x*side+Vector3.UP).normalized())
		m.beam(edge-x*w,edge+x*w,0.6,CEDAR)
		m.beam(end-z*d,end+z*d,0.6,CEDAR)
		for k in [-1,1]:
			m.beam(top,end+z*d*k,0.46,SLATE)
	m.beam(ridge-x*(half+1),ridge+x*(half+1),0.85,SLATE)


# A fire lookout at the ferry-road junction. Its open steel frame is visible
# between the roofs, with a watch room and bell under the copper canopy.
static func _watchtower(m: STRUCTURE.MB, at: Vector3) -> void:
	var green := Color(0.12,0.31,0.295)
	m.block(at-Vector3.UP,0,Vector3(12,5.5,12),PORCELAIN)
	for i in 4:
		var a := Vector3(4,0,4).rotated(Vector3.UP, i*PI/2.0)
		var b := Vector3(4,0,4).rotated(Vector3.UP, (i+1)*PI/2.0)
		m.beam(at+a+Vector3.UP*4.5,at+a+Vector3.UP*27,0.65,VERMILION)
		for j in 3:
			var foot := at+Vector3.UP*(4.7+j*7.4)
			m.beam(foot+a,foot+b+Vector3.UP*7.4,0.35,SLATE)
			m.beam(foot+b,foot+a+Vector3.UP*7.4,0.35,SLATE)
			m.beam(foot+a,foot+b,0.48,VERMILION)
	m.block(at+Vector3.UP*26.6,0,Vector3(12,1,12),SLATE)
	m.block(at+Vector3.UP*27.6,0,Vector3(9,5.4,9),PORCELAIN)
	m.block(at+Vector3.UP*29.4,0,Vector3(9.2,2.6,9.2),green)
	_roof(m,at+Vector3.UP*33,Vector3.RIGHT,Vector3.BACK,7,6,4)
	m.prism(at+Vector3.UP*23,at+Vector3.UP*26.6,1.65,0.75,10,BRASS)
