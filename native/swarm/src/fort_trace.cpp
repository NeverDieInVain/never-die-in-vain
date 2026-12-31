// FortTrace: the Fort-class's per-round hit test (fort_trace.h; scripts/fort_class.gd trace() / trace_all()).
#include "fort_trace.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/math.hpp>

#include <cmath>

using namespace godot;

namespace {

// --- Geometry3D, the engine's own (core/math/geometry_3d.h / .cpp, Godot 4.7.2), line for line ---

inline Vector3 closest_point_to_segment(const Vector3 &p_point, const Vector3 &p_segment_a, const Vector3 &p_segment_b) {
	Vector3 p = p_point - p_segment_a;
	Vector3 n = p_segment_b - p_segment_a;
	real_t l2 = n.length_squared();
	if (l2 < 1e-20f) {
		return p_segment_a; // Both points are the same, just give any.
	}

	real_t d = n.dot(p) / l2;

	if (d <= 0.0f) {
		return p_segment_a; // Before first point.
	} else if (d >= 1.0f) {
		return p_segment_b; // After first point.
	} else {
		return p_segment_a + n * d; // Inside.
	}
}

inline bool segment_intersects_sphere(const Vector3 &p_from, const Vector3 &p_to, const Vector3 &p_sphere_pos, real_t p_sphere_radius, Vector3 *r_res) {
	Vector3 sphere_pos = p_sphere_pos - p_from;
	Vector3 rel = (p_to - p_from);
	real_t rel_l = rel.length();
	if (rel_l < (real_t)CMP_EPSILON) {
		return false; // Both points are the same.
	}
	Vector3 normal = rel / rel_l;

	real_t sphere_d = normal.dot(sphere_pos);

	real_t ray_distance = sphere_pos.distance_to(normal * sphere_d);

	if (ray_distance >= p_sphere_radius) {
		return false;
	}

	real_t inters_d2 = p_sphere_radius * p_sphere_radius - ray_distance * ray_distance;
	real_t inters_d = sphere_d;

	if (inters_d2 >= (real_t)CMP_EPSILON) {
		inters_d -= Math::sqrt(inters_d2);
	}

	// Check in segment.
	if (inters_d < 0 || inters_d > rel_l) {
		return false;
	}

	*r_res = p_from + normal * inters_d;
	return true;
}

void closest_points_between_segments(const Vector3 &p_p0, const Vector3 &p_p1, const Vector3 &p_q0, const Vector3 &p_q1, Vector3 &r_ps, Vector3 &r_qt) {
	// Based on David Eberly's Computation of Distance Between Line Segments algorithm.

	Vector3 p = p_p1 - p_p0;
	Vector3 q = p_q1 - p_q0;
	Vector3 r = p_p0 - p_q0;

	real_t a = p.dot(p);
	real_t b = p.dot(q);
	real_t c = q.dot(q);
	real_t d = p.dot(r);
	real_t e = q.dot(r);

	real_t s = 0.0f;
	real_t t = 0.0f;

	real_t det = a * c - b * b;
	if (det > CMP_EPSILON) {
		// Non-parallel segments
		real_t bte = b * e;
		real_t ctd = c * d;

		if (bte <= ctd) {
			// s <= 0.0f
			if (e <= 0.0f) {
				// t <= 0.0f
				s = (-d >= a ? 1 : (-d > 0.0f ? -d / a : 0.0f));
				t = 0.0f;
			} else if (e < c) {
				// 0.0f < t < 1
				s = 0.0f;
				t = e / c;
			} else {
				// t >= 1
				s = (b - d >= a ? 1 : (b - d > 0.0f ? (b - d) / a : 0.0f));
				t = 1;
			}
		} else {
			// s > 0.0f
			s = bte - ctd;
			if (s >= det) {
				// s >= 1
				if (b + e <= 0.0f) {
					// t <= 0.0f
					s = (-d <= 0.0f ? 0.0f : (-d < a ? -d / a : 1));
					t = 0.0f;
				} else if (b + e < c) {
					// 0.0f < t < 1
					s = 1;
					t = (b + e) / c;
				} else {
					// t >= 1
					s = (b - d <= 0.0f ? 0.0f : (b - d < a ? (b - d) / a : 1));
					t = 1;
				}
			} else {
				// 0.0f < s < 1
				real_t ate = a * e;
				real_t btd = b * d;

				if (ate <= btd) {
					// t <= 0.0f
					s = (-d <= 0.0f ? 0.0f : (-d >= a ? 1 : -d / a));
					t = 0.0f;
				} else {
					// t > 0.0f
					t = ate - btd;
					if (t >= det) {
						// t >= 1
						s = (b - d <= 0.0f ? 0.0f : (b - d >= a ? 1 : (b - d) / a));
						t = 1;
					} else {
						// 0.0f < t < 1
						s /= det;
						t /= det;
					}
				}
			}
		}
	} else {
		// Parallel segments
		if (e <= 0.0f) {
			s = (-d <= 0.0f ? 0.0f : (-d >= a ? 1 : -d / a));
			t = 0.0f;
		} else if (e >= c) {
			s = (b - d <= 0.0f ? 0.0f : (b - d >= a ? 1 : (b - d) / a));
			t = 1;
		} else {
			s = 0.0f;
			t = e / c;
		}
	}

	r_ps = (1 - s) * p_p0 + s * p_p1;
	r_qt = (1 - t) * p_q0 + t * p_q1;
}

} // namespace

void FortTrace::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bind", "hide_c", "hide_r", "knee_r"), &FortTrace::bind);
	ClassDB::bind_method(D_METHOD("skip", "a", "b", "c", "r"), &FortTrace::skip);
	ClassDB::bind_method(D_METHOD("trace", "a", "b", "xi", "kf", "lr", "severed"), &FortTrace::trace);
}

bool FortTrace::bind(const PackedVector3Array &p_hide_c, const PackedFloat32Array &p_hide_r, double p_knee_r) {
	if (p_hide_c.size() != p_hide_r.size()) {
		return false;
	}
	hide_c.clear();
	hide_r.clear();
	for (int64_t i = 0; i < p_hide_c.size(); i++) {
		hide_c.push_back(p_hide_c[i]);
		hide_r.push_back(p_hide_r[i]);
	}
	knee_r = (real_t)p_knee_r;
	bound = true;
	return true;
}

PackedInt32Array FortTrace::skip(const Vector3 &p_a, const Vector3 &p_b, const PackedVector3Array &p_c, const PackedFloat32Array &p_r) const {
	PackedInt32Array out;
	const int64_t n = MIN(p_c.size(), p_r.size());
	const Vector3 *c = p_c.ptr();
	const float *r = p_r.ptr();
	for (int64_t i = 0; i < n; i++) {
		// (the GDScript: `_sk_r[i] < 0.0` (a freed one) or `closest.distance_to(c) > _sk_r[i]`: past it)
		if ((double)r[i] < 0.0) {
			continue;
		}
		if (closest_point_to_segment(c[i], p_a, p_b).distance_to(c[i]) > r[i]) {
			continue;
		}
		out.push_back((int32_t)i);
	}
	return out;
}

Vector3 FortTrace::trace(const Vector3 &p_a, const Vector3 &p_b, const Transform3D &p_xi, const PackedVector3Array &p_kf,
		const PackedFloat32Array &p_lr, int64_t p_severed) const {
	const Vector3 none(0, -1, 0);
	if (!bound || p_kf.size() < 16 || p_lr.size() < 8) {
		return none;
	}
	const Vector3 la = p_xi.xform(p_a);
	const Vector3 lb = p_xi.xform(p_b);
	// (quick reject: nowhere near it)
	const Vector3 mid(0, 32, 0);
	if ((double)closest_point_to_segment(mid, la, lb).distance_to(mid) > 75.0) {
		return none;
	}
	const Vector3 *kf = p_kf.ptr();
	const float *lr = p_lr.ptr();
	double best = INFINITY; // (a GDScript float)
	int code = -1;
	const real_t seg = la.distance_to(lb);
	Vector3 hit, ps, qt;
	for (int li = 0; li < 8; li++) {
		const Vector3 kn = kf[li * 2];
		if (closest_point_to_segment(kn, la, lb).distance_to(kn) > lr[li]) {
			continue; // (the round passes clear of this whole leg)
		}
		const bool cut = (p_severed & (int64_t(1) << li)) != 0;
		if (!cut) {
			if (segment_intersects_sphere(la, lb, kn, knee_r, &hit) && (double)la.distance_to(hit) < best) {
				best = la.distance_to(hit);
				code = li;
			}
		}
		// the leg itself: the thigh up to the body, the shin down to the foot (gone with it)
		const Vector3 ft = kf[li * 2 + 1];
		const Vector3 hip = kn + (kn - ft).normalized() * (real_t)13.0;
		const int np = cut ? 1 : 2;
		for (int k = 0; k < np; k++) {
			const Vector3 &q1 = k == 0 ? hip : ft;
			const double rad = k == 0 ? 2.3 : 1.7;  // (thigh, shin: FortClass LEG_HIT_R, 2026-12-30; 2.6 / 2.2 from 2026-11-21, 2.2 / 1.3 from 2026-11-13)
			closest_points_between_segments(la, lb, kn, q1, ps, qt);
			if ((double)ps.distance_to(qt) < rad && (double)la.distance_to(ps) < best) {
				best = la.distance_to(ps);
				code = cut ? 16 : 8 + li;
			}
		}
	}
	for (size_t h = 0; h < hide_c.size(); h++) {
		if (segment_intersects_sphere(la, lb, hide_c[h], hide_r[h], &hit) && (double)la.distance_to(hit) < best) {
			best = la.distance_to(hit);
			code = 16;
		}
	}
	if (code < 0 || best > (double)seg) {
		return none;
	}
	return Vector3((real_t)best, (real_t)code, seg);
}
