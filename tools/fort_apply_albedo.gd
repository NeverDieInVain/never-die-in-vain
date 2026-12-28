extends SceneTree
## tools/fort_retexture.py's atlas into the game: assets/beta/vat/fort_albedo.res, mipmapped and block-compressed.
## godot --headless --script res://tools/fort_apply_albedo.gd -- <atlas.png> [kind]
## (kind grappler: tools/grappler_retexture.py's atlas, its alpha the wetness kept: assets/beta/vat/grappler_albedo.res)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var kind: String = args[1] if args.size() > 1 else "fort"
	var img := Image.load_from_file(args[0])
	img.convert(Image.FORMAT_RGBA8 if kind == "grappler" else Image.FORMAT_RGB8)
	img.generate_mipmaps()
	var e := img.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
	var s := ResourceSaver.save(ImageTexture.create_from_image(img), "res://assets/beta/vat/%s_albedo.res" % kind)
	print("FORTALBEDO %dx%d %s compress %d save %d" % [img.get_width(), img.get_height(), img.get_format(), e, s])
	quit()
