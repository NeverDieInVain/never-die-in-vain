// WINGPICK (THE BETA STORE, stage 3; wing_grid.h): the AI wing's per-BETA loops in one pass each over the store's
// arrays. scripts/wingman.gd _pick_target (the pool, the sample, the scores, the keep and the tries' order),
// scripts/wingman_core.gd _scan, scripts/wingman_tactics.gd _stress_tick's crowd, line for line: a GDScript float is
// a double, a Vector3's components floats, each sum in the GDScript's order, and asin / atan2 / sin / cos are the
// engine's own (UtilityFunctions), so the same candidates get the same scores bit for bit and the same one is
// picked. What a BETA record still keeps as a key is read from the
// record itself ("lift", "air", a story's "sneak" / "rush_on": to arrays in the store's stage 2).
#include "wing_grid.h"

#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/vector2.hpp>

#include <cmath>
#include <cstdint>
#include <limits>

using namespace godot;

namespace {
constexpr double INF_D = std::numeric_limits<double>::infinity();
constexpr float INF_F = std::numeric_limits<float>::infinity();
constexpr double RAD2DEG = 180.0 / 3.14159265358979323846; // (Math::rad_to_deg)
inline int64_t floori(double v) { return int64_t(std::floor(v)); }
inline int64_t key_of(int64_t gx, int64_t gz) {
	return int64_t((uint64_t(uint32_t(int32_t(gx))) << 32) | uint64_t(uint32_t(int32_t(gz))));
}
inline double gsin(double x) { return UtilityFunctions::sin(x); }
inline double gcos(double x) { return UtilityFunctions::cos(x); }
inline double gasin(double x) { return UtilityFunctions::asin(x); }
inline double gatan2(double y, double x) { return UtilityFunctions::atan2(y, x); }
inline double clampd(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); } // (clampf)

// Swarm.frontal (scripts/swarm_damage.gd): `dir` from its body out to the shooter, inside its crest's arc.
inline bool frontal(float yawf, const Vector3 &dir, double crest_cos) {
	const Vector2 flat(dir.x, dir.z);
	if (double(flat.length()) < 0.25 * double(dir.length())) {
		return false;
	}
	const double yaw = double(yawf);
	const Vector2 f(float(-gsin(yaw)), float(-gcos(yaw)));
	return -double(flat.normalized().dot(f)) > crest_cos;
}

template <typename PA, typename T>
const T *buf(Object *o, const StringName &n, int64_t &count) {
	PA a = o->get(n);
	const int64_t sz = a.size();
	if (sz < count) {
		count = sz;
	}
	return sz > 0 ? a.ptr() : nullptr; // (the swarm's own buffer: read before anything can write it)
}
} // namespace

bool WingGrid::pick_bind(const PackedFloat64Array &p_half_h, const PackedInt32Array &kinds) {
	half_h.clear();
	for (int64_t i = 0; i < p_half_h.size(); i++) {
		half_h.push_back(p_half_h[i]);
	}
	if (kinds.size() < 4 || half_h.empty()) {
		return false;
	}
	k_grappler = kinds[0];
	k_destroyer = kinds[1];
	k_laser = kinds[2];
	k_tank = kinds[3];
	S_det = StringName("_det");
	S_ki = StringName("_ki");
	S_bl = StringName("_bl");
	S_fl = StringName("_fl");
	S_yaw = StringName("_yaw");
	S_blobs = StringName("blobs");
	S_asleep = StringName("asleep");
	S_creatures = StringName("creatures");
	S_lift = StringName("_lift"); // (the store's stage 2: its lift is a row, Swarm._lift)
	S_sneak = StringName("sneak");
	S_rush_on = StringName("rush_on");
	V_sneak = String("sneak");
	V_rush_on = String("rush_on");
	V_asleep = String("asleep");
	V_zero = 0.0;
	V_false = false;
	return true;
}

WingGrid::Full WingGrid::full() {
	Full r;
	Object *sw = sw_id != 0 ? ObjectDB::get_instance(ObjectID(sw_id)) : nullptr;
	if (sw == nullptr) {
		return r;
	}
	int64_t n = INT64_MAX;
	r.pos = buf<PackedVector3Array, Vector3>(sw, S_pos, n);
	r.alive = buf<PackedByteArray, uint8_t>(sw, S_alive, n);
	r.det = buf<PackedByteArray, uint8_t>(sw, S_det, n);
	r.ki = buf<PackedByteArray, uint8_t>(sw, S_ki, n);
	r.fl = buf<PackedByteArray, uint8_t>(sw, S_fl, n);
	r.bl = buf<PackedInt32Array, int32_t>(sw, S_bl, n);
	r.yaw = buf<PackedFloat32Array, float>(sw, S_yaw, n);
	r.lift = buf<PackedFloat64Array, double>(sw, S_lift, n);
	r.n = n == INT64_MAX ? 0 : n;
	r.blobs = sw->get(S_blobs);
	asleep_c.assign(size_t(r.blobs.size()), int8_t(-1));
	return r;
}

// Wingman._real for a BETA of the store: alive, out of its formation's mass, not on a hull, its formation awake.
bool WingGrid::real(const Full &rw, int64_t id) {
	if (rw.alive[id] == 0 || rw.det[id] == 0 || (rw.fl[id] & 1) != 0) { // (1: Swarm.F_LATCHED)
		return false;
	}
	const int64_t b = rw.bl[id];
	if (b < 0 || b >= int64_t(asleep_c.size())) {
		return true;
	}
	if (asleep_c[size_t(b)] < 0) {
		const Dictionary bd = rw.blobs[b];
		asleep_c[size_t(b)] = bool(bd.get(V_asleep, V_false)) ? 1 : 0;
	}
	return asleep_c[size_t(b)] == 0;
}

int64_t WingGrid::pick_pool(const Vector3 &lp, const Vector3 &pos, double r_lead, double r_self, int64_t cap, double close) {
	pool_.clear();
	keep_.clear();
	rest_.clear();
	pool_split = false;
	const Rows rw = rows();
	for (int pass = 0; pass < 2; pass++) {
		const Vector3 &at = pass == 0 ? lp : pos;
		const double r = pass == 0 ? r_lead : r_self;
		const int64_t x0 = floori((double(at.x) - r - pad) / cell);
		const int64_t x1 = floori((double(at.x) + r + pad) / cell);
		const int64_t z0 = floori((double(at.z) - r - pad) / cell);
		const int64_t z1 = floori((double(at.z) + r + pad) / cell);
		for (int64_t gx = x0; gx <= x1; gx++) {
			for (int64_t gz = z0; gz <= z1; gz++) {
				const std::vector<Ent> *v = at_cell(gx, gz);
				if (v == nullptr) {
					continue;
				}
				for (const Ent &e : *v) {
					if (e.id < rw.n && rw.alive[e.id] != 0 && double(rw.pos[e.id].distance_to(at)) < r) {
						pool_.push_back(&e);
					}
				}
			}
		}
	}
	const int64_t n = int64_t(pool_.size());
	if (n > cap) {
		pool_split = true;
		for (const Ent *e : pool_) {
			if (double(rw.pos[e->id].distance_to(pos)) < close) {
				keep_.push_back(e);
			} else {
				rest_.push_back(e);
			}
		}
		const int64_t room = cap - int64_t(keep_.size()) > 0 ? cap - int64_t(keep_.size()) : 0;
		if (room > 0 && !rest_.empty()) {
			return -n;
		}
	}
	return n;
}

// f: 0 the sample's random number, 1 PICK_R, 2 STRIKE_PICK_R, 3 the strike doctrine, 4 noe, 5 the guns' yaw limit,
// 6 keep_on, 7 on a story post, 8 the post's own sector counts (on a post, not berserk), 9 the id a friendly stands
// in the line to (-1), 10 the focus's id (-1), 11 the id it's on, for TARGET_STICK (-1), 12 the id it's on, weighed
// whatever the pool (-1), 13 an ace (THE CREST), 14 THE SEAWALL stands, 15 MATE_CREW_R, 16 MATE_EATEN_BONUS,
// 17 FOCUS_SCORE, 18 TARGET_STICK, 19 AIM_PITCH_LO, 20 AIM_PITCH_HI, 21 the crest arc's cosine, 22 NOE_AHEAD,
// 23 NOE_AHEAD_MAX, 24 the pool's cap.
// v: 0 pos, 1 One's, 2 the eye, 3 the post's facing (a unit vector on the ground), 4.. the mates being eaten.
Array WingGrid::pick_score(const PackedFloat64Array &f, const Basis &hbi, const PackedVector3Array &v, const PackedInt32Array &hunt) {
	Array out;
	PackedInt32Array ids;
	PackedFloat32Array scores;
	PackedInt32Array special;
	ids_.clear();
	if (f.size() < 25 || v.size() < 4 || half_h.empty()) {
		return out;
	}
	const Full rw = full();
	const Vector3 pos = v[0], lp = v[1], eye = v[2], face = v[3];
	const int64_t n_eaten = v.size() - 4;
	const Vector3 *eaten = v.ptr() + 4;
	const double pick_r = f[1], strike_r = f[2], yl = f[5];
	const bool strike = f[3] != 0.0, noe = f[4] != 0.0, keep_on = f[6] != 0.0, post = f[7] != 0.0, sector = f[8] != 0.0;
	const int64_t iff_id = int64_t(f[9]), focus_id = int64_t(f[10]), stick_id = int64_t(f[11]), add_id = int64_t(f[12]);
	const bool ace = f[13] != 0.0, seawall = f[14] != 0.0;
	const double crew_r = f[15], eaten_bonus = f[16], focus_score = f[17], stick = f[18], pitch_lo = f[19], pitch_hi = f[20];
	const double crest_cos = f[21], noe_ahead = f[22], noe_ahead_max = f[23];
	const int64_t cap = int64_t(f[24]);
	// The sample (a sea of them in reach): every one close kept, an even share of the rest.
	if (pool_split) {
		const int64_t room = cap - int64_t(keep_.size()) > 0 ? cap - int64_t(keep_.size()) : 0;
		if (room > 0 && !rest_.empty()) {
			const double step = double(rest_.size()) / double(room);
			const double off = f[0] * step;
			int64_t i = 0;
			while (i < room) {
				const int64_t j = int64_t(off + step * double(i));
				if (j >= int64_t(rest_.size())) {
					break;
				}
				keep_.push_back(rest_[size_t(j)]);
				i++;
			}
		}
		pool_.swap(keep_);
		pool_split = false;
	}
	// The one it's on, the crews round the mates being eaten, the hunted Laser-class: after the pool, in that order.
	extra_.clear();
	extra_.reserve(size_t(1 + hunt.size())); // (never grown below: the pool holds pointers into it)
	Array creatures;
	if (add_id >= 0 || hunt.size() > 0) {
		Object *sw = ObjectDB::get_instance(ObjectID(sw_id));
		if (sw != nullptr) {
			creatures = sw->get(S_creatures);
		}
	}
	if (add_id >= 0 && add_id < creatures.size()) {
		extra_.push_back(Ent{ Dictionary(creatures[add_id]), add_id });
		pool_.push_back(&extra_.back());
	}
	for (int64_t ei = 0; ei < n_eaten; ei++) {
		const Vector3 at = eaten[ei];
		const int64_t x0 = floori((double(at.x) - crew_r - pad) / cell);
		const int64_t x1 = floori((double(at.x) + crew_r + pad) / cell);
		const int64_t z0 = floori((double(at.z) - crew_r - pad) / cell);
		const int64_t z1 = floori((double(at.z) + crew_r + pad) / cell);
		for (int64_t gx = x0; gx <= x1; gx++) {
			for (int64_t gz = z0; gz <= z1; gz++) {
				const std::vector<Ent> *cv = at_cell(gx, gz);
				if (cv == nullptr) {
					continue;
				}
				for (const Ent &e : *cv) {
					if (e.id < rw.n && rw.alive[e.id] != 0 && double(rw.pos[e.id].distance_to(at)) < crew_r) {
						pool_.push_back(&e);
					}
				}
			}
		}
	}
	for (int64_t hi = 0; hi < hunt.size(); hi++) {
		const int64_t id = hunt[hi];
		if (id >= 0 && id < creatures.size()) {
			extra_.push_back(Ent{ Dictionary(creatures[id]), id });
			pool_.push_back(&extra_.back());
		}
	}
	for (const Ent *ep : pool_) {
		const int64_t id = ep->id;
		if (id < 0 || id >= rw.n) {
			continue;
		}
		const Vector3 p = rw.pos[id];
		const int64_t kind = rw.ki[id];
		const double d_me = double(p.distance_to(pos));
		if ((d_me > pick_r && !(strike && d_me < strike_r && kind == k_laser)) || !real(rw, id)) {
			continue;
		}
		if (kind == k_laser || (kind == k_destroyer && ace)) {
			special.push_back(int32_t(ids_.size())); // (THE SCREEN / THE CREST: the GDScript's own, from the top)
			ids_.push_back(int32_t(id));
			scores.push_back(0.0f);
			continue;
		}
		if (kind == k_grappler && (ep->c.has(V_sneak) || ep->c.has(V_rush_on))) {
			special.push_back(int32_t(ids_.size())); // (a story's Grappler-class: who it's for)
			ids_.push_back(int32_t(id));
			scores.push_back(0.0f);
			continue;
		}
		const double to_one = double(p.distance_to(lp));
		double score = -to_one * 1.2 - d_me * 0.6;
		const double hh = (kind < int64_t(half_h.size()) ? half_h[size_t(kind)] : 0.0) + rw.lift[id];
		const Vector3 lt = hbi.xform((p + Vector3(0.0f, float(hh), 0.0f) - eye).normalized());
		const double lpitch = gasin(clampd(double(lt.y), -1.0, 1.0));
		const double lyaw = gatan2(double(-lt.x), double(-lt.z));
		if (noe && (lpitch < pitch_lo || lpitch > pitch_hi || std::fabs(lyaw) > yl)) {
			continue;
		}
		score -= std::fabs(lyaw * RAD2DEG) * 0.4;
		if (noe && keep_on) {
			score += clampd(d_me * gcos(lyaw), 0.0, noe_ahead_max) * noe_ahead;
		}
		if (lpitch < pitch_lo) {
			score -= post ? 160.0 : 40.0;
		}
		for (int64_t ei = 0; ei < n_eaten; ei++) {
			if (double(p.distance_to(eaten[ei])) < crew_r) {
				score += eaten_bonus;
				break;
			}
		}
		if (sector && d_me > 1.0) {
			const Vector3 to(float(double(p.x) - double(pos.x)), 0.0f, float(double(p.z) - double(pos.z)));
			score += 60.0 * double(to.normalized().dot(face));
		}
		if (id == iff_id) {
			continue;
		}
		if (id == focus_id) {
			score += focus_score;
		}
		if (id == stick_id) {
			score += stick;
		}
		if (kind == k_grappler) {
			score += (to_one < 200.0 || d_me < 120.0) ? 70.0 : 0.0;
		} else if (kind == k_tank) {
			score += (rw.fl[id] & 4) != 0 ? 50.0 : 15.0; // (4: Swarm.F_AIR, the old c["air"])
		} else if (kind == k_destroyer) {
			// (not an ace: never THE CREST's pass. Only worth shooting from behind, or off its armoured arc at the wall)
			if (seawall) {
				score += frontal(rw.yaw[id], p - pos, crest_cos) ? -500.0 : 80.0;
			} else {
				const double yaw = double(rw.yaw[id]);
				const Vector3 fwd(float(-gsin(yaw)), 0.0f, float(-gcos(yaw)));
				score += double((pos - p).normalized().dot(fwd)) < -0.2 ? 80.0 : -500.0;
			}
		}
		ids_.push_back(int32_t(id));
		scores.push_back(float(score));
	}
	ids.resize(int64_t(ids_.size()));
	if (!ids_.empty()) {
		int32_t *w = ids.ptrw();
		for (size_t i = 0; i < ids_.size(); i++) {
			w[i] = ids_[i];
		}
	}
	out.push_back(ids);
	out.push_back(scores);
	out.push_back(special);
	return out;
}

PackedFloat64Array WingGrid::pick_top(const PackedFloat32Array &scores, int64_t tid, int64_t k) const {
	PackedFloat64Array out;
	const int64_t n = scores.size() < int64_t(ids_.size()) ? scores.size() : int64_t(ids_.size());
	const float *s = n > 0 ? scores.ptr() : nullptr;
	int64_t ci = -1;
	if (tid >= 0) {
		for (int64_t i = 0; i < n; i++) {
			if (ids_[size_t(i)] == tid && s[i] != -INF_F) {
				ci = i;
				break;
			}
		}
	}
	float best = -INF_F; // (WingDecide.keep_target's: the best of the others)
	for (int64_t i = 0; i < n; i++) {
		if (i != ci && s[i] > best) {
			best = s[i];
		}
	}
	out.push_back(double(ci));
	out.push_back(double(best));
	// The tries' order: the best, then the next best ... the first of equals each time (as the GDScript's walk).
	int64_t took[8];
	int64_t nt = 0;
	const int64_t kk = k < 8 ? k : 8;
	for (int64_t t = 0; t < kk; t++) {
		int64_t bi = -1;
		float bs = -INF_F;
		for (int64_t i = 0; i < n; i++) {
			if (s[i] > bs) {
				bool used = false;
				for (int64_t u = 0; u < nt; u++) {
					if (took[u] == i) {
						used = true;
						break;
					}
				}
				if (!used) {
					bs = s[i];
					bi = i;
				}
			}
		}
		if (bi < 0) {
			break;
		}
		took[nt++] = bi;
		out.push_back(double(bi));
	}
	return out;
}

PackedFloat64Array WingGrid::scan(const Vector3 &pos, const Vector3 &lp, double calm_r, double engage_out, double kite_r, bool kite_on) {
	PackedFloat64Array out;
	const double bm = nearest(pos, calm_r);
	const double bl = nearest(lp, calm_r);
	const Full rw = full();
	Vector3 kite(0.0f, 0.0f, 0.0f);
	Vector3 bp(INF_F, INF_F, INF_F);
	double bpd = INF_D;
	const int passes = double(lp.distance_to(pos)) > 1.0 ? 2 : 1;
	for (int pass = 0; pass < passes; pass++) {
		const Vector3 &at = pass == 0 ? pos : lp;
		const int64_t x0 = floori((double(at.x) - engage_out - pad) / cell);
		const int64_t x1 = floori((double(at.x) + engage_out + pad) / cell);
		const int64_t z0 = floori((double(at.z) - engage_out - pad) / cell);
		const int64_t z1 = floori((double(at.z) + engage_out + pad) / cell);
		for (int64_t gx = x0; gx <= x1; gx++) {
			for (int64_t gz = z0; gz <= z1; gz++) {
				const std::vector<Ent> *cv = at_cell(gx, gz);
				if (cv == nullptr) {
					continue;
				}
				for (const Ent &e : *cv) {
					const int64_t id = e.id;
					if (!(id < rw.n && rw.alive[id] != 0 && double(rw.pos[id].distance_to(at)) < engage_out)) {
						continue;
					}
					const Vector3 cp = rw.pos[id];
					const double dm = double(cp.distance_to(pos));
					const double dl = double(cp.distance_to(lp));
					if (kite_on && dm < kite_r && dm > 1.0 && (rw.ki[id] == k_grappler || rw.ki[id] == k_destroyer)) {
						// (the grind's step back: the nearer, the harder)
						const Vector3 away(float(double(pos.x) - double(cp.x)), 0.0f, float(double(pos.z) - double(cp.z)));
						kite += away / float(dm) * float(kite_r - dm);
					}
					const double dd = dm < dl ? dm : dl; // (minf)
					if (dd < bpd && dd < engage_out && real(rw, id)) {
						bpd = dd;
						bp = cp;
					}
				}
			}
		}
	}
	out.push_back(bm);
	out.push_back(bl);
	out.push_back(bpd);
	out.push_back(double(bp.x));
	out.push_back(double(bp.y));
	out.push_back(double(bp.z));
	out.push_back(double(kite.x));
	out.push_back(double(kite.z));
	return out;
}

PackedFloat64Array WingGrid::crowd(const Vector3 &pos, double r, double dy) const {
	PackedFloat64Array out;
	const Rows rw = rows();
	int64_t n = 0;
	int64_t quad = 0;
	Vector3 mid(0.0f, 0.0f, 0.0f);
	const int64_t x0 = floori((double(pos.x) - r - pad) / cell);
	const int64_t x1 = floori((double(pos.x) + r + pad) / cell);
	const int64_t z0 = floori((double(pos.z) - r - pad) / cell);
	const int64_t z1 = floori((double(pos.z) + r + pad) / cell);
	for (int64_t gx = x0; gx <= x1; gx++) {
		for (int64_t gz = z0; gz <= z1; gz++) {
			const std::vector<Ent> *cv = at_cell(gx, gz);
			if (cv == nullptr) {
				continue;
			}
			for (const Ent &e : *cv) {
				if (!(e.id < rw.n && rw.alive[e.id] != 0 && double(rw.pos[e.id].distance_to(pos)) < r)) {
					continue;
				}
				const Vector3 cp = rw.pos[e.id];
				if (double(pos.y) - double(cp.y) > dy) {
					continue;
				}
				n++;
				mid += cp;
				quad |= int64_t(1) << ((cp.x >= pos.x ? 1 : 0) + 2 * (cp.z >= pos.z ? 1 : 0));
			}
		}
	}
	out.push_back(double(n));
	out.push_back(double(quad));
	out.push_back(double(mid.x));
	out.push_back(double(mid.y));
	out.push_back(double(mid.z));
	return out;
}

int64_t WingGrid::count_kind(const Vector3 &at, double r, int64_t kind_mask, bool real_only) {
	const Full rw = full();
	int64_t n = 0;
	const int64_t x0 = floori((double(at.x) - r - pad) / cell);
	const int64_t x1 = floori((double(at.x) + r + pad) / cell);
	const int64_t z0 = floori((double(at.z) - r - pad) / cell);
	const int64_t z1 = floori((double(at.z) + r + pad) / cell);
	for (int64_t gx = x0; gx <= x1; gx++) {
		for (int64_t gz = z0; gz <= z1; gz++) {
			const std::vector<Ent> *cv = at_cell(gx, gz);
			if (cv == nullptr) {
				continue;
			}
			for (const Ent &e : *cv) {
				if (e.id < rw.n && rw.alive[e.id] != 0 && double(rw.pos[e.id].distance_to(at)) < r
						&& ((kind_mask >> rw.ki[e.id]) & 1) != 0 && (!real_only || real(rw, e.id))) {
					n++;
				}
			}
		}
	}
	return n;
}

// ---------------------------------------------------------------------------------------------------------------
// AllyPick (wing_pick.h): the allied units' walks.
#include "wing_pick.h"

#include <godot_cpp/core/class_db.hpp>

#include <unordered_map>

void AllyPick::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bind", "w_big", "w_small", "claim_t", "mech_cell", "group_cell", "crest_cos"), &AllyPick::bind);
	ClassDB::bind_method(D_METHOD("cache", "active", "swarm", "cprev", "cvel"), &AllyPick::cache);
	ClassDB::bind_method(D_METHOD("edge_rows", "blobs"), &AllyPick::edge_rows);
	ClassDB::bind_method(D_METHOD("edge", "rows", "p"), &AllyPick::edge);
	ClassDB::bind_method(D_METHOD("scan", "ap", "ak", "ai", "start", "look", "pos", "f", "claims"), &AllyPick::scan);
	ClassDB::bind_method(D_METHOD("mass_counts", "swarm", "n_blobs"), &AllyPick::mass_counts);
	ClassDB::bind_method(D_METHOD("mass_near", "creatures", "start", "step", "bp", "from", "swarm"), &AllyPick::mass_near);
	ClassDB::bind_method(D_METHOD("mech_walk", "ap", "ak", "ai", "start", "look", "v", "f", "swarm"), &AllyPick::mech_walk);
}

bool AllyPick::bind(const PackedFloat64Array &p_big, const PackedFloat64Array &p_small, double p_claim_t, double p_cell, double p_group, double p_crest) {
	w_big.clear();
	w_small.clear();
	for (int64_t i = 0; i < p_big.size(); i++) {
		w_big.push_back(p_big[i]);
	}
	for (int64_t i = 0; i < p_small.size(); i++) {
		w_small.push_back(p_small[i]);
	}
	claim_t = p_claim_t;
	mech_cell = p_cell;
	group_cell = p_group;
	crest_cos = p_crest;
	S_pos = StringName("_pos");
	S_alive = StringName("_alive");
	S_det = StringName("_det");
	S_bl = StringName("_bl");
	S_yaw = StringName("_yaw");
	S_off = StringName("_off");
	V_id = String("id");
	V_latched = String("latched");
	V_asleep = String("asleep");
	V_pos = String("pos");
	V_rx = String("rx");
	V_rz = String("rz");
	V_off = String("off");
	V_false = false;
	return !w_big.empty() && w_big.size() == w_small.size() && mech_cell > 0.0 && group_cell > 0.0;
}

Array AllyPick::cache(const Array &active, Object *swarm, const PackedVector3Array &p_cprev, const PackedVector3Array &p_cvel) {
	Array out;
	Array ac;
	PackedVector3Array ap;
	PackedByteArray ak;
	PackedInt32Array ai;
	PackedVector3Array cprev = p_cprev;
	PackedVector3Array cvel = p_cvel;
	if (swarm != nullptr) {
		int64_t n = INT64_MAX;
		const Vector3 *pos = buf<PackedVector3Array, Vector3>(swarm, S_pos, n);
		const uint8_t *alive = buf<PackedByteArray, uint8_t>(swarm, S_alive, n);
		const uint8_t *ki = buf<PackedByteArray, uint8_t>(swarm, StringName("_ki"), n);
		const uint8_t *fl = buf<PackedByteArray, uint8_t>(swarm, StringName("_fl"), n); // (1: Swarm.F_LATCHED, the old c["latched"])
		if (cprev.size() < n) {
			n = cprev.size();
		}
		if (cvel.size() < n) {
			n = cvel.size();
		}
		if (n == INT64_MAX) {
			n = 0;
		}
		Vector3 *pv_w = n > 0 ? cprev.ptrw() : nullptr;
		Vector3 *cv_w = n > 0 ? cvel.ptrw() : nullptr;
		const int64_t na = active.size();
		for (int64_t i = 0; i < na; i++) {
			const Dictionary c = active[i];
			const int64_t id = int64_t(c.get(V_id, Variant(-1)));
			if (id < 0 || id >= n || alive[id] == 0 || (fl[id] & 1) != 0) {
				continue;
			}
			const Vector3 p = pos[id];
			const Vector3 pv = pv_w[id];
			cv_w[id] = (pv.x != INF_F && pv.distance_squared_to(p) < 64.0f) ? (p - pv) * 10.0f : Vector3(0.0f, 0.0f, 0.0f);
			pv_w[id] = p;
			ac.push_back(c);
			ap.push_back(p);
			ak.push_back(ki[id]);
			ai.push_back(int32_t(id));
		}
	}
	out.push_back(ac);
	out.push_back(ap);
	out.push_back(ak);
	out.push_back(ai);
	out.push_back(cprev);
	out.push_back(cvel);
	return out;
}

PackedFloat64Array AllyPick::edge_rows(const Array &blobs) const {
	PackedFloat64Array out;
	const int64_t n = blobs.size();
	for (int64_t i = 0; i < n; i++) {
		const Dictionary b = blobs[i];
		if (bool(b.get(V_asleep, V_false))) {
			continue;
		}
		const Vector3 bp = b.get(V_pos, Variant(Vector3()));
		out.push_back(double(bp.x));
		out.push_back(double(bp.z));
		out.push_back(double(b.get(V_rx, Variant(0.0))));
		out.push_back(double(b.get(V_rz, Variant(0.0))));
	}
	return out;
}

double AllyPick::edge(const PackedFloat64Array &rows, const Vector3 &p) const {
	double best = INF_D;
	const int64_t n = rows.size() / 4;
	const double *r = n > 0 ? rows.ptr() : nullptr;
	for (int64_t i = 0; i < n; i++) {
		const double rx = r[i * 4 + 2], rz = r[i * 4 + 3];
		const Vector2 q(float((double(p.x) - r[i * 4]) / rx), float((double(p.z) - r[i * 4 + 1]) / rz));
		const double v = (double(q.length()) - 1.0) * (rx < rz ? rx : rz);
		best = best < v ? best : v; // (minf)
	}
	return best;
}

PackedFloat64Array AllyPick::scan(const PackedVector3Array &ap, const PackedByteArray &ak, const PackedInt32Array &ai, int64_t start, int64_t look,
		const Vector3 &pos, const PackedFloat64Array &f, const Dictionary &claims) const {
	PackedFloat64Array out;
	int64_t big = -1, small = -1, heavy = -1;
	double big_d = INF_D, small_d = INF_D, heavy_d = INF_D;
	double bs = INF_D, ss = INF_D, hs = INF_D, near2 = INF_D;
	const int64_t n = ap.size();
	if (n > 0 && f.size() >= 9 && ak.size() >= n && ai.size() >= n) {
		const double reach = f[0], dzk = f[1], fdx = f[3], fdy = f[4], fcos = f[5], t = f[8];
		const bool focus_on = f[2] != 0.0, one = f[6] != 0.0;
		const int64_t uid = int64_t(f[7]);
		const double r2 = reach * reach;
		const double ux = double(pos.x), uy = double(pos.y), uz = double(pos.z);
		const Vector3 *p_ap = ap.ptr();
		const uint8_t *p_ak = ak.ptr();
		const int32_t *p_ai = ai.ptr();
		const int64_t nk = int64_t(w_big.size());
		for (int64_t k = 0; k < look; k++) {
			int64_t i = start + k;
			if (i >= n) {
				i -= n;
			}
			const Vector3 p = p_ap[i];
			const double dx = double(p.x) - ux;
			const double dz = double(p.z) - uz;
			const double d2 = dx * dx + dz * dz;
			if (d2 < near2) {
				near2 = d2;
			}
			if (d2 > r2) {
				continue;
			}
			const double d = std::sqrt(d2);
			if (dzk > 0.0 && uy - double(p.y) > d * dzk) {
				continue;
			}
			if (focus_on && d > 1.0 && dx * fdx + dz * fdy < fcos * d) {
				continue; // (outside its focus)
			}
			const int64_t ki = p_ak[i] < nk ? p_ak[i] : nk - 1;
			const double sb = d / w_big[size_t(ki)];
			const double sm = d / w_small[size_t(ki)];
			if (sb < bs) {
				bs = sb;
				big = i;
				big_d = d;
			}
			if (ki >= 2 && sb < hs) {
				hs = sb;
				heavy = i;
				heavy_d = d;
			}
			if (sm < ss) {
				bool claimed = false;
				if (one && ki < 2) {
					// (_claim_other: another unit's live claim on this small one)
					const Variant e = claims.get(Variant(int64_t(p_ai[i])), Variant());
					if (e.get_type() != Variant::NIL) {
						const Array ea = e;
						claimed = ea.size() >= 2 && int64_t(ea[0]) != uid && t - double(ea[1]) < claim_t;
					}
				}
				if (!claimed) {
					ss = sm;
					small = i;
					small_d = d;
				}
			}
		}
	}
	out.push_back(double(big));
	out.push_back(big_d);
	out.push_back(double(small));
	out.push_back(small_d);
	out.push_back(double(heavy));
	out.push_back(heavy_d);
	out.push_back(near2);
	return out;
}

PackedInt32Array AllyPick::mass_counts(Object *swarm, int64_t n_blobs) const {
	PackedInt32Array out;
	out.resize(n_blobs);
	if (n_blobs <= 0) {
		return out;
	}
	int32_t *w = out.ptrw();
	for (int64_t i = 0; i < n_blobs; i++) {
		w[i] = 0;
	}
	if (swarm == nullptr) {
		return out;
	}
	int64_t n = INT64_MAX;
	const uint8_t *alive = buf<PackedByteArray, uint8_t>(swarm, S_alive, n);
	const uint8_t *det = buf<PackedByteArray, uint8_t>(swarm, S_det, n);
	const int32_t *bl = buf<PackedInt32Array, int32_t>(swarm, S_bl, n);
	if (n == INT64_MAX) {
		return out;
	}
	for (int64_t id = 0; id < n; id++) {
		if (alive[id] != 0 && det[id] == 0) {
			const int64_t b = bl[id];
			if (b >= 0 && b < n_blobs) {
				w[b]++;
			}
		}
	}
	return out;
}

Vector3 AllyPick::mass_near(const Array &creatures, int64_t start, int64_t step, const Vector3 &bp, const Vector3 &from, Object *swarm) const {
	Vector3 a(INF_F, INF_F, INF_F);
	if (swarm == nullptr || step < 1) {
		return a;
	}
	int64_t n = INT64_MAX;
	const uint8_t *alive = buf<PackedByteArray, uint8_t>(swarm, S_alive, n);
	const uint8_t *det = buf<PackedByteArray, uint8_t>(swarm, S_det, n);
	if (n == INT64_MAX) {
		return a;
	}
	PackedVector3Array offs; // (the store's own offsets, once "off" has left the record: slice 1c)
	bool offs_asked = false;
	double nd = INF_D;
	const int64_t nc = creatures.size();
	for (int64_t ci = start; ci < nc; ci += step) {
		const Dictionary cr = creatures[ci];
		const int64_t id = int64_t(cr.get(V_id, Variant(-1)));
		if (id < 0 || id >= n || alive[id] == 0 || det[id] != 0) {
			continue;
		}
		Vector3 off;
		const Variant ov = cr.get(V_off, Variant());
		if (ov.get_type() == Variant::VECTOR3) {
			off = ov;
		} else {
			if (!offs_asked) {
				offs_asked = true;
				const Variant all = swarm->get(S_off);
				if (all.get_type() == Variant::PACKED_VECTOR3_ARRAY) {
					offs = all;
				}
			}
			if (id >= offs.size()) {
				continue;
			}
			off = offs[id];
		}
		const double ax = double(bp.x) + double(off.x), az = double(bp.z) + double(off.z);
		const Vector2 q(float(ax - double(from.x)), float(az - double(from.z)));
		const double dd = double(q.length_squared());
		if (dd < nd) {
			nd = dd;
			a = Vector3(float(ax), 0.0f, float(az));
		}
	}
	return a;
}

// v: [the unit's place, the left rotary's line a, b (the right rotary keeps off it), its hull's forward on the ground].
// f: [range, own (the right rotary), its arc's cosine, the split's r squared, 1 with a line to keep off].
PackedFloat64Array AllyPick::mech_walk(const PackedVector3Array &ap, const PackedByteArray &ak, const PackedInt32Array &ai, int64_t start, int64_t look,
		const PackedVector3Array &v, const PackedFloat64Array &f, Object *swarm) const {
	PackedFloat64Array out;
	struct Cell {
		int64_t key, n, i;
		double d2;
		int64_t gcell;
	};
	std::vector<Cell> cells; // (in the order first seen: the GDScript Dictionary's own)
	std::unordered_map<int64_t, size_t> cell_at;
	std::unordered_map<int64_t, int64_t> groups;
	int64_t near_i = -1, crest_i = -1;
	double near_d2 = INF_D, crest_d2 = INF_D;
	const int64_t n = ap.size();
	const bool ok = n > 0 && v.size() >= 4 && f.size() >= 5 && ak.size() >= n && ai.size() >= n && swarm != nullptr;
	int64_t ny = INT64_MAX;
	const float *yaw = ok ? buf<PackedFloat32Array, float>(swarm, S_yaw, ny) : nullptr;
	const Vector3 *p_ap = ok ? ap.ptr() : nullptr;
	if (ok) {
		const Vector3 pos = v[0], oa = v[1], ob = v[2], afw = v[3];
		const double rng = f[0], acos_ = f[2], split2 = f[3];
		const bool own = f[1] != 0.0, avoid = f[4] != 0.0;
		const double r2 = rng * rng;
		const uint8_t *p_ak = ak.ptr();
		const int32_t *p_ai = ai.ptr();
		for (int64_t k = 0; k < look; k++) {
			int64_t i = start + k;
			if (i >= n) {
				i -= n;
			}
			const Vector3 p = p_ap[i];
			const double dx = double(p.x) - double(pos.x);
			const double dz = double(p.z) - double(pos.z);
			const double d2 = dx * dx + dz * dz;
			if (d2 > r2) {
				continue;
			}
			if (own) {
				if ((dx * double(afw.x) + dz * double(afw.z)) < acos_ * std::sqrt(d2)) {
					continue;
				}
				if (avoid) {
					// (_seg_d2: the squared distance to the left's line, on the ground)
					const Vector2 ab(float(double(ob.x) - double(oa.x)), float(double(ob.z) - double(oa.z)));
					const Vector2 pa(float(double(p.x) - double(oa.x)), float(double(p.z) - double(oa.z)));
					const double l2 = double(ab.length_squared());
					const double t = l2 > 0.01 ? clampd(double(pa.dot(ab)) / l2, 0.0, 1.0) : 0.0;
					if (double((pa - ab * float(t)).length_squared()) < split2) {
						continue;
					}
				}
			}
			const int64_t ki = p_ak[i];
			if (ki == 3) {
				const int64_t id = p_ai[i];
				if (id >= 0 && id < ny && frontal(yaw[id], (p - pos).normalized(), crest_cos)) {
					if (d2 < crest_d2) {
						crest_d2 = d2;
						crest_i = i;
					}
					continue; // (the crest: anything else first)
				}
			}
			if (d2 < near_d2) {
				near_d2 = d2;
				near_i = i;
			}
			const int64_t cell = int64_t(std::floor(double(p.x) / mech_cell)) * 65536 + int64_t(std::floor(double(p.z) / mech_cell));
			const int64_t gcell = int64_t(std::floor(double(p.x) / group_cell)) * 65536 + int64_t(std::floor(double(p.z) / group_cell));
			groups[gcell] += 1;
			auto it = cell_at.find(cell);
			if (it == cell_at.end()) {
				cell_at[cell] = cells.size();
				cells.push_back(Cell{ cell, 1, i, d2, gcell });
			} else {
				Cell &e = cells[it->second];
				e.n += 1;
				if (d2 < e.d2) {
					e.i = i;
					e.d2 = d2;
				}
			}
		}
	}
	bool crest_only = false;
	if (cells.empty() && crest_i >= 0) {
		// (only Destroyer-class crests in reach: fire anyway, never sit idle)
		const Vector3 cp = p_ap[crest_i];
		const int64_t ccell = int64_t(std::floor(double(cp.x) / mech_cell)) * 65536 + int64_t(std::floor(double(cp.z) / mech_cell));
		cell_at[ccell] = 0;
		cells.push_back(Cell{ ccell, 1, crest_i, crest_d2, 0 });
		groups.clear();
		groups[0] = 1;
		near_i = crest_i;
		near_d2 = crest_d2;
		crest_only = true;
	}
	if (cells.empty()) {
		out.push_back(-1.0);
		return out;
	}
	const Cell *best = nullptr;
	double bs = -1.0;
	for (const Cell &c : cells) {
		const double m = std::sqrt(c.d2);
		const double sc = double(groups[c.gcell]) + double(c.n) * 0.1 + 0.05 * 40.0 / (m > 40.0 ? m : 40.0);
		if (sc > bs) {
			bs = sc;
			best = &c;
		}
	}
	if (best == nullptr) {
		out.push_back(-1.0);
		return out;
	}
	int64_t near_n = 0;
	if (near_i >= 0) {
		const Vector3 np = p_ap[near_i];
		const int64_t ncell = int64_t(std::floor(double(np.x) / mech_cell)) * 65536 + int64_t(std::floor(double(np.z) / mech_cell));
		auto it = cell_at.find(ncell);
		near_n = it != cell_at.end() ? cells[it->second].n : 0;
	}
	out.push_back(double(best->i));
	out.push_back(double(groups[best->gcell]));
	out.push_back(double(best->n));
	out.push_back(best->d2);
	out.push_back(double(near_i));
	out.push_back(near_d2);
	out.push_back(double(near_n));
	out.push_back(double(crest_i));
	out.push_back(crest_d2);
	out.push_back(crest_only ? 1.0 : 0.0);
	return out;
}
