// The photograph for quests.mjs: a family by the big tree, their camera held up, a joke, the picture, and whether it's really in the album.
// photo-leave walks off with the camera, reloads, and takes a poor one before a good one.
const sleep = ms => new Promise(r => setTimeout(r, ms))
// The plaza's space, as photo.blood has it.
const C = .8746197, S = -.4848096
const plaza = (x, z) => [597.94 + C * x + S * z, -71.36 + C * z - S * x]
const TREE = plaza(-21, .17)

export async function photo(me, name, check) {
  const mine = q => q.quests.find(k => k.name === 'All four of them')
  const kept = () => me.page.evaluate(() => localStorage.getItem('winter.quests')?.match(/photo:[\d,]+/)?.[0])
  const photos = () => me.page.evaluate(() => JSON.parse(localStorage.getItem('winter.photos') ?? '[]'))
  const face = async pitch => { const p = await me.at(); await me.turn(Math.atan2(p.x - TREE[0], p.z - TREE[1])); await tip(pitch) }
  // Up or down, handed to the engine as so much mouse.
  const tip = to => me.page.evaluate(to => {
    const { engine: e, game } = winter, p = e.blood_alloc(256, 16) >>> 0
    e.game_facts(game, p, 64); const now = new Float32Array(e.memory.buffer, p, 5)[4]; e.blood_free(p, 256)
    winter.input(3, 0, 0, -(to - now) / .0022)
  }, to)
  const halfway = name.endsWith('leave')
  const there = async () => {
    const [x, z] = plaza(22.0, -5.3)
    await me.page.evaluate((x, z) => winter.input(8, 3, x, z), x, z); await sleep(600)
    await me.page.waitForFunction(() => winter.settled(), { timeout: 60000, polling: 200 }); await sleep(400); await face(-.04)
  }
  const back = async () => { await me.walk(...plaza(24, -5.65), .5); await face(0) }
  const asked = async () => { await me.offered('Talk to the family'); await me.act(); await me.offered('Take their picture', 20000); await me.act(); return me.until('it begins', q => mine(q).active && q.goal) }

  await me.load()
  if (process.env.VIEW === 'third') await (me.touch ? me.page.tap('#b-view') : me.page.keyboard.press('KeyV'))
  await there()
  let q = await me.quest(); check(mine(q) && !mine(q).active && !q.goal, `${name}: nothing begun`); await me.picture('01_family')
  q = await asked(); check(/hold the camera up/.test(q.goal), `${name}: "${q.goal}"`)
  await back(); await me.picture('02_camera')
  if (halfway) {
    await me.leave(); q = await me.until('it lets go', q => !mine(q).active && !q.goal && !q.use); check(mine(q).progress === "They'd still like one", `${name}: left: "${mine(q).progress}"`)
    await me.load(); q = await me.quest(); check(!mine(q).active && mine(q).progress === "They'd still like one", `${name}: and so after a reload`)
    await there(); await asked(); await back()
    // The ground, and then them without the star.
    await me.until('the camera', q => q.use === 'Hold it up'); await me.sip(); await tip(-1.1)
    q = await me.until('nobody in it', q => q.goal.startsWith('Find the family')); await sleep(500); await me.sip()
    q = await me.until('what they say', q => q.say.includes('floor')); check((await photos()).length === 0, `${name}: a picture of the floor, "${q.say.split('|')[1]}", and it isn't in the album yet`)
    await me.until('once more', q => q.use === 'One more', 6000); await face(-.09); await me.sip()
    q = await me.until('the star is missing', q => q.goal.includes('star should be')); check(true, `${name}: "${q.goal}"`)
  } else { await me.until('the camera', q => q.use === 'Hold it up'); await me.sip() }
  await sleep(700); await face(.085)
  q = await me.until('all in', q => q.goal.startsWith("Everybody's in"), 12000); await me.picture('03_finder')
  check(await me.page.evaluate(() => { const f = document.querySelector('#finder'), b = f.getBoundingClientRect(); return !f.hidden && f.classList.contains('all') && Math.abs(b.width / b.height - 2 / 3) < .01 && Math.abs(b.height - Math.min(.8 * innerHeight, 1.38 * innerWidth)) < 2 }), `${name}: the frame is where the engine thinks it is`)
  await me.offered('Say something funny', 9000); await me.act()
  await me.until('they laugh', q => q.goal === 'Now!', 20000); await sleep(1000); await me.picture('04_laugh'); await me.sip()
  q = await me.until('taken', q => q.say.includes('Did you get it?')); await sleep(900); await me.picture('05_print')
  q = await me.until('it was a good one', q => q.goal === 'Give them their camera back'); check(true, `${name}: "${q.goal}"`)
  await me.walk(...plaza(22.3, -5.4), .6); await face(0); await me.offered('Give the camera back', 12000); await me.act()
  q = await me.until('over', q => !mine(q).active); check(mine(q).progress.startsWith('Taken'), `${name}: "${mine(q).progress}"`)
  check(/^photo:1,2,1,\d$/.test(await kept()), `${name}: kept as "${await kept()}"`)
  const all = await photos(), size = all[0] && await me.page.evaluate(async src => { const i = new Image(); i.src = src; await i.decode()
    const c = document.createElement('canvas'); c.width = 20; c.height = 30; const g = c.getContext('2d'); g.drawImage(i, 0, 0, 20, 30); const d = g.getImageData(0, 0, 20, 30).data
    const seen = new Set(); for (let k = 0; k < d.length; k += 4) seen.add(d[k] >> 4 << 8 | d[k + 1] >> 4 << 4 | d[k + 2] >> 4); return [i.width, i.height, seen.size, src.length >> 10] }, all[0].src)
  check(all.length === 1 && size[0] === 600 && size[1] === 900 && size[2] > 40, `${name}: one picture in this browser, ${size?.[0]} by ${size?.[1]}, ${size?.[3]} KB, ${size?.[2]} colors in a thumbnail of it`)
  await sleep(1500); await me.until('they say goodbye', q => !q.say, 20000)
  await me.page.evaluate(() => dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyJ', bubbles: true }))); await sleep(500)
  check(await me.page.evaluate(() => winter.album().open && !!document.querySelector('#album .print img')?.naturalWidth && winter.album().days[15] > 0), `${name}: it's in the album, with its stamp`)
  await me.page.evaluate(() => document.querySelector('#album .print').scrollIntoView({ inline: 'start' })); await sleep(700); await me.picture('06_album')
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}
