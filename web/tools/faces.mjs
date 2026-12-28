#!/usr/bin/env node
// Faces side by side: rows of five people before the camera (blood/quests_faces.blood), those with names and passers-by.
//   node tools/faces.mjs OUTDIR [page ...]       0 to 7: people with names; 100 and up: passers-by. Nothing: 0 to 7 and 100
// Options (env): AT=x,y,z,yaw,pitch, TIME=13.5, WEATHER=clear, OFF=1.4 (how far, m), TURN=0 (degrees), TALK=1, FOV=40, SIZE=1500x560,
// PHONE=1, URL (else its own dev server), EXTRA='&scale=1', NAME=day (goes before each file's name), FRAMES=40, SERIES=1 (so many pictures, a quarter second apart)
import puppeteer from 'puppeteer-core'
import { spawn } from 'node:child_process'
import { mkdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
const [out = '/tmp/winter-faces', ...asked] = process.argv.slice(2)
const pages = asked.length ? asked.map(Number) : [0, 1, 2, 3, 4, 5, 6, 7, 100]
const { AT = '118,26.6,560,-30,0', TIME = '13.5', WEATHER = 'clear', OFF = '1.4', TURN = '0', TALK = '0', FOV = '40', EXTRA = '', NAME = '', PHONE, FRAMES = '40', SERIES = '1' } = process.env
mkdirSync(out, { recursive: true })
let url = process.env.URL, server
if (!url) {
  const port = 5400 + process.pid % 500
  server = spawn(join(import.meta.dirname, '../node_modules/.bin/vite'), ['--port', String(port), '--strictPort'], { cwd: join(import.meta.dirname, '..'), stdio: 'ignore' })
  url = `http://localhost:${port}/`
  for (let k = 0; k < 600 && !await fetch(url).then(() => true, () => false); k++) await new Promise(r => setTimeout(r, 100))
}
const [width, height] = (process.env.SIZE ?? '1500x560').split('x').map(Number)
const browser = await puppeteer.launch({ executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--hide-scrollbars', '--mute-audio'] })
const page = await browser.newPage()
await page.setViewport({ width, height, deviceScaleFactor: PHONE ? 2 : 1 })
await page.goto(`${url}?at=${AT}&time=${TIME}&weather=${WEATHER}&still&fov=${FOV}&quality=${PHONE ? 'phone' : 'high'}${EXTRA}`)
await page.waitForFunction(() => window.winter?.errors.length > 3 || window.winter?.settled(), { timeout: 90000, polling: 200 })
const frames = n => page.evaluate(n => new Promise(done => { let k = 0; const f = () => ++k > n ? done() : requestAnimationFrame(f); f() }), n)
await frames(60)
for (const p of pages) {
  await page.evaluate((p, off, turn, talk) => { winter.input(8, 22, p, off); winter.input(8, 23, turn, talk) }, p, +OFF, +TURN, +TALK)
  await frames(+FRAMES)
  for (let k = 0; k < +SERIES; k++) {
    if (k) await new Promise(r => setTimeout(r, 250))
    await page.screenshot({ path: resolve(out, `${NAME}${p}${+SERIES > 1 ? `_${k}` : ''}.png`) })
  }
}
const errors = await page.evaluate(() => winter.errors)
if (errors.length) console.log(errors.slice(0, 4).join('\n---\n'))
console.log(`${pages.length} rows in ${resolve(out)}`)
await browser.close(); server?.kill()
process.exit(errors.length ? 1 : 0)
