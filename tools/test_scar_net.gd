extends SceneTree
## THE SCARS FOR EVERYONE: Net's EV_SCAR packed and read back (no network): a client's hit as the host reads it
## (the slot taken from the sender, relayed on), and the host's as a client reads it (its own slot's ignored).
## godot --headless --path . -s tools/test_scar_net.gd


var _f := 0


func _process(_dt: float) -> bool:
	_f += 1
	if _f == 3:
		_run()
	return false


func _run() -> void:
	var net = root.get_node_or_null("Net")
	if net == null:
		net = load("res://scripts/net.gd").new()
		root.add_child(net)
	var got: Array = []
	net.scar.connect(func(o, id, k, rel, v, dmg): got.append([o, id, k, rel, v, dmg]))
	var ok := true
	# a client (slot 2) sends a heavy hit and a blast to the host
	net.role = "client"
	net.my_slot = 2
	net._evq = {}
	net._scar_out(2, 4711, 0, Vector3(3.3, -12.6, 7.05), Vector3(0, 0, -1), 42.5)
	net._scar_out(2, 4711, 2, Vector3(-1, 2, 3), Vector3(18, 0, 0), 300.0)
	var data: PackedByteArray = (net._evq[1] as StreamPeerBuffer).data_array
	print("client batch %d bytes (header 5)" % data.size())
	# the client reads the host's relay of slot 3's hit: shown; and of its own: not
	net._evq = {}
	net.role = "host"
	net.my_slot = 1
	net._scar_out(3, 99, 1, Vector3(1, 1, 1), Vector3(1, 0, 0), 12.0)
	net._scar_out(2, 99, 1, Vector3(1, 1, 1), Vector3(1, 0, 0), 12.0)
	var relay: PackedByteArray = (net._evq[0] as StreamPeerBuffer).data_array
	net.role = "client"
	net.my_slot = 2
	got.clear()
	net._apply_events(relay, 1)
	print("client got ", got)
	ok = ok and got.size() == 1 and got[0][0] == 3 and got[0][1] == 99 and got[0][2] == 1 and absf(got[0][5] - 12.0) < 0.01
	var r: Vector3 = got[0][3] if got.size() > 0 else Vector3.ZERO
	ok = ok and r.distance_to(Vector3(1, 1, 1)) < 0.11
	# decode the client's own batch as plain numbers (the host side needs a roster: checked by hand here)
	var b := StreamPeerBuffer.new()
	b.data_array = data
	b.get_u32()
	b.get_u8()
	var first := []
	if b.get_u8() == net.EV_SCAR:
		first = [b.get_u8(), b.get_u32(), b.get_u8(), Vector3(b.get_16(), b.get_16(), b.get_16()) / 8.0, Vector3(b.get_8(), b.get_8(), b.get_8()) / 127.0, b.get_u16() / 10.0]
	print("client's first event ", first)
	ok = ok and first.size() == 6 and first[1] == 4711 and (first[3] as Vector3).distance_to(Vector3(3.3, -12.6, 7.05)) < 0.11 and absf(first[5] - 42.5) < 0.01
	net.role = ""
	print("SCARNET %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)
