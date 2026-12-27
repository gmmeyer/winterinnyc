// The GPU half of the host: resources by number, pipelines from short specs, and the frame's commands
import { get } from './net'
// (a list of u32 words the engine writes; see blood/gpu.blood for the same numbers).

const sources = import.meta.glob('../shaders/*.wgsl', { query: '?raw', import: 'default', eager: true }) as Record<string, string>
const shader = (name: string) => {
  const text = sources[`../shaders/${name}.wgsl`]
  if (text === undefined) throw new Error(`no shader ${name}.wgsl`)
  return text
}
// Specs are JSON with single quotes, so that they read well inside Blood strings.
const parse = (spec: string) => JSON.parse(spec.replaceAll("'", '"'))

export type Errors = (message: string) => void

export async function openGpu(canvas: HTMLCanvasElement, fail: Errors) {
  const adapter = await navigator.gpu?.requestAdapter({ powerPreference: 'high-performance' })
  if (!adapter) throw new Error('no-webgpu')
  const want: GPUFeatureName[] = ['timestamp-query', 'float32-filterable', 'indirect-first-instance']
  const L = adapter.limits
  const device = await adapter.requestDevice({
    requiredFeatures: want.filter(f => adapter.features.has(f)),
    requiredLimits: {
      maxBufferSize: Math.min(L.maxBufferSize, 1 << 30),
      maxStorageBufferBindingSize: Math.min(L.maxStorageBufferBindingSize, 1 << 30),
      maxTextureDimension2D: Math.min(L.maxTextureDimension2D, 8192),
      maxStorageBuffersPerShaderStage: Math.min(L.maxStorageBuffersPerShaderStage, 10),
      maxColorAttachmentBytesPerSample: Math.min(L.maxColorAttachmentBytesPerSample, 64),
      maxSampledTexturesPerShaderStage: Math.min(L.maxSampledTexturesPerShaderStage, 24),
    },
  })
  device.addEventListener('uncapturederror', e => fail(e.error.message))
  device.lost.then(info => { if (info.reason !== 'destroyed') fail(`GPU lost: ${info.message}`) })
  const context = canvas.getContext('webgpu')!
  const format = navigator.gpu.getPreferredCanvasFormat()
  context.configure({ device, format, alphaMode: 'opaque' })
  return new Gpu(device, adapter, context, format, fail)
}

export class Gpu {
  // 0 is "none"; view 1 is the canvas.
  buffers: (GPUBuffer | null)[] = [null]
  textures: (GPUTexture | null)[] = [null]
  views: (GPUTextureView | null)[] = [null, null]
  samplers: GPUSampler[] = [null!]
  layouts: GPUBindGroupLayout[] = [null!]
  binds: (GPUBindGroup | null)[] = [null]
  pipelines: { render?: GPURenderPipeline; compute?: GPUComputePipeline }[] = [{}]
  waiting = 0
  loading = 0
  free = { buffers: [] as number[], textures: [] as number[], views: [] as number[], binds: [] as number[] }
  bytes = 0
  draws = 0
  triangles = 0
  // Pass timings (ms, smoothed) when the device can measure them.
  times = new Map<string, number>()
  /** When each pass of the last measured frame began and ended (ms), for looking into. */
  timeline: string[] = []
  private queries?: { set: GPUQuerySet; resolve: GPUBuffer; read: GPUBuffer; busy: boolean }
  measure = false

  constructor(readonly device: GPUDevice, readonly adapter: GPUAdapter, readonly context: GPUCanvasContext,
    readonly format: GPUTextureFormat, readonly fail: Errors) {
    if (device.features.has('timestamp-query')) this.queries = {
      set: device.createQuerySet({ type: 'timestamp', count: 128 }),
      resolve: device.createBuffer({ size: 1024, usage: GPUBufferUsage.QUERY_RESOLVE | GPUBufferUsage.COPY_SRC }),
      read: device.createBuffer({ size: 1024, usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST }),
      busy: false,
    }
  }

  private put<T>(list: (T | null)[], spare: number[], item: T) {
    const id = spare.pop() ?? list.length
    list[id] = item
    return id
  }

  bufferNew(size: number, usage: number) {
    this.bytes += size
    return this.put(this.buffers, this.free.buffers, this.device.createBuffer({ size: (size + 3) & ~3, usage: usage & GPUBufferUsage.INDIRECT ? usage | GPUBufferUsage.COPY_SRC : usage }))
  }
  bufferFrom(data: ArrayBufferView<ArrayBuffer>, usage: number) {
    const id = this.bufferNew(data.byteLength, usage | GPUBufferUsage.COPY_DST)
    this.device.queue.writeBuffer(this.buffers[id]!, 0, data as BufferSource)
    return id
  }
  bufferFree(id: number) {
    if (!id) return
    this.bytes -= this.buffers[id]!.size
    this.buffers[id]!.destroy(); this.buffers[id] = null; this.free.buffers.push(id)
  }
  textureNew(spec: string) {
    const t = parse(spec)
    const usage = (t.usage as string).split(' ').reduce((u, name) => u | (GPUTextureUsage as any)[name], 0)
    const id = this.put(this.textures, this.free.textures, this.device.createTexture({
      size: t.size, format: t.format, usage, mipLevelCount: t.mips ?? 1, dimension: t.dimension ?? '2d', label: t.label,
    }))
    return id
  }
  textureFree(id: number) {
    if (!id) return
    this.textures[id]!.destroy(); this.textures[id] = null; this.free.textures.push(id)
  }
  viewNew(texture: number, spec: string) {
    return this.put(this.views, this.free.views, this.textures[texture]!.createView(spec ? parse(spec) : undefined))
  }
  viewFree(id: number) { if (id > 1) { this.views[id] = null; this.free.views.push(id) } }
  samplerNew(spec: string) { return this.samplers.push(this.device.createSampler(parse(spec))) - 1 }

  // [{binding, stages: 'vfc', buffer|texture|sampler|storage: {...}}]
  layoutNew(spec: string) {
    const entries = (parse(spec) as any[]).map((e, i) => {
      const at: string = e.at ?? 'vf'
      const out: any = {
        binding: e.binding ?? i,
        visibility: (at.includes('v') ? GPUShaderStage.VERTEX : 0) | (at.includes('f') ? GPUShaderStage.FRAGMENT : 0)
          | (at.includes('c') ? GPUShaderStage.COMPUTE : 0),
      }
      if (e.uniform !== undefined) out.buffer = { type: 'uniform', hasDynamicOffset: e.uniform === 'dynamic' }
      else if (e.read !== undefined) out.buffer = { type: 'read-only-storage', hasDynamicOffset: e.read === 'dynamic' }
      else if (e.write !== undefined) out.buffer = { type: 'storage' }
      else if (e.sampler !== undefined) out.sampler = { type: e.sampler || 'filtering' }
      else if (e.storage !== undefined) out.storageTexture = { access: 'write-only', format: e.storage, viewDimension: e.view ?? '2d' }
      else out.texture = { sampleType: e.texture || 'float', viewDimension: e.view ?? '2d' }
      return out
    })
    return this.layouts.push(this.device.createBindGroupLayout({ entries })) - 1
  }
  // words: binding, kind (0 buffer, 1 view, 2 sampler), id, size (buffers: bytes bound, 0 all)
  bindNew(layout: number, words: Uint32Array) {
    const entries: GPUBindGroupEntry[] = []
    for (let i = 0; i < words.length; i += 4) {
      const [binding, kind, id, size] = [words[i], words[i + 1], words[i + 2], words[i + 3]]
      entries.push({ binding, resource: kind === 0 ? { buffer: this.buffers[id]!, size: size || undefined } : kind === 1 ? this.views[id]! : this.samplers[id] })
    }
    return this.put(this.binds, this.free.binds, this.device.createBindGroup({ layout: this.layouts[layout], entries }))
  }
  bindFree(id: number) { if (id) { this.binds[id] = null; this.free.binds.push(id) } }

  // A pipeline: {shaders: ['common', 'ground', ...], layouts: [ids], ...}. Files are joined in order; a file
  // named 'x?fn' is a default, used only if none of the others defines `fn fn(`.
  pipelineNew(spec: string) {
    const p = parse(spec)
    const id = this.pipelines.push({}) - 1
    const own = (p.shaders as string[]).filter(s => !s.includes('?')).map(s => shader(s).replace(/\/\/.*$/gm, ''))
    for (const s of p.shaders as string[]) if (s.includes('?')) {
      const [name, fn] = s.split('?')
      if (!own.some(text => new RegExp(`fn\\s+${fn}\\s*\\(`).test(text))) own.push(shader(name))
    }
    const consts = Object.entries(p.define ?? {}).map(([k, v]) => `const ${k} = ${v};\n`).join('')
    const code = consts + own.join('\n')
    const label = p.label ?? p.shaders.at(-1)
    const module = this.device.createShaderModule({ code, label })
    module.getCompilationInfo().then(info => {
      for (const m of info.messages) if (m.type === 'error') {
        this.fail(`${label}: ${m.message}\n${m.lineNum}: ${code.split('\n').slice(Math.max(0, m.lineNum - 2), m.lineNum + 1).join('\n')}`)
      }
    })
    const layout = this.device.createPipelineLayout({ bindGroupLayouts: (p.layouts as number[]).map(l => l ? this.layouts[l] : null) as any })
    this.waiting++
    const done = (set: () => void) => () => { this.waiting--; set() }
    const bad = (e: Error) => { this.waiting--; this.fail(`${label}: ${e.message}`) }
    if (p.compute) {
      this.device.createComputePipelineAsync({ layout, label, compute: { module, entryPoint: p.compute } })
        .then(r => done(() => { this.pipelines[id].compute = r })(), bad)
      return id
    }
    const targets = (p.targets ?? []).map((t: any) => typeof t === 'string' ? { format: t === 'canvas' ? this.format : t } : {
      format: t.format === 'canvas' ? this.format : t.format, writeMask: t.mask,
      blend: t.blend === 'premultiplied' ? { color: { srcFactor: 'one', dstFactor: 'one-minus-src-alpha' }, alpha: { srcFactor: 'zero', dstFactor: 'one' } }
        : t.blend === 'add' ? { color: { srcFactor: 'one', dstFactor: 'one' }, alpha: { srcFactor: 'zero', dstFactor: 'one' } } : t.blend,
    })
    this.device.createRenderPipelineAsync({
      layout, label,
      vertex: { module, entryPoint: p.vertex ?? 'vs', buffers: (p.buffers ?? []).map((b: any) => ({
        arrayStride: b.stride, stepMode: b.step ?? 'vertex',
        attributes: (b.attributes as [string, number][]).map(([format, offset], i) => ({ format, offset, shaderLocation: (b.first ?? 0) + i })) })) },
      fragment: p.fragment === null ? undefined : { module, entryPoint: p.fragment ?? 'fs', targets },
      primitive: { topology: p.topology ?? 'triangle-list', cullMode: p.cull ?? 'none', frontFace: p.front ?? 'ccw' },
      depthStencil: p.depth ? { format: p.depth.format ?? 'depth32float', depthWriteEnabled: p.depth.write ?? true, depthCompare: p.depth.compare ?? 'greater',
        depthBias: p.depth.bias ?? 0, depthBiasSlopeScale: p.depth.slope ?? 0 } : undefined,
    }).then(r => done(() => { this.pipelines[id].render = r })(), bad)
    return id
  }

  // Loads a picture into a texture's layer and fills its mips.
  imageLoad(texture: number, layer: number, url: string) {
    this.loading++
    const target = this.textures[texture]!
    ;(async () => {
      const blob = await (await get(url)).blob()
      const image = await createImageBitmap(blob, { colorSpaceConversion: 'none', premultiplyAlpha: 'none' })
      this.device.queue.copyExternalImageToTexture({ source: image }, { texture: target, origin: [0, 0, layer] }, [image.width, image.height])
      this.fillMips(target, layer)
    })().catch(e => this.fail(`${url}: ${e.message}`)).finally(() => this.loading--)
  }
  private mipPipelines = new Map<string, GPURenderPipeline>()
  fillMips(texture: GPUTexture, layer: number) {
    if (texture.mipLevelCount < 2) return
    const device = this.device
    let pipeline = this.mipPipelines.get(texture.format)
    if (!pipeline) {
      const module = device.createShaderModule({ code: `
        @group(0) @binding(0) var t: texture_2d<f32>; @group(0) @binding(1) var s: sampler;
        struct O { @builtin(position) p: vec4f, @location(0) uv: vec2f }
        @vertex fn vs(@builtin(vertex_index) i: u32) -> O { let q = vec2f(f32((i << 1u) & 2u), f32(i & 2u)); return O(vec4f(q * 2.0 - 1.0, 0, 1), vec2f(q.x, 1.0 - q.y)); }
        @fragment fn fs(i: O) -> @location(0) vec4f { return textureSample(t, s, i.uv); }` })
      pipeline = device.createRenderPipeline({ layout: 'auto', vertex: { module }, fragment: { module, targets: [{ format: texture.format }] } })
      this.mipPipelines.set(texture.format, pipeline)
    }
    const sampler = device.createSampler({ minFilter: 'linear', magFilter: 'linear' })
    const encoder = device.createCommandEncoder()
    for (let m = 1; m < texture.mipLevelCount; m++) {
      const view = (mip: number) => texture.createView({ dimension: '2d', baseArrayLayer: layer, arrayLayerCount: 1, baseMipLevel: mip, mipLevelCount: 1 })
      const pass = encoder.beginRenderPass({ colorAttachments: [{ view: view(m), loadOp: 'clear', storeOp: 'store' }] })
      pass.setPipeline(pipeline)
      pass.setBindGroup(0, device.createBindGroup({ layout: pipeline.getBindGroupLayout(0), entries: [{ binding: 0, resource: view(m - 1) }, { binding: 1, resource: sampler }] }))
      pass.draw(3); pass.end()
    }
    device.queue.submit([encoder.finish()])
  }

  submit(w: Uint32Array) {
    const f = new Float32Array(w.buffer, w.byteOffset, w.length)
    const encoder = this.device.createCommandEncoder()
    this.views[1] = this.context.getCurrentTexture().createView()
    this.draws = 0; this.triangles = 0
    let render: GPURenderPassEncoder | null = null, compute: GPUComputePassEncoder | null = null, ready = false
    const q = this.measure && this.queries && !this.queries.busy ? this.queries : undefined
    const names: string[] = []
    const stamps = (name: number) => {
      if (!q || names.length >= 60) return undefined
      names.push(PASSES[name] ?? String(name))
      return { querySet: q.set, beginningOfPassWriteIndex: names.length * 2 - 2, endOfPassWriteIndex: names.length * 2 - 1 }
    }
    let i = 0
    while (i < w.length) {
      const op = w[i++]
      switch (op) {
        case 1: { // render pass: name, depth view, depth load (0 clear, 1 load, 2 read only), clear depth, n, n x (view, load, r, g, b, a)
          const name = w[i++], depth = w[i++], mode = w[i++], clear = f[i++], n = w[i++]
          const colorAttachments: GPURenderPassColorAttachment[] = []
          for (let k = 0; k < n; k++, i += 6) colorAttachments.push({
            view: this.views[w[i]]!, loadOp: w[i + 1] ? 'load' : 'clear', storeOp: 'store', clearValue: [f[i + 2], f[i + 3], f[i + 4], f[i + 5]] })
          render = encoder.beginRenderPass({ colorAttachments, timestampWrites: stamps(name), depthStencilAttachment: depth ? {
            view: this.views[depth]!, ...(mode === 2 ? { depthReadOnly: true } : { depthLoadOp: mode ? 'load' as const : 'clear' as const, depthStoreOp: 'store' as const, depthClearValue: clear }) } : undefined })
          break
        }
        case 2: render?.end(); compute?.end(); render = null; compute = null; break
        case 3: { // pipeline
          const p = this.pipelines[w[i++]]
          ready = !!(render ? p.render : p.compute)
          if (ready) render ? render.setPipeline(p.render!) : compute!.setPipeline(p.compute!)
          break
        }
        case 4: { // bind group: slot, id, n, n x dynamic offset
          const slot = w[i++], id = w[i++], n = w[i++]
          ;(render ?? compute)!.setBindGroup(slot, this.binds[id], w, i, n)
          i += n
          break
        }
        case 5: render!.setVertexBuffer(w[i], this.buffers[w[i + 1]]!, w[i + 2]); i += 3; break
        case 6: render!.setIndexBuffer(this.buffers[w[i]]!, w[i + 1] ? 'uint32' : 'uint16'); i += 2; break
        case 7: if (ready) { render!.draw(w[i], w[i + 1], w[i + 2], w[i + 3]); this.draws++ } i += 4; break
        case 8: // indexed: count, instances, first index, base vertex, first instance
          if (ready) { render!.drawIndexed(w[i], w[i + 1], w[i + 2], w[i + 3] | 0, w[i + 4]); this.draws++; this.triangles += w[i] / 3 * w[i + 1] }
          i += 5; break
        case 9: if (ready) { render!.drawIndexedIndirect(this.buffers[w[i]]!, w[i + 1]); this.draws++ } i += 2; break
        case 10: compute = encoder.beginComputePass({ timestampWrites: stamps(w[i++]) }); break
        case 11: if (ready) compute!.dispatchWorkgroups(w[i], w[i + 1], w[i + 2]); i += 3; break
        case 12: { // copy texture to texture: from, to
          const a = this.textures[w[i++]]!, b = this.textures[w[i++]]!
          encoder.copyTextureToTexture({ texture: a }, { texture: b }, [a.width, a.height, a.depthOrArrayLayers]); break
        }
        case 13: render!.setViewport(w[i], w[i + 1], w[i + 2], w[i + 3], 0, 1); i += 4; break
        case 14: encoder.copyBufferToBuffer(this.buffers[w[i]]!, w[i + 1], this.buffers[w[i + 2]]!, w[i + 3], w[i + 4]); i += 5; break
        default: throw new Error(`bad GPU command ${op} at ${i - 1}`)
      }
    }
    if (q && names.length) {
      encoder.resolveQuerySet(q.set, 0, names.length * 2, q.resolve, 0)
      encoder.copyBufferToBuffer(q.resolve, 0, q.read, 0, 1024)
    }
    this.device.queue.submit([encoder.finish()])
    if (q && names.length) {
      q.busy = true
      q.read.mapAsync(GPUMapMode.READ).then(() => {
        const t = new BigUint64Array(q.read.getMappedRange())
        const now = new Map<string, number>()
        // Passes overlap on many GPUs, so their times don't add up; the frame's is from its first start to its last end.
        const starts = names.map((_, k) => t[k * 2]).filter(x => x > 0n), ends = names.map((_, k) => t[k * 2 + 1])
        const whole = Number(ends.reduce((a, b) => a > b ? a : b) - starts.reduce((a, b) => a < b ? a : b, ends[0])) / 1e6
        if (whole > 0 && whole < 500) now.set('frame', whole)
        this.timeline = names.map((name, k) => `${name} ${(Number(t[k * 2] - starts.reduce((a, b) => a < b ? a : b)) / 1e6).toFixed(2)}-${(Number(t[k * 2 + 1] - starts.reduce((a, b) => a < b ? a : b)) / 1e6).toFixed(2)}`)
        names.forEach((name, k) => { const ms = Number(t[k * 2 + 1] - t[k * 2]) / 1e6; if (ms > 0 && ms < 200) now.set(name, (now.get(name) ?? 0) + ms) })
        for (const [name, ms] of now) this.times.set(name, (this.times.get(name) ?? ms) * 0.9 + ms * 0.1)
        q.read.unmap(); q.busy = false
      }, () => {})
    }
  }
}
// Pass names by number (gpu.blood's PASS_*).
const PASSES = ['prepare', 'shadow', 'surfaces', 'occlusion', 'light', 'glass', 'steady', 'bloom', 'final']
