shader_type spatial;
render_mode cull_disabled;
varying float tip;
void vertex() {
    tip=clamp(VERTEX.y*2.0,0.0,1.0);
    vec3 origin=(MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz;
    VERTEX.x+=sin(TIME*1.6+origin.x*0.6+origin.z*0.9)*tip*tip*0.11;
}
void fragment() {
    ALBEDO=mix(vec3(0.13,0.26,0.085),vec3(0.44,0.57,0.22),tip)*COLOR.rgb;
    ROUGHNESS=0.95;
}
