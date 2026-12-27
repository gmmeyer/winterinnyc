// Five windows for quests.mjs: chestnuts bought and one eaten, a stop at each window, the best one told to Rosalba.
// windows-leave lets go after two, reloads, and goes on where it was.
const sleep = ms => new Promise(r => setTimeout(r, ms))
// The row's space, as windows.blood has it: x to the right as one looks at the glass, z out over the sidewalk.
const YAW = -2.0769, S = Math.sin(YAW), C = Math.cos(YAW)
const row = (x, z) => [699.36 + C * x + S * z, -25.91 + C * z - S * x]
const CART = [8.4, 5.75]

export async function windows(me, name, check) {
  const mine = q => q.quests.find(k => k.name === 'Five windows')
  const kept = () => me.page.evaluate(() => localStorage.getItem('winter.quests').match(/windows:[\d,]+/)?.[0])
  const halfway = name.endsWith('leave')
  // Not on the page's list until it's been met: then by its name there.
  const met = () => me.page.evaluate(() => [...document.querySelectorAll('#small-quests .quest')].some(q => q.textContent.includes('Five windows')))
  const listed = async () => {
    await me.sheet()
    await me.page.evaluate(() => [...document.querySelectorAll('#small-quests .quest')].find(q => q.textContent.includes('Five windows')).querySelectorAll('button').forEach(b => { if (b.textContent === 'Take me there') b.click() }))
    await me.page.waitForFunction(() => !winter.page().travelling, { timeout: 20000 }); await sleep(600)
  }
  const put = async (a, b) => {
    const [x, z] = row(a, b)
    await me.page.evaluate((x, z) => { winter.input(8, 3, x, z); winter.input(8, 4, -50, 0) }, x, z); await sleep(600)
    await me.page.waitForFunction(() => winter.settled(), { timeout: 60000, polling: 200 }); await sleep(400)
  }
  const cart = async () => { await me.walk(...row(10.5, 5.2), .5); const p = await me.at(), [x, z] = row(...CART); await me.turn(Math.atan2(p.x - x, p.z - z)); await sleep(300) }
  // A stop before a window, as anyone would make it.
  const stop = async (k, seen) => {
    await me.walk(...row((k - 2) * 5.2 + (k === 4 ? -.4 : .2), 4.1), .4); await me.turn(YAW)
    const q = await me.until(`window ${k + 1} counts`, q => seen === 5 ? q.goal.startsWith('Tell Rosalba') : q.goal.includes(`(${seen} of 5)`), 8000)
    await sleep(250); await me.picture(`1${k}_window`)
    return q
  }
  await me.load()
  if (process.env.VIEW === 'third') await (me.touch ? me.page.tap('#b-view') : me.page.keyboard.press('KeyV'))
  let q = await me.quest()
  check(mine(q) && !mine(q).active && !q.goal, `${name}: nothing begun`)
  check(!await met(), `${name}: and not told of before it's met`)
  await put(12.6, 4.1)
  await cart(); await me.offered('Buy hot chestnuts'); await me.picture('01_cart'); await me.act()
  await sleep(1300); await me.picture('02_sale')
  q = await me.until('a cone in the hand', q => q.use === 'Eat one'); await sleep(900); await me.picture('03_cone')
  await me.sip(); await sleep(800); await me.picture('04_eating'); await sleep(1500)
  await me.offered('Ask about the windows', 12000); await me.act()
  await me.offered('Go and look for her', 14000); check(!mine(await me.quest()).active, `${name}: not begun until one says so`); await me.act()
  q = await me.until('it begins', q => mine(q).active && q.goal.startsWith('Stop at each')); check(true, `${name}: "${q.goal}"`)
  // Walking past isn't looking.
  await me.walk(...row(5.5, 4.4), .5)
  check((await kept()) === 'windows:1,1,0,0,0,1', `${name}: walked past one, and it doesn't count (${await kept()})`)
  if (halfway) {
    await stop(4, 1); await stop(3, 2); await me.leave()
    await me.until('it lets go', q => !mine(q).active && !q.goal && !q.use); check(true, `${name}: left, and the cone is put away`)
    await me.load(); q = await me.quest()
    check(!mine(q).active && mine(q).progress === '2 of 5 windows', `${name}: after a reload "${mine(q).progress}", not begun by itself`)
    check(await met(), `${name}: among the small things on the list, now`)
    await listed(); await cart()
    q = await me.until('chestnuts or questions', q => q.prompt); if (q.prompt.startsWith('Buy')) { await me.act(); await sleep(3500) }
    await me.offered('Ask about', 12000); await me.act(); await me.offered('Go on looking', 14000); await me.act()
    await stop(2, 3)
    await me.load(); q = await me.quest(); check(mine(q).active && !q.goal, `${name}: reloaded while at it: still begun, and nothing said of it far away`)
    await put(-3, 4.4); q = await me.until('there again', q => q.goal.includes('(3 of 5)')); check(true, `${name}: "${q.goal}"`)
    await stop(1, 4)
  } else {
    let seen = 0
    for (const k of [4, 3, 2, 1, 0]) q = await stop(k, ++seen)
    check(q.goal.startsWith('Tell Rosalba'), `${name}: "${q.goal}"`)
    await me.walk(...row(0, 5.4), 2.6); await me.walk(...row(6.2, 4.2), 1.2); await cart()
    q = await me.offered('Tell her about', 14000); const first = q.prompt
    check(q.use === 'Another one', `${name}: "${first}", or another`)
    await me.sip(); q = await me.until('another', q => q.prompt.startsWith('Tell her about') && q.prompt !== first); check(true, `${name}: "${q.prompt}"`)
    await me.act(); q = await me.until('told', q => !mine(q).active && q.say); await me.picture('20_told')
    check(mine(q).progress.startsWith('Done'), `${name}: "${mine(q).progress}"`)
    check(/^windows:1,2,1,31,[1-5],0$/.test(await kept()), `${name}: kept as "${await kept()}"`)
    await sleep(2500); check((await me.quest()).say.startsWith('Rosalba|') , `${name}: she has something to say to it`)
    const day = await me.page.evaluate(() => winter.album().days[14]); check(day > 0, `${name}: and it's in the album`)
    await me.load(); q = await me.quest(); check(!mine(q).active && mine(q).progress.startsWith('Done'), `${name}: still so after a reload`)
  }
  check(!me.bad.length, `${name}: no errors ${me.bad.slice(0, 4).join(' | ')}`)
  await me.context.close()
}
