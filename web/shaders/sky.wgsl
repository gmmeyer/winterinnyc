// The sky: scattered sunlight, clouds, stars and the city's glow; and what it lends the light pass: a small
// panorama to mirror (with blurrier mips) and the light falling from six directions.
fn ray_shell(h: f32, mu: f32, top: f32) -> f32 {  // distance to the shell `top` km up, from h km, looking up at mu
  let r = 6371.0 + h; let t = 6371.0 + top;
  return -r * mu + sqrt(max(r * r * (mu * mu - 1.0) + t * t, 0.0));
}
const RAYLEIGH = vec3f(5.8e-3, 13.5e-3, 33.1e-3);
const OZONE = vec3f(0.65e-3, 1.88e-3, 0.085e-3);
fn optical(h: f32, mu: f32) -> vec3f {  // optical depth to space (Chapman-like fit)
  let c = max(mu, -0.05);
  let path = 1.0 / (c + 0.15 * pow(max(93.885 - degrees(acos(clamp(c, -1.0, 1.0))), 0.6), -1.253));
  return (RAYLEIGH * 8.4 * exp(-h / 8.4) + OZONE * 12.0 + vec3f(5.0e-3) * 1.2 * exp(-h / 1.2)) * path;
}
fn clear_sky(dir: vec3f, sun: vec3f) -> vec3f {
  let mu = max(dir.y, 0.004);
  let far = ray_shell(0.02, mu, 60.0);
  let cs = dot(dir, sun);
  let rayleigh = 0.0597 * (1.0 + cs * cs);
  let g = 0.78; let mie = 0.0796 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * cs, 1.5);
  var light = vec3f(0); var seen = vec3f(0); var t0 = 0.0;
  for (var i = 0; i < 12; i++) {
    let x = (f32(i) + 1.0) / 12.0; let t1 = far * x * x; let dt = t1 - t0; let t = 0.5 * (t0 + t1); t0 = t1;
    let h = mu * t + t * t * (1.0 - mu * mu) / 12742.0;
    let r = RAYLEIGH * exp(-h / 8.4); let m = 5.0e-3 * exp(-h / 1.2);
    seen += (r + m) * dt;
    // The earth's own shadow, after sunset.
    let up = sun.y + sqrt(2.0 * max(h, 0.0) / 6371.0);
    let lit = exp(-optical(h, max(up, 0.0))) * smoothstep(-0.02, 0.03, up);
    light += exp(-seen) * (r * rayleigh + m * mie + r * 0.045) * lit * dt;  // the last term: light scattered twice
  }
  return light * 20.0;
}
// Night's sky over the city: sodium and LED light on the haze, brighter low down and under clouds.
fn city_glow(dir: vec3f) -> vec3f {
  let low = exp(-max(dir.y, 0.0) * 3.2);
  return mix(vec3f(0.010, 0.013, 0.024), vec3f(0.052, 0.043, 0.038), low * 0.8 + 0.2 * F.air.z) * F.sun_color.w;
}
fn cloud_cover(dir: vec3f) -> f32 {
  if (dir.y < 0.01) { return F.air.z; }
  let p = dir.xz / (dir.y + 0.12) * 1.4 + F.cam.w * 0.004 * vec2f(1, 0.35);
  let n = fbm(p) * 0.65 + fbm(p * 2.7 + 9.0) * 0.35;
  return smoothstep(0.62 - 0.75 * F.air.z, 0.92 - 0.55 * F.air.z, n);
}
// Everything but the sun's disc and the stars.
fn sky_light(dir: vec3f) -> vec3f {
  let sun = F.sky_sun.xyz;
  let day = clear_sky(vec3f(dir.x, max(dir.y, 0.0), dir.z), sun);
  let cover = cloud_cover(dir);
  // Clouds: the sun's light through and off them, grayer the thicker; the sky's own light from below.
  let sunny = exp(-optical(2.0, max(sun.y + 0.02, 0.0))) * smoothstep(-0.10, 0.06, sun.y) * 20.0;
  let through = sunny * (0.030 + 0.075 * max(sun.y, 0.0) + 0.05 * pow(sat(dot(dir, sun)), 6.0) * (1.0 - 0.8 * F.air.z));
  let shape = fbm(dir.xz / (max(dir.y, 0.0) + 0.12) * 3.1 + 4.0);
  let zenith = clear_sky(vec3f(0, 1, 0), sun);
  var cloud = (through * 0.5 + zenith * 0.45) * mix(1.1, 0.72, F.air.z * shape) * mix(0.9, 1.08, sat(dir.y));
  cloud = mix(cloud, luma(cloud) * vec3f(0.95, 1.0, 1.06), mix(0.5, 0.85, F.air.z));   // droplets scatter every color alike
  return mix(day, cloud, cover * 0.96) + city_glow(dir) * (1.0 + cover);
}
