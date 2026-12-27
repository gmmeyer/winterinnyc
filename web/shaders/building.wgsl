// A wall is measured along its face and up from grade (the foot is buried a meter).
// facades.py: code.x = type + 64 * flags, code.y = floor decimeters + seed + 64 * sky.
// Keep these integers flat. V.wall carries the decoded, interpolated part of the sky.
const HOUSE = 0u; const ROW = 1u; const WALKUP = 2u; const PREWAR = 3u; const SLAB = 4u;
const CONDO = 5u; const OFFICE = 6u; const MIDCENTURY = 7u; const TOWER = 8u; const LOFT = 9u;
const STORE = 10u; const INDUSTRIAL = 11u; const CIVIC = 12u; const HOTEL = 13u; const UTILITY = 14u;
const ROOF = 1u; const FRONT = 2u; const RETAIL = 4u; const ESCAPE = 8u; const CORNICE = 16u;
const HISTORIC = 32u; const PARAPET = 64u; const INSIDE = 128u; const SIGNS = 256u;
const STOOP = 4096u; const FRONT_PART = 8192u;
const SASH = 0; const ARCH = 1; const RIBBON = 2; const CURTAIN = 3; const FACTORY = 4;
const UP = vec3f(0,1,0);
const IRON = vec3f(0.032,0.034,0.035);
const ICE = vec3f(0.79,0.83,0.88);

// The shops the signs round the player name, by square of street (props_shops.blood): where the middle of the front is
// (x, z), its width + 64 (what it sells + 1) + 1024 if it has an awning, and which way it faces.
@group(1) @binding(1) var<storage, read> shops: array<vec4f>;
struct Face {
  p: vec2f, dx: vec2f, dy: vec2f, fp: vec2f, px: f32,
  n: vec3f, t: vec3f, eye: vec2f, sun: vec2f, // tangent offsets per meter out from the wall
  h: f32, seed: f32, detail: f32, fine: f32, frontage: vec2f,
}
struct Style {
  wall: vec3f, trim: vec3f, frame: vec3f, layer: i32, system: i32,
  bay: f32, width: f32, sill: f32, height: f32, side: f32, ac: f32, base: f32,
}
fn build_style(k: u32, flags: u32, seed: f32, h: f32) -> Style {
  let r = hash(vec2f(seed,1.0)*83.0);
  let a = hash(vec2f(seed,2.0)*83.0);
  let b = hash(vec2f(seed,3.0)*83.0);
  var mat = (flags >> 9u) & 7u;
  let cast_iron = k == LOFT && mat == 0u && r < 0.78;
  if (mat == 0u) {
    mat = select(2u,3u,r > 0.55);
    if (k == ROW && r < 0.45) { mat = 1u; }
    if (k == HOUSE && r < 0.68) { mat = 7u; }
    if ((k == SLAB || k == STORE) && r < 0.35) { mat = 6u; }
    if (k == OFFICE || k == HOTEL || k == MIDCENTURY || k == CIVIC || cast_iron || k >= 16u) { mat = 4u; }
    if (k == INDUSTRIAL && r < 0.4) { mat = 8u; }
  }
  if ((flags & HISTORIC) != 0u && (k == PREWAR || k == OFFICE || k == CIVIC || k == HOTEL)) { mat = 4u; }
  // Weathered sandstone, terra cotta, pressed and common brick. Palette in linear light.
  var layer = M_RED_BRICK;
  var wall = vec3f(0.325,0.145,0.102);
  switch mat {
    case 1u: { wall = vec3f(0.212,0.142,0.110); layer = M_STONE; }
    case 2u: { layer = select(M_RED_BRICK,M_FACTORY_BRICK,a < 0.42); }
    case 3u: { wall = vec3f(0.468,0.351,0.219); layer = M_WORN_BRICK; }
    case 4u: { wall = vec3f(0.494,0.433,0.347); layer = M_STONE; }
    case 5u: { wall = vec3f(0.196,0.114,0.088); layer = M_FACTORY_BRICK; }
    case 6u: { wall = vec3f(0.565,0.531,0.463); layer = M_PAINTED_BRICK; }
    case 7u: { wall = vec3f(0.538,0.547,0.51); layer = M_CONCRETE; }
    case 8u: { wall = vec3f(0.291,0.276,0.242); layer = M_CONCRETE; }
    default: {}
  }
  if (cast_iron) { wall = mix(vec3f(0.264,0.321,0.299),vec3f(0.68,0.62,0.51),a); layer = M_CONCRETE; }
  wall *= (0.73 + 0.51*b) * mix(vec3f(1.06,1,0.93),vec3f(0.93,1,1.11),a);
  let trim = select(vec3f(0.44,0.374,0.30)*(0.77+0.38*r),wall*1.09,layer == M_STONE || cast_iron);
  var f = Style(wall,trim,select(IRON,vec3f(0.46,0.429,0.369),a < 0.28),layer,SASH,
                2.1,0.96,0.265,0.47,0.13,0.22,0.0);
  switch k {
    case HOUSE: { f.bay = 3.0; f.side = 0.6; f.frame = vec3f(0.61); }
    case ROW: { f.bay = 1.93; f.sill = 0.22; f.height = 0.56; f.side = 0.04; f.ac = 0.09; }
    case PREWAR: { f.bay = 2.27; f.width = 1.06; f.side = 0.42; f.base = select(1.0,2.0,r > 0.4); }
    case SLAB: {
      f.bay = 3.0; f.width = 2.06; f.side = 0.8; f.height = 0.44;
      if (r < 0.22) { f.system = RIBBON; }
    }
    case CONDO: {
      f.bay = 3.0; f.width = 2.45; f.height = 0.72; f.sill = 0.11; f.side = 0.94;
      if (r < 0.7) { f.system = CURTAIN; }
    }
    case OFFICE: { f.bay = 1.85; f.width = 1.13; f.side = 0.67; f.height = 0.53; f.sill = 0.23; f.base = 3.0; }
    case MIDCENTURY: { f.system = select(CURTAIN,RIBBON,r > 0.8); f.bay = 1.55; f.side = 0.92; }
    case TOWER: { f.system = CURTAIN; }
    case LOFT: {
      f.bay = 2.65; f.width = select(1.6,1.89,cast_iron); f.sill = 0.16; f.height = 0.68; f.side = 0.18;
      f.frame = select(IRON,trim*0.66,a < 0.24);
      if (cast_iron && b > 0.26) { f.system = ARCH; }
    }
    case STORE: { f.bay = 3.0; f.width = 1.36; f.side = 0.0; }
    case INDUSTRIAL: { f.system = FACTORY; f.bay = 4.0; f.width = 2.93; f.side = 0.3; }
    case CIVIC: { f.bay = 2.88; f.width = 1.53; f.height = 0.56; f.sill = 0.21; f.base = 1.0; f.side = 0.55; }
    case HOTEL: {
      f.width = 1.25; f.side = 0.78; f.base = 2.0;
      if (r < 0.37 && (flags & HISTORIC) == 0u) { f.system = CURTAIN; }
    }
    case UTILITY: { f.bay = 4.0; f.height = 0.35; f.side = 0.16; }
    default: {}
  }
  if (k > SLAB) { f.ac = 0.0; }
  if (f.system == RIBBON) { f.width = f.bay; }
  if (f.system == CURTAIN) {
    f.bay = select(1.52,1.82,k == HOTEL); f.width = f.bay;
    f.sill = select(select(0.69,1.18,k == MIDCENTURY),0.4,k == CONDO) / h;
    f.height = 1.0 - f.sill; f.side = 1.0; f.base = 0.0;
    f.wall = mix(vec3f(0.029,0.043,0.054),vec3f(0.11,0.147,0.156),b);
    if (k == CONDO) { f.wall = vec3f(0.38,0.395,0.405); }
    f.frame = select(vec3f(0.041,0.046,0.05),vec3f(0.31,0.33,0.345),a < 0.53);
  }
  f.sill *= h; f.height *= h; f.base *= h;
  return f;
}

// Recover top distance on a two-height triangle. If Y is the vertex height minus
// the interpolated height, E[Y²] = (top-h)(h-base), E[Y³]/E[Y²] = top+base-2h.
fn below_top(v: V) -> f32 {
  let h = v.uv.y + 1.0;
  let variance = max(v.wall.z - h*h,0.00001);
  let half_sum = 0.5 * (v.wall.w - h*v.wall.z) / variance - h;
  return half_sum + sqrt(half_sum*half_sum + variance);
}
fn rect(p: vec2f, half_size: vec2f, fp: vec2f) -> f32 {
  return band(p.x,-half_size.x,half_size.x,fp.x)*band(p.y,-half_size.y,half_size.y,fp.y);
}
fn coat(s: Surface, layer: Surface, w: f32) -> Surface {
  return Surface(mix(s.color,layer.color,w),mix(s.normal,layer.normal,w),mix(s.rough,layer.rough,w),
    mix(s.metal,layer.metal,w),mix(s.glow,layer.glow,w),s.open,select(s.kind,layer.kind,w>0.5));
}
fn ledge(s: Surface, d: Face, coverage: f32) -> Surface {
  return coat(s,Surface(ICE,normalize(d.n*0.57+UP),0.84,0.0,vec3f(0),s.open,K_SNOW),coverage*sat(F.weather.x*1.25));
}
fn stonework(d: Face, f: Style, layer: i32, tint: vec3f) -> Surface {
  var s = plain(tint,d.n,0.85);
  // The scans contain 20, 14, 16 and 22 courses. Set the course to about
  // 70 mm including mortar, even on the reclaimed brick with broad joints.
  var scale = 1.0;
  if (layer == M_WORN_BRICK) { scale = 3.0; }
  if (layer == M_FACTORY_BRICK) { scale = 1.31; }
  if (layer == M_PAINTED_BRICK) { scale = 1.16; }
  let sample = scan_grad(layer,d.p*scale+d.seed*17.3,d.dx*scale,d.dy*scale);
  let relief = d.detail * select(0.68,0.46,layer == M_CONCRETE);
  let stain = mix(sample.tint,vec3f(luma(sample.tint)),select(0.44,0.82,layer == M_WORN_BRICK));
  let strength = select(relief,0.38*d.detail,layer == M_WORN_BRICK);
  s.color *= mix(vec3f(1),stain*(0.45+0.55*sample.ao),strength);
  s.normal = normalize(d.n + (d.t*sample.slope.x + UP*sample.slope.y)*relief);
  s.rough = mix(0.85,sample.rough,relief);
  if (layer == M_STONE) {
    let courses = select(0.54,0.38,f.base > d.p.y);
    let row = d.p.y/courses;
    let joint = centered_stripes(row,0.019/courses,d.fp.y/courses);
    let ends = centered_stripes(d.p.x/1.26 + 0.5*modulo(floor(row),2.0),0.011,d.fp.x/1.26);
    s.color *= 1.0 - (0.43*joint + 0.27*ends)*d.detail;
    s.normal += UP*0.35*band(fract(row),0.02,0.049,d.fp.y/courses)*d.detail;
  }
  let runoff = noise(d.p*vec2f(1.73,0.14)+d.seed*23.0);
  let patina = noise(d.p*vec2f(0.26,0.19)+d.seed*11.0);
  s.color *= 1.0+d.detail*(0.22*(patina-0.5)-0.24*max(0.0,runoff-0.47));
  if (d.p.y < 0.8) {
    let wet = 1.0-smoothstep(0.05,0.51,d.p.y-0.18*runoff);
    s.color *= 1.0-0.34*wet; s.rough -= 0.15*wet;
    let tide = band(d.p.y-0.13*runoff-0.085*sample.height,0.035,0.13,d.fp.y);
    s.color += vec3f(0.17,0.16,0.14)*tide*F.weather.x*sample.tint*d.detail;
  }
  return s;
}

// The night runs continuously from 6 to 30. Keep decisions deterministic for a flat
// or an office suite, with neighboring suites sharing the floor's lighting schedule.
fn occupied(k: u32, office: bool) -> f32 {
  let hour = F.sky_sun.w;
  let h = select(hour,hour+24.0,hour < 6.0);
  let home = 0.045 + 0.18*smoothstep(6.0,7.0,h)*(1.0-smoothstep(8.0,9.5,h))
                   + 0.39*smoothstep(16.5,20.0,h)*(1.0-smoothstep(23.0,26.5,h));
  let work = 0.021 + smoothstep(6.5,8.5,h)*(0.45*(1.0-smoothstep(16.7,19.5,h))
                                             +0.17*(1.0-smoothstep(18.75,23.5,h)));
  if (office) { return work; }
  if (k == LOFT) { return mix(home,work,0.4); }
  if (k == HOTEL) { return 0.12+0.75*home; }
  if (k == CIVIC) { return 0.12+0.3*smoothstep(6.5,8.0,h)*(1.0-smoothstep(18.0,21.0,h)); }
  if (k == INDUSTRIAL || k == UTILITY) { return 0.07; }
  return home;
}
fn illumination(k: u32, cell: vec2f, seed: f32, resolve: vec2f) -> vec3f {
  let office = k >= OFFICE && k <= TOWER;
  let share = sat(occupied(k,office)*(0.57+0.86*hash(vec2f(seed*279.0,3))));
  let row = hash(vec2f(cell.y,seed*293.0+11.0));
  let odds = sat(share * select(0.7+0.6*row,select(0.36+row*0.32,1.46+row,row<0.39),office));
  let suite = vec2f(floor((cell.x+floor(row*2.0))/select(2.0,2.0+floor(2.0*row),office)),cell.y)+seed*91.3;
  let on = smoothstep(hash(suite)-0.008,hash(suite)+0.008,odds);
  let c = hash(suite+19.7);
  var lamp = mix(vec3f(1,0.455,0.176),vec3f(1,0.793,0.535),c);
  if (office) {
    // A tenant shares a lamp temperature but meeting rooms and hallways
    // run at different levels. Leave a few desks dark inside bright suites.
    let task = hash(cell+seed*63.1+81.3);
    let temp = smoothstep(0.13,0.86,c*0.68+row*0.32);
    lamp = mix(vec3f(0.47,0.73,1.0),vec3f(1.0,0.56,0.255),temp);
    lamp *= (0.31+0.52*task)*smoothstep(0.035,0.18,task);
  }
  else if (c > 0.934) { lamp = vec3f(0.38,0.61,0.89); }
  let mean = select(vec3f(1,0.63,0.36),vec3f(0.412,0.377,0.32),office);
  let expected = mix(share,odds,resolve.y);
  return mix(mean*expected*0.67,lamp*on*(0.48+0.89*hash(cell+seed*57.0+71.7)),max(min(resolve.x,resolve.y),F.room.w));
}

// The near display sits just inside the window. Coordinates in metres, with
// the floor at zero. Separate it from the rear wall so the aisles move past.
fn shop_case(shop: u32, p: vec2f, a: vec2f, id: f32, background: vec3f) -> vec3f {
  let x = p.x;
  let y = p.y;
  var c = background;
  switch shop {
    case LAUNDRY: {
      // Stacked front-loaders. Dark rubber seals, a chrome ring, clothes
      // pooled behind the convex glass and a strip of controls at the top.
      let q = fract(p/vec2f(0.83,0.98))-0.5;
      let unit = q*vec2f(0.83,0.98);
      let v = unit+vec2f(0,0.04);
      let r = length(v);
      let body = rect(unit,vec2f(0.404,0.48),a);
      let shine = 0.57+0.32*sin(5.0*atan2(v.x,v.y)+1.1);
      var steel = vec3f(0.75,0.81,0.87)*(0.77+0.27*q.y)*body;
      steel *= 1.0-0.88*band(r,0.0,0.319,a.x);
      steel += vec3f(shine)*band(r,0.249,0.305,a.x);
      let heap = smoothstep(-0.03,0.01,0.12*noise(p*9.0)-v.y-0.145);
      let wash = vec3f(0.043,0.078,0.12)+vec3f(0.23,0.28,0.28)*heap;
      steel = mix(steel,wash+vec3f(0.21)*smoothstep(0.08,0.21,v.y-v.x*0.46),band(r,0.0,0.217,a.x));
      steel *= 1.0-0.87*rect(unit-vec2f(0,0.36),vec2f(0.34,0.069),a);
      steel += vec3f(0.12,1.7,1)*rect(unit-vec2f(0.186,0.36),vec2f(0.054,0.017),a);
      c = mix(c,steel,band(y,0.0,1.96,a.y));
    }
    case CLOTHES, CLEANERS: {
      // A rail of pressed shirts, or a dressed mannequin with tapered limbs,
      // a warmer side facing the spot and dark folds across the waist.
      let rack = shop==CLEANERS;
      let pitch = select(1.11,0.313,rack);
      let tag = hash(vec2f(floor(x/pitch),id));
      let u = (fract(x/pitch)-0.5)*pitch+0.043*(y-1.5);
      let l = abs(u);
      let jacket = select(0.156,0.143,rack)+0.044*smoothstep(1.17,1.48,y)-0.53*max(y-1.5,0.0);
      let coat = band(l,-0.1,jacket,a.x)*band(y,0.61+tag*0.32,1.646,a.y);
      let sleeve = band(l,0.176+0.075*(1.54-y),0.247+0.074*(1.54-y),a.x)*band(y,0.914,1.54,a.y);
      var cloth = mix(vec3f(0.051,0.092,0.16),vec3f(0.68,0.16,0.076),tag);
      if (tag>0.64) { cloth = vec3f(0.93,0.81,0.64); }
      cloth *= (0.71+0.23*sin(31.0*u+6.0*y)+0.11*cos(85.0*u))*(0.83+0.5*u);
      cloth *= 1.0-0.67*band(l,-0.01,0.011,a.x);
      if (rack) {
        let rod = band(y,1.87,1.909,a.y);
        let hook = max(band(l,-0.1,0.009,a.x)*band(y,1.696,1.877,a.y),band(y+0.67*l,1.69,1.716,a.y));
        c = mix(c,vec3f(0.14),max(rod,hook));
        cloth += vec3f(0.36)*band(u,-0.107,-0.09,a.x);
      } else {
        let leg = band(abs(l-0.088),-0.01,0.042+0.036*y,a.x)*band(y,0.05,1.0,a.y);
        let head = band(length(vec2f(u*1.29,y-1.773)),0.0,0.131,a.y);
        let neck = band(l,-0.01,0.06,a.x)*band(y,1.535,1.736,a.y);
        let bust = vec3f(0.99,0.85,0.69)*(0.86-4.1*l+1.6*u);
        c = mix(c,vec3f(0.05,0.057,0.08),leg);
        c = mix(c,bust,max(head,neck));
        cloth = mix(cloth,vec3f(0.09),band(y-1.95*l,1.31,1.67,a.y));
      }
      c = mix(c,cloth,max(coat,select(sleeve,0.0,rack)));
    }
    case BANK: {
      let u = modulo(x,1.5)-0.75;
      let box = rect(vec2f(u,y-0.93),vec2f(0.52,0.93),a);
      var atm = vec3f(0.059,0.108,0.16)*(0.7+0.32*y+0.32*u);
      atm += vec3f(0.15,0.34,0.64)*band(y,1.56,1.85,a.y);
      atm += vec3f(0.21,0.65,1.1)*rect(vec2f(u,y-1.287),vec2f(0.24,0.169),a);
      atm += vec3f(0.54,0.68,0.72)*rect(vec2f(u,y-0.96),vec2f(0.33,0.059),a);
      atm *= 1.0-0.88*rect(vec2f(u,y-0.73),vec2f(0.215,0.03),a);
      let screen = vec2f(u,y-1.287);
      let buttons = stripes(screen.y*15.0,0.43,a.y*15.0)*band(abs(u),0.14,0.227,a.x);
      atm += vec3f(0.75)*buttons*band(abs(screen.y),-0.01,0.143,a.y);
      atm += vec3f(0.13,0.84,0.48)*rect(vec2f(u-0.239,y-1.051),vec2f(0.053,0.012),a);
      c = mix(c,atm*(0.59+0.41*smoothstep(0.16,1.17,y)),box);
    }
    case SALON: {
      // Chairs on steel stems before a row of lit mirrors.
      let u = modulo(x+0.37*id,1.47)-0.735;
      let glass = rect(vec2f(u,y-1.62),vec2f(0.36,0.46),a);
      let frame = rect(vec2f(u,y-1.62),vec2f(0.43,0.53),a);
      c = mix(c,vec3f(1.45,1.31,1.13),frame);
      c = mix(c,vec3f(0.29,0.33,0.35)+vec3f(0.2)*smoothstep(-0.2,0.35,y-1.6+0.7*u),glass);
      c = mix(c,vec3f(0.31,0.24,0.18),band(y,0.93,0.985,a.y)*band(abs(u),-0.1,0.6,a.x));
      let v = u-0.04;
      let back = band(abs(v),-0.1,0.25,a.x)*band(y,0.55,1.24,a.y);
      let seat = band(abs(v),-0.1,0.33,a.x)*band(y,0.47,0.62,a.y);
      let stem = band(abs(v),-0.1,0.045,a.x)*band(y,0.05,0.5,a.y);
      let foot = band(abs(v),-0.1,0.27,a.x)*band(y,0.0,0.06,a.y);
      c = mix(c,vec3f(0.6),max(stem,foot));
      c = mix(c,mix(vec3f(0.035),vec3f(0.42,0.035,0.05),step(0.5,id))*(1.0+0.6*sat(1.0-4.0*abs(v+0.1))),max(back,seat));
    }
    case BAKERY, DELI, PHARMACY: {
      let bread = shop==BAKERY;
      let rx = shop==PHARMACY;
      let h = select(1.295,1.94,rx);
      let pitch = select(0.31,0.13,rx);
      let slot = vec2f(x/pitch,y/0.323);
      let item = hash(floor(slot)+id);
      let q = fract(slot);
      let glass = 0.063+0.051*noise(p*5.0);
      var casework = vec3f(glass*0.73,glass*0.81,glass);
      if (bread) {
        let loaf = vec2f(q.x-0.5,(q.y-0.31)*(1.67+0.54*item));
        let r = length(loaf);
        let crust = 0.42+0.62*item+loaf.y-0.76*r;
        let score = stripes(3.0*q.x+q.y,0.15,a.x*10.0);
        casework += vec3f(1.58,0.79,0.32)*(crust+0.21*score)*band(r,-0.1,0.464,a.x/pitch);
      } else {
        let label = band(q.y,0.37,0.49,3.1*a.y);
        let packet = band(q.x,0.046,0.91,a.x/pitch)*band(q.y,0.055,0.61+0.36*item,3.1*a.y);
        var wrap = mix(vec3f(0.97,0.2,0.077),vec3f(0.32,0.66,0.11),item);
        if (rx) { wrap = mix(vec3f(0.19,0.46,0.74),vec3f(0.91,1,0.95),item); }
        casework += packet*mix(wrap,vec3f(0.99),label)*(1.0-0.47*q.x);
      }
      let lamp = stripes(slot.y,0.069,a.y*3.1);
      casework += select(vec3f(2.1,1.46,0.61),vec3f(1.13,1.29,1.43),rx)*lamp;
      casework *= 1.0-0.84*centered_stripes(x/1.46,0.031,a.x/1.46);
      let trim = max(band(y,h,h+0.048,a.y),band(y,0.02,0.325,a.y));
      c = mix(c,vec3f(0.091,0.063,0.038),trim);
      c = mix(c,casework,band(y,0.31,h,a.y));
    }
    default: {
      // A diner booth with stitched vinyl, a laminate table and steel stem.
      let u = modulo(x,1.57)-0.785;
      let seat = band(abs(u),0.57-0.13*sat(1.1-y),1.1,a.x)*band(y,0.0,1.18,a.y);
      let red = vec3f(0.46,0.055,0.037)*(0.95-0.4*stripes(x*14.0,0.12,a.x*14.0));
      c = mix(c,red,seat);
      let table = max(band(y,0.741,0.8,a.y)*band(abs(u),-0.1,0.487,a.x),band(abs(u),-0.1,0.06,a.x)*step(y,0.77));
      c = mix(c,vec3f(0.47,0.43,0.39)+vec3f(0.53)*band(y,0.78,0.8,a.y),table);
      let bottle = band(abs(u-0.18),-0.1,0.044-0.032*smoothstep(0.919,0.962,y),a.x);
      c = mix(c,vec3f(0.77,0.042,0.017),bottle*band(y,0.8,1.02,a.y));
    }
  }
  return c;
}

// The glass is at z=0. Trace to the first wall, ceiling, floor or back of the room.
// Return the transmitted radiance multiplier, including blinds and light fixtures.
fn interior(d: Face, entry: vec2f, room: vec2f, id: f32, office: bool, shop: bool, store: u32) -> vec3f {
  let far = select(4.4,7.2,office || shop);
  let reach = (room*0.5 + sign(d.eye)*entry)/max(abs(d.eye),vec2f(0.0001));
  let depth = max(0.0,min(far,min(reach.x,reach.y)));
  let hit = entry - depth*d.eye;
  let aa = d.fp*(1.0+depth*0.19);
  var value = vec3f(0.73,0.67,0.57)*(0.72+0.48*id);
  if (depth == reach.y) {
    if (d.eye.y < 0.0) {
      let grid = vec2f(hit.x,depth)/vec2f(1.7,2.1);
      let light = rect(fract(grid)-0.5,select(vec2f(0.045),vec2f(0.23,0.085),office),aa/1.8);
      let pool = sat(1.0-1.55*length(fract(grid)-0.5));
      value = vec3f(0.61+0.38*pool*pool+light*5.0);
    } else {
      value = vec3f(0.19,0.155,0.137);
      if (shop) {
        let tile = vec2f(hit.x,depth)*1.91;
        let joint = max(stripes(tile.x,0.025,aa.x*1.91),stripes(tile.y,0.025,aa.y*1.91));
        let check = modulo(floor(tile.x)+floor(tile.y),2.0);
        let tone = select(0.61+0.31*hash(floor(tile)),0.32+1.19*check,store==DINER);
        value *= tone*(1.0-0.54*joint)*(0.63+0.45*smoothstep(0.0,1.5,depth));
      }
    }
  } else {
    let x = select(hit.x+id,depth,depth < far);
    let y = hit.y+room.y*0.5;
    let door = band(x,1.1,2.05,aa.x)*band(y,0.0,2.18,aa.y);
    let picture = rect(vec2f(x-0.06,y-1.63),vec2f(0.49,0.34),aa);
    value *= 0.51+0.49*smoothstep(0.0,0.66,y);
    value *= 1.0-0.68*door-select(0.61*picture,0.0,shop);
    // Pools of light from ceiling spots wash down the wall. Shelving
    // resolves into individual spines with paper labels and a dark foot.
    let spot = fract((x+id)*0.55)-0.5;
    let from_top = max(0.0,room.y-y);
    value *= 0.49 + 0.87*exp(-3.7*spot*spot-from_top*0.61);
    if (shop && !office && (store==DELI || store==PHARMACY || store==BAR)) {
      let unit = vec2f(x*6.5,y*2.75);
      let slot = floor(unit);
      let heights = hash(slot+id*11.0);
      let u = fract(unit);
      let cover = band(u.y,0.12,0.63+0.36*heights,aa.y*2.75)*band(u.x,0.03,0.94,aa.x*6.5);
      let label = band(u.y,0.34,0.5,aa.y*2.75)*cover;
      let stock = mix(vec3f(0.14,0.08,0.047),vec3f(0.93,0.75,0.39),hash(slot+31.5*id));
      let shelf = stripes(y*2.75,0.079,aa.y*2.75);
      let stocked = vec3f(0.095)+stock*cover+vec3f(0.51)*label+vec3f(0.86)*shelf;
      let shelves = band(y,0.36,room.y-0.64,aa.y)*select(1.0,step(1.09,abs(x)),id>0.46);
      value *= mix(vec3f(0.72),mix(vec3f(0.38),stocked,visible(0.21,d.px)),shelves);
    } else if (shop && !office) {
      let tile = max(stripes(x*3.0,0.024,aa.x*3.0),stripes(y*6.0,0.035,aa.y*6.0));
      let low = select(vec3f(0.42,0.195,0.086),vec3f(0.13,0.33,0.42),store>=BANK);
      value *= mix(low,vec3f(1.0-0.33*tile),smoothstep(1.15,1.18,y));
      let frame = vec2f(modulo(x,2.1)-1.05,y-1.85);
      let rim = rect(frame,vec2f(0.49,0.375),aa);
      let food = store==BAKERY || store==DINER;
      let board = rect(frame,vec2f(0.454,0.344),aa);
      let chalk = stripes(frame.y*13.0,0.28,aa.y*13.0)*noise(frame*vec2f(59,31));
      let menu = vec3f(0.047,0.069,0.061)+vec3f(0.67,0.59,0.44)*chalk;
      let print = mix(vec3f(0.024,0.071,0.124),vec3f(0.62,0.38,0.18),smoothstep(-0.06,0.08,frame.y+0.14*sin(frame.x*8.0)));
      value = mix(value,vec3f(0.146,0.106,0.069),rim);
      value = mix(value,select(print,menu,food),board);
      value *= 0.49+0.69*smoothstep(0.0,2.4,y);
    }
  }
  let front = entry-d.eye*select(1.65,0.96,shop);
  let y = front.y+room.y*0.5;
  if (shop && !office) {
    if (store!=BAR && depth>0.96) {
      let near = vec2f(front.x,y);
      let display = shop_case(store,near,d.fp*1.18,id,value);
      let width = room.x*0.5;
      let door = select(-min(1.68,width-0.82),0.0,width<1.54);
      let aisle = band(front.x,door-0.63,door+0.63,d.fp.x);
      value = mix(display,value,aisle);
    }
    if (store==LAUNDRY || store==PHARMACY || store==CLEANERS || store==BANK || store==SALON) { return value; }
    // Counter, lit lip, bottles and pendants at a separate depth from the back wall.
    let line = front.x+id*2.8;
    if (store==BAR) {
      let display = band(line,-1.13,3.7,aa.x)*step(0.96,depth);
      let wood = vec3f(0.113,0.068,0.038)*(0.81+0.26*stripes(line*7.5,0.13,aa.x*7.5));
      value = mix(value,wood,display*band(y,0.0,0.887,aa.y));
      value += vec3f(0.82,0.62,0.41)*display*band(y,0.85,0.89,aa.y);
      let item = hash(vec2f(floor(line*5.0),id*37.0));
      let u = abs(fract(line*5.0)-0.5);
      let width = mix(0.29,0.084,smoothstep(1.09,1.14,y));
      let bottle = band(u,-1.0,width,aa.x*5.0)*band(y,0.89,1.17+0.15*item,aa.y)*step(0.39,item);
      value = mix(value,vec3f(0.025,0.041,0.031)+vec3f(0.29)*u,display*bottle);
    }
    let lamp = vec2f((fract(line*0.64)-0.5)/0.64,front.y-room.y*0.21);
    let shade = band(abs(lamp.x),-1.0,0.15-lamp.y*0.61,aa.x)*band(lamp.y,0.0,0.171,aa.y);
    let cord = band(lamp.x,-0.008,0.008,aa.x)*step(0.12,lamp.y);
    value *= 1.0-0.91*max(shade,cord);
    value += vec3f(4.2,3.1,1.7)*rect(lamp+vec2f(0,0.014),vec2f(0.131,0.021),aa);
    value += vec3f(0.34,0.24,0.15)*exp(-6.0*length(lamp));
    return value;
  }
  let block = band(y,0.0,0.88+0.48*id,aa.y)*band(front.x,-1.55,0.56,aa.x)*step(1.65,depth);
  return mix(value,vec3f(0.14,0.115,0.1),block);
}
fn glazing(d: Face, k: u32, cell: vec2f, pane: vec2f, size: vec2f, radiance: vec3f,
           curtain: bool, shop: bool, sunlit: f32, store: u32) -> Surface {
  let id = hash(cell+d.seed*57.0);
  var blind = hash(cell+d.seed*67.0+42.0);
  if (!shop) { blind = max(blind,holiday_open(k,cell,d.seed)); }  // holiday_homes.wgsl
  let office = k >= OFFICE && k <= TOWER;
  let local = pane/size;
  var room = vec3f(select(0.47,0.28,shop));
  var shade = 0.0;
  if (d.detail > 0.0) {
    let mapped_detail = select(d.fine,max(d.fine,visible(0.067,d.px)),shop);
    if (mapped_detail > 0.0) {
      let span = select(3.85,2.0*size.x,curtain);
      let offset = select(0.0,(modulo(cell.x,2.0)-0.5)*size.x,curtain);
      let at = pane+vec2f(offset,0);
      let space = vec2f(max(span,size.x+0.12),max(d.h-0.11,size.y+0.03));
      let mapped = interior(d,at,select(space,size,shop),id,office,shop,store);
      room = mix(room,mapped,mapped_detail);
    } else if (shop && F.quality.x < 0.5) {
      // Two planes on phones. Keep the display moving against the back wall
      // without intersecting the full room or resolving individual products.
      let back = pane-d.eye*2.3;
      let shelf = stripes(back.y*2.2,0.13,d.fp.y*2.2);
      let column = stripes(back.x*0.67,0.076,d.fp.x*0.67);
      let front = pane-d.eye*0.84;
      let counter = band(front.x,-1.61,2.48,d.fp.x)*band(front.y,-3.0,-0.39,d.fp.y);
      let pool = sat(1.0-abs(fract(back.x*0.51)-0.5)*1.92);
      let display = vec3f(0.21+0.29*pool+0.17*shelf)*(1.0-0.72*column-0.26*counter);
      room = mix(room,display,d.detail);
    }
    if (!shop) {
      let blind_y = local.y+0.5+0.055*d.eye.y/size.y;
      let amount = select(0.5,0.75,k == HOTEL);
      if (blind < amount) {
        shade = smoothstep(0.97-id*0.78-d.fp.y/size.y,0.97-id*0.78+d.fp.y/size.y,blind_y);
        let slat = stripes(blind_y*size.y/0.047,0.22,d.fp.y/0.047);
        room = mix(room,vec3f(0.7,0.62,0.48)*(0.94-0.42*slat),shade*d.detail);
      } else if (!office && blind < 0.89) {
        shade = smoothstep(0.25*id+0.08,0.25*id+0.17,abs(local.x-0.04*d.eye.x/size.x));
        let fold = sin((pane.x-0.04*d.eye.x)*43.0)*visible(0.14,d.px);
        room = mix(room,vec3f(0.61,0.48,0.35)*(1.0+0.36*fold),shade*d.detail);
      }
    }
  }
  if (office && !shop) {
    // At street level the ceiling occupies much of the glass. Continue to
    // resolve its light strips beyond the range of full room intersection.
    let uv = local+0.5;
    let ceil_depth = (1.0-uv.y)*size.y/max(0.08,-d.eye.y);
    let ceiling = smoothstep(0.0,0.48,-d.eye.y)*(1.0-smoothstep(3.0,6.5,ceil_depth));
    let pitch = vec2f((pane.x-ceil_depth*d.eye.x)/size.x,ceil_depth/2.45);
    let fp = d.fp/max(0.3,-d.eye.y);
    let fixture = rect(fract(pitch+vec2f(0.5,0))-0.5,vec2f(0.31,0.055),fp);
    let strip = ceiling*(0.12+1.63*fixture)*(1.0-d.fine);
    let falloff = mix(1.0,0.35+0.88*smoothstep(0.08,0.84,uv.y),visible(size.y,d.px));
    let jamb = 1.0-0.45*smoothstep(0.39,0.5,abs(local.x))*d.detail;
    room = room*falloff*jamb+vec3f(strip*(1.0-shade)*d.detail);
  }
  let tint = mix(vec3f(0.024,0.039,0.045),vec3f(0.036,0.046,0.064),d.seed);
  let glass = tint*(0.67+0.86*room) + room*(shade*d.detail*0.165);
  // Daylight reaching light colored blinds is strongest next to the glass.
  let transmitted = 1.0-0.42*shade*d.detail;
  // Bowing between gaskets distorts reflections most near the perimeter.
  let wave = local*(0.016-0.063*local*local);
  let tilt = (vec2f(id,blind)-0.5)*select(0.011,0.023,curtain)+wave;
  let n = normalize(d.n+(d.t*tilt.x+UP*tilt.y)*d.detail);
  var s = plain(glass*(0.41+0.59*sunlit),n,0.053+0.028*id*d.detail);
  s.kind = K_GLASS;
  s.glow = radiance*room*transmitted;
  return s;
}

fn opening(p: vec2f, half_size: vec2f, fp: vec2f, arch: bool) -> f32 {
  var mask = rect(p,half_size,fp);
  if (arch) {
    let radius = length(vec2f(p.x,max(p.y-half_size.y+half_size.x,0.0)));
    mask *= sat(0.5+(half_size.x-radius)/max(fp.x,fp.y));
  }
  return mask;
}
fn direct_sun(d: Face) -> f32 {
  return smoothstep(0.02,0.27,dot(F.sun.xyz,d.n))*(1.0-F.sun_color.w)*(1.0-F.air.z);
}
fn conditioner(d: Face, wall: Surface, xy: vec2f) -> Surface {
  let p = xy + d.eye*0.16 - vec2f(0,0.185);
  let shell = rect(p,vec2f(0.322,0.178),d.fp);
  let vent = rect(p,vec2f(0.275,0.119),d.fp);
  let grille = max(stripes(p.y/0.024,0.29,d.fp.y/0.024),stripes(p.x/0.089,0.12,d.fp.x/0.089));
  var ac = plain(vec3f(0.47,0.455,0.41)*(1.0-vent*(0.94-0.52*grille)),d.n,0.49);
  ac.metal = 0.24;
  var s = wall;
  s.color *= 1.0 - 0.5*direct_sun(d)*rect(xy+d.sun*0.15-vec2f(0,0.17),vec2f(0.35,0.22),d.fp);
  s = coat(s,ac,shell*d.detail);
  return ledge(s,d,band(p.y,0.145,0.19,d.fp.y)*band(p.x,-0.326,0.326,d.fp.x)*d.detail);
}

// One punched opening, steel sash, ribbon or curtain module. The eye and sun
// intersect the same opening, so the reveal changes sides as the viewer passes.
fn window(d: Face, f: Style, wall: Surface, k: u32, cell: vec2f, at: vec2f,
          resolve: vec2f, present: f32) -> Surface {
  let size = vec2f(f.width,f.height);
  let half_size = 0.5*size;
  let p = at-vec2f(0,f.sill+half_size.y);
  let curtain = f.system == CURTAIN;
  let ribbon = curtain || f.system == RIBBON;
  let arch = f.system == ARCH;
  let depth = select(0.186,0.036,ribbon)*d.detail;
  let seen = p - d.eye*depth;
  let hole = opening(p,half_size,d.fp,arch);
  let back = opening(seen,half_size,d.fp,arch);
  let frame = select(0.064,select(0.036,0.054,k == MIDCENTURY),ribbon);
  let inset = half_size-frame;
  var pane = opening(seen,inset,d.fp,arch);
  let top = p.y-half_size.y;
  let bottom = p.y+half_size.y;
  var s = wall;
  if (!ribbon && d.detail > 0.0) {
    let width = half_size.x + select(0.104,0.19,k == ROW || k == LOFT);
    let across = band(p.x,-width,width,d.fp.x);
    let sill = band(bottom,-0.14,0.012,d.fp.y);
    let moulding = select(top,length(vec2f(p.x,max(top+half_size.x,0.0)))-half_size.x,arch);
    let lintel = band(moulding,0.0,0.205,d.fp.y)*step(-half_size.x,top);
    let edge = max(band(bottom,-0.19,-0.14,d.fp.y),band(moulding,0.015,0.052,d.fp.y)*step(-half_size.x,top));
    let surround = select(0.0,band(abs(p.x),half_size.x,width-0.05,d.fp.x)*band(p.y,-half_size.y,half_size.y,d.fp.y),k == ROW || arch);
    let trim = plain(f.trim*(1.0-0.42*edge+0.15*band(top,0.135,0.18,d.fp.y)),d.n,0.78);
    let strength = d.detail*present;
    let shadow = band(p.x+d.sun.x*0.085,-width,width,d.fp.x)*band(bottom+d.sun.y*0.085,-0.155,0.0,d.fp.y);
    s.color *= 1.0-strength*max(0.43*shadow*direct_sun(d),0.35*across*edge);
    s = coat(s,trim,strength*max(across*max(sill,lintel),surround));
    let frost = max(band(bottom,-0.025,0.037,d.fp.y),band(moulding,0.18,0.225,d.fp.y)*step(-0.16,top));
    s = ledge(s,d,strength*across*frost);
  }
  let resolved = min(resolve.x,resolve.y);
  // Filter along each axis independently. At an oblique angle, bays can be
  // subpixel even when the relief between floors is still quite distinct.
  let filtered = mix(size/vec2f(f.bay,d.h),vec2f(band(p.x,-half_size.x,half_size.x,d.fp.x),
                                               band(p.y,-half_size.y,half_size.y,d.fp.y)),resolve);
  let area = mix(filtered.x*filtered.y,hole,resolved)*present;
  if (area > 0.0) {
    let offset = abs(seen)-half_size;
    let reveal_n = select(-sign(seen.y)*UP,-sign(seen.x)*d.t,offset.x>offset.y);
    let sunward = seen + depth*d.sun;
    let sun = mix(0.74,opening(sunward,half_size,d.fp+0.036,arch),direct_sun(d));
    let reveal = plain(f.trim*0.45,normalize(d.n*0.36+reveal_n),0.8);
    var bars = plain(f.frame*(0.39+0.61*sun),d.n,0.47);
    bars.metal = select(0.16,0.64,ribbon);
    var rail = 0.0;
    if (f.system == FACTORY || k == LOFT) {
      let count = select(vec2f(3,3),vec2f(6,4),f.system == FACTORY);
      let q = (seen/size+0.5)*count;
      rail = max(centered_stripes(q.x,0.034*count.x/size.x,d.fp.x*count.x/size.x),
                 centered_stripes(q.y,0.034*count.y/size.y,d.fp.y*count.y/size.y));
    } else if (!ribbon) {
      rail = band(seen.y,0.021,0.084,d.fp.y);
      if (f.width > 1.42) { rail = max(rail,band(seen.x,-0.038,0.038,d.fp.x)); }
    }
    pane *= 1.0-rail;
    let light = illumination(k,cell,d.seed,resolve)*mix(0.047,0.245,F.sun_color.w);
    var glass = glazing(d,k,cell,seen,size,light,curtain,false,sun,0u);
    glass = holiday_home(d,k,cell,seen,inset,glass,resolved);
    let frame_area = (1.0-2.0*frame/size.x)*(1.0-2.0*frame/size.y)*select(0.946,1.0,ribbon);
    let glass_share = mix(frame_area,pane,d.detail);
    var opening_s = coat(bars,glass,glass_share);
    opening_s = coat(opening_s,reveal,(1.0-back)*d.detail);
    s = coat(s,opening_s,area);
  }
  if (f.ac > 0.0 && d.detail*present > 0.0 && hash(cell+d.seed*351.0) < f.ac) {
    s = conditioner(d,s,vec2f(at.x,bottom));
  }
  return s;
}

// December round the doors and in the offices (home windows and shops have their own). Each building's choice is fixed
// by its seed, rounded so that the stoop's railings (fronts.wgsl, the same numbers there) agree with its door.
// By day they're things, by night they light; far off each settles to its mean. Phones keep wreaths, garlands and towers.
const BULB = vec3f(3.4,1.75,0.54);
fn picked(seed: f32, salt: f32) -> f32 { return hash(vec2f(floor(seed*64.0+0.5),salt)); }
fn lamps_up() -> f32 { return 0.22+0.78*F.sun_color.w; }
// A string of small bulbs `gap` apart: u along it, off across it (m).
fn bulbs(d: Face, u: f32, off: f32, gap: f32) -> f32 {
  let r = length(vec2f((fract(u/gap)-0.5)*gap,off));
  let each = band(r,-0.02,0.016,d.px)+0.16*exp(-46.0*r);
  return mix(band(off,-0.03,0.03,d.px)*0.22,each,visible(gap,d.px));
}
fn needles(d: Face, q: vec2f) -> f32 { return mix(0.5,noise(q*47.0),visible(0.045,d.px)); }
fn garland(d: Face, s: Surface, u: f32, off: f32) -> Surface {
  if (abs(off)>0.3) { return s; }
  let leaf = needles(d,vec2f(u,off));
  var out = coat(s,plain(vec3f(0.018,0.082,0.033)*(0.3+1.4*leaf),d.n,0.87),band(off,-0.075-0.035*leaf,0.045+0.045*leaf,d.px));
  out.glow += BULB*bulbs(d,u,off+0.03*sin(u*19.0),0.15)*lamps_up();
  return out;
}
fn wreath(d: Face, s: Surface, w: vec2f) -> Surface {
  if (abs(w.x)>0.34 || w.y< -0.45 || w.y>0.34) { return s; }
  let leaf = needles(d,w);
  let r = length(w);
  var green = plain(vec3f(0.02,0.095,0.036)*(0.3+1.4*leaf),d.n,0.87);
  let berry = step(0.83,hash(floor(w*24.0)))*visible(0.045,d.px);
  green.color = mix(green.color,vec3f(0.55,0.02,0.012),berry);
  var out = coat(s,green,band(r,0.135-0.04*leaf,0.235+0.05*leaf,d.px));
  // The bow at its foot: two loops and two tails.
  let q = vec2f(abs(w.x),w.y+0.19);
  let loops = band(q.y,-0.62*q.x,0.62*q.x,d.fp.y)*band(q.x,0.012,0.13,d.fp.x);
  let tails = band(q.x+q.y*0.42,0.0,0.048,d.fp.x)*band(q.y,-0.21,0.0,d.fp.y);
  let knot = rect(q,vec2f(0.032,0.034),d.fp);
  return coat(out,plain(vec3f(0.52,0.018,0.016),d.n,0.55),max(knot,max(loops,tails)));
}
// A lit fir `high` tall standing at q = (0,0).
fn fir(d: Face, s: Surface, q: vec2f, high: f32, within: f32) -> Surface {
  if (within<=0.0 || abs(q.x)>0.42*high || q.y<0.0 || q.y>high+0.15) { return s; }
  let up = q.y/high;
  let leaf = needles(d,q);
  let tier = mix(0.89,0.7+0.38*fract(-up*4.3),visible(high/4.3,d.fp.y));
  let half_width = 0.36*high*(1.0-up)*tier+0.03*(leaf-0.5);
  let body = band(q.x,-half_width,half_width,d.fp.x)*band(q.y,0.09*high,high,d.fp.y);
  let trunk = band(q.x,-0.04,0.04,d.fp.x)*band(q.y,0.0,0.1*high,d.fp.y);
  let cells = q/0.13;
  let at = fract(cells)-0.5-0.5*vec2f(hash(floor(cells))-0.5,hash(floor(cells)+7.3)-0.5);
  let spot = mix(0.07,band(length(at)*0.13,-0.02,0.022,d.px),visible(0.13,d.px));
  let star = band(length(q-vec2f(0,high+0.03)),-0.1,0.055,d.px);
  var tree = plain(vec3f(0.016,0.07,0.03)*(0.3+1.4*leaf),d.n,0.3);
  tree.glow = (BULB*1.3*spot*body+vec3f(0.02,0.05,0.022)*leaf*body)*lamps_up()+BULB*star*lamps_up();
  tree.color = mix(tree.color,vec3f(0.5,0.36,0.08),max(star,0.5*spot));
  tree.kind = K_GLASS;
  return coat(s,tree,max(max(body,trunk),star)*within);
}
// The front door, p from the middle of its sill. A wreath and a garland round the frame on the houses; at an apartment
// house's wide door, a tree in the hall behind the glass or a wreath on each leaf.
fn holiday_door(d: Face, s: Surface, p: vec2f, lobby: bool, glass: f32) -> Surface {
  var out = s;
  let q = p-d.eye*0.06;
  if (lobby) {
    let choice = picked(d.seed,13.0);
    if (choice<0.45 && F.quality.x>0.5) {
      let behind = p-d.eye*0.8;
      let side = select(-0.42,0.42,picked(d.seed,14.0)>0.5);
      out = fir(d,out,behind-vec2f(side,0.02),2.0,glass*0.92);
    } else if (choice<0.75) {
      out = wreath(d,out,vec2f(abs(q.x)-0.46,q.y-1.66));
    }
  } else if (picked(d.seed,7.0)<0.5) {
    // Below the house number.
    out = wreath(d,out,q-vec2f(0,1.66));
  }
  if (picked(d.seed,11.0)<select(0.34,0.2,lobby)) {
    let side = abs(p.x)-select(0.66,0.99,lobby);
    let top = p.y-2.66;
    let off = select(top,side,side>top);
    out = garland(d,out,select(p.x,p.y,side>top),off);
  }
  return out;
}
// The same swag along a stoop's stone parapet, not the yard's low wall (iron railings carry theirs in fronts.wgsl).
fn holiday_cheek(d: Face, s: Surface, h: f32) -> Surface {
  if (picked(d.seed,11.0)>=0.34) { return s; }
  return garland(d,s,d.p.x,h-0.76+0.07*abs(sin(d.p.x*4.2)));
}
// Strings wound along the top rails of a few buildings' fire escapes (ironwork()'s own measures).
fn holiday_escape(d: Face, f: Style, s: Surface, below: f32) -> Surface {
  if (F.quality.x<0.5 || picked(d.seed,29.0)>=0.17) { return s; }
  let p = d.p+d.eye*0.73;
  let level = f.sill-0.22;
  let y = modulo(p.y-level,d.h);
  let x = (fract(p.x/(4.0*f.bay)+d.seed)-0.5)*4.0*f.bay;
  if (p.y<d.h+level || abs(x)>f.bay || p.y-y+1.02>d.p.y+below) { return s; }
  if (hash(vec2f(floor((p.y-level)/d.h),floor(p.x/(4.0*f.bay)+d.seed)+d.seed*31.0))>0.65) { return s; }
  let off = y-0.945-0.05*sin(x*13.0);
  var tint = BULB;
  if (picked(d.seed,30.0)>0.75) {
    let i = u32(modulo(floor(x/0.14),4.0));
    tint = select(select(vec3f(3.0,0.12,0.06),vec3f(0.12,2.2,0.4),(i&1u)==1u),select(vec3f(3.2,1.5,0.1),vec3f(0.2,0.6,3.0),(i&1u)==1u),i>1u);
  }
  var out = coat(s,plain(vec3f(0.015,0.05,0.022),d.n,0.7),band(off,-0.014,0.014,d.fp.y)*d.detail);
  out.glow += tint*bulbs(d,x,off,0.14)*lamps_up()*d.detail;
  return out;
}
// A few office windows with a small tree on the sill or a string of lights along the top.
fn holiday_office(d: Face, f: Style, s: Surface, k: u32, cell: vec2f, at: vec2f) -> Surface {
  if (k<OFFICE || k>TOWER || d.detail<=0.0 || F.quality.x<0.5 || picked(d.seed,19.0)>0.7) { return s; }
  let r = hash(cell+d.seed*113.0);
  if (r>0.045) { return s; }
  let half_size = 0.5*vec2f(f.width,f.height)-0.07;
  let p = at-vec2f(0,f.sill+0.5*f.height)-d.eye*select(0.186,0.036,f.system==CURTAIN || f.system==RIBBON);
  let pane = rect(p,half_size,d.fp)*d.detail;
  if (r<0.014) {
    let high = min(1.15,1.6*half_size.y);
    return fir(d,s,p-vec2f((r/0.014-0.5)*half_size.x,-half_size.y),high,pane);
  }
  var out = s;
  let sag = half_size.y-0.1-0.09*abs(sin(p.x*4.4));
  out.glow += BULB*bulbs(d,p.x,p.y-sag,0.13)*pane*lamps_up();
  return out;
}
// The unnamed office lobby behind its wide glazing (shopfront()'s own measures): a tall tree beside the doors.
fn holiday_lobby(d: Face, s: Surface, office: bool, world: vec3f) -> Surface {
  let span = d.frontage.y;
  if (!office || span<5.0 || d.p.y>3.4 || F.quality.x<0.5 || picked(d.seed,17.0)>0.65) { return s; }
  let period = span/max(1.0,round(span/10.2));
  let slot = floor(d.frontage.x/period);
  let x = d.frontage.x-(slot+0.5)*period;
  let width = 0.5*period-0.19;
  let door_x = -min(1.68,width-0.82);
  let stands = min(door_x+2.6,width-0.75);
  if (stands<door_x+1.7 || signed_shop(d,world).sells>=0) { return s; }
  let high = min(2.7,d.h-0.6);
  let q = vec2f(x-stands,d.p.y-0.12)-d.eye*1.3;
  let clear = band(x,-width+0.08,width-0.08,d.fp.x)*band(d.p.y,0.36,d.h-0.45,d.fp.y)
    *(1.0-band(abs(x-door_x),-1.0,1.06,d.fp.x))*(1.0-centered_stripes((x-door_x-1.01)/1.59,0.036,d.fp.x/1.59));
  return fir(d,s,q,high,clear*0.93);
}
// On very few of the tall office towers, the top floors lit red and green, two by two.
fn holiday_crown(d: Face, f: Style, k: u32, s: Surface, below: f32) -> Surface {
  let top = d.p.y+below;
  if (k<OFFICE || k>TOWER || top<105.0 || below>8.0*d.h || d.p.y<d.h || picked(d.seed,23.0)>0.035) { return s; }
  let period = vec2f(f.bay,d.h);
  let q = d.p/period;
  let resolve = smoothstep(vec2f(1.55),vec2f(4.1),period/d.fp);
  let size = vec2f(f.width,f.height);
  let pane = vec2f(band((fract(q.x)-0.5)*f.bay,-0.5*size.x,0.5*size.x,d.fp.x),
                   band(fract(q.y)*d.h,f.sill,f.sill+size.y,d.fp.y));
  let share = mix(size/period,pane,resolve);
  let red = step(modulo(floor(top/d.h)-floor(q.y),4.0),1.5);
  let both = mix(0.5,red,visible(2.0*d.h,d.fp.y));
  var out = s;
  out.glow = mix(s.glow,mix(vec3f(0.015,0.5,0.1),vec3f(0.75,0.02,0.015),both)*0.45,share.x*share.y*F.sun_color.w);
  return out;
}

// Painted double leaves, a glazed transom and a stone hood. Stoop panels in
// fronts.py are 1.50 x 3.00 m, with the landing at y=0.
fn door(d: Face, stone: Surface, p: vec2f, lobby: bool) -> Surface {
  let x = abs(p.x);
  let width = select(0.58,0.91,lobby);
  let inset = d.eye*0.092;
  let leaf = abs(p.x-inset.x);
  let y = p.y-inset.y;
  let cut = band(x,0.0,width,d.fp.x)*band(p.y,-0.25,2.6,d.fp.y);
  let glazing_y = select(1.09,0.24,lobby);
  let glass = max(band(leaf,0.083,width-0.095,d.fp.x)*band(y,glazing_y,2.09,d.fp.y),
                  band(leaf,-1.0,width-0.07,d.fp.x)*band(y,2.29,2.53,d.fp.y));
  let panel = band(leaf,0.08,width-0.09,d.fp.x)*band(y,0.19,0.92,d.fp.y)
            - band(leaf,0.119,width-0.129,d.fp.x)*band(y,0.235,0.875,d.fp.y);
  let seam = band(leaf,-0.012,0.012,d.fp.x)*band(y,-0.2,2.23,d.fp.y);
  var wood = plain(mix(vec3f(0.017,0.029,0.027),vec3f(0.125,0.043,0.016),d.seed)*(1.0+panel*0.52-seam*0.72),d.n,0.38);
  var pane = plain(vec3f(0.023,0.034,0.039),d.n,0.061);
  pane.kind = K_GLASS;
  // The hall behind: one ceiling lamp, its walls and floor falling off from it, an inner door. Many have a curtain.
  let deep = 1.7+0.9*fract(d.seed*37.0);
  let hall = vec2f(1.15,2.62);
  let reach = vec2f((hall.x-sign(-d.eye.x)*p.x)/max(abs(d.eye.x),1e-3),select(p.y,hall.y-p.y,d.eye.y<0.0)/max(abs(d.eye.y),1e-3));
  let far = max(0.0,min(deep,min(reach.x,reach.y)));
  let at = vec3f(p-d.eye*far,far);
  let bulb = at-vec3f(0,2.45,0.6*deep);
  var lit = 0.16+1.05/(1.0+2.6*dot(bulb,bulb));
  let end = step(deep-0.001,far);
  let inner = abs(at.x-0.22*(fract(d.seed*91.0)-0.5));
  lit *= 1.0-end*0.66*band(inner,-1.0,0.43,d.fp.x*2.0)*band(at.y,-1.0,2.04,d.fp.y*2.0);
  lit *= mix(1.0,0.42,step(at.y,0.02))*(1.0-0.42*(1.0-end)*step(at.y,0.95));
  let curtain = step(0.52,fract(d.seed*53.0))*step(y,2.2);
  lit = mix(lit,0.36+0.09*sin(p.x*83.0)*visible(0.08,d.px)+0.20*sat(y/2.2),curtain*0.86);
  pane.glow = vec3f(1,0.59,0.23)*(0.025+F.sun_color.w*0.215)*mix(0.72,lit*1.35,visible(0.5,d.px));
  wood = coat(wood,pane,glass);
  let handle = band(leaf,0.052,0.084,d.fp.x)*band(y,0.84,1.27,d.fp.y);
  var brass = plain(vec3f(0.69,0.41,0.12),d.n,0.23); brass.metal = 0.83;
  let entry = coat(wood,brass,handle);
  var s = stone;
  s.color *= 1.0-0.39*band(p.y,2.56,2.72,d.fp.y)+0.16*band(p.y,2.72,2.82,d.fp.y);
  s.glow = vec3f(0.022,0.012,0.005)*F.sun_color.w*sat(1.0-abs(2.56-p.y));
  s = coat(s,entry,cut);
  s = holiday_door(d,s,p,lobby,glass*cut);
  return ledge(s,d,band(p.y,2.834,2.88,d.fp.y));
}
fn stoop(d: Face, stone: Surface, part: u32, world: vec3f) -> Surface {
  var s = stone;
  if (part == 1u) {
    // Project each 28 cm run / 19 cm rise onto the ramp in the viewing
    // direction. From above the tread takes over, from below only risers show.
    let steps = d.n.y<0.96;
    let run = (d.p.y-1.2)/0.28;
    let t = fract(run);
    let aa = min(1.0,d.fp.y/0.28);
    let rise = select(0.0,1.0-sat(d.n.y*d.eye.y),steps);
    let tread = select(1.0,band(t,rise,1.0,aa),steps);
    let edge = select(0.0,band(t,0.0,0.12*rise,aa),steps);
    let lip = select(0.0,band(t,0.12*rise,0.31*rise,aa),steps);
    let outward = normalize(vec3f(d.n.x,1e-4,d.n.z));
    let wear = noise(d.p*vec2f(11,19))+0.34*noise(d.p*65.0);
    let margin = min(d.p.x,d.frontage.y-d.p.x)+0.15*(wear-0.68);
    let shovel = 1.0-smoothstep(0.16,0.35,margin);
    let stone_n = normalize(mix(outward,UP,tread+0.38*edge));
    let near = visible(0.55,d.px);
    s.normal = normalize(mix(d.n,stone_n,near));
    s.color *= (0.87+0.14*wear)*(0.59+0.41*tread+0.37*edge-0.35*lip);
    s.color *= 0.68+0.32*smoothstep(0.04,0.26,margin);
    s.rough = 0.52+0.29*shovel;
    let pile = shovel*mix(0.55+0.45*wear,1.0,tread);
    let dust = smoothstep(0.80,1.11,wear)*0.19*tread;
    let snow = sat(pile+edge*(0.15+0.28*wear)+dust)*snow_amount(UP,world,1.0);
    return ledge(s,d,snow);
  }
  let h = select(d.p.y+max(d.p.x-1.2,0.0)*0.679,d.p.y+0.05,part==5u);
  s.color *= 0.88+0.12*smoothstep(-1.0,0.25,h)-0.32*band(h,0.687,0.74,d.fp.y)+0.14*band(h,0.74,0.85,d.fp.y);
  if (part != 5u) { s = holiday_cheek(d,s,h); }
  return ledge(s,d,band(h,0.812,0.88,d.fp.y));
}
fn roof(d: Face, w: vec3f) -> Surface {
  let pavers = d.seed < 0.28;
  let spacing = select(vec2f(1.08,4.0),vec2f(0.61),pavers);
  let q = d.p/spacing;
  let seam = max(stripes(q.x,0.018,d.fp.x/spacing.x),stripes(q.y,0.018,d.fp.y/spacing.y));
  let tar = select(vec3f(0.077,0.078,0.083),vec3f(0.35,0.335,0.31),pavers || d.seed > 0.81);
  var s = plain(tar*(1.0-0.46*seam),d.n,0.82);
  // Drain and vent collars interrupt the drift. Their thaw halos are irregular
  // and wider downwind, even when the rest of the roof is buried.
  let bay = (d.p+12.0*d.seed)/vec2f(9.4,12.0);
  let lot = floor(bay)+d.seed*61.0;
  let duct = (fract(bay)-0.5)*vec2f(9.4,12.0)+vec2f(hash(lot)-0.5,hash(lot+7.3)-0.5)*vec2f(5.0,7.0)+step(hash(lot+3.1),0.55)*100.0;
  let vent = length(duct);
  let rim = band(vent,0.09,0.21,d.px)*visible(0.62,d.px);
  s.color = mix(s.color,vec3f(0.019),band(vent,-0.2,0.24,d.px));
  s.color += vec3f(0.29)*rim; s.metal = rim*0.72;
  let drift = noise(w.xz*0.36+d.seed*32.0);
  let heat = length(duct+F.weather.zw*0.18);
  let bare = smoothstep(0.16,1.2,heat+drift*0.76-0.41)*smoothstep(0.15,0.44,vent);
  let snow = snow_amount(d.n,w,1.0)*mix(0.94,bare,visible(4.0,d.px))*smoothstep(0.0,0.43,drift+F.weather.x*0.3);
  s.color = mix(s.color,snow_color(w)*(0.81+0.26*drift),snow);
  if (d.detail > 0.0) {
    let m = scan_grad(select(M_ASPHALT,M_SNOW,snow>0.5),d.p,d.dx,d.dy);
    s.normal = normalize(d.n + vec3f(m.slope.x,0,m.slope.y)*0.42*d.detail);
    s.color *= mix(vec3f(1),m.tint,d.detail*0.57);
  }
  if (snow > 0.5) { s.kind = K_SNOW; }
  return s;
}
fn cornice(d: Face, f: Style, s: Surface, below: f32) -> Surface {
  let height = clamp(0.36*d.h,1.0,1.6);
  let u = below/height;
  let aa = d.fp.y/height;
  let crown = band(u,0.045,0.162,aa)+band(u,0.205,0.241,aa)+band(u,0.827,0.91,aa);
  let bracket = centered_stripes(d.p.x/0.78,0.234,d.fp.x/0.78)*band(u,0.26,0.82,aa);
  let teeth = stripes(d.p.x/0.186,0.64,d.fp.x/0.186)*band(u,0.24,0.345,aa);
  let c = select(f.trim*0.84,vec3f(0.064,0.066,0.058),d.seed<0.53 && f.base == 0.0);
  let metal = plain(c*(0.54+0.69*crown+0.65*bracket+0.29*teeth),normalize(d.n+UP*(crown-0.55)),0.64);
  let painted = coat(s,metal,band(u,-0.4,1.0,aa));
  return ledge(painted,d,max(band(u,-0.1,0.056,aa),band(u,0.79,0.838,aa)));
}

// Each cell holds one kerned glyph run (tools/facade_type.py). Keep the same
// scale on both axes. The distance field spans eight texels across the edge.
@group(0) @binding(5) var type_atlas: texture_2d<f32>;

fn lettering(d: Face, xy: vec2f, height: f32, word: u32) -> f32 {
  let flip = sign(dot(cross(UP,d.n),d.t));
  let k = 36.0/max(0.001,height);
  let p = xy*vec2f(flip,-1.0)*k;
  if (abs(p.x)>=125.0 || abs(p.y)>=22.0) { return 0.0; }
  let origin = vec2f(f32(word%4u),f32(word/4u))*vec2f(256,48)+vec2f(128,24);
  let footprint = max(d.px*k,0.8);
  let sdf = textureSampleLevel(type_atlas,smooth_clamp,(origin+p)/vec2f(1024,960),log2(footprint)-0.7).r;
  let aa = clamp(footprint*0.071,0.062,0.49);
  return smoothstep(0.5-aa,0.5+aa,sdf)*visible(height,d.px);
}

const BAKERY = 0u; const DINER = 1u; const DELI = 2u; const PHARMACY = 3u;
const CLOTHES = 4u; const BANK = 5u; const BAR = 6u; const LAUNDRY = 7u; const CLEANERS = 8u; const SALON = 9u;

// Flower buckets in front of the glass. Offset plants and pots toward the
// viewer so a moving camera sees the bouquets cross the window frames.
fn buckets(d: Face, s: Surface, xy: vec2f, width: f32) -> Surface {
  let p = xy+d.eye*0.273;
  let i = floor(p.x/0.412);
  let x = modulo(p.x,0.412)-0.206;
  let y = p.y;
  let id = hash(vec2f(i,d.seed*513.0));
  let bloom_y = 0.725+0.218*id;
  let w = 0.138+0.071*y;
  let tub = band(x,-w,w,d.fp.x)*band(y,0.036,0.427,d.fp.y);
  let rib = band(y,0.389,0.416,d.fp.y);
  let metal = vec3f(0.17,0.2,0.21)*(0.64+0.46*rib+0.31*cos(x*29.0)+0.29*cos(x*13.0));
  var out = coat(s,plain(metal,normalize(d.n+d.t*x*7.0),0.39),tub);
  if (y>0.409) {
    let foliage = noise(p*vec2f(51.0,23.0));
    let leaves = band(x,-0.23,0.23,d.fp.x)*band(y,0.408,bloom_y+0.143*foliage,d.fp.y);
    let stem = stripes((x+sin(5.0*y)*x*0.54)*46.0,0.21,d.fp.x*46.0);
    let green = vec3f(0.041,0.124,0.014)*(0.13+1.52*foliage+stem*0.71);
    out = coat(out,plain(green,d.n,0.74),leaves*smoothstep(0.07,0.41,foliage));
    let crown = length(vec2f(x,(y-bloom_y)*1.46));
    let pos = p*12.0;
    let flower = hash(floor(pos));
    let q = fract(pos)-0.5+0.37*vec2f(flower-0.5,hash(floor(pos)+13.24)-0.5);
    let r = length(q);
    let petals = 0.39+0.071*sin(atan2(q.y,q.x)*6.0);
    let bloom = band(crown,0.0,0.168+0.082*flower,d.px)*band(r,-0.1,petals,d.px*12.0);
    let rose = mix(vec3f(0.54,0.019,0.037),vec3f(1,0.54,0.063),id);
    let hue = select(rose,vec3f(0.83,0.63,0.65),id>0.72);
    let color = mix(vec3f(0.61,0.31,0.024),hue,smoothstep(0.07,0.16,r));
    out = coat(out,plain(color*(0.56+flower*0.43+0.44*q.y),d.n,0.79),bloom);
  }
  return coat(s,out,band(p.x,-0.394,width-0.049,d.fp.x)*visible(0.232,d.px));
}

fn pub_neon(d: Face, s: Surface, p: vec2f) -> Surface {
  let q = p-d.eye*0.19;
  let r = length(q*vec2f(0.57,1));
  if (r>0.51) { return s; }
  let tube = lettering(d,q,0.20,69u);
  let hoop = band(r,0.284,0.296,d.px);
  var out = s;
  out.glow += vec3f(3.2,0.061,0.033)*(tube+0.16*exp(-6.4*r));
  out.glow += vec3f(0.078,0.59,2.9)*(hoop+0.17*exp(-28.0*abs(r-0.29)));
  return out;
}

// The shop with a sign here: how far along it this is (m from its middle), its width, what it sells (-1: its neighbors
// have signs, it hasn't) and whether an awning hangs over it. No width: no sign near.
struct Signed { x: f32, width: f32, sells: i32, awning: bool, id: f32, own: u32 }
fn signed_shop(d: Face, world: vec3f) -> Signed {
  let at = world.xz+0.04*d.n.xz;
  let square = vec2u(vec2i(floor(at/8.0))&vec2i(63));
  let first = (square.y*64u+square.x)*6u;
  for (var k = 0u; k<6u; k++) {
    let s = shops[first+k];
    if (s.z==0.0) { break; }
    let to = at-s.xy;
    let code = u32(s.z);
    let width = s.z-f32(code&~63u);
    let x = dot(to,d.t.xz);
    if (abs(x)>0.5*width || abs(dot(to,d.n.xz))>0.7 || dot(d.n.xz,vec2f(sin(s.w),cos(s.w)))<0.9) { continue; }
    // One without a sign is only a guess: it has to fit on this front.
    let start = d.frontage.x-x-0.5*width;
    let sells = i32((code>>6u)&15u)-1;
    if (sells<0 && (start< -0.4 || start+width>d.frontage.y+0.4)) { continue; }
    // Flower and book shops (10, 11) are painted as the clothes and boxed goods they were, dressed as themselves.
    var shown = sells; var own = 0u;
    if (sells>=10) { own = u32(sells); shown = select(3,4,sells==10); }
    return Signed(x,width,shown,code>=1024u,floor(dot(s.xy,vec2f(0.61,1.37))),own);
  }
  return Signed(0,0,-1,false,0,0u);
}

fn shopfront(d: Face, wall: Surface, office: bool, boutique: bool, world: vec3f) -> Surface {
  // Fit complete bays to the measured run, including on partial retail blocks.
  let span = d.frontage.y;
  if (span<1.26) { return wall; }
  let sign = signed_shop(d,world);
  let named = sign.sells>=0;
  let lobby = office && !named;
  var period = span/max(1.0,round(span/select(6.36,10.2,lobby)));
  let slot = floor(d.frontage.x/period);
  var x = d.frontage.x-(slot+0.5)*period;
  var id = slot+round(dot(d.n.xz,vec2f(14,9)))+floor((d.p.x-d.frontage.x+0.31)/2.57);
  if (sign.width>0.0 && (named || !lobby)) {
    x = sign.x;
    period = sign.width;
    id = sign.id;
  }
  let r = hash(vec2f(id,613.0*d.seed));
  let b = hash(vec2f(id+0.25,72.0*d.seed));
  let store = select(min(8u,u32(9.0*r)),u32(sign.sells),named);
  let y = d.p.y;
  let width = 0.5*period-0.19;
  let top = d.h-select(0.68,0.32,lobby);
  let a = d.fp;
  let hour = F.sky_sun.w;
  var closed = hour>20.0+4.0*b || hour<6.0+3.0*b;
  if (store==BANK) { closed = hour>18.0 || hour<8.0; }
  if (store==BAR) { closed = hour>3.0 && hour<14.0; }
  if (store==DINER || store==LAUNDRY) { closed = b<0.55 && closed; }
  closed = !lobby && (closed || b<0.045);
  let awning = !lobby && !boutique && !sign.awning && b<0.54 && top>2.46;
  let door_x = select(-min(1.68,width-0.82),0.0,lobby || width<1.54);
  let w = select(0.57,1.01,lobby);
  let leaf = abs(x-door_x);
  let entrance = leaf < w;
  var paint = mix(vec3f(0.023,0.035,0.039),vec3f(0.028,0.127,0.093),b);
  if (r > 0.57) { paint = select(vec3f(0.23,0.028,0.019),vec3f(0.018,0.043,0.104),b>0.55); }
  var s = plain(select(paint,IRON,lobby || boutique),d.n,0.48);
  var through = 0.0;
  if (y < top) {
    let bulk = select(0.36,0.095,entrance);
    let clear = band(y,bulk,top-0.077,a.y)*band(x,-width+0.076,width-0.076,a.x);
    let members = max(band(leaf,w-0.061,w+0.05,a.x),band(y,2.19,2.265,a.y));
    let vertical = select(centered_stripes((x-door_x-w)/1.59,0.036,a.x/1.59),
                          select(0.0,band(leaf,-0.1,0.047,a.x),lobby),entrance);
    let warm = store==DINER || store==BAKERY || store==BAR || store==CLOTHES;
    let light = select(vec3f(0.82,0.925,1),vec3f(1,0.55+0.18*b,0.263+0.14*b),warm);
    let watt = select(0.154+0.15*b,0.108,lobby || store==BAR);
    let interior_light = light*watt*select(1.0,0.09,closed);
    let seen = vec2f(x,y-0.5*top)-d.eye*0.119;
    let glass = glazing(d,select(STORE,OFFICE,lobby),vec2f(id,1.0),seen,vec2f(2.0*width,top),interior_light,false,true,0.52,store);
    through = clear*(1.0-max(members,vertical));
    s = coat(s,glass,through);
    let handle_x = select(leaf,x-door_x-0.31,!lobby);
    let pull = band(handle_x,0.089,0.126,a.x)*band(y,0.82,1.46,a.y);
    s = coat(s,plain(vec3f(0.58,0.53,0.42),d.n,0.26),pull);
    if (closed) {
      let ribs = stripes(y/0.083,0.25,a.y/0.083);
      let gap = stripes(y/0.083,0.41,a.y/0.083)*stripes(x/0.18,0.77,a.x/0.18);
      var gate = plain(vec3f(0.224,0.23,0.217)*(1.0-0.58*ribs),normalize(d.n+UP*ribs*0.36),0.47);
      gate.metal = 0.53;
      s = coat(s,gate,1.0-0.68*gap);
      through = 0.0;
    }
  } else if (!lobby) {
    let word = 7u*store+min(6u,u32(7.0*b));
    let height = min(0.39+0.085*b,(2.0*width-0.20)*0.147);
    // Where a sign hangs, the band behind it is bare.
    var letters = 0.0;
    if (!named) { letters = lettering(d,vec2f(x,y-top-0.332),height,word); }
    let trim = band(y,top+0.056,top+0.076,a.y)+band(y,top+0.593,top+0.61,a.y);
    let gilt = boutique || store==BAR || store==CLOTHES;
    let enamel = select(vec3f(0.79,0.78,0.71),vec3f(0.7,0.45,0.18),gilt);
    s.color += enamel*(letters+trim*select(0.17,0.82,gilt));
    s.metal = select(0.05,0.58,gilt);
    s.glow = enamel*letters*select(0.72,0.032,closed);
    s.color *= 1.0-0.43*band(y,top,top+0.062,a.y);
  }
  if (awning && y<top) {
    let drop = min(0.64,top-2.11);
    let edge = top-drop;
    let slope = smoothstep(edge+0.081,top,y);
    let stripe = stripes((x+d.eye.x*0.35*(1.0-slope))/0.37,0.4,a.x/0.37);
    let cloth = mix(paint,vec3f(0.63,0.58,0.48),stripe*select(0.12,1.0,r<0.51));
    let scallop = 0.036*sin(17.0*x)*visible(0.37,d.px);
    let mask = band(y,edge+scallop,top,a.y);
    s.color *= 1.0-0.45*smoothstep(edge-0.47,edge,y);
    let awn = plain(cloth*(0.64+0.42*slope),normalize(d.n+UP*slope*1.4),0.86);
    s = coat(s,awn,mask);
    s = ledge(s,d,band(y,top-0.055,top,a.y));
  }
  if (!lobby && !closed && y<top) {
    let line = select(top,top-min(0.64,top-2.11),awning || sign.awning);
    let beside = select(door_x+w+0.07,w+0.07,width<1.54);
    let holiday = Holiday(beside,width-0.14,width,door_x,w,top,line,through*(1.0-band(y,line,top,a.y)));
    s = holiday_shop(d,s,vec2f(x,y),holiday,select(store,sign.own,named && sign.own>0u),id);
  }
  if (!lobby && !closed && d.detail>0.0 && y<top) {
    let p = vec2f(x,y);
    if (store==BAR && width>1.3) { s = pub_neon(d,s,p-vec2f(0.69,1.62)); }
    if (store==DELI && y<1.4) { s = buckets(d,s,p,width); }
  }
  let pier = band(abs(x),width,period,a.x);
  return coat(s,wall,pier);
}

// Rail pickets, paired stringers and open risers. Evaluate the same silhouette
// toward the sun for the projected shadow and toward the eye for the ironwork.
fn ironwork(d: Face, f: Style, dir: vec2f, below: f32) -> vec2f {
  let p = d.p+dir*0.73;
  let level = f.sill-0.22;
  let y = modulo(p.y-level,d.h);
  let x = (fract(p.x/(4.0*f.bay)+d.seed)-0.5)*4.0*f.bay;
  let a = d.fp;
  if (p.y < d.h+level || abs(x)>f.bay || p.y-y+1.02>d.p.y+below) { return vec2f(0); }
  let post = max(stripes(x/0.136,0.15,a.x/0.136),band(abs(x),f.bay-0.06,f.bay,a.x));
  let guard = max(band(y,0.918,0.969,a.y),band(y,0.105,0.92,a.y)*post);
  let deck = band(y,-0.3,0.124,a.y);
  let snow = max(band(y,0.099,0.147,a.y),band(y,0.951,0.986,a.y));
  let step_x = x-(y/d.h-0.5)*2.7;
  let along = band(step_x,-0.32,0.32,a.x+a.y);
  let stringer = band(abs(step_x),0.286,0.35,a.x+a.y);
  let risers = stripes(y*14.0/d.h,0.196,a.y*14.0/d.h);
  let stair = max(stringer,along*risers)*step(d.h+level,p.y-y)*step(p.y-y+d.h,d.p.y+below);
  return vec2f(max(max(guard,deck),stair),snow);
}
fn escape(d: Face, f: Style, surface_in: Surface, below: f32) -> Surface {
  let mask = ironwork(d,f,d.eye,below);
  var s = surface_in;
  if (F.quality.x > 0.5 && direct_sun(d)>0.0) {
    s.color *= 1.0-0.61*ironwork(d,f,d.sun,below).x*d.detail*direct_sun(d);
  }
  var steel = plain(IRON*0.56,d.n,0.49);
  steel.metal = 0.42;
  s = coat(s,steel,mask.x*d.detail);
  return holiday_escape(d,f,ledge(s,d,mask.y*d.detail),below);
}
// Times Square. Keep this sequence and the eased eight-second clock in sync
// with screens.blood, which puts a light in front of the street-facing panels.
fn screen_color(slot: u32) -> vec3f {
  switch slot%5u {
    case 0u: { return vec3f(1,0.026,0.055); }
    case 1u: { return vec3f(0.025,0.34,1); }
    case 2u: { return vec3f(0.98,0.30,0.021); }
    case 3u: { return vec3f(0.46,0.035,0.96); }
    default: { return vec3f(0.018,0.84,0.72); }
  }
}
fn screen_phase(seed: f32, column: f32, row: f32) -> f32 {
  return modulo(floor(seed*1024.0)*7.0+column*3.0+row*9.0,13.0);
}
// Graphic silhouettes drawn in square screen metres. The spoke and limb
// distances keep the edges filtered even on a screen seen down the avenue.
fn stroke(p: vec2f, a: vec2f, b: vec2f) -> f32 {
  let line = b-a;
  return length(p-a-line*sat(dot(p-a,line)/dot(line,line)));
}

fn dancer(p: vec2f, aa: f32) -> f32 {
  let head = length((p-vec2f(0.048,0.259))*vec2f(1.1,0.93))-0.053;
  let hair = length(p-vec2f(0.087,0.287))-0.042;
  let body = stroke(p,vec2f(0.066,0.161),vec2f(-0.014,-0.016))-0.061;
  let upper = min(stroke(p,vec2f(0.048,0.222),vec2f(0.046,0.17))-0.026,body);
  let left = min(stroke(p,vec2f(-0.126,0.141),vec2f(0.065,0.164))-0.026,
                 stroke(p,vec2f(-0.126,0.141),vec2f(-0.244,0.231))-0.018);
  let right = min(stroke(p,vec2f(0.067,0.15),vec2f(0.209,0.237))-0.027,
                  stroke(p,vec2f(0.207,0.235),vec2f(0.246,0.392))-0.019);
  let knee = min(stroke(p,vec2f(-0.019,-0.006),vec2f(-0.185,-0.053))-0.039,
                 stroke(p,vec2f(-0.186,-0.046),vec2f(-0.25,-0.19))-0.025);
  let leg = min(stroke(p,vec2f(-0.017,-0.012),vec2f(0.127,-0.147))-0.04,
                stroke(p,vec2f(0.125,-0.147),vec2f(0.294,-0.179))-0.026);
  let silhouette = min(min(min(head,hair),upper),min(min(left,right),min(knee,leg)));
  return 1.0-smoothstep(-aa,aa,silhouette);
}

fn flake_ad(p: vec2f, aa: f32, t: f32) -> f32 {
  let theta = modulo(atan2(p.y,p.x)+0.21*t,1.047198)-0.523599;
  let q = vec2f(cos(theta),abs(sin(theta)))*length(p);
  let twig = min(stroke(q,vec2f(0.203,0),vec2f(0.286,0.078)),
                 stroke(q,vec2f(0.129,0),vec2f(0.195,0.059)));
  let spine = stroke(q,vec2f(0),vec2f(0.346,0));
  let core = abs(length(p)-0.089);
  return 1.0-smoothstep(0.009-aa,0.009+aa,min(core,min(twig,spine)));
}

fn skyline_ad(p: vec2f, aa: f32, color: vec3f) -> vec3f {
  let col = floor(p.x*9.0);
  let y = hash(vec2f(col,7.0))*0.362-0.115;
  let x = abs(fract(p.x*9.0)-0.5);
  let h = y+0.05*step(x,0.27)+0.073*step(x,0.028);
  let shade = smoothstep(-aa,aa,h-p.y);
  let grid = p*vec2f(51,64);
  let lights = rect(fract(grid)-0.5,vec2f(0.23,0.21),vec2f(aa*58.0))*step(0.55,hash(floor(grid)));
  let moon = 1.0-smoothstep(0.19-aa,0.19+aa,length(p-vec2f(-0.14,0.165)));
  let sunset = mix(color*(1.18-p.y),vec3f(1.65,1.16,0.51),moon);
  let tower = color*0.074+vec3f(0.97,0.61,0.22)*lights*visible(0.036,aa)*step(p.y,y);
  return mix(sunset,tower,shade);
}

fn bottle_ad(q: vec2f, aa: f32, color: vec3f) -> vec3f {
  let box = abs(q)-vec2f(0.127,0.169);
  let edge = length(max(box,vec2f(0)))+min(0.0,max(box.x,box.y))-0.036;
  let cap = rect(q-vec2f(0,0.269),vec2f(0.098,0.041),vec2f(aa));
  let neck = rect(q-vec2f(0,0.212),vec2f(0.046,0.034),vec2f(aa));
  let spec = exp(-92.0*abs(q.x+0.112))+0.54*exp(-43.0*abs(q.x-0.094));
  var ink = color*(0.12+0.79*exp(-5.0*length(q)));
  ink = mix(ink,vec3f(0.027+0.72*spec),max(cap,neck));
  let glass = color*(0.13+0.79*smoothstep(0.0,0.16,abs(q.x)))+vec3f(spec+0.91*exp(-188.0*abs(edge)));
  ink = mix(ink,glass,1.0-smoothstep(-aa,aa,edge));
  return mix(ink,vec3f(0.028),rect(q-vec2f(0,-0.012),vec2f(0.108,0.081),vec2f(aa)));
}

fn poster(d: Face, xy: vec2f, size: vec2f, id: f32, color: vec3f) -> vec3f {
  let scale = min(size.x,size.y);
  let p = xy/scale;
  let uv = xy/size;
  let aa = d.px/scale;
  let t = F.cam.w*0.31 + id*7.23;
  var ink = vec3f(0.0);
  var copy = vec2f(0.0,-0.24);
  var word = 63u;
  let theme = modulo(id,10.0);
  var height = 0.123;
  if (theme==5.0) {
    let q = p-vec2f(0.0,0.013*sin(t));
    let beam = smoothstep(-0.24,0.089,q.y+0.44*q.x);
    ink = mix(color*0.16,vec3f(1.0,0.81,0.61)+color*0.63,beam);
    ink = mix(ink,vec3f(0.013,0.009,0.023),dancer(q,aa));
    word = 68u;
    copy.y = -0.303;
  } else if (theme==6.0) {
    ink = skyline_ad(p,aa,color)*mix(0.23,1.0,smoothstep(0.0,0.11,abs(p.y+0.268)));
    word = 65u;
    copy.y = -0.268;
  } else if (theme==7.0) {
    let flake = flake_ad(p-vec2f(0.0,0.095),aa,t);
    let spark = noise(p*43.0+vec2f(0.0,t));
    ink = color*(0.21+0.73*sat(0.8+p.y))+vec3f(1.32*flake+0.51*smoothstep(0.81,0.99,spark));
    word = 64u;
    copy.y = -0.304;
  } else if (theme==8.0) {
    ink = bottle_ad(p,aa,color);
    word = 67u;
    height = 0.055;
    copy.y = -0.012;
  } else if (theme==9.0) {
    let q = p-vec2f(0,0.021);
    let r = length(q);
    let countdown = modulo(F.cam.w+id,10.0);
    let digit = lettering(d,q*scale,0.462*scale,79u-u32(countdown));
    let sweep = step(fract(countdown),fract(atan2(q.x,q.y)*0.159155+1.0));
    let dial = band(r,0.343,0.367,aa)*(0.29+0.71*sweep);
    return color*(0.88-0.74*smoothstep(0.0,0.66,r))+vec3f(1.12)*(digit+dial);
  } else if (theme==4.0) {
    // A continuous spiral of changing width around an off-center vanishing point.
    let q = p-vec2f(0.21,-0.084);
    let r = max(0.001,length(q));
    let theta = atan2(q.y,q.x);
    let curve = theta*0.63662+1.91*log(r)-0.23*t;
    let blade = stripes(curve,0.37,2.1*aa/r);
    let edge = stripes(curve,0.046,2.1*aa/r);
    return (color*(0.14+0.89*blade)+vec3f(0.7,0.49,0.35)*edge)*smoothstep(0.015,0.29,r);
  } else if (theme==0.0) {
    // A rising planet, atmospheric rim and concentric orbital tracks.
    let q = p-vec2f(0.14*sin(t),0.15);
    let r = length(q);
    let disc = 1.0-smoothstep(0.338-aa,0.338+aa,r);
    let z = sqrt(max(0.0,0.115-dot(q,q)));
    let key = sat(dot(vec3f(q,z),vec3f(-1.55,2.48,-0.84)));
    let rim = exp(-abs(r-0.338)*33.0);
    ink = color*mix(0.07+0.46*rim,0.025+1.42*key,disc) + vec3f(0.57,0.72,1)*rim*0.67;
    let rings = length(vec2f(q.x+0.26*q.y,q.y*2.63-q.x*0.71));
    ink += band(rings,0.55,0.565,aa*2.1)*vec3f(0.77)*step(q.y,0.24);
    ink += color*0.51*band(rings,0.61,0.675,aa*2.1);
    copy.y = -0.275;
  } else if (theme==1.0) {
    // Layered winter landscape with a low disc of light.
    let q = p-vec2f(0.17,0.12);
    let sun = 1.0-smoothstep(0.182-aa,0.182+aa,length(q));
    ink = mix(color*0.28,color*1.23+vec3f(0.29,0.16,0.07),sat(0.78-uv.y));
    ink = mix(ink,vec3f(1.68,1.31,0.86),sun);
    let ridge = abs(p.x+0.16)-0.07*noise(p*12.0+id);
    ink = mix(ink,color*0.17+vec3f(0.036,0.028,0.079),smoothstep(-0.01,0.01,0.11-p.y-0.49*ridge));
    ink *= 0.2+0.8*smoothstep(-aa,aa,p.y+0.25-0.27*abs(p.x));
    word = 64u;
  } else if (theme==2.0) {
    // Folded ribbons with a narrow specular edge.
    let u = uv.x+0.32*sin(uv.y*5.3+t)+uv.y*0.37;
    let fold = fract(2.35*u+id);
    let sheen = pow(sat(fold),5.0);
    ink = color*(0.16+0.74*fold)+vec3f(1.0,0.79,0.58)*sheen*0.84;
    ink *= 0.93-0.58*smoothstep(0.21,0.7,length(uv));
    height = 0.212;
    copy.y = 0.02;
    word = 65u;
  } else {
    // Black and white record with a colored label and a bright typographic band.
    let r = length(p-vec2f(0.046,0.086));
    let grooves = centered_stripes(37.0*r,0.41,37.0*aa);
    ink = mix(color*(0.84-0.45*uv.y),vec3f(0.025+grooves*0.11),sat(0.5+(0.39-r)/aa));
    ink = mix(ink,color,1.0-smoothstep(0.159-aa,0.159+aa,r));
    ink += vec3f(0.94)*band(r,0.016,0.029,aa);
    word = 66u;
  }
  let mark = lettering(d,xy-copy*scale,height*scale,word);
  let rule = band(p.y,copy.y-0.118,copy.y-0.109,aa)*band(p.x,-0.166,0.166,aa);
  return mix(ink,vec3f(1.23,1.19,1.05),max(mark,select(rule,0.0,theme==8.0)));
}
fn display(d: Face, drum: bool, width: f32, available: f32, angle_key: f32) -> Surface {
  let y = d.p.y-select(d.h,9.0,drum);
  let column = floor(d.p.x/width);
  let tall = hash(vec2f(column,d.seed*335.0))>0.67;
  let count = max(1.0,round(available/select(11.5,18.5,tall)));
  let height = available/count;
  let row = floor(y/height);
  let phase = screen_phase(d.seed,column,row);
  let t = modulo(F.cam.w*0.125+phase*0.72,5.0);
  let color = mix(screen_color(u32(t)),screen_color(u32(t)+1u),smoothstep(0.75,1.0,fract(t)));
  let size = vec2f(width,height);
  let xy = vec2f(d.p.x,y)-(vec2f(column,row)+0.5)*size;
  let border = size*0.5-abs(xy);
  let inset = min(border.x,border.y);
  let detail = visible(5.5,d.px);
  var ad = color*0.39+0.058;
  if (detail > 0.0) {
    // Lighting keeps the same phase as screens.blood. Art follows a separate
    // sequence to avoid repeating at a phase rollover.
    let design = column*3.0+row*7.0+floor(d.seed*743.0)+angle_key;
    ad = mix(ad,poster(d,xy,size,design,color),detail);
  }
  let gap = 0.21+0.39*fract(phase*0.166);
  let pixels = max(stripes(d.p.x/0.48,0.018,d.fp.x/0.48),stripes(y/0.48,0.018,d.fp.y/0.48));
  let edge = band(inset,gap-0.137,gap-0.057,d.px)*step(0.55,fract(phase*0.39));
  let mask = mix(0.89,smoothstep(gap-d.px*0.5,gap+d.px*0.5,inset),detail);
  var s = plain(vec3f(0.014,0.016,0.021),d.n,0.35);
  let power = mix(2.85,0.81,F.sun_color.w);
  s.glow = power*(ad*mask*(1.0-0.36*pixels)+color*edge*1.75);
  return s;
}
fn plaza(d: Face, part: u32, cap: bool, w: vec3f) -> Surface {
  var s = plain(vec3f(0.215,0.204,0.192),d.n,0.6);
  if (part == 2u || part == 3u) { // TKTS, illuminated red steps and glass booth
    s.color = select(vec3f(0.037,0.053,0.065),vec3f(0.47,0.008,0.012),part==2u);
    s.glow = select(vec3f(0.065,0.035,0.025),vec3f(0.72,0.003,0.004),part==2u);
    s.kind = K_GLASS; s.rough = 0.14;
  } else if (part == 5u && !cap) { return display(d,true,14.02,14.0,0.0); }
  if (cap) { s = ledge(s,d,snow_amount(d.n,w,select(1.0,0.21,part==2u))); }
  return s;
}

fn facade(d: Face, f: Style, k: u32, flags: u32, below: f32, world: vec3f) -> Surface {
  let front = (flags & FRONT) != 0u;
  let part = flags/FRONT_PART;
  let porch = part != 0u && (flags & SIGNS) == 0u;
  let base = d.p.y < f.base && f.base > 0.0;
  let layer = select(f.layer,M_STONE,base || porch);
  let tint = select(f.wall,f.trim,base || porch);
  var s = plain(tint,d.n,0.76);
  if (d.detail > 0.0 && (f.system != CURTAIN || porch)) { s = stonework(d,f,layer,tint); }
  if (((flags >> 9u) & 7u)==7u || (k==HOUSE && layer==M_CONCRETE)) {
    let lap = stripes(d.p.y/0.146,0.13,d.fp.y/0.146);
    s.normal += UP*(0.16-0.55*lap)*d.detail;
    s.color *= 1.0-0.4*lap*d.detail;
  }
  // The stoop's doorway. (Called from here, not from stoop(): from there Metal lost the seed on the way, and every
  // stoop door came out green with nothing on it.)
  if (porch && part == 4u) { return door(d,s,d.p-vec2f(0.75,0),false); }
  if (porch) { return stoop(d,s,part,world); }
  if ((flags & INSIDE) != 0u) { return s; }
  if ((flags & CORNICE) != 0u && (below < clamp(0.36*d.h,1.0,1.6)+d.fp.y || d.n.y < -0.5)) {
    return cornice(d,f,s,select(below,0.87,d.n.y < -0.5));
  }
  if ((flags & PARAPET) != 0u && below < 1.0) {
    return ledge(s,d,band(below,-0.1,0.074,d.fp.y));
  }
  let period = vec2f(f.bay,d.h);
  let q = d.p/period;
  let cell = floor(q);
  let at = vec2f((fract(q.x)-0.5)*f.bay,fract(q.y)*d.h);
  let resolve = smoothstep(vec2f(1.55),vec2f(4.1),period/d.fp);
  let upper = d.p.y >= d.h;
  let chance = select(f.side,select(1.0,0.46,k == UTILITY),front);
  if (upper && max(resolve.x,resolve.y)==0.0) {
    // At this size all substructure has been filtered out. Keep the expected
    // glazing and lighting coverage without a per-bay room or any texture reads.
    let fill = f.width*f.height/(f.bay*d.h)*chance;
    let average = vec3f(0.038,0.048,0.057);
    s.color = mix(s.color,average,fill);
    s.rough = mix(s.rough,0.25,fill);
    // From a tower's top a pixel holds a room or several: some lit, some dark, never an even glimmer (nor does illumination make it one).
    let rooms = select(cell,floor(q/exp2(max(ceil(log2(d.fp/period)),vec2f(0.0)))),F.room.w>0.0);
    s.glow = illumination(k,rooms,d.seed,resolve)*fill*mix(0.019,0.098*(1.0+0.8*F.room.w),F.sun_color.w);
    return s;
  }
  if (!upper) {
    let retail = (flags & (RETAIL|SIGNS)) != 0u || k == STORE;
    let lobby = k == OFFICE || k == MIDCENTURY || k == TOWER || k == HOTEL || k == CONDO;
    if (front && (retail || lobby)) { return holiday_lobby(d,shopfront(d,s,!retail,k==LOFT,world),!retail,world); }
    s.color *= 0.69+0.31*smoothstep(0.39,0.52,d.p.y);
    s.color *= 1.0-0.26*band(d.p.y,0.39,0.453,d.fp.y);
    s = ledge(s,d,band(d.p.y,0.486,0.52,d.fp.y));
    if (front && (flags & STOOP) == 0u) {
      let wide = k >= PREWAR;
      let space = select(6.4,16.0,wide);
      let x = (fract(d.p.x/space)-0.5)*space;
      if (abs(x)<select(0.75,1.21,wide) && d.p.y<3.0) {
        return door(d,plain(f.trim,d.n,0.74),vec2f(x,d.p.y),wide);
      }
    }
    if (d.p.y < 0.0) { return s; }
  }
  let has = step(hash(vec2f(cell.x,d.seed*89.0)),chance);
  let present = mix(chance,has,resolve.x);
  if (k == OFFICE && !base) {
    let pier = mix(1.1/f.bay,band(at.x,-0.55,0.55,d.fp.x),resolve.x);
    s.color = mix(s.color,vec3f(0.082,0.071,0.06),pier*present);
  }
  if (k == LOFT && d.detail > 0.0) {
    let shaft = band(abs(at.x),1.082,1.4,d.fp.x);
    let cap = band(at.y,0.0,0.21,d.fp.y);
    s.normal += d.t*shaft*at.x*0.35;
    s.color *= 1.0+d.detail*(0.2*shaft+0.16*cap-0.3*band(at.y,0.21,0.31,d.fp.y));
  }
  if (f.system == CURTAIN) {
    let mullion = centered_stripes(q.x,0.058/f.bay,d.fp.x/f.bay);
    s.color = mix(f.wall,f.frame,mullion);
    s.rough = 0.26; s.metal = 0.32;
  }
  if (present > 0.0) { s = window(d,f,s,k,cell,at,resolve,present); }
  if (upper && has>0.5) { s = holiday_office(d,f,s,k,cell,at); }
  if (front && (flags & ESCAPE) != 0u && d.detail>0.0) { s = escape(d,f,s,below); }
  if (f.base > 0.0 && abs(d.p.y-f.base)<0.28) {
    let belt = d.p.y-f.base;
    s = coat(s,plain(f.trim,d.n,0.71),band(belt,-0.11,0.14,d.fp.y));
    s = ledge(s,d,band(belt,0.11,0.167,d.fp.y));
  }
  return s;
}

fn surface(v: V) -> Surface {
  let word = u32(v.code.x+0.5);
  let flags = word/64u;
  let kind = word%64u;
  let landmark = kind >= 16u;
  let seed = select(fract(v.code.y),0.67,landmark);
  let h = select(max(2.6,floor(modulo(v.code.y,64.0))*0.1),3.91,landmark);
  let n = normalize(v.normal);
  let dx = dpdx(v.uv); let dy = dpdy(v.uv);
  let fp = max(abs(dx)+abs(dy),vec2f(1e-4));
  let px = max(fp.x,fp.y);
  let t0 = normalize(vec3f(n.z,0,-n.x)+vec3f(1e-6,0,0));
  let t = select(t0,-t0,dot(dpdx(v.rel)*dx.x+dpdy(v.rel)*dy.x,t0)<0.0);
  let eye = vec2f(dot(-v.rel,t),-v.rel.y)/max(dot(-v.rel,n),0.16*length(v.rel));
  let sun = vec2f(dot(F.sun.xyz,t),F.sun.y)/max(0.12,dot(F.sun.xyz,n));
  let phone = F.quality.x < 0.5;
  let detail = visible(select(0.52,0.25,phone),px);
  let fine = visible(select(0.22,0.0,phone),px);
  var d = Face(v.uv,dx,dy,fp,px,n,t,eye,sun,h,seed,detail,fine,vec2f(0));
  if ((v.uv.y<h && (flags & FRONT)!=0u) || (flags & SIGNS)!=0u) {
    // The flat endpoint and interpolated point define the chord. Project one
    // radius onto it for half its length. Its arc measures the true frontage.
    let delta = v.frontage-v.endpoint;
    let axis = delta/max(length(delta),1e-9);
    let half_chord = clamp(-dot(v.endpoint,axis),0.0001,1.0);
    let radius = asin(half_chord)/0.025;
    let x = radius*length(delta)/half_chord;
    let forward = dot(axis,vec2f(-v.endpoint.y,v.endpoint.x))>0.0;
    d.frontage = vec2f(select(2.0*radius-x,x,forward),2.0*radius);
  }
  if (flags/FRONT_PART==1u && (flags & SIGNS)==0u) { d.frontage.y = clamp(v.wall.w/max(1e-6,v.wall.z),1.3,2.1); }
  if (((flags & ROOF) != 0u || n.y > 0.7) && flags < FRONT_PART) { return roof(d,v.world); }
  var k = select(kind,select(WALKUP,SLAB,seed>0.55),kind == 15u);
  if (landmark) {
    // The few authored landmark faces still in the city mesh use their own type IDs.
    switch kind {
      case 18u,19u,23u,29u,30u,36u,39u: { k = OFFICE; }
      case 26u,27u: { k = TOWER; }
      case 20u,21u,22u,24u,25u,28u,40u: {
        var metal = plain(vec3f(0.50,0.54,0.55),n,0.28); metal.metal = 0.78; return metal;
      }
      default: { return plain(vec3f(0.47,0.421,0.361),n,0.81); }
    }
  }
  if ((flags & SIGNS) != 0u) {
    let part = flags/FRONT_PART;
    if (part >= 2u) { return plaza(d,part,(flags & ROOF) != 0u,v.world); }
    // Facets on the curved corner above Duffy Square each carry their own
    // planar UV. Unwrap the surveyed cylinder as one continuous banner.
    var panel_width = 19.0;
    var angle_key = round(dot(d.n.xz,vec2f(8,17)));
    let corner = v.world.xz-vec2f(-17.55,-48.72);
    if (abs(length(corner)-11.18)<0.35 && abs(seed-0.11279)<0.0003) {
      d.p.x = (atan2(corner.x,corner.y)+0.05)*11.18;
      panel_width = 11.18*1.15;
      angle_key = 0.0;
      d.t = t0;
    } else if (d.frontage.y>5.98 && d.frontage.y<125.0 && abs(d.frontage.x-d.p.x)<0.1) {
      // The tile sets U=0 at the edge of wide screens. Preserve actual
      // metres when fitting complete columns so circular marks remain round.
      let width = d.frontage.y;
      panel_width = width/max(1.0,round(width/19.0));
      // U resets on each face, including on adjacent coplanar setbacks.
      let section = floor(width/3.71);
      angle_key += section;
      if (d.p.y<h) { d.seed = fract(seed+section*0.173); }
    }
    let limit = select(34.5+11.5*step(0.58,seed),150.0,part==1u);
    let full = min(limit,below_top(v)+v.uv.y-h);
    if (d.p.y>=h && d.p.y<h+full) {
      var screen = display(d,false,panel_width,max(1.0,full),angle_key);
      screen.open = 1.0-0.92*sat(v.wall.x)*(1.0-smoothstep(0.0,v.wall.y,v.uv.y));
      return screen;
    }
  }
  var f = build_style(k,flags,seed,h);
  if (landmark) {
    // Authored shafts have no FRONT flag. Their parameter stores width in
    // decimeters and two variant bits, including Flatiron's projecting cornice.
    f.side = 1.0;
    let width = floor(v.code.y/4.0)*0.1;
    if (width > 1.45 && k == OFFICE) {
      f.bay = width/max(1.0,round(width/2.04));
      f.width = 0.59*f.bay;
    }
    if (kind==29u && u32(v.code.y)%4u==1u) { return cornice(d,f,plain(f.wall,n,0.73),83.4-d.p.y); }
  }
  var s = facade(d,f,k,flags,select(below_top(v),1e4,(flags & SIGNS)!=0u),v.world);
  if (!landmark && (flags & SIGNS)==0u) { s = holiday_crown(d,f,k,s,below_top(v)); }
  if (kind == 29u) {
    let ledges = max(band(d.p.y,12.86,13.32,d.fp.y),band(d.p.y,71.0,71.54,d.fp.y));
    s = coat(s,plain(f.trim,d.n,0.68),ledges);
    s = ledge(s,d,max(band(d.p.y,13.32,13.41,d.fp.y),band(d.p.y,71.54,71.66,d.fp.y)));
  }
  if (!landmark) { s.open = 1.0-0.92*sat(v.wall.x)*(1.0-smoothstep(0.0,v.wall.y,v.uv.y)); }
  return s;
}
