shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
#include "res://shaders/grain.gdshaderinc"

instance uniform vec4 shade : source_color = vec4(1.);
instance uniform float seed = 0.0;
void vertex() {
    vec3 center = (MODELVIEW_MATRIX * vec4(0.,0.,0.,1.)).xyz;
    vec2 size = vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
    POSITION=PROJECTION_MATRIX*vec4(center+vec3(VERTEX.xy*size,0.),1.);
}
void fragment() {
    float v=fbm(UV*5.1+vec2(seed+TIME*.27,TIME*-.563));
    float edge=1.-smoothstep(.09,.52,length(UV-.5)+.213*(v-.47));
    ALBEDO=shade.rgb*(.64+.843*v);
    ALPHA=shade.a*edge*(.41+.73*v);
}
