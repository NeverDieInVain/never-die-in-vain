extends RefCounted
## One depth-clipped volume per airborne cloud. The other instances in
## the stock MultiMesh carry foil. Neither the shot nor the hit test is
## simulated by this view. Restore the shared pool when a cloud expires.
const CODE:="""
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;

uniform sampler3D dust : filter_linear, repeat_enable;
uniform sampler2D z_scene : hint_depth_texture, repeat_disable, filter_nearest;
uniform float extent = 100.;
uniform float alive = 1.;
uniform float age_s = 0.;
uniform float bloom_s = 1.65;
uniform float strike = 0.;
uniform vec3 glint_at = vec3(0.);
uniform float angle = 0.;
varying flat vec4 cloud;
varying flat vec4 foil;
varying flat float plume;

void vertex(){
	float id=float(INSTANCE_ID);
	float k=clamp(age_s/bloom_s,0.,1.);
	// Ejected particles lead the slower, rolling vapour.
	float fan=.035+.965*(1.-pow(1.-k,2.45));
	vec3 c=MODEL_MATRIX[3].xyz;
	cloud=vec4((CAMERA_POSITION_WORLD-c)/extent,fan);
	foil=vec4(0.);
	plume=0.;
	if(INSTANCE_ID==0){
		plume=1.;
		// Bound the screen quad by the projected volume, including when
		// crossing the near plane. Each ray still stops at opaque terrain.
		vec3 cc=(VIEW_MATRIX*vec4(c,1.)).xyz;
		float radius=extent*(1.38*fan+.06);
		vec2 lo=vec2(-1.);
		vec2 hi=vec2(1.);
		if(-cc.z>radius+.1){
			vec2 scale=vec2(PROJECTION_MATRIX[0].x,PROJECTION_MATRIX[1].y);
			// (the renderer flips Y, so scale.y is negative and the two ends come out swapped: sorted, or the
			// quad stops short of the cloud's top and bottom)
			vec2 e0=(cc.xy-vec2(radius))*scale;
			vec2 e1=(cc.xy+vec2(radius))*scale;
			vec2 a=min(e0,e1);
			vec2 b=max(e0,e1);
			lo=clamp(min(a/(-cc.z-radius),a/(-cc.z+radius)),vec2(-1.),vec2(1.));
			hi=clamp(max(b/(-cc.z-radius),b/(-cc.z+radius)),vec2(-1.),vec2(1.));
		}
		POSITION=vec4(mix(lo,hi,VERTEX.xy+.5),.99999,1.);
	}else{
		vec4 r=fract(INSTANCE_CUSTOM+vec4(.75487767,.56984029,.438289,.181233)*id);
		float yaw=r.x*6.283185+angle;
		float h=r.y*2.-1.;
		float d=pow(max(.001,r.z),.36);
		float rr=d*sqrt(max(.0,1.-h*h));
		vec3 q=vec3(cos(yaw)*rr,h*d,sin(yaw)*rr);
		float a=age_s*(.035+.025*r.w)+yaw*2.;
		q.xz+=vec2(sin(a+q.y*4.4),cos(a*1.4+q.x*4.5))*.035;
		q.y=q.y*.49+.16+.058*sin(4.7*q.x+q.z*2.1+a*.7);
		vec3 delta=q*extent*min(1.,fan*(1.10+r.w*.53));
		vec4 pos=VIEW_MATRIX*vec4(c+delta,1.);
		float dist=max(-pos.z,1.);
		float hz=age_s*(.9+r.x*2.8)+r.w*110.;
		float gleam=pow(max(0.,sin(hz)),20.);
		float flash=strike*(1.-smoothstep(.04,.55,length(delta-glint_at)/extent));
		float roll=yaw+.24*sin(hz);
		float size_m=clamp(dist*.00165,.21,4.4)*(.56+.88*r.w);
		vec2 f=VERTEX.xy*size_m*vec2(.96+gleam*.88,.42+.34*r.y);
		float burst=(1.-smoothstep(.18,.75,k));
		vec2 direction=(mat3(VIEW_MATRIX)*q).xy;
		pos.xy+=mat2(vec2(cos(roll),sin(roll)),vec2(-sin(roll),cos(roll)))*f;
		pos.xy+=direction*VERTEX.x*extent*.056*burst*fan;
		POSITION=PROJECTION_MATRIX*pos;
		foil=vec4(gleam,flash,smoothstep(5.,28.,dist)*alive,burst);
	}
}

float detail(vec3 p){
	return textureLod(dust,p,0.).r;
}

void fragment(){
	if(plume>.5){
		vec2 ndc=SCREEN_UV*2.-1.;
		float depth=textureLod(z_scene,SCREEN_UV,0.).r;
		#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		depth=depth*2.-1.;
		#endif
		vec4 hit=INV_PROJECTION_MATRIX*vec4(ndc,depth,1.);
		vec3 rd=mat3(INV_VIEW_MATRIX)*normalize(hit.xyz);
		vec3 ro=cloud.xyz;
		float fan=cloud.w;
		float inv=1./fan;
		float ymax=.51+.13*(1.-smoothstep(.15,.96,fan));
		vec3 centre=vec3(0.,.23*fan,0.);
		vec3 stretch=vec3(1.,1./ymax,1.)*inv;
		vec3 o=(ro-centre)*stretch;
		vec3 v=rd*stretch;
		float aa=dot(v,v);
		float b=dot(o,v);
		float disc=b*b-aa*(dot(o,o)-1.44);
		if(disc<=0.)discard;
		float near_t=max(0.,(-b-sqrt(disc))/aa);
		float far_t=min((-b+sqrt(disc))/aa,length(hit.xyz)/(extent*max(hit.w,.000001)));
		if(far_t<=near_t)discard;
		// A viewer inside sees a shorter path, often over the entire
		// screen. Spend most samples on distant, high-contrast silhouettes.
		float inside=1.-smoothstep(.58,1.44,length(ro)*inv);
		float steps=mix(32.,14.,inside);
		float step_t=(far_t-near_t)/steps;
		float jitter=fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
		float t=near_t+jitter*step_t;
		float k=clamp(age_s/bloom_s,0.,1.);
		float early=1.-smoothstep(.02,.35,age_s);
		float heat=1.-smoothstep(.04,.79,age_s);
		vec3 advect=vec3(.002,-.012,.005)*age_s+vec3(angle,.35,0.);
		float thin=inside*(1.-smoothstep(.13,.48,rd.y));
		float coeff=13.*inv*alive*mix(1.,.11,thin);
		float trans=1.;
		vec3 sum=vec3(0.);
		for(int i=0;i<32;i++){
			if(t>=far_t)break;
			vec3 p=ro+rd*t;
			vec3 u=(p-centre)*inv;
			vec3 q=u*vec3(.73,1.,.73)+advect;
			q.y+=.13*dot(u.xz,u.xz)-.098*k;
			float n=detail(q);
			float grain=detail(q*3.51+vec3(.2,-.27*k,.39)+advect);
			float billow=(n-.49)*.81+(grain-.5)*.36;
			float field=.917-length(u*vec3(1.,1./ymax,1.))+billow;
			if(field>-.105){
				float fill=smoothstep(-.105,.14,field)*(.54+.78*grain);
				float shade=clamp(.32+u.y*1.16+.23*u.x-.28*field+.76*billow,0.,1.);
				float silver=.05+.95*shade*shade;
				vec3 smoke=mix(vec3(.003,.004,.007),vec3(.152,.174,.209),silver);
				float light=strike*(1.-smoothstep(.04,.50,length(p-glint_at/extent)));
				float core=exp(-dot(p,p)*inv*inv*6.);
				smoke+=vec3(1.,.68,.32)*(light*1.42+core*(heat*1.6+early*10.));
				float opacity=1.-exp(-step_t*coeff*fill*smoothstep(.015,.18,t*inv));
				sum+=trans*smoke*opacity;
				trans*=1.-opacity;
				if(trans<.009)break;
			}
			t+=step_t;
		}
		float alpha=1.-trans;
		if(alpha<.001)discard;
		ALBEDO=sum/alpha;
		ALPHA=alpha;
	}else{
		vec2 f=UV*2.-1.;
		float r2=dot(f,f);
		if(r2>1.)discard;
		float shine=.12+foil.x*1.9;
		ALBEDO=vec3(.72,.86,1.)*shine+vec3(1.,.72,.40)*(foil.y+foil.w)*1.3;
		ALPHA=(1.-smoothstep(.10,1.,r2))*(.23+.72*foil.x)*foil.z;
	}
}
"""

var shader:Shader
var texture:NoiseTexture3D
var tracked:Dictionary={}


func prepare()->void:
	if DisplayServer.get_name()=="headless":return
	if not shader:
		var field:=FastNoiseLite.new()
		field.seed=19436
		field.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		field.frequency=.061
		field.fractal_octaves=5
		texture=NoiseTexture3D.new()
		texture.width=96
		texture.height=96
		texture.seamless=true
		texture.depth=96
		texture.noise=field
		shader=Shader.new()
		shader.code=CODE

func _make()->ShaderMaterial:
	prepare()
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter(&"dust",texture)
	return mat

func tick(ch,_dt:float)->void:
	if DisplayServer.get_name()=="headless":return
	if not is_instance_valid(ch) or ch.clouds.is_empty():
		if not tracked.is_empty():clear()
		return
	var active:Dictionary={}
	for cl in ch.clouds:
		if not cl.get("aloft",false):continue
		var mist=cl.get("mist")
		if not is_instance_valid(mist) or not mist is MultiMeshInstance3D:continue
		var id:int=mist.get_instance_id()
		active[id]=true
		if tracked.has(id) and not is_same(tracked[id].cloud,cl):
			_restore(id)
		if not tracked.has(id):
			var mat:=_make()
			mat.set_shader_parameter(&"angle",fmod(float(hash(cl.centre))*.643,TAU))
			tracked[id]={"node":weakref(mist),"stock":mist.material_override,"mat":mat,
				"bounds":mist.custom_aabb,"applied":mist.custom_aabb,"cloud":cl}
			mist.material_override=mat
		var m:ShaderMaterial=tracked[id].mat
		var radius:float=ch.radius(cl)
		# Vertex displacement extends beyond the pooled mist's original ±650 m.
		# Allow for the advancing rim and outward spray.
		var slot:Dictionary=tracked[id]
		var span:=ceilf(radius*1.5)+4.
		var margin:=AABB(-Vector3.ONE*span,Vector3.ONE*(2.*span))
		if not slot.applied.encloses(margin):
			slot.applied=slot.bounds.merge(margin.grow(12.))
			mist.custom_aabb=slot.applied
		var age:float=cl.age
		var ttl:float=cl.get("life",75.)
		var fading:=1.-smoothstep(.65,1.,age/ttl)
		m.set_shader_parameter(&"extent",radius)
		m.set_shader_parameter(&"age_s",float(cl.get("_xb_visual_age",age)))
		m.set_shader_parameter(&"bloom_s",1.95 if cl.has("_xb_cover") else 1.10)
		m.set_shader_parameter(&"alive",fading*(.73 if cl.has("k") else 1.))
		m.set_shader_parameter(&"strike",float(cl.get("flash",0.)))
		m.set_shader_parameter(&"glint_at",cl.get("flash_at",cl.centre)-cl.centre)
	for id in tracked.keys():
		if not active.has(id):_restore(id)

func _restore(id:int)->void:
	var slot:Dictionary=tracked[id]
	var mist=slot.node.get_ref()
	if is_instance_valid(mist):
		if mist.material_override==slot.mat:mist.material_override=slot.stock
		if mist.custom_aabb==slot.applied and slot.applied!=slot.bounds:mist.custom_aabb=slot.bounds
	tracked.erase(id)

func clear()->void:
	for id in tracked.keys():_restore(id)

