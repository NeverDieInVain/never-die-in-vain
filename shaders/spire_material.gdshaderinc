// RG tangent slopes, B local pigment, A cuticle roughness or vessel mask.
// The three layers are mineral, worn chitin and living membrane, in order.
uniform sampler2DArray h_skin : repeat_enable, filter_linear_mipmap;
uniform sampler2D h_contact : repeat_disable, filter_linear_mipmap;

vec3 h_weights(vec3 n) {
    vec3 w=n*n;
    w*=w;
    return w/max(.001,w.x+w.y+w.z);
}

vec2 h_sample(vec3 p,vec3 n,float layer,out vec3 slope) {
    vec3 w=h_weights(n);
    vec4 x=texture(h_skin,vec3(p.zy,layer));
    vec4 y=texture(h_skin,vec3(p.xz,layer));
    vec4 z=texture(h_skin,vec3(p.xy,layer));
    vec3 r=vec3(w.y*y.r+w.z*z.r,w.x*x.g+w.z*z.g,w.x*x.r+w.y*y.g)-.5*(1.-w);
    slope=2.*(r-n*dot(n,r));
    return (x*w.x+y*w.y+z*w.z).ba;
}

float h_ground(vec3 p) {
    // Each floor uses its own vertical window to protect overlapping routes.
    if(p.y>4. && p.y<113.) {
        return texture(h_contact,p.xz/4096.+.5).r*(1.-smoothstep(60.,110.,p.y));
    }
    if(abs(p.y+410.)<42.) {
        return texture(h_contact,(p.xz-vec2(0.,-2000.))/960.+.5).g*(1.-smoothstep(8.,42.,abs(p.y+410.)));
    }
    if(abs(p.y+1191.)<48.) {
        return texture(h_contact,(p.xz-vec2(930.,-2000.))/960.+.5).b*(1.-smoothstep(9.,48.,abs(p.y+1191.)));
    }
    if(abs(p.y+1991.)<65.) {
        return texture(h_contact,(p.xz-vec2(0.,-95.))/1536.+.5).a*(1.-smoothstep(12.,65.,abs(p.y+1991.)));
    }
    return 0.;
}
