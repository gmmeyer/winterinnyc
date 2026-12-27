// The large landmarks' own meshes. code.x is material + 64 * roof; code.y is
// width in dm * 4 + variant + seed. UV is in meters except where noted below.
const GUGGENHEIM = 41;
const NYPL = 42;
const CATHEDRAL = 43;
const SLATE = 44;
const UN_GLASS = 45;
const UN_MARBLE = 46;
const CITIGROUP = 47;
const HEARST = 48;
const HEARST_BASE = 49;
const MET = 50;
const SKYLIGHT = 51;
const VESSEL = 52;
const WHITE_STEEL = 53;
const STADIUM = 54;
const PLAYFIELD = 55;
const UNISPHERE = 56;
const RIDE = 57;
const MARQUEE = 58;
const GOTHIC = 59;
const NYT = 62;
const MIDTOWN = 63;

const MARBLE = vec3f(0.76, 0.74, 0.69);
const TUCKAHOE = vec3f(0.70, 0.67, 0.61);
const WHITE = vec3f(0.89, 0.88, 0.84);
const BRONZE = vec3f(0.34, 0.25, 0.16);
const COPPER_CLAD = vec3f(0.65, 0.44, 0.31);
const SILVER = vec3f(0.74, 0.75, 0.75);
const NAVY = vec3f(0.14, 0.25, 0.48);

// Coarse continent silhouettes used only on the far Unisphere's closed sphere.
const LAND = array(0u, 0u, 4192256u, 32u, 2283700188u, 16382u, 4263927804u, 65535u,
  4269866944u, 10239u, 4286709632u, 2047u, 4286611328u, 1023u, 4085268224u, 255u, 4290774528u, 255u,
  4290780160u, 126u, 2143342592u, 100u, 1048698880u, 160u, 1040703488u, 1216u, 1007149056u, 0u,
  1577566208u, 3840u, 470007808u, 8064u, 201441280u, 3456u, 49152u, 0u, 16384u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u);

// Seven-segment letters: a stadium, a Ferris wheel, and our own HOLLY HILL MUSIC HALL (no real hall's name; docs/QUESTS.md).
const SIGN_WORDS = array(110,119,55,118,121,121,0,109,120,119,94,6,62,55,
  62,63,55,94,121,80,0,62,118,121,121,56,
  118,63,56,56,110,0,118,6,56,56,0,55,62,109,6,57,0,118,119,56,56);

fn sign_letter(code: i32, q: vec2f, fp: vec2f) -> f32 {
  let left = band(q.x, 0.0, 0.21, fp.x);
  let right = band(q.x, 0.79, 1.0, fp.x);
  let across = band(q.x, 0.0, 1.0, fp.x);
  let high = band(q.y, 0.50, 1.0, fp.y);
  let low = band(q.y, 0.0, 0.50, fp.y);
  let left_bits = high * f32((code >> 5) & 1) + low * f32((code >> 4) & 1);
  let right_bits = high * f32((code >> 1) & 1) + low * f32((code >> 2) & 1);
  let crossbar = max(max(band(q.y, 0.86, 1.0, fp.y) * f32(code & 1),
    band(q.y, 0.43, 0.57, fp.y) * f32((code >> 6) & 1)), band(q.y, 0.0, 0.14, fp.y) * f32((code >> 3) & 1));
  return max(max(left_bits * left, right_bits * right), crossbar * across);
}

fn sign_row(p: vec2f, fp: vec2f, pitch: f32, height: f32, first: i32, count: i32) -> f32 {
  let idx = i32(floor(p.x / pitch));
  let dim = vec2f(height * 0.64, height);
  let q = (p - vec2f(f32(idx) * pitch, 0.0)) / dim;
  let letter = SIGN_WORDS[first + clamp(idx, 0, count - 1)];
  return sign_letter(letter, q, fp / dim) * select(0.0, 1.0, idx >= 0 && idx < count);
}

fn stained_rosette(p: vec2f, fp: vec2f, radius: f32, rose: bool) -> vec4f {
  let r = length(p);
  let pixel = max(fp.x, fp.y);
  let q = select(vec2f(p.x / 1.05 + 0.5, p.y / 1.60),
    vec2f(atan2(p.y, p.x) * (8.0 / PI), r / radius * 2.70 - 0.9), rose);
  let f = select(fp / vec2f(1.05, 1.60), vec2f(2.55 * pixel / max(r, 0.2), 2.70 * pixel / radius), rose);
  let spoke = centered_stripes(q.x, 0.15, f.x) * select(1.0, step(0.33 * radius, r), rose);
  let border = select(0.0, smoothstep(0.94 * radius - pixel, 0.94 * radius + pixel, r), rose);
  let stone = max(max(spoke, centered_stripes(q.y, 0.11, f.y)), border);
  let jewel = hash(floor(q) + vec2f(19.0, 7.0));
  let tint = select(select(vec3f(0.27, 0.35, 0.56), vec3f(0.60, 0.27, 0.25), jewel > 0.54),
    vec3f(0.57, 0.49, 0.24), jewel > 0.82);
  let lead = max(centered_stripes(q.x * 4.0, 0.091, f.x * 4.0), centered_stripes(q.y * 4.0, 0.09, f.y * 4.0));
  return vec4f(srgb(tint) * (1.0 - 0.48 * lead), 1.0 - stone);
}

fn ballpark(p: vec2f, fp: vec2f) -> vec3f {
  let pixel = max(fp.x, fp.y);
  let turf = srgb(vec3f(0.34, 0.45, 0.24));
  let dirt = srgb(vec3f(0.57, 0.38, 0.25));
  let r = length(p);
  let angle = abs(atan2(p.y, p.x));
  let diamond = abs(p.x - 19.4) + abs(p.y);
  let fair = step(angle, 0.80);
  let mound = length(p - vec2f(18.4, 0.0));
  let warning = 97.0 + 27.0 * pow(max(cos(2.0 * min(angle, 0.785)), 0.0), 2.0);
  let arc = (1.0 - smoothstep(28.9 - pixel, 28.9 + pixel, mound)) * step(18.0, diamond);
  let infield = max(arc * fair, max(1.0 - smoothstep(3.90 - pixel, 3.90 + pixel, r), 1.0 - smoothstep(2.70 - pixel, 2.70 + pixel, mound)));
  let track = band(r, warning - 4.6, warning + 1.5, pixel) * fair;
  let mow = stripes((p.x + p.y) / 9.0, 0.50, (fp.x + fp.y) / 9.0);
  let chalk = (1.0 - smoothstep(0.060, 0.060 + pixel, abs(abs(p.y) - p.x) * 0.7071)) * step(0.0, p.x) * step(r, warning);
  return mix(mix(turf * (0.92 + 0.10 * mow), dirt, max(infield, track)), vec3f(0.85), chalk * visible(0.12, pixel));
}

fn surface(v: V) -> Surface {
  let code = i32(round(v.code.x));
  let m = code % 64;
  let roof = (code & 64) != 0;
  let param = i32(floor(v.code.y + 0.0005));
  let variant = param % 4;
  let width = max(0.12, f32(param / 4) * 0.1);
  let p = v.uv;
  let uv_dx = dpdx(p);
  let uv_dy = dpdy(p);
  let rel_dx = dpdx(v.rel);
  let rel_dy = dpdy(v.rel);
  let fp = max(abs(uv_dx) + abs(uv_dy), vec2f(1e-4));
  let pixel = max(fp.x, fp.y);
  let n = normalize(v.normal);
  let night = F.sun_color.w;
  let x = p.x - width * 0.5;

  var base = MARBLE;
  var size = vec2f(1.71, 0.75);
  var solid_stone = true;
  switch m {
    case GUGGENHEIM: { base = select(WHITE, vec3f(0.80, 0.77, 0.68), variant == 3); solid_stone = variant == 3; }
    case CATHEDRAL, GOTHIC: { base = TUCKAHOE; size = vec2f(1.41, 0.61); }
    case HEARST_BASE: { base = vec3f(0.83, 0.79, 0.70); }
    case MET, STADIUM: { base = vec3f(0.84, 0.80, 0.71); }
    case CITIGROUP: { base = select(SILVER, vec3f(0.47, 0.40, 0.34), variant == 3); solid_stone = variant == 3; }
    case WHITE_STEEL: { base = WHITE; solid_stone = false; }
    default: { solid_stone = m == NYPL || m == UN_MARBLE; }
  }
  var rock = srgb(base) * (0.92 + 0.16 * noise(p * vec2f(0.31, 0.27)));
  var s = plain(rock, n, 0.78);
  s.open = select(mix(0.72, 0.98, smoothstep(0.0, 28.0, p.y)), 0.99, roof || m == RIDE || m == UNISPHERE);
  if (solid_stone) {
    let texture = scan_grad(M_STONE, p, uv_dx, uv_dy);
    let joint = city_joints(p, fp, size, 0.020);
    rock *= mix(vec3f(1), texture.tint, 0.46);
    s.color = city_masonry(rock, joint, 0.31);
    s.normal = city_scan_normal(n, rel_dx, rel_dy, uv_dx, uv_dy, texture.slope * 0.45);
    s.rough = max(0.61, texture.rough);
  }
  var ledge = 0.0;
  var exposure = 0.95;
  var flood = 0.0;
  var flood_color = vec3f(1.0, 0.83, 0.65);
  let blue_glass = srgb(vec3f(0.24, 0.32, 0.38));

  if (roof) {
    switch m {
      case SLATE: {
        let joints = city_joints(p, fp, vec2f(0.50, 0.32), 0.032);
        s.color = city_masonry(srgb(vec3f(0.34, 0.38, 0.41)), joints, 0.35) * (0.92 + 0.14 * noise(p * 0.67));
      }
      case SKYLIGHT: {
        let window = stripes(p.x / 7.0 - 0.15, 0.30, fp.x / 7.0) * stripes(p.y / 16.0 - 0.08, 0.84, fp.y / 16.0);
        let bars = centered_stripes(p.y / 2.0, 0.064, fp.y / 2.0);
        let pane = window * (1.0 - bars) * step(0.35, hash(floor(p / vec2f(21, 16)) + 5.3));
        s.color = srgb(vec3f(0.58, 0.57, 0.53));
        s = city_glass(s, blue_glass * 1.4, pane, 0.22);
        s.glow = CITY_WARM_WINDOW * (0.14 * pane * night);
        exposure = 1.0 - 0.6 * pane;
      }
      case PLAYFIELD: {
        if (variant == 0) {
          s.color = ballpark(p, fp);
          flood = 0.17;
        } else if (variant == 1) {
          let seats = stripes(p.x / 0.55, 0.73, fp.x / 0.55) * stripes(p.y / 0.85, 0.60, fp.y / 0.85);
          s.color = mix(srgb(vec3f(0.51, 0.50, 0.47)), srgb(NAVY), seats);
        } else if (variant == 2) {
          let r = length(p);
          let ripple = noise(p * 0.32 + vec2f(F.cam.w * 0.25, 0.0));
          let jets = band(r, 44.0, 46.0, pixel) * centered_stripes(atan2(p.y, p.x) * (24.0 / PI),
            0.39, pixel * 7.64 / max(r, 1.0));
          s.color = mix(srgb(vec3f(0.24, 0.45, 0.50)) * (0.85 + 0.24 * ripple), vec3f(0.77), jets);
          s.rough = mix(0.13, 0.79, jets);
          s.glow = vec3f(0.20, 0.43, 0.66) * ((0.04 + 0.23 * jets) * night);
          exposure = 0.0;
        } else {
          s.color = srgb(mix(vec3f(0.31, 0.36, 0.19), vec3f(0.54, 0.49, 0.29), noise(p * 0.17)));
        }
      }
      case VESSEL: {
        s.color = srgb(COPPER_CLAD) * (0.88 + 0.19 * noise(p * 2.0));
        s.rough = 0.35;
        s.metal = 0.57;
      }
      case UNISPHERE: { s.color = srgb(SILVER); s.metal = 0.84; s.rough = 0.33; }
      default: {
        let slabs = max(centered_stripes(p.x / 1.2, 0.028, fp.x / 1.2), centered_stripes(p.y / 1.2, 0.028, fp.y / 1.2));
        s.color = rock * (1.0 - 0.25 * slabs);
      }
    }
  } else {
    var opening = vec3f(0.0); // half width, sill, spring
    var opening_x = x;
    var opening_y = p.y;
    var crown = vec2f(0.0);
    var pointed = false;
    var glazed = true;
    var bronze_door = 0.0;
    switch m {
      case CATHEDRAL, GOTHIC: {
        flood = 0.48;
        s.color *= mix(0.72, 1.0, smoothstep(0.0, 9.0, p.y));
        pointed = true;
        let stains = noise(p * vec2f(0.62, 0.17));
        s.color *= mix(0.86, 1.07, stains);
        if (m == GOTHIC) {
          if (variant == 1) {
            let crockets = stripes(p.y / 0.70, 0.28, fp.y / 0.70);
            s.color *= 1.0 - 0.29 * crockets * visible(0.70, pixel);
          } else if (variant == 2) {
            let rose = width > 12.0;
            let panes = stained_rosette(vec2f(x, p.y - select(0.0, 26.0, rose)), fp, 3.95, rose);
            s = city_glass(s, panes.rgb * 0.35, panes.a, 0.23);
            s.glow = (panes.rgb * 0.92 + vec3f(0.045, 0.026, 0.010)) * (panes.a * night);
          } else if (variant == 3) {
            let h = select(3.8, 5.0, width > 12.0);
            bronze_door = band(abs(x), -1.0, select(1.15, 1.70, width > 12.0), fp.x) * band(p.y, -1.0, h, fp.y);
            opening_x = modulo(x, 1.40) - 0.70;
            opening = vec3f(0.40, h + 0.90, h + 2.30);
            glazed = false;
          }
        } else if (variant <= 1) {
          let bay = width / max(1.0, round(width / 7.2));
          opening_x = modulo(p.x, bay) - 0.5 * bay;
          let buttress = band(abs(opening_x), 0.5 * bay - 0.70, 0.5 * bay + 0.1, fp.x);
          let shadow = band(abs(opening_x), 0.5 * bay - 0.95, 0.5 * bay - 0.70, fp.x);
          s.color = mix(s.color * (1.0 - 0.21 * shadow), rock * 1.09, buttress);
          opening = select(vec3f(min(1.3, bay * 0.20), 5.5, 13.0), vec3f(min(1.8, bay * 0.275), 23.5, 28.6), variant == 1);
          if (variant == 1) {
            let triforium = band(p.y, 20.9, 22.6, fp.y) * stripes(p.x / 0.90, 0.51, fp.x / 0.90) * (1.0 - buttress);
            s.color *= 1.0 - 0.44 * triforium;
          }
        } else if (variant == 2) {
          let q = vec2f(x, p.y - 40.2);
          let r = length(q);
          let foil = min(min(abs(r - 2.9), abs(length(q - vec2f(0.0, 1.10)) - 1.0)),
            min(abs(length(q - vec2f(0.95, -0.55)) - 1.0), abs(length(q - vec2f(-0.95, -0.55)) - 1.0)));
          s.color *= 1.0 - 0.31 * band(foil, -1.0, 0.17, pixel) * step(r, 3.1);
        } else if (p.y < 41.6) {
          let seam = stripes((p.y - 1.0) / 10.2, 0.031, fp.y / 10.2);
          s.color *= 1.0 - 0.25 * seam;
          ledge = stripes((p.y - 1.0) / 10.2 - 0.028, 0.019, fp.y / 10.2);
          opening_x = modulo(x + 3.10, 1.55) - 0.775;
          opening = vec3f(0.425 * step(abs(x), 3.1), 31.0, 37.6);
        } else if (p.y < 59.0) {
          let bay = max(width / 8.0, 0.12);
          opening_x = abs(modulo(p.x, bay) - 0.5 * bay) - 0.75;
          opening = vec3f(0.475, 44.5, 53.0);
          glazed = false;
        } else {
          opening_x = modulo(p.x, 1.2) - 0.60;
          opening_y = modulo(p.y - 59.0, 3.3);
          opening = vec3f(0.25, 0.55, 2.20);
          glazed = false;
          s.color *= 1.0 - 0.22 * stripes((p.y - 59.0) / 3.3, 0.082, fp.y / 3.3);
        }
      }
      case NYPL, MET, HEARST_BASE, STADIUM: {
        let span = select(select(6.6, 6.0, m == MET), select(3.6, 8.0, m == STADIUM), m == HEARST_BASE || m == STADIUM);
        let bay = width / max(1.0, round(width / span));
        opening_x = modulo(p.x, bay) - 0.5 * bay;
        flood = 0.35;
        if (m == NYPL && variant == 0) {
          let rustication = stripes(p.y / 0.75, 0.058, fp.y / 0.75) * band(p.y, 1.1, 7.5, fp.y);
          s.color *= 1.0 - 0.30 * rustication;
          opening = vec3f(1.25, 8.2, 14.2);
          crown = vec2f(20.3, 22.4);
          let panes = max(band(abs(opening_x), -1.0, 0.8, fp.x) * band(p.y, 16.6, 19.4, fp.y),
            band(abs(opening_x), -1.0, 0.7, fp.x) * band(p.y, 2.4, 5.6, fp.y));
          s = city_glass(s, blue_glass * 0.63, panes, 0.25);
        } else if (m == NYPL && variant == 1) {
          opening_x = x - clamp(round(x / 9.3), -1.0, 1.0) * 9.3;
          opening = vec3f(2.30, 1.80, 9.60);
          crown = vec2f(13.9, 16.0);
        } else if (m == MET && variant == 1) {
          opening_x = x - clamp(round(x / 17.0), -1.0, 1.0) * 17.0;
          opening = vec3f(3.70, 5.8, 15.8);
          crown = vec2f(22.60, 25.40);
          s.color = mix(s.color, rock * 1.14, band(abs(opening_x), 3.7, 4.6, fp.x) * band(p.y, 5.8, 20.1, fp.y));
        } else if (m == MET && variant == 0) {
          crown = vec2f(21.0, 23.0);
          let panes = max(band(abs(opening_x), -1.0, 1.10, fp.x) * band(p.y, 9.0, 17.5, fp.y),
            band(abs(opening_x), -1.0, 0.8, fp.x) * band(p.y, 3.0, 5.6, fp.y));
          s.color *= 1.0 - 0.23 * stripes(p.y / 0.80, 0.062, fp.y / 0.80) * step(p.y, 7.0);
          s = city_glass(s, blue_glass * 0.68, panes, 0.23);
        } else if (m == HEARST_BASE && variant == 1) {
          let panes = 1.0 - centered_stripes(p.x / 3.0, 0.10, fp.x / 3.0);
          s = city_glass(s, blue_glass, panes, 0.25);
          s.glow = CITY_WARM_WINDOW * (0.23 * panes * night);
        } else if (m == HEARST_BASE && width >= 3.5) {
          opening = vec3f(1.10, -1.0, 3.2);
          crown = vec2f(19.0, 21.0);
          let windows = band(abs(opening_x), -1.0, 0.76, fp.x) * stripes((p.y - 5.0) / 3.4 - 0.20, 0.65, fp.y / 3.4)
            * band(p.y, 5.0, 18.6, fp.y);
          s = city_glass(s, blue_glass * 0.65, windows, 0.25);
          s.glow = CITY_WARM_WINDOW * (0.12 * windows * night);
        } else if (m == STADIUM && variant <= 1) {
          opening = vec3f(min(2.30, bay * 0.30), 2.0, 13.0);
          if (variant == 1) {
            let sign = sign_row(vec2f(x + 7.0 * 1.95, p.y - 19.0), fp, 1.95, 2.40, 0, 14);
            let gold = srgb(vec3f(0.94, 0.72, 0.30));
            s.color = mix(s.color, gold, sign);
            s.metal = 0.75 * sign;
          }
        } else if (m == STADIUM && variant == 2) {
          s.color = mix(vec3f(0.22), srgb(NAVY), stripes(p.y / 0.85, 0.55, fp.y / 0.85));
        } else if (m == STADIUM) {
          let shows = step(5.0, width) * band(p.x, 0.8, width - 0.8, fp.x) * band(p.y, 0.8, 17.2, fp.y);
          let h = floor(F.cam.w / 6.0) * 0.58 + fract(p.x / width) * 0.28;
          let picture = 0.37 + 0.28 * cos(2.0 * PI * (h + vec3f(0, 0.33, 0.67)));
          s.color = mix(vec3f(0.023), picture, shows);
          s.glow = picture * (shows * (0.32 + 0.63 * night));
        } else {
          let flutes = stripes(p.x / 0.32, 0.35, fp.x / 0.32) * step(width, 8.0);
          s.color *= 1.0 - 0.13 * flutes * visible(0.32, pixel);
        }
      }
      case UN_GLASS, CITIGROUP, HEARST, NYT, MIDTOWN: {
        var cell_size = vec2f(1.50, 4.05);
        var tint = vec3f(0.29, 0.38, 0.42);
        var frame = SILVER;
        var bar = 0.076;
        var spandrel = 0.21;
        if (m == UN_GLASS) {
          cell_size = vec2f(1.22, 3.84);
          tint = vec3f(0.30, 0.47, 0.46);
          spandrel = 0.28;
        } else if (m == CITIGROUP) {
          cell_size = vec2f(1.50, 3.75);
          tint = vec3f(0.38, 0.47, 0.55);
          spandrel = 0.49;
        } else if (m == HEARST) {
          cell_size = vec2f(1.50, 4.10);
          tint = vec3f(0.31, 0.41, 0.51);
          spandrel = 0.095;
        } else if (m == MIDTOWN) {
          cell_size = vec2f(1.40, 3.90);
          tint = vec3f(0.29, 0.24, 0.17);
          frame = vec3f(0.34, 0.28, 0.20);
          if (variant == 1) {
            cell_size = vec2f(1.50, 3.75);
            tint = vec3f(0.20, 0.40, 0.37);
            frame = SILVER;
            spandrel = 0.38;
          } else if (variant == 2) {
            cell_size = vec2f(2.80, 3.90);
            tint = vec3f(0.26, 0.29, 0.31);
            frame = MARBLE;
            bar = 0.24;
          }
        }
        let q = p / cell_size;
        let cell = floor(q);
        let mullion = centered_stripes(q.x, bar, fp.x / cell_size.x);
        let slab = stripes(q.y - select(0.0, 0.89, m == CITIGROUP), spandrel, fp.y / cell_size.y);
        var blocking = max(mullion, slab);
        var member = 0.0;
        if (m == HEARST && variant == 0) {
          let module_w = width / max(1.0, round(width / 12.5));
          let t = (p.y - 34.0) / 16.4;
          let rel = p.x / module_w + select(0.5, 0.0, modulo(round(width / module_w), 2.0) == 0.0);
          let aa = fp.x / module_w + 0.5 * fp.y / 16.4;
          let diag = max(centered_stripes(rel - 0.5 * t, 1.10 / module_w, aa), centered_stripes(rel + 0.5 * t, 1.10 / module_w, aa));
          member = max(diag, centered_stripes(t, 0.055, fp.y / 16.4)) * step(33.5, p.y);
        } else if (m == NYT && variant == 0) {
          member = stripes(p.y / 0.45, 0.28, fp.y / 0.45) * 0.88;
        } else if (m == UN_GLASS) {
          member = max(max(band(p.y, 19.2, 23.0, fp.y), band(p.y, 57.6, 61.4, fp.y)),
            max(band(p.y, 103.7, 107.5, fp.y), step(146.4, p.y)));
        } else if (m == MIDTOWN && variant == 2) {
          member = max(band(p.y, 110.0, 118.0, fp.y), step(227.0, p.y));
        }
        blocking = max(blocking, member);
        s.color = srgb(frame) * (0.69 + 0.25 * max(member, mullion));
        s.metal = 0.36;
        s.rough = 0.42;
        let pane = 1.0 - blocking;
        s = city_glass(s, srgb(tint) * (0.9 + 0.18 * hash(cell + f32(m))), pane, 0.16);
        s.glow = city_window_light(cell, f32(m), pane, pixel) * night;
        if (m == CITIGROUP && variant == 1) {
          let louvers = stripes(p.y / 0.80, 0.35, fp.y / 0.80);
          s = plain(srgb(SILVER) * (1.0 - 0.23 * louvers), n, 0.41);
          s.metal = 0.57;
          flood = 0.54;
        } else if (m == CITIGROUP && variant == 3) {
          s = plain(city_masonry(rock, city_joints(p, fp, vec2f(1.60, 0.88), 0.023), 0.34), n, 0.72);
        }
      }
      case GUGGENHEIM, UN_MARBLE, SKYLIGHT: {
        var pane = 0.0;
        if (m == GUGGENHEIM) {
          if (variant == 0) {
            pane = stripes((p.y - 1.85) / 5.10, 0.22, fp.y / 5.10) * step(4.4, p.y) * step(60.0, width);
            flood = 0.24;
          } else if (variant == 1) {
            pane = 1.0 - centered_stripes(p.x / 1.60, 0.062, fp.x / 1.60);
          } else if (variant == 2) {
            pane = stripes(p.y / 4.2 - 0.45, 0.35, fp.y / 4.2) * (1.0 - centered_stripes(p.x / 1.5, 0.077, fp.x / 1.5));
          } else {
            pane = centered_stripes(p.x / 1.55 - 0.5, 0.74, fp.x / 1.55) * stripes(p.y / 3.9 - 0.13, 0.74, fp.y / 3.9);
          }
        } else if (m == UN_MARBLE) {
          if (variant == 1) {
            pane = (1.0 - stripes(p.x / 4.5, 0.31, fp.x / 4.5)) * (1.0 - centered_stripes(p.y / 1.6, 0.062, fp.y / 1.6));
          } else if (variant == 2) {
            pane = stripes(p.y / 4.6 - 0.35, 0.55, fp.y / 4.6) * (1.0 - centered_stripes(p.x / 1.8, 0.065, fp.x / 1.8));
          }
          flood = 0.19;
        } else {
          pane = 1.0 - max(centered_stripes(p.x / 1.8, 0.076, fp.x / 1.8), centered_stripes(p.y / 2.2, 0.062, fp.y / 2.2));
          exposure = 0.55;
        }
        s = city_glass(s, blue_glass * select(1.0, 1.88, m == UN_MARBLE && variant == 1), pane, 0.22);
        s.glow = CITY_WARM_WINDOW * (0.22 * pane * night);
      }
      case VESSEL: {
        let level = p.y / 2.90;
        let aa = fp.x + 0.5 * fp.y / 2.9;
        let flights = max(centered_stripes(p.x + 0.5 * level, 0.32, aa), centered_stripes(p.x - 0.5 * level, 0.32, aa));
        let copper = srgb(COPPER_CLAD) * (0.90 + 0.18 * noise(p * vec2f(4, 1)));
        let steps = stripes(p.y / 0.18, 0.37, fp.y / 0.18) * visible(0.18, pixel);
        s.color = copper * mix(0.32, 1.0 - 0.22 * steps, flights);
        s.metal = 0.58 * flights;
        s.rough = mix(0.74, 0.32, flights);
        flood = 0.21;
      }
      case WHITE_STEEL: {
        s.rough = 0.39;
        s.metal = 0.24;
        if (variant == 1) {
          let span = 2.4;
          let ax = abs(modulo(p.x, span) - 0.5 * span);
          let arch = band(length(vec2f(ax - 1.2, p.y - 0.70)), 1.0, 1.2, pixel);
          let lattice = max(arch, max(centered_stripes(p.x / span, 0.1, fp.x / span), band(p.y, 1.7, 10.0, fp.y)));
          s.color *= mix(0.12, 1.0, lattice);
        }
        flood = 0.23;
      }
      case UNISPHERE: {
        s.color = srgb(SILVER);
        s.metal = 0.86;
        s.rough = 0.30;
        if (variant == 1) {
          let col = clamp(i32(floor((p.x + 180.0) / 7.5)), 0, 47);
          let row = clamp(i32(floor((90.0 - p.y) / 7.5)), 0, 23);
          let land = f32((LAND[row * 2 + col / 32] >> u32(col % 32)) & 1u);
          let grid = max(centered_stripes(p.x / 20.0, 0.04, fp.x / 20.0), centered_stripes(p.y / 20.0, 0.045, fp.y / 20.0));
          s.color *= mix(0.11, 1.0, max(land, grid));
        }
        flood = 0.20;
        flood_color = vec3f(0.83, 0.93, 1.0);
      }
      case RIDE: {
        let paint = array(WHITE, vec3f(0.23, 0.40, 0.63), vec3f(0.66, 0.16, 0.13));
        exposure = 0.44;
        s.metal = 0.16;
        s.rough = 0.42;
        if (variant == 3) {
          let kind = floor(p.x / 10.0);
          let u = p.x - kind * 10.0;
          if (kind > 2.5) {
            let sign = sign_row(vec2f(u - 6.0 + 6.0 * 0.95, p.y - 0.4), fp, 0.95, 1.20, 14, 12);
            let gold = vec3f(1.0, 0.50, 0.10);
            s.color = mix(vec3f(0.021), gold, sign);
            s.glow = gold * (sign * (0.34 + 1.20 * night));
          } else {
            s.color = srgb(paint[clamp(i32(kind), 0, 2)]);
            let pane = city_box(vec2f(u, p.y), vec2f(0.25, 1.0), vec2f(1.95, 1.90), fp);
            s = city_glass(s, blue_glass * 0.65, pane, 0.22);
            s.glow = CITY_WARM_WINDOW * (0.20 * pane * night);
          }
        } else {
          s.color = srgb(paint[variant]) * (0.93 + 0.10 * noise(p * 2.0));
          let lamps = select(centered_stripes(p.y / 0.90, 0.30, fp.y / 0.90), 1.0, variant == 2);
          let hue = select(floor(p.y / 0.90) * 0.37 + floor(F.cam.w * 2.0) * 0.25,
            v.world.y * 0.02 - F.cam.w * 0.12, variant == 2);
          let led = 0.5 + 0.5 * cos(2.0 * PI * (hue + vec3f(0, 0.33, 0.67)));
          s.glow = srgb(led) * (0.80 * lamps * select(1.0, 0.0, variant == 1) * night);
        }
      }
      case MARQUEE: {
        exposure = 0.38;
        s.rough = 0.38;
        if (variant == 0) {
          let up = p.y - 4.4;
          let edge = 1.0 - band(up, 0.40, 2.60, fp.y);
          let bulbs = centered_stripes(p.x / 0.50, 0.45, fp.x / 0.50) * step(0.45, fract(p.x / 1.5 - F.cam.w * 1.5)) * edge;
          let sign = sign_row(vec2f(modulo(p.x, 27.0) - 2.50, up - 0.85), fp, 1.05, 1.30, 26, 21);
          s.color = mix(mix(vec3f(0.020), srgb(vec3f(0.62, 0.10, 0.09)), edge), vec3f(0.90), sign);
          s.glow = vec3f(1.0, 0.73, 0.42) * (bulbs * (0.19 + 1.12 * night)) + vec3f(1.0) * (sign * (0.37 + 1.24 * night));
        } else {
          let rim = 1.0 - band(p.x, 0.20, width - 0.20, fp.x) * band(p.y, 0.20, 17.80, fp.y);
          let row = i32(floor((18.0 - p.y) / 1.80));
          let dim = vec2f(1.02, 1.60);
          let q = (p - vec2f(1.70, 16.3 - f32(row) * 1.80)) / dim;
          let sign = sign_letter(SIGN_WORDS[26 + clamp(row, 0, 9)], q, fp / dim) * step(3.0, width);
          let red = vec3f(0.96, 0.035, 0.025);
          s.color = mix(mix(vec3f(0.032, 0.015, 0.013), srgb(vec3f(0.75, 0.57, 0.26)), rim), red, sign);
          s.glow = vec3f(0.9, 0.62, 0.26) * (0.39 * rim * night) + red * (sign * (0.42 + 1.42 * night));
        }
      }
      case SLATE: {
        s.color = city_masonry(srgb(vec3f(0.34, 0.38, 0.41)), city_joints(p, fp, vec2f(0.5, 0.32), 0.035), 0.33);
      }
      default: {}
    }

    if (bronze_door > 0.0) {
      let panels = max(centered_stripes(x / 0.85, 0.075, fp.x / 0.85), centered_stripes(p.y / 0.93, 0.082, fp.y / 0.93));
      let patina = noise(p * vec2f(3.1, 0.67));
      let bronze = srgb(mix(BRONZE, vec3f(0.23, 0.31, 0.23), smoothstep(0.53, 0.90, patina)));
      s.color = mix(s.color, bronze * (1.0 - 0.38 * panels), bronze_door);
      s.rough = mix(s.rough, 0.49, bronze_door);
      s.metal = 0.63 * bronze_door;
    }
    if (opening.x > 0.0) {
      let q = vec2f(opening_x, opening_y);
      let d = city_arch(q, opening.x, opening.y, opening.z, select(2, 1, pointed));
      let hole = smoothstep(-0.60 * pixel, 0.60 * pixel, d);
      let bevel = max(0.0, smoothstep(-pixel, pixel, d + 0.22) - hole);
      let recess = (1.0 - smoothstep(0.01, 0.27, d)) * hole;
      s.color *= 1.0 - 0.35 * band(d, -0.38, -0.21, pixel);
      s.color = mix(s.color, rock * 1.11, bevel);
      if (glazed) {
        var mullion = max(centered_stripes(q.x / 1.20, 0.075, fp.x / 1.20), centered_stripes(q.y / 1.60, 0.070, fp.y / 1.60));
        var tint = blue_glass * 0.64;
        var lamp = CITY_WARM_WINDOW * 0.22;
        if (pointed) {
          let glass = stained_rosette(q, fp, 3.95, false);
          tint = glass.rgb * 0.35;
          mullion = 1.0 - glass.a;
          lamp = glass.rgb * 0.70 + vec3f(0.035, 0.019, 0.008);
        }
        let pane = hole * (1.0 - mullion);
        s.color = mix(s.color, rock * 0.52, hole * mullion);
        s = city_glass(s, tint, pane, 0.22);
        s.glow += lamp * (pane * night);
      } else {
        s.color = mix(s.color, rock * 0.22, hole);
      }
      s.color *= 1.0 - 0.46 * recess;
      ledge = max(ledge, band(p.y, opening.y - 0.065, opening.y + 0.12, fp.y)
        * band(abs(opening_x), -1.0, opening.x + 0.15, fp.x) * step(1.0, opening.y));
    }
    if (crown.y > crown.x) {
      let dentil = stripes(p.x / 0.43, 0.51, fp.x / 0.43) * band(p.y, crown.x + 0.10, crown.x + 0.58, fp.y);
      s.color = mix(s.color, rock * (1.10 - 0.44 * dentil), band(p.y, crown.x, crown.y, fp.y));
      ledge = max(ledge, band(p.y, crown.y - 0.20, crown.y, fp.y));
    }
  }
  if (s.kind == K_GLASS) { s.normal = n; }
  s = city_snow(s, v, exposure, ledge);
  s.glow += s.color * flood_color * (flood * night);
  return s;
}
