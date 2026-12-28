shader_type spatial;
// The top stays buried inside the lobe. The free end flexes in the current.
varying float pulse;
void vertex(){
    float h = .5-VERTEX.y;
    float phase = float(INSTANCE_ID)*3.723 + TIME*.57;
    float a = phase + h*6.;
    float bend=h*h*(3.-2.*h);
    VERTEX.xz += bend*(vec2(sin(a),cos(a*.83))*4.2 + h*vec2(cos(phase),sin(phase))*2.65);
    pulse = pow(max(0.,cos(h*7.-TIME*2.1+float(INSTANCE_ID)*.41)),6.);
    VERTEX.xz*=1.+.32*pulse;
}
void fragment(){
    ALBEDO = vec3(.003,.026,.05);
    EMISSION = vec3(.002,.19,.32)*(.063+.92*pulse);
    ROUGHNESS = .31;
}
