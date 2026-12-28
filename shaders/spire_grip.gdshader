shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/spire_material.gdshaderinc"
uniform float tension;
uniform float clutch;
uniform float close_grip;
// Local sensor model only. An engaged tooth stays at its measured
// socket-space end point while the web stretches back towards the wrist.
uniform vec3 anchor;
uniform vec3 stretch;
varying vec3 p;
varying vec3 n;
varying float kind;
varying float row;
void vertex(){
    p=VERTEX;
    n=NORMAL;
    kind=UV.x;
    row=UV.y;
    float flex=smoothstep(-.6,3.92,p.z);
    float splay=mix(.04+.17*tension,-.16,close_grip);
    float curl=.06+.56*close_grip+.037*sin(TIME*4.+p.z);
    VERTEX.x*=1.+splay*flex;
    VERTEX.y+=flex*(.12+curl*p.z*.47)+p.x*p.x*.135*close_grip;
    VERTEX.z-=flex*curl*(p.y+.24);
    if(anchor.z>0.){
        float af=smoothstep(-.6,3.92,anchor.z);
        float bend=.06+.56*close_grip+.037*sin(TIME*4.+anchor.z);
        vec3 offset=vec3(anchor.x*splay*af,af*(.12+bend*anchor.z*.47)+anchor.x*anchor.x*.135*close_grip,-af*bend*(anchor.y+.24));
        float lock=smoothstep(.16,anchor.z-.025,p.z);
        VERTEX+=mix(stretch,-offset,lock);
    }
    NORMAL=normalize(vec3(n.x-.27*p.x*close_grip*n.y,n.y+curl*flex*n.z,n.z-curl*flex*n.y));
}
void fragment(){
    vec3 slope;
    vec2 skin=h_sample(p*1.26,normalize(n),2.,slope);
    float rim=pow(1.-abs(dot(VIEW,NORMAL)),3.);
    float ring=1.-step(.5,abs(kind-2.));
    float throat=ring*smoothstep(.38,.71,row);
    float lip=ring*(1.-smoothstep(.08,.27,abs(.34-row)));
    float hook=step(6.5,kind);
    float fibre=.5+.5*cos(p.z*19.+p.x*3.+5.*skin.x+2.*sin(p.x*7.));
    float veil=smoothstep(-.89,2.5,p.z);
    vec3 heat=mix(vec3(.035,.38,.39),vec3(.94,.16,.051),clutch);
    vec3 flesh=mix(vec3(.009,.031,.042),vec3(.08,.145,.153),veil);
    flesh=mix(flesh,vec3(.235,.064,.056),ring);
    flesh=mix(flesh,mix(vec3(.096,.035,.025),vec3(.71,.62,.454),smoothstep(.34,.83,row)),hook);
    ALBEDO=flesh*(.32+.84*skin.x+.29*fibre)*(1.-throat*.95);
    ALBEDO*=.74+.33*fibre+.12*cos(45.*row+skin.y*3.);
    EMISSION=ALBEDO*(.24+.49*rim+.35*hook)+heat*tension*(.16*lip+.022*fibre+.055*rim+.047*skin.y)*(.61+.56*skin.x)*(1.-throat);
    EMISSION+=vec3(.29,.212,.128)*hook*row*row;
    ROUGHNESS=mix(.31+.26*skin.x,.21,hook);
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX*MODEL_MATRIX)*slope*mix(.24,.04,hook));
}
