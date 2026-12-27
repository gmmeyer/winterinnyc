// Keys, mouse and touch for the engine, and what it shows on the page.
import type { Sound } from './sound'
// Input kinds: 1 key down, 2 key up, 3 look (pixels), 4 stick (-1..1), 5 wheel, 6 button (named by code), 7 pointer lock (x 0/1)
type Setup = { tier: string; tiers: string[]; sound: Sound; send: (kind: number, code: number, x: number, y: number) => void }
// Physical keys by number: letters are their capital's character code.
const KEYS: Record<string, number> = { Space: 32, ShiftLeft: 16, ShiftRight: 16, ControlLeft: 17, ArrowUp: 87, ArrowLeft: 65, ArrowDown: 83, ArrowRight: 68, Escape: 27, Tab: 9 }
const codeOf = (e: KeyboardEvent) => KEYS[e.code] ?? (e.code.startsWith('Key') ? e.code.charCodeAt(3) : e.code.startsWith('Digit') ? e.code.charCodeAt(5) : 0)

export function makePage(hud: HTMLElement, canvas: HTMLCanvasElement, { send }: Setup) {
  const debug = document.createElement('pre')
  debug.style.cssText = 'position:absolute;left:12px;top:8px;margin:0;font:12px/1.35 ui-monospace,monospace'
  addEventListener('keydown', e => { const c = codeOf(e); if (c && !e.metaKey) { if (!e.repeat) send(1, c, 0, 0); e.preventDefault() } })
  addEventListener('keyup', e => { const c = codeOf(e); if (c) send(2, c, 0, 0) })
  addEventListener('blur', () => { for (const c of [87, 65, 83, 68, 16, 32]) send(2, c, 0, 0) })
  canvas.addEventListener('click', () => { if (matchMedia('(pointer: fine)').matches) canvas.requestPointerLock?.() })
  document.addEventListener('pointerlockchange', () => send(7, 0, document.pointerLockElement ? 1 : 0, 0))
  addEventListener('mousemove', e => { if (document.pointerLockElement) send(3, 0, e.movementX, e.movementY) })
  addEventListener('wheel', e => send(5, 0, 0, Math.sign(e.deltaY)), { passive: true })
  return {
    show(_line: string) {},
    start() {},
    stats(report: object) { if (!debug.isConnected) hud.append(debug); debug.textContent = JSON.stringify(report, null, 1) },
  }
}
