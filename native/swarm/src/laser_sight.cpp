// LaserSight: the Laser-class's sight-line trace (laser_sight.h; scripts/laser_net.gd ceiling_from / envelope / near_d).
#include "laser_sight.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/string_name.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <cmath>
#include <limits>

using namespace godot;

namespace {

constexpr double TAU = 6.2831853071795864769252867666; // (Math_TAU, GDScript's TAU)
constexpr double INF_D = std::numeric_limits<double>::infinity();

inline double clampd(double v, double lo, double hi) { return v > lo ? (v < hi ? v : hi) : lo; } // (NaN -> lo: a NaN from the wire must never become an array index) // (CLAMP / clampf)
inline double lerpd(double a, double b, double t) { return a + (b - a) * t; } // (Math::lerp / lerpf)
inline double mind(double a, double b) { return a < b ? a : b; } // (MIN / minf)
inline double maxd(double a, double b) { return a > b ? a : b; } // (MAX / maxf)
inline double smoothstep(double from, double to, double s) { return UtilityFunctions::smoothstep(from, to, s); }

} // namespace

void LaserSight::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bind", "params"), &LaserSight::bind);
	ClassDB::bind_method(D_METHOD("ceil_one", "l", "x", "z", "coarse", "hts", "env"), &LaserSight::ceil_one);
	ClassDB::bind_method(D_METHOD("ceil_all", "sites", "x", "z", "coarse", "hts", "env"), &LaserSight::ceil_all);
	ClassDB::bind_method(D_METHOD("near_d", "sites", "x", "z"), &LaserSight::near_d);
	ClassDB::bind_method(D_METHOD("ic_bind", "params"), &LaserSight::ic_bind);
	ClassDB::bind_method(D_METHOD("ic_list", "swarm", "ids", "own_shells", "thru"), &LaserSight::ic_list);
	ClassDB::bind_method(D_METHOD("ic_ready", "id", "until"), &LaserSight::ic_ready);
	ClassDB::bind_method(D_METHOD("ic_busy", "id", "until"), &LaserSight::ic_busy);
	ClassDB::bind_method(D_METHOD("ic_gap", "blob", "until"), &LaserSight::ic_gap);
	ClassDB::bind_method(D_METHOD("ic_pick", "p", "r", "now", "flags", "from", "wet", "stunned", "sight", "ground", "env"), &LaserSight::ic_pick);
	ClassDB::bind_method(D_METHOD("ic_report"), &LaserSight::ic_report);
}

bool LaserSight::bind(const Dictionary &p) {
	const char *keys[] = { "TRACE_N", "TRACE_BUNCH", "NEAR_EYE", "NEAR_TGT", "EARTH_R", "ENVELOPE_H", "ENVELOPE_L", "RANGE_FADE",
		"RANGE_FADE_H", "NEAR_EDGE", "T_N", "T_HALF", "T_CELL" };
	for (const char *k : keys) {
		if (!p.has(k)) {
			UtilityFunctions::print("LASER SIGHT: bind is missing ", k);
			return false;
		}
	}
	trace_n = int64_t(p["TRACE_N"]);
	const double tb = double(p["TRACE_BUNCH"]);
	bunch = tb / TAU; // (var bunch := TRACE_BUNCH / TAU)
	near_eye = p["NEAR_EYE"];
	near_tgt = p["NEAR_TGT"];
	earth_r = p["EARTH_R"];
	env_h = p["ENVELOPE_H"];
	env_l = p["ENVELOPE_L"];
	env_near_k = p.has("ENV_NEAR_K") ? double(p["ENV_NEAR_K"]) : 1.0; // (THE SQUEEZE: LaserNet.envelope)
	env_sq_from = p.has("ENV_SQ_FROM") ? double(p["ENV_SQ_FROM"]) : 0.0;
	env_sq_to = p.has("ENV_SQ_TO") ? double(p["ENV_SQ_TO"]) : 0.0;
	fade = p["RANGE_FADE"];
	fade_h = p["RANGE_FADE_H"];
	near_edge = p["NEAR_EDGE"];
	gn = int64_t(p["T_N"]);
	half = p["T_HALF"];
	cell = p["T_CELL"];
	tabs.clear();
	bound = gn > 1;
	return bound;
}

// t(k) for k in [0, n): u = float(k) / float(n), t = u - bunch * sin(TAU * u), as ceiling_from works them out
const std::vector<double> &LaserSight::table(int64_t n) {
	auto it = tabs.find(n);
	if (it != tabs.end()) {
		return it->second;
	}
	std::vector<double> &t = tabs[n];
	t.resize(size_t(n));
	const double nf = double(n);
	for (int64_t k = 0; k < n; k++) {
		const double u = double(k) / nf;
		t[size_t(k)] = u - bunch * UtilityFunctions::sin(TAU * u);
	}
	return t;
}

// ceiling_from's body after its chaff test (the GDScript applies that: a pure query), line for line.
double LaserSight::trace(const Vector3 &p_l, double x, double z, double coarse, const float *H, int64_t hn, const double *env, bool envelope) {
	const double max_range = env[0];
	const double earth_k = env[1];
	const double far_from = env[2];
	const double far_elev = env[3];
	const double near_skim_r = env[4];
	const double point_blank_r = env[5];
	const double lx = p_l.x;
	const double lz = p_l.z;
	const double ly = p_l.y;
	const double dx = x - lx;
	const double dz = z - lz;
	const double D = std::sqrt(dx * dx + dz * dz);
	if (D > max_range) {
		return INF_D;
	}
	int64_t n = int64_t(double(trace_n) / coarse);
	if (n < 16) {
		n = 16; // (maxi(int(TRACE_N / coarse), 16))
	}
	const std::vector<double> &tt = table(n);
	double best = -INF_D;
	const double bulge_k = D * D / (2.0 * earth_r * earth_k);
	const int64_t N = gn;
	const double top_i = double(N) - 1.001;
	(void)hn;
	for (int64_t k = 1; k < n; k++) {
		const double t = tt[size_t(k)];
		const double s = t * D;
		const double r = mind((s - near_eye) / near_eye, (D - s - near_tgt) / near_tgt);
		if (r <= 0.0) {
			continue;
		}
		const double px = lx + dx * t;
		const double pz = lz + dz * t;
		const double fx = clampd((px + half) / cell, 0.0, top_i);
		const double fz = clampd((pz + half) / cell, 0.0, top_i);
		const int64_t ix = int64_t(fx);
		const int64_t jz = int64_t(fz);
		const double tx = fx - double(ix);
		const int64_t j = jz * N + ix;
		double h = lerpd(lerpd(H[j], H[j + 1], tx), lerpd(H[j + N], H[j + N + 1], tx), fz - double(jz)) + t * (1.0 - t) * bulge_k;
		if (r < 1.0) {
			h -= (1.0 - r) * 30.0;
		}
		const double v = (h - ly) / t;
		if (v > best) {
			best = v;
		}
	}
	if (!envelope) { // (a mod's: ordnance is safe only behind the ground)
		return ly + best + fade_h * smoothstep(max_range - fade, max_range, D);
	}
	// envelope(D)
	double e = env_h * (1.0 - UtilityFunctions::exp(-D / env_l));
	if (env_near_k != 1.0) {
		e *= lerpd(env_near_k, 1.0, smoothstep(env_sq_from, env_sq_to, D)); // (THE SQUEEZE)
	}
	if (!std::isinf(far_from)) {
		const double hor = D * UtilityFunctions::tan(far_elev) + D * D / (2.0 * earth_r * earth_k);
		e = lerpd(e, hor, smoothstep(far_from * 0.6, far_from * 1.4, D));
	}
	if (near_skim_r > 0.0) {
		e *= smoothstep(near_skim_r - near_edge, near_skim_r, D); // (THE NEAR FIELD)
	}
	if (point_blank_r > 0.0) {
		e *= smoothstep(point_blank_r, point_blank_r + 30.0, D); // (POINT BLANK: LaserNet.POINT_BLANK_EDGE)
	}
	return maxd(ly + best, ly + e) + fade_h * smoothstep(max_range - fade, max_range, D);
}

double LaserSight::ceil_one(const Vector3 &p_l, double x, double z, double coarse, const PackedFloat32Array &hts, const PackedFloat64Array &env) {
	if (!bound || hts.size() < gn * gn || env.size() < 6) {
		return std::numeric_limits<double>::quiet_NaN();
	}
	return trace(p_l, x, z, coarse, hts.ptr(), hts.size(), env.ptr());
}

PackedFloat64Array LaserSight::ceil_all(const PackedVector3Array &sites, double x, double z, double coarse, const PackedFloat32Array &hts, const PackedFloat64Array &env) {
	PackedFloat64Array out;
	const int64_t n = sites.size();
	out.resize(n);
	if (!bound || hts.size() < gn * gn || env.size() < 6) {
		out.fill(std::numeric_limits<double>::quiet_NaN());
		return out;
	}
	const Vector3 *S = sites.ptr();
	const float *H = hts.ptr();
	const double *E = env.ptr();
	double *O = out.ptrw();
	for (int64_t i = 0; i < n; i++) {
		O[i] = trace(S[i], x, z, coarse, H, hts.size(), E);
	}
	return out;
}

// near_d: d2 = minf(d2, (s.x - x) * (s.x - x) + (s.z - z) * (s.z - z)) over the sites, then sqrt
double LaserSight::near_d(const PackedVector3Array &sites, double x, double z) const {
	double d2 = INF_D;
	const Vector3 *S = sites.ptr();
	for (int64_t i = 0; i < sites.size(); i++) {
		const double sx = S[i].x;
		const double sz = S[i].z;
		d2 = mind(d2, (sx - x) * (sx - x) + (sz - z) * (sz - z));
	}
	return std::sqrt(d2);
}

// --- THE ORDNANCE (LaserNet._pick_gd and _masked_line / _blocks for a shot at a shell: "tight", its own shot) ---
//
// Line for line the script's rules and its float types: a Vector2 / Vector3 is single, every sum of their members double.
// The script finds the bodies through its 32 m cells; here every body is tried against the line itself (a few ns each) and
// only one that would mask it is asked whether the script would have looked in its cell at all, so the answers are the same.

namespace {
constexpr double GRID = 32.0; // (LaserNet._GRID, Swarm's grid)
constexpr double SPLASH = 8.0; // (LaserNet.MASK_SPLASH: a const there)
inline int64_t cell_of(double v) { return int64_t(std::floor(v / GRID)); }

struct Sample {
	double px, pz, g;
	int64_t x0, x1, z0, z1;
};
} // namespace

struct LaserSight::Bodies {
	PackedVector3Array pos, off;
	PackedByteArray alive, det, ki, fl, gin;
	PackedInt32Array bl, fx;
	PackedInt64Array gk;
	PackedFloat64Array lift;
	Array blobs;
	int64_t n = 0;
};

bool LaserSight::ic_bind(const Dictionary &p) {
	const char *keys[] = { "TRIES", "EYE", "MASK_TOP", "MASK_END", "MASK_STEP", "MASK_REACH", "WIDE", "CONTACT", "MARGIN", "KR", "KH", "LATCHED", "SP" };
	for (const char *k : keys) {
		if (!p.has(k)) {
			UtilityFunctions::print("LASER SIGHT: ic_bind is missing ", k);
			return false;
		}
	}
	ic_tries = int64_t(p["TRIES"]);
	ic_eye = p["EYE"];
	m_top = p["MASK_TOP"];
	m_end = p["MASK_END"];
	m_step = p["MASK_STEP"];
	m_reach = p["MASK_REACH"];
	m_wide = p["WIDE"];
	m_contact = p["CONTACT"];
	m_margin = p["MARGIN"];
	bit_latched = int64_t(p["LATCHED"]);
	bit_sp = int64_t(p["SP"]);
	const PackedFloat64Array kr = p["KR"], kh = p["KH"];
	k_r.clear();
	k_h.clear();
	k_c.clear();
	k_m.clear();
	for (int64_t i = 0; i < kr.size() && i < kh.size(); i++) {
		k_r.push_back(kr[i] + m_margin);
		k_h.push_back(kh[i] + m_margin);
		k_c.push_back(kr[i] + m_contact);
		k_m.push_back(kh[i] * 0.5);
	}
	ic_bound = bound && ic_tries > 0 && m_step > 0.0 && !k_r.empty();
	return ic_bound;
}

void LaserSight::ic_list(Object *swarm, const PackedInt32Array &ids, const PackedByteArray &own_shells, const PackedByteArray &thru) {
	const ObjectID was = ic_sw;
	ic_sw = swarm != nullptr ? ObjectID(swarm->get_instance_id()) : ObjectID();
	if (was != ic_sw) {
		ic_rdy.clear();
		ic_bsy.clear();
		ic_gp.clear();
		ic_mass.clear();
		ic_mass_n = 0;
	}
	const size_t n = size_t(ids.size());
	ic_ids.assign(ids.ptr(), ids.ptr() + n);
	ic_own.assign(n, 2);
	ic_thru.assign(n, 0);
	for (size_t i = 0; i < n; i++) {
		if (int64_t(i) < own_shells.size()) {
			ic_own[i] = own_shells[int64_t(i)];
		}
		if (int64_t(i) < thru.size()) {
			ic_thru[i] = thru[int64_t(i)];
		}
	}
}

void LaserSight::ic_ready(int64_t id, double until) { ic_rdy[int32_t(id)] = until; }
void LaserSight::ic_busy(int64_t id, double until) { ic_bsy[int32_t(id)] = until; }
void LaserSight::ic_gap(int64_t blob, double until) { ic_gp[int32_t(blob)] = until; }

PackedInt32Array LaserSight::ic_report() const {
	PackedInt32Array out;
	out.resize(7);
	for (int64_t i = 0; i < 7; i++) {
		out[i] = rep[i];
	}
	return out;
}

// Terrain.base_height
double LaserSight::ground_at(const float *H, double x, double z) const {
	const int64_t N = gn;
	const double top_i = double(N) - 1.001;
	const double fx = clampd((x + half) / cell, 0.0, top_i);
	const double fz = clampd((z + half) / cell, 0.0, top_i);
	const int64_t i = int64_t(fx);
	const int64_t j = int64_t(fz);
	const double tx = fx - double(i);
	const double tz = fz - double(j);
	const int64_t k = j * N + i;
	return lerpd(lerpd(H[k], H[k + 1], tx), lerpd(H[k + N], H[k + N + 1], tx), tz);
}

int64_t LaserSight::ic_pick(const Vector3 &p, double r, double now, int64_t flags, int64_t from, const PackedByteArray &wet, const PackedInt32Array &stunned,
		const PackedFloat32Array &sight, const PackedFloat32Array &ground, const PackedFloat64Array &env) {
	for (int32_t &v : rep) {
		v = 0;
	}
	rep[0] = -1;
	Object *sw = ObjectDB::get_instance(uint64_t(ic_sw));
	if (!ic_bound || sw == nullptr || sight.size() < gn * gn || ground.size() < gn * gn || env.size() < 6) {
		return -2; // (the script's own)
	}
	static const StringName S_pos("_pos"), S_off("_off"), S_alive("_alive"), S_det("_det"), S_bl("_bl"), S_ki("_ki"), S_fl("_fl"), S_fx("_fx"), S_gin("_gin"),
			S_gk("_gk"), S_lift("_lift"), S_blobs("blobs");
	static const String K_pos("pos"), K_asleep("asleep");
	Bodies b;
	b.pos = sw->get(S_pos);
	b.off = sw->get(S_off);
	b.alive = sw->get(S_alive);
	b.det = sw->get(S_det);
	b.bl = sw->get(S_bl);
	b.blobs = sw->get(S_blobs);
	b.n = b.alive.size();
	if (b.pos.size() < b.n || b.off.size() < b.n || b.det.size() < b.n || b.bl.size() < b.n) {
		return -2;
	}
	const Vector3 *POS = b.pos.ptr();
	const Vector3 *OFF = b.off.ptr();
	const uint8_t *ALV = b.alive.ptr();
	const uint8_t *DET = b.det.ptr();
	const int32_t *BL = b.bl.ptr();
	const bool log = (flags & IC_LOG) != 0;
	struct Cand {
		double d;
		int32_t id;
		Vector3 w;
		bool thru;
	};
	std::vector<Cand> cand; // the nearest ic_tries, nearest first
	cand.reserve(size_t(ic_tries) + 1);
	int32_t lbi = -1;
	Vector3 bp;
	bool asleep = false, held = false;
	for (size_t i = 0; i < ic_ids.size(); i++) {
		const int32_t id = ic_ids[i];
		if (id < 0 || id >= b.n || ALV[id] == 0) {
			continue;
		}
		const int32_t bi = BL[id];
		if (bi != lbi) {
			lbi = bi;
			const Dictionary bd = b.blobs[bi];
			bp = bd[K_pos];
			asleep = (flags & IC_ASLEEP) != 0 && bool(bd.get(K_asleep, false));
			const auto g = ic_gp.find(bi);
			held = g != ic_gp.end() && now < g->second;
		}
		const Vector3 w = DET[id] != 0 ? POS[id] : bp + OFF[id];
		const double d = Vector2(real_t(double(w.x) - double(p.x)), real_t(double(w.z) - double(p.z))).length();
		if (d >= r || (int64_t(cand.size()) == ic_tries && d >= cand.back().d && !log)) {
			continue;
		}
		const auto rd = ic_rdy.find(id);
		bool rest = held || (rd != ic_rdy.end() && now < rd->second);
		for (int64_t s = 0; !rest && s < stunned.size(); s++) {
			rest = stunned[s] == id;
		}
		if (rest) {
			rep[3]++;
			continue;
		}
		if (asleep) {
			rep[4]++;
			continue;
		}
		if (int64_t(i) < wet.size() && wet[int64_t(i)] != 0) {
			continue;
		}
		if (ic_own[i] == 0 || (ic_own[i] == 2 && (flags & IC_OPEN) == 0)) {
			continue; // (a mod's: it lets this sort by)
		}
		if ((flags & IC_BUSY) != 0) {
			const auto bs = ic_bsy.find(id);
			if (bs != ic_bsy.end() && now < bs->second) {
				rep[2]++;
				continue;
			}
		}
		size_t k = cand.size();
		while (k > 0 && cand[k - 1].d > d) {
			k--;
		}
		if (int64_t(k) < ic_tries) {
			cand.insert(cand.begin() + k, Cand{ d, id, w, ic_thru[i] != 0 });
			if (int64_t(cand.size()) > ic_tries) {
				cand.pop_back();
			}
		}
	}
	rep[1] = int32_t(cand.size());
	const float *GR = ground.ptr();
	bool have = false;
	for (size_t k = size_t(maxd(double(from), 0.0)); k < cand.size(); k++) {
		const Cand &c = cand[k];
		const Vector3 eye(c.w.x, real_t(ground_at(GR, c.w.x, c.w.z) + ic_eye), c.w.z);
		if (double(p.y) <= trace(eye, p.x, p.z, 1.0, sight.ptr(), sight.size(), env.ptr(), (flags & IC_NO_ENV) == 0)) {
			rep[5]++;
			continue;
		}
		if ((flags & IC_NO_MASK) == 0 && !c.thru) {
			if (!have) {
				have = true;
				b.ki = sw->get(S_ki);
				b.fl = sw->get(S_fl);
				b.fx = sw->get(S_fx);
				b.gin = sw->get(S_gin);
				b.gk = sw->get(S_gk);
				b.lift = sw->get(S_lift);
				if (b.ki.size() < b.n || b.fl.size() < b.n || b.fx.size() < b.n || b.gin.size() < b.n || b.gk.size() < b.n || b.lift.size() < b.n) {
					return -2;
				}
				if (ic_mass_n > b.n) {
					ic_mass.clear();
					ic_mass_n = 0;
				}
				for (; ic_mass_n < b.n; ic_mass_n++) {
					const int32_t bi = BL[ic_mass_n];
					if (bi < 0) {
						continue;
					}
					if (size_t(bi) >= ic_mass.size()) {
						ic_mass.resize(size_t(bi) + 1);
					}
					ic_mass[size_t(bi)].push_back(int32_t(ic_mass_n));
				}
			}
			if (ic_masked(b, GR, eye, p, c.id)) {
				rep[6]++;
				continue;
			}
		}
		rep[0] = int32_t(k);
		return c.id;
	}
	return -1;
}

// _masked_line(eye, target, self_id, tight = true, fire = true, front = false)
bool LaserSight::ic_masked(const Bodies &b, const float *ground, const Vector3 &eye, const Vector3 &target, int32_t self_id) const {
	static const String K_pos("pos"), K_asleep("asleep"), K_creatures("creatures"), K_rx("rx"), K_rz("rz");
	const double ex0 = eye.x, ey0 = eye.y, ez0 = eye.z, tx0 = target.x, ty0 = target.y, tz0 = target.z;
	const double dx = tx0 - ex0;
	const double dz = tz0 - ez0;
	const double D = std::sqrt(dx * dx + dz * dz);
	if (D < 1.0) {
		return false;
	}
	const double ux = dx / D;
	const double uz = dz / D;
	// The samples it looks round (the beam low enough over the ground, or by the target).
	const double a_end = mind(D, m_end);
	const double b_start = maxd(D - m_end, a_end);
	const double reach = m_reach + m_wide;
	const double lat = 20.0 + m_wide;
	const double m_far = SPLASH + 12.0 + m_wide;
	std::vector<Sample> sm;
	double s = m_step * 0.5;
	while (s < D + m_step * 0.5) {
		if (s > a_end && s < b_start) {
			s = b_start + m_step * 0.5;
			continue;
		}
		const double sc = mind(s, D);
		s += m_step;
		const double px = ex0 + ux * sc;
		const double pz = ez0 + uz * sc;
		const double g = ground_at(ground, px, pz);
		const double by = lerpd(ey0, ty0, sc / D);
		if (by - g > m_top && D - sc > m_far) {
			continue;
		}
		sm.push_back({ px, pz, g, cell_of(px - reach), cell_of(px + reach), cell_of(pz - reach), cell_of(pz + reach) });
	}
	if (sm.empty()) {
		return false;
	}
	const uint8_t *ALV = b.alive.ptr();
	const uint8_t *DET = b.det.ptr();
	const uint8_t *KI = b.ki.ptr();
	const size_t nk = k_r.size();
	// _blocks, and before it the part of it that doesn't hang on a body's height (most fail that)
	auto near_line = [&](double bx, double bz, size_t ki) {
		const double q = clampd((bx - ex0) * ux + (bz - ez0) * uz, 0.0, D);
		const double ex = ex0 + ux * q - bx;
		const double ez = ez0 + uz * q - bz;
		const double r = k_r[ki] - m_margin;
		const double tx = tx0 - bx;
		const double tz = tz0 - bz;
		return ex * ex + ez * ez < r * r || tx * tx + tz * tz < k_c[ki] * k_c[ki];
	};
	auto blocks = [&](double bx, double by, double bz, size_t ki) {
		const double q = clampd((bx - ex0) * ux + (bz - ez0) * uz, 0.0, D);
		const double ex = ex0 + ux * q - bx;
		const double ez = ez0 + uz * q - bz;
		const double r = k_r[ki] - m_margin;
		if (ex * ex + ez * ez < r * r) {
			const double y = lerpd(ey0, ty0, q / D);
			if (y < by + k_h[ki] - m_margin && y > by - 0.0) {
				return true;
			}
		}
		const double tx = tx0 - bx;
		const double ty = ty0 - (by + k_m[ki]);
		const double tz = tz0 - bz;
		return tx * tx + ty * ty + tz * tz < k_c[ki] * k_c[ki];
	};
	// The individuals.
	const Vector3 *POS = b.pos.ptr();
	const uint8_t *GIN = b.gin.ptr();
	const uint8_t *FL = b.fl.ptr();
	const int32_t *FX = b.fx.ptr();
	const int64_t *GK = b.gk.ptr();
	const double *LIFT = b.lift.ptr();
	for (int64_t id = 0; id < b.n; id++) {
		if (GIN[id] == 0 || ALV[id] == 0 || id == self_id) {
			continue;
		}
		const Vector3 &c = POS[id];
		if (std::fabs((double(c.x) - ex0) * uz - (double(c.z) - ez0) * ux) > lat) {
			continue;
		}
		const size_t ki = KI[id];
		if (ki >= nk || !near_line(c.x, c.z, ki) || (FL[id] & bit_latched) != 0 || (FX[id] & bit_sp) != 0) {
			continue;
		}
		if (!blocks(c.x, double(c.y) + LIFT[id], c.z, ki)) {
			continue;
		}
		const int64_t gx = GK[id] >> 16; // (Swarm._gput's key: gx * 65536 + (gz & 0xFFFF))
		const int64_t gz = int64_t(int16_t(uint16_t(GK[id] & 0xFFFF)));
		for (const Sample &q : sm) {
			if (gx >= q.x0 && gx <= q.x1 && gz >= q.z0 && gz <= q.z1) {
				return true;
			}
		}
	}
	// The formations' mass.
	const Vector3 *OFF = b.off.ptr();
	const int64_t nb = b.blobs.size();
	for (int64_t bi = 0; bi < nb && size_t(bi) < ic_mass.size(); bi++) {
		if (ic_mass[size_t(bi)].empty()) {
			continue;
		}
		const Dictionary bd = b.blobs[bi];
		if (bool(bd.get(K_asleep, false))) {
			continue;
		}
		const Vector3 bp = bd[K_pos];
		const double rx = bd[K_rx], rz = bd[K_rz];
		const double wide = maxd(rx, rz) + 40.0;
		const double q0 = clampd((double(bp.x) - ex0) * ux + (double(bp.z) - ez0) * uz, 0.0, D);
		if (q0 > m_end + 60.0 && q0 < D - m_end - 60.0) {
			const double e0 = Vector2(real_t(double(bp.x) - ex0), real_t(double(bp.z) - ez0)).length();
			const double e1 = Vector2(real_t(double(bp.x) - tx0), real_t(double(bp.z) - tz0)).length();
			if (e0 > wide + m_end && e1 > wide + m_end) {
				continue;
			}
		}
		const double ex = ex0 + ux * q0 - double(bp.x);
		const double ez = ez0 + uz * q0 - double(bp.z);
		if (!(ex * ex + ez * ez < std::pow(wide, 2.0))) {
			continue;
		}
		if (Array(bd[K_creatures]).is_empty()) {
			continue;
		}
		for (const int32_t id : ic_mass[size_t(bi)]) {
			if (ALV[id] == 0 || DET[id] != 0 || id == self_id) {
				continue;
			}
			const Vector3 &off = OFF[id];
			const double wx = double(bp.x) + double(off.x);
			const double wz = double(bp.z) + double(off.z);
			if (std::fabs((wx - ex0) * uz - (wz - ez0) * ux) > lat) {
				continue;
			}
			const size_t ki = KI[id];
			if (ki >= nk || !near_line(wx, wz, ki)) {
				continue;
			}
			// (it stands on the ground under the first sample that looks in its cell)
			const int64_t cx = cell_of(off.x);
			const int64_t cz = cell_of(off.z);
			for (const Sample &q : sm) {
				const double lx = q.px - double(bp.x);
				const double lz = q.pz - double(bp.z);
				const double qx = lx / (rx + 40.0);
				const double qz = lz / (rz + 40.0);
				if (qx * qx + qz * qz > 1.0) {
					continue;
				}
				if (cx < cell_of(lx - reach) || cx > cell_of(lx + reach) || cz < cell_of(lz - reach) || cz > cell_of(lz + reach)) {
					continue;
				}
				if (blocks(wx, q.g, wz, ki)) {
					return true;
				}
				break;
			}
		}
	}
	return false;
}
