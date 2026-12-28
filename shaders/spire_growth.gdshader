shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/spire_material.gdshaderinc"
global uniform vec2 origin_xz;
uniform float mill_seconds = -1.;
uniform sampler2DArray detail : repeat_enable, filter_linear_mipmap;
uniform bool miniature = false;
uniform bool exterior = false;
varying vec3 q;
varying vec3 wpos;
varying vec3 norm;
varying float beat;
varying float access;
varying float kind;
varying float burial;
varying float reach;

// UV.y carries two units per moving part. All work is in the rest frame.
// Local X points away from the crusher, local Z points out of its mouth.
varying float blood_flow;
varying float packet;
vec2 swing(vec2 p,float a){
    float s=sin(a), c=cos(a);
    return vec2(p.x*c-p.y*s,p.y*c+p.x*s);
}
float bump(float x){
    float t=1.-clamp(x*x,0.,1.);
    return t*t;
}
void work(inout vec3 v, inout vec3 normal, float part, float weight, float clock,float lane,out float flow_amount,out float is_packet){
    flow_amount=0.;
    is_packet=0.;
    if(part<.5) return;
    float stage=fract(clock+.19);
    float shock=bump((stage-.218)*13.);
    if(part<3.5){
        vec2 arm=v.xy-vec2(0.,82.);
        vec2 dir=arm/max(.001,length(arm));
        float off=.019*dir.x+.017*dir.y;
        float inner=step(1.5,part);
        float t=stage-off-inner*.027;
        float squeeze=smoothstep(.103,.213,t)*(1.-smoothstep(.342,.73,t));
        float opening=1.-squeeze;
        float hinge=smoothstep(.04,.99,weight);
        float twist=hinge*(.33*opening-.096+.025*shock)*mix(1.,-1.,inner);
        float lift=mix(14.,11.,inner)*opening;
        float inset=mix(4.8,8.4,inner)*squeeze;
        float r=max(.6,length(arm)+hinge*(lift-inset));
        v.xy=vec2(0.,82.)+swing(dir,twist)*r;
        v.z+=hinge*(opening*10.-squeeze*5.+2.2*shock);
        normal.xy=swing(normal.xy,twist);
        flow_amount=(.27+.68*shock+.34*squeeze)*hinge;
    }else if(part<4.5){
        // A contraction travels under each packet and tips the ribs
        // towards the next pair. The roots stay embedded in the floor.
        float contact=fract(clock-(210.-v.x)/76.+.5)-.5;
        float push=bump(contact*2.65);
        float free_end=smoothstep(4.,28.,v.y);
        float ramp=smoothstep(125.,221.,-v.x);
        v.y+=ramp*76.*smoothstep(-3.,18.,v.y)+free_end*(8.8*push-2.);
        v.z=v.z*(1.+free_end*(.59*push-.12))+lane*9.*ramp;
        v.x+=free_end*5.1*sin(contact*TAU);
        flow_amount=push*free_end;
    }else if(part>=9.5){
        float j=part-10.;
        float u=fract((clock+j)/6.);
        vec3 local=v-vec3(175.-j*70.,49.,0.);
        float x=210.-456.*u;
        float ramp=smoothstep(125.,221.,-x);
        float eat=smoothstep(.948,.996,u);
        float mass=smoothstep(.008,.078,u)*(1.-eat);
        float y=41.+.046*x+ramp*91.;
        local.yz=swing(local.yz,-u*TAU);
        normal.yz=swing(normal.yz,-u*TAU);
        local*=vec3(1.32+.5*eat,.95-.52*eat,1.03-.4*eat);
        v=vec3(x,y,2.4*sin(19.*u)+lane*9.*ramp)+local*max(.001,mass);
        flow_amount=.46+.39*eat+.1*sin(clock*TAU+j);
        is_packet=1.;
    }else if(part<7.5){
        float h=v.y;
        float wave=.5+.5*sin(clock*TAU-h*.057+v.x*.031);
        float draw=bump((fract(clock+.02-h*.0015)-.43)*4.2);
        float scale=part==6. ? .44 : 1.;
        v+=normal*scale*(1.15*wave+2.4*draw-.72);
        v.y+=h*.023*(wave+draw-.54);
        flow_amount=.19*wave+.75*draw;
    }else{
        float breathe=sin(clock*TAU-v.z*1.8);
        v+=normal*breathe*.028*smoothstep(.04,.33,v.y);
        flow_amount=.12+.1*breathe;
    }
}

void vertex(){
    wpos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    wpos.xz+=origin_xz;
    float part=floor(.5*UV.y+.01);
    float side=step(0.,MODEL_MATRIX[3].x+origin_xz.x);
    float clock=(mill_seconds < 0. ? TIME : mill_seconds)*.25+side*.47;
    float current;
    float cargo;
    work(VERTEX,NORMAL,part,UV.y-part*2.,clock,side*2.-1.,current,cargo);
    blood_flow=current;
    packet=cargo;
    norm=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    if(exterior){
        vec2 anchor=MODEL_MATRIX[3].xz+origin_xz;
        float phase=dot(anchor,vec2(.045,.017));
        float arch=smoothstep(.12,1.3,VERTEX.y);
        VERTEX.xy+=arch*vec2(.085*sin(phase+VERTEX.y*2.7),.08*cos(phase+VERTEX.x*4.));
        wpos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
        wpos.xz+=origin_xz;
    }
    kind=floor(UV.x+.01);
    access=sqrt(clamp(fract(UV.x)/.44,.001,1.));
    reach=smoothstep(-1.23,.26,VERTEX.z);
    burial=miniature ? 0. : 1.-smoothstep(.0,exterior ? .46 : 16.,VERTEX.y);
    q=miniature ? VERTEX*7. : wpos/(packet>.5 ? 9. : 24.);
    beat=.5+.5*sin(TIME*1.38+q.x*2.1+q.y*1.8+wpos.z*.064+float(INSTANCE_ID)*.31);
    if(kind==2.){ VERTEX+=NORMAL*(beat-.5)*(miniature ? .0014 : .42); }
}

void fragment(){
    vec3 n=normalize(norm);
    vec3 eye=normalize(mat3(INV_VIEW_MATRIX)*VIEW);
    if(dot(n,eye)<0.) n=-n;
    float stone=1.-step(.5,kind);
    float muscle=step(1.5,kind)*(1.-step(2.5,kind));
    float nerve=step(3.5,kind);
    float hard=stone+step(2.5,kind)*(1.-nerve);
    float hide=1.-hard-muscle-nerve;
    float soft=nerve+muscle;
    float depth=smoothstep(185.,1170.,-wpos.y);
    vec3 slope;
    vec2 mat=h_sample(q,n,1.-stone+soft,slope);
    vec2 uv=q.xz+q.y*vec2(.47,.83);
    float fleck=texture(h_skin,vec3(uv*4.37,0.)).b;
    float grime=texture(detail,vec3(uv*.29,1.)).r;
    float wear=smoothstep(.25,.78,.31*grime+.52*mat.x+.25*fleck);
    float crust=clamp(burial*(1.24+.64*(grime-.5))+.39*(1.-access)+.15*max(n.y,0.),0.,1.);
    float occ=.22+.78*clamp(access,0.,1.);
    float layer=sin(wpos.y*.34+grime*4.+1.4*sin(.041*wpos.x+.029*wpos.z));
    vec3 earth=mix(vec3(.31,.182,.11),vec3(.026,.103,.155),depth);
    vec3 shell=mix(vec3(.175,.104,.079),vec3(.039,.078,.115),depth);
    vec3 flesh=mix(vec3(.098,.034,.029),vec3(.021,.058,.091),depth);
    vec3 dark=mix(vec3(.045,.021,.022),vec3(.009,.024,.044),depth);
    vec3 vein=mix(vec3(.87,.19,.045),vec3(.035,.58,.9),depth);
    if(exterior) {
        shell=vec3(.205,.11,.068);
        dark=vec3(.083,.044,.03);
        earth=vec3(.355,.211,.125);
    }
    vec3 base=mix(dark,shell,hard);
    base=mix(base,flesh,soft);
    base=mix(base,earth,.49*stone+.34*crust*(1.-.67*soft));
    float pigment=clamp(.22+1.03*mat.x+.37*fleck+.81*(grime-.5),.28,1.56);
    base*=pigment*(.81+.29*wear+.14*layer*(hard+.4*hide));
    vec3 nn=normalize(n+slope*(.61-.25*soft));
    float grazing=1.-clamp(dot(nn,eye),0.,1.);
    grazing=grazing*grazing*grazing;
    float damp=clamp(.73*soft+.39*hide+.23*(1.-crust)+.46*(.6-mat.y),0.,1.);
    float key=max(0.,dot(nn,normalize(vec3(-.76,.62,.35))));
    float high=max(0.,dot(nn,normalize(vec3(.31,.83,-.46))));
    vec3 light;
    if(exterior){
        light=vec3(.17,.19,.31)*(.71+.29*nn.y)+vec3(1.37,1.19,1.03)*key*reach*occ;
    }else{
        light=vec3(.15,.265,.42)*(.44+high*.82)+vec3(.14,.117,.09)*key;
    }
    // Cold spill from the chamber floor wraps the underside of the ribs.
    float hall=(1.-smoothstep(310.,440.,length(wpos.xz-vec2(0.,-2000.))))*(1.-smoothstep(90.,150.,abs(wpos.y+365.)));
    float wrap=.35+.65*max(0.,dot(nn,normalize(vec3(-.29,-.77,.56))));
    vec3 spill=vec3(.007,.052,.098)*(hall+.44*depth)*wrap*occ;
    base=mix(base,vec3(.054,.087,.125)*pigment,.44*hall*(1.-.78*soft));
    vec3 sheen=mix(vec3(.39,.32,.26),vec3(.15,.44,.70),depth)*grazing*occ*damp;
    float vessel=mat.y*(.33+.67*beat)*soft;
    float flare=nerve*(.16+.34*beat)+muscle*(.043+.21*vessel);
    if(exterior) flare*=.33;
    if(miniature) flare=(.19+.21*beat+.45*mat.y)*soft;
    flare+=blood_flow*(.028*hard+.38*soft+.045*hide);
    if(packet>.5){
        // A dark clotted bolus with hotter fissures under the skin.
        vein=vec3(.64,.135,.052);
        base=mix(base,vec3(.16,.047,.031)*pigment,.46);
        flare=(.044+.071*wear+.37*mat.y*mat.y+.043*beat)*(.61+.35*muscle);
    }
    float foot=1.-burial*(.51+.22*(1.-wear));
    ALBEDO=clamp(base*occ*foot,vec3(.001),vec3(1.));
    EMISSION=clamp((base*light*occ+sheen*.077+spill)*foot+vein*flare*(.19+.81*occ),vec3(.0001),vec3(1.));
    ROUGHNESS=clamp(.87-.55*damp+.27*(mat.y-.5)+.13*crust,.19,.98);
    SPECULAR=.29+.19*damp;
    NORMAL=normalize(mat3(VIEW_MATRIX)*nn);
}
