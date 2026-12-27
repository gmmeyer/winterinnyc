#!/usr/bin/env node
// Drives the page in real Chrome as a visitor would, on a desktop and on a phone, checks what happens and takes
// pictures of it.   node tools/page.mjs OUTDIR        (needs WINTER_CITY in a git worktree, as shot.mjs does)
import puppeteer from 'puppeteer-core'
import { spawn } from 'node:child_process'
import { createServer } from 'node:net'
import { mkdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
const out = process.argv[2] ?? '/tmp/winter-page'
mkdirSync(out, { recursive: true })
const port = await new Promise(done => { const s = createServer().listen(0, () => { const { port } = s.address(); s.close(() => done(port)) }) })
// URL= uses a server that's already running.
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
const state = page => page.evaluate(() => winter.page())
const sounds = page => page.evaluate(() => winter.sound.report())
const moved = (a, b) => Math.hypot(a.x - b.x, a.z - b.z)

// Somebody who has seen how it begins (quests.mjs story-* plays that); `fresh`: somebody who hasn't.
async function open(viewport, query = '&time=14.6', fresh = false) {
  const context = await browser.createBrowserContext()
  const page = await context.newPage()
  await page.setViewport(viewport)
  const bad = []
  page.on('pageerror', e => bad.push(String(e.stack ?? e)))
  page.on('console', m => { if (m.type() === 'error' || m.type() === 'warn') bad.push(m.text()) })
  page.on('response', r => { if (r.status() >= 400) bad.push(`${r.status()} ${r.url()}`) })
  if (!fresh) await page.evaluateOnNewDocument(() => localStorage.getItem('winter.quests') ?? localStorage.setItem('winter.quests', 'story:1,1'))
  await page.goto(`${url}?cover${query}`)
  await page.waitForSelector('#walk:not([hidden])', { timeout: 60000 })
  return { page, bad, context }
}
// The mouse may be caught by the city: freeing it opens the settings, as Esc does.
async function openSheet(page) {
  await page.evaluate(() => document.exitPointerLock()); await sleep(300)
  if (!(await state(page)).open) await page.keyboard.press('Escape')
  await sleep(400)
}
const picture = (page, name) => page.screenshot({ path: resolve(out, `${name}.png`) })

// ---- Somebody new ----
{
  const { page, bad, context } = await open({ width: 1600, height: 900 }, '', true)
  check(await page.$eval('#walk', b => b.textContent) === 'Click to wake up', 'somebody new wakes up at home')
  check(!bad.length, `no errors ${bad.slice(0, 4).join(' | ')}`)
  await context.close()
}

// ---- Somebody who's back ----
{
  const { page, bad, context } = await open({ width: 1600, height: 900 }, '')
  check(await page.$eval('#walk', b => b.textContent) === 'Click to come in', 'whoever has seen that starts at home')
  check(!bad.length, `no errors ${bad.slice(0, 4).join(' | ')}`)
  await context.close()
}

// ---- A desktop ----
{
  const { page, bad, context } = await open({ width: 1600, height: 900 })
  check(await page.$eval('#walk', b => b.textContent) === 'Click to walk', 'with a time in the address one starts out on the street')
  await picture(page, 'desktop_cover')
  const before = await state(page)
  await page.keyboard.down('KeyW'); await sleep(500); await page.keyboard.up('KeyW')
  check(moved(await state(page), before) < 0.05, 'keys do nothing before the walk starts')
  await page.click('#walk'); await sleep(800)
  const start = await state(page)
  await page.keyboard.down('KeyW'); await sleep(2000)
  const walking = await sounds(page)
  await page.keyboard.up('KeyW'); await sleep(600)
  check(moved(await state(page), start) > 1.5, `W walks (${moved(await state(page), start).toFixed(1)} m)`)
  check(walking.state === 'running' && walking.decoded === walking.files, `sound runs, ${walking.decoded}/${walking.files} files decoded`)
  console.log('     playing: ' + walking.playing.join(' '))
  await openSheet(page)
  check((await state(page)).open, 'Esc opens the settings')
  await picture(page, 'desktop_settings')
  const inSheet = await state(page)
  await page.keyboard.down('KeyW'); await sleep(400); await page.keyboard.up('KeyW')
  check(moved(await state(page), inSheet) < 0.05, 'keys stay with the settings while open')
  await page.keyboard.press('Escape'); await sleep(300)
  check(!(await state(page)).open, 'Esc closes them')
  await page.evaluate(() => document.exitPointerLock()); await sleep(200)
  if ((await state(page)).open) { await page.keyboard.press('Escape'); await sleep(300) }
  await page.click('#menu'); await sleep(300)
  check((await state(page)).open, 'the button opens them')
  await page.keyboard.press('Escape'); await sleep(300)

  await openSheet(page)
  await page.$eval('#time', el => { el.value = 19; el.dispatchEvent(new Event('input', { bubbles: true })) })
  await page.click('#weather input[value="2"] + span'); await sleep(600)
  let s = await state(page)
  check(Math.abs(s.hour - 19) < 0.05 && s.weather === 2, `time and weather set (${s.hour.toFixed(2)}, ${s.weather})`)
  const places = await page.$$('#places button')
  check(places.length === 14, `${places.length} places`)
  await page.evaluate(() => [...document.querySelectorAll('#places button')].find(b => b.textContent === 'Rockefeller Center').click())
  await page.waitForFunction(() => !winter.page().travelling, { timeout: 15000 })
  await sleep(1500)
  s = await state(page)
  check(Math.hypot(s.x - 634, s.z + 51) < 3, `Go to arrives (${s.x.toFixed(0)}, ${s.z.toFixed(0)}, yaw ${s.yaw.toFixed(0)})`)
  await sleep(8000)
  console.log('     playing at night in snow: ' + (await sounds(page)).playing.join(' '))
  await picture(page, 'desktop_rockefeller_night_snow')

  // A change of quality reloads and comes back to the same spot.
  await openSheet(page)
  await Promise.all([page.waitForNavigation(), page.click('#quality input[value="medium"] + span')])
  await page.waitForSelector('#walk:not([hidden])', { timeout: 60000 }); await sleep(1500)
  s = await state(page)
  check(Math.hypot(s.x - 634, s.z + 51) < 3 && Math.abs(s.hour - 19) < 0.2 && s.weather === 2, `quality change keeps place, time and weather (${s.x.toFixed(0)}, ${s.z.toFixed(0)}, ${s.hour.toFixed(2)}, ${s.weather})`)
  check(await page.evaluate(() => JSON.parse(localStorage.getItem('winter.settings')).quality) === 'medium', 'quality remembered')
  check(!bad.length, `no errors ${bad.slice(0, 4).join(' | ')}`)
  await context.close()
}

// ---- A phone, held both ways; touches go through Chrome's own input ----
for (const [name, width, height] of [['landscape', 844, 390], ['portrait', 390, 844], ['narrow', 360, 740]]) {
  const { page, bad, context } = await open({ width, height, deviceScaleFactor: 3, isMobile: true, hasTouch: true, isLandscape: width > height })
  await picture(page, `phone_${name}_cover`)
  await page.tap('#walk'); await sleep(1500)
  await picture(page, `phone_${name}`)
  const cdp = await page.createCDPSession()
  const touch = (type, points) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: points.map(([x, y, id]) => ({ x, y, id })) })
  const start = await state(page)
  // Left thumb pushes the stick forward while the right one drags to look.
  const left = [width * 0.2, height - 110], right = [width * 0.75, height * 0.45]
  await touch('touchStart', [[...left, 1]])
  await touch('touchMove', [[left[0], left[1] - 60, 1]])
  await touch('touchStart', [[left[0], left[1] - 60, 1], [...right, 2]])
  for (let k = 1; k <= 10; k++) { await touch('touchMove', [[left[0], left[1] - 60, 1], [right[0] - k * 4, right[1], 2]]); await sleep(30) }
  await sleep(1500)
  if (name === 'landscape') await picture(page, 'phone_stick')
  await touch('touchEnd', [])
  await sleep(600)
  const walked = await state(page)
  check(moved(walked, start) > 1.5, `${name}: the stick walks (${moved(walked, start).toFixed(1)} m)`)
  const turned = walked.yaw - start.yaw
  check(turned > 8 && turned < 30, `${name}: dragging looks (${turned.toFixed(1)} degrees for 40 px)`)
  await sleep(600)
  check(moved(await state(page), walked) < 0.3, `${name}: letting go stops`)

  // Run is a switch.
  await page.tap('#b-run')
  check(await page.$eval('#b-run', b => b.getAttribute('aria-pressed')) === 'true', `${name}: run switches on`)
  const dash = async () => {
    const from = await state(page)
    await touch('touchStart', [[...left, 1]]); await touch('touchMove', [[left[0], left[1] - 60, 1]]); await sleep(1500); await touch('touchEnd', [])
    await sleep(300)
    return moved(await state(page), from)
  }
  // (A passer-by in the way stops one, as they should: then once more, when they've gone.)
  let ran = await dash()
  if (ran <= 4) { console.log(`     ${name}: held up after ${ran.toFixed(1)} m, once more`); await sleep(4000); ran = await dash() }
  // (what's within 2.5 m ahead or beside, when something was in the way)
  const around = await page.evaluate(() => {
    const { engine: e, game } = winter, p = e.blood_alloc(4096, 16) >>> 0
    const list = what => { const n = e.game_near(game, what, 2.5, p, 120), d = [...new Float32Array(e.memory.buffer, p, n * 6)]; return Array.from({ length: n }, (_, k) => [d[k * 6], d[k * 6 + 1]]) }
    const people = list(1), cars = list(0); e.game_facts(game, p, 18)
    const f = [...new Float32Array(e.memory.buffer, p, 18)]; e.blood_free(p, 4096)
    const from = l => l.map(([x, z]) => `${(x - f[0]).toFixed(1)},${(z - f[2]).toFixed(1)}`).join(' ')
    return `at ${f[0].toFixed(1)},${f[2].toFixed(1)} yaw ${f[3].toFixed(2)} speed ${f[5].toFixed(1)} breath ${f[16].toFixed(2)}, people ${from(people)}, cars ${from(cars)}`
  })
  check(ran > 4, `${name}: running (${ran.toFixed(1)} m in 1.5 s${ran > 4 ? '' : `; ${around}`})`)
  await page.tap('#b-run'); await page.tap('#b-jump'); await page.tap('#b-bike'); await page.tap('#b-view'); await sleep(300)
  check((await state(page)).view === 'third', `${name}: view switches`)

  const fit = await page.evaluate(() => [...document.querySelectorAll('#buttons button, #menu, #where')].every(el => { const r = el.getBoundingClientRect(); return r.left >= 0 && r.top >= 0 && r.right <= innerWidth && r.bottom <= innerHeight }))
  check(fit, `${name}: everything on screen`)
  await page.tap('#menu'); await sleep(500)
  await picture(page, `phone_${name}_settings`)
  const sheet = await page.$eval('#sheet', el => ({ wide: el.scrollWidth, width: el.clientWidth }))
  check(sheet.wide <= sheet.width + 1, `${name}: settings fit sideways (${sheet.wide}/${sheet.width})`)
  await page.tap('#back'); await sleep(300)
  check(!(await state(page)).open, `${name}: back to the walk`)
  check(!bad.length, `${name}: no errors ${bad.slice(0, 4).join(' | ')}`)
  await context.close()
}
await browser.close(); server?.kill()
console.log(failed ? `${failed} failed` : 'all passed')
process.exit(failed ? 1 : 0)
