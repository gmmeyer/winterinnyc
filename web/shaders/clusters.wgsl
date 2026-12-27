// Which lamps reach each cell of the view (16 x 9 across, 24 deep).
struct Lamp { rel: vec3f, reach: f32, color: vec3f, cone: f32, dir: vec3f, soft: f32 }
@group(1) @binding(0) var<storage, read> lamps: array<Lamp>;
@group(1) @binding(1) var<storage, read_write> clusters: array<u32>;
@group(1) @binding(2) var<uniform> basis: array<vec4f, 3>;  // the camera's right, up, back
const CX = 16u; const CY = 9u; const CZ = 24u; const PER_CLUSTER = 32u;
@compute @workgroup_size(16, 9, 1) fn assign(@builtin(global_invocation_id) id: vec3u) {
  let near = exp2((f32(id.z) - F.lights.z) / F.lights.y); let far = exp2((f32(id.z) + 1.0 - F.lights.z) / F.lights.y);
  let a = (vec2f(id.xy) / vec2f(f32(CX), f32(CY)) * 2.0 - 1.0) * vec2f(1, -1) * F.lens.yz;
  let b = (vec2f(id.xy + 1u) / vec2f(f32(CX), f32(CY)) * 2.0 - 1.0) * vec2f(1, -1) * F.lens.yz;
  let lo = min(min(a * near, b * near), min(a * far, b * far)); let hi = max(max(a * near, b * near), max(a * far, b * far));
  let start = ((id.z * CY + id.y) * CX + id.x) * PER_CLUSTER;
  var n = 0u;
  for (var k = 0u; k < u32(F.lights.x) && n < PER_CLUSTER - 1u; k++) {
    let l = lamps[k];
    let p = vec3f(dot(l.rel, basis[0].xyz), dot(l.rel, basis[1].xyz), -dot(l.rel, basis[2].xyz));
    let q = clamp(p, vec3f(lo, select(near, 0.0, id.z == 0u)), vec3f(hi, far));
    if (dot(p - q, p - q) < l.reach * l.reach) { n++; clusters[start + n] = k; }
  }
  clusters[start] = n;
}
