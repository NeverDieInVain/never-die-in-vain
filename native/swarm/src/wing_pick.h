// AllyPick: the allied units' per-BETA loops in C++ (WINGPICK, THE BETA STORE stage 3; scripts/allies_units.gd
// _cache_beta / _scan / _edge, scripts/allies_mech.gd _mech_target's walk and _mass_aim's two walks), each a pass
// over the store's arrays or the allies' own cache of them. Line for line with the GDScript (a GDScript float is a
// double, a Vector3's components floats, each sum in its order), so the same BETA is picked.
// The wing's own passes are WingGrid's (wing_grid.h, wing_pick.cpp).
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/string_name.hpp>
#include <godot_cpp/variant/variant.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <vector>

namespace godot {

class AllyPick : public RefCounted {
	GDCLASS(AllyPick, RefCounted)

protected:
	static void _bind_methods();

public:
	// Once: W_BIG and W_SMALL (by kind), CLAIM_T, MECH_CELL, MECH_GROUP_CELL, the crest arc's cosine (Swarm.frontal).
	bool bind(const PackedFloat64Array &w_big, const PackedFloat64Array &w_small, double claim_t, double mech_cell, double group_cell, double crest_cos);
	// _cache_beta's walk: the living active BETA not on a hull. `cprev` / `cvel` (by id, already sized): each one's
	// place at the last cache and its velocity from it. Returns [records, places, kinds, ids, cprev, cvel].
	Array cache(const Array &active, Object *swarm, const PackedVector3Array &cprev, const PackedVector3Array &cvel);
	// _edge's rows, once a tick: [x, z, rx, rz] of every awake formation...
	PackedFloat64Array edge_rows(const Array &blobs) const;
	// ...and _edge: how far `p` is from the nearest one's edge (negative: inside).
	double edge(const PackedFloat64Array &rows, const Vector3 &p) const;
	// _scan's window of the cache: [big, its distance, small, its distance, heavy, its distance, the nearest's
	// distance squared]. f: [reach, dzk, focus on, focus dir x, focus dir y, focus cos, one each, the unit's id, _t].
	PackedFloat64Array scan(const PackedVector3Array &ap, const PackedByteArray &ak, const PackedInt32Array &ai, int64_t start, int64_t look,
			const Vector3 &pos, const PackedFloat64Array &f, const Dictionary &claims) const;
	// _mass_aim's "a real swarm only": per formation, how many of the store's BETA are alive and still in its mass.
	PackedInt32Array mass_counts(Object *swarm, int64_t n_blobs) const;
	// _mass_aim's nearest live one of a formation's sample (every `step`th from `start`): its place on the ground
	// (INF: none alive in the mass among them). `bp`: the formation's place; `from`: the unit's.
	Vector3 mass_near(const Array &creatures, int64_t start, int64_t step, const Vector3 &bp, const Vector3 &from, Object *swarm) const;
	// _mech_target's walk of the cache (the thickest cell of the biggest group): [pick (-1: nothing), the group's
	// count, the pick's cell's count, the pick's distance squared, the nearest's index, its distance squared, the
	// nearest's cell's count, the nearest crest's index, its distance squared, 1 when only crests were in reach].
	// v: [the unit's place, the left rotary's line a, b, its hull's forward]; f: [range, own (the right rotary), its
	// arc's cosine, the split's r squared, 1 with a line to keep off].
	PackedFloat64Array mech_walk(const PackedVector3Array &ap, const PackedByteArray &ak, const PackedInt32Array &ai, int64_t start, int64_t look,
			const PackedVector3Array &v, const PackedFloat64Array &f, Object *swarm) const;

private:
	std::vector<double> w_big, w_small;
	double claim_t = 1.5, mech_cell = 45.0, group_cell = 135.0, crest_cos = 0.0;
	StringName S_pos, S_alive, S_det, S_bl, S_yaw, S_off;
	Variant V_id, V_latched, V_asleep, V_pos, V_rx, V_rz, V_off, V_false;
};

} // namespace godot
