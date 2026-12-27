// Snowbanks the plows left at the curbs. uv: 0 street side .. 1 sidewalk side, height (m). Thrown up as lumps, thawed
// and frozen together again, gray with grit and salt on the street's side. All of it is solid (three-dimensional)
// patterns: nothing smears down the steep sides.
fn bank_lumps(p: vec2f) -> f32 { return noise(p * 2.3) * 0.5 + noise(p * 6.1 + 4.0) * 0.3 + noise(p * 17.0) * 0.2; }
// Stairs down to the subway with a bank across them (blood/subway.blood): nobody would leave it in there. x, z, the way they go (cos, sin).
const DUG = array<vec4f, 7>(vec4f(-2002.46, 4731.33, -0.5390, -0.8423), vec4f(-71.34, 267.84, -0.2369, -0.9715), vec4f(343.60, -1072.32, -0.7828, -0.6222), vec4f(286.04, -1175.15, 0.0408, -0.9992), vec4f(1077.63, -3895.42, -0.4699, -0.8827), vec4f(3042.94, -4900.15, -0.4787, -0.8780), vec4f(3378.52, -5505.44, -0.4962, -0.8682));
fn dug(p: vec2f) -> bool {
  var out = false;
  for (var k = 0; k < 7; k++) { let s = DUG[k]; let d = p - s.xy; if (abs(d.x * s.z - d.y * s.w - 0.9) < 2.7 && abs(d.x * s.w + d.y * s.z) < 0.95) { out = true; } }
  return out;
}
fn keep(v: V) -> bool {
  if (dug(v.world.xz)) { return false; }
  let edge = min(v.uv.x, 1.0 - v.uv.x) * 2.0;
  return edge * 5.0 + min(v.uv.y, 0.25) * 1.2 - 0.1 >= bank_lumps(v.world.xz) * 0.9;
}
fn solid_noise(p: vec3f) -> f32 {
  let i = floor(p); let f = fract(p); let u = f * f * (3.0 - 2.0 * f); let e = vec2f(0, 1);
  return mix(mix(mix(hash3(i), hash3(i + e.yxx), u.x), mix(hash3(i + e.xyx), hash3(i + e.yyx), u.x), u.y),
             mix(mix(hash3(i + e.xxy), hash3(i + e.yxy), u.x), mix(hash3(i + e.xyy), hash3(i + e.yyy), u.x), u.y), u.z);
}
// Lumps of all sizes sitting half sunk in the slump, at most one to a cell. Inside one: which way out of it a point
// lies and how far up it is (0..1). Just outside: how dark the crease round it is, most of all underneath.
struct Heap { out: vec3f, up: f32, crease: f32, own: f32 }
fn heap(p: vec3f) -> Heap {
  let base = floor(p - 0.5); var best = 0.0; var h = Heap(vec3f(0), 0, 0, 0.5);
  for (var k = 0u; k < 8u; k++) {
    let cell = base + vec3f(vec3u(k, k >> 1u, k >> 2u) & vec3u(1u));
    let own = hash3(cell); let bits = fract(own * vec3f(7.31, 57.7, 191.3)); let size = 0.16 + 0.52 * own * own;
    // Broken, not round: squashed and cut off flat this way and that.
    let to = p - (cell + 0.5 + 0.55 * (bits - 0.5)); let turned = normalize(bits.yzx - 0.49);
    let far = max(length(to * (0.85 + 0.45 * bits.zxy)), abs(dot(to, turned)) * 1.45) / size;
    let up = (1.0 - far) * size;
    if (up > best) { best = up; h.out = to / size; h.own = own; h.up = sat(1.0 - far); }
    h.crease = max(h.crease, (1.0 - smoothstep(1.0, 1.45, far)) * step(1.0, far) * sat(0.55 - to.y / size));
  }
  if (best > 0.0) { h.crease = 0.0; }
  return h;
}
fn surface(v: V) -> Surface {
  let p = v.world; let pixel = max(length(dpdx(v.rel)), length(dpdy(v.rel))) * 0.7;
  var flat_n = normalize(v.normal); flat_n *= sign(flat_n.y + 1e-4);
  let steep = 1.0 - flat_n.y;
  let swell = vec3f(noise(p.xz * 1.7 + p.y), noise(p.xz * 1.7 + 9.0), noise(p.zx * 1.7 + p.y + 21.0)) - 0.5;
  // Here still rubble, there slumped into a smooth crust. The sidewalk's side was shoveled, smoother.
  let rough_here = smoothstep(0.30, 0.68, noise(p.xz * 0.83 + 5.0) + 0.38 * steep - 0.22 * v.uv.x);
  let fresh = smoothstep(0.55, 1.0, F.weather.y);
  let near_big = visible(0.20, pixel); let near_small = visible(0.07, pixel); let near_grain = visible(0.014, pixel);
  let grain = solid_noise(p * 46.0); let coarse = solid_noise(p * 17.0); let ragged = vec3f(coarse, solid_noise(p * 9.0 + 5.0), grain) - 0.5;
  var push = swell * 0.55; var crack = 0.0; var tone = 0.5; var relief = 0.5;
  if (near_big > 0.0) {
    let big = heap(p * 3.7 + swell * 0.9 + ragged * vec3f(0.35, 0.55, 0.12)); let much = near_big * mix(0.25, 1.0, rough_here);
    push += big.out * 1.05 * much; crack = big.crease * much; tone = mix(0.5, big.own, much); relief = mix(0.5, big.up, near_big);
  }
  if (near_small > 0.0) {
    let small = heap(p * 11.0 + swell * 2.0 + ragged.yzx * vec3f(0.9, 0.35, 0.7) + 3.0); let much = near_small * mix(0.3, 1.0, rough_here);
    push += small.out * 0.65 * much; crack = max(crack, small.crease * much * 0.45); tone = mix(tone, small.own, 0.3 * much);
  }
  push += (vec3f(grain, coarse, solid_noise(p * 46.0 + 31.0)) - 0.5) * vec3f(0.5, 0.2, 0.5) * near_grain;
  // On top the last snow has filled the creases.
  crack *= (1.0 - fresh * 0.7) * (1.0 - 0.75 * smoothstep(0.72, 0.95, flat_n.y));
  var n = normalize(flat_n + (push - flat_n * dot(push, flat_n)) * (1.0 - 0.45 * fresh));

  // Spray from the wheels grays the street side, most of all low down, in the creases and in some lumps thrown up whole.
  let blotch = noise(p.xz * 0.27 + 9.0) * 0.6 + solid_noise(p * 3.1) * 0.4;
  let street = 1.0 - smoothstep(0.18, 0.66, v.uv.x + (coarse - 0.5) * 0.2);
  var dirt = street * mix(0.25, 0.92, smoothstep(0.25, 0.75, blotch)) + 0.13 + 0.25 * (tone - 0.5) * rough_here;
  dirt = sat(dirt + crack * (0.25 + 0.35 * street) - 0.25 * relief * street) * (1.0 - 0.8 * fresh);
  var c = snow_color(p) * mix(0.88, 1.03, tone);
  c = mix(c, vec3f(0.235, 0.215, 0.195), dirt * 0.86);
  // Sand and soot, in specks up close and as their average farther off.
  let speck = smoothstep(0.60, 0.85, solid_noise(p * 117.0)); let soot = 0.05 + 0.45 * dirt;
  c *= 1.0 - soot * mix(0.12, speck, near_grain) * (1.0 - fresh);
  c *= mix(1.0, 0.84 + 0.30 * grain, near_grain) * (1.0 - 0.34 * crack);
  var s = plain(c, n, 0.84); s.kind = K_SNOW; s.open = 0.78 * (1.0 - 0.45 * crack);
  // Meltwater froze to gray, glassy ice low on the street side and in patches elsewhere.
  let ice = sat(smoothstep(0.60, 0.74, noise(p.xz * 1.9 + 40.0) * 0.6 + coarse * 0.25 + 0.28 * street * (1.0 - relief))) * (1.0 - fresh) * 0.8;
  s.color = mix(s.color, vec3f(0.33, 0.37, 0.41) * mix(1.0, 0.55, dirt), ice * 0.6);
  s.rough = mix(s.rough, 0.24, ice);
  s.normal = normalize(mix(s.normal, flat_n, ice * 0.4));
  return s;
}
