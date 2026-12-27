// Falling snow round the camera (scripts/world/winter.gd): a MultiMesh of
// quads, each wrapped in a box that travels with the camera, so the flakes
// stay put in the world as you move through them. INSTANCE_CUSTOM: random
// place in the box (xyz) and a seed (w).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

#include "res://shaders/night.gdshaderinc"
#include "res://shaders/winter.gdshaderinc"

uniform float box = 24.0;
uniform float flake_size = 0.012;
uniform vec3 drift = vec3(0.0);  // how far the wind has carried the snow (m)
uniform vec3 flake_light = vec3(0.85);
uniform float near_fade = 0.6;

varying float alpha;
varying vec3 lamp;

void vertex() {
	vec4 r = INSTANCE_CUSTOM;
	vec3 camera = CAMERA_POSITION_WORLD;
	float t = TIME + r.w * 100.0;
	vec3 p = r.xyz * box + drift * mix(0.8, 1.25, r.w);
	p += vec3(sin(t * 1.3), 0.3 * sin(t * 2.1), cos(t * 1.1)) * mix(0.1, 0.35, fract(r.w * 7.0));
	p = mod(p - (camera + world_offset), vec3(box)) - 0.5 * box;
	float distance_to_camera = length(p);
	// At least about a pixel wide, thinner instead of smaller past that.
	float size = flake_size * mix(0.6, 1.5, fract(r.w * 13.0));
	float shown = max(size, distance_to_camera * 0.0011);
	alpha = smoothstep(near_fade * 0.4, near_fade, distance_to_camera) * (1.0 - smoothstep(0.38 * box, 0.5 * box, distance_to_camera));
	alpha *= step(r.w, snowfall * 1.02 - 0.001) * mix(0.35, 1.0, (size * size) / (shown * shown));
	vec3 view = (VIEW_MATRIX * vec4(camera + p, 1.0)).xyz;
	view.xy += VERTEX.xy * shown * step(0.001, alpha);
	lamp = city_lights > 0.0 ? street_light_at((camera + p).xz, distance_to_camera) * city_lights : vec3(0.0);
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = flake_light + lamp * 0.8;
	ALPHA = alpha * (1.0 - smoothstep(0.35, 1.0, r)) * 0.9;
}
