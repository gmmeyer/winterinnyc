// A column is several soft, evolving billows. Wind moves upper billows farther from the source.
struct Jet { place: vec4f, shape: vec4f }
@group(1) @binding(0) var<storage, read> jets: array<Jet>;
struct Billow {
  @builtin(position) at: vec4f, @location(0) uv: vec2f,
  @location(1) rel: vec3f, @location(2) radiance: vec3f, @location(3) style: vec3f,
}
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> Billow {
  // The number of billows matches the quality selected in Blood.
  let layers = select(14u, 7u, F.quality.x < 0.5);
  let j = k / layers;
  let jet = jets[j];
  let base = jet.place.xyz - F.cam.xyz - F.cam_frac.xyz;
  let seed = hash(jet.place.xz);
  let t = F.cam.w;
  let phase = fract(f32(k % layers) / jet.shape.z + t * mix(0.17, 0.26, seed));
  let y = phase * jet.place.w;
  let r = jet.shape.x * (0.18 + 0.80 * pow(phase, 0.76)) * mix(0.74, 1.27, hash(vec2f(seed, f32(k % layers))));
  let angle = t * 0.70 + seed * 26.3 - phase * 9.4;
  let drift = vec2f(F.weather.z, F.weather.w) * y * (0.35 + phase * 0.49);
  let twist = vec2f(cos(angle), sin(angle)) * r * (0.15 + phase * 0.56);
  let rel = base + vec3f(drift.x + twist.x, y, drift.y + twist.y);
  let center = F.view_proj * vec4f(rel, 1);
  let q = vec2f(f32(i & 1u), f32(i >> 1u)) * 2.0 - 1.0;
  let size = r / F.lens.z;
  let pos = center + vec4f(q * size * vec2f(F.size.y / F.size.x, 1.22), 0, 0);
  let sky = ambient_from(vec3f(0, 1, 0));
  let sun = sun_through(rel, vec3f(0, 1, 0), length(rel), 0.5, false);
  let scatter = 0.52 + 0.66 * pow(sat(dot(normalize(rel), F.sun.xyz)), 3.0);
  var light = sky * 0.86 + F.sun_color.rgb * (sun * scatter);
  let uv = center.xy / max(center.w, 0.01) * vec2f(0.5, -0.5) + 0.5;
  let cell = cluster_of(uv, center.w) * PER_CLUSTER;
  for (var h = 1u; h <= min(clusters[cell], 7u); h++) {
    let lamp = lamps[clusters[cell + h]];
    let to = lamp.rel - rel;
    light += lamp_light(lamp, to, dot(to, to)) * 0.63;
  }
  let opacity = jet.shape.y * (0.24 + 0.18 * (1.0 - phase)) * smoothstep(0.0, 0.075, phase)
    * (1.0 - smoothstep(0.28, 1.0, phase)) * smoothstep(0.30, 1.1, center.w);
  return Billow(pos, q, rel, light, vec3f(seed, phase, opacity));
}
@fragment fn fs(i: Billow) -> @location(0) vec4f {
  let p = i.uv;
  let r2 = dot(p, p);
  if (r2 > 1.0) { discard; }
  let drift = vec2f(i.style.x * 29.3 - F.cam.w * 0.35, i.style.y * 1.72 + i.rel.y * 0.13);
  let n = noise(p * 2.8 + drift) * 0.64 + noise(p * 7.9 - drift * 1.77) * 0.27 + noise(p * 15.4 + drift) * 0.09;
  let inner = max(0.0, 1.0 - r2);
  let cover = inner * inner * smoothstep(0.17, 0.74, n) * i.style.z;
  let mist = haze(i.rel);
  return vec4f((i.radiance * mist.a + mist.rgb) * cover, cover);
}
