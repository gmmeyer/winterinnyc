import { defineConfig } from 'vite'
import { createReadStream, statSync } from 'node:fs'
import { join, normalize } from 'node:path'

// The packed city (tools/winter/pack_web.py). In a git worktree set WINTER_CITY to the main checkout's data/web.
const CITY = process.env.WINTER_CITY ?? join(import.meta.dirname, '../data/web')
export default defineConfig({
  base: './',
  server: { port: Number(process.env.PORT ?? 5180), hmr: false },
  build: { target: 'es2023', assetsInlineLimit: 0 },
  plugins: [{
    name: 'city',
    configureServer(server) {
      server.middlewares.use('/city', (req, res) => {
        const file = join(CITY, normalize(decodeURIComponent(req.url!.split('?')[0])))
        try {
          if (!file.startsWith(CITY)) throw 0
          res.setHeader('Content-Length', statSync(file).size)
          res.setHeader('Content-Type', file.endsWith('.json') ? 'application/json' : 'application/octet-stream')
          createReadStream(file).pipe(res)
        } catch { res.statusCode = 404; res.end() }
      })
    },
  }],
})
