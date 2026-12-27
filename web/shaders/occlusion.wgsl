// Half-size: how much of its surroundings each point sees, and the light that bounces off them (from last
// frame's picture). Horizon search with a 32-sector visibility mask (after Therrien et al. 2023).
@group(1) @binding(0) var normal_map: texture_2d<f32>;
@group(1) @binding(1) var last_picture: texture_2d<f32>;
fn normal_at(p: vec2i) -> vec3f {
  let t = textureLoad(normal_map, p, 0); let mid = round(t.z * 255.0);
  let lo = vec2f(floor(mid / 16.0), modulo(mid, 16.0));
  return oct_unpack((round(t.xy * 255.0) * 16.0 + lo) / 4095.0 * 2.0 - 1.0);
}
fn last_at(uv: vec2f, rel: vec3f) -> vec3f {
  let p = F.prev_view_proj * vec4f(rel + F.cam_move.xyz, 1);
  let q = p.xy / p.w * vec2f(0.5, -0.5) + 0.5;
  if (any(q < vec2f(0)) || any(q > vec2f(1))) { return vec3f(0); }
  return min(textureSampleLevel(last_picture, smooth_clamp, q, 0.0).rgb, vec3f(8));
}
fn sectors(lo: f32, hi: f32) -> u32 {
  let a = u32(sat(lo) * 32.0); let n = u32(ceil(sat(hi - lo) * 32.0 - 0.01));
  return select(0u, (0xffffffffu >> (32u - min(n, 32u))) << min(a, 31u), n > 0u);
}
@fragment fn fs(i: Screen) -> @location(0) vec4f {
  let full = vec2f(textureDimensions(depth_map));
  let px = vec2i(i.uv * full); let depth = textureLoad(depth_map, px, 0);
  if (depth <= 0.0) { return vec4f(0, 0, 0, 1); }
  // Everything is measured between texels' middles, where the depths are true; else flat walls shade themselves.
  let home = (vec2f(px) + 0.5) / full; let rel = rel_at(home, depth); let away = length(rel); let look = -rel / away; let n = normal_at(px);
  let bounce = F.quality.w > 0.5; let slices = select(1, 2, F.quality.x > 1.5); let steps = select(4, 7, F.quality.x > 1.5);
  let reach = 2.5 + away * 0.05;  // meters
  let radius = clamp(reach / (view_distance(depth) * F.lens.z * 2.0) , 0.01, 0.35);  // share of the screen's height
  let noise0 = dither(i.at.xy); let noise1 = fract(noise0 * 7.31 + 0.37);
  var seen = 0.0; var light = vec3f(0);
  for (var s = 0; s < slices; s++) {
    let a = PI * (f32(s) + noise0) / f32(slices);
    let dir = vec2f(cos(a), sin(a) * full.x / full.y) * radius * vec2f(full.y / full.x, full.y / full.x);
    // The slice's plane and the normal's angle in it.
    let side = normalize(rel_at(home + dir * 0.02, depth) - rel);
    let axis = normalize(cross(side, look)); let across = cross(look, axis);
    let flat = n - axis * dot(n, axis); let flat_len = max(length(flat), 1e-3);
    let gamma = atan2(dot(flat, across), dot(flat, look));
    var mask = 0u;
    for (var half = 0; half < 2; half++) {
      let way = select(1.0, -1.0, half == 1);
      for (var k = 0; k < steps; k++) {
        let t = (f32(k) + noise1) / f32(steps); let step = dir * way * t * t; let uv0 = home + step + normalize(step * full) * 1.5 / full;
        if (any(uv0 < vec2f(0)) || any(uv0 >= vec2f(1))) { break; }
        let q = vec2i(uv0 * full); let uv = (vec2f(q) + 0.5) / full; let d = textureLoad(depth_map, q, 0);
        if (d <= 0.0) { continue; }
        let to = rel_at(uv, d) - rel; let len = length(to);
        if (len < 1e-3 || dot(to, n) < 0.025 * len + 0.0006 * away) { continue; }   // level with us: hides nothing
        let behind = to - look * (0.35 + len * 0.15);   // things are about this thick
        var h0 = atan2(dot(to, across), dot(to, look)); var h1 = atan2(dot(behind, across), dot(behind, look));
        h0 = (h0 - gamma) / PI + 0.5; h1 = (h1 - gamma) / PI + 0.5;
        let bits = sectors(min(h0, h1), max(h0, h1)); let fresh = bits & ~mask;
        let fade = sat(1.0 - len / (reach * 2.0));
        if (bounce && fresh != 0u) {
          let share = f32(countOneBits(fresh)) / 32.0;
          let facing = sat(dot(normal_at(q), -to / len) + 0.1) * sat(dot(n, to / len));
          light += last_at(uv, rel + to) * share * facing * 2.4;
        }
        if (fade > 0.25) { mask |= bits; }
      }
    }
    seen += (1.0 - f32(countOneBits(mask)) / 32.0);
  }
  return vec4f(light / f32(slices), sat(seen / f32(slices) * 1.08));
}
