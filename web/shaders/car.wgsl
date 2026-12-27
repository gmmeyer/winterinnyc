// Cars (blood/cars.blood builds them). data.x of a vertex says what it is; an instance's data is (paint, light flags,
// wheel roll, 1 when moving); its seed decides how much snow lies on a parked one and how dirty it is.
const C_PAINT = 0; const C_GLASS = 1; const C_RUBBER = 2; const C_RIM = 3; const C_TRIM = 4; const C_HEAD = 5;
const C_TAIL = 6; const C_PLATE = 8; const C_SIGN = 9; const C_UNDER = 10; const C_SNOW = 11; const C_WHITE = 12;
const C_CHROME = 15; const C_LED = 16;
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
// "NYC" in strokes, 3 units wide by 1 high.
fn nyc(p: vec2f) -> f32 {
  var d = min(segment(p, vec2f(0.0, 0.0), vec2f(0.0, 1.0)), segment(p, vec2f(0.0, 1.0), vec2f(0.7, 0.0)));
  d = min(d, segment(p, vec2f(0.7, 0.0), vec2f(0.7, 1.0)));
  d = min(d, min(segment(p, vec2f(1.05, 1.0), vec2f(1.4, 0.5)), segment(p, vec2f(1.75, 1.0), vec2f(1.4, 0.5))));
  d = min(d, segment(p, vec2f(1.4, 0.5), vec2f(1.4, 0.0)));
  d = min(d, min(segment(p, vec2f(2.8, 1.0), vec2f(2.1, 1.0)), segment(p, vec2f(2.1, 1.0), vec2f(2.1, 0.0))));
  return min(d, segment(p, vec2f(2.1, 0.0), vec2f(2.8, 0.0)));
}

fn surface(v: V) -> Surface {
  let kind = i32(v.data.x + 0.5);
  let l = v.local; let ln = normalize(v.local_normal);
  let px = max(length(fwidth(l)), 1e-4);
  let meters = vec2f(v.world.x + v.world.y * 0.7, v.world.z - v.world.y * 0.4);
  let mdx = dpdx(meters); let mdy = dpdy(meters);
  let fuv = fwidth(v.uv);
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
    let arch = 1.0 - smoothstep(0.06, 0.24, v.uv.y - 0.40 + (grain - 0.5) * 0.16);
    salt = max(salt, arch * step(l.y, 1.05) * 0.85);
    let rear = (1.0 - smoothstep(0.02, 0.5, v.uv.x)) * (1.0 - smoothstep(0.6, 1.35, l.y + (streak - 0.5) * 0.5));
    salt = max(salt, rear);
  }
  if (kind == C_PAINT || kind == C_WHITE || kind == C_TRIM || kind == C_GLASS) {
    // A dusting on what faces the sky of a parked car; only scraps on a moving one.
    var lies = snow_amount(vec3f(ln.x, ln.y, ln.z), v.world, 1.0) * smoothstep(0.62, 0.9, ln.y);
    let ragged = noise(l.xz * 4.0 + v.seed * 23.0) * 0.65 + noise(l.xz * 15.0) * 0.35;
    if (moving) {
      // What the wind left: thin crusts toward the back of the roof and deck, on some cars.
      let crumbs = ragged * 0.6 + noise(l.xz * 38.0) * 0.4;
      lies *= smoothstep(0.62, 0.70, crumbs + 0.10 * (fract(v.seed * 5.3) - 0.5) - 0.07 * smoothstep(-0.5, 1.5, l.z))
        * step(0.9, l.y) * step(0.45, fract(v.seed * 9.1)) * 0.85;
    } else {
      lies *= smoothstep(0.62, 0.3, ragged - depth * 30.0);
    }
    stuff.x = lies;
  }

  if (kind == C_PAINT) {
    let pick = paint_color(i32(v.inst.x + 0.5));
    var color = srgb(pick.rgb); var metal = pick.a;
    s.rough = mix(0.11, 0.24, pick.a);
    // Doors' seams and handles on the sides, below the windows.
    let side = smoothstep(0.75, 0.9, abs(ln.x));
    var seam = 0.0; var handle = 0.0;
    if (side > 0.0) {
      let z = l.z;
      for (var k = 0; k < 3; k++) {
        let at = select(select(v.data.w, v.data.z, k == 1), v.data.y, k == 0);
        if (at < -10.0) { continue; }
        seam = max(seam, line(z - at, 0.004, px) * inside(l.y, 0.36, 1.02, px));
        if (k > 0) { handle = max(handle, inside(z - at, 0.08, 0.24, px) * inside(l.y, 0.80, 0.835, px)); }
      }
    }
    color *= 1.0 - 0.75 * seam * side;
    color = mix(color, vec3f(0.02), handle * side * 0.85);
    let coat = i32(v.inst.x + 0.5);
    if (coat == 12 && side > 0.0) {
      // The city's mark and the fleet's checks on the doors, reading the right way on both sides.
      let q = vec2f(select(l.z - 0.22, 0.82 - l.z, l.x > 0.0) / 0.2, (l.y - 0.58) / 0.13);
      let ink = sat((0.13 - nyc(q)) / max(px / 0.13, 0.02) + 0.5) * visible(0.1, px);
      let fare = inside(l.z, -0.75, -0.3, px) * inside(l.y, 0.72, 0.8, px) * stripes(l.z * 22.0, 0.55, px * 22.0);
      color = mix(color, vec3f(0.012), sat(ink + fare * 0.85) * side);
    }
    if (coat == 13) {
      // The MTA's blue: the skirt, and a band under the roof.
      let blue = max(1.0 - smoothstep(1.02, 1.04, l.y), inside(l.y, 2.55, 2.72, px));
      color = mix(color, srgb(vec3f(0.02, 0.22, 0.58)), blue);
    }
    s.color = color; s.metal = metal;
  } else if (kind == C_GLASS) {
    // Tinted, and mirroring the sky: a touch of metal stands in for the glass's two faces.
    s.color = vec3f(0.09, 0.12, 0.14); s.metal = 0.72; s.rough = 0.035; s.kind = K_GLASS;
    salt = (1.0 - smoothstep(0.9, 1.5, l.y + (streak - 0.5) * 0.5)) * step(ln.z, -0.3) * 0.7;
    slush = 0.0;
  } else if (kind == C_RUBBER) {
    s.color = vec3f(0.012); s.rough = 0.85;
    let tread = stripes(l.x * 28.0, 0.5, px * 28.0);
    s.color *= 1.0 - 0.3 * tread * step(abs(ln.x), 0.5) * visible(0.04, px);
    salt *= 0.35; slush *= 0.5;
  } else if (kind == C_RIM) {
    let r = length(v.uv); let a = atan2(v.uv.x, v.uv.y);
    let spokes = 5.0 + floor(fract(v.seed * 11.0) * 3.0);
    let gap = smoothstep(-0.15, 0.15, cos(a * spokes) + 0.25) * smoothstep(0.2, 0.26, r) * smoothstep(0.58, 0.52, r);
    let show = visible(0.07, px);
    let k = mix(0.45, gap, show);
    s.color = mix(vec3f(0.45, 0.47, 0.5), vec3f(0.012), k); s.metal = 0.85 * (1.0 - k); s.rough = mix(0.28, 0.7, k);
    salt *= 0.3; slush *= 0.25;
  } else if (kind == C_CHROME) {
    s.color = vec3f(0.62, 0.64, 0.66); s.metal = 1.0; s.rough = 0.14;
    salt *= 0.4; slush *= 0.3;
  } else if (kind == C_TRIM) {
    s.color = vec3f(0.018, 0.018, 0.02); s.rough = 0.45;
  } else if (kind == C_HEAD) {
    let lens = 0.85 + 0.15 * stripes(v.uv.x * 5.0, 0.4, fuv.x * 5.0);
    s.color = vec3f(0.55, 0.57, 0.6) * lens; s.rough = 0.08; s.metal = 0.6;
    var on = 0.0;
    if (moving && (flags & DRIVING) != 0u) { on = 0.12 + 7.0 * night; }
    s.glow = vec3f(1.0, 0.93, 0.8) * on * (0.55 + 0.45 * smoothstep(0.55, 0.1, length(v.uv - 0.5)));
    // The outer corner flashes amber.
    let left = l.x > 0.0;
    let outer = select(1.0 - v.uv.x, v.uv.x, left);
    if (((flags & LEFT_SIGNAL) != 0u && left) || ((flags & RIGHT_SIGNAL) != 0u && !left)) {
      if (outer > 0.6 && fract(F.cam.w * 1.4) < 0.5) { s.glow = vec3f(1.0, 0.45, 0.02) * (1.2 + 2.0 * night); s.color = vec3f(0.6, 0.3, 0.02); }
    }
    salt *= 0.12; slush *= 0.1;
  } else if (kind == C_TAIL) {
    // Red lenses with a bright inner bar and a clear strip for reversing.
    let bar = inside(v.uv.y, 0.55, 0.75, fuv.y) * inside(v.uv.x, 0.12, 0.88, fuv.x);
    let clear = inside(v.uv.y, 0.14, 0.3, fuv.y) * inside(v.uv.x, 0.2, 0.8, fuv.x);
    s.color = mix(mix(vec3f(0.26, 0.008, 0.008), vec3f(0.5, 0.02, 0.015), bar), vec3f(0.5, 0.5, 0.5), clear);
    s.rough = 0.08;
    var on = 0.0;
    if (moving && (flags & DRIVING) != 0u) { on = 0.5 * night; }
    if (moving && (flags & BRAKING) != 0u) { on = 0.35 + 2.2 * night; }
    s.glow = vec3f(1.0, 0.035, 0.02) * on * (0.75 + 0.6 * bar) * (1.0 - clear);
    let left = l.x > 0.0;
    if (((flags & LEFT_SIGNAL) != 0u && left) || ((flags & RIGHT_SIGNAL) != 0u && !left)) {
      if (v.uv.y < 0.4) {
        s.color = vec3f(0.55, 0.2, 0.01);
        s.glow = vec3f(1.0, 0.4, 0.02) * select(0.0, 1.0 + 2.0 * night, fract(F.cam.w * 1.4) < 0.5);
      }
    }
    salt *= 0.25; slush *= 0.15;
  } else if (kind == C_PLATE) {
    // New York's: white with a blue band on top and dark letters.
    var c = vec3f(0.62, 0.63, 0.6);
    let u = v.uv;
    let fw = fuv.x;
    let letters = stripes(u.x * 9.0, 0.62, fw * 9.0) * inside(u.y, 0.24, 0.66, fuv.y) * inside(u.x, 0.08, 0.92, fw);
    c = mix(c, vec3f(0.015, 0.025, 0.07), letters * step(0.25, hash(vec2f(floor(u.x * 18.0), floor(u.y * 6.0) + v.seed * 77.0))));
    c = mix(c, vec3f(0.02, 0.06, 0.22), inside(u.y, 0.76, 0.98, fuv.y));
    s.color = c; s.rough = 0.35; s.glow = c * 0.08 * night;
    salt *= 0.5; slush *= 0.35;
  } else if (kind == C_SIGN) {
    let lit = (flags & TAXI_SIGN) != 0u && moving;
    var c = vec3f(0.8, 0.62, 0.12);
    let face = step(0.5, abs(ln.z));
    let q = vec2f((l.x * sign(ln.z) + 0.24) / 0.17, (l.y - 1.6) / 0.08);
    let ink = sat((0.14 - nyc(q)) / max(px / 0.1, 0.02) + 0.5) * face * visible(0.08, px);
    c = mix(c, vec3f(0.02), ink);
    s.color = c; s.rough = 0.25;
    s.glow = select(vec3f(0.0), vec3f(1.0, 0.72, 0.28) * (0.25 + 1.3 * night) * (1.0 - ink), lit);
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
  } else if (kind == C_LED) {
    // Destination signs: amber dots on black.
    let cell = fract(v.uv * vec2f(46.0, 9.0)) - 0.5;
    let word = step(0.45, hash(floor(v.uv * vec2f(46.0, 9.0) / vec2f(1.0, 3.0)) + floor(v.seed * 40.0)));
    let on = inside(v.uv.x, 0.1, 0.9, 0.01) * inside(v.uv.y, 0.2, 0.8, 0.01) * word;
    let dot_ = mix(0.35, smoothstep(0.45, 0.2, length(cell)), visible(0.03, px));
    s.color = vec3f(0.008); s.rough = 0.1;
    s.glow = vec3f(1.0, 0.55, 0.05) * on * dot_ * (0.7 + 1.5 * night);
    salt = 0.0; slush = 0.0;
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
