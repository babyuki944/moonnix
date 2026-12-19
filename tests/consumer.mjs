// Run the package guide's executable in an unrelated MoonBit module.
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import {
  mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync
} from 'node:fs'
import { tmpdir } from 'node:os'
import { basename, dirname, join, resolve } from 'node:path'

const args = process.argv.slice(2)
const registry = args.length === 1 && args[0] === '--registry'
assert(registry || args.length === 0, 'Usage: node tests/consumer.mjs [--registry]')
const manifest = readFileSync('moon.mod', 'utf8')
const version = manifest.match(/^version\s*=\s*"([^"]+)"/m)[1]
const name = 'babyuki944/moonnix'
const dependency = name + '@' + version
const guide = readFileSync('README.mbt.md', 'utf8').replaceAll('\r\n', '\n')
const section = guide.split('## Use MoonNix in a second project\n')[1].split('\n## ')[0]
const snippets = [...section.matchAll(/^```[^\n]*\n([\s\S]*?)^```$/gm)].map(m => m[1])
assert.equal(snippets.length, 2, 'Expected moon.pkg and main.mbt in the guide')

function moon(cwd, ...args) {
  return execFileSync('moon', args, {
    cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit']
  }).trim()
}

const parent = realpathSync(tmpdir())
const work = mkdtempSync(join(parent, 'moonnix-consumer-'))
const consumer = join(work, 'consumer')
const library = join(work, 'library')
try {
  mkdirSync(consumer)
  const moduleFile = join(consumer, 'moon.mod')
  writeFileSync(moduleFile, [
    'name = "example/consumer"',
    'version = "0.1.0"',
    'preferred_target = "wasm"',
    registry ? '' : 'import { "' + dependency + '" }',
    ''
  ].join('\n'))
  writeFileSync(join(consumer, 'moon.pkg'), snippets[0])
  writeFileSync(join(consumer, 'main.mbt'), snippets[1])

  if (registry) {
    moon(consumer, 'add', name)
    assert(readFileSync(moduleFile, 'utf8').includes('"' + dependency + '"'),
      'The registry did not install the expected version ' + dependency)
  } else {
    moon(process.cwd(), 'package', '--frozen')
    const zip = resolve('_build', 'publish', 'babyuki944-moonnix-' + version + '.zip')
    mkdirSync(library)
    if (process.platform === 'win32') {
      execFileSync('tar.exe', ['-xf', zip, '-C', library])
    } else {
      execFileSync('unzip', ['-q', zip, '-d', library])
    }
    moon(work, 'work', 'init', 'library', 'consumer')
  }

  moon(consumer, 'check', '--deny-warn')
  assert.equal(moon(consumer, 'run', '.'), '42')
  console.log(dependency + ' from ' + (registry ? 'registry' : 'package') + ' printed 42')
} finally {
  assert.equal(dirname(realpathSync(work)), parent)
  assert(basename(work).startsWith('moonnix-consumer-'))
  rmSync(work, { recursive: true, force: true, maxRetries: 3 })
}
