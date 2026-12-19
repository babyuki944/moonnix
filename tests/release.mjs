// Check the committed content and the callable table independently.
import { execFileSync, spawnSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'
const result = spawnSync('moon',['package','--list','--frozen'],{encoding:'utf8'})
assert.equal(result.status,0,result.stderr || result.error?.message)
const packed = (result.stdout+'\n'+result.stderr)
  .replaceAll('\\','/').split(/\r?\n/).map(s=>s.trim())
for (const path of ['LICENSE','README.mbt.md','README.md','moon.mod','examples/demo.nix',
  'examples/multi/defaults.nix','examples/flake.lock','examples/demo.drv','examples/web/bridge.mbt']) {
  assert(packed.includes(path),'Missing package entry '+path)
}
for (const path of packed) {
  assert(!/(^|\/)(plan\.md|12\.5\.md|\.env(\..*)?|.*申报书.*|credentials\.json|.*\.pem)$/i.test(path),path)
}
const doc = readFileSync('README.mbt.md','utf8')
const table = doc.split('| Area | Names in `builtins` |')[1].split('\n\n')[0]
const names = [...table.matchAll(/`([^`]+)`/g)].map(m=>m[1]).sort()
const expr = 'builtins.filter (name: builtins.isFunction (builtins.getAttr name builtins)) (builtins.attrNames builtins)'
const actual = JSON.parse(execFileSync('moonrun',['_build/wasm/debug/build/cmd/main/main.wasm','eval','--expr',expr],{encoding:'utf8'}))
assert.deepEqual(names,actual.sort())
console.log('Package entries and '+actual.length+' documented callable builtins verified.')
