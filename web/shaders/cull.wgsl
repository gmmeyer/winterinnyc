// Picks which instances of a set each view sees and at what level of detail, into indirect draws.
struct Views { planes: array<array<vec4f, 6>, 5> }   // the camera, then the shadow cascades (rel space, inside > 0)
struct Set {
  count: u32, cap: u32, lods: u32, parts: u32,
  center: vec4f,           // of the model's bounding sphere (before size), radius
  far: vec4f,              // each level's farthest distance (m)
  views: u32, shadow_far: f32, detail: f32, fade: f32,   // fade, coarse: see SetSpec
  coarse: u32, args_at: u32, least: u32, pad: u32,
}
struct Inst { pos: vec3f, scale: f32, turn: vec4f, size: vec3f, seed: f32, data: vec4f }
@group(1) @binding(0) var<uniform> views: Views;
@group(1) @binding(1) var<uniform> S: Set;
@group(1) @binding(2) var<storage, read> insts: array<Inst>;
@group(1) @binding(3) var<storage, read_write> seen: array<u32>;
@group(1) @binding(4) var<storage, read_write> args: array<atomic<u32>>;  // 5 words per view, level, part
fn rotate(q: vec4f, v: vec3f) -> vec3f { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
fn show(k: u32, view: u32, level: u32) {
  let region = view * S.lods + level;
  let slot = atomicAdd(&args[S.args_at + region * S.parts * 5u + 1u], 1u);
  seen[region * S.cap + slot] = k;
  for (var part = 1u; part < S.parts; part++) { atomicAdd(&args[S.args_at + (region * S.parts + part) * 5u + 1u], 1u); }
}
// Whether all of it lies well inside a shadow cascade: then the next cascade needn't have it, since the light looks
// in the nearest one that has a place (lit.wgsl's sun_through). The room left is for cascades drawn a few frames apart.
fn covered(cascade: u32, rel: vec3f, radius: f32) -> bool {
  let room = radius + 0.2 * 0.5 * F.cascade_texel[cascade] * F.lights.w;
  for (var p = 0u; p < 4u; p++) { if (dot(views.planes[cascade + 1u][p].xyz, rel) + views.planes[cascade + 1u][p].w < room) { return false; } }
  return true;
}
@compute @workgroup_size(64) fn cull(@builtin(global_invocation_id) id: vec3u, @builtin(num_workgroups) groups: vec3u) {
  let k = id.x;
  if (k >= S.count) { return; }
  let inst = insts[k];
  if (inst.scale <= 0.0) { return; }
  let size = inst.size * inst.scale;
  let rel = (inst.pos - F.cam.xyz) - F.cam_frac.xyz + rotate(inst.turn, S.center.xyz * size);
  let radius = S.center.w * max(size.x, max(size.y, size.z));
  let away = length(rel) / S.detail;
  var level = 0u;
  while (level < S.lods && away > S.far[level]) { level++; }
  if (level >= S.lods) { return; }
  for (var view = 0u; view < S.views; view++) {
    if (view > 0u && away > S.shadow_far) { break; }
    var inside = true;
    for (var p = 0u; p < 6u; p++) { inside = inside && dot(views.planes[view][p].xyz, rel) + views.planes[view][p].w > -radius; }
    if (!inside) { continue; }
    if (view > 1u && covered(view - 2u, rel, radius)) { continue; }
    let l = select(level, max(min(level + 1u * u32(view >= S.coarse), S.lods - 1u), S.least), view > 0u);
    show(k, view, l);
    if (view == 0u && level + 1u < S.lods && away > S.far[level] * (1.0 - S.fade)) { show(k, view, level + 1u); }
  }
}
