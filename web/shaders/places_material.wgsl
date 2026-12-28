// What blades left all day: long shallow curves, each fading in and out within its own patch of ice.
fn blade_cuts(t: vec2f, fp: f32) -> f32 {
  let near = visible(0.05, fp); if (near <= 0.0) { return 0.0; }
  var sum = 0.0; let wide = max(0.0035, fp * 0.8);
  for (var k = 0; k < 6; k++) {
    let o = f32(k); let g = (t + vec2f(o * 0.731, o * 1.317)) / (1.5 + 0.17 * o); let id = floor(g) + o * 57.0; let q = (g - floor(g) - 0.5) * 2.0;
    let h = vec3f(hash(id), hash(id + 19.7), hash(id + 41.3)); let a = h.x * 6.2832; let d = vec2f(cos(a), sin(a)); let bend = 1.6 + 7.0 * h.y;
    let off = abs(length(q - d * (bend + (h.z - 0.5) * 0.8)) - bend) * (0.75 + 0.085 * o);
    sum += (1.0 - smoothstep(0.4, 1.4, off / wide)) * smoothstep(0.98, 0.55, length(q)) * (0.45 + 0.55 * h.z);
  }
  return min(sum, 1.0) * min(0.0035 / wide * 1.6, 1.0) * near;
}
// Vertex paint is sRGB. data is finish, roughness, metalness, and exposure (emission for lamps).
// The big tree while a quest has its lights (places_show.blood): inst.x how far they're the quest's, y how high they're lit
// (0..1 up the tree), z how bright, w how much the ones just coming on flare.
fn lit_at(v: V, soft: f32) -> f32 { return v.inst.y - v.local.y / 23.2 - (hash(floor(v.local.xz * 5.0) + floor(v.local.y * 5.0)) - 0.5) * 0.045 * soft; }
fn fine_at(p: vec3f) -> f32 { return noise(p.xz * 29.0 + vec2f(p.y * 24.0, p.y * 17.0)); }
fn surface(v: V) -> Surface {
  let p = v.local;
  let world = v.world;
  var n = normalize(v.normal);
  let tag = u32(v.data.x + 0.5);
  let across = dpdx(p); let down = dpdy(p); let pixel = max(length(across), length(down));
  let fp = max(length(dpdx(world.xz)), length(dpdy(world.xz)));

  let field = noise(p.xz * 1.5 + vec2f(p.y * 0.77, p.y * 0.39));
  let tint = select(v.color.rgb, mix(v.color.rgb, vec3f(v.inst.y, v.inst.z, v.inst.w), 0.75), v.color.a < 0.5);
  var c = srgb(tint);
  var rough = v.data.y;
  var glow = vec3f(0);
  var metal = v.data.z;
  var kind = K_PLAIN;
  var open = 1.0;
  var cover = v.data.w;
  var dust_mask = 1.0;
  switch tag {
    case 1u: {
      c *= mix(0.75, 1.15, field * 0.72 + fine_at(p) * 0.28);
      let courses = abs(fract(p.y * 2.0 + 0.03) - 0.5);
      c *= 1.0 - smoothstep(0.467, 0.5, courses) * visible(0.042, pixel) * (1.0 - abs(n.y)) * 0.22;
    }
    case 2u: {
      let grain = noise(vec2f(p.x * 34.0 + p.z * 31.0, p.y * 2.7));
      c *= mix(0.65, 1.22, field * 0.55 + grain * 0.45);
      c *= 1.0 - step(0.477, abs(fract((p.x + p.z) * 6.0) - 0.5)) * visible(0.043, pixel) * 0.39;
    }
    case 3u: {
      let brush = noise(vec2f(p.x * 2.8 + p.z * 2.1, p.y * 74.0));
      c *= mix(0.8, 1.12, mix(field, brush, visible(0.04, pixel) * 0.4));
      rough += (field - 0.5) * 0.13;
    }
    case 4u: {
      dust_mask = 0.44 + 0.42 * smoothstep(0.56, 0.86, field);
      let weave = abs(sin(p.y * 640.0)) * abs(sin((p.x + p.z) * 640.0));
      c *= mix(0.82, 1.08, field) * (1.0 - weave * visible(0.009, pixel) * 0.13);
    }
    case 5u, 9u: {
      kind = K_LEAF;
      dust_mask = smoothstep(0.40, 0.75, noise(world.xz * 1.25 + vec2f(world.y * 1.8, world.y * 1.2))) * 0.85;
      let needles = noise(vec2f(v.uv.x * 64.0, v.uv.y * 11.0) + vec2f(p.y, p.z) * 9.0);
      c *= mix(0.46, 1.42, field) * mix(0.85, 1.1, needles);
      open = 0.70 + 0.30 * sat(v.uv.y);
      if (tag == 5u && v.inst.x > 0.0) {
        // Boughs in the light of their own bulbs.
        let d = lit_at(v, 0.3); let near = 0.35 + 0.9 * noise(vec2f(atan2(p.z, p.x) * 9.0, p.y * 1.9)) * fine_at(p);
        glow += c * vec3f(1.0, 0.66, 0.36) * near * near * smoothstep(-0.01, 0.05, d) * (v.inst.z + 2.5 * v.inst.w * exp(-max(d, 0.0) * 16.0)) * v.inst.x * F.sun_color.w;
      }
      if (tag == 9u) {
        let angle = atan2(p.z, p.x) * 2.54648;
        let net = min(abs(fract(p.y * 7.5 + angle) - 0.5), abs(fract(p.y * 7.5 - angle) - 0.5));
        let cord = (1.0 - smoothstep(0.012, 0.065, net)) * visible(0.026, pixel);
        c = mix(c, vec3f(0.48, 0.50, 0.40), cord * 0.78);
      }
    }
    case 10u: {
      // Brick, 215 by 68 mm in a running bond; a plain wall from afar.
      let face = abs(cross(across, down)); let flat = 1.0 - abs(n.y); let g = vec2f(select(p.x, p.z, face.x > face.z) / 0.225, p.y / 0.076); let row = floor(g.y);
      let q = vec2f(g.x + 0.5 * (row - 2.0 * floor(row * 0.5)), g.y); let near = visible(0.05, pixel) * flat;
      let joint = max(smoothstep(0.44, 0.47, abs(fract(q.x) - 0.5)), smoothstep(0.38, 0.44, abs(fract(q.y) - 0.5)));
      c *= mix(0.86, 1.10, field) * mix(1.0, 0.80 + 0.42 * hash(floor(q)), near);
      c = mix(c, vec3f(0.36, 0.33, 0.29), joint * 0.55 * near);
    }
    case 11u: { c *= 0.26; kind = K_LEAF; open = 0.35; dust_mask = 0.0; }
    case 6u: {
      let night = F.sun_color.w;
      let glitter = mix(0.86, 1.14, hash(floor(p.xz * 319.0 + p.y * 170.0)));
      glow = pow(max(c, vec3f(0)), vec3f(0.67)) * v.data.w * mix(0.30, 2.6, night) * glitter;
      if (v.inst.x > 0.0) {
        let d = lit_at(v, 1.0); let on = smoothstep(0.0, 0.008, d);
        glow *= mix(1.0, on * (1.5 * v.inst.z + 7.0 * v.inst.w * exp(-max(d, 0.0) * 26.0)), v.inst.x);
      }
      cover = 0.0;
    }
    case 7u: {
      let t = world.xz;
      let wear = noise(t * 0.34);
      let marks = blade_cuts(t, fp) * smoothstep(0.10, 0.62, noise(t * 0.83)) * (0.6 + 0.4 * wear);
      let clouds = noise(t * 0.21) * 0.67 + noise(t * 1.8 + 2.0) * 0.33;
      let dust = smoothstep(0.58, 0.91, clouds + 0.15 * F.weather.x) * v.data.w;
      c = mix(c * mix(0.57, 1.12, clouds), snow_color(world), sat(marks * 0.42 + dust * 0.81));
      rough = 0.09 + clouds * 0.09 + dust * 0.56 + marks * 0.11;
      let warp = vec2f(noise(t * 2.0) - 0.5, noise(t * 2.0 + 37.0) - 0.5);
      n = normalize(n + vec3f(warp.x, 0, warp.y) * (0.032 + marks * 0.05));
      kind = K_GLASS;
      cover = 0.0;
    }
    case 8u: {
      let g = vec2f(p.x * 24.0 + p.z * 24.0, p.z * 24.0 - p.x * 24.0);
      let diamonds = 1.0 - smoothstep(0.065, 0.19, length(fract(g) - 0.5));
      let rings = smoothstep(0.945, 0.985, cos(length(p.xz) * 81.0));
      c *= mix(0.60, 0.96, fine_at(p)) + (diamonds + rings) * visible(0.035, pixel) * 0.23;
    }
    default: { c *= mix(0.87, 1.10, field); }
  }
  let snow = snow_amount(n, world, cover) * dust_mask;
  var s = plain(mix(c, snow_color(world), snow), n, mix(rough, 0.83, snow));
  s.glow = glow; s.metal = metal * (1.0 - snow); s.kind = kind; s.open = open;
  return s;
}
