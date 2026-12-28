extends SceneTree
## godot --headless --path . -s tools/gen_ashfall.gd
## Bake the whole 32 km zone, including the monument's three meshes and radial collision bands.
const ROOT := "res://data/zones/ashfall"
const Plan := preload("res://scripts/ashfall_plan.gd")
const N := 1025
const CELL := 31.25
const SIDES := 72
const LEVELS := 50
var rnd := RandomNumberGenerator.new()
var bands: Array = []
var st := SurfaceTool.new()
var sample := false

func _init() -> void:
	var zone: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + ".json"))
	var hv: Dictionary = zone.hive
	var root := Node3D.new()
	root.name = "YoungHive"
	for y in LEVELS:
		var b := PackedFloat32Array()
		b.resize(SIDES + 2)
		bands.append(b)
	for lod in 3:
		var mi := MeshInstance3D.new()
		mi.name = "monument_lod%d" % lod
		mi.mesh = _spire(lod)
		root.add_child(mi)
		mi.owner = root
	var packed := PackedScene.new()
	var status := packed.pack(root)
	if status == OK:
		status = ResourceSaver.save(packed, hv.monument.model, ResourceSaver.FLAG_COMPRESS)
	root.free()
	if status != OK:
		push_error("Ashfall monument bake failed %d" % status)
		quit(1)
		return
	var outline := []
	for b in bands:
		var row := [0.0, 0.0]
		for k in SIDES:
			var r := maxf(b[2 + k], maxf(b[2 + (k + 1) % SIDES], b[2 + (k + SIDES - 1) % SIDES]) * 0.93)
			row.append(snappedf(r, 0.1))
		outline.append(row)
	_json(hv.monument.shape, {"dy":2,"n":SIDES,"bands":outline})
	_terrain(zone)
	print("ASHFALL baked ", LEVELS, " bands and ", N*N, " ground samples")
	quit()

func _json(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()

func _bin(suffix: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open_compressed(ROOT + suffix, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(bytes)
	f.close()

func _terrain(zone: Dictionary) -> void:
	var h := PackedFloat32Array()
	var m := PackedByteArray()
	var paint := PackedByteArray()
	h.resize(N*N)
	m.resize(N*N*4)
	paint.resize(N*N*4)
	var plain := float(zone.hive.plain)
	var noise := FastNoiseLite.new()
	noise.seed = int(zone.seed)
	noise.frequency = 0.00029
	noise.fractal_octaves = 3
	var points := {}
	for j in N:
		var z := (j - 512) * CELL
		for i in N:
			var x := (i - 512) * CELL
			var k := j * N + i
			var d := Vector2(x,z).length()
			var v := noise.get_noise_2d(x,z)
			var y := plain + _relief(x,z,d,v,noise)
			if d < 320.0:
				var a := atan2(z,x)
				var r := d * (1.0 + 0.042*sin(5.0*a) + 0.034*cos(9.0*a))
				var lip := exp(-pow((r-235.0)/51.0,2))
				y = plain - 12.0 + 12.0*smoothstep(86.0,233.0,r)
				y += lip * (7.5 + 4.5*sin(4.0*a-1.2))
				y += 2.2*sin(a*18.0 + r*.016)*smoothstep(64.0,170.0,r)*(1.0-smoothstep(235.0,395.0,r))
				# A solid inner core for height-field queries. The surface collision follows the plates.
				y += 52.0 * (1.0-smoothstep(0.0,31.25,d))
				paint[k*4+2] = int(218.0*(1.0-smoothstep(170.0,414.0,d)))
				for gate in zone.hive.gates:
					var gr := Vector2(x-float(gate.c[0]),z-float(gate.c[1])).length()
					var r0 := float(gate.r)
					y = lerpf(plain + 2.0 - r0*.41*(1.0-smoothstep(2.0,r0,gr)),y,smoothstep(r0,2.2*r0,gr))
			if d>278. and d<930.:
				y += _heave(Vector2(x,z),d,k,paint)
			h[k] = y
			m[k*4] = 255
	# Blast bowls in the footprint of cleared blocks. The same mask is used by the city builder.
	var blast := []
	rnd.seed = int(zone.seed)
	for j in range(-64,64):
		for i in range(-64,64):
			var c := Vector2(i+.5,j+.5)*250.0
			if rnd.randf() > .054 or c.length()<580.0 or Plan.FOCUS.has(Vector2i(i,j)) or Plan.WORKS.has(Vector2i(i,j)):
				continue
			var rad := rnd.randf_range(46,97)
			blast.append([i,j])
			var ic := int(c.x/CELL)+512
			var jc := int(c.y/CELL)+512
			for iz in range(maxi(0,jc-5),mini(N,jc+6)):
				for ix in range(maxi(0,ic-5),mini(N,ic+6)):
					var t := Vector2(ix-ic,iz-jc).length()*CELL/rad
					var k := iz*N+ix
					h[k] += rad * (-.13*(1.0-smoothstep(.18,1.0,t))+.035*exp(-pow((t-1.0)/.18,2)))
					paint[k*4+1] = maxi(paint[k*4+1],int(190.0*(1.0-smoothstep(.45,1.3,t))))
					paint[k*4+3] = maxi(paint[k*4+3],int(176.*exp(-pow((t-1.)/.24,2))))
	_strikes(h,paint,blast)
	_grade(h)
	_dust(h,paint)
	for gate in zone.hive.gates:
		points["gate_"+str(gate.id)] = {"x":gate.c[0],"z":gate.c[1],"mouth_y":plain+2.0,"y":plain+2.0-float(gate.r)*.41,"role":"gate"}
	_json(ROOT+"_points.json",{"waypoints":points})
	Plan.bake(blast,paint,int(zone.seed))
	_bin("_h.bin",h.to_byte_array())
	_bin("_map.bin",m)
	_bin("_paint.bin",paint)

# Distances in metres. Positive Z is South Avenue. All of this runs at bake time.
func _relief(x: float, z: float, d: float, v: float, noise: FastNoiseLite) -> float:
	var warp := noise.get_noise_2d(2.8*x+731.,2.8*z-1165.)
	var bench := 28.0 + v*98.0 + 30.0*sin(x/775.0+z/1670.0) + 18.0*warp
	var district := bench + 13.0*sin(x/290.-z/940.+v)*cos(z/430.)
	if d < 3500.0:
		# A high crescent to the north, cut by a saddle on the axis of the hive.
		var u := x+warp*105.
		var t := z+v*155.
		var north := 1.0-smoothstep(.30,1.10,Vector2((u+115.)/1800.,(t+1590.)/1260.).length())
		var crown := 97.0-44.0*exp(-pow((u-80.)/314.,2.0))+14.*sin(u/217.)
		# The floor has dropped under the eastern housing estates.
		var fault := u-1380.+.20*t+78.*sin(t/364.)
		var basin := (1.-smoothstep(285.,785.,absf(fault)))*(1.-smoothstep(735.,1930.,absf(t-144.)))
		var shoulder := exp(-pow((fault-670.)/266.,2.))*27.
		var west := 57.*(1.-smoothstep(.24,1.,Vector2((u+1420.)/1210.,(t-45.)/1320.).length()))
		var local := crown*north + west - 40.*basin + shoulder
		local += 9.*sin(u/205.+t/552.)+warp*13.0
		# The two flanks rise above a broad, gently dipping run into the centre.
		var run := 1.-smoothstep(265.,740.,absf(x))
		run *= smoothstep(280.,550.,z)*(1.-smoothstep(1750.,2460.,z))
		var south := 28.*smoothstep(700.,1550.,z) - 7.*exp(-pow((z-765.)/224.,2.))
		south += 5.*smoothstep(140.,380.,absf(x))
		local += 36.*exp(-pow((absf(u)-610.)/359.,2.)-pow((t-1160.)/740.,2.))
		local = lerpf(local,south,run)
		district = lerpf(local,district,smoothstep(1860.,3500.,d))
	return smoothstep(320.,935.,d)*district

# Long split ridges running away from the shaft. Leave the gate models,
# the floor of the crater and the four principal approaches undisturbed.
func _heave(p: Vector2, d: float, k: int, paint: PackedByteArray) -> float:
	var a := atan2(p.y,p.x)
	var along := a*6.0+sin(a*5.+d*.006)*.65 + .34*sin(d*.019)
	var tooth := pow(maxf(0.,cos(along)),2.2)
	var tip := 670.+170.*sin(a*3.+.4)+66.*cos(a*7.)
	var arm := smoothstep(278.,405.,d)*(1.-smoothstep(416.,tip,d))
	var routes := smoothstep(52.,158.,minf(absf(p.x),absf(p.y)))
	var lift := arm*routes
	var crack := lift*maxf(0.,cos(along+.93))
	paint[k*4+1] = maxi(paint[k*4+1],int(crack*143.))
	paint[k*4+2] = maxi(paint[k*4+2],int(249.*lift*(.46+.54*tooth)))
	paint[k*4+3] = maxi(paint[k*4+3],int(218.*lift*tooth))
	return lift*(4.+30.*tooth+6.*sin(a*11.0+d*.021))-10.*crack

# Scarred impact fields extend into the outer city. Each scar removes only
# the lots it undercuts. The roadway surface itself carries the depression.
func _strikes(h: PackedFloat32Array, paint: PackedByteArray, blast: Array) -> void:
	var craters := [
		Vector3(662,882,229), Vector3(-630,648,178), Vector3(1070,-572,263),
		Vector3(-780,-966,217), Vector3(-1938,886,286), Vector3(552,-1920,202),
		Vector3(1438,1895,171), Vector3(1981,121,191), Vector3(-2480,-1347,253)
	]
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.seed = 427812
	for j in range(-7,7):
		for i in range(-7,7):
			var x := i*2200.+seed_rng.randf_range(380.,1820.)
			var z := j*2200.+seed_rng.randf_range(380.,1820.)
			if Vector2(x,z).length()<3300. or seed_rng.randf()>.55:
				continue
			craters.append(Vector3(x,z,seed_rng.randf_range(152.,314.)))
	for site: Vector3 in craters:
		var c := Vector2(site.x,site.y)
		var radius := site.z
		var phase := seed_rng.randf_range(0.,TAU)
		var ctr := Vector2i((c/CELL).round())+Vector2i(512,512)
		var cells := ceili(radius*1.85/CELL)
		for j in range(maxi(ctr.y-cells,0),mini(ctr.y+cells+1,N)):
			for i in range(maxi(ctr.x-cells,0),mini(ctr.x+cells+1,N)):
				var q := Vector2(i-512,j-512)*CELL-c
				var a := atan2(q.y,q.x)+phase
				var r := q.length()/radius*(1.+.047*sin(a*3.)+.036*sin(a*7.)+.02*sin(a*11.))
				if r>1.68:
					continue
				var floor_k := 1.-smoothstep(.18,1.,r)
				var rim := exp(-pow((r-1.01)/.214,2.0))*(.76+.19*cos(a*5.)+.14*sin(a*9.))
				var jet := (1.-smoothstep(.96,1.66,r))*maxf(0.,cos(13.*a+r*1.91))
				var k := j*N+i
				h[k] += radius*(-.171*floor_k+.066*rim+.019*jet*smoothstep(.78,1.,r))
				paint[4*k+1] = maxi(paint[4*k+1],int(189.*floor_k+32.*jet))
				paint[4*k+3] = maxi(paint[4*k+3],int(218.*minf(1.,rim+.56*jet)))
		var lot := Vector2i((c/250.).floor())
		for j in range(lot.y-2,lot.y+3):
			for i in range(lot.x-2,lot.x+3):
				if (Vector2(i+.5,j+.5)*250.-c).length()<radius+47.:
					blast.append([i,j])

# Limit the rise between adjacent samples on both axes, including the
# shoulders. Protect the existing gates and the shaft's collision profile.
func _grade(h: PackedFloat32Array) -> void:
	var grade := PackedFloat32Array()
	grade.resize(N*N)
	for j in N:
		for i in N:
			var x := absi(i-512)
			var z := absi(j-512)
			var major := mini(mini(x%32,32-x%32),mini(z%32,32-z%32))
			var lane := mini(mini(x%8,8-x%8),mini(z%8,8-z%8))
			var rise := .32
			if lane<=1:
				rise = .18
			if major<=1:
				rise = .115
			if x<=6 and j>524 and j<566:
				rise = .075
			if x*x+z*z<100:
				rise = 5.0
			grade[j*N+i] = rise*CELL
			if h[j*N+i]<27.:
				h[j*N+i] = 3.+24.*exp((h[j*N+i]-27.)/24.)
	# Sweeps from all four corners propagate the road limits through the adjacent lots.
	for pass_id in 8:
		var step := 1 if pass_id%2==0 else -1
		var vertical := step if pass_id%4<2 else -step
		for j in N:
			var row := (j if vertical==1 else N-1-j)*N
			for i in N:
				var k := row+(i if step==1 else N-1-i)
				if grade[k]>100.:
					continue
				var y := h[k]
				if i>0:
					var rise := maxf(grade[k],grade[k-step])
					y = minf(y,h[k-step]+rise)
				if j>0:
					var rise := maxf(grade[k],grade[k-vertical*N])
					y = minf(y,h[k-vertical*N]+rise)
				h[k] = y

# Prebake contact darkening into the existing red channel. A slow falloff
# across the low side of a terrace makes the slopes legible under overcast.
func _dust(h: PackedFloat32Array, paint: PackedByteArray) -> void:
	for j in range(3,N-3):
		for i in range(3,N-3):
			var k := j*N+i
			if (i-512)*(i-512)+(j-512)*(j-512)<144:
				continue
			var gx := h[k+2]-h[k-2]
			var gz := h[k+2*N]-h[k-2*N]
			var bowl := h[k-3]+h[k+3]+h[k-3*N]+h[k+3*N]-4.*h[k]
			var occlusion := clampf((gx-.62*gz)*.027+.016*bowl,0.,.50)
			var m := k*4
			paint[m] = maxi(paint[m],int(255.*occlusion))
			if paint[m+3]>20:
				# Rake ash across exposed material so the rim reads as a torn lip.
				var variation := .82+.13*sin(i*.63+j*1.52)+.13*cos(i*2.24-j*.92)
				paint[m+3] = mini(255,roundi(paint[m+3]*variation))

# The outline is baked from the actual facets. Sample a barycentric lattice at < 1 m spacing.
func _tri(a: Vector3,b: Vector3,c: Vector3,face: Vector3,col: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	if n.is_zero_approx():
		return
	if n.dot(face)<0.0:
		var tmp := c
		c = b
		b = tmp
		n = -n
	var u := Vector3.UP.cross(n).normalized() if absf(n.y)<.99 else Vector3.RIGHT
	var v := n.cross(u)
	st.set_color(col)
	st.set_normal(n)
	for q: Vector3 in [a,b,c]:
		st.set_uv(Vector2(q.dot(u),q.dot(v))/29.0)
		st.add_vertex(q)
	if sample:
		var count := ceili(maxf(a.distance_to(b),maxf(a.distance_to(c),b.distance_to(c)))*1.3)
		for i in count+1:
			var start := a.lerp(b,float(i)/count)
			var end := c.lerp(b,float(i)/count)
			for j in count-i+1:
				var q := start.lerp(end,float(j)/maxi(count-i,1))
				var row := clampi(floori(q.y*.5),0,LEVELS-1)
				var s := posmod(roundi(atan2(q.z,q.x)*SIDES/TAU),SIDES)+2
				bands[row][s] = maxf(bands[row][s],Vector2(q.x,q.z).length())

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,n: Vector3,col: Color) -> void:
	_tri(a,b,c,n,col)
	_tri(a,c,d,n,col)

func _ray(t: float) -> Vector3:
	return Vector3(cos(t),0,sin(t))

func _skin(t: float,y: float) -> Vector3:
	var f := clampf(y/100.0,0.0,1.0)
	var r := 15.0 + 24.0*pow(1.0-f,1.4) + 2.3*cos(5.0*t+.03*y) + 1.9*cos(3*t)
	return _ray(t+.38*f)*r + Vector3(8.0*f*f,y,-4.0*f)

func _spire(lod: int) -> ArrayMesh:
	sample = lod==0
	rnd.seed = 193
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color(.061,.071,.079,0)
	var edge := Color(.29,.315,.34,.5)
	var cnt := 36 if lod==0 else 18
	# A bored-out black throat, then swept, overlapping silver-grey lamellae.
	for i in cnt:
		var a := TAU*i/cnt
		var b := TAU*(i+1)/cnt
		var n := _ray((a+b)*.5+.22)
		var last := _skin(a,-5)
		var other := _skin(b,-5)
		for y in [16,43,68,81]:
			var x := _skin(a,y)
			var z := _skin(b,y)
			_quad(last,other,z,x,n,dark)
			last=x
			other=z
		var mid := Vector3(5,81,-3)
		var u := mid+_ray(a+.31)*9.2
		var v := mid+_ray(b+.31)*9.2
		_quad(last,other,v,u,Vector3.UP,edge)
		_quad(u,v,v-Vector3.UP*42,u-Vector3.UP*42,-n,dark)
		_tri(mid-Vector3.UP*42,u-Vector3.UP*42,v-Vector3.UP*42,Vector3.UP,dark)
	for tier in 6:
		var count := [21,17,15,13,11,10][tier] as int
		for i in count:
			var a := TAU*i/count + tier*1.75 + rnd.randf_range(-.06,.06)
			var w := TAU/count*rnd.randf_range(.49,.78)
			var bottom := float([-4,-3,11,27,44,61][tier])+rnd.randf_range(-3,3)
			var top := float([12,28,46,60,76,92][tier])+rnd.randf_range(-5,5)
			if tier==5:
				top = 100.0 if i==4 else rnd.randf_range(82,98)
			var n := _ray(a+.0038*bottom)
			var reach := float([22,12,10,8,7,5][tier])*rnd.randf_range(.69,1.26)
			var tip := rnd.randf_range(-.4,.65)*w
			var tone := rnd.randf_range(.18,.49)
			var metal := Color(tone*.91,tone*.98,tone*1.06,1)
			var l := _skin(a-w,bottom)+_ray(a-w+.0038*bottom)*reach*.67
			var r := _skin(a+w,bottom+1.5)+_ray(a+w+.0038*bottom)*reach*.61
			var keel := _skin(a,bottom)+n*reach
			var p := _skin(a-w*.71,top-6.1)+n*3.2
			var q := _skin(a+w*.78,top-3.3)+n*3.5
			var apex := _skin(a+tip,top)+n*(5.0+reach*.32)
			_quad(l,keel,apex,p,n,metal)
			_quad(keel,r,q,apex,n,Color(metal.r*.62,metal.g*.7,metal.b*.77,1))
			var inner := apex-n*6.5
			_quad(p,apex,inner,p-n*5.5,Vector3.UP,edge)
			_quad(apex,q,q-n*5.5,inner,Vector3.UP,edge)
			if lod<2:
				_quad(l,p,p-n*5.5,l-n*reach,-_ray(a+PI*.5),dark)
				_quad(r,q,q-n*5.5,r-n*reach,_ray(a+PI*.5),dark)
				_quad(p-n*5.5,inner,keel-n*reach,l-n*reach,-n,dark)
				_quad(inner,q-n*5.5,r-n*reach,keel-n*reach,-n,dark)
			if lod==0:
				for k in 4:
					var t := .16 + .175*k
					var s := l.lerp(p,t)+n*.12
					var e := keel.lerp(apex,t)+n*.13
					_quad(s,e,e+Vector3.UP*.32,s+Vector3.UP*.32,n,edge)
	st.generate_tangents()
	return st.commit()
