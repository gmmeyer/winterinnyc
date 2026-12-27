@group(1) @binding(0) var source: texture_2d<f32>;
@fragment fn down(i: Screen) -> @location(0) vec4f {  // 13 reads (Jimenez)
  let t = 1.0 / vec2f(textureDimensions(source));
  var c = textureSampleLevel(source, smooth_clamp, i.uv, 0.0).rgb * 0.125;
  for (var k = 0; k < 4; k++) {
    let s = vec2f(f32(k & 1) * 2.0 - 1.0, f32(k >> 1) * 2.0 - 1.0);
    c += textureSampleLevel(source, smooth_clamp, i.uv + s * t, 0.0).rgb * 0.125;
    c += textureSampleLevel(source, smooth_clamp, i.uv + s * t * 2.0, 0.0).rgb * 0.03125;
    c += textureSampleLevel(source, smooth_clamp, i.uv + select(vec2f(s.x, 0), vec2f(0, s.x), k > 1) * t * 2.0, 0.0).rgb * 0.0625;
  }
  return vec4f(min(c, vec3f(60)), 1);
}
@fragment fn up(i: Screen) -> @location(0) vec4f {
  let t = 1.0 / vec2f(textureDimensions(source)); var c = vec3f(0);
  for (var y = -1; y <= 1; y++) { for (var x = -1; x <= 1; x++) {
    c += textureSampleLevel(source, smooth_clamp, i.uv + vec2f(f32(x), f32(y)) * t, 0.0).rgb * f32((2 - abs(x)) * (2 - abs(y))) / 16.0;
  } }
  return vec4f(c * 0.85, 1);
}
