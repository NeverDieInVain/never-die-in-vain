extends "res://scripts/voxel_tunnels.gd"
## Hive Spire uses the standard voxel collision, networked defences and tunnel swarm.
## Surface raids use the shared host pool and nearby enemy snapshots.
const SKIN := preload("res://shaders/hive_spire.gdshader")
const SKY := preload("res://shaders/spire_sky.gdshader")
# The rim has radial erosion channels. Put the eight machines on shallow shelves.
const FILES := [Vector2(-4,0), Vector2(-10,24), Vector2(46,36), Vector2(12,34),
		Vector2(-57,43), Vector2(67,53), Vector2(-13,61), Vector2(39,73)]
var _solo := false
var _growth := {}
var _skin_maps: Texture2DArray
var _contacts: ImageTexture
var _burrows: Array[Dictionary] = []
var _sample_pod := Vector3.ZERO
var _raid_wait := 0.
var _raid_size := 0
var _raid_index := -1
var _raid_count := 0
var _iris: ArrayMesh
var _sky: MeshInstance3D
var _plain: MeshInstance3D
var _placed := false

# The operation controller owns orbit, the host readiness barrier, skip
# and touchdown. A debug scene has no campaign Story to hold while it runs.
class InsertionClock extends Node:
	var m
	var orbital: Node

var _insertion: InsertionClock
var _sites_ready := false
var _swarm_mode := Node.PROCESS_MODE_INHERIT
var _defence_mode := Node.PROCESS_MODE_INHERIT

var _guide_time := 0.
var _at_core := false
var _finished := false
var _mill_mat: ShaderMaterial
var _sound
const Boss = preload("res://scripts/spire_boss.gd")
var _next_edge := {}
var _reverse := {}
var _mouths: Array[Vector3] = []


func _make_defences() -> HiveDefences:
	return Boss.new()


func _gate_open(gi: int) -> void:
	if _sound != null:
		_sound.emit_at("seal",_v(layout.caps[gi].p),1.,490.)
	super(gi)


func ray(a: Vector3, b: Vector3, real_round := false) -> Vector3:
	# The Superior is already solid in the voxel bake. A real round has a
	# single first contact, even when a closed sealer or rock shields the core.
	var point := super(a,b,real_round)
	if real_round and point.y < -1490. and defences:
		(defences as Boss).round_hit(point)
	return point


func _build(tv: Dictionary) -> void:
	_solo = DebugScenes.current=="hive_spire_solo" and not Net.online()
	super(tv)
	if layout.is_empty():
		return
	if _skin_maps == null:
		push_error("Black Marrow needs its HSG2 surface bake")
		return
	_bind_coat(_rock_mat)
	if defences != null and defences._sup_mat != null:
		defences._sup_mat.shader = preload("res://shaders/spire_superior.gdshader")
		_bind_coat(defences._sup_mat)
		_bind_coat((defences as Boss).crown_mat)
		for arm in (defences as Boss).arms:
			_bind_coat(arm.mat)
			_bind_coat(arm.palm.material_override)
	_sky = MeshInstance3D.new()
	var screen := QuadMesh.new()
	screen.size = Vector2(2,2)
	_sky.mesh = screen
	var mat := ShaderMaterial.new()
	mat.shader = SKY
	_sky.material_override = mat
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky.extra_cull_margin = 16384
	add_child(_sky)
	# One low-detail apron behind the playable bowl. The inner vertices
	# sit under the rim, and the central hole leaves all four cuts open.
	_plain = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(10500.,10500.)
	plane.subdivide_width = 223
	plane.subdivide_depth = 223
	var arrays := plane.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var kept := PackedInt32Array()
	for j in range(0,indices.size(),3):
		var v := verts[indices[j]]
		if maxf(absf(v.x),absf(v.z)) > 1740.:
			kept.append(indices[j])
			kept.append(indices[j+1])
			kept.append(indices[j+2])
	arrays[Mesh.ARRAY_INDEX] = kept
	var apron := ArrayMesh.new()
	apron.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_plain.mesh = apron
	var sand := ShaderMaterial.new()
	sand.shader = SKIN
	_bind_coat(sand)
	sand.set_shader_parameter("apron",true)
	sand.set_shader_parameter("albedo_tex",VOX_ALBEDO)
	sand.set_shader_parameter("detail",DETAIL)
	_plain.material_override = sand
	_plain.extra_cull_margin = 360.
	_plain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plain)
	_brood()
	if not _solo:
		_quarry()
	_cords()
	for id in ["vox_start","west_mouth","east_cut","west_cut"]:
		var mouth: Dictionary = Terrain.zone_data.waypoints[id]
		_mouths.append(Vector3(mouth.x,mouth.y,mouth.z))
	_scree()
	# The chamber graph points from each port to its hub, including exits.
	# Reverse those two exits for the local route marker. At forks, guide
	# through the main branch until the pilot commits to either way.
	for i in layout.graph.edges.size():
		var e: Dictionary = layout.graph.edges[i]
		var reverse := int(e.a) in [int(layout.graph.names.basin_out),int(layout.graph.names.lobe_out)]
		_reverse[i] = reverse
		var start := int(e.b if reverse else e.a)
		if not _next_edge.has(start) or start == int(layout.graph.names.shelf):
			_next_edge[start] = i
	# The chamber lights share the same section culling as the rock.
	for sec in _sec_lamp:
		for child in sec.get_children():
			if child is OmniLight3D:
				child.light_color = Color(.145,.85,.93) if child.position.y < -800 else Color(1.,.45,.23)
				child.light_energy = 3.4
	_lamp.light_energy = 7.2
	_lamp.spot_angle = 32.
	_fill.light_energy = .63
	_fill.omni_range = 74.
	# Two pools at the plinth. Neither needs a shadow map.
	for side in [-1.,1.]:
		var rim := OmniLight3D.new()
		rim.position = Boss.BASE+Vector3(side*79.,61.,32.)
		rim.omni_range = 234.
		rim.omni_attenuation = .85
		rim.light_color = Color(.12,.79,1.) if side<0 else Color(.27,.47,.98)
		rim.light_energy = 4.4
		rim.distance_fade_enabled = true
		rim.distance_fade_begin = 710.
		rim.distance_fade_length = 170.
		add_child(rim)
	# Light from the membrane catches the surrounding rock. These are local,
	# shadowless and use the same visibility groups as the gates.
	for cp in layout.caps:
		var gate_light := OmniLight3D.new()
		gate_light.position = _v(cp.p) + _v(cp.n)*48.
		gate_light.omni_range = 155.
		gate_light.omni_attenuation = .72
		gate_light.light_energy = 3.6
		gate_light.light_color = Color(.14,.76,.89) if gate_light.position.y < -800. else Color(1.,.46,.21)
		gate_light.distance_fade_enabled = true
		gate_light.distance_fade_begin = 375.
		gate_light.distance_fade_length = 85.
		section_node(layout.gates[int(cp.gate)],true).add_child(gate_light)
	_next_sim.resize(_pvs.size())
	for i in _sec_lamp.size():
		if _sec_lamp[i].get_child_count()>0:
			_lamp_tiles.append(i)
	_sound = preload("res://scripts/spire_sound.gd").new()
	add_child(_sound)
	_place.call_deferred()


func _bind_coat(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("h_skin",_skin_maps)
	mat.set_shader_parameter("h_contact",_contacts)


func _load_coat(f: FileAccess) -> void:
	var dim := f.get_32()
	if dim != 1024:
		return
	var layers: Array[Image] = []
	for index in 4:
		var bytes := f.get_buffer(dim*dim*4)
		if bytes.size()!=dim*dim*4:
			return
		var layer := Image.create_from_data(dim,dim,false,Image.FORMAT_RGBA8,bytes)
		layer.generate_mipmaps()
		if index==3:
			_contacts = ImageTexture.create_from_image(layer)
		else:
			layers.append(layer)
	# The first three material layers are shared with all the grown props.
	var relief := FileAccess.open("res://data/zones/hive_spire_relief.bin",FileAccess.READ)
	if not relief or relief.get_length()!=dim*dim*12:
		push_error("Black Marrow needs the three spire_relief.py layers")
		return
	for index in 3:
		var wall := Image.create_from_data(dim,dim,false,Image.FORMAT_RGBA8,relief.get_buffer(dim*dim*4))
		wall.generate_mipmaps()
		layers.append(wall)
	_skin_maps=Texture2DArray.new()
	if _skin_maps.create_from_images(layers)!=OK:
		_skin_maps=null


func _meshes(path: String) -> Dictionary:
	if not path.ends_with("hive_spire_growth.bin"):
		return super(path)
	var f := FileAccess.open(path,FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii()!="HSG2":
		push_error("Hive Spire growth mesh data missing or invalid")
		return {}
	var mesh_count := f.get_32()
	_load_coat(f)
	if _skin_maps==null:
		push_error("Invalid Black Marrow skin data")
		return {}
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/spire_growth.gdshader")
	_mill_mat = skin
	_bind_coat(skin)
	skin.set_shader_parameter("detail",DETAIL)
	var membrane: ShaderMaterial = skin.duplicate()
	membrane.set_shader_parameter("miniature",true)
	var crust: ShaderMaterial = skin.duplicate()
	crust.set_shader_parameter("exterior",true)
	for i in mesh_count:
		var length := f.get_32()
		var nv := f.get_32()
		var count := f.get_32()
		var id := f.get_buffer(length).get_string_from_ascii()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = f.get_buffer(nv*12).to_vector3_array()
		arr[Mesh.ARRAY_NORMAL] = f.get_buffer(nv*12).to_vector3_array()
		arr[Mesh.ARRAY_TEX_UV] = f.get_buffer(nv*8).to_vector2_array()
		arr[Mesh.ARRAY_INDEX] = f.get_buffer(count*4).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		mesh.surface_set_material(0,membrane if id.begins_with("cocoon") else (crust if id.begins_with("mouth") else skin))
		if id.begins_with("conveyor"):
			mesh.custom_aabb = AABB(Vector3(-270,-15,-48),Vector3(508,169,96))
		elif id.begins_with("crusher"):
			mesh.custom_aabb = mesh.get_aabb().grow(18.)
		_growth[id]=mesh
	return _growth


func _make_sections() -> void:
	super()
	if not layout.has("exterior"):
		return
	var outdoors := []
	var vx: Dictionary = layout.voxel
	# Above the surface share the exterior draw list. A shallow tile around
	# the buried foot can see its own tunnel layer, but never the entire plain.
	var shallow := []
	var origin := _v(vx.lo)
	# Widened core. At steep angles the sparse sight samples can miss
	# a ceiling tile. Share one conservative draw set across the chamber,
	# keeping simulation adjacency and the four entrance lists unchanged.
	var chamber: Array[int] = []
	var seen := {}
	for i in vx.tiles.size():
		var mid: Vector3 = origin+(_v(vx.tiles[i])+Vector3.ONE*.5)*float(vx.tile)
		if mid.y>=-1090. or mid.y<=-2160. or Vector2(mid.x/965.,(mid.z-148.)/1025.).length_squared()>1.:
			continue
		chamber.append(i)
		seen[i] = true
		for other in _pvs[i]:
			seen[int(other)] = true
	var cell_view := seen.keys()
	for i in chamber:
		_pvs[i] = cell_view
	for i in layout.exterior:
		var c: Vector3 = origin+(_v(vx.tiles[i])+Vector3.ONE*.5)*float(vx.tile)
		if c.y<0.:
			shallow.append(i)
			# Only the four descending ramps intersect the surface.
			if Vector2(absf(c.x)-1090.,c.z-1540.).length()>530. and Vector2(absf(c.x)-1570.,c.z+1020.).length()>530.:
				continue
		outdoors.append(i)
	# A steep sightline down a ramp sees past the lip into the first bend.
	# Keep four common approach lists rather than drawing all drifts above ground.
	var cuts := [Vector2(-1090,1540),Vector2(1090,1540),Vector2(-1570,-1020),Vector2(1570,-1020)]
	var approaches := []
	var visible_outside := {}
	for i in outdoors:
		visible_outside[int(i)]=true
	for lip in cuts:
		var views := outdoors.duplicate()
		for i in shallow:
			var c: Vector3 = origin+(_v(vx.tiles[i])+Vector3.ONE*.5)*float(vx.tile)
			if not visible_outside.has(int(i)) and Vector2(c.x,c.z).distance_to(lip)<1330.:
				views.append(i)
		approaches.append(views)
	for i in vx.tiles.size():
		var mid: Vector3 = origin + (_v(vx.tiles[i])+Vector3.ONE*.5)*float(vx.tile)
		if mid.y < -96.:
			continue
		var draw: Array = shallow if mid.y < 0. and Vector2(mid.x,mid.z).length() < 1190. else (layout.exterior if mid.y<0. else outdoors)
		if mid.y>=0.:
			var d := 1070.
			for j in cuts.size():
				var dist := Vector2(mid.x,mid.z).distance_to(cuts[j])
				if dist<d:
					d=dist
					draw=approaches[j]
		_pvs[i] = draw if _pvs[i].is_empty() else draw + _pvs[i]


# Camera visibility is local. Keep the shared simulation awake around every
# living pilot, even when an entire flight splits on different levels.
var _lamp_tiles := PackedInt32Array()
var _next_sim := PackedByteArray()
var _no_sections := "--tunnel-no-sections" in OS.get_cmdline_user_args()


func _sections_tick(dt: float) -> void:
	if _no_sections or _pvs.is_empty():
		return
	if _sec_wait > 0:
		_sec_wait -= 1
		return
	_sec_t -= dt
	if _sec_t > 0.:
		return
	_sec_t = SEC_EVERY
	_next_sim.fill(0)
	for seat in Game.wing.size()+1:
		var mech = Game.player if seat==Game.wing.size() else Game.wing[seat]
		if mech == null or not mech.alive:
			continue
		var s := section_at(mech.pos)
		if s >= 0:
			_next_sim[s] = 1
			for other in _sec_next[s]:
				_next_sim[int(other)] = 1
	var changed := _next_sim != sec_sim
	if changed:
		var spare := sec_sim
		sec_sim = _next_sim
		_next_sim = spare
	var cam := get_viewport().get_camera_3d()
	var at := section_at(cam.global_position+Game.origin) if cam else -1
	if at<0 and Game.player != null:
		at = section_at(Game.player.pos)
	if at>=0 and at!=_sec_cam:
		var start := Time.get_ticks_usec()
		var old := _sec_cam
		_sec_cam = at
		# Most exterior tiles share one draw list. Only change the symmetric
		# difference at a boundary. A lamp may illuminate an adjacent tile.
		if old<0 or not is_same(_pvs[at],_pvs[old]):
			var visible_now := PackedByteArray()
			visible_now.resize(_pvs.size())
			for i in _pvs[at]:
				visible_now[int(i)] = 1
			if old<0:
				for i in _pvs.size():
					if visible_now[i]==0:
						(_sec_draw[i] as Node3D).visible = false
			else:
				for i in _pvs[old]:
					if visible_now[int(i)]==0:
						(_sec_draw[i] as Node3D).visible = false
				for i in _pvs[at]:
					if sec_vis[int(i)]==0:
						(_sec_draw[i] as Node3D).visible = true
			sec_vis = visible_now
			for i in _lamp_tiles:
				var lit := sec_vis[i]==1
				for nb in _sec_next[i]:
					if lit:
						break
					lit = sec_vis[int(nb)]==1
				(_sec_lamp[i] as Node3D).visible = lit
			changed = true
		if _sec_log:
			LogBatch.out("TUNNEL SECTION camera in %s: %d of %d drawn, switched in %d us" % [layout.sections[at].name,_pvs[at].size(),_pvs.size(),Time.get_ticks_usec()-start])
	if changed and defences != null:
		defences.sections_changed()


func _rock_shader() -> void:
	if _rock_mat:
		_rock_mat.shader = SKIN
		if _skin_maps!=null:
			_bind_coat(_rock_mat)
		_rock_mat.set_shader_parameter("albedo_tex",VOX_ALBEDO)
		_rock_mat.set_shader_parameter("detail",DETAIL)


func _load_mesh(path: String, _lod_end: Array) -> int:
	var triangles := super(path,[315.,780.,5800.])
	# Visibility ranges use the AABB centre. Decimation shifts that centre
	# enough to leave a one-tile gap near either switch. Keep one centre and
	# matching bounds for all versions, even for nearly empty boundary tiles.
	for section in _sec_draw:
		var groups := {}
		for item in section.get_children():
			if item is MeshInstance3D and item.material_override==_rock_mat:
				if not groups.has(item.position):
					groups[item.position] = []
				groups[item.position].append(item)
		for levels in groups.values():
			var bounds: AABB = levels[0].mesh.get_aabb()
			for item in levels:
				bounds = bounds.merge(item.mesh.get_aabb())
			bounds = bounds.grow(2.)
			var farthest := 0.
			for item in levels:
				item.custom_aabb = bounds
				farthest = maxf(farthest,item.visibility_range_begin)
			for item in levels:
				if item.visibility_range_begin==farthest:
					item.visibility_range_end = 5800.
	return triangles


# One polar mesh shared by every gate and both states. The inherited
# damage tween drives "gape", so late joiners use the same open silhouette.
func _iris_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	const SECTORS := 126
	const RINGS := 30
	for j in range(-RINGS,RINGS+1):
		for i in SECTORS+1:
			var u := float(i)/SECTORS
			var t := float(j)/RINGS
			uv.append(Vector2(u,t))
			verts.append(Vector3(cos(u*TAU),sin(u*TAU),t))
			if j < RINGS and i < SECTORS:
				var k := verts.size()-1
				var n := k+SECTORS+1
				indices.append_array(PackedInt32Array([k,n,n+1,k,n+1,k+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.custom_aabb = AABB(Vector3(-1.7,-1.7,-.7),Vector3(3.4,3.4,1.4))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/spire_iris.gdshader")
	_bind_coat(mat)
	mat.set_shader_parameter("albedo_tex",VOX_ALBEDO)
	mat.set_shader_parameter("detail",DETAIL)
	mesh.surface_set_material(0,mat)
	return mesh


func _gate_mesh(_meshes_in: Dictionary, p: Dictionary, g: Dictionary) -> MeshInstance3D:
	if _iris == null:
		_iris = _iris_mesh()
	var mi := MeshInstance3D.new()
	mi.mesh = _iris
	# Align the sphincter with the actual blocker, not the old asset's pivot.
	var gi: int = layout.gates.find(g)
	var cap: Dictionary = layout.caps[gi]
	var normal := _v(cap.n).normalized()
	var width := float(p.y[1])*280.1/2.35
	mi.transform = Transform3D(Basis(Vector3.UP.cross(normal)*width,Vector3.UP*width*.83,normal*width*.68),
			_v(cap.p)+Vector3.UP*width*.11)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	section_node(g).add_child(mi)
	mi.set_instance_shader_parameter("maturity",float(p.k))
	mi.set_instance_shader_parameter("phase",float(gi)*1.71)
	mi.set_instance_shader_parameter("gape",1. if p.m=="sealer_open" else .001)
	return mi


func _place() -> void:
	if Game.player == null or _placed or DebugScenes.current.is_empty() or not is_instance_valid(Game.player):
		return
	var preset := DebugScenes.preset(DebugScenes.current)
	if preset.get("zone","") != "hive_spire":
		return
	var wp: Dictionary = Terrain.zone_data.waypoints[preset.start]
	var origin := Vector3(wp.x,wp.y,wp.z)
	var facing := Basis(Vector3.UP,deg_to_rad(wp.yaw))
	var pilots: Array = Game.wing.duplicate()
	pilots.append(Game.player)
	for mech in pilots:
		if mech.slot < 1 or mech.slot > 8:
			continue
		var off: Vector2 = Vector2.ZERO if _solo else FILES[mech.slot-1]
		var p := origin + facing * Vector3(off.x,0,off.y)
		# The topmost floor may belong to another level. Pick the one at the start.
		p.y = floor_at(p + Vector3.UP * 45.)
		mech.pos = p
		mech.vel = Vector3.ZERO
		if "prev_pos" in mech:
			mech.prev_pos = p
		if mech is Node3D:
			mech.position = p
			mech.reset_physics_interpolation()
	_placed = true
	# Cockpit and HUD are available on the first simulation frame.
	if defences is Boss:
		(defences as Boss).bind_canopy()
	LogBatch.out("SPIRE slot %d at %s, %d machines" % [Net.my_slot, Game.player.pos, pilots.size()])
	if _solo and is_instance_valid(TunnelSwarm.live):
		TunnelSwarm.live.m.hud.toast("BLACK MARROW    /    KILL THE SUPERIOR",6.)
	if DebugScenes.current=="hive_spire_orbit" and _start_insertion():
		return
	_start_audit()


func _start_audit() -> void:
	if "--spire-audit" in OS.get_cmdline_user_args() and not Net.online():
		add_child(load("res://tools/spire_check.gd").new())


func _start_insertion() -> bool:
	var controller := preload("res://scripts/op_orbital.gd")
	if not controller.wanted({"orbital_drop":true}):
		return false
	var swarm := TunnelSwarm.live
	if not is_instance_valid(swarm) or swarm.space!=self:
		push_error("Black Marrow needs the tunnel director for the orbital start")
		return false
	_insertion = InsertionClock.new()
	_insertion.m = swarm.m
	# The cinematic composites the world viewport. It must live outside it.
	swarm.m.add_child(_insertion)
	_swarm_mode = swarm.process_mode
	_defence_mode = defences.process_mode
	swarm.process_mode = Node.PROCESS_MODE_DISABLED
	defences.process_mode = Node.PROCESS_MODE_DISABLED
	_insertion.orbital = controller.new()
	_insertion.add_child(_insertion.orbital)
	_insertion.orbital.setup(_insertion)
	return true


func _descending() -> bool:
	if _insertion==null:
		return false
	var controller = _insertion.orbital
	if controller==null:
		# The host controller remains under the clock to release late guests.
		_insertion = null
		if is_instance_valid(TunnelSwarm.live):
			TunnelSwarm.live.process_mode = _swarm_mode
		defences.process_mode = _defence_mode
		_guide_time = 0.
		LogBatch.out("SPIRE TOUCHDOWN at %s above ground %.2f m"%[Game.player.pos,Game.player.pos.y-floor_at(Game.player.pos+Vector3.UP*44.)])
		_start_audit()
		return false
	if not _sites_ready and is_instance_valid(controller.dive):
		# Orbital plates normally use the heightmap. Here the four landing
		# shelves are voxels and the fallback height map is below the hive.
		var drop = controller.dive.drop
		for i in drop.sites.size():
			var p: Vector3 = drop.sites[i]
			p.y = floor_at(Vector3(p.x,155.,p.z))
			drop.sites[i] = p
		_sites_ready = true
		LogBatch.out("SPIRE ORBIT %d landing positions and %d plate impacts"%[drop.ground.size(),drop.sites.size()])
	return true


func _scree() -> void:
	# Broken shale along both shoulders of the haul ramps. Low shards on the
	# apron are decorative. Anything large enough to block flight is voxel rock.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5170
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for j in 6:
		var a := j*TAU/6.
		var b := (j+1)*TAU/6.
		var u := Vector3(cos(a),0,sin(a))
		var v := Vector3(cos(b),0,sin(b))
		var c := Vector3(.32,.94,.12)
		var left := u*.61 + c*float(.7+.19*sin(3.*a+.26))
		var right := v*.61 + c*float(.7+.19*sin(3.*b+.26))
		for pt in [u,v,left,left,v,right,left,right,c,u,Vector3.DOWN*.52,v]:
			st.add_vertex(pt)
	st.generate_normals()
	var shard := st.commit()
	var skin := ShaderMaterial.new()
	skin.shader = SKIN
	_bind_coat(skin)
	skin.set_shader_parameter("shale",true)
	skin.set_shader_parameter("albedo_tex",VOX_ALBEDO)
	skin.set_shader_parameter("detail",DETAIL)
	shard.surface_set_material(0,skin)
	var groups := {}
	for k in 280:
		var a := rng.randf()*TAU
		var centre := Vector3(cos(a),0,sin(a))*rng.randf_range(295.,1450.)
		if k < 160:
			var lip := _mouths[k%4]
			var along := Vector3(lip.x,0,lip.z).normalized()
			var across := along.cross(Vector3.UP)
			centre = lip + along*rng.randf_range(-264.,125.) + across*rng.randf_range(77.,172.)*signf(sin(a))
		for j in 14:
			var p := centre+Vector3(rng.randfn(0,22),0,rng.randfn(0,22))
			p.y = floor_at(Vector3(p.x,130,p.z))
			if p.y < 7. or p.y > 108.:
				continue
			var sec := section_at(p+Vector3.UP*8.)
			if sec < 0:
				continue
			if not groups.has(sec):
				groups[sec] = []
			var r := .8 + 7.*pow(rng.randf(),3.)
			var b := Basis(Vector3.UP,a+rng.randf_range(-.5,.5))
			b = b * Basis.from_scale(Vector3(1.8*r,.72*r,r))
			groups[sec].append(Transform3D(b,p-Vector3.UP*r*.16))
	_batches(groups,shard,1190.)
	# Chips accumulate in small fans at the shoulders of the bores. Use
	# the packed floor at this level, even where two routes cross in plan.
	groups = {}
	for edge in layout.graph.edges:
		for k in range(1,edge.pts.size()-1,4):
			var p := _v(edge.pts[k])
			if p.y > -25. or float(edge.rad[k])>180.:
				continue
			var axis := _v(edge.pts[k+1])-_v(edge.pts[k-1])
			var side := axis.cross(Vector3.UP).normalized()
			var shoulder := p+side*minf(float(edge.rad[k])*.68,58.)*signf(rng.randf()-.5)
			for j in 13:
				var q := shoulder+Vector3(rng.randfn(0,10),0,rng.randfn(0,12))
				q.y = floor_at(q+Vector3.UP*15.)
				if absf(q.y-p.y)>13.:
					continue
				var sec := section_at(q+Vector3.UP*6.)
				if sec < 0:
					continue
				var r := .39+3.4*pow(rng.randf(),2.4)
				var rot := Basis(Vector3.UP,rng.randf()*TAU)
				var b := rot*Basis.from_scale(Vector3(r*1.6,r*.55,r))
				if not groups.has(sec):
					groups[sec] = []
				groups[sec].append(Transform3D(b,q-Vector3.UP*r*.13))
	_batches(groups,shard,415.)


func _brood() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 311
	# Each solid overhead manifold serves eight vertical strands. One mesh
	# instance per 15 cm capsule, with a close-up mesh only inside 9 m.
	for bank in layout.banks:
		var p := _v(bank)
		var r := float(bank[3])
		var level := -1190. if p.z < -1200. else -1990.
		var y0 := maxf(level+9.,p.y-r*1.68-rng.randf_range(21.,68.))
		var base := Vector3(p.x,y0,p.z)
		var sec := section_at(base)
		if sec<0:
			continue
		var pods := []
		var threads := []
		for col in 8:
			var a := col*TAU/8.
			var point := base+Vector3(cos(a)*2.7,rng.randf_range(0.,2.),sin(a)*2.7)
			for j in 24:
				var at := point + Vector3.UP*(.36*j)
				if _sample_pod.is_zero_approx() and level > -1500. and j==10 and sdf(at)>4.:
					_sample_pod = at
				pods.append(Transform3D(Basis(Vector3.UP,.32*sin(j*.43+a)),at))
			var length := p.y-point.y
			threads.append(Transform3D(Basis.from_scale(Vector3(.011,length,.011)),point+Vector3.UP*length*.5))
		_batches({sec:pods},_growth.cocoon_lod0,9.)
		_batches({sec:pods},_growth.cocoon_lod1,26.,9.)
		_batches({sec:pods},_growth.cocoon_lod2,132.,26.)
		var strand := CylinderMesh.new()
		strand.top_radius = 1.
		strand.bottom_radius = 1.
		strand.height = 1.
		strand.radial_segments = 4
		strand.rings = 0
		strand.material = _growth.cocoon_lod1.surface_get_material(0)
		_batches({sec:threads},strand,205.)


func _quarry() -> void:
	for data in layout.surface_burrows:
		var p := _v(data.p)
		var q := _v(data.q)
		var axis := (p-q)*Vector3(1,0,1)
		axis = axis.normalized()
		var width := float(data.width)
		_burrows.append({"p":p,"q":q,"cav":true,"r":float(data.r),"cool":0.,"axis":axis})
		var xf := Transform3D(Basis(Vector3.UP.cross(axis),Vector3.UP,axis).scaled(Vector3.ONE*width),p-Vector3.UP*(6.+float(data.get("lift",0.))))
		_batches({section_at(p):[xf]},_growth.mouth_lod0,680.)
		_batches({section_at(p):[xf]},_growth.mouth_lod1,1600.,680.)


func _surface_raid(dt: float) -> void:
	var sw := TunnelSwarm.live
	if not _placed or not is_instance_valid(sw) or sw.space != self or not sw.authority or sw.nav == null:
		return
	_raid_wait -= dt

	if _raid_wait > 0.:
		return
	var now := float(sw._t)
	var nearest := 176.
	var pick := -1
	var pilots := 0
	for mech in sw._mechs:
		if mech is Wingman and not mech is RemotePilot:
			continue
		var at: Vector3 = mech.pos
		if at.y < 0. or at.y > 166.:
			continue
		pilots += 1
		for j in _burrows.size():
			var h := _burrows[j]
			if h.cool>now or (_raid_size>0 and j!=_raid_index):
				continue
			var rel: Vector3 = at-h.p
			if rel.length()<nearest and rel.dot(h.axis)>-14.:
				nearest = rel.length()
				pick = j
	if pick<0:
		if _raid_size>0:
			_burrows[_raid_index].cool = now+20.
			_raid_size = 0
		_raid_wait = .45
		return
	var hole := _burrows[pick]
	if _raid_size==0:
		# Separate from the deep director, but using the very same pool and
		# replication. One staggered burst globally, even for a split flight.
		if sw.near(hole.p,245.) >= 9+pilots*2 or sw.alive_in()>=112:
			_raid_wait = 2.
			return
		_raid_index = pick
		_raid_size = 4+pilots+(_raid_count%3)*2
		_raid_count += 1
		if Game.gore != null:
			Game.gore.dust(hole.p,11.)
		_raid_wait = .55
		return
	var species := "warrior" if _raid_size%4==0 else "tank"
	if sw.spawn_hole(species,hole):
		_raid_size -= 1
	else:
		_raid_size = 0
	_raid_wait = .28
	if _raid_size==0:
		hole.cool = now+42.
		_raid_wait = 6.+float(pick%4)


func _cords() -> void:
	# Feeder trunks around the fine capsule strings. Solid roots live in the field.
	var rng := RandomNumberGenerator.new()
	rng.seed = 421
	var groups := {}
	for pod in layout.banks:
		var p := Vector3(pod[0],pod[1],pod[2])
		var r := float(pod[3])
		var sec := section_at(p + Vector3.DOWN * r * 1.65)
		if not groups.has(sec):
			groups[sec] = []
		for j in 12:
			var a := TAU*j/12.0
			var s := r * rng.randf_range(.12,.62)
			var len := r * rng.randf_range(1.80,3.35)
			var radius := rng.randf_range(.30,1.12)
			var base := p + Vector3(cos(a)*s, -r*.36, sin(a)*s)
			var tip := base + Vector3(11*cos(a),-len,11*sin(a))
			var axis := (base-tip).normalized()
			var u := axis.cross(Vector3.RIGHT).normalized()
			var b := Basis(u*radius,axis*len,u.cross(axis)*radius)
			groups[sec].append(Transform3D(b,(base+tip)*.5))
	var needle := CylinderMesh.new()
	needle.height = 1.
	needle.top_radius = 1.
	needle.bottom_radius = .06
	needle.rings = 7
	needle.radial_segments = 5
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/spire_fibre.gdshader")
	needle.material = skin
	_batches(groups,needle,945.)


func _batches(groups: Dictionary, mesh: Mesh, distance: float, start := 0.) -> void:
	for sec in groups:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = groups[sec].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i,groups[sec][i])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = batch
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visibility_range_begin = start
		inst.visibility_range_end = distance
		section_node({"sec":sec}).add_child(inst)


## The way marker is this map's own (_guide), not the story's (Story._hud).
func guides() -> bool:
	return _placed and is_instance_valid(TunnelSwarm.live) and TunnelSwarm.live.space == self


## The Superior's hall: open floor, wall to wall, most of it further from any way than TunnelNav.locate looks.
func in_hall(p: Vector3) -> bool:
	return p.y < -1190. and p.y > -2030. and Vector2(p.x/930.,(p.z-148.)/985.).length_squared() < 1.  # (Boss.in_arena, out to the foot of the walls)


func _guide() -> void:
	var swarm := TunnelSwarm.live
	if not is_instance_valid(swarm) or swarm.space != self or not _placed:
		return
	var hud = swarm.m.hud
	var p: Vector3 = Game.player.pos
	var boss := defences as Boss
	if boss.dead and not _finished:
		_finished = true
		var elapsed := int(swarm.m.mission_t)
		hud.toast("BLACK MARROW   /   SUPERIOR DESTROYED   %02d:%02d%s" % [elapsed/60,elapsed%60,"   /   F9 RETRY" if swarm.m.story == null else ""],12.)
		LogBatch.out("BLACK MARROW complete at %d s" % elapsed)
	_at_core = boss.in_arena(p)
	if _at_core or _finished:
		hud.marker_label = "HIVE SILENCED" if _finished else "DESTROY THE SUPERIOR"
		hud.waypoint = _v(layout.superior.p) + Vector3.UP * 62.
		return
	var gate := shut_gate_near(p, 260.)
	if gate >= 0:
		hud.marker_label = "SEALER   /   FIRE TO BREACH"
		hud.waypoint = _v(layout.caps[gate].p)
		return
	if p.y > -5.:
		var closest := _mouths[0]
		for mouth in _mouths:
			if p.distance_squared_to(mouth) < p.distance_squared_to(closest):
				closest = mouth
		if closest.distance_squared_to(p) > 85.*85.:
			hud.marker_label = "PERIMETER ENTRY"
			hud.waypoint = closest + Vector3.UP * 13.
			return
	var nav := swarm.nav
	var at := nav.locate(p,-1,1100.)
	var i := int(at.x)
	if i < 0:
		return
	var along := nav.elen[i]-at.z if _reverse[i] else at.z
	along += 172.
	for hop in 4:
		if along <= nav.elen[i]:
			break
		var finish := nav.ea[i] if _reverse[i] else nav.eb[i]
		if not _next_edge.has(finish):
			along = nav.elen[i]
			break
		along -= nav.elen[i]
		i = _next_edge[finish]
	hud.marker_label = "DESCEND"
	hud.waypoint = nav.edge_point(i,nav.elen[i]-along if _reverse[i] else along)+Vector3.UP*12.


func _process(dt: float) -> void:
	if not _placed:
		_place()
	var dropping := _descending()
	if not _solo and not dropping:
		_surface_raid(dt)
	_guide_time -= dt
	if not dropping and _guide_time <= 0.:
		_guide_time = .25
		_guide()
	var camera := get_viewport().get_camera_3d()
	if camera and _sky:
		var p := camera.global_position + Game.origin
		if _sound != null and not dropping:
			_sound.tick(p,dt,(defences as Boss).dead)
		var day := smoothstep(-88.,21.,p.y)
		_sky.visible = p.y > -190. and (p.y >= 0. or Vector2(p.x,p.z).length() >= 1030.)
		_plain.visible = _sky.visible
		_ambient = lerpf(.125,.62,day)
		_fog = lerpf(.00142,.00014,day)
	super(dt)
