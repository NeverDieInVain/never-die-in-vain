shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/spire_material.gdshaderinc"
uniform vec3 root;
uniform vec3 shoulder;
uniform vec3 bend;
uniform vec3 socket;
uniform vec3 tail;
uniform vec3 arc;
uniform float pull;
uniform float extension;
uniform float width;
varying vec3 tissue;
void vertex() {
    // Two cubics, joined with matching tangents at the moving cut.
    float t=clamp(VERTEX.y+.5,0.,1.);
    bool lead=t>.48;
    float u=lead?(t-.48)/.52:t/.48;
    vec3 a=lead?root:tail;
    vec3 b=lead?shoulder:arc;
    vec3 c=lead?bend:root-(shoulder-root)*.923;
    vec3 e=lead?socket:root;
    float f=1.-u;
    vec3 p=f*f*f*a+3.*u*f*f*b+3.*u*u*f*c+u*u*u*e;
    vec3 d=normalize(f*f*(b-a)+2.*u*f*(c-b)+u*u*(e-c));
    vec3 x=normalize(cross(d,abs(d.y)>.99?vec3(0.,0.,1.):vec3(0.,1.,0.)));
    vec3 y=cross(d,x);
    vec2 r=normalize(VERTEX.xz);
    NORMAL=x*r.x+y*r.y;
    float w=width*(1.75-.71*smoothstep(0.,.5,t)-.78*smoothstep(.55,.98,t));
    w*=1.+.073*sin(t*137.-3.*TIME)+.068*sin(4.*atan(r.x,r.y)+14.*t);
    w*=(1.-smoothstep(.974,1.,t))*(1.+.85*smoothstep(.91,.967,t));
    VERTEX=p+NORMAL*w*extension;
    tissue=vec3(r,t);
}
void fragment() {
    vec3 slope;
    float u=tissue.z;
    vec2 noise=h_sample(vec3(tissue.xy*.7,9.*u),normalize(vec3(tissue.xy,0.)),2.,slope);
    float rings=pow(.5+.5*sin(139.*u+4.*noise.x),4.);
    float rim=pow(1.-abs(dot(NORMAL,VIEW)),2.);
    float belly=smoothstep(-.25,.53,tissue.x+.27*sin(17.*u));
    vec3 skin=mix(vec3(.052,.085,.101),vec3(.35,.064,.033),.14+.86*belly);
    skin=mix(skin,vec3(.78,.37,.131),smoothstep(.89,.961,u));
    ALBEDO=skin*(.53+.67*noise.x+.39*rings);
    ROUGHNESS=.21+.23*noise.x;
    EMISSION=ALBEDO*(.23+.42*rim+.28*pull*rings)+vec3(.52,.16,.016)*smoothstep(.94,.98,u);
}
