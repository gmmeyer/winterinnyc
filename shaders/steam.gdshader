shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/night.gdshaderinc"
#include "res://shaders/winter.gdshaderinc"

varying vec3 scene;
varying float age;
varying float variation;

void vertex() {
	float seed = INSTANCE_CUSTOM.y;
	float length_m = INSTANCE_CUSTOM.z * 15.0;
	float width_m = INSTANCE_CUSTOM.w * 7.0;
	age = fract(TIME * mix(0.21, 0.36, seed) + INSTANCE_CUSTOM.x);
	variation = seed;
	vec3 source = MODEL_MATRIX[3].xyz;
	float wind = sin(TIME * 0.21) * 0.24 + 0.56;
	vec2 drift = vec2(-0.33 + wind, 0.55) * length_m * age * age;
	float wobble = sin(age * 8.0 + seed * 6.28) * age * width_m * 0.2;
	scene = source + vec3(drift.x + wobble, age * length_m, drift.y - wobble);
	float spread = width_m * mix(0.17, 1.0, age);
	VERTEX = (VIEW_MATRIX * vec4(scene, 1.0)).xyz + VERTEX * spread;
	MODELVIEW_MATRIX = mat4(1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float eddies = winter_noise(UV * 4.5 + vec2(variation * 11.0, age * 1.8));
	float detail = winter_noise(UV * 9.0 + variation * 17.0 - age);
	float edge = 1.0 - smoothstep(0.16, 1.0, length(p) + (0.5 - eddies) * 0.48);
	float fade = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.30, 1.0, age));
	float distance_m = length(VERTEX);
	vec3 street = street_light_at(scene.xz, distance_m);
	ALBEDO = mix(vec3(0.70, 0.74, 0.79), vec3(0.13, 0.18, 0.26), night)
			+ street * city_lights * 0.62;
	ALPHA = edge * fade * mix(0.07, 0.30, eddies * 0.76 + detail * 0.24)
			* (1.0 - smoothstep(100.0, 152.0, distance_m));
}
