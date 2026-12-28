extends RefCounted
# In 0.7.11 near_all returns counts, not a collection of bodies. Use the
# live spatial query plus a coarse group rejection for units still in a blob.
# Copy before calling any further spatial query or dealing damage.
static func collect(sw,point:Vector3,radius:float)->Array:
	var units:Array=sw.near(point,radius).duplicate()
	var r2:=radius*radius
	for group in sw.blobs:
		if group.get("asleep",false):continue
		var delta:Vector3=group.pos-point
		delta.y=0.
		var broad:=radius+float(group.er)+25.
		if delta.length_squared()>broad*broad:continue
		for c in group.creatures:
			if not c is Dictionary or c.is_empty() or sw.bdet(c) or not sw.balive(c):continue
			var here:Vector3=sw._where_c(c)
			var xz:=Vector2(point.x-here.x,point.z-here.z)
			if xz.length_squared()<=r2:units.append(c)
	return units

static func foot(sw,c:Dictionary)->Vector3:
	return sw.bpos(c) if sw.bdet(c) else sw._where_c(c)

