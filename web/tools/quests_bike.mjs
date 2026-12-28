// A bike of one's own: none about, and the key says where one is; unlocked at the docks; ridden, left, found again; another one
// unlocked and the first one gone; still there after going somewhere else, a reload and a change of quality; and put back.
//   bike-keys, bike-touch
const sleep = ms => new Promise(r => setTimeout(r, ms))
/// Rows of docks (docks.json): x, z and the way the bikes' tails point.
const HOME = [594.46, -2754.92, -2.0779], BROADWAY = [1335.18, -2999.43, -2.076]
const by = ([x, z, yaw], ahead, along = 0) => [x + Math.sin(yaw) * ahead + Math.cos(yaw) * along, z + Math.cos(yaw) * ahead - Math.sin(yaw) * along]

export async function bikes(me, name, check) {
  const { page, touch } = me
  const place = ([x, z], yaw) => `&walk&at=${x.toFixed(2)},0,${z.toFixed(2)},${(yaw * 180 / Math.PI).toFixed(1)},-12`
  const key = () => touch ? page.tap('#b-bike') : page.keyboard.press('KeyE')
  const own = () => page.evaluate(() => { const { engine: e, game } = winter, p = e.blood_alloc(16, 16) >>> 0; try { if (!e.game_bike(game, p, 4)) return null; const f = new Float32Array(e.memory.buffer, p, 4); return { x: f[0], z: f[1], yaw: f[2], ridden: f[3] === 1 } } finally { e.blood_free(p, 16) } })
  const hint = () => page.$eval(touch ? '#b-bike' : '#hint-bike', b => b.textContent)
  const far = (a, b) => Math.hypot(a.x - b.x, a.z - b.z)
  const riding = async what => { await me.until(what, async () => (await me.mode()) === 'bike'); await sleep(400) }
  const go = async ([x, z], yaw) => { await page.evaluate((x, z, yaw) => { winter.input(8, 3, x, z); winter.input(8, 4, yaw, -12) }, x, z, yaw * 180 / Math.PI); await sleep(1200); await page.waitForFunction(() => winter.settled(), { timeout: 60000 }); await sleep(600) }
  const ride = async ms => { await page.evaluate(() => winter.input(1, 87)); await sleep(ms); await page.evaluate(() => winter.input(2, 87)); await page.evaluate(() => winter.input(1, 83)); await sleep(1300); await page.evaluate(() => winter.input(2, 83)); await sleep(600) }

  // On W 78th Street, by home: none here.
  await me.load(place([653.05, -2675.93], -0.51)); await sleep(500)
  check(!(await own()) && /^find a bike$/i.test(await hint()), `${name}: no bike, and the hint says "${await hint()}"`)
  if (!touch) { await page.keyboard.press('KeyB'); await sleep(300) } else { await key(); await sleep(300) }
  let q = await me.until('it says where', q => q.aside); check(/^The nearest bikes: \d+ m .*, toward /.test(q.aside), `${name}: "${q.aside}"`); await me.picture('01_where')
  check(!(await own()) && (await me.mode()) === 'walk', `${name}: and none comes`)
  await sleep(5200); check(!(await me.quest()).aside, `${name}: the words go again`)

  // At the docks.
  await me.load(place(by(HOME, 2.9, 0.4), HOME[2])); await sleep(500)
  q = await me.offered('Unlock a bike'); check(/^unlock/i.test(await hint()), `${name}: "${q.prompt}", and the hint says "${await hint()}"`); await me.picture('02_docks')
  const before = Date.now(), pressed = me.act()
  if (process.env.FILM) { await pressed; for (let k = 0; k < 8; k++) { await me.picture(`03_unlock_${k}`); await sleep(20) } }
  await pressed; await riding('unlocked, and on it'); const took = (Date.now() - before) / 1000
  if (!process.env.FILM) check(took < 3.2, `${name}: in ${took.toFixed(1)} s, all told`)
  await me.picture('04_on_it'); check(/^get off$/i.test(await hint()), `${name}: "${await hint()}"`)
  const at0 = await own(); await ride(2500); const left = await own(); check(far(at0, left) > 3, `${name}: rides off (${far(at0, left).toFixed(1)} m)`)
  await key(); await me.until('off it', async () => (await me.mode()) === 'walk'); await sleep(500)
  check(!(await own()).ridden && /^get on$/i.test(await hint()), `${name}: off it, it stands there: "${await hint()}"`); await me.picture('05_left')

  // Away from it, and back.
  const p = await me.at(); let away = 0
  for (const turn of [0, Math.PI / 2, Math.PI, -Math.PI / 2]) { if (away > 8) break; await me.turn(p.yaw + turn); await page.evaluate(() => winter.input(1, 87)); await sleep(6500); await page.evaluate(() => winter.input(2, 87)); away = far(await me.at(), await own()) }
  await key(); q = await me.until('it says where one left it', q => /^(Your bike is where you left it|The nearest bikes): \d+ m/.test(q.aside) || q.prompt === 'Unlock a bike'); check(away > 8 && far(left, await own()) < 1.5, `${name}: ${away.toFixed(0)} m from it: "${q.aside}"`)
  await go([left.x + 1, left.z + 1], 0); check(/^get on$/i.test(await hint()), `${name}: back at it: "${await hint()}"`)
  await key(); await riding('on it again'); check(far(left, await own()) < 1.5, `${name}: the same one`)
  await key(); await sleep(900)

  // Somewhere else: it stays; a reload: still there. Another one: that's one's own now.
  await go([13, -67], 2.8); check(far(left, await own()) < 2.5, `${name}: gone to Times Square, it stays where it was`)
  await me.load(place(by(BROADWAY, 2.9, 0.4), BROADWAY[2])); await sleep(500); check(await own() && far(left, await own()) < 2.5, `${name}: and after a reload`)
  await me.offered('Unlock a bike'); await me.act(); await riding('on another'); const other = await own(); check(far(other, left) > 500, `${name}: another one, and the first is let go of`)

  // Riding, one arrives on it, and comes back to it from a change of quality.
  await go([653.05, -2675.93], -0.51); check((await me.mode()) === 'bike', `${name}: riding, one arrives riding`)
  await page.evaluate(() => sessionStorage.setItem('winter.place', JSON.stringify({ x: 653.05, z: -2675.93, yaw: -29, hour: 15, weather: 1, riding: true })))
  await page.reload(); await page.waitForSelector('#walk:not([hidden])', { timeout: 60000 }); await (touch ? page.tap('#walk') : page.click('#walk')); await sleep(900)
  check((await me.mode()) === 'bike', `${name}: and still after the quality changed`)

  // And back in a dock, if one likes.
  await go(by(HOME, 2.7, 0.4), HOME[2]); await key(); await sleep(900)
  q = await me.until('may be put back', q => q.use === 'Put it back'); await me.picture('06_back'); await (touch ? page.tap('#use') : page.keyboard.press('KeyQ')); await sleep(500)
  check(!(await own()), `${name}: put back`); await me.picture('07_docked')
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}
