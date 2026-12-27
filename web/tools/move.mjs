#!/usr/bin/env node
// Walks, runs and rides through the city by the keys and the stick, in real Chrome, and checks how it went.
//   node tools/move.mjs [part ...]      parts: see the end of this file; none = all
// The page's frames are called by this script with clock times of its own, so 20, 30 and 144 frames a second are exactly
// that, and faster than real time. Options (env): FPS=30,144 JOBS=4 URL= CHROME= VERBOSE=1
import puppeteer from 'puppeteer-core'
import { spawn } from 'node:child_process'
import { join } from 'node:path'

const NAMES = ['x', 'y', 'z', 'yaw', 'pitch', 'speed', 'grounded', 'bike', 'surface', 'foot', 'lean', 'skid', 'grade', 'cx', 'cy', 'cz', 'energy', 'bank', 'jolt', 'landed', 'bx', 'by', 'bz']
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
  const key = (code, down) => winter.input(down ? 1 : 2, code)
  /// fps, seconds; keys: held; steps: [[at second, key pressed once], ...]; path: [[x, z], ...] to follow by stick (foot: by looking);
  /// look: yaw to turn to (degrees); stop: 'path' | 'still'; keep: every so many-th frame's facts come back.
  window.run = async o => {
    if (!driving) { driving = true; await new Promise(r => real(r)); await breathe(); now = performance.now() }
    const dt = 1 / o.fps, held = (o.keys ?? []).map(k => typeof k === 'string' ? k.charCodeAt(0) : k)
    held.forEach(k => key(k, true))
    const r = { frames: 0, time: 0, far: 0, maxJump: 0, maxUp: 0, maxDown: 0, air: 0, minY: 1e9, maxEye: 0, eyeJerk: 0, camJump: 0, maxLean: 0, skid: 0, feet: 0, cpu: [], log: [], surfaces: {}, slow: 0, stuck: 0, off: 0, next: 0 }
    const presses = [...(o.steps ?? [])]
    let s = facts(), last = s, still = 0, target = 0
    r.from = s
    const turnTo = (a, b) => { let d = (b - a) % (2 * Math.PI); if (d > Math.PI) d -= 2 * Math.PI; if (d < -Math.PI) d += 2 * Math.PI; return d }
    let vyEye = 0, ahead = s.yaw
    for (let k = 0; k < o.seconds * o.fps; k++) {
      while (presses.length && presses[0][0] <= k * dt) { const c = presses.shift()[1]; winter.input(6, typeof c === 'string' ? c.charCodeAt(0) : c) }
      if (o.look !== undefined) winter.input(3, 0, -turnTo(s.yaw, o.look * Math.PI / 180) / 0.0022 * Math.min(1, dt * 12), 0)
      if (o.path) {
        while (target < o.path.length && Math.hypot(o.path[target][0] - s.x, o.path[target][1] - s.z) < (o.near ?? 4)) target++
        if (target >= o.path.length) { r.done = true; break }
        const [tx, tz] = o.path[target], want = Math.atan2(-(tx - s.x), -(tz - s.z))
        if (s.bike) {
          const v = Math.hypot(s.x - last.x, s.z - last.z) > 1e-4 ? Math.atan2(-(s.x - last.x), -(s.z - last.z)) : ahead
          ahead = v
          const off = turnTo(v, want)
          winter.input(4, 0, Math.max(-1, Math.min(1, -off * 2.2)), Math.abs(off) > 0.9 ? 0.5 : 1)
        } else { winter.input(3, 0, -turnTo(s.yaw, want) / 0.0022 * Math.min(1, dt * 8), 0); winter.input(4, 0, 0, 1) }
      } else if (o.stick) winter.input(4, 0, o.stick[0], o.stick[1])
      now += dt * 1000
      const calls = waiting; waiting = []
      const t0 = performance.now()
      for (const f of calls) f(now)
      r.cpu.push(performance.now() - t0)
      last = s; s = facts()
      const step = Math.hypot(s.x - last.x, s.z - last.z)
      r.frames++; r.time += dt; r.far += step
      r.maxJump = Math.max(r.maxJump, step - Math.max(s.speed, last.speed) * dt)
      r.maxUp = Math.max(r.maxUp, s.y - last.y); r.maxDown = Math.max(r.maxDown, last.y - s.y)
      if (!s.grounded) r.air += dt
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
      if (winter.errors.length) break
      // Let tiles come in, and the GPU keep up.
      if (k % 8 === 7) await winter.gpu.device.queue.onSubmittedWorkDone(); else await breathe()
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
if (!url) {
  const port = 5900 + Math.floor(Math.random() * 90)
  server = spawn(join(import.meta.dirname, '../node_modules/.bin/vite'), ['--port', String(port), '--strictPort'], { cwd: join(import.meta.dirname, '..'), stdio: 'ignore' })
  url = `http://localhost:${port}/`
  for (let k = 0; k < 100; k++) { try { await fetch(url); break } catch { await new Promise(r => setTimeout(r, 100)) } }
}
const browser = await puppeteer.launch({
  executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--mute-audio', '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows'],
})
const n = (x, d = 2) => Number(x).toFixed(d)
async function open(query) {
  const page = await (await browser.createBrowserContext()).newPage()
  await page.setViewport({ width: 480, height: 270 })
  await page.evaluateOnNewDocument(inPage, NAMES)
  await page.goto(`${url}?weather=clear&time=13&quality=low&${query}`)
  await page.waitForFunction(() => window.winter?.errors.length || window.winter?.settled(), { timeout: 60000, polling: 100 })
  for (let k = 0, calm = 0; k < 100 && calm < 4; k++) { calm = await page.evaluate(() => window.winter.settled()) ? calm + 1 : 0; await new Promise(r => setTimeout(r, 60)) }
  return { run: o => page.evaluate(o => window.run(o), o), shot: path => page.screenshot({ path }), close: () => page.close() }
}
const p = await open('at=-133,14.2,1450,-29,0&walk')
console.log(JSON.stringify(await p.run({ fps: 60, seconds: 1 }), null, 1)); await browser.close(); server?.kill()
