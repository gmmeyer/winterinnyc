import { defineConfig, type Connect } from 'vite'
import { createReadStream, statSync } from 'node:fs'
import { join, normalize } from 'node:path'

// The packed city (tools/winter/pack_web.py). In a git worktree set WINTER_CITY to the main checkout's data/web.
const CITY = process.env.WINTER_CITY ?? join(import.meta.dirname, '../data/web')
/// Serves the packed city's files.
const city: Connect.NextHandleFunction = (req, res) => {
  const file = join(CITY, normalize(decodeURIComponent(req.url!.split('?')[0])))
  try {
    if (!file.startsWith(CITY)) throw 0
    const stat = statSync(file)
    if (!stat.isFile()) throw 0
    res.setHeader('Content-Length', stat.size)
    res.setHeader('Content-Type', file.endsWith('.json') ? 'application/json' : 'application/octet-stream')
    createReadStream(file).pipe(res)
  } catch { res.statusCode = 404; res.end() }
}
const credits: Connect.NextHandleFunction = (_, res) => {
  res.setHeader('Content-Type', 'text/plain; charset=utf-8')
  createReadStream(join(import.meta.dirname, '../CREDITS.md')).pipe(res)
}
export default defineConfig({
  base: './',
  server: { port: Number(process.env.PORT ?? 5180), hmr: false },
  build: { target: 'es2023', assetsInlineLimit: 0 },
  plugins: [{
    name: 'city',
    configureServer: server => { server.middlewares.use('/city', city); server.middlewares.use('/credits.txt', credits) },
    configurePreviewServer: server => { server.middlewares.use('/city', city); server.middlewares.use('/credits.txt', credits) },
  }],
})
