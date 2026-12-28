#include "vox_field.h"

#include <godot_cpp/core/class_db.hpp>

#include <cmath>
#include <limits>

using namespace godot;

static constexpr double DINF = std::numeric_limits<double>::infinity();

static inline double lerpd(double a, double b, double t) {
	return a + (b - a) * t;
}

void VoxField::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bind_field", "vo", "vs", "nb", "bidx", "bdat"), &VoxField::bind_field);
	ClassDB::bind_method(D_METHOD("bind_floors", "fo", "fcs", "fnx", "fnz", "fidx", "fy", "step"), &VoxField::bind_floors);
	ClassDB::bind_method(D_METHOD("sdf", "p"), &VoxField::sdf);
	ClassDB::bind_method(D_METHOD("normal", "p", "h"), &VoxField::normal);
	ClassDB::bind_method(D_METHOD("floor_at", "p"), &VoxField::floor_at);
	ClassDB::bind_method(D_METHOD("floor_cell", "p"), &VoxField::floor_cell);
	ClassDB::bind_method(D_METHOD("ray", "a", "b"), &VoxField::ray);
	ClassDB::bind_method(D_METHOD("push", "p", "radius", "height"), &VoxField::push);
	ClassDB::bind_method(D_METHOD("in_column", "p", "radius"), &VoxField::in_column);
	ClassDB::bind_method(D_METHOD("out_of_column", "p", "radius"), &VoxField::out_of_column);
	ClassDB::bind_method(D_METHOD("round_it", "feet", "need"), &VoxField::round_it);
	ClassDB::bind_method(D_METHOD("off_wall", "feet", "up"), &VoxField::off_wall);
}

bool VoxField::bind_field(const Vector3 &p_vo, double p_vs, const Vector3i &p_nb, const PackedInt32Array &p_bidx, const PackedByteArray &p_bdat) {
	bidx = nullptr;
	const int64_t bricks = int64_t(p_nb.x) * p_nb.y * p_nb.z;
	if (p_vs <= 0.0 || bricks <= 0 || p_bidx.size() != bricks || p_bdat.size() % 512 != 0) {
		return false;
	}
	const int64_t nd = p_bdat.size() / 512;
	const int32_t *ix = p_bidx.ptr();
	for (int64_t i = 0; i < bricks; i++) { // (a file that's wrong is refused here, not read past its end later)
		if (ix[i] < -2 || ix[i] >= nd) {
			return false;
		}
	}
	vo = p_vo;
	inv = 1.0 / p_vs;
	bx = p_nb.x;
	by = p_nb.y;
	bz = p_nb.z;
	nx = bx * 8;
	ny = by * 8;
	nz = bz * 8;
	bidx_a = p_bidx;
	bdat_a = p_bdat;
	bdat = bdat_a.ptr();
	bidx = bidx_a.ptr();
	return true;
}

bool VoxField::bind_floors(const Vector2 &p_fo, double p_fcs, int64_t p_fnx, int64_t p_fnz, const PackedInt32Array &p_fidx, const PackedFloat32Array &p_fy, double p_step) {
	fidx = nullptr;
	if (p_fcs <= 0.0 || p_fnx <= 0 || p_fnz <= 0 || p_fidx.size() != p_fnx * p_fnz + 1) {
		return false;
	}
	const int32_t *ix = p_fidx.ptr();
	int32_t was = 0;
	for (int64_t i = 0; i < p_fidx.size(); i++) {
		if (ix[i] < was || ix[i] > p_fy.size()) {
			return false;
		}
		was = ix[i];
	}
	fo = p_fo;
	fcs = p_fcs;
	fnx = p_fnx;
	fnz = p_fnz;
	step = p_step;
	fidx_a = p_fidx;
	fy_a = p_fy;
	fy = fy_a.ptr();
	fidx = fidx_a.ptr();
	return true;
}

double VoxField::raw(int64_t ix, int64_t iy, int64_t iz) const {
	if (ix < 0 || iy < 0 || iz < 0 || ix >= nx || iy >= ny || iz >= nz) {
		return -FAR_;
	}
	const int64_t b = bidx[((ix >> 3) * by + (iy >> 3)) * bz + (iz >> 3)];
	if (b < 0) {
		return b == -1 ? -FAR_ : FAR_;
	}
	return (int(bdat[(b << 9) | ((ix & 7) << 6) | ((iy & 7) << 3) | (iz & 7)]) - 128) * Q;
}

double VoxField::sdf(const Vector3 &p) const {
	if (bidx == nullptr || !p.is_finite()) {
		return -FAR_;
	}
	const double fx = (double(p.x) - vo.x) * inv - 0.5;
	const double fy_ = (double(p.y) - vo.y) * inv - 0.5;
	const double fz = (double(p.z) - vo.z) * inv - 0.5;
	const int64_t ix = int64_t(std::floor(fx));
	const int64_t iy = int64_t(std::floor(fy_));
	const int64_t iz = int64_t(std::floor(fz));
	const double tx = fx - ix;
	const double ty = fy_ - iy;
	const double tz = fz - iz;
	if ((ix & 7) < 7 && (iy & 7) < 7 && (iz & 7) < 7 && ix >= 0 && iy >= 0 && iz >= 0 && ix < nx - 1 && iy < ny - 1 && iz < nz - 1) {
		const int64_t b = bidx[((ix >> 3) * by + (iy >> 3)) * bz + (iz >> 3)];
		if (b < 0) {
			return b == -1 ? -FAR_ : FAR_;
		}
		const uint8_t *d = bdat + ((b << 9) | ((ix & 7) << 6) | ((iy & 7) << 3) | (iz & 7));
		const double c00 = lerpd(d[0], d[1], tz);
		const double c01 = lerpd(d[8], d[9], tz);
		const double c10 = lerpd(d[64], d[65], tz);
		const double c11 = lerpd(d[72], d[73], tz);
		return (lerpd(lerpd(c00, c01, ty), lerpd(c10, c11, ty), tx) - 128.0) * Q;
	}
	const double a00 = lerpd(raw(ix, iy, iz), raw(ix, iy, iz + 1), tz);
	const double a01 = lerpd(raw(ix, iy + 1, iz), raw(ix, iy + 1, iz + 1), tz);
	const double a10 = lerpd(raw(ix + 1, iy, iz), raw(ix + 1, iy, iz + 1), tz);
	const double a11 = lerpd(raw(ix + 1, iy + 1, iz), raw(ix + 1, iy + 1, iz + 1), tz);
	return lerpd(lerpd(a00, a01, ty), lerpd(a10, a11, ty), tx);
}

Vector3 VoxField::normal(const Vector3 &p, double h) const {
	const real_t hh = real_t(h);
	const Vector3 g(real_t(sdf(p + Vector3(hh, 0, 0)) - sdf(p - Vector3(hh, 0, 0))), real_t(sdf(p + Vector3(0, hh, 0)) - sdf(p - Vector3(0, hh, 0))),
			real_t(sdf(p + Vector3(0, 0, hh)) - sdf(p - Vector3(0, 0, hh))));
	return g.length_squared() > 1e-8 ? g.normalized() : Vector3(0, 1, 0);
}

double VoxField::floor_at(const Vector3 &p) const {
	if (fidx == nullptr || !p.is_finite()) {
		return DINF;
	}
	const double fx = (double(p.x) - fo.x) / fcs - 0.5;
	const double fz = (double(p.z) - fo.y) / fcs - 0.5;
	const int64_t ix = int64_t(std::floor(fx));
	const int64_t iz = int64_t(std::floor(fz));
	const double tx = fx - ix;
	const double tz = fz - iz;
	const double lim = double(p.y) + step;
	double ys[4] = { DINF, DINF, DINF, DINF };
	const double ws[4] = { (1.0 - tx) * (1.0 - tz), (1.0 - tx) * tz, tx * (1.0 - tz), tx * tz };
	int ref = -1;
	double refw = -1.0;
	for (int k = 0; k < 4; k++) {
		const int64_t cx = ix + (k >> 1);
		const int64_t cz = iz + (k & 1);
		if (cx < 0 || cz < 0 || cx >= fnx || cz >= fnz) {
			continue;
		}
		const int64_t c = cx * fnz + cz;
		double best = -DINF;
		double lowest = DINF;
		for (int32_t j = fidx[c]; j < fidx[c + 1]; j++) {
			const double y = fy[j];
			lowest = y < lowest ? y : lowest;
			if (y <= lim && y > best) {
				best = y;
			}
		}
		const double got = best > -DINF ? best : lowest;
		if (got < DINF) {
			ys[k] = got;
			if (ws[k] > refw) {
				refw = ws[k];
				ref = k;
			}
		}
	}
	if (ref < 0) {
		return DINF;
	}
	const double ry = ys[ref];
	double sw = 0.0;
	double sy = 0.0;
	for (int k = 0; k < 4; k++) {
		if (ys[k] < DINF && std::abs(ys[k] - ry) < 6.0) {
			sw += ws[k];
			sy += ws[k] * ys[k];
		}
	}
	return sw > 0.0 ? sy / sw : ry;
}

double VoxField::floor_cell(const Vector3 &p) const {
	// (FQ 1 m, FQY 3 m: scripts/tunnel_nav.gd floor_q)
	const Vector3 c(real_t(std::floor(double(p.x)) + 0.5), real_t((std::floor(double(p.y) / 3.0) + 1.0) * 3.0 + 1.0), real_t(std::floor(double(p.z)) + 0.5));
	const double cf = floor_at(c);
	if (cf > double(c.y) + 7.5) { // (none in reach, or none at all)
		return -DINF;
	}
	for (int k = 0; k < 4; k++) {
		const double f = floor_at(c + Vector3((k & 1) ? 0.5f : -0.5f, 0, (k & 2) ? 0.5f : -0.5f));
		if (!(std::abs(f - cf) <= 2.5)) {
			return -DINF;
		}
	}
	return cf;
}

Vector3 VoxField::ray(const Vector3 &a, const Vector3 &b) const {
	const Vector3 none(INFINITY, INFINITY, INFINITY);
	Vector3 dv = b - a;
	const double L = dv.length();
	if (!(L >= 1e-4)) {
		return none;
	}
	dv /= real_t(L);
	double t = 0.0;
	double prev = 0.0;
	for (int i = 0; i < 64; i++) {
		const double d = sdf(a + dv * real_t(t));
		if (d < 0.0) {
			if (t == 0.0) {
				return a;
			}
			double lo_t = prev;
			double hi_t = t;
			for (int k = 0; k < 6; k++) {
				const double m = 0.5 * (lo_t + hi_t);
				if (sdf(a + dv * real_t(m)) < 0.0) {
					hi_t = m;
				} else {
					lo_t = m;
				}
			}
			return a + dv * real_t(hi_t);
		}
		if (t >= L) {
			return none;
		}
		prev = t;
		t = MIN(t + MAX(d, 0.75), L);
	}
	return none;
}

Vector3 VoxField::push(const Vector3 &p, double radius, double height) const {
	Vector3 worst;
	double worst_n = 0.0;
	const double hs[3] = { radius + 2.0, height * 0.55, height - radius * 0.5 };
	for (double h : hs) {
		const Vector3 q = p + Vector3(0, real_t(h), 0);
		const double d = sdf(q);
		if (d >= radius || d < -40.0) {
			continue;
		}
		const double need = radius - d;
		if (need > worst_n) {
			worst_n = need;
			worst = normal(q, 2.0) * real_t(need);
		}
	}
	return worst;
}

bool VoxField::in_column(const Vector3 &p, double radius) const {
	return sdf(p + Vector3(0, real_t(radius + 2.0), 0)) < radius;
}

Vector3 VoxField::out_of_column(const Vector3 &p_p, double radius) const {
	Vector3 p = p_p;
	for (int k = 0; k < 6; k++) {
		const Vector3 q = p + Vector3(0, real_t(radius + 2.0), 0);
		const double d = sdf(q);
		if (d >= radius) {
			return p;
		}
		const Vector3 n = normal(q, 2.0);
		Vector2 h(n.x, n.z);
		h = h.length_squared() > 1e-4 ? h.normalized() : Vector2(1, 0);
		p += Vector3(h.x, 0, h.y) * real_t(radius - d + 0.1);
	}
	return p;
}

Vector3 VoxField::round_it(const Vector3 &p_feet, double need) const {
	Vector3 feet = p_feet;
	for (int k = 0; k < 2; k++) {
		const Vector3 cq = feet + Vector3(0, 5.0, 0);
		const double cd = sdf(cq);
		if (cd >= need) {
			break;
		}
		Vector3 cn = normal(cq, 2.0);
		cn.y = 0.0;
		if (cn.length_squared() < 0.04) {
			break;
		}
		feet += cn.normalized() * real_t(need - cd);
	}
	return feet;
}

Vector3 VoxField::off_wall(const Vector3 &p_feet, const Vector3 &up) const {
	Vector3 feet = p_feet;
	for (int k = 0; k < 3; k++) {
		const double d = sdf(feet + up * 3.0) - 1.5;
		if (d >= 0.0) {
			break;
		}
		feet += up * real_t(MAX(-d, 0.5));
	}
	return feet;
}
