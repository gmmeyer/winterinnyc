// The train's windows (blood/subway_mesh.blood). Against the dark of the tunnel they show the bright car again: its two rows of light,
// its seats and its windows opposite, worked out from the car's own box. Instance data as the train's (subway.wgsl).
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  var p = i.p;
  if (i.data.x > 29.5 && inst.data.z * p.x > 0.0) { p.z += (i.color.a * 2.0 - 1.0) * 0.63 * abs(inst.data.z); }
  return Local(p, i.n.xyz);
}
fn car_seen(p: vec3f, d: vec3f) -> vec3f {
  // Where the mirrored ray leaves the car.
  let t = min((select(-1.25, 1.25, d.x > 0.0) - p.x) / (d.x + select(-1e-4, 1e-4, d.x > 0.0)), (select(0.0, 2.13, d.y > 0.0) - p.y) / (d.y + select(-1e-4, 1e-4, d.y > 0.0)));
  let q = p + d * max(t, 0.0);
  if (q.y > 2.10) { return mix(vec3f(0.55), vec3f(4.6, 4.8, 4.9), smoothstep(0.10, 0.07, abs(abs(q.x) - 0.62))); }
  if (q.y < 0.02) { return vec3f(0.07); }
  let bay = abs(abs(modulo(q.z + 2.5, 5.0) - 2.5));
  let door = step(bay, 0.66);
  var c = vec3f(0.62, 0.62, 0.60);
  if (q.y < 0.92) { c = mix(mix(vec3f(0.025, 0.06, 0.13), vec3f(0.20), smoothstep(0.80, 0.56, bay)), c * 0.5, smoothstep(0.78, 0.92, q.y)) * (0.35 + 0.65 * smoothstep(0.0, 0.8, q.y)); }
  else if (q.y < 1.70) { c = mix(vec3f(0.30), vec3f(0.015), smoothstep(0.0, 0.03, abs(abs(q.z - 2.5 * round(q.z / 2.5)) - 0.1) - 0.02)); }
  return c * (0.6 + 0.4 * sat(1.0 - abs(q.z - p.z) * 0.12));
}
fn surface(v: V) -> Surface {
  let n = normalize(v.normal); let look = normalize(v.rel);
  let inside = dot(look, n) < 0.0;                       // normals point into the car
  let nv = abs(dot(look, n)); let mirror = 0.055 + 0.945 * pow(1.0 - nv, 5.0);
  var s = plain(vec3f(0.55, 0.60, 0.60), n, 0.05);
  // Two panes, a little scratched; breath and handprints low down in the corners.
  let scratch = smoothstep(0.80, 0.97, noise(vec2f(v.local.z * 34.0 + v.local.y * 9.0, v.local.y * 150.0 - v.local.z * 60.0))) * 0.010;
  let mist = smoothstep(0.35, 0.0, v.local.y - 0.86) * 0.14 * noise(vec2f(v.local.z * 3.0, v.seed * 9.0)) + scratch;
  s.open = 0.04 + mist;
  let lit = abs(v.inst.y);
  s.glow = vec3f(0.55, 0.60, 0.62) * mist * 0.35 * lit;
  if (inside) { s.glow += car_seen(v.local, reflect(look, vec3f(-sign(v.local.x) * step(0.5, abs(n.x)), 0.0, select(0.0, n.z, abs(n.x) < 0.5)))) * mirror * 1.1 * lit * (1.0 - s.open); }
  else { s.glow += vec3f(0.25, 0.27, 0.28) * mirror * smoothstep(66.0, 60.0, abs(v.world.z - v.inst.w)); }
  return s;
}
