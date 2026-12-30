extends RefCounted

# Extra J-36 centre plume. The nozzle is part of the animated torso.
const ACTV=preload("res://scripts/xinba/research/BackJets.gd")
const ORIGIN:=Vector3(0.,.791981,6.539515)
const AXIS:=Vector3(0.,-.8856965,.4642647)
const JET_SHADER:="""
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
uniform float intensity = 1.;
uniform float length_m = 16.;
uniform float plume_width = .94;
uniform float duct_m = 0.;
varying float along;
void vertex(){
	float t=clamp(VERTEX.y+.5,0.,1.);
	along=t;
	float wave = t*33.-TIME*22.;
	float breathe=1.+.031*sin(wave)+.014*sin(wave*2.3);
	float radius=(.53+.50*smoothstep(.0,.07,t))*(1.-pow(t,.94))*(1.+.1*sin(t*39.)*(1.-t));
	if (duct_m > 0.) {
        float free_jet = smoothstep(duct_m, duct_m + 1.15, t * length_m);
        radius = mix(.52, radius, free_jet);
    }
    VERTEX.xz *= vec2(1.,mix(.31,plume_width,smoothstep(.0,.11,t))) * radius * breathe;
	VERTEX.xz += t*t*vec2(.12*sin(wave*.7),.10*cos(wave*.69));
	VERTEX.y=t*length_m*(.91+.09*intensity+.012*sin(TIME*28.));
}
void fragment() {
	float t=along;
	float facing=abs(dot(normalize(NORMAL),normalize(VIEW)));
	float edge=smoothstep(.02,.87,facing);
	float shock=pow(max(0.,cos(45.*t+.3*sin(TIME*17.))),5.)*(1.-smoothstep(.08,.72,t));
	float glow=pow(max(0.,1.-t),.54);
	vec3 tip=mix(vec3(.075,.42,1.24),vec3(.46,.19,1.06),smoothstep(.34,.92,t));
	vec3 flame=mix(tip,vec3(1.32,1.51,1.76),1.-smoothstep(.02,.31,t));
	flame+=vec3(.73,.57,.37)*shock;
	ALBEDO=flame*(1.38+.46*edge);
	ALPHA=glow*intensity*(.46+.54*edge)*(1.-smoothstep(.82,1.,t));
}
"""
var jet_shader:Shader
var shape:CylinderMesh

func _make(m)->MeshInstance3D:
	if not jet_shader:
		jet_shader=Shader.new()
		jet_shader.code=JET_SHADER
		shape=CylinderMesh.new()
		shape.radial_segments=24
		shape.rings=58
		shape.height=1.
		shape.bottom_radius=1.
		shape.top_radius=1.
		shape.cap_bottom=false
		shape.cap_top=false
	var jet:=MeshInstance3D.new()
	jet.name="XinbaCenterJet"
	jet.mesh=shape
	jet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.custom_aabb=AABB(Vector3(-1.5,-.2,-1.5),Vector3(3.,25.,3.))
	var mat:=ShaderMaterial.new()
	mat.shader=jet_shader
	jet.material_override=mat
	jet.transform=Transform3D(Basis(Vector3.RIGHT,AXIS,Vector3.RIGHT.cross(AXIS)).orthonormalized(),ORIGIN)
	m.torso.add_child(jet)
	return jet

func active(p)->bool:
	return p.alive and p.phase=="mech" and p.noe and not p.haf and not p.grounded and p.boosting and not p.overheated and p.propellant>0. and not p.units_cut and not p.jump_lost and p.vel.is_finite() and p.vel.length()>=600./3.6

func show_jet(m,on:bool,dt:float)->void:
	if not is_instance_valid(m) or not m.has_method("style_id") or not is_instance_valid(m.torso):return
	if m.style_id()=="m78":
		preload("res://scripts/xinba/research/M78Jets.gd").display(self,m,on)
		return
	if m.style_id()=="f15actv":
		ACTV.display(self,m,on)
		return
	var jet=m.torso.get_node_or_null("XinbaCenterJet")
	on=on and m.style_id()=="j36" and not m.units_dead and not m.hide_units and not m.no_units
	if not on and not jet:return
	if not jet:jet=_make(m)
	var k:=move_toward(float(jet.get_meta("power",0.)),1. if on else 0.,dt*10.)
	jet.set_meta("power",k)
	jet.visible=k>0.
	if not jet.visible:return
	var length:=16.
	for flame in m.flames:
		if is_instance_valid(flame) and flame.mesh is CylinderMesh and flame.visible:
			length=maxf(length,flame.mesh.height*flame.basis.y.length()*1.5)
	jet.material_override.set_shader_parameter("length_m",minf(length,23.))
	jet.material_override.set_shader_parameter("intensity",k)

func tick(sc,co,dt:float)->void:
	var m=sc.get("player_model")
	var p=sc.get("player")
	if not is_instance_valid(m) or not is_instance_valid(p):return
	var lit:bool=ACTV.active(p) if m.style_id() in ["f15actv","m78"] else m.style_id()=="j36" and active(p)
	show_jet(m,lit,dt)
	if not co.active:return
	co.sync_center(lit)
	for slot in sc.remotes:
		var pilot=sc.remotes[slot]
		if not is_instance_valid(pilot):continue
		var other=pilot.get("model")
		if not is_instance_valid(other):other=pilot.get("mech")
		show_jet(other,pilot.alive and co.center.get(slot,false),dt)
