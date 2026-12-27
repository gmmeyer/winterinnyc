// Scanned materials (CC0, polyhaven.com; tools/winter/make_materials.py) for
// the city's shaders: relief, roughness, and light and dark detail that
// multiplies the shader's own palette color.
#ifndef MATERIALS_INCLUDED
#define MATERIALS_INCLUDED

global uniform sampler2DArray material_detail : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray material_surface : filter_linear_mipmap_anisotropic, repeat_enable;
// Toward the sun (at night the moon), world space (TimeOfDay).
global uniform vec3 light_direction;

const int M_RED_BRICK = 0;
const int M_DARK_BRICK = 1;
const int M_BUFF_BRICK = 2;
const int M_PAINTED_BRICK = 3;
const int M_STONE = 4;
const int M_CONCRETE = 5;
const int M_ASPHALT = 6;
const int M_SIDEWALK = 7;
const int M_SNOW = 8;
const int M_SNOW_CLUMPS = 9;
const int M_SLUSH = 10;
const int M_COBBLES = 11;
// Meters each scan covers.
const float M_SIZE[12] = float[](1.4, 3.0, 1.5, 1.8, 2.7, 2.0, 3.0, 4.0, 2.0, 2.0, 2.0, 1.0);

struct Scan {
	vec3 tint;       // multiplies the color (1 on average)
	vec2 slope;      // the surface's tilt along x and y of the uv it was read at
	float roughness;
	float occlusion;
	float height;    // 0..1
};

Scan scan(int layer, vec2 meters) {
	vec3 uv = vec3(meters * vec2(1.0, -1.0) / M_SIZE[layer], float(layer));
	vec4 d = texture(material_detail, uv);
	vec4 s = texture(material_surface, uv);
	Scan r;
	r.tint = d.rgb * 2.0;
	r.height = d.a;
	r.slope = s.xy * 2.0 - 1.0;
	r.roughness = s.z;
	r.occlusion = s.w;
	return r;
}

// Two reads at different scales and turns, so big areas don't show tiles.
Scan scan_ground(int layer, vec2 meters) {
	Scan a = scan(layer, meters);
	vec2 turned = vec2(0.7986 * meters.x + 0.6018 * meters.y, -0.6018 * meters.x + 0.7986 * meters.y) * 0.37 + 11.3;
	Scan b = scan(layer, turned);
	a.tint = mix(a.tint, b.tint, 0.5);
	a.slope = a.slope * 0.75 + vec2(0.7986 * b.slope.x - 0.6018 * b.slope.y, 0.6018 * b.slope.x + 0.7986 * b.slope.y) * 0.5;
	a.roughness = mix(a.roughness, b.roughness, 0.4);
	a.occlusion = mix(a.occlusion, b.occlusion, 0.4);
	a.height = mix(a.height, b.height, 0.5);
	return a;
}

#endif
