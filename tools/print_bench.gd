extends Node
## What one print() costs in this build: the engine's loggers (stdout, flushed per line while
## application/run/flush_stdout_on_print is on; user://logs/godot.log, flushed per line likewise) and
## Crash's own Logger (its ring of recent lines). Times N single-line prints, one at a time, then the
## same N lines as one batched print (LogBatch's way).
## Usage (an out file: the windowed exe has no stdout):
##   godot --path . --audio-driver Dummy [--headless] res://tools/print_bench.tscn -- <out.txt> [n=300]
## Prints / writes: PRINTBENCH single mean / p50 / p99 / max us | batched us | the flush setting

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if args.size() > 0 else ""
	var n := int(args[1]) if args.size() > 1 else 300
	for i in 30:
		await get_tree().process_frame
	var line := "RADIO 123.45 FIREFLIES-03 -> FIREFLIES-01: 'Contact, two o'clock low, Grappler-class, moving to engage' [bark]"
	var ts := PackedFloat64Array()
	for i in n:
		var t0 := Time.get_ticks_usec()
		print(line)
		ts.append(Time.get_ticks_usec() - t0)
	var sorted := ts.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in ts:
		sum += v
	var buf := PackedStringArray()
	for i in n:
		buf.append(line)
	var tb := Time.get_ticks_usec()
	print("\n".join(buf))
	var batched := Time.get_ticks_usec() - tb
	var res := "PRINTBENCH n %d single mean %.1f us p50 %.1f p99 %.1f max %.1f | batched %d lines %.1f us | flush %s | headless %s" % [
		n, sum / n, sorted[n / 2], sorted[int(n * 0.99)], sorted[n - 1], n, batched,
		str(ProjectSettings.get_setting("application/run/flush_stdout_on_print")), str(DisplayServer.get_name() == "headless")]
	print(res)
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f:
			f.store_line(res)
	get_tree().quit()
