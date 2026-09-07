shader_type spatial;
uniform vec4 paint : source_color = vec4(1.0);
uniform float metal = 0.0;
uniform float rough = 0.8;
uniform bool textured = false;
uniform sampler2D ground_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fog_mask : filter_linear, repeat_disable;
varying vec3 world_position;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    vec2 uv = vec2(world_position.x, -world_position.z) / 64.0;
    float cell = texture(fog_mask, (floor(uv * 64.0) + 0.5) / 64.0).r;
    float fog = max(cell, texture(fog_mask, uv).r);
    float visibility = 1.0 - fog;
    ALBEDO = paint.rgb * (textured ? texture(ground_texture, UV).rgb : vec3(1.0)) * visibility;
    METALLIC = metal * visibility;
    SPECULAR = 0.5 * visibility;
    ROUGHNESS = rough;
}
