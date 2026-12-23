shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/grain.gdshaderinc"

// Terrain weights come from the same row-major cells as the Swift movement grid.
uniform sampler2D terrain : filter_linear,repeat_disable;
uniform sampler2D earth : source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal,filter_linear_mipmap_anisotropic;
uniform bool canyon = false;
varying vec2 p;
void vertex(){
    vec3 w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    p=vec2(w.x,-w.z);
}
vec3 quad(vec2 at, vec2 uv) {
    vec2 a=at+.002+abs(fract(uv*.5)*2.-1.)*.496;
    return texture(earth,a).rgb;
}
void fragment(){
    float cloud=fbm(p*.91);
    float scatter=grain(p*22.);
    float basin=grain(p*.262);
    float fine=hash21(floor(p*118.));
    vec2 uv=p/64.+.5;
    vec4 cells=texture(terrain,uv);
    float edge=(cloud-.5)*.794+(scatter-.5)*.31;
    float road=smoothstep(.276,.692,cells.r-edge);
    float gravel=smoothstep(-.052,.51,cells.r-edge);
    float yard=smoothstep(.237,.73,cells.b-edge);
    float canopy=smoothstep(.167,.718,cells.a-edge);
    float bog=smoothstep(.243,.786,cells.g-edge);
    vec2 lane_uv=(p+vec2(4.42,.922))*.094;
    vec3 concrete=quad(vec2(0),lane_uv)*vec3(.738,.757,.829);
    vec3 loam=quad(vec2(.5,0),p*.211)*vec3(.552,.522,.496);
    vec3 lawn=quad(vec2(0,.5),p*.197+vec2(.4,-.02))*vec3(.56,.701,.432);
    vec3 cracks=quad(vec2(0),mat2(vec2(.582,.814),vec2(-.814,.582))*p*.074);
    concrete=mix(concrete,vec3(.159,.122,.103),.343);
    concrete=mix(concrete,cracks,.147);
    float seam=abs(fract(p.x*.577+.02*cloud)-.5);
    concrete*=.94+.23*cloud-.155*(1.0-smoothstep(.002,.009,seam));
    vec2 block=vec2(p.x*1.34+mod(floor(p.y*2.),2.)*.53,p.y*2.)+.028*cloud;
    vec2 joint=abs(fract(block)-.5);
    vec3 cobbles=mix(cracks,concrete,.526)*(.59+.316*hash21(floor(block))+.281*cloud);
    cobbles*=1.-.349*smoothstep(.462,.508,max(joint.x,joint.y));
    lawn*=.39+1.31*cloud;
    lawn*=1.-.327*canopy;
    vec3 dirt=loam*vec3(1.309,.889,.581);
    float rill=sin((p.x+.072*cloud+.016*scatter)*21.+basin*.994);
    float wet=smoothstep(.424,.597,cloud*.32+.48*basin+.18*scatter-.093*rill);
    vec3 field=dirt*(.621+.158*rill+.476*cloud)*vec3(.873,.832,.782);
    field=mix(field,vec3(.132,.086,.047),wet*.668);
    if(canyon) {
        vec3 sand=mix(quad(vec2(.5,0),p*.132)*vec3(.877,.619,.493),
                      vec3(.329,.158,.072),.398);
        sand=mix(sand,vec3(.42,.254,.137),.328*smoothstep(.331,.621,basin));
        sand*=.61+.635*cloud+.191*scatter;
        lawn=mix(sand,mix(loam,lawn,.42),.431*canopy);
        loam=mix(loam,sand*.91,.627);
        concrete=mix(concrete,vec3(.261,.199,.154),.437);
        field=mix(dirt*.81,vec3(.096,.064,.043),wet*.647);
        cobbles*=vec3(1.248,1.,.864);
    }
    vec3 soil=mix(lawn,cobbles,yard);
    soil=mix(soil,field,bog);
    soil=mix(soil,loam,gravel);
    soil=mix(soil,concrete,road);
    ALBEDO=soil*(.71+.403*basin+.193*scatter+.095*(fine-.28));
    ROUGHNESS=.963-.15*road-wet*bog*.417;
    SPECULAR=.195+.247*wet*bog;
    vec2 a=.002+abs(fract(lane_uv*.5)*2.0-1.0)*.496;
    vec2 nd=texture(bump,a).xy-.5;
    nd.x+=bog*(canyon?.075:.196)*rill;
    NORMAL=normalize((VIEW_MATRIX*vec4(nd.x*.602,1.,nd.y*.602,0.)).xyz);
}
