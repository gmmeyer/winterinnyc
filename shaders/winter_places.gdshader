shader_type spatial;
render_mode cull_back;

#include "res://shaders/toon.gdshaderinc"

uniform float snow_exposure = 0.0;
uniform float glow = 0.0;
uniform float gloss = 0.0;
uniform float ice = 0.0;

void fragment() {
	vec3 scene = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world = scene + world_offset;
	vec3 normal = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 base = COLOR.rgb;
	float sheen = 0.0;
	if (ice > 0.0) {
		float cut_a = winter_noise(world.xz * mat2(vec2(9.0, 0.4), vec2(-5.0, 1.5)));
		float cut_b = winter_noise(world.xz * mat2(vec2(0.55, 9.0), vec2(1.7, 3.0)));
		float cuts = smoothstep(0.63, 0.92, max(cut_a, cut_b));
		float patches = winter_noise(world.xz * 0.22);
		base *= mix(0.80, 1.14, patches);
		base = mix(base, vec3(0.83, 0.90, 0.95), 0.17 * cuts);
		sheen = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 4.0) * 0.22;
	}
	float snow = 0.0;
	if (snow_exposure > 0.0) {
		snow = snow_amount(normal, world, snow_exposure);
		base = mix(base, snow_color(world), snow);
	}
	ALBEDO = toon_night_albedo(base);
	ROUGHNESS = mix(0.86, 0.24, gloss);
	toon_glint = gloss * (1.0 - snow);
	TOON_AMBIENT(normal, 0.76);
	EMISSION = base * glow * mix(0.04, 1.5, city_lights);
	EMISSION += sheen * mix(vec3(0.45, 0.58, 0.72), vec3(0.19, 0.29, 0.49), night);
	if (city_lights > 0.0) {
		EMISSION += base * city_lights * street_light_at(scene.xz, length(VERTEX)) * 0.24;
	}
}
