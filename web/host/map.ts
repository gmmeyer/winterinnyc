// The map: M, the button, or the settings open it. This is the small part that's always here: opening and closing, and the quiet hint of
// the way one chose. The sheet itself (map/sheet.ts, its CSS and map/map.bin) is fetched the first time it's unfolded.
import type { Sheet } from './map/sheet'
import type { Spot } from './where'

/** What the game last said of where one is. below: in the subway (the place is the street above). */
export type Here = { x: number; z: number; yaw: number; hour: number; mode: string; below: boolean }
/** A quest one may know of: quests.ts has the rule. */
export type Known = { name: string; place: string; about: string; x: number; z: number; yaw: number; active: boolean; progress: string }
/** near: how close is there, in meters. */
export type Way = { name: string; x: number; z: number; near?: number }
type Setup = {
  hud: HTMLElement; base: string; may: () => boolean; before: () => void; after: () => void
  /** Travel as the settings' list does it. */
  go: (spot: Spot) => void
  known: () => Known[]; goal: () => string
}
const ARRIVED = 18   // m

export function miles(meters: number) {
  const m = meters / 1609.34
  return m < 0.095 ? `${Math.max(10, Math.round(meters * 3.281 / 50) * 50)} ft` : `${m.toFixed(m < 9.95 ? 1 : 0)} mi`
}

export function makeMap({ hud, base, may, before, after, go, known, goal }: Setup) {
  const dialog = document.querySelector<HTMLDialogElement>('#map')!, body = dialog.querySelector<HTMLElement>('#map-body')!
  const status = dialog.querySelector<HTMLElement>('#map-status')!
  const here: Here = { x: 0, z: 0, yaw: 0, hour: 12, mode: 'walk', below: false }
  let sheet: Sheet | undefined, loading: Promise<void> | undefined, openedAt = 0, bike: Way | undefined, way: Way | undefined

  // ---- The way one chose ----
  const hint = document.createElement('button')
  hint.type = 'button'; hint.id = 'way'; hint.hidden = true
  hint.innerHTML = '<svg viewBox="0 0 24 24" width="24" height="24" aria-hidden="true"><path d="M12 3 L19 20 L12 16 L5 20Z"/></svg><span></span>'
  hud.append(hint)
  const arrow = hint.querySelector('svg')!, words = hint.querySelector('span')!
  let turned = 0
  const point = () => {
    hint.hidden = !way || here.below || here.mode === 'seat'
    if (!way || hint.hidden) return
    const dx = way.x - here.x, dz = way.z - here.z, far = Math.hypot(dx, dz)
    if (far < (way.near ?? ARRIVED)) { show_way(undefined); return }
    const to = Math.atan2(dx, -dz) * 180 / Math.PI + here.yaw
    turned += ((to - turned) % 360 + 540) % 360 - 180   // the short way round
    arrow.style.rotate = `${turned}deg`
    const text = `${way.name}, ${miles(far)}`
    if (words.textContent !== text) { words.textContent = text; hint.setAttribute('aria-label', `The way to ${text}. Stop showing it`) }
  }
  function show_way(to: Way | undefined) { way = to; point(); if (dialog.open) sheet?.refresh() }
  hint.addEventListener('click', () => show_way(undefined))

  // ---- Unfolding it ----
  const load = () => loading ??= import('./map/sheet').then(async m => {
    sheet = await m.makeSheet(body, {
      base, here, known, goal, bike: () => bike, way: () => way,
      travel: spot => { way = undefined; point(); close(); go(spot) },
      show: to => { show_way(to); close() },
      forget: () => show_way(undefined),
    })
    status.hidden = true
    if (dialog.open) sheet.open()
  }).catch(error => {
    console.warn(error)
    loading = undefined   // the next time one opens it, perhaps
    status.textContent = "The map won't unfold just now. Close it and try again."
  })
  function open() {
    if (dialog.open || !may()) return
    before()
    openedAt = performance.now()
    dialog.showModal()
    if (sheet) sheet.open()
    else { status.hidden = false; status.textContent = 'Unfolding the map'; load() }
  }
  const close = () => { if (dialog.open) dialog.close() }
  dialog.addEventListener('close', () => { sheet?.closed(); after() })
  // (The Esc that freed the mouse mustn't also fold it up.)
  dialog.addEventListener('cancel', e => { if (performance.now() - openedAt < 200) e.preventDefault() })
  dialog.addEventListener('click', e => { if (e.target === dialog) close() })
  dialog.querySelector('#map-close')!.addEventListener('click', close)
  dialog.addEventListener('keydown', e => {
    e.stopPropagation()
    if (e.metaKey || e.ctrlKey || e.altKey) return
    if (e.code === 'KeyM') { if (!e.repeat) close(); e.preventDefault() } else sheet?.key(e)
  })

  return {
    open, close,
    isOpen: () => dialog.open,
    /** Four times a second. */
    tell(now: Here) {
      Object.assign(here, now)
      if (way) point()
      if (dialog.open) sheet?.moved()
    },
    /** "x,z" of one's own bike, or nothing. */
    bike(value: string) {
      const [x, z] = value.split(',').map(Number)
      bike = value ? { name: 'Your bike', x, z } : undefined
    },
    state: () => ({ open: dialog.open, ready: !!sheet, way: way && { ...way }, hint: hint.hidden ? '' : words.textContent!, turned, bike: bike && { ...bike }, ...sheet?.state() }),
  }
}
