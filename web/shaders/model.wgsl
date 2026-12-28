// Models drawn many times (trees, cars, people...), culled on the GPU (cull.wgsl). A material file defines
//   fn surface(v: V) -> Surface
// and may define
//   fn keep(v: V) -> bool                                  holes (twigs, railings)
//   fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local   shape in the model's own space, before
//                                                          the instance's size, turn and place are applied
// SHADOW (a const) is true in the shadow pass.
struct Inst {
  pos: vec3f, scale: f32,    // world position (m), overall scale
  turn: vec4f,               // quaternion
  size: vec3f, seed: f32,    // scale per axis (multiplied by scale), random 0..1
  data: vec4f,               // the material's own
}
@group(1) @binding(0) var<storage, read> insts: array<Inst>;
@group(1) @binding(1) var<storage, read> insts_before: array<Inst>;   // last frame's (moving sets), else the same
@group(1) @binding(2) var<storage, read> seen: array<u32>;
struct VIn {
  @builtin(instance_index) instance: u32, @builtin(vertex_index) index: u32,
  @location(0) p: vec3f, @location(1) n: vec4f, @location(2) uv: vec2f, @location(3) color: vec4f,
  @location(4) data: vec4f, @location(5) joints: vec4u, @location(6) weights: vec4f,
}
struct Local { p: vec3f, n: vec3f }
var<private> said: vec3f;            // what deform has to tell surface about the whole instance, in v.color.gba
var<private> drawn_cascade: u32;   // which the shadow pass is drawing
struct V {
  @builtin(position) at: vec4f,
  @location(0) world: vec3f, @location(1) rel: vec3f, @location(2) normal: vec3f,
  @location(3) uv: vec2f, @location(4) color: vec4f, @location(5) data: vec4f, @location(6) local: vec3f,
  @location(7) @interpolate(flat) inst: vec4f,    // the instance's data
  @location(8) @interpolate(flat) seed: f32,
  @location(9) now: vec4f, @location(10) before: vec4f, @location(11) local_normal: vec3f,
  @location(12) @interpolate(flat) foot: vec3f,    // the instance's own place, rel
}
fn rotate(q: vec4f, v: vec3f) -> vec3f { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
fn camera_rel(world: vec3f) -> vec3f { return (world - F.cam.xyz) - F.cam_frac.xyz; }
fn model_vertex(i: VIn) -> V {
  let inst = insts[seen[i.instance]];
  let l = deform(i, inst, F.cam.w, false);
  let size = inst.size * inst.scale;
  var v: V;
  let turned = rotate(inst.turn, l.p * size);
  v.foot = camera_rel(inst.pos);
  v.rel = v.foot + turned;
  v.world = inst.pos + turned;
  v.normal = rotate(inst.turn, normalize(l.n / size));
  v.uv = i.uv; v.color = i.color + vec4f(0, said); v.data = i.data; v.local = l.p; v.local_normal = l.n;
  v.inst = inst.data; v.seed = inst.seed;
  return v;
}
@vertex fn vs(i: VIn) -> V {
  var v = model_vertex(i);
  v.at = F.view_proj * vec4f(v.rel, 1);
  v.now = F.clean_view_proj * vec4f(v.rel, 1);
  let old = insts_before[seen[i.instance]];
  let l = deform(i, old, F.cam.w - F.cam_frac.w, true);
  let rel = camera_rel(old.pos) + F.cam_move.xyz + rotate(old.turn, l.p * old.size * old.scale);
  v.before = F.prev_view_proj * vec4f(rel, 1);
  return v;
}
@fragment fn fs(v0: V, @builtin(front_facing) front: bool) -> GOut {
  var v = v0;
  if (!keep(v)) { discard; }
  if (!front) { v.normal = -v.normal; }
  return pack_surface(surface(v), v.now, v.before);
}
