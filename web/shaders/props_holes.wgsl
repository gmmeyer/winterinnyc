// The wire basket's mesh from a few steps away: a pattern of wires with nothing between.
fn keep(v: V) -> bool {
  if (v.data.w < 0.5) { return true; }
  let turn = atan2(v.local.x, v.local.z) / 6.2832 * 26.0; let k = v.local.y / 0.885 * 1.45 / 6.2832 * 26.0;
  let foot = length(v.rel) * F.lens.z * 2.0 / F.size.y / 0.065;
  let wide = max(0.09, foot * 0.55);
  return min(abs(fract(turn + k) - 0.5), abs(fract(turn - k) - 0.5)) < wide;
}
