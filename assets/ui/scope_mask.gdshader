shader_type canvas_item;
render_mode unshaded;

// 使用游戏画面作镜片底图，中心保持原始屏幕坐标。
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform float aspect = 1.7777778;
uniform float circle_radius = 0.42;
uniform float scope_alpha = 1.0;

float band(float r, float center, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(r - center));
}

void fragment() {
	vec2 axis = vec2(aspect, 1.0);
	vec2 p = (UV - 0.5) * axis / circle_radius;
	float r = length(p);
	float aa = max(fwidth(r), 0.0001);
	vec2 dir = p / max(r, 0.0001);
	float light = clamp(dot(dir, vec2(-0.55, -0.835)), -1.0, 1.0);
	float blend = smoothstep(0.0, 1.0, scope_alpha);
	vec3 col = vec3(0.006, 0.009, 0.008);
	if (r < 1.0 + aa) {
		float edge = smoothstep(0.48, 1.0, r);
		vec2 uv = SCREEN_UV - (UV - 0.5) * (0.019 * edge * edge * blend);
		vec2 shift = dir * SCREEN_PIXEL_SIZE * 1.3 * edge * blend;
		vec3 glass = vec3(texture(scene_color, uv + shift).r, texture(scene_color, uv).g, texture(scene_color, uv - shift).b);
		glass = max(vec3(0.0), (glass - 0.45) * 1.035 + 0.45);
		glass *= vec3(0.959, 1.0, 0.929);
		glass *= 1.0 - 0.24 * edge - 0.57 * smoothstep(0.87, 1.005, r);
		float sheen = pow(max(light, 0.0), 6.0) * edge * edge;
		glass += vec3(0.052, 0.10, 0.085) * sheen;
		glass += vec3(0.011, 0.028, 0.023) * band(r, 0.96, 0.004, 0.023);
		col = mix(glass, col, smoothstep(0.988, 1.0, r));
	}
	// 分层压圈、倒角高光和外侧消光槽。
	float brushed = 0.5 + 0.5 * cos(r * 720.0);
	float bevel = 0.5 + 0.5 * light;
	vec3 metal = vec3(0.85, 0.94, 0.91);
	col += metal * (0.027 + brushed * 0.021 + bevel * 0.029) * band(r, 1.05, 0.045, aa);
	col += metal * (0.08 + 0.26 * bevel) * band(r, 1.012, 0.0021, aa);
	col += metal * (0.04 + 0.11 * (1.0 - bevel)) * band(r, 1.085, 0.003, aa);
	col += metal * (0.025 + 0.055 * bevel) * band(r, 1.113, 0.006, aa);
	COLOR = vec4(col, blend);
}
