// What snowballs leave (blood/snowballs_stage.blood): powder as they burst, splats on bark and walls, dents and prints in the
// snow, a streak behind each in the air, and snow in one's eyes. Sent once; moved and faded here by their age.
struct Mark { p: vec3f, born: f32, d: vec3f, what: f32 }
struct Marks { bursts: vec4u, spare: vec4u, all: array<Mark> }
@group(1) @binding(0) var<storage, read> marks: Marks;
struct S { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) light: vec4f, @location(2) @interpolate(flat) look: vec2f }
const EACH = 18u;
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> S {
  let q = vec2f(f32(i & 1u), f32(i >> 1u)) * 2.0 - 1.0;
  let bits = marks.bursts.x * EACH;
  let m = marks.all[select(marks.bursts.x + k - bits, k / EACH, k < bits)];
  let age = F.cam.w - m.born;
  var o: S; o.at = vec4f(0, 0, -1, 0); o.uv = q; o.light = vec4f(0); o.look = vec2f(0);
  if (age < 0.0 || age > 80.0) { return o; }
  let kind = u32(m.what / 8.0); let size = m.what - f32(kind) * 8.0;
  let up = vec3f(0, 1, 0);
  let rel0 = (m.p - F.cam.xyz) - F.cam_frac.xyz;
  if (kind == 1u) {
    let j = f32(k % EACH); let s = m.born * 7.1 + m.p.x;
    let r = vec3f(hash(vec2f(j, s)), hash(vec2f(j + 40.0, s)), hash(vec2f(j + 80.0, s)));
    let grain = j < 11.0;
    let life = select(0.95, 0.70, grain) * mix(0.7, 1.0, r.x);
    if (age > life) { return o; }
    let f = age / life;
    let v = m.d * mix(0.6, 1.7, r.y) + (r - 0.5) * vec3f(3.2, 2.6, 3.2) + vec3f(0, 0.35, 0);
    var p = rel0; var wide = 0.0; var open = 0.0;
    if (grain) { p += v * age * size - vec3f(0, 4.6 * age * age, 0); wide = mix(0.005, 0.015, r.z * r.z) * size; open = smoothstep(1.0, 0.6, f); }
    else { p += v * 0.17 * (1.0 - exp(-7.0 * age)) * size + vec3f(F.weather.z, -0.25, F.weather.w) * age * 0.3; wide = mix(0.05, 0.19, sqrt(f)) * size * mix(0.7, 1.2, r.z); open = 0.62 * (1.0 - f) * (1.0 - f); }
    let away = length(p);
    let mid = F.view_proj * vec4f(p, 1);
    let want = wide / max(mid.w, 0.1) / F.lens.z; let least = 0.8 / F.size.y; let r2 = max(want, least);
    o.at = mid + vec4f(q * r2 * vec2f(F.size.y / F.size.x, 1) * mid.w, 0, 0);
    let light = ambient_from(up) * 0.85 + F.sun_color.rgb * 0.45 * sun_through(p, up, away, 0.5, false);
    o.light = vec4f(light, open * min(want / least, 1.0) * smoothstep(0.12, 0.5, away));
    o.look = vec2f(select(2.0, 1.0, grain), r.x * 40.0 + j);
    return o;
  }
  if (kind == 5u) {
    // From where it was a moment ago to where it is.
    if (age > 0.02) { return o; }
    let a = F.view_proj * vec4f(rel0, 1); let b = F.view_proj * vec4f(rel0 - m.d * 0.045, 1);
    if (a.w < 0.2 || b.w < 0.2) { return o; }
    let s = vec2f(F.size.x / F.size.y, 1);
    let way = (b.xy / b.w - a.xy / a.w) * s; let far = length(way); let along = select(vec2f(0, 1), way / far, far > 1e-5);
    let e = select(b, a, q.y < 0.0); let wide = max(size * 0.85 / e.w / F.lens.z, 0.8 / F.size.y);
    o.at = e + vec4f(vec2f(along.y, -along.x) * q.x * wide / s * e.w, 0, 0);
    o.light = vec4f(ambient_from(up) * 0.85 + F.sun_color.rgb * 0.4 * sun_through(rel0, up, a.w, 0.5, false), 0.34 * smoothstep(0.004, 0.03, far));
    o.look = vec2f(5, 0);
    return o;
  }
  if (kind == 6u) {
    let life = 4.6; if (age > life) { return o; }
    // The whole view: only its edges get any, the side it came from most.
    o.at = vec4f(q, 0.9999, 1);
    o.uv = q + m.p.xy * 0.30;
    o.light = vec4f(ambient_from(up) * 0.9 + F.sun_color.rgb * 0.25, smoothstep(0.0, 0.04, age) * smoothstep(life, 0.9, age));
    o.look = vec2f(6, m.p.z + age * 0.02);
    return o;
  }
  // On a surface: along it and across.
  let life = select(75.0, 45.0, kind == 2u);
  let n = normalize(select(m.d, up, kind == 4u) + vec3f(0, 1e-4, 0));
  let a0 = select(select(vec3f(1, 0, 0), up, abs(n.y) < 0.9), normalize(m.d + vec3f(1e-5, 0, 0)), kind == 4u);
  let along = normalize(a0 - n * dot(a0, n)); let side = normalize(cross(along, n));
  let turn = select(m.born * 9.0, 0.0, kind == 4u); let c = cos(turn); let s = sin(turn);
  let long = select(size, length(m.d) * 0.5, kind == 4u); let wide = select(size, size * 0.5, kind == 4u);
  let rel = rel0 + (side * (q.x * c - q.y * s)) * wide + (along * (q.x * s + q.y * c)) * long + n * 0.012;
  let away = length(rel);
  o.at = F.view_proj * vec4f(rel * (1.0 - min(0.02, 0.03 / max(away, 0.5))), 1);
  let sun = sun_through(rel, n, away, 0.5, false);
  o.light = vec4f(ambient_from(n) + F.sun_color.rgb * sat(dot(n, F.sun.xyz)) * sun * select(0.6, 0.95, kind == 2u),
    smoothstep(life, life * 0.6, age) * smoothstep(60.0, 25.0, away));
  o.look = vec2f(f32(kind), fract(m.born * 3.7) * 50.0);
  return o;
}
@fragment fn fs(i: S) -> @location(0) vec4f {
  let d = length(i.uv); let kind = u32(i.look.x + 0.5);
  switch kind {
    case 1u: { if (d > 1.0) { discard; } let a = smoothstep(1.0, 0.55, d) * i.light.a; return vec4f(i.light.rgb * 0.92 * a, a); }
    case 2u: {
      // Either a puff of powder or, on a surface, what stuck: the rim ragged, thicker in the middle.
      if (d > 1.0) { discard; }
      let t = atan2(i.uv.y, i.uv.x);
      let rag = 0.52 + 0.26 * noise(vec2f(t * 2.2 + i.look.y, i.look.y)) + 0.22 * noise(i.uv * 6.0 + i.look.y);
      let a = smoothstep(rag, rag - 0.30, d) * i.light.a;
      return vec4f(i.light.rgb * vec3f(0.84, 0.87, 0.91) * mix(0.90, 1.05, noise(i.uv * 9.0 + i.look.y)) * a, a);
    }
    case 3u: {
      // A pit, shaded, with a pale rim.
      if (d > 1.0) { discard; }
      let rag = d + 0.22 * (noise(i.uv * 4.0 + i.look.y) - 0.5);
      let pit = smoothstep(0.62, 0.30, rag) * 0.46 * i.light.a; let rim = smoothstep(0.55, 0.72, rag) * smoothstep(1.0, 0.76, rag) * 0.5 * i.light.a;
      return vec4f(i.light.rgb * (vec3f(0.20, 0.23, 0.28) * pit + vec3f(0.90, 0.92, 0.95) * rim), pit + rim);
    }
    case 4u: {
      let waist = 1.0 - 0.24 * smoothstep(0.35, 0.0, abs(i.uv.y + 0.25));
      let sole = smoothstep(1.0, 0.72, length(vec2f(i.uv.x / waist, pow(abs(i.uv.y), 2.5)))) * smoothstep(0.02, 0.09, abs(i.uv.y + 0.32));
      let a = sole * 0.42 * i.light.a; return vec4f(i.light.rgb * vec3f(0.05, 0.05, 0.055) * a, a);
    }
    case 5u: { let a = (1.0 - i.uv.x * i.uv.x) * (0.5 - 0.5 * i.uv.y) * i.light.a; return vec4f(i.light.rgb * 0.9 * a, a); }
    default: {
      // Out of focus: soft clots at the edges, thinning and sliding as they melt.
      let edge = smoothstep(0.72, 1.30, length(i.uv * vec2f(0.95, 1.0)));
      if (edge <= 0.0) { discard; }
      let q = i.uv * vec2f(F.size.x / F.size.y, 1) * 3.4 + vec2f(i.look.y, i.look.y * 0.4 + (1.0 - i.light.a) * 0.5);
      let clot = noise(q) * 0.60 + noise(q * 2.6 + 7.0) * 0.40;
      let a = smoothstep(0.0, 0.22, clot - (0.74 - 0.38 * edge * i.light.a)) * sat(i.light.a * 1.6) * 0.85;
      return vec4f(i.light.rgb * 0.88 * a, a);
    }
  }
}
