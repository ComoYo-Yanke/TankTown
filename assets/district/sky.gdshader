shader_type sky;

float hash(vec2 p) {
	vec3 p3 = fract(p.xyx * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float cloud(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.0),f.x),f.y);
}
void sky() {
	vec3 d = EYEDIR;
	vec3 haze = vec3(0.75,0.77,0.73);
	float y = max(0.0,d.y);
	vec3 base = mix(haze,vec3(0.105,0.255,0.45),pow(y,0.46));
	if (d.y > 0.0) {
		vec2 p = d.xz / (y+0.06) * vec2(1.4,2.3);
		float n = cloud(p)*0.5 + cloud(p*2.12)*0.27 + cloud(p*4.5)*0.15 + cloud(p*9.5)*0.08;
		vec3 cloud_color = mix(vec3(0.45,0.51,0.54),vec3(1.1,1.04,0.94),n);
		base = mix(base,cloud_color,smoothstep(0.42,0.71,n)*smoothstep(0.01,0.15,y));
		if (LIGHT0_ENABLED) {
			float sun = max(dot(d,LIGHT0_DIRECTION),0.0);
			base += vec3(1.0,0.83,0.54) * (pow(sun,13.0)*0.38+smoothstep(0.99989,0.99998,sun)*3.0);
		}
	}
	COLOR = mix(vec3(0.13,0.14,0.13),base,smoothstep(-0.19,0.0,d.y));
}
