shader_type spatial;
uniform vec4 paint : source_color = vec4(1.0);
uniform float metal = 0.0;
uniform float rough = 0.8;
uniform int surface_kind = -1;
uniform bool ground_surface = false;
uniform int armor_variant = 0;
uniform sampler2D armor_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D surface_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D terrain_mask : filter_linear, repeat_disable;
uniform sampler2D terrain_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D terrain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D terrain_roughness : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D vegetation_mask : filter_linear, repeat_disable;
uniform sampler2D fog_mask : filter_linear, repeat_disable;
varying vec3 world_position;
varying vec3 object_position;
varying vec3 object_normal;

float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
    vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}

vec3 surface(vec2 uv, int kind) {
    vec2 quadrant=vec2(float(kind%2),float(kind/2))*0.5;
    return texture(surface_atlas,quadrant+vec2(0.004)+fract(uv)*0.492).rgb;
}

void vertex() {
    world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    object_position=VERTEX;
    object_normal=NORMAL;
}

void fragment() {
    vec2 uv=vec2(world_position.x,-world_position.z)/64.0;
    float cell=texture(fog_mask,(floor(uv*64.0)+0.5)/64.0).r;
    float visibility=1.0-max(cell,texture(fog_mask,uv).r);
    vec3 albedo=paint.rgb;
    float roughness=rough;
    if (ground_surface) {
        vec2 ground=world_position.xz;
        vec2 edge_warp=vec2(noise(ground*1.8),noise(ground*1.8+7.1))-0.5;
        vec3 layers=texture(terrain_mask,uv+edge_warp*0.003).rgb;
        float road=smoothstep(0.15,0.85,layers.r);
        float grass=smoothstep(0.15,0.80,layers.g)*(1.0-road);
        float shore=smoothstep(0.15,0.80,layers.b)*(1.0-road);
        vec2 detail_uv=vec2(0.003)+fract(ground/4.0)*0.494;
        vec2 soil_uv=detail_uv+vec2(0.5,0.0);
        vec2 grass_uv=detail_uv+vec2(0.0,0.5);
        vec2 shore_uv=detail_uv+vec2(0.5,0.5);
        vec3 color=mix(texture(terrain_albedo,soil_uv).rgb,texture(terrain_albedo,detail_uv).rgb,road);
        color=mix(color,texture(terrain_albedo,grass_uv).rgb,grass);
        color=mix(color,texture(terrain_albedo,shore_uv).rgb,shore*0.8);
        float macro=0.84+0.26*noise(ground/9.0)+0.09*noise(ground/2.3);
        albedo*=color*macro*1.20;
        vec3 n=mix(texture(terrain_normal,soil_uv).rgb,texture(terrain_normal,detail_uv).rgb,road);
        n=mix(n,texture(terrain_normal,grass_uv).rgb,grass);
        n=mix(n,texture(terrain_normal,shore_uv).rgb,shore*0.8)*2.0-1.0;
        n.xy*=0.5;
        NORMAL=normalize((VIEW_MATRIX*vec4(n.x,n.z,n.y,0.0)).xyz);
        float r=mix(texture(terrain_roughness,soil_uv).r,texture(terrain_roughness,detail_uv).r,road);
        r=mix(r,texture(terrain_roughness,grass_uv).r,grass);
        roughness=mix(r,texture(terrain_roughness,shore_uv).r,shore);
    } else if (surface_kind==0 || surface_kind==1) {
        vec2 ground_uv=world_position.xz/(surface_kind==0 ? 5.5 : 3.5);
        albedo*=surface(ground_uv,surface_kind);
    } else if (surface_kind==2 || surface_kind==3) {
        vec3 weights=pow(abs(object_normal),vec3(4.0));
        weights/=max(0.001,weights.x+weights.y+weights.z);
        vec3 detail=surface(object_position.zy*1.3,surface_kind)*weights.x
                   +surface(object_position.xz*1.3,surface_kind)*weights.y
                   +surface(object_position.xy*1.3,surface_kind)*weights.z;
        albedo*=detail*(surface_kind==3 ? 2.8 : 1.6);
        roughness=clamp(rough+dot(detail,vec3(0.333))*0.2,0.25,1.0);
    } else if (surface_kind==5) {
        // Authored, part-local UVs survive batching and turret/recoil transforms.
        // Keep a texel guard inside each 627px quadrant and use mipmaps at match zoom.
        vec2 quadrant=vec2(float(armor_variant%2),float(armor_variant/2))*0.5;
        vec3 detail=texture(armor_atlas,quadrant+vec2(0.006)+clamp(UV,vec2(0.0),vec2(1.0))*0.488).rgb;
        float tone=sqrt(max(dot(detail,vec3(0.2126,0.7152,0.0722)),0.0));
        if (armor_variant==2) {
            albedo*=mix(0.78,1.12,smoothstep(0.04,0.28,tone));
            roughness=clamp(0.97-tone*0.12,0.91,0.97);
        } else if (armor_variant==1) {
            albedo*=mix(0.72,1.12,smoothstep(0.08,0.48,tone));
            roughness=clamp(0.82-tone*0.25,0.68,0.82);
        } else {
            // Broad paint stays team-colored; only sparse authored chips lose saturation.
            albedo*=mix(0.66,1.08,smoothstep(0.12,0.62,tone));
            float wear=smoothstep(0.62,0.84,tone)*0.07;
            albedo=mix(albedo,vec3(0.42),wear);
            roughness=clamp(0.88-tone*0.18,0.76,0.88);
        }
    } else if (surface_kind==4) {
        vec2 flow=world_position.xz*1.5+vec2(TIME*0.045,TIME*0.09);
        float ripples=noise(flow)*0.65+noise(flow*3.1+vec2(0.0,TIME*0.1))*0.35;
        float glint=pow(max(0.0,sin(world_position.z*15.0+noise(flow)*9.0+TIME)),18.0)*0.018;
        albedo=mix(vec3(0.018,0.10,0.105),vec3(0.055,0.24,0.23),ripples)+vec3(glint);
        roughness=0.3;
    }
    ALBEDO=albedo*visibility;
    METALLIC=metal*visibility;
    SPECULAR=0.4*visibility;
    ROUGHNESS=roughness;
}
