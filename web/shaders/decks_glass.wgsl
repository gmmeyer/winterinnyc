// Panes up top (decks_build.blood): data.x 0 the observatory's, 1 the leaning walls', 2 the floor's. uv in meters.
fn surface(v: V) -> Surface {
  let n = normalize(v.normal); let p = v.uv; let pixel = max(length(dpdx(p)), length(dpdy(p)));
  let q = v.local.xz; let fp = max(length(dpdx(q)), length(dpdy(q)));
  let floor_ = v.data.x > 1.5; let out = v.data.x > 0.5;
  // Hands and noses at the height of hands and noses; frost from the foot outdoors, where the snow leans on it.
  let smear = smoothstep(0.55, 0.9, noise(p * 7.0) * 0.6 + noise(p * 2.3 + 4.0) * 0.5) * smoothstep(0.7, 1.2, p.y) * smoothstep(1.9, 1.4, p.y);
  let frost = select(0.0, smoothstep(0.17, 0.0, p.y + (fbm(p * 13.0) - 0.45) * 0.20), out && !floor_) * smoothstep(0.2, 0.7, F.weather.x);
  var open = 0.018 + 0.035 * smear + 0.26 * frost;
  var c = mix(vec3f(0.55, 0.66, 0.66), vec3f(0.82, 0.86, 0.90), frost);
  if (floor_) {
    // Trodden snow in the seams and round the rim, scuffs, a grid of dots for the soles.
        let dots = mix(0.12, smoothstep(0.30, 0.22, length(fract(q / 0.06) - 0.5)), visible(0.06, fp));
    let blown = smoothstep(0.62, 0.80, fbm(q * 1.3) + 0.25 * F.weather.y) * smoothstep(0.3, 0.8, F.weather.x);
    let seam = 1.0 - smoothstep(0.010, 0.022, min(abs(fract(q.x / 1.92 + 0.33) - 0.5) * 1.92, abs(fract(q.y / 2.05) - 0.5) * 2.05));
    open = sat(0.035 + 0.045 * dots + 0.05 * noise(q * vec2f(3.0, 11.0)) + 0.34 * blown + 0.55 * seam);
    c = mix(vec3f(0.62, 0.70, 0.70), vec3f(0.85, 0.89, 0.93), blown);
  }
  var s = plain(c, n, 0.05);
  s.open = sat(open); s.kind = K_GLASS;
  return s;
}
