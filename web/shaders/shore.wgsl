// The land round the city, seen from a tower's top (shore.blood): snowed-over towns, the Palisades' cliffs, hills; and its buildings.
// data.x: 0 land, 1 a building (inst: 1, its height, its ground, its seed), 2 the cliff. Never nearer than a kilometer.
fn town_lights(p: vec2f, foot: f32) -> vec3f {
  let size = 26.0 * exp2(ceil(log2(max(foot / 11.0, 1.0)))); let c = floor(p / size);
  let k = hash(c); let bright = k * k * k * k * k;
  return mix(vec3f(1.0, 0.56, 0.22), vec3f(1.0, 0.85, 0.62), step(0.6, hash(c + 5.0))) * bright * 6.0;
}
fn surface(v: V) -> Surface {
  let night = F.sun_color.w; let p = v.world.xz; let away = length(v.rel); let gx = dpdx(p); let gy = dpdy(p);
  let ground = max(length(gx), length(gy)); let narrow = min(length(gx), length(gy));
  if (v.data.x > 0.5 && v.data.x < 1.5) {
    let seed = v.inst.w; let up = v.world.y - v.inst.z; let n = normalize(v.normal);
    if (n.y > 0.7) {
      var r = plain(snow_color(v.world) * (0.72 + 0.3 * noise(p * 0.08 + seed * 40.0)), n, 0.85); r.kind = K_SNOW; return r;
    }
    let brick = mix(vec3f(0.21, 0.12, 0.09), vec3f(0.31, 0.28, 0.24), fract(seed * 7.0));
    let glassy = step(45.0, v.inst.y) * step(0.62, seed);
    let along = dot(p, normalize(vec2f(n.z, -n.x)));
    let q = vec2f(along / 4.2, up / 3.4); let foot = max(vec2f(away * F.lens.z * 2.0 / F.size.y) / vec2f(4.2, 3.4), vec2f(0.2));
    let near = visible(1.0, max(foot.x, foot.y));
    let pane = mix(0.36, band(fract(q.x), 0.2, 0.8, foot.x) * band(fract(q.y), 0.2, 0.8, foot.y), near);
    var s = plain(mix(mix(brick, vec3f(0.05, 0.06, 0.07), pane), vec3f(0.055, 0.075, 0.09), glassy), n, mix(0.7, 0.22, glassy));
    let cell = floor(q / exp2(ceil(log2(foot * 1.4)))) + seed * 53.0; let k = hash(cell); let on = k * k;
    s.glow = mix(vec3f(1.0, 0.62, 0.32), vec3f(0.78, 0.86, 1.0), step(0.75, hash(cell + 3.0))) * (0.010 + 0.21 * on * on * on) * night * mix(0.75, 1.15, glassy);
    return s;
  }
  let foot = ground;
  // Newark Bay behind Bayonne, and the meadows' creeks above it.
  let a = vec2f(-10700.0, 4300.0); let b = vec2f(-10300.0, 12200.0); let w = p + 500.0 * vec2f(noise(p * 0.0011) - 0.5, noise(p * 0.0013 + 7.0) - 0.5);
  let t = sat(dot(w - a, b - a) / dot(b - a, b - a)); let bay = length(w - a - (b - a) * t) - mix(150.0, 950.0, smoothstep(0.0, 0.45, t));
  let creek = abs(fbm(p * 0.00042 + 2.0) - 0.47); let marsh = step(p.x, -5200.0) * step(-6000.0, p.y);
  let cliff = sat(v.data.x * 0.5);
  let woods = smoothstep(0.50, 0.66, fbm(p * 0.0016 + 9.0) + 0.16 * smoothstep(12000.0, 19000.0, v.uv.x)); let grain = noise(p * 0.021) * 0.5 + noise(p * 0.083) * 0.5 * visible(24.0, foot) + 0.25 * (1.0 - visible(24.0, foot));
  // Roofs under snow among streets, walls and yards that aren't: gray from afar, lighter where it's open.
  let town = smoothstep(0.36, 0.60, fbm(p * 0.0007 + 4.0)); let blocks = noise(p * 0.0041 + 3.0);
  var c = snow_color(v.world) * mix(0.62, 0.30 + 0.20 * blocks + 0.26 * grain, town) * vec3f(0.96, 0.95, 0.94);
  c = mix(c, vec3f(0.17, 0.155, 0.145) * (0.7 + 0.7 * grain), woods * 0.72);
  // Rock in columns, trees along the ledges, snow where it can lie.
  let columns = noise(vec2f(dot(p, vec2f(0.44, -0.9)) * 0.06, v.world.y * 0.02)); let ledge = noise(vec2f(dot(p, vec2f(0.44, -0.9)) * 0.013, v.world.y * 0.16));
  c = mix(c, mix(vec3f(0.115, 0.095, 0.085), vec3f(0.24, 0.20, 0.175), columns) + vec3f(0.42, 0.44, 0.47) * smoothstep(0.60, 0.78, ledge), smoothstep(0.15, 0.7, cliff));
  var s = plain(c, vec3f(0, 1, 0), 0.88);
  s.normal = normalize(vec3f(0.55 * smoothstep(0.15, 0.7, cliff) + (grain - 0.5) * 0.3, 1.0, 0.22 * smoothstep(0.15, 0.7, cliff)));
  let water = max(smoothstep(40.0, -40.0, bay), smoothstep(0.012, 0.006, creek) * marsh);
  if (water > 0.5) { return plain(vec3f(0.05, 0.065, 0.07), vec3f(0, 1, 0), 0.22); }
  s.kind = K_SNOW;
  s.glow = (town_lights(p, narrow) * 0.10 + vec3f(1.0, 0.6, 0.3) * 0.010) * (0.25 + 0.75 * town) * (1.0 - woods * 0.8) * (1.0 - smoothstep(0.15, 0.7, cliff)) * night;
  return s;
}
