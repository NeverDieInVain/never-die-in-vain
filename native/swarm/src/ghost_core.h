// SHOW-ONLY TRACERS' FLIGHT (Weapons._ghost_tick's loop, perf 2026-11-20): the A-10 gatling's drawn-only followers, flown and
// placed here instead of a GDScript loop over Dictionaries (~190 in the air with four A-10s firing). Weapons keeps everything
// else: the level by the frame rate, the rifle pool's take / put (a few a tick), --ghost-log.
//
// A tick is two calls:
//   ready(dt, gen)  -> how many followers' wait ran out this tick with no pool slot yet (the leader checks and waits first);
//   step(dt, slots, mm, view_vel) -> those get `slots` in turn (one past the end: dropped, as the GDScript did with the pool
//                      full), then every follower out of its wait ages and is placed (Weapons._place_streak's rifle streak);
//                      returns the slots of the ones that ended (Weapons puts them back in the pool).
#pragma once

#include <godot_cpp/classes/multi_mesh.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <cstdint>
#include <vector>

namespace godot {

class GhostCore : public RefCounted {
	GDCLASS(GhostCore, RefCounted)

	struct G {
		Vector3 start, vel;
		double sc = 1.0, tl = 1.0, wait = 0.0, age = 0.0, life = 2.2, spd = 0.0, la = 0.0, lim = -1.0;
		int32_t slot = -1, lslot = -1, lgen = 0;
		bool need = false;  // (ready: out of its wait this tick with no slot)
	};
	std::vector<G> g;
	double exposure = 0.028, fade_in = 0.06, fade_out = 0.3, tracer_w = 1.0;
	int64_t ends[3] = {0, 0, 0};  // (--ghost-log: by their life, at their leader's end, at their mark)

protected:
	static void _bind_methods();

public:
	void setup(double p_exposure, double p_fade_in, double p_fade_out, double p_tracer_w);
	void add(const Vector3 &p_start, const Vector3 &p_vel, double p_sc, double p_tl, double p_wait, double p_life, int64_t p_lslot, int64_t p_lgen, double p_lim);
	int64_t ready(double p_dt, const PackedInt32Array &p_gen);
	PackedInt32Array step(double p_dt, const PackedInt32Array &p_slots, MultiMesh *p_mm, const Vector3 &p_view_vel);
	PackedInt32Array take_all();  // (every slot held, the list emptied: a reset)
	PackedInt32Array take_ends();  // (the three counts since the last call)
	int64_t size() const { return int64_t(g.size()); }
};

} // namespace godot
