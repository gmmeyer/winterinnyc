// See-through models, blended over the lit picture: surface().open is how much of what's behind they hide.
@fragment fn fs_glass(v0: V, @builtin(front_facing) front: bool) -> @location(0) vec4f {
  var v = v0;
  if (!front) { v.normal = -v.normal; }
  let s = surface(v); let n = s.normal; let away = length(v.rel); let look = -v.rel / away;
  let nv = sat(abs(dot(n, look))); let shine = 0.04 + 0.96 * pow(1.0 - nv, 5.0);
  let sun = sun_through(v.rel, n, away, 0.5, false);
  var light = ambient_from(n) * 0.6 + F.sun_color.rgb * sun * (0.35 + 0.65 * sat(dot(n, F.sun.xyz)));
  let uv = v.at.xy * F.size.zw; let cell = cluster_of(uv, 1.0 / v.at.w) * PER_CLUSTER;
  for (var k = 1u; k <= min(clusters[cell], 12u); k++) {
    let l = lamps[clusters[cell + k]]; let to = l.rel - v.rel; light += lamp_light(l, to, dot(to, to)) * 0.4;
  }
  let m = reflect(-look, n); let glint = pow(sat(dot(m, F.sun.xyz)), 900.0) * sun * F.sun_color.rgb * 12.0;
  let walls = sky_ambient[2].rgb * 0.16;
  let mirrored = mix(walls, sky_mirror(m, s.rough), smoothstep(0.3, 0.6, m.y)) + glint;
  let h = haze(v.rel); let cover = max(s.open, shine);
  let c = s.color * light * s.open + mirrored * shine * (1.0 - s.open * 0.5) + s.glow;
  return vec4f(c * h.a + h.rgb * cover, cover);
}
