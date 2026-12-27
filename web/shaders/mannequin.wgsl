// The bare mannequin, for trying poses.
fn surface(v: V) -> Surface {
  var s = plain(vec3f(0.42, 0.40, 0.38), v.normal, 0.7);
  if (v.data.x > 0.5) { s.color = vec3f(0.12, 0.13, 0.16); }
  return s;
}
