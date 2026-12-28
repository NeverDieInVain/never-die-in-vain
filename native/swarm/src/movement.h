// The ground a creature moves on: the native swarm's movement provider (docs/native_swarm.md, "The tunnels").
//
// The surface swarm's is the heightmap (HeightfieldMover: Terrain.height, as swarm.gd sums it). The step asks the
// provider, never the heightmap, for where a creature stands and which way is up, so the Hive's tunnel swarm
// (scripts/tunnel_swarm.gd / tunnel_nav.gd: floors, walls and ceilings, still GDScript while its design settles)
// can be ported later as data (its own per-creature arrays) plus a provider of its own: the floor of the level a
// creature is on (or the wall / ceiling it clings to) and that surface's normal as its up.
#pragma once

#include <godot_cpp/variant/vector3.hpp>

#include <cstdint>

namespace godot {

class MovementProvider {
public:
	virtual ~MovementProvider() {}
	// The height of the ground under (x, z) for creature id, standing at y. step: _behave's own sum (its road from
	// the float32 _road), else Terrain.height's (the separation's): the two differ in the last bits and each caller
	// keeps its own, bit for bit.
	virtual double ground(int64_t p_id, double p_x, double p_y, double p_z, bool p_step) = 0;
	// The way up where it stands (its body's Y axis). The heightmap's creatures stand upright: (0, 1, 0).
	virtual Vector3 up(int64_t p_id, double p_x, double p_y, double p_z) { return Vector3(0, 1, 0); }
};

} // namespace godot
