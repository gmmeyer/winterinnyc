// A cut fir from the stand: every spray of needles drawn on its card (so they hold up at arm's length), a trunk, and the net
// it's carried in. data: tag (0 needles, 1 bark, 2 the dark inside), how far out along the bough, and a card's length and
// width (bark's: where the trunk's middle is); a card's uv is in meters along it and across.
// The instance's data: _, how netted (0..1), how much sky is over it (snow), and how far up the trunk the net has come (m).
// How far from the nearest shoot's middle (m, signed), how far along it, and what's there: 0 nothing, 1 a needle, 2 wood.
var<private> shoot: vec3f;
const APART: f32 = 0.040;
fn needles(p: vec2f, d: f32, long: f32, left: f32, id: f32, fine: f32) -> f32 {
  let m = (long - abs(d) * 1.15) / 0.0031; let r = hash(vec2f(floor(m), id + step(0.0, d) * 3.0));
  let reach = 0.0185 * (0.72 + 0.28 * mix(0.6, r, fine)) * sqrt(sat(left / 0.022));
  if (abs(d) > reach) { return 0.0; }
  return mix(0.66, step(abs(fract(m) - 0.5), 0.36 - 0.20 * abs(d) / max(reach, 0.001)), fine);
}
fn spray(p: vec2f, size: vec2f, fine: f32) -> f32 {
  let side = step(0.0, p.y); let across = abs(p.y);
  // Shoots leave the bough on both sides by turns, swept forward.
  let q = (p.x - across * 0.80) / APART + side * 0.5; let k = floor(q); let r = hash(vec2f(k, side + size.x * 91.0));
  let start = (k + 0.5 - side * 0.5) * APART / size.x;
  let reach = size.y * 0.5 * pow(sat(1.02 - start), 0.75) * smoothstep(-0.12, 0.22, start) * (0.74 + 0.30 * r);
  let d = (fract(q) - 0.5) * APART * 0.78; let long = across / 0.78;
  var here = 0.0; shoot = vec3f(d, long / max(reach, 0.01), 0.0);
  if (start > 0.0 && start < 1.0) {
    here = needles(p, d, long, reach / 0.78 - long, k * 7.0 + side, fine);
    if (abs(d) < 0.0011 && across < reach * 0.92) { here = 1.0; shoot.z = 1.0; }
  }
  let own = needles(p, p.y, p.x, size.x - p.x, 77.0, fine);
  if (own > here) { here = own; shoot = vec3f(p.y, p.x / size.x, 0.0); }
  if (across < 0.0012 + 0.0022 * (1.0 - p.x / size.x) && p.x < size.x * 0.96) { here = 1.0; shoot = vec3f(p.y, 0.0, 1.0); }
  return here;
}
fn netted(y: f32, inst: vec4f) -> f32 { return inst.y * smoothstep(inst.w + 0.16, inst.w - 0.16, y); }
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let k = netted(i.p.y, inst.data); let r = length(i.p.xz);
  var p = i.p;
  // The boughs fold up along the trunk.
  if (i.data.x < 0.5 || i.data.x > 1.5) { p = vec3f(p.x * mix(1.0, 0.27, k), p.y + r * 0.62 * k, p.z * mix(1.0, 0.27, k)); }
  else { p = vec3f(p.x - i.data.y * 0.73 * k, p.y, p.z - i.data.z * 0.73 * k); }
  return Local(p, i.n.xyz);
}
fn keep(v: V) -> bool {
  let pixel = max(length(dpdx(v.uv)), length(dpdy(v.uv)));
  if (v.data.x > 0.5) { return true; }
  if (SHADOW) { return spray(v.uv, v.data.zw, 0.0) > 0.3; }
  return spray(v.uv, v.data.zw, visible(0.0031, pixel)) > 0.12 + 0.76 * dither(v.at.xy);
}
fn surface(v: V) -> Surface {
  let tag = u32(v.data.x + 0.5); let world = v.world; let p = v.local;
  let pixel = max(length(dpdx(world)), length(dpdy(world)));
  // (Cards show both sides: the light goes by the crown's round shape.)
  var n = normalize(v.normal);
  if (dot(n, v.rel - v.foot) < 0.0) { n = -n; }
  var s = plain(srgb(v.color.rgb), n, 0.86);
  if (tag == 1u) {
    s.color *= mix(0.6, 1.2, noise(vec2f(atan2(p.z, p.x) * 6.0, p.y * 9.0))) ;
    return s;
  }
  s.kind = K_LEAF;
  let out = v.data.y;
  if (tag == 0u) {
    let near = visible(0.006, pixel);
    let across = normalize(cross(n, vec3f(0, 1, 0)) + vec3f(1e-3, 0, 0));
    s.normal = normalize(n + across * clamp(shoot.x * 70.0, -1.0, 1.0) * 0.6 * near);
    // New growth is lighter, and it's dark in along the wood.
    let tip = sat(abs(shoot.x) * 54.0);
    s.color *= mix(1.0, 0.55 + 0.75 * tip, near) * mix(0.85, 1.35, smoothstep(0.55, 1.0, shoot.y));
    s.color = mix(s.color, s.color * vec3f(1.5, 1.45, 1.0), smoothstep(0.75, 1.0, out) * 0.7);
    s.color *= mix(0.22, 1.05, smoothstep(0.05, 0.85, out)) * mix(0.75, 1.2, noise(p.xz * 5.0 + p.y * 3.0));
    if (shoot.z > 0.5) { s.color = vec3f(0.050, 0.036, 0.020); }
  } else { s.color *= 0.42; }
  let k = netted(p.y, v.inst);
  if (k > 0.0) {
    let a = atan2(p.z, p.x) * 2.546;
    let q = vec2f(p.y * 13.0 + a, p.y * 13.0 - a);
    let cord = min(abs(fract(q.x) - 0.5), abs(fract(q.y) - 0.5));
    s.color = mix(s.color, vec3f(0.62, 0.64, 0.60), (1.0 - smoothstep(0.03, 0.10, cord)) * k * visible(0.02, pixel) * 0.9);
    s.color *= 1.0 - 0.25 * k;
  }
  // Snow lies in pads along the boughs' tops.
  let q = world * vec3f(9.0, 17.0, 9.0);
  let pads = noise(q.xy + q.z) * 0.45 + noise(q.zx * 1.7 + 5.0) * 0.35 + noise(world.xz * 41.0) * 0.20;
  let snow = smoothstep(0.60, 0.76, pads + 0.08 * out) * (0.55 + 0.45 * smoothstep(0.2, 0.7, n.y)) * f32(tag == 0u) * smoothstep(0.1, 0.8, F.weather.x) * v.inst.z * (1.0 - 0.75 * k);
  s.color = mix(s.color, snow_color(world), snow * 0.8);
  s.open = mix(0.55, 0.95, out);
  return s;
}
