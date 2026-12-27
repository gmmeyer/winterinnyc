// What light there is at a point: sun with shadows, sky, street lamps, haze. Group 3 of everything that
// shades: the light pass and see-through materials.
struct Lamp { rel: vec3f, reach: f32, color: vec3f, cone: f32, dir: vec3f, soft: f32 }   // cone: cosine of the edge, -1 all round
@group(3) @binding(0) var shadow_map: texture_depth_2d_array;
@group(3) @binding(1) var shadow_test: sampler_comparison;
@group(3) @binding(2) var sky_map: texture_2d<f32>;
@group(3) @binding(3) var<storage, read> sky_ambient: array<vec4f, 6>;
@group(3) @binding(4) var<storage, read> lamps: array<Lamp>;
@group(3) @binding(5) var<storage, read> clusters: array<u32>;
@group(3) @binding(6) var depth_map: texture_depth_2d;
const CX = 16u; const CY = 9u; const CZ = 24u; const PER_CLUSTER = 32u;

fn view_distance(depth: f32) -> f32 { return F.lens.x / max(depth, 1e-7); }
fn rel_at(uv: vec2f, depth: f32) -> vec3f {
  let p = F.inv_view_proj * vec4f(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, max(depth, 1e-7), 1);
  return p.xyz / p.w;
}
fn ambient_from(n: vec3f) -> vec3f {
  let w = n * n;
  return w.x * sky_ambient[select(0u, 1u, n.x < 0.0)].rgb + w.y * sky_ambient[select(2u, 3u, n.y < 0.0)].rgb
    + w.z * sky_ambient[select(4u, 5u, n.z < 0.0)].rgb;
}
fn sky_mirror(d: vec3f, rough: f32) -> vec3f {
  return textureSampleLevel(sky_map, smooth_clamp, oct_pack(d) * 0.5 + 0.5, sqrt(rough) * 5.0).rgb;
}
fn sun_through(rel: vec3f, n: vec3f, away: f32, noise01: f32, fine: bool) -> f32 {
  // The nearest cascade with a place for it, whatever its distance: finer, and what lies wholly inside one cascade
  // needn't be drawn into the next (cull.wgsl).
  let count = u32(F.quality.y);
  if (away > F.cascade_far[count - 1u]) { return 1.0; }
  var c = 0u; var texel = 0.0; var p = vec4f(2);
  for (; c < count; c++) {
    texel = F.cascade_texel[c];
    p = F.cascades[c] * vec4f(rel + n * texel * 1.6, 1);
    if (max(abs(p.x), abs(p.y)) < 0.985 && p.z > 0.0 && p.z < 1.0) { break; }
  }
  if (c >= count) { return 1.0; }
  let uv = vec2f(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
  let px = 1.0 / F.lights.w;
  if (!fine) { return textureSampleCompareLevel(shadow_map, shadow_test, uv, c, p.z); }
  let a = noise01 * 6.2832; let turn = mat2x2f(cos(a), sin(a), -sin(a), cos(a));
  // Softer the farther it falls, about the sun's half degree (more behind haze).
  let spread = max(1.2, 0.03 / texel * F.sun.w) * px;
  var s = 0.0;
  for (var i = 0; i < 8; i++) {
    let r = sqrt((f32(i) + 0.5) / 8.0); let t = f32(i) * 2.399963;
    s += textureSampleCompareLevel(shadow_map, shadow_test, uv + turn * vec2f(cos(t), sin(t)) * r * spread, c, p.z);
  }
  return s / 8.0;
}
fn cluster_of(uv: vec2f, away: f32) -> u32 {
  let z = u32(clamp(log2(max(away, 0.1)) * F.lights.y + F.lights.z, 0.0, f32(CZ - 1u)));
  let c = vec2u(clamp(uv, vec2f(0), vec2f(0.9999)) * vec2f(f32(CX), f32(CY)));
  return (z * CY + c.y) * CX + c.x;
}
fn lamp_light(l: Lamp, to: vec3f, d2: f32) -> vec3f {
  let window = sat(1.0 - pow(d2 / (l.reach * l.reach), 2.0));
  let dir = to / sqrt(max(d2, 1e-4));
  let cone = smoothstep(l.cone, mix(l.cone, 1.0, l.soft), dot(-dir, l.dir));
  return l.color * (window * window * select(cone, 1.0, l.cone <= -1.0) / (d2 + 0.25));
}
// Haze and falling snow between the camera and here.
fn haze(rel: vec3f) -> vec4f {  // light added, share of what's behind that gets through
  let away = length(rel); let dir = rel / max(away, 1e-3);
  let y0 = F.cam.y + F.cam_frac.y; let k = 1.0 / F.air.y;
  let dy = rel.y;
  let along = select((1.0 - exp(-clamp(dy * k, -30.0, 30.0))) / (dy * k), 1.0, abs(dy * k) < 1e-3);
  let depth = F.air.x * exp(-max(y0 - 10.0, 0.0) * k) * along * away;
  let through = exp(-depth);
  let towards = pow(sat(dot(dir, F.sun.xyz)), 8.0);
  let flat_dir = normalize(vec3f(dir.x, max(dir.y, 0.03) + 0.05, dir.z));
  let light = textureSampleLevel(sky_map, smooth_clamp, oct_pack(flat_dir) * 0.5 + 0.5, 4.0).rgb + F.sun_color.rgb * 0.05 * towards;
  return vec4f(light * (1.0 - through), through);
}
