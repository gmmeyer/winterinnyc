// A triangle over the whole screen.
struct Screen { @builtin(position) at: vec4f, @location(0) uv: vec2f }
@vertex fn vs(@builtin(vertex_index) i: u32) -> Screen {
  let q = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
  return Screen(vec4f(q * 2.0 - 1.0, 0, 1), vec2f(q.x, 1.0 - q.y));
}
