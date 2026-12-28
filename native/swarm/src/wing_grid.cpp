// WingGrid: THE WING'S BETA GRID (wing_grid.h; scripts/wingman.gd _pg_fresh / _pg_near / _pg_nearest), line for line.
#include "wing_grid.h"

#include <godot_cpp/core/class_db.hpp>

#include <cmath>
#include <cstdint>
#include <limits>

using namespace godot;

namespace {
constexpr double INF_D = std::numeric_limits<double>::infinity();
inline int64_t floori(double v) { return int64_t(std::floor(v)); } // (GDScript floori)
inline int64_t key_of(int64_t gx, int64_t gz) {
	// (a Vector2i's two int32s, as the GDScript Dictionary keys them)
	return int64_t((uint64_t(uint32_t(int32_t(gx))) << 32) | uint64_t(uint32_t(int32_t(gz))));
}
} // namespace

void WingGrid::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bind", "cell", "pad"), &WingGrid::bind);
	ClassDB::bind_method(D_METHOD("build", "active", "swarm"), &WingGrid::build);
	ClassDB::bind_method(D_METHOD("near", "at", "r"), &WingGrid::near);
	ClassDB::bind_method(D_METHOD("nearest", "at", "maxr"), &WingGrid::nearest);
	ClassDB::bind_method(D_METHOD("count", "at", "r"), &WingGrid::count);
	ClassDB::bind_method(D_METHOD("pick_bind", "half_h", "kinds"), &WingGrid::pick_bind);
	ClassDB::bind_method(D_METHOD("pick_pool", "lp", "pos", "r_lead", "r_self", "cap", "close"), &WingGrid::pick_pool);
	ClassDB::bind_method(D_METHOD("pick_score", "f", "hbi", "v", "hunt"), &WingGrid::pick_score);
	ClassDB::bind_method(D_METHOD("pick_top", "scores", "tid", "k"), &WingGrid::pick_top);
	ClassDB::bind_method(D_METHOD("scan", "pos", "lp", "calm_r", "engage_out", "kite_r", "kite_on"), &WingGrid::scan);
	ClassDB::bind_method(D_METHOD("crowd", "pos", "r", "dy"), &WingGrid::crowd);
	ClassDB::bind_method(D_METHOD("count_kind", "at", "r", "kind_mask", "real_only"), &WingGrid::count_kind);
}

bool WingGrid::bind(double p_cell, double p_pad) {
	cell = p_cell;
	pad = p_pad;
	S_alive = StringName("_alive");
	S_pos = StringName("_pos");
	S_id = StringName("id");
	cells.clear();
	return cell > 0.0;
}

WingGrid::Rows WingGrid::rows() const {
	Rows r;
	Object *sw = sw_id != 0 ? ObjectDB::get_instance(ObjectID(sw_id)) : nullptr;
	if (sw == nullptr) {
		return r;
	}
	PackedVector3Array p = sw->get(S_pos);
	PackedByteArray a = sw->get(S_alive);
	r.n = p.size() < a.size() ? p.size() : a.size();
	if (r.n > 0) {
		r.pos = p.ptr(); // (the swarm's own buffers: read before anything can write them)
		r.alive = a.ptr();
	}
	return r;
}

const std::vector<WingGrid::Ent> *WingGrid::at_cell(int64_t gx, int64_t gz) const {
	auto it = cells.find(key_of(gx, gz));
	return it == cells.end() ? nullptr : &it->second;
}

int64_t WingGrid::build(const Array &active, Object *swarm) {
	for (auto &kv : cells) {
		kv.second.clear(); // (the cells' vectors kept: no reallocation every rebuild)
	}
	sw_id = swarm != nullptr ? uint64_t(swarm->get_instance_id()) : 0;
	const Rows rw = rows();
	int64_t kept = 0;
	const int64_t n = active.size();
	for (int64_t i = 0; i < n; i++) {
		const Dictionary c = active[i];
		const int64_t id = int64_t(c[S_id]);
		if (id < 0 || id >= rw.n || rw.alive[id] == 0) {
			continue;
		}
		const Vector3 cp = rw.pos[id];
		cells[key_of(floori(double(cp.x) / cell), floori(double(cp.z) / cell))].push_back(Ent{ c, id });
		kept++;
	}
	return kept;
}

Array WingGrid::near(const Vector3 &at, double r) const {
	Array out;
	const Rows rw = rows();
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
					out.push_back(e.c);
				}
			}
		}
	}
	return out;
}

int64_t WingGrid::count(const Vector3 &at, double r) const {
	int64_t n = 0;
	const Rows rw = rows();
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
					n++;
				}
			}
		}
	}
	return n;
}

double WingGrid::nearest(const Vector3 &at, double maxr) const {
	const Rows rw = rows();
	const int64_t cx = floori(double(at.x) / cell);
	const int64_t cz = floori(double(at.z) / cell);
	double best = INF_D;
	const int64_t kmax = int64_t(std::ceil((maxr + pad) / cell)) + 1;
	for (int64_t k = 0; k < kmax + 1; k++) {
		if (best < (double(k) - 1.0) * cell - pad) {
			break; // (a ring this far out can't hold anything nearer)
		}
		for (int64_t gx = cx - k; gx < cx + k + 1; gx++) {
			for (int64_t gz = cz - k; gz < cz + k + 1; gz++) {
				const int64_t ax = gx - cx < 0 ? cx - gx : gx - cx;
				const int64_t az = gz - cz < 0 ? cz - gz : gz - cz;
				if ((ax > az ? ax : az) != k) {
					continue;
				}
				const std::vector<Ent> *v = at_cell(gx, gz);
				if (v == nullptr) {
					continue;
				}
				for (const Ent &e : *v) {
					if (e.id < rw.n && rw.alive[e.id] != 0) {
						const double d = double(rw.pos[e.id].distance_to(at));
						best = best < d ? best : d; // (minf)
					}
				}
			}
		}
	}
	return best <= maxr ? best : INF_D;
}
