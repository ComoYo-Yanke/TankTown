shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying float opacity;
void vertex() { opacity = INSTANCE_CUSTOM.r; }
void fragment() {
	float x = abs(UV.x-0.5);
	float border = 1.0-smoothstep(0.42,0.50,x);
	float bar = smoothstep(0.08,0.15,abs(UV.y-0.50+0.17*x));
	float seam = smoothstep(0.44,0.50,abs(UV.y-0.5));
	ALBEDO = vec3(0.037,0.024,0.013);
	ALPHA = opacity * border * mix(0.54,1.0,bar) * (1.0-seam*0.5);
}
