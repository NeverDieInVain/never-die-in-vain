extends RefCounted
var hud
var label
var ribbon
var sound
var last_text:=""
const TRAIL_LIFE:=1.5
const TRAIL_LIMIT:=64
const TRAIL_POINTS:=31
var fading:={}
var smoke_shader:Shader
var _colors:=PackedColorArray()
var _widths:=PackedFloat64Array()
var _small_widths:=PackedFloat64Array()

# All moving ribbons use the same sample profile. Keep the two strips,
# sample spacing and launch colours identical for every individual trail.
func _init():
	for j in TRAIL_POINTS:
		var t:=j/float(TRAIL_POINTS)
		var color:=Color(.90,.92,.95,.68*(1.-t))
		var width:=.30+t*1.22
		if j==0:
			color=Color(1.,.91,.51,.99)
			width=.21
		elif j==1:color=Color(1.,.52,.14,.9)
		_colors.append(color)
		_widths.append(width)
		_small_widths.append(width*.55)

# Preserve the flight path in world_root space. Each strip is built just once.
# UV.y runs from impact to the oldest smoke, which disperses first.
const SMOKE_CODE:="""
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
uniform float age = 0.0;
void vertex() {
	float t = UV.y;
	float spread = age * (1.55 - 0.43 * age);
	float eddy = sin(18.0*t + age*2.0) + 0.5*sin(31.0*t - age);
	VERTEX += NORMAL * (UV.x * 2.0 - 1.0) * spread * (1.25 + eddy*0.16);
	VERTEX.y += age * (0.7 + 0.22*eddy + 0.6*t);
	VERTEX.x += age * (0.28*eddy + 0.33);
}
void fragment() {
	float t = UV.y;
	float edge = abs(2.0*UV.x - 1.0);
	float eddy = sin(53.0*t + 4.0*UV.x - 1.6*age) * sin(19.0*t - 2.0*UV.x + 2.0*age);
	float haze = 1.0 - smoothstep(0.03, 1.0, edge + 0.16*eddy*(1.0-edge));
	float tip = smoothstep(0.0, 0.025 + age*0.035, t);
	float lifespan = 1.0 - 0.58*t;
	float fade = 1.0 - smoothstep(0.0, lifespan, age);
	ALBEDO = vec3(0.82, 0.86, 0.9);
	ALPHA = COLOR.a * haze * tip * fade * (0.93 + 0.07*eddy);
}
"""

func clear():
	for id in fading.keys():_retire_trail(id)
	hud=null
	label=null
	last_text=""

func display(host,sc,states:Array):
	if not is_instance_valid(hud):
		hud=CanvasLayer.new()
		hud.name="XinbaMissileDisplay"
		hud.layer=5
		sc.add_child(hud)
		label=Label.new()
		label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color",Color("a2eaff"))
		label.add_theme_color_override("font_outline_color",Color("091828"))
		label.add_theme_constant_override("outline_size",5)
		hud.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		label.anchor_top=.69
		label.anchor_bottom=.69
		label.add_theme_font_size_override("font_size",17)
	label.size.x=host.get_viewport().get_visible_rect().size.x
	label.position.x=0.
	hud.visible=sc.get("_no_hud")!=true and sc.player.alive and not host.results and not host.board.expanded
	if not hud.visible:return
	var en:bool=host.account.data.en
	var rows:=PackedStringArray()
	for a in states:
		var status:="READY" if en else "就绪"
		if not a[2]:status="EMPTY" if en else "打空"
		elif a[5]:status="MOVING" if en else "开合中"
		elif not a[4] and a[1]=="bmpt54":status="3 ARM" if en else "3 切换导弹"
		elif not a[4]:status="3 OPEN" if en else "3 开舱"
		elif a[6]:status="NO LOCK" if en else "无目标"
		var key:String=(["LMB","RMB"] if en else ["左键","右键"])[a[0]]
		rows.append("%s  %s  %d/%d  %s"%[key,host.rack_ui.pods.label(a[1]),a[2],a[3],status])
	var text:="      /      ".join(rows)
	if text!=last_text:
		label.text=text
		last_text=text

func start(sc,special,a:Dictionary):
	if not ribbon:
		smoke_shader=Shader.new()
		smoke_shader.code=SMOKE_CODE
		ribbon=StandardMaterial3D.new()
		ribbon.cull_mode=BaseMaterial3D.CULL_DISABLED
		ribbon.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		ribbon.vertex_color_use_as_albedo=true
		ribbon.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		sound=AudioStreamWAV.load_from_file("res://xinba".path_join("NDIV_Research/Pods/ignition.wav"))
	if sound:
		var s:=AudioStreamPlayer.new()
		s.stream=sound
		if AudioServer.get_bus_index("SFX")>=0:s.bus="SFX"
		s.volume_db=-2.-clampf(sc.player.pos.distance_to(a.p)/45.,0.,46.)
		sc.add_child(s)
		s.finished.connect(s.queue_free)
		s.play()
	create_trail(sc,a)
	special.prepare_fx()
	var fx=special.effects
	if is_instance_valid(fx):
		fx._puff(fx.FLARE,a.p,1.1,3.2,Color(1.,.77,.34,.76),.085)
		fx._puff(fx.SMOKE,a.p,.6,3.,Color(.62,.65,.67,.48),.45)
	move(a)

func create_trail(sc,a:Dictionary):
	var trail:=MeshInstance3D.new()
	trail.mesh=ImmediateMesh.new()
	trail.material_override=ribbon
	trail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sc.world_root.add_child(trail)
	a.trail=trail
	a.points=[]

func move(a:Dictionary):
	var d:Vector3=a.d
	var tail:Vector3=a.p-d*a.length
	var up:=Vector3.UP if absf(d.y)<.995 else Vector3.RIGHT
	a.body.transform=Transform3D(Basis.looking_at(d,up),a.p-d*(a.length*.5))
	var points:Array=a.points
	if points.is_empty() or points[0].distance_squared_to(tail)>.02:
		points.push_front(tail)
		if points.size()>TRAIL_POINTS:points.pop_back()
	else:points[0]=tail
	var mesh:ImmediateMesh=a.trail.mesh
	mesh.clear_surfaces()
	if points.size()<2:return
	var u:=d.cross(up).normalized()
	var widths:=_small_widths if a.get("small",false) else _widths
	for axis in 2:
		var side:=u if axis==0 else u.cross(d)
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for j in points.size():
			var center:Vector3=points[j]
			var offset:=side*widths[j]
			# ImmediateMesh retains the active colour for both vertices.
			mesh.surface_set_color(_colors[j])
			mesh.surface_add_vertex(center-offset)
			mesh.surface_add_vertex(center+offset)
		mesh.surface_end()

func linger(a:Dictionary,position:Vector3):
	if not is_instance_valid(a.get("trail")):return
	var node:MeshInstance3D=a.trail
	var points:Array=a.points
	if points.is_empty() or node.is_queued_for_deletion():return
	# A delayed remote impact must not draw a long chord across the map.
	var gap:float=points[0].distance_squared_to(position)
	if gap>.02 and gap<64.*64.:points.push_front(position)
	if points.size()<2:return
	a.trail=null
	if fading.size()>=TRAIL_LIMIT:_retire_trail(fading.keys()[0])
	var id:=node.get_instance_id()
	fading[id]={"node":node,"age":0.}
	node.tree_exiting.connect(_forget_trail.bind(id),CONNECT_ONE_SHOT)
	var material:=ShaderMaterial.new()
	material.shader=smoke_shader
	node.material_override=material
	node.extra_cull_margin=4.
	node.position=points[0]
	var mesh:ImmediateMesh=node.mesh
	mesh.clear_surfaces()
	var d:Vector3=a.d
	var up:=Vector3.UP if absf(d.y)<.995 else Vector3.RIGHT
	var u:=d.cross(up).normalized()
	for side:Vector3 in [u,u.cross(d)]:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for j in points.size():
			var t:=float(j)/(points.size()-1)
			var width:=.36+1.2*j/31.
			var center:Vector3=points[j]-node.position
			for edge in 2:
				mesh.surface_set_uv(Vector2(edge,t))
				mesh.surface_set_normal(side)
				mesh.surface_set_color(Color(1.,1.,1.,.63*(1.-t)))
				mesh.surface_add_vertex(center+side*width*(2.*edge-1.))
		mesh.surface_end()

func tick_trails(dt:float):
	for id in fading.keys():
		var entry:Dictionary=fading[id]
		entry.age+=dt
		if entry.age>=TRAIL_LIFE or not is_instance_valid(entry.node):
			_retire_trail(id)
			continue
		entry.node.material_override.set_shader_parameter("age",entry.age/TRAIL_LIFE)

func _forget_trail(id:int):
	fading.erase(id)

func _retire_trail(id:int):
	var node=fading[id].node
	fading.erase(id)
	if is_instance_valid(node) and not node.is_queued_for_deletion():node.queue_free()
