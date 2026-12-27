// Winter Manhattan pedestrians and player: clothed skinned geometry with
// per-vertex region/fabric tags (WinterGarments), human face shading, fabric
// micro-normals (puffer quilting, chunky ribbed knit, wool weave, denim twill,
// faux fur), subtle fabric grazing sheen, snowfall dusting on shoulders/hats,
// and shared city toon/SSAO/night lighting (toon.gdshaderinc).
shader_type spatial;

#include "res://shaders/toon.gdshaderinc"

// Garment palette (sRGB, set per character by NpcLook).
uniform vec3 skin_color : source_color = vec3(0.84, 0.66, 0.54);
uniform vec3 coat_color : source_color = vec3(0.10, 0.14, 0.22);
uniform vec3 inner_color : source_color = vec3(0.24, 0.24, 0.26);
uniform vec3 pant_color : source_color = vec3(0.14, 0.19, 0.30);
uniform vec3 boot_color : source_color = vec3(0.22, 0.15, 0.10);
uniform vec3 sole_color : source_color = vec3(0.06, 0.06, 0.07);
uniform vec3 glove_color : source_color = vec3(0.08, 0.08, 0.09);
uniform vec3 trim_color : source_color = vec3(0.55, 0.45, 0.35);
uniform vec3 hat_color : source_color = vec3(0.16, 0.17, 0.19);
uniform vec3 scarf_color : source_color = vec3(0.52, 0.18, 0.18);
uniform vec3 hair_color : source_color = vec3(0.12, 0.08, 0.05);
uniform vec3 bag_color : source_color = vec3(0.10, 0.11, 0.13);
uniform vec3 accent_color : source_color = vec3(0.75, 0.74, 0.70);

// x: coat heather/weave strength, y: scarf stripe/plaid (0..1),
// z: hi-vis reflective trim strength (0..1), w: coat quilting/sheen scale
uniform vec4 coat_flags = vec4(0.35, 0.0, 0.0, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

// Human face shading aligned to WinterGarments._add_human_head() ellipsoid UVs.
vec3 shade_face(vec3 base_skin, vec2 uv, float front_mask) {
	if (front_mask < 0.05) {
		return base_skin;
	}
	float phi = uv.y * PI;
	float theta = uv.x * TAU;
	float fx = sin(phi) * cos(theta);
	float fy = cos(phi);
	float fz = sin(phi) * sin(theta);
	float m = front_mask * smoothstep(0.25, 0.65, fz);

	vec3 col = base_skin;
	vec3 shadow_tint = base_skin * vec3(0.62, 0.50, 0.44);
	vec3 flush_tint = mix(base_skin * vec3(1.08, 0.72, 0.68), vec3(0.72, 0.24, 0.22), 0.28);

	// Soft brow ridge & natural eyebrow shading (matched lightly to hair)
	float brow_arch = 0.19 - 0.08 * pow(abs(fx) - 0.24, 2.0);
	float brow_band = exp(-pow((fy - brow_arch) / 0.036, 2.0)) * smoothstep(0.48, 0.36, abs(fx)) * smoothstep(0.06, 0.15, abs(fx));
	vec3 brow_col = mix(shadow_tint, hair_color * 0.7 + shadow_tint * 0.3, 0.55);
	col = mix(col, brow_col, brow_band * 0.48 * m);

	// Upper eye socket soft recess + understated dark natural eyes
	float eye_x = abs(fx) - 0.29;
	float socket = exp(-pow(eye_x / 0.13, 2.0)) * exp(-pow((fy - 0.07) / 0.065, 2.0));
	col = mix(col, shadow_tint, socket * 0.26 * m);
	float eye_line = exp(-pow(eye_x / 0.062, 2.0)) * exp(-pow((fy - 0.055) / 0.026, 2.0));
	col = mix(col, vec3(0.05, 0.04, 0.04), eye_line * 0.62 * m);

	// Subtle nose bridge highlight and underside nose shadow
	float nose_bridge = exp(-pow(fx / 0.055, 2.0)) * smoothstep(-0.18, -0.02, fy) * smoothstep(0.16, 0.04, fy);
	col *= 1.0 + 0.07 * nose_bridge * m;
	float nose_under = exp(-pow(fx / 0.095, 2.0)) * exp(-pow((fy + 0.235) / 0.036, 2.0));
	col = mix(col, shadow_tint, nose_under * 0.44 * m);

	// Winter cold-air rosy flush across upper cheeks and nose tip
	float cheek = exp(-pow((abs(fx) - 0.36) / 0.18, 2.0)) * exp(-pow((fy + 0.11) / 0.12, 2.0));
	float nose_tip = exp(-pow(fx / 0.08, 2.0)) * exp(-pow((fy + 0.17) / 0.07, 2.0));
	col = mix(col, flush_tint, clamp(cheek * 0.32 + nose_tip * 0.22, 0.0, 0.42) * m);

	// Subtle mouth/lip crease and chin shadow
	float mouth = exp(-pow(fx / 0.145, 2.0)) * exp(-pow((fy + 0.365) / 0.024, 2.0));
	vec3 lip_col = mix(shadow_tint, base_skin * vec3(0.76, 0.46, 0.44), 0.6);
	col = mix(col, lip_col, mouth * 0.42 * m);
	float chin_crease = exp(-pow(fx / 0.11, 2.0)) * exp(-pow((fy + 0.455) / 0.035, 2.0));
	col = mix(col, shadow_tint, chin_crease * 0.20 * m);

	return col;
}

void fragment() {
	int region = int(round(COLOR.r * 15.0));
	int fabric = int(round(COLOR.g * 7.0));
	float ao = COLOR.b;
	float detail = COLOR.a;
	float rest_y = UV2.x;
	float snow_catch = UV2.y;

	vec3 base = coat_color;
	if (region == 0) base = skin_color;
	else if (region == 1) base = coat_color;
	else if (region == 2) base = inner_color;
	else if (region == 3) base = pant_color;
	else if (region == 4) base = boot_color;
	else if (region == 5) base = sole_color;
	else if (region == 6) base = glove_color;
	else if (region == 7) base = trim_color;
	else if (region == 8) base = hat_color;
	else if (region == 9) base = scarf_color;
	else if (region == 10) base = hair_color;
	else if (region == 11) base = bag_color;
	else if (region == 12) base = accent_color;

	vec3 scene_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_pos = scene_pos + world_offset;
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(3.5, 26.0, dist);
	float bump = 0.0;
	float sheen = 0.12;
	float glint = 0.0;
	float reflective = 0.0;

	if (region == 0) {
		base = shade_face(base, UV, detail);
		sheen = 0.16;
	} else if (fabric == 1) {
		// Quilted puffer nylon: smooth pillowy horizontal baffles + stitch seams + subtle satin sheen
		float baffle_phase = UV.y * 56.0;
		float pillow = sin(baffle_phase);
		float seam_pinch = smoothstep(0.90, 1.0, abs(cos(baffle_phase * 0.5)));
		bump = (pillow * 0.0022 + value_noise(UV * 160.0) * 0.00025) * near * coat_flags.w;
		base *= 1.0 - 0.14 * seam_pinch * near * coat_flags.w;
		// Front zipper / placket seam
		if (detail > 0.85) {
			float zip_line = smoothstep(0.88, 0.96, detail);
			base = mix(base, sole_color * 1.4 + base * 0.25, zip_line * 0.65);
		}
		sheen = 0.20;
		glint = 0.08 * coat_flags.w;
	} else if (fabric == 2) {
		// Heavy tailored wool overcoat: fine heathered grain + velvety grazing sheen + subtle front buttons
		float weave = (value_noise(UV * 220.0) - 0.5) * 0.09 + (value_noise(UV * 70.0) - 0.5) * 0.05;
		base *= 1.0 + weave * (0.45 + 0.55 * coat_flags.x) * near;
		bump = weave * 0.004 * near;
		if (detail > 0.8) {
			// Subtle vertical coat overlap seam + spaced dark coat buttons
			base *= 0.88;
			float btn = smoothstep(0.92, 0.98, sin(rest_y * 28.0));
			base = mix(base, sole_color, btn * 0.65 * near);
		}
		sheen = 0.26;
	} else if (fabric == 3) {
		// Parka / weatherproof cotton shell: structured matte fabric + subtle pocket/placket shadow
		float grain = (value_noise(UV * 170.0) - 0.5) * 0.07;
		base *= 1.0 + grain * near;
		bump = grain * 0.003 * near;
		if (detail > 0.7) {
			base *= 0.86;
		}
		sheen = 0.16;
	} else if (fabric == 4) {
		// Denim / winter twill trousers: fine diagonal weave + subtle cuff crease
		float twill = sin((UV.x + UV.y) * 260.0) * 0.5 + 0.5;
		float slub = (value_noise(UV * 95.0) - 0.5) * 0.08;
		base *= 1.0 + (slub + (twill - 0.5) * 0.045) * near;
		bump = ((twill - 0.5) * 0.001 + slub * 0.002) * near;
		if (detail > 0.5) {
			base *= 0.94;  // subtle boot-cuff fold shadow
		}
		sheen = 0.14;
	} else if (fabric == 5) {
		// Chunky ribbed knit (beanies, scarves, sweaters, mittens)
		float rib = sin(UV.x * 165.0);
		float stitch = sin(UV.y * 210.0) * 0.35;
		bump = (rib * 0.0020 + stitch * 0.0008) * near;
		base *= 1.0 + (rib * 0.07 + stitch * 0.03) * near;
		// Optional tasteful woven stripes on scarves
		if (region == 9 && coat_flags.y > 0.45) {
			float stripe = smoothstep(0.62, 0.80, sin(UV.y * 44.0));
			base = mix(base, accent_color, stripe * 0.55);
		}
		sheen = 0.30;
	} else if (fabric == 6) {
		// Faux fur hood trim, boot collar, pom-poms: fluffy organic noise & soft scatter
		float fur_n = value_noise(UV * 140.0) * 0.65 + value_noise(UV * 310.0) * 0.35;
		bump = (fur_n - 0.5) * 0.0055 * near;
		base *= 0.84 + 0.32 * fur_n;
		sheen = 0.38;
	} else {
		// Leather boots, gloves, hair, or hi-vis retro-reflective trim
		if (detail > 0.9 && (coat_flags.z > 0.4 || region == 12)) {
			// Crisp hi-vis silver-lime reflective strip
			base = mix(base, vec3(0.76, 0.80, 0.78), 0.7);
			reflective = 1.0;
			glint = 0.25;
			sheen = 0.25;
		} else if (region == 10) {
			// Hair strands micro-texture
			float strand = sin(UV.x * 190.0 + value_noise(UV * 40.0) * 3.0);
			bump = strand * 0.0012 * near;
			base *= 0.92 + 0.14 * (strand * 0.5 + 0.5) * near;
			sheen = 0.24;
			glint = 0.08;
		} else if (region == 4) {
			// Leather winter boot: subtle scuff grain + lace hint
			float grain = (value_noise(UV * 150.0) - 0.5) * 0.06;
			base *= 1.0 + grain * near;
			if (detail > 0.5) {
				float lace = smoothstep(0.5, 0.85, sin(UV.y * 120.0));
				base = mix(base, sole_color * 1.3, lace * 0.45 * near);
			}
			glint = 0.12;
			sheen = 0.14;
		} else {
			sheen = 0.10;
		}
	}

	// Tangent-free screen-space bump perturbation for quilting/knit/fur/weave up close
	if (abs(bump) > 1e-6 && near > 0.01) {
		vec3 dpx = dFdx(VERTEX);
		vec3 dpy = dFdy(VERTEX);
		vec3 r1 = cross(dpy, NORMAL);
		vec3 r2 = cross(NORMAL, dpx);
		float det = dot(dpx, r1);
		if (abs(det) > 1e-6) {
			vec3 grad = sign(det) * (dFdx(bump) * r1 + dFdy(bump) * r2);
			NORMAL = normalize(abs(det) * NORMAL - grad);
		}
	}

	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);

	// Falling snow dusting on shoulders, hoods, hats and backpack tops when snowfall is up
	float snow = 0.0;
	if (snowfall > 0.01 && snow_catch > 0.01) {
		float snow_exp = clamp(snowfall * 1.45, 0.0, 1.0) * snow_catch;
		snow = snow_amount(world_normal, world_pos, snow_exp) * 0.82;
		// Light fresh-flake dusting on the very tops of hats/shoulders during snowfall
		float flakes = value_noise(world_pos.xz * 24.0 + world_pos.y * 13.0);
		float top_dust = smoothstep(0.55, 0.88, world_normal.y) * smoothstep(0.35, 0.80, flakes) * clamp(snowfall * 1.2, 0.0, 1.0) * snow_catch * 0.55;
		snow = clamp(max(snow, top_dust), 0.0, 0.88);
		base = mix(base, snow_color(world_pos), snow);
		sheen *= 1.0 - snow * 0.6;
		glint *= 1.0 - snow;
	}

	// Ground contact darkening near boots/hems + baked garment AO
	float occlusion = clamp(ao * mix(0.82, 1.0, smoothstep(0.0, 0.45, rest_y)), 0.35, 1.0);
	vec3 color = toon_night_albedo(base);

	ALBEDO = color;
	TOON_AMBIENT(world_normal, occlusion);
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.6);
	IRRADIANCE.rgb += IRRADIANCE.rgb * (sheen * fresnel);

	if (city_lights > 0.0) {
		vec3 sl = street_light_at(scene_pos.xz, dist);
		IRRADIANCE.rgb += sl * (0.42 + 0.55 * reflective) * occlusion;
	}
	if (reflective > 0.5) {
		IRRADIANCE.rgb += IRRADIANCE.rgb * (0.35 * pow(ndv, 1.5));
	}
	ROUGHNESS = 0.85;
	toon_glint = glint;
}
