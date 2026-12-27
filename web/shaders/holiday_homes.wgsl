// December in the windows of homes (building.wgsl's window and glazing call these): about a third of flats have
// something up, one choice for all of a flat's windows, fixed by the building's seed. Drawn on the glass, in meters
// from the window's middle; footprint-filtered like the wall around it. Phones only get wreaths and strings.
const DECO_NONE = 0u; const DECO_WREATH = 1u; const DECO_LIGHTS = 2u; const DECO_TREE = 3u;
const DECO_CANDLE = 4u; const DECO_PAPER = 5u; const DECO_MENORAH = 6u; const DECO_KINARA = 7u;

struct Deco { sort: u32, suite: vec2f, row: f32, one: bool }  // one: this is the flat's window for what a home has one of

fn holiday_flat(k: u32, cell: vec2f, seed: f32) -> Deco {
  // The same flats as illumination() lights.
  let row = hash(vec2f(cell.y,seed*293.0+11.0));
  let across = cell.x+floor(row*2.0);
  let suite = vec2f(floor(across/2.0),cell.y)+seed*91.3;
  var share = 0.0;
  switch k {
    case HOUSE, ROW: { share = 0.42; }
    case WALKUP: { share = 0.33; }
    case PREWAR: { share = 0.29; }
    case LOFT: { share = 0.23; }
    case SLAB, CONDO: { share = 0.2; }
    default: {}
  }
  var sort = DECO_NONE;
  if (hash(suite*1.37+5.1) < share) {
    let u = hash(suite*2.11+17.3);
    sort = DECO_WREATH;
    if (u > 0.23) { sort = DECO_LIGHTS; }
    if (u > 0.53) { sort = DECO_TREE; }
    if (u > 0.68) { sort = DECO_CANDLE; }
    if (u > 0.83) { sort = DECO_PAPER; }
    if (u > 0.92) { sort = DECO_MENORAH; }
    if (u > 0.965) { sort = DECO_KINARA; }
  }
  // A flat two windows wide has its tree or candelabrum in one of them.
  let one = modulo(across,2.0) == floor(hash(suite+3.7)*2.0);
  return Deco(sort,suite,row,one);
}
// A tree's window has its blind up.
fn holiday_open(k: u32, cell: vec2f, seed: f32) -> f32 {
  let h = holiday_flat(k,cell,seed);
  return select(0.0,1.0,h.sort == DECO_TREE && h.one && F.quality.x > 0.5);
}

fn fairy_color(i: f32, many: bool) -> vec3f {
  if (!many) { return vec3f(1.0,0.56,0.18); }
  switch u32(modulo(i,4.0)) {
    case 0u: { return vec3f(1.0,0.07,0.035); }
    case 1u: { return vec3f(0.06,0.75,0.16); }
    case 2u: { return vec3f(1.0,0.52,0.06); }
    default: { return vec3f(0.08,0.27,1.0); }
  }
}

// What's been put over the pane so far: its color and light, and how much of the pixel it covers.
struct Put { color: vec3f, glow: vec3f, cover: f32 }
fn put(p: Put, a: f32, color: vec3f, glow: vec3f) -> Put {
  let cover = a+p.cover*(1.0-a);
  let w = a/max(cover,1e-4);
  return Put(mix(p.color,color,w),mix(p.glow,glow,w),cover);
}

fn holiday_home(d: Face, k: u32, cell: vec2f, q: vec2f, half_size: vec2f, glass: Surface, resolved: f32) -> Surface {
  if (resolved*d.detail <= 0.0) { return glass; }
  let h = holiday_flat(k,cell,d.seed);
  if (h.sort == DECO_NONE) { return glass; }
  let phone = F.quality.x < 0.5;
  if (phone && h.sort != DECO_WREATH && h.sort != DECO_LIGHTS) { return glass; }
  let a = d.fp;
  // Lit while the flat is, and in most homes on a timer through the evening besides: a candle or a tree is
  // what one leaves on in a dark room.
  let hour = select(F.sky_sun.w,F.sky_sun.w+24.0,F.sky_sun.w < 6.0);
  let evening = smoothstep(16.2,16.9,hour)*(1.0-smoothstep(23.0,26.5,hour));
  let timed = select(0.6,0.88,h.sort >= DECO_TREE);
  let share = sat(occupied(k,false)*(0.57+0.86*hash(vec2f(d.seed*279.0,3))));
  let on = max(step(hash(h.suite),sat(share*(0.7+0.6*h.row))),
               step(hash(h.suite+41.0),timed)*evening);
  let power = on*mix(0.16,1.0,F.sun_color.w);
  let r = hash(h.suite+8.9);
  let t = F.cam.w;
  var p = Put(vec3f(0),vec3f(0),0.0);
  var add = vec3f(0);
  let sill = q.y+half_size.y-0.02;  // height above the foot of the glass

  if (h.sort == DECO_WREATH) {
    let radius = min(0.235,half_size.x*0.62);
    let w = q-vec2f(0,half_size.y*0.47);
    let l = length(w);
    let near = visible(0.09,d.px);
    var leaf = 0.5;
    if (!phone && l < radius*1.5) { leaf = mix(0.5,noise((w+h.suite)*37.0),near); }
    if (phone) { leaf = 0.5+0.4*sin(atan2(w.y,w.x)*13.0)*near; }
    // The ribbon it hangs by, then pine, berries and the bow.
    let ribbon = band(w.x,-0.014,0.014,a.x)*band(w.y,radius,half_size.y,a.y);
    let red = vec3f(0.5,0.016,0.012);
    p = put(p,ribbon,red,red*0.03*power);
    let ring = band(l,radius*(0.66-0.22*(leaf-0.5)),radius*(1.13+0.36*(leaf-0.5)),d.px);
    p = put(p,ring,vec3f(0.03,0.115,0.04)*(0.45+1.1*leaf),vec3f(0.001,0.005,0.001)*power);
    if (!phone) {
      let berry = ring*step(0.8,hash(floor((w+h.suite)*24.0)))*near;
      p = put(p,berry,red,red*0.05*power);
    }
    let b = vec2f(abs(w.x),w.y+radius*0.9);
    let loops = band(b.x,0.0,0.105,a.x)*band(abs(b.y),0.0,0.012+b.x*0.4,a.y);
    let tails = band(b.x-0.012+b.y*0.4,0.0,0.032,a.x)*band(b.y,-0.15,0.0,a.y);
    p = put(p,max(loops,tails),red,red*0.06*power);
    // Some have lights wound in.
    if (r > 0.7 && !phone) {
      let turn = atan2(w.y,w.x)*2.228;
      let bulb = length(vec2f((fract(turn)-0.5)*radius*0.45,l-radius*0.9));
      add += fairy_color(floor(turn),false)*power*2.4*mix(0.03*ring,band(bulb,-0.02,0.016,d.px),visible(0.1,d.px));
    }
  }

  if (h.sort == DECO_LIGHTS || (h.sort == DECO_TREE && !h.one)) {
    // Just inside the frame, sagging a little along the top.
    let inset = half_size-0.065;
    let off = inset-abs(q);
    let top = off.y < off.x && q.y > 0.0;
    let sag = select(0.0,0.035*abs(sin(q.x*7.0)),top);
    let edge = select(off.x,off.y-sag,off.y < off.x);
    let along = select(q.y,q.x,off.y < off.x)/0.125;
    let inside = step(-0.03,min(off.x,off.y));
    let wire = band(edge,-0.006,0.006,d.px)*inside;
    p = put(p,wire,vec3f(0.012,0.04,0.02),vec3f(0));
    let many = r < 0.4 && h.sort == DECO_LIGHTS;
    let i = floor(along)+select(0.0,2.0,off.y < off.x);
    let near = visible(0.125,d.px);
    var tint = fairy_color(i,many);
    if (many) { tint = mix(vec3f(0.53,0.36,0.18),tint,near); }
    var live = 1.0;
    if (hash(h.suite+29.0) < 0.22) {
      live = mix(0.72,0.45+0.55*sat(0.6+sin(t*(1.1+1.7*hash(vec2f(i,r)))+17.0*hash(vec2f(r,i)))),near);
    }
    let bulb = length(vec2f((fract(along)-0.5)*0.125,edge));
    let dot = band(bulb,-0.02,0.018,d.px)*inside;
    p = put(p,dot*near,tint*0.3,tint*power*live*2.6);
    let mean = 0.075*band(edge,-0.02,0.02,d.px)*inside;
    add += tint*power*live*mix(mean*2.6,exp(-38.0*bulb)*inside*0.2,near);
  }

  if (h.sort == DECO_TREE && h.one) {
    // It stands on the floor a way back from the glass, so it shifts against the window as one walks by.
    let at = q-d.eye*0.75;
    let tall = half_size.y*0.62+0.5*d.h*0.3;
    let up = sat((tall-at.y)/1.6);
    let x = at.x-(r-0.5)*half_size.x*0.5;
    let tier = fract((tall-at.y)*3.6);
    let near = visible(0.11,d.px);
    let needles = mix(0.5,noise(at*29.0),near);
    // Ragged edges, and each tier dark under the one above.
    let wide = min(0.5,half_size.x*1.05)*up*(0.72+0.42*tier)*(1.0+0.45*(needles-0.5));
    let tree = band(x,-wide,wide,a.x)*band(at.y,tall-1.7,tall,a.y);
    let pine = (0.4+1.2*needles)*mix(0.8,0.35+0.9*tier,near);
    p = put(p,tree,vec3f(0.013,0.052,0.022)*pine,vec3f(0.0015,0.006,0.0025)*pine*power);
    let g = vec2f(x+at.y*0.31,at.y)/0.16;
    let id = floor(g);
    let jitter = vec2f(hash(id+h.suite),hash(id+h.suite+9.1))*0.56+0.22;
    let bulb = length(fract(g)-jitter)*0.16;
    let hue = hash(id+3.3);
    let tint = mix(vec3f(0.8,0.4,0.18),fairy_color(floor(hue*4.0),r < 0.55),near);
    let live = 0.8+0.2*sin(t*(0.7+hue)+hue*40.0)*near;
    add += tint*power*live*tree*mix(0.08,2.2*band(bulb,-0.02,0.014,d.px)+0.05*exp(-60.0*bulb),near);
    let star = length(vec2f(x,at.y-tall-0.02));
    add += vec3f(1.0,0.72,0.25)*power*(2.6*band(star,-0.05,0.038,d.px)+0.3*exp(-30.0*star));
    p = put(p,band(star,-0.05,0.038,d.px),vec3f(0.5,0.32,0.07),vec3f(0));
  }

  if (h.sort == DECO_CANDLE) {
    let stick = band(q.x,-0.017,0.017,a.x)*band(sill,0.0,0.23,a.y);
    let foot = band(q.x,-0.052,0.052,a.x)*band(sill,0.0,0.035,a.y);
    p = put(p,max(stick,foot),vec3f(0.62,0.59,0.5),vec3f(0.09,0.06,0.03)*power);
    let flame = length(vec2f(q.x*1.7,sill-0.265));
    let bulb = band(flame,-0.05,0.036,d.px);
    p = put(p,bulb,vec3f(0.7,0.45,0.2),vec3f(0));
    add += vec3f(1.0,0.55,0.16)*power*(4.5*bulb+0.55*exp(-17.0*flame));
  }

  if (h.sort == DECO_PAPER) {
    let near = visible(0.1,d.px);
    let white = vec3f(0.62,0.64,0.66);
    if (r < 0.45) {   // a star lantern hung high
      let w = q-vec2f(0,half_size.y*0.48);
      let l = length(w);
      let radius = min(0.25,half_size.x*0.6);
      let ray = abs(cos(atan2(w.x,w.y)*4.0));
      let reach = radius*mix(0.62,0.4+0.6*ray*ray*ray*ray,near);
      let star = band(l,-0.1,reach,d.px);
      p = put(p,star,white,vec3f(1.5,0.95,0.42)*power*(1.0-1.6*l));
      p = put(p,band(w.x,-0.004,0.004,a.x)*band(w.y,0.0,half_size.y,a.y),vec3f(0.3),vec3f(0));
      add += vec3f(0.18,0.11,0.045)*power*exp(-9.0*max(l-radius,0.0))*near;
    } else {   // cut snowflakes, three to a pane
      var best = vec2f(9);
      var size = 0.1;
      for (var i = 0u; i < 3u; i++) {
        let j = vec2f(hash(h.suite+f32(i)*7.3),hash(h.suite+f32(i)*3.1+11.0));
        let w = q-half_size*vec2f((j.x-0.5)*1.1,0.64-0.52*f32(i)+0.14*j.y);
        if (length(w) < length(best)) { best = w; size = 0.08+0.04*j.y; }
      }
      let l = length(best);
      if (l < size*1.5) {
        let theta = modulo(atan2(best.y,best.x),1.047198)-0.523599;
        let w = vec2f(cos(theta),abs(sin(theta)))*l;
        let line = min(stroke(w,vec2f(0),vec2f(size,0)),
                       min(stroke(w,vec2f(size*0.5,0),vec2f(size*0.76,size*0.3)),abs(l-size*0.24)));
        let flake = mix(0.22*band(l,-0.1,size,d.px),band(line,-0.02,0.008,d.px),near);
        p = put(p,flake,white,glass.glow*0.45+white*0.02*power);
      }
    }
  }

  if ((h.sort == DECO_MENORAH || h.sort == DECO_KINARA) && h.one) {
    let kinara = h.sort == DECO_KINARA;
    let arms = select(4.0,3.0,kinara);
    let pitch = min(select(0.066,0.082,kinara),half_size.x/(arms+1.0));
    let i = clamp(round(q.x/pitch),-arms,arms);
    let x = q.x-i*pitch;
    // The candles' feet: a menorah's ninth stands above its eight.
    let low = select(0.115+select(0.0,0.05,i == 0.0),0.06+0.022*(arms-abs(i)),kinara);
    let tall = select(0.085,0.15,kinara);
    let brass = select(vec3f(0.55,0.35,0.09),vec3f(0.16,0.07,0.03),kinara);
    let span = band(q.x,-arms*pitch-0.015,arms*pitch+0.015,a.x);
    let base = max(band(q.x,-0.085,0.085,a.x)*band(sill,0.0,0.025,a.y),
                   band(q.x,-0.012,0.012,a.x)*band(sill,0.0,0.11,a.y));
    let bar = span*band(sill-select(0.0,0.022*(arms-abs(q.x)/pitch),kinara),0.045,0.065,a.y);
    let cup = band(x,-0.008,0.008,a.x)*band(sill,0.05,low,a.y)*span;
    p = put(p,max(base,max(bar,cup)),brass,brass*0.1*power);
    var wax = vec3f(0.6,0.62,0.68);
    if (kinara) {
      wax = select(vec3f(0.05,0.28,0.07),vec3f(0.55,0.02,0.015),i < 0.0);
      if (i == 0.0) { wax = vec3f(0.012); }
    }
    p = put(p,band(x,-0.009,0.009,a.x)*band(sill,low,low+tall,a.y)*span,wax,wax*0.1*power);
    let flame = length(vec2f(x*1.8,sill-low-tall-0.028));
    let lit = band(flame,-0.04,0.022,d.px)*span;
    p = put(p,lit,vec3f(0.6,0.35,0.12),vec3f(0));
    add += vec3f(1.0,0.52,0.13)*power*(3.8*lit+0.35*exp(-30.0*flame)*span);
  }

  var s = glass;
  let near = resolved*d.detail;
  let shade = 0.55+0.45*(1.0-F.sun_color.w);
  s = coat(s,Surface(p.color*shade,glass.normal,0.45,0.0,p.glow,glass.open,K_PLAIN),p.cover*near);
  s.glow += add*near;
  return s;
}
