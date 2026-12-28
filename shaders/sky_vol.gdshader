shader_type sky;
// SKY QUALITY HIGH (Game.GFX "sky"; the Developer 2026-11-14: "can we upgrade our sky/cloud box significantly, we have
// GPU budget but CPU is tight"): shaders/sky.gdshader with its low deck as volumetric cumulus, ray-marched in the
// sky pass (only the pixels where the sky shows), lit toward the sun; a high cirrus layer, a warmer horizon toward the
// sun, a limb-darkened disc that the clouds really hide. Still no TIME (the radiance map is rebuilt only when the
// weather changes; its cubemap pass is sky.gdshader's cheap tint). The body: shaders/sky.gdshaderinc (VOL_CLOUDS).
#define VOL_CLOUDS
#include "res://shaders/sky.gdshaderinc"
