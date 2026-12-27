// Meter-based patterns shared by the city's specialized materials.
fn city_box(p: vec2f, lo: vec2f, hi: vec2f, fp: vec2f) -> f32 {
  return band(p.x, lo.x, hi.x, fp.x) * band(p.y, lo.y, hi.y, fp.y);
}

fn city_joints(p: vec2f, fp: vec2f, size: vec2f, gap: f32) -> vec2f {
  let q = p / size;
  let row = floor(q.y);
  let x = q.x + 0.5 * modulo(row, 2.0);
  let joint = max(stripes(q.y, gap / size.y, fp.y / size.y), centered_stripes(x, gap / size.x, fp.x / size.x));
  return vec2f(joint, hash(vec2f(floor(x + 0.5), row)) - 0.5);
}

fn city_masonry(color: vec3f, joint: vec2f, contrast: f32) -> vec3f {
  return color * (1.0 + joint.y * 0.19) * (1.0 - joint.x * contrast);
}

// A scan's slopes run across and up its UV plane. Derive that plane even
// for slanted walls and roofs, and fall back to the mesh normal at UV poles.
fn city_scan_normal(n: vec3f, rel_dx: vec3f, rel_dy: vec3f, uv_dx: vec2f, uv_dy: vec2f, slope: vec2f) -> vec3f {
  let a = cross(rel_dy, n);
  let b = cross(n, rel_dx);
  let tangent = a * uv_dx.x + b * uv_dy.x;
  let bitangent = a * uv_dx.y + b * uv_dy.y;
  let scale = inverseSqrt(max(max(dot(tangent, tangent), dot(bitangent, bitangent)), 1e-20));
  return normalize(n + (tangent * slope.x + bitangent * slope.y) * scale);
}

// Positive inside the opening. half_width measures to the jamb.
fn city_arch(p: vec2f, half_width: f32, sill: f32, spring: f32, shape: i32) -> f32 {
  let x = abs(p.x);
  let above = max(p.y - spring, 0.0);
  var head = half_width - length(vec2f(x, above));
  if (shape == 1) { head = 2.0 * half_width - length(vec2f(x + half_width, above)); }
  if (shape == 3) { head = min(half_width - x, spring - p.y); }
  return min(head, p.y - sill);
}

fn city_snow(base: Surface, v: V, exposure: f32, ledge: f32) -> Surface {
  var s = base;
  let n = normalize(v.normal);
  let cap = snow_amount(n, v.world, exposure);
  let rim = ledge * smoothstep(0.10, 0.68, F.weather.x * exposure)
    * mix(0.50, 0.95, noise(v.world.xz * 9.0 + v.world.y));
  let snow = max(cap, rim);
  s.color = mix(s.color, snow_color(v.world), snow);
  s.rough = mix(s.rough, 0.83, snow);
  s.metal *= 1.0 - snow;
  s.glow *= 1.0 - snow;
  s.normal = normalize(mix(mix(s.normal, n, snow), vec3f(0, 1, 0), 0.58 * rim));
  if (snow > 0.5) { s.kind = K_SNOW; }
  return s;
}

fn city_glass(base: Surface, color: vec3f, pane: f32, rough: f32) -> Surface {
  var s = base;
  s.color = mix(s.color, color, pane);
  s.rough = mix(s.rough, rough, pane);
  s.metal *= 1.0 - pane;
  if (pane > 0.5) { s.kind = K_GLASS; }
  return s;
}

const CITY_WARM_WINDOW = vec3f(1.0, 0.62, 0.30);
const CITY_COOL_WINDOW = vec3f(0.61, 0.76, 1.0);

fn city_window_light(cell0: vec2f, seed: f32, pane: f32, pixel: f32) -> vec3f {
  // (From a tower's top a pixel holds several, lit or dark together.)
  let cell = select(cell0, floor(cell0 / exp2(max(ceil(log2(pixel / 1.6)), 0.0))), F.room.w > 0.0);
  let chance = hash(cell + vec2f(seed, seed * 0.73));
  let hour = F.sky_sun.w;
  let working = smoothstep(5.0, 7.5, hour) * (1.0 - smoothstep(19.0, 23.0, hour));
  let lit = mix(0.07 + 0.45 * working, step(0.93 - 0.45 * working, chance), max(visible(1.4, pixel), F.room.w));
  return mix(CITY_WARM_WINDOW, CITY_COOL_WINDOW, step(0.7, hash(cell + seed + 21.0))) * (0.24 * pane * lit);
}

fn city_clock(p: vec2f, radius: f32, fp: f32) -> f32 {
  let r = length(p);
  let angle = atan2(p.x, p.y);
  let marks = band(r, 0.77 * radius, 0.94 * radius, fp)
    * centered_stripes(angle * (6.0 / PI), 0.15, fp * 6.0 / (PI * max(r, 0.05)));
  let a = F.sky_sun.w * (PI / 6.0);
  let b = fract(F.sky_sun.w) * (2.0 * PI);
  let h = vec2f(sin(a), cos(a));
  let m = vec2f(sin(b), cos(b));
  let hour = band(abs(dot(p, vec2f(h.y, -h.x))), -fp, 0.045 * radius, fp)
    * band(dot(p, h), -0.12 * radius, 0.61 * radius, fp);
  let minute = band(abs(dot(p, vec2f(m.y, -m.x))), -fp, 0.027 * radius, fp)
    * band(dot(p, m), -0.17 * radius, 0.88 * radius, fp);
  return max(max(hour, minute), max(marks, 1.0 - smoothstep(0.06 * radius, 0.06 * radius + fp, r)));
}
