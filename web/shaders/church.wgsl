// code.x: part + 16 * (street front + 2 * style + 8 * masonry) + 1024 * width in dm.
// code.y: top height in dm and fractional church seed. Wall uv is centered across, meters up.
const WALL = 0;
const GABLE = 1;
const TOWER = 2;
const FLAT_ROOF = 4;
const SPIRE = 5;
const PINNACLE = 6;
const GOTHIC = 1;
const ROMANESQUE = 2;
const MODERN = 3;
const GRAY_STONE = 1;
const RED_BRICK = 3;
const GLASS = 0;
const LOUVERS = 1;
const DOORS = 2;

struct Opening {
  x: f32,
  width: f32,
  sill: f32,
  spring: f32,
  fill: i32,
}

fn church_random(seed: f32, salt: f32) -> f32 {
  return hash(vec2f(seed * 1024.0 + salt * 3.7, salt * 13.1 + 7.0));
}

fn church_panes(p: vec2f, fp: vec2f, seed: f32) -> vec4f {
  let pane = vec2f(0.30, 0.39);
  let q = p / pane;
  let h = hash(floor(q) + seed * 37.0);
  let detail = visible(0.30, max(fp.x, fp.y));
  var tint = vec3f(0.23, 0.33, 0.56);
  if (h > 0.39) { tint = vec3f(0.57, 0.21, 0.21); }
  if (h > 0.64) { tint = vec3f(0.60, 0.44, 0.18); }
  if (h > 0.83) { tint = vec3f(0.24, 0.45, 0.36); }
  let lead = max(stripes(q.x, 0.082, fp.x / pane.x), stripes(q.y, 0.067, fp.y / pane.y));
  return vec4f(mix(vec3f(0.34, 0.31, 0.36), tint, detail), lead);
}

fn surface(v: V) -> Surface {
  let code = i32(round(v.code.x));
  let part = code % 16;
  let flags = (code % 1024) / 16;
  let style = (flags / 2) % 4;
  let material = clamp((flags / 8) % 8, 0, 4);
  let width = max(0.1 * f32(code / 1024), 0.1);
  let top = max(0.1 * floor(v.code.y + 0.0005), 0.2);
  let seed = fract(v.code.y);
  let p = v.uv;
  let dx = dpdx(p);
  let dy = dpdy(p);
  let fp = max(abs(dx) + abs(dy), vec2f(1e-4));
  let pixel = max(fp.x, fp.y);
  let n = normalize(v.normal);
  let brick = material >= RED_BRICK;
  let colors = array(vec3f(0.51, 0.42, 0.35), vec3f(0.58, 0.56, 0.51), vec3f(0.73, 0.70, 0.64),
    vec3f(0.55, 0.35, 0.29), vec3f(0.70, 0.60, 0.46));
  let stone = srgb(colors[material]) * mix(0.94, 1.08, church_random(seed, 1.0));
  let layer = select(M_STONE, M_RED_BRICK, brick);
  let grain = scan(layer, p);
  let size = select(select(vec2f(1.06, 0.51), vec2f(0.83, 0.42), material == GRAY_STONE), vec2f(0.21, 0.076), brick);
  let courses = city_joints(p, fp, size, select(0.022, 0.010, brick));
  let aged = 0.87 + 0.20 * noise(p * vec2f(0.21, 0.36) + seed * 71.0);
  var color = city_masonry(stone, courses, select(0.32, 0.18, brick)) * aged;
  color *= mix(vec3f(1), grain.tint, select(0.44, 0.31, brick));
  let textured_normal = city_scan_normal(n, dpdx(v.rel), dpdy(v.rel), dx, dy, grain.slope * 0.42);
  var s = plain(color, textured_normal, max(0.62, grain.rough));
  let trim = select(stone * 1.17, srgb(vec3f(0.74, 0.70, 0.62)), brick);
  let r = church_random(seed, 21.0);
  if (part > TOWER) {
    if (part == FLAT_ROOF) {
      s.color = srgb(vec3f(0.31, 0.30, 0.29)) * (0.86 + 0.25 * noise(p * 0.74));
    } else if (part == PINNACLE || (part == SPIRE && !brick && style != MODERN && church_random(seed, 22.0) < 0.40)) {
      s.color = select(color * 1.07, trim, brick);
    } else {
      let copper = part == SPIRE && style != MODERN && r < 0.20;
      var roof = mix(vec3f(0.27, 0.29, 0.33), vec3f(0.40, 0.42, 0.45), r);
      if (r > 0.88) { roof = vec3f(0.51, 0.32, 0.25); }
      if (copper) { roof = vec3f(0.36, 0.54, 0.45); }
      let slates = city_joints(p, fp, vec2f(0.40, 0.32), 0.042);
      let seams = centered_stripes(p.x / 0.63, 0.065, fp.x / 0.63);
      s.color = city_masonry(srgb(roof), select(slates, vec2f(seams, 0.0), copper), 0.28) * aged;
      s.rough = select(0.71, 0.50, copper);
      s.metal = select(0.0, 0.23, copper);
    }
    return city_snow(s, v, 0.95, 0.0);
  }

  let traditional = style != MODERN;
  let rise = select(select(0.5, 0.866, style == GOTHIC), 0.0, !traditional);
  var front = (flags & 1) != 0;
  var portal_x = 0.0;
  var portal_w = clamp(select(0.28, 0.42, part == TOWER) * width, 1.8, 3.4);
  var o = Opening(0.0, 0.0, 0.0, 0.0, GLASS);
  let belfry = clamp(0.20 * top, 3.5, 6.5);
  let clock_r = min(0.30 * width, 1.3);
  let clock_y = top - belfry - clock_r - 0.6;
  let clock = part == TOWER && traditional && width >= 3.0 && church_random(seed, 8.0) < 0.5;
  var buttress = 0.0;
  var ledge = band(p.y, 0.51, 0.66, fp.y);
  color = mix(color, trim * 0.78, band(p.y, -3.0, 0.61, fp.y));
  if (part == WALL) {
    let span = select(select(3.6, 4.2, style == GOTHIC), 2.6, !traditional);
    let bays = max(1.0, round(width / span));
    let bay = width / bays;
    let u = (p.x + 0.5 * width) / bay;
    let h = top / max(1.0, floor(top / 13.0 + 0.3));
    let level = clamp(floor(p.y / h) * h, 0.0, top - h);
    o.x = (floor(u) + 0.5) * bay - 0.5 * width;
    o.width = min(select(0.36, 0.42, style == GOTHIC) * bay, 2.2);
    if (!traditional) { o.width = min(0.8, 0.3 * bay); }
    o.sill = level + clamp(0.22 * h, 1.6, 3.5);
    o.spring = level + h - clamp(0.12 * h, 0.8, 2.0) - rise * o.width;
    front = front && width > 8.0 && floor(u) == floor(0.5 * bays);
    portal_x = o.x;
    portal_w = min(0.6 * bay, 2.4);
    if (front) { o.sill = max(o.sill, portal_w * 1.75 + 1.2); }
    if (width < 1.6 || o.spring < o.sill + 1.0) { o.width = 0.0; }
    if (traditional) {
      let edge = (fract(u + 0.5) - 0.5) * bay;
      let pier = 0.34 - 0.08 * step(0.5 * top, p.y);
      let below = band(p.y, -2.0, top - 0.7, fp.y);
      buttress = band(abs(edge), -1.0, pier, fp.x) * below;
      color *= 1.0 - 0.27 * band(edge, pier, pier + 0.24, fp.x) * below;
      let eaves = band(p.y, top - 0.48, top + 0.05, fp.y);
      let corbels = stripes(p.x / 0.6, 0.46, fp.x / 0.6) * band(p.y, top - 0.48, top - 0.27, fp.y);
      color = mix(color, trim * (1.0 - 0.43 * corbels), eaves);
      ledge = max(ledge, band(p.y, top - 0.13, top, fp.y));
    }
  } else if (part == GABLE) {
    if (traditional) {
      buttress = band(0.5 * width - abs(p.x), -1.0, 0.46, fp.x);
    } else {
      o = Opening(0.0, min(1.0, 0.12 * width), 2.6, top + 0.15 * width, GLASS);
    }
  } else {
    let in_belfry = p.y > top - belfry;
    let bay = width / select(2.0, 1.0, width < 4.0);
    let stage = floor(p.y / 7.0) * 7.0;
    let x = (floor((p.x + 0.5 * width) / bay) + 0.5) * bay - 0.5 * width;
    let head = select(stage + 5.5, top - 0.60, in_belfry);
    let w = select(min(0.75, 0.20 * width), min(0.50 * bay, 1.60), in_belfry);
    o = Opening(select(0.0, x, in_belfry), w, select(stage + 2.0, top - belfry + 0.5, in_belfry),
      head - rise * w, select(GLASS, LOUVERS, in_belfry));
    if (!in_belfry && head > select(top - belfry, clock_y - clock_r, clock) - 0.4) { o.width = 0.0; }
    if (traditional && width > 3.0) {
      buttress = band(0.5 * width - abs(p.x), -1.0, 0.48, fp.x);
      let course = max(band(p.y, top - belfry - 0.25, top - belfry, fp.y),
        stripes(p.y / 7.0, 0.25 / 7.0, fp.y / 7.0) * step(p.y, top - belfry));
      color = mix(color, trim, course);
      ledge = max(ledge, band(p.y, top - belfry - 0.05, top - belfry + 0.08, fp.y));
    }
  }

  let portal_top = min(portal_w * 1.75 + 0.4, max(top * 0.6, 3.0));
  if (front && p.y < portal_top + 0.4 && abs(p.x - portal_x) < portal_w) {
    o = Opening(portal_x, portal_w, -2.0, portal_top - rise * portal_w, DOORS);
  }
  color = mix(color, mix(color, trim, 0.48) * 1.06, buttress);
  let q = p - vec2f(o.x, 0.0);
  let arch = select(-2.0, city_arch(q, o.width * 0.5, o.sill, o.spring, style), o.width > 0.0);
  let opening = smoothstep(-0.55 * pixel, 0.55 * pixel, arch);
  let molding = smoothstep(-pixel, pixel, arch + select(0.21, 0.08, !traditional)) - opening;
  let reveal = (1.0 - smoothstep(0.01, 0.19, arch)) * opening;
  color = mix(color, trim, molding * (1.0 - buttress));

  var tracery = band(q.x, -0.053, 0.053, fp.x) * step(1.2, o.width) * step(p.y, o.spring) * opening;
  var rose = 0.0;
  var glass_q = q;
  if (part == GABLE && traditional) {
    let radius = min(0.20 * width, 3.0);
    glass_q = p - vec2f(0.0, max(top - 0.2 * radius, select(0.0, portal_top, front) + radius + 1.0));
    let d = length(glass_q);
    rose = 1.0 - smoothstep(radius - pixel, radius + pixel, d);
    let spoke = centered_stripes(atan2(glass_q.y, glass_q.x) * (6.0 / PI), 0.13, pixel * 6.0 / (PI * max(d, 0.05)));
    let ring = band(d, 0.30 * radius, 0.38 * radius, pixel);
    tracery = max(tracery, rose * max(ring, spoke * step(0.30 * radius, d)));
    color = mix(color, trim, band(d, radius - 0.12, radius + 0.22, pixel));
  }

  var glass = max(rose, opening * select(0.0, 1.0, o.fill == GLASS));
  let panes = church_panes(glass_q, fp, seed);
  let pane_color = srgb(panes.rgb) * (0.38 * (1.0 - 0.50 * panes.a));
  var inside = mix(pane_color, trim * 0.76, tracery);
  if (o.fill == DOORS && rose < 0.01) {
    let wood = srgb(vec3f(0.33, 0.19, 0.12)) * (0.85 + 0.27 * noise(q * vec2f(21, 0.8)));
    let seams = max(stripes(q.x / 0.16, 0.09, fp.x / 0.16), band(q.x, -0.028, 0.028, fp.x));
    let straps = max(band(q.y, 0.68, 0.77, fp.y), band(q.y, 1.94, 2.04, fp.y));
    inside = mix(wood, srgb(vec3f(0.14, 0.14, 0.13)), max(seams * 0.69, straps));
  } else if (o.fill == LOUVERS) {
    let slats = stripes(q.y / 0.24, 0.49, fp.y / 0.24);
    inside = mix(vec3f(0.014, 0.014, 0.015), srgb(vec3f(0.29, 0.26, 0.23)), slats);
  }
  glass *= 1.0 - tracery;
  let hole = max(opening, rose);
  s.color = mix(color, inside * (1.0 - 0.54 * reveal), hole);
  s.normal = normalize(mix(textured_normal, n, hole));
  s.rough = mix(s.rough, 0.24, glass);
  s.open = mix(0.70, 0.94, smoothstep(0.0, 30.0, p.y)) * (1.0 - 0.28 * reveal);
  if (glass > 0.5) { s.kind = K_GLASS; }
  let service = smoothstep(16.4, 17.7, F.sky_sun.w) * (1.0 - smoothstep(21.4, 23.0, F.sky_sun.w));
  let lit = mix(0.23, 0.95, step(church_random(seed, 9.0), 0.61));
  s.glow = (srgb(panes.rgb) * 0.73 + vec3f(0.058, 0.027, 0.012)) * (glass * service * lit * F.sun_color.w * (1.0 - 0.67 * panes.a));
  if (clock) {
    let c = p - vec2f(0.0, clock_y);
    let d = length(c);
    let face = 1.0 - smoothstep(clock_r - pixel, clock_r + pixel, d);
    let marks = city_clock(c, clock_r, pixel);
    let rim = band(d, clock_r, clock_r + 0.16, pixel);
    let dial = mix(srgb(vec3f(0.86, 0.82, 0.69)), vec3f(0.028), marks);
    s.color = mix(mix(s.color, trim, rim), dial, face);
  }
  if (o.width > 0.0 && o.fill != DOORS) {
    ledge = max(ledge, band(p.y, o.sill - 0.052, o.sill + 0.095, fp.y)
      * band(abs(q.x), -1.0, 0.5 * o.width + 0.16, fp.x));
  }
  return city_snow(s, v, 0.94, ledge);
}
