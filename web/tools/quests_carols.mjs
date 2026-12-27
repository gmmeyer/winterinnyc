// The scattered choir for quests.mjs: Bea at the arch, a corner found by ear, an invitation, a song with few and one with all.
// The other corners are reached as "Take me there" would, since they're miles apart; everything at them is done by keys or thumbs.
// carols-leave stops in the middle of the song, reloads and goes on.
const sleep = ms => new Promise(r => setTimeout(r, ms))
// As carols.blood has them: x, z, the way they face, their recording.
const CORNERS = [[-802.5, 2677.3, -2.36, 'choir_deck'], [-1292.4, 2736.3, -0.5, 'choir_torch'], [-670.0, 3158.8, 2.36, 'choir_rejoice'], [-1446.5, 3069.2, 1.3, 'choir_bells'], [-1203.7, 3272.2, -0.66, 'choir_sheep'], [-825.4, 2964.0, -0.51, 'choir_midwinter']]
const arch = (x, z) => [-980.13 + .84377 * x - .53671 * z, 2972.19 + .53671 * x + .84377 * z]

export async function carols(me, name, check) {
  const mine = q => q.quests.find(k => k.name === 'The scattered choir')
  const face = async ([x, z]) => { const p = await me.at(); await me.turn(Math.atan2(p.x - x, p.z - z)) }
  const loud = async which => { const v = (await me.page.evaluate(() => winter.sound.report().playing)).find(v => v.startsWith(which + ':')); return v ? +v.split(':')[1] : 0 }
  const heard = async (which, ms = 25000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(150)) { const v = await loud(which); if (v > .01) return v } return 0 }
  const put = async (x, z, yaw) => { await me.page.evaluate((x, z, y) => { winter.input(8, 3, x, z); winter.input(8, 4, y, 0) }, x, z, yaw * 180 / Math.PI); await sleep(600)
    await me.page.waitForFunction(() => winter.settled(), { timeout: 60000, polling: 200 }); await sleep(500) }
  const halfway = name.endsWith('leave'), touch = name.endsWith('touch')
  // To a corner: heard well before one is there, and louder near; then invited.
  const invite = async (k, shot) => {
    const [x, z, yaw, song] = CORNERS[k], on = d => [x + Math.sin(yaw) * d, z + Math.cos(yaw) * d]
    await put(...on(shot ? 30 : 6), yaw)
    if (shot) {
      const far = await heard(song); check(far > .01, `${name}: ${song} heard from 30 m off (${far.toFixed(2)})`)
      await put(...on(6), yaw); await sleep(400)
      const near = await heard(song); check(near > far * 1.4, `${name}: and louder at 6 m (${near.toFixed(2)})`)
    }
    await me.walk(...on(2.6), .5); await face([x, z])
    await me.offered('Talk to the singers', 9000); if (shot) await me.picture(shot); await me.act()
    await me.offered('Ask them to come', 14000); await me.act()
    await me.until(`corner ${k} is coming`, q => mine(q).active && q.say && !q.prompt.includes('Ask them'), 5000)
  }
  const toBea = async () => { await put(...arch(.6, -12.5), 147.5 * Math.PI / 180); await me.walk(...arch(1.3, -10.2), .5); await face(arch(1.7, -7.6)) }
  const count = async () => +(await me.page.evaluate(() => localStorage.getItem('winter.quests'))).match(/carols:1,(\d+)/)[1]

  await me.load()
  let q = await me.quest()
  check(mine(q) && !mine(q).active && !q.goal, `${name}: on the list, nothing begun`)
  if (touch) {
    // Met in the street first: they'll talk, but nobody's to be gathered before one has heard of Bea.
    const [x, z, yaw] = CORNERS[3]
    await put(x + Math.sin(yaw) * 2.6, z + Math.cos(yaw) * 2.6, yaw); await face([x, z])
    await me.offered('Talk to the singers', 9000); await me.act(); await me.until('they tell of Bea', q => q.say.includes('Bea said to meet'), 9000); await me.picture('01_corner'); await sleep(7000)
    q = await me.quest(); check(!q.prompt.includes('Ask them') && !mine(q).active, `${name}: not begun, so nobody can be asked along ("${q.prompt}")`)
  }
  {
    await me.there(q.quests.indexOf(mine(q)))
    await me.offered('Talk to the woman'); await me.picture('01_bea'); await me.act()
    await me.offered('Offer to find them', 14000); await me.act()
    q = await me.until('it begins', q => mine(q).active && q.goal.includes('Listen')); check(q.note.includes('Mews'), `${name}: the songbook says where: "${q.note.split('|').slice(3).join(', ')}"`)
    await sleep(700); await me.picture('02_note')
    await invite(3, '03_corner')
  }
  check(await count() === 8, `${name}: Bleecker and Carmine is coming, and it's kept`)
  q = await me.quest(); check(q.note.split('|').length === 6, `${name}: they say where another was heard`)
  // A song with these three.
  await toBea(); await me.offered('Talk to Bea'); await me.act()
  if (!halfway) {
    // The rest, corner by corner (the thumbs' visitor has been to all but one of them on other evenings).
    if (touch) { await me.page.evaluate(() => localStorage.setItem('winter.quests', 'carols:1,59,0,3,1,63')); await me.load() }
    for (const k of touch ? [2] : [0, 1, 2, 4, 5]) await invite(k, touch ? null : `04_corner_${k}`)
    check(await count() === 63, `${name}: all six are coming`)
    q = await me.quest(); check(q.goal.includes('Everyone'), `${name}: "${q.goal}"`)
    await toBea(); await me.offered('Talk to Bea', 12000); await me.act()
  }
  await me.offered(' sing', 14000)
  q = await me.quest(); await me.picture('05_choir'); await me.act()
  await me.until('they begin', async q => q.use.includes('Hold to sing') && await loud('choir_few') > .1, 25000)
  check(true, `${name}: "${q.prompt}", and they do`)
  await sleep(4000); const few = await loud('choir_few'), room = await loud('choir_room')
  check(few > .4 && (halfway ? room < .1 : room > .5), `${name}: ${halfway ? 'three voices, small' : 'sixteen, all round'}: middle ${few.toFixed(2)}, round it ${room.toFixed(2)}`)
  await me.picture('06_song')
  // Sing along: louder while it's held, and back.
  const hold = await me.hold(); await sleep(3500); const more = await loud('choir_few'), wide = await loud('choir_room'); await me.picture('07_along'); await hold(); await sleep(4500)
  const after = await loud('choir_few'); check(more > few * 1.08 && wide > room && after < more, `${name}: held, the choir swells (${few.toFixed(2)} to ${more.toFixed(2)}, round it ${room.toFixed(2)} to ${wide.toFixed(2)}), and settles again (${after.toFixed(2)})`)
  if (halfway) {
    await me.walk(...arch(-.6, -9.5), .8); check(await loud('choir_few') > .1, `${name}: walked out in front of them, and they sing on`); await face(arch(0, -2)); await me.picture('08_in_front')
    await me.leave(); await me.until('it lets go', q => !mine(q).active && !q.goal); await sleep(2500)
    check(await loud('choir_few') === 0, `${name}: left in the middle of the song, and it stops`)
    await me.load(); q = await me.quest()
    check(!mine(q).active && mine(q).progress.startsWith('One of six'), `${name}: after a reload "${mine(q).progress}", not begun by itself`)
    // One takes it up again with Bea.
    await toBea(); await me.offered('Talk to Bea', 12000); await me.act(); await me.until('looking again', q => mine(q).active)
    await invite(4); await me.load(); q = await me.quest()
    check(mine(q).active && mine(q).progress.startsWith('Two of six') && q.note.includes('Thompson'), `${name}: reloaded while at it: "${mine(q).progress}", songbook and all`)
  } else {
    if (!touch) { await sleep(27000); await me.picture('08_listeners') }
    await me.until('the song ends', q => q.say.startsWith('Bea|There.'), 90000); await sleep(3500); await me.picture('09_end')
    q = await me.until('and the quest', q => !mine(q).active, 25000)
    check(mine(q).progress === 'All of them sang', `${name}: "${mine(q).progress}"`)
    const kept = await me.page.evaluate(() => localStorage.getItem('winter.quests')); check(/carols:1,63,1,6,0/.test(kept), `${name}: kept as "${kept}"`)
    await me.load(); q = await me.quest(); check(!mine(q).active && mine(q).progress === 'All of them sang', `${name}: still so after a reload`)
    await toBea(); await me.offered('Talk to Bea', 12000); await me.act(); await me.offered(' sing', 14000); check(true, `${name}: and they'll sing it again`)
  }
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}
