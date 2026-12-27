// Ferry terminals, pier sheds, timber fenders, decking and ferries.
// code.x is material + 64 * roof; code.y is variant + 4 * face width in dm.
fn surface(v: V) -> Surface {
  let code = i32(round(v.code.x));
  let material = code % 64;
  let roof = ((code / 64) & 1) != 0;
  let param = i32(floor(v.code.y + 0.0005));
  let variant = param % 4;
  let width = f32(param / 4) * 0.1;
  let p = v.uv;
  let dx = dpdx(p);
  let dy = dpdy(p);
  let fp = max(abs(dx) + abs(dy), vec2f(1e-4));
  let n = normalize(v.normal);
  let rel_dx = dpdx(v.rel);
  let rel_dy = dpdy(v.rel);
  let h = v.world.y;
  let night = F.sun_color.w;
  let pier = material == 60;
  let white = srgb(vec3f(0.86, 0.87, 0.86));
  let wood = srgb(vec3f(0.43, 0.36, 0.28));
  var s = plain(white, n, 0.52);
  var exposure = 0.87;
  if (roof) {
    if (pier) {
      let seam = centered_stripes(p.x / 0.78, 0.045, fp.x / 0.78);
      s.color = srgb(vec3f(0.57, 0.60, 0.60)) * (0.91 + 0.13 * noise(p * 0.47) - 0.21 * seam);
      s.metal = 0.34;
      s.rough = 0.48;
    } else if (variant == 1) {
      let seam = centered_stripes(p.x / 0.16, 0.09, fp.x / 0.16);
      s.color = wood * (0.86 + 0.26 * noise(p * vec2f(15.0, 0.7))) * (1.0 - 0.55 * seam);
      s.rough = 0.82;
      exposure *= 0.53 + 0.47 * noise(p * 0.36);
    }
  } else if (pier && variant == 1) {
    let blocks = city_joints(p, fp, vec2f(0.21, 0.076), 0.010);
    let brick = scan_grad(M_RED_BRICK, p, dx, dy);
    s.color = mix(srgb(vec3f(0.52, 0.29, 0.21)) * (1.0 + 0.26 * blocks.y),
      srgb(vec3f(0.59, 0.55, 0.49)), 0.72 * blocks.x) * mix(vec3f(1), brick.tint, 0.36);
    s.color *= mix(0.54, 1.0, smoothstep(1.0, 5.0, h));
    s.normal = city_scan_normal(n, rel_dx, rel_dy, dx, dy, brick.slope * 0.48);
    s.rough = max(0.64, brick.rough);
  } else if (pier && variant != 3) {
    let panels = variant == 2;
    let size = select(vec2f(1.6, 3.3), vec2f(2.0, 4.5), panels);
    let q = p / size;
    let cell = floor(q);
    let frame = max(centered_stripes(q.x, 0.067, fp.x / size.x),
      stripes(q.y - select(0.0, 0.75, panels), select(0.068, 0.70, panels), fp.y / size.y));
    let shade = mix(0.89, 1.1, hash(cell));
    s.color = srgb(select(vec3f(0.73, 0.75, 0.74), vec3f(0.65, 0.69, 0.71), panels));
    s.metal = 0.28;
    let pane = 1.0 - frame;
    s = city_glass(s, srgb(select(vec3f(0.25, 0.34, 0.37), vec3f(0.21, 0.27, 0.31), panels)) * shade, pane, 0.16);
    s.glow = CITY_WARM_WINDOW * (pane * select(0.28, 0.24 * step(0.97, shade), panels) * night);
  } else if (pier) {
    s.metal = 0.16;
    // Terminal fascia lettering reads as a row of blue capitals at street distance.
    let x = p.x / 0.62;
    let glyph = band(fract(x), 0.11, 0.83, fp.x / 0.62) * step(0.20, hash(vec2f(floor(x), 17)));
    let fascia = band(p.y, 0.20, 0.90, fp.y) * step(25.0, width);
    s.color = mix(white, srgb(vec3f(0.08, 0.24, 0.48)), glyph * fascia);
  } else if (variant <= 1) {
    let piling = centered_stripes(p.x / 0.40, 0.84, fp.x / 0.40);
    let wet = 1.0 - smoothstep(0.4, 2.7, h + noise(p * vec2f(4.0, 0.9)) * 0.34);
    let grain = noise(p * vec2f(16.0, 0.55));
    s.color = wood * (0.86 + 0.29 * grain) * select(mix(0.57, 1.0, piling), 1.0, variant == 1);
    s.color *= mix(vec3f(1), vec3f(0.41, 0.52, 0.38), wet);
    s.rough = mix(0.85, 0.46, wet);
    exposure *= 1.0 - wet;
  } else {
    let ferry = variant == 3;
    let deck = select(1.5, 4.5, ferry);
    let row = select(1.2, 3.0, ferry);
    let y = select((h - 1.4) / row, fract((h - deck) / row), ferry);
    let window = band(y, 0.35, 0.80, fp.y / row) * step(deck, h)
      * (1.0 - centered_stripes(p.x / 1.4, 0.13, fp.x / 1.4));
    let hull = mix(srgb(vec3f(0.10, 0.12, 0.14)), select(white, srgb(vec3f(0.83, 0.38, 0.10)), ferry), smoothstep(0.25, 0.46, h));
    let stripe = select(0.0, band(h, deck - 0.17, deck + 0.17, fp.y), ferry);
    s.color = mix(hull, white, stripe);
    s = city_glass(s, srgb(vec3f(0.13, 0.18, 0.22)), window, 0.20);
    s.glow = CITY_WARM_WINDOW * (0.28 * window * night);
  }
  s.open = mix(0.77, 0.97, max(smoothstep(1.0, 15.0, p.y), max(n.y, 0.0)));
  return city_snow(s, v, exposure, 0.0);
}
