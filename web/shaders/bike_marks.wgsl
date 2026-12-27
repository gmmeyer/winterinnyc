// Tracks in the snow and slush thrown by wheels (blood/marks.blood).
struct Mark { p: vec3f, born: f32, d: vec3f, size: f32 }
@group(1) @binding(0) var<storage, read> marks: array<Mark>;
struct M { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) light: vec4f, @location(2) @interpolate(flat) drop: f32, @location(3) world: vec3f }
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> M {
  let m = marks[k]; let age = F.cam.w - m.born; let q = vec2f(f32(i & 1u), f32(i >> 1u)) * 2.0 - 1.0;
  var o: M; o.at = vec4f(0, 0, -1, 0); o.uv = q; o.light = vec4f(0); o.drop = 0.0; o.world = vec3f(0);
  if (age < 0.0 || age > select(90.0, 0.75, m.size < 0.0)) { return o; }
  let origin = F.cam.xyz + F.cam_frac.xyz;
  if (m.size > 0.0) {
    let along = normalize(m.d + vec3f(1e-5, 0, 0)); let side = normalize(cross(along, vec3f(0, 1, 0)));
    let world = m.p + m.d * (q.y * 0.5 + 0.5) + side * q.x * m.size * 0.5 + vec3f(0, 0.012, 0);
    let rel = (world - F.cam.xyz) - F.cam_frac.xyz; let away = length(rel);
    // Lifted toward the eye, so it never sinks into the ground it lies on.
    o.at = F.view_proj * vec4f(rel * (1.0 - min(0.02, 0.03 / max(away, 0.5))), 1); o.world = world;
    let fresh = max(1.0 - age / mix(90.0, 25.0, F.weather.y), 0.0);
    let sun = sun_through(rel, vec3f(0, 1, 0), away, 0.5, false);
    let light = ambient_from(vec3f(0, 1, 0)) + F.sun_color.rgb * sat(F.sun.y) * sun * 0.6;
    o.drop = select(0.0, -1.0, m.size > 0.1);
    o.light = vec4f(light, fresh * smoothstep(60.0, 25.0, away) * F.weather.x);
    return o;
  }
  let p = m.p + m.d * age - vec3f(0, 4.9 * age * age, 0); let rel = (p - F.cam.xyz) - F.cam_frac.xyz; let away = length(rel);
  let center = F.view_proj * vec4f(rel, 1); let want = -select(m.size, m.size + 1.0, m.size < -1.0) / max(center.w, 0.1) / F.lens.z; let least = 0.8 / F.size.y; let size = max(want, least);
  o.at = center + vec4f(q * size * vec2f(F.size.y / F.size.x, 1) * center.w, 0, 0); o.drop = select(1.0, 2.0, m.size < -1.0); o.world = p;
  let light = ambient_from(vec3f(0, 1, 0)) * 0.6 + F.sun_color.rgb * 0.45 * sun_through(rel, vec3f(0, 1, 0), away, 0.5, false);
  o.light = vec4f(light, smoothstep(0.75, 0.35, age) * min(want / least, 1.0) * smoothstep(0.35, 0.8, away));
  return o;
}
@fragment fn fs(i: M) -> @location(0) vec4f {
  if (i.drop > 0.5) {
    let d = length(i.uv); if (d > 1.0) { discard; }
    let a = (1.0 - d * d * d) * 0.92 * i.light.a; // (What a car throws up is the street's own, and dirty: its size has 1 added.)
    return vec4f(i.light.rgb * mix(vec3f(0.55, 0.56, 0.58), vec3f(0.19, 0.17, 0.15), i.drop - 1.0) * a, a);
  }
  // Pressed snow is the same snow, darker. A shoe's print is a sole and a heel; a wheel's track runs on.
  let shoe = i.drop < -0.5; let ragged = 0.7 + 0.3 * noise(i.world.xz * 40.0);
  let waist = 1.0 - 0.24 * smoothstep(0.35, 0.0, abs(i.uv.y + 0.25));
  let print = smoothstep(1.0, 0.72, length(vec2f(i.uv.x / waist, pow(abs(i.uv.y), 2.5)))) * smoothstep(0.02, 0.09, abs(i.uv.y + 0.32));
  if (shoe) { let a = print * ragged * 0.60 * i.light.a; return vec4f(i.light.rgb * vec3f(0.05, 0.05, 0.055) * a, a); }
  // A tire's groove: dark where it's pressed to the wet, the snow it pushed aside in a pale ridge along either edge.
  let x = abs(i.uv.x + (noise(i.world.xz * 23.0) - 0.5) * 0.22);
  let groove = (1.0 - smoothstep(0.42, 0.62, x)) * ragged * 0.74 * i.light.a;
  let ridge = smoothstep(0.52, 0.68, x) * (1.0 - smoothstep(0.76, 1.0, x)) * 0.42 * ragged * i.light.a;
  return vec4f(i.light.rgb * (vec3f(0.045, 0.045, 0.05) * groove + vec3f(0.27, 0.28, 0.29) * ridge), groove + ridge);
}
