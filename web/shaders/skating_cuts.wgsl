// What blades do to ice: fine lines and scraped patches (white: broken ice scatters light), and shavings (blood/skating_stage.blood).
struct Cut { p: vec3f, born: f32, d: vec3f, size: f32 }
@group(1) @binding(0) var<storage, read> cuts: array<Cut>;
struct C { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) light: vec4f, @location(2) @interpolate(flat) kind: f32, @location(3) @interpolate(flat) hard: f32, @location(4) world: vec3f }
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> C {
  let m = cuts[k]; let age = F.cam.w - m.born; let q = vec2f(f32(i & 1u), f32(i >> 1u)) * 2.0 - 1.0;
  var o: C; o.at = vec4f(0, 0, -1, 0); o.uv = q; o.light = vec4f(0); o.kind = 0.0; o.hard = 1.0; o.world = vec3f(0);
  if (age < 0.0 || age > select(400.0, 0.7, m.size < 0.0)) { return o; }
  if (m.size > 0.0) {
    let along = normalize(m.d + vec3f(1e-5, 0, 0)); let side = vec3f(-along.z, 0, along.x);
    let mid = m.p + m.d * 0.5; let away = length((mid - F.cam.xyz) - F.cam_frac.xyz);
    // At least a pixel or so wide, and as much fainter.
    let pixel = away * F.lens.z * 2.0 / F.size.y; let wide = max(m.size, pixel * 1.6);
    let world = m.p + m.d * (q.y * 0.5 + 0.5) + side * q.x * wide * 0.5 + vec3f(0, 0.004, 0);
    let rel = (world - F.cam.xyz) - F.cam_frac.xyz;
    o.at = F.view_proj * vec4f(rel * (1.0 - min(0.012, 0.02 / max(away, 0.5))), 1); o.world = world;
    o.kind = select(0.0, 1.0, m.size > 0.03);
    // New snow covers them.
    let fresh = 1.0 - smoothstep(mix(240.0, 40.0, F.weather.y), mix(400.0, 90.0, F.weather.y), age);
    let sun = sun_through(rel, vec3f(0, 1, 0), away, 0.5, false);
    let light = ambient_from(vec3f(0, 1, 0)) + F.sun_color.rgb * sat(F.sun.y) * sun;
    o.light = vec4f(light, fresh * min(m.size / wide, 1.0) * smoothstep(48.0, 22.0, away)); o.hard = m.size / wide;
    return o;
  }
  let p = m.p + m.d * age * (1.0 - 0.35 * age) - vec3f(0, 4.9 * age * age, 0); if (p.y < m.p.y - 0.02) { return o; }
  let rel = (p - F.cam.xyz) - F.cam_frac.xyz; let away = length(rel);
  let center = F.view_proj * vec4f(rel, 1); let want = -m.size / max(center.w, 0.1) / F.lens.z; let least = 0.8 / F.size.y; let size = max(want, least);
  o.at = center + vec4f(q * size * vec2f(F.size.y / F.size.x, 1) * center.w, 0, 0); o.kind = 2.0; o.world = p;
  let light = ambient_from(vec3f(0, 1, 0)) + F.sun_color.rgb * 0.5 * sun_through(rel, vec3f(0, 1, 0), away, 0.5, false);
  o.light = vec4f(light, smoothstep(0.7, 0.3, age) * min(want / least, 1.0) * smoothstep(0.3, 0.7, away));
  return o;
}
@fragment fn fs(i: C) -> @location(0) vec4f {
  let white = vec3f(0.80, 0.86, 0.92);
  if (i.kind > 1.5) { let d = length(i.uv); if (d > 1.0) { discard; } let a = (1.0 - d * d) * 0.85 * i.light.a; return vec4f(i.light.rgb * white * a, a); }
  if (i.kind > 0.5) {
    // Scraped: streaks across the way one went, frayed at the edges.
    let grain = noise(i.world.xz * vec2f(90.0, 90.0)) * 0.6 + noise(i.world.xz * 23.0) * 0.4;
    let a = smoothstep(1.0, 0.35, abs(i.uv.x)) * smoothstep(0.25, 0.75, grain) * 0.50 * i.light.a;
    return vec4f(i.light.rgb * white * a, a);
  }
  let a = smoothstep(1.0, 0.45, abs(i.uv.x)) * 0.80 * i.light.a;
  return vec4f(i.light.rgb * white * a, a);
}
