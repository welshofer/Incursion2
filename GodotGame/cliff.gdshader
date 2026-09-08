shader_type spatial;
// Matte, world-scale stone: no atlas texels or high-frequency grain to shimmer
// when the orthographic camera pulls back. Keep the terrain fog sampling contract.
uniform bool top_surface = false;
uniform sampler2D fog_mask : filter_linear, repeat_disable;
varying vec3 world_position;

float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
    vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() { world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment() {
    vec2 uv=vec2(world_position.x,-world_position.z)/64.0;
    float cell=texture(fog_mask,(floor(uv*64.0)+0.5)/64.0).r;
    float visibility=1.0-max(cell,texture(fog_mask,uv).r);
    vec2 p=world_position.xz;
    float macro=noise(p*0.65);
    vec3 stone;
    if (top_surface) {
        // Weathered cap: broad sediment patches, slightly warmer than the face.
        stone=mix(vec3(0.15,0.115,0.075),vec3(0.24,0.19,0.125),macro);
        stone*=0.96+0.08*noise(p*1.8);
    } else {
        // A few gently warped bedding planes remain legible at gameplay zoom.
        float layer=world_position.y*1.9+noise(p*0.7)*0.62;
        float band=0.5+0.5*sin(layer*6.283185);
        float strata=1.0-smoothstep(0.78,0.97,band);
        stone=mix(vec3(0.125,0.095,0.064),vec3(0.17,0.133,0.086),strata);
        stone*=0.87+0.20*macro;
        stone*=mix(0.70,1.0,smoothstep(0.0,0.65,world_position.y));
    }
    ALBEDO=stone*visibility;
    ROUGHNESS=1.0;
    METALLIC=0.0;
    SPECULAR=0.08*visibility;
}
