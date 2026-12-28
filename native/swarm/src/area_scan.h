// AreaScan: THE MISSIONS' QUESTIONS ABOUT THE BETA, in C++ over the store's arrays (THE BETA STORE stage 3,
// docs/beta_store_plan.md "AreaScan"; scripts/area_scan.gd is its GDScript face, with a client's fallback).
//
// The missions, THE SEAWALL, the wave director and the evacuation asked the same few things by walking hundreds of
// BETA records in GDScript: is any awake BETA near this point (Swarm.nearest_active), which ones (Swarm.near), how
// many of a formation are alive / still in its mass / Destroyer-class, where its living are. Here each is one pass
// over Swarm's per-id arrays (_pos, _alive, _det, _bl, _ki: scripts/swarm_state.gd), their buffers fetched afresh
// every call (never held), and the answer is an id or a packed result.
//
// Two lists of ids are kept:
//   - the ACTIVE list: Swarm._active's ids in its order (sync(), read through the records once; fresh() tells whether
//     the list changed since: its size and its last record);
//   - each FORMATION's ids: from _bl, in id order, which is the order of blob["creatures"] (a BETA's formation never
//     changes after the spawn, and ids are never reused: the index only ever grows).
// Every walk is in the GDScript's order with the GDScript's arithmetic (a float Vector3.distance_to where it used
// one, doubles where it squared components), so a "nearest" picks the same BETA and a sum adds up the same.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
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

class AreaScan : public RefCounted {
	GDCLASS(AreaScan, RefCounted)

protected:
	static void _bind_methods();

public:
	// Whose arrays (a new swarm: every list dropped).
	bool bind(Object *swarm);

	// --- the active list ---
	// Swarm._active's ids, in its order. Returns how many.
	int64_t sync(const Array &active);
	// The list as it was at sync()? (its size and its last record's id)
	bool fresh(const Array &active) const;
	// Swarm.nearest_active: the id of the nearest living one within r of p (3D, a float distance), -1 none.
	int64_t nearest(const Vector3 &p, double r) const;
	// Swarm.near: the ids of the living ones within r of p (3D), in the list's order.
	PackedInt32Array near(const Vector3 &p, double r) const;
	// near()'s count.
	int64_t near_count(const Vector3 &p, double r) const;
	// The nearest living one within r of p on the map (x, z; doubles), -1 none. kinds: a bit per kind index
	// (1 << Swarm.K_*) of the kinds that count, 0 all.
	int64_t nearest_flat(const Vector3 &p, double r, int64_t kinds) const;
	// SeawallSite._gun_aim: the nearest living one within r of p on the map that stands more than min_out m out along
	// (nx, nz) and inside the arc (out * out > arc2 * d2); -1 none.
	int64_t nearest_arc(const Vector3 &p, double r, double nx, double nz, double min_out, double arc2) const;
	// The living ones within r of p on the map (x, z; doubles), of those kinds: how many.
	int64_t flat_count(const Vector3 &p, double r, int64_t kinds) const;
	// ...and their ids, in the list's order.
	PackedInt32Array flat_ids(const Vector3 &p, double r, int64_t kinds) const;
	// For many points at once: 1 where a living one stands within r (3D, as nearest()).
	PackedByteArray any_near(const PackedVector3Array &pts, double r) const;
	// The living ones of those kinds: their ids, in the list's order (0: all kinds).
	PackedInt32Array alive_ids(int64_t kinds) const;

	// --- the stale grid (EvacStops._grid_build / near_beta) ---
	// The living ones of the list bucketed by the cell they stand in now. Returns how many.
	int64_t grid_build(double cell);
	// near_beta: the nearest living one within r of p (x, z) off the grid as it was built; -1 none.
	int64_t grid_nearest(const Vector3 &p, double r) const;

	// --- a formation's own ---
	// [all, alive, alive in the mass, alive broken off, alive Destroyer-class, dead not Laser-class, alive Laser-class]
	PackedInt32Array blob_tally(int64_t bi);
	// One column of it.
	int64_t blob_col(int64_t bi, int64_t col);
	// The same for several, 7 a formation, one after the other.
	PackedInt32Array blobs_tally(const PackedInt32Array &bis);
	// Its living, of those kinds (0 all), as ids, in its order.
	PackedInt32Array blob_alive_ids(int64_t bi, int64_t kinds);
	// The sum of its living broken-off ones' positions (float adds, in its order).
	Vector3 blob_hunt_sum(int64_t bi);
	// Its living within r (flat, FlightNav.flat's float) of `at`: one broken off by where it stands, one in the mass
	// by the formation's `bp`. How many.
	int64_t blob_near(int64_t bi, const Vector3 &bp, const Vector3 &at, double r);
	// The least of that same distance over its living (INF: none alive).
	double blob_nearest_d(int64_t bi, const Vector3 &bp, const Vector3 &at);
	// Any alive at all (the first found).
	bool blob_live(int64_t bi);
	// Any alive still in its mass.
	bool blob_massed(int64_t bi);
	// The living of every formation that is flagged awake (awake[bi] != 0): Swarm.awake_count.
	int64_t awake_count(const PackedByteArray &awake);

private:
	uint64_t sw_id = 0;
	StringName S_pos, S_alive, S_det, S_bl, S_ki, S_id;
	struct Rows {
		const Vector3 *pos = nullptr;
		const uint8_t *alive = nullptr;
		const uint8_t *det = nullptr;
		const int32_t *bl = nullptr;
		const uint8_t *ki = nullptr;
		int64_t n = 0;
		// (the arrays themselves, held for the call: their buffers can't go while we read)
		PackedVector3Array a_pos;
		PackedByteArray a_alive, a_det, a_ki;
		PackedInt32Array a_bl;
	};
	bool rows(Rows &r) const;

	std::vector<int32_t> act; // the active list's ids
	int64_t act_last = -1;

	double g_cell = 64.0;
	std::unordered_map<int64_t, std::vector<int32_t>> cells;

	std::vector<std::vector<int32_t>> blob_ids; // formation -> its ids
	int64_t indexed = 0; // ids [0, indexed) are in blob_ids
	void index(const Rows &r);
	const std::vector<int32_t> *of_blob(const Rows &r, int64_t bi);
	void tally(const Rows &r, const std::vector<int32_t> *v, int32_t *out) const;
};

} // namespace godot
