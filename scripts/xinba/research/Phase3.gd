extends RefCounted
# Shared read-only geometry. Replace only this airframe's visible mesh references.
const DIR := "tsf/t94p3/"
const SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool recolor=false;
uniform vec3 plates : source_color = vec3(1.);
uniform vec3 lower : source_color = vec3(1.);
uniform vec3 trims : source_color = vec3(.37);
uniform vec3 frame : source_color = vec3(.19);
uniform vec3 accent : source_color = vec3(.05,.18,.9);
uniform vec3 glow : source_color = vec3(.05,.51,1.);
uniform bool bottom=false;
void fragment(){
 vec3 tex = texture(atlas,UV).rgb;
 bool add_on = UV.x < 0.0;
 vec3 c = add_on ? COLOR.rgb : tex;
 float blue = smoothstep(.18,.63,c.b-max(c.r,c.g*.75));
 float pale = smoothstep(.14,.66,c.r);
 if (recolor && !add_on){
  float dark = max(c.r,c.g);
  vec3 shaded=mix(frame * (.44 + dark * 7.),trims * (.52+dark*1.7),smoothstep(.052,.13,dark));
  shaded=mix(shaded,(bottom ? lower : plates)*(.19+.81*dark),smoothstep(.24,.42,dark));
  vec3 stripe=mix(accent,glow,smoothstep(.54,.93,c.b));
  c=mix(shaded,stripe*max(.28,c.b),smoothstep(.045,.22,c.b-max(c.r,c.g*.82)));
 }
 if(recolor && COLOR.a < .1) { c=glow; blue=1.; }
 ALBEDO = c;
 ROUGHNESS = mix(.43,.57,pale);
 METALLIC = mix(.46,.14,pale);
 EMISSION = c * blue * .92;
 if(!FRONT_FACING){ NORMAL = -NORMAL; }
}
"""
var parts := {}
var tried := false
var material:ShaderMaterial
func stream(raw:PackedByteArray,doc:Dictionary,idx:int)->PackedByteArray:
	var accessor:Dictionary=doc.accessors[idx]
	var view:Dictionary=doc.bufferViews[accessor.bufferView]
	var start:int=view.byteOffset
	return raw.slice(start,start+int(view.byteLength))

func load_body()->bool:
	if tried:return parts.size()==19
	tried=true
	var b:=FileAccess.get_file_as_bytes("res://xinba/"+DIR+"t94p3.glb")
	var img:=Image.new()
	var err:=img.load_png_from_buffer(FileAccess.get_file_as_bytes("res://xinba/"+DIR+"body.png"))
	if err!=OK or b.size()<28 or b.decode_u32(0)!=0x46546c67:return false
	var size:=b.decode_u32(12)
	var doc=JSON.parse_string(b.slice(20,20+size).get_string_from_utf8())
	if not doc is Dictionary or not doc.has("meshes"):return false
	var raw:=b.slice(28+size)
	img.generate_mipmaps()
	material=ShaderMaterial.new()
	material.shader=Shader.new()
	material.shader.code=SHADER
	material.set_shader_parameter("atlas",ImageTexture.create_from_image(img))
	var groups:={}
	for mesh in doc.meshes:
		var name:String=mesh.name.get_slice("_",0)
		if not groups.has(name):groups[name]=[]
		groups[name].append_array(mesh.primitives)
	for name in groups:
		var verts:=PackedVector3Array()
		var norms:=PackedVector3Array()
		var uv:=PackedVector2Array()
		var colors:=PackedColorArray()
		var ids:=PackedInt32Array()
		for pr in groups[name]:
			var base:=verts.size()
			var pos:=stream(raw,doc,pr.attributes.POSITION).to_float32_array()
			var ns:=stream(raw,doc,pr.attributes.NORMAL).to_float32_array()
			var tex:=stream(raw,doc,pr.attributes.TEXCOORD_0).to_float32_array()
			var ix:=stream(raw,doc,pr.indices).to_int32_array()
			var color:Array=doc.materials[pr.material].pbrMetallicRoughness.baseColorFactor
			var c:=Color(color[0],color[1],color[2])
			if doc.materials[pr.material].name in ["visor","glow","lamp"]:c.a=0.
			var count:=int(pos.size()/3)
			if ns.size()!=pos.size() or tex.size()!=count*2:return false
			for i in count:
				verts.append(Vector3(pos[3*i],pos[3*i+1],pos[3*i+2]))
				norms.append(Vector3(ns[3*i],ns[3*i+1],ns[3*i+2]))
				uv.append(Vector2(tex[2*i],tex[2*i+1]))
				colors.append(c)
			for j in range(0,ix.size(),3):
				ids.append(base+ix[j])
				ids.append(base+ix[j+2])
				ids.append(base+ix[j+1])
		var arrays:=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=verts
		arrays[Mesh.ARRAY_NORMAL]=norms
		arrays[Mesh.ARRAY_TEX_UV]=uv
		arrays[Mesh.ARRAY_COLOR]=colors
		arrays[Mesh.ARRAY_INDEX]=ids
		var part:=ArrayMesh.new()
		part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		part.surface_set_material(0,material)
		part.resource_name="Phase3_"+name
		parts[name]=part
	return parts.size()==19

func solid(m)->bool:
	if m.livery.get("pattern","solid")!="solid":return false
	for key in ["advanced","parts"]:
		var data=m.livery.get(key)
		if data is Dictionary or data is Array:
			if not data.is_empty():return false
		elif data:return false
	return true

func bind(m,original:bool,override:Dictionary)->Array:
	if not load_body():return []
	var table:Dictionary=m.style_state.get("v3_parts",{})
	var names:={}
	for part in parts:
		var src=table.get(part)
		if src is MeshInstance3D:src=src.mesh
		if src is Mesh:names[src.get_aabb()]=part
	var swaps:=[]
	var finishes:=[material,material]
	if not original:
		var colors:Dictionary=m.style_state.get("v3_P",{})
		var uniform_names:={"lt":"plates","lo":"lower","dk":"trims","fr":"frame","red":"accent","glow":"glow"}
		for ix in 2:
			var custom:ShaderMaterial=material.duplicate()
			custom.set_shader_parameter("recolor",true)
			custom.set_shader_parameter("bottom",ix==1)
			for channel in uniform_names:
				var color:Color=colors.get(channel,Color.WHITE)
				if channel in override:color=Color.from_string(override[channel],color)
				custom.set_shader_parameter(uniform_names[channel],Color(color,1.))
			finishes[ix]=custom
	for mi in m._part_mis:
		if not is_instance_valid(mi) or not mi is MeshInstance3D or not mi.mesh:continue
		var id:String=names.get(mi.mesh.get_aabb(),"")
		if not parts.has(id):continue
		var mesh:ArrayMesh=parts[id]
		var bound:AABB=mi.mesh.get_aabb()
		if bound.position.distance_to(mesh.get_aabb().position)>.003 or bound.size.distance_to(mesh.get_aabb().size)>.003:continue
		var finish:ShaderMaterial=finishes[1 if id in ["hips","thighl","thighr","shinl","shinr","footl","footr"] else 0]
		swaps.append([weakref(mi),mi.mesh,mesh,mi.material_override,finish])
		mi.mesh=mesh
		mi.material_override=finish
	if OS.has_feature("debug") or OS.get_cmdline_user_args().has("--pod-log"):
		print("PHASE3 atlas=",swaps.size(),"/",parts.size()," native=",names.size()," original=",original)
	return swaps

