// CrowdStep: the evacuation's crowds' tick in C++ (scripts/evac.gd _crowds_tick / _clump_tick; stage 3 of
// docs/multicore_plan.md, 2026-12-08).
//
// Evac keeps a row per clump beside its Dictionary (Evac._cs_*: its place, where it is walking to, its speed and
// timers, its state as a code, its head count, the Tank-class on it), by the clump's place in Evac.clumps. One call
// a tick walks the clumps still in play (Evac._ix, in order) and does what most of them do on most ticks: nothing (a
// far crowd's skipped tick, a bus stop's queue standing), or one step along its way. Whatever a clump's tick can't
// settle here (its check for BETA close by falls due, the Tank-class on it kill, it arrives, a run ends, it is
// trapped, nobody is left in it, a queue starts or stops milling) is handed back untouched ("deferred"): the
// GDScript runs that clump's whole tick as it always did (Evac._clump_tick), in clump order.
//
// Nothing here reads a Dictionary, calls GDScript or draws a random number. Every sum mirrors the GDScript's types
// and order (a GDScript float is a double, a Vector2 / Vector3's components floats; atan2 is the engine's own), so
// the two agree bit for bit: --crowd-parity runs the GDScript tick for real and this one beside it, every tick.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

namespace godot {

class CrowdStep : public RefCounted {
	GDCLASS(CrowdStep, RefCounted)

protected:
	static void _bind_methods();

public:
	// What became of each clump of the list (Evac.A_*).
	enum Act {
		A_DEAD = 0, // gone or left: off the list
		A_NONE = 1, // nothing to show: a skipped tick, a queue standing (its timers moved on in its row)
		A_DEFER = 2, // its whole tick is the GDScript's (its row untouched)
		A_WALK = 3, // stepped: gait 1.0, spread 1.15
		A_RUN = 4, // stepped: gait 1.8, spread 1.5
		A_FLEE = 5, // stepped: gait 2.0, spread 2.0
	};
	// The rows' layouts (Evac.CS_*).
	enum { F_SPEED = 0, F_FLEE = 1, F_CHK = 2, F_LAT = 3, F_LDT = 4, F_YAW = 5, F_N = 6 };
	enum { I_STATE = 0, I_PEOPLE = 1, I_LATCHED = 2, I_FLAGS = 3, I_N = 4 };
	enum { S_OTHER = 0, S_WALK = 1, S_FLEE = 2, S_TRAPPED = 3, S_STOP = 4, S_GONE = 5, S_LEFT = 6 };
	enum { E_DT = 0, E_FRAMES, E_PLAYER, E_PX, E_PZ, E_ZOOM, E_ZAX, E_ZAY, E_ZAZ, E_ZFX, E_ZFY, E_ZFZ, E_ZCOS, E_WALK_K, E_MID, E_FAR, E_FAR_EVERY, E_RUN, E_N };

	// One tick for the clumps of list (their places, in order). pos, fv and iv are written in place (the rows of the
	// clumps stepped or skipped); a row whose ok byte is 0 is deferred. Returns an Act per clump of the list.
	PackedByteArray step(const PackedInt32Array &p_list, const PackedVector3Array &p_pos, const PackedVector3Array &p_tgt, const PackedFloat64Array &p_fv,
			const PackedInt32Array &p_iv, const PackedByteArray &p_ok, const PackedFloat64Array &p_env);
};

} // namespace godot
