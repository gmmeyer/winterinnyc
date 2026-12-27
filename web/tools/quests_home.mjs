// Bringing home a tree, for quests.mjs, in parts that run side by side:
//   tree        by keys, on foot: choose, net, carry, stand it up, lights, hang what other quests earned
//   tree_back   the page opened again: the list leads home, it's all there, and what else has been earned is in the box
//   tree_touch  by thumbs, by bike
//   tree_leave  halfway: put down, left, reloaded, picked up again; an ornament earned before there's a tree
//   eve         everything done: Christmas Eve, from the chair to the credits, and the room afterwards
// The long middle of the walk home is skipped (FULL=1 walks all of it: two minutes more).
const local = (X, Z, yaw) => (x, z) => [X + Math.cos(yaw) * x + Math.sin(yaw) * z, Z + Math.cos(yaw) * z - Math.sin(yaw) * x]
const stand = local(427.9, -2758, 1.198), house = local(654.99, -2679.405, -0.5088), HOUSE = -0.5088
/// The way the bikes' tails point at the docks on Broadway.
const DOCKS = 2.6369
const others = 'market:1,3,77,15,1,1,400,0;show:1,0,1,0;skating:1,2,60,1,1,0;snowballs:1,0,3,0,0;lighting:1,4,1,0'
const saved = numbers => `home:${numbers.concat(Array(26 - numbers.length).fill(0)).join(',')}`

export async function home(me, name, { check, sleep }) {
  const quest = async () => (await me.quest()).quests.find(q => /tree/.test(q.name) && /home|Your/.test(q.name))
  const which = async () => (await me.quest()).quests.findIndex(q => /Bring home|Your tree/.test(q.name))
  const store = () => me.page.evaluate(() => localStorage.getItem('winter.quests') ?? '')
  const numbers = async () => (/home:([\d,]+)/.exec(await store())?.[1] ?? '').split(',').map(Number)
  const remember = text => me.page.evaluateOnNewDocument(t => { if (!sessionStorage.getItem('told')) { sessionStorage.setItem('told', '1'); localStorage.setItem('winter.quests', t) } }, text)
  const jump = async (x, z, yaw) => { await me.page.evaluate((x, z, y) => { const { engine: e, game } = winter; e.game_input(game, 8, 3, x, z); e.game_input(game, 8, 4, y, 0) }, x, z, yaw * 180 / Math.PI); await me.page.waitForFunction(() => winter.settled(), { timeout: 30000 }); await sleep(1200) }
  const look = async at => { const p = await me.at(); await me.turn(Math.atan2(p.x - at[0], p.z - at[1])) }
  const up = px => me.page.evaluate(y => winter.input(3, 0, 0, y), px)
  const lines = async () => { for (let k = 0; k < 9; k++) { const q = await me.quest(); if (!q.say) return; if (!me.touch) await me.act().catch(() => {}); await sleep(me.touch ? 900 : 180) } }
  const door = async text => {
    await jump(...house(0, 7), HOUSE)
    await me.walk(...house(0, 4.2), 0.5); await me.walk(...house(0, 0.95), 0.4); await me.turn(HOUSE)
    await me.offered(text); await me.picture('door'); await me.act()
    await sleep(1600)
    const p = await me.at()
    check(p.z < house(0, 0)[1] - 0.3 && Math.abs(p.y - 26.87) < 0.1, `${name}: in the parlor, on its floor (${p.y.toFixed(2)})`)
  }
  const done = async () => { check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`); await me.context.close() }
  const choose = async () => {
    await me.there(await which())
    await me.offered('Talk to the tree seller'); await me.picture('01_stand'); await me.act()
    await me.until('Luc speaks', q => q.say.startsWith('Luc|')); await sleep(300); await me.picture('02_luc')
    await me.offered('Look at the firs', 25000); await me.act()
    await me.until('it begins', q => /fir you like/.test(q.goal))
    for (const [x, k] of [[-3.1, 'round'], [-5.3, 'tall']]) {
      await me.walk(...stand(x + 0.2, 2.2), 0.4); await look(stand(x, 0.45))
      await me.offered('Have a look'); await me.act()
      await me.offered('Take this one', 16000); await me.picture(`03_${k}`)
    }
    await me.act()
    await me.until('through the net', q => /net/.test(q.goal)); await sleep(5200); await me.picture('04_net')
    await me.until('it is ready', q => /ready/.test(q.goal), 20000)
    await me.walk(...stand(2.8, 2.9), 0.5); await look(stand(4.0, 1.2))
    await me.offered('Take it on your shoulder'); await me.act()
    await me.until('on the way', q => /^Home with it/.test(q.goal))
    check((await numbers()).slice(0, 4).join() === '1,2,0,0', `${name}: the tall one, netted and on the shoulder`)
  }
  const strung = async () => {
    await me.walk(...house(1.55, -2.35), 0.4); await look(house(3.12, -1.52))
    await me.offered('Stand the tree up'); await me.act()
    await sleep(3400); await me.picture('07_up')
    await me.offered('String the lights'); await me.act(); await sleep(4200); await me.picture('08_stringing')
    await me.until('lit', q => /box/.test(q.goal), 12000); await sleep(5200); await me.picture('09_lit')
  }
  /** What's next out of the box, and onto the tree. */
  const hang = async (what, side, pitch) => {
    await me.walk(...house(1.30, -1.85), 0.3); await look(house(1.42, -1.02))
    await me.offered('Take something'); await me.act()
    await me.until(`its line (${what})`, q => q.say.startsWith('|')); await sleep(500)
    await me.walk(...house(1.95 + side * 0.3, -2.75), 0.35); await look(house(3.12 + side * 0.2, -1.52)); await up(pitch)
    await me.offered(`Hang the ${what}`); await me.picture(`10_${what.split(' ').pop()}`); await me.act(); await sleep(700); await up(-pitch)
  }

  if (name === 'tree') {
    await remember(others)
    await me.load()
    check((await quest()).progress === '', `${name}: on the list`)
    await choose()
    await me.walk(...stand(9, 2.4), 1); await sleep(300); await me.picture('05_carrying')
    await me.page.keyboard.press('KeyV'); await sleep(900); await me.picture('05_carrying_third'); await me.page.keyboard.press('KeyV')
    if (process.env.FULL) for (const [x, z] of [[446.5, -2791], [454, -2786.5], [478, -2773.5], [502, -2760.5], [527, -2746.5], [552, -2732], [568, -2722], [600, -2703], [620, -2691.8], [640, -2680.5], house(0, 7)]) await me.walk(x, z, 1.5)
    await door('Carry the tree in'); await me.picture('06_parlor')
    await strung()
    await hang('wooden star', 0, -110)
    let q = await me.until('the quest ends with the first', q => !q.goal)
    await hang('pair of skates', 1, 40)
    await hang('dancer', -1, 10)
    await sleep(700); await me.picture('11_tree')
    q = await quest()
    check(q.progress === '3 of 6 keepsakes on it' && (await numbers()).slice(11, 14).every(k => k > 0), `${name}: "${q.progress}"`)
    return done()
  }
  if (name === 'tree_back') {
    const before = [38265, 40040, 35000, ...Array(12).fill(0)]
    await remember(`${saved([1, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, ...before])};${others}`)
    await me.load()
    let q
    q = await quest()
    check(q.name === 'Your tree' && q.progress === '3 of 6 keepsakes on it' && !q.active, `${name}: after a reload the list leads home: "${q.place}"`)
    await door('Go in'); await sleep(500); await me.picture('12_again')
    check((await numbers()).slice(11).join() === before.join(), `${name}: everything hangs where it was hung`)
    await me.walk(...house(1.30, -1.85), 0.3); await look(house(1.42, -1.02)); await me.offered('Take something'); await me.act()
    await me.until('the snowball came from its quest', q => /Somebody saved one/.test(q.say))
    const said = []
    for (let k = 0; k < 3; k++) { await sleep(400); await (me.touch ? me.page.tap('#use') : me.page.keyboard.press('KeyQ')); await sleep(250); said.push((await me.quest()).say) }
    check(/countdown|counted/.test(said[0]) && !said.some(s => /first note/.test(s)), `${name}: the bulb is there, and the bell (its quest isn't done) is not`)
    await me.walk(...house(0.05, -1.05), 0.3); await me.turn(HOUSE + Math.PI); await me.offered('Go out'); await me.act(); await sleep(1500)
    const p = await me.at()
    check(p.z > house(0, 0)[1], `${name}: and out on the stoop again`); await me.picture('13_out')
    return done()
  }
  if (name === 'tree_touch') {
    await remember('market:1,1,5,0,0,0,0,0')
    await me.load(); await choose()
    // (The docks round the corner on Broadway: a bike, with the tree on the shoulder.)
    await jump(371.92 + Math.sin(DOCKS) * 2.8, -2818.51 + Math.cos(DOCKS) * 2.8, DOCKS)
    await me.offered('Unlock a bike'); await me.act(); await me.until('on the bike', async () => (await me.mode()) === 'bike'); await sleep(900)
    await me.page.tap('#b-bike'); await sleep(1200)
    let q = await me.until('it can be taken off', q => q.use === 'Take the tree'); await me.page.tap('#use')
    await me.offered('Strap the tree'); await me.act(); await sleep(1000); await me.picture('05_strapped'); check((await numbers())[3] < 3, `${name}: strapped to the bike`); await me.page.tap('#b-bike'); await sleep(1400)
    check((await me.mode()) === 'bike', `${name}: riding (${await me.mode()})`)
    await jump(600, -2703, -2.09); await me.page.evaluate(() => winter.input(1, 87)); await sleep(2500); await me.picture('05_riding'); await me.page.evaluate(() => winter.input(2, 87)); await sleep(1800)
    await me.page.tap('#b-bike'); await sleep(1500)
    q = await me.until('it can be taken off', q => q.use === 'Take the tree'); await me.page.tap('#use')
    await me.until('back on the shoulder', q => q.use === 'Put it down'); await sleep(900); await me.picture('05_shoulder')
    await door('Carry the tree in'); await me.picture('06_parlor')
    await strung()
    await hang('glass bauble', 0, 0)
    check((await numbers())[17] > 0, `${name}: with nothing earned there are baubles, and the market half done earns none`)
    await sleep(500); await me.picture('11_tree')
    return done()
  }
  if (name === 'tree_leave') {
    // (With the tree on the shoulder near Amsterdam Avenue.)
    await remember(`${saved([1, 2, 1, 0, 0, 0, 0, 0, 0, 0, 1])};market:1,3,77,15,1,1,400,0;skating:nonsense;show:2`)
    await me.load(); await jump(520, -2745, -2.09)
    await me.until('put down', q => q.use === 'Put it down')
    await me.page.keyboard.press('KeyQ'); await me.offered('Pick up your tree'); await sleep(700); await me.picture('01_down')
    check((await numbers())[3] === 2, `${name}: it lies where it was put`)
    await me.act(); await me.until('up again', q => q.use === 'Put it down'); await sleep(500)
    await me.leave(); await me.until('left', q => !q.goal && !q.quests.some(k => k.active))
    check((await quest()).progress === 'The tree is on its way home', `${name}: left: "${(await quest()).progress}"`)
    await me.load(); await jump(520, -2745, -2.09)
    await me.offered('Pick up your tree'); await me.picture('02_still'); await me.act()
    await me.until('goes on after a reload', q => /^Home with it/.test(q.goal))
    await me.page.keyboard.press('KeyQ'); await sleep(400); await me.leave(); await sleep(300)
    await me.there(await which()); await me.offered('Talk to the tree seller'); await me.act(); await lines()
    await me.offered('Take your tree again', 12000); await me.act(); await me.until('Luc hands it back', q => q.use === 'Put it down')
    await me.page.keyboard.press('KeyQ'); await me.until('put down at the stand it goes back', q => /fir you like/.test(q.goal))
    await me.leave(); await sleep(400)
    // Home without a tree: what's been earned waits.
    await door('Go in'); await me.walk(...house(1.30, -1.85), 0.3); await look(house(1.42, -1.02)); await me.offered('Look in the box'); await me.act()
    const q = await me.until('the star waits in the box', q => /wooden star/.test(q.say)); await me.picture('03_box')
    check(!/things to remember/.test(q.say), `${name}: one keepsake, whatever else is saved: "${q.say.slice(1)}"`)
    return done()
  }
  // Christmas Eve, two ways to come by it: here all six quests' own numbers, and a tree with five hung.
  await remember(`${saved([1, 4, 4, 0, 0, 0, 0, 0, 0, 0, 0, 38265, 40040, 35000, 37000, 36970])};${others};carols:1,3,1,0`)
  await me.load(); await door('Go in')
  await me.walk(...house(2.75, -3.6), 0.35); await look(house(3.86, -3.45)); await sleep(300)
  check(!(await me.quest()).prompt, `${name}: not yet: one still waits in the box`)
  await hang('little bell', 0, 30)
  await me.walk(...house(2.75, -3.6), 0.35); await look(house(3.86, -3.45))
  await me.offered('Sit down', 12000); await me.act()
  await sleep(6500); await me.picture('01_window')
  check((await me.page.evaluate(() => winter.sound.report().playing.join(' '))).includes('home_bells'), `${name}: bells, far off`)
  await sleep(9000); await me.picture('02_guests'); await sleep(11500); await me.picture('03_everyone'); await sleep(7500); await me.picture('04_keepsakes')
  await me.until('the credits', q => /^\|Merry Christmas/.test(q.say), 20000); await sleep(1500); await me.picture('05_street')
  const q = await me.until('over', q => !q.quests.some(k => k.active) && q.quests.some(k => k.progress === 'Merry Christmas'), 25000)
  await sleep(500); await me.picture('06_after')
  check(!q.goal && !q.quests.some(k => k.active), `${name}: over, and nothing asked`)
  // Lorraine's card, by the album; and her letter still.
  await me.walk(...house(1.45, -4.1), 0.35); await look(house(0.6, -4.5)); await up(200)
  await me.until('a card on the table', q => q.use === 'Her card'); await sleep(300); await me.picture('06_table'); await me.page.keyboard.press('KeyQ')
  await me.page.waitForFunction(() => winter.page().letter, { timeout: 5000 }); await sleep(600); await me.picture('06_card')
  check(/not one flake/.test(await me.page.$eval('.spoken', e => e.textContent)), `${name}: a card from Lorraine`)
  await me.page.click('#letter-other'); await sleep(200)
  check(/fifty winters/.test(await me.page.$eval('.spoken', e => e.textContent)), `${name}: and her letter behind it`)
  await me.page.keyboard.press('KeyE'); await sleep(500); await up(-200); await me.walk(...house(1.55, -2.35), 0.4)
  await me.walk(...house(0.05, -1.05), 0.25); await me.turn(HOUSE + Math.PI); await me.offered('Go out'); await me.act(); await sleep(1600); await me.picture('07_out')
  check((await me.quest()).quests.length >= 2, `${name}: the city is open, the list is there`)
  return done()
}
