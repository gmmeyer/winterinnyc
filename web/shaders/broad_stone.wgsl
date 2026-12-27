// The Stock Exchange and Federal Hall (broad*.blood), and what stands before them. color: sRGB paint, a: how open to the light it is.
// uv: meters along the wall and up it. data: what it is, roughness, its own number, how much snow lies on it.
const S_ASHLAR = 1u;    // marble or granite in blocks; z: how high a course is (0: no joints)
const S_CARVED = 2u;
const S_PANE = 3u;      // an office window; uv 0..1 in it, z: its number
const S_HALL = 4u;      // the glass wall before the great room
const S_METAL = 5u;
const S_LAMP = 6u;
const S_FLAG = 7u;      // uv 0..1; z: whose
const S_GREEN = 8u;
const S_DOOR = 9u;      // bronze leaves with glass in them; uv 0..1
const S_SNOW = 10u;     // lying snow with a shape of its own
const S_LOUVER = 11u;
const S_GOLD = 12u;
const S_STEP = 13u;     // granite trodden bare down the middle; z: how far from its middle, on both sides
const S_LIT = 14u;      // ashlar in the light of the portico's lamps (S_ASHLAR else)

// Local to the Exchange: x north along Broad Street, z out into it (broad.blood has the same).
const HALL_X = 3.68; const HALL_HALF = 14.5; const BAY = 4.4;

fn joints(uv: vec2f, tall: f32, long: f32, gap: f32, fp: f32) -> vec3f {   // how much joint, the block's own number, shade at its edge
  let row = floor(uv.y / tall);
  let x = uv.x / long + 0.5 * modulo(row, 2.0) + 0.17 * hash(vec2f(row, 3.0));
  let d = min((0.5 - abs(fract(x) - 0.5)) * long, (0.5 - abs(fract(uv.y / tall) - 0.5)) * tall);
  let wide = max(gap, fp);
  return vec3f((1.0 - smoothstep(wide * 0.5, wide * 1.3, d)) * min(1.0, gap / fp * 1.4), hash(vec2f(floor(x), row)), smoothstep(0.0, 0.05, d));
}
// White Georgia marble: gray veins on a slant, each block its own way.
fn marble(p: vec2f, block: f32, fp: f32) -> f32 {
  let a = 0.35 + block * 0.9; let q = vec2f(p.x * cos(a) + p.y * sin(a), p.y * cos(a) - p.x * sin(a)) + block * 31.0;
  let warp = noise(q * 0.9) * 1.6 + noise(q * 3.1) * 0.5;
  let v = abs(fract(q.y * 1.15 + warp) - 0.5) * 2.0;
  let fine = noise(vec2f(q.x * 2.2, q.y * 13.0 + warp * 4.0));
  return (1.0 - smoothstep(0.0, 0.34, v)) * 0.55 * visible(0.35, fp) + (fine - 0.5) * 0.5 * visible(0.12, fp) + (noise(q * 0.5) - 0.5) * 0.35;
}
// Warm lamps on the ledge between the columns throw light up them: at p, facing n (both local).
fn uplit(p: vec3f, n: vec3f, foot: f32, bay: f32, mid: f32, ends: f32, out: f32, power: f32) -> f32 {
  var sum = 0.0;
  let near = (p.x - mid) / bay;
  for (var k = 0; k < 2; k++) {
    let s = vec3f(mid + clamp(floor(near) + f32(k), -ends, ends) * bay, foot, out);
    let to = s - p; let d2 = dot(to, to);
    sum += max(dot(n, to) / sqrt(d2) + 0.10, 0.0) / (1.0 + d2 * 0.028);
  }
  return sum * power;
}
// The great room behind the glass: warm walls, a coffered gold ceiling with its lights, drapes. p on the glass, d the way one looks (local).
fn hall(p: vec3f, d0: vec3f, night: f32) -> vec3f {
  let d = d0 + select(vec3f(1e-4), vec3f(-1e-4), d0 < vec3f(0.0));
  let lo = vec3f(HALL_X - 16.0, 7.0, -41.0); let hi = vec3f(HALL_X + 16.0, 28.0, -2.7);
  let t = max((lo - p) / d, (hi - p) / d); let far = max(min(t.x, min(t.y, t.z)), 0.0);
  let q = p + d * far; var c = vec3f(0.0);
  if (t.y <= t.x && t.y <= t.z && d.y > 0.0) {
    let g = q.xz / 3.2; let f = abs(fract(g) - 0.5); let e = max(f.x, f.y);
    c = mix(vec3f(0.55, 0.36, 0.14), vec3f(0.95, 0.78, 0.50), smoothstep(0.40, 0.43, e)) * 0.55;
    c += vec3f(1.0, 0.80, 0.50) * 2.6 * smoothstep(0.17, 0.12, length(f - vec2f(0.0)) - 0.02) * step(e, 0.36);
  } else if (t.y <= t.x && t.y <= t.z) { c = vec3f(0.10, 0.07, 0.05); }
  else {
    let u = select(q.x, q.z, t.x < t.z); let bay = abs(fract(u / 6.4) - 0.5) * 6.4;
    let arch = step(bay, 2.1) * step(q.y, 20.0 + sqrt(max(4.4 - bay * bay, 0.0)));
    c = mix(vec3f(0.80, 0.62, 0.40) * mix(0.35, 0.75, smoothstep(8.0, 26.0, q.y)), vec3f(0.30, 0.17, 0.07), arch * 0.8);
    c *= 1.0 - 0.35 * smoothstep(0.10, 0.0, abs(fract(q.y / 6.0) - 0.5) - 0.44);
  }
  return c / (1.0 + far * 0.022) * mix(0.10, 1.0, night);
}
fn star(p: vec2f) -> f32 { let a = atan2(p.x, p.y); let s = modulo(a + PI * 0.2, PI * 0.4) - PI * 0.2; return length(p) * mix(cos(s), 1.0, 0.0) + abs(sin(s)) * length(p) * 0.75; }
fn flag_paint(uv: vec2f, whose: f32) -> vec3f {
  if (whose > 0.5) {   // the city's: blue, white and orange, a blue seal
    let seal = length((uv - 0.5) * vec2f(1.6, 1.0));
    let c = select(select(srgb(vec3f(0.92, 0.42, 0.10)), vec3f(0.80), uv.x < 0.667), srgb(vec3f(0.02, 0.22, 0.52)), uv.x < 0.333);
    return mix(c, srgb(vec3f(0.05, 0.22, 0.50)), smoothstep(0.012, 0.0, abs(seal - 0.15)) + 0.65 * step(seal, 0.09));
  }
  let red = srgb(vec3f(0.70, 0.08, 0.14));
  let stripe = step(0.5, fract((1.0 - uv.y) * 6.5));
  var c = mix(red, vec3f(0.80), stripe);
  if (uv.x < 0.4 && uv.y > 0.4615) {
    let g = vec2f(uv.x / 0.4 * 6.0, (uv.y - 0.4615) / 0.5385 * 5.0);
    let a = (fract(g) - 0.5) * vec2f(1.25, 1.15); let b = (fract(g + 0.5) - 0.5) * vec2f(1.25, 1.15);
    let inside = step(0.5, g.x) * step(g.x, 5.5) * step(0.5, g.y) * step(g.y, 4.5);
    c = mix(srgb(vec3f(0.08, 0.12, 0.30)), vec3f(0.80), max(step(star(a), 0.30), step(star(b), 0.30) * inside));
  }
  return c;
}
fn surface(v: V) -> Surface {
  let what = u32(v.data.x + 0.5); let night = F.sun_color.w; let n = normalize(v.normal); let ln = normalize(v.local_normal);
  let fp = max(max(fwidth(v.uv.x), fwidth(v.uv.y)), 1e-4); let pixel = max(length(dpdx(v.local)), length(dpdy(v.local)));
  // (Read outside the branches: mips need whole quads.)
  let across = select(v.uv, v.world.xz, abs(ln.y) > 0.7);
  let grain = scan(M_STONE, across * 0.8);
  let paint = srgb(v.color.rgb); let shut = v.color.a;
  var s = plain(paint, n, v.data.y); s.open = mix(0.25, 1.0, shut);
  var snowy = v.data.w; let hall_side = v.inst.x < 0.5;
  var warm = 0.0;   // lamplight on it at night
  switch what {
    case S_ASHLAR, S_LIT, S_STEP: {
      var c = paint;
      let tall = v.data.z;
      var j = vec3f(0.0, 0.5, 1.0);
      if (tall > 0.0 && what != S_STEP) { j = joints(across, tall, tall * 2.35, 0.008, fp); }
      let vein = marble(across, j.y, fp);
      c *= mix(1.0, 0.86 + 0.28 * j.y, 0.45 * visible(0.8, fp)) * (1.0 - 0.11 * vein) * mix(vec3f(1.0), grain.tint, 0.35);
      c *= 1.0 - 0.38 * j.x;
      // A century of rain: gray runs down from ledges, and soot where rain never comes.
      let run = noise(vec2f(across.x * 1.7, across.y * 0.07 + 4.0)) * 0.6 + noise(vec2f(across.x * 5.3, across.y * 0.16)) * 0.4;
      c *= mix(1.0, 0.80 + 0.32 * run, step(abs(ln.y), 0.7) * 0.8);
      c *= mix(vec3f(0.46, 0.41, 0.35), vec3f(1.0), smoothstep(0.0, 0.85, shut));
      s.color = c; s.rough = mix(v.data.y, grain.rough, 0.4);
      if (F.quality.x > 0.5) { s.normal = normalize(n + (vec3f(0, 1, 0) * grain.slope.y + cross(n, vec3f(0, 1, 0)) * grain.slope.x) * 0.22 * visible(0.05, fp)); }
      if (what == S_STEP) {
        // Trodden down the middle, snow kept toward the ends and in the corners of the treads.
        let d = abs(abs(v.local.x) - v.data.z); let edge = noise(v.world.xz * 0.9) * 1.6 + noise(v.world.xz * 4.0) * 0.7;
        let bare = 1.0 - smoothstep(2.6, 4.6, d + edge - 1.1);
        snowy *= 1.0 - bare * 0.93;
        s.color *= mix(1.0, 0.62, bare * step(0.7, ln.y)); s.rough = mix(s.rough, 0.35, bare * step(0.7, ln.y) * 0.7);
      }
      warm = 1.0;
    }
    case S_CARVED: {
      let field = noise(v.local.xy * 2.3) * 0.6 + noise(v.local.xy * 9.0 + v.local.z * 4.0) * 0.4;
      s.color = paint * mix(vec3f(0.27, 0.225, 0.175), vec3f(1.0), smoothstep(0.05, 0.80, shut)) * mix(0.86, 1.08, field);
      snowy *= smoothstep(0.35, 0.85, shut); warm = 1.0;
    }
    case S_PANE, S_DOOR: {
      let id = v.data.z; let u = v.uv; let frame = select(0.045, 0.10, what == S_DOOR);
      var bar = max(step(u.x, frame), step(1.0 - frame, u.x)); bar = max(bar, max(step(u.y, frame * 0.6), step(1.0 - frame * 0.6, u.y)));
      if (what == S_PANE) { bar = max(bar, step(abs(u.y - 0.5), 0.022)); }
      else { bar = max(bar, max(step(abs(u.x - 0.5), 0.05), max(step(u.y, 0.24), step(abs(u.y - 0.74), 0.03)))); }
      bar *= visible(0.25, pixel) * 0.9 + 0.1;
      let shade = step(1.0 - 0.55 * hash(vec2f(id, 5.0)), u.y) * step(0.35, hash(vec2f(id, 9.0)));
      s.color = mix(vec3f(0.018, 0.021, 0.025), vec3f(0.34, 0.32, 0.27), shade * 0.55); s.rough = 0.07; s.kind = K_GLASS;
      let hour = F.sky_sun.w; let late = 1.0 - smoothstep(18.0, 22.5, hour); let share = select(0.10 + 0.34 * late, 0.9, what == S_DOOR);
      let on = step(hash(vec2f(floor(id / 2.0), 2.0)), share);
      let deep = mix(0.45, 1.0, u.y) * mix(1.0, 0.75, shade) * (0.7 + 0.6 * hash(vec2f(id, 7.0)));
      s.glow = mix(vec3f(1.0, 0.62, 0.30), vec3f(0.95, 0.85, 0.70), hash(vec2f(id, 11.0))) * on * deep * (1.0 - bar) * select(0.20, 0.13 * (0.35 + 0.65 * smoothstep(1.0, 0.2, u.y)), what == S_DOOR) * night;
      let wood = select(srgb(vec3f(0.16, 0.13, 0.11)), srgb(vec3f(0.30, 0.22, 0.13)), what == S_DOOR);
      s.color = mix(s.color, wood, bar); s.rough = mix(s.rough, 0.45, bar); s.metal = bar * 0.5 * f32(what == S_DOOR);
      if (bar > 0.5) { s.kind = K_PLAIN; }
      snowy = 0.0;
    }
    case S_HALL: {
      // Lights 1.47 m wide by 1.1 high in bronze bars, heavier ones every third.
      let u = v.local.x - HALL_X; let h = v.local.y - 9.3;
      let thin = max(centered_stripes(u / 0.7333, 0.055, fp / 0.7333), centered_stripes(h / 1.43, 0.035, fp / 1.43));
      let to = vec3f(dot(v.rel, vec3f(0.44107, 0.0, -0.89747)), v.rel.y, dot(v.rel, vec3f(0.89747, 0.0, 0.44107)));
      let room = hall(v.local, normalize(to), night);
      let drape = smoothstep(1.55, 1.95, abs(fract(u / BAY + 0.5) - 0.5) * BAY + 0.10 * sin(h * 2.0)) * (0.75 + 0.25 * sin(u * 31.0));
      s.color = mix(vec3f(0.014, 0.016, 0.018), srgb(vec3f(0.17, 0.12, 0.085)), thin); s.rough = mix(0.05, 0.4, thin);
      s.kind = K_GLASS; s.glow = room * mix(1.0, 0.45, drape) * (1.0 - thin) * mix(0.10, 0.62, night);
      snowy = 0.0;
    }
    case S_METAL: { s.metal = v.data.z; s.color = paint * mix(0.75, 1.15, noise(v.local.xy * 7.0 + v.local.z * 5.0)) * mix(0.35, 1.0, shut); warm = 0.35; }
    case S_LAMP: { s.color = paint; s.glow = paint * v.data.z * mix(0.12, 1.0, night); snowy = 0.0; }
    case S_FLAG: { s.color = flag_paint(v.uv, v.data.z) * mix(0.75, 1.05, shut); s.rough = 0.85; s.kind = K_LEAF; warm = 0.8; snowy = 0.0; }
    case S_GREEN: {
      s.kind = K_LEAF; let q = v.local.xy * 17.0 + v.local.z * 9.0;
      s.color = paint * mix(0.45, 1.5, noise(q)) * mix(0.7, 1.2, noise(q * 1.9)); s.normal = normalize(n + (vec3f(noise(q * 2.0), noise(q * 2.0 + 9.0), noise(q * 2.0 + 21.0)) - 0.5) * 1.1);
      warm = 0.5;
    }
    case S_SNOW: { s.color = snow_color(v.world); s.rough = 0.85; s.kind = K_SNOW; snowy = 0.0; warm = 0.8; }
    case S_LOUVER: { s.color = paint * mix(0.45, 1.0, smoothstep(0.2, 0.7, fract(v.uv.y / 0.35)) * visible(0.35, fp) + 0.5 * (1.0 - visible(0.35, fp))); }
    case S_GOLD: { s.metal = 0.75; s.color = paint; warm = 0.8; snowy *= 0.4; }
    default: {}
  }
  let lies = snow_amount(n, v.world, snowy);
  s.color = mix(s.color, snow_color(v.world), lies); s.rough = mix(s.rough, 0.84, lies); s.metal *= 1.0 - lies;
  if (lies > 0.5) { s.kind = K_SNOW; s.normal = n; }
  if (night > 0.0 && warm > 0.0) {
    var light = 0.0; let p = v.local;
    if (hall_side) {
      // The Exchange: lamps on its ledge light the columns, others on the cornice the figures in the pediment.
      let porch = smoothstep(18.6, 17.0, abs(p.x - HALL_X)) * step(-6.0, p.z);
      let back = smoothstep(18.6, 17.0, abs(p.x - 3.4)) * step(p.z, -38.0) * 0.45;
      if (porch > 0.0 && p.y < 30.4) { light += porch * uplit(p, ln, 9.5, BAY, HALL_X, 3.0, 1.35, 5.0) * smoothstep(8.9, 9.6, p.y); }
      if (porch > 0.0 && p.y > 26.1 && p.y < 30.4) { light += porch * 0.85 * max(ln.z, 0.0) * smoothstep(31.5, 26.0, p.y); }
      if (porch > 0.0 && p.y > 30.2) { light += porch * uplit(p, ln, 30.5, 2.6, HALL_X, 6.0, 1.75, 1.6) * smoothstep(40.0, 34.0, p.y) * smoothstep(-0.8, -0.4, p.z); }
      if (back > 0.0) { light += back * uplit(vec3f(p.x, p.y, -p.z), vec3f(ln.x, ln.y, -ln.z), 9.5, BAY, 3.4, 3.0, 45.3, 1.0) * smoothstep(8.9, 9.6, p.y); }
      // Washes on the plain fronts beside it, and on the crown of the tall addition.
      light += 0.30 * step(-1.0, p.z) * smoothstep(34.0, 9.0, p.y) * step(9.2, p.y) * (1.0 - porch);
      light += 0.42 * smoothstep(84.0, 86.0, p.y) * smoothstep(102.0, 86.0, p.y) * max(1.0 - abs(ln.y), 0.0);
    } else {
      // Federal Hall: lamps behind the top step, between the columns.
      light += uplit(p, ln, v.inst.y, v.inst.z, 0.0, 3.0, v.inst.w, 1.25) * smoothstep(-8.6, -7.9, p.z);
    }
    s.glow += s.color * vec3f(1.0, 0.74, 0.46) * light * warm * night * 0.105 * mix(0.35, 1.0, shut);
  }
  return s;
}
