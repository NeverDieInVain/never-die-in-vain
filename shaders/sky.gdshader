shader_type sky;
// The mission sky at SKY / WEATHER FX MEDIUM and HIGH (scripts/weather.gd; LOW keeps Godot's
// ProceduralSkyMaterial, the original look). One pass, no TIME (a sky shader that reads TIME has its
// radiance map rebuilt every frame): the clouds drift by the global cloud_drift, which Weather moves
// each frame without touching this material, so the reflections' radiance is rebuilt only when the
// weather itself changes (the cubemap pass draws the sky without its cloud detail, just their tint).
//
//   - the gradient: top, horizon (= the fog colour, so the land fades into it), the ground below
//   - cloud layers on flat decks above the camera (2 at MEDIUM, 3 + a domain warp at HIGH): a low
//     cumulus / overcast deck, a thin mid layer, high wisps; lit tops, dark bellies (storm), a
//     silver rim toward the sun; dissolving into the haze at the horizon
//   - the sun: a hot disc (HDR: the glow catches it) and a soft halo, dimmed behind the clouds
//   - war smoke: a few columns rising on the horizon, leaning with the wind, a fire's glow at the foot
//   - lightning (global wx_flash): the sky and the cloud bellies lit from within round the strike

// (The body: shaders/sky.gdshaderinc, shared with shaders/sky_vol.gdshader.)
#include "res://shaders/sky.gdshaderinc"
