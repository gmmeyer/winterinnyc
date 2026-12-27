// The bike-share bike (blood/bike_model.blood). data: part, what it's made of. An instance's data: the wheels' roll,
// the crank, the steering, flags (1 lights, 2 stand down, 4 snowed on, 8 gray); seed: how fast the wheels spin (rad/s).
const PIVOT = vec3f(0, 0.91, 0.428); const AXIS = vec3f(0, 0.97793, -0.20893); const HUB = vec3f(0, 0.307, -0.075);
fn about(p: vec3f, axis: vec3f, a: f32) -> vec3f { return p * cos(a) + cross(axis, p) * sin(a) + axis * dot(axis, p) * (1.0 - cos(a)); }
fn flag(inst: vec4f, bit: u32) -> bool { return (u32(inst.w + 0.5) & bit) != 0u; }
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let part = i32(i.data.x + 0.5); let d = inst.data; let x = vec3f(1, 0, 0);
  var p = i.p; var n = i.n.xyz;
  if (part == 2 || part == 3) {
    let c = vec3f(0, 0.345, select(-0.55, 0.55, part == 2));
    p = about(p - c, x, d.x) + c; n = about(n, x, d.x);
  } else if (part >= 4 && part <= 6) {
    if (part > 4) { let c = HUB + vec3f(0, select(-0.17, 0.17, part == 5), 0); p = about(p - c, x, -d.y) + c; n = about(n, x, -d.y); }
    p = about(p - HUB, x, d.y) + HUB; n = about(n, x, d.y);
  } else if (part == 7 && !flag(d, 2u)) {
    let c = vec3f(0.05, 0.30, -0.29); let a = normalize(vec3f(1, 0.35, 0));
    p = about(p - c, a, 1.45) + c; n = about(n, a, 1.45);
  }
  if (part == 1 || part == 2) { p = about(p - PIVOT, AXIS, d.z) + PIVOT; n = about(n, AXIS, d.z); }
  return Local(p, n);
}
fn keep(v: V) -> bool {
  let what = i32(v.data.y + 0.5);
  if (what != 8 && what != 10) { return true; }
  // Spokes blur into a haze at speed; the steady pass averages the dither.
  let blur = smoothstep(7.0, 16.0, v.seed); let r = dither(v.at.xy);
  if (what == 10) { return r >= blur; }
  return r < blur * 0.13;
}
fn surface(v: V) -> Surface {
  let what = i32(v.data.y + 0.5); let n = normalize(v.normal);
  var s = plain(srgb(v.color.rgb), n, 0.5);
  let p = v.local; let night = F.sun_color.w; let lit = flag(v.inst, 1u);
  let pixel = max(length(fwidth(p)), 1e-5); let turnwise = fwidth(v.uv.x);
  let speck = noise(p.zy * 90.0 + p.x * 50.0) * visible(0.011, pixel);
  switch what {
    case 0: { s.rough = 0.24 + 0.05 * speck; if (flag(v.inst, 8u)) { s.color = vec3f(0.55, 0.57, 0.60); } }                                                 // enamel
    case 1, 10: { s.metal = 0.9; s.rough = 0.36; s.color *= 0.85; }                             // brushed alloy
    case 9: { s.metal = 1.0; s.rough = 0.13; }
    case 2: {                                                                                   // rubber
      s.rough = 0.86; s.color *= 0.62;
      if (v.data.x > 1.5 && v.data.x < 3.5 && v.uv.y > 0.325) {
        let groove = stripes(v.uv.x * 84.0 + abs(p.x) * 60.0, 0.32, turnwise * 84.0) * visible(0.02, pixel);
        s.color *= 1.0 - 0.55 * groove;
      }
    }
    case 3: { s.rough = 0.52 + 0.12 * speck; s.color *= 0.8; }                                  // molded plastic
    case 7: { s.rough = 0.44 + 0.2 * speck; s.color *= 0.8; }
    case 4: { s.rough = 0.18; s.glow = s.color * 0.012 * night; }
    case 5: { s.rough = 0.12; if (lit) { s.glow = vec3f(0.95, 0.97, 1.0) * mix(1.6, 2.6, night); } }
    case 6: { s.rough = 0.15; if (lit) { s.glow = vec3f(1.0, 0.035, 0.03) * mix(1.1, 0.75, night); } }
    default: { s.metal = 0.6; }
  }
  // A winter's road salt and grime, thickest low down and behind the wheels.
  if (what != 5 && what != 6 && what != 8) {
    let low = smoothstep(0.75, 0.10, p.y) * (0.45 + 0.55 * noise(p.zy * vec2f(23.0, 11.0) + p.x * 7.0));
    let film = low * F.weather.x * select(0.42, 0.22, what == 2);
    s.color = mix(s.color, vec3f(0.30, 0.29, 0.275), film); s.metal *= 1.0 - film; s.rough = mix(s.rough, 0.85, film);
  }
  if (flag(v.inst, 4u) && what != 8 && what != 10 && (v.data.x < 1.5)) {
    let lies = snow_amount(n, v.world * 6.0, 0.9);
    s.color = mix(s.color, snow_color(v.world), lies); s.rough = mix(s.rough, 0.85, lies); s.metal *= 1.0 - lies;
    if (lies > 0.5) { s.kind = K_SNOW; }
  }
  return s;
}
