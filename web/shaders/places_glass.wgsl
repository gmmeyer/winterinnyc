// Single shop panes sit inside the opaque painted frames. Draw rear panes first.
struct Pane { place: vec4f, turn: vec4f }
@group(1) @binding(0) var<storage, read> windows: array<Pane>;
struct Glazing {
  @builtin(position) at: vec4f, @location(0) rel: vec3f,
  @location(1) normal: vec3f, @location(2) uv: vec2f,
}
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> Glazing {
  let pane = windows[k];
  let uv = vec2f(f32(i & 1u), f32(i >> 1u));
  let xy = uv - 0.5;
  let n = vec3f(pane.turn.x, 0, pane.turn.y);
  let p = pane.place.xyz - F.cam.xyz - F.cam_frac.xyz
    + vec3f(n.z, 0, -n.x) * (xy.x * pane.turn.z) + vec3f(0, xy.y * pane.place.w, 0);
  return Glazing(F.view_proj * vec4f(p, 1), p, n, uv);
}
@fragment fn fs(i: Glazing, @builtin(front_facing) front: bool) -> @location(0) vec4f {
  let n = select(i.normal, -i.normal, dot(i.rel, i.normal) > 0.0);
  let eye = normalize(i.rel);
  let nudge = (noise(i.uv * 12.0) - 0.5) * 0.009;
  let mirror = reflect(eye, normalize(n + vec3f(0, nudge, 0)));
  let fresnel = 0.039 + 0.40 * pow(1.0 - sat(dot(-eye, n)), 4.0);
  let damp = smoothstep(0.19, 0.0, i.uv.y + noise(i.uv * vec2f(38, 4)) * 0.14);
  let grain = noise(i.uv * vec2f(180, 14));
  let cover = fresnel + damp * (0.04 + 0.08 * grain);
  let sky = sky_mirror(mirror, 0.12);
  let mist = haze(i.rel);
  let color = (sky * vec3f(0.75, 0.89, 0.91) * fresnel * 1.5 + ambient_from(n) * damp * 0.10) * mist.a;
  return vec4f(color + mist.rgb * cover, cover);
}
