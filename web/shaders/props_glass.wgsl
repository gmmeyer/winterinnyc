// Shelters' panes: open is how much they hide (model_glass.wgsl). Grimy and frosted from the bottom, etched dots at eye level.
fn surface(v: V) -> Surface {
  let n = normalize(v.normal); let p = v.uv + v.seed * 11.0; let pixel = max(length(dpdx(p)), length(dpdy(p)));
  let smear = noise(p * vec2f(1.6, 0.7)) * 0.6 + noise(p * vec2f(9.0, 3.0)) * 0.4;
  let height = min(v.uv.y, 3.0);
  let frost = smoothstep(0.75, 0.0, height * 1.5 + (fbm(p * 5.0) - 0.45) * 1.6) * smoothstep(0.2, 0.7, F.weather.x);
  let stuck = 0.7 * smoothstep(0.70, 0.86, fbm(p * 4.0 + 9.0) + 0.16 * F.weather.y) * smoothstep(0.3, 0.8, F.weather.x);
  let dots = mix(0.28, smoothstep(0.33, 0.27, length(fract(p / 0.04) - 0.5)), visible(0.04, pixel)) * band(v.uv.y, 1.28, 1.42, pixel);
  let edge = 1.0 - smoothstep(0.0, 0.012, v.uv.y);
  let snow = max(frost * 0.85, stuck);
  var s = plain(mix(vec3f(0.30, 0.36, 0.35), vec3f(0.80, 0.84, 0.88), sat(snow + dots)), n, mix(0.05, 0.6, snow));
  s.open = sat(0.05 + 0.07 * smear + 0.5 * dots + 0.85 * snow + edge * 0.4); s.kind = K_GLASS;
  return s;
}
