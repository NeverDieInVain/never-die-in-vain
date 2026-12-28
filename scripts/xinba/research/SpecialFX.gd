extends Node3D
## Procedural world-space shot effects. No physics, audio or damage side effects.
## Attach once below the world viewport. Caller supplies world-space coordinates.
enum { RAY, FLARE, RING, SMOKE, DEBRIS }
const CAP := [352, 96, 40, 104, 80]
const BLUE := Color(0.035,0.32,1)
const ICE := Color(0.48,0.88,1)
const ARC := Color(0.44,0.16,1)
const WHITE := Color(0.92,0.98,1)
const GOLD := Color(1.0,0.55,0.14)
const FIRE := Color(1.0,0.20,0.022)

class Particle:
	var kind: int
	var pos: Vector3
	var vel: Vector3
	var frame: Basis
	var a: Vector3
	var b: Vector3
	var tint: Color
	var age: float
	var life: float
	var drag: float
	var gravity: float
	var sustain: float

var _batches: Array[MultiMesh] = []
var _live: Array[Particle] = []
var _rng := RandomNumberGenerator.new()
var _noise: Texture2D
var _counts := PackedInt32Array([0,0,0,0,0])

func _ready() -> void:
	# The renderer rebases world_root around the pilot every frame.
	# Particle positions use stable simulation coordinates local to that root.
	transform = Transform3D.IDENTITY
	_rng.randomize()
	set_process(false)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.053
	noise.fractal_octaves = 5
	_noise = ImageTexture.create_from_image(noise.get_image(128,128))
	for i in CAP.size():
		_build(i)

func _build(i: int) -> void:
	var mesh: PrimitiveMesh
	if i == RAY or i == DEBRIS:
		var beam := CylinderMesh.new()
		beam.top_radius = 1.0 if i == RAY else 0.35
		beam.bottom_radius = 1.0
		beam.height = 1.0
		beam.radial_segments = 8 if i == RAY else 5
		beam.rings = 0
		beam.cap_top = i != RAY
		beam.cap_bottom = i != RAY
		mesh = beam
	elif i == RING:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.918
		ring.outer_radius = 1.0
		ring.rings = 64
		ring.ring_segments = 6
		mesh = ring
	else:
		mesh = QuadMesh.new()
	var shader := Shader.new()
	var code := "shader_type spatial;\nrender_mode unshaded, shadows_disabled, depth_draw_never, "
	code += "blend_mix;\n" if i in [SMOKE,DEBRIS] else "blend_add;\n"
	if i == SMOKE:
		code += "uniform sampler2D grain: filter_linear, repeat_disable;\n"
	if i == RAY:
		code += """
varying vec3 beam_axis;
void vertex() {
	beam_axis = normalize(MODELVIEW_MATRIX[1].xyz);
}
"""
	if i in [FLARE,SMOKE]:
		code += """
void vertex() {
	vec3 axis = MODEL_MATRIX[0].xyz;
	float width = length(axis);
	vec2 rot = normalize(axis.xz);
	UV = mat2(rot,vec2(-rot.y,rot.x)) * (UV - 0.5) + 0.5;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz*width,0.),
		vec4(INV_VIEW_MATRIX[1].xyz*width,0.),
		vec4(INV_VIEW_MATRIX[2].xyz*width,0.),MODEL_MATRIX[3]);
}
"""
	code += """
void fragment() {
	float depth = -VERTEX.z;
	float strength = COLOR.a * smoothstep(1.5, 5.5, depth);
	vec3 light = COLOR.rgb;
"""
	match i:
		FLARE:
			code += """
	float r2 = dot(UV-0.5,UV-0.5)*4.;
	strength *= max(0.,1.-r2) * (0.55*exp(-4.*r2) + 1.7*exp(-46.*r2));
	strength *= mix(0.16,1.,smoothstep(5.,21.,depth));
	light *= 1.8;
"""
		SMOKE:
			code += """
	float v = texture(grain,UV).r;
	float a = length(UV-0.5)*2.;
	float fluff = 1. - smoothstep(0.06, 1., a + (0.51-v)*0.65);
	strength *= fluff * smoothstep(0.13,0.7,v) * mix(0.12,1.,smoothstep(7.,28.,depth));
	light *= 0.66 + v*0.68 + (0.5-UV.y)*0.22;
"""
		RAY:
			code += """
	vec3 sight = VIEW-beam_axis*dot(VIEW,beam_axis);
	float edge = abs(dot(NORMAL,normalize(sight+vec3(0.00001))));
	strength *= 0.046 + 0.954*edge*edge*edge;
	light *= 1.65;
"""
		RING:
			code += """
	strength *= mix(0.27,1.,smoothstep(5.,19.,depth));
	strength *= smoothstep(0.07,0.93,abs(dot(NORMAL,VIEW)));
	light *= 1.58;
"""
	code += "	ALBEDO = light;\n	ALPHA = clamp(strength,0.,1.);\n}\n"
	shader.code = code
	var mat := ShaderMaterial.new()
	mat.shader = shader
	if i == SMOKE: mat.set_shader_parameter("grain",_noise)
	mat.render_priority = 1 if i in [RAY, FLARE, RING] else 0
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = CAP[i]
	mm.visible_instance_count = 0
	_batches.append(mm)
	var obj := MultiMeshInstance3D.new()
	obj.multimesh = mm
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obj.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(obj)

func _emit(kind: int, pos: Vector3, frame: Basis, a: Vector3, b: Vector3, tint: Color, life: float, delay := 0., vel := Vector3.ZERO, drag := 0., gravity := 0., sustain := 0.) -> void:
	if _counts[kind] >= CAP[kind] or life <= 0.: return
	var p := Particle.new()
	p.kind = kind
	p.pos = pos
	p.vel = vel
	p.frame = frame
	p.a = a
	p.b = b
	p.tint = tint
	p.age = -delay
	p.life = life
	p.drag = drag
	p.gravity = gravity
	p.sustain = sustain
	_counts[kind] += 1
	_live.append(p)
	set_process(true)

func _process(dt: float) -> void:
	if _batches.is_empty(): return
	var count := PackedInt32Array([0,0,0,0,0])
	var n := 0
	for p in _live:
		p.age += dt
		var i := p.kind
		if p.age >= p.life:
			_counts[i] -= 1
			continue
		_live[n] = p
		n += 1
		if p.age < 0.: continue
		var u := p.age/p.life
		var t := p.age if p.drag == 0. else (1.-exp(-p.age*p.drag))/p.drag
		var center := p.pos + t*p.vel + Vector3.DOWN*(0.5*p.gravity*p.age*p.age)
		var size := p.a.lerp(p.b,1.-(1.-u)*(1.-u))
		var col := p.tint
		col.a *= 1. - smoothstep(p.sustain,1.,u)
		if i == SMOKE: col.a *= smoothstep(0.,0.14,u)
		var mm := _batches[i]
		var idx := count[i]
		mm.set_instance_transform(idx,Transform3D(p.frame * Basis.from_scale(size),center))
		mm.set_instance_color(idx,col)
		count[i] += 1
	_live.resize(n)
	for i in CAP.size():
		if _batches[i].visible_instance_count != count[i]:
			_batches[i].visible_instance_count = count[i]
	if n == 0: set_process(false)

func _axis(d: Vector3) -> Basis:
	var x := d.cross(Vector3.UP if absf(d.y)<.96 else Vector3.RIGHT).normalized()
	return Basis(x,d,x.cross(d))

func _radial(frame: Basis, angle: float) -> Vector3:
	return frame.x*cos(angle) + frame.z*sin(angle)

func _line(a: Vector3, b: Vector3, r: float, tint: Color, life: float, delay := 0., vel := Vector3.ZERO, drag := 0., gravity := 0., sustain := 0.) -> void:
	var diff := b-a
	var length := diff.length()
	if length < 0.0001: return
	_emit(RAY,(a+b)*.5,_axis(diff/length),Vector3(r,length,r),Vector3(r*.28,length,r*.28),tint,life,delay,vel,drag,gravity,sustain)

func _puff(kind: int, pos: Vector3, width: float, end_width: float, tint: Color, life: float, delay := 0., vel := Vector3.ZERO, drag := 0.) -> void:
	_emit(kind,pos,Basis(Vector3.UP,_rng.randf_range(0,TAU)),Vector3.ONE*width,Vector3.ONE*end_width,tint,life,delay,vel,drag)

func _loop(at: Vector3, d: Vector3, r0: float, r1: float, tint: Color, life: float, delay := 0., vel := Vector3.ZERO) -> void:
	_emit(RING,at,_axis(d),Vector3.ONE*r0,Vector3.ONE*r1,tint,life,delay,vel)

func _spark(pos: Vector3, vel: Vector3, length: float, tint: Color, life: float, delay := 0., width := .049) -> void:
	_line(pos,pos+vel.normalized()*length,width,tint,life,delay,vel,1.8,10.)

func _arc(a: Vector3,b: Vector3,r: float,segments: int,life: float,delay: float) -> void:
	var frame := _axis((b-a).normalized())
	var last := a
	for j in range(1,segments+1):
		var next := a.lerp(b,float(j)/segments)
		if j < segments: next += _radial(frame,_rng.randf_range(0,TAU))*r*_rng.randf_range(.19,1.)
		_line(last,next,.052,Color(.72,.94,1.,.97),life,delay)
		_line(last,next,.15,Color(.06,.34,1.,.38),life,delay)
		last = next



func fire(id: String, origin: Vector3, end: Vector3, hits: Array) -> void:
	if not origin.is_finite() or not end.is_finite(): return
	var length := origin.distance_to(end)
	if length < .05: return
	var d := (end-origin)/length
	var frame := _axis(d)
	if id == "oth1200":
		_cannon(origin,d,length,frame)
		return
	if id == "j36l":
		_line(origin,end,.086,WHITE,.102,0.,Vector3.ZERO,0.,0.,.49)
		_line(origin,end,.215,Color(.08,.7,1.,.88),.159)
		_line(origin,end,.48,Color(.018,.32,1.,.45),.24)
		_line(origin,end,.98,Color(.013,.16,1.,.135),.32)
		_puff(FLARE,origin,2.8,6.0,ICE,.105)
		_puff(FLARE,origin,4.,9.,Color(.01,.38,1.,.75),.15)
	elif id == "rail99":
		length = minf(preload("res://scripts/xinba/research/SpecialHit.gd").RAIL_RANGE,length)
		end = origin + d*length
		_rail(origin,end,d,length,frame)
	else:
		return
	var seen: Array[Vector3] = []
	for hit in hits:
		var point: Variant = hit
		if hit is Dictionary:
			point = hit.get("position",hit.get("pos",hit.get("point")))
		elif hit is Node3D and is_instance_valid(hit):
			point = hit.global_position
		if not point is Vector3 or not point.is_finite(): continue
		var along := d.dot(point-origin)
		if along < -.5 or along > length + 1.: continue
		var fresh := true
		for other in seen:
			if point.distance_squared_to(other) < 1.5:
				fresh = false
				break
		if not fresh: continue
		seen.append(point)
		_hit(point,d,frame,id=="rail99",.053+along*.000075 if id=="rail99" else 0.)
		if seen.size()>=12: break

func _hit(pos: Vector3,d: Vector3,f: Basis,rail: bool,delay: float) -> void:
	var flash_pos := pos - d*.35
	_puff(FLARE,flash_pos,4.,9. if rail else 6.,WHITE,.111,delay)
	_puff(FLARE,flash_pos,6.,13. if rail else 9.,GOLD if rail else BLUE,.22,delay)
	if rail:
		_puff(FLARE,pos,5.,18.,Color(.18,.78,1.,.60),.19,delay)
		for j in 3:
			_arc(pos,pos+_radial(f,j*TAU/3.)*_rng.randf_range(3.7,10.)+d*2.,1.6,7,.13,delay)
	else:
		_puff(FLARE,flash_pos,1.6,1.,Color(1.,.35,.045),.51,delay+.041)
		_puff(SMOKE,pos,1.5,4.7,Color(.23,.25,.29,.55),.68,delay,Vector3.UP*2.7)
	for i in (8 if rail else 4):
		var dir := _radial(f,_rng.randf_range(0,TAU)) + d*_rng.randf_range(-.86,.7)
		_spark(pos,dir*_rng.randf_range(6.,21.),_rng.randf_range(.47,1.85),ICE if rail else GOLD,_rng.randf_range(.14,.37),delay)

func _rail(pos: Vector3,end: Vector3,d: Vector3,length: float,f: Basis) -> void:
	_puff(FLARE,pos+d*1.2,8.,21.,WHITE,.127)
	_puff(FLARE,pos+d*2.7,18.,31.,Color(1.,.88,.5,.73),.185)
	_puff(FLARE,end,9.,39.,Color(1.,.76,.32,.71),.27)
	_line(pos,end,.19,WHITE,.127)
	_line(pos,end,.31,Color(1.,.86,.26,.58),.172)
	for i in 9:
		var center:=pos+d*(length*(.08+.103*i))
		_puff(FLARE,center,2.,15.,Color(1.,.81,.24,.77),.25)
	for i in 8:
		_spark(pos+d*2.,(d*1.8+_radial(f,TAU*i/8.))*_rng.randf_range(12.,24.),1.4,ICE,.23,.01)

func _cannon(pos: Vector3,d: Vector3,length: float,f: Basis) -> void:
	var speed := 1550.
	var travel := length/speed
	var v := d*speed
	# Solid body and short incandescent tracer follow the same timed trajectory.
	_emit(DEBRIS,pos,_axis(d),Vector3(.59,2.9,.59),Vector3(.59,2.9,.59),Color(.32,.25,.17),travel,0.,v,0.,0.,.985)
	_emit(RAY,pos-d*3.2,_axis(d),Vector3(.34,4.4,.34),Vector3(.32,4.4,.32),GOLD,travel,0.,v,0.,0.,.98)
	_emit(RAY,pos-d*7.25,_axis(d),Vector3(.64,11.5,.64),Vector3(.33,11.5,.33),Color(1.,.24,.04,.42),travel,0.,v,0.,0.,.97)
	_emit(FLARE,pos-d*.9,Basis.IDENTITY,Vector3.ONE*4.3,Vector3.ONE*3.8,GOLD,travel,0.,v,0.,0.,.95)
	_puff(FLARE,pos+d*2.,5.6,11.,Color(1.,.78,.39),.077)
	_puff(FLARE,pos+d*3.,9.,16.,Color(1.,.24,.018,.65),.142)
	_loop(pos+d*1.1,d,1.,6.,Color(.91,.66,.51,.24),.23,0.,d*23.)
	for i in 9:
		var radial := _radial(f,TAU*i/9.)
		var vz := _rng.randf_range(15.,43.)
		var tip := d*_rng.randf_range(3.,8.)+radial*_rng.randf_range(.25,1.65)
		_line(pos+d*.35,pos+tip,.27,FIRE,.089,0.,d*vz,6.)
		_puff(FLARE,pos+tip*.47,2.5,6.8,GOLD,.098,.0,d*vz,4.)
		_puff(SMOKE,pos+tip*.52,2.8,10.1,Color(.34,.315,.28,.72),_rng.randf_range(.53,.95),.026,d*vz + radial*10.+Vector3.UP*5.,3.65)
		_spark(pos+tip*.55,d*vz*1.7+radial*16.,2.,GOLD,.27)

func explode(pos: Vector3, radius: float) -> void:
	if not pos.is_finite() or not is_finite(radius) or radius <= 0.: return
	var r := clampf(radius,6.,94.)
	var front := clampf(radius,6.,210.)
	var up := Vector3.UP
	var center := pos+up*r*.069
	_puff(FLARE,center,r*.74,r*1.85,Color(1.,.8,.44,.89),.136)
	_puff(FLARE,center,r*1.1,r*2.1,Color(1.,.245,.045,.58),.29)
	_loop(pos+up*.47,up,front*.1,front,Color(1.,.72,.38,.265),.37)
	_loop(pos+up*.56,up,front*.059,front*.91,Color(.98,.86,.69,.14),.47,.03)
	for i in 21:
		var a := TAU*i/21.+_rng.randf_range(-.12,.12)
		var side := Vector3(cos(a),0.,sin(a))
		var outward := side*r*_rng.randf_range(2.15,3.4)
		var eject := (side*.55+up*_rng.randf_range(.16,1.2))*r
		var wait := _rng.randf_range(.008,.075)
		var dirt := Color(.4,.324,.248,.70)
		_puff(SMOKE,center+side*r*.13,.14*r,.58*r,dirt,_rng.randf_range(.86,1.57),wait,outward+up*r*.17,3.68)
		_spark(center,eject*2.6,r*_rng.randf_range(.06,.14),GOLD,.36,wait,r*.0041)
		if i%2 == 0:
			_puff(FLARE,center,r*.075,r*.028,Color(1.,.265,.04,.93),_rng.randf_range(.36,.85),wait,eject*1.47,1.9)
		var width := r*_rng.randf_range(.005,.015)
		var shard := Vector3(width,width*_rng.randf_range(2.3,4.7),width)
		_emit(DEBRIS,center,_axis(eject.normalized()),shard,shard*.65,Color(.12,.082,.062),_rng.randf_range(.59,1.45),wait,eject*_rng.randf_range(.9,1.8),1.24,r*1.45,.76)
	for j in 13:
		var dir := Vector3(_rng.randf_range(-.62,.62),_rng.randf_range(.21,1.15),_rng.randf_range(-.62,.62))
		var wait := _rng.randf_range(0.,.092)
		var hot := center+dir*r*.16
		var w := r*_rng.randf_range(.41,.72)
		_puff(FLARE,hot,w*.64,w*1.12,FIRE,_rng.randf_range(.23,.64),wait,dir*r*.62,2.7)
		_puff(SMOKE,hot,w*.46,w*1.39,Color(.079,.068,.064,.96),_rng.randf_range(1.54,2.68),wait+.048,dir*r*.84+Vector3(2.,4.,0.),1.7)
		_puff(SMOKE,hot,w*.18,w*.95,Color(.18,.157,.139,.79),_rng.randf_range(1.2,2.09),wait+.121,dir*r*.78,2.1)




# Persistent Type 99 discharge. Local Y runs from muzzle to contact.
# The thin core and five annular fields are cosmetic. The invisible
# damage radius is independently tunable. Scroll speed uses world metres.
var _rail_body: MeshInstance3D
var _rail_materials: Array[ShaderMaterial] = []

const RAIL_PLASMA := """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled, blend_add;
uniform float seconds;
uniform float layer;
varying vec3 axis;
varying float depth;
varying float cap;
void vertex() {
    axis = normalize(MODELVIEW_MATRIX[1].xyz);
    depth = (VERTEX.y + 0.5) * length(MODELVIEW_MATRIX[1].xyz);
    cap = abs(NORMAL.y);
}
void fragment() {
    vec3 perp = VIEW-axis*dot(VIEW,axis);
    float side = clamp(abs(dot(NORMAL,perp))/max(length(perp),0.0001),0.,1.);
    float axial = smoothstep(.75,.99,abs(dot(axis,VIEW)));
    float z = depth-147.*seconds;
    float runs = pow(.5+.5*cos(0.352*z),16.);
    float hot = 1.-smoothstep(0.,.18,seconds);
    float glow = 1.+0.14*runs+.045*cos(z*.71);
    vec3 color = vec3(1.0,.65,.074);
    float light = .167*pow(side,6.);
    if (layer>1.5) {
        color=vec3(1.9,1.75,1.12);
        light=0.73+0.50*side;
    } else if (layer>.5) {
        color=vec3(1.0,.89,.19);
        light=.76*pow(side,3.);
    }
    if (cap>.5) light*=layer>1.5 ? 1. : .015;
    ALBEDO=color*glow*(1.+hot*.42);
    ALPHA=light*(FRONT_FACING ? 1. : .16)*mix(1.,.48,axial);
}
"""
func _rail_build() -> void:
	var shader := Shader.new()
	shader.code = RAIL_PLASMA
	var tube := CylinderMesh.new()
	tube.height = 1.0
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.radial_segments = 96
	tube.rings = 2
	_rail_materials.clear()
	for i in 3:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("layer",float(i))
		mat.render_priority = 1
		_rail_materials.append(mat)
		var mesh := MeshInstance3D.new()
		mesh.name = ["Rail99Body","Rail99Mantle","Rail99Core"][i]
		mesh.mesh = tube
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mesh.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if i == 0:
			_rail_body = mesh
			mesh.visible = false
			add_child(mesh)
		else:
			var r := 0.234 if i == 1 else 0.056
			mesh.scale = Vector3(r,1.0,r)
			_rail_body.add_child(mesh)

func rail_update(a: Vector3, b: Vector3, radius: float, elapsed: float, duration: float, points: Array) -> void:
	var span := a.distance_to(b)
	if not is_finite(span) or span < 0.001 or radius <= 0.0 or not is_finite(radius) or elapsed >= duration:
		rail_stop()
		return
	if not is_instance_valid(_rail_body):
		_rail_build()
	var d := (b-a)/span
	var frame := _axis(d)
	_rail_body.transform = Transform3D(frame*Basis.from_scale(Vector3(radius,span,radius)),(a+b)*0.5)
	for mat in _rail_materials:
		mat.set_shader_parameter("seconds",elapsed)
	_rail_body.visible = true
	_ion_trail(a,d,span,frame,elapsed)
	for i in mini(8,points.size()):
		var p: Variant = points[i]
		if p is Vector3 and p.is_finite():
			_hit(p,d,frame,true,0.0)

func rail_stop() -> void:
	for wake in _wakes:wake.visible=false
	_ion_mark=-1
	_beam_mark=-1
	_soil_mark=-1
	if is_instance_valid(_rail_body):
		_rail_body.visible = false


# Muzzle field and five coaxial, contracting wavefronts. All distances are in
# simulation metres and all transforms are relative to the rebased world.
const CORONA_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled, blend_add;
uniform float power;
uniform float seconds;
uniform float charging;
varying float axial;
void vertex() {
    axial = abs(normalize(MODELVIEW_MATRIX[1].xyz).z);
}
float band(float r, float c, float s) {
    float pixel = min(fwidth(r),0.10);
    float t = (r-c)/sqrt(s*s+0.20*pixel*pixel);
    return exp(-t*t);
}
void fragment(){
    vec2 pos = 2.0*(UV-vec2(0.5));
    float r = length(pos)*1.55;
    if (r > 1.54) {discard;}
    float phi = atan(pos.y,pos.x+0.00001);
    float drift = 0.009*sin(5.0*phi+seconds*4.0)+0.005*sin(11.0*phi-seconds*9.0);
    float q = 0.725+(r-0.725)*1.18+drift;
    float rot = phi*3.0-seconds*4.3;
    float peak = pow(0.5+0.5*cos(rot),5.0);
    float stria = 0.84+0.11*sin(rot*2.0+q*25.0)+0.05*sin(23.0*phi+q*52.0+seconds*8.0);
    // Magenta fringe on the outside, yellow, green and blue on the inside.
    vec3 primary = vec3(1.0,0.095,0.32)*band(q,0.828,0.075)
                 + vec3(1.0,0.74,0.08)*band(q,0.774,0.060)
                 + vec3(0.20,1.0,0.34)*band(q,0.721,0.059)
                 + vec3(0.055,0.63,1.0)*band(q,0.661,0.055)
                 + vec3(0.62,0.12,0.93)*band(q,0.600,0.057);
    vec3 fog = vec3(1.,0.89,0.50)*band(q,0.744,0.182)*(0.13+0.29*peak);
    vec3 prep = vec3(1.,0.12,0.42)*band(q,0.345,0.073)
              + vec3(1.,0.88,0.34)*band(q,0.433,0.080)
              + vec3(0.42,0.85,1.)*band(q,0.522,0.083)
              + vec3(0.97,0.77,0.95)*band(q,0.64,0.138)
              + vec3(0.14,0.81,1.)*band(q,0.78,0.125);
    vec3 glow = mix(primary*stria+fog,prep,charging);
    glow += vec3(1.,.86,.52)*band(q,.735,.062)*peak*.33;
    glow += (1.-charging)*(.29+.36*peak)*(vec3(1.,.79,.26)*band(q,.784,.015)+vec3(.22,.87,1.)*band(q,.665,.012));
    glow += vec3(1.,.77,.55)*band(r,.736,.24)*(.036+.032*cos(rot));
    float streak = 0.645+0.009*sin(6.0*phi-3.0*seconds)+0.003*sin(14.0*phi);
    glow += (1.-charging)*(.16+.38*peak)*vec3(.28,.84,1.)*band(q,streak,.005);
    glow += vec3(1.,.90,.62)*band(q,.775,.008)*.42*pow(peak,3.0);
    float camera = smoothstep(0.8,0.995,axial);
    // Local spectral bloom. Broader Gaussian lobes light both sides of
    // the annulus, including the space between rings. No viewport blur.
    float w = .035*sin(phi*2.0-seconds*2.3)+.02*cos(phi*3.0+seconds*1.9);
    float haze = .77+.23*cos(phi*2.0+seconds*1.42)+.14*sin(phi*5.0-seconds*2.6);
    float rr = r+drift*.5+w;
    vec3 spill = vec3(1.,.28,.34)*band(rr,.857,.153)*.40
               + vec3(1.,.84,.36)*band(rr,.759,.191)*.38
               + vec3(.37,.87,.98)*band(rr,.606,.159)*.32
               + vec3(.91,.64,.94)*band(rr,.52,.216)*.21;
    vec3 mist = mix(vec3(1.,.68,.24),vec3(.58,.88,1.),.5+.5*cos(phi+seconds*.78));
    spill += mist*band(rr,.75,.36)*.28;
    float spread = mix(1.,.39,camera)*mix(1.,.65,charging);
    ALBEDO = glow*.87+spill*haze*spread;
    ALPHA = power*mix(1.,0.40,camera)*smoothstep(0.25,2.2,-VERTEX.z)*(1.-smoothstep(1.21,1.54,r));
}
"""

# A second, curved skin keeps the light visible from grazing angles.
const HALO_SKIN := """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, blend_add;
uniform float power;
uniform float seconds;
varying vec3 local;
varying vec3 axis;
void vertex() {
    local=VERTEX;
    axis=normalize(MODELVIEW_MATRIX[1].xyz);
    VERTEX.y *= .72;
}
void fragment() {
    float axial=abs(dot(axis,VIEW));
    float side=1.0-smoothstep(.04,.45,axial);
    float r=length(local.xz);
    float phi=atan(local.z,local.x);
    float beams=.5+.5*cos(5.*phi+seconds*3.4);
    float edgelight=pow(max(0.,dot(VIEW,NORMAL)),1.66);
    vec3 color=mix(vec3(.16,.66,1.),vec3(.48,1.,.53),smoothstep(.645,.739,r));
    color=mix(color,vec3(1.,.74,.14),smoothstep(.728,.768,r));
    color=mix(color,vec3(1.,.17,.31),smoothstep(.764,.823,r));
    float hot=(1.-smoothstep(.003,.012,abs(r-.763)))*(.17+.46*pow(beams,3.));
    ALBEDO=color*(.88+.18*beams)+vec3(1.,.98,.78)*hot;
    ALPHA=power*(.13+.59*side)*edgelight*smoothstep(.15,1.5,-VERTEX.z);
}
"""
var _wakes:Array[MeshInstance3D]=[]
var _ion_mark:=-1
var _beam_mark:=-1
var _soil_mark:=-1

func _waves_ready()->void:
	if not _wakes.is_empty():return
	var ring:=PlaneMesh.new()
	ring.size=Vector2(3.1,3.1)
	var program:=Shader.new()
	program.code=CORONA_SHADER
	var surface:=Shader.new()
	surface.code=HALO_SKIN
	var tube:=TorusMesh.new()
	tube.inner_radius=.62
	tube.outer_radius=.83
	tube.rings=168
	tube.ring_segments=18
	for i in 5:
		var mat:=ShaderMaterial.new()
		mat.shader=program
		mat.render_priority=2
		var mesh:=MeshInstance3D.new()
		mesh.mesh=ring
		mesh.material_override=mat
		mesh.name="InductionRing"+str(i)
		mesh.visible=false
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		mesh.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mesh)
		var hull:=MeshInstance3D.new()
		hull.mesh=tube
		var edge:=ShaderMaterial.new()
		edge.shader=surface
		hull.material_override=edge
		hull.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hull.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		hull.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		mesh.add_child(hull)
		_wakes.append(mesh)

func _wave(index:int,p:Vector3,frame:Basis,r:float,t:float,power:float,charge:bool)->void:
	var wave:=_wakes[index]
	wave.visible=power>0.005
	if not wave.visible:return
	wave.transform=Transform3D(frame*Basis.from_scale(Vector3(r,1.,r)),p)
	var hull:MeshInstance3D=wave.get_child(0)
	hull.visible=not charge
	if hull.visible:
		hull.scale=Vector3(1.,r,1.)
		hull.material_override.set_shader_parameter("power",power)
		hull.material_override.set_shader_parameter("seconds",t)
	var mat:ShaderMaterial=wave.material_override
	mat.set_shader_parameter("seconds",t)
	mat.set_shader_parameter("power",power)
	mat.set_shader_parameter("charging",1. if charge else 0.)

func rail_charge(pos:Vector3,d:Vector3,elapsed:float)->void:
	if not pos.is_finite() or not d.is_finite() or d.is_zero_approx():return
	_waves_ready()
	d=d.normalized()
	var f:=_axis(d)
	var u:=clampf(elapsed*.5,0.,1.)
	var amp:=smoothstep(0.,.18,u)
	var r:=1.5+12.9*pow(u,.70)
	_wave(0,pos+d*.46,f,r,elapsed,amp*(.56+.24*u),true)
	for i in range(1,5):_wakes[i].visible=false
	if int(elapsed*23.)==_ion_mark:return
	_ion_mark=int(elapsed*23.)
	_puff(FLARE,pos+d*.52,1.2,2.+2.*u,Color(.81,.88,1.,.28+.24*u),.105)
	if u>.88:_puff(FLARE,pos+d*.6,1.1,6.5,Color(1.,.91,.62,.64),.097)

func _ion_trail(a:Vector3,d:Vector3,span:float,frame:Basis,elapsed:float)->void:
	_waves_ready()
	# A coherent train, largest near the emitter. Only the phase of the light
	# moves quickly. No expanding cylinder or expanding shockwave along the shot.
	for i in 5:
		# Extend the outer endpoint from 33.95 to 67.90 m at every age.
		# Keep the first annulus attached to the same muzzle-relative position.
		var lead:=6.4+4.35*(1.-exp(-1.85*elapsed))
		var z:=lerpf(lead,2.*(lead+23.2),pow(float(i)/4.,1.22))
		var att:=pow(.681,float(i))
		var wave_r:=14.35*att*(1.+.026*sin(elapsed*11.-i*1.51))
		var gain:=(.53-.037*i)*(.98+.085*sin(14.*elapsed-i*1.43))
		gain*=smoothstep(-.09,.045,elapsed-i*.038)*(1.-smoothstep(4.78,5.,elapsed))
		if z>span:gain=0.
		_wave(i,a+d*z,frame,wave_r,elapsed+i,gain,false)
	if int(elapsed*15.)!=_beam_mark:
		_beam_mark=int(elapsed*15.)
		_puff(FLARE,a+d*.65,2.,6.,Color(1.,.85,.34,.57),.133)
		_puff(FLARE,a+d*span,9.,30.,Color(1.,.67,.17,.6),.18)
		for j in 5:
			var z:=span*(j+_rng.randf())/5.
			_puff(FLARE,a+d*z,1.4,5.6,Color(1.,.9,.3,.52),.13)
		for i in 2:
			var z:=minf(span*.86,_rng.randf_range(32.,110.) if i==0 else _rng.randf_range(110.,span*.95))
			var reach:=minf(span-z,_rng.randf_range(26.,52.))
			var amp:=_rng.randf_range(.65,1.94)
			var prev:=a+d*z
			var theta:=_rng.randf_range(0.,TAU)
			for j in range(1,11):
				var t:=float(j)*.1
				var end:=a+d*(z+reach*t)+_radial(frame,theta+t*4.+_rng.randf_range(-.53,.53))*amp*sin(t*PI)*_rng.randf_range(.35,1.3)
				_line(prev,end,.054,Color(.58,.93,1.,1.),.086)
				_line(prev,end,.19,Color(.04,.39,1.,.32),.092)
				prev=end
	if int(elapsed*6.)==_soil_mark:return
	_soil_mark=int(elapsed*6.)
	var terrain:=get_node_or_null("/root/Terrain")
	if not terrain:return
	for i in 7:
		var dist:=span*(float(i)+_rng.randf_range(.12,1.))/7. if i>0 else minf(span,10.+_rng.randf_range(0.,27.))
		var p:=a+d*dist
		var floor_y:float=terrain.ground(p)
		if p.y-floor_y>31. or p.y-floor_y< -2.:continue
		p.y=floor_y+1.
		var kick:=frame.x*(-1. if (i+_soil_mark)%2==0 else 1.)
		_puff(SMOKE,p+kick*2.,3.,_rng.randf_range(14.,22.),Color(.68,.54,.31,.52),1.22,0.,kick*17.+Vector3.UP*11.,1.2)

