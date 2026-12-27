// Averages frames into a steady picture, drawn at the canvas's own size.
@group(1) @binding(0) var now_map: texture_2d<f32>;
@group(1) @binding(1) var last_picture: texture_2d<f32>;
@group(1) @binding(2) var motion_map: texture_2d<f32>;
fn squash(c: vec3f) -> vec3f { return c / (1.0 + luma(c)); }
fn unsquash(c: vec3f) -> vec3f { return c / max(1.0 - luma(c), 1e-3); }
fn last_sharp(uv: vec2f) -> vec3f {  // Catmull-Rom in five reads
  let size = vec2f(textureDimensions(last_picture)); let p = uv * size; let c = floor(p - 0.5) + 0.5; let f = p - c;
  let w0 = f * (-0.5 + f * (1.0 - 0.5 * f)); let w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
  let w2 = f * (0.5 + f * (2.0 - 1.5 * f)); let w3 = f * f * (-0.5 + 0.5 * f); let w12 = w1 + w2;
  let p0 = (c - 1.0) / size; let p12 = (c + w2 / w12) / size; let p3 = (c + 2.0) / size;
  var s = vec4f(textureSampleLevel(last_picture, smooth_clamp, vec2f(p12.x, p0.y), 0.0).rgb, 1) * (w12.x * w0.y);
  s += vec4f(textureSampleLevel(last_picture, smooth_clamp, vec2f(p0.x, p12.y), 0.0).rgb, 1) * (w0.x * w12.y);
  s += vec4f(textureSampleLevel(last_picture, smooth_clamp, p12, 0.0).rgb, 1) * (w12.x * w12.y);
  s += vec4f(textureSampleLevel(last_picture, smooth_clamp, vec2f(p3.x, p12.y), 0.0).rgb, 1) * (w3.x * w12.y);
  s += vec4f(textureSampleLevel(last_picture, smooth_clamp, vec2f(p12.x, p3.y), 0.0).rgb, 1) * (w12.x * w3.y);
  return max(s.rgb / s.a, vec3f(0));
}
@fragment fn fs(i: Screen) -> @location(0) vec4f {
  let size = F.size.xy; let uv = i.uv; let at = (uv + F.jitter.xy * vec2f(0.5, -0.5)) * size;  // where this spot was drawn
  let mid = vec2i(floor(at));
  var sum = vec4f(0); var mean = vec3f(0); var square = vec3f(0); var nearest = 0.0; var where_near = mid;
  let phone = F.quality.x < 0.5; var reads = 0.0;
  for (var y = -1; y <= 1; y++) { for (var x = -1; x <= 1; x++) {
    if (phone && x * y != 0) { continue; }   // a cross will do
    reads += 1.0;
    let q = clamp(mid + vec2i(x, y), vec2i(0), vec2i(size) - 1);
    let c = squash(min(textureLoad(now_map, q, 0).rgb, vec3f(200)));
    let d = vec2f(q) + 0.5 - at; let w = exp(-2.2 * dot(d, d));
    sum += vec4f(c, 1) * w; mean += c; square += c * c;
    let z = textureLoad(depth_map, q, 0); if (z > nearest) { nearest = z; where_near = q; }
  } }
  let now = sum.rgb / sum.a; mean /= reads; let spread = sqrt(max(square / reads - mean * mean, vec3f(0)));
  var motion = textureLoad(motion_map, where_near, 0).xy;
  if (nearest <= 0.0) {
    let dir = rel_at(uv, 1e-6); let a = F.clean_view_proj * vec4f(dir, 1); let b = F.prev_view_proj * vec4f(dir, 1);
    motion = a.xy / a.w - b.xy / b.w;
  }
  let was = uv - motion * vec2f(0.5, -0.5);
  if (any(was < vec2f(0)) || any(was > vec2f(1)) || F.cam_move.w < 2.0) { return vec4f(unsquash(now), 1); }
  let speed = length(motion * F.out_size.xy);
  let width = mix(1.35, 0.9, sat(speed / 20.0));
  let old = clamp(squash(last_sharp(was)), mean - spread * width, mean + spread * width);
  let keep = mix(0.94, 0.86, sat(speed / 30.0));
  return vec4f(unsquash(mix(now, old, keep)), 1);
}
