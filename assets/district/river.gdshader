shader_type spatial;
varying vec2 pos;
void vertex(){ pos = VERTEX.xz; }
void fragment(){
	float ripple = sin(pos.y*9.0 + sin(pos.x*1.7+TIME) + TIME*1.6);
	float wave = cos(pos.y*3.2+pos.x*0.6-TIME*0.9);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(0.045*wave,0.0,0.065*ripple+0.03*wave,0.0)).xyz);
	float edge = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	ALBEDO = mix(vec3(0.038,0.106,0.109),vec3(0.31,0.41,0.47),edge);
	ROUGHNESS = 0.24;
}
