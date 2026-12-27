// The house curtain: plum velvet in deep folds. An instance's data: how far it's open (0..1), house lights, the time for its sway.
// uv.x: 0 at the outer edge, 1 where the halves meet; each half is gathered to its side, the hem dragging a little behind.
fn gather(p0: vec3f, uv: vec2f, inst: Inst, time: f32) -> vec3f {
  let side = sign(p0.x); let wide = 13.3; let hem = 1.0 - uv.y;
  let open = sat(inst.data.x * 1.10 - hem * 0.10 * sin(sat(inst.data.x) * PI));
  let width = wide * mix(1.0, 0.075, open);
  let folds = uv.x * 21.0;
  let deep = mix(0.14, 0.27, open);
  var x = side * (wide - uv.x * width) ;
  let moving = sin(sat(inst.data.x) * PI);
  let sway = 0.035 * sin(time * 0.7 + uv.x * 9.0) * hem + 0.16 * moving * hem * sin(time * 3.0 + uv.x * 7.0);
  let z = deep * sin(folds * 6.2832) * mix(0.7, 1.0, hem) + 0.05 * sin(folds * 2.7 + 1.0) + sway;
  return vec3f(x + side * 0.0, p0.y, z);
}
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let e = 0.002;
  let p = gather(i.p, i.uv, inst, time);
  let a = gather(i.p, i.uv + vec2f(e, 0), inst, time) - p;
  let n = normalize(cross(vec3f(0, 1, 0), a)) * sign(i.p.x);
  return Local(p, select(n, vec3f(0, 0, 1), length(a) < 1e-6) * select(1.0, 1.0, n.z > 0.0));
}
fn surface(v: V) -> Surface {
  let p = v.local; let n = normalize(v.normal);
  let px = max(length(dpdx(p)), length(dpdy(p)));
  let facing = sat(dot(n, normalize(-v.rel)));
  var c = vec3f(0.150, 0.010, 0.036) * mix(0.8, 1.15, noise(p.xy * 9.0) * visible(0.1, px));
  // Pile: bright along the edges of the folds.
  c *= 0.75 + 0.9 * pow(1.0 - facing, 2.0);
  var metal = 0.0; var rough = 0.85;
  // Bands of gold at the hem: a frieze of little pines and stars, a fringe.
  let y = p.y;
  let u = v.uv.x * 42.0; let cell = fract(u) - 0.5; let h = (y - 0.55) / 0.55;
  let tree = step(abs(cell), 0.30 * (1.0 - fract(h * 3.0) * 0.55) * (1.0 - h * 0.62)) * step(0.0, h) * step(h, 1.0);
  let star_ = step(length(vec2f(cell, (y - 1.42) * 1.6)), 0.10);
  let band = max(max(step(abs(y - 0.36), 0.07), step(abs(y - 1.62), 0.025)), max(tree, star_)) * visible(0.05, px);
  let fringe = step(y, 0.24) * (0.55 + 0.45 * sin(v.uv.x * 2600.0) * visible(0.01, px));
  let gold = max(band, fringe);
  c = mix(c, vec3f(0.62, 0.36, 0.10), gold); metal = gold * 0.5; rough = mix(rough, 0.45, gold);
  var s = plain(c, n, rough); s.metal = metal;
  s.glow = c * (vec3f(1.0, 0.66, 0.36) * v.inst.y * 0.42 * (0.5 + 0.5 * n.z) + 0.004);
  return s;
}
