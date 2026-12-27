// Cars (blood/cars.blood builds them). data.x of a vertex says what it is; an instance's data is (paint, light flags,
// wheel roll, 1 when moving); its seed decides how much snow lies on a parked one and how dirty it is.
// The painted skin is one surface: this file draws its glass, lamps, grille, doors and lettering from each model's
// measurements (blood/car_kit.blood), so they stay crisp however coarse the mesh.
@group(2) @binding(0) var<storage, read> kit: array<vec4u>;   // 12 rows a model, then the letters
const C_PAINT = 0; const C_RUBBER = 2; const C_RIM = 3; const C_TRIM = 4; const C_TAIL = 6; const C_PLATE = 8;
const C_SIGN = 9; const C_UNDER = 10; const C_SNOW = 11; const C_WHITE = 12; const C_CHROME = 15;
const DRIVING = 1u; const BRAKING = 2u; const LEFT_SIGNAL = 4u; const RIGHT_SIGNAL = 8u; const TAXI_SIGN = 16u;

// How deep the snow lies on a parked car (m): some were out this morning, some haven't moved since the storm.
fn snow_depth(seed: f32) -> f32 {
  let h = fract(seed * 7.31);
  let cover = smoothstep(0.1, 0.9, F.weather.x);
  var d = 0.012;
  if (h > 0.3) { d = 0.035 + (h - 0.3) * 0.22; }
  if (h > 0.74) { d = 0.17 + (h - 0.74) * 1.1; }
  return d * cover * (1.0 + 2.5 * max(F.weather.x - 0.9, 0.0) * 2.0);
}

fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let kind = i32(i.data.x + 0.5);
  var p = i.p; var n = i.n.xyz;
  // Only the yellow ones carry a roof light.
  if (kind == C_SIGN && i32(inst.data.x + 0.5) != 12) { return Local(vec3f(0.0, 0.6, 0.0), vec3f(0, 1, 0)); }
  if (kind == C_SNOW) {
    let depth = snow_depth(inst.seed);
    // Moving cars have had theirs blown off.
    if (inst.data.w > 0.5 || depth < 0.03) { return Local(vec3f(0.0, 0.6, 0.0), vec3f(0, 1, 0)); }
    let prof = i.data.z;
    let lumps = noise(p.xz * 3.2 + inst.seed * 40.0) * 0.7 + noise(p.xz * 9.0 + inst.seed * 13.0) * 0.3;
    let deep = smoothstep(0.17, 0.42, depth);
    let rim = 1.0 - prof;
    let thick = depth * (0.82 + 0.36 * lumps);
    p.y = i.data.y + thick * prof - 0.006 * (1.0 - prof);
    // Deep snow spills over the edges and down the sides.
    let spill = deep * rim * rim;
    p.y -= spill * clamp(i.data.y - 0.75, 0.0, 0.24) * (0.7 + 0.6 * lumps);
    p.x += sign(p.x) * spill * max(i.data.w + 0.04 - abs(p.x), 0.0) * smoothstep(0.3, 0.6, abs(p.x) / max(i.data.w, 0.1));
    let slope = vec2f(i.uv.x, i.uv.y) + (i.color.rg - 0.5) * 16.0 * thick;
    n = normalize(vec3f(-slope.x, 1.0, -slope.y));
    if (rim > 0.9 && abs(i.p.x) > 0.3) { n = normalize(n + vec3f(sign(i.p.x) * 1.2 * deep, 0.0, 0.0)); }
    return Local(p, n);
  }
  if (kind == C_RUBBER || kind == C_RIM || kind == C_CHROME || kind == C_UNDER) {
    // Wheels turn about their axles (data.yz); other parts of these stuffs have none.
    if (i.data.y > 0.1) {
      let c = cos(inst.data.z); let s = sin(inst.data.z);
      let d = vec2f(p.y - i.data.y, p.z - i.data.z);
      p.y = i.data.y + c * d.x - s * d.y; p.z = i.data.z + s * d.x + c * d.y;
      n = vec3f(n.x, c * n.y - s * n.z, s * n.y + c * n.z);
    }
  }
  return Local(p, n);
}

fn paint_color(k: i32) -> vec4f {  // sRGB, how metallic
  switch k {
    case 0: { return vec4f(0.90, 0.90, 0.89, 0.0); }   // white
    case 1: { return vec4f(0.07, 0.07, 0.08, 0.0); }   // black
    case 2: { return vec4f(0.72, 0.74, 0.76, 0.8); }   // silver
    case 3: { return vec4f(0.49, 0.51, 0.54, 0.7); }   // mid gray
    case 4: { return vec4f(0.27, 0.28, 0.31, 0.6); }   // dark gray
    case 5: { return vec4f(0.10, 0.16, 0.34, 0.5); }   // dark blue
    case 6: { return vec4f(0.62, 0.07, 0.07, 0.3); }   // red
    case 7: { return vec4f(0.14, 0.34, 0.66, 0.4); }   // blue
    case 8: { return vec4f(0.10, 0.25, 0.18, 0.4); }   // dark green
    case 9: { return vec4f(0.74, 0.68, 0.56, 0.3); }   // beige
    case 10: { return vec4f(0.34, 0.22, 0.14, 0.3); }  // brown
    case 12: { return vec4f(0.98, 0.72, 0.04, 0.0); }  // taxi yellow
    case 13: { return vec4f(0.90, 0.91, 0.92, 0.0); }  // MTA white
    default: { return vec4f(0.86, 0.40, 0.08, 0.0); }  // orange
  }
}

// A line about 1 pixel or `half` m wide around x = 0.
fn line(x: f32, half: f32, px: f32) -> f32 { return sat((half + 0.5 * px - abs(x)) / max(px, 1e-4)) * sat(2.0 * half / max(px, 1e-4)); }
fn inside(x: f32, a: f32, b: f32, px: f32) -> f32 { return sat((min(x - a, b - x)) / max(px, 1e-4) + 0.5); }
fn segment(p: vec2f, a: vec2f, b: vec2f) -> f32 {
  let d = b - a; return length(p - a - d * sat(dot(p - a, d) / dot(d, d)));
}

fn row(model: i32, k: i32) -> vec4f { return bitcast<vec4f>(kit[model * 12 + k]); }

// Letters: five by six dots each, codes 0-9 then A-Z (10..35), a dash 36, a space 37.
fn dot_at(code: i32, x: i32, y: i32) -> f32 {
  if (x < 0 || x > 4 || y < 0 || y > 5) { return 0.0; }
  let bits = kit[108 + code / 4][code % 4];
  return f32((bits >> u32(y * 5 + x)) & 1u);
}
// The cover of a letter at q (0..1 across and up its cell); soft: the pixel's size in cells' heights.
fn glyph(code: i32, q: vec2f, soft: f32) -> f32 {
  let g = vec2f((q.x - 0.1) / 0.8 * 5.0 - 0.5, (1.0 - q.y) * 6.0 - 0.5);
  let c = vec2i(floor(g)); let f = g - floor(g);
  let a = mix(dot_at(code, c.x, c.y), dot_at(code, c.x + 1, c.y), f.x);
  let b = mix(dot_at(code, c.x, c.y + 1), dot_at(code, c.x + 1, c.y + 1), f.x);
  return sat((mix(a, b, f.y) - 0.45) / clamp(soft * 6.0, 0.08, 1.0) + 0.5);
}
fn word_new_york(k: i32) -> i32 { switch k { case 0: { return 23; } case 1: { return 14; } case 2: { return 32; } case 4: { return 34; } case 5: { return 24; } case 6: { return 27; } case 7: { return 20; } default: { return 37; } } }
fn word_nyc_taxi(k: i32) -> i32 { switch k { case 0: { return 23; } case 1: { return 34; } case 2: { return 12; } case 4: { return 29; } case 5: { return 10; } case 6: { return 33; } case 7: { return 18; } default: { return 37; } } }
// "5 AV UPTOWN".
fn word_route(k: i32) -> i32 { switch k { case 0: { return 5; } case 2: { return 10; } case 3: { return 31; } case 5: { return 30; } case 6: { return 25; } case 7: { return 29; } case 8: { return 24; } case 9: { return 32; } case 10: { return 23; } default: { return 37; } } }
// A cab's medallion number: digit, letter, two digits.
fn medallion(seed: f32, k: i32) -> i32 {
  let h = hash(vec2f(seed * 913.0, f32(k)));
  if (k == 1) { return 10 + i32(h * 25.9); }
  return i32(h * 9.99);
}

// Inside all of t's limits, their corners rounded by r: positive inside (m).
fn rounded(t: vec4f, r: f32) -> f32 {
  let low = min(min(t.x, t.y), min(t.z, t.w));
  if (low <= 0.0) { return low; }
  return r - length(max(vec4f(r) - t, vec4f(0.0)));
}
fn cover(d: f32, px: f32) -> f32 { return sat(d / px + 0.5); }

struct Cabin { color: vec3f, out_there: f32 }
// What lies behind the glass at p (the car's own space) looking along d: seat backs and headrests, the wheel, the
// dash, or through to the far windows.
fn cabin(m: i32, p: vec3f, d: vec3f) -> Cabin {
  let size = row(m, 0); let lines = row(m, 1); let axles = row(m, 2); let posts = row(m, 8);
  let belt = 0.5 * (lines.x + lines.y);
  let half = size.z;
  let bz = select(posts.w, posts.x, posts.x > -8.0);
  let dash = axles.x - 0.5;
  var best = 1e9;
  var c = Cabin(vec3f(0.006), 0.0);
  for (var k = 0; k < 2; k++) {
    let zs = bz + select(-0.72, 0.16, k == 0);
    let t = (zs - p.z) / select(d.z, 1e-4, abs(d.z) < 1e-4);
    if (t > 0.0 && t < best && zs > size.y + 0.5) {
      let q = p + d * t;
      let sx = abs(q.x) - min(0.38, half - 0.45);
      let back = pow(abs(sx) / 0.23, 6.0) + pow(max(q.y - belt + 0.25, 0.0) / 0.36, 4.0) < 1.0 && q.y > belt - 0.6;
      let rest = pow(abs(sx) / 0.11, 4.0) + pow(abs(q.y - belt - 0.21) / 0.085, 4.0) < 1.0 || (abs(sx) < 0.05 && q.y < belt + 0.17 && q.y > belt);
      if ((back || rest) && abs(q.x) < half - 0.12) { best = t; c.color = vec3f(0.019, 0.017, 0.016) * (0.7 + 0.5 * sat((q.y - belt + 0.3) * 2.0)); }
    }
  }
  // The steering wheel, on the driver's side.
  let hub = vec3f(min(0.38, half - 0.45), belt - 0.01, dash - 0.26);
  let axis = vec3f(0.0, 0.34, 0.94);
  let facing = dot(d, axis);
  let tw = dot(hub - p, axis) / select(facing, 1e-4, abs(facing) < 1e-4);
  if (tw > 0.0 && tw < best) {
    let q = p + d * tw - hub;
    let r = length(q);
    if ((r > 0.155 && r < 0.2) || (r < 0.17 && abs(q.y) < 0.022)) { best = tw; c.color = vec3f(0.012); }
  }
  let td = (belt - 0.015 - p.y) / min(d.y, -1e-4);
  if (td > 0.0 && td < best) {
    let q = p + d * td;
    if (q.z > dash - 0.08 && q.z < dash + 0.6 && abs(q.x) < half - 0.1) { best = td; c.color = vec3f(0.016, 0.016, 0.018); }
  }
  // Right through: out of the far side's windows, or the back's.
  if (best > 1e8 && abs(d.z) > abs(d.x)) {
    // Along the car: out of the far end's glass.
    let zf = select(size.y + 0.75, axles.x - 0.55, d.z > 0.0);
    let q = p + d * ((zf - p.z) / select(d.z, 1e-4, abs(d.z) < 1e-4));
    if (q.y > belt + 0.05 && q.y < lines.w - 0.07 && abs(q.x) < half - 0.36) { c.out_there = 0.7; }
  } else if (best > 1e8) {
    let tx = (-sign(p.x) * (half - 0.22) - p.x) / select(d.x, 1e-4, abs(d.x) < 1e-4);
    if (tx > 0.15) {
      let q = p + d * tx;
      if (q.y > belt + 0.03 && q.y < lines.w - 0.05 && q.z < posts.z - 0.1 && q.z > posts.w + 0.3 && abs(q.z - bz) > 0.07) { c.out_there = 1.0; }
    }
  }
  return c;
}

// The painted skin: paint, and everything drawn on it.
fn skin(v: V, l: vec3f, ln: vec3f, px: f32, look: vec3f) -> Surface {
  let m = clamp(i32(v.data.y + 0.5), 0, 8);
  let size = row(m, 0); let lines = row(m, 1); let axles = row(m, 2);
  let a = v.data.z; let b = v.data.w; let h = v.uv.x;
  let x = l.x; let y = l.y; let z = l.z; let ax = abs(x);
  let mid = 0.5 * (size.x + size.y);
  let moving = v.inst.w > 0.5;
  let flags = u32(v.inst.y + 0.5);
  let night = F.sun_color.w;
  let coat = i32(v.inst.x + 0.5);
  let pick = paint_color(coat);
  let whole = a < 90.0;   // not one of the bolted-on parts
  var s = plain(srgb(pick.rgb), normalize(v.normal), 0.075);
  s.metal = pick.a * 0.55;
  if (pick.a > 0.2) { s.rough = 0.11; s.color *= 1.0 + 0.12 * visible(0.02, px) * (hash3(floor(l * 260.0)) - 0.5); }
  let top = sat((ln.y - 0.5) * 4.0);
  let side = smoothstep(0.7, 0.9, abs(ln.x));
  let arch = min(length(vec2f(z - axles.x, y - axles.z)), length(vec2f(z - axles.y, y - axles.z)));

  if (!whole) { return s; }
  let seams = row(m, 9); let lower = row(m, 6); let low2 = row(m, 7); let posts = row(m, 8);
  let extra = row(m, 4);

  // Door gaps, handles' recesses, the hood's and trunk's shut lines, the filler flap.
  var groove = 0.0;
  if (side > 0.0 && m != 8) {
    for (var k = 0; k < 3; k++) {
      let at = seams[k];
      if (at < -10.0) { continue; }
      let lean = select(0.0, 0.16 * sat((y - lines.y) * 3.0 + 0.2), k == 2);
      groove = max(groove, line(z - at + lean, 0.004, px) * inside(y, size.w + 0.16, lines.y + 0.02, px));
      if (k < 2) {
        let e = length(vec2f((z - at - 0.17) / 0.11, (y - lower.w) / 0.038));
        s.color *= 1.0 - 0.45 * sat((1.0 - e) * 0.11 / px) * visible(0.05, px);
      }
    }
    if (seams.x > -10.0) { groove = max(groove, line(y - size.w - 0.17, 0.003, px) * inside(z, seams.x, seams.z, px)); }
    if (x < 0.0 && m < 4) {
      let cap = length(vec2f(z - axles.y + 0.02, y - axles.z - 0.56));
      groove = max(groove, line(cap - 0.085, 0.003, px));
    }
  }
  if (top > 0.0 && m != 8 && m != 7) {
    let hood = inside(z, axles.x - 0.55, size.x - 0.16, px) * step(h, 0.06);
    let trunk = inside(z, size.y + 0.1, axles.y - 0.15, px) * step(h, 0.1) * select(0.0, 1.0, m == 0);
    groove = max(groove, line(ax - (size.z - 0.2), 0.004, px) * max(hood, trunk) * top);
  }
  // The nose's and tail's shut lines: bumper covers, the hatch, trunk or tailgate, a van's two doors.
  let foot = lines_clad(m);
  var reflector = 0.0;
  if (m != 7 && m != 8) {
    let hw = size.z;
    if (b < 0.05 && z < mid) {
      groove = max(groove, line(y - foot - 0.15, 0.004, px));
      var lid = 1.0;
      if (m == 0) { lid = rounded(vec4f(hw * 0.7 - ax, y - 0.72, 1.0, 1.0), 0.08); }
      else if (m == 4) { lid = rounded(vec4f(hw - 0.13 - ax, y - 0.78, 1.31 - y, 1.0), 0.05); }
      else { lid = rounded(vec4f(hw * 0.8 - ax, y - foot - 0.25, lines.w + 0.02 - y, 1.0), 0.1); }
      if (m != 0) { groove = max(groove, line(lid, 0.004, px)); }
      else { groove = max(groove, line(lid, 0.004, px) * step(y, 0.99)); }
      if (m == 5) { groove = max(groove, line(x, 0.004, px) * step(foot + 0.2, y)); }
      reflector = inside(ax, hw * 0.55, hw * 0.76, px) * inside(y, foot + 0.035, foot + 0.065, px);
    }
    if (a < 0.05 && z > mid) { groove = max(groove, line(y - foot - 0.1, 0.003, px) * step(lower.x + 0.1, ax)); }
  }
  s.color *= 1.0 - 0.8 * groove;

  // Black plastic: along the rockers, the bumpers' feet, and round the taller cars' arches.
  let ends = max(step(a, 0.25), step(b, 0.25));
  var black = max(1.0 - smoothstep(size.w + 0.13, size.w + 0.13 + px, y), ends * (1.0 - smoothstep(lines_clad(m), lines_clad(m) + px, y)));
  if (axles.w > 0.5) { black = max(black, sat((axles.z + 0.14 - arch) / px + 0.5) * step(y, axles.z * 2.3)); }
  if (m == 8) { black = 1.0 - smoothstep(0.55, 0.56, y); }

  // Grille and intake in the nose.
  var mouth = 0.0; var bright = 0.0; var slot = 0.0;
  if (a < 0.0 && z > mid && m != 8) {
    let g0 = lower.y; let g1 = lower.z;
    let gw = lower.x * (1.0 - 0.14 * sat((g1 - y) / max(g1 - g0, 0.01)));
    let g = rounded(vec4f(gw - ax, y - g0, g1 - y, 1.0), 0.04);
    let style = i32(extra.z + 0.5);
    mouth = cover(g, px);
    let near = visible(0.035, px);
    if (style == 0) { slot = stripes((y - g0) * 27.0, 0.3, px * 27.0) * mouth; }
    if (style == 1) { slot = max(stripes(x * 30.0 + y * 17.0, 0.18, px * 34.0), stripes(x * 30.0 - y * 17.0, 0.18, px * 34.0)) * mouth * near; }
    if (style == 2) { slot = max(line(fract((y - g0) / (g1 - g0) * 3.0) - 0.5, 0.09, px * 3.0 / (g1 - g0)), line(x, 0.012, px)) * mouth; }
    bright = (cover(g + 0.022, px) - mouth) * select(1.0, 0.0, style == 1);
    let low = rounded(vec4f(low2.x - ax, y - low2.y, low2.z - y, 1.0), 0.05);
    let lm = cover(low, px);
    slot = max(slot, stripes((y - low2.y) * 34.0, 0.14, px * 34.0) * lm * near * 0.6);
    mouth = max(mouth, lm);
    let fog = rounded(vec4f(ax - size.z * 0.68, size.z * 0.82 - ax, y - low2.y - 0.01, low2.y + 0.055 - y), 0.02);
    slot *= 1.0 - cover(fog, px); mouth = max(mouth, cover(fog + 0.02, px));
    bright = max(bright, cover(fog - 0.008, px) * 0.6);
    // A skid plate under it on the taller cars.
    if (axles.w > 0.5) { bright = max(bright, inside(y, low2.y - 0.055, low2.y - 0.012, px) * inside(ax, -1.0, low2.x * 0.8, px)); }
  }

  // The glass: windshield, rear window and the side windows, between their pillars.
  let gtop = lines.w;
  let bus = m == 8;
  var glass = -1.0;
  var sidelight = false;
  if (z > mid) { glass = rounded(vec4f(-a - 0.05, h - select(0.012, -0.14, bus), gtop - y, 1.0), 0.07); }
  if (extra.w > 0.5 && z < mid) { glass = max(glass, rounded(vec4f(-b - 0.07, y - row(m, 11).x, gtop - 0.025 - y, 1.0), 0.07)); }
  let beside = rounded(vec4f(min(a - 0.085, b - low2.w), h, gtop - y, min(z - posts.w, posts.z - z)), 0.07);
  if (beside > glass) { glass = beside; sidelight = true; }
  var pane = cover(glass, px);
  var post = 0.0;
  if (sidelight) {
    if (bus) { post = line(fract((z + 0.7) / 1.4) - 0.5, 0.04, px / 1.4); }
    else { post = max(line(z - posts.x, 0.045, px), line(z - posts.y, 0.028, px)); }
  }
  // Frames round the panes, and the chrome line under a sedan's or a van's side windows.
  let frame = (cover(glass + 0.024, px) - pane) * step(0.0, h + 0.03);
  var chrome = 0.0;
  if (side > 0.5 && (m == 0 || m == 3)) { chrome = inside(h, -0.034, -0.022, px) * inside(z, posts.w, axles.x + 0.2, px) * step(low2.w, b) * step(0.3, a); }
  // The bus's doors, on the curb side.
  if (bus && x < 0.0 && side > 0.5) {
    let d1 = max(rounded(vec4f(z - 4.15, 5.35 - z, y - 0.42, 2.5 - y), 0.05), rounded(vec4f(z + 1.25, 0.05 - z, y - 0.42, 2.5 - y), 0.05));
    if (d1 > -0.03) {
      let leaf = cover(d1 - 0.06, px) * (1.0 - line(z - 4.75, 0.05, px) - line(z + 0.6, 0.05, px));
      pane = sat(leaf); post = 0.0; chrome = 0.0;
      black = max(black, cover(d1 + 0.03, px));
    }
  }

  // Cab lettering: the fleet's name on the front doors, the medallion behind.
  if (coat == 12 && side > 0.5 && (m == 6 || m == 3)) {
    let along = -sign(x) * (z - 0.5 * (seams.y + seams.z));
    let q = vec2f((along / 0.72 + 0.5) * 8.0, (y - (lines.y - 0.36)) / 0.13);
    if (q.x > 0.0 && q.x < 8.0 && q.y > 0.0 && q.y < 1.0) {
      s.color = mix(s.color, vec3f(0.01), glyph(word_nyc_taxi(i32(q.x)), vec2f(fract(q.x), q.y), px / 0.13) * visible(0.035, px));
    }
    let back = -sign(x) * (z - 0.5 * (seams.x + seams.y));
    let n = vec2f((back / 0.34 + 0.5) * 4.0, (y - (lines.y - 0.34)) / 0.11);
    if (n.x > 0.0 && n.x < 4.0 && n.y > 0.0 && n.y < 1.0) {
      s.color = mix(s.color, vec3f(0.01), glyph(medallion(v.seed, i32(n.x)), vec2f(fract(n.x), n.y), px / 0.11) * visible(0.03, px));
    }
    // The band of fares under them.
    let fare = inside(back, -0.2, 0.2, px) * inside(y, lines.y - 0.45, lines.y - 0.39, px) * stripes(z * 30.0, 0.5, px * 30.0);
    s.color = mix(s.color, vec3f(0.012), fare * visible(0.05, px));
  }
  if (coat == 13) {
    // The city bus's blue: the skirt, and a band under the roof.
    let blue = max(inside(y, 0.55, 1.05, px), inside(y, 2.6, 2.75, px));
    s.color = mix(s.color, srgb(vec3f(0.02, 0.22, 0.58)), blue);
  }

  s.color = mix(s.color, vec3f(0.016, 0.016, 0.018), black);
  s.rough = mix(s.rough, 0.52, black); s.metal *= 1.0 - black;
  s.color = mix(s.color, vec3f(0.3, 0.01, 0.008), reflector); s.rough = mix(s.rough, 0.1, reflector);
  if (mouth > 0.0) {
    s.color = mix(s.color, vec3f(0.004), mouth); s.rough = mix(s.rough, 0.5, mouth); s.metal *= 1.0 - mouth; s.open = mix(s.open, 0.45, mouth);
    let silver = step(0.5, extra.z) * step(extra.z, 2.5);
    s.color = mix(s.color, mix(vec3f(0.05), vec3f(0.35), silver * step(1.5, extra.z)), slot);
    s.metal = mix(s.metal, 0.7 * step(1.5, extra.z), slot);
  }
  if (bright > 0.0) { s.color = mix(s.color, vec3f(0.55, 0.57, 0.6), bright); s.metal = mix(s.metal, 1.0, bright); s.rough = mix(s.rough, 0.16, bright); }
  s.color = mix(s.color, vec3f(0.006), frame); s.rough = mix(s.rough, 0.12, frame); s.metal *= 1.0 - frame;
  if (chrome > 0.0) { s.color = mix(s.color, vec3f(0.6, 0.62, 0.65), chrome); s.metal = mix(s.metal, 1.0, chrome); s.rough = mix(s.rough, 0.14, chrome); }

  if (pane > 0.0) {
    var inner = Cabin(vec3f(0.006), 0.0);
    if (glass > -0.02 && px < 0.06) { inner = cabin(m, l, look); }
    // Black dots round the screen's edge, the pillar gloss black.
    let frit = (1.0 - cover(glass - 0.028, px)) * select(1.0, 0.0, sidelight);
    var g = mix(inner.color, vec3f(0.004), max(frit, post));
    s.color = mix(s.color, g, pane);
    s.rough = mix(s.rough, 0.025, pane); s.metal *= 1.0 - pane;
    s.glow = mix(vec3f(0.06, 0.08, 0.11) * (1.0 - night) * (1.0 - 0.5 * F.weather.x), vec3f(0.016, 0.012, 0.008), night) * inner.out_there * (1.0 - max(frit, post)) * pane;
    if (pane > 0.5) { s.kind = K_GLASS; }
  }

  // Lamps, wrapping the corners: a lens over a housing set back behind it.
  if (ln.y < 0.8 || m == 8) {
    let ahead = z > mid;
    let lamp = select(row(m, 5), row(m, 3), ahead);
    if (lamp.x > 0.0) {
      let u = select(b, a, ahead);
      let style = i32(extra.y + 0.5);
      var yc = lamp.x; var half = 0.5 * lamp.y;
      if (ahead) {
        yc += extra.x * smoothstep(0.0, lamp.w, u);
        half *= (1.0 - 0.42 * smoothstep(-0.1, lamp.w, u)) * (0.72 + 0.28 * smoothstep(-lamp.z, -lamp.z + 0.22, u));
      }
      var d = rounded(vec4f(u + lamp.z, lamp.w - u, half - abs(y - yc), 1.0), 0.028);
      // A bar of light right across the tail.
      if (!ahead && style == 2 && u < 0.0) { d = max(d, 0.022 - abs(y - lamp.x - 0.02)); }
      let lens = cover(d, px);
      let rim = cover(d + 0.008, px) - lens;
      s.color = mix(s.color, vec3f(0.008), rim); s.metal *= 1.0 - rim; s.rough = mix(s.rough, 0.2, rim);
      if (lens > 0.0) {
        // Parallax: where the line of sight meets the housing, 5 cm behind.
        let t = 0.05 / max(-dot(look, ln), 0.3);
        let along = normalize(cross(vec3f(0.0, 1.0, 0.0), ln) + vec3f(1e-5, 0.0, 0.0)) * sign(x) * select(-1.0, 1.0, ahead);
        let u2 = u + dot(look, along) * t; let y2 = y + look.y * t;
        var c: vec3f; var metal = 0.0; var glow = vec3f(0.0);
        let driving = moving && (flags & DRIVING) != 0u;
        if (ahead) {
          // Chrome reflector, two projectors, and the LED line along the top.
          let k = sat((y2 - yc) / max(half, 0.01) * 0.5 + 0.5);
          c = mix(vec3f(0.025), vec3f(0.24, 0.26, 0.3), k * k); metal = 0.85;
          let big = max(half * 0.55, 0.02);
          let r1 = length(vec2f(u2 + lamp.z * 0.42, y2 - yc + 0.006));
          let r2 = length(vec2f(u2 + lamp.z * 0.42 - big * 2.5, y2 - yc + 0.006));
          let r = min(r1, r2);
          let ball = cover(big - r, px); let ring = cover(big + 0.009 - r, px) - ball;
          c = mix(c, vec3f(0.3, 0.32, 0.35), ring);
          c = mix(c, mix(vec3f(0.012, 0.016, 0.022), vec3f(0.16, 0.19, 0.25), sat(1.0 - length(vec2f(u2 + lamp.z * 0.42 - 0.012, y2 - yc - 0.012)) / (big * 0.55))), ball);
          metal = mix(metal, 0.2, ball);
          let led = line(y - (yc + half - 0.015), 0.0065, px) * cover(d - 0.008, px);
          c = mix(c, vec3f(0.8, 0.82, 0.85), led); metal *= 1.0 - led;
          if (driving) {
            glow = vec3f(1.0, 0.95, 0.85) * (ball * (0.05 + 9.0 * night) + led * (0.75 + 2.0 * night) + 0.5 * night * k);
          }
        } else {
          c = vec3f(0.11, 0.003, 0.004);
          // Thin lines of light: a bracket round a slim lamp, two uprights in a tall one.
          let u0 = -lamp.z + 0.028; let u1 = lamp.w - 0.024;
          var sig: f32;
          if (style == 1) {
            let tall = inside(y2, yc - half + 0.035, yc + half - 0.035, px);
            sig = max(max(line(u2 - u1, 0.007, px), line(u2 - u0, 0.007, px)) * tall, line(y2 - (yc + half - 0.038), 0.007, px) * inside(u2, u0, u1, px));
          } else {
            sig = max(line(y2 - (yc + half - 0.02), 0.006, px), line(y2 - (yc - half + 0.02), 0.005, px) * step(-0.05, u2)) * inside(u2, -lamp.z + 0.02, u1, px);
            sig = max(sig, line(u2 - u1, 0.007, px) * inside(y2, yc - half + 0.018, yc + half - 0.018, px));
          }
          if (style == 2 && u < -lamp.z) { sig = line(y - lamp.x - 0.02, 0.006, px); }
          // By day too the lines stand out of the dark red.
          c = mix(c, vec3f(0.75, 0.05, 0.04), sig);
          var on = 0.0;
          if (driving) { on = 0.12 + 1.1 * night; }
          if (moving && (flags & BRAKING) != 0u) { on = 0.9 + 2.4 * night; }
          glow = vec3f(1.0, 0.035, 0.02) * (sig * (on * 1.6 + 0.07) + 0.16 * on);
        }
        let left = x > 0.0;
        let blinking = ((flags & LEFT_SIGNAL) != 0u && left) || ((flags & RIGHT_SIGNAL) != 0u && !left);
        if (moving && blinking && u > lamp.w - 0.15 && fract(F.cam.w * 1.4) < 0.5) { c = vec3f(0.6, 0.3, 0.02); glow = vec3f(1.0, 0.45, 0.02) * (1.2 + 2.0 * night); metal = 0.0; }
        s.color = mix(s.color, c, lens); s.metal = mix(s.metal, metal, lens); s.rough = mix(s.rough, 0.04, lens);
        s.glow = mix(s.glow, glow, lens);
        if (lens > 0.5) { s.kind = K_PLAIN; }
      }
    }
  }
  // The bus's sign over the windshield: amber letters.
  if (bus && z > mid && a < -0.3) {
    let q = vec2f((x + 0.85) / 1.7, (y - 2.66) / 0.27);
    let board = inside(q.x, 0.0, 1.0, px / 1.7) * inside(q.y, 0.0, 1.0, px / 0.27);
    if (board > 0.0) {
      let t = vec2f((q.x - 0.05) / 0.9 * 11.0, (q.y - 0.16) / 0.68);
      var on = 0.0;
      if (t.x > 0.0 && t.x < 11.0 && t.y > 0.0 && t.y < 1.0) { on = glyph(word_route(i32(t.x)), vec2f(fract(t.x), t.y), px / 0.18); }
      s.color = mix(s.color, vec3f(0.008), board); s.rough = 0.1;
      s.glow = vec3f(1.0, 0.55, 0.05) * on * (0.7 + 1.5 * night) * board;
    }
  }
  return s;
}
// Where a model's black bumper feet end.
fn lines_clad(m: i32) -> f32 { return row(m, 9).w; }

fn surface(v: V) -> Surface {
  let kind = i32(v.data.x + 0.5);
  let l = v.local; let ln = normalize(v.local_normal);
  let px = max(length(fwidth(l)), 1e-4);
  let meters = vec2f(v.world.x + v.world.y * 0.7, v.world.z - v.world.y * 0.4);
  let mdx = dpdx(meters); let mdy = dpdy(meters);
  let fuv = fwidth(v.uv);
  // The line of sight in the car's own space, from how the two spaces move across the screen.
  let wx = dpdx(v.rel); let wy = dpdy(v.rel); let lx = dpdx(v.local); let ly = dpdy(v.local);
  var nw = normalize(cross(wx, wy)); var nl = normalize(cross(lx, ly));
  let eye = normalize(v.rel);
  if (dot(nw, eye) > 0.0) { nw = -nw; nl = -nl; }
  let r1 = cross(wy, nw); let r2 = cross(nw, wx); let det = dot(wx, r1);
  var look = -ln;
  if (abs(det) > 1e-14) { look = normalize(lx * (dot(eye, r1) / det) + ly * (dot(eye, r2) / det) + nl * dot(eye, nw)); }
  let flags = u32(v.inst.y + 0.5);
  let moving = v.inst.w > 0.5;
  let night = F.sun_color.w;
  let depth = select(snow_depth(v.seed), 0.0, moving);
  var n = normalize(v.normal);
  let under = mix(0.45, 1.0, smoothstep(0.1, 0.7, l.y));
  var s = plain(vec3f(0.02), n, 0.6);
  s.open = under;
  if (kind == C_SNOW) {
    let soft = scan_grad(M_SNOW_CLUMPS, meters, mdx, mdy);
    let near = visible(0.25, px);
    let e = 0.05; let q = meters * 6.0;
    let h = noise(q) + 0.5 * noise(q * 2.3);
    let bump = vec3f(h - (noise(q + vec2f(e * 6.0, 0)) + 0.5 * noise((q + vec2f(e * 6.0, 0)) * 2.3)), 0.0,
      h - (noise(q + vec2f(0, e * 6.0)) + 0.5 * noise((q + vec2f(0, e * 6.0)) * 2.3)));
    s.normal = normalize(n + bump * 0.22 * near + vec3f(soft.slope.x, 0.0, soft.slope.y) * 0.25);
    s.color = snow_color(v.world) * mix(0.95, 1.05, soft.height) * mix(1.0, soft.ao, 0.15);
    s.rough = 0.82; s.kind = K_SNOW; s.open = 0.95;
    return s;
  }

  // What the road throws up: salt dried white, brown slush along the sills, the tail worst of all.
  let grain = noise(vec2f(l.z * 7.0 + v.seed * 51.0, l.y * 17.0 + l.x * 5.0));
  let streak = noise(vec2f(l.z * 2.2 + l.x * 2.0 - l.y * 3.0, l.y * 9.0 + v.seed * 7.0));
  let dirty = (0.35 + 0.65 * fract(v.seed * 3.7)) * (0.5 + 0.5 * F.weather.x);
  var salt = 1.0 - smoothstep(0.25, 0.72, l.y + (streak - 0.5) * 0.45);
  var slush = 1.0 - smoothstep(0.22, 0.42, l.y + (grain - 0.5) * 0.3);
  var stuff = vec3f(0.0);  // how much snow in this spot: dusting or scraps
  if (kind == C_PAINT) {
    let m = clamp(i32(v.data.y + 0.5), 0, 8);
    let axles = row(m, 2);
    s = skin(v, l, ln, px, look);
    s.open *= under;
    let gap = min(length(vec2f(l.z - axles.x, l.y - axles.z)), length(vec2f(l.z - axles.y, l.y - axles.z)));
    let arch = 1.0 - smoothstep(0.06, 0.24, gap - axles.z - 0.06 + (grain - 0.5) * 0.16);
    salt = max(salt, arch * step(l.y, axles.z * 2.6) * 0.85);
    let rear = (1.0 - smoothstep(0.02, 0.5, l.z - row(m, 0).y)) * (1.0 - smoothstep(0.6, 1.35, l.y + (streak - 0.5) * 0.5));
    salt = max(salt, rear);
    // Glass and lamps stay the cleaner.
    if (s.kind == K_GLASS) { salt = (1.0 - smoothstep(0.9, 1.5, l.y + (streak - 0.5) * 0.5)) * step(ln.z, -0.3) * 0.7; slush = 0.0; }
    if (s.rough < 0.045) { salt *= 0.3; slush *= 0.2; }
  }
  if (kind == C_PAINT || kind == C_WHITE || kind == C_TRIM) {
    // A dusting on what faces the sky of a parked car; only scraps on a moving one.
    var lies = snow_amount(vec3f(ln.x, ln.y, ln.z), v.world, 1.0) * smoothstep(0.62, 0.9, ln.y);
    let ragged = noise(l.xz * 4.0 + v.seed * 23.0) * 0.65 + noise(l.xz * 15.0) * 0.35;
    if (moving) {
      // What the wind left: thin crusts at the back of the roof and deck, on some cars.
      let crumbs = ragged * 0.6 + noise(l.xz * 38.0) * 0.4;
      lies *= smoothstep(0.58, 0.76, crumbs + 0.10 * (fract(v.seed * 5.3) - 0.5) - 0.07 * smoothstep(-0.5, 1.5, l.z))
        * smoothstep(1.25, 1.4, l.y) * step(0.55, fract(v.seed * 9.1)) * (1.0 - smoothstep(-0.9, -0.3, l.z)) * 0.6;
    } else {
      lies *= smoothstep(0.62, 0.3, ragged - depth * 30.0);
    }
    stuff.x = select(lies, 0.0, moving && s.kind == K_GLASS);
  }

  if (kind == C_RUBBER) {
    s.color = vec3f(0.011); s.rough = 0.82;
    let tread = stripes(l.x * 28.0, 0.5, px * 28.0);
    s.color *= 1.0 - 0.3 * tread * step(abs(ln.x), 0.5) * visible(0.04, px);
    salt *= 0.35; slush *= 0.5;
  } else if (kind == C_RIM) {
    let r = length(v.uv); let a = atan2(v.uv.x, v.uv.y);
    let spokes = 5.0 + floor(fract(v.seed * 11.0) * 3.0);
    let twin = step(0.5, fract(v.seed * 17.0));
    // Openings between the spokes, wider toward the rim; twin spokes have a slit down the middle.
    let w = cos(a * spokes);
    var gap = smoothstep(-0.12, 0.12, -w + 0.55 - 0.5 * sat((r - 0.2) / 0.4));
    gap = 1.0 - gap;
    gap = max(1.0 - smoothstep(-0.12, 0.12, w + 0.35 - 0.55 * r), twin * smoothstep(0.93, 0.97, w) * step(0.3, r));
    gap *= smoothstep(0.2, 0.25, r) * smoothstep(0.61, 0.57, r);
    let show = visible(0.06, px);
    let k = mix(0.4, gap, show);
    let dark = step(0.62, fract(v.seed * 29.0));
    let alloy = mix(vec3f(0.5, 0.52, 0.55), vec3f(0.07, 0.075, 0.085), dark);
    // A brake disc in the shadow behind.
    let disc = vec3f(0.035, 0.032, 0.03) * step(r, 0.46);
    s.color = mix(alloy, disc + 0.004, k); s.metal = 0.85 * (1.0 - k); s.rough = mix(0.26, 0.7, k);
    // Lug nuts.
    let nut = length(vec2f(fract(a / 6.2831853 * 5.0) - 0.5, (r - 0.145) * 5.0)) - 0.14;
    s.color = mix(s.color, vec3f(0.02), sat(-nut * 0.2 / max(fuv.x, 0.001)) * step(r, 0.2) * show);
    salt *= 0.3; slush *= 0.25;
  } else if (kind == C_CHROME) {
    s.color = vec3f(0.62, 0.64, 0.66); s.metal = 1.0; s.rough = 0.12;
    salt *= 0.4; slush *= 0.3;
  } else if (kind == C_TRIM) {
    s.color = vec3f(0.016, 0.016, 0.018); s.rough = 0.45;
  } else if (kind == C_TAIL) {
    // The box truck's lamps.
    s.color = vec3f(0.2, 0.006, 0.006); s.rough = 0.06;
    var on = 0.0;
    if (moving && (flags & DRIVING) != 0u) { on = 0.5 * night; }
    if (moving && (flags & BRAKING) != 0u) { on = 0.5 + 2.4 * night; }
    s.glow = vec3f(1.0, 0.035, 0.02) * on;
    salt *= 0.25; slush *= 0.15;
  } else if (kind == C_PLATE) {
    // New York's: white with a blue band on top and dark letters, three letters and four digits.
    let u = v.uv; let pu = px / 0.31;
    var c = vec3f(0.66, 0.67, 0.64);
    c = mix(c, vec3f(0.018, 0.05, 0.2), inside(u.y, 0.72, 0.96, fuv.y));
    let t = vec2f((u.x - 0.22) / 0.56 * 8.0, (u.y - 0.745) / 0.19);
    if (t.x > 0.0 && t.x < 8.0 && t.y > 0.0 && t.y < 1.0) { c = mix(c, vec3f(0.6), glyph(word_new_york(i32(t.x)), vec2f(fract(t.x), t.y), fuv.y / 0.19)); }
    let q = vec2f((u.x - 0.045) / 0.91 * 8.0, (u.y - 0.13) / 0.52);
    if (q.x > 0.0 && q.x < 8.0 && q.y > 0.0 && q.y < 1.0) {
      let k = i32(q.x);
      let r = hash(vec2f(floor(v.seed * 4099.0), f32(k)));
      var code = i32(r * 9.99);
      if (k < 3) { code = 10 + i32(r * 25.9); }
      if (k == 3) { code = 36; }
      let ink = mix(0.34, glyph(code, vec2f(fract(q.x), q.y), fuv.y / 0.52), visible(0.02, pu * 0.31));
      c = mix(c, vec3f(0.012, 0.02, 0.07), ink);
    }
    c = mix(c, vec3f(0.02), 1.0 - inside(u.x, 0.012, 0.988, fuv.x) * inside(u.y, 0.025, 0.975, fuv.y));
    s.color = c; s.rough = 0.3; s.glow = c * 0.12 * night;
    salt *= 0.35; slush *= 0.2;
  } else if (kind == C_SIGN) {
    // The roof light: white-lit box with the fleet's name front and back and the number at the ends, on a black foot.
    let lit = (flags & TAXI_SIGN) != 0u && moving;
    let top = l.y - (v.data.y - 0.09);
    if (top < 0.0) { s.color = vec3f(0.014); s.rough = 0.4; }
    else {
      var c = vec3f(0.82, 0.74, 0.42);
      var ink = 0.0;
      if (abs(ln.z) > 0.55) {
        let q = vec2f((l.x * sign(ln.z) / 0.64 + 0.5) * 8.0, (l.y - (v.data.y - 0.062)) / 0.114);
        if (q.x > 0.0 && q.x < 8.0 && q.y > 0.0 && q.y < 1.0) { ink = glyph(word_nyc_taxi(i32(q.x)), vec2f(fract(q.x), q.y), px / 0.114); }
      } else if (abs(ln.x) > 0.55) {
        let q = vec2f(((v.data.z - l.z) * sign(l.x) / 0.18 + 0.5) * 4.0, (l.y - (v.data.y - 0.045)) / 0.08);
        if (q.x > 0.0 && q.x < 4.0 && q.y > 0.0 && q.y < 1.0) { ink = glyph(medallion(v.seed, i32(q.x)), vec2f(fract(q.x), q.y), px / 0.08); }
      }
      ink *= visible(0.03, px);
      s.color = mix(c, vec3f(0.012), ink); s.rough = 0.22;
      s.glow = select(vec3f(0.0), vec3f(1.0, 0.82, 0.45) * (0.18 + 1.2 * night) * (1.0 - ink), lit);
    }
    salt *= 0.2; slush = 0.0;
  } else if (kind == C_UNDER) {
    s.color = vec3f(0.006); s.rough = 0.9; s.open = 0.25; salt *= 0.1; slush *= 0.3;
  } else if (kind == C_WHITE) {
    var c = srgb(vec3f(0.86, 0.86, 0.84));
    // A box truck's ribs and door.
    let rib = stripes(l.z * 1.6, 0.04, px * 1.6) * step(0.9, abs(ln.x));
    let door = (line(abs(l.x) - 0.02, 0.008, px) + line(abs(l.x) - 1.1, 0.012, px)) * step(ln.z, -0.9);
    c *= 1.0 - 0.25 * rib - 0.6 * sat(door);
    s.color = c; s.rough = 0.35;
    salt = max(salt, (1.0 - smoothstep(1.2, 2.0, l.y + (streak - 0.5) * 0.8)) * 0.55);
  }

  salt = sat(salt * dirty * (0.45 + 0.75 * grain));
  slush = sat(slush * dirty * (0.4 + 0.9 * streak));
  s.color = mix(s.color, vec3f(0.32, 0.31, 0.29), salt * 0.8);
  s.color = mix(s.color, vec3f(0.085, 0.07, 0.055), slush * 0.85);
  let caked = max(salt, slush);
  s.rough = mix(s.rough, 0.75, caked); s.metal *= 1.0 - caked;
  s.glow *= 1.0 - 0.6 * caked;
  if (stuff.x > 0.0) {
    s.color = mix(s.color, snow_color(v.world), stuff.x);
    s.rough = mix(s.rough, 0.85, stuff.x); s.metal *= 1.0 - stuff.x;
    if (stuff.x > 0.5) { s.kind = K_SNOW; }
  }
  return s;
}
