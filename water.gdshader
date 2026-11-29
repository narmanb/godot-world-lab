shader_type spatial;
render_mode cull_disabled;
varying vec3 world_pos;
void vertex() {
    world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    VERTEX.y+=0.025*sin(VERTEX.x*2.2+TIME*1.3)+0.016*sin(VERTEX.z*3.3-TIME*1.7);
}
void fragment() {
    vec2 p=world_pos.xz;
    float wave=sin(p.x*2.1+p.y*4.0+TIME*1.8)*sin(p.x*0.7-p.y*3.8-TIME);
    float ripple=smoothstep(0.87,0.99,wave);
    ALBEDO=mix(vec3(0.055,0.28,0.32),vec3(0.34,0.64,0.58),ripple*0.65+0.15);
    ROUGHNESS=0.22;
    SPECULAR=0.75;
}
