extends RefCounted
# One 250 m lot between intersections. Major axes stay at least 90 m clear.
# Nominal footprints, heights, settlement angles. The builder scales each type per lot.
const FORMS := [
	[122,32,51,0], [74,68,58,0], [56,120,55,0], [58,83,51,22],
	[105,24,75,0], [74,47,50,0], [110,41,38,-12], [61,97,46,-7],
	[53,145,62,0], [87,16,56,0], [62,76,48,-29], [130,36,47,0],
	[146,26,38,0], [122,37,64,0], [18,100,18,0]
]
# Authored silhouettes on the approach. Coordinates are block indices.
const FOCUS := {
	Vector2i(-1,5):0, Vector2i(0,5):9, Vector2i(-1,4):5, Vector2i(0,4):3,
	Vector2i(-1,3):6, Vector2i(0,3):-1, Vector2i(-1,2):-1, Vector2i(0,2):0,
	Vector2i(-2,3):7, Vector2i(1,3):11, Vector2i(-2,2):10, Vector2i(1,2):9,
	Vector2i(-3,-1):5, Vector2i(-3,0):4, Vector2i(-4,-1):8, Vector2i(-4,0):7,
	Vector2i(-5,0):10, Vector2i(2,-1):6, Vector2i(2,0):4, Vector2i(3,0):11,
	Vector2i(-1,-3):6, Vector2i(0,-3):5, Vector2i(-2,-3):3, Vector2i(1,-3):9
}

# Distinct west-side silhouettes. Broken viaducts terminate inside their
# lots, leaving each intersecting street open from the ground up.
const VIADUCT := 12
const MILL := 13
const STACK := 14
const WORKS := {
	Vector2i(-7,-2): MILL, Vector2i(-6,-2): MILL,
	Vector2i(-7,-1): MILL, Vector2i(-5,-2): MILL,
	Vector2i(-6,1): VIADUCT, Vector2i(-5,1): VIADUCT, Vector2i(-4,1): VIADUCT,
	Vector2i(-3,1): VIADUCT, Vector2i(-2,1): VIADUCT,
	Vector2i(3,1): VIADUCT, Vector2i(4,1): VIADUCT, Vector2i(5,1): VIADUCT,
	Vector2i(-7,4): MILL, Vector2i(-6,4): MILL,
	Vector2i(-5,5): VIADUCT, Vector2i(-4,5): VIADUCT, Vector2i(-3,5): VIADUCT
}

static func _landmark(key: Vector2i, radius: float) -> int:
	if WORKS.has(key):
		return WORKS[key]
	if radius<2700.:
		return -1
	# Fragments of the ring roads and satellite industrial parks.
	var band := posmod(key.y,23)
	var run := posmod(key.x+7*floori(key.y/23.),31)
	if band==5 and run<7 and run!=3:
		return VIADUCT
	if (band==3 or band==4) and run>0 and run<4:
		return MILL
	return -1

static func _chimneys(rows: PackedFloat32Array, pos: Vector2, variant: float) -> void:
	for i in 2:
		var p := pos+Vector2(-34.+68.*i,74.)
		var broken := i==1 and variant<.5
		var height := (112. if i==0 else (43. if broken else 78.))*(.84+.29*variant)
		rows.append_array(PackedFloat32Array([p.x,p.y,STACK,18.,height,18.,0.,-.095 if broken else 0.,variant]))

static func bake(blasts: Array, paint: PackedByteArray, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 151
	var holes := {}
	for b in blasts:
		holes[Vector2i(b[0],b[1])] = true
	var rows := PackedFloat32Array()
	var centres := [[-6,0,0],[6,0,1],[0,-7,2],[0,6,3]]
	var belts := [[2,2,3,5,7,8,10,1],[0,0,5,6,9,11,11,1],[4,4,6,9,9,0,5],[3,6,10,9,5,0,11]]
	var standing := 0
	for j in range(-64,64):
		for i in range(-64,64):
			var key := Vector2i(i,j)
			var pos := Vector2(i+.5,j+.5)*250.0
			if pos.length()<360 or holes.has(key) and not FOCUS.has(key) and not WORKS.has(key):
				continue
			var district := posmod(floori((i+3)/8.0)*13 + floori((j+2)/7.0)*7,4)
			for site in centres:
				if key.distance_to(Vector2i(site[0],site[1]))<5.0:
					district = site[2]
			var forms: Array = belts[district]
			var kind := int(forms[rng.randi()%forms.size()])
			var scar := absf(sin((i*.69+j)*.38)+.6*cos(j*.8-i*.3))
			var vacant := .23 + (.40 if scar<.39 else .0)
			var financial := pos.y < -770. and pos.y > -2280. and absf(pos.x)<1220.
			if financial:
				# Two clusters framing the approach, with a lower saddle behind the hive.
				var peak := absf(absf(pos.x)-610.)<335. and absf(pos.y+1470.)<610.
				if peak:
					kind = [8,8,4,2,7,8][posmod(i*3+j*5,6)]
					vacant = .08
				elif absf(pos.x)<235.:
					kind = [0,9,6][posmod(i+j,3)]
			if pos.x>760. and pos.x<1940. and absf(pos.y)<1560.:
				kind = [0,5,11,6,10,0][posmod(i+3*j,6)]
				vacant = .19
			if rng.randf() < vacant or pos.length()<570.:
				kind = -1
			var landmark := _landmark(key,pos.length())
			if landmark>=0:
				kind = landmark
			kind = int(FOCUS.get(key,kind))
			var yaw := (PI*.5 if rng.randf()<.37 else 0.0) + rng.randf_range(-.055,.055)
			if FOCUS.has(key) or kind>=VIADUCT:
				yaw = 0.0
			var dims := Vector3.ZERO
			var tilt := 0.0
			var variant := rng.randf()
			if kind>=0:
				var f: Array = FORMS[kind]
				dims = Vector3(f[0]*rng.randf_range(.73,1.08),f[1]*rng.randf_range(.8,1.13),f[2]*rng.randf_range(.8,1.14))
				tilt = deg_to_rad(float(f[3]))
				if kind==VIADUCT:
					dims = Vector3(120.+variant*34.,17.+variant*16.,38.)
					tilt = deg_to_rad((3.1+variant*6.)*(-1. if posmod(i,2)==0 else 1.))
					yaw = (variant-.5)*.156
				elif kind==MILL:
					dims = Vector3(122.,34.+7.*variant,64.)
					pos.y -= 21.
					_chimneys(rows,pos,variant)
					standing += 2
				elif financial and kind==8:
					dims.y *= 1.04+variant*.30
				standing += 1
			var box_w := dims.x*cos(tilt)+dims.y*absf(sin(tilt))
			var span := Vector2(box_w*absf(cos(yaw))+dims.z*absf(sin(yaw)),dims.z*absf(cos(yaw))+box_w*absf(sin(yaw)))
			var slack := Vector2(82,82)-span*.5
			if kind>=VIADUCT:
				slack = Vector2.ZERO
			pos += Vector2(rng.randf_range(-.8,.8)*slack.x,rng.randf_range(-.8,.8)*slack.y)
			# R in the Hive paint stores the soft contact shadow and the soot around each ruin.
			var index := Vector2i(roundi(pos.x/31.25)+512, roundi(pos.y/31.25)+512)
			for z in range(maxi(0,index.y-4),mini(1025,index.y+5)):
				for x in range(maxi(0,index.x-4),mini(1025,index.x+5)):
					var q := (Vector2(x-512,z-512)*31.25-pos).abs() - span*.5
					var ao := 1.0-smoothstep(-9.0,48.0,maxf(q.x,q.y)) if kind>=0 else 1.0-smoothstep(3.0,90.0,q.length())
					var k := (z*1025+x)*4
					paint[k] = maxi(paint[k],int(ao*255))
			rows.append_array(PackedFloat32Array([pos.x,pos.y,kind,dims.x,dims.y,dims.z,yaw,tilt,variant]))
	var f := FileAccess.open_compressed("res://data/zones/ashfall_blocks.bin",FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(rows.to_byte_array())
	f.close()
	print("ASHFALL ",standing," standing, ",rows.size()/9-standing," collapsed, ",holes.size()," blast sites")
