extends Node
## Xinba | Sonic Boom for NDIV. Cosmetic only. No edits to player, Net or damage.
const LIMIT := 340.0
const COOLDOWN := 3000
const DURATION := 0.35
const TAG := 0x31425358 # XSB1
const FOLDER := "NDIV_SonicBoom"
var _base: String
var _host_api: Node
var _game: Node
var _stage: Node
var _actor_id := 0
var _below := false
var _last := {}
var _serial := 0
var _seen := {}
var _active: Array[Dictionary] = []
var _sounds: Array[Node] = []
var _mesh: ArrayMesh
var _noise: NoiseTexture2D
var _shader: Dictionary = {}
var _wav: AudioStreamWAV
var _pan_bank: Dictionary = {}
var _trace := false
var _enabled := false

func _ready() -> void:
    set_physics_process(false)
    set_process(false)
    _base = "res://xinba".path_join(FOLDER)
    var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
    _trace = "--sonic-log" in args
    _host_api = get_node_or_null("/root/Net")
    _game = get_node_or_null("/root/Game")
    if _game == null or _host_api == null:
        push_warning("SONIC missing NDIV runtime")
        return
    for name_id in ["vapor","pressure","canopy"]:
        _shader[name_id] = load("res://scripts/xinba/sonic/"+name_id+".gdshader")
    _wav = AudioStreamWAV.load_from_file(_base.path_join("break.wav"))
    if not _wav or _wav.stereo or _wav.format!=AudioStreamWAV.FORMAT_16_BITS:
        push_warning("SONIC needs the bundled mono PCM16 sound")
        return
    _prepare()
    process_physics_priority = 900
    process_priority = 900
    if multiplayer is SceneMultiplayer:
        (multiplayer as SceneMultiplayer).peer_packet.connect(_receive)
    _enabled = true
    set_physics_process(true)
    print("SONIC 1.0 | 340 m/s | 3000 ms | ready | break.wav SHA256 ",FileAccess.get_sha256(_base.path_join("break.wav")))

func _prepare() -> void:
    # NDIV draws its world in a separate viewport. There can be no active
    # 3D listener in it. Precompute stereo bearings for the normal SFX mix.
    _pan_bank[0]=_wav
    var mono:=_wav.data
    for pan in [-2,-1,1,2]:
        var stereo:=PackedByteArray()
        stereo.resize(mono.size()*2)
        var left:=sqrt(1.-.39*pan)*.73
        var right:=sqrt(1.+.39*pan)*.73
        for i in range(0,mono.size(),2):
            var sample:=mono.decode_s16(i)
            stereo.encode_s16(i*2,roundi(sample*left))
            stereo.encode_s16(i*2+2,roundi(sample*right))
        var stream:=AudioStreamWAV.new()
        stream.format=AudioStreamWAV.FORMAT_16_BITS
        stream.mix_rate=_wav.mix_rate
        stream.stereo=true
        stream.data=stereo
        _pan_bank[pan]=stream
    var f := FastNoiseLite.new()
    f.seed = 7791
    f.frequency = .021
    f.fractal_octaves = 5
    f.fractal_gain = .56
    _noise = NoiseTexture2D.new()
    _noise.width = 256
    _noise.height = 256
    _noise.seamless = true
    _noise.seamless_blend_skirt = .22
    _noise.noise = f
    var vertices := PackedVector3Array()
    var uv := PackedVector2Array()
    var faces := PackedInt32Array()
    const N := 80
    const M := 16
    for j in range(M+1):
        for i in range(N+1):
            var a := TAU*i/N
            vertices.push_back(Vector3(cos(a),sin(a),0.0))
            uv.push_back(Vector2(float(i)/N,float(j)/M))
            if j<M and i<N:
                var k := j*(N+1)+i
                faces.append_array(PackedInt32Array([k,k+1,k+N+1,k+1,k+N+2,k+N+1]))
    var ar := []
    ar.resize(Mesh.ARRAY_MAX)
    ar[Mesh.ARRAY_VERTEX]=vertices
    ar[Mesh.ARRAY_TEX_UV]=uv
    ar[Mesh.ARRAY_INDEX]=faces
    _mesh=ArrayMesh.new()
    _mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,ar)
    _mesh.custom_aabb=AABB(Vector3(-38,-38,-15),Vector3(76,76,50))

func _clear() -> void:
    for item in _active:
        _dispose(item)
    _active.clear()
    for sound in _sounds:
        if is_instance_valid(sound):sound.queue_free()
    _sounds.clear()
    _last.clear()
    _seen.clear()
    _below=false
    _actor_id=0
    set_process(false)

func _physics_process(_delta: float) -> void:
    var level := get_tree().current_scene
    if not is_instance_valid(level) or not level.has_method("my_tsf"):
        if _actor_id!=0 or not _last.is_empty():_clear()
        _stage=null
        return
    if _stage!=level:
        _clear()
        _stage=level
    var pilot = level.get("player")
    if not is_instance_valid(pilot) or not pilot.alive or pilot.get("phase")!="mech":
        _actor_id=0
        _below=false
        return
    var vel: Vector3 = pilot.vel
    if not vel.is_finite():
        _below=false
        return
    var speed := vel.length()
    var crossing: bool = _actor_id==pilot.get_instance_id() and _below and speed>=LIMIT
    _actor_id=pilot.get_instance_id()
    # Always update the edge, including when the cooldown rejects it.
    _below=speed<LIMIT
    if not crossing:return
    var online: bool=_host_api.call("online")
    var slot := int(_host_api.get("my_slot")) if online else 0
    var dir := vel.normalized()
    if not _accept(slot,dir,true):return
    if online and _host_api.get("sortie_group").has(slot):
        _serial=(_serial+1)&0x7fffffff
        var packet:=PackedByteArray()
        packet.resize(24)
        packet.encode_u32(0,TAG)
        packet.encode_u32(4,slot)
        packet.encode_u32(8,_serial)
        packet.encode_float(12,dir.x)
        packet.encode_float(16,dir.y)
        packet.encode_float(20,dir.z)
        if _host_api.call("is_host"):_relay(packet,slot)
        else:_send(packet,1)

# Unhandled SceneMultiplayer raw packets do not require RPC methods on stock clients.
func _send(packet: PackedByteArray,id: int) -> void:
    var api:=multiplayer as SceneMultiplayer
    if api==null or not api.has_multiplayer_peer() or not api.get_peers().has(id):return
    var error:=api.send_bytes(packet,id,MultiplayerPeer.TRANSFER_MODE_RELIABLE,0)
    if _trace:print("SONIC send ",id," result ",error)

func _relay(packet: PackedByteArray,slot: int) -> void:
    var roster: Dictionary=_host_api.get("roster")
    for other in _host_api.get("sortie_group"):
        if other==slot or other==_host_api.get("my_slot") or not roster.has(other):continue
        var id:=int(roster[other].get("peer",0))
        if id>1:_send(packet,id)

func _receive(sender: int, packet: PackedByteArray) -> void:
    if packet.size()!=24 or packet.decode_u32(0)!=TAG:return
    if not _enabled or not is_instance_valid(_stage) or _stage!=get_tree().current_scene:return
    if not _host_api.call("online"):return
    var host: bool=_host_api.call("is_host")
    var slot:=packet.decode_u32(4)
    if slot<1 or slot>8 or slot==_host_api.get("my_slot") or not _host_api.get("sortie_group").has(slot):return
    if host:
        if sender<=1 or _host_api.call("slot_of_peer",sender)!=slot:return
    elif sender!=1:return
    var serial:=packet.decode_u32(8)
    if serial<=int(_seen.get(slot,-1)):return
    var dir:=Vector3(packet.decode_float(12),packet.decode_float(16),packet.decode_float(20))
    if not dir.is_finite() or absf(dir.length_squared()-1.)>.01:return
    _seen[slot]=serial
    if _accept(slot,dir,false) and host:_relay(packet,slot)

func _accept(slot:int,dir:Vector3,own:bool)->bool:
    var now:=Time.get_ticks_msec()
    if now-int(_last.get(slot,-COOLDOWN))<COOLDOWN:
        if _trace:print("SONIC blocked ",slot," ",now)
        return false
    var model:Node3D
    if own:
        model=_stage.get("player_model") as Node3D
    else:
        var remote = _stage.get("remotes").get(slot)
        if not is_instance_valid(remote) or not remote.alive:return false
        model=remote.model as Node3D
    var world:=_game.get("world_root") as Node3D
    if not is_instance_valid(world) or not is_instance_valid(model) or not model.is_inside_tree():return false
    _last[slot]=now
    _burst(world,model,dir,own,slot)
    if _trace:print("SONIC emit ",slot," ",now," own=",own," pos=",model.global_position," dir=",dir)
    return true

func _material(key:String,order:int)->ShaderMaterial:
    var mat:=ShaderMaterial.new()
    mat.shader=_shader[key]
    if key!="pressure":mat.set_shader_parameter("turbulence",_noise)
    mat.render_priority=order
    return mat

func _burst(world:Node3D,model:Node3D,dir:Vector3,own:bool,slot:int)->void:
    var root:=Node3D.new()
    root.name="SonicVapor"+str(slot)
    world.add_child(root)
    var up:=Vector3.UP if absf(dir.y)<.98 else Vector3.RIGHT
    root.global_transform=Transform3D(Basis.looking_at(dir,up),model.global_position+Vector3.UP*8.0)
    var mats:Array[ShaderMaterial]=[]
    for j in range(3):
        var mat:=_material("pressure" if j==0 else "vapor",j+2)
        if j>0:mat.set_shader_parameter("layer",float(j-1))
        var skin:=MeshInstance3D.new()
        skin.mesh=_mesh
        skin.material_override=mat
        skin.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(skin)
        mats.append(mat)
    var rim:CanvasLayer
    if own and not model.is_visible_in_tree():
        rim=CanvasLayer.new()
        rim.layer=0
        _stage.add_child(rim)
        var quad:=ColorRect.new()
        quad.mouse_filter=Control.MOUSE_FILTER_IGNORE
        quad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
        var canopy:=_material("canopy",0)
        quad.material=canopy
        rim.add_child(quad)
        mats.append(canopy)
    _active.append({"root":root,"model":model,"rim":rim,"mats":mats,"age":0.0,"slot":slot})
    set_process(true)
    _play(world,model,own,slot)

func _play(world:Node3D,model:Node3D,own:bool,slot:int)->void:
    var sound:=AudioStreamPlayer.new()
    var pan:=0
    var gain:=0.0
    if not own:
        var listener:=_stage.get("player_model") as Node3D
        var camera:=world.get_viewport().get_camera_3d()
        var right:=camera.global_basis.x if is_instance_valid(camera) else Vector3.RIGHT
        var origin:=listener.global_position if is_instance_valid(listener) else world.global_position
        var relative:=model.global_position-origin
        pan=clampi(roundi(right.dot(relative.normalized())*2.),-2,2)
        gain=-2.0+linear_to_db(135.0/maxf(135.0,relative.length()))
    sound.name="SonicCrack"+str(slot)
    sound.stream=_pan_bank[pan]
    sound.volume_db=gain
    if _trace:print("SONIC mix slot ",slot," pan ",pan," db ",gain)
    sound.bus=&"SFX" if AudioServer.get_bus_index(&"SFX")>=0 else &"Master"
    _stage.add_child(sound)
    _sounds.append(sound)
    sound.finished.connect(_stop.bind(sound),CONNECT_ONE_SHOT)
    sound.play()

func _stop(sound:Node)->void:
    _sounds.erase(sound)
    sound.queue_free()

func _dispose(item:Dictionary)->void:
    if is_instance_valid(item.root):item.root.queue_free()
    if is_instance_valid(item.rim):item.rim.queue_free()

func _process(dt:float)->void:
    for i in range(_active.size()-1,-1,-1):
        var item:=_active[i]
        item.age+=minf(dt,.07)
        if item.age>=DURATION or not is_instance_valid(item.root) or not is_instance_valid(item.model) or not item.model.is_inside_tree():
            _dispose(item)
            _active.remove_at(i)
            continue
        item.root.global_position=item.model.global_position+Vector3.UP*8.0
        for mat in item.mats:mat.set_shader_parameter("age",item.age/DURATION)
    if _active.is_empty():set_process(false)
