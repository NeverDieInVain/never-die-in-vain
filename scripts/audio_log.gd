class_name AudioLog
## Tests: `--audiolog` prints every AudioStreamPlayer / 2D / 3D that's playing (its node path, stream,
## bus and level) at the hand-overs where a mission's sounds must be gone: the funeral starting (and
## a few seconds into it), the debrief coming up. Anything listed at "funeral start" is a leak (the
## funeral's own players haven't started yet).

static var on := "--audiolog" in OS.get_cmdline_user_args()


static func dump(tree: SceneTree, tag: String) -> void:
	if not on or tree == null:
		return
	var rows: Array = []
	_walk(tree.root, rows)
	var buses: Array = []
	for i in AudioServer.bus_count:
		buses.append("%s%s" % [AudioServer.get_bus_name(i), " (muted)" if AudioServer.is_bus_mute(i) else ""])
	LogBatch.out("AUDIOLOG %s: %d playing (buses: %s)" % [tag, rows.size(), ", ".join(buses)])
	for r in rows:
		LogBatch.out("AUDIOLOG   %s" % r)


## A bus is silent when it, or any bus it sends through, is muted.
static func _muted(bus: String) -> bool:
	var i := AudioServer.get_bus_index(bus)
	var guard := 0
	while i >= 0 and guard < 16:
		if AudioServer.is_bus_mute(i):
			return true
		if i == 0:
			return false
		i = AudioServer.get_bus_index(AudioServer.get_bus_send(i))
		guard += 1
	return false


static func _walk(n: Node, rows: Array) -> void:
	if (n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D) and n.playing:
		var st: AudioStream = n.stream
		var path := "(none)" if st == null else (st.resource_path if st.resource_path != "" else st.get_class())
		var owner_s := ""  # (whose it is: the nearest scripted node up the tree)
		var up: Node = n
		while up != null and owner_s == "":
			var sc = up.get_script()
			if sc != null and sc.resource_path != "":
				owner_s = sc.resource_path.get_file()
			up = up.get_parent()
		rows.append("%s %s  [%s]  stream=%s  bus=%s  %.1f dB" % ["SILENT " if _muted(String(n.bus)) else "AUDIBLE", n.get_path(), owner_s, path, n.bus, n.volume_db])
	for c in n.get_children():
		_walk(c, rows)
