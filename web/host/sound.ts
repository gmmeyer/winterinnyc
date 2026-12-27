// Sounds by number, played as voices the engine can steer.
export class Sound {
  context?: AudioContext
  private master?: GainNode
  private urls: string[] = ['']
  private data: (AudioBuffer | Promise<AudioBuffer> | undefined)[] = []
  private voices = new Map<number, { source: AudioBufferSourceNode; gain: GainNode; pan: StereoPannerNode }>()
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
      this.context.resume()
    }
    for (const type of ['pointerup', 'keydown', 'touchend']) addEventListener(type, wake, { passive: true })
  }
  setVolume(v: number) { this.volume = v; if (this.master) this.master.gain.value = v }
  private fetch(id: number) {
    this.data[id] ??= fetch(this.base + this.urls[id]).then(r => r.arrayBuffer()).then(b => this.context!.decodeAudioData(b)).then(b => (this.data[id] = b))
  }
  load(url: string) { const id = this.urls.push(url) - 1; if (this.context) this.fetch(id); return id }
  // Returns the voice, or 0 while there's no sound yet (ask again later).
  play(id: number, gain: number, rate: number, pan: number, loop: boolean) {
    const buffer = this.data[id]
    if (!this.context || this.context.state !== 'running' || !(buffer instanceof AudioBuffer)) return 0
    const source = new AudioBufferSourceNode(this.context, { buffer, loop, playbackRate: rate })
    const g = new GainNode(this.context, { gain: loop ? 0 : gain }), p = new StereoPannerNode(this.context, { pan })
    if (loop) g.gain.setTargetAtTime(gain, this.context.currentTime, 0.2)
    source.connect(g).connect(p).connect(this.master!)
    const voice = this.next++
    this.voices.set(voice, { source, gain: g, pan: p })
    source.onended = () => this.voices.delete(voice)
    source.start(0, loop ? Math.random() * buffer.duration : 0)
    return voice
  }
  set(voice: number, gain: number, rate: number, pan: number) {
    const v = this.voices.get(voice); if (!v) return
    const t = this.context!.currentTime
    v.gain.gain.setTargetAtTime(gain, t, 0.05); v.source.playbackRate.setTargetAtTime(rate, t, 0.05); v.pan.pan.setTargetAtTime(pan, t, 0.05)
  }
  stop(voice: number, fade: number) {
    const v = this.voices.get(voice); if (!v) return
    v.gain.gain.setTargetAtTime(0, this.context!.currentTime, fade / 3 + 0.005); v.source.stop(this.context!.currentTime + fade + 0.02)
  }
}
