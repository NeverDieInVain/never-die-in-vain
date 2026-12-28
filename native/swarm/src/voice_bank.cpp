// VoiceBank: a pilot voice bank's clips, out of its QOA data (voice_bank.h). PilotVoice._qoa8 is the same in GDScript.
#include "voice_bank.h"

#include <godot_cpp/core/class_db.hpp>

#include <cstdint>

using namespace godot;

namespace {

constexpr int64_t SLICE = 20; // samples in a slice
constexpr int64_t FRAME = 5120; // samples in a frame (256 slices)
constexpr int64_t FRAME_BYTES = 8 + 16 + 256 * 8; // a whole mono frame
constexpr uint32_t MAGIC = 0x716f6166; // "qoaf"

// The format's dequantizer: round(round((s + 1) ^ 2.75) * {0.75, -0.75, 2.5, -2.5, 4.5, -4.5, 7, -7})
const int DEQUANT[16][8] = {
	{ 1, -1, 3, -3, 5, -5, 7, -7 },
	{ 5, -5, 18, -18, 32, -32, 49, -49 },
	{ 16, -16, 53, -53, 95, -95, 147, -147 },
	{ 34, -34, 113, -113, 203, -203, 315, -315 },
	{ 63, -63, 210, -210, 378, -378, 588, -588 },
	{ 104, -104, 345, -345, 621, -621, 966, -966 },
	{ 158, -158, 528, -528, 950, -950, 1477, -1477 },
	{ 228, -228, 760, -760, 1368, -1368, 2128, -2128 },
	{ 316, -316, 1053, -1053, 1895, -1895, 2947, -2947 },
	{ 422, -422, 1405, -1405, 2529, -2529, 3934, -3934 },
	{ 548, -548, 1828, -1828, 3290, -3290, 5117, -5117 },
	{ 696, -696, 2320, -2320, 4176, -4176, 6496, -6496 },
	{ 868, -868, 2893, -2893, 5207, -5207, 8099, -8099 },
	{ 1064, -1064, 3548, -3548, 6386, -6386, 9933, -9933 },
	{ 1286, -1286, 4288, -4288, 7718, -7718, 12005, -12005 },
	{ 1536, -1536, 5120, -5120, 9216, -9216, 14336, -14336 },
};

inline uint64_t be64(const uint8_t *b) {
	uint64_t v = 0;
	for (int i = 0; i < 8; i++) {
		v = (v << 8) | b[i];
	}
	return v;
}

inline int clamp_to(int v, int lo, int hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

} // namespace

PackedByteArray VoiceBank::decode8(const PackedByteArray &p_qoa, int64_t p_first, int64_t p_count) const {
	PackedByteArray out;
	const int64_t size = p_qoa.size();
	const uint8_t *src = p_qoa.ptr();
	if (p_first < 0 || p_count <= 0 || size < 16 || (be64(src) >> 32) != MAGIC) {
		return out;
	}
	const int64_t total = int64_t(be64(src) & 0xffffffff);
	const int64_t end = p_first + p_count < total ? p_first + p_count : total;
	if (end <= p_first) {
		return out;
	}
	out.resize(end - p_first);
	uint8_t *w = out.ptrw();
	for (int64_t i = 0; i < end - p_first; i++) {
		w[i] = 0;
	}
	for (int64_t f = p_first / FRAME; f * FRAME < end; f++) {
		int64_t at = 8 + f * FRAME_BYTES;
		if (at + 24 > size) {
			break;
		}
		const uint64_t head = be64(src + at);
		if ((head >> 56) != 1) { // (channels: the banks are mono)
			break;
		}
		const int64_t samples = int64_t((head >> 16) & 0xffff);
		int hist[4], wt[4];
		uint64_t h = be64(src + at + 8), k = be64(src + at + 16);
		for (int i = 0; i < 4; i++) {
			hist[i] = int16_t(h >> 48);
			wt[i] = int16_t(k >> 48);
			h <<= 16;
			k <<= 16;
		}
		at += 24;
		const int64_t base = f * FRAME;
		for (int64_t s0 = 0; s0 < samples && base + s0 < end; s0 += SLICE, at += 8) {
			if (at + 8 > size) {
				return out;
			}
			uint64_t sl = be64(src + at);
			const int *dq = DEQUANT[sl >> 60];
			sl <<= 4;
			for (int64_t s = s0; s < s0 + SLICE && s < samples; s++) {
				int pred = 0;
				for (int i = 0; i < 4; i++) {
					pred += wt[i] * hist[i];
				}
				const int r = dq[sl >> 61];
				sl <<= 3;
				const int v = clamp_to((pred >> 13) + r, -32768, 32767);
				const int d = r >> 4;
				for (int i = 0; i < 4; i++) {
					wt[i] += hist[i] < 0 ? -d : d;
				}
				hist[0] = hist[1];
				hist[1] = hist[2];
				hist[2] = hist[3];
				hist[3] = v;
				const int64_t n = base + s;
				if (n >= p_first && n < end) {
					w[n - p_first] = uint8_t(int8_t(clamp_to((v + 128) >> 8, -128, 127)));
				}
			}
		}
	}
	return out;
}

void VoiceBank::_bind_methods() {
	ClassDB::bind_method(D_METHOD("decode8", "qoa", "first", "count"), &VoiceBank::decode8);
}
