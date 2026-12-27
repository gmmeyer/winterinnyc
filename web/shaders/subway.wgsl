// The subway (blood/subway_mesh.blood): station, tunnel and train, by finish. There's no sun and there are too many lamps, so their
// light is worked out here: long rows of tubes over the platform and in the cars, bulbs in the tunnel. It goes out as glow; a share of
// each color is left for the engine's own light, which gives corners their shade.
//
// Vertex data: finish, roughness, metal, how open the place is (a lamp's strength). Instance data:
//   station  which stop, the daylight at the top of the stairs, how warm it is, 0
//   tunnel   where the train on the east track is along it, on the west track (9999: none), 0, 0
//   train    how far along the line (stops), lights 0..1 (below 0: downtown), doors open 0..1 (below 0: the west side), where the station is
@group(2) @binding(0) var signs: texture_2d<f32>;
@group(2) @binding(1) var yellow: texture_2d<f32>;   // the same for the yellow line, whose stops are numbered from 64
const UNDER_X = -5000.0;
const TRACK_X = 5.0;

fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  var p = i.p; let tag = u32(i.data.x + 0.5);
  if (tag == 30u && inst.data.z * p.x > 0.0) { p.z += (i.color.a * 2.0 - 1.0) * 0.63 * abs(inst.data.z); }
  return Local(p, i.n.xyz);
}

// ---- Light ----
const TUBE_COLOR = vec3f(1.0, 0.985, 0.94);
// A long row of light seen square to it: what falls on a face at p from a row at `at` (both across the station).
fn row(p: vec2f, n: vec3f, at: vec2f) -> f32 { let to = at - p; return max(dot(n.xy, to), 0.0) / (dot(to, to) + 0.05); }
// The row's streak in a mirror as rough as this.
fn streak(p: vec2f, r: vec3f, at: vec2f, rough: f32) -> f32 {
  let to = at - p; let len = length(r.xy) + 1e-4; let d = r.xy / len; let along = dot(to, d);
  let off = abs(to.x * d.y - to.y * d.x); let wide = 0.045 + rough * rough * max(along, 0.0) * 1.3;
  return step(0.0, along) * smoothstep(0.10, 0.45, len) * exp(-off * off / (wide * wide)) * 0.05 / wide;
}
struct Lit { fall: vec3f, shine: f32 }
fn platform_light(p: vec3f, n: vec3f, r: vec3f, rough: f32) -> Lit {
  // Upstairs has rows of its own. Along the rows the light is a little stronger under each tube.
  let up = step(3.45, p.y); let y = mix(2.98, 6.08, up);
  let a = vec2f(1.45, y); let b = vec2f(-1.45, y);
  var e = (row(p.xy, n, a) + row(p.xy, n, b)) * 2.35;
  // Under the platform's lip the tubes don't reach.
  if (p.y < -0.02) { e *= smoothstep(3.55, 4.6, abs(p.x) + p.y * 0.36); }
  let near = 1.0 + 0.10 * cos(p.z * 2.0 * PI / 2.4) * sat(1.0 - (y - p.y) / 3.0);
  let ends = select(smoothstep(66.0, 58.0, abs(p.z)), smoothstep(80.0, 72.0, p.z), up > 0.5);
  let fill = 0.30 + 0.24 * abs(n.z) + 0.07 * n.y + select(0.0, 0.14, n.y < -0.5);
  return Lit(TUBE_COLOR * (e * near + fill) * ends, (streak(p.xy, r, a, rough) + streak(p.xy, r, b, rough)) * ends);
}
fn car_light(p: vec3f, n: vec3f, r: vec3f, rough: f32) -> Lit {
  let a = vec2f(0.62, 2.08); let b = vec2f(-0.62, 2.08);
  return Lit(vec3f(1.0, 0.985, 0.95) * ((row(p.xy, n, a) + row(p.xy, n, b)) * 0.62 + 0.34 + 0.05 * n.y + 0.42 * abs(n.z)), streak(p.xy, r, a, rough) + streak(p.xy, r, b, rough));
}
fn tunnel_light(p: vec3f, n: vec3f) -> vec3f {
  // The bulbs: one on each side every twelve meters (p is in one piece).
  var e = 0.0;
  for (var k = 0; k < 4; k++) {
    let s = f32(k & 1) * 2.0 - 1.0; let z0 = select(9.0, 3.0, s > 0.0);
    let z = z0 + 12.0 * round((p.z - z0) / 12.0) + select(0.0, 12.0, k > 1) * sign(p.z - z0 - 12.0 * round((p.z - z0) / 12.0));
    let to = vec3f(s * 6.55, 1.8, z) - p; let d2 = dot(to, to);
    e += sat(dot(n, to) / sqrt(d2) * 0.85 + 0.15) / (d2 + 0.08);
  }
  return vec3f(1.0, 0.74, 0.42) * e * 3.4;
}
// A lit train going by: what its windows throw on the walls. z is along the tunnel, there: where its middle is.
fn train_light(p: vec3f, z: f32, n: vec3f, there: f32, x: f32) -> vec3f {
  let off = z - there; let past = abs(off) - 62.4;
  if (past > 9.0) { return vec3f(0); }
  let far = max(abs(p.x - x) - 1.33, 0.05);
  // Windows and the gaps between the cars, softer the farther the wall.
  let bay = modulo(off + 62.4, 15.6); let gaps = smoothstep(0.0, 0.5 + far * 0.3, min(bay, 15.6 - bay)) * 0.5 + 0.5;
  let pane = 0.72 + 0.28 * cos(off * 2.0 * PI / 2.5) * exp(-far * 0.5);
  let high = exp(-pow((p.y - 1.15) / (0.55 + far * 0.55), 2.0));
  let facing = sat(-sign(p.x - x) * n.x * 0.8 + 0.25);
  return vec3f(1.0, 0.97, 0.90) * high * facing * gaps * pane * smoothstep(3.0, -1.0, past) * 0.9 / (0.6 + far * 0.7);
}

// In the passage: a row along the middle of each of its three legs.
fn way_light(p: vec3f, n: vec3f) -> vec3f {
  let end = select(1.0, -1.0, p.z < 0.0);
  let e = row(p.zy, vec3f(n.zy, 0.0), vec2f(2.7 * end, 5.9)) * smoothstep(-2.2, -0.2, p.x * end) + row(p.xy, n, vec2f(0.0, 5.9)) * smoothstep(4.6, 2.6, abs(p.z)) * smoothstep(2.6, 1.0, abs(p.x));
  return TUBE_COLOR * (e * 1.9 + 0.36 + 0.10 * n.y + select(0.0, 0.14, n.y < -0.5));
}

// ---- Patterns ----
fn art(line: bool, uv: vec2f, dx: vec2f, dy: vec2f) -> vec4f { if (line) { return textureSampleGrad(yellow, smooth_clamp, uv, dx, dy); } return textureSampleGrad(signs, smooth_clamp, uv, dx, dy); }
fn accent(k: u32) -> vec3f {   // the main color of each stop's mosaics
  switch k {
    case 64u: { return vec3f(0.30, 0.05, 0.04); } case 65u: { return vec3f(0.05, 0.18, 0.10); } case 66u: { return vec3f(0.05, 0.12, 0.30); }
    case 67u: { return vec3f(0.30, 0.15, 0.02); } case 68u: { return vec3f(0.04, 0.18, 0.24); } case 69u: { return vec3f(0.24, 0.05, 0.14); }
    case 70u: { return vec3f(0.03, 0.19, 0.17); } case 71u: { return vec3f(0.12, 0.08, 0.26); } case 72u: { return vec3f(0.05, 0.13, 0.32); }
    case 0u: { return vec3f(0.05, 0.16, 0.33); } case 1u: { return vec3f(0.04, 0.22, 0.16); } case 2u: { return vec3f(0.36, 0.07, 0.05); }
    case 3u: { return vec3f(0.05, 0.13, 0.30); } case 4u: { return vec3f(0.03, 0.17, 0.10); } case 5u: { return vec3f(0.30, 0.05, 0.09); }
    case 6u: { return vec3f(0.03, 0.15, 0.32); } case 7u: { return vec3f(0.04, 0.20, 0.22); } case 8u: { return vec3f(0.28, 0.12, 0.03); }
    case 9u: { return vec3f(0.18, 0.05, 0.22); } case 10u: { return vec3f(0.05, 0.10, 0.28); } case 11u: { return vec3f(0.30, 0.10, 0.03); }
    case 12u: { return vec3f(0.10, 0.16, 0.05); } case 13u: { return vec3f(0.22, 0.05, 0.05); } case 14u: { return vec3f(0.03, 0.18, 0.18); }
    case 15u: { return vec3f(0.05, 0.12, 0.26); } case 16u: { return vec3f(0.06, 0.20, 0.10); } default: { return vec3f(0.24, 0.08, 0.04); }
  }
}
fn second(k: u32) -> vec3f {   // and the one beside it
  switch k % 5u { case 0u: { return vec3f(0.55, 0.36, 0.10); } case 1u: { return vec3f(0.50, 0.20, 0.10); } case 2u: { return vec3f(0.20, 0.34, 0.36); }
    case 3u: { return vec3f(0.46, 0.40, 0.20); } default: { return vec3f(0.42, 0.13, 0.09); } }
}
fn cell_uv(stop: u32, uv: vec2f) -> vec2f { let k = stop & 63u; return (vec2f(f32(k % 4u) * 512.0, f32(k / 4u) * 80.0) + uv * vec2f(512.0, 80.0)) / 2048.0; }
// The colors of a wall at p along it (m) and y up it: white tile, a mosaic border, the stop's name in between.
struct Wall { color: vec3f, rough: f32, bump: vec2f }
fn tiles(k: u32, x: f32, y: f32, names: bool, dx: vec2f, dy: vec2f) -> Wall {
  let px = max(length(vec2f(dx.x, dy.x)), length(vec2f(dx.y, dy.y)));
  var o: Wall;
  // Three inches by six, glazed, each a little different; a few have been replaced.
  let q = vec2f(x / 0.1524 + 0.5 * modulo(floor(y / 0.0762), 2.0), y / 0.0762); let id = floor(q); let f = fract(q);
  let joint = 1.0 - band(f.x, 0.012, 0.988, px / 0.1524) * band(f.y, 0.024, 0.976, px / 0.0762);
  let own = hash(id); let see = visible(0.07, px);
  o.color = vec3f(0.80, 0.795, 0.755) * mix(1.0, 0.92 + 0.10 * own, see) * mix(1.0, 0.86, step(0.985, own) * see);
  o.color = mix(o.color, vec3f(0.36, 0.345, 0.32), joint * 0.85);
  o.rough = mix(0.13 + 0.07 * hash(id + 7.0) * see, 0.7, joint);
  o.bump = (vec2f(hash(id + 3.0), hash(id + 5.0)) - 0.5) * 0.030 * see * (1.0 - joint);
  // Grime runs down from the ceiling and gathers at the foot.
  let grime = smoothstep(0.45, 0.8, noise(vec2f(x * 1.3, y * 0.25))) * smoothstep(1.9, 3.3, y) * 0.35 + smoothstep(0.55, 0.0, y) * 0.40;
  let edge = accent(k) * (0.35 + 1.4 * accent(k)); let other = second(k); let cream = vec3f(0.70, 0.64, 0.50);
  // The border, and a name where one is due.
  let up = y - 2.36;
  let along = x - 9.6 * round(x / 9.6); let plate = vec2f(along / 2.7, (y - 1.76) / 0.50);
  let on_plate = names && abs(plate.x) < 0.5 && abs(plate.y) < 0.5;
  if ((up > 0.0 && up < 0.30) || on_plate) {
    var c = cream;
    if (on_plate) {
      let away = min((0.5 - abs(plate.x)) * 2.7, (0.5 - abs(plate.y)) * 0.50);
      let mask = art(k >= 64u, cell_uv(k, vec2f(plate.x * 1.08 + 0.5, clamp(0.5 - plate.y * 1.16, 0.02, 0.98))), dx / vec2f(2.7, -0.5) * vec2f(0.25, 0.039), dy / vec2f(2.7, -0.5) * vec2f(0.25, 0.039)).r;
      c = mix(edge, cream * 1.12, smoothstep(0.3, 0.7, mask) * step(0.075, away));
      c = select(c, other, away < 0.066); c = select(c, cream, away < 0.044); c = select(c, edge * 0.7, away < 0.022);
    } else {
      // A running pattern: diamonds, a key, or steps, by the stop.
      let u = fract(x / 0.30) - 0.5; let w = up - 0.15; var on = 0.0;
      switch k % 3u {
        case 0u: { on = step(abs(u) * 0.30 + abs(w), 0.095) - step(abs(u) * 0.30 + abs(w), 0.045); }
        case 1u: { on = max(step(abs(w), 0.095) * step(abs(abs(u) - 0.36), 0.075), max(step(abs(w - 0.075), 0.02) * step(u, 0.4), step(abs(w + 0.075), 0.02) * step(-0.4, u))); }
        default: { on = step(max(abs(u) * 0.30, abs(w)), 0.085) - step(max(abs(u) * 0.30, abs(w)), 0.045) + step(max(abs(u) * 0.30, abs(w)), 0.02); }
      }
      c = mix(edge, other * 1.25, mix(0.12, on, visible(0.03, px)));
      c = select(c, cream, abs(w) > 0.115); c = select(c, edge * 0.7, abs(w) > 0.135);
    }
    // Laid from little stones, no two alike.
    let t = vec2f(x, y) / 0.0185; let g = fract(t); let near = visible(0.0185, px);
    let gap = (1.0 - band(g.x, 0.05, 0.95, px / 0.0185) * band(g.y, 0.05, 0.95, px / 0.0185)) * near;
    c *= mix(1.0, 0.72 + 0.50 * hash(floor(t)), near); c = mix(c, vec3f(0.26, 0.24, 0.21), gap * 0.75);
    o.color = c; o.rough = mix(0.22 + 0.2 * hash(floor(t) + 9.0) * near, 0.7, gap); o.bump = (vec2f(hash(floor(t) + 2.0), hash(floor(t) + 4.0)) - 0.5) * 0.14 * near;
  }
  o.color *= mix(vec3f(1), vec3f(0.60, 0.53, 0.44), grime);
  return o;
}
// Melted snow: how wet the floor is here, with the way people come in down the middle of the stairs.
fn puddles(p: vec3f) -> f32 {
  let way = smoothstep(40.0, 60.0, p.z);
  return smoothstep(0.52 - 0.16 * way, 0.70, noise(p.xz * 0.9) * 0.62 + noise(p.xz * 3.1 + 7.0) * 0.38);
}

fn surface(v: V) -> Surface {
  let p = v.local; let tag = u32(v.data.x + 0.5); var n = normalize(v.normal);
  let look = normalize(v.rel); let dx = dpdx(p); let dy = dpdy(p); let px = max(length(dx), length(dy));
  let ux = dpdx(v.uv); let uy = dpdy(v.uv);
  var c = srgb(v.color.rgb); var s = plain(c, n, v.data.y); s.metal = v.data.z;
  var open = v.data.w; var glow = vec3f(0); var gloss = 1.0; var share = 0.30;
  let stop = u32(max(v.inst.x, 0.0) + 0.5); let second_line = v.inst.x > 40.0 && tag < 40u;
  switch tag {
    case 1u: {  // the platform: terrazzo in big squares, trodden, wet in places, gum
      let g = abs(fract(p.xz / 1.2) - 0.5); let line = 1.0 - band(0.5 - max(g.x, g.y), 0.004, 1.0, px / 1.2);
      c *= mix(1.0, 0.72 + 0.56 * hash(floor(p.xz / 0.008)), 0.5 * visible(0.008, px)) * mix(0.86, 1.10, noise(p.xz * 0.7)) * mix(1.0, 0.55, line);
      let gum = floor(p.xz / 0.42); let spot = (vec2f(hash(gum), hash(gum + 5.0)) - 0.5) * 0.36;
      c *= 1.0 - 0.55 * smoothstep(0.012 + 0.012 * hash(gum + 2.0), 0.008 + 0.010 * hash(gum + 2.0), length(fract(p.xz / 0.42) * 0.42 - 0.21 - spot)) * step(0.80, hash(gum + 9.0));
      let wet = puddles(p); c *= 1.0 - 0.38 * wet; s.rough = mix(0.36 + 0.12 * noise(p.xz * 4.0), 0.07, wet);
      gloss = mix(0.7, 1.4, wet);
    }
    case 2u: {  // the yellow edge, with its bumps
      let q = fract(p.xz / 0.06) - 0.5; let r = length(q) * 0.06; let see = visible(0.05, px) * step(p.y, 0.001) ;
      let up = smoothstep(0.0135, 0.008, r);
      c *= mix(1.0, mix(0.82, 1.12, up), see) * mix(0.70, 1.0, smoothstep(0.25, 0.6, noise(p.xz * vec2f(2.4, 0.9))));
      n = normalize(n + vec3f(q.x, 0.0, q.y) * smoothstep(0.017, 0.011, r) * smoothstep(0.005, 0.011, r) * 2.2 * see); s.rough = 0.42;
    }
    case 3u: {  // tiled walls
      let flat_ = abs(n.x) < 0.5; let x = select(p.z * -sign(n.x), p.x * sign(n.z), flat_); let y = select(p.y, p.y - 3.6, p.y > 3.55);
      let track_side = abs(p.x) > 6.5;
      let w = tiles(stop, x, y, track_side && p.y < 3.4, vec2f(select(dx.z, dx.x, flat_) * select(-sign(n.x), sign(n.z), flat_), dx.y), vec2f(select(dy.z, dy.x, flat_) * select(-sign(n.x), sign(n.z), flat_), dy.y));
      c = w.color; s.rough = w.rough; n = normalize(n + select(vec3f(0, w.bump.y, w.bump.x), vec3f(w.bump, 0), flat_));
    }
    case 4u: {  // many coats of paint
      let own = accent(stop); let tint = own * own * 1.5 + own * 0.16;
      c = select(tint, c * 0.8, v.color.r < 0.6); c *= mix(0.86, 1.08, noise(vec2f(p.x * 5.0 + p.z * 5.0, p.y * 3.0)));
      // Rivets up the flanges.
      let q = vec2f(modulo(abs(p.x) - 2.35 + 0.15, 0.30) - 0.15, fract(p.y / 0.16) * 0.16 - 0.08);
      let r = length(vec2f(abs(q.x) - 0.105, q.y)); let see = visible(0.03, px) * step(0.5, abs(n.z)) * step(0.5, v.color.r);
      n = normalize(n + vec3f(sign(q.x) * (abs(q.x) - 0.105), q.y, 0) * 55.0 * smoothstep(0.019, 0.013, r) * see);
      c *= 1.0 - 0.45 * smoothstep(0.35, 0.0, p.y) * step(p.y, 1.0);
    }
    case 5u: { c *= vec3f(0.80, 0.79, 0.75) * mix(0.72, 1.0, noise(p.xz * 0.8) * 0.6 + 0.4 * noise(p.xz * 5.0)); gloss = 0.0;
      let leak = smoothstep(0.72, 0.86, noise(p.xz * 0.33 + 3.0)); c = mix(c, vec3f(0.34, 0.24, 0.14), leak * 0.5); }
    case 6u: {  // the track bed: a trough of dark water between concrete, ties with their blocks
      let x = abs(p.x) - TRACK_X; let tie = band(fract(p.z / 0.6), 0.0, 0.42, px / 0.6) * step(abs(x), 1.25); let trough = step(abs(x), 0.33);
      c = mix(vec3f(0.050, 0.046, 0.040), vec3f(0.085, 0.072, 0.056), tie) * mix(0.6, 1.3, noise(p.xz * 6.0));
      c = mix(c, vec3f(0.016, 0.017, 0.016), trough); s.rough = mix(0.85, 0.08, trough * step(0.35, noise(p.xz * vec2f(1.0, 0.5))));
      let paper = hash(floor(p.xz / 0.31)); c = mix(c, vec3f(0.45, 0.43, 0.38), step(0.988, paper) * step(length(fract(p.xz / 0.31) - 0.5), 0.2) * step(p.y, -1.0) * visible(0.1, px));
    }
    case 7u: { c = select(vec3f(0.16, 0.10, 0.06), vec3f(0.62, 0.63, 0.66), n.y > 0.5); s.rough = select(0.8, 0.22, n.y > 0.5); s.metal = select(0.0, 1.0, n.y > 0.5); }
    case 8u: { c *= mix(0.5, 1.15, noise(vec2f(p.z * 0.8 + p.x, p.y * 2.0)) * 0.7 + 0.3 * noise(p.zy * 7.0)); gloss = 0.1; }
    case 9u: { c *= mix(0.55, 1.2, noise(vec2f(p.z * 1.6 + floor(p.x * 9.0) * 7.0, p.x * 60.0 + p.y * 60.0))); }
    case 10u, 27u: { c = srgb(art(second_line, v.uv, ux, uy).rgb); glow = c * max(v.data.w - 1.0, 0.0); open = min(open, 1.0); s.metal = 0.0; }
    case 15u: { c = srgb(art(second_line, cell_uv(stop, v.uv) + vec2f(0.0, 480.0 / 2048.0), ux * vec2f(0.25, 0.039), uy * vec2f(0.25, 0.039)).rgb); }
    case 16u: { c = srgb(art(second_line, v.uv, ux, uy).rgb) * 0.92; }
    case 11u, 25u: { glow = c * v.data.w * select(1.0, abs(v.inst.y), tag == 25u); open = 0.0; gloss = 0.0; share = 0.0; }
    case 12u: {  // steps, wet with what comes down on people's boots
      let wet = smoothstep(0.38, 0.62, noise(p.xz * vec2f(2.2, 3.0)) + 0.15 * smoothstep(60.0, 82.0, p.z)); let slush = smoothstep(76.5, 82.0, p.z) * smoothstep(0.42, 0.62, noise(p.xz * 5.0) + 0.25 * smoothstep(0.5, 1.0, abs(p.x)));
      c *= mix(0.75, 1.05, noise(p.xz * 9.0)) * (1.0 - 0.45 * wet); c = mix(c, vec3f(0.62, 0.64, 0.68), slush * step(0.5, n.y)); s.rough = mix(mix(0.6, 0.09, wet), 0.8, slush);
    }
    case 13u: { if (v.color.r > 0.5) { c *= mix(0.90, 1.05, noise(vec2f(p.x * 3.0 + p.z * 3.0, p.y * 90.0))); s.rough = 0.27 + 0.10 * noise(p.xy * 4.0 + p.z); } }
    case 14u: {  // the street, up there
      let up = sat((p.y - 8.6) / 2.4); glow = mix(vec3f(1.0, 0.86, 0.66) * 0.35, vec3f(0.75, 0.86, 1.0), up) * v.inst.y; c = vec3f(0); open = 0.0; gloss = 0.0;
    }
    case 20u: {  // stainless, ribbed below the windows and brushed above
      let rib = step(p.y, 0.80) * step(-0.62, p.y); let w = fract(p.y / 0.075) - 0.5;
      n = normalize(n + vec3f(0.0, w * 1.1 * rib * visible(0.05, px), 0.0)); c *= mix(0.80, 1.0, 1.0 - rib * 0.35 * smoothstep(0.35, 0.5, abs(w)));
      s.rough = 0.24 + 0.10 * noise(vec2f(p.z * 60.0, p.y * 3.0)) * visible(0.02, px); c *= mix(0.72, 1.0, smoothstep(-0.95, 0.4, p.y) * 0.7 + 0.3 * noise(p.zy * vec2f(0.6, 2.0)));
    }
    case 21u, 32u: { c *= vec3f(0.90, 0.895, 0.87) * mix(0.96, 1.02, noise(p.yz * 7.0)); let seam = 1.0 - band(abs(fract(p.z / 1.57) - 0.5), 0.004, 1.0, px / 1.57); c *= 1.0 - 0.35 * seam * step(0.5, abs(n.x) + abs(n.y)); }
    case 22u: {  // a scoop for each
      let u = fract((abs(p.z) - 0.95 - select(0.0, 5.0, abs(p.z) > 5.0)) / select(0.5167, 0.5333, abs(p.z) > 5.0)) - 0.5; let dip = smoothstep(0.5, 0.36, abs(u));
      c *= mix(0.55, 1.05, dip); n = normalize(n + vec3f(0, 0, -u * 0.55 * smoothstep(0.1, 0.45, abs(u)) * sign(p.z)));
    }
    case 23u: {  // speckled rubber, wet by the doors
      c *= 0.62 + 0.75 * step(0.82, hash(floor(p.xz / 0.006))) * visible(0.006, px) + 0.13 * (1.0 - visible(0.006, px));
      let bay = abs(modulo(p.z + 2.5, 5.0) - 2.5); let wet = smoothstep(0.50, 0.66, noise(p.xz * vec2f(2.6, 1.7) + v.seed * 40.0) + 0.24 * smoothstep(2.2, 0.0, bay));
      let salt = smoothstep(0.62, 0.8, noise(p.xz * 5.0 + 11.0 + v.seed * 9.0)) * (1.0 - wet); c = mix(c * (1.0 - 0.35 * wet), vec3f(0.38, 0.39, 0.40), salt * 0.28); s.rough = mix(0.34, 0.06, wet); gloss = 1.0 + wet;
    }
    case 24u: { s.rough = 0.14 + 0.08 * noise(vec2f(p.y * 3.0, p.z * 3.0)); }
    case 26u: {  // the route: stops still to come are lit, the next one blinks
      c = srgb(art(second_line, v.uv, ux, uy).rgb); let many = select(11.0, 9.0, second_line); let u = v.uv.x * many; let k = floor(u); let up = v.inst.y >= 0.0; let at = v.inst.x - select(0.0, 64.0, second_line);
      let r = length(vec2f((fract(u) - 0.5) * 3.2 / many, (v.uv.y * 16.0 - 7.5 - 0.71875) * 0.20));
      let ahead = select(at - k, k - at, up);
      var on = step(-0.02, ahead); if (ahead > 0.02 && ahead < 1.0) { on = step(0.45, fract(F.cam.w * 1.1)); } if (abs(ahead) < 0.02) { on = 1.0; }
      let lamp = smoothstep(0.0155, 0.0125, r); c = mix(c, vec3f(0.03), lamp); glow = vec3f(1.0, 0.44, 0.06) * lamp * on * 3.2 * abs(v.inst.y); open = 1.0;
    }
    case 28u: { gloss = 0.6; }
    case 29u: { let back = v.inst.z; glow = select(vec3f(1.0, 0.97, 0.88) * 26.0, vec3f(1.0, 0.05, 0.03) * 3.0, back > 0.5); open = 0.0; gloss = 0.0; }
    case 30u: { c *= mix(0.92, 1.03, noise(vec2f(p.z * 40.0, p.y * 1.5))); s.rough = 0.27; }
    case 31u: { let q = v.uv + vec2f(0.0, select(64.0 / 2048.0, 0.0, v.inst.y >= 0.0)); c = srgb(art(second_line, q, ux, uy).rgb); glow = c * v.data.w; open = 0.3; }
    case 40u: { c *= mix(0.45, 1.2, noise(vec2f(p.z * 1.1, p.y * 0.8)) * 0.6 + 0.4 * noise(p.zy * 6.0)) * vec3f(1.0, 0.93, 0.82); let run = smoothstep(0.62, 0.8, noise(vec2f(p.z * 2.3, p.y * 0.2 + 4.0))); c = mix(c, vec3f(0.12, 0.115, 0.10), run * 0.5); gloss = 0.0; }
    case 41u: { c *= mix(0.6, 1.1, noise(vec2f(p.y * 3.0, p.z * 9.0))) * vec3f(0.95, 0.80, 0.66); gloss = 0.15; }
    case 42u: { glow = c * v.data.w; open = 0.0; gloss = 0.0; share = 0.0; }
    default: {}
  }
  let r = reflect(look, n);
  var lit: Lit;
  let there = vec3f(v.world.x - UNDER_X, p.y, v.world.z);
  if (tag >= 40u) {
    // Which piece of the tunnel it is doesn't matter to the bulbs; the trains and the stations' light do.
    lit = Lit(tunnel_light(p, n) + train_light(p, there.z, n, v.inst.x, TRACK_X) + train_light(p, there.z, n, v.inst.y, -TRACK_X) + vec3f(0.006, 0.006, 0.007), 0.0);
  } else if (tag == 6u || tag == 7u || tag == 8u) {
    if (abs(p.z) <= 64.0 && v.inst.z < 5.0) { lit = platform_light(p, n, r, s.rough); }
    if (v.inst.w > 0.5) { lit = Lit(tunnel_light(p, n) + vec3f(0.005), 0.0); }
  } else if (tag >= 20u) {
    let shell = tag == 20u || tag == 31u || tag == 29u || (tag == 28u && abs(p.x) > 1.29) || ((tag == 30u || tag == 27u) && n.x * p.x > 0.0 && abs(p.x) > 1.27);
    if (shell) {
      // Outside: the platform's rows, as far as they go; else the dark.
      let q = vec3f(there.x, p.y, there.z - v.inst.w);
      if (abs(q.z) < 66.0) { lit = platform_light(q, n, r, s.rough); }
      lit.fall += vec3f(0.012, 0.011, 0.010);
    } else { lit = car_light(p, n, r, s.rough); lit.fall *= abs(v.inst.y); lit.shine *= abs(v.inst.y); }
  } else if (v.inst.z > 1.5 && p.y > 3.4 && tag < 20u) { lit = Lit(way_light(p, n), 0.12); }
  else { lit = platform_light(p, n, r, s.rough); }
  // What falls on it, what shines in it.
  let nv = sat(-dot(look, n)); let f = mix(vec3f(0.045), c, s.metal); let mirror = f + (1.0 - f) * pow(1.0 - nv, 5.0) * (1.0 - s.rough);
  let body = c * (1.0 - s.metal) * lit.fall * open * (1.0 - share);
  s.glow = glow + body + mirror * (lit.shine * 4.2 * gloss + lit.fall * s.metal * mix(0.16, 0.66, smoothstep(-0.5, 0.85, r.y))) * min(open + 0.2, 1.0) * TUBE_COLOR;
  s.color = c * mix(share * open, 0.55, s.metal); s.normal = n;
  return s;
}
