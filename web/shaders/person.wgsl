// tools/tailor.py supplies the pattern pieces in bind space. Outfit bits
// select the cut, hair/hat, luggage, what is in each hand (3: nothing, and skates for shoes), scarf, beard, and from bit 12 the snow on it.
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let tag = u32(i.data.w);
  let flags = u32(abs(inst.data.y));
  let cut = flags & 3u;
  let cap = (flags >> 2u) & 7u;
  let bag = (flags >> 5u) & 3u;
  let hold = (flags >> 7u) & 3u;
  var chosen = true;
  switch tag {
    case 3u: { chosen = cap == 1u; }
    case 4u, 29u: { chosen = cap == 2u || cap == 3u; }
    case 5u: { chosen = cap == 3u; }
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
    case 30u: { chosen = (flags & 1024u) != 0u; }
    default: {}
  }
  if (!chosen) { return Local(vec3f(0), vec3f(0,1,0)); }
  var p = i.p;
  var n = i.n.xyz;
  if (tag == 2u && cap <= 1u) {
    let crown = smoothstep(1.72,1.84,p.y);
    p.y += crown*(inst.seed-.41)*.046 - p.x*crown*.157;
    p.x += crown*(inst.seed-.5)*.029;
  }
  if (tag == 0u && p.z > .09) {
    let tip = smoothstep(.09,.115,p.z);
    p.z += tip*(fract(inst.seed*23.0)-.5)*.008;
  }
  if (tag == 2u && (cap == 2u || cap == 3u)) { p = (p - vec3f(0,1.68,0))*vec3f(.94,.72,.89)+vec3f(0,1.68,0); }
  if (tag <= 7u || tag == 29u || tag == 30u) {
    let jaw = 1.0 - smoothstep(1.58, 1.69, p.y);
    p.x *= (0.94 + 0.12 * inst.seed + jaw * (fract(inst.seed * 7.0) - 0.5) * 0.24) / sqrt(inst.size.x);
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
  return skinned(i, inst, before, p, n);
}

fn dye(rgb: u32) -> vec3f {
  return vec3f(f32(rgb >> 16u), f32((rgb >> 8u) & 255u), f32(rgb & 255u)) / 255.0;
}
fn spot(q: vec2f, radii: vec2f) -> f32 {
  let d = q / radii;
  return exp(-dot(d,d));
}

// Coordinates in mm. Both eyes have a soft lid shadow, a narrow almond
// opening and a dark upper line. Whites stay shaded under the brow.
fn complexion(p: vec3f, skin: vec3f, hair: vec3f, seed: f32, beard: bool, sings: bool) -> vec3f {
  let q = vec2f(abs(p.x),p.y-1.685)*1000.0;
  let e = q - vec2f(31,0);
  let age = smoothstep(0.76,0.88,seed);
  let shadow = spot(e,vec2f(21,13)) + 0.36*spot(e+vec2f(0,9),vec2f(16,5));
  var c = skin * (1.0 - 0.31*shadow);
  let blush = spot(q-vec2f(45,-28),vec2f(23,17)) + spot(q-vec2f(0,-36),vec2f(16,12));
  c *= 1.0 + vec3f(0.085,-0.115,-0.084)*blush;
  let brow = e.y - 16.0 - (seed-0.5)*4.0 + 0.02*(e.x-3.0)*(e.x-3.0);
  c = mix(c, hair*0.76, 0.87*spot(vec2f(e.x,brow),vec2f(19,3.7)));
  let t = e.x / 14.5;
  let opening = max(0.0,1.0-t*t);
  let lid = e.y-0.93*t;
  let upper = (3.2+fract(seed*9.3))*opening;
  let eye = smoothstep(-1.3,0.8,min(upper-lid, lid+2.9*opening))*smoothstep(1.1,0.9,abs(t));
  let iris = length(e-vec2f(-0.5,1.2));
  c = mix(c, mix(vec3f(.61,.55,.49),vec3f(.16,.102,.083),smoothstep(5.9,4.3,iris)),eye);
  c = mix(c, vec3f(.12,.077,.065), 0.89*spot(vec2f(e.x,lid-upper),vec2f(14,1.65)));
  c *= 1.0-0.14*age*spot(vec2f(e.x,lid+8.0*opening+3.5),vec2f(18,1.7));
  c *= 1.0-0.54*spot(q-vec2f(8.5,-42),vec2f(4.1,2.2));
  let m = q.y + 75.0 - (0.001+0.004*seed)*q.x*q.x + 0.8*cos(q.x*0.31);
  let lip = vec2f(q.x,m);
  c = mix(c,skin*vec3f(0.94,0.63,0.68), 0.86*spot(lip,vec2f(21,6)));
  c *= 1.0-0.53*spot(lip,vec2f(22,1.6));
  c *= 1.0-0.16*spot(q-vec2f(0,-85),vec2f(15,3));
  if (sings) {
    // Open for a long vowel, then the next; nobody's quite with the others.
    let t = F.cam.w * 2.24 + seed * 1.7;
    let o = 3.0 + 7.5 * smoothstep(-0.75, 0.5, sin(t) + 0.45 * sin(t * 2.0 + seed * 6.0));
    let at = vec2f(q.x / (17.0 - 0.45 * o), (m + 0.55 * o) / o);
    c = mix(c, skin*vec3f(0.80,0.42,0.44), smoothstep(1.45, 1.15, length(at)));
    c = mix(c, vec3f(.085,.022,.024), smoothstep(1.05, 0.85, length(at)));
  }
  if (beard) {
    let mask = smoothstep(-51.0,-75.0,q.y-0.017*q.x*q.x) * (1.0-spot(lip,vec2f(28,14)));
    c = mix(c, hair, mask*0.85);
  }
  return mix(skin,c,smoothstep(.023,.057,p.z));
}

fn keep(v: V) -> bool {
  if ((u32(abs(v.inst.y)) & 2048u) == 0u) { return true; }
  let tag = u32(v.data.w + .5);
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

fn surface(v: V) -> Surface {
  let tag = u32(v.data.w + 0.5);
  let p = v.data.xyz;
  let seed = v.seed;
  let flags = u32(abs(v.inst.y));
  let cut = flags & 3u;
  let coat = dye(u32(v.inst.z));
  let skin = dye(u32(v.inst.w));
  let hair = mix(mix(vec3f(.107,.074,.058),vec3f(.53,.328,.179), pow(fract(seed*15.1),3.0)),
                 vec3f(.65,.625,.58),smoothstep(.78,.96,seed));
  let a = fract(seed*23.37);
  let knit = select(select(vec3f(.155,.17,.204),vec3f(.758,.693,.554),a>.34),
                    select(vec3f(.54,.113,.134),vec3f(.78,.484,.115),a>.89),a>.65);
  let bag = mix(vec3f(.135,.133,.14),vec3f(.42,.278,.18),fract(seed*9.1));
  let footprint = max(length(dpdx(p)),length(dpdy(p)));
  let uv = vec2f(p.x+p.z*.71,p.y);
  let fluff = noise(uv*285.0) - .5;
  let thread = visible(.009,footprint);
  var c = coat;
  var rough = .78;
  var grain = .09;
  var n = normalize(v.normal);
  switch tag {
    case 0u: { c = complexion(p,skin,hair,seed,(flags & 1024u)!=0u,v.inst.y<0.0); rough=.56; grain=.024; }
    case 31u: { c=skin*.85; }
    case 1u: { c=skin*vec3f(.99,.84,.84)*(1.0-.27*spot(p.yz-vec2f(1.66,.0),vec2f(.016,.009))); }
    case 2u,3u,30u: {
      c=hair*(.95+.11*sin(uv.x*640.0+p.y*96.0)*thread);
      rough=.71; grain=.23;
    }
    case 4u,5u,8u,11u,29u,32u: {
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
  c *= v.color.r * (1.0 + grain*fluff*thread);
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
