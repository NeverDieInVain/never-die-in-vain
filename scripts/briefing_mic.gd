extends RefCounted
## The briefing room's voice: the briefer on a podium/lavalier mic in a small room, played over the
## room's speakers. Every briefer (Kurenai, Tachibana, ...) goes through it, so take-to-take
## differences (level, brightness, a breathier or closer read) are smoothed into one sound:
## a gentle band-limit (much wider than the radio), a small presence lift, a compressor that pulls
## the takes to one level, a hint of the lounge PA's 1 kHz colour and drive, and a short small-room
## reverb. Make-up gain so it plays at the same loudness as the dry takes did.
## A/B: tools/briefing_mic_preview.gd.

## Adds the chain to bus `bi` (after whatever is on it already: briefing.gd's mouth analyzer stays
## at index 0 and keeps reading the dry voice).
static func apply(bi: int) -> void:
	var hp := AudioEffectHighPassFilter.new()  # the podium mic's proximity rumble off
	hp.cutoff_hz = 140.0
	hp.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(bi, hp)
	var lp := AudioEffectLowPassFilter.new()  # the room speakers: no air, but far wider than the radio
	lp.cutoff_hz = 7500.0
	lp.db = AudioEffectFilter.FILTER_6DB
	AudioServer.add_bus_effect(bi, lp)
	var eq := AudioEffectEQ6.new()  # bands: 32, 100, 320, 1000, 3200, 10000 Hz
	eq.set_band_gain_db(1, -2.0)
	eq.set_band_gain_db(2, -1.5)  # less chest/boom (the takes that vary most here)
	eq.set_band_gain_db(3, 0.0)  # (the PA's 1 kHz honk: Gemini heard +1.5 dB as a hint of gym tannoy; off)
	eq.set_band_gain_db(4, 2.0)  # presence
	eq.set_band_gain_db(5, -2.0)
	AudioServer.add_bus_effect(bi, eq)
	var comp := AudioEffectCompressor.new()
	comp.threshold = -22.0
	comp.ratio = 3.0
	comp.attack_us = 2000.0
	comp.release_ms = 160.0
	comp.gain = 17.5  # make-up (measured with tools/briefing_mic_preview.gd)
	AudioServer.add_bus_effect(bi, comp)
	var dist := AudioEffectDistortion.new()  # the room amp: barely there
	dist.mode = AudioEffectDistortion.MODE_OVERDRIVE
	dist.drive = 0.06
	dist.pre_gain = 0.0
	dist.post_gain = 0.0
	dist.keep_hf_hz = 3000.0
	AudioServer.add_bus_effect(bi, dist)
	var rv := AudioEffectReverb.new()  # the briefing room: small, a little hard, short
	rv.room_size = 0.22
	rv.damping = 0.55
	rv.spread = 0.6
	rv.hipass = 0.25
	rv.predelay_msec = 14.0
	rv.predelay_feedback = 0.25
	rv.dry = 1.0
	rv.wet = 0.11
	AudioServer.add_bus_effect(bi, rv)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.8
	AudioServer.add_bus_effect(bi, lim)
