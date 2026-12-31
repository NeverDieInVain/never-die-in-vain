// FortTrace: the Fort-class's per-round hit test in C++ (scripts/fort_class.gd trace() / trace_all(), perf 2026-11-05).
//
// Pure geometry, no state of the Fort-class's own: the GDScript keeps its caches (the inverse transform, the posed
// knees / feet and each leg's reach, _tr_xi / _tr_kf / _tr_lr) and hands them in. The tests, their order, the
// nearest-hit rule (strictly nearer replaces: the first of a tie stays) and every float type are the GDScript's:
// a Vector3's maths in float, a GDScript float (best, the 75 / 2.3 / 1.7 limits) in double. Geometry3D's three
// functions are the engine's own code (core/math/geometry_3d.*, 4.7.2), copied: no call through the engine API.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <vector>

namespace godot {

class FortTrace : public RefCounted {
	GDCLASS(FortTrace, RefCounted)

protected:
	static void _bind_methods();

public:
	// Once: FortClass.HIDE (centres, radii) and KNEE_R.
	bool bind(const PackedVector3Array &p_hide_c, const PackedFloat32Array &p_hide_r, double p_knee_r);
	// trace_all's world-space skip: the indices i whose sphere (c[i], r[i]; r < 0: none) the segment a -> b comes
	// within, in order.
	PackedInt32Array skip(const Vector3 &p_a, const Vector3 &p_b, const PackedVector3Array &p_c, const PackedFloat32Array &p_r) const;
	// One Fort-class's trace() after its caches: Vector3(best, code, seg); code -1 none, 0..7 {"knee": li},
	// 8..15 {"leg": li - 8}, 16 {"hide": true}. best and seg are trace()'s own (both float values).
	Vector3 trace(const Vector3 &p_a, const Vector3 &p_b, const Transform3D &p_xi, const PackedVector3Array &p_kf,
			const PackedFloat32Array &p_lr, int64_t p_severed) const;

private:
	bool bound = false;
	std::vector<Vector3> hide_c;
	std::vector<real_t> hide_r;
	real_t knee_r = 4.5f;
};

} // namespace godot
