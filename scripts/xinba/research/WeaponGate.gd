extends RefCounted
## 0.7.10 owns the native equipment gates. Never override issued.
var host: Node
var registry
var unlocked:Dictionary = {}
var local_titles: Dictionary = {}
var rack_titles: Dictionary = {
	"none":["无","NONE","未挂载肩部导弹舱","Nothing on the shoulders"]
}
const RACK_NAMES:={"pod16":"92 式","mltms18":"MLTMS-18","r376m":"R-376M","aim54cpp":"AIM-54CPP","phenix":"不死鸟","xb_r77":"R-77","xb_bmpt54":"AIM-54CPP"}

func setup(owner_node: Node) -> void:
	host = owner_node
	registry = load("res://scripts/equipment.gd")
	_load_titles()
	_load_rack_titles()
	refresh_language()
	refresh()

# Only the pack's own bilingual hand weapon entries. Leave the stock catalogue,
# equipment IDs, models and all numeric or networking fields untouched.
func _load_titles() -> void:
	for id in host.account.gun_defs:
		var d:Dictionary=host.account.gun_defs[id]
		if d.get("native",true) or d.get("pod",false) or not host.account.gun_installed.has(id):continue
		var spec:Dictionary=registry.gun(id)
		if spec.is_empty() or spec.get("builtin",false) or not " / " in str(spec.get("name","")):continue
		var info:=str(spec.get("about",""))
		local_titles[id]=[str(d.zh),str(d.en),_description(info,false),_description(info,true)]

func _load_rack_titles()->void:
	for id in RACK_NAMES:
		var spec:Dictionary=registry.rack(id)
		if spec.is_empty() or not spec.get("pj") or not str(spec.get("model","")).begins_with("res://xinba/mod_assets/ndiv_racks/"):continue
		var count:=int(spec.missiles)
		var label:="%s ×%d" % [RACK_NAMES[id],count]
		var detail:="每侧 %d 发｜射程 %d 米｜弹速 %d 米/秒" % [count,spec.pj.lock_range,spec.pj.speed]
		rack_titles[id]=[label,str(spec.name),detail,str(spec.about)]

func _description(info:String,en:bool)->String:
	# Split bilingual phrases, not the numeric "36 / 120 mm" calibre pair.
	var fields:=info.split(" · ")
	for j in fields.size():
		var pair:=fields[j].split(" / ",true,1)
		if pair.size()==2 and not pair[0].is_valid_int():
			fields[j]=pair[int(en)]
			if en and pair[0].begins_with("F8 "):fields[j]="F8 "+fields[j]
		elif not en and fields[j]=="50% speed":
			fields[j]="移速 50%"
	return " · ".join(fields)

func refresh_language()->Dictionary:
	var changes:={}
	var index:=int(host.account.data.en)
	for id in rack_titles:
		if id=="none":continue
		var rack:Dictionary=registry.rack(id)
		if rack.is_empty():continue
		rack.name=rack_titles[id][index]
		rack.about=rack_titles[id][index+2]
	for id in local_titles:
		var spec:Dictionary=registry.gun(id)
		if spec.is_empty():continue
		var text:Array=local_titles[id]
		for j in 2:
			var field:String=["name","about"][j]
			var old:=str(spec.get(field,""))
			var translated:String=text[index+j*2]
			if old.is_empty() or old==translated:continue
			spec[field]=translated
			changes[old]=translated
	return changes

func refresh() -> void:
	if not is_instance_valid(host) or not host.account or not registry: return
	var now:Dictionary = host.account.data.get("weapons",{})
	if now != unlocked:
		unlocked=now.duplicate()
		for ref in host.editors:
			var editor = ref.get_ref()
			if is_instance_valid(editor) and editor.is_inside_tree() and editor.has_method("refresh"):
				editor.call_deferred("refresh")
