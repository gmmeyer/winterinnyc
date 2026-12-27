// Kind 3: bridge decks, towers, cables, and elevated tracks and viaducts.
// uv is local (along/up or along/across), with world x/z on ordinary decks.
// code.x is the surface. code.y packs palette + 8 * (lattice, floodlit, ballast, rivets).
const DECK_ROAD = 1;
const DECK_CONCRETE = 6;
const CABLE = 7;
const TOWER_STONE = 8;
const STEEL = 14;
const WALKWAY = 15;
const TRACK = 16;
const BROOKLYN = 1;
const HIGH_BRIDGE = 4;
const TRUSS_SPAN = array(2.4, 5.54, 7.5, 12.9, 7.0);
const STEEL_PAINT = array(vec3f(0.42, 0.48, 0.44), vec3f(0.58, 0.54, 0.49), vec3f(0.35, 0.47, 0.58),
  vec3f(0.55, 0.25, 0.22), vec3f(0.43, 0.46, 0.44));
const GRANITE = array(vec3f(0.64, 0.59, 0.52), vec3f(0.68, 0.64, 0.57), vec3f(0.60, 0.59, 0.55),
  vec3f(0.66, 0.64, 0.59), vec3f(0.57, 0.54, 0.49));

fn truss_members(p: vec2f, fp: vec2f, span: f32) -> f32 {
  let q = p.x / span;
  let x = fract(q);
  let aa = max(fp.x / span + fp.y, 0.001);
  let d = min(abs(p.y - x), abs(p.y + x - 1.0));
  let chords = max(band(p.y, -1.0, 0.14, fp.y), band(p.y, 0.86, 2.0, fp.y));
  let posts = centered_stripes(q, 0.072, fp.x / span);
  return max(max(chords, posts), 1.0 - smoothstep(0.055 - aa, 0.055 + aa, d));
}

fn keep(v: V) -> bool {
  let fp = max(fwidth(v.uv), vec2f(1e-4));
  let pack = i32(round(v.code.y));
  if (i32(v.code.x + 0.001) != STEEL || (pack & 8) == 0) { return true; }
  let span = TRUSS_SPAN[clamp(pack % 8, 0, 4)];
  let detail = min(visible(0.6, fp.x), visible(0.13, fp.y));
  return detail < 0.45 || truss_members(v.uv, fp, span) >= 0.47;
}

fn surface(v: V) -> Surface {
  let kind = i32(v.code.x + 0.001);
  let code = i32(round(v.code.y));
  let palette = clamp(code % 8, 0, 4);
  let flags = code / 8;
  let p = v.uv;
  let dx = dpdx(p);
  let dy = dpdy(p);
  let fp = max(abs(dx) + abs(dy), vec2f(1e-4));
  let pixel = max(fp.x, fp.y);
  let n = normalize(v.normal);
  let rel_dx = dpdx(v.rel);
  let rel_dy = dpdy(v.rel);
  let flat = n.y > 0.60;
  var s = plain(srgb(vec3f(0.56, 0.55, 0.52)), n, 0.78);
  s.open = select(0.66, 0.96, flat);
  var exposure = 0.9;
  var ledge = 0.0;
  switch kind {
    case STEEL: {
      let lattice = (flags & 1) != 0;
      let seam = max(centered_stripes(p.x / 3.0, 0.014, fp.x / 3.0),
        centered_stripes(p.y / 1.5, 0.017, fp.y / 1.5));
      let grain = noise(p * vec2f(0.7, 2.4));
      let rust = smoothstep(0.63, 0.86, noise(p * vec2f(0.45, 1.9)) * 0.76 + 0.24 * grain);
      s.color = mix(srgb(STEEL_PAINT[palette]), srgb(vec3f(0.42, 0.27, 0.18)), rust * select(0.20, 0.55, palette == 0));
      s.color *= (0.90 + 0.16 * grain) * (1.0 - 0.19 * seam * select(0.0, 1.0, !lattice));
      if (lattice) {
        let span = TRUSS_SPAN[palette];
        let coarse = 1.0 - min(visible(0.6, fp.x), visible(0.13, fp.y));
        s.color *= mix(1.0, mix(0.30, 0.92, truss_members(p, fp, span)), coarse);
        ledge = 0.65 * band(p.y, 0.958, 1.0, fp.y);
      }
      if ((flags & 8) != 0) {
        let heads = centered_stripes(p.x / 0.15, 0.36, fp.x / 0.15);
        var row = max(band(p.y, 0.05, 0.09, fp.y), band(p.y, 0.91, 0.95, fp.y));
        if (!lattice) {
          let stiff = centered_stripes(p.x / 1.5, 0.075, fp.x / 1.5);
          let shadow = centered_stripes(p.x / 1.5 - 0.05, 0.025, fp.x / 1.5);
          s.color *= 1.0 + 0.14 * stiff - 0.26 * shadow * visible(0.05, fp.x);
          row = centered_stripes(p.y / 1.5 - 0.045, 0.03, fp.y / 1.5);
        }
        s.color *= 1.0 + 0.33 * heads * row * visible(0.07, pixel);
      }
      s.rough = mix(0.44, 0.84, rust);
      s.metal = 0.13 * (1.0 - rust);
      exposure = select(0.68, 0.90, lattice);
    }
    case CABLE: {
      let jacket = mix(STEEL_PAINT[palette], vec3f(0.52, 0.52, 0.51), 0.37);
      let wrapping = centered_stripes((p.x + p.y * 0.08) / 0.14, 0.12, fp.x / 0.14);
      s.color = srgb(jacket) * (0.94 + 0.11 * noise(p * 0.7) - 0.14 * wrapping * visible(0.14, fp.x));
      s.rough = 0.53;
      s.metal = 0.28;
      exposure = 0.85;
      let bulbs = centered_stripes(p.x / 1.8, 0.12, fp.x / 1.8) * band(p.y, 0.36, 0.64, fp.y);
      s.glow = CITY_WARM_WINDOW * (bulbs * 0.65 * F.sun_color.w);
    }
    case WALKWAY: {
      if (palette == BROOKLYN) {
        let board = p.x / 0.15;
        let seam = centered_stripes(board, 0.095, fp.x / 0.15);
        let tint = 0.26 * (hash(vec2f(floor(board + 0.5), 3.7)) - 0.5) * visible(0.15, fp.x);
        let grain = noise(p * vec2f(16.0, 0.6));
        s.color = srgb(vec3f(0.50, 0.41, 0.33)) * (0.92 + tint + 0.18 * grain) * (1.0 - 0.55 * seam);
        let bevel = sin(2.0 * PI * board) * seam * visible(0.025, fp.x);
        s.normal = city_scan_normal(n, rel_dx, rel_dy, dx, dy, vec2f(0.28 * bevel, 0.0));
        s.rough = 0.76;
        let worn = noise(p * vec2f(0.56, 1.8));
        let edge = smoothstep(0.32, 1.86, abs(p.y) + (worn - 0.5) * 0.48);
        let fresh = smoothstep(0.42, 0.92, F.weather.y);
        exposure = mix(0.17 + 0.12 * worn, 0.93, max(edge, fresh));
      } else if (palette == HIGH_BRIDGE) {
        let q = p / 0.20;
        let split = select(centered_stripes(q.y + 0.5, 0.075, fp.y / 0.20),
          centered_stripes(q.x + 0.5, 0.075, fp.x / 0.20), modulo(floor(q.x) + floor(q.y), 2.0) > 0.5);
        let joints = max(centered_stripes(q.x, 0.075, fp.x / 0.20), centered_stripes(q.y, 0.075, fp.y / 0.20));
        s.color = srgb(vec3f(0.57, 0.36, 0.28)) * (1.0 - 0.43 * max(joints, split));
      } else {
        let slab = centered_stripes(p.x / 3.0, 0.012, fp.x / 3.0);
        s.color *= (1.0 - 0.32 * slab) * (0.90 + 0.16 * noise(p * 0.34));
      }
    }
    case TRACK: {
      let ballast = noise(p * 12.0) * visible(0.11, pixel);
      s.color = srgb(vec3f(0.45, 0.43, 0.39)) * (0.86 + 0.34 * ballast + 0.18 * noise(p * 0.5));
      if ((flags & 4) == 0) {
        let ties = stripes(p.x / 0.60 + 0.2, 0.40, fp.x / 0.60) * band(abs(p.y), -1.0, 1.28, fp.y);
        let rails = band(abs(p.y), 0.68, 0.76, fp.y);
        s.color = mix(mix(s.color, srgb(vec3f(0.30, 0.23, 0.18)), ties), srgb(vec3f(0.54, 0.54, 0.53)), rails);
        s.metal = 0.85 * rails;
        s.rough = mix(0.9, 0.28, rails);
        exposure *= 1.0 - 0.93 * rails;
      }
    }
    default: {
      var layer = M_CONCRETE;
      if (kind == TOWER_STONE || kind == 3) { layer = M_STONE; }
      if (kind == DECK_ROAD) { layer = M_ASPHALT; s.color = vec3f(0.105); }
      let grain = scan_grad(layer, p, dx, dy);
      s.normal = city_scan_normal(n, rel_dx, rel_dy, dx, dy, grain.slope * 0.40);
      s.color *= mix(vec3f(1), grain.tint, 0.58);
      s.rough = max(0.57, grain.rough);
      if (layer == M_STONE) {
        let size = select(vec2f(1.4, 0.71), vec2f(1.81, 0.89), kind == TOWER_STONE);
        let joints = city_joints(p, fp, size, 0.035);
        s.color = city_masonry(srgb(GRANITE[palette]) * mix(vec3f(1), grain.tint, 0.56), joints, 0.47);
        s.color *= 0.90 + 0.20 * noise(p * vec2f(0.39, 0.12));
        ledge = select(0.0, 1.0, !flat) * band(fract(p.y / size.y), 0.025, 0.055, fp.y / size.y) * 0.3;
      } else if (kind == DECK_CONCRETE && !flat) {
        let form = max(centered_stripes(p.x / 2.4, 0.012, fp.x / 2.4), centered_stripes(p.y / 1.2, 0.018, fp.y / 1.2));
        s.color *= 1.0 - 0.22 * form;
      } else if (kind == DECK_ROAD) {
        exposure = road_snow(v.world.xz) * 0.85;
        s.rough = mix(0.70, 0.24, F.air.w);
      }
    }
  }
  s = city_snow(s, v, exposure, ledge);
  if ((flags & 2) != 0) {
    s.glow += s.color * vec3f(1.0, 0.80, 0.56) * (0.30 * F.sun_color.w);
  }
  return s;
}
