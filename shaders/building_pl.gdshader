shader_type spatial;
render_mode cull_disabled, specular_disabled;
// PROPS STYLE PAINTERLY's buildings (graphics layer 3, scripts/props_style.gd): building.gdshader's
// faces, surfaces and openings, painted (see building.gdshaderinc's PAINTERLY parts, props_pl.gdshaderinc).
#define PAINTERLY
#include "res://shaders/building.gdshaderinc"
