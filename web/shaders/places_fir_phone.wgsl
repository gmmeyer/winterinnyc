// The decorated firs on phones (places_trees_phone.blood), in one opaque draw: boughs cut out by their corners, with the twigs
// drawn on them, and lights and balls that are disks turned to the eye.
// data: what it hangs on (xyz, the model's space) and what it is (w): a bough's rank 0..1, or one of these.
const A_LIGHT = -1.0; const A_BALL = -2.0; const A_CORE = -3.0; const A_TRUNK = -4.0;
const NETTED = 2.0;   // added to a bough's rank: in a seller's net
fn is(v: f32, what: f32) -> bool { return abs(v - what) < 0.5; }
// Up to which rank boughs are out: all of them near a tree, then ever fewer and bigger ones (RANKS has what each level needs).
fn thinned(inst: Inst) -> f32 {
  let size = inst.size * inst.scale; let away = length(camera_rel(inst.pos + vec3f(0.0, 11.5 * size.y, 0.0)));
  return max(1.25 * pow(min(max(17.4 * size.y, 6.0) / max(away, 0.1), 1.0), 1.5), 0.15);
}
fn unturn(q: vec4f, v: vec3f) -> vec3f { return rotate(vec4f(-q.xyz, q.w), v); }
struct Facing { right: vec3f, up: vec3f, to: vec3f }
fn facing(rel: vec3f) -> Facing {
  let to = -normalize(rel); let right = normalize(cross(vec3f(0, 1, 0), to) + vec3f(1e-4, 0, 0));
  return Facing(right, cross(to, right), to);
}
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let what = i.data.w; let hub = i.data.xyz;
  if (what > -0.5) {
    let most = thinned(inst);
    return Local(hub + (i.p - hub) * (1.0 - smoothstep(0.8 * most, most, what - select(0.0, NETTED, what > 1.5))) * clamp(pow(most, -0.4), 1.0, 1.7), i.n.xyz);
  }
  if (what < -2.5) { return Local(i.p, i.n.xyz); }
  if (SHADOW) { return Local(hub, vec3f(0, 1, 0)); }
  let size = inst.size * inst.scale; let rel = camera_rel(inst.pos + rotate(inst.turn, hub * size)); let f = facing(rel);
  // (Lights stay a pixel or two wide from afar, and before the boughs that grow there.)
  let r = select(i.p.x * size.x, max(i.p.x * size.x, 0.0017 * length(rel)), is(what, A_LIGHT));
  let off = (f.right * i.uv.x + f.up * i.uv.y * i.p.y + f.to * select(0.4, 1.0, is(what, A_LIGHT))) * r + f.to * select(0.0, min(0.012 * length(rel), 0.05 * size.x * 7.5), is(what, A_LIGHT));
  return Local(hub + unturn(inst.turn, off) / size, vec3f(0, 1, 0));
}
// The tree lighting has these lights in hand: see lit_at in places_material.wgsl.
fn lit_at(p: vec3f, inst: vec4f, soft: f32) -> f32 { return inst.y - p.y / 23.2 - (hash(floor(p.xz * 5.0) + floor(p.y * 5.0)) - 0.5) * 0.045 * soft; }
fn surface(v: V) -> Surface {
  let pixel = max(length(dpdx(v.uv)), length(dpdy(v.uv)));
  let what = v.data.w; let p = v.local; var s = plain(srgb(v.color.rgb), normalize(v.normal), 0.8);
  if (is(what, A_LIGHT)) {
    let c = s.color; s.rough = 0.24;
    s.glow = pow(c, vec3f(0.67)) * v.color.a * 2.0 * mix(0.30, 2.6, F.sun_color.w) * (1.12 - 0.45 * dot(v.uv, v.uv));
    if (v.inst.x > 0.0) {
      let d = lit_at(v.data.xyz, v.inst, 1.0); let on = smoothstep(0.0, 0.008, d);
      s.color *= mix(1.0, 0.15 + 0.85 * on, v.inst.x);   // (dark glass: seen from afar they're drawn too big to stay bright)
      s.glow *= mix(1.0, on * (1.5 * v.inst.z + 7.0 * v.inst.w * exp(-max(d, 0.0) * 26.0)), v.inst.x);
    }
    return s;
  }
  if (is(what, A_BALL)) {
    let f = facing(v.rel); let q = v.uv * 1.03;
    s.normal = normalize(f.right * q.x + f.up * q.y + f.to * sqrt(max(1.0 - dot(q, q), 0.02)));
    s.rough = 0.16; s.metal = 0.85;
    return s;
  }
  if (is(what, A_TRUNK)) {
    s.color *= mix(0.5, 1.2, noise(vec2f(atan2(p.z, p.x) * 6.0, p.y * 2.7)));
    return s;
  }
  s.kind = K_LEAF;
  let fine = noise(p.xz * 29.0 + vec2f(p.y * 24.0, p.y * 17.0));
  if (is(what, A_CORE)) {
    // Dark within, with more boughs hanging in it, row behind row.
    let row = floor(v.uv.y * 24.0); let g = vec2f(v.uv.x * floor(4.0 + 22.0 * (1.0 - v.uv.y)) + hash(vec2f(row, 3.0)), v.uv.y * 24.0 - row);
    let c = abs(fract(g.x) - 0.5) * 2.0; let twig = abs(fract((g.y + c * 0.55) * 7.0) - 0.5) * 2.0;
    s.color *= 0.10 + 0.42 * smoothstep(1.15, 0.2, c + 0.55 * (1.0 - g.y)) * mix(0.5, twig, visible(0.004, pixel)) * (0.6 + 0.8 * fine); s.open = 0.35;
    return s;
  }
  // The twigs, in shares of the bough's length: off both sides of its stem by turns, needles along them.
  let q = v.uv; let x = abs(q.x); let t = q.y; let own = vec2f(v.color.a * 97.0, v.color.a * 41.0);
  let shift = select(0.0, 0.5, q.x < 0.0); let root = (t - x * 0.839) / 0.060 + shift; let k = floor(root + 0.5);
  let off = min(abs(root - k) * 2.0, x / 0.030); let lot = hash(vec2f(k + 40.0 * shift, floor(own.x)));
  let twigs = visible(0.034, pixel); let needles = visible(0.016, pixel);
  let comb = abs(fract((x * 1.305 - off * 0.024) / 0.0085) - 0.5) * 2.0;
  let gap = smoothstep(1.0, 0.55, off);
  s.color = mix(vec3f(dot(s.color, vec3f(0.3, 0.6, 0.1))), s.color, 0.82) * (0.46 + 0.74 * t + 0.35 * fine) * mix(0.72, (0.16 + 1.05 * gap) * (0.70 + 0.60 * lot), twigs) * mix(1.0, 0.45 + 1.05 * comb, needles);
  s.color = mix(s.color, vec3f(0.075, 0.045, 0.026), smoothstep(0.16, 0.08, off) * needles);
  s.normal = normalize(s.normal + (vec3f(fine, lot, comb) - 0.5) * 0.6);
  // Snow in pads across the twigs, thickest over the stem.
  let pads = noise(q * 10.0 + own) * 0.55 + noise(q * 38.0 + own) * 0.45;
  let lies = smoothstep(0.47, 0.57, pads + 0.24 * F.weather.x - 0.30 - 0.75 * x + 0.10 * gap) * step(0.02, F.weather.x) * step(-0.1, v.normal.y);
  s.color = mix(s.color, snow_color(v.world) * (0.80 + 0.25 * fine), lies);
  s.normal = normalize(mix(s.normal, vec3f(s.normal.x * 0.4, 1.0, s.normal.z * 0.4), lies * 0.7));
  s.kind = select(K_LEAF, K_SNOW, lies > 0.5); s.open = 0.60 + 0.40 * t;
  if (what > 1.5) {
    let turn = atan2(p.z, p.x) * 1.273; let cord = min(abs(fract(p.y * 0.62 + turn) - 0.5), abs(fract(p.y * 0.62 - turn) - 0.5));
    s.color = mix(s.color, vec3f(0.42, 0.45, 0.38), (1.0 - smoothstep(0.02, 0.07, cord)) * 0.7);
  }
  if (v.inst.x > 0.0) {
    let d = lit_at(p, v.inst, 0.3); let near = 0.35 + 0.9 * noise(vec2f(atan2(p.z, p.x) * 9.0, p.y * 1.9)) * fine;
    s.glow = s.color * vec3f(1.0, 0.66, 0.36) * near * near * smoothstep(-0.01, 0.05, d) * (v.inst.z + 2.5 * v.inst.w * exp(-max(d, 0.0) * 16.0)) * v.inst.x * F.sun_color.w;
  }
  return s;
}
