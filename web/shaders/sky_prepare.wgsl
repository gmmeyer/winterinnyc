// Fills the mirrored panorama (octahedral: y up) and the light from six directions.
@group(1) @binding(0) var pano: texture_storage_2d<rgba16float, write>;
@group(1) @binding(1) var<storage, read_write> ambient: array<vec4f, 6>;  // +x -x +y -y +z -z
@group(1) @binding(2) var source: texture_2d<f32>;
fn ground_light() -> vec3f {  // snow and streets, lit from above, for what faces down
  return ambient[2].rgb * mix(0.22, 0.42, F.weather.x) + F.sun_color.rgb * max(F.sun.y, 0.0) * 0.10;
}
@compute @workgroup_size(8, 8) fn panorama(@builtin(global_invocation_id) id: vec3u) {
  let size = vec2f(textureDimensions(pano));
  let dir = oct_unpack((vec2f(id.xy) + 0.5) / size * 2.0 - 1.0);
  var c = sky_light(normalize(vec3f(dir.x, max(dir.y, 0.0), dir.z)));
  if (dir.y < 0.0) { c = mix(c, ground_light(), smoothstep(0.0, 0.12, -dir.y)); }
  textureStore(pano, id.xy, vec4f(c, 1));
}
@compute @workgroup_size(8, 8) fn blur(@builtin(global_invocation_id) id: vec3u) {
  let size = vec2f(textureDimensions(pano));
  let uv = (vec2f(id.xy) + 0.5) / size; let step = 0.5 / size;
  var c = vec3f(0);
  for (var j = -1; j <= 2; j++) { for (var i = -1; i <= 2; i++) {
    c += textureSampleLevel(source, smooth_clamp, uv + (vec2f(f32(i), f32(j)) - 0.5) * step * 1.4, 0.0).rgb;
  } }
  textureStore(pano, id.xy, vec4f(c / 16.0, 1));
}
@compute @workgroup_size(1) fn gather() {
  var sums = array<vec4f, 6>();
  for (var i = 0; i < 256; i++) {
    let y = 1.0 - (f32(i) + 0.5) / 128.0; let a = f32(i) * 2.399963;
    let r = sqrt(1.0 - y * y); let d = vec3f(cos(a) * r, y, sin(a) * r);
    let l = textureSampleLevel(source, smooth_clamp, oct_pack(d) * 0.5 + 0.5, 0.0).rgb;
    let w = array<f32, 6>(d.x, -d.x, d.y, -d.y, d.z, -d.z);
    for (var k = 0; k < 6; k++) { sums[k] += vec4f(l, 1) * max(w[k], 0.0); }
  }
  for (var k = 0; k < 6; k++) { ambient[k] = vec4f(sums[k].rgb / sums[k].w, 1); }
}
