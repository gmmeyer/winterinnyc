// Snow that hands have shaped: walls, snowmen, balls. The ground's snow, pressed: a little bluer in its hollows, patted uneven.
fn surface(v: V) -> Surface {
  let p = v.world;
  let n0 = normalize(v.normal);
  let fp = max(length(dpdx(p)), length(dpdy(p)));
  // Seen along whichever axis it faces most: bumps of a mitten's size and grain close up, as slopes, from noise beside itself.
  let f = abs(n0);
  let flat = f.y > max(f.x, f.z); let east = !flat && f.x > f.z;
  let a = select(select(p.xy, p.zy, east), p.xz, flat);
  let e = 0.05;
  let big = noise(a * 6.0) * 0.7 + noise(a * 13.0 + 5.0) * 0.3;
  let slope = vec2f(noise((a + vec2f(e, 0)) * 6.0), noise((a + vec2f(0, e)) * 6.0)) - noise(a * 6.0);
  let grain = (vec2f(noise(a * 160.0), noise(a.yx * 160.0 + 31.0)) - 0.5) * visible(0.007, fp);
  let b = slope * 0.55 + grain * 0.30;
  let n = normalize(n0 + select(select(vec3f(b.x, b.y, 0), vec3f(0, b.y, b.x), east), vec3f(b.x, 0, b.y), flat));
  var c = snow_color(p) * mix(0.90, 1.03, big);
  c = mix(c, c * vec3f(0.93, 0.97, 1.02), smoothstep(0.45, 0.15, big) * 0.7);
  // At dusk the light from around is the city's, warm: here it's the meadow's, as blue as the snow lying round about.
  c *= mix(vec3f(1), vec3f(0.56, 0.70, 0.86), smoothstep(0.35, 0.05, F.sky_sun.y) * (1.0 - 0.7 * sat(n0.y)));
  return plain(c, n, 0.83);
}
