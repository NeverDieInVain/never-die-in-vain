shader_type spatial;
render_mode cull_disabled;
// PROPS STYLE PAINTERLY's props (graphics layer 3, scripts/props_style.gd): prop_detail.gdshader's
// colours and meshes, painted (prop_detail.gdshaderinc's PAINTERLY parts, props_pl.gdshaderinc); lit per
// pixel with the soft warm / cool light.
#define PAINTERLY
#include "res://shaders/prop_detail.gdshaderinc"
