shader_type spatial;
#include "res://shaders/spire_material.gdshaderinc"
// The same coordinates on both sides of tile seams. Baked channels are AO,
// colonisation, exterior shadow / neural tissue, and shell or grown tissue.
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2DArray detail : repeat_enable, filter_linear_mipmap;
uniform bool shale = false;
uniform bool apron = false;
global uniform vec2 origin_xz;
uniform float mill_seconds = -1.;
varying vec3 p;
varying vec3 n;
varying vec4 mask;
varying float surge;
varying float living;

float badlands(vec2 q){
    float r = length(q);
    float outwards = max(abs(q.x), abs(q.y));
    // A nearly level pan with very shallow wind-scoured swales.
    float roll=sin(q.x*.0015)*cos(q.y*.0011);
    float bank=31.+smoothstep(1960.,3100.,r)*(roll*7.+3.*sin(q.x*.003+q.y*.002));
    return mix(15.,bank,smoothstep(1780.,1870.,outwards));
}

void vertex(){
    if(apron){
        vec2 q = VERTEX.xz;
        VERTEX.y = badlands(q);
        NORMAL = normalize(vec3(VERTEX.y-badlands(q+vec2(10.,0.)),10.,VERTEX.y-badlands(q+vec2(0.,10.))));
    }
    p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
    p.xz += origin_xz;
    n = shale ? normalize(MODEL_NORMAL_MATRIX*NORMAL) : NORMAL;
    mask = (apron || shale) ? vec4(.96,0.,1.,0.) : CUSTOM0;
    // Absolute position keeps neighbouring rock tiles in phase. Leave
    // the navigable floor and plain fixed. The motion is below voxel size.
    living=0.;
    surge=0.;
    if(!shale && !apron && p.y< -236.){
        float depth=smoothstep(236.,1210.,-p.y);
        float wall=1.-smoothstep(.19,.66,n.y);
        float branch=sin(p.x*.024+p.z*.03)+cos(p.z*.019-p.y*.042);
        living=depth*wall*smoothstep(-1.15,1.1,branch+.87*depth);
        float head=TIME*1.62+.036*p.y-.015*p.z+.35*branch;
        float pulse=.5+.5*cos(head);
        surge=pulse*pulse*pulse*pulse;
        float gland=smoothstep(.04,.28,mask.b);
        VERTEX+=n*living*((surge-.27)*(.87+gland*.86)+.21*sin(.72*head));
    }
    if(shale && p.y<4.){ mask = vec4(.84,.1,0.,0.); }
    if(p.y>0. && max(abs(p.x),abs(p.z))>1860.){mask.a=0.;}
}

vec2 seed2(vec2 v){
    vec3 p3 = fract(v.xyx*vec3(.1031,.103,.0973));
    p3 += dot(p3,p3.yzx+33.33);
    return fract((p3.xx+p3.yz)*p3.zy);
}
float drift(vec2 q){
    vec2 i = floor(q);
    vec2 u = smoothstep(vec2(0.),vec2(1.),fract(q));
    return mix(mix(seed2(i).x,seed2(i+vec2(1,0)).x,u.x),
               mix(seed2(i+vec2(0,1)).x,seed2(i+1.).x,u.x),u.y);
}
// The two nearest fracture centres give the width of the fissure between
// catchments. Sample only near a floor, and soften it toward the distance.
vec2 bedrock(vec2 uv){
    vec2 cell = floor(uv);
    vec2 local = fract(uv);
    vec2 d = vec2(5.);
    float shade = .5;
    for(int x=-1; x<=1; x++){
        for(int y=-1; y<=1; y++){
            vec2 off = vec2(float(x),float(y));
            vec2 rand = seed2(cell+off);
            vec2 v = off+.09+.82*rand-local;
            float ds = dot(v,v);
            if(ds<d.x){d.y=d.x;d.x=ds;shade=rand.y;}
            else{d.y=min(ds,d.y);}
        }
    }
    return vec2(sqrt(d.y)-sqrt(d.x),shade);
}

void fragment(){
    vec3 w = pow(abs(n),vec3(4.));
    w /= max(.001,w.x+w.y+w.z);
    vec3 uv = p / 61.;
    vec2 erosion = vec2(drift(p.xz*.0081),drift(p.zx*.0153));
    vec2 bed = mat2(vec2(.72,.69),vec2(-.69,.72))*uv.xz+.54*erosion;
    vec3 stone = texture(albedo_tex,uv.zy).rgb*w.x + texture(albedo_tex,bed).rgb*w.y + texture(albedo_tex,uv.xy).rgb*w.z;
    vec2 plane = p.xz+p.y*vec2(.375,.739);
    float fine = texture(detail,vec3(plane/23.,0.)).r;
    float grit = texture(detail,vec3((p.xy+p.z*vec2(.63,.2))/163.+.27*erosion,1.)).r;
    float grain = texture(detail,vec3((plane+vec2(grit*60.,fine*19.))*.0015,0.)).r;
    float dist = length(VERTEX);
    float ao = .13+.87*mask.r*mask.r;
    float contact = (apron || shale) ? 0. : h_ground(p);
    ao *= 1.-clamp(contact*(.79+.24*(grit-.5)),0.,.88);
    float dusk = smoothstep(.0,.032,mask.g);
    if(mask.g < .065 && !apron){ dusk *= 1.-smoothstep(-67.,8.,p.y); }
    float deep = smoothstep(255.,1410.,-p.y + 72.*(grain-.5));
    float skin_depth = smoothstep(635.,1160.,-p.y);
    float t = dot(stone,vec3(.3,.55,.15));
    float m = clamp(.29 + t*1.33 + (fine-.5)*.61 + (grit-.5)*.88,.07,1.4);
    float strata = p.y*.34 + grit*4. + 1.4*sin(.041*p.x+.029*p.z);
    float bands = sin(strata)*.65 + cos(strata*3.3)*.35;
    vec3 rock = mix(vec3(.47,.31,.204),vec3(.041,.17,.27),deep)*m;
    rock *= .94 + .14*bands + .9*(grain-.5);
    vec3 face = normalize(cross(dFdy(p),dFdx(p)));
    face *= sign(dot(face,n));
    vec3 nn = normalize(mix(n,face,.18+mask.a*.36));
    float edge = pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),2.);
    // Wind scours the ejecta radially. Dust settles on flatter faces.

    float radius = length(p.xz);
    vec2 bearing = p.xz/max(radius,1.);
    float wash = texture(detail,vec3((plane+52.*grain)/907.,1.)).r;
    // Stretch only the pigment around the foot. Fade it before the apron.
    float flute = texture(detail,vec3(bearing*2.7+radius*.00037+.09*grit,0.)).r;
    float silt = (flute-.5)*(1.-smoothstep(380.,1390.,radius));
    float pattern = mix(m,.52+.40*(erosion.x-.5)+.22*(erosion.y-.5),.87*smoothstep(245.,1100.,length(VERTEX)));
    float dust = pattern*.58+grain*.55-.29 + .34*silt + .20*nn.y + .38*(wash-.5);
    vec3 sand = mix(vec3(.126,.066,.042),vec3(.82,.583,.35),smoothstep(.08,.97,dust));
    sand *= (.74+.38*pattern+.032*bands) * mix(.62,1.,smoothstep(390.,1270.,radius));
    if(shale){ sand *= vec3(.45,.48,.59); }
    float shell = smoothstep(.49,.98,mask.a);
    float shelf = smoothstep(.02,.3,mask.a)*(1.-shell);
    float ledge = smoothstep(-.63,.68,sin(strata*.52+1.3*grain));
    sand = mix(sand,vec3(.46,.272,.172)*(.42+.37*m+.27*ledge+.23*bands),shelf);
    float sun = max(0.,dot(nn,normalize(vec3(-.76,.62,.35))))*mask.b;
    vec3 mineral = mix(vec3(.036,.031,.105),vec3(.60,.636,.90),clamp(.14+m*.69+.16*nn.y,0.,1.));
    float soil = (1.-smoothstep(4.,31.,p.y-32.+(wash-.5)*24.)) * smoothstep(470.,910.,radius);
    mineral *= vec3(.81,.78,.77)*(.86+.22*grain);
    mineral = mix(mineral,sand*.81,soil*.74);
    vec3 daylight = mix(sand,mineral,shell)*(vec3(.17,.19,.31)*(.61+.39*nn.y) + sun*vec3(1.76,1.56,1.45));
    daylight += shell*vec3(.22,.30,.47)*(.22*edge + .77*smoothstep(.7,.98,sun))*(1.-soil*.69);
    // Oxidised margins settle into the mineral deposits where shell meets floor.
    float frost = smoothstep(.05,.7,contact)*(.83+.31*grit);
    daylight = mix(daylight,daylight*vec3(.61,.48,.42),frost);
    rock = mix(rock,rock*vec3(.53,.59,.68),frost);
    daylight = mix(daylight*ao,vec3(.51,.36,.30),smoothstep(1150.,3420.,dist)*.78);
    // Deep lobes carry slow waves of light. The B channel here is baked
    // relative to each sac, so bare rock never inherits a glowing seam.
    float beat = .62+.38*sin(TIME*1.41+p.y*.05+p.z*.011);
    float fold = abs(sin(p.x*.26 + p.z*.21 + 3.*grit + 2.*sin(p.y*.22+grain*5.+p.x*.09)));
    float sac = skin_depth*smoothstep(.04,.29,mask.b);
    float membrane = sac;
    float weather = smoothstep(.12,.95,mask.a)*(1.-dusk);
    float close = 1.-smoothstep(190.,570.,dist);
    float tooth = .5;
    float vessels = 0.;
    if(!apron && (close>.005 || weather>.02 || sac>.02)){
        vec3 bump;
        vec2 coat = h_sample(p/24.,nn,2.*step(.03,sac),bump);
        tooth = coat.x;
        float depth_scale = max(close,.41*max(sac,weather));
        nn = normalize(nn+bump*depth_scale*(.37+.25*weather));
        float abrasion = clamp(1.+(coat.x-.49)*(.86+.81*weather),.4,1.48);
        daylight *= mix(1.,abrasion,depth_scale);
        rock *= mix(1.,abrasion,depth_scale);
        membrane *= .13+.19*coat.x+.95*coat.y;
        if (living>.025){
            vec2 tissue_uv=(p.xz+vec2(.72,-.58)*p.y)/112.+.039*erosion;
            float line=texture(h_skin,vec3(tissue_uv,2.)).a;
            vessels=smoothstep(.27,.76,line)*living*max(close,sac);
        }
        fold = mix(fold,coat.x,sac*.68);
    }
    float groove = smoothstep(.06,.49,fold);
    vec3 glow = vec3(.015,.53,1.);
    float lobe = smoothstep(.20,1.,mask.b)*(.44+.56*beat)*(.62+.38*grain);
    vec3 tissue = mix(vec3(.002,.009,.021),vec3(.012,.112,.173),lobe*groove);
    float moist = max(max(deep*.58,sac),vessels);
    rock *= .63+.41*max(0.,nn.y)+.34*max(0.,nn.x)+.16*bands;
    float floor_weight = smoothstep(.56,.93,nn.y)*(1.-smoothstep(260.,650.,dist));
    if(floor_weight>.01 && !shale){
        vec2 strata_uv = mat2(vec2(.074,.034),vec2(-.023,.104))*p.xz;
        vec2 slabs = bedrock(strata_uv+vec2(grit,fine)*.128+.63*grain);
        float fissure = 1.-smoothstep(.009,.052,slabs.x);
        float lip = smoothstep(.02,.06,slabs.x)*(1.-smoothstep(.055,.092,slabs.x));
        float silt_fill = smoothstep(.25,.76,erosion.x+.59*(grit-.5));
        float exposed = (1.-silt_fill*.88)*floor_weight;
        float chips = texture(detail,vec3(p.xz*.209,1.)).r;
        float mineral_value = .62+.76*slabs.y+.68*(chips-.5)-.74*fissure+.24*lip;
        float wet_patch = smoothstep(.56,.77,erosion.y+.58*(grit-.5)+.14*(chips-.5));
        rock *= mix(1.,mineral_value,exposed);
        float sandbar = smoothstep(.40,.77,erosion.y-.26*(chips-.5)+.17*(slabs.y-.5));
        rock += mix(vec3(.128,.078,.038),vec3(.022,.065,.09),deep)*sandbar*exposed;
        rock = mix(rock,vec3(.048,.063,.085)*m,wet_patch*floor_weight*.63);
        moist = max(moist,wet_patch*.85*floor_weight);
        daylight *= mix(1.,mineral_value,.49*exposed);
        fine += (chips-.5)*.66*floor_weight;
    }
    if(shale){rock *= .68+.47*nn.y;}
    ALBEDO = mix(rock,vec3(.014,.056,.086)*fold,sac)*ao*dusk;
    ROUGHNESS = clamp(mix(.92,.33,moist)+.23*(tooth-.5),.21,1.);
    EMISSION = mix(daylight, rock*.103*ao + glow*deep*(.012+.051*groove)*mask.a*beat,dusk)
             + tissue*membrane*(.59+edge*.61)*ao + deep*vec3(.0,.023,.044)*ao;
    // Aerial depth in large halls and backscatter under the hanging organs.
    float works = 1.-smoothstep(210.,368.,length(p.xz-vec2(0.,-1940.)));
    float hatchery = 1.-smoothstep(210.,370.,length(p.xz-vec2(930.,-2010.)));
    float scatter = max(works*(1.-smoothstep(100.,255.,abs(p.y+367.))),
                      hatchery*(1.-smoothstep(125.,310.,abs(p.y+1130.))));
    EMISSION += vec3(.005,.076,.15)*dusk*scatter*(.12+.61*grain+.31*erosion.y)*ao;
    float trough = length(vec2((abs(p.x)-112.)/56.,(p.z+2075.)/160.));
    EMISSION += vec3(.005,.095,.24)*(1.-smoothstep(.21,1.66,trough))*works*dusk*ao;
    EMISSION += vec3(.004,.032,.054)*dusk*smoothstep(80.,400.,dist)*(.3+deep);
    vec3 blood=mix(vec3(.37,.065,.018),vec3(.012,.47,.82),smoothstep(382.,905.,-p.y));
    EMISSION+=blood*(vessels*(.075+.62*surge)+living*surge*(.043+.24*sac))*ao;
    // A brief reflected flush below each press follows the bite.
    if(works>.01 && abs(p.y+411.)<65.){
        float beat_pos=fract((mill_seconds < 0. ? TIME : mill_seconds)*.25+step(0.,p.x)*.47+.19);
        float impact=smoothstep(.13,.23,beat_pos)*(1.-smoothstep(.25,.51,beat_pos));
        EMISSION+=vec3(.126,.032,.012)*impact*ao*(1.-smoothstep(8.,88.,trough*58.));
    }
    // Cut banks give way to organ chambers. Project along both horizontal
    // axes to wrap the relief around bends without switching UVs at corners.
    float bank=(1.-smoothstep(.39,.81,abs(n.y)))*smoothstep(39.,139.,-p.y);
    if(bank>.005 && !shale && !apron){
        float grown=smoothstep(440.,1110.,-p.y+222.*(grain-.48)+91.*(grit-.5));
        float wx=w.x/max(.0001,w.x+w.z);
        vec3 q=p+vec3(erosion.x,grain,erosion.y)*vec3(8.,5.,8.);
        vec4 ax=vec4(0.),az=vec4(0.);
        if(grown<1.){
            ax+=texture(h_skin,vec3(q.zy/87.,3.))*(1.-grown);
            az+=texture(h_skin,vec3(q.xy/87.,3.))*(1.-grown);
        }
        // Striated duct walls lead into the larger rib cages of the
        // hatchery and the core. Keep the warm excavated layer above.
        float vault=max(hatchery,smoothstep(1590.,1790.,-p.y));
        float duct=1.-vault;
        if(grown>0. && duct>0.){
            vec2 span=vec2(176.,143.);
            vec3 skin_q=mix(q,p,.65);
            ax+=texture(h_skin,vec3(skin_q.zy/span,5.))*grown*duct;
            az+=texture(h_skin,vec3(skin_q.xy/span,5.))*grown*duct;
        }
        if(grown>0. && vault>0.){
            vec2 span=vec2(214.,206.);
            ax+=texture(h_skin,vec3(q.zy/span,4.))*grown*vault;
            az+=texture(h_skin,vec3(q.xy/span,4.))*grown*vault;
        }
        vec4 bank_tex=mix(az,ax,wx);
        vec3 cut=vec3((az.r-.5)*(1.-wx),bank_tex.g-.5,(ax.r-.5)*wx);
        nn=normalize(nn+(cut-n*dot(n,cut))*bank*(1.17+grown*.73));
        float relief=bank_tex.b;
        vec3 soil=mix(vec3(.155,.072,.036),vec3(.56,.328,.167),bank_tex.a)*(.18+relief*1.23)*m;
        vec3 cartilage=mix(vec3(.004,.012,.025),vec3(.17,.52,.46),relief*relief);
        float flux=.5+.5*sin(.108*q.y-1.79*TIME+.82*grit);
        vec3 biolight=vec3(.013,.44,.395)*(.046+relief*relief*.48+bank_tex.a*(.28+.43*flux));
        cartilage=mix(cartilage,mix(vec3(.006,.015,.017),vec3(.147,.338,.235),relief),duct);
        biolight=mix(biolight,vec3(.058,.284,.195)*(.018+.43*relief*relief+.32*bank_tex.a*flux),duct);
        ALBEDO=mix(ALBEDO,mix(soil,cartilage*(.65+.51*m),grown)*ao,bank*.89);
        EMISSION=mix(EMISSION,mix(soil*.146,biolight*(.59+.82*m),grown)*ao,bank*.84);
        ROUGHNESS=mix(ROUGHNESS,mix(.97,.37+.33*(1.-relief),grown),bank);
    }
    // Keep the cut banks dark between deposits. The brighter edges stay
    // bound to world-space tissue even when two sections stream independently.
    if(dusk>.01){
        float pool=smoothstep(.16,1.64,sin(.019*p.z+.011*p.y)+cos(.024*p.x-.012*p.z)+.55*(grain-.5));
        float stain=clamp(.46*pool+.87*sac+.42*vessels+.29*scatter,0.,1.);
        EMISSION*=mix(1.,.27+.81*stain,dusk);
        ALBEDO*=mix(1.,.74+.26*stain,dusk);
        EMISSION+=vec3(.007,.145,.175)*membrane*(.28+.78*beat)*ao;
        EMISSION+=vec3(.102,.024,.006)*works*dusk*(1.-smoothstep(.24,1.48,trough))*ao;
    }
    // Subdued backlight at the crown and a soft contact shadow at its foot.
    if(p.y< -1175.){
        float core=(1.-smoothstep(900.,1140.,length(p.xz-vec2(0.,148.))))*smoothstep(1175.,1360.,-p.y);
        float high=smoothstep(-1860.,-1350.,p.y);
        float mist=.5+.39*grain+.38*erosion.x;
        vec3 halo=(p-vec3(0.,-1715.,-591.))/vec3(478.,316.,530.);
        float backlight=1.-smoothstep(.14,1.24,length(halo));
        float under=length(p.xz-vec2(0.,-95.));
        float spill=(1.-smoothstep(57.,283.,under))*(1.-smoothstep(-1990.,-1880.,p.y));
        vec3 reflected=vec3(.002,.14,.16)*backlight*mist+vec3(.001,.019,.026)*high;
        reflected+=vec3(.004,.064,.107)*spill*(.21+.71*grain+.19*beat)*ao;
        EMISSION=mix(EMISSION,EMISSION*(.57-.42*high)+reflected,core);
        float shadow=1.-smoothstep(45.,91.,length(p.xz-vec2(0.,-95.)));
        EMISSION*=1.-.83*shadow*(1.-high)*core;
        ALBEDO*=1.-core*(.26+.41*high+.55*shadow*(1.-high));
    }
    EMISSION *= 1.-.71*contact*dusk;
    FOG = vec4(0.);
    // Match the below-horizon colour of spire_sky before the apron ends.
    // A circular falloff hides the square terrain boundary from high flight.
    if(apron){
        float elevation = (mat3(INV_VIEW_MATRIX)*(-VIEW)).y;
        vec3 dust = mix(vec3(.47,.32,.255),vec3(.585,.409,.334),smoothstep(-.08,.001,elevation));
        float falloff = max(smoothstep(3040.,4930.,length(p.xz)),smoothstep(4600.,6500.,dist));
        FOG = vec4(dust,falloff);
    }
    NORMAL = normalize(mat3(VIEW_MATRIX)*nn + vec3((fine-.5)*.23,(grit-.5)*.27,0.));
}
