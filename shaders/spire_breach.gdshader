shader_type spatial;
render_mode cull_disabled;
// Twelve capillaries split off from the moving coil. Local origin is the
// centre of the machine's chest. Endpoints turn inward at panel seams.
uniform vec3 root[12];
uniform float breach;
varying float wave;
varying float tip;
varying float seam;
vec3 grow(float t, vec3 start, float i){
    float side=mod(i,2.)<.5 ? -1. : 1.;
    float band=floor(i*.5);
    float depth=mod(band,2.)<.5 ? -1. : 1.;
    vec3 joint=vec3(side*2.1,.25,depth*1.5);
    if(band<2.) joint=vec3(side*.79,3.8,depth*.78);
    if(band>3.) joint=vec3(side*1.82,-5.6,depth*.99);
    float curl=sin(t*3.14159);
    vec3 bow=vec3(side*1.9,1.3*cos(i*4.),depth*2.85);
    vec3 reach=mix(start,joint,t);
    reach+=bow*(curl+.6*smoothstep(.66,.92,t)*(1.-smoothstep(.92,1.,t)));
    reach+=vec3(.48*sin(11.*t+i+TIME*3.),.47*sin(9.*t-i-TIME*2.),.37*cos(13.*t+TIME*3.))*curl;
    return reach;
}
void vertex(){
    float i=float(INSTANCE_ID);
    float spread=smoothstep(fract(i*.57)*.43,.72+.28*fract(i*.35),breach);
    float t=spread*UV.y;
    vec3 a=root[INSTANCE_ID];
    vec3 mid=grow(t,a,i);
    vec3 dir=normalize(grow(t+.003,a,i)-grow(t-.003,a,i));
    vec3 u=normalize(cross(dir,abs(dir.y)>.96 ? vec3(1.,0.,0.) : vec3(0.,1.,0.)));
    vec3 v=cross(u,dir);
    vec2 offset=normalize(VERTEX.xz);
    NORMAL=u*offset.x+v*offset.y;
    tip=smoothstep(.83,.97,UV.y);
    wave=pow(.5+.5*cos(t*16.-TIME*9.+i),6.);
    seam=pow(abs(offset.x),7.);
    float r=(.34-.21*t+.13*wave+.15*tip)*smoothstep(0.,.12,spread)*(1.-.91*smoothstep(.97,1.,UV.y));
    VERTEX=mid+NORMAL*r;
}
void fragment(){
    float rim=pow(1.-abs(dot(NORMAL,VIEW)),3.);
    ALBEDO=vec3(.23,.036,.018);
    EMISSION=vec3(.84,.083,.016)*(.14+.7*wave+.57*seam+.34*rim)+vec3(1.65,.52,.073)*tip;
    ROUGHNESS=.32;
}
