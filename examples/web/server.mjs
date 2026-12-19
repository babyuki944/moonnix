import {createServer} from 'node:http'
import {readFile} from 'node:fs/promises'

const assets = new Map([
  ['/', ['text/html; charset=utf-8', './index.html']],
  ['/bridge.mjs', ['text/javascript; charset=utf-8', './bridge.mjs']],
  ['/web.wasm', ['application/wasm', '../../_build/wasm/debug/build/examples/web/web.wasm']],
])
export const server = createServer(async (req, res) => {
  const asset = assets.get(req.url)
  if (!asset || req.method !== 'GET') return res.writeHead(404).end()
  try {
    const bytes = await readFile(new URL(asset[1],import.meta.url))
    res.writeHead(200, {'content-type':asset[0], 'cache-control':'no-store'}).end(bytes)
  } catch {
    res.writeHead(404).end('Run moon build --target wasm from the module root.')
  }
})
