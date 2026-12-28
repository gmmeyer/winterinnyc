// The page: the opening sign, the little that's on screen while walking, the settings sheet, and keys and mouse.
import type { Sound } from './sound'
import { keepPlace, savePrefs, today, TIERS, touchFirst, type Prefs } from './prefs'
import { clock, Corners, PLACES, temperature, type Spot } from './where'
import { makeTouch } from './touch'
import { makeQuests } from './quests'
import { makeAlbum } from './album'
import { makePhoto } from './photo'
import { makeLetter } from './letter'
import { makeMap } from './map'

// Input kinds: 1 key down, 2 key up, 3 look (pixels), 4 stick (-1..1), 5 wheel, 6 button (named by code),
// 7 pointer lock (x 0/1), 8 set (code SET.*, x, y)
const SET = { hour: 1, weather: 2, go: 3, yaw: 4, sensitivity: 5, leave: 6, today: 7, beginning: 8, wake: 9 }
type Setup = {
  base: string; tier: number; prefs: Prefs; sound: Sound
  send: (kind: number, code: number, x: number, y: number) => void
  // Has everything asked for arrived?
  settled: () => boolean
  // Look at the city, not the page: no opening sign to click (pictures from tools), and nothing over it.
  skip: boolean; bare: boolean
  // The game begins in bed, on the first morning (blood/home_story.blood).
  story: boolean
  // It begins at home, up and dressed.
  home: boolean
}
// Physical keys by number: letters are their capital's character code.
const KEYS: Record<string, number> = { Space: 32, ShiftLeft: 16, ShiftRight: 16, ControlLeft: 17, ArrowUp: 87, ArrowLeft: 65, ArrowDown: 83, ArrowRight: 68, Tab: 9, Enter: 13 }
const codeOf = (e: KeyboardEvent) => KEYS[e.code] ?? (e.code.startsWith('Key') ? e.code.charCodeAt(3) : e.code.startsWith('Digit') ? e.code.charCodeAt(5) : 0)
const $ = <T extends Element = HTMLElement>(q: string) => document.querySelector<T>(q)!

export function makePage(canvas: HTMLCanvasElement, { base, tier, prefs, sound, send, settled, skip, bare, story, home }: Setup) {
  const cover = $('#cover'), status = $('#status'), bar = $<HTMLProgressElement>('#progress'), walk = $<HTMLButtonElement>('#walk')
  const hud = $('#hud'), where = $('#where'), street = $('#street'), cross = $('#cross'), when = $('#when')
  const sheet = $<HTMLDialogElement>('#sheet'), veil = $('#veil')
  const corners = new Corners(`${base}corners.json`)
  // What the engine last said.
  const state = { hour: 14.6, x: 0, z: 0, yaw: 0, mode: 'walk', weather: 1, awaiting: -1, bike: 0 }
  let started = false, ready = false, total = 0, fadeAt = 0, openedAt = 0, travelling = 0
  const playing = () => started && !sheet.open && !album.isOpen() && !letter.isOpen() && !map.isOpen() && !travelling
  // The first morning: 'bed', 'up' and about, 'out' of the door, or over ('').
  let telling = '', room = false
  const tell = (now: string) => { telling = now; if (now) document.body.dataset.story = now; else delete document.body.dataset.story }
  const indoors = () => telling === 'bed' || telling === 'up'
  if (story) { tell('bed'); cover.classList.add('asleep') }
  if (touchFirst) document.body.classList.add('touch')
  addEventListener('touchstart', () => document.body.classList.add('touch'), { once: true, passive: true })

  const press = (code: number) => { send(1, code, 0, 0); send(2, code, 0, 0) }
  const otherView = () => { prefs.view = prefs.view === 'first' ? 'third' : 'first'; savePrefs(prefs) }
  const touch = makeTouch(canvas, send, playing, otherView)
  const release = () => { for (const c of [87, 65, 83, 68, 16, 17, 32]) send(2, c, 0, 0); touch.release() }

  // ---- The opening ----
  const sign = $('.signpost h1')
  const fit = () => cover.style.setProperty('--blade', `${sign.offsetWidth + 6}px`)
  fit(); addEventListener('resize', fit)
  const progress = (p: number) => {
    bar.value = Math.max(bar.value, p * 100)
    cover.style.setProperty('--p', String(bar.value / 100))
  }
  progress(0.08)

  const lock = () => {
    if (document.body.classList.contains('touch') || !canvas.requestPointerLock) return
    // Refused just after Esc, or without a click: clicking the city asks again.
    Promise.resolve(canvas.requestPointerLock()).catch(() => {})
  }
  let wake: any
  const stayAwake = () => { (navigator as any).wakeLock?.request('screen').then((w: any) => { wake = w }, () => {}) }
  const fullScreen = () => {
    const page = document.documentElement as any
    Promise.resolve((page.requestFullscreen ?? page.webkitRequestFullscreen)?.call(page, { navigationUI: 'hide' })).catch(() => {})
  }
  document.addEventListener('visibilitychange', () => { if (!document.hidden && started && wake?.released !== false) stayAwake() })

  const fadeLater = (id: string, after: number) => setTimeout(() => $(id).classList.add('quiet'), after * 1000)
  const hints = () => { fadeLater('#hints', 60); fadeLater('#hints-touch', 12); fadeLater('#sideways', 8) }
  const start = () => {
    if (started) return
    started = true
    cover.classList.add('gone')
    hud.hidden = bare
    show_where()
    if (telling) send(8, SET.wake, 0, 0)
    else hints()
    stayAwake()
    if (prefs.view === 'third') press(86)
  }
  walk.addEventListener('click', () => {
    if (document.body.classList.contains('touch')) fullScreen()
    start(); lock(); canvas.focus()
  })

  // ---- The corner, the clock ----
  let named = ''
  function show_where() {
    const [a = '', b = ''] = corners.near(state.x, state.z)
    when.textContent = `${clock(state.hour)}, ${temperature(state.hour, state.weather)}°F`
    if (a + b !== named) {
      named = a + b
      street.textContent = a; cross.textContent = b
      show_again()
    } else if (performance.now() > fadeAt) where.classList.add('quiet')
  }
  function show_again() { where.classList.remove('quiet'); fadeAt = performance.now() + 7000 }

  // ---- The settings sheet ----
  const radio = (name: string, value: string) => { const r = sheet.querySelector<HTMLInputElement>(`[name=${name}][value="${value}"]`); if (r) r.checked = true }
  const slider = (id: string, value: number, shown: (v: number) => string, change: (v: number) => void) => {
    const input = $<HTMLInputElement>(`#${id}`), out = $(`#${id}-out`)
    const set = (v: number) => { input.value = String(v); out.textContent = shown(v) }
    set(value)
    input.addEventListener('input', () => { const v = Number(input.value); out.textContent = shown(v); change(v) })
    return set
  }
  const percent = (v: number) => `${Math.round(v * 100)}%`
  const setTime = slider('time', state.hour, clock, v => { state.hour = v; send(8, SET.hour, v, 0) })
  slider('res', prefs.res, percent, v => { prefs.res = v; savePrefs(prefs) })
  slider('sens', prefs.sens, v => `${v.toFixed(1)}×`, v => { prefs.sens = v; savePrefs(prefs); send(8, SET.sensitivity, v, 0) })
  slider('volume', prefs.volume, percent, v => { prefs.volume = v; savePrefs(prefs); sound.setVolume(v) })
  sound.setVolume(prefs.volume)
  send(8, SET.sensitivity, prefs.sens, 0)

  const name = (t: string) => t[0].toUpperCase() + t.slice(1)
  radio('quality', prefs.quality)
  $('#quality-note').textContent = `${prefs.quality === 'auto' ? `Auto chose ${name(TIERS[tier])} for this device. ` : ''}Changing it reloads; you stay where you are.`
  sheet.addEventListener('change', e => {
    const input = e.target as HTMLInputElement
    if (input.name === 'weather') { state.weather = Number(input.value); send(8, SET.weather, state.weather, 0) }
    if (input.name === 'view' && input.value !== prefs.view) { otherView(); press(86) }
    if (input.name === 'quality') {
      prefs.quality = input.value
      savePrefs(prefs)
      keepPlace({ x: state.x, z: state.z, yaw: state.yaw, hour: state.hour, weather: state.weather, riding: state.mode === 'bike' })
      const url = new URL(location.href)
      url.searchParams.delete('quality')
      location.replace(url)
    }
  })

  const go = (spot: Spot) => {
    close()
    veil.querySelector('p')!.textContent = spot.name
    veil.classList.add('on')
    release()
    travelling = performance.now()
    // The veil first, then the jump behind it.
    setTimeout(() => { send(8, SET.go, spot.x, spot.z); send(8, SET.yaw, spot.yaw, spot.pitch ?? 0) }, 250)
    const wait = () => {
      const age = performance.now() - travelling
      if (age < 1200 || (!settled() && age < 9000)) return void setTimeout(wait, 100)
      travelling = 0
      veil.classList.remove('on')
      show_again()
    }
    wait()
  }
  for (const spot of PLACES) {
    const button = document.createElement('button')
    button.type = 'button'; button.textContent = spot.name
    button.addEventListener('click', () => { go(spot); lock() })
    $('#places').append(button)
  }

  const quests = makeQuests({ hud, send, playing, go: spot => { go(spot); lock() }, leave: k => send(8, SET.leave, k, 0) })

  // (J, the settings, or the real book in the parlor.)
  const photo = makePhoto(hud)
  const album = makeAlbum({
    hud, may: () => started && !travelling,
    before: () => { close(); release(); if (document.pointerLockElement) document.exitPointerLock() },
    after: () => { canvas.focus(); show_again() },
  })
  $('#open-album').addEventListener('click', () => album.open())
  // Lorraine's letter, and her card.
  const letter = makeLetter({
    may: () => started && !travelling,
    before: () => { close(); release(); if (document.pointerLockElement) document.exitPointerLock() },
    after: () => { canvas.focus(); show_again(); lock() },
  })
  // (M, its button, or the settings. There's nowhere to go yet on the first morning.)
  const map = makeMap({
    hud, base, may: () => started && !travelling && !indoors() && !album.isOpen() && !letter.isOpen(),
    before: () => { close(); release(); if (document.pointerLockElement) document.exitPointerLock() },
    after: () => { canvas.focus(); show_again(); lock() },
    go: spot => { go(spot); lock() }, known: quests.known, goal: () => quests.state().goal,
  })
  $('#b-map').addEventListener('click', () => map.open())
  $('#open-map').addEventListener('click', () => map.open())
  const skipStory = () => { if (indoors() && playing()) press(88) }
  $('#skip').addEventListener('click', skipStory)
  $('#again').addEventListener('click', () => {
    close()
    veil.querySelector('p')!.textContent = 'Home'
    veil.classList.add('on')
    release()
    travelling = performance.now()
    room = false
    for (const id of ['#hints', '#hints-touch']) $(id).classList.remove('quiet')
    setTimeout(() => { tell('bed'); send(8, SET.beginning, 0, 0) }, 300)
    const wait = () => {
      const age = performance.now() - travelling
      if (age < 1200 || (!room && age < 15000)) return void setTimeout(wait, 100)
      travelling = 0
      veil.classList.remove('on')
      send(8, SET.wake, 0, 0)
    }
    wait()
    lock()
  })
  const say_today = () => send(8, SET.today, today(), 0)
  setInterval(say_today, 60000)

  function open() {
    if (!started || sheet.open || album.isOpen() || letter.isOpen() || map.isOpen()) return
    release()
    openedAt = performance.now()
    setTime(Math.floor(state.hour * 4) / 4)
    radio('weather', String(state.weather))
    radio('view', prefs.view)
    if (document.pointerLockElement) document.exitPointerLock()
    sheet.showModal()
    sheet.scrollTop = 0
    $<HTMLButtonElement>('#back').focus()
  }
  function close() { if (sheet.open) sheet.close() }
  sheet.addEventListener('close', () => { canvas.focus(); show_again() })
  // (The Esc that freed the mouse mustn't also shut the sheet it opened.)
  sheet.addEventListener('cancel', e => { if (performance.now() - openedAt < 200) e.preventDefault() })
  sheet.addEventListener('click', e => { if (e.target === sheet && e.offsetX < 0) close() })
  $('#menu').addEventListener('click', open)
  $('#back').addEventListener('click', () => { close(); lock() })
  const full = $('#full')
  full.hidden = !document.fullscreenEnabled
  full.addEventListener('click', () => { document.fullscreenElement ? document.exitFullscreen() : fullScreen() })
  document.addEventListener('fullscreenchange', () => { full.textContent = document.fullscreenElement ? 'Leave full screen' : 'Full screen' })

  // ---- Keys and mouse ----
  addEventListener('keydown', e => {
    if (!started || sheet.open || album.isOpen() || letter.isOpen() || map.isOpen()) return
    if (e.code === 'Escape') { if (!e.repeat) open(); e.preventDefault(); return }
    // Leave the browser's shortcuts, and a focused button's own keys, alone.
    if (e.metaKey || (e.ctrlKey && e.code !== 'ControlLeft')) return
    if (e.target instanceof HTMLButtonElement && (e.code === 'Space' || e.code === 'Enter')) return
    const c = codeOf(e)
    if (!c || travelling) return
    if (e.code === 'KeyJ') { if (!e.repeat) album.open(); e.preventDefault(); return }
    if (e.code === 'KeyM') { if (!e.repeat) map.open(); e.preventDefault(); return }
    if (!e.repeat) { send(1, c, 0, 0); if (c === 86) otherView(); quests.key(e.code) }
    if (e.code !== 'Tab') e.preventDefault()
  })
  addEventListener('keyup', e => { const c = codeOf(e); if (c) send(2, c, 0, 0) })
  addEventListener('blur', release)
  addEventListener('contextmenu', e => { if (!sheet.open) e.preventDefault() })
  canvas.addEventListener('click', () => { if (playing() && matchMedia('(pointer: fine)').matches) lock() })
  let locked = false
  document.addEventListener('pointerlockchange', () => {
    const now = !!document.pointerLockElement
    send(7, 0, now ? 1 : 0, 0)
    if (locked && !now && !travelling) open()
    locked = now
  })
  addEventListener('mousemove', e => {
    // Locked, the mouse looks; otherwise dragging does.
    if (playing() && (document.pointerLockElement || (e.buttons & 1 && e.target === canvas))) send(3, 0, e.movementX, e.movementY)
  })
  addEventListener('wheel', e => { if (playing()) send(5, 0, 0, Math.sign(e.deltaY)) }, { passive: true })

  // By what's at hand: nothing, one's own bike, one to unlock; or 3, indoors, where the page doesn't speak of them (root.blood's state line).
  const BIKE = ['find a bike', 'get on', 'unlock a bike'], BIKE_BUTTON = ['Find a bike', 'Get on', 'Unlock']
  /** The key hints and buttons say what they do on foot, on the bike or on the ice. */
  const words = [...document.querySelectorAll<HTMLElement>('#hints i')].map(el => ({ el, walk: el.textContent! }))
  function show_mode() {
    document.body.dataset.mode = state.mode
    document.body.classList.toggle('indoors', state.bike === 3)
    for (const { el, walk } of words) el.textContent = (state.mode === 'bike' ? el.dataset.ride : state.mode === 'skate' ? el.dataset.skate : undefined) ?? walk
    $('#b-jump').textContent = state.mode === 'bike' ? 'Bell' : 'Hop'
    if (state.mode === 'walk') $('#hint-bike').textContent = BIKE[state.bike] ?? BIKE[0]
    $('#b-bike').textContent = state.mode === 'bike' ? 'Get off' : BIKE_BUTTON[state.bike] ?? BIKE_BUTTON[0]
  }

  /** Where the nearest bike is, in words: 1 one's own or 2 one to unlock, how far, how far round to the left (degrees), x, z. */
  function whereBikes([kind, far, round, x, z]: number[]) {
    if (!kind) return 'No bikes around here. Farther downtown there are docks every few blocks.'
    const m = far < 1000 ? `${Math.max(Math.round(far / 10) * 10, 10)} m` : `${(far / 1000).toFixed(1)} km`
    const a = Math.abs(round), way = a < 45 ? 'ahead' : a > 135 ? 'behind you' : round > 0 ? 'to your left' : 'to your right'
    const here = corners.at(state.x, state.z), there = corners.at(x, z), street = far > 40 && (there.find(s => !here.includes(s)) ?? there[0])
    const toward = street ? `, toward ${street}` : ''
    return kind === 1 ? `Your bike is where you left it: ${m} ${way}${toward}` : `The nearest bikes: ${m} ${way}${toward}`
  }

  const debug = document.createElement('pre')
  debug.className = 'stats'

  return {
    // A line from the engine: "state=hour,x,z,yaw,mode,weather,tiles awaited".
    show(line: string) {
      const [key, value] = line.split('=')
      if (key === 'album') return album.tell(value)
      if (key === 'stamp') return album.stamped(value)
      if (key === 'bike') return map.bike(value)
      if (key === 'photo') return photo.show(value)
      // (Not now: we're inside a frame, and the engine takes no keys in one.)
      if (key === 'open') return void setTimeout(() => value === 'album' ? album.open() : letter.open(value === 'card'))
      if (key === 'story') {
        if (value === 'room') room = true
        else {
          tell(value)
          if (value === 'up') fadeLater('#hints-touch', 12)
          if (!value) { show_again(); hints() }
        }
        return
      }
      if (key === 'bikes') return quests.aside(whereBikes(value.split(',').map(Number)))
      if (key !== 'state') return quests.show(key, line.slice(key.length + 1))
      const f = value.split(',')
      state.hour = Number(f[0]); state.x = Number(f[1]); state.z = Number(f[2]); state.yaw = Number(f[3])
      state.mode = f[4]; state.weather = Number(f[5]); state.awaiting = Number(f[6]); street.hidden = cross.hidden = f[7] === '1'
      if (!ready) {
        total = Math.max(total, state.awaiting)
        progress(0.15 + 0.83 * (total ? 1 - state.awaiting / total : 0))
      }
      const bike = Number(f[8] ?? 0), other = bike !== state.bike
      state.bike = bike
      if (other || document.body.dataset.mode !== state.mode) show_mode()
      map.tell({ x: state.x, z: state.z, yaw: state.yaw, hour: state.hour, mode: state.mode, below: f[7] === '1' })
      if (started && !bare) show_where()
    },
    /** A frame has been drawn: a picture may have been asked of it. */
    drawn: photo.develop,
    // Everything's here: offer the walk.
    ready() {
      ready = true
      say_today()
      progress(1)
      if (skip) return start()
      cover.classList.add('ready')
      status.textContent = telling ? 'It snowed all night' : home ? 'Good to have you back' : 'The city is ready'
      bar.hidden = true
      walk.textContent = `${document.body.classList.contains('touch') ? 'Tap' : 'Click'} to ${telling ? 'wake up' : home ? 'come in' : 'walk'}`
      walk.hidden = false
      walk.focus({ preventScroll: true })
    },
    // What's known of the game, for tools and tests.
    state: () => ({ ...state, open: sheet.open, travelling: !!travelling, view: prefs.view, story: telling, letter: letter.isOpen() }),
    // The room of the first morning is there to wake up in.
    room: () => room,
    quests: quests.state,
    album: album.state,
    map: map.state,
    // Still behind a curtain: take tiles faster.
    covered: () => !started || !!travelling,
    stats(report: object) { if (!debug.isConnected) hud.append(debug); debug.textContent = JSON.stringify(report, null, 1) },
  }
}
