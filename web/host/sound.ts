// Sounds by number, played as voices the engine can steer.
// A url ending "#loop=SECONDS" holds that much loop with PAD seconds of it repeated on either side
// (tools/winter/web_sounds.py), so an encoder's lead-in can't put a gap in it.
const PAD = 0.25
export class Sound {
  context?: AudioContext
  private master?: GainNode
  private urls: string[] = ['']
  private loops: number[] = [0]
  private data: (AudioBuffer | Promise<AudioBuffer> | undefined)[] = []
  private voices = new Map<number, { name: string; source: AudioBufferSourceNode; gain: GainNode; pan: StereoPannerNode; since: number }>()
  private next = 1
  volume = 0.8
  constructor(private base: string) {
    // Browsers start sound only after a touch, a click or a key.
    const wake = () => {
      if (!this.context) {
        this.context = new AudioContext()
        this.master = new GainNode(this.context, { gain: this.volume })
        this.master.connect(new DynamicsCompressorNode(this.context)).connect(this.context.destination)
        this.urls.forEach((_, id) => { if (id) this.fetch(id) })
      }
      if (!document.hidden) this.context.resume()
    }
    for (const type of ['pointerup', 'keydown', 'touchend', 'click']) addEventListener(type, wake, { capture: true, passive: true })
    document.addEventListener('visibilitychange', () => { document.hidden ? this.context?.suspend() : this.context?.resume() })
  }
  // How many voices are sounding, and how many files are decoded (for tests).
  report() { return { state: this.context?.state ?? 'off', voices: this.voices.size, decoded: this.data.filter(d => d instanceof AudioBuffer).length, files: this.urls.length - 1,
    playing: [...this.voices.values()].map(v => `${v.name}:${v.gain.gain.value.toFixed(2)}`) } }
  setVolume(v: number) { this.volume = v; if (this.master) this.master.gain.value = v }
  private fetch(id: number) {
    this.data[id] ??= fetch(this.base + this.urls[id]).then(r => { if (!r.ok) throw new Error(`${r.status}`); return r.arrayBuffer() }).then(b => this.context!.decodeAudioData(b)).then(b => (this.data[id] = b))
      .catch(e => { console.warn(`no sound ${this.urls[id]}: ${e.message}`); return undefined as unknown as AudioBuffer })
  }
  load(url: string) {
    const [path, loop] = url.split('#loop=')
    const id = this.urls.push(path) - 1
    this.loops[id] = Number(loop ?? 0)
    if (this.context) this.fetch(id)
    return id
  }
  // Returns the voice, or 0 while there's no sound yet (ask again later).
  play(id: number, gain: number, rate: number, pan: number, loop: boolean) {
    const buffer = this.data[id]
    if (!this.context || this.context.state !== 'running' || !(buffer instanceof AudioBuffer)) return 0
    const length = loop ? this.loops[id] || buffer.duration : 0, start = this.loops[id] ? PAD : 0
    const source = new AudioBufferSourceNode(this.context, { buffer, loop, playbackRate: rate, loopStart: start, loopEnd: start + length })
    const g = new GainNode(this.context, { gain: loop ? 0 : gain }), p = new StereoPannerNode(this.context, { pan })
    if (loop) g.gain.setTargetAtTime(gain, this.context.currentTime, 0.2)
    source.connect(g).connect(p).connect(this.master!)
    const voice = this.next++
    this.voices.set(voice, { name: this.urls[id].replace(/^audio\/|\.m4a$/g, ''), source, gain: g, pan: p, since: this.context.currentTime })
    source.onended = () => this.voices.delete(voice)
    source.start(0, loop ? start + Math.random() * length : 0)
    return voice
  }
  set(voice: number, gain: number, rate: number, pan: number) {
    const v = this.voices.get(voice); if (!v) return
    const t = this.context!.currentTime
    v.gain.gain.setTargetAtTime(gain, t, 0.05); v.source.playbackRate.setTargetAtTime(rate, t, 0.05); v.pan.pan.setTargetAtTime(pan, t, 0.05)
  }
  // Where a voice (played at its own rate) is in its file, as it reaches the ear: what's danced to it follows this.
  at(voice: number) {
    const v = this.voices.get(voice); if (!v) return -1
    return Math.max(0, this.context!.currentTime - v.since - (this.context!.outputLatency || 0))
  }
  stop(voice: number, fade: number) {
    const v = this.voices.get(voice); if (!v) return
    v.gain.gain.setTargetAtTime(0, this.context!.currentTime, fade / 3 + 0.005); v.source.stop(this.context!.currentTime + fade + 0.02)
  }
}
