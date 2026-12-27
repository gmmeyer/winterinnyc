// Cold-air breath vapour puffs exhaled from the mouth on a natural breathing
// cycle. Driven deterministically by TIME + per-instance phase so it costs
// almost nothing across dozens of pedestrians and respects day/dusk/night
// lighting without glowing in the dark.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, skip_vertex_transform;

#include "res://shaders/night.gdshaderinc"

// (cycle_period_s, phase_offset_s, strength, random_seed)
instance uniform vec4 breath_params = vec4(3.8, 0.0, 1.0, 0.5);

varying vec2 v_uv;
varying float v_age;
varying float v_seed;
varying vec3 v_world_pos;

float b_hash(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float b_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(b_hash(i), b_hash(i + vec2(1.0, 0.0)), u.x),
		mix(b_hash(i + vec2(0.0, 1.0)), b_hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	float puff_idx = COLOR.r * 4.0;
	float base_rot = COLOR.g * TAU;
	float size_mul = 0.75 + COLOR.b * 0.55;
	float lateral = (COLOR.a - 0.5) * 2.0;

	float period = max(breath_params.x, 1.5);
	float cycle = fract((TIME + breath_params.y) / period);
	float lag = puff_idx * 0.055;
	float age = (cycle - lag) / 0.40;

	v_uv = UV;
	v_age = age;
	v_seed = breath_params.w * 11.3 + puff_idx * 2.7;

	if (age <= 0.0 || age >= 1.0) {
		// Inhale / pause: collapse quad behind camera cleanly.
		VERTEX = vec3(0.0, 0.0, 10.0);
		v_world_pos = MODEL_MATRIX[3].xyz;
		return;
	}

	vec3 mouth_pos = MODEL_MATRIX[3].xyz;
	vec3 mouth_fwd = normalize(MODEL_MATRIX[2].xyz);
	vec3 right_vec = cross(mouth_fwd, vec3(0.0, 1.0, 0.0));
	float r_len = length(right_vec);
	right_vec = r_len > 0.001 ? (right_vec / r_len) : vec3(1.0, 0.0, 0.0);

	float strength = breath_params.z;
	float fwd_d = 0.035 + 0.34 * pow(age, 0.70) * strength;
	float up_d = 0.015 + 0.25 * pow(age, 1.32);
	float sway = sin(age * 4.5 + v_seed) * 0.032 * age + lateral * 0.045 * age;

	vec3 puff_world = mouth_pos + mouth_fwd * fwd_d + vec3(0.0, up_d, 0.0) + right_vec * sway;
	v_world_pos = puff_world;

	// Camera-facing billboard offset in view space
	vec3 view_center = (VIEW_MATRIX * vec4(puff_world, 1.0)).xyz;
	float radius = mix(0.030, 0.165, pow(age, 0.62)) * size_mul * strength;
	vec2 corner = (UV - 0.5) * 2.0;
	float ang = base_rot + age * 0.7 * (lateral >= 0.0 ? 1.0 : -1.0);
	float ca = cos(ang);
	float sa = sin(ang);
	vec2 rot_corner = vec2(corner.x * ca - corner.y * sa, corner.x * sa + corner.y * ca);
	VERTEX = view_center + vec3(rot_corner * radius, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	if (v_age <= 0.0 || v_age >= 1.0) {
		discard;
	}
	vec2 p = (v_uv - 0.5) * 2.0;
	float r2 = dot(p, p);
	if (r2 >= 1.0) {
		discard;
	}

	// Wispy two-octave vapour turbulence inside a soft Gaussian falloff
	vec2 np = p * 2.2 + vec2(v_seed, -v_age * 1.4);
	float wisp = b_noise(np) * 0.65 + b_noise(np * 2.3 + vec2(3.1, 1.7)) * 0.35;
	float radial = exp(-r2 * 3.1) * (1.0 - smoothstep(0.60, 1.0, r2));
	float density = clamp(radial * smoothstep(0.18, 0.85, wisp + 0.25), 0.0, 1.0);

	// Smooth puff birth and dispersal over exhale window
	float env = smoothstep(0.0, 0.15, v_age) * (1.0 - smoothstep(0.24, 1.0, v_age));
	// Fade softly near distance cutoff (18..25 m) so puffs never pop in or out
	float dist = length(VERTEX);
	float dist_fade = 1.0 - smoothstep(18.0, 26.0, dist);
	float alpha = density * env * dist_fade * 0.36;
	if (alpha < 0.005) {
		discard;
	}

	// Match ambient brightness across day, dusk and night (never glows in the dark)
	vec3 day_col = vec3(0.92, 0.95, 0.99);
	vec3 dusk_col = vec3(0.86, 0.74, 0.72);
	vec3 night_col = vec3(0.22, 0.28, 0.40);
	vec3 col = mix(day_col, dusk_col, dusk * 0.75);
	col = mix(col, night_col, night);
	if (city_lights > 0.0) {
		col += street_light_at(v_world_pos.xz, dist) * 0.28;
	}

	ALBEDO = col;
	ALPHA = alpha;
}
