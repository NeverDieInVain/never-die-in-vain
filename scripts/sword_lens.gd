extends RefCounted

# Composite once on the central sensor. Overlapping plates and forearms
# fade as one silhouette. Hands and the weapon stay in both views.
const ARMOUR:=1<<16
var through:SubViewport
var layer:CanvasLayer
var cam:Camera3D
var clear_cam:Camera3D
var mat:ShaderMaterial
var marked:Dictionary={}
var mech:MechModel
var amount:=0.
var original_mask:=0

func setup(sensor:Camera3D):
	cam=sensor
	var vp:=cam.get_viewport()
	through=SubViewport.new()
	through.world_3d=vp.world_3d
	through.msaa_3d=vp.msaa_3d
	through.render_target_update_mode=SubViewport.UPDATE_DISABLED
	vp.add_child(through)
	clear_cam=Camera3D.new()
	through.add_child(clear_cam)
	clear_cam.current=true
	layer=CanvasLayer.new()
	layer.layer=1
	vp.add_child(layer)
	var pane:=ColorRect.new()
	pane.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.add_child(pane)
	pane.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code = """shader_type canvas_item;
	render_mode unshaded;
	uniform sampler2D clear_view : filter_linear, repeat_disable;
	uniform sampler2D full_view : hint_screen_texture, filter_linear, repeat_disable;
	uniform float weight;
	void fragment(){
		vec2 uv=SCREEN_UV;
		// A large plate over the lens needs more peripheral clearance
		// than a forearm crossing the lower edge of the image.
		float blocked=0.0;
		for(int i=0;i<5;i++){
			for(int j=0;j<3;j++){
				vec2 p=vec2(.20+float(i)*.15,.24+float(j)*.24);
				vec3 diff=textureLod(full_view,p,0.).rgb-textureLod(clear_view,p,0.).rgb;
				blocked+=smoothstep(.035,.19,length(diff))/15.;
			}
		}
		float cover=smoothstep(.075,.55,blocked);
		float radius=length((uv-vec2(.5,.49))*vec2(1.24,1.0));
		float fade=mix(.72*(1.-smoothstep(.18,.53,radius)),.83-.21*smoothstep(.20,.80,radius),cover);
		COLOR=vec4(texture(clear_view,uv).rgb,fade*weight);
	}"""
	pane.material=mat
	mat.set_shader_parameter("clear_view",through.get_texture())
	layer.visible=false

func begin(m:MechModel):
	mech=m
	original_mask=cam.cull_mask
	cam.cull_mask|=ARMOUR
	var keep:Array=[m.head,m.hands[0],m.hands[1],m.sword_node()]
	if m.sword2_held:keep.append(m.sword2_node())
	for vi:MeshInstance3D in m.find_children("*","MeshInstance3D",true,false):
		if vi.layers not in [1,MoveCam.OWN_LAYER]:continue
		if not (m.torso.is_ancestor_of(vi) or m.units[0].is_ancestor_of(vi) or m.units[1].is_ancestor_of(vi)):continue
		var solid:=false
		for node in keep:
			if node and (node==vi or node.is_ancestor_of(vi)):
				solid=true
				break
		if not solid:
			marked[vi]=vi.layers
			vi.layers=ARMOUR
	through.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	layer.visible=true

func reset():
	for vi in marked:
		if is_instance_valid(vi) and vi.layers==ARMOUR:vi.layers=marked[vi]
	marked.clear()
	if is_instance_valid(cam) and original_mask!=0:
		cam.cull_mask=(cam.cull_mask&~ARMOUR)|(original_mask&ARMOUR)
	original_mask=0
	mech=null
	amount=0.
	if is_instance_valid(layer):layer.visible=false
	if is_instance_valid(through):through.render_target_update_mode=SubViewport.UPDATE_DISABLED

func dispose():
	reset()
	if is_instance_valid(layer):layer.queue_free()
	if is_instance_valid(through):through.queue_free()

func update(sensor:Camera3D,m:MechModel,cut:bool,dt:float):
	if cam!=sensor:
		dispose()
		setup(sensor)
	if mech!=m and not marked.is_empty():reset()
	if cut and mech==null:begin(m)
	if mech==null:return
	amount=move_toward(amount,1. if cut else 0.,dt*(10.8 if cut else 4.5))
	if amount<=0.:
		reset()
		return
	var size:=Vector2i(cam.get_viewport().get_visible_rect().size)
	if through.size!=size:through.size=size
	clear_cam.cull_mask=cam.cull_mask&~ARMOUR
	clear_cam.keep_aspect=cam.keep_aspect
	clear_cam.fov=cam.fov
	clear_cam.near=cam.near
	clear_cam.far=cam.far
	clear_cam.environment=cam.environment
	clear_cam.global_transform=cam.global_transform
	mat.set_shader_parameter("weight",smoothstep(0.,1.,amount))
