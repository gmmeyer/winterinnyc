// The browser's side of the game: opens WebGPU, runs the engine (public/winter.wasm, written in Blood under
// blood/) and lends it what WebAssembly can't reach by itself: the GPU, tiles, input, sound and the page.
import { openGpu, type Gpu } from './gpu'
import TileWorker from './tile.worker?worker'
import { autoTier, loadPrefs, phone, savedQuests, takePlace, TIERS } from './prefs'
import { get } from './net'
import { atHome } from './where'

const canvas = document.querySelector<HTMLCanvasElement>('#view')!
const status = document.querySelector<HTMLElement>('#status')!
const params = new URLSearchParams(location.search)
const base = new URL('.', location.href).pathname
export const errors: string[] = []
const fail = (message: string) => { if (errors.length < 40) { errors.push(message); console.error(message) } }

const prefs = loadPrefs()
// 0 phone, 1 medium, 2 high, 3 ultra: asked for by ?quality=, else chosen in the settings, else by device.
const asked = TIERS.indexOf(params.get('quality') ?? prefs.quality)
const tier = asked < 0 ? autoTier() : asked
const scale = Number(params.get('scale') ?? [0.62, 0.8, 1, 1][tier])

// Files packed with gzip (public/broad) come out unpacked, however they're served.
const unzip = async (b: ArrayBuffer) => {
  const [p, q] = new Uint8Array(b)
  return p === 0x1f && q === 0x8b ? new Response(new Blob([b]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer() : b
}

async function start() {
  // (Browsers keep the city for an hour; a new pack, which the engine must match, has new addresses: deploy.sh.)
  const pack = import.meta.env.VITE_PACK ? `?${import.meta.env.VITE_PACK}` : ''
  const index = get(`${base}city/index.json${pack}`).then(r => r.json())
  const wasm = WebAssembly.compileStreaming(get(`${base}winter.wasm`))
  const gpu: Gpu = await openGpu(canvas, fail)
  gpu.measure = params.has('perf')
  let e: any
  let game = 0n
  const memory = () => e.memory.buffer as ArrayBuffer
  const text = new TextDecoder()
  const str = (p: number, n: number) => text.decode(new Uint8Array(memory(), p >>> 0, n >>> 0))
  const u32 = (p: number, n: number) => new Uint32Array(memory(), p >>> 0, n >>> 0)

  // Hands an array to the engine for one call.
  const lend = <T>(arrays: ArrayBufferView[], call: (...at: number[]) => T): T => {
    const at = arrays.map(a => {
      const p = e.blood_alloc(Math.max(a.byteLength, 16), 16) >>> 0
      new Uint8Array(memory()).set(new Uint8Array(a.buffer, a.byteOffset, a.byteLength), p)
      return p
    })
    try { return call(...at) } finally { arrays.forEach((a, k) => e.blood_free(at[k], Math.max(a.byteLength, 16))) }
  }

  // Tiles: a few workers, nearest first (the engine asks in order).
  const workers = Array.from({ length: phone ? 2 : Math.min(6, navigator.hardwareConcurrency >> 1 || 2) }, () => ({ worker: new TileWorker(), busy: 0 }))
  const queue: { id: number; url: string; solid: boolean }[] = []
  const arrived: any[] = []
  const pump = () => {
    for (const w of workers) while (w.busy < 2 && queue.length) { w.busy++; w.worker.postMessage({ ...queue.shift()!, base }) }
  }
  for (const w of workers) w.worker.onmessage = m => { w.busy--; arrived.push(m.data); pump() }
  const takeTile = () => {
    const t = arrived.shift()
    if (t.error) { fail(`tile ${t.id}: ${t.error}`); e.tile_ready(game, t.id, 0, 0, 0, 0); return }
    const vertices = t.vertices.length ? gpu.bufferFrom(t.vertices, GPUBufferUsage.VERTEX) : 0
    const indices = t.indices.length ? gpu.bufferFrom(t.indices, GPUBufferUsage.INDEX) : 0
    lend([t.table], at => e.tile_ready(game, t.id, vertices, indices, at, t.table.length))
    // (The ground before what stands on it: some of that asks.)
    if (t.solids.length) lend([t.solids], at => e.tile_solid(game, t.id, at, t.solids.length / 4))
    for (const p of t.points) lend([p.data, p.index], (a, b) => e.tile_points(game, t.id, p.kind, a, p.data.length, b, p.index.length))
  }

  const LODS = ['lod0', 'lod1', 'lod2']
  const { Sound } = await import('./sound')
  const sound = new Sound(base)
  const env: Record<string, Function> = {
    host_log: (p: number, n: number) => console.log(str(p, n)),
    host_buffer_new: (size: number, usage: number) => gpu.bufferNew(size >>> 0, usage),
    host_buffer_f32: (id: number, at: number, p: number, n: number) => { if (n) gpu.device.queue.writeBuffer(gpu.buffers[id]!, at, memory(), p >>> 0, n * 4) },
    host_buffer_u32: (id: number, at: number, p: number, n: number) => { if (n) gpu.device.queue.writeBuffer(gpu.buffers[id]!, at, memory(), p >>> 0, n * 4) },
    host_buffer_free: (id: number) => gpu.bufferFree(id),
    host_texture_new: (p: number, n: number) => gpu.textureNew(str(p, n)),
    host_texture_free: (id: number) => gpu.textureFree(id),
    host_view_new: (texture: number, p: number, n: number) => gpu.viewNew(texture, str(p, n)),
    host_view_free: (id: number) => gpu.viewFree(id),
    host_sampler_new: (p: number, n: number) => gpu.samplerNew(str(p, n)),
    host_layout_new: (p: number, n: number) => gpu.layoutNew(str(p, n)),
    host_bind_new: (layout: number, p: number, n: number) => gpu.bindNew(layout, u32(p, n)),
    host_bind_free: (id: number) => gpu.bindFree(id),
    host_pipeline_new: (p: number, n: number) => gpu.pipelineNew(str(p, n)),
    host_image_load: (texture: number, layer: number, p: number, n: number) => gpu.imageLoad(texture, layer, base + str(p, n)),
    host_submit: (p: number, n: number) => gpu.submit(u32(p, n)),
    host_tile_load: (id: number, lod: number, i: number, j: number, solid: number) => {
      queue.push({ id, url: `${base}city/${LODS[lod]}/${i}_${j}.bin${pack}`, solid: !!solid }); pump()
    },
    // The page: lines of "key=value" the HUD shows (ui.ts).
    host_page: (p: number, n: number) => page(str(p, n)),
    host_sound_load: (p: number, n: number) => sound.load(str(p, n)),
    host_sound_play: (id: number, gain: number, rate: number, pan: number, loop: number) => sound.play(id, gain, rate, pan, !!loop),
    host_sound_set: (voice: number, gain: number, rate: number, pan: number) => sound.set(voice, gain, rate, pan),
    host_sound_stop: (voice: number, fade: number) => sound.stop(voice, fade),
    host_sound_at: (voice: number) => sound.at(voice),
    // Loads a file whole; the engine gets it later through file_ready(id).
    host_file_load: (id: number, p: number, n: number) => {
      get(base + str(p, n)).then(r => r.arrayBuffer()).then(unzip)
        .then(b => files.push([id, new Uint8Array(b)])).catch(x => fail(String(x)))
    },
  }
  const files: [number, Uint8Array][] = []
  const settled = () => frames > 5 && !queue.length && !arrived.length && workers.every(w => !w.busy) && !gpu.waiting && !gpu.loading
  let frames = 0
  const { makePage } = await import('./ui')
  // Pictures from tools (tools/shot.mjs) want the city alone; ?hud or ?cover to see the page in them.
  const tool = navigator.webdriver && !params.has('cover')
  // The first morning (blood/home_story.blood): everybody once, unless the address asks for something else; ?story asks for it.
  const elsewhere = ['at', 'eve', 'go', 'time', 'weather', 'bike', 'still', 'fly', 'walk', 'fov'].some(k => params.has(k))
  const story = params.has('story') || !elsewhere && !tool && !/(^|;)story:/.test(savedQuests())
  // Any other visit begins in the same room, up and dressed.
  const before = takePlace(), home = !story && (before ? atHome(before.x, before.z) : !elsewhere && !tool)
  const ui = makePage(canvas, { base, tier, prefs, sound, settled, story, home, skip: params.has('go') || tool, bare: tool && !params.has('hud'),
    send: (kind, code, x, y) => e?.game_input(game, kind, code, x, y) })
  const page = (line: string) => ui.show(line)

  const module = await wasm
  e = (await WebAssembly.instantiate(module, { env: new Proxy(env, { get: (t, k: string) => t[k] ?? (() => { throw new Error(`the host lacks ${k}`) }) , has: () => true }) as any })).exports
  e.__wasm_call_ctors?.()

  const size = () => {
    const ratio = Math.min(devicePixelRatio, [2, 1.5, 1.75, 2][tier]) * Number(params.get('ratio') ?? 1) * prefs.res
    const w = Math.max(64, Math.round(innerWidth * ratio)), h = Math.max(64, Math.round(innerHeight * ratio))
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h }
    return [w, h]
  }
  const [w, h] = size()
  // Start: ?at=x,y,z,yaw,pitch looks from there (flying; with &walk, on foot); otherwise at home (above); from tools, or with only a time or weather, on foot at Fifth Avenue. ?bike starts riding; with &fly, F flies about. ?time=14.5 ?weather=snow
  const at = (params.get('at') ?? '').split(',').map(Number)
  const kept = story ? undefined : before
  const options = new Float32Array([tier, scale, w, h, at.length > 2 ? params.has('walk') ? 2 : 1 : 0, ...[0, 1, 2, 3, 4].map(k => at[k] || 0),
    kept?.hour ?? Number(params.get('time') ?? 14.6), kept?.weather ?? ['clear', 'flurries', 'snow', 'storm'].indexOf(params.get('weather') ?? 'flurries'),
    params.has('still') ? 1 : 0, params.has('bike') || kept?.riding ? 1 : 0, Number(params.get('fov') ?? 0), params.has('fly') ? 1 : 0])
  const city = await index
  const tiles = new Int32Array(['lod0', 'lod1', 'lod2'].flatMap((l, k) => city[l].tiles.flatMap(([i, j]: number[]) => [k, i, j])))
  game = lend([options, tiles], (a, b) => e.game_new(a, options.length, b, tiles.length))

  // How far quests have come, before the first frame.
  if (savedQuests()) files.push([700, new TextEncoder().encode(savedQuests())])
  // Back where we were before the reload that changed the quality.
  e.game_input(game, 8, 5, prefs.sens, 0)
  if (kept && !home) { e.game_input(game, 8, 3, kept.x, kept.z); e.game_input(game, 8, 4, kept.yaw, 0) }
  if (story || home) e.game_input(game, 8, 8, home ? 1 : 0, 0)

  let last = performance.now(), busy = 0, shown = false, allHere = false
  const stats = { fps: 0, cpu: 0 }
  const report = () => ({ fps: stats.fps, cpu: stats.cpu, draws: gpu.draws, triangles: Math.round(gpu.triangles), gpuMB: gpu.bytes >> 20,
    wasmMB: memory().byteLength >> 20, passes: Object.fromEntries([...gpu.times].map(([k, v]) => [k, +v.toFixed(2)])) })
  Object.assign(window, { winter: { errors, report, gpu, engine: e, game,
    settled, loading: () => ({ frames, queue: queue.length, arrived: arrived.length, workers: workers.map(w => w.busy), shaders: gpu.waiting, images: gpu.loading }), sound, page: () => ui.state(), quests: () => ui.quests(), album: () => ui.album(), map: () => ui.map(),
    input: (kind: number, code: number, x = 0, y = 0) => e.game_input(game, kind, code, x, y) } })

  const frame = (now: number) => {
    requestAnimationFrame(frame)
    const dt = Math.min(0.1, (now - last) / 1000); last = now
    const t0 = performance.now()
    try {
      while (files.length) { const [id, bytes] = files.shift()!; lend([bytes], p => e.file_ready(game, id, p, bytes.length)) }
      // One tile a frame while playing, more before the curtain rises.
      for (let k = ui.covered() ? 8 : 1; k > 0 && arrived.length; k--) takeTile()
      const [w, h] = size()
      e.game_frame(game, params.has('still') ? 1 / 60 : dt, w, h)
      ui.drawn(canvas)
    } catch (error) {
      const p = e.__blood_last_trap_ptr?.() >>> 0
      fail(`${error}${p ? ' trap: ' + str(p, 160).split('\0')[0] : ''}\n${(error as Error).stack?.split('\n').slice(0, 9).join('\n')}`)
      throw error
    }
    busy += performance.now() - t0
    if (++frames % 30 === 0) { stats.fps = Math.round(1 / Math.max(dt, 1e-3)); stats.cpu = +(busy / 30).toFixed(2); busy = 0; if (params.has('perf')) ui.stats(report()) }
    // Everything asked for has come. (One can wake up in the parlor before that; its door waits.)
    if (!allHere && settled()) { allHere = true; e.game_input(game, 8, 10, 0, 0) }
    if (!shown && (allHere || (story || home) && ui.room() && frames > 5 && !gpu.waiting)) { shown = true; ui.ready() }
  }
  requestAnimationFrame(frame)
}
start().catch(error => {
  fail(String(error?.stack ?? error))
  document.querySelector<HTMLElement>('#progress')!.hidden = true
  status.textContent = String(error.message) === 'no-webgpu'
    ? 'This needs a browser with WebGPU: a recent Chrome, Edge, Safari or Firefox.' : `Something went wrong: ${error.message}. Reload to try again.`
})
