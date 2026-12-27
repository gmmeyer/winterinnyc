// The dancers of the show (blood/show*.blood), shaped by tools/show_dancer.py, whose part numbers these are. An instance's data:
// its bones' slot, which scene's costume (0 frost, 1 avenue, 2 gold), and the skin's color.
const THIGH_L = 45u; const THIGH_R = 49u;
fn turned_back(q: vec4f, v: vec3f) -> vec3f { return rotate(vec4f(-q.xyz, q.w), v); }
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let tag = u32(i.data.w); let scene = u32(inst.data.y);
  if ((tag == 4u && scene != 0u) || (tag == 5u && scene != 1u) || (tag == 6u && scene != 2u)) { return Local(vec3f(0), vec3f(0, 1, 0)); }
  var p = i.p; var n = i.n.xyz;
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
fn dot_of(q: vec2f, radii: vec2f) -> f32 { let d = q / radii; return exp(-dot(d, d)); }
// Stage make-up, in millimeters about the eyes' line: it has to read from the balcony.
fn made_up(p: vec3f, skin: vec3f, hair: vec3f, lids: vec3f) -> vec3f {
  let q = vec2f(abs(p.x), p.y - 1.685) * 1000.0; let e = q - vec2f(31, 0);
  var c = skin * (1.0 - 0.18 * dot_of(e, vec2f(21, 13)));
  c = mix(c, c * vec3f(1.18, 0.70, 0.70), 0.6 * dot_of(q - vec2f(47, -27), vec2f(17, 13)));
  c = mix(c, lids, 0.55 * dot_of(e - vec2f(2, 7), vec2f(17, 6)));
  c = mix(c, hair * 0.7, 0.9 * dot_of(vec2f(e.x, e.y - 17.0 + 0.018 * (e.x - 4.0) * (e.x - 4.0)), vec2f(18, 2.8)));
  let t = e.x / 15.5; let open = max(0.0, 1.0 - t * t); let lid = e.y - 1.2 * t;
  let eye = smoothstep(-1.2, 0.8, min(5.0 * open - lid, lid + 3.4 * open)) * smoothstep(1.1, 0.9, abs(t));
  c = mix(c, mix(vec3f(.74, .70, .66), vec3f(.10, .065, .05), smoothstep(6.2, 4.6, length(e - vec2f(-0.4, 1.0)))), eye);
  c = mix(c, vec3f(.025, .018, .016), 0.95 * dot_of(vec2f(e.x - 1.0, lid - 5.2 * open), vec2f(16.5, 1.9)));
  c *= 1.0 - 0.4 * dot_of(q - vec2f(8, -42), vec2f(4.0, 2.2));
  // A smile.
  let m = q.y + 72.0 - 0.0075 * q.x * q.x;
  c = mix(c, vec3f(.44, .035, .05), smoothstep(24.0, 20.0, q.x) * smoothstep(7.4, 5.4, abs(m)) * (1.0 - 0.45 * sat(q.x / 24.0)));
  c = mix(c, vec3f(.80, .77, .73), 0.9 * smoothstep(17.0, 13.0, q.x) * smoothstep(2.8, 1.7, abs(m + 0.4)));
  return mix(skin, c, smoothstep(.023, .057, p.z));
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
  var main = vec3f(.42, .66, .86); var second = vec3f(.90, .94, .98); var glove = vec3f(.88, .92, .96); var metal = vec3f(.80, .86, .92); var lids = vec3f(.30, .46, .66);
  if (scene == 1u) { main = vec3f(.012, .235, .135); second = vec3f(.215, .018, .13); glove = vec3f(.20, .016, .12); metal = vec3f(.94, .63, .24); lids = vec3f(.16, .20, .10); }
  if (scene == 2u) { main = vec3f(.83, .38, .11); second = vec3f(.92, .84, .67); glove = vec3f(.90, .83, .68); metal = vec3f(1.0, .71, .28); lids = vec3f(.50, .28, .10); }
  var s = plain(main, n, 0.5);
  switch tag {
    case 0u: { s.color = made_up(p, skin, hair, lids); s.rough = .5; s.kind = K_SKIN; }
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
