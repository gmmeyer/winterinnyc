// The subway for quests.mjs: down the stairs, through the turnstile, onto a train, off again somewhere else; and the lady with the cake.
//   subway-keys, subway-touch   the whole errand from Times Square to 96th Street, with two stops between, a seat, and up into the street
//   subway-leave                leaves it, takes it up again, reloads between two stations, and once gets off without her
//   subway-30, subway-144       a ride at 30 and 144 frames a second; nobody gets onto the tracks
//   subway-change               from the red line to the yellow one at Times Square, a stop on it, and up
//   subway-home                 every plain visit begins at home: so it does after a reload down there; the quality changed, or the first
//                               morning again from the settings, down there; and the bike, all the while, stands where it was left
//   subway-end                  the whole line after midnight
// Waiting goes faster than real time: the page's clock is this file's (`fast`), the frames between are as long as ever.
const sleep = ms => new Promise(r => setTimeout(r, ms))
const STAIRS = { wall: [-2013.09, 5732.07, -0.62], times: [-157.24, 305.61, -2.07], 96: [1077.63, -3895.42, -2.06] }
const place = ([x, z, yaw], a) => [x + Math.cos(yaw) * a, z - Math.sin(yaw) * a]
/** In the page: frames 1/fps long, `speed` seconds of them a second. */
export function clock(fps) {
  const real = window.requestAnimationFrame.bind(window)
  let waiting = [], now = 0, owed = 0, last = 0, draw
  window.__speed = 1
  window.requestAnimationFrame = f => waiting.push(f)
  const beat = t => {
    real(beat)
    // (On a busy machine beats are rare: the time between them counts all the same. Only the last frame of a beat is drawn.)
    owed = Math.min(owed + Math.min(t - last, 400) * window.__speed, 1600); last = t
    now ||= t
    const gpu = window.winter?.gpu, step = 1000 / fps
    if (gpu && !draw) { draw = gpu.submit.bind(gpu); gpu.submit = list => { if (owed - step < step - .5) draw(list) } }
    for (; owed >= step - .5; owed -= step) { now += step; const calls = waiting; waiting = []; for (const f of calls) f(now) }
  }
  real(beat)
}

export async function subway(me, name, check) {
  const how = name.split('-')[1], fps = Number(how) || 60
  await me.page.evaluateOnNewDocument(clock, fps)
  const fast = n => me.page.evaluate(n => { window.__speed = n }, n)
  const mine = q => q.quests.find(k => k.name === 'The lady with the cake')
  const saved = async () => (await me.page.evaluate(() => localStorage.getItem('winter.quests') ?? '')).match(/subway:([\d,]+)/)?.[1].split(',').map(Number)
  const where = async () => { const p = await me.at(); return { ...p, x: p.x + 5000, y: p.y - 40 } }
  const walk = (x, z, near = .45) => me.walk(-5000 + x, z, near)
  const face = async (x, z) => { const p = await where(); await me.turn(Math.atan2(p.x - x, p.z - z)) }
  const key = async down => {
    if (!me.touch) return down ? me.page.keyboard.down('KeyW') : me.page.keyboard.up('KeyW')
    if (down) { await me.fingers('touchStart', [[168, 280, 1]]); await me.fingers('touchMove', [[168, 220, 1]]) } else await me.fingers('touchEnd', [])
  }
  const held = me.touch ? () => {} : k => me.page.keyboard.press(k)
  const load = async (at, more = '') => {
    const [x, z] = place(at, 4.3), yaw = Math.atan2(-Math.cos(at[2]), Math.sin(at[2])) * 180 / Math.PI + 180
    await me.load(`&walk&at=${x},0,${z},${yaw},-6${more}`)
    await me.page.waitForFunction(() => winter.settled(), { timeout: 60000, polling: 100 })
  }
  const down = async (platform = true) => {
    await me.offered('Down to the subway'); await me.picture('01_stairs'); await me.act()
    await me.until('below', async () => (await me.at()).x < -4000, 15000); await sleep(1300)
    check((await me.mode()) !== 'seat', `${name}: down there one is on foot (${await me.mode()})`)
    await walk(0, 73); await walk(0, 67.8, .3); await me.picture('02_turnstiles'); if (!platform) return; await walk(0, 63.5); await walk(0, 57.2, .4); await walk(0, 48.6)
    check(Math.abs((await where()).y) < .1, `${name}: through the turnstile and down on the platform`)
  }
  /** Leans toward the track until a train lets one in. */
  const board = async (side, z) => {
    await walk(side * 2.7, z, .25); await me.turn(-side * Math.PI / 2)
    await fast(5); await key(true)
    let edge = 0; const seen = []
    try { await me.until('aboard', async () => { const p = await where(); if (p.y < -.2) throw new Error('down on the tracks'); seen.push([Date.now(), Math.abs(p.x)]); if (process.env.WHERE) console.log(p.x.toFixed(2), p.z.toFixed(2)); return Math.abs(p.x) > 4.7 }, 80000) } finally { await key(false); await fast(1) }
    // (The last moments are the step through the door.)
    for (const [at, x] of seen) if (at < Date.now() - 1100) edge = Math.max(edge, x)
    check(edge < 3.75, `${name}: the edge holds whoever leans on it (${edge.toFixed(2)} m of 3.6)`)
  }
  const sit = async side => {
    // Along the aisle, looking to both sides.
    const z0 = (await where()).z
    for (const dz of [0, -1.6, 1.6, -3, 3]) {
      if (dz) await walk(side * 5, z0 + dz, .7)
      for (const to of [-Math.PI / 2, Math.PI / 2]) { await me.turn(to); await sleep(400); if ((await me.quest()).prompt === 'Sit down') { await me.act(); await sleep(500); return true } }
    }
    return false
  }
  /** To the nearest door, and out of it. */
  const alight = async side => {
    const z = (await where()).z, car = (Math.floor(z / 15.6 + 4) - 3.5) * 15.6, door = car + [-5, 0, 5].sort((a, b) => Math.abs(car + a - z) - Math.abs(car + b - z))[0]
    if (Math.abs(z - door) > .3) await walk(side * 5, door, .3)
    await face(side * 2.5, door); await key(true)
    await me.until('off the train', async () => Math.abs((await where()).x) < 3.1, 9000); await key(false)
  }
  const up = async () => {
    await walk(Math.sign((await where()).x) * 1.5, 47.4); await walk(0, 48.8); await walk(0, 57.4); await walk(0, 63.8, .3); await walk(0, 68.2); await walk(0, 73.2, .4)
    await me.turn(Math.PI); await key(true)
    await me.until('up in the street', async () => { const p = await where(); if (process.env.WHERE) console.log(p.x.toFixed(2), p.y.toFixed(2), p.z.toFixed(2)); return p.x > 1000 }, 25000); await key(false)
    await me.until('and free', async () => (await me.mode()) === 'walk' && !(await me.page.evaluate(() => winter.page().travelling)), 9000); await sleep(2600)
  }
  const out = async at => {
    const p = await me.at(), [x, z] = place(at, 3.4)
    check(Math.hypot(p.x - x, p.z - z) < 1 && p.y > 0, `${name}: on the sidewalk by those stairs (${Math.hypot(p.x - x, p.z - z).toFixed(1)} m off, ${p.y.toFixed(1)} m up)`)
    await me.picture('09_street'); await key(true); await sleep(2500); await key(false); await sleep(300)
    const q = await me.at(), d = Math.hypot(q.x - p.x, q.z - p.z); check(d > .7, `${name}: and walks on (${d.toFixed(1)} m)`)
  }
  const ask = async side => {
    await walk(side * 1.2, 45.2); await face(side * 1.5, 42.4)
    await me.offered('Talk to the woman with the cake', 9000); await me.picture('03_dolores'); await me.act()
    await me.until('she explains', q => /fog up/.test(q.say)); await sleep(800)
    await fast(4); await me.offered("I'll tell you", 12000); await fast(1); await me.act()
    const q = await me.until('it begins', q => mine(q).active && q.goal); check(/uptown|downtown/.test(q.goal), `${name}: "${q.goal}"`)
  }
  /** To the next stop: what she asks there. */
  const asked = async () => { await fast(5); const q = await me.until('she asks', q => q.use === 'Not yet' || q.use === 'This is your stop', 70000); await fast(1); return q }
  const end = async () => { check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`); await me.context.close() }

  if (fps !== 60) {
    await load(STAIRS.wall); await down()
    await board(1, 39); await me.picture('04_aboard'); await sleep(700)
    await fast(2)
    // Under way: nothing shakes one off one's feet.
    let far = 0, low = 0, a = await where()
    await me.until('the step through the door is done', async () => { const b = a; await sleep(500); a = await where(); return b !== a && Math.hypot(b.x - a.x, b.z - a.z) < .001 }, 9000)
    for (let k = 0; k < 40; k++) { const p = await where(); far = Math.max(far, Math.hypot(p.x - a.x, p.z - a.z)); low = Math.min(low, p.y); await sleep(100) }
    await fast(4)
    check(far < .05 && low > -.02, `${name}: standing in it one stays where one stands (${far.toFixed(3)} m, ${low.toFixed(3)} m)`)
    await me.until('the next stop', q => /This is Chambers/.test(q.say), 60000); await fast(1)
    await sleep(700); await alight(1)
    await up(); await out([-2002.46, 4731.33, -2.14]); return end()
  }
  if (how === 'change') {
    await load(STAIRS.times); await down(false); await walk(0, 63.4)
    // Round the two corners; past the second it's the yellow line's station, whose passage is on the other side.
    await walk(4, 58.3); await me.picture('03_way'); await walk(9.5, 58.3); await me.picture('04_passage'); await walk(12.5, 58.6); await walk(12.5, 60.6, .3); await key(true)
    await me.until('the other line', async () => (await where()).x < -8, 9000); await key(false)
    const p = await where(); check(Math.abs(p.y - 3.6) < .1, `${name}: round the corner, nothing jumps (${p.x.toFixed(1)}, ${p.y.toFixed(1)}, ${p.z.toFixed(1)})`)
    await walk(-12.4, 63.6); await me.picture('05_bend'); await walk(-8, 63.7); await me.picture('06_other'); await walk(-4, 63.6); await walk(0, 63); await walk(0, 57.2, .4); await walk(0, 48.6); await me.picture('07_platform')
    await board(1, 39); await fast(4); await me.until('57 St', q => /This is 57 St/.test(q.say), 60000); await fast(1); await sleep(900); await me.picture('08_train'); await alight(1)
    await up(); await out([363.98, -710.44, -.51]); return end()
  }
  if (how === 'home') {
    const page = me.page, bike = () => page.evaluate(() => { const { engine: e, game } = winter, p = e.blood_alloc(256, 16) >>> 0; try { e.game_facts(game, p, 25); return [...new Float32Array(e.memory.buffer, p, 25)].slice(20, 23) } finally { e.blood_free(p, 256) } })
    const come = async (go = true) => { if (go) await page.goto(`${page.url().split('?')[0]}?cover`); await page.waitForSelector('#walk:not([hidden])', { timeout: 60000 }); const said = await page.$eval('#walk', b => b.textContent); await page.click('#walk'); await sleep(1200); return said }
    /** As from the list, but to the top of some stairs. */
    const go = async at => {
      const [x, z] = place(at, 4.3); await page.evaluate((x, z, yaw) => { winter.input(8, 3, x, z); winter.input(8, 4, yaw, 0) }, x, z, Math.atan2(Math.cos(at[2]), -Math.sin(at[2])) * 180 / Math.PI)
      await sleep(1500); await page.waitForFunction(() => winter.settled() && !winter.page().travelling, { timeout: 60000 }); await sleep(800)
    }
    const away = a => { const [x, z] = place(STAIRS.wall, a); return [x + 5000, z] }
    /** From some docks uptown, and with it to the stairs. */
    const fetch = async () => { await page.evaluate(() => { winter.input(8, 3, 591.9, -2756.3); winter.input(8, 4, -119, 0) }); await sleep(1500); await page.waitForFunction(() => winter.settled(), { timeout: 60000 }); await me.offered('Unlock a bike'); await page.keyboard.press('KeyE'); await me.until('on a bike', async () => (await me.mode()) === 'bike') }
    const under = async ride => { if (ride) await fetch(); await go(STAIRS.wall); if (ride) { await page.keyboard.press('KeyE'); await sleep(1500); await walk(...away(3.8), .3) } const b = await bike(); await down(); await board(1, 39); await fast(3); await sleep(5000); await fast(1); return b }
    const indoors = async (what, far = 8) => { const p = await me.at(); check(Math.hypot(p.x - 655, p.z + 2679) < far && p.y > 15, `${name}: ${what}: at home (${p.x.toFixed(1)}, ${p.y.toFixed(1)}, ${p.z.toFixed(1)})`) }
    await me.load(); await page.evaluate(() => localStorage.setItem('winter.quests', 'story:1,1;subway:1,2,0,5,8,0,0,0'))
    check(/come in/.test(await come()), `${name}: a plain visit begins at home`); await indoors('at first')
    let q = await me.quest(); check(!mine(q).active && !q.goal && !q.prompt, `${name}: the errand that was on isn't there`)
    const left = await under(true), still = await bike(); check(Math.hypot(left[0] - still[0], left[2] - still[2]) < .1, `${name}: the bike stays at the top (${still.map(v => v.toFixed(1))})`)
    const [bx, bz] = place(STAIRS.wall, 0); check(Math.hypot(still[0] - bx, still[2] - bz) < 25, `${name}: by the stairs (${Math.hypot(still[0] - bx, still[2] - bz).toFixed(1)} m)`)
    // A reload under way.
    await page.reload(); check(/come in/.test(await come(false)), `${name}: reloaded under way, a visit like any other`); await indoors('after it')
    await page.keyboard.press('KeyV'); await sleep(600); await page.keyboard.press('KeyV'); await me.picture('01_home')
    const offered = () => page.evaluate(() => document.querySelector('#hint-bike').offsetParent !== null)
    check(!(await offered()), `${name}: indoors no bike is offered`)
    // The quality changed under way: in the street above.
    await under(); await page.evaluate(() => document.exitPointerLock()); await sleep(300); if (!(await page.evaluate(() => winter.page().open))) await page.keyboard.press('Escape'); await sleep(300)
    await Promise.all([page.waitForNavigation(), page.click('#quality input[value="medium"] + span')]); check(/walk/.test(await come(false)), `${name}: the quality changed under way: to the street`); await page.waitForFunction(() => winter.settled(), { timeout: 60000 }); await sleep(800)
    let p = await me.at(), near = Math.min(...[STAIRS.wall, [-2002.46, 4731.33, -2.14]].map(a => { const [x, z] = place(a, 3.3); return Math.hypot(p.x - x, p.z - z) }))
    check(near < 3 && p.y > 0 && p.y < 20, `${name}: by the stairs of a stop (${near.toFixed(1)} m off)`); await me.picture('02_street')
    // And the first morning again, from down there.
    await under(); await me.sheet(); await page.click('#again'); await page.waitForFunction(() => winter.page().story === 'bed' || winter.page().story === 'up', { timeout: 30000 }); await sleep(5200); await me.picture('03_morning')
    await indoors('the first morning again, in the bedroom', 17); q = await me.quest(); check(!/stop|Subway/.test(q.say), `${name}: nothing of the subway in it`)
    await page.keyboard.press('KeyX'); await page.waitForFunction(() => ['out', ''].includes(winter.page().story), { timeout: 30000 }); await sleep(2500); await indoors('out on the stoop'); p = await me.at(); await key(true); await sleep(1500); await key(false)
    const e = await me.at(); check(Math.hypot(e.x - p.x, e.z - p.z) > .5, `${name}: and off one goes`)
    // (Up the street, where E isn't the neighbor's.)
    await page.evaluate(() => winter.input(8, 3, 687, -2654.7)); await sleep(1500); await page.keyboard.press('KeyE'); q = await me.until('where there are bikes', q => q.aside); check(/^The nearest bikes/.test(q.aside), `${name}: "${q.aside}"`); check(await offered(), `${name}: and out here one is`); return end()
  }
  if (how === 'late') {
    // (For a look at one stop: STOP=8.30 is thirty seconds after leaving stop 8 uptown.)
    await load(STAIRS.wall, `&time=${process.env.TIME ?? 1.2}`); await me.page.evaluate(x => winter.input(8, 21, x, 1), Number(process.env.STOP ?? 8.3)); await sleep(500)
    await me.until('a stop', q => /This is/.test(q.say), 40000); await sleep(900); await alight(1); await up(); await me.picture('09_street'); return end()
  }
  if (how === 'end') {
    await load(STAIRS.wall, '&time=1.2'); await down(); await board(1, 28.4); check(await sit(1), `${name}: a seat`); await me.picture('04_seat')
    await fast(9); await me.until('125th Street', q => /This is 125 St/.test(q.say), 100000); await fast(1)
    await sleep(3500); const kept = await saved(); check(kept?.[5] === 1 && kept[6] === 1 && kept[7] === 1, `${name}: kept as "subway:${kept}"`)
    await fast(9); await me.until('and back downtown', q => /going back downtown/.test(q.say), 20000); await fast(4); await sleep(6000)
    const p = await where(); check(p.x < -4 && Math.abs(p.y) < .1 + .5, `${name}: over on the other track, still in the train (${p.x.toFixed(1)})`)
    await me.picture('05_back'); await me.until('116 St', q => /This is 116 St/.test(q.say), 40000); await fast(1); await sleep(900)
    check((await me.quest()).prompt === 'Stand up', `${name}: still sitting`); await me.act(); await sleep(500)
    await alight(-1)
    await up(); await out([3042.94, -4900.15, -2.07])
    await me.until('the album has all three', () => me.page.evaluate(() => [48, 49, 50].every(k => winter.album().days[k])), 25000)
    const days = await me.page.evaluate(() => winter.album().days); check(days[48] && days[49] && days[50], `${name}: three stamps`); return end()
  }

  await load(STAIRS.times)
  if (process.env.VIEW === 'third') await (me.touch ? me.page.tap('#b-view') : me.page.keyboard.press('KeyV'))
  let q = await me.quest(); check(!mine(q)?.met && !q.goal, `${name}: nothing of it before one has gone down`)
  await down(); await ask(1); await walk(1.4, 46); await board(1, 44)
  if (how === 'leave') {
    q = await me.until('she comes along', q => /Tell Winnie/.test(q.goal), 20000)
    await fast(4); await sleep(4500); await fast(1); await me.picture('04_between')
    const kept = await saved(); check(kept?.[1] === 2 && kept[2] === 0, `${name}: under way kept as "subway:${kept}"`)
    await me.page.reload(); await me.page.waitForSelector('#walk:not([hidden])', { timeout: 60000 }); await (me.touch ? me.page.tap('#walk') : me.page.click('#walk')); await sleep(2500)
    q = await me.quest(); const p = await me.at()
    check(p.x > -4000 && p.y > 0 && !mine(q).active && !q.goal, `${name}: after a reload between stations, on the street (${p.x.toFixed(0)}, ${p.y.toFixed(1)}, ${p.z.toFixed(0)}), "${mine(q).progress}"`)
    await load(STAIRS.times); await down(); await ask(1)
    await me.leave(); q = await me.until('it lets go', q => !mine(q).active && !q.goal); check(true, `${name}: left, "${mine(q).progress}"`)
    await sleep(600); await walk(1.2, 45.2); await face(1.5, 42.4); await me.offered("I'll tell you", 9000); await me.act(); await me.until('again', q => mine(q).active)
    await walk(1.4, 46); await board(1, 44); await me.until('she comes along', q => /Tell Winnie/.test(q.goal), 20000)
    await asked(); await me.act(); await alight(1)
    await fast(3); q = await me.until('she rides on', q => !mine(q).active && !q.goal, 12000); await fast(1); check(true, `${name}: she rides on: "${q.say.split('|')[1] ?? ''}"`)
    check((await saved())[1] === 0, `${name}: and is by the stairs another time`)
    return end()
  }
  q = await me.until('she comes along', q => /Tell Winnie/.test(q.goal), 20000); check(true, `${name}: "${q.goal}"`)
  const seat = await sit(1); check(seat, `${name}: a seat`); await sleep(700); await me.picture('04_seat')
  await fast(3); q = await me.until('a story', q => /^Winnie\|/.test(q.say), 20000); await fast(1); await me.picture('05_story')
  for (const stop of ['59 St', '72 St']) { q = await asked(); check(q.prompt === 'Not yet', `${name}: at ${stop} "${q.say.split('|')[1] ?? ''}"`); await me.act(); await sleep(400) }
  q = await asked(); check(q.prompt.startsWith('This is your stop'), `${name}: at 96 St`); await me.act(); await sleep(2600); await me.picture('06_cake')
  q = await me.until('it got there', q => !mine(q).active && mine(q).progress === 'Bernice got her cake', 9000); const kept = await saved(); check(kept[2] === 1 && kept[5] === 1, `${name}: kept as "subway:${kept}"`)
  if (seat) { await me.offered('Stand up'); await me.act(); await sleep(400) }
  await alight(1)
  await me.picture('07_platform')
  await me.until('some cake', q => q.use === 'Have some cake', 9000); await me.sip(); await sleep(900); await me.picture('08_bite'); await me.until('lemon', q => /Lemon/.test(q.say), 5000)
  await up(); await out(STAIRS[96]); await sleep(3500)
  check(await me.page.evaluate(() => winter.album().days[48] > 0), `${name}: a stamp for the ride`)
  await me.load(); q = await me.quest(); check(mine(q).met && !mine(q).active && mine(q).progress === 'Bernice got her cake', `${name}: remembered after a reload`)
  await end()
}
