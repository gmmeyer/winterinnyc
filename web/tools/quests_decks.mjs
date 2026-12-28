// Up top, for quests.mjs: the three observation decks as a visitor would do them, from their street doors and back down.
// decks-empire: Augie's three things, by keys. decks-trade: Marisol's flashlight. decks-edge: June and her beam. decks-touch: the terrace by
// thumbs. decks-leave: the flashlight dropped halfway up, the page reloaded, and taken up again. decks-look: only to look, without a quest.
const sleep = ms => new Promise(r => setTimeout(r, ms))
// (As decks.blood: a deck's middle and its turn against the compass.)
const TOPS = { empire: [-13.13, 1062.28, -0.5051, 330.38], trade: [-2338.2, 4995.9, 0.2803, 388], edge: [-1300, 436, -0.5051, 338.5] }
const DOORS = { empire: [18.45, 1046.49, -0.5051 + Math.PI], trade: [-2368, 4985.1, -0.5051 - Math.PI / 2], edge: [-1282.13, 416.08, -0.5051 + Math.PI + 0.0306] }
const NAMES = { empire: 'Eighty-six, everybody out', trade: 'Three blinks', edge: 'The beam with her name' }, IDS = { empire: 'empire', trade: 'harbor', edge: 'skydeck' }, STAMP = { empire: 44, trade: 45, edge: 46 }
const spot = ([ox, oz, a], x, z) => [ox + Math.cos(a) * x + Math.sin(a) * z, oz - Math.sin(a) * x + Math.cos(a) * z]

export async function decks(me, name, check) {
  const how = name.split('-')[1], which = { touch: 'empire', leave: 'trade', look: 'trade' }[how] ?? how
  const top = (x, z) => spot(TOPS[which], x, z), door = (x, z) => spot(DOORS[which], x, z)
  const facts = () => me.page.evaluate(() => {
    const { engine: e, game } = winter, p = e.blood_alloc(256, 16) >>> 0
    try { e.game_facts(game, p, 25); const f = new Float32Array(e.memory.buffer, p, 25); return { x: f[0], y: f[1], z: f[2], yaw: f[3], pitch: f[4], cam: [f[13], f[14], f[15]] } } finally { e.blood_free(p, 256) }
  })
  /** Turns the eyes to a place, however slowly a long lens turns. */
  const aim = async (x, y, z, near = 0.012) => {
    for (let k = 0; k < 150; k++) {
      const f = await facts(), dx = x - f.cam[0], dy = y - f.cam[1], dz = z - f.cam[2]
      const by = Math.atan2(-dx, -dz) - f.yaw, a = Math.atan2(Math.sin(by), Math.cos(by)), b = Math.atan2(dy, Math.hypot(dx, dz)) - f.pitch
      if (Math.hypot(a, b) < near) return true
      await me.page.evaluate((u, v) => winter.input(3, 0, u, v), -a / 0.0022, -b / 0.0022); await sleep(35)
    }
    return false
  }
  const mine = q => q.quests.find(k => k.name === NAMES[which])
  const saved = async () => (await me.page.evaluate(() => localStorage.getItem('winter.quests') ?? '')).match(new RegExp(`${IDS[which]}:([\\d,]+)`))?.[1].split(',').map(Number)
  const t = { me, name, check, top, door, aim, facts, mine, saved, q: () => me.quest() }
  const [vx, vz] = door(0.3, 5.2), toward = (DOORS[which][2] * 180 / Math.PI + 180).toFixed(0)
  t.start = () => me.load(`&walk&at=${vx.toFixed(2)},0,${vz.toFixed(2)},${toward},0`)
  /** Says hello by the door, twice where it takes two. */
  t.meet = async (first, second) => {
    const [x, z] = door(1.35, 3.4), [hx, hz] = door(2.35, 1.75)
    await me.walk(x, z, 0.5)
    const p = await me.at(); await me.turn(Math.atan2(p.x - hx, p.z - hz))
    await me.offered(first); await me.picture('01_met'); await me.act()
    await me.until('they speak', q => q.say.includes('|'))
    await sleep(500); await me.picture('02_talk')
    if (second) { for (let k = 0; k < 8 && !(await me.quest()).prompt.includes(second); k++) { if (!me.touch) await me.page.keyboard.press('KeyE'); await sleep(me.touch ? 2500 : 350) } await me.offered(second, 20000); await me.act() }
  }
  t.up = async () => {
    const [x, z] = door(0, 1.5), [dx, dz] = door(0, -3)
    await me.walk(x, z, 0.45)
    const p = await me.at(); await me.turn(Math.atan2(p.x - dx, p.z - dz))
    await me.offered('Go up to'); await me.act()
    await t.ride()
  }
  t.ride = async () => {
    for (const end = Date.now() + 4000; Date.now() < end && (await facts()).y > -40;) await sleep(100)
    check((await facts()).y < -45, `${name}: in the elevator`)
    await sleep(900); await me.picture('03_elevator')
    await sleep(4500); await me.picture('04_going_up')
    for (const end = Date.now() + 14000; Date.now() < end && (await facts()).y < 0;) await sleep(100)
    const y = (await facts()).y
    check(Math.abs(y - TOPS[which][3]) < 0.6, `${name}: up top, at ${y.toFixed(1)} m`)
    await sleep(1600); await me.picture('05_up_top')
  }
  t.down = async (x, z) => {
    await me.offered('Take the elevator down'); await me.act()
    for (const end = Date.now() + 16000; Date.now() < end;) { await sleep(150); const y = (await facts()).y; if (y > -40 && y < 100) break }
    const y = (await facts()).y
    check(y > -1 && y < 40, `${name}: on the street again, at ${y.toFixed(1)} m`)
    await sleep(900)
  }
  t.done = async () => {
    const kept = await saved()
    check(kept?.[0] === 1 && kept[2] >= 1, `${name}: kept as "${IDS[which]}:${kept}"`)
    await me.load()
    const q = await me.quest()
    check(mine(q) && !mine(q).active && !q.goal, `${name}: after a reload done, and nothing on: "${mine(q)?.progress}"`)
    check(await me.page.evaluate(k => winter.album().days[k] > 0, STAMP[which]), `${name}: and its stamp is in the album`)
    check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
    await me.context.close()
  }
  await { empire, trade, edge, touch: empire, leave: trade, look }[how](t, how)
}

const THREE = [[-4975, 62, 7635], [-757, 50, 5975], [850.3, 236, 721.9]]
async function empire(t, how) {
  const { me, name, check, top, aim, mine } = t
  await t.start()
  check(!(mine(await t.q())) || !mine(await t.q()).active, `${name}: nothing on yet`)
  await t.meet('Good evening', "I'll go and look")
  let q = await me.until('it begins', q => mine(q)?.active && q.goal)
  check(q.goal.includes('eighty-sixth'), `${name}: "${q.goal}"`)
  await t.up()
  // Uptown first, where one comes out: the third; then round to the harbor side for the others.
  const see = async (vx, vz, k, picture) => {
    await me.walk(...top(vx, vz), 0.5)
    await me.offered('A quarter in the viewer'); await me.act(); await sleep(1000)
    await aim(...THREE[k]); await sleep(1100); await me.picture(picture)
  }
  await see(10.2, -12.2, 2, '06_rosa')
  q = await me.until('the duster', q => /^1 of 3/.test(mine(q).progress)); check(true, `${name}: "${q.say.split('|')[1]}"`)
  await me.offered('Step back'); await me.act(); await sleep(900)
  for (const [x, z] of [[19.6, -12.3], [19.8, 0.5], [19.6, 12.2]]) await me.walk(...top(x, z), 0.7)
  await me.picture('07_corner')
  await see(12, 12.15, 1, '08_bridge')
  await me.until('the bridge', q => /^2 of 3/.test(mine(q).progress))
  await sleep(300); await aim(...THREE[0]); await sleep(1200); await me.picture('09_lady')
  q = await me.until('all three', q => mine(q).progress.startsWith('All three')); check(true, `${name}: all three found`)
  await me.offered('Step back'); await me.act(); await sleep(900)
  for (const [x, z] of [[19.6, 12.0], [19.8, 0.5], [19.6, -11.5], [16.4, -11.5], [1.2, -11.5]]) await me.walk(...top(x, z), 0.8)
  await t.down()
  await t.meet('Tell him')
  await sleep(3500); await me.picture('10_told')
  q = await me.until('it ends', q => !mine(q).active && mine(q).progress === 'Everybody out')
  await t.done()
}

async function trade(t, how) {
  const { me, name, check, top, aim, mine } = t
  await t.start()
  await t.meet('Ask about the view', 'Take the flashlight')
  let q = await me.until('it begins', q => mine(q)?.active && q.goal)
  await t.up()
  if (how === 'leave') {
    await me.leave(); q = await me.until('it lets go', q => !mine(q).active && !q.goal)
    check(true, `${name}: left up there, "${mine(q).progress}" kept`)
    await t.start(); q = await t.q()
    check(!mine(q).active && mine(q).progress.includes('pocket'), `${name}: after a reload: "${mine(q).progress}", not started by itself`)
    await t.meet('Go on with'); await me.until('it goes on', q => mine(q).active && q.goal)
    await t.up()
  }
  await me.walk(...top(-1.5, 21.8), 0.6)
  await aim(-2905, 8, 7142, 0.05); await me.until('the boat is in sight', q => q.goal.startsWith('There he goes')); await me.picture('06_boat')
  await me.look(700); await sleep(300); await me.sip(); await sleep(700)
  q = await t.q(); check(!q.goal.startsWith('One'), `${name}: a blink the wrong way doesn't count`)
  await aim(-2905, 8, 7142, 0.05)
  for (let k = 0; k < 3; k++) { await me.sip(); await sleep(150); if (k === 1) await me.picture('07_blink'); await sleep(750) }
  await me.until('counting', q => q.goal === 'Count...'); await sleep(1400)
  for (let k = 0; k < 4; k++) { await me.picture(`08_answer_${k}`); await sleep(420) }
  q = await me.until('four', q => mine(q).progress.startsWith('Four'), 24000); check(true, `${name}: "${q.say.split('|')[1]}"`)
  await me.walk(...top(0, 12.2), 0.7)
  await t.down()
  await t.meet('Tell her how many'); await sleep(3000); await me.picture('09_told')
  await me.until('it ends', q => !mine(q).active && mine(q).progress === 'Four means soup')
  await t.done()
}

async function edge(t) {
  const { me, name, check, top, aim, mine } = t
  // The other two were done some other day: this one is the third.
  await me.page.evaluateOnNewDocument(() => { if (!localStorage.getItem('winter.quests')) localStorage.setItem('winter.quests', 'empire:1,0,1,0,0;harbor:1,0,1,0') })
  await t.start()
  await t.meet('Is this the line?', 'Go up with her')
  await t.ride()
  let q = await me.until('up with June', q => mine(q).active && q.goal.includes('glass floor'))
  // At her pace: a few steps, and wait.
  const with_ = async (x, z, test, what, ms = 26000) => { await me.walk(...top(x, z), 0.6); return me.until(what, test, ms) }
  await me.walk(...top(26.8, 14.6), 0.6); await sleep(3000); await me.picture('06_slowly')
  await with_(28.6, 17.2, q => q.goal.startsWith('Step out'), 'she stops at the glass'); await me.picture('07_you_first')
  await me.walk(...top(31.2, 20.6), 0.5)
  q = await me.until('it holds', q => q.goal === 'Stay by her' || q.goal.startsWith('Look down')); await sleep(1200); await me.picture('08_on_the_glass')
  await me.until('she comes out on it', q => q.goal.startsWith('Look down'), 20000)
  const [nx, nz] = top(32.2, 22.3); await aim(nx, 337.88, nz, 0.06); await sleep(500); await me.picture('09_her_name')
  await me.until('she reads it', q => mine(q).progress.startsWith("She's read"))
  await sleep(2500); await me.walk(...top(37.4, 24.4), 0.7)
  await me.walk(...top(41.4, 28.6), 0.7)
  await me.until('the point', q => !mine(q).active && mine(q).progress.includes('Sundays'), 34000); await sleep(1500); await me.picture('10_the_point')
  await sleep(6500); await me.picture('11_calling')
  check((await t.saved())[2] === 1, `${name}: done, and one may stay as long as one likes`)
  for (const [x, z] of [[33.5, 27.4], [27, 24.8], [24.6, 14.2]]) await me.walk(...top(x, z), 0.8)
  check(await me.page.evaluate(() => winter.album().days[47] > 0), `${name}: all three tops: that's a stamp too`)
  await t.down()
  await t.done()
}

/** Only for the view: no quest, every wall holds, and the page takes one away safely. */
async function look(t) {
  const { me, name, check, top, facts } = t
  await t.start(); await t.up()
  let q = await t.q(); check(!q.goal && !q.quests.some(k => k.active), `${name}: up there with nothing to do`)
  for (const a of [0.4, 1.5, 2.6, 3.7]) {
    await me.turn(a); await me.page.keyboard.down('KeyW'); await me.page.keyboard.down('ShiftLeft'); await sleep(3500); await me.page.keyboard.press('Space'); await sleep(900)
    await me.page.keyboard.up('KeyW'); await me.page.keyboard.up('ShiftLeft')
    const f = await facts(); check(Math.abs(f.y - 388) < 1.2, `${name}: running at the glass, still on the floor (${f.y.toFixed(1)} m)`)
  }
  await t.aim(-4975, 62, 7635, 0.05)
  const loose = await me.hold(); await sleep(1500); await me.picture('06_closer')
  await me.until('its name', q => q.say.includes('Liberty')); await loose()
  await me.there(0); const f = await facts(); check(f.y < 60 && f.y > -5, `${name}: taken elsewhere by the page, and on the ground there (${f.y.toFixed(1)} m)`)
  q = await t.q(); check(!q.prompt.includes('elevator'), `${name}: and the deck lets go`)
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}
