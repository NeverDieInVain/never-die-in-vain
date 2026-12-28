shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform sampler2D scene_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float age = 0.;
varying vec2 offset_dir;
void vertex() {
    vec3 d = (MODELVIEW_MATRIX*vec4(VERTEX.xy,0.,0.)).xyz;
    offset_dir = d.xy / max(.01,length(d.xy));
    VERTEX.xy *= (3.8+20.*UV.y)*(.72+age*.63);
    VERTEX.z = -8.5+UV.y*16.0+age*2.;
}
void fragment() {
    float t=UV.y;
    float wave=exp(-pow(abs(t-.51)*7.,2.));
    float edge=smoothstep(.0,.09,age)*(1.-smoothstep(.28,.88,age));
    vec2 p=SCREEN_UV+offset_dir*wave*.005*edge;
    ALBEDO=textureLod(scene_tex,p,0.).rgb+vec3(.026,.038,.043)*wave;
    ALPHA=wave*edge*.82;
}
