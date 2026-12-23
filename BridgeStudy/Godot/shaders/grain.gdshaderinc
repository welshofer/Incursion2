// Coherent noise shared by the broken road edges, river and low clouds.
float hash21(vec2 p) {
    vec3 p3 = fract(p.xyx * vec3(.1031, .1030, .0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float grain(vec2 p) {
    vec2 f = fract(p);
    vec2 i = floor(p);
    vec2 w = f*f*(3.0-2.0*f);
    return mix(mix(hash21(i),hash21(i+vec2(1,0)),w.x),
               mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),w.x),w.y);
}

float fbm(vec2 p) {
    mat2 r = mat2(vec2(1.742,1.018),vec2(-1.018,1.742));
    float v = grain(p) * .51;
    p = r*p + vec2(17.1);
    v += grain(p)*.27;
    p = r*p;
    v += grain(p)*.14;
    return v+grain(r*p)*.08;
}
