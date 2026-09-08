shader_type spatial;
uniform sampler2D fog_mask : filter_linear, repeat_disable;
varying vec3 world_position;
void vertex() { world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
    vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
    vec2 uv=vec2(world_position.x,-world_position.z)/64.0;
    float cell=texture(fog_mask,(floor(uv*64.0)+0.5)/64.0).r;
    float visibility=1.0-max(cell,texture(fog_mask,uv).r);
    // Broad absorbed water marks and a darker foot stay quiet at normal zoom.
    float weather=mix(0.84,1.0,smoothstep(0.15,0.8,noise(world_position.xz*2.2)));
    float foot=mix(0.68,1.0,smoothstep(0.015,0.19,world_position.y));
    ALBEDO=COLOR.rgb*weather*foot*visibility;
    ROUGHNESS=1.0;
    METALLIC=0.0;
    SPECULAR=0.05*visibility;
}
