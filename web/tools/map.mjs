#!/usr/bin/env node
// The map, in real Chrome: opened by key, button, settings and touch; oneself in the right place, facing the right way; dragged, pinched
// and zoomed; travel and the way shown; nothing on it that one hasn't met; and what it does down in the subway, in a theater seat and at home.
//   node tools/map.mjs OUTDIR [keys] [touch] [places]        (needs WINTER_CITY in a git worktree; URL= uses a server that's running)
// Env: TIME=20 (what the pictures show). The parts run one after another in one browser; under a minute.
import puppeteer from 'puppeteer-core'
import { spawn } from 'node:child_process'
import { createServer } from 'node:net'
import { mkdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
const [out = '/tmp/winter-map', ...asked] = process.argv.slice(2)
mkdirSync(out, { recursive: true })
const port = await new Promise(done => { const s = createServer().listen(0, () => { const { port } = s.address(); s.close(() => done(port)) }) })
const server = process.env.URL ? null : spawn(join(import.meta.dirname, '../node_modules/.bin/vite'), ['--port', String(port), '--strictPort'], { cwd: join(import.meta.dirname, '..'), stdio: 'ignore' })
const url = process.env.URL ?? `http://localhost:${port}/`
for (let k = 0; k < 300; k++) { try { await fetch(url); break } catch { await new Promise(r => setTimeout(r, 100)) } }
process.on('exit', () => server?.kill())
const browser = await puppeteer.launch({
  executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--hide-scrollbars', '--mute-audio'],
})
let failed = 0
const check = (ok, what) => { if (!ok) failed++; console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`) }
const sleep = ms => new Promise(r => setTimeout(r, ms))

/** `begin`: where, as in the address; `saved`: the quests' own notes (the first morning is over in all of them). */
async function visit(viewport, begin, saved = 'story:1,1') {
  const context = await browser.createBrowserContext(), page = await context.newPage(), bad = [], fetched = []
  await page.setViewport(viewport)
  page.on('pageerror', e => bad.push(String(e.stack ?? e)))
  page.on('console', m => { if (m.type() === 'error' || m.type() === 'warn') bad.push(m.text()) })
  page.on('response', r => { if (r.status() >= 400) bad.push(`${r.status()} ${r.url()}`) })
  page.on('request', r => { if (/map\/sheet|map\.bin/.test(r.url())) fetched.push(r.url()) })
  if (saved) await page.evaluateOnNewDocument(s => localStorage.getItem('winter.quests') ?? localStorage.setItem('winter.quests', s), saved)
  await page.goto(`${url}?cover${begin}`)
  await page.waitForSelector('#walk:not([hidden])', { timeout: 60000 })
  await (viewport.hasTouch ? page.tap('#walk') : page.click('#walk'))
  await sleep(900)
  const me = {
    page, bad, fetched, context,
    map: () => page.evaluate(() => winter.map()),
    game: () => page.evaluate(() => winter.page()),
    caught: () => page.evaluate(() => document.pointerLockElement?.tagName ?? ''),
    picture: name => page.screenshot({ path: resolve(out, `${name}.png`) }),
    until: test => page.waitForFunction(test, { timeout: 20000, polling: 50 }),
    async unfolded() { await me.until(() => winter.map().open && winter.map().ready && winter.map().marks); await sleep(500); return me.map() },
    async listed(name) { await page.evaluate(n => [...document.querySelectorAll('.map-list button')].find(b => b.textContent === n).click(), name); await sleep(900) },
    names: () => page.$$eval('.map-list button', all => all.map(b => b.textContent)),
    press: text => page.evaluate(t => [...document.querySelectorAll('.map-card button')].find(b => b.textContent === t).click(), text),
    async done(name) { check(!bad.length, `${name}: no errors ${bad.slice(0, 4).join(' | ')}`); await context.close() },
  }
  return me
}
const off = (a, b) => Math.abs(((a - b) % 360 + 540) % 360 - 180)
const TIME = `&time=${process.env.TIME ?? 14}`

async function keys() {
  const me = await visit({ width: 1440, height: 900 }, `&walk&bike&at=186,0,492,-62,0${TIME}`), { page } = me
  check(!me.fetched.length, 'keys: nothing of the map is fetched before it opens')
  check(await page.$eval('#hints', h => h.textContent.includes('M map')), 'keys: "M map" among the hints')
  await page.keyboard.press('KeyE'); await me.until(() => winter.page().mode === 'walk' && winter.map().bike); await sleep(500)
  await page.keyboard.down('KeyW'); await sleep(900)
  await page.keyboard.press('KeyM')
  let m = await me.unfolded(), g = await me.game()
  await page.keyboard.up('KeyW')
  check(m.open && !(await me.caught()), 'keys: M opens it, and frees the mouse')
  await sleep(700); const still = await me.game(); await sleep(600)
  check(Math.hypot((await me.game()).x - still.x, (await me.game()).z - still.z) < .02, 'keys: one stands still, though W was held as it opened')
  m = await me.map(); await me.picture('keys_1_open')
  const box = await page.$eval('#map-body', b => { const r = b.getBoundingClientRect(); return [r.x, r.y, r.width, r.height] })
  check(m.me.x > box[0] && m.me.x < box[0] + box[2] && Math.abs(m.me.y - box[1] - box[3] / 2) < 30, `keys: centered on oneself (${m.me.x.toFixed(0)}, ${m.me.y.toFixed(0)} in ${box.map(Math.round)})`)
  check(Math.hypot(m.here.x - still.x, m.here.z - still.z) < 1 && off(m.me.turn, -still.yaw - 29) < 2, `keys: where one is, facing as one does (${m.me.turn.toFixed(0)}°)`)
  // Bryant Park's mark is a few meters off, so it must be a few pixels off too: the drawing agrees with the game.
  const park = m.marks.find(k => k.name === 'Bryant Park')
  check(park && Math.hypot(park.x - m.me.x, park.y - m.me.y) < 70, 'keys: Bryant Park is right beside one')
  check(m.marks.some(k => k.id === 'bike') || (await me.names()).includes('Your bike'), 'keys: the bike one got off is on it')
  // What's known and what isn't.
  const names = await me.names(), told = (await page.evaluate(() => winter.quests())).quests
  const listed = await page.$$eval('.quest h3, .quest strong, .quest b', all => all.map(b => b.textContent)).catch(() => [])
  const hidden = told.filter((q, k) => k >= 7 && !q.met), seen = [...names, ...m.marks.map(k => k.name)]
  check(told.length > 8 && hidden.length > 0 && hidden.every(q => !seen.includes(q.name)), `keys: ${hidden.length} things not met yet aren't on it (${told.length} there are; ${listed.length} in the settings)`)
  check(['Home', 'Times Square', 'Wall Street', "Nora's list"].every(n => names.includes(n)), `keys: home, the famous places and the known quests are (${names.length} in the list)`)
  // Wheel and drag.
  const k0 = m.view.k, at = [m.me.x + 200, m.me.y - 100]
  await page.mouse.move(...at); await page.mouse.wheel({ deltaY: -400 }); await sleep(500)
  const nearer = await me.map(); check(nearer.view.k > k0 * 1.2, `keys: the wheel brings it closer (${k0.toFixed(2)} to ${nearer.view.k.toFixed(2)})`)
  await page.mouse.down(); await page.mouse.move(at[0] - 60, at[1] + 40, { steps: 4 }); await page.mouse.move(at[0] - 120, at[1] + 80, { steps: 4 }); await sleep(120); await page.mouse.up(); await sleep(400)
  m = await me.map(); check(Math.abs(m.me.x - nearer.me.x + 120) < 12 && Math.abs(m.me.y - nearer.me.y - 80) < 12 && !m.chosen, `keys: dragging moves it with the hand (${(m.me.x - nearer.me.x).toFixed(0)}, ${(m.me.y - nearer.me.y).toFixed(0)}), and chooses nothing`)
  for (let k = 0; k < 9; k++) { await page.keyboard.press('Minus'); await sleep(60) } await sleep(500)
  m = await me.map(); await me.picture('keys_2_whole')
  check(m.marks.filter(k => k.id.startsWith('station')).length <= 3, 'keys: far off, at most the three nearest stations')
  await page.keyboard.press('Digit0'); await sleep(700)
  m = await me.map(); check(Math.abs(m.me.y - box[1] - box[3] / 2) < 30, 'keys: 0 comes back to oneself')
  // A click on a place; Esc folds it up, and the mouse is caught again.
  const spot = m.marks.find(k => k.name === 'Bryant Park'); await page.mouse.click(spot.x, spot.y); await sleep(300)
  check(!!(await me.map()).chosen && await page.$eval('.map-card', c => !c.hidden && /from here|there/.test(c.textContent)), `keys: a click on a place tells of it (${(await me.map()).chosen})`)
  await page.keyboard.press('Escape'); await sleep(500)
  g = await me.game(); check(!(await me.map()).open && !g.open && await me.caught() === 'CANVAS', 'keys: Esc folds it up, no settings behind it, and the mouse is caught again')
  await page.keyboard.press('KeyM'); await sleep(400); await page.keyboard.press('KeyM'); await sleep(500)
  check(!(await me.map()).open && await me.caught() === 'CANVAS', 'keys: M folds it up as well')
  // The way there.
  await page.keyboard.press('KeyM'); await me.unfolded(); await me.listed('Times Square'); await me.press('Show me the way'); await sleep(500)
  m = await me.map(); g = await me.game()
  const to = Math.atan2(0 - g.x, -(0 - g.z)) * 180 / Math.PI + g.yaw
  check(!m.open && m.hint.startsWith('Times Square, ') && off(m.turned, to) < 3, `keys: the way there, quietly: "${m.hint}", ${m.turned.toFixed(0)}°`)
  await me.picture('keys_3_way')
  // Travel, from the list as opened by the settings.
  await page.evaluate(() => document.exitPointerLock()); await sleep(300); if (!(await me.game()).open) await page.keyboard.press('Escape'); await sleep(400)
  await page.click('#open-map'); m = await me.unfolded(); check(m.open && !(await me.game()).open, 'keys: the settings open it, and close')
  await me.listed('Washington Square'); await me.press('Take me there')
  await me.until(() => !winter.page().travelling && Math.hypot(winter.page().x + 968.4, winter.page().z - 2959) < 5); await sleep(400)
  check(!(await me.map()).open && !(await me.map()).way && await me.caught() === 'CANVAS', 'keys: "Take me there" goes there, and the mouse is caught')
  // Another sheet's keys and this one's don't mix.
  await page.keyboard.press('KeyJ'); await sleep(500); await page.keyboard.press('KeyM'); await sleep(300)
  check(!(await me.map()).open && (await page.$eval('#album', d => d.open)), "keys: it doesn't open over the album")
  await page.keyboard.press('Escape'); await sleep(500)
  // Closed, it draws nothing.
  const drawn = await page.evaluate(async () => { let n = 0; const p = CanvasRenderingContext2D.prototype, f = p.setTransform; p.setTransform = function (...a) { n++; return f.apply(this, a) }; await new Promise(r => setTimeout(r, 1200)); p.setTransform = f; return n })
  check(drawn === 0, 'keys: folded up, it draws nothing')
  await me.done('keys')
}

async function touch() {
  for (const [name, viewport] of [['upright', { width: 390, height: 844, deviceScaleFactor: 3, isMobile: true, hasTouch: true }], ['sideways', { width: 844, height: 390, deviceScaleFactor: 3, isMobile: true, hasTouch: true, isLandscape: true }]]) {
    // (One small thing met: the mitten.)
    const me = await visit(viewport, `&walk&at=186,0,492,-62,0${TIME}`, 'story:1,1;mitten:1,1,0,0'), { page } = me, cdp = await page.createCDPSession()
    const fingers = (type, points) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: points.map(([x, y, id]) => ({ x, y, id })) })
    await me.picture(`${name}_0_street`)
    await page.tap('#b-map'); let m = await me.unfolded(); await me.picture(`${name}_1_open`)
    const box = await page.$eval('#map-body', b => { const r = b.getBoundingClientRect(); return [r.width, r.height] })
    check(box[0] === viewport.width && box[1] === viewport.height, `${name}: the button opens it, over the whole screen`)
    const met = (await page.evaluate(() => winter.quests().quests)).filter((q, k) => k >= 7 && q.met).map(q => q.name), names = await me.names()
    check(met.length === 1 && names.includes(met[0]), `${name}: the small one that's met is on it (${met})`)
    // Two fingers apart, about their middle.
    const x = viewport.width * .55, y = viewport.height * .55, before = m
    await fingers('touchStart', [[x - 30, y, 1], [x + 30, y, 2]])
    for (let k = 1; k <= 6; k++) { await fingers('touchMove', [[x - 30 - k * 5, y, 1], [x + 30 + k * 5, y, 2]]); await sleep(20) }
    await fingers('touchEnd', []); await sleep(500)
    m = await me.map(); check(Math.abs(m.view.k / before.view.k - 2) < .25 && !m.chosen, `${name}: a pinch to twice as far apart is twice as close (${(m.view.k / before.view.k).toFixed(2)})`)
    check(Math.hypot(m.me.x - x - 2 * (before.me.x - x), m.me.y - y - 2 * (before.me.y - y)) < 25, `${name}: about the middle of the fingers`)
    const was = m
    await fingers('touchStart', [[x, y, 1]]); for (let k = 1; k <= 5; k++) { await fingers('touchMove', [[x + k * 10, y - k * 8, 1]]); await sleep(25) } await sleep(150); await fingers('touchEnd', []); await sleep(400)
    m = await me.map(); check(Math.abs(m.me.x - was.me.x - 50) < 14 && Math.abs(m.me.y - was.me.y + 40) < 14, `${name}: one finger drags it (${(m.me.x - was.me.x).toFixed(0)}, ${(m.me.y - was.me.y).toFixed(0)})`)
    await page.tap('.map-list-button'); await sleep(400); await me.picture(`${name}_2_list`)
    await me.listed('Flatiron'); await me.picture(`${name}_3_place`)
    m = await me.map(); const flat = m.marks.find(k => k.name === 'Flatiron'), top = await page.$eval('.map-card', c => { const r = c.getBoundingClientRect(); return [r.left, r.top, r.right, r.bottom] })
    check(flat && !(flat.x > top[0] && flat.x < top[2] && flat.y > top[1] && flat.y < top[3]), `${name}: the place isn't under its own card`)
    const small = await page.$$eval('.map-card button:not([hidden]), .map-tools button, #map-close', all => all.filter(b => b.offsetWidth).map(b => [b.textContent || b.ariaLabel, b.offsetWidth, b.offsetHeight]).filter(b => b[1] < 40 || b[2] < 40))
    check(!small.length, `${name}: buttons fit for thumbs ${JSON.stringify(small)}`)
    const go = await page.evaluateHandle(() => [...document.querySelectorAll('.map-card button')].find(b => b.textContent === 'Take me there')); await go.asElement().tap()
    await me.until(() => !winter.page().travelling && Math.hypot(winter.page().x + 291, winter.page().z - 1711) < 5); await sleep(400)
    check(!(await me.map()).open, `${name}: "Take me there" goes there`)
    await page.tap('#b-map'); await sleep(500); await page.tap('#map-close'); await sleep(400)
    check(!(await me.map()).open, `${name}: × folds it up`)
    await me.done(name)
  }
}

async function places() {
  // Nobody has a map yet on the first morning.
  let me = await visit({ width: 1440, height: 900 }, '', '')
  await me.page.keyboard.press('KeyM'); await sleep(400)
  check(!(await me.map()).open && await me.page.$eval('#b-map', b => !b.offsetWidth), 'places: none in bed on the first morning')
  await me.done('first morning')
  // At home.
  me = await visit({ width: 1440, height: 900 }, '')
  await me.page.keyboard.press('KeyM'); let m = await me.unfolded(); await me.picture('places_1_home')
  const home = m.marks.find(k => k.name === 'Home'); check(home && Math.hypot(home.x - m.me.x, home.y - m.me.y) < 60, 'places: at home it says so')
  await me.listed('Bryant Park'); await me.press('Take me there')
  await me.until(() => !winter.page().travelling && Math.hypot(winter.page().x - 186, winter.page().z - 492) < 5)
  check(true, 'places: and one may leave from there')
  // In the theater: the seat keeps its picture, and the map goes from it.
  await me.page.evaluate(() => winter.input(8, 20, 30, 100)); await me.until(() => winter.page().mode === 'seat'); await sleep(800)
  await me.page.keyboard.press('KeyM'); await me.unfolded(); await me.picture('places_2_seat'); await me.page.keyboard.press('Escape'); await sleep(500)
  check((await me.game()).mode === 'seat' && !(await me.map()).open, 'places: folded up in the theater, one is still in the seat')
  await me.done('home and theater')
  // A quest that's on: its own ring, and what it says for now.
  me = await visit({ width: 1440, height: 900 }, `&walk&at=186,0,492,-62,0${TIME}`, 'story:1,1;carols:1,63,0,3,1,63')
  await me.until(() => winter.quests().goal); await me.page.keyboard.press('KeyM'); m = await me.unfolded()
  const goal = await me.page.evaluate(() => winter.quests().goal), told = await me.page.$eval('.map-list .goal', p => p.textContent).catch(() => '')
  await me.page.evaluate(() => document.querySelector('.map-list button.active').click()); await sleep(900); m = await me.map(); await me.picture('places_4_quest')
  check(told === goal && m.marks.filter(k => k.active).length === 1 && m.chosen === 'Washington Square', `places: the running quest is marked, once: "${goal}" at ${m.marks.find(k => k.active)?.name}`)
  await me.done('a quest')
  // Down in the subway, at Times Square: the map shows the street above.
  me = await visit({ width: 1440, height: 900 }, `&walk&at=${[-157.24 + Math.cos(-2.07) * 4.3, 0, 305.61 - Math.sin(-2.07) * 4.3, Math.atan2(-Math.cos(-2.07), Math.sin(-2.07)) * 180 / Math.PI + 180, -6]}${TIME}`)
  await me.until(() => winter.quests().prompt.includes('Down to the subway')); await me.page.keyboard.press('KeyE')
  await me.until(() => winter.map().open === false && winter.page().mode !== 'seat' && (() => { const { engine: e, game } = winter, p = e.blood_alloc(256, 16) >>> 0; try { e.game_facts(game, p, 64); return new Float32Array(e.memory.buffer, p, 1)[0] < -4000 } finally { e.blood_free(p, 256) } })()); await sleep(1500)
  await me.page.keyboard.press('KeyM'); m = await me.unfolded(); await me.picture('places_3_subway')
  check(m.here.below && Math.hypot(m.here.x + 157, m.here.z - 306) < 250, `places: in the subway it shows the street above (${m.here.x.toFixed(0)}, ${m.here.z.toFixed(0)})`)
  await me.listed('Union Square'); await me.press('Take me there')
  await me.until(() => !winter.page().travelling && Math.hypot(winter.page().x + 429, winter.page().z - 2571) < 5); await sleep(500)
  check(!(await me.map()).here.below, 'places: and one may go from down there')
  await me.done('subway')
}

const all = { keys, touch, places }
for (const name of asked.length ? asked : Object.keys(all)) try { await all[name]() } catch (error) { check(false, `${name}: ${error.message}`) }
await browser.close()
console.log(failed ? `${failed} failed` : `all well; pictures in ${out}`)
process.exit(failed ? 1 : 0)
