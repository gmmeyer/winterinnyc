// Steam off something hot and small: a cup in the hand, an urn's lid. A few soft wisps that curl as they rise and thin out.
struct Wisp { at: vec3f, size: f32, tilt: vec3f, amount: f32 }
@group(1) @binding(0) var<storage, read> wisps: array<Wisp>;
struct S { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) light: vec3f, @location(2) @interpolate(flat) look: vec3f }
const EACH = 6u;
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> S {
  let w = wisps[k / EACH];
  let j = f32(k % EACH);
  let seed = hash(vec2f(j * 7.3 + 1.0, w.size * 131.0));
  let t = fract(F.cam.w * mix(0.30, 0.42, seed) + j / f32(EACH) + seed * 0.4);
  // Up from somewhere on the surface, swaying more the higher it gets.
  let a = j * 2.4 + seed * 6.0;
  let sway = sin(vec2f(F.cam.w * 1.7 + a - t * 5.0, F.cam.w * 1.3 + a * 1.7 - t * 4.0)) * t * w.size * 0.55;
  let start = vec2f(cos(a), sin(a)) * w.size * 0.42 * seed;
  let rise = w.size * 5.2 * pow(t, 0.85);
  let p = (w.at - F.cam.xyz) - F.cam_frac.xyz + vec3f(start.x + sway.x, rise, start.y + sway.y) + vec3f(F.weather.z, 0, F.weather.w) * t * t * w.size * 0.6;
  let q = vec2f(f32(i & 1u), f32(i >> 1u)) * 2.0 - 1.0;
  let mid = F.view_proj * vec4f(p, 1);
  let r = w.size * mix(0.50, 1.35, t);
  var o: S;
  // Taller than wide, turning slowly.
  let turn = a + F.cam.w * mix(-0.5, 0.5, seed); let c = cos(turn * 0.25) ; let s = sin(turn * 0.25);
  let e = vec2f(q.x * c - q.y * s, q.x * s + q.y * c) * vec2f(r, r * 1.5);
  o.at = mid + vec4f(e / F.lens.yz, 0, 0);
  o.uv = q;
  let away = length(p);
  var light = ambient_from(vec3f(0, 1, 0)) * 0.8 + F.sun_color.rgb * 0.35 * sun_through(p, vec3f(0, 1, 0), away, 0.5, false);
  let uv = mid.xy / max(mid.w, 0.01) * vec2f(0.5, -0.5) + 0.5;
  let cell = cluster_of(uv, mid.w) * PER_CLUSTER;
  for (var h = 1u; h <= min(clusters[cell], 6u); h++) {
    let lamp = lamps[clusters[cell + h]]; let to = lamp.rel - p;
    light += lamp_light(lamp, to, dot(to, to)) * 0.6;
  }
  o.light = light;
  o.look = vec3f(seed * 40.0 + j * 9.0, t, w.amount * smoothstep(0.0, 0.18, t) * pow(1.0 - t, 1.4) * smoothstep(26.0, 14.0, away));
  return o;
}
@fragment fn fs(i: S) -> @location(0) vec4f {
  let d = dot(i.uv, i.uv);
  if (d > 1.0) { discard; }
  let q = i.uv * 1.6 + vec2f(i.look.x, i.look.x * 0.37 - i.look.y * 3.0);
  let curl = noise(q + vec2f(noise(q * 1.7) * 1.3, 0.0)) * 0.7 + noise(q * 3.1) * 0.3;
  let a = (1.0 - d) * (1.0 - d) * smoothstep(0.22, 0.78, curl) * i.look.z;
  return vec4f(i.light * a, a);
}
