#!/usr/bin/env node
// Photographs every bike share station (from the street and from close by) and a sample of the bike racks, as labelled sheets of
// twelve, for looking them all over after make_docks.py.
//   REPORT=/tmp/found.json python tools/winter/check_docks.py; node tools/docks.mjs OUTDIR docks.json found.json
// docks.json is what make_docks.py wrote, found.json what check_docks.py found in the packed city (its racks, spread over the
// island). Options (env): JOBS=4 pages at once, ONLY=12,50 (these stations, no racks), RACKS=240, CHROME=path, WINTER_CITY,
// URL= a server that's already running. The single pictures stay in OUTDIR/pictures, by their camera: run again, it takes only new ones
// (delete them when what they show has changed).
import puppeteer from 'puppeteer-core'
import { spawn } from 'node:child_process'
import { createServer } from 'node:net'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
const [out, stationsFile, foundFile] = process.argv.slice(2)
if (!foundFile) { console.error('usage: docks.mjs OUTDIR docks.json found.json'); process.exit(2) }
mkdirSync(join(out, 'pictures'), { recursive: true })
const file = job => join(out, 'pictures', `${job.at}.jpg`)
const W = 640, H = 400, SHEET = 12, COLUMNS = 3
const { stations } = JSON.parse(readFileSync(stationsFile)), { racks } = JSON.parse(readFileSync(foundFile))
const only = process.env.ONLY?.split(',').map(Number)

/** A camera looking at `to` from `ahead` m before it, `side` m to its right and `up` m over its ground. */
function look(r, along, ahead, side, up, at) {
  const f = [Math.sin(r.yaw), Math.cos(r.yaw)], q = [f[1], -f[0]]
  const tx = r.x + q[0] * along, tz = r.z + q[1] * along, x = tx + f[0] * ahead + q[0] * side, z = tz + f[1] * ahead + q[1] * side
  const yaw = Math.atan2(x - tx, z - tz) * 180 / Math.PI, pitch = Math.atan2(at - up, Math.hypot(ahead, side)) * 180 / Math.PI
  return [x, r.y + up, z, yaw, pitch].map(v => v.toFixed(2)).join(',')
}
const jobs = []
for (const s of stations) {
  if (only && !only.includes(s.id)) continue
  s.rows.forEach((r, k) => {
    const long = r.sections * 3.2, name = `${s.id}${s.rows.length > 1 ? 'ab'[k] : ''}`, where = `${r.x.toFixed(0)}, ${r.z.toFixed(0)} ${r.mode}`
    // From the street, whichever side of the row that is; the camera never stands behind a building.
    const out = r.mode === 'street' ? 1 : -1
    jobs.push({ set: 'far', label: `${name}  ${where}  far`, at: look(r, 0, out * 11, Math.min(long * 0.35, 6), 4.4, 0.4) })
    jobs.push({ set: 'near', label: `${name}  ${where}  near`, at: look(r, long / 2 - 1.5, out * 3.6, -2.2, 1.6, 0.6) })
  })
}
if (!only) {
  // Spread over the island: one from each of as many like groups, by place.
  const sorted = racks.map((r, k) => ({ ...r, k })).sort((a, b) => Math.floor(a.z / 400) - Math.floor(b.z / 400) || a.x - b.x), many = Number(process.env.RACKS ?? 240)
  for (let k = 0; k < many; k++) {
    const r = sorted[Math.floor((k + 0.5) * sorted.length / many)]
    jobs.push({ set: 'racks', label: `rack ${r.k}  ${r.x.toFixed(0)}, ${r.z.toFixed(0)}  ${r.variant ? 'U' : 'hoop'}`, at: look(r, 0, -2.6, 1.2, 1.6, 0.4) })
  }
}
let url = process.env.URL, server
if (!url) {
  const port = await new Promise(done => { const s = createServer().listen(0, () => { const { port } = s.address(); s.close(() => done(port)) }) })
  server = spawn(join(import.meta.dirname, '../node_modules/.bin/vite'), ['--port', String(port), '--strictPort'], { cwd: join(import.meta.dirname, '..'), stdio: ['ignore', 'ignore', 'inherit'] })
  process.on('exit', () => server.kill()); for (const s of ['SIGINT', 'SIGTERM']) process.on(s, () => process.exit(1))
  url = `http://localhost:${port}/`
  for (let k = 0; !await fetch(url).then(() => true, () => false); k++) { if (k > 600) throw new Error('the dev server did not start'); await new Promise(r => setTimeout(r, 100)) }
}
// A browser each: pages of one browser wait for each other's frames.
const open = () => puppeteer.launch({
  executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--hide-scrollbars', '--mute-audio', '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows'],
})
let next = 0, bad = 0, done = 0
const start = Date.now()
async function work() {
  const browser = await open()
  for (;;) {
    const job = jobs[next++]
    if (!job) return void await browser.close()
    if (existsSync(file(job))) { job.picture = readFileSync(file(job), 'base64'); done++; continue }
    for (let turn = 0; turn < 2 && !job.picture; turn++) {
      const page = await browser.newPage()
      try {
        await page.setViewport({ width: W, height: H, deviceScaleFactor: 1 })
        await page.goto(`${url}?at=${job.at}&time=13&weather=clear&still`)
        await page.waitForFunction(() => window.winter?.settled(), { timeout: 40000, polling: 100 })
        for (let calm = 0, k = 0; calm < 3 && k < 100; k++) { calm = await page.evaluate(() => window.winter.settled()) ? calm + 1 : 0; await new Promise(r => setTimeout(r, 60)) }
        await page.addStyleTag({ content: '#cover { display: none !important }' })
        await page.evaluate(() => new Promise(done => { let k = 0; const f = () => ++k > 12 ? done() : requestAnimationFrame(f); f() }))
        if (await page.evaluate(() => window.winter.errors.length)) throw new Error('the game reports errors')
        job.picture = await page.screenshot({ type: 'jpeg', quality: 88, encoding: 'base64' })
        writeFileSync(file(job), job.picture, 'base64')
      } catch (e) { if (turn) { bad++; console.log(`${job.label}: ${e.message}`) } }
      await page.close()
    }
    if (++done % 200 === 0) console.log(`${done} of ${jobs.length}, ${((Date.now() - start) / 1000).toFixed(0)} s`)
  }
}
await Promise.all(Array.from({ length: Number(process.env.JOBS ?? 4) }, work))
// The sheets, laid out by the browser too.
const index = []
const browser = await open(), page = await browser.newPage()
for (const set of ['far', 'near', 'racks']) {
  const all = jobs.filter(j => j.set === set)
  for (let k = 0; k < all.length; k += SHEET) {
    const some = all.slice(k, k + SHEET), name = `${set}_${String(k / SHEET + 1).padStart(3, '0')}.jpg`
    await page.setViewport({ width: W * COLUMNS, height: H * Math.ceil(some.length / COLUMNS), deviceScaleFactor: 1 })
    await page.setContent(`<body style="margin:0;display:grid;grid-template-columns:repeat(${COLUMNS},${W}px);background:#000;font:600 19px system-ui;color:#fff">${some.map(j =>
      `<div style="position:relative;height:${H}px">${j.picture ? `<img src="data:image/jpeg;base64,${j.picture}">` : ''}<span style="position:absolute;left:0;top:0;padding:3px 8px;background:#000b">${j.label}</span></div>`).join('')}</body>`)
    await page.screenshot({ path: resolve(out, name), type: 'jpeg', quality: 85 })
    for (const j of some) index.push(`${name}\t${j.label.replace(/ {2}/g, '\t')}\t?at=${j.at}&time=13&weather=clear&still`)
  }
}
writeFileSync(resolve(out, 'index.tsv'), 'sheet\tstation or rack\tplace (x, z)\tview\tgame address\n' + index.join('\n') + '\n')
await browser.close(); server?.kill()
console.log(`${jobs.length} pictures (${bad} failed) in ${((Date.now() - start) / 1000).toFixed(0)} s: ${resolve(out)}`)
process.exit(bad ? 1 : 0)
