@group(1) @binding(0) var source: texture_2d<f32>;
@fragment fn fs(i: Screen) -> @location(0) vec4f {
  let size = vec2f(textureDimensions(source)); let full = vec2f(textureDimensions(depth_map));
  let z = view_distance(textureLoad(depth_map, vec2i(i.uv * full), 0));
  var sum = vec4f(0); var weight = 0.0;
  for (var y = -2; y <= 2; y++) { for (var x = -2; x <= 2; x++) {
    let uv = i.uv + vec2f(f32(x), f32(y)) / size;
    let zz = view_distance(textureLoad(depth_map, vec2i(clamp(uv, vec2f(0), vec2f(0.9999)) * full), 0));
    let w = exp(-abs(zz - z) / (0.02 * z + 0.02)) * exp(-0.18 * f32(x * x + y * y));
    sum += textureSampleLevel(source, smooth_clamp, uv, 0.0) * w; weight += w;
  } }
  return sum / max(weight, 1e-4);
}
