shader_type spatial;
render_mode depth_draw_opaque, cull_disabled;
uniform sampler2D fog_mask : filter_nearest, repeat_disable;
instance uniform float life=1.0;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
    float fog=texture(fog_mask,vec2(world.x,-world.z)/64.0).r;
    float bars=step(0.24,fract(UV.y*4.0));
    float edge=smoothstep(0.0,0.15,UV.x)*smoothstep(0.0,0.15,1.0-UV.x);
    ALBEDO=vec3(0.085,0.07,0.045);ROUGHNESS=1.0;
    ALPHA=bars*edge*life*(1.0-fog)*0.45;
}
