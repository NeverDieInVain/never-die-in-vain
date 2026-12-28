extends RefCounted
## Local-space blade sweep. The hot outer seam and the end of the sweep use
## exactly the same points as J20Hits. Only its visual history fades out.
var node:MeshInstance3D
var geo:ImmediateMesh
var mat:StandardMaterial3D
var history:=[]
var _origin:=Vector3.ZERO
func reset():
	if is_instance_valid(node):node.queue_free()
	node=null
	history.clear()

func _create(world):
	node=MeshInstance3D.new()
	node.name="J20BladeTrace"
	node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geo=ImmediateMesh.new()
	node.mesh=geo
	mat=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.disable_fog=true
	mat.render_priority=3
	world.add_child(node)

func _pt(v:Vector3,k:float):
	geo.surface_set_color(Color(.77,.915,1.,k))
	geo.surface_add_vertex(v-_origin)
func _face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,x:float,y:float,z:float,w:float):
	_pt(a,x)
	_pt(b,y)
	_pt(c,z)
	_pt(c,z)
	_pt(d,w)
	_pt(a,x)
func draw(world,segments:Array,action:String,dt:float):
	if not is_instance_valid(node) and segments.is_empty():return
	if not is_instance_valid(node):_create(world)
	geo.clear_surfaces()
	if segments.is_empty():
		history.clear()
		node.visible=false
		return
	var now=segments.duplicate()
	var soft=action=="noe"
	if history.size() and history[0].action!=action:history.clear()
	var age:float=.049 if soft else (.088 if action=="spin" else .076)
	for frame in history:frame.t+=dt
	if history.size() and (history[0].s.size()!=now.size() or history[0].s[0].a.distance_squared_to(now[0].a)>900.):history.clear()
	history.push_front({"t":0.,"s":now,"action":action})
	while history.size()>1 and (history.back().t>age or history.size()>12):history.pop_back()
	_origin=(now[0].a+now[1].a)*.5
	node.position=_origin
	node.visible=true
	geo.surface_begin(Mesh.PRIMITIVE_TRIANGLES,mat)
	for n in now.size():
		var start:Vector3=now[n].a
		var end:Vector3=now[n].b
		var y=(end-start).normalized()
		var tangent=y.cross(Vector3.UP)
		if tangent.length_squared()<.01:tangent=y.cross(Vector3.RIGHT)
		tangent=tangent.normalized()
		# The original saber arcs away from its chord. Follow that bend until
		# the metal tip, then interpolate out to the effective cutting edge.
		var stock:Vector3=now[n].stock
		var pts=[start.lerp(stock,.25)+now[n].curve*.75,start.lerp(stock,.5)+now[n].curve,start.lerp(stock,.75)+now[n].curve*.75,stock,end]
		for ax in [tangent,tangent.cross(y)]:
			for side in [-1.,1.]:
				var h=ax*side*(.12 if soft else .21)
				for k in 4:
					var aa:float=(.18 if soft else .46) if k<3 else (.8 if soft else 1.)
					_face(pts[k],pts[k+1],pts[k+1]+h*(.28 if k==3 else 1.),pts[k]+h,aa*.74,aa,0.,0.)
		for j in range(1,history.size()):
			var f=history[j-1]
			var g=history[j]
			var a=f.s[n]
			var b=g.s[n]
			var power:float=.19 if soft else .97
			var p=power*pow(1.-f.t/age,2.)
			var q=power*pow(1.-g.t/age,2.)
			var lead:Vector3=a.a.lerp(a.stock,.42)+a.curve
			var tail:Vector3=b.a.lerp(b.stock,.42)+b.curve
			_face(lead,a.stock,b.stock,tail,0.,p*.16,q*.16,0.)
			_face(a.stock,a.b,b.b,b.stock,p*.16,p*.39,q*.39,q*.16)
			var ta:Vector3=a.b.lerp(a.a,.08)+a.curve*.15
			var tb:Vector3=b.b.lerp(b.a,.08)+b.curve*.15
			_face(ta,a.b,b.b,tb,0.,p*.54,q*.54,0.)
			_face(a.a.lerp(a.b,.989),a.b,b.b,b.a.lerp(b.b,.989),p*.12,p,q,q*.12)
	geo.surface_end()
