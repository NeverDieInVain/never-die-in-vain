extends Node
## THE UPDATE NOTICE (the Developer 2026-12-27: updates are a zip the player fetches, so the game says when one's out): one line over
## the version number on the main menu. The number comes from the game list's server (tools/master_server, GET /version ->
## {"latest": "0.8.1-alpha"}; Hosting.master_urls), asked once a launch, at the first main menu. Nothing about the player or their
## game goes with it. Only a version number is taken from the answer: no text, no link. No answer, or an older server: nothing said.
## SETTINGS > GAMEPLAY > CHECK FOR UPDATES turns it off ([gameplay] update_check).
##
## After a release: LATEST in tools/master_server/wrangler.toml, then deploy (its README, "The latest version").
## Tests: --master=<url> with tools/update_check_test.py; a test run without it asks nobody.

const NOTICE := "UPDATE OUT: %s, on itch.io"
const WAIT := 8.0  # s

static var latest := ""  # a newer version than this, "" for none known
static var _asked := false

var _label: Label
var _http: HTTPRequest
var _tries := 0


static func on() -> bool:
	return bool(Game.get_setting("gameplay", "update_check", true))


static func set_on(v: bool) -> void:
	Game.save_setting("gameplay", "update_check", v)


## Is version a newer than b? By their numbers alone ("0.8.1-alpha" and "0.8.1" are the same). false for anything that isn't one.
static func newer(a: String, b: String) -> bool:
	var re := RegEx.create_from_string("^(\\d{1,4})\\.(\\d{1,4})(?:\\.(\\d{1,4}))?(?:-[A-Za-z0-9.]{1,12})?$")
	var ma := re.search(a)
	var mb := re.search(b)
	if ma == null or mb == null:
		return false
	for i in [1, 2, 3]:
		var d := int(ma.get_string(i)) - int(mb.get_string(i))
		if d != 0:
			return d > 0
	return false


## label: the menu's line, hidden till there's something to say.
func start(label: Label) -> void:
	_label = label
	label.visible = false
	if not on():
		return
	if _asked:
		_show()
		return
	if Hosting.master_url() == "":
		return
	_asked = true
	_http = HTTPRequest.new()
	_http.timeout = Hosting.master_timeout(WAIT)
	_http.body_size_limit = 1024
	_http.max_redirects = 0
	add_child(_http)
	_http.request_completed.connect(_done)
	# (not while the menu's still loading: one frame of that, on a slow PC, used up the whole wait)
	await get_tree().create_timer(1.0).timeout
	await get_tree().create_timer(1.0).timeout
	_ask()


func _ask() -> void:
	_http.request(Hosting.master_url() + "/version")


func _done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_tries += 1
		if _tries < Hosting.master_urls().size() and Hosting.master_failed(Hosting.master_url()) != "":
			_ask()
			return
		if result == HTTPRequest.RESULT_TIMEOUT and _tries == 1:
			_ask()
			return
		LogBatch.out("UPDATE CHECK: no answer (result %d)" % result)
		return
	var d = JSON.parse_string(body.get_string_from_utf8()) if code == 200 else null
	var v := String(d["latest"]) if d is Dictionary and d.get("latest") is String else ""
	latest = v if newer(v, Version.number()) else ""
	LogBatch.out("UPDATE CHECK: this is %s, the latest is %s%s" % [Version.number(), v if v.length() < 25 and v != "" else "not known", " (NEWER)" if latest != "" else ""])
	_show()


func _show() -> void:
	if latest != "" and on() and is_instance_valid(_label):
		_label.text = Lang.t(NOTICE) % latest
		_label.visible = true
