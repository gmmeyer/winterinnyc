// The album for quests.mjs. album-keys: a save from before there was one gives its stamps in one quiet line; the tree, a dozen steps in the
// snow and a look back at them earn more; J opens the book. album-touch: the same book by thumbs, from the settings. album-old: a save
// nobody could read, and one from a later version with more stamps than there are now.
const sleep = ms => new Promise(r => setTimeout(r, ms))
const TREE = 19, PRINTS = 27

export async function album(me, name, check) {
  const { page } = me
  const state = () => page.evaluate(() => winter.album())
  const has = async k => (await state()).days[k] > 0
  const seed = kept => page.evaluate(k => localStorage.setItem('winter.quests', k), kept)
  const kept = () => page.evaluate(() => localStorage.getItem('winter.quests') ?? '')
  const until = async (what, test, ms = 8000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(80)) if (await test()) { check(true, `${name}: ${what}`); return true } check(false, `${name}: ${what}`); await me.picture('failed'); return false }
  const put = async (x, z, yaw) => { await page.evaluate((x, z, y) => { winter.input(8, 3, x, z); winter.input(8, 4, y, 0) }, x, z, yaw); await sleep(500); await page.waitForFunction(() => winter.settled(), { timeout: 60000, polling: 200 }); await sleep(300) }
  const tip = to => page.evaluate(to => { const { engine: e, game } = winter, p = e.blood_alloc(256, 16) >>> 0; e.game_facts(game, p, 64); const now = new Float32Array(e.memory.buffer, p, 5)[4]; e.blood_free(p, 256); winter.input(3, 0, 0, -(to - now) / .0022) }, to)
  const J = () => page.evaluate(() => (document.querySelector('#album[open]') ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyJ', bubbles: true })))
  await me.load()

  if (name.endsWith('old')) {
    for (const [what, save] of [['nonsense', 'album:x,,9;strolls:-1;{{{'], ['another version', 'album:9,1,2,3;market:0'], ['a cut-off one', 'album:1,20000;str']]) {
      await seed(save); await me.load(); await sleep(1500)
      const a = await state(); check(a.of === 47 && a.days.every(d => d === 0 || d === 20000), `${name}: ${what} is taken calmly (${a.got} stamps)`)
    }
    // Sixty stamps in some later winter: they're all still there after this one has written.
    await seed(`album:1,${Array.from({ length: 60 }, (_, k) => k === 5 || k === 59 ? 20000 + k : 0).join(',')}`); await me.load(); await sleep(1200)
    await put(575, -68, 0); await me.turn(Math.atan2(575 - 579.5, -68 + 81.4)); await tip(.7)
    await until('the tree earns its stamp', () => has(TREE))
    const now = (await kept()).match(/album:([\d,]+)/)[1].split(',').map(Number); check(now.length === 61 && now[6] === 20005 && now[60] === 20059 && now[TREE + 1] > 20000, `${name}: and stamps from a later version are kept (${now.length - 1} of them)`)
  } else {
    // Played before there was an album.
    await seed('market:1,3,77,15,1,1,400,0;skating:1,5,2,2;mitten:1,2,1'); await me.load()
    // (Said once one has taken a few steps, not over the first look at the city.)
    const p = await me.at(); await me.walk(p.x - Math.sin(p.yaw) * 3, p.z - Math.cos(p.yaw) * 3, 1)
    await until('what was done before is in it, in one line', async () => { const a = await state(); return a.got === 3 && a.line.includes('three stamps') })
    await me.picture('01_line')
    await sleep(7500); check((await state()).line === '', `${name}: and the line goes away by itself`)
    await put(575, -68, 0); await me.turn(Math.atan2(575 - 579.5, -68 + 81.4)); await tip(.7)
    await until('the tree earns its stamp', () => has(TREE)); await sleep(700); await me.picture('02_new')
    check((await state()).line.includes('New in your album: Under') && (await me.mode()) === 'walk', `${name}: "${(await state()).line.split('¢').pop()}", and nothing stops`)
    if (!me.touch) {
      await put(1036, -1322, -22); await tip(-.05); for (const k of [1, 2, 3]) await me.walk(1036 + 1.6 * k, -1322 - 3.3 * k, .4)
      const p = await me.at(); await me.turn(p.yaw + Math.PI); await tip(-.45); await until('a look back at one\'s own steps', () => has(PRINTS))
      await J()
    } else {
      await me.sheet(); await page.evaluate(() => document.querySelector('#open-album').scrollIntoView({ block: 'center' })); await sleep(300); await page.tap('#open-album')
    }
    await until('the book opens', async () => (await state()).open)
    await sleep(500); await me.picture('03_book')
    const seen = await page.evaluate(() => ({ got: document.querySelectorAll('.places .got').length, empty: document.querySelectorAll('.places .empty').length, hints: [...document.querySelectorAll('.places .empty span')].every(s => s.textContent.length > 8) }))
    check(seen.got === (me.touch ? 4 : 5) && seen.got + seen.empty === 47 && seen.hints, `${name}: ${seen.got} stamps, ${seen.empty} frames, each with a hint`)
    await page.evaluate(() => document.querySelector('.places .got button').scrollIntoView({ inline: 'start' })); await sleep(500)
    await (me.touch ? page.tap('.places .got button') : page.click('.places .got button')); await sleep(400)
    check(await page.evaluate(() => !document.querySelector('#close-up').hidden), `${name}: one held up to the light`); await me.picture('04_one')
    await page.evaluate(() => document.querySelector('#close-up button').click()); await sleep(200)
    if (me.touch) await page.tap('#album-close'); else await J()
    await until('and shut', async () => !(await state()).open, 3000)
    const before = (await state()).got; await me.load(); await sleep(1500); const a = await state()
    check(a.got === before && a.line === '', `${name}: ${a.got} stamps after a reload, and nothing announced twice`)
  }
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}
