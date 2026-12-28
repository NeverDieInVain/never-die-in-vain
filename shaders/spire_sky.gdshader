shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
void vertex(){
    POSITION = vec4(VERTEX.xy,0.000001,1.);
}
float hash(vec2 p){
    vec3 f = fract(p.xyx*vec3(.1031,.1030,.0973));
    f += dot(f,f.yzx+33.33);
    return fract((f.x+f.y)*f.z);
}
float noise2(vec2 p){
    vec2 i=floor(p), u=fract(p);
    u=u*u*(3.-2.*u);
    return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);
}
void fragment(){
    vec3 ray = normalize(mat3(INV_VIEW_MATRIX)*(INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,.001,1.)).xyz);
    float h = max(0.,ray.y);
    float s = max(0.,dot(ray,normalize(vec3(-.76,.62,.35))));
    vec3 haze = mix(vec3(.61,.428,.35),vec3(.061,.104,.224),pow(h,.4));
    vec2 q = ray.xz/(.09+h)*vec2(1.6,2.8);
    float cirrus = .57*noise2(q)+.27*noise2(q*2.7)+.16*noise2(q*6.2);
    haze = mix(haze,vec3(.94,.727,.57),.48*smoothstep(.41,.83,cirrus)*smoothstep(.04,.22,h));
    vec3 sky = haze+vec3(1.,.73,.46)*(.55*pow(s,18.)+3.*pow(s,1400.));
    // Flat salt waste. Only three isolated, wind-eroded remnants break
    // the horizon, with the north-facing one well clear of the spire.
    if(ray.y<.07){
        vec2 dir=normalize(ray.xz);
        float d=min(length(dir-vec2(.6,-.8)),min(length(dir-vec2(-.96,-.28)),length(dir-vec2(.28,.96))));
        float lip=.002+.002*noise2(dir*17.);
        float remnant=0.;
        float facet=0.;
        if(d<.108){
            facet=noise2(dir*87.);
            float flank=1.-smoothstep(.012,.103,d+.011*(facet-.5));
            remnant=flank*flank*(.025+.012*facet+.009*noise2(dir*27.));
        }
        vec3 waste=mix(vec3(.47,.32,.255),vec3(.585,.409,.334),smoothstep(-.08,.001,ray.y));
        vec3 rock=mix(vec3(.25,.175,.146),vec3(.43,.30,.237),facet);
        waste=mix(waste,rock,smoothstep(.001,.041,h)*.72);
        sky=mix(sky,waste,1.-smoothstep(-.0015,.0015,ray.y-lip-remnant));
    }
    ALBEDO = sky;
}
