// A fir's bough on a card (places_trees.blood's `bough`): a stem, twigs off both sides of it, needles along them all.
// uv: -1..1 across, 0..1 from its foot to its tip. x: how much is here, y: how near a twig's own wood (0..1), z: snow,
// w: light on the needles, by twig and by needle.
fn fir_bough(v: V, pixel: f32) -> vec4f {
  let long = v.data.z; let unit = long / 0.9;                 // m
  let p = vec2f(v.uv.x * 0.42 * long, v.uv.y * long); let x = abs(p.x); let own = vec2f(v.color.a * 97.0, v.color.a * 41.0);
  let reach = 0.027 * unit; let pitch = 0.056 * unit; let along = vec2f(0.766, 0.643);
  let shift = select(0.0, 0.5, p.x < 0.0);
  let root = p.y - x * along.y / along.x; let k = floor(root / pitch + shift + 0.5); let from_y = (k - shift) * pitch;
  let t = from_y / long;
  // How far this twig goes: short by the foot and the tip, none quite alike.
  let lot = hash(vec2f(k + 40.0 * shift, floor(own.x)));
  let far = 0.44 * long * smoothstep(-0.05, 0.22, t) * pow(max(1.0 - t, 0.0), 0.75) * (0.55 + 0.60 * lot);
  let l = x / along.x; let off = abs(root - from_y) * along.x;
  let slim = reach * smoothstep(-0.2, 0.25, (far - l) / (0.18 * long + 1e-4)) * step(t, 0.97) * step(-0.02, t);
  var d = off / max(slim, 1e-4); var run = l;
  if (l > far) { d = 9.0; }
  let stem = x / (reach * smoothstep(1.03, 0.9, p.y / long) + 1e-4);
  if (stem < d) { d = stem; run = p.y; }
  // Needles lean forward off their twig; from farther they close up into a narrower solid.
  let needle = 0.0052 * unit; let fine = visible(needle * 1.6, pixel);
  let lean = fract((run - d * reach * 0.8) / needle); let comb = smoothstep(0.0, 0.25, 0.62 - 0.35 * d - abs(lean - 0.5)) + step(d, 0.16);
  let body = step(d, 1.0) * mix(step(d, 0.82), step(0.5, comb), fine);
  // Snow lies in pads across the twigs, thickest over the stem.
  let pads = noise(p * 9.0 / unit + own) * 0.55 + noise(p * 34.0 / unit + own) * 0.45;
  let edge = 0.40 * long * smoothstep(-0.08, 0.30, p.y / long) * pow(max(1.0 - p.y / long, 0.0), 0.8);
  let snow = smoothstep(0.50, 0.56, pads + 0.24 * F.weather.x - 0.30 - 0.32 * x / max(edge, 1e-3) + 0.10 * step(d, 0.8)) * step(x, edge * 0.9);
  let lit = mix(1.0, 0.45 + 1.1 * smoothstep(0.5, 0.05, abs(lean - 0.5)), fine) * (0.70 + 0.60 * lot);
  return vec4f(max(body, snow), 1.0 - min(d, 1.0), snow, lit);
}
fn fir_pixel(v: V) -> f32 { return max(length(dpdx(v.rel)), length(dpdy(v.rel))); }
fn keep(v: V) -> bool { return fir_bough(v, fir_pixel(v)).x > 0.5; }
// The tree lighting has these lights in hand: see lit_at in places_material.wgsl.
fn lit_at(v: V) -> f32 { return v.inst.y - v.local.y / 23.2 - (hash(floor(v.local.xz * 5.0) + floor(v.local.y * 5.0)) - 0.5) * 0.0135; }
fn surface(v: V) -> Surface {
  let p = v.local; let b = fir_bough(v, fir_pixel(v));
  let n = normalize(v.normal);
  let field = noise(p.xz * 1.5 + vec2f(p.y * 0.77, p.y * 0.39)); let fine = noise(p.xz * 29.0 + vec2f(p.y * 24.0, p.y * 17.0));
  // Dark within and near the wood, pale new needles at the tips.
  var c = srgb(v.color.rgb) * (0.55 + 0.75 * v.uv.y + 0.35 * fine) * mix(0.55, 1.35, b.y) * b.w;
  c = mix(c, vec3f(0.075, 0.045, 0.026), smoothstep(0.86, 0.95, b.y));
  let rough = normalize(n + (vec3f(fine, hash(floor(p.xz * 210.0)), field) - 0.5) * 0.7);
  let bump = noise(p.xz * 43.0 + p.y * 31.0);
  let lies = b.z * step(0.02, F.weather.x) * step(-0.1, n.y);
  var s = plain(mix(c, snow_color(v.world) * (0.86 + 0.2 * bump), lies), normalize(mix(rough, vec3f(n.x * 0.4 + bump - 0.5, 1.0, n.z * 0.4), lies * 0.7)), mix(0.62, 0.85, lies));
  s.kind = select(K_LEAF, K_SNOW, lies > 0.5); s.open = 0.60 + 0.40 * v.uv.y;
  if (v.inst.x > 0.0) {
    let d = lit_at(v); let near = 0.35 + 0.9 * noise(vec2f(atan2(p.z, p.x) * 9.0, p.y * 1.9)) * fine;
    s.glow = s.color * vec3f(1.0, 0.66, 0.36) * near * near * smoothstep(-0.01, 0.05, d) * (v.inst.z + 2.5 * v.inst.w * exp(-max(d, 0.0) * 16.0)) * v.inst.x * F.sun_color.w;
  }
  return s;
}
