/** fetch that doesn't give up at the first dropped connection: phones lose theirs in every tunnel. Tries again after a
 *  moment, longer each time (about 25 s in all), unless the server answered that there's no such file. One that's had
 *  no answer at all in STALLED ms is asked again. */
const STALLED = 30000
export async function get(url: string | URL): Promise<Response> {
  for (let wait = 300; ; wait *= 2.5) {
    let problem: unknown
    const stop = new AbortController(), timer = setTimeout(() => stop.abort(), STALLED)
    try {
      const r = await fetch(url, { signal: stop.signal })
      clearTimeout(timer)
      if (r.ok) return r
      problem = new Error(`${r.status} ${r.url}`)
      if (r.status < 500 && r.status !== 408 && r.status !== 429) throw problem
    } catch (e) {
      if (e === problem) throw e
      problem = e
    } finally { clearTimeout(timer) }
    if (wait > 12000) throw problem
    await new Promise(r => setTimeout(r, wait * (0.8 + 0.4 * Math.random())))
  }
}
