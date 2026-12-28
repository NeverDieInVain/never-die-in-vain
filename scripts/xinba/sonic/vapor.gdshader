shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform float age : hint_range(0.0,1.0) = 0.0;
uniform float layer = 0.0;
varying float ragged;
void vertex() {
    float u = UV.x;
    float v = UV.y;
    float n = textureLod(turbulence,vec2(3.0*u,v*.33+layer*.37-age*.12),1.0).r;
    float k = smoothstep(0.0,.52,age);
    float width = mix(.64,1.0,k)+age*.23;
    float radius = (1.7+pow(v,.86)*15.6)*width*(1.0+(.04+.24*v)*(n-.5)-layer*.14);
    VERTEX.xy *= radius;
    VERTEX.z = -7.8 + v*(16.0+age*8.0)+(n-.5)*6.2*v + layer*2.2 + age*1.5;
    ragged = n;
}
void fragment() {
    float u=UV.x;
    float v=UV.y;
    vec2 st=vec2(u*4.0,v*.96-age*.51+layer*.41);
    float cloud = texture(turbulence,st).r;
    float billow = texture(turbulence,st*vec2(2.5,3.1)-age*.21).r;
    float curls = texture(turbulence,st*vec2(6.0,3.8)+billow*.13).r;
    float n = .43*cloud+.27*billow+.18*curls+.12*ragged;
    float front = smoothstep(.05,.41,v+.25*(n-.5));
    float back = 1.0-smoothstep(.50,.98,v-(n-.5)*.53+(age*age)*.24);
    float edge = smoothstep(.02,.16,age)*(1.-smoothstep(.31,1.,age));
    float wisps = smoothstep(.16+.17*age,.74,n);
    float density = front*back*edge*(.16+.93*wisps)*(1.0-layer*.39);
    ALBEDO=mix(vec3(.53,.64,.76),vec3(1.15,1.18,1.20),clamp(.25+1.53*(n-.26)+.17*(1.-v),0.,1.));
    ALPHA=clamp(density,0.,.88);
}
