// VoiceBank: a pilot voice bank's clips, out of its QOA data (scripts/pilot_voice.gd; the public release's slim-down,
// 2026-12-11: the banks as plain PCM were 1.2 GB of the build).
//
// A bank is one AudioStreamWAV imported as QOA (https://qoaformat.org): an 8-byte header, then frames of 5,120 samples
// (mono: 8 bytes of header, 16 of predictor state, 256 slices of 8 bytes / 20 samples). Every frame stands alone, so a
// clip is its own frames decoded and nothing before them. PilotVoice joins clips as samples, so it needs them decoded;
// in GDScript that is tens of milliseconds a line.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>

namespace godot {

class VoiceBank : public RefCounted {
	GDCLASS(VoiceBank, RefCounted)

protected:
	static void _bind_methods();

public:
	// Samples first .. first + count - 1 of a mono QOA file as signed 8-bit (an AudioStreamWAV's FORMAT_8_BITS data).
	// Empty if it isn't one; cut short at its end.
	PackedByteArray decode8(const PackedByteArray &p_qoa, int64_t p_first, int64_t p_count) const;
};

} // namespace godot
