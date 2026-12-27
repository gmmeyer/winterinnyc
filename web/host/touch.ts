// Thumbs: a walk stick wherever the left one lands, the right one drags to look; buttons for the rest.
type Send = (kind: number, code: number, x: number, y: number) => void
const REACH = 56      // the stick's throw (CSS px)
const LOOK = 3        // a finger's pixel turns as far as this many of a mouse's
// (The Bike button always means the bike; E also does whatever is offered.)
const BIKE = 197, V = 86, SHIFT = 16, SPACE = 32

export function makeTouch(canvas: HTMLCanvasElement, send: Send, playing: () => boolean, onView: () => void) {
  const stick = document.querySelector<HTMLElement>('#stick')!, knob = document.querySelector<HTMLElement>('#knob')!
  let walk: { id: number; x: number; y: number } | undefined
  const looks = new Map<number, { x: number; y: number }>()

  const still = () => {
    walk = undefined
    stick.classList.remove('held')
    stick.style.left = stick.style.top = knob.style.translate = ''
    send(4, 0, 0, 0)
  }
  const walkTo = (x: number, y: number) => {
    let dx = x - walk!.x, dy = y - walk!.y
    const far = Math.hypot(dx, dy)
    if (far > REACH) { dx *= REACH / far; dy *= REACH / far }
    knob.style.translate = `${dx}px ${dy}px`
    send(4, 0, Math.abs(dx) < 6 ? 0 : dx / REACH, Math.abs(dy) < 6 ? 0 : -dy / REACH)
  }

  canvas.addEventListener('pointerdown', e => {
    if (e.pointerType === 'mouse' || !playing()) return
    try { canvas.setPointerCapture(e.pointerId) } catch { /* the pointer's already gone */ }
    if (!walk && e.clientX < innerWidth * 0.45) {
      walk = { id: e.pointerId, x: e.clientX, y: e.clientY }
      stick.style.left = `${e.clientX}px`; stick.style.top = `${e.clientY}px`
      stick.classList.add('held')
    } else looks.set(e.pointerId, { x: e.clientX, y: e.clientY })
  })
  canvas.addEventListener('pointermove', e => {
    if (walk?.id === e.pointerId) return walkTo(e.clientX, e.clientY)
    const at = looks.get(e.pointerId)
    if (!at) return
    send(3, 0, (e.clientX - at.x) * LOOK, (e.clientY - at.y) * LOOK)
    at.x = e.clientX; at.y = e.clientY
  })
  const lift = (e: PointerEvent) => {
    if (walk?.id === e.pointerId) still()
    looks.delete(e.pointerId)
  }
  for (const type of ['pointerup', 'pointercancel', 'lostpointercapture'] as const) canvas.addEventListener(type, lift)

  // A button holds its key down while it's touched; a key pressed from the keyboard (Enter on the button) taps it.
  const hold = (id: string, code: number, also?: () => void) => {
    const button = document.querySelector<HTMLButtonElement>(id)!
    let down = false
    const press = () => { if (!down && playing()) { down = true; send(1, code, 0, 0); also?.() } }
    const release = () => { if (down) { down = false; send(2, code, 0, 0) } }
    button.addEventListener('pointerdown', e => { e.preventDefault(); try { button.setPointerCapture(e.pointerId) } catch { /* gone */ } press() })
    for (const type of ['pointerup', 'pointercancel', 'lostpointercapture'] as const) button.addEventListener(type, release)
    button.addEventListener('click', e => { if (e.detail === 0) { press(); release() } })
  }
  hold('#b-jump', SPACE)
  hold('#b-bike', BIKE)
  hold('#b-view', V, onView)

  // Run is a switch: one thumb is already busy walking.
  const run = document.querySelector<HTMLButtonElement>('#b-run')!
  let running = false
  const setRun = (on: boolean) => {
    if (on === running) return
    running = on
    run.setAttribute('aria-pressed', String(on))
    send(on ? 1 : 2, SHIFT, 0, 0)
  }
  run.addEventListener('pointerdown', e => { e.preventDefault(); setRun(!running) })
  run.addEventListener('click', e => { if (e.detail === 0) setRun(!running) })

  return { release: () => { still(); looks.clear(); setRun(false) } }
}
