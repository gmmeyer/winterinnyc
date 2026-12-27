shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

#include "res://shaders/night.gdshaderinc"

void fragment() {
	float fresnel = pow(1.0 - abs(dot(NORMAL, VIEW)), 4.0);
	float streak = smoothstep(0.62, 0.92, sin((UV.x + UV.y * 0.28) * 22.0));
	ALBEDO = mix(vec3(0.49, 0.65, 0.75), vec3(0.18, 0.26, 0.34), night)
			+ 0.20 * streak;
	ALPHA = 0.095 + fresnel * 0.32 + streak * 0.028;
}
