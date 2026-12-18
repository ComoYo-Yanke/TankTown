shader_type spatial;
uniform mat4 to_chassis;
uniform mat4 from_chassis;
uniform float travel[12];
uniform vec2 spin;
uniform bool wheel;
uniform vec2 gaps;
varying float gap_distance;
const float axle[6] = float[6](-1.7913,-1.1401,-0.3848,0.3706,1.1259,1.7235);

void vertex() {
	// 蒙皮后转回以米为单位的底盘坐标。轮子刚性转动，链节沿各支点连续弯曲。
	vec3 p = (to_chassis * vec4(VERTEX,1.0)).xyz;
	int side = p.x > 0.0 ? 1 : 0;
	int id = 6 * side;
	float gap = gaps[side];
	gap_distance = gap == 0.0 ? -2.0 : p.z * gap;
	int i = 0;
	for (int j=1; j<6; j++) {
		if (p.z >= axle[j]) { i = j; }
	}
	int k = min(5, i+1);
	float t = clamp((p.z-axle[i])/max(0.01,axle[k]-axle[i]),0.0,1.0);
	if (wheel) {
		int n = t > 0.5 ? k : i;
		bool end = n==0 || n==5;
		float a = spin[side];
		mat2 turn = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
		vec2 offset = p.yz - vec2(end ? 0.46615 : 0.50441,axle[n]);
		p.yz = vec2(0.395+travel[id+n],axle[n]) + turn*offset*1.14;
		vec3 normal = mat3(to_chassis)*NORMAL;
		normal.yz = turn*normal.yz;
		NORMAL = normalize(mat3(from_chassis)*normal);
	} else {
		float bottom = mix(travel[id+i],travel[id+k],t);
		float upper = mix(travel[id],travel[id+5],clamp((p.z-axle[0])/3.5148,0.0,1.0));
		float edge = smoothstep(1.22,1.71,abs(p.z+0.03));
		p.y += mix(bottom,mix(upper*0.32,upper,edge),smoothstep(0.24,0.59,p.y));
	}
	VERTEX = (from_chassis * vec4(p,1.0)).xyz;
}

void fragment() {
	if (!wheel && gap_distance > 1.81) { discard; }
	ALBEDO = wheel ? vec3(0.089,0.094,0.066) : vec3(0.041,0.038,0.028);
	if (!wheel && gap_distance > 1.68) { EMISSION = vec3(0.86,0.15,0.01); }
	METALLIC = wheel ? 0.31 : 0.46;
	ROUGHNESS = 0.77;
}
