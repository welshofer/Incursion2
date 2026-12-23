shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
#include "res://shaders/grain.gdshaderinc"

varying vec2 surface;
void vertex() {
    surface=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment() {
    float radius=COLOR.r;
    float time=TIME*.37;
    float rings=grain((surface-vec2(.0,time*.43))*vec2(22.,16.));
    float crest=sin(radius*19.-6.1*time+2.84*rings);
    float churn=grain((surface+vec2(time*.25,-time))*vec2(46.,36.));
    float band=(1.-smoothstep(.201,.986,radius))*.66+.18;
    float froth=smoothstep(.478,.811,.49*rings+.482*churn+.145*crest);
    ALBEDO=mix(vec3(.21,.461,.45),vec3(.731,.906,.976),churn);
    ALPHA=froth*band*(1.-smoothstep(.84,1.,radius))*(.87+.21*COLOR.g);
}
