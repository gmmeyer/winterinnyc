// Lights the surfaces: sun, sky, bounce, lamps, mirrors; then the sky behind them, and haze over all.
@group(1) @binding(0) var color_map: texture_2d<f32>;
@group(1) @binding(1) var normal_map: texture_2d<f32>;
@group(1) @binding(2) var glow_map: texture_2d<f32>;
@group(1) @binding(3) var occlusion_map: texture_2d<f32>;
@group(1) @binding(4) var last_picture: texture_2d<f32>;
fn ggx(n: vec3f, v: vec3f, l: vec3f, rough: f32, f0: vec3f) -> vec3f {
  let a = rough * rough; let a2 = max(a * a, 2e-5); let h = normalize(v + l);
  let nh = sat(dot(n, h)); let nl = sat(dot(n, l)); let nv = sat(dot(n, v)) + 1e-4;
  let d = a2 / (PI * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0));
  let vis = 0.5 / (nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2) + 1e-5);
  return (f0 + (1.0 - f0) * pow(1.0 - sat(dot(v, h)), 5.0)) * min(d * vis, 60.0) * nl;
}
fn mirror_share(f0: vec3f, rough: f32, nv: f32) -> vec3f {  // split-sum fit (Karis)
  let r = rough * vec4f(-1, -0.0275, -0.572, 0.022) + vec4f(1, 0.0425, 1.04, -0.04);
  let a = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
  return f0 * (-1.04 * a + r.z) + 1.04 * a + r.w;
}
// Follows a mirrored ray over the screen. Returns last frame's color there and how sure we are.
fn trace(rel: vec3f, dir: vec3f, noise0: f32) -> vec4f {
  let full = vec2f(textureDimensions(depth_map));
  let steps = 26; var t = 0.15 + 0.02 * length(rel); var before = 0.0;
  for (var k = 0; k < steps; k++) {
    let at = t * (1.0 + 0.25 * (noise0 - 0.5));
    let p = rel + dir * at; let c = F.clean_view_proj * vec4f(p, 1);
    if (c.w <= F.lens.x) { break; }
    let uv = c.xy / c.w * vec2f(0.5, -0.5) + 0.5;
    if (any(uv < vec2f(0)) || any(uv > vec2f(1))) { break; }
    let there = view_distance(textureLoad(depth_map, vec2i(uv * full), 0)); let gap = c.w - there;
    if (gap > 0.0 && gap < (at - before) * 1.5 + 0.3) {
      var lo = before; var hi = at;   // close in
      for (var r = 0; r < 5; r++) {
        let m = 0.5 * (lo + hi); let cc = F.clean_view_proj * vec4f(rel + dir * m, 1);
        let u = cc.xy / cc.w * vec2f(0.5, -0.5) + 0.5;
        if (cc.w > view_distance(textureLoad(depth_map, vec2i(u * full), 0))) { hi = m; } else { lo = m; }
      }
      let old = F.prev_view_proj * vec4f(rel + dir * hi + F.cam_move.xyz, 1);
      let q = old.xy / old.w * vec2f(0.5, -0.5) + 0.5;
      let edge = min(min(q.x, 1.0 - q.x), min(q.y, 1.0 - q.y));
      return vec4f(min(textureSampleLevel(last_picture, smooth_clamp, q, 0.0).rgb, vec3f(12)), smoothstep(0.0, 0.08, edge));
    }
    before = at; t *= 1.28;
  }
  return vec4f(0);
}
fn stars(d: vec3f) -> vec3f {
  let p = d * 180.0; let c = floor(p); let r = hash3(c);
  let point = smoothstep(0.35, 0.0, length(fract(p) - 0.5)) * step(0.9975, r);
  return vec3f(0.5, 0.55, 0.65) * point * smoothstep(0.1, 0.5, d.y) * F.sun_color.w * (1.0 - F.air.z);
}
@fragment fn fs(i: Screen) -> @location(0) vec4f {
  let px = vec2i(i.at.xy); let depth = textureLoad(depth_map, px, 0);
  if (depth <= 0.0) {
    let dir = normalize(rel_at(i.uv, 1e-5));
    var c = sky_light(normalize(vec3f(dir.x, max(dir.y, 0.0), dir.z)));
    let disc = smoothstep(0.99996, 0.999985, dot(dir, F.sky_sun.xyz)) * (1.0 - cloud_cover(dir));
    c += F.sun_color.rgb * disc * 60.0 * step(0.0, F.sky_sun.y) + stars(dir) * (1.0 - cloud_cover(dir));
    let up = F.room.w * smoothstep(0.12, 0.01, dir.y); let h = haze(dir * mix(6000.0, 16000.0, up));   // (from a tower's top the far shore must melt into it)
    // Haze already is most of the horizon's sky; blend rather than add.
    return vec4f(mix(c, h.rgb / max(1.0 - h.a, 1e-3), (1.0 - h.a) * mix(0.75, 1.0, up)), 1);
  }
  let g0 = textureLoad(color_map, px, 0); let g1 = textureLoad(normal_map, px, 0); let g2 = textureLoad(glow_map, px, 0);
  let mid = round(g1.z * 255.0); let lo = vec2f(floor(mid / 16.0), modulo(mid, 16.0));
  let n = oct_unpack((round(g1.xy * 255.0) * 16.0 + lo) / 4095.0 * 2.0 - 1.0);
  let rough = g1.w; let kind = u32(g2.a); let metal = fract(g2.a) / 0.9; let open = g0.a;
  let rel = rel_at(i.uv, depth); let away = length(rel); let look = -rel / away;
  let noise0 = dither(i.at.xy);
  let near = select(vec4f(0, 0, 0, 1), textureSampleLevel(occlusion_map, smooth_clamp, i.uv, 0.0), F.quality.x > 0.5);
  let ao = near.a; let base = g0.rgb * (1.0 - metal);
  let f0 = mix(vec3f(select(0.04, 0.05, kind == K_GLASS)), g0.rgb, metal);

  let inside = in_room(rel);   // no sun, sky or street lamps in a room, and none of its lamps in the street

  // Sun.
  let nl = dot(n, F.sun.xyz);
  var sun = 0.0;
  if (nl > -0.35 || kind != K_PLAIN) { sun = sun_through(rel, n, away, noise0, F.quality.x > 0.5); }
  if (inside) { sun = 0.0; }
  var facing = sat(nl);
  if (kind == K_SNOW) { facing = sat((nl + 0.18) / 1.18); }              // light wanders inside snow
  if (kind == K_LEAF) { facing = sat(nl) * 0.7 + 0.3 * abs(nl); }
  // Light goes a little way into skin and comes out redder, past where the surface turns from the sun.
  let through = select(vec3f(facing), saturate((vec3f(nl) + vec3f(0.36, 0.20, 0.13)) / vec3f(1.36, 1.20, 1.13)), kind == K_SKIN);
  var light = base * F.sun_color.rgb * (through * sun);
  var shine = ggx(n, look, F.sun.xyz, rough, f0) * F.sun_color.rgb * sun * PI;
  if (kind == K_SNOW && away < 40.0) {  // crystals
    let w = rel + F.cam.xyz + F.cam_frac.xyz; let cell = floor(w * 90.0);
    let tilt = normalize(vec3f(hash3(cell), hash3(cell + 7.0), hash3(cell + 13.0)) - 0.5);
    shine += F.sun_color.rgb * sun * step(0.985, dot(reflect(-look, normalize(n + tilt * 0.8)), F.sun.xyz)) * 1.5 * sat(1.0 - away / 40.0);
  }

  // Sky and bounce. Down a street the sky is a strip overhead; the rest is walls and snow.
  let up = ambient_from(n);
  let walls = (sky_ambient[2].rgb * 0.24 + F.sun_color.rgb * 0.05) * vec3f(1.04, 1.0, 0.94) * (0.6 + 0.4 * F.weather.x);
  let sky = select(mix(walls, up, open), F.room.rgb * (0.86 + 0.14 * n.y), inside);
  // Many bounces inside bright corners keep snow from going gray (Jimenez et al.).
  let lift = max(vec3f(ao), ((ao * (2.0404 * g0.rgb - 0.3324) - (4.7951 * g0.rgb - 0.6417)) * ao + (2.7552 * g0.rgb + 0.6903)) * ao);
  light += base * (sky * lift + near.rgb * F.quality.w);

  // Lamps.
  let cell = cluster_of(i.uv, view_distance(depth)) * PER_CLUSTER;
  let count = min(clusters[cell], PER_CLUSTER - 1u);
  for (var k = 1u; k <= count; k++) {
    let l = lamps[clusters[cell + k]]; let to = l.rel - rel; let d2 = dot(to, to);
    if (d2 < l.reach * l.reach && in_room(l.rel) == inside) {
      let e = lamp_light(l, to, d2); let dir = normalize(to);
      light += base * e * sat((dot(n, dir) + select(0.0, 0.25, kind != K_PLAIN)) / select(1.0, 1.25, kind != K_PLAIN)) * (0.4 + 0.6 * ao);
      shine += ggx(n, look, dir, max(rough, 0.12), f0) * e * PI;
    }
  }

  // Mirrors: the screen where it shows what we need, else the sky above the roofs and dark walls below.
  let nv = sat(dot(n, look)); let share = mirror_share(f0, rough, nv);
  var m = reflect(-look, n);
  if (dot(m, n) < 0.02) { m = normalize(m + n * 0.05); }
  let roofline = (1.0 - open) * 0.95 + 0.02;
  let clear = smoothstep(roofline - 0.12 - rough * 0.4, roofline + 0.12 + rough * 0.4, m.y + select(0.0, 0.3, open > 0.97));
  var mirrored = select(mix(walls * 0.55 + sky_ambient[3].rgb * 0.1, sky_mirror(m, rough), clear), F.room.rgb * 0.8, inside);
  if (F.quality.z > 0.5 && rough < 0.45 && max(share.r, max(share.g, share.b)) > 0.03) {
    let jitter = (vec3f(noise0, fract(noise0 * 13.7), fract(noise0 * 31.1)) - 0.5) * rough * rough * 0.9;
    let hit = trace(rel + n * 0.02 * (1.0 + away * 0.05), normalize(m + jitter), noise0);
    mirrored = mix(mirrored, hit.rgb, hit.a * smoothstep(0.45, 0.3, rough));
  }
  shine += mirrored * share * mix(ao, 1.0, 0.3);
  var c = light + shine + g2.rgb;
  let h = haze(rel);
  c = c * h.a + h.rgb;
  return vec4f(c, 1);
}
