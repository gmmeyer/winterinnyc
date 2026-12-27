// Paper snow let down from above the stage, lit by whatever lights the dancers. show: the stage's middle (world), how much 0..1; its
// half size, how long it has fallen (s).
struct Fall { at: vec3f, much: f32, half: vec3f, since: f32, color: vec4f }
@group(1) @binding(0) var<storage, read> falls: array<Fall>;
struct S { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) light: vec3f, @location(2) @interpolate(flat) cover: f32 }
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> S {
  let f = falls[0]; let id = f32(k);
  let r = vec3f(hash(vec2f(id, 1.0)), hash(vec2f(id, 2.0)), hash(vec2f(id, 3.0)));
  let speed = mix(0.75, 1.25, r.y);
  let fallen = f.since * speed + r.x * 0.0; let lap = 2.0 * f.half.y;
  let y0 = r.z * lap + fallen; let y = lap - modulo(y0, lap);
  // The first ones come from the top; the last ones still fall when it's shut off.
  let sway = vec2f(sin(f.since * mix(1.1, 2.1, r.x) + id), cos(f.since * mix(0.9, 1.7, r.z) + id * 1.7)) * 0.13;
  let p = f.at + vec3f((r.x * 2.0 - 1.0) * f.half.x + sway.x, y, (hash(vec2f(id, 4.0)) * 2.0 - 1.0) * f.half.z + sway.y);
  let rel = (p - F.cam.xyz) - F.cam_frac.xyz; let mid = F.view_proj * vec4f(rel, 1);
  let q = vec2f(f32(i & 1u), f32(i >> 1u)) * 2.0 - 1.0;
  // Never thinner than most of a pixel: fainter instead.
  let least = 0.8 * mid.w * F.lens.z * F.size.w; let size = 0.019 * mix(0.7, 1.4, r.y); let drawn = max(size, least);
  let spin = f.since * mix(2.0, 5.0, r.z) + id; let flat_ = mix(0.35, 1.0, abs(sin(spin)));
  let c = cos(id + spin * 0.3); let s = sin(id + spin * 0.3); let e = vec2f(q.x, q.y * flat_);
  var o: S;
  o.at = mid + vec4f(vec2f(e.x * c - e.y * s, e.x * s + e.y * c) * drawn / F.lens.yz, 0, 0);
  if (id >= f.much * 6000.0 || y0 < f.half.y * 0.0) { o.at = vec4f(0, 0, -1, 1); }
  o.uv = q; o.light = f.color.rgb * mix(0.6, 1.3, r.x); o.cover = (size * size) / (drawn * drawn) * 0.9 * smoothstep(0.0, 0.25, y);
  return o;
}
@fragment fn fs(i: S) -> @location(0) vec4f {
  let a = smoothstep(1.0, 0.5, dot(i.uv, i.uv)) * i.cover;
  if (a <= 0.003) { discard; }
  return vec4f(i.light * a, a);
}
