// What the trees' materials share (tree_bark, tree_twig, tree_card): species, sway, snow, lights, crossfades.
// Instances: size (crown width, height, crown width) in meters; data: impostor row (0 elm, 1 plane, 2 honeylocust,
// 3 oak, 4 pear, 5 ginkgo, 6 spruce, 7 pine, 8 a clump of broadleaves, 9 of conifers) + 16 with fairy lights
// + 32 a clump from far tiles + 64 a tree not among the clumps' woods; height; trunk's thickness over the usual; yaw.
struct Trees {
  near: f32, mesh: f32, woods: f32, lone: f32,   // where levels end (m): full meshes, light meshes, cards in woods, and alone
  clumps: f32, far: f32, casting: f32, pad: f32,   // near tiles' clumps, far ones'; nearer than casting, branches cast the shadows
  rows: array<vec4f, 10>,                        // impostors' frames: width over the crown's, bottom, top over the height
}
@group(2) @binding(0) var<uniform> T: Trees;
@group(2) @binding(1) var twig_map: texture_2d<f32>;
@group(2) @binding(2) var card_map: texture_2d<f32>;
const FADE = 0.15;   // as trees.blood's

fn row_of(data: vec4f) -> i32 { return i32(data.x) % 16; }
fn flag(data: vec4f, bit: i32) -> bool { return (i32(data.x) / bit) % 2 == 1; }
fn conifer(row: i32) -> bool { return row == 6 || row == 7 || row == 9; }
fn turned(yaw: f32, v: vec3f) -> vec3f {
  let c = cos(yaw); let s = sin(yaw); return vec3f(c * v.x + s * v.z, v.y, c * v.z - s * v.x);
}
// Whether this pixel shows a level that takes over at `from` and gives way at `to` (m).
fn shown(away: f32, start: f32, to: f32, noise0: f32) -> bool {
  let taking = (away - start * (1.0 - FADE)) / max(start * FADE, 1e-3);
  let leaving = (away - to * (1.0 - FADE)) / (to * FADE);
  return noise0 >= leaving && (start <= 0.0 || noise0 < taking);
}
// How far (m) wind moves a point `up` (0..1) of the way up a tree; `fine`: 0 the trunk .. 1 the outermost twigs.
fn sway(p: vec3f, up: f32, h: f32, fine: f32, seed: f32, time: f32) -> vec3f {
  let wind = F.weather.zw; let blow = length(wind); let u = max(up, 0.0);
  let gust = 0.55 + 0.45 * sin(time * 0.7 + seed * 40.0) + 0.3 * sin(time * 1.9 + seed * 71.0);
  let flutter = vec2f(sin(time * 3.3 + p.x * 1.3 + p.y * 0.9 + seed * 9.0), sin(time * 2.7 + p.z * 1.4 + p.y * 0.7 + seed * 5.0));
  let d = wind * (u * u * h * 0.0011 * gust) + flutter * (fine * fine * u * min(blow, 6.0) * 0.009);
  return vec3f(d.x, 0.0, d.y);
}
// Snow on what faces n: along the tops of branches, and down their sides when it falls hard.
fn tree_snow(n: vec3f, world: vec3f) -> f32 {
  let storm = smoothstep(0.3, 1.0, F.weather.y);
  let ragged = noise(world.xz * 5.3 + world.y * 3.1);
  let lies = smoothstep(0.0, 0.35, n.y + (ragged - 0.5) * 0.7 - mix(0.55, 0.05, storm));
  return lies * smoothstep(0.1, 0.8, F.weather.x);
}
fn bark_color(row: i32) -> vec3f {
  switch row {
    case 0: { return vec3f(0.125, 0.105, 0.085); } case 1: { return vec3f(0.23, 0.21, 0.15); } case 2: { return vec3f(0.095, 0.08, 0.068); }
    case 3: { return vec3f(0.14, 0.125, 0.108); } case 4: { return vec3f(0.10, 0.09, 0.08); } case 5: { return vec3f(0.17, 0.15, 0.125); }
    case 6: { return vec3f(0.10, 0.072, 0.055); } case 7: { return vec3f(0.14, 0.085, 0.06); } default: { return vec3f(0.12, 0.10, 0.085); }
  }
}
fn twig_color(row: i32) -> vec3f {
  switch row {
    case 0: { return vec3f(0.128, 0.102, 0.085); } case 1: { return vec3f(0.17, 0.135, 0.095); } case 2: { return vec3f(0.120, 0.094, 0.077); }
    case 3: { return vec3f(0.138, 0.112, 0.092); } case 4: { return vec3f(0.115, 0.088, 0.075); } case 5: { return vec3f(0.17, 0.14, 0.11); }
    default: { return vec3f(0.130, 0.107, 0.090); }
  }
}
fn needle_color(row: i32) -> vec3f { return select(vec3f(0.030, 0.050, 0.030), vec3f(0.040, 0.060, 0.026), row == 7); }
// Light a crown gets: as a loose ball around its middle, turned a little to whoever looks.
fn crown_normal(foot: vec3f, rel: vec3f, size: vec2f) -> vec3f {
  let out = (rel - foot - vec3f(0, size.y * 0.6, 0)) / vec3f(size.x * 0.5, size.y * 0.5, size.x * 0.5);
  return normalize(out * 0.5 + vec3f(0, 0.4, 0) - normalize(rel) * 0.7);
}
// Coverage for dithering: a pixel all but empty is made so, since the steady pass can't average rare dots.
fn solid(a: f32) -> f32 { return sat((a - 0.05) / 0.95); }
const WARM = vec3f(1.0, 0.52, 0.17);
