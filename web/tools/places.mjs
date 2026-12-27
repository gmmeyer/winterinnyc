#!/usr/bin/env node
// Goes everywhere the page's list goes, by its buttons, and takes a picture of what one sees there: is it the thing itself?
//   URL=http://localhost:5180/ node tools/places.mjs OUTDIR [part of a name ...]
import puppeteer from 'puppeteer-core'
import { mkdirSync } from 'node:fs'
const [out, ...only] = process.argv.slice(2)
mkdirSync(out, { recursive: true })
const browser = await puppeteer.launch({
  executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--hide-scrollbars', '--mute-audio'],
})
const page = await browser.newPage()
await page.setViewport({ width: 1200, height: 675 })
await page.goto(`${process.env.URL}?walk&time=13&weather=light`)
await page.waitForFunction(() => window.winter?.settled(), { timeout: 60000 })
const names = await page.$$eval('#places button', all => all.map(b => b.textContent))
for (const [k, name] of names.entries()) {
  if (only.length && !only.some(o => name.toLowerCase().includes(o.toLowerCase()))) continue
  await page.evaluate(k => document.querySelectorAll('#places button')[k].click(), k)
  await new Promise(r => setTimeout(r, 3500))
  await page.waitForFunction(() => window.winter.settled(), { timeout: 60000 })
  await new Promise(r => setTimeout(r, 600))
  await page.screenshot({ path: `${out}/${String(k).padStart(2, '0')}.png` })
  console.log(k, name)
}
console.log('errors', JSON.stringify(await page.evaluate(() => winter.errors)))
await browser.close()
