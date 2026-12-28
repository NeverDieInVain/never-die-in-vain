class_name Prefetch
extends Node
## Background loading of resources a node will want later (Sfx's takes, Radio's lines), done
## properly: every ResourceLoader.load_threaded_request() is matched by a load_threaded_get().
##
## They used to be requested and never collected. Each one left a load token behind for the rest
## of the session (the ~600 "ObjectDB instances leaked at exit": the tokens, held with the loaded
## streams), and the engine had to tear the unfinished/uncollected loads down itself at quit.
## Here the loaded resources are collected as they finish (a few checks a frame) and held for as
## long as this node lives, so a later load(path) still finds them in the cache, as before.
## Leaving the tree collects whatever is still loading (waits for it: at most the tail of a load
## that started with the mission).

const CHECKS_PER_FRAME := 4
const QUEUED_PER_FRAME := 6  # (queue(): requests started a frame)

var _pending: Array[String] = []
var _held := {}  # path -> Resource (or null: failed), collected
var _known := {}  # path -> true: requested or queued (the membership test; _pending.has() was O(n) a request)
var _queue: Array[String] = []
var _qi := 0


func _ready() -> void:
	set_process(not _pending.is_empty() or _qi < _queue.size())


## Start loading `path` in the background (once per path).
func request(path: String) -> void:
	if _known.has(path):
		return
	_known[path] = true
	_start(path)


func _start(path: String) -> void:
	if ResourceLoader.load_threaded_request(path, "", false, ResourceLoader.CACHE_MODE_REUSE) == OK:
		_pending.append(path)
		set_process(true)


## request(), a few a frame from a queue (perf sweep 2026-11-05: ArmyNet's few hundred takes requested at once, each
## with its exists() check, were a 7 ms frame as THE SEAWALL's hold began). Paths that don't exist are skipped.
func queue(path: String) -> void:
	if _known.has(path):
		return
	_known[path] = true
	_queue.append(path)
	set_process(true)


func _process(_dt: float) -> void:
	var q := 0
	while _qi < _queue.size() and q < QUEUED_PER_FRAME:
		var qp: String = _queue[_qi]
		_qi += 1
		q += 1
		if ResourceLoader.exists(qp):
			_start(qp)
	if _qi >= _queue.size() and _qi > 0:
		_queue.clear()
		_qi = 0
	var n := 0
	while not _pending.is_empty() and n < CHECKS_PER_FRAME:
		var path: String = _pending[0]
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			break  # (requested in order: the rest are no further along)
		_collect(path, st)
		_pending.pop_front()
		n += 1
	if _pending.is_empty() and _queue.is_empty():
		set_process(false)


func _collect(path: String, st: int) -> void:
	_held[path] = ResourceLoader.load_threaded_get(path) if st != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE else null


## Stop holding a collected resource (it's freed once nothing else holds it). One still loading is kept until it
## lands (its load must be collected).
func forget(path: String) -> void:
	_held.erase(path)
	if not _pending.has(path):
		_known.erase(path)


func _exit_tree() -> void:
	for path in _pending:
		_collect(path, ResourceLoader.load_threaded_get_status(path))  # (get waits for a load in flight)
	_pending.clear()
	_held.clear()
	_queue.clear()
	_qi = 0
	_known.clear()
