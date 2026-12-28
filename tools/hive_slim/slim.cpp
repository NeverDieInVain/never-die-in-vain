// tools/hive_slim.py's: one chunk of the voxel hive's mesh made of fewer triangles (meshoptimizer, out of the Godot source on this
// machine), its edge left as it is (the next tile's meets it), then its triangles and vertices in the order a graphics card likes.
#include "meshoptimizer.h"
#include <vector>

extern "C" __declspec(dllexport) size_t slim(const float *pos, const float *attr, size_t attrs, const float *weights, size_t nv,
		const unsigned int *idx, size_t ni, float err_m, unsigned int *out_idx, unsigned int *out_remap, size_t *out_nv, float *out_err) {
	std::vector<unsigned int> a(ni), b(ni);
	size_t n = meshopt_simplifyWithAttributes(a.data(), idx, ni, pos, nv, 12, attr, attrs * 4, weights, attrs, nullptr, 0, err_m,
			meshopt_SimplifyLockBorder | meshopt_SimplifyErrorAbsolute, out_err);
	meshopt_optimizeVertexCache(b.data(), a.data(), n, nv);
	*out_nv = meshopt_optimizeVertexFetchRemap(out_remap, b.data(), n, nv);
	meshopt_remapIndexBuffer(out_idx, b.data(), n, out_remap);
	return n;
}
