// Gracie Mansion and its grounds (web/blood/places_gracie*.blood). Vertex paint is sRGB; data: what it is (the constants in
// places_gracie_parts.blood), two numbers of its own, how open to the sky it is.

// How much of a pixel a line `half` wide at distance d covers.
fn line(d: f32, half: f32, fp: f32) -> f32 { return 1.0 - smoothstep(half - 0.5 * fp, half + 0.5 * fp + 1e-5, d); }
fn lamp_night() -> f32 { return F.sun_color.w; }

// The rooms behind a window, on its glass: curtains drawn back, a swag, a lit room by night with a candle on the sill.
struct Room { color: vec3f, glow: vec3f }
fn behind(uv: vec2f, seed: f32) -> Room {
  let side = min(uv.x, 1.0 - uv.x); let night = lamp_night();
  let hem = 0.13 + 0.15 * smoothstep(0.35, 1.0, uv.y) + 0.05 * smoothstep(0.35, 0.0, uv.y);
  let curtain = max(smoothstep(hem + 0.015, hem - 0.015, side), smoothstep(0.90, 0.92, uv.y + 0.05 * abs(sin(uv.x * PI * 2.0))));
  let folds = 0.72 + 0.28 * sin(uv.x * 95.0 + 3.0 * sin(uv.y * 3.0));
  var r: Room;
  r.color = mix(vec3f(0.018, 0.017, 0.016), vec3f(0.34, 0.32, 0.28) * folds, curtain);
  // One lamp stands in each room, not in the same corner.
  let lamp = exp(-dot((uv - vec2f(0.32 + 0.36 * seed, 0.40)) * vec2f(1.6, 2.2), (uv - vec2f(0.32 + 0.36 * seed, 0.40)) * vec2f(1.6, 2.2)) * 3.0);
  let room = vec3f(1.0, 0.50, 0.17) * (0.20 + 0.95 * lamp) * (0.55 + 0.6 * fract(seed * 7.7));
  r.glow = mix(room, vec3f(1.0, 0.49, 0.17) * folds * (0.30 + 0.45 * lamp), curtain) * night * 1.7;
  let c = (uv - vec2f(0.5, 0.0)) * vec2f(1.0, 2.0);
  let stick = step(abs(c.x), 0.018) * step(c.y, 0.26);
  let flame = smoothstep(0.040, 0.012, length((c - vec2f(0.0, 0.30)) * vec2f(1.6, 0.8)));
  r.color = mix(r.color, vec3f(0.6), stick);
  r.glow += vec3f(1.0, 0.62, 0.25) * (flame * mix(0.35, 6.0, night) + exp(-length(c - vec2f(0.0, 0.30)) * 11.0) * 0.7 * night);
  return r;
}
fn pane(v: V, wood: f32, uv: vec2f, seed: f32) -> Surface {
  let r = behind(uv, seed);
  let ripple = vec3f(noise(v.world.xy * 2.3) - 0.5, noise(v.world.zy * 2.7 + 5.0) - 0.5, noise(v.world.xz * 2.1 + 9.0) - 0.5) * 0.030;
  var s = plain(mix(r.color, srgb(v.color.rgb), wood), normalize(v.normal + ripple * (1.0 - wood)), mix(0.05, 0.5, wood));
  s.glow = r.glow * (1.0 - wood); s.kind = select(K_GLASS, K_PLAIN, wood > 0.5);
  return s;
}
// A flat panel's beveled edge: which way it leans at uv in a panel from a to b (size in m), and the groove's shade.
fn panel(p: vec2f, a: vec2f, b: vec2f, wide: f32) -> vec3f {
  let lo = p - a; let hi = b - p; let d = min(min(lo.x, lo.y), min(hi.x, hi.y));
  if (d < 0.0 || d > wide) { return vec3f(0); }
  if (d == lo.x) { return vec3f(1, 0, 1); } if (d == hi.x) { return vec3f(-1, 0, 1); }
  if (d == lo.y) { return vec3f(0, 1, 1); } return vec3f(0, -1, 1);
}

fn surface(v: V) -> Surface {
  let p = v.local; let world = v.world; var n = normalize(v.normal); let ln = normalize(v.local_normal);
  let tag = u32(v.data.x + 0.5);
  let fp = max(length(dpdx(p)), length(dpdy(p)));
  // Along whatever wall it is, and up it.
  let wall = vec2f(select(p.z, p.x, abs(ln.z) > abs(ln.x)), p.y);
  let field = noise(wall * 0.9 + vec2f(p.z, p.x) * 0.3);
  let duv = max(length(dpdx(v.uv)), length(dpdy(v.uv))); let panes = v.uv * v.data.yz; let dpane = max(length(dpdx(panes)), length(dpdy(panes)));
  var c = srgb(v.color.rgb); var rough = 0.55; var metal = 0.0; var cover = v.data.w; var open = 1.0; var kind = K_PLAIN; var glow = vec3f(0);
  switch tag {
    case 1u: {   // Clapboards: each leans out over the next, in its shadow's line. 11 cm to the weather.
      let lap = 0.112; let y = p.y / lap; let t = fract(y); let near = visible(lap, fp);
      let shade = smoothstep(0.80, 1.0, t) * 0.55 + smoothstep(0.10, 0.0, t) * 0.10;
      let row = floor(y); let butt = abs(fract(wall.x / 3.7 + hash(vec2f(row, 3.0))) - 0.5) * 3.7;
      c *= 0.95 + 0.07 * field; c *= mix(1.0, 0.965 + 0.05 * hash(vec2f(row, floor(wall.x / 3.7 + hash(vec2f(row, 3.0))))), near);
      c *= 1.0 - mix(0.115, shade, near); c *= 1.0 - 0.30 * line(butt, 0.002, fp) * visible(0.02, fp);
      // Wood grain, just.
      c *= 1.0 + (noise(vec2f(wall.x * 7.0, p.y * 210.0)) - 0.5) * 0.10 * visible(0.012, fp);
      n = normalize(n + vec3f(0, -0.17, 0) * near + (noise(vec2f(wall.x * 2.0, row)) - 0.5) * 0.02);
      // Snow blown onto the edges low down on the weather side.
      rough = 0.62; cover = 0.0;
    }
    case 2u: {   // Brick, in a running bond.
      let row = floor(wall.y / 0.068); let u = wall.x / 0.215 + 0.5 * modulo(row, 2.0); let id = vec2f(floor(u), row);
      let q = abs(vec2f(fract(u), fract(wall.y / 0.068)) - 0.5); let near = visible(0.068, fp);
      let joint = max(line((0.5 - q.x) * 0.215, 0.005, fp), line((0.5 - q.y) * 0.068, 0.005, fp));
      c *= 0.80 + 0.30 * field; c *= mix(1.0, 0.72 + 0.56 * hash(id), near);
      if (abs(ln.y) < 0.5) { c = mix(c, vec3f(0.40, 0.36, 0.32), mix(0.16, joint, near) * 0.8); }
      rough = 0.85;
    }
    case 3u: {   // Standing seams under the snow.
      let across = select(p.x, p.z, abs(ln.x) > abs(ln.z)); let s = abs(fract(across / 0.55) - 0.5) * 0.55;
      c = mix(c * vec3f(0.42, 0.43, 0.45), c * 0.75, field * 0.5); let rib = line(0.275 - s, 0.02, fp);
      c *= 1.0 - 0.35 * rib; cover *= 1.0 - 0.45 * rib * visible(0.05, fp); rough = 0.45; metal = 0.5;
    }
    case 4u: {   // A sash window.
      let cell = abs(fract(panes) - 0.5); let dx = dpane;
      let bar = max(line(0.5 - cell.x, 0.045, dx), line(0.5 - cell.y, 0.045, dx));
      let edge = min(min(v.uv.x, 1.0 - v.uv.x) * v.data.y, min(v.uv.y, 1.0 - v.uv.y) * v.data.z);
      return pane(v, max(mix(0.17, bar, visible(0.25, dx * 0.25)), line(edge, 0.13, dx)), v.uv, v.data.w);
    }
    case 5u: {   // Louvers in their frame: a rail in the middle.
      if (abs(ln.y) < 0.5) {
        let side = min(v.uv.x, 1.0 - v.uv.x); let end = min(v.uv.y, min(1.0 - v.uv.y, abs(v.uv.y - 0.5)));
        let within = smoothstep(0.13, 0.15, side) * smoothstep(0.025, 0.035, end); let near = visible(0.045, fp);
        let t = fract(p.y / 0.045);
        c *= 1.0 - within * mix(0.24, 0.55 * smoothstep(0.55, 1.0, t) + 0.10, near);
        n = normalize(n + vec3f(0, 0.55, 0) * within * near);
      }
      c *= 0.88 + 0.2 * field; rough = 0.48;
    }
    case 6u: {   // Small lights.
      glow = vec3f(1.0, 0.70, 0.34) * mix(0.55, 4.2, lamp_night()); cover = 0.0;
    }
    case 8u: { c *= 0.75 + 0.5 * noise(p.xy * 60.0 + p.z * 40.0); rough = 0.42; }   // Ribbon.
    case 9u: {   // Snow that lies wherever the model puts it.
      var s = plain(snow_color(world) * (0.92 + 0.12 * noise(world.xz * 21.0 + world.y * 9.0)), normalize(n + vec3f(noise(world.xz * 17.0) - 0.5, 0.35, noise(world.zx * 17.0 + 4.0) - 0.5) * 0.5), 0.85);
      s.kind = K_SNOW; return s;
    }
    case 10u: {   // Diagonal lattice before the dark under the veranda.
      let d = vec2f(wall.x + wall.y, wall.x - wall.y) / 0.155; let q = abs(fract(d) - 0.5);
      let bar = max(line(q.x, 0.17, fp / 0.155), line(q.y, 0.17, fp / 0.155));
      c = mix(vec3f(0.006), c * 1.2, mix(0.55, bar, visible(0.10, fp))); open = 0.45;
    }
    case 11u: {   // A fan of glass, its ribs and rim.
      let r = length(v.uv); let a = atan2(v.uv.y, v.uv.x) / PI * 6.0;
      let rib = line(abs(fract(a + 0.5) - 0.5) * r * 0.52, 0.020, duv) * step(0.24, r);
      return pane(v, max(max(rib, line(abs(r - 0.24), 0.03, duv)), line(1.0 - r, 0.05, duv)), vec2f(0.5 + v.uv.x * 0.18, 0.45 + 0.3 * v.uv.y), 0.8);
    }
    case 12u: {   // Six panels.
      let u = v.uv; var lean = vec3f(0);
      for (var k = 0; k < 2; k++) {
        let x = 0.11 + 0.41 * f32(k);
        lean += panel(u, vec2f(x, 0.07), vec2f(x + 0.37, 0.36), 0.022) + panel(u, vec2f(x, 0.44), vec2f(x + 0.37, 0.76), 0.022) + panel(u, vec2f(x, 0.82), vec2f(x + 0.37, 0.95), 0.022);
      }
      let right = normalize(cross(vec3f(0, 1, 0), n)); n = normalize(n + right * lean.x * 0.55 + vec3f(0, lean.y * 0.55, 0));
      c *= 1.0 - 0.32 * lean.z; c *= 0.96 + 0.06 * field; rough = 0.35; cover = 0.0;
    }
    case 13u: {   // The sidelights' leading: an oval between two pointed ones.
      let u = (v.uv - 0.5) * vec2f(1.0, 2.8);
      let oval = abs(length(u * vec2f(1.0, 0.72)) - 0.36);
      let t = abs(abs(u.y) - 0.95); let point = abs(abs(u.x) - 0.42 * (1.0 - pow(sat(t / 0.45), 1.6))) + step(0.45, t);
      let bar = max(line(oval, 0.030, duv), line(point, 0.030, duv));
      return pane(v, max(bar, line(min(min(v.uv.x, 1.0 - v.uv.x), min(v.uv.y, 1.0 - v.uv.y) * 2.8), 0.05, duv)), vec2f(0.5, 0.45) + u * vec2f(0.25, 0.2), 0.7);
    }
    case 14u: { c *= 0.7 + 0.6 * field; rough = 0.42; metal = 0.6; }
    case 15u: {   // Bluestone, swept, with snow kept in at the sides.
      let q = world.xz; let k = floor(v.uv.y / 0.9); let w = v.uv.x * 1.5 + 0.7 * hash(vec2f(k, 8.0));
      let joint = max(line(abs(fract(v.uv.y / 0.9) - 0.5) * 0.9 - 0.45 + 0.012, 0.0, fp), 0.0) + line(0.45 - abs(fract(v.uv.y / 0.9) - 0.5) * 0.9, 0.012, fp) + line(0.5 - abs(fract(w) - 0.5), 0.012, fp);
      let stone = vec3f(0.115, 0.135, 0.155) * (0.75 + 0.5 * hash(vec2f(k, floor(w)))) * (0.8 + 0.4 * noise(q * 6.0));
      let ragged = noise(q * 2.6) * 0.5 + noise(q * 9.0) * 0.3 + noise(q * 0.6) * 0.35;
      let snow = sat(smoothstep(0.55, 0.80, pow(abs(v.uv.x), 3.0) * 0.80 + ragged * 0.50 * F.weather.x - 0.10 + 0.35 * F.weather.y) + 0.25 * noise(q * 23.0) * F.weather.x);
      var s = plain(mix(stone * (1.0 - 0.4 * sat(joint)), snow_color(world), snow), normalize(n + vec3f(noise(q * 8.0) - 0.5, 0, noise(q * 8.0 + 3.0) - 0.5) * 0.25), mix(0.38, 0.85, snow));
      s.kind = select(K_PLAIN, K_SNOW, snow > 0.6); return s;
    }
    case 16u: { c *= 0.78 + 0.3 * field + 0.22 * hash(floor(wall * 160.0 + p.z * 90.0)) * visible(0.012, fp); rough = 0.8; }
    case 17u: {   // Painted boards, a dusting blown in at the edge.
      let across = select(p.x, p.z, abs(p.x) > 9.4 && p.z < -3.2); let j = line(0.5 - abs(fract(across / 0.10) - 0.5), 0.03, fp / 0.10);
      c *= (0.85 + 0.25 * field) * (1.0 - 0.45 * j * visible(0.05, fp)); rough = 0.42;
      let ragged = noise(world.xz * 3.3) * 0.6 + noise(world.xz * 13.0) * 0.4;
      let reach = max(max(smoothstep(-1.3, 0.3, p.z), smoothstep(11.2, 12.8, abs(p.x))), 0.0);
      let snow = smoothstep(0.62, 0.78, ragged * 0.75 + reach * 0.42) * smoothstep(0.5, 0.9, n.y) * F.weather.x;
      c = mix(c, snow_color(world), snow); rough = mix(rough, 0.85, snow); cover = 0.0;
    }
    case 18u: {   // Clipped box and yew.
      let q = p * 48.0; let leaf = 0.5 * (noise(vec2f(q.x + q.z, q.y)) + noise(vec2f(q.x - q.z, q.z * 0.6 - q.y * 0.8)));
      let up = abs(ln.y);
      let clump = mix(noise(vec2f(p.x + p.z, p.y * 1.3) * 5.5) * 0.65 + noise(vec2f(p.x - p.z, p.y) * 17.0) * 0.35, noise(p.xz * 5.5) * 0.65 + noise(p.xz * 17.0) * 0.35, smoothstep(0.35, 0.85, up));
      c *= mix(0.9, 0.15 + 1.6 * leaf, visible(0.032, fp)) * (0.55 + 0.9 * clump); rough = 0.6; kind = K_LEAF; open = 0.5 + 0.5 * clump;
      n = normalize(n + (vec3f(leaf, noise(q.zy + 7.0), noise(q.xy + 13.0)) - 0.5) * 1.3 * visible(0.032, fp));
      let lies = smoothstep(0.50, 0.58, clump * 0.62 + (0.12 + 0.34 * smoothstep(0.1, 0.9, ln.y)) * cover + 0.10 * (leaf - 0.5)) * F.weather.x * step(0.02, cover);
      c = mix(c, snow_color(world), lies); kind = select(K_LEAF, K_SNOW, lies > 0.5); cover = 0.0;
    }
    case 19u: {   // The drive: plowed, two dark tracks.
      let q = world.xz; let track = exp(-pow((abs(v.uv.x) - 0.36) * 5.2, 2.0));
      let ragged = noise(q * 1.7) * 0.5 + noise(q * 6.5) * 0.3 + noise(q * 0.4) * 0.35;
      let snow = sat(smoothstep(0.42, 0.72, pow(abs(v.uv.x), 3.0) * 0.55 + ragged * 0.68 * F.weather.x - track * 0.42 + 0.3 * F.weather.y));
      let tar = vec3f(0.050, 0.051, 0.054) * (0.8 + 0.5 * noise(q * 40.0));
      var s = plain(mix(tar, snow_color(world) * mix(0.72, 1.0, smoothstep(0.5, 1.0, snow)), snow), normalize(n + vec3f(noise(q * 5.0) - 0.5, 0, noise(q * 5.0 + 3.0) - 0.5) * 0.3 * snow), mix(0.35, 0.85, snow));
      s.kind = select(K_PLAIN, K_SNOW, snow > 0.6); return s;
    }
    case 20u: {   // Lantern glass and its bars.
      let bar = line(0.5 - abs(fract(v.uv.x * 6.0) - 0.5), 0.09, duv * 6.0);
      c = mix(vec3f(0.55, 0.50, 0.42), vec3f(0.02), bar); glow = vec3f(1.0, 0.66, 0.32) * mix(0.12, 3.6, lamp_night()) * (1.0 - bar) * (0.6 + 0.8 * exp(-pow((v.uv.y - 0.45) * 3.0, 2.0)));
      cover = 0.0; rough = 0.2;
    }
    default: { c *= 0.94 + 0.08 * field; rough = 0.42; }
  }
  let snow = snow_amount(n, world, cover);
  var s = plain(mix(c, snow_color(world), snow), n, mix(rough, 0.85, snow));
  s.glow = glow; s.metal = metal * (1.0 - snow); s.open = open; s.kind = select(kind, K_SNOW, snow > 0.6);
  return s;
}
