#!/usr/bin/env node
// How long the GPU takes for a whole frame, fairly: builds take turns every few frames on the same view, so that
// whatever else the machine is doing falls on all of them alike. Medians of single frames, and of each turn's ratio to the first build.
//   node tools/perf.mjs [name=url ...]     (nothing: this checkout, on its own dev server)
// e.g. two checkouts' dev servers:  node tools/perf.mjs before=http://localhost:5301/ after=http://localhost:5302/
// What a part costs: name=url#regex leaves out the pipelines whose label matches ('#shadow$', '#occlusion').
// Options (env): TURNS=12, FRAMES=12 (measured each turn), SIZE=1920x1080, PHONE=1, ONLY=mall,fifth, EXTRA='&scale=1', PASSES=1,
// VSYNC=1 (frames at the screen's pace: the GPU then idles between them and lowers its clock, so times jump about by half)
import puppeteer from 'puppeteer-core'
import { spawn } from 'node:child_process'
import { createServer } from 'node:net'
import { join } from 'node:path'
const VIEWS = {
  mall: 'at=1036,20,-1322,-22,3&walk&time=13.5&weather=clear',
  bryant: 'at=140,24.5,505,-30,-8&time=13.5&weather=clear',
  fifth: 'at=-127,14.2,1445,3.8,4&time=13.5&weather=clear',
  times: 'at=13,16.1,-67,159.5,10&time=19&weather=clear',
}
// VIEWS='tree=at=...&time=16.8 other=...' for views of your own; '&input=8,21,1.1,1' gives the page such inputs once it's there (the subway; 8,8,1,0: at home).
if (process.env.VIEWS) { for (const k in VIEWS) delete VIEWS[k]; for (const s of process.env.VIEWS.split(' ')) VIEWS[s.slice(0, s.indexOf('='))] = s.slice(s.indexOf('=') + 1) }
let builds = process.argv.slice(2).map(s => [s.slice(0, s.indexOf('=')), s.slice(s.indexOf('=') + 1)]), server
if (!builds.length) {
  const port = await new Promise(done => { const s = createServer().listen(0, () => { const { port } = s.address(); s.close(() => done(port)) }) })
  server = spawn(join(import.meta.dirname, '../node_modules/.bin/vite'), ['--port', String(port), '--strictPort'], { cwd: join(import.meta.dirname, '..'), stdio: 'ignore' })
  builds = [['here', `http://localhost:${port}/`]]
  for (let k = 0; k < 600 && !await fetch(builds[0][1]).then(() => true, () => false); k++) await new Promise(r => setTimeout(r, 100))
}
const { TURNS = 12, FRAMES = 12, PHONE, ONLY, EXTRA = '', PASSES } = process.env
const [width, height] = (process.env.SIZE ?? (PHONE ? '844x390' : '1920x1080')).split('x').map(Number)
const views = Object.entries(VIEWS).filter(([k]) => !ONLY || ONLY.split(',').includes(k))
const browser = await puppeteer.launch({ executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--hide-scrollbars', '--mute-audio', '--disable-background-timer-throttling', ...(process.env.VSYNC ? [] : ['--disable-frame-rate-limit', '--disable-gpu-vsync'])] })
const median = a => a.length ? [...a].sort((x, y) => x - y)[a.length >> 1] : NaN
// A page that stands still (asks for no frames) until told to go, so that the builds' pages can take turns.
const gate = () => {
  const ask = window.requestAnimationFrame.bind(window), held = []
  let shut = false
  window.requestAnimationFrame = f => shut ? held.push(f) : ask(f)
  window.stand = on => { shut = on; if (!on) for (const f of held.splice(0)) ask(f) }
  window.measure = async n => {
    const g = window.winter.gpu, rows = []; let row, frames = 0
    // One frame, and the GPU done with it before the next: frames that queue up measure each other.
    const step = async () => { stand(false); shut = true; await new Promise(done => ask(done)); await g.device.queue.onSubmittedWorkDone() }
    for (let k = 0; k < 6; k++) await step()
    // `times` is smoothed; put one in its place that remembers every measured frame.
    g.times = { get: () => undefined, set: (k, v) => { if (k === 'frame') rows.push(row = {}); if (row) row[k] = v }, [Symbol.iterator]: () => [][Symbol.iterator]() }
    while (rows.length < n && frames++ < n * 40) await step()
    return rows
  }
}
for (const [view, query] of views) {
  const pages = []
  for (const [, address] of builds) {
    const [url, without] = address.split('#')
    const page = await browser.newPage()
    await page.evaluateOnNewDocument(gate)
    await page.setViewport({ width, height, deviceScaleFactor: PHONE ? 3 : 1, isMobile: !!PHONE, hasTouch: !!PHONE, isLandscape: true })
    await page.goto(`${url}?${query}&still&perf&quality=${PHONE ? 'phone' : 'high'}${EXTRA}`)
    for (let calm = 0, k = 0; calm < 6 && k < 600; k++) { calm = await page.evaluate(() => window.winter?.settled()) ? calm + 1 : 0; await new Promise(r => setTimeout(r, 100)) }
    // (cue=a,b in a view's address: one of the rehearsal's places, as an observation deck; decks.blood.)
    const cue = /cue=(\d+),(\d+)/.exec(query)
    if (cue) { await page.evaluate((a, b) => winter.input(8, 20, a, b), +cue[1], +cue[2]); await new Promise(r => setTimeout(r, 4000)) }
    for (const [, input] of query.matchAll(/&input=([-\d.,]+)/g)) { await page.evaluate(a => winter.input(...a), input.split(',').map(Number)); await new Promise(r => setTimeout(r, 2500)) }
    if (without) await page.evaluate(w => { for (const p of winter.gpu.pipelines) if (p.render && new RegExp(w).test(p.render.label)) p.render = undefined }, without)
    await page.evaluate(async () => { for (let k = 0; k < 60; k++) await new Promise(requestAnimationFrame); stand(true) })
    const errors = await page.evaluate(() => winter.errors)
    if (errors.length) console.error(url, view, errors.slice(0, 3).join('\n'))
    pages.push(page)
  }
  const runs = builds.map(() => []), passes = builds.map(() => ({}))
  for (let turn = 0; turn < TURNS; turn++) for (let j = 0; j < pages.length; j++) {
    const k = turn % 2 ? pages.length - 1 - j : j
    await pages[k].bringToFront()
    const rows = await pages[k].evaluate(n => measure(n), Number(FRAMES))
    runs[k].push(median(rows.map(r => r.frame)))
    for (const p of ['prepare', 'shadow', 'surfaces', 'occlusion', 'light', 'glass', 'steady', 'bloom']) (passes[k][p] ??= []).push(median(rows.map(r => r[p] ?? 0)))
  }
  builds.forEach(([name], k) => {
    const sorted = [...runs[k]].sort((a, b) => a - b)
    const against = k ? `  ${median(runs[k].map((x, t) => x / runs[0][t])).toFixed(3)} x ${builds[0][0]}` : ''
    console.log(`${view.padEnd(8)}${name.padEnd(9)}frame ${median(sorted).toFixed(2)} ms  (${TURNS} turns: ${sorted[0].toFixed(2)} to ${sorted.at(-1).toFixed(2)})${against}`
      + (PASSES ? '\n        ' + Object.entries(passes[k]).map(([p, v]) => `${p} ${median(v).toFixed(2)}`).join(', ') : ''))
  })
  for (const page of pages) await page.close()
}
await browser.close(); server?.kill()
