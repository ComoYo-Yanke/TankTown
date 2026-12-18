shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley;
varying vec2 patch;

float grain(vec2 p) {
	vec3 k = fract(vec3(p.xyx) * vec3(0.1031,0.1030,0.0973));
	k += dot(k,k.yzx + 33.33);
	return fract((k.x+k.y)*k.z);
}

void vertex(){
	patch = VERTEX.xz;
}

void fragment(){
	float chips = grain(floor(patch*42.0));
	float sand = grain(floor(patch*119.0));
	float rough = grain(floor(patch*16.0));
	float grit = chips*0.48 + sand*0.32 + rough*0.2;
	float mask = smoothstep(0.08,0.86,COLOR.a+0.82*(grit-0.5));
	ALBEDO = COLOR.rgb * (0.18+1.55*grit*grit);
	ROUGHNESS = 1.0;
	SPECULAR = 0.03;
	ALPHA = mask * min(1.0,COLOR.a*2.3);
}
