// The upstream fixtures stay in runner temp. No Nix code is redistributed.
import { spawnSync } from 'node:child_process'
import { readFileSync, readdirSync, existsSync, writeFileSync } from 'node:fs'
import { resolve, join } from 'node:path'
import { isDeepStrictEqual } from 'node:util'
import assert from 'node:assert/strict'

const dir = resolve(process.argv[2], 'lang')
const root = resolve(dir, '..')
const binary = resolve('_build/wasm/debug/build/cmd/main/main.wasm')
const files = readdirSync(dir).filter(n => /^(parse|eval)-(okay|fail)-.*\.nix$/.test(n)).sort()
const parseOnly = process.argv.includes('--parse-only')
const local = process.argv.includes('--local')
const exclusions = {
  'eval-okay-context': 'Requires copying files into the Nix store',
  'eval-okay-context-introspection': 'Real derivation and store context',
  'eval-okay-eq-derivations': 'Real derivation output paths',
  'eval-okay-path': 'builtins.path copies a tree to the store',
  'eval-okay-parse-flake-ref': 'Experimental flakes',
  'eval-okay-flake-ref-to-string': 'Experimental flakes',
  'eval-okay-fromTOML-timestamps': 'Experimental parse-toml-timestamps',
  'eval-okay-tail-call-1': 'Disabled upstream (.exp-disabled)',
}
for (const [prefix, count] of Object.entries({
  'parse-okay':11, 'parse-fail':14, 'eval-okay':109, 'eval-fail':25,
})) assert.equal(files.filter(f => f.startsWith(prefix+'-')).length, count, prefix)
for (const id of Object.keys(exclusions)) assert(files.includes(id+'.nix'))
const env = { ...process.env, TEST_VAR:'foo', NIX_REMOTE:'dummy://', NIX_STORE_DIR:'/nix/store',
  NIX_PATH:'lang/dir3:lang/dir4', HOME:'/fake-home' }
function exec(program, args) {
  const r = spawnSync(program, args, {cwd:root, env, encoding:'utf8', timeout:12000, maxBuffer:4<<20})
  if (r.error || r.signal || ![0,1].includes(r.status))
    throw Error([program,r.error,r.signal,r.status,r.stderr].join(' '))
  return r
}
if (!local) assert.match(exec('nix-instantiate',['--version']).stdout, /\b2\.18\.1\s*$/)
function check(id, path) {
  const parse = id.startsWith('parse-')
  const fail = id.includes('-fail-')
  const xml = existsSync(path.replace(/\.nix$/,'.exp.xml'))
  const options = id === 'eval-okay-autoargs' ?
    ['--arg','lib','import(lang/lib.nix)','--argstr','xyzzy','xyzzy!','-A','result'] :
    id === 'eval-okay-search-path' ? ['-I','lang/dir1','-I','lang/dir2','-I','dir5=lang/dir3'] : []
  const refArgs = parse ? ['--parse',path] : ['--eval','--strict', ...options,
    ...(xml ? ['--xml','--no-location'] : fail ? [] : ['--json']),path]
  const ref = local ? null : exec('nix-instantiate',refArgs)
  if (ref && ref.status !== Number(fail)) return 'oracle: '+ref.stderr.slice(-300)
  const moon = exec('moonrun',[binary,parse?'ast':'eval','--file',path])
  if (moon.status !== Number(fail)) return 'exit '+moon.status+': '+(moon.stdout+moon.stderr).slice(0,160)
  if (fail) {
    const msg = moon.stdout+moon.stderr
    const phase = parse ? /syntax error:|undefined variable/ : /evaluation error:|syntax error:/
    return phase.test(msg) && !/attribute path not found.*builtins\./s.test(msg) ? '' : msg.slice(0,180)
  }
  if (parse) return JSON.parse(moon.stdout).kind ? '' : 'empty AST'
  if (!ref) return ''
  const got = JSON.parse(moon.stdout)
  const want = xml ? ref.stdout : JSON.parse(ref.stdout)
  return isDeepStrictEqual(got,want) ? '' : 'expected '+JSON.stringify(want).slice(0,110)+' got '+JSON.stringify(got).slice(0,110)
}
const rows = []
for (const name of files) {
  const id = name.slice(0,-4)
  if (parseOnly && !id.startsWith('parse-')) continue
  if (exclusions[id]) {rows.push({id,excluded:exclusions[id]}); continue}
  const difference = check(id, join(dir,name))
  if (difference) console.log(id,difference.replaceAll('\n',' '))
  rows.push({id,difference})
}
const active = rows.filter(x => !x.excluded)
const passed = active.filter(x => !x.difference).length
console.log((local ? 'Local status only' : 'Nix 2.18.1')+': '+passed+'/'+active.length+' matched, '+(rows.length-active.length)+' excluded')
writeFileSync('_build/oracle.json', JSON.stringify(rows,null,2)+'\n')
if (active.some(row => row.id.startsWith('parse-') && row.difference)) process.exitCode = 1
