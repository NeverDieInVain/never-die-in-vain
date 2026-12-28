extends RefCounted
## A silent cursor on the current take. Decode a few 20 ms hops ahead of
## playback, including any joins/crossfades already made by PilotVoice/Radio.
## Output is continuous (jaw, spread, rounding, teeth), not recognized text.
const RATE := 8000
const HZ := 50
const HOP := 160
const KERNEL := [1., 3., 6., 10., 13., 10., 6., 3., 1.]
var source: AudioStream
var cursor: AudioStreamPlayback
var first := 0
var frames := PackedVector4Array()
var peak := 0.24

func clear():
	if cursor:
		cursor.stop()
	cursor = null
	source = null
	frames.clear()

func _start(stream: AudioStream, index: int):
	clear()
	source = stream
	first = maxi(index - 6, 0)
	peak = .24
	cursor = stream.instantiate_playback()
	if cursor:
		cursor.start(float(first) / HZ)

func _hop() -> Vector4:
	# Resample just the voice, independent of the master bus, engine and music.
	var speed := AudioServer.get_mix_rate() / (RATE * AudioServer.playback_speed_scale)
	var block := cursor.mix_audio(speed, HOP)
	if block.size() < 16: return Vector4.ZERO
	var power := 0.
	var high := 0.
	var mid := 0.
	var prev := 0.
	var older := 0.
	for pair in block:
		var x: float = .5 * (pair.x + pair.y)
		power += x*x
		high += (x-prev)*(x-prev)
		mid += (x-older)*(x-older)
		older = prev
		prev = x
	var rms := sqrt(power/block.size())
	peak = maxf(.16, maxf(peak*.992, rms))
	# Ignore the radio's hiss and short end clicks. A noisy consonant
	# exposes teeth, while a strong low vowel rounds the lips.
	var gate := maxf(.031, peak*.052)
	if rms < gate: return Vector4.ZERO
	var edge := sqrt(high/power)
	var body := sqrt(mid/power)
	var loud := smoothstep(gate, peak*.79, rms)
	var voice := smoothstep(gate, maxf(gate+.045,peak*.23),rms)
	var consonant := smoothstep(1.09,1.63,edge)
	var rounded := (1.-smoothstep(.50,.95,edge))*(1.-smoothstep(1.22,1.8,body)*.42)
	var spread := smoothstep(.79,1.35,edge)
	var jaw := (.22*voice+.78*sqrt(loud))*(1.-.74*consonant)
	return Vector4(jaw,spread*voice,rounded*voice,consonant*voice)

func _filtered(i: int) -> Vector4:
	var sum := Vector4.ZERO
	for k in KERNEL.size():
		var j := i-first+k-4
		if j>=0 and j<frames.size():
			sum += frames[j]*float(KERNEL[k])
	return sum/53.

func sample(stream: AudioStream, seconds: float) -> Vector4:
	if stream == null:
		if source: clear()
		return Vector4.ZERO
	var time := maxf(0.,seconds)*HZ + .85
	var index := floori(time)
	if stream != source or index < first+4 and first>0 or index > first+frames.size()+8:
		_start(stream,index)
	if not cursor: return Vector4.ZERO
	while first+frames.size() <= index+5:
		var center := (first+frames.size()+.5)/HZ
		var v := _hop() if cursor.is_playing() else Vector4.ZERO
		# Radio files often include squelch right at both ends.
		var end := stream.get_length()-center
		frames.append(v*smoothstep(.025,.095,minf(center,end)))
	if frames.size()>24:
		var cut := index-first-5
		frames = frames.slice(cut)
		first += cut
	return _filtered(index).lerp(_filtered(index+1),time-index)

func playing(player: AudioStreamPlayer) -> Vector4:
	if not player or not player.playing:
		return sample(null,0.)
	return sample(player.stream,player.get_playback_position())
