// The city's own meshes (packed chunks): vertex stages for the surfaces and shadow passes. A material file
// beside this one defines  fn surface(v: V) -> Surface  and may define  fn keep(v: V) -> bool  (holes).
struct Chunk { rel: vec3f, quantum: f32, world: vec3f, sink: f32 }
@group(1) @binding(0) var<storage, read> chunks: array<Chunk>;
struct VIn { @builtin(instance_index) chunk: u32, @location(0) p: vec4u, @location(1) uv: vec2f, @location(2) uv2: vec2f }
struct V {
  @builtin(position) at: vec4f,
  @location(0) world: vec3f, @location(1) rel: vec3f, @location(2) normal: vec3f,
  @location(3) uv: vec2f, @location(4) uv2: vec2f, @location(5) @interpolate(flat) code: vec2f,  // uv2 of one corner
  @location(6) now: vec4f, @location(7) before: vec4f,
  @location(8) wall: vec4f, // blocked sky, canyon height, second and third moments along the wall or up
  @location(9) frontage: vec2f, // chord between the two ends of a storefront
  @location(10) @interpolate(flat) endpoint: vec2f,
}
fn unpack_normal(w: u32) -> vec3f {
  return oct_unpack(vec2f(f32(extractBits(i32(w), 0u, 8u)), f32(extractBits(i32(w), 8u, 8u))) / 127.0);
}
fn city_vertex(i: VIn) -> V {
  let c = chunks[i.chunk];
  let p = vec3f(i.p.xyz) * c.quantum;
  var v: V;
  v.rel = c.rel + p; v.world = c.world + p; v.normal = unpack_normal(i.p.w);
  v.rel.y -= c.sink;
  v.uv = i.uv; v.uv2 = i.uv2; v.code = i.uv2;
  return v;
}
@vertex fn vs(i: VIn) -> V {
  var v = city_vertex(i);
  // shade.py packs two independent quantities. Unpack before interpolation so a change
  // in reach across the face doesn't also make sixteen stripes of shadow.
  let sky = floor(i.uv2.y / 64.0);
  let reach = floor(sky / 16.0);
  // Sign walls need their width for the panel layout. Other walls need their
  // height for the cornice. Both can be inferred from the same two moments.
  let flags = u32(i.uv2.x + 0.5)/64u;
  let signs = (flags & 256u) != 0u;
  let h = select(i.uv.y + 1.0, i.uv.x, signs || flags/8192u==1u); // stair widths start at zero too
  v.wall = vec4f((sky - reach * 16.0) / 15.0, 8.0 * exp2((reach - 1.0) * 0.68), h*h, h*h*h);
  // Encode U periodically to avoid cancellation on short fronts thousands of
  // metres from the origin. Interpolation gives a straight chord in the fragment.
  if ((flags & 2u) != 0u) {
    v.frontage = vec2f(cos(i.uv.x * 0.025), sin(i.uv.x * 0.025));
    v.endpoint = v.frontage;
  }
  v.at = F.view_proj * vec4f(v.rel, 1);
  v.now = F.clean_view_proj * vec4f(v.rel, 1);
  v.before = F.prev_view_proj * vec4f(v.rel + F.cam_move.xyz, 1);
  return v;
}
@fragment fn fs(v: V) -> GOut {
  if (!keep(v)) { discard; }
  return pack_surface(surface(v), v.now, v.before);
}
