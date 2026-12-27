// What small quests leave on the ground until they're cleared away (blood/errands_tracks.blood): a child's footprints, fresh snow
// nobody has shovelled, spilled salt, the groove a snowball rolled, a sled's runners. Each lies flat along d, `wide` across.
struct Mark { p: vec3f, wide: f32, d: vec3f, kind: f32 }
@group(1) @binding(0) var<storage, read> marks: array<Mark>;
struct P { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) rel: vec3f, @location(2) world: vec3f, @location(3) @interpolate(flat) look: vec3f, @location(4) lamps: vec3f }
const PRINT = 0; const DUST = 1; const SALT = 2; const GROOVE = 3; const RUNNERS = 4;
@vertex fn vs(@builtin(vertex_index) i: u32, @builtin(instance_index) k: u32) -> P {
  let m = marks[k]; let q = vec2f(f32(i & 1u), f32(i >> 1u)) * 2.0 - 1.0;
  var o: P; o.at = vec4f(0, 0, -1, 0); o.uv = q; o.rel = vec3f(0); o.world = vec3f(0); o.look = vec3f(0); o.lamps = vec3f(0);
  if (m.wide <= 0.0) { return o; }
  let kind = i32(m.kind); let long = length(m.d); let along = m.d / max(long, 1e-4);
  let side = normalize(cross(along, vec3f(0, 1, 0)));
  // Strips overlap a little, so that a bend has no gap.
  let over = select(0.0, 0.45, kind == DUST || kind == SALT);
  let world = m.p + along * (mix(-over, long + over, q.y * 0.5 + 0.5)) + side * q.x * m.wide * 0.5 + vec3f(0, 0.010, 0);
  let rel = (world - F.cam.xyz) - F.cam_frac.xyz; let away = length(rel);
  let far = select(select(70.0, 34.0, kind == PRINT || kind == SALT), 90.0, kind == DUST);
  if (away > far + 4.0) { return o; }
  o.at = F.view_proj * vec4f(rel * (1.0 - min(0.02, 0.03 / max(away, 0.5))), 1);
  o.rel = rel; o.world = world;
  o.look = vec3f(m.kind, long, fract(m.p.x * 7.13 + m.p.z * 3.7));
  let uv = o.at.xy / max(o.at.w, 0.01) * vec2f(0.5, -0.5) + 0.5;
  let cell = cluster_of(clamp(uv, vec2f(0), vec2f(0.999)), max(o.at.w, 0.1)) * PER_CLUSTER;
  var light = vec3f(0);
  for (var h = 1u; h <= min(clusters[cell], 8u); h++) {
    let lamp = lamps[clusters[cell + h]]; let to = lamp.rel - rel; let d2 = dot(to, to);
    light += lamp_light(lamp, to, d2) * sat(to.y / sqrt(max(d2, 0.01)));
  }
  o.lamps = light;
  o.uv = vec2f(q.x, q.y);
  return o;
}
@fragment fn fs(i: P) -> @location(0) vec4f {
  let kind = i32(i.look.x + 0.5); let away = length(i.rel); let w = i.world.xz;
  let far = select(select(70.0, 34.0, kind == PRINT || kind == SALT), 90.0, kind == DUST);
  let seen = smoothstep(far, far * 0.7, away);
  let sun = sun_through(i.rel, vec3f(0, 1, 0), away, 0.5, false);
  let sky = ambient_from(vec3f(0, 1, 0)) + i.lamps; let direct = F.sun_color.rgb * sat(F.sun.y) * sun;
  let fp = max(fwidth(w.x) + fwidth(w.y), 1e-4);
  let white = vec3f(0.80, 0.83, 0.87);
  switch kind {
    case PRINT: {
      // A sole and a heel pressed in, shaded on the side the light comes over, with the rim it pushed up.
      let waist = 1.0 - 0.26 * smoothstep(0.35, 0.0, abs(i.uv.y + 0.25)); let u = vec2f(i.uv.x * 1.45, i.uv.y * 1.22);
      let r = length(vec2f(u.x / waist, pow(abs(u.y), 2.4))) + 0.10 * (noise(w * 60.0) - 0.5);
      let sole = smoothstep(1.0, 0.78, r) * mix(0.62, 1.0, smoothstep(0.02, 0.10, abs(u.y + 0.32)));
      let rim = smoothstep(1.55, 1.12, r) * (1.0 - sole);
      let tread = 0.88 + 0.12 * step(0.5, fract(i.uv.y * 4.5)) * smoothstep(0.03, 0.01, fp);
      let a = (sole * 0.86 + rim * 0.55) * seen;
      let c = mix(white * 1.08 * (sky + direct), white * vec3f(0.42, 0.48, 0.58) * tread * (sky * 0.95 + direct * 0.30), sole / max(sole + rim * 0.6, 1e-3));
      return vec4f(c * a, a);
    }
    case DUST: {
      let edge = abs(i.uv.x) + (noise(w * 1.3) - 0.5) * 0.65 + (noise(w * 5.0) - 0.5) * 0.35;
      let a = smoothstep(0.92, 0.42, edge) * smoothstep(1.0, 0.86, abs(i.uv.x)) * smoothstep(0.0, 0.8, (0.5 - 0.5 * abs(i.uv.y)) * (i.look.y + 0.9)) * mix(0.84, 0.95, noise(w * 0.9)) * seen;
      if (a < 0.004) { discard; }
      let grain = 0.72 + 0.10 * noise(w * 3.1) + 0.06 * noise(w * 0.7) + 0.05 * (hash(floor(w * 220.0)) - 0.5) * smoothstep(0.012, 0.004, fp);
      return vec4f(white * grain * (sky + direct) * a, a);
    }
    case SALT: {
      let cell = floor(w * 46.0); let r = vec2f(hash(cell), hash(cell + 91.7));
      let thick = smoothstep(1.0, 0.25, abs(i.uv.x) + (noise(w * 1.7) - 0.5) * 0.9);
      let speck = step(1.0 - 0.26 * thick, r.x) * smoothstep(0.42, 0.22, length(fract(w * 46.0) - 0.5 - (r.yx - 0.5) * 0.4));
      // Far away it's only a paler, drier pavement.
      let a = mix(speck * 0.85, 0.07 * thick, smoothstep(0.004, 0.012, fp)) * seen;
      if (a < 0.004) { discard; }
      return vec4f(vec3f(0.86, 0.87, 0.88) * (sky + direct) * a, a);
    }
    case GROOVE: {
      let x = abs(i.uv.x + (noise(w * 5.0) - 0.5) * 0.16);
      let bed = smoothstep(0.80, 0.62, x); let rim = smoothstep(1.0, 0.86, x) * (1.0 - bed);
      let rib = 0.90 + 0.12 * noise(w * 9.0) + 0.05 * noise(w * 31.0);
      let a = (bed * 0.62 + rim * 0.80) * seen;
      let c = mix(white * 1.10 * (sky + direct), white * vec3f(0.60, 0.66, 0.74) * rib * (sky + direct * 0.55), bed / max(bed + rim, 1e-3));
      return vec4f(c * a, a);
    }
    default: {
      // Two runners' lines, and the snow between them brushed smooth.
      let x = abs(i.uv.x); let line = smoothstep(0.10, 0.045, abs(x - 0.70) + 0.02 * noise(w * 30.0));
      let ridge = smoothstep(0.20, 0.12, abs(x - 0.70)) * (1.0 - line); let bed = smoothstep(0.66, 0.58, x) * 0.16;
      let a = (line * 0.72 + ridge * 0.55 + bed) * seen;
      let c = mix(white * 1.08 * (sky + direct), white * vec3f(0.48, 0.54, 0.64) * (sky + direct * 0.4), sat((line + bed * 0.5) / max(line + ridge + bed, 1e-3)));
      return vec4f(c * a, a);
    }
  }
}
