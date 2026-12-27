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

struct Face {
  p: vec2f, dx: vec2f, dy: vec2f, fp: vec2f, px: f32,
  n: vec3f, t: vec3f, eye: vec2f, sun: vec2f, // tangent offsets per meter out from the wall
  h: f32, seed: f32, detail: f32, fine: f32,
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
  if (d.detail > 0.0) {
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
  let work = 0.085 + smoothstep(6.5,8.5,h)*(0.47*(1.0-smoothstep(17.0,19.5,h))+0.12*(1.0-smoothstep(19.5,23.0,h)));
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
  let odds = sat(share * select(0.7+0.6*row,select(0.44,2.12,row<0.33),office));
  let suite = vec2f(floor((cell.x+floor(row*2.0))/select(2.0,3.0+floor(seed*3.0),office)),cell.y)+seed*91.3;
  let on = smoothstep(hash(suite)-0.008,hash(suite)+0.008,odds);
  let c = hash(suite+19.7);
  var lamp = mix(vec3f(1,0.455,0.176),vec3f(1,0.793,0.535),c);
  if (office) { lamp = mix(vec3f(0.74,0.88,1.0),vec3f(1.0,0.79,0.61),c); }
  else if (c > 0.934) { lamp = vec3f(0.38,0.61,0.89); }
  let mean = select(vec3f(1,0.63,0.36),vec3f(0.88,0.86,0.79),office);
  let expected = mix(share,odds,resolve.y);
  return mix(mean*expected*0.67,lamp*on*(0.48+0.89*hash(cell+seed*57.0+71.7)),min(resolve.x,resolve.y));
}

// The glass is at z=0. Trace to the first wall, ceiling, floor or back of the room.
// Return the transmitted radiance multiplier, including blinds and light fixtures.
fn interior(d: Face, entry: vec2f, room: vec2f, id: f32, office: bool, shop: bool) -> vec3f {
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
    } else { value = vec3f(0.19,0.155,0.137); }
  } else {
    let x = select(hit.x+id,depth,depth < far);
    let y = hit.y+room.y*0.5;
    let door = band(x,1.1,2.05,aa.x)*band(y,0.0,2.18,aa.y);
    let picture = rect(vec2f(x-0.06,y-1.63),vec2f(0.49,0.34),aa);
    value *= 0.51+0.49*smoothstep(0.0,0.66,y);
    value *= 1.0-0.68*door-0.61*picture;
    if (shop) {
      let shelf = stripes(y*2.65,0.13,aa.y*2.65);
      value *= mix(vec3f(0.39,0.23,0.19),vec3f(1.05,0.94,0.73),hash(floor(vec2f(x*2.0,y*2.65))))*(1.0-0.8*shelf);
    }
  }
  // Furniture on a plane nearer the window. Shops get a display of colored packages.
  let front = entry-d.eye*select(1.65,0.78,shop);
  let slot = floor(front.x*2.6)+id*37.0;
  let item = hash(vec2f(slot,8));
  let shelf_top = select(0.88+0.48*id,0.7+item*0.86,shop);
  let block = band(front.y+room.y*0.5,0.0,shelf_top,aa.y)*step(0.8,depth)
            * select(band(front.x,-1.55,0.56,aa.x)*step(1.65,depth),1.0,shop);
  return mix(value,select(vec3f(0.14,0.115,0.1),vec3f(0.19+item*0.5,0.16+0.28*id,0.12+0.32*(1.0-item)),shop),block);
}
fn glazing(d: Face, k: u32, cell: vec2f, pane: vec2f, size: vec2f, radiance: vec3f,
           curtain: bool, shop: bool, sunlit: f32) -> Surface {
  let id = hash(cell+d.seed*57.0);
  let blind = hash(cell+d.seed*67.0+42.0);
  let office = k >= OFFICE && k <= TOWER;
  let local = pane/size;
  var room = vec3f(0.61);
  var shade = 0.0;
  if (d.detail > 0.0) {
    if (d.fine > 0.0) {
      let span = select(3.85,2.0*size.x,curtain);
      let offset = select(0.0,(modulo(cell.x,2.0)-0.5)*size.x,curtain);
      let at = pane+vec2f(offset,0);
      let mapped = interior(d,at,vec2f(max(span,size.x+0.12),max(d.h-0.11,size.y+0.03)),id,office,shop);
      room = mix(room,mapped,d.fine);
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
  let tint = mix(vec3f(0.024,0.039,0.045),vec3f(0.036,0.046,0.064),d.seed);
  let glass = tint*(0.51+0.59*room) + room*(shade*d.detail*0.084);
  let tilt = (vec2f(id,blind)-0.5)*select(0.011,0.023,curtain) + local*0.009;
  let n = normalize(d.n+(d.t*tilt.x+UP*tilt.y)*d.detail);
  var s = plain(glass*(0.41+0.59*sunlit),n,0.053+0.028*id*d.detail);
  s.kind = K_GLASS;
  s.glow = radiance*room;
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
  let fill = f.width*f.height/(f.bay*d.h);
  // Blend out the entire motif, including the decision about whether a bay is blank.
  let area = mix(fill,hole,resolved)*present;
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
    let glass = glazing(d,k,cell,seen,size,light,curtain,false,sun);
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
  pane.glow = vec3f(1,0.59,0.23)*(0.025+F.sun_color.w*0.215)*(0.45+0.54*sat(y/2.6));
  wood = coat(wood,pane,glass);
  let handle = band(leaf,0.052,0.084,d.fp.x)*band(y,0.84,1.27,d.fp.y);
  var brass = plain(vec3f(0.69,0.41,0.12),d.n,0.23); brass.metal = 0.83;
  let entry = coat(wood,brass,handle);
  var s = stone;
  s.color *= 1.0-0.39*band(p.y,2.56,2.72,d.fp.y)+0.16*band(p.y,2.72,2.82,d.fp.y);
  s.glow = vec3f(0.022,0.012,0.005)*F.sun_color.w*sat(1.0-abs(2.56-p.y));
  s = coat(s,entry,cut);
  return ledge(s,d,band(p.y,2.834,2.88,d.fp.y));
}
fn stoop(d: Face, stone: Surface, part: u32, world: vec3f) -> Surface {
  var s = stone;
  if (part == 4u) { return door(d,s,d.p-vec2f(0.75,0),false); }
  if (part == 1u) {
    let u = (d.p.y-1.2)/0.28;
    let nose = stripes(u-0.91,0.09,d.fp.y/0.28)*step(0.0,u);
    s.color *= 0.79+0.22*d.n.y+0.16*nose;
    let tread = smoothstep(0.59,0.88,abs(d.p.x-0.94)+0.12*noise(d.p*4.0));
    return ledge(s,d,snow_amount(d.n,world,1.0)*max(tread,nose));
  }
  let h = select(d.p.y+max(d.p.x-1.2,0.0)*0.679,d.p.y+0.05,part==5u);
  s.color *= 0.88+0.12*smoothstep(-1.0,0.25,h)-0.32*band(h,0.687,0.74,d.fp.y)+0.14*band(h,0.74,0.85,d.fp.y);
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
  let duct = (fract((d.p+12.0*d.seed)/vec2f(9.4,12.0))-0.5)*vec2f(9.4,12.0);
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

fn facade(d: Face, f: Style, k: u32, flags: u32, below: f32, world: vec3f) -> Surface {
  let front = (flags & FRONT) != 0u;
  let part = flags/FRONT_PART;
  let porch = part != 0u && (flags & SIGNS) == 0u;
  let base = d.p.y < f.base && f.base > 0.0;
  let layer = select(f.layer,M_STONE,base || porch);
  let tint = select(f.wall,f.trim,base || porch);
  var s = plain(tint,d.n,0.76);
  if (f.system != CURTAIN || porch) { s = stonework(d,f,layer,tint); }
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
  if (!upper) {
    let retail = (flags & (RETAIL|SIGNS)) != 0u || k == STORE;
    let lobby = k == OFFICE || k == MIDCENTURY || k == TOWER || k == HOTEL || k == CONDO;
    if (front && (retail || lobby)) { return shopfront(d,f,s,!retail); }
    s.color *= 0.69+0.31*smoothstep(0.39,0.52,d.p.y);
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
  let chance = select(f.side,select(1.0,0.46,k == UTILITY),front);
  let has = step(hash(vec2f(cell.x,d.seed*89.0)),chance);
  let present = mix(chance,has,resolve.x);
  if (k == OFFICE && !base) {
    let pier = band(abs(at.x),0.0,0.55,d.fp.x);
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
  let d = Face(v.uv,dx,dy,fp,px,n,t,eye,sun,h,seed,detail,fine);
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
  let f = build_style(k,flags,seed,h);
  var s = facade(d,f,k,flags,below_top(v),v.world);
  if (!landmark) { s.open = 1.0-0.92*sat(v.wall.x)*(1.0-smoothstep(0.0,v.wall.y,v.uv.y)); }
  return s;
}
// Each four-letter word is four 4x6 stencils, top row first. Reading direction
// follows the street even on walls whose U axis is reversed.
fn lettering(d: Face, xy: vec2f, height: f32, word: vec4u) -> f32 {
  let flip = sign(dot(cross(UP,d.n),d.t));
  let p = xy*vec2f(flip,-1.0)*(6.0/height) + vec2f(9.5,3.0);
  let fp = d.fp*(6.0/height);
  let extent = rect(p-vec2f(9.5,3.0),vec2f(9.5,3.0),fp);
  if (extent == 0.0) { return 0.0; }
  let column = min(3u,u32(p.x*0.2));
  let g = p - vec2f(f32(column)*5.0,0);
  let bit = 23u - min(5u,u32(g.y))*4u - min(3u,u32(g.x));
  let lit = f32((word[column]>>bit)&1u)*band(g.x,0.0,4.0,fp.x);
  return extent*mix(0.39,lit,visible(1.7,max(fp.x,fp.y)));
}

fn shopfront(d: Face, f: Style, wall: Surface, lobby: bool) -> Surface {
  let period = select(6.36,10.2,lobby);
  let id = floor(d.p.x/period);
  let r = hash(vec2f(id,613.0*d.seed));
  let b = hash(vec2f(id+0.25,72.0*d.seed));
  let x = d.p.x-(id+0.5)*period;
  let y = d.p.y;
  let width = 0.5*period-0.19;
  let top = d.h-select(0.68,0.32,lobby);
  let a = d.fp;
  let night = F.sun_color.w;
  let hour = F.sky_sun.w;
  let closed = !lobby && (hour>20.0+4.0*b || hour<6.0+3.0*b || r<0.065);
  let awning = !lobby && b<0.54 && top>2.46;
  let door_x = select(-1.68,0.0,lobby);
  let w = select(0.57,1.01,lobby);
  let leaf = abs(x-door_x);
  let entrance = leaf < w;
  var paint = mix(vec3f(0.023,0.035,0.039),vec3f(0.028,0.127,0.093),b);
  if (r > 0.57) { paint = select(vec3f(0.23,0.028,0.019),vec3f(0.018,0.043,0.104),b>0.55); }
  var s = plain(select(paint,IRON,lobby),d.n,0.48);
  if (y < top) {
    let bulk = select(0.36,0.095,entrance);
    let clear = band(y,bulk,top-0.077,a.y)*band(x,-width+0.076,width-0.076,a.x);
    let members = max(band(leaf,w-0.061,w+0.05,a.x),band(y,2.19,2.265,a.y));
    let vertical = select(centered_stripes((x-door_x-w)/1.59,0.036,a.x/1.59),
                          select(0.0,band(leaf,-0.1,0.047,a.x),lobby),entrance);
    let light = mix(vec3f(1,0.55,0.227),vec3f(0.86,0.93,1),r);
    let watt = select(0.24+0.32*b,0.134,lobby);
    let interior_light = light*watt*select(1.0,0.09,closed);
    let seen = vec2f(x,y-0.5*top)-d.eye*0.119;
    let glass = glazing(d,STORE,vec2f(id,1.0),seen,vec2f(2.0*width,top),interior_light,false,true,0.52);
    s = coat(s,glass,clear*(1.0-max(members,vertical)));
    let pull = band(leaf,0.089,0.126,a.x)*band(y,0.82,1.46,a.y);
    s = coat(s,plain(vec3f(0.58,0.53,0.42),d.n,0.26),pull);
    if (closed) {
      let ribs = stripes(y/0.083,0.25,a.y/0.083);
      let gap = stripes(y/0.083,0.41,a.y/0.083)*stripes(x/0.18,0.77,a.x/0.18);
      var gate = plain(vec3f(0.224,0.23,0.217)*(1.0-0.58*ribs),normalize(d.n+UP*ribs*0.36),0.47);
      gate.metal = 0.53;
      s = coat(s,gate,1.0-0.68*gap);
    }
  } else if (!lobby) {
    var word = vec4u(0xe9999eu,0xf8e88fu,0x88888fu,0xe4444eu); // DELI
    if (r > 0.32) { word = vec4u(0x788887u,0x699f99u,0xf8e888u,0xf8e88fu); } // CAFE
    if (r > 0.63) { word = vec4u(0x699996u,0xe99e88u,0xf8e88fu,0x9ddbb9u); } // OPEN
    let letters = lettering(d,vec2f(x,y-top-0.32),0.376,word);
    s.color += vec3f(0.72,0.68,0.56)*letters;
    s.glow = vec3f(1,0.79,0.51)*letters*select(0.57,0.044,closed);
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
  return ledge(s,d,mask.y*d.detail);
}
