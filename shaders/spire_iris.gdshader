shader_type spatial;
#include "res://shaders/spire_material.gdshaderinc"
render_mode cull_disabled;
// A continuous, double-sided sphincter. V runs from the reverse lip,
// through the throat, to the forward lip. U runs around the muscle.
instance uniform float gape = 0.;
instance uniform float maturity = 0.;
instance uniform float phase = 0.;
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2DArray detail : repeat_enable, filter_linear_mipmap;
varying vec4 tissue;
varying vec3 coord;
varying float pressure;

void vertex(){
    float t = abs(UV.y);
    float a = UV.x * TAU;
    float loose = smoothstep(.015,.99,gape);
    // Double contraction travelling inwards. Taper to zero at the cut
    // lip on a breached seal, keeping the cleared opening unobstructed.
    float cycle=TIME*1.54+phase+4.2*t+.15*sin(a*3.);
    float swell=.5+.5*cos(cycle);
    float echo=.5+.5*cos(cycle-1.37);
    pressure=(swell*swell*swell+.38*echo*echo*echo*echo)*(1.-.78*loose);
    float breath=(pressure-.40)*.049*(1.-loose);
    float pleats = mix(9.,14.,step(.54,maturity));
    float wave = a*pleats + .91*sin(3.*a+phase) + 1.22*t+.52*sin(5.*a+phase+t*4.);
    float crest = .5+.5*cos(wave);
    float ridge = pow(crest,.56);
    float tendon = pow(.5+.5*cos(2.*wave+1.8*t),3.);
    float pinch = 1.-smoothstep(.07,.44,t);
    float turn = .18*(pressure-.36)*(1.-smoothstep(.0,.81,t)) + a + (1.-t)*(1.12-.68*loose)+.04*sin(4.*a+phase);
    vec2 spoke = vec2(cos(turn),sin(turn));
    float throat = loose*(.736+.033*ridge);
    float r = mix(throat,1.46,t);
    float corrugation = .022*sin(6.*a+phase)+.035*cos(3.*a+1.6*t);
    r *= 1.+corrugation-(pressure-.39)*.16*(1.-loose)*(1.-smoothstep(.0,.73,t));
    vec2 xy = r*spoke;
    xy.x *= 1.-.54*pinch*(1.-loose);
    xy.y *= 1.+.37*pinch*(1.-loose);
    xy.y -= .142*loose*(1.-t);
    float rim = smoothstep(.44,.59,t+.13*crest)* (1.-smoothstep(.63,.94,t));
    float lip = exp(-pow(abs((t-.135)*9.),2.));
    float h = .038 + .093*ridge + .026*tendon + lip*(.14+.066*ridge)
            + .159*rim*crest + .06*sin(t*PI) + breath;
    h *= smoothstep(0.,.078,t)*(1.-.33*loose);
    VERTEX = vec3(xy,h*sign(UV.y));
    coord = vec3(spoke*r,h*sign(UV.y));
    tissue = vec4(ridge,rim,lip,tendon);
}

void fragment(){
    vec3 face = normalize(cross(dFdy(VERTEX),dFdx(VERTEX)));
    if(dot(face,VIEW)<0.){face=-face;}
    float ridge = tissue.x;
    float rim = tissue.y;
    float lip = tissue.z;
    float t = abs(UV.y);
    vec2 q = coord.xy + .28*coord.z;
    vec3 clay = texture(albedo_tex,q*2.17).rgb;
    float grain = texture(detail,vec3(q*4.6,0.)).r;
    float pulp = texture(detail,vec3(q*1.3,1.)).r;
    vec4 skin = texture(h_skin,vec3(q*3.2,2.));
    vec4 scale = texture(h_skin,vec3(q*4.1,1.));
    float growth = smoothstep(.13,.83,maturity);
    float shell = smoothstep(.43,.64,t+ridge*.17+.11*(pulp-.5));
    float fibre = .5+.5*sin(468.*t+19.*pulp+9.*ridge+5.*grain);
    float wet = .5+.5*cos(112.*ridge+29.*pulp+9.*grain);
    vec3 flesh = mix(vec3(.29,.075,.055),vec3(.075,.052,.146),growth);
    vec3 chitin = mix(vec3(.47,.334,.225),vec3(.148,.235,.325),growth);
    vec3 body = mix(flesh*(.56+.33*fibre+.11*wet),chitin*(.72+clay*1.4),shell);
    float relief = .17+.72*ridge+.23*tissue.w+.36*rim;
    float shade = smoothstep(.012,.114,t)*relief*(.38+grain*1.21);
    shade *= 1.-.79*smoothstep(.39,.68,t);
    body *= 1.-shell*.23*smoothstep(.36,.75,pulp+.3*fibre);
    vec3 edge = mix(vec3(.83,.56,.37),vec3(.59,.84,.99),growth);
    body += edge*(.09*lip+.21*rim)*pow(ridge,3.);
    float beat = .31+1.52*pressure;
    float vessel = 1.-smoothstep(.015,.091,abs(ridge-.28+.26*(pulp-.5)));
    float sparks = smoothstep(.42,.7,grain+.18*tissue.w);
    vec3 blood = mix(vec3(1.,.207,.04),vec3(.038,.76,1.),growth);
    float seam = (vessel*(.15+.85*sparks)+.27*lip*ridge)*smoothstep(.02,.09,t)*(1.-smoothstep(.42,.79,t));
    vec4 coat = mix(skin,scale,shell);
    shade *= .47+.88*coat.b+.15*scale.b;
    body = mix(body,vec3(.054,.067,.083)*(.5+coat.b),shell*.28);
    ALBEDO = body*shade*(.91+.26*pressure);
    EMISSION = body*shade*(.16+.17*max(0.,face.y)) + blood*(seam*(.08+.41*beat)+skin.a*shade*.53*beat);
    vec3 ripple=mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX)*vec3(coat.rg-.5,0.);
    NORMAL = normalize(face+.63*ripple/max(.01,length(MODEL_MATRIX[0].xyz))+vec3(grain-.5,pulp-.5,0.)*.13);
    ROUGHNESS = mix(.31,.72,shell)+.23*(coat.b-.5);
    SPECULAR = .44;
}
