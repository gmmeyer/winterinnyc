// The album for quests.mjs. album-keys: a save from before there was one gives its stamps in one quiet line; the tree, a dozen steps in the
// snow and a look back at them earn more; J opens the book. album-touch: the same book by thumbs, from the settings. album-old: a save
// nobody could read, and one from a later version with more stamps than there are now. album-long: the ones that take many walks (Broadway,
// Fifth along the park, the rinks, the weathers, both rivers), each piece of them walked or ridden on the ground there is; album-hours: the ones
// for an hour, a place or a sky. Both begin with nothing, and their clock runs faster than ours. album-street: a lamp post, a bell, a kilometer,
// one's own window and the book itself; album-falls: down on the ice, and a snowball down the collar. (All three towers: decks-edge.)
const SET = { hour: 1, weather: 2 }
const sleep = ms => new Promise(r => setTimeout(r, ms))
import { loaded } from './loaded.mjs'
import { clock } from './quests_subway.mjs'
const RIVERS = 16, FIFTH = 17, BROADWAY = 18, TREE = 19, MALL = 21, RINKS = 22, BRIDGE = 23, DAWN = 24, MIDNIGHT = 25, WEATHERS = 26, PRINTS = 27, WINDOW = 30, BELL = 31, KILOMETER = 32, LAMP = 35, FLAKE = 38, FELL = 39, COLLAR = 40, SMALL_HOURS = 41, BOOK = 43
/// album.blood's marks on Broadway, and its rinks.
const MARKS = [[-2345, 5887], [-1899, 5109], [-1440, 4371], [-956, 3607], [-495, 2827], [-329, 1931], [-227, 1078], [-88, 247], [256, -671], [286, -1572], [336, -2475], [759, -3367], [1199, -4146], [1512, -4990], [1978, -5835], [2368, -6552], [2800, -7318], [3267, -8160], [3695, -8933], [3966, -9793], [4319, -10583], [4622, -11392], [5100, -12033], [5946, -12486], [6635, -13186], [7071, -13938]]
const RINK_SPOTS = [[598, -71], [165, 471], [931, -1086]]
/// From the Hudson to the East River on foot, round the island's foot.
const SHORE = [[-2656, 6126], [-2589, 6213], [-2556, 6264], [-2526, 6250], [-2470, 6225], [-2410, 6225], [-2274, 6285], [-2240, 6278], [-2143, 6256]]

/// Lorraine's rooms: a place in the house's own meters (as quests_story.mjs has it).
const HOME = (x, z) => [654.99 + Math.cos(-.5088) * x + Math.sin(-.5088) * z, -2679.405 + Math.cos(-.5088) * z - Math.sin(-.5088) * x]

export async function album(me, name, check) {
  const { page } = me
  const state = () => page.evaluate(() => winter.album())
  const has = async k => (await state()).days[k] > 0
  const seed = kept => page.evaluate(k => localStorage.setItem('winter.quests', k), kept)
  const kept = () => page.evaluate(() => localStorage.getItem('winter.quests') ?? '')
  const until = async (what, test, ms = 8000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(80)) if (await test()) { check(true, `${name}: ${what}`); return true } check(false, `${name}: ${what}`); await me.picture('failed'); return false }
  const put = async (x, z, yaw) => { await page.evaluate((x, z, y) => { winter.input(8, 3, x, z); winter.input(8, 4, y, 0) }, x, z, yaw); await sleep(500); await page.waitForFunction(() => winter.settled(), { timeout: 60000, polling: 200 }); await sleep(300) }
  const tip = to => page.evaluate(to => { const { engine: e, game } = winter, p = e.blood_alloc(256, 16) >>> 0; e.game_facts(game, p, 64); const now = new Float32Array(e.memory.buffer, p, 5)[4]; e.blood_free(p, 256); winter.input(3, 0, 0, -(to - now) / .0022) }, to)
  const fast = n => page.evaluate(n => { window.__speed = n }, n)
  const set = (what, v) => page.evaluate((c, v) => winter.input(8, c, v, 0), what, v)
  /** Ahead for so many meters, wherever that leads; how far it went. */
  const ahead = async (m, ms = 15000) => {
    const p = await me.at(); await page.evaluate(() => { winter.input(1, 87); winter.input(1, 16) }); let gone = 0
    for (const end = Date.now() + ms; Date.now() < end && gone < m; await sleep(40)) { const q = await me.at(); gone = Math.hypot(q.x - p.x, q.z - p.z) }
    await page.evaluate(() => { winter.input(2, 87); winter.input(2, 16) }); return gone
  }
  async function long() {
    if (process.env.RIVERS) { await me.load('&walk'); return rivers() }
    await me.load('&walk&bike&at=-2345,0,5887,-30,0')
    // Broadway: at every mark there's a street to ride.
    const short = []
    for (const [k, [x, z]] of MARKS.entries()) {
      const [u, v] = MARKS[k + 1] ?? [2 * x - MARKS[k - 1][0], 2 * z - MARKS[k - 1][1]], yaw = Math.atan2(x - u, z - v)
      let m = 0
      // (In the roadway, wherever that is: some marks are on the islands in the middle.)
      for (const aside of [0, 9, -9, 5, -5]) { await put(x + Math.cos(yaw) * aside, z - Math.sin(yaw) * aside, yaw * 180 / Math.PI); await fast(3); m = await ahead(24, 4000); await fast(1); if (m >= 23) break }
      if (m < 23) short.push(`${k}: ${m.toFixed(0)} m`)
      if (process.env.WHERE) await me.picture(`mark_${k}`)
    }
    check(!short.length, `${name}: 26 stretches of Broadway ridden ${short.join(', ')}`)
    await until('Broadway, all of it', () => has(BROADWAY))
    // Fifth along the park, a stretch at a time.
    for (let k = 0; k < 14; k++) { const up = (k + .3) * 4180 / 14; await put(1051 + .4848 * up, -714 - .8746 * up, -29); await fast(3); await ahead(36, 6000); await fast(1) }
    await until('Fifth, the whole length of the park', () => has(FIFTH))
    // The rinks, on foot.
    await me.load('&walk')
    for (const [x, z] of RINK_SPOTS) { await put(x + 34, z + 8, 90); await ahead(7, 5000); await sleep(300) }
    await until('three rinks', () => has(RINKS))
    // Every weather, a short walk in each.
    for (const w of [0, 1, 2, 3]) { await set(SET.weather, w); await put(1036, -1322, -29); await fast(2); await ahead(30); await fast(1) }
    await until('four weathers', () => has(WEATHERS))
    await rivers()
  }
  /** From one river to the other without being taken anywhere. */
  async function rivers() {
    await put(...SHORE[0], 180); await fast(3); for (const [x, z] of SHORE.slice(1)) { if (await has(RIVERS)) break; await me.walk(x, z, 3); if (process.env.WHERE) await me.picture(`shore_${x}`) } await fast(1)
    if (process.env.WHERE) await me.picture('river'); await until('from river to river', () => has(RIVERS)); await me.picture('01_all')
  }
  async function hours() {
    await me.load('&walk&time=6.6')
    await set(SET.hour, 6.6); await put(1036, -1322, -29); await fast(2); await ahead(64); await fast(1)
    await until('a walk at dawn', () => has(DAWN)); await until('along the Mall', () => has(MALL))
    await set(SET.hour, 23.7); await set(SET.weather, 3); await put(1036, -1322, -29); await sleep(1500); await fast(2); await ahead(48); await fast(1)
    await until('a storm at midnight', () => has(MIDNIGHT))
    await tip(1.2); await until('a flake on the tongue', () => has(FLAKE))
    await set(SET.weather, 1); await set(SET.hour, 3.5); await put(13, -67, 160); await ahead(15); await until('Times Square with nobody in it', () => has(SMALL_HOURS)); await me.picture('01_times')
    await set(SET.hour, 14)
    // On a bridge's walk, over the river.
    await put(-936, 5806, -137); await ahead(20); await until('out on the bridge', () => has(BRIDGE)); await me.picture('02_bridge')
  }
  async function street() {
    await me.load('&walk')
    // A lamp post on W 57th's block by the park, from four meters: snow off the ground, and level at the pole.
    const [x, z] = [1062.14, -593.69]
    for (const from of [0, 1.57, 3.14, -1.57]) {
      if (await has(LAMP)) break
      await put(x + Math.sin(from) * 4, z + Math.cos(from) * 4, from * 180 / Math.PI)
      const p = await me.at(); await me.turn(Math.atan2(p.x - x, p.z - z)); await tip(.1)
      const q = async ms => { await page.keyboard.down('KeyQ'); await sleep(ms); await page.keyboard.up('KeyQ') }
      await q(100); await sleep(1300); await q(1000); await sleep(1500); await me.picture('01_lamp')
    }
    await until('a lamp post hit with a snowball', () => has(LAMP))
    // The bell, at whoever is ahead.
    await me.load('&walk&bike&at=13,0,-67,160,0&time=13')
    for (let k = 0; k < 24 && !await has(BELL); k++) { await page.keyboard.press('Space'); await sleep(250); await me.look(700) }
    await until('somebody waves back at a bell', () => has(BELL)); await me.picture('02_bell')
    // A kilometer round and round on the Great Lawn, where there's nobody at that hour.
    await set(SET.hour, 5); await put(1600, -2586, 0); await fast(3)
    await page.evaluate(() => { winter.input(1, 87); winter.input(1, 65) }); let rode = 0, was = await me.at()
    for (const end = Date.now() + 100000; Date.now() < end && !await has(KILOMETER); await sleep(60)) { const p = await me.at(); rode += Math.hypot(p.x - was.x, p.z - was.z); was = p }
    await page.evaluate(() => { winter.input(2, 87); winter.input(2, 65) }); await fast(1); console.log(`     ${name}: rode ${rode.toFixed(0)} m`)
    await until('a kilometer without touching anyone', () => has(KILOMETER), 1000); await me.picture('03_kilometer')
    // Home: snow through the window, then the book on the table.
    await page.evaluate(() => localStorage.setItem('winter.quests', 'story:1,1;' + (localStorage.getItem('winter.quests') ?? '').replace(/story:[^;]*;?/, '')))
    await page.goto(new URL('?cover', page.url()).href); await loaded(page, me.bad); await page.click('#walk'); await sleep(1800); await me.picture('04_home'); await set(SET.weather, 2); await me.walk(...HOME(2.4, -1.6), .35); await me.turn(-.5088 + Math.PI)
    await until('snow from one\'s own window', () => has(WINDOW), 12000); await me.picture('04_window')
    await me.walk(...HOME(1.6, -4.9), .4); { const p = await me.at(), [u, v] = HOME(.6, -4.5); await me.turn(Math.atan2(p.x - u, p.z - v)) }
    await me.offered('Open the album'); await me.act(); await until('the book is open', async () => (await state()).open)
    await until('and that is a stamp too', () => has(BOOK)); await sleep(700); await me.picture('05_book')
  }
  async function falls() {
    // Into the rink's wall at full speed.
    await me.load(); await me.there(1); await me.offered('Rent a pair of skates'); await me.act()
    const spot = (along, out) => [605.80 - .485 * along + .874 * out, -67.04 + .874 * along + .485 * out]
    await me.until('skates in the hand', q => q.goal.includes('gate') && q.prompt.includes('Hand the skates back'), 12000)
    await me.walk(...spot(.3, 4.2), .5); await me.walk(...spot(0, 1.9), .4); await me.offered('Lace up'); await me.act(); await sleep(4300)
    for (let k = 0; k < 8 && !await has(FELL); k++) { await me.turn(-.35 + k * 2.9); await page.evaluate(() => winter.input(1, 16)); await me.push('W'); await sleep(5000) }
    await me.push(''); await page.evaluate(() => winter.input(2, 16)); await until('down on the ice', () => has(FELL)); await me.picture('01_down')
    // In the middle of the snowball fight, standing still.
    await me.load('&walk&at=799.5,0,-1612.5,236,0'); await me.offered('Join the snowball fight'); await me.act(); await me.until('the round begins', q => q.goal.startsWith('Knock the hats off'))
    await page.evaluate(() => winter.input(8, 3, 805, -1611.6))
    await until('one down the collar', () => has(COLLAR), 60000); await me.picture('02_collar')
  }
  const J = () => page.evaluate(() => (document.querySelector('#album[open]') ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyJ', bubbles: true })))
  const own = { long, hours, street, falls }[name.split('-')[1]]
  if (own) { if (own !== falls) await page.evaluateOnNewDocument(clock, 60); await own(); check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`); return me.context.close() }
  await me.load()

  if (name.endsWith('old')) {
    for (const [what, save] of [['nonsense', 'album:x,,9;strolls:-1;{{{'], ['another version', 'album:9,1,2,3;market:0'], ['a cut-off one', 'album:1,20000;str']]) {
      await seed(save); await me.load(); await sleep(1500)
      const a = await state(); check(a.of === 52 && a.days.every(d => d === 0 || d === 20000), `${name}: ${what} is taken calmly (${a.got} stamps)`)
    }
    // Sixty stamps in some later winter: they're all still there after this one has written.
    await seed(`album:1,${Array.from({ length: 60 }, (_, k) => k === 5 || k === 59 ? 20000 + k : 0).join(',')}`); await me.load(); await sleep(1200)
    await put(575, -68, 0); await me.turn(Math.atan2(575 - 579.5, -68 + 81.4)); await tip(.7)
    await until('the tree earns its stamp', () => has(TREE))
    const now = (await kept()).match(/album:([\d,]+)/)[1].split(',').map(Number); check(now.length === 61 && now[6] === 20005 && now[60] === 20059 && now[TREE + 1] > 20000, `${name}: and stamps from a later version are kept (${now.length - 1} of them)`)
  } else {
    // Played before there was an album.
    await seed('market:1,3,77,15,1,1,400,0;skating:1,5,2,2;mitten:1,2,1'); await me.load()
    // (Said once one has taken a few steps, not over the first look at the city.)
    const p = await me.at(); await me.walk(p.x - Math.sin(p.yaw) * 3, p.z - Math.cos(p.yaw) * 3, 1)
    await until('what was done before is in it, in one line', async () => { const a = await state(); return a.got === 3 && a.line.includes('three stamps') })
    await me.picture('01_line')
    await sleep(7500); check((await state()).line === '', `${name}: and the line goes away by itself`)
    await put(575, -68, 0); await me.turn(Math.atan2(575 - 579.5, -68 + 81.4)); await tip(.7)
    await until('the tree earns its stamp', () => has(TREE)); await sleep(700); await me.picture('02_new')
    check((await state()).line.includes('New in your album: Under') && (await me.mode()) === 'walk', `${name}: "${(await state()).line.split('¢').pop()}", and nothing stops`)
    if (!me.touch) {
      await put(1036, -1322, -22); await tip(-.05); for (const k of [1, 2, 3]) await me.walk(1036 + 1.6 * k, -1322 - 3.3 * k, .4)
      const p = await me.at(); await me.turn(p.yaw + Math.PI); await tip(-.45); await until('a look back at one\'s own steps', () => has(PRINTS))
      await J()
    } else {
      await me.sheet(); await page.evaluate(() => document.querySelector('#open-album').scrollIntoView({ block: 'center' })); await sleep(300); await page.tap('#open-album')
    }
    await until('the book opens', async () => (await state()).open)
    await sleep(500); await me.picture('03_book')
    const seen = await page.evaluate(() => ({ got: document.querySelectorAll('.places .got').length, empty: document.querySelectorAll('.places .empty').length, hints: [...document.querySelectorAll('.places .empty span')].every(s => s.textContent.length > 8) }))
    check(seen.got === (me.touch ? 4 : 5) && seen.got + seen.empty === 52 && seen.hints, `${name}: ${seen.got} stamps, ${seen.empty} frames, each with a hint`)
    await page.evaluate(() => document.querySelector('.places .got button').scrollIntoView({ inline: 'start' })); await sleep(500)
    await (me.touch ? page.tap('.places .got button') : page.click('.places .got button')); await sleep(400)
    check(await page.evaluate(() => !document.querySelector('#close-up').hidden), `${name}: one held up to the light`); await me.picture('04_one')
    await page.evaluate(() => document.querySelector('#close-up button').click()); await sleep(200)
    if (me.touch) await page.tap('#album-close'); else await J()
    await until('and shut', async () => !(await state()).open, 3000)
    const before = (await state()).got; await me.load(); await sleep(1500); const a = await state()
    check(a.got === before && a.line === '', `${name}: ${a.got} stamps after a reload, and nothing announced twice`)
  }
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}
