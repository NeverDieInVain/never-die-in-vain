SPARE HIVE SPIRE B1 (2026-11-17), saved for another map (the Developer: "send both to meshy, can save one for another map").
concept_B1.png: the GPT concept (from the naval reference, deliverables/hive_map/naval_spire_v2/02_reference.png).
spire-B1_meshy_raw.glb: Meshy image-to-3D, 60k tris, raw (not game-ready).
To use: blender -b --factory-startup --python tools/blender/hive_spire_naval.py -- raw=assets/hive/spare_spire_b1/src/spire-B1_meshy_raw.glb out=assets/hive/<map>/hive_spire_meshy.glb shape=data/zones/<zone>_spire_shape.json
