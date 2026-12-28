// Our parlor's own surfaces: papered walls, oak boards, the rug, books, small paintings, the fire, the lights on the tree, and the
// window as it's seen from the street. Vertex paint is sRGB. data: tag, and what the tag says.
// The instance's data: _, a share (how much of the string of lights is up), a brightness, _.
fn lit_up() -> f32 { return mix(4.2, 1.0, F.sun_color.w); }   // what glows has to hold its own by day
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  var p = i.p;
  if (i.data.x > 3.5 && i.data.x < 4.5) {   // flames lick
    let h = i.uv.y; let id = i.data.y * 17.0;
    p.z += h * h * 0.05 * sin(time * 5.3 + id) + h * 0.02 * sin(time * 11.7 + id * 2.0);
    p.y *= 1.0 + 0.16 * h * sin(time * 7.1 + id * 3.0);
  }
  return Local(p, i.n.xyz);
}
fn keep(v: V) -> bool {
  let tag = u32(v.data.x + 0.5);
  if (tag == 3u) { return v.data.y <= v.inst.y; }
  if (tag == 4u) {
    let q = vec2f(abs(v.uv.x - 0.5) * 2.0, v.uv.y);
    let edge = 1.0 - q.y - 0.35 * noise(vec2f(v.uv.x * 5.0 + v.data.y * 9.0, v.uv.y * 3.0 - F.cam.w * 2.6));
    return q.x < sqrt(max(edge, 0.0)) * (0.35 + 0.65 * sin(min(q.y * 2.2 + 0.7, 1.571)));
  }
  if (tag == 7u) {   // snow in the panes' corners
    let q = v.uv; return q.x * q.x + q.y * q.y < 0.72 + 0.2 * noise(v.local.xy * 40.0) || q.y < 0.10 + 0.08 * noise(v.local.xx * 31.0);
  }
  return true;
}
// The warm room behind the pane, met by the eye's ray: a wall, a lamp, a tree with its lights, somebody's shoulders.
fn seen_within(v: V) -> vec3f {
  let n = normalize(v.normal); let side = normalize(cross(vec3f(0, 1, 0), n));
  let look = normalize(v.rel); let into = max(-dot(look, n), 0.12);
  let step = vec2f(dot(look, side), look.y) / into;
  let p = v.local.xy;
  let far = p + step * 4.6; let near = p + step * 1.25;
  let up = far.y;
  var c = mix(vec3f(0.17, 0.085, 0.035), vec3f(0.36, 0.20, 0.085), smoothstep(-0.4, 2.6, up)) * (0.75 + 0.25 * noise(far * 1.3));
  let shelf = step2(far.x, 2.7, 4.3) * step2(up, 0.3, 2.1);
  c = mix(c, c * (0.35 + 0.9 * hash(floor(far * vec2f(17.0, 2.9)))) , shelf * 0.8);
  let lamp = length((far - vec2f(0.4, 1.6)) * vec2f(1.0, 1.2));
  c += vec3f(1.4, 0.75, 0.28) * exp(-lamp * lamp * 4.5);
  let folk = p + step * 0.8;
  for (var k = 0u; k < 3u; k++) {
    let at = vec2f(1.25 + f32(k) * 1.35, 0.0) ; let q = folk - at; let sway = 0.03 * sin(F.cam.w * 0.7 + f32(k) * 2.0);
    let body = max(abs(q.x + sway) - mix(0.24, 0.12, smoothstep(1.1, 1.45, q.y)), q.y - 1.46); let head = length(q - vec2f(-sway, 1.62)) - 0.115;
    c *= 1.0 - 0.86 * v.inst.z * smoothstep(0.03, -0.02, min(body, head));
  }
  let h = (near.y + 0.25) / 2.2; let wide = 0.72 * pow(max(1.0 - h, 0.0), 0.85);
  let x = near.x - 2.38; let edge = wide * (0.90 + 0.14 * sin(h * 46.0) * (1.0 - h));
  if (h > 0.0 && h < 1.0 && abs(x) < edge) {
    c = vec3f(0.030, 0.062, 0.036) * (0.6 + noise(near * 21.0));
    let cell = floor(near * 8.6); let j = vec2f(hash(cell), hash(cell + 9.1)) * 0.6 + 0.2; let d = length(fract(near * 8.6) - j);
    let hue = hash(cell + 3.3);
    let tint = select(select(vec3f(1.6, 1.0, 0.45), vec3f(1.5, 0.16, 0.10), hue > 0.72), vec3f(0.25, 0.75, 1.5), hue > 0.88);
    c += tint * (exp(-d * d * 60.0) * 1.9 + exp(-d * d * 9.0) * 0.16);
  }
  let star = length(near - vec2f(2.38, 2.02)); c += vec3f(2.2, 1.6, 0.7) * exp(-star * star * 190.0);
  return c;
}
fn step2(x: f32, a: f32, b: f32) -> f32 { return step(a, x) * step(x, b); }
fn surface(v: V) -> Surface {
  let tag = u32(v.data.x + 0.5); let p = v.local; let n = normalize(v.normal);
  let ln = abs(v.local_normal);
  let pixel = max(length(dpdx(p)), length(dpdy(p)));
  // Along the wall, and up.
  let q = vec2f(select(p.x, p.z, ln.x > ln.z), p.y);
  var s = plain(srgb(v.color.rgb), n, 0.8); s.open = 0.0;
  switch tag {
    case 0u: {   // wallpaper over a paneled dado
      let c = s.color;
      if (p.y > 1.02) {
        // Sprigs, one row between the next.
        let g = q * vec2f(6.4, 5.2); let row = floor(g.y); let f = vec2f(fract(g.x + 0.5 * modulo(row, 2.0)) - 0.5, fract(g.y) - 0.5);
        let leaf = min(length((f - vec2f(0.10, 0.03)) * mat2x2f(0.8, 0.6, -0.6, 0.8) * vec2f(1.0, 2.3)), length((f + vec2f(0.10, -0.03)) * mat2x2f(0.8, -0.6, 0.6, 0.8) * vec2f(1.0, 2.3)));
        let stem = max(abs(f.x) * 5.0, abs(f.y + 0.10) * 1.1); let dot0 = length(f - vec2f(0, 0.21));
        let ink = max(max(smoothstep(0.16, 0.12, leaf), smoothstep(0.17, 0.12, stem)), smoothstep(0.075, 0.05, dot0));
        s.color = mix(c, c * 1.75 + vec3f(0.035, 0.030, 0.012), ink * 0.55 * visible(0.05, pixel));
        s.color *= 0.94 + 0.10 * noise(q * 3.0);
      } else {
        s.color = srgb(vec3f(0.86, 0.83, 0.76)); s.rough = 0.42;
        let f = abs(fract(q.x / 0.62) - 0.5) * 0.62; let e = max(f - 0.24, max(0.20 - p.y, p.y - 0.86));
        let line = smoothstep(0.016, 0.004, abs(e)) * visible(0.02, pixel);
        s.color *= 1.0 - 0.35 * line; s.color *= 1.0 + 0.05 * step(e, 0.0);
        if (p.y > 0.95) { s.color *= 1.05; }
      }
    }
    case 1u: {   // oak boards
      let wide = 0.105; let k = floor(p.x / wide); let r = hash(vec2f(k, 3.0));
      let len = 1.5; let z = p.z / len + r * 7.0; let id = vec2f(k, floor(z)); let tone = hash(id);
      let grain = noise(vec2f(p.x * 160.0, p.z * 3.0 + tone * 90.0)) * 0.6 + noise(vec2f(p.x * 46.0 + tone * 30.0, p.z * 1.2)) * 0.4;
      s.color *= mix(0.72, 1.18, tone) * mix(0.72, 1.16, grain);
      let gap = max(smoothstep(0.5 - 0.0022 / wide, 0.5, abs(fract(p.x / wide) - 0.5)), smoothstep(0.5 - 0.0016 / len, 0.5, abs(fract(z) - 0.5)));
      s.color *= 1.0 - 0.7 * gap * visible(0.004, pixel);
      s.rough = 0.27 + 0.16 * grain;
    }
    case 2u: {   // the rug: borders, and a field of small medallions
      let u = v.uv - 0.5; let size = vec2f(3.1, 2.3); let m = abs(u) * size; let e = min(size.x * 0.5 - m.x, size.y * 0.5 - m.y);
      let red = srgb(vec3f(0.50, 0.12, 0.12)); let blue = srgb(vec3f(0.13, 0.17, 0.30)); let cream = srgb(vec3f(0.80, 0.70, 0.52)); let gold = srgb(vec3f(0.72, 0.50, 0.24));
      let g = u * size * 4.2; let f = abs(fract(g) - 0.5); let d = f.x + f.y;
      var c = mix(red, blue, step(d, 0.24)); c = mix(c, gold, step(abs(d - 0.27), 0.03)); c = mix(c, cream, step(d, 0.07));
      let mid = abs(u.x * size.x) / 0.95 + abs(u.y * size.y) / 0.62;
      if (mid < 1.0) { c = mix(blue, gold, step(0.93, mid)); c = mix(c, red, step(mid, 0.62)); c = mix(c, cream, step(abs(mid - 0.62), 0.03)); c = mix(c, gold, step(mid, 0.16)); }
      if (e < 0.30) { let w = abs(fract((g.x + g.y) * 0.9) - 0.5); c = mix(blue, mix(cream, red, step(w, 0.22)), step(0.09, abs(e - 0.17)) * step(e, 0.26)); if (abs(e - 0.17) < 0.055) { c = mix(blue, gold, step(w, 0.16)); } }
      if (e < 0.035) { c = cream; }
      s.color = c * (0.72 + 0.4 * noise(p.xz * 180.0) * visible(0.01, pixel) + 0.12 * noise(p.xz * 4.0)); s.rough = 0.96;
    }
    case 3u: {   // the string's lights: color, how far along, or (z = 0) its wire
      if (v.data.z > 0.5) {
        let live = v.inst.z * (0.86 + 0.14 * sin(F.cam.w * (0.6 + 1.1 * hash(vec2f(v.data.y * 91.0, 1.0))) + v.data.y * 400.0));
        s.color *= 0.6; s.glow = pow(srgb(v.color.rgb), vec3f(0.8)) * 1.55 * live * lit_up(); s.rough = 0.2;
      } else { s.color = vec3f(0.012, 0.03, 0.016); }
    }
    case 4u: {   // fire
      let hot = sat(1.15 - v.uv.y * 1.2 - abs(v.uv.x - 0.5) * 0.7);
      s.color = vec3f(0); s.glow = mix(vec3f(0.55, 0.05, 0.004), vec3f(1.9, 0.86, 0.22), hot) * lit_up() * 0.9;
    }
    case 5u: {   // the pane, from the street
      let f = abs(v.uv - vec2f(0.5, 0.5)); let bar = max(step(0.465, f.x), max(step(0.482, f.y), step(f.y, 0.014)));
      s.color = mix(vec3f(0.02), srgb(vec3f(0.10, 0.10, 0.09)), bar); s.rough = mix(0.06, 0.5, bar); s.kind = select(K_GLASS, K_PLAIN, bar > 0.5);
      s.open = 0.6; s.glow = seen_within(v) * (1.0 - bar) * mix(0.55, 0.62, F.sun_color.w);
    }
    case 6u: { s.color *= 0.8; s.glow = srgb(v.color.rgb) * v.data.y * lit_up(); }   // a shade with its lamp on
    case 7u: { s.color = vec3f(0.80, 0.84, 0.90); s.kind = K_SNOW; s.glow = s.color * 0.02 * lit_up(); }
    case 8u: { s.color *= 0.95 + 0.05 * noise(p.xz * 2.0); s.rough = 0.9; }
    case 9u: {   // books: spines
      let w = 0.036; let x = q.x / w; let k = floor(x); let r = hash(vec2f(k, floor(p.y * 2.9)));
      let pick = array<vec3f, 6>(vec3f(0.34, 0.10, 0.09), vec3f(0.13, 0.21, 0.27), vec3f(0.16, 0.25, 0.17), vec3f(0.56, 0.43, 0.26), vec3f(0.24, 0.16, 0.11), vec3f(0.62, 0.56, 0.46));
      s.color = srgb(pick[u32(r * 5.99)]) * (0.8 + 0.4 * hash(vec2f(k, 8.0)));
      let f = fract(p.y * 2.9); let top = 0.60 + 0.30 * hash(vec2f(k, 5.0));
      s.color *= step(f, top) * (1.0 - 0.6 * smoothstep(0.36, 0.5, abs(fract(x) - 0.5)));
      s.color = mix(s.color, srgb(vec3f(0.8, 0.62, 0.3)), step(abs(f - top * 0.8), 0.012) * step(0.4, r) * visible(0.006, pixel));
    }
    case 10u: {   // a small winter painting: moon, hills, a lit house, firs
      let u = v.uv; let id = v.data.y;
      var c = mix(vec3f(0.30, 0.36, 0.46), vec3f(0.10, 0.15, 0.27), u.y);
      c = mix(c, vec3f(0.85, 0.80, 0.62), smoothstep(0.065, 0.055, length((u - vec2f(0.25 + 0.5 * hash(vec2f(id, 1.0)), 0.76)) * vec2f(1.3, 1.0))));
      let hill = 0.36 + 0.10 * sin(u.x * 5.0 + id * 2.0); c = mix(c, vec3f(0.50, 0.55, 0.62), step(u.y, hill));
      let low = 0.20 + 0.06 * sin(u.x * 4.0 + 2.0 + id); c = mix(c, vec3f(0.74, 0.77, 0.80), step(u.y, low));
      for (var k = 0; k < 7; k++) { let a = vec2f(hash(vec2f(f32(k), id)), 0.16 + 0.17 * hash(vec2f(f32(k), id + 5.0))); let h = (u.y - a.y) / 0.24; if (h > 0.0 && h < 1.0 && abs(u.x - a.x) < 0.055 * (1.0 - h) * (0.8 + 0.4 * fract(h * 4.0))) { c = vec3f(0.05, 0.11, 0.10); } }
      let house = abs(u - vec2f(0.62, 0.27)); if (house.x < 0.055 && house.y < 0.05) { c = vec3f(0.16, 0.08, 0.06); if (house.x < 0.018 && house.y < 0.02) { c = vec3f(1.0, 0.70, 0.28); } }
      s.color = c * (0.9 + 0.2 * noise(u * vec2f(60.0, 90.0))); s.rough = 0.5;
    }
    case 11u: { // brick
      let b = q * vec2f(1.0 / 0.215, 1.0 / 0.072); let row = floor(b.y); let f = abs(vec2f(fract(b.x + 0.5 * modulo(row, 2.0)), fract(b.y)) - 0.5);
      let id = vec2f(floor(b.x + 0.5 * modulo(row, 2.0)), row); let joint = max(smoothstep(0.47, 0.49, f.x), smoothstep(0.42, 0.46, f.y));
      s.color = mix(s.color * (0.6 + 0.6 * hash(id)), vec3f(0.16, 0.14, 0.12), joint * visible(0.008, pixel)); s.rough = 0.92;
    }
    case 12u: { // tiles: linoleum in squares, small hexagons, white bricks of glaze
      var t = vec3f(0); let k = v.data.y;   // the way to the joint, and which one it is
      if (k < 0.5) { let g = p.xz / 0.305; t = vec3f(0.5 - max(abs(fract(g.x) - 0.5), abs(fract(g.y) - 0.5)), modulo(floor(g.x) + floor(g.y), 2.0), hash(floor(g))); }
      else if (k < 1.5) {
        let g = p.xz / 0.052; let r = vec2f(1.0, 1.7320508); let a = (fract(g / r) - 0.5) * r; let b = (fract(g / r + 0.5) - 0.5) * r;
        let c = select(b, a, dot(a, a) < dot(b, b)); let q2 = abs(c); let id = floor(g - c + 0.5);
        t = vec3f(0.5 - max(q2.x, dot(q2, vec2f(0.5, 0.8660254))), step(0.93, hash(id)), hash(id + 3.0));
      } else { let g = q / vec2f(0.152, 0.076); let row = floor(g.y); let x = g.x + 0.5 * modulo(row, 2.0); t = vec3f(min((0.5 - abs(fract(x) - 0.5)) * 2.0, 0.5 - abs(fract(g.y) - 0.5)), 0.0, hash(vec2f(floor(x), row))); }
      let dark = select(vec3f(0.12, 0.20, 0.20), vec3f(0.10, 0.12, 0.13), k > 0.5);
      s.color = srgb(mix(vec3f(0.86, 0.85, 0.80), dark, t.y)) * (0.93 + 0.10 * t.z);
      let wide = select(0.045, 0.006, k < 0.5);
      s.color *= 1.0 - select(0.42, 0.55, k < 0.5) * (1.0 - smoothstep(wide * 0.5, wide * 1.3, t.x)) * visible(0.006, pixel);
      s.rough = select(0.16, 0.34, k < 1.5) + 0.05 * t.z;
    }
    case 13u: {   // frosted glass on the light shaft: day, or a neighbor's lamp
      let ice = 0.80 + 0.30 * noise(p.zy * 26.0) * noise(p.zy * 7.0 + 3.0);
      s.color = vec3f(0.30, 0.33, 0.35); s.rough = 0.4; s.glow = mix(vec3f(1.5, 1.7, 1.9), vec3f(0.035, 0.024, 0.014), F.sun_color.w) * ice;
    }
    default: {}
  }
  return s;
}
