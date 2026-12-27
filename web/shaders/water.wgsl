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
  let foot = max(length(dpdx(p)), length(dpdy(p)));
  let t = F.cam.w;
  // From a tower's top the longest waves would line up into a weave.
  let calm = 1.0 - F.room.w * smoothstep(220.0, 800.0, length(v.rel));
  var tilt = vec2f(0); var rough = 0.12;
  if (!pond) {
    // Wind waves of falling size; those too small to see turn into roughness, which keeps the sun's road wide.
    var k = 0.22; var steep = 0.085; var turn = 0.4; var lost = 0.0;
    for (var o = 0; o < 7; o++) {
      let dir = vec2f(cos(turn), sin(turn)); let clear = visible(6.283 / k, foot * 2.0) * calm;
      let bend = noise(p * k * 0.13 + f32(o) * 7.0) * 5.0;
      let phase = dot(p, dir) * k + sqrt(9.81 * k) * t + bend;
      tilt += dir * cos(phase) * steep * clear * (0.5 + noise(p * k * 0.09 - f32(o)));
      lost += steep * steep * (1.0 - clear);
      k *= 1.9; steep *= 0.97; turn += 1.13 + f32(o) * 0.37;
    }
    let gust = 0.55 + 0.9 * fbm(p * 0.006 + vec2f(t * 0.01, 0));
    tilt *= gust; rough = clamp(sqrt(lost) * 1.6 * gust + 0.06, 0.06, 0.42);
  }
  var s = plain(vec3f(0.014, 0.026, 0.028), normalize(vec3f(tilt.x, 1, tilt.y)), rough);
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
