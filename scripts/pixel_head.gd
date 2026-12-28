class_name PixelHead
extends BoneAttachment3D
## THE PIXEL HEAD on a rigged Meshy body (the Developer 2026-10-28, docs/art/pilots/pixelhead_test/): a Sunburst pixel-art
## head drawn in five views (front, 3/4 front, side, 3/4 back, back; the turned ones facing screen LEFT), shown as a
## Y-billboard riding the Head bone. Each frame picks the view by the camera's angle round the head's own facing and
## mirrors it when the camera is on her right. The body's neck skin is cut away (pixelhead_test_render.py --cut-skin):
## the drawn neck runs down into the collar, which hides its bottom.

const VIEWS := ["front", "q_front", "side", "q_back", "back"]
const ANCHOR := Vector2(35.5, 94.0)  # the drawn neck's bottom centre in every frame (pixels)

var _spr: Sprite3D
var _tex: Array[Texture2D] = []
var _rest_inv: Basis
var _bone := -1


## dir: the five frames (head_<view>.png); px: metres per pixel in the skeleton's space; neck: the anchor's place in
## the skeleton's space (the rig's frame, before the pilot's own scale).
func setup(sk: Skeleton3D, dir: String, px: float, neck: Vector3) -> void:
	bone_name = "Head"
	sk.add_child(self)
	_bone = sk.find_bone("Head")
	var rest := sk.get_bone_global_rest(_bone)
	_rest_inv = rest.basis.inverse()
	for v in VIEWS:
		_tex.append(load("%s/head_%s.png" % [dir, v]))
	_spr = Sprite3D.new()
	_spr.texture = _tex[0]
	_spr.pixel_size = px
	_spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_spr.shaded = false
	_spr.modulate = Color(0.9, 0.88, 0.86)  # (unlit pixel art beside the lit suit: a touch under full bright)
	var sz := _tex[0].get_size()
	_spr.offset = Vector2(sz.x * 0.5 - ANCHOR.x, ANCHOR.y - sz.y * 0.5)  # (the anchor on the node's origin)
	# the node sits on the bone; the sprite at the neck point, in the bone's rest frame
	_spr.position = rest.affine_inverse() * neck
	add_child(_spr)


func _process(_d: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _spr == null:
		return
	var sk := get_parent() as Skeleton3D
	# the head's facing now: its rest facing (+Z, the model faces +Z) turned as the bone has turned from its rest
	var turn := sk.get_bone_global_pose(_bone).basis * _rest_inv
	var fwd := (sk.global_basis * (turn * Vector3.BACK)).slide(Vector3.UP).normalized()
	var to_cam := cam.global_basis.z.slide(Vector3.UP).normalized()  # (orthographic: towards the camera)
	var a := rad_to_deg(fwd.angle_to(to_cam))
	var i := clampi(int((a + 22.5) / 45.0), 0, 4)
	_spr.texture = _tex[i]
	var left := Vector3.UP.cross(fwd)
	_spr.flip_h = to_cam.dot(left) < 0.0
	_spr.offset.x = (-1.0 if _spr.flip_h else 1.0) * absf(_spr.offset.x)
