#!/usr/bin/env node
// Plays the quests in real Chrome as a visitor would, once by keys and once by thumbs, and (leave) stops halfway, reloads and
// goes on. Checks every step and takes pictures. The parts run side by side, a browser each; about a minute.
//   node tools/quests.mjs OUTDIR [keys] [touch] [leave] [show_keys] [show_touch] [show_leave] [show_whole]
// (needs WINTER_CITY in a git worktree, as shot.mjs does). keys, touch, leave: Nora's list. show_*: the Merriwick; its show is
// skipped through from the first scene to the last, but in show_whole (four minutes, by name only), which sits through it.
// Env: TIME=17 WEATHER=snow (what the pictures show), VIEW=third, UPRIGHT=1 (the phone held so).
// The player walks by real keys or touches; only the turning (keys) is handed to the engine as so much mouse.
import puppeteer from 'puppeteer-core'
import { spawn } from 'node:child_process'
import { createServer } from 'node:net'
import { mkdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
const [out = '/tmp/winter-quests', ...asked] = process.argv.slice(2)
const parts = asked.length ? asked : ['keys', 'touch', 'leave', 'show_keys', 'show_touch', 'show_leave']
mkdirSync(out, { recursive: true })
const port = await new Promise(done => { const s = createServer().listen(0, () => { const { port } = s.address(); s.close(() => done(port)) }) })
// URL= uses a server that's already running.
const server = process.env.URL ? null : spawn(join(import.meta.dirname, '../node_modules/.bin/vite'), ['--port', String(port), '--strictPort'], { cwd: join(import.meta.dirname, '..'), stdio: 'ignore' })
const url = process.env.URL ?? `http://localhost:${port}/`
for (let k = 0; k < 300; k++) { try { await fetch(url); break } catch { await new Promise(r => setTimeout(r, 100)) } }
process.on('exit', () => server?.kill())
const launch = () => puppeteer.launch({
  executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--hide-scrollbars', '--mute-audio'],
})
let failed = 0
const check = (ok, what) => { if (!ok) failed++; console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`) }
const sleep = ms => new Promise(r => setTimeout(r, ms))
// Bryant Park's own grid: x along the rink, z across it, from its middle.
const A = -29 * Math.PI / 180, C = Math.cos(A), S = Math.sin(A)
const park = (x, z) => [165 + C * x + S * z, 471.5 + C * z - S * x]

/** A visitor: `hands` presses what's offered and walks, by keys or by touch. */
async function visit({ touch, viewport }, name) {
  const context = await launch(), page = await context.newPage(), bad = []
  await page.setViewport(viewport)
  page.on('pageerror', e => bad.push(String(e.stack ?? e)))
  page.on('console', m => { if (m.type() === 'error' || m.type() === 'warn') bad.push(m.text()) })
  page.on('response', r => { if (r.status() >= 400) bad.push(`${r.status()} ${r.url()}`) })
  const cdp = await page.createCDPSession()
  const fingers = (type, points) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: points.map(([x, y, id]) => ({ x, y, id })) })
  const me = {
    page, bad, context,
    async load() {
      await page.goto(`${url}?cover&time=${process.env.TIME ?? 16.6}&weather=${process.env.WEATHER ?? 'flurries'}`)
      await page.waitForSelector('#walk:not([hidden])', { timeout: 60000 })
      await (touch ? page.tap('#walk') : page.click('#walk'))
      await sleep(700)
    },
    at: () => page.evaluate(() => {
      const { engine: e, game } = winter, p = e.blood_alloc(256, 16) >>> 0
      try { e.game_facts(game, p, 64); const f = new Float32Array(e.memory.buffer, p, 4); return { x: f[0], y: f[1], z: f[2], yaw: f[3] } } finally { e.blood_free(p, 256) }
    }),
    quest: () => page.evaluate(() => winter.quests()),
    mode: () => page.evaluate(() => winter.page().mode),
    picture: what => page.screenshot({ path: resolve(out, `${name}_${what}.png`) }),
    async until(what, test, ms = 9000) {
      const end = Date.now() + ms
      for (;;) {
        const q = await me.quest()
        if (await test(q)) return q
        if (Date.now() > end) { check(false, `${name}: ${what} (${JSON.stringify({ ...q, quests: undefined })})`); await me.picture('failed'); throw new Error(what) }
        await sleep(60)
      }
    },
    /** Does what's offered. */
    act: () => touch ? page.tap('#prompt') : page.keyboard.press('KeyE'),
    async offered(text, ms) { return me.until(`offered "${text}"`, q => q.prompt.includes(text), ms) },
    async turn(to) {
      for (let k = 0; k < 40; k++) {
        const p = await me.at(), by = Math.atan2(Math.sin(to - p.yaw), Math.cos(to - p.yaw))
        if (Math.abs(by) < 0.04) return
        await me.look(-by / 0.0022)
      }
    },
    /** So many pixels of a mouse to the right (a finger's count for three). */
    async look(px) {
      if (!touch) { await page.evaluate(x => winter.input(3, 0, x, 0), px); return sleep(30) }
      const w = viewport.width * 0.72, h = viewport.height * 0.42, by = Math.max(-90, Math.min(90, px / 3))
      await fingers('touchStart', [[w, h, 2]])
      for (let k = 1; k <= 3; k++) await fingers('touchMove', [[w + by * k / 3, h, 2]])
      await fingers('touchEnd', [])
      await sleep(30)
    },
    /** Walks to a spot, round nothing: give it a way that's clear. */
    async walk(x, z, near = 0.6) {
      const left = [viewport.width * 0.2, viewport.height - 110]
      const aim = p => Math.atan2(p.x - x, p.z - z)
      await me.turn(aim(await me.at()))
      if (touch) { await fingers('touchStart', [[...left, 1]]); await fingers('touchMove', [[left[0], left[1] - 60, 1]]) } else await page.keyboard.down('KeyW')
      const end = Date.now() + 20000
      let p = await me.at()
      const run = Math.hypot(p.x - x, p.z - z) > 4
      if (run) await (touch ? page.evaluate(() => winter.input(1, 16)) : page.keyboard.down('ShiftLeft'))
      while (Math.hypot(p.x - x, p.z - z) > near && Date.now() < end) {
        const to = aim(p), by = Math.atan2(Math.sin(to - p.yaw), Math.cos(to - p.yaw))
        if (run && Math.hypot(p.x - x, p.z - z) < 2.5) await page.evaluate(() => winter.input(2, 16))
        // (One hand steers while the other walks; the engine takes the small turns directly.)
        if (Math.abs(by) > 0.03) await page.evaluate(v => winter.input(3, 0, v, 0), -by / 0.0022 * 0.6)
        await sleep(40)
        p = await me.at()
      }
      if (touch) await fingers('touchEnd', []); else await page.keyboard.up('KeyW')
      if (run) await (touch ? page.evaluate(() => winter.input(2, 16)) : page.keyboard.up('ShiftLeft'))
      check(Math.hypot(p.x - x, p.z - z) <= near, `${name}: walked to ${x.toFixed(0)}, ${z.toFixed(0)} (${Math.hypot(p.x - x, p.z - z).toFixed(1)} m off)`)
      await sleep(250)
    },
    async sheet() {
      if (touch) await page.tap('#menu')
      else { await page.evaluate(() => document.exitPointerLock()); await sleep(300); if (!(await page.evaluate(() => winter.page().open))) await page.keyboard.press('Escape') }
      await sleep(400)
    },
    async there(which = 0) {
      await me.sheet()
      await page.evaluate(k => [...document.querySelectorAll('.quest button')].filter(b => b.textContent === 'Take me there')[k].click(), which)
      await page.waitForFunction(() => !winter.page().travelling, { timeout: 20000 })
      await sleep(600)
    },
    async leave() { await (touch ? page.tap('#goal-leave') : page.keyboard.press('KeyX')) },
    async sip() { await (touch ? page.tap('#use') : page.keyboard.press('KeyQ')) },
  }
  return me
}

/** Nora's list, from the page's list of things to do to the star on the tree. */
async function market(me, name) {
  const halfway = name === 'leave'
  await me.load()
  if (process.env.VIEW === 'third') await (name === 'touch' ? me.page.tap('#b-view') : me.page.keyboard.press('KeyV'))
  let q = await me.quest()
  check(q.quests.length > 0 && q.quests[0].name === "Nora's list" && !q.quests[0].active && !q.goal && !q.prompt, `${name}: on the list, and nothing asked of anyone yet`)
  await me.sheet(); await me.picture('sheet')
  await me.page.evaluate(() => document.querySelector('#back').click()); await sleep(300)
  await me.there()
  await me.offered('Talk to the woman'); await me.picture('01_nora')
  await me.act()
  q = await me.until('Nora speaks', q => q.say.startsWith('Nora|')); await sleep(300); await me.picture('02_talk')
  check((await me.mode()) === 'walk', `${name}: the key talks, and leaves the bike alone`)
  await me.offered('Take her list'); await me.act()
  q = await me.until('the list begins', q => q.quests[0].active && q.noteUp && q.goal)
  const gifts = q.note.split('|').slice(3, 7)
  check(gifts.length === 4 && new Set(gifts).size === 4, `${name}: four presents: ${gifts.join('; ')}`)
  await sleep(4200); await me.picture('03_list')

  // Down the row of stalls on the south side, buying what's offered, asking the way when nothing is.
  await me.walk(...park(31.5, 11)); await me.walk(...park(29, 22.4))
  let got = 0, asked = false, cocoa = halfway, left = false
  for (let j = 12; j >= 0 && (got < 4 || !cocoa); j--) {
    if (j === 4 || j === 8 || name === 'touch' && j % 2) continue
    if (left) break
    await me.walk(...park(-41 + 6.7 * j, 22.5), 0.45)
    const [sx, sz] = park(-41 + 6.7 * j, 25.4)
    let p = await me.at()
    await me.turn(Math.atan2(p.x - sx, p.z - sz)); await sleep(400)
    q = await me.quest()
    if (!q.prompt) { p = await me.at(); console.log(`     ${name}: nothing at stall ${j}, ${Math.hypot(p.x - sx, p.z - sz).toFixed(2)} m from its middle, turned ${(p.yaw - Math.atan2(p.x - sx, p.z - sz)).toFixed(2)}`); await me.picture(`nothing_${j}`) }
    for (;;) {
      q = await me.quest()
      if (q.prompt.startsWith('Buy the ')) {
        const what = q.prompt.slice(8), before = q.goal
        await me.act()
        await me.until('the vendor speaks', q => /^The .*\|/.test(q.say))
        await sleep(1450); await me.picture(`04_buying_${got + 1}`)
        q = await me.until(`${what} is mine`, q => q.goal !== before && q.quests[0].progress.startsWith(String(got + 1)))
        got++
        check(q.noteUp, `${name}: bought the ${what}: "${q.goal}"`)
        await sleep(1700)
        if (got === 1) await me.picture('05_struck')
      } else if (q.prompt === 'Get a hot chocolate' && !cocoa) {
        await me.act(); await sleep(3000); await me.picture('06_pouring')
        await me.until('a cup in the hand', q => q.use === 'Sip')
        await sleep(1200); await me.picture('07_cocoa')
        await me.sip(); await sleep(950); await me.picture('08_sip'); await sleep(1300)
        cocoa = true
        check(true, `${name}: got a hot chocolate and sipped it`)
      } else if (q.prompt === 'Ask the way' && !asked) {
        await me.act()
        q = await me.until('the vendor points', q => /^The .*\|/.test(q.say)); await sleep(700); await me.picture('09_way')
        check(/left|right|across|back to/i.test(q.say), `${name}: asked the way: "${q.say.split('|')[1]}"`)
        asked = true
        await sleep(3200)
      } else break
      if (halfway) break
      await sleep(400)
    }
    if (halfway && got) { left = true; break }
  }
  if (halfway) {
    // Enough of it: leave, come back another day, pick it up again.
    await me.leave()
    q = await me.until('it lets go', q => !q.quests[0].active && !q.goal && !q.noteUp)
    check(true, `${name}: left midway, nothing on screen, "${q.quests[0].progress}" kept`)
    await sleep(500); await me.picture('10_left')
    await me.load()
    q = await me.quest()
    check(!q.quests[0].active && !q.goal && q.quests[0].progress === '1 of 4 presents', `${name}: after a reload: "${q.quests[0].progress}", not started by itself`)
    await me.there(); await me.offered('Talk to Nora'); await me.act()
    await me.offered('Pick up where'); await me.act()
    q = await me.until('it goes on', q => q.quests[0].active && q.goal && q.note)
    const lines = q.note.split('|')
    check(lines.slice(3, 7).join() === gifts.join() && [1, 2, 4, 8].includes(Number(lines[1])), `${name}: the same list, one struck out`)
    await me.load()
    q = await me.until('it goes on by itself after a reload', q => q.quests[0].active)
    await me.there()
    q = await me.until('the goal is back', q => q.goal)
    check(true, `${name}: reloaded while at it: goes straight on, "${q.goal}"`)
    await me.sheet()
    await me.page.evaluate(() => [...document.querySelectorAll('.quest button')].find(b => b.textContent === 'Leave').click())
    await me.page.evaluate(() => document.querySelector('#back').click())
    await me.until('the list leaves it too', q => !q.quests[0].active && !q.goal)
    check(true, `${name}: left from the list as well`)
    check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
    return me.context.close()
  }
  check(got === 4, `${name}: all four presents, from one row of stalls`)
  q = await me.quest()
  check(/Nora/.test(q.goal), `${name}: "${q.goal}"`)

  await me.walk(...park(29, 22.4)); await me.walk(...park(31, 11)); await me.walk(...park(28.6, 4.8), 0.5)
  const nora = [189.07, 490.79]
  let p = await me.at()
  await me.turn(Math.atan2(p.x - nora[0], p.z - nora[1]))
  await me.offered('Give Nora the presents'); await me.picture('11_back'); await me.act()
  await me.until('a star to hang', q => q.goal.includes('star'), 20000); await sleep(800); await me.picture('12_star_in_hand')
  await me.walk(...park(31.4, 2.6), 0.5)
  p = await me.at()
  await me.turn(Math.atan2(p.x - 195.4, p.z - 488.4))
  await me.offered('Hang the star'); await me.act()
  await sleep(700); await me.picture('13_hanging'); await sleep(2800); await me.picture('14_up_the_tree'); await sleep(3600); await me.picture('15_music')
  const sounds = await me.page.evaluate(() => winter.sound.report().playing.join(' '))
  check(sounds.includes('market_music'), `${name}: the music box plays`)
  q = await me.until('done', q => !q.quests[0].active && q.quests[0].progress.startsWith('Done') && !q.goal)
  check(true, `${name}: done: "${q.quests[0].progress}"`)
  await sleep(4500)
  p = await me.at()
  await me.walk(...park(28.5, 1.5), 0.6)
  check(true, `${name}: and free to walk again`)
  await me.page.reload(); await me.page.waitForSelector('#walk:not([hidden])', { timeout: 60000 })
  q = await me.quest()
  check(!q.quests[0].active && q.quests[0].progress.startsWith('Done'), `${name}: still done after a reload`)
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}

/** An evening at the Merriwick: a ticket, the usher, the seat, the show from everywhere, and out into the evening. */
const SHOW = 1, along = [0.4848, -0.8746], off = [0.8746, 0.4848]
const front = (a, o) => [469.6 + along[0] * a + off[0] * o, -325.9 + along[1] * a + off[1] * o]
async function show(me, name) {
  const mine = q => q.quests[SHOW]
  const playing = () => me.page.evaluate(() => winter.sound.report().playing.find(v => v.startsWith('show_music')) ?? '')
  const buy = async () => {
    await me.there(SHOW); await sleep(500); await me.picture('01_front')
    const [x, z] = front(3.9, 7.0); await me.walk(x, z, 0.5)
    const p = await me.at(), [bx, bz] = front(3.9, 4.6)
    await me.turn(Math.atan2(p.x - bx, p.z - bz))
    await me.offered('Buy a ticket'); await me.picture('02_booth'); await me.act()
    await me.until('the box office speaks', q => q.say.startsWith('The box office|')); await sleep(1500); await me.picture('03_ticket')
    const q = await me.until('a ticket', q => mine(q).active && mine(q).progress === 'You have a ticket' && q.goal)
    check(true, `${name}: bought a ticket: "${q.goal}"`)
  }
  const enter = async () => {
    await me.walk(...front(0.2, 7.0), 0.5); await me.walk(...front(-0.2, 4.0), 0.5)
    const p = await me.at(), [ux, uz] = front(-0.95, 1.55)
    await me.turn(Math.atan2(p.x - ux, p.z - uz))
    await me.offered('Show your ticket'); await me.picture('04_usher'); await me.act()
    await me.until('the usher leads the way', q => q.goal === 'Follow the usher', 25000); await sleep(3200); await me.picture('05_aisle')
    const at = await me.at()
    check(at.y < -150, `${name}: inside`)
  }
  await me.load()
  let q = await me.quest()
  check(mine(q)?.name === 'First Snow at the Merriwick' && !mine(q).active, `${name}: on the list`)
  await buy()
  if (name === 'show_leave') {
    // The ticket outlives a reload; leaving in the middle puts one back on the sidewalk with it still good.
    await me.load(); q = await me.until('it goes on after a reload', q => mine(q).active)
    check(mine(q).progress === 'You have a ticket', `${name}: a ticket after a reload`)
    await me.there(SHOW); await enter()
    await me.offered('Take your seat'); await me.act()
    await me.offered('Watch from the balcony'); await sleep(1500); await me.leave()
    q = await me.until('out again', q => !mine(q).active && !q.goal && !q.prompt.includes('Watch'))
    await sleep(1800); await me.picture('06_left')
    let p = await me.at()
    check(p.y > 0 && Math.hypot(p.x - front(0, 6)[0], p.z - front(0, 6)[1]) < 1.5, `${name}: left midway, back on the sidewalk`)
    check(!(await playing()), `${name}: and the music with it`)
    check(mine(q).progress === 'You have a ticket', `${name}: the ticket's still good`)
    await me.walk(...front(1.5, 8.5), 0.6)
    // In once more, and the page reloaded from the seat.
    await enter(); await me.offered('Take your seat'); await me.act(); await me.offered('Watch from the balcony'); await sleep(800)
    await me.load(); await sleep(500)
    p = await me.at(); q = await me.quest()
    check(p.y > 0 && mine(q).progress === 'You have a ticket' && mine(q).active, `${name}: reloaded in the seat: outside, ticket in hand`)
    await me.leave(); await me.until('put away', q => !mine(q).active)
  } else {
    await enter()
    await me.offered('Take your seat'); if (name === 'show_whole') await sleep(4500); else await me.act()
    await me.offered('Watch from the balcony', 12000); await sleep(1500); await me.picture('06_seat')
    await me.look(300); await sleep(500); await me.picture('07_looking_round'); await me.look(-300)
    await me.until('the music plays', async () => !!(await playing()), 12000)
    check(true, `${name}: the band plays`)
    const skip = t => me.page.evaluate(t => winter.input(8, 20, t, 0), t)
    if (name === 'show_whole') {
      const end = Date.now() + 200000
      for (let k = 0; Date.now() < end && !(await me.quest()).prompt.includes('Go out'); k++) { await sleep(6000); await me.picture(`08_${String(k).padStart(2, '0')}`) }
    } else {
      await skip(22); await sleep(700)
      await me.offered('Watch from the balcony'); await me.act(); await sleep(2300); await me.picture('08_balcony')
      await me.offered('Watch from the wings'); await me.act(); await sleep(1000); await me.picture('09_wings')
      await me.offered('Let the view follow'); await me.act(); await sleep(1500); await me.picture('10_following')
      await me.offered('Back to your seat'); await me.act(); await sleep(2200)
      await me.offered('Watch from the balcony'); await me.sip(); await sleep(150)
      await skip(132); await sleep(1500); await me.picture('11_kicks')
      await skip(153); await sleep(1500); await me.picture('12_bows')
    }
    await me.offered('Go out into the evening', 20000); await me.picture('13_over'); await me.act()
    q = await me.until('out in the street', q => !mine(q).active && !q.goal, 6000)
    await sleep(2200); await me.picture('14_evening')
    const p = await me.at()
    check(p.y > 0, `${name}: out on the sidewalk`)
    check(mine(q).progress === 'Seen', `${name}: "${mine(q).progress}"`)
    const hour = await me.page.evaluate(() => winter.page().hour)
    check(hour === undefined || hour >= 17.7, `${name}: evening has come (${hour})`)
    await me.walk(...front(1.5, 8.5), 0.6)
    check(true, `${name}: and free to walk again`)
    await me.load(); q = await me.quest()
    check(mine(q).progress === 'Seen' && !mine(q).active, `${name}: remembered after a reload`)
  }
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}

const upright = !!process.env.UPRIGHT
const SCREENS = { keys: { viewport: { width: 1600, height: 900 } }, leave: { viewport: { width: 1200, height: 700 } }, touch: { touch: true, viewport: { width: upright ? 390 : 844, height: upright ? 844 : 390, deviceScaleFactor: 3, isMobile: true, hasTouch: true, isLandscape: !upright } } }
await Promise.all(parts.map(async part => {
  try { await (part.startsWith('show') ? show : market)(await visit(SCREENS[part] ?? SCREENS[{ show_touch: 'touch', show_leave: 'leave' }[part] ?? 'keys'], part), part) } catch (e) { failed++; console.log(`FAIL ${part}: stopped at ${e.message}`) }
}))
server?.kill()
console.log(failed ? `${failed} failed` : 'all passed')
process.exit(failed ? 1 : 0)
