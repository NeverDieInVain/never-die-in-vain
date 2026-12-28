// SwordRibbon: the sword trail's mesh (scripts/sword_trail.gd _draw) built in C++ (docs/half_rate.md).
//
// The same ribbon, point for point: the samples joined by a Catmull-Rom curve (sub steps between each), rows across it, each
// point coloured by its row's brightness and its strength. Here every point once, with indices, where the script gave the
// ImmediateMesh six a square one call at a time: ~1.8 ms a frame for each machine with a cut going through.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/color.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

namespace godot {

class SwordRibbon : public RefCounted {
	GDCLASS(SwordRibbon, RefCounted)

protected:
	static void _bind_methods();

public:
	// inn / tips: each sample's inner edge and tip; k its strength; rows: (along the blade, brightness). The surface's arrays
	// (Mesh.ARRAY_VERTEX, _COLOR, _INDEX) for ArrayMesh.add_surface_from_arrays, triangles; [] with fewer than 2 samples.
	Array build(const PackedVector3Array &p_inn, const PackedVector3Array &p_tips, const PackedFloat32Array &p_k, const PackedVector2Array &p_rows, int p_sub,
			const Color &p_body, const Color &p_edge);
};

} // namespace godot
