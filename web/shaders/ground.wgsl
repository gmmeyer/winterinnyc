// Streets, sidewalks, parks and bridges under snow. uv: world x/z on flat ground, (along, up) on walls;
// uv2.x: kind + (1 + unseen sky in 15ths) / 40; uv2.y: a structure's palette and flags, or a detail's direction.
const G_PAVEMENT = 0; const G_ROAD = 1; const G_PARK = 2; const G_SEAWALL = 3; const G_SAND = 4; const G_MARSH = 5;
const G_CONCRETE = 6; const G_CABLE = 7; const G_STONE = 8; const G_YARD = 9; const G_STEEL = 14; const G_WALKWAY = 15;
const G_RAIL = 16; const G_SHRUBS = 20; const G_PAVERS = 21; const G_COBBLES = 22;
fn ground_color(kind: i32, palette: i32) -> vec3f {
  switch kind {
    case 1: { return vec3f(0.105, 0.105, 0.108); }                 // asphalt
    case 2, 9, 5, 20: { return vec3f(0.13, 0.11, 0.055); }         // winter grass and earth
    case 3: { return srgb(vec3f(0.50, 0.49, 0.46)); }
    case 4: { return srgb(vec3f(0.80, 0.72, 0.56)); }
    case 6: { return srgb(vec3f(0.60, 0.595, 0.58)); }
    case 7: { return srgb(vec3f(0.55, 0.56, 0.58)); }
    case 8: { return srgb(vec3f(0.66, 0.60, 0.50)); }
    case 14: {
      switch palette { case 1: { return srgb(vec3f(0.57, 0.55, 0.52)); } case 2: { return srgb(vec3f(0.40, 0.48, 0.56)); }
        case 3: { return srgb(vec3f(0.55, 0.23, 0.20)); } default: { return srgb(vec3f(0.42, 0.47, 0.46)); } }
    }
    case 15: { return srgb(vec3f(0.50, 0.46, 0.41)); }
    case 16: { return srgb(vec3f(0.42, 0.39, 0.36)); }
    case 21: { return srgb(vec3f(0.44, 0.43, 0.42)); }
    case 22: { return srgb(vec3f(0.45, 0.42, 0.39)); }
    default: { return srgb(vec3f(0.56, 0.555, 0.54)); }             // concrete flags
  }
}
fn slope_noise(p: vec2f, k: f32, d: f32) -> vec2f {
  let c = noise(p * k); return vec2f(noise((p + vec2f(d, 0)) * k) - c, noise((p + vec2f(0, d)) * k) - c);
}
fn surface(v: V) -> Surface {
  let kind = i32(v.code.x + 0.001);
  let n = normalize(v.normal); let p = v.world.xz;
  let foot = max(fwidth(v.uv), vec2f(1e-4)); let pixel = max(foot.x, foot.y);
  let structure = select(0, i32(v.code.y + 0.5), kind < G_SHRUBS);
  let palette = structure % 8;
  let unseen = (v.uv2.x - f32(kind)) * 40.0;
  var s = plain(ground_color(kind, palette), n, 0.85);
  s.open = select(1.0, 1.0 - 0.92 * sat((unseen - 1.0) / 15.0), unseen > 0.5);
  let flat = n.y > 0.7;
  let street = kind == G_ROAD || kind == G_COBBLES;
  let natural = kind == G_PARK || kind == G_YARD || kind == G_MARSH || kind == G_SAND || kind == G_SHRUBS;
  // Scans are read outside the branches below: their mips need whole quads.
  let wide = max(fwidth(p.x), fwidth(p.y));
  let base = scan_ground(select(select(M_SIDEWALK, M_ASPHALT, street), M_COBBLES, kind == G_COBBLES), p);
  let lying = scan_ground(select(M_SLUSH, M_SNOW, natural), p);
  let clumps = scan(M_SNOW_CLUMPS, p * 0.83 + 3.0);
  let wall = scan(select(M_CONCRETE, M_STONE, kind == G_STONE || kind == G_SEAWALL), v.uv);
  if (!flat) {
    if (kind == G_STEEL) {
      let lattice = (structure / 8) % 2 == 1;
      if (lattice) {
        let q = v.uv.x / 2.4; let f = fract(q); let r = v.uv.y;
        let d = min(abs(r - f), abs(r - (1.0 - f)));
        let bars = max(max(band(r, -1.0, 0.14, foot.y), band(r, 0.86, 2.0, foot.y)), max(centered_stripes(q, 0.07, foot.x / 2.4), 1.0 - smoothstep(0.03, 0.07, d)));
        s.color *= mix(0.25, 1.0, mix(0.5, bars, visible(0.7, foot.x)));
      }
      s.rough = 0.55; s.color *= 0.85 + 0.3 * noise(v.uv * vec2f(0.7, 2.0));
    } else {
      s.color *= mix(vec3f(1), wall.tint, 0.85) * mix(1.0, wall.ao, 0.7);
      if (kind == G_STONE || kind == G_SEAWALL) {
        let b = select(vec2f(1.4, 0.7), vec2f(1.8, 0.9), kind == G_STONE); let row = v.uv.y / b.y;
        let joint = max(stripes(row, 0.03 / b.y, foot.y / b.y), stripes(v.uv.x / b.x + 0.5 * modulo(floor(row), 2.0), 0.03 / b.x, foot.x / b.x));
        s.color *= 1.0 - 0.4 * joint;
      }
      s.rough = wall.rough;
    }
    let cap = snow_amount(n, v.world, 0.9);
    s.color = mix(s.color, snow_color(v.world), cap); s.rough = mix(s.rough, 0.85, cap);
    if (cap > 0.5) { s.kind = K_SNOW; }
    return s;
  }
  // Flat ground.
  if (!natural) { s.color *= mix(vec3f(1), base.tint, 0.9); }
  let low = 0.5 - base.height;
  let cover = F.weather.x; let fine = visible(0.35, wide);
  var snow = 0.0; var wet = 0.0; var relief = 0.0; var dirt = 0.0;
  if (natural) {
    let thin = noise(p * 0.09 + 2.0) * 0.55 + noise(p * 1.7) * 0.3 + noise(p * 9.0) * 0.15 * fine;
    snow = (1.0 - smoothstep(0.55, 0.70, thin * (1.35 - 0.55 * cover)) * 0.65) * smoothstep(0.05, 0.5, cover);
    relief = 1.0; dirt = 0.02;
    s.color *= 0.8 + 0.5 * noise(p * 5.0);
  } else if (street) {
    let left = road_snow(p);
    snow = sat(left * 1.25 + low * 0.9 * step(0.02, left)) * cover * 0.9;
    let damp = smoothstep(0.30, 0.60, noise(p * 0.13 + 8.0) * 0.6 + noise(p * 0.9 + 2.0) * 0.4 + low * 0.3 + (F.air.w - 0.5) * 0.4);
    wet = damp * smoothstep(0.0, 0.4, cover);
    let salt = (1.0 - damp) * (0.45 + 0.55 * noise(p * vec2f(1.3, 1.9))) * cover;
    s.color = mix(s.color * mix(1.0, 0.5, wet), vec3f(0.23, 0.23, 0.235), salt * 0.5);
    let patched = smoothstep(0.55, 0.6, noise(p * 0.07 + 13.0));
    s.color *= 1.0 - 0.18 * patched;
    relief = 0.35; dirt = 0.6;
  } else if (kind == G_RAIL) {
    let ties = stripes(v.uv.x / 0.6 + 0.2, 0.4, foot.x / 0.6) * band(abs(v.uv.y), 0.0, 1.3, foot.y);
    let rails = band(abs(v.uv.y), 0.68, 0.78, foot.y);
    snow = (1.0 - ties * 0.6) * (0.55 + 0.45 * noise(p * 2.0)) * cover * (1.0 - rails);
    s.color = mix(mix(s.color, vec3f(0.07, 0.05, 0.035), ties), vec3f(0.35), rails); s.metal = rails; s.rough = mix(0.9, 0.35, rails);
  } else {
    // Flags along the street grid; shovelled and salted, with trodden snow left in patches.
    let g = vec2f(0.8746 * p.x + 0.4848 * p.y, -0.4848 * p.x + 0.8746 * p.y) / 1.5;
    if (kind == G_PAVEMENT) {
      let joints = max(centered_stripes(g.x, 0.012, wide / 1.5), centered_stripes(g.y, 0.012, wide / 1.5));
      s.color *= (1.0 + (hash(floor(g + 0.5)) - 0.5) * 0.14 * visible(1.5, wide)) * (1.0 - 0.45 * joints);
    } else if (kind == G_PAVERS) {
      let a = v.code.y; let q = vec2f(dot(p, vec2f(cos(a), sin(a))) / 0.6, dot(p, vec2f(-sin(a), cos(a))) / 0.3);
      let joints = max(centered_stripes(q.y, 0.04, wide / 0.3), centered_stripes(q.x + 0.5 * modulo(floor(q.y + 0.5), 2.0), 0.02, wide / 0.6));
      s.color *= 1.0 - 0.35 * joints * visible(0.3, wide);
    }
    let left = noise(p * 0.21 + 21.0) * 0.45 + noise(p * 0.95 + 4.0) * 0.35 + noise(p * 4.3) * 0.2;
    let house = noise(p * 0.017 + 6.0);
    snow = smoothstep(0.50, 0.60, left + (house - 0.5) * 0.35 + low * 0.18) * smoothstep(0.1, 0.8, cover) * 0.92;
    wet = smoothstep(0.40, 0.62, noise(p * 0.45 + 13.0) * 0.6 + left * 0.4 + low * 0.2) * 0.8 * smoothstep(0.0, 0.5, cover);
    s.color = mix(s.color * mix(1.0, 0.55, wet), vec3f(0.40), (1.0 - wet) * noise(p * 2.1 + 9.0) * cover * 0.25);
    relief = 0.5; dirt = 0.22;
  }
  // Falling hard, fresh snow covers everything.
  let fresh = smoothstep(0.2, 0.9, F.weather.y) * 0.92 * (0.7 + 0.3 * noise(p * 1.1));
  dirt *= 1.0 - fresh; snow = max(snow, fresh); wet *= 1.0 - snow;
  if (snow > 0.01) {
    var white = snow_color(v.world);
    let broken = select(0.45, 0.12, natural);
    white *= mix(vec3f(1), lying.tint, select(0.35, 0.5, natural)) * mix(1.0, mix(0.72, 1.12, clumps.height), broken);
    white = mix(white, vec3f(0.27, 0.255, 0.24), sat(dirt * (0.5 + 0.9 * noise(p * 1.3 + 30.0))));
    s.color = mix(s.color, white, snow);
    var tilt = -slope_noise(p, 0.5, 0.3) * 1.3 * visible(1.6, wide);
    if (fine > 0.0) { tilt -= slope_noise(p, 3.6, 0.05) * 2.4 * fine; }
    s.normal = normalize(s.normal + vec3f(tilt.x, 0, tilt.y) * snow * max(relief, 0.4));
    let grain = lying.slope * 0.9 + clumps.slope * broken;
    s.normal = normalize(s.normal + vec3f(grain.x, 0, grain.y) * snow);
    if (snow > 0.5) { s.kind = K_SNOW; }
  }
  if (!natural) {
    s.normal = normalize(s.normal + vec3f(base.slope.x, 0, base.slope.y) * (0.9 * (1.0 - snow) * (1.0 - 0.92 * wet)));
    let film = wet * wet;
    s.rough = mix(mix(max(base.rough, 0.55), 0.07, film), 0.8, snow);
    // Ripples and a little mud keep puddles from being perfect mirrors.
    let r = slope_noise(p + F.cam.w * 0.15, 2.3, 0.1); s.normal = normalize(s.normal + vec3f(r.x, 0, r.y) * 0.02 * film);
  } else { s.rough = 0.85; }
  return s;
}
