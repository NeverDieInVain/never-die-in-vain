extends RefCounted

# F-14 only. Starboard shoulder frame in metres, port reflected about X.
# Both the native launcher and the optional standalone pod use this same rigid fit.
const CENTER:=Vector3(3.45,2.19,-.6679)
const SEAT:=Vector3(2.45,1.55,0)
const ROLL:=-28.0
const FRAME_PREFIX:=84
static var _seat:ArrayMesh
static var _frames:={}

static func seat(side:float)->Transform3D:
	var b:=Basis.from_scale(Vector3(side,1,1))
	return Transform3D(b,b*SEAT)

static func cell(side:float)->Transform3D:
	return Transform3D(Basis(Vector3.BACK,deg_to_rad(side*ROLL)),CENTER*Vector3(side,1,1))

static func mesh(pods)->ArrayMesh:
	if _seat:return _seat
	var rows:Array=pods._asset("f14_cradle")
	if rows.size()!=3:return null
	var result:=ArrayMesh.new()
	for part in rows:
		var role:=str(part[2])
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color.from_string({"armor":"aca9a4","trim":"676769","frame":"323439"}[role],Color.GRAY)
		mat.metallic=.24 if role=="armor" else .48
		mat.roughness=.49
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part[0].surface_get_arrays(0))
		var idx:=result.get_surface_count()-1
		result.surface_set_name(idx,"f14_"+role)
		result.surface_set_material(idx,mat)
	_seat=result
	return _seat

# In the 0.7.13 export the pedestal is the first solid island, 28 triangles.
# Match its bounds before cutting. The other 760 triangles retain their winding.
# Never write back to the native resource, which is shared with other airframes.
static func frame(src:Mesh,key:int,offset:Vector3)->ArrayMesh:
	if _frames.has(key):return _frames[key]
	if not src is ArrayMesh or src.get_surface_count()!=1:return null
	var a:=src.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	if v.size()!=2364 or n.size()!=2364 or a[Mesh.ARRAY_INDEX]!=null:return null
	var lo:=Vector3.INF
	var hi:=-Vector3.INF
	for j in FRAME_PREFIX:
		var p:=v[j]*7.55 if key==0 else v[j]-offset
		if key<0:p.x=-p.x
		lo=lo.min(p)
		hi=hi.max(p)
	if lo.distance_to(Vector3(-1.286,-1.147,-.405))>.003 or hi.distance_to(Vector3(.304,.334,1.284))>.003:return null
	a[Mesh.ARRAY_VERTEX]=v.slice(FRAME_PREFIX)
	a[Mesh.ARRAY_NORMAL]=n.slice(FRAME_PREFIX)
	if a[Mesh.ARRAY_TANGENT]!=null:a[Mesh.ARRAY_TANGENT]=a[Mesh.ARRAY_TANGENT].slice(4*FRAME_PREFIX)
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	m.surface_set_material(0,src.surface_get_material(0))
	_frames[key]=m
	return m

static func fit(rack:Node3D,saddle:MeshInstance3D,i:int,pods)->bool:
	var skin:=rack.get_node_or_null("phenix_frame") as MeshInstance3D
	if not skin or not skin.transform.is_equal_approx(Transform3D.IDENTITY):return false
	var side:=1 if i==1 else -1
	var origin:=Vector3(.453*side,1.71965,-.4379)
	var shell:=frame(skin.mesh,side,origin)
	if not shell:return false
	var base:=mesh(pods)
	if not base:return false
	var place:=cell(side)
	place.origin-=place.basis*origin
	skin.mesh=shell
	rack.transform=place
	saddle.mesh=base
	saddle.material_override=null
	saddle.transform=place.affine_inverse()*seat(side)
	return true
