// Hand-modeled archetypes from the building surface, packed as kind 14.
// code.x: material + 64 * roof. code.y: width in dm * 4 + variant + seed.
const PLAIN_STONE = 16;
const PAVING = 17;
const ESB_BASE = 18;
const ESB_SHAFT = 19;
const ESB_CROWN = 20;
const ESB_MAST = 21;
const ANTENNA = 22;
const CHRYSLER_SHAFT = 23;
const CHRYSLER_CROWN = 24;
const NIROSTA = 25;
const WTC_PODIUM = 26;
const WTC_GLASS = 27;
const WTC_SPIRE = 28;
const FLATIRON = 29;
const WOOLWORTH = 30;
const COPPER = 31;
const LIBERTY = 32;
const GOLD = 33;
const PEDESTAL = 34;
const FORT = 35;
const GC_FACADE = 36;
const GC_SCULPTURE = 37;
const CLOCK = 38;
const ROCK_SHAFT = 39;
const WTC_RING = 40;

const LIMESTONE = vec3f(0.82, 0.77, 0.66);
const VERDIGRIS = vec3f(0.36, 0.60, 0.51);
const LIBERTY_GREEN = vec3f(0.45, 0.64, 0.59);
const STAINLESS = vec3f(0.68, 0.72, 0.75);
const DARK_WINDOW = vec3f(0.030, 0.042, 0.059);

struct WindowBay {
  size: vec2f,
  width: f32,
  sill: f32,
  head: f32,
  entry: f32,
  spandrel: vec3f,
  glass: vec3f,
}

fn tower_facade(before: Surface, m: i32, variant: i32, width: f32, p: vec2f, fp: vec2f) -> Surface {
  var s = before;
  let pixel = max(fp.x, fp.y);
  var bay = WindowBay(vec2f(2.6, 3.81), 1.22, 0.83, 3.05, 0.0, srgb(vec3f(0.55, 0.56, 0.58)), DARK_WINDOW);
  switch m {
    case ESB_BASE: {
      bay = WindowBay(vec2f(3.1, 5.0), 1.9, 1.0, 4.1, 5.0, bay.spandrel, DARK_WINDOW);
    }
    case ESB_CROWN: {
      bay = WindowBay(vec2f(1.6, 3.8), 0.56, 0.60, 3.20, 0.0, srgb(vec3f(0.65, 0.66, 0.67)), DARK_WINDOW);
    }
    case CHRYSLER_SHAFT: {
      bay = WindowBay(vec2f(1.91, 3.7), 1.03, 0.90, 2.95, 5.0, srgb(vec3f(0.48, 0.49, 0.50)), DARK_WINDOW);
      let corner = max(band(p.x, -0.1, 0.72, fp.x), band(p.x, width - 0.72, width + 0.1, fp.x));
      s.color = mix(s.color, bay.spandrel * (0.92 + 0.17 * noise(p * 4.0)), corner * step(0.8, width));
    }
    case FLATIRON: {
      let rustication = stripes(p.y / 0.62, 0.075, fp.y / 0.62) * (1.0 - step(15.0, p.y));
      let belts = max(band(p.y, 14.7, 15.0, fp.y), band(p.y, 36.9, 37.18, fp.y));
      s.color *= 1.0 - 0.28 * rustication + 0.13 * belts;
      if (width > 24.0) { s.color *= 0.97 + 0.07 * sin(p.x * (2.0 * PI / 6.4)); }
      let terra = s.color * (0.84 + 0.17 * noise(p * vec2f(2.5, 0.74)));
      bay = WindowBay(vec2f(1.6, 3.7), 0.96, 0.85, 2.90, 4.6, terra, DARK_WINDOW);
    }
    case WOOLWORTH: {
      let motif = stripes(p.x / 0.36, 0.52, fp.x / 0.36);
      let terra = mix(s.color, srgb(vec3f(0.45, 0.55, 0.65)), motif * 0.30);
      bay = WindowBay(vec2f(1.75, 3.9), 1.10, 0.70, 3.20, 6.0, terra, DARK_WINDOW);
    }
    case ROCK_SHAFT: {
      bay = WindowBay(vec2f(1.60, 3.8), 0.86, 0.80, 3.10, 7.0, srgb(vec3f(0.35, 0.31, 0.26)), DARK_WINDOW);
    }
    case WTC_GLASS: {
      bay = WindowBay(vec2f(1.52, 4.0), 1.45, 0.40, 4.0, 0.0, srgb(vec3f(0.38, 0.45, 0.49)),
        srgb(select(vec3f(0.32, 0.45, 0.54), vec3f(0.25, 0.36, 0.44), variant == 1)));
      s.color = srgb(vec3f(0.57, 0.61, 0.64));
      s.metal = 0.35;
      s.rough = 0.45;
    }
    default: {}
  }
  let span = max(width, bay.size.x);
  let count = max(1.0, round(span / bay.size.x));
  let pitch = span / count;
  let grid = vec2f(p.x / pitch, p.y / bay.size.y);
  let cell = floor(grid);
  let u = (fract(grid.x) - 0.5) * pitch;
  let up = fract(grid.y) * bay.size.y;
  let half = min(bay.width * 0.5, pitch * 0.48);
  let column = band(abs(u), -1.0, half, fp.x);
  let jamb = band(abs(u), half - 0.054, half + 0.056, fp.x);
  let frame = centered_stripes(u / max(half * 2.0, 0.1), 0.064, fp.x / max(half * 2.0, 0.1));
  let head = bay.head - select(0.0, abs(u * u) * 0.27, m == FLATIRON && p.y > 14.0 && p.y < 80.0);
  let window = column * band(up, bay.sill, head, fp.y) * (1.0 - 0.65 * frame) * step(0.1, p.y);
  let reveal = band(abs(u), half - 0.16, half + 0.045, fp.x) * band(up, bay.sill - 0.03, head + 0.08, fp.y);
  s.color = mix(s.color, bay.spandrel, column);
  s.color *= 1.0 - 0.18 * reveal;
  s.color = mix(s.color, s.color * 1.20, jamb * select(0.15, 0.68, m == ESB_SHAFT || m == WOOLWORTH));
  let tint = 1.0 + 0.28 * (hash(cell + f32(m) * 2.71) - 0.5) * visible(1.5, pixel);
  s = city_glass(s, bay.glass * tint, window, select(0.18, 0.12, m == WTC_GLASS));
  s.glow = city_window_light(cell, f32(m) * 2.13, window, pixel);
  if (bay.entry > 0.0) {
    let shop = band(p.y, 0.14, bay.entry - 0.18, fp.y);
    let posts = centered_stripes(grid.x, 0.17, fp.x / pitch);
    let rail = centered_stripes(p.y / (bay.entry * 0.61), 0.043, fp.y / (bay.entry * 0.61));
    let entry = shop * (1.0 - max(posts, rail));
    s = city_glass(s, srgb(vec3f(0.24, 0.27, 0.29)), entry, 0.22);
    s.glow = mix(s.glow, CITY_WARM_WINDOW * 0.25, entry);
  }
  return s;
}

fn grand_central(before: Surface, variant: i32, width: f32, p: vec2f, fp: vec2f) -> Surface {
  var s = before;
  let stone = s.color;
  let x = p.x - 0.5 * width;
  let pixel = max(fp.x, fp.y);
  var pane = 0.0;
  var frame = 0.0;
  var doors = 0.0;
  if (variant == 2) {
    let q = vec2f(x, p.y - 33.3);
    let r = length(q);
    pane = 1.0 - smoothstep(6.4 - pixel, 6.4 + pixel, r);
    frame = max(centered_stripes(atan2(q.y, q.x) * (9.0 / PI), 0.08, pixel * 3.0 / max(r, 0.5)),
      centered_stripes(r / 1.6, 0.08, pixel / 1.6));
  } else {
    let base = stripes(p.y / 0.70, 0.074, fp.y / 0.70) * (1.0 - step(7.5, p.y));
    s.color *= 1.0 - 0.29 * base;
    if (variant == 1 && abs(x) < 20.0) {
      let ax = x - round(x / 13.0) * 13.0;
      let arch = city_arch(vec2f(ax, p.y), 4.6, 8.0, 21.5, 2);
      pane = smoothstep(-pixel, pixel, arch);
      frame = max(centered_stripes(ax / 1.15, 0.10, fp.x / 1.15), centered_stripes(p.y / 1.6, 0.082, fp.y / 1.6));
      let columns = max(band(abs(ax), 5.20, 6.30, fp.x),
        band(abs(ax), 6.7, 7.8, fp.x) * step(abs(x), 16.0)) * band(p.y, 7.5, 26.2, fp.y);
      let flutes = centered_stripes(p.x / 0.22, 0.38, fp.x / 0.22);
      s.color = mix(s.color, stone * (1.13 - 0.19 * flutes), columns);
      doors = band(abs(ax), -1.0, 2.2, fp.x) * band(p.y, -1.0, 5.6, fp.y);
    } else {
      let wx = centered_stripes(x / 4.4 - 0.5, 0.45, fp.x / 4.4);
      pane = wx * max(band(p.y, 9.50, 14.20, fp.y), band(p.y, 17.40, 23.0, fp.y));
      frame = max(centered_stripes(x / 1.10, 0.08, fp.x / 1.10), centered_stripes(p.y / 1.45, 0.07, fp.y / 1.45));
    }
    let cornice = band(p.y, 26.2, 28.0, fp.y);
    let dentil = stripes(x / 0.43, 0.49, fp.x / 0.43) * band(p.y, 26.7, 27.26, fp.y);
    s.color = mix(s.color, stone * (1.12 - 0.39 * dentil), cornice);
    s.color *= 1.0 - 0.22 * band(p.y, 28.0, 28.6, fp.y);
  }
  let sash = pane * frame;
  let window = pane * (1.0 - frame);
  let bronze = srgb(vec3f(0.26, 0.20, 0.13));
  s.color = mix(s.color, bronze * mix(0.9, 1.15, noise(p * vec2f(8, 2))), max(sash, doors));
  s.metal = 0.48 * max(sash, doors);
  s = city_glass(s, DARK_WINDOW * 1.30, window, 0.21);
  s.glow = CITY_WARM_WINDOW * (0.38 * window + 0.06 * doors);
  s.open *= 1.0 - pane * 0.15;
  return s;
}

fn surface(v: V) -> Surface {
  let code = i32(round(v.code.x));
  let m = code % 64;
  let roof = ((code / 64) & 1) != 0;
  let param = i32(floor(v.code.y + 0.0005));
  let variant = param % 4;
  let width = f32(param / 4) * 0.1;
  let p = v.uv;
  let uv_dx = dpdx(p);
  let uv_dy = dpdy(p);
  let rel_dx = dpdx(v.rel);
  let rel_dy = dpdy(v.rel);
  let fp = max(abs(uv_dx) + abs(uv_dy), vec2f(1e-4));
  let pixel = max(fp.x, fp.y);
  let n = normalize(v.normal);
  let night = F.sun_color.w;
  let z = select(p.y, v.world.y, roof);
  let office = m == ESB_BASE || m == ESB_SHAFT || m == ESB_CROWN || m == CHRYSLER_SHAFT || m == ROCK_SHAFT
    || m == WOOLWORTH || (m == FLATIRON && variant != 1) || m == WTC_GLASS;
  var stone = LIMESTONE;
  var block = vec2f(1.65, 0.74);
  var layer = M_STONE;
  switch m {
    case CHRYSLER_SHAFT: {
      stone = vec3f(0.85, 0.82, 0.75);
      block = vec2f(0.215, 0.076);
      layer = M_WORN_BRICK;
    }
    case FLATIRON: { stone = vec3f(0.77, 0.72, 0.62); block = vec2f(1.04, 0.50); }
    case WOOLWORTH: { stone = vec3f(0.87, 0.82, 0.69); block = vec2f(1.19, 0.55); }
    case PEDESTAL: { stone = vec3f(0.72, 0.61, 0.51); block = vec2f(1.48, 0.78); }
    case FORT: { stone = vec3f(0.58, 0.57, 0.53); block = vec2f(1.48, 0.64); }
    case GC_FACADE: { stone = vec3f(0.82, 0.77, 0.67); block = vec2f(1.95, 0.85); }
    case GC_SCULPTURE: { stone = vec3f(0.77, 0.73, 0.65); }
    case PAVING: { stone = vec3f(0.62, 0.61, 0.57); layer = M_SIDEWALK; }
    default: {}
  }
  let scan = scan_grad(layer, p, uv_dx, uv_dy);
  let rock = srgb(stone) * mix(vec3f(1), scan.tint, 0.39) * (0.91 + 0.17 * noise(p * vec2f(0.28, 0.11)));
  let joints = city_joints(p, fp, block, select(0.019, 0.009, m == CHRYSLER_SHAFT));
  let stone_n = city_scan_normal(n, rel_dx, rel_dy, uv_dx, uv_dy, scan.slope * 0.42);
  var s = plain(city_masonry(rock, joints, 0.32), stone_n, max(scan.rough, 0.62));
  s.open = select(mix(0.70, 0.98, smoothstep(1.0, 30.0, p.y)), 0.98, roof);
  var ledge = 0.0;
  var exposure = 0.94;
  var flood = 0.0;
  var flood_color = vec3f(1.0, 0.81, 0.59);

  if (roof && m != COPPER && m != LIBERTY && m != GOLD && m != NIROSTA && m != CHRYSLER_CROWN && m != ESB_MAST) {
    let slab = max(centered_stripes(p.x / 1.20, 0.030, fp.x / 1.20), centered_stripes(p.y / 1.20, 0.030, fp.y / 1.20));
    s.color = rock * (1.0 - 0.29 * slab);
    exposure = mix(0.78, 1.0, noise(v.world.xz * 0.23));
  } else if (office && !roof) {
    s = tower_facade(s, m, variant, width, p, fp);
    if (s.kind == K_GLASS) { s.normal = n; }
    if (m == WTC_GLASS) { s.glow += CITY_COOL_WINDOW * (0.20 * band(p.y, 384.0, 410.0, fp.y)); }
    if (m == FLATIRON) {
      ledge = max(band(p.y, 14.85, 15.05, fp.y), band(p.y, 37.10, 37.27, fp.y));
    }
  } else {
    switch m {
      case ESB_MAST, ANTENNA, WTC_RING, WTC_SPIRE, NIROSTA, CHRYSLER_CROWN: {
        s = plain(srgb(STAINLESS), n, 0.32);
        s.metal = 0.88;
        if (m == CHRYSLER_CROWN && !roof) {
          let r = length(p);
          let radius = max(width, 1.0);
          let a = atan2(max(p.y, 0.0), p.x);
          let arches = max(6.0, floor(PI * radius / 1.9));
          let q = a * (arches / PI);
          let fw = pixel * arches / (PI * max(r, 0.45));
          let t = (r - radius + 3.0) / 2.6;
          let half = 0.41 * (1.0 - sat(t));
          let wedge = band(fract(q) - 0.5, -half, half, fw);
          let pane = band(t, 0.0, 1.0, pixel / 2.6) * step(0.0, p.y) * mix(0.40, wedge, visible(1.5, pixel));
          let ribs = centered_stripes(q, 0.10, fw) * step(0.0, p.y);
          s.color *= 0.88 + 0.16 * ribs + 0.17 * band(r, radius - 0.35, radius + 0.30, pixel);
          s = city_glass(s, vec3f(0.017, 0.023, 0.040), pane, 0.23);
          s.glow = vec3f(1.0, 0.91, 0.75) * (0.68 * pane);
          flood = 0.25;
          flood_color = vec3f(0.90, 0.95, 1.0);
        } else if (m == ESB_MAST) {
          s.color *= 1.0 - 0.24 * stripes(p.x / 0.9, 0.29, fp.x / 0.9);
          let drum = band(p.y, 371.0, 376.6, fp.y) * stripes(p.x / 1.15, 0.70, fp.x / 1.15);
          let glass = max(drum, select(0.0, stripes(p.x / 1.5, 0.45, fp.x / 1.5)
            * (1.0 - stripes(p.y / 3.8, 0.12, fp.y / 3.8)), variant == 1));
          s = city_glass(s, DARK_WINDOW, glass, 0.17);
          s.glow = CITY_WARM_WINDOW * (0.37 * glass);
        } else if (m == ANTENNA || m == WTC_RING) {
          let period = select(1.40, 3.0, m == WTC_RING);
          let bars = max(centered_stripes((p.x - p.y) / period, 0.16, length(fp) / period),
            centered_stripes((p.x + p.y) / period, 0.16, length(fp) / period));
          s.color *= mix(0.25, 0.91, bars);
          if (m == ANTENNA) {
            let lamp = max(band(p.y, 441.4, 443.2, fp.y), max(band(p.y, 418.0, 419.0, fp.y), band(p.y, 400.0, 401.0, fp.y)));
            s.glow = vec3f(1.0, 0.026, 0.013) * (lamp * (0.48 + 1.32 * step(0.5, fract(F.cam.w * 0.5))));
          }
        } else if (m == WTC_SPIRE) {
          s.glow = vec3f(0.84, 0.92, 1.0) * (band(p.y, 537.5, 542.0, fp.y) * (1.18 + 0.52 * sin(F.cam.w * 2.0)));
        } else {
          s.color *= 0.94 + 0.12 * centered_stripes(p.x / 0.5, 0.24, fp.x / 0.5);
          flood = 0.13;
        }
      }
      case WTC_PODIUM: {
        let fin = stripes(p.x / 1.52, 0.42, fp.x / 1.52);
        s.color = srgb(mix(vec3f(0.47, 0.57, 0.63), vec3f(0.76, 0.83, 0.87), fin));
        s.rough = 0.26;
        s.metal = 0.28;
        let grid = max(centered_stripes(p.x / 3.0, 0.056, fp.x / 3.0), band(p.y, 7.30, 7.60, fp.y));
        let panes = band(p.y, 0.15, 15.0, fp.y) * (1.0 - grid);
        s = city_glass(s, srgb(vec3f(0.26, 0.33, 0.40)), panes, 0.15);
        s.glow = CITY_WARM_WINDOW * (0.32 * panes) + s.color * 0.045;
      }
      case FLATIRON: {
        let dentils = stripes(p.x / 0.37, 0.47, fp.x / 0.37) * band(p.y, 82.02, 82.72, fp.y);
        let trim = stripes((p.y - 81.6) / 0.31, 0.32, fp.y / 0.31);
        s.color = rock * (1.10 - 0.36 * dentils - 0.13 * trim);
        ledge = band(p.y, 83.25, 83.41, fp.y);
      }
      case COPPER, LIBERTY: {
        let bronze = m == COPPER && variant == 1;
        let patina = select(select(VERDIGRIS, vec3f(0.27, 0.35, 0.30), bronze), LIBERTY_GREEN, m == LIBERTY);
        let streak = noise(p * vec2f(0.87, 0.091));
        let seams = centered_stripes(p.x / 0.60, 0.086, fp.x / 0.60);
        s.color = srgb(patina) * (0.79 + 0.27 * streak + 0.10 * noise(p * 3.1));
        s.color *= 1.0 - select(0.0, 0.16 * seams, m == COPPER && !bronze);
        s.normal = n;
        s.metal = select(0.24, 0.40, bronze);
        s.rough = mix(0.45, 0.68, streak);
        if (m == LIBERTY && variant == 2) {
          let windows = band(p.x, 1.0, 5.7, fp.x) * band(p.y, 0.25, 0.90, fp.y)
            * stripes(p.x / 0.19, 0.60, fp.x / 0.19);
          s = city_glass(s, DARK_WINDOW * 0.70, windows, 0.21);
          s.glow = CITY_WARM_WINDOW * (windows * 0.29);
        }
        exposure = select(0.57, 0.77, roof);
      }
      case GOLD: {
        s = plain(srgb(vec3f(0.97, 0.70, 0.24)) * (0.89 + 0.22 * noise(p * 2.1)), n, 0.32);
        s.metal = 0.86;
        flood = 0.38;
        let flame = step(40.0, p.y);
        s.glow = vec3f(1.0, 0.55, 0.13) * ((0.34 + 0.04 * sin(F.cam.w * 7.0 + p.y * 3.0)) * flame);
        exposure = 0.10;
      }
      case PEDESTAL, FORT: {
        if (variant == 1) {
          let loggia = band(p.y, 32.2, 37.0, fp.y) * (1.0 - centered_stripes(p.x / 2.0, 0.30, fp.x / 2.0));
          s.color *= 1.0 - 0.66 * loggia;
        }
      }
      case GC_FACADE: {
        s = grand_central(s, variant, width, p, fp);
        if (s.kind == K_GLASS) { s.normal = n; }
        ledge = band(p.y, 27.90, 28.07, fp.y);
      }
      case GC_SCULPTURE: { s.color = rock * (0.88 + 0.21 * noise(p * 0.88)); }
      case CLOCK: {
        let r = length(p);
        let a = atan2(p.x, p.y);
        let enamel = array(vec3f(0.77, 0.20, 0.14), vec3f(0.86, 0.64, 0.19), vec3f(0.18, 0.35, 0.53));
        let ring = band(r, 1.54, 2.1, pixel);
        let face = mix(srgb(vec3f(0.95, 0.89, 0.73)), srgb(enamel[i32(modulo(floor((a + PI) * 6.0 / PI), 3.0))]), ring);
        let hands = city_clock(p, 1.51, pixel) * (1.0 - ring);
        s = plain(mix(face, vec3f(0.025, 0.018, 0.013), hands), n, 0.26);
        s.kind = K_GLASS;
        s.glow = face * ((1.0 - hands) * (0.48 - 0.21 * ring));
        exposure = 0.30;
      }
      default: {}
    }
  }

  if ((m <= ESB_MAST && m != PAVING && m != PLAIN_STONE) || m == ANTENNA) {
    flood = max(flood, smoothstep(265.0, 325.0, z) * select(0.25, 0.65, m == ESB_MAST || m == ESB_CROWN));
    flood_color = vec3f(0.93, 0.96, 1.0);
  } else if (m == WTC_SPIRE || m == WTC_RING) {
    flood = 0.44;
    flood_color = vec3f(0.88, 0.94, 1.0);
  } else if (m == FLATIRON) {
    flood = 0.25 * smoothstep(69.0, 82.0, z);
  } else if (m == WOOLWORTH || m == COPPER) {
    flood = 0.15 * smoothstep(110.0, 131.0, z) + 0.31 * smoothstep(169.0, 188.0, z);
  } else if (m == LIBERTY) {
    flood = 0.43 * mix(0.40, 1.0, sat(0.63 - n.y));
    flood_color = vec3f(0.87, 1.0, 0.94);
  } else if (m == PEDESTAL || m == FORT) {
    flood = select(0.24, 0.33, m == PEDESTAL);
  } else if (m == GC_FACADE || m == GC_SCULPTURE) {
    flood = mix(0.42, 0.27, sat(p.y / 42.0));
  } else if (m == ROCK_SHAFT) {
    flood = 0.34 * smoothstep(235.0, 249.0, z);
  }
  // Keep the directed wash on snow-covered setbacks and stone caps too.
  s.glow *= night;
  s = city_snow(s, v, exposure, ledge);
  s.glow += s.color * flood_color * (flood * night);
  return s;
}
