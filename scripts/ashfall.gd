extends RefCounted
## The carcase of the city. Each building still has a normal Props id, collision buckets,
## roof and damage state. Only the render batches and the subsided roof planes differ.
const Kit := preload("res://scripts/ashfall_mesh.gd")
const Plan := preload("res://scripts/ashfall_plan.gd")
const RUBBLE := 15
const FOUNDATION := 17
const HULL := 20
const NEAR := 2280.0
const FAR := 8550.0
const CHUNK := 2000.0
const PITCH := 250.0
var batches := {}
var smoke: Array[Burn] = []
var p
var kit := Kit.new()
var rng := RandomNumberGenerator.new()
var stone := ShaderMaterial.new()
var distant := ShaderMaterial.new()

# A TSF crossing a subsided block meets the sloping side, not the far tip's bounding box.
class Ruin:
	var inv: Basis
	var c: Vector3
	var half: Vector2
	var angle: float
	var height: float
	var deck: float
	var core: Vector2
	func support(pos: Vector3,margin: float) -> float:
		var q := inv*(pos-c)
		if absf(q.z)>half.y-margin:
			return -INF
		for layer in [height,deck]:
			var x := (q.x+float(layer)*sin(angle))/cos(angle)
			if absf(x)>half.x-margin:
				continue
			if deck<height and layer==height and (absf(x-core.x)>core.y or absf(q.z-.158*half.y)>.84*half.y):
				continue
			var roof := c.y+float(layer)*cos(angle)+x*sin(angle)
			if pos.y>=roof-4.0:
				return roof
		return -INF
	func push(pos: Vector3,radius: float,tall: float) -> Vector3:
		var q := inv*(pos-c)
		var dz := half.y+radius-absf(q.z)
		if dz<=0.0:
			return Vector3.ZERO
		var co := cos(angle)
		var si := sin(angle)
		var local_x := (q.x+height*si)/co
		var in_core := absf(local_x-core.x)<core.y+radius and absf(q.z-.158*half.y)<.84*half.y+radius
		var top := height if in_core else deck
		if q.y*co-q.x*si>=top-.05:
			return Vector3.ZERO
		var drift := -si/co
		var left := minf(q.y*drift,(q.y+tall)*drift)-half.x/co-radius
		var right := maxf(q.y*drift,(q.y+tall)*drift)+half.x/co+radius
		if q.x<=left or q.x>=right:
			return Vector3.ZERO
		var dx := left-q.x if q.x-left<right-q.x else right-q.x
		var delta := Vector3(dx,0,0) if absf(dx)<dz else Vector3(0,0,dz if q.z>=0 else -dz)
		return inv.transposed()*delta

# Seat each debris batch on the local ground plane, even on a crater lip.
# Clip offsets to the lot. No solid crosses a junction and large fragments
# stay off the main carriageways. These transforms are built once at load.
func _dressing(chunk: Vector2i, kind: int, at: Vector3, rot: Basis, scale: Vector3, cu: Color) -> void:
	var ex := rot.x*scale.x
	var ez := rot.z*scale.z
	# Central differences from the baked grid avoid four terrain queries
	# per instance. The zone has no runtime micro-relief on top of this grid.
	var ix := clampi(roundi((at.x+Terrain.HALF)/Terrain.CELL),1,Terrain.N-2)
	var iz := clampi(roundi((at.z+Terrain.HALF)/Terrain.CELL),1,Terrain.N-2)
	var p0 := iz*Terrain.N+ix
	var dx := (Terrain.heights[p0+1]-Terrain.heights[p0-1])/(2.*Terrain.CELL)
	var dz := (Terrain.heights[p0+Terrain.N]-Terrain.heights[p0-Terrain.N])/(2.*Terrain.CELL)
	ex.y = ex.x*dx+ex.z*dz
	ez.y = ez.x*dx+ez.z*dz
	at.y -= .56+1.84*(absf(dx)+absf(dz))
	_add(chunk,kind,-1,Transform3D(Basis(ex,Vector3.UP*scale.y,ez),at),cu)

func _inside_lot(at: Vector3, x: float, z: float, margin: float) -> Vector3:
	var center := (Vector2(x,z)/PITCH).floor()*PITCH+Vector2.ONE*PITCH*.5
	at.x = clampf(at.x,center.x-margin,center.x+margin)
	at.z = clampf(at.z,center.y-margin,center.y+margin)
	at.y = Terrain.height(at.x,at.z)
	return at

# Hand-placed burns sit on the actual rubble or broken floor of their lot.
# Keep the direct southern sightline open, with the bigger columns out on
# the two flanks. The remaining districts use a stable sample of the ruins.
const BURNS := {
	Vector2i(-1,4): .66, Vector2i(0,4): .53, Vector2i(-2,4): 1.17,
	Vector2i(1,4): .94, Vector2i(0,3): 1.03, Vector2i(-2,3): .71,
	Vector2i(-1,2): .50, Vector2i(1,1): .71, Vector2i(1,-2): 1.22,
	Vector2i(-2,-1): .88, Vector2i(-4,-2): 1.32, Vector2i(-3,1): .76,
	Vector2i(-6,-2): .80, Vector2i(-7,-1): 1.18, Vector2i(4,2): .67,
	Vector2i(3,-4): .96, Vector2i(-2,-5): .72, Vector2i(2,-6): 1.29
}

class Burn:
	var pos: Vector3
	var size: float
	var phase: float

	func _init(at: Vector3, scale: float, offset: float) -> void:
		pos = at
		size = scale
		phase = offset

func build(props) -> void:
	var t := Time.get_ticks_msec()
	p = props
	rng.seed = 87921
	var file := FileAccess.open_compressed("res://data/zones/ashfall_blocks.bin",FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	var data := file.get_buffer(file.get_length()).to_float32_array()
	file.close()
	stone.shader = load("res://shaders/ashfall_blocks.gdshader")
	stone.set_shader_parameter("cement",load("res://assets/terrain/painterly_concrete.png"))
	stone.set_shader_parameter("shale",load("res://assets/terrain/hive_rock.png"))
	distant.shader = load("res://shaders/ashfall_far.gdshader")
	for k in range(0,data.size(),9):
		var x := data[k]
		var z := data[k+1]
		var at := Vector3(x,Terrain.height(x,z),z)
		var kind := int(data[k+2])
		var yaw := data[k+6]
		var turn := Basis(Vector3.UP,yaw)
		var seed_value := data[k+8]
		var chunk := Vector2i(floori(x/CHUNK),floori(z/CHUNK))
		var dims := Vector3(data[k+3],data[k+4],data[k+5])
		var cu := Color(.34,.32,.28,seed_value)
		var fire_frame := Transform3D.IDENTITY
		var deck_y := 0.
		if kind>=0:
			var angle := data[k+7]
			var tilt := Basis(Vector3.BACK,angle)
			var f: Array = Plan.FORMS[kind]
			var scl := dims/Vector3(f[0],f[1],f[2])
			var b := turn*tilt
			var origin := at - turn.x*(tilt.y.x*dims.y*.5)
			origin.y -= 1.0+absf(tilt.x.y)*dims.x*.33
			var box := Vector3(dims.x*tilt.x.x+absf(tilt.y.x)*dims.y,dims.y*tilt.y.y+dims.x*absf(tilt.x.y),dims.z)
			var foot := at
			foot.y = origin.y-absf(tilt.x.y)*dims.x*.5
			var id: int = p.add_building(p.KIND_GLASS,foot,yaw,box,cu,0,"ashfall")
			var form := Ruin.new()
			form.c = origin
			form.inv = turn.transposed()
			form.half = Vector2(dims.x,dims.z)*.5
			form.angle = angle
			form.height = dims.y
			form.deck = dims.y-4.*float(Kit.LOST[kind])*scl.y
			var ratio := Kit.spine_ratio(kind)
			form.core = Vector2((-1. if kind%2==0 else 1.)*form.half.x*(1.-ratio),ratio*form.half.x)
			p.skyline[id] = form
			# These are load-bearing ruins. The surrounding broken slabs are decoration only.
			p.big[id] = true
			_add(chunk,kind,id,Transform3D(b.scaled_local(scl),origin),cu)
			# The distant walls run underground on the low side of the lot.
			var hull := dims+Vector3.UP*19.
			var cut := (dims.y-form.deck)/hull.y
			var profile := Color(cut, float(kind%2), float(kind==Plan.STACK),seed_value)
			_add(chunk,HULL,id,Transform3D(b.scaled_local(hull),origin+b.y*(dims.y-19.)*.5),profile)
			fire_frame = Transform3D(b,origin)
			deck_y = form.deck
			if kind==Plan.STACK:
				if angle<-.02 and absf(x)<1950. and absf(z)<900.:
					smoke.append(Burn.new(fire_frame*Vector3(0.,dims.y-1.,0.),.55,seed_value))
				continue
			at += turn.z*(dims.z*.5+4.)*(1. if seed_value>.5 else -1.)
		at = _inside_lot(at,x,z,52. if kind>=0 else 26.)
		var scale_x := rng.randf_range(.51,1.07) if kind>=0 else rng.randf_range(1.24,1.88)
		var scale_z := rng.randf_range(.33,.59) if kind>=0 else rng.randf_range(.99,1.53)
		var rot := turn*Basis(Vector3.UP,rng.randf_range(-.19,.19))
		var rubble_h := .84 if kind>=0 else 1.29
		_dressing(chunk,RUBBLE+int(seed_value>.5),at,rot,Vector3(scale_x,rubble_h,scale_z),cu)
		# Spill the walls away from the buckled edge.
		if kind<0 or seed_value<.68:
			var dir := -1.0 if seed_value>.5 else 1.0
			var pos := _inside_lot(at+turn.z*dir*(dims.z+11. if kind>=0 else 29.),x,z,49. if kind>=0 else 33.)
			var ratio := clampf(dims.x/94.,.46,1.1) if kind>=0 else 1.15
			_dressing(chunk,FOUNDATION+int(seed_value>.32),pos,turn,Vector3(ratio,.97,.68 if kind>=0 else 1.),cu)
		var phase := fposmod(seed_value*47.253+x*.0015+z*.0073,1.)
		var lot := Vector2i(floori(x/PITCH),floori(z/PITCH))
		var burn := float(BURNS.get(lot,0.))
		# Preserve the debris generator's original random sequence so atmospheric
		# settings cannot move a single piece of rubble.
		if kind<0 and (seed_value<.045 or at.distance_to(Vector3(125,72,875))<95 or at.distance_to(Vector3(-375,72,-125))<95):
			var old_size := rng.randf_range(.65,1.42)
			if burn==0.:
				burn = old_size
		elif burn==0. and kind<0 and seed_value<.153:
			burn = .34+.46*phase
		elif burn==0. and kind>=0 and seed_value>.974:
			burn = .42+.42*phase
		if burn>0.:
			var source := at + Vector3.UP*(1.5 if kind<0 else .7)
			if kind>=0 and (seed_value>.974 or kind==Plan.MILL or lot==Vector2i(-2,3) or lot==Vector2i(0,4)):
				# Inset from the broken corner, on the exposed deck opposite the lift core.
				var edge := .37 if kind%2==0 else -.37
				var local := Vector3(dims.x*edge,deck_y,dims.z*.27)
				source = fire_frame*local
			smoke.append(Burn.new(source,burn,phase))

	# Radial fragments of the inner blocks, with gaps for low runs in every cardinal direction.
	for i in 57:
		var angle := i*TAU/57.
		var dir := Vector3(cos(angle),0,sin(angle))
		var at := dir*rng.randf_range(294.,436.)
		if minf(absf(at.x),absf(at.z))<64.:
			continue
		at.y = Terrain.height(at.x,at.z)
		var chunk := Vector2i(floori(at.x/CHUNK),floori(at.z/CHUNK))
		var rot := Basis(Vector3.UP,-angle+rng.randf_range(-.27,.27))
		_dressing(chunk,RUBBLE+i%2,at,rot,Vector3(rng.randf_range(.46,1.46),1.23,.49),Color(.42,.38,.31,.5))
	# Displaced roadplates above the fingers of the hive. The streets through
	# these broken lots remain clear at both ends.
	for i in 92:
		var a := TAU*i/92.
		var at := Vector3(cos(a),0,sin(a))*rng.randf_range(369.,575.)
		if minf(absf(at.x),absf(at.z))<95.:
			continue
		at = _inside_lot(at,at.x,at.z,62.)
		var chunk := Vector2i(floori(at.x/CHUNK),floori(at.z/CHUNK))
		var rot := Basis(Vector3.UP,-a+rng.randf_range(-.34,.34))
		_dressing(chunk,RUBBLE+i%2,at,rot,Vector3(.97,1.63,.77),Color(.38,.31,.25,.58))
	# The custom batches below own these exact ids instead of the stock office meshes.
	p._bgroups.erase("ashfall")
	_commit()
	_routes()
	_plumes()
	LogBatch.out("ASHFALL %d blocks, %d smoke sources, %d ms" % [data.size()/9,smoke.size(),Time.get_ticks_msec()-t])

func _add(chunk: Vector2i,kind: int,id: int,xf: Transform3D,cu: Color) -> void:
	var key := Vector3i(chunk.x,kind,chunk.y)
	if not batches.has(key):
		batches[key] = [[],[],[]]
	var batch: Array = batches[key]
	batch[0].append(xf)
	batch[1].append(cu)
	batch[2].append(id)

func _commit() -> void:
	# Reuse RGB on the near meshes for the local fire's world position. Alpha
	# keeps the original facade seed. Far hulls have their own packed profile.
	var fires: Dictionary[Vector2i, Vector3] = {}
	for site in smoke:
		var pos := site.pos
		fires[Vector2i(floori(pos.x/PITCH),floori(pos.z/PITCH))] = pos
	var meshes := {}
	for i in Plan.FORMS.size():
		meshes[i] = kit.tower(i,Plan.FORMS[i],true)
	for i in 2:
		meshes[RUBBLE+i] = kit.rubble(i)
		meshes[FOUNDATION+i] = kit.foundation(i)
	meshes[HULL] = BoxMesh.new()
	var hulls: Dictionary[Vector2i, MultiMeshInstance3D] = {}
	var close: Dictionary[MultiMeshInstance3D, Vector2i] = {}
	for k: Vector3i in batches:
		var batch: Array = batches[k]
		var node := MultiMeshInstance3D.new()
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_custom_data = true
		m.mesh = meshes[k.y]
		m.instance_count = batch[0].size()
		for j in m.instance_count:
			var xf: Transform3D = batch[0][j]
			var data: Color = batch[1][j]
			if k.y!=HULL:
				var lot := Vector2i(floori(xf.origin.x/PITCH),floori(xf.origin.z/PITCH))
				if fires.has(lot):
					var fire := fires[lot]
					data = Color(fire.x,fire.y,fire.z,data.a)
			m.set_instance_transform(j,xf)
			m.set_instance_custom_data(j,data)
		if k.y < Plan.FORMS.size():
			# Retain CPU transforms for damage. Props already owns the actual
			# wall tint in prop_col, independent of the fire data on the GPU.
			p._attach(m,batch[2],batch[0])
		elif k.y==HULL:
			var slot: int = p._mms.size()
			p._mms.append(m)
			p._mm_xf[slot] = batch[0]
			for j in m.instance_count:
				p._prop_far_mm[batch[2][j]] = slot
				p._prop_far_inst[batch[2][j]] = j
		node.multimesh = m
		node.material_override = distant if k.y==HULL else stone
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var district := Vector2i(k.x,k.z)
		if k.y==HULL:
			# One stable distance test per district, even after a tower falls.
			hulls[district] = node
			node.custom_aabb = AABB(Vector3(k.x*CHUNK-85,-70,k.z*CHUNK-85),Vector3(CHUNK+170,545,CHUNK+170))
			node.visibility_range_begin = NEAR
			node.visibility_range_begin_margin = p.LOD_MARGIN_FAR
			node.visibility_range_end = FAR
		else:
			# Individual forms can now be culled against their own bounds.
			# Fix those at load so parking a broken tower below ground cannot stretch them.
			node.custom_aabb = p._natural_aabb(m.mesh,batch[0]).grow(p.LOD_AABB_PAD)
			close[node] = district
		p.add_child(node)
	for node in close:
		var district := close[node]
		if hulls.has(district):
			node.visibility_parent = node.get_path_to(hulls[district])
		else:
			# A district of nothing but rubble has no distant representation.
			node.visibility_range_end = NEAR
	batches.clear()

func _routes() -> void:
	# Bound the navigation raster to the playable encounter area. The ordinary world
	# collision buckets still cover every street and roof out to the map boundary.
	var cp := CityPlan.new()
	var ids := {}
	for j in range(-10,11):
		for i in range(-10,11):
			if i==0 and j==0:
				continue
			var n := CityPlan.CNode.new()
			n.p = Vector2(i,j)*PITCH
			var key := Vector2i(i,j)
			ids[key] = cp.nodes.size()
			cp.nodes.append(n)
			for step: Vector2i in [Vector2i.LEFT,Vector2i.UP]:
				if not ids.has(key+step):
					continue
				var e := CityPlan.CEdge.new()
				e.a = ids[key+step]
				e.b = ids[key]
				e.pts = PackedVector2Array([cp.nodes[e.a].p,n.p])
				e.length = PITCH
				e.kind = CityPlan.Kind.new()
				e.kind.w = 50.0 if (i if step==Vector2i.UP else j)%4==0 else 28.0
				cp.edges.append(e)
	CityNav.add_plan(cp)

# Smoke and flame cards share a material and district cull. No per-fire
# light, physics, node, timer or process callback. Draw the flames last.
func _plumes() -> void:
	var cells := {}
	for site in smoke:
		var cell := Vector2i(floori(site.pos.x/3200.),floori(site.pos.z/3200.))
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(site)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/ashfall_smoke.gdshader")
	sm.set_shader_parameter("noise_tex",load("res://assets/sky/clouds.png"))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var cards := 0
	for cell in cells:
		var node := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = quad
		var count := 0
		for site: Burn in cells[cell]:
			var size := site.size
			count += _puffs(size) + _flames(size)
		mm.instance_count = count
		var cursor := 0
		for flame: bool in [false,true]:
			for site: Burn in cells[cell]:
				var xf := Transform3D(Basis.IDENTITY,site.pos)
				var n := _flames(site.size) if flame else _puffs(site.size)
				for j in n:
					var part := 1.+float(j) if flame else float(j)/n
					mm.set_instance_transform(cursor,xf)
					mm.set_instance_custom_data(cursor,Color(part,site.size,site.phase,rng.randf()))
					cursor += 1
		cards += count
		node.multimesh = mm
		node.custom_aabb = mm.get_aabb().grow(440.)
		node.material_override = sm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 8400.
		p.add_child(node)
	LogBatch.out("ASHFALL air %d sites, %d cards, %d district batches" % [smoke.size(),cards,cells.size()])

func _puffs(size: float) -> int:
	return 12 if size>.93 else (8 if size>.60 else 5)

func _flames(size: float) -> int:
	return 2 if size>.72 else 1
