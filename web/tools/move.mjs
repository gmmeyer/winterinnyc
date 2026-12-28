#!/usr/bin/env node
// Walks, runs and rides through the city by the keys and the stick, in real Chrome, and checks how it went.
//   node tools/move.mjs [part ...]      parts: see the end of this file; none = all
// The page's frames are called by this script with clock times of its own, so 20, 30 and 144 frames a second are exactly
// that, and faster than real time. Options (env): FPS=30,144 JOBS=8 (pages at once) URL= CHROME=
import puppeteer from 'puppeteer-core'
import { spawn } from 'node:child_process'
import { join } from 'node:path'
import { readFileSync } from 'node:fs'

const NAMES = ['x', 'y', 'z', 'yaw', 'pitch', 'speed', 'grounded', 'bike', 'surface', 'foot', 'lean', 'skid', 'grade', 'cx', 'cy', 'cz', 'energy', 'bank', 'jolt', 'landed', 'bx', 'by', 'bz', 'bell', 'byaw']
/// Runs in the page: `run(options)` plays frames and returns what happened.
function inPage(names) {
  const real = window.requestAnimationFrame.bind(window)
  let waiting = [], driving = false
  window.requestAnimationFrame = f => driving ? waiting.push(f) : real(t => driving ? waiting.push(f) : f(t))
  const channel = new MessageChannel(), queue = []
  channel.port1.onmessage = () => queue.shift()?.()
  const breathe = () => new Promise(done => { queue.push(done); channel.port2.postMessage(0) })
  let now = 0, at = 0
  const facts = () => {
    const e = winter.engine
    at ||= e.blood_alloc(names.length * 4 + 4, 16) >>> 0
    e.game_facts(winter.game, at, names.length + 1)
    const d = new Float32Array(e.memory.buffer, at, names.length), o = {}
    names.forEach((n, k) => { o[n] = d[k] })
    return o
  }
  /// Cars (0) or people (1) within `radius`: [{ x, z, yaw, wide, long, speed }], half sizes.
  let list = 0
  const near = (what, radius) => {
    const e = winter.engine
    list ||= e.blood_alloc(6 * 64 * 4, 16) >>> 0
    const count = e.game_near(winter.game, what, radius, list, 6 * 64), d = new Float32Array(e.memory.buffer, list, count * 6)
    return Array.from({ length: count }, (_, k) => ({ x: d[k * 6], z: d[k * 6 + 1], yaw: d[k * 6 + 2], wide: d[k * 6 + 3], long: d[k * 6 + 4], speed: d[k * 6 + 5] }))
  }
  window.near = near
  /// How far (x, z) is from a car's body (0: in it).
  const gap = (c, x, z) => {
    const sin = Math.sin(c.yaw), cos = Math.cos(c.yaw), dx = x - c.x, dz = z - c.z
    return Math.hypot(Math.max(0, Math.abs(dx * cos - dz * sin) - c.wide), Math.max(0, Math.abs(dx * sin + dz * cos) - c.long))
  }
  /// The way nearest to `want` (a yaw) that leads past the cars, where they'll be by then.
  let kept = 0
  const past = (s, want) => {
    const cars = near(0, 22)
    if (!cars.length) return want
    const v = Math.max(s.speed, 1.5), room = s.bike ? 0.75 : 0.6
    let best = want, most = -1e9
    for (let k = -12; k <= 12; k++) {
      const yaw = want + k * 0.13
      let clear = 16
      for (let far = 0.5; far <= 16 && clear === 16; far += 0.7) {
        const t = Math.min(far / v, 3), x = s.x - Math.sin(yaw) * far, z = s.z - Math.cos(yaw) * far
        for (const c of cars) if (gap({ ...c, x: c.x + Math.sin(c.yaw) * c.speed * t, z: c.z + Math.cos(c.yaw) * c.speed * t }, x, z) < room) { clear = far; break }
      }
      const score = Math.min(clear, 12) - Math.abs(k) * 0.35 - Math.abs(k * 0.13 - kept) * 0.8
      if (score > most) { most = score; best = yaw; kept = k * 0.13 }
    }
    return best
  }
  const key = (code, down) => winter.input(down ? 1 : 2, code)
  /// fps, seconds; keys: held; steps: [[at second, key pressed once], ...]; path: [[x, z], ...] to follow by stick (foot: by looking);
  /// look: yaw to turn to (degrees); stop: 'path' | 'still'; keep: every so many-th frame's facts come back.
  window.run = async o => {
    if (!driving) {
      // Drawing a frame in twelve is enough here: how one moves doesn't depend on it.
      const draw = winter.gpu.submit.bind(winter.gpu); let drawn = 0
      winter.gpu.submit = list => { if (drawn++ % 12 === 0) draw(list) }
      driving = true; await new Promise(r => real(r)); await breathe()
      // A clock from a round number: from the real time, each frame's length would round its own way, and small differences grow.
      // (The first frame of it is long, so nothing's asked for in it.)
      now = 1 << 24; const calls = waiting; waiting = []; for (const f of calls) f(now) }
    // What's near is here before one moves: how fast the network is mustn't change how it goes.
    if (o.settle) for (let k = 0; k < 250 && !winter.settled(); k++) await new Promise(r => setTimeout(r, 20))
    const dt = 1 / o.fps, held = (o.keys ?? []).map(k => typeof k === 'string' ? k.charCodeAt(0) : k)
    held.forEach(k => key(k, true))
    const r = { frames: 0, time: 0, far: 0, maxJump: 0, maxUp: 0, maxDown: 0, air: 0, minY: 1e9, maxEye: 0, eyeJerk: 0, camJump: 0, maxLean: 0, skid: 0, feet: 0, cpu: [], log: [], surfaces: {}, slow: 0, stuck: 0, walls: 0, aloft: 0, car: 99, person: 99, stopped: 99 }
    const presses = [...(o.steps ?? [])]
    let s = facts(), last = s, still = 0, aloft = 0, target = 0
    r.from = s
    const turnTo = (a, b) => { let d = (b - a) % (2 * Math.PI); if (d > Math.PI) d -= 2 * Math.PI; if (d < -Math.PI) d += 2 * Math.PI; return d }
    let jammed = 0, back = 0, vyEye = 0, ahead = s.yaw
    for (let k = 0; k < o.seconds * o.fps; k++) {
      while (presses.length && presses[0][0] <= k * dt) { const c = presses.shift()[1]; winter.input(6, typeof c === 'string' ? c.charCodeAt(0) : c) }
      if (o.look !== undefined) winter.input(3, 0, -turnTo(s.yaw, o.look * Math.PI / 180) / 0.0022 * Math.min(1, dt * 12), 0)
      if (o.path) {
        // (Among cars, going by a point at any distance will do.)
        const by = k => { const [a, b] = [o.path[k], o.path[k + 1]]; return o.among && b && (s.x - a[0]) * (b[0] - a[0]) + (s.z - a[1]) * (b[1] - a[1]) > 0 }
        while (target < o.path.length && (Math.hypot(o.path[target][0] - s.x, o.path[target][1] - s.z) < (o.near ?? 4) || by(target))) target++
        if (target >= o.path.length) { r.done = true; break }
        const [tx, tz] = o.path[target], straight = Math.atan2(-(tx - s.x), -(tz - s.z)), want = o.among ? past(s, straight) : straight
        if (s.bike) {
          const v = Math.hypot(s.x - last.x, s.z - last.z) > 1e-4 ? Math.atan2(-(s.x - last.x), -(s.z - last.z)) : ahead
          ahead = v
          const off = turnTo(v, want)
          // Nose against something: back off a little, turning.
          jammed = o.among && s.speed < 0.3 ? jammed + dt : 0
          if (jammed > 1) { back = 1.6; jammed = 0 }
          back -= dt
          if (back > 0) { winter.input(4, 0, off > 0 ? 1 : -1, -1) }
          else winter.input(4, 0, Math.max(-1, Math.min(1, -off * 2.2)), Math.abs(off) > 0.9 ? 0.5 : 1)
        } else {
          // Up against a waiting car: a few steps back and to the side, as anyone would.
          jammed = o.among && s.speed < 0.3 ? jammed + dt : 0
          if (jammed > 1) { back = 1.2; jammed = 0 }
          back -= dt
          winter.input(3, 0, -turnTo(s.yaw, want) / 0.0022 * Math.min(1, dt * 8), 0)
          if (back > 0) winter.input(4, 0, 1, -0.6); else winter.input(4, 0, 0, 1)
        }
      } else if (o.chase !== undefined) {   // at the nearest car (0) or person (1)
        const c = near(o.chase, 25).map(c => ({ ...c, d: Math.hypot(c.x - s.x, c.z - s.z) })).sort((a, b) => a.d - b.d)[0]
        if (c) {
          const off = turnTo(s.bike ? ahead : s.yaw, Math.atan2(-(c.x - s.x), -(c.z - s.z)))
          if (s.bike) { ahead = Math.hypot(s.x - last.x, s.z - last.z) > 1e-4 && s.speed > 0.3 ? Math.atan2(-(s.x - last.x), -(s.z - last.z)) : ahead; winter.input(4, 0, Math.max(-1, Math.min(1, -off * 2.2)), 1) }
          else winter.input(3, 0, -off / 0.0022 * Math.min(1, dt * 8), 0)
        }
      } else if (o.stick) winter.input(4, 0, o.stick[0], o.stick[1])
      now += dt * 1000
      const calls = waiting; waiting = []
      const t0 = performance.now()
      for (const f of calls) f(now)
      r.cpu.push(performance.now() - t0)
      last = s; s = facts()
      const step = Math.hypot(s.x - last.x, s.z - last.z)
      r.frames++; r.time += dt; r.far += step
      for (const c of near(0, 4)) { const d = gap(c, s.x, s.z); r.car = Math.min(r.car, d); if (c.speed < 0.05) r.stopped = Math.min(r.stopped, d) }
      for (const c of near(1, 3)) r.person = Math.min(r.person, Math.hypot(c.x - s.x, c.z - s.z))
      if (o.walls && step > 1e-4) for (const h of [0.95, 1.4]) {
        if (winter.engine.game_ray(winter.game, last.x, last.y + h, last.z, (s.x - last.x) / step, (s.z - last.z) / step, step) < step - 1e-3) { r.walls = (r.walls ?? 0) + 1; r.wall = `${last.x},${last.y},${last.z} to ${s.x},${s.z}` }
      }
      const over = step - Math.max(s.speed, last.speed) * dt
      if (over > r.maxJump) { r.maxJump = over; r.jumped = `at ${s.x.toFixed(1)},${s.y.toFixed(1)},${s.z.toFixed(1)} after ${r.time.toFixed(1)} s, a car ${Math.min(99, ...near(0, 9).map(c => gap(c, s.x, s.z))).toFixed(1)} m and a person ${Math.min(99, ...near(1, 5).map(c => Math.hypot(c.x - s.x, c.z - s.z))).toFixed(1)} m off` }
      r.maxUp = Math.max(r.maxUp, s.y - last.y); r.maxDown = Math.max(r.maxDown, last.y - s.y)
      if (!s.grounded) { r.air += dt; aloft += dt; r.aloft = Math.max(r.aloft, aloft) } else aloft = 0
      r.minY = Math.min(r.minY, s.y)
      r.maxLean = Math.max(r.maxLean, Math.abs(s.lean)); r.skid = Math.max(r.skid, s.skid)
      const eye = s.cy - last.cy
      if (k > 2) r.eyeJerk = Math.max(r.eyeJerk, Math.abs(eye - vyEye) / dt)   // change of the eye's vertical speed in a frame (m/s)
      vyEye = eye
      if (k > 2) r.camJump = Math.max(r.camJump, Math.hypot(s.cx - last.cx, s.cy - last.cy, s.cz - last.cz) - Math.max(s.speed, last.speed) * dt)
      if (s.foot) r.feet++
      r.surfaces[s.surface] = (r.surfaces[s.surface] ?? 0) + dt
      if ((o.path || held.length) && k * dt > 1.5 && s.speed < 0.25) { r.slow += dt; still += dt; r.stuck = Math.max(r.stuck, still) } else still = 0
      if (o.keep && k % o.keep === 0) r.log.push(s)
      if (o.stop === 'still' && s.speed < 0.02 && k > 5) break
      if (winter.errors.length || still > 15 && o.path) break
      // Let tiles come in, and the GPU keep up.
      if (k % 24 === 23) await winter.gpu.device.queue.onSubmittedWorkDone(); else await breathe()
      // No faster than so many times real life, or the network has no chance.
      if (o.rate) { r.t0 ??= performance.now(); const early = k * dt * 1000 / o.rate - (performance.now() - r.t0); if (early > 3) await new Promise(f => setTimeout(f, early)) }
    }
    held.forEach(k => key(k, false)); if (o.path || o.stick) winter.input(4, 0, 0, 0)
    r.cpu.sort((a, b) => a - b)
    r.cpu = { mean: r.cpu.reduce((a, b) => a + b, 0) / r.cpu.length, p99: r.cpu[Math.floor(r.cpu.length * 0.99)], max: r.cpu.at(-1) }
    r.to = s; r.target = target; r.errors = winter.errors.slice(0, 3)
    return r
  }
}

let url = process.env.URL, server
if (!url && !process.env.WINTER_CITY) { console.log('export WINTER_CITY first (docs/WEB.md): there is no city to walk in'); process.exit(1) }
if (!url) {
  const port = 5900 + Math.floor(Math.random() * 90)
  server = spawn(join(import.meta.dirname, '../node_modules/.bin/vite'), ['--port', String(port), '--strictPort'], { cwd: join(import.meta.dirname, '..'), stdio: 'ignore' })
  // However this ends, its server goes too.
  process.on('exit', () => server.kill()); for (const s of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(s, () => process.exit(1))
  url = `http://localhost:${port}/`
  for (let k = 0; k < 100; k++) { try { await fetch(url); break } catch { await new Promise(r => setTimeout(r, 100)) } }
}
const browser = await puppeteer.launch({
  executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--mute-audio', '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows'],
})
const n = (x, d = 2) => Number(x).toFixed(d)
// So many pages at once: each part and frame rate has its own.
let free = Number(process.env.JOBS ?? 8); const line = []
/// among: cars and people are in the way (else they pass through one, so a walk or a ride can be timed).
async function open(query, among = false) {
  if (free > 0) free--; else await new Promise(go => line.push(go))
  const page = await (await browser.createBrowserContext()).newPage()
  await page.setViewport({ width: 480, height: 270 })
  await page.evaluateOnNewDocument(inPage, NAMES)
  await page.goto(`${url}?weather=clear&time=13&quality=low&${query}`)
  await page.waitForFunction(() => window.winter?.errors.length || window.winter?.settled(), { timeout: 60000, polling: 100 })
  for (let k = 0, calm = 0; k < 100 && calm < 4; k++) { calm = await page.evaluate(() => window.winter.settled()) ? calm + 1 : 0; await new Promise(r => setTimeout(r, 60)) }
  if (!among) await page.evaluate(() => winter.engine.game_alone(winter.game, 1))
  return {
    /// Set down afresh, facing yaw (degrees), rested: from here on the same keys do the same every time.
    to: async (x, z, yaw, fps) => { const o = { fps, seconds: 3 / fps, settle: true }; await page.evaluate(o => window.run(o), o); await page.evaluate(([x, z, yaw]) => { winter.input(8, 3, x, z); winter.input(8, 4, yaw, 0) }, [x, z, yaw]); await page.evaluate(o => window.run(o), o) },
    tell: (...a) => page.evaluate(a => winter.input(...a), a),
    run: o => page.evaluate(o => window.run(o), o),
    /// Whether there's a bike of one's own, wherever it stands.
    owns: () => page.evaluate(() => !!winter.engine.game_bike(winter.game, 0, 0)), shot: path => page.screenshot({ path }),
    /// The cars and people within 3 m of (x, z), in words.
    near: (x, z) => page.evaluate((x, z) => [0, 1].flatMap(what => window.near(what, 6).map(c => ({ what, d: Math.hypot(c.x - x, c.z - z), ...c }))).filter(c => c.d < (c.what ? 2 : 5)).map(c => `${['car', 'person'][c.what]} ${(c.x - x).toFixed(1)}, ${(c.z - z).toFixed(1)} at ${c.speed.toFixed(1)} m/s`).join('; ') || 'nothing that moves', x, z), close: async () => { await page.close(); const next = line.shift(); if (next) next(); else free++ } }
}

// Places.
/// Rows of bike docks (docks.json): x, y, z, yaw. In the street and on sidewalks, the first two by the quests' own rides.
const DOCKS = [[594.46, 23.62, -2754.92, -2.0779], [1335.18, 34.49, -2999.43, -2.076], [-1745.93, 5.98, 2384.48, 0.1812], [969.11, 27.68, -3797.45, -0.5062]]
const FIFTH = (far, from = 0) => Array.from({ length: Math.ceil((far - from) / 20) }, (_, k) => [-133.2 + 0.4872 * (from + k * 20 + 20), 1445.5 - 0.8733 * (from + k * 20 + 20)])
const PARK = [[473,-852],[484,-874],[496,-895],[506,-916],[518,-937],[529,-958],[538,-980],[548,-1001],[562,-1021],[575,-1041],[580,-1064],[569,-1084],[551,-1100],[533,-1116],[516,-1132],[500,-1150],[487,-1170],[476,-1192],[468,-1214],[468,-1238],[475,-1261],[484,-1283],[496,-1304],[510,-1324],[524,-1343],[539,-1362],[554,-1380],[572,-1396],[586,-1415],[603,-1432],[621,-1448],[639,-1464],[658,-1479],[670,-1499],[688,-1517],[704,-1533],[718,-1553],[728,-1574],[738,-1596],[741,-1620],[751,-1642],[758,-1664],[767,-1687]]
const north = -29.15
/// The houses of places_small.blood: the middle, half the sides, the yaw (radians).
const HOUSES = [['72nd Street, south', 300.65, -2278.89, 5.67, 7.68, -0.1112], ['72nd Street, north', 307.98, -2332.96, 6.8, 13.86, -0.1465], ['Bowling Green', -2452.4, 5985.71, 3.8, 6.76, 2.8274],
  ['Stuyvesant Square, west', 80.32, 2751.51, 4.03, 4.6, 1.0803], ['Stuyvesant Square, east', 111.42, 2768.68, 4.03, 4.6, 1.0803], ['the fireboat house', 790.73, 5018.86, 4.49, 8.67, -0.3363]]
/// The rinks: the middle, the gate and the way out of it, the outline.
const PLACES = JSON.parse(readFileSync(join(import.meta.dirname, '../../docs/winter_places.json'))).places
const RINKS = [
  { name: 'Rockefeller', gate: [605.80, -67.04], out: [0.874, 0.485], middle: [597.94, -71.36], turn: 61, long: 14, short: 5.6, across: 4.2, edge: PLACES[0].rink.boundaryXZ },
  { name: 'Bryant', gate: [157.61, 484.83], out: [-0.485, 0.875], middle: [165, 471.5], turn: -29, long: 19, short: 9, across: 6.5 },
  { name: 'Wollman', gate: [924.44, -1116.05], out: [0.05, -0.999], middle: [930.93, -1086.02], turn: 90, long: 21, short: 16, across: 8.5, edge: PLACES[2].rink.boundaryXZ },
].map(r => {
  const c = Math.cos(r.turn * Math.PI / 180), s = Math.sin(r.turn * Math.PI / 180)
  /// Along the boards from the gate, and out of it.
  r.spot = (along, out) => [r.gate[0] - r.out[1] * along + r.out[0] * out, r.gate[1] + r.out[0] * along + r.out[1] * out]
  /// Counterclockwise, as everyone goes.
  r.round = laps => { const [dx, dz] = [r.gate[0] - r.middle[0], r.gate[1] - r.middle[1]], from = Math.atan2((s * dx + c * dz) / r.short, (c * dx - s * dz) / r.long)
    return Array.from({ length: laps * 16 }, (_, k) => { const a = from - (k + 1) * Math.PI / 8, u = Math.cos(a) * r.long, v = Math.sin(a) * r.short; return [r.middle[0] + c * u + s * v, r.middle[1] + c * v - s * u] }) }
  /// How far in from the outline (negative: outside).
  r.inside = (x, z) => {
    if (!r.edge) { const u = Math.abs(c * (x - 165) - s * (z - 471.5)) - 25.91 + 3.1, v = Math.abs(s * (x - 165) + c * (z - 471.5)) - 15.24 + 3.1; return 3.1 - Math.hypot(Math.max(u, 0), Math.max(v, 0)) - Math.min(Math.max(u, v), 0) }
    let least = 1e9, odd = false
    r.edge.forEach(([ax, az], k) => { const [bx, bz] = r.edge[(k + 1) % r.edge.length], long = (bx - ax) ** 2 + (bz - az) ** 2; if (!long) return
      const t = Math.max(0, Math.min(1, ((x - ax) * (bx - ax) + (z - az) * (bz - az)) / long)); least = Math.min(least, Math.hypot(x - ax - t * (bx - ax), z - az - t * (bz - az)))
      if (az > z !== bz > z && x < ax + (z - az) / (bz - az) * (bx - ax)) odd = !odd })
    return odd ? least : -least
  }
  return r
})
const took = {}
const rates = (process.env.FPS ?? '30,144').split(',').map(Number)
const each = (list, f) => Promise.all(list.map(f))
const KEY = { shift: 16, space: 32 }

/// A part: opens its own page, plays, and says what it saw through `ok(what, held, numbers)`.
const parts = {
  /// Through every room of the apartment and back, from the front door: nothing in the way, and over the shoulder the camera stays on this side
  /// of the walls. (The plan is home_back.blood's; the house's space is home_room.blood's.)
  async rooms(ok) {
    const c = Math.cos(-0.5088), s = Math.sin(-0.5088), at = ([x, z]) => [654.99 + c * x + s * z, -2679.405 + c * z - s * x], back = (X, Z) => [c * (X - 654.99) - s * (Z + 2679.405), s * (X - 654.99) + c * (Z + 2679.405)]
    const way = [[1.3, -2.2], [1.3, -5.7], [-0.36, -6.4], [-0.36, -8.4], [1.4, -8.5], [3.0, -8.75], [3.0, -7.7], [2.9, -8.75], [1.2, -8.4], [-0.36, -8.6], [-0.36, -11.3], [1.0, -11.3], [1.95, -11.3], [1.95, -10.95], [1.9, -11.35], [1.0, -11.3], [-0.36, -11.35],
      [-0.36, -13.0], [0.4, -13.4], [0.4, -15.5], [1.75, -15.6], [3.4, -15.5], [3.6, -13.2], [3.4, -15.3], [0.4, -15.3], [0.3, -13.3], [-0.36, -12.4], [-0.36, -6.4], [1.3, -5.7], [1.3, -2.2], [0.35, -1.4], [0, -0.95]]
    const walls = [[-1.02, -7.02, -0.86, -6.9], [0.14, -7.02, 4.86, -6.9], [0.3, -7.65, 0.42, -7.02], [0.3, -10.8, 0.42, -9.15], [0.3, -12.54, 0.42, -11.8], [0.42, -10.12, 4.86, -10], [3.2, -11.8, 4.86, -10.12], [3.2, -12.54, 3.5, -12.42], [4.7, -12.54, 4.86, -12.42], [0.14, -12.54, 3.2, -12.42], [-1.02, -12.54, -0.86, -12.42]]
    const across = (a, b, w) => { let t0 = 0, t1 = 1; for (const k of [0, 1]) { const d = b[k] - a[k], lo = w[k], hi = w[k + 2]; if (Math.abs(d) < 1e-6) { if (a[k] < lo || a[k] > hi) return false } else { const [p, q] = [(lo - a[k]) / d, (hi - a[k]) / d].sort((x, y) => x - y); t0 = Math.max(t0, p); t1 = Math.min(t1, q) } } return t0 < t1 }
    await each(rates.flatMap(f => [[f, false], [f, true]]), async ([fps, third]) => {
      const [x, z] = at([0, 0.95]), p = await open(`at=${x},27,${z},${-0.5088 * 180 / Math.PI},0&walk`), name = `${fps} fps${third ? ', over the shoulder' : ''}`
      await p.run({ fps, seconds: 1, settle: true }); await p.tell(8, 8, 1, 0)   // (as every visit begins)
      const from = await p.run({ fps, seconds: 0.5, steps: third ? [[0.1, 86]] : [] })
      const r = await p.run({ fps, seconds: 90, near: 0.28, path: way.map(at), keep: 2 })
      ok(`${name}: through every room and back to the door`, r.done && Math.abs(from.to.y - 26.87) < 0.1, `${n(r.far, 1)} m in ${n(r.time, 1)} s, ${r.target} of ${way.length} places`)
      ok(`${name}: held up nowhere`, r.stuck < 0.5 && r.maxJump < 0.02 && r.maxUp < 0.02 && r.maxDown < 0.02, `slow for ${n(r.stuck)} s at most`)
      const out = r.log.filter(q => { const [cx, cz] = back(q.cx, q.cz), me = back(q.x, q.z); return cx < -0.97 || cx > 4.81 || cz < -16.35 || cz > -0.33 || q.cy > 30.17 || walls.some(w => across(me, [cx, cz], w)) })
      ok(`${name}: the camera in the room with one`, !out.length, `${out.length} of ${r.log.length} looks${out[0] ? `, first from ${back(out[0].x, out[0].z).map(v => n(v))} by ${back(out[0].cx, out[0].cz).map(v => n(v))}` : ''}`)
      // How much nearer it comes at once when a door's frame gets between.
      const off = q => Math.hypot(q.cx - q.x, q.cz - q.z), snap = Math.max(...r.log.map((q, k) => k && back(q.x, q.z)[1] < -6.9 ? Math.abs(off(q) - off(r.log[k - 1])) : 0))
      ok(`${name}: the eye keeps its distance`, snap < (third ? 1.25 : 0.05), `${n(snap)} m nearer at once at most`)
      await p.close()
    })
  },
  async block(ok) {
    await each([20, ...rates], async fps => {
      const p = await open(`at=-133.2,14,1445.5,${north},0&walk`)
      const r = await p.run({ fps, seconds: 90, path: FIFTH(80), near: 2 })
      ok(`${fps} fps: walks a block at 1.45 m/s`, r.done && Math.abs(r.far / r.time - 1.45) < 0.09, `${n(r.far, 1)} m in ${n(r.time, 1)} s = ${n(r.far / r.time)} m/s`)
      ok(`${fps} fps: a foot lands every step`, r.feet / r.time > 1.6 && r.feet / r.time < 2.3, `${n(r.feet / r.time)} a second`)
      ok(`${fps} fps: a quiet head`, r.eyeJerk * (fps / 60) < 1 && r.maxJump < 0.01, `speed of the eye changes by at most ${n(r.eyeJerk, 3)} m/s a frame`)
      const a = await p.run({ fps, seconds: 3, keys: ['W'] }), b = await p.run({ fps, seconds: 3, stop: 'still' })
      ok(`${fps} fps: stops in a step`, b.far < 0.45 && b.far > 0.05 && b.time < 1.2, `${n(b.far)} m in ${n(b.time)} s (from ${n(a.to.speed)})`)
      const c = await p.run({ fps, seconds: 1.5, steps: [[0.2, KEY.space]] })
      ok(`${fps} fps: a small hop`, c.air > 0.3 && c.air < 0.8 && c.to.grounded, `${n(c.air)} s in the air`)
      await p.close()
    })
  },
  /// Across Fifth Avenue: off the road over the plowed snow, up the curb, into the shops; along them; back.
  async curbs(ok) {
    await each([20, ...rates].flatMap(f => [[f, false, 1], [f, true, -1]]), async ([fps, run, side]) => {
      const p = await open(`at=-97.2,14,1380.5,${north - 90 * side},0&walk`), how = `${fps} fps, ${run ? 'running' : 'walking'} ${side > 0 ? 'east' : 'west'}`
      const keys = run ? ['W', KEY.shift] : ['W']
      const a = await p.run({ fps, seconds: 16, keys, keep: 2 })
      ok(`${how}: over the snowbank and the curb to the wall`, a.far > 7 && a.far < 36 && a.air < 0.5 && Math.max(...a.log.map(s => s.bank)) > 0.1, `${n(a.far, 1)} m, bank ${n(Math.max(...a.log.map(s => s.bank)))} m, in the air ${n(a.air)} s`)
      ok(`${how}: smooth`, a.camJump < 0.12 + 1 / fps && a.maxJump < 0.06, `camera moves ${n(a.camJump, 3)} m more than the walk in a frame`)
      const b = await p.run({ fps, seconds: 4, keys, look: north - 45 * side })
      ok(`${how}: slides along the wall`, b.far > 2, `${n(b.far, 1)} m`)
      const c = await p.run({ fps, seconds: run ? 4 : 9, keys, look: north + 90 * side })
      ok(`${how}: and back over the street`, c.far > 9 && c.stuck < 0.5, `${n(c.far, 1)} m`)
      await p.close()
    })
  },
  /// Up a stoop's steps and down again (brownstones on the East Side).
  async stoops(ok) {
    await each([20, ...rates], async fps => {
      let best = 0
      const p = await open('at=1009.5,28,-2846.5,30,0&walk')
      for (const [x, z] of STOOPS) {
        await p.run({ fps, seconds: 12, path: [[x[0], z[0]]], near: 0.4 })
        const a = await p.run({ fps, seconds: 5, path: [[x[1], z[1]]], near: 0.3 })
        const b = await p.run({ fps, seconds: 6, path: [[x[0], z[0]]], near: 0.4 })
        best = Math.max(best, a.to.y - a.from.y)
        ok(`${fps} fps: up a stoop and down`, a.to.y - a.from.y > 0.4 && Math.abs(b.to.y - a.from.y) < 0.25 && a.air + b.air < 0.4, `up ${n(a.to.y - a.from.y)} m, down ${n(a.to.y - b.to.y)} m, in the air ${n(a.air + b.air)} s, camera ${n(Math.max(a.camJump, b.camJump), 3)} m`)
      }
      await p.close()
    })
  },
  /// Runs about blindly: never through a wall, never stuck, never under the ground.
  walls: ok => blunder(ok, [349, 574, 60, false], 'midtown', 1),
  corners: ok => blunder(ok, [1009, -2847, 20, false], 'among stoops', 2),
  bumps: ok => blunder(ok, [349, 574, 60, true], 'on the bike', 3),
  jams: ok => blunder(ok, [349, 574, 60, true], 'on the bike among cars and people', 4, true),
  pockets: ok => each([[349, 574], [247.2, 733], [1009, -2830], [994, -2835], [341, 553]], (at, k) => pocket(ok, at, k + 1, rates[k % rates.length])),
  /// At the bike docks: walks out from among them every way, takes a bike, rides, and brings it back.
  async docks(ok) {
    await each(DOCKS.flatMap((d, k) => [[...d, rates[k % rates.length]]]), async ([x, y, z, yaw, fps]) => {
      const say = t => `by the docks at ${x}, ${z}, ${fps} fps: ${t}`, front = [Math.sin(yaw), Math.cos(yaw)], right = [front[1], -front[0]]
      const at = (along, ahead) => [x + right[0] * along + front[0] * ahead, z + right[1] * along + front[1] * ahead], deg = v => v * 180 / Math.PI
      let least = 99, where = '', jump = 0
      const [px, pz] = at(0.4, 2.6), p = await open(`at=${px},${y + 1.6},${pz},${deg(yaw)},0&walk`)
      for (const along of [0, 0.8, 1.6]) for (const ahead of [0.9, -0.3]) {
        await p.to(...at(along, ahead), 0, fps)
        await p.run({ fps, seconds: 0.2, keys: ['W'] })   // (set down on a bike, one is moved off it at the first step)
        // The best of four ways out from there.
        let far = 0
        for (let turn = 0; turn < 4 && far < 1.5; turn++) {
          const r = await p.run({ fps, seconds: 2.5, keys: ['W'], look: deg(yaw) + 180 * (ahead < 0) + 180 + turn * 90, settle: true, walls: true })
          far = Math.max(far, Math.hypot(r.to.x - r.from.x, r.to.z - r.from.z)); jump = Math.max(jump, r.maxJump)
        }
        if (far < least) { least = far; where = `${along}, ${ahead}` }
      }
      ok(say('always a way out from among them'), least > 1.5 && jump < 0.3, `at least ${n(least)} m (from ${where}), moved ${n(jump, 3)} m at once`)
      await p.to(px, pz, deg(yaw), fps)
      const on = await p.run({ fps, seconds: 2.4, steps: [[0.2, 'E']], settle: true })
      ok(say('unlocks a bike'), !!on.to.bike, `on it at ${n(on.to.x, 1)}, ${n(on.to.z, 1)}`)
      // Backs out, as one does, and rolls in again.
      let ride = await p.run({ fps, seconds: 4, keys: ['S'] })
      // (On a sidewalk the houses are close behind: along the row, then.)
      const tight = Math.hypot(ride.to.x - on.to.x, ride.to.z - on.to.z) < 2
      if (tight) ride = await p.run({ fps, seconds: 10, path: [at(6, 2.9)], near: 2 })
      const gone = Math.hypot(ride.to.x - on.to.x, ride.to.z - on.to.z)
      ok(say('rides out on it'), gone > 2, `${n(gone, 1)} m`)
      const back = tight ? ride : await p.run({ fps, seconds: 10, path: [at(0.4, 2.6)], near: 2.6 })   // (any of the row's docks will do)
      const off = await p.run({ fps, seconds: 2.5, steps: [[0.6, 'E'], [1.8, 'Q']] }), owns = await p.owns()
      ok(say('brings it back'), back.done && !off.to.bike && !owns && Math.hypot(off.to.x - x, off.to.z - z) < 8, `${back.done ? '' : 'NOT BACK, '}${owns ? 'NOT DOCKED, ' : ''}at ${n(off.to.x, 1)}, ${n(off.to.z, 1)}`)
      let free = 0
      for (let turn = 0; turn < 4 && free < 1.5; turn++) { const r = await p.run({ fps, seconds: 2, keys: ['W'], look: deg(yaw) + 180 + turn * 90 }); free = Math.max(free, Math.hypot(r.to.x - r.from.x, r.to.z - r.from.z)) }
      ok(say('and walks off'), free > 1.5, `${n(free, 1)} m`)
      await p.close()
    })
  },
  /// Round the small buildings that have a face of their own (places_houses.blood), up against each side, and off again; and over
  /// the tunnels whose ends stood out of the ground (tools/winter/mend_tunnels.py).
  async houses(ok) {
    await each(HOUSES, async ([name, x, z, half, deep, yaw], k) => {
      const fps = rates[k % rates.length], [s, c] = [Math.sin(yaw), Math.cos(yaw)], at = (u, v) => [x + c * u + s * v, z - s * u + c * v]
      const [a, b] = [half + 1.7, deep + 1.7], [px, pz] = at(0, b), p = await open(`at=${px},30,${pz},${yaw * 180 / Math.PI},0&walk`, true)   // (alone, one would walk through things)
      const r = await p.run({ fps, seconds: 120, near: 0.8, among: true, path: [[a, b], [a, 0], [a, -b], [0, -b], [-a, -b], [-a, 0], [-a, b], [0, b]].map(q => at(...q)), settle: true })
      // (Leaning on a wall to let a car by, it only steps back after a second.)
      ok(`${name}, ${fps} fps: all the way round`, r.done && r.stuck < 2 && r.maxJump < 0.3, `${n(r.far, 1)} m in ${n(r.time, 1)} s, slow for ${n(r.stuck)} s, ${r.target} of 8, moved ${n(r.maxJump, 3)} m at once${r.maxJump < 0.3 ? '' : ' ' + r.jumped}`)
      const inside = [], held = []
      for (const [turn, u, v] of [[0, 0, b], [90, a, 0], [180, 0, -b], [270, -a, 0]]) {
        await p.to(...at(u, v), (yaw * 180 / Math.PI) + turn, fps)
        const w = await p.run({ fps, seconds: 3, keys: ['W'], settle: true }), [dx, dz] = [w.to.x - x, w.to.z - z]
        if (Math.abs(c * dx - s * dz) < half * 0.8 && Math.abs(s * dx + c * dz) < deep * 0.8) inside.push(turn)
        const off = await p.run({ fps, seconds: 2, keys: ['S'] })
        if (off.far < 1) held.push(turn)
      }
      ok(`${name}: no way in, and off again from every side`, !inside.length && !held.length, `in from ${inside.join() || 'nowhere'}, held at ${held.join() || 'none'}`)
      await p.close()
    })
    await each([['West Drive over the 65th Street Transverse', [[655, -1477], [664, -1485], [671.5, -1491.5], [678.6, -1498.4], [688.5, -1509.3], [698, -1522]]],
      ['East Drive over the 86th', [[1898, -2616], [1903, -2624], [1908, -2633]]]], async ([name, path]) => {
      const p = await open(`at=${path[0][0]},40,${path[0][1]},0,0&walk`), r = await p.run({ fps: 30, seconds: 80, near: 1.5, path, keep: 1, settle: true })
      const step = Math.max(...r.log.map((q, k) => k ? Math.abs(q.y - r.log[k - 1].y) : 0))
      ok(`${name}: level`, r.done && step < 0.12, `${n(r.far, 1)} m, ${n(step, 3)} m up or down at once at most, from ${n(Math.min(...r.log.map(q => q.y)), 1)} to ${n(Math.max(...r.log.map(q => q.y)), 1)}`)
      await p.close()
    })
  },
  async river(ok) {
    await each(['', '&bike'], async bike => {
      const p = await open(`at=-1020,4,-910,90,0&walk${bike}`)
      const a = await p.run({ fps: 30, seconds: 45, keys: ['W', KEY.shift] })
      const b = await p.run({ fps: 30, seconds: 8, keys: ['W', KEY.shift], look: 60 })
      ok(`${bike ? 'riding' : 'running'} at the Hudson: stays on the shore`, a.minY > 0.5 && b.minY > 0.5 && a.far > 5, `${n(a.far, 1)} m to ${n(a.to.x, 1)}, lowest ${n(Math.min(a.minY, b.minY))} m`)
      await p.close()
    })
  },
  /// Among the cars: standing in a lane on foot and on the bike, and going at parked and waiting ones.
  async cars(ok) {
    await each(['', '&bike'].flatMap(b => rates.map(f => [b, f])), async ([bike, fps]) => {
      const say = t => `${fps} fps, ${bike ? 'riding' : 'on foot'}: ${t}`
      const p = await open(`at=-133.2,14,1445.5,${north},0&walk${bike}`, true)
      const r = await p.run({ fps, seconds: 45 })
      ok(say('cars stop for whoever stands in the road'), r.car > 0.25 && r.car < 90 && Math.hypot(r.to.x - r.from.x, r.to.z - r.from.z) < 0.05, `the nearest came to ${n(r.car)} m`)
      let runs = 0, met = 0, least = 99, jolt = 0, walls = 0
      for (let k = 0; k < 6; k++) {
        const a = await p.run({ fps, seconds: 6, keys: ['W', ...(k % 2 ? [KEY.shift] : [])], chase: 0, walls: true })
        runs++; least = Math.min(least, a.car); met += a.car < (bike ? 1.1 : 0.45); walls += a.walls; jolt = Math.max(jolt, a.maxJump)
        await p.run({ fps, seconds: 2.5, keys: ['S', k % 2 ? 'A' : 'D'] })
      }
      ok(say('goes at cars and never into one'), met > 2 && least > 0.1 && !walls && jolt < 0.3, `met ${met} in ${runs} tries, the body's middle never nearer than ${n(least)} m, moved ${n(jolt, 3)} m at once`)
      await p.close()
    })
  },
  /// On skates at the three rinks: how fast, how far to a stop, the same at any frame rate, never through the boards or anyone.
  async skating(ok) {
    await each(RINKS.flatMap(rink => rates.map(f => [rink, f])), async ([rink, fps]) => {
      const say = t => `${rink.name}, ${fps} fps: ${t}`, yaw = Math.atan2(rink.out[0], rink.out[1]) * 180 / Math.PI
      const [sx, sz] = rink.spot(2.89, 4.35), press = [[0.2, 'E']]
      const p = await open(`at=${sx},0,${sz},${yaw},0&walk`)
      const on = async p => { await p.run({ fps, seconds: 3.2, steps: press }); await p.run({ fps, seconds: 8, path: [rink.spot(0.1, 4.0), rink.spot(0, 1.7)], near: 0.4 }); return p.run({ fps, seconds: 5.2, steps: press, look: yaw }) }
      const start = await on(p)
      const room = s => rink.inside(s.x, s.z)
      ok(say('laced up and on the ice'), room(start.to) > 0.4 && start.to.surface !== 0, `${n(room(start.to))} m in from the boards`)
      // Straight on, easy pushes, then a stop.
      const go = await p.run({ fps, seconds: 3.2, keys: ['W'], look: yaw }), stop = await p.run({ fps, seconds: 2.4, keys: ['S'], stop: 'still' })
      took[`${rink.name}`] ??= {}; took[rink.name][fps] = [go.to.x, go.to.z, go.to.speed, stop.to.x, stop.to.z]
      ok(say('pushes off, and stops'), go.to.speed > 2.2 && go.to.speed < 4 && stop.to.speed < 0.15 && stop.far > 0.7 && stop.far < 3.6, `${n(go.to.speed)} m/s after 3.2 s, to a stop in ${n(stop.far)} m and ${n(stop.time)} s`)
      // Round and round, as fast as can be.
      const round = await p.run({ fps, seconds: 24, keys: [KEY.shift], path: rink.round(3), near: 2.5, keep: 1 })
      const top = Math.max(...round.log.map(s => s.speed))
      ok(say('laps at full tilt, never over 6.3 m/s'), top > (rink.name === 'Rockefeller' ? 4.3 : 5.0) && top < 6.3 && round.far > 70, `${n(round.far, 0)} m in ${n(round.time, 0)} s, ${n(top)} m/s at most`)
      // At the boards, from everywhere to everywhere.
      let least = 99, hits = 0, falls = 0, jump = 0
      for (let k = 0; k < 14; k++) {
        const r = await p.run({ fps, seconds: rink.across, keys: ['W', KEY.shift], look: yaw + k * 139, keep: 1 })
        const d = Math.min(...r.log.map(room)); least = Math.min(least, d); hits += d < 0.45; jump = Math.max(jump, r.maxJump); falls += Math.min(...r.log.map(s => s.cy)) < start.to.cy - 0.5
      }
      ok(say('goes at the boards and never into them'), least > 0.35 && hits > 6 && jump < 0.12, `against them ${hits} times of 14, never nearer than ${n(least)} m, down ${falls} times`)
      await p.close()
      if (fps !== rates[0]) return
      // Among the others.
      const q = await open(`at=${sx},0,${sz},${yaw},0&walk`, true)
      await on(q)
      const with_ = await q.run({ fps, seconds: 30, path: rink.round(3), near: 2.5, keep: 1 }), into = await q.run({ fps, seconds: 20, keys: ['W', KEY.shift], chase: 1, keep: 1 })
      const near = Math.min(with_.person, into.person)
      ok(say('round among the others, then straight at them: nobody skated through'), near > 0.36 && with_.far > 45, `${n(with_.far, 0)} m in ${n(with_.time, 0)} s, slow for ${n(with_.slow, 1)} s, nobody nearer than ${n(near)} m`)
      await q.close()
    })
    for (const [name, by] of Object.entries(took)) { const [a, b] = Object.values(by); if (b) { const off = Math.hypot(a[0] - b[0], a[1] - b[1]), then = Math.hypot(a[3] - b[3], a[4] - b[4]); ok(`${name}: the same at ${rates[0]} and ${rates[1]} fps`, off < 0.15 && then < 0.2, `${n(off, 3)} m apart after pushing off, ${n(then, 3)} m after the stop`) } }
  },
  /// Among people: going at them.
  async people(ok) {
    await each(['', '&bike'].flatMap(b => rates.map(f => [b, f])), async ([bike, fps]) => {
      const p = await open(`at=-119.5,14,1450.5,${north},0&walk${bike}`, true)
      let met = 0, least = 99, stuck = 0, jump = 0
      for (let k = 0; k < 10; k++) {
        const a = await p.run({ fps, seconds: 5, keys: ['W', ...(k % 2 ? [KEY.shift] : [])], chase: 1, walls: true })
        met += a.person < (bike ? 1.1 : 0.7); least = Math.min(least, a.person); stuck = Math.max(stuck, a.stuck); jump = Math.max(jump, a.maxJump)
        if (bike) await p.run({ fps, seconds: 1.5, keys: ['S', 'D'] })
      }
      ok(`${fps} fps, ${bike ? 'riding' : 'on foot'}: goes at people and never through one`, met > 2 && least > 0.28 && jump < 0.3, `met ${met} in 10 tries, never nearer than ${n(least)} m, moved ${n(jump, 3)} m at once`)
      await p.close()
    })
  },
  /// With the traffic down Fifth Avenue, on the bike and running in the road.
  amid30: ok => amid(ok, 30), amid144: ok => amid(ok, 144),
  sprint30: ok => far(ok, 'sprinting up Fifth Avenue', 30, FIFTH(1000), `at=-133.2,14,1445.5,${north},0&walk`, [KEY.shift], 4.3, 6.6),
  sprint144: ok => far(ok, 'sprinting up Fifth Avenue', 144, FIFTH(1000), `at=-133.2,14,1445.5,${north},0&walk`, [KEY.shift], 4.3, 6.6),
  fifth30: ok => far(ok, 'riding up Fifth Avenue', 30, FIFTH(1000), `at=-133.2,14,1445.5,${north},0&bike&walk`, [KEY.shift], 5.5, 9.2),
  fifth144: ok => far(ok, 'riding up Fifth Avenue', 144, FIFTH(1000), `at=-133.2,14,1445.5,${north},0&bike&walk`, [KEY.shift], 5.5, 9.2),
  park30: ok => far(ok, 'riding through Central Park', 30, PARK, `at=473,24,-852,${north},0&bike&walk`, [], 4.5, 9),
  park144: ok => far(ok, 'riding through Central Park', 144, PARK, `at=473,24,-852,${north},0&bike&walk`, [], 4.5, 9),
  parkfoot: ok => far(ok, 'running through Central Park', 30, PARK, `at=473,24,-852,${north},0&walk`, [KEY.shift], 3.8, 6.6),
  /// Bethesda Terrace: down one great stair and up the other, through the arcade up to the Mall, and round the fountain, on foot and by bike.
  async bethesda(ok) {
    const [C, S] = [0.958820, 0.284015], at = (u, w) => [1236.75 + u * C - w * S, -1813.25 + u * S + w * C]
    const here = s => [(s.x - 1236.75) * C + (s.z + 1813.25) * S, (s.z + 1813.25) * C - (s.x - 1236.75) * S, s.y - 16.95]
    const ring = r => Array.from({ length: 17 }, (_, k) => at(Math.sin(k * Math.PI / 8) * r, Math.cos(k * Math.PI / 8) * r))
    const start = (u, w) => `at=${at(u, w)[0]},24,${at(u, w)[1]},163.5,0`
    // What the way is, how high it ends, how many meters of it may be in the air.
    const WAYS = [
      ['up the east stairs, along the balustrade and down the west ones', [17.6, 36], [[17.6, 44], [17.6, 60], [0, 60], [-17.6, 60], [-17.6, 44], [-17.6, 36]], 0, 4.2],
      ['through the arcade and up to the Mall', [0, 34], [[0, 46], [0, 53], [0, 60], [0, 68], [0, 80], [0, 104], [0, 112]], 5.8, 5.6],
      ['round the fountain', [0, 18.5], ring(18.5).map(([x, z]) => here({ x, z, y: 0 })), 0, 0.2],
    ]
    await each(rates.flatMap(f => WAYS.map(w => [f, w])), async ([fps, [what, from, way, ends, top]]) => {
      const p = await open(`${start(...from)}&walk`)
      await p.to(...at(...from), 163.5, fps)
      const r = await p.run({ fps, seconds: 90, path: way.map(([u, w]) => at(u, w)), near: 0.8, walls: true, keep: 4 })
      const [u, w, y] = here(r.to), high = Math.max(...r.log.map(s => s.y)) - 16.95
      ok(`${fps} fps: walks ${what}`, r.done && Math.abs(y - ends) < 0.5 && high > top - 0.35 && high < Math.max(top, ends) + 0.5 && r.minY > 16.6 && r.walls === 0 && r.air < 0.6,
        `${n(r.far, 0)} m in ${n(r.time, 0)} s to ${n(u, 1)}, ${n(w, 1)} at ${n(y)} m, highest ${n(high)} m, ${n(r.air)} s in the air, through ${r.walls} walls, camera ${n(r.camJump, 3)} m`)
      if (what !== WAYS[2][0]) return p.close()
      // The basin's rim is knee high: one can stand on its step, not hop over it.
      await p.to(...at(0, 18), -16.5, fps)
      const rim = await p.run({ fps, seconds: 4, keys: ['W'], look: -16.5, walls: true }), [, , step] = here(rim.to)
      const hop = await p.run({ fps, seconds: 4, keys: ['W', KEY.shift], steps: [[0.3, KEY.space], [1.6, KEY.space], [2.8, KEY.space]], walls: true }), [u1, w1] = here(hop.to)
      ok(`${fps} fps: up on the rim's step and no farther`, Math.abs(step - 0.16) < 0.03 && Math.hypot(u1, w1) > 15.1 && Math.hypot(u1, w1) < 16.5 && rim.walls + hop.walls === 0, `${n(Math.hypot(u1, w1))} m out, ${n(step)} m up`)
      await p.close()
    })
    await each(rates, async fps => {
      const p = await open(`${start(0, 20)}&walk&bike`)
      const r = await p.run({ fps, seconds: 60, path: [...ring(20), ...ring(20).slice(0, 9)], near: 2.5, walls: true })
      ok(`${fps} fps: rides round the fountain`, r.done && r.walls === 0 && r.to.bike && r.air < 0.3, `${n(r.far, 0)} m in ${n(r.time, 0)} s, ${r.walls} times through a wall, ${n(r.air)} s in the air`)
      await p.close()
    })
  },
  /// Washington Square's fountain: over its rim, across the snow in it, out on the other side.
  async washington(ok) {
    await each(rates, async fps => {
      const [x, z] = [-1007.79, 3018.03], [dx, dz] = [-Math.sin(32.46 * Math.PI / 180), Math.cos(32.46 * Math.PI / 180)], at = d => [x + dx * d, z + dz * d]
      const out = s => (s.x - x) * dx + (s.z - z) * dz, yaw = Math.atan2(dx, dz) * 180 / Math.PI + 11
      const p = await open(`at=${at(15)[0]},11,${at(15)[1]},${yaw},0&walk`)
      await p.to(...at(15), yaw, fps)
      const r = await p.run({ fps, seconds: 21, keys: ['W'], look: yaw, walls: true, keep: 4 }), high = Math.max(...r.log.map(s => s.y))
      ok(`${fps} fps: over the rim and across`, out(r.to) < -13 && r.walls === 0 && high > 8.9 && high < 9.1 && r.minY > 8 && r.air < 0.5, `to ${n(out(r.to))} m past the middle, highest ${n(high)} m, lowest ${n(r.minY)} m, ${n(r.air)} s in the air, through ${r.walls} walls`)
      await p.close()
    })
  },
  async bike(ok) {
    await each([20, ...rates], async fps => {
      const p = await open(`at=-133.2,14,1445.5,${north},0&walk&bike`), say = t => `${fps} fps: ${t}`
      let r = await p.run({ fps, seconds: 1.5, steps: [[0.1, 'E']] })
      const near = Math.hypot(r.to.bx - r.to.x, r.to.bz - r.to.z)
      ok(say('E gets off, the bike beside one'), near > 0.4 && near < 2.5 && !r.to.bike, `${n(near)} m away`)
      r = await p.run({ fps, seconds: 1.5, steps: [[0.1, 'E']] })
      ok(say('E gets on'), r.to.bike && r.camJump < 0.35, `camera ${n(r.camJump, 3)} m a frame`)
      r = await p.run({ fps, seconds: 12, keys: ['W'] })
      ok(say('cruises at 6 m/s'), Math.abs(r.to.speed - 6) < 0.6 && r.air < 0.3, `${n(r.to.speed)} m/s, lean ${n(r.maxLean)}`)
      r = await p.run({ fps, seconds: 8, keys: ['W', KEY.shift] })
      ok(say('sprints at 9 m/s'), r.to.speed > 8 && r.to.speed < 9.3, `${n(r.to.speed)} m/s`)
      const v = r.to.speed
      r = await p.run({ fps, seconds: 2.5 })
      ok(say('freewheels'), r.to.speed > v - 4 && r.to.speed < v - 0.5, `${n(v)} to ${n(r.to.speed)} m/s in 2.5 s`)
      const u = r.to.speed
      r = await p.run({ fps, seconds: 8, keys: ['S'], stop: 'still' })
      ok(say('brakes'), r.to.speed < 0.05 && r.far > u * u / 2 / 6 && r.far < u * u / 2 / 1.5, `from ${n(u)} m/s in ${n(r.far, 1)} m, ${n(r.time)} s, skid ${n(r.skid)}`)
      await p.run({ fps, seconds: 3, keys: ['W'] })
      r = await p.run({ fps, seconds: 2.5, keys: ['W', 'D'] })
      ok(say('D turns right, leaning'), r.to.yaw < r.from.yaw - 0.8 && r.to.lean < -0.03 || r.to.yaw < r.from.yaw - 0.8 && Math.abs(r.to.lean) > 0.03, `${n((r.from.yaw - r.to.yaw) * 57.3, 0)} degrees, lean ${n(r.to.lean)}`)
      await p.run({ fps, seconds: 5, keys: ['S'], stop: 'still' })
      r = await p.run({ fps, seconds: 1.5, steps: [[0.1, 'E']] })
      const off = Math.hypot(r.to.bx - r.to.x, r.to.bz - r.to.z)
      ok(say('E gets off beside it'), !r.to.bike && off > 0.3 && off < 1.6 && r.to.grounded, `${n(off)} m away`)
      const facing = r.to.yaw * 57.3
      r = await p.run({ fps, seconds: 3, keys: ['W'] })
      if (r.far <= 2) r = await p.run({ fps, seconds: 3, keys: ['W'], look: facing + 180 })   // (docked bikes or a wall right ahead: the other way)
      ok(say('and walks on'), r.far > 2 || r.stuck < 1.4, `${n(r.far)} m`)
      await p.close()
    })
  },
  async dock(ok) {
    const own = await open(`at=-133.2,14,1445.5,${north},0&walk`)
    const came = await own.run({ fps: 30, seconds: 3, steps: [[0.1, 'E'], [1.5, 'B']] })
    ok('away from the docks neither E nor B gets one a bike', !came.to.bike && !await own.owns(), 'none')
    await own.close()
    await each([[-52.36, 13.08, 1315.16, -2.0726], [276.87, 16.8, -27.99, -0.5028], [246.88, 21.37, -626.17, -1.972]], async ([x, y, z, yaw]) => {
      const p = await open(`at=${x + 2.6 * Math.sin(yaw)},${y + 1.5},${z + 2.6 * Math.cos(yaw)},0,0&walk`)
      const r = await p.run({ fps: 30, seconds: 2, steps: [[0.3, 'E']] })
      ok('unlocks a bike', r.to.bike, `at ${n(r.to.x, 1)}, ${n(r.to.z, 1)}`)
      let q = await p.run({ fps: 30, seconds: 4, keys: ['W'] })
      if (q.far <= 3) q = await p.run({ fps: 30, seconds: 4, keys: ['S'] })   // (nose to the row: out backwards, as one does)
      ok('and rides off', q.far > 3, `${n(q.far, 1)} m`)
      await p.close()
    })
  },
  /// The same keys, the same way at every frame rate.
  async same(ok) {
    await each(['', '&bike'], async bike => {
      const ends = await each([20, 30, 60, 144], async fps => {
        const p = await open(`at=-133.2,14,1445.5,${north},0&walk${bike}`)
        await p.run({ fps, seconds: 4, keys: ['W', KEY.shift] })
        const r = await p.run({ fps, seconds: 2, keys: ['W', 'D'] }); await p.close()
        return r.to
      })
      const apart = Math.max(...ends.map(a => Math.hypot(a.x - ends[3].x, a.z - ends[3].z)))
      ok(`${bike ? 'riding' : 'on foot'}: 20, 30, 60 and 144 fps end up in one place`, apart < 0.7, `${n(apart)} m apart after 6 s`)
    })
  },
}
const STOOPS = [[[1008.7, 1006.9], [-2845.4, -2841.9]]]

/// A kilometer: without falling, sticking, or a hitch as the city streams in.
async function far(ok, what, fps, path, start, keys, slowest, fastest) {
  const p = await open(start)
  const r = await p.run({ fps, seconds: 400, path, keys, near: 6, rate: 6, keep: fps })
  const v = r.far / r.time
  ok(`${what} at ${fps} fps`, r.done && v > slowest && v < fastest, `${n(r.far, 0)} m in ${n(r.time, 0)} s = ${n(v)} m/s${r.done ? '' : `, stopped at ${n(r.to.x, 1)}, ${n(r.to.y, 1)}, ${n(r.to.z, 1)} on the way to ${path[r.target]}`}`)
  ok(`${what} at ${fps} fps: never falls or sticks`, r.aloft < 0.6 && r.stuck < 0.5 && r.maxDown < 0.6 && !r.errors.length, `off the ground at most ${n(r.aloft)} s, slow ${n(r.slow)} s, biggest drop in a frame ${n(r.maxDown)} m ${r.errors}`)
  ok(`${what} at ${fps} fps: no stutter`, r.maxJump < 0.05 && r.cpu.p99 < 8, `frames take ${n(r.cpu.mean)} ms, 99 in 100 under ${n(r.cpu.p99, 1)}, the longest ${n(r.cpu.max, 1)}; camera ${n(r.camJump, 3)} m`)
  await p.close()
}

async function amid(ok, fps) {
  const path = FIFTH(620, 20).reverse(), [x, z] = path.shift()
  await each(['', '&bike'], async bike => {
    const p = await open(`at=${x},25,${z},${north + 180},0&walk${bike}`, true)
    const r = await p.run({ fps, seconds: 200, path: bike ? path : path.slice(0, 15), near: 7, rate: 6, among: true, keys: bike ? [] : [KEY.shift] }), v = r.far / r.time
    // Stopped: what's there, and whether one just walks away from it.
    let about = ''
    if (!r.done) {
      about = await p.run({ fps, seconds: 0.1 }) && await p.near(r.to.x, r.to.z)
      const ways = []
      for (const look of [0, 90, 180, 270]) ways.push(n((await p.run({ fps, seconds: 1.5, look, keys: ['W'] })).far, 1))
      about = `, by ${about}; then walks ${ways.join(', ')} m to N, W, S, E`
    }
    ok(`${bike ? 'riding' : 'running'} down Fifth Avenue among the cars at ${fps} fps`, r.done && v > 2.5 && r.car > 0.1 && r.aloft < 0.6 && r.maxJump < 0.3 && !r.errors.length, `${n(r.far, 0)} m in ${n(r.time, 0)} s = ${n(v)} m/s, nearest car ${n(r.car)} m, slow ${n(r.slow)} s, moved ${n(r.maxJump, 3)} m at once${r.done ? '' : `, stopped at ${n(r.to.x, 1)}, ${n(r.to.z, 1)}${about}`} ${r.errors}`)
    await p.close()
  })
}

/// Two minutes of running into things. The same every time (without cars and people), or `among` them.
async function blunder(ok, [x0, z0, yaw0, bike], where, seed, among = false) {
  await Promise.all(rates.map(async fps => {
    const p = await open(`at=${x0},20,${z0},${yaw0},0&walk${bike ? '&bike' : ''}`, among)
    await p.to(x0, z0, yaw0, fps)
    let walls = 0, stuck = 0, still = 0, low = 0, far = 0, hits = 0, worst = '', end
    let x = seed * 7919
    const random = () => (x = (x * 48271) % 2147483647) / 2147483647
    for (let k = 0; k < 40; k++) {
      const look = random() * 360 - 180
      const r = await p.run({ fps, seconds: 3, settle: true, keys: ['W', ...(random() < 0.6 ? [16] : []), ...(random() < 0.25 ? ['D'] : [])], look: bike ? undefined : look, walls: true })
      end = r.to
      walls += r.walls; if (r.walls) worst = r.wall
      hits += r.slow > 0.5
      far += r.far
      const went = Math.hypot(r.to.x - r.from.x, r.to.z - r.from.z)
      still = went < 0.3 ? still + 1 : 0; stuck = Math.max(stuck, still)
      low = Math.max(low, r.maxDown)
      // On the bike: back off a wall and turn away, as one does.
      if (bike && went < 1.5) await p.run({ fps, seconds: 2.5, settle: true, keys: ['S', random() < 0.5 ? 'A' : 'D'] })
      if (r.errors.length) { worst = r.errors[0]; walls++; break }
    }
    ok(`${where} at ${fps} fps: two minutes of running into things, never through a wall`, !walls && low < 1, `${n(far, 0)} m, ${hits} times against something, ending at ${n(end.x, 3)}, ${n(end.z, 3)} ${worst}`)
    ok(`${where} at ${fps} fps: never stuck`, stuck < 4, `at most ${stuck} tries in one spot`)
    await p.close()
  }))
}

/// Rides into tight spots from all round, by the same dice every time: one always gets out again (by the blunderer's
/// clumsy rule), and always gets off, walks, and gets on again there.
async function pocket(ok, [px, pz], seed, fps) {
  const p = await open(`at=${px},20,${pz},60,0&walk&bike`)
  let x = seed * 7919, tries = 0, pressed = 0, worst = 0, where = '', afoot = 0, walls = 0
  const random = () => (x = (x * 48271) % 2147483647) / 2147483647
  const starts = [...WEDGES.filter(w => Math.hypot(w[0] - px, w[1] - pz) < 60), ...Array.from({ length: 16 }, () => { const a = random() * 360, d = 2 + random() * 5; return [px + Math.sin(a * Math.PI / 180) * d, pz + Math.cos(a * Math.PI / 180) * d, a] }),
    ...Array.from({ length: 24 }, () => [px + (random() - 0.5) * 70, pz + (random() - 0.5) * 70, random() * 360])]
  for (const start of starts) {
    await p.to(...start, fps); tries++
    let still = 0
    for (let k = 0; k < 8; k++) {
      const r = await p.run({ fps, seconds: 3, settle: true, walls: true, keys: ['W', ...(random() < 0.6 ? [16] : []), ...(random() < 0.3 ? [random() < 0.5 ? 'A' : 'D'] : [])] })
      const went = Math.hypot(r.to.x - r.from.x, r.to.z - r.from.z)
      if (r.errors.length) throw new Error(`the game stopped: ${r.errors[0]}`)
      walls += r.walls
      still = went < 0.3 ? still + 1 : 0
      if (still > worst) { worst = still; where = `${n(r.to.bx, 3)}, ${n(r.to.by, 3)}, ${n(r.to.bz, 3)} from ${start.map(v => n(v, 3))}` }
      if (went >= 1.5) break
      if (!still || k > 1) { await p.run({ fps, seconds: 2.5, settle: true, keys: ['S', random() < 0.5 ? 'A' : 'D'] }); continue }
      // Off, a few steps some way, back, and on again.
      pressed++
      const off = await p.run({ fps, seconds: 1, steps: [[0.1, 'E']] })
      let far = 0
      for (let turn = 0; turn < 8 && far < 0.5; turn++) { const w = await p.run({ fps, seconds: 1.2, keys: ['W'], look: turn * 45, walls: true }); walls += w.walls; far = Math.max(far, Math.hypot(w.to.x - off.to.x, w.to.z - off.to.z)) }
      // (It stays where it's left: back to it first.)
      await p.run({ fps, seconds: 4, path: [[off.to.bx, off.to.bz]], near: 1.7 })
      const on = await p.run({ fps, seconds: 1.2, steps: [[0.1, 'E']] })
      if (off.to.bike || far < 0.5 || !on.to.bike) { afoot++; if (afoot === 1) where += ` (afoot: off ${!off.to.bike}, ${n(far)} m, on ${!!on.to.bike})` }
      await p.run({ fps, seconds: 2.5, settle: true, keys: ['S', random() < 0.5 ? 'A' : 'D'] })
    }
  }
  ok(`by ${px}, ${pz} at ${fps} fps: rides into tight spots and always out again`, worst < 4 && pressed > 0 && !walls, `${tries} rides, ${pressed} times pressed against something, at most ${worst} tries in one spot (${where}), ${walls} times through a wall`)
  ok(`by ${px}, ${pz} at ${fps} fps: gets off there, walks and gets on`, !afoot, `${pressed} times, ${afoot} failed`)
  await p.close()
}
/// Where the bike once stuck, a wheel over a wall: x, z, yaw it was ridden from.
const WEDGES = [[-69.172, 1291.14, 38.76], [309.703, 567.756, 52.69], [988.173, -2824.63, 67.96], [1043.931, -2852.703, 227.3], [338.731, 554.094, 313.9], [1024.758, -2812.382, 252.59], [247.199, 733.03, 94], [341.087, 553.338, 347.7]]

if (process.env.TRY) {   // TRY='{"at":"x,y,z,yaw,0&walk","run":[{...}, ...]}' plays those and prints a line a second
  const t = JSON.parse(process.env.TRY), p = await open(`at=${t.at}`)
  for (const r of t.run) for (const s of (await p.run({ fps: 60, keep: 30, ...r })).log) console.log(['x', 'y', 'z', 'yaw', 'speed', 'grounded', 'bank', 'surface', 'jolt', 'lean'].map(k => `${k} ${n(s[k])}`).join('  '))
  await browser.close(); server?.kill(); process.exit()
}
const wanted = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(parts)
let bad = 0
const t0 = Date.now(), todo = [...wanted]
await Promise.all(Array.from({ length: 8 }, async () => {
  while (todo.length) {
    const name = todo.shift(), lines = [], start = Date.now()
    try { await parts[name]((what, held, numbers) => { if (!held) bad++; lines.push(`  ${held ? 'ok  ' : 'FAIL'} ${what}: ${numbers}`) }) }
    catch (error) { bad++; lines.push(`  FAIL ${String(error.stack ?? error).slice(0, 500)}`) }
    console.log(`${name} (${n((Date.now() - start) / 1000, 0)} s)\n${lines.join('\n')}`)
  }
}))
console.log(bad ? `${bad} failed` : `all held, ${n((Date.now() - t0) / 1000, 0)} s`)
await browser.close(); server?.kill()
process.exit(bad ? 1 : 0)
