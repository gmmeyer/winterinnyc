// People's skin: up to four bones a vertex (figure.blood's Skins). An instance's data.x is its slot (people's faces
// are in the bits over it: person.wgsl). The fourth number of a bone's place is free: the face's doings (figure.Skins.face).
@group(2) @binding(0) var<storage, read> bones: array<vec4f>;   // [0]: where this frame's and the last's begin
fn skinned(i: VIn, inst: Inst, before: bool, p: vec3f, n: vec3f) -> Local {
  let first = bitcast<vec4u>(bones[0]);
  let at = select(first.x, first.y, before) + (u32(inst.data.x) & 255u) * 106u;
  var l = Local(vec3f(0), vec3f(0));
  for (var k = 0; k < 4; k++) {
    let w = i.weights[k];
    if (w <= 0.0) { continue; }
    let q = bones[at + i.joints[k] * 2u];
    l.p += (rotate(q, p) + bones[at + i.joints[k] * 2u + 1u].xyz) * w;
    l.n += rotate(q, n) * w;
  }
  return l;
}
