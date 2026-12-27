// Paint on the streets, worn and half under slush. uv: along and across each strip (m).
fn paint(v: V) -> f32 {
  let kind = i32(v.code.x + 0.5); let f = max(fwidth(v.uv), vec2f(1e-4));
  var a = 1.0;
  if (kind == 11) { a = band(abs(v.uv.y), 0.08, 0.19, f.y); }
  if (kind == 12) { a = stripes(v.uv.x / 12.0, 0.25, f.x / 12.0); }
  if (kind == 13) { a = stripes(v.uv.y / 1.2, 0.5, f.y / 1.2); }
  let worn = noise(v.world.xz * 1.7) * 0.5 + noise(v.world.xz * 9.0) * 0.5;
  return a * smoothstep(0.18, 0.5, worn) * (1.0 - smoothstep(0.1, 0.5, road_snow(v.world.xz) * F.weather.x)) * (1.0 - smoothstep(0.5, 0.9, F.weather.y));
}
fn keep(v: V) -> bool { return paint(v) > dither(v.at.xy) * 0.96 + 0.02; }
fn surface(v: V) -> Surface {
  let yellow = i32(v.code.x + 0.5) == 11;
  let grain = scan(M_ASPHALT, v.world.xz);
  let n = normalize(normalize(v.normal) + vec3f(grain.slope.x, 0, grain.slope.y) * 0.5);
  return plain(select(vec3f(0.55, 0.55, 0.53), vec3f(0.55, 0.33, 0.045), yellow) * grain.tint, n, 0.6);
}
