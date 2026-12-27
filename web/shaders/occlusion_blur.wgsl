@group(1) @binding(0) var near_z: texture_2d<f32>;
@group(1) @binding(1) var source: texture_2d<f32>;
const NEAR = array<f32, 5>(1.0, 0.8353, 0.6977, 0.4868, 0.4066);   // exp(-0.18 r^2) for r^2 = 0, 1, 2, 4, 5
@fragment fn fs(i: Screen) -> @location(0) vec4f {
  let px = vec2i(i.at.xy); let edge = vec2i(textureDimensions(near_z)) - 1;
  let z = abs(textureLoad(near_z, px, 0).r); let k = 1.0 / (0.02 * z + 0.02);
  var sum = vec4f(0); var weight = 0.0;
  // A square of five without its corners.
  for (var y = -2; y <= 2; y++) { for (var x = -2; x <= 2; x++) {
    let r = x * x + y * y; if (r > 5) { continue; }
    let q = clamp(px + vec2i(x, y), vec2i(0), edge);
    let w = exp(-abs(abs(textureLoad(near_z, q, 0).r) - z) * k) * NEAR[min(r, 3) + select(0, 1, r == 5)];
    sum += textureLoad(source, q, 0) * w; weight += w;
  } }
  return sum / max(weight, 1e-4);
}
