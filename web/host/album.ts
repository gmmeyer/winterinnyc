// The album: a scrapbook with a place for every stamp (stamps.ts) and the photographs one has taken. The engine says which are earned and when
// (blood/album.blood); this shows them. J opens it, or the settings, or the real book on the parlor's table.
import { dayOf, stampPicture, STAMPS } from './stamps'
import { write } from './handwriting'
import { savedPhotos, type Photo } from './prefs'

type Setup = { hud: HTMLElement; before: () => void; after: () => void; may: () => boolean }
/** A page: what's written on top, and which stamps have their place on it. */
const PAGES: [string, number[]][] = [
  ['Things to do', [0, 1, 2, 3, 4, 5, 6, 7]], ['Small things', [8, 9, 10, 11, 12, 13, 14, 15]],
  ['Long walks', [16, 17, 18, 19, 20, 21, 22, 23]], ['Hours and weather', [24, 25, 26, 27, 28, 29, 30]],
  ['Up top', [44, 45, 46, 47]], ['On the street', [51, 31, 32, 33, 35, 36, 37]], ['Under the street', [34, 48, 49, 50]], ['Never mind these', [38, 39, 40, 41, 42, 43]],
]
const NUMBERS = ['No', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen']
const date = (day: number) => day > 1 ? dayOf(day).toLocaleDateString('en-US', { timeZone: 'UTC', weekday: 'long', month: 'long', day: 'numeric', year: 'numeric' }) : 'Before there was an album'
const el = (tag: string, className: string, parent: Element, html = '') => { const e = document.createElement(tag); e.className = className; e.innerHTML = html; parent.append(e); return e as HTMLElement }
const text = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;')
/** Written with the white pencil. */
const penned = (words: string, size: number, seed: number) => {
  const w = write(words, 4, 24 * size, size, seed)
  return `<svg class="pencil" viewBox="0 0 ${Math.ceil(w.width + 10)} ${Math.ceil(34 * size)}" style="width:${Math.ceil(w.width + 10)}px" aria-hidden="true">${w.strokes.map(d => `<path d="${d}"/>`).join('')}</svg>`
}

export function makeAlbum({ hud, before, after, may }: Setup) {
  const book = document.querySelector<HTMLDialogElement>('#album')!, leaves = book.querySelector<HTMLElement>('#leaves')!
  const count = book.querySelector<HTMLElement>('#album-count')!, back = book.querySelector<HTMLButtonElement>('#album-back')!, on = book.querySelector<HTMLButtonElement>('#album-on')!
  const close_up = book.querySelector<HTMLElement>('#close-up')!
  const line = document.createElement('button')
  line.id = 'stamped'; line.type = 'button'; line.hidden = true; line.setAttribute('aria-live', 'polite')
  hud.append(line)
  let days: number[] = [], far = new Map<number, [number, number]>(), drawn = '', fade = 0, openedAt = 0, latest = -1
  const has = (k: number) => !!days[k]
  const got = () => STAMPS.filter((_, k) => has(k)).length

  // ---- The pages ----
  function draw() {
    const photos = savedPhotos(), now = JSON.stringify([days, [...far], photos.map(p => p.day + p.src.length)])
    count.textContent = `${got()} of ${STAMPS.length} stamps`
    if (now === drawn) return
    drawn = now
    const at = leaves.scrollLeft
    leaves.replaceChildren()
    PAGES.forEach(([title, stamps], n) => {
      const page = el('section', 'leaf', leaves, `<h3 aria-label="${title}">${penned(title, .92, n + 3)}</h3>`), places = el('ul', 'places', page)
      const secret = title === 'Never mind these'
      for (const k of stamps) {
        const s = STAMPS[k], place = el('li', has(k) ? 'got' : 'empty', places)
        if (has(k)) {
          const b = el('button', 'show', place, `${stampPicture(k, days[k])}<span><b>${text(s.title)}</b>${text(s.line)}</span>`) as HTMLButtonElement
          b.type = 'button'
          b.style.setProperty('--lean', `${((k * 37) % 11 - 5) * .32}deg`)
          b.addEventListener('click', () => look(k, b))
        } else {
          const f = far.get(k)
          place.innerHTML = `<div class="frame" aria-hidden="true">${secret ? penned('?', 1.5, k) : ''}</div><span>${secret ? 'Something, somewhere.' : text(s.hint)}${f && f[0] ? `<i>${f[0]} of ${f[1]}</i>` : ''}</span>`
        }
      }
    })
    // Photographs: the newest large, those before it small on the page after.
    const first = el('section', 'leaf photos', leaves, `<h3 aria-label="Photographs">${penned('Photographs', .92, 17)}</h3>`)
    if (photos.length) print(photos[0], first, 0)
    else el('p', 'blank', first, 'Room here for a picture, once somebody asks you to take one.')
    const last = el('section', 'leaf photos small', leaves)
    photos.slice(1).forEach((p, k) => print(p, last, k + 1))
    // The book closes on a right-hand page, whatever has been added.
    const end = leaves.children.length % 2 ? el('section', 'leaf', leaves) : last
    el('p', 'blank', end, got() === STAMPS.length ? 'That was all of them. The city will still be there tomorrow.' : `${NUMBERS[STAMPS.length - got()] ?? STAMPS.length - got()} still to find. No hurry; it is winter until it isn't.`)
    leaves.scrollLeft = at
  }
  const print = (p: Photo, page: Element, k: number) => {
    const f = el('figure', 'print', page)
    f.style.setProperty('--lean', `${[-1.4, 1.8, -2.2][k % 3]}deg`)
    const img = document.createElement('img')
    img.src = p.src; img.alt = 'The family by the big tree, as you took them'
    f.append(img)
    el('i', 'corners', f)
    el('figcaption', '', page, `${penned('The Okafors, by the big tree', k ? .5 : .68, 5 + k)}<span>${date(p.day)}</span>`)
  }

  // ---- One stamp, held up to the light ----
  let from: HTMLElement | undefined
  function look(k: number, button: HTMLElement) {
    const s = STAMPS[k]
    from = button
    close_up.innerHTML = `${stampPicture(k, days[k])}<div><h4>${text(s.title)}</h4><p>${text(s.line)}</p><p class="when">${date(days[k])}</p><button type="button">Back to the page</button></div>`
    close_up.hidden = false
    close_up.querySelector('button')!.focus()
  }
  const put_back = () => { if (close_up.hidden) return false; close_up.hidden = true; from?.focus(); return true }
  close_up.addEventListener('click', put_back)

  // ---- Turning them ----
  const wide = () => leaves.clientWidth
  const turn = (by: number) => {
    const to = Math.round(leaves.scrollLeft / wide()) + by
    leaves.scrollTo({ left: to * wide(), behavior: matchMedia('(prefers-reduced-motion:reduce)').matches ? 'auto' : 'smooth' })
  }
  const ends = () => { back.disabled = leaves.scrollLeft < 8; on.disabled = leaves.scrollLeft > leaves.scrollWidth - wide() - 8 }
  leaves.addEventListener('scroll', ends, { passive: true })
  addEventListener('resize', () => { if (book.open) ends() })
  back.addEventListener('click', () => turn(-1)); on.addEventListener('click', () => turn(1))

  function open(stamp = -1) {
    if (book.open || !may()) return
    before()
    openedAt = performance.now()
    draw()
    line.hidden = true
    book.showModal()
    if (stamp >= 0) {
      const n = PAGES.findIndex(p => p[1].includes(stamp)), leaf = leaves.children[n] as HTMLElement
      leaves.scrollLeft = Math.floor((leaf.offsetLeft - leaves.offsetLeft) / wide() + .01) * wide()
    }
    ends()
    book.querySelector<HTMLButtonElement>('#album-close')!.focus()
  }
  const close = () => { if (book.open) book.close() }
  book.addEventListener('close', () => { close_up.hidden = true; after() })
  book.addEventListener('cancel', e => { if (put_back() || performance.now() - openedAt < 200) e.preventDefault() })
  book.addEventListener('click', e => { if (e.target === book) close() })
  book.querySelector('#album-close')!.addEventListener('click', close)
  book.addEventListener('keydown', e => {
    if (e.code === 'KeyJ' && !e.repeat) { close(); e.preventDefault() }
    if (e.code === 'ArrowLeft' || e.code === 'PageUp') { turn(-1); e.preventDefault() }
    if (e.code === 'ArrowRight' || e.code === 'PageDown') { turn(1); e.preventDefault() }
    e.stopPropagation()
  })
  line.addEventListener('click', () => open(latest))

  return {
    open, close,
    isOpen: () => book.open,
    /** "day,day,...|stamp:done:of,...": all there is to know. */
    tell(value: string) {
      const [a, b = ''] = value.split('|')
      days = a.split(',').map(Number)
      far = new Map(b.split(',').filter(Boolean).map(f => { const [k, done, of] = f.split(':').map(Number); return [k, [done, of]] }))
      if (book.open) draw()
    },
    /** One quiet line for something new. */
    stamped(value: string) {
      const [what, many] = value.split('|'), k = Number(what)
      latest = Number.isFinite(k) ? k : -1
      line.innerHTML = latest >= 0 ? `${stampPicture(k, 0)}<span>New in your album: <b>${text(STAMPS[k].title)}</b></span>`
        : `<span>${what === 'all' ? `Your album has ${many === '1' ? 'a stamp' : `${NUMBERS[Number(many)]?.toLowerCase() ?? many} stamps`} in it already` : `${NUMBERS[Number(many)] ?? many} new stamps in your album`}</span>`
      line.hidden = false
      line.classList.remove('quiet')
      clearTimeout(fade)
      fade = window.setTimeout(() => { line.classList.add('quiet'); fade = window.setTimeout(() => { line.hidden = true }, 1500) }, 5600)
    },
    state: () => ({ days: [...days], got: got(), of: STAMPS.length, open: book.open, line: line.hidden || line.classList.contains('quiet') ? '' : line.textContent!, far: Object.fromEntries(far) }),
  }
}
