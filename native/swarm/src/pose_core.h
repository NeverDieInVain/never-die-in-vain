// PoseCore: the gait and leg part of MechModel._pose in C++ (docs/native_pose_plan.md, 2026-12-15).
//
// scripts/mech_model.gd's "jump mode" block and its legs' loop, with the helpers they call in mech_model_core.gd (_plant_phase,
// _gait_leg, _pg_ik, _pg_hip, _pg_roll, _pg_flex, _leg_h, _pendulums, _run_anim_sample), line for line: numbers in, numbers
// out, no state kept here. The layout of both arrays and of the constants is generated (tools/gen_pose_native.py ->
// pose_core_io.h and scripts/pose_native_io.gd); the tuning constants are read from MechModel once (set_consts), so the
// numbers have one copy. A change to those GDScript functions is made here too: --pose-parity runs both and counts any
// result apart.
//
// Not here (the script's own path is used for those poses): the NOE skate pose, a motion-captured
// sword move's or the guard stance's feet, the feet laid on the slope.
#pragma once

#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>

#include <vector>

namespace godot {

class PoseCore : public RefCounted {
	GDCLASS(PoseCore, RefCounted)

	struct Table {
		std::vector<float> rows; // n x cols
		int n = 0;
		int cols = 0;
		double cycle_m = 1.0;
		double cycle_deg = -1.0; // (a turn table: played by the degrees turned; < 0: by the metres moved)
	};
	std::vector<double> consts;
	std::vector<double> run_swing; // n x 4 (MechModel.RUN_SWING)
	std::vector<Table> tables;

protected:
	static void _bind_methods();

public:
	// The layout this dll was built with: the script checks them against PoseNativeIO's before using it.
	int n_in() const;
	int n_out() const;
	int n_const() const;
	void set_consts(const PackedFloat64Array &p_consts, const PackedFloat64Array &p_run_swing);
	// A rig's own run / move table (MechModel._run_anim_load's rows, flat): its id for legs().
	int add_table(const PackedFloat32Array &p_rows, int p_cols, double p_cycle_m, double p_cycle_deg);
	PackedFloat64Array legs(const PackedFloat64Array &p_in) const;
	bool ready() const;
	void compute(const double *in, double *o) const; // (in: I_COUNT, o: O_COUNT; pose_core_io.h)
};

// PoseBody: one machine's own. It keeps the leg state between poses (the springs, the gait's phase, the last leg pose) and
// writes the joints itself, so each pose only the numbers that change cross over from the script (POSE_SMALL_IN) and only
// what the rest of the pose reads comes back (POSE_SMALL_OUT). The first pose after the script's own has run hands over
// everything (legs_full); before the script's own runs again it takes the kept state back (last_out).
class PoseBody : public RefCounted {
	GDCLASS(PoseBody, RefCounted)

	Ref<PoseCore> core;
	std::vector<double> rig;
	uint64_t nodes[9] = {}; // hips, torso, head, then each leg's thigh, shin, foot
	double in[512] = {};
	double out[512] = {};
	bool ok = false;
	bool seeded = false;
	static int64_t mism;
	static double tm[5]; // (tests: values kept here that weren't the script's, all machines)

	PackedFloat64Array finish();

protected:
	static void _bind_methods();

public:
	void setup(const Ref<PoseCore> &p_core, const PackedFloat64Array &p_rig, const Array &p_nodes);
	PackedFloat64Array legs_full(const PackedFloat64Array &p_in);
	PackedFloat64Array legs(const PackedFloat64Array &p_small, const PackedFloat32Array &p_p, const PackedFloat64Array &p_t, const Array &p_dp, const PackedFloat64Array &p_check);
	PackedFloat64Array last_out() const;
	int64_t mismatches() const;
	PackedFloat64Array timings() const; // (tests) us in all: finding the joints, the sums, writing the joints, the rest; calls
};

} // namespace godot
