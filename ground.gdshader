shader_type spatial;
render_mode cull_disabled;
varying vec3 world_pos;
void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
float hash(vec2 p) {
    return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
float noise2(vec2 p) {
    vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
    vec2 p=world_pos.xz;
    float path_x=2.0*sin(p.y*0.12);
    float road=1.0-smoothstep(1.6,2.6,abs(p.x-path_x)+0.22*(noise2(p*2.0)-0.5));
    float bank=1.0-smoothstep(1.65,2.7,abs(p.y-7.0-1.4*sin(p.x*0.15)));
    float n=noise2(p*0.43)*0.58+noise2(p*2.4)*0.29+noise2(p*12.0)*0.13;
    vec3 grass=mix(vec3(0.085,0.17,0.065),vec3(0.25,0.34,0.15),n);
    vec3 dirt=mix(vec3(0.25,0.16,0.085),vec3(0.47,0.33,0.19),n);
    ALBEDO=mix(mix(grass,dirt,road),mix(dirt,vec3(0.38,0.39,0.28),0.5),bank*0.65);
    ROUGHNESS=0.94;
}
