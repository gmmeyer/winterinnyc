// Sprays of fine twigs, and conifers' boughs, on cards. uv: in twigs.webp; data: along the spray, how far out in the
// crown; color.r: 1 a conifer's.
var<private> twig: vec4f;
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let size = inst.size;
  let p = i.p * size + turned(-inst.data.w, sway(i.p * size, i.p.y, size.y, i.data.w, inst.seed, time));
  return Local(p / size, i.n.xyz * size);
}
fn keep(v: V) -> bool {
  twig = textureSample(twig_map, smooth_repeat, v.uv);
  if (SHADOW) { return twig.a > 0.15 + 0.5 * hash(floor(v.uv * 512.0)); }
  let noise0 = dither(v.at.xy); let away = length(v.foot);
  // Farther off there are half as many of a broadleaf's sprays: make them denser.
  let dense = select(mix(1.0, 1.8, smoothstep(T.near * (1.0 - FADE), T.near, away)), 1.25, v.color.r > 0.5);
  if (in_room(v.rel)) { return false; }   // a street tree against the house isn't in its parlor
  return shown(away, 0.0, T.mesh, noise0) && solid(twig.a * dense * select(1.55, 1.0, v.color.r > 0.5)) > dither(v.at.xy + 31.7);
}
fn surface(v: V) -> Surface {
  let row = row_of(v.inst); let green = v.color.r > 0.5;
  let pixel = 2.0 * F.lens.z * F.size.w * length(v.rel); let fine = visible(0.008, pixel);
  let card = normalize(v.normal); let along = turned(v.inst.w, normalize(v.data.xyz));
  let across = normalize(cross(turned(v.inst.w, normalize(v.local_normal / vec3f(v.inst.y))), along));
  let t = twig.xy * 2.0 - 1.0;
  let round = normalize(along * t.x + across * t.y + card * sqrt(max(1.0 - dot(t, t), 0.05)));
  let ball = crown_normal(v.foot, v.rel, vec2f(v.inst.y * 0.62, v.inst.y));
  var s = plain(vec3f(0), normalize(mix(ball, round, max(fine, 0.35))), 0.9); s.kind = K_LEAF;
  let storm = smoothstep(0.3, 1.0, F.weather.y); let load = smoothstep(0.1, 0.8, F.weather.x);
  var snow: f32;
  if (green) {
    s.color = needle_color(row) * (0.45 + 0.8 * v.data.w) * (0.6 + 0.6 * twig.b);
    // It lies in pads on the boughs' tops, patchy, thicker toward the ends.
    let w = v.world * vec3f(2.3, 5.0, 2.3);
    let pads = (noise(w.xy) + noise(w.zy + 7.0) + noise(w.xz + 13.0)) * 0.25 + noise(w.xy * 2.9 + w.z) * 0.25;
    let top = turned(v.inst.w, normalize(v.local_normal)).y;
    let lies = smoothstep(0.2, 0.7, abs(top)) * select(1.0, 0.0, card.y < -0.3);
    let ragged = pads + (twig.b - 0.8) * 0.35 + 0.18 * v.data.w + storm * 0.3 + (lies - 1.0) * 0.24;
    snow = mix(smoothstep(0.3, 0.8, ragged) * 0.8, smoothstep(0.50, 0.60, ragged), visible(0.12, pixel)) * load;
  } else {
    s.color = twig_color(row) * (0.55 + 0.6 * twig.b);
    snow = mix(0.05 + 0.4 * storm, 1.0, fine) * mix(1.0, tree_snow(round, v.world), fine) * load;
  }
  s.color = mix(s.color, snow_color(v.world), snow);
  s.color *= mix(0.5, 0.78, v.data.w);
  if (snow > 0.6) { s.kind = K_SNOW; }
  return s;
}
