class_name BuildCache
## THE BUILD CACHE (perf: the mission's load): the deterministic builds a mission load repeats (GROUND
## DETAIL's placement, FARM FIELDS' land use and farm items) kept on disk as compact binary, so a later
## load of the same ground reads them back instead of building them again.
##
## ONLY WHAT WOULD HAVE BEEN COMPUTED: an entry is the builder's own output for one exact set of inputs.
## Its key is a hash of every input the builder reads (the terrain's heights and map, the landmarks'
## raster, the props' boxes, the front, the zone data, the settings that change it...: the builder hands
## them over, digest()) and of its code: the builder's own CODE constant (bump it when its output
## changes), the game's and the engine's versions, and the text of every script the build runs through (a
## dev run; an export: its build tag). So a host and its clients (each with its own cache, or none) always end up with the same
## world: an entry is never "close enough", it's the same bytes or it's a miss.
##
## FORMAT: user://build_cache/<kind>_<key>.bin = MAGIC, FORMAT, the key, the payload's length and its
## md5, then the payload: var_to_bytes(Dictionary of packed arrays), zstd-compressed. Anything that
## doesn't check out (a short file, a bad md5, another format, a key that isn't this one) is a miss:
## the builder builds and the entry is written again. Written to a temporary name and renamed, so a
## crash mid-write leaves no half entry.
##
## SIZE: at most MAX_BYTES on disk; past that the oldest entries (by their file time: a hit touches
## nothing, so it's the least recently WRITTEN) are deleted after a write.
##
## TESTS never touch the player's cache: any user argument (Crash.testing) puts it in the run's own
## test folder (user://test_saves/<pid>/build_cache, gone with the run), --build-cache=<name> in a
## shared test folder (user://test_saves/build_cache_<name>/: the cold / warm load benchmarks and the
## QA job that loads twice), --build-cache=off: no cache at all (every build from scratch).
## Every hit, miss and write prints a BUILDCACHE line.

const MAGIC := "NDBC"
const FORMAT := 1
const MAX_BYTES := 384 * 1024 * 1024
const DIR := "user://build_cache"

static var _dir := ""
static var _mutex := Mutex.new()
static var hits := 0
static var misses := 0


## The cache's folder ("" when off).
static func dir() -> String:
	if _dir != "":
		return _dir if _dir != "-" else ""
	_dir = DIR
	var testing := not OS.get_cmdline_user_args().is_empty()
	for a in OS.get_cmdline_user_args():
		if a == "--build-cache=off":
			_dir = "-"
			return ""
		if a.begins_with("--build-cache="):
			_dir = Crash.TEST_SAVES.path_join("build_cache_" + a.substr(14).validate_filename())
			testing = false
	if testing:
		_dir = Crash.test_path("build_cache")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir))
	return _dir


static func enabled() -> bool:
	return dir() != ""


## The key over every input: each part's bytes (packed arrays as they are, anything else through
## var_to_bytes), each with its length in front so no two different lists hash the same. Pure: a worker
## thread may run it (the inputs mustn't change meanwhile: they don't, mid-load).
static func digest(parts: Array) -> String:
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	for p in parts:
		var b: PackedByteArray
		match typeof(p):
			TYPE_PACKED_BYTE_ARRAY:
				b = p
			TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_INT64_ARRAY:
				b = p.to_byte_array()
			_:
				b = var_to_bytes(p)
		var n := PackedByteArray()
		n.resize(8)
		n.encode_s64(0, b.size())
		hc.update(n)
		if not b.is_empty():
			hc.update(b)
	return hc.finish().hex_encode().substr(0, 40)


## The code part of a key: the builder's CODE constant, the game's version, the engine's, and the text of
## every script the build runs through (a dev run: its entries outlive commits that don't touch them). In an
## export the scripts aren't there as text: the build tag stands in for them (every export its own entries).
static func code_key(kind: String, code: int, scripts: Array) -> Array:
	var out: Array = [kind, code, FORMAT, Version.number(), Engine.get_version_info().get("hash", "")]
	var all := true
	for s in scripts:
		var md5 := FileAccess.get_md5(s) if FileAccess.file_exists(s) else ""
		all = all and md5 != ""
		out.append(md5)
	if not all:
		out.append(Version.build())
	return out


static func _path(kind: String, key: String) -> String:
	return dir().path_join("%s_%s.bin" % [kind, key])


## The entry, or {} (a miss: none, or one that doesn't check out). Thread-safe.
static func fetch(kind: String, key: String) -> Dictionary:
	if not enabled():
		return {}
	var t0 := Time.get_ticks_usec()
	var path := _path(kind, key)
	if not FileAccess.file_exists(path):
		_note(false)
		LogBatch.out("BUILDCACHE %s miss (no entry %s)" % [kind, key.substr(0, 12)])
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_note(false)
		return {}
	var why := ""
	var out := {}
	if f.get_length() < 64 or f.get_buffer(4).get_string_from_ascii() != MAGIC:
		why = "not an entry"
	elif f.get_32() != FORMAT:
		why = "another format"
	else:
		var k := f.get_pascal_string()
		var raw := f.get_64()
		var md5 := f.get_buffer(16)
		var clen := f.get_64()
		if k != key:
			why = "another key"
		elif clen <= 0 or clen > f.get_length():
			why = "truncated"
		else:
			var c := f.get_buffer(clen)
			if c.size() != clen:
				why = "truncated"
			else:
				var hc := HashingContext.new()
				hc.start(HashingContext.HASH_MD5)
				hc.update(c)
				if hc.finish() != md5:
					why = "corrupt (md5)"
				else:
					var d := c.decompress(raw, FileAccess.COMPRESSION_ZSTD)
					if d.size() != raw:
						why = "corrupt (zstd)"
					else:
						var v = bytes_to_var(d)
						if v is Dictionary:
							out = v
						else:
							why = "corrupt (data)"
	f.close()
	if why != "":
		_note(false)
		LogBatch.out("BUILDCACHE %s miss (%s: %s, rebuilt)" % [kind, key.substr(0, 12), why])
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return {}
	_note(true)
	LogBatch.out("BUILDCACHE %s hit %s (%.1f MB) read in %.0f ms" % [kind, key.substr(0, 12), FileAccess.get_size(path) / 1048576.0, (Time.get_ticks_usec() - t0) / 1000.0])
	return out


## Write an entry (then trim the folder to MAX_BYTES). Thread-safe.
static func store(kind: String, key: String, data: Dictionary) -> void:
	if not enabled():
		return
	var t0 := Time.get_ticks_usec()
	var d := var_to_bytes(data)
	var c := d.compress(FileAccess.COMPRESSION_ZSTD)
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_MD5)
	hc.update(c)
	var md5 := hc.finish()
	var path := _path(kind, key)
	var tmp := path + ".%d.tmp" % OS.get_thread_caller_id()
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		LogBatch.out("BUILDCACHE %s couldn't write %s (%s)" % [kind, tmp, error_string(FileAccess.get_open_error())])
		return
	f.store_buffer(MAGIC.to_ascii_buffer())
	f.store_32(FORMAT)
	f.store_pascal_string(key)
	f.store_64(d.size())
	f.store_buffer(md5)
	f.store_64(c.size())
	f.store_buffer(c)
	f.close()
	_mutex.lock()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	_trim()
	_mutex.unlock()
	LogBatch.out("BUILDCACHE %s stored %s (%.1f MB, %.1f MB raw) in %.0f ms" % [kind, key.substr(0, 12), c.size() / 1048576.0, d.size() / 1048576.0, (Time.get_ticks_usec() - t0) / 1000.0])


## The oldest entries go until the folder's under MAX_BYTES (and stray temporaries from a killed run).
static func _trim() -> void:
	var root := ProjectSettings.globalize_path(dir())
	var files: Array = []
	var total := 0
	var now := Time.get_unix_time_from_system()
	for fn in DirAccess.get_files_at(root):
		var p := root.path_join(fn)
		var mt := FileAccess.get_modified_time(p)
		if fn.ends_with(".tmp"):
			if now - mt > 600:
				DirAccess.remove_absolute(p)
			continue
		if not fn.ends_with(".bin"):
			continue
		var sz := FileAccess.get_size(p)
		total += sz
		files.append([mt, p, sz])
	if total <= MAX_BYTES:
		return
	files.sort_custom(func(a, b): return a[0] < b[0])
	for e in files:
		if total <= MAX_BYTES:
			break
		DirAccess.remove_absolute(e[1])
		total -= int(e[2])
		LogBatch.out("BUILDCACHE evicted %s (%.1f MB)" % [String(e[1]).get_file(), int(e[2]) / 1048576.0])


static func _note(hit: bool) -> void:
	_mutex.lock()
	if hit:
		hits += 1
	else:
		misses += 1
	_mutex.unlock()
