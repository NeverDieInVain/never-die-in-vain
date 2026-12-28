// WingGrid: THE WING'S BETA GRID in C++ (scripts/wingman.gd _pg_fresh / _pg_near / _pg_nearest, perf 2026-11-05).
//
// The AI wing's coarse grid of the active BETA (PG_CELL squares, rebuilt at most every PG_FRAMES ticks: the
// GDScript decides when) and its two queries. A mirror of the GDScript's, not the swarm's own 32 m grid: the
// same membership (who was alive in _active at the last build, in that order, in the cell it stood in then),
// the same walk (gx outer, gz inner, each cell in build order) and the same live tests (alive, the distance in
// float as Vector3.distance_to), so a query hands back the same creatures in the same order and every pick made
// from them is the same pick. The creature Dictionaries are the swarm's own (held, never copied).
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/basis.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/string_name.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <unordered_map>
#include <vector>

namespace godot {

class WingGrid : public RefCounted {
	GDCLASS(WingGrid, RefCounted)

protected:
	static void _bind_methods();

public:
	// Once: PG_CELL and PG_PAD.
	bool bind(double p_cell, double p_pad);
	// _pg_fresh's rebuild: every living creature of `active`, by the cell it stands in now. Returns the count kept.
	// `swarm`: whose _pos / _alive rows the creatures' positions and alive flags are read from (THE BETA STORE,
	// scripts/swarm_state.gd), now and at every query after (its buffers fetched each call: never held).
	int64_t build(const Array &active, Object *swarm);
	// _pg_near: the living ones within r of `at`.
	Array near(const Vector3 &at, double r) const;
	// _pg_nearest: the distance to the nearest living one within maxr of `at` (INF: none).
	double nearest(const Vector3 &at, double maxr) const;
	// near()'s count only (no Array built): the same walk and tests.
	int64_t count(const Vector3 &at, double r) const;

	// --- WINGPICK (wing_pick.cpp; THE BETA STORE, stage 3): the wing's per-BETA GDScript loops over this grid's
	// lookups, in one pass each over the store's arrays. Each mirrors its GDScript line for line (the same floats and
	// doubles in the same order, the engine's own sin / cos / asin / atan2).
	// Once: the per-kind half heights (KIND_I order) and the kind indices [grappler, destroyer, laser, tank].
	bool pick_bind(const PackedFloat64Array &half_h, const PackedInt32Array &kinds);
	// Wingman._pick_target's pool: those near One, then those near itself; over `cap`, every one within `close` of
	// `pos` kept and the rest set aside for the sample. Returns the pool's size, negative when the sample needs
	// its random number (drawn by the GDScript exactly when the old pick drew it).
	int64_t pick_pool(const Vector3 &lp, const Vector3 &pos, double r_lead, double r_self, int64_t cap, double close);
	// ...its candidates and their scores from that pool: [ids, scores, special]. `special`: the indices the
	// GDScript finishes itself (a Laser-class: THE SCREEN; an ace's Destroyer-class: THE CREST; a story's
	// Grappler-class), their scores left 0. f / v: Wingman._pick_native's layout.
	Array pick_score(const PackedFloat64Array &f, const Basis &hbi, const PackedVector3Array &v, const PackedInt32Array &hunt);
	// ...the keep and the tries: [ci, the best score but ci's, the k best indices in order (the first of equals)].
	PackedFloat64Array pick_top(const PackedFloat32Array &scores, int64_t tid, int64_t k) const;
	// Wingman._scan: [nearest to pos, nearest to lp, the threat's distance, its x, y, z, the grind's kite x, z].
	PackedFloat64Array scan(const Vector3 &pos, const Vector3 &lp, double calm_r, double engage_out, double kite_r, bool kite_on);
	// Wingman._stress_tick's crowd: [n, quad, mid x, y, z] of those within r not more than dy under pos.
	PackedFloat64Array crowd(const Vector3 &pos, double r, double dy) const;
	// near()'s count of the kinds in / not in `mask` (bit per KIND_I) that are also real (real_only).
	int64_t count_kind(const Vector3 &at, double r, int64_t kind_mask, bool real_only);

private:
	double cell = 150.0, pad = 25.0;
	StringName S_alive, S_pos, S_id;
	StringName S_det, S_ki, S_bl, S_fl, S_yaw, S_blobs, S_asleep, S_creatures, S_lift, S_sneak, S_rush_on;
	Variant V_sneak, V_rush_on, V_asleep, V_zero, V_false; // (the record keys as Variants, made once: no conversion a read)
	std::vector<double> half_h;
	int64_t k_grappler = 2, k_destroyer = 3, k_laser = 4, k_tank = 0;
	struct Ent {
		Dictionary c;
		int64_t id;
	};
	std::unordered_map<int64_t, std::vector<Ent>> cells;
	const std::vector<Ent> *at_cell(int64_t gx, int64_t gz) const;
	uint64_t sw_id = 0; // (the swarm's instance id: it may be freed between a build and a query)
	struct Rows {
		const Vector3 *pos = nullptr;
		const uint8_t *alive = nullptr;
		int64_t n = 0;
	};
	Rows rows() const;
	// (WINGPICK: every row a pick reads, and the formations' asleep flags, asked once each a call)
	struct Full {
		const Vector3 *pos = nullptr;
		const uint8_t *alive = nullptr;
		const uint8_t *det = nullptr;
		const uint8_t *ki = nullptr;
		const uint8_t *fl = nullptr;
		const int32_t *bl = nullptr;
		const float *yaw = nullptr;
		const double *lift = nullptr; // (Swarm._lift)
		int64_t n = 0;
		Array blobs;
	};
	Full full();
	bool real(const Full &rw, int64_t id);
	std::vector<int8_t> asleep_c; // per formation: -1 not asked this call, 0 awake, 1 asleep
	std::vector<const Ent *> pool_, keep_, rest_;
	std::vector<Ent> extra_;
	std::vector<int32_t> ids_;
	bool pool_split = false;
};

} // namespace godot
