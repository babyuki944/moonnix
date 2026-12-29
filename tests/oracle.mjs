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
const failureKinds = {
  abort:/aborted:/, assert:/assertion failed/, 'bad-string-interpolation-1':/coerce.*lambda/,
  'bad-string-interpolation-2':/missing path/, 'bad-string-interpolation-3':/coerce.*lambda/,
  blackhole:/infinite recursion/, deepseq:/aborted/, 'dup-dynamic-attrs':/already defined/,
  'foldlStrict-strict-op-application':/still forced/, 'fromTOML-timestamps':/TOML timestamps/,
  'hashfile-missing':/cannot read file/, list:/expected a list/, 'missing-arg':/missing argument/,
  'nonexist-path':/missing path/, 'path-slash':/trailing slash/, recursion:/infinite recursion/,
  remove:/attribute path not found/, 'scope-5':/infinite recursion/, seq:/aborted/,
  'set-override':/expected a set/, set:/attribute path not found|expected a set/,
  substring:/negative/, 'to-path':/absolute path/, toJSON:/hah no/, 'undeclared-arg':/unexpected attribute/
}
function compare(got,want) {
  return isDeepStrictEqual(got,want) ? '' : 'expected '+JSON.stringify(want).slice(0,160)+' got '+JSON.stringify(got).slice(0,160)
}
function check(id, path) {
  const parse = id.startsWith('parse-')
  const fail = id.includes('-fail-')
  const xml = existsSync(path.replace(/\.nix$/,'.exp.xml'))
  const options = id==='eval-okay-search-path' ? ['-I','lang/dir1','-I','lang/dir2','-I','dir5=lang/dir3'] : []
  const auto = id==='eval-okay-autoargs'
  const paths = id==='eval-okay-path-string-interpolation'
  const asString = id==='eval-okay-builtins'
  const display = id==='eval-okay-print'
  const source = 'import ./lang/'+id+'.nix'
  // Render paths before JSON conversion, avoiding implicit store copies.
  const refInput = paths ? ['--expr','builtins.mapAttrs (_: toString) ('+source+')'] :
    asString ? ['--expr','toString ('+source+')'] :
    auto ? ['--arg','lib','import(lang/lib.nix)','--argstr','xyzzy','xyzzy!','-A','result',path] : [path]
  const refArgs = parse ? ['--parse',path] : ['--eval','--strict', ...options,
    ...(xml ? ['--xml','--no-location'] : fail || display ? [] : ['--json']), ...refInput]
  const ref = local ? null : exec('nix-instantiate',refArgs)
  if (ref && ref.status !== Number(fail)) return 'oracle: '+ref.stderr.slice(-300)
  const params = ['--file',path]
  if (id==='eval-okay-search-path') params.push('-I','dir1','-I','dir2','-I','dir5=dir3','-I','dir3','-I','dir4','--nix-lib','nix')
  if (paths) params.push('--env','HOME')
  if (id==='eval-okay-getenv') params.push('--env','TEST_VAR')
  const input = id === 'eval-okay-pathexists' ? ['--root',root,'--expr','import ./lang/'+id+'.nix'] :
    xml ? ['--root',dir,'--expr','builtins.toXML (import ./'+id+'.nix)'] :
    auto ? ['--root',dir,'--expr','((import ./'+id+'.nix) { lib = import ./lib.nix; xyzzy = "xyzzy!"; }).result'] : params
  const moon = exec('moonrun',[binary,parse?'ast':display?'show':'eval',...input])
  if (moon.status !== Number(fail)) return 'exit '+moon.status+': '+(moon.stdout+moon.stderr).slice(0,240)
  if (fail) {
    const msg = (moon.stdout+moon.stderr).split('\n')[0]
    const kind = parse ? /syntax error:/ : failureKinds[id.slice('eval-fail-'.length)]
    assert(kind,id)
    return kind.test(msg) ? '' : msg
  }
  if (parse) return JSON.parse(moon.stdout).kind ? '' : 'empty AST'
  if (!ref) return ''
  if (display) return compare(moon.stdout.trimEnd(),ref.stdout.trimEnd())
  return compare(JSON.parse(moon.stdout),xml ? ref.stdout : JSON.parse(ref.stdout))
}

// Inventory functions separately from the differential pass rate. A name
// match says nothing about semantic compatibility.
if (!parseOnly && !local) {
  const expr = 'builtins.filter (k: builtins.isFunction (builtins.getAttr k builtins)) (builtins.attrNames builtins)'
  const upstream = JSON.parse(exec('nix-instantiate',['--eval','--strict','--json','--expr',expr]).stdout)
  const own = JSON.parse(exec('moonrun',[binary,'eval','--expr',expr]).stdout)
  console.log('MoonNix callable builtins: '+own.length)
  console.log('Only in Nix: '+upstream.filter(k=>!own.includes(k)).join(', '))
  console.log('Only in MoonNix: '+own.filter(k=>!upstream.includes(k)).join(', '))
  assert(own.length>=60)
}
const rows = []
function record(id,difference) {
  if (difference) console.log(id,difference.replaceAll('\n',' '))
  rows.push({id,difference})
}
for (const name of files) {
  const id = name.slice(0,-4)
  if (parseOnly && !id.startsWith('parse-')) continue
  if (exclusions[id]) {rows.push({id,excluded:exclusions[id]}); continue}
  record(id,check(id,join(dir,name)))
}
const upstream = rows.filter(x=>!x.excluded)
if (!parseOnly) {
  const expressions = new Set(JSON.parse(readFileSync('tests/cases.json','utf8')).map(row=>row.expr))
  expressions.add(readFileSync('examples/demo.nix','utf8'))
  for (const expr of readFileSync('tests/extended.txt','utf8').split(/\r?\n/)) {
    if (expr.trim() && !expr.startsWith('#')) expressions.add(expr.trim())
  }
  let i = 0
  for (const expr of expressions) {
    const id = 'extra-'+(++i)
    if (expr.startsWith('!scope ')) {
      const input = expr.slice(7)
      const moon = exec('moonrun', [binary, 'eval', '--expr', input])
      const ref = local ? null : exec('nix-instantiate', ['--eval', '--strict', '--expr', input])
      const rejected = run => run.status === 1 &&
        /undefined variable ['‘]missing['’]/.test(run.stdout + run.stderr)
      const ok = rejected(moon) && (!ref || rejected(ref))
      record(id, ok ? '' : 'expected an undefined variable diagnostic: ' + input)
      continue
    }
    if (expr.startsWith('!parse ')) {
      const input = expr.slice(7)
      const moon = exec('moonrun',[binary,'ast','--expr',input])
      const ref = local ? null : exec('nix-instantiate',['--parse','--expr',input])
      const ok = moon.status===1 && /syntax error:/.test(moon.stdout+moon.stderr) &&
        (!ref || (ref.status===1 && /syntax error/.test(ref.stderr)))
      record(id, ok ? '' : 'expected syntax rejection: '+input)
      continue
    }
    const moon = exec('moonrun',[binary,'eval','--expr',expr])
    const ref = local ? null : exec('nix-instantiate',['--eval','--json','--strict','--option','pure-eval','true','--expr',expr])
    const difference = moon.status || ref?.status ? [expr,moon.stdout,ref?.stderr].join(' ').slice(0,240) :
      ref ? compare(JSON.parse(moon.stdout), JSON.parse(ref.stdout)) : ''
    record(id,difference)
  }
}
const active = rows.filter(x => !x.excluded)
const passed = active.filter(x => !x.difference).length
const upstreamPassed = upstream.filter(x=>!x.difference).length
const rate = (100*passed/active.length).toFixed(2)
const summary = [(local ? 'Local status only' : 'Nix 2.18.1')+': '+passed+'/'+active.length+' matched ('+rate+'%)',
  'Upstream: '+upstreamPassed+'/'+upstream.length+' matched, '+(rows.length-active.length)+' excluded',
  'Extensions: '+(passed-upstreamPassed)+'/'+(active.length-upstream.length)]
console.log(summary.join('\n'))
writeFileSync('_build/oracle.json', JSON.stringify({summary,rows},null,2)+'\n')
if (process.env.GITHUB_STEP_SUMMARY) {
  const details = rows.filter(r=>r.difference||r.excluded).map(r=>r.id+'  '+(r.difference||r.excluded).replaceAll('\n',' '))
  writeFileSync(process.env.GITHUB_STEP_SUMMARY, ['## Nix compatibility','','~~~',...summary,...details,'~~~',''].join('\n'),{flag:'a'})
}
if (active.some(row=>row.id.startsWith('parse-') && row.difference)) process.exitCode = 1
if (!parseOnly && !local && (active.length<250 || passed*100<95*active.length ||
    upstreamPassed*100<95*upstream.length || active.some(row=>row.id.startsWith('extra-') && row.difference))) process.exitCode = 1
