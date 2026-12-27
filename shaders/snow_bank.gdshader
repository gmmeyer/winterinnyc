// Plowed snowbanks along the curbs (scripts/world/snow_banks.gd): lumpy old
// snow, clean on top, gray with grit and salt toward the street, crumbling
// away at its edges. UV = (0 street side .. 1 sidewalk side, height m).
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/patterns.gdshaderinc"
#include "res://shaders/toon.gdshaderinc"
#include "res://shaders/materials.gdshaderinc"

uniform vec2 fade_distance = vec2(300.0, 420.0);

varying vec3 world_position;
varying float shrink;

void vertex() {
	vec3 scene = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_position = scene + world_offset;
	// Sinks away with less snow about, and with distance.
	shrink = smoothstep(0.1, 0.8, snow_cover)
			* (1.0 - smoothstep(fade_distance.x, fade_distance.y, distance(scene, MAIN_CAM_INV_VIEW_MATRIX[3].xyz)));
	VERTEX.y -= (1.0 - shrink) * (UV.y + 0.1);
}

void fragment() {
	vec2 p = world_position.xz;
	float pixel = max(fwidth(p.x), fwidth(p.y));
	float lumps = value_noise(p * 2.3) * 0.5 + value_noise(p * 6.1 + 4.0) * 0.3 + value_noise(p * 17.0) * 0.2;
	float edge = min(UV.x, 1.0 - UV.x) * 2.0;
	// Ragged edges: thin snow breaks up into crumbs.
	float body = edge * 1.6 + UV.y * 1.2 - 0.1;
	if (body < lumps * 0.9 || shrink < 0.05) {
		discard;
	}
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	n *= sign(n.y + 1e-4);
	// Chunks thrown up by the plow.
	float d = 0.06;
	float bump = value_noise(p * 5.0) + 0.5 * value_noise(p * 13.0);
	float bump_x = value_noise((p + vec2(d, 0.0)) * 5.0) + 0.5 * value_noise((p + vec2(d, 0.0)) * 13.0);
	float bump_z = value_noise((p + vec2(0.0, d)) * 5.0) + 0.5 * value_noise((p + vec2(0.0, d)) * 13.0);
	n = normalize(n + vec3(bump - bump_x, 0.0, bump - bump_z) * (0.8 * visible(0.25, pixel)));
	Scan clumps = scan(M_SNOW_CLUMPS, p);
	Scan smooth_snow = scan(M_SNOW, p * 0.7);
	vec2 tilt = clumps.slope * 0.8 + smooth_snow.slope * 0.5;
	n = normalize(n + vec3(tilt.x, 0.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 color = snow_color(world_position);
	// Street side: exhaust, salt and grit, worst low down.
	float street = 1.0 - smoothstep(0.15, 0.62, UV.x + (lumps - 0.5) * 0.35);
	float grime = street * mix(0.45, 0.9, value_noise(p * 0.21 + 9.0));
	color = mix(color, vec3(0.20, 0.185, 0.17), grime * 0.8);
	float grit = step(0.80, hash(floor(p * 34.0))) * visible(0.03, pixel);
	color *= 1.0 - grit * (0.12 + 0.35 * street);
	color *= mix(0.62, 1.14, clumps.height) * mix(1.0, clumps.occlusion, 0.5);
	ALBEDO = toon_night_albedo(color);
	TOON_AMBIENT(n, 0.95 - 0.2 * lumps);
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	toon_glint = 0.0;
	if (city_lights > 0.0) {
		vec3 scene = world_position - world_offset;
		float far = length(VERTEX);
		EMISSION += (ALBEDO + 0.02) * (street_light_at(scene.xz, far) + vec3(0.16, 0.11, 0.06) * street_light_far(far)) * city_lights;
	}
}
