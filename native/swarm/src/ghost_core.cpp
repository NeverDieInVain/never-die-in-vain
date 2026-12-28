// SHOW-ONLY TRACERS' FLIGHT: Weapons._ghost_tick's loop (ghost_core.h).
#include "ghost_core.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>

using namespace godot;

void GhostCore::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "exposure", "fade_in", "fade_out", "tracer_w"), &GhostCore::setup);
	ClassDB::bind_method(D_METHOD("add", "start", "vel", "sc", "tl", "wait", "life", "lslot", "lgen", "lim"), &GhostCore::add);
	ClassDB::bind_method(D_METHOD("ready", "dt", "gen"), &GhostCore::ready);
	ClassDB::bind_method(D_METHOD("step", "dt", "slots", "mm", "view_vel"), &GhostCore::step);
	ClassDB::bind_method(D_METHOD("take_all"), &GhostCore::take_all);
	ClassDB::bind_method(D_METHOD("take_ends"), &GhostCore::take_ends);
	ClassDB::bind_method(D_METHOD("size"), &GhostCore::size);
}

void GhostCore::setup(double p_exposure, double p_fade_in, double p_fade_out, double p_tracer_w) {
	exposure = p_exposure;
	fade_in = p_fade_in;
	fade_out = p_fade_out;
	tracer_w = p_tracer_w;
}

void GhostCore::add(const Vector3 &p_start, const Vector3 &p_vel, double p_sc, double p_tl, double p_wait, double p_life, int64_t p_lslot, int64_t p_lgen, double p_lim) {
	G n;
	n.start = p_start;
	n.vel = p_vel;
	n.sc = p_sc;
	n.tl = p_tl;
	n.wait = p_wait;
	n.life = p_life;
	n.spd = double(p_vel.length());
	n.lslot = int32_t(p_lslot);
	n.lgen = int32_t(p_lgen);
	n.lim = p_lim;
	g.push_back(n);
}

// The first half of _ghost_tick's loop: the leader's end noted (its pool slot's generation moved on: it hit or burnt out,
// so its flown distance is this follower's limit), the wait counted down; those out of it without a slot counted.
int64_t GhostCore::ready(double p_dt, const PackedInt32Array &p_gen) {
	const int32_t *gen = p_gen.ptr();
	const int64_t gn = p_gen.size();
	int64_t need = 0;
	for (int64_t i = int64_t(g.size()) - 1; i >= 0; i--) {
		G &e = g[i];
		e.need = false;
		e.la += p_dt;
		if (e.lim < 0.0 && e.lslot >= 0 && e.lslot < gn && gen[e.lslot] != e.lgen) {
			e.lim = std::max(e.la - p_dt * 0.5, 0.0) * e.spd;  // (the leader's flown distance when it ended: mid-way through its last step)
		}
		if (e.wait > 0.0) {
			e.wait -= p_dt;
			if (e.wait > 0.0) {
				continue;
			}
		}
		if (e.slot < 0) {
			e.need = true;
			need++;
		}
	}
	return need;
}

// The second half: slots handed out in ready's order, then each one out of its wait aged, ended or placed.
PackedInt32Array GhostCore::step(double p_dt, const PackedInt32Array &p_slots, MultiMesh *p_mm, const Vector3 &p_view_vel) {
	PackedInt32Array out;
	const int64_t ns = p_slots.size();
	int64_t k = 0;
	for (int64_t i = int64_t(g.size()) - 1; i >= 0; i--) {
		G &e = g[i];
		if (e.wait > 0.0) {
			continue;
		}
		bool fresh = false;
		if (e.need) {
			e.need = false;
			if (k >= ns) {  // (the pool past GHOST_POOL_K, or empty: dropped)
				g[i] = g.back();
				g.pop_back();
				continue;
			}
			e.slot = p_slots[k++];
			fresh = true;
		}
		const double age = e.age + p_dt;
		e.age = age;
		if (age >= e.life || (e.lim >= 0.0 && age * e.spd >= e.lim)) {
			ends[age >= e.life ? 0 : (e.lslot >= 0 ? 1 : 2)] += 1;
			out.push_back(e.slot);
			g[i] = g.back();
			g.pop_back();
			continue;
		}
		if (p_mm == nullptr) {
			continue;
		}
		const real_t a = real_t(age);
		const Vector3 at = e.start + e.vel * a + Vector3(0, real_t(-4.9 * age * age), 0);
		const Vector3 v = e.vel + Vector3(0, real_t(-9.8 * age), 0);
		const double tl = std::min(e.tl, age / std::min(age, exposure));  // (its tail never back past the muzzle)
		// Weapons._place_streak, a rifle streak (not a shell, not the slug)
		const Vector3 tail = (p_view_vel - v) * real_t(std::min(age, exposure) * tl);
		double kk = e.sc * 1.15;
		if (age < fade_in) {
			kk *= 0.3 + 0.7 * age / fade_in;
		}
		const double life = e.life - age;
		if (life < fade_out) {
			kk *= std::max(life, 0.0) / fade_out;
		}
		const double w = 1.35 * e.sc * tracer_w;
		p_mm->set_instance_transform(e.slot, Transform3D(Basis(Vector3(real_t(w), 0, 0), Vector3(0, real_t(std::max(kk, 0.003)), 0), tail), at));
		if (fresh) {
			p_mm->reset_instance_physics_interpolation(e.slot);  // (the slot was taken parked far off: never drawn sliding in from there)
		}
	}
	return out;
}

PackedInt32Array GhostCore::take_all() {
	PackedInt32Array out;
	for (const G &e : g) {
		if (e.slot >= 0) {
			out.push_back(e.slot);
		}
	}
	g.clear();
	return out;
}

PackedInt32Array GhostCore::take_ends() {
	PackedInt32Array out;
	for (int i = 0; i < 3; i++) {
		out.push_back(int32_t(ends[i]));
		ends[i] = 0;
	}
	return out;
}
