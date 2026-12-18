shader_type spatial;
render_mode diffuse_burley, cull_disabled;
uniform sampler2D paint_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap_anisotropic;

// 坦克三色迷彩：基于模型局部坐标的 3D 噪声（不随坦克移动而游动）。
uniform vec3 base_color : source_color = vec3(0.36, 0.33, 0.21);
uniform vec3 green_color : source_color = vec3(0.17, 0.23, 0.14);
uniform vec3 brown_color : source_color = vec3(0.31, 0.19, 0.11);
uniform bool panel_finish = false;
uniform float neutralize = 0.0;
uniform float wear : hint_range(0.0,1.0) = 0.0;
uniform float pattern_scale = 1.85;

varying vec3 local_pos;
varying float upward;

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return value_noise(p) * 0.6
		+ value_noise(p * 2.03 + vec3(5.2, 1.3, 7.1)) * 0.3
		+ value_noise(p * 4.10 + vec3(1.7, 9.2, 3.3)) * 0.1;
}

void vertex() {
	local_pos = VERTEX;
	upward = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	vec3 p = local_pos * pattern_scale;
	float n = fbm(p);
	float n2 = fbm(p * 0.85 + vec3(11.3, 4.7, 8.1));
	vec3 col = base_color;
	float green_mask = smoothstep(0.50, 0.56, n);
	float brown_mask = smoothstep(0.54, 0.60, n2) * (1.0 - green_mask * 0.55);
	col = mix(col, green_color, green_mask);
	col = mix(col, brown_color, brown_mask);
	// 局部坐标固定污渍，朝上的漆面更容易积尘。远处淡出细颗粒。
	float grime = fbm(p * 3.0 + vec3(2.0, 5.0, 1.0));
	float detail = 1.0 - smoothstep(0.3, 1.0, length(fwidth(p)) * 24.0);
	float grain = (value_noise(p * 24.0) - 0.5) * detail;
	float dust = smoothstep(0.22, 0.94, upward) * smoothstep(0.26, 0.78, grime);
	col *= 0.78 + 0.38 * grime + 0.17 * grain;
	vec3 original = texture(paint_map, UV).rgb;
	vec3 orm = texture(surface_map, UV).rgb;
	original = mix(original,vec3(dot(original,vec3(0.30,0.59,0.11)))*0.58,neutralize);
	vec3 painted = original * (0.48 + 6.2 * col);
	ALBEDO = mix(painted, vec3(0.27, 0.21, 0.125), 0.18 * dust);
	float soot = smoothstep(0.72 - wear * 0.47, 0.92 - wear * 0.44, grime * 0.55 + n2 * 0.45 + grain * 0.1) * wear;
	ALBEDO = mix(ALBEDO, vec3(0.025, 0.021, 0.018), soot);
	ROUGHNESS = clamp(0.31 + 0.4 * orm.g + 0.18 * grime + 0.14 * dust + 0.16 * grain + soot * 0.22, 0.45, 0.96);
	METALLIC = (0.1 + 0.35 * orm.b) * (1.0 - dust);
	NORMAL_MAP = texture(relief_map, UV).rgb;
	AO = orm.r;
	SPECULAR = 0.32;
	if (panel_finish) {
		vec3 finish = col * (UV.x * 1.45 + 0.03);
		METALLIC = 0.23;
		ROUGHNESS = 0.62 + grain * 0.11;
		if (UV.y > 0.1) {
			finish = vec3(0.84,0.94,1.0)*UV.x*UV.x*0.72;
			METALLIC = 0.54;
			if (UV.y>0.34) {
				finish = UV.y>0.83 ? vec3(0.67,0.028,0.012) : (UV.y>0.58 ? vec3(1.0,0.79,0.49) : vec3(0.025,0.18,0.24));
				ROUGHNESS = 0.15;
				EMISSION = finish * 0.4;
			}
		}
		ALBEDO = mix(finish,vec3(0.024,0.021,0.017),soot);
		AO = 1.0;
		NORMAL_MAP = vec3(0.5,0.5,1.);
	}
}
