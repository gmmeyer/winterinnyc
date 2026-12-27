// A whole tree, or a clump of far woods, as one card turned to the camera (to the sun, in the shadow pass) with its
// picture from that side and height (impostors.webp).
var<private> seen_tree: vec4f;
const UPS = array<f32, 4>(0.0, 0.4363, 0.8727, 1.5708);
fn middle_of(row: i32, h: f32) -> vec3f { return vec3f(0.0, (T.rows[row].y + T.rows[row].z) * 0.5 * h, 0.0); }
fn toward_viewer(foot: vec3f, row: i32, h: f32) -> vec3f {
  if (SHADOW) { return F.sun.xyz; }
  var d = -normalize(foot + middle_of(row, h)); d.y = max(d.y, 0.0);
  return normalize(d);
}
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  if (SHADOW) {   // nothing, where branches or a nearer level cast the shadow
    let start = select(select(0.0, T.casting, drawn_cascade < 2u), select(T.woods, T.clumps, flag(inst.data, 32)), row_of(inst.data) >= 8);
    if (length(camera_rel(inst.pos)) < start) { return Local(vec3f(0), vec3f(0, 1, 0)); }
  }
  let row = row_of(inst.data); let frame = T.rows[row]; let size = inst.size;
  let d = toward_viewer(camera_rel(inst.pos), row, size.y); let level = length(d.xz);
  let right = select(vec3f(1, 0, 0), vec3f(d.z, 0.0, -d.x) / max(level, 1e-4), level > 1e-3); let up = cross(d, right);
  let half = frame.x * size.x * 0.5;
  let tall = (frame.z - frame.y) * size.y * 0.5 * level + half * d.y;
  var p = middle_of(row, size.y) + right * i.p.x * half + up * i.p.y * tall;
  if (SHADOW) { p -= d * half; }   // behind the crown, so that a tree's card doesn't shade itself
  p += sway(vec3f(0), p.y / size.y, size.y, 0.0, inst.seed, time);
  return Local(turned(-inst.data.w, p) / size, turned(-inst.data.w, d) * size);
}
// The atlas at uv, seen from d; noise picks between the nearest pictures.
fn picture(uv: vec2f, d: vec3f, row: i32, yaw: f32, seed: f32, noise0: f32, noise1: f32, lod: f32) -> vec4f {
  let quarter = select(atan2(d.x, d.z) - yaw, seed * 40.0, row >= 8) / (0.5 * PI);
  var side = i32(floor(quarter));
  if (smoothstep(0.42, 0.58, fract(quarter)) > noise0) { side++; }
  side = ((side % 4) + 4) % 4;
  let e = asin(clamp(d.y, 0.0, 1.0)); var k = 0;
  if (e > UPS[1]) { k = 1; } if (e > UPS[2]) { k = 2; }
  if (smoothstep(0.42, 0.58, (e - UPS[k]) / (UPS[k + 1] - UPS[k])) > noise1) { k++; }
  let pad = 0.5 * exp2(lod) / 256.0;
  var q = uv; if (side >= 2) { q.x = 1.0 - q.x; }
  q = clamp(q, vec2f(pad), vec2f(1.0 - pad));
  return textureSampleLevel(card_map, smooth_clamp, (vec2f(f32((side % 2) * 4 + k), f32(row)) + q) / vec2f(8.0, 10.0), lod);
}
fn keep(v: V) -> bool {
  let step = max(fwidth(v.uv.x), fwidth(v.uv.y)) * 256.0;
  let lod = clamp(log2(max(step, 1e-3)) - 0.4, 0.0, 5.0);
  let row = row_of(v.inst); let away = length(v.foot);
  let d = toward_viewer(v.foot, row, v.inst.y);
  if (SHADOW) {
    seen_tree = picture(v.uv, d, row, v.inst.w, v.seed, 0.5, 0.5, max(lod, 1.0));
    // Clumps' shadows thin out toward the end of the last cascade, so no line shows there.
    let last = F.cascade_far[u32(F.quality.y) - 1u];
    let thin = select(1.0, 1.0 - smoothstep(0.55, 0.97, away / last), row >= 8);
    return seen_tree.a * thin > 0.2 + 0.75 * hash(floor(v.uv * 256.0) + v.seed * 91.0);
  }
  let noise0 = dither(v.at.xy);
  let alone = flag(v.inst, 64); let far = flag(v.inst, 32);
  var start = T.mesh; var to = select(T.woods, T.lone, alone);
  if (row >= 8) { start = select(T.woods, T.clumps, far); to = select(T.clumps, T.far, far); }
  seen_tree = picture(v.uv, d, row, v.inst.w, v.seed, fract(noise0 * 5.3 + 0.1), fract(noise0 * 11.7 + 0.4), lod);
  return shown(away, start, to, noise0) && solid(seen_tree.a * select(1.0, 0.85, row >= 8)) > dither(v.at.xy + 31.7);
}
fn surface(v: V) -> Surface {
  let row = row_of(v.inst); let t = seen_tree; let step_uv = fwidth(v.uv.x);
  let storm = smoothstep(0.3, 1.0, F.weather.y); let load = smoothstep(0.1, 0.8, F.weather.x);
  var s = plain(vec3f(0), crown_normal(v.foot, v.rel, vec2f(v.inst.y * 0.62, v.inst.y)), 0.9); s.kind = K_LEAF;
  let wood = mix(bark_color(row), twig_color(row), t.g);
  // A crown shades itself, more so below and inside; a card's shadow doesn't show that.
  let inner = mix(0.48, 0.7, sat((v.rel.y - v.foot.y) / v.inst.y));
  s.color = wood * vec3f(0.86, 0.88, 0.92) * (0.8 + 0.4 * v.seed);
  if (conifer(row)) { s.color = mix(needle_color(row) * (0.35 + 0.9 * t.g), bark_color(6), t.b); }
  s.color = mix(s.color, snow_color(v.world), sat(t.r * (select(0.55, 1.15, conifer(row)) + 1.2 * storm) + storm * 0.2) * load) * inner;
  // Past the last shadow cascade, the shade crowns give each other on average.
  if (row >= 8) { s.color *= mix(1.0, 0.62, smoothstep(0.55, 0.97, length(v.foot) / F.cascade_far[u32(F.quality.y) - 1u])); }
  if (flag(v.inst, 16) && F.sun_color.w > 0.02) {
    let dots = hash(floor(v.uv * vec2f(190.0, 230.0)) + v.seed * 70.0);
    s.glow = WARM * (t.b * F.sun_color.w * smoothstep(0.04, 0.08, 1.0 - v.uv.y) * mix(0.35, 2.4 * step(0.8, dots), visible(1.0 / 190.0, step_uv)));
  }
  return s;
}
