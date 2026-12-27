// Facades, first cut: walls by material, punched windows, snow on roofs. (Being replaced by the full painter.)
fn surface(v: V) -> Surface {
  let word = u32(v.code.x + 0.5); let kind = word % 64u; let flags = word / 64u;
  let n = normalize(v.normal); let foot = max(fwidth(v.uv), vec2f(1e-4));
  let sky = floor(v.code.y / 64.0) / 15.0; let low = modulo(v.uv2.y, 64.0);
  let floor_h = max(floor(modulo(v.code.y, 64.0)) / 10.0, 2.6); let seed = fract(v.code.y);
  let brick = scan(i32(seed * 3.99), v.uv);
  var s = plain(mix(vec3f(0.30, 0.13, 0.09), vec3f(0.52, 0.46, 0.38), seed), n, 0.85);
  s.color *= brick.tint;
  if ((flags & 1u) != 0u || n.y > 0.5) { s.color = vec3f(0.2); }
  else if (v.uv.y > 0.0) {
    let cell = vec2f(v.uv.x / 2.6, v.uv.y / floor_h); let f = foot / vec2f(2.6, floor_h);
    let w = band(fract(cell.x), 0.28, 0.72, f.x) * band(fract(cell.y), 0.25, 0.78, f.y);
    s.color = mix(s.color, vec3f(0.03), w); s.rough = mix(s.rough, 0.08, w); if (w > 0.5) { s.kind = K_GLASS; }
    s.glow = vec3f(1.0, 0.72, 0.42) * w * step(0.62, hash(floor(cell) + floor(seed * 100.0))) * F.sun_color.w * 0.5;
  }
  let snow = snow_amount(n, v.world, 1.0);
  s.color = mix(s.color, snow_color(v.world), snow); s.rough = mix(s.rough, 0.85, snow); if (snow > 0.5) { s.kind = K_SNOW; }
  return s;
}
