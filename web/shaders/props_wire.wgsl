// Overhead wires (props_models.blood's `wires`): six hanging between two poles. inst.data: which there are (1 a drop to a
// house, 2 three-phase, 4 a guy), how much higher the far end is, the pole's height, the span (m).
fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local {
  let w = i32(i.data.x + 0.5); let bits = u32(inst.data.x + 0.5); let t = i.p.z;
  let drop = (bits & 1u) != 0u; let three = (bits & 2u) != 0u; let guy = (bits & 4u) != 0u;
  var across = 0.14; var down = 4.6; var sag = 0.016; var r = 0.016; var there = !drop && !guy;
  switch w {
    case 0: { across = 0.95; down = 0.2; sag = 0.012; r = 0.008; }
    case 1: { across = -0.95; down = 0.2; sag = 0.012; r = 0.008; }
    case 2: { across = 0.0; down = -0.16; sag = 0.012; r = 0.008; there = there && three; }
    case 3: { down = select(1.6, 0.55, guy); sag = select(select(0.022, 0.03, drop), 0.0, guy); r = select(select(0.016, 0.011, drop), 0.012, guy); there = true; }
    case 4: { down = 4.1; r = 0.026; }
    default: {}
  }
  if (!there) { return Local(vec3f(0), i.n.xyz); }
  let high = inst.data.z; let span = inst.data.w;
  // A drop or a guy ends where the tile says; a line's wires end as far below the next pole's top as they began.
  let end = high + inst.data.y - select(down, 0.0, drop || guy);
  let y = mix(high - down, end, t) - 4.0 * sag * span * t * (1.0 - t);
  // At least a pixel wide.
  let mid = camera_rel(inst.pos) + rotate(inst.turn, vec3f(across, y, t * span));
  r = max(r * (1.0 + 0.6 * F.weather.x), length(mid) * F.lens.z / F.size.y * 0.8);
  let sway = select(0.02, 0.0, guy) * sin(time * 0.9 + inst.seed * 40.0 + f32(w)) * 4.0 * t * (1.0 - t) * length(F.weather.zw);
  return Local(vec3f(across + i.p.x * r + sway, y + i.p.y * r, t * span) / inst.size, i.n.xyz * inst.size);
}
fn surface(v: V) -> Surface {
  let guard = (u32(v.inst.x + 0.5) & 4u) != 0u && (1.0 - v.local.z) * v.inst.w < 2.4;
  var s = plain(select(vec3f(0.02), vec3f(0.75, 0.5, 0.02), guard), normalize(v.normal), 0.6);
  let lies = smoothstep(0.75, 0.95, s.normal.y) * smoothstep(0.4, 0.9, F.weather.x) * 0.7;
  s.color = mix(s.color, snow_color(v.world), lies);
  return s;
}
