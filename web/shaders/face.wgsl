// A face: whose it is, what it's doing, and how it's painted. Shared by person.wgsl and show_dancer.wgsl; the head's own shape is
// tools/heads.py. Lengths in millimeters from between the eyes (x to the left, y up, z ahead) on the head as it was sculpted, so
// paint stays where the features are whatever deform makes of them.
struct Who {
  child: f32, old: f32, woman: f32, light: f32,   // light: how fair the skin is
  hair: vec3f, style: u32, nose: u32, jaw: u32, beard: u32, lit_eyes: bool, seed: f32,
}
const FULL = 1u; const TRIM = 2u; const MOUSTACHE = 3u; const STUBBLE = 4u;   // Who.beard (0: none)
/// bits: people_faces.blood's Face.
fn who_is(bits: u32, seed: f32, skin: vec3f) -> Who {
  var w: Who;
  let age = bits & 3u;
  w.child = select(0.0, 1.0, age == 0u); w.old = select(select(0.0, 0.38, age == 2u), 1.0, age == 3u);
  w.woman = f32((bits >> 2u) & 1u); w.light = smoothstep(0.32, 0.80, luma(skin));
  let k = (bits >> 3u) & 7u;
  // black, dark brown, brown, auburn, blond, gray at the temples, gray, white
  let dark = mix(mix(vec3f(.105,.078,.066), vec3f(.175,.115,.082), step(.5, f32(k))), vec3f(.315,.205,.130), step(1.5, f32(k)));
  let fair = mix(mix(vec3f(.440,.215,.115), vec3f(.660,.490,.290), step(3.5, f32(k))), vec3f(.330,.305,.285), step(4.5, f32(k)));
  w.hair = select(fair, dark, k < 3u);
  if (k > 5u) { w.hair = select(vec3f(.48,.47,.46), vec3f(.72,.705,.68), k == 7u); }
  w.style = (bits >> 7u) & 3u; w.nose = (bits >> 9u) & 3u; w.jaw = (bits >> 11u) & 3u;
  w.beard = select((bits >> 13u) & 3u, 0u, w.woman > 0.5);
  w.lit_eyes = (bits >> 15u) != 0u; w.seed = seed;
  return w;
}
fn hump(q: vec2f, at: vec2f, r: vec2f) -> f32 { let d = (q - at) / r; return exp(-dot(d, d)); }
/// Some old men have no more of it on top.
fn bald(w: Who) -> bool { return w.style == 3u && w.woman < 0.5 && w.old > 0.9; }
/// Where a beard grows, 0..1, out of reach of the lips.
fn beard_on(q: vec3f, kind: u32) -> f32 {
  let x = abs(q.x);
  let edge = -61.0 + 49.0 * pow(smoothstep(26.0, 69.0, x), 1.9);
  let jaw = smoothstep(edge + 6.0, edge - 9.0, q.y) * smoothstep(-22.0, -17.0, q.z);
  let lip = smoothstep(29.0, 24.0, x) * smoothstep(-48.5, -52.0, q.y + 0.10 * x) * smoothstep(-84.0, -78.0, q.y + 0.35 * x);
  let mouth = smoothstep(0.80, 1.04, length(vec2f(x / 24.5, (q.y + 68.0) / 7.6)));
  return select(max(jaw, lip), lip * smoothstep(-74.0, -68.0, q.y), kind == MOUSTACHE) * mouth;
}

/// How much a jaw is wider than the one that was sculpted: oval, round, square, long.
fn jaw_wide(w: Who, y: f32) -> f32 {
  return smoothstep(-12.0, -78.0, y) * (vec4f(0.0, 0.055, 0.10, -0.05)[w.jaw] - 0.065 * w.woman * (1.0 - w.child) + 0.04 * (fract(w.seed * 7.0) - 0.5));
}
/// Ears go out with the jaw, or they'd sink into it.
fn ear(rest: vec3f, w: Who) -> vec3f {
  return rest + vec3f(sign(rest.x) * (0.0755 * max(jaw_wide(w, -45.0), 0.0) + 0.0014), 0, 0);
}

/// Everybody's own features, and what the face is doing: said is how far the mouth is open, a smile, and attention (0..1 each).
fn features(rest: vec3f, w: Who, said: vec3f) -> vec3f {
  var q = (rest - vec3f(0, 1.685, 0)) * 1000.0;
  let r = q; let x = abs(r.x); let s = sign(r.x); let e = vec2f(x, r.y);
  let ahead = smoothstep(15.0, 50.0, r.z);
  let low = smoothstep(-12.0, -78.0, r.y);
  q.x *= 1.0 + jaw_wide(w, r.y);
  let round = select(0.0, 1.0, w.jaw == 1u) + 1.2 * w.child;
  let full = hump(e, vec2f(42, -44), vec2f(20, 22)) * ahead;
  q.x += s * full * (2.4 * round - 2.2 * w.old); q.z += full * (1.6 * round - 1.4 * w.old);
  q.y += low * (r.y + 12.0) * (select(0.0, 0.05, w.jaw == 3u) - 0.035 * w.woman - 0.17 * w.child);
  q.y += w.child * smoothstep(20.0, 90.0, r.y) * 6.0;
  // The nose: small, straight, broad, long.
  let nose = hump(e, vec2f(0, -36), vec2f(12, 15)) * ahead;
  q.z += nose * (vec4f(-3.6, 0.0, -2.6, 3.2)[w.nose] - 2.2 * w.woman - 4.6 * w.child + 3.0 * (fract(w.seed * 23.0) - 0.5));
  q.y += nose * (vec4f(1.6, 0.0, 0.3, -2.2)[w.nose] + 1.6 * w.child + 0.8 * w.woman);
  q.x += s * hump(e, vec2f(12, -40), vec2f(9, 10)) * ahead * (vec4f(-0.8, 0.0, 3.2, 0.2)[w.nose] - 0.8 * w.woman);
  q.z += hump(e, vec2f(0, -8), vec2f(9, 14)) * ahead * vec4f(-1.5, 0.0, -2.2, 2.0)[w.nose];
  // A man's brow and chin stand out more; jowls come with the years.
  let grown = (1.0 - w.woman) * (1.0 - w.child);
  q.z += ahead * (hump(e, vec2f(24, 17), vec2f(22, 8)) * (1.4 * grown - 1.2 * w.child) + hump(e, vec2f(0, -95), vec2f(20, 11)) * (1.8 * grown - 1.6 * w.child));
  q.x += s * hump(e, vec2f(45, -86), vec2f(16, 13)) * 2.4 * w.old;
  // Smiling lifts the cheeks and draws the corners back; talking lets the jaw down.
  let cheek = hump(e, vec2f(37, -33), vec2f(17, 14)) * ahead; let corner = hump(e, vec2f(27, -66), vec2f(10, 9)) * ahead;
  q += said.y * (cheek * vec3f(0, 2.2, 2.2) + corner * vec3f(s * 2.6, 1.8, -1.4));
  let chin = smoothstep(-66.0, -80.0, r.y) * smoothstep(-20.0, 30.0, r.z);
  q.y -= said.x * chin * 6.5; q.z -= said.x * chin * 2.4;
  if (w.beard != 0u && w.beard != STUBBLE) {
    let thick = vec4f(0.0, 9.0, 3.6, 3.4)[w.beard] * beard_on(r, w.beard) * mix(0.35, 1.0, smoothstep(68.0, 48.0, x));
    let below = smoothstep(-86.0, -110.0, r.y);
    q += thick * normalize(vec3f(r.x * 1.1, 0.0, max(r.z, 1.0))) * vec3f(1, 1, 1);
    q.y -= thick * below * 1.3;
  }
  return q / 1000.0 + vec3f(0, 1.685, 0);
}

/// Seldom, quickly, and now and then twice.
fn blink(seed: f32) -> f32 {
  let t = F.cam.w * 0.27 + seed * 41.0; let k = floor(t); let at = (t - k) / 0.27;   // seconds since the last
  let first = hash(vec2f(k, seed * 97.0)) * 2.2; let again = step(0.8, hash(vec2f(k, seed * 31.0))) * 0.32;
  let a = at - first; let b = at - first - again;
  let shut = max(smoothstep(0.0, 0.06, a) * smoothstep(0.19, 0.09, a), smoothstep(0.0, 0.06, b) * smoothstep(0.19, 0.09, b));
  return shut;
}

struct Painted { color: vec3f, bump: vec2f, rough: f32, eye: f32, globe: vec3f }
/// cam: which way the camera is, on this head. lids: made up, for the stage: their color, and how much. px: how much of the face a
/// pixel covers (mm).
fn paint_face(rest: vec3f, skin: vec3f, w: Who, said: vec3f, cam: vec3f, lids: vec4f, px: f32) -> Painted {
  let r = (rest - vec3f(0, 1.685, 0)) * 1000.0;
  let x = abs(r.x); let side = select(-1.0, 1.0, r.x > 0.0); let q = vec2f(x, r.y);
  let soft = 0.35 + 0.6 * px;
  let ahead = smoothstep(20.0, 52.0, r.z);
  let grown = (1.0 - w.woman) * (1.0 - w.child);
  var o: Painted; o.rough = 0.58; o.bump = vec2f(0);
  var c = skin;

  // Blood near the surface: cheeks, nose, chin and ears, more in the cold. Yellower above, and a man's jaw grayer.
  let cold = (0.55 + 0.75 * fract(w.seed * 17.3)) * mix(0.45, 1.0, w.light) * (1.0 - 0.7 * lids.w);
  let mottle = noise(r.xy * 0.13 + w.seed * 90.0) * 0.6 + noise(r.xy * 0.37 + 7.0) * 0.4;
  let flush = ahead * (hump(q, vec2f(42, -30), vec2f(19, 15)) * (0.75 + 0.5 * mottle) + 0.62 * hump(q, vec2f(0, -37), vec2f(13, 10)) + 0.35 * hump(q, vec2f(0, -92), vec2f(15, 9)) + 0.25 * said.y * hump(q, vec2f(38, -30), vec2f(14, 10)));
  c *= 1.0 + vec3f(0.07, -0.19, -0.17) * flush * cold;
  c *= mix(vec3f(1), vec3f(1.02, 1.0, 0.95), hump(q, vec2f(0, 38), vec2f(45, 22)));
  c *= 1.0 + (mottle - 0.5) * vec3f(0.05, 0.09, 0.08);
  if (fract(w.seed * 53.0) > 0.78 && w.light > 0.7 && w.old < 0.5 && px < 1.6 && ahead > 0.0 && abs(r.y + 28.0) < 30.0) {
    let f = noise(r.xy * 0.62 + 31.0) * noise(r.xy * 0.95);
    c *= 1.0 - vec3f(0.16, 0.28, 0.34) * smoothstep(0.42, 0.62, f) * (hump(q, vec2f(26, -26), vec2f(26, 13)) + 0.5 * flush) * visible(1.6, px);
  }

  // Where little light gets: the inner corners, under the nose and the lip, beside the wings.
  let e = vec2f(x - 31.5, r.y);
  var dim = 0.30 * hump(e, vec2f(-14, 6), vec2f(9, 9)) + 0.15 * hump(e, vec2f(2, 9), vec2f(17, 6)) + 0.13 * hump(e, vec2f(0, -11), vec2f(16, 5)) * (1.0 + w.old);
  dim += 0.20 * hump(q, vec2f(0, -50), vec2f(13, 4.0)) + 0.20 * hump(q, vec2f(0, -81), vec2f(17, 4.0));
  let wing = length((q - vec2f(12.0, -39.5)) / vec2f(1.0, 1.05));
  dim += 0.30 * exp(-pow((wing - 8.6) / 1.5, 2.0)) * smoothstep(11.0, 16.0, x + 0.4 * max(r.y + 39.0, 0.0));
  // The fold from nose to mouth, deeper with a smile and the years.
  let fold = exp(-pow((x - 20.5 - 0.40 * max(-41.0 - r.y, 0.0)) / (1.6 + px), 2.0)) * smoothstep(-39.0, -45.0, r.y) * smoothstep(-74.0, -60.0, r.y);
  dim += fold * (0.05 + 0.20 * w.old + 0.14 * said.y) * (1.0 - 0.8 * w.child);
  c *= mix(vec3f(1), vec3f(0.78, 0.65, 0.61), sat(dim));
  let hole = hump(q, vec2f(7.0, -46.0), vec2f(4.4, 2.3));
  c = mix(c, skin * vec3f(0.24, 0.13, 0.11), 0.80 * sat(hole * 1.35 - 0.15));

  // Lines, drawn as furrows the light finds.
  if (w.old > 0.0 && px < 3.0) {
    let brow = r.y + 0.008 * r.x * r.x * 0.4 + 1.5 * sin(r.x * 0.09 + w.seed * 9.0);
    let rows = sin((brow - 30.0) * 0.72) * smoothstep(26.0, 32.0, brow) * smoothstep(56.0, 48.0, brow) * smoothstep(48.0, 30.0, x);
    let feet = sin(atan2(r.y + 1.0, x - 44.0) * 9.0) * smoothstep(49.0, 53.0, x) * smoothstep(66.0, 57.0, x) * smoothstep(17.0, 10.0, abs(r.y + 1.0));
    let bag = hump(e, vec2f(1, -14), vec2f(13, 1.6));
    let deep = w.old * visible(3.0, px);
    o.bump.y += deep * (0.34 * rows); o.bump.x += deep * 0.10 * feet;
    c *= 1.0 - deep * (0.13 * smoothstep(0.2, 1.0, rows) + 0.10 * smoothstep(0.3, 1.0, feet) * (0.5 + said.y) + 0.12 * bag);
  }

  // Hair on the face. (Not looked for where none grows: noise is what a face costs.)
  if (w.beard != 0u || grown > 0.5 || r.y > 8.0 || r.z < 30.0) {
  let around = atan2(r.x, r.z + 12.0) * 88.0;
  let grain = noise(vec2f(around * 0.95 + 0.30 * r.y, r.y * 0.17)); let fine = noise(vec2f(around * 2.3 - 0.2 * r.y, r.y * 0.45));
  let clump = noise(vec2f(around * 0.30 + 0.12 * r.y, r.y * 0.07 + 9.0));
  let strand = mix(0.25 + 0.5 * clump, grain * 0.6 + fine * 0.4, visible(1.4, px));
  if (w.beard != 0u) {
    let on = beard_on(r, w.beard);
    if (w.beard == STUBBLE) { c = mix(c, mix(skin * vec3f(.62,.60,.62), w.hair, 0.35), on * (0.34 + 0.25 * (strand - 0.5))); }
    else {
      let in_it = smoothstep(0.30, 0.78, on + (strand - 0.5) * 0.75) * select(0.95, 0.84, w.beard == TRIM);
      c = mix(c, w.hair * (0.38 + 0.85 * strand + 0.30 * clump) * (1.0 - 0.25 * hump(q, vec2f(0, -80), vec2f(24, 6))), in_it);
      o.rough = mix(o.rough, 0.80, in_it); o.bump += in_it * vec2f((clump - 0.5) * 0.8 / max(visible(1.4, px), 0.3) + (grain - 0.5) * 1.5 + (fine - 0.5) * 0.8, 0.0) * visible(1.4, px);
    }
  } else if (grown > 0.5) { c = mix(c, skin * vec3f(.74,.74,.78), 0.22 * beard_on(r, STUBBLE) * w.light); }

  // The scalp's own hair, under what's combed over it: the temples and before the ears.
  let turn = abs(atan2(r.x, r.z + 5.0)) * 57.3;
  let line = mix(mix(68.0, 14.0, smoothstep(34.0, 58.0, turn)), mix(-12.0, 16.0, smoothstep(78.0, 90.0, turn)), smoothstep(58.0, 62.0, turn));
  c = mix(c, w.hair * (0.55 + 0.5 * strand), select(1.0, 0.0, bald(w) && turn < 58.0) * smoothstep(-2.5, 3.5, r.y - line + (strand - 0.5) * 9.0) * 0.92);

  }

  // Brows, hair by hair.
  if (r.y > 4.0 && r.y < 36.0 && x < 60.0 && ahead > 0.0) {
  let lift = 1.6 * w.woman - 1.4 * grown + 3.0 * (fract(w.seed * 5.7) - 0.5) + 2.4 * said.z * said.x + 0.9 * said.y;
  let bt = (e.x + 15.5) / 36.0;
  let by = 14.8 + lift + (8.0 + 3.0 * w.woman) * bt * (1.22 - bt);
  let bh = mix(3.7, 0.9, pow(sat(bt), 1.25)) * (1.12 * grown + 0.72 * w.woman + 0.62 * w.child) * (0.85 + 0.4 * fract(w.seed * 11.3));
  let bristle = noise(vec2f((e.x - (e.y - by) * 0.9) * 1.15, (e.y - by) * 0.35 + 40.0 * side));
  let brow = smoothstep(bh + 0.9 + px, bh - 1.1 - px, abs(e.y - by) + (bristle - 0.5) * 1.7) * smoothstep(-0.05, 0.10, bt) * smoothstep(1.05, 0.90, bt);
  c = mix(c, mix(w.hair * 0.72, skin * 0.45, 0.22), brow * (0.72 + 0.28 * bristle) * mix(1.0, 0.72, w.child));
  o.bump.y += 0.25 * (bristle - 0.5) * brow;
  }

  if (r.y < -46.0 && x < 42.0 && ahead > 0.0) {
  // The mouth. m: the line between the lips; it parts by `gap`, the lower lip going farther.
  let half_wide = (24.5 - 1.6 * w.woman - 5.0 * w.child + 2.0 * (fract(w.seed * 3.9) - 0.5)) * (1.0 + 0.11 * said.y - 0.13 * said.x);
  let mx = x / half_wide; let arch = max(0.0, 1.0 - mx * mx);
  let m = -67.0 + (0.0012 + 0.0082 * said.y) * x * x - 1.7 * said.y + 0.5 * side * mx * (fract(w.seed * 61.0) - 0.5);
  let gap = said.x * 9.5 * pow(arch, 0.7);
  let plump = (0.82 + 0.30 * w.woman + 0.28 * (1.0 - w.light) + 0.35 * (fract(w.seed * 37.0) - 0.5)) * (1.0 - 0.32 * w.old) * (1.0 - 0.12 * w.child);
  let up = m + 0.22 * gap; let down = m - 0.78 * gap;
  let over = plump * (5.0 * pow(arch, 0.75) + 1.1 * hump(vec2f(x, 0), vec2f(5.6, 0), vec2f(3.2, 1)) - 0.9 * hump(vec2f(x, 0), vec2f(0), vec2f(2.4, 1)));
  let under = plump * 7.2 * pow(arch, 0.62);
  let lips = smoothstep(-0.6 - soft, 0.6 + soft, min(up + over - r.y, r.y - (down - under)) ) * smoothstep(1.03, 0.94, mx);
  let rose = mix(skin * mix(vec3f(0.80, 0.60, 0.62), vec3f(0.94, 0.62, 0.62), w.light), lids.rgb, 0.0);
  let red = select(rose, mix(rose, vec3f(0.60, 0.13, 0.15), 0.72), lids.w > 0.0);
  let above = smoothstep(-0.6, 0.6, r.y - m);
  c = mix(c, red * mix(1.06, 0.84, above), lips * mix(0.80, 0.92, w.woman));
  o.rough = mix(o.rough, 0.42, lips * 0.8);
  c *= 1.0 - 0.55 * exp(-pow((r.y - m) / (0.75 + 0.7 * px), 2.0)) * smoothstep(1.08, 0.90, mx) * (1.0 - smoothstep(0.5, 2.0, gap));
  c *= 1.0 - 0.30 * hump(q, vec2f(half_wide + 0.8, m), vec2f(2.4, 2.6));
  if (said.x > 0.02) {
    let inside = smoothstep(-soft, soft, min(up - r.y, r.y - down) - 0.2) * step(mx, 1.0);
    let teeth = smoothstep(-soft, soft, r.y - (up - min(0.42 * gap, 3.8))) * smoothstep(0.86, 0.62, mx);
    let tongue = hump(q, vec2f(0, down), vec2f(12, 2.6)) * smoothstep(5.0, 9.0, gap);
    var dark = mix(vec3f(.115,.040,.040), vec3f(.50,.22,.215), tongue);
    dark = mix(dark, vec3f(.80,.765,.70) * mix(0.72, 1.0, arch), teeth * smoothstep(1.6, 3.4, gap));
    c = mix(c, dark, inside); o.rough = mix(o.rough, 0.45, inside);
  }

  }

  if (abs(r.y - 2.0) < 24.0 && x > 3.0 && x < 62.0 && ahead > 0.0) {
  // The eyes. t runs from the inner corner to the outer, -1..1; a lid comes down to blink, and follows where they look.
  let size = 1.0 + 0.05 * w.woman + 0.30 * w.child - 0.10 * w.old + 0.10 * (fract(w.seed * 19.0) - 0.5);
  let t = e.x / (15.6 * mix(1.0, size, 0.6)); let open = max(0.0, 1.0 - t * t);
  let clock = F.cam.w * 0.62 + w.seed * 60.0; let kc = floor(clock); let jump = smoothstep(0.0, 0.05, clock - kc);
  let roam = mix(vec2f(hash(vec2f(kc, 3.0)), hash(vec2f(kc, 5.0))), vec2f(hash(vec2f(kc + 1.0, 3.0)), hash(vec2f(kc + 1.0, 5.0))), jump) - 0.5;
  // At you, when there's a reason to, or when you're near and before them, for a while.
  let you = cam.xy / max(cam.z, 0.35); let facing = smoothstep(0.62, 0.80, cam.z);
  let glance = step(0.45, mix(hash(vec2f(kc, 11.0 + w.seed)), hash(vec2f(kc + 1.0, 11.0 + w.seed)), jump));
  let look = mix(roam * vec2f(0.60, 0.20), clamp(you, vec2f(-0.62, -0.40), vec2f(0.62, 0.40)) + roam * 0.045, max(said.z, glance * 0.9) * facing);
  let tilt = (1.0 + 1.6 * (fract(w.seed * 29.0) - 0.4)) * t;
  let shut = blink(w.seed);
  let floor_y = tilt - (4.7 - 1.5 * said.y) * size * pow(open, 0.85);
  let top = tilt + (6.9 - 0.5 * said.y - 0.8 * w.old * smoothstep(0.0, 1.0, t)) * size * pow(open, 0.62) + 3.4 * min(look.y, 0.0) * open;
  let upper = mix(top, floor_y + 0.5, shut);
  let in_eye = smoothstep(-soft, soft, min(upper - e.y, e.y - floor_y)) * step(abs(t), 1.0);
  // Lid: a crease over it, lashes along it.
  let crease = tilt + (6.9 * size * pow(max(0.0, 1.0 - t * t * 0.80), 0.55) + 2.8 + 1.4 * fract(w.seed * 43.0));
  let folded = exp(-pow((e.y - crease) / (0.8 + 0.5 * px), 2.0)) * smoothstep(1.12, 0.8, abs(t + 0.04));
  c *= mix(vec3f(1), vec3f(.63,.51,.46), folded * (0.62 + 0.2 * w.old) * (1.0 - 0.55 * shut));
  let on_lid = smoothstep(-0.5, 0.5, e.y - upper) * smoothstep(1.0, -1.0, e.y - crease) * smoothstep(1.1, 0.9, abs(t));
  o.bump.y -= 0.26 * on_lid * (e.y - mix(upper, crease, 0.5)) / 4.0;
  c = mix(c, lids.rgb, on_lid * lids.w * 0.75);
  c = mix(c, c * vec3f(1.02, 0.90, 0.88), 0.5 * hump(e, vec2f(0, -6.6), vec2f(15, 2.4)));
  if (in_eye > 0.0) {
    let to = vec2f(look.x * side, look.y) * vec2f(10.5, 9.5);
    let d = e - vec2f(-0.4, 0.9) - to; let far = length(d);
    let iris_r = 6.35;
    var white = vec3f(.76,.73,.70) * mix(0.84, 1.0, w.light) * mix(vec3f(1), vec3f(.93,.74,.68), smoothstep(0.55, 1.0, abs(t)) * 0.8);
    let brown = mix(vec3f(.155,.082,.050), vec3f(.285,.155,.080), fract(w.seed * 71.0) * w.light);
    let blue = mix(mix(vec3f(.30,.42,.52), vec3f(.33,.43,.33), step(.45, fract(w.seed * 13.0))), vec3f(.42,.32,.17), step(.75, fract(w.seed * 13.0)));
    var iris = select(brown, blue, w.lit_eyes);
    let spoke = noise(vec2f(atan2(d.y, d.x) * 7.0, far * 0.5));
    // Lighter opposite the light, dark at the rim.
    iris *= (0.80 + 0.45 * spoke) * mix(0.75, 1.45, smoothstep(3.0, -5.0, d.y)) * mix(1.0, 0.42, smoothstep(iris_r - 1.7, iris_r - 0.2, far));
    let pupil = 2.35 + 0.75 * F.sun_color.w;
    iris = mix(iris, vec3f(.018,.014,.014), smoothstep(pupil + 0.3 + soft * 0.4, pupil - 0.3 - soft * 0.4, far));
    var ball = mix(white, iris, smoothstep(iris_r + 0.35 + soft * 0.5, iris_r - 0.35 - soft * 0.5, far));
    ball = mix(ball, vec3f(.70,.40,.36), smoothstep(-0.80, -0.96, t) * 0.8);
    // The upper lid's shadow, then what makes an eye alive: light caught high on it, and a little low on the other side.
    ball *= mix(0.42, 1.0, smoothstep(0.2, 5.2, upper - e.y)) * mix(0.75, 1.0, smoothstep(0.0, 1.6, e.y - floor_y));
    let glint = smoothstep(1.25 + soft * 0.5, 1.25 - soft * 0.5, length((d - vec2f(-2.1 * side, 2.5)) * vec2f(1.0, 0.85)));
    ball = mix(ball, vec3f(0.96), glint * 0.95); ball += 0.10 * smoothstep(2.2, 0.6, length(d - vec2f(2.3 * side, -2.7)));
    c = mix(c, ball, in_eye);
    o.eye = in_eye; o.globe = normalize(vec3f((e.x - 1.0) * side / 17.0, (e.y - 0.5) / 15.0, 1.0)); o.rough = mix(o.rough, 0.22, in_eye);
  }
  let lash = 0.75 + 0.75 * w.woman + 0.35 * w.child + 0.8 * lids.w;
  let flick = max(t - 0.55, 0.0) * 3.2 * w.woman;
  c = mix(c, vec3f(.075,.052,.046), 0.92 * smoothstep(lash + soft, lash - soft, abs(e.y - upper - lash * 0.45 - flick)) * smoothstep(1.10 + 0.08 * w.woman, 0.96, t) * smoothstep(-1.04, -0.75, t));
  c = mix(c, mix(skin * vec3f(.50,.33,.29), vec3f(.10,.07,.06), 0.3 * w.woman), 0.55 * exp(-pow((e.y - floor_y + 0.5) / (0.55 + 0.6 * px), 2.0)) * smoothstep(1.02, 0.8, abs(t)));

  }

  // Skin's own grain.
  if (px < 0.55) {
    let seen = visible(0.55, px);
    o.bump += (vec2f(noise(r.xy * 1.9), noise(r.xy * 1.9 + 50.0)) - 0.5) * seen * 0.10 * (1.0 - o.eye);
  }
  o.color = c;
  o.bump *= ahead;
  return o;
}

/// From the head as sculpted to the world and back, by how both change over the picture (a, b: the head's place, across and down; u, v: the world's).
struct Turned { x: vec3f, y: vec3f, z: vec3f }
fn turned(a: vec3f, b: vec3f, u: vec3f, v: vec3f) -> Turned {
  let n = cross(a, b); let m = cross(u, v);
  let nn = n / max(length(n), 1e-12); let mm = m / max(length(m), 1e-12);
  let ca = cross(b, nn); let cb = cross(nn, a); let det = dot(a, ca);
  let k = 1.0 / select(det, 1e-12, abs(det) < 1e-12);
  return Turned(normalize((u * ca.x + v * cb.x) * k + mm * nn.x), normalize((u * ca.y + v * cb.y) * k + mm * nn.y), normalize((u * ca.z + v * cb.z) * k + mm * nn.z));
}
