shader_type spatial;
render_mode cull_disabled;
uniform sampler2D facade:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D wounds:filter_nearest,repeat_disable;
uniform vec3 unit_scale;
uniform int column=0;
uniform float level=9999.0;
uniform bool upper=false;
varying vec3 lot;
void vertex(){lot=VERTEX*unit_scale;}
float hash2(vec2 v){
 vec3 a=fract(v.xyx*vec3(.1031,.11369,.13787));
 a+=dot(a,a.yzx+19.19);
 return fract((a.x+a.y)*a.z);
}
void fragment(){
 vec3 c=texture(facade,UV).rgb;
 float grain=hash2(floor(vec2(lot.x+lot.z,lot.y)*3.));
 float gap=lot.y-level;
 if((upper && gap<0.)||(!upper && gap>=0.))discard;
 float soot=1.-smoothstep(.1,2.3,abs(gap)+grain*.87);
 if(column>0){
  for(int i=0;i<4;i++){
   vec4 w=texelFetch(wounds,ivec2(column,i),0);
   if(w.w>.01){
    float d=distance(lot,w.xyz)/w.w;
    soot=max(soot,1.-smoothstep(.54,1.28,d+grain*.21));
   }
  }
 }
 if(!FRONT_FACING){NORMAL=-NORMAL;c*=.28;}
 ALBEDO=mix(c,vec3(.026,.021,.017)*(.4+grain),soot);
 ROUGHNESS=mix(.43,.9,soot);
}
