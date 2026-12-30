// SwarmCore: see swarm_core.h and docs/native_swarm.md. Each function names the swarm.gd one it mirrors; keep
// the two in step (an edit to one is an edit to the other, then tools/build_native.sh and the parity test).
#include "swarm_core.h"

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/time.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/basis.hpp>
#include <godot_cpp/variant/color.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/rect2i.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <immintrin.h>
#include <limits>

using namespace godot;

namespace {

constexpr int64_t K_TANK = 0, K_WARRIOR = 1, K_GRAPPLER = 2, K_DESTROYER = 3, K_LASER = 4;
constexpr int64_t F_LATCHED = 1, F_SWING = 2, F_AIR = 4, F_WIND = 8, F_PREY = 16, F_DOWN = 32;
// STAGE 2b: Swarm._fx's bits (swarm_state.gd X_*: the presence keys that left the record)
constexpr int32_t X_INERT = 1, X_LP = 2, X_SP = 4, X_GB = 8, X_GST = 16, X_GG = 32, X_DWL = 64, X_DWU = 128, X_BL = 1024, X_DCD = 2048, X_PST = 4096, X_TV = 8192;
constexpr int64_t G_NONE = 0, G_HUNT = 1, G_HERD = 2, G_CREEP = 3, G_VANGUARD = 4, G_BUSY = 5, G_GROUP = 6;
constexpr int64_t TM_SOFT = 0, TM_UP = 1, TM_DOWN = 2;
constexpr int64_t ROLE_SPEAR = 1, ROLE_FLANK = 2, ROLE_HANG = 3;
constexpr double INF = std::numeric_limits<double>::infinity();
constexpr double TAU = 6.2831853071795864769252867666;
constexpr double PI = 3.1415926535897932384626433833;
constexpr int64_t HN_X[5] = { 0, 1, -1, 0, 1 };
constexpr int64_t HN_Z[5] = { 0, 0, 1, 1, 1 };

// --- the engine's own math, as GDScript calls it (core/math/math_funcs.h, variant_utility.cpp) ---
inline double gsin(double x) { return UtilityFunctions::sin(x); }
inline double gcos(double x) { return UtilityFunctions::cos(x); }
inline double gatan2(double y, double x) { return UtilityFunctions::atan2(y, x); }
inline double minf(double a, double b) { return a < b ? a : b; }
inline double maxf(double a, double b) { return a > b ? a : b; }
inline double clampf(double v, double lo, double hi) { return v > lo ? (v < hi ? v : hi) : lo; } // (NaN -> lo: a NaN from the wire must never become an array index)
inline int64_t clampi(int64_t v, int64_t lo, int64_t hi) { return v < lo ? lo : (v > hi ? hi : v); }
inline double lerpf(double a, double b, double t) { return a + (b - a) * t; }
inline double absf(double x) { return std::fabs(x); }
inline double floorf_(double x) { return std::floor(x); }
inline int64_t floori(double x) { return int64_t(std::floor(x)); }
inline int64_t roundi(double x) { return int64_t(std::round(x)); }
inline double fposmod(double x, double y) {
	double v = std::fmod(x, y);
	if (((v < 0) && (y > 0)) || ((v > 0) && (y < 0))) {
		v += y;
	}
	v += 0.0;
	return v;
}
inline double angle_difference(double from, double to) {
	double d = std::fmod(to - from, TAU);
	return std::fmod(2.0 * d, TAU) - d;
}
inline double deg_to_rad(double x) { return x * (PI / 180.0); }
inline double rad_to_deg(double x) { return x * (180.0 / PI); }
inline bool is_equal_approx(double a, double b) {
	if (a == b) {
		return true;
	}
	double tol = 0.00001 * std::fabs(a);
	if (tol < 0.00001) {
		tol = 0.00001;
	}
	return std::fabs(a - b) < tol;
}
inline double smoothstep(double from, double to, double s) {
	if (is_equal_approx(from, to)) {
		if (from <= to) {
			return s <= from ? 0.0 : 1.0;
		}
		return s <= to ? 1.0 : 0.0;
	}
	double t = clampf((s - from) / (to - from), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}
inline double snappedf(double v, double step) {
	if (step != 0) {
		v = std::floor(v / step + 0.5) * step;
	}
	return v;
}
inline double hash01(double n) { // Swarm._hash01
	double v = gsin(n * 12.9898) * 43758.5453;
	return v - std::floor(v);
}
inline double vh(int64_t id, double s) { return hash01(double(id) * 0.7071067 + s); } // Swarm._vh

// --- Vector math as the engine's (float components) ---
inline float len2f(float x, float z) { return std::sqrt(x * x + z * z); }
inline double len2d(double x, double z) { return double(len2f(float(x), float(z))); } // Vector2(x, z).length()
inline float v3len(const Vector3 &v) {
	float x2 = v.x * v.x, y2 = v.y * v.y, z2 = v.z * v.z;
	return std::sqrt(x2 + y2 + z2);
}
inline Vector3 v3norm(const Vector3 &v) {
	if (!(std::isfinite(v.x) && std::isfinite(v.y) && std::isfinite(v.z))) {
		return Vector3(0, 0, 0);
	}
	float l = v.x * v.x + v.y * v.y + v.z * v.z;
	if (l == 0) {
		return Vector3(0, 0, 0);
	}
	l = std::sqrt(l);
	return Vector3(v.x / l, v.y / l, v.z / l);
}
inline Vector3 v3mul(const Vector3 &v, double s) { // Vector3 * float (GDScript: the float as real_t)
	float f = float(s);
	return Vector3(v.x * f, v.y * f, v.z * f);
}
inline Vector3 v3div(const Vector3 &v, double s) {
	float f = float(s);
	return Vector3(v.x / f, v.y / f, v.z / f);
}
inline Vector3 v3add(const Vector3 &a, const Vector3 &b) { return Vector3(a.x + b.x, a.y + b.y, a.z + b.z); }
inline Vector3 v3sub(const Vector3 &a, const Vector3 &b) { return Vector3(a.x - b.x, a.y - b.y, a.z - b.z); }
inline float v3dot(const Vector3 &a, const Vector3 &b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline Vector3 v3cross_up(const Vector3 &a) { // a.cross(Vector3.UP)
	const float bx = 0.0f, by = 1.0f, bz = 0.0f;
	return Vector3((a.y * bz) - (a.z * by), (a.z * bx) - (a.x * bz), (a.x * by) - (a.y * bx));
}
inline bool v3zero(const Vector3 &v) { return v.x == 0 && v.y == 0 && v.z == 0; }

inline double vf(const Variant &v) { return double(v); }
inline int64_t vi(const Variant &v) { return int64_t(v); }

// --- THE GAME ACROSS CORES (docs/multicore_plan.md): the range this thread is working (null: the main thread's own,
// unsplit work: every function below then does what it always did) ---
thread_local MtCtx *tl_ctx = nullptr;
thread_local MtKeys *tl_keys = nullptr; // (a pass's own thread: its keys; null on the main thread, which reads with the class's)
// The key to read a Dictionary with on this thread: the class's own K_ member on the main thread, this thread's copy of
// it (a String of its own, made the first time) on a pass's thread.
inline const Variant &tkey(const Variant &k) {
	MtKeys *t = tl_keys;
	if (t == nullptr) {
		return k;
	}
	size_t i = (reinterpret_cast<uintptr_t>(&k) / sizeof(Variant)) & 63;
	for (;;) {
		if (t->m[i] == &k) {
			return t->own[i];
		}
		if (t->m[i] == nullptr) {
			const String s = k;
			t->own[i] = Variant(String::utf8(s.utf8().get_data()));
			t->m[i] = &k;
			return t->own[i];
		}
		i = (i + 1) & 63;
	}
}
enum { OP_GDEL = 1, OP_GPUT, OP_PLACE, OP_XF, OP_CD, OP_DSET, OP_DERASE, OP_MAIN };
enum { MT_STEP = 1, MT_STURDY = 2 };
constexpr int64_t MT_MIN_STEP = 6, MT_MIN_KEYS = 3; // the BETA / cells to a range (small: the ranges are taken as threads come free)
constexpr int64_t MT_MAX_RANGES = 64;
// How long a pass's thread spins for the next pass before it sleeps (a sleeping thread takes tens of microseconds to
// wake: as long as a pass), with the step split (--mt-step): after mt_wake (the step is a few lines of GDScript away),
// and after the step on a tick the building push follows it (the replay, the slots and the pairs between). After the
// tick's last pass, and with only the building push split: not at all (its threads sleep; it works its ranges itself
// until they are up).
constexpr int32_t MP_SPIN_WAKE_US = 300, MP_SPIN_MORE_US = 700;
// A worker's random draw: the BETA's own, from its id, the tick and which draw it is (the global generator's order
// would depend on how the threads ran).
inline double hrand(int64_t id, int64_t tick, uint64_t salt) {
	uint64_t z = uint64_t(id) * 0x9E3779B97F4A7C15ULL + uint64_t(tick) * 0xD1B54A32D192ED03ULL + salt * 0x8CB92BA72F3D8DD7ULL;
	z ^= z >> 30;
	z *= 0xBF58476D1CE4E5B9ULL;
	z ^= z >> 27;
	z *= 0x94D049BB133111EBULL;
	z ^= z >> 31;
	return double(z >> 11) * (1.0 / 9007199254740992.0);
}
inline const Variant &aget(const Array &a, int64_t i) { return a[i]; } // (the const read: a worker never goes through the array's copy-on-write test)

template <typename PA, typename T>
Arr<T> fetch(Object *o, const StringName &n) {
	PA a = o->get(n);
	Arr<T> r;
	r.n = a.size();
	if (r.n > 0) {
		r.p = const_cast<T *>(a.ptr()); // (the swarm's own buffer: GDScript holds the only reference, written in place)
	}
	return r;
}

} // namespace

SwarmCore::SwarmCore() {
	heightfield.core = this;
	mover = &heightfield;
}
SwarmCore::~SwarmCore() {
	mp_stop();
}

int64_t SwarmCore::cid(const Dictionary &c) const {
	if (const MtCtx *x = tl_ctx) {
		if (x->cur_id >= 0) {
			return x->cur_id; // (a worker stepping it: its id is at hand)
		}
		return int64_t(c.get(tkey(K_id), Variant()));
	}
	return int64_t(c[K_id]);
}

void SwarmCore::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bind", "swarm", "terrain", "params"), &SwarmCore::bind);
	ClassDB::bind_method(D_METHOD("begin_tick"), &SwarmCore::begin_tick);
	ClassDB::bind_method(D_METHOD("step", "dt"), &SwarmCore::step);
	ClassDB::bind_method(D_METHOD("set_half", "on"), &SwarmCore::set_half);
	ClassDB::bind_method(D_METHOD("glide", "dt"), &SwarmCore::glide);
	ClassDB::bind_method(D_METHOD("separate", "dt"), &SwarmCore::separate);
	ClassDB::bind_method(D_METHOD("sturdy_hits", "keys", "grid", "cells", "sc", "broken", "rk"), &SwarmCore::sturdy_hits);
	ClassDB::bind_method(D_METHOD("sturdy_apply", "hits", "sc", "brake", "quiet2", "every"), &SwarmCore::sturdy_apply);
	ClassDB::bind_method(D_METHOD("behave_shadow", "c", "id", "dt"), &SwarmCore::behave_shadow);
	ClassDB::bind_method(D_METHOD("separate_shadow", "dt"), &SwarmCore::separate_shadow);
	ClassDB::bind_method(D_METHOD("every_of", "c", "id"), &SwarmCore::every_of);
	ClassDB::bind_method(D_METHOD("check_arrays"), &SwarmCore::check_arrays);
	ClassDB::bind_method(D_METHOD("get_glided"), &SwarmCore::get_glided);
	ClassDB::bind_method(D_METHOD("get_noted"), &SwarmCore::get_noted);
	ClassDB::bind_method(D_METHOD("trace_bind", "params"), &SwarmCore::trace_bind);
	ClassDB::bind_method(D_METHOD("trace", "a", "b", "dir", "len", "round_r", "skip0", "skip1"), &SwarmCore::trace);
	ClassDB::bind_method(D_METHOD("trace_mass", "a", "b", "dir", "len", "round_r", "skip0", "skip1", "cands"), &SwarmCore::trace_mass);
	ClassDB::bind_method(D_METHOD("get_tr_t"), &SwarmCore::get_tr_t);
	ClassDB::bind_method(D_METHOD("set_prof", "on"), &SwarmCore::set_prof);
	ClassDB::bind_method(D_METHOD("set_rails", "fields", "cell", "near", "clear"), &SwarmCore::set_rails);
	ClassDB::bind_method(D_METHOD("get_railed"), &SwarmCore::get_railed);
	ClassDB::bind_method(D_METHOD("take_prof"), &SwarmCore::take_prof);
	ClassDB::bind_method(D_METHOD("wall_bind", "site", "params"), &SwarmCore::wall_bind);
	ClassDB::bind_method(D_METHOD("wall_pass", "dt"), &SwarmCore::wall_pass);
	ClassDB::bind_method(D_METHOD("set_mt", "on", "verify", "threads", "step"), &SwarmCore::set_mt);
	ClassDB::bind_method(D_METHOD("step_mt", "dt", "more"), &SwarmCore::step_mt);
	ClassDB::bind_method(D_METHOD("sturdy_push_mt", "keys", "grid", "cells", "sc", "broken", "rk", "brake", "quiet2", "every"), &SwarmCore::sturdy_push_mt);
	ClassDB::bind_method(D_METHOD("mt_stats"), &SwarmCore::mt_stats);
	ClassDB::bind_method(D_METHOD("mt_wake"), &SwarmCore::mt_wake);
	ClassDB::bind_method(D_METHOD("get_mt_fork_us"), &SwarmCore::get_mt_fork_us);
	ClassDB::bind_method(D_METHOD("get_mt_replay_us"), &SwarmCore::get_mt_replay_us);
}

static double pd_(const Dictionary &d, const char *k) {
	return double(d[String(k)]);
}
static int64_t pi_(const Dictionary &d, const char *k) {
	return int64_t(d[String(k)]);
}
static void pa_(const Dictionary &d, const char *k, double *out, int n) {
	Array a = d[String(k)];
	for (int i = 0; i < n; i++) {
		out[i] = i < a.size() ? double(a[i]) : 0.0;
	}
}

bool SwarmCore::bind(Object *p_swarm, Object *p_terrain, const Dictionary &P) {
	sw = p_swarm;
	terrain = p_terrain;
	if (sw == nullptr || terrain == nullptr) {
		return false;
	}
#define KEY(n) K_##n = Variant(String(#n));
	KEY(pos) KEY(id) KEY(lps) KEY(dbk) KEY(dsw) KEY(prey)
	KEY(dfv) KEY(dfy) KEY(gpin)
	KEY(dmx) KEY(ax) KEY(rxy) KEY(rxt) KEY(gsl) KEY(ct)
	KEY(lfs) KEY(lam) KEY(lv) KEY(av) KEY(vel) KEY(engaged) KEY(dac) KEY(dtr) KEY(pv) KEY(pyw) KEY(dfh) KEY(dft) KEY(dmt) KEY(gq)
	KEY(goff) KEY(hl) KEY(mv) KEY(dsd) KEY(rect)
#undef KEY
	N_alive = "alive";
	N_agl = "agl";
	N_sim_pos = "sim_pos";
	N_slot = "slot";
	N_downed = "downed";
	N_latched = "latched";
	N_vel = "vel";
	N_phase = "phase";
	S_tagl = "_tagl";
	S_tpy = "_tpy";
	S_tst = "_tst";
#define SN(n) S_##n = StringName("_" #n);
	SN(fl) SN(goal) SN(ki) SN(gin) SN(tpil) SN(tm) SN(vrole) SN(ag) SN(thk) SN(lod) SN(gv) SN(ga) SN(rgx) SN(rgz) SN(rc) SN(vspd)
	SN(tlk) SN(th) SN(tflat) SN(tfarm) SN(road) SN(nd) SN(cd) SN(tpx) SN(tpz) SN(tw) SN(twd) SN(kspeed) SN(kr) SN(kh) SN(kturn)
	SN(bl) SN(idx) SN(atk) SN(tslot) SN(gk) SN(bpos) SN(mmv) SN(tobj) SN(active) SN(sep_g) SN(sep_t) SN(dact) SN(danc) SN(xfm) SN(cdm)
	SN(slots) SN(slot_p) SN(herd_t) SN(bt) SN(tick) SN(tn) SN(soft_n) SN(attn_on) SN(glide_on) SN(trelief) SN(dlog)
	SN(herd_log) SN(sep_on) SN(sep_pairs)
#undef SN
	S_blobs = "blobs";
	S_soa_gen = "soa_gen";
	S_cps = "_pos";
	S_alv = "_alive";
	S_yw = "_yaw";
	S_dtc = "_det";
	S_ofs = "_off";
	S_vv = "_v";
	S_vh = "_vhas";
	S_gzs = "_gz";
	S_lft = "_lift";
	S_fis = "_fi";
	S_phs = "_ph";
	S_fx = "_fx"; // STAGE 2b
	S_lpv = "_lpv";
	S_dwuv = "_dwu";
	S_clw = "_cl";
	S_dcdv = "_dcd";
	S_pstv = "_pst";
	S_tvv = "_gtv";
	S_ffv = "_ffv";
	S_chv = "_chv"; // STAGE 4
	S_trace_ids = "trace_ids";
	S_humans = "humans";
	S_zoom_mag = "zoom_mag";
	S_grapp_log = "grapp_log";
	S_new_look = "new_look";
	S_glided = "glided";
	S_d_contacts = "d_contacts";
	S_d_inside = "d_inside";
	S_micro_step = "micro_step";
	S_micro_z0 = "micro_z0";
	S_micro_z1 = "micro_z1";
	S_road_a1 = "road_a1";
	S_road_p1 = "road_p1";
	S_road_a2 = "road_a2";
	S_road_p2 = "road_p2";
	S_road_ph = "road_ph";
	S_road_x0 = "road_x0";
	S_flat = "flat";
	C_gdel = "_gdel";
	C_gput = "_gput";
	C_place = "_place";
	C_in_zoom = "in_zoom";
	C_g_bleed = "_g_bleed";
	C_do_swing = "_do_swing";
	C_down_step = "_down_step";
	C_fly = "_fly";
	C_tank_coiled = "_tank_coiled";
	C_nx_wind = "_nx_wind";
	C_nx_bite = "_nx_bite";
	C_nx_g_attack = "_nx_g_attack";
	C_contact = "_contact";
	C_trace_think = "_trace_think";
	C_nx_d_hit = "_nx_d_hit";
	C_under_foot = "_under_foot";
	C_nx_shield = "_nx_shield";
	C_d_wind = "_d_wind";
	C_dlog_charge = "_dlog_charge";
	C_d_top = "_d_top";

	LOD_CLOSE = pd_(P, "LOD_CLOSE");
	LOD_NEAR = pd_(P, "LOD_NEAR");
	LOD_FAR = pd_(P, "LOD_FAR");
	LOD_BUSY = pi_(P, "LOD_BUSY");
	D_ACTIVE_R = pd_(P, "D_ACTIVE_R");
	GLIDE_R = pd_(P, "GLIDE_R");
	GLIDE_NO = pi_(P, "GLIDE_NO");
	D_CHARGE_R = pd_(P, "D_CHARGE_R");
	D_VG_ARRIVE = pd_(P, "D_VG_ARRIVE");
	SHIELD_BREAK = pd_(P, "SHIELD_BREAK");
	SHIELD_D_BREAK = pd_(P, "SHIELD_D_BREAK");
	D_BLOCK_T = pd_(P, "D_BLOCK_T");
	D_BLOCK_DECAY = pd_(P, "D_BLOCK_DECAY");
	pa_(P, "ATTN_LOSE_R", ATTN_LOSE_R, 5);
	pa_(P, "ATTN_RUSH", ATTN_RUSH, 5);
	pa_(P, "ATTN_PICK_R", ATTN_PICK_R, 5);
	pa_(P, "ATTN_CREEP_V", ATTN_CREEP_V, 5);
	pa_(P, "HERD_SETTLE", HERD_SETTLE, 5);
	ATTN_FLANK_R = pd_(P, "ATTN_FLANK_R");
	T_RING_MIN = pd_(P, "T_RING_MIN");
	T_RING_MAX = pd_(P, "T_RING_MAX");
	HANG_D = pd_(P, "HANG_D");
	LEAP_EAGER_X = pd_(P, "LEAP_EAGER_X");
	LEAP_EAGER_Y = pd_(P, "LEAP_EAGER_Y");
	LEAP_NERVE_D = pd_(P, "LEAP_NERVE_D");
	ATTN_LEAP_D = pd_(P, "ATTN_LEAP_D");
	LEAP_MIN_D = pd_(P, "LEAP_MIN_D");
	LEAP_HIGH_AGL = pd_(P, "LEAP_HIGH_AGL");
	ATTN_LEAP_RATE = pd_(P, "ATTN_LEAP_RATE");
	LEAP_RISE_MAX = pd_(P, "LEAP_RISE_MAX");
	LATCH_R = pd_(P, "LATCH_R");
	BODY_Y = pd_(P, "BODY_Y");
	G_CONTACT_R = pd_(P, "G_CONTACT_R");
	SWING_START_AGL = pd_(P, "SWING_START_AGL");
	SWING_START_R = pd_(P, "SWING_START_R");
	G_DASH_MIN = pd_(P, "G_DASH_MIN");
	G_DASH_MAX = pd_(P, "G_DASH_MAX");
	BT_WRAP = pd_(P, "BT_WRAP");
	G_GUARD_ADV = pd_(P, "G_GUARD_ADV");
	G_GUARD_HOLD = pd_(P, "G_GUARD_HOLD");
	G_SLOT_SETTLE = pd_(P, "G_SLOT_SETTLE");
	ATTN_CREEP_STOP = pd_(P, "ATTN_CREEP_STOP");
	ATTN_CREEP_MAX = pd_(P, "ATTN_CREEP_MAX");
	ATTN_LEAD = pd_(P, "ATTN_LEAD");
	ATTN_GAIN = pd_(P, "ATTN_GAIN");
	ATTN_D_HOME = pd_(P, "ATTN_D_HOME");
	D_WIND_V = pd_(P, "D_WIND_V");
	D_WEAVE_NEAR = pd_(P, "D_WEAVE_NEAR");
	D_WEAVE_DEG = pd_(P, "D_WEAVE_DEG");
	D_SWING_T = pd_(P, "D_SWING_T");
	D_BLOCK_SWING = pd_(P, "D_BLOCK_SWING");
	D_CRAWL = pd_(P, "D_CRAWL");
	D_CHARGE_ARC = pd_(P, "D_CHARGE_ARC");
	ATTN_D_TURN_K = pd_(P, "ATTN_D_TURN_K");
	ATTN_D_BRAKE_K = pd_(P, "ATTN_D_BRAKE_K");
	D_CRUSH_V = pd_(P, "D_CRUSH_V");
	LASER_FOLLOW_V = pd_(P, "LASER_FOLLOW_V");
	LASER_TURN = pd_(P, "LASER_TURN");
	G_BRACE_Z = pd_(P, "G_BRACE_Z");
	G_PIN_Z = pd_(P, "G_PIN_Z");
	G_RUN_Z = pd_(P, "G_RUN_Z");
	RAM_AGL = pd_(P, "RAM_AGL");
	DI_BRAKE = pd_(P, "DI_BRAKE");
	DI_TURN = pd_(P, "DI_TURN");
	DI_TURN_SLOW = pd_(P, "DI_TURN_SLOW");
	DI_H = pd_(P, "DI_H");
	DI_LEN = pd_(P, "DI_LEN");
	DI_R = pd_(P, "DI_R");
	DI_SPEED = pd_(P, "DI_SPEED");
	DI_ACCEL = pd_(P, "DI_ACCEL");
	DI_ACCEL_TOP = pd_(P, "DI_ACCEL_TOP");
	D_OLD_ACCEL = bool(P[String("D_OLD_ACCEL")]);
	D_MX_A = pd_(P, "D_MX_A");
	D_MX_HOLD = pd_(P, "D_MX_HOLD");
	D_STAGGER_T = pd_(P, "D_STAGGER_T");
	D_FLINCH_T = pd_(P, "D_FLINCH_T");
	D_MX_A0 = pi_(P, "D_MX_A0");
	D_MX_T0 = pi_(P, "D_MX_T0");
	G_VAT = bool(P[String("G_VAT")]);
	T_N = pi_(P, "T_N");
	T_HALF = pd_(P, "T_HALF");
	T_CELL = pd_(P, "T_CELL");
	SLOT_BASE = pi_(P, "SLOT_BASE");
	vanguard = P[String("VANGUARD")];
	di_info = P[String("DI_INFO")];
	new_look = bool(P[String("new_look")]);
	SEP_NEAR = pd_(P, "SEP_NEAR");
	SEP_TANK_NEAR = pd_(P, "SEP_TANK_NEAR");
	G_SEP = pd_(P, "G_SEP");
	GD_SEP = pd_(P, "GD_SEP");
	GT_SEP = pd_(P, "GT_SEP");
	T_SEP = pd_(P, "T_SEP");
	SEP_CELL_B = pd_(P, "SEP_CELL_B");
	SEP_CELL_T = pd_(P, "SEP_CELL_T");
	SEP_RATE = pd_(P, "SEP_RATE");
	SEP_T_RATE = pd_(P, "SEP_T_RATE");
	SEP_D_RATE = pd_(P, "SEP_D_RATE");
	SEP_MAX_V = pd_(P, "SEP_MAX_V");
	SEP_MIN_MOVE = pd_(P, "SEP_MIN_MOVE");
	M_TANK = pd_(P, "M_TANK");
	M_GRAPPLER = pd_(P, "M_GRAPPLER");
	M_DESTROYER = pd_(P, "M_DESTROYER");
	M_ANCHOR = pd_(P, "M_ANCHOR");
	SLOT_SIDESTEP = pd_(P, "SLOT_SIDESTEP");
	D_SPACING = pd_(P, "D_SPACING");
	D_BODY = pd_(P, "D_BODY");
	D_HARD_V = pd_(P, "D_HARD_V");
	SEP_HASH = pi_(P, "SEP_HASH");
	SEP_NEIGH_CAP = pi_(P, "SEP_NEIGH_CAP");
	SEP_TANK_EVERY = pi_(P, "SEP_TANK_EVERY");
	SEP_TANK_MAX = pi_(P, "SEP_TANK_MAX");
	d_top.clear();
	{
		// (THE GAME ACROSS CORES: an Object Variant's layout, type at 0, the object's id at 8, its pointer at 16: checked
		// against the swarm itself; if it ever differs a BETA with story prey is simply left to the main thread)
		Variant v(sw);
		const uint8_t *raw = reinterpret_cast<const uint8_t *>(v._native_ptr());
		int32_t ty = 0;
		uint64_t a = 0, b = 0;
		std::memcpy(&ty, raw, 4);
		std::memcpy(&a, raw + 8, 8);
		std::memcpy(&b, raw + 16, 8);
		mt_raw_ok = ty == int32_t(Variant::OBJECT) && a == uint64_t(sw->get_instance_id()) && b == uint64_t(reinterpret_cast<uintptr_t>(sw->_owner));
	}
	bound = true;
	return true;
}

void SwarmCore::fetch_arrays() {
	soa_gen = int64_t(sw->get(S_soa_gen));
	fl = fetch<PackedByteArray, uint8_t>(sw, S_fl);
	goal = fetch<PackedByteArray, uint8_t>(sw, S_goal);
	ki = fetch<PackedByteArray, uint8_t>(sw, S_ki);
	gin = fetch<PackedByteArray, uint8_t>(sw, S_gin);
	tpil = fetch<PackedByteArray, uint8_t>(sw, S_tpil);
	tm = fetch<PackedByteArray, uint8_t>(sw, S_tm);
	vrole = fetch<PackedByteArray, uint8_t>(sw, S_vrole);
	ag = fetch<PackedByteArray, uint8_t>(sw, S_ag);
	thk = fetch<PackedFloat32Array, float>(sw, S_thk);
	lod = fetch<PackedFloat32Array, float>(sw, S_lod);
	gv = fetch<PackedFloat32Array, float>(sw, S_gv);
	ga = fetch<PackedFloat32Array, float>(sw, S_ga);
	rgx = fetch<PackedFloat32Array, float>(sw, S_rgx);
	rgz = fetch<PackedFloat32Array, float>(sw, S_rgz);
	rc = fetch<PackedFloat32Array, float>(sw, S_rc);
	vspd = fetch<PackedFloat32Array, float>(sw, S_vspd);
	tlk = fetch<PackedFloat32Array, float>(sw, S_tlk);
	th = fetch<PackedFloat32Array, float>(sw, S_th);
	tflat = fetch<PackedFloat32Array, float>(sw, S_tflat);
	tfarm = fetch<PackedFloat32Array, float>(sw, S_tfarm);
	road = fetch<PackedFloat32Array, float>(sw, S_road);
	nd = fetch<PackedFloat64Array, double>(sw, S_nd);
	cd = fetch<PackedFloat64Array, double>(sw, S_cd);
	tpx = fetch<PackedFloat64Array, double>(sw, S_tpx);
	tpz = fetch<PackedFloat64Array, double>(sw, S_tpz);
	tagl = fetch<PackedFloat64Array, double>(sw, S_tagl);
	tpy = fetch<PackedFloat64Array, double>(sw, S_tpy);
	tst = fetch<PackedByteArray, uint8_t>(sw, S_tst);
	tw = fetch<PackedFloat64Array, double>(sw, S_tw);
	twd = fetch<PackedFloat64Array, double>(sw, S_twd);
	kspeed = fetch<PackedFloat64Array, double>(sw, S_kspeed);
	kr = fetch<PackedFloat64Array, double>(sw, S_kr);
	kh = fetch<PackedFloat64Array, double>(sw, S_kh);
	kturn = fetch<PackedFloat64Array, double>(sw, S_kturn);
	bl = fetch<PackedInt32Array, int32_t>(sw, S_bl);
	idx = fetch<PackedInt32Array, int32_t>(sw, S_idx);
	atk = fetch<PackedInt32Array, int32_t>(sw, S_atk);
	tslot = fetch<PackedInt32Array, int32_t>(sw, S_tslot);
	gk = fetch<PackedInt64Array, int64_t>(sw, S_gk);
	bpos = fetch<PackedVector3Array, Vector3>(sw, S_bpos);
	cps = fetch<PackedVector3Array, Vector3>(sw, S_cps);
	alv = fetch<PackedByteArray, uint8_t>(sw, S_alv);
	yw = fetch<PackedFloat32Array, float>(sw, S_yw);
	dtc = fetch<PackedByteArray, uint8_t>(sw, S_dtc);
	ofs = fetch<PackedVector3Array, Vector3>(sw, S_ofs);
	vv = fetch<PackedFloat64Array, double>(sw, S_vv);
	vhc = fetch<PackedByteArray, uint8_t>(sw, S_vh);
	gzs = fetch<PackedFloat64Array, double>(sw, S_gzs);
	lft = fetch<PackedFloat64Array, double>(sw, S_lft);
	fis = fetch<PackedInt32Array, int32_t>(sw, S_fis);
	phs = fetch<PackedFloat64Array, double>(sw, S_phs);
	fx = fetch<PackedInt32Array, int32_t>(sw, S_fx); // STAGE 2b
	lpv = fetch<PackedVector2Array, Vector2>(sw, S_lpv);
	dwuv = fetch<PackedFloat64Array, double>(sw, S_dwuv);
	clw = fetch<PackedByteArray, uint8_t>(sw, S_clw);
	dcdv = fetch<PackedFloat64Array, double>(sw, S_dcdv);
	pstv = fetch<PackedFloat64Array, double>(sw, S_pstv);
	tvv = fetch<PackedFloat64Array, double>(sw, S_tvv);
	ffv = sw->get(S_ffv);
}

String SwarmCore::check_arrays() {
#define CHK(a, PA, T, S) \
	if (fetch<PA, T>(sw, S).p != a.p) return String(#a);
	CHK(fl, PackedByteArray, uint8_t, S_fl)
	CHK(goal, PackedByteArray, uint8_t, S_goal)
	CHK(gin, PackedByteArray, uint8_t, S_gin)
	CHK(thk, PackedFloat32Array, float, S_thk)
	CHK(lod, PackedFloat32Array, float, S_lod)
	CHK(gv, PackedFloat32Array, float, S_gv)
	CHK(ga, PackedFloat32Array, float, S_ga)
	CHK(nd, PackedFloat64Array, double, S_nd)
	CHK(cd, PackedFloat64Array, double, S_cd)
	CHK(cps, PackedVector3Array, Vector3, S_cps)
	CHK(alv, PackedByteArray, uint8_t, S_alv)
	CHK(yw, PackedFloat32Array, float, S_yw)
	CHK(dtc, PackedByteArray, uint8_t, S_dtc)
	CHK(ofs, PackedVector3Array, Vector3, S_ofs)
	CHK(fx, PackedInt32Array, int32_t, S_fx)
	CHK(lpv, PackedVector2Array, Vector2, S_lpv)
	CHK(dwuv, PackedFloat64Array, double, S_dwuv)
	CHK(dcdv, PackedFloat64Array, double, S_dcdv)
	CHK(pstv, PackedFloat64Array, double, S_pstv)
	CHK(tvv, PackedFloat64Array, double, S_tvv)
#undef CHK
	return String();
}

bool SwarmCore::cb_unsafe() {
	// (only if the call back grew / refilled one: Swarm.soa_gen moved; else the buffers are where they were)
	double t0 = prof_on ? prof_now() : 0.0;
	int64_t g = int64_t(sw->get(S_soa_gen));
	if (g == soa_gen) {
		if (prof_on) {
			prof_add("(refetch skipped)", prof_now() - t0);
		}
		return true;
	}
	fetch_arrays();
	if (prof_on) {
		prof_add("(refetch)", prof_now() - t0);
	}
	return true;
}

void SwarmCore::prof_add(const String &p_name, double p_us) {
	for (size_t i = 0; i < prof_name.size(); i++) {
		if (prof_name[i] == p_name) {
			prof_us[i] += p_us;
			prof_n[i] += 1;
			return;
		}
	}
	prof_name.push_back(p_name);
	prof_us.push_back(p_us);
	prof_n.push_back(1);
}

Dictionary SwarmCore::take_prof() {
	Dictionary d;
	for (size_t i = 0; i < prof_name.size(); i++) {
		Array a;
		a.push_back(prof_us[i]);
		a.push_back(prof_n[i]);
		d[prof_name[i]] = a;
	}
	prof_name.clear();
	prof_us.clear();
	prof_n.clear();
	return d;
}

void SwarmCore::begin_tick() {
	if (!bound) {
		return;
	}
	double pt0 = prof_on ? prof_now() : 0.0;
	fetch_arrays();
	mmv = sw->get(S_mmv);
	chv = sw->get(S_chv); // STAGE 4
	xfm = sw->get(S_xfm);
	cdm = sw->get(S_cdm);
	tobj = sw->get(S_tobj);
	blobs = sw->get(S_blobs);
	active = sw->get(S_active);
	humans = sw->get(S_humans);
	trace_ids = sw->get(S_trace_ids);
	herd_t = vf(sw->get(S_herd_t));
	bt = vf(sw->get(S_bt));
	zoom_mag = vf(sw->get(S_zoom_mag));
	tick = vi(sw->get(S_tick));
	tn = vi(sw->get(S_tn));
	soft_n = vi(sw->get(S_soft_n));
	attn_on = bool(sw->get(S_attn_on));
	glide_on = bool(sw->get(S_glide_on));
	trelief = bool(sw->get(S_trelief));
	grapp_log = bool(sw->get(S_grapp_log));
	dlog = bool(sw->get(S_dlog));
	herd_log = bool(sw->get(S_herd_log));
	sep_on = bool(sw->get(S_sep_on));
	trace_on = !trace_ids.is_empty();
	flat_empty = tflat.n == 0;
	micro_step = vf(terrain->get(S_micro_step));
	micro_z0 = vf(terrain->get(S_micro_z0));
	micro_z1 = vf(terrain->get(S_micro_z1));
	road_a1 = vf(terrain->get(S_road_a1));
	road_p1 = vf(terrain->get(S_road_p1));
	road_a2 = vf(terrain->get(S_road_a2));
	road_p2 = vf(terrain->get(S_road_p2));
	road_ph = vf(terrain->get(S_road_ph));
	road_x0 = vf(terrain->get(S_road_x0));
	int64_t n = ki.n;
	if (int64_t(d_top.size()) < n) {
		d_top.resize(n, std::numeric_limits<double>::quiet_NaN());
	}
	if (prof_on) {
		prof_add("(begin_tick)", prof_now() - pt0);
	}
}

// --- the pilots, read live (as the GDScript does: a bite earlier in the tick may have killed one) ---
bool SwarmCore::p_alive(const Variant &p) {
	if (MtCtx *x = tl_ctx) {
		return psn[x->pi].alive; // (a worker: the pilots as the pass began, mt_pilots)
	}
	Object *o = p;
	if (prof_on) {
		double t0 = prof_now();
		bool r = o != nullptr && bool(o->get(N_alive));
		prof_add("(pilot.alive)", prof_now() - t0);
		return r;
	}
	return o != nullptr && bool(o->get(N_alive));
}
double SwarmCore::p_agl(const Variant &p) {
	if (MtCtx *x = tl_ctx) {
		return psn[x->pi].agl;
	}
	Object *o = p;
	if (prof_on) {
		double t0 = prof_now();
		double r = double(o->get(N_agl));
		prof_add("(pilot.agl)", prof_now() - t0);
		return r;
	}
	return double(o->get(N_agl));
}
Vector3 SwarmCore::p_sim_pos(const Variant &p) {
	if (MtCtx *x = tl_ctx) {
		return psn[x->pi].sim_pos;
	}
	Object *o = p;
	if (prof_on) {
		double t0 = prof_now();
		Vector3 r = Vector3(o->get(N_sim_pos));
		prof_add("(pilot.sim_pos)", prof_now() - t0);
		return r;
	}
	return Vector3(o->get(N_sim_pos));
}
int64_t SwarmCore::p_slot(const Variant &p) {
	if (MtCtx *x = tl_ctx) {
		return psn[x->pi].slot;
	}
	Object *o = p;
	if (prof_on) {
		double t0 = prof_now();
		int64_t r = int64_t(o->get(N_slot));
		prof_add("(pilot.slot)", prof_now() - t0);
		return r;
	}
	return int64_t(o->get(N_slot));
}

double SwarmCore::dtop(int64_t id) { // Swarm._d_top (a pure function of the id: asked once)
	if (MtCtx *x = tl_ctx) {
		if (id >= int64_t(d_top.size()) || std::isnan(d_top[id])) {
			x->abort = true; // (not asked yet: GDScript's to answer, on the main thread)
			return 1.0;
		}
		return d_top[id];
	}
	if (id >= int64_t(d_top.size())) {
		d_top.resize(id + 1, std::numeric_limits<double>::quiet_NaN());
	}
	if (std::isnan(d_top[id])) {
		d_top[id] = double(cb(C_d_top, id));
	}
	return d_top[id];
}

// Terrain.micro
double SwarmCore::terrain_micro(double x, double z, double base, double h, double fl_, double g, double rd, double adx) {
	double gt = smoothstep(0.45, 0.85, g) * (1.0 - rd);
	if (gt > 0.0) {
		double u = base / micro_step;
		double fu = u - std::floor(u);
		h = lerpf(h, micro_step * (std::floor(u) + smoothstep(0.72, 1.0, fu)), gt);
		double bx = x / 430.0 - std::floor(x / 430.0);
		double bz = z / 430.0 - std::floor(z / 430.0);
		double e = minf(minf(bx, 1.0 - bx), minf(bz, 1.0 - bz)) * 430.0;
		if (e < 7.0) {
			h += gt * (0.5 * (1.0 - smoothstep(1.8, 3.2, e)) - 0.45 * smoothstep(3.2, 4.2, e) * (1.0 - smoothstep(5.5, 7.0, e)));
		}
	}
	if (adx < 28.0 && z > micro_z0 && z < micro_z1) {
		h -= 1.2 * smoothstep(15.0, 18.5, adx) * (1.0 - smoothstep(23.0, 28.0, adx)) * (1.0 - clampf(fl_ - g, 0.0, 1.0));
	}
	return h;
}

// _behave's inlined Terrain.height (the road from _road: float32)
double SwarmCore::height_inline(double x, double z) {
	double fx = clampf((x + T_HALF) / T_CELL, 0.0, double(T_N) - 1.001);
	double fz = clampf((z + T_HALF) / T_CELL, 0.0, double(T_N) - 1.001);
	int64_t gi = int64_t(fx);
	int64_t gj = int64_t(fz);
	double tx = fx - double(gi);
	int64_t hk = gj * T_N + gi;
	double hb = lerpf(lerpf(th[hk], th[hk + 1], tx), lerpf(th[hk + T_N], th[hk + T_N + 1], tx), fz - double(gj));
	double adx = absf(x - (double(road[0]) * gsin(z / double(road[1])) + double(road[2]) * gsin(z / double(road[3]) + double(road[4])) + double(road[5])));
	double mask = 1.0 - smoothstep(14.0, 40.0, adx);
	if (trelief) {
		double t_z = fz - double(gj);
		double t_fl = lerpf(lerpf(tflat[hk], tflat[hk + 1], tx), lerpf(tflat[hk + T_N], tflat[hk + T_N + 1], tx), t_z);
		double t_g = lerpf(lerpf(tfarm[hk], tfarm[hk + 1], tx), lerpf(tfarm[hk + T_N], tfarm[hk + T_N + 1], tx), t_z);
		double t_m = maxf(mask, t_fl);
		double t_h = hb;
		if (t_m < 1.0) {
			t_h += (1.4 * gsin(x * 0.045 + 1.7 * gsin(z * 0.013)) * gsin(z * 0.038 + 1.3 * gsin(x * 0.011)) + 0.5 * gsin(x * 0.13 + z * 0.07)) * (1.0 - t_m);
		}
		hb = terrain_micro(x, z, hb, t_h, t_fl, t_g, mask, adx);
	} else {
		if (mask < 1.0 && !flat_empty) {
			mask = maxf(mask, lerpf(lerpf(tflat[hk], tflat[hk + 1], tx), lerpf(tflat[hk + T_N], tflat[hk + T_N + 1], tx), fz - double(gj)));
		}
		if (mask < 1.0) {
			hb += (1.4 * gsin(x * 0.045 + 1.7 * gsin(z * 0.013)) * gsin(z * 0.038 + 1.3 * gsin(x * 0.011)) + 0.5 * gsin(x * 0.13 + z * 0.07)) * (1.0 - mask);
		}
	}
	return hb;
}

// Terrain.height (the road's own doubles: what the separation calls)
double SwarmCore::height_terrain(double x, double z) {
	double fx = clampf((x + T_HALF) / T_CELL, 0.0, double(T_N) - 1.001);
	double fz = clampf((z + T_HALF) / T_CELL, 0.0, double(T_N) - 1.001);
	int64_t i = int64_t(fx);
	int64_t j = int64_t(fz);
	double tx = fx - double(i);
	double tz = fz - double(j);
	int64_t k = j * T_N + i;
	double base = lerpf(lerpf(th[k], th[k + 1], tx), lerpf(th[k + T_N], th[k + T_N + 1], tx), tz);
	double adx = absf(x - (road_a1 * gsin(z / road_p1) + road_a2 * gsin(z / road_p2 + road_ph) + road_x0));
	double mask = 1.0 - smoothstep(14.0, 40.0, adx);
	if (trelief) {
		double fl_ = lerpf(lerpf(tflat[k], tflat[k + 1], tx), lerpf(tflat[k + T_N], tflat[k + T_N + 1], tx), tz);
		double g = lerpf(lerpf(tfarm[k], tfarm[k + 1], tx), lerpf(tfarm[k + T_N], tfarm[k + T_N + 1], tx), tz);
		double m = maxf(mask, fl_);
		double h = base;
		if (m < 1.0) {
			h += (1.4 * gsin(x * 0.045 + 1.7 * gsin(z * 0.013)) * gsin(z * 0.038 + 1.3 * gsin(x * 0.011)) + 0.5 * gsin(x * 0.13 + z * 0.07)) * (1.0 - m);
		}
		return terrain_micro(x, z, base, h, fl_, g, mask, adx);
	}
	if (!flat_empty && mask < 1.0) {
		mask = maxf(mask, lerpf(lerpf(tflat[k], tflat[k + 1], tx), lerpf(tflat[k + T_N], tflat[k + T_N + 1], tx), tz));
	}
	if (mask >= 1.0) {
		return base;
	}
	return base + (1.4 * gsin(x * 0.045 + 1.7 * gsin(z * 0.013)) * gsin(z * 0.038 + 1.3 * gsin(x * 0.011)) + 0.5 * gsin(x * 0.13 + z * 0.07)) * (1.0 - mask);
}

// Swarm._set_lift (with _claw_x, _cy)
void SwarmCore::set_lift(Dictionary &c, double lift) {
	const int64_t id = cid(c);
	if (alv[id] == 0) {
		return;
	}
	double claw_x = 0.1 * double(clw[id]) + vf(dget(c, K_dmx, 0.0)) + vf(dget(c, K_ax, 0.0));
	double cy = (lift > 0.05 || !dhas(c, K_rxy)) ? lift : vf(dat(c, K_rxy));
	Color data(static_cast<float>(claw_x), static_cast<float>(cy), static_cast<float>(gzs[id]), static_cast<float>(phs[id]));
	q_cd(id, data, 3); // (its chunk's MultiMesh, with _cdm, and the far one)
}

// Swarm._g_turn
void SwarmCore::g_turn(Dictionary &c, double rate, bool force) {
	double tv = lerpf((fx[cid(c)] & X_TV) != 0 ? tvv[cid(c)] : 0.0, clampf(rate / 3.5, -1.0, 1.0), 0.5);
	tvv[cid(c)] = tv;
	fx[cid(c)] |= X_TV;
	double z = snappedf(tv, 0.1);
	if (z == 0.0 && rate == 0.0) {
		fx[cid(c)] &= ~X_TV;
	}
	if ((fx[cid(c)] & X_GB) != 0 || (fx[cid(c)] & X_GST) != 0) {
		z += G_BRACE_Z;
		if (dhas(c, K_gpin) && (fx[cid(c)] & X_GB) != 0) {
			z += G_PIN_Z;
		}
	} else if (G_VAT && (dtc[cid(c)] != 0)) {
		z += G_RUN_Z;
	}
	if ((force || z != gzs[cid(c)]) && (alv[cid(c)] != 0)) {
		gzs[cid(c)] = z;
		double claw_x = 0.1 * double(clw[cid(c)]) + vf(dget(c, K_dmx, 0.0)) + vf(dget(c, K_ax, 0.0));
		double lift = lft[cid(c)];
		double cy = (lift > 0.05 || !dhas(c, K_rxy)) ? lift : vf(dat(c, K_rxy));
		Color gd(static_cast<float>(claw_x), static_cast<float>(cy), static_cast<float>(z), static_cast<float>(phs[cid(c)]));
		q_cd(cid(c), gd, 1); // (its chunk's MultiMesh, with _cdm)
	}
}

// Swarm._d_gait
void SwarmCore::d_gait(Dictionary &c, double v, double yaw, double dt) {
	int64_t q = v >= 1.0 ? int64_t(std::round(v)) : 0;
	double mx = vf(dget(c, K_dmx, 0.0));
	double nmx = mx;
	if (dt > 0.0 && !std::isnan(yaw)) {
		if (dhas(c, K_pyw)) {
			double ra = clampf((v - vf(dat(c, K_pv))) / dt, -24.0, 30.0);
			double rt = clampf(angle_difference(vf(dat(c, K_pyw)), yaw) / dt, -0.55, 0.55);
			dset(c, K_dac, lerpf(vf(dget(c, K_dac, 0.0)), ra, minf(1.0, dt * 6.0)));
			dset(c, K_dtr, lerpf(vf(dget(c, K_dtr, 0.0)), rt, minf(1.0, dt * 5.0)));
		}
		dset(c, K_pv, v);
		dset(c, K_pyw, yaw);
		int64_t ai = clampi(roundi(vf(dget(c, K_dac, 0.0)) / D_MX_A) + D_MX_A0, 0, 127);
		int64_t ti = clampi(roundi(rad_to_deg(vf(dget(c, K_dtr, 0.0)))) + D_MX_T0, 0, 63);
		int64_t hi = vi(dget(c, K_dfh, 0));
		if (hi > 0 && fposmod(bt - vf(dat(c, K_dft)), BT_WRAP) > (hi > 255 ? D_STAGGER_T : D_FLINCH_T)) {
			hi = 0;
			derase(c, K_dfh);
		}
		int64_t old = mx < -0.5 ? int64_t(-mx - 1.0 + 0.5) : D_MX_A0 + 128 * D_MX_T0;
		int64_t oa = old % 128;
		int64_t ot = (old / 128) % 64;
		int64_t oh = old / 8192;
		bool held = fposmod(bt - vf(dget(c, K_dmt, -9.0)), BT_WRAP) > D_MX_HOLD;
		int64_t gq = vi(dget(c, K_gq, -2));
		if (hi != oh || std::llabs(ai - oa) >= 2 || std::llabs(ti - ot) >= 2 || ((ai != oa || ti != ot) && (held || q != gq))) {
			nmx = -1.0 - double(ai + 128 * ti + 8192 * hi);
		}
	}
	if (q == vi(dget(c, K_gq, -2)) && nmx == mx) {
		return;
	}
	if (nmx != mx) {
		dset(c, K_dmx, nmx);
		dset(c, K_dmt, bt);
	}
	int64_t old = vi(dget(c, K_gq, -2));
	if (q != old) {
		// (a worker: the clock as the pass began, so the pass gives the same whichever threads ran it)
		double t = tl_ctx ? mt_wall_t : std::fmod(double(Time::get_singleton()->get_ticks_usec()) / 1000000.0, 3600.0);
		double off = vf(dget(c, K_goff, hash01(phs[cid(c)]) * TAU));
		auto stride_rate = [this](double spd) {
			double k = clampf(spd / DI_SPEED, 0.0, 1.0);
			return TAU * spd / lerpf(9.0, 46.0, k);
		};
		if (old > 0) {
			off += t * stride_rate(double(old));
		}
		if (q > 0) {
			off -= t * stride_rate(double(q));
		}
		off = fposmod(off, TAU);
		dset(c, K_gq, q);
		dset(c, K_goff, off);
		gzs[cid(c)] = q > 0 ? double(q) * 8.0 + off : -1.0;
	}
	set_lift(c, lft[cid(c)]);
}

// Swarm._role_aim
Vector3 SwarmCore::role_aim(int64_t id, const Vector3 &to, double d, const Vector3 &aim) {
	int64_t r = vrole[id];
	if (r == ROLE_SPEAR) {
		return to;
	}
	if (r == ROLE_FLANK && d > 30.0) {
		Vector3 dir = v3div(to, d);
		Vector3 side = v3mul(v3cross_up(dir), vh(id, 17.9) < 0.5 ? 1.0 : -1.0);
		double rr = clampf((d - 25.0) * 0.7, 0.0, 60.0);
		return v3sub(v3add(to, v3mul(side, rr)), v3mul(v3mul(v3mul(dir, rr), 0.35), vh(id, 19.3)));
	}
	return aim;
}

// Swarm._hanging
bool SwarmCore::hanging(Dictionary &c, int64_t id, const Variant &p, double d) {
	if (vrole[id] != ROLE_HANG || dhas(c, K_rxt) || d < 35.0) {
		return false;
	}
	if (p_slot(p) >= SLOT_BASE) {
		return false;
	}
	if (MtCtx *x = tl_ctx) {
		return !(psn[x->pi].downed || psn[x->pi].latched);
	}
	Object *o = p;
	Variant dn = o->get(N_downed);
	if (dn.get_type() == Variant::BOOL && bool(dn)) {
		return false;
	}
	Variant lt = o->get(N_latched);
	return !(lt.get_type() == Variant::INT && int64_t(lt) > 0);
}

// Swarm._attn_flank
Vector3 SwarmCore::attn_flank(int64_t id, double d) {
	double a = hash01(double(id) * 0.7548777 + 5.3) * TAU;
	double r = clampf((d - 12.0) * 0.45, 0.0, ATTN_FLANK_R);
	return Vector3(float(gcos(a) * r), 0.0f, float(gsin(a) * r));
}

#define CALLBACK_ABORT(name)          \
	if (tl_ctx) {                     \
		tl_ctx->abort = true;         \
		return;                       \
	}                                 \
	if (shadow) {                     \
		if (aborted.is_empty()) {     \
			aborted = String(name);   \
		}                             \
		return;                       \
	}
#define CALLBACK_ABORT_V(name, val)   \
	if (tl_ctx) {                     \
		tl_ctx->abort = true;         \
		return val;                   \
	}                                 \
	if (shadow) {                     \
		if (aborted.is_empty()) {     \
			aborted = String(name);   \
		}                             \
		return val;                   \
	}

// Swarm._laser_follow
Vector3 SwarmCore::laser_follow(Dictionary &c, int64_t id, double dt) {
	goal[id] = G_GROUP;
	if (dhas(c, K_lfs) || dhas(c, K_lam)) { // (or turning its eye on a pilot: LaserNet THE EYE CONE)
		dset(c, K_lv, 0.0);
		return Vector3();
	}
	int64_t bi = bl[id];
	Vector3 bp = bpos[bi];
	Vector3 off = ofs[id];
	Vector3 av;
	if (MtCtx *x = tl_ctx) {
		av = mt_blob(x, bi)->b_av;
	} else {
		Dictionary b = blobs[bi];
		av = b.get(K_av, Vector3());
	}
	Vector3 pos = cps[id];
	double hx = double(bp.x) + double(off.x) + double(av.x) * ATTN_LEAD - double(pos.x);
	double hz = double(bp.z) + double(off.z) + double(av.z) * ATTN_LEAD - double(pos.z);
	Vector3 want(float(double(av.x) + hx * ATTN_GAIN), 0.0f, float(double(av.z) + hz * ATTN_GAIN));
	double sp = v3len(want);
	if (sp < 0.4) {
		dset(c, K_lv, 0.0);
		return Vector3();
	}
	if (sp > LASER_FOLLOW_V) {
		want = v3mul(want, LASER_FOLLOW_V / sp);
		sp = LASER_FOLLOW_V;
	}
	double y0 = double(yw[id]);
	yw[id] = float(y0 + clampf(angle_difference(y0, gatan2(-want.x, -want.z)), -LASER_TURN * dt, LASER_TURN * dt));
	dset(c, K_lv, sp);
	return want;
}

// Swarm._herd_move
Vector3 SwarmCore::herd_move(Dictionary &c, int64_t id, int64_t k, const Variant &p, const Vector3 &to, double d, double dt, bool pilot) {
	int64_t bi = bl[id];
	Vector3 bp = bpos[bi];
	Vector3 off = ofs[id];
	Vector3 av;
	if (MtCtx *x = tl_ctx) {
		av = mt_blob(x, bi)->b_av;
	} else {
		Dictionary b = blobs[bi];
		av = b.get(K_av, Vector3());
	}
	Vector3 pos = cps[id];
	double hx = double(bp.x) + double(off.x) + double(av.x) * ATTN_LEAD - double(pos.x);
	double hz = double(bp.z) + double(off.z) + double(av.z) * ATTN_LEAD - double(pos.z);
	double creep_at = minf(ATTN_PICK_R[k] * ATTN_CREEP_STOP, ATTN_CREEP_MAX);
	if (pilot && ag[bi] == 1 && d > creep_at && d > 0.1) {
		goal[id] = G_CREEP;
		double kk = (d - creep_at) / d;
		hx = double(to.x) * kk;
		hz = double(to.z) * kk;
		if (k == K_DESTROYER) {
			return charge(c, id, p, to, d, dt, Vector3(float(hx), 0.0f, float(hz)), ATTN_CREEP_V[k], false);
		}
		Vector3 cw = v3mul(v3norm(Vector3(float(hx), 0.0f, float(hz))), minf(ATTN_CREEP_V[k], len2d(hx, hz) * ATTN_GAIN));
		double cy = double(yw[id]);
		double ctr = kturn[k] * dt;
		double cturn = clampf(angle_difference(cy, gatan2(-cw.x, -cw.z)), -ctr, ctr);
		yw[id] = float(cy + cturn);
		if (k == K_GRAPPLER) {
			if ((fx[id] & X_GB) != 0) {
				fx[id] &= ~X_GB;
			}
			g_turn(c, cturn / maxf(dt, 0.001), (fx[id] & X_GST) != 0);
			fx[id] &= ~X_GST;
		}
		return cw;
	}
	if (k == K_DESTROYER) {
		return charge(c, id, p, to, d, dt, Vector3(float(hx), 0.0f, float(hz)), len2d(av.x, av.z) + len2d(hx, hz) * 0.5, false);
	}
	if (k == K_GRAPPLER && (fx[id] & X_GB) != 0) {
		fx[id] &= ~X_GB;
		g_turn(c, 0.0, true);
	}
	Vector3 want(float(double(av.x) + hx * ATTN_GAIN), 0.0f, float(double(av.z) + hz * ATTN_GAIN));
	double sp = v3len(want);
	if (sp < 0.4 || (double(av.x) * double(av.x) + double(av.z) * double(av.z) < 0.25 && hx * hx + hz * hz < HERD_SETTLE[k] * HERD_SETTLE[k])) {
		if (k == K_GRAPPLER && (fx[id] & X_GST) == 0) {
			fx[id] |= X_GST;
			g_turn(c, 0.0, true);
		} else if (k == K_GRAPPLER && (fx[id] & X_TV) != 0) {
			g_turn(c, 0.0, false);
		}
		return Vector3();
	}
	if (k == K_GRAPPLER && (fx[id] & X_GST) != 0) {
		fx[id] &= ~X_GST;
		g_turn(c, 0.0, true);
	}
	double top = kspeed[k];
	if (sp > top) {
		want = v3mul(want, top / sp);
	}
	double y0 = double(yw[id]);
	double tr = kturn[k] * dt;
	double turn = clampf(angle_difference(y0, gatan2(-want.x, -want.z)), -tr, tr);
	yw[id] = float(y0 + turn);
	if (k == K_GRAPPLER) {
		g_turn(c, turn / maxf(dt, 0.001), false);
	}
	return want;
}

// Swarm._charge (info: KINDS["destroyer"]; --nosep's all-pairs shouldering is the GDScript's only: the native step
// isn't used with --nosep)
Vector3 SwarmCore::charge(Dictionary &c, int64_t id, const Variant &p, const Vector3 &to, double d, double dt, const Vector3 &steer, double vcap, bool keen) {
	double yaw = double(yw[id]);
	double v = vv[id];
	bool herd = double(steer.x) != INF;
	Vector3 sv = herd ? steer : to;
	double sd = herd ? double(v3len(sv)) : d;
	double h1 = hash01(double(id) * 0.618034 + 3.7);
	double top = dtop(id);
	if (tl_ctx && tl_ctx->abort) {
		return Vector3();
	}
	auto d_accel = [this](double vv, double tp) {
		if (D_OLD_ACCEL) {
			return 5.0;
		}
		return lerpf(DI_ACCEL, DI_ACCEL_TOP, clampf(vv / tp, 0.0, 1.0));
	};
	if (dhas(c, K_dfv)) {
		v = vf(dat(c, K_dfv));
		yaw = vf(dat(c, K_dfy));
	} else if (herd && sd < ATTN_D_HOME) {
		v = maxf(v - DI_BRAKE * dt, 0.0);
		fx[id] &= ~X_DWU;
		if (v < D_WIND_V) {
			fx[id] &= ~X_DWL;
		}
	} else if (herd || (d < D_CHARGE_R && p_alive(p))) {
		double want = gatan2(-sv.x, -sv.z);
		if (sd > D_WEAVE_NEAR) {
			double h2 = hash01(double(id) * 1.3247 + 11.1);
			want += deg_to_rad(D_WEAVE_DEG) * clampf((sd - D_WEAVE_NEAR) / 200.0, 0.0, 1.0) * gsin(herd_t * (0.4 + 0.35 * h2) + h1 * 40.0);
		}
		if (vf(dget(c, K_dbk, 0.0)) > D_BLOCK_T) {
			dset(c, K_dsw, herd_t + D_SWING_T);
			derase(c, K_dbk);
		}
		if (dhas(c, K_dsw)) {
			if (herd_t < vf(dat(c, K_dsw))) {
				want += D_BLOCK_SWING * vf(dget(c, K_dsd, id % 2 == 0 ? 1.0 : -1.0));
			} else {
				derase(c, K_dsw);
			}
		}
		double err = angle_difference(yaw, want);
		double k = clampf((v - D_CRAWL) / (top - D_CRAWL), 0.0, 1.0);
		double rate = deg_to_rad(lerpf(DI_TURN_SLOW, DI_TURN, k)) * (keen ? ATTN_D_TURN_K : 1.0);
		yaw += clampf(err, -rate * dt, rate * dt);
		if (absf(err) < deg_to_rad(D_CHARGE_ARC)) {
			if (herd) {
				fx[id] &= ~X_DWU;
				fx[id] |= X_DWL;
				v = minf(v + d_accel(v, top) * dt, top);
			} else if ((fx[id] & X_DWU) != 0) {
				dwuv[id] = dwuv[id] - dt;
				if (dwuv[id] <= 0.0) {
					fx[id] &= ~X_DWU;
					fx[id] |= X_DWL;
					v = minf(v + d_accel(v, top) * dt, top);
				}
			} else if (v < D_WIND_V && (fx[id] & X_DWL) == 0 && [&]() {
						   if ((vhc[id] != 0)) {
							   return true;
						   }
						   if (MtCtx *x = tl_ctx) {
							   const MtCtx *mb = mt_blob(x, int64_t(bl[id]));
							   return mb->b_eng || double(v3len(mb->b_vel)) < 1.0;
						   }
						   Dictionary b = blobs[int64_t(bl[id])];
						   return bool(b.get(K_engaged, false)) || double(v3len(Vector3(b[K_vel]))) < 1.0;
					   }()) {
				CALLBACK_ABORT_V("_d_wind", Vector3());
				cb(C_d_wind, c);
				cb_unsafe();
			} else {
				fx[id] |= X_DWL;
				v = minf(v + d_accel(v, top) * dt, top);
			}
		} else {
			v = maxf(v - DI_BRAKE * dt, minf(v, D_CRAWL));
			fx[id] &= ~X_DWU;
		}
	} else {
		v = maxf(v - DI_BRAKE * dt, 0.0);
		fx[id] &= ~X_DWU;
		if (v < D_WIND_V) {
			fx[id] &= ~X_DWL;
		}
	}
	if (v > vcap) {
		v = maxf(vcap, v - DI_BRAKE * ATTN_D_BRAKE_K * dt);
	}
	if (dlog && !herd) {
		CALLBACK_ABORT_V("_dlog_charge", Vector3());
		cb(C_dlog_charge, c, p, to, d, yaw, v, dt);
	}
	if (herd_log && d < 40.0 && !dhas(c, K_hl)) {
		dset(c, K_hl, true);
		if (!shadow) {
			char buf[96];
			snprintf(buf, sizeof(buf), "HERDARRIVE #%lld t %.2f v %.1f", (long long)vi(c[K_id]), herd_t, v);
			UtilityFunctions::print(String(buf));
		}
	}
	yw[id] = float(yaw);
	vv[id] = v;
	vhc[id] = 1;
	d_gait(c, v, yaw, dt);
	Vector3 fwd(float(-gsin(yaw)), 0.0f, float(-gcos(yaw)));
	Vector3 pos = cps[id];
	if (p_alive(p) && p_agl(p) < DI_H + 1.0 && cd[id] <= 0.0 && v > 4.0) {
		bool foot = false;
		if (MtCtx *x = tl_ctx) {
			foot = psn[x->pi].foot;
		} else {
			Object *po = p;
			Variant ph = po->get("phase");
			foot = ph.get_type() != Variant::NIL && ph != Variant(String("mech"));
		}
		if (!foot) {
			double along = double(v3dot(to, fwd));
			double across = absf(double(to.x) * double(fwd.z) - double(to.z) * double(fwd.x));
			if (along > -DI_LEN * 0.3 && along < DI_LEN * 0.5 + 2.0 && across < DI_R + 1.5) {
				CALLBACK_ABORT_V("_nx_d_hit", Vector3());
				cb(C_nx_d_hit, id, p, pos, yaw, v, top, along, across);
				cb_unsafe();
			}
		}
	}
	if (soft_n > 0 && v > D_CRUSH_V) {
		CALLBACK_ABORT_V("_under_foot", Vector3());
		cb(C_under_foot, c, pos, fwd, v, di_info);
		cb_unsafe();
	}
	return v3mul(fwd, v);
}

// _gput's early return natively, the rest called back
#define GPUT(c, id, p) q_gput(c, id, p)
void SwarmCore::q_gput(Dictionary &c, int64_t id, const Vector3 &p) {
	int64_t kk = floori(double(p.x) / 32.0) * 65536 + (floori(double(p.z) / 32.0) & 0xFFFF);
	if (gin[id] != 0 && gk[id] == kk) {
		return;
	}
	if (MtCtx *x = tl_ctx) {
		MtOp o;
		o.kind = OP_GPUT;
		o.id = id;
		o.px = int32_t(x->dcs.size());
		o.py = int32_t(x->vecs.size());
		x->dcs.push_back(c);
		x->vecs.push_back(p);
		x->cur.push_back(o);
	} else if (shadow) {
		noted += "gput ";
	} else {
		cb(C_gput, c, id, p);
	}
}

// Swarm._behave
void SwarmCore::behave(Dictionary &c, int64_t id, double dt) {
	int64_t f = fl[id];
	thk[id] = float(herd_t);
	if ((fx[id] & X_BL) != 0) {
		CALLBACK_ABORT("_g_bleed");
		cb(C_g_bleed, c, dt);
		cb_unsafe();
	}
	if (f & (F_LATCHED | F_SWING | F_DOWN)) {
		goal[id] = G_BUSY;
	}
	if (f & F_LATCHED) {
		return;
	}
	if (f & F_SWING) {
		CALLBACK_ABORT("_do_swing");
		cb(C_do_swing, c, dt);
		cb_unsafe();
		if (alv[id] != 0) {
			cb(C_gput, c, id, cps[id]);
		}
		return;
	}
	if (f & F_DOWN) {
		CALLBACK_ABORT("_down_step");
		cb(C_down_step, c, dt);
		cb_unsafe();
		return;
	}
	Vector3 pos = cps[id];
	int64_t ti = -1;
	double d = INF;
	double bk = INF;
	int64_t pj = -1;
	double pd = INF;
	int64_t kid = ki[id];
	int64_t cl = (attn_on && (f & (F_AIR | F_WIND)) == 0 && kid != K_LASER) ? int64_t(atk[id]) - 1 : -2;
	if (tl_ctx != nullptr) {
		// (a worker: the same scan over the pass's own rows of the targets, mt_pilots)
		const MtPilot *ps = psn.data();
		const int64_t n_ = tn;
		const bool dst = kid == K_DESTROYER;
		const double px0 = double(pos.x), pz0 = double(pos.z);
		for (int64_t j = 0; j < n_; j++) {
			const MtPilot &q = ps[j];
			double dd = len2d(q.px - px0, q.pz - pz0);
			if (q.pil) {
				if (dd < pd) {
					pd = dd;
					pj = j;
				}
				if (cl != -2 && q.slot != cl) {
					continue;
				}
			}
			double kk = dd * (dst ? q.wd : q.w);
			if (kk < bk) {
				bk = kk;
				d = dd;
				ti = j;
			}
		}
	} else {
		Arr<double> &tw_ = kid == K_DESTROYER ? twd : tw;
		for (int64_t j = 0; j < tn; j++) {
			double dd = len2d(tpx[j] - double(pos.x), tpz[j] - double(pos.z));
			if (tpil[j] != 0) {
				if (dd < pd) {
					pd = dd;
					pj = j;
				}
				if (cl != -2 && tslot[j] != cl) {
					continue;
				}
			}
			double kk = dd * tw_[j];
			if (kk < bk) {
				bk = kk;
				d = dd;
				ti = j;
			}
		}
	}
	if ((f & F_PREY) != 0 && tl_ctx != nullptr) {
		// (a worker: its prey found among the targets by which object it is, read where it lies in the Dictionary:
		// never as a Variant of its own, a count on the prey from every thread whose BETA are after it)
		if (!mt_raw_ok) {
			tl_ctx->abort = true;
			return;
		}
		ti = -1;
		if (dhas(c, K_prey)) {
			const Dictionary &cc = c;
			const Variant &pv = cc[tkey(K_prey)];
			const uint8_t *raw = reinterpret_cast<const uint8_t *>(pv._native_ptr());
			int32_t ty = 0;
			uint64_t a = 0, b = 0;
			std::memcpy(&ty, raw, 4);
			std::memcpy(&a, raw + 8, 8);
			std::memcpy(&b, raw + 16, 8);
			if (ty == int32_t(Variant::OBJECT)) {
				const MtPilot *ps = psn.data();
				for (int64_t j = 0; j < tn; j++) {
					if (ps[j].isobj && ps[j].o0 == a && ps[j].o1 == b) {
						ti = j;
						break;
					}
				}
			}
		}
		if (ti >= 0) {
			d = len2d(tpx[ti] - double(pos.x), tpz[ti] - double(pos.z));
		} else {
			fl[id] &= ~uint8_t(F_PREY);
			derase(c, K_prey);
		}
	} else if (f & F_PREY) {
		ti = tobj.find(c.get(K_prey, Variant()));
		if (ti >= 0) {
			d = len2d(tpx[ti] - double(pos.x), tpz[ti] - double(pos.z));
		} else {
			fl[id] &= ~uint8_t(F_PREY);
			derase(c, K_prey);
		}
	}
	int64_t far_unit = -1;
	if (ti >= 0 && tpil[ti] == 0 && (f & F_PREY) == 0 && kid != K_LASER && d > (kid == K_DESTROYER ? D_CHARGE_R : ATTN_LOSE_R[kid])) {
		far_unit = ti;
		ti = -1;
	}
	bool herd = ti < 0 && (pj >= 0 || far_unit >= 0);
	if (herd && pj < 0) {
		pj = far_unit;
		pd = d;
	}
	bool keen = cl >= 0 && ti >= 0 && tpil[ti] != 0;
	if (herd) {
		ti = pj;
		d = pd;
	}
	bool has_vg = false;
	Vector2 vg;
	if ((fx[id] & X_LP) != 0 && kid == K_DESTROYER) {
		Vector2 lp = lpv[id];
		double dl = len2d(double(lp.x) - double(pos.x), double(lp.y) - double(pos.z));
		if (dl < 40.0 || (dl < D_VG_ARRIVE && (vf(dget(c, K_dbk, 0.0)) > D_BLOCK_T || dhas(c, K_dsw)))) {
			derase(c, K_lps);
			fx[id] &= ~X_LP;
		} else if (herd || ti < 0) {
			vg = lp;
			has_vg = true;
			herd = false;
			d = dl;
		}
	}
	nd[id] = d;
	lod[id] = float(minf(d * (ti >= 0 && !has_vg ? double(tlk[ti]) : 1.0), pd * (pj >= 0 ? double(tlk[pj]) : 1.0)));
	// THE SHIELDS (Swarm._nx_shield): a shield on post round its Laser-class; a pilot close in, the hunt below
	if ((fx[id] & X_SP) != 0 && (f & F_PREY) == 0 && pd > (kid == K_GRAPPLER ? SHIELD_BREAK : SHIELD_D_BREAK)) {
		CALLBACK_ABORT("_nx_shield");
		cb(C_nx_shield, c, id, pj, dt);
		cb_unsafe();
		return;
	}
	if (ti < 0 && !has_vg) {
		goal[id] = G_NONE;
		GPUT(c, id, pos);
		return;
	}
	goal[id] = has_vg ? G_VANGUARD : (herd ? G_HERD : G_HUNT);
	Variant p;
	if (MtCtx *x = tl_ctx) {
		x->pi = has_vg ? tn : ti; // (a worker: the pilots' snapshot, mt_pilots; never the object: no count on it from every thread)
	} else {
		p = has_vg ? vanguard : tobj[ti];
	}
	Vector3 to = has_vg ? Vector3(float(double(vg.x) - double(pos.x)), 0.0f, float(double(vg.y) - double(pos.z)))
						: Vector3(float(tpx[ti] - double(pos.x)), 0.0f, float(tpz[ti] - double(pos.z)));
	d = v3len(to);
	int64_t k = kid;
	// THE ROAD RAILS (Swarm._behave's, RoadRails.way): in a city, far from what it's after, down the big roads
	if (!rails.empty() && d > rail_near && k != K_LASER) {
		double rx, rz;
		if (rail_way(double(pos.x), double(pos.z), double(pos.y), double(to.x) / d, double(to.z) / d, hash01(double(id) * 0.618034 + 0.17), rx, rz)) {
			to = Vector3(float(rx * d), 0.0f, float(rz * d));
			railed.fetch_add(1, std::memory_order_relaxed);
		}
	}
	double cdv = maxf(cd[id] - dt, 0.0);
	cd[id] = cdv;
	Vector3 move;
	double yaw = std::numeric_limits<double>::quiet_NaN();
	if (herd) {
		move = herd_move(c, id, k, p, to, d, dt, tpil[ti] != 0);
		if (mt_stopped()) {
			return;
		}
		pos = cps[id];
	} else if (k == K_DESTROYER) {
		move = charge(c, id, p, to, has_vg ? minf(d, D_CHARGE_R - 1.0) : d, dt, Vector3(INF, INF, INF), INF, keen);
		if (mt_stopped()) {
			return;
		}
		pos = cps[id];
	} else if (k == K_TANK) {
		if (f & F_AIR) {
			CALLBACK_ABORT("_fly");
			cb(C_fly, c, p, dt);
			cb_unsafe();
			return;
		}
		if (f & F_WIND) {
			CALLBACK_ABORT("_tank_coiled");
			cb(C_tank_coiled, c, id, k, p, ti, to, d, pos, dt);
			cb_unsafe();
			return;
		}
		bool hang = false;
		if (d > 0.1) {
			Vector3 aim = v3add(to, Vector3(rgx[id], 0.0f, rgz[id]));
			double top = kspeed[k] * double(vspd[id]);
			if (keen) {
				aim = v3add(to, attn_flank(id, d));
				top *= ATTN_RUSH[k];
			}
			aim = role_aim(id, to, d, aim);
			if (p_agl(p) > LEAP_HIGH_AGL) {
				// (its prey up off the ground: its own distance from the point under it, a ring it leaps from, the
				// Developer 2026-11-18, "tanks massing all on one spot below me": Swarm._behave's Tank branch)
				Vector3 off = v3sub(aim, to);
				double rmin = lerpf(T_RING_MIN, T_RING_MAX, hash01(double(id) * 1.3247 + 7.7));
				float ol = v3len(off);
				if (double(ol) < rmin) {
					if (ol > 0.5f) {
						off = v3mul(off, rmin / double(ol));
					} else {
						double a = hash01(double(id) * 0.7548777 + 5.3) * TAU;
						off = Vector3(float(gcos(a) * rmin), 0.0f, float(gsin(a) * rmin));
					}
					aim = v3add(to, off);
				}
			}
			hang = hanging(c, id, p, d);
			if (hang) {
				aim = v3sub(to, v3mul(v3norm(to), HANG_D));
				top *= 0.7;
			}
			move = v3mul(v3norm(aim), minf(top, double(v3len(aim)) / maxf(dt, 0.001)));
			double y0 = double(yw[id]);
			double tr = kturn[k] * dt;
			yaw = y0 + clampf(angle_difference(y0, gatan2(-to.x, -to.z)), -tr, tr);
			yw[id] = float(yaw);
		}
		double nerve = std::fmod(double(id) * 0.6180339887, 1.0);
		double eager = lerpf(LEAP_EAGER_X, LEAP_EAGER_Y, std::fmod(double(id) * 0.7548776662 + 0.31, 1.0));
		if (!hang && cdv <= 0.0 && d < lerpf(LEAP_NERVE_D, keen ? ATTN_LEAP_D : 70.0, nerve) && (d > LEAP_MIN_D || p_agl(p) > LEAP_HIGH_AGL) && p_alive(p)) {
			if ((tl_ctx ? hrand(id, tick, 1) : UtilityFunctions::randf()) < dt * (keen ? ATTN_LEAP_RATE : 1.2) * eager && double(p_sim_pos(p).y) + BODY_Y - double(pos.y) < LEAP_RISE_MAX + LATCH_R) {
				CALLBACK_ABORT("_nx_wind");
				cb(C_nx_wind, c, id, p);
				cb_unsafe();
			}
		}
	} else if (k == K_LASER) {
		move = laser_follow(c, id, dt);
	} else {
		if (d > 0.1) {
			Vector3 aim = v3add(to, Vector3(rgx[id], 0.0f, rgz[id]));
			bool hold = k == K_GRAPPLER && d < G_CONTACT_R && p_alive(p) && p_agl(p) < SWING_START_AGL;
			double top = kspeed[k] * double(vspd[id]);
			aim = role_aim(id, to, d, aim);
			bool gstop = false;
			if (k == K_GRAPPLER && (fx[id] & X_PST) != 0) {
				if (fposmod(pstv[id] - bt, BT_WRAP) < BT_WRAP * 0.5) {
					gstop = true;
				} else {
					fx[id] &= ~X_PST;
				}
			}
			if (k == K_GRAPPLER && (fx[id] & X_GG) != 0 && !gstop) {
				if (std::fmod(double(id) * 0.6180339887 + 0.21, 1.0) < 0.45) { // _g_advances
					top *= G_GUARD_ADV;
				} else {
					gstop = true;
				}
			}
			if (keen) {
				top *= ATTN_RUSH[k];
				if (k == K_WARRIOR) {
					aim = v3add(to, attn_flank(id, d));
				}
			}
			if (k == K_GRAPPLER && !hold && !gstop && double(v3len(aim)) < G_SLOT_SETTLE) {
				gstop = true;
			}
			if (!hold && !gstop) {
				move = v3mul(v3norm(aim), minf(top, double(v3len(aim)) / maxf(dt, 0.001)));
			}
			if (k == K_GRAPPLER && (gstop && !hold) != ((fx[id] & X_GST) != 0)) {
				if (gstop && !hold) {
					fx[id] |= X_GST;
				} else {
					fx[id] &= ~X_GST;
				}
				g_turn(c, 0.0, true);
			}
			double y0 = double(yw[id]);
			double tr = kturn[k] * dt;
			double turn = clampf(angle_difference(y0, gatan2(-to.x, -to.z)), -tr, tr);
			yaw = y0 + turn;
			yw[id] = float(yaw);
			if (k == K_GRAPPLER) {
				if (hold != ((fx[id] & X_GB) != 0)) {
					if (hold) {
						fx[id] |= X_GB;
					} else {
						fx[id] &= ~X_GB;
					}
					g_turn(c, turn / maxf(dt, 0.001), true);
				} else if (turn != 0.0 || (fx[id] & X_TV) != 0) {
					g_turn(c, turn / maxf(dt, 0.001), false);
				}
				if (hold && turn != 0.0) {
					if (place_native(c, id) == false) {
						CALLBACK_ABORT("_place");
						cb(C_place, c, false);
					}
				}
			}
		}
		if (k == K_GRAPPLER) {
			// (the GDScript evaluates get()'s default every time: one draw. A worker: the BETA's own draw, mt hrand)
			double r = tl_ctx ? 0.5 + hrand(id, tick, 2) * 2.5 : UtilityFunctions::randf_range(0.5, 3.0);
			dcdv[id] = ((fx[id] & X_DCD) != 0 ? dcdv[id] : r) - dt;
			fx[id] |= X_DCD;
			if ((fx[id] & X_GG) != 0 && fposmod(bt - vf(dget(c, K_gsl, bt)), BT_WRAP) > G_GUARD_HOLD) {
				fx[id] &= ~X_GG;
			}
		}
		if (k == K_GRAPPLER && grapp_log) {
			dset(c, K_ct, (d < G_CONTACT_R && p_alive(p)) ? vf(dget(c, K_ct, 0.0)) + dt : 0.0);
		}
		if (cdv <= 0.0 && p_alive(p)) {
			if (k == K_WARRIOR) {
				if (d < 7.0 && p_agl(p) < 6.0 && tm[ti] != TM_UP) {
					CALLBACK_ABORT("_nx_bite");
					cb(C_nx_bite, c, id, p, ti);
					cb_unsafe();
				}
			} else {
				// (_nx_g_attack's own tests, all but what it reads off the pilot's motion and its random draw: only
				// called when one of its two attacks could start)
				bool swing = d < SWING_START_R && p_agl(p) < SWING_START_AGL;
				bool dash = !swing && ((fx[id] & X_DCD) != 0 ? dcdv[id] : 0.0) <= 0.0 && d > G_DASH_MIN && d < G_DASH_MAX && p_agl(p) < SWING_START_AGL && clw[id] != 3;
				if (swing || dash) {
					CALLBACK_ABORT("_nx_g_attack");
					bool done = bool(cb(C_nx_g_attack, c, id, p, ti, d, keen, dt));
					cb_unsafe();
					if (done) {
						return;
					}
				}
			}
		}
	}
	if (trace_on && trace_ids.has(id)) {
		if (shadow) {
			noted += "trace ";
		} else {
			cb(C_trace_think, c, id, ti, herd, d, move, dt);
		}
	}
	if (!v3zero(move)) {
		pos = v3add(pos, v3mul(move, dt));
		double hb = mover->ground(id, double(pos.x), double(pos.y), double(pos.z), true);
		pos.y = float(hb);
		cps[id] = pos;
		Vector3 bp = bpos[bl[id]];
		Vector3 local(float(double(pos.x) - double(bp.x)), 0.0f, float(double(pos.z) - double(bp.z)));
		int64_t o = id * 4;
		if (double(local.x) >= double(rc[o]) && double(local.z) >= double(rc[o + 1]) && double(local.x) < double(rc[o + 2]) && double(local.z) < double(rc[o + 3])) {
			if (std::isnan(yaw)) {
				yaw = double(yw[id]);
			}
			Transform3D t(Basis(Vector3(0, 1, 0), float(yaw)), local);
			q_xf(id, t, (tick + id) % 10 == 0 ? 3 : 1); // (its chunk's MultiMesh, with _xfm; every 10th tick the far one)
		} else {
			q_place(c, true);
		}
	}
	if (k <= K_WARRIOR && d < kr[k] + 3.5 && p_alive(p) && (alv[id] != 0) && p_agl(p) < kh[k] + RAM_AGL) {
		CALLBACK_ABORT("_contact");
		cb(C_contact, c, id, k, p, ti, to, d);
		cb_unsafe();
	}
	if (alv[id] != 0) {
		GPUT(c, id, pos);
	} else {
		q_gdel(id);
	}
}

int64_t SwarmCore::every_impl(Dictionary &c, int64_t id) {
	double ndv = nd[id] > 0.0 ? double(lod[id]) : 0.0;
	int64_t every = ndv <= LOD_NEAR ? ((ndv <= LOD_CLOSE || (fl[id] & LOD_BUSY) != 0) ? 1 : 2) : (ndv <= LOD_FAR ? 3 : 6);
	if (every > 1 && ki[id] == K_DESTROYER && (fx[id] & X_DWL) != 0) {
		every = ndv <= D_ACTIVE_R ? 1 : 3;
	}
	if (every > 1 && zoom_mag > 1.0 && bool(cb(C_in_zoom, cps[id]))) {
		every = 1;
	}
	if (half && every > 1) {
		every = (every + 1) / 2; // (--half-ai: this tick is two: every 2nd / 3rd / 6th tick are every 1st / 2nd / 3rd of these)
	}
	return every;
}

int64_t SwarmCore::every_of(const Dictionary &p_c, int64_t p_id) {
	Dictionary c = p_c;
	return every_impl(c, p_id);
}

// One BETA carried on along its last step's velocity (near a human, inside its chunk's box): true if it was.
bool SwarmCore::glide_one(Dictionary &c, int64_t id, double dt, double gr2) {
	int64_t g2 = id * 2;
	if (!glide_on || (gv[g2] == 0.0f && gv[g2 + 1] == 0.0f) || (fl[id] & GLIDE_NO) != 0) {
		return false;
	}
	Vector3 gp = cps[id];
	bool gnear = false;
	const PackedVector3Array &hum = humans; // (the const read: a worker must not set off the array's copy-on-write)
	for (int64_t h = 0; h < hum.size(); h++) {
		const Vector3 &q = hum[h];
		double qx = double(q.x) - double(gp.x), qz = double(q.z) - double(gp.z);
		if (qx * qx + qz * qz < gr2) {
			gnear = true;
			break;
		}
	}
	if (!gnear) {
		return false;
	}
	double gx = double(gv[g2]) * dt;
	double gz = double(gv[g2 + 1]) * dt;
	Vector3 gbp = bpos[bl[id]];
	double glx = double(gp.x) + gx - double(gbp.x);
	double glz = double(gp.z) + gz - double(gbp.z);
	int64_t go = id * 4;
	if (!(glx >= double(rc[go]) && glz >= double(rc[go + 1]) && glx < double(rc[go + 2]) && glz < double(rc[go + 3]))) {
		return false;
	}
	cps[id] = Vector3(float(double(gp.x) + gx), gp.y, float(double(gp.z) + gz));
	ga[g2] = float(double(ga[g2]) + gx);
	ga[g2 + 1] = float(double(ga[g2 + 1]) + gz);
	Transform3D gt(Basis(Vector3(0, 1, 0), float(double(yw[id]))), Vector3(float(glx), 0.0f, float(glz)));
	q_xf(id, gt, 1);
	return true;
}

// --half-ai: the tick the swarm sits out. The glide only: nothing thinks, nothing is hit, the grid stays as it was.
int64_t SwarmCore::glide(double p_dt) {
	if (!bound || !half) {
		return 0;
	}
	begin_tick();
	shadow = false;
	const double gr2 = GLIDE_R * GLIDE_R;
	int64_t n = 0;
	for (int64_t i = 0; i < active.size(); i++) {
		Dictionary c = active[i];
		int64_t id = vi(c[K_id]);
		if (alv[id] != 0 && (fx[id] & X_INERT) == 0 && glide_one(c, id, p_dt, gr2)) {
			n++;
		}
	}
	return n;
}

// update()'s loop over the active list: one creature of it. True: it thought (_behave) this tick.
bool SwarmCore::step_one_impl(Dictionary &c, int64_t id, double dt, double gr2) {
	if (alv[id] == 0) {
		if (gin[id] != 0) {
			q_gdel(id);
		}
		return false;
	}
	if ((fx[id] & X_INERT) != 0) {
		return false;
	}
	int64_t every = every_impl(c, id);
	int64_t g2 = id * 2;
	if (every > 1 && (tick + id) % every != 0) {
		if (glide_one(c, id, half ? dt * 0.5 : dt, gr2)) { // (--half-ai: the other tick's share went on the tick between, glide())
			if (MtCtx *x = tl_ctx) {
				x->glided++;
			} else {
				glided++;
			}
			return false;
		}
		if (gin[id] == 0 && (fl[id] & F_LATCHED) == 0) {
			if (MtCtx *x = tl_ctx) {
				MtOp o; // (straight into the grid, as _gput does for one not in it)
				o.kind = OP_GPUT;
				o.id = id;
				o.px = int32_t(x->dcs.size());
				o.py = int32_t(x->vecs.size());
				x->dcs.push_back(c);
				x->vecs.push_back(cps[id]);
				x->cur.push_back(o);
			} else {
				cb(C_gput, c, id, cps[id]);
			}
		}
		return false;
	}
	if (MtCtx *x = tl_ctx) {
		// (a worker: one bleeding, mid-swing or down is GDScript's to step (_g_bleed, _do_swing, _down_step): left as
		// it is for the main thread, before anything of it is written)
		if ((fx[id] & X_BL) != 0 || ((fl[id] & F_LATCHED) == 0 && (fl[id] & (F_SWING | F_DOWN)) != 0)) {
			x->abort = true;
			return false;
		}
	}
	if (ga[g2] != 0.0f || ga[g2 + 1] != 0.0f) {
		Vector3 rp = cps[id];
		cps[id] = Vector3(float(double(rp.x) - double(ga[g2])), rp.y, float(double(rp.z) - double(ga[g2 + 1])));
		ga[g2] = 0.0f;
		ga[g2 + 1] = 0.0f;
	}
	Vector3 pre = cps[id];
	double sdt = dt * double(every);
	if (prof_on) {
		double bt0 = prof_now();
		behave(c, id, sdt);
		prof_add("(behave)", prof_now() - bt0);
	} else {
		behave(c, id, sdt);
	}
	if (tl_ctx && tl_ctx->abort) {
		return false; // (its step would call into GDScript: put back and left for the main thread, step_one)
	}
	if (trace_on && trace_ids.has(id)) {
		Vector3 np = cps[id];
		char buf[96];
		snprintf(buf, sizeof(buf), "STALLTRACE #%lld after its step (%.1f, %.1f)", (long long)id, double(np.x), double(np.z));
		UtilityFunctions::print(String(buf));
	}
	if ((every > 1 || half) && glide_on && (alv[id] != 0) && (fl[id] & GLIDE_NO) == 0) {
		Vector3 np = cps[id];
		double vx = (double(np.x) - double(pre.x)) / sdt;
		double vz = (double(np.z) - double(pre.z)) / sdt;
		double vmax = kspeed[ki[id]] * 2.0 + 5.0;
		if (vx * vx + vz * vz < vmax * vmax) {
			gv[g2] = float(vx);
			gv[g2 + 1] = float(vz);
		} else {
			gv[g2] = 0.0f;
			gv[g2 + 1] = 0.0f;
		}
	} else {
		gv[g2] = 0.0f;
		gv[g2 + 1] = 0.0f;
	}
	return true;
}

// update()'s loop over the active list
int64_t SwarmCore::step(double dt) {
	if (!bound) {
		return 0;
	}
	shadow = false;
	aborted = String();
	int64_t stepped = 0;
	glided = 0;
	double gr2 = GLIDE_R * GLIDE_R;
	for (int64_t i = 0; i < active.size(); i++) {
		Dictionary c = active[i];
		int64_t id = vi(c[K_id]);
		if (step_one(c, id, dt, gr2)) {
			stepped++;
		}
	}
	sw->set(S_glided, glided);
	return stepped;
}

String SwarmCore::behave_shadow(const Dictionary &p_c, int64_t p_id, double p_dt) {
	shadow = true;
	aborted = String();
	noted = String();
	Dictionary c = p_c;
	behave(c, p_id, p_dt);
	shadow = false;
	return aborted;
}

// _place(c, false) for a living creature in its own chunk (no migration, not mid-swing); false: not this case
bool SwarmCore::place_native(Dictionary &c, int64_t id) {
	if (alv[id] == 0 || dhas(c, K_mv) || (fl[id] & F_SWING) != 0) {
		return false;
	}
	if (gin[id] == 0 && dtc[id] == 0) {
		return false;
	}
	Vector3 bp;
	if (MtCtx *x = tl_ctx) {
		bp = mt_blob(x, int64_t(bl[id]))->b_pos;
	} else {
		Dictionary b = blobs[int64_t(bl[id])];
		bp = b[K_pos];
	}
	Vector3 p = cps[id];
	Vector3 local(float(double(p.x) - double(bp.x)), 0.0f, float(double(p.z) - double(bp.z)));
	Dictionary ch = aget(chv, id); // (STAGE 4: Swarm._chv, was c["ch"])
	Rect2 r = ch.get(tkey(K_rect), Variant());
	if (!r.has_point(Vector2(local.x, local.z)) || vi(ch.get(tkey(K_mv), 0)) != 0) {
		return false;
	}
	if (gin[id] != 0) {
		GPUT(c, id, p);
	}
	Transform3D pt(Basis(Vector3(0, 1, 0), float(double(yw[id]))), local);
	q_xf(id, pt, 1); // (its chunk's MultiMesh, with _xfm)
	return true;
}

// Swarm._sep_pair
void SwarmCore::sep_pair(int64_t i, int64_t j, double sep, double rate, double dx, double dz) {
	double ei = s_ev[i];
	double ej = s_ev[j];
	if ((ei == 0.0 && ej == 0.0) || s_cnt[i] >= SEP_NEIGH_CAP || s_cnt[j] >= SEP_NEIGH_CAP) {
		return;
	}
	double l = std::sqrt(dx * dx + dz * dz);
	if (l < 0.01) {
		double a = double(i * 7 + j * 13);
		dx = gcos(a);
		dz = gsin(a);
		l = 0.0;
	} else {
		dx /= l;
		dz /= l;
	}
	double mi = s_m[i];
	double mj = s_m[j];
	if ((s_k[i] == K_DESTROYER) != (s_k[j] == K_DESTROYER)) {
		mi = s_k[i] == K_DESTROYER ? M_DESTROYER : minf(mi, M_GRAPPLER);
		mj = s_k[j] == K_DESTROYER ? M_DESTROYER : minf(mj, M_GRAPPLER);
	}
	double push = (sep - l) / (mi + mj);
	if (trace_on && !shadow) {
		// (the stall watch's STALLTRACE, as _sep_pair prints it)
		int64_t qs[2] = { i, j };
		for (int64_t q : qs) {
			int64_t o = q == i ? j : i;
			Dictionary &tc = s_c[q];
			Dictionary &oc = s_c[o];
			if (trace_ids.has(tc[K_id])) {
				char buf[200];
				static const char *const KIND_OF[5] = { "tank", "warrior", "grappler", "destroyer", "laser" }; // (Swarm.KIND_OF)
				const int64_t ok_ = int64_t(ki[vi(oc[K_id])]);
				String kind = ok_ >= 0 && ok_ < 5 ? KIND_OF[ok_] : "?";
				snprintf(buf, sizeof(buf), "STALLTRACE #%lld pair with #%lld %s (mass %.0f, fl %d, %s) at %.1f m (sep %.1f)", (long long)vi(tc[K_id]),
						(long long)vi(oc[K_id]), kind.utf8().get_data(), s_m[o], int(fl[vi(oc[K_id])]), (o >= sn_anc && o < sn_b) ? "anchor" : "mover", l, sep);
				UtilityFunctions::print(String(buf));
			}
		}
	}
	double pi = push * mj * minf(1.0, rate * ei);
	double pj = push * mi * minf(1.0, rate * ej);
	s_dx[i] += dx * pi;
	s_dz[i] += dz * pi;
	s_dx[j] -= dx * pj;
	s_dz[j] -= dz * pj;
	s_cnt[i] += 1;
	s_cnt[j] += 1;
	sep_pairs += 1;
}

// Swarm._d_contact
void SwarmCore::d_contact(int64_t i, int64_t j, double dx, double dz) {
	double l = std::sqrt(dx * dx + dz * dz);
	double nx = 1.0;
	double nz = 0.0;
	if (l > 0.01) {
		nx = dx / l;
		nz = dz / l;
	} else {
		double a = double(i * 7 + j * 13);
		nx = gcos(a);
		nz = gsin(a);
	}
	double pen = D_BODY - l;
	double mi = s_m[i];
	double mj = s_m[j];
	if (trace_on && !shadow && (trace_ids.has(s_c[i][K_id]) || trace_ids.has(s_c[j][K_id]))) {
		char buf[200];
		snprintf(buf, sizeof(buf), "STALLTRACE body contact #%lld (sev %.0f%s) with #%lld (sev %.0f%s), %.1f m", (long long)vi(s_c[i][K_id]), s_ev[i],
				i >= sn_anc ? " anchor" : "", (long long)vi(s_c[j][K_id]), s_ev[j], j >= sn_anc ? " anchor" : "", l);
		UtilityFunctions::print(String(buf));
	}
	double si = mj / (mi + mj);
	double sj = mi / (mi + mj);
	if (s_ev[j] == 0.0) {
		si = 1.0;
	}
	if (s_ev[i] == 0.0) {
		sj = 1.0;
	}
	if (s_ev[i] > 0.0) {
		s_dx[i] += nx * pen * si;
		s_dz[i] += nz * pen * si;
	}
	if (s_ev[j] > 0.0) {
		s_dx[j] -= nx * pen * sj;
		s_dz[j] -= nz * pen * sj;
	}
	Dictionary &ci = s_c[i];
	Dictionary &cj = s_c[j];
	double vi_ = i < sn_anc ? vv[cid(ci)] : 0.0;
	double vj_ = j < sn_anc ? vv[cid(cj)] : 0.0;
	double yi = double(yw[cid(ci)]);
	double yj = double(yw[cid(cj)]);
	double ti = vi_ * (gsin(yi) * nx + gcos(yi) * nz);
	double tj = -vj_ * (gsin(yj) * nx + gcos(yj) * nz);
	double closing = ti + tj;
	if (closing > 0.0) {
		if (ti > 0.0) {
			s_brk[i] = maxf(s_brk[i], minf(ti, closing * si * 2.0));
		}
		if (tj > 0.0) {
			s_brk[j] = maxf(s_brk[j], minf(tj, closing * sj * 2.0));
		}
	}
}

void SwarmCore::separate(double dt) {
	if (!bound) {
		return;
	}
	shadow = false;
	separate_impl(dt);
}

String SwarmCore::separate_shadow(double dt) {
	shadow = true;
	noted = String();
	separate_impl(dt);
	shadow = false;
	return noted;
}

// Swarm._st_hits_gd: the sturdy blocks' tests, the pushes left to the GDScript (_st_apply). K_LASER 4, F_LATCHED 1 | F_AIR 4.
// Swarm._st_apply, contact by contact (the GDScript's order and arithmetic: a Vector3's floats, the rest doubles).
int64_t SwarmCore::st_apply_one(Dictionary &c, int64_t id, int64_t bid, const Vector3 &push) {
	int64_t walled = 0;
	const float *sc = st_sc;
	Vector3 p = v3add(cps[id], push);
	p.y = float(height_terrain(double(p.x), double(p.z)));
	cps[id] = p;
	const bool destroyer = ki[id] == K_DESTROYER;
	if (destroyer && bid >= 0 && bid * 6 + 1 < st_nsc) {
		const Vector3 bc(sc[bid * 6], 0.0f, sc[bid * 6 + 1]);
		const double y = double(yw[id]);
		const Vector3 fw(float(-gsin(y)), 0.0f, float(-gcos(y)));
		const Vector3 nrm = push.normalized();
		const double into = -double(fw.dot(nrm));
		const double v = vv[id];
		if (into > 0.0 && v > 0.0) {
			vv[id] = maxf(v * (1.0 - into * st_brake / st_tps), 0.0);
			vhc[id] = 1;
		}
		Vector3 tang = fw - nrm * fw.dot(nrm);
		if (double(tang.length()) < 0.35) {
			tang = Vector3(p.x - bc.x, 0.0f, p.z - bc.z); // (square on: for the end of the face it's nearer)
			tang -= nrm * tang.dot(nrm);
		}
		dset(c, K_dsd, double(Vector3(float(-gcos(y)), 0.0f, float(gsin(y))).dot(tang)) > 0.0 ? 1.0 : -1.0);
		dset(c, K_dsw, herd_t + D_SWING_T);
		walled++;
	}
	if (!destroyer && dtc[id] != 0 && double(push.length_squared()) < st_quiet2 && !st_every) {
		if (gin[id] != 0) {
			GPUT(c, id, p);
		}
	} else if (!destroyer || vv[id] < 1.0) {
		if (!place_native(c, id)) {
			q_place(c, false);
			if (tl_ctx == nullptr) {
				cb_unsafe();
			}
		}
	} else if (gin[id] != 0) {
		GPUT(c, id, p);
	}
	return walled;
}

int64_t SwarmCore::sturdy_apply(const Array &p_hits, const PackedFloat32Array &p_sc, double p_brake, double p_quiet2, bool p_every) {
	if (!bound) {
		return 0;
	}
	begin_tick(); // (once a tick: the buffers and the clock as they are now, after the step's and the separation's call backs)
	int64_t walled = 0;
	st_sc = p_sc.ptr();
	st_nsc = p_sc.size();
	st_brake = p_brake;
	st_quiet2 = p_quiet2;
	st_every = p_every;
	st_tps = double(Engine::get_singleton()->get_physics_ticks_per_second());
	const int64_t n = p_hits.size();
	for (int64_t q = 0; q + 2 < n; q += 3) {
		Dictionary c = p_hits[q];
		const int64_t id = vi(c[K_id]);
		if (alv[id] == 0) {
			continue;
		}
		const int64_t bid = vi(p_hits[q + 1]);
		const Vector3 push = p_hits[q + 2];
		walled += st_apply_one(c, id, bid, push);
	}
	return walled;
}

Array SwarmCore::sturdy_hits(const Array &p_keys, const Dictionary &p_grid, const Dictionary &p_cells, const PackedFloat32Array &p_sc, const PackedByteArray &p_broken, const PackedFloat64Array &p_rk) {
	Array out;
	if (!bound) {
		return out;
	}
	PackedByteArray fla = sw->get(S_fl);
	PackedByteArray kia = sw->get(S_ki);
	cps = fetch<PackedVector3Array, Vector3>(sw, S_cps); // (THE BETA STORE: the rows, as fresh as the kinds)
	alv = fetch<PackedByteArray, uint8_t>(sw, S_alv);
	yw = fetch<PackedFloat32Array, float>(sw, S_yw);
	dtc = fetch<PackedByteArray, uint8_t>(sw, S_dtc);
	ofs = fetch<PackedVector3Array, Vector3>(sw, S_ofs);
	vv = fetch<PackedFloat64Array, double>(sw, S_vv);
	vhc = fetch<PackedByteArray, uint8_t>(sw, S_vh);
	gzs = fetch<PackedFloat64Array, double>(sw, S_gzs);
	lft = fetch<PackedFloat64Array, double>(sw, S_lft);
	const uint8_t *flp = fla.ptr();
	const uint8_t *kip = kia.ptr();
	const int64_t nfk = std::min<int64_t>(fla.size(), kia.size());
	const float *sc = p_sc.ptr();
	const int64_t nsc = p_sc.size();
	const uint8_t *br = p_broken.ptr();
	const int64_t nbr = p_broken.size();
	const int64_t nrk = p_rk.size();
	for (int64_t q = 0; q < p_keys.size(); q++) {
		const Variant key = p_keys[q];
		const Variant idv = p_cells.get(key, Variant());
		if (idv.get_type() != Variant::ARRAY) {
			continue;
		}
		const Variant cv = p_grid.get(key, Variant());
		if (cv.get_type() != Variant::ARRAY) {
			continue;
		}
		const Array ids = idv;
		const Array cell = cv;
		const int64_t nids = ids.size();
		for (int64_t j = 0; j < cell.size(); j++) {
			Dictionary c = cell[j];
			if (alv[cid(c)] == 0) {
				continue;
			}
			const int64_t id = vi(c[K_id]);
			if (id < 0 || id >= nfk || kip[id] == 4 || (flp[id] & (1 | 4)) != 0) {
				continue;
			}
			Vector3 p = cps[id];
			const double r = (kip[id] < nrk ? double(p_rk[kip[id]]) : 0.0) * 0.7;
			for (int64_t b = 0; b < nids; b++) {
				const int64_t bid = vi(ids[b]);
				const int64_t o = bid * 6;
				if (bid < 0 || bid >= nbr || br[bid] != 0 || o + 5 >= nsc) {
					continue;
				}
				const double ca = sc[o + 2];
				const double sa = sc[o + 3];
				const double rx = p.x - double(sc[o]);
				const double rz = p.z - double(sc[o + 1]);
				const double lx = rx * ca - rz * sa;
				const double lz = rx * sa + rz * ca;
				const double px = r - (std::abs(lx) - double(sc[o + 4]));
				const double pz = r - (std::abs(lz) - double(sc[o + 5]));
				if (px <= 0.0 || pz <= 0.0) {
					continue;
				}
				const double ox = px < pz ? double((lx > 0.0) - (lx < 0.0)) * px : 0.0;
				const double oz = px >= pz ? double((lz > 0.0) - (lz < 0.0)) * pz : 0.0;
				const Vector3 push(ox * ca + oz * sa, 0.0, -ox * sa + oz * ca);
				p += push;
				out.append(c);
				out.append(bid);
				out.append(push);
			}
		}
	}
	return out;
}

// Swarm._separate (after its slots' timer)
void SwarmCore::separate_impl(double dt) {
	sep_g = sw->get(S_sep_g);
	sep_t = sw->get(S_sep_t);
	dact = sw->get(S_dact);
	danc = sw->get(S_danc);
	slots = sw->get(S_slots);
	slot_p = sw->get(S_slot_p);
	d_contacts = vi(sw->get(S_d_contacts));
	d_inside = vi(sw->get(S_d_inside));
	int64_t cap = sep_g.size() + dact.size() + danc.size() + std::min<int64_t>(sep_t.size(), SEP_TANK_MAX) + 32;
	if (int64_t(s_x.size()) < cap) {
		s_c.resize(cap);
		s_x.resize(cap);
		s_z.resize(cap);
		s_m.resize(cap);
		s_ev.resize(cap);
		s_dx.resize(cap);
		s_dz.resize(cap);
		s_brk.resize(cap);
		s_k.resize(cap);
		s_cnt.resize(cap);
		s_key.resize(cap);
		s_key2.resize(cap);
		s_next.resize(cap);
		s_next2.resize(cap);
	}
	s_hb.assign(SEP_HASH, -1);
	int64_t n = 0;
	double sdt = SLOT_SIDESTEP * dt;
	for (int64_t q = 0; q < sep_g.size(); q++) {
		Dictionary c = sep_g[q];
		int64_t id = vi(c[K_id]);
		if (alv[id] == 0 || (nd[id] > SEP_NEAR && (fx[id] & X_SP) == 0) || (fl[id] & (F_LATCHED | F_AIR)) != 0) {
			continue;
		}
		Vector3 p = cps[id];
		s_c[n] = c;
		s_x[n] = p.x;
		s_z[n] = p.z;
		s_k[n] = K_GRAPPLER;
		bool anchored = (fl[id] & (F_SWING | F_DOWN)) != 0;
		s_m[n] = anchored ? M_ANCHOR : M_GRAPPLER;
		s_ev[n] = 1.0;
		s_dx[n] = 0.0;
		s_dz[n] = 0.0;
		if (!anchored && (fx[cid(c)] & X_GB) != 0 && slots.has(id)) {
			int64_t ti = tobj.find(slot_p[id]);
			if (ti >= 0) {
				double vx = tpx[ti] + double(rgx[id]) - double(p.x);
				double vz = tpz[ti] + double(rgz[id]) - double(p.z);
				double vl = std::sqrt(vx * vx + vz * vz);
				if (vl > 1.5) {
					double s = minf(vl - 1.0, sdt) / vl;
					s_dx[n] = vx * s;
					s_dz[n] = vz * s;
				}
			}
		}
		n++;
	}
	for (int64_t q = 0; q < dact.size(); q++) {
		Dictionary c = dact[q];
		if (alv[cid(c)] == 0) {
			continue;
		}
		int64_t id = vi(c[K_id]);
		int64_t every = every_impl(c, id);
		Vector3 p = cps[id];
		s_c[n] = c;
		s_x[n] = p.x;
		s_z[n] = p.z;
		s_k[n] = K_DESTROYER;
		s_m[n] = M_DESTROYER;
		s_ev[n] = (tick + id) % every == 0 ? double(every) : 0.0;
		s_dx[n] = 0.0;
		s_dz[n] = 0.0;
		s_brk[n] = 0.0;
		n++;
	}
	sn_anc = n;
	for (int64_t q = 0; q < danc.size(); q++) {
		Dictionary c = danc[q];
		if (alv[cid(c)] == 0) {
			continue;
		}
		bool det = (dtc[cid(c)] != 0);
		if (det && dact.has(c)) {
			continue;
		}
		Vector3 p;
		if (det) {
			p = cps[cid(c)];
		} else {
			Dictionary b = blobs[int64_t(bl[cid(c)])];
			p = v3add(Vector3(b[K_pos]), ofs[cid(c)]);
		}
		s_c[n] = c;
		s_x[n] = p.x;
		s_z[n] = p.z;
		s_k[n] = K_DESTROYER;
		s_m[n] = M_ANCHOR;
		s_ev[n] = 1.0;
		s_dx[n] = 0.0;
		s_dz[n] = 0.0;
		s_brk[n] = 0.0;
		n++;
	}
	sn_b = n;
	const int64_t hm = SEP_HASH - 1;
	for (int64_t i = 0; i < n; i++) {
		int64_t cx = floori(s_x[i] / SEP_CELL_B);
		int64_t cz = floori(s_z[i] / SEP_CELL_B);
		s_key[i] = cx * 65536 + (cz & 0xFFFF);
		int64_t h = ((cx * 92837111) ^ (cz * 689287499)) & hm;
		s_next[i] = s_hb[h];
		s_hb[h] = int32_t(i);
		s_cnt[i] = 0;
	}
	int64_t nt = 0;
	s_ht.assign(SEP_HASH, -1);
	const int64_t tank_every = half ? 1 : SEP_TANK_EVERY; // (half-rate: its tick is two already, whichever moment it came on)
	if (tick % tank_every == 0) {
		for (int64_t q = 0; q < sep_t.size(); q++) {
			if (nt >= SEP_TANK_MAX) {
				break;
			}
			Dictionary c = sep_t[q];
			int64_t id = vi(c[K_id]);
			if (alv[id] == 0 || nd[id] > SEP_TANK_NEAR || (fl[id] & (F_LATCHED | F_AIR)) != 0) {
				continue;
			}
			Vector3 p = cps[id];
			s_c[n] = c;
			s_x[n] = p.x;
			s_z[n] = p.z;
			s_k[n] = K_TANK;
			s_m[n] = M_TANK;
			s_ev[n] = 1.0;
			s_dx[n] = 0.0;
			s_dz[n] = 0.0;
			s_cnt[n] = 0;
			n++;
			nt++;
		}
	}
	sk_rate = minf(1.0, SEP_RATE * dt);
	sk_drate = SEP_D_RATE * dt;
	sk_trate = minf(1.0, SEP_T_RATE * dt * double(tank_every));
	sk_gtrate = minf(1.0, SEP_RATE * dt * double(tank_every));
	sep_pairs = 0;
	if (nt > 0) {
		for (int64_t i = 0; i < n; i++) {
			if (i < sn_b && s_k[i] != K_GRAPPLER) {
				s_key2[i] = -1;
				continue;
			}
			int64_t cx = floori(s_x[i] / SEP_CELL_T);
			int64_t cz = floori(s_z[i] / SEP_CELL_T);
			s_key2[i] = cx * 65536 + (cz & 0xFFFF);
			int64_t h = ((cx * 92837111) ^ (cz * 689287499)) & hm;
			s_next2[i] = s_ht[h];
			s_ht[h] = int32_t(i);
		}
	}
	double dbody2 = D_BODY * D_BODY;
	for (int64_t i = 0; i < sn_b; i++) {
		int64_t cx = floori(s_x[i] / SEP_CELL_B);
		int64_t cz = floori(s_z[i] / SEP_CELL_B);
		int64_t ki_ = s_k[i];
		for (int q = 0; q < 5; q++) {
			if (s_cnt[i] >= SEP_NEIGH_CAP && ki_ != K_DESTROYER) {
				break;
			}
			int64_t gx = cx + HN_X[q];
			int64_t gz = cz + HN_Z[q];
			int64_t kk = gx * 65536 + (gz & 0xFFFF);
			int64_t j = s_hb[((gx * 92837111) ^ (gz * 689287499)) & hm];
			while (j >= 0) {
				if ((q != 0 || j > i) && s_key[j] == kk) {
					int64_t kj = s_k[j];
					double sep = ki_ == kj ? G_SEP : GD_SEP;
					double rate = sk_rate;
					bool dd = ki_ == K_DESTROYER && kj == K_DESTROYER;
					if (dd) {
						sep = D_SPACING;
						rate = sk_drate;
					}
					double dx = s_x[i] - s_x[j];
					double dz = s_z[i] - s_z[j];
					double d2 = dx * dx + dz * dz;
					bool anc = (i >= sn_anc && i < sn_b) || (j >= sn_anc && j < sn_b);
					if (d2 < sep * sep && (i < sn_anc || j < sn_anc)) {
						if (!(dd && anc)) {
							sep_pair(i, j, sep, rate, dx, dz);
						}
						if (dd && d2 < dbody2) {
							d_contact(i, j, dx, dz);
							d_contacts += 1;
							if (d2 < dbody2 * 0.5625) {
								d_inside += 1;
							}
						}
					}
				}
				j = s_next[j];
			}
		}
	}
	if (nt > 0) {
		for (int64_t i = 0; i < n; i++) {
			int64_t ki_ = s_k[i];
			if (i < sn_b && ki_ != K_GRAPPLER) {
				continue;
			}
			int64_t cx = floori(s_x[i] / SEP_CELL_T);
			int64_t cz = floori(s_z[i] / SEP_CELL_T);
			for (int q = 0; q < 5; q++) {
				if (s_cnt[i] >= SEP_NEIGH_CAP) {
					break;
				}
				int64_t gx = cx + HN_X[q];
				int64_t gz = cz + HN_Z[q];
				int64_t kk = gx * 65536 + (gz & 0xFFFF);
				int64_t j = s_ht[((gx * 92837111) ^ (gz * 689287499)) & hm];
				while (j >= 0) {
					if ((q != 0 || j > i) && s_key2[j] == kk && (ki_ == K_TANK || s_k[j] == K_TANK)) {
						double sep = ki_ == s_k[j] ? T_SEP : GT_SEP;
						double dx = s_x[i] - s_x[j];
						double dz = s_z[i] - s_z[j];
						if (dx * dx + dz * dz < sep * sep) {
							sep_pair(i, j, sep, sep == T_SEP ? sk_trate : sk_gtrate, dx, dz);
						}
					}
					j = s_next2[j];
				}
			}
		}
	}
	double vmax = SEP_MAX_V * dt;
	for (int64_t i = 0; i < n; i++) {
		if (i >= sn_anc && i < sn_b) {
			continue;
		}
		if (i < sn_anc && s_k[i] == K_DESTROYER) {
			Dictionary dc = s_c[i];
			double dv = vv[cid(dc)];
			if (s_brk[i] <= 0.0 && dv > 0.5 && s_ev[i] > 0.0) {
				double dyw = double(yw[cid(dc)]);
				double back = s_dx[i] * gsin(dyw) + s_dz[i] * gcos(dyw);
				if (back > 0.5 * dv * dt * maxf(s_ev[i], 1.0)) {
					s_brk[i] = 0.001;
				}
			}
			if (s_brk[i] > 0.0) {
				vv[cid(dc)] = maxf(vv[cid(dc)] - s_brk[i], 0.0);
				vhc[cid(dc)] = 1;
				dc[K_dbk] = vf(dc.get(K_dbk, 0.0)) + dt * maxf(s_ev[i], 1.0);
				d_gait(dc, vv[cid(dc)], std::numeric_limits<double>::quiet_NaN(), 0.0);
				double dyw2 = double(yw[cid(dc)]);
				dc[K_dsd] = (s_dx[i] * gcos(dyw2) - s_dz[i] * gsin(dyw2) > 0.0) ? -1.0 : 1.0;
			} else if (s_ev[i] > 0.0 && dc.has(K_dbk)) {
				double dleft = vf(dc[K_dbk]) - dt * maxf(s_ev[i], 1.0) * D_BLOCK_DECAY;
				if (dleft <= 0.0) {
					dc.erase(K_dbk);
				} else {
					dc[K_dbk] = dleft;
				}
			}
		}
		double mx = s_dx[i];
		double mz = s_dz[i];
		double ml = mx * mx + mz * mz;
		if (ml < SEP_MIN_MOVE * SEP_MIN_MOVE) {
			continue;
		}
		double vm = (s_k[i] == K_DESTROYER && i < sn_anc ? D_HARD_V * dt : vmax) * maxf(s_ev[i], 1.0);
		if (ml > vm * vm) {
			double s = vm / std::sqrt(ml);
			mx *= s;
			mz *= s;
		}
		Dictionary c = s_c[i];
		int64_t id = vi(c[K_id]);
		Vector3 p = cps[id];
		if (trace_on && !shadow && trace_ids.has(id)) {
			char buf[160];
			snprintf(buf, sizeof(buf), "STALLTRACE #%lld separation moves it (%.2f, %.2f), brake %.1f", (long long)id, mx, mz, s_brk[i]);
			UtilityFunctions::print(String(buf));
		}
		p.x = float(double(p.x) + mx);
		p.z = float(double(p.z) + mz);
		p.y = float(mover->ground(id, double(p.x), double(p.y), double(p.z), false));
		cps[id] = p;
		if (s_k[i] != K_DESTROYER || vv[cid(c)] < 1.0) {
			if (!place_native(c, id)) {
				q_place(c, false);
			}
		} else if (gin[id] != 0) {
			GPUT(c, id, p);
		}
	}
	for (int64_t i = 0; i < n; i++) {
		s_c[i] = Dictionary(); // (no references kept past the pass)
	}
	sw->set(S_sep_pairs, sep_pairs);
	sw->set(S_d_contacts, d_contacts);
	sw->set(S_d_inside, d_inside);
}

// =============================================================================================
// THE GAME ACROSS CORES, stage 1 (docs/multicore_plan.md): the building push, and (--mt-step) the step, split over threads.
//
// A pass is cut into contiguous ranges (of the sturdy cells; of the active list), each worked by one thread into its own
// MtCtx. A worker writes only its own BETA's slots in the arrays. It never calls GDScript, never touches a MultiMesh and
// never writes a creature's Dictionary: the grid / chunk calls (_gput, _gdel, _place), the MultiMesh writes (with _xfm /
// _cdm) and the Dictionary writes are queued as MtOps, and after the join the main thread replays every range's queue in
// range order: the pass's own order. In the step, a BETA whose step would call into GDScript for anything else (a bite,
// a swing, a leap, a contact ...) is put back as it was (MtSnap; its queue dropped) and stepped whole on the main thread
// in the replay, at its place in the order. What a worker reads of the rest of the world is as the pass began: the
// targets (mt_pilots), the formations, the clock (mt_wall_t); its random draws are its own (hrand). So a pass gives the
// same result however it is cut and whichever threads run it: --swarm-thread-verify runs each one again as one range on
// the main thread from the same state and compares every queue entry and every BETA's slots, exactly.
// The split step's result is not the unsplit step()'s: there a BETA sees what the ones before it did this tick (a pilot
// a bite just killed) and draws from the global generator. The split building push does each BETA's tests and pushes as
// the unsplit one does (a BETA is in one cell; nothing of another's is read or written), its grid / chunk calls after
// all the pushes instead of between them.
//
// What a worker must not do, each found the hard way (a split pass several times the cost of the whole):
// - read a Dictionary with a key another thread reads with: the engine copies the key on every read, a count up and down
//   on its String (tkey: each thread's keys are Strings of its own; cid: the id at hand, no read);
// - copy a Variant of an object, or a Dictionary, that other threads copy too: the same count on the one object (the
//   targets: mt_pilots' rows; a BETA's story prey: found by which object it is, read in place; the formations: mt_blob);
// - go through Godot's WorkerThreadPool: its wake and join cost 0.1-0.2 ms a pass (the passes' own threads, mp_*).
// With all that fixed the split step is still a loss, so it is off by default (docs/multicore_plan.md "As built" has
// the numbers): what can leave the main thread is ~0.1 ms a tick of arithmetic, the rest of the step is the replay
// (MultiMesh writes, GDScript's own steps); the ranges' memory-bound parts ran 2-3 times slower on the other cores than
// on one thread, and the threads must be kept awake for it. The building push is mostly tests and writes little.
// =============================================================================================

void SwarmCore::set_mt(bool p_on, bool p_verify, int64_t p_chunks, bool p_step) {
	mt_on = p_on;
	mt_verify = p_verify;
	mt_step = p_step;
	mt_max = p_chunks < 1 ? 1 : (p_chunks > 32 ? 32 : p_chunks);
}

Dictionary SwarmCore::mt_stats() {
	Dictionary d;
	d["passes"] = ms_passes;
	d["split"] = ms_split;
	d["verified"] = ms_verified;
	d["different"] = ms_diff;
	d["first"] = ms_first;
	d["betas"] = ms_betas;
	d["deferred"] = ms_deferred;
	d["ops"] = ms_ops;
	d["work_us"] = ms_work_us; // every range's own time, summed over the threads
	d["take_us"] = ms_take_us; // the calling thread working ranges
	d["wait_us"] = ms_wait_us; // ...then waiting for the ranges other threads took
	d["ranges"] = ms_ranges;
	d["ranges_main"] = ms_ranges_main;
	ms_passes = ms_split = ms_verified = ms_diff = ms_betas = ms_deferred = ms_ops = 0;
	ms_work_us = ms_take_us = ms_wait_us = 0.0;
	ms_ranges = ms_ranges_main = 0;
	return d;
}

// A formation's numbers for a worker (its Dictionary read once a run of its BETA).
const MtCtx *SwarmCore::mt_blob(MtCtx *x, int64_t bi) {
	if (x->b_bi != bi) {
		Dictionary b = aget(blobs, bi);
		x->b_av = b.get(tkey(K_av), Vector3());
		x->b_vel = Vector3(b.get(tkey(K_vel), Variant()));
		x->b_pos = Vector3(b.get(tkey(K_pos), Variant()));
		x->b_eng = bool(b.get(tkey(K_engaged), false));
		x->b_bi = bi;
	}
	return x;
}

bool SwarmCore::mt_stopped() {
	if (MtCtx *x = tl_ctx) {
		return x->abort;
	}
	return !aborted.is_empty();
}

// The targets as the pass begins, for the workers' p_alive / p_agl / p_sim_pos / p_slot / _hanging / _charge: [tn] is the
// vanguard's stand-in.
void SwarmCore::mt_pilots() {
	psn.resize(size_t(tn + 1));
	// (Swarm._cache_targets left them in arrays this tick, the passes being split: no property read per target here.
	// Every target in the cache was alive when it was made, a moment ago.)
	const bool cached = tagl.n >= tn && tpy.n >= tn && tst.n >= tn;
	for (int64_t j = 0; j <= tn; j++) {
		MtPilot &q = psn[j];
		q = MtPilot();
		if (j < tn) {
			q.px = tpx[j], q.pz = tpz[j], q.w = tw[j], q.wd = twd[j];
			q.pil = tpil[j] != 0;
			const Variant &tv = tobj[j];
			const uint8_t *raw = reinterpret_cast<const uint8_t *>(tv._native_ptr());
			int32_t ty = 0;
			std::memcpy(&ty, raw, 4);
			q.isobj = ty == int32_t(Variant::OBJECT);
			std::memcpy(&q.o0, raw + 8, 8);
			std::memcpy(&q.o1, raw + 16, 8);
		}
		if (cached && j < tn) {
			q.alive = true;
			q.agl = tagl[j];
			q.sim_pos = Vector3(float(tpx[j]), float(tpy[j]), float(tpz[j]));
			q.slot = int64_t(tslot[j]);
			q.downed = (tst[j] & 1) != 0;
			q.latched = (tst[j] & 2) != 0;
			q.foot = twd[j] == INF; // (_cache_targets: a Destroyer-class never takes one on foot)
			continue;
		}
		Variant p = j < tn ? Variant(tobj[j]) : vanguard;
		Object *o = p;
		if (o == nullptr) {
			continue;
		}
		q.alive = bool(o->get(N_alive));
		q.agl = double(o->get(N_agl));
		q.sim_pos = Vector3(o->get(N_sim_pos));
		q.slot = j < tn ? int64_t(tslot[j]) : int64_t(o->get(N_slot));
		Variant dn = o->get(N_downed);
		q.downed = dn.get_type() == Variant::BOOL && bool(dn);
		Variant lt = o->get(N_latched);
		q.latched = lt.get_type() == Variant::INT && int64_t(lt) > 0;
		Variant ph = o->get(N_phase);
		q.foot = ph.get_type() != Variant::NIL && ph != Variant(String("mech"));
	}
}

MtSnap SwarmCore::mt_take(int64_t id) {
	MtSnap s;
	s.id = id;
	s.cps = cps[id];
	s.thk = thk[id], s.lod = lod[id], s.yw = yw[id];
	s.ga0 = ga[id * 2], s.ga1 = ga[id * 2 + 1], s.gv0 = gv[id * 2], s.gv1 = gv[id * 2 + 1];
	s.nd = nd[id], s.cd = cd[id], s.vv = vv[id], s.gzs = gzs[id], s.lft = lft[id];
	s.dwuv = dwuv[id], s.dcdv = dcdv[id], s.tvv = tvv[id];
	s.fx = fx[id];
	s.goal = goal[id], s.fl = fl[id], s.vhc = vhc[id];
	return s;
}

void SwarmCore::mt_put(const MtSnap &s) {
	const int64_t id = s.id;
	cps[id] = s.cps;
	thk[id] = s.thk, lod[id] = s.lod, yw[id] = s.yw;
	ga[id * 2] = s.ga0, ga[id * 2 + 1] = s.ga1, gv[id * 2] = s.gv0, gv[id * 2 + 1] = s.gv1;
	nd[id] = s.nd, cd[id] = s.cd, vv[id] = s.vv, gzs[id] = s.gzs, lft[id] = s.lft;
	dwuv[id] = s.dwuv, dcdv[id] = s.dcdv, tvv[id] = s.tvv;
	fx[id] = s.fx;
	goal[id] = s.goal, fl[id] = s.fl, vhc[id] = s.vhc;
}

void SwarmCore::mt_begin(MtCtx &x, int64_t id) {
	x.m_xfs = x.xfs.size(), x.m_cols = x.cols.size(), x.m_vecs = x.vecs.size(), x.m_dcs = x.dcs.size(), x.m_vals = x.vals.size();
	x.cur.clear();
	x.ov.clear();
	x.abort = false;
	x.pi = -1;
	x.cur_id = id;
	x.snap = mt_take(id);
	if (mt_verify) {
		x.before.push_back(x.snap);
	}
}

// The BETA's work stands: its Dictionary writes first (the grid / chunk calls after them may read them), then its queue.
void SwarmCore::mt_commit(MtCtx &x, const Dictionary &c) {
	if (!x.ov.empty()) {
		const int32_t di = int32_t(x.dcs.size());
		x.dcs.push_back(c);
		for (const MtOv &e : x.ov) {
			MtOp o;
			o.kind = e.erased ? OP_DERASE : OP_DSET;
			o.id = x.snap.id;
			o.px = di;
			o.py = int32_t(x.vals.size());
			x.vals.push_back(e.val);
			x.keys.push_back(e.key);
			x.ops.push_back(o);
		}
		x.ov.clear();
	}
	x.ops.insert(x.ops.end(), x.cur.begin(), x.cur.end());
	x.cur.clear();
	x.cur_id = -1;
	if (mt_verify) {
		x.after.push_back(mt_take(x.snap.id));
	}
}

// The BETA's work is dropped: its slots as they were, nothing queued.
void SwarmCore::mt_cancel(MtCtx &x) {
	mt_put(x.snap);
	x.xfs.resize(x.m_xfs), x.cols.resize(x.m_cols), x.vecs.resize(x.m_vecs), x.dcs.resize(x.m_dcs);
	x.vals.resize(x.m_vals), x.keys.resize(x.m_vals);
	x.cur.clear();
	x.ov.clear();
	x.abort = false;
	x.cur_id = -1;
	if (mt_verify) {
		x.after.push_back(x.snap);
	}
}

// --- a creature's Dictionary through the worker's pending writes (the key always one of this class's K_ members) ---
bool SwarmCore::dhas(const Dictionary &c, const Variant &k) {
	if (MtCtx *x = tl_ctx) {
		for (const MtOv &e : x->ov) {
			if (e.key == &k) {
				return !e.erased;
			}
		}
		return c.has(tkey(k));
	}
	return c.has(k);
}

Variant SwarmCore::dget(const Dictionary &c, const Variant &k, const Variant &def) {
	if (MtCtx *x = tl_ctx) {
		for (const MtOv &e : x->ov) {
			if (e.key == &k) {
				return e.erased ? def : e.val;
			}
		}
		return c.get(tkey(k), def);
	}
	return c.get(k, def);
}

Variant SwarmCore::dat(Dictionary &c, const Variant &k) {
	if (MtCtx *x = tl_ctx) {
		for (const MtOv &e : x->ov) {
			if (e.key == &k) {
				return e.erased ? Variant() : e.val;
			}
		}
		return c.get(tkey(k), Variant());
	}
	return c[k];
}

void SwarmCore::dset(Dictionary &c, const Variant &k, const Variant &v) {
	if (MtCtx *x = tl_ctx) {
		for (MtOv &e : x->ov) {
			if (e.key == &k) {
				e.erased = false;
				e.val = v;
				return;
			}
		}
		MtOv e;
		e.key = &k;
		e.val = v;
		x->ov.push_back(e);
		return;
	}
	c[k] = v;
}

void SwarmCore::derase(Dictionary &c, const Variant &k) {
	if (MtCtx *x = tl_ctx) {
		for (MtOv &e : x->ov) {
			if (e.key == &k) {
				e.erased = true;
				e.val = Variant();
				return;
			}
		}
		if (c.has(tkey(k))) {
			MtOv e;
			e.key = &k;
			e.erased = true;
			x->ov.push_back(e);
		}
		return;
	}
	c.erase(k);
}

// --- the grid / chunk / MultiMesh calls: made here (the main thread), noted (the parity shadow) or queued (a worker) ---
void SwarmCore::q_gdel(int64_t id) {
	if (MtCtx *x = tl_ctx) {
		MtOp o;
		o.kind = OP_GDEL;
		o.id = id;
		x->cur.push_back(o);
	} else if (shadow) {
		noted += "gdel ";
	} else {
		cb(C_gdel, id);
	}
}

void SwarmCore::q_place(Dictionary &c, bool far) {
	if (MtCtx *x = tl_ctx) {
		MtOp o;
		o.kind = OP_PLACE;
		o.flag = far ? 1 : 0;
		o.id = cid(c);
		o.px = int32_t(x->dcs.size());
		x->dcs.push_back(c);
		x->cur.push_back(o);
	} else if (shadow) {
		noted += "place ";
	} else if (far) {
		cb(C_place, c);
	} else {
		cb(C_place, c, false);
	}
}

// flags 1: its chunk's MultiMesh (and Swarm._xfm); 2: its formation's far one
void SwarmCore::q_xf(int64_t id, const Transform3D &t, int flags) {
	if (MtCtx *x = tl_ctx) {
		MtOp o;
		o.kind = OP_XF;
		o.flag = uint8_t(flags);
		o.id = id;
		o.px = int32_t(x->xfs.size());
		x->xfs.push_back(t);
		x->cur.push_back(o);
		return;
	}
	if (flags & 1) {
		MultiMesh *mm = Object::cast_to<MultiMesh>(mmv[id]);
		if (mm) {
			mm->set_instance_transform(int64_t(idx[id]), t);
			if (id < xfm.size()) {
				xfm[id] = t;
			}
		}
	}
	if (flags & 2) {
		MultiMesh *ff = Object::cast_to<MultiMesh>(ffv[id]);
		if (ff) {
			ff->set_instance_transform(int64_t(fis[id]), t);
		}
	}
}

// flags 1: its chunk's MultiMesh (and Swarm._cdm); 2: its formation's far one
void SwarmCore::q_cd(int64_t id, const Color &col, int flags) {
	if (MtCtx *x = tl_ctx) {
		MtOp o;
		o.kind = OP_CD;
		o.flag = uint8_t(flags);
		o.id = id;
		o.px = int32_t(x->cols.size());
		x->cols.push_back(col);
		x->cur.push_back(o);
		return;
	}
	if (flags & 1) {
		MultiMesh *mm = Object::cast_to<MultiMesh>(mmv[id]);
		if (mm) {
			mm->set_instance_custom_data(int64_t(idx[id]), col);
			if (id < cdm.size()) {
				cdm[id] = col;
			}
		}
	}
	if (flags & 2) {
		MultiMesh *ff = Object::cast_to<MultiMesh>(ffv[id]);
		if (ff) {
			ff->set_instance_custom_data(int64_t(fis[id]), col);
		}
	}
}

// One creature of update()'s loop. On the main thread: step_one_impl as ever. On a worker: its queue and its slots kept
// (mt_commit), or, its step being GDScript's in part, dropped and left to the main thread (OP_MAIN).
bool SwarmCore::step_one(Dictionary &c, int64_t id, double dt, double gr2) {
	MtCtx *x = tl_ctx;
	if (x == nullptr) {
		return step_one_impl(c, id, dt, gr2);
	}
	mt_begin(*x, id);
	bool r = step_one_impl(c, id, dt, gr2);
	if (x->abort) {
		mt_cancel(*x);
		MtOp o;
		o.kind = OP_MAIN;
		o.id = id;
		o.px = int32_t(x->dcs.size());
		x->dcs.push_back(c);
		x->ops.push_back(o);
		x->deferred++;
		return false;
	}
	mt_commit(*x, c);
	return r;
}

// The sturdy blocks' tests for one cell's BETA (sturdy_hits' own, per cell), each one's pushes applied at once
// (st_apply_one): a BETA is in one cell, and its tests and pushes read and write nothing of another's.
void SwarmCore::st_cell(const Variant &key, MtCtx &xr) {
	MtCtx *x = &xr;
	const Variant idv = st_cells->get(key, Variant());
	if (idv.get_type() != Variant::ARRAY) {
		return;
	}
	const Variant cv = st_grid->get(key, Variant());
	if (cv.get_type() != Variant::ARRAY) {
		return;
	}
	const Array ids = idv;
	const Array cell = cv;
	const int64_t nids = ids.size();
	const float *sc = st_sc;
	int64_t hb[16];
	Vector3 hp[16];
	for (int64_t j = 0; j < cell.size(); j++) {
		Dictionary c = aget(cell, j);
		const int64_t id = cid(c);
		if (id < 0 || id >= fl.n || id >= ki.n || alv[id] == 0) {
			continue;
		}
		if (ki[id] == 4 || (fl[id] & (1 | 4)) != 0) {
			continue;
		}
		Vector3 p = cps[id];
		const double r = (ki[id] < st_nrk ? st_rk[ki[id]] : 0.0) * 0.7;
		int nh = 0;
		for (int64_t b = 0; b < nids; b++) {
			const int64_t bid = vi(aget(ids, b));
			const int64_t o = bid * 6;
			if (bid < 0 || bid >= st_nbr || st_br[bid] != 0 || o + 5 >= st_nsc) {
				continue;
			}
			const double ca = sc[o + 2];
			const double sa = sc[o + 3];
			const double rx = p.x - double(sc[o]);
			const double rz = p.z - double(sc[o + 1]);
			const double lx = rx * ca - rz * sa;
			const double lz = rx * sa + rz * ca;
			const double px = r - (std::abs(lx) - double(sc[o + 4]));
			const double pz = r - (std::abs(lz) - double(sc[o + 5]));
			if (px <= 0.0 || pz <= 0.0) {
				continue;
			}
			const double ox = px < pz ? double((lx > 0.0) - (lx < 0.0)) * px : 0.0;
			const double oz = px >= pz ? double((lz > 0.0) - (lz < 0.0)) * pz : 0.0;
			const Vector3 push(ox * ca + oz * sa, 0.0, -ox * sa + oz * ca);
			p += push;
			if (nh < 16) {
				hb[nh] = bid;
				hp[nh] = push;
				nh++;
			}
		}
		if (nh == 0) {
			continue;
		}
		mt_begin(*x, id);
		for (int h = 0; h < nh; h++) {
			x->walled += st_apply_one(c, id, hb[h], hp[h]);
		}
		mt_commit(*x, c);
	}
}

void SwarmCore::mt_chunk(MtCtx &x, int64_t i0, int64_t i1) {
	const double t0 = prof_now();
	MtCtx *was = tl_ctx;
	tl_ctx = &x;
	if (mt_kind == MT_STEP) {
		const Array &act = active;
		for (int64_t i = i0; i < i1; i++) {
			Dictionary c = act[i];
			if (step_one(c, cid(c), mt_dt, mt_gr2)) {
				x.stepped++;
			}
		}
	} else if (mt_kind == MT_STURDY) {
		const Array &keys = *st_keys;
		for (int64_t i = i0; i < i1; i++) {
			st_cell(keys[i], x);
		}
	}
	tl_ctx = was;
	x.us = prof_now() - t0;
}

// --- the passes' threads ---
void SwarmCore::mp_start(int64_t threads) {
	if (int64_t(mp_th.size()) == threads) {
		return;
	}
	mp_stop();
	mp_quit.store(false);
	mp_keys = std::vector<MtKeys>(size_t(threads));
	for (int64_t i = 0; i < threads; i++) {
		mp_th.emplace_back([this, i]() { mp_worker_main(i); });
	}
}

void SwarmCore::mp_worker_main(int64_t i) {
	tl_keys = &mp_keys[size_t(i)];
	mp_worker();
	tl_keys = nullptr;
}

void SwarmCore::mp_stop() {
	if (mp_th.empty()) {
		return;
	}
	mp_quit.store(true);
	{
		std::lock_guard<std::mutex> lk(mp_mx);
	}
	mp_cv.notify_all();
	for (std::thread &t : mp_th) {
		t.join();
	}
	mp_th.clear();
	mp_keys.clear();
}

// Take the open pass's ranges, one at a time, until none is left (any thread: the pass's own, and the one that opened it).
// The sleepers woken, once: a thread counts itself in as it goes to sleep, the waker takes the count.
void SwarmCore::mp_notify() {
	if (mp_asleep.exchange(0) > 0) {
		{
			std::lock_guard<std::mutex> lk(mp_mx); // (a thread between its test and its sleep is let into the sleep first)
		}
		mp_cv.notify_all();
	}
}

void SwarmCore::mt_wake() {
	if (!mt_on || !mt_step || mt_max <= 1 || mp_th.empty()) {
		return;
	}
	// A pass with no range, opened and closed in one: a new pass number for the sleepers to wake on, nothing in it to
	// take (left open, a thread late to it would take the next pass's first range before that pass was set up).
	mp_spin_us.store(MP_SPIN_WAKE_US);
	mp_pass++;
	mp_state.store((uint64_t(mp_pass) << 32) | 0xFFFFFFFFull);
	mp_notify();
}

void SwarmCore::mp_take(bool main) {
	uint64_t v = mp_state.load();
	for (;;) {
		const uint32_t k = uint32_t(v);
		if (int64_t(k) >= mp_chunks.load()) {
			return;
		}
		// (only if the pass is still the one read and the range still free: a stale read fails here and is read again)
		if (mp_state.compare_exchange_weak(v, v + 1)) {
			const int64_t n = mt_n, ch = mt_chunks;
			mt_chunk((*mt_cur)[size_t(k)], n * int64_t(k) / ch, n * (int64_t(k) + 1) / ch);
			if (main) {
				ms_ranges_main++;
			}
			mp_done.fetch_add(1);
			v = mp_state.load();
		}
	}
}

void SwarmCore::mp_worker() {
	uint32_t seen = 0;
	for (;;) {
		// the next pass: spun for as long as the pass just done said (mp_spin_us, read once here), then slept for
		double t0 = prof_now();
		double budget = double(mp_spin_us.load());
		int spins = 0;
		for (;;) {
			if (mp_quit.load()) {
				return;
			}
			const uint32_t p = uint32_t(mp_state.load() >> 32);
			if (p != seen) {
				seen = p;
				break;
			}
			if ((++spins & 63) != 0 || prof_now() - t0 < budget) {
				_mm_pause();
				continue;
			}
			std::unique_lock<std::mutex> lk(mp_mx);
			mp_asleep.fetch_add(1);
			mp_cv.wait(lk, [this, seen]() { return mp_quit.load() || uint32_t(mp_state.load() >> 32) != seen; });
			t0 = prof_now();
			budget = double(mp_spin_us.load());
			spins = 0;
		}
		mp_take(false);
	}
}

// The pass (mt_kind, over mt_n) as `chunks` ranges, each into its own MtCtx; back when every range is done.
void SwarmCore::mt_run(int64_t chunks, std::vector<MtCtx> &ctxs) {
	if (int64_t(ctxs.size()) < chunks) {
		ctxs.resize(size_t(chunks));
	}
	for (int64_t k = 0; k < chunks; k++) {
		ctxs[size_t(k)].clear();
	}
	mt_cur = &ctxs;
	mt_chunks = chunks;
	if (chunks <= 1 || mt_max <= 1) {
		for (int64_t k = 0; k < chunks; k++) {
			mt_chunk(ctxs[size_t(k)], mt_n * k / chunks, mt_n * (k + 1) / chunks);
		}
		return;
	}
	const double q0 = prof_now();
	mp_start(mt_max - 1);
	mp_done.store(0);
	mp_chunks.store(chunks);
	mp_spin_us.store(mt_spin_next); // (read by a thread when this pass's ranges are gone)
	mp_pass++;
	mp_state.store(uint64_t(mp_pass) << 32); // (open: range 0 next)
	mp_notify();
	mp_take(true);
	const double q1 = prof_now();
	int spins = 0;
	while (mp_done.load() < int32_t(chunks)) { // (the ranges other threads took: each a few microseconds from done)
		if (++spins > 20000) {
			std::this_thread::yield();
		} else {
			_mm_pause();
		}
	}
	mp_state.store((uint64_t(mp_pass) << 32) | 0xFFFFFFFFull); // (closed: nothing to take until the next pass is set up)
	ms_take_us += q1 - q0;
	ms_wait_us += prof_now() - q1;
	ms_ranges += chunks;
	for (int64_t k = 0; k < chunks; k++) {
		ms_work_us += ctxs[size_t(k)].us;
	}
}

namespace {
inline bool bits_eq(const void *a, const void *b, size_t n) { return std::memcmp(a, b, n) == 0; }
bool snap_eq(const MtSnap &a, const MtSnap &b) {
	return a.id == b.id && bits_eq(&a.cps, &b.cps, sizeof(Vector3)) && bits_eq(&a.thk, &b.thk, sizeof(float)) && bits_eq(&a.lod, &b.lod, sizeof(float)) &&
			bits_eq(&a.yw, &b.yw, sizeof(float)) && bits_eq(&a.ga0, &b.ga0, sizeof(float)) && bits_eq(&a.ga1, &b.ga1, sizeof(float)) &&
			bits_eq(&a.gv0, &b.gv0, sizeof(float)) && bits_eq(&a.gv1, &b.gv1, sizeof(float)) && bits_eq(&a.nd, &b.nd, sizeof(double)) &&
			bits_eq(&a.cd, &b.cd, sizeof(double)) && bits_eq(&a.vv, &b.vv, sizeof(double)) && bits_eq(&a.gzs, &b.gzs, sizeof(double)) &&
			bits_eq(&a.lft, &b.lft, sizeof(double)) && bits_eq(&a.dwuv, &b.dwuv, sizeof(double)) && bits_eq(&a.dcdv, &b.dcdv, sizeof(double)) &&
			bits_eq(&a.tvv, &b.tvv, sizeof(double)) && a.fx == b.fx && a.goal == b.goal && a.fl == b.fl && a.vhc == b.vhc;
}
bool op_eq(const MtCtx &xa, const MtOp &a, const MtCtx &xb, const MtOp &b) {
	if (a.kind != b.kind || a.flag != b.flag || a.id != b.id) {
		return false;
	}
	switch (a.kind) {
		case OP_GPUT:
			return bits_eq(&xa.vecs[a.py], &xb.vecs[b.py], sizeof(Vector3));
		case OP_XF:
			return bits_eq(&xa.xfs[a.px], &xb.xfs[b.px], sizeof(Transform3D));
		case OP_CD:
			return bits_eq(&xa.cols[a.px], &xb.cols[b.px], sizeof(Color));
		case OP_DSET: {
			const Variant &va = xa.vals[a.py];
			const Variant &vb = xb.vals[b.py];
			if (xa.keys[a.py] != xb.keys[b.py] || va.get_type() != vb.get_type()) {
				return false;
			}
			if (va.get_type() == Variant::FLOAT) {
				const double da = double(va), db = double(vb);
				return bits_eq(&da, &db, sizeof(double));
			}
			return va == vb;
		}
		case OP_DERASE:
			return xa.keys[a.py] == xb.keys[b.py];
		default:
			return true;
	}
}
} // namespace

// (--swarm-thread-verify) the split pass in mt_ctx against the same pass as one range in mt_ref: every queue entry, every
// BETA's slots after, the counts.
void SwarmCore::mt_compare(int kind) {
	ms_verified++;
	const MtCtx &rf = mt_ref[0];
	String why;
	size_t qo = 0, qs = 0;
	int64_t stepped = 0, glided_ = 0, walled = 0, deferred = 0;
	for (int64_t k = 0; k < mt_chunks && why.is_empty(); k++) {
		const MtCtx &x = mt_ctx[size_t(k)];
		stepped += x.stepped, glided_ += x.glided, walled += x.walled, deferred += x.deferred;
		for (size_t i = 0; i < x.ops.size(); i++, qo++) {
			if (qo >= rf.ops.size() || !op_eq(x, x.ops[i], rf, rf.ops[qo])) {
				why = String("queue entry ") + String::num_int64(int64_t(qo)) + String(" (kind ") + String::num_int64(x.ops[i].kind) + String(", BETA #") + String::num_int64(x.ops[i].id) +
						String(qo >= rf.ops.size() ? "): the one-thread pass has fewer" : "): the one-thread pass has another");
				break;
			}
		}
		for (size_t i = 0; i < x.after.size() && why.is_empty(); i++, qs++) {
			if (qs >= rf.after.size() || !snap_eq(x.after[i], rf.after[qs])) {
				why = String("BETA #") + String::num_int64(x.after[i].id) + String(": its slots after the pass");
				break;
			}
		}
	}
	if (why.is_empty() && (qo != rf.ops.size() || qs != rf.after.size())) {
		why = String("the one-thread pass queued or stepped more");
	}
	if (why.is_empty() && (stepped != rf.stepped || glided_ != rf.glided || walled != rf.walled || deferred != rf.deferred)) {
		why = String("the counts (stepped, glided, walled, left to the main thread)");
	}
	if (!why.is_empty()) {
		ms_diff++;
		if (ms_first.is_empty()) {
			ms_first = String(kind == MT_STEP ? "step" : "sturdy") + String(", tick ") + String::num_int64(tick) + String(", ") + String::num_int64(mt_chunks) + String(" ranges: ") + why;
		}
	}
}

// One pass: split, joined and (--swarm-thread-verify) checked against itself on one thread. The ranges' queues are in
// mt_ctx[0 .. mt_chunks) after.
void SwarmCore::mt_pass(int kind, int64_t n, int64_t chunks) {
	mt_kind = kind;
	mt_n = n;
	ms_passes++;
	if (chunks > 1) {
		ms_split++;
	}
	mt_run(chunks, mt_ctx);
	if (mt_verify && chunks > 1) {
		// (every BETA the pass touched back as it was; nothing else was written)
		for (int64_t k = 0; k < chunks; k++) {
			for (const MtSnap &b : mt_ctx[size_t(k)].before) {
				mt_put(b);
			}
		}
		mt_run(1, mt_ref);
		mt_cur = &mt_ctx;
		mt_chunks = chunks;
		mt_compare(kind);
		// (the arrays now hold the one-thread pass's result: the same, or the verify has failed and said so)
	}
}

// A range's queue on the main thread, in order.
void SwarmCore::mt_replay(MtCtx &x) {
	ms_ops += int64_t(x.ops.size());
	ms_deferred += x.deferred;
	for (size_t i = 0; i < x.ops.size(); i++) {
		const MtOp o = x.ops[i];
		switch (o.kind) {
			case OP_GDEL:
				cb(C_gdel, o.id);
				break;
			case OP_GPUT:
				if (alv[o.id] != 0) {
					cb(C_gput, x.dcs[o.px], o.id, x.vecs[o.py]);
				} else if (gin[o.id] != 0) {
					cb(C_gdel, o.id); // (killed since, by one the main thread stepped)
				}
				break;
			case OP_PLACE:
				if (alv[o.id] != 0) {
					if (o.flag) {
						cb(C_place, x.dcs[o.px]);
					} else {
						cb(C_place, x.dcs[o.px], false);
						cb_unsafe();
					}
				}
				break;
			case OP_XF:
				if (alv[o.id] != 0) {
					q_xf(o.id, x.xfs[o.px], o.flag);
				}
				break;
			case OP_CD:
				if (alv[o.id] != 0) {
					q_cd(o.id, x.cols[o.px], o.flag);
				}
				break;
			case OP_DSET:
				x.dcs[o.px][*x.keys[o.py]] = x.vals[o.py];
				break;
			case OP_DERASE:
				x.dcs[o.px].erase(*x.keys[o.py]);
				break;
			case OP_MAIN: {
				Dictionary c = x.dcs[o.px];
				if (step_one(c, o.id, mt_dt, mt_gr2)) {
					x.stepped++;
				}
			} break;
		}
	}
}

int64_t SwarmCore::step_mt(double dt, bool p_more) {
	if (!bound) {
		return 0;
	}
	// (off unless asked for: set_mt's `step`. And what prints per BETA, the profiler's laps and the zoom inset's call back:
	// the unsplit step)
	if (!mt_on || !mt_step || prof_on || trace_on || dlog || herd_log || grapp_log || zoom_mag > 1.0) {
		return step(dt);
	}
	shadow = false;
	aborted = String();
	glided = 0;
	mt_dt = dt;
	mt_gr2 = GLIDE_R * GLIDE_R;
	mt_wall_t = std::fmod(double(Time::get_singleton()->get_ticks_usec()) / 1000000.0, 3600.0);
	mt_pilots();
	const int64_t n = active.size();
	int64_t chunks = mt_max <= 1 ? 1 : n / MT_MIN_STEP;
	if (mt_verify && n >= 2) {
		chunks = chunks < 2 ? 2 : chunks; // (the verify: split whenever there's anything to split)
	}
	chunks = chunks < 1 ? 1 : (chunks > MT_MAX_RANGES ? MT_MAX_RANGES : chunks);
	ms_betas += n;
	const double t0 = prof_now();
	mt_spin_next = p_more ? MP_SPIN_MORE_US : 0;
	mt_pass(MT_STEP, n, chunks);
	const double t1 = prof_now();
	int64_t stepped = 0;
	for (int64_t k = 0; k < chunks; k++) {
		MtCtx &x = mt_ctx[size_t(k)];
		glided += x.glided;
		mt_replay(x);
		stepped += x.stepped;
	}
	sw->set(S_glided, glided);
	mt_fork_us = t1 - t0;
	mt_replay_us = prof_now() - t1;
	return stepped;
}

int64_t SwarmCore::sturdy_push_mt(const Array &p_keys, const Dictionary &p_grid, const Dictionary &p_cells, const PackedFloat32Array &p_sc, const PackedByteArray &p_broken, const PackedFloat64Array &p_rk, double p_brake, double p_quiet2, bool p_every) {
	if (!bound) {
		return 0;
	}
	begin_tick(); // (the buffers and the clock as they are now, after the step's and the separation's call backs)
	shadow = false;
	mt_spin_next = 0; // (the tick's last pass)
	st_keys = &p_keys;
	st_grid = &p_grid;
	st_cells = &p_cells;
	st_sc = p_sc.ptr();
	st_nsc = p_sc.size();
	st_br = p_broken.ptr();
	st_nbr = p_broken.size();
	st_rk = p_rk.ptr();
	st_nrk = p_rk.size();
	st_brake = p_brake;
	st_quiet2 = p_quiet2;
	st_every = p_every;
	st_tps = double(Engine::get_singleton()->get_physics_ticks_per_second());
	const int64_t n = p_keys.size();
	int64_t chunks = mt_max <= 1 ? 1 : n / MT_MIN_KEYS;
	if (mt_verify && n >= 2) {
		chunks = chunks < 2 ? 2 : chunks;
	}
	chunks = chunks < 1 ? 1 : (chunks > MT_MAX_RANGES ? MT_MAX_RANGES : chunks);
	const double t0 = prof_now();
	mt_pass(MT_STURDY, n, chunks);
	const double t1 = prof_now();
	int64_t walled = 0;
	for (int64_t k = 0; k < chunks; k++) {
		MtCtx &x = mt_ctx[size_t(k)];
		walled += x.walled;
		mt_replay(x);
	}
	st_keys = nullptr, st_grid = nullptr, st_cells = nullptr;
	mt_fork_us = t1 - t0;
	mt_replay_us = prof_now() - t1;
	return walled;
}

// =============================================================================================
// THE ROUNDS' TRACE (docs/native_swarm.md "The trace"): Swarm.trace's grid walk and _trace_mass's walk, for Weapons'
// rounds in flight (20-60 of them every tick, each its own trace). The same tests in the same order and the same
// float types as the GDScript (a Vector3's components float, a GDScript float a double), so the same creature is hit
// at the same point (--trace-parity runs both and compares every call).
// =============================================================================================

bool SwarmCore::trace_bind(const Dictionary &P) {
	if (sw == nullptr || terrain == nullptr) {
		return false;
	}
	TR_REACH = pd_(P, "TRACE_REACH");
	TR_REACH_D = pd_(P, "TRACE_REACH_D");
	pa_(P, "HALF_H", TR_HALF_H, 5);
	pa_(P, "RADIUS", TR_RADIUS, 5);
	TR_ABD_C = pd_(P, "G_ABD_C");
	TR_ABD_R = pd_(P, "G_ABD_R");
	TR_ABD_Y = pd_(P, "G_ABD_Y");
	TR_MASS_CELL = pd_(P, "MASS_CELL");
	Array boxes = P[String("D_BOXES")];
	tr_lo.clear();
	tr_hi.clear();
	for (int64_t i = 0; i < boxes.size(); i++) {
		Array bx = boxes[i];
		tr_lo.push_back(Vector3(bx[0]));
		tr_hi.push_back(Vector3(bx[1]));
	}
	K_tall = Variant(String("tall"));
	K_mxe = Variant(String("mxe"));
	K_mx = Variant(String("mx"));
	S_grid = "_grid";
	S_mrect = "_mrect";
	C_mass_index = "_mass_index";
	C_height = "height";
	tr_bound = true;
	return true;
}

// Swarm._d_enter: how far along the segment it enters a Destroyer-class's hit volume (D_BOXES), or INF.
double SwarmCore::d_enter(const Dictionary &c, const Vector3 &a, const Vector3 &dir, double len, double rr) {
	double yaw = double(yw[cid(c)]);
	double cy = gcos(yaw);
	double sy = gsin(yaw);
	Vector3 cpos = cps[cid(c)];
	Vector3 rel = v3sub(a, cpos);
	Vector3 o(float(double(rel.x) * cy - double(rel.z) * sy), rel.y, float(double(rel.x) * sy + double(rel.z) * cy));
	Vector3 d(float(double(dir.x) * cy - double(dir.z) * sy), dir.y, float(double(dir.x) * sy + double(dir.z) * cy));
	float fr = float(rr);
	Vector3 one_r(1.0f * fr, 1.0f * fr, 1.0f * fr);
	double best = INF;
	for (size_t b = 0; b < tr_lo.size(); b++) {
		Vector3 lo = v3sub(tr_lo[b], one_r);
		Vector3 hi = v3add(tr_hi[b], one_r);
		double t0 = 0.0;
		double t1 = len;
		for (int i = 0; i < 3; i++) {
			double di = d[i];
			if (absf(di) < 1e-6) {
				if (o[i] < lo[i] || o[i] > hi[i]) {
					t0 = INF;
					break;
				}
				continue;
			}
			double ta = (double(lo[i]) - double(o[i])) / di;
			double tb = (double(hi[i]) - double(o[i])) / di;
			t0 = maxf(t0, minf(ta, tb));
			t1 = minf(t1, maxf(ta, tb));
		}
		if (t0 <= t1 && t0 < best) {
			best = t0;
		}
	}
	return best;
}

// Swarm._trace_one (k: its kind index, _ki: the same kind as c["kind"], set once at its spawn).
void SwarmCore::tr_one(const Dictionary &c, int64_t k, const Vector3 &a, const Vector3 &dir, double len, double rr) {
	if (k == K_DESTROYER) {
		double td = d_enter(c, a, dir, len, rr);
		if (td < tr_t) {
			tr_t = td;
			tr_best = c;
		}
		return;
	}
	Vector3 cpos = cps[cid(c)];
	Vector3 centre = cpos;
	centre.y = float(double(centre.y) + TR_HALF_H[k]);
	if (k == K_TANK) {
		centre.y = float(double(centre.y) + lft[cid(c)]); // (in the air: hit where it's drawn)
	}
	double t = clampf(double(v3dot(v3sub(centre, a), dir)), 0.0, len);
	if (t < tr_t && double(v3len(v3sub(centre, v3add(a, v3mul(dir, t))))) < TR_RADIUS[k] + rr) {
		tr_t = t;
		tr_best = c;
	}
	if (k == K_GRAPPLER) {
		// (and its abdomen, trailing behind)
		double yaw = double(yw[cid(c)]);
		Vector3 ac = v3add(cpos, Vector3(float(gsin(yaw) * TR_ABD_C), float(TR_ABD_Y), float(gcos(yaw) * TR_ABD_C)));
		double ta = clampf(double(v3dot(v3sub(ac, a), dir)), 0.0, len);
		if (ta < tr_t && double(v3len(v3sub(ac, v3add(a, v3mul(dir, ta))))) < TR_ABD_R + rr) {
			tr_t = ta;
			tr_best = c;
		}
	}
}

// Swarm._trace_cell (with its flat pre-test: nothing whose spot is further off the line, seen from above, than any of
// its hit volumes reaches can be hit).
void SwarmCore::tr_cell(const Dictionary &grid, int64_t gx, int64_t gz, const Vector3 &a, const Vector3 &dir, double len, double rr,
		bool live, int64_t s0, int64_t s1, bool flat, double ifl2, double r1s, double r2s) {
	Variant cv = grid.get(Variant(Vector2i(int32_t(gx), int32_t(gz))), Variant());
	if (cv.get_type() != Variant::ARRAY) {
		return;
	}
	Array cell = cv;
	int64_t n = cell.size();
	const double ax = a.x, az = a.z, dx = dir.x, dz = dir.z;
	for (int64_t i = 0; i < n; i++) {
		Dictionary c = cell[i];
		int64_t id = c[K_id];
		if (live && (alv[id] == 0 || id == s0 || id == s1)) {
			continue;
		}
		int64_t k = (id >= 0 && id < tr_kn) ? int64_t(tr_ki[id]) : -1;
		if (k < 0 || k > 4) {
			continue; // (never: every creature in the grid has its kind index)
		}
		if (flat) {
			Vector3 p = cps[id];
			double qx = double(p.x) - ax;
			double qz = double(p.z) - az;
			double s = clampf((qx * dx + qz * dz) * ifl2, 0.0, len);
			double ex = qx - dx * s;
			double ez = qz - dz * s;
			if (ex * ex + ez * ez > (k == K_DESTROYER ? r2s : r1s)) {
				continue;
			}
		}
		tr_one(c, k, a, dir, len, rr);
	}
}

// Swarm.trace's walk: the 3x3 block round the first 32 m cell, then Amanatides & Woo over the xz plane, the three new
// cells per step.
Dictionary SwarmCore::trace(const Vector3 &a, const Vector3 &b, const Vector3 &dir, double len, double rr, int64_t s0, int64_t s1) {
	tr_best = Dictionary();
	tr_t = INF;
	if (!tr_bound) {
		return tr_best;
	}
	Dictionary grid = sw->get(S_grid);
	PackedByteArray kia = sw->get(S_ki);
	cps = fetch<PackedVector3Array, Vector3>(sw, S_cps); // (THE BETA STORE: the rows, as fresh as the kinds)
	alv = fetch<PackedByteArray, uint8_t>(sw, S_alv);
	yw = fetch<PackedFloat32Array, float>(sw, S_yw);
	dtc = fetch<PackedByteArray, uint8_t>(sw, S_dtc);
	ofs = fetch<PackedVector3Array, Vector3>(sw, S_ofs);
	vv = fetch<PackedFloat64Array, double>(sw, S_vv);
	vhc = fetch<PackedByteArray, uint8_t>(sw, S_vh);
	gzs = fetch<PackedFloat64Array, double>(sw, S_gzs);
	lft = fetch<PackedFloat64Array, double>(sw, S_lft);
	tr_ki = kia.ptr();
	tr_kn = kia.size();
	bool live = s0 > -2;
	double fl2 = double(dir.x) * double(dir.x) + double(dir.z) * double(dir.z);
	bool flat = fl2 > 1e-6;
	double r1 = TR_REACH + rr;
	double r2 = TR_REACH_D + rr;
	double r1s = r1 * r1;
	double r2s = r2 * r2;
	double ifl2 = flat ? 1.0 / fl2 : 0.0;
	int64_t gx = floori(double(a.x) / 32.0);
	int64_t gz = floori(double(a.z) / 32.0);
	int64_t ex = floori(double(b.x) / 32.0);
	int64_t ez = floori(double(b.z) / 32.0);
	for (int64_t ddx = -1; ddx < 2; ddx++) {
		for (int64_t ddz = -1; ddz < 2; ddz++) {
			tr_cell(grid, gx + ddx, gz + ddz, a, dir, len, rr, live, s0, s1, flat, ifl2, r1s, r2s);
		}
	}
	if (gx != ex || gz != ez) {
		int64_t sx = dir.x > 0.0f ? 1 : -1;
		int64_t sz = dir.z > 0.0f ? 1 : -1;
		double hx = absf(double(dir.x));
		double hz = absf(double(dir.z));
		double tdx = hx > 1e-9 ? 32.0 / hx : INF;
		double tdz = hz > 1e-9 ? 32.0 / hz : INF;
		double tmx = hx > 1e-9 ? (double((gx + (sx > 0 ? 1 : 0)) * 32) - double(a.x)) / double(dir.x) : INF;
		double tmz = hz > 1e-9 ? (double((gz + (sz > 0 ? 1 : 0)) * 32) - double(a.z)) / double(dir.z) : INF;
		int64_t guard = std::llabs(ex - gx) + std::llabs(ez - gz) + 2;
		while (guard > 0 && (gx != ex || gz != ez)) {
			guard -= 1;
			if (tmx < tmz) {
				gx += sx;
				tmx += tdx;
				for (int64_t ddz = -1; ddz < 2; ddz++) {
					tr_cell(grid, gx + sx, gz + ddz, a, dir, len, rr, live, s0, s1, flat, ifl2, r1s, r2s);
				}
			} else {
				gz += sz;
				tmz += tdz;
				for (int64_t ddx = -1; ddx < 2; ddx++) {
					tr_cell(grid, gx + ddx, gz + sz, a, dir, len, rr, live, s0, s1, flat, ifl2, r1s, r2s);
				}
			}
		}
	}
	tr_ki = nullptr;
	tr_kn = 0;
	return tr_best;
}

// _trace_mass's walk: the tall kinds still in their formation's mass, where they're drawn (their "pos" set there, the
// ground under them by Terrain.height, as the GDScript does, for each one the segment passes near).
Dictionary SwarmCore::trace_mass(const Vector3 &a, const Vector3 &b, const Vector3 &dir, double len, double rr, int64_t s0, int64_t s1, const Array &cands) {
	tr_best = Dictionary();
	tr_t = INF;
	if (!tr_bound) {
		return tr_best;
	}
	Array bls = sw->get(S_blobs);
	PackedFloat32Array mra = sw->get(S_mrect);
	const float *mr = mra.ptr(); // (read only: never a write through this reference, or the array is copied)
	const int64_t mrn = mra.size();
	const double pad = 14.0 + rr; // (a Destroyer's half-length; a Grappler's abdomen reaches 14.6)
	const double sx0 = minf(a.x, b.x) - pad;
	const double sx1 = maxf(a.x, b.x) + pad;
	const double sz0 = minf(a.z, b.z) - pad;
	const double sz1 = maxf(a.z, b.z) + pad;
	const double fl2 = maxf(double(dir.x) * double(dir.x) + double(dir.z) * double(dir.z), 1e-9);
	const double ax = a.x, az = a.z, dx = dir.x, dz = dir.z;
	int64_t nc = cands.size();
	for (int64_t ci = 0; ci < nc; ci++) {
		int64_t bi = cands[ci];
		Dictionary bl = bls[bi];
		if (!bool(bl.get(K_tall, false))) {
			continue;
		}
		int64_t o = bi * 4;
		if (o + 3 >= mrn) {
			continue; // (never: _mass_grid sizes it to the formations)
		}
		if (sx1 < double(mr[o]) || sx0 > double(mr[o + 1]) || sz1 < double(mr[o + 2]) || sz0 > double(mr[o + 3])) {
			continue;
		}
		Vector3 bp = bl[K_pos];
		Dictionary ix = bl.has(K_mxe) ? Dictionary(bl[K_mx]) : Dictionary(sw->call(C_mass_index, bl));
		// (the kinds by id: fetched after the call back above, whatever it did)
		PackedByteArray kia = sw->get(S_ki);
		cps = fetch<PackedVector3Array, Vector3>(sw, S_cps); // (THE BETA STORE: the rows, as fresh as the kinds)
		alv = fetch<PackedByteArray, uint8_t>(sw, S_alv);
		yw = fetch<PackedFloat32Array, float>(sw, S_yw);
		dtc = fetch<PackedByteArray, uint8_t>(sw, S_dtc);
		ofs = fetch<PackedVector3Array, Vector3>(sw, S_ofs);
		vv = fetch<PackedFloat64Array, double>(sw, S_vv);
		vhc = fetch<PackedByteArray, uint8_t>(sw, S_vh);
		gzs = fetch<PackedFloat64Array, double>(sw, S_gzs);
		lft = fetch<PackedFloat64Array, double>(sw, S_lft);
		const uint8_t *kp = kia.ptr();
		int64_t kn = kia.size();
		int64_t gx0 = floori((sx0 - double(bp.x)) / TR_MASS_CELL), gx1 = floori((sx1 - double(bp.x)) / TR_MASS_CELL);
		int64_t gz0 = floori((sz0 - double(bp.z)) / TR_MASS_CELL), gz1 = floori((sz1 - double(bp.z)) / TR_MASS_CELL);
		for (int64_t gx = gx0; gx < gx1 + 1; gx++) {
			for (int64_t gz = gz0; gz < gz1 + 1; gz++) {
				Variant cv = ix.get(Variant(Vector2i(int32_t(gx), int32_t(gz))), Variant());
				if (cv.get_type() != Variant::ARRAY) {
					continue;
				}
				Array cell = cv;
				int64_t n = cell.size();
				for (int64_t i = 0; i < n; i++) {
					Dictionary c = cell[i];
					int64_t id = c[K_id];
					int64_t k = (id >= 0 && id < kn) ? int64_t(kp[id]) : -1;
					if ((k != K_GRAPPLER && k != K_DESTROYER) || (dtc[id] != 0) || alv[id] == 0 || id == s0 || id == s1) {
						continue;
					}
					Vector3 off = ofs[id];
					double wx = double(bp.x) + double(off.x);
					double wz = double(bp.z) + double(off.z);
					// (in the flat first: the line within reach of its middle at all)
					double qx = wx - ax;
					double qz = wz - az;
					double tt = clampf((qx * dx + qz * dz) / fl2, 0.0, len);
					double ex = ax + dx * tt - wx;
					double ez = az + dz * tt - wz;
					if (ex * ex + ez * ez > pad * pad) {
						continue;
					}
					double h = double(terrain->call(C_height, wx, wz));
					cps[id] = Vector3(float(wx), float(h), float(wz)); // (where it's drawn: hit() and the effects read it)
					tr_one(c, k, a, dir, len, rr);
				}
			}
		}
	}
	return tr_best;
}


// THE ROAD RAILS (scripts/road_rails.gd: RoadRails.add_city builds them, CityNav.build_grid hands them over; way() mirrored).
void SwarmCore::set_rails(const Array &p_fields, double p_cell, double p_near, double p_clear) {
	rails.clear();
	rail_cell = p_cell;
	rail_near = p_near;
	rail_clear = p_clear;
	for (int64_t i = 0; i < p_fields.size(); i++) {
		Array f = p_fields[i];
		Rect2i rc = f[0];
		PackedVector2Array a1 = f[1], a2 = f[2], pl = f[3];
		PackedByteArray on = f[4];
		RailField r;
		r.x0 = rc.position.x;
		r.z0 = rc.position.y;
		r.nx = rc.size.x;
		r.nz = rc.size.y;
		int64_t n = int64_t(r.nx) * r.nz;
		if (a1.size() != n || a2.size() != n || pl.size() != n || on.size() != n) {
			continue;
		}
		r.a1.resize(n * 2);
		r.a2.resize(n * 2);
		r.pl.resize(n * 2);
		r.on.resize(n);
		for (int64_t k = 0; k < n; k++) {
			r.a1[k * 2] = a1[k].x;
			r.a1[k * 2 + 1] = a1[k].y;
			r.a2[k * 2] = a2[k].x;
			r.a2[k * 2 + 1] = a2[k].y;
			r.pl[k * 2] = pl[k].x;
			r.pl[k * 2 + 1] = pl[k].y;
			r.on[k] = on[k];
		}
		r.roof = double(f[5]);
		rails.push_back(std::move(r));
	}
	railed.store(0);
}

bool SwarmCore::rail_way(double x, double z, double y, double gx, double gz, double bias, double &ox, double &oz) const {
	int32_t cx = int32_t(std::floor(x / rail_cell));
	int32_t cz = int32_t(std::floor(z / rail_cell));
	for (const RailField &f : rails) {
		int32_t ux = cx - f.x0, uz = cz - f.z0;
		if (ux < 0 || uz < 0 || ux >= f.nx || uz >= f.nz) {
			continue;
		}
		if (y > f.roof + rail_clear) {
			return false;
		}
		int64_t k = int64_t(uz) * f.nx + ux;
		double px = f.pl[k * 2], pz = f.pl[k * 2 + 1];
		double vx, vz;
		if (f.on[k] == 0) {
			if ((px == 0.0 && pz == 0.0) || px * gx + pz * gz < -0.2) {
				return false;
			}
			vx = px + gx * 0.35;
			vz = pz + gz * 0.35;
		} else {
			double ax = f.a1[k * 2], az = f.a1[k * 2 + 1];
			double d = ax * gx + az * gz;
			double bx = f.a2[k * 2], bz = f.a2[k * 2 + 1];
			if (bx != 0.0 || bz != 0.0) {
				double d2 = bx * gx + bz * gz;
				if (std::abs(d2) > std::abs(d) * (0.85 + 0.3 * bias)) {
					ax = bx;
					az = bz;
					d = d2;
				}
			}
			double sg = (d > 0.0 || (std::abs(d) < 0.05 && bias > 0.5)) ? 1.0 : -1.0;
			vx = ax * sg + px;
			vz = az * sg + pz;
		}
		double l = std::sqrt(vx * vx + vz * vz);
		if (l < 1e-6) {
			return false;
		}
		ox = vx / l;
		oz = vz / l;
		return true;
	}
	return false;
}
