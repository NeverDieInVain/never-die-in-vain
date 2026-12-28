// AreaScan: the missions' questions about the BETA over the store's arrays (area_scan.h; scripts/area_scan.gd).
#include "area_scan.h"

#include <godot_cpp/core/class_db.hpp>

#include <cmath>
#include <cstdint>
#include <limits>

using namespace godot;

namespace {
constexpr double INF_D = std::numeric_limits<double>::infinity();
constexpr int TALLY_N = 7;
constexpr int K_DESTROYER = 3, K_LASER = 4; // (Swarm.K_*)
inline int64_t floori(double v) { return int64_t(std::floor(v)); } // (GDScript floori)
inline int64_t key_of(int64_t gx, int64_t gz) {
	return int64_t((uint64_t(uint32_t(int32_t(gx))) << 32) | uint64_t(uint32_t(int32_t(gz))));
}
// (p.x - q.x) * (p.x - q.x) + (p.z - q.z) * (p.z - q.z) as the GDScript works it: float components, double arithmetic.
inline double flat2(const Vector3 &p, const Vector3 &q) {
	const double dx = double(p.x) - double(q.x);
	const double dz = double(p.z) - double(q.z);
	return dx * dx + dz * dz;
}
// Vector2(a.x - b.x, a.z - b.z).length() (FlightNav.flat): the differences in double, the vector and its length in float.
inline float flat_len(const Vector3 &a, const Vector3 &b) {
	const float dx = float(double(a.x) - double(b.x));
	const float dz = float(double(a.z) - double(b.z));
	return std::sqrt(dx * dx + dz * dz);
}
inline bool kind_ok(int64_t kinds, uint8_t ki) { return kinds == 0 || ((kinds >> ki) & 1) != 0; }
} // namespace

void AreaScan::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bind", "swarm"), &AreaScan::bind);
	ClassDB::bind_method(D_METHOD("sync", "active"), &AreaScan::sync);
	ClassDB::bind_method(D_METHOD("fresh", "active"), &AreaScan::fresh);
	ClassDB::bind_method(D_METHOD("nearest", "p", "r"), &AreaScan::nearest);
	ClassDB::bind_method(D_METHOD("near", "p", "r"), &AreaScan::near);
	ClassDB::bind_method(D_METHOD("near_count", "p", "r"), &AreaScan::near_count);
	ClassDB::bind_method(D_METHOD("nearest_flat", "p", "r", "kinds"), &AreaScan::nearest_flat);
	ClassDB::bind_method(D_METHOD("nearest_arc", "p", "r", "nx", "nz", "min_out", "arc2"), &AreaScan::nearest_arc);
	ClassDB::bind_method(D_METHOD("flat_count", "p", "r", "kinds"), &AreaScan::flat_count);
	ClassDB::bind_method(D_METHOD("flat_ids", "p", "r", "kinds"), &AreaScan::flat_ids);
	ClassDB::bind_method(D_METHOD("any_near", "pts", "r"), &AreaScan::any_near);
	ClassDB::bind_method(D_METHOD("alive_ids", "kinds"), &AreaScan::alive_ids);
	ClassDB::bind_method(D_METHOD("grid_build", "cell"), &AreaScan::grid_build);
	ClassDB::bind_method(D_METHOD("grid_nearest", "p", "r"), &AreaScan::grid_nearest);
	ClassDB::bind_method(D_METHOD("blob_tally", "bi"), &AreaScan::blob_tally);
	ClassDB::bind_method(D_METHOD("blob_col", "bi", "col"), &AreaScan::blob_col);
	ClassDB::bind_method(D_METHOD("blobs_tally", "bis"), &AreaScan::blobs_tally);
	ClassDB::bind_method(D_METHOD("blob_alive_ids", "bi", "kinds"), &AreaScan::blob_alive_ids);
	ClassDB::bind_method(D_METHOD("blob_hunt_sum", "bi"), &AreaScan::blob_hunt_sum);
	ClassDB::bind_method(D_METHOD("blob_near", "bi", "bp", "at", "r"), &AreaScan::blob_near);
	ClassDB::bind_method(D_METHOD("blob_nearest_d", "bi", "bp", "at"), &AreaScan::blob_nearest_d);
	ClassDB::bind_method(D_METHOD("blob_live", "bi"), &AreaScan::blob_live);
	ClassDB::bind_method(D_METHOD("blob_massed", "bi"), &AreaScan::blob_massed);
	ClassDB::bind_method(D_METHOD("awake_count", "awake"), &AreaScan::awake_count);
}

bool AreaScan::bind(Object *swarm) {
	sw_id = swarm != nullptr ? uint64_t(swarm->get_instance_id()) : 0;
	S_pos = StringName("_pos");
	S_alive = StringName("_alive");
	S_det = StringName("_det");
	S_bl = StringName("_bl");
	S_ki = StringName("_ki");
	S_id = StringName("id");
	act.clear();
	act_last = -1;
	cells.clear();
	blob_ids.clear();
	indexed = 0;
	return sw_id != 0;
}

bool AreaScan::rows(Rows &r) const {
	Object *sw = sw_id != 0 ? ObjectDB::get_instance(ObjectID(sw_id)) : nullptr;
	if (sw == nullptr) {
		return false;
	}
	r.a_pos = sw->get(S_pos);
	r.a_alive = sw->get(S_alive);
	r.a_det = sw->get(S_det);
	r.a_bl = sw->get(S_bl);
	r.a_ki = sw->get(S_ki);
	int64_t n = r.a_pos.size();
	n = r.a_alive.size() < n ? r.a_alive.size() : n;
	n = r.a_det.size() < n ? r.a_det.size() : n;
	n = r.a_bl.size() < n ? r.a_bl.size() : n;
	n = r.a_ki.size() < n ? r.a_ki.size() : n;
	r.n = n;
	if (n <= 0) {
		return false;
	}
	r.pos = r.a_pos.ptr();
	r.alive = r.a_alive.ptr();
	r.det = r.a_det.ptr();
	r.bl = r.a_bl.ptr();
	r.ki = r.a_ki.ptr();
	return true;
}

// --- the active list ---

int64_t AreaScan::sync(const Array &active) {
	const int64_t n = active.size();
	act.clear();
	act.reserve(size_t(n));
	bool ok = true;
	for (int64_t i = 0; i < n; i++) {
		const Variant id = active[i].get_named(S_id, ok);
		act.push_back(int32_t(int64_t(id)));
	}
	act_last = n > 0 ? int64_t(act[size_t(n - 1)]) : -1;
	return n;
}

bool AreaScan::fresh(const Array &active) const {
	const int64_t n = active.size();
	if (n != int64_t(act.size())) {
		return false;
	}
	if (n == 0) {
		return true;
	}
	bool ok = true;
	return int64_t(active[n - 1].get_named(S_id, ok)) == act_last;
}

int64_t AreaScan::nearest(const Vector3 &p, double r) const {
	Rows rw;
	if (!rows(rw)) {
		return -1;
	}
	int64_t best = -1;
	double bd = r;
	for (const int32_t id : act) {
		if (id < 0 || id >= rw.n || rw.alive[id] == 0) {
			continue;
		}
		const double d = double(rw.pos[id].distance_to(p));
		if (d < bd) {
			bd = d;
			best = id;
		}
	}
	return best;
}

PackedInt32Array AreaScan::near(const Vector3 &p, double r) const {
	PackedInt32Array out;
	Rows rw;
	if (!rows(rw)) {
		return out;
	}
	for (const int32_t id : act) {
		if (id >= 0 && id < rw.n && rw.alive[id] != 0 && double(rw.pos[id].distance_to(p)) < r) {
			out.push_back(id);
		}
	}
	return out;
}

int64_t AreaScan::near_count(const Vector3 &p, double r) const {
	Rows rw;
	if (!rows(rw)) {
		return 0;
	}
	int64_t n = 0;
	for (const int32_t id : act) {
		if (id >= 0 && id < rw.n && rw.alive[id] != 0 && double(rw.pos[id].distance_to(p)) < r) {
			n++;
		}
	}
	return n;
}

int64_t AreaScan::nearest_flat(const Vector3 &p, double r, int64_t kinds) const {
	Rows rw;
	if (!rows(rw)) {
		return -1;
	}
	int64_t best = -1;
	double bd = r * r;
	for (const int32_t id : act) {
		if (id < 0 || id >= rw.n || rw.alive[id] == 0 || !kind_ok(kinds, rw.ki[id])) {
			continue;
		}
		const double d = flat2(rw.pos[id], p);
		if (d < bd) {
			bd = d;
			best = id;
		}
	}
	return best;
}

int64_t AreaScan::nearest_arc(const Vector3 &p, double r, double nx, double nz, double min_out, double arc2) const {
	Rows rw;
	if (!rows(rw)) {
		return -1;
	}
	int64_t best = -1;
	double bd = r * r;
	for (const int32_t id : act) {
		if (id < 0 || id >= rw.n || rw.alive[id] == 0) {
			continue;
		}
		const double dx = double(rw.pos[id].x) - double(p.x);
		const double dz = double(rw.pos[id].z) - double(p.z);
		const double d2 = dx * dx + dz * dz;
		const double out = dx * nx + dz * nz;
		if (d2 < bd && out > min_out && out * out > arc2 * d2) {
			bd = d2;
			best = id;
		}
	}
	return best;
}

int64_t AreaScan::flat_count(const Vector3 &p, double r, int64_t kinds) const {
	Rows rw;
	if (!rows(rw)) {
		return 0;
	}
	const double r2 = r * r;
	int64_t n = 0;
	for (const int32_t id : act) {
		if (id >= 0 && id < rw.n && rw.alive[id] != 0 && kind_ok(kinds, rw.ki[id]) && flat2(rw.pos[id], p) < r2) {
			n++;
		}
	}
	return n;
}

PackedInt32Array AreaScan::flat_ids(const Vector3 &p, double r, int64_t kinds) const {
	PackedInt32Array out;
	Rows rw;
	if (!rows(rw)) {
		return out;
	}
	const double r2 = r * r;
	for (const int32_t id : act) {
		if (id >= 0 && id < rw.n && rw.alive[id] != 0 && kind_ok(kinds, rw.ki[id]) && flat2(rw.pos[id], p) < r2) {
			out.push_back(id);
		}
	}
	return out;
}

PackedByteArray AreaScan::any_near(const PackedVector3Array &pts, double r) const {
	PackedByteArray out;
	const int64_t np = pts.size();
	out.resize(np);
	uint8_t *o = out.ptrw();
	for (int64_t i = 0; i < np; i++) {
		o[i] = 0;
	}
	Rows rw;
	if (!rows(rw) || np == 0) {
		return out;
	}
	const Vector3 *pp = pts.ptr();
	for (const int32_t id : act) {
		if (id < 0 || id >= rw.n || rw.alive[id] == 0) {
			continue;
		}
		const Vector3 q = rw.pos[id];
		for (int64_t i = 0; i < np; i++) {
			if (o[i] == 0 && double(q.distance_to(pp[i])) < r) {
				o[i] = 1;
			}
		}
	}
	return out;
}

PackedInt32Array AreaScan::alive_ids(int64_t kinds) const {
	PackedInt32Array out;
	Rows rw;
	if (!rows(rw)) {
		return out;
	}
	for (const int32_t id : act) {
		if (id >= 0 && id < rw.n && rw.alive[id] != 0 && kind_ok(kinds, rw.ki[id])) {
			out.push_back(id);
		}
	}
	return out;
}

// --- the stale grid ---

int64_t AreaScan::grid_build(double cell) {
	for (auto &kv : cells) {
		kv.second.clear();
	}
	g_cell = cell > 0.0 ? cell : 64.0;
	Rows rw;
	if (!rows(rw)) {
		return 0;
	}
	int64_t kept = 0;
	for (const int32_t id : act) {
		if (id < 0 || id >= rw.n || rw.alive[id] == 0) {
			continue;
		}
		const Vector3 p = rw.pos[id];
		cells[key_of(floori(double(p.x) / g_cell), floori(double(p.z) / g_cell))].push_back(id);
		kept++;
	}
	return kept;
}

int64_t AreaScan::grid_nearest(const Vector3 &p, double r) const {
	Rows rw;
	if (!rows(rw)) {
		return -1;
	}
	int64_t best = -1;
	double bd = r * r;
	const int64_t x0 = floori((double(p.x) - r) / g_cell);
	const int64_t x1 = floori((double(p.x) + r) / g_cell);
	const int64_t z0 = floori((double(p.z) - r) / g_cell);
	const int64_t z1 = floori((double(p.z) + r) / g_cell);
	for (int64_t gx = x0; gx <= x1; gx++) {
		for (int64_t gz = z0; gz <= z1; gz++) {
			const auto it = cells.find(key_of(gx, gz));
			if (it == cells.end()) {
				continue;
			}
			for (const int32_t id : it->second) {
				if (id >= rw.n || rw.alive[id] == 0) {
					continue;
				}
				const double d = flat2(rw.pos[id], p);
				if (d < bd) {
					bd = d;
					best = id;
				}
			}
		}
	}
	return best;
}

// --- a formation's own ---

void AreaScan::index(const Rows &r) {
	if (r.n < indexed) { // (never: ids only grow; a new swarm is a new bind)
		blob_ids.clear();
		indexed = 0;
	}
	for (int64_t id = indexed; id < r.n; id++) {
		const int32_t b = r.bl[id];
		if (b < 0) {
			continue;
		}
		if (size_t(b) >= blob_ids.size()) {
			blob_ids.resize(size_t(b) + 1);
		}
		blob_ids[size_t(b)].push_back(int32_t(id));
	}
	indexed = r.n;
}

const std::vector<int32_t> *AreaScan::of_blob(const Rows &r, int64_t bi) {
	index(r);
	if (bi < 0 || size_t(bi) >= blob_ids.size()) {
		return nullptr;
	}
	return &blob_ids[size_t(bi)];
}

void AreaScan::tally(const Rows &r, const std::vector<int32_t> *v, int32_t *out) const {
	for (int i = 0; i < TALLY_N; i++) {
		out[i] = 0;
	}
	if (v == nullptr) {
		return;
	}
	out[0] = int32_t(v->size());
	for (const int32_t id : *v) {
		const uint8_t k = r.ki[id];
		if (r.alive[id] != 0) {
			out[1]++;
			if (r.det[id] != 0) {
				out[3]++;
			} else {
				out[2]++;
			}
			if (k == K_DESTROYER) {
				out[4]++;
			} else if (k == K_LASER) {
				out[6]++;
			}
		} else if (k != K_LASER) {
			out[5]++;
		}
	}
}

PackedInt32Array AreaScan::blob_tally(int64_t bi) {
	PackedInt32Array out;
	out.resize(TALLY_N);
	int32_t *o = out.ptrw();
	Rows rw;
	if (!rows(rw)) {
		for (int i = 0; i < TALLY_N; i++) {
			o[i] = 0;
		}
		return out;
	}
	tally(rw, of_blob(rw, bi), o);
	return out;
}

int64_t AreaScan::blob_col(int64_t bi, int64_t col) {
	Rows rw;
	if (col < 0 || col >= TALLY_N || !rows(rw)) {
		return 0;
	}
	int32_t t[TALLY_N];
	tally(rw, of_blob(rw, bi), t);
	return t[col];
}

PackedInt32Array AreaScan::blobs_tally(const PackedInt32Array &bis) {
	PackedInt32Array out;
	const int64_t nb = bis.size();
	out.resize(nb * TALLY_N);
	int32_t *o = out.ptrw();
	Rows rw;
	const bool ok = rows(rw);
	for (int64_t i = 0; i < nb; i++) {
		if (ok) {
			tally(rw, of_blob(rw, bis[i]), o + i * TALLY_N);
		} else {
			for (int k = 0; k < TALLY_N; k++) {
				o[i * TALLY_N + k] = 0;
			}
		}
	}
	return out;
}

PackedInt32Array AreaScan::blob_alive_ids(int64_t bi, int64_t kinds) {
	PackedInt32Array out;
	Rows rw;
	if (!rows(rw)) {
		return out;
	}
	const std::vector<int32_t> *v = of_blob(rw, bi);
	if (v == nullptr) {
		return out;
	}
	for (const int32_t id : *v) {
		if (rw.alive[id] != 0 && kind_ok(kinds, rw.ki[id])) {
			out.push_back(id);
		}
	}
	return out;
}

Vector3 AreaScan::blob_hunt_sum(int64_t bi) {
	Vector3 s;
	Rows rw;
	if (!rows(rw)) {
		return s;
	}
	const std::vector<int32_t> *v = of_blob(rw, bi);
	if (v == nullptr) {
		return s;
	}
	for (const int32_t id : *v) {
		if (rw.alive[id] != 0 && rw.det[id] != 0) {
			s += rw.pos[id];
		}
	}
	return s;
}

int64_t AreaScan::blob_near(int64_t bi, const Vector3 &bp, const Vector3 &at, double r) {
	Rows rw;
	if (!rows(rw)) {
		return 0;
	}
	const std::vector<int32_t> *v = of_blob(rw, bi);
	if (v == nullptr) {
		return 0;
	}
	const bool mass_in = double(flat_len(bp, at)) < r;
	int64_t n = 0;
	for (const int32_t id : *v) {
		if (rw.alive[id] == 0) {
			continue;
		}
		if (rw.det[id] != 0 ? double(flat_len(rw.pos[id], at)) < r : mass_in) {
			n++;
		}
	}
	return n;
}

double AreaScan::blob_nearest_d(int64_t bi, const Vector3 &bp, const Vector3 &at) {
	Rows rw;
	if (!rows(rw)) {
		return INF_D;
	}
	const std::vector<int32_t> *v = of_blob(rw, bi);
	if (v == nullptr) {
		return INF_D;
	}
	const float mass_d = flat_len(bp, at);
	float best = std::numeric_limits<float>::infinity();
	bool any = false;
	for (const int32_t id : *v) {
		if (rw.alive[id] == 0) {
			continue;
		}
		const float d = rw.det[id] != 0 ? flat_len(rw.pos[id], at) : mass_d;
		if (!any || d < best) {
			best = d;
			any = true;
		}
	}
	return any ? double(best) : INF_D;
}

bool AreaScan::blob_live(int64_t bi) {
	Rows rw;
	if (!rows(rw)) {
		return false;
	}
	const std::vector<int32_t> *v = of_blob(rw, bi);
	if (v == nullptr) {
		return false;
	}
	for (const int32_t id : *v) {
		if (rw.alive[id] != 0) {
			return true;
		}
	}
	return false;
}

bool AreaScan::blob_massed(int64_t bi) {
	Rows rw;
	if (!rows(rw)) {
		return false;
	}
	const std::vector<int32_t> *v = of_blob(rw, bi);
	if (v == nullptr) {
		return false;
	}
	for (const int32_t id : *v) {
		if (rw.alive[id] != 0 && rw.det[id] == 0) {
			return true;
		}
	}
	return false;
}

int64_t AreaScan::awake_count(const PackedByteArray &awake) {
	Rows rw;
	if (!rows(rw)) {
		return 0;
	}
	index(rw);
	const int64_t nb = awake.size();
	const uint8_t *aw = awake.ptr();
	int64_t n = 0;
	for (int64_t bi = 0; bi < nb && size_t(bi) < blob_ids.size(); bi++) {
		if (aw[bi] == 0) {
			continue;
		}
		for (const int32_t id : blob_ids[size_t(bi)]) {
			if (rw.alive[id] != 0) {
				n++;
			}
		}
	}
	return n;
}
