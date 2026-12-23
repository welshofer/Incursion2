shader_type spatial;
render_mode depth_draw_never;
#include "res://shaders/grain.gdshaderinc"

uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform bool open_water=false;
uniform bool still_water=false;
varying vec2 p;
void vertex() {
    p=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment() {
    float time=TIME*(still_water?.193:.53);
    vec2 q=vec2(p.x,p.y-time*.52);
    vec2 r=vec2(p.x+time*.042,p.y-time*.36);
    float swell=fbm(q*vec2(1.9,2.2));
    float wave=fbm(r*vec2(6.2,16.81)+vec2(swell*2.01,swell*2.4));
    float ripple=grain(q*vec2(10.8,39.9)+vec2(time,.0)+2.6*wave);
    float band=fbm(q*vec2(.616,1.053));
    float glint=smoothstep(.821,.995,ripple*.51+wave*.532);
    vec3 deep=vec3(.003,.027,.029);
    vec3 jade=vec3(.034,.119,.101);
    vec3 col=mix(deep,jade,smoothstep(.25,.941,.55*band+.37*wave+.273*swell));
    col*=.68+.29*ripple+.43*wave;
    col+=vec3(.092,.157,.183)*glint*.81;
    // The opaque depth below the river locates the waterline of each rock and pier.
    float raw=textureLod(depth_map,SCREEN_UV,0.).r;
    vec4 under=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,raw,1.);
    float depth=abs(VERTEX.z-under.z/under.w);
    float shore=open_water?depth:min((1.77-abs(p.x))*.82,depth);
    float foam=(1.-smoothstep(.017,.119,shore)) * smoothstep(.34,.82,ripple*.614+wave*.58);
    float curl=.51+.48*sin(110.*depth-12.*time+8.*swell);
    foam+=.42*curl*(1.-smoothstep(.02,.28,shore))*smoothstep(.48,.916,wave);
    vec3 shine=mix(vec3(.48,.81,.88),vec3(1.0,.582,.13),smoothstep(.05,.43,band-.274));
    float light=exp(-pow(abs(p.x+.054-.21*sin(p.y*.85+swell)) * 2.9,2.0));
    if(open_water) light = smoothstep(.338,.779,band);
    if(still_water) col*=vec3(.94,1.27,1.46);
    float fleck=smoothstep(.648,.852,wave*.537+ripple*.562)*light;
    ALBEDO=mix(col,vec3(.32,.59,.63),clamp(foam,0.,1.));
    EMISSION=.049*col+shine*fleck*.91+vec3(.10,.181,.186)*foam;
    vec3 nw=normalize(vec3((wave-.5)*.46,1.,(ripple-.5)*.25));
    NORMAL=(VIEW_MATRIX*vec4(nw,0.)).xyz;
    ROUGHNESS=.398+.092*wave;
    SPECULAR=.371;
    METALLIC=.202;
    ALPHA=.963;
}
