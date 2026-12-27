// Bethesda Terrace and its fountain (blood/bethesda*.blood): sandstone, granite, herringbone brick, Minton's tiles, bronze gone green, and the
// snow on all of it, which people have trodden along their ways. color is sRGB with the sky a corner sees in alpha; data: what it's made of (T_*),
// how open to falling snow, how high (m) snow lifts it, the kind's own number. inst.data: an instance's slope along x, and where it is in the pattern.

// How far people have trodden the snow (0..1) at a place of the terrace: round the basin, from the arches to the Lake, to the stairs and the paths.
fn trodden(q: vec2f) -> f32 {
  let r = length(q); let side = vec2f(abs(q.x), q.y);
  var t = 1.0 - smoothstep(1.4, 3.3, abs(r - 17.9));
  t = max(t, (1.0 - smoothstep(1.5, 3.4, side.x)) * step(15.0, abs(q.y)));
  t = max(t, (1.0 - smoothstep(0.7, 2.3, abs(q.y))) * step(15.0, side.x));
  // (From the ring through the opening in the balustrade to the foot of the stairs.)
  let a = vec2f(9.6, 14.0); let d = vec2f(8.8, 29.2) - a; let e = vec2f(17.8, 41.2) - vec2f(8.8, 29.2);
  t = max(t, 1.0 - smoothstep(1.0, 2.7, min(length(side - a - d * sat(dot(side - a, d) / dot(d, d))), length(side - vec2f(8.8, 29.2) - e * sat(dot(side - vec2f(8.8, 29.2), e) / dot(e, e))))));
  t = max(t, (1.0 - smoothstep(1.3, 3.2, abs(q.y - 48.9))) * step(side.x, 12.3));
  t = max(t, (1.0 - smoothstep(1.3, 3.1, abs(q.y - 61.5))) * step(56.0, q.y));
  t = max(t, (1.0 - smoothstep(1.3, 3.1, abs(side.x - 17.6))) * step(38.0, q.y));
  t = max(t, (1.0 - smoothstep(1.2, 2.6, side.x)) * step(80.0, q.y));
  t += (noise(q * 0.8 + 3.0) - 0.5) * 0.75 + (noise(q * 2.9) - 0.5) * 0.35;
  return smoothstep(0.30, 0.72, t) * (1.0 - 0.85 * smoothstep(0.35, 0.9, F.weather.y));
}
// How deep (m) snow lies there.
fn snow_depth(q: vec2f, t: f32) -> f32 {
  let fresh = 0.075 + 0.055 * noise(q * 0.42 + 9.0) + 0.030 * noise(q * 1.6);
  return mix(fresh, 0.0, t) * smoothstep(0.05, 0.6, F.weather.x);
}
// The pool's: drifted, highest toward the monument and the north-west, hollowed by the wind.
fn pool_depth(q: vec2f) -> f32 {
  let r = length(q);
  return (0.05 + 0.24 * noise(q * 0.36 + 2.0) + 0.09 * noise(q * vec2f(0.9, 1.9)) + 0.10 * smoothstep(5.0, 2.0, r) + 0.07 * smoothstep(11.0, 14.2, r)) * smoothstep(0.05, 0.6, F.weather.x);
}
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  var l = Local(i.p, i.n.xyz);
  let tag = u32(i.data.x + 0.5); let cover = smoothstep(0.05, 0.6, F.weather.x);
  if (tag == 4u && i.data.y > 0.0 && i.data.w != 3.0) { l.p.y += snow_depth(i.p.xz, trodden(i.p.xz)); }
  else if (tag == 5u) { l.p.y += pool_depth(i.p.xz); }
  else if (tag == 8u) { l.p.y -= i.data.z * (1.0 - cover); }
  else if (tag == 11u) {
    let free = i.data.w * i.data.w; let wind = 0.25 + 0.12 * length(F.weather.zw);
    l.p.z += free * wind * (0.55 * sin(time * 1.7 + i.p.y * 1.3 + inst.seed * 9.0) + 0.25 * sin(time * 3.9 + i.p.y * 2.6 + i.p.x * 3.0) + 0.5);
    l.p.x += free * 0.10 * sin(time * 1.1 + inst.seed * 20.0);
  } else { l.p.y += i.data.z * cover; }
  l.p.y += i.p.x * inst.data.x;
  return l;
}

// Light catches a height field h (m) over a surface.
fn raised(n: vec3f, rel: vec3f, h: f32) -> vec3f {
  let dx = dpdx(rel); let dy = dpdy(rel); let a = cross(dy, n); let b = cross(n, dx); let det = dot(dx, a);
  return normalize(abs(det) * n - sign(det) * (dpdx(h) * a + dpdy(h) * b));
}
// Bricks laid in herringbone, a brick 0.2 by 0.1 m: (nearness to a joint in m, the brick's own number).
fn herringbone(m: vec2f) -> vec2f {
  let p = vec2f(m.x + m.y, m.y - m.x) * 7.0711; let c = floor(p); let f = fract(p); let k = i32(modulo(c.x - c.y, 4.0));
  var id = c; var e = min(f.y, 1.0 - f.y); var g = min(f.x, 1.0 - f.x);
  if (k == 0) { e = min(e, f.x); } else if (k == 1) { e = min(e, 1.0 - f.x); id.x -= 1.0; }
  else if (k == 3) { e = min(g, f.y); } else { e = min(g, 1.0 - f.y); id.y -= 1.0; }
  return vec2f(e * 0.1, hash(id));
}
// Leaves, buds and tendrils in relief (0..1), as thick as they grow: two sizes of leaves over a winding stem.
fn leaves(p: vec2f, seed: f32) -> f32 {
  let id = floor(p); let r = vec3f(hash(id + seed), hash(id + seed + 17.0), hash(id + seed + 43.0));
  let q = p - id - 0.5 - (r.xy - 0.5) * 0.30; let a = r.z * 6.2832; let l = vec2f(dot(q, vec2f(cos(a), sin(a))), dot(q, vec2f(-sin(a), cos(a))));
  let along = sat((l.x + 0.44) / 0.88); let wide = 0.30 * sin(PI * pow(along, 0.75)) * (0.86 + 0.14 * cos(l.x * 44.0));
  let body = sat(1.0 - abs(l.y) / max(wide, 0.02)); let vein = smoothstep(0.0, 0.05, abs(l.y)) * (0.80 + 0.20 * cos((l.x - abs(l.y)) * 38.0));
  return sqrt(body) * (0.55 + 0.45 * vein) * step(0.12, r.x);
}
fn foliage(p: vec2f) -> f32 {
  let bend = 0.10 * sin(p.y * 9.0) + 0.05 * sin(p.y * 21.0 + 1.0);
  let stem = smoothstep(0.024, 0.008, abs(fract((p.x + bend) * 2.1) - 0.5) / 2.1) * 0.7;
  let small = leaves(p * 11.0 + 3.7, 5.0) * 0.62;
  return max(max(leaves(p * 5.6, 0.0), small), stem);
}
fn ring(r: f32, at: f32, wide: f32, fp: f32) -> f32 { return band(r, at - 0.5 * wide, at + 0.5 * wide, fp); }

fn surface(v: V) -> Surface {
  let p = v.local; let tag = u32(v.data.x + 0.5); let own = v.data.w;
  let face = normalize(v.normal); let ln = normalize(v.local_normal);
  let fp = max(length(dpdx(p)), length(dpdy(p)));
  let cover = smoothstep(0.05, 0.6, F.weather.x);
  let falling = F.weather.y;
  // The plane a texture lies in: the floor's, or the wall's own; pieces that come many times each have their own part of it.
  var st = p.xz;
  if (abs(ln.y) < 0.6) { st = vec2f(select(p.x, p.z, abs(ln.x) > abs(ln.z)), p.y); }
  st.x += v.inst.y;
  let stone = scan(M_STONE, st);
  let white = scan(M_SNOW_CLUMPS, select(v.world.xz, st, abs(ln.y) < 0.6));
  var c = srgb(v.color.rgb); var open = v.color.a; var rough = 0.86; var metal = 0.0; var glow = vec3f(0); var h = 0.0; var kind = K_PLAIN;
  var snow = snow_amount(face, v.world, v.data.y);   // lying on it
  var packed = 0.0;                                   // how grey and trodden that is
  var n = face;
  switch tag {
    case 1u, 3u, 16u: {   // sandstone; carved; pierced, far away
      let blocks = city_joints(vec2f(st.x, st.y + 0.07), vec2f(fp), vec2f(1.15, 0.46), 0.010);
      let wall = select(0.0, 1.0, abs(ln.y) < 0.3 && v.inst.y == 0.0);
      let old = noise(vec2f(st.x * 1.1, st.y * 0.32) + 4.0) * 0.6 + noise(vec2f(st.x * 4.1, st.y * 0.9)) * 0.4;
      c *= mix(vec3f(1), stone.tint, 0.8) * (0.80 + 0.42 * noise(st * 0.7 + v.seed * 30.0));
      c *= 1.0 + blocks.y * 0.24 * wall;
      // A hundred and sixty winters: soot in streaks, green where it stays damp.
      c = mix(c, c * vec3f(0.40, 0.37, 0.34), smoothstep(0.44, 0.86, old) * 0.80);
      let damp = smoothstep(0.55, 0.0, p.y + 0.8 * old) * step(p.y, 2.0);
      c = mix(c, c * vec3f(0.62, 0.72, 0.48), damp * 0.55 * open);
      h = stone.height * 0.004 - blocks.x * 0.006 * wall; c *= 1.0 - blocks.x * 0.30 * wall;
      if (tag == 3u) {
        var f = foliage(st + select(vec2f(0), vec2f(0.0, p.x), own == 5.0));
        if (own == 4.0) {
          // On a pier: one hanging bunch, broad above, to a point.
          let q = vec2f(v.uv.x - 0.5, 1.0 - v.uv.y); let wide = 0.40 * sqrt(sat(q.y * 5.0)) * sat(1.12 - q.y);
          let a = abs(q.x); let inside = smoothstep(wide + 0.02, wide - 0.03, a);
          f = inside * (0.35 + 0.65 * max(smoothstep(-0.2, 0.9, cos(a * 26.0 - q.y * 34.0)), smoothstep(0.08, 0.02, a) * 0.9));
          f = max(f, smoothstep(0.05, 0.02, abs(q.y - 0.05 - 0.10 * a)) * step(a, 0.42));
        }
        let near = visible(0.02, fp); let edge = select(1.0, 0.75, own == 1.0);
        h += f * 0.034 * near * edge; c *= mix(1.0, mix(0.42, 1.18, f), mix(0.55, 1.0, near)); open *= mix(0.80, 1.0, f);
        snow = max(snow, 0.55 * smoothstep(0.55, 0.9, f) * smoothstep(0.1, 0.6, ln.y + 0.25) * cover * v.data.y);
      }
      if (tag == 16u) {
        let q = vec2f(p.x, p.y - 0.445); let hole = smoothstep(0.235, 0.215, length(q));
        c *= 1.0 - 0.62 * hole; open *= 1.0 - 0.4 * hole; snow = max(snow, 0.0);
      }
    }
    case 2u: {   // granite, bluestone (own 1: worn smooth)
      let grain = noise(st * 160.0); let speck = visible(0.012, fp);
      c *= mix(vec3f(1), stone.tint, 0.55) * (0.86 + 0.28 * noise(st * 1.3 + 7.0)) * (1.0 + (grain - 0.5) * 0.35 * speck);
      let old = noise(vec2f(st.x * 1.7, st.y * 0.5) + 11.0) * 0.6 + noise(st * vec2f(6.0, 1.6)) * 0.4;
      c *= 1.0 - 0.45 * smoothstep(0.50, 0.85, old);
      rough = select(0.80, 0.42 + 0.2 * old, own == 1.0);
      h = stone.height * 0.002;
      if (own == 2.0) { let j = centered_stripes(v.uv.x / 1.95, 0.012, fp / 1.95); c *= 1.0 - 0.6 * j; h -= 0.006 * j; }
      if (own == 1.0 && abs(ln.y) > 0.0) { let j = centered_stripes(v.uv.x / 1.95 + 0.5, 0.005, fp / 1.95) * step(14.0, length(p.xz)); c *= 1.0 - 0.5 * j; h -= 0.004 * j; }
      if (own == 3.0) { let j = city_joints(vec2f(v.uv.x, p.y + 0.24), vec2f(fp), vec2f(1.0, 0.32), 0.012).x; c *= 1.0 - 0.5 * j; h -= 0.008 * j; }
      if (own == 4.0) { let rust = smoothstep(0.55, 0.8, noise(vec2f(st.x * 7.0, st.y * 0.8))); c = mix(c, c * vec3f(0.62, 0.52, 0.42), rust * 0.7); }
    }
    case 4u: {   // a floor
      let q = p.xz; let r = length(q); let t = trodden(q); let outside = v.data.y > 0.0;
      let bricks = herringbone(q); let near = visible(0.03, fp);
      let joint = smoothstep(0.009, 0.003, bricks.x) * near;
      var brick = c * mix(1.0, 0.72 + 0.56 * bricks.y, mix(0.35, 1.0, near)) * mix(vec3f(1), stone.tint, 0.5);
      brick = mix(brick, vec3f(0.16, 0.14, 0.125), joint * 0.8);
      h = -joint * 0.004;
      // Bands of stone: rings and spokes round the basin, a net between the arches' piers.
      var strip = 0.0;
      if (own == 2.0 || own == 3.0 || own == 4.0) { strip = 1.0; }
      else if (q.y < 28.7) {
        let a = atan2(q.y, q.x) * 2.5464791;   // sixteen spokes
        strip = max(ring(r, 16.6, 2.1, fp), ring(r, 23.3, 0.55, fp));
        strip = max(strip, (1.0 - smoothstep(0.26, 0.26 + fp, abs(fract(a + 0.5) - 0.5) / 2.5464791 * r)) * step(16.0, r) * step(r, 23.4));
        strip = max(strip, max(ring(abs(q.x), 22.6, 0.5, fp), ring(abs(q.y), 24.0, 0.5, fp)) * step(23.4, r));
      } else {
        let g = vec2f(q.x / 3.36 + 0.5, (q.y - 28.96) / 3.36);
        strip = max(ring(fract(g.x + 0.5) * 3.36, 1.68 - 0.30, 0.20, fp) + ring(fract(g.x + 0.5) * 3.36, 1.68 + 0.30, 0.20, fp), ring(fract(g.y) * 3.36, 1.40, 0.20, fp) + ring(fract(g.y) * 3.36, 2.0, 0.20, fp));
      }
      let flags = city_joints(q, vec2f(fp), select(vec2f(0.9, 0.62), vec2f(1.5, 1.1), own >= 2.0), 0.012);
      let pave = srgb(vec3f(0.56, 0.535, 0.49)) * mix(vec3f(1), stone.tint, 0.8) * (1.0 + flags.y * 0.3) * (1.0 - flags.x * 0.5);
      c = mix(brick, pave, strip); h = mix(h, -flags.x * 0.005 + stone.height * 0.002, strip);
      c *= 0.78 + 0.4 * noise(q * 0.5 + 20.0);
      if (outside) {
        // Where people went: wet paving, packed snow left in patches, in the joints, along the edges.
        let spots = noise(q * 1.15 + 6.0) * 0.40 + noise(q * 4.3) * 0.28 + noise(q * 13.0) * 0.18 + noise(q * 47.0) * 0.14;
        let left = smoothstep(0.455, 0.63, spots + 0.10 * (1.0 - t) + 0.05 * joint);
        let deep = 1.0 - smoothstep(0.55, 0.95, t);
        snow = max(deep, left) * cover; packed = (1.0 - deep) * 0.9;
        let wet = 0.55 + 0.45 * noise(q * 0.9 + 31.0); c *= mix(1.0, 0.52, wet * cover); rough = mix(0.8, 0.30, wet * cover);
        // Footprints in what's left lying, thick beside the ways.
        let g = q * vec2f(2.6, 2.6); let id = floor(g); let s = vec3f(hash(id), hash(id + 31.0), hash(id + 77.0)); let ang = s.x * 6.2832; let f = (g - id - 0.5 - (s.yz - 0.5) * 0.36) / 2.6;
        let foot = vec2f(dot(f, vec2f(cos(ang), sin(ang))), dot(f, vec2f(-sin(ang), cos(ang))));
        let many = smoothstep(0.02, 0.5, t + (noise(q * 0.5 + 60.0) - 0.42) * 0.9);
        let dent = smoothstep(1.35, 0.45, length(foot / vec2f(0.150, 0.062))) * step(s.y, many) * (1.0 - 0.8 * falling);
        let lie = snow_depth(q, t);
        h = mix(h, (left * 0.016 + white.height * 0.012) * (1.0 - deep) + lie * 0.0 - dent * 0.034 * deep + white.height * 0.013 * deep + 0.02 * noise(q * 5.0) * deep, snow * visible(0.03, fp));
        open *= 1.0 - 0.45 * dent * deep * snow;
      } else if (own == 6.0) {   // the drive's asphalt over the gap by the bridge (as ground.wgsl's)
        c = vec3f(0.105, 0.105, 0.108) * (0.86 + 0.25 * noise(q * 1.3) + 0.5 * (noise(q * 31.0) - 0.4) * visible(0.03, fp)); h = 0.002 * noise(q * 60.0) * visible(0.02, fp);
        let edge = q.y - 70.5 + 0.5 * noise(q * 0.8); let spots = noise(q * 0.45 + 3.0) * 0.6 + noise(q * 1.7) * 0.3 + noise(q * 7.0) * 0.1;
        snow = max(smoothstep(0.12, -0.12, edge), smoothstep(0.66, 0.70, spots) * 0.9) * cover; packed = 0.5;
        let wet = cover * smoothstep(0.30, 0.75, noise(q * 1.1 + 9.0)); c *= mix(1.0, 0.72, wet); rough = mix(0.85, 0.45, wet);
      } else {
        // In the hall: worn, a little wet from boots, wetter by the arches.
        let wet = smoothstep(0.42, 0.75, noise(q * 0.7) * 0.6 + noise(q * 2.7) * 0.4 + 0.35 * smoothstep(57.0, 53.0, q.y)); c *= 1.0 - 0.38 * wet; rough = mix(0.62, 0.16, wet); snow = 0.0;
      }
    }
    case 5u: {   // the pool's snow
      let q = p.xz; let d = pool_depth(q);
      snow = cover; h = (white.height * 0.030 + 0.030 * noise(q * vec2f(1.7, 4.2) + 3.0) + 0.012 * noise(q * 9.0)) * visible(0.03, fp);
      // One pair of tracks to the monument and back.
      let w = vec2f(q.x - 0.7 * sin(q.y * 0.45) + 1.9, q.y); let step_ = fract(w.y / 0.66); let foot = vec2f(abs(w.x) - 0.12, abs(fract(w.y / 0.66 + select(0.0, 0.5, w.x > 0.0)) - 0.5) * 0.66);
      let dent = smoothstep(1.1, 0.8, length(foot / vec2f(0.058, 0.15))) * step(2.6, q.y) * step(q.y, 13.7);
      h -= 0.05 * dent * visible(0.06, fp); open *= 1.0 - 0.4 * dent;
      c *= stone.tint; let bare = city_joints(q, vec2f(fp), vec2f(2.4, 1.7), 0.02).x; c *= 1.0 - 0.4 * bare;
    }
    case 6u: {   // Minton's encaustic tiles: cream fields, medallions, borders of red and blue
      let cell = vec2f(3.7, (15.08) / 5.0); let g = vec2f(p.x / cell.x, (p.z - 52.92) / cell.y); let q = (fract(g) - 0.5) * cell; let a = abs(q);
      let tile = city_joints(q + 9.0, vec2f(fp), vec2f(0.152, 0.152), 0.004);
      let e = min(cell.x * 0.5 - a.x, cell.y * 0.5 - a.y) - 0.09;
      let blue = srgb(vec3f(0.16, 0.24, 0.50)); let red = srgb(vec3f(0.58, 0.20, 0.13)); let dark = srgb(vec3f(0.20, 0.13, 0.10));
      let r = length(q); let ang = atan2(q.y, q.x);
      c *= 0.9 + 0.2 * tile.y;
      let dots = smoothstep(0.0, 0.25, cos(st.x * 41.3) * cos(st.y * 41.3)) * visible(0.07, fp);
      c = mix(c, mix(blue, vec3f(0.62, 0.48, 0.28), dots), ring(e, 0.10, 0.15, fp));
      c = mix(c, red, ring(e, 0.21, 0.035, fp)); c = mix(c, dark, ring(e, 0.27, 0.02, fp));
      let star = 0.34 + 0.09 * cos(ang * 8.0); let shape = smoothstep(star + 0.01 + fp, star - 0.01, r);
      c = mix(c, red, shape * 0.9); c = mix(c, c * 0.0 + srgb(vec3f(0.88, 0.76, 0.50)), smoothstep(0.17 + fp, 0.16, r) ); c = mix(c, blue, smoothstep(0.10 + fp, 0.09, r));
      let vine = smoothstep(0.62, 0.86, foliage(q * 0.9 + 0.33)) * smoothstep(0.42, 0.52, r) * smoothstep(0.95, 0.80, r) * visible(0.05, fp);
      c = mix(c, dark, vine * 0.85); c = mix(c, blue, ring(r, 1.0, 0.045, fp) * step(0.28, e));
      let corner = length(a - cell * 0.5 + 0.36); c = mix(c, mix(red, blue, step(0.09, corner)), smoothstep(0.19 + fp, 0.18, corner) * 0.9);
      rough = 0.24; c *= 1.0 - tile.x * 0.3; snow = 0.0; h = -tile.x * 0.002;
    }
    case 7u: {   // a painted panel in a blind arch
      let q = vec2f(v.uv.x, v.uv.y); let top = max(q.y - 1.95, 0.0); let e = min(1.02 - length(vec2f(q.x, top)), q.y - 0.55);
      let green = srgb(vec3f(0.30, 0.40, 0.30)); let red = srgb(vec3f(0.55, 0.24, 0.17)); let blue = srgb(vec3f(0.27, 0.38, 0.56));
      c *= 0.86 + 0.2 * noise(q * 5.0);
      let g = vec2f(q.x * 3.2 + q.y * 1.9, q.x * 3.2 - q.y * 1.9); let id = floor(g); let f = abs(fract(g) - 0.5);
      let lattice = max(centered_stripes(g.x + 0.5, 0.13, fp * 3.7), centered_stripes(g.y + 0.5, 0.13, fp * 3.7));
      let odd = modulo(own, 2.0) > 0.5;
      let gem = mix(blue, srgb(vec3f(0.66, 0.70, 0.72)), hash(id + own));
      var field = mix(select(mix(c, c * 0.86, hash(id)), gem, odd), srgb(vec3f(0.72, 0.60, 0.42)), lattice);
      field = mix(field, red, smoothstep(0.16 + 3.0 * fp, 0.15, length(f)) * select(0.5, 0.9, odd));
      c = mix(c, field, step(0.27, e));
      let along = fract((atan2(q.x, max(top, 0.0) + 0.5) + q.y) * 2.6);
      c = mix(c, mix(green, red, step(0.5, along)), ring(e, 0.155, 0.15, fp) * 0.85);
      c = mix(c, srgb(vec3f(0.80, 0.72, 0.56)), ring(e, 0.045, 0.05, fp) + ring(e, 0.255, 0.03, fp));
      c *= 0.80 + 0.28 * noise(q * 1.4 + own * 7.0); rough = 0.7; snow = 0.0;
    }
    case 8u: { snow = 1.0; h = (white.height * 0.010 + 0.010 * noise(st * 9.0)) * visible(0.02, fp); }
    case 9u: { c = vec3f(0.62, 0.72, 0.78) * (0.8 + 0.4 * noise(vec2f(p.y * 60.0, v.seed))); rough = 0.10; kind = K_GLASS; snow = 0.0; glow = ice_light(face, v.rel) ; }
    case 10u: { c *= 0.85 + 0.3 * noise(st * 6.0); rough = 0.42; metal = 0.4; }
    case 11u: {
      let q = vec2f(v.uv.x, v.uv.y); let hem = max(step(0.90, abs(q.x)), 0.0);
      let gold = srgb(vec3f(0.86, 0.70, 0.36)); let r = length(vec2f(q.x * 0.44, (q.y - 0.30) * 2.9)); let ang = atan2((q.y - 0.30) * 6.6, q.x);
      c = mix(c, gold, max(hem, smoothstep(0.26 + 0.05 * cos(ang * 8.0) + fp, 0.255 + 0.05 * cos(ang * 8.0), r) * step(0.12 + 0.03 * cos(ang * 8.0), r)) * 0.9);
      c *= 0.9 + 0.2 * noise(st * vec2f(3.0, 9.0)); glow = c * 0.10 * F.sun_color.rgb * (1.0 - F.sun_color.w); snow = 0.0; rough = 0.8;
    }
    case 12u: { glow = c * mix(0.9, 2.6, F.sun_color.w); snow = 0.0; }
    case 13u: {   // a step: swept in the middle, deep at its sides and at its back
      let top = step(0.5, ln.y); let q = p.xz;
      let t = trodden(q); let flags = city_joints(vec2f(q.x + floor(p.y * 7.0) * 0.7, 0.3), vec2f(fp), vec2f(2.3, 9.0), 0.012);
      c *= mix(vec3f(1), stone.tint, 0.9) * (0.75 + 0.45 * noise(vec2f(q.x * 0.9, p.y * 3.0))) * (1.0 + flags.y * 0.25) * (1.0 - flags.x * 0.5);
      let spots = noise(q * 1.9 + 6.0) * 0.5 + noise(q * 6.0) * 0.3 + noise(q * 17.0) * 0.2;
      let left = smoothstep(0.50, 0.62, spots + 0.42 * (v.uv.y - 0.45) + 0.55 * (1.0 - t));
      let blown = smoothstep(0.0, 0.07, (spots - 0.30) * 0.85 + 0.10 * (1.0 - t) - v.uv.y);   // against the riser, at its foot
      snow = mix(blown * 0.9, left, top) * cover; packed = t * 0.6;
      let wet = 0.5 * cover; c *= 1.0 - 0.42 * wet; rough = mix(0.85, 0.42, wet);
      h = (left * 0.018 + white.height * 0.012) * top * visible(0.03, fp); open *= mix(0.62 + 0.38 * v.uv.y, 1.0, top);
      c *= mix(1.0, 1.22, top * smoothstep(0.14, 0.02, v.uv.y));
    }
    case 14u: {   // the ceiling's beams: dark, with gilt beads
      let q = select(st, st.yx, abs(ln.y) > 0.5); let bead = smoothstep(0.35, 0.8, cos(p.x * 52.0) * cos(p.z * 52.0)) * visible(0.05, fp);
      c = mix(c, srgb(vec3f(0.74, 0.54, 0.22)), bead * 0.8 + 0.25 * step(0.6, noise(q * 3.0))); rough = 0.45; metal = bead * 0.6; snow = 0.0;
    }
    default: {   // bronze: brown where it's sheltered, washed green where rain runs, dark in its folds
      let sky = open; let q = v.world;
      let run = noise(vec2f(p.x * 7.0 + p.z * 5.0, p.y * 1.1)) * 0.6 + noise(vec2f(p.x * 19.0 - p.z * 13.0, p.y * 3.0)) * 0.4;
      let cloud = noise(p.xy * 3.1 + p.z * 2.0) * 0.6 + noise(p.zy * 8.0 + p.x * 5.0) * 0.4;
      let green = smoothstep(0.38, 0.95, sky * 0.55 + run * 0.45 + cloud * 0.35 - 0.12 + 0.22 * max(face.y, 0.0));
      c = mix(srgb(vec3f(0.155, 0.148, 0.120)), srgb(vec3f(0.265, 0.315, 0.280)), green * 0.80);
      c = mix(c, srgb(vec3f(0.42, 0.495, 0.445)), smoothstep(0.62, 0.92, run) * green * 0.45);
      c *= 0.72 + 0.42 * sky; rough = mix(0.36, 0.62, green); metal = mix(0.75, 0.15, green);
      if (own == 0.0) {
        snow = smoothstep(0.30, 0.62, v.data.y + (noise(p.xz * 13.0 + p.y * 9.0) - 0.5) * 0.45 + (noise(p.xz * 41.0 + p.y * 30.0) - 0.5) * 0.18) * cover;
        // Finer folds in the angel's dress than her mesh has, falling from the belt and blown back.
        let dress = smoothstep(5.72, 5.95, p.y) * smoothstep(6.95, 6.75, p.y) * smoothstep(0.10, 0.16, length(p.xz));
        let round = atan2(p.x, p.z + 0.1); let swing = round * 4.6 + 2.2 * (6.9 - p.y) * p.x + 0.55 * noise(vec2f(round * 1.6, p.y * 0.9));
        let fold = 0.5 - 0.32 * abs(sin(swing * PI)) - 0.13 * abs(sin(swing * 2.0 * PI + 0.8));
        c *= mix(1.0, 0.72 + 0.9 * fold, dress * visible(0.05, fp));
        h = 0.040 * fold * dress * visible(0.03, fp) + 0.0012 * noise(vec2f(p.x * 60.0 + p.z * 50.0, p.y * 60.0)) * visible(0.02, fp) + 0.012 * snow * visible(0.02, fp); h *= 1.0 - 0.7 * snow;
      } else {
        let a = atan2(p.z, p.x);
        if (own == 1.0) { let f = abs(cos(a * 28.0)); h = 0.022 * sqrt(f) * smoothstep(0.4, 0.9, length(p.xz)); c *= 0.55 + 0.6 * f; }
        if (own == 2.0) { let f = cos(a * 56.0 + (p.y - 5.17) * 26.0); h = 0.016 * smoothstep(-0.6, 0.5, f); c *= 0.75 + 0.3 * smoothstep(-0.8, 0.4, f); }
      }
      open = mix(0.35, 1.0, sky);
    }
  }
  n = raised(n, v.rel, h);
  let base = snow_color(v.world) * mix(vec3f(1), white.tint, 0.35);
  let trod = mix(base, base * vec3f(0.70, 0.71, 0.73), packed);
  let lies = sat(snow);
  var s = plain(mix(c, trod, lies), n, mix(rough, mix(0.83, 0.6, packed), lies));
  s.metal = metal * (1.0 - lies); s.glow = glow; s.open = open; s.kind = select(kind, K_SNOW, lies > 0.5 && packed < 0.7);
  return s;
}
// Ice lets the sun through it: brighter against the light.
fn ice_light(n: vec3f, rel: vec3f) -> vec3f {
  let to = normalize(rel); let through = pow(sat(dot(to, F.sun.xyz)), 3.0); let rim = pow(1.0 - abs(dot(n, to)), 3.0);
  return F.sun_color.rgb * (0.03 + 0.20 * through + 0.05 * rim) * vec3f(0.85, 0.95, 1.0);
}
