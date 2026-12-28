shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform float split;
uniform float strain;
uniform float opacity;
void vertex(){
    // Flex the seat of the hook, but keep the far ends in the glass.
    float drag=1.-smoothstep(0.,.83,length(VERTEX.xy));
    VERTEX+=vec3(-.105,.029,-.061)*strain*drag;
}
void fragment(){
    float front=split-UV.x;
    float glint=exp(-max(front,0.)*17.);
    float facet=step(1.5,UV.y);
    float line=clamp(UV.y,0.,1.);
    vec3 ice=mix(vec3(.64,.86,.96),vec3(1.,.71,.42),glint);
    ALBEDO=mix(vec3(.001,.005,.009),ice,line);
    if(facet>.5)ALBEDO=mix(vec3(.008,.033,.043),vec3(.27,.51,.57),UV.y-2.);
    float density=mix(.78,.48+.41*glint+.11*strain,line);
    ALPHA=opacity*smoothstep(0.,.046,front)*mix(density,.16+.24*strain+.28*glint,facet);
}
