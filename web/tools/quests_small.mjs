// The small quests for quests.mjs, each start to finish as a visitor would, by keys or by thumbs: met by chance on the street
// (they aren't in the page's list until then), done with one's own steps, and remembered. mitten-leave drops it halfway, reloads and goes on.
const sleep = ms => new Promise(r => setTimeout(r, ms))
const NAMES = { mitten: 'The lost mitten', parcels: 'Three parcels', push: 'A push', stoop: 'The stoop', snowman: 'A snowman', sled: 'Sledding', favor: "Your neighbor's steps" }

export async function small(me, name, check) {
  const [which, how] = name.split('-')
  const id = which === 'sled' ? 'sledding' : which
  const t = {
    me, name, check, how,
    mine: q => q.quests.find(k => k.name === NAMES[which]),
    says: what => check(true, `${name}: ${what}`),
    face: async (x, z) => { const p = await me.at(); await me.turn(Math.atan2(p.x - x, p.z - z)) },
    saved: async () => (await me.page.evaluate(() => localStorage.getItem('winter.quests') ?? '')).match(new RegExp(`${id}:([\\d,]+)`))?.[1].split(',').map(Number),
    /** What the page's list shows. */
    async listed() {
      await me.sheet()
      const all = await me.page.evaluate(() => [...document.querySelectorAll('#quests .quest, #quests .small-things')].map(e => e.textContent))
      const here = all.findIndex(e => e.includes(NAMES[which])), head = all.indexOf('Small things')
      await me.page.evaluate(() => document.querySelector('#back').click()); await sleep(300)
      return { here, under: head >= 0 && here > head }
    },
  }
  if (await { mitten, parcels, push, stoop, snowman, sled, favor }[which](t) === 'halfway') {
    // (Another part has the rest: each fits in about a minute.)
    const kept = await t.saved()
    check(kept?.[1] > 0 && !me.bad.length, `${name}: kept as "${id}:${kept}", no errors ${me.bad.slice(0, 4).join(' | ')}`)
    return me.context.close()
  }
  const kept = await t.saved()
  check(kept?.[0] === 1 && kept[2] >= 1, `${name}: kept as "${id}:${kept}"`)
  await me.load()
  const q = await me.quest()
  check(t.mine(q) && !t.mine(q).active && !q.goal, `${name}: after a reload done, and nothing on: "${t.mine(q)?.progress}"`)
  const list = await t.listed()
  check(list.under, `${name}: in the list under "Small things"`)
  // (stamps.ts has theirs from 8 on, in this order; the neighbor's came later.)
  check(await me.page.evaluate(k => winter.album().days[k] > 0, which === 'favor' ? 51 : 8 + Object.keys(NAMES).indexOf(which)), `${name}: and its stamp is in the album`)
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}

/** Her footprints from Barrow Street round two corners, over the snow to the steps on Grove. */
async function mitten({ me, name, check, how, mine, face, saved, listed, says }) {
  const WAY = [[-1610.5, 2881], [-1617.4, 2883.6], [-1628.2, 2888], [-1639.5, 2892.7], [-1650, 2896.9], [-1654.7, 2896.4], [-1658.3, 2888.9], [-1661.6, 2878.6], [-1666.2, 2870.7], [-1672.5, 2855.7], [-1679.3, 2840.6], [-1669.4, 2835.5], [-1657.6, 2831.2], [-1647.6, 2827.4], [-1642.6, 2825.2], [-1643.7, 2817], [-1644, 2813.2]]
  await me.load('&walk&at=-1597.2,0,2876.6,120,-4')
  let q = await me.quest()
  check(!(await listed()).under, `${name}: not in the list before it's met`)
  await me.walk(-1602.2, 2878.6, 0.5); await face(-1603.6, 2880.9)
  await me.offered('Pick up the mitten'); await me.picture('01_found')
  check((await listed()).under, `${name}: noticed, and in the list under "Small things"`)
  await me.act()
  q = await me.until('it begins', q => mine(q).active && q.goal.includes('footprints')); await sleep(900); await me.picture('02_in_hand')
  for (let k = 0; k < WAY.length; k++) {
    await me.walk(...WAY[k], 0.7)
    if (k === 1) await me.picture('03_prints')
    if (k === 3) { q = await me.until('salt', q => q.goal.includes('salted'), 6000); says(`"${q.goal}"`); await me.picture('04_salted') }
    if (k === 6 && how === 'leave') {
      await me.leave(); q = await me.until('it lets go', q => !mine(q).active && !q.goal); await me.picture('left')
      await me.load(); q = await me.quest()
      check(!mine(q).active && mine(q).progress === "It's in your hand", `${name}: left halfway, reloaded: "${mine(q).progress}"`)
      await me.there((await listed()).here - 1)
      await me.offered('Follow the footprints'); await me.act()
      await me.until('it goes on', q => mine(q).active && q.goal.includes('footprints'))
      await me.load(`&walk&at=${WAY[k][0]},0,${WAY[k][1]},0,-5`)
      await me.until('it goes on by itself after a reload', q => mine(q).active)
      says('picked up again, and reloaded while at it: goes on')
    }
    if (k === 7) { await sleep(400); await me.picture('05_window') }
    if (k === 14) await me.picture('06_over')
  }
  await face(-1644.2, 2811.9)
  await me.offered('Is this yours?'); await me.picture('07_steps'); await me.act(); await sleep(2200); await me.picture('08_together')
  await me.offered('High five', 30000); await me.act(); await sleep(700); await me.picture('09_five')
  await me.until('done', q => !mine(q).active && !q.goal, 5000); await sleep(600); await me.picture('10_warm')
}

/** Three pies from the diner: a little of the way by bike, then each door on foot. */
async function parcels({ me, name, check, mine, face, says }) {
  // Door by door: where, the way it faces, as DOORS in blood/errands_parcels.blood has them.
  const doors = { okafor: DOOR(635.37, -2689.49, -0.504), bell: DOOR(574.67, -2539.28, -0.504), lindqvist: DOOR(531.82, -2470.78, -0.504) }
  const at = (d, out, pitch = -5) => `&walk&at=${(d.x + Math.sin(d.yaw) * out).toFixed(2)},0,${(d.z + Math.cos(d.yaw) * out).toFixed(2)},${(d.yaw * 180 / Math.PI).toFixed(1)},${pitch}`
  const { touch, page } = me
  await me.load('&walk&at=524.5,0,-2664.6,60,-3')
  await me.walk(522.0, -2666.7, 0.4); await face(519.73, -2667.91)
  await me.offered('Talk to Dolores'); await me.picture('01_dolores'); await me.act()
  await me.offered('Take the pies', 14000); await me.act()
  let q = await me.until('it begins', q => mine(q).active && q.noteUp && q.goal.startsWith('Still to go')); await sleep(900); await me.picture('02_list')
  // The bag comes along on the bike.
  await me.walk(525.2, -2666.2, 0.6)
  await (touch ? page.tap('#b-bike') : page.keyboard.press('KeyB'));  await sleep(4500)
  if ((await me.mode()) !== 'bike') await (touch ? page.tap('#b-bike') : page.keyboard.press('KeyE'))
  await me.until('on the bike', async () => (await me.mode()) === 'bike')
  check((await me.mode()) !== 'walk', `${name}: on the bike (${await me.mode()})`); await sleep(700); await me.picture('03_bike')
  // A wrong door first.
  await me.load(at(DOOR(537.06, -2467.87, -0.504), 1.5))
  await me.offered('Ring at 165'); await me.act(); q = await me.until('an answer', q => q.say.startsWith('The intercom|')); says(`a wrong door: "${q.say}"`)
  await me.load(at(doors.lindqvist, 1.7))
  await me.offered('Ring at 167'); await me.act(); await me.offered('Give him his pie'); await me.picture('04_lindqvist'); await me.act()
  await me.offered('Take the letter'); await me.picture('05_letter'); await me.act()
  await me.until('one delivered', q => mine(q).progress.startsWith('1 of 3')); await sleep(5000)
  await me.load(at(doors.bell, 2.6, 28))
  await me.offered('Ring at 165'); await me.act(); await sleep(3000); await me.picture('06_basket')
  await me.offered('Put it in the basket'); await me.act(); await sleep(2600); await me.picture('07_up')
  await me.offered('Take the clementine', 12000); await me.picture('08_clementine'); await me.act(); await sleep(1500); await me.picture('09_wave')
  await me.until('two delivered', q => mine(q).progress.startsWith('2 of 3')); await sleep(4000)
  await me.load(at(doors.okafor, 1.8))
  await me.offered('Read the card'); await me.picture('10_card'); await me.act()
  await me.offered('Set it down, quietly', 8000); await me.act(); await sleep(4200); await me.picture('11_whisper')
  await me.until('all three', q => mine(q).progress === 'A letter for Dolores', 20000)
  await me.load('&walk&at=522.0,0,-2666.7,62,-3')
  await me.offered('Give her the letter'); await me.picture('12_back'); await me.act(); await sleep(2500); await me.picture('13_reading')
  await me.until('done', q => !mine(q).active && !q.goal, 40000); await me.picture('14_done')
}
const DOOR = (x, z, yaw) => ({ x, z, yaw })

/** The cab on 21st Street: leaned on in whatever rhythm, until it's out. */
async function push({ me, name, check, mine, face, says }) {
  await me.load('&walk&at=-1251.5,0,1508.2,65,-3')
  await me.walk(-1259.0, 1505.2, 0.6); await face(-1262.0, 1502.2)
  await me.offered('Talk to the driver'); await me.picture('01_stuck'); await me.act()
  await me.offered('Give him a push', 20000); await me.act()
  await me.until('it begins', q => mine(q).active)
  await me.walk(-1260.6, 1502.8, 0.6); await face(-1262.5, 1501.6)
  await me.offered('Hands on the trunk'); await me.act()
  await me.offered('Push!', 9000); await sleep(400); await me.picture('02_hands')
  let n = 0
  for (const end = Date.now() + 70000; Date.now() < end && (await me.quest()).goal !== "He's waiting by his door"; n++) {
    if ((await me.quest()).prompt.includes('Push')) await me.act().catch(() => {})
    if (n === 3) { await sleep(130); await me.picture('03_shove') }
    if (n === 2) { await (me.touch ? me.page.tap('#b-view') : me.page.keyboard.press('KeyV')); await sleep(900); await me.picture('04_behind'); await (me.touch ? me.page.tap('#b-view') : me.page.keyboard.press('KeyV')) }
    await sleep(700)
  }
  let q = await me.until('out of the snow', q => q.goal === "He's waiting by his door")
  says(`it took ${n} pushes, on the beat or off it`); await sleep(1200); await me.picture('05_out')
  await sleep(3500)
  await me.walk(-1264.0, 1505.6, 0.8); await me.walk(-1271.5, 1503.0, 0.8); await me.walk(-1274.4, 1501.0, 0.5); await face(-1276.3, 1499.2); await sleep(500); await me.picture('06_door')
  await me.offered('Take the tea', 25000); await me.picture('07_tea'); await me.act()
  q = await me.until('a cup in the hand, and done', q => q.use === 'Sip' && !mine(q).active && !q.goal); await sleep(700); await me.sip(); await sleep(900); await me.picture('08_sip')
  await sleep(6000); await me.picture('09_away')
}

/** Mr. Booker's steps, two scoops each, holding the key (the button) down. */
async function stoop({ me, name, check, how, mine, face, saved, listed, says }) {
  const T = 1.066, at = (x, z) => [3408.48 + Math.cos(T) * x + Math.sin(T) * z, -5291.88 + Math.cos(T) * z - Math.sin(T) * x]
  await me.load('&walk&at=3416.6,0,-5287.2,61,-4')
  await me.walk(...at(0, 4.6), 0.5); await face(...at(0, 0))
  await me.offered('Say good morning'); await me.picture('01_snowed'); await me.act()
  await me.offered('Take the shovel', 20000); await me.act()
  let q = await me.until('it begins', q => mine(q).active && q.goal.startsWith('Clear'))
  const bits = async () => { const b = (await saved())[4]; let n = 0; for (let k = 0; k < 18; k++) n += b >> k & 1; return n }
  let shots = 0
  for (const z of [3.9, 3.35, 3.05, 2.8, 2.5, 2.2, 1.95, 1.65, 1.35, 1.0, 0.8]) {
    if ((await me.quest()).goal === 'Come up a minute') break
    await me.walk(...at(0, z), 0.32); await face(...at(0, 0)); await me.until('at it', q => true)
    // Looks down at the work.
    if (z === 3.9 && !me.touch) await me.page.evaluate(() => winter.input(3, 0, 0, 230))
    if ((await me.quest()).use !== 'Shovel') continue
    const up = await me.hold(); await sleep(shots ? 1900 : 330)
    if (!shots++) { await me.picture('02_scoop'); await sleep(220); await me.picture('03_toss'); await sleep(1300) }
    if (z === 2.5) await me.picture('04_halfway')
    await up(); await sleep(950)
    if (z === 2.5 && how === 'leave') {
      const had = await bits()
      await me.leave(); await me.until('it lets go', q => !mine(q).active && !q.goal); await me.picture('left')
      await me.load(); q = await me.quest()
      check(!mine(q).active && /steps to go/.test(mine(q).progress) && await bits() === had, `${name}: left halfway, reloaded: "${mine(q).progress}", ${had} scoops still clear`)
      await me.there((await listed()).here - 1); await me.picture('back')
      await me.walk(...at(0, 4.4), 0.5); await face(...at(0, 0))
      await me.offered('Take the shovel'); await me.act(); await me.until('it goes on', q => mine(q).active)
    }
  }
  // Whatever's left, a step at a time.
  for (let k = 0; k < 14 && (await bits()) < 18; k++) {
    const b = (await saved())[4], j = [...Array(18).keys()].find(j => !(b >> j & 1)), z = j > 15 ? 1.3 : 1.2 + 0.28 * (8 - (j >> 1) - 0.5) + 0.9
    await me.walk(...at(j % 2 ? 0.2 : -0.2, z), 0.35); await face(...at(j % 2 ? 0.46 : -0.46, z - 0.8))
    if ((await me.quest()).use === 'Shovel') { await me.sip(); await sleep(1150) }
  }
  check(await bits() === 18, `${name}: all eighteen scoops`)
  await me.until('the steps are clear', q => q.goal === 'Come up a minute')
  await me.walk(...at(0.1, 2.0), 0.4); await face(...at(0, 0)); await me.picture('05_clear')
  await me.offered('Take the cider', 25000); await me.act()
  await me.until('the piano plays', async () => (await me.page.evaluate(() => winter.sound.report().playing.join(' '))).includes('errand_piano'))
  await me.until('a cup in the hand, and done', q => q.use === 'Sip' && !mine(q).active); await sleep(800); await me.picture('06_cider')
  await me.turn(T - 2.6 + Math.PI); await sleep(300); await me.picture('07_heap')
  await me.turn(T + Math.PI); await sleep(300); await me.picture('08_view')
}

/** The neighbor's steps, right beside ours on W 78th: he has done ours. */
async function favor({ me, name, check, how, mine, face, saved, listed, says }) {
  const Y = -0.5088, X = 652.973, Z = -2680.53, at = (x, z) => [X + Math.cos(Y) * x + Math.sin(Y) * z, Z + Math.cos(Y) * z - Math.sin(Y) * x]
  const bits = async () => { const b = (await saved())?.[4] ?? 0; let n = 0; for (let k = 0; k < 16; k++) n += b >> k & 1; return n }
  const view = () => me.touch ? me.page.tap('#b-view') : me.page.keyboard.press('KeyV'), said = (what, re) => me.until(what, q => re.test(q.say), 20000)
  // On our own landing, his steps to the left.
  const from = at(2.31, 4.6); await me.load(`&walk&at=${from[0]},0,${from[1]},-29,-20&time=9.2`)
  await me.walk(...at(2.31, 0.9), 0.4); await face(...at(0, 1.6)); await sleep(300); await me.picture('01_from_ours')
  let q = await me.quest(); check(!mine(q)?.about || !(await listed()).under, `${name}: not in the list before he's been met`); check(!q.prompt.includes('steps'), `${name}: nothing offered over the railing`)
  await me.walk(...at(2.31, 4.3), 0.5); await me.walk(...at(0, 4.7), 0.5); await face(...at(-2.09, 4.9))
  await me.offered('Say good morning'); await me.picture('02_neighbor'); await me.act()
  q = await said('he says what he did', /I shoveled your steps/); says(`"${q.say}"`); await sleep(400); await me.picture('03_morning')
  if (me.touch) await sleep(1000); else await me.act()
  await me.offered('Shovel his steps too', 20000); await me.picture('04_offered')
  check((await listed()).under, `${name}: in the list under "Small things" now`)
  await face(...at(-2.09, 4.9)); await me.offered('Shovel his steps too'); await me.act()
  q = await me.until('it begins', q => mine(q).active && q.goal.startsWith('Clear his steps')); says(`"${q.say}"`)
  await sleep(700); await me.picture('05_shovel')
  const start = Date.now(); let shots = 0
  for (const z of [3.6, 3.05, 2.75, 2.5, 2.2, 1.95, 1.65, 1.35, 1.0, 0.8]) {
    if (!mine(await me.quest()).active) break
    await me.walk(...at(0, z), 0.32); await face(...at(0, 0))
    if (z === 3.6 && !me.touch) await me.page.evaluate(() => winter.input(3, 0, 0, 230))
    if (z === 2.2 && how !== 'leave') { await view(); await sleep(700) }
    if ((await me.quest()).use !== 'Shovel') continue
    const up = await me.hold(); await sleep(shots ? 1900 : 330)
    if (!shots++) { await me.picture('06_scoop'); await sleep(220); await me.picture('07_toss'); await sleep(1300) }
    if (z === 2.2) await me.picture('08_third')
    await up(); await sleep(950)
    if (z === 2.2 && how !== 'leave') await view()
    if (z === 2.2 && how === 'leave') {
      const had = await bits()
      await me.leave(); await me.until('it lets go', q => !mine(q).active && !q.goal); await me.picture('left')
      await me.load(); q = await me.quest()
      check(!mine(q).active && /steps? to go/.test(mine(q).progress) && await bits() === had && had > 0, `${name}: left halfway, reloaded: "${mine(q).progress}", ${had} scoops still clear`)
      await me.there((await listed()).here - 1); await sleep(900); await me.picture('back')
      await me.walk(...at(0, 3.9), 0.5); await face(...at(0, 0))
      await me.offered('Finish his steps'); await me.picture('back_offered'); await me.act(); await me.until('it goes on', q => mine(q).active)
    }
  }
  for (let k = 0; k < 14 && mine(await me.quest()).active; k++) {
    const b = (await saved())[4], j = [...Array(16).keys()].find(j => !(b >> j & 1)), z = j > 13 ? 1.3 : 1.2 + 0.28 * (7 - (j >> 1) - 0.5) + 0.9
    await me.walk(...at(j % 2 ? 0.2 : -0.2, z), 0.35); await face(...at(j % 2 ? 0.46 : -0.46, z - 0.8))
    if ((await me.quest()).use === 'Shovel') { await me.sip(); await sleep(1150) }
  }
  check(await bits() === 16, `${name}: all sixteen scoops, in ${((Date.now() - start) / 1000).toFixed(0)} s with the pictures`)
  if (!me.touch) await me.page.evaluate(() => winter.input(3, 0, 0, -160))
  await face(...at(-2.09, 4.9)); q = await said('he thanks one', /All clear/); says(`"${q.say}"`); await sleep(400); await me.picture('09_thanks')
  await view(); await sleep(900); await me.picture('10_third'); await view()
  q = await said('and says who he is', /I'm Sam/); says(`"${q.say}"`); await me.picture('11_sam')
  check(!q.goal && !mine(q).active, `${name}: done, and nothing more is asked`)
  const line = await me.page.waitForFunction(() => winter.album().line, { timeout: 20000 }).then(h => h.jsonValue()); await me.picture('12_stamp'); says(`"${line.split('¢').pop()}"`)
  await me.walk(...at(0, 4.6), 0.5); await face(...at(0, 0)); await sleep(600); await me.picture('13_clear')
  check(!(await me.quest()).prompt.includes('steps'), `${name}: and isn't offered again`)
}

/** Gerald, on Cedar Hill: three balls rolled and stacked (keys, touch); left with one ball and gone on with (leave). */
async function snowman(t) {
  const { me, name, check, how, mine, face, saved, listed } = t
  if (how.startsWith('dress')) return dress(t)
  await me.load('&walk&at=1743.4,0,-2014.2,58,-6')
  await me.walk(1738.8, -2016.4, 0.6); await face(1736.4, -2018)
  await me.offered('Say hello'); await me.picture('01_heap'); await me.act()
  await me.offered('Help build one', 20000); await me.act()
  await me.until('it begins', q => mine(q).active && q.goal.startsWith('Roll a big one'))
  await me.walk(1741.5, -2017, 0.6)
  await me.offered('Roll a snowball'); await me.act(); await sleep(800); await me.picture('02_small')
  await me.walk(1742, -2025, 0.7); await me.picture('03_bigger')
  await me.walk(1746, -2029, 0.7); await me.walk(1745, -2023, 0.8)
  await me.offered('Leave it here'); await me.picture('04_big'); await me.act()
  await me.until('the first stands', q => q.goal.startsWith('Now the middle'))
  const kept = await saved(), at = { x: 1690 + kept[4] / 100, z: -2072 + kept[5] / 100 }
  if (how === 'leave') {
    await me.leave(); await me.until('it lets go', q => !mine(q).active && !q.goal); await me.picture('left')
    await me.load(); const q = await me.quest(), again = await saved()
    check(!mine(q).active && mine(q).progress === 'One ball of three' && again[4] === kept[4] && again[5] === kept[5], `${name}: left with one ball, reloaded: "${mine(q).progress}", at the same spot`)
    await me.there((await listed()).here - 1); await me.picture('back')
    await me.walk(1738.8, -2016.4, 0.6); await face(1736.4, -2018)
    await me.offered('Go on with the snowman'); await me.act(); await me.until('it goes on', q => mine(q).active)
    return 'halfway'
  }
  for (const [k, from, by] of [[1, [at.x - 4.5, at.z + 3], [at.x - 5, at.z - 4]], [2, [at.x - 3, at.z + 3.5], [at.x - 4, at.z - 1]]]) {
    await me.walk(at.x - 3, at.z, 0.7); await me.walk(...from, 0.6)
    await me.offered('Roll a snowball'); await me.act(); await sleep(500)
    await me.walk(...by, 0.7); await me.walk(at.x, at.z, 2.0)
    await me.offered('Lift it on'); await me.picture(`05_${k}_beside`); await me.act(); await sleep(850); await me.picture(`05_${k}_lift`)
    await me.until('it is on', q => q.goal.startsWith(k === 1 ? 'Now a small one' : 'Find his hat'))
  }
  await sleep(700); await me.picture('06_three')
  return 'halfway'
}
/** From where the other parts stop: his things found and put on, and Pop's picture (dress, dress_touch). */
async function dress({ me, mine, face, says }) {
  const at = { x: 1744.9, z: -2022.7 }
  await me.page.evaluateOnNewDocument(() => localStorage.getItem('winter.quests') ?? localStorage.setItem('winter.quests', 'snowman:1,4,0,1,5490,4930,800,0'))
  await me.load('&walk&at=1739.5,0,-2020.5,62,-6')
  for (const [k, spot, text, put, from] of [['carrot', [1736.7, -2020.9], 'Pull out the carrot', 'Give him his nose', [1743.6, -2022]], ['hat', [1750.2, -2010], 'Pick up his hat', 'Put his hat on', [1745.8, -2021.4]], ['scarf', [1746.4, -2033.3], 'Untie the scarf', 'Wrap him up', [1745.6, -2024.1]]]) {
    if (k === 'scarf') await me.walk(1748, -2024, 0.7)
    await me.walk(...spot, 0.6); await face(...{ carrot: [1735.6, -2019.6], hat: [1751.2, -2008.6], scarf: [1746.81, -2034.82] }[k])
    await me.offered(text); await me.picture(`07_${k}`); await me.act(); await sleep(700); await me.picture(`07_${k}_in_hand`)
    await me.walk(...from, 0.5); await face(at.x, at.z)
    await me.offered(put); await me.act(); await sleep(400); await me.picture(`08_${k}_on`)
  }
  await me.offered('Stand with Gerald', 25000); await me.act(); await sleep(3300); await me.picture('09_picture')
  await me.until('done', q => !mine(q).active && !q.goal, 9000)
  await me.load(`&walk&at=${at.x + 0.6},0,${at.z + 2.1},15,-8`)
  await me.offered('Say hello to Gerald'); await me.picture('10_still_there'); says('still there the next time')
}

/** Down Pilgrim Hill, off into the straw once (keys), and up again with the rope. */
async function sled({ me, name, check, how, mine, face, listed, says }) {
  // The hill's own space, as blood/snowplay_sled.blood has it: s down, o to the right.
  const A = 5 * Math.PI / 180, S = Math.sin(A), C = Math.cos(A), hill = (s, o) => [1492 + S * s + C * o, -1657 + S * o - C * s]
  const where = async () => { const p = await me.at(), dx = p.x - 1492, dz = p.z + 1657; return { s: S * dx - C * dz, o: C * dx + S * dz, speed: p.speed } }
  const stick = async (x, y) => { const at = [me.page.viewport().width * 0.2, me.page.viewport().height - 110]; await me.fingers('touchStart', [[...at, 1]]); await me.fingers('touchMove', [[at[0] + x * 60, at[1] - y * 60, 1]]) }
  /** Leans, or pushes, for a while. */
  const lean = async (x, y, ms) => {
    if (me.touch) { await stick(x, y); await sleep(ms); return me.fingers('touchEnd', []) }
    const keys = [x < 0 && 'KeyA', x > 0 && 'KeyD', y > 0 && 'KeyW', y < 0 && 'KeyS'].filter(Boolean)
    for (const k of keys) await me.page.keyboard.down(k)
    await sleep(ms); for (const k of keys) await me.page.keyboard.up(k)
  }
  /** Rides to the foot, keeping to the middle (also while a picture is taken: on a busy machine that's long enough to hit a lamp). */
  const down = async shots => {
    let top = 0, taking = null, last = null
    for (const end = Date.now() + 40000; Date.now() < end;) {
      const p = await where(), q = await me.quest()
      top = Math.max(top, p.speed)
      if (!/^(Lean|And out|Down)/.test(q.goal)) break
      for (const [at, what] of shots) if (p.s > at && !taking) { shots.splice(shots.findIndex(k => k[0] === at), 1); taking = me.picture(what).finally(() => { taking = null }); break }
      // Where it'll be a second on, not where it is: a thumb is slow, and would swing wider each time. And upright over the two
      // bumps: who lands leaning lies in the snow.
      const now = performance.now(), to = p.o + (last ? (p.o - last.o) / (now - last.now) * 1000 : 0), bump = p.s > 22 && p.s < 30 || p.s > 39 && p.s < 49
      last = { o: p.o, now }
      if (bump) await sleep(40); else if (to > 1.2) await lean(-1, 0, 130); else if (to < -1.6) await lean(1, 0, 130); else await sleep(70)
    }
    await taking
    return top
  }
  await me.load('&walk&at=1493.2,0,-1653.4,-10,-6')
  await me.walk(...hill(-2.9, 1.4), 0.4); await face(...hill(-0.9, 1.9))
  await me.offered('Say hello'); await me.picture('01_marisol'); await me.act()
  await me.offered('Borrow the sled', 20000); await me.act()
  await me.until('it begins', q => mine(q).active && q.goal === 'The sled is ready')
  await face(...hill(-0.4, 0.6)); await me.offered('Sit down on the sled'); await me.act()
  await me.offered('Push off'); await me.picture('02_sitting'); await me.act()
  if (how === 'keys') {
    // Into the straw first.
    let shown = false
    for (const end = Date.now() + 12000; Date.now() < end && (await me.quest()).goal !== 'Only snow';) {
      const p = await where(), by = Math.atan2(3.8 - p.o, 6.7 - p.s) + (await me.at()).yaw + A
      await lean(Math.sign(by), 0, 90)
      if (p.s > 3 && !shown) { shown = true; await me.picture('03_lean') }
    }
    await me.until('off into the snow', q => q.goal === 'Only snow'); await sleep(250); await me.picture('04_spill'); await sleep(700); await me.picture('05_sky')
    await me.until('up again', q => q.goal !== 'Only snow'); await sleep(300); await me.picture('06_up')
    await me.offered('Sit down on the sled'); await me.act(); await me.offered('Push off'); await sleep(500); await me.act()
    await lean(-1, 0, 500); await me.page.keyboard.press('KeyV')
  }
  const top = await down([[24, '07_bump'], [45, '08_second'], [46.4, '09_air'], [63, '10_out']])
  let p = await where()
  if (how === 'keys') await me.page.keyboard.press('KeyV')
  check(p.s > 50 && top > 4, `${name}: down to ${p.s.toFixed(0)} m, ${top.toFixed(1)} m/s at the fastest`)
  await me.offered('Take the rope'); await me.act(); await sleep(600)
  await me.walk(...hill(56, 0), 0.8); await me.picture('11_rope')
  if (how === 'leave') {
    await me.leave(); await me.until('it lets go', q => !mine(q).active && !q.goal)
    await me.load(); const q = await me.quest()
    check(!mine(q).active && mine(q).progress === 'Now up again', `${name}: left at the foot, reloaded: "${mine(q).progress}"`)
    await me.there((await listed()).here - 1); await me.walk(...hill(-2.9, 1.4), 0.5); await face(...hill(-0.9, 1.9))
    await me.offered('Go on sledding'); await me.act(); await me.until('it goes on', q => mine(q).active && q.goal.startsWith('Take the rope'))
    return 'halfway'
  }
  await me.walk(...hill(38, 0), 0.8); if (!me.touch) { await me.page.keyboard.press('KeyV'); await sleep(700); await me.picture('12_up'); await me.page.keyboard.press('KeyV') }
  await me.walk(...hill(20, 0), 0.8); await me.walk(...hill(1.6, 1.2), 0.6); await face(...hill(-0.9, 1.9))
  await me.offered('Tell her about it'); await me.picture('13_tell'); await me.act()
  await me.offered('Sign her cast', 25000); await me.act(); await sleep(1400); await me.picture('14_sign')
  await me.until('done', q => !mine(q).active && !q.goal, 9000)
  await me.offered('One more run', 25000); says('and once more, if one likes'); await me.picture('15_again')
}
