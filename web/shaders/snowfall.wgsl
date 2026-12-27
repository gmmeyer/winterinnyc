// Falling snow: flakes in a box that wraps around the camera.
struct Flake { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) light: vec4f, @location(2) rel: vec3f }
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> Flake {
  let r = vec3f(hash(vec2f(f32(k), 1.0)), hash(vec2f(f32(k), 2.0)), hash(vec2f(f32(k), 3.0)));
  let layer = k % 3u; let box = select(select(48.0, 22.0, layer == 1u), 9.0, layer == 0u);
  let t = F.cam.w; let speed = 0.9 + 0.7 * r.y;
  var p = r * box + vec3f(F.weather.z, -speed, F.weather.w) * t;
  p += vec3f(sin(t * (0.7 + r.x) + r.z * 40.0), 0, cos(t * (0.6 + r.z) + r.x * 40.0)) * 0.25;
  let cam = F.cam.xyz + F.cam_frac.xyz;
  p = fract((p - cam) / box + 0.5) * box - box * 0.5;
  let away = length(p); let fade = smoothstep(box * 0.5, box * 0.4, away) * smoothstep(0.7, 2.2, away);
  let q = vec2f(f32(i & 1u), f32(i >> 1u)) * 2.0 - 1.0;
  let center = F.view_proj * vec4f(p, 1);
  // At least about a pixel, fainter instead of smaller.
  let want = (0.007 + 0.011 * r.x * r.x) / max(center.w, 0.1) / F.lens.z; let least = 0.9 / F.size.y;
  let size = max(want, least);
  var o: Flake;
  // Blurred along its fall, as by an eye or a shutter (1/60 s), and thinner for it.
  let next = F.view_proj * vec4f(p + (vec3f(F.weather.z, -speed, F.weather.w)) * 0.012, 1);
  let way = (next.xy / max(next.w, 0.1) - center.xy / max(center.w, 0.1)) * vec2f(F.size.x / F.size.y, 1); let far = length(way);
  let along = select(vec2f(0, 1), way / far, far > 1e-5); let long = 1.0 + min(0.5 * far / size, 4.0);
  let spread = (vec2f(along.y, -along.x) * q.x + along * q.y * long) * size;
  o.at = center + vec4f(spread * vec2f(F.size.y / F.size.x, 1) * center.w, 0, 0);
  o.uv = q; o.rel = p;
  let sun = sun_through(p, vec3f(0, 1, 0), away, 0.5, false);
  var light = ambient_from(vec3f(0, 1, 0)) * 0.85 + F.sun_color.rgb * 0.5 * sun * (1.0 + 2.0 * pow(sat(dot(normalize(p), F.sun.xyz)), 6.0));
  let uv = center.xy / center.w * vec2f(0.5, -0.5) + 0.5; let cell = cluster_of(uv, center.w) * PER_CLUSTER;
  for (var j = 1u; j <= min(clusters[cell], 8u); j++) { let l = lamps[clusters[cell + j]]; let to = l.rel - p; light += lamp_light(l, to, dot(to, to)) * 0.5; }
  o.light = vec4f(light, fade * min(want / least, 1.0) / sqrt(long));
  if (hash(vec2f(f32(k), 9.0)) > F.weather.y || in_room(p)) { o.at = vec4f(0, 0, -1, 0); }
  return o;
}
@fragment fn fs(i: Flake) -> @location(0) vec4f {
  let d = length(i.uv); if (d > 1.0) { discard; }
  let a = (1.0 - d * d) * i.light.a * 0.9;
  return vec4f(i.light.rgb * a, a);
}
