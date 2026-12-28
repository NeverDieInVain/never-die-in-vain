// VoxField: THE VOXEL HIVE'S ROCK in C++ (scripts/voxel_tunnels.gd, scripts/tunnel_nav.gd; perf 2026-12-24).
//
// The distance field's bricks and the floors' columns, and the questions asked of them: the BETA's feet, every round in the
// air, the machines' bodies. Each mirrors its GDScript in voxel_tunnels.gd line for line (doubles where GDScript has
// doubles, Vector3 in float), which stays as the fallback (--voxel-gd, or no dll) and as the check (--voxel-parity).
// The arrays are the script's own, shared (copy on write), never changed after load. What isn't in the field (the sealers)
// stays the script's.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector3.hpp>
#include <godot_cpp/variant/vector3i.hpp>

namespace godot {

class VoxField : public RefCounted {
	GDCLASS(VoxField, RefCounted)

protected:
	static void _bind_methods();

public:
	// Once: the field (its corner, m a voxel, its bricks each way, brick -> data, the data), then the floors.
	bool bind_field(const Vector3 &vo, double vs, const Vector3i &nb, const PackedInt32Array &bidx, const PackedByteArray &bdat);
	bool bind_floors(const Vector2 &fo, double fcs, int64_t fnx, int64_t fnz, const PackedInt32Array &fidx, const PackedFloat32Array &fy, double step);

	double sdf(const Vector3 &p) const;
	Vector3 normal(const Vector3 &p, double h) const;
	// INF off every floor (the script answers with the heightmap's bed).
	double floor_at(const Vector3 &p) const;
	// TunnelNav.floor_q's cell, worked out: its middle's floor, -INF where its corners don't share it.
	double floor_cell(const Vector3 &p) const;
	Vector3 ray(const Vector3 &a, const Vector3 &b) const;
	// VoxelTunnels.collide's share of the rock: the push, zero if clear.
	Vector3 push(const Vector3 &p, double radius, double height) const;
	bool in_column(const Vector3 &p, double radius) const;
	Vector3 out_of_column(const Vector3 &p, double radius) const;
	// TunnelNav._place's fitting of one on the floor (round what stands there) and of a body on a wall (out of the rock).
	Vector3 round_it(const Vector3 &feet, double need) const;
	Vector3 off_wall(const Vector3 &feet, const Vector3 &up) const;

private:
	static constexpr double Q = 0.5;
	static constexpr double FAR_ = 63.5;
	double raw(int64_t ix, int64_t iy, int64_t iz) const;

	Vector3 vo;
	double inv = 0.25;
	int64_t nx = 0, ny = 0, nz = 0; // voxels
	int64_t bx = 0, by = 0, bz = 0; // bricks
	PackedInt32Array bidx_a;
	PackedByteArray bdat_a;
	const int32_t *bidx = nullptr;
	const uint8_t *bdat = nullptr;

	Vector2 fo;
	double fcs = 4.0;
	double step = 7.0;
	int64_t fnx = 0, fnz = 0;
	PackedInt32Array fidx_a;
	PackedFloat32Array fy_a;
	const int32_t *fidx = nullptr;
	const float *fy = nullptr;
};

} // namespace godot
