// Fetches city tiles and unpacks them with the engine's own code (blood/unpack.blood), off the main thread.
import { get } from './net'
let engine: any
const ready = (async () => {
  const module = await WebAssembly.compileStreaming(get(new URL('winter.wasm', self.location.origin + (self as any).BASE)))
  // A worker only unpacks: everything else the engine imports does nothing here.
  const env = Object.fromEntries(WebAssembly.Module.imports(module).map(i => [i.name, () => 0]))
  engine = (await WebAssembly.instantiate(module, { env })).exports
  engine.__wasm_call_ctors?.()
})
let started: Promise<void> | undefined

self.onmessage = async (e: MessageEvent) => {
  const { id, url, base, solid } = e.data
  ;(self as any).BASE = base
  try {
    await (started ??= ready())
    const response = await get(url)
    // (a server may have undone the gzip already)
    let raw = new Uint8Array(await response.arrayBuffer())
    if (raw[0] === 0x1f && raw[1] === 0x8b) raw = new Uint8Array(await new Response(new Blob([raw]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer())
    const headBytes = new DataView(raw.buffer).getUint32(0, true)
    const head = JSON.parse(new TextDecoder().decode(raw.subarray(4, 4 + headBytes)))
    let at = 4 + headBytes
    // Chunk table: 16 words each: kind, first index, base vertex, index count, origin xyz, quantum, bounds (6), its cell's middle x z
    const table = new Float32Array(head.chunks.length * 16), words = new Uint32Array(table.buffer)
    let firstIndex = 0, baseVertex = 0
    head.chunks.forEach((c: any, k: number) => {
      words.set([c.k, firstIndex, baseVertex, c.ni], k * 16)
      table.set([...c.o, c.s, ...c.b, ...c.c], k * 16 + 4)
      firstIndex += c.ni; baseVertex += c.nv
    })
    const planes = raw.subarray(at, at + head.nv * 24 + head.ni * 2)
    at += head.nv * 24 + (head.ni + head.ni % 2) * 2
    const put = (bytes: Uint8Array) => {
      const p = engine.blood_alloc(Math.max(bytes.length, 16), 16) >>> 0
      if (!p) throw new Error('out of memory')
      new Uint8Array(engine.memory.buffer).set(bytes, p)
      return p
    }
    const [i, j] = url.match(/(-?\d+)_(-?\d+)\.bin/)!.slice(1).map(Number)   // which tile
    const planesAt = put(planes), tableBytes = new Uint8Array(table.buffer), tableAt = put(tableBytes)
    const handle: bigint = engine.unpack_new(planesAt, planes.length, tableAt, table.length, head.nv, head.ni, solid ? 1 : 0, i, j, [500, 1000, 4000][Number(url.match(/lod(\d)/)![1])])
    engine.blood_free(planesAt, Math.max(planes.length, 16)); engine.blood_free(tableAt, Math.max(tableBytes.length, 16))
    const take = (which: number) => {
      const n = engine.unpack_len(handle, which) >>> 0, p = engine.blood_alloc(Math.max(n, 16), 16) >>> 0
      engine.unpack_copy(handle, which, p, n / 4)
      const out = new Uint8Array(engine.memory.buffer).slice(p, p + n)
      engine.blood_free(p, Math.max(n, 16))
      return out
    }
    const vertices = take(0), solids = solid ? take(1) : new Uint8Array(0)
    // (A tile the engine cut something out of has a table and indices of its own.)
    const cut = take(2)
    let indices = take(3), rows = table
    if (cut.length) rows = new Float32Array(cut.buffer)
    else {
      indices = new Uint8Array((head.ni * 2 + 3) & ~3)
      indices.set(planes.subarray(head.nv * 24))
    }
    engine.unpack_free(handle)
    // Points: kind, count, index count, then the floats and the indices.
    const points: { kind: number; data: Float32Array<ArrayBuffer>; index: Uint32Array<ArrayBuffer> }[] = []
    for (const p of head.points) {
      const data = new Float32Array(raw.slice(at, at + p.n * 40).buffer); at += p.n * 40
      const index = new Uint32Array(raw.slice(at, at + p.ni * 4).buffer); at += p.ni * 4
      points.push({ kind: p.k, data, index })
    }
    const out = { id, vertices, indices, table: rows, points, solids }
    ;(self as any).postMessage(out, [vertices.buffer, indices.buffer, rows.buffer, solids.buffer, ...points.flatMap(p => [p.data.buffer, p.index.buffer])])
  } catch (error) {
    ;(self as any).postMessage({ id, error: String(error) })
  }
}
