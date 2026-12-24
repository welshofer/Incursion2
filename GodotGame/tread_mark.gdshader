shader_type spatial;
render_mode depth_draw_opaque, cull_disabled;
uniform sampler2D fog_mask : filter_nearest, repeat_disable;
uniform float track_time=0.0;
varying float life;
varying vec3 world;
void vertex(){
    life=clamp((INSTANCE_CUSTOM.r-track_time)/3.0,0.0,1.0);
    // Expired slots are recycled in order. Collapse them until reuse.
    if (life<=0.0) VERTEX=vec3(0.0);
    world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
    float fog=texture(fog_mask,vec2(world.x,-world.z)/64.0).r;
    float bars=step(0.24,fract(UV.y*4.0));
    float edge=smoothstep(0.0,0.15,UV.x)*smoothstep(0.0,0.15,1.0-UV.x);
    ALBEDO=vec3(0.085,0.07,0.045);ROUGHNESS=1.0;
    ALPHA=bars*edge*life*(1.0-fog)*0.45;
}
