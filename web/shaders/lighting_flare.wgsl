// Light in the air when the big tree is lit: a soft halo round the star with a few long rays, and the wave's own glow as it
// climbs. Added over the picture; each is a card that faces the camera.
struct Flare { at: vec3f, size: f32, color: vec3f, rays: f32 }
@group(1) @binding(0) var<storage, read> flares: array<Flare>;
struct S { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) @interpolate(flat) color: vec3f, @location(2) @interpolate(flat) look: vec2f }
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> S {
  let w = flares[k];
  let p = (w.at - F.cam.xyz) - F.cam_frac.xyz;
  let q = vec2f(f32(i & 1u), f32(i >> 1u)) * 2.0 - 1.0;
  // A little nearer than what shines, so boughs don't cut it off at the middle.
  let mid = F.view_proj * vec4f(p * (1.0 - min(1.6 / max(length(p), 2.0), 0.4)), 1);
  var o: S;
  o.at = mid + vec4f(q * w.size / F.lens.yz, 0, 0);
  o.uv = q; o.color = w.color; o.look = vec2f(w.rays, length(p));
  return o;
}
@fragment fn fs(i: S) -> @location(0) vec4f {
  let d = length(i.uv);
  if (d > 1.0) { discard; }
  let edge = (1.0 - d) * (1.0 - d);
  var a = edge * (0.10 + 0.05 / (d * d * 6.0 + 0.05));
  if (i.look.x > 0.0) {
    let t = atan2(i.uv.y, i.uv.x);
    // Eight rays, every other one shorter, that shimmer slowly.
    let long = pow(abs(cos(t * 2.0)), 90.0); let short = pow(abs(cos(t * 2.0 + 1.5708)), 140.0) * 0.45;
    let live = 0.86 + 0.14 * sin(F.cam.w * 2.1 + t * 3.0);
    a += (long + short) * edge * edge * 0.55 * i.look.x * live;
  }
  return vec4f(i.color * a, 0.0);
}
