// Exposure, film curve (AgX, Troy Sobotka), a little sharpening and grain.
@group(1) @binding(0) var picture: texture_2d<f32>;
@group(1) @binding(1) var bloom: texture_2d<f32>;
@group(1) @binding(2) var average: texture_2d<f32>;
fn agx(c0: vec3f) -> vec3f {
  let m = mat3x3f(0.842479062253094, 0.0423282422610123, 0.0423756549057051, 0.0784335999999992, 0.878468636469772, 0.0784336, 0.0792237451477643, 0.0791661274605434, 0.879142973793104);
  var c = clamp(log2(max(m * c0, vec3f(1e-10))), vec3f(-12.47393), vec3f(4.026069));
  c = (c + 12.47393) / 16.5;
  let x2 = c * c; let x4 = x2 * x2;
  return 15.5 * x4 * x2 - 40.14 * x4 * c + 31.96 * x4 - 6.868 * x2 * c + 0.4298 * x2 + 0.1191 * c - 0.00232;
}
fn agx_out(c: vec3f) -> vec3f {
  let m = mat3x3f(1.19687900512017, -0.0528968517574562, -0.0529716355144438, -0.0980208811401368, 1.15190312990417, -0.0980434501171241, -0.0990297440797205, -0.0989611768448433, 1.15107367264116);
  return m * c;
}
fn graded(c0: vec3f) -> vec3f {
  var c = agx(c0);
  let l = luma(c);
  c = max(l + (c - l) * 1.18, vec3f(0));       // a touch more color
  c = pow(c, vec3f(1.22));                       // and contrast
  return sat3(agx_out(c));
}
fn sat3(c: vec3f) -> vec3f { return clamp(c, vec3f(0), vec3f(1)); }
@fragment fn fs(i: Screen) -> @location(0) vec4f {
  let t = 1.0 / vec2f(textureDimensions(picture));
  // The eye settles to the scene's brightness, within a stop or so of what the hour calls for.
  let seen = max(luma(textureSampleLevel(average, smooth_clamp, vec2f(0.5), 0.0).rgb), 1e-4);
  let exposure = F.lens.w * clamp(pow(mix(mix(0.38, 0.72, F.air.z), 0.16, F.sun_color.w) / (seen * F.lens.w), 0.5), 0.5, 2.2);
  let mid = textureSampleLevel(picture, smooth_clamp, i.uv, 0.0).rgb;
  let around = (textureSampleLevel(picture, smooth_clamp, i.uv + vec2f(t.x, 0), 0.0).rgb + textureSampleLevel(picture, smooth_clamp, i.uv - vec2f(t.x, 0), 0.0).rgb
    + textureSampleLevel(picture, smooth_clamp, i.uv + vec2f(0, t.y), 0.0).rgb + textureSampleLevel(picture, smooth_clamp, i.uv - vec2f(0, t.y), 0.0).rgb) * 0.25;
  let sharp = clamp(mid + (mid - around) * 0.45, min(mid, around) * 0.8, max(mid, around) * 1.25);
  var c = mix(sharp, textureSampleLevel(bloom, smooth_clamp, i.uv, 0.0).rgb * 0.35, mix(0.05, 0.10, F.sun_color.w));
  let edge = i.uv - 0.5; c *= 1.0 - dot(edge, edge) * 0.35;
  // White balance: a camera's for daylight, warmer lamps left warm.
  c *= mix(vec3f(0.945, 1.01, 1.09), vec3f(0.935, 1.01, 1.06), F.sun_color.w);
  c = graded(c * exposure);
  return vec4f(c + (dither(i.at.xy) - 0.5) / 160.0, 1);
}
