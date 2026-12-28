extends SceneTree
## (debug) Dumps a zone's beach paint bin raw (RGBA8 N^2) for a quick look.
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var f := FileAccess.open_compressed(a[0], FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var b := f.get_buffer(f.get_length())
	var o := FileAccess.open(a[1], FileAccess.WRITE)
	o.store_buffer(b)
	print("dumped ", b.size())
	quit()
