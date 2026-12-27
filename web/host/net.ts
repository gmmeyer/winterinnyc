/** fetch that doesn't give up at the first dropped connection: phones lose theirs in every tunnel. Tries again after a
 *  moment, longer each time (about 25 s in all), unless the server answered that there's no such file. */
export async function get(url: string | URL): Promise<Response> {
  for (let wait = 300; ; wait *= 2.5) {
    let problem: unknown
    try {
      const r = await fetch(url)
      if (r.ok) return r
      problem = new Error(`${r.status} ${r.url}`)
      if (r.status < 500 && r.status !== 408 && r.status !== 429) throw problem
    } catch (e) {
      if (e === problem) throw e
      problem = e
    }
    if (wait > 12000) throw problem
    await new Promise(r => setTimeout(r, wait * (0.8 + 0.4 * Math.random())))
  }
}
