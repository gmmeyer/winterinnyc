// Four soft, staggered wisps per exhalation, premultiplied like snowfall.
struct Breath { mouth: vec4f, forward: vec4f }
@group(1) @binding(0) var<storage, read> breathing: array<Breath>;
struct Puff { @builtin(position) at:vec4f, @location(0) uv:vec2f, @location(1) tint:vec4f }
@vertex fn vs(@builtin(vertex_index) i:u32, @builtin(instance_index) k:u32) -> Puff {
  let b = breathing[k/4u];
  let j = f32(k%4u);
  let t = fract(F.cam.w*(.28+.062*b.forward.w)+b.mouth.w-.038*j)*3.0;
  let spread = t * (.12+.012*j);
  let wind = vec3f(F.weather.z,.9,F.weather.w);
  let p = b.mouth.xyz - F.cam.xyz - F.cam_frac.xyz + b.forward.xyz*(.075+.27*t)
        + wind*.14*t*t + vec3f(sin(j*4.0),cos(j*5.0),sin(j))*.045*t;
  let q = vec2f(f32(i&1u),f32(i>>1u))*2.0-1.0;
  let mid = F.view_proj*vec4f(p,1);
  let light = ambient_from(vec3f(0,1,0))*.76 + F.sun_color.rgb*.16;
  let alpha = smoothstep(.0,.14,t)*smoothstep(.96,.17,t)*smoothstep(8.0,4.0,length(p));
  return Puff(mid+vec4f(q*(.027+spread)/F.lens.yz,0,0),q,vec4f(light,.066*alpha));
}
@fragment fn fs(v:Puff) -> @location(0) vec4f {
  let a = smoothstep(1.0,.0,dot(v.uv,v.uv))*v.tint.a;
  return vec4f(v.tint.rgb*a,a);
}
