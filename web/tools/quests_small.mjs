// The small quests for quests.mjs, each start to finish as a visitor would, by keys or by thumbs: met by chance on the street
// (they aren't in the page's list until then), done with one's own steps, and remembered. mitten-leave drops it halfway, reloads and goes on.
const sleep = ms => new Promise(r => setTimeout(r, ms))
const NAMES = { mitten: 'The lost mitten', parcels: 'Three parcels', push: 'A push', stoop: 'The stoop' }

export async function small(me, name, check) {
  const [which, how] = name.split('-')
  const t = {
    me, name, check, how, id: which,
    mine: q => q.quests.find(k => k.name === NAMES[which]),
    says: what => check(true, `${name}: ${what}`),
    face: async (x, z) => { const p = await me.at(); await me.turn(Math.atan2(p.x - x, p.z - z)) },
    saved: async () => (await me.page.evaluate(() => localStorage.getItem('winter.quests') ?? '')).match(new RegExp(`${which}:([\\d,]+)`))?.[1].split(',').map(Number),
    /** What the page's list shows. */
    async listed() {
      await me.sheet()
      const all = await me.page.evaluate(() => [...document.querySelectorAll('#quests .quest, #quests .small-things')].map(e => e.textContent))
      const here = all.findIndex(e => e.includes(NAMES[which])), head = all.indexOf('Small things')
      await me.page.evaluate(() => document.querySelector('#back').click()); await sleep(300)
      return { here, under: head >= 0 && here > head }
    },
  }
  await { mitten, parcels, push, stoop }[which](t)
  const kept = await t.saved()
  check(kept?.[0] === 1 && kept[2] >= 1, `${name}: kept as "${which}:${kept}"`)
  await me.load()
  const q = await me.quest()
  check(t.mine(q) && !t.mine(q).active && !q.goal, `${name}: after a reload done, and nothing on: "${t.mine(q)?.progress}"`)
  const list = await t.listed()
  check(list.under, `${name}: in the list under "Small things"`)
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}

/** Her footprints from Barrow Street round two corners, over the snow to the steps on Grove. */
async function mitten({ me, name, check, how, mine, face, saved, listed, says }) {
  const WAY = [[-1610.5, 2881], [-1617.4, 2883.6], [-1628.2, 2888], [-1637, 2891.6], [-1650, 2896.9], [-1654.7, 2896.4], [-1658.3, 2888.9], [-1661.6, 2878.6], [-1666.2, 2870.7], [-1672.5, 2855.7], [-1679.3, 2840.6], [-1669.4, 2835.5], [-1657.6, 2831.2], [-1647.6, 2827.4], [-1642.6, 2825.2], [-1643.7, 2817], [-1644, 2813.2]]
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
