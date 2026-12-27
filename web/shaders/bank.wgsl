// Snowbanks the plows left at the curbs. uv: 0 street side .. 1 sidewalk side, height (m).
fn bank_lumps(p: vec2f) -> f32 { return noise(p * 2.3) * 0.5 + noise(p * 6.1 + 4.0) * 0.3 + noise(p * 17.0) * 0.2; }
fn keep(v: V) -> bool {
  let edge = min(v.uv.x, 1.0 - v.uv.x) * 2.0;
  return edge * 5.0 + v.uv.y * 1.2 - 0.1 >= bank_lumps(v.world.xz) * 0.9;
}
fn surface(v: V) -> Surface {
  // Laid out along the slope, so nothing smears down the steep side.
  let lean = v.normal.xz * sign(v.normal.y + 1e-4); let p = v.world.xz - lean / max(length(lean), 0.3) * v.uv.y; let pixel = max(fwidth(p.x), fwidth(p.y)); let lumps = bank_lumps(p);
  var n = normalize(v.normal); n *= sign(n.y + 1e-4);
  let d = 0.06; let near = visible(0.25, pixel);
  let b = noise(p * 5.0) + 0.5 * noise(p * 13.0);
  let bx = noise((p + vec2f(d, 0)) * 5.0) + 0.5 * noise((p + vec2f(d, 0)) * 13.0);
  let bz = noise((p + vec2f(0, d)) * 5.0) + 0.5 * noise((p + vec2f(0, d)) * 13.0);
  let clumps = scan(M_SNOW_CLUMPS, p); let soft = scan(M_SNOW, p * 0.7);
  let tilt = clumps.slope * 0.9 + soft.slope * 0.5;
  n = normalize(n + vec3f(b - bx, 0, b - bz) * 0.8 * near + vec3f(tilt.x, 0, tilt.y));
  var c = snow_color(v.world);
  let street = 1.0 - smoothstep(0.15, 0.62, v.uv.x + (lumps - 0.5) * 0.35);
  let fresh = smoothstep(0.55, 1.0, F.weather.y);
  c = mix(c, vec3f(0.19, 0.175, 0.16), street * mix(0.4, 0.85, noise(p * 0.21 + 9.0)) * 0.8 * (1.0 - fresh * 0.8));
  let grit = step(0.80, hash(floor(p * 34.0))) * visible(0.03, pixel);
  c *= 1.0 - grit * (0.10 + 0.35 * street);
  c *= mix(0.70, 1.12, clumps.height) * mix(1.0, clumps.ao, 0.5);
  var s = plain(c, n, 0.82); s.kind = K_SNOW; s.open = 0.75;
  return s;
}
