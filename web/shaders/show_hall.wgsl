// The music hall's inside (blood/show_hall.blood): walnut, brass, plum plush, the boards. The house has no lamps of its own: what
// light there is in it is worked out here, from an instance's data: how far the house lights are up, how bright the stage is
// (which spills back on whatever faces it), the music's beat, and the stage light's warmth. Vertex data: finish, roughness, metal, how
// open the corner is (0..1; a lamp's strength).
fn spill(p: vec3f, n: vec3f) -> f32 {
  let to = vec3f(clamp(p.x, -9.0, 9.0), 3.0, -3.0) - p; let d2 = dot(to, to);
  return sat(dot(n, to / sqrt(d2)) * 0.8 + 0.2) * 34.0 / (d2 + 30.0) * smoothstep(-1.5, 2.5, p.z);
}
fn surface(v: V) -> Surface {
  let p = v.local; let tag = u32(v.data.x + 0.5); let n = normalize(v.normal);
  let house = v.inst.x; let stage = v.inst.y; let beat = v.inst.z;
  let px = max(length(dpdx(p)), length(dpdy(p)));
  var c = srgb(v.color.rgb); var s = plain(c, n, v.data.y); s.metal = v.data.z;
  var open = v.data.w; var glow = vec3f(0);
  // Along a wall, whichever way it faces.
  let along = select(p.x, p.z, abs(n.x) > abs(n.z));
  switch tag {
    case 1u: {  // walnut veneer in book-matched leaves, a brass thread between
      let leaf = along / 1.15; let u = abs(fract(leaf) - 0.5) * 2.0;
      let grain = noise(vec2f(u * 7.0 + noise(vec2f(p.y * 0.7, floor(leaf))) * 2.4, p.y * 0.55 + floor(leaf) * 7.0));
      let fine = noise(vec2f(u * 90.0, p.y * 3.0));
      c *= mix(0.55, 1.3, smoothstep(0.2, 0.8, grain)) * mix(0.9, 1.08, fine * visible(0.02, px));
      let thread = (1.0 - smoothstep(0.008, 0.014, abs(fract(leaf + 0.5) - 0.5) * 1.15)) * visible(0.05, px);
      c = mix(c, vec3f(0.60, 0.36, 0.12), thread); s.metal = thread * 0.8;
    }
    case 2u: {  // brass and gold leaf, fluted if tall
      c *= mix(0.86, 1.08, noise(p.xy * 3.0 + p.z * 2.0));
    }
    case 3u: {  // carpet: fans of three rays, plum on wine
      let q = p.xz / 0.62; let row = floor(q.y); let u = vec2f(fract(q.x + 0.5 * modulo(row, 2.0)) - 0.5, fract(q.y));
      let r = length(u); let a = atan2(u.x, u.y);
      let ray = smoothstep(0.35, 0.65, abs(fract(a * 2.2) - 0.5) * 2.0) * step(r, 0.48);
      let ring = smoothstep(0.04, 0.02, abs(r - 0.48));
      let see = visible(0.25, px);
      c = mix(c, vec3f(0.30, 0.13, 0.045), (ray * 0.4 + ring * 0.7) * see * 0.6) * mix(0.8, 1.1, noise(p.xz * 60.0) * visible(0.02, px));
    }
    case 4u: { let nap = noise(p.xy * 14.0 + p.z * 9.0); c *= mix(0.75, 1.15, nap); s.kind = K_LEAF; }
    case 5u: {  // a cove or bulb: lit with the house
      glow = c * v.data.w * (0.02 + house); open = 0.0;
    }
    case 6u: {  // the stage: long boards under many coats of varnish
      let board = floor(p.x / 0.14); let seam = 1.0 - smoothstep(0.0, 0.03, abs(fract(p.x / 0.14) - 0.5) * -1.0 + 0.5);
      c *= mix(0.80, 1.14, hash(vec2f(board, floor((p.z + hash(vec2f(board, 3.0)) * 4.0) / 3.6)))) * mix(0.85, 1.1, noise(vec2f(p.x * 60.0, p.z * 2.0)) * visible(0.02, px));
      c *= 1.0 - 0.5 * seam * visible(0.02, px);
      s.rough = v.data.y + 0.10 * noise(p.xz * 1.7);
    }
    case 7u: { glow = c * v.data.w; open = 0.0; }                       // always lit
    case 8u: { c *= 0.6 + 0.4 * noise(p.xy * vec2f(7.0, 0.4)); s.normal = vec3f(0, 0, -1); }  // blacks
    case 9u: {  // a bulb of the scenery: they run on the beat
      let run = 0.55 + 0.45 * cos((v.color.a * 8.0 - beat) * PI);
      glow = c * v.data.w * run; open = 0.0;
    }
    case 10u: {  // snow on cut-out trees, painted ground
      c *= mix(0.85, 1.05, noise(p.xy * 5.0)); s.rough = 0.8;
      glow = c * 0.01 * step(0.985, hash(floor(p.xy * 60.0)));
    }
    default: { c *= mix(0.92, 1.06, noise(p.xz * 1.5 + p.y)); }
  }
  s.color = c;
  // Warm from the coves: more on what faces up to them, and up on the ceiling.
  let warm = vec3f(1.0, 0.66, 0.36) * house * (0.36 + 0.20 * abs(n.y) + 0.10 * n.y) * mix(0.8, 1.25, smoothstep(4.0, 13.0, p.y));
  let from_stage = mix(vec3f(0.75, 0.9, 1.25), vec3f(1.2, 0.95, 0.65), v.inst.w) * stage * spill(p, n) * 0.30;
  s.glow = glow + mix(c, vec3f(luma(c)) * 1.2, 0.0) * (warm + from_stage + vec3f(0.006, 0.005, 0.008)) * open * (1.0 - 0.4 * s.metal);
  return s;
}
