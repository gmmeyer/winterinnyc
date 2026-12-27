// The Eagle and the Cock: masonry, storefronts, iron fire escapes and neon.
// code.x: part + 64 * roof. code.y: variant + 4 * wall width in dm.
fn keep(v: V) -> bool {
  let fp = max(fwidth(v.uv), vec2f(1e-4));
  let part = i32(round(v.code.x)) % 64;
  let variant = i32(floor(v.code.y + 0.0005)) % 4;
  if (part != 2 || variant != 3) { return true; }
  let p = v.uv;
  let bars = centered_stripes(p.x / 0.125, 0.19, fp.x / 0.125);
  let rails = max(band(p.y, -1.0, 0.055, fp.y), band(p.y, 0.82, 10.0, fp.y));
  return max(rails, bars) >= 0.43;
}

fn place_line(p: vec2f, a: vec2f, b: vec2f) -> f32 {
  let q = p - a;
  let d = b - a;
  return length(q - d * sat(dot(q, d) / dot(d, d)));
}

fn door_mark(p: vec2f, aa: f32) -> vec2f {
  var d = place_line(p, vec2f(0.24, 0.57), vec2f(0.24, 0.91));
  d = min(d, place_line(p, vec2f(0.13, 0.91), vec2f(0.35, 0.91)));
  d = min(d, place_line(p, vec2f(0.13, 0.57), vec2f(0.35, 0.57)));
  d = min(d, place_line(p, vec2f(0.17, 0.13), vec2f(0.17, 0.46)));
  d = min(d, place_line(p, vec2f(0.17, 0.46), vec2f(0.44, 0.13)));
  d = min(d, place_line(p, vec2f(0.44, 0.13), vec2f(0.44, 0.46)));
  d = min(d, place_line(p, vec2f(0.56, 0.46), vec2f(0.72, 0.30)));
  d = min(d, place_line(p, vec2f(0.87, 0.46), vec2f(0.72, 0.30)));
  d = min(d, place_line(p, vec2f(0.72, 0.13), vec2f(0.72, 0.30)));
  let q = vec2f(abs(p.x - 0.67), p.y - 0.57);
  let round_lobe = length(q - vec2f(0.105, 0.216)) - 0.124;
  let taper = max(max(q.x - q.y, -q.y), q.y - 0.228);
  let heart = 1.0 - smoothstep(-aa, aa, min(round_lobe, taper));
  return vec2f(1.0 - smoothstep(0.047 - aa, 0.047 + aa, d), heart);
}

fn surface(v: V) -> Surface {
  let code = i32(round(v.code.x));
  let part = code % 64;
  let roof = ((code / 64) & 1) != 0;
  let param = i32(floor(v.code.y + 0.0005));
  let variant = param % 4;
  let width = max(0.1, f32(param / 4) * 0.1);
  let p = v.uv;
  let fp = max(fwidth(p), vec2f(1e-4));
  let pixel = max(fp.x, fp.y);
  let n = normalize(v.normal);
  let brown = srgb(vec3f(0.34, 0.23, 0.16));
  let iron = vec3f(0.025, 0.023, 0.023);
  let glass = srgb(vec3f(0.16, 0.19, 0.23));
  let stone = srgb(vec3f(0.61, 0.60, 0.56));
  let bar_light = vec3f(1.0, 0.28, 0.21) * F.sun_color.w;
  var ledge = 0.0;
  var s = plain(stone, n, 0.71);
  s.open = mix(0.72, 0.95, smoothstep(0.0, 15.0, p.y));
  if (part == 3) {
    s.color = vec3f(0.78, 0.021, 0.032);
    s.glow = s.color * (0.8 + 1.85 * F.sun_color.w);
    s.rough = 0.26;
  } else if (part == 2 && variant == 3) {
    s.color = iron;
    s.rough = 0.44;
    s.metal = 0.23;
  } else if (roof) {
    s.color = stone * (0.83 + 0.25 * noise(p * 0.65) - 0.16 * centered_stripes(p.x, 0.028, fp.x));
    if (part == 2 && variant <= 1) { s.color = select(iron, brown, variant == 1); }
  } else if (part == 0) {
    let joints = city_joints(p, fp, vec2f(0.20, 0.076), 0.010);
    let brick = srgb(vec3f(0.56, 0.29, 0.23)) * (0.9 + 0.23 * joints.y) * (0.90 + 0.18 * noise(p * vec2f(0.65, 1.5)));
    s.color = mix(brick, srgb(vec3f(0.62, 0.57, 0.51)), joints.x * 0.76);
    if (variant >= 2) {
      let peel = smoothstep(0.79, 0.91, noise(p * vec2f(1.1, 0.8)) + 0.20 * noise(p * 5.0));
      let paint = srgb(vec3f(0.82, 0.79, 0.73)) * (0.90 + 0.15 * noise(p * 2.0) - 0.17 * joints.x);
      s.color = mix(paint, s.color, peel);
    }
    s.color *= mix(0.77, 1.0, smoothstep(0.0, 3.2, p.y));
    if (variant == 0) {
      let x = abs(modulo(p.x - 1.24 * width / 7.4 + width * 0.156, width * 0.313) - width * 0.156);
      let frame = band(x, -1.0, 0.42, fp.x) * band(p.y, 4.24, 6.14, fp.y);
      let pane = band(x, -1.0, 0.35, fp.x) * band(p.y, 4.32, 6.06, fp.y) * (1.0 - band(p.y, 5.17, 5.24, fp.y));
      let belt = max(max(band(p.y, 4.00, 4.18, fp.y), band(p.y, 5.28, 5.37, fp.y)),
        max(band(p.y, 6.14, 6.24, fp.y), band(p.y, 7.93, 8.10, fp.y)));
      let corbel = max(band(p.y, 4.18, 4.33, fp.y), band(p.y, 6.52, 6.72, fp.y)) * stripes(p.x / 0.22, 0.45, fp.x / 0.22);
      s.color = mix(s.color * (1.0 - 0.40 * corbel), stone, belt);
      s.color = mix(s.color, iron, frame);
      s = city_glass(s, glass, pane, 0.24);
      s.glow = bar_light * (0.18 * pane);
      ledge = max(band(p.y, 4.10, 4.20, fp.y), max(band(p.y, 6.18, 6.26, fp.y), band(p.y, 8.0, 8.12, fp.y)));
    } else if (variant == 2) {
      let q = vec2f(p.x / (width / 7.3), p.y - 4.0);
      let x = modulo(q.x - 0.05, 2.40) - 1.20;
      let z = modulo(q.y, 3.30);
      let upstairs = step(0.0, q.y);
      let frame = city_box(vec2f(x, z), vec2f(-0.47, 0.85), vec2f(0.47, 2.65), fp) * upstairs;
      let pane = city_box(vec2f(x, z), vec2f(-0.40, 0.91), vec2f(0.40, 2.59), fp)
        * (1.0 - band(z, 1.72, 1.80, fp.y)) * upstairs;
      let trim = band(abs(x), -1.0, 0.61, fp.x) * max(band(z, 2.65, 2.94, fp.y), band(z, 0.74, 0.85, fp.y));
      s.color = mix(s.color, brown * (1.0 - 0.4 * band(z, 2.65, 2.72, fp.y)), trim * upstairs);
      s.color = mix(s.color, brown * 0.75, frame);
      s = city_glass(s, glass, pane, 0.23);
      s.color = mix(brown, s.color, upstairs);
      s.glow = city_window_light(floor(vec2f(q.x / 2.4, q.y / 3.3)), 18.0, pane, pixel) * F.sun_color.w;
      ledge = band(abs(x), -1.0, 0.59, fp.x) * upstairs * max(band(z, 2.89, 2.98, fp.y), band(z, 0.78, 0.85, fp.y));
    }
  } else if (part == 1) {
    s.color = iron;
    if (variant == 0) {
      let slats = stripes(p.y / 0.075, 0.52, fp.y / 0.075);
      s.color = srgb(vec3f(0.49, 0.50, 0.49)) * (0.68 + 0.24 * slats + 0.15 * noise(p * vec2f(0.8, 3.0)));
      s.rough = 0.47;
      s.metal = 0.38;
    } else if (variant == 2) {
      let cell_h = 3.2 / clamp(round(3.2 / width), 1.0, 2.0);
      let side = min(width, cell_h) * 0.92;
      let q = (vec2f(p.x, modulo(p.y, cell_h)) - 0.5 * (vec2f(width, cell_h) - side)) / side;
      let mark = door_mark(q, pixel / side * 0.5);
      s.color = mix(mix(iron, srgb(vec3f(0.92, 0.89, 0.84)), mark.x), srgb(vec3f(0.80, 0.07, 0.09)), mark.y);
    } else {
      let w = width * 0.5;
      let pane = select(city_box(vec2f(modulo(p.x, w), p.y), vec2f(0.13, 1.3), vec2f(w - 0.13, 2.9), fp)
        * step(1.2, width), 1.0, variant == 3);
      s = city_glass(s, glass, pane, 0.18);
      let notice = city_box(p, vec2f(0.16, 1.55), vec2f(0.38, 1.94), fp) * pane;
      s.color = mix(s.color, srgb(vec3f(0.85, 0.82, 0.74)), notice);
      s.glow = bar_light * (0.08 * pane * (1.0 - notice));
    }
  } else if (part == 2) {
    s.color = select(select(iron, brown, variant == 1), stone, variant == 2);
    s.color *= 0.87 + 0.25 * noise(p * 2.2);
  } else {
    let weave = max(stripes(p.x / 0.05, 0.48, fp.x / 0.05), stripes(p.y / 0.05, 0.48, fp.y / 0.05));
    s.color = iron * mix(1.29, 0.77, weave);
  }
  return city_snow(s, v, 0.87, ledge);
}
