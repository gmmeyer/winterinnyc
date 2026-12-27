@group(3) @binding(0) var<uniform> cascade: vec4u;
@vertex fn vs_shadow(i: VIn) -> V {
  drawn_cascade = cascade.x;
  var v = model_vertex(i);
  v.at = F.cascades[cascade.x] * vec4f(v.rel, 1);
  return v;
}
@fragment fn fs_shadow(v: V) { if (!keep(v)) { discard; } }
