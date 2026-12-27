// What quests put on the page (the engine's side is blood/quests.blood): what the key does here, what's in the hand, what's
// being said, the one line that says what now, a handwritten note, and the list in the settings sheet.
import { saveQuests } from './prefs'
import { strike, write } from './handwriting'
import type { Spot } from './where'

type Quest = { name: string; place: string; about: string; x: number; z: number; yaw: number; active: boolean; progress: string; met: boolean }
type Setup = {
  hud: HTMLElement; send: (kind: number, code: number, x: number, y: number) => void
  playing: () => boolean; go: (spot: Spot) => void; leave: (quest: number) => void
}
// Quests from this number on are small ones.
const SMALL = 7
const ACT = 13, USE = 81, LEAVE = 88, DUCK = 67
// A finger's pixel on the held throw button turns this many of a mouse's: finer than looking (touch.ts), it's an aim.
const AIM = 1.7
const make = <K extends keyof HTMLElementTagNameMap>(tag: K, id: string, parent: Element, html = '') => {
  const el = document.createElement(tag)
  if (id) el.id = id
  el.innerHTML = html
  if (el instanceof HTMLButtonElement) el.type = 'button'
  parent.append(el)
  return el
}

export function makeQuests({ hud, send, playing, go, leave }: Setup) {
  const goalBox = make('div', 'goal', hud), goal = make('button', 'goal-text', goalBox), quit = make('button', 'goal-leave', goalBox, '×')
  const goalKeys = make('span', 'goal-keys', goalBox)
  quit.setAttribute('aria-label', 'Leave this for now')
  const talk = make('div', 'talk', hud)
  const say = make('p', 'say', talk, '<b></b><span></span>'), offers = make('div', 'offers', talk)
  const prompt = make('button', 'prompt', offers, '<kbd>E</kbd><span></span>'), use = make('button', 'use', offers, '<kbd>Q</kbd><span></span>')
  const duck = make('button', 'duck', offers, '<kbd>C</kbd><span></span>'), aim = make('div', 'aim', hud)
  const note = make('button', 'note', hud)
  say.setAttribute('aria-live', 'polite'); prompt.setAttribute('aria-live', 'polite')
  aim.hidden = duck.hidden = goalBox.hidden = say.hidden = prompt.hidden = use.hidden = note.hidden = true
  const list = document.querySelector<HTMLElement>('#quests')!
  const all: Quest[] = []

  // A button is its key, for as long as it's held.
  const hold = (button: HTMLButtonElement, code: number, drag = 0) => {
    let down = false, x = 0, y = 0
    const press = () => { if (!down && playing()) { down = true; send(1, code, 0, 0) } }
    const release = () => { if (down) { down = false; send(2, code, 0, 0) } }
    button.addEventListener('pointerdown', e => { e.preventDefault(); try { button.setPointerCapture(e.pointerId) } catch { /* gone */ } x = e.clientX; y = e.clientY; press() })
    // Held, it can be dragged to look: one thumb draws back and aims.
    if (drag) button.addEventListener('pointermove', e => {
      if (!down || e.pointerType === 'mouse' && document.pointerLockElement) return
      send(3, 0, (e.clientX - x) * drag, (e.clientY - y) * drag)
      x = e.clientX; y = e.clientY
    })
    for (const type of ['pointerup', 'pointercancel', 'lostpointercapture'] as const) button.addEventListener(type, release)
    button.addEventListener('click', e => { if (e.detail === 0) { press(); release() } })
  }
  hold(prompt, ACT); hold(use, USE, AIM); hold(duck, DUCK); hold(quit, LEAVE)
  // With the mouse caught by the city, a click uses what's in the hand.
  let clicking = false
  addEventListener('mousedown', e => { if (document.pointerLockElement && e.button === 0 && !use.hidden && playing()) { clicking = true; send(1, USE, 0, 0) } })
  addEventListener('mouseup', () => { if (clicking) { clicking = false; send(2, USE, 0, 0) } })

  // ---- The note ----
  let written = '', shut = 0
  const showNote = (seconds: number) => {
    if (!written) return
    clearTimeout(shut)
    note.classList.add('up')
    if (seconds) shut = window.setTimeout(hideNote, seconds * 1000)
  }
  const hideNote = () => { clearTimeout(shut); note.classList.remove('up') }
  const toggleNote = () => note.classList.contains('up') ? hideNote() : showNote(0)
  note.addEventListener('click', hideNote)
  goal.addEventListener('click', toggleNote)
  let struckBefore = 0
  const drawNote = (lines: string[], struck: number, sign: string) => {
    const fresh = written !== lines.join('|')
    written = lines.join('|')
    // While a note is written the pen takes about three seconds over it; after that only new strikes are drawn.
    const paths: string[] = []
    let y = 34, n = 0
    const seed = [...written].reduce((s, c) => (s * 31 + c.charCodeAt(0)) >>> 0, 7) % 997
    const ink = (strokes: string[], kind = '') => {
      for (const d of strokes) paths.push(`<path d="${d}"${kind ? ` class="${kind}"` : ''} pathLength="1" style="--n:${n++}"/>`)
    }
    lines.forEach((line, k) => {
      const [what, whom] = line.split(/, (.*)/)
      const top = write(what + (whom ? ',' : ''), 24, y, 0.88, seed + k)
      ink(top.strokes)
      const done = struck >> k & 1
      const line2 = whom ? write(whom, 48, y + 21, 0.72, seed + k + 40) : undefined
      if (line2) ink(line2.strokes, 'low')
      if (done) paths.push(`<path d="${strike(24, y - 5, top.width, seed + k)}" class="${struckBefore >> k & 1 && !fresh ? 'struck' : 'struck new'}" pathLength="1"/>`)
      y += whom ? 48 : 32
    })
    if (sign) ink(write(sign, 214, y + 4, 1.05, seed + 90).strokes)
    const tall = y + 26
    note.innerHTML = `<svg viewBox="0 0 320 ${tall}" style="--all:${n}" aria-hidden="true"><path class="paper" d="M3 5 L82 2.5 L170 4 L262 2 L317 4 L318 ${tall * .4} L316.5 ${tall - 4} L210 ${tall - 2.5} L120 ${tall - 5} L4 ${tall - 3} L2.5 ${tall * .55}Z"/><path class="fold" d="M3 ${(tall * .5).toFixed(1)}H317"/>${paths.join('')}</svg>`
    note.setAttribute('aria-label', `A note: ${lines.map((l, k) => l + (struck >> k & 1 ? ' (done)' : '')).join('; ')}. ${sign}`)
    note.classList.toggle('writing', fresh)
    note.hidden = false
    struckBefore = struck
  }

  // ---- The list ----
  const redraw = () => {
    list.replaceChildren()
    let small = false
    all.forEach((q, k) => {
      // The small ones are met by chance: they're listed, under a line of their own, once they have been.
      if (k >= SMALL && !q.met) return
      if (k >= SMALL && !small) { small = true; make('h3', '', list, 'Small things').className = 'small-things' }
      const row = make('div', '', list)
      row.className = 'quest'
      const words = make('div', '', row, '<b></b><span></span><i></i>')
      words.children[0].textContent = q.name
      words.children[1].textContent = `${q.place}. ${q.about}.`
      words.children[2].textContent = q.progress
      const there = make('button', '', row, 'Take me there')
      there.addEventListener('click', () => go({ name: q.place, x: q.x, z: q.z, yaw: q.yaw }))
      if (q.active) {
        const stop = make('button', '', row, 'Leave')
        stop.className = 'plain'
        stop.addEventListener('click', () => { leave(k); q.active = false; redraw() })
      }
    })
  }

  const words = (el: HTMLElement, text: string) => { el.hidden = !text; if (text) el.querySelector('span')!.textContent = text }
  let quiet = 0, over = 0
  const shown = { prompt: '', use: '', duck: '', aim: '', goal: '', say: '', note: '' }
  return {
    // A line from the engine that isn't ours to know: no.
    show(key: string, value: string) {
      if (key in shown) shown[key as keyof typeof shown] = value
      const f = value.split('|')
      switch (key) {
        case 'prompt': words(prompt, value); break
        case 'use': words(use, value); break
        case 'duck': words(duck, value); break
        case 'aim':
          aim.hidden = !value
          aim.style.setProperty('--k', String(Number(value) / 10))
          break
        case 'goal':
          goalBox.hidden = !value
          goal.textContent = value
          document.body.classList.toggle('errand', !!value)
          goalKeys.innerHTML = `${written ? '<kbd>L</kbd> list ' : ''}<kbd>X</kbd> leave`
          goalBox.classList.remove('quiet')
          clearTimeout(quiet)
          quiet = window.setTimeout(() => goalBox.classList.add('quiet'), 14000)
          break
        case 'say':
          clearTimeout(over)
          say.hidden = !value
          say.children[0].textContent = f[0]
          say.children[1].textContent = f[1] ?? ''
          say.classList.toggle('nobody', !f[0])
          break
        case 'note':
          if (!value) { hideNote(); written = ''; struckBefore = 0; note.hidden = true; break }
          drawNote(f.slice(3), Number(f[1]), f[2])
          if (Number(f[0])) showNote(Number(f[0]))
          break
        case 'keep': saveQuests(value); break
        case 'quest':
          all[Number(f[0])] = { name: f[1], place: f[2], about: f[3], x: Number(f[4]), z: Number(f[5]), yaw: Number(f[6]), active: f[7] === '1', progress: f[8] ?? '', met: f[9] !== '0' }
          redraw()
          break
      }
    },
    /** A word from the page itself, unless somebody's speaking. */
    aside(text: string) {
      if (shown.say) return
      clearTimeout(over)
      say.hidden = false
      say.children[0].textContent = ''
      say.children[1].textContent = text
      say.classList.add('nobody')
      over = window.setTimeout(() => { say.hidden = true }, 5000)
    },
    // L looks at the note.
    key(code: string) { if (code === 'KeyL') toggleNote() },
    /** Those one may know of, as the list has them (for the map). */
    known: () => all.filter((q, k) => q && (k < SMALL || q.met)),
    state: () => ({ ...shown, aside: !shown.say && !say.hidden ? say.children[1].textContent : '', noteUp: note.classList.contains('up'), quests: all.filter(Boolean).map(q => ({ ...q })) }),
  }
}
