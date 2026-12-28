extends RefCounted
## One shared, read-only table per tower. Coordinates are in unscaled model space.
var half: Vector2
var index: PackedInt32Array
var tri: PackedFloat32Array
func decode(bytes: PackedByteArray) -> bool:
	if bytes.size() < 12: return false
	half = Vector2(bytes.decode_float(0),bytes.decode_float(4))
	var n := bytes.decode_s32(8)
	if n < 257 or n*4+12 > bytes.size() or half.x<=0 or half.y<=0: return false
	index = bytes.slice(12,12+n*4).to_int32_array()
	tri = bytes.slice(12+n*4).to_float32_array()
	if tri.size()%7 != 0 or index[0]!=0 or index[256]!=n-257: return false
	for j in 256:
		if index[j]>index[j+1]:return false
	for j in range(257,n):
		if index[j]<0 or index[j]%7!=0 or index[j]+6>=tri.size():return false
	return true

func local_top(x: float, z: float, ceiling: float) -> float:
	if absf(x)>half.x or absf(z)>half.y:return -INF
	var cell:=mini(15,int((x/half.x+1.)*8.))+16*mini(15,int((z/half.y+1.)*8.))
	for j in range(index[cell],index[cell+1]):
		var i:=index[257+j]
		if tri[i]>ceiling:continue
		var ax:=tri[i+1]
		var az:=tri[i+2]
		var bx:=tri[i+3]
		var bz:=tri[i+4]
		var cx:=tri[i+5]
		var cz:=tri[i+6]
		if (x-ax)*(bz-az)<(z-az)*(bx-ax):continue
		if (x-bx)*(cz-bz)<(z-bz)*(cx-bx):continue
		if (x-cx)*(az-cz)<(z-cz)*(ax-cx):continue
		return tri[i]
	return -INF

## Positive axis scales and yaw only. Cache inverse outside the query.
func surface(world: Vector3, inv: Basis, origin: Vector3, sy: float, broken: bool, margin: float=4.0) -> float:
	if broken:return -INF
	var p:=inv*(world-origin)
	var y:=local_top(p.x,p.z,p.y+margin/sy)
	return origin.y+sy*y

