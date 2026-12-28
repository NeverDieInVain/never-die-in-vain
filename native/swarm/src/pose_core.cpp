// PoseCore: the gait and leg part of MechModel._pose (pose_core.h). Each function names the GDScript one it follows.
#include "pose_core.h"

#include "pose_core_io.h"

#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/basis.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <chrono>
#include <cmath>

using namespace godot;

namespace {

const double PI_D = 3.14159265358979323846;
const double TAU_D = 6.28318530717958647692;

inline double lerpd(double a, double b, double t) { return a + (b - a) * t; }
inline double clampd(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); }
inline double maxd(double a, double b) { return a > b ? a : b; }
inline double mind(double a, double b) { return a < b ? a : b; }
inline double d2r(double d) { return d * (PI_D / 180.0); }
inline double r2d(double r) { return r * (180.0 / PI_D); }
inline double sstep(double from, double to, double s) { // (Math::smoothstep)
	if (from == to) {
		return from <= to ? (s <= from ? 0.0 : 1.0) : (s <= to ? 1.0 : 0.0);
	}
	s = clampd((s - from) / (to - from), 0.0, 1.0);
	return s * s * (3.0 - 2.0 * s);
}
inline double move_toward(double from, double to, double d) {
	const double diff = to - from;
	return std::fabs(diff) <= d ? to : from + (diff > 0.0 ? d : -d);
}
inline double fposmod(double x, double y) {
	double v = std::fmod(x, y);
	if ((v < 0.0 && y > 0.0) || (v > 0.0 && y < 0.0)) {
		v += y;
	}
	return v + 0.0;
}
// (MechModel.pulse)
inline double pulse(double q, double c, double w_in, double w_out) {
	const double d = fposmod(q - c + 0.5, 1.0) - 0.5;
	const double r = d / (d < 0.0 ? w_in : w_out);
	return std::exp(-(r * r));
}
struct V2 {
	double x, y;
};
struct V4 {
	double x, y, z, w;
};
// (MechModel._spring)
inline V2 spring(V2 s, double target, double w, double z, double dt) {
	const double v = s.y + (w * w * (target - s.x) - 2.0 * z * w * s.y) * dt;
	return { s.x + v * dt, v };
}

// One pose's numbers the helpers share (the model's fields they read in the script).
struct Ctx {
	const double *c; // the constants
	const double *rs; // RUN_SWING, n x 4
	int rs_n;
	double run, bound;
	bool planted, gback;
	V2 gdir, gdir_leg;
	double thigh, shin, ankle, heel, toe;
	bool has_ball;
	double ball_x, ball_y;
	double stiff, lift, knee;
	double pg_dx = 0.0, pg_side = 1.0, pg_lat_out = 0.0;
	double hh = 0.0, hh_q = -1.0;
	bool hh_set = false;
};

// (_pg_reach)
V2 pg_reach(const Ctx &m) {
	const double L = m.thigh + m.shin;
	const double k = L * lerpd(1.0, m.c[C_LAT_REACH], std::fabs(m.gdir_leg.x));
	return { lerpd(m.c[C_PG_REACH_X], m.c[C_PG_RUN_REACH_X], m.run) * k, lerpd(m.c[C_PG_REACH_Y], m.c[C_PG_RUN_REACH_Y], m.run) * k };
}

// (_pg_strike)
double pg_strike(const Ctx &m) {
	return lerpd(m.c[C_PG_STRIKE], m.c[C_PG_RUN_STRIKE], m.run) * m.stiff;
}

// (_pg_roll)
V2 pg_roll(const Ctx &m, double f) {
	const double t = d2r(std::fabs(f));
	double b = m.ankle;
	if (f >= 0.0) {
		const double c = m.toe;
		return { c * (std::cos(t) - 1.0) - b * std::sin(t), c * std::sin(t) + b * (std::cos(t) - 1.0) };
	}
	double a = m.heel;
	if (m.has_ball) {
		a = m.ball_x;
		b -= m.ball_y;
	}
	return { a * (1.0 - std::cos(t)) + b * std::sin(t), a * std::sin(t) + b * (std::cos(t) - 1.0) };
}

// (_pg_flex)
double pg_flex(const Ctx &m, double u) {
	const double mid = lerpd(12.0, 18.0, m.run);
	const double ld = lerpd(26.0, 44.0, m.run);
	const double toe = lerpd(32.0, 42.0, m.run);
	const double r = (u - lerpd(0.15, 0.11, m.run)) / lerpd(0.11, 0.09, m.run);
	return mid + (ld - mid) * std::exp(-(r * r)) + (toe - mid) * sstep(0.6, 1.0, u);
}

// (_pg_hip)
double pg_hip(const Ctx &m, double q) {
	const double L = m.thigh + m.shin;
	const V2 rr = pg_reach(m);
	const V2 rs = pg_roll(m, pg_strike(m));
	const double xs = rr.x + rs.x;
	const double sp = lerpd(m.c[C_PG_STRIKE_SPAN], m.c[C_PG_RUN_SPAN_X], m.run) * L;
	const double hc = std::sqrt(maxd(sp * sp - xs * xs, 1.0)) + rs.y;
	const double gs = m.stiff;
	const double ht = mind(lerpd(m.c[C_PG_VAULT], m.c[C_PG_RUN_VAULT], m.run) * L, hc + lerpd(m.c[C_PG_BOB_X], m.c[C_PG_BOB_Y], m.run) * gs * L);
	const double sn = std::sin(PI_D * q);
	return lerpd(hc, maxd(ht, hc), sn * sn) - lerpd(m.c[C_PG_LOAD], m.c[C_PG_RUN_LOAD], m.run) * gs * L * pulse(q, 0.13, 0.06, 0.16);
}

// (_pg_float)
double pg_float(const Ctx &m, double q, double beta) {
	const double s0 = 2.0 * beta;
	if (m.run <= 0.0 || q <= s0 || s0 >= 1.0) {
		return 0.0;
	}
	return m.run * m.c[C_PG_RUN_FLOAT] * (m.thigh + m.shin) * std::sin(PI_D * (q - s0) / (1.0 - s0));
}

// (_run_key)
double run_key(const Ctx &m, double v, int col) {
	for (int k = 0; k < m.rs_n - 1; k++) {
		const double *a = m.rs + k * 4;
		const double *b = a + 4;
		if (v <= b[0]) {
			return lerpd(a[col], b[col], sstep(a[0], b[0], v));
		}
	}
	return m.rs[(m.rs_n - 1) * 4 + col];
}

// (_pg_ik) x thigh (on the hips, degrees), y knee, z foot pitch in the world, w the ankle's planned lift.
V4 pg_ik(Ctx &m, double p, double beta, double hip_deg) {
	const double *c = m.c;
	const double L = m.thigh + m.shin;
	const V2 rr = pg_reach(m);
	const double q = fposmod(p * 2.0, 1.0);
	double hh;
	if (m.hh_set && std::fabs(q - m.hh_q) < 1e-5) {
		hh = m.hh;
	} else {
		hh = pg_hip(m, q);
		m.hh = hh;
		m.hh_q = q;
		m.hh_set = true;
	}
	double x;
	double lift = 0.0;
	double up = 0.0;
	double foot;
	const double f_end = -lerpd(c[C_PG_TOE_OFF_X], c[C_PG_TOE_OFF_Y], m.run) * m.stiff;
	bool has_run_foot = false;
	double run_foot = 0.0;
	double v_sw = -1.0;
	const double strike = pg_strike(m);
	if (p < beta) {
		const double u = p / beta;
		foot = strike * (std::exp(-u / 0.045) - std::exp(-0.15 / 0.045) * mind(u / 0.15, 1.0)) + f_end * sstep(0.88, 1.0, u);
		const V2 rl = pg_roll(m, foot);
		x = lerpd(rr.x, -rr.y, u) + rl.x - m.pg_dx;
		up = rl.y;
	} else {
		const double v = (p - beta) / (1.0 - beta);
		const V2 r0 = pg_roll(m, f_end);
		const V2 r1 = pg_roll(m, strike);
		x = lerpd(-rr.y + r0.x, rr.x + r1.x, v < 1.0 ? lerpd(1.0 - std::pow(1.0 - v, 1.8), sstep(0.08, 0.75, v), m.run) : 1.0);
		lift = lerpd(c[C_PG_WALK_LIFT], c[C_PG_RUN_LIFT], m.run) * m.lift * L * std::sin(PI_D * std::pow(v, lerpd(0.9, 0.95, m.run)));
		x += c[C_PG_OVERREACH] * L * (1.0 - m.run) * sstep(0.55, 0.85, v) * (1.0 - sstep(0.85, 1.0, v));
		if (c[C_RUN_KEYED] > 0.5 && m.run > 0.0 && m.rs_n > 0) {
			double kx = run_key(m, v, 1) * L;
			const double kh = run_key(m, v, 2) * m.lift * L;
			double kf = run_key(m, v, 3);
			if (kf > 0.0) {
				kf *= c[C_PG_RUN_STRIKE] / 22.0;
			}
			const double x0 = -rr.y + r0.x;
			const double x1 = rr.x + r1.x;
			const double *first = m.rs;
			const double *last = m.rs + (m.rs_n - 1) * 4;
			kx += (x0 - first[1] * L) * (1.0 - sstep(0.0, 0.25, v)) + (x1 - last[1] * L) * sstep(0.75, 1.0, v);
			kf += (f_end - first[3]) * (1.0 - sstep(0.0, 0.2, v)) + (strike - last[3]) * sstep(0.8, 1.0, v);
			x = lerpd(x, kx, m.run);
			lift = lerpd(lift, kh, m.run);
			run_foot = kf;
			has_run_foot = true;
		}
		up = lerpd(r0.y, r1.y, sstep(0.0, 1.0, v)) + lift;
		foot = lerpd(lerpd(f_end, -c[C_PG_SWING_TOE], sstep(0.0, 0.12, v)), 4.0, sstep(0.3, 0.6, v)) + (strike - 4.0) * sstep(lerpd(0.7, 0.55, m.run), lerpd(1.0, 0.95, m.run), v);
		if (has_run_foot) {
			foot = lerpd(foot, run_foot, m.run);
		}
		v_sw = v;
	}
	const double fwd_k = std::fabs(m.gdir_leg.y);
	double x_l = x * m.gdir_leg.x * (m.gback ? -1.0 : 1.0);
	x_l += m.pg_side * (rr.x + rr.y) * 0.5 * std::fabs(m.gdir_leg.x) * c[C_LAT_OUT];
	x *= fwd_k;
	foot *= maxd(fwd_k, 0.25);
	double y = hh - up;
	m.pg_lat_out = r2d(std::atan2(x_l, maxd(y, 0.5)));
	y = std::sqrt(y * y + x_l * x_l);
	double d = clampd(std::sqrt(x * x + y * y), std::fabs(m.thigh - m.shin) + 0.05, L * 0.999);
	const double kc = clampd((m.thigh * m.thigh + m.shin * m.shin - d * d) / (2.0 * m.thigh * m.shin), -1.0, 1.0);
	double kmag = PI_D - std::acos(kc);
	const double kcap = d2r(lerpd(c[C_PG_SWING_KNEE], c[C_PG_RUN_SWING_KNEE], m.run)) * m.knee;
	if (p >= beta && kmag > kcap) {
		kmag = kcap;
		d = std::sqrt(m.thigh * m.thigh + m.shin * m.shin + 2.0 * m.thigh * m.shin * std::cos(kmag));
	}
	const double ac = clampd((m.thigh * m.thigh + d * d - m.shin * m.shin) / (2.0 * m.thigh * d), -1.0, 1.0);
	const double tw = std::atan2(x, y) + std::acos(ac);
	if (v_sw >= 0.0) {
		const double shin_w = r2d(tw - kmag);
		const double rel = lerpd(c[C_ANK_SWING_POINT], 0.0, sstep(0.3, 0.8, v_sw));
		const double kin = sstep(0.0, 1.0, clampd(v_sw / 0.4, 0.0, 1.0)) * (1.0 - sstep(0.55, 1.0, v_sw));
		const double aim = maxd(shin_w + rel, -c[C_ANK_WORLD_MAX]);
		foot = lerpd(foot, aim, kin);
		foot = shin_w + clampd(foot - shin_w, c[C_ANK_RANGE_X], c[C_ANK_RANGE_Y]);
		foot = maxd(foot, -c[C_ANK_WORLD_MAX]);
		if (foot < 0.0) {
			const double ta = m.heel;
			const double tb = m.ankle;
			for (int k = 0; k < 12; k++) {
				const double t = d2r(-foot);
				if (tb + up - tb * std::cos(t) - ta * std::sin(t) >= c[C_ANK_TOE_CLEAR]) {
					break;
				}
				foot = mind(foot + 5.0, 0.0);
			}
		}
	}
	return { r2d(tw) - hip_deg, -r2d(kmag), foot, lift + pg_float(m, q, beta) };
}

// (_gait_leg) x thigh swing, y knee, z foot pitch in the world, w sideways.
V4 gait_leg(const Ctx &m, double p, double beta, double side) {
	const double *c = m.c;
	const double a = lerpd(lerpd(20.0, 32.0, m.run), 36.0, m.bound) * (m.planted ? lerpd(c[C_PG_SWEEP_X], c[C_PG_SWEEP_Y], m.run) : 1.0);
	const double kswing = lerpd(lerpd(42.0, 72.0, m.run), 82.0, m.bound) * (m.planted ? lerpd(0.8, 0.7, m.run) : 1.0);
	const double kst = lerpd(6.0, 18.0, m.run);
	double sweep;
	double knee;
	double foot;
	double lift = 0.0;
	if (p < beta) {
		const double u = p / beta;
		sweep = 1.0 - 2.0 * u;
		knee = -kst * std::sin(PI_D * u) - 4.0;
		if (m.planted) {
			knee = 20.0 - pg_flex(m, u);
		}
		const double fs = m.planted ? 14.0 : 12.0;
		const double ft = m.planted ? -24.0 : -28.0;
		const double hl = m.planted ? 0.55 : 0.7;
		const double fl = m.planted ? 0.15 : 0.18;
		if (u < fl) {
			foot = m.planted ? fs * sstep(fl, 0.0, u) : fs * (1.0 - u / fl);
		} else if (u > hl) {
			foot = m.planted ? ft * sstep(hl, 1.0, u) : ft * (u - hl) / (1.0 - hl);
		} else {
			foot = 0.0;
		}
	} else {
		const double v = (p - beta) / (1.0 - beta);
		sweep = -1.0 + 2.0 * (1.0 - (1.0 - v) * (1.0 - v) * (1.0 - 0.4 * v));
		lift = std::sin(PI_D * std::pow(v, m.planted ? lerpd(1.0, 1.35, m.run) : 0.6));
		knee = -kswing * lift;
		if (m.planted) {
			knee = -maxd(kswing * lift, (pg_flex(m, 1.0) - 20.0) * (1.0 - sstep(0.0, 0.22, v)));
			foot = lerpd(-24.0, 8.0, sstep(0.0, 0.2, v)) + 6.0 * sstep(0.75, 1.0, v);
		} else {
			foot = lerpd(-28.0, 12.0, sstep(0.15, 1.0, v));
		}
	}
	const double fwd = m.gdir.y;
	const double lat = m.gdir.x;
	foot *= maxd(std::fabs(fwd), 0.35);
	if (m.planted) {
		sweep *= sweep > 0.0 ? 1.2 : 0.75;
	}
	return { a * sweep * fwd + lift * 12.0 * (1.0 - std::fabs(fwd)) + (m.planted ? lerpd(c[C_PG_THIGH_X], c[C_PG_THIGH_Y], m.run) : 0.0), knee, foot,
		12.0 * sweep * lat + side * 10.0 * std::fabs(lat) };
}

// (_leg_h)
double leg_h(const Ctx &m, double t1, double k, double fw, double z) {
	double h = m.thigh * std::cos(d2r(t1)) + m.shin * std::cos(d2r(t1 + k));
	const double f = d2r(fw);
	if (f < 0.0 && m.has_ball) {
		h += (m.ankle - m.ball_y) * std::cos(f) - m.ball_x * std::sin(f) + m.ball_y;
	} else {
		h += m.ankle * std::cos(f) + (f > 0.0 ? m.toe * std::sin(f) : -m.heel * std::sin(f));
	}
	return h * std::cos(d2r(z));
}

} // namespace

void PoseCore::_bind_methods() {
	ClassDB::bind_method(D_METHOD("n_in"), &PoseCore::n_in);
	ClassDB::bind_method(D_METHOD("n_out"), &PoseCore::n_out);
	ClassDB::bind_method(D_METHOD("n_const"), &PoseCore::n_const);
	ClassDB::bind_method(D_METHOD("set_consts", "consts", "run_swing"), &PoseCore::set_consts);
	ClassDB::bind_method(D_METHOD("add_table", "rows", "cols", "cycle_m", "cycle_deg"), &PoseCore::add_table);
	ClassDB::bind_method(D_METHOD("legs", "in"), &PoseCore::legs);
}

int PoseCore::n_in() const { return I_COUNT; }
int PoseCore::n_out() const { return O_COUNT; }
int PoseCore::n_const() const { return C_COUNT; }

void PoseCore::set_consts(const PackedFloat64Array &p_consts, const PackedFloat64Array &p_run_swing) {
	consts.assign(p_consts.ptr(), p_consts.ptr() + p_consts.size());
	run_swing.assign(p_run_swing.ptr(), p_run_swing.ptr() + p_run_swing.size());
}

int PoseCore::add_table(const PackedFloat32Array &p_rows, int p_cols, double p_cycle_m, double p_cycle_deg) {
	if (p_cols < POSE_RA_COLS || p_cols > 32 || p_rows.size() < p_cols || p_rows.size() % p_cols != 0) {
		return -1;
	}
	Table t;
	t.rows.assign(p_rows.ptr(), p_rows.ptr() + p_rows.size());
	t.cols = p_cols;
	t.n = int(p_rows.size()) / p_cols;
	t.cycle_m = p_cycle_m;
	t.cycle_deg = p_cycle_deg;
	tables.push_back(t);
	return int(tables.size()) - 1;
}

PackedFloat64Array PoseCore::legs(const PackedFloat64Array &p_in) const {
	PackedFloat64Array out_arr;
	if (p_in.size() != I_COUNT || !ready()) {
		return out_arr; // (empty: the script falls back to its own pose)
	}
	out_arr.resize(O_COUNT);
	compute(p_in.ptr(), out_arr.ptrw());
	return out_arr;
}

bool PoseCore::ready() const {
	return int(consts.size()) == C_COUNT;
}

void PoseCore::compute(const double *in, double *o) const {
	for (int k = 0; k < O_COUNT; k++) {
		o[k] = 0.0;
	}
	const double *c = consts.data();

	Ctx m;
	m.c = c;
	m.rs = run_swing.data();
	m.rs_n = int(run_swing.size()) / 4;
	m.run = in[I_RUN];
	m.bound = in[I_BOUND];
	m.planted = in[I_PLANTED] > 0.5;
	m.gback = in[I_GBACK] > 0.5;
	m.gdir = { in[I_GDIR_X], in[I_GDIR_Y] };
	m.gdir_leg = { in[I_GDIR_LEG_X], in[I_GDIR_LEG_Y] };
	m.thigh = in[I_THIGH_L];
	m.shin = in[I_SHIN_L];
	m.ankle = in[I_ANKLE];
	m.heel = in[I_HEEL];
	m.toe = in[I_TOE];
	m.has_ball = in[I_HAS_BALL] > 0.5;
	m.ball_x = in[I_BALL_X];
	m.ball_y = in[I_BALL_Y];
	m.stiff = in[I_GAIT_STIFF];
	m.lift = in[I_GAIT_LIFT];
	m.knee = in[I_GAIT_KNEE];

	const double se = in[I_SE];
	const double delta = in[I_DELTA];
	const double air = in[I_AIR];
	const double t_land = in[I_T_LAND];
	const bool fallen = in[I_FALLEN] > 0.5;
	const double amp = in[I_AMP];
	const double run = m.run;
	const double bound = m.bound;
	const bool planted = m.planted;
	const double skim = in[I_SKIM];
	const double slide = in[I_SLIDE];
	const double vx = in[I_VLOC_X], vy = in[I_VLOC_Y], vz = in[I_VLOC_Z];
	const double yaw_rate = in[I_YAW_RATE];
	const double jet = in[I_JET];
	const double hover_t = in[I_HOVER_T];
	const double climb_k = in[I_CLIMB_K];
	const int broken = int(in[I_BROKEN]);
	const int ra_leg = int(c[C_RA_LEG]);

	// --- Jump mode: walk / run / strafe on the legs, a leg jump, hanging on the units (_pose) ---
	const double up = 1.0 - se;
	const double wg = up * (1.0 - air);
	const double wair = up * air;
	double sq = 0.0;
	if (t_land < 1.2) {
		sq = in[I_LAND_AMT] * (t_land < 0.06 ? t_land / 0.06 : std::exp(-(t_land - 0.06) * 4.5));
	}
	double hard_env = 0.0;
	if (in[I_HARD_K] > 0.0 && t_land < c[C_HARD_LAND_T] && !fallen) {
		const double tl = t_land;
		hard_env = in[I_HARD_K] * (tl < 0.08 ? tl / 0.08 : (tl < 0.5 ? 1.0 : 1.0 - sstep(0.5, c[C_HARD_LAND_T], tl)));
		sq = maxd(sq, hard_env);
	}
	const double wc = wg * clampd(maxd(in[I_CROUCH_S], sq), 0.0, 1.0);
	const double ks = maxd(wg - wc, 0.0) * (1.0 - amp);
	const double beta = lerpd(lerpd(planted ? c[C_PG_BETA] : 0.6, planted ? c[C_PG_RUN_BETA] : 0.36, run), 0.28, bound);
	const double gk_full = wg * amp;
	const double gk = gk_full * in[I_GAIT_CALM];
	double ph = in[I_STRIDE] + in[I_PH_OFF];
	double gait_ph = in[I_GAIT_PH];
	double step_len = in[I_S_STEP_LEN];
	if (planted) {
		// (_plant_phase, the IK gait's branch)
		const double dt = clampd(delta, 0.0, 0.25);
		const double h = std::sqrt(vx * vx + vz * vz);
		if (!(dt <= 0.0 || h < 0.05)) {
			const V2 rr = pg_reach(m);
			const double cyc_len = maxd((rr.x + rr.y) / beta, c[C_PLANT_MIN_CYCLE]);
			const double rate = lerpd(TAU_D / cyc_len, 0.3 / 7.0, skim) * in[I_SLIP_MUL];
			step_len = PI_D / rate;
			gait_ph += h * dt * rate;
		}
		ph = gait_ph;
	}
	// (a rig's own Blender run and moves: their tables blended by the way it travels)
	double ra_w = 0.0;
	double ra_ph = in[I_RA_PH];
	float ra_row[32];
	for (int k = 0; k < 32; k++) {
		ra_row[k] = 0.0f;
	}
	bool ra_set = false;
	if (in[I_HAS_TABLES] > 0.5) {
		const double rsp = std::sqrt(vx * vx + vz * vz);
		const double dx = m.gdir_leg.x;
		const double dy = m.gdir_leg.y;
		const double wf = maxd(dy, 0.0) * maxd(dy, 0.0);
		const double wb = maxd(-dy, 0.0) * maxd(-dy, 0.0);
		const double ws = dx * dx;
		double wt = 0.0;
		if (in[I_HAS_TURN] > 0.5 && in[I_GROUNDED] > 0.5 && !fallen) {
			wt = sstep(0.4, 1.6, std::fabs(yaw_rate) * c[C_TURN_STEP_M]) * (1.0 - sstep(1.0, 3.0, rsp));
		}
		const double mv = clampd(rsp / 1.5, 0.0, 1.0) * (1.0 - wt);
		int p_id[4];
		double p_w[4];
		bool p_mir[4];
		int np = 0;
		const int nt = int(tables.size());
		const int id_ra = int(in[I_ID_RA]), id_side = int(in[I_ID_SIDE]), id_back = int(in[I_ID_BACK]), id_turn = int(in[I_ID_TURN]);
		if (id_ra >= 0 && id_ra < nt) {
			p_id[np] = id_ra, p_w[np] = wf * mv, p_mir[np] = false, np++;
		}
		if (id_side >= 0 && id_side < nt) {
			p_id[np] = id_side, p_w[np] = ws * mv, p_mir[np] = dx > 0.0, np++;
		}
		if (id_back >= 0 && id_back < nt) {
			p_id[np] = id_back, p_w[np] = wb * mv, p_mir[np] = false, np++;
		}
		if (wt > 0.0 && id_turn >= 0 && id_turn < nt) {
			p_id[np] = id_turn, p_w[np] = wt, p_mir[np] = yaw_rate < 0.0, np++;
		}
		double wsum = 0.0;
		double rate = 0.0;
		for (int k = 0; k < np; k++) {
			const Table &tb = tables[p_id[k]];
			wsum += p_w[k];
			rate += p_w[k] * (tb.cycle_deg >= 0.0 ? r2d(std::fabs(yaw_rate)) / tb.cycle_deg : rsp / tb.cycle_m);
		}
		if (wsum > 0.01) {
			ra_ph = fposmod(ra_ph + rate / wsum * delta, 1.0);
			for (int k = 0; k < np; k++) {
				if (p_w[k] <= 0.0) {
					continue;
				}
				// (_run_anim_sample)
				const Table &tb = tables[p_id[k]];
				const double x = ra_ph * tb.n;
				const int fi = int(std::floor(x));
				const float *ra = tb.rows.data() + size_t(((fi % tb.n) + tb.n) % tb.n) * tb.cols;
				const float *rb = tb.rows.data() + size_t((((fi + 1) % tb.n) + tb.n) % tb.n) * tb.cols;
				const double t = x - double(fi);
				float r[32];
				for (int j = 0; j < tb.cols; j++) {
					r[j] = float(lerpd(ra[j], rb[j], t));
				}
				if (p_mir[k]) {
					for (int j = 0; j < ra_leg; j++) {
						const float v = r[j];
						r[j] = r[ra_leg + j];
						r[ra_leg + j] = v;
					}
					r[5] = -r[5];
					r[ra_leg + 5] = -r[ra_leg + 5];
				}
				for (int j = 0; j < tb.cols; j++) {
					ra_row[j] = float(double(ra_row[j]) + double(r[j]) * p_w[k] / wsum);
				}
			}
			ra_set = true;
			ra_w = mind(wsum, 1.0) * wg * (1.0 - skim) * (1.0 - sstep(0.0, 1.0, slide));
		}
		if (ra_w > 0.5) {
			ph = ra_ph * TAU_D;
		}
	}
	const double cyc = ph - PI_D * beta;
	const double rock = planted ? c[C_PG_SWAY] : 1.0;
	const double keep_turn = in[I_WALK_STILL] > 0.5 ? 0.0 : 1.0;
	double g_roll = -3.0 * std::cos(cyc) * gk * (planted ? c[C_PG_ROLL] : 1.0 - 0.5 * run) * keep_turn;
	const double dl = in[I_DRAG_SIDE];
	if (dl != 0.0) {
		g_roll += c[C_DRAG_LEAN] * dl * wg;
	}
	const double g_yaw = (-7.0 * std::cos(ph) * m.gdir_leg.y * (planted ? lerpd(0.3, 0.8, run) : 1.0) * keep_turn - (planted ? 0.0 : 10.0) * m.gdir.x) * gk;
	double lean = -(3.0 + 4.0 * run + 8.0 * bound) * amp * m.gdir_leg.y * wg - 14.0 * wc + c[C_SLIDE_LEAN] * slide * m.gdir.y;
	lean -= c[C_HARD_LAND_LEAN] * hard_env * wg;
	const bool dyn = in[I_DYN] > 0.5; // (the dynamic poses, DynPose: the Alt dash's throw, the skim's lean and trail)
	const double *dp = in + I_DP0; // (DynPose.C_*)
	lean -= (dyn ? dp[13] : c[C_SKIM_LEAN]) * sstep(0.0, 1.0, skim);
	if (dyn) {
		lean += dp[0] * up;
	}
	if (planted) {
		lean -= lerpd(c[C_PG_LEAN_X], c[C_PG_LEAN_Y], run) * amp * maxd(m.gdir_leg.y, 0.0) * wg * (in[I_K89] > 0.5 ? lerpd(c[C_K89_LEAN], c[C_K89_RUN_LEAN], run) : 1.0);
		lean -= c[C_PG_TILT] * std::sin(TAU_D * fposmod(ph / PI_D, 1.0) - 0.6) * gk;
	}
	if (ra_w > 0.0) {
		lean = lerpd(lean, -double(ra_row[2 * ra_leg]), ra_w);
	}
	const double hop_roll = -clampd(vx / 14.0, -1.0, 1.0) * c[C_HOP_LEAN] * wair * (1.0 - jet);
	const double ext = 1.0 - sstep(0.05, 0.32, in[I_T_AIR]);
	const double reach = clampd((-vy - 2.0) / 8.0, 0.0, 1.0);
	const double vf = clampd(vz / 70.0, -1.0, 1.0);
	const double vr = clampd(vx / 70.0, -1.0, 1.0);
	const double vv = clampd(vy / 30.0, -1.0, 1.0);

	const double sway = in[I_SWAY_X];
	const double bob = in[I_BOB_X];
	double hip_deg = in[I_P_HIP] + sway * 4.0 + lean;
	double pel_ex = 0.0;
	if (planted) {
		pel_ex = mind(hip_deg + c[C_PG_PELVIS_MAX], 0.0) * clampd(gk * 1.5, 0.0, 1.0);
		hip_deg -= pel_ex;
	}
	const double body_deg = hip_deg + pel_ex + in[I_P_TORSO];
	const double yaw_g = d2r(g_yaw);
	const double leg_yaw = in[I_LEG_YAW];
	const double yaw_r = yaw_g - d2r(leg_yaw);
	const Basis hb = Basis(Vector3(0, 1, 0), real_t(yaw_r)) * Basis(Vector3(0, 0, 1), real_t(in[I_BANK_X] + d2r(g_roll + hop_roll + (dyn ? (dp[1] + dp[14]) * up : 0.0)))) * Basis(Vector3(1, 0, 0), real_t(d2r(hip_deg)));
	for (int k = 0; k < 3; k++) {
		const Vector3 col = hb.get_column(k);
		o[O_HB_XX + k * 3] = col.x;
		o[O_HB_XX + k * 3 + 1] = col.y;
		o[O_HB_XX + k * 3 + 2] = col.z;
	}
	const double hips_x = -0.4 * std::cos(cyc) * gk * (1.0 - 0.6 * run) * rock - in[I_SP_WEIGHT] * ks;
	double hips_z = in[I_S_HIPS_Z];
	if (planted) {
		hips_z = -lerpd(c[C_PG_HIP_FWD_X], c[C_PG_HIP_FWD_Y], run) * gk;
	}
	const double aim_y = in[I_AIM_Y];
	double torso_yaw = -1.5 * yaw_g + d2r(leg_yaw) + aim_y * (0.25 * up + 0.4 * se * in[I_ARMS_K]);
	torso_yaw += d2r(c[C_ONEHAND_TWIST]) * (in[I_ONEHAND1] - in[I_ONEHAND0]) * up;
	if (in[I_SHIELD_FITTED] > 0.5 && in[I_SBLOCK_W] > 0.0) {
		torso_yaw += d2r(c[C_SHIELD_BLOCK_TWIST]) * (int(in[I_SHIELD_SIDE]) == 0 ? -1.0 : 1.0) * sstep(0.0, 1.0, in[I_SBLOCK_W]) * (1.0 - in[I_SBROKEN_W]) * up;
	}
	double tx = d2r(in[I_P_TORSO] + pel_ex + 8.0 * wc + in[I_SP_TORSO] * ks - (planted ? c[C_PG_TORSO] * amp * maxd(m.gdir.y, 0.0) * wg : 0.0));
	double ty = torso_yaw;
	double tz = d2r(-0.8 * g_roll);
	if (dyn) {
		tx += d2r(dp[2] * up);
		tz += d2r(dp[3] * up);
	}
	double hx = d2r(-0.62 * body_deg + (in[I_SP_HEAD] - in[I_SP_TORSO]) * ks) + in[I_AIM_P] * 0.5 * up;
	double hy = (aim_y * 0.75) * up - torso_yaw - yaw_r;
	if (planted && gk > 0.001) {
		const double qs = fposmod(ph / PI_D, 1.0);
		const double nod = d2r(lerpd(c[C_PG_NOD_X], c[C_PG_NOD_Y], run) * pulse(qs, 0.13, lerpd(0.1, 0.16, run), lerpd(0.1, 0.2, run)) * gk);
		const double tws = d2r(lerpd(c[C_PG_TWIST], c[C_PG_RUN_TWIST], run) * std::cos(ph) * m.gdir_leg.y * gk);
		tx -= nod;
		ty += tws * keep_turn;
		hx += nod * 0.8;
		hy -= tws * 0.8 * keep_turn;
	}
	o[O_TORSO_X] = tx;
	o[O_TORSO_Y] = ty;
	o[O_TORSO_Z] = tz;
	o[O_HEAD_X] = hx;
	o[O_HEAD_Y] = hy;
	const double fwd_pitch = clampd(-body_deg / 68.0, 0.0, 1.0);
	double hmax = -1.0;
	double hmin = 1e9;

	// --- (_pendulums) the hanging legs' springs ---
	double jump_low = in[I_S_JUMP_LOW];
	double jump_ground = in[I_S_JUMP_GROUND];
	V2 pend_thigh[2], pend_knee[2], pend_lat[2], sk_th[2], sk_kn[2], sa_th[2], sa_kn[2], sa_lat[2];
	for (int i = 0; i < 2; i++) {
		pend_thigh[i] = { in[I_S_PEND_THIGH0_X + i * 2], in[I_S_PEND_THIGH0_Y + i * 2] };
		pend_knee[i] = { in[I_S_PEND_KNEE0_X + i * 2], in[I_S_PEND_KNEE0_Y + i * 2] };
		pend_lat[i] = { in[I_S_PEND_LAT0_X + i * 2], in[I_S_PEND_LAT0_Y + i * 2] };
		sk_th[i] = { in[I_S_SK_TH0_X + i * 2], in[I_S_SK_TH0_Y + i * 2] };
		sk_kn[i] = { in[I_S_SK_KN0_X + i * 2], in[I_S_SK_KN0_Y + i * 2] };
		sa_th[i] = { in[I_S_SA_TH0_X + i * 2], in[I_S_SA_TH0_Y + i * 2] };
		sa_kn[i] = { in[I_S_SA_KN0_X + i * 2], in[I_S_SA_KN0_Y + i * 2] };
		sa_lat[i] = { in[I_S_SA_LAT0_X + i * 2], in[I_S_SA_LAT0_Y + i * 2] };
	}
	if (wair > 0.001) {
		const double dt = clampd(delta, 0.0005, 0.05);
		const double af = clampd(in[I_ACC_Z] / 25.0, -1.0, 1.0);
		const double ar = clampd(in[I_ACC_X] / 25.0, -1.0, 1.0);
		const double ay = in[I_ACC_Y];
		const double au = clampd((ay > 0.0 ? 1.0 : (ay < 0.0 ? -1.0 : 0.0)) * maxd(std::fabs(ay) - c[C_PEND_AY_DEAD], 0.0) / 25.0, -1.0, 1.0);
		const double agl = in[I_AGL];
		jump_low = move_toward(jump_low, 1.0 - sstep(c[C_JUMP_LOW_X], c[C_JUMP_LOW_Y], agl), delta * 1.2);
		jump_ground = move_toward(jump_ground, 1.0 - sstep(c[C_JUMP_GROUND_X], c[C_JUMP_GROUND_Y], agl), delta * 3.0);
		const double lk = sstep(0.0, 1.0, jump_low);
		const double gkk = sstep(0.0, 1.0, jump_ground);
		const double trail = lerpd(1.0, c[C_JUMP_LOW_TRAIL], lk) * (1.0 - gkk);
		for (int i = 0; i < 2; i++) {
			const double lead = i == 0 ? 4.0 : -2.0;
			const double bobp = std::sin(hover_t * 1.7 + i * 1.1) * (1.0 - 0.7 * lk);
			const double stg_x = i == 0 ? c[C_BRACE_STAGGER_X] : c[C_BRACE_STAGGER_Z];
			const double stg_y = i == 0 ? c[C_BRACE_STAGGER_Y] : c[C_BRACE_STAGGER_W];
			double t_thigh = 6.0 + lead - maxd(af, 0.0) * 22.0 * trail + maxd(-af, 0.0) * 22.0 - maxd(vf, 0.0) * 10.0 * trail - mind(vf, 0.0) * 10.0 + (c[C_JUMP_BRACE_X] + stg_x) * lk + c[C_GROUND_BRACE_X] * gkk + 2.5 * bobp;
			double t_knee = -24.0 - (i == 0 ? 8.0 : 0.0) - maxd(af, 0.0) * 14.0 * trail + maxd(-af, 0.0) * 10.0 + (c[C_JUMP_BRACE_Y] + stg_y) * lk + c[C_GROUND_BRACE_Y] * gkk + vv * 6.0 - au * 8.0 + 4.0 * bobp;
			double t_lat = -ar * 4.0 - vr * 2.0;
			if (climb_k > 0.0) {
				const double ck = sstep(0.0, 1.0, climb_k);
				t_thigh = lerpd(t_thigh, c[C_CLIMB_THIGH] + 0.5 * lead + 1.5 * bobp, ck);
				t_knee = lerpd(t_knee, c[C_CLIMB_KNEE] - (i == 0 ? 3.0 : 0.0) + 2.0 * bobp, ck);
				t_lat = lerpd(t_lat, 0.0, ck * 0.5);
			}
			pend_thigh[i] = spring(pend_thigh[i], t_thigh, 3.6 + 0.4 * i, 0.35, dt);
			pend_knee[i] = spring(pend_knee[i], t_knee, 5.5, 0.45, dt);
			pend_lat[i] = spring(pend_lat[i], t_lat, 4.2, 0.3, dt);
			pend_thigh[i].x = clampd(pend_thigh[i].x, -40.0, 45.0);
			pend_knee[i].x = clampd(pend_knee[i].x, -75.0, -4.0);
			pend_lat[i].x = clampd(pend_lat[i].x, -6.0, 6.0);
			if (skim > 0.0) {
				const double drift = 1.6 * std::sin(hover_t * (1.3 + 0.4 * i) + i * 2.1);
				const double s_th = -maxd(af, 0.0) * 7.0 + maxd(-af, 0.0) * 9.0 + drift - au * 2.0;
				const double s_kn = -std::fabs(af) * 4.0 - au * 10.0 + vv * 4.0 + 0.8 * drift;
				sk_th[i] = spring(sk_th[i], s_th, 3.2 + 0.5 * i, 0.28, dt);
				sk_kn[i] = spring(sk_kn[i], s_kn, 4.5 + 0.4 * i, 0.3, dt);
				sk_th[i].x = clampd(sk_th[i].x, -c[C_SKIM_JIG_X], c[C_SKIM_JIG_X]);
				sk_kn[i].x = clampd(sk_kn[i].x, -c[C_SKIM_JIG_Y], c[C_SKIM_JIG_Y]);
			}
			if (lk > 0.0) {
				const double a_th = -af * 9.0 * (af > 0.0 ? 1.0 : 1.2) + 0.8 * std::sin(hover_t * (1.1 + 0.3 * i) + i * 1.7);
				const double a_kn = -std::fabs(af) * 4.0 - au * 7.0 - std::fabs(ar) * 2.5;
				const double a_lat = -ar * 7.0;
				sa_th[i] = spring(sa_th[i], a_th, 3.4 + 0.4 * i, 0.3, dt);
				sa_kn[i] = spring(sa_kn[i], a_kn, 4.6 + 0.3 * i, 0.32, dt);
				sa_lat[i] = spring(sa_lat[i], a_lat, 3.8, 0.3, dt);
				sa_th[i].x = clampd(sa_th[i].x, -c[C_SKATE_GIVE_X], c[C_SKATE_GIVE_X]);
				sa_kn[i].x = clampd(sa_kn[i].x, -c[C_SKATE_GIVE_Y], 3.0);
				sa_lat[i].x = clampd(sa_lat[i].x, -c[C_SKATE_GIVE_Z], c[C_SKATE_GIVE_Z]);
			}
		}
	}

	// --- the legs' loop (_pose) ---
	int footfalls = 0;
	const double onehand0 = in[I_ONEHAND0], onehand1 = in[I_ONEHAND1];
	const double stand_dx = in[I_STAND_DX], stand_dy = in[I_STAND_DY];
	const double splay = in[I_SPLAY];
	const double swing = in[I_SWING_X];
	const double vdash_s = in[I_VDASH_S];
	for (int i = 0; i < 2; i++) {
		const double side = i == 0 ? -1.0 : 1.0;
		const double st_thigh = in[I_ST_THIGH0 + i], st_knee = in[I_ST_KNEE0 + i], st_lat = in[I_ST_LAT0 + i];
		const double *pk = in + (i == 0 ? I_P_LEG0 : I_P_LEG1); // leg, leg lat, shin, foot
		double thigh = pk[0] + sway * 16.0 + bob * 16.0 + (st_thigh + stand_dx) * ks;
		double lat = side * (pk[1] + st_lat * ks + splay) + swing;
		double knee = pk[2] + sway * 10.0 - bob * 30.0 + (st_knee + stand_dy) * ks;
		double fw = hip_deg + thigh + knee + pk[3] + bob * 14.0 - (st_thigh + st_knee + stand_dx + stand_dy) * ks;
		const double ohs = (onehand0 - onehand1) * (i == 0 ? 1.0 : -1.0) * ks * up;
		if (ohs != 0.0) {
			thigh += c[C_ONEHAND_STEP] * ohs;
			knee -= c[C_ONEHAND_STEP] * 0.6 * std::fabs(ohs);
		}
		const double thigh0 = thigh;
		const double knee0 = knee;
		const double lat0 = lat;
		double last_gp = in[I_S_LAST_GP0 + i];
		double fw_s = in[I_S_FW_S0 + i];
		double pg_lift = in[I_S_PG_LIFT0 + i];
		bool pg_swing = in[I_S_PG_SWING0 + i] > 0.5;
		if (gk > 0.001) {
			double gp = fposmod(ph / TAU_D + (i == 0 ? 0.0 : 0.5), 1.0);
			if (planted && m.gback) {
				gp = 1.0 - gp;
			}
			const bool struck = !(planted && m.gback) ? (gp < last_gp - 0.5) : (last_gp >= beta && gp < beta && last_gp - gp < 0.5);
			if (struck && gk_full > 0.3 && wg > 0.5 && skim < 0.5) {
				footfalls++;
			}
			last_gp = double(float(gp)); // (a PackedFloat32Array in the script)
			const V4 g = gait_leg(m, gp, beta, side);
			thigh += g.x * gk;
			knee += g.y * gk;
			fw = lerpd(fw, g.z, gk);
			lat += g.w * gk;
			if (planted) {
				m.pg_dx = side * in[I_LEG_X] * std::sin(yaw_g) + lerpd(c[C_PG_HIP_FWD_X], c[C_PG_HIP_FWD_Y], run) * gk;
				m.pg_side = side;
				const V4 ik = pg_ik(m, gp, beta, hip_deg);
				thigh = lerpd(thigh, ik.x, gk);
				knee = lerpd(knee, ik.y, gk);
				fw_s = double(float(lerpd(fw_s, ik.z, 1.0 - std::exp(-c[C_FOOT_EASE] * maxd(delta, 0.0)))));
				fw = lerpd(fw, fw_s, gk);
				pg_lift = double(float(ik.w * gk));
				pg_swing = gp >= beta;
				lat += (m.pg_lat_out - g.w) * gk;
				if (gp < beta) {
					lat -= r2d(std::asin(clampd(hips_x / (m.thigh + m.shin), -0.5, 0.5))) * gk;
				}
				lat -= g_roll;
			}
			if (in[I_LEG_DEAD0 + i] > 0.5) {
				const double dk = clampd(amp * 6.0, 0.0, 1.0) * wg;
				thigh = lerpd(thigh, thigh0 + c[C_DRAG_POSE_X] + 3.0 * std::sin(ph), dk);
				knee = lerpd(knee, knee0 + c[C_DRAG_POSE_Y], dk);
				fw = lerpd(fw, c[C_DRAG_POSE_Z], dk);
				lat = lerpd(lat, lat0 + side * c[C_DRAG_POSE_W], dk);
				if (planted) {
					pg_lift = 0.0;
					pg_swing = false;
				}
			}
		} else if (planted) {
			pg_lift = 0.0;
			pg_swing = false;
		}
		if (wc > 0.001) {
			thigh = lerpd(thigh, c[C_CROUCH_X], wc);
			knee = lerpd(knee, c[C_CROUCH_Y], wc);
			fw = lerpd(fw, c[C_CROUCH_Z], wc);
			lat = lerpd(lat, side * (c[C_CROUCH_W] + in[I_CROUCH_SPLAY]), wc);
		}
		if (wair > 0.001) {
			const double tk = 1.0 - reach;
			const double at = ext * -14.0 + (1.0 - ext) * (reach * 20.0 + tk * (52.0 + (i == 0 ? 1.0 : -1.0)));
			const double ak = ext * -4.0 + (1.0 - ext) * (reach * -20.0 + tk * -96.0);
			const double af2 = ext * -38.0 + (1.0 - ext) * (reach * 6.0 + tk * -12.0);
			const double al = side * (4.0 + 3.0 * tk) - hop_roll;
			const double ht = pend_thigh[i].x;
			const double hk = pend_knee[i].x;
			const double hf = hip_deg + ht + hk - 46.0 + 4.0 * std::sin(hover_t * 1.7 + i * 1.1) - 0.25 * pend_thigh[i].y + 18.0 * climb_k + c[C_GROUND_SOLE] * sstep(0.0, 1.0, jump_ground) + c[C_LOW_SOLE] * sstep(0.0, 1.0, jump_low);
			const double hl = side * 6.0 + pend_lat[i].x;
			thigh = lerpd(thigh, lerpd(at, ht, jet), wair);
			knee = lerpd(knee, lerpd(ak, hk, jet), wair);
			fw = lerpd(fw, lerpd(af2, hf, jet), wair);
			lat = lerpd(lat, lerpd(al, hl, jet), wair);
			const double sk = sstep(0.0, 1.0, jump_low) * jet * (1.0 - sstep(0.0, 1.0, climb_k)) * wair; // (THE SURFACE SKATE)
			if (sk > 0.001) {
				const double *sp = c + (i == 0 ? C_SKATE_LEAD_X : C_SKATE_BACK_X);
				const double sb = 3.0 * std::sin(hover_t * 1.7 + i * 1.1);
				const double g_th = sa_th[i].x;
				const double g_kn = sa_kn[i].x;
				thigh = lerpd(thigh, sp[0] - hip_deg + 0.3 * sb + g_th - 0.5 * g_kn, sk);
				knee = lerpd(knee, sp[1] + sb + g_kn, sk);
				fw = lerpd(fw, sp[2] + g_th + 0.5 * g_kn, sk);
				lat = lerpd(lat, side * 6.0 + 0.5 * pend_lat[i].x + sa_lat[i].x, sk);
			}
		}
		if (skim > 0.001) {
			const double skk = sstep(0.0, 1.0, skim);
			const double give = -5.0 * std::cos(hover_t * c[C_SKIM_BOB_Y] + 0.4 * i);
			thigh = lerpd(thigh, c[C_SKIM_STIFF_X] - hip_deg + (i == 0 ? c[C_SKIM_LEAD_X] : c[C_SKIM_LEAD_Y]) + sk_th[i].x - 0.4 * give, skk);
			knee = lerpd(knee, c[C_SKIM_STIFF_Y] + sk_kn[i].x + give, skk);
			fw = lerpd(fw, c[C_SKIM_STIFF_Z] + 0.3 * sk_th[i].x, skk);
			lat = lerpd(lat, side * c[C_SKIM_STIFF_W] + 0.6 * pend_lat[i].x, skk);
		}
		if (std::fabs(vdash_s) > 0.001 && wg < 0.5) {
			const double vk = sstep(0.0, 1.0, std::fabs(vdash_s));
			const double *vp = c + (vdash_s > 0.0 ? C_VDASH_UP_X : C_VDASH_DOWN_X);
			const double vw = vk * (vdash_s > 0.0 ? c[C_VDASH_UP_WT] : c[C_VDASH_DOWN_WT]);
			thigh = lerpd(thigh, vp[0] - hip_deg + (i == 0 ? 2.0 : -2.0), vw);
			knee = lerpd(knee, vp[1], vw);
			fw = lerpd(fw, vp[2], vw);
			lat = lerpd(lat, side * vp[3], vw);
		}
		if (dyn && up > 0.001) { // (DynPose.leg; a Vector4 in the script: single precision)
			float ax = float(thigh), ay = float(knee), az = float(fw), aw = float(lat);
			const double w = dp[12];
			if (std::fabs(w) > 0.001) {
				const double *lg = dp + 4 + 4 * i;
				ax = float(lerpd(ax, lg[0] - hip_deg, w));
				ay = float(lerpd(ay, clampd(lg[1], c[C_DYN_KNEE_MAX], -2.0), w));
				az = float(lerpd(az, lg[2], w));
				aw = float(lerpd(aw, lg[3], w));
			}
			if (sstep(0.0, 1.0, skim) > 0.001) {
				ax = float(double(ax) + dp[15 + i]);
				ay = float(double(ay) - 0.5 * std::fabs(dp[15 + i]));
				az = float(double(az) + 0.4 * dp[15 + i]);
				aw = float(double(aw) + dp[17 + i]);
			}
			thigh = ax, knee = ay, fw = az, lat = aw;
		}
		if (ra_w > 0.0) {
			thigh = lerpd(thigh, double(ra_row[i * ra_leg]) - hip_deg, ra_w);
			knee = lerpd(knee, -double(ra_row[i * ra_leg + 1]), ra_w);
			fw = lerpd(fw, double(ra_row[i * ra_leg + 2]), ra_w);
			lat = lerpd(lat, side * double(ra_row[i * ra_leg + 4]), ra_w);
		}
		const double lh = leg_h(m, hip_deg + thigh, knee, fw, lat);
		o[O_RA_LH0 + i * 2] = lh;
		const int ol = i == 0 ? O_LEG0_X : O_LEG1_X; // leg x y z, shin x, foot x z
		o[ol] = d2r(thigh);
		o[ol + 1] = -side * d2r(in[I_SP_TOE0 + i] * ks) + (ra_w > 0.0 ? d2r(double(ra_row[i * ra_leg + 5])) * ra_w : 0.0);
		o[ol + 2] = d2r(lat);
		o[ol + 3] = d2r(knee);
		o[ol + 4] = d2r(fw - hip_deg - thigh - knee);
		o[ol + 5] = -side * d2r(st_lat * ks + splay);
		o[O_LPOSE0 + i * 4] = double(float(thigh));
		o[O_LPOSE0 + i * 4 + 1] = double(float(knee));
		o[O_LPOSE0 + i * 4 + 2] = double(float(fw));
		o[O_LPOSE0 + i * 4 + 3] = double(float(lat));
		const double rch = double(float(lh + (planted ? pg_lift : 0.0))); // (the feet laid on the ground are the script's: none here)
		o[O_REACH0 + i * 2] = rch;
		if (((broken >> (4 + i)) & 1) == 0 && !(planted && pg_swing && gk_full > 0.5 && ((broken >> (5 - i)) & 1) == 0)) {
			hmax = maxd(hmax, rch);
			hmin = mind(hmin, rch);
		}
		o[O_S_LAST_GP0 + i] = last_gp;
		o[O_S_FW_S0 + i] = fw_s;
		o[O_S_PG_LIFT0 + i] = pg_lift;
		o[O_S_PG_SWING0 + i] = pg_swing ? 1.0 : 0.0;
	}

	o[O_S_JUMP_LOW] = jump_low;
	o[O_S_JUMP_GROUND] = jump_ground;
	o[O_S_STEP_LEN] = step_len;
	o[O_S_HIPS_Z] = double(float(hips_z));
	for (int i = 0; i < 2; i++) {
		o[O_S_PEND_THIGH0_X + i * 2] = double(float(pend_thigh[i].x)), o[O_S_PEND_THIGH0_Y + i * 2] = double(float(pend_thigh[i].y));
		o[O_S_PEND_KNEE0_X + i * 2] = double(float(pend_knee[i].x)), o[O_S_PEND_KNEE0_Y + i * 2] = double(float(pend_knee[i].y));
		o[O_S_PEND_LAT0_X + i * 2] = double(float(pend_lat[i].x)), o[O_S_PEND_LAT0_Y + i * 2] = double(float(pend_lat[i].y));
		o[O_S_SK_TH0_X + i * 2] = double(float(sk_th[i].x)), o[O_S_SK_TH0_Y + i * 2] = double(float(sk_th[i].y));
		o[O_S_SK_KN0_X + i * 2] = double(float(sk_kn[i].x)), o[O_S_SK_KN0_Y + i * 2] = double(float(sk_kn[i].y));
		o[O_S_SA_TH0_X + i * 2] = double(float(sa_th[i].x)), o[O_S_SA_TH0_Y + i * 2] = double(float(sa_th[i].y));
		o[O_S_SA_KN0_X + i * 2] = double(float(sa_kn[i].x)), o[O_S_SA_KN0_Y + i * 2] = double(float(sa_kn[i].y));
		o[O_S_SA_LAT0_X + i * 2] = double(float(sa_lat[i].x)), o[O_S_SA_LAT0_Y + i * 2] = double(float(sa_lat[i].y));
	}
	o[O_UP] = up;
	o[O_WG] = wg;
	o[O_WAIR] = wair;
	o[O_WC] = wc;
	o[O_KS] = ks;
	o[O_BETA] = beta;
	o[O_GK_FULL] = gk_full;
	o[O_GK] = gk;
	o[O_HIP_DEG] = hip_deg;
	o[O_BODY_DEG] = body_deg;
	o[O_FWD_PITCH] = fwd_pitch;
	o[O_HMAX] = hmax;
	o[O_HMIN] = hmin;
	o[O_FOOTFALLS] = footfalls;
	o[O_HARD_ENV] = hard_env;
	o[O_STANCE_K] = ks;
	o[O_PH] = ph;
	o[O_GAIT_PH_O] = gait_ph;
	o[O_RA_PH_O] = ra_ph;
	o[O_RA_W] = ra_w;
	o[O_HIP_LAST] = hip_deg;
	o[O_HIPS_X] = hips_x;
	o[O_RA_SET] = ra_set ? 1.0 : 0.0;
	for (int k = 0; k < POSE_RA_COLS; k++) {
		o[O_RA_ROW0 + k] = ra_row[k];
	}
}

// --- PoseBody: one machine's leg state and joints ---

int64_t PoseBody::mism = 0;
double PoseBody::tm[5] = {};

static inline double now_us() {
	return std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

void PoseBody::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "core", "rig", "nodes"), &PoseBody::setup);
	ClassDB::bind_method(D_METHOD("legs_full", "in"), &PoseBody::legs_full);
	ClassDB::bind_method(D_METHOD("legs", "small", "p", "t", "dp", "check"), &PoseBody::legs);
	ClassDB::bind_method(D_METHOD("last_out"), &PoseBody::last_out);
	ClassDB::bind_method(D_METHOD("mismatches"), &PoseBody::mismatches);
	ClassDB::bind_method(D_METHOD("timings"), &PoseBody::timings);
}

void PoseBody::setup(const Ref<PoseCore> &p_core, const PackedFloat64Array &p_rig, const Array &p_nodes) {
	core = p_core;
	rig.assign(p_rig.ptr(), p_rig.ptr() + p_rig.size());
	ok = core.is_valid() && core->ready() && p_nodes.size() == 9 && int(rig.size()) > POSE_RIG_MAP[POSE_N_RIG - 1][1];
	for (int k = 0; k < 9 && ok; k++) {
		Object *ob = p_nodes[k];
		Node3D *n = Object::cast_to<Node3D>(ob);
		if (n == nullptr) {
			ok = false;
			break;
		}
		nodes[k] = n->get_instance_id();
	}
	seeded = false;
}

PackedFloat64Array PoseBody::legs_full(const PackedFloat64Array &p_in) {
	if (!ok || p_in.size() != I_COUNT) {
		return PackedFloat64Array();
	}
	const double *src = p_in.ptr();
	for (int k = 0; k < I_COUNT; k++) {
		in[k] = src[k];
	}
	seeded = true;
	return finish();
}

PackedFloat64Array PoseBody::legs(const PackedFloat64Array &p_small, const PackedFloat32Array &p_p, const PackedFloat64Array &p_t, const Array &p_dp, const PackedFloat64Array &p_check) {
	if (!ok || !seeded || p_small.size() != POSE_N_SMALL || p_p.size() < 18 || p_t.size() < 6) {
		return PackedFloat64Array();
	}
	const double *sm = p_small.ptr();
	for (int k = 0; k < POSE_N_SMALL; k++) {
		in[POSE_SMALL_IN[k]] = sm[k];
	}
	for (int k = 0; k < POSE_N_RIG; k++) {
		in[POSE_RIG_MAP[k][0]] = rig[POSE_RIG_MAP[k][1]];
	}
	const float *pp = p_p.ptr();
	for (int k = 0; k < POSE_N_P; k++) {
		in[POSE_P_MAP[k][0]] = pp[POSE_P_MAP[k][1]];
	}
	const double *tt = p_t.ptr();
	for (int k = 0; k < POSE_N_T; k++) {
		in[POSE_T_MAP[k][0]] = tt[POSE_T_MAP[k][1]];
	}
	// (the dynamic poses' springs, MechModel._dp: on when DynPose is and the model has them)
	const bool dyn = int(rig.size()) > 20 && rig[20] > 0.5 && p_dp.size() == POSE_N_D - 1;
	for (int k = 0; k < POSE_N_D; k++) {
		const int j = POSE_D_MAP[k][1];
		in[POSE_D_MAP[k][0]] = j == 0 ? (dyn ? 1.0 : 0.0) : (dyn ? double(Vector2(p_dp[j - 1]).x) : 0.0);
	}
	if (p_check.size() == I_COUNT) { // (tests: the script's own full pack of the same pose against what's kept here)
		const double *ck = p_check.ptr();
		for (int k = 0; k < I_COUNT; k++) {
			if (std::fabs(ck[k] - in[k]) > 1e-6 + 1e-6 * std::fabs(ck[k])) {
				mism++;
			}
		}
	}
	return finish();
}

PackedFloat64Array PoseBody::finish() {
	const double t0 = now_us();
	const double t1 = now_us();
	core->compute(in, out);
	const double t2 = now_us();
	for (int k = 0; k < POSE_N_FB; k++) {
		in[POSE_FB[k][0]] = out[POSE_FB[k][1]];
	}
	// (the joints go back with the rest: the script writes them)
	const double *o = out;
	const double t3 = now_us();
	PackedFloat64Array sm;
	sm.resize(POSE_N_SMALL_OUT);
	double *w = sm.ptrw();
	for (int k = 0; k < POSE_N_SMALL_OUT; k++) {
		w[k] = o[POSE_SMALL_OUT[k]];
	}
	tm[0] += t1 - t0;
	tm[1] += t2 - t1;
	tm[2] += t3 - t2;
	tm[3] += now_us() - t3;
	tm[4] += 1.0;
	return sm;
}

PackedFloat64Array PoseBody::timings() const {
	PackedFloat64Array a;
	a.resize(5);
	for (int k = 0; k < 5; k++) {
		a.set(k, tm[k]);
	}
	return a;
}

PackedFloat64Array PoseBody::last_out() const {
	PackedFloat64Array a;
	a.resize(O_COUNT);
	double *w = a.ptrw();
	for (int k = 0; k < O_COUNT; k++) {
		w[k] = out[k];
	}
	return a;
}

int64_t PoseBody::mismatches() const {
	return mism;
}
