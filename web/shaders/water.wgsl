// Rivers and lakes: cold gray water, with pancake ice along the shores and frozen, snowed-over ponds.
fn floes(p: vec2f) -> vec2f {  // distance to the nearest floe's rim, its number
  let c = floor(p); var best = 9.0; var second = 9.0; var id = 0.0;
  for (var j = -1; j <= 1; j++) { for (var i = -1; i <= 1; i++) {
    let q = c + vec2f(f32(i), f32(j)); let o = q + 0.5 + (vec2f(hash(q), hash(q + 17.0)) - 0.5) * 0.8;
    let d = length(p - o); if (d < best) { second = best; best = d; id = hash(q + 41.0); } else if (d < second) { second = d; }
  } }
  return vec2f(second - best, id);
}
fn surface(v: V) -> Surface {
  let p = v.world.xz; let pond = v.world.y > 1.5;   // sea level water is the rivers
  let t = F.cam.w; let near = visible(3.0, max(fwidth(p.x), fwidth(p.y)));
  var tilt = vec2f(0);
  if (!pond) {
    let d = 0.4; let a = p * 0.23 + vec2f(t * 0.25, t * 0.11); let b = p * 0.61 - vec2f(t * 0.31, -t * 0.2);
    let h = noise(a) + 0.5 * noise(b);
    tilt = vec2f(h - noise(a + vec2f(d, 0)) - 0.5 * noise(b + vec2f(d, 0)), h - noise(a + vec2f(0, d)) - 0.5 * noise(b + vec2f(0, d))) * 0.35 * near;
  }
  var s = plain(vec3f(0.018, 0.028, 0.030), normalize(vec3f(tilt.x, 1, tilt.y)), 0.12);
  let drift = p + vec2f(-0.08, 0.2) * t;
  let f = floes(select(drift / 5.5, p / 30.0, pond));
  let pack = select(smoothstep(0.52, 0.72, fbm(drift * 0.006 + 3.0)), 1.0, pond);
  let ice = select(smoothstep(0.05, 0.12, f.x) * step(1.0 - pack * 0.85, f.y), 1.0, pond) * F.weather.x;
  let swept = select(0.0, smoothstep(0.62, 0.72, fbm(p * 0.05)), pond);
  s.color = mix(s.color, mix(snow_color(v.world) * 0.92, vec3f(0.28, 0.36, 0.40), swept), ice);
  s.rough = mix(s.rough, mix(0.85, 0.18, swept), ice); s.normal = normalize(mix(s.normal, vec3f(0, 1, 0), ice));
  if (ice > 0.5 && swept < 0.5) { s.kind = K_SNOW; }
  return s;
}
