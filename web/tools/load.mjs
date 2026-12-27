#!/usr/bin/env node
// How long until the opening's button is there: a fresh browser each time, the builds (or addresses) turn about.
//   node tools/load.mjs before=http://localhost:5301/?cover after=http://localhost:5302/?cover
// Env: TURNS=5, MBPS=50 (a visitor's line; else as fast as the disk), PHONE=1, SEEN=1 (someone who has seen the first morning).
import puppeteer from 'puppeteer-core'
const turns = Number(process.env.TURNS ?? 5), phone = !!process.env.PHONE, all = {}
for (let t = 0; t < turns; t++) for (const a of process.argv.slice(2)) {
  const k = a.indexOf('='), name = a.slice(0, k), url = a.slice(k + 1)
  const browser = await puppeteer.launch({
    executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
    args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--mute-audio'],
  })
  const page = await browser.newPage(), cdp = await page.createCDPSession()
  await page.setViewport({ width: phone ? 844 : 1600, height: phone ? 390 : 900, deviceScaleFactor: phone ? 3 : 1, isMobile: phone, hasTouch: phone, isLandscape: true })
  await cdp.send('Network.enable')
  if (process.env.MBPS) await cdp.send('Network.emulateNetworkConditions', { offline: false, latency: 30, downloadThroughput: process.env.MBPS * 125000, uploadThroughput: 1e6 })
  if (process.env.SEEN) await page.evaluateOnNewDocument(() => localStorage.setItem('winter.quests', 'story:1,1'))
  const from = Date.now()
  await page.goto(url, { waitUntil: 'domcontentloaded' })
  await page.waitForSelector('#walk:not([hidden])', { timeout: 180000 })
  ;(all[name] ??= []).push((Date.now() - from) / 1000)
  await browser.close()
}
for (const [name, list] of Object.entries(all)) { list.sort((a, b) => a - b); console.log(`${name}: ${list[list.length >> 1].toFixed(2)} s in the middle (${list.map(s => s.toFixed(2)).join(' ')})`) }
