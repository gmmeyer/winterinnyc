// tools/tailor.py supplies the pattern pieces in bind space. Outfit bits
// select the cut, hair/hat, luggage, what is in each hand (3: nothing, and skates for shoes), scarf, (one free), and from bit 12 the snow on it.
// The face is face.wgsl's: whose it is comes with the bones' slot (data.x), what it's doing with the bones.
fn mostly(who: Who) -> bool { return who.woman > 0.5; }
// The shape is the same a frame ago, but for the bones: made once for both.
var<private> shaped: Local;
var<private> worn: bool;
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  if (before) {
    if (!worn) { return Local(vec3f(0), vec3f(0,1,0)); }
    return skinned(i, inst, true, shaped.p, shaped.n);
  }
  let tag = u32(i.data.w);
  let flags = u32(abs(inst.data.y));
  let cut = flags & 3u;
  let cap = (flags >> 2u) & 7u;
  let bag = (flags >> 5u) & 3u;
  let hold = (flags >> 7u) & 3u;
  // Whose head it is, for all that's on it.
  let head = tag <= 7u || tag == 29u || tag == 30u;
  let bits = u32(inst.data.x) >> 8u;
  var who: Who;
  if (head) { who = who_is(bits, inst.seed, dye(u32(inst.data.w))); }
  let bun = head && mostly(who) && who.style == 3u && cap < 2u;
  let lengthy = head && (cap == 1u || (mostly(who) && cap != 4u)) && !(mostly(who) && who.style == 3u);
  var chosen = true;
  switch tag {
    case 1u: { chosen = !lengthy; }
    case 3u: { chosen = lengthy; }
    case 4u, 29u: { chosen = cap == 2u || cap == 3u; }
    case 5u: { chosen = cap == 3u || bun; }
    case 6u, 7u: { chosen = cap == 4u; }
    case 32u: { chosen = (flags & 512u) != 0u && inst.seed < .62; }
    case 8u: { chosen = (flags & 512u) != 0u; }
    case 16u: { chosen = cut != 1u; }
    case 17u, 18u: { chosen = bag == 1u; }
    case 19u, 20u: { chosen = bag == 2u; }
    case 21u: { chosen = hold == 1u; }
    case 22u, 23u: { chosen = hold == 2u; }
    case 24u, 25u: { chosen = cut == 1u; }
    case 13u, 14u, 28u: { chosen = hold != 3u; }
    case 30u: { chosen = (bits & 64u) != 0u; }
    default: {}
  }
  worn = chosen;
  if (!chosen) { return Local(vec3f(0), vec3f(0,1,0)); }
  var p = i.p;
  var n = i.n.xyz;
  if (tag <= 1u || tag == 30u) {
    let first = bitcast<vec4u>(bones[0]);
    let at = first.x + (u32(inst.data.x) & 255u) * 106u;
    said = vec3f(bones[at + 1u].w, bones[at + 3u].w, bones[at + 5u].w);
    if (inst.data.y < 0.0) { said = vec3f(singing(inst.seed), 0.25, 0.0); }
    if (tag == 0u) { p = features(p, who, said); }
    if (tag == 1u) { p = ear(p, who); }
  }
  let q = (p - vec3f(0, 1.685, 0)) * 1000.0;
  if ((tag == 2u || tag == 3u) && cap >= 2u && cap <= 3u) {
    // Flat under a hat.
    let under = smoothstep(22.0, 48.0, q.y);
    p = mix(p, vec3f(0, 1.70, -.008) + (p - vec3f(0, 1.70, -.008)) * vec3f(.84,.80,.84), under);
  } else if (tag == 2u) {
    let up = smoothstep(40.0, 110.0, q.y);
    if (who.style == 1u) {   // parted, and brushed over
      let over = smoothstep(-34.0, -18.0, q.x) - 0.5;
      p.y += up * (.012 * over + .007 * sin(q.x * .045 + 1.0)) ; p.z += up * .006;
    } else if (who.style == 2u) {   // curls
      let lump = sin(q.x * .21 + who.seed * 40.0) * sin(q.y * .23) * sin(q.z * .20);
      p += normalize(n) * (.010 * smoothstep(-20.0, 60.0, q.y) + .006 * lump);
    } else if (who.style == 0u) { p -= n * .0035 * up; }
  }
  if (tag == 3u) {
    let hangs = smoothstep(-20.0, -120.0, q.y);
    if (who.style == 1u) { p.y -= hangs * .085; p.x *= 1.0 + .10 * hangs; }
    if (who.style == 2u) {
      let lump = sin(q.y * .19 + who.seed * 30.0 + q.x * .06) * sin((q.x + q.z) * .16);
      let free = select(1.0, hangs, cap >= 2u);
      p += normalize(n) * (.013 * free + .008 * lump * free); p.y += .018 * hangs;
    }
  }
  if (tag == 5u && bun) { p = vec3f(0, 1.752, -.112) + (p - vec3f(0, 1.875, -.034)) * vec3f(.86, .80, .80); }
  if (head) {
    let jaw = 1.0 - smoothstep(1.58, 1.69, p.y);
    p.x *= (0.965 + 0.07 * inst.seed) / sqrt(inst.size.x);
    if (inst.scale < 0.8) { p = (p - vec3f(0,1.57,0)) * 1.15 + vec3f(0,1.57,0); }
  }
  if (tag == 9u || tag == 16u || tag == 25u || tag == 27u) {
    // Longer, flared skirts on wool coats. A tiny waist on belted parkas.
    let skirt = 1.0 - smoothstep(0.82, 1.03, p.y);
    p.y -= skirt * select(select(0.0, 0.085, cut == 2u), 0.19, cut == 1u);
    p.x *= 1.0 + skirt * 0.10 - smoothstep(0.0,1.0,inst.seed) * 0.08 * (1.0 - smoothstep(0.0, 0.2, abs(p.y - 1.11)));
    p.z *= 1.0 + skirt * 0.27;
  }
  if (cut == 0u && (tag == 9u || tag == 10u)) {
    let arm = tag == 10u;
    let a = select(p.y + p.x * p.x * 0.65, abs(p.x) + p.z * 0.1, arm);
    let wave = (a - 0.839) * 64.0;
    let k = smoothstep(0.12,0.29,abs(p.x)) * (1.0-smoothstep(0.64,0.73,abs(p.x)));
    let mask = select(1.0-smoothstep(1.36,1.48,p.y), k, arm);
    p += n * (0.006 - 0.007 * cos(wave)) * mask;
    n -= select(vec3f(0,1,0), vec3f(sign(p.x),0,0),arm) * (0.29 * sin(wave) * mask);
  }
  shaped = Local(p, n);
  return skinned(i, inst, false, p, n);
}

fn dye(rgb: u32) -> vec3f {
  return vec3f(f32(rgb >> 16u), f32((rgb >> 8u) & 255u), f32(rgb & 255u)) / 255.0;
}
/// Open for a long vowel, then the next; nobody's quite with the others.
fn singing(seed: f32) -> f32 {
  let t = F.cam.w * 2.24 + seed * 1.7;
  return 0.30 + 0.62 * smoothstep(-0.75, 0.5, sin(t) + 0.45 * sin(t * 2.0 + seed * 6.0));
}

fn keep(v: V) -> bool {
  let tag = u32(v.data.w + .5);
  if ((tag == 2u || tag == 3u) && v.color.r < .9) {
    // Hair ends in strands.
    let p = v.data.xyz; let round = atan2(p.x, p.z + .01) * 95.0;
    if (v.color.r < .10 + select(.40, .75, tag == 3u) * noise(vec2f(round * 1.3, p.y * 30.0))) { return false; }
    let bits = u32(v.inst.x) >> 8u; let style = (bits >> 7u) & 3u; let q = (p - vec3f(0, 1.685, 0)) * 1000.0;
    // Long hair hangs open from its parting; an old man's may be gone on top.
    if (tag == 3u && style == 1u && q.z > 20.0 && q.y < 76.0 - .013 * q.x * q.x - 5.0 * noise(vec2f(round * .9, 3.0))) { return abs(q.x) > 54.0; }
    if (tag == 2u && (bits & 4u) == 0u && (bits & 3u) == 3u && style == 3u && q.y > 26.0 + 16.0 * noise(vec2f(round * .5, 1.0)) - .10 * q.z) { return false; }
  }
  if ((u32(abs(v.inst.y)) & 2048u) == 0u) { return true; }
  return tag > 8u && tag != 26u && tag != 29u && tag != 30u && tag != 31u && dot(v.rel,v.rel) > .036;
}

// Where snowballs hit (people.Outfit.snow): six ragged splats, each as big as is left of it (0..3).
fn splats(p: vec3f, snow: u32, seed: f32) -> f32 {
  var most = 0.0;
  let rag = (noise(p.xy * 38.0 + p.z * 21.0 + seed * 60.0) - 0.5) * 0.062 + (noise(p.xy * 120.0 + p.z * 90.0) - 0.5) * 0.026;
  for (var k = 0u; k < 6u; k++) {
    let left = f32((snow >> (2u * k)) & 3u);
    if (left == 0.0) { continue; }
    var c = vec3f(select(-0.085, 0.09, k == 0u || k == 3u), select(1.12, 1.31, k < 2u || k == 3u), select(-0.13, 0.13, k < 3u));
    if (k == 2u) { c.x = 0.02; }
    if (k == 5u) { c = vec3f(0.035, 1.765, 0.07); }
    let d = length((p - c) * vec3f(1, 1, 0.55)) + rag;
    most = max(most, smoothstep(0.0, 0.016, (0.042 + 0.019 * left) - d));
  }
  return most;
}

// Hair: locks and the strands in them, each catching the light a little differently.
fn strands(p: vec3f, who: Who, n: ptr<function, vec3f>, rough: ptr<function, f32>, way: Turned, footprint: f32) -> vec3f {
  let curly = who.style == 2u;
  let u = atan2(p.x, p.z + .01) * 95.0 + select(0.0, sin(p.y * 90.0 + p.x * 40.0) * 5.0, curly);
  let lock = noise(vec2f(u * .16, p.y * select(7.0, 60.0, curly) + 3.0)); let hairs = noise(vec2f(u * 1.1, p.y * select(12.0, 50.0, curly)));
  let seen = visible(.0016, footprint); let bend = (lock - .5) * .55 + (hairs - .5) * .6 * seen;
  *n = normalize(*n + normalize(way.x * p.z - way.z * p.x + vec3f(1e-5)) * bend);
  *rough = .68;
  return who.hair * (.72 + .30 * lock + .30 * mix(.5, hairs, seen));
}

fn surface(v: V) -> Surface {
  let tag = u32(v.data.w + 0.5);
  let p = v.data.xyz;
  let seed = v.seed;
  let flags = u32(abs(v.inst.y));
  let cut = flags & 3u;
  let coat = dye(u32(v.inst.z));
  let skin = dye(u32(v.inst.w));
  let bits = u32(v.inst.x) >> 8u;
  let a = fract(seed*23.37);
  let knit = select(select(vec3f(.155,.17,.204),vec3f(.758,.693,.554),a>.34),
                    select(vec3f(.54,.113,.134),vec3f(.78,.484,.115),a>.89),a>.65);
  let bag = mix(vec3f(.135,.133,.14),vec3f(.42,.278,.18),fract(seed*9.1));
  let across = dpdx(p); let down = dpdy(p); let across_rel = dpdx(v.rel); let down_rel = dpdy(v.rel);
  let footprint = max(length(across),length(down));
  // Only heads need to know whose they are.
  var who: Who; var way: Turned;
  if (tag <= 5u) { who = who_is(bits, seed, skin); way = turned(across, down, across_rel, down_rel); }
  let uv = vec2f(p.x+p.z*.71,p.y);
  let fluff = noise(uv*285.0) - .5;
  let thread = visible(.009,footprint);
  var c = coat;
  var rough = .78;
  var grain = .09;
  var n = normalize(v.normal);
  switch tag {
    case 0u: {
      let to = -normalize(v.rel);
      let face = paint_face(p, skin, who, v.color.gba, normalize(vec3f(dot(to, way.x), dot(to, way.y), dot(to, way.z))), vec4f(0), footprint * 1000.0);
      c = face.color; rough = face.rough; grain = 0.0;
      n = normalize(n - way.x * face.bump.x - way.y * face.bump.y);
      n = normalize(mix(n, way.x * face.globe.x + way.y * face.globe.y + way.z * face.globe.z, face.eye));
    }
    case 31u: { c=skin*.80; grain=.02; }
    case 1u: { c=skin*mix(vec3f(1),vec3f(1.04,.86,.84),.35+.5*who.light)*mix(vec3f(.62,.45,.40),vec3f(1),v.color.r); rough=.6; grain=.02; }
    case 2u,3u: { c = strands(p, who, &n, &rough, way, footprint); grain = 0.0; c *= mix(.72, 1.0, smoothstep(.1, .9, v.color.r)); }
    case 30u: { c=mix(vec3f(.06,.055,.055),mix(vec3f(.30,.17,.09),vec3f(.42,.36,.25),step(.75,fract(seed*31.0))),step(.45,fract(seed*31.0))); rough=.28; }
    case 4u,5u,8u,11u,29u,32u: {
      if (tag == 5u && (flags & 28u) != 12u) { c = strands(p, who, &n, &rough, way, footprint); grain = 0.0; break; }
      c=select(knit,coat*.79,tag==11u);
      if (tag==8u || tag==32u) {
        c=mix(knit,vec3f(.14,.164,.206),.36);
        let stripe = abs(fract((p.y-p.x*.13+.29*p.z)*23.0)-.5);
        if (seed<.52) { c *= 1.0+.31*smoothstep(.12,.04,stripe)*visible(.025,footprint); }
      }
      let rib = sin(atan2(p.x,p.z+0.012)*72.0);
      c *= 1.0+thread*(.079*rib+.024*sin(uv.y*1280.0));
      grain=.16; rough=.93;
    }
    case 7u: {
      c = mix(vec3f(.40,.31,.217),vec3f(.88,.813,.697),noise(uv*94.0));
      grain=.52; rough=.96;
    }
    case 9u,10u: {
      if (cut==0u) {
        rough=.48;
        let along = select(p.y+p.x*p.x*.65,abs(p.x)+p.z*.1,tag==10u);
        let seam = smoothstep(.82,1.0,cos((along-.839)*64.0));
        c *= 1.0 - seam*.23*visible(.041,footprint); grain=.048;
      } else if (cut==1u) { grain=.25; rough=.95; }
      else { rough=.63; }
      if (tag==9u && p.z>.085) {
        let edge=1.0-smoothstep(.003,.006,abs(p.x));
        c*=1.0-.39*edge*visible(.024,footprint);
      }
    }
    case 12u: {
      c=mix(vec3f(.105,.104,.117),vec3f(.31,.392,.495),fract(seed*6.54));
      c*=1.0+.071*sin(1200.0*(p.x+p.y*.48))*thread; grain=.18;
    }
    case 13u,15u: { c=select(bag*.9,vec3f(.12,.106,.103),tag==15u); rough=select(.49,.66,tag==15u); }
    case 14u,16u,21u,23u,25u,28u: { c=vec3f(.106,.097,.095); rough=.39; }
    case 17u,18u: { c=bag; }
    case 19u,20u: { c=vec3f(.72,.655,.535); }
    case 22u: { c=select(vec3f(.81,.77,.69),vec3f(.56,.37,.219),abs(p.y-1.44)<.035); }
    case 26u: { c*=.77+thread*.055*sin(uv.x*835.0); grain=.21; }
    default: {}
  }
  c *= select(v.color.r, 1.0, tag >= 1u && tag <= 3u) * (1.0 + grain*fluff*thread);
  var s = plain(srgb(c),n,rough);
  if (tag<=1u) { s.kind=K_SKIN; }
  if (F.weather.y>0.0 && !in_room(v.rel) && (tag==4u || tag==5u || tag==6u || tag==7u || tag==9u || tag==10u || tag==17u)) {
    let dust = snow_amount(n,v.world,1.0)*F.weather.y*smoothstep(1.27,1.48,p.y);
    s.color=mix(s.color,snow_color(v.world), dust*(.13+.37*smoothstep(.52,.79,noise(uv*167.0))));
  }
  let snow = flags >> 12u;
  if (snow != 0u && tag != 0u && tag != 31u) {
    let hit = splats(p, snow, seed);
    s.color = mix(s.color, snow_color(v.world) * 0.97, hit); s.rough = mix(s.rough, .83, hit);
  }
  return s;
}
