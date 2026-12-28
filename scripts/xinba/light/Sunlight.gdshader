shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never, depth_test_disabled;
uniform sampler2D opaque : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform vec3 origin = vec3(0.);
uniform vec3 sun_dir = vec3(-.72,.52,.41);
uniform float day = 1.;
uniform float rain = 0.;
uniform bool nightfall = false;
uniform float clock = 0.;
uniform int quality = 1;
void vertex(){
    POSITION=vec4(VERTEX.xy,1.,1.);
}
// Integrate light in air along the view ray. The samples share a projected
// noise field with the ground shadow so both move with the same wind.
vec2 wind() {
    return vec2(.375,.287)+clock*vec2(.00143,.00048);
}
vec2 project(vec3 x){
    return (x.xz-x.y*sun_dir.xz/max(.22,sun_dir.y))*.000422+wind();
}
float sunlit(vec2 x) {
    float a=textureLod(turbulence,x,.7).r;
    float b=textureLod(turbulence,x*3.4+vec2(.37,.57),.65).r;
    return smoothstep(.265,.715,a*.77+b*.23);
}
float lit_air(vec3 eye,vec3 direction,float dist) {
    vec2 a=project(eye);
    vec2 b=project(eye+direction*min(4100.,dist));
    vec2 diff=b-a;
    float light=0.;
    int steps=quality==2?11:6;
    for(int i=0; i<steps;i++){
        float v=(float(i)+.5)/float(steps);
        float c=textureLod(turbulence,a+diff*(.08+.92*v),2.6).r;
        light+=smoothstep(.405,.65,c);
    }
    return light/float(steps);
}
void fragment(){
    vec2 uv=SCREEN_UV;
    float z=textureLod(depth_map,uv,0.).x;
    vec4 v=INV_PROJECTION_MATRIX*vec4(uv*2.-1.,max(z,0.000001),1.);
    vec3 p=v.xyz/max(v.w,.0000001);
    vec3 dir=mat3(INV_VIEW_MATRIX)*normalize(p);
    float dist=length(p);
    vec3 col=textureLod(opaque,uv,0.).rgb;
    float ndl=max(0.,dot(dir,sun_dir));
    vec3 eye=INV_VIEW_MATRIX[3].xyz+origin;
    vec3 p_world=mat3(INV_VIEW_MATRIX)*p+eye;
    vec3 deriv=cross(dFdx(p_world),dFdy(p_world));
    vec3 normal=deriv*inversesqrt(max(.0000001,dot(deriv,deriv)));
    normal*=sign(dot(-dir,normal));
    float visibility=1.-smoothstep(.03,.92,rain);
    float beam=pow(ndl,22.)+.56*pow(ndl,6.);
    vec3 ray=vec3(1.,.782,.507)*beam;
    float weather=day*(1.-rain*.9);
    // Long coherent occlusion laid out in simulation space, independent of the floating origin.
    if (z>.000002 && dist<12500.0) {
        vec3 pos=p_world;
        vec3 raw_col=col;
        float patch=sunlit(project(pos));
        float cast=weather*smoothstep(15.,108.,dist)*(1.-smoothstep(3950.,10000.,dist));
        col*=mix(vec3(1.),mix(vec3(.54,.67,.822),vec3(1.104,1.064,1.0),patch),cast*.84);
        float haze=weather*(1.-exp(-dist*.00027))*exp(-max(pos.y-130.,0.)*.0007);
        vec3 air=vec3(.306,.487,.715)+ray*.62;
        col=mix(col,air,haze*.39);
        // Mild local contrast only on opaque world detail. Do not sharpen HUD or particle systems.
        if (quality>0 && dist<3200.) {
            vec2 px=vec2(1.45)/VIEWPORT_SIZE;
            vec3 a=textureLod(opaque,uv+vec2(px.x,0.),0.).rgb;
            vec3 b=textureLod(opaque,uv-vec2(px.x,0.),0.).rgb;
            vec3 c=textureLod(opaque,uv+vec2(0.,px.y),0.).rgb;
            vec3 d=textureLod(opaque,uv-vec2(0.,px.y),0.).rgb;
            vec3 delta=raw_col-(a+b+c+d)*.25;
            vec3 limit=max(vec3(.006),col*.112);
            col+=clamp(delta,-limit,limit)*.43;
            // Small wet patches reflect diffuse sky in rainy missions. Keep
            // this local to upward-facing world surfaces.
            if (rain>.15 && dir.y<.0 && normal.y>.55) {
                vec2 xy=pos.xz;
                float pools=textureLod(turbulence,xy*.0095,1.55).r;
                float ripples=textureLod(turbulence,xy*.076+clock*.004,1.).r;
                float sheen=smoothstep(.48,.72,pools*.75+ripples*.25);
                float fresnel=.024+.56*pow(1.-max(0.,-dot(normal,dir)),4.);
                vec3 horizon=mix(vec3(.179,.225,.30),vec3(.345,.421,.55),ripples);
                float f=rain*smoothstep(.68,.94,normal.y)*fresnel*(.37+.9*sheen);
                col=mix(col,horizon,f*(1.-smoothstep(420.,1550.,dist)));
            }
            // Let grazing light pick out plate seams on the nearer metal.
            if (dist<110.) {
                vec3 r=reflect(dir,normal);
                float glint=pow(max(0.,dot(r,sun_dir)),32.);
                float grey=1.-smoothstep(.025,.18,abs(col.g-col.b)+abs(col.r-col.g));
                col+=vec3(1.,.816,.602)*glint*weather*grey*.127*(1.-smoothstep(58.,110.,dist));
            }
        }
        col+=ray*.06*weather*smoothstep(0.,240.,dist);
    } else {
        float blue=clamp(col.b-col.r,0.,1.);
        col*=mix(vec3(1.),vec3(.67,.845,1.075),weather*smoothstep(.015,.22,blue));
        col+=weather*(ray*.152+vec3(.21,.15,.10)*exp(-abs(dir.y)*8.5)*.57);
        // A compact sun core and its aureole only in sky pixels.
        float angle=max(0.,1.-min(1.,ndl));
        float solar=(1.-smoothstep(.000016,.000039,angle))*2.75
            +.68*exp(-angle*124.)+.54*exp(-angle*540.);
        col+=vec3(1.,.815,.599)*solar*day*visibility;
    }
    if (quality>0 && ndl>.36 && visibility>.05 && dist>28. && day>.0) {
        float radiance=lit_air(eye,dir,dist);
        float depth=1.-exp(-min(dist,4200.)*.00127);
        col+=vec3(1.,.82,.608)*depth*day*visibility*pow(ndl,5.)*(.009+.16*radiance);
    }
    // Distant terrain uses custom materials, some of which skip engine fog.
    // Thin, wind-driven banks bridge these to the native near-field volume.
    if (rain>.01) {
        float wet=smoothstep(0.,.92,rain);
        float range=min(dist,5400.);
        float horizon=exp(-abs(dir.y)*4.2);
        float bank=.5;
        if(quality>0) {
            vec2 air_xz=(eye.xz+dir.xz*min(1450.,range*.51))*.00051+wind();
            bank=textureLod(turbulence,air_xz,1.6).r;
            if(quality==2){
                vec2 layer=(eye.xz+dir.xz*min(690.,range*.34))*.00125+wind()*2.4;
                bank=mix(bank,textureLod(turbulence,layer,1.1).r,.36);
            }
        }
        float curtain=mix(.64,1.38,smoothstep(.18,.81,bank));
        float distance_mix=1.-exp(-max(0.,range-21.)*.0025*curtain);
        float luma=dot(col,vec3(.2126,.7152,.0722));
        col=mix(col,vec3(luma),wet*(.44+.39*distance_mix));
        vec3 mist=nightfall?vec3(.017,.022,.029):vec3(.312,.33,.346);
        mist*=.84+.26*bank+.04*ndl;
        float cover=distance_mix*(.24+.74*horizon);
        col=mix(col,mist,wet*cover);
    }
    // Shoulder preserves the warm white of lit paint and protects flashes.
    float y=dot(max(col,vec3(0.)),vec3(.2126,.7152,.0722));
    vec3 steel=mix(vec3(.852,.962,1.11),vec3(1.076,1.015,.932),smoothstep(.028,.605,y));
    col*=mix(vec3(1.),steel,day*.87*(1.-rain));
    col*=1.-.107*dot(uv-.5,uv-.5);
    ALBEDO=max(vec3(0.),col);
    ALPHA=1.;
}

