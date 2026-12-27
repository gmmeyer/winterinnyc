#!/usr/bin/env node
// Pictures of the game from real Chrome (WebGPU), for looking at your work.
//   node tools/shot.mjs OUTDIR name="at=x,y,z,yaw,pitch&time=14.5&weather=snow" [name2=...]
// Options (env): SIZE=1600x900, URL (else its own dev server on a free port), FRAMES=90 (drawn after all is
// loaded), PHONE=1 (iPhone-like screen, touch and the phone tier), PERF=1 (frame time and passes),
// CENSUS=1 (triangles one frame draws, by pipeline; with &levels in the query, by mesh too),
// DO='js' (runs in the page after loading, e.g. hold a key: winter.input(1, 87)), CHROME=path.
import puppeteer from 'puppeteer-core'
import { spawn } from 'node:child_process'
import { createServer } from 'node:net'
import { mkdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
const [out, ...shots] = process.argv.slice(2)
if (!shots.length) { console.error('usage: shot.mjs OUTDIR name=query ...'); process.exit(2) }
mkdirSync(out, { recursive: true })
let url = process.env.URL, server
if (!url) {
  // A port that's free now: others may be at work on this machine.
  const port = await new Promise(done => { const s = createServer().listen(0, () => { const { port } = s.address(); s.close(() => done(port)) }) })
  server = spawn(join(import.meta.dirname, '../node_modules/.bin/vite'), ['--port', String(port), '--strictPort'], { cwd: join(import.meta.dirname, '..'), stdio: ['ignore', 'ignore', 'inherit'] })
  url = `http://localhost:${port}/`
  let gone = false; server.on('exit', () => { gone = true })
  // Slow to start on a busy machine.
  for (let k = 0; ; k++) {
    if (await fetch(url).then(() => true, () => false)) break
    if (gone || k > 600) { console.error(`the dev server ${gone ? 'stopped' : 'did not start within a minute'}`); server.kill(); process.exit(2) }
    await new Promise(r => setTimeout(r, 100))
  }
}
const [width, height] = (process.env.SIZE ?? (process.env.PHONE ? '844x390' : '1600x900')).split('x').map(Number)
const browser = await puppeteer.launch({
  executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', ...(process.env.CHROME_ARGS ?? '').split(' ').filter(Boolean), '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--hide-scrollbars', '--mute-audio', '--autoplay-policy=no-user-gesture-required'],
})
// Records one frame's indirect draws, then reads how many instances the GPU gave each.
async function census() {
  const P = GPURenderPassEncoder.prototype, draw = P.drawIndexedIndirect, plain = P.drawIndexed, pipe = P.setPipeline, list = [], direct = {}
  let label = '', on = false
  P.setPipeline = function (p) { label = p.label; return pipe.call(this, p) }
  P.drawIndexedIndirect = function (b, at) { if (on) list.push([label, b, at]); return draw.call(this, b, at) }
  P.drawIndexed = function (n, ...more) { if (on) { const d = direct[label] ??= [0, 0]; d[0] += n / 3 * (more[0] ?? 1); d[1]++ } return plain.call(this, n, ...more) }
  // Exactly one frame: all it draws goes in one submit.
  const gpu = winter.gpu, submit = gpu.submit
  await new Promise(done => { gpu.submit = function (w) { on = true; submit.call(this, w); on = false; gpu.submit = submit; done() } })
  P.setPipeline = pipe; P.drawIndexedIndirect = draw; P.drawIndexed = plain
  const device = winter.gpu.device, read = device.createBuffer({ size: list.length * 20 + 4, usage: 9 }), encoder = device.createCommandEncoder()
  list.forEach(([, b, at], k) => encoder.copyBufferToBuffer(b, at, read, k * 20, 20))
  device.queue.submit([encoder.finish()]); await read.mapAsync(1)
  const words = new Uint32Array(read.getMappedRange()), sums = {}
  if (location.search.includes('levels')) list.forEach((r, k) => { r[0] += ' of ' + words[k * 5] / 3 })
  list.forEach(([l], k) => { const s = sums[l] ??= [0, 0, 0]; s[0] += words[k * 5] / 3 * words[k * 5 + 1]; s[1] += words[k * 5 + 1]; s[2]++ })
  const rows = Object.entries(sums).filter(r => r[1][0]).sort((a, b) => b[1][0] - a[1][0])
  return `  indirect: ${Math.round(rows.reduce((n, r) => n + r[1][0], 0) / 1000)}k triangles\n` + rows.map(([l, [t, n, d]]) => `    ${l}: ${Math.round(t / 1000)}k triangles, ${n} instances, ${d} draws`).join('\n')
    + `\n  the city's own: ${Math.round(Object.values(direct).reduce((n, d) => n + d[0], 0) / 1000)}k triangles\n` + Object.entries(direct).sort((a, b) => b[1][0] - a[1][0]).map(([l, [t, d]]) => `    ${l}: ${Math.round(t / 1000)}k triangles, ${d} draws`).join('\n')
}
let bad = 0
for (const shot of shots) {
  const at = shot.indexOf('='), name = shot.slice(0, at), query = shot.slice(at + 1)
  const page = await browser.newPage()
  await page.setViewport({ width, height, deviceScaleFactor: process.env.PHONE ? 3 : 1, isMobile: !!process.env.PHONE, hasTouch: !!process.env.PHONE, isLandscape: width > height })
  const lines = []
  page.on('console', m => lines.push(m.text())); page.on('pageerror', e => lines.push(String(e.stack ?? e)))
  const start = Date.now()
  await page.goto(`${url}?${query}${process.env.PERF ? '&perf' : ''}${process.env.PHONE ? '&quality=phone' : ''}`)
  let ready = true
  await page.waitForFunction(() => window.winter?.errors.length > 3 || window.winter?.settled(), { timeout: 60000, polling: 200 }).catch(() => { ready = false })
  const loaded = Date.now() - start
  // It asks for more tiles as the first arrive: wait until it stays settled.
  for (let k = 0, calm = 0; ready && k < 150 && calm < 5; k++) { calm = await page.evaluate(() => window.winter.settled()) ? calm + 1 : 0; await new Promise(r => setTimeout(r, 100)) }
  if (process.env.DO) await page.evaluate(process.env.DO)
  await page.evaluate(n => new Promise(done => { let k = 0; const f = () => ++k > n ? done() : requestAnimationFrame(f); f() }), Number(process.env.FRAMES ?? 90)).catch(() => {})
  if (process.env.CENSUS) console.log(await page.evaluate(census))
  const path = resolve(out, `${name}.png`)
  await page.screenshot({ path })
  const report = await page.evaluate(() => window.winter ? { errors: window.winter.errors, ...window.winter.report() } : null).catch(() => null)
  console.log(`${path}  loaded in ${(loaded / 1000).toFixed(1)} s${ready ? '' : ' (NOT SETTLED)'}`)
  if (report) { const { errors, ...rest } = report; console.log('  ' + JSON.stringify(rest)); if (errors.length) { bad++; console.log(errors.slice(0, 6).join('\n---\n')) } }
  else { bad++; console.log(lines.slice(0, 12).join('\n')) }
  await page.close()
}
await browser.close(); server?.kill()
process.exit(bad ? 1 : 0)
