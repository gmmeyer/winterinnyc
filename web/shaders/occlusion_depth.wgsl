// Half-size: how far away (m) the middle of each four pixels is, for the occlusion to look around in: much faster to
// jump about in than the full depth. Negative: twigs and bark (K_LEAF), which get a rougher look. 0: the sky.
@group(1) @binding(0) var glow_map: texture_2d<f32>;
@fragment fn fs(i: Screen) -> @location(0) vec4f {
  let px = vec2i(i.at.xy) * 2 + 1; let edge = vec2i(textureDimensions(depth_map)) - 1; let q = min(px, edge);
  let depth = textureLoad(depth_map, q, 0);
  if (depth <= 0.0) { return vec4f(0); }
  let leaf = u32(textureLoad(glow_map, q, 0).a) == K_LEAF;
  return vec4f(select(1.0, -1.0, leaf) * view_distance(depth), 0, 0, 1);
}
