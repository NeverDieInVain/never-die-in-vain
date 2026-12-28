extends Node
const Speech = preload("res://scripts/pilot_comms/speech.gd")
var bad := 0

func _ready():
	var driver = Speech.new()
	var silence := AudioStreamWAV.new()
	silence.mix_rate = 8000
	var buf := PackedByteArray()
	buf.resize(8000)
	silence.data = buf
	_check(driver, silence, "silence")
	for id in ["st_s1_easy","st_s7_paddies","st_s1_c_south","st_s7_keepcoming","st_s1_go","st_s7_hit","st_s1_home","a1","contact","destroyers","cp1"]:
		_check(driver,load("res://audio/radio/"+id+".wav"),id)
	for key in ["akari","akio"]:
		var ids := PilotVoice.clips_with(key,"line_")
		if ids.size()<2:
			bad += 1
			continue
		var joined := PilotVoice.join([[key,ids[0],0.],[key,ids[1],.035]])
		_check(driver,joined,key+" composite")
	driver.clear()
	print("SPEECH CHECK failures=",bad)
	get_tree().quit(bad)

func _check(driver,stream: AudioStream,label: String):
	if not stream:
		bad += 1
		print("MISSING ",label)
		return
	var last := 0.
	var largest := 0.
	var max_delta := 0.
	var moves := 0
	var closes := 0
	var count := ceili(stream.get_length()*30.)+6
	var start := Time.get_ticks_usec()
	for i in count:
		var v: Vector4 = driver.sample(stream,i/30.)
		if v.x>.22: moves += 1
		if v.x<.07: closes += 1
		largest = maxf(largest,v.x)
		max_delta = maxf(max_delta,absf(v.x-last))
		last = v.x
	var elapsed := Time.get_ticks_usec()-start
	print("SPEECH %s open=%.2f rest=%.2f peak=%.2f step=%.2f end=%.3f us/frame=%.1f" % [label,float(moves)/count,float(closes)/count,largest,max_delta,last,float(elapsed)/count])
	if (label=="silence" and largest!=0.) or (label!="silence" and largest<.2) or last>.01 or max_delta>.52: bad+=1
