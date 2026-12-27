// Trunks and branches: vertices sit on a branch's axis, n points out from it. uv: around 0..1, meters along;
// data: radius (share of the height), order (0 trunk .. 3 branchlets).
fn bark_radius(order: f32, share: f32, data: vec4f) -> f32 { return share * data.y * mix(data.z, 1.0, order / 3.0); }
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let size = inst.size; let order = i.data.y;
  let axis = i.p * size;
  let away = length(camera_rel(inst.pos) + axis);
  // Never thinner than a pixel (or a shadow texel); keep() thins it out again by dithering.
  let least = select(1.1 * F.lens.z * F.size.w, 0.0, SHADOW) * away
    + select(0.0, 0.5 * select(F.cascade_texel.x, F.cascade_texel.y, away > F.cascade_far.x), SHADOW);
  let true_radius = bark_radius(order, i.data.x, inst.data);
  let radius = max(true_radius, least);
  var p = axis + i.n.xyz * radius;
  // Snow heaped along the top.
  p.y += max(i.n.y, 0.0) * min(true_radius, 0.03) * F.weather.x * select(1.0, 0.0, order < 0.5);
  let push = sway(axis, i.p.y, size.y, order / 3.0 * min(length(i.p.xz) * 2.0, 1.0), inst.seed, time);
  return Local((p + turned(-inst.data.w, push)) / size, i.n.xyz * size);
}
fn keep(v: V) -> bool {
  if (SHADOW) { return true; }
  let noise0 = dither(v.at.xy);
  let pixel = 2.0 * F.lens.z * F.size.w * length(v.rel);
  let share = 2.0 * bark_radius(v.data.y, v.data.x, v.inst) / (1.1 * pixel);
  return shown(length(v.foot), 0.0, T.mesh, noise0) && dither(v.at.xy + 31.7) < share;
}
fn surface(v: V) -> Surface {
  let row = row_of(v.inst); let order = v.data.y; let radius = bark_radius(order, v.data.x, v.inst);
  let pixel = 2.0 * F.lens.z * F.size.w * length(v.rel);
  var n = normalize(v.normal); var c = bark_color(row);
  let round = 6.2831853 * radius; let q = vec2f(abs(v.uv.x * 2.0 - 1.0) * round * 0.5, v.uv.y);
  let near = visible(0.06, pixel);
  if (row == 1) {   // plane: plates flaking off to cream and olive
    let a = noise(q * vec2f(9.0, 6.0) + v.seed * 30.0); let b = noise(q * vec2f(17.0, 11.0) + 7.0 + v.seed * 11.0);
    let plate = smoothstep(0.40, 0.58, a * 0.6 + b * 0.4);
    let low = smoothstep(0.12, 0.0, v.local.y);
    let pale = mix(vec3f(0.36, 0.34, 0.26), vec3f(0.27, 0.26, 0.185), smoothstep(0.4, 0.65, b));
    c = mix(c, mix(pale, vec3f(0.19, 0.17, 0.135), max(plate, low * 0.8)), max(near, 0.35));
  } else {   // ridges along the trunk
    let ridge = noise(q * vec2f(34.0, 5.0) + v.seed * 20.0) * 0.65 + noise(q * vec2f(70.0, 16.0)) * 0.35;
    c *= mix(1.0, 0.45 + 1.1 * ridge, near * select(1.0, 0.5, order > 0.5));
    let side = normalize(cross(vec3f(0, 1, 0), n) + vec3f(1e-4, 0, 0));
    let other = noise((q + vec2f(0.012, 0)) * vec2f(34.0, 5.0) + v.seed * 20.0) * 0.65 + noise((q + vec2f(0.012, 0)) * vec2f(70.0, 16.0)) * 0.35;
    n = normalize(n + side * (ridge - other) * 1.1 * visible(0.03, pixel) * select(1.0, 0.3, order > 0.5));
  }
  c = mix(c, twig_color(row), order / 3.0 * 0.6);
  var s = plain(c, n, 0.92); s.kind = K_LEAF;
  // Snow blown against the trunk's windward side, too.
  let blown = smoothstep(0.55, 0.95, dot(normalize(v.normal), -normalize(vec3f(F.weather.z, 0.0, F.weather.w))) + (noise(q * 7.0) - 0.5) * 0.9)
    * smoothstep(0.3, 1.0, F.weather.y) * 0.8;
  let snow = max(tree_snow(normalize(v.normal), v.world), blown);
  s.color = mix(s.color, snow_color(v.world), snow);
  if (snow > 0.5) { s.kind = K_SNOW; }
  if (flag(v.inst, 16) && order < 2.5 && F.sun_color.w > 0.02) {   // a string of bulbs wound around it
    // Farther off, fewer and bigger, so they stay points.
    let fewer = exp2(ceil(log2(max(pixel * 3.6 / 0.13, 1.0))));
    let bulbs = max(round / (0.105 * fewer), 1.0); let whole = floor(bulbs + 0.5); let apart = 0.13 * fewer;
    let wind = vec2f(v.uv.x * whole, v.uv.y / apart + v.uv.x);
    let at = (fract(wind) - 0.5) * vec2f(round / whole, apart);
    let size = max(0.011, pixel * 0.75);
    let bulb = smoothstep(size * 1.5, size * 0.5, length(at)) / sqrt(fewer);
    let twinkle = 0.75 + 0.5 * hash(floor(wind) + v.seed * 50.0);
    let up = smoothstep(0.03, 0.06, v.local.y);
    s.glow = WARM * ((bulb * 7.0 + 0.05) * twinkle * up * F.sun_color.w * select(1.0, 0.7, order > 1.5));
  }
  return s;
}
