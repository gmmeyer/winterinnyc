// Writes a Surface for the light pass.
struct GOut { @location(0) color: vec4f, @location(1) normal: vec4f, @location(2) glow: vec4f, @location(3) motion: vec2f }
fn pack_surface(s: Surface, now: vec4f, before: vec4f) -> GOut {
  let e = oct_pack(normalize(s.normal)) * 0.5 + 0.5;
  let q = round(e * 4095.0);  // 12 bits each over three bytes
  let hi = floor(q / 16.0); let lo = q - hi * 16.0;
  let motion = now.xy / now.w - before.xy / before.w;
  return GOut(vec4f(s.color, s.open), vec4f(hi / 255.0, (lo.x * 16.0 + lo.y) / 255.0, clamp(s.rough, 0.03, 1.0)),
    vec4f(s.glow, f32(s.kind) + sat(s.metal) * 0.9), motion);
}
