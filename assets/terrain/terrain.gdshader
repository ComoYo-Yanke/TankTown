shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic;
varying vec3 wp;
varying vec2 streets;
varying float trail;

void vertex(){
	wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	streets = COLOR.rg * 16.0;
	trail = COLOR.b * 8.0;
}

float stripe(float dist, float radius, float pixel){
	return 1.0 - smoothstep(radius, radius + pixel, abs(dist));
}

void fragment(){
	vec2 p = wp.xz;
	float dist = min(streets.x, streets.y);
	float along = streets.x < streets.y ? p.x : p.y;
	vec2 rotated = mat2(vec2(0.8,-0.6), vec2(0.6,0.8)) * p;
	vec3 grit = texture(soil, rotated / 4.0).rgb;
	vec3 turf = texture(grass,p / 6.0).rgb;
	float patch = texture(grass,rotated / 38.0).g;
	vec3 meadow = turf * vec3(0.71,0.93,0.51) * (0.72 + patch * 1.7);
	vec3 land = mix(meadow, grit, clamp(0.18 + patch * 0.55 - wp.y * 0.015, 0.0, 0.74));
	// 河岸与耕地
	float bank = 1.0 - smoothstep(14.0, 19.0, abs(p.y+140.0)+patch*3.0);
	land = mix(land, grit * 0.73, bank);
	vec2 plots = abs(vec2(abs(p.x)-81.0, abs(p.y-184.0)-23.0));
	float field = 1.0 - smoothstep(0.0, 2.5, max(plots.x-48.0,plots.y-13.0)+patch);
	float rows = cos(p.x * 7.6) * (1.0-smoothstep(0.16,0.6,fwidth(p.x)));
	land = mix(land, grit * vec3(1.3,1.06,0.73) * (1.0+0.24*rows),field);
	vec2 block = abs(p) - vec2(46.0,44.0);
	float town = 1.0 - smoothstep(-2.0,6.0,max(block.x,block.y)+patch*3.0);
	float depot = 1.0 - smoothstep(0.0,5.0,max(abs(p.x-188.0)-48.0,abs(p.y-17.0)-108.0));
	vec3 slab = texture(concrete,p / 5.0).rgb * vec3(0.65,0.63,0.57);
	float edge = 1.0 - smoothstep(5.2,7.6,dist+patch*2.0);
	land = mix(land,grit,edge);
	land = mix(land,slab,max(town,depot));
	// 草间土路与两道较深的车辙。
	float bare = 1.0 - smoothstep(2.2,3.7,trail+patch*1.5);
	float rut = 1.0 - smoothstep(0.22,0.68,abs(trail-1.28)+grit.r*0.2);
	land = mix(land,grit*vec3(1.06,0.87,0.65)*(1.0-0.42*rut),bare*(0.66+0.34*rut));
	vec3 paving = texture(asphalt,p/4.2).rgb;
	float wear = texture(concrete,rotated / 8.0).r;
	paving *= (0.62+wear*0.5) * (1.0-0.2*stripe(abs(dist-2.3)-0.8,0.20,0.42));
	float aa = clamp(fwidth(dist),0.005,0.18);
	float junction = smoothstep(5.0,5.4,max(streets.x,streets.y));
	float marks = stripe(dist-4.42,0.055,aa);
	float dash = stripe(dist,0.075,aa) * step(3.2,mod(along,6.0));
	float paint = junction * smoothstep(0.02,0.42,wear) * (1.0-smoothstep(0.09,0.4,fwidth(dist)));
	paving = mix(paving,vec3(0.89,0.81,0.63),marks*paint*0.8);
	paving = mix(paving,vec3(0.93,0.61,0.17),dash*paint);
	float road = 1.0 - smoothstep(4.92,5.12,dist + 0.14*wear);
	ALBEDO = mix(land,paving,road);
	ROUGHNESS = mix(0.96,0.78,road);
	SPECULAR = 0.23;
}

