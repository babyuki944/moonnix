// Exercise the actual executable and its exit codes, including rejected inputs.
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdtempSync, readFileSync, writeFileSync, rmSync, realpathSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { basename, dirname, join } from 'node:path'

const binary = '_build/wasm/debug/build/cmd/main/main.wasm'
let runs = 0
function cli(status, ...args) {
  // Keep moonrun from handling the program's --version and --help flags.
  const result = spawnSync('moonrun', [binary, '--', ...args], {
    encoding: 'utf8', timeout: 20_000, env: { ...process.env, MOONNIX_TEST: 'opt-in' }
  })
  if (result.error) throw result.error
  const text = result.stdout.replaceAll('\r\n', '\n').trim()
  assert.equal(result.status, status, [args.join(' '), text, result.stderr].join('\n'))
  runs++
  return text
}

const manifest = readFileSync('moon.mod', 'utf8')
const version = manifest.match(/^version\s*=\s*"([^"]+)"/m)[1]
assert.equal(cli(0, '--version'), 'MoonNix ' + version)
assert.equal(cli(0, 'check', '--expr', 'import ./unavailable.nix'), 'OK <expression>')
assert.equal(cli(0, 'check', '--expr', 'throw "not forced"'), 'OK <expression>')
assert.match(cli(1, 'check', '--expr', 'let unused = unknown; in 1'),
  /<expression>:1:14: syntax error: undefined variable 'unknown'/)
assert.match(cli(1, 'check', '--expr', 'let x = ; in x'), /1:9: syntax error:.*\nlet x = ; in x\n {8}\^$/)
assert.match(cli(2, 'check', '--file'), /check --file/)
assert.match(cli(2, 'check', '--expr', '42', 'extra'), /check --expr/)

const files = ['examples/demo.nix', 'examples/flake.lock', 'examples/demo.drv']
assert.equal(cli(0, 'check', '--file', ...files), files.map(file => 'OK ' + file).join('\n'))
const demo = JSON.parse(cli(0, 'eval', '--file', files[0]))
assert.deepEqual(demo, { endpoint: 'http://127.0.0.1:8080/health', ports: [8080, 8081, 8082], ready: true })
assert.equal(JSON.parse(cli(0, 'ast', '--file', files[0])).kind[0], 'Let')
assert.equal(JSON.parse(cli(0, 'lock', '--file', files[1])).edges.project.shared, 'core')
assert.equal(JSON.parse(cli(0, 'drv', '--file', files[2])).builder, '/bin/sh')
assert.deepEqual(JSON.parse(cli(0, 'eval', '--file', 'examples/multi/main.nix')),
  { host: 'localhost', port: 8081 })
assert.equal(cli(0, 'show', '--expr', 'x: x'), '<LAMBDA>')
assert.match(cli(1, 'show', '--expr', 'let x = ; in x'), /\nlet x = ; in x\n {8}\^$/)
assert.match(cli(2, 'eval', '--file', files[0], '-I'), /Expected a value/)
assert.match(cli(2, 'ast', '--file', files[0], '--env', 'HOME'), /file options/)

const parent = realpathSync(tmpdir())
const dir = mkdtempSync(join(parent, 'moonnix-cli-'))
function fixture(name, contents) {
  const filename = join(dir, name)
  writeFileSync(filename, contents)
  return filename
}
try {
  const config = fixture('service config.nix', 'builtins.getEnv "MOONNIX_TEST"')
  const badNix = fixture('typo.nix', 'let port = 8080;\nin prot')
  const badLock = fixture('flake.lock', '{"version":7,"root":"a","nodes":{"a":{"inputs":{"x":"missing"}}}}')
  const badDrv = fixture('truncated.drv', 'Derive([')
  const entry = fixture('entry.nix', 'import ./typo.nix')
  const nested = cli(1, 'eval', '--file', entry)
  assert.match(nested, /typo\.nix:2:4: syntax error: undefined variable 'prot'/)
  assert.match(nested, /in prot\n   \^/)
  const missing = join(dir, 'absent.nix')
  const report = cli(1, 'check', '--file', badNix, badLock, badDrv, missing, config)
  assert.match(report, /typo\.nix:2:4: syntax error: undefined variable 'prot'/)
  assert.match(report, /flake\.lock: unknown lock node missing/)
  assert.match(report, /truncated\.drv: ATerm offset/)
  assert.match(report, /absent\.nix:/)
  assert(report.endsWith('OK ' + config), 'check must continue after all failed inputs')
  assert.equal(JSON.parse(cli(0, 'eval', '--file', config)), '')
  assert.equal(JSON.parse(cli(0, 'eval', '--file', config, '--env', 'MOONNIX_TEST')), 'opt-in')
  assert.equal(cli(0, 'eval', '--file', fixture('module.nix', 'import <foo>'), '-I',
    'foo=' + basename(fixture('dep.nix', '42'))), '42')
} finally {
  assert.equal(dirname(realpathSync(dir)), parent)
  assert(basename(dir).startsWith('moonnix-cli-'))
  rmSync(dir, { recursive: true, force: true, maxRetries: 3 })
}
console.log(runs + ' CLI invocations passed, including batch checks and failure statuses.')
