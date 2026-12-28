// CrowdStep: the evacuation's crowds' tick (crowd_step.h; scripts/evac.gd _clump_tick, line for line).
#include "crowd_step.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector3.hpp>

using namespace godot;

void CrowdStep::_bind_methods() {
	ClassDB::bind_method(D_METHOD("step", "list", "pos", "tgt", "fv", "iv", "ok", "env"), &CrowdStep::step);
}

PackedByteArray CrowdStep::step(const PackedInt32Array &p_list, const PackedVector3Array &p_pos, const PackedVector3Array &p_tgt, const PackedFloat64Array &p_fv,
		const PackedInt32Array &p_iv, const PackedByteArray &p_ok, const PackedFloat64Array &p_env) {
	PackedByteArray out;
	const int64_t n = p_list.size();
	out.resize(n);
	if (n == 0) {
		return out;
	}
	uint8_t *act = out.ptrw();
	const int64_t rows = p_pos.size();
	if (p_env.size() < E_N || p_tgt.size() < rows || p_fv.size() < rows * F_N || p_iv.size() < rows * I_N || p_ok.size() < rows) {
		for (int64_t k = 0; k < n; k++) {
			act[k] = A_DEFER; // (the rows aren't what was agreed: every tick the GDScript's)
		}
		return out;
	}
	// (Evac's own buffers: the GDScript holds the only reference, written in place, as the swarm's arrays are)
	Vector3 *pos = const_cast<Vector3 *>(p_pos.ptr());
	const Vector3 *tgt = p_tgt.ptr();
	double *fv = const_cast<double *>(p_fv.ptr());
	const int32_t *iv = p_iv.ptr();
	const uint8_t *ok = p_ok.ptr();
	const int32_t *list = p_list.ptr();
	const double *env = p_env.ptr();
	const double dt = env[E_DT];
	const int64_t frames = int64_t(env[E_FRAMES]);
	const bool player = env[E_PLAYER] != 0.0;
	const double ppx = env[E_PX], ppz = env[E_PZ];
	const bool zoom = env[E_ZOOM] != 0.0;
	const Vector3 zoom_at = Vector3(real_t(env[E_ZAX]), real_t(env[E_ZAY]), real_t(env[E_ZAZ]));
	const Vector3 zoom_fwd = Vector3(real_t(env[E_ZFX]), real_t(env[E_ZFY]), real_t(env[E_ZFZ]));
	const double zoom_cos = env[E_ZCOS];
	const double walk_k = env[E_WALK_K];
	const double mid = env[E_MID], far_d = env[E_FAR];
	const int64_t far_every = int64_t(env[E_FAR_EVERY]);
	const double run = env[E_RUN];
	const double flee_sp = run * 1.1; // (sp = RUN * 1.1)

	for (int64_t k = 0; k < n; k++) {
		const int64_t i = list[k];
		if (i < 0 || i >= rows || ok[i] == 0) {
			act[k] = A_DEFER;
			continue;
		}
		const int32_t *ir = iv + i * I_N;
		double *fr = fv + i * F_N;
		const int32_t st = ir[I_STATE];
		if (st == S_GONE || st == S_LEFT) {
			act[k] = A_DEAD;
			continue;
		}
		if (ir[I_PEOPLE] <= 0 && st != S_STOP) {
			act[k] = A_DEFER; // (nobody left in it: _free_clump)
			continue;
		}
		const int32_t latched = ir[I_LATCHED];
		const Vector3 p = pos[i];
		double cdt = dt;
		// var pd := Vector2(pos.x - player.x, pos.z - player.z).length() if there's a player else 0.0
		const double pd = player ? double(Vector2(real_t(double(p.x) - ppx), real_t(double(p.z) - ppz)).length()) : 0.0;
		double ldt = fr[F_LDT];
		if (latched <= 0 && st != S_FLEE && pd > mid) {
			// Swarm.in_zoom(pos)
			bool in_zoom = false;
			if (zoom) {
				const Vector3 to = p - zoom_at;
				const real_t d = to.length();
				in_zoom = double(d) > 1.0 && double((to / d).dot(zoom_fwd)) >= zoom_cos;
			}
			if (!in_zoom) {
				ldt = ldt + dt;
				if ((frames + i) % (pd > far_d ? far_every : 2) != 0) {
					fr[F_LDT] = ldt;
					act[k] = A_NONE;
					continue;
				}
				cdt = ldt;
			}
		}
		// (from here a deferred tick leaves the row as it was: nothing is written until the tick is known to be this pass's)
		double lat = fr[F_LAT];
		if (latched > 0) {
			lat = lat + cdt * double(latched);
			if (lat >= 1.0) {
				act[k] = A_DEFER; // (the Tank-class on it kill: _crowd_hit)
				continue;
			}
		}
		const double chk = fr[F_CHK] - cdt;
		if (chk <= 0.0) {
			act[k] = A_DEFER; // (its check for BETA close by: _crowd_check, a random draw)
			continue;
		}
		if (st == S_STOP) {
			const int32_t fl = ir[I_FLAGS];
			if ((fl & 1) != ((fl >> 1) & 1)) {
				act[k] = A_DEFER; // (the queue starts or stops milling: drawn again)
				continue;
			}
			fr[F_LDT] = 0.0;
			fr[F_LAT] = lat;
			fr[F_CHK] = chk;
			act[k] = A_NONE;
			continue;
		}
		if (st != S_WALK && st != S_FLEE) {
			act[k] = A_DEFER; // (trapped, or a state this pass doesn't know)
			continue;
		}
		const Vector3 tg = tgt[i];
		const Vector3 to = Vector3(real_t(double(tg.x) - double(p.x)), 0, real_t(double(tg.z) - double(p.z)));
		double sp = fr[F_SPEED] * walk_k;
		double flee_t = fr[F_FLEE];
		uint8_t a = A_WALK;
		if (st == S_FLEE) {
			flee_t = flee_t - cdt;
			sp = flee_sp;
			a = A_FLEE;
			if (flee_t <= 0.0) {
				act[k] = A_DEFER; // (the run ends: its state changes)
				continue;
			}
		} else if (sp >= run) {
			a = A_RUN;
		}
		const real_t tl = to.length();
		if (double(tl) < 4.0) {
			act[k] = A_DEFER; // (at its path's next point: the arrivals)
			continue;
		}
		// var step := to.normalized() * minf(sp * cdt, to.length())
		const double sd = sp * cdt;
		const double mn = sd < double(tl) ? sd : double(tl);
		const Vector3 stp = to.normalized() * real_t(mn);
		pos[i] = p + stp;
		fr[F_YAW] = UtilityFunctions::atan2(-double(stp.x), -double(stp.z));
		fr[F_FLEE] = flee_t;
		fr[F_LDT] = 0.0;
		fr[F_LAT] = lat;
		fr[F_CHK] = chk;
		act[k] = a;
	}
	return out;
}
