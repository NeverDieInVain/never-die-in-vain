shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/spire_material.gdshaderinc"
uniform vec3 jp[65];
uniform vec3 ju[65];
uniform vec3 jv[65];
uniform float clutch;
uniform float tension;
uniform float collapse;
varying vec3 local;
varying float progress;
varying vec3 side_u;
varying vec3 side_v;
void vertex(){
    float u=clamp(VERTEX.y+.5,0.,1.);
    float s=u*64.;
    int i=min(int(s),63);
    float t=s-float(i);
    // Hermite interpolation through the transported frames. Derive the
    // tangent from the same polynomial as the centre, even near the claws.
    vec3 p=jp[i], q=jp[i+1];
    vec3 l=(q-jp[max(i-1,0)])*.5, r=(jp[min(i+2,64)]-p)*.5;
    vec3 b=3.*(q-p)-2.*l-r, a=2.*(p-q)+l+r;
    vec3 centre=p+t*(l+t*(b+t*a));
    vec3 axis=normalize(l+t*(2.*b+t*3.*a));
    vec3 right=normalize(mix(ju[i],ju[i+1],t));
    vec3 up=normalize(cross(axis,right));
    if(dot(up,mix(jv[i],jv[i+1],t))<0.) up=-up;
    right=normalize(cross(up,axis));
    vec2 radial=normalize(VERTEX.xz);
    float phi=atan(radial.x,radial.y)+u*4.2;
    float radius=mix(2.68,.85,pow(u,.62));
    radius+=clutch*tension*.47*smoothstep(.54,.91,u)*(1.-smoothstep(.94,1.,u));
    radius*=1.+.055*sin(u*95.-TIME*3.8)+.034*cos(phi*8.)+.094*tension*sin(18.*u-5.*TIME);
    NORMAL=normalize(radial.x*right+radial.y*up);
    VERTEX=centre+NORMAL*radius*(1.-.82*collapse);
    side_u=right;
    side_v=up;
    local=vec3(radial,u*36.);
    progress=u;
}
void fragment(){
    vec3 slope;
    vec2 pat=h_sample(local*.83,normalize(vec3(local.xy,0.)),2.,slope);
    float phase=atan(local.x,local.y)+progress*4.2;
    float rim=pow(1.-abs(dot(NORMAL,VIEW)),2.);
    float vein=texture(h_skin,vec3(vec2(local.y+.19*local.z,local.x+local.z*.75)*.71,2.)).a;
    float conduit=pow(max(0.,cos(phase*4.+1.4*pat.x+.41*vein)),11.);
    float segment=progress*56.+.28*pat.x+.09*cos(phase*4.);
    float pit=length(vec2(sin(phase*4.)*.95,fract(segment)-.5));
    float cup=(1.-smoothstep(.025,.105,abs(pit-.295)))*smoothstep(.55,.8,progress);
    float wrinkle=pow(.5+.5*cos(6.283*segment),6.);
    float wave=pow(.5+.5*cos(progress*25.-TIME*10.),4.);
    float band=.5+.5*sin(progress*179.+1.8*pat.x+.69*cos(phase*4.));
    vec3 heat=mix(vec3(.052,.52,.59),vec3(.98,.163,.046),clutch);
    ALBEDO=mix(vec3(.007,.012,.022),vec3(.062,.123,.147),pat.x*band);
    EMISSION=vec3(.011,.037,.047)*(.32+.57*band+.84*pat.x)+vec3(.048,.13,.137)*rim
      +heat*(conduit*(.064+.38*tension*wave)+tension*(.05*wave+.071*vein+.055*rim));
    EMISSION=(EMISSION*(.48+.81*pat.x+.37*vein)*(1.-.43*wrinkle)+vec3(.091,.078,.046)*cup)*(1.-collapse);
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*(side_u*slope.x+side_v*slope.y)*.22);
    ROUGHNESS=.26+.3*pat.x;
}
