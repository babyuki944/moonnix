import { once } from 'node:events'
import { server } from '../examples/web/server.mjs'
import assert from 'node:assert/strict'
import { loadMoonNix } from '../examples/web/bridge.mjs'
server.listen(0, '127.0.0.1')
await once(server, 'listening')
const root = 'http://127.0.0.1:' + server.address().port
let run
try {
  assert.match(await (await fetch(root)).text(), /Try a Nix expression/)
  assert.match((await fetch(root + '/bridge.mjs')).headers.get('content-type'), /javascript/)
  assert.equal((await fetch(root + '/moon.mod')).status, 404)
  const response = await fetch(root + '/web.wasm')
  assert.equal(response.headers.get('content-type'), 'application/wasm')
  run = await loadMoonNix(await response.arrayBuffer())
} finally {
  server.close()
}
assert.equal(JSON.parse(run('let unused = throw "skip"; in 6 * 7')),42)
assert.equal(JSON.parse(run('"月🌙"')),'月🌙')
assert.match(run('x: x',2),/LAMBDA/)
assert.equal(JSON.parse(run('10',1)).kind[0],'Number')
assert.match(run('let x = ;'),/syntax error/)
console.log('Wasm: evaluation, Unicode, display, AST and diagnostics passed')
