extends RefCounted
const Roof = preload("res://scripts/skyline/roof.gd")
const DATA := {"Harbour": [100.0, [57.26698303222656, 100.0, 45.418643951416016], [0.0, 6.911532402038574, -28.63349151611328, 28.63349151611328, -22.709321975708008, 22.709321975708008, 0.0, 6.911532402038574, 94.78672790527344, -27.152448654174805, 27.152448654174805, -21.22827911376953, 21.22827911376953, 0.0, 94.78672790527344, 98.73617553710938, -15.205370903015137, 15.205370903015137, -9.552725791931152, 9.552725791931152, 0.0, 98.73617553710938, 100.0, -5.430490016937256, 5.430490016937256, -3.9494471549987793, 3.9494471549987793, 0.0]], "Terraces": [92.0, [67.06689453125, 92.0, 51.28644943237305], [0.0, 6.903944969177246, -33.533447265625, 33.533447265625, -25.643224716186523, 25.643224716186523, 0.0, 6.903944969177246, 41.42367172241211, -32.05403137207031, 32.05403137207031, -24.163808822631836, 24.163808822631836, 0.0, 41.42367172241211, 62.13550567626953, -32.05403137207031, 26.136363983154297, -22.191251754760742, 22.191251754760742, 0.0, 62.13550567626953, 77.91595458984375, -32.05403137207031, 20.21869659423828, -20.21869659423828, 20.21869659423828, 0.0, 77.91595458984375, 90.73756408691406, -32.05403137207031, 14.301029205322266, -18.24614143371582, 18.24614143371582, 0.0, 90.73756408691406, 92.0, -14.301029205322266, -3.451972484588623, -3.9451115131378174, 3.9451115131378174, 0.0]], "Gate": [96.0, [71.05262756347656, 96.0, 44.407894134521484], [0.0, 6.907894611358643, -35.52631378173828, 35.52631378173828, -22.203947067260742, 22.203947067260742, 0.0, 6.907894611358643, 94.7368392944336, -34.01200485229492, -4.391940593719482, -20.723684310913086, 20.723684310913086, 0.0, 6.907894611358643, 84.86842346191406, 4.391940593719482, 34.01200485229492, -20.723684310913086, 20.723684310913086, 0.0, 22.697368621826172, 30.592105865478516, -4.391940593719482, 4.391940593719482, -10.776315689086914, 10.776315689086914, 0.0, 64.14473724365234, 72.03947448730469, -4.391940593719482, 4.391940593719482, -10.776315689086914, 10.776315689086914, 0.0, 94.7368392944336, 96.0, -24.62960433959961, -13.77434253692627, -3.9473683834075928, 3.9473683834075928, 0.0]], "Drift": [88.0, [55.1971321105957, 88.0, 43.36917495727539], [0.0, 6.899641513824463, -27.59856605529785, 27.59856605529785, -21.684587478637695, 21.684587478637695, 0.0, 6.899641513824463, 83.78135681152344, -26.120071411132812, 14.2921142578125, -20.206092834472656, 20.206092834472656, 0.15384616625058983, 83.78135681152344, 86.73834991455078, -7.14605712890625, 18.974014282226562, -12.123655319213867, 12.123655319213867, 0.0, 86.73834991455078, 88.0, 0.4928315281867981, 11.335124969482422, -3.9426522254943848, 3.9426522254943848, 0.0]], "Exchange": [85.0, [60.09503936767578, 85.0, 47.287899017333984], [0.0, 6.896152019500732, -30.04751968383789, 30.04751968383789, -23.643949508666992, 23.643949508666992, 0.0, 6.896152019500732, 19.703290939331055, -22.658784866333008, 28.569772720336914, -22.166202545166016, 22.166202545166016, 0.0, 19.703290939331055, 32.51042938232422, -28.569772720336914, 22.658784866333008, -22.166202545166016, 22.166202545166016, 0.0, 32.51042938232422, 45.317569732666016, -22.658784866333008, 28.569772720336914, -22.166202545166016, 22.166202545166016, 0.0, 45.317569732666016, 58.12471008300781, -28.569772720336914, 22.658784866333008, -22.166202545166016, 22.166202545166016, 0.0, 58.12471008300781, 70.93184661865234, -22.658784866333008, 28.569772720336914, -22.166202545166016, 22.166202545166016, 0.0, 70.93184661865234, 83.7389907836914, -28.569772720336914, 22.658784866333008, -22.166202545166016, 22.166202545166016, 0.0, 83.7389907836914, 85.0, -8.37389850616455, 2.462911367416382, -3.9406583309173584, 3.9406583309173584, 0.0]], "Archive": [76.0, [59.0062141418457, 76.0, 45.23809814453125], [0.0, 6.884057998657227, -29.50310707092285, 29.50310707092285, -22.619049072265625, 22.619049072265625, 0.0, 6.884057998657227, 65.89027404785156, -28.027950286865234, 28.027950286865234, -21.143892288208008, 21.143892288208008, 0.0, 65.89027404785156, 74.74120330810547, -19.619565963745117, 19.619565963745117, -14.800724983215332, 14.800724983215332, 0.0, 74.74120330810547, 76.0, -5.408902645111084, 5.408902645111084, -3.9337475299835205, 3.9337475299835205, 0.0]], "Trinity": [98.0, [76.9943618774414, 98.0, 48.36825180053711], [0.0, 6.909749984741211, -38.4971809387207, 38.4971809387207, -24.184125900268555, 24.184125900268555, 0.0, 6.909749984741211, 71.07171630859375, -36.927677154541016, -12.427679061889648, -17.767929077148438, 17.767929077148438, 0.0, 6.909749984741211, 96.73650360107422, -12.25, 12.25, -22.70346450805664, 22.70346450805664, 0.0, 6.909749984741211, 83.90410614013672, 12.427679061889648, 36.927677154541016, -19.742143630981445, 19.742143630981445, 0.0, 96.73650360107422, 98.0, -5.429089546203613, 5.429089546203613, -3.9484286308288574, 3.9484286308288574, 0.0]], "Beacon": [100.0, [51.342811584472656, 100.0, 43.44392013549805], [0.0, 6.911532402038574, -25.671405792236328, 25.671405792236328, -21.721960067749023, 21.721960067749023, 0.0, 6.911532402038574, 79.97630310058594, -24.19036293029785, 24.19036293029785, -20.240917205810547, 20.240917205810547, 0.0, 79.97630310058594, 90.83728790283203, -19.747236251831055, 19.747236251831055, -15.797788619995117, 15.797788619995117, 0.0, 90.83728790283203, 98.73617553710938, -12.095181465148926, 12.095181465148926, -8.703594207763672, 8.703594207763672, 0.0, 98.73617553710938, 100.0, -5.430490016937256, 5.430490016937256, -3.9494471549987793, 3.9494471549987793, 0.0]]}
var table: Roof
var base: Vector3
var inv: Basis
var turn: Basis
var parts: PackedFloat32Array
var scale: Vector3
func bind(name: String, origin: Vector3, yaw: float, size: Vector3, shared: Roof):
	base=origin
	turn=Basis(Vector3.UP,yaw)
	inv=turn.transposed()
	table=shared
	var nominal:Array=DATA[name][1]
	scale=size/Vector3(nominal[0],nominal[1],nominal[2])
	parts=PackedFloat32Array(DATA[name][2])
	for i in range(0,parts.size(),7):
		parts[i]*=scale.y
		parts[i+1]*=scale.y
		parts[i+2]*=scale.x
		parts[i+3]*=scale.x
		parts[i+4]*=scale.z
		parts[i+5]*=scale.z
		parts[i+6]*=scale.x/scale.y

func support(p:Vector3, margin:float)->float:
	var v:=inv*(p-base)
	var ceiling:=v.y+4.
	var top:=deck(v.x,v.z,ceiling)
	if top==-INF:return -INF
	for x in range(-1,2):
		for z in range(-1,2):
			if x==0 and z==0:continue
			var y:=deck(v.x+margin*x,v.z+margin*z,ceiling)
			if absf(y-top)>0.25:return -INF
	return base.y+top

# Resolve against the union, so a push across a seam cannot place a body in the next section.
# A tilted section sweeps from its lower to its upper x for the body's height.
func push(point:Vector3, radius:float, height:float)->Vector3:
	var p:=inv*(point-base)
	var a:=p.x
	var b:=p.x
	var c:=p.z
	var d:=p.z
	for step in range(parts.size()/7+1):
		var changed:=false
		for i in range(0,parts.size(),7):
			var lo:=parts[i]
			var hi:=minf(parts[i+1],cut_level)
			if hi<=lo:continue
			if p.y+height<lo or p.y>=hi-0.001:continue
			var k:=parts[i+6]
			var t0:=maxf(0.,p.y-lo)*k
			var t1:=(minf(hi,p.y+height)-lo)*k
			var left:=parts[i+2]+minf(t0,t1)-radius
			var right:=parts[i+3]+maxf(t0,t1)+radius
			var front:=parts[i+4]-radius
			var back:=parts[i+5]+radius
			if p.z>front and p.z<back and left<b and right>a:
				if left<a or right>b:
					changed=true
					a=minf(a,left)
					b=maxf(b,right)
			if p.x>left and p.x<right and front<d and back>c:
				if front<c or back>d:
					changed=true
					c=minf(c,front)
					d=maxf(d,back)
		if not changed:break
	if a==b:return Vector3.ZERO
	var dx:=a-p.x if p.x-a<b-p.x else b-p.x
	var dz:=c-p.z if p.z-c<d-p.z else d-p.z
	var delta:=Vector3(dx,0,0) if absf(dx)<absf(dz) else Vector3(0,0,dz)
	return turn*(delta+delta.normalized()*.002)

var lower:Array=[]
var upper:Array=[]
var skin:ShaderMaterial
var cut_level:=INF
var finished:=false
var detached:=false
var slab_count:=0
var material_id:=0
var initial:Transform3D

func register(nodes:Array,close:Transform3D,tex:ImageTexture):
	lower=nodes
	initial=close
	var mat:StandardMaterial3D=lower[0].material_override
	skin=ShaderMaterial.new()
	skin.shader=preload("res://scripts/skyline/section.gdshader")
	skin.set_shader_parameter("facade",mat.albedo_texture)
	skin.set_shader_parameter("wounds",tex)
	skin.set_shader_parameter("unit_scale",scale)
func mark(column:int):
	material_id=column
	skin.set_shader_parameter("column",column)
	for i in 2:lower[i].material_override=skin

func split_at(h:float):
	cut_level=h
	skin.set_shader_parameter("level",h)
	var other:=skin.duplicate() as ShaderMaterial
	other.set_shader_parameter("upper",true)
	for i in 2:
		var source:MultiMeshInstance3D=lower[i]
		var copy:=MultiMeshInstance3D.new()
		copy.multimesh=source.multimesh
		copy.material_override=other
		copy.custom_aabb=source.custom_aabb
		copy.visibility_range_begin=source.visibility_range_begin
		copy.visibility_range_end=source.visibility_range_end
		copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		source.get_parent().add_child(copy)
		upper.append(copy)
	var xfs:Array[Transform3D]=[]
	for j in range(0,parts.size(),7):
		if parts[j]>=h or parts[j+1]<=h:continue
		var x:=(parts[j+2]+parts[j+3])*.5+parts[j+6]*(h-parts[j])
		var z:=(parts[j+4]+parts[j+5])*.5
		var half_y:=.23
		var dims:=Vector3(parts[j+3]-parts[j+2],2.*half_y,parts[j+5]-parts[j+4])
		xfs.append(Transform3D(turn.scaled_local(dims),base+turn*Vector3(x,h-half_y,z)))
	slab_count=xfs.size()
	if slab_count==0:return
	var colors:=PackedColorArray()
	var rng:=RandomNumberGenerator.new()
	rng.seed=int(round(h*1193.))+401
	for j in slab_count:colors.append(Color(.36,.33,.29))
	for j in slab_count:
		var slab:=xfs[j]
		var size:=slab.basis.get_scale()
		# Broken slab edges, room partitions and loose concrete share the cap batch.
		for e in 4:
			var side:=e%2
			var sign_side:=1. if e<2 else -1.
			var span:=size.x if side==0 else size.z
			var count:=maxi(2,roundi(span/3.2))
			for u in count:
				if rng.randf()<.28:continue
				var dx:=(float(u)+.5)/float(count)-.5
				var dz:=sign_side*.482
				var local:=Vector3(dx*size.x,0,dz*size.z) if side==0 else Vector3(dz*size.x,0,dx*size.z)
				var high:=rng.randf_range(.45,2.1)
				var width:=span/float(count)*rng.randf_range(.48,.93)
				var dims:=Vector3(width,high,.34) if side==0 else Vector3(.34,high,width)
				var rot:=Basis(Vector3.FORWARD,rng.randf_range(-.22,.22))*Basis(Vector3.RIGHT,rng.randf_range(-.24,.24))
				xfs.append(Transform3D(turn*rot.scaled_local(dims),slab.origin+turn*local+Vector3.UP*high*.42))
				var c:=rng.randf_range(.17,.43)
				colors.append(Color(c,c*.96,c*.88))
		for u in 44:
			var x:=rng.randf_range(-.4,.4)*size.x
			var z:=rng.randf_range(-.42,.42)*size.z
			var dims:=Vector3(minf(size.x*.16,rng.randf_range(.4,3.7)),rng.randf_range(.2,1.45),minf(size.z*.13,rng.randf_range(.6,2.4)))
			var rot:=Basis.from_euler(Vector3(rng.randf_range(-.5,.5),rng.randf_range(0.,PI),rng.randf_range(-.42,.42)))
			xfs.append(Transform3D(turn*rot.scaled_local(dims),slab.origin+turn*Vector3(x,.29,z)))
			var c:=rng.randf_range(.19,.51)
			colors.append(Color(c,c*.93,c*.85))
	var mesh:=BoxMesh.new()
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.roughness=.94
	mesh.material=mat
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=mesh
	mm.instance_count=xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i,xfs[i])
		mm.set_instance_color(i,colors[i])
	for group in [lower,upper]:
		var cap:=MultiMeshInstance3D.new()
		cap.multimesh=mm
		cap.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cap.visibility_range_end=9000.
		lower[0].get_parent().add_child(cap)
		group.append(cap)
func shift_top(r:Basis,org:Vector3):
	var xf:=Transform3D(r,org-r*(base+Vector3.UP*cut_level))
	for node in upper:node.transform=xf
func lose_top():
	for node in upper:node.queue_free()
	upper.clear()
	detached=true
func shift_base(r:Basis,org:Vector3):
	var xf:=Transform3D(r,org-r*base)
	for node in lower:node.transform=xf
func finish():
	for node in lower:node.visible=false
	finished=true
func deck(x:float,z:float,ceiling:float)->float:
	if cut_level==INF:return table.local_top(x/scale.x,z/scale.z,ceiling/scale.y)*scale.y
	if ceiling>=cut_level:
		for j in range(0,parts.size(),7):
			if parts[j]>=cut_level or parts[j+1]<=cut_level:continue
			if z<parts[j+4] or z>parts[j+5]:continue
			var shift:=parts[j+6]*(cut_level-parts[j])
			if x>=parts[j+2]+shift and x<=parts[j+3]+shift:return cut_level
	return table.local_top(x/scale.x,z/scale.z,minf(ceiling,cut_level)/scale.y)*scale.y

