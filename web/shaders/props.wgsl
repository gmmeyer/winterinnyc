// Street furniture (props_models.blood). A vertex's data: material (P_*), how far snow lifts it (m), its share of
// the sky, a number of the material's own; its color's alpha: how much of the color is its own, the rest being the
// instance's (data.rgb, sRGB). The instance's data.w: a signal's phase, a pole's fittings, a stair's yaw...
const P_PAINT = 0; const P_GALV = 1; const P_STAINLESS = 2; const P_IRON = 3; const P_RUBBER = 4; const P_SCREEN = 5;
const P_AD = 6; const P_PICTURE = 7; const P_SNOW = 8; const P_ICE = 9; const P_PLYWOOD = 10; const P_LENS = 11;
const P_SIGNAL = 12; const P_WALK = 13; const P_GLOBE = 14; const P_STAVES = 15; const P_CANVAS = 16; const P_STONE = 17;
const P_GREENS = 18; const P_LIT = 19; const P_STAIRS = 20; const P_HOLES = 21; const P_SOLAR = 22; const P_WOOD = 23;
@group(2) @binding(0) var sign_names: texture_2d<f32>;
@group(2) @binding(1) var street_glyphs: texture_2d<f32>;
@group(2) @binding(2) var street_names: texture_2d<f32>;
@group(2) @binding(3) var art: texture_2d<f32>;

// How high snow stands at a place (times its thickness): it comes with the cover and piles up while it falls.
fn snow_rise(world: vec3f) -> f32 {
  let cover = smoothstep(0.1, 0.85, F.weather.x) * (0.85 + 0.3 * F.weather.y);
  return cover * (0.6 + 0.8 * (noise(world.xz * 1.7) * 0.35 + noise(world.xz * 6.0 + world.y) * 0.35 + noise(world.xz * 23.0) * 0.3));
}
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  var p = i.p; let w = inst.data.w; let own = i.data.w; let kind = i32(i.data.x + 0.5);
  // Parts only some have: a light's own pole (9), a pole's third wire pin (7) and transformer (8).
  if (kind != P_SNOW && own > 6.5 && own < 9.5 && (kind == P_GALV || kind == P_PAINT)) {
    let bits = u32(w + 0.5);
    if ((own > 8.5 && w > 0.5) || (own > 7.5 && own < 8.5 && (bits & 1u) == 0u) || (own < 7.5 && (bits & 2u) == 0u)) { p = vec3f(0); }
  }
  if (i.data.y > 0.0) {
    let size = inst.size * inst.scale;
    p.y += i.data.y * snow_rise(inst.pos + rotate(inst.turn, i.p * size)) / size.y;
  }
  return Local(p, i.n.xyz);
}
fn grain_noise(p: vec2f) -> f32 { return noise(p) * 0.6 + noise(p * 2.7 + 5.0) * 0.4; }
fn read_art(px: vec2f, size: vec2f, uv: vec2f, dx: vec2f, dy: vec2f) -> vec3f {  // uv from the bottom left
  let k = vec2f(1, -1) * size / 2048.0; let q = clamp(uv, vec2f(0.004), vec2f(0.996));
  return textureSampleGrad(art, smooth_clamp, (px + vec2f(q.x, 1.0 - q.y) * size) / 2048.0, dx * k, dy * k).rgb;
}
// Where a signal is in its cycle: blood/signals.blood has the same numbers.
fn signal_phase(offset: f32) -> f32 { return fract(F.cam.w / 60.0 + offset); }
// The steps under a stair's opening, found by following the look down from the ground (local meters; the way down is
// -x, 0.62 for each meter along). Returns color and light of their own.
fn stairwell(p0: vec3f, dir: vec3f, green: bool) -> array<vec3f, 2> {
  let d = normalize(vec3f(dir.x, min(dir.y, -0.02), dir.z)); let lamp = vec3f(1.0, 0.86, 0.62);
  let k_z = select((-0.8 - p0.z) / d.z, (0.8 - p0.z) / d.z, d.z > 0.0);
  let top = 2.05; let run = 0.29; let slope = 0.62;
  // The line of the steps' noses, then the step it falls on.
  let k_s = max((p0.y - (p0.x - top) * slope) / max(-(d.y - d.x * slope), 1e-3), 0.0);
  let k_x = select(1e3, (-2.0 - p0.x) / d.x, d.x < 0.0);
  // Past the opening's end the way goes on under the street: a landing 2.5 m down and a tiled wall across it.
  let k_f = (-2.5 - p0.y) / d.y; let k_b = select(1e3, (-4.4 - p0.x) / d.x, d.x < 0.0);
  let lip = k_x < min(k_z, k_s) && p0.y + d.y * k_x > -0.35;
  let k = select(min(min(k_z, k_b), min(k_s, k_f)), k_x, lip);
  let p = p0 + d * k; var c = vec3f(0.35, 0.34, 0.32);
  if (!lip && k == min(k_z, k_b)) {
    let tile = vec2f(select(p.z, p.x, k_z < k_b), p.y) / vec2f(0.15, 0.075); let wide = k * 0.0016 / 0.075;
    let joint = max(centered_stripes(tile.x + 0.5 * modulo(floor(tile.y), 2.0), 0.07, wide * 0.5), stripes(tile.y, 0.12, wide));
    c = vec3f(0.62, 0.62, 0.58) * (1.0 - 0.3 * joint * visible(1.0, wide * 0.6));
    if (k_z < k_b) { c = mix(c, vec3f(0.35, 0.36, 0.37), step(abs(p.y - max((p.x - top) * slope, -2.5) - 0.85), 0.025)); }
    c = mix(c, vec3f(0.03, 0.14, 0.07), band(p.y, -0.92, -0.80, k * 0.0016));
  } else if (!lip && k_f < k_s) { c = vec3f(0.2, 0.195, 0.185); }
  else if (!lip) {
    let s = fract((top - p.x) / run);
    c = mix(vec3f(0.30, 0.295, 0.28), vec3f(0.17), smoothstep(0.70, 0.74, s));
    c = mix(c, vec3f(0.62, 0.5, 0.1), step(s, 0.13));
    // Snow blown and trodden onto the first steps.
    let lies = smoothstep(0.35, 0.65, noise(p.xz * 5.0) + 0.45 * F.weather.x - (top - p.x) * 0.42) * step(s, 0.72);
    c = mix(c, vec3f(0.7, 0.73, 0.77), lies * smoothstep(0.1, 0.5, F.weather.x));
  }
  let down = -p.y; let sky = exp(-down * 1.15);
  let own = c * lamp * smoothstep(0.3, 2.2, down) * mix(0.16, 0.045, F.sun_color.w);
  return array<vec3f, 2>(c * sky, own);
}
fn surface(v: V) -> Surface {
  let kind = i32(v.data.x + 0.5); let own = v.data.w; let night = F.sun_color.w;
  let n = normalize(v.normal); let uv = v.uv; let dx = dpdx(uv); let dy = dpdy(uv);
  let wx = dpdx(v.world); let wy = dpdy(v.world); let pixel = max(length(wx), length(wy));
  let ln = abs(v.local_normal); let away = length(v.rel);
  // Flat coordinates on whichever way it faces (m, the model's own axes), for scans and stains.
  var flat = select(select(v.local.xy, v.local.zy, ln.x > ln.z), v.local.xz, ln.y > 0.7) + v.seed * 7.0;
  var color = srgb(mix(v.inst.rgb * v.color.rgb, v.color.rgb, v.color.a));
  var s = plain(color, n, 0.5); s.open = v.data.z;
  var dusting = 1.0; var stains = 0.0; var lumps = 0.0;
  let near = visible(0.02, pixel);
  switch kind {
    case P_PAINT: { s.rough = 0.42; lumps = 0.25; stains = 1.0;
      s.color *= 0.9 + 0.2 * grain_noise(flat * 3.0); }
    case P_GALV: {   // spangled zinc, dulled
      let spangle = hash(floor(flat * 90.0 + 3.0 * grain_noise(flat * 40.0)));
      let dull = grain_noise(flat * 4.0);
      s.color *= mix(1.0, 0.86 + 0.28 * spangle, near) * (0.75 + 0.4 * dull);
      s.metal = 0.75; s.rough = 0.42 + 0.22 * dull; stains = 1.0; }
    case P_STAINLESS: {
      s.metal = 0.9; s.rough = 0.3 + 0.12 * grain_noise(flat * vec2f(1.0, 60.0)) * near + 0.08 * grain_noise(flat * 2.0); stains = 0.6; }
    case P_IRON: {   // many coats of paint over castings, chipped at the edges of things
      let chip = smoothstep(0.70, 0.78, grain_noise(flat * 26.0) * 0.6 + grain_noise(flat * 6.0) * 0.4) * visible(0.02, pixel);
      s.color = mix(s.color * (0.85 + 0.3 * grain_noise(flat * 5.0)), vec3f(0.12, 0.05, 0.025), chip * 0.8);
      s.rough = mix(0.45, 0.85, chip); lumps = 1.0; stains = 1.0; }
    case P_RUBBER: { s.rough = 0.72; lumps = 0.4; stains = 0.5; }
    case P_SCREEN: { s.rough = 0.12; s.kind = K_GLASS; dusting = 0.0; }
    case P_AD: {
      let changing = own < 3.0; let base = floor(v.seed * 8.0) + own * 3.0;
      let slot = F.cam.w / 8.0 + v.seed * 5.0;
      let which = u32(base + select(0.0, floor(slot), changing)) % 8u;
      let c = read_art(vec2f(f32(which % 4u) * 384.0, f32(which / 4u) * 672.0), vec2f(384, 672), uv, dx, dy);
      s.color = c * 0.12; s.rough = 0.14; s.kind = K_GLASS; dusting = 0.0;
      // Backlit: brighter in the middle of a poster's tubes; a screen is even and steps down at night.
      let day = select(0.10, 0.55, changing);
      s.glow = c * mix(day, select(0.30, 0.26, changing), night) * select(0.82 + 0.18 * sin(uv.y * 3.1416), 1.0, changing); }
    case P_PICTURE: {
      let c = textureSampleGrad(art, smooth_clamp, uv, dx, dy).rgb;
      s.color = c * color; s.rough = 0.35; stains = 0.3; dusting = 0.0;
      s.glow = c * own * mix(0.0, 0.16, night); }
    case P_SNOW: {
      let p = v.world.xz + v.world.y * 0.37;
      let g = scan_grad(M_SNOW, p * 1.3, wx.xz * 1.3, wy.xz * 1.3);
      s.color = snow_color(v.world) * mix(vec3f(1), g.tint, 0.25);
      let k = visible(0.05, pixel); let c = grain_noise(p * 13.0);
      let bump = vec2f(grain_noise((p + vec2f(0.012, 0)) * 13.0) - c, grain_noise((p + vec2f(0, 0.012)) * 13.0) - c) * 1.6 * k;
      s.normal = normalize(n + vec3f(g.slope.x * 0.45 - bump.x, 0, g.slope.y * 0.45 - bump.y));
      s.rough = 0.85; s.kind = K_SNOW; dusting = 0.0; }
    case P_ICE: { s.color = vec3f(0.55, 0.64, 0.70); s.rough = 0.08; s.kind = K_GLASS; dusting = 0.0; }
    case P_PLYWOOD: {   // sheets 1.2 m wide side by side, painted unless bare
      let sheet = uv.x / 1.0; let seam = centered_stripes(sheet, 0.012, length(vec2f(dx.x, dy.x)));
      let g = grain_noise(uv * vec2f(3.0, 60.0)) * 0.6 + grain_noise(uv * vec2f(9.0, 200.0)) * 0.4;
      let tone = hash(vec2f(floor(sheet + 0.5), floor(v.seed * 97.0)));
      s.color *= (0.86 + 0.2 * tone) * mix(1.0, 0.8 + 0.4 * g, 0.5 * visible(0.01, pixel)) * (1.0 - 0.6 * seam);
      s.rough = 0.62; stains = 0.8;
      if (own > 0.5 && n.y < 0.5) {
        // POST NO BILLS, stencilled now and then.
        let q = (uv - vec2f(0.55, 0.42)) / vec2f(1.5, 0.281);
        if (v.seed > 0.62 && all(q > vec2f(0)) && all(q < vec2f(1))) {
          let m = read_art(vec2f(0, 1888), vec2f(512, 96), q, dx / vec2f(1.5, 0.281), dy / vec2f(1.5, 0.281)).r;
          s.color = mix(s.color, vec3f(0.7), m * (0.65 + 0.3 * grain_noise(uv * 30.0)));
        }
      } }
    case P_LENS: { s.color *= 0.5; s.rough = 0.25; dusting = 0.0;
      s.glow = color * night * select(5.0, 1.5, own > 0.5); }
    case P_SIGNAL: {
      let p = signal_phase(v.inst.w);
      let green = p < 0.43; let red = p >= 0.48; let on = select(select(red, !green && !red, own > 0.5), green, own > 1.5);
      let tint = select(select(vec3f(1.0, 0.035, 0.015), vec3f(1.0, 0.36, 0.0), own > 0.5), vec3f(0.0, 0.85, 0.42), own > 1.5);
      // A lens over a grid of diodes.
      let q = uv * 85.0; let dots = mix(1.0, 0.55 + 0.9 * smoothstep(0.55, 0.15, length(fract(vec2f(v.local.x, v.local.y) * 85.0) - 0.5)), visible(0.012, pixel));
      s.color = tint * 0.05 + 0.012; s.rough = 0.18; s.kind = K_GLASS; dusting = 0.0;
      s.glow = tint * select(0.0, dots * mix(1.7, 0.6, night), on); }
    case P_WALK: {
      let since = fract(signal_phase(v.inst.w) - 0.5);
      let go = since < 0.18; let flash = since >= 0.18 && since < 0.40;
      let hand = read_art(vec2f(1536, 384), vec2f(128), uv, dx, dy).r; let walker = read_art(vec2f(1664, 384), vec2f(128), uv, dx, dy).r;
      let dots = mix(1.0, 0.5 + smoothstep(0.55, 0.15, length(fract(uv * 32.0) - 0.5)), visible(0.012, pixel));
      let shown = select(hand * vec3f(1.0, 0.24, 0.01) * select(1.0, step(0.5, fract(F.cam.w)), flash), walker * vec3f(0.85, 0.9, 1.0), go);
      s.color = vec3f(0.015); s.rough = 0.2; s.kind = K_GLASS; dusting = 0.0;
      s.glow = shown * dots * mix(2.0, 0.5, night); }
    case P_GLOBE: {   // milk glass, green (open all hours) or red on its upper half... the lower half white
      let red = v.inst.w > 7.0; let tint = select(vec3f(0.02, 0.30, 0.12), vec3f(0.50, 0.03, 0.02), red);
      s.color = mix(tint, vec3f(0.8), smoothstep(0.02, -0.02, v.local_normal.y + 0.08) * 0.9);
      s.rough = 0.15; s.kind = K_GLASS; dusting = 0.5;
      s.glow = s.color * night * (0.45 + 0.35 * sat(dot(n, normalize(-v.rel)))); }
    case P_STAVES: {   // cedar staves gone gray, or a steel tank
      let around = atan2(v.local.x, v.local.z) / 6.2832 * 92.0; let g = floor(around);
      let steel = v.inst.w > 0.5;
      if (steel) { s.color = srgb(vec3f(0.52, 0.55, 0.56)) * (0.8 + 0.3 * grain_noise(flat * vec2f(4.0, 0.5))); s.rough = 0.5; }
      else {
        let seam = centered_stripes(around, 0.1, pixel / 0.15);
        let weather = grain_noise(vec2f(around * 0.7, v.local.y * 0.35));
        s.color *= (0.72 + 0.5 * hash(vec2f(g, v.seed * 31.0))) * (0.7 + 0.5 * weather) * (1.0 - 0.6 * seam)
          * mix(1.0, 0.8 + 0.4 * noise(vec2f(around * 6.0, v.local.y * 2.5)), visible(0.03, pixel));
        // Wet streaks where it weeps, frozen white low down.
        let weep = smoothstep(0.62, 0.8, noise(vec2f(around * 0.45, v.local.y * 0.12 + v.seed * 9.0)));
        s.color = mix(s.color, s.color * 0.45, weep);
        s.color = mix(s.color, vec3f(0.62, 0.68, 0.74), weep * smoothstep(4.9, 3.0, v.local.y) * 0.75 * F.weather.x);
        s.rough = mix(0.85, 0.35, weep);
      }
      lumps = 0.3; }
    case P_CANVAS: { s.rough = 0.9; s.color *= 0.85 + 0.3 * grain_noise(flat * vec2f(9.0, 1.5)); }
    case P_STONE: {
      let g = scan_grad(M_CONCRETE, flat, select(select(wx.xy, wx.zy, ln.x > ln.z), wx.xz, ln.y > 0.7), select(select(wy.xy, wy.zy, ln.x > ln.z), wy.xz, ln.y > 0.7));
      s.color *= g.tint * (0.8 + 0.3 * grain_noise(flat * 160.0) * near); s.rough = 0.8; stains = 0.8; }
    case P_GREENS: {
      let needles = noise(vec2f(uv.x * 900.0, uv.y * 160.0));
      s.color *= mix(1.0, 0.45 + 1.2 * needles, visible(0.004, pixel) * 0.8) * (0.7 + 0.6 * grain_noise(flat * 9.0)); s.rough = 0.75; s.kind = K_LEAF;
      s.normal = normalize(n + (vec3f(needles, noise(uv * 500.0), needles) - 0.5) * 0.8); dusting = 1.0; }
    case P_LIT: { s.color *= 0.6; s.rough = 0.3; dusting = 0.0; s.glow = color * own * mix(0.9, 0.8, night); }
    case P_STAIRS: {
      let yaw = modulo(v.inst.w, 10.0); let c = cos(yaw); let k = sin(yaw);
      let dir = vec3f(c * v.rel.x - k * v.rel.z, v.rel.y, k * v.rel.x + c * v.rel.z);
      let inside = stairwell(vec3f(v.local.x, 0.0, v.local.z), dir, true);
      s.color = inside[0]; s.glow = inside[1]; s.rough = 0.9; s.normal = vec3f(0, 1, 0); dusting = 0.0; }
    case P_HOLES: {   // a sheet of drilled steel
      let d = 0.028; let q = vec2f(uv.x / d + 0.5 * modulo(floor(uv.y / d), 2.0), uv.y / d);
      let hole = mix(0.26, smoothstep(0.32, 0.26, length(fract(q) - 0.5)), visible(d, pixel));
      s.metal = 0.85 * (1.0 - hole); s.rough = 0.38; s.color *= 1.0 - 0.9 * hole; stains = 0.4; }
    case P_SOLAR: {
      let q = uv * 2.0; let line = max(centered_stripes(q.x, 0.04, max(abs(dx.x), abs(dy.x)) * 2.0), centered_stripes(q.y, 0.04, max(abs(dx.y), abs(dy.y)) * 2.0));
      s.color = mix(color, vec3f(0.4), line * 0.6); s.rough = 0.1; s.kind = K_GLASS; }
    case P_WOOD: {
      let g = grain_noise(uv.yx * vec2f(4.0, 90.0)) ;
      s.color *= mix(1.0, 0.65 + 0.7 * g, visible(0.012, pixel)) * (0.8 + 0.4 * grain_noise(flat * 1.7)); s.rough = 0.8; stains = 0.5; lumps = 0.4; }
    default: {}
  }
  if (lumps > 0.0) {   // brushwork and dents
    let k = lumps * visible(0.03, pixel); let c = grain_noise(flat * 45.0);
    let b = vec2f(grain_noise((flat + vec2f(0.004, 0)) * 45.0) - c, grain_noise((flat + vec2f(0, 0.004)) * 45.0) - c);
    s.normal = normalize(s.normal + (cross(n, vec3f(0.3, 0.8, 0.5)) * b.x + cross(n, vec3f(0.8, -0.1, 0.6)) * b.y) * k * 0.5);
  }
  // Salt and slush thrown up from the street: a gray tide a hand or two high, dried white at its edge.
  if (stains > 0.0 && v.local.y < 1.2) {
    let edge = v.local.y * 2.4 + (grain_noise(flat * vec2f(7.0, 2.0) + v.seed) - 0.5) * 0.9;
    let salt = smoothstep(0.95, 0.15, edge) * stains * smoothstep(0.0, 0.5, F.weather.x);
    let crust = salt * (0.35 + 0.65 * smoothstep(0.45, 0.7, grain_noise(flat * 11.0)));
    s.color = mix(s.color, vec3f(0.42, 0.42, 0.41), crust * 0.5); s.rough = mix(s.rough, 0.9, crust); s.metal *= 1.0 - 0.8 * crust;
  }
  if (dusting > 0.0) {
    let lies = snow_amount(n, v.world, dusting * smoothstep(0.2, 0.6, v.data.z)) * smoothstep(-0.25, 0.4, v.local.y + noise(v.world.xz * 9.0) * 0.3 - 0.15);
    s.color = mix(s.color, snow_color(v.world), lies); s.rough = mix(s.rough, 0.85, lies); s.metal *= 1.0 - lies; s.glow *= 1.0 - lies;
    if (lies > 0.5) { s.kind = K_SNOW; }
  }
  return s;
}
