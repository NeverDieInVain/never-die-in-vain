// SwordRibbon: the sword trail's mesh (sword_ribbon.h).
#include "sword_ribbon.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

using namespace godot;

void SwordRibbon::_bind_methods() {
	ClassDB::bind_method(D_METHOD("build", "inn", "tips", "k", "rows", "sub", "body", "edge"), &SwordRibbon::build);
}

static inline Vector3 cr(const Vector3 &p0, const Vector3 &p1, const Vector3 &p2, const Vector3 &p3, float t) {
	const float t2 = t * t;
	return 0.5f * ((2.0f * p1) + (-p0 + p2) * t + (2.0f * p0 - 5.0f * p1 + 4.0f * p2 - p3) * t2 + (-p0 + 3.0f * p1 - 3.0f * p2 + p3) * t2 * t);
}

Array SwordRibbon::build(const PackedVector3Array &p_inn, const PackedVector3Array &p_tips, const PackedFloat32Array &p_k, const PackedVector2Array &p_rows, int p_sub,
		const Color &p_body, const Color &p_edge) {
	Array out;
	const int n = int(p_tips.size());
	const int nr = int(p_rows.size());
	if (n < 2 || nr < 2 || p_sub < 1 || p_inn.size() != n || p_k.size() != n) {
		return out;
	}
	const Vector3 *inn = p_inn.ptr();
	const Vector3 *tips = p_tips.ptr();
	const float *k = p_k.ptr();
	const Vector2 *rows = p_rows.ptr();
	const int m = (n - 1) * p_sub + 1; // points along it
	PackedVector3Array v;
	PackedColorArray c;
	PackedInt32Array ix;
	v.resize(m * nr);
	c.resize(m * nr);
	ix.resize((m - 1) * (nr - 1) * 6);
	Vector3 *vw = v.ptrw();
	Color *cw = c.ptrw();
	int32_t *iw = ix.ptrw();
	int at = 0;
	for (int j = 0; j < m; j++) {
		const int i = j / p_sub < n - 1 ? j / p_sub : n - 1;
		const float t = float(j - i * p_sub) / float(p_sub);
		Vector3 a = inn[i];
		Vector3 b = tips[i];
		float s = k[i];
		if (i < n - 1) {
			const int i0 = i > 0 ? i - 1 : 0;
			const int i3 = i + 2 < n ? i + 2 : n - 1;
			a = cr(inn[i0], inn[i], inn[i + 1], inn[i3], t);
			b = cr(tips[i0], tips[i], tips[i + 1], tips[i3], t);
			s = k[i] + (k[i + 1] - k[i]) * t;
		}
		for (int r = 0; r < nr; r++) {
			const float br = rows[r].y;
			Color q = p_body.lerp(p_edge, br * br);
			q.a = br * s;
			vw[at] = a.lerp(b, rows[r].x);
			cw[at] = q;
			at++;
		}
	}
	int w = 0;
	for (int j = 0; j < m - 1; j++) {
		for (int r = 0; r < nr - 1; r++) {
			const int32_t p00 = j * nr + r, p01 = p00 + 1, p10 = p00 + nr, p11 = p10 + 1;
			iw[w++] = p00;
			iw[w++] = p10;
			iw[w++] = p11;
			iw[w++] = p00;
			iw[w++] = p11;
			iw[w++] = p01;
		}
	}
	out.resize(13); // (Mesh.ARRAY_MAX)
	out[0] = v; // ARRAY_VERTEX
	out[3] = c; // ARRAY_COLOR
	out[12] = ix; // ARRAY_INDEX
	return out;
}
