// The elevator's walls at One World Trade Center: while it climbs, five hundred years of the island grow round one. inst.y: 0..1.
fn block(x: f32, layer: f32, when: f32) -> vec3f {   // a house's height, its middle, whether it's there yet
  let size = mix(0.034, 0.016, layer * 0.33); let id = floor(x / size) + layer * 71.0; let r = hash(vec2f(id, 1.7 + layer)); let old = hash(vec2f(id, 9.1));
  let town = smoothstep(0.24 + 0.22 * old, 0.34 + 0.22 * old, when) * (0.018 + 0.030 * r);
  let big = smoothstep(0.52 + 0.36 * hash(vec2f(id, 4.4)), 0.66 + 0.36 * hash(vec2f(id, 4.4)), when) * pow(r, 2.4) * 0.40;
  return vec3f(max(town, big), fract(x / size), step(0.02, big));
}
fn surface(v: V) -> Surface {
  let when = sat(v.inst.y); let u = v.uv.x * 2.2; let n = normalize(v.normal);
  // One rises over it: the ground sinks as the years go by.
  let eye = mix(0.60, 0.40, smoothstep(0.1, 1.0, when)); let y = v.uv.y - eye;
  let day = smoothstep(0.0, 0.3, when); let late = smoothstep(0.75, 1.0, when);
  var c = mix(mix(vec3f(0.86, 0.60, 0.40), vec3f(0.50, 0.68, 0.86), day), mix(vec3f(0.30, 0.34, 0.60), vec3f(0.95, 0.52, 0.32), exp(-max(y, 0.0) * 5.0)), late);
  c = mix(c, vec3f(0.92, 0.88, 0.82) * mix(1.0, 0.7, late), 0.55 * smoothstep(0.45, 0.62, fbm(vec2f(u * 3.0 + when, y * 7.0))) * smoothstep(0.02, 0.25, y));
  // Hills and woods, then roofs before them, then towers.
  let hill = 0.03 + 0.05 * noise(vec2f(u * 5.0, 2.0));
  if (y < hill) { c = mix(vec3f(0.30, 0.34, 0.30), vec3f(0.44, 0.48, 0.52), smoothstep(0.2, 0.8, when)); }
  for (var k = 0; k < 3; k++) {
    let layer = f32(k); let near = 1.0 - layer * 0.0; let base = 0.012 - layer * 0.030;
    let x = u * near + layer * 0.37; let b = block(x, layer, when);
    let woods = (0.030 + 0.034 * noise(vec2f(x * 46.0, layer * 3.0))) * (1.0 - smoothstep(0.20, 0.52, when + 0.2 * noise(vec2f(x * 9.0, 8.0))));
    let top = base + max(b.x * (1.0 + layer * 0.16), woods); let gable = select(0.0, 0.014 * (1.0 - abs(b.y - 0.5) * 2.0), b.z < 0.5 && b.x > 0.004);
    if (y < top + gable) {
      let id = floor(x / mix(0.034, 0.016, layer * 0.33)); let tone = hash(vec2f(id, layer + 20.0));
      var w = mix(vec3f(0.46, 0.26, 0.19), vec3f(0.62, 0.58, 0.50), tone); if (tone > 0.66) { w = vec3f(0.26, 0.36, 0.44); }
      w = select(w, vec3f(0.17, 0.20, 0.14) * (0.7 + 0.6 * noise(vec2f(x * 130.0, y * 130.0))), top - base <= woods + 0.0005);
      let lit = step(0.55, hash(floor(vec2f(x * 260.0, y * 110.0)))) * step(0.25, fract(x * 260.0)) * step(0.35, fract(y * 110.0)) * step(0.001, b.x);
      w *= mix(0.55, 1.0, (layer + 1.0) / 3.0) * mix(1.0, 0.45, late); w += vec3f(1.0, 0.72, 0.36) * lit * mix(0.10, 0.75, late);
      c = mix(w, c, 0.30 * (2.0 - layer) * 0.5);
    }
  }
  // The water before it, with ice at the end.
  let shore = -0.055 + 0.006 * sin(u * 9.0);
  if (y < shore) { let ripple = noise(vec2f(u * 30.0, (y - shore) * 160.0 + v.inst.y * 30.0)); c = mix(vec3f(0.16, 0.26, 0.32), vec3f(0.42, 0.50, 0.58), ripple * 0.7) * mix(1.0, 0.5, late); c = mix(c, vec3f(0.80, 0.86, 0.92), smoothstep(0.62, 0.70, noise(vec2f(u * 24.0, y * 60.0))) * smoothstep(0.7, 1.0, when) * 0.8); }
  // Screens: a fine grid close by, and dark while the doors are open below.
  let px = max(length(dpdx(v.local)), length(dpdy(v.local))); let g = fract(vec2f(v.uv.x * 660.0, v.uv.y * 260.0));
  c *= 1.0 - 0.18 * step(0.8, max(g.x, g.y)) * visible(0.010, px);
  var s = plain(vec3f(0.02), n, 0.8); s.glow = pow(max(c, vec3f(0)), vec3f(1.6)) * 0.62 * smoothstep(0.0, 0.03, when + 0.012);
  return s;
}
