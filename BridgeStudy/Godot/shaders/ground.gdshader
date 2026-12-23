shader_type spatial;
#include "res://shaders/grain.gdshaderinc"

uniform sampler2D earth : source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal,filter_linear_mipmap_anisotropic;
varying vec2 p;

void vertex() {
    vec3 w = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    p=vec2(w.x,-w.z);
}
vec3 quad(vec2 at, vec2 uv) {
    // Mirrored tiling with a one-texel inset avoids atlas seams.
    vec2 a = at + .002 + abs(fract(uv*.5)*2.0-1.0)*.496;
    return texture(earth,a).rgb;
}
void fragment() {
    float lateral=abs(p.x+(p.x<0.0 ? 4.74 : (p.y<0.0 ? -5.63 : -9.41))) - 1.32;
    float d=min(abs(p.y)-1.975,lateral);
    float cloud=fbm(p*.91);
    float scatter=grain(p*22.0);
    float edge=d+.79*(cloud-.5)+.302*(scatter-.5);
    float verge=smoothstep(-.20,.13,edge);
    float grass=smoothstep(-.11,.43,edge);
    vec2 road_uv=(p+vec2(4.42,.922))*.094;
    vec3 concrete=quad(vec2(0),road_uv)*vec3(.738,.757,.829);
    vec3 loam=quad(vec2(.5,0),p*.211)*vec3(.552,.522,.496);
    vec3 lawn=quad(vec2(0,.5),p*.197+vec2(.4,-.02))*vec3(.56,.701,.432);
    lawn*=.39+1.31*cloud;
    vec3 cracks=quad(vec2(0),mat2(vec2(.582,.814),vec2(-.814,.582))*p*.074);
    concrete=mix(concrete,vec3(.159,.122,.103),.343);
    concrete=mix(concrete,cracks,.147);
    float seam=abs(fract(p.x*.577+.02*cloud)-.5);
    concrete*=.94+.23*cloud-.155*(1.0-smoothstep(.002,.009,seam));
    float lane=smoothstep(.087,.428,abs(abs(p.y)-.51)) * (1.0-verge);
    vec3 base=mix(mix(concrete*(.922+.082*lane),loam,verge),lawn,grass);
    ALBEDO=base*(.73+.42*grain(p*.271)+.21*scatter);
    ROUGHNESS=mix(.817,.972,verge);
    SPECULAR=.195;
    vec2 a=.002+abs(fract(road_uv*.5)*2.0-1.0)*.496;
    vec2 nd=texture(bump,a).xy-.5;
    vec3 world_normal=normalize(vec3(nd.x*.52,1.0,nd.y*.52));
    NORMAL=normalize((VIEW_MATRIX*vec4(world_normal,0.)).xyz);
}
