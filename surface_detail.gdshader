shader_type spatial;
uniform vec4 base_color : source_color = vec4(0.3,0.4,0.2,1.0);
uniform bool bark_style=false;
uniform bool roof_style=false;
varying vec3 wp;
float hash(vec3 p){return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);}
float noise3(vec3 p){
 vec3 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
 vec3 p=wp;
 float detail=noise3(p*5.5)*0.60+noise3(p*16.0)*0.4;
 float pattern=0.0;
 if(bark_style){pattern=smoothstep(0.48,0.76,noise3(p*vec3(10.0,0.7,10.0)));detail=noise3(p*vec3(5.0,0.6,5.0));}
 if(roof_style){pattern=smoothstep(0.83,0.96,fract(p.z*3.0+noise3(p*3.0)*0.1));}
 ALBEDO=base_color.rgb*(0.70+detail*0.48-pattern*0.23);
 ROUGHNESS=0.94;
}