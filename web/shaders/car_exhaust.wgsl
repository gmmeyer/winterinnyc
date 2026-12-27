// Exhaust hanging behind idling cars in the cold: a few soft puffs each, drifting back and up and thinning.
struct Pipe { at: vec3f, seed: f32, back: vec3f, pad: f32 }
@group(1) @binding(0) var<storage, read> pipes: array<Pipe>;
const PUFFS = 5u;
struct Puff { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) light: vec4f, @location(2) seed: f32 }
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> Puff {
  let pipe = pipes[k / PUFFS];
  let age = fract(F.cam.w * 0.55 + f32(k % PUFFS) / f32(PUFFS) + pipe.seed * 7.0);
  var p = (pipe.at - F.cam.xyz) - F.cam_frac.xyz;
  p += pipe.back * (0.1 + age * 0.9) + vec3f(F.weather.z, 0.0, F.weather.w) * age * age * 0.35 + vec3f(0.0, age * age * 0.55, 0.0);
  let size = 0.07 + age * 0.34;
  let q = vec2f(f32(i & 1u), f32(i >> 1u)) * 2.0 - 1.0;
  let center = F.view_proj * vec4f(p, 1);
  var o: Puff;
  o.at = center + vec4f(q.x * size / (F.lens.y), q.y * size / (F.lens.z), 0.0, 0.0);
  o.uv = q; o.seed = f32(k);
  var light = ambient_from(vec3f(0, 1, 0)) * 0.7 + F.sun_color.rgb * 0.12;
  let uv = center.xy / center.w * vec2f(0.5, -0.5) + 0.5;
  if (center.w > 0.0) {
    let cell = cluster_of(uv, center.w) * PER_CLUSTER;
    for (var j = 1u; j <= min(clusters[cell], 6u); j++) { let l = lamps[clusters[cell + j]]; let to = l.rel - p; light += lamp_light(l, to, dot(to, to)) * 0.25; }
  }
  let fade = smoothstep(0.0, 0.15, age) * (1.0 - age) * smoothstep(0.3, 1.2, center.w);
  o.light = vec4f(light, fade * 0.3);
  return o;
}
@fragment fn fs(i: Puff) -> @location(0) vec4f {
  let wisp = noise(i.uv * 2.3 + i.seed * 3.1) * 0.6 + 0.4 * noise(i.uv * 5.0 - i.seed);
  let d = length(i.uv) + (wisp - 0.5) * 0.7;
  let a = smoothstep(1.0, 0.2, d) * i.light.a;
  return vec4f(i.light.rgb * a, a);
}
