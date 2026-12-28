shader_type canvas_item;
render_mode unshaded;
uniform float age = 0.;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
void fragment(){
    vec2 p=UV*2.-1.;
    float radius=length(p);
    float a=atan(p.y,p.x)/6.2831853;
    vec2 st=vec2(a*5.,radius*.74-age*.84);
    float n=texture(turbulence,st).r*.61+texture(turbulence,st*vec2(3.,2.)).r*.39;
    float edge=smoothstep(.0,.09,age)*(1.-smoothstep(.29,.97,age));
    float band=exp(-pow(abs(radius-.61-age*.82+n*.16)*4.4,2.0));
    float w=smoothstep(.37,.72,radius)*(.4+.60*band)*edge*smoothstep(.12,.75,n);
    COLOR=vec4(.93,.97,1.,.46*w);
}
