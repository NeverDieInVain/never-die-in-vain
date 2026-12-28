// TracerCore: Weapons._move_tracers' per-round pass (tracer_core.h; scripts/weapons.gd _tracer_step / _move_tracers_nx).
#include "tracer_core.h"
#include "swarm_core.h"

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/basis.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/vector2i.hpp>

#include <algorithm>
#include <chrono>
#include <cmath>

using namespace godot;

namespace {

// (a "might": a value within this of the limit it's tested against is handed to the GDScript, whatever side it's on)
constexpr double BAND = 1e-3;

inline int64_t now_ns() {
	return std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
}
// (--tracer-stats) a block's time moved from the rest of fly() (p[4]) to its own part (p[k]), however the block is left
struct ProfLap {
	int64_t *p;
	int k;
	int64_t q;
	ProfLap(int64_t *p_p, int p_k, bool on) :
			p(p_p), k(p_k), q(on ? now_ns() : 0) {}
	~ProfLap() {
		if (q) {
			const int64_t d = now_ns() - q;
			p[k] += d;
			p[4] -= d;
		}
	}
};
inline int64_t ffloor(double x) { return int64_t(std::floor(x)); }
inline double mind(double a, double b) { return a < b ? a : b; } // (Godot's MIN / minf)
inline double maxd(double a, double b) { return a > b ? a : b; } // (MAX / maxf)
inline double clampd(double v, double lo, double hi) { return v > lo ? (v < hi ? v : hi) : lo; } // (NaN -> lo: a NaN from the wire must never become an array index) // (CLAMP / clampf)
inline double lerpd(double a, double b, double t) { return a + (b - a) * t; } // (Math::lerp)
// Math::smoothstep (core/math/math_funcs.h, 4.7.2), for from != to
inline double smooth(double from, double to, double s) {
	double x = clampd((s - from) / (to - from), 0.0, 1.0);
	return x * x * (3.0 - 2.0 * x);
}
inline double esin(double x) { return UtilityFunctions::sin(x); } // (the engine's sin, as GDScript's)

// Geometry3D::get_closest_point_to_segment (4.7.2)
inline Vector3 closest_on_seg(const Vector3 &p_point, const Vector3 &a, const Vector3 &b) {
	Vector3 p = p_point - a;
	Vector3 n = b - a;
	real_t l2 = n.length_squared();
	if (l2 < 1e-20f) {
		return a;
	}
	real_t d = n.dot(p) / l2;
	if (d <= 0.0f) {
		return a;
	} else if (d >= 1.0f) {
		return b;
	}
	return a + n * d;
}

} // namespace

void TracerCore::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bind", "params"), &TracerCore::bind);
	ClassDB::bind_method(D_METHOD("begin", "tracers", "dt", "ctx", "sk_c", "sk_r", "sk_frame", "ft_tried"), &TracerCore::begin);
	ClassDB::bind_method(D_METHOD("resume", "i", "gone", "sk_c", "sk_r", "sk_frame", "ft_tried"), &TracerCore::resume);
	ClassDB::bind_method(D_METHOD("take_cause"), &TracerCore::take_cause);
	ClassDB::bind_method(D_METHOD("take_hand"), &TracerCore::take_hand);
	ClassDB::bind_method(D_METHOD("take_tree_calls"), &TracerCore::take_tree_calls);
	ClassDB::bind_method(D_METHOD("invalidate"), &TracerCore::invalidate);
	ClassDB::bind_method(D_METHOD("par_begin", "tracers", "dt", "ctx"), &TracerCore::par_begin);
	ClassDB::bind_method(D_METHOD("par_predict", "i", "sk_c", "sk_r", "sk_frame", "ft_tried"), &TracerCore::par_predict);
	ClassDB::bind_method(D_METHOD("par_check", "i", "gone", "quiet", "cause", "streak", "tree_calls"), &TracerCore::par_check);
	ClassDB::bind_method(D_METHOD("par_counts"), &TracerCore::par_counts);
	ClassDB::bind_method(D_METHOD("par_first"), &TracerCore::par_first);
	ClassDB::bind_method(D_METHOD("stats"), &TracerCore::stats);
}

bool TracerCore::bind(const Dictionary &p) {
	auto f = [&](const char *k, double &out) {
		if (p.has(String(k))) {
			out = double(p[String(k)]);
		}
	};
	auto i = [&](const char *k, int64_t &out) {
		if (p.has(String(k))) {
			out = int64_t(p[String(k)]);
		}
	};
	f("CLINGER_LEAD", CLINGER_LEAD);
	f("COSMETIC_TRACE_R", COS_R);
	f("AP_PASS_R", AP_PASS_R);
	f("AP_R", AP_R);
	f("TALL_H", TALL_H);
	f("MASS_H", MASS_H);
	f("MASS_GRID", MASS_GRID);
	f("TALLEST", TALLEST);
	f("TREE_BUBBLE2", TREE_BUBBLE2);
	f("TREE_TOP", TREE_TOP);
	f("TREE_CELL", TREE_CELL);
	f("SUB", SUB);
	i("SUB_N", SUB_N);
	f("MC_GRID", MC_GRID);
	f("EXPOSURE", EXPOSURE);
	f("SHELL_EXPOSURE", SHELL_EXPOSURE);
	f("SLUG_EXPOSURE", SLUG_EXPOSURE);
	f("FADE_IN", FADE_IN);
	f("FADE_OUT", FADE_OUT);
	i("CAUSE_RIFLE", CAUSE_RIFLE);
	i("CAUSE_AP", CAUSE_AP);
	i("CAUSE_BLAST", CAUSE_BLAST);
	i("T_N", T_N);
	f("T_HALF", T_HALF);
	f("T_CELL", T_CELL);
	f("MASS_R", MASS_R);
	f("MASS_CELL", MASS_CELL);
	if (p.has(String("PROF"))) {
		prof = bool(p[String("PROF")]);
	}
	if (p.has(String("MASS_EXACT"))) {
		mass_exact = bool(p[String("MASS_EXACT")]);
	}
	if (p.has(String("MASS_KINDS"))) {
		mass_kinds = p[String("MASS_KINDS")];
	} else {
		mass_exact = false;
	}
	K_mxe = String("mxe");
	K_mx = String("mx");
	K_id = String("id");
	kind_of[0] = String("tank"); // (Swarm.KIND_OF: the kinds' names by _ki)
	kind_of[1] = String("warrior");
	kind_of[2] = String("grappler");
	kind_of[3] = String("destroyer");
	kind_of[4] = String("laser");
	K_slot = String("slot");
	K_pool = String("pool");
	K_pos = String("pos");
	K_start = String("start");
	K_vel = String("vel");
	K_life = String("life");
	K_age = String("age");
	K_dmg = String("dmg");
	K_splash = String("splash");
	K_mine = String("mine");
	K_heavy = String("heavy");
	K_pen = String("pen");
	K_s0 = String("s0");
	K_s1 = String("s1");
	K_passed = String("passed");
	K_paint = String("paint");
	K_slug = String("slug");
	K_sc = String("sc");
	K_cal = String("cal");
	K_tl = String("tl");
	bound = true;
	return true;
}

// One round's record, as _tracer_step reads it.
bool TracerCore::read(R &r, const Dictionary &d) const {
	r.d = d;
	r.slot = int64_t(d[K_slot]);
	const Variant &pool = d[K_pool];
	r.pool = pool == pool_r ? 0 : (pool == pool_s ? 1 : -1);
	r.pos = d[K_pos];
	r.start = d[K_start];
	r.vel = d[K_vel];
	r.life = double(d[K_life]);
	r.age = double(d[K_age]);
	r.dmg = double(d[K_dmg]);
	r.splash = double(d[K_splash]);
	r.mine = bool(d[K_mine]);
	r.heavy = bool(d[K_heavy]);
	r.pen = double(d[K_pen]);
	r.s0 = int64_t(d[K_s0]);
	r.s1 = int64_t(d[K_s1]);
	r.passed = bool(d[K_passed]);
	r.paint = bool(d[K_paint]);
	r.slug = bool(d[K_slug]);
	r.sc = double(d[K_sc]);
	r.cal = double(d.get(K_cal, 2.4));
	r.tl = double(d.get(K_tl, 1.0));
	return true;
}

bool TracerCore::set_ctx(const Dictionary &c) {
	Object *co = c["core"];
	core = Object::cast_to<SwarmCore>(co);
	swarm = c["swarm"];
	if (core == nullptr || swarm == nullptr) {
		return false;
	}
	has_player = c["player"];
	pp = c["pp"];
	view_vel = c["view_vel"];
	tracer_w = c["tracer_w"];
	Object *mr = c["mm_r"];
	Object *ms = c["mm_s"];
	mm_r = Object::cast_to<MultiMesh>(mr);
	mm_s = Object::cast_to<MultiMesh>(ms);
	if (mm_r == nullptr || mm_s == nullptr) {
		return false;
	}
	pool_r = c.get("pool_r", Variant());
	pool_s = c["pool_s"];
	clingers = c["clingers"];
	paint_live = c["paint"];
	has_props = c["props"];
	bld = c["bld"];
	broken = c["broken"];
	sub = c["sub"];
	solids = c["solids"];
	p_yaw = c.get("p_yaw", PackedFloat32Array());
	p_hx = c.get("p_hx", PackedFloat32Array());
	p_hz = c.get("p_hz", PackedFloat32Array());
	mc_on = c["mc"];
	mc_due = c["mc_due"];
	mc_grid = c["mc_grid"];
	mc_pk = c.get("mc_pk", Dictionary());
	fort_n = c["fort_n"];
	pf = c["pf"];
	pfr = c["pfr"];
	hl_c = c["hl_c"];
	hl_r = c["hl_r"];
	Object *ter = c["terrain"];
	terrain = ter;
	if (ter == nullptr) {
		return false;
	}
	t_heights = ter->get("heights");
	t_flat = ter->get("flat");
	t_farm = ter->get("farm");
	road_a1 = ter->get("road_a1");
	road_p1 = ter->get("road_p1");
	road_a2 = ter->get("road_a2");
	road_p2 = ter->get("road_p2");
	road_ph = ter->get("road_ph");
	road_x0 = ter->get("road_x0");
	relief_on = ter->get("relief_on");
	micro_step = ter->get("micro_step");
	micro_z0 = ter->get("micro_z0");
	micro_z1 = ter->get("micro_z1");
	if (t_heights.size() < T_N * T_N) {
		return false;
	}
	mgrid = swarm->get("_mgrid");
	fetch_alive();
	mgrid_f = swarm->get("_mgrid_f");
	mrect = swarm->get("_mrect");
	blobs = swarm->get("blobs");
	return true;
}

// The mirror against the Array: the rounds spawned since (the tail) read; anything else changed under it: all read.
void TracerCore::sync() {
	int64_t n = tracers.size();
	int64_t m = int64_t(rs.size());
	bool ok = valid && m <= n;
	if (ok && m > 0) {
		ok = UtilityFunctions::is_same(Variant(rs[m - 1].d), tracers[m - 1]) && UtilityFunctions::is_same(Variant(rs[0].d), tracers[0]);
	}
	if (!ok) {
		rs.clear();
		m = 0;
	}
	rs.resize(n);
	for (int64_t i = m; i < n; i++) {
		read(rs[i], tracers[i]);
	}
	valid = true;
}

void TracerCore::set_fort(const PackedVector3Array &c, const PackedFloat32Array &r, int64_t frame, bool tried) {
	sk_c = c;
	sk_r = r;
	sk_frame = frame;
	ft_tried = tried;
}

void TracerCore::invalidate() {
	if (valid) {
		// (the GDScript loop takes over: every round's Dictionary as it would have it)
		for (R &r : rs) {
			r.d[K_pos] = r.pos;
			r.d[K_vel] = r.vel;
			r.d[K_life] = r.life;
			r.d[K_age] = r.age;
		}
	}
	valid = false;
	rs.clear();
	tracers = Array();
}

int64_t TracerCore::take_tree_calls() {
	int64_t n = n_tree;
	n_tree = 0;
	return n;
}

int64_t TracerCore::take_cause() {
	int64_t c = pending_cause;
	pending_cause = -1;
	return c;
}

Array TracerCore::take_hand() {
	Array a;
	if (hand_why < 0) {
		return a;
	}
	a.push_back(hand_why);
	a.push_back(hand.np);
	a.push_back(hand.v);
	a.push_back(hand.life);
	a.push_back(hand.age);
	a.push_back(hand.gh);
	hand_why = -1;
	return a;
}

int64_t TracerCore::begin(const Array &p_tracers, double p_dt, const Dictionary &p_ctx, const PackedVector3Array &p_sk_c,
		const PackedFloat32Array &p_sk_r, int64_t p_sk_frame, bool p_ft_tried) {
	pending_cause = -1;
	tracers = p_tracers;
	dt = p_dt;
	const int64_t q0 = prof ? now_ns() : 0;
	if (!bound || !set_ctx(p_ctx)) {
		valid = false;
		rs.clear();
		return p_tracers.size() - 1; // (never: _trn_mode checked; every round to the GDScript, one at a time)
	}
	set_fort(p_sk_c, p_sk_r, p_sk_frame, p_ft_tried);
	sync();
	if (prof) {
		pns[0] += now_ns() - q0;
	}
	return run(int64_t(rs.size()) - 1);
}

int64_t TracerCore::resume(int64_t p_i, bool p_gone, const PackedVector3Array &p_sk_c, const PackedFloat32Array &p_sk_r,
		int64_t p_sk_frame, bool p_ft_tried) {
	if (!valid || p_i < 0 || p_i >= int64_t(rs.size())) {
		valid = false;
		return p_i - 1; // (never: the rest one at a time)
	}
	if (p_gone) {
		rs.erase(rs.begin() + p_i);
	} else {
		read(rs[p_i], tracers[p_i]);
	}
	set_fort(p_sk_c, p_sk_r, p_sk_frame, p_ft_tried);
	// (what _tracer_step may have rebuilt: the mass's coarse grid)
	mgrid = swarm->get("_mgrid");
	fetch_alive();
	mgrid_f = swarm->get("_mgrid_f");
	mrect = swarm->get("_mrect");
	return run(p_i - 1);
}

int64_t TracerCore::run(int64_t from) {
	Step s;
	for (int64_t i = from; i >= 0; i--) {
		R &r = rs[i];
		const int64_t q0 = prof ? now_ns() : 0;
		const bool flew = fly(r, s);
		const int64_t q1 = prof ? now_ns() : 0;
		pns[4] += q1 - q0;
		if (flew) {
			commit(r, s);
			n_flown += 1;
			if (prof) {
				pns[5] += now_ns() - q1;
			}
			continue;
		}
		whys[last_why] += 1;
		hand = s;
		hand_why = last_why;
		// (to the GDScript: its Dictionary as the loop would have it)
		Dictionary d = r.d;
		d[K_pos] = r.pos;
		d[K_vel] = r.vel;
		d[K_life] = r.life;
		d[K_age] = r.age;
		return i;
	}
	return -1;
}

void TracerCore::commit(R &r, const Step &s) {
	r.pos = s.np;
	r.vel = s.v;
	r.life = s.life;
	r.age = s.age;
	pending_cause = s.cause;
	n_tree += s.tree;
	if (r.slot >= 0) {
		MultiMesh *mm = r.pool == 1 ? mm_s : mm_r;
		mm->set_instance_transform(r.slot, streak(r, s));
	}
}

// _place_streak(mm, slot, np, v, age, life, sc, heavy, ap and not _small_slug(t))
Transform3D TracerCore::streak(const R &r, const Step &s) const {
	const bool shell = r.heavy;
	const bool slug = r.pen > 0.0 && !(r.cal < 2.0);
	const double age = s.age;
	const double life = s.life;
	const double sc = r.sc;
	// (* tl: _place_streak's last argument, a round's "tl" (the A-10's drawn long, 2026-11-07): left out here, the native
	// pass drew every A-10 round it flew short; --tracer-parity found it 2026-11-08)
	Vector3 tail = (view_vel - s.v) * real_t(mind(age, slug ? SLUG_EXPOSURE : (shell ? SHELL_EXPOSURE : EXPOSURE))) * real_t(r.tl);
	double k = sc * (slug ? 2.6 : (shell ? 1.8 : 1.15));
	if (age < FADE_IN && !slug) {
		k *= 0.3 + 0.7 * age / FADE_IN;
	}
	if (life < FADE_OUT) {
		k *= maxd(life, 0.0) / FADE_OUT;
	}
	double w = (shell ? 2.0 : 1.35) * sc * tracer_w;
	return Transform3D(Basis(Vector3(real_t(w), 0, 0), Vector3(0, real_t(maxd(k, 0.003)), 0), tail), s.np);
}

// One round of _tracer_step, as far as it only flies. False: anything more (or might be): the GDScript's.
bool TracerCore::fly(const R &r, Step &s) {
	if (r.pool < 0 || (r.paint && paint_live)) {
		return why(0);
	}
	const Vector3 p = r.pos;
	Vector3 v = r.vel;
	v.y = real_t(double(v.y) - 9.8 * dt);
	const Vector3 np = p + v * real_t(dt);
	s.np = np;
	s.v = v;
	s.life = r.life - dt;
	s.age = r.age + dt;
	s.tree = 0;
	s.gh = 0.0;
	// _shoot_clinger(p, np + v.normalized() * CLINGER_LEAD): within 3.5 m of a clinger
	if (r.mine) {
		int64_t nc = clingers.size();
		if (nc > 0) {
			const Vector3 b = np + v.normalized() * real_t(CLINGER_LEAD);
			const Vector3 ab = b - p;
			const double l2 = maxd(double(ab.length_squared()), 0.001);
			for (int64_t k = 0; k < nc; k++) {
				Array e = clingers[k];
				if (e.size() < 2) {
					return why(1);
				}
				Vector3 pt = e[1];
				double t = clampd(double((pt - p).dot(ab)) / l2, 0.0, 1.0);
				Vector3 q = p + ab * real_t(t);
				if (double(q.distance_to(pt)) < 3.5 + 0.05) {
					return why(1);
				}
			}
		}
	}
	// cosmetic: another machine's harmless round more than COSMETIC_TRACE_R off (flat)
	bool cosmetic = false;
	if (!r.mine && r.dmg <= 0.0 && has_player) {
		const real_t cx = real_t(double(np.x) - double(pp.x));
		const real_t cz = real_t(double(np.z) - double(pp.z));
		const double l2 = double(cx * cx + cz * cz);
		const double r2 = COS_R * COS_R;
		if (std::fabs(l2 - r2) < BAND * r2) {
			return why(2);
		}
		cosmetic = l2 > r2;
	}
	const bool ap = r.pen > 0.0;
	s.cause = r.splash > 0.0 ? CAUSE_BLAST : (ap ? CAUSE_AP : CAUSE_RIFLE);
	// _slug_passing: another machine's slug cracking past the pilot
	if (ap && !r.passed && has_player) {
		const Vector3 head = pp + Vector3(0, 12, 0);
		const Vector3 seg = np - p;
		const double k = clampd(double((head - p).dot(seg)) / maxd(double(seg.length_squared()), 0.001), 0.0, 1.0);
		const double d = double((p + seg * real_t(k)).distance_to(head));
		if (!(d > AP_PASS_R + 0.05 || double(r.start.distance_to(head)) < 45.0 - 0.05)) {
			return why(3);
		}
	}
	const double gh = height(double(np.x), double(np.z));
	s.gh = gh;
	const double py = double(p.y), ny = double(np.y);
	if (!cosmetic) {
		const double rr = ap ? AP_R : (r.heavy ? 1.2 : 0.6);
		const int64_t s0 = ap ? r.s0 : -2;
		const int64_t s1 = ap ? r.s1 : -2;
		// Swarm.trace (its GDScript head: the segment, its length, its direction; nothing under a millimetre)
		const Vector3 seg = np - p;
		const real_t len = seg.length();
		const bool has_len = double(len) >= 0.001;
		Vector3 dir;
		if (has_len) {
			dir = seg / len;
			ProfLap lap(pns, 1, prof);
			Dictionary hit = core->trace(p, np, dir, double(len), rr, s0, s1);
			if (!hit.is_empty()) {
				return why(4);
			}
		}
		// trace_mass: a damaging round low enough to meet a tall one still in its mass
		if (r.dmg > 0.0) {
			const double m = mind(py, ny) - (gh + TALL_H);
			if (m < BAND) {
				if (m > -BAND) {
					return why(5);
				}
				ProfLap lap(pns, 2, prof);
				if (has_len) {
					if (pfr - mgrid_f >= 30 || pfr < mgrid_f) {
						return why(6); // (_mass_cands rebuilds the coarse grid: the GDScript's)
					}
					// _mass_cands(a, b)
					Vector2i k0(int32_t(ffloor(double(p.x) / MASS_GRID)), int32_t(ffloor(double(p.z) / MASS_GRID)));
					Vector2i k1(int32_t(ffloor(double(np.x) / MASS_GRID)), int32_t(ffloor(double(np.z) / MASS_GRID)));
					Variant cands = mgrid.get(k0, Variant());
					if (k1 != k0) {
						Variant c1 = mgrid.get(k1, Variant());
						if (c1.get_type() != Variant::NIL) {
							if (cands.get_type() == Variant::NIL) {
								cands = c1;
							} else {
								Array dup = Array(cands).duplicate();
								Array a1 = c1;
								for (int64_t q = 0; q < a1.size(); q++) {
									if (!dup.has(a1[q])) {
										dup.append(a1[q]);
									}
								}
								cands = dup;
							}
						}
					}
					if (cands.get_type() != Variant::NIL) {
						Dictionary hit = core->trace_mass(p, np, dir, double(len), rr, s0, s1, Array(cands));
						if (!hit.is_empty()) {
							return why(7);
						}
					}
				}
			}
		}
		// buildings: low rounds, a cell with a standing one in it
		if (has_props) {
			const double m = ny - (gh + TALLEST);
			if (m < BAND) {
				ProfLap lap(pns, 3, prof);
				if (bld_any(p, np)) {
					return why(8);
				}
			}
		}
	}
	// trees: a damaging round low and within the player's bubble
	// (Props.trace_tree: called when near and low; it finds nothing (its cells' quick rejects): counted (tree_calls), flown)
	if (has_props && r.dmg > 0.0 && has_player) {
		const double tdx = double(np.x) - double(pp.x);
		const double tdz = double(np.z) - double(pp.z);
		const double d2 = tdx * tdx + tdz * tdz;
		const bool near = d2 < TREE_BUBBLE2;
		const bool low = ny < gh + TREE_TOP;
		const bool near_b = d2 < TREE_BUBBLE2 * (1.0 + BAND);
		const bool low_b = ny < gh + TREE_TOP + BAND;
		if (near && low) {
			if (tree_might(p, np)) {
				return why(9);
			}
			s.tree = 1;
		} else if (near_b && low_b) {
			return why(9); // (on the limit)
		}
	}
	if (!cosmetic) {
		// Fort-class: trace_all's world-space skip (its cache this physics frame, else the GDScript builds it)
		if (fort_n > 0) {
			if (!ft_tried || sk_frame != pf || sk_c.size() != fort_n || sk_r.size() != fort_n) {
				return why(10);
			}
			const Vector3 *c = sk_c.ptr();
			const float *rad = sk_r.ptr();
			for (int64_t k = 0; k < fort_n; k++) {
				if (rad[k] < 0.0f) {
					continue;
				}
				if (double(closest_on_seg(c[k], p, np).distance_to(c[k])) <= double(rad[k]) + 0.05) {
					return why(11);
				}
			}
		}
		// Heavy Laser-class: their quick-reject spheres (world space, Weapons._trn_ctx)
		const int64_t nh = hl_c.size();
		if (nh > 0) {
			const Vector3 *c = hl_c.ptr();
			const float *rad = hl_r.ptr();
			for (int64_t k = 0; k < nh && k < hl_r.size(); k++) {
				if (double(closest_on_seg(c[k], p, np).distance_to(c[k])) <= double(rad[k]) + 0.05) {
					return why(12);
				}
			}
		}
	}
	// the army (Misconduct.trace_round): my damaging round low over the ground, an occupied cell round it
	if (mc_on && r.mine && r.dmg > 0.0) {
		const double m = mind(py, ny) - (gh + 30.0);
		if (!(m > BAND)) {
			if (mc_due) {
				return why(13); // (its grid rebuilt on the way: the GDScript's)
			}
			const int64_t cx = ffloor(double(np.x) / MC_GRID);
			const int64_t cz = ffloor(double(np.z) / MC_GRID);
			for (int64_t dz = -1; dz < 2; dz++) {
				for (int64_t dx = -1; dx < 2; dx++) {
					const Vector2i cell(int32_t(cx + dx), int32_t(cz + dz));
					Variant lv = mc_grid.get(cell, Variant());
					if (lv.get_type() == Variant::ARRAY && !Array(lv).is_empty()) {
						// (Misconduct._grid_pk: each unit's cylinder grown by what it can move before the grid's rebuilt: a
						// round missing all of them misses trace_round too. None for the cell: handed over, as before)
						Variant pv = mc_pk.get(cell, Variant());
						if (pv.get_type() != Variant::PACKED_FLOAT32_ARRAY) {
							return why(14);
						}
						const PackedFloat32Array pk = pv;
						const float *u = pk.ptr();
						const int64_t nu = pk.size() / 4;
						const double sx = double(np.x) - double(p.x);
						const double sz = double(np.z) - double(p.z);
						const double sl2 = std::max(sx * sx + sz * sz, 0.0001);
						for (int64_t k = 0; k < nu; k++) {
							const double ux = u[k * 4], uz = u[k * 4 + 1], ur = u[k * 4 + 2], ut = u[k * 4 + 3];
							const double t = std::clamp(((ux - double(p.x)) * sx + (uz - double(p.z)) * sz) / sl2, 0.0, 1.0);
							const double qx = double(p.x) + sx * t - ux;
							const double qz = double(p.z) + sz * t - uz;
							const double qy = double(p.y) + (double(np.y) - double(p.y)) * t;
							if (qx * qx + qz * qz < ur * ur && qy < ut) {
								return why(14);
							}
						}
					}
				}
			}
		}
	}
	// the formation's mass where it comes down (mass_strike), the ground, the end of its life
	if (r.dmg > 0.0 && ny - (gh + MASS_H) < BAND && mass_might(r, np, gh)) {
		return why(15);
	}
	if (ny - gh < BAND || s.life <= 0.0) {
		return why(16);
	}
	return true;
}

// Swarm.mass_strike(Vector3(np.x, maxf(np.y, gh + 0.5), np.z), ...)'s head: its coarse grid due a rebuild, or a formation
// whose footprint (_mrect) the point is in (or within the band of): it might strike. Else it returns 0 having done nothing.
bool TracerCore::mass_might(const R &r, const Vector3 &np, double gh) const {
	if (pfr - mgrid_f >= 30 || pfr < mgrid_f) {
		return true;
	}
	const double ax = double(np.x), az = double(np.z); // (at.x / at.z: np's own floats)
	const double up = double(float(maxd(double(np.y), gh + 0.5))) - gh; // (at.y - gh: at's y a float)
	Variant cv = mgrid.get(Vector2i(int32_t(ffloor(ax / MASS_GRID)), int32_t(ffloor(az / MASS_GRID))), Variant());
	if (cv.get_type() == Variant::NIL) {
		return false;
	}
	Array cands = cv;
	const float *mr = mrect.ptr();
	const int64_t mrn = mrect.size();
	for (int64_t q = 0; q < cands.size(); q++) {
		int64_t o = int64_t(cands[q]) * 4;
		if (o < 0 || o + 3 >= mrn) {
			return true;
		}
		if (!(ax < double(mr[o]) - BAND || ax > double(mr[o + 1]) + BAND || az < double(mr[o + 2]) - BAND || az > double(mr[o + 3]) + BAND)) {
			if (!mass_exact) {
				return true;
			}
			const int64_t bi = int64_t(cands[q]);
			if (bi < 0 || bi >= blobs.size()) {
				return true;
			}
			Dictionary b = blobs[bi];
			if (!b.has(K_mxe)) {
				return true; // (its index not built yet: _mass_index builds it, the GDScript's)
			}
			Vector3 bp = b[K_pos];
			Vector2 e = b[K_mxe];
			const double lx = ax - double(bp.x);
			const double lz = az - double(bp.z);
			const double reach = maxd(r.splash, MASS_R + 6.0);
			if (std::fabs(lx) > double(e.x) + reach + BAND || std::fabs(lz) > double(e.y) + reach + BAND) {
				continue; // (past its extent: mass_strike skips it)
			}
			if (mass_cells_might(b, lx, lz, up, r.splash)) {
				return true;
			}
		}
	}
	return false;
}

void TracerCore::fetch_alive() {
	PackedByteArray a = swarm->get("_alive");
	PackedByteArray d = swarm->get("_det");
	PackedByteArray k = swarm->get("_ki");
	PackedVector3Array o = swarm->get("_off");
	alv_n = a.size() < d.size() ? a.size() : d.size();
	alv_n = alv_n < k.size() ? alv_n : k.size();
	alv_n = alv_n < o.size() ? alv_n : o.size();
	alv = alv_n > 0 ? a.ptr() : nullptr;
	dtc = alv_n > 0 ? d.ptr() : nullptr;
	kis = alv_n > 0 ? k.ptr() : nullptr;
	ofs = alv_n > 0 ? o.ptr() : nullptr;
}

bool TracerCore::mass_cells_might(const Dictionary &b, double lx, double lz, double up, double splash) const {
	Variant ixv = b.get(K_mx, Variant());
	if (ixv.get_type() != Variant::DICTIONARY) {
		return true;
	}
	Dictionary ix = ixv;
	const bool burst = splash > 0.0;
	const double w = burst ? splash : MASS_R + 6.0; // (_mass_burst's r; _mass_round's MASS_R + 6)
	const int64_t x0 = ffloor((lx - w - BAND) / MASS_CELL), x1 = ffloor((lx + w + BAND) / MASS_CELL);
	const int64_t z0 = ffloor((lz - w - BAND) / MASS_CELL), z1 = ffloor((lz + w + BAND) / MASS_CELL);
	for (int64_t gx = x0; gx <= x1; gx++) {
		for (int64_t gz = z0; gz <= z1; gz++) {
			Variant av = ix.get(Vector2i(int32_t(gx), int32_t(gz)), Variant());
			if (av.get_type() == Variant::NIL) {
				continue;
			}
			if (av.get_type() != Variant::ARRAY) {
				return true;
			}
			Array a = av;
			for (int64_t k = 0; k < a.size(); k++) {
				Variant cv = a[k];
				if (cv.get_type() != Variant::DICTIONARY) {
					return true;
				}
				Dictionary c = cv;
				const int64_t cid = int64_t(c[K_id]);
				if (cid < 0 || cid >= alv_n || alv[cid] == 0 || dtc[cid] != 0) { // (THE BETA STORE: Swarm._alive)
					continue;
				}
				Vector3 off = ofs[cid];
				const double dx = double(off.x) - lx, dz = double(off.z) - lz;
				const double d2 = dx * dx + dz * dz;
				if (burst) {
					const double rb = splash + BAND;
					if (d2 < rb * rb) {
						return true;
					}
					continue;
				}
				Variant hr = mass_kinds.get(kis[cid] < 5 ? kind_of[kis[cid]] : Variant(), Variant());
				if (hr.get_type() != Variant::VECTOR2) {
					return true; // (a kind it doesn't know: the GDScript's)
				}
				Vector2 v = hr;
				if (up > double(v.x) + 0.5 + BAND) {
					continue; // (passing over it)
				}
				const double rr = MASS_R + double(v.y) * 0.5 + BAND;
				if (d2 < rr * rr) {
					return true;
				}
			}
		}
	}
	return false;
}

// Props.trace_tree's walk (its 100 m cells, their SUB_N x SUB_N sub-cells' tops, each tree's flat quick reject), widened:
// a cell not indexed yet (_sub_of would build it), or a standing tree the reject doesn't rule out: it might hit one.
bool TracerCore::tree_might(const Vector3 &a, const Vector3 &b) const {
	const double lo_x = mind(a.x, b.x), hi_x = maxd(a.x, b.x);
	const double lo_z = mind(a.z, b.z), hi_z = maxd(a.z, b.z);
	const double ymin = mind(a.y, b.y);
	const double dx = double(b.x) - double(a.x);
	const double dz = double(b.z) - double(a.z);
	const double l2 = maxd(dx * dx + dz * dz, 1e-6);
	const uint8_t *br = broken.ptr();
	const int64_t bn = broken.size();
	const int64_t ns = solids.size();
	for (int64_t cz = ffloor(lo_z / TREE_CELL); cz <= ffloor(hi_z / TREE_CELL); cz++) {
		for (int64_t cx = ffloor(lo_x / TREE_CELL); cx <= ffloor(hi_x / TREE_CELL); cx++) {
			Variant sv = sub.get(Vector2i(int32_t(cx), int32_t(cz)), Variant());
			if (sv.get_type() != Variant::ARRAY) {
				return true;
			}
			Array s = sv;
			if (s.size() < 2) {
				return true;
			}
			PackedFloat32Array tops = s[1];
			if (tops.is_empty()) {
				continue;
			}
			Array lists = s[0];
			if (tops.size() < SUB_N * SUB_N || lists.size() < SUB_N * SUB_N) {
				return true;
			}
			const double ox = double(cx) * TREE_CELL;
			const double oz = double(cz) * TREE_CELL;
			const int64_t sx0 = int64_t(clampd(double(ffloor((lo_x - ox) / SUB) - 1), 0.0, double(SUB_N - 1)));
			const int64_t sx1 = int64_t(clampd(double(ffloor((hi_x - ox) / SUB) + 1), 0.0, double(SUB_N - 1)));
			const int64_t sz0 = int64_t(clampd(double(ffloor((lo_z - oz) / SUB) - 1), 0.0, double(SUB_N - 1)));
			const int64_t sz1 = int64_t(clampd(double(ffloor((hi_z - oz) / SUB) + 1), 0.0, double(SUB_N - 1)));
			const float *tp = tops.ptr();
			for (int64_t sz = sz0; sz <= sz1; sz++) {
				for (int64_t sx = sx0; sx <= sx1; sx++) {
					const int64_t i = sz * SUB_N + sx;
					if (ymin > double(tp[i]) + BAND) {
						continue;
					}
					Array list = lists[i];
					for (int64_t q = 0; q < list.size(); q++) {
						int64_t id = list[q];
						if (id < 0 || id >= bn || id >= ns) {
							return true;
						}
						if (br[id] != 0) {
							continue;
						}
						AABB box = solids[id];
						const double hw = double(box.size.x) * 0.5;
						double fx = double(a.x) - double(box.position.x) - hw;
						double fz = double(a.z) - double(box.position.z) - hw;
						const double tc = clampd(-(fx * dx + fz * dz) / l2, 0.0, 1.0);
						fx += dx * tc;
						fz += dz * tc;
						if (fx * fx + fz * fz > hw * hw + BAND * (1.0 + hw)) {
							continue;
						}
						return true;
					}
				}
			}
		}
	}
	return false;
}

// Props.trace_building's cells (min / max of the segment, Props._cell): any standing building in them.
bool TracerCore::bld_any(const Vector3 &a, const Vector3 &b) const {
	if (bld.is_empty()) {
		return false;
	}
	const int64_t x0 = ffloor(double(real_t(mind(a.x, b.x))) / TREE_CELL);
	const int64_t z0 = ffloor(double(real_t(mind(a.z, b.z))) / TREE_CELL);
	const int64_t x1 = ffloor(double(real_t(maxd(a.x, b.x))) / TREE_CELL);
	const int64_t z1 = ffloor(double(real_t(maxd(a.z, b.z))) / TREE_CELL);
	const uint8_t *br = broken.ptr();
	const int64_t bn = broken.size();
	const int64_t ns = solids.size(), ny_ = p_yaw.size(), nhx = p_hx.size(), nhz = p_hz.size();
	const float *yw = p_yaw.ptr(), *hx = p_hx.ptr(), *hz = p_hz.ptr();
	const double G = 0.05;
	const double sx0 = mind(a.x, b.x), sx1 = maxd(a.x, b.x), sy0 = mind(a.y, b.y), sy1 = maxd(a.y, b.y), sz0 = mind(a.z, b.z), sz1 = maxd(a.z, b.z);
	for (int64_t cz = z0; cz <= z1; cz++) {
		for (int64_t cx = x0; cx <= x1; cx++) {
			Variant lv = bld.get(Vector2i(int32_t(cx), int32_t(cz)), Variant());
			if (lv.get_type() != Variant::ARRAY) {
				continue;
			}
			Array list = lv;
			for (int64_t q = 0; q < list.size(); q++) {
				int64_t id = list[q];
				if (id < 0 || id >= bn) {
					return true;
				}
				if (br[id] != 0) {
					continue;
				}
				if (id >= ns || id >= ny_ || id >= nhx || id >= nhz) {
					return true;
				}
				// (THE BUILDINGS' BOXES, the BETA store's stage 3, 2026-12-07: trace_building's own two tests, each grown by
				// G: the segment's box against the building's, then the segment against its turned box (_seg_obb's slabs).
				// A round clear of both by more than G misses it there too; any nearer: handed over, as before)
				const AABB box = solids[id];
				const Vector3 end = box.position + box.size;
				if (sx1 < double(box.position.x) - G || sx0 > double(end.x) + G || sz1 < double(box.position.z) - G || sz0 > double(end.z) + G ||
						sy1 < double(box.position.y) - G || sy0 > double(end.y) + G) {
					continue;
				}
				const Vector3 c = box.get_center();
				const double co = std::cos(double(yw[id])), si = std::sin(double(yw[id]));
				const double rax = double(a.x) - double(c.x), raz = double(a.z) - double(c.z);
				const double rbx = double(b.x) - double(c.x), rbz = double(b.z) - double(c.z);
				const double la[3] = { rax * co - raz * si, double(a.y) - double(c.y), rax * si + raz * co };
				const double lb[3] = { rbx * co - rbz * si, double(b.y) - double(c.y), rbx * si + rbz * co };
				const double hi[3] = { double(hx[id]) + G, double(box.size.y) * 0.5 + G, double(hz[id]) + G };
				double t0 = 0.0, t1 = 1.0;
				bool miss = false;
				for (int k = 0; k < 3 && !miss; k++) {
					const double d = lb[k] - la[k];
					if (std::fabs(d) < 1e-4) {
						miss = la[k] < -hi[k] || la[k] > hi[k];
						continue;
					}
					double u0 = (-hi[k] - la[k]) / d;
					double u1 = (hi[k] - la[k]) / d;
					if (u0 > u1) {
						std::swap(u0, u1);
					}
					t0 = std::max(t0, u0);
					t1 = std::min(t1, u1);
					miss = t0 > t1 + 1e-6;
				}
				if (!miss) {
					return true;
				}
			}
		}
	}
	return false;
}

// Terrain.height (scripts/terrain.gd), its sums in its order
double TracerCore::height(double x, double z) const {
	const int64_t N = T_N;
	const double fx = clampd((x + T_HALF) / T_CELL, 0.0, double(N) - 1.001);
	const double fz = clampd((z + T_HALF) / T_CELL, 0.0, double(N) - 1.001);
	const int64_t i = int64_t(fx);
	const int64_t j = int64_t(fz);
	const double tx = fx - double(i);
	const double tz = fz - double(j);
	const int64_t k = j * N + i;
	const float *H = t_heights.ptr();
	const double base = lerpd(lerpd(H[k], H[k + 1], tx), lerpd(H[k + N], H[k + N + 1], tx), tz);
	const double adx = std::fabs(x - (road_a1 * esin(z / road_p1) + road_a2 * esin(z / road_p2 + road_ph) + road_x0));
	double mask = 1.0 - smooth(14.0, 40.0, adx);
	const bool has_flat = t_flat.size() >= N * N;
	if (relief_on) {
		const float *F = t_flat.ptr();
		const float *G = t_farm.ptr();
		const double fl = lerpd(lerpd(F[k], F[k + 1], tx), lerpd(F[k + N], F[k + N + 1], tx), tz);
		const double g = lerpd(lerpd(G[k], G[k + 1], tx), lerpd(G[k + N], G[k + N + 1], tx), tz);
		const double m = maxd(mask, fl);
		double h = base;
		if (m < 1.0) {
			h += (1.4 * esin(x * 0.045 + 1.7 * esin(z * 0.013)) * esin(z * 0.038 + 1.3 * esin(x * 0.011)) + 0.5 * esin(x * 0.13 + z * 0.07)) * (1.0 - m);
		}
		return micro(x, z, base, h, fl, g, mask, adx);
	}
	if (has_flat && mask < 1.0) {
		const float *F = t_flat.ptr();
		mask = maxd(mask, lerpd(lerpd(F[k], F[k + 1], tx), lerpd(F[k + N], F[k + N + 1], tx), tz));
	}
	if (mask >= 1.0) {
		return base;
	}
	return base + (1.4 * esin(x * 0.045 + 1.7 * esin(z * 0.013)) * esin(z * 0.038 + 1.3 * esin(x * 0.011)) + 0.5 * esin(x * 0.13 + z * 0.07)) * (1.0 - mask);
}

double TracerCore::micro(double x, double z, double base, double h, double fl, double g, double road, double adx) const {
	const double gt = smooth(0.45, 0.85, g) * (1.0 - road);
	if (gt > 0.0) {
		const double u = base / micro_step;
		const double fu = u - std::floor(u);
		h = lerpd(h, micro_step * (std::floor(u) + smooth(0.72, 1.0, fu)), gt);
		const double bx = x / 430.0 - std::floor(x / 430.0);
		const double bz = z / 430.0 - std::floor(z / 430.0);
		const double e = mind(mind(bx, 1.0 - bx), mind(bz, 1.0 - bz)) * 430.0;
		if (e < 7.0) {
			h += gt * (0.5 * (1.0 - smooth(1.8, 3.2, e)) - 0.45 * smooth(3.2, 4.2, e) * (1.0 - smooth(5.5, 7.0, e)));
		}
	}
	if (adx < 28.0 && z > micro_z0 && z < micro_z1) {
		h -= 1.2 * smooth(15.0, 18.5, adx) * (1.0 - smooth(23.0, 28.0, adx)) * (1.0 - clampd(fl - g, 0.0, 1.0));
	}
	return h;
}

// --- the parity test (--tracer-parity) ---

void TracerCore::note(const String &what) {
	pn[3] += 1;
	if (pfirst.is_empty()) {
		pfirst = what;
	}
}

void TracerCore::par_begin(const Array &p_tracers, double p_dt, const Dictionary &p_ctx) {
	pending_cause = -1;
	tracers = p_tracers;
	dt = p_dt;
	if (!bound || !set_ctx(p_ctx)) {
		valid = false;
		rs.clear();
		note("no context (set_ctx failed)");
		return;
	}
	sync();
}

void TracerCore::par_predict(int64_t p_i, const PackedVector3Array &p_sk_c, const PackedFloat32Array &p_sk_r, int64_t p_sk_frame, bool p_ft_tried) {
	pred_quiet = false;
	if (!valid || p_i < 0 || p_i >= int64_t(rs.size())) {
		note(vformat("round %d: no mirror", p_i));
		return;
	}
	set_fort(p_sk_c, p_sk_r, p_sk_frame, p_ft_tried);
	mgrid = swarm->get("_mgrid");
	fetch_alive();
	mgrid_f = swarm->get("_mgrid_f");
	mrect = swarm->get("_mrect");
	R &r = rs[p_i];
	// the mirror against the record (what the native pass would hand the GDScript, or fly from)
	R want;
	read(want, tracers[p_i]);
	if (!UtilityFunctions::is_same(Variant(r.d), Variant(want.d)) || r.pos != want.pos || r.vel != want.vel || r.life != want.life ||
			r.age != want.age || r.start != want.start || r.slot != want.slot || r.pool != want.pool || r.dmg != want.dmg ||
			r.splash != want.splash || r.mine != want.mine || r.heavy != want.heavy || r.pen != want.pen || r.s0 != want.s0 ||
			r.s1 != want.s1 || r.passed != want.passed || r.paint != want.paint || r.slug != want.slug || r.sc != want.sc || r.cal != want.cal) {
		note(vformat("round %d: the mirror %s / %s life %s age %s, the record %s / %s life %s age %s", p_i, r.pos, r.vel, r.life, r.age,
				want.pos, want.vel, want.life, want.age));
		r = want;
	}
	pred_quiet = fly(r, pred);
	if (pred_quiet) {
		pred_xf = streak(r, pred);
		// (Terrain.height's port against the GDScript's at this round's step end: counted apart (the band keeps a last-bit
		// difference from turning any test))
		gh_n += 1;
		if (height(double(pred.np.x), double(pred.np.z)) == double(terrain->call("height", double(pred.np.x), double(pred.np.z)))) {
			gh_same += 1;
		}
	}
}

void TracerCore::par_check(int64_t p_i, bool p_gone, bool p_quiet, int64_t p_cause, const Transform3D &p_streak, int64_t p_tree_calls) {
	if (!valid || p_i < 0 || p_i >= int64_t(rs.size())) {
		return;
	}
	pn[0] += 1;
	R &r = rs[p_i];
	if (pred_quiet) {
		pn[1] += 1;
		if (p_gone || !p_quiet) {
			note(vformat("round %d: flown alone here, the GDScript %s", p_i, p_gone ? "removed it" : "did more than fly it"));
		} else {
			Dictionary d = tracers[p_i];
			Vector3 pos = d[K_pos];
			Vector3 vel = d[K_vel];
			double life = d[K_life];
			double age = d[K_age];
			if (p_tree_calls != pred.tree) {
				note(vformat("round %d: flown here with %d tree traces, the GDScript ran %d", p_i, pred.tree, p_tree_calls));
			} else if (pos != pred.np || vel != pred.v || life != pred.life || age != pred.age || p_cause != pred.cause) {
				note(vformat("round %d: flown to %s / %s life %s age %s cause %d, the GDScript %s / %s life %s age %s cause %d", p_i, pred.np,
						pred.v, pred.life, pred.age, pred.cause, pos, vel, life, age, p_cause));
			} else if (r.slot >= 0) {
				const Transform3D &got = p_streak;
				if (got != pred_xf) {
					note(vformat("round %d: its streak %s, the GDScript's %s", p_i, pred_xf, got));
				}
			}
		}
	} else {
		pn[2] += 1;
	}
	// the mirror as the native pass keeps it
	if (p_gone) {
		rs.erase(rs.begin() + p_i);
	} else if (pred_quiet && p_quiet) {
		r.pos = pred.np;
		r.vel = pred.v;
		r.life = pred.life;
		r.age = pred.age;
	} else {
		read(r, tracers[p_i]);
	}
}

PackedInt64Array TracerCore::stats() const {
	PackedInt64Array a;
	a.push_back(n_flown);
	for (int k = 0; k < WHY_N; k++) {
		a.push_back(whys[k]);
	}
	for (int k = 0; k < 6; k++) {
		a.push_back(pns[k] / 1000); // (us)
	}
	return a;
}

PackedInt64Array TracerCore::par_counts() const {
	PackedInt64Array a;
	for (int k = 0; k < 4; k++) {
		a.push_back(pn[k]);
	}
	a.push_back(gh_n);
	a.push_back(gh_same);
	return a;
}

String TracerCore::par_first() const {
	return pfirst;
}
