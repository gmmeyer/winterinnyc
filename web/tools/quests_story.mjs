// The first morning, for quests.mjs: how the game begins (blood/home_story.blood, docs/QUESTS.md).
//   story-keys    somebody new, by keys: up in the bedroom, through every room, every small thing, the letter, the coat, the stoop, the neighbor; then never again but from the settings
//   story-touch   by thumbs: the letter on a phone, Skip
//   story-home    any visit after that: in the room, up and dressed, and straight out of the door; with progress; with a tree on its way
//   story-leave   skipped while waking and up and about, Esc only opens the settings; reloaded halfway; with an old save; asked for again; taken elsewhere
const local = (X, Z, yaw) => (x, z) => [X + Math.cos(yaw) * x + Math.sin(yaw) * z, Z + Math.cos(yaw) * z - Math.sin(yaw) * x]
const house = local(654.99, -2679.405, -0.5088), HOUSE = -0.5088
const TAP = [1.55, -10.33]
const old = 'market:1,3,77,15,1,1,400,0;skating:1,2,60,1,1,0;home:1,4,0,0,0,0,0,0,0,0,0,38265,40040,0,0,0,0,0,0,0,0,0,0,0,0,0;album:1;someday:4,5'

export async function story(me, name, { check, sleep, url }) {
  const page = me.page
  const store = () => page.evaluate(() => localStorage.getItem('winter.quests') ?? '')
  const ui = () => page.evaluate(() => winter.page())
  const remember = text => page.evaluateOnNewDocument(t => { if (!sessionStorage.getItem('told')) { sessionStorage.setItem('told', '1'); localStorage.setItem('winter.quests', t) } }, text)
  const look = async at => { const p = await me.at(); await me.turn(Math.atan2(p.x - at[0], p.z - at[1])) }
  const up = px => page.evaluate(y => winter.input(3, 0, 0, y), px)
  const said = (what, test) => me.until(what, q => test.test(q.say))
  const upNow = () => page.waitForFunction(() => winter.page().story === 'up', { timeout: 20000 })
  const outNow = async () => {
    await page.waitForFunction(() => ['out', ''].includes(winter.page().story), { timeout: 30000 }); await sleep(700)
    const p = await me.at(), [x, z] = house(0, 0.62)
    check(Math.hypot(p.x - x, p.z - z) < 0.5, `${name}: on the stoop (${Math.hypot(p.x - x, p.z - z).toFixed(2)} m)`)
    check(/story:1/.test(await store()), `${name}: and it's remembered`)
  }
  /** To the first screen, as anybody comes. */
  const come = async (wake = true, query = '') => {
    await page.goto(`${url}?cover${query}`); await page.waitForSelector('#walk:not([hidden])', { timeout: 40000 }).catch(async e => {
      console.log(`     ${name}: ${await page.evaluate(() => JSON.stringify({ ...window.winter?.page(), settled: window.winter?.settled(), loading: window.winter?.gpu.loading, waiting: window.winter?.gpu.waiting, errors: window.winter?.errors, says: document.querySelector('#status').textContent }))} ${me.bad.slice(0, 3).join(' | ')}`)
      await me.picture('stuck'); throw e
    })
    if (wake) await (me.touch ? page.tap('#walk') : page.click('#walk'))
    return page.$eval('#walk', b => b.textContent)
  }
  /** As Esc does: the mouse comes free, and with it the settings. */
  const esc = async () => { await page.evaluate(() => document.exitPointerLock()); await sleep(300); if (!(await ui()).open) await page.keyboard.press('Escape'); await sleep(300) }
  const inRoom = async what => {
    const p = await me.at(), [x, z] = house(1.25, -3.5)
    check(Math.hypot(p.x - x, p.z - z) < 0.6 && (await ui()).story === '', `${name}: ${what}: in the room, up (${Math.hypot(p.x - x, p.z - z).toFixed(2)} m)`)
  }
  /** From the bed through the hall to the letter. */
  const toTable = async () => { await me.walk(...house(-0.36, -6.35), 0.4); await me.walk(...house(0.95, -5.45), 0.3); await look(house(0.6, -4.5)); await up(200) }
  const done = async () => { check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`); await me.context.close() }

  if (name === 'story-leave') {
    check(/wake up/.test(await come()), `${name}: somebody new begins in bed`)
    await sleep(900); await esc()
    check((await ui()).open && (await ui()).story === 'bed', `${name}: Esc opens the settings, and skips nothing`)
    await me.picture('esc'); await page.click('#back'); await sleep(400); await upNow(); await sleep(400); await esc()
    check((await ui()).open && (await ui()).story === 'up', `${name}: up and about too`)
    await page.click('#back'); await sleep(400); await page.keyboard.press('KeyX'); await outNow()
    check(/come in/.test(await come()), `${name}: skipped, it doesn't come again`)
    let p
    await sleep(500); await inRoom('the next visit')
    // From the settings, and then X.
    const before = await store()
    await me.sheet(); await page.click('#again'); await upNow(); await sleep(500); await me.picture('again')
    await page.keyboard.press('KeyX'); await outNow()
    check(await store() === before, `${name}: again from the settings, nothing lost`)
    // Reloaded in the middle: it hasn't been seen, so it begins again.
    await page.evaluate(() => localStorage.clear())
    await come(); await upNow(); await sleep(400)
    check(!/story/.test(await store()), `${name}: halfway, nothing's written down`)
    check(/wake up/.test(await come()), `${name}: reloaded halfway, it begins again`)
    await upNow(); await toTable(); await me.offered('Read the letter'); await me.act()
    await page.waitForFunction(() => winter.page().letter); await sleep(500); await page.keyboard.press('Escape'); await sleep(400)
    check(!(await ui()).letter && (await ui()).story === 'up', `${name}: Esc puts the letter back, and no more than that`)
    // Taken elsewhere from the list.
    await page.evaluate(() => document.querySelector('#menu').click()); await sleep(300)
    await page.evaluate(() => [...document.querySelectorAll('#places button')].find(b => b.textContent === 'Bryant Park').click())
    await page.waitForFunction(() => !winter.page().travelling, { timeout: 20000 }); await sleep(500)
    check((await ui()).story === '' && /story:1/.test(await store()), `${name}: going somewhere by the list ends it`)
    p = await me.at(); check(Math.hypot(p.x - 186, p.z - 492) < 3, `${name}: and one is there`)
    // Somebody who has been here for weeks.
    await page.evaluate(t => localStorage.setItem('winter.quests', t), old)
    check(/wake up/.test(await come()), `${name}: with an old save it's shown once too`)
    await sleep(3400); await me.picture('old_window'); await upNow(); await sleep(1200); await me.picture('old_room')
    await toTable(); await me.offered('Read the letter')
    await page.keyboard.press('KeyV'); await sleep(900); await me.picture('old_third'); await page.keyboard.press('KeyV')
    await look(house(3.12, -1.52)); await sleep(400); await me.picture('old_tree')
    await page.keyboard.press('KeyX'); await outNow()
    const now = await store()
    check(old.split(';').every(e => e.startsWith('album') || now.includes(e)), `${name}: all of it kept (${now})`)
    check(/come in/.test(await come(false)), `${name}: and only once`)
    // What tools and links ask for goes before it.
    await page.evaluate(() => localStorage.clear())
    for (const q of ['&at=634,0,-51,61,7&walk', '&time=17', '&eve']) check(/to walk/.test(await come(false, q)), `${name}: ${q} skips it`)
    await page.evaluate(() => localStorage.setItem('winter.quests', 'story:1,1'))
    check(/wake up/.test(await come(false, '&story')), `${name}: &story shows it`)
    return done()
  }

  if (name === 'story-home') {
    await remember('story:1,1')
    check(/come in/.test(await come(false)), `${name}: a later visit begins at home`); await sleep(400); await me.picture('00_cover')
    await page.click('#walk'); await sleep(1800); await me.picture('01_room'); await inRoom('at once')
    let q = await me.quest(); check(!q.say && !q.goal && !q.prompt, `${name}: nothing said, nothing asked`)
    await page.keyboard.press('KeyV'); await sleep(900); await me.picture('02_third'); await page.keyboard.press('KeyV')
    // Straight out.
    const from = Date.now()
    await page.keyboard.down('KeyW'); await me.offered('Go out'); await page.keyboard.up('KeyW'); await me.act()
    await page.waitForFunction(([x, z]) => Math.hypot(winter.page().x - x, winter.page().z - z) < 0.6, { timeout: 30000 }, house(0, 0.62)); await sleep(900); await me.picture('03_out')
    check(true, `${name}: out on the stoop ${((Date.now() - from) / 1000).toFixed(1)} s later`)
    // The neighbor is out there this time too, as long as his steps want doing.
    await me.walk(...house(0, 4.3), 0.5); await me.walk(...house(-2.5, 5.0), 0.6); await look(house(-4.4, 4.9)); await me.offered('Say hello'); await me.act()
    await said('the neighbor', /^The neighbor\|Hello! You must be the new neighbor, in Lorraine's old place. I shoveled your steps/); await me.act()
    await me.offered('Shovel his steps too'); await me.picture('03_neighbor')
    // The quality changed from in here: still in here.
    await come(); await sleep(600); await esc()
    await Promise.all([page.waitForNavigation(), page.click('#quality input[value="medium"] + span')]); await page.waitForSelector('#walk:not([hidden])', { timeout: 40000 }); await page.click('#walk'); await sleep(500)
    await inRoom('a change of quality')
    // With progress, and in the middle of Nora's list.
    await page.evaluate(t => { localStorage.setItem('winter.quests', t + ';story:1,1'); localStorage.removeItem('winter.settings') }, old)
    await come(); await sleep(1800); await me.picture('04_lived_in'); await inRoom('with progress')
    await page.evaluate(() => localStorage.setItem('winter.quests', 'story:1,1;home:1,2,1,0,0,0,0,0,0,0,1' + ',0'.repeat(15)))
    await come(); await sleep(900); await inRoom('with a tree on its way')
    q = await me.quest(); check(/outside/.test(q.goal), `${name}: "${q.goal}"`)
    await me.walk(...house(0.05, -1.05), 0.35); await me.turn(HOUSE + Math.PI); await me.offered('Go out'); await me.act(); await sleep(2500)
    await me.walk(...house(0, 4.2), 0.5); await look(house(-0.45, 4.6)); await me.offered('Pick up your tree'); await up(260); await sleep(300); await me.picture('05_tree'); await up(-260); await me.act()
    await me.until('on the shoulder', q => q.use === 'Put it down')
    await page.evaluate(() => localStorage.setItem('winter.quests', 'story:1,1'))
    check(/to walk/.test(await come(false, '&time=17')), `${name}: with a time in the address it's the street`)
    const p = await me.at(); check(Math.hypot(p.x + 121.8, p.z - 1447.9) < 3, `${name}: Fifth Avenue, as before`)
    return done()
  }

  check(/wake up/.test(await come(false)), `${name}: begins in bed`)
  await me.picture('00_cover')
  await sleep(300); await (me.touch ? page.tap('#walk') : page.click('#walk'))
  await sleep(1300); await me.picture('01_ceiling'); await sleep(800); await me.picture('02_turning'); await sleep(900); await me.picture('03_window')
  const sounds = await page.evaluate(() => winter.sound.report().playing.join(' '))
  check(/story_radiator/.test(sounds), `${name}: the radiator knocks (${sounds})`)
  await upNow(); await sleep(900); await me.picture('04_up')
  { const p = await me.at(), [x, z] = house(-0.3, -12.98); check(Math.hypot(p.x - x, p.z - z) < 0.3 && Math.abs(p.y - 26.87) < 0.1, `${name}: up, by the bedroom's door`) }
  await said('where to go', /^\|There's a letter on the table in the front room/)
  if (!me.touch) {
    // The rooms on the way, and what can be used in them.
    await me.walk(...house(0.4, -13.5), 0.35); await me.walk(...house(0.4, -15.3), 0.35); await me.walk(...house(1.7, -15.5), 0.3); await look(house(1.75, -16.9)); await me.offered('Look out at the yard'); await me.picture('04_yard'); await me.act(); await said('the yards', /Nobody has walked there yet/)
    await look(house(1.75, -13)); await sleep(400); await me.picture('04_bed')
    await me.walk(...house(0.4, -15.3), 0.35); await me.walk(...house(0.3, -13.4), 0.35); await me.walk(...house(-0.36, -11.3), 0.35); await me.walk(...house(1.45, -11.3), 0.25); await look(house(TAP[0], TAP[1])); await me.offered('Run the water'); await me.act(); await up(160); await sleep(700); await me.picture('04_bath'); await up(-160)
    await me.walk(...house(-0.36, -11.3), 0.35); await me.walk(...house(-0.36, -8.4), 0.35); await me.walk(...house(2.6, -8.7), 0.3); await look(house(2.69, -9.53)); await up(160); await me.offered('Put the kettle on'); await me.act(); await said('the kettle', /Priorities/); await sleep(600); await me.picture('07_kettle')
    await me.walk(...house(3.75, -8.85), 0.3); await look(house(3.8, -9.67)); await me.offered('Run the water'); await me.act(); await sleep(700); await me.picture('07_sink'); await up(-160)
    await me.walk(...house(2.3, -8.35), 0.3); await look(house(1.95, -7.38)); await up(140); await me.offered('marked Kitchen'); await me.picture('10_kitchen'); await me.act(); await said('the box', /pans/); await up(-140)
    await me.walk(...house(-0.36, -8.4), 0.35)
  }
  await toTable()
  await me.offered('Read the letter'); await me.act()
  await page.waitForFunction(() => winter.page().letter); await sleep(600); await me.picture('05_letter')
  const fit = await page.evaluate(() => { const s = document.querySelector('#letter-scroll'), b = document.querySelector('#letter-back').getBoundingClientRect(); return { wide: s.scrollWidth <= s.clientWidth + 1, tall: s.scrollHeight - s.clientHeight, back: b.bottom <= innerHeight && b.top > 0, words: document.querySelector('.spoken').textContent } })
  check(fit.wide && fit.back && /stranger/.test(fit.words) && /Luc/.test(fit.words), `${name}: the letter fits (${fit.tall} px more by scrolling)`)
  if (me.touch) {
    if (fit.tall > 0) { await page.evaluate(() => document.querySelector('#letter-scroll').scrollTo(0, 9999)); await sleep(200); await me.picture('05_letter_end') }
    await page.tap('#letter-back'); await sleep(500)
    check(!(await ui()).letter, `${name}: put back`)
    await me.until('it stays there to read', q => q.use === 'Her letter'); await sleep(300); await me.picture('06_table')
    await page.tap('#skip'); await outNow(); await sleep(1800); await me.picture('07_title')
    await sleep(8500); await me.picture('08_free')
    check((await ui()).story === '', `${name}: and then one is free`)
    await me.walk(...house(0, 4.4), 0.6)
    return done()
  }
  await page.keyboard.press('KeyE'); await sleep(500)
  check(!(await ui()).letter, `${name}: E puts it back`)
  await me.until('it stays there to read', q => q.use === 'Her letter' && /album/.test(q.prompt))
  for (const [what, at] of [['window', [2.4, 0]], ['corner', [3.4, -4.5]], ['hearth', [3.9, -5.6]], ['back', [0.5, -7]]]) { await look(house(...at)); await sleep(500); await me.picture(`06_${what}`) }
  // The small things, each a line.
  await up(-200); await me.walk(...house(1.6, -4.9), 0.4)
  await me.walk(...house(3.6, -1.45), 0.35); await look(house(4.1, -0.3)); await me.offered('Look at the empty window'); await me.picture('08_empty'); await me.act(); await said('the empty window', /waiting for something/)
  await me.walk(...house(2.3, -1.35), 0.35); await look(house(2.26, -0.3)); await me.offered('Look out'); await me.picture('09_street'); await me.act(); await said('the street', /clean sheet/)
  await page.keyboard.press('KeyV'); await sleep(900); await me.picture('11_third')
  await me.walk(...house(1.6, -2.6), 0.4); await me.walk(...house(0.05, -1.05), 0.3); await look(house(-1.0, -1.2)); await me.offered('Put on your coat'); await sleep(500); await me.picture('12_coat'); await me.act(); await sleep(900); await me.picture('13_dressed')
  await page.keyboard.press('KeyV'); await sleep(400)
  await me.turn(HOUSE + Math.PI); await me.offered('Go out'); await me.act()
  await outNow(); await me.picture('14_out'); await sleep(2300); await me.picture('15_title')
  check((await ui()).story === 'out', `${name}: the name of the game, for a moment`)
  await page.keyboard.press('KeyV'); await sleep(900); await me.picture('16_third'); await page.keyboard.press('KeyV')
  await sleep(5500); check((await ui()).story === '', `${name}: and then one is free`)
  const q = await me.quest(); check(!q.goal && !q.quests.some(k => k.active), `${name}: nothing asked`)
  await me.walk(...house(0, 4.6), 0.6); await look(house(1.55, 4.0)); await sleep(400); await me.picture('17_no_bike')
  check(await page.evaluate(() => !winter.engine.game_bike(winter.game, 0, 0)), `${name}: no bike left out for one`)
  await me.walk(...house(-2.6, 5.2), 0.6); await look(house(-4.4, 4.9)); await me.offered('Say good morning'); await me.picture('18_neighbor'); await me.act(); await said('the neighbor', /Lorraine/); await sleep(300); await me.picture('19_morning')
  await look(house(-40, 6)); await sleep(500); await me.picture('20_street')
  return done()
}
