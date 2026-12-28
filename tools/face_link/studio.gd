extends Control

const Feed = preload("res://scripts/pilot_comms/feed.gd")
const Calls = preload("res://tools/face_link/calls.gd")
const INK := Color("d9eef5")
const TEAL := Color("56ebd7")
const DIM := Color("87a8be")
const PANEL := Color("112334")
var bank = Calls.new()
var feeds := []
var player := AudioStreamPlayer.new()
var t := 0.
var line := -1
var mood := -1
var mouth := -1
var delay := .45
var controls := []
var status := []
var subtitle: Label
var pause_btn: Button
var paused := false


func _ready():
	print("LINK audio ",AudioServer.get_driver_name()," master dB ",AudioServer.get_bus_volume_db(0)," muted ",AudioServer.is_bus_mute(0))
	get_window().title = "NDIV   /   Pilot comms"
	get_window().content_scale_size = Vector2i(1280,720)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	_box(0,0,1280,720,Color("08121f"))
	_text(32,21,"HOTARU     /     PILOT COMMS",22,INK)
	_text(1025,27,"AUDIO SYNC     /     02",14,TEAL)
	_box(32,69,1216,1,Color("264459"))
	for i in 2:
		var vp = Feed.new()
		add_child(vp)
		vp.setup(Vector2i(512, 512))
		var face = Feed.Face.new()
		face.prepare(i, {}, load("res://assets/pilots/set4/" + Feed.Face.MODELS[i] + ".glb"))
		face.finish({})
		vp.use(face)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		feeds.append(vp)
		var x := 32+i*461
		_box(x,94,444,508,PANEL)
		var view := TextureRect.new()
		add_child(view)
		view.texture = vp.get_texture()
		view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		view.size = Vector2(444,444)
		view.position = Vector2(x,94)
		view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_box(x,538,444,2,Color("386175"))
		_text(x+17,555,["01","07"][i]+"    "+Calls.NAMES[i],17,INK)
		status.append(_text(x+225,558,"",14,DIM))
	_text(968,93,"EXPRESSION",14,DIM)
	for i in 6:
		_button(968+142*(i%2),124+49*floori(i/2.),134,Feed.LABELS[i],func(): mood = i; mouth = Feed.MOODS[i][2],0,i)
	_text(968,293,"MOUTH",14,DIM)
	for i in Feed.MOUTHS.size():
		_button(968+96*(i%3),323+48*floori(i/3.),88,Feed.MOUTHS[i],func(): mouth = i,1,i)
	_button(1160,536,88,"Blink",_blink)
	_button(968,536,184,"Auto performance",_reset,2,0)
	_text(968,586,"B   Blink      R   Auto      Space   Pause",14,DIM)
	_box(32,627,1216,1,Color("264459"))
	subtitle = _text(32,653,"",18,INK)
	pause_btn = _button(968,646,134,"Pause",_pause)
	_button(1110,646,134,"Next call",_next)
	add_child(player)
	player.volume_db = -5.

func _text(x,y,s,px,c) -> Label:
	var label := Label.new()
	label.position = Vector2(x,y)
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",c)
	label.text = s
	add_child(label)
	return label

func _box(x,y,w,h,c):
	var box := ColorRect.new()
	box.color = c
	box.position = Vector2(x,y)
	box.size = Vector2(w,h)
	add_child(box)

func _button(x,y,w,s,cb,kind=-1,id=-1) -> Button:
	var b := Button.new()
	b.position = Vector2(x,y)
	b.size = Vector2(w,40)
	b.text = s
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",15)
	for state in ["normal","pressed","hover","hover_pressed"]:
		var bg := StyleBoxFlat.new()
		bg.bg_color = {"normal":PANEL,"hover":Color("254052"),"pressed":Color("15565c"),"hover_pressed":Color("176668")}[state]
		bg.set_corner_radius_all(4)
		b.add_theme_stylebox_override(state,bg)
	b.pressed.connect(cb)
	add_child(b)
	if kind>=0:
		b.toggle_mode = true
		controls.append([b,kind,id])
	return b

func _blink():
	for feed in feeds: feed.blink_at = t-.045

func _reset():
	mood = -1
	mouth = -1

func _pause():
	paused = not paused
	player.stream_paused = paused
	pause_btn.text = "Resume" if paused else "Pause"

func _next():
	line = (line+1)%Calls.IDS.size()
	paused = false
	player.stream = bank.streams[line]
	player.play()
	pause_btn.text = "Pause"
	delay = .52
	subtitle.text = Calls.NAMES[line%2]+"     /     "+bank.lines[Calls.IDS[line]]["en"]

func _unhandled_key_input(event):
	if not event.pressed or event.echo: return
	match event.keycode:
		KEY_SPACE: _pause()
		KEY_B: _blink()
		KEY_R: _reset()
		KEY_RIGHT: _next()
		KEY_ESCAPE: get_tree().quit()

func _process(dt):
	if not paused:
		t+=dt
		if not player.playing:
			delay-=dt
			if delay<=0.:
				if line==Calls.IDS.size()-1 and "--one-pass" in OS.get_cmdline_user_args():
					get_tree().quit()
					return
				_next()
	var active := line if player.playing or paused else -1
	bank.drive(feeds,t,active,player,mood,mouth)
	for item in controls:
		item[0].set_pressed_no_signal([mood,mouth,0 if mood<0 and mouth<0 else -1][item[1]]==item[2])
	for i in 2:
		var f = feeds[i]
		status[i].text = ("LIVE    " if active>=0 and active%2==i else "")+Feed.LABELS[f.mood]+"   /   "+("Blink" if f.eye==2 else (Feed.MOUTHS[f.pose] if mouth>=0 else ("Voice" if f._motion.x>.07 else "Rest")))
		status[i].modulate = TEAL if active>=0 and active%2==i else Color.WHITE

func _exit_tree():
	bank.speech.clear()
	player.stop()
	Feed.Face.Atlas.sheet = null
