// Winter: lying snow, shared by the city's shaders (toon.gdshaderinc includes
// it, so every city shader has it; shaders without the toon light can include
// it themselves). Project-wide shader globals, set by Winter
// (scripts/world/winter.gd):
//   snow_cover    0 bare .. 1 deep: how much snow lies on what faces the sky
//   snowfall      0 none .. 1 a blizzard: how hard it's snowing now
//   world_offset  scene position + this = world position (WorldOrigin), so
//                 snow patterns stay put when the scene's origin shifts
//
// Use, in fragment(), just before ALBEDO is set, with the surface's own world
// normal and scene position:
//   vec3 world_position = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz + world_offset;
//   float snow = snow_amount(world_normal, world_position, 1.0);
//   color = mix(color, snow_color(world_position), snow);
// and scale anything that glows or glints (glass) by (1.0 - snow).

#ifndef WINTER_INCLUDED
#define WINTER_INCLUDED

global uniform float snow_cover;
global uniform float snowfall;
global uniform vec3 world_offset;

float winter_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float winter_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(winter_hash(i), winter_hash(i + vec2(1.0, 0.0)), u.x),
			mix(winter_hash(i + vec2(0.0, 1.0)), winter_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// How much snow (0..1) lies on a surface with this world normal at this world
// position. `exposure` is how open to the sky it is and how well snow sticks:
// 1 a roof, a bench, a branch; about 0.6 a car lately driven; 0 under cover.
// Flat tops fill in fully, slopes thin out in ragged edges, walls stay bare.
float snow_amount(vec3 n, vec3 world_position, float exposure) {
	float ragged = winter_noise(world_position.xz * 3.1 + world_position.y * 1.7) * 0.6
			+ winter_noise(world_position.xz * 11.0 - world_position.y * 5.0) * 0.4;
	float lies = smoothstep(0.42, 0.72, n.y + (ragged - 0.5) * 0.35);
	return clamp(lies * smoothstep(0.0, 0.45, snow_cover * exposure - 0.35 * ragged * (1.0 - snow_cover)), 0.0, 1.0);
}

// Snow's color (linear albedo): bright, a touch blue, softly drifted.
vec3 snow_color(vec3 world_position) {
	float drift = winter_noise(world_position.xz * 0.35) * 0.6 + winter_noise(world_position.xz * 1.9) * 0.4;
	return vec3(0.80, 0.84, 0.90) * mix(0.93, 1.04, drift);
}

#endif
