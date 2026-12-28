// LaserSight: the Laser-class's sight-line trace in C++ (scripts/laser_net.gd ceiling_from / near_d, perf 2026-11-05).
//
// Pure geometry, no state of LaserNet's own: the GDScript hands in the sites (eyes), the height field it traces
// (LaserNet._cover or Terrain.heights) and the numbers that shape the ceiling (max_range, earth_k, far_from,
// far_elev, near_skim_r) on every call. Everything around it (the chaff, which ceiling is which, the confirmed
// groups, the floor, the firing, the masks) stays in GDScript. Every float type and every sum's order is the
// GDScript's: all doubles; the height field's samples are float32 read as doubles; sin / exp / tan / smoothstep are
// the engine's own (UtilityFunctions), so the bits match whichever C runtime each was built with.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <unordered_map>
#include <vector>

namespace godot {

class LaserSight : public RefCounted {
	GDCLASS(LaserSight, RefCounted)

protected:
	static void _bind_methods();

public:
	// Once: LaserNet's constants (TRACE_N, TRACE_BUNCH, NEAR_EYE, NEAR_TGT, EARTH_R, ENVELOPE_H, ENVELOPE_L,
	// RANGE_FADE, RANGE_FADE_H, NEAR_EDGE) and Terrain's grid (N, HALF, CELL).
	bool bind(const Dictionary &p);
	// ceiling_from(L, x, z, coarse, chaff = false): the world height of the machine's top site L can't see at (x, z).
	// env = [max_range, earth_k, far_from, far_elev, near_skim_r]. INF past max_range.
	double ceil_one(const Vector3 &p_l, double x, double z, double coarse, const PackedFloat32Array &hts, const PackedFloat64Array &env);
	// The same for every site (one call per _ceiling): out[i] = ceil_one(sites[i], ...).
	PackedFloat64Array ceil_all(const PackedVector3Array &sites, double x, double z, double coarse, const PackedFloat32Array &hts, const PackedFloat64Array &env);
	// near_d(x, z): the flat distance to the nearest site (INF: none).
	double near_d(const PackedVector3Array &sites, double x, double z) const;

	// --- THE ORDNANCE (LaserNet.intercept: which charged Laser-class burns the shell at p; 2026-12-24) ---
	// The host's only: it reads the host's grid (Swarm._gin / _gk). Every array of the swarm's is fetched afresh at each
	// pick, so nothing here goes stale; kept are only the settings (once), the list of Laser-class (when it grows) and
	// each one's rest and TSF, told as they change.
	// Once: LaserNet's numbers for it (laser.fire's, a mod's or the game's) and Swarm's flag bits.
	bool ic_bind(const Dictionary &p);
	// Whose BETA, and the ids of its Laser-class in Swarm.lasers' order. own_shells: per one 0 lets ordnance by, 1 takes it,
	// 2 as the pick says; thru: 1 fires through its own kind.
	void ic_list(Object *swarm, const PackedInt32Array &ids, const PackedByteArray &own_shells, const PackedByteArray &thru);
	void ic_ready(int64_t id, double until); // it rests until then
	void ic_busy(int64_t id, double until); // it has a TSF over its line until then
	void ic_gap(int64_t blob, double until); // its group holds until then
	// The id of the one that burns it, -1 none. from: the first of the nearest to try (after a refusal of the script's own: the
	// chaff). wet: per Laser-class, still in the water (empty: none). flags: IC_*.
	int64_t ic_pick(const Vector3 &p, double r, double now, int64_t flags, int64_t from, const PackedByteArray &wet, const PackedInt32Array &stunned,
			const PackedFloat32Array &sight, const PackedFloat32Array &ground, const PackedFloat64Array &env);
	// The last pick's: [which of the nearest it was, how many there were, busy, recharging, asleep, below its line, masked]
	PackedInt32Array ic_report() const;

	enum { IC_ASLEEP = 1, IC_BUSY = 2, IC_OPEN = 4, IC_NO_MASK = 8, IC_NO_ENV = 16, IC_LOG = 32 };

private:
	struct Bodies; // (one pick's arrays: laser_sight.cpp)
	bool ic_bound = false;
	int64_t ic_tries = 4, bit_latched = 1, bit_sp = 0;
	double ic_eye = 6.0, m_top = 30.0, m_end = 320.0, m_step = 16.0, m_reach = 24.0, m_wide = 0.0, m_contact = 8.0, m_margin = 3.0;
	std::vector<double> k_r, k_h, k_c, k_m; // per kind: r + margin, h + margin, r + contact, h / 2
	ObjectID ic_sw;
	std::vector<int32_t> ic_ids;
	std::vector<uint8_t> ic_own, ic_thru;
	std::unordered_map<int32_t, double> ic_rdy, ic_bsy, ic_gp;
	std::vector<std::vector<int32_t>> ic_mass; // per formation: its BETA's ids (a BETA's formation never changes)
	int64_t ic_mass_n = 0;
	int32_t rep[7] = { 0, 0, 0, 0, 0, 0, 0 };
	double ground_at(const float *H, double x, double z) const;
	bool ic_masked(const Bodies &b, const float *ground, const Vector3 &eye, const Vector3 &target, int32_t self_id) const;

	bool bound = false;
	int64_t trace_n = 128;
	double bunch = 0.0, near_eye = 40.0, near_tgt = 30.0, earth_r = 6.37e6, env_h = 150.0, env_l = 1100.0, env_near_k = 1.0, env_sq_from = 0.0, env_sq_to = 0.0;
	double fade = 2000.0, fade_h = 800.0, near_edge = 300.0;
	int64_t gn = 0;
	double half = 0.0, cell = 1.0;
	// t(k) = u - bunch * sin(TAU * u), u = k / n, for k in 0..n-1, per n (the engine's sin, worked out once per n)
	std::unordered_map<int64_t, std::vector<double>> tabs;
	const std::vector<double> &table(int64_t n);
	double trace(const Vector3 &p_l, double x, double z, double coarse, const float *H, int64_t hn, const double *env, bool envelope = true);
};

} // namespace godot
