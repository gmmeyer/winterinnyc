// Shared by every shader: the frame's facts, small pattern helpers, scanned materials, snow.
// Space: x east, y up, z south, meters. "rel" is relative to the camera (what we draw with, so floats stay
// fine); "world" is absolute (for patterns). Colors are linear.
struct Frame {
  view_proj: mat4x4f,        // rel -> clip, jittered; depth is reversed (1 near, 0 infinitely far)
  inv_view_proj: mat4x4f,
  clean_view_proj: mat4x4f,  // without jitter
  prev_view_proj: mat4x4f,   // last frame's, without jitter, for positions relative to last frame's camera
  cam: vec4f,                // whole meters xyz, time (s)
  cam_frac: vec4f,           // the rest of the camera's position, dt
  cam_move: vec4f,           // camera now - last frame, frame number
  size: vec4f,               // drawn size in pixels, 1/size
  out_size: vec4f,           // the canvas, 1/size
  jitter: vec4f,             // this frame's and last frame's, in clip units
  sun: vec4f,                // direction toward the sun (or moon), how sharp its shadows are
  sun_color: vec4f,          // its light; night 0..1 (street lamps, windows)
  weather: vec4f,            // snow_cover 0..1, snowfall 0..1, wind x, z (m/s)
  air: vec4f,                // haze per meter, haze scale height, cloud cover 0..1, wetness
  lens: vec4f,               // near, tan half fov x, y, exposure
  cascades: array<mat4x4f, 4>,
  cascade_far: vec4f,
  cascade_texel: vec4f,      // meters per shadow texel
  quality: vec4f,            // tier 0..3, shadow cascades, reflections 0/1, bounce light 0/1
  lights: vec4f,             // how many, cluster depth scale, bias, shadow map size
  sky_sun: vec4f,            // the real sun's direction (also below the horizon), hour of day
  wall: vec4f,               // indoors: the outer wall's plane (rel; positive on the room's side); 0 out of doors
  room: vec4f,               // the light that wanders about in the room; how far over the roofs one is, 0..1
}
@group(0) @binding(0) var<uniform> F: Frame;
// Whether a place is in the room one is in (never, out of doors).
fn in_room(rel: vec3f) -> bool { let d = dot(F.wall.xyz, rel) + F.wall.w; return d > 0.0 && d < 1.0; }
@group(0) @binding(1) var smooth_repeat: sampler;
@group(0) @binding(2) var smooth_clamp: sampler;
@group(0) @binding(3) var scan_detail: texture_2d_array<f32>;
@group(0) @binding(4) var scan_surface: texture_2d_array<f32>;

const PI = 3.14159265;

fn srgb(c: vec3f) -> vec3f { return pow(c, vec3f(2.2)); }
fn luma(c: vec3f) -> f32 { return dot(c, vec3f(0.2126, 0.7152, 0.0722)); }
fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn modulo(x: f32, y: f32) -> f32 { return x - y * floor(x / y); }

// Pseudo-random 0..1 (Dave Hoskins), the same on every GPU.
fn hash(p: vec2f) -> f32 {
  var p3 = fract(vec3f(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}
fn hash3(p: vec3f) -> f32 {
  var p3 = fract(p * 0.1031);
  p3 += dot(p3, p3.zyx + 31.32);
  return fract((p3.x + p3.y) * p3.z);
}
fn noise(p: vec2f) -> f32 {
  let i = floor(p); let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2f(1, 0)), u.x), mix(hash(i + vec2f(0, 1)), hash(i + vec2f(1, 1)), u.x), u.y);
}
fn fbm(p0: vec2f) -> f32 {
  var p = p0; var a = 0.5; var s = 0.0;
  for (var i = 0; i < 5; i++) { s += a * noise(p); p = mat2x2f(1.6, 1.2, -1.2, 1.6) * p; a *= 0.5; }
  return s;
}
// Interleaved gradient noise, moving every frame so the steady pass averages it away.
fn dither(pixel: vec2f) -> f32 {
  let p = pixel + 5.588238 * f32(u32(F.cam_move.w) % 64u);
  return fract(52.9829189 * fract(0.06711056 * p.x + 0.00583715 * p.y));
}

// Patterns averaged over a pixel's footprint, so they blur instead of shimmering. All in periods.
fn stripe_integral(x: f32, width: f32) -> f32 { return floor(x) * width + min(fract(x), width); }
fn stripes(x: f32, width: f32, footprint: f32) -> f32 {
  let f = max(footprint, 1e-4);
  return (stripe_integral(x + 0.5 * f, width) - stripe_integral(x - 0.5 * f, width)) / f;
}
fn centered_stripes(x: f32, width: f32, footprint: f32) -> f32 { return stripes(x + 0.5 * width, width, footprint); }
fn band(x: f32, a: f32, b: f32, footprint: f32) -> f32 {
  let h = 0.5 * max(footprint, 1e-4);
  return sat((min(x + h, b) - max(x - h, a)) / (2.0 * h));
}
// How visible a detail `size` big is when a pixel covers `footprint` (same units).
fn visible(size: f32, footprint: f32) -> f32 { return smoothstep(1.5, 4.0, size / max(footprint, 1e-5)); }

// Scanned materials (tools/winter/make_materials.py).
const M_RED_BRICK = 0; const M_WORN_BRICK = 1; const M_FACTORY_BRICK = 2; const M_PAINTED_BRICK = 3;
const M_STONE = 4; const M_CONCRETE = 5; const M_ASPHALT = 6; const M_SIDEWALK = 7;
const M_SNOW = 8; const M_SNOW_CLUMPS = 9; const M_SLUSH = 10; const M_COBBLES = 11;
fn scan_size(layer: i32) -> f32 {  // meters each covers
  switch layer {
    case 0: { return 1.4; } case 1: { return 3.0; } case 2: { return 1.5; } case 3: { return 1.8; }
    case 4: { return 2.7; } case 6: { return 3.0; } case 7: { return 4.0; } case 11: { return 1.0; }
    default: { return 2.0; }
  }
}
struct Scan { tint: vec3f, slope: vec2f, rough: f32, ao: f32, height: f32 }
fn scan_grad(layer: i32, meters: vec2f, dx: vec2f, dy: vec2f) -> Scan {
  let k = vec2f(1, -1) / scan_size(layer);
  let d = textureSampleGrad(scan_detail, smooth_repeat, meters * k, layer, dx * k, dy * k);
  let s = textureSampleGrad(scan_surface, smooth_repeat, meters * k, layer, dx * k, dy * k);
  return Scan(d.rgb * 2.0, s.xy * 2.0 - 1.0, s.z, s.w, d.a);
}
fn scan(layer: i32, meters: vec2f) -> Scan { return scan_grad(layer, meters, dpdx(meters), dpdy(meters)); }
// Two reads at different scales and turns, so wide ground doesn't show tiles.
fn scan_ground(layer: i32, m: vec2f) -> Scan {
  var a = scan(layer, m);
  if (F.quality.x < 0.5) { return a; }   // phones: one
  let b = scan(layer, vec2f(0.7986 * m.x + 0.6018 * m.y, -0.6018 * m.x + 0.7986 * m.y) * 0.37 + 11.3);
  a.tint = mix(a.tint, b.tint, 0.5);
  a.slope = a.slope * 0.75 + vec2f(0.7986 * b.slope.x - 0.6018 * b.slope.y, 0.6018 * b.slope.x + 0.7986 * b.slope.y) * 0.5;
  a.rough = mix(a.rough, b.rough, 0.4); a.ao = mix(a.ao, b.ao, 0.4); a.height = mix(a.height, b.height, 0.5);
  return a;
}

// Snow. How much (0..1) lies on a surface facing n; `exposure`: 1 open to the sky, 0 under cover.
fn snow_amount(n: vec3f, world: vec3f, exposure: f32) -> f32 {
  // On a steep side the pattern lies along it and up it: laid out from above, it would hang down it in stripes.
  let q = select(world.xz + world.y * 0.5, vec2f(select(world.z, world.x, abs(n.z) > abs(n.x)), world.y), n.y < 0.66);
  let ragged = noise(q * 3.1) * 0.6 + noise(q * 11.0) * 0.4;
  let lies = smoothstep(0.42, 0.72, n.y + (ragged - 0.5) * 0.35);
  return sat(lies * smoothstep(0.0, 0.45, F.weather.x * exposure - 0.35 * ragged * (1.0 - F.weather.x)));
}
fn snow_color(world: vec3f) -> vec3f {
  return vec3f(0.82, 0.855, 0.90) * mix(0.93, 1.04, noise(world.xz * 0.35) * 0.6 + noise(world.xz * 1.9) * 0.4);
}
// Packed snow and slush left on a plowed street (0..1), shared by the road and its paint.
fn road_snow(p: vec2f) -> f32 {
  let block = noise(p * 0.011 + 3.0);
  let g = vec2f(0.8746 * p.x + 0.4848 * p.y, -0.4848 * p.x + 0.8746 * p.y);  // along Manhattan's grid
  let streaks = max(noise(g * vec2f(1.1, 0.09)), noise(g * vec2f(0.09, 1.1) + 17.0));
  let patches = noise(p * 0.33 + 5.0) * 0.55 + noise(p * 2.7) * 0.45;
  return smoothstep(0.62, 0.82, streaks * 0.55 + patches * 0.45 + (block - 0.5) * 0.3);
}

// What a material's surface() returns, for the light to use.
const K_PLAIN = 0u; const K_SNOW = 1u; const K_LEAF = 2u; const K_GLASS = 3u; const K_SKIN = 4u;
struct Surface {
  color: vec3f, normal: vec3f, rough: f32, metal: f32,
  glow: vec3f,   // light it gives off (daylight on white snow is about 1)
  open: f32,     // 0..1: baked share of the sky it sees (narrow streets, under decks)
  kind: u32,     // K_*
}
fn plain(color: vec3f, normal: vec3f, rough: f32) -> Surface { return Surface(color, normal, rough, 0.0, vec3f(0), 1.0, K_PLAIN); }

fn oct_pack(n: vec3f) -> vec2f {
  let p = n.xz / (abs(n.x) + abs(n.y) + abs(n.z));
  return select(p, (1.0 - abs(p.yx)) * select(vec2f(-1), vec2f(1), p >= vec2f(0)), n.y < 0.0);
}
fn oct_unpack(e: vec2f) -> vec3f {
  let y = 1.0 - abs(e.x) - abs(e.y);
  let xz = select(e, (1.0 - abs(e.yx)) * select(vec2f(-1), vec2f(1), e >= vec2f(0)), y < 0.0);
  return normalize(vec3f(xz.x, y, xz.y));
}
