shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/spire_material.gdshaderinc"
uniform vec3 root;
uniform vec3 shoulder;
uniform vec3 bend;
uniform vec3 socket;
uniform float width = 0.45;
uniform float pull;
uniform float extension = 1.;
uniform float terminal = 0.;
varying vec3 tissue;
void vertex(){
    float u=clamp(VERTEX.y+.5,0.,1.);
    float f=1.-u;
    vec3 p=f*f*f*root+3.*u*f*f*shoulder+3.*u*u*f*bend+u*u*u*socket;
    vec3 d=normalize(f*f*(shoulder-root)+2.*u*f*(bend-shoulder)+u*u*(socket-bend));
    vec3 x=normalize(cross(d,abs(d.z)>.987?vec3(0.,1.,0.):vec3(0.,0.,1.)));
    vec3 y=cross(d,x);
    vec2 radial=normalize(VERTEX.xz);
    NORMAL=x*radial.x+y*radial.y;
    float ring=sin(u*59.+2.2*sin(6.*u)-3.*TIME);
    float w=width*(1.09-.12*u-.13*terminal*u+.08*ring+.092*cos(3.*atan(radial.x,radial.y)-6.*u));
    if(width<.22)w*=extension*(1.-smoothstep(.18,.99,u)*.78+.19*smoothstep(.92,.984,u))*(1.-.93*smoothstep(.974,1.,u));
    VERTEX=p+NORMAL*w;
    tissue=vec3(radial,u*7.);
}
void fragment(){
    vec3 grad;
    vec2 skin=h_sample(tissue*.66,normalize(vec3(tissue.xy,0.)),2.,grad);
    float streak=.5+.5*sin(11.*atan(tissue.x,tissue.y)+tissue.z*1.82+2.*skin.x);
    float wave=pow(.5+.5*sin(tissue.z*5.-TIME*6.),5.);
    float rim=pow(1.-abs(dot(NORMAL,VIEW)),2.);
    vec3 flesh=mix(vec3(.012,.031,.039),vec3(.12,.19,.19),skin.x);
    if(width<.22) flesh=vec3(.152,.032,.024)*(.55+skin.x);
    ALBEDO=flesh*(.69+.31*streak);
    EMISSION=ALBEDO*(.23+.56*rim)+vec3(.86,.136,.033)*(.042+.175*wave)*pull*streak*streak;
    if(width<.22)EMISSION+=vec3(.87,.22,.035)*pull*smoothstep(6.14,6.94,tissue.z);
    ROUGHNESS=.23+.25*skin.x;
}
