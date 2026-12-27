#!/usr/bin/env node
// Pictures of the holiday show at any moment of its music, from any of its views, without buying a ticket:
//   node tools/show.mjs OUTDIR part.beat@view ...      e.g. snow.12@0 finale.60@4 (needs WINTER_CITY in a git worktree)
// Parts: overture snow change avenue change2 finale bows out (blood/show_steps.blood's table). Views: 0 the seat, 1 the balcony, 2 the
// wings, 3 the cameras that follow, 4 and 5 close by, 6 the front, 7 the house from the stage, 8 from the back, 9 from above.
// Env: SIZE=1400x800, URL (a dev server that's running), TIER=high (phone, medium, high, ultra), PERF=1 (frame time and passes, per picture).
import puppeteer from 'puppeteer-core'
import { mkdirSync } from 'node:fs'
import { resolve } from 'node:path'
const [out, ...shots] = process.argv.slice(2)
if (!shots.length || !process.env.URL) { console.error('usage: URL=http://localhost:.../ show.mjs OUTDIR part.beat@view ...'); process.exit(2) }
mkdirSync(out, { recursive: true })
const PARTS = [['overture', 120, 20], ['snow', 108, 64], ['change', 126, 16], ['avenue', 132, 64], ['change2', 138, 16], ['finale', 144, 128], ['bows', 120, 32], ['out', 120, 16]]
const seconds = (part, beat) => { let t = 0; for (const [name, bpm, beats] of PARTS) { if (name === part) return t + beat * 60 / bpm; t += beats * 60 / bpm } throw new Error(part) }
const [width, height] = (process.env.SIZE ?? '1400x800').split('x').map(Number)
const browser = await puppeteer.launch({ executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--hide-scrollbars', '--mute-audio'] })
const page = await browser.newPage()
await page.setViewport({ width, height })
await page.goto(`${process.env.URL}?at=476,16,-329,100,0&walk&time=16.5&quality=${process.env.TIER ?? 'high'}${process.env.PERF ? '&perf' : ''}`)
await page.waitForFunction(() => window.winter?.errors.length || window.winter?.settled(), { timeout: 60000 })
const frames = n => page.evaluate(n => new Promise(done => { let k = 0; const f = () => ++k > n ? done() : requestAnimationFrame(f); f() }), n)
const cue = (t, view) => page.evaluate((t, v) => winter.input(8, 20, t, v), t, view)
let first = true
for (const shot of shots) {
  const [, part, beat, view] = shot.match(/^(\w+?)\.([\d.]+)@(\d+)$/)
  await cue(seconds(part, Number(beat)), Number(view) + 100)
  if (first) { await frames(60); await cue(seconds(part, Number(beat)), Number(view) + 100); await page.waitForFunction(() => winter.settled(), { timeout: 30000 }); await frames(120) }
  first = false
  // (Longer than the camera takes to get there.)
  await frames(Number(process.env.FRAMES ?? 115))
  if ((await page.evaluate(() => winter.page().mode)) !== 'seat') { console.error(`${shot}: not in the hall`); process.exitCode = 1; await browser.close(); process.exit(1) }
  const path = resolve(out, `${part}_${beat}_${view}.png`)
  await page.screenshot({ path })
  if (process.env.PERF) { const r = await page.evaluate(() => winter.report()); console.log(shot, 'cpu', r.cpu, 'gpu', Object.values(r.passes).reduce((a, b) => a + b, 0).toFixed(2), JSON.stringify(r.passes), 'triangles', r.triangles) }
}
const errors = await page.evaluate(() => winter.errors)
console.log(errors.length ? errors.slice(0, 5).join('\n---\n') : `${shots.length} pictures in ${out}`)
await browser.close()
process.exit(errors.length ? 1 : 0)
