// The paving of the terrace and the sky deck (decks_build.blood): big slabs, and what boots have left of the snow on them. Along the
// walls it lies untouched, in the middle it's trodden grey, wet, and here and there swept to ice by the wind.
fn boots(p: vec2f, fp: f32) -> f32 {   // prints: a sole here and there, every way
  let near = visible(0.10, fp); if (near <= 0.0) { return 0.0; }
  var k = 0.0;
  for (var j = 0; j < 2; j++) {
    let g = p / 0.46 + f32(j) * vec2f(0.37, 0.61); let id = floor(g) + f32(j) * 31.0; let a = hash(id) * 6.2832;
    let o = (fract(g) - 0.5 - (vec2f(hash(id + 3.1), hash(id + 7.7)) - 0.5) * 0.4) * 0.46; let q = vec2f(cos(a) * o.x + sin(a) * o.y, cos(a) * o.y - sin(a) * o.x);
    let sole = max(1.0 - smoothstep(0.9, 1.1, length((q - vec2f(0, 0.045)) / vec2f(0.052, 0.085))), 1.0 - smoothstep(0.9, 1.1, length((q + vec2f(0, 0.095)) / vec2f(0.038, 0.045))));
    k = max(k, sole * (0.75 + 0.25 * step(0.4, fract(q.y * 44.0))));
  }
  return k * near;
}
fn surface(v: V) -> Surface {
  let p = v.local.xz; let w = v.world.xz; let fp = max(length(dpdx(p)), length(dpdy(p)));
  let lies = F.weather.x; let fresh = smoothstep(0.35, 0.9, F.weather.y);
  // Slabs 0.9 by 0.6, laid in bond.
  let row = floor(p.y / 0.6); let g = vec2f(fract(p.x / 0.9 + 0.5 * modulo(row, 2.0)), fract(p.y / 0.6)); let id = vec2f(floor(p.x / 0.9 + 0.5 * modulo(row, 2.0)), row);
  let joint = max(smoothstep(0.490, 0.497, abs(g.x - 0.5)), smoothstep(0.485, 0.495, abs(g.y - 0.5))) * visible(0.02, fp);
  var c = srgb(v.color.rgb) * mix(0.78, 1.18, hash(id)) * mix(0.85, 1.12, noise(p * 6.0)) * (1.0 - 0.45 * joint);
  let wide = noise(w * 0.16 + 7.0) * 0.5 + noise(w * 0.62) * 0.32 + noise(w * 2.9) * 0.18;
  let ways = noise(vec2f(w.x * 0.45 + 3.0, w.y * 0.45)) ;
  let print = boots(p, fp);
  // How much is left: nearly all while it snows, patches after a day of visitors.
  let left = mix(wide * 1.05 + 0.16 * ways, 1.0, fresh * 0.55);
  var snow = smoothstep(0.57, 0.70, left + 0.05 * noise(p * 13.0)) * smoothstep(0.05, 0.6, lies);
  let slush = smoothstep(0.46, 0.60, left) * smoothstep(0.05, 0.6, lies);
  let packed = print * snow;
  let wet = smoothstep(0.30, 0.52, noise(w * 0.8 + 11.0) * 0.6 + left * 0.5) * smoothstep(0.0, 0.5, lies);
  c *= mix(1.0, 0.55, wet); var rough = mix(0.82, 0.26, wet);
  c = mix(c, vec3f(0.36, 0.38, 0.41), slush * 0.55 * (1.0 - snow));
  let white = snow_color(v.world) * mix(1.0, 0.86, packed) * mix(0.90, 1.0, noise(p * 3.1));
  c = mix(c, white, snow); rough = mix(rough, 0.85, max(snow, slush * 0.7));
  // The snow stands a little proud of the stone.
  let e = 0.02; let h = vec2f(noise((p + vec2f(e, 0)) * 9.0) - noise((p - vec2f(e, 0)) * 9.0), noise((p + vec2f(0, e)) * 9.0) - noise((p - vec2f(0, e)) * 9.0));
  let n = normalize(vec3f(-h.x * 0.55 * snow, 1.0, -h.y * 0.55 * snow));
  var s = plain(c, n, rough); s.kind = select(K_PLAIN, K_SNOW, snow > 0.5); s.open = 1.0 - 0.25 * packed;
  return s;
}
