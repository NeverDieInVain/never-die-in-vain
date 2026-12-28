// TracerCore: Weapons._move_tracers' per-round pass in C++ (scripts/weapons.gd "THE NATIVE TRACERS", perf 2026-11-05).
//
// A mirror of every round's flight numbers (pos, vel, life, age and what its tests read), index for index with
// Weapons._tracers (the Dictionaries stay the record every other script reads and writes). One call a tick (begin)
// flies the rounds from the last down, in the GDScript loop's order, as long as a round only flies: gravity, the step,
// the swarm's trace and the mass's (SwarmCore's own C++, called directly, the same calls with the same side effects),
// every other test's quick reject, its streak (the MultiMesh). The first round that hits or MIGHT hit anything, or
// needs a test only the GDScript has, is handed back (its index; its pos / vel / life / age written to its Dictionary
// first): Weapons._tracer_step runs it on the state the earlier rounds left, then resume() goes on after it. Every
// consequence is the GDScript's own; the order of everything with a side effect is the loop's.
//
// The quick rejects are conservative: a test answered "might" (inside a millimetre's band of a limit, or a cell with
// anything in it) hands the round over, so a round flown here is one the GDScript would only have flown. The step and
// the streak mirror the GDScript's float types (a GDScript float is a double, a Vector3's parts floats) exactly; the
// parity test (--tracer-parity: par_*) checks both, round by round.
#pragma once

#include <godot_cpp/classes/multi_mesh.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/variant.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <cstdint>
#include <vector>

namespace godot {

class SwarmCore;

class TracerCore : public RefCounted {
	GDCLASS(TracerCore, RefCounted)

protected:
	static void _bind_methods();

public:
	// Once: Weapons' / Swarm's / Props' / Misconduct's / Terrain's constants (Weapons._trn_start).
	bool bind(const Dictionary &p_params);
	// The tick: sync the mirror (new rounds read), fly from the last round down. The index of the first round for the
	// GDScript, or -1 (all flown).
	int64_t begin(const Array &p_tracers, double p_dt, const Dictionary &p_ctx, const PackedVector3Array &p_sk_c,
			const PackedFloat32Array &p_sk_r, int64_t p_sk_frame, bool p_ft_tried);
	// After _tracer_step(i): `gone` (removed) or its record read back; then on from i - 1. As begin.
	int64_t resume(int64_t p_i, bool p_gone, const PackedVector3Array &p_sk_c, const PackedFloat32Array &p_sk_r,
			int64_t p_sk_frame, bool p_ft_tried);
	// The hit cause the last round flown here set (Swarm.hit_cause), if any since the last take: else -1.
	int64_t take_cause();
	// (perf 2026-11-08) the round just handed over: [why, np, v, life, age, gh] as this pass worked them out (why 16: every
	// test before the ground / its life cleared, the GDScript can finish it without tracing again: Weapons._tracer_ground)
	Array take_hand();
	// The GDScript loop ran: the mirror is read afresh next time.
	void invalidate();

	// --tracer-parity: the GDScript loop runs; each round predicted first, then checked.
	void par_begin(const Array &p_tracers, double p_dt, const Dictionary &p_ctx);
	void par_predict(int64_t p_i, const PackedVector3Array &p_sk_c, const PackedFloat32Array &p_sk_r, int64_t p_sk_frame, bool p_ft_tried);
	void par_check(int64_t p_i, bool p_gone, bool p_quiet, int64_t p_cause, const Transform3D &p_streak, int64_t p_tree_calls); // (the streak _place_streak placed; Props.tree_calls' rise)
	// The trees' traces the rounds flown here ran (Props.tree_calls, --prof's count) since the last take.
	int64_t take_tree_calls();
	PackedInt64Array par_counts() const; // rounds compared, flown here alone, handed over, different; heights checked, exact
	String par_first() const;
	// --tracer-stats: the rounds flown here, then the rounds handed over by why (fly()'s why codes)
	PackedInt64Array stats() const;

private:
	struct R {
		Dictionary d;
		Vector3 pos, vel, start;
		double life = 0.0, age = 0.0, dmg = 0.0, splash = 0.0, pen = 0.0, sc = 0.0, cal = 2.4;
		double tl = 1.0; // (a round's "tl": its streak's length times this, the A-10's long ones; 2026-11-07)
		int64_t slot = -1, s0 = -1, s1 = -1;
		int pool = -1; // 0 the rifle pool, 1 the shell pool, -1 another (always handed over)
		bool mine = false, heavy = false, passed = true, paint = false, slug = false;
	};
	struct Step {
		Vector3 np, v;
		double life = 0.0, age = 0.0;
		int64_t cause = 0;
		int64_t tree = 0; // (a Props.trace_tree it'd have run, finding nothing)
		double gh = 0.0; // (Terrain.height at np, once fly() has it)
	};
	Step hand;
	int hand_why = -1;

	bool bound = false;
	// constants
	double CLINGER_LEAD = 5.0, COS_R = 1000.0, AP_PASS_R = 40.0, AP_R = 1.2, TALL_H = 19.0, MASS_H = 4.0, MASS_GRID = 512.0;
	double MASS_R = 3.5, MASS_CELL = 16.0;
	bool mass_exact = true; // (MASS_EXACT false: the footprint alone, as before: --tracer-mass-gd, the A/B)
	Dictionary mass_kinds; // kind -> Vector2(h, r): Swarm.KINDS
	Variant K_mxe, K_mx, K_id;
	Variant kind_of[5];
	// THE BETA STORE (Swarm._alive, scripts/swarm_state.gd): the creatures' alive flags by id, the swarm's own buffer,
	// fetched with the mass grid at the head of each pass (the array only grows while the swarm is being built).
	const uint8_t *alv = nullptr;
	const uint8_t *dtc = nullptr; // Swarm._det (detached), with it
	const uint8_t *kis = nullptr; // Swarm._ki (the kind's index)
	const Vector3 *ofs = nullptr; // Swarm._off (its place in its formation)
	int64_t alv_n = 0;
	void fetch_alive();
	Array blobs;
	double TALLEST = 26.0, TREE_BUBBLE2 = 25600.0, TREE_TOP = 32.0, TREE_CELL = 100.0, MC_GRID = 100.0, SUB = 12.5;
	int64_t SUB_N = 8;
	double EXPOSURE = 0.028, SHELL_EXPOSURE = 0.009, SLUG_EXPOSURE = 0.016, FADE_IN = 0.06, FADE_OUT = 0.3;
	int64_t CAUSE_RIFLE = 1, CAUSE_AP = 2, CAUSE_BLAST = 3;
	int64_t T_N = 1025;
	double T_HALF = 16000.0, T_CELL = 31.25;
	Variant K_slot, K_pool, K_pos, K_start, K_vel, K_life, K_age, K_dmg, K_splash, K_mine, K_heavy, K_pen, K_s0, K_s1;
	Variant K_passed, K_paint, K_slug, K_sc, K_cal, K_tl;

	// the mirror and the tick
	std::vector<R> rs;
	bool valid = false;
	Array tracers;
	double dt = 0.0;
	int64_t pending_cause = -1;
	// the tick's world (ctx)
	SwarmCore *core = nullptr;
	Object *swarm = nullptr;
	Object *terrain = nullptr;
	bool has_player = false, paint_live = false, has_props = false, mc_on = false, mc_due = false;
	Vector3 pp, view_vel;
	double tracer_w = 1.0;
	MultiMesh *mm_r = nullptr, *mm_s = nullptr;
	Variant pool_r, pool_s;
	Array clingers;
	Dictionary bld, mc_grid, mc_pk, mgrid;
	PackedByteArray broken;
	PackedFloat32Array p_yaw, p_hx, p_hz; // Props.prop_yaw / prop_hx / prop_hz: a building's turn and its footprint's half extents
	PackedFloat32Array mrect;
	Dictionary sub;
	Array solids;
	int64_t n_tree = 0;
	int64_t fort_n = 0, pf = 0, pfr = 0, mgrid_f = -100;
	PackedVector3Array sk_c, hl_c;
	PackedFloat32Array sk_r, hl_r;
	int64_t sk_frame = -1;
	bool ft_tried = false;
	// Terrain.height's inputs
	PackedFloat32Array t_heights, t_flat, t_farm;
	double road_a1 = 0, road_p1 = 1, road_a2 = 0, road_p2 = 1, road_ph = 0, road_x0 = 0, micro_step = 1.6, micro_z0 = 0, micro_z1 = 0;
	bool relief_on = false;

	// parity
	int64_t pn[4] = { 0, 0, 0, 0 };
	String pfirst;
	bool pred_quiet = false;
	Step pred;
	Transform3D pred_xf;
	int64_t gh_n = 0, gh_same = 0;

	bool read(R &r, const Dictionary &d) const;
	bool set_ctx(const Dictionary &c);
	void sync();
	void set_fort(const PackedVector3Array &c, const PackedFloat32Array &r, int64_t frame, bool tried);
	bool fly(const R &r, Step &s); // true: it only flies (s: where to); false: hand it over
	int64_t run(int64_t from);
	void commit(R &r, const Step &s);
	Transform3D streak(const R &r, const Step &s) const;
	double height(double x, double z) const;
	double micro(double x, double z, double base, double h, double fl, double g, double road, double adx) const;
	bool bld_any(const Vector3 &a, const Vector3 &b) const;
	bool mass_might(const R &r, const Vector3 &np, double gh) const;
	// (perf 2026-11-08: 98% of the rounds mass_strike looked at struck nothing) the formation's own cells, as
	// _mass_round / _mass_burst search them, read-only: a body it might strike (within the band) hands it over
	bool mass_cells_might(const Dictionary &b, double lx, double lz, double up, double splash) const;
	bool tree_might(const Vector3 &a, const Vector3 &b) const;
	void note(const String &what);
	// (--tracer-stats) why a round was handed over: 0 its pool / a marker, 1 a clinger, 2 the cosmetic limit, 3 the slug's
	// crack, 4 the swarm's trace, 5 the mass's height limit, 6 the mass grid's rebuild, 7 the mass's trace, 8 a building's
	// cell, 9 the trees' bubble, 10 the Fort-class's cache, 11 a Fort-class's sphere, 12 a Heavy Laser-class's, 13 the army's
	// grid rebuild, 14 an army cell, 15 low enough for mass_strike, 16 the ground / its life
	static constexpr int WHY_N = 17;
	int last_why = 0;
	int64_t whys[WHY_N] = {};
	int64_t n_flown = 0;
	// (--tracer-stats) the pass's own time by part, ns: the tick's context, the swarm's trace, the mass's, the buildings',
	// the rest of fly(), the streak (commit)
	bool prof = false;
	int64_t pns[6] = {};
	bool why(int k) {
		last_why = k;
		return false;
	}
};

} // namespace godot
