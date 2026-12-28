// THE SEAWALL's pass in C++: SeawallSite.swarm_pass and the Tank-class on the wall (_tank_top, _gun_pick, _tank_pick,
// _tank_step, _tank_leap, _tank_fall, _lift, _hole_near, _wskip) in scripts/seawall_site.gd. An edit to one is an edit
// to the other (then tools/build_native.sh). The creature state is the GDScript's own (the same Dictionary keys), so the
// two passes are interchangeable; only the skip / pressed / segment caches are kept here, by creature id. What's rare
// calls back into the site (_nw_first, _nw_climb, _nw_wreck, _nw_maul, _tank_landed, _nw_ram, _nw_butt) or the swarm
// (_end_wind, release_climber). Not a parity port: the GDScript's float32 Vector2 math is done in doubles here.
#include "swarm_core.h"

#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <algorithm>
#include <cmath>
#include <limits>

using namespace godot;

namespace {

constexpr int64_t K_TANK = 0, K_GRAPPLER = 2, K_DESTROYER = 3;
constexpr uint8_t F_SWING = 2;
constexpr int64_t F_LATCHED = 1, F_AIR = 4, F_WIND = 8;
constexpr int32_t X_INERT = 1; // STAGE 2b: Swarm._fx's bit (the old c.has("inert"))
constexpr int64_t WR_GUN = 0, WR_LEAP = 1, WR_PROWL = 2;
constexpr double INF = std::numeric_limits<double>::infinity();
constexpr double TAU = 6.2831853071795864769252867666;
constexpr double PI = 3.1415926535897932384626433833;

inline double wmin(double a, double b) { return a < b ? a : b; }
inline double wmax(double a, double b) { return a > b ? a : b; }
inline double wclamp(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); }
inline double wlerp(double a, double b, double t) { return a + (b - a) * t; }
inline double wsmooth(double from, double to, double s) { // the engine's smoothstep (from > to: falling)
	if (std::fabs(from - to) < 1e-5) {
		return from <= to ? (s <= from ? 0.0 : 1.0) : (s <= to ? 1.0 : 0.0);
	}
	double t = wclamp((s - from) / (to - from), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}
inline double rnd() { return UtilityFunctions::randf(); }
inline double rnd(double a, double b) { return UtilityFunctions::randf_range(a, b); }
inline double fv(const Variant &v) { return double(v); }
inline int64_t iv(const Variant &v) { return int64_t(v); }
inline int64_t cell_key(int64_t gx, int64_t gz) { return (gx << 32) ^ (gz & 0xffffffffLL); }
inline int64_t floor_i(double x) { return int64_t(std::floor(x)); }

double pd(const Dictionary &d, const char *k) { return double(d[String(k)]); }

} // namespace

bool SwarmCore::wall_bind(Object *p_site, const Dictionary &P) {
	if (!bound || p_site == nullptr) {
		return false;
	}
	wsite = p_site;
#define WKEY(n) KW_##n = Variant(String(#n));
	WKEY(wfall) WKEY(wtp) WKEY(wclimb) WKEY(wdraw) WKEY(wr) WKEY(wsp) WKEY(wln) WKEY(wph) WKEY(wgk) WKEY(wtg) WKEY(wpk)
	WKEY(wga) WKEY(wgc) WKEY(feed) WKEY(wgun) WKEY(wlv) WKEY(wfp) WKEY(wfs) WKEY(wcd) WKEY(wface) WKEY(air) WKEY(wram)
	WKEY(wbutt) WKEY(wbash) WKEY(wcoil)
#undef WKEY
	WS_broken = StringName("seg_broken");
	WS_galive = StringName("gun_alive");
	WS_pour = StringName("pour_on");
	WS_bgen = StringName("_breach_gen");
	WS_clock = StringName("_clock");
	WC_first = StringName("_nw_first");
	WC_climb = StringName("_nw_climb");
	WC_wreck = StringName("_nw_wreck");
	WC_maul = StringName("_nw_maul");
	WC_landed = StringName("_tank_landed");
	WC_ram = StringName("_nw_ram");
	WC_butt = StringName("_nw_butt");
	WC_end_wind = StringName("_end_wind");
	WC_release = StringName("release_climber");
	WC_bash = StringName("_nw_bash");
	WC_coil = StringName("_nw_coil");

	PackedVector2Array sa = P["seg_a"], sb = P["seg_b"], sn = P["seg_n"];
	PackedVector3Array gp = P["gun_pos"];
	int64_t ns = sa.size();
	w_ax.assign(ns, 0.0), w_az.assign(ns, 0.0), w_bx.assign(ns, 0.0), w_bz.assign(ns, 0.0);
	w_nx.assign(ns, 0.0), w_nz.assign(ns, 0.0), w_len.assign(ns, 0.0), w_mx.assign(ns, 0.0), w_mz.assign(ns, 0.0);
	for (int64_t k = 0; k < ns; k++) {
		w_ax[k] = sa[k].x, w_az[k] = sa[k].y, w_bx[k] = sb[k].x, w_bz[k] = sb[k].y;
		w_nx[k] = sn[k].x, w_nz[k] = sn[k].y;
		w_len[k] = std::sqrt((w_bx[k] - w_ax[k]) * (w_bx[k] - w_ax[k]) + (w_bz[k] - w_az[k]) * (w_bz[k] - w_az[k]));
		w_mx[k] = (w_ax[k] + w_bx[k]) * 0.5, w_mz[k] = (w_az[k] + w_bz[k]) * 0.5;
	}
	w_gx.assign(gp.size(), 0.0), w_gz.assign(gp.size(), 0.0);
	for (int64_t g = 0; g < gp.size(); g++) {
		w_gx[g] = gp[g].x, w_gz[g] = gp[g].z;
	}
	PackedInt32Array sg0 = P["sg_start"], sg = P["sg"];
	w_sg0.assign(sg0.ptr(), sg0.ptr() + sg0.size());
	w_sg.assign(sg.ptr(), sg.ptr() + sg.size());
	PackedInt32Array cx = P["cell_x"], cz = P["cell_z"], c0 = P["cell_start"], cs = P["cell_seg"];
	w_cell.clear();
	for (int64_t i = 0; i < cx.size(); i++) {
		w_cell[cell_key(cx[i], cz[i])] = int32_t(i);
	}
	w_c0.assign(c0.ptr(), c0.ptr() + c0.size());
	w_cseg.assign(cs.ptr(), cs.ptr() + cs.size());
	PackedFloat64Array sp = P["spots"];
	w_spot_out.clear(), w_spot_up.clear(), w_spot_face.clear();
	for (int64_t i = 0; i + 2 < sp.size(); i += 3) {
		w_spot_out.push_back(sp[i]);
		w_spot_up.push_back(sp[i + 1]);
		w_spot_face.push_back(sp[i + 2] > 0.5 ? 1 : 0);
	}
	if (w_sg0.size() != size_t(ns + 1) || w_c0.size() != size_t(cx.size() + 1) || w_spot_out.empty()) {
		return false;
	}
	w_top = pd(P, "top"), w_hw = pd(P, "hw");
	W_ARC_LO = pd(P, "arc_lo"), W_ARC_HI = pd(P, "arc_hi"), W_ARC_CX = pd(P, "arc_cx"), W_ARC_CZ = pd(P, "arc_cz");
	W_ARC_PAD = pd(P, "ARC_PAD"), W_CELL = pd(P, "CELL"), W_CLIMB_REACH = pd(P, "CLIMB_REACH"), W_CLIMB_S = pd(P, "CLIMB_S");
	W_CLIMB_CODE = pd(P, "CLIMB_CODE"), W_TANK_WALK_V = pd(P, "TANK_WALK_V"), W_TANK_FALL_G = pd(P, "TANK_FALL_G");
	W_TANK_DRAW = pd(P, "TANK_DRAW"), W_TANK_RUN_V = pd(P, "TANK_RUN_V"), W_GUN_TEAR_R = pd(P, "GUN_TEAR_R");
	W_GUN_UP_S = pd(P, "GUN_UP_S"), W_GUN_WRECK_S = pd(P, "GUN_WRECK_S"), W_VMAX = pd(P, "WALL_VMAX"), W_SEG_KEEP = pd(P, "WSEG_KEEP");
	W_POUR_THRU_V = pd(P, "POUR_THRU_V"), W_POUR_EXIT = pd(P, "POUR_EXIT"), W_POUR_SLIDE_V = pd(P, "POUR_SLIDE_V");
	W_BUTT_EVERY = pd(P, "BUTT_EVERY"), W_BUTT_BACK = pd(P, "BUTT_BACK"), W_BUTT_REAR = pd(P, "BUTT_REAR");
	W_BUTT_STRIKE = pd(P, "BUTT_STRIKE"), W_P_GUN = pd(P, "TANK_P_GUN"), W_P_PROWL = pd(P, "TANK_P_PROWL");
	W_P_REGUN = pd(P, "TANK_P_REGUN"), W_LANE = pd(P, "TANK_LANE"), W_EDGE_SPREAD = pd(P, "TANK_EDGE_SPREAD");
	W_PEER0 = pd(P, "peer0"), W_PEER1 = pd(P, "peer1"), W_PROWL0 = pd(P, "prowl0"), W_PROWL1 = pd(P, "prowl1");
	W_PAUSE0 = pd(P, "pause0"), W_PAUSE1 = pd(P, "pause1"), W_SPEED0 = pd(P, "speed0"), W_SPEED1 = pd(P, "speed1");
	W_WEAVE = pd(P, "TANK_WEAVE"), W_LEAP_H0 = pd(P, "leap_h0"), W_LEAP_H1 = pd(P, "leap_h1"), W_LEAP_UP = pd(P, "TANK_LEAP_UP");
	W_DOWN_S = pd(P, "TANK_DOWN_S"), W_LAND_OFF = pd(P, "LAND_OFF");
	W_D_VAT = pd(P, "D_VAT"), W_D_WIND_T = pd(P, "D_WIND_T");
	W_GUN_SEGS = int64_t(P["TANK_GUN_SEGS"]), W_SKIP_MAX = int64_t(P["WSKIP_MAX"]), W_SLIDE_SEGS = int64_t(P["POUR_SLIDE_SEGS"]);
	W_GUN_CROWD = int64_t(P["TANK_GUN_CROWD"]);
	w_gcnt.assign(w_gx.size(), 0), w_gcnt_nx.assign(w_gx.size(), 0), w_maul.assign(w_gx.size(), -1.0);
	w_sk.clear(), w_lb.clear(), w_lp.clear(), w_sqx.clear(), w_sqz.clear(), w_si.clear();
	w_tick = 0, w_hole_gen = -1, w_said_climb = false;
	for (bool &f : w_first) {
		f = false;
	}
	w_bound = true;
	return true;
}

void SwarmCore::w_refresh() {
	w_broken = wsite->get(WS_broken);
	w_galive = wsite->get(WS_galive);
	w_pour = bool(wsite->get(WS_pour));
	w_breach_gen = int64_t(wsite->get(WS_bgen));
	w_clock = double(wsite->get(WS_clock));
}

void SwarmCore::w_grow(int64_t id) {
	if (id < int64_t(w_sk.size())) {
		return;
	}
	size_t n = size_t(id + 256);
	w_sk.resize(n, -1), w_lb.resize(n, -1), w_lp.resize(n, Vector3()), w_sqx.resize(n, 0.0), w_sqz.resize(n, 0.0);
	w_si.resize(n, -1);
}

// SeawallSite._wskip
void SwarmCore::w_skip(int64_t id, double margin, double dt) {
	int64_t n = std::min(int64_t(margin / (W_VMAX * wmax(dt, 0.001))) - 6, W_SKIP_MAX);
	if (n > 0) {
		w_sk[id] = w_tick + n;
	}
}

// SeawallSite._hole_near
int64_t SwarmCore::w_hole_near(int64_t si) {
	int64_t ns = w_broken.size();
	if (w_hole_gen != w_breach_gen || int64_t(w_hole.size()) != ns) {
		w_hole_gen = w_breach_gen;
		w_hole.assign(ns, -1);
		const uint8_t *br = w_broken.ptr();
		for (int64_t j = 0; j < ns; j++) {
			for (int64_t k = 1; k <= W_SLIDE_SEGS; k++) {
				if (j - k >= 0 && br[j - k] != 0) {
					w_hole[j] = int32_t(j - k);
					break;
				}
				if (j + k < ns && br[j + k] != 0) {
					w_hole[j] = int32_t(j + k);
					break;
				}
			}
		}
	}
	return w_hole[si];
}

// SeawallSite._lift
void SwarmCore::w_lift(Dictionary &c, bool on_face) {
	Vector3 p = cps[cid(c)];
	double h = height_terrain(p.x, p.z);
	double l = wmax(double(p.y) - h, 0.0);
	cps[cid(c)] = Vector3(p.x, h, p.z);
	bool had = c.has(KW_wface);
	if (!on_face && !had && std::fabs(l - lft[cid(c)]) < 0.05) {
		return;
	}
	lft[cid(c)] = l;
	if (on_face) {
		c[KW_wface] = true;
		set_lift(c, l + W_CLIMB_CODE);
	} else {
		if (had) {
			c.erase(KW_wface);
		}
		set_lift(c, l);
	}
}

// SeawallSite._off_the_gun
void SwarmCore::w_off_gun(Dictionary &c) {
	if (c.has(KW_wgc)) {
		c.erase(KW_wgc);
		c.erase(KW_wga);
		c.erase(KW_feed);
	}
}

// SeawallSite._gun_pick
int64_t SwarmCore::w_gun_pick(int64_t si, double px, double pz) {
	int64_t best = -1;
	double bs = INF;
	int64_t ns = int64_t(w_len.size());
	const uint8_t *ga = w_galive.ptr();
	for (int64_t k = std::max<int64_t>(si - W_GUN_SEGS, 0); k <= std::min<int64_t>(si + W_GUN_SEGS, ns - 1); k++) {
		for (int32_t j = w_sg0[k]; j < w_sg0[k + 1]; j++) {
			int64_t g = w_sg[j];
			int64_t n = w_gcnt[g];
			if (ga[g] != 0 && n < W_GUN_CROWD) {
				double sc = std::sqrt((px - w_gx[g]) * (px - w_gx[g]) + (pz - w_gz[g]) * (pz - w_gz[g])) * rnd(0.8, 1.4) + 30.0 * double(n);
				if (sc < bs) {
					bs = sc;
					best = g;
				}
			}
		}
	}
	if (best >= 0) {
		w_gcnt[best] += 1;
	}
	return best;
}

// SeawallSite._tank_pick
void SwarmCore::w_tank_pick(Dictionary &c, double px, double pz, int64_t si, double hw, int64_t r) {
	w_off_gun(c);
	c.erase(KW_wgun);
	c.erase(KW_wpk);
	if (r == WR_GUN) {
		int64_t gk = w_gun_pick(si, px, pz);
		if (gk >= 0) {
			c[KW_wr] = WR_GUN;
			c[KW_wgk] = gk;
			return;
		}
		r = WR_LEAP;
	}
	c.erase(KW_wgk);
	c[KW_wr] = r;
	double nx = w_nx[si], nz = w_nz[si];
	double s = (px - w_ax[si]) * nx + (pz - w_az[si]) * nz;
	double u = rnd(-W_EDGE_SPREAD, W_EDGE_SPREAD);
	double to_s = -hw + 1.0;
	if (r == WR_PROWL) {
		u = rnd(W_PROWL0, W_PROWL1) * (rnd() < 0.5 ? 1.0 : -1.0);
		to_s = wclamp(fv(c[KW_wln]), -hw + 4.0, hw - 4.0);
	}
	c[KW_wtg] = Vector2(float(px + nz * u + nx * (to_s - s)), float(pz - nx * u + nz * (to_s - s)));
}

// SeawallSite._tank_step
void SwarmCore::w_step(Dictionary &c, double &px, double &pz, double tx, double tz, double d, double spd, double dt) {
	double dx = (tx - px) / d, dz = (tz - pz) / d;
	double w = UtilityFunctions::sin(w_clock * 1.7 + fv(c[KW_wph])) * W_WEAVE * wclamp(d / 20.0, 0.0, 1.0);
	double ex = dx - dz * w, ez = dz + dx * w;
	double el = std::sqrt(ex * ex + ez * ez);
	if (el > 0.0) {
		ex /= el, ez /= el;
	}
	yw[cid(c)] = float(UtilityFunctions::atan2(-ex, -ez));
	vv[cid(c)] = spd;
	vhc[cid(c)] = 1;
	double st = wmin(spd * dt, d);
	px += ex * st, pz += ez * st;
}

// SeawallSite._tank_top
void SwarmCore::w_tank_top(Dictionary &c, int64_t id, double px, double pz, int64_t si, double hw, double dt) {
	double nx = w_nx[si], nz = w_nz[si];
	if (!c.has(KW_wr)) {
		c[KW_wsp] = rnd(W_SPEED0, W_SPEED1);
		c[KW_wln] = rnd(-W_LANE, W_LANE);
		c[KW_wph] = rnd() * TAU;
		double r = rnd();
		w_tank_pick(c, px, pz, si, hw, r < W_P_GUN ? WR_GUN : (r < W_P_GUN + W_P_PROWL ? WR_PROWL : WR_LEAP));
	}
	double spd = W_TANK_WALK_V * fv(c[KW_wsp]);
	int64_t gk = iv(c.get(KW_wgk, -1));
	if (iv(c[KW_wr]) == WR_GUN && (gk < 0 || w_galive.ptr()[gk] == 0)) {
		w_tank_pick(c, px, pz, si, hw, rnd() < W_P_REGUN ? WR_GUN : WR_LEAP);
		gk = iv(c.get(KW_wgk, -1));
	}
	double up_it = 0.0;
	size_t spot = size_t(id % int64_t(w_spot_out.size()));
	if (iv(c[KW_wr]) == WR_GUN) {
		w_gcnt_nx[gk] += 1;
		double gx = w_gx[gk], gz = w_gz[gk];
		double gd = std::sqrt((px - gx) * (px - gx) + (pz - gz) * (pz - gz));
		if (gd > W_GUN_TEAR_R) {
			w_off_gun(c);
			double k = fv(c[KW_wln]) * wclamp((gd - W_GUN_TEAR_R) / 40.0, 0.0, 1.0);
			double tx = gx + nx * k, tz = gz + nz * k;
			double d = std::sqrt((px - tx) * (px - tx) + (pz - tz) * (pz - tz));
			w_step(c, px, pz, tx, tz, wmax(d, 0.001), spd, dt);
		} else {
			if (!c.has(KW_wga)) {
				c[KW_wga] = UtilityFunctions::atan2(pz - gz, px - gx) + rnd(-0.9, 0.9);
			}
			up_it = wmin(fv(c.get(KW_wgc, 0.0)) + dt / W_GUN_UP_S, 1.0);
			c[KW_wgc] = up_it;
			c[KW_feed] = true;
			double ga = fv(c[KW_wga]);
			double ox = UtilityFunctions::cos(ga), oz = UtilityFunctions::sin(ga);
			double r = wlerp(W_GUN_TEAR_R, w_spot_out[spot], up_it);
			px = gx + ox * r, pz = gz + oz * r;
			yw[id] = float(UtilityFunctions::atan2(ox, oz));
			vv[id] = 0.0;
			vhc[id] = 1;
			double wg = fv(c.get(KW_wgun, 0.0)) + dt;
			c[KW_wgun] = wg;
			w_maul[gk] = wmax(w_maul[gk], wg / W_GUN_WRECK_S);
			if (wg >= W_GUN_WRECK_S) {
				up_it = 0.0;
				wsite->call(WC_wreck, gk);
				w_refresh();
				cb_unsafe();
				w_tank_pick(c, px, pz, si, hw, rnd() < W_P_REGUN ? WR_GUN : WR_LEAP);
			}
		}
	} else {
		Vector2 tg = c[KW_wtg];
		Variant pk = c.get(KW_wpk, Variant());
		if (pk.get_type() == Variant::NIL) {
			double d = std::sqrt((px - tg.x) * (px - tg.x) + (pz - tg.y) * (pz - tg.y));
			if (d > 1.0) {
				w_step(c, px, pz, tg.x, tg.y, d, spd, dt);
			} else {
				vv[id] = 0.0;
				vhc[id] = 1;
				if (iv(c[KW_wr]) == WR_LEAP) {
					c[KW_wpk] = rnd(W_PEER0, W_PEER1);
					yw[id] = float(UtilityFunctions::atan2(nx, nz));
				} else {
					c[KW_wpk] = rnd(W_PAUSE0, W_PAUSE1);
					yw[id] = float(rnd() < 0.5 ? UtilityFunctions::atan2(nx, nz) : UtilityFunctions::atan2(-nx, -nz));
				}
			}
		} else {
			vv[id] = 0.0;
			vhc[id] = 1;
			double k = fv(pk) - dt;
			c[KW_wpk] = k;
			if (k <= 0.0) {
				if (iv(c[KW_wr]) == WR_LEAP) {
					w_tank_leap(c, px, pz, si);
					return;
				}
				w_tank_pick(c, px, pz, si, hw, rnd() < W_P_REGUN ? WR_GUN : WR_LEAP);
			}
		}
	}
	double s2 = (px - w_ax[si]) * nx + (pz - w_az[si]) * nz;
	if (s2 < -hw + 0.5 || s2 > hw - 0.5) {
		double k = wclamp(s2, -hw + 0.5, hw - 0.5) - s2;
		px += nx * k, pz += nz * k;
	}
	cps[id] = Vector3(float(px), float(w_top + w_spot_up[spot] * up_it), float(pz));
	c[KW_wtp] = Vector2(float(px), float(pz));
	w_lift(c, up_it > 0.5 && w_spot_face[spot] != 0);
}

// SeawallSite._tank_leap
void SwarmCore::w_tank_leap(Dictionary &c, double px, double pz, int64_t si) {
	double nx = w_nx[si], nz = w_nz[si];
	double h = rnd(W_LEAP_H0, W_LEAP_H1);
	double a = rnd(-2.5, 2.5);
	w_off_gun(c);
	c.erase(KW_wtp);
	c.erase(KW_wr);
	c.erase(KW_wtg);
	c.erase(KW_wpk);
	c.erase(KW_wgk);
	c.erase(KW_wgun);
	c[KW_wlv] = Vector3(float(-nx * h + nz * a), float(W_LEAP_UP), float(-nz * h - nx * a));
	c[KW_wfp] = Vector3(float(px), float(w_top), float(pz));
	c[KW_wfs] = si;
	c[KW_wfall] = 0.0;
	yw[cid(c)] = float(UtilityFunctions::atan2(nx, nz));
	vv[cid(c)] = 0.0;
	vhc[cid(c)] = 1;
}

// SeawallSite._tank_fall
void SwarmCore::w_tank_fall(Dictionary &c, double dt) {
	double t = fv(c[KW_wfall]) + dt;
	Vector3 lv = c[KW_wlv];
	lv.y -= float(W_TANK_FALL_G * dt);
	Vector3 fp = c[KW_wfp];
	fp = Vector3(fp.x + float(lv.x * dt), fp.y + float(lv.y * dt), fp.z + float(lv.z * dt));
	double gh = height_terrain(fp.x, fp.z);
	if (fp.y <= gh) {
		int64_t si = iv(c.get(KW_wfs, -1));
		sw->call(WC_release, c);
		gzs[cid(c)] = 0.0;
		c[KW_wcd] = w_clock + W_DOWN_S;
		cps[cid(c)] = Vector3(fp.x, float(gh), fp.z);
		w_lift(c, false);
		wsite->call(WC_landed, c, si);
		cb_unsafe();
		return;
	}
	c[KW_wfall] = t;
	c[KW_wlv] = lv;
	c[KW_wfp] = fp;
	gzs[cid(c)] = -1.0 - wclamp((t - 0.08) / 0.24, 0.0, 1.0); // Swarm._air_pose
	cps[cid(c)] = fp;
	w_lift(c, false);
}

// SeawallSite.swarm_pass
void SwarmCore::wall_pass(double dt) {
	if (!w_bound || !bound) {
		return;
	}
	w_refresh();
	double hw = w_hw + 0.5;
	double lo = wmax(W_ARC_LO - hw - W_ARC_PAD, 0.0);
	double hi = W_ARC_HI + hw + W_ARC_PAD;
	double lo2 = lo * lo, hi2 = hi * hi;
	w_tick += 1;
	w_gcnt.swap(w_gcnt_nx);
	std::fill(w_gcnt_nx.begin(), w_gcnt_nx.end(), 0);
	std::fill(w_maul.begin(), w_maul.end(), -1.0);
	bool mauled = false;
	double keep2 = W_SEG_KEEP * W_SEG_KEEP;
	Array act = sw->get(S_active);
	for (int64_t i = 0; i < act.size(); i++) {
		Dictionary c = act[i];
		int64_t id = iv(c[K_id]);
		w_grow(id);
		if (w_sk[id] >= w_tick) {
			continue; // (still clear of the wall)
		}
		Vector3 p = cps[id];
		if (w_lb[id] == w_breach_gen && w_lp[id] == p) {
			continue; // (pressed to a face last pass and not moved since: first, before the rest's reads; only ever set for
			// a creature on the ground at a face, never a climber, so the GDScript's order of tests changes nothing)
		}
		double tp0 = prof_on ? prof_now() : 0.0;
		if (alv[id] == 0 || (fx[id] & X_INERT) != 0 || (fl[id] & F_LATCHED) != 0) {
			continue;
		}
		if (c.has(KW_wfall)) {
			w_tank_fall(c, dt); // (leapt off the land side)
			if (prof_on) {
				prof_add("wall.fall", prof_now() - tp0);
			}
			continue;
		}
		bool top = c.has(KW_wtp);
		if (top && id < fl.n && (fl[id] & (F_AIR | F_WIND)) != 0) {
			sw->call(WC_end_wind, c);
			cb_unsafe();
			if (id < fl.n) {
				fl[id] &= uint8_t(~F_AIR);
			}
			gzs[id] = 0.0;
			c[KW_air] = false;
			p = cps[id];
		}
		double px = p.x, py = p.y, pz = p.z;
		if (top) {
			Vector2 w2 = c[KW_wtp];
			px = w2.x, pz = w2.y;
		}
		double r2 = (px - W_ARC_CX) * (px - W_ARC_CX) + (pz - W_ARC_CZ) * (pz - W_ARC_CZ);
		if (r2 < lo2 || r2 > hi2) {
			if (top || c.has(KW_wclimb)) {
				sw->call(WC_release, c);
			}
			double rr = std::sqrt(r2);
			w_skip(id, wmax(lo - rr, rr - hi), dt);
			continue;
		}
		// The nearest segment (kept while within WSEG_KEEP m of where it was looked up, away from the segment's ends).
		int64_t si = -1;
		if (w_si[id] >= 0 && (px - w_sqx[id]) * (px - w_sqx[id]) + (pz - w_sqz[id]) * (pz - w_sqz[id]) < keep2) {
			si = w_si[id];
		} else {
			auto it = w_cell.find(cell_key(floor_i(px / W_CELL), floor_i(pz / W_CELL)));
			if (it == w_cell.end()) {
				if (top || c.has(KW_wclimb)) {
					sw->call(WC_release, c);
				}
				double ex = px - std::floor(px / W_CELL) * W_CELL;
				double ez = pz - std::floor(pz / W_CELL) * W_CELL;
				w_skip(id, 12.0 + wmin(wmin(ex, W_CELL - ex), wmin(ez, W_CELL - ez)), dt);
				continue;
			}
			double bd = INF, tbest = 0.0;
			for (int32_t j = w_c0[it->second]; j < w_c0[it->second + 1]; j++) {
				int32_t sg = w_cseg[j];
				double abx = w_bx[sg] - w_ax[sg], abz = w_bz[sg] - w_az[sg];
				double ll = abx * abx + abz * abz;
				double t = wclamp(((px - w_ax[sg]) * abx + (pz - w_az[sg]) * abz) / ll, 0.0, 1.0);
				double qx = w_ax[sg] + abx * t - px, qz = w_az[sg] + abz * t - pz;
				double d = qx * qx + qz * qz;
				if (d < bd) {
					bd = d;
					si = sg;
					tbest = t * std::sqrt(ll);
				}
			}
			if (si < 0) {
				continue;
			}
			if (tbest > W_SEG_KEEP * 2.0 && tbest < w_len[si] - W_SEG_KEEP * 2.0) {
				w_sqx[id] = px, w_sqz[id] = pz, w_si[id] = int32_t(si);
			} else {
				w_si[id] = -1;
			}
		}
		double nx = w_nx[si], nz = w_nz[si];
		double s = (px - w_ax[si]) * nx + (pz - w_az[si]) * nz;
		int64_t kind = id < ki.n ? int64_t(ki[id]) : -1;
		double reach = hw + (kind == K_TANK ? W_TANK_DRAW : W_CLIMB_REACH + 1.0);
		if (s > reach || s < -hw - 40.0) {
			w_skip(id, s > reach ? s - reach : -hw - s, dt);
			continue; // (well clear on the sea side; or past the wall inland)
		}
		if (si < w_broken.size() && w_broken.ptr()[si] != 0) {
			if (top || c.has(KW_wclimb)) {
				sw->call(WC_release, c); // (the walkway's gone from under it)
			}
			if (w_pour && s > -hw - W_POUR_EXIT) {
				px -= nx * W_POUR_THRU_V * dt, pz -= nz * W_POUR_THRU_V * dt;
				cps[id] = Vector3(float(px), float(py), float(pz));
				yw[id] = float(UtilityFunctions::atan2(nx, nz));
			}
			continue;
		}
		if (kind >= 0 && kind < 5 && !w_first[kind]) {
			w_first[kind] = true;
			wsite->call(WC_first, kind, si);
		}
		if (kind == K_TANK) {
			double cl = fv(c.get(KW_wclimb, 0.0));
			if (cl <= 0.0 && s >= hw + W_CLIMB_REACH) {
				double mv = wmin(W_TANK_RUN_V * dt, s - hw - W_CLIMB_REACH + 1.0);
				px -= nx * mv, pz -= nz * mv;
				cps[id] = Vector3(float(px), float(height_terrain(px, pz)), float(pz));
				yw[id] = float(UtilityFunctions::atan2(nx, nz));
				c[KW_wdraw] = true;
				continue;
			}
			if (cl < W_CLIMB_S && s < hw + W_CLIMB_REACH && s > -hw - 1.0) {
				if (s < 0.0 && cl <= 0.0 && w_clock < fv(c.get(KW_wcd, -1.0))) {
					double bx = px - nx * (hw + W_LAND_OFF + s), bz = pz - nz * (hw + W_LAND_OFF + s);
					cps[id] = Vector3(float(bx), float(height_terrain(bx, bz)), float(bz));
					yw[id] = float(UtilityFunctions::atan2(nx, nz)); // (turned to the city: 2026-11-28 #14)
					continue; // (just down off it into the city: the people first)
				}
				cl += dt;
				c[KW_wclimb] = cl;
				if (!w_said_climb) {
					w_said_climb = true;
					wsite->call(WC_climb);
				}
				bool sea = s >= 0.0;
				double k = (sea ? hw + 0.5 : -hw - 0.5) - s;
				double fx = px + nx * k, fz = pz + nz * k;
				double fh = height_terrain(fx, fz);
				cps[id] = Vector3(float(fx), float(fh + (w_top - fh) * wclamp(cl / W_CLIMB_S, 0.0, 1.0)), float(fz));
				yw[id] = float(sea ? UtilityFunctions::atan2(nx, nz) : UtilityFunctions::atan2(-nx, -nz));
				vv[id] = 0.0;
				vhc[id] = 1;
				w_lift(c, true);
			} else if (cl >= W_CLIMB_S) {
				w_tank_top(c, id, px, pz, si, hw, dt);
				mauled = true;
			}
			if (prof_on) {
				prof_add(cl >= W_CLIMB_S ? "wall.tank_top" : "wall.tank_climb", prof_now() - tp0);
			}
			continue;
		}
		if (prof_on) {
			prof_add("wall.other", prof_now() - tp0);
		}
		if (s > -hw && s < 0.0) {
			// (on the land side walking into the back of the wall: set back on the land face)
			double bx = px - nx * (hw + 0.5 + s), bz = pz - nz * (hw + 0.5 + s);
			Vector3 np = Vector3(float(bx), float(height_terrain(bx, bz)), float(bz));
			cps[id] = np;
			w_lp[id] = np, w_lb[id] = w_breach_gen;
			continue;
		}
		if (s > -hw) {
			if (s < hw + 0.5) {
				// BLOCKED: set back on the sea face (THE POUR: slid along it to a hole near).
				double k = hw + 0.5 - s;
				double fx = px + nx * k, fz = pz + nz * k;
				int64_t h = w_pour ? w_hole_near(si) : -1;
				if (h >= 0) {
					double tx = w_mx[h] + nx * (hw - 2.0) - fx, tz = w_mz[h] + nz * (hw - 2.0) - fz;
					double tl = std::sqrt(tx * tx + tz * tz);
					if (tl > 0.0) {
						double st = wmin(W_POUR_SLIDE_V * dt, tl);
						fx += tx / tl * st, fz += tz / tl * st;
					}
				}
				Vector3 np = Vector3(float(fx), float(py), float(fz));
				cps[id] = np;
				vv[id] = wmin(vv[id], 1.5);
				vhc[id] = 1;
				if (h < 0 && kind != K_DESTROYER && kind != K_GRAPPLER) {
					w_lp[id] = np, w_lb[id] = w_breach_gen;
				}
			}
			if (kind == K_GRAPPLER && s < hw + 3.0) {
				// THE GRAPPLER-CLASS AT THE WALL (2026-11-28): clubbing the face for nothing (SeawallSite._nw_bash)
				double gb = fv(c.get(KW_wbash, rnd(0.5, 3.0))) - dt;
				c[KW_wbash] = gb;
				if (gb <= 0.0 && !(id < fl.n && (fl[id] & F_SWING))) {
					wsite->call(WC_bash, c, si, Vector2(float(px), float(pz)));
					w_refresh();
					cb_unsafe();
				}
			}
			if (kind == K_DESTROYER) {
				if (!c.has(KW_wram)) {
					wsite->call(WC_ram, c, si, Vector2(float(px), float(pz)), vv[id]);
					w_refresh();
					cb_unsafe();
				} else {
					// THE HEADBUTT: backs off the face, rears up, throws itself at it; the blow lands as it hits.
					double bt = fv(c.get(KW_wbutt, W_BUTT_EVERY)) - dt;
					double u = wclamp(bt / W_BUTT_EVERY, 0.0, 1.0);
					double back = W_BUTT_BACK * (u > W_BUTT_STRIKE ? wsmooth(1.0, 0.45, u) : u / W_BUTT_STRIKE);
					double k = hw + 0.5 - s + back;
					Vector3 cp = cps[id];
					cps[id] = Vector3(float(px + nx * k), cp.y, float(pz + nz * k));
					yw[id] = float(UtilityFunctions::atan2(nx, nz));
					if (W_D_VAT > 0.5) {
						// (the VAT model: stands backing off, coils D_WIND_T s before the lunge, no rear lift: 2026-11-28 #9)
						vv[id] = u <= W_BUTT_STRIKE ? 30.0 : 0.5;
						vhc[id] = 1;
						if (bt <= W_BUTT_STRIKE * W_BUTT_EVERY + W_D_WIND_T && !c.has(KW_wcoil)) {
							c[KW_wcoil] = true;
							wsite->call(WC_coil, c);
							w_refresh();
							cb_unsafe();
						}
						lft[id] = 0.0;
					} else {
						vv[id] = u <= W_BUTT_STRIKE ? 30.0 : 3.0;
						vhc[id] = 1;
						double rear = W_BUTT_REAR * UtilityFunctions::sin(wclamp((1.0 - u) / (1.0 - W_BUTT_STRIKE), 0.0, 1.0) * PI);
						lft[id] = rear;
						set_lift(c, rear);
					}
					c[KW_wbutt] = bt;
					if (bt <= 0.0) {
						c.erase(KW_wcoil);
						c[KW_wbutt] = W_BUTT_EVERY;
						wsite->call(WC_butt, c, si, Vector2(float(px), float(pz)));
						w_refresh();
						cb_unsafe();
					}
				}
			}
		}
	}
	if (mauled) {
		PackedInt32Array gs;
		PackedFloat32Array sh;
		for (size_t g = 0; g < w_maul.size(); g++) {
			if (w_maul[g] >= 0.0) {
				gs.push_back(int32_t(g));
				sh.push_back(float(w_maul[g]));
			}
		}
		if (gs.size() > 0) {
			wsite->call(WC_maul, gs, sh);
		}
	}
}
