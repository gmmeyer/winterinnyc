// The map itself: a sheet printed in green and blue, with what's one's own written on it by hand. The shapes, the streets' names, the subway
// and the bike stations are map.bin (tools/winter/make_map.py); famous places are where.ts's, quests what quests.ts says one may know of.
// Turned as the streets are, so uptown is up: u runs east across the island, v down it (m).
import file from './map.bin?url'
import './sheet.css'
import { get } from '../net'
import { atHome, Corners, PLACES, type Spot } from '../where'
import { write } from '../handwriting'
import { miles, type Here, type Known, type Way } from '../map'
import { BIKE, FIR, HOUSE, PICTURES, RING, STAR } from './pictures'

type Setup = {
  base: string; here: Here; known: () => Known[]; goal: () => string; bike: () => Way | undefined; way: () => Way | undefined
  travel: (spot: Spot) => void; show: (to: Way) => void; forget: () => void
}
type Stop = { name: string; line: '2' | 'Q'; x: number; z: number; go: [number, number, number] }
type Head = {
  unit: number; sheet: [number, number, number, number]; layers: [string, number, number][]
  streets: [string, number, number[]][]; ways: Record<string, number[]>; stops: Stop[]; stations: [number, number, number, number][]
  quarters: [string, number, number, number][]; greens: [string, number, number, number][]; waters: [string, number, number, number][]
  beyond: [string, number, number][]; bridges: [string, number, number, number, number][]
}
type Shapes = { path: Path2D; box: [number, number, number, number] }[]
type Kind = 'home' | 'place' | 'quest' | 'small' | 'stop' | 'bike' | 'station' | 'spot'
/** Something on the map one can choose. spot: where "Take me there" goes. */
type Mark = { id: string; kind: Kind; name: string; about: string; more?: string; x: number; z: number; u: number; v: number; spot?: Spot; active?: boolean; line?: string }
type Box = [number, number, number, number]

const TURN = 29 * Math.PI / 180, COS = Math.cos(TURN), SIN = Math.sin(TURN)
const turned = (x: number, z: number): [number, number] => [x * COS + z * SIN, -x * SIN + z * COS]
const back = (u: number, v: number): [number, number] => [u * COS - v * SIN, u * SIN + v * COS]
const INK = { water: '#b5cad5', shore: '#93b2c2', far: '#dfe6e6', lawn: '#d3dfd7', street: '#b9c9d2', shade: '#9fb3bf', snow: '#fbfcfa', park: '#d2e2d6', tree: '#7ea68f', ice: '#e4eff4', deck: '#a9bbc6',
  sign: '#0a5b41', slate: '#33495a', quarter: '#7c2a2c', river: '#4f7d96', pen: '#27365c', pencil: '#b3352d', red: '#c0392f', yellow: '#efbd35', bikes: '#2c6d9e' }
const FACE = '"Avenir Next Condensed",Bahnschrift,"Roboto Condensed",sans-serif-condensed,"Arial Narrow",system-ui,sans-serif'
// ICONS: from this near bike stations are little pictures, not dots.
const CELL = 1500, NEAREST = 1.9, ICONS = 0.75
const LINES = { '2': INK.red, Q: INK.yellow }
// Where a famous place itself is, when the spot one's taken to only looks at it (where.ts), and how near its middle one is there, in meters.
const ITSELF: Record<string, [x: number, z: number, near: number]> = {
  'Times Square': [0, 0, 40], 'Rockefeller Center': [574, -78, 40], 'Bryant Park': [165, 471.5, 40], 'Grand Central': [698, 585, 90],
  'Empire State Building': [-13, 1062, 80], Flatiron: [-354, 1881, 45], 'Washington Square': [-981, 2972, 25], 'Union Square': [-450, 2530, 30],
  'Columbus Circle': [375, -1160, 40], 'Bethesda Fountain': [1236, -1810, 25], 'Wollman Rink': [932, -1094, 45], 'Gracie Mansion': [3587, -2014, 35],
  'Wall Street': [-2174, 5676, 60],
}
const el = <K extends keyof HTMLElementTagNameMap>(tag: K, className: string, parent?: Element, text = '') => {
  const e = document.createElement(tag)
  e.className = className
  if (text) e.textContent = text
  if (e instanceof HTMLButtonElement) e.type = 'button'
  parent?.append(e)
  return e
}

// ---- Reading map.bin ----
async function load(): Promise<{ head: Head; layers: Record<string, Shapes>; firs: number[] }> {
  let raw = await (await get(file)).arrayBuffer()
  const [p, q] = new Uint8Array(raw)
  if (p === 0x1f && q === 0x8b) raw = await new Response(new Blob([raw]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer()
  const bytes = new Uint8Array(raw), size = new DataView(raw).getUint32(0, true)
  const head: Head = JSON.parse(new TextDecoder().decode(bytes.subarray(4, 4 + size)))
  let at = 4 + size
  const numbers = (n: number) => {
    const out = new Int32Array(n)
    for (let k = 0; k < n; k++) { let v = 0, s = 0, b; do { b = bytes[at++]; v |= (b & 127) << s; s += 7 } while (b > 127); out[k] = v }
    return out
  }
  const layers: Record<string, Shapes> = {}, firs: number[] = []
  for (const [name, , rings] of head.layers) {
    const counts = numbers(rings), all = counts.reduce((a, b) => a + b, 0), us = numbers(all), vs = numbers(all)
    const step = (v: number) => v & 1 ? -(v + 1) / 2 : v / 2
    // Blocks and parks by squares of the map, so that only those in sight are drawn. A block's holes follow it.
    const cells = new Map<string, Shapes[number]>()
    let k = 0, u0 = 0, v0 = 0, cell: Shapes[number] | undefined
    for (const n of counts) {
      const ring: number[] = []
      let u = u0, v = v0, area = 0
      for (let j = 0; j < n; j++, k++) {
        u += step(us[k]); v += step(vs[k])
        if (!j) { u0 = u; v0 = v }
        ring.push(u * head.unit, v * head.unit)
      }
      for (let j = 0; j < n; j++) { const m = (j + 1) % n; area += ring[j * 2] * ring[m * 2 + 1] - ring[m * 2] * ring[j * 2 + 1] }
      // (A hole runs the other way round.)
      if (area > 0 === OUTSIDE || !cell) {
        const key = name === 'blocks' || name === 'parks' ? `${Math.floor(ring[0] / CELL)},${Math.floor(ring[1] / CELL)}` : ''
        cell = cells.get(key)
        if (!cell) cells.set(key, cell = { path: new Path2D(), box: [Infinity, Infinity, -Infinity, -Infinity] })
      }
      const b = cell.box
      ring.forEach((c, j) => { if (j & 1) { b[1] = Math.min(b[1], c); b[3] = Math.max(b[3], c); cell!.path.lineTo(ring[j - 1], c) } else if (!j) cell!.path.moveTo(c, ring[1]) })
      cell.path.closePath()
      if (name === 'parks') { plant(ring, firs) }
      for (let j = 0; j < ring.length; j += 2) { b[0] = Math.min(b[0], ring[j]); b[2] = Math.max(b[2], ring[j]) }
    }
    layers[name] = [...cells.values()]
  }
  return { head, layers, firs }
}
const OUTSIDE = false   // (shapely's outer rings run clockwise on a map whose v goes down)

/** Firs here and there in a park: never near its edge, always the same. */
function plant(ring: number[], firs: number[]) {
  let a = Infinity, b = Infinity, c = -Infinity, d = -Infinity
  for (let j = 0; j < ring.length; j += 2) { a = Math.min(a, ring[j]); c = Math.max(c, ring[j]); b = Math.min(b, ring[j + 1]); d = Math.max(d, ring[j + 1]) }
  const inside = (u: number, v: number) => {
    let odd = false
    for (let j = 0, m = ring.length - 2; j < ring.length; m = j, j += 2) {
      if (ring[j + 1] > v !== ring[m + 1] > v && u < (ring[m] - ring[j]) * (v - ring[j + 1]) / (ring[m + 1] - ring[j + 1]) + ring[j]) odd = !odd
    }
    return odd
  }
  for (let i = Math.floor(a / 74); i <= c / 74; i++) for (let j = Math.floor(b / 74); j <= d / 74; j++) {
    const r = (n: number) => { const s = Math.sin(i * 127.1 + j * 311.7 + n * 74.7) * 43758.5; return s - Math.floor(s) }
    if (r(1) > 0.62) continue
    const u = (i + r(2)) * 74, v = (j + r(3)) * 74
    if (inside(u, v) && inside(u - 14, v) && inside(u + 14, v) && inside(u, v - 16) && inside(u, v + 12)) firs.push(u, v, r(4))
  }
}

export async function makeSheet(body: HTMLElement, { base, here, known, goal, bike, way, travel, show, forget }: Setup) {
  const { head, layers, firs } = await load()
  const corners = new Corners(`${base}corners.json`)
  const ink = el('canvas', 'map-ink', body), marks = el('canvas', 'map-marks', body)
  marks.tabIndex = 0
  marks.setAttribute('role', 'application')
  marks.setAttribute('aria-label', 'The map. Arrow keys move it, plus and minus zoom, zero finds you. The list beside it has every place.')
  el('div', 'map-grain', body).setAttribute('aria-hidden', 'true')
  const night = el('div', 'map-night', body)
  night.setAttribute('aria-hidden', 'true')
  const a = ink.getContext('2d')!, b = marks.getContext('2d')!
  const small = matchMedia('(max-width:900px),(max-height:480px)'), calm = matchMedia('(prefers-reduced-motion:reduce)')

  // ---- The cover, folded open: what's on the map, in words ----
  const cover = el('nav', 'map-cover', body)
  cover.setAttribute('aria-label', 'Places on the map')
  const title = el('div', 'map-title', cover)
  title.innerHTML = '<h2>Manhattan</h2><p>in winter, for walkers, riders and skaters</p>'
  const more = el('button', 'map-list-button', title, 'List')
  more.setAttribute('aria-expanded', 'false')
  const list = el('div', 'map-list', cover)
  const tools = el('div', 'map-tools', body)
  const tool = (label: string, html: string, act: () => void) => { const t = el('button', '', tools); t.innerHTML = html; t.setAttribute('aria-label', label); t.addEventListener('click', act); return t }
  const line = (d: string) => `<svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true"><path d="${d}" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>`
  tool('Closer', line('M12 5V19M5 12H19'), () => zoom(1.7))
  tool('Farther', line('M5 12H19'), () => zoom(1 / 1.7))
  tool('Find me', line('M12 3 18.5 20 12 16 5.5 20Z'), () => { choose(undefined); fly(...turned(here.x, here.z), Math.max(view.k, 0.35)) })
  const rose = el('div', 'map-rose', tools)
  rose.setAttribute('aria-hidden', 'true')
  rose.innerHTML = '<svg viewBox="-24 -24 48 48"><circle r="22"/><g transform="rotate(-29)"><path class="n" d="M0-10 4.6 3H-4.6Z"/><path d="M0 16 4.6 3H-4.6Z"/><text y="-11.5" text-anchor="middle">N</text></g></svg>'
  const card = el('section', 'map-card', body)
  card.hidden = true
  card.setAttribute('aria-live', 'polite')

  // ---- What's on it ----
  let all: Mark[] = [], chosen: Mark | undefined
  const mark = (m: Omit<Mark, 'u' | 'v'>): Mark => { const [u, v] = turned(m.x, m.z); return { ...m, u, v } }
  const fixed: Mark[] = [
    ...PLACES.map(p => mark(p.name === 'Home'
      ? { id: 'home', kind: 'home', name: 'Home', about: 'The red door on W 78th Street', x: p.x, z: p.z, spot: p }
      : { id: `place ${p.name}`, kind: 'place', name: p.name, about: '', x: ITSELF[p.name]?.[0] ?? p.x, z: ITSELF[p.name]?.[1] ?? p.z, spot: p })),
    ...head.stops.map(s => mark({ id: `stop ${s.line} ${s.name}`, kind: 'stop', name: s.name, about: `Stairs down to the ${s.line}, the ${s.line === '2' ? 'red' : 'yellow'} line`, x: s.x, z: s.z, line: s.line, spot: { name: s.name, x: s.go[0], z: s.go[1], yaw: s.go[2] } })),
  ]
  const stations = head.stations.map(([x, z, docks, yaw], k) => mark({ id: `station ${k}`, kind: 'station', name: 'Bike station', about: `${docks} docks`, x, z, spot: { name: 'Bike station', x, z, yaw } }))
  /** Where the running quest's line sends one, if it's by the name of something printed here: a subway stop, home, the arch. */
  const sentTo = () => {
    const words = goal()
    if (!words) return undefined
    if (/red door|^Home with/.test(words)) return fixed.find(m => m.kind === 'home')
    const named = fixed.filter(m => m.kind !== 'home' && words.includes(m.name)).sort((p, q) => q.name.length - p.name.length || Math.hypot(p.x - here.x, p.z - here.z) - Math.hypot(q.x - here.x, q.z - here.z))
    return named[0]
  }
  function gather() {
    const own = bike(), on = sentTo()
    all = [
      ...known().map(q => mark({ id: `quest ${q.name}`, kind: q.active && !on ? 'quest' : 'small', name: q.name, about: q.about, more: q.progress, x: q.x, z: q.z, active: q.active && !on, spot: { name: q.place, x: q.x, z: q.z, yaw: q.yaw } })),
      ...fixed.map(m => m === on ? { ...m, active: true } : m),
      ...own ? [mark({ id: 'bike', kind: 'bike', name: 'Your bike', about: 'Where you left it', x: own.x, z: own.z })] : [],
    ]
    if (chosen && chosen.kind !== 'station' && chosen.kind !== 'spot') chosen = all.find(m => m.id === chosen!.id) ?? chosen
  }

  // ---- The view ----
  const view = { u: 0, v: 0, k: 0.45 }   // the middle, and pixels to a meter
  let wide = 0, tall = 0, dpr = 1, shift = 0, asked = 0, flying = 0
  // (The cover lies over the left of the sheet: the middle is that of what's left of it.)
  const px = (u: number) => (u - view.u) * view.k + wide / 2 + shift, py = (v: number) => (v - view.v) * view.k + tall / 2 + lower()
  const lower = () => small.matches ? title.offsetHeight / 2 : 0
  const least = () => Math.min(0.06, (tall - 40) / (head.sheet[3] - head.sheet[1]))
  const rein = () => {
    view.k = Math.min(NEAREST, Math.max(least(), view.k))
    view.u = Math.min(3600, Math.max(-2600, view.u)); view.v = Math.min(7200, Math.max(-14800, view.v))
    if (view.k < 0.045) { const t = Math.min(1, (0.045 - view.k) / Math.max(1e-6, 0.045 - least())); view.v += (-4000 - view.v) * t; view.u += (500 - view.u) * t }
  }
  const redraw = () => { asked ||= requestAnimationFrame(() => { asked = 0; if (body.offsetParent || wide) draw() }) }
  const at = (x: number, y: number): [number, number] => [(x - wide / 2 - shift) / view.k + view.u, (y - tall / 2 - lower()) / view.k + view.v]
  function zoom(by: number, x = wide / 2 + shift, y = tall / 2 + lower()) {
    const [u, v] = at(x, y)
    flying = 0
    view.k *= by; rein()
    view.u = u - (x - wide / 2 - shift) / view.k; view.v = v - (y - tall / 2 - lower()) / view.k
    rein(); redraw()
  }
  function fly(u: number, v: number, k = view.k) {
    if (calm.matches) { Object.assign(view, { u, v, k }); rein(); return redraw() }
    const from = { ...view }, start = flying = performance.now()
    const far = Math.hypot(u - from.u, v - from.v) * Math.min(k, from.k) / Math.max(wide, tall, 1), time = 260 + 420 * Math.min(1, far)
    const step = () => {
      if (flying !== start) return
      const t = Math.min(1, (performance.now() - start) / time), e = t * t * (3 - 2 * t)
      // Up and over, if it's a long way.
      const dip = Math.sin(Math.PI * t) * Math.min(1, Math.max(0, far - 0.8)) * 0.9
      view.u = from.u + (u - from.u) * e; view.v = from.v + (v - from.v) * e; view.k = from.k * (k / from.k) ** e * Math.exp(-dip)
      rein(); draw()
      if (t < 1) requestAnimationFrame(step); else flying = 0
    }
    requestAnimationFrame(step)
  }

  // ---- Printing it ----
  const words = new Map<string, number>()
  const width = (c: CanvasRenderingContext2D, font: string, text: string) => {
    const key = font + text
    let w = words.get(key)
    if (w === undefined) { c.font = font; words.set(key, w = c.measureText(text).width) }
    return w
  }
  let taken: Box[] = []
  const free = (x: Box) => !taken.some(t => x[0] < t[2] && x[2] > t[0] && x[1] < t[3] && x[3] > t[1])
  /** Boxes along a leaning line of words. */
  const along = (x: number, y: number, w: number, h: number, lean: number): Box[] => {
    const n = Math.abs(Math.sin(lean)) < 0.1 || Math.abs(Math.cos(lean)) < 0.1 ? 1 : Math.max(1, Math.ceil(w / h)), out: Box[] = []
    for (let i = 0; i < n; i++) {
      const t = ((i + 0.5) / n - 0.5) * w, cx = x + Math.cos(lean) * t, cy = y + Math.sin(lean) * t
      const hw = (Math.abs(Math.cos(lean)) * w / n + Math.abs(Math.sin(lean)) * h) / 2, hh = (Math.abs(Math.sin(lean)) * w / n + Math.abs(Math.cos(lean)) * h) / 2
      out.push([cx - hw, cy - hh, cx + hw, cy + hh])
    }
    return out
  }
  type Look = { size: number; color: string; halo: string; weight?: number; lean?: number; spread?: number; italic?: boolean; pad?: number; force?: boolean; edge?: number }
  /** Words printed with their middle at (x, y), if there's room; whether there was. */
  function print(text: string, x: number, y: number, look: Look) {
    const font = `${look.italic ? 'italic ' : ''}${look.weight ?? 600} ${look.size}px ${FACE}`, spread = (look.spread ?? 0) * look.size
    const w = width(a, font, text) + spread * (text.length - 1), pad = look.pad ?? 3
    if (x < -w || x > wide + w || y < -w || y > tall + w) return false
    const boxes = along(x, y, w + pad * 2, look.size + pad, look.lean ?? 0)
    if (!look.force && !boxes.every(free)) return false
    taken.push(...boxes)
    a.save()
    a.translate(x, y); a.rotate(look.lean ?? 0)
    a.font = font
    ;(a as any).letterSpacing = `${spread}px`
    a.textAlign = 'left'; a.textBaseline = 'middle'
    a.lineJoin = 'round'; a.lineWidth = look.edge ?? 3.4; a.strokeStyle = look.halo
    a.strokeText(text, -w / 2, 0.5); a.fillStyle = look.color; a.fillText(text, -w / 2, 0.5)
    a.restore()
    return true
  }
  const seen = (s: Shapes, [u0, v0, u1, v1]: Box) => s.filter(({ box: q }) => q[0] < u1 && q[2] > u0 && q[1] < v1 && q[3] > v0)

  let took: number[] = []
  function draw() {
    if (!wide) return
    const began = performance.now()
    const { k } = view, world = (c = a) => c.setTransform(dpr * k, 0, 0, dpr * k, dpr * px(0), dpr * py(0)), page = (c = a) => c.setTransform(dpr, 0, 0, dpr, 0, 0)
    const box: Box = [...at(0, 0), ...at(wide, tall)], [su, sv, eu, ev] = head.sheet
    const fill = (name: string, color: string) => { a.fillStyle = color; for (const s of seen(layers[name], box)) a.fill(s.path, 'evenodd') }
    const stroke = (name: string, color: string, size: number) => { a.strokeStyle = color; a.lineWidth = size / k; for (const s of layers[name]) a.stroke(s.path) }
    page()
    a.clearRect(0, 0, wide, tall)
    // The sheet on the table, its shadow, its white margin and the fine line round the picture.
    const edge: Box = [px(su), py(sv), px(eu), py(ev)], margin = 15
    if (edge[0] > -margin || edge[1] > -margin || edge[2] < wide + margin || edge[3] < tall + margin) {
      a.save(); a.shadowColor = 'rgb(20 30 40 / .45)'; a.shadowBlur = 26 * dpr; a.shadowOffsetY = 8 * dpr
      a.fillStyle = '#f7f8f4'; a.fillRect(edge[0] - margin, edge[1] - margin, edge[2] - edge[0] + margin * 2, edge[3] - edge[1] + margin * 2); a.restore()
      a.strokeStyle = INK.sign; a.lineWidth = 1.2; a.strokeRect(edge[0] - 4, edge[1] - 4, edge[2] - edge[0] + 8, edge[3] - edge[1] + 8)
    }
    a.save()
    a.beginPath(); a.rect(edge[0], edge[1], edge[2] - edge[0], edge[3] - edge[1]); a.clip()
    a.fillStyle = INK.water; a.fillRect(0, 0, wide, tall)
    world()
    a.lineJoin = 'round'
    // Lines in the water along the shore, as engravers drew them.
    const rings = k > 0.6 ? 4 : k > 0.09 ? 3 : 2, gap = Math.min(9, 4 + k * 9)
    for (let r = rings; r > 0; r--) for (const what of ['mainland', 'islands']) {
      stroke(what, `rgb(147 178 194 / ${(0.95 - r * 0.17).toFixed(2)})`, r * gap * 2 + 1.6)
      stroke(what, INK.water, r * gap * 2)
    }
    fill('mainland', INK.far); stroke('mainland', '#9db0ba', 1)
    fill('lawns', INK.lawn)
    fill('islands', INK.street)
    // Blocks lie on the streets like snow: a little shade on one side.
    const lift = Math.min(1.5, k * 3.4)
    if (lift > 0.3) {
      a.setTransform(dpr * k, 0, 0, dpr * k, dpr * (px(0) + lift), dpr * (py(0) + lift * 1.3))
      fill('blocks', INK.shade)
      world()
    }
    fill('blocks', INK.snow)
    fill('parks', INK.park)
    if (k > 0.3) stroke_in('parks', '#b4cdbb')
    fill('ponds', INK.ice)
    a.strokeStyle = INK.shore; a.lineWidth = 1 / k
    for (const s of layers.ponds) a.stroke(s.path)
    stroke('islands', '#7f9cab', k > 0.1 ? 1.3 : 0.9)
    if (k > 0.05) { stroke('decks', '#8ba1ae', 2); fill('decks', k > 0.2 ? '#cdd9df' : INK.deck) }
    else fill('decks', '#8ba1ae')
    // Far out the avenues are drawn as lines, for the streets themselves are too thin to see.
    if (k < 0.12) {
      a.strokeStyle = `rgb(74 104 122 / ${Math.min(0.5, (0.12 - k) * 9).toFixed(2)})`; a.lineWidth = 1 / k
      a.beginPath()
      for (const [, rank, p] of head.streets) if (rank === 1) for (let j = 0; j < p.length; j += 2) j ? a.lineTo(p[j], p[j + 1]) : a.moveTo(p[j], p[j + 1])
      a.stroke()
    }
    page()
    flake(px(-6300), py(-6200), 1500 * k)
    trees(box)
    folds(edge)
    // The two lines.
    for (const [name, p] of Object.entries(head.ways)) {
      a.beginPath()
      for (let j = 0; j < p.length; j += 2) j ? a.lineTo(px(p[j]), py(p[j + 1])) : a.moveTo(px(p[j]), py(p[j + 1]))
      a.lineJoin = a.lineCap = 'round'
      const w = Math.min(5, 2 + k * 6)
      a.globalAlpha = 0.86
      a.strokeStyle = '#fff'; a.lineWidth = w + 2.4; a.stroke()
      a.strokeStyle = LINES[name as '2' | 'Q']; a.lineWidth = w; a.stroke()
      a.globalAlpha = 1
    }
    // Room for what's marked first, then the names round it.
    taken = []
    if (!small.matches) taken.push([0, 0, cover.offsetWidth + 4, tall])
    lay()
    if (k < ICONS) for (const o of laid) if (o.kind === 'station') dot(a, o)
    names(box)
    a.restore()
    draw_marks()
    took = [...took.slice(-29), performance.now() - began]
  }
  function stroke_in(name: string, color: string) { a.strokeStyle = color; a.lineWidth = 1 / view.k; for (const s of seen(layers[name], [...at(0, 0), ...at(wide, tall)])) a.stroke(s.path) }
  const fir = new Path2D(FIR)
  function trees([u0, v0, u1, v1]: Box) {
    const { k } = view
    if (k < 0.13) return
    const some = k > 0.4 ? 1 : k > 0.22 ? 0.5 : 0.22, size = Math.min(1.7, 0.55 + k * 0.9)
    for (let j = 0; j < firs.length; j += 3) {
      const u = firs[j], v = firs[j + 1]
      if (u < u0 || u > u1 || v < v0 || v > v1 || firs[j + 2] > some) continue
      const s = size * (0.75 + firs[j + 2] / some * 0.5) * dpr
      a.setTransform(s, 0, 0, s, dpr * px(u), dpr * py(v))
      a.fillStyle = INK.tree; a.fill(fir)
      a.fillStyle = '#fff'; a.beginPath(); a.moveTo(0, -7); a.lineTo(-3.4, -1.8); a.lineTo(-1.2, -3); a.fill()
    }
    a.setTransform(dpr, 0, 0, dpr, 0, 0)
  }
  /** A snowflake on New Jersey, where there's nothing else to print. */
  function flake(x: number, y: number, r: number) {
    if (r < 12 || x < -r || x > wide + r || y < -r || y > tall + r) return
    a.save()
    a.translate(x, y); a.rotate(-29 * Math.PI / 180)
    a.strokeStyle = '#c3d1d4'; a.lineWidth = Math.max(1, r * 0.028); a.lineCap = 'round'
    a.beginPath()
    for (let i = 0; i < 6; i++) {
      const s = Math.sin(i * Math.PI / 3), c = -Math.cos(i * Math.PI / 3), at = (d: number, side: number): [number, number] => [s * d - c * side, c * d + s * side]
      a.moveTo(0, 0); a.lineTo(...at(r, 0))
      for (const [d, l] of [[0.34, 0.16], [0.56, 0.26], [0.78, 0.15]]) for (const side of [-1, 1]) { a.moveTo(...at(r * d, 0)); a.lineTo(...at(r * (d + l * 0.62), side * r * l)) }
      a.moveTo(...at(r * 0.2, 0)); a.lineTo(s * 0 + (Math.sin((i + 1) * Math.PI / 3)) * r * 0.2, -Math.cos((i + 1) * Math.PI / 3) * r * 0.2)
    }
    a.stroke()
    a.restore()
  }
  /** Where the sheet has been folded: valleys and ridges by turns. */
  function folds([l, t, r, d]: Box) {
    const crease = (x0: number, y0: number, x1: number, y1: number, upright: boolean, ridge: boolean) => {
      const reach = 16, g = upright ? a.createLinearGradient(x0 - reach, 0, x0 + reach, 0) : a.createLinearGradient(0, y0 - reach, 0, y0 + reach)
      const dark = 'rgb(38 58 74 / .11)', light = 'rgb(255 255 255 / .3)'
      g.addColorStop(0, 'rgb(38 58 74 / 0)'); g.addColorStop(0.49, ridge ? light : dark); g.addColorStop(0.51, ridge ? dark : light); g.addColorStop(1, 'rgb(255 255 255 / 0)')
      a.fillStyle = g
      upright ? a.fillRect(x0 - reach, y0, reach * 2, y1 - y0) : a.fillRect(x0, y0 - reach, x1 - x0, reach * 2)
    }
    const across = 7, down = 5
    for (let i = 1; i < across; i++) { const x = l + (r - l) * i / across; if (x > -20 && x < wide + 20) crease(x, Math.max(t, 0), x, Math.min(d, tall), true, i % 2 === 0) }
    for (let i = 1; i < down; i++) { const y = t + (d - t) * i / down; if (y > -20 && y < tall + 20) crease(Math.max(l, 0), y, Math.min(r, wide), y, false, i % 2 === 0) }
  }

  // ---- Names ----
  const upper = (s: string) => s.toUpperCase()
  function names(box: Box) {
    const { k } = view
    if (k > 0.03 && k < 0.5) for (const [name, u, v] of head.beyond) if (!name.includes('Island') || k > 0.1) print(upper(name), px(u), py(v), { size: name.includes('Island') ? 10.5 : Math.min(17, 10 + k * 40), color: '#7a8b95', halo: INK.far, spread: 0.22, weight: 500, edge: 2 })
    for (const [name, lean, u, v] of head.waters) if (Math.abs(lean) > 0 || k > (name === 'Upper Bay' ? 0.04 : 0.2)) print(name, px(u), py(v), { size: Math.min(24, 11 + k * 40), color: INK.river, halo: INK.water, lean: lean * Math.PI / 180, spread: 0.12, italic: true, weight: 500, edge: 2 })
    for (const [name, u0, v0, u1, v1] of head.bridges) if (k > 0.075) {
      let lean = Math.atan2(v1 - v0, u1 - u0)
      if (Math.abs(lean) > Math.PI / 2) lean -= Math.sign(lean) * Math.PI
      print(name, px((u0 + u1) / 2) + Math.sin(lean) * 13, py((v0 + v1) / 2) - Math.cos(lean) * 13, { size: Math.min(15, 10 + k * 8), color: INK.slate, halo: INK.water, lean, italic: true })
    }
    // Neighborhoods, till one is in the middle of them.
    if (k > 0.03 && k < 0.8) for (const large of [1, 2]) for (const [name, rank, u, v] of head.quarters) {
      if (rank !== large || k < (rank === 1 ? 0.03 : 0.11)) continue
      print(upper(name), px(u), py(v), { size: rank === 1 ? Math.min(19, 9.5 + k * 24) : Math.min(14, 9 + k * 9), color: INK.quarter, halo: 'rgb(251 252 250 / .92)', spread: rank === 1 ? 0.16 : 0.1, weight: rank === 1 ? 600 : 500, edge: 4 })
    }
    for (const [name, rank, u, v] of head.greens) if (k > [0, 0.045, 0.13, 0.3][rank]) print(name, px(u), py(v), { size: Math.min(17, [0, 12, 10.5, 10.5][rank] + k * 5), color: '#2f7455', halo: INK.park, italic: true })
    if (k < 0.075) return
    // Streets: the wide ones first, each every so often along it, at places that stay put while one moves the map.
    const often = 2 ** Math.round(Math.log2(430 / k))
    for (const large of [1, 2, 3]) {
      if (k < [0, 0.075, 0.16, 0.3][large]) break
      const size = large === 1 ? Math.min(20, 11 + k * 4.4) : Math.min(17.5, 10 + k * 4), font = `600 ${size}px ${FACE}`
      for (const [name, rank, p] of head.streets) {
        if (rank !== large) continue
        const w = width(a, font, name) + 8
        let all = 0
        const upto = [0]
        for (let j = 2; j < p.length; j += 2) upto.push(all += Math.hypot(p[j] - p[j - 2], p[j + 1] - p[j - 1]))
        if (all * k < w) continue
        const n = Math.max(1, Math.floor(all / often + 0.5)), point = (s: number): [number, number] => {
          let j = 1
          while (j < upto.length - 1 && upto[j] < s) j++
          const t = (s - upto[j - 1]) / (upto[j] - upto[j - 1] || 1)
          return [p[j * 2 - 2] + (p[j * 2] - p[j * 2 - 2]) * t, p[j * 2 - 1] + (p[j * 2 + 1] - p[j * 2 - 1]) * t]
        }
        for (let i = 0; i < n; i++) {
          const s = all * (i + 0.5) / n, [u, v] = point(s)
          if (u < box[0] - 100 || u > box[2] + 100 || v < box[1] - 100 || v > box[3] + 100) continue
          // Straight for as long as the name is?
          const [u0, v0] = point(Math.max(0, s - w / k / 2)), [u1, v1] = point(Math.min(all, s + w / k / 2))
          if (Math.hypot(u - (u0 + u1) / 2, v - (v0 + v1) / 2) * k > 3.5) continue
          let lean = Math.atan2(v1 - v0, u1 - u0)
          if (lean > Math.PI / 2 - 0.02) lean -= Math.PI; else if (lean < -Math.PI / 2 - 0.02) lean += Math.PI
          print(name, px((u0 + u1) / 2), py((v0 + v1) / 2), { size, color: large === 3 ? INK.slate : INK.sign, halo: 'rgb(251 252 250 / .94)', lean, pad: 5 })
        }
      }
    }
  }

  // ---- What's marked on it ----
  type Laid = Mark & { px: number; py: number; r: number; full: boolean; label?: [number, number, 'left' | 'right' | 'center'] }
  let laid: Laid[] = [], dots: Mark[] = []
  const rank = (m: Mark) => m.id === chosen?.id ? 0 : m.active ? 1 : ['home', 'bike', 'place', 'quest', 'small', 'stop', 'station'].indexOf(m.kind) + 2
  const NUDGES = [[0, 0], [1, -.6], [-1, -.6], [1, .6], [-1, .6], [0, -1.2], [0, 1.2], [1.7, 0], [-1.7, 0], [1.6, -1.2], [-1.6, -1.2], [1.6, 1.2], [-1.6, 1.2]]
  const nameFont = (m: Mark) => m.kind === 'place' ? `600 ${view.k > 0.2 ? 15 : 13}px ${FACE}` : `600 12.5px ${FACE}`
  /** Decides what's drawn where: the nearer to one's heart, the sooner it gets its place. */
  function lay() {
    const { k } = view, out: Laid[] = []
    const showing = (x: number, y: number) => x > -30 && y > -30 && x < wide + 30 && y < tall + 30
    const room = (x: number, y: number, r: number) => !out.some(o => o.full && Math.hypot(o.px - x, o.py - y) < (o.r + r) * 0.92)
    const near = k >= 0.3 ? [] : k < 0.12 ? [] : [...stations].sort((p, q) => Math.hypot(p.x - here.x, p.z - here.z) - Math.hypot(q.x - here.x, q.z - here.z)).slice(0, 3)
    const bikes = k >= 0.3 ? stations : near
    for (const m of [...all, ...bikes.filter(s => s.id !== chosen?.id), ...chosen?.kind === 'station' || chosen?.kind === 'spot' ? [chosen] : []].sort((p, q) => rank(p) - rank(q))) {
      const x = px(m.u), y = py(m.v)
      if (!showing(x, y)) continue
      const by = m.kind === 'spot' ? 5 : m.kind === 'station' ? k >= ICONS ? 8.5 : 3.4 : m.kind === 'stop' ? k > 0.12 ? 9 : 5 : m.kind === 'place' ? 17 * Math.min(1, 0.62 + k * 1.2) : m.kind === 'home' ? 13 : m.kind === 'bike' ? 13 : 11 * Math.min(1, 0.7 + k)
      const put = { ...m, px: x, py: y, r: by, full: true }
      if (m.kind === 'station' || m.kind === 'spot') { if (room(x, y, by) || m === chosen) out.push(put); continue }
      const spot = NUDGES.slice(0, k < 0.09 ? 5 : undefined).find(([i, j]) => room(x + i * by * 1.7, y + j * by * 1.7, by))
      // (A stop is where it is; what's written by hand can stand beside its place.)
      if (!spot || (m.kind === 'stop' || m.kind === 'place') && (spot[0] || spot[1]) && m.id !== chosen?.id && k < 0.2) { put.full = false; put.r = 2.5 }
      else { put.px += spot[0] * by * 1.7; put.py += spot[1] * by * 1.7 }
      out.push(put)
    }
    const round = (o: Laid) => o.r + (o.active || o.id === chosen?.id ? 7 : 0)
    for (const o of out) if (o.full && (o.kind !== 'station' || k >= ICONS)) { const q = round(o); taken.push([o.px - q, o.py - q, o.px + q, o.py + q]) }
    const [mx, my] = [px(turned(here.x, here.z)[0]), py(turned(here.x, here.z)[1])]
    taken.push([mx - 13, my - 13, mx + 13, my + 13])
    // Their names, where there's room: under, right, left, over.
    for (const o of out) {
      if (!o.full || o.kind === 'station' || o.kind === 'spot') continue
      const hand = o.kind === 'quest' || o.kind === 'small' || o.kind === 'home' || o.kind === 'bike'
      if (k < (o.active || o.id === chosen?.id || o.kind === 'home' ? 0 : o.kind === 'place' ? 0.05 : o.kind === 'stop' ? 0.24 : o.kind === 'bike' ? 0.1 : 0.4)) continue
      const w = hand ? penned(o.name, o.kind).width : width(b, nameFont(o), o.name), h = hand ? 17 : 15
      for (const [x, y, how] of [[o.px, o.py + round(o) + h / 2 + 1, 'center'], [o.px + round(o) + 4, o.py, 'left'], [o.px - round(o) - 4, o.py, 'right'], [o.px, o.py - round(o) - h / 2 - 1, 'center']] as [number, number, 'left' | 'right' | 'center'][]) {
        const l = how === 'left' ? x : how === 'right' ? x - w : x - w / 2, q: Box = [l - 2, y - h / 2, l + w + 2, y + h / 2]
        if (!free(q) && !(o.id === chosen?.id && how === 'center')) continue
        taken.push(q)
        o.label = [l, y, how]
        break
      }
    }
    laid = out
  }
  const dot = (c: CanvasRenderingContext2D, o: Laid) => { c.beginPath(); c.arc(o.px, o.py, o.r, 0, 7); c.fillStyle = INK.bikes; c.fill(); c.strokeStyle = '#fff'; c.lineWidth = 1.3; c.stroke() }
  const hand = new Map<string, { path: Path2D; width: number }>()
  /** Words in the game's own hand. */
  const penned = (text: string, kind: string) => {
    let p = hand.get(text)
    if (!p) {
      const w = write(text, 0, 0, kind === 'home' ? 0.74 : 0.6, text.length + 3), path = new Path2D()
      for (const s of w.strokes) path.addPath(new Path2D(s))
      hand.set(text, p = { path, width: w.width })
    }
    return p
  }
  const pictures = new Map(Object.entries(PICTURES).map(([k, v]) => [k, v.map(d => new Path2D(d))]))
  const house = new Path2D(HOUSE), wheels = new Path2D(BIKE), star = new Path2D(STAR), ring = new Path2D(RING)
  function draw_marks() {
    const c = b, set = (x: number, y: number, s = 1) => c.setTransform(dpr * s, 0, 0, dpr * s, dpr * x, dpr * y)
    c.setTransform(dpr, 0, 0, dpr, 0, 0)
    c.clearRect(0, 0, wide, tall)
    c.lineJoin = c.lineCap = 'round'
    const drawn = (path: Path2D, color: string, size: number, halo = 'rgb(251 252 250 / .9)') => { c.strokeStyle = halo; c.lineWidth = size + 3.2; c.stroke(path); c.strokeStyle = color; c.lineWidth = size; c.stroke(path) }
    for (const o of [...laid].reverse()) {
      const on = o.id === chosen?.id
      if (!o.full) { set(o.px, o.py); c.beginPath(); c.arc(0, 0, 2.6, 0, 7); c.fillStyle = o.kind === 'stop' ? LINES[o.line as '2' | 'Q'] : o.kind === 'place' ? INK.sign : INK.pencil; c.strokeStyle = '#fff'; c.lineWidth = 2; c.stroke(); c.fill(); continue }
      const tx = px(o.u), ty = py(o.v)
      if (Math.hypot(tx - o.px, ty - o.py) > o.r + 2) {
        // Written beside its place: a line leads there.
        set(0, 0); c.beginPath(); c.moveTo(o.px, o.py); c.lineTo(tx, ty); c.strokeStyle = o.kind === 'place' ? INK.sign : o.kind === 'stop' ? INK.slate : INK.pencil; c.lineWidth = 1.2; c.stroke()
        c.beginPath(); c.arc(tx, ty, 2.2, 0, 7); c.fillStyle = c.strokeStyle; c.fill()
      }
      if (o.kind === 'spot') { /* only a ring round it */ } else if (o.kind === 'station') {
        // (Small, they were printed with the streets, under the names.)
        if (o.r > 6 || on) { set(0, 0); dot(c, o) }
        if (o.r > 6) { set(o.px, o.py - 0.3, 0.48); c.strokeStyle = '#fff'; c.lineWidth = 2; c.stroke(wheels) }
      } else if (o.kind === 'stop') {
        set(o.px, o.py, o.r / 9)
        c.beginPath(); c.arc(0, 0, 9, 0, 7); c.fillStyle = LINES[o.line as '2' | 'Q']; c.strokeStyle = '#fff'; c.lineWidth = 2.4; c.stroke(); c.fill()
        c.font = `700 12.5px ${FACE}`; c.textAlign = 'center'; c.textBaseline = 'middle'; c.fillStyle = o.line === '2' ? '#fff' : '#2b2413'; c.fillText(o.line!, 0, 0.8)
      } else if (o.kind === 'place') {
        const p = pictures.get(o.name)
        set(o.px, o.py, o.r / 17)
        if (p) {
          c.strokeStyle = '#fbfcfa'; c.lineWidth = 5; c.stroke(p[0]); if (p[2]) c.stroke(p[2])
          c.fillStyle = INK.sign; c.fill(p[0]); if (p[1]) { c.fillStyle = '#fbfcfa'; c.fill(p[1]) } if (p[2]) { c.fillStyle = '#e8a733'; c.fill(p[2]) }
        } else { c.beginPath(); c.arc(0, 0, 8, 0, 7); c.fillStyle = INK.sign; c.fill() }
      } else {
        set(o.px, o.py, o.r / 13)
        if (o.kind === 'home') { c.fillStyle = 'rgb(251 252 250 / .86)'; c.fill(house); drawn(house, INK.pen, 2) }
        else if (o.kind === 'bike') drawn(wheels, INK.pen, 1.8)
        else { c.fillStyle = 'rgb(251 252 250 / .86)'; c.fill(star); drawn(star, INK.pencil, 2) }
      }
      if (o.active || on) { set(o.px, o.py, (o.r + 7) / 15); drawn(ring, o.active ? INK.pencil : INK.pen, o.active ? 1.9 : 1.6) }
      if (!o.label) continue
      const [x, y] = o.label
      if (o.kind === 'place' || o.kind === 'stop') {
        set(x, y); c.font = nameFont(o); c.textAlign = 'left'; c.textBaseline = 'middle'; c.lineWidth = 3.6; c.strokeStyle = 'rgb(251 252 250 / .95)'; c.strokeText(o.name, 0, 0.5)
        c.fillStyle = o.kind === 'place' ? INK.sign : '#1f2f3b'; c.fillText(o.name, 0, 0.5)
      } else { set(x, y + 5); drawn(penned(o.name, o.kind).path, o.kind === 'home' || o.kind === 'bike' ? INK.pen : INK.pencil, 1.45) }
    }
    // The way one chose: dashes from here to there.
    const [mu, mv] = turned(here.x, here.z), mx = px(mu), my = py(mv), to = way()
    if (to) {
      const [u, v] = turned(to.x, to.z), x = px(u), y = py(v)
      set(0, 0); c.setLineDash([2, 9]); c.beginPath(); c.moveTo(mx, my); c.lineTo(x, y); c.strokeStyle = '#fbfcfa'; c.lineWidth = 6; c.stroke(); c.strokeStyle = INK.pencil; c.lineWidth = 3.2; c.stroke(); c.setLineDash([])
      c.beginPath(); c.moveTo(x - 6, y - 6); c.lineTo(x + 6, y + 6); c.moveTo(x + 6, y - 6); c.lineTo(x - 6, y + 6); c.strokeStyle = '#fbfcfa'; c.lineWidth = 7; c.stroke(); c.strokeStyle = INK.pencil; c.lineWidth = 3.4; c.stroke()
    }
    // You, and what's before you.
    const looks = !here.below && here.mode !== 'seat', turn = (-here.yaw - 29) * Math.PI / 180
    set(mx, my, Math.min(1, 0.66 + view.k * 1.6))
    if (looks) {
      c.save(); c.rotate(turn)
      const g = c.createRadialGradient(0, 0, 6, 0, 0, 62)
      g.addColorStop(0, 'rgb(255 170 60 / .62)'); g.addColorStop(1, 'rgb(255 170 60 / 0)')
      c.fillStyle = g; c.beginPath(); c.moveTo(0, 0); c.arc(0, 0, 62, -Math.PI / 2 - 0.52, -Math.PI / 2 + 0.52); c.fill()
      c.beginPath(); c.moveTo(0, -15); c.lineTo(10, 11); c.lineTo(0, 6); c.lineTo(-10, 11); c.closePath()
      c.strokeStyle = '#fff'; c.lineWidth = 5; c.stroke(); c.fillStyle = INK.pen; c.fill()
      c.restore()
    } else { c.beginPath(); c.arc(0, 0, 8, 0, 7); c.fillStyle = INK.pen; c.strokeStyle = '#fff'; c.lineWidth = 4; c.stroke(); c.fill() }
  }

  // ---- The card of what's chosen ----
  const corner = (x: number, z: number) => corners.near(x, z).filter(Boolean).join(' and ')
  /** What "Show me the way" leads to: a famous place itself, or else where one would be taken. */
  const aim = (m: Mark): Way => { const s = m.kind === 'place' ? m : m.spot ?? m; return { name: m.name, x: s.x, z: s.z, near: ITSELF[m.name]?.[2] } }
  function choose(m: Mark | undefined, others: Mark[] = [], focus = false) {
    chosen = m
    card.hidden = !m
    body.classList.toggle('chosen', !!m)
    if (!m) return redraw()
    card.replaceChildren()
    const far = Math.hypot(m.x - here.x, m.z - here.z), inside = m.kind === 'home' && atHome(here.x, here.z)
    el('h3', '', card, m.name)
    const off = el('button', 'off', card, '×')
    off.setAttribute('aria-label', 'Put this away')
    off.addEventListener('click', () => { choose(undefined); marks.focus({ preventScroll: true }) })
    const street = m.kind === 'station' || m.kind === 'bike' ? corner(m.x, m.z) : ''
    el('p', '', card, [m.about && `${m.about}.`, street && `${street}.`, inside ? "You're there." : `${miles(far)} from here.`].filter(Boolean).join(' '))
    if (m.active && goal()) el('p', 'now', card, goal())
    else if (m.more) el('p', 'now', card, m.more)
    const row = el('p', 'ways', card), to = way()
    if (m.spot) el('button', 'go', row, 'Take me there').addEventListener('click', () => travel(m.spot!))
    if (to && Math.hypot(to.x - aim(m).x, to.z - aim(m).z) < 1) el('button', '', row, "Don't show the way").addEventListener('click', () => { forget(); choose(m) })
    else if (!inside) el('button', '', row, 'Show me the way').addEventListener('click', () => show(aim(m)))
    if (others.length) {
      const also = el('p', 'also', card, 'Also here: ')
      for (const o of others.slice(0, 4)) el('button', '', also, o.name + (o.kind === 'stop' ? ` (${o.line})` : '')).addEventListener('click', () => choose(o, [m, ...others.filter(q => q !== o)], true))
    }
    redraw()
    if (focus) card.querySelector<HTMLButtonElement>('.ways button')?.focus({ preventScroll: true })
  }
  /** What's under a finger, the nearest first. */
  function under(x: number, y: number, reach: number) {
    const hits = laid.map(o => ({ o, d: Math.min(Math.hypot(o.px - x, o.py - y) - o.r, o.label && y > o.label[1] - 9 && y < o.label[1] + 9 && x > o.label[0] && x < o.label[0] + (o.kind === 'place' || o.kind === 'stop' ? width(b, nameFont(o), o.name) : penned(o.name, o.kind).width) ? 2 : Infinity) }))
      .filter(h => h.d < reach).sort((p, q) => p.d - q.d || rank(p.o) - rank(q.o))
    return hits.map(h => h.o)
  }
  function tap(x: number, y: number, reach: number) {
    const [first, ...rest] = under(x, y, reach)
    if (first) return choose(first, rest.filter(o => o.kind !== 'station'))
    // Anywhere else: the corner there, to be shown the way to.
    const [wx, wz] = back(...at(x, y)), name = corner(wx, wz)
    if (!name || view.k < 0.12) return choose(undefined)
    choose(mark({ id: 'spot', kind: 'spot', name, about: '', x: wx, z: wz }))
  }

  // ---- The list ----
  function write_list() {
    list.replaceChildren()
    const group = (name: string, some: Mark[], icon?: (m: Mark) => string) => {
      if (!some.length) return
      el('h3', '', list, name)
      const ul = el('ul', '', list)
      for (const m of some) {
        const button = el('button', '', el('li', '', ul))
        button.innerHTML = `${icon?.(m) ?? ''}<span></span>`
        button.querySelector('span')!.textContent = m.name
        if (m.active) button.classList.add('active')
        button.addEventListener('click', () => { unlist(); const k = Math.max(view.k, 0.42); choose(m, [], true); fly(m.u, m.v + (small.matches ? card.offsetHeight / 2 / k : 0), k) })
      }
    }
    const line = goal()
    if (line) { const p = el('p', 'goal', list, line); p.setAttribute('aria-label', `For now: ${line}`) }
    const drawn = (d: string, color: string) => `<svg viewBox="-16 -17 32 34" aria-hidden="true"><path d="${d}" fill="none" stroke="${color}" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>`
    const quests = known()
    group('Yours', all.filter(m => m.kind === 'home' || m.kind === 'bike'), m => drawn(m.kind === 'home' ? HOUSE : BIKE, 'currentColor'))
    group('Things to do', all.filter(m => m.id.startsWith('quest') && quests.some(q => `quest ${q.name}` === m.id)), () => drawn(STAR, '#ffb9a8'))
    group('Places', all.filter(m => m.kind === 'place'), m => { const p = PICTURES[m.name]; return p ? `<svg viewBox="-17 -18 34 35" aria-hidden="true"><path d="${p[0]}" fill="currentColor"/>${p[1] ? `<path d="${p[1]}" fill="#0a5b41"/>` : ''}${p[2] ? `<path d="${p[2]}" fill="#ffc46b"/>` : ''}</svg>` : '' })
    for (const [n, name] of [['2', 'The 2, downtown to uptown'], ['Q', 'The Q, downtown to uptown']]) group(name, all.filter(m => m.kind === 'stop' && m.line === n), () => `<i class="line-${n}" aria-hidden="true">${n}</i>`)
  }
  const unlist = () => { cover.classList.remove('open'); more.setAttribute('aria-expanded', 'false'); more.textContent = 'List' }
  more.addEventListener('click', () => { const open = cover.classList.toggle('open'); more.setAttribute('aria-expanded', String(open)); more.textContent = open ? 'Map' : 'List'; if (open) list.scrollTop = 0 })

  // ---- Hands on it ----
  const fingers = new Map<number, { x: number; y: number }>()
  let from: { x: number; y: number; time: number } | undefined
  const where = (e: { clientX: number; clientY: number }) => { const r = body.getBoundingClientRect(); return { x: e.clientX - r.left, y: e.clientY - r.top } }
  marks.addEventListener('pointerdown', e => {
    if (e.button) return
    try { marks.setPointerCapture(e.pointerId) } catch { /* gone already */ }
    const p = where(e)
    fingers.set(e.pointerId, p)
    from = fingers.size === 1 ? { ...p, time: e.timeStamp } : undefined
    flying = 0
    unlist()
    body.classList.add('held')
  })
  marks.addEventListener('pointermove', e => {
    const p = where(e), was = fingers.get(e.pointerId)
    if (!was) { if (e.pointerType === 'mouse') marks.style.cursor = under(p.x, p.y, 4).length ? 'pointer' : ''; return }
    if (from && Math.hypot(p.x - from.x, p.y - from.y) < (e.pointerType === 'mouse' ? 4 : 9)) return
    from = undefined
    const other = [...fingers].find(([id]) => id !== e.pointerId)?.[1]
    if (other) {
      // Two fingers: what's under them stays there.
      const before = Math.hypot(was.x - other.x, was.y - other.y), now = Math.hypot(p.x - other.x, p.y - other.y)
      view.u -= (p.x - was.x) / 2 / view.k; view.v -= (p.y - was.y) / 2 / view.k
      zoom(now / Math.max(before, 1), (p.x + other.x) / 2, (p.y + other.y) / 2)
    } else { view.u -= (p.x - was.x) / view.k; view.v -= (p.y - was.y) / view.k; rein(); redraw() }
    fingers.set(e.pointerId, p)
  })
  const lift = (e: PointerEvent) => {
    if (!fingers.delete(e.pointerId)) return
    if (!fingers.size) body.classList.remove('held')
    if (from && e.type === 'pointerup') { const p = where(e); tap(p.x, p.y, e.pointerType === 'mouse' ? 6 : 15) }
    from = undefined
  }
  for (const type of ['pointerup', 'pointercancel', 'lostpointercapture'] as const) marks.addEventListener(type, lift)
  marks.addEventListener('wheel', e => { e.preventDefault(); const p = where(e); zoom(Math.exp(-Math.max(-60, Math.min(60, e.deltaY * (e.deltaMode ? 24 : 1))) * (e.ctrlKey ? 0.012 : 0.0032)), p.x, p.y) }, { passive: false })
  marks.addEventListener('dblclick', e => { const p = where(e); zoom(1.8, p.x, p.y) })

  function size() {
    const w = body.clientWidth, h = body.clientHeight
    dpr = Math.min(devicePixelRatio, 2)
    shift = small.matches ? 0 : cover.offsetWidth / 2
    if (w === wide && h === tall && ink.width === Math.round(w * dpr)) return
    wide = w; tall = h
    for (const c of [ink, marks]) { c.width = Math.round(w * dpr); c.height = Math.round(h * dpr) }
  }
  addEventListener('resize', () => { if (body.offsetParent) { size(); rein(); draw() } })
  const dim = () => {
    // By lamplight, once it's dark out.
    const h = here.hour, k = Math.min(1, Math.max(0, h < 12 ? 7.4 - h : h - 16.2))
    night.style.opacity = String(k)
  }
  body.addEventListener('keydown', e => { if (e.code === 'Tab' || e.code.startsWith('Arrow')) body.classList.remove('fresh') })
  let last = ''
  return {
    /** Laid out where one is. */
    open() {
      size(); unlist(); gather(); write_list(); choose(undefined); dim()
      flying = 0
      const [u, v] = turned(here.x, here.z)
      Object.assign(view, { u, v, k: small.matches ? 0.36 : 0.42 }); rein()
      list.scrollTop = 0
      draw()
      body.classList.add('fresh')
      marks.focus({ preventScroll: true })
    },
    closed() { flying = 0; fingers.clear(); body.classList.remove('held'); chosen = undefined; card.hidden = true },
    /** The game goes on: where one is, four times a second. */
    moved() {
      const now = JSON.stringify([here.x.toFixed(1), here.z.toFixed(1), here.yaw.toFixed(0), here.mode, here.below, bike(), goal(), known().length])
      if (now === last || flying) return
      last = now
      gather(); dim(); redraw()
    },
    refresh() { gather(); redraw() },
    key(e: KeyboardEvent) {
      const step = 90 / view.k, way = { ArrowUp: [0, -1], ArrowDown: [0, 1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] }[e.code]
      if (way && !(e.target as Element).closest('.map-list')) { flying = 0; view.u += way[0] * step; view.v += way[1] * step; rein(); redraw() }
      else if (e.key === '+' || e.key === '=') zoom(1.5)
      else if (e.key === '-' || e.key === '_') zoom(1 / 1.5)
      else if (e.key === '0') fly(...turned(here.x, here.z), 0.42)
      else return
      e.preventDefault()
    },
    /** For tools and tests. */
    state: () => {
      const [u, v] = turned(here.x, here.z), r = body.getBoundingClientRect()
      return { view: { ...view }, took, chosen: chosen?.name ?? '', me: { x: px(u) + r.left, y: py(v) + r.top, turn: -here.yaw - 29 },
        marks: laid.map(o => ({ id: o.id, name: o.name, x: o.px + r.left, y: o.py + r.top, full: o.full, active: !!o.active, named: !!o.label })), here: { ...here } }
    },
  }
}
export type Sheet = Awaited<ReturnType<typeof makeSheet>>
