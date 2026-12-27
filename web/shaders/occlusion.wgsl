// Half-size: how much of its surroundings each point sees, and the light that bounces off them (from last
// frame's picture). Horizon search with a 32-sector visibility mask (after Therrien et al. 2023), all in the
// camera's own axes: x right, y up, z toward us.
@group(1) @binding(0) var near_z: texture_2d<f32>;   // occlusion_depth.wgsl
@group(1) @binding(1) var normal_map: texture_2d<f32>;
@group(1) @binding(2) var last_picture: texture_2d<f32>;
var<private> axes: mat3x3f;   // the camera's right, up and back
fn normal_at(q: vec2i) -> vec3f {
  let t = textureLoad(normal_map, min(q * 2 + 1, vec2i(textureDimensions(normal_map)) - 1), 0); let mid = round(t.z * 255.0);
  let lo = vec2f(floor(mid / 16.0), modulo(mid, 16.0));
  return oct_unpack((round(t.xy * 255.0) * 16.0 + lo) / 4095.0 * 2.0 - 1.0) * axes;
}
fn last_at(rel: vec3f) -> vec3f {
  let p = F.prev_view_proj * vec4f(rel + F.cam_move.xyz, 1);
  let q = p.xy / p.w * vec2f(0.5, -0.5) + 0.5;
  if (any(q < vec2f(0)) || any(q > vec2f(1))) { return vec3f(0); }
  return min(textureSampleLevel(last_picture, smooth_clamp, q, 0.0).rgb, vec3f(8));
}
fn sectors(lo: f32, hi: f32) -> u32 {
  let a = u32(sat(lo) * 32.0); let n = u32(ceil(sat(hi - lo) * 32.0 - 0.01));
  return select(0u, (0xffffffffu >> (32u - min(n, 32u))) << min(a, 31u), n > 0u);
}
fn angle(y: f32, x: f32) -> f32 {   // atan2, to a thousandth
  let a = abs(x); let b = abs(y); let k = min(a, b) / max(max(a, b), 1e-9); let s = k * k;
  let r = k * (0.99997726 + s * (-0.33262347 + s * (0.19354346 + s * (-0.11643287 + s * (0.05265332 - 0.01172120 * s)))));
  let up = select(r, 0.5 * PI - r, b > a); return select(up, PI - up, x < 0.0) * select(1.0, -1.0, y < 0.0);
}
@fragment fn fs(i: Screen) -> @location(0) vec4f {
  let px = vec2i(i.at.xy); let kept = textureLoad(near_z, px, 0).r;
  if (kept == 0.0) { return vec4f(0, 0, 0, 1); }
  let size = textureDimensions(near_z); let full = vec2f(size); let leaf = kept < 0.0; let z = abs(kept);
  let m = transpose(F.clean_view_proj);   // rows
  axes = mat3x3f(m[0].xyz * F.lens.y, m[1].xyz * F.lens.z, -m[3].xyz);
  // Between texels' middles, where the depths are true; else flat walls shade themselves. Half pixel k is pixel 2k + 1.
  let to_ndc = vec2f(4.0, -4.0) * F.size.zw; let base = (vec2f(1.5, -1.5) * F.size.zw * 2.0 - vec2f(1.0, -1.0)) - F.jitter.xy;
  let ndc = (vec2f(px) * to_ndc + base) * F.lens.yz; let rel = vec3f(ndc * z, -z);
  let away = length(rel); let look = -rel / away; let n = normal_at(px);
  // Among twigs, where everything is specks, one slice and fewer steps look the same.
  let fine = F.quality.x > 1.5 && !leaf;
  let bounce = F.quality.w > 0.5; let slices = select(1, 2, fine); let steps = select(4, 6, fine);
  let reach = 2.5 + away * 0.05;  // meters
  let radius = clamp(reach / (z * F.lens.z * 2.0), 0.01, 0.35) * full.y;  // in half pixels
  let noise0 = dither(i.at.xy); let noise1 = fract(noise0 * 7.31 + 0.37);
  var seen = 0.0; var light = vec3f(0);
  for (var s = 0; s < slices; s++) {
    let a = PI * (f32(s) + noise0) / f32(slices); let dir = vec2f(cos(a), sin(a));
    // The slice's plane and the normal's angle in it.
    let side = normalize(vec3f((ndc + dir * vec2f(1, -1) * to_ndc.x * F.lens.y * 4.0) * z, -z) - rel);
    let axis = normalize(cross(side, look)); let across = cross(look, axis);
    let flat = n - axis * dot(n, axis);
    let gamma = angle(dot(flat, across), dot(flat, look));
    var mask = 0u;
    for (var half = 0; half < 2; half++) {
      let way = select(dir, -dir, half == 1);
      for (var k = 0; k < steps; k++) {
        let t = (f32(k) + noise1) / f32(steps); let q = vec2i(floor(vec2f(px) + 0.5 + way * (radius * t * t + 0.75)));
        if (any(q < vec2i(0)) || any(q >= vec2i(size))) { break; }
        let there = abs(textureLoad(near_z, q, 0).r);
        if (there == 0.0) { continue; }
        let to = vec3f((vec2f(q) * to_ndc + base) * F.lens.yz * there, -there) - rel; let len = length(to);
        if (len < 1e-3 || dot(to, n) < 0.025 * len + 0.0006 * away) { continue; }   // level with us: hides nothing
        // Things are about this thick.
        let y = dot(to, across); let x = dot(to, look);
        let h0 = (angle(y, x) - gamma) / PI + 0.5; let h1 = (angle(y, x - (0.35 + len * 0.15)) - gamma) / PI + 0.5;
        let bits = sectors(min(h0, h1), max(h0, h1)); let fresh = bits & ~mask;
        if (bounce && fresh != 0u) {
          let share = f32(countOneBits(fresh)) / 32.0;
          let facing = sat(dot(normal_at(q), -to / len) + 0.1) * sat(dot(n, to / len));
          light += last_at(axes * (rel + to)) * share * facing * 2.4;
        }
        if (len < reach * 1.5) { mask |= bits; }
      }
    }
    seen += (1.0 - f32(countOneBits(mask)) / 32.0);
  }
  return vec4f(light / f32(slices), sat(seen / f32(slices) * 1.08));
}
