#!/usr/bin/env node
// Plays the quests in real Chrome as a visitor would, once by keys and once by thumbs, and (leave) stops halfway, reloads and
// goes on. Checks every step and takes pictures. The parts run side by side, a browser each; about a minute.
//   node tools/quests.mjs OUTDIR [keys] [touch] [leave] [skate] [skate-touch] [skate-leave] [show_keys] [show_touch] [show_leave] [show_whole]
//     [tree] [tree_touch] [tree_back] [tree_leave] [eve] [lights-keys] [lights-touch] [lights-leave] [carols-keys] [carols-touch] [carols-leave]
//     [snow-keys] [snow-touch] [snow-leave] [snow-throws] [mitten-keys] [mitten-touch] [mitten-leave] [parcels-keys]
//     [push-keys] [push-touch] [stoop-keys] [stoop-touch] [stoop-leave] [snowman-keys] [snowman-touch] [snowman-leave] [snowman-dress] [snowman-dress_touch]
//     [sled-keys] [sled-touch] [sled-leave] [favor-keys] [favor-touch] [favor-leave]
//     [windows-keys] [windows-touch] [windows-leave] [photo-keys] [photo-touch] [photo-leave] [album-keys] [album-touch] [album-old] [album-long] [album-hours] [album-street] [album-falls]
//     [story-keys] [story-touch] [story-home] [story-leave]
//     [decks-empire] [decks-trade] [decks-edge] [decks-touch] [decks-leave] [decks-look]
//     [bike-keys] [bike-touch]
//     [subway-keys] [subway-touch] [subway-leave] [subway-30] [subway-144] [subway-end] [subway-change] [subway-home]
// (needs WINTER_CITY in a git worktree, as shot.mjs does). keys, touch, leave: Nora's list. skate*: the rink. show_*: the Merriwick; its show is
// skipped through from the first scene to the last, but in show_whole (four minutes, by name only), which sits through it. tree*, eve: a tree home
// and Christmas Eve (quests_home.mjs). snow-*: the snowball fight (quests_snow.mjs).
// mitten-, parcels-, push-, stoop-, snowman-, sled-, favor-: the small ones met by chance (quests_small.mjs).
// lights-: the big tree (quests_lighting.mjs). carols-: the choir (quests_carols.mjs).
// windows-: the store windows (quests_windows.mjs). photo-: the family (quests_photo.mjs). album-: the stamps (quests_album.mjs). story-: the first
// morning (quests_story.mjs). decks-: the three towers (quests_decks.mjs). Every part
// ends with the ones it earned on the way.
// subway-: the red line and the lady with the cake (quests_subway.mjs); 30 and 144 are frames a second, end the whole line at night.
// bike-: a bike from the docks, left and found again (quests_bike.mjs; FILM=1 takes pictures as it's unlocked).
// Env: TIME=17 WEATHER=snow (what the pictures show), VIEW=third, UPRIGHT=1 (the phone held so).
// The player walks by real keys or touches; only the turning (keys) is handed to the engine as so much mouse.
import puppeteer from 'puppeteer-core'
import { loaded } from './loaded.mjs'
import { spawn } from 'node:child_process'
import { createServer } from 'node:net'
import { mkdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { lighting } from './quests_lighting.mjs'
import { carols } from './quests_carols.mjs'
import { snowballs, throws } from './quests_snow.mjs'
import { home } from './quests_home.mjs'
import { small } from './quests_small.mjs'
import { windows } from './quests_windows.mjs'
import { photo } from './quests_photo.mjs'
import { album } from './quests_album.mjs'
import { story } from './quests_story.mjs'
import { decks } from './quests_decks.mjs'
import { subway } from './quests_subway.mjs'
import { bikes } from './quests_bike.mjs'
const [out = '/tmp/winter-quests', ...asked] = process.argv.slice(2)
const parts = asked.length ? asked : ['keys', 'touch', 'leave', 'skate', 'skate-touch', 'skate-leave', 'show_keys', 'show_touch', 'show_leave', 'tree', 'tree_touch', 'tree_back', 'tree_leave', 'eve', 'lights-keys', 'lights-touch', 'lights-leave', 'carols-keys', 'carols-touch', 'carols-leave', 'snow-keys', 'snow-touch', 'snow-leave', 'snow-throws', 'mitten-keys', 'mitten-touch', 'mitten-leave', 'parcels-keys', 'push-keys', 'push-touch', 'stoop-keys', 'stoop-touch', 'stoop-leave', 'snowman-keys', 'snowman-touch', 'snowman-leave', 'snowman-dress', 'snowman-dress_touch', 'sled-keys', 'sled-touch', 'sled-leave', 'favor-keys', 'favor-touch', 'favor-leave', 'windows-keys', 'windows-touch', 'windows-leave', 'photo-keys', 'photo-touch', 'photo-leave', 'album-keys', 'album-touch', 'album-old', 'album-long', 'album-hours', 'album-street', 'album-falls', 'story-keys', 'story-touch', 'story-home', 'story-leave', 'decks-empire', 'decks-trade', 'decks-edge', 'decks-touch', 'decks-leave', 'decks-look', 'subway-keys', 'subway-touch', 'subway-leave', 'subway-30', 'subway-144', 'subway-end', 'subway-change', 'subway-home', 'bike-keys', 'bike-touch']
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
  const close = context.close.bind(context)
  context.close = async () => {
    const got = await page.evaluate(() => winter.album().days.flatMap((d, k) => d ? [k] : [])).catch(() => [])
    console.log(`     ${name}: stamps ${got.join(', ') || 'none'}`)
    await close()
  }
  const fingers = (type, points) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: points.map(([x, y, id]) => ({ x, y, id })) })
  let held = ''
  const me = {
    page, bad, context, touch, fingers,
    /** (`more`: a place to begin at, "&walk&at=x,0,z,yaw,pitch".) */
    async load(more = '') {
      await page.goto(`${url}?cover${more.includes('&time=') ? '' : `&time=${process.env.TIME ?? 16.6}`}&weather=${process.env.WEATHER ?? 'flurries'}${more}`)
      await loaded(page, bad)
      await (touch ? page.tap('#walk') : page.click('#walk'))
      await sleep(700)
    },
    at: () => page.evaluate(() => {
      const { engine: e, game } = winter, p = e.blood_alloc(256, 16) >>> 0
      try { e.game_facts(game, p, 64); const f = new Float32Array(e.memory.buffer, p, 6); return { x: f[0], y: f[1], z: f[2], yaw: f[3], speed: f[5] } } finally { e.blood_free(p, 256) }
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
    /** On skates: ahead ('W'), stop ('S') or let glide (''), by key or thumb. */
    async push(way) {
      if (way === held) return
      const left = [viewport.width * 0.2, viewport.height - 110]
      if (touch) {
        if (!way) await fingers('touchEnd', [])
        else { if (!held) await fingers('touchStart', [[...left, 1]]); await fingers('touchMove', [[left[0], left[1] + (way === 'W' ? -60 : 60), 1]]) }
      } else { if (held) await page.keyboard.up(`Key${held}`); if (way) await page.keyboard.down(`Key${way}`) }
      held = way
    },
    /** Skates to a spot and stops there. */
    async skate(x, z, near = 0.9) {
      const end = Date.now() + 25000
      let p = await me.at(), d = 99
      for (; Date.now() < end; await sleep(40)) {
        p = await me.at(); d = Math.hypot(p.x - x, p.z - z)
        if (d < near) { if (p.speed < 0.35) break; await me.push('S'); continue }
        const by = Math.atan2(Math.sin(Math.atan2(p.x - x, p.z - z) - p.yaw), Math.cos(Math.atan2(p.x - x, p.z - z) - p.yaw))
        await page.evaluate(v => winter.input(3, 0, v, 0), -by / 0.0022 * 0.7)
        await me.push(p.speed > Math.max(0.7, d * 0.7) ? p.speed > d * 1.1 ? 'S' : '' : 'W')
      }
      await me.push('')
      check(d < near + 0.3, `${name}: skated to ${x.toFixed(0)}, ${z.toFixed(0)} (${d.toFixed(1)} m off)`)
    },
    async sheet() {
      if (touch) await page.tap('#menu')
      else { await page.evaluate(() => document.exitPointerLock()); await sleep(300); if (!(await page.evaluate(() => winter.page().open))) await page.keyboard.press('Escape') }
      await sleep(400)
    },
    /** To a quest on the list, by its number there. */
    async there(which = 0) {
      await me.sheet()
      await page.evaluate(k => [...document.querySelectorAll('.quest')][k].querySelectorAll('button').forEach(b => { if (b.textContent === 'Take me there') b.click() }), which)
      await page.waitForFunction(() => !winter.page().travelling, { timeout: 20000 })
      await sleep(600)
    },
    async leave() { await (touch ? page.tap('#goal-leave') : page.keyboard.press('KeyX')) },
    /** Holds what sip taps; call what it returns to let go. */
    async hold() {
      if (!touch) { await page.keyboard.down('KeyQ'); return () => page.keyboard.up('KeyQ') }
      const b = await (await page.$('#use')).boundingBox()
      await fingers('touchStart', [[b.x + b.width / 2, b.y + b.height / 2, 3]])
      return () => fingers('touchEnd', [])
    },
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

/** The rink at Rockefeller Center: rent skates, once round with Posy, hand them back. */
async function skating(me, name) {
  const spot = (along, out) => [605.80 - 0.485 * along + 0.874 * out, -67.04 + 0.874 * along + 0.485 * out]
  const face = async (along, out) => { const p = await me.at(), [x, z] = spot(along, out); await me.turn(Math.atan2(p.x - x, p.z - z)) }
  const mine = async () => (await me.quest()).quests.find(q => q.name === 'On the ice')
  const until = (what, test, ms) => me.until(what, q => test(q, q.quests.find(q => q.name === 'On the ice')), ms)
  const lace = async () => {
    await me.act()
    await until('the keeper speaks', (q, m) => q.say.startsWith('The skate man|') && m.active); await sleep(1300); await me.picture('02_handed')
    await until('skates in the hand', q => q.goal.includes('gate') && q.prompt.includes('Hand the skates back'), 6000)
    await me.walk(...spot(0.3, 4.2), 0.5); await me.walk(...spot(0, 1.9), 0.4)
    await me.offered('Lace up'); await me.act(); await sleep(1300); await me.picture('03_lacing')
    await sleep(3000)
    const p = await me.at(); check(Math.hypot(p.x - spot(0, 0)[0], p.z - spot(0, 0)[1]) > 0.8, `${name}: laced up, on the ice`)
  }
  await me.load()
  let q = await me.quest(), m = await mine()
  check(m && !m.active && !q.goal && !q.prompt, `${name}: on the list, and nothing asked of anyone yet`)
  await me.there(1)
  await me.offered('Rent a pair of skates'); await me.picture('01_stand')
  await lace()
  // Off by oneself first.
  await me.turn(-0.35); await me.push('W'); await sleep(1900)
  let p = await me.at(); check(p.speed > 1.2 && p.speed < 6.3, `${name}: pushes off: ${p.speed.toFixed(1)} m/s`); await me.picture('04_skating')
  const sounds = await me.page.evaluate(() => winter.sound.report().playing.join(' ')); check(sounds.includes('skate_glide') && sounds.includes('skate_waltz'), `${name}: blades hiss, and the waltz plays`)
  await me.push('S'); await sleep(1500); await me.push(''); p = await me.at(); check(p.speed < 0.4, `${name}: stops`)
  if (name === 'skate-leave') {
    await me.leave()
    await until('it lets go', (q, m) => !m.active && !q.goal)
    p = await me.at(); await sleep(600); await me.picture('05_left')
    await me.push('W'); await sleep(900); await me.push('')
    const b = await me.at(); check(Math.hypot(b.x - p.x, b.z - p.z) > 0.5, `${name}: left midway, out of the skates, and walks (${Math.hypot(b.x - p.x, b.z - p.z).toFixed(1)} m)`)
    await me.load()
    m = await mine(); check(!m.active && m.progress === 'You have skated', `${name}: after a reload: "${m.progress}", not started by itself`)
    await me.there(1); await me.offered('Rent skates again'); await lace()
    await me.page.reload(); await me.page.waitForSelector('#walk:not([hidden])', { timeout: 60000 }); await (me.touch ? me.page.tap('#walk') : me.page.click('#walk')); await sleep(700)
    q = await me.quest(); check(!q.goal && !(await mine()).active, `${name}: reloaded on the ice: the skates are back at the stand`)
    await me.there(1); await me.offered('Rent skates again'); await me.act()
    await until('skates in the hand', q => q.prompt.includes('Hand the skates back'), 6000); await me.act()
    await until('handed back unused', (q, m) => !m.active && !q.goal); check(true, `${name}: handed back without skating`)
    // Taken away while on the ice.
    await sleep(500); await me.offered('Rent skates again'); await lace(); await me.there(0)
    await until('left behind', (q, m) => !m.active && !q.goal.includes('skate')); check(true, `${name}: going elsewhere from the ice ends it`)
    check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
    return me.context.close()
  }
  await me.skate(...spot(-2.9, -2.0)); await face(-3.2, -0.62)
  await me.offered('Talk to the girl'); await me.picture('05_posy'); await me.act()
  await me.offered('Take her hand'); await me.act()
  await until('hand in hand', q => q.goal.includes('Posy')); await sleep(1200); await me.picture('06_hand')
  // Round with the rest, from point to point of an oval.
  const [C, S] = [Math.cos(61 * Math.PI / 180), Math.sin(61 * Math.PI / 180)], end = Date.now() + 75000
  let shots = 0, fast = 0
  for (let n = 0; ; n++) {
    p = await me.at(); fast = Math.max(fast, p.speed)
    if ((await mine()).progress.includes('all the way')) break
    if (Date.now() > end) { check(false, `${name}: round in time`); throw new Error('the lap') }
    const dx = p.x - 597.94, dz = p.z + 71.36, a = Math.atan2((S * dx + C * dz) / 5.2, (C * dx - S * dz) / 13) - 0.5, u = Math.cos(a) * 13, v = Math.sin(a) * 5.2
    const to = Math.atan2(p.x - (597.94 + C * u + S * v), p.z - (-71.36 + C * v - S * u)), by = Math.atan2(Math.sin(to - p.yaw), Math.cos(to - p.yaw))
    await me.page.evaluate(v => winter.input(3, 0, v, 0), -by / 0.0022 * 0.6); await me.push('W')
    if (n % 60 === 40 && shots < 3) await me.picture(`07_round_${++shots}`)
    await sleep(50)
  }
  await me.push('S'); check(fast < 3.4, `${name}: once round with Posy, no faster than ${fast.toFixed(1)} m/s`)
  await sleep(1000); await me.push(''); await face(-3.2, -0.62)
  await until('she tells her grandfather', q => q.say.includes('Did you see'), 15000); await sleep(500); await me.picture('08_grandpa')
  await me.skate(...spot(0, -1.4)); await me.offered('Step off'); await me.act()
  await until('off the ice', q => q.goal.startsWith('Hand the skates back')); await me.picture('09_off')
  await me.walk(...spot(0.3, 4.3), 0.5); await me.walk(...spot(2.86, 4.5), 0.5); await face(2.86, 1.5)
  await me.offered('Hand the skates back'); await me.act()
  await until('handed back', (q, m) => !m.active && !q.goal && q.say.startsWith('The skate man')); await me.picture('10_done')
  m = await mine(); check(m.progress === 'Posy has been all the way round', `${name}: done: "${m.progress}"`)
  await me.page.reload(); await me.page.waitForSelector('#walk:not([hidden])', { timeout: 60000 })
  m = await mine(); check(!m.active && m.progress === 'Posy has been all the way round', `${name}: still so after a reload`)
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}

/** An evening at the Merriwick: a ticket, the usher, the seat, the show from everywhere, and out into the evening. */
const SHOW = 2, along = [0.4848, -0.8746], off = [0.8746, 0.4848]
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
    // Taken elsewhere from the seat.
    await me.there(SHOW); await enter(); await me.offered('Take your seat'); await me.act(); await me.offered('Watch from the balcony'); await sleep(1500)
    check((await me.page.evaluate(() => winter.page().mode)) === 'seat', `${name}: no walking buttons in the seat`)
    await me.there(0); await sleep(500)
    p = await me.at(); q = await me.quest()
    check(p.y > 0 && Math.hypot(p.x - front(0, 6)[0], p.z - front(0, 6)[1]) > 100 && !mine(q).active && mine(q).progress === 'You have a ticket' && !(await playing()), `${name}: going elsewhere from the seat ends it, and the ticket's still good`)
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
Object.assign(SCREENS, { skate: SCREENS.keys, 'skate-touch': SCREENS.touch, 'skate-leave': SCREENS.leave })
// JOBS= at once: more, and their steps come too late on a busy machine.
const todo = [...parts]
await Promise.all(Array.from({ length: Number(process.env.JOBS ?? 4) }, async () => { for (let part; (part = todo.shift());) {
  try {
    const little = /^(mitten|parcels|push|stoop|snowman|sled|favor)-(\w+)$/.exec(part)
    if (little) await small(await visit(SCREENS[little[2].endsWith('touch') ? 'touch' : little[2]] ?? SCREENS.keys, part), part, check)
    else if (part === 'snow-throws') await throws(launch, url, check, out)
    else if (part.startsWith('snow-')) await snowballs(await visit(SCREENS[part.slice(5)], part), part, check)
    else if (part.startsWith('lights-')) await lighting(await visit(SCREENS[part.slice(7)], part), part, check)
    else if (part.startsWith('carols-')) await carols(await visit(SCREENS[part.slice(7)], part), part, check)
    else if (part.startsWith('windows-')) await windows(await visit(SCREENS[part.slice(8)], part), part, check)
    else if (part.startsWith('photo-')) await photo(await visit(SCREENS[part.slice(6)], part), part, check)
    else if (part.startsWith('decks-')) await decks(await visit(SCREENS[part.slice(6)] ?? SCREENS.keys, part), part, check)
    else if (part.startsWith('subway-')) await subway(await visit(SCREENS[part.slice(7)] ?? SCREENS.leave, part), part, check)
    else if (part.startsWith('bike-')) await bikes(await visit(SCREENS[part.slice(5)], part), part, check)
    else if (part.startsWith('album-')) await album(await visit(SCREENS[part.slice(6)] ?? SCREENS.leave, part), part, check)
    else if (part.startsWith('story-')) await story(await visit(SCREENS[part.slice(6)] ?? SCREENS.keys, part), part, { check, sleep, url })
    else await (/^tree|^eve/.test(part) ? (me, name) => home(me, name, { check, sleep }) : part.startsWith('show') ? show : part.startsWith('skate') ? skating : market)(await visit(SCREENS[part] ?? SCREENS[{ show_touch: 'touch', show_leave: 'leave', tree_touch: 'touch', tree_leave: 'leave' }[part] ?? 'keys'], part), part)
  } catch (e) { failed++; console.log(`FAIL ${part}: stopped at ${e.message}`) }
} }))
server?.kill()
console.log(failed ? `${failed} failed` : 'all passed')
process.exit(failed ? 1 : 0)
