// Rowhouse ironwork, masonry posts, evergreen shrubs and striped metal awnings.
// uv: along and up. code.x: part + 16 * variant. code.y: house seed.
// December: on about a third of the houses, a swag with lights along the stoop's iron railings (not the yard fence,
// which is a little taller). The same choice as at the door: building.wgsl's picked(seed, 11).
fn swag(p: vec2f, top: f32, seed: f32) -> f32 {
  if (top>0.75 || hash(vec2f(floor(seed*64.0+0.5),11.0))>=0.34) { return 1.0; }
  return p.y-(top-0.07-0.09*abs(sin(p.x*5.2)));
}
fn keep(v: V) -> bool {
  let fp = max(fwidth(v.uv), vec2f(1e-4));
  let code = i32(round(v.code.x));
  let part = code % 16;
  let variant = code / 16;
  let p = v.uv;
  if (part == 0) {
    let height = f32(variant % 16) * 0.1;
    let length = f32(variant / 32) * 0.01;
    let rails = max(band(p.y, -1.0, 0.048, fp.y), band(p.y, height - 0.058, 100.0, fp.y));
    let posts = max(band(p.x, -1.0, 0.065, fp.x), band(p.x, length - 0.065, 100.0, fp.x));
    let pickets = centered_stripes(p.x / 0.12, 0.24, fp.x / 0.12);
    let green = band(abs(swag(p, height, v.code.y)), -1.0, 0.04 + 0.025 * noise(p * 47.0), fp.y);
    return max(max(rails, posts * f32((variant / 16) % 2)), max(pickets, green)) >= 0.43;
  }
  if (part == 3 && p.y < 0.0 && p.y > -0.2) {
    let scallop = vec2f((fract(p.x / 0.2) - 0.5) * 0.2, min(p.y + 0.1, 0.0));
    return length(scallop) <= 0.1;
  }
  return true;
}

fn surface(v: V) -> Surface {
  let fp = max(fwidth(v.uv), vec2f(1e-4));
  let code = i32(round(v.code.x));
  let part = code % 16;
  let variant = code / 16;
  let p = v.uv;
  let seed = v.code.y;
  let n = normalize(v.normal);
  var s = plain(srgb(vec3f(0.15, 0.16, 0.16)), n, 0.48);
  s.open = 0.78;
  var ledge = 0.0;
  var exposure = 0.9;
  switch part {
    case 0: {
      let top = f32(variant % 16) * 0.1;
      let edge = band(p.y, top - 0.025, top, fp.y);
      let roll = centered_stripes(p.x / 0.12 - 0.055, 0.11, fp.x / 0.12);
      s.color *= 1.0 + 0.35 * edge + 0.16 * roll * visible(0.025, fp.x);
      s.metal = 0.16;   // dark paint over wrought iron
      ledge = edge;
      let off = swag(p, top, seed);
      if (abs(off) < 0.09) {
        let near = visible(0.045, fp.x);
        let green = band(off, -0.065, 0.065, fp.y);
        s.color = mix(s.color, vec3f(0.018, 0.082, 0.033) * (0.3 + 1.4 * mix(0.5, noise(p * 47.0), near)), green);
        s.metal *= 1.0 - green;
        let r = length(vec2f((fract(p.x / 0.15) - 0.5) * 0.15, off));
        let lit = mix(0.12, band(r, -0.02, 0.016, max(fp.x, fp.y)), visible(0.15, fp.x));
        s.glow = vec3f(3.4, 1.75, 0.54) * lit * green * (0.22 + 0.78 * F.sun_color.w);
      }
    }
    case 1: {
      let h = hash(vec2f(seed * 977.0, 5.0));
      let brick = select(select(vec3f(0.54, 0.36, 0.31), vec3f(0.64, 0.40, 0.34), h > 0.74),
        vec3f(0.70, 0.59, 0.48), h < 0.45);
      let joint = city_joints(p, fp, vec2f(0.21, 0.076), 0.009);
      let cap = band(p.y, 1.07, 100.0, fp.y);
      s.color = mix(mix(srgb(brick) * (1.0 + 0.23 * joint.y), srgb(vec3f(0.64, 0.61, 0.56)),
        0.82 * joint.x), srgb(vec3f(0.77, 0.75, 0.70)), cap);
      s.rough = 0.83;
    }
    case 2: {
      let leaf = 0.7 * noise(p * vec2f(4, 5) + seed * 97.0) + 0.3 * noise(p * 18.0);
      s.color = srgb(mix(vec3f(0.19, 0.25, 0.13), vec3f(0.36, 0.43, 0.24), leaf));
      s.rough = 0.87;
      s.kind = K_LEAF;
      exposure = 0.78 + 0.22 * leaf;
    }
    case 3: {
      let paint = array(vec3f(0.23, 0.37, 0.29), vec3f(0.55, 0.17, 0.15),
        vec3f(0.40, 0.28, 0.21), vec3f(0.22, 0.30, 0.45));
      let stripe = stripes(p.x / 0.36, 0.5, fp.x / 0.36);
      let ribs = stripes(p.y / 0.07, 0.3, fp.y / 0.07) * visible(0.07, fp.y);
      s.color = mix(srgb(vec3f(0.84, 0.83, 0.78)), srgb(paint[clamp(variant, 0, 3)]), max(stripe, step(p.y, 0.0)));
      s.color *= 1.0 - 0.16 * ribs * step(0.0, p.y);
      s.rough = 0.37;
      s.metal = 0.10;
      exposure = mix(0.32, 0.84, smoothstep(0.1, 0.9, p.y));
    }
    default: {}
  }
  return city_snow(s, v, exposure, ledge);
}
