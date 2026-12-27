#!/usr/bin/env node
// The picture on the site's cards in chats and feeds: 1200 x 630 of the game with its sign, under 300 KB (WhatsApp drops bigger).
//   URL=http://localhost:5180/ node tools/card.mjs OUT.jpg "at=x,y,z,yaw,pitch&time=13&weather=light&still"
import puppeteer from 'puppeteer-core'
import { statSync } from 'node:fs'
const [out, query] = process.argv.slice(2)
const browser = await puppeteer.launch({
  executablePath: process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true,
  args: ['--enable-unsafe-webgpu', '--enable-gpu', '--use-angle=metal', '--ignore-gpu-blocklist', '--hide-scrollbars', '--mute-audio'],
})
const page = await browser.newPage()
await page.setViewport({ width: 1200, height: 630 })
await page.goto(`${process.env.URL}?quality=ultra&${query}`)
await page.waitForFunction(() => window.winter?.settled?.() || window.winter?.errors?.length, { timeout: 60000 })
await new Promise(r => setTimeout(r, 4000))
await page.addStyleTag({ content: `
  body > :not(canvas):not(#card){display:none!important}
  #card{position:fixed;left:56px;bottom:52px;z-index:99;display:grid;justify-items:start;gap:14px;filter:drop-shadow(0 10px 22px rgb(10 20 30 / .45))}
  #card .blade{font-size:74px;padding:.12em .42em .18em}
  #card p{margin:0;font:600 30px/1.2 var(--signface);background:var(--snow);color:var(--ink);padding:.3em .7em .35em;border-radius:3px}` })
await page.evaluate(() => {
  const card = document.createElement('div'); card.id = 'card'
  card.innerHTML = '<span class="blade">Winter in Manhattan</span><p>Walk, skate and bike the city, in your browser</p>'
  document.body.append(card)
})
for (let quality = 90; ; quality -= 5) {
  await page.screenshot({ path: out, type: 'jpeg', quality })
  if (statSync(out).size < 300e3 || quality < 50) { console.log(`${out}: ${Math.round(statSync(out).size / 1e3)} KB at quality ${quality}`); break }
}
await browser.close()
