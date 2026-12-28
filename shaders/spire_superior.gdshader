shader_type spatial;
#include "res://shaders/spire_material.gdshaderinc"
// Retain the Superior's interlocking scales and attack pulse under a
// second layer of branching blood vessels and desiccated shell.
uniform float collapse = 0.;
uniform float wound = 0.;
uniform float pulse = 0.;
varying vec3 p;
varying vec3 n;
void vertex(){
    p=VERTEX*.55;
    n=NORMAL;
    float inhale=.5+.5*cos(TIME*1.16-.019*p.y);
    // The dome encloses solid voxels. Keep its footprint and extinguish
    // the tissue as the sensory stalk retracts into the carapace.
    VERTEX+=NORMAL*(1.-collapse)*(inhale*inhale-.33)*5.*smoothstep(6.,82.,p.y)*(1.-smoothstep(373.,467.,p.y));
}
void fragment(){
    vec3 slope;
    vec2 membrane=h_sample(p/68.,normalize(n),2.,slope);
    vec3 flake;
    vec2 rind=h_sample(p/32.,normalize(n),1.,flake);
    float patch=texture(h_skin,vec3((p.xy+p.zz*vec2(.38,.83))/220.,2.)).b;
    float lit=1.-smoothstep(.09,.96,p.y/478.+.22*(patch-.5)+.055*(rind.x-.5));
    float beat=.5+.5*sin(TIME*1.22-p.y*.025+patch*2.);
    vec2 uv=UV*vec2(42.,17.);
    vec2 d=vec2(uv.x+uv.y,uv.x-uv.y)+vec2(.048*membrane.x,.045*patch);
    vec2 cut=fract(d)-.5;
    vec2 f=abs(cut)*2.;
    float dome=1.-max(f.x,f.y);
    float enamel=smoothstep(.015,.24,dome);
    float tile=fract(sin(dot(floor(d),vec2(17.15,44.32)))*721.57);
    float light=(.11+.34*enamel+.24*dome+.12*tile+.16*membrane.y)*(.76+.65*patch);
    float edge=1.-clamp(dot(NORMAL,VIEW),0.,1.);
    float root=smoothstep(-3.,48.,p.y);
    vec3 bone=mix(vec3(.006,.012,.027),vec3(.036,.203,.254),lit);
    ALBEDO=bone*(.48+.61*rind.x)*(.32+.68*enamel);
    float flush=pow(.5+.5*sin(p.y*.042-TIME*2.23+patch*1.3),5.);
    vec3 blue=mix(vec3(.003,.008,.021),vec3(.034,.38,.44),lit*lit);
    EMISSION=(blue*light*(.71+.39*beat+pulse)+vec3(.018,.119,.145)*flush*membrane.y
          +vec3(.009,.051,.081)*edge*edge)*(.21+.79*root);
    EMISSION=EMISSION*(1.-.98*collapse)+vec3(.28,.083,.049)*wound*pow(membrane.y,2.);
    ALBEDO*=1.-.81*collapse;
    ROUGHNESS=.48-.19*lit+.22*(rind.y-.5);
    vec3 axis=normalize(vec3(n.z,.001,-n.x));
    vec3 bevel=(axis*(cut.x+cut.y)+cross(n,axis)*(cut.y-cut.x))*(1.-dome);
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*(.21*slope+.22*flake+.81*bevel));
}
