// SwarmCore: the host's per-creature swarm step in C++ (docs/native_swarm.md).
//
// The swarm's state stays where it was (scripts/swarm.gd): the creature Dictionaries every other script reads
// and the struct-of-arrays (packed arrays by creature id). The core reads and writes those in place: the packed
// arrays through their buffers (fetched each tick, again after any call back into GDScript that may resize one),
// the Dictionaries through the Dictionary API. What runs rarely (an attack starting, a leap, a swing, a contact
// with a pilot, a chunk migration, the grid's cell change, the debug prints) is the GDScript's own function,
// called back (the _nx_* functions and the rest named in the .cpp): the two modes share that code.
//
// Every float sum mirrors the GDScript's types (a GDScript float is a double, a Vector3's components floats)
// and order, and sin / cos / atan2 are the engine's own (UtilityFunctions), so the two steps agree bit for bit
// (the parity test, --swarm-parity).
#pragma once

#include "movement.h"

#include <godot_cpp/classes/multi_mesh.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/string_name.hpp>
#include <godot_cpp/variant/variant.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/color.hpp>
#include <godot_cpp/variant/transform3d.hpp>

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <mutex>
#include <thread>
#include <unordered_map>
#include <vector>
#include <vector>

namespace godot {

template <typename T>
struct Arr {
	T *p = nullptr;
	int64_t n = 0;
	T &operator[](int64_t i) { return p[i]; }
};

// --- THE GAME ACROSS CORES (docs/multicore_plan.md): a pass split over threads ---
// A worker never calls GDScript, never touches a MultiMesh and never writes a creature's Dictionary: what its BETA
// would have called, drawn or written is queued (MtOp) and replayed on the main thread after the join, in BETA order.
struct MtSnap { // a BETA's slots in the arrays the passes write (put back when its step can't finish on a worker; --swarm-thread-verify)
	int64_t id = -1;
	Vector3 cps;
	float thk = 0, lod = 0, yw = 0, ga0 = 0, ga1 = 0, gv0 = 0, gv1 = 0;
	double nd = 0, cd = 0, vv = 0, gzs = 0, lft = 0, dwuv = 0, dcdv = 0, tvv = 0;
	int32_t fx = 0;
	uint8_t goal = 0, fl = 0, vhc = 0;
};
struct MtOp {
	uint8_t kind = 0, flag = 0;
	int32_t px = -1, py = -1; // into the kind's payload lists
	int64_t id = -1;
};
struct MtOv { // a Dictionary write of the BETA being stepped, not made yet
	const Variant *key = nullptr;
	bool erased = false;
	Variant val;
};
struct MtPilot { // a target as the pass began (the workers' p_alive / p_agl ...)
	bool alive = false, downed = false, latched = false, foot = false;
	double agl = 0.0;
	Vector3 sim_pos;
	int64_t slot = 0;
	// its row of the target cache (Swarm._tpx / _tpz / _tw / _twd / _tpil): the workers' target scan reads these rows,
	// one stream of this class's own memory
	double px = 0.0, pz = 0.0, w = 1.0, wd = 1.0;
	bool pil = false;
	// which object it is, as its Variant holds it (a worker finds a BETA's story prey among the targets by these: reading
	// the prey as a Variant, or Array.find, is a count up and down on the one object from every thread)
	bool isobj = false;
	uint64_t o0 = 0, o1 = 0;
};
// A pass thread's own copies of the Dictionary keys it reads with. The engine copies a key on every Dictionary read (a
// count up and down on the key's String): the same String from six threads was a cache line going round all of them, a
// split step several times the cost of the whole. Each thread's keys are Strings of its own.
struct alignas(64) MtKeys {
	const Variant *m[64] = {};
	Variant own[64];
};
struct alignas(64) MtCtx { // one contiguous range's work (on its own cache lines: another thread works the next one)
	std::vector<MtOp> ops, cur; // done; the BETA being stepped
	std::vector<Transform3D> xfs;
	std::vector<Color> cols;
	std::vector<Vector3> vecs;
	std::vector<Dictionary> dcs;
	std::vector<Variant> vals;
	std::vector<const Variant *> keys;
	std::vector<MtOv> ov;
	std::vector<MtSnap> before, after; // (--swarm-thread-verify)
	MtSnap snap;
	size_t m_xfs = 0, m_cols = 0, m_vecs = 0, m_dcs = 0, m_vals = 0;
	bool abort = false;
	int64_t pi = -1; // the target the BETA being stepped is on (into the pilots' snapshot)
	int64_t cur_id = -1; // the BETA being stepped (cid(): its id without a Dictionary read)
	int64_t glided = 0, stepped = 0, walled = 0, deferred = 0;
	// the formation last read (its Dictionary read once a run of its BETA, not once a BETA: every read is a count up and
	// down on the one Dictionary, from every thread)
	int64_t b_bi = -1;
	Vector3 b_av, b_vel, b_pos;
	bool b_eng = false;
	double us = 0.0; // how long the range took
	void clear() {
		ops.clear(), cur.clear(), xfs.clear(), cols.clear(), vecs.clear(), dcs.clear(), vals.clear(), keys.clear(), ov.clear();
		before.clear(), after.clear();
		abort = false;
		pi = -1;
		glided = stepped = walled = deferred = 0;
		cur_id = -1;
		b_bi = -1;
		us = 0.0;
	}
};

class SwarmCore : public RefCounted {
	GDCLASS(SwarmCore, RefCounted)

protected:
	static void _bind_methods();

public:
	SwarmCore();
	~SwarmCore();

	// Once, after the swarm is built: the swarm, the Terrain singleton and the swarm's constants (_native_params).
	bool bind(Object *p_swarm, Object *p_terrain, const Dictionary &p_params);
	// Once a tick, before step / separate: the arrays' buffers and the tick's numbers.
	void begin_tick();
	// update()'s per-creature loop (the think-rate LOD, the glide, _behave). Returns the creatures stepped.
	int64_t step(double p_dt);
	// --half-ai (docs/half_rate.md): the swarm's tick is every second physics tick, with both ticks' time; glide(dt) on the
	// tick between carries every BETA near a human on along its last step's velocity, so it still moves every tick.
	void set_half(bool p_on) { half = p_on; }
	int64_t glide(double p_dt);
	// _separate(dt) without the slots' timer (update() runs _assign_slots first).
	void separate(double p_dt);
	// Swarm._sturdy_push's tests (perf pass 2026-12-05): every BETA in the given cells overlapping a sturdy block, as flat
	// [c, block, push] triples in push order (the GDScript applies them). Swarm._st_hits_gd is the same; --sturdy-parity compares.
	Array sturdy_hits(const Array &p_keys, const Dictionary &p_grid, const Dictionary &p_cells, const PackedFloat32Array &p_sc, const PackedByteArray &p_broken, const PackedFloat64Array &p_rk);
	// Swarm._st_apply for every contact sturdy_hits found, in order (stage 2: 1.5 ms a tick of GDScript through THE SEAWALL's
	// breach): the push onto the ground, a Destroyer-class's brake and swing off the face, its grid cell / drawing.
	// Returns how many Destroyer-class were put back out (Swarm.d_walled).
	int64_t sturdy_apply(const Array &p_hits, const PackedFloat32Array &p_sc, double p_brake, double p_quiet2, bool p_every);
	// --- THE GAME ACROSS CORES, stage 1 (docs/multicore_plan.md; swarm_core.cpp "THE GAME ACROSS CORES") ---
	// on: sturdy_push_mt (and, with step, step_mt) split their work over the passes' threads; off, they are the unsplit
	// passes. verify: each split pass is run again as one range on this thread from the same state and compared exactly.
	// threads: the threads a pass is spread over, the calling one included (1: none of its own).
	void set_mt(bool p_on, bool p_verify, int64_t p_threads, bool p_step);
	// The passes' threads woken ahead of the step (Swarm.update, a few lines before it): awake and waiting when it opens.
	void mt_wake();
	// step(), its BETA split over the threads: each steps from the state as the pass began (the targets as they were then,
	// its random draws its own); a BETA whose step would call into GDScript is put back and stepped on the main thread
	// after the join; the grid / chunk / MultiMesh calls are replayed there in the active list's order.
	// more: another split pass follows this tick (the building push): the passes' threads stay awake for it.
	// step() itself unless set_mt's `step` is on (measured a loss: docs/multicore_plan.md).
	int64_t step_mt(double p_dt, bool p_more);
	// sturdy_hits + sturdy_apply in one, the cells split over the threads.
	int64_t sturdy_push_mt(const Array &p_keys, const Dictionary &p_grid, const Dictionary &p_cells, const PackedFloat32Array &p_sc, const PackedByteArray &p_broken, const PackedFloat64Array &p_rk, double p_brake, double p_quiet2, bool p_every);
	// Since the last call: {passes, split, verified, different, first, betas, deferred, ops, ranges, ranges_main,
	// work_us (every range's own time, summed over the threads), take_us / wait_us (the calling thread working ranges,
	// then waiting for the rest)}.
	Dictionary mt_stats();
	// The last step_mt / sturdy_push_mt: us from the split to the join, and us replaying the queues on the main thread
	// (--cpuprof: swarm.step.fork / .replay, sep.st_fork / st_replay).
	double get_mt_fork_us() const { return mt_fork_us; }
	double get_mt_replay_us() const { return mt_replay_us; }
	// Parity (--swarm-parity): one creature's _behave in the shadow mode: no call back into GDScript (the creature
	// is left where it got to and "" returned is replaced by the callback's name: the GDScript's own step takes it from
	// there; the grid / draw calls at its end are only noted).
	String behave_shadow(const Dictionary &p_c, int64_t p_id, double p_dt);
	// Parity: the separation in the shadow mode (its _place / _gput noted, not called).
	String separate_shadow(double p_dt);
	// Parity: the loop's think rate for one creature (as step() picks it).
	int64_t every_of(const Dictionary &p_c, int64_t p_id);
	// "" while every array the core writes through is still the swarm's own buffer; else the first that moved.
	String check_arrays();
	int64_t get_glided() const { return glided; }
	String get_noted() const { return noted; } // (parity: the grid / draw calls the last shadow only noted)

	// --- THE ROUNDS' TRACE (Swarm.trace / _trace_mass, docs/native_swarm.md "The trace"): Weapons' rounds, every tick ---
	// Once, after bind: the trace's constants (_native_trace_params).
	bool trace_bind(const Dictionary &p_params);
	// Swarm.trace's grid walk (_trace_cell, _trace_one, _d_enter): the first creature the segment a -> b (dir, len:
	// the GDScript's own b - a, normalised) passes through, or {}; get_tr_t() is how far along (INF: nothing).
	Dictionary trace(const Vector3 &p_a, const Vector3 &p_b, const Vector3 &p_dir, double p_len, double p_rr, int64_t p_s0, int64_t p_s1);
	// _trace_mass's walk over its candidate formations (`cands`, the coarse grid's, picked in GDScript).
	Dictionary trace_mass(const Vector3 &p_a, const Vector3 &p_b, const Vector3 &p_dir, double p_len, double p_rr, int64_t p_s0, int64_t p_s1, const Array &p_cands);
	double get_tr_t() const { return tr_t; }
	// --prof: where the step's time goes (the calls back by name, the arrays' refetch, the pilots' reads, behave):
	// {name: [us, calls]} since the last call, then zeroed.
	void set_prof(bool p_on) { prof_on = p_on; }
	Dictionary take_prof();
	// THE ROAD RAILS (scripts/road_rails.gd, the Developer 2026-12-10): each city's big roads as RoadRails worked them out
	// ([Rect2i cells, ax1, ax2, pull, on, roof] per city), its NEAR and CityNav.CLEAR; behave's `to` turned down them.
	void set_rails(const Array &p_fields, double p_cell, double p_near, double p_clear);
	int64_t get_railed() const { return railed.load(); }

	// --- THE SEAWALL's pass (wall_pass.cpp: SeawallSite.swarm_pass in C++, the Tank-class on the wall and the rest) ---
	// Once the wall's built (SeawallSite.wall_pass): the site, its segments, grid, guns and constants (_nw_params).
	bool wall_bind(Object *p_site, const Dictionary &p_params);
	// Every tick after step / separate (same tick's buffers).
	void wall_pass(double p_dt);

private:
	struct RailField {
		int32_t x0 = 0, z0 = 0, nx = 0, nz = 0;
		std::vector<float> a1, a2, pl;  // (x, z pairs per cell)
		std::vector<uint8_t> on;
		double roof = 0.0;
	};
	std::vector<RailField> rails;
	double rail_cell = 16.0, rail_near = 140.0, rail_clear = 6.0;
	std::atomic<int64_t> railed{ 0 };
	bool rail_way(double x, double z, double y, double gx, double gz, double bias, double &ox, double &oz) const;

	// --- THE GAME ACROSS CORES (swarm_core.cpp "THE GAME ACROSS CORES") ---
	bool mt_on = false, mt_verify = false, mt_step = false;
	bool mt_raw_ok = false; // an Object Variant's bytes are where mt_pilots reads them (checked at bind)
	int64_t mt_max = 6; // the threads a pass is spread over, the calling one included
	// the pass being run: its kind, its length, its ranges and where each range's work goes
	int mt_kind = 0;
	int64_t mt_n = 0, mt_chunks = 1;
	std::vector<MtCtx> *mt_cur = nullptr;
	std::vector<MtCtx> mt_ctx, mt_ref; // the split pass's ranges; (verify) the same pass as one range
	double mt_wall_t = 0.0, mt_dt = 0.0, mt_gr2 = 0.0;
	std::vector<MtPilot> psn; // the targets as the step's pass began ([tn]: the vanguard's stand-in)
	Arr<double> tagl, tpy; // Swarm._tagl / _tpy / _tst: a target's height above the ground, its sim_pos.y, its downed / latched bits
	Arr<uint8_t> tst;
	StringName S_tagl, S_tpy, S_tst, N_phase;
	Variant K_rect;
	// (the sturdy pass's arguments, for its ranges)
	const Array *st_keys = nullptr;
	const Dictionary *st_grid = nullptr, *st_cells = nullptr;
	const float *st_sc = nullptr;
	const uint8_t *st_br = nullptr;
	const double *st_rk = nullptr;
	int64_t st_nsc = 0, st_nbr = 0, st_nrk = 0;
	double st_brake = 0.0, st_quiet2 = 0.0, st_tps = 60.0;
	bool st_every = false;
	// stats (mt_stats) and the last pass's laps
	int64_t ms_passes = 0, ms_split = 0, ms_verified = 0, ms_diff = 0, ms_betas = 0, ms_deferred = 0, ms_ops = 0;
	int64_t ms_ranges = 0, ms_ranges_main = 0;
	double ms_work_us = 0.0, ms_take_us = 0.0, ms_wait_us = 0.0;
	String ms_first;
	double mt_fork_us = 0.0, mt_replay_us = 0.0;
	// The passes' own threads (mp_*). A pass's ranges are taken one at a time by whoever is free, the calling thread
	// included, so a pass never waits for a thread to wake (Godot's WorkerThreadPool cost 0.1-0.2 ms a pass in its wake
	// and join: more than a pass takes). mp_state is (the pass's number << 32) | the next range to take; 0xFFFFFFFF in the
	// low half: no pass open (a pass is set up only while none is). A thread sleeps between passes unless the pass before
	// said to spin for the next (mp_spin_us: the step's passes only).
	std::vector<std::thread> mp_th;
	std::vector<MtKeys> mp_keys; // (one a thread)
	std::mutex mp_mx;
	std::condition_variable mp_cv;
	std::atomic<uint64_t> mp_state{ 0xFFFFFFFFull };
	std::atomic<int64_t> mp_chunks{ 1 };
	std::atomic<int32_t> mp_done{ 0 }, mp_asleep{ 0 }, mp_spin_us{ 0 };
	std::atomic<bool> mp_quit{ false };
	uint32_t mp_pass = 0;
	int32_t mt_spin_next = 0; // the spin a thread is given after the pass about to open (mt_run)
	void mp_start(int64_t threads);
	void mp_stop();
	void mp_worker_main(int64_t i);
	void mp_worker();
	void mp_take(bool main);
	void mp_notify();
	void mt_run(int64_t chunks, std::vector<MtCtx> &ctxs);
	void mt_pass(int kind, int64_t n, int64_t chunks);
	void mt_chunk(MtCtx &x, int64_t i0, int64_t i1);
	void mt_replay(MtCtx &x);
	void mt_compare(int kind);
	void mt_pilots();
	const MtCtx *mt_blob(MtCtx *x, int64_t bi);
	MtSnap mt_take(int64_t id);
	void mt_put(const MtSnap &s);
	void mt_begin(MtCtx &x, int64_t id);
	void mt_commit(MtCtx &x, const Dictionary &c);
	void mt_cancel(MtCtx &x);
	bool mt_stopped();
	bool step_one(Dictionary &c, int64_t id, double dt, double gr2);
	bool step_one_impl(Dictionary &c, int64_t id, double dt, double gr2);
	bool glide_one(Dictionary &c, int64_t id, double dt, double gr2);
	bool half = false;
	void st_cell(const Variant &key, MtCtx &x);
	int64_t st_apply_one(Dictionary &c, int64_t id, int64_t bid, const Vector3 &push);
	// a creature's Dictionary, through the worker's pending writes (on the main thread: the Dictionary itself)
	bool dhas(const Dictionary &c, const Variant &k);
	Variant dget(const Dictionary &c, const Variant &k, const Variant &def);
	Variant dat(Dictionary &c, const Variant &k);
	void dset(Dictionary &c, const Variant &k, const Variant &v);
	void derase(Dictionary &c, const Variant &k);
	// the grid / chunk / MultiMesh calls: made (main thread), noted (the shadow) or queued (a worker)
	void q_gput(Dictionary &c, int64_t id, const Vector3 &p);
	void q_gdel(int64_t id);
	void q_place(Dictionary &c, bool far);
	void q_xf(int64_t id, const Transform3D &t, int flags);
	void q_cd(int64_t id, const Color &col, int flags);

	// --- THE SEAWALL's pass (wall_pass.cpp) ---
	Object *wsite = nullptr;
	bool w_bound = false;
	std::vector<double> w_ax, w_az, w_bx, w_bz, w_nx, w_nz, w_len, w_mx, w_mz; // segments: ends, sea normal, length, middle
	std::vector<double> w_gx, w_gz; // guns
	std::vector<int32_t> w_sg0, w_sg; // guns of segment k: w_sg[w_sg0[k] .. w_sg0[k + 1])
	std::unordered_map<int64_t, int32_t> w_cell; // grid cell -> index into w_c0
	std::vector<int32_t> w_c0, w_cseg;
	PackedByteArray w_broken, w_galive;
	std::vector<int32_t> w_hole;
	int64_t w_hole_gen = -1;
	std::vector<int32_t> w_gcnt, w_gcnt_nx;
	std::vector<double> w_maul;
	std::vector<int64_t> w_sk, w_lb; // per creature id: skipped to tick; pressed to a face at breach gen
	std::vector<Vector3> w_lp;
	std::vector<double> w_sqx, w_sqz;
	std::vector<int32_t> w_si;
	int64_t w_tick = 0, w_breach_gen = 0;
	bool w_pour = false, w_said_climb = false, w_first[5] = {};
	double w_clock = 0.0, w_top = 66.0, w_hw = 20.0;
	double W_ARC_LO, W_ARC_HI, W_ARC_CX, W_ARC_CZ, W_ARC_PAD, W_CELL, W_CLIMB_REACH, W_CLIMB_S, W_CLIMB_CODE, W_TANK_WALK_V;
	double W_TANK_FALL_G, W_TANK_DRAW, W_TANK_RUN_V, W_GUN_TEAR_R, W_GUN_UP_S, W_GUN_WRECK_S, W_VMAX, W_SEG_KEEP;
	double W_POUR_THRU_V, W_POUR_EXIT, W_POUR_SLIDE_V, W_BUTT_EVERY, W_BUTT_BACK, W_BUTT_REAR, W_BUTT_STRIKE;
	double W_P_GUN, W_P_PROWL, W_P_REGUN, W_LANE, W_EDGE_SPREAD, W_PEER0, W_PEER1, W_PROWL0, W_PROWL1, W_PAUSE0, W_PAUSE1;
	double W_SPEED0, W_SPEED1, W_WEAVE, W_LEAP_H0, W_LEAP_H1, W_LEAP_UP, W_DOWN_S, W_LAND_OFF, W_D_VAT, W_D_WIND_T;
	int64_t W_GUN_SEGS, W_SKIP_MAX, W_SLIDE_SEGS, W_GUN_CROWD;
	std::vector<double> w_spot_out, w_spot_up;
	std::vector<uint8_t> w_spot_face;
	Variant KW_wfall, KW_wtp, KW_wclimb, KW_wdraw, KW_wr, KW_wsp, KW_wln, KW_wph, KW_wgk, KW_wtg, KW_wpk, KW_wga, KW_wgc;
	Variant KW_feed, KW_wgun, KW_wlv, KW_wfp, KW_wfs, KW_wcd, KW_wface, KW_air, KW_wram, KW_wbutt, KW_wbash, KW_wcoil;
	StringName WS_broken, WS_galive, WS_pour, WS_bgen, WS_clock, WC_first, WC_climb, WC_wreck, WC_maul, WC_landed, WC_ram;
	StringName WC_butt, WC_end_wind, WC_release, WC_bash, WC_coil;
	void w_refresh();
	void w_grow(int64_t id);
	void w_skip(int64_t id, double margin, double dt);
	int64_t w_hole_near(int64_t si);
	void w_lift(Dictionary &c, bool on_face);
	void w_off_gun(Dictionary &c);
	int64_t w_gun_pick(int64_t si, double px, double pz);
	void w_tank_pick(Dictionary &c, double px, double pz, int64_t si, double hw, int64_t r);
	void w_step(Dictionary &c, double &px, double &pz, double tx, double tz, double d, double spd, double dt);
	void w_tank_top(Dictionary &c, int64_t id, double px, double pz, int64_t si, double hw, double dt);
	void w_tank_leap(Dictionary &c, double px, double pz, int64_t si);
	void w_tank_fall(Dictionary &c, double dt);

	// --- the ground (movement.h): the heightmap's, or later a tunnel provider ---
	struct HeightfieldMover : MovementProvider {
		SwarmCore *core = nullptr;
		double ground(int64_t p_id, double p_x, double p_y, double p_z, bool p_step) override {
			return p_step ? core->height_inline(p_x, p_z) : core->height_terrain(p_x, p_z);
		}
	};
	HeightfieldMover heightfield;
	MovementProvider *mover = nullptr;

	// --- the swarm and what it holds ---
	Object *sw = nullptr;
	Object *terrain = nullptr;
	bool bound = false;

	Arr<uint8_t> fl, goal, ki, gin, tpil, tm, vrole, ag;
	Arr<float> thk, lod, gv, ga, rgx, rgz, rc, vspd, tlk, th, tflat, tfarm, road;
	Arr<double> nd, cd, tpx, tpz, tw, twd, kspeed, kr, kh, kturn;
	Arr<int32_t> bl, idx, atk, tslot;
	Arr<int64_t> gk;
	Arr<Vector3> bpos;
	// THE BETA STORE, slice 1a (docs/beta_store_plan.md; Swarm._pos / _alive, scripts/swarm_state.gd): every creature's
	// position and alive flag by id, the swarm's own buffers like the arrays above (fetched with them, soa_gen). The
	// creature Dictionaries have no "pos" / "alive" key any more.
	Arr<Vector3> cps;
	Arr<uint8_t> alv;
	Arr<float> yw; // (slice 1b) Swarm._yaw: read back as the float it was rounded to, as the GDScript reads it
	Arr<uint8_t> dtc; // Swarm._det (detached)
	Arr<Vector3> ofs; // (slice 1c) Swarm._off: its place in its formation. Its kind is ki, its formation bl (above)
	StringName S_cps, S_alv, S_yw, S_dtc, S_ofs;
	// STAGE 2: the draw slot. Its chunk's MultiMesh and slot are mmv / idx (above: the slot itself now, not a mirror);
	// the far one ffv / fis (Swarm._ffv / _fi), its seed and looks code phs (Swarm._ph).
	Array ffv;
	Arr<int32_t> fis;
	Arr<double> phs;
	StringName S_ffv, S_fis, S_phs;
	// STAGE 2 (3): its speed vv (Swarm._v; vhc: it has charged, the old c.has("v")), its gait / pose code gzs (_gz), its lift
	// off the ground lft (_lift). 64-bit, as the Dictionary's floats were.
	Arr<double> vv, gzs, lft;
	Arr<uint8_t> vhc;
	StringName S_vv, S_vh, S_gzs, S_lft;
	// STAGE 2b: the presence keys as bits of fx (Swarm._fx: X_INERT, X_LP, X_SP ...: swarm_core.cpp) and their values
	// (lpv: a vanguard Destroyer-class's goal, Swarm._lpv).
	Arr<int32_t> fx;
	Arr<Vector2> lpv;
	Arr<double> dwuv; // a Destroyer-class's wind-up left, s (Swarm._dwu, with X_DWU)
	Arr<uint8_t> clw; // a Grappler-class's claws lost (Swarm._cl)
	Arr<double> dcdv, pstv, tvv; // its dash cooldown, reel-until clock and turn signal (Swarm._dcd / _pst / _tv, with X_DCD / X_PST / X_TV)
	StringName S_fx, S_lpv, S_dwuv, S_clw, S_dcdv, S_pstv, S_tvv;
	int64_t cid(const Dictionary &c) const; // (a creature's row, where no id is at hand)
	Array mmv, tobj, blobs, active, sep_g, sep_t, dact, danc;
	// STAGE 4: each creature's chunk Dictionary (Swarm._chv, was c["ch"])
	Array chv;
	StringName S_chv;
	Array xfm, cdm;  // Swarm._xfm / _cdm: what each creature's chunk slot was last given (every slot write here keeps them too)
	Dictionary slots, slot_p, trace_ids;
	PackedVector3Array humans;

	// per tick
	double herd_t = 0.0, bt = 0.0, zoom_mag = 1.0;
	int64_t tick = 0, tn = 0, soft_n = 0;
	bool attn_on = true, glide_on = true, trelief = false, grapp_log = false, new_look = true, dlog = false, herd_log = false;
	bool trace_on = false, flat_empty = true;
	double micro_step = 1.0, micro_z0 = 0.0, micro_z1 = 0.0;
	double road_a1 = 0, road_p1 = 1, road_a2 = 0, road_p2 = 1, road_ph = 0, road_x0 = 0;
	int64_t glided = 0;

	// shadow (parity) mode
	bool shadow = false;
	String aborted;
	String noted;

	// --- constants (from swarm.gd's _native_params: one place to tune them) ---
	double LOD_CLOSE, LOD_NEAR, LOD_FAR, D_ACTIVE_R, GLIDE_R, D_CHARGE_R, D_VG_ARRIVE, D_BLOCK_T, D_BLOCK_DECAY;
	double SHIELD_BREAK, SHIELD_D_BREAK; // THE SHIELDS (Swarm._nx_shield)
	int64_t LOD_BUSY, GLIDE_NO;
	double ATTN_LOSE_R[5], ATTN_RUSH[5], ATTN_PICK_R[5], ATTN_CREEP_V[5], HERD_SETTLE[5];
	double T_RING_MIN, T_RING_MAX;
	double ATTN_FLANK_R, HANG_D, LEAP_EAGER_X, LEAP_EAGER_Y, LEAP_NERVE_D, ATTN_LEAP_D, LEAP_MIN_D, LEAP_HIGH_AGL;
	double ATTN_LEAP_RATE, LEAP_RISE_MAX, LATCH_R, BODY_Y, G_CONTACT_R, SWING_START_AGL, BT_WRAP, G_GUARD_ADV;
	double G_GUARD_HOLD, G_SLOT_SETTLE, ATTN_CREEP_STOP, ATTN_CREEP_MAX, ATTN_LEAD, ATTN_GAIN, ATTN_D_HOME, D_WIND_V;
	double D_WEAVE_NEAR, D_WEAVE_DEG, D_SWING_T, D_BLOCK_SWING, D_CRAWL, D_CHARGE_ARC, ATTN_D_TURN_K, ATTN_D_BRAKE_K;
	double D_CRUSH_V, LASER_FOLLOW_V, LASER_TURN, G_BRACE_Z, G_PIN_Z, G_RUN_Z, RAM_AGL;
	double DI_BRAKE, DI_TURN, DI_TURN_SLOW, DI_H, DI_LEN, DI_R, DI_SPEED;
	double D_MX_A, D_MX_HOLD, D_STAGGER_T, D_FLINCH_T;
	int64_t D_MX_A0, D_MX_T0;
	bool G_VAT = true, sep_on = true;
	int64_t T_N;
	double T_HALF, T_CELL;
	int64_t SLOT_BASE;
	double SWING_START_R, G_DASH_MIN, G_DASH_MAX, DI_ACCEL, DI_ACCEL_TOP;
	bool D_OLD_ACCEL = false;
	Variant vanguard;
	Dictionary di_info;
	// separation
	double SEP_NEAR, SEP_TANK_NEAR, G_SEP, GD_SEP, GT_SEP, T_SEP, SEP_CELL_B, SEP_CELL_T, SEP_RATE, SEP_T_RATE, SEP_D_RATE;
	double SEP_MAX_V, SEP_MIN_MOVE, M_TANK, M_GRAPPLER, M_DESTROYER, M_ANCHOR, SLOT_SIDESTEP, D_SPACING, D_BODY, D_HARD_V;
	int64_t SEP_HASH, SEP_NEIGH_CAP, SEP_TANK_EVERY, SEP_TANK_MAX;

	// per-id caches
	std::vector<double> d_top; // _d_top(id) (a pure function of the id): NAN until asked

	// separation scratch (participants 0..n-1)
	std::vector<Dictionary> s_c;
	std::vector<double> s_x, s_z, s_m, s_ev, s_dx, s_dz, s_brk;
	std::vector<uint8_t> s_k, s_cnt;
	std::vector<int64_t> s_key, s_key2;
	std::vector<int32_t> s_next, s_next2;
	std::vector<int32_t> s_hb, s_ht;
	int64_t sn_b = 0, sn_anc = 0;
	double sk_rate = 0, sk_trate = 0, sk_drate = 0, sk_gtrate = 0;
	int64_t sep_pairs = 0, d_contacts = 0, d_inside = 0;

	// keys and names
	Variant K_pos, K_id, K_lps, K_dbk, K_dsw, K_prey;
	Variant K_dfv, K_dfy, K_gpin, K_dmx;
	Variant K_ax, K_rxy, K_rxt, K_gsl, K_ct, K_lfs, K_lam, K_lv, K_av, K_vel, K_engaged, K_dac, K_dtr, K_pv;
	Variant K_pyw, K_dfh, K_dft, K_dmt, K_gq, K_goff, K_hl, K_mv, K_dsd;
	StringName N_alive, N_agl, N_sim_pos, N_slot, N_get, N_downed, N_latched, N_vel;
	Variant V_downed, V_latched;
	StringName S_fl, S_goal, S_ki, S_gin, S_tpil, S_tm, S_vrole, S_ag, S_thk, S_lod, S_gv, S_ga, S_rgx, S_rgz, S_rc, S_vspd;
	StringName S_tlk, S_th, S_tflat, S_tfarm, S_road, S_nd, S_cd, S_tpx, S_tpz, S_tw, S_twd, S_kspeed, S_kr, S_kh, S_kturn;
	StringName S_bl, S_idx, S_atk, S_tslot, S_gk, S_bpos, S_mmv, S_tobj, S_blobs, S_active, S_sep_g, S_sep_t, S_dact, S_danc, S_xfm, S_cdm;
	StringName S_slots, S_slot_p, S_trace_ids, S_humans, S_herd_t, S_bt, S_zoom_mag, S_tick, S_tn, S_soft_n, S_attn_on;
	StringName S_glide_on, S_trelief, S_grapp_log, S_new_look, S_dlog, S_herd_log, S_glided, S_sep_on;
	StringName S_micro_step, S_micro_z0, S_micro_z1, S_road_a1, S_road_p1, S_road_a2, S_road_p2, S_road_ph, S_road_x0, S_flat;
	StringName S_sep_pairs, S_d_contacts, S_d_inside;
	// GDScript callbacks
	StringName C_gdel, C_gput, C_place, C_in_zoom, C_g_bleed, C_do_swing, C_down_step, C_fly, C_tank_coiled, C_nx_wind;
	StringName C_nx_bite, C_nx_g_attack, C_contact, C_trace_think, C_nx_d_hit, C_under_foot, C_d_wind, C_dlog_charge;
	StringName C_d_top, C_trace_after, C_set_flag, C_nx_shield;

	void fetch_arrays();
	int64_t soa_gen = -1; // Swarm.soa_gen when the buffers were last fetched
	StringName S_soa_gen;
	bool cb_unsafe(); // after a call back that may resize an array: fetch again. False in the shadow mode (aborted).

	// _behave and the parts it calls
	void behave(Dictionary &c, int64_t id, double dt);
	Vector3 herd_move(Dictionary &c, int64_t id, int64_t ki, const Variant &p, const Vector3 &to, double d, double dt, bool pilot);
	Vector3 laser_follow(Dictionary &c, int64_t id, double dt);
	Vector3 charge(Dictionary &c, int64_t id, const Variant &p, const Vector3 &to, double d, double dt, const Vector3 &steer, double vcap, bool keen);
	void d_gait(Dictionary &c, double v, double yaw, double dt);
	void g_turn(Dictionary &c, double rate, bool force);
	void set_lift(Dictionary &c, double lift);
	Vector3 role_aim(int64_t id, const Vector3 &to, double d, const Vector3 &aim);
	bool hanging(Dictionary &c, int64_t id, const Variant &p, double d);
	Vector3 attn_flank(int64_t id, double d);
	double dtop(int64_t id);
	double height_inline(double x, double z);
	double height_terrain(double x, double z);
	double terrain_micro(double x, double z, double base, double h, double fl, double g, double road, double adx);
	bool place_native(Dictionary &c, int64_t id); // _place(c, false) for a living creature in its chunk; false: call it
	void sep_pair(int64_t i, int64_t j, double sep, double rate, double dx, double dz);
	void d_contact(int64_t i, int64_t j, double dx, double dz);
	void separate_impl(double dt);
	int64_t every_impl(Dictionary &c, int64_t id);

	// the trace's state and constants
	bool tr_bound = false;
	double TR_REACH = 16.0, TR_REACH_D = 26.0, TR_HALF_H[5] = {}, TR_RADIUS[5] = {}, TR_ABD_C = 0, TR_ABD_R = 0, TR_ABD_Y = 0;
	double TR_MASS_CELL = 16.0;
	std::vector<Vector3> tr_lo, tr_hi; // D_BOXES
	double tr_t = 0.0;
	Dictionary tr_best;
	const uint8_t *tr_ki = nullptr;
	int64_t tr_kn = 0;
	Variant K_tall, K_mxe, K_mx;
	StringName S_grid, S_mrect, C_mass_index, C_height;
	void tr_cell(const Dictionary &grid, int64_t gx, int64_t gz, const Vector3 &a, const Vector3 &dir, double len, double rr,
			bool live, int64_t s0, int64_t s1, bool flat, double ifl2, double r1s, double r2s);
	void tr_one(const Dictionary &c, int64_t k, const Vector3 &a, const Vector3 &dir, double len, double rr);
	double d_enter(const Dictionary &c, const Vector3 &a, const Vector3 &dir, double len, double rr);

	// --prof
	bool prof_on = false;
	std::vector<String> prof_name;
	std::vector<double> prof_us;
	std::vector<int64_t> prof_n;
	void prof_add(const String &p_name, double p_us);
	static double prof_now() { return std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
	template <typename... Args>
	Variant cb(const StringName &p_m, const Args &...p_args) { // a call back into the GDScript (timed with --prof)
		if (!prof_on) {
			return sw->call(p_m, p_args...);
		}
		double t0 = prof_now();
		Variant r = sw->call(p_m, p_args...);
		prof_add(String(p_m), prof_now() - t0);
		return r;
	}

	// pilot reads (live, as the GDScript reads them)
	bool p_alive(const Variant &p);
	double p_agl(const Variant &p);
	Vector3 p_sim_pos(const Variant &p);
	int64_t p_slot(const Variant &p);
};

} // namespace godot
