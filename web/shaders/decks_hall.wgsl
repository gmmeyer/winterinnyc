// The observatory of One World Trade Center (decks_build.blood, hall_mesh): data.x is 0 floor, 1 ceiling, 2 wood, 3 metal, 4 lamp.
// The sun comes in through the panes as long bars over floor and walls: worked out here, since a room is lit without it (F.wall).
const PANES = 23.30; const CUT = 43.2; const CORE = 8.5; const HIGH = 4.32; const TURNED = vec2f(0.96097, 0.27665);   // cos, sin of its yaw
fn sunbeam(p: vec3f) -> f32 {
  let w = F.sun.xyz; let l = vec3f(TURNED.x * w.x - TURNED.y * w.z, w.y, TURNED.y * w.x + TURNED.x * w.z);
  if (l.y < 0.02) { return 0.0; }
  // Out through the nearest of the eight sides.
  let side = sign(l); let d = max(abs(l), vec3f(1e-4));
  let tx = (PANES - side.x * p.x) / d.x; let tz = (PANES - side.z * p.z) / d.z;
  let tc = (CUT - side.x * p.x - side.z * p.z) / (d.x + d.z);
  let t = min(min(tx, tz), tc); let q = p + l * t;
  if (t < 0.02) { return 0.0; }
  // The middle of the hall stands in the way.
  let inv = 1.0 / (vec2f(select(-1.0, 1.0, l.x >= 0.0), select(-1.0, 1.0, l.z >= 0.0)) * d.xz);
  let a = (vec2f(-CORE) - p.xz) * inv; let b = (vec2f(CORE) - p.xz) * inv; let lo = min(a, b); let hi = max(a, b);
  let enter = max(lo.x, lo.y); let leave = min(hi.x, hi.y);
  if (leave > max(enter, 0.0) + 0.05 && leave > 0.05 && enter < t && enter > 0.01) { return 0.0; }
  let along = select(select(q.x, q.z, tx <= tz), (q.x - q.z) * 0.7071, tc < min(tx, tz));
  let soft = 0.02 + 0.006 * t;
  let bar = abs(fract((along + 19.9) / 1.5308 + 0.5) - 0.5) * 1.5308;
  return smoothstep(0.03 - soft, 0.03 + soft, bar) * smoothstep(0.1 - soft, 0.1 + soft, q.y) * (1.0 - smoothstep(HIGH - soft, HIGH + soft, q.y));
}
fn surface(v: V) -> Surface {
  let p = v.local; let n = normalize(v.normal); let tag = u32(v.data.x + 0.5);
  let fp = max(length(dpdx(p)), length(dpdy(p))); let night = F.sun_color.w;
  var c = srgb(v.color.rgb); var rough = 0.4; var metal = 0.0; var glow = vec3f(0); var kind = K_PLAIN;
  switch tag {
    case 0u: {
      // Terrazzo in big squares, polished.
      let chips = noise(p.xz * 55.0) * visible(0.03, fp); let cell = abs(fract(p.xz / 1.55) - 0.5);
      let seam = smoothstep(0.494, 0.499, max(cell.x, cell.y)) * visible(0.03, fp);
      c *= mix(0.82, 1.16, noise(p.xz * 0.7)) * (0.86 + 0.32 * chips); c = mix(c, vec3f(0.05), seam * 0.7); rough = 0.13 + 0.10 * noise(p.xz * 2.1); kind = K_GLASS;
    }
    case 1u: { let slats = abs(fract((p.x + p.z) * 2.5) - 0.5); c *= 1.0 - 0.6 * smoothstep(0.38, 0.45, slats) * visible(0.08, fp); rough = 0.8; }
    case 2u: {
      let h = p.x + p.z; let board = floor(h / 0.46);
      c *= mix(0.72, 1.2, hash(vec2f(board, 3.0))) * mix(0.75, 1.15, noise(vec2f(h * 42.0, p.y * 2.2 + board * 5.0)));
      c *= 1.0 - 0.7 * smoothstep(0.482, 0.496, abs(fract(h / 0.46) - 0.5)) * visible(0.02, fp); rough = 0.38;
    }
    case 4u: { glow = pow(max(c, vec3f(0)), vec3f(0.67)) * mix(0.5, 0.9, night); }
    default: { metal = 0.7; rough = 0.35; }
  }
  let w = F.sun.xyz; let facing = sat(dot(n, w));
  if (facing > 0.0 && tag != 4u) { glow += c * (1.0 - metal * 0.6) * F.sun_color.rgb * facing * sunbeam(p + v.local_normal * 0.004) * (1.0 - night); }
  var s = plain(c, n, rough); s.metal = metal; s.glow = glow; s.kind = kind;
  return s;
}
