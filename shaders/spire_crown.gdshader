shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/spire_material.gdshaderinc"
uniform float collapse;
uniform float wound;
uniform float fury;
uniform float clutch;
uniform vec2 focus;
varying vec3 p;
varying vec3 n;

void vertex(){
    p=VERTEX;
    n=NORMAL;
    float breath=sin(1.42*TIME-.023*p.y);
    float weight=smoothstep(12.,208.,p.y);
    float face=smoothstep(465.,575.,p.y);
    VERTEX+=NORMAL*weight*(.9*breath+.38*sin(.084*p.y-3.76*TIME))*(1.-step(4.,UV.x));
    VERTEX.x+=face*(8.*sin(TIME*.53)+focus.x*23.);
    VERTEX.y+=face*(3.*sin(TIME*.82)-5.*wound-119.*collapse-11.*fury);
    VERTEX.z+=face*(4.*breath+29.*fury-11.*wound);
    if(abs(UV.x-3.)<.2){
        float t=TIME*1.65-UV.y*4.+p.x*.055;
        VERTEX.xz+=vec2(cos(t),sin(t*.83))*UV.y*UV.y*29.;
    }
    VERTEX.y*=1.-.26*collapse;
}
void fragment(){
    vec3 slope;
    float type=round(UV.x);
    vec2 shell=h_sample(p/37.,normalize(n),type==0.?1.:2.,slope);
    float grain=shell.x;
    float crest=pow(1.-max(0.,dot(NORMAL,VIEW)),2.);
    float wave=.5+.5*sin(.066*p.y-3.3*TIME+grain*2.);
    vec3 heat=mix(vec3(.09,.47,.6),vec3(1.,.21,.041),clutch);
    vec3 tint=vec3(.009,.022,.032);
    vec3 light=vec3(.003,.013,.021)*(.26+shell.y+wave)+vec3(.009,.047,.069)*crest;
    float bump=.39;
    if(type==0.){
        float stria=.5+.5*cos(21.*UV2.x+4.*grain);
        tint=vec3(.047,.073,.086);
        light=vec3(.012,.064,.085)*(.16+crest+.09*stria+.4*grain)*(.58+.37*wave);
    }else if(type==2.||type==3.){
        light+=heat*(.021*shell.y+.013*wave*wave+fury*.053)*(.43+.82*grain);
    }else if(type>=5.){
        // Asymmetric hoods shadow a cloudy, translucent receptor.
        float id=mod(type-5.,3.);
        vec2 q=UV2-focus*vec2(.19,.10);
        float r=length(q);
        float hood=smoothstep(-.49,.24,q.y+.29*abs(q.x)+.17*(shell.x-.5));
        float aperture=(1.-smoothstep(.69,.98,r))*(1.-.91*hood);
        float fluid=smoothstep(.15,.84,grain+.17*shell.y+.18*wave);
        float breathe=.72+.19*sin(1.25*TIME+id*1.81)+.13*cos(TIME*.55+type);
        vec3 cold=mix(vec3(.004,.041,.094),vec3(.063,.426,.635),fluid);
        vec3 lower=vec3(.16,.74,1.05)*(1.-smoothstep(.014,.19,abs(r-.79)))*max(0.,-q.y);
        light=(mix(cold,heat,clutch*.65)*aperture+lower*.62)*(breathe+fury*.93+clutch*.56);
        light+=vec3(.004,.028,.053)*shell.y;
        bump=.16;
    }
    ALBEDO=tint*(.51+.86*grain)*(1.-.85*collapse);
    EMISSION=(light+heat*wound*.38*shell.y)*(1.-smoothstep(.0,.97,collapse));
    ROUGHNESS=type>=5.?.14:.31+.28*grain;
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*slope*bump);
}
