shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/grain.gdshaderinc"

uniform sampler2D earth : source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D steel : source_color,filter_linear_mipmap_anisotropic;
uniform int finish = 0;
uniform float metal = 0.0;
uniform float rough = .81;
uniform bool armor = false;
uniform float hit = 0.0;
uniform float tread_phase = 0.0;
uniform vec3 blue = vec3(90.,0.,90.);
uniform vec3 red = vec3(90.,0.,90.);
uniform vec2 blue_bore = vec2(0.,1.);
uniform vec2 red_bore = vec2(0.,1.);
uniform vec3 gold = vec3(90.,0.,90.);
uniform vec3 green = vec3(90.,0.,90.);
uniform vec2 gold_bore = vec2(0.,1.);
uniform vec2 green_bore = vec2(0.,1.);
uniform int livery=0;
uniform bool cutaway=false;
varying vec3 scene_pos;

varying vec3 p;
varying vec3 face;
void vertex() {
    p=VERTEX;
    face=NORMAL;
    scene_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    if (finish==5 || finish==6) {
        float bend=finish==5 ? max(0.0,VERTEX.y-.63)*.015 : max(VERTEX.y,.0)*.157;
        VERTEX.x+=bend*(sin(scene_pos.x*2.3+TIME*1.51+scene_pos.z*1.17)+.31*sin(TIME*3.3+p.x));
    }
}
float clearance(vec2 offset, vec2 bore) {
    float t = clamp(dot(offset,bore) / dot(bore,bore),0.,1.);
    return min(length(offset)-.964, length(offset-bore*t)-.241);
}

void fragment() {
    vec3 n=abs(face);
    vec2 uv=n.y>max(n.x,n.z) ? p.xz : (n.x>n.z ? p.zy : p.xy);
    vec3 col=COLOR.rgb;
    float fuzz=grain(uv*39.31);
    float speck=hash21(floor(uv*107.42));
    float weather=grain(uv*4.582);
    float shade=.717+.367*fuzz+.112*speck;
    if (cutaway && scene_pos.y>.091) {
        // Cut away only the crown that projects across a visible tank at this camera angle.
        vec2 deck = scene_pos.xz - vec2(.42334,.8309)*(scene_pos.y-.47);
        float d=min(clearance(deck-blue.xz,blue_bore),clearance(deck-red.xz,red_bore));
        d=min(d,min(clearance(deck-gold.xz,gold_bore),clearance(deck-green.xz,green_bore)));
        if(d<.416 && smoothstep(-.018,.416,d)<.027+fuzz*.958) discard;
    }
    if (finish==9) {
        float bed=scene_pos.y+.072*grain(scene_pos.xz*1.173)+.019*fuzz;
        float streak=grain(vec2(bed*19.,scene_pos.x+scene_pos.z));
        col*=.651+.396*streak+.287*fuzz+.163*speck;
        col*=.731+.318*smoothstep(.012,.447,scene_pos.y);
        col+=vec3(.059,.043,.021)*smoothstep(.49,.87,weather)*(.33+.67*n.y);
    } else if (finish==1 || finish==2 || finish==3) {
        // Rubbed deck, limestone, worn hazard paint.
        vec3 stone=texture(earth,abs(fract(uv*.173+.22)*2.-1.)*.491+.004).rgb;
        float wear=clamp(.17+stone.r*3.31+.361*fuzz+.171*speck,.35,1.63);
        col*=wear*(.75+.341*weather);
        if (finish==1) {
            col*=mix(vec3(.462,.494,.517),vec3(.742,.766,.801),smoothstep(.14,.52,abs(abs(p.z)-.49)));
        } else if(finish==3) {
            if (fuzz*.48+speck*.34+weather*.28<.413) discard;
            col*=1.12;
        }
        if (finish==2) col*=.359+.54*smoothstep(-.39,.32,p.y);
    } else if(finish==4 || finish==8) {
        // Individual striations in the straw and wooden planks.
        col*=.331+.415*grain(uv*vec2(69,5))+.246*speck;
    } else if(finish==5 || finish==6) {
        if(!FRONT_FACING) NORMAL=-NORMAL;
        vec3 up=mat3(VIEW_MATRIX)*vec3(0.,1.,0.);
        NORMAL=normalize(mix(NORMAL,up,.48));
        col*=shade*(finish==5 ? 1.147 : 1.001);
    } else if(armor) {
        // Paint belongs to the commander. Each vehicle can occupy any player slot.
        bool blue_paint=col.b>col.r*1.64 && col.b>col.g*1.35;
        bool red_paint=col.r>col.b*2. && col.r>col.g*1.88;
        if(livery!=0 && (blue_paint || red_paint)) {
            float pigment=blue_paint ? col.b : col.r*.94;
            if(livery==1 && red_paint) col=vec3(.077,.376,1.)*pigment;
            if(livery==2 && blue_paint) col=vec3(1.065,.122,.064)*pigment;
            if(livery==3) col=vec3(1.41,.719,.062)*pigment;
            if(livery==4) col=vec3(.12,.813,.452)*pigment;
        }
        vec2 sample_uv=fract((uv+vec2(p.y,p.z)*.11)*.638+.49)*.487+.006;
        vec3 tex=texture(steel,sample_uv).rgb;
        float grime=clamp(.71+tex.r*.558+speck*.107,.62,1.28);
        col*=grime*shade*.97;
        float chips=smoothstep(.798,.906,speck*.35+fuzz*.38+weather*.27);
        col=mix(col,vec3(.56,.447,.318),chips*.49);
        if (finish==7 && n.x<.54) {
            col*=.84+.33*smoothstep(.4,.65,sin(p.z*81.7+tread_phase));
        }
    } else {
        col*=shade*(.72+.38*weather);
    }
    EMISSION=vec3(0.);
    if(armor) {
        float edge=1.-max(0.,dot(NORMAL,VIEW));
        col=mix(col,vec3(.91,.708,.46),pow(edge,4.)*.29);
        col=mix(col,vec3(dot(col,vec3(.22,.63,.15))),.083);
        if(hit>0.) {
            // Catch the silhouette and exposed metal. Leave the painted
            // flats and the running gear darker behind the flash.
            float rim=smoothstep(.231,.75,edge+.115*(fuzz-.5));
            float weight=.117+rim*(.83+.37*speck);
            if(finish==7) weight*=.37;
            vec3 flare=mix(vec3(1.,.331,.066),vec3(2.25,1.08,.264),rim*rim);
            EMISSION=flare*(hit*weight);
        }
    }
    ALBEDO=col;
    ROUGHNESS=clamp(rough+.154*(fuzz-.5),.18,1.0);
    METALLIC=metal;
    SPECULAR=armor ? .539 : .29;
}
