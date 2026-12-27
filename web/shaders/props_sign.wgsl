// Street name blades, shops' signs and awnings (props_signs.blood). A vertex is a share of the sign's size (p) plus
// meters (data.xyz), so boards of every size keep frames of one width; data.w is its part. color.r: how far snow
// lifts it (tenths of a meter); color.g: a letter's layer; color.b 1: its normal stretches with the sign.
// The instance's data: a shop's name (row of sign_names) + 64 x its kind, width, height, reach; a street's name, length, blade's height, 0.
const S_FACE = 0; const S_EDGE = 1; const S_LETTERS = 2; const S_FASCIA = 3; const S_CLOTH = 4; const S_VALANCE = 5;
const S_METAL = 6; const S_STEEL = 7; const S_SNOW = 8; const S_STREET = 9; const S_ALUMINUM = 10; const S_SIDE = 11;
const BOARD = 0; const LIGHT_BOX = 1; const CHANNEL = 2; const BLADE = 3; const BANNER = 4; const FABRIC = 5; const RIBBED = 6; const DOME = 7;
@group(2) @binding(0) var sign_names: texture_2d<f32>;
@group(2) @binding(1) var street_glyphs: texture_2d<f32>;
@group(2) @binding(2) var street_names: texture_2d<f32>;
@group(2) @binding(3) var art: texture_2d<f32>;
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let size = inst.size * inst.scale;
  var m = i.p * size + i.data.xyz;
  if (i.color.r > 0.0) {
    let w = inst.pos + rotate(inst.turn, m);
    m.y += i.color.r * 0.1 * smoothstep(0.1, 0.85, F.weather.x) * (0.85 + 0.3 * F.weather.y) * (0.6 + 0.8 * (noise(w.xz * 2.1) * 0.5 + noise(w.xz * 7.0) * 0.5));
  }
  return Local(m / size, select(i.n.xyz * size, i.n.xyz, i.color.b > 0.5));
}
fn rnd(seed: f32, salt: f32) -> f32 { return hash(vec2f(floor(seed * 1024.0) + salt * 3.7, salt * 13.1 + 7.0)); }
fn hsv(h: f32, s: f32, v: f32) -> vec3f { return v * mix(vec3f(1), clamp(abs((h * 6.0 + vec3f(0, 4, 2)) % vec3f(6.0) - 3.0) - 1.0, vec3f(0), vec3f(1)), s); }
struct Fit { at: vec2f, k: vec2f, inside: f32 }   // in sign_names, texture units per unit of uv
// A shop's name as big as fits a face `size` m big inside `margin` m.
fn fit_name(name: f32, uv: vec2f, size: vec2f, margin: vec2f) -> Fit {
  let width = textureLoad(sign_names, vec2i(i32(name), i32(textureDimensions(sign_names).y) - 1), 0).r;
  let area = max(size - 2.0 * margin, vec2f(0.01));
  let cell = min(area.y, area.x / max(width * 8.0, 0.5));
  let q = (uv - 0.5) * size / cell;
  let corner = vec2f(floor(name / 32.0), modulo(name, 32.0));
  let at = clamp(vec2f(0.5 + q.x / 8.0, 0.5 - q.y), vec2f(0.0), vec2f(1.0));
  return Fit((corner + at) / vec2f(2, 32), size / cell / vec2f(16.0, -32.0), step(abs(q.x), 4.0 * width + 0.15) * step(abs(q.y), 0.5));
}
fn keep(v: V) -> bool {
  if (v.data.w < 1.5 || v.data.w > 2.5) { return true; }
  let f = fit_name(modulo(floor(v.inst.x + 0.5), 64.0), v.uv, v.inst.yz, vec2f(0.0));
  let level = log2(max(length(v.rel) * F.lens.z * 2.0 / F.size.y / v.inst.z * abs(f.k.y) * 2048.0, 1.0));
  return textureSampleLevel(sign_names, smooth_clamp, f.at, level).r * f.inside > 0.5;
}
fn pen(t: vec4f) -> f32 { return (floor(t.g * 255.0 + 0.5) * 256.0 + floor(t.b * 255.0 + 0.5)) / 256.0; }
// How much of a street's name covers p (m from the middle of the blade's bottom edge): characters from an atlas of
// distances, found by halving the list of where each starts.
fn street_name(name: i32, p: vec2f, size: vec2f, em: f32, margin: f32, dx: vec2f, dy: vec2f) -> f32 {
  let first = vec2i(name % 64 * 32, name / 64);
  let width = pen(textureLoad(street_names, first + vec2i(31, 0), 0));
  let k = vec2f(1.0 / (min(1.0, max(size.x - 2.0 * margin, 0.01) / max(width * em, 0.01)) * em), 1.0 / em);
  let t = vec2f(p.x * k.x + 0.5 * width, (p.y - 0.5 * size.y) * k.y + 0.35);
  let tx = dx * k; let ty = dy * k; let pixel = max(length(tx), length(ty));
  if (t.x < -0.3 || t.x > width + 0.3 || t.y < -0.4 || t.y > 1.0) { return 0.0; }
  var lo = 0; var hi = 31;
  for (var i = 0; i < 5; i++) {
    let mid = (lo + hi + 1) / 2;
    if (pen(textureLoad(street_names, first + vec2i(mid, 0), 0)) <= t.x) { lo = mid; } else { hi = mid - 1; }
  }
  let atlas = vec2f(1024, 432); let g = vec2f(48, -48) / atlas; var d = 0.0;
  for (var i = max(lo - 1, 0); i <= min(lo + 1, 31); i++) {
    let c = textureLoad(street_names, first + vec2i(i, 0), 0); let glyph = i32(c.r * 255.0 + 0.5) - 1;
    let at = vec2f(8, 54) + vec2f(t.x - pen(c), -t.y) * 48.0;
    if (glyph < 0 || any(at < vec2f(0.5)) || any(at > vec2f(63.5, 71.5))) { continue; }
    d = max(d, textureSampleGrad(street_glyphs, smooth_clamp, (vec2f(f32(glyph % 16), f32(glyph / 16)) * vec2f(64, 72) + at) / atlas, tx * g, ty * g).r);
  }
  let ink = sat((d - 0.5) / max(pixel * 4.0, 1e-4) + 0.5);
  return mix(ink, 0.3, smoothstep(0.12, 0.4, pixel));
}
fn surface(v: V) -> Surface {
  let part = i32(v.data.w + 0.5); let night = F.sun_color.w; let seed = v.seed;
  let uv = v.uv; let dx = dpdx(uv); let dy = dpdy(uv); let n = normalize(v.normal);
  let wx = dpdx(v.world); let wy = dpdy(v.world); let pixel = max(length(wx), length(wy));
  var s = plain(vec3f(0.5), n, 0.5); s.open = 0.7;
  if (part == S_SNOW) {
    let g = scan_grad(M_SNOW, v.world.xz * 1.3, wx.xz * 1.3, wy.xz * 1.3);
    s.color = snow_color(v.world) * mix(vec3f(1), g.tint, 0.25); s.rough = 0.85; s.kind = K_SNOW; s.open = 0.85;
    s.normal = normalize(n + vec3f(g.slope.x, 0, g.slope.y) * 0.45);
    return s;
  }
  let grime = noise(v.world.xz * 3.0 + v.world.y * 5.0) * 0.6 + noise(v.world.xz * 11.0 + v.world.y * 17.0) * 0.4;
  if (part == S_STREET) {
    let size = v.inst.yz; let big = size.y > 0.45; let p = vec2f((uv.x - 0.5) * size.x, uv.y * size.y);
    let q = abs(p - vec2f(0, 0.5 * size.y)) - (0.5 * size - 0.052);
    let ring = length(max(q, vec2f(0))) + min(max(q.x, q.y), 0.0) - 0.03;
    let border = band(ring, -0.006, 0.006, pixel);
    let ink = street_name(i32(v.inst.x + 0.5), p, size, select(0.25, 0.36, big), select(0.12, 0.15, big), dx * size, dy * size);
    s.color = mix(vec3f(0.0, 0.125, 0.055), vec3f(0.80, 0.82, 0.80), max(border, ink)) * (0.88 + 0.16 * grime);
    s.rough = 0.38; s.open = 0.8;
    // Sheeting that throws lights back.
    s.glow = s.color * 0.05 * night;
  } else if (part == S_STEEL || part == S_ALUMINUM) {
    s.color = select(vec3f(0.30, 0.31, 0.32), vec3f(0.42, 0.43, 0.44), part == S_ALUMINUM) * (0.75 + 0.4 * grime); s.metal = 0.75; s.rough = 0.45;
  } else {
    let code = floor(v.inst.x + 0.5); let name = modulo(code, 64.0); let kind = i32(floor(code / 64.0)); let size = v.inst.yz; let reach = v.inst.w;
    // The shop's colors: bold with light letters, light with bold ones, dark with yellow or light ones, yellow with red.
    let scheme = rnd(seed, 1.0); var hue = rnd(seed, 2.0);
    hue = select(select(hue, 0.12, hue < 0.62), select(0.62, 0.0, hue < 0.25), hue < 0.5);
    let bold = hsv(hue, mix(0.65, 0.88, rnd(seed, 3.0)), mix(0.36, 0.62, rnd(seed, 4.0))); let light = vec3f(0.90, 0.88, 0.81);
    var face = bold; var ink = light; var rim = bold * 0.4;
    if (scheme > 0.42 && scheme <= 0.68) { face = light; ink = bold * 0.8; rim = light; }
    else if (scheme > 0.68 && scheme <= 0.88) { face = vec3f(0.10, 0.10, 0.11); ink = select(light, vec3f(0.96, 0.78, 0.24), rnd(seed, 5.0) < 0.5); rim = face; }
    else if (scheme > 0.88) { face = vec3f(0.92, 0.72, 0.16); ink = vec3f(0.70, 0.10, 0.09); rim = light; }
    if (kind == BANNER) { face = select(vec3f(0.92, 0.80, 0.22), light, scheme < 0.5); ink = select(vec3f(0.70, 0.10, 0.08), bold * 0.8, scheme < 0.5); rim = face; }
    let striped = kind < DOME && kind == FABRIC && rnd(seed, 7.0) < 0.3;
    // Where the name goes, read once for all of them.
    let dome_front = kind == DOME && part == S_CLOTH && uv.y < 0.5; let sign_face = part == S_FACE;
    var tuv = uv; var tsize = size; var margin = vec2f(0.12, 0.1) * min(size.y, 1.2); var turn = false;
    if (kind == BLADE) { turn = size.y > size.x * 1.15; tsize = vec2f(size.x * 0.86, size.y); margin = vec2f(0.1, 0.08) * tsize.x;
      if (turn) { tuv = vec2f(uv.y, 1.0 - uv.x); tsize = tsize.yx; } }
    if (part == S_VALANCE) { tsize = vec2f(size.x, size.y * 0.25); margin = vec2f(0.15, 0.012); }
    if (kind == DOME) { tuv.y = uv.y * 2.0; tsize.y = size.y * 0.75; margin = vec2f(0.3, 0.08); }
    let f = fit_name(name, tuv, tsize, margin);
    let gx = select(dx, vec2f(dx.y, -dx.x), turn) * vec2f(1.0, select(1.0, 2.0, kind == DOME)); let gy = select(dy, vec2f(dy.y, -dy.x), turn) * vec2f(1.0, select(1.0, 2.0, kind == DOME));
    let d = textureSampleGrad(sign_names, smooth_clamp, f.at, gx * f.k, gy * f.k).r;
    let texels = max(length(gx * f.k * vec2f(1024, 2048)), length(gy * f.k * vec2f(1024, 2048)));
    let soft = clamp(texels * 0.045, 0.012, 0.35);
    let has = f.inside * f32(sign_face || dome_front || (part == S_VALANCE && kind == FABRIC));
    let text = vec2f(smoothstep(0.5 - soft, 0.5 + soft, d), smoothstep(0.3 - soft, 0.3 + soft, d)) * has;
    let pale = rnd(seed, 9.0) >= 0.6;
    if (part == S_LETTERS) {
      let front = v.color.g > 0.95;
      let tint = srgb(select(select(mix(bold, light, 0.25), ink, scheme > 0.68 && scheme <= 0.88), bold * 0.75, pale));
      s.color = select(srgb(vec3f(0.16)), tint, front) * (0.9 + 0.15 * grime); s.rough = 0.3; s.open = 0.6;
      if (front) { s.glow = tint * mix(0.0, 0.42, night); s.kind = K_GLASS; } else { s.glow = tint * 0.10 * night; }
    } else if (part == S_FASCIA) {
      s.color = srgb(select(vec3f(0.11, 0.11, 0.12), vec3f(0.62, 0.60, 0.55), pale)) * (0.8 + 0.3 * grime); s.rough = 0.5;
      s.glow = s.color * 0.05 * night;   // spill from the letters
    } else if (part == S_FACE) {
      s.color = mix(srgb(face), srgb(rim), text.y * f32(any(rim != face)));
      s.color = mix(s.color, srgb(ink), text.x);
      let p = uv * tsize; let lit_box = kind == LIGHT_BOX || (kind == BLADE && rnd(seed, 11.0) < 0.6);
      if (kind == BANNER) {
        let q = min(uv * size, size - uv * size) - 0.05;
        s.color = mix(s.color, vec3f(0.35), 1.0 - smoothstep(0.010, 0.014, length(q)));
        let fold = noise(uv * size * vec2f(1.4, 4.0) + seed * 50.0);
        s.normal = normalize(n + (vec3f(0, 1, 0) * (fold - 0.5) + cross(n, vec3f(0, 1, 0)) * (noise(uv * size * vec2f(2.2, 1.1) + 9.0) - 0.5)) * 0.35);
        s.rough = 0.45;
      } else if (lit_box) {
        // Tubes behind acrylic: a little brighter where they run.
        s.rough = 0.22; s.kind = K_GLASS;
        s.glow = s.color * mix(0.12, 0.34, night) * (0.88 + 0.12 * cos(uv.y * 12.566)) ;
      } else {
        s.rough = 0.42; s.color *= 0.85 + 0.2 * grime;
        // Gooseneck lamps over half the boards wash them from above (props.blood hangs them).
        if (kind == BOARD && seed < 0.5) {
          let count = max(round(size.x / 1.5), 1.0); let x = (fract(uv.x * count) - 0.5) * size.x / count; let y = (1.0 - uv.y) * size.y;
          s.glow = s.color * vec3f(1.0, 0.80, 0.54) * night * 0.34 / (1.0 + 2.2 * x * x + 1.6 * y * y);
        }
      }
    } else if (part == S_EDGE) {
      s.color = srgb(select(rim * 0.7 + 0.04, vec3f(0.17, 0.17, 0.18), kind == LIGHT_BOX || kind == BLADE)) * (0.8 + 0.3 * grime); s.rough = 0.45;
    } else {
      // Awnings.
      var cloth = select(bold * 0.8, vec3f(0.09, 0.09, 0.10), kind == DOME && rnd(seed, 6.0) < 0.5);
      let along = (uv.x - 0.5) * size.x;
      if (kind == RIBBED) {
        let r = rnd(seed, 8.0);
        cloth = select(select(select(vec3f(0.20, 0.36, 0.25), vec3f(0.35, 0.24, 0.16), r < 0.8), vec3f(0.80, 0.74, 0.58), r < 0.6), vec3f(0.82, 0.82, 0.79), r < 0.4);
        let rib = fract(along / 0.12); let k = visible(0.12, pixel);
        s.normal = normalize(n + cross(n, vec3f(0, 1, 0)) * (smoothstep(0.0, 0.12, rib) * smoothstep(0.35, 0.23, rib) - 0.0) * sign(rib - 0.17) * 0.8 * k);
        s.rough = 0.4;
      } else {
        let st = f32(striped) * stripes(along / 0.44, 0.5, length(vec2f(dx.x, dy.x)) * size.x / 0.44) * f32(part != S_SIDE);
        cloth = mix(cloth, light, st); s.rough = 0.88;
        let weave = noise(vec2f(along * 240.0, uv.y * 300.0)); cloth *= mix(1.0, 0.85 + 0.3 * weave, visible(0.005, pixel));
        ink = select(light, vec3f(0.10), st > 0.5);
      }
      s.color = srgb(cloth) * (0.75 + 0.35 * grime); s.color = mix(s.color, srgb(ink), text.x);
      if (n.y < -0.05) {   // underneath: dim, lit by the shop's windows at night
        s.color *= 0.75; s.open = 0.3; s.glow = s.color * vec3f(1.0, 0.72, 0.42) * 0.10 * night;
      } else {
        // What slid off left it wet and streaked, thin snow holding in the weave.
        let left = smoothstep(0.35, 0.8, uv.y + (noise(vec2f(along * 5.0, uv.y * 2.0)) - 0.5) * 0.8) * step(f32(S_VALANCE) - 0.5, -f32(part) + 9.0) * f32(part == S_CLOTH || part == S_METAL);
        s.color = mix(s.color, snow_color(v.world), left * 0.55 * smoothstep(0.2, 0.8, F.weather.x) * (0.4 + 0.6 * noise(vec2f(along * 21.0, uv.y * 13.0))));
      }
      if (part == S_VALANCE) { s.glow += s.color * 0.03 * night; }
    }
  }
  let lies = snow_amount(n, v.world, 0.8);
  if (part != S_CLOTH && part != S_METAL) {
    s.color = mix(s.color, snow_color(v.world), lies); s.rough = mix(s.rough, 0.85, lies); s.glow *= 1.0 - lies; s.metal *= 1.0 - lies;
  }
  return s;
}
