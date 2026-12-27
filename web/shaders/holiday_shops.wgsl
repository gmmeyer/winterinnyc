// December in the shop windows: about every other shop has put something up, by what it sells. Its own file beside
// building.wgsl, whose shopfront() is the only caller. Everything is flat shapes a little way behind the glass (the
// eye's slant moves them), filtered by the pixel's footprint, and gone to an even warm light far off.

// What the sign-made kinds don't say: signed_shop() sends these for the flower and book shops.
const FLORIST = 10u; const BOOKS = 11u;

// Premultiplied paint over what's there.
fn hol_put(under: vec4f, color: vec3f, m: f32) -> vec4f { return under*(1.0-m)+vec4f(color*m,m); }
fn hol_disk(p: vec2f, r: f32, aa: f32) -> f32 { return band(length(p),-1.0,r,aa); }
// A five-pointed star of radius r, or with inner near r something like a flower head.
fn hol_star(p: vec2f, r: f32, inner: f32, points: f32, aa: f32) -> f32 {
  let turn = atan2(p.x,p.y)*points/6.2831853;
  let tip = 1.0-2.0*abs(fract(turn)-0.5);
  return band(length(p),-1.0,r*mix(1.0,inner,tip),aa);
}
// A tree of three skirts, `tall` high and standing on the origin.
fn hol_fir(p: vec2f, tall: f32, ragged: f32, aa: f32) -> f32 {
  let k = p.y/tall;
  let skirt = fract(clamp((k-0.14)/0.86,0.0,0.999)*3.0);
  let half_width = tall*(0.36*(1.0-k)+0.10*(1.0-skirt)*(1.0-0.5*k))+ragged;
  let crown = band(abs(p.x),-1.0,half_width,aa)*band(p.y,0.14*tall,tall,aa);
  return max(crown,band(abs(p.x),-1.0,0.045*tall,aa)*band(p.y,0.0,0.16*tall,aa));
}
// A wreath round the origin: needles, berries and a red bow.
fn hol_wreath(p: vec2f, radius: f32, leaf: f32, aa: f32) -> vec4f {
  let r = length(p);
  var out = vec4f(0);
  if (r > radius*1.6) { return out; }
  let needles = vec3f(0.028,0.115,0.043)*(0.35+1.2*leaf);
  out = hol_put(out,needles,band(r,radius*(0.62-0.2*leaf),radius*(1.02+0.22*leaf),aa));
  let dot_at = vec2f(fract(atan2(p.y,p.x)*1.11)-0.5,(r-radius*0.82)*9.0);
  out = hol_put(out,vec3f(0.55,0.025,0.012),hol_disk(dot_at,0.17,aa*9.0)*visible(0.05,aa));
  let bow = vec2f(abs(p.x),p.y+radius*0.82);
  let loop_shape = band(bow.x,0.0,radius*0.5,aa)*band(abs(bow.y),-1.0,bow.x*0.55,aa);
  let tail = band(bow.x-0.35*max(-bow.y,0.0),0.0,radius*0.16,aa)*band(bow.y,-radius*0.6,0.0,aa);
  return hol_put(out,vec3f(0.5,0.018,0.014),max(loop_shape,tail));
}

struct Holiday {
  x0: f32, x1: f32,       // the wide window beside the door (m along the front, from its middle)
  width: f32, door: f32, leaf: f32, // half the front, the door's middle and half width
  top: f32, line: f32,    // the front's head, and the lowest thing over the glass (an awning's edge)
  glass: f32,             // how much of this pixel is clear glass
}

fn holiday_shop(d: Face, s: Surface, p: vec2f, at: Holiday, store: u32, id: f32) -> Surface {
  // Golden ratio steps along the street, so one shop's choice is unlike the next one's.
  let chosen = fract(id*0.618034+d.seed*13.7);
  if (chosen > 0.56 && store != FLORIST) { return s; }
  let v = fract(id*0.754877+d.seed*5.3);
  let w = fract(id*0.569840+d.seed*9.1);
  let night = F.sun_color.w;
  let phone = F.quality.x < 0.5;
  var out = s;
  let warm = vec3f(1.0,0.56,0.2);
  // After dark the window warms whatever stands round it.
  let near_glass = exp(-2.2*max(0.0,p.y-0.36))*0.6+0.4;
  out.glow += warm*0.014*night*near_glass*(1.0-at.glass);
  let near = visible(0.34,d.px);
  // The lowest edge the decorations hang from, sagging between hooks.
  let hung = at.line-0.10-0.085*abs(sin(p.x*2.45+v*6.0));
  // Not every table's window alike: garland and a wreath, garland with red bows, or only the lights.
  let tables = store==DINER || store==BAR;
  let garland = (tables && v<0.72) || store==BANK || store==FLORIST || (store==DELI && w<0.25);
  let colored = !garland && (store==DELI || store==LAUNDRY || store==SALON || (store==PHARMACY && v<0.5));
  let leaf = select(0.5,noise(p*47.0),near>0.0 && !phone);
  if (garland) {
    // Over the head of the front and down both sides.
    let top_run = band(abs(p.y-hung),-1.0,0.045+0.075*leaf,d.fp.y);
    let sides = band(at.width-abs(p.x),-0.04,0.05+0.085*leaf,d.fp.x)*band(p.y,0.36+0.5*v,at.line-0.1,d.fp.y);
    let pine = max(top_run,sides);
    var needles = plain(vec3f(0.024,0.105,0.04)*(0.3+1.25*leaf),d.n,0.86);
    needles.open = s.open;
    out = coat(out,needles,pine);
    if (tables && v>0.4) {
      let bow = vec2f(modulo(p.x,1.24)-0.62,p.y-hung+0.02);
      let knot = band(abs(bow.y),-1.0,abs(bow.x)*0.7,d.fp.y)*band(abs(bow.x),-1.0,0.085,d.fp.x);
      let tails = band(abs(abs(bow.x)-0.035+0.2*bow.y),-1.0,0.018,d.fp.x)*band(bow.y,-0.17,0.0,d.fp.y);
      out.color = mix(out.color,vec3f(0.45,0.012,0.012),max(knot,tails)*near);
    }
  }
  // A wire of small bulbs: along the head, and round the sides where there's garland.
  let side = at.width-abs(p.x);
  let on_side = garland && side < 0.2 && p.y < hung-0.08 && p.y > 0.42+0.5*v;
  let run = select(p.x,p.y,on_side)/0.155;
  let off = select(p.y-hung,side-0.06,on_side);
  if (garland || colored || tables || v<0.55) {
    let turn = modulo(floor(run),4.0);
    var bulb_color = vec3f(1.0,0.62,0.24);
    if (colored) {
      bulb_color = select(select(vec3f(0.05,0.32,1.0),vec3f(0.06,0.9,0.14),turn<3.0),
                          select(vec3f(1.0,0.05,0.025),vec3f(1.0,0.55,0.05),turn>0.5),turn<2.0);
    }
    let fine = visible(0.155,d.px);
    let bulb = length(vec2f((fract(run)-0.5)*0.155,off));
    let dots = hol_disk(vec2f(bulb,0),0.019,d.px)*3.4+0.3*exp(-38.0*bulb);
    // Far off the string is one soft line of the same light.
    let mean = band(abs(off),-1.0,0.035,d.fp.y)*0.22;
    let shine = mix(mean,dots,fine)*(0.55+0.45*night);
    let mean_color = select(bulb_color,vec3f(0.55,0.45,0.3),colored && fine<1.0);
    out.glow += mix(mean_color,bulb_color,fine)*shine;
    // The wire itself, by day.
    out.color *= 1.0-0.6*band(abs(off),-1.0,0.006,d.fp.y)*near;
  }
  if (((tables && (v<0.4 || (v>0.72 && w>0.5))) || store==BANK || store==FLORIST) && near>0.0) {
    let wreath = hol_wreath(p-vec2f(at.door,min(1.71,at.line-0.5)),0.19,leaf,d.px);
    out.color = out.color*(1.0-wreath.a)+wreath.rgb;
    out.glow *= 1.0-wreath.a;
  }
  // Behind the glass. Far off only the window's added warmth is left.
  if (at.glass <= 0.0) { return out; }
  let len = at.x1-at.x0;
  let display = len>0.5 && (store==BAKERY || store==PHARMACY || store==CLOTHES || store==FLORIST || store==BOOKS);
  if (display) { out.glow += warm*at.glass*0.016*(0.4+night)*exp(-2.6*max(0.0,p.y-0.6))*(1.0-near); }
  if (d.px > 0.19) { return out; }
  var paint = vec4f(0);
  var lamp = vec3f(0);
  var frost = 0.0;
  let e = d.eye*select(1.0,0.0,phone);
  let q = p-e*0.24;
  if (display && q.y<2.1 && q.x>at.x0-0.02 && q.x<at.x1+0.02) {
    // A raised floor to the window, dressed in red, green or white.
    let floor_y = 0.64;
    var cloth = select(vec3f(0.3,0.016,0.018),vec3f(0.016,0.09,0.05),w>0.62);
    if (store==CLOTHES) { cloth = vec3f(0.3,0.36,0.47); }
    let folds = select(0.8+0.2*sin(q.x*31.0)*visible(0.2,d.px),1.0,store==CLOTHES);
    paint = hol_put(paint,cloth*folds,band(q.y,0.36,floor_y,d.fp.y));
    paint = hol_put(paint,select(vec3f(0.55,0.44,0.26),cloth,store==CLOTHES),band(q.y,floor_y-0.025,floor_y,d.fp.y));
    let y = q.y-floor_y;
    let along = q.x-at.x0;
    switch store {
      case BAKERY: {
        // Gingerbread houses with iced roofs and lit windows, cookies between.
        let n = max(1.0,floor(len/1.05));
        let pitch = len/n;
        let k = floor(along/pitch);
        let u = along-(k+0.5)*pitch;
        let tall = hash(vec2f(k,id))*0.12;
        let half_width = min(0.24,pitch*0.3);
        let house = vec2f(u+pitch*0.13,y);
        let wall_top = 0.3+tall;
        let gingerbread = vec3f(0.30,0.125,0.038);
        let body = band(abs(house.x),-1.0,half_width,d.fp.x)*band(house.y,0.0,wall_top,d.fp.y);
        paint = hol_put(paint,gingerbread,body);
        let slope = wall_top+0.22-abs(house.x)*0.8;
        let roof = band(house.y,wall_top,slope,d.fp.y)*band(abs(house.x),-1.0,half_width+0.05,d.fp.x);
        paint = hol_put(paint,gingerbread*0.62,roof);
        let drip = 0.022*sin(house.x*85.0)*visible(0.07,d.px);
        let icing = band(house.y,slope-0.042+drip,slope+0.012,d.fp.y)*band(abs(house.x),-1.0,half_width+0.06,d.fp.x);
        paint = hol_put(paint,vec3f(0.86,0.87,0.9),icing);
        let pane = rect(vec2f(abs(house.x)-half_width*0.52,house.y-wall_top*0.62),vec2f(0.045,0.05),d.fp);
        paint = hol_put(paint,vec3f(0.9,0.55,0.16),pane);
        lamp += warm*pane*(0.25+0.6*night);
        paint = hol_put(paint,vec3f(0.1,0.03,0.012),rect(vec2f(house.x,house.y-0.085),vec2f(0.045,0.085),d.fp));
        let cookie = vec2f(u-pitch*0.29,y-0.1);
        let star = hol_star(cookie,0.1,0.55,5.0,d.px);
        paint = hol_put(paint,vec3f(0.5,0.24,0.07),star);
        paint = hol_put(paint,vec3f(0.85,0.85,0.88),hol_disk(cookie,0.025,d.px));
        let round_one = vec2f(u-pitch*0.41,y-0.065);
        paint = hol_put(paint,vec3f(0.5,0.24,0.07),hol_disk(round_one,0.065,d.px));
        paint = hol_put(paint,vec3f(0.6,0.03,0.02),hol_disk(round_one,0.026,d.px));
      }
      case PHARMACY: {
        // Parcels, big ones behind small, and a toy train going by in front.
        for (var row = 0; row < 2; row++) {
          let pitch = select(0.46,0.62,row==0);
          let shift = select(0.19,0.0,row==0);
          let k = floor((along-shift)/pitch);
          let h = hash(vec2f(k,id+f32(row)*7.0));
          let g = hash(vec2f(k+31.0,id+f32(row)*7.0));
          let u = along-shift-(k+0.5)*pitch;
          let size = select(vec2f(0.12+0.05*h,0.14+0.1*g),vec2f(0.17+0.07*h,0.25+0.22*g),row==0);
          let inside = band((k+0.5)*pitch+shift,size.x,len-size.x,0.01);
          let box = rect(vec2f(u,y-size.y*0.5),vec2f(size.x,size.y*0.5),d.fp)*inside;
          var color = select(vec3f(0.5,0.03,0.025),vec3f(0.025,0.2,0.09),h>0.36);
          if (h>0.68) { color = select(vec3f(0.035,0.09,0.36),vec3f(0.75,0.55,0.18),g>0.5); }
          paint = hol_put(paint,color*(0.86+0.28*u/size.x*0.5),box);
          let ribbon = max(band(abs(u),-1.0,0.022,d.fp.x),band(abs(y-size.y*0.62),-1.0,0.018,d.fp.y));
          let bow = hol_disk(vec2f(abs(u)-0.035,(y-size.y-0.022)*1.5),0.038,d.px)*inside;
          paint = hol_put(paint,select(vec3f(0.82,0.66,0.3),vec3f(0.86,0.87,0.9),g>0.45),max(box*ribbon,bow));
        }
        // The engine and two cars, round and round.
        let run_x = modulo(q.x-at.x0-F.cam.w*0.22*select(1.0,0.0,phone),len+1.1)-0.55;
        let ty = q.y-0.46;
        paint = hol_put(paint,vec3f(0.12),band(abs(ty+0.012),-1.0,0.008,d.fp.y));
        let cars = band(run_x,-0.5,0.08,d.fp.x);
        let car_u = modulo(run_x,0.2)-0.1;
        let car = band(abs(car_u),-1.0,0.082,d.fp.x)*band(ty,0.035,0.115,d.fp.y)*cars;
        paint = hol_put(paint,select(vec3f(0.55,0.34,0.03),vec3f(0.03,0.2,0.42),run_x < -0.2),car);
        let engine = band(run_x,0.1,0.34,d.fp.x)*band(ty,0.035,0.105,d.fp.y);
        let cab = band(run_x,0.1,0.18,d.fp.x)*band(ty,0.105,0.19,d.fp.y);
        let stack = band(run_x,0.27,0.305,d.fp.x)*band(ty,0.105,0.165,d.fp.y);
        paint = hol_put(paint,vec3f(0.4,0.02,0.015),max(engine,max(cab,stack)));
        let wheel = hol_disk(vec2f(modulo(run_x+0.03,0.1)-0.05,ty-0.026),0.028,d.px)*band(run_x,-0.48,0.34,d.fp.x);
        paint = hol_put(paint,vec3f(0.015),wheel);
      }
      case CLOTHES: {
        // A small lit tree on drifts of cotton.
        let tall = min(1.5,at.line-0.86);
        let tx = select(at.x0+len*0.5,at.x0+len*(0.25+0.5*w),len>1.6);
        let tree = vec2f(q.x-tx,y-0.02);
        let needles = select(0.0,noise(q*38.0)-0.5,near>0.0);
        let fir = hol_fir(tree,tall,0.045*needles,d.px);
        paint = hol_put(paint,vec3f(0.024,0.11,0.05)*(1.0+1.1*needles),fir);
        let grid = vec2f(tree.x/0.13+0.5*floor(tree.y/0.14),tree.y/0.14);
        let cell = floor(grid);
        let h = hash(cell+id*3.0);
        let dot_at = (fract(grid)-0.5)*vec2f(0.13,0.14);
        let light = mix(0.11,hol_disk(dot_at,0.019,d.px)*step(0.28,h)*1.0,visible(0.09,d.px))*fir;
        let hue = select(vec3f(1.0,0.62,0.22),select(vec3f(0.08,0.35,1.0),vec3f(1.0,0.05,0.03),h>0.64),h>0.45 && v>0.5);
        paint = hol_put(paint,hue*0.6,light);
        lamp += hue*light*(1.3+1.2*night);
        let star = hol_star(tree-vec2f(0,tall+0.04),0.085,0.45,5.0,d.px);
        paint = hol_put(paint,vec3f(0.85,0.62,0.16),star);
        lamp += warm*star*(0.5+1.4*night);
        // Two small ones and a parcel or two beside it.
        let beside = vec2f(abs(q.x-tx)-tall*0.62,y);
        paint = hol_put(paint,vec3f(0.55,0.03,0.03),rect(beside-vec2f(0,0.085),vec2f(0.1,0.085),d.fp));
        paint = hol_put(paint,vec3f(0.82,0.66,0.3),rect(beside-vec2f(0,0.085),vec2f(0.017,0.085),d.fp));
        let drift = 0.04+0.13*noise(vec2f(q.x*4.3,id))*noise(vec2f(q.x*1.7,id+9.0))+0.03*noise(vec2f(q.x*19.0,id));
        paint = hol_put(paint,vec3f(0.88,0.9,0.94),band(y,-0.03,drift+0.018*needles,d.fp.y));
      }
      case FLORIST: {
        // Poinsettias in gold pots, and wreaths hung over them.
        let n = max(1.0,floor(len/0.46));
        let pitch = len/n;
        let k = floor(along/pitch);
        let h = hash(vec2f(k,id));
        let u = along-(k+0.5)*pitch;
        let up = 0.2*modulo(k,2.0);
        paint = hol_put(paint,vec3f(0.03,0.1,0.05),band(abs(u),-1.0,0.022,d.fp.x)*band(y,0.0,up,d.fp.y));
        let pot = band(abs(u),-1.0,0.085+0.14*(y-up),d.fp.x)*band(y,up,up+0.17,d.fp.y);
        paint = hol_put(paint,vec3f(0.55,0.36,0.1),pot);
        let head = vec2f(u,(y-up-0.27)*1.25);
        paint = hol_put(paint,vec3f(0.022,0.12,0.035),hol_star(head+vec2f(0,0.045),0.2,0.45,5.0,d.px));
        let red = select(vec3f(0.62,0.012,0.016),vec3f(0.74,0.62,0.5),h>0.82);
        paint = hol_put(paint,red,hol_star(head,0.165,0.38,6.0,d.px));
        paint = hol_put(paint,red*1.4,hol_star(head.yx,0.095,0.42,5.0,d.px));
        paint = hol_put(paint,vec3f(0.8,0.6,0.08),hol_disk(head,0.024,d.px));
        let hang = max(1.0,floor(len/0.95));
        let ring = vec2f(modulo(along,len/hang)-0.5*len/hang,q.y-min(1.75,at.line-0.55));
        let wreath = hol_wreath(ring,0.22,leaf,d.px);
        paint = paint*(1.0-wreath.a)+wreath;
        paint = hol_put(paint,vec3f(0.5,0.018,0.014),band(abs(ring.x),-1.0,0.009,d.fp.x)*band(ring.y,0.2,at.line,d.fp.y));
      }
      default: {
        // Books: stacks and open covers, and a paper star hung alight above.
        let pitch = 0.5;
        let k = floor(along/pitch);
        let u = along-(k+0.5)*pitch;
        let books = 2.0+floor(3.0*hash(vec2f(k,id)));
        let layer = floor(y/0.07);
        let h = hash(vec2f(k*7.0+layer,id));
        let stack = band(u-0.05*(h-0.5),-0.14-0.04*h,0.13+0.04*h,d.fp.x)*band(y,0.0,books*0.07,d.fp.y)
                  * (1.0-0.6*band(fract(y/0.07),0.0,0.12,d.fp.y/0.07));
        var color = select(vec3f(0.36,0.035,0.03),vec3f(0.02,0.11,0.16),h>0.4);
        if (h>0.72) { color = vec3f(0.62,0.46,0.22); }
        paint = hol_put(paint,color,stack);
        let cx = at.x0+len*0.5;
        let hub = vec2f(q.x-cx,q.y-min(1.68,at.line-0.55));
        paint = hol_put(paint,vec3f(0.1),band(abs(hub.x),-1.0,0.006,d.fp.x)*band(hub.y,0.0,at.line,d.fp.y));
        let star = hol_star(hub,0.36,0.42,5.0,d.px);
        paint = hol_put(paint,vec3f(0.9,0.66,0.24),star);
        lamp += warm*(star*(0.35+0.8*night)*(1.25-2.2*length(hub))+0.09*night*exp(-5.0*length(hub)));
      }
    }
  }
  // Paper snowflakes taped up inside.
  let flakes = store==DELI || store==CLEANERS || store==SALON || store==LAUNDRY || (store==PHARMACY && v>0.6) || (tables && v>0.72 && w<=0.5);
  if (flakes && near>0.0 && !phone) {
    let k = floor(p.x/0.47);
    let h = hash(vec2f(k,id*2.3));
    let g = hash(vec2f(k+17.0,id));
    let c = vec2f((k+0.5+0.3*(g-0.5))*0.47,min(at.line-0.42,2.1)-0.42*h-0.2*modulo(k,2.0));
    let off_c = p-c;
    let size = 0.1+0.065*g;
    let r = length(off_c);
    if (r<size*1.1 && h<0.85) {
      let sector = abs(fract(atan2(off_c.y,off_c.x)*0.95493+h)-0.5)*1.0472;
      let a = r*vec2f(cos(sector),sin(sector));
      let arm = band(a.y,-0.01,0.01,d.px)*band(r,-1.0,size,d.px);
      let barbs = band(abs(a.y-(a.x-size*0.52)*0.9),-1.0,0.009,d.px)*band(a.x,size*0.5,size*0.82,d.px);
      let inner = band(abs(a.y-(a.x-size*0.24)*0.9),-1.0,0.008,d.px)*band(a.x,size*0.22,size*0.46,d.px);
      paint = hol_put(paint,vec3f(0.9,0.93,0.98),max(arm,max(barbs,inner))*near);
    }
  }
  // Snow sprayed into the corners of the panes.
  if (w<0.36 && near>0.0 && !phone) {
    let shop_window = abs(p.x-at.door)>at.leaf;
    let pane = modulo(p.x-at.door-at.leaf,1.59);
    let corner = vec2f(min(pane,1.59-pane),min(p.y-0.37,at.line-0.06-p.y));
    let low = select(0.8,0.85,p.y<1.2);
    // A soft spray, thick in the very corner and breaking into specks.
    let drift = 0.27*low-length(corner*vec2f(0.75,1.25))+0.09*(noise(p*9.0)-0.5);
    let speck = mix(0.65,smoothstep(0.25,0.75,noise(p*90.0)),visible(0.03,d.px));
    let dense = smoothstep(0.0,0.17,drift);
    frost = sat(mix(speck*smoothstep(-0.1,0.02,drift)*0.55,0.8,dense))*select(0.0,1.0,shop_window)*near;
  }
  // Now and then a menorah on a little stand near the far end.
  if (w>0.8 && !phone && len>1.1 && store!=BAKERY && store!=FLORIST && near>0.0) {
    let m = p-e*0.12-vec2f(at.x1-0.34,0.93);
    if (abs(m.x)<0.33 && abs(m.y)<0.42) {
      let r = length(vec2f(m.x,m.y-0.2));
      var arms = 0.0;
      for (var k = 1; k <= 4; k++) { arms = max(arms,band(abs(r-0.06*f32(k)),-1.0,0.009,d.px)); }
      arms *= band(m.y,-1.0,0.2,d.fp.y);
      let stem = band(abs(m.x),-1.0,0.012,d.fp.x)*band(m.y,-0.14,0.24,d.fp.y);
      let foot = band(abs(m.x),-1.0,0.11+min(0.0,-0.14-m.y)*0.5,d.fp.x)*band(m.y,-0.17,-0.13,d.fp.y);
      paint = hol_put(paint,vec3f(0.1,0.06,0.03),band(abs(m.x),-1.0,0.24,d.fp.x)*band(m.y,-0.42,-0.17,d.fp.y));
      paint = hol_put(paint,vec3f(0.8,0.62,0.24),max(arms,max(stem,foot)));
      let i = clamp(floor(m.x/0.06+0.5),-4.0,4.0);
      let wick = vec2f(m.x-i*0.06,m.y-select(0.2,0.24,i==0.0));
      let candle = band(abs(wick.x),-1.0,0.008,d.fp.x)*band(wick.y,0.0,0.065,d.fp.y);
      paint = hol_put(paint,vec3f(0.55,0.66,0.85),candle);
      let flame = hol_disk((wick-vec2f(0,0.085))*vec2f(1.7,1),0.019,d.px);
      lamp += vec3f(3.6,1.7,0.45)*flame+warm*0.1*night*exp(-22.0*length(wick-vec2f(0,0.085)));
    }
  }
  let m = at.glass;
  let lit = mix(0.34,0.24,night);
  out.color = out.color*(1.0-paint.a*m)+paint.rgb*0.3*m;
  out.glow = out.glow*(1.0-paint.a*m)+(paint.rgb*lit+lamp)*m;
  out.rough = mix(out.rough,0.55,frost*m);
  out.color = mix(out.color,vec3f(0.62,0.65,0.7),frost*m);
  out.glow = mix(out.glow,vec3f(0.11,0.12,0.14)*mix(1.0,0.5,night),frost*m);
  return out;
}
