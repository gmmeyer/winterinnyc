// The snowball fight, played by quests.mjs: a round from the call across the snow to the cocoa and a rematch, by keys and by
// touch; leaving and reloading in the middle; and (throws) how balls fly, whatever the frame rate, and that they go through nothing.
import { resolve } from 'node:path'
const sleep = ms => new Promise(r => setTimeout(r, ms))
const HATS = [[803.3, -1589.7], [806.7, -1588.9], [810.2, -1589.8]]
const turn = (from, to) => Math.atan2(Math.sin(to - from), Math.cos(to - from))

/** In the page: what `game_snow` tells (blood/snowballs.blood, facts), and the player's place and eyes. */
const look = page => page.evaluate(() => {
  const { engine: e, game } = winter, p = e.blood_alloc(2048, 16) >>> 0
  try {
    e.game_facts(game, p, 24)
    const m = [...new Float32Array(e.memory.buffer, p, 24)]
    const f = [...new Float32Array(e.memory.buffer, p, e.game_snow(game, p, 512))]
    return { x: m[0], y: m[1], z: m[2], yaw: m[3], pitch: m[4], eye: m.slice(13, 16), step: f[0], hands: f[1], ours: f[2], theirs: f[3], stoop: f[4], wins: f[6], snowy: f[7],
      balls: Array.from({ length: 12 }, (_, k) => f.slice(8 + k * 8, 16 + k * 8)), team: Array.from({ length: f[5] }, (_, k) => f.slice(104 + k * 8, 112 + k * 8)) }
  } finally { e.blood_free(p, 2048) }
})

export async function snowballs(me, name, check) {
  const { page } = me, touch = name === 'snow-touch', leaves = name === 'snow-leave'
  const middle = async sel => page.evaluate(s => { const r = document.querySelector(s).getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2] }, sel)
  /** Scoops, aims at a hat and throws. By touch one thumb does it all: down on the button, drag to aim, let go. */
  // (The others may end the round at any moment: then there's no throw.)
  const pelt = async ([x, z], picture) => {
    if ((await me.quest()).use !== 'Throw') {
      await me.until('snow to scoop', q => q.use === 'Scoop' || q.goal.startsWith('Shake'))
      if ((await look(page)).step !== 1) return
      await (touch ? page.tap('#use') : page.keyboard.press('KeyQ'))
      await me.until('a ball in the hand', q => q.use === 'Throw' || q.goal.startsWith('Shake'))
      if ((await look(page)).step !== 1) return
    }
    const off = async () => { const s = await look(page), dx = s.eye[0] - x, dz = s.eye[2] - z; return [turn(s.yaw, Math.atan2(dx, dz)), Math.atan2(25.27 - s.eye[1], Math.hypot(dx, dz)) - s.pitch] }
    await me.turn((await look(page)).yaw + (await off())[0])
    let dragged = 0
    if (touch) {
      let [px, py] = await middle('#use')
      await me.fingers('touchStart', [[px, py, 3]])
      for (let k = 0; k < 4; k++) { const [yaw, pitch] = await off(); px -= yaw / 0.0022 / 1.7; py -= pitch / 0.0022 / 1.7; dragged += Math.abs(yaw) + Math.abs(pitch); await me.fingers('touchMove', [[px, py, 3]]); await sleep(60) }
    } else {
      await page.keyboard.down('KeyQ')
      const [yaw, pitch] = await off()
      await page.evaluate((x, y) => winter.input(3, 0, x, y), -yaw / 0.0022, -pitch / 0.0022)
    }
    await sleep(850)
    const left = (await off()).map(Math.abs)
    if (picture) await me.picture(picture)
    if (touch) await me.fingers('touchEnd', []); else await page.keyboard.up('KeyQ')
    await sleep(120)
    if (picture) await me.picture(picture + '_thrown')
    return { left, dragged, ball: (await look(page)).balls.some(b => b[0] && b[7] === 50) }
  }

  await me.load()
  if (process.env.VIEW === 'third') await (touch ? page.tap('#b-view') : page.keyboard.press('KeyV'))
  let q = await me.quest()
  check(q.quests[4]?.name === 'A snowball fight' && !q.quests[4].active, `${name}: on the list, not started`)
  await me.there(4)
  await me.offered('Join the snowball fight'); await me.picture('01_call')
  await me.act()
  q = await me.until('the round begins', q => q.quests[4].active && q.goal.startsWith('Knock the hats off'))
  check(true, `${name}: joined: "${q.goal}"`)
  await me.walk(801.6, -1612.4, 0.5); await me.walk(804.9, -1611.7, 0.4)
  await me.turn(Math.PI)
  await me.until('one can duck', q => q.duck === 'Duck')
  await (touch ? page.tap('#duck') : page.keyboard.press('KeyC')); await sleep(700)
  let s = await look(page); await me.picture('02_duck')
  check(s.stoop > 0.95 && s.eye[1] - s.y < 1.0, `${name}: ducks behind the wall, the eyes ${(s.eye[1] - s.y).toFixed(2)} m up`)
  await (touch ? page.tap('#duck') : page.keyboard.press('KeyC')); await sleep(700)
  s = await look(page)
  check(s.stoop < 0.1, `${name}: and stands up again`)

  const first = await pelt(HATS[1], '03_throw')
  check(first.ball && first.left.every(a => a < 0.02), `${name}: a throw, aimed to ${(Math.max(...first.left) * 57.3).toFixed(1)}°${touch ? ' by the thumb that holds it' : ''}`)
  let thrown = 1, seen = false
  const end = Date.now() + 75000
  while (Date.now() < end) {
    s = await look(page)
    if (s.step !== 1 || leaves && s.theirs < 3) break
    if (s.snowy && !seen) { seen = true; await me.picture('04_snowy') }
    await pelt(HATS[(thrown + 1) % 3]); thrown++
    await sleep(500)
  }
  if (leaves) {
    s = await look(page)
    check(s.theirs < 3 && s.step === 1, `${name}: ${3 - s.theirs} hat off after ${thrown} throws`)
    const hats = [s.ours, s.theirs]
    await me.load()
    q = await me.until('it goes on after a reload', q => q.quests[4].active)
    await me.there(4); await sleep(400)
    q = await me.until('the goal is back', q => /hat/i.test(q.goal)); s = await look(page)
    check(s.ours <= hats[0] && s.theirs <= hats[1] && s.theirs > 0, `${name}: reloaded in the middle: goes on, "${q.goal}"`)
    await me.leave()
    q = await me.until('it lets go', q => !q.quests[4].active && !q.goal && !q.duck)
    await sleep(1200); s = await look(page); await me.picture('05_left')
    check(s.ours === 3 && s.theirs === 3 && s.step === 0 && s.stoop === 0, `${name}: left midway: nothing on screen, hats back on, they play on by themselves`)
    await me.load(); q = await me.quest()
    check(!q.quests[4].active && !q.goal, `${name}: and not started by itself after another reload`)
  } else {
    check(s.step === 2, `${name}: a round over after ${thrown} throws, hats left: ours ${s.ours}, theirs ${s.theirs}`)
    q = await me.until('cocoa promised', q => q.goal.includes('something warm')); await sleep(900); await me.picture('05_over')
    await me.walk(801.3, -1612.2, 0.5); await me.walk(800.3, -1609.4, 0.6); await me.walk(804.2, -1605.0, 0.5)
    s = await look(page); await me.turn(Math.atan2(s.x - 804.7, s.z + 1602.7))
    await me.offered('Take a hot chocolate', 15000); await me.picture('06_sled'); await me.act()
    q = await me.until('a cup in the hand', q => q.use === 'Sip'); await sleep(900)
    await me.sip(); await sleep(800); await me.picture('07_cocoa')
    q = await me.quest()
    check(!q.quests[4].active && !q.goal && /want|Won/.test(q.quests[4].progress), `${name}: cocoa, and it's over: "${q.quests[4].progress}"`)
    // A rematch, from whoever of the two stands nearer.
    const end = Date.now() + 25000
    for (let k = 0; !(await me.quest()).prompt.includes('another round') && Date.now() < end; k++) {
      s = await look(page); const a = s.team[k % 2 ? 3 : 0]
      await me.turn(Math.atan2(s.x - a[0], s.z - a[2])); const far = Math.hypot(s.x - a[0], s.z - a[2]); if (far > 2.2) await me.walk(a[0] + (s.x - a[0]) / far * 1.3, a[2] + (s.z - a[2]) / far * 1.3, 0.7)
      await sleep(700)
    }
    await me.offered('Play another round'); await me.act()
    q = await me.until('a rematch', q => q.quests[4].active && q.goal.startsWith('Knock'))
    s = await look(page)
    check(s.ours === 3 && s.theirs === 3, `${name}: a rematch, all hats on again`)
    await me.leave(); await me.until('it lets go', q => !q.quests[4].active && !q.goal)
    check(true, `${name}: and left`)
  }
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}

// ---- How balls fly ----

const WALLS = [[805.0, -1610.4, Math.PI, 5.6, 0.75, 1.0], [814.3, -1609.0, 3.0, 3.0, 0.35, 0.93], [806.5, -1592.9, 0, 6.0, 0.80, 1.0], [799.3, -1594.7, -0.12, 3.0, 0.35, 0.95]]
const TRUNKS = [[800.2, -1600.9], [807.2, -1598.5], [815.0, -1599.3], [795.5, -1605.0], [801.9, -1606.3], [810.3, -1606.0], [816.6, -1605.6], [799.4, -1616.2], [810.7, -1613.0]]
const MEN = [[802.3, -1613.7], [805.4, -1614.5], [808.2, -1613.7], ...HATS]
const GROUND = 23.75
/** What a point is well inside of (a good deal less than each thing's size), by this file's own reckoning. */
function inside([x, y, z], team, by, core) {
  const h = y - GROUND
  for (const [k, [wx, wz, yaw, long, bend, tall]] of WALLS.entries()) {
    const s = Math.sin(yaw), c = Math.cos(yaw), a = (x - wx) * c - (z - wz) * s, b = (x - wx) * s + (z - wz) * c, u = a / (long / 2)
    if (Math.abs(u) < 0.9 && h < tall * 0.6 && h > 0.1 && Math.abs(b - bend * u * u) < 0.13) return `wall ${k}`
  }
  for (const [tx, tz] of TRUNKS) if (Math.hypot(x - tx, z - tz) < 0.10 && h < 2.4) return `the tree at ${tx}`
  for (const [mx, mz] of MEN) for (const [up, r] of [[0.32, 0.41], [0.87, 0.30], [1.29, 0.205]]) if (Math.hypot(x - mx, h - up, z - mz) < r * 0.7) return `the snowman at ${mx}`
  for (const [k, a] of team.entries()) if (k !== by && Math.hypot(x - a[0], z - a[2]) < core && y > a[1] + 0.2 && y < a[1] + 1.1 - 0.5 * a[3]) return `player ${k}`
}
export async function throws(launch, url, check, out) {
  // (A browser each: a page behind another one hardly gets a frame.)
  const open = async query => {
    const browser = await launch(), page = await browser.newPage()
    page.done = () => browser.close()
    await page.setViewport({ width: 960, height: 540 })
    // Frames of exactly 1/fps s, one after another.
    await page.evaluateOnNewDocument(() => {
      const real = window.requestAnimationFrame.bind(window); let waiting = [], now = 0, on = false
      window.requestAnimationFrame = f => on ? waiting.push(f) : real(t => on ? waiting.push(f) : f(t))
      window.steps = async (n, fps) => {
        if (!on) { on = true; now = performance.now(); await new Promise(d => real(() => real(d))) }
        for (let k = 0; k < n; k++) { now += 1000 / fps; const w = waiting; waiting = []; w.forEach(f => f(now)); if (k % 6 === 5) await new Promise(d => setTimeout(d)) }
      }
      const at = []
      window.balls = () => {
        const { engine: e, game } = winter; at[0] ??= e.blood_alloc(2048, 16) >>> 0
        const n = e.game_snow(game, at[0], 512); return [...new Float32Array(e.memory.buffer, at[0], n)]
      }
    })
    await page.goto(`${url}?weather=clear&time=13&quality=low&hud&walk&${query}`)
    await page.waitForFunction(() => window.winter?.errors.length || window.winter?.settled(), { timeout: 60000, polling: 100 })
      .catch(async e => { throw new Error(`${e.message}; still loading: ${JSON.stringify(await page.evaluate(() => window.winter?.loading()))}`) })
    await sleep(800)
    return page
  }
  await Promise.all([
    // The same throw at three frame rates, on the meadow's far side where nobody else is.
    (async () => {
      const arcs = await Promise.all([30, 60, 144].map(async fps => {
        const page = await open('at=760,24,-1400,180,8')
        const arc = await page.evaluate(async fps => {
          await steps(fps, fps)
          const key = async (seconds) => { winter.input(1, 81); await steps(Math.round(seconds * fps), fps); winter.input(2, 81); await steps(1, fps) }
          await key(0.1); await steps(fps * 1.2, fps); await key(1)
          const path = []
          for (let k = 0; k < fps * 4; k++) { const b = balls().slice(8); let on = null; for (let j = 0; j < 12; j++) if (b[j * 8]) on = b.slice(j * 8 + 1, j * 8 + 7); if (on) path.push(on); else if (path.length) break; await steps(1, fps) }
          return path
        }, fps)
        await page.done()
        // The top, and where it comes down past 19 m (a meter off the ground there).
        const k = arc.findIndex((p, k) => k && p[1] < 19.0), a = arc[k - 1], b = arc[k], f = (a[1] - 19.0) / (a[1] - b[1])
        const land = [a[0] + (b[0] - a[0]) * f, a[2] + (b[2] - a[2]) * f]
        return { fps, speed: Math.hypot(...arc[0].slice(3)), high: Math.max(...arc.map(p => p[1])), land }
      }))
      for (const a of arcs) console.log(`     ${a.fps} fps: ${a.speed.toFixed(1)} m/s, ${a.high.toFixed(2)} m up at most, comes down at ${a.land.map(v => v.toFixed(2)).join(', ')} (${Math.hypot(a.land[0] - 760, a.land[1] + 1400).toFixed(1)} m off)`)
      const spread = f => Math.max(...arcs.map(f)) - Math.min(...arcs.map(f))
      check(arcs.every(a => a.speed > 14 && a.speed < 18.2), 'snow-throws: an ordinary arm: no faster than 18 m/s')
      check(spread(a => a.high) < 0.05 && spread(a => a.land[0]) < 0.25 && spread(a => a.land[1]) < 0.25, `snow-throws: the same arc at 30, 60 and 144 fps (top within ${(spread(a => a.high) * 100).toFixed(1)} cm, landing within ${(spread(a => a.land[1]) * 100).toFixed(1)} cm)`)
    })(),
    // A round going on around one: nothing flies through anything.
    ...[20, 144].map(async fps => {
      const page = await open('at=799.5,23.9,-1612.5,236,0')
      const film = await page.evaluate(async fps => {
        await steps(fps, fps)
        winter.input(1, 69); await steps(2, fps); winter.input(2, 69)
        winter.input(8, 3, 805, -1611.6); await steps(10, fps)
        const all = []
        for (let k = 0; k < fps * 40; k++) { await steps(1, fps); all.push(balls()) }
        return all
      }, fps)
      let flown = 0, thrown = 0, hits = 0; const through = []
      for (let k = 1; k < film.length; k++) for (let j = 0; j < 12; j++) {
        const a = film[k - 1].slice(8 + j * 8, 16 + j * 8), b = film[k].slice(8 + j * 8, 16 + j * 8)
        if (b[0] && !a[0]) thrown++
        if (a[0] && !b[0]) hits++
        if (!a[0] || !b[0] || a[7] !== b[7]) continue
        const far = Math.hypot(b[1] - a[1], b[2] - a[2], b[3] - a[3]); if (far > 22 / fps) continue
        flown += far
        const team = Array.from({ length: film[k][5] }, (_, i) => film[k].slice(104 + i * 8, 112 + i * 8))
        for (let f = 0; f <= 1; f += Math.min(1, 0.04 / Math.max(far, 0.04))) {
          const what = inside([1, 2, 3].map(i => a[i] + (b[i] - a[i]) * f), team, b[7], fps > 60 ? 0.12 : 0.05)
          if (what) { through.push(what); break }
        }
      }
      await page.screenshot({ path: resolve(out, `snow-throws_${fps}.png`) })
      check(thrown > 20 && hits > 15 && !through.length, `snow-throws: ${fps} fps: ${thrown} balls, ${flown.toFixed(0)} m flown, none through a wall, a tree, a snowman or anybody ${[...new Set(through)].join(', ')}`)
      const bad = await page.evaluate(() => winter.errors); check(!bad.length, `snow-throws: ${fps} fps: no errors ${bad.slice(0, 2).join(' | ')}`)
      await page.done()
    }),
  ])
}
