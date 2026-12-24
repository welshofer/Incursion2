shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never, depth_test_disabled;
#include "res://shaders/grain.gdshaderinc"

uniform sampler2D memory : filter_linear, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec2 field_origin=vec2(0.);
uniform bool high_ground=false;
uniform bool all_clear=false;
uniform float vignette = 1.0;

void vertex() {
    POSITION = vec4(VERTEX.xy,1.0,1.0);
}
void fragment() {
    // A fully visible chart without the vignette has zero mist opacity.
    if (all_clear && vignette==0.) { discard; }
    vec4 screen=vec4(SCREEN_UV*2.-1.,textureLod(depth_map,SCREEN_UV,0.).r,1.);
    vec4 view=INV_PROJECTION_MATRIX*screen;
    vec3 world=(INV_VIEW_MATRIX*vec4(view.xyz/view.w,1.)).xyz;
    vec2 surface=vec2(world.x,-world.z)-field_origin;
    vec2 p=surface-vec2(.42334,-.8309)*world.y;
    vec2 tex=mix(p,surface,smoothstep(.64,2.12,world.y)*.78)/64.+.5;
    float m=0.;
    float avg=0.;
    float rim=0.;
    if (!all_clear) {
        m=texture(memory,tex).r;
        rim=m;
        for(int k=0; k<8; k++) {
            float a=float(k)*.785398;
            vec2 unit=vec2(cos(a),sin(a))/64.;
            float shoulder=texture(memory,tex+unit*1.13).r;
            avg+=.078*shoulder+.047*texture(memory,tex+unit*2.42).r;
            rim=min(rim,shoulder);
        }
    }
    vec2 drift=vec2(-.028,.043)*TIME;
    // With both fog terms zero, only the corners can use cloud noise.
    // The four noise weights sum to 1, so .625 + .053 stays below .69.
    // Use squared distance here to keep the corner blend below unchanged.
    vec2 dist=(SCREEN_UV*2.-1.)*vec2(1.,.87);
    float cloud=0.;
    if (m>0. || avg>0. || (vignette!=0. && dot(dist,dist)>.625*.625)) {
        cloud=fbm(p*.712+drift+6.35);
    }
    float fog=smoothstep(.012,.962,m*.418+avg*.827+avg*(cloud-.47)*.327);
    fog=max(fog,smoothstep(.76,.989,m));
    // A roof or crown can extend beyond its visible foundation. Wrap the
    // mist up the silhouette. The Swift mask is unchanged on the ground.
    if(!all_clear && high_ground && world.y>.19){
        float height=smoothstep(.19,1.12,world.y);
        float base=texture(memory,surface/64.+.5).r;
        float anchor=min(rim,base);
        float wide=texture(memory,tex-vec2(.014,.022)).r;
        anchor=min(anchor,mix(anchor,wide,.84*height));
        float cloak=smoothstep(.12,.995,anchor*.738+avg*.527);
        fog=mix(fog,min(fog,cloak),height);
    }
    vec2 edge=abs(SCREEN_UV*2.-1.);
    float corners=smoothstep(.69,1.376,length(edge*vec2(1.,.87))+.053*cloud);
    fog=max(fog,corners*vignette*.89);
    float weight=smoothstep(.21,.987,fog);
    vec3 col=vec3(.01,.016,.024);
    if (weight>0.) {
        float smoke=fbm(p*1.376-drift+vec2(7.9,5.7)+vec2(cloud,.58*cloud));
        vec3 ink=mix(vec3(.036,.065,.081),vec3(.181,.25,.281),smoothstep(.241,.816,cloud*.72+smoke*.379));
        col=mix(col,ink,weight);
    }
    ALBEDO=col*vec3(.17,.202,.215);
    ALPHA=clamp(fog+vignette*.067*length(edge),0.,1.);
}
