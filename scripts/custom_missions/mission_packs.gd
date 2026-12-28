extends RefCounted
## Mounted packs are read through Godot after Mods has scanned and loaded them.
## The mod ID is a namespace, so two packs can both have a "defence.json".
const ROOT = "res://data/custom_missions/"
const Reader = preload("res://scripts/custom_missions/plan.gd")
const SAFE = "abcdefghijklmnopqrstuvwxyz0123456789_-"


static func entries():
	var files = {}
	for mod in Mods.active:
		var folder = ROOT+mod.id
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file in DirAccess.get_files_at(folder):
			if file.get_extension().to_lower() not in ["json","ndiv"]:
				continue
			var path = folder.path_join(file)
			files[path] = {"id":mod.id, "name":mod.name, "file":file}
	return files


static func slug(text):
	var key = ""
	for ch in text.to_lower():
		if ch in SAFE:
			key += ch
		elif key and not key.ends_with("_"):
			key += "_"
	key = key.left(40).trim_suffix("_")
	return key if valid_key(key) else "mission"


static func valid_key(key):
	if key.is_empty() or key.length()>64 or not key.is_valid_filename():
		return false
	for ch in key:
		if ch not in SAFE:
			return false
	return key not in ["con","prn","aux","nul"] and not (key.length()==4 and key.left(3) in ["com","lpt"] and key[3].is_valid_int())


static func encoded(plan):
	var result = JSON.stringify(plan,"\t",false)+"\n"
	if result.to_utf8_buffer().size()>Reader.MAX_BYTES:
		result = JSON.stringify(plan,"",false)
	return result


static func valid_pack(id,key):
	return valid_key(id) and valid_key(key) and id.length()<=40 and not id.begins_with("_") and not id.ends_with("_")


# A revision can sit alongside the original, even for titles that yield the same slug.
static func export_zip(plan,folder):
	var key = slug(plan.title)
	var id = "mission_"+key.left(21)+"_"+JSON.stringify(plan).sha256_text().left(10)
	var base = folder.path_join("NDIV - "+plan.title.strip_edges().validate_filename().left(60).strip_edges())
	var path = base+".zip"
	var n = 2
	while _occupied(path):
		path = "%s (%d).zip" % [base,n]
		n+=1
	return package(plan,id,key,path)


static func _occupied(path):
	var dir = DirAccess.open(path.get_base_dir())
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path) or (dir and dir.is_link(path))


# The builder and desktop agents use exactly the same two data files. Never
# package the contents of a local mod folder, drafts, settings or credentials.
static func package(plan,id,key,path,author=""):
	if not valid_pack(id,key):
		return {"error":"Use a lowercase mod ID of 1 to 40 letters, digits, hyphens or internal underscores and a valid mission key."}
	if not path.is_absolute_path() or path.get_extension().to_lower()!="zip" or _occupied(path):
		return {"error":"Supply a new absolute .zip output path."}
	var text = encoded(plan)
	var reader = Reader.new()
	if not reader.read_text(text):
		return {"error":reader.error}
	var version = ".".join(Mods.game_version().get_slice("-",0).split(".").slice(0,2))
	var manifest = {"id":id,"name":plan.title,"author":author.left(80),"version":"1.0","game_version":version}
	var resource = "data/custom_missions/"+id+"/"+key+".json"
	var content = {"mod.json":JSON.stringify(manifest), resource:text}
	var tmp = path+"."+Crypto.new().generate_random_bytes(8).hex_encode()+".tmp"
	var zip = ZIPPacker.new()
	if zip.open(tmp)!=OK:
		return {"error":"Cannot write ZIP in "+path.get_base_dir()}
	var ok = true
	for file in content:
		if zip.start_file(file)!=OK or zip.write_file(content[file].to_utf8_buffer())!=OK or zip.close_file()!=OK:
			ok = false
			break
	if zip.close()!=OK or not ok or not _verify_zip(tmp,content):
		DirAccess.remove_absolute(tmp)
		return {"error":"Could not write and verify the ZIP. Check free space and try again."}
	if _occupied(path) or DirAccess.rename_absolute(tmp,path)!=OK:
		DirAccess.remove_absolute(tmp)
		return {"error":"Could not save the ZIP. Choose an unused filename in a writable folder."}
	return {"id":id,"path":path}


static func _verify_zip(path,content):
	if not Mods.read_manifest(path).ok:
		return false
	var zip = ZIPReader.new()
	if zip.open(path)!=OK:
		return false
	for file in content:
		if zip.read_file(file)!=content[file].to_utf8_buffer():
			zip.close()
			return false
	zip.close()
	return true


static func save(plan,id,key="",replace=false,new_name="",author=""):
	var text = encoded(plan)
	var reader = Reader.new()
	if not reader.read_text(text):
		return {"error":reader.error}
	if key!="" and not valid_key(key):
		return {"error":"Choose a short lowercase file ID using letters, numbers, underscores or hyphens."}
	Mods.refresh()
	if new_name!="":
		var created = Mods.create_mod(new_name,author)
		if created.has("error"):
			return created
		id = created.id
	var mod = Mods.find_mod(id)
	if not valid_key(id) or not mod.get("ok",false) or not mod.get("folder",false):
		return {"error":"Choose a compatible folder mod. ZIPs are read-only."}
	var base = ROOT+id+"/"
	var folder = mod.file.path_join(base.trim_prefix("res://"))
	var dir = DirAccess.open(Mods.dir)
	if not dir or dir.is_link(mod.file):
		return {"error":"Choose a local folder mod."}
	for part in ["data","data/custom_missions","data/custom_missions/"+id,"CHANGELOG.txt"]:
		if dir.is_link(mod.file.path_join(part)):
			return {"error":"A linked path cannot be used for a mission pack."}
	var name = key if key else slug(plan.title)
	var file = name+".json"
	var n = 2
	while FileAccess.file_exists(folder.path_join(file)):
		if key:
			if not replace:
				return {"error":"Mission already installed. Use a fresh file ID or explicitly replace this mission."}
			break
		file = name+"_"+str(n)+".json"
		n+=1
	var path = folder.path_join(file)
	if dir.is_link(path):
		return {"error":"Cannot save over a link."}
	var issue = Mods.write_file(id,base+file,text,"Mission "+file)
	if issue or not FileAccess.file_exists(path) or FileAccess.get_file_as_string(path)!=text:
		return {"error":issue if issue else "Couldn't verify the saved mission."}
	return {"id":id,"name":mod.name,"file":file,"path":path,"resource":base+file}
