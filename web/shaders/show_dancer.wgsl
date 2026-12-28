// The dancers of the show (blood/show*.blood), shaped by tools/show_dancer.py, whose part numbers these are. An instance's data:
// its bones' slot, which scene's costume (0 frost, 1 avenue, 2 gold), and the skin's color.
// All of them young, made up alike and smiling over the footlights (face.wgsl).
const ON_STAGE = vec3f(0.26, 1.0, 0.0);
fn dancer(seed: f32, skin: vec3f) -> Who {
  let k = u32(seed * 997.0);
  var w = who_is(5u | ((k % 4u) << 9u) | ((((k / 4u) % 2u) * 3u) << 11u), seed, skin);
  w.lit_eyes = k % 3u == 0u;
  return w;
}
const THIGH_L = 45u; const THIGH_R = 49u;
fn turned_back(q: vec4f, v: vec3f) -> vec3f { return rotate(vec4f(-q.xyz, q.w), v); }
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let tag = u32(i.data.w); let scene = u32(inst.data.y);
  if ((tag == 4u && scene != 0u) || (tag == 5u && scene != 1u) || (tag == 6u && scene != 2u)) { return Local(vec3f(0), vec3f(0, 1, 0)); }
  var p = i.p; var n = i.n.xyz;
  if (tag == 0u) { p = features(p, dancer(inst.seed, tint(u32(inst.data.z))), ON_STAGE); }
  if (tag == 5u) { let c = vec3f(.040, 1.792, -.020); p = c + (p - c) * 1.42; }
  if (tag == 13u || tag == 15u) {
    // The skirt hangs from the hips, and rides up on a thigh that's raised, over the hip's joint.
    let first = bitcast<vec4u>(bones[0]);
    let at = select(first.x, first.y, before) + u32(inst.data.x) * 106u;
    let hips = bones[at + 2u];
    let own = 1.0 - smoothstep(0.93, 1.04, p.y);
    for (var k = 0u; k < 2u; k++) {
      let side = select(1.0, -1.0, k == 1u);
      let d = turned_back(hips, rotate(bones[at + select(THIGH_L, THIGH_R, k == 1u) * 2u], vec3f(0, -1, 0)));
      let thigh = atan2(d.z, -d.y);
      let near = smoothstep(-0.12, 0.05, p.x * side) * own;
      let joint = vec2f(0.945, -0.004);
      let r = p.yz - joint; let long = length(r);
      let a = atan2(r.y, -r.x);
      let room = 0.24 + 0.10 / max(long * 6.0, 0.6);
      var b = a;
      if (thigh > 0.0) { b = mix(a, max(a, thigh + room), smoothstep(-0.10, 0.09, r.y)); }
      else { b = mix(a, min(a, thigh - room), smoothstep(0.10, -0.09, r.y) * smoothstep(0.0, -0.12, thigh)); }
      let turn = (b - a) * near;
      if (abs(turn) > 1e-4) {
        let c = cos(turn); let s = sin(turn);
        // Raising is from -y toward +z.
        p = vec3f(p.x, joint.x + r.x * c + r.y * s, joint.y + r.y * c - r.x * s);
        n = vec3f(n.x, n.y * c + n.z * s, n.z * c - n.y * s);
      }
    }
  }
  return skinned(i, inst, before, p, n);
}
fn tint(rgb: u32) -> vec3f { return vec3f(f32(rgb >> 16u), f32((rgb >> 8u) & 255u), f32(rgb & 255u)) / 255.0; }
// Sequins, each tipped its own way; blurred to a plain sheen when too small to see.
fn sequins(p: vec3f, n: vec3f, size: f32, footprint: f32) -> vec3f {
  let q = vec2f(atan2(p.x, p.z) * 0.13, p.y) / size;
  let row = floor(q.y); let cell = vec2f(floor(q.x + 0.5 * modulo(row, 2.0)), row);
  let r = vec3f(hash(cell), hash(cell + 31.0), hash(cell + 77.0)) - 0.5;
  return normalize(n + r * mix(0.25, 0.8, visible(size, footprint)));
}
fn surface(v: V) -> Surface {
  let tag = u32(v.data.w + 0.5); let p = v.data.xyz; let scene = u32(v.inst.y);
  let skin = srgb(tint(u32(v.inst.z))) ;
  let seed = v.seed;
  let hair = srgb(mix(mix(vec3f(.12, .08, .06), vec3f(.44, .27, .15), fract(seed * 15.1)), vec3f(.72, .52, .30), step(.72, seed)));
  let footprint = max(length(dpdx(p)), length(dpdy(p)));
  var n = normalize(v.normal);
  let way = turned(dpdx(p), dpdy(p), dpdx(v.rel), dpdy(v.rel));
  var main = vec3f(.42, .66, .86); var second = vec3f(.90, .94, .98); var glove = vec3f(.88, .92, .96); var metal = vec3f(.80, .86, .92); var lids = vec3f(.30, .46, .66);
  if (scene == 1u) { main = vec3f(.012, .235, .135); second = vec3f(.215, .018, .13); glove = vec3f(.20, .016, .12); metal = vec3f(.94, .63, .24); lids = vec3f(.16, .20, .10); }
  if (scene == 2u) { main = vec3f(.83, .38, .11); second = vec3f(.92, .84, .67); glove = vec3f(.90, .83, .68); metal = vec3f(1.0, .71, .28); lids = vec3f(.50, .28, .10); }
  var s = plain(main, n, 0.5);
  switch tag {
    case 0u: {
      var who = dancer(seed, tint(u32(v.inst.z))); who.hair = pow(hair, vec3f(1.0 / 2.2));
      let to = -normalize(v.rel);
      let face = paint_face(p, tint(u32(v.inst.z)), who, ON_STAGE, normalize(vec3f(dot(to, way.x), dot(to, way.y), dot(to, way.z))), vec4f(pow(lids, vec3f(1.0 / 2.2)), 0.8), footprint * 1000.0);
      n = normalize(n - way.x * face.bump.x - way.y * face.bump.y);
      s.normal = normalize(mix(n, way.x * face.globe.x + way.y * face.globe.y + way.z * face.globe.z, face.eye));
      s.color = srgb(face.color); s.rough = face.rough; s.kind = K_SKIN;
    }
    case 1u, 7u: { s.color = skin; s.rough = .5; s.kind = K_SKIN; }
    case 2u, 3u: { s.color = hair * (.92 + .16 * sin((p.x + p.z * .7) * 700.0) * visible(.009, footprint)); s.rough = .42; }
    case 4u, 6u: { s.color = metal; s.metal = .85; s.rough = .24; s.glow = metal * select(.05, .02, tag == 4u); }
    case 5u: {
      s.color = second; s.rough = .75;
      if (length(p.xz - vec2f(.02, -.02)) > .0 && v.color.r > .98) { s.color *= 1.05; }
    }
    case 8u: {
      s.normal = sequins(p, n, .008, footprint); s.color = main; s.metal = .45; s.rough = .30;
      // What's worked on it: frost branching up, two rows of buttons, rays from the waist.
      var line = 0.0;
      if (scene == 0u) { let x = abs(p.x) - .02; let y = fract((p.y + abs(x) * .9) * 24.0) - .5; line = smoothstep(.16, .08, abs(y)) * smoothstep(.085, .02, abs(x)) + smoothstep(.004, .002, abs(p.x)); }
      else if (scene == 1u) { let q = vec2f(abs(p.x) - .036 - max(p.y - 1.1, 0.0) * .16, (fract(p.y * 21.0) - .5) / 21.0); line = smoothstep(.0085, .0065, length(q)); }
      else { let a = atan2(p.x, p.y - 1.02) * 6.5; line = smoothstep(.20, .10, abs(fract(a) - .5)); }
      let on = sat(line) * smoothstep(-.01, .03, p.z);
      s.color = mix(s.color, metal, on); s.metal = mix(.45, .8, on);
    }
    case 9u: {
      if (abs(p.x) < .392) { s.color = skin; s.rough = .5; s.kind = K_SKIN; }
      else { s.color = glove; s.rough = .38; }
    }
    case 10u: { s.color = glove; s.rough = .42; }
    case 11u: {
      // Sheer tights.
      let rim = 1.0 - sat(dot(n, normalize(-v.rel)));
      s.color = mix(skin * vec3f(.98, .88, .80), skin * vec3f(.62, .44, .36), pow(rim, 2.0) * .7); s.rough = .33; s.kind = K_SKIN;
    }
    case 12u, 14u: { s.color = metal; s.metal = .6; s.rough = .28; }
    case 13u, 15u: {
      s.color = second * select(1.0, .72, tag == 15u); s.rough = .62; s.kind = K_LEAF;
      let hem = smoothstep(.852, .846, p.y); 
      s.color = mix(s.color, select(metal, main, scene == 0u), hem * select(1.0, .0, tag == 15u)); s.metal = hem * select(.5, 0.0, scene == 0u || tag == 15u);
    }
    case 16u: { s.color = metal; s.metal = .8; s.rough = .25; }
    default: {}
  }
  s.color *= mix(.55, 1.0, v.color.r);
  return s;
}
