// The tree lighting for quests.mjs, start to finish: Dot's cable, June, the lever, the count, the lights. lights-leave walks off
// halfway, reloads and goes on. A step at a time as a visitor would, by keys or by thumbs.
const sleep = ms => new Promise(r => setTimeout(r, ms))
// The plaza's own space, as lighting.blood has it.
const C = 0.8746197, S = -0.4848096
const spot = (x, z) => [597.94 + C * x + S * z, -71.36 + C * z - S * x]
const DOT = [17.5, -9.6], SWITCH = [14.8, 8.6], JUNE = [20.3, 4.3]

export async function lighting(me, name, check) {
  const mine = q => q.quests.find(k => k.name === 'Light the big tree')
  const face = async at => { const p = await me.at(), [x, z] = spot(...at); await me.turn(Math.atan2(p.x - x, p.z - z)) }
  const halfway = name.endsWith('leave')
  await me.load()
  let q = await me.quest()
  check(mine(q) && !mine(q).active && !q.goal, `${name}: on the list, nothing begun`)
  await me.there(q.quests.indexOf(mine(q)))
  await me.offered('Talk to the electrician'); await me.picture('01_dot'); await me.act()
  await me.until('Dot speaks', q => q.say.startsWith('Dot|'))
  await me.offered('Take the cable'); await me.act()
  q = await me.until('it begins', q => mine(q).active && q.goal.includes('cable'))
  await sleep(1800); await me.picture('02_dark')
  await me.walk(...spot(16.0, -6.5)); await me.picture('03_cable')
  if (halfway) {
    await me.leave()
    await me.until('it lets go', q => !mine(q).active && !q.goal)
    check(true, `${name}: left with the cable half run`)
    await sleep(900); await me.picture('04_left')
    await me.load()
    q = await me.quest()
    check(!mine(q).active && mine(q).progress === 'A cable to run', `${name}: after a reload "${mine(q).progress}", not begun by itself`)
    await me.there(q.quests.indexOf(mine(q)))
    await me.offered('Talk to Dot'); await me.act(); await me.offered('Take the cable'); await me.act()
    await me.until('it goes on', q => mine(q).active)
  }
  await me.walk(...spot(15.9, 2.0)); await me.walk(...spot(16.2, 7.6), 0.5); await face(SWITCH)
  await me.offered('Plug in'); await me.act()
  await me.until('it takes two', q => q.goal.includes('takes two')); await me.picture('05_plugged')
  await me.walk(...spot(18.6, 5.6), 0.5); await face(JUNE)
  await me.offered('Talk to the little girl'); await me.picture('06_june'); await me.act()
  await me.offered('Ask her to help', 12000); await me.act()
  await me.until('June comes along', q => q.goal.includes('June'))
  if (halfway) {
    await me.load()
    q = await me.until('it goes on by itself after a reload', q => mine(q).active)
    check(mine(q).progress.includes('June'), `${name}: reloaded while at it: "${mine(q).progress}"`)
    await me.there(q.quests.indexOf(mine(q)))
    await me.walk(...spot(16.2, -5.0)); await me.walk(...spot(15.9, 2.0))
  }
  await me.walk(...spot(16.5, 8.4), 0.5); await face(SWITCH)
  await me.offered('Take hold', 15000); await me.picture('07_lever'); await me.act()
  await me.until('ten', q => q.say === 'Everyone|Ten!', 6000); await me.picture('08_ten')
  await me.until('three', q => q.say === 'Everyone|Three!', 12000); await me.picture('09_three')
  await me.offered('Now!', 6000); await me.act()
  q = await me.until('it is lit', q => mine(q).progress.startsWith('Lit'), 3000)
  await sleep(2300); await me.picture('10_climbing')
  await sleep(3700); await me.picture('11_star')
  await me.until('they cheer', async () => (await me.page.evaluate(() => winter.sound.report().playing.join(' '))).includes('lighting_cheer'), 5000)
  check(true, `${name}: they cheer`)
  if (halfway) { await me.walk(...spot(18.5, 8.0), 0.8); check(true, `${name}: walked off in the middle of it, free at once`) }
  await sleep(3200); await me.picture('12_faces'); await sleep(6000); await me.picture('13_above')
  check((await me.page.evaluate(() => winter.sound.report().playing.join(' '))).includes('lighting_song'), `${name}: the carol begins`)
  await me.until('it ends', q => !mine(q).active && !q.goal, 25000)
  await sleep(1500); await me.walk(...spot(18.0, 7.0), 0.8)
  check(true, `${name}: and free to walk again`); await me.picture('14_after')
  const kept = await me.page.evaluate(() => localStorage.getItem('winter.quests'))
  check(/lighting:1,4,1,0/.test(kept), `${name}: kept as "${kept}"`)
  await me.load()
  q = await me.quest()
  check(!mine(q).active && mine(q).progress.startsWith('Lit'), `${name}: still lit after a reload: "${mine(q).progress}"`)
  if (!halfway) {
    // And it can be seen again.
    await me.there(q.quests.indexOf(mine(q)))
    await me.offered('Talk to Dot'); await me.act(); await me.offered('Light her again'); await me.act()
    await me.until('dark again', q => mine(q).active && q.goal.includes('June'))
    check(true, `${name}: Dot does it all again when asked`)
  }
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}
