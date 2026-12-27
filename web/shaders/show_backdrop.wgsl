// What hangs at the back of the stage, painted here: a winter night over a wood, a city of towers, a gold sunrise of rays.
// An instance's data: which, its light 0..1, the beat.
fn towers(p: vec2f, k: f32, wide: f32, low: f32, high: f32) -> vec3f {  // inside, lit window, edge
  let x = p.x / wide + k * 17.3; let id = floor(x); let u = fract(x) - 0.5;
  let r = hash(vec2f(id, k)); let tall = mix(low, high, r * r);
  // Set back in steps, as they were built in the twenties; a mast on some.
  let y = p.y / tall;
  let half = 0.49 - 0.09 * step(0.62, y) - 0.11 * step(0.80, y) - 0.12 * step(0.92, y);
  var inside = step(abs(u), half) * step(y, 1.0);
  inside = max(inside, step(abs(u), 0.018) * step(y, 1.16) * step(0.5, r));
  let w = vec2f(u * wide / 0.21, p.y / 0.34); let cell = floor(w); let f = fract(w);
  let lit = step(0.52, hash(cell + vec2f(id * 13.0, k * 5.0))) * step(0.22, f.x) * step(f.x, 0.78) * step(0.20, f.y) * step(f.y, 0.74) * step(abs(u), half - 0.03) * step(y, 0.93);
  return vec3f(inside, lit * inside, hash(cell + 9.0));
}
fn surface(v: V) -> Surface {
  let p = v.local.xy; let what = u32(v.inst.x + 0.5); let up = v.inst.y; let beat = v.inst.z;
  let px = max(length(dpdx(p)), length(dpdy(p)));
  var c = vec3f(0);
  if (what == 0u) {
    let y = p.y / 10.0;
    c = mix(vec3f(0.10, 0.20, 0.42), vec3f(0.008, 0.02, 0.085), smoothstep(0.05, 0.85, y));
    let cell = floor(p * 2.6); let at = fract(p * 2.6) - 0.5 - (vec2f(hash(cell), hash(cell + 5.0)) - 0.5) * 0.7;
    c += vec3f(0.7, 0.85, 1.0) * smoothstep(0.055, 0.02, length(at)) * step(0.72, hash(cell + 2.0)) * smoothstep(3.0, 5.5, p.y) * (0.5 + 0.5 * sin(beat * 1.7 + hash(cell) * 40.0));
    let m = length(p - vec2f(5.6, 7.1));
    c += vec3f(0.85, 0.92, 1.0) * (smoothstep(0.98, 0.93, m) * (0.85 + 0.2 * noise(p * 2.2)) + 0.22 * exp(-max(m - 0.9, 0.0) * 1.1));
    // Hills, and rows of firs along them.
    for (var k = 0; k < 3; k++) {
      let f = f32(k); let hill = 3.7 - f * 1.05 + 0.55 * sin(p.x * (0.23 + 0.07 * f) + f * 2.1) + 0.2 * sin(p.x * 0.7 + f);
      let wide = 0.44 + 0.22 * f; let id = floor(p.x / wide + f * 0.37); let u = fract(p.x / wide + f * 0.37) - 0.5;
      let tall = (0.7 + 0.55 * f) * (0.6 + 0.7 * hash(vec2f(id, f))); let h = (p.y - hill + 0.15) / tall;
      let branch = 0.5 * (1.0 - h) * (0.62 + 0.38 * fract(-h * 5.0));
      let fir = step(abs(u), branch) * step(0.0, h) * step(h, 1.0) * step(0.25, hash(vec2f(id, f + 9.0)));
      let snow = mix(vec3f(0.12, 0.21, 0.42), vec3f(0.42, 0.55, 0.78), f * 0.5) * (0.8 + 0.3 * noise(p * vec2f(0.7, 2.0) + f * 7.0));
      c = mix(c, mix(vec3f(0.012, 0.035, 0.07), snow, 0.06 + 0.62 * smoothstep(0.62, 0.80, fract(h * 5.0)) * smoothstep(0.02, 0.2, 0.5 - abs(u) / max(branch, 0.01) * 0.42)), fir);
      c = mix(c, snow, smoothstep(px, -px, p.y - hill));
    }
  } else if (what == 1u) {
    let y = p.y / 10.0;
    c = mix(vec3f(0.42, 0.13, 0.20), vec3f(0.035, 0.022, 0.10), smoothstep(0.1, 0.8, y));
    for (var k = 0; k < 3; k++) {
      let f = f32(k); let t = towers(p, f, 1.9 - 0.35 * f, 5.6 - 1.5 * f, 9.4 - 2.1 * f);
      let wall = mix(vec3f(0.095, 0.040, 0.105), vec3f(0.014, 0.012, 0.032), f * 0.5);
      let light = mix(vec3f(1.0, 0.56, 0.20), vec3f(1.0, 0.80, 0.48), t.z) * (0.45 + 0.30 * f) * (0.6 + 0.4 * step(0.12, fract(t.z * 7.0 + floor(beat * 0.25) * 0.31)));
      c = mix(c, wall * (0.8 + 0.4 * noise(p * vec2f(9.0, 0.3))), t.x);
      c = mix(c, light, t.y * mix(0.4, 1.0, visible(0.12, px)));
    }
  } else {
    let q = p - vec2f(0, 3.2); let a = atan2(q.x, q.y + 0.4) / PI * 14.0; let r = length(q);
    let ray = smoothstep(0.5 - 0.06, 0.5 + 0.06, abs(fract(a) - 0.5) * 2.0);
    c = mix(vec3f(0.20, 0.012, 0.022), vec3f(0.86, 0.34, 0.045), ray) * (0.35 + 1.0 * exp(-r * 0.16));
    let pulse = 0.5 + 0.5 * cos(beat * PI);
    c += vec3f(1.0, 0.62, 0.22) * exp(-r * 0.55) * (0.35 + 0.15 * pulse);
    c += vec3f(1.0, 0.72, 0.34) * 0.5 * smoothstep(0.05, 0.02, abs(fract(r * 0.42 - 0.1) - 0.5)) * visible(0.10, px) * ray;
  }
  // Lit from behind, like a cinema's screen: turned from the lamps in front, which would wash it out.
  var s = plain(vec3f(0), vec3f(0, 0, -1), 1.0);
  s.glow = c * up;
  return s;
}
